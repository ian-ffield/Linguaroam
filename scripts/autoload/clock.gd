# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Timers and goals.
##
## Only *active learning* counts. The clock runs only while you are in a
## conversation, a review, the placement/level test or shadowing, AND the
## window is focused, AND you did something in the last 60 seconds (typing,
## clicking, speaking, or a character talking to you). Walking around, menus,
## breaks (calling home) and idle time are not counted.
##
## Goals are based on the research summarised in the design notes:
##  * daily practice beats long weekly sessions        -> daily minutes goal
##  * consistency                                      -> practise on 6 of 7 days
##  * active production                                -> spoken replies per week
##  * shadowing for pronunciation                      -> minutes of shadowing
##  * conversation with native speakers (optional)     -> honour-system checkbox
##  * total hours vs. the FSI estimate for the language
extends Node

signal ticked

const IDLE_LIMIT := 60.0
const LEARNING := ["conversation", "review", "placement", "shadowing", "class"]
const SAVE_EVERY := 20.0

var active := true            # set false by UI when a break is on
var paused := false           # the pause menu is open (0.9.75, see scripts/ui/pause_menu.gd): the game tree is paused too
var activity := "explore"     # explore, conversation, review, placement, shadowing
var session_seconds := 0.0
var data := {}
var _idle := 0.0
var _since_save := 0.0
var _focused := true
var _tick_acc := 0.0
var _day_key := ""              # today's date key, read at most every half second while counting (see _process)
var _week_key_now := ""         # this week's key, read the same way
var _keys_left := 0.0           # seconds until the date keys are read again


func load_state() -> void:
	data = Storage.get_doc("clock")
	for k in ["total", "days", "kinds", "weeks", "native"]:
		if not data.has(k):
			data[k] = {}
	Log.ok("Timers: %s practised in total" % format_hours(total_seconds()))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
		_idle = 0.0
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


func poke() -> void:
	_idle = 0.0


func is_counting() -> bool:
	return pause_reason() == ""


## Plain-language reason why the clock is paused ("" when it is counting).
func pause_reason() -> String:
	if data.is_empty():
		return "loading"
	if paused:
		return "paused"
	if not active:
		return "break"
	if not _focused or not DisplayServer.window_is_focused():
		return "window not in focus"
	if not LEARNING.has(activity):
		return "not in a lesson"
	if _idle >= IDLE_LIMIT:
		return "idle"
	return ""


func _process(delta: float) -> void:
	_idle += delta
	if Voice.speaking or Voice.recording:
		_idle = 0.0     # listening to a character or speaking counts as active
	if is_counting():
		session_seconds += delta
		var lang: String = Content.lang
		# The date keys are read at most every half second (0.9.75): they only change at midnight or on a new
		# week, and reading the system date every frame cost time for nothing.
		_keys_left -= delta
		if _keys_left <= 0.0 or _day_key == "":
			_keys_left = 0.5
			_day_key = today()
			_week_key_now = week_key()
		var day := _day_key
		var week := _week_key_now
		data.total[lang] = float(data.total.get(lang, 0.0)) + delta
		if not data.days.has(day):
			data.days[day] = {}
		data.days[day][lang] = float(data.days[day].get(lang, 0.0)) + delta
		data.kinds[activity] = float(data.kinds.get(activity, 0.0)) + delta
		if not data.weeks.has(week):
			data.weeks[week] = {"spoken": 0, "shadowing": 0.0, "days": {}}
		data.weeks[week].days[day] = true
		if activity == "shadowing":
			data.weeks[week].shadowing = float(data.weeks[week].shadowing) + delta
		_since_save += delta
		if _since_save >= SAVE_EVERY:
			save()
	_tick_acc += delta
	if _tick_acc >= 1.0:
		_tick_acc = 0.0
		ticked.emit()


func save() -> void:
	_since_save = 0.0
	if not data.is_empty():
		Storage.put_doc("clock", data)


func add_spoken_reply() -> void:
	var week := week_key()
	if not data.weeks.has(week):
		data.weeks[week] = {"spoken": 0, "shadowing": 0.0, "days": {}}
	data.weeks[week].spoken = int(data.weeks[week].spoken) + 1


static func today() -> String:
	return Time.get_date_string_from_system()


## ISO-like week key: "2026-W45" (weeks start on Monday).
static func week_key(unix: float = -1.0) -> String:
	var t := Time.get_unix_time_from_system() if unix < 0 else unix
	var d := Time.get_date_dict_from_unix_time(int(t))
	var weekday: int = (int(d.weekday) + 6) % 7    # Monday = 0
	var monday := Time.get_date_dict_from_unix_time(int(t) - weekday * 86400)
	return "%04d-%02d-%02d" % [monday.year, monday.month, monday.day]


func total_seconds() -> float:
	return float(data.get("total", {}).get(Content.lang, 0.0))


func today_seconds() -> float:
	return float(data.get("days", {}).get(today(), {}).get(Content.lang, 0.0))


func days_this_week() -> int:
	return data.get("weeks", {}).get(week_key(), {}).get("days", {}).size()


func spoken_this_week() -> int:
	return int(data.get("weeks", {}).get(week_key(), {}).get("spoken", 0))


func shadowing_this_week() -> float:
	return float(data.get("weeks", {}).get(week_key(), {}).get("shadowing", 0.0))


## Average active minutes per day over the last 7 days.
func average_minutes_7d() -> float:
	var sum := 0.0
	var t := Time.get_unix_time_from_system()
	for i in 7:
		var key := Time.get_date_string_from_unix_time(int(t) - i * 86400)
		sum += float(data.get("days", {}).get(key, {}).get(Content.lang, 0.0))
	return sum / 60.0 / 7.0


func native_this_week() -> Dictionary:
	return data.get("native", {}).get(week_key(), {"done": false, "minutes": 0})


func set_native_this_week(done: bool, minutes: int) -> void:
	data.native[week_key()] = {"done": done, "minutes": minutes}
	save()


func target_hours() -> float:
	return float(Content.lang_info.get("class_hours", 600))


## Plain-language projection of when the FSI hours would be reached.
func projection_text() -> String:
	var avg := average_minutes_7d()
	var remaining := target_hours() * 3600.0 - total_seconds()
	if remaining <= 0:
		return "You've reached the FSI class-hour estimate. Amazing."
	if avg < 1.0:
		return "Practise a few days to see an estimate of when you'll reach this."
	var days := remaining / 60.0 / avg
	if days > 365 * 3:
		return "At your current %.0f min/day this would take over 3 years. Try for 20+ minutes a day." % avg
	return "At your current %.0f min/day you'd reach this in about %d months." % [avg, ceili(days / 30.0)]


func goals() -> Array:
	var daily_goal: float = float(Settings.get_value("daily_goal_minutes")) * 60.0
	var nat := native_this_week()
	return [
		{"title": "Practise %d minutes today" % int(daily_goal / 60.0), "value": today_seconds(), "target": daily_goal,
			"why": "Short daily practice beats long weekly sessions: your brain needs regular, spread-out exposure.",
			"fmt": "time"},
		{"title": "Practise on 6 of 7 days this week", "value": float(days_this_week()), "target": 6.0,
			"why": "Consistency predicts progress better than intensity. Missed days never reset anything.",
			"fmt": "count"},
		{"title": "Give 50 spoken replies this week", "value": float(spoken_this_week()), "target": 50.0,
			"why": "Speaking builds different memory pathways than listening. Imperfect speech still counts.",
			"fmt": "count"},
		{"title": "Shadow native speech for 10 minutes this week", "value": shadowing_this_week(), "target": 600.0,
			"why": "Repeating right after a speaker trains rhythm and pronunciation. Use 'Repeat after me' in conversations.",
			"fmt": "time"},
		{"title": "Talk with a native speaker this week (optional)", "value": float(nat.get("minutes", 0)) if nat.get("done", false) else 0.0, "target": 10.0,
			"why": "Real conversation is the strongest predictor of fluency. Frequency matters more than length.",
			"fmt": "minutes"},
	]


static func format_hours(seconds: float) -> String:
	var h := int(seconds / 3600.0)
	var m := int((int(seconds) % 3600) / 60.0)
	return "%d h %02d min" % [h, m]
