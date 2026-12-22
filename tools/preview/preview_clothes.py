#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws the clothes shop as seen from the front door (0.9.56): every box that interior.gd
builds for it, in its own colour, from the same run that tools/check_rooms.py makes.

Usage:  python3 tools/preview/preview_clothes.py [OUT.png]     (needs Pillow)
Default output: clothes_shop_front.png in the current folder.
"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import check_rooms as cr  # noqa: E402  (tools/check_rooms.py: the Python run of interior.gd)
from PIL import Image, ImageDraw  # noqa: E402

PX = 60                       # pixels per metre
X_MIN, X_MAX = -6.5, 6.5
Y_MAX = 2.6


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "clothes_shop_front.png"
    env = cr.load_rooms()
    del cr.ALL_BOXES[:]
    del cr.ALL_QUADS[:]
    info = env["build"](cr.Node3D(), "shop", "Skylt", "Sign (an explanation)", 7, "clothes", [], False,
                        cr.products_for_service("clothes"))
    d = info["depth"]
    width_px = int((X_MAX - X_MIN) * PX)
    height_px = int(Y_MAX * PX) + 20
    img = Image.new("RGB", (width_px, height_px), (235, 232, 224))
    draw = ImageDraw.Draw(img)
    # the floor line
    draw.line([(0, height_px - 20), (width_px, height_px - 20)], fill=(150, 130, 100), width=2)
    # from the back wall forward: the far boxes first, so the near ones cover them
    # the room's shell (the floor and the walls, which are wide or deep) would cover the goods, so it is left out
    boxes = [b for b in cr.ALL_BOXES if b[1].x <= 8.0 and b[1].z <= 2.5 and b[1].y <= 3.0]
    boxes.sort(key=lambda b: b[0].z)
    for center, size, col, _solid in boxes:
        x0 = (center.x - size.x * 0.5 - X_MIN) * PX
        x1 = (center.x + size.x * 0.5 - X_MIN) * PX
        top = height_px - 20 - (center.y + size.y * 0.5) * PX      # image rows grow downwards
        bottom = height_px - 20 - (center.y - size.y * 0.5) * PX
        rgb = col.rgb if hasattr(col, "rgb") else (120, 120, 120)
        draw.rectangle([min(x0, x1), min(top, bottom), max(x0 + 1, x1), max(top + 1, bottom)], fill=tuple(rgb))
    img.save(out)
    print("wrote %s: %d boxes, room depth %.0f m" % (out, len(boxes), d))


if __name__ == "__main__":
    sys.exit(main())
