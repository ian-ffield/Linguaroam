# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Your phone: all the shortcuts in one place (like a phone in an open-world
## game). Press Tab, or click the phone at the bottom right, to take it out.
## App names are in Swedish with the English underneath: a little extra
## practice every time you use it.
extends Control
const Fonts := preload("res://scripts/core/fonts.gd")

signal app_opened(id: String)
signal inventory_pressed        # the Inventory button beside the phone tab (main.gd opens the bag)
signal map_pressed              # the City map button beside the Inventory button (main.gd opens the map) (0.9.30)

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const W := 300.0
const H := 560.0
# QA cycle 8: the layout is 1280 units wide, so on a portrait window (a phone) everything is drawn about 3.4x smaller
# and the phone's text is unreadable. In a portrait window the phone frame and its tabs are drawn PORTRAIT_SCALE times
# larger. Landscape windows (aspect 0.75 and wider) use 1.0, so their layout is unchanged.
const PORTRAIT_SCALE := 2.0
const PORTRAIT_ASPECT := 0.75
const PEEK := 64.0

## id, Swedish name, English name, tile colour, tooltip
const APPS := [
	["class", "Klass", "Class", "#E8A33D", "SFI classroom: learn a topic's phrases before you use them. (L)"],
	["review", "Repetera", "Review", "#2F5DA8", "Practise words that are about to be forgotten. (R)"],
	["goals", "Mål", "Goals", "#2E9E5B", "Daily missions, your streak, goals and timers. (G)"],
	["map", "Karta", "Map", "#D9534F", "The city map: streets, parks, toilets and fountains. (M)"],
	["skills", "Färdigheter", "Skills", "#7A5CC7", "The skill tree: topics you've unlocked and what's next. (K)"],
	["call", "Ring hem", "Call home", "#2EA44F", "Call your family in English. A short break; the timer pauses. (H)"],
	["messages", "Meddelanden", "Messages", "#3A9AD9", "Messages from people in town and your story so far."],
	["me", "Jag", "Me", "#C25B8F", "Change your name, voice and looks. (C)"],
	["voices", "Röster", "Voices", "#5B6B7A", "Voice settings and natural voices."],
	["settings", "Inställningar", "Settings", "#6B6B6B", "Speed of speech, graphics quality, text size and more."],
	["help", "Hjälp", "Help", "#8A6D3B", "How to play. (F1)"],
]
const DAYS := ["sön", "mån", "tis", "ons", "tors", "fre", "lör"]
const MONTHS := ["jan", "feb", "mars", "apr", "maj", "juni", "juli", "aug", "sep", "okt", "nov", "dec"]
const Cal := preload("res://scripts/core/calendar.gd")

var is_open := false
var _frame: PanelContainer
var _time: Label
var _date: Label
var _shown_minute: int = -1      # the minute the clock labels were last set for (0.9.75)
var game_hour_source: Callable   # the town clock's hour, 0 to 24, or -1 before the town exists (set by main.gd, 0.9.83)
var game_day_source: Callable    # the in-game day number (set by main.gd, 0.9.83)
var _peek_label: Button
var _hide_btn: Button
var _tab: Button
var _inv_tab: Button
var _map_tab: Button            # the City map button, left of the Inventory button (0.9.30)
var _badges := {}
var _tween: Tween
var _unread := 0


func _ready() -> void:
	# Full-screen, click-through layer; the phone itself is placed from the
	# screen size every frame, so it is always at the bottom right.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5
	_frame = PanelContainer.new()
	_frame.size = Vector2(W, H)
	_frame.custom_minimum_size = Vector2(W, H)
	var bezel := StyleBoxFlat.new()
	bezel.bg_color = Color("#1C1C22")
	bezel.set_corner_radius_all(34)
	bezel.set_border_width_all(3)
	bezel.border_color = Color("#3A3A44")
	bezel.content_margin_left = 12
	bezel.content_margin_right = 12
	bezel.content_margin_top = 16
	bezel.content_margin_bottom = 16
	bezel.shadow_color = Color(0, 0, 0, 0.35)
	bezel.shadow_size = 10
	_frame.add_theme_stylebox_override("panel", bezel)
	_frame.gui_input.connect(_on_frame_input)
	_frame.tooltip_text = "Your phone. Press Tab (or click here) to take it out or put it away."
	add_child(_frame)

	var screen := PanelContainer.new()
	var scr := StyleBoxFlat.new()
	scr.bg_color = Color("#2B4C7E")
	scr.set_corner_radius_all(24)
	scr.content_margin_left = 10
	scr.content_margin_right = 10
	scr.content_margin_top = 8
	scr.content_margin_bottom = 10
	screen.add_theme_stylebox_override("panel", scr)
	screen.mouse_filter = Control.MOUSE_FILTER_PASS
	_frame.add_child(screen)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	screen.add_child(v)
	# Status bar
	var bar := HBoxContainer.new()
	v.add_child(bar)
	var carrier := _label("Solberga 5G", 13, Color("#DDE6F3"))
	carrier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(carrier)
	bar.add_child(_label("87 %", 13, Color("#DDE6F3")))
	# Take out / put away buttons (plus the P or Tab key)
	_peek_label = Button.new()
	_peek_label.text = "Take out phone (P)"
	_peek_label.tooltip_text = "Show your phone with all the apps. Keyboard: P or Tab."
	_style_flat_button(_peek_label, Color("#3D6BB3"))
	_peek_label.pressed.connect(toggle)
	v.add_child(_peek_label)
	_hide_btn = Button.new()
	_hide_btn.text = "Put phone away (P)"
	_hide_btn.tooltip_text = "Minimise the phone. Keyboard: P or Tab."
	_style_flat_button(_hide_btn, Color("#1C1C22"))
	_hide_btn.pressed.connect(toggle)
	v.add_child(_hide_btn)
	# Clock
	_time = _label("12:00", 46, Color.WHITE)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_time)
	_date = _label("", 15, Color("#DDE6F3"))
	_date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_date)
	# App grid
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for a in APPS:
		grid.add_child(_app_tile(a))
	# When put away, only a small "Phone" tab sits above the status bar,
	# so it never covers the status bar.
	_tab = Button.new()
	_tab.text = "Phone (P)"
	_tab.tooltip_text = "Take out your phone (apps: Class, Review, Goals, Map...). Keyboard: P or Tab."
	_tab.custom_minimum_size = Vector2(150, 34)
	_style_flat_button(_tab, Color("#2B4C7E"))
	_tab.pressed.connect(toggle)
	add_child(_tab)
	# The inventory, next to the phone tab (0.9.29)
	_inv_tab = Button.new()
	_inv_tab.text = "Inventory (I)"
	_inv_tab.tooltip_text = "Your bag: food and drink to eat, and clothes to put on. Keyboard: I."
	_inv_tab.custom_minimum_size = Vector2(150, 34)
	_style_flat_button(_inv_tab, Color("#3D6B4A"))
	_inv_tab.pressed.connect(func(): inventory_pressed.emit())
	add_child(_inv_tab)
	# The city map, left of the inventory (0.9.30)
	_map_tab = Button.new()
	_map_tab.text = "City map (M)"
	_map_tab.tooltip_text = "The whole city on one map: streets, parks, toilets, fountains. Click to set a waypoint. Keyboard: M."
	_map_tab.custom_minimum_size = Vector2(150, 34)
	_style_flat_button(_map_tab, Color("#2F5D8A"))
	_map_tab.pressed.connect(func(): map_pressed.emit())
	add_child(_map_tab)
	_layout(false, false)
	_tick()


func _style_flat_button(b: Button, c: Color) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c.lightened(0.15) if state == "hover" else c
		sb.set_corner_radius_all(12)
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		if state == "focus":
			sb.draw_center = false
		b.add_theme_stylebox_override(state, sb)
	for col in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(col, Color.WHITE)


func _label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _app_tile(a: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.custom_minimum_size = Vector2(82, 0)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(60, 60)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.tooltip_text = a[4]
	btn.icon = load("res://assets/icons/%s.svg" % a[0])
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		var c := Color(a[3])
		sb.bg_color = c.lightened(0.12) if state == "hover" else (c.darkened(0.15) if state == "pressed" else c)
		sb.set_corner_radius_all(16)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		if state == "focus":
			sb.draw_center = false
			sb.set_border_width_all(2)
			sb.border_color = Color.WHITE
		btn.add_theme_stylebox_override(state, sb)
	btn.pressed.connect(_launch.bind(a[0]))
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(60, 60)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(btn)
	var badge := Label.new()
	badge.visible = false
	badge.position = Vector2(42, -6)
	badge.add_theme_color_override("font_color", Color.WHITE)
	badge.add_theme_font_size_override("font_size", 13)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("#C62828")   # QA cycle 9 (C-01): was #E53935, 4.23:1 with the white 13 px count; now 5.62:1
	bsb.set_corner_radius_all(10)
	bsb.content_margin_left = 6
	bsb.content_margin_right = 6
	badge.add_theme_stylebox_override("normal", bsb)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(badge)
	_badges[a[0]] = badge
	box.add_child(holder)
	var sv := _label(a[1], 14, Color.WHITE)
	sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	box.add_child(sv)
	var en := _label(a[2], 12, Color("#C9D6EA"))
	en.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(en)
	return box


## Badge (red number) on an app. 0 hides it.
func set_badge(id: String, n: int) -> void:
	if _badges.has(id):
		_badges[id].visible = n > 0
		_badges[id].text = str(n)


func notify_message() -> void:
	_unread += 1
	set_badge("messages", _unread)
	_update_peek()


func toggle() -> void:
	_layout(not is_open, true)


## Esc puts the phone away first. The pause menu opens only when the phone is already away, so one Esc
## does not do both (it used to open the pause menu over the open phone).
func _input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if is_open:
		_layout(false, true)


## The factor for the phone and its tabs: PORTRAIT_SCALE on a portrait window, 1.0 otherwise.
## The viewport's visible rect keeps the window's aspect (stretch expand), so its shape decides.
func _hud_scale() -> float:
	var v := get_viewport_rect().size
	return PORTRAIT_SCALE if v.x < v.y * PORTRAIT_ASPECT else 1.0


func _target() -> Vector2:
	var screen := get_viewport_rect().size
	var k := _hud_scale()
	var y := screen.y - H * k - 44.0 if is_open else screen.y + 20.0
	return Vector2(screen.x - W * k - 14.0, y)


func _layout(open_it: bool, animate: bool) -> void:
	is_open = open_it
	var target := _target()
	if _tween:
		_tween.kill()
	if animate:
		_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_frame, "position", target, 0.28)
	else:
		_frame.position = target
	_update_peek()


func _update_peek() -> void:
	_peek_label.visible = false
	if _tab:
		_tab.visible = not is_open
		_inv_tab.visible = not is_open
		_map_tab.visible = not is_open
		_tab.text = "Phone (P)" if _unread == 0 else "Phone (P) · %d new" % _unread
	_hide_btn.visible = is_open
	_peek_label.text = "Take out phone (P)" if _unread == 0 else "%d new message: take out phone (P)" % _unread


func _on_frame_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not is_open:
		toggle()
		accept_event()


func _launch(id: String) -> void:
	if id == "messages":
		_unread = 0
		set_badge("messages", 0)
	close()
	app_opened.emit(id)


func _process(_delta: float) -> void:
	_tick()
	# Keep it in place when the window is resized (unless it is sliding).
	var k := _hud_scale()
	_frame.scale = Vector2(k, k)
	if _tween == null or not _tween.is_running():
		_frame.position = _target()
	var screen := get_viewport_rect().size
	# Tabs keep their right-hand spacing (14 units from the edge, 160 apart) and their bottom edge (76 up) at any scale.
	var tab_top := screen.y - 76.0 - 34.0 * (k - 1.0)
	for i in range(3):
		var tab: Button = [_tab, _inv_tab, _map_tab][i]
		tab.scale = Vector2(k, k)
		tab.position = Vector2(screen.x - 14.0 - 160.0 * i * k - 150.0 * k, tab_top)


func _tick() -> void:
	# The phone shows the town's clock, the same time as the status bar (0.9.83), once the town exists.
	# Before that it shows the computer's clock.
	if game_hour_source.is_valid():
		var hour := float(game_hour_source.call())
		if hour >= 0.0:
			var game_minute := floori(hour * 60.0)
			if game_minute == _shown_minute:
				return
			_shown_minute = game_minute
			_time.text = Cal.hour_text(hour)
			if game_day_source.is_valid():
				var d: Dictionary = Cal.date_of(int(game_day_source.call()))
				_date.text = "%s %d %s" % [Cal.WEEKDAYS_SV[int(d["weekday"])].substr(0, 3).to_lower(), int(d["day"]), Cal.MONTHS_SV[int(d["month"]) - 1].substr(0, 3)]
			return
	# The clock shows minutes, so the labels are set only when the minute changes (0.9.75). Timezone offsets are
	# whole minutes, so the UTC minute is the local minute.
	var minute := floori(Time.get_unix_time_from_system() / 60.0)
	if minute == _shown_minute:
		return
	_shown_minute = minute
	var t := Time.get_datetime_dict_from_system()
	_time.text = "%02d:%02d" % [t.hour, t.minute]
	_date.text = "%s %d %s" % [DAYS[int(t.weekday)], int(t.day), MONTHS[int(t.month) - 1]]
