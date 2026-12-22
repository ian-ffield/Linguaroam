#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws old-town houses with the game's own code (scripts/world/cottage.gd), without Godot.

Usage:  python3 tools/preview/preview_town.py [out_dir] [detail 0-1]

The plank walls and corner boards are made by world.gd in the game; here they are plain
boxes in the wall's colour. The signs and awnings are not drawn.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gd2py
import raster
from gd2py import Color, Vector3

HOUSES = [
    {"w": 9.0, "d": 7.0, "style": "gable", "wall": "#B5403A", "roof": "#3B3B44", "door": "#2F4F3E", "at": (-13.0, 0.0)},
    {"w": 7.0, "d": 6.0, "style": "tall", "wall": "#E9C46A", "roof": "#7A3B2E", "door": "#27425E", "at": (-2.5, 0.0)},
    {"w": 6.0, "d": 8.0, "style": "gable", "wall": "#6E8FA8", "roof": "#3B3B44", "door": "#7A2E2E", "at": (7.0, 0.0)},
    {"w": 8.0, "d": 6.0, "style": "flat", "wall": "#E8E2D4", "roof": "#3B3B44", "door": "#5A3E2B", "at": (16.5, 0.0)},
]


def build(detail):
    Geo = gd2py.load("res://scripts/world/geo.gd")
    Cottage = gd2py.load("res://scripts/world/cottage.gd")
    sc = raster.Scene()
    ground = Geo.new()
    ground.box(Vector3(0, -0.5, 0), Vector3(70, 1.0, 50), Color("#86C46B"))
    sc.add_geo(ground)
    total = 0
    for k, hs in enumerate(HOUSES):
        w, d = hs["w"], hs["d"]
        h = 6.8 if hs["style"] == "tall" else 4.2
        wall = Color(hs["wall"])
        trim = Color("#FAFAF5")
        g, panes = Geo.new(), Geo.new()
        g.box(Vector3(0, h / 2, 0), Vector3(w, h, d), wall)
        if hs["style"] != "flat":
            for sx in (-1, 1):
                for sz in (-1, 1):
                    g.box(Vector3(sx * w / 2, h / 2, sz * d / 2), Vector3(0.3, h, 0.3), trim)
        else:
            g.box(Vector3(0, h + 0.1, 0), Vector3(w + 0.3, 0.2, d + 0.3), Color("#6E6E72"))
        before = len(g.verts)
        Cottage.details(g, panes, {"w": w, "d": d, "h": h, "style": hs["style"], "wall": wall, "trim": trim,
                                   "roof": Color(hs["roof"]), "door": Color(hs["door"]), "seed": 17 + k * 131, "detail": detail})
        total += len(g.verts) - before + len(panes.verts)
        x = raster.translate(hs["at"][0], 0.0, hs["at"][1])
        sc.add_geo(g, x)
        sc.add_geo(panes, x)
    return sc, total // len(HOUSES)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/preview"
    detail = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    os.makedirs(out, exist_ok=True)
    sc, per_house = build(detail)
    print("detail %d: about %d vertices of detail per house" % (detail, per_house))
    views = {"front": ((-2.0, 3.2, 21.0), (2.0, 3.0, 0.0), 52.0), "corner": ((-25.0, 7.5, 13.0), (-6.0, 3.0, 0.0), 45.0),
             "back": ((24.0, 9.0, -17.0), (4.0, 3.0, 0.0), 48.0)}
    for name, (eye, target, fov) in views.items():
        img = raster.render(sc, eye, target, fov=fov, width=1100, height=560, show_back=True)
        path = os.path.join(out, "town_d%d_%s.png" % (detail, name))
        img.save(path)
        print("wrote " + path)


if __name__ == "__main__":
    main()
