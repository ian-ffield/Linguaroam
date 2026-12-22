#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws a street of city houses with the game's own facade code, without Godot.

Usage:  python3 tools/preview/preview_city.py [out_dir] [detail 0-2] [seed]

It runs scripts/world/geo.gd and scripts/world/facade.gd through gd2py and renders the
result with raster.py: one picture from the pavement, one from above, one close up.
The shop signs and the people are not drawn (they are made elsewhere in the game).
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gd2py
import raster
from gd2py import Color, Vector3

FACADES = ["#F6E7CB", "#F2D49B", "#EFD0A8", "#E9E2D0", "#EFA98A", "#D9957E", "#CFE3BE", "#F6DC7A", "#8C3A2B"]
FACADES_INNER = ["#F6E7CB", "#F2D49B", "#EFD0A8", "#E9E2D0", "#F7F3EA"]
AWNINGS = ["#E4572E", "#F3A712", "#4C9F70", "#3C7DBE", "#F7F3E8"]
KERB = Color("#D6D0C2")
ASPHALT = Color("#4A4D55")


def lot_params(rng, Facade, edge, n, t, w, depth, inner, detail, open_lo=False, open_hi=False, kind=None):
    """The same choices city.gd makes for a lot (_lot), with Python's random numbers."""
    floors = rng.randint(4, 6) if inner else rng.randint(3, 4)
    palette = FACADES_INNER if inner else FACADES
    facade = Color(rng.choice(palette))
    stoop = w >= 3.4 and rng.random() < 0.35
    r = rng.random()
    if kind is None:
        kind = "shop" if r < 0.45 else ("cafe" if r < 0.7 else "home")
    bays = max(2, int(w / 3.4))
    bay_w = w / bays
    flowers, balconies = [], []
    for f in range(floors):
        for b in range(bays):
            tpos = -w * 0.5 + (b + 0.5) * bay_w
            if f == 0 and abs(tpos) < 1.3:
                flowers.append(-2)
                balconies.append(False)
                continue
            flowers.append(rng.randrange(4) if rng.random() < 0.3 else -1)
            balconies.append(f >= 1 and rng.random() < 0.12)
    seed = rng.randrange(100000)
    return {"edge": edge, "n": n, "t": t, "w": w, "depth": depth, "floors": floors, "bays": bays,
            "facade": facade, "base": Facade.base_colour(facade, seed), "kind": kind, "stoop": stoop,
            "awning": Color(rng.choice(AWNINGS)), "seed": seed, "detail": detail, "inner": inner,
            "trim": Facade.trim_colour(seed), "roof": Facade.roof_kind(seed, inner),
            "flowers": flowers, "balconies": balconies, "open_lo": open_lo, "open_hi": open_hi}


def build_street(detail, seed, inner=False):
    Geo = gd2py.load("res://scripts/world/geo.gd")
    Facade = gd2py.load("res://scripts/world/facade.gd")
    rng = random.Random(seed)
    g, panes, glass = Geo.new(), Geo.new(), Geo.new()
    # A street along x: road 10 m wide, pavements 3 m, houses from z = +8 and z = -8
    g.box(Vector3(0, -0.5, 0), Vector3(90, 1.0, 60), Color("#86C46B"))
    g.box(Vector3(0, 0.03, 0), Vector3(90, 0.06, 10), ASPHALT)
    for side in (-1.0, 1.0):
        g.box(Vector3(0, 0.06, side * 6.5), Vector3(90, 0.12, 3), KERB)
        n = Vector3(0, 0, -side)
        t = Vector3(1, 0, 0)
        x = -34.0
        depth = rng.uniform(10.0, 13.0)
        first = True
        while x < 34.0 - 4.0:
            w = rng.uniform(8.0, 12.5)
            if 34.0 - x - w < 7.0:
                w = 34.0 - x
            last = x + w >= 34.0 - 0.01
            edge = Vector3(x + w * 0.5, 0, side * 8.0)
            p = lot_params(rng, Facade, edge, n, t, w, depth, inner, detail, open_lo=first, open_hi=last)
            Facade.house(g, panes, glass, p)
            x += w
            first = False
    return g, panes, glass


def scene_of(g, panes, glass):
    sc = raster.Scene()
    sc.add_geo(g)
    sc.add_geo(panes, emission=0.0)
    sc.add_geo(glass, two_sided=True, alpha=0.3)
    return sc


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/preview"
    detail = int(sys.argv[2]) if len(sys.argv) > 2 else 2
    seed = int(sys.argv[3]) if len(sys.argv) > 3 else 5
    inner = len(sys.argv) > 4 and sys.argv[4] == "inner"
    os.makedirs(out, exist_ok=True)
    g, panes, glass = build_street(detail, seed, inner)
    sc = scene_of(g, panes, glass)
    print("detail %d: %d triangles (%d wall vertices, %d pane vertices)" % (detail, sc.triangle_count(), len(g.verts), len(panes.verts)))
    views = {
        "street": ((-14.0, 2.6, 2.5), (6.0, 5.0, -8.0), 62.0),
        "above": ((-30.0, 26.0, 30.0), (0.0, 4.0, -6.0), 50.0),
        "close": ((-3.0, 1.9, 3.2), (3.0, 3.4, -8.0), 60.0),
    }
    for name, (eye, target, fov) in views.items():
        img = raster.render(sc, eye, target, fov=fov, width=960, height=600, show_back=True)
        path = os.path.join(out, "city_d%d_%s.png" % (detail, name))
        img.save(path)
        print("wrote " + path)


if __name__ == "__main__":
    main()
