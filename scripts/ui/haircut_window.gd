# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The haircut at the salon chair (0.9.51). You sit in the chair, choose a style and press the
## button; the cut is paid for and the new style is set. Nothing changes until you press it, and
## the window says what the cut costs and how much money you have. It has no 3D preview, so it
## does not flicker, and "Stand up, no cut" always leaves the chair.
extends "res://scripts/ui/ui_window.gd"

signal cut(look: Dictionary, note: String)

const STYLES := [["short", "Short"], ["long", "Long"], ["ponytail", "Ponytail"], ["bun", "Bun"], ["curly", "Curly"]]

var _now: Label
var _style: OptionButton
var _money: Label
var _cut_btn: Button
var _info: Label


func _init() -> void:
	super("Haircut", Vector2i(520, 340))
	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.text = "Choose the style you want, then press the button to have your hair cut. Nothing changes until you press it."
	body.add_child(intro)

	_now = Label.new()
	body.add_child(_now)

	var row := HBoxContainer.new()
	var lab := Label.new()
	lab.text = "New style:"
	lab.custom_minimum_size = Vector2(120, 0)
	row.add_child(lab)
	_style = OptionButton.new()
	_style.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style.tooltip_text = "The style your hair will have after the cut."
	for s in STYLES:
		_style.add_item(String(s[1]))
	row.add_child(_style)
	body.add_child(row)

	_money = Label.new()
	body.add_child(_money)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	_cut_btn = Button.new()
	_cut_btn.pressed.connect(_do_cut)
	_cut_btn.tooltip_text = "Pay for the cut and have your hair styled. (It costs the same whatever the style.)"
	buttons.add_child(_cut_btn)
	var leave := Button.new()
	leave.text = "Stand up, no cut"
	leave.tooltip_text = "Get up from the chair without a haircut. Nothing is paid."
	leave.pressed.connect(hide)
	buttons.add_child(leave)
	body.add_child(buttons)

	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_color_override("font_color", Color("#6B3500"))
	body.add_child(_info)


## Opens the window for the person in the chair.
func start() -> void:
	var look: Dictionary = Storage.get_doc("character")
	var now: String = String(look.get("hair_style", "short"))
	_now.text = "Your hair now: %s" % _style_name(now)
	for i in STYLES.size():
		if String(STYLES[i][0]) == now:
			_style.select(i)
	_info.text = ""
	_refresh_money()
	open()


func _style_name(key: String) -> String:
	for s in STYLES:
		if String(s[0]) == key:
			return String(s[1])
	return "No hair" if key == "bald" else key.capitalize()


func _refresh_money() -> void:
	var price: int = Life.haircut_price()
	_money.text = "The cut costs %d kr. You have %d kr." % [price, Life.kronor]
	_cut_btn.text = "Have my hair cut (%d kr)" % price
	_cut_btn.disabled = Life.kronor < price


func _do_cut() -> void:
	var before: int = Life.kronor
	var note: String = Life.buy_haircut()
	if Life.kronor == before:
		# Not enough kronor: nothing was paid and the style is not changed
		_info.text = note
		_refresh_money()
		return
	var style: String = String(STYLES[_style.selected][0])
	var look: Dictionary = Storage.get_doc("character").duplicate()
	look["hair_style"] = style
	Storage.put_doc("character", look)
	hide()
	cut.emit(look, "%s New style: %s." % [note, _style_name(style)])
