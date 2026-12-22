#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws the game's characters with the game's own body plan, without Godot.

Usage:  python3 tools/preview/preview_character.py [out_dir] [quality 0-1]

It runs scripts/world/body_plan.gd and human_mesh.gd through gd2py, puts the parts
together the way cute_character.gd does (arms and legs on their hinges, standing at
rest), and renders a line-up of looks from the front, from the side and close up.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gd2py
import raster
from gd2py import Color, Vector3

LOOKS = [
    {"name": "average", "skin": "#F2C9A0", "hair": "#5B3A29", "shirt": "#5DADE2", "pants": "#4a5a78", "eyes": "#3B6FA0", "hair_style": "short", "build": "average", "mood": "kind"},
    {"name": "dress", "skin": "#E3AE88", "hair": "#2A2A2A", "shirt": "#E58FA0", "eyes": "#5B3A29", "hair_style": "long", "outfit": "dress", "lashes": True, "build": "average", "mood": "chatty"},
    {"name": "round", "skin": "#FBE0CF", "hair": "#C8C8C8", "shirt": "#8FC28A", "pants": "#5B4A3A", "eyes": "#2b2233", "hair_style": "bald", "build": "round", "mood": "grumpy"},
    {"name": "muscular", "skin": "#A0663D", "hair": "#1F1A17", "shirt": "#F0A04B", "pants": "#33384A", "eyes": "#2b2233", "hair_style": "curly", "build": "muscular", "mood": "kind"},
    {"name": "slim", "skin": "#F3CDB0", "hair": "#D9A441", "shirt": "#C77DDB", "pants": "#3D5A80", "eyes": "#4C9F70", "hair_style": "ponytail", "lashes": True, "build": "slim", "mood": "shy"},
    {"name": "bun", "skin": "#6B4128", "hair": "#B5562B", "shirt": "#E8C66A", "pants": "#444444", "eyes": "#2b2233", "hair_style": "bun", "lashes": True, "build": "average", "mood": "kind", "height": 0.92},
]


def colour_of(part, look):
    key = part["col"]
    defaults = {"skin": "#F2C9A0", "hair": "#5B3A29", "shirt": "#5DADE2", "eyes": "#2b2233", "pants": "#4a5a78", "shoe": "#4a3b35", "hat": "#2F7D4F"}
    if key == "lip" or key == "blush":
        skin = Color(look.get("skin", defaults["skin"]))
        strong = bool(look.get("lashes", False))
        col = skin.lerp(Color("#C2566A"), (0.62 if strong else 0.42) if key == "lip" else 0.3)
    else:
        col = Color(key) if key.startswith("#") else Color(look.get(key, defaults[key]))
    tone = part["tone"]
    if tone > 0.0:
        col = col.darkened(tone)
    elif tone < 0.0:
        col = col.lightened(-tone)
    return col


def mesh_of(Human, part):
    a = part["a"]
    shape = part["shape"]
    if shape == "ellipsoid":
        return Human.ellipsoid(Vector3(a[0], a[1], a[2]), int(a[3]), int(a[4]), a[5], a[6])
    if shape == "tube":
        return Human.tube(a[0], int(a[1]))
    if shape == "tapered":
        return Human.tapered(a[0], a[1], a[2], a[3], int(a[4]))
    if shape == "box":
        return Human.box(Vector3(a[0], a[1], a[2]))
    raise ValueError(shape)


def add_character(sc, look, at, quality=1, arm_swing=0.0, turn=0.0):
    """Adds one character to the scene, standing at `at` (x, z). Returns its part and vertex counts."""
    Human = gd2py.load("res://scripts/world/human_mesh.gd")
    Plan = gd2py.load("res://scripts/world/body_plan.gd")
    piv = Plan.pivots(look)
    h = max(0.8, min(1.2, float(look.get("height", 1.0))))
    root = raster.translate(at[0], 0.0, at[1]) @ raster.rot_y(turn) @ raster.scale(h, h, h)
    groups = {"body": np.eye(4)}
    for side, sign in (("l", -1.0), ("r", 1.0)):
        a = piv["arm_" + side]
        groups["arm_" + side] = raster.translate(a.x, a.y, a.z) @ raster.euler_yxz(arm_swing * sign, 0.0, Plan.ARM_REST * sign)
        e = piv["elbow_" + side]
        groups["fore_" + side] = groups["arm_" + side] @ raster.translate(e.x, e.y, e.z)
        l = piv["leg_" + side]
        groups["leg_" + side] = raster.translate(l.x, l.y, l.z) @ raster.euler_yxz(-arm_swing * sign * 0.8, 0.0, 0.0)
        k = piv["knee_" + side]
        groups["knee_" + side] = groups["leg_" + side] @ raster.translate(k.x, k.y, k.z)
    verts = 0
    plan = Plan.parts(look, quality)
    for part in plan:
        mesh = mesh_of(Human, part)
        pos, rot, scl = part["pos"], part["rot"], part["scale"]
        local = raster.translate(pos.x, pos.y, pos.z) @ raster.euler_yxz(rot.x, rot.y, rot.z) @ raster.scale(scl.x, scl.y, scl.z)
        sc.add_mesh(mesh, colour_of(part, look), root @ groups[part["group"]] @ local, unshaded=part["flat"])
        verts += len(mesh.surfaces[0][0])
    return len(plan), verts


def ground(sc, width):
    Geo = gd2py.load("res://scripts/world/geo.gd")
    g = Geo.new()
    g.box(Vector3(0, -0.05, 0), Vector3(width, 0.1, 6), Color("#D6D0C2"))
    sc.add_geo(g)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/preview"
    quality = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    os.makedirs(out, exist_ok=True)
    sc = raster.Scene()
    ground(sc, 12)
    for k, look in enumerate(LOOKS):
        parts, verts = add_character(sc, look, ((k - 2.5) * 1.0, 0.0), quality)
        print("%-9s %3d parts, %5d vertices" % (look["name"], parts, verts))
    views = {
        "lineup": ((0.0, 1.25, -5.4), (0.0, 0.92, 0.0), 40.0, (1200, 520)),
        "side": ((-6.5, 1.3, -1.8), (0.0, 0.95, 0.0), 34.0, (1200, 520)),
        "back": ((1.2, 1.5, 5.2), (0.0, 0.95, 0.0), 40.0, (1200, 520)),
    }
    for name, (eye, target, fov, size) in views.items():
        img = raster.render(sc, eye, target, fov=fov, width=size[0], height=size[1], sun=(-0.35, 0.75, -0.55), show_back=True)
        path = os.path.join(out, "people_q%d_%s.png" % (quality, name))
        img.save(path)
        print("wrote " + path)
    # Faces, close up: every look from the front, and from behind over the shoulder, in one sheet
    from PIL import Image
    sheet = Image.new("RGB", (len(LOOKS) * 300, 600), "white")
    for k, look in enumerate(LOOKS):
        x = (k - 2.5) * 1.0
        hh = float(look.get("height", 1.0))
        front = raster.render(sc, (x - 0.22, 1.66 * hh, -0.95), (x, 1.61 * hh, 0.0), fov=30.0, width=300, height=300, sun=(-0.35, 0.75, -0.55), show_back=False)
        back = raster.render(sc, (x + 0.45, 1.72 * hh, 0.8), (x, 1.6 * hh, 0.0), fov=32.0, width=300, height=300, sun=(-0.35, 0.75, -0.55), show_back=False)
        sheet.paste(front, (k * 300, 0))
        sheet.paste(back, (k * 300, 300))
    path = os.path.join(out, "people_q%d_faces.png" % quality)
    sheet.save(path)
    print("wrote " + path)


if __name__ == "__main__":
    main()
