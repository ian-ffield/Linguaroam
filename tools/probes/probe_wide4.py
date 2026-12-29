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
    ("astrid", ["Hej! Kan jag få en kanelbulle och en kaffe?"]),
    ("astrid", ["Hej! Vad kostar en fika?", "Hur mycket blir det totalt?"]),
    ("astrid", ["Hej! Jag har bara tio kronor."]),
    ("astrid", ["Hej! Vad är det billigaste?"]),
    ("astrid", ["Hej! Jag vill ha en te och en bulle, tack."]),
    ("maja", ["Hej! Har ni färsk fisk?"]),
    ("maja", ["Hej! Vad kostar äpplen?", "Jag tar tre, tack."]),
    ("maja", ["Hej! Har ni öl?"]),
    ("maja", ["Hej! Var finns mjölken?"]),
    ("maja", ["Hej! Jag tar en yoghurt och ett bröd."]),
    ("erik", ["Hej! Hur mycket kostar dagkortet?"]),
    ("erik", ["Hej! Jag vill ha ett dagkort."]),
    ("erik", ["Hej! Vilken perrong går tåget från?"]),
    ("erik", ["Hej! Förlåt, jag förstår inte."]),
    ("viktor", ["Hej! Jag tränar varje dag."]),
    ("viktor", ["Hej! Jag har ont i ryggen."]),
    ("viktor", ["Hej! Vad kostar en månad?"]),
    ("nurse", ["Hej! Jag mår dåligt.", "Ja, tack."]),
    ("nurse", ["Hej! Jag har ont i huvudet och feber."]),
    ("elsa", ["Hej Elsa! Hur mår du?"]),
    ("elsa", ["Hej! Det regnar idag."]),
    ("goran", ["Hej! Jag är trött.", "Och du?"]),
    ("fatima", ["Hej! Jag jobbar på ett kontor.", "Vad jobbar du med?"]),
    ("linnea", ["Hej! Jag är sjuk.", "Vad är ditt namn?"]),
    ("omar", ["Hej! Jag kommer från Syrien.", "Var bor du?"]),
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
