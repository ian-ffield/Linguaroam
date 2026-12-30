# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A plain dialog window with a title bar and a vertical content area (`body`).
## Closing it only hides it, so state is kept until you open it again.
extends Window

const WindowChrome := preload("res://scripts/ui/ui_theme.gd")

var body: VBoxContainer


func _init(window_title: String, start_size: Vector2i) -> void:
	title = window_title
	min_size = start_size
	size = start_size
	wrap_controls = true
	transient = true
	exclusive = false
	unresizable = false
	visible = false
	# A light background, so the text is readable (the default grey made it hard to read)
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", WindowChrome.box(WindowChrome.PANEL, WindowChrome.BORDER, 1, 0, 0, 0))
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	close_requested.connect(hide)
	visibility_changed.connect(_return_focus)


func open() -> void:
	popup_centered()
	grab_focus()


## Esc closes the window, as it closes the phone and a conversation. Before, only the × button closed
## Progress, Goals, Review and the others, and Esc did nothing while one was open.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()


## When the window closes, the keyboard goes back to the game, so the walking
## keys work again at once.
func _return_focus() -> void:
	if not visible and is_inside_tree():
		get_tree().root.grab_focus()
