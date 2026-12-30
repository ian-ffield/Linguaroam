# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Plays the real game (scenes/main.tscn) from a script of steps, for the bug-hunt passes. It sends keys, input
## actions and mouse clicks through the viewport, saves screenshots, and writes the visible text of the screen to
## report.txt, so a run can be read afterwards. It needs a window (headless cannot draw).
##
##   godot --path <project> --rendering-method gl_compatibility --scene res://tools/playtest.tscn \
##         -- --steps=/abs/steps.json --out=/abs/review/playtest/run01
##
## The steps file is a JSON array. Each step is an object with one of these keys:
##   {"wait": secs}                        let the game run
##   {"hold": "move_forward", "secs": 2}   hold an input action (move_forward, move_back, turn_left, turn_right, run, jump)
##   {"tap": "interact"}                   press and release an input action
##   {"key": "Escape"}                     press and release a key, by name
##   {"click": [x, y]}                     left click at a viewport position
##   {"click_text": "Start"}               click the visible button whose text contains this
##   {"wait_for": "is here", "timeout": 20} wait until a visible text contains this (NPCs move, so wait, do not time)
##   {"shot": "name"}                      save <out>/<name>.png
##   {"report": "label"}                   write the visible text and the player position to report.txt
##   {"note": "text"}                      write a line to report.txt
##   {"focus": "Type your answer"}         give keyboard focus to the text field with this placeholder
##   {"type": "Hej!"}                      type text into the focused field, one key event per character (å ä ö too)
##   {"resize": [1920, 1080]}           change the game window size (layout check at other sizes)
##   {"walk_to": "viktor"}                 stand the player 1.4 m from the NPC with this id (test-only teleport)

var _out := "user://playtest"
var _steps: Array = []
var _report: FileAccess


func _ready() -> void:
	var steps_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--steps="):
			steps_path = a.substr(8)
		elif a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_report = FileAccess.open(_out.path_join("report.txt"), FileAccess.WRITE)
	var f := FileAccess.open(steps_path, FileAccess.READ)
	_steps = JSON.parse_string(f.get_as_text())
	add_child(load("res://scenes/main.tscn").instantiate())
	_play.call_deferred()


func _play() -> void:
	for step in _steps:
		await _do(step)
	_note("done")
	get_tree().quit(0)


func _do(s: Dictionary) -> void:
	if s.has("wait"):
		await get_tree().create_timer(float(s["wait"])).timeout
	elif s.has("hold"):
		var act := String(s["hold"])
		Input.action_press(act)
		await get_tree().create_timer(float(s.get("secs", 1.0))).timeout
		Input.action_release(act)
	elif s.has("tap"):
		var act := String(s["tap"])
		Input.action_press(act)
		await get_tree().process_frame
		Input.action_release(act)
	elif s.has("key"):
		var code := OS.find_keycode_from_string(String(s["key"]))
		_key(code, true)
		await get_tree().process_frame
		_key(code, false)
	elif s.has("click"):
		var p: Array = s["click"]
		await _click(Vector2(float(p[0]), float(p[1])))
	elif s.has("click_text"):
		var b := _find_button(String(s["click_text"]))
		if b == null:
			_note("NOT FOUND (no visible button contains): " + String(s["click_text"]))
		else:
			_note("click button: %s rect %s viewport %s" % [b.text, str(b.get_global_rect()), str(get_viewport().get_visible_rect().size)])
			await _click(b.get_global_rect().get_center())
	elif s.has("wait_for"):
		# wait until a visible text contains this (NPCs walk, so a prompt can only be waited for, not timed)
		var needle := String(s["wait_for"])
		var limit := float(s.get("timeout", 20.0))
		var t := 0.0
		while t < limit and _find_text(needle) == null:
			await get_tree().create_timer(0.5).timeout
			t += 0.5
		var found := _find_text(needle) != null
		_note("wait_for '%s': %s after %.1f s" % [needle, "found" if found else "NOT found", t])
	elif s.has("shot"):
		await _shot(String(s["shot"]))
	elif s.has("report"):
		_report_screen(String(s["report"]))
	elif s.has("focus"):
		var field := _find_field(String(s["focus"]))
		if field == null:
			_note("NOT FOUND (no field with placeholder): " + String(s["focus"]))
		else:
			# A click, as a player makes: grab_focus alone leaves the keys going to the game's shortcuts (K opens Progress)
			field.grab_focus()
			await _click(field.get_global_rect().get_center())
			_note("focus field: %s (clicked at %s)" % [String(s["focus"]), str(field.get_global_rect().get_center())])
	elif s.has("type"):
		await _type_text(String(s["type"]))
	elif s.has("walk_to"):
		await _walk_to(String(s["walk_to"]))
	elif s.has("windows"):
		# {"windows": 1}: write the title of every window that is shown, to report.txt (finding a window that takes Esc)
		var shown: Array = []
		for w in get_tree().root.find_children("*", "Window", true, false):
			if (w as Window).visible:
				shown.append("%s (%s)" % [(w as Window).title, w.get_class()])
		_note("windows shown: " + str(shown))
	elif s.has("tags"):
		# {"tags": 1}: write every name tag: its text, distance, and whether it is shown (debugging the name layout)
		var cam: Camera3D = get_viewport().get_camera_3d()
		for node in get_tree().get_nodes_in_group("name_tags"):
			var t3 := node as Label3D
			if t3 == null or cam == null:
				continue
			var d := cam.global_position.distance_to(t3.global_position)
			var behind := cam.is_position_behind(t3.global_position)
			var at := cam.unproject_position(t3.global_position) if not behind else Vector2.ZERO
			_note("tag %s | dist %.1f | shown %s | behind %s | screen (%d,%d) | holder visible %s" % [t3.text.replace("\n", " / "), d, str(t3.visible), str(behind), int(at.x), int(at.y), str(t3.get_parent().is_visible_in_tree())])
	elif s.has("resize"):
		# {"resize": [w, h]}: change the game window size, to check the layout at other sizes
		var wh: Array = s["resize"]
		DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
		await get_tree().create_timer(1.5).timeout
		_note("window is now %s (asked %s)" % [str(DisplayServer.window_get_size()), str(wh)])
	elif s.has("note"):
		_note(String(s["note"]))
	await get_tree().process_frame


func _key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _find_button(text: String) -> Button:
	for c in _all(get_tree().root):
		if c is Button and c.is_visible_in_tree() and String(c.text).contains(text):
			return c
	return null


func _find_text(needle: String) -> Node:
	for c in _all(get_tree().root):
		if c is Control and c.is_visible_in_tree():
			var text := ""
			if c is Label or c is Button:
				text = c.text
			elif c is RichTextLabel:
				text = c.get_parsed_text()
			if text.contains(needle):
				return c
	return null


## One placeholder, or several separated by "|" (the talk field's placeholder changes after the first line)
func _find_field(placeholders: String) -> LineEdit:
	var wanted := placeholders.split("|")
	for c in _all(get_tree().root):
		if c is LineEdit and c.is_visible_in_tree() and String(c.placeholder_text) in wanted:
			return c
	return null


## Each character is sent as a key press with its unicode value, the way a keyboard types it.
func _type_text(text: String) -> void:
	for i in text.length():
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = text.unicode_at(i)
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout


## Matches an NPC by its id, or by its talk profile (the hospital's nurse has the profile "nurse").
## The player stands 1 m from her, on the side away from the nearest other NPC, so the talk is with her (E picks the nearest).
func _walk_to(npc_id: String) -> void:
	var pl := get_tree().root.find_child("Player", true, false)
	var target: Node3D = null
	var people: Array = []
	for c in _all(get_tree().root):
		if not (c is Node3D and c.has_meta("npc_id")):
			continue
		people.append(c)
		var data: Variant = c.get("data")
		var profile := String(data.get("profile", "")) if data is Dictionary else ""
		if target == null and (String(c.get_meta("npc_id")) == npc_id or profile == npc_id):
			target = c
	if target == null or not (pl is Node3D):
		_note("NOT FOUND (no npc with id or profile): " + npc_id)
		return
	var away := Vector3(0.0, 0.0, 1.0)
	var other_d := INF
	for c in people:
		if c == target:
			continue
		var d: float = (c as Node3D).global_position.distance_to(target.global_position)
		if d < other_d:
			other_d = d
			var v: Vector3 = target.global_position - (c as Node3D).global_position
			v.y = 0.0
			if v.length() > 0.01:
				away = v.normalized()
	var spot: Vector3 = target.global_position + away * 1.0
	(pl as Node3D).global_position = Vector3(spot.x, target.global_position.y, spot.z)
	_note("walked to %s (npc at %s)" % [npc_id, str(target.global_position)])
	await get_tree().create_timer(0.5).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(name + ".png"))
	_note("shot " + name)


func _report_screen(label: String) -> void:
	_note("== report: %s ==" % label)
	var pl := get_tree().root.find_child("Player", true, false)
	if pl is Node3D:
		_note("player at %s" % str((pl as Node3D).global_position))
	var lines := 0
	for c in _all(get_tree().root):
		if lines >= 300:
			break
		if not (c is Control) or not c.is_visible_in_tree():
			continue
		var text := ""
		if c is Label:
			text = c.text
		elif c is Button:
			text = c.text
		elif c is RichTextLabel:
			text = c.get_parsed_text()
		elif c is LineEdit:
			text = c.text
		if text.strip_edges() != "":
			_note("  %s: %s" % [c.get_class(), text.replace("\n", " / ")])
			lines += 1


func _all(root: Node) -> Array:
	var out: Array = [root]
	var i := 0
	while i < out.size():
		for ch in out[i].get_children():
			out.append(ch)
		i += 1
	return out


func _note(text: String) -> void:
	print("playtest: " + text)
	if _report != null:
		_report.store_line(text)
		_report.flush()
