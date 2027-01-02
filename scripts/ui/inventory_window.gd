# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The inventory (Väska · Inventory), like a game's bag (0.9.29). Your food and drink, and your clothes, sit
## in slots, each with a picture of the thing. Your character stands in the middle: drag it to turn it all
## the way round, and scroll to zoom. Eat, drink, put clothes on or take them off from here.
## Opened with I, from the Progress menu, or from the Inventory button by the phone.
extends "res://scripts/ui/ui_window.gd"

const CuteCharacter := preload("res://scripts/world/cute_character.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

const COLS := 5                  # slots per row in the grid
const MIN_SLOTS := 15            # the grid always shows at least this many slots, empty ones too
const SLOT := Vector2(92, 92)
const BODY_SIZE := Vector2(70, 84)
const BODY_SLOTS := ["shirt", "trousers", "shoes", "hat"]
const BODY_NAMES := {"shirt": "Tröja · shirt", "trousers": "Byxor · trousers", "shoes": "Skor · shoes", "hat": "Mössa · hat"}
const PICTO_DIR := "res://assets/pictograms/"
const DEFAULT_LOOK := {"skin": "#F3CDB0", "hair": "#5B3A29", "shirt": "#5DADE2", "hair_style": "short"}

var _tab: String = "food"        # "food", "clothes" or "use" (medicine and washing things): what the grid shows
var _sel_kind: String = ""       # "food", "clothes" or "body" for the thing you picked
var _sel_id: String = ""         # its id (a body slot's name for "body")
var _message: String = ""        # what the last action said
var _preview: Node3D
var _camera: Camera3D
var _zoom: float = 3.0           # metres from the character
var _grid: GridContainer
var _body_row: HBoxContainer
var _tab_food: Button
var _tab_clothes: Button
var _tab_use: Button
var _title: Label
var _info: Label
var _action: Button
var _says: Label
var _dragging := false           # the left button is held on the character (0.9.39)
var _drag_last_x := 0            # the pointer's screen x at the last frame of the drag
var _shown_sig := ""             # what the window showed at its last refresh (see _signature)


func _init() -> void:
	super("Väska · Inventory", Vector2i(900, 640))
	# 0.9.39: the window fits the game window when it opens (see open()), so it may be smaller than its
	# contents. Its contents then scroll sideways, instead of the window running off the right edge.
	wrap_controls = false
	min_size = Vector2i(560, 420)
	(body.get_parent() as ScrollContainer).horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	row.add_child(_build_character_column())
	row.add_child(_build_items_column())
	Life.changed.connect(_on_changed)
	Life.look_changed.connect(_on_look)


## Opens the inventory with what you have now (the game calls this).
func start() -> void:
	_preview.build(_current_look())
	_refresh()
	open()


## Opens the window at 900 by 640, or smaller when the game window is smaller, so the whole window is on
## screen without dragging it (0.9.39).
func open() -> void:
	var vp := get_tree().root.get_visible_rect().size
	popup_centered(Vector2i(mini(900, int(vp.x) - 40), mini(640, int(vp.y) - 90)))
	grab_focus()


# ----------------------------------------------------------------- layout

func _build_character_column() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(300, 0)
	col.add_theme_constant_override("separation", 8)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(300, 340)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.tooltip_text = "Drag to turn the character all the way round. Scroll to zoom in and out."
	svc.gui_input.connect(_on_preview_input)
	col.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	svc.add_child(sv)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#FFF4E6")
	env.ambient_light_energy = 0.9
	we.environment = env
	sv.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, 160.0, 0.0)
	sun.light_energy = 1.1
	sv.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 36.0
	sv.add_child(_camera)
	_preview = CuteCharacter.new()
	sv.add_child(_preview)
	_aim_camera()
	var hint := Label.new()
	hint.text = "Drag to turn · scroll to zoom"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", UiTheme.MUTED)
	col.add_child(hint)
	_body_row = HBoxContainer.new()
	_body_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_body_row.add_theme_constant_override("separation", 6)
	col.add_child(_body_row)
	return col


func _build_items_column() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	# A flow box: the three tabs wrap onto a second row when the window is narrow (0.9.83), instead of running off it
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 8)
	tabs.add_theme_constant_override("v_separation", 6)
	_tab_food = _tab_button("Mat och dryck · Food", group)
	_tab_food.pressed.connect(_show_tab.bind("food"))
	tabs.add_child(_tab_food)
	_tab_clothes = _tab_button("Kläder · Clothes", group)
	_tab_clothes.pressed.connect(_show_tab.bind("clothes"))
	tabs.add_child(_tab_clothes)
	# Toothbrush, toothpaste and medicine are used, not eaten (0.9.52): their own tab
	_tab_use = _tab_button("Använd · Use", group)
	_tab_use.pressed.connect(_show_tab.bind("use"))
	tabs.add_child(_tab_use)
	col.add_child(tabs)
	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	col.add_child(_grid)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 6)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_title)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 58)
	details.add_child(_info)
	_action = Button.new()
	_action.custom_minimum_size = Vector2(170, 36)
	_action.pressed.connect(_on_action)
	details.add_child(_action)
	_says = Label.new()
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.add_theme_color_override("font_color", UiTheme.ACCENT)
	details.add_child(_says)
	col.add_child(details)
	return col


func _tab_button(text: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = Vector2(200, 36)
	return b


# ----------------------------------------------------------------- filling

func _refresh() -> void:
	_tab_food.button_pressed = _tab == "food"
	_tab_clothes.button_pressed = _tab == "clothes"
	_tab_use.button_pressed = _tab == "use"
	_fill_grid()
	_fill_body()
	_fill_details()
	_shown_sig = _signature()


## Everything the window shows, as one text. Life.changed comes every frame (Life.tick), and rebuilding the slots each
## frame freed the slot a press had begun on, so its click never came (0.9.95: food and care things could not be
## selected). The window is rebuilt only when this text changes.
func _signature() -> String:
	var text := "%s|%s|%s|%s|%s|%s" % [_tab, _sel_kind, _sel_id, _message, str(Life.worn), str(Life.owned_clothes)]
	for it in _food_items():
		text += "|f%s:%d" % [String(it.get("id", "")), int(it.get("count", 0))]
	for it in _use_items():
		text += "|u%s:%d" % [String(it.get("id", "")), int(it.get("count", 0))]
	return text


func _fill_grid() -> void:
	for c in _grid.get_children():
		c.queue_free()
	var items: Array = _food_items() if _tab == "food" else (_use_items() if _tab == "use" else _clothes_items())
	var slots: int = maxi(MIN_SLOTS, items.size() + COLS)
	slots = int(ceil(float(slots) / float(COLS))) * COLS
	for k in slots:
		if k < items.size():
			var it: Dictionary = items[k]
			var count: int = int(it.get("count", 1))
			var caption: String = String(it.get("name", ""))
			if String(it.get("kind", "")) == "food" or String(it.get("kind", "")) == "use":
				caption = "%s ×%d" % [caption, count]
			_grid.add_child(_slot(String(it.get("kind", "")), String(it.get("id", "")), caption,
				String(it.get("id", "")), SLOT, _is_selected(String(it.get("kind", "")), String(it.get("id", "")))))
		else:
			_grid.add_child(_slot("", "", "", "", SLOT, false))


func _fill_body() -> void:
	for c in _body_row.get_children():
		c.queue_free()
	for slot in BODY_SLOTS:
		var worn: String = String(Life.worn.get(slot, ""))
		var caption: String = _item_name(worn) if worn != "" else String(BODY_NAMES.get(slot, slot)).split(" · ")[0]
		_body_row.add_child(_slot("body", slot, caption, worn, BODY_SIZE, _is_selected("body", slot)))


## One slot: a framed square with the picture of the thing and its name. An empty slot has no picture.
func _slot(kind: String, id: String, caption: String, pic_id: String, size: Vector2, on: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.clip_contents = true
	var edge: Color = UiTheme.ACCENT if on else UiTheme.BORDER
	b.add_theme_stylebox_override("normal", UiTheme.box(Color("#FFFDF7") if kind != "" else Color("#ECE9E2"),
		edge, 3 if on else 1, 6, 4, 4))
	b.add_theme_stylebox_override("hover", UiTheme.box(Color("#EEF4FC"), UiTheme.ACCENT, 2, 6, 4, 4))
	b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.ACCENT_LIGHT, UiTheme.ACCENT, 2, 6, 4, 4))
	if kind == "":
		b.disabled = true
		return b
	var pic := TextureRect.new()
	pic.texture = picture(pic_id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.offset_bottom = -24.0
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	var cap := Label.new()
	cap.text = caption
	cap.add_theme_font_size_override("font_size", 12)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.clip_text = true
	cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_top = -22.0
	cap.offset_bottom = -3.0
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	b.tooltip_text = caption
	b.pressed.connect(_select.bind(kind, id))
	return b


func _fill_details() -> void:
	_says.text = _message
	var it: Dictionary = _selected_item()
	if it.is_empty():
		_title.text = "Choose something from the slots"
		_info.text = "Food and drink are used up when you eat or drink them. Toothpaste, medicine and other care things are used with Use. Clothes are worn, and the ones on your body show on your character."
		_action.visible = false
		return
	var kind: String = String(it.get("kind", ""))
	if kind == "food":
		var data: Dictionary = it.get("data", {})
		var hunger: int = int(data.get("hunger", 0))
		var thirst: int = int(data.get("thirst", 0))
		var energy: int = int(data.get("energy", 0))
		_title.text = "%s · %s" % [String(it.get("name", "")), String(data.get("name_en", ""))]
		_info.text = "You have %d. Hunger +%d, thirst +%d, energy +%d." % [int(it.get("count", 0)), hunger, thirst, energy]
		# Only the items marked "drink" in data/sv/life.json are drunk; everything else is eaten (0.9.48:
		# strawberries used to say Drink because they are thirsty too)
		_action.text = "Drink" if bool(data.get("drink", false)) else "Eat"
		_action.visible = true
	elif kind == "use":
		var data3: Dictionary = it.get("data", {})
		_title.text = "%s · %s" % [String(it.get("name", "")), String(data3.get("name_en", ""))]
		_info.text = "You have %d. Health +%d. Washing and taking care of yourself helps your health, and so how you look." % [int(it.get("count", 0)), int(data3.get("health", 0))]
		_action.text = "Use"
		_action.visible = true
	elif kind == "clothes":
		var data2: Dictionary = it.get("data", {})
		var slot: String = String(data2.get("slot", ""))
		var on: bool = String(Life.worn.get(slot, "")) == String(it.get("id", ""))
		_title.text = "%s · %s" % [String(it.get("name", "")), String(data2.get("name_en", ""))]
		var note: String = "You are wearing it." if on else "Not on yet."
		_info.text = "Goes on: %s. %s" % [String(BODY_NAMES.get(slot, slot)), note]
		_action.text = "Take off" if on else "Equip"
		_action.visible = true
	else:
		var worn: String = String(it.get("worn", ""))
		var slot_name: String = String(BODY_NAMES.get(String(it.get("id", "")), ""))
		if worn == "":
			_title.text = "%s · nothing on" % slot_name
			_info.text = "Clothes you buy and equip show here. Buy them in the second-hand shop, then equip them from the list."
			_action.visible = false
		else:
			_title.text = "%s · %s" % [_item_name(worn), slot_name]
			_info.text = "Worn now. Take it off to put it back in your bag."
			_action.text = "Take off"
			_action.visible = true


# ----------------------------------------------------------------- things

func _food_items() -> Array:
	var out: Array = []
	for id in Life.stock.keys():
		var n: int = int(Life.stock[id])
		if n <= 0 or _is_care(String(id)):
			continue
		var food: Dictionary = Life.find_food(String(id))
		out.append({"kind": "food", "id": String(id), "name": String(food.get("name", id)), "count": n, "data": food})
	return out


## Medicine and washing things (toothbrush, toothpaste, pills): in the cupboard at home, used with Use (0.9.52).
func _use_items() -> Array:
	var out: Array = []
	for id in Life.stock.keys():
		var n: int = int(Life.stock[id])
		if n <= 0 or not _is_care(String(id)):
			continue
		var item: Dictionary = Life.find_food(String(id))
		out.append({"kind": "use", "id": String(id), "name": String(item.get("name", id)), "count": n, "data": item})
	return out


func _is_care(id: String) -> bool:
	return not _item_in(Life.catalog("pharmacy"), id).is_empty()


func _clothes_items() -> Array:
	var out: Array = []
	var clothes: Array = Life.catalog("clothes")
	for id in Life.owned_clothes:
		var item: Dictionary = _item_in(clothes, String(id))
		out.append({"kind": "clothes", "id": String(id), "name": String(item.get("name", id)), "count": 1, "data": item})
	return out


## The thing you picked, read again from the game each time, so it is {} once it is gone.
func _selected_item() -> Dictionary:
	if _sel_kind == "":
		return {}
	if _sel_kind == "body":
		var worn: String = String(Life.worn.get(_sel_id, ""))
		return {"kind": "body", "id": _sel_id, "worn": worn}
	var list: Array = _food_items() if _sel_kind == "food" else (_use_items() if _sel_kind == "use" else _clothes_items())
	for it in list:
		if String(it.get("id", "")) == _sel_id:
			return it
	return {}


func _is_selected(kind: String, id: String) -> bool:
	return kind == _sel_kind and id == _sel_id and kind != ""


func _item_name(id: String) -> String:
	var item: Dictionary = _item_in(Life.catalog("clothes"), id)
	return String(item.get("name", id))


func _item_in(list: Array, id: String) -> Dictionary:
	for it in list:
		if it is Dictionary and String(it.get("id", "")) == id:
			return it
	return {}


## The picture of an item (its pictogram), or null when there is none.
static func picture(id: String) -> Texture2D:
	if id == "":
		return null
	var path: String = PICTO_DIR + id + ".svg"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _current_look() -> Dictionary:
	var doc: Dictionary = Storage.get_doc("character")
	return DEFAULT_LOOK if doc.is_empty() else doc


# ----------------------------------------------------------------- input

func _show_tab(which: String) -> void:
	_tab = which
	_sel_kind = ""
	_sel_id = ""
	_message = ""
	_refresh()


func _select(kind: String, id: String) -> void:
	_sel_kind = kind
	_sel_id = id
	_message = ""
	_refresh()


func _on_action() -> void:
	var it: Dictionary = _selected_item()
	if it.is_empty():
		return
	var kind: String = String(it.get("kind", ""))
	var id: String = String(it.get("id", ""))
	var result: String = ""
	if kind == "food" or kind == "use":
		result = Life.eat_from_stock(id)
	elif kind == "clothes":
		var slot: String = String(it.get("data", {}).get("slot", ""))
		var on: bool = String(Life.worn.get(slot, "")) == id
		result = Life.take_off(slot) if on else Life.wear(id)
	elif kind == "body":
		result = Life.take_off(id)
	_message = result
	_refresh()


func _on_changed() -> void:
	if visible and _signature() != _shown_sig:
		_refresh()


func _on_look(look: Dictionary) -> void:
	if _preview != null:
		_preview.build(look)
	if visible:
		_refresh()


## Dragging turns the character. The drag is followed from the pointer's position on the screen, not from
## events in the small preview box, so it does not stop when the pointer leaves the box (0.9.39).
## About 520 pixels of drag is a full turn, and there is no limit.
func _process(_delta: float) -> void:
	if not _dragging:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false
		return
	var x := DisplayServer.mouse_get_position().x
	if _preview != null:
		# 0.9.44: 1.5 degrees per pixel, so 180 degrees is about 120 px (a little over an inch on a 96 dpi screen).
		(_preview as CuteCharacter).turn_by(float(x - _drag_last_x) * deg_to_rad(1.5))
	_drag_last_x = x


func _on_preview_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		_dragging = true
		_drag_last_x = DisplayServer.mouse_get_position().x
		return
	if mb != null and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(1.6, _zoom - 0.25)
			_aim_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(5.0, _zoom + 0.25)
			_aim_camera()


func _aim_camera() -> void:
	if _camera == null:
		return
	var pos := Vector3(0.0, 1.1, -_zoom)
	var target := Vector3(0.0, 0.95, 0.0)
	_camera.transform = Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)
