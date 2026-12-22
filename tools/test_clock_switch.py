#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA round 4 (QA AND REPAIR BRIEF, cycle 12, continuation): the town clock after a save switch (E-04).

Run: python3 tools/test_clock_switch.py

Reproduction (browser, round 4, Save 3 and Save 2): the town clock did not follow the save that was
played. Save 3 resumed at 06:48 after it was left near 06:16. Save 2 resumed at 08:06 after it was left
at 06:46. The clock shown was the one the previous save had reached.

Cause: scripts/main.gd sets world.day_hour from Progress.clock_hour once, at start (line 156). When a save
slot is played, _switch_slot loads the new save's Progress.clock_hour, but it does not set world.day_hour.
scripts/world/world.gd _update_sky runs every frame and writes Progress.clock_hour = day_hour, so the stale
hour of the previous save replaces the new save's hour on the next frame, and the next save writes it into
the newly played save. A fresh game started from the Save slots window has the same fault: it starts at the
previous save's hour instead of 10:00.

Checks (all read from scripts/main.gd):
  1. _switch_slot loads the saved clock hour into the world after the save's progress is loaded, for both the
     fresh and the played path (it sets world.day_hour = Progress.clock_hour after the if/else).
  2. The write-back in world.gd _update_sky is unchanged (Progress.clock_hour = day_hour), so the fix is in
     the switch and not in the clock.

Source-level only: Godot is not installed in the QA environment, so the in-game behaviour still needs a
browser check on a re-exported build (test: play Save 3, leave it at a known hour, play Save 2, read the
clock; it must show Save 2's saved hour, not Save 3's).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAIN = open(os.path.join(ROOT, "scripts", "main.gd"), encoding="utf-8").read()
WORLD = open(os.path.join(ROOT, "scripts", "world", "world.gd"), encoding="utf-8").read()
FAILS, COUNT = [], [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
    print("%s  %s%s" % ("ok  " if ok else "FAIL", name, ("  (" + detail + ")") if detail and not ok else ""))


def func_body(src, name):
    m = re.search(r"^func %s\(.*?\n(?=^func |\Z)" % re.escape(name), src, re.M | re.S)
    return m.group(0) if m else ""


body = func_body(MAIN, "_switch_slot")
check("main.gd has _switch_slot", bool(body))

# 1. the saved hour is loaded into the world after Progress.load_state() and after the fresh reset.
lines = [l.split("#")[0].strip() for l in body.split("\n")]  # a trailing comment does not change the statement
set_idx = [i for i, l in enumerate(lines) if l == "world.day_hour = Progress.clock_hour"]
branch_end = [i for i, l in enumerate(lines) if l == "Clock.load_state()"]
check("_switch_slot sets world.day_hour = Progress.clock_hour", len(set_idx) == 1,
      "found %d such lines" % len(set_idx))
if set_idx and branch_end:
    check("the world hour is set after Clock.load_state() (after both branches)",
          set_idx[0] > branch_end[0], "set at line %d, Clock.load_state at %d" % (set_idx[0], branch_end[0]))
else:
    check("the world hour is set after Clock.load_state() (after both branches)", False, "line not found")

# the save slot must still be written before the switch (no change to the save order).
check("_switch_slot still saves the current save before switching", body.find("_save_all()") < body.find("Storage.switch_to"))

# 2. the write-back in the world clock is unchanged.
check("world.gd _update_sky still writes Progress.clock_hour = day_hour",
      "Progress.clock_hour = day_hour" in WORLD)

print("")
print("Checks: %d, failed: %d" % (COUNT[0], len(FAILS)))
if FAILS:
    print("FAILED: " + ", ".join(FAILS))
sys.exit(1 if FAILS else 0)
