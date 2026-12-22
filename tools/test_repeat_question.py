#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Regression checks for the repeated question in a talk (QA cycle 4).

Usage:  python3 -I tools/test_repeat_question.py     (exit 0 = all good, 1 = a check failed)

Defect seen live (served build 0.9.83, Leo; learner state in tools/fixtures/learner_leo.json):
    Leo: Tjena! Läget?      (leo_hi)
    You: Bra och du
    Leo: Lugnt, lugnt.
    Leo: Läget?             (open_laget: the same question again)
Rule: a line whose words were all said already by that person in this talk is not offered again.

Checks
  1. The live transcripts, as recorded in the game before the rule: Leo's repeats, Ingrid's does not.
  2. The rule in learner_port.talk, with the learner state copied from the browser save: Leo's talk has no
     repeat and still asks the other questions; Ingrid's talk is unchanged.
  3. The same rule in lesson_picker_port.talk_turns (the mirror used by test_opening), with negative cases.
  4. A text check of conversation_panel.gd: the rule and the New topic guard are in the GDScript.
     Godot is not run here, so the GDScript is not parsed or executed by this file.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lesson_picker_port as lp  # noqa: E402
import learner_port as lr  # noqa: E402

ROOT = lp.ROOT
FAILS = []
COUNT = [0]

DATA = lp.Data()
BY_ID = {e["id"]: e for e in DATA.exchanges}


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
    print(("PASS " if ok else "FAIL ") + name + ("" if ok or not detail else "  -- " + detail))


def lemma_set(text):
    return {c[0] for c in lp.analyze(DATA, text)["lemmas"]}


def has_repeat(npc_lines):
    """True when an NPC line has all of its words in an earlier NPC line of the same talk."""
    asked = set()
    for text in npc_lines:
        own = lemma_set(text)
        if own and own <= asked:
            return True
        asked |= own
    return False


def line_texts(ids):
    return [BY_ID[i]["npc_line"] for i in ids]


# 1. Live transcripts (recorded in the game, before the rule) ------------------------------------------------
LIVE_LEO = ["leo_hi", "open_laget", "open_och_du", "open_bra"]
LIVE_INGRID = ["greet_morning", "open_laget", "open_bra", "open_och_du"]
check("live Leo transcript repeats 'Läget?' right after 'Tjena! Läget?'", has_repeat(line_texts(LIVE_LEO)))
check("live Ingrid transcript has no repeated question", not has_repeat(line_texts(LIVE_INGRID)))

# 2. The rule in learner_port.talk, learner state from the browser save ----------------------------------------
fx_leo = json.load(open(os.path.join(HERE, "fixtures", "learner_leo.json"), encoding="utf-8"))
fx_ingrid = json.load(open(os.path.join(HERE, "fixtures", "learner_ingrid.json"), encoding="utf-8"))

for weather in ["sun", "cloudy", "rain"]:
    L = lr.Learner(json.loads(json.dumps(fx_leo["learner"])), fx_leo["now"], weather=weather)
    turns, _why = lr.talk(DATA, L, "leo")
    got = [t["id"] for t in turns]
    check(f"Leo talk ({weather}) opens with the greeting and has no repeated question",
          got[:1] == ["leo_hi"] and not has_repeat(line_texts(got)), str(got))
    check(f"Leo talk ({weather}) still asks 'Och du?' and 'Bra?'",
          "open_och_du" in got and "open_bra" in got, str(got))
    check(f"Leo talk ({weather}) has no greeting after the first line",
          not any(BY_ID[i].get("opener") for i in got[1:]), str(got))

L = lr.Learner(json.loads(json.dumps(fx_ingrid["learner"])), fx_ingrid["now"], weather="sun")
turns, _why = lr.talk(DATA, L, "ingrid")
got_i = [t["id"] for t in turns]
check("Ingrid talk is unchanged by the rule (matches her live transcript)", got_i == LIVE_INGRID, str(got_i))
check("Ingrid talk has no repeated question", not has_repeat(line_texts(got_i)))

# 3. The rule in lesson_picker_port.talk_turns -----------------------------------------------------------------
KNOWN = ["hej", "vän", "god", "morgon", "bra", "tack", "läge", "du", "och", "här", "vara", "kul", "höra",
         "till", "att"]
lines, _why = lp.talk_turns(DATA, "leo", start_known=KNOWN, learner_max_new=2)
got = [line[0] for line in lines]
check("talk_turns: Leo is not asked 'Läget?' again after 'Tjena! Läget?'", "open_laget" not in got, str(got))
check("talk_turns: a question whose words were not said yet is still asked (negative case)",
      "open_och_du" in got, str(got))
lines_i, _why = lp.talk_turns(DATA, "ingrid", start_known=KNOWN, learner_max_new=2)
got_i2 = [line[0] for line in lines_i]
check("talk_turns: Ingrid's 'Läget?' is allowed after the greeting, because she did not ask it yet",
      "open_laget" in got_i2, str(got_i2))

# 4. Text check of the GDScript (not parsed or run) ------------------------------------------------------------
panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
check("GDScript: a candidate is skipped when all its words were said in this talk",
      "if not own_words.is_empty() and _all_in(own_words, _visit_lemmas):" in panel)
check("GDScript: the words of each NPC line are recorded for the talk",
      "_visit_lemmas.append_array(Content.lemmas_in(String(pick.exchange.get(\"npc_line\", \"\"))))" in panel)
check("GDScript: New topic is hidden once nothing fits",
      'phase in ["right", "wrong"] or (phase == "talk" and not _exhausted)' in panel)
flag_at = panel.find("_exhausted = true")
drop_at = panel.find("_drop_lesson()\n\t\t\t_say_feedback")
check("GDScript: the exhausted flag is set before the buttons are redrawn by _drop_lesson()",
      flag_at != -1 and drop_at != -1 and flag_at < drop_at or
      (flag_at != -1 and drop_at == -1), f"flag {flag_at} drop {drop_at}")

# 5. Placement result text: no word count from the rank cutoff (QA cycle 4) -----------------------------------
pw = open(os.path.join(ROOT, "scripts", "ui", "placement_window.gd"), encoding="utf-8").read()
check("placement text: no '~%d words' count (known_rank is a rank cutoff, the lexicon has 287 words)",
      "~%d words" not in pw and "most common words in our starter set" in pw)
check("placement text: the format call has one argument to match its one %s",
      ") % _result.cefr" in pw)
check("placement tooltip: no '500 most common words' claim (the starter set has 287 words)",
      "500 most common" not in pw and "our starter set" in pw)

print()
print(f"Checks: {COUNT[0]}, failed: {len(FAILS)}")
if FAILS:
    print("FAILED: " + "; ".join(FAILS))
sys.exit(1 if FAILS else 0)
