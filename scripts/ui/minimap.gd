# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A small map in the bottom left corner. It is centred on you and moves as you
## walk; north is up, and the arrow shows the way you face. It draws the
## streets, the river, the buildings of the town and a picture sign for each
## place: a house for your home, a shopping cart for a grocery store, a cup for
## a café, a train for the station, a dumbbell for the gym, a book for the
## library, and so on. Your home and the town centre stay on the edge of the
## map when they are far away, so you always know which way they are.
extends Control

const City := preload("res://scripts/world/city.gd")

var SIZE := 204.0               # the map's size in pixels (the city map is a separate window: see big_map.gd)
const DEFAULT_METRES := 120.0   # how far from you the map reaches by default (the full map reaches further)
const MIN_METRES := 45.0        # zoomed in as far as this (0.9.75: scroll over the map to zoom)
const MAX_METRES := 300.0       # zoomed out as far as this
const ZOOM_STEP := 1.25         # one scroll notch
var metres := DEFAULT_METRES    # how far the map reaches now: smaller is closer (the zoom)
const INK := Color("#1B1B1B")
const CityPlan := preload("res://scripts/ui/city_plan.gd")
const Fonts := preload("res://scripts/core/fonts.gd")
const MapSigns := preload("res://scripts/ui/map_signs.gd")
const SMALL_DISTRICTS := ["torget", "stationen", "kolonin", "parken", "hamnen", "skogen"]

signal wants_full_map           # the small map was clicked: open the city map (see big_map.gd)
var _world = null             # the world (untyped: it has the city and the player)
var _buildings: Array = []     # [{pos: Vector2, size: Vector2}]
var _places: Array = []        # [{pos: Vector2, sign: String}]
var _stops: Array = []         # the bus and tram stops (map_signs.gd, transit_stops)
var _hits: Array = []          # the signs drawn in the last frame, for the hover name: [{at: Vector2, name: String}]
var _districts: Array = []     # [{rect: Rect2}]
var _home := Vector2.ZERO       # your home: first where it is known to be built, then its real door
var _has_home := false         # the real door has been found
var _font: Font
var _mini_me := Vector2.ZERO
var _mini_k := 1.0
var _mini_mid := Vector2.ZERO
var _pan := Vector2.ZERO        # the map is centred on you plus this, in metres: zooming keeps the point under the pointer still
var _reset_rect := Rect2()      # the "Reset view" button, when the view is zoomed or panned (empty otherwise)
var _drawn_key: Array = []      # what the last drawing was made from: refresh() only redraws when it changes


func setup(world) -> void:
	_world = world
	custom_minimum_size = Vector2(SIZE, SIZE)
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 14.0
	offset_right = 14.0 + SIZE
	offset_bottom = -44.0
	offset_top = -44.0 - SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	visibility_changed.connect(func() -> void: _drawn_key = [])     # shown again: draw it again
	# Your home is the first house on the north side of block (2, 0) of the city (see city.gd, _forced_kind)
	var home_rect := City.block_rect(2, 0)
	_home = home_rect.position + Vector2(5.0, -0.7)
	var data: Dictionary = Content.world
	for b in data.get("buildings", []):
		var pos := Vector2(float(b.pos[0]), float(b.pos[1]))
		var size := Vector2(float(b["size"][0]), float(b["size"][1]))
		_buildings.append({"pos": pos, "size": size})
	_places = MapSigns.town_places()
	_stops = MapSigns.transit_stops()
	for d in data.get("districts", []):
		if SMALL_DISTRICTS.has(String(d.get("id", ""))):
			var r: Array = d.rect
			_districts.append({"rect": Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))})


## Converts world metres to pixels on this map (centred on the player).
func _mini_px(p: Vector2) -> Vector2:
	return _mini_mid + (p - _mini_me) * _mini_k


func _draw() -> void:
	if _world == null or _world.player == null:
		return
	_find_home()
	_hits.clear()
	# What the map is centred on: you, plus the pan that zooming with the pointer left (0.9.75). Every
	# picture below is placed relative to `me`, so it follows the centre.
	var you_at := Vector2(_world.player.position.x, _world.player.position.z)
	var me := you_at + _pan
	var k: float = (SIZE * 0.5 - 8.0) / metres
	var mid := Vector2(SIZE * 0.5, SIZE * 0.5)
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color("#DDE5D4"))
	if _font == null:
		_font = Fonts.load_font("res://assets/fonts/FreeSerif.ttf")
	# The real city plan: the ground, river, streets, and each block in its kind's colour (see city_plan.gd)
	_mini_me = me
	_mini_k = k
	_mini_mid = mid
	var view := Rect2(me - Vector2(metres, metres), Vector2(metres, metres) * 2.0)
	CityPlan.draw(self, _font, Callable(self, "_mini_px"), view, false, [])
	# Shops in the city streets around you
	if _world.city != null:
		for d in _world.city.loaded_doors():
			var sign_name := String(MapSigns.CITY_SIGNS.get(String(d.get("service", "")), ""))
			if sign_name == "" or bool(d.get("owner", false)):
				continue
			var fp: Vector3 = d.front
			var c: Vector2 = mid + (Vector2(fp.x, fp.z) - me) * k
			if _on_map(c, 8.0):
				MapSigns.draw_sign(self, c, sign_name, 0.72)
				_hits.append({"at": c, "name": String(d.get("name", ""))})
	for pl in _places:
		var c: Vector2 = mid + (pl.pos - me) * k
		if _on_map(c, 10.0):
			MapSigns.draw_sign(self, c, String(pl["sign"]), 1.0)
			_hits.append({"at": c, "name": String(pl["name"])})
	# The bus and tram stops (0.9.38): a bus or a tram picture at each stop
	for st in _stops:
		var sc: Vector2 = mid + (st.pos - me) * k
		if _on_map(sc, 10.0):
			MapSigns.draw_sign(self, sc, String(st["sign"]), 0.62)
			_hits.append({"at": sc, "name": String(st["name"])})
	# Public toilets (WC): a picture for each, so you can find them. The fountains have no picture on the
	# map (0.9.39); the WCs and the fountains in the centre are still there.
	for it in _world.street_things:
		var action: String = String(it.get("action", ""))
		if action != "toilet":
			continue
		var at3: Vector3 = it.get("pos", Vector3.ZERO)
		var ac: Vector2 = mid + (Vector2(at3.x, at3.z) - me) * k
		if _on_map(ac, 8.0):
			MapSigns.draw_sign(self, ac, "wc", 0.62)
			_hits.append({"at": ac, "name": "Toalett (WC)"})
	# The town centre and your home are always shown: on the edge when far away
	var centre_at: Vector2 = _keep_on_map(mid + (Vector2.ZERO - me) * k)
	MapSigns.draw_sign(self, centre_at, "hall", 1.0)
	_hits.append({"at": centre_at, "name": "Centrum"})
	var home_at: Vector2 = _keep_on_map(mid + (_home - me) * k)
	MapSigns.draw_sign(self, home_at, "house", 1.0)
	_hits.append({"at": home_at, "name": "Ditt hem"})
	# Your waypoint: a pin on the map, or on the edge of the map when it lies beyond it
	if _world.has_waypoint:
		var wp: Vector2 = _world.waypoint
		var wc := _keep_on_map(mid + (wp - me) * k)
		draw_circle(wc, 5.5, Color("#E040FB"))
		draw_arc(wc, 8.0, 0.0, TAU, 16, Color.WHITE, 1.5)
	# You: a dot, and an arrow for the way you face. You are not at the centre once the map is panned.
	var you := mid + (you_at - me) * k
	var yaw := float(_world.player.rotation.y)
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([you + fwd * 14.0, you + side * 7.0 - fwd * 6.0, you - side * 7.0 - fwd * 6.0]), INK)
	draw_colored_polygon(PackedVector2Array([you + fwd * 11.0, you + side * 4.6 - fwd * 4.2, you - side * 4.6 - fwd * 4.2]), Color("#E53935"))
	# North mark and frame
	draw_colored_polygon(PackedVector2Array([Vector2(SIZE - 14.0, 6.0), Vector2(SIZE - 9.0, 16.0), Vector2(SIZE - 19.0, 16.0)]), INK)
	draw_rect(Rect2(Vector2(1.0, 1.0), Vector2(SIZE - 2.0, SIZE - 2.0)), Color("#2F5DA8"), false, 2.0)
	_draw_zoom_controls()


## The zoom readout (bottom left) and, when the view is zoomed or panned, a "Reset view" button (top left).
func _draw_zoom_controls() -> void:
	var font_size := 13
	var readout := "×%.1f" % (DEFAULT_METRES / metres)
	draw_rect(Rect2(6.0, SIZE - 28.0, 52.0, 22.0), Color(1.0, 1.0, 1.0, 0.88))
	draw_string(_font, Vector2(12.0, SIZE - 12.0), readout, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
	_reset_rect = Rect2()
	if _is_zoomed():
		_reset_rect = Rect2(6.0, 6.0, 98.0, 22.0)
		draw_rect(_reset_rect, Color(1.0, 1.0, 1.0, 0.88))
		draw_string(_font, Vector2(12.0, 22.0), "Reset view", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)


## The name of the picture under the mouse (0.9.38): a shop, a stop, the toilet, your home ...
func _get_tooltip(at_position: Vector2) -> String:
	return MapSigns.name_near(_hits, at_position, 14.0)


## The mouse over the map: the wheel zooms it (and is used up here, so the 3D camera does not zoom too), a click on
## "Reset view" restores the default view, any other left click opens the city map, and a right click clears the waypoint.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or _world == null:
		return
	accept_event()
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_at(mb.position, 1.0 / ZOOM_STEP)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_at(mb.position, ZOOM_STEP)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		if _reset_rect.has_area() and _reset_rect.has_point(mb.position):
			reset_view()
		else:
			wants_full_map.emit()          # a left click opens the city map
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_world.clear_waypoint()


func _is_zoomed() -> bool:
	return _pan != Vector2.ZERO or absf(metres - DEFAULT_METRES) > 0.01


## Zooms by `factor` (below 1 is closer), keeping the point under the pointer where it is on the map (0.9.75).
func _zoom_at(at: Vector2, factor: float) -> void:
	var mid := Vector2(SIZE * 0.5, SIZE * 0.5)
	var you_at := Vector2(_world.player.position.x, _world.player.position.z)
	var old_k: float = (SIZE * 0.5 - 8.0) / metres
	var under: Vector2 = (you_at + _pan) + (at - mid) / old_k       # the world point under the pointer now
	metres = clampf(metres * factor, MIN_METRES, MAX_METRES)
	var new_k: float = (SIZE * 0.5 - 8.0) / metres
	var centre: Vector2 = under - (at - mid) / new_k                # where the centre must be to keep it there
	_pan = centre - you_at
	queue_redraw()


## Back to the default view: centred on you, at the default zoom.
func reset_view() -> void:
	_pan = Vector2.ZERO
	metres = DEFAULT_METRES
	queue_redraw()


## Called every frame by main.gd. The map is only drawn again when something it shows has changed: you walked or
## turned, the view was zoomed or panned, the waypoint moved, or more of the city has been built around you.
func refresh() -> void:
	if _world == null or _world.player == null:
		return
	var p: Vector3 = _world.player.position
	var doors := 0
	if _world.city != null:
		doors = _world.city.loaded_doors().size()
	var key: Array = [p.x, p.z, _world.player.rotation.y, _pan.x, _pan.y, metres, _world.has_waypoint, _world.waypoint, doors, _has_home]
	if key != _drawn_key:
		_drawn_key = key
		queue_redraw()


## One street of the city grid, drawn in the parts that are not in the old town.
func _street(a: Vector2, b: Vector2, me: Vector2, k: float, mid: Vector2, road: float, town: Rect2, horizontal: bool) -> void:
	var col := Color("#FAFAF5")
	var fixed: float = a.y if horizontal else a.x
	var inside_town: bool = (fixed > town.position.y and fixed < town.end.y) if horizontal else (fixed > town.position.x and fixed < town.end.x)
	if not inside_town:
		draw_line(mid + (a - me) * k, mid + (b - me) * k, col, road)
		return
	if horizontal:
		draw_line(mid + (a - me) * k, mid + (Vector2(town.position.x, fixed) - me) * k, col, road)
		draw_line(mid + (Vector2(town.end.x, fixed) - me) * k, mid + (b - me) * k, col, road)
	else:
		draw_line(mid + (a - me) * k, mid + (Vector2(fixed, town.position.y) - me) * k, col, road)
		draw_line(mid + (Vector2(fixed, town.end.y) - me) * k, mid + (b - me) * k, col, road)


func _on_map(c: Vector2, margin: float) -> bool:
	return c.x >= margin and c.y >= margin and c.x <= SIZE - margin and c.y <= SIZE - margin


## A point pulled back onto the map when it is outside it.
func _keep_on_map(c: Vector2) -> Vector2:
	return Vector2(clampf(c.x, 13.0, SIZE - 13.0), clampf(c.y, 13.0, SIZE - 13.0))


# ------------------------------------------------------------ picture signs

## The starter home is built with the streets around it: its exact door is used once it is near.
func _find_home() -> void:
	if _has_home or _world.city == null:
		return
	for d in _world.city.loaded_doors():
		if bool(d.get("owner", false)):
			var fp: Vector3 = d.front
			_home = Vector2(fp.x, fp.z)
			_has_home = true
			return
