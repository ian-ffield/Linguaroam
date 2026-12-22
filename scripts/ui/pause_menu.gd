# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The pause menu (0.9.75). Esc opens it, and Esc (or Resume) closes it.
##
## While it is open the whole game tree is paused: you do not move, people and traffic stop, the
## clock and the needs stop counting, sleep and get-up sequences wait, and speech is cut off. This
## layer and its buttons keep working, because they are PROCESS_MODE_ALWAYS. The learning clock
## shows "paused" as its reason (see clock.gd).
extends CanvasLayer

const UiTheme := preload("res://scripts/ui/ui_theme.gd")

signal save_requested      # "Save and resume": main.gd saves everything, then the game goes on
signal quit_requested      # "Quit": main.gd saves and closes the app

var can_open := Callable()  # set by main.gd: true when the game may be paused right now
var _root: Control
var _resume: Button
var _click: AudioStreamPlayer


func _init() -> void:
	layer = 40                      # above the game UI (layer 10), below the loading screen (layer 50)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.06, 0.08, 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(380, 0)
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, UiTheme.ACCENT, 2, 12, 26, 22))
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var title := Label.new()
	title.text = "Paused · Pausad"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UiTheme.TEXT)
	col.add_child(title)
	var note := Label.new()
	note.text = "Nothing moves while the game is paused, and the learning clock stops. Press Esc to carry on."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(330, 0)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", UiTheme.MUTED)
	col.add_child(note)
	_resume = _button("Resume  (Esc)", "Carry on where you left off.")
	_resume.pressed.connect(_on_resume)
	col.add_child(_resume)
	var save := _button("Save and resume", "Saves your progress now, then carries on.")
	save.pressed.connect(_on_save)
	col.add_child(save)
	var quit := _button("Quit LinguaRoam", "Saves everything and closes the app.")
	quit.pressed.connect(_on_quit)
	col.add_child(quit)
	_click = AudioStreamPlayer.new()
	_click.stream = Sfx.get_stream("click")
	_click.volume_db = linear_to_db(maxf(0.01, float(Settings.get_value("sfx_volume")) * 0.6))
	add_child(_click)


func _button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 18)
	return b


func is_open() -> bool:
	return _root.visible


## Pauses the game and shows the menu. Speech stops, so nothing is still talking behind the menu.
func open() -> void:
	if _root.visible:
		return
	_root.visible = true
	get_tree().paused = true
	Clock.paused = true
	Voice.stop()
	_resume.grab_focus()


## Carries on: unpauses the game and hides the menu. The keyboard goes back to the game at once.
func resume() -> void:
	if not _root.visible:
		return
	_root.visible = false
	get_tree().paused = false
	Clock.paused = false
	Clock.poke()
	get_tree().root.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.is_echo() or k.keycode != KEY_ESCAPE:
		return
	# A window or a conversation that already used this Esc (it closes itself) must not also open the menu
	if get_viewport().is_input_handled():
		return
	if _root.visible:
		get_viewport().set_input_as_handled()
		resume()
	elif can_open.is_valid() and bool(can_open.call()):
		get_viewport().set_input_as_handled()
		open()


func _on_resume() -> void:
	_click.play()
	resume()


func _on_save() -> void:
	_click.play()
	save_requested.emit()
	resume()


func _on_quit() -> void:
	_click.play()
	quit_requested.emit()
