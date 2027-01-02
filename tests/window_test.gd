# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Tests of the windows: an answer box takes the next answer after Enter, and the city map knows where you are.
## Run by tools/test_windows.py, which gives it a temporary home folder:
##   godot --headless --path . --script res://tests/window_test.gd
extends SceneTree

var passed := 0
var failed := 0
var boxes := 0


func _initialize() -> void:
	await process_frame      # the autoloads exist from the first frame
	for file in DirAccess.get_files_at("res://scripts/ui"):
		if file.ends_with(".gd"):
			await _test_answer_boxes("res://scripts/ui/" + file)
	check(boxes >= 4, "%d answer boxes were tried, and the game has at least four" % boxes)
	_test_map_position()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


## Types an answer, presses Enter and types again, in every text field that is sent with Enter.
func _test_answer_boxes(path: String) -> void:
	if not FileAccess.get_file_as_string(path).contains("text_submitted"):
		return
	var ui: Node = load(path).new()
	root.add_child(ui)
	ui.set("visible", true)
	await process_frame
	for box: LineEdit in ui.find_children("*", "LineEdit", true, false):
		if box.text_submitted.get_connections().is_empty():
			continue
		boxes += 1
		for c in box.text_submitted.get_connections():
			box.text_submitted.disconnect(c["callable"])      # only the typing is tested here, not the answer
		for part in _hidden_parents(box):
			part.visible = true
		box.grab_focus()
		await process_frame
		_press(box, KEY_A, "a")
		_press(box, KEY_ENTER, "")
		_press(box, KEY_M, "m")
		await process_frame
		check(box.text == "am", "%s: after Enter you can type on (the box has «%s»)" % [path.get_file(), box.text])
		if path.ends_with("conversation_panel.gd"):
			box.release_focus()
			_press(box, KEY_E, "e")
			check(box.text == "ame" and box.has_focus(), "a letter typed elsewhere in the talk goes into the answer box (it has «%s»)" % box.text)
	ui.queue_free()
	await process_frame


func _hidden_parents(box: Node) -> Array:
	var out: Array = []
	var n := box
	while n != root:
		if n is CanvasItem and not n.visible:
			out.append(n)
		n = n.get_parent()
	return out


func _press(box: LineEdit, key: Key, letter: String) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.unicode = letter.unicode_at(0) if letter != "" else 0
	e.pressed = true
	box.get_viewport().push_input(e)


## The rooms lie far outside the town, so inside a building the map shows the doorstep.
func _test_map_position() -> void:
	var map: Window = load("res://scripts/ui/big_map.gd").new()
	map._world = FakeWorld.new()
	check(map._player_at() == Vector2(5, 7), "outdoors the map shows where you stand")
	map._world.inside = true
	check(map._player_at() == Vector2(3, 4), "indoors the map shows the doorstep")
	map._world.free()
	map.free()


class FakeWorld extends Node3D:
	var inside := false
	var player := {"position": Vector3(5, 0, 7)}

	func is_inside() -> bool:
		return inside

	func doorstep() -> Vector3:
		return Vector3(3, 0, 4)
