#!/usr/bin/env python3
"""Regression suite for context-dependent, elliptical replies (round 27).

The brief: the NPC Leo asks "Kan du åka skateboard?" and the learner answers "Bara cykel." The learner means "I can only
ride a bicycle". A reply that leaves words out must be read against the question the NPC has just asked, in lessons
(answer_checker.gd, via scripts/core/context_reply.gd) and in free talk (dialogue.gd), the same way for every NPC and
every yes/no question. The reading must not invent meaning: polarity, "bara"/"endast"/"enbart", entities, times and
degrees are kept; a fragment that could mean more than one thing asks the learner, and nonsense that only contains a
word from the topic is not understood. Strict drills and the existing rules for questions, shop orders and topic
changes are unchanged.

What is run: the lesson checker port (checker_port.py) on the exchanges in data/sv/exchanges.json, and free talk through
the dialogue engine (test_dialogue.py) for every NPC with a talk profile. Godot is not run here.

Expected values marked "round 26" were recorded on the round-26 tree (before this change) and must not move.

Run:  python3 tools/test_context.py        (add -v to print the replies)
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td  # loads and transpiles dialogue.gd
import checker_port as cp   # the answer checker, ported (see check_port_drift)

ROOT = td.ROOT
ENG = td.load_engine()
D = os.path.join(ROOT, "data", "sv")
EX = {e["id"]: e for e in json.load(open(os.path.join(D, "exchanges.json"), encoding="utf-8"))["exchanges"]}
LEX = json.load(open(os.path.join(D, "lexicon.json"), encoding="utf-8"))
VOCAB = {cp.normalize(f) for w in LEX["words"] for f in w["forms"]}
# Content.verb_forms (round 27): every lexicon form whose part of speech is verb
VERBS = {cp.normalize(f): True for w in LEX["words"] if w["pos"] == "verb" for f in w["forms"]}
# Content.form_index: every normalized surface form the lexicon knows
FORM = {cp.normalize(f): [] for w in LEX["words"] for f in w["forms"]}
# The question verbs that ask about ability or liking (context_reply.gd ABILITY_VERBS)
ABILITY = ["kan", "vill", "ska", "får", "gillar", "tycker", "älskar", "orkar"]
DRILLS = ["cafe_job", "shop_new", "lib_borrow"]
LEO = "leo_skate"
PEOPLE = ["erik", "astrid", "maja", "viktor", "elsa"]
FAILS = []
REPORT = []
VERBOSE = "-v" in sys.argv


def check(name, cond, detail=""):
    REPORT.append(("PASS" if cond else "FAIL", name, detail))
    if not cond:
        FAILS.append(name)


def show(label, text):
    if VERBOSE:
        print("%-64s %s" % (label, text))


def grammar_drill(e):
    """conversation_panel _check_opts: a grammar drill (grammar_* skill, or strict) is strict."""
    return bool(e.get("strict", False)) or any(str(s).startswith("grammar_") for s in e.get("skills", []))


def lesson(ex_id, text):
    """Verdict, success, and the reading (limit and word) the checker gives the learner's line for an exchange."""
    e = EX[ex_id]
    opts = {"strict": grammar_drill(e), "npc_line": e.get("npc_line", ""), "verbs": VERBS}
    r = cp.check(text, list(e.get("replies", [])), e.get("model_reply", ""), VOCAB, opts)
    d = r.get("detail", {}) or {}
    return {"verdict": str(r.get("verdict")), "ok": bool(cp.is_success(r)),
            "limit": str(d.get("limit", "")), "word": str(d.get("word", ""))}


def talk(who, question, text):
    """Free talk: the reply and whether the engine understood the line, after an NPC asked the question."""
    ctx = td.ctx_for(who)
    ctx["verb_forms"] = VERBS
    ctx["form_index"] = FORM
    st = ENG["new_state"]()
    st["last_question_sv"] = question
    st["last_sv"] = question
    r = ENG["turn"](text, st, ctx)
    return {"sv": str(r["sv"]), "understood": bool(r["understood"])}


def yes_no_exchanges():
    """The lesson exchanges whose NPC line ends in a yes/no question and that are not grammar drills."""
    out = []
    for ex_id, e in EX.items():
        if grammar_drill(e):
            continue
        line = str(e.get("npc_line", ""))
        if cp.is_yes_no_question(line):
            out.append(ex_id)
    return sorted(out)


# ---- Lessons: the example from the screenshot, and the reading of its parts ------------------------------------
# The learner's words leave out the verb and the rest of the question. "Bara cykel" = "Jag kan bara åka cykel".
for text in ["Bara cykel.", "Bara cykel"]:
    r = lesson(LEO, text)
    show("leo_skate %r" % text, r)
    check("lesson example %r is understood as no, bike" % text,
          r["ok"] and r["verdict"] == "understood" and r["limit"] == "no" and r["word"] == "cykel", str(r))

# Polarity: an explicit no keeps the no; a yes with a different thing for an ability question is not guessed
r = lesson(LEO, "Nej, bara cykel.")
check("lesson polarity: 'Nej, bara cykel.' is a no for cykel", r["ok"] and r["limit"] == "no" and r["word"] == "cykel", str(r))
r = lesson(LEO, "Ja, bara cykel.")
check("lesson polarity: 'Ja, bara cykel.' to an ability question is asked about, not understood",
      r["verdict"] == "unclear" and not r["ok"], str(r))

# Limiting words and degree: "bara", "endast", "enbart" limit; "lite" and "ibland" are a yes with a degree
r = lesson(LEO, "Endast cykel.")
check("lesson limiting word: 'Endast cykel.' reads as 'Bara cykel.'", r["ok"] and r["limit"] == "no" and r["word"] == "cykel", str(r))
r = lesson(LEO, "Bara lite.")
check("lesson degree: 'Bara lite.' is a yes", r["ok"] and r["limit"] == "yes", str(r))
r = lesson(LEO, "Ibland.")
check("lesson degree: 'Ibland.' is a yes", r["ok"] and r["limit"] == "yes", str(r))
r = lesson(LEO, "Bara på lördag.")
check("lesson condition: 'Bara på lördag.' keeps the time as a yes", r["ok"] and r["limit"] == "yes" and r["word"] == "på lördag", str(r))

# The question's own word: a short reply that refers to the subject the NPC asked about
r = lesson(LEO, "Bara skateboard.")
check("lesson subject: 'Bara skateboard.' refers to the asked word, so a yes with no other word",
      r["ok"] and r["limit"] == "yes" and r["word"] == "", str(r))

# Plain answers are unchanged (round 26: correct, understood, alt as before)
check("lesson unchanged: 'Nej.' is correct", lesson(LEO, "Nej.")["verdict"] == "correct")
check("lesson unchanged: 'Nej tack.' is correct", lesson(LEO, "Nej tack.")["verdict"] == "correct")
check("lesson unchanged: 'Ja, gärna!' is understood", lesson(LEO, "Ja, gärna!")["verdict"] == "understood")
check("lesson unchanged: 'Nej, tyvärr.' is alt (round 26)", lesson(LEO, "Nej, tyvärr.")["verdict"] == "alt")

# A reply that changes the subject: a sentence with its own subject is not read against the question
r = lesson(LEO, "Jag åker cykel.")
check("lesson subject change: 'Jag åker cykel.' is not read as a limit (round 26: unclear)",
      r["verdict"] == "unclear" and r["limit"] == "" and not r["ok"], str(r))

# Ambiguous fragments ask; they are not counted as understood
for text in ["Cykel.", "Bara.", "Kanske bara cykel.", "Också cykel."]:
    r = lesson(LEO, text)
    show("leo_skate %r" % text, r)
    check("lesson ambiguous %r asks, not understood" % text, r["verdict"] == "unclear" and not r["ok"], str(r))

# A topic keyword in a sentence that makes no sense is not understood (round 26 counted some of these)
for text in ["Bara sjunger.", "Blåbär sjunger mig.", "Nej, katten sjunger.", "Blåbär sjunger nej."]:
    r = lesson(LEO, text)
    check("lesson nonsense %r is not understood" % text, r["verdict"] == "unclear" and not r["ok"], str(r))

# ---- Lessons: the same reading for every yes/no exchange (no per-NPC exceptions) --------------------------------
yn = yes_no_exchanges()
check("there are yes/no exchanges to check (found %d)" % len(yn), len(yn) >= 9, str(len(yn)))
for ex_id in yn:
    q_verb = cp.ctx_question_of(str(EX[ex_id].get("npc_line", "")))
    q_verb = q_verb[0] if q_verb else ""
    want = "no" if q_verb in ABILITY else "limit"
    r = lesson(ex_id, "Bara cykel.")
    check("same reading in %s: 'Bara cykel.' is understood as %s" % (ex_id, want),
          r["ok"] and r["limit"] == want and r["word"] == "cykel", str(r))
    r = lesson(ex_id, "Bara lite.")
    check("same reading in %s: 'Bara lite.' is a yes" % ex_id, r["ok"] and r["limit"] == "yes", str(r))
    r = lesson(ex_id, "Cykel.")
    check("same reading in %s: 'Cykel.' asks" % ex_id, r["verdict"] == "unclear" and not r["ok"], str(r))

# Non-question exchanges: a fragment with a limit is not read as an answer to a question that was not asked
for ex_id, e in sorted(EX.items()):
    if grammar_drill(e) or cp.is_yes_no_question(str(e.get("npc_line", ""))):
        continue
    r = lesson(ex_id, "Bara cykel.")
    check("%s (no yes/no question): 'Bara cykel.' is not understood" % ex_id, not r["ok"] or r["limit"] == "", str(r))

# ---- Strict drills: unchanged from round 26 -----------------------------------------------------------------------
# Recorded on the round-26 tree. A grammar drill grades strictly, so a limit or a plain no is not a right answer.
ROUND26 = {
    ("cafe_job", "Bara cykel."): ("wrong", False), ("cafe_job", "Nej, bara cykel."): ("wrong", False),
    ("cafe_job", "Nej."): ("wrong", False), ("cafe_job", "Bara lite."): ("wrong", False), ("cafe_job", "Ja, tack."): ("correct", True),
    ("shop_new", "Bara cykel."): ("wrong", False), ("shop_new", "Nej, bara cykel."): ("wrong", False),
    ("shop_new", "Nej."): ("wrong", False), ("shop_new", "Bara lite."): ("wrong", False), ("shop_new", "Ja, tack."): ("wrong", False),
    ("lib_borrow", "Bara cykel."): ("wrong", False), ("lib_borrow", "Nej, bara cykel."): ("wrong", False),
    ("lib_borrow", "Nej."): ("wrong", False), ("lib_borrow", "Bara lite."): ("wrong", False), ("lib_borrow", "Ja, tack."): ("correct", True),
}
for (ex_id, text), (verdict, ok) in sorted(ROUND26.items()):
    r = lesson(ex_id, text)
    check("strict drill %s unchanged for %r (round 26: %s)" % (ex_id, text, verdict), r["verdict"] == verdict and r["ok"] == ok, str(r))
for ex_id in DRILLS:
    e = EX[ex_id]
    check("%s is a strict drill" % ex_id, grammar_drill(e))

# ---- Free talk: the example, the reading and the clarification -----------------------------------------------------
QS = "Kan du åka skateboard?"
for who in PEOPLE:
    r = talk(who, QS, "Bara cykel.")
    check("free talk %s: 'Bara cykel.' is understood as a no for cykel" % who,
          r["understood"] and r["sv"] == "Okej, då bara «cykel».", str(r))
    r = talk(who, QS, "Nej, bara cykel.")
    check("free talk %s: 'Nej, bara cykel.' is the same no" % who,
          r["understood"] and r["sv"] == "Okej, då bara «cykel».", str(r))
    r = talk(who, QS, "Cykel.")
    check("free talk %s: 'Cykel.' asks, not understood" % who, not r["understood"] and "menar du" in r["sv"], str(r))
    r = talk(who, QS, "Bara blixtsjunger.")
    # A limit after an ability question is read as the answer ("Okej, då bara «X»"), whatever the word (0.9.89)
    check("free talk %s: 'Bara blixtsjunger.' is read as the limit" % who, r["understood"] and "blixtsjunger" in r["sv"], str(r))
    r = talk(who, QS, "Blåbär sjunger mig.")
    check("free talk %s: nonsense with a topic word asks" % who, not r["understood"], str(r))
    # A reply that changes the subject keeps the topic reply of round 26
    r = talk(who, QS, "Jag åker cykel.")
    # (the topic reply ends with a per-NPC follow-up question, so only its opening sentence is compared)
    check("free talk %s: 'Jag åker cykel.' keeps the round-26 topic reply" % who,
          r["understood"] and r["sv"].startswith("Att cykla är härligt. Här finns cykelbanor överallt.") and "då bara" not in r["sv"],
          str(r))

# A limit to a different word for a question about family (not an ability): the same reading as lessons
r = talk("astrid", "Har du familj här i Sverige?", "Bara mamma.")
check("free talk: 'Bara mamma.' to a family question is a limit", r["understood"] and r["sv"] == "Okej, bara «mamma».", str(r))
r = talk("erik", "Vill du ha kaffe?", "Bara te.")
check("free talk: 'Bara te.' to a coffee offer is a no for coffee", r["understood"] and r["sv"] == "Okej, då bara «te».", str(r))
r = talk("elsa", "Vill du ha kaffe?", "Ja, bara lite.")
check("free talk: 'Ja, bara lite.' is a yes with a degree", r["understood"] and r["sv"] == "Okej, bra!", str(r))
# A yes with another thing to an offer is asked about, not understood
r = talk("erik", "Vill du ha kaffe?", "Ja, bara te.")
check("free talk: 'Ja, bara te.' to an offer is asked about", not r["understood"], str(r))

# Shop orders are not read as limits: a determiner ("en kaffe") or a plain order keeps the round-26 reply
ORDERS = {
    ("erik", "Vill du ha kaffe?", "Kaffe, tack."): "Det har jag tyvärr inte här. Kaffe och bullar köper du på konditoriet vid torget.",
    ("astrid", "Vill du ha kaffe?", "Kaffe, tack."): "En kaffe! Det blir 40 kronor. Varsågod! Något annat?",
    ("astrid", "Vill du ha kaffe?", "Ja, tack!"): "Hur då?",
    ("astrid", "Vill du ha kaffe?", "Nej, tack."): "Okej.",
    ("erik", "Har du familj här i Sverige?", "Bara en kaffe, tack."): "Det har jag tyvärr inte här. Kaffe och bullar köper du på konditoriet vid torget.",
}
for (who, q, text), reply in sorted(ORDERS.items()):
    r = talk(who, q, text)
    check("shop/order unchanged: %s %r (round 26)" % (who, text), r["sv"] == reply, str(r))

# ---- Shared paths and NPC types: the lesson and free talk read a fragment the same way -----------------------------
# The lesson reading (no, cykel) and the free-talk reply (då bara «cykel») must agree, for every NPC.
lesson_read = lesson(LEO, "Bara cykel.")
free_reads = {who: talk(who, QS, "Bara cykel.")["sv"] for who in PEOPLE}
check("lesson and free talk agree: no, cykel", lesson_read["limit"] == "no" and lesson_read["word"] == "cykel"
      and len(set(free_reads.values())) == 1, str(free_reads))

# ---- Summary ------------------------------------------------------------------------------------------------------
for status, name, detail in REPORT:
    if status == "FAIL" or VERBOSE:
        print("%s  %s%s" % (status, name, ("  " + detail) if status == "FAIL" and detail else ""))
print("Checks: %d, failed: %d" % (len(REPORT), len(FAILS)))
print("Answer checker: checker_port.py (Python port) and the talk engine (test_dialogue). Godot not run.")
sys.exit(1 if FAILS else 0)
