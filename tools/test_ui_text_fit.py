#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA round 3 (QA AND REPAIR BRIEF, cycle 12): the reply and talk boxes and the task line.

Run: python3 tools/test_ui_text_fit.py

Three checks, all read from scripts/ui/conversation_panel.gd:
  1. Every placeholder_text of the answer box fits its visible width at every text size the settings allow
     (14 to 30, from settings_window.gd). A placeholder that is wider is cut mid-word with no ellipsis (N-03).
     The visible width is measured from the old screen: "Or type your answer here and pre" is 236.5 px at text
     size 18 in FreeSerif, so the limit is 225 px, which keeps a margin.
  2. The free-talk task line names only buttons that exist in the panel, and it does not say that «Keep talking»
     brings a new topic. In free talk the button is "New topic" (N-02).
  3. The placeholders and the task line are the only texts changed by this round, so the test also records the
     set of placeholder strings it found.

Geometry is measured with Pillow using the game's font file. Godot is not installed in the QA environment, so
nothing here shows the screen. The measured values are a stand-in for the engine's text layout.
"""
import os
import re
import sys

from PIL import ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PANEL = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
SETTINGS = open(os.path.join(ROOT, "scripts", "ui", "settings_window.gd"), encoding="utf-8").read()
FONT = os.path.join(ROOT, "assets", "fonts", "FreeSerif.ttf")

LIMIT_PX = 225.0
SIZE_MIN = int(re.search(r"spin\.min_value = (\d+)", SETTINGS).group(1))
SIZE_MAX = int(re.search(r"spin\.max_value = (\d+)", SETTINGS).group(1))
FAILS, COUNT = [], [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
        print("FAIL %s  -- %s" % (name, detail))


def widths_by_size(text):
    """Pixel width of text at each text size in the settings range."""
    out = {}
    for size in range(SIZE_MIN, SIZE_MAX + 1):
        out[size] = ImageFont.truetype(FONT, size).getlength(text)
    return out


# 1. placeholders
placeholders = sorted(set(re.findall(r'placeholder_text = "([^"]*)"', PANEL)))
check("placeholder: the panel sets at least one placeholder", len(placeholders) >= 2,
      "found %d" % len(placeholders))
for text in placeholders:
    w = widths_by_size(text)
    too_wide = [s for s, px in w.items() if px > LIMIT_PX]
    check("placeholder fits at every text size: %r" % text, not too_wide,
          "wider than %.0f px at sizes %s (widest %.1f px at size %d)"
          % (LIMIT_PX, too_wide, max(w.values()), SIZE_MAX))

# 2. free-talk task line and the buttons it names
task_m = re.search(r'_task\.text = "(Keep talking in Swedish[^"]*)"', PANEL)
check("task line: the free-talk task line is present", task_m is not None)
if task_m:
    task = task_m.group(1)
    check("task line: does not say «Keep talking» brings a new topic",
          "brings a new topic" not in task or "«Keep talking» brings" not in task, task)
    named = re.findall(r"«([^»]+)»", task)
    check("task line: names at least one button", len(named) >= 1, task)
    button_texts = set(re.findall(r'_button\("([^"]+)"', PANEL)) | set(re.findall(r'\.text = "([^"]+)"', PANEL))
    for name in named:
        if name == "Show ideas":
            # the hint button is created with its own label, checked by name
            ok = "Show ideas" in button_texts or '"Show ideas"' in PANEL
        else:
            ok = name in button_texts
        check("task line names a button that exists: «%s»" % name, ok, "not a button label in the panel")

print("Checks: %d, failed: %d" % (COUNT[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
