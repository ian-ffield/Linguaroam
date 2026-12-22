#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the daily-missions rules (scripts/core/missions.gd) without Godot.

Usage:  python3 tools/test_missions.py

missions.gd is written in a plain subset of GDScript. This tool turns it into Python
line by line and checks the rules: day numbers against the real calendar, the three
missions a day, counting and completing them, the streak with its freeze, the daily
chest, word milestones and the word of the day. It also checks that every mission kind
in POOL has a hook somewhere in scripts/ that reports it.

Exit code 0 = all good, 1 = a check failed.
"""
import datetime, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
failures = []
checked = 0


def check(ok: bool, what: str) -> None:
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL  " + what)


def to_python(src: str) -> str:
    out = []
    for line in src.split("\n"):
        if line.startswith("extends "):
            continue
        m = re.match(r"^(\s*)static func (\w+)\((.*)\)\s*->\s*[\w\[\]]+\s*:\s*$", line)
        if m:
            args = []
            for a in [a.strip() for a in m.group(3).split(",") if a.strip()]:
                name = a.split(":")[0].strip()
                default = (" = " + a.split("=", 1)[1].strip()) if "=" in a else ""
                args.append(name + default)
            out.append("%sdef %s(%s):" % (m.group(1), m.group(2), ", ".join(args)))
            continue
        line = re.sub(r"^(\s*)var (\w+)\s*:\s*[\w\[\]]+\s*=", r"\1\2 =", line)
        line = re.sub(r"^const (\w+)\s*:\s*\w+\s*=", r"\1 =", line)
        line = re.sub(r"([\w\.\[\]\"]+)\.size\(\)", r"len(\1)", line)
        out.append(line)
    return "\n".join(out)


def load_rules():
    src = open(os.path.join(ROOT, "scripts", "core", "missions.gd"), encoding="utf-8").read()
    env = {"true": True, "false": False, "null": None}
    exec(compile(to_python(src), "missions.gd", "exec"), env)
    return env


M = load_rules()
POOL = M["POOL"]
POOL_IDS = [p["id"] for p in POOL]


def fresh(day, old=None, word="kolla"):
    return M["new_day"](old or {}, day, word)


def find_day(pred, start=0, span=200):
    for d in range(start, start + span):
        if pred(d):
            return d
    raise SystemExit("no suitable day found")


# ---- calendar -------------------------------------------------------------
epoch = datetime.date(1970, 1, 1)
bad_days = 0
d = datetime.date(1960, 1, 1)
while d <= datetime.date(2100, 12, 31):
    if M["day_number"](d.year, d.month, d.day) != (d - epoch).days:
        bad_days += 1
    d += datetime.timedelta(days=1)
check(bad_days == 0, "day_number matches the calendar for every day 1960-2100 (%d wrong)" % bad_days)
check(M["day_number"](2026, 11, 12) == (datetime.date(2026, 11, 12) - epoch).days, "day_number for 12 Nov 2026")

# ---- the daily three ------------------------------------------------------
all_triples_ok = True
for day in range(0, 400):
    p = M["picks"](day)
    if len(p) != 3 or p[0] != "word" or p[1] == p[2] or p[1] not in POOL_IDS or p[2] not in POOL_IDS:
        all_triples_ok = False
check(all_triples_ok, "every day gives the word plus two different pool missions")
seen = set()
for day in range(0, len(POOL)):
    seen.update(M["picks"](day)[1:])
check(seen == set(POOL_IDS), "a full cycle of days brings round every pool mission")
check(M["mission_of"]("word")["kind"] == "word", "the word mission exists")
check(M["mission_of"]("nope") == {}, "unknown mission id gives {}")

# ---- counting and completing ----------------------------------------------
day = find_day(lambda x: "spoken" in M["picks"](x))
st = fresh(day)
check(st["picks"] == M["picks"](day) and st["done"] == [] and st["chest"] is False, "a new day starts with nothing done")
check(M["record"](st, "spoken", 4) == [] and "spoken" not in st["done"], "four of five spoken replies is not done yet")
done_now = M["record"](st, "spoken", 1)
check(done_now == ["spoken"] and "spoken" in st["done"], "fifth spoken reply completes the mission")
check(M["record"](st, "spoken", 3) == [], "a completed mission is not reported twice")

day = find_day(lambda x: "people" in M["picks"](x))
st = fresh(day)
M["record"](st, "people", 1, "erik")
M["record"](st, "people", 1, "erik")
check(len(st["people"]) == 1, "talking to the same person twice counts once")
M["record"](st, "people", 1, "astrid")
done_now = M["record"](st, "people", 1, "maja")
check("people" in done_now, "three different people complete the people mission")
check(M["record"](st, "people", 1, "") == [], "an empty person id is ignored")

day = find_day(lambda x: "minutes" in M["picks"](x))
st = fresh(day)
check(M["sync_minutes"](st, 14) == [] and "minutes" not in st["done"], "14 minutes is not enough for the 15-minute mission")
check(M["sync_minutes"](st, 15) == ["minutes"], "15 minutes completes the minutes mission")
check(M["sync_minutes"](st, 40) == [], "minutes are not reported twice")
check(M["progress_of"](st, "minutes", 90) == 15, "progress is capped at the target")

day = find_day(lambda x: "word" == M["picks"](x)[0])
st = fresh(day)
check(M["record"](st, "word", 1) == ["word"], "using the word of the day completes the word mission")

# Some pool mission must not complete from an unrelated kind.
day = find_day(lambda x: "ride" in M["picks"](x) and "eat" not in M["picks"](x))
st = fresh(day)
check(M["record"](st, "eat", 1) == [] and "eat" not in st["done"], "a kind only completes its own mission")

# ---- the chest --------------------------------------------------------------
st = fresh(day)
check(not M["chest_ready"](st), "no chest before the missions are done")
st["done"] = ["word", "ride", "eat"]
check(M["chest_ready"](st), "all three done opens the chest")
st["chest"] = True
check(not M["chest_ready"](st), "an opened chest is not offered again")
check(M["chest_xp"](0) == 40 and M["chest_xp"](30) == 100 and M["chest_xp"](500) == 100, "chest XP grows with the streak and stops at 30 days")
kron = [M["chest_kronor"](s, dd) for s in (0, 5, 30) for dd in range(0, 60)]
check(min(kron) >= 30 and max(kron) <= 30 + 60 + 24, "chest kronor stay in a sensible range")
check(M["chest_kronor"](10, 77) == M["chest_kronor"](10, 77), "chest kronor are deterministic for a day")

# ---- streak ---------------------------------------------------------------
st = fresh(100)
r = M["goal_met"](st, 100)
check(r["streak"] == 1 and st["last_met"] == 100 and st["best"] == 1, "first day met starts a streak of 1")
check(M["goal_met"](st, 100)["streak"] == 1 and st["streak"] == 1, "meeting the goal again the same day changes nothing")
r = M["goal_met"](st, 101)
check(r["streak"] == 2 and st["best"] == 2, "the next day continues the streak")
r = M["goal_met"](st, 104)
check(r["streak"] == 1 and st["best"] == 2, "missing two days with no freeze starts again at 1, best is kept")

st = fresh(200)
st["streak"], st["last_met"], st["freezes"], st["best"] = 5, 200, 1, 5
r = M["goal_met"](st, 202)
check(r["freeze_used"] and r["streak"] == 6 and st["freezes"] == 0, "a freeze covers one missed day and the streak goes on")

st = fresh(300)
st["streak"], st["last_met"], st["freezes"] = 6, 300, 0
r = M["goal_met"](st, 301)
check(r["streak"] == 7 and r["freeze_earned"] and st["freezes"] == 1, "reaching 7 days earns a freeze")
check(r["milestone"] == 7, "7 days is a milestone")
check(M["goal_met"](fresh(0), 0)["milestone"] == 0, "day 1 is not a milestone")
st = fresh(400)
st["streak"], st["last_met"], st["freezes"], st["best"] = 13, 400, 2, 13
r = M["goal_met"](st, 401)
check(r["streak"] == 14 and r["milestone"] == 14 and not r["freeze_earned"] and st["freezes"] == 2, "freezes stop at the maximum of 2")
st = fresh(500)
st["streak"], st["last_met"], st["freezes"] = 2, 500, 0
check(M["goal_met"](st, 501)["milestone"] == 3, "3 days is a milestone")

st = fresh(600)
check(M["current_streak"](st, 600) == 0, "no streak before the first day met")
st["streak"], st["last_met"], st["freezes"], st["best"] = 9, 600, 0, 9
check(M["current_streak"](st, 600) == 9, "a streak met today shows")
check(M["current_streak"](st, 601) == 9, "a streak is still alive tomorrow, before the goal is met")
check(M["current_streak"](st, 602) == 0, "a streak with no freeze is broken after one missed day")
st["freezes"] = 1
check(M["current_streak"](st, 602) == 9, "a freeze keeps the streak alive for one missed day")
check(M["current_streak"](st, 603) == 0, "a freeze cannot save two missed days")

# JSON stores numbers as floats; the rules must still work.
st = fresh(700, {"streak": 4.0, "best": 9.0, "last_met": 699.0, "freezes": 1.0})
check(M["goal_met"](st, 700)["streak"] == 5 and st["best"] == 9, "numbers read back from JSON as floats still work")

# New days keep the streak and reset the day.
old = {"streak": 4, "best": 9, "last_met": 50, "freezes": 1, "words_announced": [25], "day": 50, "count": {"spoken": 9}, "done": ["spoken"], "chest": True}
nd = M["new_day"](old, 51, "tack")
check(nd["streak"] == 4 and nd["best"] == 9 and nd["last_met"] == 50 and nd["freezes"] == 1, "a new day keeps the streak, best, last day met and freezes")
check(nd["words_announced"] == [25] and nd["count"] == {} and nd["done"] == [] and nd["chest"] is False and nd["word"] == "tack", "a new day resets the day's counts and chest")

# ---- word milestones --------------------------------------------------------
check(M["word_milestone"](24, []) == 0, "no word milestone below 25")
check(M["word_milestone"](25, []) == 25, "25 words is a milestone")
check(M["word_milestone"](60, [25]) == 50, "50 is the next milestone after 25")
check(M["word_milestone"](500, [25, 50, 100, 200, 300]) == 500, "the highest unannounced milestone is found")
check(M["word_milestone"](300, [25, 50, 100, 200, 300]) == 0, "an announced milestone is not repeated")
# QA cycle 5: a saved list read back after a page load must not celebrate a milestone twice (on the web build the
# XP was paid again on every load, and the saved list grew by four entries per load). Python cannot show the Godot
# type difference, so these checks cover the rule itself; test_wording.py checks that the game code uses the helper.
check(M["announced_ints"]([25.0, 50.0, 100.0, 200.0, 25, 50, 100, 200]) == [25, 50, 100, 200],
      "saved milestones read back as whole numbers, each once")
check(M["word_milestone"](287, [25.0, 50.0, 100.0, 200.0]) == 0, "a reloaded list that has 200 does not celebrate 200 again")
check(M["word_milestone"](287, [25.0, 50.0, 100.0, 200.0] * 6) == 0,
      "a saved list that grew by repeats does not celebrate again")
check(M["word_milestone"](300, [25.0, 50.0, 100.0, 200.0]) == 300, "300 words is still celebrated after a reload")
# QA cycle 6: a saved list with repeats is written back on load (announced_needs_cleanup decides when).
check(M["announced_needs_cleanup"]([25, 50, 100, 200, 25, 50, 100, 200]) is True,
      "a saved list that repeats milestones is due a cleanup on load")
check(M["announced_needs_cleanup"]([25, 50, 100, 200]) is False, "a clean saved list is not rewritten")
check(M["announced_needs_cleanup"]([]) is False, "an empty saved list is not rewritten")
check(M["announced_needs_cleanup"]([25.0, 50.0]) is False, "whole-number floats from the save are not a repeat")
check(M["announced_ints"]([25, 50, 100, 200, 25, 50, 100, 200]) == [25, 50, 100, 200],
      "a repeated saved list cleans to each milestone once")

# ---- the word of the day ----------------------------------------------------
ids = ["a", "b", "c"]
check(M["word_for"](0, ids, {"a": True}) == "b" and M["word_for"](1, ids, {"a": True}) == "c", "the word of the day skips words the learner knows")
check(M["word_for"](2, ids, {"a": True}) == "b", "the word of the day moves on one word a day")
check(M["word_for"](5, ids, {"a": True, "b": True, "c": True}) in ids, "with everything known it still gives a word")
check(M["word_for"](0, [], {}) == "", "no words gives an empty word")
check(M["word_for"](9, ids, {}) == M["word_for"](9, ids, {}), "the word of the day is the same all day")

# ---- every mission kind has a hook --------------------------------------------
scripts_dir = os.path.join(ROOT, "scripts")
text = ""
for dp, _, files in os.walk(scripts_dir):
    for f in files:
        if f.endswith(".gd") and f != "missions.gd":
            text += open(os.path.join(dp, f), encoding="utf-8").read() + "\n"
for p in POOL:
    kind = p["kind"]
    if kind == "minutes":
        check("sync_minutes" in text, "the minutes mission is read from the clock (sync_minutes is called)")
        continue
    check(('note("%s"' % kind) in text, "a hook reports the '%s' mission (note(\"%s\"...))" % (kind, kind))
check('note("word")' in text, "a hook reports the word of the day")

print("")
print("%d checks, %d failed" % (checked, len(failures)))
sys.exit(1 if failures else 0)
