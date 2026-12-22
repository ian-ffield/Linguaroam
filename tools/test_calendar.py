#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the in-game calendar rules (scripts/core/calendar.gd) without Godot.

Usage:  python3 tools/test_calendar.py

The calendar's dates are checked against Python's own datetime module, so the arithmetic in calendar.gd is
tested against an independent calculation. Also checked: the seasons, the fishing hours, the closing and
opening messages, the race rotation, the calendar's entries, and that calendar.gd stays in the plain subset.

Exit code 0 = all good, 1 = a check failed.
"""
import datetime
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rules_loader as rl

failures = []
checked = 0


def check(ok: bool, what: str) -> None:
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL  " + what)


C = rl.load("calendar.gd")
START = datetime.date(2026, 5, 4)
EPOCH = datetime.date(1970, 1, 1)
EXPECTED_SEASON = {1: "winter", 2: "winter", 3: "spring", 4: "spring", 5: "spring", 6: "summer", 7: "summer",
                   8: "summer", 9: "autumn", 10: "autumn", 11: "autumn", 12: "winter"}

# 1. The first day of the game is Monday 4 May 2026, in spring.
d0 = C["date_of"](0)
check(d0["year"] == 2026 and d0["month"] == 5 and d0["day"] == 4, "game day 0 is 4 May 2026")
check(d0["weekday"] == 0, "game day 0 is a Monday (Monday = 0)")
check(d0["season"] == "spring", "game day 0 is in spring")
check(START.weekday() == 0, "the start date really is a Monday (datetime agrees)")

# 2. day_number and civil_of agree with datetime across 1900 to 2100, and are inverses.
bad_dn = 0
bad_civil = 0
bad_wd = 0
d = datetime.date(1900, 1, 1)
while d.year < 2100:
    n = (d - EPOCH).days
    if C["day_number"](d.year, d.month, d.day) != n:
        bad_dn += 1
    c = C["civil_of"](n)
    if (c["year"], c["month"], c["day"]) != (d.year, d.month, d.day):
        bad_civil += 1
    if C["weekday_of"](n) != d.weekday():
        bad_wd += 1
    d = d + datetime.timedelta(days=37)
check(bad_dn == 0, "day_number matches datetime for every 37th day, 1900 to 2100 (%d wrong)" % bad_dn)
check(bad_civil == 0, "civil_of inverts day_number on the same dates (%d wrong)" % bad_civil)
check(bad_wd == 0, "weekday_of matches datetime's Monday = 0 (%d wrong)" % bad_wd)

# 3. date_of for the first 1200 game days matches datetime, including the season.
bad = []
for g in range(1200):
    want = START + datetime.timedelta(days=g)
    got = C["date_of"](g)
    if (got["year"], got["month"], got["day"], got["weekday"]) != (want.year, want.month, want.day, want.weekday()):
        bad.append(g)
    if got["season"] != EXPECTED_SEASON[want.month]:
        bad.append(("season", g))
check(not bad, "date_of matches datetime for 1200 game days, dates, weekdays and seasons (first wrong: %s)" % (bad[:3],))

# 4. season_of for each month.
check(all(C["season_of"](m) == EXPECTED_SEASON[m] for m in range(1, 13)), "season_of gives the right season for every month")

# 5. game_day_of is the inverse of date_of.
check(C["game_day_of"](2026, 5, 4) == 0, "game_day_of gives 0 for the start date")
check(all(C["game_day_of"](x.year, x.month, x.day) == g
          for g, x in [(g, START + datetime.timedelta(days=g)) for g in range(0, 400, 9)]),
      "game_day_of inverts date_of")

# 6. Fishing season: May to October, any hour.
check(all(C["fishing_season_open"](g) == (5 <= (START + datetime.timedelta(days=g)).month <= 10)
          for g in range(0, 700)),
      "fishing season is May to October, and nothing else")
check(C["FISH_FIRST_MONTH"] == 5 and C["FISH_LAST_MONTH"] == 10, "the fishing months are May (5) to October (10)")

# 7. Fishing hours: 06:00 to 21:00, in season only.
check(C["fishing_open"](0, 6.0) is True, "fishing is open at 06:00 in May")
check(C["fishing_open"](0, 5.99) is False, "fishing is shut just before 06:00")
check(C["fishing_open"](0, 20.99) is True, "fishing is open at 20:59")
check(C["fishing_open"](0, 21.0) is False, "fishing is shut at 21:00")
nov = C["game_day_of"](2026, 11, 10)
check(C["fishing_open"](nov, 12.0) is False, "fishing is shut in November, at noon")

# 8. days_until_fishing_season: 0 in season; from the closed months, the days to the next 1 May.
ok_days = True
bad_days = None
for g in range(0, 500):
    want = 0
    h = 0
    while True:
        day = START + datetime.timedelta(days=g + h)
        if day.month in (5, 6, 7, 8, 9, 10):
            break
        h += 1
    want = h
    got = C["days_until_fishing_season"](g)
    if got != want:
        ok_days = False
        bad_days = (g, got, want)
        break
check(ok_days, "days_until_fishing_season counts to the next season (first wrong: %s)" % (bad_days,))

# 9. Race rotation: a new route each week, cycling through the routes.
check(C["race_week"](0) == 0 and C["race_week"](6) == 0 and C["race_week"](7) == 1, "race weeks are seven game days")
check(all(C["race_route"](g, 3) == (g // 7) % 3 for g in range(0, 400)), "the race route follows the week, and cycles through three")

# 10. Clock text.
check(C["hour_text"](6.0) == "06:00", "hour_text(6.0) is 06:00")
check(C["hour_text"](21.5) == "21:30", "hour_text(21.5) is 21:30")
check(C["hour_text"](9.25) == "09:15", "hour_text(9.25) is 09:15")
check(C["date_text"](0) == "Måndag 4 maj · Monday 4 May", "date_text(0) reads Måndag 4 maj · Monday 4 May (got %r)" % C["date_text"](0))
check(C["season_text"](0) == "vår · spring", "season_text(0) reads vår · spring")

# 11. Fishing status messages.
check(C["fishing_status"](0, 12.0) == "Öppet nu, till 21:00 · Open now, until 21:00", "status: open now")
check(C["fishing_status"](0, 3.0) == "Öppnar klockan 06:00 idag · Opens at 06:00 today", "status: opens later today")
check(C["fishing_status"](0, 22.0).startswith("Öppnar klockan 06:00 i morgon"), "status: opens tomorrow after closing")
end_day = C["game_day_of"](2026, 10, 31)
check(C["fishing_status"](end_day, 22.0) == "Säsongen är slut för i år · The season is over for this year",
      "status: the season ends on 31 October (got %r)" % C["fishing_status"](end_day, 22.0))
check(C["fishing_status"](nov, 12.0) == "Öppnar om %d dagar (maj) · Opens in %d days (May)" % (
    C["days_until_fishing_season"](nov), C["days_until_fishing_season"](nov)), "status: closed until May")

# 12. The calendar's entries.
for g, hour in [(0, 12.0), (0, 3.0), (nov, 12.0), (end_day, 22.0), (300, 20.0)]:
    ev = C["events_for"](g, hour, "Östra rundan · The east loop")
    ids = [e["id"] for e in ev]
    check(ids == ["fishing", "race"], "events_for lists fishing then the race (day %d, %.1f h)" % (g, hour))
    fish = ev[0]
    check(fish["open"] == C["fishing_open"](g, hour), "the fishing entry's open flag matches fishing_open")
    check(ev[1]["open"] is True, "the race is always open (day %d, %.1f h)" % (g, hour))
    for e in ev:
        for key in ["title", "status", "where"]:
            check(isinstance(e[key], str) and " · " in e[key] and e[key].strip() != "",
                  "entry %s has a bilingual %s" % (e["id"], key))
check("Östra rundan" in C["events_for"](0, 12.0, "Östra rundan · The east loop")[1]["title"],
      "the race entry names this week's route")

# 13. calendar.gd stays in the plain subset, so the rules run the same here and in Godot.
found = rl.check_plain_subset("calendar.gd")
check(not found, "calendar.gd uses only the plain subset (%s)" % (found[:3],))

print()
print("%d checks, %d failed" % (checked, len(failures)))
sys.exit(1 if failures else 0)
