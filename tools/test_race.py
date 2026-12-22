#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the weekly race rules (scripts/core/race.gd) and its route geometry without Godot.

Usage:  python3 tools/test_race.py

The route geometry is worked out from the street constants in scripts/world/city.gd (PITCH, X_SHIFT, Z_SHIFT,
TOWN, RIVER_Z0, RIVER_Z1), which are read from the file, so a change to the city that moves a route breaks this test.

Checks: the run's order (start, checkpoints in order, back to the start), a stop costing nothing, the time text,
the best time and the day's paid finishes, the route lengths, every leg running along a street, every route lying
outside the old town and the river, the race start in world.gd matching the route's first point, and that race.gd
stays in the plain subset.

Exit code 0 = all good, 1 = a check failed.
"""
import math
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


R = rl.load("race.gd")
ROOT = rl.ROOT
city_src = open(os.path.join(ROOT, "scripts", "world", "city.gd"), encoding="utf-8").read()
world_src = open(os.path.join(ROOT, "scripts", "world", "world.gd"), encoding="utf-8").read()


def shift_table(name: str) -> dict:
    m = re.search(r"const %s := \{([^}]*)\}" % name, city_src)
    if not m:
        raise SystemExit("could not read %s from city.gd" % name)
    return {int(k): float(v) for k, v in re.findall(r"(-?\d+):\s*(-?[\d.]+)", m.group(1))}


m_pitch = re.search(r"const PITCH := ([\d.]+)", city_src)
PITCH = float(m_pitch.group(1))
X_SHIFT = shift_table("X_SHIFT")
Z_SHIFT = shift_table("Z_SHIFT")
m_town = re.search(r"const TOWN := Rect2\((-?[\d.]+), (-?[\d.]+), ([\d.]+), ([\d.]+)\)", city_src)
TX0, TZ0 = float(m_town.group(1)), float(m_town.group(2))
TX1, TZ1 = TX0 + float(m_town.group(3)), TZ0 + float(m_town.group(4))
RIVER_Z0 = float(re.search(r"const RIVER_Z0 := (-?[\d.]+)", city_src).group(1))
RIVER_Z1 = float(re.search(r"const RIVER_Z1 := (-?[\d.]+)", city_src).group(1))
LIMIT = int(re.search(r"const LIMIT := (\d+)", city_src).group(1))


def line_x(i: int) -> float:
    return float(i) * PITCH + X_SHIFT.get(i, 0.0)


def line_z(j: int) -> float:
    return float(j) * PITCH + Z_SHIFT.get(j, 0.0)


def world_xz(pt) -> tuple:
    return (line_x(pt[0]), line_z(pt[1]))


# 1. Structure of the routes.
routes = R["ROUTES"]
check(len(routes) == 3, "three race routes")
check(all(len(r["points"]) == 4 for r in routes), "every route has four points: the start and three checkpoints")
check(all(r["points"][0] == [2, 2] for r in routes), "every route starts and finishes at the crossing (2, 2)")
check(len(set(r["id"] for r in routes)) == 3, "route ids are unique")
check(all(r["sv"] != "" and r["en"] != "" for r in routes), "every route has a Swedish and an English name")
check(R["route_name"](0) == "Östra rundan · The east loop", "route_name(0) reads the east loop's bilingual name")

# 2. Every checkpoint is on the grid, and every leg runs along one street.
on_grid = True
legs_on_streets = True
for r in routes:
    pts = r["points"] + [r["points"][0]]
    for p in pts:
        if abs(p[0]) > LIMIT or abs(p[1]) > LIMIT:
            on_grid = False
    for a, b in zip(pts, pts[1:]):
        if not (a[0] == b[0] or a[1] == b[1]) or a == b:
            legs_on_streets = False
check(on_grid, "every point lies on the grid (within %d pitches)" % LIMIT)
check(legs_on_streets, "every leg is a straight run along one street, and no leg is empty")

# 3. Route lengths, in metres, worked out from the city's real street lines.
expected = {"ostra": 502.0, "sodra": 402.0, "vastra": 512.0}
for idx, r in enumerate(routes):
    pts = [world_xz(p) for p in r["points"]] + [world_xz(r["points"][0])]
    length = sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))
    check(350.0 <= length <= 650.0, "route %s is between 350 and 650 m (%.0f m)" % (r["id"], length))
    check(abs(length - expected[r["id"]]) < 1.0, "route %s is %.0f m as worked out by hand (%.1f m)" % (
        r["id"], expected[r["id"]], length))
    legs = [math.dist(a, b) for a, b in zip(pts, pts[1:])]
    check(min(legs) > 2.0 * R["REACH_M"], "route %s has no leg shorter than two checkpoint reaches" % r["id"])

# 4. Every route lies outside the old town and the river band, sampled along each leg every metre.
clear_of_town_and_river = True
for r in routes:
    pts = [world_xz(p) for p in r["points"]] + [world_xz(r["points"][0])]
    for a, b in zip(pts, pts[1:]):
        steps = int(math.dist(a, b))
        for s in range(steps + 1):
            t = s / max(steps, 1)
            x = a[0] + (b[0] - a[0]) * t
            z = a[1] + (b[1] - a[1]) * t
            in_town = TX0 <= x <= TX1 and TZ0 <= z <= TZ1
            in_river = RIVER_Z0 <= z <= RIVER_Z1
            if in_town or in_river:
                clear_of_town_and_river = False
check(clear_of_town_and_river, "every route stays outside the old town and the river")

# 5. The race start in world.gd is the route's first point. Built by world.gd from the same constants.
m_start = re.search(r"const RACE_START := Vector2i\((-?\d+), (-?\d+)\)", world_src)
check(m_start is not None, "world.gd declares RACE_START := Vector2i(i, j) for the race start")
if m_start is not None:
    start_ij = [int(m_start.group(1)), int(m_start.group(2))]
    check(all(r["points"][0] == start_ij for r in routes),
          "RACE_START in world.gd matches the first point of every route (%s)" % (start_ij,))
check("CityScript.line_x(RACE_START.x)" in world_src and "CityScript.line_z(RACE_START.y)" in world_src,
      "world.gd places the race start with CityScript.line_x and line_z, so it follows the city grid")

# 6. A new run is ready; it starts once, counts time, and walks the checkpoints in order.
run = R["new_run"](0)
check(run["state"] == "ready" and R["next_point"](run) == -1, "a new run is ready and has no next point")
check(R["reach"](run, 1) == "ignored", "reaching a point before the run starts is ignored")
check(R["start"](run) is True and run["state"] == "running", "start begins the run")
check(R["start"](run) is False, "a run already going cannot be started again")
check(R["next_point"](run) == 1, "after the start, the first checkpoint is next")
R["tick"](run, 1.5)
R["tick"](run, 0.25)
check(abs(run["elapsed"] - 1.75) < 1e-9, "the time counts while the run goes")
check(R["reach"](run, 0) == "ignored", "the start does not finish the run before the checkpoints")
check(R["reach"](run, 2) == "ignored", "a checkpoint out of order is ignored")
check(R["reach"](run, 1) == "split", "the first checkpoint is a split")
R["tick"](run, 2.0)
check(R["reach"](run, 1) == "ignored", "the same checkpoint again is ignored")
check(R["reach"](run, 2) == "split" and R["reach"](run, 3) == "split", "the next two checkpoints are splits")
check(run["splits"] == [1.75, 3.75, 3.75], "the splits record the time at each checkpoint (got %r)" % (run["splits"],))
check(R["next_point"](run) == 0, "after the last checkpoint, the start is next")
check(R["reach"](run, 0) == "finish" and run["state"] == "done", "back at the start finishes the run")
check(R["reach"](run, 0) == "ignored", "a finished run ignores further points")
check(R["start"](run) is True and run["state"] == "running" and run["elapsed"] == 0.0,
      "a finished run can be started again at once, from zero")

# 7. Stopping costs nothing: the time is lost and the run is ready again.
R["tick"](run, 5.0)
R["reach"](run, 1)
R["stop"](run)
check(run["state"] == "ready" and run["elapsed"] == 0.0 and run["splits"] == [] and run["next"] == 1,
      "stop resets the run to ready with no time kept")
check(R["start"](run) is True, "a stopped run starts again")

# 8. time_text: tenths, minutes, and the rounding.
check(R["time_text"](83.4) == "1:23.4", "time_text(83.4) is 1:23.4 (got %r)" % R["time_text"](83.4))
check(R["time_text"](2.7) == "0:02.7", "time_text(2.7) is 0:02.7 (got %r)" % R["time_text"](2.7))
check(R["time_text"](0.0) == "0:00.0", "time_text(0) is 0:00.0")
check(R["time_text"](59.96) == "1:00.0", "time_text rounds 59.96 up to 1:00.0 (got %r)" % R["time_text"](59.96))
check(R["time_text"](600.0) == "10:00.0", "time_text(600) is 10:00.0")

# 9. The race record: a best time per route, and XP for at most REWARD_LIMIT finishes a game day.
rec = R["new_record"]()
f1 = R["finish"](rec, 0, 10, 80.0)
check(f1["best"] is True and f1["xp"] == R["XP_FINISH"] + R["XP_BEST"] and f1["paid"] is True,
      "a first finish pays finish and best XP")
f2 = R["finish"](rec, 0, 10, 90.0)
check(f2["best"] is False and f2["xp"] == R["XP_FINISH"], "a slower finish pays only the finish XP")
check(f2["previous"] == 80.0, "a finish reports the previous best time")
f3 = R["finish"](rec, 0, 10, 75.0)
check(f3["best"] is True and rec["best"]["ostra"] == 75.0, "a faster finish takes the best time")
R["finish"](rec, 0, 10, 76.0)
f5 = R["finish"](rec, 1, 10, 70.0)
check(f5["paid"] is False and f5["xp"] == 0, "a finish after the day's third paid one is not paid")
check(f5["best"] is True and rec["best"]["sodra"] == 70.0, "a fourth finish still keeps its best time")
check(R["REWARD_LIMIT"] == 3, "three paid finishes a day")
f6 = R["finish"](rec, 2, 11, 99.0)
check(f6["paid"] is True and f6["xp"] == R["XP_FINISH"] + R["XP_BEST"],
      "the next game day pays again (and the first time on the west loop is a best)")
check(rec["day"] == 11 and rec["paid"] == 1, "the next day's paid count starts at one")

# 10. race.gd stays in the plain subset.
found = rl.check_plain_subset("race.gd")
check(not found, "race.gd uses only the plain subset (%s)" % (found[:3],))

print()
print("%d checks, %d failed" % (checked, len(failures)))
sys.exit(1 if failures else 0)
