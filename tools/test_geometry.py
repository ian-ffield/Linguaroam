#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the meshes the game builds, without Godot.

Usage:  python3 tools/test_geometry.py

The mesh builders (scripts/world/geo.gd, facade.gd, human_mesh.gd, body_plan.gd) are run in
Python through tools/preview/gd2py.py, and every triangle they make is checked:

  * it faces the way its normal says (Godot draws only the front of a triangle, so a face
    wound the wrong way is a hole in a wall);
  * it has a real area, a normal of length 1 and finite numbers;
  * a house stays inside its lot (with room for a balcony, an awning and a roof);
  * no two faces lie in the same plane, facing the same way, on top of each other
    (they would flicker: "z-fighting").

Houses are built for many random lots at each level of detail, for every kind of roof.
Exit code 0 = all good, 1 = a check failed.
"""
import math
import os
import random
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview"))
import gd2py
from gd2py import Color, Vector3

failures = []
checked = 0


def check(ok, what):
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL  " + what)


def arrays(g):
    v = np.array([(p.x, p.y, p.z) for p in g.verts], dtype=np.float64).reshape(-1, 3)
    n = np.array([(p.x, p.y, p.z) for p in g.norms], dtype=np.float64).reshape(-1, 3)
    i = np.array(list(g.idx), dtype=np.int64).reshape(-1, 3)
    return v, n, i


def mesh_problems(g, flat=True):
    """Returns counts of problems in a mesh builder's triangles."""
    v, n, i = arrays(g)
    if len(i) == 0:
        return {"empty": 1}
    a, b, c = v[i[:, 0]], v[i[:, 1]], v[i[:, 2]]
    geo = np.cross(b - a, c - a)
    area = np.linalg.norm(geo, axis=1) * 0.5
    mean_n = n[i].mean(axis=1)
    # Godot's front is clockwise, so the right-hand normal of a front face points away from the viewer
    facing = (geo * mean_n).sum(axis=1)
    out = {
        "not finite": int((~np.isfinite(v)).any()),
        "degenerate": int((area < 1e-7).sum()),
        "wrong way": int((facing > 1e-9).sum()),
        "normal not unit": int((np.abs(np.linalg.norm(n, axis=1) - 1.0) > 1e-3).sum()),
    }
    if flat:
        # On flat-shaded meshes the stored normal must be square to the face
        unit = geo / np.maximum(np.linalg.norm(geo, axis=1, keepdims=True), 1e-12)
        out["normal off the face"] = int((np.abs((unit * mean_n).sum(axis=1)) < 0.999).sum())
    return {k: c for k, c in out.items() if c}


def _tri_overlap(p, q):
    """Do two triangles in a plane (2D points, 3 each) share real area? Separating-axis test."""
    for tri_a, tri_b in ((p, q), (q, p)):
        for k in range(3):
            e = tri_a[(k + 1) % 3] - tri_a[k]
            axis = np.array([-e[1], e[0]])
            ln = np.linalg.norm(axis)
            if ln < 1e-12:
                continue
            axis /= ln
            pa = tri_a @ axis
            pb = tri_b @ axis
            if pa.max() <= pb.min() + 2e-3 or pb.max() <= pa.min() + 2e-3:
                return False
    return True


def coplanar_overlaps(geos, report=None, lot=None, ground=None, seam=None):
    """Pairs of triangles that lie in one plane, face the same way, overlap and differ in colour.
    (Two faces of one colour on top of each other cannot be told apart, so they do not flicker.)
    With `lot` (a house's choices), faces nobody can see are left out: those under the pavement,
    and the backs of parts that stand against the street wall.
    With `seam` (a point and a direction), only faces that come within half a metre of that plane are
    compared, and only those of one mesh with those of another."""
    V, N, C, M = [], [], [], []
    for m, g in enumerate(geos):
        v, n, i = arrays(g)
        if len(i):
            c = np.array([(q.r, q.g, q.b) for q in g.cols], dtype=np.float64)
            tv, tn, tc = v[i], n[i].mean(axis=1), c[i].mean(axis=1)
            if lot is not None:
                wall_n = np.array(lot["n"].tuple())
                out = (tv - np.array(lot["edge"].tuple())) @ wall_n
                buried = tv[:, :, 1].max(axis=1) <= 0.12
                in_wall = (np.abs(out).max(axis=1) < 0.002) & ((tn @ wall_n) < -0.9)
                keep = ~(buried | in_wall)
                tv, tn, tc = tv[keep], tn[keep], tc[keep]
            if ground is not None:
                seen = tv[:, :, 1].max(axis=1) > ground + 1e-3      # faces lying on the ground or under it are never seen
                tv, tn, tc = tv[seen], tn[seen], tc[seen]
            if seam is not None:
                off = (tv - np.array(seam[0].tuple())) @ np.array(seam[1].tuple())
                close = (off.min(axis=1) < 0.5) & (off.max(axis=1) > -0.5)
                tv, tn, tc = tv[close], tn[close], tc[close]
            V.append(tv)
            M.append(np.full(len(tv), m))
            N.append(tn)
            C.append(tc)
    if not V:
        return 0
    V = np.concatenate(V)
    N = np.concatenate(N)
    C = np.concatenate(C)
    M = np.concatenate(M)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    d = (V[:, 0] * N).sum(axis=1)
    groups = {}
    for t in range(len(V)):
        key = (round(N[t, 0], 3), round(N[t, 1], 3), round(N[t, 2], 3), round(d[t], 3))
        groups.setdefault(key, []).append(t)
    hits = 0
    for key, tris in groups.items():
        if len(tris) < 2:
            continue
        nrm = np.array(key[:3])
        helper = np.array([1.0, 0.0, 0.0]) if abs(nrm[0]) < 0.9 else np.array([0.0, 1.0, 0.0])
        u = np.cross(nrm, helper)
        u /= np.linalg.norm(u)
        w = np.cross(nrm, u)
        flat = [np.stack([V[t] @ u, V[t] @ w], axis=1) for t in tris]
        boxes = [(f.min(axis=0), f.max(axis=0)) for f in flat]
        for x in range(len(tris)):
            for y in range(x + 1, len(tris)):
                if seam is not None and M[tris[x]] == M[tris[y]]:
                    continue
                if np.abs(C[tris[x]] - C[tris[y]]).max() < 0.012:
                    continue
                if (boxes[x][1] <= boxes[y][0] + 2e-3).any() or (boxes[y][1] <= boxes[x][0] + 2e-3).any():
                    continue
                if _tri_overlap(flat[x], flat[y]):
                    hits += 1
                    if report is not None:
                        report.append((key, V[tris[x]].mean(axis=0).round(2).tolist(), V[tris[y]].mean(axis=0).round(2).tolist()))
    return hits


# ---------------------------------------------------------------- geo.gd
Geo = gd2py.load("res://scripts/world/geo.gd")
g = Geo.new()
g.box(Vector3(1, 2, 3), Vector3(2, 1, 3), Color("#ffffff"), True)
g.box2(Vector3(-4, 1, 0), Vector3(1, 2, 1), Color("#000000"), Color("#ffffff"))
for nrm in (Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)):
    helper = Vector3(0, 1, 0) if abs(nrm.y) < 0.5 else Vector3(1, 0, 0)
    du = nrm.cross(helper)
    dv = nrm.cross(du)
    centre = nrm * 9.0
    g.quad(centre, du, dv, nrm, Color("#ff0000"))
    g.quad2(centre + nrm, dv, du, nrm, Color("#ff0000"), Color("#00ff00"))
    g.face4(centre + nrm * 2.0 - du - dv, centre + nrm * 2.0 - du + dv, centre + nrm * 2.0 + du + dv, centre + nrm * 2.0 + du - dv,
            nrm, Color("#ff0000"), Color("#ff0000"), Color("#ff0000"), Color("#ff0000"))
    g.tri(centre + nrm * 3.0, centre + nrm * 3.0 + du, centre + nrm * 3.0 + dv, nrm, Color("#0000ff"))
    g.tri(centre + nrm * 4.0, centre + nrm * 4.0 + dv, centre + nrm * 4.0 + du, nrm, Color("#0000ff"))
check(mesh_problems(g) == {}, "geo.gd: boxes, quads, gradient quads, four-cornered faces and triangles face the way they say: %s" % mesh_problems(g))
check(len(g.solids) == 1, "geo.gd: a solid box records one collider")
v, n, i = arrays(g)
check(len(v) == 24 + 24 + 6 * (4 + 4 + 4 + 3 + 3) and len(i) == 12 + 12 + 6 * (2 + 2 + 2 + 1 + 1), "geo.gd: the expected number of vertices and triangles")
cols = [q for q in g.cols]
check(all(0.0 <= q.r <= 1.0 and 0.0 <= q.g <= 1.0 and 0.0 <= q.b <= 1.0 for q in cols), "geo.gd: colours stay in range")

# ---------------------------------------------------------------- facade.gd
Facade = gd2py.load("res://scripts/world/facade.gd")
FACADES = ["#F6E7CB", "#F2D49B", "#EFA98A", "#CFE3BE", "#8C3A2B", "#F7F3EA"]
AWNINGS = ["#E4572E", "#F3A712", "#4C9F70", "#3C7DBE", "#F7F3E8"]
SIDES = [(Vector3(0, 0, 1), Vector3(1, 0, 0)), (Vector3(0, 0, -1), Vector3(1, 0, 0)),
         (Vector3(1, 0, 0), Vector3(0, 0, 1)), (Vector3(-1, 0, 0), Vector3(0, 0, 1))]


def random_lot(rng, detail, side, roof=None):
    n, t = SIDES[side]
    w = rng.uniform(7.0, 12.5)
    depth = rng.uniform(10.0, 13.0)
    inner = rng.random() < 0.5
    floors = rng.randint(4, 6) if inner else rng.randint(3, 4)
    bays = max(2, int(w / 3.4))
    bay_w = w / bays
    kind = rng.choice(["shop", "cafe", "home", "bike"])
    flowers, balconies = [], []
    for f in range(floors):
        for b in range(bays):
            tpos = -w * 0.5 + (b + 0.5) * bay_w
            if f == 0 and abs(tpos) < 1.3:
                flowers.append(-2)
                balconies.append(False)
            else:
                flowers.append(rng.randrange(4) if rng.random() < 0.3 else -1)
                balconies.append(f >= 1 and rng.random() < 0.2)
    seed = rng.randrange(100000)
    if roof is not None:
        while Facade.roof_kind(seed, inner) != roof:
            seed = rng.randrange(100000)
    facade = Color(rng.choice(FACADES))
    edge = Vector3(rng.uniform(-300, 300), 0.0, rng.uniform(-300, 300))
    return {"edge": edge, "n": n, "t": t, "w": w, "depth": depth, "floors": floors, "bays": bays, "facade": facade,
            "base": Facade.base_colour(facade, seed), "kind": kind, "stoop": rng.random() < 0.35,
            "awning": Color(rng.choice(AWNINGS)), "seed": seed, "detail": detail, "inner": inner,
            "trim": Facade.trim_colour(seed), "roof": Facade.roof_kind(seed, inner),
            "flowers": flowers, "balconies": balconies, "open_lo": rng.random() < 0.3, "open_hi": rng.random() < 0.3}


rng = random.Random(7)
vertex_counts = {0: [], 1: [], 2: []}
for detail in (0, 1, 2):
    bad = {}
    outside = 0
    overlaps = 0
    roofs_seen = set()
    houses = 0
    for roof in (0, 1, 2):
        for side in range(4):
            for rep in range(5):
                p = random_lot(rng, detail, side, roof)
                g, panes, glass = Geo.new(), Geo.new(), Geo.new()
                Facade.house(g, panes, glass, p)
                houses += 1
                roofs_seen.add(Facade.roof_kind(p["seed"], p["inner"]))
                for name, geo in (("walls", g), ("panes", panes), ("glass", glass)):
                    for k, c in mesh_problems(geo).items():
                        if k == "empty" and name != "walls":
                            continue
                        bad["%s: %s" % (name, k)] = bad.get("%s: %s" % (name, k), 0) + c
                # The house stays in its lot: 1.5 m in front for a balcony or an awning, a little at the sides for the eaves
                v, _, _ = arrays(g)
                rel = v - np.array(p["edge"].tuple())
                out = rel @ np.array(p["n"].tuple())
                along = rel @ np.array(p["t"].tuple())
                h = p["floors"] * 3.2
                if out.max() > 1.5 or out.min() < -p["depth"] - 0.6 or np.abs(along).max() > p["w"] * 0.5 + 0.75 \
                        or v[:, 1].min() < -0.01 or v[:, 1].max() > h + 6.0:
                    outside += 1
                check_overlap = rep < 2            # the pair test is slow: two houses per roof and side
                if check_overlap:
                    overlaps += coplanar_overlaps([g], None, p) + coplanar_overlaps([panes]) + coplanar_overlaps([glass])
                vertex_counts[detail].append(len(g.verts) + len(panes.verts) + len(glass.verts))
                if rep == 0:
                    check(len(g.solids) == 1, "facade.gd detail %d: one collider per house" % detail)
    check(bad == {}, "facade.gd detail %d: every triangle of %d houses is sound: %s" % (detail, houses, bad))
    check(outside == 0, "facade.gd detail %d: every house stays inside its lot (%d do not)" % (detail, outside))
    check(overlaps == 0, "facade.gd detail %d: no two faces lie on top of each other in one plane (%d pairs do)" % (detail, overlaps))
    check(roofs_seen == {0, 1, 2}, "facade.gd detail %d: pitched, mansard and flat roofs are all built" % detail)

means = {d: sum(c) / len(c) for d, c in vertex_counts.items()}
print("vertices per house: Low %d, Medium %d, High %d" % (means[0], means[1], means[2]))
check(means[0] < 950, "facade.gd: a house on Low stays under 950 vertices (%d)" % means[0])
check(means[1] < 2100, "facade.gd: a house on Medium stays under 2100 vertices (%d)" % means[1])
check(means[2] < 3200, "facade.gd: a house on High stays under 3200 vertices (%d)" % means[2])
check(means[0] < means[1] < means[2], "facade.gd: each level of detail adds to the one below")

# Two houses of one height, side by side on one street line, as the city builds them. Nothing of one may lie
# in the plane of the other: cornices that reached 12 cm past the shared wall flickered in the two trim colours.
for detail in (0, 1, 2):
    overlaps = 0
    report = []
    for roof_a in (0, 1, 2):
        for roof_b in (0, 1, 2):
            for side in range(4):
                a = random_lot(rng, detail, side, roof_a)
                b = random_lot(rng, detail, side, roof_b)
                b["floors"] = a["floors"]
                places = b["floors"] * b["bays"]
                b["flowers"] = (b["flowers"] * 2)[:places]
                b["balconies"] = (b["balconies"] * 2)[:places]
                b["edge"] = a["edge"] + a["t"] * ((a["w"] + b["w"]) * 0.5)
                a["trim"], b["trim"] = Color("#F4EBDD"), Color("#493222")
                a["open_hi"] = b["open_lo"] = False          # the wall they share faces no street
                ga, gb = Geo.new(), Geo.new()
                Facade.house(ga, Geo.new(), Geo.new(), a)
                Facade.house(gb, Geo.new(), Geo.new(), b)
                overlaps += coplanar_overlaps([ga, gb], report, a, None, (a["edge"] + a["t"] * (a["w"] * 0.5), a["t"]))
    check(overlaps == 0, "facade.gd detail %d: two neighbours share no plane where they meet (%d pairs do)%s" % (
        detail, overlaps, "".join("\n      %s and %s" % (r[1], r[2]) for r in report[:3])))

# A corner house and the first house round the corner: the side wall of the one and the street wall of the other
# are in one plane, and the cornices must not meet in it.
for detail in (0, 1, 2):
    overlaps = 0
    report = []
    for roof_a in (0, 1, 2):
        for roof_b in (0, 1, 2):
            for end in (-1.0, 1.0):
                a = random_lot(rng, detail, 0, roof_a)
                b = random_lot(rng, detail, 2 if end > 0 else 3, roof_b)
                b["floors"] = a["floors"]
                places = b["floors"] * b["bays"]
                b["flowers"] = (b["flowers"] * 2)[:places]
                b["balconies"] = (b["balconies"] * 2)[:places]
                back = a["edge"] - a["n"] * a["depth"] + a["t"] * (end * a["w"] * 0.5)
                b["edge"] = back - a["n"] * (b["w"] * 0.5)
                a["trim"], b["trim"] = Color("#F4EBDD"), Color("#493222")
                a["open_lo"], a["open_hi"] = end < 0, end > 0
                b["open_lo"] = b["open_hi"] = False
                ga, gb = Geo.new(), Geo.new()
                Facade.house(ga, Geo.new(), Geo.new(), a)
                Facade.house(gb, Geo.new(), Geo.new(), b)
                overlaps += coplanar_overlaps([ga, gb], report, b, None, (back, a["n"]))
    check(overlaps == 0, "facade.gd detail %d: a corner house shares no plane with the next house on the side street (%d pairs do)%s" % (
        detail, overlaps, "".join("\n      %s and %s" % (r[1], r[2]) for r in report[:3])))

# The same lot gives the same house every time (the city is rebuilt when the graphics level changes)
p = random_lot(random.Random(3), 2, 0)
counts = []
for again in range(2):
    g, panes, glass = Geo.new(), Geo.new(), Geo.new()
    Facade.house(g, panes, glass, p)
    counts.append((len(g.verts), len(panes.verts), len(glass.verts), round(sum(q.y for q in g.verts), 3)))
check(counts[0] == counts[1], "facade.gd: the same lot builds the same house twice")

# ---------------------------------------------------------------- cottage.gd (the old town's houses)
Cottage = gd2py.load("res://scripts/world/cottage.gd")
for detail in (0, 1):
    bad = {}
    overlaps = 0
    sizes = []
    for style in ("gable", "tall", "flat", "tower"):
        for w, d in ((9.0, 7.0), (6.0, 8.0), (5.0, 5.0), (12.0, 6.0)):
            g, panes = Geo.new(), Geo.new()
            Cottage.details(g, panes, {"w": w, "d": d, "h": 6.8 if style == "tall" else 4.2, "style": style, "wall": Color("#B5403A"),
                                       "trim": Color("#FAFAF5"), "roof": Color("#3B3B44"), "door": Color("#2F4F3E"),
                                       "seed": int(w * 100 + d), "detail": detail})
            for name, geo in (("walls", g), ("panes", panes)):
                for k, c in mesh_problems(geo).items():
                    bad["%s: %s" % (name, k)] = bad.get("%s: %s" % (name, k), 0) + c
            overlaps += coplanar_overlaps([g], None, None, 0.0) + coplanar_overlaps([panes])
            sizes.append(len(g.verts) + len(panes.verts))
            v, _, _ = arrays(g)
            top = 4.2 + 2.2 + 1.6 if style != "tall" else 6.8 + 2.2 + 1.6
            if np.abs(v[:, 0]).max() > w * 0.5 + 0.9 or np.abs(v[:, 2]).max() > d * 0.5 + 0.9 or v[:, 1].min() < -0.001 or v[:, 1].max() > top:
                bad["outside its plot"] = bad.get("outside its plot", 0) + 1
    check(bad == {}, "cottage.gd detail %d: every triangle of 16 houses is sound and inside its plot: %s" % (detail, bad))
    check(overlaps == 0, "cottage.gd detail %d: no two faces lie on top of each other in one plane (%d pairs do)" % (detail, overlaps))
    check(max(sizes) < (2600 if detail else 900), "cottage.gd detail %d: a house's details stay small (largest %d vertices)" % (detail, max(sizes)))

# ---------------------------------------------------------------- human_mesh.gd and body_plan.gd
EXTRA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "test_body.py")
if os.path.exists(EXTRA):
    env = {"check": check, "gd2py": gd2py, "np": np, "__file__": EXTRA}
    exec(compile(open(EXTRA, encoding="utf-8").read(), EXTRA, "exec"), env)

print("")
print("%d checks, %d failed" % (checked, len(failures)))
sys.exit(1 if failures else 0)
