#!/usr/bin/env python3
"""Regression suite for meaning in the conversation checker (0.9.81).

The brief: the game misread an understandable answer. Fatima asks "Har du familj här i Sverige?"; the player says
"nej, de är från arizona"; the game said "Nearly! You left out hemma and från. Arizona does not fit here." The
engine must read the meaning: a yes or no with extra words is understood, a name or a place is not rejected, a
word the learner typed is never reported as left out, an unclear answer is asked about in character, and a grammar
drill stays strict.

What is run here: the answer checker (checker_port.py, the Python port of answer_checker.gd, checked against it by
check_port_drift()), the exchanges from data/sv/exchanges.json for every NPC, and the dialogue engine for free talk.
The lesson path is driven the way conversation_panel.gd _lesson_turn does it. Godot is not run here.

Run:  python3 tools/test_understanding.py        (add -v to print the replies and the coverage)
"""
import json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td  # loads and transpiles dialogue.gd
import checker_port as cp   # the answer checker, ported (see check_port_drift)

ROOT = td.ROOT
ENG = td.load_engine()
D = os.path.join(ROOT, "data", "sv")
EXCH = json.load(open(os.path.join(D, "exchanges.json"), encoding="utf-8"))["exchanges"]
EX = {e["id"]: e for e in EXCH}
CHAT = json.load(open(os.path.join(D, "chat.json"), encoding="utf-8"))
LEX = json.load(open(os.path.join(D, "lexicon.json"), encoding="utf-8"))
VOCAB = {cp.normalize(f) for w in LEX["words"] for f in w["forms"]}
FAILS = []
REPORT = []
VERBOSE = "-v" in sys.argv
SUCCESS = ("correct", "close", "alt", "understood")

FATIMA_Q = "Har du familj här i Sverige?"
FATIMA_ACCEPTED = EX["fatima_family"]["replies"]
FATIMA_MODEL = EX["fatima_family"]["model_reply"]
FATIMA_DETAIL = EX["fatima_family"]["detail_reply"]
FATIMA_DETAIL_EN = EX["fatima_family"]["detail_reply_en"]


def check(name, cond, detail=""):
    REPORT.append(("PASS" if cond else "FAIL", name, detail))
    if not cond:
        FAILS.append(name)


def opts_for(exchange):
    """What conversation_panel.gd _check_opts gives: a grammar drill (grammar_* skill, or strict) is strict."""
    strict = bool(exchange.get("strict", False)) or any(str(s).startswith("grammar_") for s in exchange.get("skills", []))
    return {"strict": strict, "npc_line": exchange.get("npc_line", "")}


def reply_list(exchange):
    """The accepted replies as the checker sees them: a * is a pattern, not a word."""
    return [str(r) for r in exchange["replies"]]


def model_of(exchange):
    """The model reply with the learner's name and the NPC's name filled in, as the player would see it."""
    return exchange["model_reply"].replace("{me}", "Anna").replace("{npc}", "Fatima")


def fresh_state():
    """A new dialogue state and context, as the panel has at the start of a talk (test_conversation.fresh)."""
    return ENG["new_state"](), td.ctx_for("astrid", at_work=False, name="Liv")


def panel_lines(text, exchange, st, ctx):
    """The parts the panel judges and their moves (conversation_panel._lesson_turn, rounds 19 and 20), in the panel's
    order: the whole line when the checker accepts it and no part of it asks anything; then, in a grammar drill, the
    whole line when a part is a remark the drill does not ask for; then each part's moves, where a drill's own words
    have none (they are the answer, not a request)."""
    accepted, model = reply_list(exchange), model_of(exchange)
    opts = opts_for(exchange)
    whole = cp.check(text, accepted, model, VOCAB, opts)
    pieces = [str(c) for c in ENG["clauses"](text)]
    moved = [ENG["moves_of"](c, st, ctx) for c in pieces]
    answer_only = all(ENG["is_answer_only"](ms) for ms in moved)
    asks = any(ENG["asks"](c, text) for c in pieces)
    if whole["verdict"] in ("correct", "close", "alt") and (answer_only or not asks):
        pieces = [text]
    # round 21: a talk line that opens with a yes, a no or a greeting, then asks for something else or says thanks, is cut
    # after its opening word (the panel's lead cut)
    if not opts.get("strict", False) and len(pieces) == 1 and whole["verdict"] not in ("correct", "close", "alt"):
        cut = ENG["lead_split"](text, st, ctx)
        # Only when the opening word is itself a right answer: "Ja tack, tack" to "Akta dig för stenen!" is not cut
        if len(cut) > 0 and cp.is_success(cp.check(str(cut[0]), accepted, model, VOCAB, opts)):
            pieces = [str(c) for c in cut]
    drill = bool(opts.get("strict", False))
    reply_words = ENG["reply_words"](accepted)
    drill_whole = False
    if drill:
        for c in pieces:
            if not ENG["drill_part_ok"](c, reply_words, text):
                drill_whole = True
        if drill_whole:
            pieces = [text]
    moves = []
    for c in pieces:
        found = ENG["moves_of"](c, st, ctx)
        if drill:
            found = ENG["drill_moves"](c, found, reply_words, drill_whole)
        moves.append(found)
    return pieces, moves


def answer_clause_verdict(text, exchange, opts):
    """The verdict of the answer in a turn, as conversation_panel._lesson_turn judges it: the parts from panel_lines,
    each checked, then Dialogue.split_lesson_turn gives the answer: the clause that is right, or, when none is, the
    joined clauses that are neither a follow-up nor small talk. The answer as a whole is judged, so the message names
    only words the learner did not say (no leak from a phatic clause such as "Okej.")."""
    accepted, model = reply_list(exchange), model_of(exchange)
    st, ctx = fresh_state()
    texts, moves = panel_lines(text, exchange, st, ctx)
    verdicts = [cp.is_success(cp.check(c, accepted, model, VOCAB, opts)) for c in texts]
    split = ENG["split_lesson_turn"](texts, moves, verdicts)
    if split["answer"] == "":
        return {"verdict": "side", "message": "", "detail": {}}
    judged = str(split["ok_clause"]) if split["answer_ok"] else str(split["answer"])
    return cp.check(judged, accepted, model, VOCAB, opts)


def left_out_words(message):
    """Words that a message says were left out."""
    out = []
    for group in re.findall(r"You left out \[b\](.*?)\[/b\]", message):
        out.extend(w.strip() for w in group.split(","))
    return out


def run(text, exchange=None, accepted=None, model=None, opts=None):
    if exchange is not None:
        accepted = reply_list(exchange) if accepted is None else accepted
        model = exchange["model_reply"] if model is None else model
        opts = opts_for(exchange) if opts is None else opts
    return cp.check(text, accepted or FATIMA_ACCEPTED, model or FATIMA_MODEL, VOCAB, opts or {"npc_line": FATIMA_Q})


def reaction_for(result, exchange):
    """conversation_panel.gd _detail_reaction, mirrored: the place the learner named, filled into detail_reply."""
    word = str(result.get("detail", {}).get("word", ""))
    if word == "" or "detail_reply" not in exchange:
        return None
    return {"sv": exchange["detail_reply"].replace("{place}", word),
            "en": exchange.get("detail_reply_en", "").replace("{place}", word)}


# ---------------------------------------------------------------- 1. the Fatima example

def fatima_example():
    print("\n== 1. Fatima: the example from the brief")
    r = run("nej, de är från arizona")
    check("example: understood, not 'wrong'", r["verdict"] == "understood", r["verdict"] + " " + r["message"])
    check("example: the message says the answer is understood", "I understood what you meant" in r["message"], r["message"])
    check("example: never 'left out' a word the learner typed", not left_out_words(r["message"]), r["message"])
    check("example: 'does not fit' is not joined to a left-out word", " and [b]" not in r["message"], r["message"])
    check("example: the learner's place is taken, with a capital", r["detail"] == {"word": "Arizona"}, str(r["detail"]))
    rx = reaction_for(r, EX["fatima_family"])
    check("example: the reply answers the place in character",
          rx is not None and rx["sv"] == "Aha, din familj kommer från Arizona. Bor de kvar där?", str(rx))
    check("example: the English reply follows the same words",
          rx is not None and rx["en"] == "Oh, your family comes from Arizona. Do they still live there?", str(rx))
    check("example: the reply does not claim they live in Arizona",
          rx is not None and "bor de kvar där" in rx["sv"].lower() and "bor i arizona" not in rx["sv"].lower(), str(rx))
    check("example: no 'natural way' correction when there is a place to answer",
          "natural way" not in r["message"], r["message"])


def fatima_variants():
    print("\n== 2. Fatima: equivalent answers (capitals, spelling, other words for no, family from a place)")
    cases = [
        ("Nej, de är från Arizona.", "understood", "Arizona"),
        ("NEJ, DE ÄR FRÅN ARIZONA", "understood", "Arizona"),
        ("nej de ar fran arizona", "understood", "Arizona"),
        ("Nej, de är från Arizona!", "understood", "Arizona"),
        ("Nej, min familj kommer från Arizona", "understood", "Arizona"),
        ("Nej, de bor i Arizona", "understood", "Arizona"),
        ("Nej, de är i Arizona", "understood", "Arizona"),
        ("nej de är från ARIZONA", "understood", "Arizona"),
        ("Nej, min syster bor i Uppsala", "understood", "Uppsala"),
        ("nej, de är från arizona. och du?", "understood", "Arizona"),
        ("Nej, de är hemma", "correct", ""),
        ("Nej, inte här", "correct", ""),
        ("nej inte här", "correct", ""),
        ("Nej", "correct", ""),
        ("Nej, de finns inte här", "alt", ""),
        ("Nej, de bor inte här", "alt", ""),
    ]
    for text, want, place in cases:
        r = run(text)
        ok = r["verdict"] == want and (r.get("detail", {}).get("word", "") == place)
        check("variant %r -> %s%s" % (text, want, (" (%s)" % place) if place else ""), ok, r["verdict"] + " " + str(r["detail"]))
        check("variant %r never says a typed word is left out" % text, not left_out_words(r["message"]), r["message"])


def fatima_natural():
    print("\n== 3. Fatima: a short no gets a more natural form, separate from 'understood'")
    r = run("Nej, hemma")
    check("a no with a word more is accepted (the lesson's own 'Nej.' with a word added)", r["verdict"] in SUCCESS, r["verdict"])
    r = run("Nej, min familj bor nu i ett annat land")
    check("a no in other words: understood, its own sentence, then the natural form",
          r["verdict"] == "understood" and "I understood what you meant." in r["message"]
          and "Here's a more natural way to say it: «Nej, de är hemma.»" in r["message"], r["message"])
    r = run("Ja, de bor här")
    check("yes with no rephrase to share: no natural form is invented",
          "natural way" not in r["message"], r["message"])


def fatima_unclear():
    print("\n== 4. Fatima: truly unclear answers are asked about, not judged")
    for text in ["Kanske.", "Jag vet inte.", "Mamma?", "Blåbär", "Hm.", "Nej, jag vet inte", "Ja, nej", "Ja, de är inte hemma"]:
        r = run(text)
        check("unclear, not accepted: %r" % text, r["verdict"] == "unclear" and not cp.is_success(r), r["verdict"])
        check("unclear, asks the question again: %r" % text, FATIMA_Q in r["message"], r["message"])
    r = run("Nej, de är inte hemma")
    check("a no in other words ('not at home') is still a no: understood",
          r["verdict"] == "understood", r["verdict"] + " " + r["message"])
    r = run("Ja, de är i Arizona")
    check("a yes with a place could mean two things: asked about, not accepted",
          r["verdict"] == "unclear", r["verdict"] + " " + r["message"])
    check("unclear is not counted as a success", not cp.is_success({"verdict": "unclear"}), "")
    r = run("Nej, de är inte i Sverige nu")
    check("a no that names a place the question already names: understood, and that place is not news",
          r["verdict"] == "understood" and r["detail"] == {}, r["verdict"] + " " + str(r["detail"]))


def fatima_yes_no_kept():
    print("\n== 5. Yes/no mix-ups still get the explanation (the followups stay consistent)")
    ex = EX["shop_new"]
    r = run("Nej, jag är inte ny här.", exchange=ex, opts={"strict": False, "npc_line": ex["npc_line"]})
    check("a no where the reply needs a yes: explained, not accepted",
          r["verdict"] == "wrong" and "needs" in r["message"] and "ja" in r["message"].lower(), r["verdict"] + " " + r["message"])
    check("that explanation does not claim a left-out word", not left_out_words(r["message"]), r["message"])


# ---------------------------------------------------------------- 6. names, places, follow-ups, other NPCs

def names_and_places():
    print("\n== 6. Names (greeting) and places in other exchanges")
    ex = EX["greet_name"]
    for text in ["Anna", "Anna Lind", "Jag heter Anna", "hej, jag heter anna", "Mitt namn är Sara"]:
        r = run(text, exchange=ex, opts={"strict": False, "npc_line": ex["npc_line"]})
        check("name accepted: %r" % text, r["verdict"] in SUCCESS, r["verdict"] + " " + r["message"])
    r = run("Vet inte", exchange=ex, opts={"strict": False, "npc_line": ex["npc_line"]})
    check("'Vet inte' is not read as a name", not cp.is_success(r), r["verdict"])

    ex = EX["ingrid_where"]
    for text, want in [("Jag bor i Göteborg.", "understood"), ("I Göteborg", "understood"),
                       ("Jag bor i Arizona", "understood"), ("Nära stationen.", "correct")]:
        r = run(text, exchange=ex, opts={"strict": False, "npc_line": ex["npc_line"]})
        check("place answer %r -> %s" % (text, want), r["verdict"] == want, r["verdict"] + " " + r["message"])
    r = run("Jag bor i stationen", exchange=ex, opts={"strict": False, "npc_line": ex["npc_line"]})
    check("a word the lesson knows is not taken as a place", not cp.is_success(r), r["verdict"])
    check("...and what is wrong is named, without naming a word that is there",
          not left_out_words(r["message"]) or all(w not in cp.tokens("Jag bor i stationen") for w in left_out_words(r["message"])),
          r["message"])


def followups_and_other_npcs():
    print("\n== 7. Every NPC exchange: the reply, its capitals, no punctuation, an answer plus a follow-up")
    counted = {"exchanges": 0, "npcs": set(), "lesson_strict": 0, "lesson_talk": 0}
    for ex in EXCH:
        counted["exchanges"] += 1
        counted["npcs"].add(ex["npc"])
        counted["lesson_strict" if opts_for(ex)["strict"] else "lesson_talk"] += 1
        acc = reply_list(ex)
        model = model_of(ex)
        opts = opts_for(ex)
        for text in [model, model.upper(), re.sub(r"[.,!?]", "", model)]:
            r = run(text, exchange=ex, accepted=acc, model=model, opts=opts)
            check("%s: own reply accepted (%r)" % (ex["id"], text), cp.is_success(r), r["verdict"] + " " + r["message"])
        if not opts["strict"]:
            follow = model.rstrip(".!?") + ". Hur mår du?"
            r = answer_clause_verdict(follow, ex, opts)
            check("%s: the answer before a follow-up question is accepted" % ex["id"], cp.is_success(r), r["verdict"] + " " + r["message"])
        r = answer_clause_verdict(model + " Och du?", ex, opts)
        check("%s: the answer before 'Och du?' is accepted" % ex["id"], cp.is_success(r), r["verdict"] + " " + r["message"])
        r = answer_clause_verdict(model + " Jag är trött.", ex, opts)
        check("%s: the answer before a remark about oneself is accepted" % ex["id"], cp.is_success(r),
              r["verdict"] + " " + r["message"])
        r = run(model.rstrip(".!?") + ", tack!", exchange=ex, accepted=acc, model=model, opts=opts)
        check("%s: a polite 'tack' at the end is not a word-order mistake (%r)" % (ex["id"], model.rstrip(".!?") + ", tack!"),
              r["error_type"] != "word_order", r["verdict"] + " " + r["message"])
    counted["npcs"] = len(counted["npcs"])
    REPORT.append(("INFO", "coverage", "%d exchanges, %d NPCs, %d talk, %d drills" % (
        counted["exchanges"], counted["npcs"], counted["lesson_talk"], counted["lesson_strict"])))


def wording_invariant():
    print("\n== 8. Wording: no learner word is ever reported as left out, across every exchange and variant")
    seen = 0
    bad = []
    for ex in EXCH:
        acc = reply_list(ex)
        model = model_of(ex)
        opts = opts_for(ex)
        inputs = set()
        for r0 in [str(a).replace("*", "Anna") for a in acc] + [model]:
            toks = r0.split()
            inputs.add(r0)
            inputs.add(r0.upper())
            inputs.add(" ".join(toks[:-1]))
            inputs.add(" ".join(toks[1:]))
            inputs.add(r0 + " från Arizona")
            inputs.add("Nej, " + r0)
            inputs.add(" ".join(toks[::-1]))
        inputs.update(["Kanske.", "Vet inte", "Ja", "Nej", "Mamma?", "Hm", "x", "Jag bor i Göteborg", "Nej, de bor i Stockholm"])
        for text in sorted(inputs):
            if not cp.normalize(text):
                continue
            r = cp.check(text, acc, model, VOCAB, opts)
            seen += 1
            user_tokens = cp.tokens(text)
            for w in left_out_words(r["message"]):
                if w in user_tokens:
                    bad.append((ex["id"], text, w, r["message"]))
            if "does not fit here" in r["message"]:
                bad.append((ex["id"], text, "old wording", r["message"]))
            if r["verdict"] == "understood" and r["detail"]:
                if r["detail"]["word"].lower() not in text.lower():
                    bad.append((ex["id"], text, "detail not in text", str(r["detail"])))
    check("wording: %d inputs checked, none names a learner word as left out" % seen, not bad,
          "; ".join(str(b) for b in bad[:4]))
    REPORT.append(("INFO", "wording inputs", str(seen)))


# ---------------------------------------------------------------- 9. grammar drills stay strict; grammar feedback

def drills_strict():
    print("\n== 9. Grammar drills stay strict; grammar feedback is still given")
    ex = EX["shop_new"]
    check("shop_new is a grammar drill (its skills say so)", opts_for(ex)["strict"], str(ex["skills"]))
    text = "Nej, jag är från Arizona"
    strict = cp.check(text, reply_list(ex), ex["model_reply"], VOCAB, {"strict": True, "npc_line": ex["npc_line"]})
    check("a drill does not read the meaning: not understood", strict["verdict"] != "understood", strict["verdict"])
    check("a drill names only words that are really missing", not any(w in cp.tokens(text) for w in left_out_words(strict["message"])),
          strict["message"])
    r = cp.check("Ett kaffe, tack.", ["En kaffe, tack."], "En kaffe, tack.", VOCAB, {"strict": True})
    check("gender: 'En kaffe' is still a gender mistake", r["verdict"] == "wrong" and r["error_type"] == "gender", r["verdict"])
    ex = EX["station_when"]
    r = cp.check("Tåget går när?", ["När går tåget?"], "När går tåget?", VOCAB, {"strict": True, "npc_line": ex["npc_line"]})
    check("word order: 'Tåget går när?' is still a word-order mistake", r["verdict"] == "wrong" and r["error_type"] == "word_order",
          r["verdict"] + " " + r["error_type"])
    r = cp.check("Var är stationen?", ["Var är stationen?"], "Var är stationen?", VOCAB, {"strict": True})
    check("an exact drill answer is still correct", r["verdict"] == "correct", r["verdict"])
    r = cp.check("Nej, det behövs inte, tack!", ["Nej, tack, det behövs inte."], "Nej, tack, det behövs inte.", VOCAB, {"strict": True})
    check("a drill: a polite word moved to the end is not a word-order mistake", r["verdict"] == "correct", r["verdict"])
    r = cp.check("Tåget går när?", ["När går tåget?"], "När går tåget?", VOCAB, {"npc_line": ex["npc_line"]})
    check("a talk: the same words in another order are understood, and the form is shown",
          r["verdict"] == "understood" and "När går tåget?" in r["message"], r["verdict"] + " " + r["message"])


# ---------------------------------------------------------------- 10. the free talk, and the drop path

def free_talk_probe():
    print("\n== 10. Free talk (dialogue engine): the same answers, after the NPC asked")
    ctx = td.ctx_for("astrid", at_work=False, name="Fatima")
    ctx["profile"] = dict(CHAT["profiles"]["fatima"])
    st = ENG["new_state"]()
    ENG["turn"](FATIMA_Q, st, ctx)
    r = ENG["turn"]("nej, de är från arizona", st, ctx)
    text = str(r.get("sv", ""))
    REPORT.append(("INFO", "free talk after the question", text[:140]))
    check("free talk: the answer is not met with 'Familjen är viktig' or an invented place",
          "Solberga" not in text and "Familjen är viktig" not in text, text)


def drill_goals():
    print("\n== 11. A drill names its practice goal after a miss, for every grammar skill in the data")
    panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
    goals = re.findall(r'^\t"(grammar_\w+)": "', panel[panel.index("const DRILL_GOALS"):], re.M)
    skills = sorted({s for e in EXCH for s in e.get("skills", []) if str(s).startswith("grammar_")})
    check("every grammar skill in the data has a practice goal in conversation_panel.gd",
          sorted(goals) == skills, "goals=%s skills=%s" % (goals, skills))
    check("a drill with a grammar skill is strict in the checker (no reading of the meaning)",
          all(opts_for(e)["strict"] for e in EXCH if any(str(s).startswith("grammar_") for s in e.get("skills", []))), "")


def clarify_line():
    print("\n== 12. The clarification line and the reaction data")
    check("the clarification is the same Swedish line in the checker port and the game",
          cp.CLARIFY_SV == "Hmm, jag förstår inte riktigt. Kan du säga det igen?", cp.CLARIFY_SV)
    check("the Fatima exchange has a place reply, in Swedish and English",
          "{place}" in FATIMA_DETAIL and "{place}" in FATIMA_DETAIL_EN, FATIMA_DETAIL)
    check("the followup and the place reply are different lines", FATIMA_DETAIL != EX["fatima_family"]["followup"], "")


# --- 5. Learner variants across every NPC (0.9.84) ---------------------------------------------------
# The audit behind 0.9.84: every accepted reply of every exchange, typed the way a learner might type it. Three rules:
# an exact or lightly changed reply is accepted; a place added to a reply is understood; and a "You left out" word is
# never a word the learner typed. The named cases were misread before 0.9.84 and are pinned here. The residue that is
# still not understood is listed in the notes (pattern replies and nonsense word orders from the generator).
# The swap limit is the count measured on 0.9.84 (not a margin): any new miss fails the check. The place-added misses
# are named in PLACE_MISS_KNOWN (round 20; they were a count of 3 before). Swaps have none now.
SWAP_MISS_LIMIT = 0
# The place-added misses, named (round 20). Four are the known greeting-or-thanks-plus-place cases. Three were understood
# before round 20 and are not now, on purpose: a bare place ("från Arizona") is taken as an answer only when the line asks
# where (a place-only slot, "I Solberga." for "God morgon!"). Here the line asks nothing about a place, so these are a
# greeting with an origin, a "what?" to gossip, and "thanks" to a warning. They are not answers, so not understood.
# The set is exact: a new miss, or a case that starts to pass, fails the check (it is not a count to be raised).
PLACE_MISS_KNOWN = {
    ("greet_bye", "Tack, hej hej från Arizona."),
    ("nature_rock", "Okej, tack från Arizona."),
    ("nature_rock", "Tack från Arizona."),
    ("nature_mushroom", "Okej, tack från Arizona."),
    ("greet_morning", "Hej från Arizona."),
    ("hair_gossip", "Va från Arizona."),
    # 0.9.84 opening ladder: the same greeting-with-origin case as greet_morning, on the new "Hej, vän!" line.
    ("open_hej_van", "Hej från Arizona."),
    ("open_hej_van", "Hej, hej från Arizona."),
}


def fill_reply(reply):
    return reply.replace("{me}", "Anna").replace("{npc}", "Fatima")


def variants_of(reply):
    """(name, text) pairs: the reply as a learner might type it, with the changes the audit made."""
    base = re.sub(r"[.!?]+$", "", reply.strip())
    words = base.split()
    out = [("exact", reply), ("lower, no punctuation", base.lower()), ("with tack", base + ", tack"),
           ("with a place", base + " från Arizona.")]
    if len(words) >= 2:
        sw = words[:]
        i = max(range(len(sw)), key=lambda k: len(sw[k].strip(",.!?")))
        if i > 0:
            sw[i - 1], sw[i] = sw[i], sw[i - 1]
            out.append(("two words swapped", " ".join(sw) + "."))
    if words:
        core = max(words, key=lambda x: len(x.strip(",.!?"))).strip(",.!?")
        if len(core) >= 4:
            out.append(("one letter typo", base.replace(core, core[:2] + core[3:], 1) + "."))
    return out


def learner_variants():
    print("\n== 5. Learner variants across every NPC: understood, not misread (0.9.84)")
    named = [
        ("fatima_recipe", "Wow, vad gott!", "success"),          # was cut at the comma; "vad, gott" named as left out
        ("fatima_recipe", "Mm, vad gott, tack", "success"),
        ("elsa_fav", "Jag jordgubbar älskar.", "success"),        # the same words as "Jag älskar jordgubbar."
        ("goran_cloudy", "får Vi se.", "success"),                # the same words as "Vi får se."
        ("nature_allemans", "fint Vad.", "success"),
        ("nils_library", "höger Till.", "success"),
        ("elsa_music", "Ja från Arizona.", "understood"),         # a talk: a yes with a place of origin is understood
        ("fatima_family", "Ja, de är från Arizona.", "understood"),
        # shop_new is a grammar drill (grammar_word_order): judged word by word, so a yes with a place is wrong there
        # (its message names only the words that are really missing). A drill does not read the meaning (0.9.81).
        ("shop_new", "Ja från Arizona.", "wrong"),
        ("shop_new", "Ja, i Arizona.", "wrong"),
    ]
    for eid, text, want in named:
        ex = EX[eid]
        r = answer_clause_verdict(text, ex, opts_for(ex))
        if want == "success":
            ok = r["verdict"] in SUCCESS
        elif want == "understood":
            ok = r["verdict"] == "understood" and r["detail"].get("word") == "Arizona"
        elif want == "wrong":
            ok = r["verdict"] == "wrong"
        else:
            ok = r["verdict"] == "unclear"
        check("%s: %r is %s" % (eid, text, want), ok, r["verdict"] + " " + r["message"])

    # A line that asks something is not one answer: its question stays a piece of its own, so the person in the talk
    # answers it (the whole-line rule was swallowing "Vilken tid?" and "Och du?" before the answer-only rule, 0.9.85).
    for eid, text, pieces_wanted in [("fatima_fika", "Ja, gärna. Vilken tid?", 2), ("greet_how", "Bra. Och du?", 2),
                                     ("fatima_fika", "Ja, gärna någon dag. När?", 2), ("fatima_recipe", "Wow, vad gott!", 1)]:
        ex = EX[eid]
        got, _moves = panel_lines(text, ex, *fresh_state())
        check("%s: %r keeps %d piece(s) for the panel" % (eid, text, pieces_wanted), len(got) == pieces_wanted, str(got))

    lower_miss, place_miss, swap_miss, leaks = [], [], [], []
    for ex in EXCH:
        strict = opts_for(ex)["strict"]
        for reply in reply_list(ex):
            if "*" in reply:
                continue
            for name, text in variants_of(fill_reply(reply)):
                r = answer_clause_verdict(text, ex, opts_for(ex))
                accepted = r["verdict"] in SUCCESS
                if name in ("exact", "lower, no punctuation") and not accepted:
                    lower_miss.append((ex["id"], text, r["verdict"]))
                if name == "with a place" and not strict and not accepted:
                    place_miss.append((ex["id"], text, r["verdict"]))
                if name == "two words swapped" and not strict and not accepted:
                    swap_miss.append((ex["id"], text, r["verdict"]))
                said = cp.tokens(text)
                for w in left_out_words(r["message"]):
                    if "{" not in w and w in said:
                        leaks.append((ex["id"], text, w))
    check("every exact or lightly changed reply is accepted (%d misses)" % len(lower_miss), not lower_miss,
          str(lower_miss[:4]))
    check("no 'You left out' word was typed by the learner (%d leaks)" % len(leaks), not leaks, str(leaks[:4]))
    check("a place added to a reply is understood, except the %d named cases (%d now)" % (len(PLACE_MISS_KNOWN), len(place_miss)),
          set((eid, text) for eid, text, _verdict in place_miss) == PLACE_MISS_KNOWN, str(place_miss[:6]))
    check("two swapped words are understood, except %d known cases (%d now)" % (SWAP_MISS_LIMIT, len(swap_miss)),
          len(swap_miss) <= SWAP_MISS_LIMIT, str(swap_miss[:4]))


# ---------------------------------------------------------------- 13. round 20: name slots, polite words, drills, slots, typos

def round20_regressions():
    print("\n== 13. Round 20: name slots, polite-only replies, drills, place slots, typos, whole lines")

    # A name slot takes a name. An interjection, a lesson sentence or a sentence of the learner's is not a name.
    ex = EX["greet_name"]
    for text in ["Anna", "Anna Lind"]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("name slot accepts %r" % text, r["verdict"] in SUCCESS, r["verdict"])
    for text in ["Va?", "Kaffe, tack.", "Bra!", "Hej"]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("name slot rejects %r" % text, not cp.is_success(r), r["verdict"])

    # Polite-only replies: the same polite words, however often they are said. A different polite word is not the reply.
    ex = EX["nature_rock"]
    for text, want in [("Tack, tack", "alt"), ("Okej, tack, tack", "alt"), ("Tack, tack!", "alt"),
                       ("Ja tack, tack", "unclear"), ("Tack, hej hej, tack", "unclear")]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("polite words %r -> %s" % (text, want), r["verdict"] == want, r["verdict"] + " " + r["message"])
    # Round 21 changed the panel's answer here: "Hej, tack" is correct on its "Hej", with "tack" as side talk. The
    # checker's whole-line rule (a different polite word is not a whole reply) is kept; see round21_regressions.
    ex = EX["hair_gossip"]
    r = answer_clause_verdict("Va, tack", ex, opts_for(ex))
    check("'Va, tack' to gossip is unclear", r["verdict"] == "unclear", r["verdict"] + " " + r["message"])

    # Grammar drills: the reply's words in another order are judged; a yes does not cover an unrelated clause beside it.
    ex = EX["cafe_order"]
    r = answer_clause_verdict("kaffe, En tack.", ex, opts_for(ex))
    check("drill: 'kaffe, En tack.' is wrong, with the word-order message",
          r["verdict"] == "wrong" and "different order" in r["message"], r["verdict"] + " " + r["message"])
    r = answer_clause_verdict("En kaffe, tack.", ex, opts_for(ex))
    check("drill: 'En kaffe, tack.' is correct", r["verdict"] == "correct", r["verdict"] + " " + r["message"])
    ex = EX["cafe_job"]
    for text in ["Ja, jag är ny här.", "Ja, jag kan hjälpa dig.", "Ja, vad skönt!"]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("drill: %r is not accepted, though it begins with a yes" % text, not cp.is_success(r), r["verdict"] + " " + r["message"])
    # A complete reply is one answer: it is not cut at its comma and judged on "Ja" (the "Adding tack" message).
    for text in ["Ja, jag vill jobba här.", "Ja, jag vill jobba här"]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("complete reply %r is correct, not 'Adding tack'" % text, r["verdict"] == "correct", r["verdict"] + " " + r["message"])
    # A question beside the answer stays a piece of its own, so the talk answers it, and the answer is correct.
    pieces, _moves = panel_lines("Ja tack, var finns mjölken?", ex, *fresh_state())
    check("drill: the question is kept as its own piece", len(pieces) == 2, str(pieces))
    r = answer_clause_verdict("Ja tack, var finns mjölken?", ex, opts_for(ex))
    check("drill: 'Ja tack, var finns mjölken?' is correct", r["verdict"] == "correct", r["verdict"] + " " + r["message"])

    # A place is an answer only to a question that asks where: "I Solberga." is not a slot for "God morgon!".
    ex = EX["greet_morning"]
    r = answer_clause_verdict("I Solberga.", ex, opts_for(ex))
    check("place alone is not a slot when the line asks nothing about a place", not cp.is_success(r), r["verdict"])
    ex = EX["ingrid_where"]
    r = answer_clause_verdict("I Solberga.", ex, opts_for(ex))
    check("a place answers 'Och var bor du?'", cp.is_success(r), r["verdict"])

    # Typos: a word the lesson knows is a word, not a misspelling of the reply's word; a real typo is still close.
    ex = EX["greet_morning"]
    for text in ["Hem.", "Nej, jag förstår inte."]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("a known word is not a typo: %r is not close" % text, r["verdict"] != "close", r["verdict"] + " " + r["message"])
    for text in ["Gop morgon!", "God morgn!"]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("a real typo is close: %r" % text, r["verdict"] == "close", r["verdict"] + " " + r["message"])

    # The question test: a question mark, or a question word with no full stop or exclamation mark. Not a remark.
    check("asks: a question mark asks", ENG["asks"]("var finns mjölken?", "Ja tack, var finns mjölken?"), "")
    check("asks: a question word with no mark asks", ENG["asks"]("var finns mjölken", "Ja tack, var finns mjölken"), "")
    check("asks: 'Vad skönt!' is a remark, not a question", not ENG["asks"]("vad skönt", "Ja, vad skönt!"), "")
    check("asks: a statement with a work word does not ask", not ENG["asks"]("jag vill jobba här", "Ja, jag vill jobba här."), "")

    # The panel uses the helpers these checks rely on, and the port's polite words match the checker's.
    panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
    for needle in ["Dialogue.drill_part_ok(String(c), reply_words, text)", "Dialogue.drill_moves(String(c), found, reply_words, drill_whole)",
                   "Dialogue.asks(String(c), text)", "Dialogue.reply_words(accepted)"]:
        check("conversation_panel.gd uses %s" % needle, needle in panel, "")
    dialogue_src = open(os.path.join(ROOT, "scripts", "core", "dialogue.gd"), encoding="utf-8").read()
    polite = re.findall(r'"([^"]*)"', re.search(r"const POLITE_WORDS: Array = \[(.*?)\]", dialogue_src).group(1))
    fillers = [ENG["fold"](str(w)) for w in cp.FILLERS]
    check("Dialogue.POLITE_WORDS equals the checker's FILLERS (folded)", polite == fillers, "%s vs %s" % (polite, fillers))


def round21_regressions():
    """Round 21: a talk line that opens with a yes, a no or a greeting is cut after that word when the word is a right
    answer (the request is side talk); a greeting keeps its leftover words as unknown; a grammar drill takes no reason in
    the answer's own sentence, but still takes a remark after a complete answer."""
    # The cinnamon bun: "Ja" answers "Pratar du svenska?", and the bun is side talk the NPC responds to
    ex = EX["greet_speak"]
    for text in ["Ja, en kanelbulle, tack.", "Ja en kanelbulle tack"]:
        pieces, moves = panel_lines(text, ex, *fresh_state())
        kinds = sorted({str(m["k"]) for ms in moves[1:] for m in ms})
        check("talk: %r is cut after its yes: %s" % (text, pieces), len(pieces) == 2 and pieces[0] == "Ja", str(pieces))
        check("talk: %r keeps the bun as a request (buy), not in the answer" % text, "buy" in kinds, str(kinds))
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("talk: %r is accepted on its yes" % text, cp.is_success(r), r["verdict"] + " " + r["message"])
    # "Ja tack, var finns mjölken?" (round 20): the yes is the answer, and the question is answered by the NPC (side talk)
    ex_c = EX["cafe_job"]
    st_c, ctx_c = fresh_state()
    pieces_c, moves_c = panel_lines("Ja tack, var finns mjölken?", ex_c, st_c, ctx_c)
    side_c = [m for ms in moves_c[1:] for m in ms]
    npc_c = ENG["respond"](side_c, st_c, ctx_c, {"sv": ex_c.get("followup", ""), "en": ex_c.get("followup_en", "")})
    check("talk: 'Ja tack, var finns mjölken?' gets the NPC's answer about the food shop, not a silent yes",
          "mataffären" in str(npc_c.get("sv", "")), str(npc_c.get("sv", ""))[:90])
    # Nearby: a request before the yes is not cut; a yes that is not a right answer does not open a cut
    pieces, _m = panel_lines("En kanelbulle, ja.", ex, *fresh_state())
    check("talk: a request before the yes is not cut", len(pieces) == 1, str(pieces))
    ex_rock = EX["nature_rock"]
    r = answer_clause_verdict("Ja, en kanelbulle, tack.", ex_rock, opts_for(ex_rock))
    check("talk: a yes to 'Akta dig för stenen!' is not the answer, so the line is not cut into it",
          not cp.is_success(r), r["verdict"] + " " + r["message"])

    # "Hej, tack" to "God morgon!": the checker still does not take the whole line as a reply (a different polite word);
    # the panel answers "Hej", and the thanks is side talk the NPC answers (round 21)
    ex = EX["greet_morning"]
    whole = cp.check("Hej, tack", reply_list(ex), model_of(ex), VOCAB, opts_for(ex))
    check("checker: 'Hej, tack' is not a whole reply to 'God morgon!'", not cp.is_success(whole), whole["verdict"])
    r = answer_clause_verdict("Hej, tack", ex, opts_for(ex))
    check("panel: 'Hej, tack' is correct on its 'Hej'", r["verdict"] == "correct", r["verdict"] + " " + r["message"])
    r = answer_clause_verdict("Tack, hej", ex, opts_for(ex))
    check("panel: 'Tack, hej' is not cut, since 'tack' does not open with an answer", not cp.is_success(r),
          r["verdict"] + " " + r["message"])

    # A bare place after a greeting, a yes or thanks is not understood, as after "Va" (round 20); it is not dropped
    for eid, text in [("greet_morning", "Hej från Arizona."), ("hair_gossip", "Va från Arizona."),
                      ("nature_rock", "Tack från Arizona.")]:
        r = answer_clause_verdict(text, EX[eid], opts_for(EX[eid]))
        check("place after a greeting or thanks is unclear: %r (%s)" % (text, eid), r["verdict"] == "unclear",
              r["verdict"] + " " + r["message"])
    st, _c = fresh_state()
    kinds = [str(m["k"]) for m in ENG["moves_of"]("Hej från Arizona", st, {})]
    check("moves: 'Hej från Arizona' keeps its leftover words as an unknown move", kinds == ["greet", "unknown"], str(kinds))
    kinds = [str(m["k"]) for m in ENG["moves_of"]("God morgon", st, {})]
    check("moves: 'God morgon' is only a greeting", kinds == ["greet"], str(kinds))
    kinds = [str(m["k"]) for m in ENG["moves_of"]("Hej Maja", st, {"name": "Maja"})]
    check("moves: a greeting with the NPC's name is only a greeting", kinds == ["greet"], str(kinds))
    for text in ["Hej, välkommen", "Hej, trevlig dag", "Hej, tack så mycket"]:
        kinds = [str(m["k"]) for m in ENG["moves_of"](text, st, {})]
        check("moves: %r stays a greeting (only a från phrase is kept as unknown)" % text, kinds == ["greet"], str(kinds))

    # Grammar drill (lib_club, "Nej tack."): a reason in the answer's own sentence is not another answer, and the message
    # names the words that do not fit, without saying the learner left out words they did say
    ex = EX["lib_club"]
    r = answer_clause_verdict("Nej, för kallt.", ex, opts_for(ex))
    check("drill: 'Nej, för kallt.' is wrong, and the message names för and kallt",
          r["verdict"] == "wrong" and "för" in r["message"] and "kallt" in r["message"], r["verdict"] + " " + r["message"])
    r = answer_clause_verdict("Nej, jag är trött.", ex, opts_for(ex))
    check("drill: 'Nej, jag är trött.' is wrong, and the way to say it shown is a no ('Nej tack.')",
          r["verdict"] == "wrong" and "«Nej tack.»" in r["message"], r["verdict"] + " " + r["message"])
    for text in ["Nej tack.", "Nej, tack.", "Nej."]:
        r = answer_clause_verdict(text, ex, opts_for(ex))
        check("drill: %r is still correct" % text, r["verdict"] in ("correct", "alt"), r["verdict"] + " " + r["message"])
    talk = cp.check("Nej, för kallt.", reply_list(ex), model_of(ex), VOCAB, {"strict": False})
    check("talk: 'Nej, för kallt.' is another way to say 'Nej tack.' (a reason is fine in conversation)",
          talk["verdict"] == "alt", talk["verdict"] + " " + talk["message"])
    # A remark after a complete answer is accepted; the same words in the answer's own sentence are not (shop_new)
    ex = EX["shop_new"]
    r = answer_clause_verdict("Ja, jag är ny här. Jag är trött.", ex, opts_for(ex))
    check("drill: a remark after the complete answer is accepted", cp.is_success(r), r["verdict"] + " " + r["message"])
    r = answer_clause_verdict("Ja, jag är ny här, jag är trött.", ex, opts_for(ex))
    check("drill: the same words in the answer's own sentence are not accepted", not cp.is_success(r),
          r["verdict"] + " " + r["message"])
    r = answer_clause_verdict("Ja från Arizona.", ex, opts_for(ex))
    check("drill: 'Ja från Arizona.' stays wrong", r["verdict"] == "wrong", r["verdict"] + " " + r["message"])
    # No full stop at all: there is no sentence break, so the extra words are in the answer's own sentence
    r = answer_clause_verdict("Ja, jag är ny här jag är trött", ex, opts_for(ex))
    check("drill: the same words with no full stop are not accepted (no sentence break)", not cp.is_success(r),
          r["verdict"] + " " + r["message"])


# The side moves the panel answers without the lesson's follow-up (conversation_panel._side_only, round 22)
SIDE_KEEPS = ["greet", "intro", "thanks", "sorry", "nice", "same", "repeat", "slower", "lost", "meaning", "how_say", "english"]


def npc_reply(text, eid, at_work=False, **more):
    """The NPC's answer to one turn in a lesson, decided the way conversation_panel._lesson_turn decides it (round 22): an
    answer the checker accepts gets the NPC's reply to the side talk, then the lesson's follow-up; side talk that keeps the
    lesson gets the reply alone; the rest is free talk. Returns (the reply dict, outcome)."""
    ex = EX[eid]
    npc = ex.get("npc") if ex.get("npc") not in (None, "any") else "astrid"
    ctx = td.ctx_for(npc, at_work=at_work, **more)
    st = ENG["new_state"]()
    accepted, model, opts = reply_list(ex), model_of(ex), opts_for(ex)
    texts, moves = panel_lines(text, ex, st, ctx)
    verdicts = [cp.is_success(cp.check(c, accepted, model, VOCAB, opts)) for c in texts]
    split = ENG["split_lesson_turn"](texts, moves, verdicts)
    side = split["side"]
    if split["answer"] == "":
        if all(str(m["k"]) in SIDE_KEEPS for m in side):
            return ENG["respond"](side, st, ctx, {}), "side_keeps"
        return ENG["turn"](text, st, ctx), "free_talk"
    judged = str(split["ok_clause"]) if split["answer_ok"] else str(split["answer"])
    if not cp.is_success(cp.check(judged, accepted, model, VOCAB, opts)):
        return (ENG["turn"](text, st, ctx), "dropped") if side else (None, "not_accepted")
    if not side:
        return None, "accepted_alone"
    reaction = {"sv": ex.get("followup", ""), "en": ex.get("followup_en", "")}
    return ENG["respond"](side, st, ctx, reaction), "accepted"


def round22_regressions():
    """Round 22: a request for an item the place sells, asked outside the place, is answered with where the item is inside
    ("Javisst! Det har vi inne i konditoriet. Kom in, så hjälper jag dig.") and the lesson's follow-up still follows. The
    answer does not depend on the commas (spoken input). At work the item is served. A nearby request that is not an item
    keeps the general line, and so does a service with no name here."""
    # The exchange as reported: "Ja, en kanelbulle, tack." outside the café, with the commas and without them
    for text in ["Ja, en kanelbulle, tack.", "Ja en kanelbulle tack"]:
        r, outcome = npc_reply(text, "greet_speak")
        check("npc: %r is accepted on its yes, outside the café" % text, outcome == "accepted", outcome)
        if r is None:
            continue
        sv = str(r["sv"])
        check("npc: %r names where the bun is inside (konditoriet)" % text, "Det har vi inne i konditoriet" in sv, sv)
        check("npc: %r asks the learner to come in" % text, "Kom in, så hjälper jag dig." in sv, sv)
        check("npc: %r gives the lesson's follow-up after the reply" % text,
              sv.endswith("Bra! Vi pratar långsamt.") and 0 <= sv.find("Det har vi") < sv.find("Bra!"), sv)
        check("npc: %r gives the English with the place's name" % text, "inside the pastry shop" in str(r["en"]), str(r["en"]))
        check("npc: %r gives the way in (the tip, press F)" % text, "press F" in str(r.get("tip", "")), str(r.get("tip", "")))

    # Two items sold inside: the plural form, for the same place
    r, outcome = npc_reply("Ja, en kanelbulle och en kaffe, tack.", "greet_speak")
    sv = str(r["sv"]) if r else ""
    check("npc: two items outside are named together (De här har vi inne i konditoriet)",
          outcome == "accepted" and "De här har vi inne i konditoriet" in sv, outcome + " " + sv)

    # At work, the same request is served, not sent inside
    r, outcome = npc_reply("Ja, en kanelbulle, tack.", "greet_speak", at_work=True)
    sv = str(r["sv"]) if r else ""
    check("npc: at work, the bun is accepted and served", outcome == "accepted" and "Varsågod" in sv and "kronor" in sv,
          outcome + " " + sv)
    check("npc: at work, the bun is not sent inside (no konditoriet, no Kom in, no tip)",
          "konditoriet" not in sv and "Kom in" not in sv and str(r.get("tip", "")) == "", sv)

    # Nearby: a request about working here is not an item, so the general line stays
    r, outcome = npc_reply("Kan jag jobba här?", "greet_speak")
    sv = str(r["sv"]) if r else ""
    check("npc: 'Kan jag jobba här?' outside keeps the general line (not the item line)",
          "Javisst! Kom in, så hjälper jag dig." in sv and "konditoriet" not in sv, outcome + " " + sv)

    # Asking where an item is, outside the place: the place is named (the _where branch); at work the answer is unchanged
    for text in ["Har ni kanelbullar?", "Vilka bullar har ni?"]:
        r, outcome = npc_reply(text, "greet_speak")
        sv = str(r["sv"]) if r else ""
        check("npc: %r asked outside names the place and asks to come in" % text,
              outcome == "free_talk" and "Det har vi inne i konditoriet" in sv and "Kom in, så hjälper jag dig." in sv,
              outcome + " " + sv)
        r, outcome = npc_reply(text, "greet_speak", at_work=True)
        sv = str(r["sv"]) if r else ""
        check("npc: %r asked at work is answered at the counter (price, no come-in)" % text,
              outcome == "free_talk" and "45 kronor" in sv and "konditoriet" not in sv and "Kom in" not in sv,
              outcome + " " + sv)

    # A service with no name in INSIDE_SV keeps the general line, even when the item is one it sells
    r, outcome = npc_reply("Ja, en kanelbulle, tack.", "greet_speak", service="salon")
    sv = str(r["sv"]) if r else ""
    check("npc: a service with no name inside keeps the general line (salon)",
          outcome == "accepted" and "Javisst! Kom in, så hjälper jag dig." in sv and "inne i" not in sv, outcome + " " + sv)


def free_reply(text, at_work=False, **more):
    """The reply to one line in free talk (Dialogue.turn) to astrid, at the café or outside it (round 23)."""
    ctx = td.ctx_for("astrid", at_work=at_work, **more)
    return ENG["turn"](text, ENG["new_state"](), ctx)


def round23_regressions():
    """Round 23: a part of an order that the shop does not follow is answered as it would be alone. A thing another shop
    sells gets that shop's line. A word the talk does not know is said back as not caught, as a statement, so the reply
    keeps its one question. A restaurant item that no shop sells is "not here", with no pointer back to this café."""
    r = free_reply("Jag vill ha en kaffe och en fisk, tack.", at_work=True)
    sv = str(r["sv"])
    check("order: at work, the coffee is served and the fish is said back as not caught",
          "En kaffe!" in sv and "Jag förstod inte «fisk»." in sv, sv)
    check("order: at work, the reply still ends with its one question (Något annat?)",
          sv.endswith("Något annat?") and sv.count("?") == 1, sv)
    check("order: the English says the same", "I didn't catch “fisk”." in str(r["en"]), str(r["en"]))
    r = free_reply("Jag vill ha en kaffe och en fisk, tack.", at_work=False)
    sv = str(r["sv"])
    check("order: outside, the place is named and the fish is said back",
          "Det har vi inne i konditoriet" in sv and "Jag förstod inte «fisk»." in sv, sv)
    check("order: outside, the reply asks nothing", "?" not in sv, sv)

    # In a lesson the accepted yes is answered, the order is side talk, and the lesson's follow-up still follows
    r, outcome = npc_reply("Ja, en kaffe och en fisk, tack.", "greet_speak")
    sv = str(r["sv"]) if r else ""
    check("order: in a lesson the yes is accepted, the fish is said back, and the follow-up still follows",
          outcome == "accepted" and "Jag förstod inte «fisk»." in sv and sv.endswith("Bra! Vi pratar långsamt."),
          outcome + " " + sv)

    # Another shop's item gets that shop's line, as it does alone
    r = free_reply("Jag vill ha en kaffe och en mjölk, tack.", at_work=True)
    sv = str(r["sv"])
    check("order: a milk request gets the grocery's line, as it does alone",
          "Mat köper du i mataffären vid torget." in sv and "förstod" not in sv, sv)

    # A restaurant item: not here, and no pointer back to this café (the elsewhere line for its section named this café)
    for text in ["Jag vill ha en glass, tack.", "Har ni glass?", "Jag vill ha en kaffe och en glass, tack."]:
        r = free_reply(text, at_work=True)
        sv = str(r["sv"])
        check("order: %r says glass is not here, with no pointer to this café" % text,
              "Glass har vi inte." in sv and "konditoriet" not in sv, sv)

    # Nearby, which must not change: an adjective before a sold item, two sold items in one order, and a set the café sells
    for text in ["Jag vill ha en stor kaffe, tack.", "En kaffe och en kanelbulle, tack.", "Jag vill ha en fika, tack."]:
        r = free_reply(text, at_work=True)
        sv = str(r["sv"])
        check("order: %r has nothing missing, so nothing is added" % text,
              "förstod" not in sv and "har vi inte" not in sv and "inte här" not in sv, sv)

    # One unknown item on its own is still asked about (the single-item case is unchanged)
    r = free_reply("Jag vill ha en fisk, tack.", at_work=True)
    check("order: 'Jag vill ha en fisk, tack.' alone still asks what is meant",
          str(r["sv"]) == "Vad menar du med «fisk»?", str(r["sv"]))

    # Business (STRONG): a glass the café does not stock is the whole move in its clause, so it must count as business; a
    # lesson answer does not take such a clause as the answer (the same as a buy or a have)
    moves = ENG["moves_of"]("Jag vill ha en glass, tack.", ENG["new_state"](), td.ctx_for("astrid", at_work=True))
    check("business: a glass the café does not stock is business, as its only move is strong",
          ENG["has_strong"](moves), [m["k"] for m in moves])

    # Known limit: a part with no en or ett is not detected, so it is still left out
    r = free_reply("Kaffe och fisk, tack.", at_work=True)
    check("order (known limit): without en or ett the fish is not detected", "förstod" not in str(r["sv"]), str(r["sv"]))


def free_reply_after(text, pending, at_work=False):
    """The reply to one line in free talk, after the talk asked the person a question (its pending expectation) (round 24)."""
    st = ENG["new_state"]()
    st["pending"] = dict(pending)
    return ENG["turn"](text, st, td.ctx_for("astrid", at_work=at_work))


def round24_regressions():
    """Round 24: with no question open, a clause that names a topic is answered with the talk's opinion only when it says
    something about the topic: a question, the learner's own habit, a time, a copula ("Katter är söta."), or a clause that
    ends on a topic word, as a noun phrase or a list does ("Söta katter!", "Katter och hundar."). Otherwise the word is asked about, and the reply is not
    understood (no friendship, no XP). With a question open, the words are read as before."""
    # Nonsense: the verb does not go with the topic, so the talk asks what «sjunger» means, and does not count it
    r = free_reply("Katten blixtsjunger.")
    check("topic: 'Katten blixtsjunger.' asks what «blixtsjunger» means, and is not understood",
          str(r["sv"]) == "Vad menar du med «blixtsjunger»?" and not bool(r["understood"]), str(r["sv"]))
    r = free_reply("Fotboll blixtspelar mig.")
    check("topic: 'Fotboll blixtspelar mig.' asks about the verb, and is not understood",
          str(r["sv"]) == "Vad menar du med «blixtspelar»?" and not bool(r["understood"]), str(r["sv"]))

    # Valid: each keeps the topic's opinion, and counts as understood
    cases = [
        ("Springer varje dag.", "Jag tränar gärna.", "a time says what the learner does"),
        ("Ofta springer jag.", "Jag tränar gärna.", "the learner's own habit, with a frequency"),
        ("Jag cyklar.", "Att cykla är härligt.", "the learner's own habit"),
        ("Jag springer fort.", "Jag tränar gärna.", "the learner's own habit, with a word the talk does not know"),
        ("Springer.", "Jag tränar gärna.", "a single topic word"),
        ("Katter och hundar.", "Katter är så mysiga!", "a list of topic words"),
        ("Fotboll på kvällen.", "Jag tränar gärna.", "a time of day"),
        ("Gillar du katter?", "Katter är så mysiga!", "an opinion question"),
        ("Spelar du fotboll?", "Jag tränar gärna.", "a question about a topic"),
        ("Katter är söta.", "Katter är så mysiga!", "a copula says what the topic is like"),
        ("Gymmet är bra.", "Jag tränar gärna.", "a copula about the gym"),
        ("Svenska är svårt.", "Du pratar bra svenska!", "a copula, and not the colour word «svart»"),
        ("Söta katter!", "Katter är så mysiga!", "a noun phrase ends on the topic word"),
    ]
    for text, opinion, why in cases:
        r = free_reply(text)
        check("topic: %r keeps its opinion (%s)" % (text, why),
              opinion in str(r["sv"]) and bool(r["understood"]), str(r["sv"]))

    # A clause with a word the talk does not know is asked about, as the rule for unknown words says (round 24)
    for text, word in [("Katten jagar musen.", "musen"), ("Hunden springer blixtsnabbt.", "blixtsnabbt")]:
        r = free_reply(text)
        check("topic: %r asks about the unknown word «%s», and is not understood" % (text, word),
              str(r["sv"]) == "Vad menar du med «" + word + "»?" and not bool(r["understood"]), str(r["sv"]))

    # A question about a topic is answered, even with an odd verb (documented leniency, round 24)
    r = free_reply("Katten sjunger?")
    check("topic: a question about a topic is answered (leniency, documented)",
          bool(r["understood"]) and "Katter är så mysiga!" in str(r["sv"]), str(r["sv"]))

    # An open question gives the words their context: a short answer to it is read as an answer, as before (round 24)
    r = free_reply_after("Fotboll i parken.", {"t": "q", "id": "d_like"})
    check("topic: a short answer to an open question is read as an answer (d_like)",
          bool(r["understood"]) and "Jag tränar gärna." in str(r["sv"]), str(r["sv"]))
    r = free_reply_after("Fotboll i parken.", {"t": "q", "id": "d_free"})
    check("topic: a leisure answer after 'Vad gör du på fritiden?' is understood",
          bool(r["understood"]) and "Jag tränar gärna." in str(r["sv"]), str(r["sv"]))
    r = free_reply("Fotboll i parken.")
    check("topic: the same words with no question open are not understood", not bool(r["understood"]), str(r["sv"]))

    # The lesson's side talk: a learner's own habit after an accepted yes keeps its topic, and the follow-up still follows
    res, outcome = npc_reply("Ja, jag springer varje dag.", "greet_speak")
    sv = str(res["sv"]) if res else ""
    check("topic: in a lesson, 'Ja, jag springer varje dag.' keeps the topic reply and the follow-up",
          outcome == "accepted" and "Jag tränar gärna." in sv and sv.endswith("Bra! Vi pratar långsamt."), outcome + " " + sv)


# Round 25: the open-question statements that the talk counts as understood, and so rewards (friendship +1, XP), although
# they are nonsense or only echoed. This is an owner decision (design doc §9, Decision 23). Round 25 did not change it: a
# blanket rule ("an echo is not understood") flipped 66 of 252 open-question replies and broke valid short answers.
KNOWN_OPEN_QUESTION_REWARDS = [
    ("Blåbär sjunger mig.", "d_like"),
    ("Blåbär sjunger mig.", "d_free"),
    ("Stolen simmar glass.", "d_long"),
    ("Katten sjunger.", "d_place"),
    ("Blåbär sjunger mig.", "how"),
]


def round25_regressions():
    """Round 25: the reward path. Friendship and XP follow the talk's `understood` flag (conversation_panel._finish_turn), so a
    turn the talk does not understand earns nothing. Under an open question, the talk reads a short answer as an answer, and
    the echo of an unknown clause is still understood. These checks guard the valid short answers and the valid unmodelled
    sentences that a blanket echo rule would break, and they pin the known leak as an owner decision, so that changing it
    means updating KNOWN_OPEN_QUESTION_REWARDS on purpose."""
    for text in ["Kanske.", "Vet inte.", "Ganska bra."]:
        r = free_reply_after(text, {"t": "q", "id": "d_like"})
        check("reward guard: %r answers an open question, is understood, and is not «Hur menar du?» (d_like)" % text,
              bool(r["understood"]) and "menar du" not in str(r["sv"]), str(r["sv"]))
    r = free_reply_after("Arizona.", {"t": "q", "id": "d_like"})
    check("reward guard: a place named after an open question is understood (d_like)",
          bool(r["understood"]) and "menar du" not in str(r["sv"]), str(r["sv"]))
    r = free_reply_after("Jag vill lära mig mer om historia.", {"t": "q", "id": "d_like"})
    check("reward guard: a valid sentence the talk does not model is still understood (d_like)",
          bool(r["understood"]) and "menar du" not in str(r["sv"]), str(r["sv"]))

    for text, pid in KNOWN_OPEN_QUESTION_REWARDS:
        pend = {"t": "how"} if pid == "how" else {"t": "q", "id": pid}
        r = free_reply_after(text, pend)
        check("KNOWN leak (Decision 23): %r after %s is understood, so it earns friendship and XP" % (text, pid),
              bool(r["understood"]), str(r["sv"]))
    r = free_reply_after("Blåbär sjunger mig.", {"t": "q", "id": "d_from"})
    # 0.9.95: the talk no longer invents an origin for it («Jaha, från …! Vad spännande.»). It asks where the place is
    # instead, so the leak is the same (understood, so rewarded) and the reply is an honest question about an unknown place.
    check("KNOWN leak (Decision 23): a sentence is taken for a place after «Var kommer du ifrån?», and is understood",
          bool(r["understood"]) and "Blåbär sjunger mig" in str(r["sv"]) and "från Blåbär" not in str(r["sv"]), str(r["sv"]))


def main():
    fatima_example()
    fatima_variants()
    fatima_natural()
    fatima_unclear()
    fatima_yes_no_kept()
    names_and_places()
    followups_and_other_npcs()
    wording_invariant()
    drills_strict()
    free_talk_probe()
    drill_goals()
    clarify_line()
    learner_variants()
    round20_regressions()
    round21_regressions()
    round22_regressions()
    round23_regressions()
    round24_regressions()
    round25_regressions()

    problems = cp.check_port_drift()
    check("the port matches answer_checker.gd and text_util.gd (check_port_drift)", not problems, "; ".join(problems))

    for status, name, detail in REPORT:
        if VERBOSE or status != "PASS":
            print("%-5s %s%s" % (status, name, ("   [" + str(detail)[:160] + "]") if (VERBOSE or status == "FAIL") and detail else ""))
    checks = sum(1 for s, _, _ in REPORT if s in ("PASS", "FAIL"))
    print("\nChecks: %d, failed: %d" % (checks, len(FAILS)))
    print("Answer checker: checker_port.py (Python port). Godot not run.")
    sys.exit(1 if FAILS else 0)


if __name__ == "__main__":
    main()
