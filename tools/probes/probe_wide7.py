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
    ("astrid", ["Hej! Vad är en kanelbulle på engelska?"]),
    ("astrid", ["Hej! Vad kostar en kaffe?", "Och en te?", "Okej, då tar jag en kaffe."]),
    ("astrid", ["Hej! Jag tycker inte om kaffe."]),
    ("astrid", ["Hej! Vilka tider är ni öppna?"]),
    ("astrid", ["Hej! Är det här kaffet varmt?"]),
    ("maja", ["Hej! Vad finns i kylen?"]),
    ("maja", ["Hej! Jag vill köpa mjölk och två bröd.", "Vad kostar det?"]),
    ("maja", ["Hej! Kan jag betala kontant?"]),
    ("maja", ["Hej! Är det dyrt här?"]),
    ("erik", ["Hej! Vilken tid går tåget till Uppsala?"]),
    ("erik", ["Hej! Jag vill köpa en biljett till Uppsala. Var är biljettautomaten?"]),
    ("erik", ["Hej! Kan jag få ett dagkort, tack?"]),
    ("viktor", ["Hej! Har du något bra tips för att träna?"]),
    ("viktor", ["Hej! Jag vill bli medlem.", "Ja, tack. Hur mycket är det?"]),
    ("eva", ["Hej! Vad är 'tack' på svenska?"]),
    ("elsa", ["Hej Elsa! Vad är ditt favoritställe i stan?"]),
    ("elsa", ["Hej! Jag har en katt.", "Hur gammal är den?"]),
    ("sven", ["Hej! Vad gör du på fritiden?"]),
    ("karin", ["Hej! Jag är nervös för att prata svenska."]),
    ("omar", ["Hej! Jag tycker om att laga mat.", "Vad lagar du?"]),
    ("linnea", ["Hej! Jag tycker om att läsa böcker."]),
    ("kalle", ["Hej! Vad heter du?"]),
    ("fatima", ["Hej! Jag gillar att resa.", "Var har du rest?"]),
    ("annika", ["Hej! Jag har ingen bil."]),
    ("nurse", ["Hej! Jag har snuva.", "Tack, hej då!"]),
    ("student", ["Hej! Hur länge har du bott här?"]),
    ("goran", ["Hej! Jag har glömt min nyckel."]),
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
