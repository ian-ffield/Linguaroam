#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""A street sign's post must end under its board (play-test: the post ran through the middle of the
"Torget" and "Cykelbana" boards and hid their letters).

Usage:  python3 tools/test_street_sign.py

This reads scripts/world/world.gd, finds the post and the board in _street_sign(), and checks that the post starts
on the ground and its top is at the underside of the board (within 1 cm). It is a source check, so it needs no Godot.

Exit code 0 = passed, 1 = failed.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORLD = os.path.join(ROOT, "scripts", "world", "world.gd")
TOL = 0.01


def box_calls(func_body: str):
    # _box_in(root, Vector3(x, y, z), Vector3(w, h, d), ...)
    pat = re.compile(
        r"_box_in\((?:root|arm),\s*Vector3\(([-\d.]+),\s*([-\d.]+),\s*([-\d.]+)\),\s*Vector3\(([\w.]+),\s*([-\d.]+),\s*([-\d.]+)\)"
    )
    return pat.findall(func_body)


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else WORLD    # optional: another world.gd, to check the test fails on the old code
    with open(path, encoding="utf-8") as fh:
        src = fh.read()
    m = re.search(r"^func _street_sign\(.*?(?=^func |\Z)", src, re.S | re.M)
    if not m:
        print("FAIL: no _street_sign() in world.gd")
        return 1
    calls = box_calls(m.group(0))
    post = [c for c in calls if c[3] == "0.08" and c[5] == "0.08"]
    board = [c for c in calls if c[5] == "0.06"]
    # Two boards cross over the post, one per arm, so the name reads from four directions (0.9.93)
    crossed = "[0.0, 90.0]" in m.group(0)
    if len(post) != 1 or len(board) != 1 or not crossed:
        print("FAIL: expected one post and one board box, built twice at 0 and 90 degrees (a cross), in _street_sign(); found %d and %d" % (len(post), len(board)))
        return 1
    px, py, pz, pw, ph, pd = post[0]
    bx, by, bz, bw, bh, bd = board[0]
    post_bottom = float(py) - float(ph) / 2.0
    post_top = float(py) + float(ph) / 2.0
    board_bottom = float(by) - float(bh) / 2.0
    ok = True
    if abs(post_bottom) > TOL:
        print("FAIL: post starts at %.3f m, not on the ground" % post_bottom)
        ok = False
    if abs(post_top - board_bottom) > TOL:
        print("FAIL: post top %.3f m does not meet the board underside %.3f m" % (post_top, board_bottom))
        ok = False
    if ok:
        print("PASS: street sign post runs from 0 to %.3f m, the board underside, so it does not cross the text" % post_top)
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
