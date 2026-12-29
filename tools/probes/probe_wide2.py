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
    ("astrid", ["Hej! Jag vill ha en kaka.", "Ja, tack."]),
    ("astrid", ["Hej! Vad kostar en kanelbulle?", "Tack! Då tar jag en."]),
    ("astrid", ["Hej!", "Jag vill betala med kontanter."]),
    ("astrid", ["Hej, en kaffe och en kanelbulle, tack.", "Nej, tack. Det är bra."]),
    ("astrid", ["Hej! Tack för kaffet!"]),
    ("astrid", ["Hej!", "Vad heter du?", "Var bor du?"]),
    ("astrid", ["Hej! Jag är från Polen.", "Hur är Sverige?"]),
    ("astrid", ["Hej!", "Jag tycker om kaffe.", "Och du?"]),
    ("astrid", ["Kan jag få en kopp te?"]),
    ("astrid", ["Hej! Vad är klockan?"]),
    ("astrid", ["Hej! Vilken dag är det idag?"]),
    ("astrid", ["Hej, har du wifi?"]),
    ("astrid", ["Förlåt, jag är sen."]),
    ("astrid", ["Hej! Är det här konditoriet?"]),
    ("maja", ["Hej! Vad kostar mjölken?", "Och yoghurten?"]),
    ("maja", ["Hej! Jag vill köpa bröd och ost.", "Ja, tack. Det är allt."]),
    ("maja", ["Hej, har ni ägg?"]),
    ("maja", ["Vad kostar det?"]),
    ("maja", ["Kan jag betala med Swish?"]),
    ("maja", ["Hej! Jag vill ha en banan.", "Nej, tack. Bara en banan."]),
    ("maja", ["Ursäkta, var är kassan?"]),
    ("maja", ["Hej, jag är här för att handla."]),
    ("erik", ["Hej! Kan jag köpa en biljett till Solberga?"]),
    ("erik", ["Hur mycket kostar en biljett till Uppsala?"]),
    ("erik", ["Vilket spår går tåget från?"]),
    ("erik", ["Tack! Hej då!"]),
    ("erik", ["Hej! Jag vill ha en biljett till Uppsala, tur och retur."]),
    ("viktor", ["Hej! Vad kostar ett träningskort?"]),
    ("viktor", ["Nej, tack. Jag tränar inte."]),
    ("viktor", ["Har du en bra tränare?"]),
    ("eva", ["Hej Eva!", "Hur säger man hello på svenska?", "Vad betyder läsa?", "Tack, Eva!"]),
    ("nurse", ["Hej! Jag har ont i magen.", "Ska jag gå hem?"]),
    ("nurse", ["Hej! Jag mår inte bra.", "Vad ska jag göra?"]),
    ("sven", ["Hej! Vad gör du?"]),
    ("karin", ["Hej! Det är kallt idag.", "Ja, jag tar en varm choklad."]),
    ("omar", ["Hej! Vad heter du?", "Jag heter Maria."]),
    ("linnea", ["Hej!", "Jag jobbar på sjukhuset."]),
    ("kalle", ["Hej Kalle! Hur länge bor du här?", "Jag bor här i två år."]),
    ("leo", ["Hej! Jag gillar fotboll.", "Vilket lag?"]),
    ("annika", ["Hej!", "Hur gammal är du?", "Hur många barn har du?"]),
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
