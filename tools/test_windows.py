# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The windows: an answer box takes the next answer after Enter, and the city map knows where you are (scripts/ui/).

Usage:  GODOT=/path/to/godot python3 tools/test_windows.py

Runs tests/window_test.gd headless with a temporary home folder, so no real save is read
or written. Exit code 0 = all good, 1 = a check failed.
"""
import sys

from test_save_file import run

if __name__ == "__main__":
    ok, lines = run("window_test.gd", [], False, "UTC")
    print("\n".join("  " + l for l in lines))
    print("windows: %s" % ("OK" if ok else "FAILED"))
    sys.exit(0 if ok else 1)
