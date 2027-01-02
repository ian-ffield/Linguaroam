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
    ("astrid", ["Hej! Vad kostar en kaffe och en kanelbulle?"]),
    ("astrid", ["Hej! Jag vill ha två kanelbullar och en kaffe, tack."]),
    ("astrid", ["Hej! Har ni smörgåsar?"]),
    ("astrid", ["Hej! Får jag betala med Swish?"]),
    ("astrid", ["Hej! Kan jag sitta här?"]),
    ("maja", ["Hej! Var finns bröden?"]),
    ("maja", ["Hej! Jag vill ha en påse, tack."]),
    ("maja", ["Hej! Hur mycket är en liter mjölk?"]),
    ("erik", ["Hej! Hur mycket kostar en resa till Uppsala?"]),
    ("erik", ["Hej! Jag vill ha två biljetter till Uppsala."]),
    ("erik", ["Hej! Är tåget försenat?"]),
    ("viktor", ["Hej! Hur ofta kan jag träna?"]),
    ("viktor", ["Hej! Jag tränar på måndagar."]),
    ("eva", ["Hej! Vad betyder 'grannar'?"]),
    ("eva", ["Hej! Hur säger man 'hello' på svenska?"]),
    ("elsa", ["Hej! Jag gillar att promenera.", "Var promenerar du?"]),
    ("elsa", ["Hej! Jag har en hund."]),
    ("sven", ["Hej! Jag har en fråga om stan."]),
    ("sven", ["Hej! Jag är lite trött och hungrig."]),
    ("karin", ["Hej! Vad är det för väder idag?"]),
    ("karin", ["Hej! Jag har ont i ryggen."]),
    ("omar", ["Hej! Vad tycker du om Solberga?"]),
    ("linnea", ["Hej! Jag har en syster."]),
    ("kalle", ["Hej! Jag är från Irak.", "Och du, var är du från?"]),
    ("fatima", ["Hej! Jag är glad idag."]),
    ("goran", ["Hej! Har du barn?"]),
    ("annika", ["Hej! Jag jobbar på sjukhuset."]),
    ("student", ["Hej! Pluggar du svenska?"]),
    ("nurse", ["Hej! Jag har ont i halsen.", "Vad ska jag göra?"]),
    ("nurse", ["Hej! Jag har tappat bort min telefon."]),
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
