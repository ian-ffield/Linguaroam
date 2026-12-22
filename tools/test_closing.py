#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""An NPC's goodbye ends the talk (QA cycle 5).

Usage:  python3 -I tools/test_closing.py     (exit 0 = all good, 1 = a check failed)

Defect seen live (served qa5 build, Ingrid): "Hej då! Ha en bra dag!" (greet_bye) was followed by
"Läget?" in the same talk. greet_bye now has "closing": true. A closing line ends the talk once it has
been answered, in the game (conversation_panel.gd: _present, _next_exchange, _respond) and in the
Python mirrors (tools/learner_port.py talk, tools/lesson_picker_port.py talk_turns).

Checks
  1. Data: greet_bye is closing; no opener is closing.
  2. Mirror, synthetic: a talk where the farewell and a further line are both eligible ends after the farewell.
     With the flag removed this check fails (see the mutation run in the notes).
  3. GDScript text: the flag is set on present, guards the next line, and closes after the reply.
     Text checks only: Godot is not run here.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import lesson_picker_port as lp  # noqa: E402

FAILS = []
COUNT = [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
    print(("PASS " if ok else "FAIL ") + name + ("" if ok or not detail else "  -- " + detail))


D = lp.Data()
BY_ID = {e["id"]: e for e in D.exchanges}

# 1. Data -----------------------------------------------------------------------------------------------
check("greet_bye is marked closing", BY_ID["greet_bye"].get("closing") is True)
check("no opener is marked closing",
      not any(e.get("closing") for e in D.exchanges if e.get("opener")))

# 2. Mirror: a farewell followed by a line that would otherwise be asked ----------------------------------
class WithNpcLines:
    """Delegates to the real Data, but the talk's candidates are only the two lines under test."""
    def __init__(self, base, lines):
        self._base = base
        self._lines = lines

    def __getattr__(self, name):
        return getattr(self._base, name)

    def exchanges_for(self, npc_id):
        return list(self._lines)


bye = BY_ID["greet_bye"]
after = BY_ID["open_laget"]  # shares no words with the farewell, so only the closing flag can stop it
# Known words cover both lines so both are within budget; the farewell is offered first by score.
known = set()
for e in (bye, after):
    for text in (e["npc_line"], e.get("model_reply", "")):
        known |= {c[0] for c in lp.analyze(D, text)["lemmas"]}
proxy = WithNpcLines(D, [bye, after])
lines, reason = lp.talk_turns(proxy, "ingrid", start_known=sorted(known), learner_max_new=2)
ids = [l[0] for l in lines]
check("talk with a farewell stops after it (no line after the goodbye)", ids[-1:] == ["greet_bye"] and "open_laget" not in ids,
      str(ids) + " / " + reason)
check("the talk reports that it ended with a goodbye", reason == "goodbye", reason)

# 3. GDScript text -----------------------------------------------------------------------------------------
panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
check("GDScript: goodbye flag declared", "var _goodbye_said := false" in panel)
check("GDScript: flag set from the exchange when it is presented",
      '_goodbye_said = bool(exchange.get("closing", false))' in panel)
check("GDScript: flag reset when a talk opens", "_goodbye_said = false\n\t_in_chat = false" in panel)
check("GDScript: the next line is not asked after a goodbye",
      "if _goodbye_said:\n\t\t_close_soon()\n\t\treturn" in panel)
check("GDScript: the talk closes once the goodbye is answered",
      'if bool(ex.get("closing", false)):\n\t\t_close_soon()' in panel)

print()
print(f"Checks: {COUNT[0]}, failed: {len(FAILS)}")
if FAILS:
    print("FAILED: " + "; ".join(FAILS))
sys.exit(1 if FAILS else 0)
