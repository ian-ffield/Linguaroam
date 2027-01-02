# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The city map (0.9.29, restyled in 0.9.59 after a GTA V map): a dark full-screen map of the whole city, with its
## streets, blocks, parks, stations and named places. Each place with a picture has a coloured badge with a white
## drawing on it: the town's places, the bus and tram stops, the public toilets (WC), and the shops, cafés and bike
## shops you have passed. A legend on the right lists every badge (click a row to find the nearest one on the map),
## a key bar runs along the bottom, the scale and the district name are bottom left, and a crosshair marks the middle.
## You are an arrow; the waypoint is a pin. Opened from View > City map, with M, or from the Map app on the phone.
##   Left click: set the waypoint · Right click: clear it · Drag or arrows: move the map · Wheel or PgUp/PgDn: zoom
##   C: centre on you (the map follows you until you move it) · M or Esc: close
extends Window

const CityPlan := preload("res://scripts/ui/city_plan.gd")
const MapSigns := preload("res://scripts/ui/map_signs.gd")
const Fonts := preload("res://scripts/core/fonts.gd")

const EXTENT := 480.0            # metres from the middle of the map to its edge: the city is about ±400 m
const ZOOM_MIN := 0.8
const ZOOM_MAX := 3.2
const ZOOM_STEP := 1.15          # one wheel notch, or one PgUp or PgDn press
const PAN_STEP := 70.0           # pixels that one arrow key press moves the map
const LABEL_ZOOM := 2.2          # from this zoom every named badge gets its name written under it
const BADGE_SIZE := 0.95         # the size of a badge on the map (about 15 px across, bigger for the important places)
const FRAME := Color("#0E141A")  # the dark background
const PANEL := Color(0.05, 0.07, 0.09, 0.94)
const PANEL_EDGE := Color("#2C3640")
const ROW_HOVER := Color(1.0, 1.0, 1.0, 0.10)
const KEYCAP := Color("#243040")
const BAR_BG := Color(0.04, 0.05, 0.07, 0.96)
const INK_LIGHT := Color("#EEF2F6")
const INK_DIM := Color("#AEB8C3")
const FLASH_COL := Color("#FFD54A")
const PIN_COL := Color("#E040FB")
const YOU_COL := Color("#E53935")
const INK := Color("#1B1B1B")
# The legend on the right, and the key bar along the bottom (0.9.59)
const LEGEND_W := 300.0
const LEGEND_TOP := 48.0         # the first row's top, in pixels from the top of the window
const ROW_H := 30.0
const ROWS_PER_PAGE := 13
const LEGEND_BADGE := 0.7
const BAR_H := 34.0
# The key bar: the key, then what it does. Listed in the order the bar shows them.
const KEYS := [["Wheel · PgUp PgDn", "zoom"], ["Drag · arrows", "move"], ["Left click", "waypoint"],
	["Right click", "clear"], ["C", "centre on me"], ["M · Esc", "close"]]
# A click sets the waypoint only once the time for a second click has passed, so a double click
# does not leave a waypoint behind from its first click (0.9.54). 0 = nothing waiting.
const DOUBLE_CLICK_WAIT_MS := 350
const NOTICE_MS := 2600
const FLASH_MS := 3000

var _world = null                # the world (untyped: it has the city, the player, the waypoint and the street things)
var _canvas: Canvas              # the window's surface: the legend and the key bar
var _area: MapArea               # the map itself, clipped to the space left of the legend and above the key bar
var _font: Font
var _zoom: float = 1.0
var _centre: Vector2 = Vector2.ZERO    # metres (x and z) at the middle of the map
var _follow: bool = true         # the map follows you until you drag it or pick a legend row
var _pressed: bool = false
var _ignore_until: int = 0        # clicks before this time (ms) do nothing: the click that opened the map (0.9.52)
var _moved: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _press_centre: Vector2 = Vector2.ZERO
var _pending_at: int = 0
var _pending_metres: Vector2 = Vector2.ZERO
var _stops: Array = []           # the bus and tram stops (map_signs.gd, transit_stops)
var _hits: Array = []            # the badges drawn in the last frame, for the hover name: [{at: Vector2, name: String}]
var _signs: Array = []           # every badge on the map: [{kind, pos, name, label}] (see _signs_now)
var _signs_doors: Array = []     # the list of known doors that _signs was made from
var _signs_valid: bool = false
var _legend_page: int = 0
var _legend_hover: int = -1      # the legend row under the mouse, or -1
var _flash_at: Vector2 = Vector2.ZERO    # the badge that a legend click just found, ringed for a moment
var _flash_until: int = 0
var _notice: String = ""         # a short message, such as "No hospital on the map yet"
var _notice_until: int = 0
var _signs_version: int = 0      # counts the rebuilds of _signs, so a change to the badges shows in the key (0.9.75)
var _drawn_key: Array = []       # what the last frame was drawn from (0.9.75): the map is redrawn only when this changes


## The window's surface: the frame, the legend and the key bar. The map (MapArea) sits on top of it.
class Canvas extends Control:
	var map          # the map window (untyped: it has the map's own drawing methods)

	func _draw() -> void:
		map.draw_chrome(self)

	func _gui_input(ev: InputEvent) -> void:
		map.panel_input(ev)


## The map itself: clipped to the space left of the legend and above the key bar.
class MapArea extends Control:
	var map

	func _draw() -> void:
		map.draw_map(self)

	func _gui_input(ev: InputEvent) -> void:
		map.canvas_input(ev)

	## The name of the badge under the mouse (0.9.38), shown after a short pause.
	func _get_tooltip(at_position: Vector2) -> String:
		return String(map.tooltip_at(at_position))


func _init() -> void:
	title = "Karta · City map"
	transient = true
	exclusive = false
	wrap_controls = false
	visible = false
	close_requested.connect(hide)
	_canvas = Canvas.new()
	_canvas.map = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.mouse_exited.connect(_on_canvas_exited)
	add_child(_canvas)
	_area = MapArea.new()
	_area.map = self
	_area.anchor_left = 0.0
	_area.anchor_top = 0.0
	_area.anchor_right = 1.0
	_area.anchor_bottom = 1.0
	_area.offset_right = -LEGEND_W
	_area.offset_bottom = -BAR_H
	_area.clip_contents = true
	_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.add_child(_area)
	_font = Fonts.load_font("res://assets/fonts/FreeSerif.ttf")
	_stops = MapSigns.transit_stops()


func setup(world) -> void:
	_world = world
	_signs_valid = false


## Opens the map full screen, centred on you.
func open_map() -> void:
	var vs: Vector2i = get_tree().root.size
	_follow = true
	_zoom = 1.0
	popup_centered(vs)
	grab_focus()
	# Double-clicking the small map opened this map under the mouse, so the second click would
	# have set a waypoint by accident (0.9.52). Clicks are ignored for a moment after opening.
	_ignore_until = Time.get_ticks_msec() + 600
	_pending_at = 0


func _process(_delta: float) -> void:
	if not visible:
		_drawn_key = []
		return
	if _pending_at > 0 and Time.get_ticks_msec() >= _pending_at:
		_pending_at = 0
		if _world != null:
			_world.set_waypoint(_pending_metres)
	if _follow and _player_at() != null:
		_centre = _player_at()
	# Redraw only when something the map shows has changed (0.9.75). The map used to be redrawn every frame, even
	# when it stood still. While the flash ring or a notice is showing, it is redrawn every frame, and the frame
	# after it runs out is drawn once more, because the key changes then.
	var key: Array = _draw_key()
	if key == _drawn_key and not _timed_mark_on():
		return
	_drawn_key = key
	_area.queue_redraw()
	_canvas.queue_redraw()


## Everything the map and its legend are drawn from. Two frames with the same key draw the same picture. The flash
## ring and the notice are in it as on or off, so the frame after one runs out is drawn once more to clear it.
func _draw_key() -> Array:
	var yaw: float = 0.0
	if _world != null and _world.player != null:
		yaw = float(_world.player.rotation.y)
	var wp: Variant = null
	if _world != null and _world.has_waypoint:
		wp = _world.waypoint
	# Rebuilds the badge list first if the known doors changed, so the version below is current. The draw
	# may be skipped, so it cannot be left to rebuild the list.
	var badge_count: int = _signs_now().size()
	return [_centre, _zoom, _follow, _area.size, _canvas.size, _legend_hover, _legend_page,
		_player_at(), yaw, wp, badge_count, _signs_version, _flash_at, _notice, _timed_mark_on()]


## True while the flash ring or a notice is showing. The map is redrawn every frame then, because they move on by time.
func _timed_mark_on() -> bool:
	var now: int = Time.get_ticks_msec()
	return now < _flash_until or now < _notice_until


## Keys while the map is open: M or Esc closes it, C centres it on you, PgUp and PgDn zoom,
## and the arrow keys move the map.
func _input(ev: InputEvent) -> void:
	if not visible:
		return
	var k := ev as InputEventKey
	if k == null or not k.pressed:
		return
	var code := k.keycode
	if code == KEY_M or code == KEY_ESCAPE:
		if k.is_echo():
			return
		hide()
	elif code == KEY_C:
		if k.is_echo():
			return
		_follow = true
	elif code == KEY_PAGEUP:
		_zoom_by(ZOOM_STEP)
	elif code == KEY_PAGEDOWN:
		_zoom_by(1.0 / ZOOM_STEP)
	elif code == KEY_LEFT:
		_pan(Vector2(-1.0, 0.0))
	elif code == KEY_RIGHT:
		_pan(Vector2(1.0, 0.0))
	elif code == KEY_UP:
		_pan(Vector2(0.0, -1.0))
	elif code == KEY_DOWN:
		_pan(Vector2(0.0, 1.0))
	else:
		return
	get_viewport().set_input_as_handled()


# ----------------------------------------------------------------- input on the map

## Mouse input over the map itself.
func canvas_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null:
		_mouse_button(mb)
		return
	var mm := ev as InputEventMouseMotion
	if mm == null:
		return
	_legend_hover = -1
	if _pressed:
		if mm.position.distance_to(_press_pos) > 4.0:
			_moved = true
		if _moved:
			_follow = false
			_centre = _press_centre - (mm.position - _press_pos) / _scale()


func _mouse_button(mb: InputEventMouseButton) -> void:
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
		_zoom_by(ZOOM_STEP)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
		_zoom_by(1.0 / ZOOM_STEP)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			# A double click, or a click just after the map opened, is not a waypoint (0.9.52)
			if mb.double_click:
				_pending_at = 0          # the second click of a double click: the first one sets nothing
				return
			if Time.get_ticks_msec() < _ignore_until:
				return
			_pressed = true
			_moved = false
			_press_pos = mb.position
			_press_centre = _centre
		else:
			var was_pressed: bool = _pressed
			_pressed = false
			if was_pressed and not _moved and _world != null:
				_pending_metres = _to_metres(mb.position)
				_pending_at = Time.get_ticks_msec() + DOUBLE_CLICK_WAIT_MS
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and _world != null:
		_world.clear_waypoint()


## Mouse input over the legend and the key bar (the window's surface outside the map).
func panel_input(ev: InputEvent) -> void:
	var mm := ev as InputEventMouseMotion
	if mm != null:
		_legend_hover = _legend_index_at(mm.position)
		_canvas.queue_redraw()
		return
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var p: Vector2 = mb.position
	if _prev_rect().has_point(p):
		_legend_page = maxi(0, _legend_page - 1)
	elif _next_rect().has_point(p):
		_legend_page = mini(_legend_pages() - 1, _legend_page + 1)
	else:
		var idx := _legend_index_at(p)
		if idx >= 0:
			_jump_to_kind(idx)
	_canvas.queue_redraw()


func _on_canvas_exited() -> void:
	_legend_hover = -1
	_canvas.queue_redraw()


func _zoom_by(factor: float) -> void:
	_zoom = clampf(_zoom * factor, ZOOM_MIN, ZOOM_MAX)


func _pan(dir: Vector2) -> void:
	_follow = false
	_centre += dir * PAN_STEP / _scale()


## Centres the map on the nearest badge of the kind a legend row shows (nearest to you, or to the middle of
## the map when you have no position), and rings it for a moment. Says so when there is none on the map yet.
func _jump_to_kind(idx: int) -> void:
	var rows: Array = MapSigns.legend_rows()
	var row: Dictionary = rows[idx]
	var kind := String(row["kind"])
	var parts: PackedStringArray = String(row["name"]).split(" · ")
	var label: String = parts[parts.size() - 1]
	var origin: Vector2 = _centre
	var me = _player_at()
	if me != null:
		origin = me
	var found := false
	var target := Vector2.ZERO
	var best_d: float = INF
	for s in _signs_now():
		if String(s["kind"]) != kind:
			continue
		var pos: Vector2 = s["pos"]
		var d: float = pos.distance_to(origin)
		if d < best_d:
			best_d = d
			target = pos
			found = true
	if not found:
		_say("No " + label + " on the map yet")
		return
	_follow = false
	_centre = target
	_zoom = maxf(_zoom, 2.0)
	_flash_at = target
	_flash_until = Time.get_ticks_msec() + FLASH_MS


func _say(text: String) -> void:
	_notice = text
	_notice_until = Time.get_ticks_msec() + NOTICE_MS


# ----------------------------------------------------------------- the legend's layout

func _legend_left() -> float:
	return _canvas.size.x - LEGEND_W


func _legend_pages() -> int:
	return ceili(float(MapSigns.legend_rows().size()) / float(ROWS_PER_PAGE))


func _pager_y() -> float:
	return LEGEND_TOP + float(ROWS_PER_PAGE) * ROW_H + 10.0


func _prev_rect() -> Rect2:
	return Rect2(_legend_left() + 14.0, _pager_y(), 70.0, 28.0)


func _next_rect() -> Rect2:
	return Rect2(_canvas.size.x - 84.0, _pager_y(), 70.0, 28.0)


## The index in the legend of the row under `p` on the current page, or -1 for none.
func _legend_index_at(p: Vector2) -> int:
	if p.x < _legend_left() or p.y < LEGEND_TOP:
		return -1
	var k := int((p.y - LEGEND_TOP) / ROW_H)
	if k < 0 or k >= ROWS_PER_PAGE:
		return -1
	var idx := _legend_page * ROWS_PER_PAGE + k
	if idx >= MapSigns.legend_rows().size():
		return -1
	return idx


# ----------------------------------------------------------------- coordinates

## Pixels per metre: the whole city fits the shorter side of the map at zoom 1.
func _scale() -> float:
	var s: Vector2 = _area.size
	return maxf(0.01, minf(s.x, s.y) / (2.0 * EXTENT)) * _zoom


func _to_px(p: Vector2) -> Vector2:
	return _area.size * 0.5 + (p - _centre) * _scale()


func _to_metres(px: Vector2) -> Vector2:
	return _centre + (px - _area.size * 0.5) / _scale()


## Your position in metres, or null when there is no player yet. Inside a building it is the doorstep: the rooms lie
## far outside the town.
func _player_at() -> Variant:
	if _world == null or _world.player == null:
		return null
	var pp: Vector3 = _world.doorstep() if _world.is_inside() else _world.player.position
	return Vector2(pp.x, pp.z)


# ----------------------------------------------------------------- the badges

## Every badge on the map, in metres. The list is kept until the known doors change, because the map asks for it
## every frame: the list of doors is a new array only when a chunk is built or dropped.
func _signs_now() -> Array:
	if _world == null:
		return []
	var doors: Array = []
	if _world.city != null:
		doors = _world.city.known_doors()
	if not _signs_valid or not is_same(doors, _signs_doors):
		_signs = _gather_signs(doors)
		_signs_doors = doors
		_signs_valid = true
		_signs_version += 1
	return _signs


func _gather_signs(doors: Array) -> Array:
	var out: Array = []
	out.append({"kind": "hall", "pos": Vector2.ZERO, "name": "Centrum", "label": false})
	for pl in MapSigns.town_places():
		out.append({"kind": String(pl["sign"]), "pos": pl["pos"], "name": String(pl["name"]), "label": true})
	for st in _stops:
		out.append({"kind": String(st["sign"]), "pos": st["pos"], "name": String(st["name"]), "label": false})
	if _world != null:
		for it in _world.street_things:
			if String(it.get("action", "")) != "toilet":
				continue
			var p: Vector3 = it.get("pos", Vector3.ZERO)
			out.append({"kind": "wc", "pos": Vector2(p.x, p.z), "name": "Toalett (WC)", "label": false})
	var has_bike := false
	for d in doors:
		var sign_name := MapSigns.city_sign(d)
		if sign_name == "":
			continue
		if String(d.get("service", "")) == "bike":
			has_bike = true
		var fp: Vector3 = d.front
		out.append({"kind": sign_name, "pos": Vector2(fp.x, fp.z), "name": String(d.get("name", "")), "label": sign_name == "bike"})
	# The starter bike shop is always there, but its block may not be built yet: then it is marked where it will stand (0.9.59)
	if _world != null and _world.city != null and not has_bike:
		var bp: Vector3 = _world.city.starter_bike_place()
		out.append({"kind": "bike", "pos": Vector2(bp.x, bp.z), "name": "Cykelbutiken", "label": true})
	return out


# ----------------------------------------------------------------- drawing

## The map: the ground and the streets, then the badges, your arrow and the waypoint, and the marks on top.
func draw_map(c: Control) -> void:
	_hits.clear()
	var box: Vector2 = c.size
	c.draw_rect(Rect2(Vector2.ZERO, box), FRAME)
	var half: Vector2 = box * 0.5 / _scale()
	var view := Rect2(_centre - half, half * 2.0)
	var districts: Array = Content.world.get("districts", [])
	CityPlan.draw(c, _font, Callable(self, "_to_px"), view, false, districts, true)
	_draw_signs(c)
	# The names last: the icons used to cover the district and place names (they are the map's labels)
	CityPlan.draw_names(c, _font, Callable(self, "_to_px"), view, districts, true)
	_draw_waypoint(c)
	_draw_player(c)
	_draw_crosshair(c)
	_draw_flash(c)
	_draw_notice(c)
	_draw_scale_and_district(c)


## The window's own surface: the frame, the legend on the right and the key bar along the bottom.
func draw_chrome(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), FRAME)
	_draw_legend(c)
	_draw_key_bar(c)


## Each badge that is on the map: a coloured disc with its drawing, and its name under it where it has one.
func _draw_signs(c: Control) -> void:
	var rect := Rect2(Vector2(-40.0, -40.0), c.size + Vector2(80.0, 80.0))
	var labels: Array = []
	for s in _signs_now():
		var pos: Vector2 = s["pos"]
		var at: Vector2 = _to_px(pos)
		if not rect.has_point(at):
			continue
		var kind := String(s["kind"])
		var tag := String(s["name"])
		MapSigns.draw_badge(c, at, kind, BADGE_SIZE)
		_hits.append({"at": at, "name": tag})
		if tag != "" and (bool(s["label"]) or _zoom >= LABEL_ZOOM):
			labels.append({"at": at, "name": tag})
	for item in labels:
		var at_l: Vector2 = item["at"]
		CityPlan._label(c, _font, at_l + Vector2(0.0, 27.0), String(item["name"]), 12, CityPlan.GTA_INK, CityPlan.GTA_HALO)


## The name of the badge under the mouse, as drawn in the last frame (0.9.38). "" when there is none.
func tooltip_at(p: Vector2) -> String:
	return MapSigns.name_near(_hits, p, 18.0)


func _draw_waypoint(c: Control) -> void:
	if _world == null or not _world.has_waypoint:
		return
	var wp: Vector2 = _world.waypoint
	var at: Vector2 = _to_px(wp)
	c.draw_circle(at, 9.0, PIN_COL)
	c.draw_arc(at, 12.0, 0.0, TAU, 18, Color.WHITE, 2.0)
	var me = _player_at()
	if me != null:
		var km: String = "%d m" % int(round(me.distance_to(wp)))
		CityPlan._label(c, _font, at + Vector2(0.0, -18.0), km, 14, Color.WHITE, CityPlan.GTA_HALO)


func _draw_player(c: Control) -> void:
	var me = _player_at()
	if me == null:
		return
	var at: Vector2 = _to_px(me)
	var yaw: float = float(_world.player.rotation.y)
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var s := 1.5
	c.draw_colored_polygon(PackedVector2Array([at + fwd * 17.0 * s, at + side * 9.0 * s - fwd * 8.0 * s, at - side * 9.0 * s - fwd * 8.0 * s]), INK)
	c.draw_colored_polygon(PackedVector2Array([at + fwd * 14.0 * s, at + side * 6.0 * s - fwd * 6.0 * s, at - side * 6.0 * s - fwd * 6.0 * s]), YOU_COL)


## The centre mark: four short white arms with a gap in the middle (0.9.59).
func _draw_crosshair(c: Control) -> void:
	var m: Vector2 = c.size * 0.5
	var col := Color(1.0, 1.0, 1.0, 0.85)
	c.draw_line(m + Vector2(-16.0, 0.0), m + Vector2(-5.0, 0.0), col, 1.5)
	c.draw_line(m + Vector2(5.0, 0.0), m + Vector2(16.0, 0.0), col, 1.5)
	c.draw_line(m + Vector2(0.0, -16.0), m + Vector2(0.0, -5.0), col, 1.5)
	c.draw_line(m + Vector2(0.0, 5.0), m + Vector2(0.0, 16.0), col, 1.5)


## A ring round the badge a legend click has just found, for a moment.
func _draw_flash(c: Control) -> void:
	if Time.get_ticks_msec() >= _flash_until:
		return
	var at: Vector2 = _to_px(_flash_at)
	c.draw_arc(at, 22.0, 0.0, TAU, 32, FLASH_COL, 2.5)


func _draw_notice(c: Control) -> void:
	if _notice == "" or Time.get_ticks_msec() >= _notice_until:
		return
	var w: float = _font.get_string_size(_notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var box := Rect2(c.size.x * 0.5 - w * 0.5 - 14.0, c.size.y - 56.0, w + 28.0, 30.0)
	c.draw_rect(box, PANEL)
	c.draw_rect(box, PANEL_EDGE, false, 1.0)
	c.draw_string(_font, box.position + Vector2(14.0, 21.0), _notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK_LIGHT)


## Bottom left: the scale bar, and above it the name of the district you are in (or the middle of the map is in).
func _draw_scale_and_district(c: Control) -> void:
	var px_per_m: float = _scale()
	var metres := 25.0
	for candidate in [25.0, 50.0, 100.0, 200.0, 500.0]:
		if candidate * px_per_m <= 160.0:
			metres = candidate
	var h: float = c.size.y
	var base := Vector2(16.0, h - 16.0)
	var bar_len: float = metres * px_per_m
	c.draw_line(base, base + Vector2(bar_len, 0.0), Color.WHITE, 3.0)
	c.draw_line(base + Vector2(0.0, -6.0), base, Color.WHITE, 2.0)
	c.draw_line(base + Vector2(bar_len, -6.0), base + Vector2(bar_len, 0.0), Color.WHITE, 2.0)
	c.draw_string(_font, base + Vector2(0.0, -10.0), "%d m" % int(metres), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	var focus: Vector2 = _centre
	var me = _player_at()
	if me != null:
		focus = me
	var where := _district_at(focus)
	if where != "":
		var label := where.to_upper()
		var w: float = _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var box := Rect2(16.0, h - 80.0, w + 24.0, 30.0)
		c.draw_rect(box, Color(0.0, 0.0, 0.0, 0.7))
		c.draw_string(_font, box.position + Vector2(12.0, 21.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


## The name of the smallest district that holds the point `p` (metres), or "" for none.
func _district_at(p: Vector2) -> String:
	var best := ""
	var best_area: float = INF
	for d in Content.world.get("districts", []):
		var r: Array = d.rect
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		if rect.has_point(p) and rect.get_area() < best_area:
			best_area = rect.get_area()
			best = String(d.get("name", ""))
	return best


## The legend: a header, one row per badge with its name (Swedish, then English), and the pager at the bottom.
func _draw_legend(c: Control) -> void:
	var left := _legend_left()
	var h: float = c.size.y - BAR_H
	c.draw_rect(Rect2(left, 0.0, LEGEND_W, h), PANEL)
	c.draw_line(Vector2(left, 0.0), Vector2(left, h), PANEL_EDGE, 1.0)
	c.draw_string(_font, Vector2(left + 14.0, 30.0), "Legend · Teckenförklaring", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK_LIGHT)
	c.draw_line(Vector2(left + 10.0, 40.0), Vector2(left + LEGEND_W - 10.0, 40.0), PANEL_EDGE, 1.0)
	var rows: Array = MapSigns.legend_rows()
	var first := _legend_page * ROWS_PER_PAGE
	for k in range(ROWS_PER_PAGE):
		var idx := first + k
		if idx >= rows.size():
			break
		var row: Dictionary = rows[idx]
		var y := LEGEND_TOP + float(k) * ROW_H
		if idx == _legend_hover:
			c.draw_rect(Rect2(left + 6.0, y + 2.0, LEGEND_W - 12.0, ROW_H - 4.0), ROW_HOVER)
		MapSigns.draw_badge(c, Vector2(left + 26.0, y + ROW_H * 0.5), String(row["kind"]), LEGEND_BADGE)
		c.draw_string(_font, Vector2(left + 48.0, y + ROW_H * 0.5 + 5.0), String(row["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_LIGHT)
	var pages := _legend_pages()
	_keycap(c, _prev_rect(), "Prev", _legend_page > 0)
	_keycap(c, _next_rect(), "Next", _legend_page < pages - 1)
	c.draw_string(_font, Vector2(left, _pager_y() + 19.0), "%d / %d" % [_legend_page + 1, pages], HORIZONTAL_ALIGNMENT_CENTER, LEGEND_W, 14, INK_DIM)


## A button for the pager: a key cap that is dim when there is no page that way.
func _keycap(c: Control, box: Rect2, text: String, enabled: bool) -> void:
	c.draw_rect(box, KEYCAP if enabled else FRAME)
	c.draw_rect(box, PANEL_EDGE, false, 1.0)
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var col: Color = INK_LIGHT if enabled else INK_DIM
	c.draw_string(_font, box.position + Vector2(box.size.x * 0.5 - w * 0.5, 19.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


## The control keys along the bottom: each key in a cap, then what it does.
func _draw_key_bar(c: Control) -> void:
	var y: float = c.size.y - BAR_H
	c.draw_rect(Rect2(0.0, y, c.size.x, BAR_H), BAR_BG)
	c.draw_line(Vector2(0.0, y), Vector2(c.size.x, y), PANEL_EDGE, 1.0)
	var x := 14.0
	for pair in KEYS:
		var key: String = pair[0]
		var action: String = pair[1]
		var kw: float = _font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var box := Rect2(x, y + 7.0, kw + 12.0, 20.0)
		c.draw_rect(box, KEYCAP)
		c.draw_rect(box, PANEL_EDGE, false, 1.0)
		c.draw_string(_font, box.position + Vector2(6.0, 15.0), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_LIGHT)
		x = box.end.x + 7.0
		c.draw_string(_font, Vector2(x, y + 22.0), action, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_DIM)
		x += _font.get_string_size(action, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 24.0
