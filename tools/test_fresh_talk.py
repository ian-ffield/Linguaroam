#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA cycle 8: fresh-learner talks. Run from anywhere: python3 tools/test_fresh_talk.py

Rule under test (from the QA brief): a fresh-learner conversation has at least four NPC lines and introduces at
most two new words per talk.

Scope, stated plainly:
  * Applies to learners who hold the starter set (58 known words) and have not passed the second placement band
    (fewer than 117 known). That is the band where talk_new_left() is not 9999.
  * Does NOT apply to a learner with fewer than 58 known words (a zero-word save or a complete beginner). A talk for
    them cannot have four lines with at most two new words and real content, so the old per-line budget is kept.
    This is an explicit exception, recorded in the cycle 8 notes as an open decision for the owner.

Uses learner_port.talk, which mirrors conversation_panel.gd turn by turn (not lesson_picker_port.talk_turns, which
marks words known within a talk and so is not what the game does).
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import lesson_picker_port as lp  # noqa: E402
import learner_port as lr  # noqa: E402

FAILS = []
COUNT = [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
        print("FAIL %s  -- %s" % (name, detail))


data = lp.Data(ROOT)
LEX = sorted(json.load(open(os.path.join(ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"],
             key=lambda w: w["rank"])
NPCS = sorted(data.npc_ids)
AUTHORED = {"elsa_gillar_musik_too", "fatima_har_familj", "ingrid_hur_stan", "leo_ar_du_har"}


def learner_upto(max_rank):
    """A learner who knows every lexicon word up to max_rank (rec 0.8, the same seeding as apply_placement)."""
    base = {"words": {}, "history": [], "skills": {}, "recent_results": [], "friendship": {}}
    L = lr.Learner(base, now=1_000_000.0)
    for w in LEX:
        if w["rank"] <= max_rank:
            L.words[w["id"]] = {"rec": 0.8, "card": None, "seen": 2}
    return L


def distinct_new(turns):
    out = set()
    for t in turns:
        out |= set(t["new_words"])
    return out


# --- 1. The limit function ---------------------------------------------------------------------------------
check("limit: 57 known is below the starter set (no cap)", lp.talk_new_left(57, 0) == 9999)
check("limit: 58 known starts with two new words", lp.talk_new_left(58, 0) == 2)
check("limit: one introduced leaves one", lp.talk_new_left(58, 1) == 1)
check("limit: two introduced leaves none", lp.talk_new_left(58, 2) == 0)
check("limit: 116 known is still inside the fresh band", lp.talk_new_left(116, 0) == 2)
check("limit: 117 known (second band passed) is not capped", lp.talk_new_left(117, 0) == 9999)
check("limit: zero-word learner is the documented exception (not capped)", lp.talk_new_left(0, 0) == 9999)

# --- 2. Starter set: every NPC gets at least four lines with at most two new words -------------------------
for label, top in (("starter set (58 known)", 58), ("top of fresh band (116 known)", 116)):
    lens, reasons = [], {}
    for npc in NPCS:
        L = learner_upto(top)
        turns, reason = lr.talk(data, L, npc)
        lens.append(len(turns))
        reasons[reason] = reasons.get(reason, 0) + 1
        ids = [t["id"] for t in turns]
        check("%s: %s talk has at least 4 lines" % (label, npc), len(turns) >= 4,
              "%d lines (%s) %s" % (len(turns), reason, ids))
        check("%s: %s talk introduces at most 2 new words" % (label, npc), len(distinct_new(turns)) <= 2,
              "new=%s" % sorted(distinct_new(turns)))
        check("%s: %s talk repeats no line" % (label, npc), len(set(ids)) == len(ids), str(ids))
        for i, t in enumerate(turns):
            opener = next(e for e in data.exchanges if e["id"] == t["id"]).get("opener", False)
            check("%s: %s line %d is not a greeting after the first" % (label, npc, i), not (opener and i > 0))
    print("%s: %d of %d NPCs have >= 4 lines; min %d; reasons %s"
          % (label, sum(1 for n in lens if n >= 4), len(NPCS), min(lens), reasons))

# --- 3. The cap has teeth: without it, the same learners go over two new words --------------------------
real = lp.talk_new_left
try:
    lp.talk_new_left = lambda known, introduced: 9999
    over = 0
    for npc in NPCS:
        turns, _ = lr.talk(data, learner_upto(58), npc)
        if len(distinct_new(turns)) > 2:
            over += 1
    check("teeth: with the cap removed, some starter-set talks exceed two new words", over > 0,
          "no talk exceeded two new words without the cap, so the cap is not tested")
finally:
    lp.talk_new_left = real

# --- 4. The four authored lines are only offered once the starter set is held ---------------------------
for ex_id in sorted(AUTHORED):
    ex = next(e for e in data.exchanges if e["id"] == ex_id)
    check("%s needs the starter set (min_known 58)" % ex_id, ex.get("min_known") == 58, str(ex.get("min_known")))
    check("%s is a follow-up to a greeting (after_greeting)" % ex_id, ex.get("after_greeting") is True)
    L = learner_upto(0)
    ctx = L.context(ex["npc"], data)
    ctx["known_count"] = 0
    r = lp.score(data, ex, ctx)
    check("%s is not offered to a zero-word learner" % ex_id,
          not r["eligible"] and r["reason"] == "needs more known words", "%s %s" % (r["eligible"], r["reason"]))

# Zero-word learners never receive an authored line in a talk.
for npc in NPCS:
    turns, _ = lr.talk(data, learner_upto(0), npc)
    got = AUTHORED.intersection(t["id"] for t in turns)
    check("zero-word talk with %s holds no starter-set-only line" % npc, not got, str(sorted(got)))

# --- 5. GDScript wiring (the drift check in lesson_picker_port covers the constants; these cover the calls) ----
picker = open(os.path.join(ROOT, "scripts", "core", "lesson_picker.gd"), encoding="utf-8").read()
panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
check("gd: lesson_picker.gd defines talk_new_left", "static func talk_new_left(" in picker)
check("gd: pick() skips a line over talk_left",
      "if r.new_words.size() > int(ctx.get(\"talk_left\", 9999)):" in picker)
check("gd: score() gates min_known", "int(ex.get(\"min_known\", 0)) > int(ctx.get(\"known_count\", 0))" in picker)
check("gd: open() fixes the starting known count", "_talk_start_known = Learner.known_count()" in panel)
check("gd: open() clears the talk's budget", "\t_talk_budget_ids = []\n" in panel)
check("gd: _next_exchange() charges the picked new words to the talk",
      "_talk_budget_ids.append_array(pick.new_words)" in panel)
check("gd: _context() passes the limit and the starting count",
      "\"known_count\": _talk_start_known, \"talk_left\": talk_left" in panel)

print("Checks: %d, failed: %d" % (COUNT[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
