#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Player-facing word-count claims must match the game's content (QA cycle 5).

Usage:  python3 -I tools/test_wording.py     (exit 0 = all good, 1 = a check failed)

The lexicon holds 287 words (validate_data.py). Text that states a count must not overstate it:
  - placement result: no "~%d words" from the rank cutoff (known_rank is 900, not a count);
  - placement tooltip: no "500 most common words";
  - word milestone notice: "You know N Swedish words" printed the threshold (200), not the learner's
    count (287), so it now says the milestone was reached.

These are text checks on the GDScript. Godot is not run, so the notice is not shown in a build by this file.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FAILS = []
COUNT = [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
    print(("PASS " if ok else "FAIL ") + name + ("" if ok or not detail else "  -- " + detail))


def read(*parts):
    return open(os.path.join(ROOT, *parts), encoding="utf-8").read()


_lex = json.load(open(os.path.join(ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))
lexicon_words = len(_lex["words"] if isinstance(_lex, dict) and "words" in _lex else _lex)
check("lexicon size is the number the wording is checked against", lexicon_words == 287, str(lexicon_words))

pw = read("scripts", "ui", "placement_window.gd")
check("placement result: no '~%d words' count from the rank cutoff", "~%d words" not in pw)
check("placement result: uses 'the most common words in our starter set'",
      "most common words in our starter set" in pw)
check("placement tooltip: no '500 most common words'", "500 most common" not in pw)
check("placement tooltip: says 'our starter set'", "our starter set" in pw)

pr = read("scripts", "autoload", "progress.gd")
check("milestone notice: no 'You know %d Swedish words' printing the threshold",
      "You know %d Swedish words" not in pr)
check("milestone notice: says the milestone was reached", "you have reached %d Swedish words" in pr)
check("milestone message: says the milestone was reached", "Du har nått %d svenska ord" in pr)

# QA cycle 5: the saved milestone list is read through Missions.announced_ints (see missions.gd).
mg = read("scripts", "core", "missions.gd")
check("missions: announced_ints helper is defined", "static func announced_ints(" in mg)
check("missions: word_milestone tests against the normalised list",
      "var done: Array = announced_ints(announced)" in mg and "not (int(t) in done)" in mg)
check("progress: _check_words reads the saved list through Missions.announced_ints",
      'var announced: Array = Missions.announced_ints(saved)' in pr)
# QA cycle 6: a repeated saved list is written back in _check_words before the early return, not only on a new milestone.
check("missions: announced_needs_cleanup helper is defined", "static func announced_needs_cleanup(" in mg)
check("progress: _check_words writes back a repeated saved list before its early return",
      "Missions.announced_needs_cleanup(saved)" in pr and "m[\"words_announced\"] = announced" in pr
      and pr.index("Missions.announced_needs_cleanup(saved)") < pr.index("if t <= 0:"))

print()
print(f"Checks: {COUNT[0]}, failed: {len(FAILS)}")
if FAILS:
    print("FAILED: " + "; ".join(FAILS))
sys.exit(1 if FAILS else 0)
