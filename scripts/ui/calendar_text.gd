# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The calendar's text for the Goals window (0.9.76): the date, the season, the hour and what is open today.
## Loaded only when the Goals window is first refreshed, so a fault here cannot stop the game from starting.
## The rules are in scripts/core/calendar.gd and race.gd (tools/test_calendar.py, tools/test_race.py).
extends RefCounted

const Cal := preload("res://scripts/core/calendar.gd")
const Race := preload("res://scripts/core/race.gd")


## The calendar as BBCode for a RichTextLabel: today's date and season, the clock, and each activity with its status.
func text_for(game_day: int, hour: float) -> String:
	var route_name: String = Race.route_name(Cal.race_route(game_day, Race.ROUTES.size()))
	var lines: PackedStringArray = []
	lines.append("[b]%s[/b] · %s" % [Cal.date_text(game_day), Cal.season_text(game_day)])
	lines.append("Klockan · Time: %s" % Cal.hour_text(hour))
	for e in Cal.events_for(game_day, hour, route_name):
		lines.append("[b]%s[/b]" % String(e["title"]))
		lines.append(String(e["status"]))
		lines.append("[color=#4A4A4A]%s[/color]" % String(e["where"]))
	return "\n".join(lines)
