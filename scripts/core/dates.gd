# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Calendar arithmetic on dates written "2026-11-02". It starts from a date, not from a clock time, so the time zone and
## summer time play no part: whoever calls it decides once what "today" is (clock.gd: the date on the player's wall).
extends RefCounted

const DAY := 86400


## The date `n` days before `day`.
static func days_back(day: String, n: int) -> String:
	return Time.get_date_string_from_unix_time(_noon(day) - n * DAY)


## The Monday of the week that `day` is in.
static func monday_of(day: String) -> String:
	var weekday: int = int(Time.get_date_dict_from_unix_time(_noon(day)).weekday)     # Sunday = 0
	return days_back(day, (weekday + 6) % 7)


static func _noon(day: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(day + "T12:00:00"))
