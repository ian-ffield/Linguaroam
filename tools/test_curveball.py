#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Curveball checks for the talk engine: off-script lines (a change of subject, a question back, a joke, an apology,
a compliment, a word the talk does not know) must get an answer that fits, and the talk must keep moving.

Usage: python3 tools/test_curveball.py        exit 0 = all checks pass, 1 = a check failed.
Plays through test_dialogue.py's engine (plain GDScript, read by Python line by line)."""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td

ENG = td.load_engine()
td.build_glossary(ENG)
ENGLISH_MARKS = [" the ", " I ", " you ", " and ", " is ", " want ", " please "]
FAILS: list = []
KNOWN_GAPS: list = []


def play(title, who, steps, **more):
    """Plays the steps and returns the NPC's replies in order, checking the rules every reply must keep."""
    ctx = td.ctx_for(who, **more)
    st = ENG["new_state"]()
    replies = [ENG["opening"](st, ctx)["sv"]]
    for text in steps:
        r = ENG["turn"](text, st, ctx)
        sv = r["sv"]
        replies.append(sv)
        if sv.strip() == "":
            FAILS.append("%s: empty reply after «%s»" % (title, text))
        if sv == replies[-2]:
            FAILS.append("%s: the same line again after «%s»: %s" % (title, text, sv))
        if sv.replace("«", "").count("?") > 1:
            FAILS.append("%s: two questions after «%s»: %s" % (title, text, sv))
        if any(mark in " " + sv + " " for mark in ENGLISH_MARKS):
            FAILS.append("%s: English in the answer to «%s»: %s" % (title, text, sv))
        if r["close"]:
            break
    return replies


def expect(title, reply, has=None, hasnt=None):
    if has is not None and has.lower() not in reply.lower():
        FAILS.append("%s: expected «%s» in «%s»" % (title, has, reply))
    if hasnt is not None and hasnt.lower() in reply.lower():
        FAILS.append("%s: did not expect «%s» in «%s»" % (title, hasnt, reply))


def main():
    # 1. Weather mid-order: the weather is answered, the word is not questioned
    rs = play("Café: weather mid-order", "astrid", ["Hej! Hur mår du?", "Bra, tack! Det är fint väder idag, eller hur?",
        "en kaffe, tack", "Tack! Och det är väldigt varmt här."])
    expect("weather", rs[-1], has="varmt", hasnt="menar")

    # 2. A question about the shop, then a question about her life: not answered with the shop's stock
    rs = play("Café: has she been there", "astrid", ["Hej! Hur mår du?", "Jag ska flytta till Stockholm nästa vecka.", "Har du varit där?"])
    expect("has she been there", rs[-1], hasnt="har vi inte")

    # 3. A compliment on her cake is thanked, not questioned
    rs = play("Café: compliment", "astrid", ["Hej!", "Din kaka ser jättegod ut!"])
    expect("compliment", rs[-1], has="Tack", hasnt="menar")

    # 4. "Kan du säga det igen?" repeats the line before the mix-up
    rs = play("Café: asks her to repeat", "astrid", ["Förlåt, jag förstår inte. Kan du säga det igen?"])
    expect("repeat", rs[-1], has="Vad får det lov att vara", hasnt="Hur menar du")

    # 5. Two English lines in a row get two different answers
    rs = play("Café: English", "astrid", ["I want a coffee, please.", "Sorry, what did you say?"])
    if rs[-1] == rs[-2]:
        FAILS.append("English: the same answer twice")

    # 6. "då" ends an order and is not a product
    rs = play("Café: then", "astrid", ["Tack, en kaffe då."])
    expect("then", rs[-1], hasnt="förstod")

    # 7. An acknowledgement does not bring back an old question with a new purchase
    rs = play("Café: ack then order", "astrid", ["Har ni bullar utan socker?", "Okej. Då en kaffe."])
    if rs[-1].replace("«", "").count("?") > 1:
        FAILS.append("ack then order: two questions: %s" % rs[-1])

    # 8. A word the talk knows is not asked about, in a sentence it mostly follows
    rs = play("Café: kronor", "astrid", ["Hej, jag skulle vilja ha en kaffe och en bulle, men jag har bara tjugo kronor."])
    expect("kronor", rs[-1], hasnt="menar du med «kronor»")

    # 9. An ordinary long remark with one unknown word gets "Berätta mer" rather than a question about that word
    rs = play("Shop: moving to the countryside", "maja", ["Jag tänker på att flytta till landet."])
    expect("countryside", rs[-1], has="Berätta mer")

    # 10. A "what is best" question gets a recommendation
    rs = play("Café: what is best", "astrid", ["Vet inte. Vad är bäst?"])
    expect("best", rs[-1], has="Vi har")

    # 11. Repeated sentences are not said again in one talk
    rs = play("Elsa: repeats", "elsa", ["Gillar du musik?", "Jag gillar musik också. Hej då!"])
    expect("elsa repeat", rs[-1], hasnt="Jag lyssnar mycket när jag går")

    # 12. An apology at the counter
    rs = play("Station: late", "erik", ["Hej! Förlåt att jag är sen!"])
    expect("late", rs[-1], has="Ingen fara")

    # 13. A question about her pet is answered as a question about a pet, not as a word lookup
    rs = play("Café: her dog", "astrid", ["Vad heter din hund?"])
    expect("dog", rs[-1], hasnt="Fråga Eva")

    # 14. Known gap, recorded: changing one's mind about a purchase needs a refund rule (money), so it is not decided here
    rs = play("Café: change of mind", "astrid", ["en kaffe, tack", "Nej, vänta. Ett te istället."])
    if "te" in rs[-1].lower() and "kaffe" in rs[-1].lower():
        KNOWN_GAPS.append("change of mind: a second item is sold; no refund yet (needs a money rule)")

    for g in KNOWN_GAPS:
        print("KNOWN GAP: " + g)
    for f in FAILS:
        print("FAIL: " + f)
    print("Curveball checks: %d failed" % len(FAILS) if FAILS else "Curveball checks: OK")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
