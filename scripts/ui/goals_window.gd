# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Goals & timers: daily and weekly goals, total time against the FSI estimate,
## and the (optional) native-speaker conversation goal.
extends "res://scripts/ui/ui_window.gd"
const Fonts := preload("res://scripts/core/fonts.gd")

const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var _goal_box: VBoxContainer
var _fsi_bar: ProgressBar
var _fsi_label: RichTextLabel
var _native_check: CheckBox
var _native_minutes: SpinBox
var _daily: SpinBox
var _mission_text: RichTextLabel
var _mission_box: VBoxContainer
var _calendar_text: RichTextLabel


func _init() -> void:
	super("Goals & timers", Vector2i(780, 680))
	# The calendar (0.9.76): the game day, the season, the clock and what is on today
	_heading("Calendar · Kalender")
	_calendar_text = RichTextLabel.new()
	_calendar_text.bbcode_enabled = true
	_calendar_text.fit_content = true
	body.add_child(_calendar_text)
	_heading("Today's missions · Dagens uppdrag")
	_mission_text = RichTextLabel.new()
	_mission_text.bbcode_enabled = true
	_mission_text.fit_content = true
	body.add_child(_mission_text)
	_mission_box = VBoxContainer.new()
	_mission_box.add_theme_constant_override("separation", 8)
	body.add_child(_mission_box)

	_heading("Your total learning time")
	_fsi_label = RichTextLabel.new()
	_fsi_label.bbcode_enabled = true
	_fsi_label.fit_content = true
	body.add_child(_fsi_label)
	_fsi_bar = ProgressBar.new()
	_fsi_bar.custom_minimum_size = Vector2(0, 26)
	_fsi_bar.tooltip_text = "Active learning time compared with the US Foreign Service Institute's estimate of class hours needed to reach professional working level in this language."
	body.add_child(_fsi_bar)

	_heading("This week's goals")
	_goal_box = VBoxContainer.new()
	_goal_box.add_theme_constant_override("separation", 8)
	body.add_child(_goal_box)

	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "Daily goal (minutes):"
	row.add_child(l)
	_daily = SpinBox.new()
	_daily.min_value = 5
	_daily.max_value = 120
	_daily.step = 5
	_daily.tooltip_text = "How many minutes you want to practise each day. 20 minutes is a good, research-backed target."
	_daily.value_changed.connect(_on_daily)
	row.add_child(_daily)
	body.add_child(row)

	_heading("Talk with a native speaker (optional, but powerful)")
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.text = ("Real conversation is the strongest predictor of fluency. Find a Swedish speaker to talk with " +
		"for at least 10 minutes this week: a language café, an exchange student, a pen pal you call, a friend's family.\n" +
		"Under 18? Ask a parent or guardian first, and talk with people you or your family know.\n" +
		"This goal is never required to keep playing. When you do it, tick the box for a big XP bonus.")
	body.add_child(info)
	var nrow := HBoxContainer.new()
	_native_check = CheckBox.new()
	_native_check.text = "This week I talked with a native speaker for"
	_native_check.tooltip_text = "Honour system: tick this only if it really happened. It's for you."
	nrow.add_child(_native_check)
	_native_minutes = SpinBox.new()
	_native_minutes.min_value = 0
	_native_minutes.max_value = 600
	_native_minutes.step = 5
	_native_minutes.value = 10
	nrow.add_child(_native_minutes)
	var ml := Label.new()
	ml.text = "minutes"
	nrow.add_child(ml)
	var save := Button.new()
	save.text = "Save"
	save.tooltip_text = "Save this week's native-speaker conversation."
	save.pressed.connect(_save_native)
	nrow.add_child(save)
	body.add_child(nrow)
	about_to_popup.connect(refresh)


func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", UiTheme.ACCENT)
	body.add_child(l)


func refresh() -> void:
	_refresh_calendar()
	_refresh_missions()
	_daily.set_value_no_signal(float(Settings.get_value("daily_goal_minutes")))
	var total := Clock.total_seconds()
	var target := Clock.target_hours()
	_fsi_bar.max_value = target * 3600.0
	_fsi_bar.value = total
	_fsi_label.text = ("[b]%s[/b] of about [b]%d hours[/b] (FSI category %d estimate for %s: %d weeks of full-time study).\n%s\n[color=#6A6A6A]Session: %s · Today: %s · 7-day average: %.0f min/day[/color]") % [
		Clock.format_hours(total), int(target), int(Content.lang_info.fsi_category), Content.lang_info.name,
		int(Content.lang_info.fsi_weeks), Clock.projection_text(),
		Clock.format_hours(Clock.session_seconds), Clock.format_hours(Clock.today_seconds()), Clock.average_minutes_7d()]

	for c in _goal_box.get_children():
		c.queue_free()
	for g in Clock.goals():
		var row := VBoxContainer.new()
		var top := HBoxContainer.new()
		var t := Label.new()
		t.text = g.title
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		var v := Label.new()
		var done: bool = float(g.value) >= float(g.target)
		v.text = ("Done!  " if done else "") + _fmt(g)
		v.add_theme_color_override("font_color", UiTheme.GOOD if done else UiTheme.TEXT)
		top.add_child(v)
		row.add_child(top)
		var bar := ProgressBar.new()
		bar.max_value = g.target
		bar.value = minf(g.value, g.target)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		bar.tooltip_text = g.why
		row.add_child(bar)
		row.tooltip_text = g.why
		_goal_box.add_child(row)

	var nat := Clock.native_this_week()
	_native_check.button_pressed = nat.get("done", false)
	_native_minutes.value = int(nat.get("minutes", 10)) if nat.get("done", false) else 10


## The calendar (0.9.76): the date, the season, the clock and what is open today. The text comes from
## scripts/ui/calendar_text.gd, loaded when the window is refreshed, so the window itself starts without it.
func _refresh_calendar() -> void:
	var helper = load("res://scripts/ui/calendar_text.gd").new()
	_calendar_text.text = helper.text_for(Progress.game_day(), Progress.clock_hour)


## Today's missions, the streak and the words you know: the reasons to come back tomorrow.
func _refresh_missions() -> void:
	var m: Dictionary = Progress.today_missions()
	var streak: int = Progress.current_streak()
	var best: int = int(m.get("best", 0))
	var freezes: int = int(m.get("freezes", 0))
	var known: int = Progress.words_known()
	var next_word: int = Progress.next_word_milestone(known)
	var next_text: String = (" · next milestone: %d" % next_word) if next_word > 0 else ""
	var chest_text: String = "Daily chest: opened today. A new one comes tomorrow." if bool(m.get("chest", false)) else "Finish all three missions to open today's chest: more XP and kronor the longer your streak."
	_mission_text.text = ("[b]Streak: %d in a row[/b] · best %d · streak freezes: %d\n" +
		"Words you know: [b]%d[/b]%s\n%s") % [streak, best, freezes, known, next_text, chest_text]
	for c in _mission_box.get_children():
		c.queue_free()
	for id in m.get("picks", []):
		var s: Dictionary = Progress.mission_status(String(id))
		var done: bool = bool(s["done"])
		var row := VBoxContainer.new()
		var top := HBoxContainer.new()
		var t := Label.new()
		t.text = String(s["title"])
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		var v := Label.new()
		v.text = ("Done!  " if done else "") + "%d / %d" % [int(s["value"]), int(s["target"])]
		v.add_theme_color_override("font_color", UiTheme.GOOD if done else UiTheme.TEXT)
		top.add_child(v)
		row.add_child(top)
		var bar := ProgressBar.new()
		bar.max_value = float(s["target"])
		bar.value = float(s["value"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		row.add_child(bar)
		_mission_box.add_child(row)


func _fmt(g: Dictionary) -> String:
	match g.fmt:
		"time":
			return "%d / %d min" % [int(g.value / 60.0), int(g.target / 60.0)]
		"minutes":
			return "%d / %d min" % [int(g.value), int(g.target)]
		_:
			return "%d / %d" % [int(g.value), int(g.target)]


func _on_daily(v: float) -> void:
	Settings.set_value("daily_goal_minutes", int(v))
	refresh()


func _save_native() -> void:
	var was: bool = Clock.native_this_week().get("done", false)
	Clock.set_native_this_week(_native_check.button_pressed, int(_native_minutes.value))
	if _native_check.button_pressed and not was and _native_minutes.value >= 10:
		Progress.add_xp("native_week")
		Log.ok("Native-speaker goal ticked for this week: +%d XP" % Progress.XP.native_week)
	refresh()
