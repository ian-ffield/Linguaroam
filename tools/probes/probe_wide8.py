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
    ("maja", ["Hej! Jag vill köpa mjölk och två bröd.", "Vad kostar det?"]),
    ("maja", ["Hej! Jag vill köpa mjölk och två bröd.", "Hur mycket blir det totalt?"]),
    ("astrid", ["Hej! Jag tar en kaffe.", "Vad kostar det?"]),
    ("astrid", ["Hej! Jag tar en kaffe.", "Vad kostar en kanelbulle?"]),
    ("nurse", ["Hej! Jag mår dåligt.", "Ja, tack."]),
    ("nurse", ["Hej! Jag mår dåligt.", "Jag har feber."]),
    ("viktor", ["Hej! Jag vill bli medlem.", "Ja, tack.", "Vad kostar det?"]),
    ("viktor", ["Hej! Vad kostar det att träna?"]),
    ("erik", ["Hej! Vilket spår går tåget till Uppsala?"]),
    ("erik", ["Hej! Går tåget till Stockholm härifrån?"]),
    ("eva", ["Hej! Jag heter Lisa. Hur stavar man Lisa?"]),
    ("sven", ["Hej! Jag är ny här.", "Var bor du?"]),
    ("omar", ["Hej! Jag har precis flyttat hit."]),
    ("kalle", ["Hej! Hur gammal är du?"]),
    ("elsa", ["Hej! Jag är trött idag."]),
    ("karin", ["Hej! Vad gör du i helgen?"]),
    ("linnea", ["Hej! Vad ska du göra idag?"]),
    ("fatima", ["Hej! Vad heter du?", "Jag heter Lisa. Och du?"]),
    ("goran", ["Hej! Jag tycker inte om att vänta.", "Hur länge tar det?"]),
    ("annika", ["Hej! Har du något för huvudvärk?"]),
    ("student", ["Hej! Vad är det för fest här?"]),
    ("maja", ["Hej! Vad kostar ett bröd och en yoghurt tillsammans?"]),
    ("maja", ["Hej! Har du mjölk utan laktos?"]),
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
