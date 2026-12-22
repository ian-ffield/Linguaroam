#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA cycle 9: WCAG 2.x contrast of the text the game draws. Run: python3 tools/test_contrast.py

The colours are read from the source files, so the test measures what the game sets. Normal text needs 4.5:1
(WCAG 1.4.3). Every text colour here is treated as normal text, which is the stricter reading. Nothing is rendered:
the figures are the declared colours, and the blending that the source applies is shown where it matters.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FAILS, COUNT = [], [0]
NEED = 4.5


def read(rel):
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def lin(c):
    return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4


def lum(rgb):
    r, g, b = (lin(x) for x in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(a, b):
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def check(name, fg, bg, need=NEED):
    COUNT[0] += 1
    r = ratio(fg, bg)
    if r < need:
        FAILS.append(name)
        print("FAIL %s: %.2f:1 (needs %.1f)" % (name, r, need))
    return r


WHITE = (1.0, 1.0, 1.0)

# --- The window theme (scripts/ui/ui_theme.gd) ----------------------------------------------------
theme = read("scripts/ui/ui_theme.gd")
col = {m.group(1): m.group(2) for m in re.finditer(r'^const (\w+) := Color\("(#[0-9A-Fa-f]{6})"\)', theme, re.M)}
# The pairs the game draws: window text sits on PANEL (ui_window.gd, WindowChrome is ui_theme.gd), and the loading
# screen is BG (main.gd). GOOD is never drawn on BG, so it is not checked there.
for text in ("TEXT", "MUTED", "WARN", "ACCENT", "GOOD"):
    check("theme %s on PANEL" % text, hexc(col[text]), hexc(col["PANEL"]))
for text in ("TEXT", "MUTED"):
    check("theme %s on BG (loading screen)" % text, hexc(col[text]), hexc(col["BG"]))
check("theme TEXT on tooltip TIP", hexc(col["TEXT"]), hexc(col["TIP"]))
check("theme MUTED on tooltip TIP", hexc(col["MUTED"]), hexc(col["TIP"]))

# --- The phone (scripts/ui/phone.gd) --------------------------------------------------------------
phone = read("scripts/ui/phone.gd")
screen = re.search(r'scr\.bg_color = Color\("(#[0-9A-Fa-f]{6})"\)', phone).group(1)
badge = re.search(r'bsb\.bg_color = Color\("(#[0-9A-Fa-f]{6})"\)', phone).group(1)
check("phone: the white unread count on its red badge (13 px, normal text)", WHITE, hexc(badge))
for c, label in (("#DDE6F3", "date and carrier"), ("#C9D6EA", "app names in English")):
    check("phone: %s on the screen" % label, hexc(c), hexc(screen))
check("phone: white app names on the screen", WHITE, hexc(screen))

# --- City: shop boards and their ink (scripts/world/city.gd) --------------------------------------
city = read("scripts/world/city.gd")
boards = re.findall(r'"(#[0-9A-Fa-f]{6})"', re.search(r"const SIGN_BOARDS := \[(.*?)\]", city, re.S).group(1))
LIGHT_INK, DARK_INK = hexc("#FFFDF5"), hexc("#2B2B2B")
for b in boards:
    rgb = hexc(b)
    # The rule the three sign builders use: a board darker than half luminance (Godot's get_luminance) takes light ink.
    gl = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]
    ink = LIGHT_INK if gl < 0.5 else DARK_INK
    check("city: the sign ink on board %s" % b, ink, rgb)
brand_fuel, brand_charge = re.search(
    r'var brand := Color\("(#[0-9A-Fa-f]{6})"\) if fuel else Color\("(#[0-9A-Fa-f]{6})"\)', city).groups()
check("city: the fuel station sign (white on brand)", WHITE, hexc(brand_fuel))
check("city: the charging station sign (white on brand)", WHITE, hexc(brand_charge))

# --- Interior signs and plates (scripts/world/interior.gd) ----------------------------------------
interior = read("scripts/world/interior.gd")
block = interior[interior.index("const PLATES"):]
block = block[:block.index("\n\n")]
pairs = re.findall(r'"(\w+)": \[Color\("(#[0-9A-Fa-f]{6})"\), Color\("(#[0-9A-Fa-f]{6})"\)\]', block)
COUNT[0] += 0
if len(pairs) != 18:
    FAILS.append("interior: found %d plate pairs, expected 18" % len(pairs))
    print("FAIL interior: found %d plate pairs, expected 18" % len(pairs))
for key, bg, fg in pairs:
    check("interior: plate '%s' letters" % key, hexc(fg), hexc(bg))

# --- Statue plaques and gold lettering (scripts/world/city.gd) ------------------------------------
brass = re.search(r'const BRASS := Color\("(#[0-9A-Fa-f]{6})"\)', city).group(1)
gold = re.search(r'const GOLD_LEAF := Color\("(#[0-9A-Fa-f]{6})"\)', city).group(1)
sdark = re.search(r'const SIGN_DARK := Color\("(#[0-9A-Fa-f]{6})"\)', city).group(1)
check("city: statue plaque letters on brass", hexc("#2B2118"), hexc(brass))
check("city: gold lettering on the dark fascia", hexc(gold), hexc(sdark))

# --- Item lists: My words and the classroom topics (ui_theme.gd, ItemList) -----------------------
# Cycle 10 (C-05): the list had no theme entries, so its text was engine-default grey on a dark grey row (1.25:1).
# The text and selection colours must be set by the theme, and each must pass on the field it sits on.
item_fg = re.search(r'set_color\(c, "ItemList", (\w+)\)', theme)
item_bg = re.search(r'set_stylebox\("panel", "ItemList", box\((\w+),', theme)
item_sel = re.search(r'set_stylebox\("selected", "ItemList", box\((\w+),', theme)
if not (item_fg and item_bg and item_sel):
    FAILS.append("ItemList: the theme does not set its text and field colours")
    print("FAIL ItemList: the theme does not set its text and field colours")
else:
    check("theme ItemList text on its field", hexc(col[item_fg.group(1)]), hexc(col[item_bg.group(1)]))
    check("theme ItemList text on the selected row", hexc(col[item_fg.group(1)]), hexc(col[item_sel.group(1)]))

print("Checks: %d, failed: %d" % (COUNT[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
