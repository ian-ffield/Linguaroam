#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the fishing rules (scripts/core/fishing.gd) without Godot.

Usage:  python3 tools/test_fishing.py

Checks: casts per day and the reset on a new day, that the species and bite times are fixed for a given cast,
the bite range, that every species can come up, the press windows, the kronor and XP for a catch, the first-catch
bonus, the count and the species found, the fishing spot lying on the harbour quay, and that fishing.gd stays in
the plain subset.

Exit code 0 = all good, 1 = a check failed.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rules_loader as rl

failures = []
checked = 0


def check(ok: bool, what: str) -> None:
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL  " + what)


F = rl.load("fishing.gd")
ROOT = rl.ROOT

# 1. The species table: five species, each with a Swedish and English name and positive kronor and XP.
sp = F["SPECIES"]
check(len(sp) == 5, "five species in the table")
check(all(s["sv"] != "" and s["en"] != "" and s["kr"] > 0 and s["xp"] > 0 for s in sp),
      "every species has names, kronor and XP")
check(len(set(s["id"] for s in sp)) == 5, "species ids are unique")

# 2. A new state is empty, and a cast uses up one of the day's casts.
st = F["new_state"]()
check(st == {"day": -1, "casts": 0, "caught": {}, "kr": 0}, "new_state starts empty")
r = F["cast"](st, 0)
check(r["ok"] is True and r["cast_no"] == 1 and st["casts"] == 1, "the first cast of a day is cast 1")
check(3.0 <= r["bite"] <= 6.9 + 1e-9, "the bite comes 3.0 to 6.9 seconds after the cast (got %r)" % r["bite"])
check(0 <= r["species"] < 5, "the species is one of the five")

# 3. Twelve casts per day, then no more. A new day gives twelve again.
st = F["new_state"]()
oks = [F["cast"](st, 4)["ok"] for _ in range(F["MAX_CASTS"])]
check(all(oks) and len(oks) == 12, "twelve casts are allowed in one day")
check(F["cast"](st, 4)["ok"] is False, "the thirteenth cast of the day is refused")
check(F["cast"](st, 5)["ok"] is True, "a new day allows casts again")
check(st["casts"] == 1 and st["day"] == 5, "a new day resets the cast count")

# 4. A cast is deterministic: the same day and cast number always give the same bite and species.
same = all(F["bite_after"](d, c) == F["bite_after"](d, c) and F["species_of"](d, c) == F["species_of"](d, c)
           for d in range(0, 60) for c in range(1, 13))
check(same, "bite and species are the same for the same day and cast")

# 5. Over many days, every bite is in range, and every species comes up.
bites_ok = True
seen = set()
for d in range(0, 400):
    for c in range(1, 13):
        b = F["bite_after"](d, c)
        if not (3.0 - 1e-9 <= b <= 6.9 + 1e-9):
            bites_ok = False
        seen.add(F["species_of"](d, c))
check(bites_ok, "every bite over 400 days lies in 3.0 to 6.9 seconds")
check(seen == {0, 1, 2, 3, 4}, "every species comes up over 400 days of casts (seen %s)" % sorted(seen))

# 6. Press windows: early before the bite, hooked in the window, late after it, none without a press.
check(F["judge"](-1.0, 5.0) == "none", "no press gives none")
check(F["judge"](4.9, 5.0) == "early", "a press just before the bite is early")
check(F["judge"](5.0, 5.0) == "hooked", "a press exactly at the bite is hooked")
check(F["judge"](5.4, 5.0) == "hooked", "a press inside the window is hooked")
check(F["judge"](5.8, 5.0) == "hooked", "a press at the window's end is hooked")
check(F["judge"](5.81, 5.0) == "late", "a press just after the window is late")
check(F["WINDOW"] == 0.8, "the window is 0.8 seconds")

# 7. Catches: kronor are fixed per species, the XP is the species' own XP the first time and 2 after.
st = F["new_state"]()
first = F["record_catch"](st, 2)
check(first["kr"] == sp[2]["kr"] and first["xp"] == sp[2]["xp"] and first["first"] is True,
      "the first catch of a species pays its kronor and its XP")
again = F["record_catch"](st, 2)
check(again["kr"] == sp[2]["kr"] and again["xp"] == 2 and again["first"] is False,
      "a repeat catch pays the kronor and 2 XP")
check(F["count_of"](st, 2) == 2, "count_of counts the catches of one species")
check(st["kr"] == 2 * sp[2]["kr"], "the state's kronor total adds up")
check(F["species_found"](st) == 1, "one species found after one species caught")
for i in range(5):
    F["record_catch"](st, i)
check(F["species_found"](st) == 5, "all five species found after catching each")
check(st["kr"] == 2 * sp[2]["kr"] + sum(s["kr"] for s in sp),
      "the kronor total is two of species 2 plus one of each species")

# 8. The quay spot lies on the harbour quay, clear of its edges (world.gd builds the quay).
world_src = open(os.path.join(ROOT, "scripts", "world", "world.gd"), encoding="utf-8").read()
# The quay is two 7 m pieces centred at x = -11.5 and 11.5 (z -55, 3 m deep), with the bridge gap between them.
quay_pieces = re.findall(r"_box\(Vector3\(\s*(-?[\d.]+)\s*,\s*0\.3\s*,\s*-55\s*\)\s*,\s*Vector3\(\s*7\s*,\s*0\.6\s*,\s*3\s*\)", world_src)
check(len(quay_pieces) == 2, "world.gd builds the two harbour quay pieces at z -55, 7 by 3 metres (found %d)" % len(quay_pieces))
if len(quay_pieces) == 2:
    qz0, qz1 = -55.0 - 1.5, -55.0 + 1.5
    margin = 0.5
    on_piece = False
    for c in map(float, quay_pieces):
        on_piece = on_piece or (c - 3.5 + margin <= F["SPOT_X"] <= c + 3.5 - margin)
    check(on_piece and qz0 + margin <= F["SPOT_Z"] <= qz1 - margin,
          "the fishing spot stands at least half a metre inside a quay piece (%.1f, %.1f)" % (F["SPOT_X"], F["SPOT_Z"]))

# 9. fishing.gd stays in the plain subset.
found = rl.check_plain_subset("fishing.gd")
check(not found, "fishing.gd uses only the plain subset (%s)" % (found[:3],))

print()
print("%d checks, %d failed" % (checked, len(failures)))
sys.exit(1 if failures else 0)
