#!/usr/bin/env python3
"""Plays realistic multi-turn learner talks through the test copy's talk engine and prints the transcript.

Usage: python3 -B -I probe_wide.py [A2]
Nothing is written to the project. Each talk starts from the NPC's opening line."""
import os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import test_dialogue as td

ENG = td.load_engine()
td.build_glossary(ENG)
TUTOR = td.TUTOR

LEVEL = sys.argv[1] if len(sys.argv) > 1 else "A2"

TALKS = [
    ("astrid", ["Hej! Kan jag få två kaffe?"]),
    ("astrid", ["Hej! Vad har ni för fika?", "Är kanelbullen god?"]),
    ("astrid", ["Hej! Jag tar en kaka.", "Ja, tack."]),
    ("astrid", ["Hej! Var ligger toaletten?"]),
    ("astrid", ["Hej! Får jag sitta här?"]),
    ("astrid", ["Hej! Jag heter Lisa.", "Trevligt att träffas!"]),
    ("astrid", ["Hej! En kopp te, tack. Det är allt."]),
    ("astrid", ["Hej! En kaffe, tack. Hej då!"]),
    ("maja", ["Hej! Har ni mjölk utan laktos?"]),
    ("maja", ["Hej! Vad kostar två bananer?", "Jag tar två, tack."]),
    ("maja", ["Hej! Kan jag få en påse?"]),
    ("maja", ["Hej! Jag tar två bröd.", "Nej, tack. Det är bra."]),
    ("erik", ["Hej! När går nästa tåg till Uppsala?"]),
    ("erik", ["Hej! Jag vill ha en enkelbiljett.", "Kan jag betala med kort?"]),
    ("erik", ["Hej! Tack, det var bra."]),
    ("viktor", ["Hej! Jag vill träna.", "Ja, tack."]),
    ("viktor", ["Hej! Hur länge är gymmet öppet?"]),
    ("viktor", ["Hej! Har du ett gymkort?"]),
    ("eva", ["Hej! Jag heter Anna.", "Vad heter du?"]),
    ("eva", ["Hej! Hur säger man good morning på svenska?"]),
    ("nurse", ["Hej! Jag har feber.", "Vad ska jag ta?"]),
    ("nurse", ["Hej! Tack för hjälpen!"]),
    ("sven", ["Hej! Jag bor i Stockholm.", "Och du?"]),
    ("karin", ["Hej! Vad gör du på helgen?"]),
    ("student", ["Hej! Jag vill lära mig svenska."]),
    ("goran", ["Hej! Jag gillar kaffe och bullar."]),
]


def play(who, steps):
    if who in ("astrid", "maja", "erik", "viktor"):
        ctx = td.ctx_for(who, tutor=TUTOR.profile(LEVEL, True, False))
    else:  # open chats have no shop: the harness would otherwise give them the grocery range
        ctx = td.ctx_for(who, at_work=False, products=[], tutor=TUTOR.profile(LEVEL, True, False))
    st = ENG["new_state"]()
    print("== %s" % who)
    print("   NPC: %s" % ENG["opening"](st, ctx)["sv"])
    for text in steps:
        r = ENG["turn"](text, st, ctx)
        print("   You: %s" % text)
        print("   NPC: %s" % r["sv"])
        print("        (%s)" % r["en"])
        if r["close"]:
            print("   [talk closed]")
            break


for who, steps in TALKS:
    play(who, steps)
