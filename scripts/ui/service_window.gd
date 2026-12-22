# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A list in the middle of the game screen: what is in your fridge, your
## wardrobe, or a ticket machine. It is a panel inside the game, not a separate
## window, so it can never take the keyboard away from the game: Esc, the Close
## button or any walking key closes it.
##
## The list comes from a provider function, which is called again after every
## press so the prices and the counts stay right. Each row is a Dictionary with
## "text", "button", "disabled" (optional) and "action" (a Callable that
## returns a line of text, or "" when it opens something itself). A row may also
## have "delete" (a Callable) for a second, Delete button, greyed out by "delete_disabled" (0.9.65).
extends PanelContainer
const Fonts := preload("res://scripts/core/fonts.gd")

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const WALK_ACTIONS := ["move_forward", "move_back", "turn_left", "turn_right"]

signal message(text: String)

var _provider: Callable = Callable()
var _empty_text := "Nothing here."
var _title: Label
var _body: VBoxContainer
var _close: Button


func _init(window_title: String, start_size: Vector2i = Vector2i(580, 520)) -> void:
	visible = false
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(float(start_size.x), 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, UiTheme.ACCENT, 2, 6, 16, 12))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	_title = Label.new()
	_title.text = window_title
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", UiTheme.ACCENT)
	header.add_child(_title)
	_close = Button.new()
	_close.text = "Close (Esc)"
	_close.tooltip_text = "Close this list. Walking away closes it too."
	_close.pressed.connect(close)
	header.add_child(_close)
	root.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, clampf(float(start_size.y) - 200.0, 200.0, 340.0))
	root.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)


## Shows the list with a new title. `empty_text` is shown when the list is empty.
func show_list(heading: String, provider: Callable, empty_text: String = "Nothing here.") -> void:
	_provider = provider
	_empty_text = empty_text
	_title.text = heading
	_rebuild()
	visible = true
	_close.grab_focus()


func close() -> void:
	visible = false


func _rebuild() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var rows: Array = []
	if _provider.is_valid():
		rows = _provider.call()
	if rows.is_empty():
		var empty := Label.new()
		empty.text = _empty_text
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_color_override("font_color", UiTheme.TEXT)
		_body.add_child(empty)
	for row in rows:
		var line := HBoxContainer.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_theme_constant_override("separation", 12)
		var lab := Label.new()
		lab.text = String(row.get("text", ""))
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.add_theme_color_override("font_color", UiTheme.TEXT)
		line.add_child(lab)
		var btn := Button.new()
		btn.text = String(row.get("button", "OK"))
		btn.disabled = bool(row.get("disabled", false))
		var action: Callable = row.get("action", Callable())
		btn.pressed.connect(_on_row.bind(action))
		line.add_child(btn)
		if row.has("delete"):
			var del := Button.new()
			del.text = "Delete"
			del.disabled = bool(row.get("delete_disabled", false))
			del.pressed.connect(_on_row.bind(row["delete"]))
			line.add_child(del)
		_body.add_child(line)
	var note := Label.new()
	note.text = "You have %d kr (kronor). Money is shown at the top left." % Life.kronor
	note.add_theme_color_override("font_color", UiTheme.MUTED)
	_body.add_child(note)


func _on_row(action: Callable) -> void:
	if action.is_valid():
		# An action may return null (nothing to say). String(null) is an invalid call, which stopped this function before
		# the list was rebuilt. Any other result is shown as text, as before.
		var result = action.call()
		var text := "" if result == null else str(result)
		if text != "":
			message.emit(text)
	_rebuild()


## Esc and the walking keys close the list, so it can never hold you in place.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	for action in WALK_ACTIONS:
		if event.is_action_pressed(String(action)):
			close()
			return
