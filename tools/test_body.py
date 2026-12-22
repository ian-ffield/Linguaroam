# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
# Checks for the characters (scripts/world/body_plan.gd and human_mesh.gd). Run by
# tools/test_geometry.py, which gives this file `check`, `gd2py` and `np`.
import itertools
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview"))

# Run on its own (python3 tools/test_body.py), the helpers come from here. Run from test_geometry.py, it gets them
# from test_geometry.py instead (see the exec at the end of that file), and this block is skipped.
if "gd2py" not in globals():
    import numpy as np
    import gd2py
    STANDALONE = True
    _failures = []
    _checked = [0]

    def check(ok, what):
        _checked[0] += 1
        if not ok:
            _failures.append(what)
            print("FAIL  " + what)

import preview_character as pc
import raster

Human = gd2py.load("res://scripts/world/human_mesh.gd")
Plan = gd2py.load("res://scripts/world/body_plan.gd")


def character_arrays(look, q):
    """All vertices and triangles of a character standing at rest, in body space."""
    piv = Plan.pivots(look)
    groups = {"body": np.eye(4)}
    for side, sign in (("l", -1.0), ("r", 1.0)):
        a = piv["arm_" + side]
        groups["arm_" + side] = raster.translate(a.x, a.y, a.z) @ raster.euler_yxz(0.0, 0.0, Plan.ARM_REST * sign)
        e = piv["elbow_" + side]
        groups["fore_" + side] = groups["arm_" + side] @ raster.translate(e.x, e.y, e.z)
        l = piv["leg_" + side]
        groups["leg_" + side] = raster.translate(l.x, l.y, l.z)
        k = piv["knee_" + side]
        groups["knee_" + side] = groups["leg_" + side] @ raster.translate(k.x, k.y, k.z)
    out = []
    for part in Plan.parts(look, q):
        mesh = pc.mesh_of(Human, part)
        arr = mesh.surfaces[0]
        v = np.array([(p.x, p.y, p.z) for p in arr[0]], dtype=np.float64)
        n = np.array([(p.x, p.y, p.z) for p in arr[1]], dtype=np.float64)
        i = np.array(list(arr[12]), dtype=np.int64).reshape(-1, 3)
        pos, rot, scl = part["pos"], part["rot"], part["scale"]
        m = groups[part["group"]] @ raster.translate(pos.x, pos.y, pos.z) @ raster.euler_yxz(rot.x, rot.y, rot.z) @ raster.scale(scl.x, scl.y, scl.z)
        v = v @ m[:3, :3].T + m[:3, 3]
        n = n @ np.linalg.inv(m[:3, :3])
        out.append((part, v, n, i))
    return out


styles = ["short", "long", "ponytail", "bun", "curly", "bald"]
builds = ["slim", "average", "muscular", "round"]
wrong = 0
flat = 0
count = 0
heights = []
feet = []
centre = []
verts = {0: [], 1: []}
for style, build, fem, dress, mood in itertools.product(styles, builds, (False, True), (False, True), ("kind", "grumpy", "shy")):
    if (styles.index(style) + builds.index(build) + int(fem) + int(dress)) % 3 != 0 and not (style == "short" and build == "average"):
        continue       # a third of the combinations is plenty
    look = {"hair_style": style, "build": build, "lashes": fem, "outfit": "dress" if dress else "shirt", "mood": mood}
    if (styles.index(style) + int(fem)) % 2 == 0:
        look["hat"] = "#2F7D4F"          # half of them wear a cap (0.9.32)
    for q in (0, 1):
        parts = character_arrays(look, q)
        count += 1
        allv = np.concatenate([v for _, v, _, _ in parts])
        verts[q].append(len(allv))
        if q == 1:
            heights.append(allv[:, 1].max())
            feet.append(allv[:, 1].min())
            centre.append(abs(allv[:, 0].max() + allv[:, 0].min()))
        for part, v, n, i in parts:
            a, b, c = v[i[:, 0]], v[i[:, 1]], v[i[:, 2]]
            geo = np.cross(b - a, c - a)
            mean_n = n[i].mean(axis=1)
            wrong += int(((geo * mean_n).sum(axis=1) > 1e-12).sum())
            flat += int((np.linalg.norm(geo, axis=1) < 1e-12).sum())
print("characters built: %d" % count)
hat_look = {"hair_style": "short", "hat": "#2F7D4F"}
hat_parts = [part for part in Plan.parts(hat_look, 1) if part["col"] == "hat"]
check(len(hat_parts) == 2, "body_plan.gd: a hat is two parts, a crown and a peak (%d)" % len(hat_parts))
check(all(part["group"] == "body" for part in hat_parts), "body_plan.gd: a hat moves with the head")
check(len(Plan.parts({"hair_style": "short"}, 1)) + 2 == len(Plan.parts(hat_look, 1)), "body_plan.gd: no hat is drawn unless the look has one")
hat_top = max(v[:, 1].max() for part, v, _, _ in character_arrays(hat_look, 1) if part["col"] == "hat")
check(hat_top < 1.86, "body_plan.gd: the cap stays inside the height limit (top %.3f m)" % hat_top)
check(wrong == 0, "body_plan.gd: every triangle of %d characters faces outwards (%d do not)" % (count, wrong))
check(flat == 0, "human_mesh.gd: no triangle without area is stored (%d are)" % flat)
check(max(abs(f) for f in feet) < 0.012, "body_plan.gd: the soles are on the ground (lowest point %.3f to %.3f m)" % (min(feet), max(feet)))
check(1.74 < min(heights) and max(heights) < 1.86, "body_plan.gd: a character is 1.74 to 1.86 m tall before its own height is applied (%.2f to %.2f)" % (min(heights), max(heights)))
check(max(centre) < 0.03, "body_plan.gd: a character is as wide to the left as to the right")
print("vertices per character: Low %d, Medium and up %d (0.9.22 had about 30000)" % (sum(verts[0]) / len(verts[0]), sum(verts[1]) / len(verts[1])))
check(max(verts[1]) < 10000, "body_plan.gd: a character stays under 10000 vertices (largest %d)" % max(verts[1]))
check(max(verts[0]) < 4500, "body_plan.gd: a character on Low stays under 4500 vertices (largest %d)" % max(verts[0]))

# The head is about a sixth of the height, and the legs nearly half
look = {"hair_style": "bald"}
head_top = Plan.HEAD_Y + float(Plan.HEAD_RINGS[0][0])
chin = Plan.HEAD_Y + float(Plan.HEAD_RINGS[-1][0])
check(5.8 < head_top / (head_top - chin) < 7.0, "body_plan.gd: 5.8 to 7 heads tall (%.1f)" % (head_top / (head_top - chin)))
check(0.46 < Plan.HIP_Y / head_top < 0.52, "body_plan.gd: the legs are nearly half the height (%.2f)" % (Plan.HIP_Y / head_top))

# Face parts sit on the face: none floats in front of it or is buried in the head
float_or_buried = 0
for part in Plan.parts({"hair_style": "bald", "lashes": True, "mood": "kind"}, 1):
    if not part["detail"]:
        continue
    p = part["pos"]
    y = p.y - Plan.HEAD_Y
    if abs(p.x) > 0.1:
        continue        # the ears
    surface = Plan.face_z(p.x, y)
    if not (-0.016 < p.z - surface < 0.012):
        float_or_buried += 1
check(float_or_buried == 0, "body_plan.gd: every face part sits on the face (%d do not)" % float_or_buried)

# Hands hang at mid-thigh, clear of the hips
parts = character_arrays({"build": "round"}, 1)
hand_low = min(v[:, 1].min() for part, v, _, _ in parts if part["group"].startswith(("arm", "fore")))
check(0.6 < hand_low < 0.8, "body_plan.gd: the fingertips hang at mid-thigh (%.2f m)" % hand_low)
piv = Plan.pivots({})
check(abs(piv["arm_l"].x + piv["arm_r"].x) < 1e-9 and abs(piv["leg_l"].x + piv["leg_r"].x) < 1e-9, "body_plan.gd: the hinges of the arms and legs mirror each other")

# cute_character.gd keeps its own copy of the rig's heights: they must match the plan
import re
src = open(os.path.join(gd2py.ROOT, "scripts", "world", "cute_character.gd"), encoding="utf-8").read()
for name in ("HIP_Y", "SHOULDER_Y", "HEAD_Y", "ARM_REST"):
    m = re.search(r"^const %s := ([0-9.]+)" % name, src, re.M)
    check(m is not None and abs(float(m.group(1)) - getattr(Plan, name)) < 1e-9, "cute_character.gd: %s is the same as in body_plan.gd" % name)

# Standalone run only: the totals and exit code that test_geometry.py would otherwise print.
if globals().get("STANDALONE"):
    print("")
    print("%d checks, %d failed" % (_checked[0], len(_failures)))
    sys.exit(1 if _failures else 0)
