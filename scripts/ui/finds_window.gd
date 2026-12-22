# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The Finds book (0.9.41): what you are saving up for, the hidden finds you have made, and a hint for the ones
## still to find. Saving is a target you choose: the price is always shown, and you buy at the shop yourself.
extends "res://scripts/ui/ui_window.gd"
const FindsData := preload("res://scripts/core/finds.gd")
const Fonts := preload("res://scripts/core/fonts.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var _goal_text: RichTextLabel
var _goal_bar: ProgressBar
var _stop_btn: Button
var _shop_box: VBoxContainer
var _count_label: Label
var _found_box: VBoxContainer


func _init() -> void:
	super("Finds & savings · Samlingen", Vector2i(760, 640))
	_heading("Saving up · Spara till")
	_goal_text = RichTextLabel.new()
	_goal_text.bbcode_enabled = true
	_goal_text.fit_content = true
	body.add_child(_goal_text)
	_goal_bar = ProgressBar.new()
	_goal_bar.custom_minimum_size = Vector2(0, 22)
	_goal_bar.max_value = 100.0
	body.add_child(_goal_bar)
	_stop_btn = Button.new()
	_stop_btn.text = "Stop saving for this"
	_stop_btn.pressed.connect(_on_stop)
	body.add_child(_stop_btn)

	_heading("Save up for something · you buy it at the shop yourself")
	_shop_box = VBoxContainer.new()
	_shop_box.add_theme_constant_override("separation", 6)
	body.add_child(_shop_box)

	_heading("Your finds · Dina fynd")
	_count_label = Label.new()
	body.add_child(_count_label)
	_found_box = VBoxContainer.new()
	_found_box.add_theme_constant_override("separation", 10)
	body.add_child(_found_box)
	about_to_popup.connect(_refresh)


## A heading line in the book (the same look as the other windows).
func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", UiTheme.ACCENT)
	body.add_child(l)


func _on_stop() -> void:
	Life.clear_goal()
	_refresh()


## Chooses an item to save for, and shows the new goal.
func _choose(category: String, id: String) -> void:
	Life.set_goal(category, id)
	_refresh()


func _refresh() -> void:
	_refresh_goal()
	_refresh_shop()
	_refresh_finds()


func _refresh_goal() -> void:
	var info: Dictionary = Life.goal_info()
	if info.is_empty():
		_goal_text.text = "You are not saving up for anything yet. Pick something below if you want a target."
		_goal_bar.value = 0.0
		_stop_btn.visible = false
		return
	_stop_btn.visible = true
	var price: int = int(info.get("price", 1))
	_goal_bar.value = clampf(100.0 * float(int(info.get("have", 0))) / float(maxi(1, price)), 0.0, 100.0)
	if bool(info.get("owned", false)):
		_goal_text.text = "You already have %s. Pick a new goal below." % String(info.get("name", ""))
	elif bool(info.get("affordable", false)):
		_goal_text.text = "Saving for %s: %d of %d kr. You can afford it now. Go to the shop to buy it when you like." % [
			String(info.get("name", "")), int(info.get("have", 0)), price]
	else:
		_goal_text.text = "Saving for %s: %d of %d kr. You need %d kr more." % [
			String(info.get("name", "")), int(info.get("have", 0)), price, int(info.get("need", 0))]


func _refresh_shop() -> void:
	for c in _shop_box.get_children():
		c.queue_free()
	for cat in ["furniture", "clothes", "bike"]:
		var category: String = cat
		for item in Life.catalog(category):
			var it: Dictionary = item
			var id := String(it.get("id", ""))
			var owned: bool = Life.owned_furniture.has(id) if category == "furniture" \
				else (Life.owned_clothes.has(id) if category == "clothes" else Life.bike)
			if owned:
				continue
			var b := Button.new()
			var chosen: bool = Life.goal_cat == category and Life.goal_id == id
			b.text = "%s%s · %d kr" % ["✓ " if chosen else "", String(it.get("name", id)), int(it.get("price", 0))]
			b.pressed.connect(func(): _choose(category, id))
			_shop_box.add_child(b)


func _refresh_finds() -> void:
	for c in _found_box.get_children():
		c.queue_free()
	var secrets_found := 0
	for f in FindsData.LIST:
		var d: Dictionary = f
		var id := String(d.get("id", ""))
		var is_secret: bool = bool(d.get("secret", false))
		var got: bool = Life.found_ids.has(id)
		# A secret shows only once you have found it: no hint, no list (0.9.42)
		if is_secret and not got:
			continue
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.fit_content = true
		if got:
			if is_secret:
				secrets_found += 1
			t.text = "[b]%s[/b] · %s\n\"%s\" means \"%s\".\n%s" % [
				String(d.get("name", "")), String(d.get("name_en", "")), String(d.get("phrase", "")),
				String(d.get("phrase_en", "")), String(d.get("fact", ""))]
		else:
			t.text = "[color=#888888][b]?[/b] Hidden find · a small gold object %s[/color]" % String(d.get("hint", ""))
		_found_box.add_child(t)
	var line := "Found %d of %d hidden finds. Each one is a small kronor reward and a phrase to learn." % [
		Life.regular_found(), FindsData.regular_count()]
	if secrets_found > 0:
		line += " Secrets found: %d." % secrets_found
	_count_label.text = line
