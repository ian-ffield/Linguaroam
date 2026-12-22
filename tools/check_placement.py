#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks where the old town's buildings and community garden plots stand (0.9.59).

Usage:  python3 tools/check_placement.py             (check; exit 1 when something stands on a walkway)
        python3 tools/check_placement.py --propose   (also print the nearest clear spot for each one)

Nothing stands in the middle of a road, pavement, footpath, car park, the square, the forecourt or the
platform. Each building's door opens onto a road or the square, and on a road it faces across the road,
not along it. The walkways are copied from scripts/world/world.gd (_build_streets, _build_dead_end_lot,
_build_square, _build_station, the harbour pier) and the buildings and plots come from data/sv/world.json.
A building's footprint follows its rot: a quarter turn swaps its width and depth, and its door is on its
local +z side (world.gd _make_town_doors).
"""
import json, math, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORLD = os.path.join(ROOT, "data", "sv", "world.json")

TOWN = (-72.0, 72.0, -78.0, 54.0)          # the old town (city.gd TOWN)
GARDEN_HALF = (3.5, 3.2)                   # a garden plot's bed and fence, from its centre (world.gd _build_gardens)
DOOR_MARGIN = 0.7                          # the doorstep is this far out from the wall (world.gd _make_town_doors)
OVERLAP = 0.0                              # a footprint that only touches a walkway is not on it
KEEP_OFF = 0.5                             # the solver keeps a building this far from any walkway
KEEP_OFF_GARDEN = 0.8                      # and a garden plot this far from one
BUILD_GAP = 1.0                            # and this far from another building
PLOT_GAP = 1.0                             # and from another plot
FACE_REACH = 2.5                           # a door must open onto a road or the square within this far
STEP = 0.5                                 # the solver's grid (metres)
SEARCH = 30.0                              # how far it looks from where the thing stands, on a fine grid
WIDE = 80.0                                # and, when that finds nothing, this far on a 1 m grid
# The station is at the end of the station road, and its door is meant to face up that road.
ENDS_ROAD = ("station",)
RES_CLEAR = 0.2                            # a resident who stands in front of a door keeps this far off a walkway
NOT_TIED = ("shed",)                       # the shed's keeper tends the garden plots, not the shed, so is not tied to its door

# name, x0, x1, z0, z1, kind: "road" (a door must face across it) or "open" (the square and the like)
WALKWAYS = [
    ("west road", -72.0, -13.0, -5.0, 5.0, "road"),
    ("east road", 13.0, 72.0, -5.0, 5.0, "road"),
    ("north road", -3.0, 3.0, -52.0, -17.0, "road"),
    ("west pavement", -77.0, -13.0, 5.0, 8.0, "road"),
    ("west pavement", -77.0, -13.0, -8.0, -5.0, "road"),
    ("east pavement", 13.0, 77.0, 5.0, 8.0, "road"),
    ("east pavement", 13.0, 77.0, -8.0, -5.0, "road"),
    ("west footpath", -57.0, -6.0, -51.5, -48.5, "road"),
    ("east footpath", 6.0, 57.0, -51.5, -48.5, "road"),
    ("west car park", -90.0, -57.0, -57.0, -42.0, "road"),
    ("east car park", 57.0, 90.0, -57.0, -42.0, "road"),
    ("bike lane", -5.6, -3.6, 16.0, 26.0, "road"),
    ("station road", -3.5, 3.5, 16.0, 26.0, "road"),
    ("cobbled street", -3.5, 3.5, 9.0, 19.0, "road"),
    ("the square", -13.0, 13.0, -17.0, 9.0, "open"),
    ("the station forecourt", -30.0, 30.0, 34.0, 38.0, "open"),
    ("the platform", -30.0, 30.0, 38.0, 43.5, "open"),
    ("the harbour pier", -15.0, 15.0, -56.5, -53.5, "open"),
]


def rect_of_building(b, pos=None, rot=None):
    """The footprint (x0, x1, z0, z1) of a building, with a quarter turn swapping width and depth."""
    x, z = pos if pos is not None else b["pos"]
    w, d = b["size"]
    r = int(rot if rot is not None else b.get("rot", 0)) % 180
    hx, hz = (d / 2.0, w / 2.0) if r == 90 else (w / 2.0, d / 2.0)
    return (x - hx, x + hx, z - hz, z + hz)


def door_of(b, pos=None, rot=None):
    """The doorstep (x, z) and the outward direction (dx, dz) of a building's door."""
    x, z = pos if pos is not None else b["pos"]
    rot = rot if rot is not None else b.get("rot", 0)
    reach = float(b["size"][1]) / 2.0 + DOOR_MARGIN
    t = math.radians(float(rot))
    dx, dz = math.sin(t), math.cos(t)
    return (x + dx * reach, z + dz * reach, round(dx), round(dz))


def overlaps(a, b, margin=0.0):
    """True when two rectangles (x0, x1, z0, z1) share area, with b grown by margin."""
    return a[0] < b[1] + margin and b[0] < a[1] + margin and a[2] < b[3] + margin and b[2] < a[3] + margin


def inside(px, pz, r):
    return r[0] <= px <= r[1] and r[2] <= pz <= r[3]


def first_walkway_ahead(fx, fz, dx, dz):
    """Where a door's ray first meets a walkway: (walkway, metres) or (None, None)."""
    d = 0.0
    while d <= FACE_REACH:
        px, pz = fx + dx * d, fz + dz * d
        for w in WALKWAYS:
            if inside(px, pz, w[1:5]):
                return w, d
        d += 0.1
    return None, None


def faces_across(w, dx, dz):
    """True when a road is crossed at a right angle: the door's direction is across the road's long side."""
    if w[5] != "road":
        return True
    wide = (w[2] - w[1]) > (w[4] - w[3])
    return (dz != 0 and wide) or (dx != 0 and not wide)


def building_problems(b, pos, rot, others, plots):
    """Everything wrong with a building at pos and rot, as a list of short reasons (empty when it is fine)."""
    out = []
    foot = rect_of_building(b, pos, rot)
    if foot[0] < TOWN[0] + 1 or foot[1] > TOWN[1] - 1 or foot[2] < TOWN[2] + 1 or foot[3] > TOWN[3] - 1:
        out.append("outside the old town")
    for w in WALKWAYS:
        if overlaps(foot, w[1:5], OVERLAP):
            out.append("on " + w[0])
    for p in plots:
        if overlaps(foot, plot_rect(p["pos"]), 0.0):
            out.append("on the garden at %s" % (p["pos"],))
    for o in others:
        if o is b:
            continue
        if overlaps(foot, rect_of_building(o), BUILD_GAP - 0.5):
            out.append("touches " + o["id"])
    if b.get("door", "") != "" and b["id"] not in ENDS_ROAD:
        fx, fz, dx, dz = door_of(b, pos, rot)
        for w in WALKWAYS:
            if w[5] == "road" and inside(fx, fz, w[1:5]):
                out.append("door is inside " + w[0])
        hit, dist = first_walkway_ahead(fx, fz, dx, dz)
        if hit is None:
            out.append("door faces nothing walkable")
        elif not faces_across(hit, dx, dz):
            out.append("door faces along " + hit[0])
    return out


def plot_rect(pos):
    return (pos[0] - GARDEN_HALF[0], pos[0] + GARDEN_HALF[0], pos[1] - GARDEN_HALF[1], pos[1] + GARDEN_HALF[1])


def plot_problems(pos, buildings, plots, self_index):
    out = []
    r = plot_rect(pos)
    # A plot may stand on the grass beyond the old town's edge (QA V1 moved the east plot there: (70, -14)).
    # It must still clear the walkways, buildings and other plots below.
    for w in WALKWAYS:
        if overlaps(r, w[1:5], OVERLAP):
            out.append("on " + w[0])
    for b in buildings:
        if overlaps(r, rect_of_building(b), PLOT_GAP - 0.5):
            out.append("touches " + b["id"])
    for i, p in enumerate(plots):
        if i != self_index and overlaps(r, plot_rect(p["pos"]), PLOT_GAP - 0.5):
            out.append("touches another garden plot")
    return out


def solve_building(b, buildings, plots, res_off=None):
    """The nearest spot for a building: fewest metres moved, the original turn first. Returns (pos, rot) or None.
    The search looks SEARCH metres out on a fine grid, then up to WIDE metres out on a coarser one."""
    ox, oz = b["pos"]
    orot = int(b.get("rot", 0)) % 360
    for reach, step in ((SEARCH, STEP), (WIDE, 1.0)):
        best = None
        steps = int(reach / step)
        for i in range(-steps, steps + 1):
            for j in range(-steps, steps + 1):
                cand = (ox + i * step, oz + j * step)
                dist = math.hypot(i * step, j * step)
                if best is not None and dist >= best[0]:
                    continue
                for rot in [orot] + [r for r in (0, 90, 180, 270) if r != orot]:
                    score = dist + (0.0 if rot == orot else 1.5)
                    if best is not None and score >= best[0]:
                        continue
                    if clear_spot(b, cand, rot, buildings, plots, res_off):
                        best = (score, cand, rot)
        if best is not None:
            return (best[1], best[2])
    return None


def resident_offsets(data):
    """Where each building's resident stands, in the building's own frame, from its doorstep (world.gd npcs)."""
    npcs = {n["id"]: n for n in data["npcs"]}
    out = {}
    for b in data["buildings"]:
        res = b.get("resident")
        if res in npcs and b["id"] not in NOT_TIED:
            fx, fz, _, _ = door_of(b)
            nx, nz = npcs[res]["pos"]
            out[b["id"]] = to_local(nx - fx, nz - fz, b.get("rot", 0))
    return out


def clear_spot(b, pos, rot, buildings, plots, res_off=None):
    foot = rect_of_building(b, pos, rot)
    if foot[0] < TOWN[0] + 1 or foot[1] > TOWN[1] - 1 or foot[2] < TOWN[2] + 1 or foot[3] > TOWN[3] - 1:
        return False
    for w in WALKWAYS:
        if overlaps(foot, w[1:5], KEEP_OFF):
            return False
    for p in plots:
        if overlaps(foot, plot_rect(p["pos"]), KEEP_OFF_GARDEN):
            return False
    for o in buildings:
        if o is b:
            continue
        if overlaps(foot, rect_of_building(o), BUILD_GAP):
            return False
    fx, fz, dx, dz = door_of(b, pos, rot)
    hit, dist = first_walkway_ahead(fx, fz, dx, dz)
    if hit is None or dist > FACE_REACH or not faces_across(hit, dx, dz):
        return False
    for w in WALKWAYS:
        if w[5] == "road" and inside(fx, fz, w[1:5]):
            return False
    if res_off is not None and b["id"] in res_off:
        lx, lz = res_off[b["id"]]
        wx, wz = to_world(lx, lz, rot)
        px, pz = fx + wx, fz + wz
        for w in WALKWAYS:
            if inside(px, pz, (w[1] - RES_CLEAR, w[2] + RES_CLEAR, w[3] - RES_CLEAR, w[4] + RES_CLEAR)):
                return False
    return True


def solve_plot(i, buildings, plots):
    """The nearest clear spot for a garden plot, or None."""
    ox, oz = plots[i]["pos"]
    for reach, step in ((SEARCH, STEP), (WIDE, 1.0)):
        best = None
        steps = int(reach / step)
        for a in range(-steps, steps + 1):
            for c in range(-steps, steps + 1):
                cand = (ox + a * step, oz + c * step)
                dist = math.hypot(a * step, c * step)
                if best is not None and dist >= best[0]:
                    continue
                r = plot_rect(cand)
                if r[0] < TOWN[0] + 1 or r[1] > TOWN[1] - 1 or r[2] < TOWN[2] + 1 or r[3] > TOWN[3] - 1:
                    continue
                if any(overlaps(r, w[1:5], KEEP_OFF_GARDEN) for w in WALKWAYS):
                    continue
                if any(overlaps(r, rect_of_building(b), KEEP_OFF_GARDEN) for b in buildings):
                    continue
                if any(k != i and overlaps(r, plot_rect(p["pos"]), PLOT_GAP) for k, p in enumerate(plots)):
                    continue
                best = (dist, cand)
        if best is not None:
            return best[1]
    return None


def residents_of(data):
    """Each building's resident, by building id: where they stand in front of the door (world.gd npcs)."""
    npcs = {n["id"]: n for n in data["npcs"]}
    out = {}
    for b in data["buildings"]:
        if b.get("resident") in npcs:
            out[b["id"]] = npcs[b["resident"]]
    return out


def resident_problems(data):
    """Each building's resident stands off the walkways: on grass, not on a pavement, road or the square (0.9.65).
    Returns (building id, resident's name, walkway name) for each one that does not, with RES_CLEAR kept from the edge."""
    out = []
    for bid, npc in residents_of(data).items():
        x, z = float(npc["pos"][0]), float(npc["pos"][1])
        for w in WALKWAYS:
            grown = (w[1] - RES_CLEAR, w[2] + RES_CLEAR, w[3] - RES_CLEAR, w[4] + RES_CLEAR)
            if inside(x, z, grown):
                out.append((bid, npc["name"], w[0]))
                break
    return out


def to_world(lx, lz, rot):
    """Turns a local offset into the world (the same turn Godot's Basis(UP, rot) makes)."""
    t = math.radians(float(rot))
    c, s = math.cos(t), math.sin(t)
    return (lx * c + lz * s, -lx * s + lz * c)


def to_local(wx, wz, rot):
    return to_world(wx, wz, -float(rot))


def problems_of(buildings, plots):
    """Every thing standing on a walkway or facing the wrong way, as (name, reasons, item) with item the building or plot."""
    bad = []
    for b in buildings:
        probs = building_problems(b, tuple(b["pos"]), b.get("rot", 0), buildings, plots)
        if probs:
            bad.append(("building " + b["id"], probs, b))
    for i, p in enumerate(plots):
        probs = plot_problems(p["pos"], buildings, plots, i)
        if probs:
            bad.append(("garden plot %s" % (p["pos"],), probs, i))
    return bad


def settle(buildings, plots, res_off=None, passes=4):
    """Moves each thing that is wrong to its nearest clear spot, one at a time, so each move sees the ones before it.
    Works on copies of the positions; returns the copies."""
    for _ in range(passes):
        bad = problems_of(buildings, plots)
        if not bad:
            break
        # the shed goes first: it has the fewest clear spots near the plots it serves, so the shops must not take them
        bad.sort(key=lambda t: 0 if isinstance(t[2], dict) and t[2]["id"] == "shed" else 1)
        for name, probs, item in bad:
            if isinstance(item, dict):
                spot = solve_building(item, buildings, plots, res_off)
                if spot is not None:
                    item["pos"], item["rot"] = spot
            else:
                spot = solve_plot(item, buildings, plots)
                if spot is not None:
                    plots[item]["pos"] = spot
    return buildings, plots


def main():
    propose = "--propose" in sys.argv
    with open(WORLD, encoding="utf-8") as f:
        data = json.load(f)
    buildings = data["buildings"]
    plots = [{"pos": (float(p[0]), float(p[1]))} for p in data["garden_plots"]]
    bad = problems_of(buildings, plots)
    stood = resident_problems(data)
    if not bad and not stood:
        print("Checked %d buildings and %d garden plots: all clear of the walkways, every door faces across a road. Every resident stands off the walkways." % (len(buildings), len(plots)))
        return 0
    for name, probs, _ in bad:
        print("%s: %s" % (name, "; ".join(probs)))
    for bid, who, walk in stood:
        print("resident %s of %s stands on the %s" % (who, bid, walk))
    print("%d things stand on a walkway or face the wrong way, and %d residents stand on one." % (len(bad), len(stood)))
    if propose:
        work_b = [dict(b, pos=tuple(b["pos"]), rot=b.get("rot", 0)) for b in buildings]
        work_p = [dict(p) for p in plots]
        settle(work_b, work_p, resident_offsets(data))
        left = problems_of(work_b, work_p)
        print("")
        print("Proposed positions, solved one at a time (fewest metres moved, the same turn where it can be):")
        for b, w in zip(buildings, work_b):
            if tuple(b["pos"]) != tuple(w["pos"]) or b.get("rot", 0) != w["rot"]:
                print("  %s: pos %s rot %s  (was %s rot %s)" % (b["id"], list(w["pos"]), w["rot"], b["pos"], b.get("rot", 0)))
        for p, w in zip(plots, work_p):
            if tuple(p["pos"]) != tuple(w["pos"]):
                print("  garden %s -> %s" % (p["pos"], list(w["pos"])))
        print("Still wrong after solving: %d" % len(left))
    return 1


if __name__ == "__main__":
    sys.exit(main())
