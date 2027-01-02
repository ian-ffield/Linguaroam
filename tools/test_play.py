# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Plays the whole game without a screen and looks for script errors: the first start, every menu command and button, a talk
with each person in town, and every kind of building with the things in it.

Usage:  GODOT=/path/to/godot python3 tools/test_play.py

Runs the three parts of tests/play_test.gd at the same time, each headless with a home folder of its own, so no real save
is read or written. Exit code 0 = all good, 1 = a check failed or a script error was seen.
"""
import sys
from concurrent.futures import ThreadPoolExecutor

from test_save_file import run

PARTS = ("windows", "people", "buildings")

if __name__ == "__main__":
    with ThreadPoolExecutor(len(PARTS)) as pool:
        results = list(pool.map(lambda part: run("play_test.gd", ["--part=" + part], False, "UTC", 400), PARTS))
    for part, (ok, lines) in zip(PARTS, results):
        print("\n".join(["%s: %s" % (part, "OK" if ok else "FAILED")] + ["  " + l for l in lines]))
    good = all(ok for ok, _ in results)
    print("play: %s" % ("OK" if good else "FAILED"))
    sys.exit(0 if good else 1)
