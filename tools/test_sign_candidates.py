#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the text-sign candidates of check_props.py on a small made-up report (no Godot needed).

A sign line is "prop | label | text | x | y | z | solid | bottom" (playtest {"signs": 1}). A sign is a candidate when
nothing solid is in reach, and it stands above the ground. Run from the repository root:  python3 tools/test_sign_candidates.py
Exit code 1 on any failure.
"""
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import check_props as cp  # noqa: E402

REPORT = """\
prop | label | Held on a wall | 10.000 | 2.500 | 4.000 | 2 | 2.400
prop | label | Floating sign | 20.000 | 2.500 | 4.000 | 0 | 2.400
prop | label | On the ground | 30.000 | 0.100 | 4.000 | 0 | 0.000
prop | label | Text with a slash a/b | 12.000 | 2.200 | 4.000 | 0 | 2.100
"""


def main():
    failures = []
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "report.txt")
        with open(path, "w", encoding="utf-8") as f:
            f.write(REPORT)
        props, _solids = cp.read_props(path)
    labels = {p["owner"]: p for p in props if p["prop"] == "label"}
    cands = {p["owner"] for p in cp.sign_candidates(props)}
    if cands != {"Floating sign", "Text with a slash a/b"}:
        failures.append("candidates are %r, expected the floating sign and the one with a slash in its text" % sorted(cands))
    if "Held on a wall" in labels and "Held on a wall" in cands:
        failures.append("a sign with a solid in reach was listed as a candidate")
    if "On the ground" in cands:
        failures.append("a sign on the ground was listed as a candidate")
    problems = cp.check(props, [], 20.0, {}, {})
    if any(p["prop"] == "label" for p, _ in problems):
        failures.append("text signs were counted as problems")
    for msg in failures:
        print("FAIL", msg)
    if not failures:
        print("sign candidates: OK")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
