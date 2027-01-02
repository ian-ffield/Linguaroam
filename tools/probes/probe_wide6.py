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
    ("astrid", ["Hej! Får jag betala med kort?"]),
    ("astrid", ["Hej! Har du något sött?", "Jag tar den."]),
    ("astrid", ["Hej! Vad heter kaffet?"]),
    ("astrid", ["Hej! Det är ganska dyrt här.", "Jaså, ja."]),
    ("astrid", ["Hej, tack för maten!"]),
    ("maja", ["Hej! Finns det något billigt?", "Ja, tack."]),
    ("maja", ["Hej! Jag vill ha två äpplen och en banan."]),
    ("maja", ["Hej! Var ligger bröden?"]),
    ("maja", ["Hej! Vad är klockan?"]),
    ("erik", ["Hej! Jag vill ha en biljett till Uppsala, enkel, tack."]),
    ("erik", ["Hej! Vad kostar det att åka till Uppsala?"]),
    ("erik", ["Hej! Är tåget försenat?"]),
    ("viktor", ["Hej! Vad händer på gymmet?"]),
    ("viktor", ["Hej! Jag tycker inte om att träna."]),
    ("viktor", ["Hej! Får jag använda gymmet idag?"]),
    ("elsa", ["Hej Elsa! Hur gammal är du?"]),
    ("elsa", ["Hej! Jag tycker om musik. Och du?"]),
    ("eva", ["Hej! Hur säger man tack på engelska?"]),
    ("sven", ["Hej! Jag tycker om fotboll."]),
    ("goran", ["Hej! Jag är hungrig."]),
    ("karin", ["Hej! Det är varmt idag."]),
    ("omar", ["Hej! Var kommer du ifrån?"]),
    ("linnea", ["Hej! Jag mår bra idag.", "Och du?"]),
    ("fatima", ["Hej! Vilken dag är det idag?"]),
    ("annika", ["Hej! Jag har en hund.", "Vad heter den?"]),
    ("kalle", ["Hej! Jag bor i Uppsala.", "Hur är det där?"]),
    ("nurse", ["Hej! Jag har ont i halsen."]),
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
