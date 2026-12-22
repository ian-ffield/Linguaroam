#!/usr/bin/env python3
"""Regression suite for plain declines and ordinary exchanges (round 26).

The brief: a conversation should not tell the learner what to say. In the lesson path, an NPC's yes/no question
("Ska vi fika någon dag?") had only yes replies, so a plain "nej" was judged wrong and the game answered with the yes
("Här är ett sätt att säga det: «Ja, gärna!»"). Now a plain "no" to a yes/no question is understood, and the talk answers
the refusal. Nonsense that merely contains a "no" is still a miss, and a grammar drill (strict) is unchanged.

What is run here: the checker port (checker_port.py, checked against answer_checker.gd by check_port_drift), the lesson path
the way conversation_panel.gd _lesson_turn does it (test_visits.lesson), and the dialogue engine for the follow-up turns.
The panel's own text (what is shown after a miss, the task line) is only checked as text here: Godot is not run.

Run:  python3 tools/test_declines.py        (add -v to print the replies)
"""
import json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_visits as tv     # the lesson mirror, the engine, the exchanges and the lexicon vocabulary
import checker_port as cp    # the answer checker, ported

ENG = tv.ENG
EX = tv.EX
VOCAB = tv.VOCAB
ROOT = tv.ROOT
FAILS = []
REPORT = []
VERBOSE = "-v" in sys.argv

# The yes/no questions of the exchanges that a plain "no" now answers (round 26)
YES_NO_EXCHANGES = ["cafe_fika", "shop_help", "hair_cut", "fatima_buns", "fatima_fika", "ingrid_new", "elsa_concert", "nature_berries"]
# Yes/no questions of grammar drills whose replies are all yes: a plain "nej" stays wrong there. (lib_club is not one of
# them: its replies include "Nej tack.", so a "nej" is right there already.)
DRILLS_WITH_YES_NO = ["cafe_job", "shop_new", "lib_borrow"]
# Plain declines (the checker understands them as a no) and lines that only contain a no (not understood)
PLAIN_NO = ["nej", "Nej, tyvärr.", "Nej tack.", "Nej, inte idag.", "Nej, någon annan gång.", "Nej, jag har inte tid."]
NOT_PLAIN_NO = ["Nej, katten sjunger.", "Blåbär sjunger nej.", "Nej, kaffe.", "Kanske.", "Ja, nej.", "Blåbär sjunger mig."]


def check(name, cond, detail=""):
    REPORT.append(("PASS" if cond else "FAIL", name, detail))
    if not cond:
        FAILS.append(name)


def show(label, text):
    if VERBOSE:
        print("%-62s %s" % (label, text))


def opts_for(exchange):
    strict = bool(exchange.get("strict", False)) or any(str(s).startswith("grammar_") for s in exchange.get("skills", []))
    return {"strict": strict, "npc_line": exchange.get("npc_line", "")}


def section_question_shape():
    """Which NPC lines end on a yes/no question (answer_checker.gd is_yes_no_question)."""
    yes = ["Ska vi fika någon dag?", "Vill du ha mjölk i kaffet?", "Hej! Vill du dansa?",
           "Vi har bokklubb på torsdag. Vill du komma?", "Pratar du svenska?", "Kan du åka skateboard?"]
    no = ["Vad heter du?", "Hej! Hur mår du?", "Vet du vad? Maja tycker om dig!", "Ja? Vad vill du?",
          "Och du?", "Vill du läsa på svenska eller engelska?", "Bussen eller tåget?", "Var ligger biblioteket?",
          "Jag har morötter. Vad vill du ha?", "Kan du hjälpa mig? Vattna jordgubbarna, tack."]
    for line in yes:
        check("question shape: yes/no question: %s" % line, cp.is_yes_no_question(line))
    for line in no:
        check("question shape: not a yes/no question: %s" % line, not cp.is_yes_no_question(line))
    # Every exchange that the change applies to is a yes/no question, and every drill that stays strict is one too
    for eid in YES_NO_EXCHANGES + DRILLS_WITH_YES_NO:
        check("question shape: exchange %s asks a yes/no question" % eid, cp.is_yes_no_question(EX[eid]["npc_line"]),
              EX[eid]["npc_line"])


def section_gate():
    """The checker: a plain no is understood to a yes/no question; anything else with a no is not (answer_checker.gd)."""
    e = EX["fatima_fika"]
    opts = {"strict": False, "npc_line": e["npc_line"]}
    for t in PLAIN_NO:
        r = cp.check(t, e["replies"], e["model_reply"], VOCAB, opts)
        show("gate: plain no: %s" % t, r["verdict"])
        check("gate: a plain no is understood: %s" % t, r["verdict"] == "understood", r["verdict"])
    for t in NOT_PLAIN_NO:
        r = cp.check(t, e["replies"], e["model_reply"], VOCAB, opts)
        show("gate: not a plain no: %s" % t, r["verdict"])
        check("gate: not understood as a no: %s" % t, r["verdict"] != "understood", r["verdict"])
    # The same plain no is not understood where the line is not a yes/no question
    open_line = {"strict": False, "npc_line": "Var ligger biblioteket?"}
    r = cp.check("nej", e["replies"], e["model_reply"], VOCAB, open_line)
    check("gate: a no to an open question is not understood", r["verdict"] != "understood", r["verdict"])
    check("gate: yes_no_of reads a plain no as no", cp.yes_no_of("Nej, tyvärr.") == "no")
    check("gate: yes_no_of reads a yes and a no together as neither", cp.yes_no_of("Ja, nej.") == "")


def section_lesson():
    """The lesson path (test_visits.lesson, the mirror of _lesson_turn): the reply to a refusal."""
    e = EX["fatima_fika"]
    for t in PLAIN_NO:
        r = tv.lesson(t, "fatima_fika")
        show("lesson fika: %s" % t, "%s | %s" % (r["path"], r["npc"]))
        check("lesson fika: a plain no is answered, not judged wrong: %s" % t, r["path"] == "ok", r["path"])
        check("lesson fika: the refusal is not answered with the yes followup: %s" % t,
              e["followup"] not in r["npc"], r["npc"])
        check("lesson fika: the refusal asks when, not whether: %s" % t,
              "När passar det dig" in r["npc"], r["npc"])
        check("lesson fika: no question about the learner's meaning: %s" % t, "menar du" not in r["npc"], r["npc"])
    r = tv.lesson("Nej, inte idag.", "fatima_fika")
    check("lesson fika: a plan refusal keeps its phrase", "inte idag då" in r["npc"], r["npc"])
    r = tv.lesson("Ja, gärna!", "fatima_fika")
    check("lesson fika: a yes is unchanged (the followup)", r["path"] == "ok" and r["npc"] == e["followup"], r["npc"])
    for eid in YES_NO_EXCHANGES:
        ex = EX[eid]
        r = tv.lesson("nej", eid)
        show("lesson %s: nej" % eid, "%s | %s" % (r["path"], r["npc"]))
        check("lesson %s: a plain nej is answered" % eid, r["path"] == "ok", r["path"])
        check("lesson %s: the refusal is not the yes followup" % eid, ex["followup"] not in r["npc"], r["npc"])
        check("lesson %s: the refusal gets a reply" % eid, r["npc"].strip() != "", r["npc"])
    for eid in DRILLS_WITH_YES_NO:
        r = tv.lesson("nej", eid)
        show("drill %s: nej" % eid, "%s | %s" % (r["path"], r["npc"]))
        check("drill %s: a plain nej is still wrong in a grammar drill" % eid, r["path"] == "wrong", r["path"])
    r = tv.lesson("Nej, tack. Kommer du hem till mig?", "fatima_fika")
    check("lesson fika: a refusal with a visit question still answers the visit",
          tv.FATIMA_VISIT in r["npc"] and r["path"] in ("ok", "drop"), "%s | %s" % (r["path"], r["npc"]))
    for t in NOT_PLAIN_NO:
        r = tv.lesson(t, "fatima_fika")
        show("lesson fika (not plain): %s" % t, "%s | %s" % (r["path"], r["npc"]))
        check("lesson fika: not a plain no is not understood: %s" % t, r["path"] != "ok" or "Okej" not in r["npc"], r["path"])


def section_multi_turn():
    """A talk that continues from the refusal: the NPC's question stays open for the next line (the same state)."""
    st = ENG["new_state"]()
    ENG["propose"](st, "fika")
    r1 = tv.lesson("nej", "fatima_fika", st=st)
    check("multi-turn: the refusal asks when, and the question stays open",
          r1["path"] == "ok" and st["pending"].get("t") == "plan_when", "%s | %r" % (r1["npc"], st["pending"]))
    ctx = tv.npc_ctx("fatima")
    r2 = ENG["turn"]("På fredag.", st, ctx)
    show("multi-turn: På fredag", r2["sv"])
    check("multi-turn: the time is answered with the day the learner said", "fredag" in r2["sv"], r2["sv"])
    check("multi-turn: the answer is understood", bool(r2["understood"]), r2["sv"])
    check("multi-turn: no meaning question about a day the learner said", "menar du" not in r2["sv"], r2["sv"])

    st2 = ENG["new_state"]()
    r1 = tv.lesson("nej", "fatima_buns", st=st2)
    show("multi-turn (no plan): nej", r1["npc"])
    check("multi-turn (no plan): a plain nej gets a short Okej", r1["path"] == "ok" and r1["npc"].startswith("Okej"),
          "%s | %s" % (r1["path"], r1["npc"]))
    r2 = ENG["turn"]("Jag gillar kaffe.", st2, ctx)
    show("multi-turn (no plan): Jag gillar kaffe", r2["sv"])
    check("multi-turn (no plan): the talk goes on with what the learner says", bool(r2["understood"]) and "menar du" not in r2["sv"],
          r2["sv"])


def section_nonsense():
    """Nonsense and unrelated lines stay misses, even with a no or a topic word in them."""
    for t in ["Blåbär sjunger mig.", "Nej, katten sjunger.", "Blåbär sjunger nej."]:
        r = tv.lesson(t, "fatima_fika")
        show("nonsense: %s" % t, "%s | %s" % (r["path"], r["npc"]))
        check("nonsense: not rewarded: %s" % t, r["path"] == "wrong", r["path"])


def section_wiring():
    """The panel's text and calls (conversation_panel.gd, dialogue.gd, answer_checker.gd). Text checks only."""
    panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
    dialogue = open(os.path.join(ROOT, "scripts", "core", "dialogue.gd"), encoding="utf-8").read()
    checker = open(os.path.join(ROOT, "scripts", "core", "answer_checker.gd"), encoding="utf-8").read()
    check("wiring: the task line in a conversation does not give the answer", "Answer in your own words, in Swedish." in panel)
    check("wiring: the task line names the answer only in a drill", "(drill_line and Settings.get_value(\"show_task_hints\"))" in panel)
    check("wiring: a miss in a conversation does not speak the model",
          "if drill_miss:\n\t\t\tVoice.speak(_fill(result.best), _speed.value)" in panel)
    check("wiring: a miss in a conversation says it did not follow",
          "I didn't quite follow that. Say it in your own words" in panel)
    check("wiring: a plain no is answered by the engine's decline",
          "Dialogue.decline(all_moves, _st, ctx)" in panel and "AnswerChecker.yes_no_of(answer) == \"no\"" in panel)
    check("wiring: the free-talk help line gives no example sentence", "«Vad kostar" not in panel and "«Kan jag jobba här?»" not in panel)
    check("wiring: dialogue.gd has decline", "static func decline(" in dialogue)
    check("wiring: answer_checker.gd has the question test, the no reader and the plain-no gate",
          "static func is_yes_no_question(" in checker and "static func yes_no_of(" in checker and "static func _plain_no(" in checker)
    check("wiring: the grammar drill still shows its answer when the setting is on", "What to do: \" + ex.intent_en" in panel)


def main():
    section_question_shape()
    section_gate()
    section_lesson()
    section_multi_turn()
    section_nonsense()
    section_wiring()
    for status, name, detail in REPORT:
        if status == "FAIL" or VERBOSE:
            print("%s %s%s" % (status, name, (" | " + str(detail)) if detail and status == "FAIL" else ""))
    print("Checks: %d, failed: %d" % (len(REPORT), len(FAILS)))
    print("Answer checker: checker_port.py (Python port). Godot not run.")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
