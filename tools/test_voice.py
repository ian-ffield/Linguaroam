# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Speaking and listening (scripts/autoload/voice.gd), with two small shell scripts in place of Piper and whisper.cpp.

Usage:  GODOT=/path/to/godot python3 tools/test_voice.py

Runs tests/voice_test.gd headless with a temporary folder for the stand-ins and for the home folder. Windows has
no shell for them, so the check is left out there. Exit code 0 = all good, 1 = a check failed.
"""
import os
import sys

from test_save_file import run

if __name__ == "__main__":
    if os.name == "nt":
        print("voice: skipped (the stand-ins are shell scripts)")
        sys.exit(0)
    ok, lines = run("voice_test.gd", [], False, "UTC")
    print("\n".join("  " + l for l in lines))
    print("voice: %s" % ("OK" if ok else "FAILED"))
    sys.exit(0 if ok else 1)
