# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Draws the real city plan: the ground, the river, the old town, the grid of streets, and each block in
## the colour of its kind (houses, parks, the campus, the mall, the car showroom, the track, the creek, and
## so on). The same kinds that city.gd builds (City.block_kind), so the map shows what is really there.
## Used by the city map (big_map.gd) and by the minimap (minimap.gd).
extends RefCounted

const City := preload("res://scripts/world/city.gd")
const MetroScript := preload("res://scripts/world/metro.gd")

const COL_GROUND := Color("#CFE3C4")
const COL_ROAD := Color("#6F6F74")
const COL_AVENUE := Color("#9A5448")
const COL_WATER := Color("#8FC3E8")
const COL_TOWN := Color("#EBD9B0")
const COL_TOWN_EDGE := Color("#8C7A55")
const INK := Color("#1B1B1B")
const HALO := Color(1.0, 1.0, 1.0, 0.85)
## The dark palette of the big map (0.9.59): dark ground and water, dark roads with light edges, and muted blocks.
const GTA_GROUND := Color("#3B4639")
const GTA_ROAD := Color("#262A30")
const GTA_CASING := Color("#7C838C")
const GTA_AVENUE := Color("#4A3834")
const GTA_WATER := Color("#27506A")
const GTA_TOWN := Color("#5E574B")
const GTA_TOWN_EDGE := Color("#D9CFB8")
const GTA_INK := Color.WHITE
const GTA_HALO := Color(0.0, 0.0, 0.0, 0.8)

## The fill of each kind of block.
const FILL := {
	"houses": "#E6DCC8", "park": "#B6D9A0", "metro": "#A8A193", "fuel": "#8E8A82", "charge": "#B9CFB9",
	"hospital": "#F4F4F4", "uni_hall": "#E4D3AE", "uni_library": "#E4D3AE", "uni_quad": "#A8D39A",
	"uni_science": "#D5E0E6", "mall": "#C9C2B4", "dealer": "#C9CED6", "track": "#E8A07A", "creek": "#8FC9A0",
	"forest": "#5E9A58", "office": "#B0BFCB", "church": "#D8CFB8", "memorial": "#CFC6B2",
	"minicentrum": "#E3D6BC", "skyscraper": "#8FA5B5", "parkhus": "#C7CCD4",
}
## A darker footprint drawn inside the block for the bigger buildings.
const FOOTPRINT := {
	"houses": "#CDBEA2", "uni_hall": "#C4A46E", "uni_library": "#C4A46E", "uni_science": "#8FAABB",
	"mall": "#A39B8F", "dealer": "#AEB6C1", "office": "#7F98AA", "church": "#A89D86", "memorial": "#BDB6A5",
	"hospital": "#D9D9D9", "minicentrum": "#CDBF9F",
}
## The name written on the map, once for each kind (or each station).
const NAMES := {
	"uni_hall": "Universitetet", "mall": "Köpcentrum", "dealer": "Bilhandel", "track": "Friidrottsbanan",
	"creek": "Ån", "forest": "Skogen", "office": "Kontor", "church": "Kyrkan", "memorial": "Minnesmärket",
	"minicentrum": "Lokal centrum", "skyscraper": "Skyskrapa", "parkhus": "P-hus",
	"hospital": "Sjukhus", "fuel": "Bensin", "charge": "Laddning",
}
const DISTRICT_INK := Color(0.12, 0.28, 0.14, 0.55)


static func _col(name: String) -> Color:
	return Color(String(FILL.get(name, "#FFFFFF")))


## Draws the plan through `to_px` (a Callable from world metres, as a Vector2 of x and z, to pixels) for the
## part of the world in `view`. With `labels`, it writes the names of the places and the districts, with
## `font`. `districts` is a list of dictionaries with a name and a rect [x, z, w, h].
static func draw(ci: CanvasItem, font: Font, to_px: Callable, view: Rect2, labels: bool, districts: Array, gta: bool = false) -> void:
	var lim := float(City.LIMIT) * float(City.PITCH)
	var half_road := float(City.ROAD) * 0.5
	ci.draw_rect(_rect(to_px, view.position, view.end), GTA_GROUND if gta else COL_GROUND)
	ci.draw_rect(_rect(to_px, City.RIVER.position, City.RIVER.end), GTA_WATER if gta else COL_WATER)
	# The big map (gta) draws a light edge along every street first, so the dark roads read against the blocks (0.9.59)
	if gta:
		for i in range(-City.LIMIT, City.LIMIT + 1):
			var cx := City.line_x(i)
			ci.draw_rect(_rect(to_px, Vector2(cx - half_road - 0.8, -lim), Vector2(cx + half_road + 0.8, lim)), GTA_CASING)
			var cz := City.line_z(i)
			ci.draw_rect(_rect(to_px, Vector2(-lim, cz - half_road - 0.8), Vector2(lim, cz + half_road + 0.8)), GTA_CASING)
	# The streets: a band of road along every grid line, and the tram avenue in its own colour
	# Each street sits on its own line (City.line_x, City.line_z), which may be a few metres off the grid
	var road_col: Color = GTA_ROAD if gta else COL_ROAD
	var avenue_col: Color = GTA_AVENUE if gta else COL_AVENUE
	for i in range(-City.LIMIT, City.LIMIT + 1):
		var x := City.line_x(i)
		ci.draw_rect(_rect(to_px, Vector2(x - half_road, -lim), Vector2(x + half_road, lim)), road_col)
		var z := City.line_z(i)
		var colour := avenue_col if i == City.AVENUE_K else road_col
		ci.draw_rect(_rect(to_px, Vector2(-lim, z - half_road), Vector2(lim, z + half_road)), colour)
	# The blocks, each in its kind's colour, with a footprint for the buildings
	for i in range(-City.LIMIT, City.LIMIT):
		for j in range(-City.LIMIT, City.LIMIT):
			var kind := City.block_kind(i, j)
			if kind == "none":
				continue
			var rect := City.block_rect(i, j)
			if not view.intersects(rect):
				continue
			ci.draw_rect(_rect(to_px, rect.position, rect.end), _col_gta(kind) if gta else _col(kind))
			if kind == "track":
				_track(ci, to_px, rect.get_center().x, rect.get_center().y)
			elif kind == "creek":
				_creek(ci, to_px, rect)
			elif kind == "park" or kind == "uni_quad" or kind == "forest":
				_lawn_dots(ci, to_px, rect)
			elif FOOTPRINT.has(kind):
				var m := 4.0 if kind != "houses" else 3.0
				var fill := Color(String(FOOTPRINT[kind]))
				if gta:
					fill = fill.lerp(GTA_GROUND, 0.5)
				ci.draw_rect(_rect(to_px, rect.position + Vector2(m, m), rect.end - Vector2(m, m)), fill)
	# The old town, with its edge
	var town: Rect2 = City.TOWN
	ci.draw_rect(_rect(to_px, town.position, town.end), GTA_TOWN if gta else COL_TOWN)
	var a: Vector2 = to_px.call(town.position)
	var b: Vector2 = to_px.call(town.end)
	ci.draw_rect(Rect2(a, b - a), GTA_TOWN_EDGE if gta else COL_TOWN_EDGE, false, 1.5)
	if labels and font != null:
		draw_names(ci, font, to_px, view, districts, gta)



## The names of the town, the districts and the blocks. A caller that puts its icons on top (the big map)
## calls this after them, so the icons do not cover the names.
static func draw_names(ci: CanvasItem, font: Font, to_px: Callable, view: Rect2, districts: Array, gta: bool = false) -> void:
	var town: Rect2 = City.TOWN
	var ink: Color = GTA_INK if gta else INK
	var halo: Color = GTA_HALO if gta else HALO
	var taken: Array = []   # the boxes of the names already drawn: a name that would sit on one is left out
	if font != null:
		_fit_label(ci, font, to_px.call(town.get_center()), "Gamla stan", 13, ink, halo, taken)
		for d in districts:
			var r: Array = d.rect
			var c: Vector2 = to_px.call(Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5))
			_fit_label(ci, font, c, String(d.get("name", "")), 19, GTA_INK if gta else DISTRICT_INK, halo, taken)
		for i in range(-City.LIMIT, City.LIMIT):
			for j in range(-City.LIMIT, City.LIMIT):
				var block_k := City.block_kind(i, j)
				var text := ""
				if block_k == "metro":
					var k := MetroScript.station_at(Vector2i(i, j))
					text = String(MetroScript.STATIONS[k]["name"])
				elif block_k == "minicentrum":
					text = String(City.MINI_NAMES.get(Vector2i(i, j), "Lokal centrum"))   # each square has its own name (0.9.39)
				elif NAMES.has(block_k):
					text = String(NAMES[block_k])
				if text == "":
					continue
				var centre := City.block_rect(i, j).get_center()
				if view.has_point(centre):
					_fit_label(ci, font, to_px.call(centre), text, 12, ink, halo, taken)


## A world rectangle from two corners, in pixels.
static func _rect(to_px: Callable, p0: Vector2, p1: Vector2) -> Rect2:
	var a: Vector2 = to_px.call(p0)
	var b: Vector2 = to_px.call(p1)
	return Rect2(a, b - a)


## Text with a halo (white on the normal map, dark on the big map), so it reads over the streets.
## A name, unless it would sit on a name already drawn (the boxes are kept in `taken`). Town and district names
## come first, so the small block names are the ones left out when they crowd.
static func _fit_label(ci: CanvasItem, font: Font, at: Vector2, text: String, size: int, col: Color, halo_col: Color, taken: Array) -> void:
	var w: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size)
	var box := Rect2(at.x - w.x * 0.5 - 3.0, at.y - w.y * 0.8 - 3.0, w.x + 6.0, w.y + 6.0)
	for t in taken:
		if (t as Rect2).intersects(box):
			return
	taken.append(box)
	_label(ci, font, at, text, size, col, halo_col)


static func _label(ci: CanvasItem, font: Font, at: Vector2, text: String, size: int, col: Color, halo_col: Color = HALO) -> void:
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		ci.draw_string(font, at + d, text, HORIZONTAL_ALIGNMENT_CENTER, -1, size, halo_col)
	ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, -1, size, col)


## A block's colour on the big map: its kind's colour, muted towards the ground (0.9.59).
static func _col_gta(name: String) -> Color:
	return _col(name).lerp(GTA_GROUND, 0.5)


## The red track and its infield, as a ring of short strokes along the track's centre.
static func _track(ci: CanvasItem, to_px: Callable, cx: float, cz: float) -> void:
	var inner := Color("#B6D9A0")
	var ring := 40
	for k in ring:
		var p := _ring_point(cx, cz, float(k) / float(ring))
		var px: Vector2 = to_px.call(p)
		ci.draw_circle(px, 2.2, Color("#C4553B"))
	var c: Vector2 = to_px.call(Vector2(cx, cz))
	ci.draw_circle(c, 3.5, inner)


## A point on the track's centre line (a stadium of half-length 9 m and radius 5.4 m).
static func _ring_point(cx: float, cz: float, t: float) -> Vector2:
	var half_len := 9.0
	var r := 5.4
	var straight := 2.0 * half_len
	var arc := PI * r
	var perim := 2.0 * straight + 2.0 * arc
	var s := fposmod(t * perim, perim)
	if s < straight:
		return Vector2(cx - half_len + s, cz - r)
	s -= straight
	if s < arc:
		var a := -PI * 0.5 + s / r
		return Vector2(cx + half_len + cos(a) * r, cz + sin(a) * r)
	s -= arc
	if s < straight:
		return Vector2(cx + half_len - s, cz + r)
	s -= straight
	var b := PI * 0.5 + s / r
	return Vector2(cx - half_len + cos(b) * r, cz + sin(b) * r)


## The stream of the creek park: a blue wavy line across the block.
static func _creek(ci: CanvasItem, to_px: Callable, rect: Rect2) -> void:
	var cz := rect.get_center().y
	var steps := 20
	for k in steps:
		var t := float(k) / float(steps - 1)
		var p := Vector2(rect.position.x + 2.0 + t * (rect.size.x - 4.0), cz + 6.0 * sin(t * TAU * 1.5))
		ci.draw_circle(to_px.call(p), 2.4, Color("#4D9DE0"))


## A few small dots for trees, so a park or a wood reads as green.
static func _lawn_dots(ci: CanvasItem, to_px: Callable, rect: Rect2) -> void:
	var dark := Color("#6E9F5B")
	for k in 6:
		for m in 6:
			var p := rect.position + Vector2(4.0 + float(k) * (rect.size.x - 8.0) / 5.0, 4.0 + float(m) * (rect.size.y - 8.0) / 5.0)
			ci.draw_circle(to_px.call(p), 1.4, dark)
