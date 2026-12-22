#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""A Python port of scripts/core/answer_checker.gd and the parts of scripts/core/text_util.gd it uses.

The checker is GDScript with typed arrays, dictionary attributes and RegEx, which the plain-subset
transpiler in test_dialogue.py does not take. So the test harness runs this port instead. The port is
kept honest by check_port_drift(): it reads the .gd files and fails if the constants, the punctuation,
or the list of functions differ. Run it directly to see the check:  python3 tools/checker_port.py

Not ported: the exact praise wording (GDScript's String.hash() is not reproduced; it only changes which
praise line is shown, never the verdict).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHECKER_GD = os.path.join(ROOT, "scripts", "core", "answer_checker.gd")
TEXT_UTIL_GD = os.path.join(ROOT, "scripts", "core", "text_util.gd")
CONTEXT_GD = os.path.join(ROOT, "scripts", "core", "context_reply.gd")

PUNCT = ".,!?;:\"«»()[]…–—→↓·"
CLOSE_ENOUGH = 0.85
FILLERS = ["hej", "tack", "ursäkta", "okej", "ja", "jo", "så", "och", "du", "hm", "va"]
MEANING_CHANGERS = ["inte", "ingen", "inget", "inga", "nej", "aldrig", "eller"]
YES_WORDS = ["ja", "jo", "jaa", "visst", "absolut", "gärna", "jarna", "garna"]
NO_WORDS = ["nej", "nä", "inte", "ingen", "inget", "inga", "aldrig"]
UNSURE_WORDS = ["kanske", "tveksamt", "säker", "hm", "hmm"]
PLACE_WORDS = ["från", "fran", "ifrån", "i", "på"]
LINKING_WORDS = ["är", "bor", "och", "att", "som", "med", "det", "den", "de", "han", "hon", "jag", "du", "vi", "min", "mitt", "mina", "din", "ditt", "dina", "sin", "hans", "hennes", "här", "där", "hemma", "kvar", "borta", "till", "hos", "vid", "nära", "en", "ett"]
MAX_EXTRA_WORDS = 8
EDGE_PUNCT = ".,!?;:\"«»()[]…–—"
CLARIFY_SV = "Hmm, jag förstår inte riktigt. Kan du säga det igen?"
# Round 26: a yes/no question and a plain decline (answer_checker.gd WH_WORDS, SUBJECT_WORDS, DECLINE_WORDS)
WH_WORDS = ["vad", "var", "när", "vem", "vilken", "vilket", "vilka", "hur", "varför", "vart", "varifrån"]
SUBJECT_WORDS = ["du", "ni", "vi", "jag", "man", "han", "hon", "den", "det", "de"]
CONNECTIVE_WORDS = ["och", "men", "eller", "så", "ju", "alltså", "ja", "nej", "jo", "hm"]
DECLINE_WORDS = ["tyvärr", "inte", "idag", "ikväll", "imorgon", "just", "nu", "tid", "har", "vill", "orkar", "kan", "ska", "någon", "annan", "gång", "dag", "förlåt", "ursäkta", "nix", "nä"]
# Words a * in a reply cannot start with (text_util.gd pattern_regex). Shared with the drift guard.
WILDCARD_EXCLUDED = ["du", "jag", "ar", "kommer", "vad", "var", "har", "kan", "vill", "nej", "ja", "vet", "inte", "kanske", "ingen"]


# ---------------------------------------------------------------- TextUtil

def normalize(text):
    t = str(text).lower()
    for ch in PUNCT:
        t = t.replace(ch, " ")
    return " ".join(p for p in t.split(" ") if p != "")


def tokens(text):
    return normalize(text).split(" ") if normalize(text) != "" else []


def levenshtein(a, b):
    n, m = len(a), len(b)
    if n == 0:
        return m
    if m == 0:
        return n
    prev = list(range(m + 1))
    for i in range(1, n + 1):
        cur = [i] + [0] * m
        for j in range(1, m + 1):
            cost = 0 if a[i - 1] == b[j - 1] else 1
            cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
        prev = cur
    return prev[m]


def similarity(a, b):
    longest = max(len(a), len(b))
    if longest == 0:
        return 1.0
    return 1.0 - float(levenshtein(a, b)) / float(longest)


def _escape(s):
    return "".join(("\\" + ch) if ch in "\\^$.|?*+()[]{}" else ch for ch in s)


def pattern_regex(pattern):
    """A reply pattern with * (one to three words, not starting a question) as a compiled regex over normalized text."""
    norm = normalize(pattern.replace("*", " WILDCARDX "))
    word = r"(?!(?:%s)(?: |$))\S+" % "|".join(WILDCARD_EXCLUDED)
    parts = []
    for p in norm.split(" "):
        if p == "":
            continue
        if p == "wildcardx":
            parts.append("%s(?: %s){0,2}" % (word, word))
        else:
            parts.append(_escape(p))
    return re.compile("^" + " ".join(parts) + "$")


# ---------------------------------------------------------------- AnswerChecker

def check(user_text, accepted, model_reply, vocab=None, opts=None):
    """Port of AnswerChecker.check. vocab is a set of known surface forms (or None for an empty vocab).
    opts (0.9.81): {"strict": True} for a grammar drill; "npc_line" is the line being answered."""
    vocab = set() if vocab is None else vocab
    opts = {} if opts is None else opts
    res = {"verdict": "wrong", "error_type": "", "message": "", "best": model_reply, "similarity": 0.0, "detail": {}}
    u = normalize(user_text)
    if u == "":
        res["verdict"] = "empty"
        res["message"] = "I didn't catch anything. Try again, or type your answer."
        return res

    # Round 27: a short answer that leaves words out, read against the question it answers (context_reply.gd). Read
    # before the extra-words check, so "Nej, bara cykel." is a no with a limit and not a plain "Nej." with extra words.
    elliptic = {"kind": "", "detail": ""}
    if not opts.get("strict", False):
        elliptic = ctx_read(ctx_tokens(user_text), ctx_question_of(opts.get("npc_line", "")), opts.get("verbs", {}), vocab)
    best_sim = -1.0
    best_plain = ""
    best_key = -1.0
    for a in accepted:
        pattern = str(a)
        if "*" in pattern:
            # A name slot takes a name, not a lesson sentence (round 20). Other slots are unchanged.
            name_slot = _name_cue(pattern) or _name_cue(opts.get("npc_line", ""))
            if pattern_regex(pattern).search(u) is not None and (not name_slot or _new_name_words(u, pattern, vocab)):
                res.update(verdict="correct", similarity=1.0, best=pattern, message=_praise(u))
                return res
            continue
        na = normalize(pattern)
        if u == na:
            res.update(verdict="correct", similarity=1.0, best=pattern, message=_praise(u))
            return res
        sim = similarity(u, na)
        if sim > best_sim:
            best_sim = sim
        # The reply judged against shares the most words with the answer (0.9.84); spelling breaks a tie
        key = _shared_words(u, na) + 0.5 * sim + (2.0 if _same_words(u, na) else 0.0)
        if key > best_key:
            best_key = key
            best_plain = pattern
    if best_plain == "":
        best_plain = model_reply
        best_sim = similarity(u, normalize(model_reply))
    res["best"] = best_plain
    res["similarity"] = best_sim

    ut = tokens(user_text)
    bt = tokens(best_plain)

    # en/ett mix-up
    for i in range(len(ut)):
        if ut[i] in ("en", "ett"):
            swapped = list(ut)
            swapped[i] = "ett" if ut[i] == "en" else "en"
            for a in accepted:
                if "*" not in str(a) and " ".join(swapped) == normalize(a):
                    res.update(verdict="wrong", error_type="gender", best=a,
                               message="So close! This word takes [b]%s[/b], not [b]%s[/b]: «%s». Swedish nouns are either en-words or ett-words; you learn which one with the noun." % (swapped[i], ut[i], a))
                    return res

    # Right words, wrong order
    for a in accepted:
        if "*" in str(a):
            continue
        # Polite words ("tack", "ja") are not part of the order: "Nej, det behövs inte, tack" is right (0.9.81)
        at = _core(tokens(a))
        order_u = _core(ut)
        # In a drill the order is judged; in a talk the same words in another order are understood (0.9.81)
        if opts.get("strict", False) and len(at) == len(order_u) and len(at) > 1 and sorted(at) == sorted(order_u) and " ".join(at) != " ".join(order_u):
            res.update(verdict="wrong", error_type="word_order", best=a,
                       message="All the right words, just a different order: «%s». In Swedish questions and many sentences, the verb comes early (often second)." % a)
            return res

    # Small typos
    typo = _typo_match(ut, accepted, vocab)
    if typo:
        fixes = typo["fixes"]
        res.update(verdict="close", best=typo["best"], similarity=0.95,
                   message="Almost perfect! Small typo%s: %s. It's written: «%s»." % ("s" if len(fixes) > 1 else "", ", ".join(fixes), typo["best"]))
        return res

    # Same meaning with or without small polite words
    u_core = _core(tokens(user_text))
    for a in accepted:
        if "*" in str(a):
            continue
        a_core = _core(tokens(a))
        if len(a_core) > 0 and " ".join(a_core) == " ".join(u_core) and _polarity(ut) != "mixed":
            res.update(verdict="correct", similarity=1.0, best=a, message=_praise(u))
            return res
    # Polite words only: the same reply when the same polite words are said, however often (round 20)
    if len(u_core) == 0:
        u_polite = _polite_set(ut)
        if len(u_polite) > 0:
            for a in accepted:
                if "*" in str(a):
                    continue
                at_polite = tokens(a)
                if len(_core(at_polite)) == 0 and _polite_set(at_polite) == u_polite:
                    res.update(verdict="alt", similarity=1.0, best=a, message="That works! Another common way to say it: «%s»." % a)
                    return res

    # Another valid way: all words of an accepted reply in order, plus up to 3 extra real words
    for a in accepted:
        if "*" in str(a):
            continue
        a_core = _core(tokens(a))
        if len(a_core) == 0:
            continue
        extras = _extras_if_subsequence(a_core, u_core)
        # A limited answer is read by context_reply.gd, not as extra words (round 27); a verb with no subject is not an
        # extra word: "Blåbär sjunger nej." is not a "nej" with words added (_unframed_verb)
        if extras is not None and len(extras) <= 3 and _polarity(ut) != "mixed" and elliptic["kind"] == "" and not _unframed_verb(extras, ut, opts) and not _drill_extras(extras, opts, user_text, a_core):
            # Up to two words the lesson does not list are a name or a place, and are fine (0.9.81)
            ok = True
            unknown = 0
            for x in extras:
                if x in MEANING_CHANGERS:
                    ok = False
                elif len(vocab) > 0 and x not in vocab:
                    unknown += 1
            if unknown > 2:
                ok = False
            if ok:
                res.update(verdict="alt", similarity=1.0, best=a,
                           message="That works! Another common way to say it: «%s»." % a)
                return res

    # Spelling or speech-recognition noise
    if best_sim >= CLOSE_ENOUGH:
        res.update(verdict="close", message="Yes! Small difference only. It's written: «%s»." % best_plain)
        return res

    # A conversation, not a grammar drill (0.9.81): the meaning of a short answer counts, not one expected sentence
    # A verb the lesson never uses, in a sentence with no subject ("Nej, katten sjunger."): asked about, not counted (round 27)
    if not opts.get("strict", False) and _unmodelled_verb(ut, accepted, tokens(opts.get("npc_line", "")), opts):
        asked_line = opts.get("npc_line", "")
        res.update(verdict="unclear",
                   message="I'm not sure what you mean yet." + (" They asked: «%s»" % asked_line if asked_line != "" else ""))
        return res
    meant = {"kind": "", "place": "", "reply": best_plain}
    if not opts.get("strict", False):
        npc_line = opts.get("npc_line", "")
        if elliptic["kind"] != "":
            meant = {"kind": elliptic["kind"], "place": elliptic["detail"], "reply": best_plain, "limit": elliptic["kind"]}
        else:
            meant = _meaning(user_text, ut, accepted, best_plain, vocab, tokens(npc_line), is_yes_no_question(npc_line))
    if meant["kind"] == "unclear":
        asked = opts.get("npc_line", "")
        res.update(verdict="unclear",
                   message="I'm not sure what you mean yet." + (" They asked: «%s»" % asked if asked != "" else ""))
        return res
    if meant["kind"] != "":
        res.update(verdict="understood", best=meant["reply"],
                   detail={"word": meant["place"]} if meant["place"] != "" else {})
        if "limit" in meant:
            res["detail"]["limit"] = meant["limit"]
        res["message"] = "I understood what you meant."
        # The natural form is offered only when there is no place to answer (the talk answers a place), and only
        # when it is a rephrase of what the learner said: it shares a word with the answer (0.9.81). Not for a limited
        # answer (round 27).
        rephrase = _shares(_core(ut), _core(tokens(meant["reply"])))
        rephrased_kind = meant["kind"] in ("yes", "no", "order")
        if rephrased_kind and meant["place"] == "" and "limit" not in meant and rephrase and normalize(user_text) != normalize(meant["reply"]):
            res["message"] += " Here's a more natural way to say it: «%s»." % meant["reply"]
        return res

    # Missing words. Only words that are absent from the answer are named (0.9.81)
    missing = _absent(ut, bt)
    if len(missing) > 0 and _all_in(ut, bt):
        if len(missing) == 1 and missing[0] == "tack":
            res.update(verdict="close", message="Good! Adding [b]tack[/b] at the end makes it polite: «%s»." % best_plain)
            return res
        res.update(verdict="wrong", error_type="missing_word",
                   message="Nearly! You left out [b]%s[/b]: «%s»." % (", ".join(missing), best_plain))
        return res

    # The learner's words that the reply does not have are said in their own sentence, never joined to the
    # words left out (0.9.81). A word that is in the answer is never named as left out.
    left_out = _absent(ut, bt)
    wrong_words = _missing(bt, ut)
    yes_no = _yes_no_note(ut, bt)
    if yes_no == "" and 0 < len(left_out) <= 2 and len(wrong_words) <= 2:
        msg = "Nearly! You left out [b]%s[/b]: «%s»." % (", ".join(left_out), best_plain)
        if wrong_words:
            msg += " These do not fit this answer: %s." % _word_list(wrong_words)
        res.update(verdict="wrong", error_type="vocab", message=msg)
        return res

    skip = ["ja", "nej"] if yes_no != "" else []
    fixes, left, stray = _sort_mistakes(left_out, wrong_words, skip)
    lines = []
    if yes_no != "":
        lines.append(yes_no)
    lines.extend(fixes)
    missing_txt = _word_list(left)
    if missing_txt != "":
        lines.append("You left out %s." % missing_txt)
    stray_txt = _word_list(stray)
    if stray_txt != "":
        lines.append("These do not fit here: %s." % stray_txt)
    head = " ".join(lines)
    prefix = (head + " ") if head != "" else "Not quite. "
    # The way to say it that is shown has the same yes or no as the learner's words (round 21)
    shown = model_reply
    side = _polarity(ut)
    if side not in ("", "mixed") and _polarity(tokens(model_reply)) != side and _same_side(side, accepted):
        shown = _same_side_reply(side, accepted, model_reply)
    res.update(verdict="wrong", error_type="vocab", best=model_reply,
               message=prefix + ("Here is one way to say it: «%s». Listen once more, then try it yourself." % shown))
    return res


def is_success(result):
    return result["verdict"] in ("correct", "close", "alt", "understood")


def _other_word(typed, word, vocab):
    """A word the lesson knows that is not the reply's word ("nej" for "hej"): not a typo (round 20)."""
    return len(vocab) > 0 and typed in vocab and _no_dots(typed) != _no_dots(word)


def is_typo(typed, word):
    if _no_dots(typed) == _no_dots(word):
        return True
    shortest = min(len(typed), len(word))
    if shortest <= 2:
        return False
    d = levenshtein(typed, word)
    return d <= 1 or (shortest >= 6 and d <= 2)


def _no_dots(t):
    return t.replace("å", "a").replace("ä", "a").replace("ö", "o")


def _yes_no_note(ut, bt):
    if "nej" in ut and "ja" in bt and "ja" not in ut:
        return "You wrote [b]nej[/b] (no), but this reply needs [b]ja[/b] (yes)."
    if "ja" in ut and "nej" in bt and "ja" not in bt:
        return "You wrote [b]ja[/b] (yes), but this reply needs [b]nej[/b] (no)."
    return ""


def _sort_mistakes(missing, extra, skip):
    fixes, left, stray = [], [], []
    for m in missing:
        if m not in skip:
            left.append(m)
    for w in extra:
        if w not in skip:
            stray.append(w)
    i = 0
    while i < len(stray):
        paired = False
        for j in range(len(left)):
            if is_typo(stray[i], left[j]):
                fixes.append("«%s» should be «%s»." % (stray[i], left[j]))
                del stray[i]
                del left[j]
                paired = True
                break
        if not paired:
            i += 1
    return fixes, left, stray


def _word_list(words):
    shown = []
    for w in words:
        if len(shown) == 3:
            return ", ".join(shown) + " and more"
        shown.append("[b]%s[/b]" % w)
    return ", ".join(shown)


def _core(toks):
    return [t for t in toks if t not in FILLERS]


def _polite_set(toks):
    """The polite words of an answer, each once, sorted (round 20)."""
    out = []
    for t in toks:
        if t not in out:
            out.append(t)
    out.sort()
    return out


def _name_cue(text):
    """True if the words ask for a name: "heter" or "namn" (round 20)."""
    return any(t in ("heter", "namn") for t in tokens(text))


def _new_name_words(u, pattern, vocab):
    """True if a name slot takes only words the lesson does not teach (round 20). No vocabulary: nothing restricted."""
    if not vocab:
        return True
    left = list(tokens(pattern.replace("*", " ")))
    for t in tokens(u):
        if t in left:
            left.remove(t)
        elif t in vocab or t in FILLERS:
            return False
    return True


def _extras_if_subsequence(needle, hay):
    extras = []
    i = 0
    for t in hay:
        if i < len(needle) and t == needle[i]:
            i += 1
        else:
            extras.append(t)
    return extras if i == len(needle) else None


def _missing(user, target):
    pool = list(user)
    out = []
    for t in target:
        if t in pool:
            pool.remove(t)
        else:
            out.append(t)
    return out


def _all_in(user, target):
    return all(t in target for t in user)


def _absent(user, target):
    """The words of the reply that the answer does not have anywhere (0.9.81)."""
    return [t for t in _missing(user, target) if t not in user]


def _polarity(toks):
    """"yes", "no", "mixed" (both) or "" (neither) (0.9.81)."""
    yes = any(t in YES_WORDS for t in toks)
    no = any(t in NO_WORDS for t in toks)
    if yes and no:
        return "mixed"
    if yes:
        return "yes"
    return "no" if no else ""


def _unsure(toks):
    """True if the learner says they are not sure: "kanske", "inte säker", "vet inte" (0.9.81)."""
    for i, t in enumerate(toks):
        if t in UNSURE_WORDS:
            return True
        if t == "vet" and i + 1 < len(toks) and toks[i + 1] in ("inte", "ej"):
            return True
    return False


def _same_side(p, accepted):
    """True if an accepted reply (not a pattern) has the same yes or no as p (0.9.81)."""
    return any(_polarity(tokens(a)) == p for a in accepted if "*" not in str(a))


def _unframed_verb(extras, ut, opts):
    """True if the extra words hold a verb of the game and the sentence has no subject (round 27)."""
    verbs = opts.get("verbs", {})
    if len(verbs) == 0:
        return False
    if not any(str(x) in verbs for x in extras):
        return False
    return not any(w in SUBJECT_WORDS for w in ut)


def _unmodelled_verb(ut, accepted, asked, opts):
    """True if the learner says a verb of the game that the question and the replies never use, with no subject (round 27)."""
    verbs = opts.get("verbs", {})
    if len(verbs) == 0:
        return False
    known = set()
    for a in accepted:
        known.update(tokens(str(a)))
    has_verb = any(w in verbs and w not in asked and w not in known for w in ut)
    if not has_verb:
        return False
    return not any(w in SUBJECT_WORDS for w in ut)


def _same_side_reply(p, accepted, fallback):
    for a in accepted:
        if "*" not in str(a) and _polarity(tokens(a)) == p:
            return a
    return fallback


def is_yes_no_question(line):
    """True if the line ends on a yes/no question: its last sentence starts with a verb and then its subject (round 26)."""
    s = line.strip()
    if not s.endswith("?"):
        return False
    head = s[:-1]
    cut = max(head.rfind("."), head.rfind("!"), head.rfind("?"))
    seg = head[cut + 1:] if cut >= 0 else head
    f = tokens(seg)
    return len(f) >= 2 and f[0] not in WH_WORDS and f[0] not in CONNECTIVE_WORDS and "eller" not in f and f[1] in SUBJECT_WORDS


def yes_no_of(user_text):
    """"yes" or "no" when the reply is only that, else "" (round 26)."""
    p = _polarity(tokens(user_text))
    return p if p in ("yes", "no") else ""


def _plain_no(ut):
    """True if the words are a plain "no" with polite, linking, yes, no and decline words only (round 26)."""
    has_no = False
    for t in ut:
        if t in NO_WORDS:
            has_no = True
        elif not (t in FILLERS or t in LINKING_WORDS or t in YES_WORDS or t in DECLINE_WORDS):
            return False
    return has_no


def _shares(a, b):
    return any(t in b for t in a)


def _meaning(user_text, ut, accepted, best_plain, vocab, asked, asks_yes_no=False):
    """Reads the meaning of a short answer in a talk (0.9.81). Returns {kind, place, reply}; see the GDScript."""
    out = {"kind": "", "place": "", "reply": best_plain}
    bt = tokens(best_plain)
    uc = _core(ut)
    bc = _core(bt)
    p_user = _polarity(ut)
    if _unsure(ut) or p_user == "mixed":
        out["kind"] = "unclear"
        return out
    # Round 26: a plain "nej" to a yes/no question is understood, even where no accepted reply says no (see the GDScript)
    if asks_yes_no and p_user == "no" and _plain_no(ut) and not _same_side(p_user, accepted):
        out["kind"] = "no"
        return out
    if p_user != "" and _same_side(p_user, accepted) and len(_missing(bc, uc)) <= MAX_EXTRA_WORDS:
        out["place"] = _place(user_text, ut, bc, asked)
        # "Ja, i Arizona" contradicts "Har du familj här i Sverige?": asked about. "Ja från Arizona" is understood (0.9.84)
        if out["place"] != "" and p_user == "yes" and _place_is_location(ut, bc, asked):
            out["place"] = ""
            out["kind"] = "unclear"
            return out
        out["kind"] = p_user
        out["reply"] = best_plain if _polarity(bt) == p_user else _same_side_reply(p_user, accepted, best_plain)
        return out
    if len(vocab) > 0 and _slot(uc, bc, vocab, asked):
        out["kind"] = "slot"
        out["place"] = _place(user_text, ut, bc, asked)
        return out
    if _shares(uc, bc) and len(uc) == len(bc) and sorted(uc) == sorted(bc) and uc != bc:
        # The same words in another order: "På konditoriet, där borta" for "Där borta, på konditoriet" (0.9.81)
        out["kind"] = "order"
        return out
    if not _shares(uc, bc) and (p_user == "" or _polarity(bt) == ""):
        out["kind"] = "unclear"
    return out


def _slot(uc, bc, vocab, asked):
    """True if the answer is the reply with one middle part swapped for a name or place the lesson does not
    list (0.9.81). See the GDScript for the rules."""
    start = 0
    while start < len(uc) and start < len(bc) and uc[start] == bc[start]:
        start += 1
    end = 0
    while end < len(uc) - start and end < len(bc) - start and uc[len(uc) - 1 - end] == bc[len(bc) - 1 - end]:
        end += 1
    mid_u = uc[start:len(uc) - end]
    mid_b = bc[start:len(bc) - end]
    if len(mid_u) == 0 or len(mid_b) == 0 or len(mid_u) > 3:
        return False
    unknown = 0
    place_word = False
    for t in mid_u:
        if t in MEANING_CHANGERS or t in YES_WORDS or t in NO_WORDS:
            return False
        if t in PLACE_WORDS:
            place_word = True
        elif t in vocab:
            return False
        else:
            unknown += 1
    if unknown == 0:
        return False
    if start + end >= 1:
        return True
    return place_word and ("var" in asked or "vart" in asked)


def _place(user_text, ut, reply_core, asked):
    """The place after "från" or "i" ("från Arizona"), with a capital, or "" (0.9.81)."""
    i = _place_at(ut, reply_core, asked)
    if i < 0:
        return ""
    raw = _raw_word(user_text, ut[i + 1])
    if raw == raw.upper():
        raw = raw.lower()
    return raw[:1].upper() + raw[1:]


def _place_at(ut, reply_core, asked):
    """Index of the place word that the place follows, or -1 (0.9.84). Mirrors _place_at in answer_checker.gd."""
    for i in range(len(ut) - 1):
        if ut[i] not in PLACE_WORDS:
            continue
        w = ut[i + 1]
        if w in FILLERS or w in LINKING_WORDS or w in PLACE_WORDS or w in reply_core or w in asked or w in YES_WORDS or w in NO_WORDS:
            continue
        return i
    return -1


def _place_is_location(ut, reply_core, asked):
    """True if the place says where someone is ("i Arizona"), or the line asks where (var, vart) (0.9.84)."""
    if "var" in asked or "vart" in asked:
        return True
    i = _place_at(ut, reply_core, asked)
    return i >= 0 and ut[i] in ("i", "på")


def _same_words(a, b):
    """True if the two answers have the same words in any order, not counting the polite ones (0.9.84)."""
    x = _core(tokens(a))
    y = _core(tokens(b))
    return len(x) > 0 and sorted(x) == sorted(y)


def _shared_words(a, b):
    """How many of the answer's words (not the small polite ones) the reply also has (0.9.84)."""
    reply_words = _core(tokens(b))
    return sum(1 for t in _core(tokens(a)) if t in reply_words)


def _raw_word(user_text, word):
    for raw in user_text.split():
        if normalize(_bare(raw)) == word:
            return _bare(raw)
    return word


def _bare(raw):
    s = raw.strip()
    while len(s) > 0 and s[0] in EDGE_PUNCT:
        s = s[1:]
    while len(s) > 0 and s[-1] in EDGE_PUNCT:
        s = s[:-1]
    return s


def _typo_match(ut, accepted, vocab):
    for a in accepted:
        if "*" in str(a):
            continue
        at = tokens(a)
        for u, t in ((ut, at), (_core(ut), _core(at))):
            if len(u) == 0 or len(u) != len(t):
                continue
            fixes = []
            ok = True
            for i in range(len(u)):
                if u[i] == t[i]:
                    continue
                if is_typo(u[i], t[i]) and not _other_word(u[i], t[i], vocab):
                    fixes.append("«%s» → [b]%s[/b]" % (u[i], t[i]))
                else:
                    ok = False
                    break
            if ok and fixes:
                return {"best": a, "fixes": fixes}
    return {}


def _drill_extras(extras, opts, user_text, a_core):
    """Port of AnswerChecker._drill_extras (round 21): in a grammar drill an extra content word in the answer's own
    sentence is not another answer; words after a full stop that ends the complete answer are a remark."""
    if not (opts or {}).get("strict", False):
        return False
    if all(x in FILLERS for x in extras):
        return False
    head = user_text
    for mark in (".", "!", "?"):
        parts = head.split(mark)
        head = parts[0] if parts else ""
    if head == user_text:
        return True
    return " ".join(_core(tokens(head))) != " ".join(a_core)


def _praise(u):
    options = ["Perfect!", "Exactly right!", "Great, that's natural Swedish!", "Yes! Well said."]
    return options[sum(ord(c) for c in u) % len(options)]


# ---------------------------------------------------------------- drift guard

# ---- context_reply.gd (round 27): a port of scripts/core/context_reply.gd. It reads a short answer that leaves words
# out, against the yes/no question the NPC just asked. Its own word lists are kept apart (CTX_) from the checker's.
CTX_LIMIT_WORDS = ["bara", "endast", "enbart"]
CTX_ALSO_WORDS = ["också", "ocksa", "dessutom"]
CTX_DEGREE_WORDS = ["lite", "ibland", "ganska"]
CTX_YES_WORDS = ["ja", "jo", "visst", "absolut", "gärna", "garna"]
CTX_NO_WORDS = ["nej", "nä", "inte", "ingen", "inget", "inga", "aldrig"]
CTX_UNSURE_WORDS = ["kanske", "tveksamt", "hm", "hmm", "säker"]
CTX_ALL_SUBJECTS = ["jag", "du", "vi", "ni", "han", "hon", "man", "de", "den", "det"]
CTX_DETERMINERS = ["en", "ett", "några", "något", "någon", "det", "den", "de"]
CTX_WH_WORDS = ["vad", "var", "när", "vem", "vilken", "vilket", "vilka", "hur", "varför", "vart", "varifrån"]
CTX_CONNECTIVE_WORDS = ["och", "men", "eller", "så", "ju", "alltså", "ja", "nej", "jo", "hm"]
CTX_FUNCTION_WORDS = ["och", "att", "som", "med", "till", "av", "för", "tack", "tackar", "hej", "okej", "ursäkta", "men", "ju", "då", "va"]
CTX_ABILITY_VERBS = ["kan", "vill", "ska", "får", "gillar", "tycker", "älskar", "orkar"]
CTX_TIME_WORDS = ["idag", "imorgon", "ikväll", "nu", "varje", "lördag", "söndag", "måndag", "tisdag", "onsdag", "torsdag", "fredag", "morgon", "kväll", "helg", "helgen", "vecka", "dag", "timme", "förmiddag", "eftermiddag"]
CTX_PLACE_TIME_WORDS = ["på", "i", "efter", "under", "vid", "om"]
CTX_MAX_DETAIL_WORDS = 3
CTX_MAX_UNKNOWN_WORDS = 2


def ctx_tokens(text):
    """tokens_of(): the words of a line, lowercase, punctuation taken away; å ä ö kept."""
    s = text.lower()
    for ch in [".", ",", "!", "?", ";", ":", "\"", "«", "»", "(", ")", "…", "–", "—"]:
        s = s.replace(ch, " ")
    return s.split()


def ctx_question_of(line):
    """question_of(): the words of the last sentence of an NPC's line, when the line ends on a question. [] otherwise."""
    s = line.strip()
    if not s.endswith("?"):
        return []
    cut = -1
    for i in range(len(s) - 1):
        if s[i] in [".", "!", "?"]:
            cut = i
    return ctx_tokens(s[cut + 1:])


def ctx_read(frag, question, verbs=None, vocab=None):
    """read(): {kind, detail} for a fragment read against the question (see context_reply.gd). kind "" = not elliptical."""
    verbs = verbs or {}
    vocab = vocab or {}
    none = {"kind": "", "detail": ""}
    unclear = {"kind": "unclear", "detail": ""}
    if len(question) < 2:
        return none
    q_verb = str(question[0])
    if q_verb in CTX_WH_WORDS or q_verb in CTX_CONNECTIVE_WORDS or ("eller" in question) or not (question[1] in CTX_ALL_SUBJECTS):
        return none
    asked = [str(q) for q in question[2:]]
    yes = no = limit = also = degree = False
    content = []
    rest = []
    for w in frag:
        word = str(w)
        if word in CTX_ALL_SUBJECTS or word in CTX_DETERMINERS or word in CTX_UNSURE_WORDS:
            return none
        if word in CTX_YES_WORDS:
            yes = True
        elif word in CTX_NO_WORDS:
            no = True
        elif word in CTX_LIMIT_WORDS:
            limit = True
        elif word in CTX_ALSO_WORDS:
            also = True
        elif word in CTX_DEGREE_WORDS:
            degree = True
        elif word in CTX_FUNCTION_WORDS:
            pass
        else:
            content.append(word)
            if word not in asked:
                rest.append(word)
    if yes and no:
        return none

    if also:
        if len(rest) > 0:
            return unclear
        if len(content) > 0 and not no:
            return {"kind": "yes", "detail": ""}
        return none

    if not limit:
        if degree and len(content) == 0 and not no:
            return {"kind": "yes", "detail": ""}
        return none

    if len(rest) == 0:
        if len(content) == 0 and not degree:
            return unclear
        if no and degree:
            return unclear
        if no:
            return none
        return {"kind": "yes", "detail": ""}

    if len(rest) > CTX_MAX_DETAIL_WORDS:
        return unclear
    unknown = 0
    detail = ""
    condition = False
    for word in rest:
        if word in verbs:
            return unclear
        if len(vocab) > 0 and word not in vocab:
            unknown += 1
        if word in CTX_TIME_WORDS or word in CTX_PLACE_TIME_WORDS:
            condition = True
        detail = (detail + " " + word) if detail != "" else word
    if unknown > CTX_MAX_UNKNOWN_WORDS:
        return unclear

    ability = q_verb in CTX_ABILITY_VERBS
    if yes:
        if condition:
            return {"kind": "yes", "detail": detail}
        if ability:
            return unclear
        return {"kind": "yes", "detail": detail}
    if no:
        return {"kind": "no", "detail": detail}
    if condition:
        return {"kind": "yes", "detail": detail}
    if ability:
        return {"kind": "no", "detail": detail}
    return {"kind": "limit", "detail": detail}


def ctx_reply(kind, detail):
    """reply(): what the talk says back to a limited answer. Swedish and English."""
    if kind == "limit":
        return {"sv": "Okej, bara «" + detail + "».", "en": "Okay, only “" + detail + "”."}
    if kind == "no":
        return {"sv": "Okej, då bara «" + detail + "».", "en": "Okay, then only “" + detail + "”."}
    if kind == "yes":
        if detail == "":
            return {"sv": "Okej, bra!", "en": "Okay, good!"}
        return {"sv": "Okej, «" + detail + "» då.", "en": "Okay, “" + detail + "” then."}
    return {"sv": "", "en": ""}


def _gd_value(src, name):
    """The value of a constant, typed or not: `const NAME: Array = [...]` and `const NAME := ...` (round 27)."""
    m = re.search(r'^const %s\s*(?::\s*\w+)?\s*:?=\s*(.+)$' % name, src, re.M)
    return m.group(1).strip() if m else None


def _gd_constant(src, name):
    m = re.search(r'^const %s\s*:?=\s*(.+)$' % name, src, re.M)
    return m.group(1).strip() if m else None


def check_port_drift():
    """Fails (returns a list of problems) if the .gd files no longer match this port."""
    problems = []
    checker = open(CHECKER_GD, encoding="utf-8").read()
    text_util = open(TEXT_UTIL_GD, encoding="utf-8").read()

    if abs(float(_gd_constant(checker, "CLOSE_ENOUGH")) - CLOSE_ENOUGH) > 1e-9:
        problems.append("CLOSE_ENOUGH differs from answer_checker.gd")
    fillers = re.findall(r'"([^"]*)"', _gd_constant(checker, "FILLERS"))
    if fillers != FILLERS:
        problems.append("FILLERS differ: %s" % fillers)
    changers = re.findall(r'"([^"]*)"', _gd_constant(checker, "MEANING_CHANGERS"))
    if changers != MEANING_CHANGERS:
        problems.append("MEANING_CHANGERS differ: %s" % changers)
    punct = re.search(r'const PUNCT := "(.*)"', text_util)
    gd_punct = punct.group(1).replace('\\"', '"') if punct else None
    if gd_punct != PUNCT:
        problems.append("PUNCT differs from text_util.gd: %r" % gd_punct)

    # Word lists and numbers read by the meaning check (0.9.81)
    lists = {"YES_WORDS": YES_WORDS, "NO_WORDS": NO_WORDS, "UNSURE_WORDS": UNSURE_WORDS,
             "PLACE_WORDS": PLACE_WORDS, "LINKING_WORDS": LINKING_WORDS,
             # round 26: the yes/no question and the plain decline
             "WH_WORDS": WH_WORDS, "SUBJECT_WORDS": SUBJECT_WORDS, "CONNECTIVE_WORDS": CONNECTIVE_WORDS,
             "DECLINE_WORDS": DECLINE_WORDS}
    for name, mine in lists.items():
        gd_list = re.findall(r'"([^"]*)"', _gd_constant(checker, name) or "")
        if gd_list != mine:
            problems.append("%s differs: %s" % (name, gd_list))
    if int(_gd_constant(checker, "MAX_EXTRA_WORDS") or -1) != MAX_EXTRA_WORDS:
        problems.append("MAX_EXTRA_WORDS differs from answer_checker.gd")
    edge = re.search(r'const EDGE_PUNCT := "(.*)"', checker)
    if not edge or edge.group(1).replace('\\"', '"') != EDGE_PUNCT:
        problems.append("EDGE_PUNCT differs from answer_checker.gd")
    clarify = re.search(r'const CLARIFY_SV := "(.*)"', checker)
    if not clarify or clarify.group(1) != CLARIFY_SV:
        problems.append("CLARIFY_SV differs from answer_checker.gd")
    # The words a * may not start with are shared by text_util.gd and the port (0.9.81)
    wild = re.search(r'var word: String = "\(\?!\(\?:([^)]*)\)', text_util)
    gd_wild = wild.group(1).split("|") if wild else None
    if gd_wild != WILDCARD_EXCLUDED:
        problems.append("wildcard word list differs between text_util.gd (%s) and the port" % gd_wild)

    ported = {"check", "is_success", "is_typo", "_yes_no_note", "_sort_mistakes", "_word_list", "_core", "_sorted",
              "_extras_if_subsequence", "_missing", "_all_in", "_typo_match", "_praise", "_no_dots",
              "_absent", "_polarity", "_unsure", "_same_side", "_same_side_reply", "_shares", "_meaning",
              "_slot", "_place", "_place_at", "_place_is_location", "_shared_words", "_same_words", "_raw_word", "_bare",
              "_polite_set", "_name_cue", "_new_name_words", "_other_word", "_drill_extras",
              "is_yes_no_question", "yes_no_of", "_plain_no", "_unframed_verb", "_unmodelled_verb"}
    gd_funcs = set(re.findall(r"^static func (\w+)\(", checker, re.M))
    # _sorted is inlined as sorted() in the port
    for name in sorted(gd_funcs - ported - {"_sorted"}):
        problems.append("answer_checker.gd has func %s that the port does not cover" % name)
    tu_funcs = set(re.findall(r"^static func (\w+)\(", text_util, re.M))
    for name in ("normalize", "tokens", "levenshtein", "similarity", "pattern_regex"):
        if name not in tu_funcs:
            problems.append("text_util.gd no longer has func %s, which the port uses" % name)
    # round 27: context_reply.gd, read against the NPC's question (ported as the CTX_ names above)
    ctx = open(CONTEXT_GD, encoding="utf-8").read()
    ctx_lists = {"LIMIT_WORDS": CTX_LIMIT_WORDS, "ALSO_WORDS": CTX_ALSO_WORDS, "DEGREE_WORDS": CTX_DEGREE_WORDS,
                 "YES_WORDS": CTX_YES_WORDS, "NO_WORDS": CTX_NO_WORDS, "UNSURE_WORDS": CTX_UNSURE_WORDS,
                 "ALL_SUBJECTS": CTX_ALL_SUBJECTS, "DETERMINERS": CTX_DETERMINERS, "WH_WORDS": CTX_WH_WORDS,
                 "CONNECTIVE_WORDS": CTX_CONNECTIVE_WORDS, "FUNCTION_WORDS": CTX_FUNCTION_WORDS,
                 "ABILITY_VERBS": CTX_ABILITY_VERBS, "TIME_WORDS": CTX_TIME_WORDS,
                 "PLACE_TIME_WORDS": CTX_PLACE_TIME_WORDS}
    for name, mine in ctx_lists.items():
        gd_list = re.findall(r'"([^"]*)"', _gd_value(ctx, name) or "")
        if gd_list != mine:
            problems.append("context_reply.gd %s differs: %s" % (name, gd_list))
    for name, mine in {"MAX_DETAIL_WORDS": CTX_MAX_DETAIL_WORDS, "MAX_UNKNOWN_WORDS": CTX_MAX_UNKNOWN_WORDS}.items():
        if int(_gd_value(ctx, name) or -1) != mine:
            problems.append("context_reply.gd %s differs from the port" % name)
    ctx_ported = {"tokens_of": "ctx_tokens", "question_of": "ctx_question_of", "read": "ctx_read", "reply": "ctx_reply"}
    for name in sorted(set(re.findall(r"^static func (\w+)\(", ctx, re.M)) - set(ctx_ported)):
        problems.append("context_reply.gd has func %s that the port does not cover" % name)
    if "ContextReply := preload" not in checker or "ContextReply := preload" not in open(os.path.join(ROOT, "scripts", "core", "dialogue.gd"), encoding="utf-8").read():
        problems.append("answer_checker.gd or dialogue.gd no longer preloads context_reply.gd")
    return problems


if __name__ == "__main__":
    probs = check_port_drift()
    for p in probs:
        print("DRIFT:", p)
    print("Port matches answer_checker.gd and text_util.gd" if not probs else "%d drift problem(s)" % len(probs))
    sys.exit(1 if probs else 0)
