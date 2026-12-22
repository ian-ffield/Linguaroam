# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The weekly race (0.9.76): three timed loops through the new streets, from one start and finish.
## The rules are in scripts/core/race.gd, and the week's route in calendar.gd (tools/test_race.py). This node keeps the
## clock, checks the crossings the player passes near, shows the time at the top of the screen, and pays through
## Progress. The clock stops while the player is inside a building. Stopping costs nothing.
extends Node

const Race := preload("res://scripts/core/race.gd")
const Cal := preload("res://scripts/core/calendar.gd")
const CityScript := preload("res://scripts/world/city.gd")

## A line for the game's toast: the start, a finish, or a stop.
signal message(text: String, seconds: float)

var _world = null           # the world (world.gd): the player's place and whether the player is inside
var _run: Dictionary = {}   # the current run (race.gd new_run); empty before the first start
var _route: int = 0         # this week's route (calendar.gd race_route)
var _panel: PanelContainer
var _label: Label


func setup(w) -> void:
	_world = w


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1.0, 1.0, 1.0, 0.92)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", box)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_panel.offset_top = 16.0
	_panel.offset_bottom = 60.0
	_panel.visible = false
	layer.add_child(_panel)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color("#1B1B1B"))
	_label.add_theme_font_size_override("font_size", 22)
	_panel.add_child(_label)


## E at the race start: starts this week's race, or stops a race that is going.
func press() -> void:
	if _run.get("state", "") == "running":
		Race.stop(_run)
		_panel.visible = false
		message.emit("Loppet avbröts, utan straff · The race was stopped, with no penalty.", 4.0)
		return
	_route = Cal.race_route(Progress.game_day(), Race.ROUTES.size())
	_run = Race.new_run(_route)
	Race.start(_run)
	_show()
	_panel.visible = true
	message.emit("Veckans lopp startar nu · This week's race starts now: %s." % Race.route_name(_route), 6.0)


func _process(delta: float) -> void:
	if _run.get("state", "") != "running" or _world == null:
		return
	if _world.is_inside():
		return
	Race.tick(_run, delta)
	var k: int = Race.next_point(_run)
	if k >= 0 and _near(k):
		var verdict: String = Race.reach(_run, k)
		if verdict == "finish":
			_finish()
			return
	_show()


## Whether the player is within reach of crossing k of the route (race.gd REACH_M metres).
func _near(k: int) -> bool:
	var pt: Array = Race.point_of(_route, k)
	var at := Vector2(CityScript.line_x(int(pt[0])), CityScript.line_z(int(pt[1])))
	var p: Vector3 = _world.player.global_position
	return Vector2(p.x, p.z).distance_to(at) <= Race.REACH_M


func _show() -> void:
	var secs: float = float(_run.get("elapsed", 0.0))
	var done: int = int(_run.get("next", 1)) - 1
	var total: int = Race.points_count(_route) - 1
	_label.text = "Lopp · Race  %s   ·   Kryss %d av %d · Crossing %d of %d" % [
		Race.time_text(secs), done, total, done, total]


## Back at the start after the last crossing: pays the XP while today's limit lasts, keeps the best time, and says so.
func _finish() -> void:
	var secs: float = float(_run["elapsed"])
	var fin: Dictionary = Race.finish(Progress.race_record(), _route, Progress.game_day(), secs)
	var xp: int = int(fin["xp"])
	if xp > 0:
		Progress.grant(xp)
	Progress.save()
	_panel.visible = false
	var text := "Mål · Finish: %s, %s." % [Race.time_text(secs), Race.route_name(_route)]
	if bool(fin["best"]):
		text += " Ny bästa tid! · New best time!"
	if xp > 0:
		text += " +%d XP." % xp
	elif not bool(fin["paid"]):
		text += " Dagens XP för loppen är slut, men tiden sparas · Today's race XP is used up, but the time is kept."
	message.emit(text, 9.0)
