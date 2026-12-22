# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The in-game calendar (0.9.76): the date, the season, and when the seasonal and weekly activities are open.
##
## The town's day lasts 48 real minutes (world.gd, DAY_MINUTES). Each time the clock turns past midnight the
## day counter goes up by one (Progress.advance_day, saved in progress.json). Game day 0 is START: Monday
## 4 May 2026. Sleeping does not skip days, so nothing waits on a long wait: the calendar only says when an
## activity is open and when it opens next. Nothing expires, and nothing essential depends on an activity.
##
## Written in the plain subset of GDScript that tools/test_calendar.py can run without Godot: typed
## `var x: T = ...` (no `:=`), `.size()` only on arrays and strings, no `.has()`, `.is_empty()`, `min()`,
## `max()`, `floor()` or `str()`. Integer division is written as int(float(a) / float(b)).
extends RefCounted

const START_YEAR: int = 2026
const START_MONTH: int = 5
const START_DAY: int = 4
const FISH_FIRST_MONTH: int = 5         # the fishing season: May to October, in the game's months
const FISH_LAST_MONTH: int = 10
const FISH_FROM_HOUR: float = 6.0       # fishing hours: 06:00 to 21:00
const FISH_TO_HOUR: float = 21.0
const WEEK_DAYS: int = 7
const WEEKDAYS_SV: Array = ["Måndag", "Tisdag", "Onsdag", "Torsdag", "Fredag", "Lördag", "Söndag"]
const WEEKDAYS_EN: Array = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const MONTHS_SV: Array = ["januari", "februari", "mars", "april", "maj", "juni", "juli", "augusti", "september", "oktober", "november", "december"]
const MONTHS_EN: Array = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const SEASONS_SV: Dictionary = {"winter": "vinter", "spring": "vår", "summer": "sommar", "autumn": "höst"}
const SEASONS_EN: Dictionary = {"winter": "winter", "spring": "spring", "summer": "summer", "autumn": "autumn"}


## Days since 1 January 1970 for a calendar date (the proleptic Gregorian calendar). The same count as
## missions.gd gives; written out here so that this file stands alone.
static func day_number(year: int, month: int, day: int) -> int:
	var y: int = year
	if month <= 2:
		y = year - 1
	var era: int = int(float(y) / 400.0)
	var yoe: int = y - era * 400
	var mp: int = (month + 9) % 12
	var doy: int = int(float(153 * mp + 2) / 5.0) + day - 1
	var doe: int = yoe * 365 + int(float(yoe) / 4.0) - int(float(yoe) / 100.0) + doy
	return era * 146097 + doe - 719468


## The calendar date for a day count since 1970: the inverse of day_number. Returns {year, month, day}.
static func civil_of(z_in: int) -> Dictionary:
	var z: int = z_in + 719468
	var era: int = int(float(z) / 146097.0)
	var doe: int = z - era * 146097
	var a: int = int(float(doe) / 1460.0)
	var b: int = int(float(doe) / 36524.0)
	var c: int = int(float(doe) / 146096.0)
	var yoe: int = int(float(doe - a + b - c) / 365.0)
	var y: int = yoe + era * 400
	var doy: int = doe - (365 * yoe + int(float(yoe) / 4.0) - int(float(yoe) / 100.0))
	var mp: int = int(float(5 * doy + 2) / 153.0)
	var d: int = doy - int(float(153 * mp + 2) / 5.0) + 1
	var m: int = mp + 3
	if mp >= 10:
		m = mp - 9
	if m <= 2:
		y = y + 1
	return {"year": y, "month": m, "day": d}


## Monday = 0 ... Sunday = 6. 1 January 1970 was a Thursday, which is index 3. The double % keeps the answer
## in 0 to 6 for days before 1970, where GDScript's % gives a negative remainder.
static func weekday_of(z: int) -> int:
	return ((z + 3) % 7 + 7) % 7


## The day count of the game's first day.
static func start_number() -> int:
	return day_number(START_YEAR, START_MONTH, START_DAY)


## The in-game day number for a calendar date (0 is the first day of the game).
static func game_day_of(year: int, month: int, day: int) -> int:
	return day_number(year, month, day) - start_number()


## The date of an in-game day. Returns {year, month, day, weekday (Monday = 0), season}.
static func date_of(game_day: int) -> Dictionary:
	var n: int = start_number() + game_day
	var c: Dictionary = civil_of(n)
	var m: int = int(c["month"])
	return {"year": int(c["year"]), "month": m, "day": int(c["day"]), "weekday": weekday_of(n), "season": season_of(m)}


## "winter", "spring", "summer" or "autumn" for a month (1 to 12).
static func season_of(month: int) -> String:
	if month == 12 or month <= 2:
		return "winter"
	if month <= 5:
		return "spring"
	if month <= 8:
		return "summer"
	return "autumn"


## "06:00" for 6.0, "21:30" for 21.5.
static func hour_text(hour: float) -> String:
	var hh: int = int(hour)
	var mm: int = int((hour - float(hh)) * 60.0)
	return "%02d:%02d" % [hh, mm]


## "Tisdag 5 maj · Tuesday 5 May" for an in-game day.
static func date_text(game_day: int) -> String:
	var d: Dictionary = date_of(game_day)
	var wd: int = int(d["weekday"])
	var m: int = int(d["month"])
	var day: int = int(d["day"])
	return "%s %d %s · %s %d %s" % [WEEKDAYS_SV[wd], day, MONTHS_SV[m - 1], WEEKDAYS_EN[wd], day, MONTHS_EN[m - 1]]


## "vår · spring" for an in-game day.
static func season_text(game_day: int) -> String:
	var s: String = date_of(game_day)["season"]
	return "%s · %s" % [SEASONS_SV[s], SEASONS_EN[s]]


## True in the fishing months, at any hour.
static func fishing_season_open(game_day: int) -> bool:
	var m: int = int(date_of(game_day)["month"])
	return m >= FISH_FIRST_MONTH and m <= FISH_LAST_MONTH


## True when fishing is open now: in the season and between FISH_FROM_HOUR and FISH_TO_HOUR.
static func fishing_open(game_day: int, hour: float) -> bool:
	if not fishing_season_open(game_day):
		return false
	return hour >= FISH_FROM_HOUR and hour < FISH_TO_HOUR


## Days until the next fishing season starts (0 when it is already on). -1 if none within a year.
static func days_until_fishing_season(game_day: int) -> int:
	var d: int = 0
	while not fishing_season_open(game_day + d):
		d = d + 1
		if d > 400:
			return -1
	return d


## The week number of an in-game day (week 0 is the first seven days). Used to rotate the race route.
static func race_week(game_day: int) -> int:
	return int(float(game_day) / float(WEEK_DAYS))


## The race route for this week: the weeks take the routes in turn.
static func race_route(game_day: int, route_count: int) -> int:
	return race_week(game_day) % route_count


## What the fishing rule says right now, in both languages. Used by the calendar and by the closed-spot message.
static func fishing_status(game_day: int, hour: float) -> String:
	if fishing_open(game_day, hour):
		return "Öppet nu, till %s · Open now, until %s" % [hour_text(FISH_TO_HOUR), hour_text(FISH_TO_HOUR)]
	if fishing_season_open(game_day):
		if hour < FISH_FROM_HOUR:
			return "Öppnar klockan %s idag · Opens at %s today" % [hour_text(FISH_FROM_HOUR), hour_text(FISH_FROM_HOUR)]
		if fishing_season_open(game_day + 1):
			return "Öppnar klockan %s i morgon · Opens at %s tomorrow" % [hour_text(FISH_FROM_HOUR), hour_text(FISH_FROM_HOUR)]
		return "Säsongen är slut för i år · The season is over for this year"
	var n: int = days_until_fishing_season(game_day)
	return "Öppnar om %d dagar (maj) · Opens in %d days (May)" % [n, n]


## The calendar's entries for today: fishing (a seasonal activity) and the weekly race (always open). Each entry
## has id, title, open, status and where, in both languages. route_name is the race route's name for this week.
static func events_for(game_day: int, hour: float, route_name: String) -> Array:
	var out: Array = []
	var open_now: bool = fishing_open(game_day, hour)
	out.append({
		"id": "fishing",
		"title": "Fiske vid hamnkajen · Fishing from the harbour quay",
		"open": open_now,
		"status": fishing_status(game_day, hour),
		"where": "Hamnkajen framför gamla stan, vid Hamnen · The harbour quay in front of the old town",
	})
	out.append({
		"id": "race",
		"title": "Veckans lopp · This week's race: %s" % route_name,
		"open": true,
		"status": "Alltid öppet, din bästa tid sparas · Always open, your best time is kept",
		"where": "Start och mål vid korsningen i sydöst, vid skylten Start · Mål · Start and finish at the crossing to the south-east, by the Start · Mål sign",
	})
	return out
