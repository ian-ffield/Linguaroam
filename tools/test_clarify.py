#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Regression check for the unclear-reply rule in the talk (QA cycle 6, Maja's loop). No Godot needed.

Usage:  python3 tools/test_clarify.py

After an unclear reply the person in the talk asks again, in character. Before QA cycle 6 the same question came back
word for word on every unclear reply to the same line. Now the first unclear reply gets the question, and a second one
to the same line moves on with a natural transition. Nothing is counted as a miss on either. These checks read the
game source, because the talk panel is GDScript and cannot run here. They are not a live test.

Exit code 0 = all good, 1 = a check failed.
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FAILS = []
COUNT = [0]


def read(*parts: str) -> str:
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as f:
        return f.read()


def check(what: str, ok: bool) -> None:
    COUNT[0] += 1
    if ok:
        print("PASS  " + what)
    else:
        FAILS.append(what)
        print("FAIL  " + what)


def func_body(src: str, name: str) -> str:
    """The text of one GDScript function: from its `func` line to the next top-level `func` or end."""
    start = src.index("\nfunc " + name + "(") + 1
    nxt = src.find("\nfunc ", start + 1)
    return src[start:] if nxt < 0 else src[start:nxt]


ac = read("scripts", "core", "answer_checker.gd")
cp = read("scripts", "ui", "conversation_panel.gd")

check("answer_checker: CLARIFY_SV is still the first clarifying question",
      'const CLARIFY_SV := "Hmm, jag förstår inte riktigt. Kan du säga det igen?"' in ac)
check("answer_checker: MOVE_ON_SV is defined", "const MOVE_ON_SV := " in ac)
move_on_line = [ln for ln in ac.split("\n") if ln.startswith("const MOVE_ON_SV := ")]
move_on_text = move_on_line[0] if move_on_line else ""
check("answer_checker: MOVE_ON_SV is not the question again",
      move_on_text != "" and "Kan du säga det igen" not in move_on_text and "förstår inte" not in move_on_text)

check("panel: the unclear counter is declared", "var _unclear_said := 0" in cp)
check("panel: the counter resets when a new line is presented",
      "_unclear_said = 0" in func_body(cp, "_present"))

turn = func_body(cp, "_lesson_turn")
start = turn.index('if result.verdict == "unclear":')
end = turn.index("if attempts == 0:", start)
block = turn[start:end]
check("panel: unclear replies count up", "_unclear_said += 1" in block)
first = block.find("if _unclear_said == 1:")
move_at = block.find("AnswerChecker.MOVE_ON_SV")
check("panel: the first unclear reply asks CLARIFY_SV",
      first >= 0 and 0 <= block.find("AnswerChecker.CLARIFY_SV") and first < block.find("AnswerChecker.CLARIFY_SV")
      and "return" in block[first:move_at])
after_first = block[block.find("_drop_lesson()"):] if "_drop_lesson()" in block else ""
check("panel: a second unclear reply moves on with MOVE_ON_SV",
      "AnswerChecker.MOVE_ON_SV" in after_first and "_next_exchange()" in after_first)
check("panel: the second unclear reply does not ask CLARIFY_SV again", "AnswerChecker.CLARIFY_SV" not in after_first)
check("panel: an unclear reply is not counted as a miss",
      all(k not in block for k in ("record_reply", "push_result", "add_xp")))
check("panel: the counter is used only in the unclear branch and its reset",
      cp.count("_unclear_said") == 4)

nxt = func_body(cp, "_next_exchange")
check("panel: the line moved past is kept out of the next pick (_visit_used)", "_visit_used.append(" in nxt)

print()
print(f"Checks: {COUNT[0]}, failed: {len(FAILS)}")
if FAILS:
    print("FAILED: " + "; ".join(FAILS))
    sys.exit(1)
sys.exit(0)
