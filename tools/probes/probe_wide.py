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
    # Café (Astrid)
    ("astrid", ["Hej!", "Jag vill ha en kaffe.", "Tack. Hur mycket kostar det?", "Okej, tack. Hej då!"]),
    ("astrid", ["Hej! Hur mår du?", "Jag mår bra, tack. Och du?", "Det är fint väder idag.", "Ja, jag tycker om sommar."]),
    ("astrid", ["Hej, en kanelbulle, tack.", "Har ni kanelbullar?", "Vad kostar en kaka?", "Det blir bra. Kan jag betala med kort?"]),
    ("astrid", ["Hej!", "Jag heter Ali.", "Var bor du?", "Jag bor i Solberga."]),
    ("astrid", ["Hej!", "Jag är ny här.", "Jag har bott i Sverige i två månader."]),
    ("astrid", ["Hej, jag vill ha en kaffe med mjölk.", "Ja, tack. Och en bulle."]),
    ("astrid", ["Ursäkta, var är toaletten?"]),
    ("astrid", ["Kan jag sitta här?"]),
    ("astrid", ["Jag är trött idag."]),
    ("astrid", ["Vad är bäst här?"]),
    ("astrid", ["Jag förstår inte. Kan du säga det långsamt?"]),
    ("astrid", ["Hej! Jag har glömt min plånbok.", "Kan jag betala senare?"]),
    ("astrid", ["Hej! Det är en fin kaka.", "Tack! Vad heter den?"]),
    ("astrid", ["Hej!", "Jag gillar att läsa.", "Vilka böcker läser du?"]),
    # Shop (Maja)
    ("maja", ["Hej! Har ni bröd?", "Ja, ett bröd tack.", "Tack! Ha en bra dag!"]),
    ("maja", ["Hej, var finns mjölken?"]),
    ("maja", ["Hej! Jag letar efter ost.", "Hur mycket kostar den?", "Jag tar den."]),
    ("maja", ["Hej, vad kostar äpplena?"]),
    ("maja", ["Jag vill ha två äpplen och en banan."]),
    ("maja", ["Finns det glutenfri mat?"]),
    ("maja", ["Jag har inga pengar.", "Okej, hej då."]),
    ("maja", ["Hej! Det är dyrt här.", "Kan jag få rabatt?"]),
    # Station ticket counter (Erik)
    ("erik", ["Hej! En biljett till Uppsala, tack.", "Enkel eller tur och retur?", "Enkel, tack."]),
    ("erik", ["När går nästa tåg?"]),
    ("erik", ["Var är perrongen?"]),
    ("erik", ["Tåget är försenat, va?"]),
    ("erik", ["Hur länge måste jag vänta?"]),
    ("erik", ["Hej! Kan jag få en biljett till Stockholm?"]),
    # Gym (Viktor)
    ("viktor", ["Hej! Jag vill köpa ett gymkort.", "Vad kostar det?", "Ja, tack."]),
    ("viktor", ["Hej! Får jag träna här?"]),
    ("viktor", ["Hur länge är gymmet öppet?"]),
    ("viktor", ["Jag är ny i stan. Jag vill börja träna."]),
    # Open chats
    ("elsa", ["Hej Elsa!", "Vad heter du?", "Jag heter Ali. Var kommer du ifrån?", "Jag kommer från Irak."]),
    ("elsa", ["Hej!", "Vad gör du på fritiden?", "Jag gillar att simma."]),
    ("elsa", ["Hej! Hur är vädret?", "Det regnar!", "Tack för samtalet, hej då!"]),
    ("eva", ["Hej Eva!", "Hur säger man 'thank you' på svenska?", "Vad betyder 'tack'?"]),
    ("nurse", ["Hej! Jag har ont i huvudet."]),
    ("student", ["Hej! Jag pluggar på universitetet.", "Vad studerar du?"]),
    ("goran", ["Hej! Vad gör du i helgen?"]),
    ("fatima", ["Hej! Har du barn?"]),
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
