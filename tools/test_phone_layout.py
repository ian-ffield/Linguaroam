#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA cycle 8: phone layout at narrow and standard window sizes. Run: python3 tools/test_phone_layout.py

This is GEOMETRY, computed from the same formulas as scripts/ui/phone.gd (and checked against that file's text).
It is not a render. Godot is not installed in the QA environment, so nothing here shows what the screen looks like.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHONE = open(os.path.join(ROOT, "scripts", "ui", "phone.gd"), encoding="utf-8").read()
MINIMAP = open(os.path.join(ROOT, "scripts", "ui", "minimap.gd"), encoding="utf-8").read()

BASE_W, BASE_H = 1280.0, 800.0          # project window/size/viewport_width and height
PHONE_W, PHONE_H = 300.0, 560.0         # phone.gd W and H
PORTRAIT_SCALE, PORTRAIT_ASPECT = 2.0, 0.75
MINIMAP_SIZE = float(re.search(r"var SIZE := ([\d.]+)", MINIMAP).group(1))  # 204

FAILS, COUNT = [], [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
        print("FAIL %s  -- %s" % (name, detail))


def visible_rect(win_w, win_h):
    """stretch canvas_items + aspect expand: the width or height grows to the window's aspect; the base is kept."""
    a = win_w / win_h
    if a < BASE_W / BASE_H:
        return BASE_W, BASE_W / a
    return BASE_H * a, BASE_H


def hud_scale(rect_w, rect_h):
    return PORTRAIT_SCALE if rect_w < rect_h * PORTRAIT_ASPECT else 1.0


def old_layout(sx, sy):
    """The layout before QA cycle 8 (for the landscape regression)."""
    return {
        "frame_open": (sx - PHONE_W - 14.0, sy - PHONE_H - 44.0),
        "tabs": [(sx - 164.0, sy - 76.0), (sx - 324.0, sy - 76.0), (sx - 484.0, sy - 76.0)],
    }


def new_layout(sx, sy, k):
    tab_top = sy - 76.0 - 34.0 * (k - 1.0)
    return {
        "frame_open": (sx - PHONE_W * k - 14.0, sy - PHONE_H * k - 44.0),
        "frame_size": (PHONE_W * k, PHONE_H * k),
        "tabs": [(sx - 14.0 - 160.0 * i * k - 150.0 * k, tab_top) for i in range(3)],
        "tab_size": (150.0 * k, 34.0 * k),
    }


# --- The source must say what this file models --------------------------------------------------------
check("source: phone.gd has PORTRAIT_SCALE := 2.0", "const PORTRAIT_SCALE := 2.0" in PHONE)
check("source: phone.gd has PORTRAIT_ASPECT := 0.75", "const PORTRAIT_ASPECT := 0.75" in PHONE)
check("source: the frame scale is set every frame", "_frame.scale = Vector2(k, k)" in PHONE)
check("source: the tabs use the same factor", "tab.scale = Vector2(k, k)" in PHONE)
check("source: the tab spacing is 160 per tab, scaled",
      "screen.x - 14.0 - 160.0 * i * k - 150.0 * k" in PHONE)
check("source: the frame's target uses the factor", "var y := screen.y - H * k - 44.0" in PHONE)

# --- Landscape: 800 and 1024 wide windows, and the base size, must be unchanged -----------------------
for win_w, win_h in ((1280, 800), (1024, 640), (800, 528), (800, 600), (1920, 1080)):
    rw, rh = visible_rect(win_w, win_h)
    k = hud_scale(rw, rh)
    check("landscape %dx%d uses factor 1.0" % (win_w, win_h), k == 1.0, "k=%s" % k)
    old = old_layout(rw, rh)
    new = new_layout(rw, rh, k)
    check("landscape %dx%d: phone position unchanged" % (win_w, win_h),
          new["frame_open"] == old["frame_open"], "old=%s new=%s" % (old["frame_open"], new["frame_open"]))
    check("landscape %dx%d: tab positions unchanged" % (win_w, win_h), new["tabs"] == old["tabs"],
          "old=%s new=%s" % (old["tabs"], new["tabs"]))

# --- Portrait: phones at 375 and 390 wide: on screen, no collisions, readable text -------------------------
for win_w, win_h in ((375, 812), (390, 844), (360, 740)):
    rw, rh = visible_rect(win_w, win_h)
    k = hud_scale(rw, rh)
    check("portrait %dx%d uses the portrait factor" % (win_w, win_h), k == PORTRAIT_SCALE, "k=%s" % k)
    lay = new_layout(rw, rh, k)
    fx, fy = lay["frame_open"]
    fw, fh = lay["frame_size"]
    check("portrait %dx%d: phone is on screen when open" % (win_w, win_h),
          fx >= 0 and fy >= 0 and fx + fw <= rw and fy + fh <= rh,
          "frame=(%.0f,%.0f) size=(%.0f,%.0f) screen=(%.0f,%.0f)" % (fx, fy, fw, fh, rw, rh))
    mm_right = 14.0 + MINIMAP_SIZE
    check("portrait %dx%d: phone does not cover the minimap" % (win_w, win_h), fx > mm_right,
          "phone left %.0f, minimap right %.0f" % (fx, mm_right))
    tw, th = lay["tab_size"]
    for i, (tx, ty) in enumerate(lay["tabs"]):
        check("portrait %dx%d: tab %d is on screen" % (win_w, win_h, i),
              tx >= 0 and ty >= 0 and tx + tw <= rw and ty + th <= rh, "tab=(%.0f,%.0f)" % (tx, ty))
    xs = sorted(x for x, _ in lay["tabs"])
    check("portrait %dx%d: tabs do not overlap" % (win_w, win_h),
          all(b - a >= tw for a, b in zip(xs, xs[1:])), str(xs))
    # Readability: the phone's smallest label, in CSS pixels, before and after.
    css_per_unit = win_w / rw
    px = sorted(int(m) for m in re.findall(r"_label\([^\n]*?, (\d+), ", PHONE))
    smallest = px[0] if px else 12
    before, after = smallest * css_per_unit, smallest * k * css_per_unit
    check("portrait %dx%d: phone text is at least %.1fx larger than before" % (win_w, win_h, PORTRAIT_SCALE),
          after >= before * PORTRAIT_SCALE - 1e-9, "before %.1f css px, after %.1f" % (before, after))
    print("portrait %dx%d: phone frame %.0fx%.0f css px; smallest phone label %d units = %.1f -> %.1f css px"
          % (win_w, win_h, fw * css_per_unit, fh * css_per_unit, smallest, before, after))

print("Checks: %d, failed: %d" % (COUNT[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
