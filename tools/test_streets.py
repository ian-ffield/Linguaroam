#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the street grid of the city, without Godot.

Usage:  python3 tools/test_streets.py

The streets are on a grid of 50 m, each moved by a small offset (X_SHIFT and Z_SHIFT in
scripts/world/city.gd, made by tools/street_layout.py). These checks make sure that:

  * the tables in city.gd are the ones the generator makes (so they cannot drift apart);
  * the streets the old town and the river rely on stay exactly on the grid;
  * no two neighbouring streets come closer than 42 m, so no street runs into another;
  * every house block is 30 to 38 m wide and deep, and every special block (the university,
    the mall, the stations, the petrol and charging stations, the hospital) is 34 to 36 m,
    which is what their builders assume;
  * every bus and tram stop is mid-block, well clear of the junctions it passes;
  * the old grid constant (PITCH) is only used where the offsets are not needed (the chunk
    extents, the lamp reach and the map and traffic limits), so nothing puts a street back
    on the grid by mistake.

Exit code 0 = all good, 1 = a check failed.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import street_layout  # noqa: E402

PITCH = 50.0
LIMIT = 8
FIXED_X = {-1, 0, 1, 6, -6}
FIXED_Z = {-3, -2, -1, 0, 1, 2}
MIN_STREET_GAP = 42.0
BLOCK_START = 8.0
NORMAL_BLOCK = (30.0, 38.0)
SPECIAL_BLOCK = (34.0, 36.0)

failures = []


def check(ok, message):
    if not ok:
        failures.append(message)
        print("FAIL: " + message)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def parse_table(text, name):
    m = re.search(r"const " + name + r" := \{(.*?)\}", text, re.S)
    if m is None:
        return None
    out = {}
    for pair in m.group(1).split(","):
        pair = pair.strip()
        if not pair:
            continue
        k, v = pair.split(":")
        out[int(k)] = float(v)
    return out


city = read("scripts/world/city.gd")
x_shift = parse_table(city, "X_SHIFT")
z_shift = parse_table(city, "Z_SHIFT")
check(x_shift is not None and z_shift is not None, "city.gd has X_SHIFT and Z_SHIFT tables")
x_shift = x_shift or {}
z_shift = z_shift or {}

# 1. The tables are the generator's output
generated = street_layout.solve()
check(x_shift == generated["x"], "X_SHIFT in city.gd matches tools/street_layout.py (run it and copy the tables)")
check(z_shift == generated["z"], "Z_SHIFT in city.gd matches tools/street_layout.py (run it and copy the tables)")


def off(table, k):
    return table.get(k, 0.0)


def line_x(i):
    return i * PITCH + off(x_shift, i)


def line_z(j):
    return j * PITCH + off(z_shift, j)


# 2. Fixed streets stay on the grid
for k in FIXED_X:
    check(off(x_shift, k) == 0.0, "x street %d is pinned to the grid" % k)
for k in FIXED_Z:
    check(off(z_shift, k) == 0.0, "z street %d is pinned to the grid" % k)
check(line_z(-3) == -150.0, "the tram avenue is at z = -150")
check(line_z(2) == 100.0, "the bus route is at z = 100")

# 3. Spacing between neighbouring streets
for k in range(-LIMIT - 1, LIMIT + 1):
    gap_x = line_x(k + 1) - line_x(k)
    gap_z = line_z(k + 1) - line_z(k)
    check(gap_x >= MIN_STREET_GAP, "x streets %d and %d are %.1f m apart" % (k, k + 1, gap_x))
    check(gap_z >= MIN_STREET_GAP, "z streets %d and %d are %.1f m apart" % (k, k + 1, gap_z))

# 4. Block sizes. The special blocks come from city.gd and metro.gd, and must all be in the list.
special = set(street_layout.SPECIAL)
special_blocks = {(int(a), int(b)) for a, b in re.findall(r"Vector2i\((-?\d+), (-?\d+)\): \"", city)}
# HOSPITAL_BLOCK is not listed here since 0.9.36: the hospital sits on an ordinary 30 m block north of the
# railway (block (2, 0)), and its builder fits any block of at least 30 m (see city.gd, _hospital).
for name in ("FUEL_BLOCK", "CHARGE_BLOCK"):
    m = re.search(r"const " + name + r" := Vector2i\((-?\d+), (-?\d+)\)", city)
    if m:
        special_blocks.add((int(m.group(1)), int(m.group(2))))
metro = read("scripts/world/metro.gd")
for a, b in re.findall(r"\"block\": Vector2i\((-?\d+), (-?\d+)\)", metro):
    special_blocks.add((int(a), int(b)))
check(special_blocks <= special,
      "every special block is listed in tools/street_layout.py SPECIAL: missing %s" % sorted(special_blocks - special))

for i in range(-LIMIT, LIMIT):
    for j in range(-LIMIT, LIMIT):
        x0 = line_x(i) + BLOCK_START
        x1 = line_x(i + 1) - BLOCK_START
        z0 = line_z(j) + BLOCK_START
        z1 = line_z(j + 1) - BLOCK_START
        w = x1 - x0
        d = z1 - z0
        lo, hi = SPECIAL_BLOCK if (i, j) in special else NORMAL_BLOCK
        check(lo <= w <= hi, "block (%d, %d) is %.1f m wide, want %g to %g" % (i, j, w, lo, hi))
        check(lo <= d <= hi, "block (%d, %d) is %.1f m deep, want %g to %g" % (i, j, d, lo, hi))

# 5. Bus and tram stops: mid-block, and on the streets the routes run along
transit = read("scripts/world/transit.gd")
routes = re.findall(r"\"from\": \[(-?[\d.]+), (-?[\d.]+)\], \"dir\": \[(-?[\d.]+), (-?[\d.]+)\],\s*"
                    r"\"stops\": \[(.*?)\]\}", transit, re.S)
check(len(routes) == 5, "found the five bus and tram routes in transit.gd (found %d)" % len(routes))
for fx, fz, dx, dz, stops_text in routes:
    fx, fz, dx, dz = float(fx), float(fz), float(dx), float(dz)
    along_x = dx != 0.0
    if along_x:
        fixed_ok = any(abs(fz - line_z(k)) < 1e-6 for k in range(-LIMIT, LIMIT + 1))
        cross = [line_x(k) for k in range(-LIMIT, LIMIT + 1)]
    else:
        fixed_ok = any(abs(fx - line_x(k)) < 1e-6 for k in range(-LIMIT, LIMIT + 1))
        cross = [line_z(k) for k in range(-LIMIT, LIMIT + 1)]
    check(fixed_ok, "a transit route runs along a street at its start (%g, %g)" % (fx, fz))
    for name, dist in re.findall(r"\[\"([^\"]+)\", ([\d.]+)\]", stops_text):
        p = (fx if along_x else fz) + (dx if along_x else dz) * float(dist)
        nearest = min(abs(p - c) for c in cross)
        check(nearest >= 12.0,
              "stop %s is %.1f m from the nearest cross street (want 12 or more, so it is mid-block)" % (name, nearest))

# 7. Things on the pavement keep off the walking line. People walk 6.5 m out from the road's
#    centre (PAVEMENT in transit.gd, traffic.gd) with a body about 0.35 m across, so nothing may
#    stand between 6.15 and 6.85 m out. Shelters, the name plates and timetable boards, the tram
#    poles, the WCs and fountains, and the hub signs all stand on the kerb strip instead, and the
#    shelters and the poles keep clear of each other.
world = read("scripts/world/world.gd")


def const_float(text, name):
    m = re.search(r"const " + name + r" := (-?[\d.]+)", text)
    return float(m.group(1)) if m else None


PAVE = const_float(transit, "PAVEMENT")
STAND = {n: const_float(transit, "STAND_" + n) for n in ("FRONT", "MID", "BACK", "DEPTH")}
KERB_X = const_float(city, "KERB_SPOT_X")
FOUNTAIN_DZ = const_float(world, "FOUNTAIN_OFFSET_Z")
WC_SET_BACK = const_float(world, "WC_SET_BACK")   # 0.9.95: a WC stands this far from the street's centre, on the pavement
WC_ALONG = const_float(world, "WC_ALONG")         # ... and this far along the block from its kerb spot, by the walkway
AVENUE_Z = const_float(city, "AVENUE_Z")
BODY = 0.35
walk_lo, walk_hi = PAVE - BODY, PAVE + BODY
check(None not in STAND.values() and None not in (PAVE, KERB_X, FOUNTAIN_DZ, AVENUE_Z),
      "found the pavement constants in transit.gd, city.gd and world.gd")
check(STAND["MID"] + STAND["DEPTH"] / 2 < walk_lo,
      "shelter roofs end at %.2f m, short of the walking band at %.2f m" % (STAND["MID"] + STAND["DEPTH"] / 2, walk_lo))
check(STAND["BACK"] + 0.05 < walk_lo, "shelter glass is clear of the walking band")

def rectangle(fx, fz, dx, dz, d, along0, along1, across0, across1):
    rx, rz = -dz, dx
    pts = [(fx + dx * (d + a) + rx * c, fz + dz * (d + a) + rz * c)
           for a in (along0, along1) for c in (across0, across1)]
    xs = [p[0] for p in pts]
    zs = [p[1] for p in pts]
    return (min(xs), max(xs), min(zs), max(zs))

def boxes_overlap(a, b):
    return a[0] < b[1] and b[0] < a[1] and a[2] < b[3] and b[2] < a[3]

# Furniture of the kerb strip, in the world: WCs, their fountains, the hub signs and the tram poles.
furniture = []
for i, j, side in re.findall(r"Vector3i\((-?\d+), (-?\d+), (-?\d+)\)",
                             re.search(r"const TOILET_SPOTS := \[(.*?)\]\n", world, re.S).group(1)):
    i, j, side = int(i), int(j), int(side)
    # as world.gd places them (0.9.95): the WC set back from the street, and along the block; its fountain behind it
    cx = line_x(i) + side * WC_SET_BACK
    cz = (line_z(j) + line_z(j + 1)) * 0.5 + WC_ALONG
    furniture.append(("WC %d,%d" % (i, j), (cx - 0.52, cx + 0.52, cz - 0.92, cz + 0.92)))
    furniture.append(("fountain %d,%d" % (i, j), (cx - 0.5, cx + 0.5, cz + FOUNTAIN_DZ - 0.5, cz + FOUNTAIN_DZ + 0.5)))
for kind, hx, hz in re.findall(r'"(bus|tram)": Vector2\((-?[\d.]+), (-?[\d.]+)\)', transit):
    hx, hz = float(hx), float(hz)
    furniture.append(("hub " + kind, (hx - 1.3, hx + 1.3, hz - 0.1, hz + 0.1)))
    street = line_z(2) if kind == "bus" else AVENUE_Z
    check(STAND["MID"] - 0.6 < abs(hz - street) < walk_lo,
          "the %s hub sign stands on the kerb strip (%.2f m out)" % (kind, abs(hz - street)))

# The poles' line, as city.gd writes it: AVENUE_Z minus an expression of ROAD and WALK
edge_expr = re.search(r"var edge := AVENUE_Z - (\(.*?\)|[\d.]+)\n", city)
check(edge_expr is not None, "found the pole line in city.gd (_avenue_extras)")
pole_out = eval(edge_expr.group(1).replace("ROAD", "10.0").replace("WALK", "3.0")) if edge_expr else 0.0
pole_z = AVENUE_Z - pole_out
pole_x = []
for k in range(-LIMIT - 1, LIMIT + 1):
    px = (line_x(k) + line_x(k + 1)) * 0.5
    if abs(px) < 400:
        pole_x.append(px)
tram_stops = []
for fx, fz, dx, dz, stops_text in routes:
    if float(dz) == 0.0 and float(dx) != 0.0 and abs(float(fz) - AVENUE_Z) < 1e-6:
        for name, dist in re.findall(r"\[\"([^\"]+)\", ([\d.]+)\]", stops_text):
            tram_stops.append(float(fx) + float(dx) * float(dist))
declared = [float(v) for v in re.findall(r"-?\d+\.\d+", re.search(r"const TRAM_STOPS_X := \[(.*?)\]", city, re.S).group(1))]
check(sorted(declared) == sorted(tram_stops),
      "city.gd TRAM_STOPS_X matches the tram stops in transit.gd (%s, not %s)" % (sorted(declared), sorted(tram_stops)))
for px in pole_x:
    near = any(abs(px - s) < 6.0 for s in tram_stops)
    if not near:
        pole = (px - 0.125, px + 0.125, pole_z - 0.125, pole_z + 0.125)
        furniture.append(("pole %.1f" % px, pole))
        check(pole_out + 0.125 < walk_lo, "a tram pole at %.1f stands on the kerb strip (%.2f m out)" % (px, pole_out))

# Every shelter, against the walking band and against the furniture
stand_clashes = 0
for fx, fz, dx, dz, stops_text in routes:
    fx, fz, dx, dz = float(fx), float(fz), float(dx), float(dz)
    for name, dist in re.findall(r"\[\"([^\"]+)\", ([\d.]+)\]", stops_text):
        d = float(dist)
        for side in (1, -1):
            box = rectangle(fx, fz, dx, dz, d, -2.8, 2.8, side * STAND["FRONT"], side * STAND["BACK"])
            for label, fb in furniture:
                if boxes_overlap(box, fb):
                    stand_clashes += 1
                    check(False, "shelter at stop %s (side %d) clashes with %s" % (name, side, label))
print("checked %d furniture items, %d tram stops, %d poles" % (len(furniture), len(tram_stops), len(pole_x)))
check(stand_clashes == 0, "no shelter clashes with a WC, fountain, hub sign or tram pole")

# 6. PITCH is only used where the offsets do not matter
def function_of_line(lines):
    current = ""
    for line in lines:
        m = re.match(r"(?:static )?func (\w+)\(", line)
        if m:
            current = m.group(1)
        yield current, line


allowed_in_city = {"line_of", "first_line_after", "_roads", "nearest_walk_crossing", ""}
for name, line in function_of_line(city.split("\n")):
    if "PITCH" in line and name not in allowed_in_city and not line.strip().startswith("#"):
        check(False, "city.gd uses PITCH in %s: %s" % (name, line.strip()))
for rel in ("scripts/world/traffic.gd", "scripts/ui/city_plan.gd", "scripts/ui/minimap.gd"):
    for n, line in enumerate(read(rel).split("\n"), 1):
        if "PITCH" in line and "lim" not in line and "var p :=" not in line:
            check(False, "%s:%d uses PITCH outside a limit: %s" % (rel, n, line.strip()))
        if re.search(r"[*/] p\b", line) and "lim" not in line:
            check(False, "%s:%d divides or multiplies by the old pitch: %s" % (rel, n, line.strip()))

if failures:
    print("%d street check(s) failed" % len(failures))
    sys.exit(1)
print("All street checks passed.")
