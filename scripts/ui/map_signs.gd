# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The picture signs of the maps (0.9.34): a white disc with a coloured rim and a small drawing of the
## place (a cart for a grocery, a cup for a café, a pencil for the school, a red cross for the hospital, and
## so on). The minimap and the city map both draw them, with the same pictures, through `draw_sign`.
## `town_places` and `city_sign` say which places get a sign, so both maps agree.
extends RefCounted

const INK := Color("#1B1B1B")
## Which picture each town building gets (by its id in world.json).
const TOWN_SIGNS := {"station": "train", "shop": "cart", "cafe": "cup", "gym": "dumbbell", "library": "book",
	"sfi": "pencil", "testcenter": "check", "salon": "scissors", "pavilion": "note", "shed": "flower",
	"terminal": "boat"}
## The name written under a town place on the city map (the school is SFI, the free Swedish classes).
const SHORT_NAMES := {"station": "Solberga C", "shop": "Livs", "cafe": "Konditori", "gym": "Gym",
	"library": "Bibliotek", "sfi": "SFI-skolan", "testcenter": "Språkcentrum", "salon": "Frisör",
	"pavilion": "Dansbanan", "shed": "Trädgården", "terminal": "Färjeterminal"}
## Which picture a city door gets (by what the place offers).
const CITY_SIGNS := {"food": "cart", "cafe": "cup", "clothes": "shirt", "furniture": "chair", "books": "book", "flowers": "flower", "bike": "bike",
	"salon": "scissors", "hospital": "hospital", "pharmacy": "cross"}
## The colour of each picture sign.
const COLOURS := {"house": "#2E7D32", "cart": "#1F6FB5", "cup": "#7A4A2A", "train": "#1F4E8C", "dumbbell": "#D2601A",
	"book": "#6A3FA0", "pencil": "#2F6F4F", "check": "#3A4F7A", "scissors": "#B0457A", "note": "#A4553C",
	"flower": "#3F8A3A", "boat": "#1B7C8C", "bike": "#2B6E4E", "shirt": "#8E3B6B", "chair": "#6B5A3A", "hall": "#B8860B",
	"cross": "#1E8A55", "hospital": "#D7001E", "wc": "#1F4E8C", "fountain": "#2A9BD8", "bus": "#1D5FD1", "tram": "#7A3E9D"}
## How much bigger the important places are drawn (0.9.38): your home, the hospital, the groceries, the gym,
## the toilets, the stations, the stops and the ferry are 30% bigger than a café or a clothes shop.
const SIZE_FACTOR := {"house": 1.3, "cross": 1.3, "cart": 1.3, "dumbbell": 1.3, "wc": 1.3, "train": 1.3,
	"bus": 1.3, "tram": 1.3, "boat": 1.3, "hospital": 1.6}
## The bus and tram stops of the lines (transit.gd, LINES), each stop at its place along its line.
const TransitScript := preload("res://scripts/world/transit.gd")
## The legend of the big map (0.9.59): each picture and its name, Swedish first and then English. The order is the order
## the legend lists them in, and only the pictures the game has are here.
const LEGEND := [
	["house", "Ditt hem · your home"], ["hall", "Centrum · town centre"], ["train", "Station · railway station"],
	["bus", "Busshållplats · bus stop"], ["tram", "Spårvagnshållplats · tram stop"], ["cart", "Livs · grocery"],
	["cup", "Konditori · café"], ["shirt", "Klädaffär · clothes shop"], ["chair", "Möbler · furniture shop"],
	["bike", "Cykelbutik · bike shop"], ["scissors", "Frisör · hairdresser"], ["cross", "Apotek · pharmacy"],
	["hospital", "Sjukhus · hospital"], ["dumbbell", "Gym · gym"], ["book", "Bibliotek · library"],
	["pencil", "SFI · Swedish classes"], ["check", "Språkcentrum · language centre"], ["note", "Dansbanan · dance pavilion"],
	["flower", "Gemenskapsträdgården · community garden"], ["boat", "Färjeterminal · ferry terminal"], ["wc", "Toalett · toilet"],
]


## The town's places that have a picture: [{pos: Vector2 (metres), sign: String, name: String}].
static func town_places() -> Array:
	var out: Array = []
	for b in Content.world.get("buildings", []):
		var sign_name := String(TOWN_SIGNS.get(String(b.get("id", "")), ""))
		if sign_name == "":
			continue
		var pos := Vector2(float(b.pos[0]), float(b.pos[1]))
		var name := String(SHORT_NAMES.get(String(b.get("id", "")), String(b.get("sign", ""))))
		out.append({"pos": pos, "sign": sign_name, "name": name})
	return out


## The picture for a city door: your home is a house; a shop, café or hospital has its own sign. "" for none.
static func city_sign(d: Dictionary) -> String:
	if bool(d.get("owner", false)):
		return "house"
	return String(CITY_SIGNS.get(String(d.get("service", "")), ""))


## The legend rows for the big map (0.9.59): [{kind: String, name: String}], in the order of LEGEND.
static func legend_rows() -> Array:
	var out: Array = []
	for row in LEGEND:
		out.append({"kind": String(row[0]), "name": String(row[1])})
	return out


## Every bus and tram stop on the lines (0.9.38): [{pos: Vector2, sign: "bus" or "tram", name: String}].
## A stop shared by several lines (the centre) is listed once. Each stop sits `dist` metres along its
## line from `from` in direction `dir`, the same as the stops in transit.gd.
static func transit_stops() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for line in TransitScript.LINES:
		var start := Vector2(float(line["from"][0]), float(line["from"][1]))
		var dir := Vector2(float(line["dir"][0]), float(line["dir"][1]))
		var sign_name := String(line["kind"])
		for stop in line["stops"]:
			var pos: Vector2 = start + dir * float(stop[1])
			var key := "%d,%d" % [roundi(pos.x), roundi(pos.y)]
			if seen.has(key):
				continue
			seen[key] = true
			out.append({"pos": pos, "sign": sign_name, "name": "Hållplats " + String(stop[0])})
	return out


## The name of the picture sign nearest to `p` (a point on the same map), when it is within `radius`
## pixels. `hits` holds {at: Vector2, name: String} for each sign drawn in the last frame. "" for none.
static func name_near(hits: Array, p: Vector2, radius: float) -> String:
	var best := ""
	var best_d := radius
	for h in hits:
		var at: Vector2 = h["at"]
		var d := at.distance_to(p)
		if d <= best_d:
			best_d = d
			best = String(h["name"])
	return best


static func _poly(ci: CanvasItem, c: Vector2, s: float, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for p in pts:
		var v: Vector2 = p
		out.append(c + v * s)
	ci.draw_colored_polygon(out, col)


static func _box(ci: CanvasItem, c: Vector2, s: float, x: float, y: float, w: float, h: float, col: Color) -> void:
	ci.draw_rect(Rect2(c + Vector2(x, y) * s, Vector2(w, h) * s), col)


static func _ln(ci: CanvasItem, c: Vector2, s: float, a: Vector2, b: Vector2, col: Color, w: float = 1.6) -> void:
	ci.draw_line(c + a * s, c + b * s, col, maxf(1.0, w * s))


static func _dot(ci: CanvasItem, c: Vector2, s: float, p: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c + p * s, r * s, col)


static func _ring(ci: CanvasItem, c: Vector2, s: float, p: Vector2, r: float, col: Color, w: float = 1.4, from: float = 0.0, to: float = TAU) -> void:
	ci.draw_arc(c + p * s, r * s, from, to, 20, col, maxf(1.0, w * s))


## One picture sign: a white disc with a coloured rim and a small drawing of the place.
static func draw_sign(ci: CanvasItem, c: Vector2, kind: String, s0: float) -> void:
	var s: float = s0 * float(SIZE_FACTOR.get(kind, 1.0))
	var col := Color(String(COLOURS.get(kind, "#2F5DA8")))
	var paper := Color("#FFFFFF")
	ci.draw_circle(c, 11.5 * s, col)
	ci.draw_circle(c, 10.0 * s, paper)
	_glyph(ci, c, s, kind, col, paper, false)


## One badge on the big map (0.9.59): a coloured disc with a white rim and the drawing of the place in white, its
## cut-outs in the disc's colour, so it reads from across the map. `s0` is the size: 1.0 is about 15 px across.
static func draw_badge(ci: CanvasItem, c: Vector2, kind: String, s0: float) -> void:
	var s: float = s0 * float(SIZE_FACTOR.get(kind, 1.0))
	var col := Color(String(COLOURS.get(kind, "#2F5DA8")))
	ci.draw_circle(c, 15.0 * s, Color(0.0, 0.0, 0.0, 0.45))
	ci.draw_circle(c, 13.5 * s, Color.WHITE)
	ci.draw_circle(c, 12.0 * s, col)
	_glyph(ci, c, s, kind, Color.WHITE, col, true)


## The drawing of one place. `fg` is its ink and `bg` what is behind it: the paper of a sign, or the disc of a badge.
## `badge` is true on the big map, where the hospital's red disc is already drawn, so only its cross is added.
static func _glyph(ci: CanvasItem, c: Vector2, s: float, kind: String, fg: Color, bg: Color, badge: bool) -> void:
	var col := fg
	var paper := bg
	var g: float = s * 0.92
	match kind:
		"house":
			_poly(ci, c, g, [Vector2(-7.5, -0.5), Vector2(0, -7.5), Vector2(7.5, -0.5)], col)
			_box(ci, c, g, -5.2, -0.5, 10.4, 6.6, col)
			_box(ci, c, g, -1.5, 2.0, 3.0, 4.1, paper)
			_box(ci, c, g, 3.2, -6.4, 1.8, 3.4, col)
		"cart":
			_poly(ci, c, g, [Vector2(-5.2, -3.4), Vector2(6.6, -3.4), Vector2(5.0, 2.4), Vector2(-3.6, 2.4)], col)
			_ln(ci, c, g, Vector2(-7.6, -5.6), Vector2(-5.2, -3.4), col, 1.8)
			_ln(ci, c, g, Vector2(-1.2, -3.4), Vector2(-0.6, 2.4), paper, 1.0)
			_ln(ci, c, g, Vector2(2.6, -3.4), Vector2(2.2, 2.4), paper, 1.0)
			_dot(ci, c, g, Vector2(-2.4, 5.0), 1.6, col)
			_dot(ci, c, g, Vector2(3.6, 5.0), 1.6, col)
		"cup":
			_poly(ci, c, g, [Vector2(-5.4, -1.2), Vector2(3.6, -1.2), Vector2(2.6, 5.6), Vector2(-4.4, 5.6)], col)
			_ring(ci, c, g, Vector2(4.0, 1.6), 2.3, col, 1.5, -PI * 0.5, PI * 0.5)
			_ln(ci, c, g, Vector2(-3.0, -6.6), Vector2(-3.0, -3.2), col, 1.4)
			_ln(ci, c, g, Vector2(-0.6, -7.2), Vector2(-0.6, -3.2), col, 1.4)
			_ln(ci, c, g, Vector2(1.8, -6.6), Vector2(1.8, -3.2), col, 1.4)
		"train":
			_poly(ci, c, g, [Vector2(-5.0, -4.4), Vector2(-3.2, -6.6), Vector2(3.2, -6.6), Vector2(5.0, -4.4), Vector2(5.0, 3.6), Vector2(-5.0, 3.6)], col)
			_box(ci, c, g, -3.6, -4.6, 7.2, 3.6, paper)
			_dot(ci, c, g, Vector2(-2.8, 1.6), 1.1, paper)
			_dot(ci, c, g, Vector2(2.8, 1.6), 1.1, paper)
			_ln(ci, c, g, Vector2(-2.6, 3.6), Vector2(-5.0, 7.0), col, 1.5)
			_ln(ci, c, g, Vector2(2.6, 3.6), Vector2(5.0, 7.0), col, 1.5)
		"dumbbell":
			_ln(ci, c, g, Vector2(-4.4, 0), Vector2(4.4, 0), col, 2.2)
			_box(ci, c, g, -6.2, -4.2, 2.4, 8.4, col)
			_box(ci, c, g, 3.8, -4.2, 2.4, 8.4, col)
			_box(ci, c, g, -7.8, -2.6, 1.4, 5.2, col)
			_box(ci, c, g, 6.4, -2.6, 1.4, 5.2, col)
		"book":
			_poly(ci, c, g, [Vector2(-7.2, -4.2), Vector2(-0.6, -2.6), Vector2(-0.6, 5.2), Vector2(-7.2, 3.6)], col)
			_poly(ci, c, g, [Vector2(0.6, -2.6), Vector2(7.2, -4.2), Vector2(7.2, 3.6), Vector2(0.6, 5.2)], col)
			_ln(ci, c, g, Vector2(-5.6, -1.4), Vector2(-2.0, -0.5), paper, 0.9)
			_ln(ci, c, g, Vector2(2.0, -0.5), Vector2(5.6, -1.4), paper, 0.9)
			_ln(ci, c, g, Vector2(-5.6, 1.0), Vector2(-2.0, 1.9), paper, 0.9)
			_ln(ci, c, g, Vector2(2.0, 1.9), Vector2(5.6, 1.0), paper, 0.9)
		"pencil":
			_poly(ci, c, g, [Vector2(-5.2, 2.2), Vector2(-2.2, 5.2), Vector2(4.4, -1.4), Vector2(1.4, -4.4)], col)
			_poly(ci, c, g, [Vector2(-5.2, 2.2), Vector2(-2.2, 5.2), Vector2(-7.0, 7.0)], INK)
			_poly(ci, c, g, [Vector2(2.4, -5.4), Vector2(5.4, -2.4), Vector2(7.0, -4.0), Vector2(4.0, -7.0)], col.lightened(0.45))
		"check":
			_box(ci, c, g, -5.0, -5.4, 10.0, 12.0, col)
			_box(ci, c, g, -2.2, -7.2, 4.4, 2.8, INK)
			_ln(ci, c, g, Vector2(-3.0, 0.8), Vector2(-0.8, 3.4), paper, 1.9)
			_ln(ci, c, g, Vector2(-0.8, 3.4), Vector2(3.4, -2.4), paper, 1.9)
		"scissors":
			_ring(ci, c, g, Vector2(-3.4, 4.4), 2.3, col, 1.6)
			_ring(ci, c, g, Vector2(3.4, 4.4), 2.3, col, 1.6)
			_ln(ci, c, g, Vector2(-2.2, 2.6), Vector2(4.2, -6.8), col, 1.9)
			_ln(ci, c, g, Vector2(2.2, 2.6), Vector2(-4.2, -6.8), col, 1.9)
		"note":
			_ln(ci, c, g, Vector2(1.8, -6.4), Vector2(1.8, 3.4), col, 1.9)
			_poly(ci, c, g, [Vector2(1.8, -6.8), Vector2(6.6, -4.6), Vector2(6.6, -1.6), Vector2(1.8, -3.8)], col)
			_dot(ci, c, g, Vector2(-0.6, 3.8), 2.8, col)
		"flower":
			_ln(ci, c, g, Vector2(0, 0), Vector2(0, 7.2), Color("#2F7D32"), 1.7)
			_poly(ci, c, g, [Vector2(0, 5.0), Vector2(4.2, 2.6), Vector2(3.4, 5.8)], Color("#2F7D32"))
			for p in [Vector2(0, -5.6), Vector2(-3.4, -3.2), Vector2(3.4, -3.2), Vector2(-2.2, 0.4), Vector2(2.2, 0.4)]:
				var petal: Vector2 = p
				_dot(ci, c, g, petal, 2.4, Color("#E0457B"))
			_dot(ci, c, g, Vector2(0, -2.2), 1.9, Color("#F2C230"))
		"boat":
			_poly(ci, c, g, [Vector2(-7.4, 0.8), Vector2(7.4, 0.8), Vector2(4.8, 5.4), Vector2(-4.8, 5.4)], col)
			_box(ci, c, g, -3.2, -3.0, 6.4, 3.8, col)
			_box(ci, c, g, -0.9, -6.4, 1.9, 3.4, col)
			_box(ci, c, g, -2.2, -2.0, 1.4, 1.4, paper)
			_box(ci, c, g, 0.8, -2.0, 1.4, 1.4, paper)
		"bike":
			_ring(ci, c, g, Vector2(-4.2, 2.8), 2.9, col, 1.4)
			_ring(ci, c, g, Vector2(4.2, 2.8), 2.9, col, 1.4)
			_ln(ci, c, g, Vector2(-4.2, 2.8), Vector2(-1.0, -2.6), col, 1.3)
			_ln(ci, c, g, Vector2(-1.0, -2.6), Vector2(2.8, -2.6), col, 1.3)
			_ln(ci, c, g, Vector2(2.8, -2.6), Vector2(4.2, 2.8), col, 1.3)
			_ln(ci, c, g, Vector2(-1.0, -2.6), Vector2(0.4, 2.8), col, 1.3)
			_ln(ci, c, g, Vector2(0.4, 2.8), Vector2(-4.2, 2.8), col, 1.3)
			_ln(ci, c, g, Vector2(-2.4, -4.0), Vector2(0.4, -4.0), col, 1.5)
			_ln(ci, c, g, Vector2(2.8, -2.6), Vector2(2.0, -5.2), col, 1.3)
		"shirt":
			_poly(ci, c, g, [Vector2(-3.0, -5.6), Vector2(3.0, -5.6), Vector2(7.2, -2.6), Vector2(5.2, 0.4), Vector2(3.6, -0.8),
				Vector2(3.6, 6.0), Vector2(-3.6, 6.0), Vector2(-3.6, -0.8), Vector2(-5.2, 0.4), Vector2(-7.2, -2.6)], col)
			_poly(ci, c, g, [Vector2(-1.6, -5.6), Vector2(1.6, -5.6), Vector2(0, -3.6)], paper)
		"chair":
			_box(ci, c, g, -4.4, -5.6, 8.8, 6.0, col)
			_box(ci, c, g, -6.6, -0.6, 13.2, 4.2, col)
			_box(ci, c, g, -5.6, 3.6, 1.6, 2.6, col)
			_box(ci, c, g, 4.0, 3.6, 1.6, 2.6, col)
		"hall":
			_poly(ci, c, g, [Vector2(-7.4, -2.2), Vector2(0, -7.4), Vector2(7.4, -2.2)], col)
			_box(ci, c, g, -6.8, 4.8, 13.6, 1.9, col)
			for x in [-5.4, -1.1, 3.2]:
				var xf: float = x
				_box(ci, c, g, xf, -1.4, 2.2, 5.6, col)
		"cross":
			# 0.9.60: the pharmacy is a green pill, not a red cross, so it no longer looks like the hospital's cross.
			_ln(ci, c, g, Vector2(-2.26, -2.26), Vector2(2.26, 2.26), col, 6.4)
			_dot(ci, c, g, Vector2(-2.26, -2.26), 3.2, col)
			_dot(ci, c, g, Vector2(2.26, 2.26), 3.2, col)
			_ln(ci, c, g, Vector2(-2.4, 2.4), Vector2(2.4, -2.4), paper, 1.6)
		"hospital":
			# 0.9.39: the hospital is a solid red disc with a thick white cross, bigger than the other signs,
			# so it stands out from the pharmacy's green pill and from everything else on the map.
			if not badge:
				ci.draw_circle(c, 10.0 * s, col)
			_box(ci, c, g, -2.4, -7.0, 4.8, 14.0, Color.WHITE)
			_box(ci, c, g, -7.0, -2.4, 14.0, 4.8, Color.WHITE)
		"wc":
			_box(ci, c, g, -4.6, -6.6, 9.2, 4.2, col)
			_dot(ci, c, g, Vector2(0, 1.2), 4.4, col)
			_dot(ci, c, g, Vector2(0, 1.2), 2.4, paper)
			_box(ci, c, g, -3.0, -2.6, 6.0, 2.6, col)
		"fountain":
			_poly(ci, c, g, [Vector2(0, -7.0), Vector2(3.4, 2.6), Vector2(2.6, 4.8), Vector2(0, 5.6), Vector2(-2.6, 4.8),
				Vector2(-3.4, 2.6)], col)
			_ln(ci, c, g, Vector2(-1.6, 2.4), Vector2(-1.0, 4.0), paper, 1.0)
		"bus":
			_box(ci, c, g, -7.0, -6.0, 14.0, 10.0, col)
			_box(ci, c, g, -5.6, -4.4, 3.2, 3.4, paper)
			_box(ci, c, g, -1.6, -4.4, 3.2, 3.4, paper)
			_box(ci, c, g, 2.4, -4.4, 3.2, 3.4, paper)
			_box(ci, c, g, -7.0, -0.6, 14.0, 0.9, paper)
			_dot(ci, c, g, Vector2(-3.6, 4.8), 1.6, INK)
			_dot(ci, c, g, Vector2(3.6, 4.8), 1.6, INK)
		"tram":
			_box(ci, c, g, -7.0, -4.0, 14.0, 9.0, col)
			_ln(ci, c, g, Vector2(0, -4.0), Vector2(0, -7.4), INK, 1.2)
			_ln(ci, c, g, Vector2(-2.6, -7.4), Vector2(2.6, -7.4), INK, 1.2)
			_box(ci, c, g, -5.6, -2.4, 3.0, 2.6, paper)
			_box(ci, c, g, -1.5, -2.4, 3.0, 2.6, paper)
			_box(ci, c, g, 2.6, -2.4, 3.0, 2.6, paper)
			_dot(ci, c, g, Vector2(-4.2, 6.2), 1.3, INK)
			_dot(ci, c, g, Vector2(4.2, 6.2), 1.3, INK)
		_:
			_dot(ci, c, g, Vector2.ZERO, 4.0, col)
