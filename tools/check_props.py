#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks where the town's props stand: trees, bushes, lamp posts, street signs and the solid things near them.

The props come from a playtest run that writes them to its report (tools/playtest.gd, the {"props": 1} step):

    python3 tools/check_props.py <report.txt> [plan.png]

Rules (a prop is a problem when its place falls in one of these):
  * a building: inside a solid building box;
  * a walkway or road: inside one of check_placement.py's WALKWAYS (the old town's roads, pavements, square,
    station and harbour pier), or, outside the old town, inside a city street's road or pavement band;
  * a walking lane: a bush or tree on the lane people walk on (5.6 to 7.4 m from a city street's centre). Lamp
    posts and signs may stand off the road, on the pavement.
  * sign candidates for review (not counted as problems): a text sign (a Label3D, written by the {"signs": 1} step)
    that touches no solid collider within 0.35 m and stands above the ground (its lowest point above FLOAT_LOW). The test
    sees colliders only, so a sign held by a visual arm, canopy or fascia with no collider is listed too: a person checks
    the list, and the list is written next to the report.
The city's street lines come from scripts/world/city.gd (PITCH, ROAD, X_SHIFT, Z_SHIFT), read here so they stay
in step with the game. Exit code 0 = no problem, 1 = problems (listed, and marked red on the plan image).
"""
import math
import os
import re
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import check_placement as cp  # WALKWAYS and the old town rectangle

CITY_GD = os.path.join(ROOT, "scripts", "world", "city.gd")
ROAD_HALF = 5.0              # half the street width (ROAD 10)
PAVE_OUT = 8.0               # the pavement runs to 3 m out from the road (WALK 3)
LANE = (5.6, 7.4)            # the lane the city's passers walk on (traffic.gd PAVE_LO, PAVE_HI)
KERB = (5.9, 7.1)            # where a lamp post stands, on the kerb
BLOCK_LIMIT = 400.0          # the city's grid runs to about 400 m
RIVER = (-80.0, -56.0)       # the river and its bridge approaches, where the grid has no town street
FLOAT_LOW = 0.25             # a sign whose lowest point is this low or lower stands on the ground, not in the air
# The fishing stool on the harbour quay (world.gd, fishing.gd SPOT_X and SPOT_Z). The quay is 3 m wide and the
# stool stands in its middle, leaving about 2.5 m to walk past, so it is a designed place, not a blocked walkway.
FISHING_SPOT = (-11.5, -54.5)


def _const_table(text, name):
    m = re.search(r"const %s := \{(.*?)\}" % name, text, re.S)
    out = {}
    if m:
        for pair in m.group(1).split(","):
            if ":" in pair:
                k, v = pair.split(":", 1)
                out[int(k)] = float(v)
    return out


def _city_constants():
    text = open(CITY_GD, encoding="utf-8").read()
    pitch = float(re.search(r"const PITCH := ([\d.]+)", text).group(1))
    return pitch, _const_table(text, "X_SHIFT"), _const_table(text, "Z_SHIFT")


def read_props(path):
    """Every prop line of the report, as dicts."""
    props = []
    solids = []
    for line in open(path, encoding="utf-8"):
        if not line.startswith("prop |"):
            continue
        f = [x.strip() for x in line.split("|")]
        kind = f[1]
        if kind == "box":
            x, z, sx, sz, y0, y1 = (float(v) for v in f[2:8])
            bx, bz = float(f[8]), float(f[9])
            item = dict(kind="box", x=x, z=z, sx=sx, sz=sz, y0=y0, y1=y1, bx=bx, bz=bz, owner=f[10])
            if sx >= 3.0 and sz >= 3.0 and y0 <= 0.6 and y1 >= 2.0:
                solids.append(item)           # a building (or a wall as tall as a house)
            elif sx <= 2.5 and sz <= 2.5 and y1 >= 1.0:
                if sx <= 0.2:
                    item["prop"] = "pole"         # a lamp post (city.gd _street_lamp) or a signal pole
                elif sx <= 0.35 and y1 > 4.0:
                    item["prop"] = "pole"         # a tram's overhead-wire pole on the avenue's kerb (city.gd _avenue_extras)
                elif (abs(sx - 2.0) < 0.05 or abs(sx - 1.6) < 0.05) and abs(sz - 0.6) < 0.05 and y1 > 1.7:
                    item["prop"] = "vehicle"      # a road user's collision box: a motorbike (traffic.gd _moto_model) or a bicycle
                elif sx <= 0.35:
                    item["prop"] = "trunk"        # a tree trunk (city.gd _tree, world.gd _pine)
                elif (abs(sx - 2.1) < 0.05 and abs(sz - 1.74) < 0.05) or (abs(sx - 1.74) < 0.05 and abs(sz - 2.1) < 0.05):
                    item["prop"] = "parked_car"   # a parked car's cabin (city.gd _parked_row), in the bike lane's row
                else:
                    item["prop"] = "furniture"    # a stop's timetable board or shelter (transit.gd): kerb furniture
                props.append(item)
        elif kind == "cyl":
            x, z, r, y0, y1 = (float(v) for v in f[2:7])
            height = y1 - y0
            if f[7] == "Fountain" or r >= 1.0:
                continue                      # the fountain and its basin are part of the square
            if 0.35 <= r <= 0.5 and 1.4 <= height <= 2.1:
                continue                      # a person's own collision capsule, not a prop (the crowd moves)
            kind_ = "lamp" if r <= 0.1 else ("furniture" if 0.3 <= r <= 0.5 and height < 0.6 else "cyl")
            props.append(dict(kind="cyl", x=x, z=z, r=r, y0=y0, y1=y1, owner=f[7], prop=kind_))
        elif kind == "inst":
            name = f[2]
            x, z, y, scale = float(f[3]), float(f[4]), float(f[5]), float(f[6])   # the dump writes x, z, y
            mesh = f[7] if len(f) > 7 else ""
            if mesh == "sphere r0.85":
                prop = "bush"                 # the bush mesh (world.gd _build_bushes and the hedges)
            elif mesh == "sphere r1.00":
                prop = "crown"                # the tree-crown mesh (world.gd _leaf_mesh)
            else:
                continue                      # posts, sleepers, crops, rocks and the like are not checked here
            props.append(dict(kind="inst", x=x, z=z, y=y, scale=scale, owner=name, prop=prop))
        elif kind == "sign":
            props.append(dict(kind="sign", x=float(f[3]), z=float(f[4]), rot=float(f[5]), owner=f[2], prop="sign"))
        elif kind == "bench":
            props.append(dict(kind="bench", x=float(f[2]), z=float(f[3]), owner="bench", prop="bench"))
        elif kind == "label":
            # a text sign (playtest {"signs": 1}): its centre, how many solid things touch its box, and its lowest point
            props.append(dict(kind="label", x=float(f[3]), y=float(f[4]), z=float(f[5]), supports=int(f[6]),
                              bottom=float(f[7]), owner=f[2], prop="label"))
    return props, solids


def _in_building(x, z, solids):
    for b in solids:
        dx, dz = x - b["x"], z - b["z"]
        lx = dx * b["bx"] + dz * b["bz"]
        lz = -dx * b["bz"] + dz * b["bx"]
        if abs(lx) <= b["sx"] / 2.0 and abs(lz) <= b["sz"] / 2.0:
            return b
    return None


def _in_rect(x, z, r):
    return r[0] <= x <= r[1] and r[2] <= z <= r[3]


def _city_band(x, z, lines_x, lines_z):
    """(band, street, distance) when the point is on a city street's road or pavement, else None.
    band is 'road' (within 5 m of the street's centre) or 'pavement' (5 to 8 m out)."""
    if cp.TOWN[0] <= x <= cp.TOWN[1] and cp.TOWN[2] <= z <= cp.TOWN[3]:
        return None
    if RIVER[0] <= z <= RIVER[1]:
        return None
    for along_z, lines, along, other in ((True, lines_x, x, z), (False, lines_z, z, x)):
        if abs(other) > BLOCK_LIMIT:
            continue
        for k, line in lines:
            d = abs(along - line)
            if d <= ROAD_HALF:
                return ("road", "street %d" % k, d)
            if d <= PAVE_OUT:
                return ("pavement", "street %d" % k, d)
    return None


# Where a kind of prop may stand inside a walkway named here: the platform's canopy columns, the car parks' tree rows
# and the benches on the square's outer band are part of those places' design. The station hall's columns are
# architecture, so they are not buildings' problems (see check).
EXEMPT_IN_WALKWAY = {"trunk": ("the platform", "car park"), "bench": ("the square", "the platform", "forecourt"),
                     "cyl": ("the platform",), "furniture": ("the platform", "car park"),   # the platform's litter bin; a stop's shelter
                     "parked_car": ("car park",)}   # the car park's cars (world.gd _car_park), and the P-hus forecourt


def _building_rect(name):
    """The footprint of the old-town building with this id (data/sv/world.json), or None."""
    import json
    for b in json.load(open(cp.WORLD, encoding="utf-8"))["buildings"]:
        if b["id"] == name:
            return cp.rect_of_building(b)
    return None


def _in_old_town_building(x, z):
    """True when the point is inside one of the old town's own building footprints (data/sv/world.json)."""
    import json
    for b in json.load(open(cp.WORLD, encoding="utf-8"))["buildings"]:
        rect = cp.rect_of_building(b)
        if rect and _in_rect(x, z, rect):
            return True
    return False


def check(props, solids, pitch, x_shift, z_shift):
    lines_x = [(k, k * pitch + x_shift.get(k, 0.0)) for k in range(-8, 9)]
    lines_z = [(k, k * pitch + z_shift.get(k, 0.0)) for k in range(-8, 9)]
    station = _building_rect("station")
    problems = []
    for p in props:
        x, z, kind = p["x"], p["z"], p["prop"]
        if kind == "label":
            continue                          # text signs are reviewed as candidates (sign_candidates), not here
        if kind in ("crown", "vehicle"):
            continue                          # a crown may overhang a road (its trunk must stand clear); a vehicle is a road user
        if _in_building(x, z, solids) is not None and not (kind in ("trunk", "furniture") and station and _in_rect(x, z, station)):
            if kind == "furniture" and _in_old_town_building(x, z):
                continue                      # a part of an old-town building (a stair tower, a hall column): architecture
            problems.append((p, "in a building"))
            continue
        hit = None
        for w in cp.WALKWAYS:
            if _in_rect(x, z, w[1:5]):
                hit = w[0]
                break
        if hit is not None:
            if kind in ("lamp", "pole", "sign"):
                if "road" in hit:
                    problems.append((p, "on " + hit))   # a lamp post or sign may stand on a pavement, square or car park
            elif kind == "furniture" and "pier" in hit and abs(x - FISHING_SPOT[0]) <= 0.6 and abs(z - FISHING_SPOT[1]) <= 0.6:
                pass                  # the fishing stool (see FISHING_SPOT)
            elif not any(tag in hit for tag in EXEMPT_IN_WALKWAY.get(kind, ())):
                problems.append((p, "on " + hit))
            continue
        band = _city_band(x, z, lines_x, lines_z)
        if band is None:
            continue
        where, street, dist = band
        if where == "road" and kind == "parked_car" and 3.9 <= dist <= 4.5:
            continue                          # a parked car stands in the bike lane's row, 4.2 m from the street's centre
        if where == "road" and not (kind == "furniture" and dist >= 4.9):
            problems.append((p, "on the road, " + street))   # a stop's shelter stands on the kerb strip, 4.9 m and out
        elif kind in ("lamp", "pole", "sign"):
            continue                          # a lamp post or sign may stand anywhere off the road
        elif kind == "furniture":
            continue                          # a stop's shelter or bin stands at the kerb: that is its place
        elif dist <= LANE[1]:
            problems.append((p, "on the walking lane, " + street))
    return problems


def sign_candidates(props):
    """Text signs that touch no solid collider within 0.35 m (the playtest's margin) and stand above the ground. A sign
    held by a visual arm, canopy or fascia that has no collider is listed here as well, so these are for review."""
    return [p for p in props if p["prop"] == "label" and p["supports"] == 0 and p["bottom"] > FLOAT_LOW]


def plan(path, props, solids, problems, pitch, x_shift, z_shift, bounds=None):
    from PIL import Image, ImageDraw
    scale = 4.0
    xs = [p["x"] for p in props] + [-120.0, 120.0]
    zs = [p["z"] for p in props] + [-110.0, 110.0]
    x0, x1, z0, z1 = min(xs) - 4, max(xs) + 4, min(zs) - 4, max(zs) + 4
    if bounds is not None:
        x0, x1, z0, z1 = bounds
        props = [p for p in props if x0 <= p["x"] <= x1 and z0 <= p["z"] <= z1]
        problems = [t for t in problems if x0 <= t[0]["x"] <= x1 and z0 <= t[0]["z"] <= z1]
    w, h = int((x1 - x0) * scale), int((z1 - z0) * scale)
    img = Image.new("RGB", (w, h), (196, 222, 160))
    d = ImageDraw.Draw(img)

    def px(x, z):
        return ((x - x0) * scale, (z - z0) * scale)

    for k in range(-8, 9):
        lx = k * pitch + x_shift.get(k, 0.0)
        d.rectangle([px(lx - PAVE_OUT, z0), px(lx + PAVE_OUT, z1)], fill=(228, 226, 214))
        d.rectangle([px(lx - ROAD_HALF, z0), px(lx + ROAD_HALF, z1)], fill=(110, 116, 124))
        lz = k * pitch + z_shift.get(k, 0.0)
        d.rectangle([px(x0, lz - PAVE_OUT), px(x1, lz + PAVE_OUT)], fill=(228, 226, 214))
        d.rectangle([px(x0, lz - ROAD_HALF), px(x1, lz + ROAD_HALF)], fill=(110, 116, 124))
    for wk in cp.WALKWAYS:
        d.rectangle([px(wk[1], wk[3]), px(wk[2], wk[4])], outline=(214, 170, 70), width=2)
    for b in solids:
        hx, hz = b["sx"] / 2.0, b["sz"] / 2.0
        pts = []
        for cx, cz in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz)):
            pts.append(px(b["x"] + cx * b["bx"] - cz * b["bz"], b["z"] + cx * b["bz"] + cz * b["bx"]))
        d.polygon(pts, fill=(96, 84, 78))
    colour = {"trunk": (70, 45, 25), "pole": (50, 50, 50), "lamp": (250, 220, 60), "cyl": (90, 90, 90),
              "bush": (40, 140, 50), "crown": (20, 90, 30), "sign": (30, 80, 200)}
    for p in props:
        if p["prop"] == "label":
            continue                          # the text signs are listed, not drawn: they would hide the props
        cx, cy = px(p["x"], p["z"])
        rad = 2 if p["prop"] in ("trunk", "pole", "lamp", "sign") else 3
        d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=colour.get(p["prop"], (0, 0, 0)))
    for p, _ in problems:
        cx, cy = px(p["x"], p["z"])
        d.ellipse([cx - 6, cy - 6, cx + 6, cy + 6], outline=(230, 30, 30), width=2)
    img.save(path)
    return w, h


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    props, solids = read_props(sys.argv[1])
    pitch, x_shift, z_shift = _city_constants()
    problems = check(props, solids, pitch, x_shift, z_shift)
    counts = Counter(p["prop"] for p in props)
    print("props: %s; buildings: %d" % (dict(counts), len(solids)))
    reasons = Counter(why.split(",")[0] for _, why in problems)
    print("problems: %d %s" % (len(problems), dict(reasons)))
    for p, why in sorted(problems, key=lambda t: (t[1], t[0]["x"], t[0]["z"])):
        print("  %-7s x=%8.2f z=%8.2f  %s" % (p["prop"], p["x"], p["z"], why))
    cands = sign_candidates(props)
    if cands:
        out = os.path.splitext(sys.argv[1])[0] + "_signs.txt"
        with open(out, "w", encoding="utf-8") as f:
            f.write("text signs with no solid collider within 0.35 m, above the ground: %d (for review)\n" % len(cands))
            for p in sorted(cands, key=lambda p: (p["x"], p["z"])):
                f.write("  x=%8.2f y=%6.2f z=%8.2f bottom=%5.2f  %s\n" % (p["x"], p["y"], p["z"], p["bottom"], p["owner"]))
        print("sign candidates for review (not counted as problems): %d, listed in %s" % (len(cands), out))
    if len(sys.argv) > 2:
        bounds = tuple(float(v) for v in sys.argv[3:7]) if len(sys.argv) >= 7 else None
        w, h = plan(sys.argv[2], props, solids, problems, pitch, x_shift, z_shift, bounds)
        print("plan: %s (%dx%d)" % (sys.argv[2], w, h))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
