#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Diagnostic (not a test): how long a fresh learner's talk is, and how many new words it brings. No Godot needed.

Usage:  python3 tools/measure_fresh_talk.py [--budget N]

For each NPC, one talk from a learner with no known words, run with tools/learner_port.py (the same rule as
conversation_panel.gd: a word is new while its record is below 0.5, and a line's new words are exposed in the talk).
Prints the NPC lines, the distinct new words and the largest number of new words in one line.

QA cycle 6 finding, measured here: the current picker allows up to two new words per LINE, so a fresh talk is about
two lines and up to four new words. The brief asks for at least four NPC lines and at most two new words per talk.
Reaching that needs fresh-friendly exchanges and a rule for which words count as introduced; this script only
measures. It does not change the game.

Exit code 0 always (it is a report). Run tools/test_*.py for the checks.
"""
import json, os, sys

TOOLS = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, TOOLS)
import lesson_picker_port as lp  # noqa: E402
import learner_port as lr  # noqa: E402

MIN_LINES = 4
BUDGET = 2
if "--budget" in sys.argv:
    BUDGET = int(sys.argv[sys.argv.index("--budget") + 1])


def fresh_learner():
    base = {"words": {}, "history": [], "skills": {}, "recent_results": [], "friendship": {}}
    return lr.Learner(base, now=1_000_000.0)


def main() -> int:
    data = lp.Data()
    npcs = sorted(data.npc_ids)
    rows = []
    for npc in npcs:
        L = fresh_learner()
        turns, reason = lr.talk(data, L, npc)
        distinct, per_line = set(), []
        for t in turns:
            per_line.append(len(t["new_words"]))
            distinct |= set(t["new_words"])
        rows.append((npc, len(turns), reason, len(distinct), max(per_line) if per_line else 0))
    print("Fresh-learner talks (per-line budget as in the game; per-talk budget target: %d new words, %d lines)"
          % (BUDGET, MIN_LINES))
    print("%-10s %5s %-20s %13s %15s" % ("npc", "lines", "reason", "distinct_new", "max_new_a_line"))
    for r in rows:
        print("%-10s %5d %-20s %13d %15d" % r)
    short = [r[0] for r in rows if r[1] < MIN_LINES]
    over = [r[0] for r in rows if r[3] > BUDGET]
    print()
    print("talks under %d NPC lines: %d of %d" % (MIN_LINES, len(short), len(rows)))
    print("talks over %d distinct new words: %d of %d" % (BUDGET, len(over), len(rows)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
