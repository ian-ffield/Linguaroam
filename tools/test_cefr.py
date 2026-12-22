#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the CEFR ladder (scripts/core/cefr.gd): the 126 steps A1.0 to C2.20, the old placement labels, the Tutor level,
the weekly test's timing, and how a weekly result moves the learner. Exit 0 = all checks pass."""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td

C = td.load_module("cefr.gd")
FAILS: list = []
CHECKS = [0]


def check(ok: bool, what: str) -> None:
    CHECKS[0] += 1
    if not ok:
        FAILS.append(what)


def main() -> int:
    # The ladder has 126 steps, from A1.0 to C2.20, and every label reads back to its index
    check(C.TOP == 125 and C.STEPS == 21, "ladder size")
    labels = [C.label_of(i) for i in range(C.TOP + 1)]
    check(labels[0] == "A1.0" and labels[20] == "A1.20" and labels[21] == "A2.0" and labels[125] == "C2.20", "ends of the ladder")
    check(len(set(labels)) == 126, "every step has its own label")
    for i in range(C.TOP + 1):
        if C.index_of(labels[i]) != i:
            FAILS.append("round trip fails at %s" % labels[i])
            break
    CHECKS[0] += 1
    check(C.index_of("a2.7") == 28 and C.index_of(" B1.20 ") == 62, "labels in any case and with spaces")
    check(C.index_of("A1.21") == -1 and C.index_of("A1.-1") == -1 and C.index_of("D1.2") == -1 and C.index_of("A1.x") == -1, "bad labels are -1")
    check(C.index_of("A2") == C.index_of("A2.10") == 31, "a band alone means its middle step")
    check(C.label_of(-5) == "A1.0" and C.label_of(999) == "C2.20", "out-of-range indexes are moved to the nearest end")
    check(C.band_of(0) == "A1" and C.band_of(125) == "C2" and C.band_of(50) == "B1", "band names")

    # Old placement labels map onto the ladder
    check(C.index_of("Pre-A1 (beginner)") == 0 and C.index_of("A1 (starting)") == 3, "old beginner labels")
    check(C.index_of("A1") == 8 and C.index_of("A2") == 31 and C.index_of("B1") == 52 and C.index_of("B2") == 73, "old band labels")

    # The Tutor level (the talk's word limit) follows the ladder: A1.0-A1.5 level 1, A1.6-A1.20 level 2, A2 level 3, B1 and up 4
    check(C.tutor_level(0) == 1 and C.tutor_level(5) == 1 and C.tutor_level(6) == 2 and C.tutor_level(20) == 2, "tutor level in A1")
    check(C.tutor_level(21) == 3 and C.tutor_level(41) == 3 and C.tutor_level(42) == 4 and C.tutor_level(125) == 4, "tutor level from A2")
    # The same as the old labels, through the Tutor (tutor.gd)
    tutor = td.load_module("tutor.gd")
    check(tutor.level_of("A1 (starting)") == 1 and tutor.level_of("A1") == 2 and tutor.level_of("A2") == 3, "old tutor levels unchanged")
    check(tutor.level_of("B1") == 4 and tutor.level_of("Pre-A1 (beginner)") == 1, "old tutor levels unchanged, beginner and B1")

    # The Tutor reads a step label the same way as the ladder does, for every step
    bad = [labels[i] for i in range(C.TOP + 1) if tutor.level_of(labels[i]) != C.tutor_level(i)]
    check(len(bad) == 0, "tutor level from a step label differs from the ladder at %s" % (bad[:3],))

    # Conversation lines have a step: their own level, or one from the difficulty
    check(C.exchange_index({"level": "A1.9"}) == 9, "a line's own level")
    check(C.exchange_index({"difficulty": 1}) == 2 and C.exchange_index({"difficulty": 2}) == 12, "difficulty to step")
    check(C.exchange_index({"level": "bogus", "difficulty": 2}) == 12, "a bad level falls back to difficulty")

    # The weekly test is due a week after the last one; days left and weeks overdue
    check(not C.test_due(10, 4) and C.test_due(11, 4) and C.test_due(20, 4), "due after seven days")
    check(C.days_until_due(6, 4) == 5 and C.days_until_due(11, 4) == 0 and C.days_until_due(30, 4) == 0, "days until due")
    check(C.weeks_overdue(10, 4) == 0 and C.weeks_overdue(11, 4) == 1 and C.weeks_overdue(17, 4) == 1, "overdue weeks, first week")
    check(C.weeks_overdue(18, 4) == 2 and C.weeks_overdue(25, 4) == 3, "overdue weeks, later")

    # A weekly result moves the learner towards its band, by at most three up and two down
    check(C.after_test(0, "A1") == 3, "A1.0 towards A1 (its middle step, 8) is three steps up, to A1.3")
    check(C.after_test(8, "A1") == 8, "already at the result: no move")
    check(C.after_test(9, "A1") == 8, "above the result by one: one step down")
    check(C.after_test(10, "A1") == 8 and C.after_test(40, "A1") == 38, "a fall is at most two steps")
    check(C.after_test(20, "A2") == 23 and C.after_test(21, "A2") == 24, "rise caps")
    check(C.after_test(30, "A2") == 31 and C.after_test(5, "bogus") == 5, "unknown results leave the level alone")
    check(C.after_test(120, "B2") == 118, "a fall from C1.20 to B2 is two steps, to C1.18")

    # A learner who starts from placement "A1 (starting)" is at A1.3 and a result of A1 gives A1.6, three steps up
    check(C.after_test(3, "A1") == 6, "placement start moves on")
    check(C.after_test(6, "A1") == 8, "the last step to the middle of the band is reached")

    if FAILS:
        for f in FAILS:
            print("FAIL: " + f)
        print("CEFR checks: %d failed of %d" % (len(FAILS), CHECKS[0]))
        return 1
    print("CEFR checks: %d, failed: 0" % CHECKS[0])
    return 0


if __name__ == "__main__":
    sys.exit(main())
