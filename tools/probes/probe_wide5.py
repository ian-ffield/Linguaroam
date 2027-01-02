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
    ("erik", ["Hej! Förlåt, jag förstår inte."]),
    ("erik", ["Hej! Vilket spår går tåget till Uppsala från?"]),
    ("erik", ["Hej! När kommer tåget?"]),
    ("erik", ["Hej! Jag tar en biljett. Tack och hej!"]),
    ("astrid", ["Hej! Jag tar två kanelbullar och en kaffe, tack."]),
    ("astrid", ["Hej! Vad kostar en te?", "Och en bulle?"]),
    ("astrid", ["Hej! Har ni glutenfri mat?"]),
    ("astrid", ["Hej! Vad säger du om vädret?"]),
    ("maja", ["Hej! Vad kostar ett bröd?"]),
    ("maja", ["Hej! Jag vill ha ost. Det är allt."]),
    ("maja", ["Hej! Kan jag få ett kvitto?"]),
    ("viktor", ["Hej! Jag ska börja träna idag.", "Hur mycket kostar det?"]),
    ("viktor", ["Hej! Är det bra för kroppen?"]),
    ("elsa", ["Hej Elsa! Vad gör du i helgen?"]),
    ("elsa", ["Hej! Jag är glad idag!"]),
    ("elsa", ["Hej! Vad tycker du om Sverige?"]),
    ("eva", ["Hej Eva! Vad betyder bra?"]),
    ("sven", ["Hej! Jag gillar att gå i skogen.", "Och du?"]),
    ("goran", ["Hej! Jag är trött.", "Har du sovit bra?", "Och du?"]),
    ("karin", ["Hej! Vad är din favoritmat?"]),
    ("omar", ["Hej! Jag jobbar här.", "Vad gör du här?"]),
    ("student", ["Hej! Jag studerar matematik.", "Vad studerar du?"]),
    ("nurse", ["Hej! Jag mår dåligt.", "Ja, tack."]),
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
