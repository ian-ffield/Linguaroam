# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the hidden finds (scripts/core/finds.gd, 0.9.41 and 0.9.42): every find has its fields, ids are unique,
rewards are whole kronor, secrets have no hint, ordinary finds have one, and every find is inside the town,
clear of the river, the lake, the garden plots and the buildings listed in data/sv/world.json.
The building list is only the hand-placed buildings: the generated houses are not in it, so a find can still sit
against one. Check the spots in the game (see the notes in the reply).
Run from the project root: python3 tools/test_finds.py"""
import json
import math
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TOWN = (-72.0, -78.0, 144.0, 132.0)      # TOWN = Rect2(-72,-78,144,132) in scripts/world/world.gd
RIVER_Z = (-74.0, -58.0)                  # the river runs east-west between these z values
FIELDS = ["id", "name", "name_en", "phrase", "phrase_en", "fact", "reward", "hint", "pos"]


def load_finds():
    src = open(os.path.join(ROOT, "scripts", "core", "finds.gd"), encoding="utf-8").read()
    entries = []
    for m in re.finditer(r"\{(.*?)\}", src, re.S):
        body = m.group(1)
        if '"id"' not in body:
            continue
        entry = {"secret": '"secret": true' in body}
        for key in FIELDS:
            km = re.search(r'"%s":\s*' % key, body)
            if not km:
                continue
            rest = body[km.end():]
            if key == "pos":
                pm = re.match(r"Vector3\(([^,]+),\s*([^,]+),\s*([^)]+)\)", rest)
                entry[key] = tuple(float(v) for v in pm.groups()) if pm else None
            elif key == "reward":
                rm = re.match(r"(\d+)", rest)
                entry[key] = int(rm.group(1)) if rm else None
            else:
                sm = re.match(r'"((?:[^"\\]|\\.)*)"', rest)
                entry[key] = sm.group(1) if sm else ("" if key == "hint" else None)
        entries.append(entry)
    return entries


def load_world():
    d = json.load(open(os.path.join(ROOT, "data", "sv", "world.json"), encoding="utf-8"))
    boxes = []
    for b in d["buildings"]:
        w, h = b["size"]
        if b.get("rot", 0) in (90, 270):
            w, h = h, w
        x, z = b["pos"]
        boxes.append((x - w / 2, z - h / 2, x + w / 2, z + h / 2))
    plots = [(p[0], p[1]) for p in d["garden_plots"]]
    return boxes, plots, d["lake"]


def main():
    fails = 0
    checks = 0
    entries = load_finds()
    boxes, plots, lake = load_world()
    if len(entries) != 20:
        print("expected 20 finds, found %d" % len(entries))
        fails += 1
    ids = [e.get("id") for e in entries]
    checks += 1
    if len(set(ids)) != len(ids):
        print("duplicate find ids")
        fails += 1
    secrets = [e for e in entries if e.get("secret")]
    checks += 1
    if len(secrets) != 4:
        print("expected 4 secret easter eggs, found %d" % len(secrets))
        fails += 1
    seen = []
    for e in entries:
        for key in FIELDS:
            if key == "hint" and e.get("secret"):
                continue
            checks += 1
            if e.get(key) in (None, ""):
                print("%s: missing %s" % (e.get("id"), key))
                fails += 1
        checks += 1
        if e.get("secret") and e.get("hint"):
            print("%s: a secret must have no hint" % e["id"])
            fails += 1
        if e.get("pos") is None:
            continue
        x, _, z = e["pos"]
        checks += 1
        tx, tz, tw, th = TOWN
        if not (tx <= x <= tx + tw and tz <= z <= tz + th):
            print("%s: outside the town at (%g, %g)" % (e["id"], x, z))
            fails += 1
        checks += 1
        if RIVER_Z[0] <= z <= RIVER_Z[1]:
            print("%s: in the river" % e["id"])
            fails += 1
        checks += 1
        if math.hypot(x - lake[0], z - lake[1]) < lake[2] + 1.0:
            print("%s: against the lake" % e["id"])
            fails += 1
        checks += 1
        for px, pz in plots:
            if px - 5.0 <= x <= px + 5.0 and pz - 5.5 <= z <= pz + 5.5:
                print("%s: inside a garden plot" % e["id"])
                fails += 1
                break
        checks += 1
        for x0, z0, x1, z1 in boxes:
            if x0 - 1.0 <= x <= x1 + 1.0 and z0 - 1.0 <= z <= z1 + 1.0:
                print("%s: against a building" % e["id"])
                fails += 1
                break
        for other in seen:
            checks += 1
            if abs(other[0] - x) < 1.0 and abs(other[1] - z) < 1.0:
                print("%s: too close to another find" % e["id"])
                fails += 1
        seen.append((x, z))
    print("%d checks, %d failed" % (checks, fails))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
