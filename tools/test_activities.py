#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Static wiring checks for the 0.9.76 calendar and activities, without Godot.

Usage:  python3 tools/test_activities.py

Godot is not available in the build sandbox, so this checks what can be checked from the text: every name the new
code uses from another script is defined there, every res:// path exists, the fishing spot and race start in
world.gd match their rules, the hooks in main.gd and world.gd are present, brackets balance, and the GDScript files
are indented with tabs. It does not run the game: start-up and runtime errors still need a Godot run.

Exit code 0 = all good, 1 = a check failed.
"""
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rules_loader as rl

ROOT = rl.ROOT
failures = []
checked = 0


def check(ok: bool, what: str) -> None:
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL  " + what)


def read(rel: str) -> str:
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()


def members(src: str) -> set:
    """Names a GDScript file defines: functions, variables, constants and signals."""
    return set(re.findall(r"^\s*(?:static\s+)?(?:func|var|const|signal)\s+(\w+)", src, re.M))


def strip_code(src: str) -> str:
    """The source without comments and string contents, so brackets and names inside text are not counted."""
    out = []
    i = 0
    n = len(src)
    while i < n:
        c = src[i]
        if c == "#":
            while i < n and src[i] != "\n":
                i += 1
            continue
        if c in "\"'":
            q = c
            out.append(q)
            i += 1
            while i < n and src[i] != q and src[i] != "\n":
                if src[i] == "\\":
                    i += 1
                i += 1
            out.append(q)
            i += 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


TOUCHED = [
    "scripts/autoload/progress.gd",
    "scripts/world/world.gd",
    "scripts/main.gd",
    "scripts/ui/goals_window.gd",
    "scripts/ui/fishing_window.gd",
    "scripts/ui/race_runner.gd",
    "scripts/ui/calendar_text.gd",
    "scripts/core/calendar.gd",
    "scripts/core/fishing.gd",
    "scripts/core/race.gd",
    "scripts/ui/conversation_panel.gd",
    "scripts/core/answer_checker.gd",
    "scripts/core/text_util.gd",
    "scripts/core/dialogue.gd",
    "scripts/ui/phone.gd",
    "scripts/ui/inventory_window.gd",
]

SRC = {rel: read(rel) for rel in TOUCHED}
SRC["scripts/autoload/life.gd"] = read("scripts/autoload/life.gd")
SRC["scripts/world/city.gd"] = read("scripts/world/city.gd")
SRC["scripts/ui/ui_window.gd"] = read("scripts/ui/ui_window.gd")

# 1. Every res:// path the touched files load or preload exists on disk.
for rel in TOUCHED:
    for path in re.findall(r"res://([^\"']+)", SRC[rel]):
        if "%" in path or "{" in path:      # a format string such as "res://assets/music/%s.ogg", filled in at run time
            continue
        check(os.path.exists(os.path.join(ROOT, path)), "%s refers to res://%s, which does not exist" % (rel, path))

# 2. Member names used across scripts exist. Progress and Life are autoloads; the rule files are preloaded aliases.
progress_m = members(SRC["scripts/autoload/progress.gd"])
life_m = members(SRC["scripts/autoload/life.gd"])
fishing_m = members(SRC["scripts/core/fishing.gd"])
race_m = members(SRC["scripts/core/race.gd"])
cal_m = members(SRC["scripts/core/calendar.gd"])
city_m = members(SRC["scripts/world/city.gd"])
fwin_m = members(SRC["scripts/ui/fishing_window.gd"]) | members(SRC["scripts/ui/ui_window.gd"]) | {"hide", "open"}
runner_m = members(SRC["scripts/ui/race_runner.gd"])
helper_m = members(SRC["scripts/ui/calendar_text.gd"])

ALIASES = {
    "Progress": progress_m,
    "Life": life_m,
}
for rel in TOUCHED:
    s = strip_code(SRC[rel])
    for alias, names in ALIASES.items():
        for name in set(re.findall(r"\b%s\.(\w+)" % alias, s)):
            check(name in names, "%s uses %s.%s, which is not defined there" % (rel, alias, name))

for rel, alias, names in [
    ("scripts/ui/fishing_window.gd", "Fishing", fishing_m),
    ("scripts/ui/fishing_window.gd", "Cal", cal_m),
    ("scripts/ui/race_runner.gd", "Race", race_m),
    ("scripts/ui/race_runner.gd", "Cal", cal_m),
    ("scripts/ui/race_runner.gd", "CityScript", city_m),
    ("scripts/ui/calendar_text.gd", "Cal", cal_m),
    ("scripts/ui/calendar_text.gd", "Race", race_m),
    ("scripts/core/calendar.gd", "Race", race_m),
]:
    s = strip_code(SRC[rel])
    for name in set(re.findall(r"\b%s\.(\w+)" % alias, s)):
        check(name in names, "%s uses %s.%s, which is not defined in its file" % (rel, alias, name))

# The windows that main.gd makes: the names it calls must exist on them.
main_src = SRC["scripts/main.gd"]
for var, names in [("_fishing_win", fwin_m), ("_race_runner", runner_m)]:
    for name in set(re.findall(r"\b%s\.(\w+)" % var, main_src)):
        if name in ("name",):
            continue
        check(name in names, "main.gd calls %s.%s, which the window does not define" % (var, name))
check("message" in fwin_m and "message" in runner_m, "both the fishing window and the race runner declare the message signal")
check("text_for" in helper_m, "calendar_text.gd defines text_for, which the Goals window calls")

# 3. The fishing spot in world.gd is the spot the rules use.
m_world_spot = re.search(r"const FISH_SPOT := Vector2\((-?[\d.]+), (-?[\d.]+)\)", SRC["scripts/world/world.gd"])
m_rule_x = re.search(r"const SPOT_X: float = (-?[\d.]+)", SRC["scripts/core/fishing.gd"])
m_rule_z = re.search(r"const SPOT_Z: float = (-?[\d.]+)", SRC["scripts/core/fishing.gd"])
check(m_world_spot is not None and m_rule_x and m_rule_z, "FISH_SPOT in world.gd and SPOT_X, SPOT_Z in fishing.gd are present")
if m_world_spot and m_rule_x and m_rule_z:
    check(float(m_world_spot.group(1)) == float(m_rule_x.group(1)) and float(m_world_spot.group(2)) == float(m_rule_z.group(1)),
          "world.gd FISH_SPOT matches fishing.gd SPOT_X and SPOT_Z")

# The quay: the spot is on it, at least half a metre in from its edges (world.gd _build_harbour).
if m_world_spot:
    sx, sz = float(m_world_spot.group(1)), float(m_world_spot.group(2))
    # The quay is two pieces (x -15..-8 and 8..15), with the bridge gap between them.
    on_piece = (-15.0 + 0.5 <= sx <= -8.0 - 0.5) or (8.0 + 0.5 <= sx <= 15.0 - 0.5)
    check(on_piece and -56.5 + 0.5 <= sz <= -53.5 - 0.5,
          "the fishing spot stands on the quay, half a metre in from its edges")

# 4. The hooks in world.gd and main.gd are present.
world_src = SRC["scripts/world/world.gd"]
check("Progress.advance_day()" in world_src, "world.gd calls Progress.advance_day() when the clock passes midnight")
check("Progress.clock_hour = day_hour" in world_src, "world.gd keeps Progress.clock_hour in step with day_hour")
check("if day_hour < prev_hour:" in world_src, "world.gd's midnight check compares the hour with the one before")
check("_build_activities()" in world_src and "func _build_activities()" in world_src,
      "world.gd builds the fishing spot and the race start from _build_activities")
check('_add_street_thing("fish"' in world_src and '_add_street_thing("race"' in world_src,
      "world.gd adds the fish and race street things")
check("CityScript.line_x(RACE_START.x)" in world_src and "CityScript.line_z(RACE_START.y)" in world_src,
      "the race start follows the city grid through line_x and line_z")
check("world.day_hour = Progress.clock_hour" in main_src, "main.gd restores the clock hour after the world is built")
check('"fish":' in main_src and '"race":' in main_src, "main.gd's street-thing actions include fish and race")
check("_open_fishing()" in main_src and "_race_press()" in main_src, "main.gd calls _open_fishing and _race_press")
check("func _open_fishing()" in main_src and "func _race_press()" in main_src, "main.gd defines the two openers")
check("_windows.append(_fishing_win)" in main_src, "the fishing window counts as a window, so the walking keys stop")
check(re.search(r'const VERSION := "0\.9\.83', main_src) is not None, "the version string starts at 0.9.83")
goals_src = SRC["scripts/ui/goals_window.gd"]
check('_heading("Calendar · Kalender")' in goals_src, "the Goals window has a calendar section")
check("_refresh_calendar()" in goals_src, "the Goals window refreshes the calendar")
check("Progress.game_day()" in SRC["scripts/ui/calendar_text.gd"] or "Progress.game_day()" in goals_src,
      "the calendar reads the game day from Progress")

# 5. The version in project.godot matches.
project = read("project.godot")
check('config/version="0.9.83"' in project, "project.godot is at version 0.9.83")

# 6. Brackets balance, and indentation is tabs, in every GDScript file touched.
for rel in TOUCHED:
    s = strip_code(SRC[rel])
    for pair in ["()", "[]", "{}"]:
        opener, closer = pair[0], pair[1]
        check(s.count(opener) == s.count(closer), "%s has balanced %s%s" % (rel, opener, closer))
    spaced = [n for n, line in enumerate(SRC[rel].split("\n"), 1) if re.match(r"^ +\S", line)]
    check(not spaced, "%s is indented with tabs (lines %s)" % (rel, spaced[:5]))

# 7. The talk can be copied to the clipboard (0.9.80): the button, what it copies, and how it reports back.
panel = SRC["scripts/ui/conversation_panel.gd"]


def func_body(src: str, header: str) -> str:
    """The text of one GDScript function: from its header to the next top-level func."""
    start = src.find(header)
    if start < 0:
        return ""
    end = src.find("\nfunc ", start + len(header))
    return src[start:] if end < 0 else src[start:end]


talk_text = func_body(panel, "func talk_as_text() -> String:")
copy_fn = func_body(panel, "func _copy_talk() -> void:")
flash_fn = func_body(panel, "func _flash_copy(")
check(talk_text != "", "conversation_panel.gd defines talk_as_text()")
check("_npc_text.get_parsed_text()" in talk_text, "the copied text is the talk as shown, with its formatting dropped")
check("_feedback" not in talk_text, "the copied text leaves out the feedback box")
check("_title.text" in talk_text, "the copied text starts with the title (the person's name and role)")
check('_button("Copy talk", ' in panel and ", _copy_talk)" in panel, "the Copy talk button is in the header and wired to _copy_talk")
check("DisplayServer.clipboard_set(text)" in copy_fn, "Copy talk puts the text on the clipboard")
check('"Nothing to copy yet"' in copy_fn, "Copy talk says so when there is nothing to copy")
check('_flash_copy("Copied!")' in copy_fn, "Copy talk confirms with Copied!")
check("await get_tree().create_timer(" in flash_fn and '_copy_btn.text = "Copy talk"' in flash_fn,
      "the button label goes back to Copy talk after its message")
check("_copy_flash" in flash_fn, "a second press restarts the wait, so an old message does not hide a new one")

print()
print("%d checks, %d failed" % (checked, len(failures)))
sys.exit(1 if failures else 0)
