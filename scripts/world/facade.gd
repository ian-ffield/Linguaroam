# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The outside of a city house above its shop floor: walls with painted shading, windows with
## frames and sills, balconies, flower boxes, a cornice, a real roof (pitched, mansard or flat)
## with dormers and chimneys, the door, the awning and the strip of shade at the foot of the wall.
##
## city.gd decides what a house is (its size, colour, floors, shop) and calls house() here to
## draw it. `detail` scales the work: 0 for the Low graphics level (flat frames, no small
## parts), 1 for Medium, 2 for High and Ultra (frames that stand out from the wall, balcony
## bars, hoods, shutters, planters).
##
## Written in the plain subset of GDScript that tools/preview/gd2py.py can run, so the houses
## can be drawn and tested without Godot (tools/preview/preview_city.py, tools/test_geometry.py):
## no `:=`, loops over range(), no integer division, no match. `g` and `panes` are mesh builders
## (scripts/world/geo.gd): `g` takes the walls and solid parts, `panes` the window glass.
extends RefCounted

const FLOOR_H: float = 3.2
const WIN_Y: float = 1.78            # an upper window's middle, above its floor
const WIN_HW: float = 0.5            # half its width
const WIN_HH: float = 0.76           # half its height
const SHOP_SILL: float = 1.28        # the sill of a shop window (as in city.gd)
const SHOP_HEAD: float = 2.52        # the underside of the lintel over it
const PAVEMENT_Y: float = 0.12
const ROOM_FLOOR: Color = Color("#A88A6A")
const SOFA: Color = Color("#6F8F7A")
const SHELF: Color = Color("#C9A97E")
const DARK_FRAME: Color = Color("#3A3F45")
const GLASS: Color = Color("#9FD3EB")
const GOODS: Array = ["#E4572E", "#F3A712", "#4C9F70", "#3C7DBE", "#F7F3E8", "#B07CD8"]
const STONE: Color = Color("#B9B2A6")
const KERB: Color = Color("#D6D0C2")
const WOOD: Color = Color("#8A5A3B")
const IRON: Color = Color("#2E3238")
const ZINC: Color = Color("#8E959B")
const BRICK: Color = Color("#9A5B45")
const ROOF_TILE: Color = Color("#B5573A")
const ROOF_SLATE: Color = Color("#5A5F68")
const ROOF_METAL: Color = Color("#444B54")
const ROOF_COPPER: Color = Color("#6C9C8B")
const ROOF_FLAT: Color = Color("#96938C")
const GLASS_LO: Color = Color("#5C8CB0")     # a pane is darker at the bottom and paler at the top,
const GLASS_HI: Color = Color("#B4DAF0")     # like glass with the sky in it
const SHRUB: Color = Color("#4F8A45")
const POT: Color = Color("#A8644A")
const DOOR_COLOURS: Array = ["#5A3E2B", "#2F4F3E", "#27425E", "#7A2E2E", "#2B2B2E", "#6B4A2A"]
const SHUTTER_COLOURS: Array = ["#3E5C4B", "#4F6272", "#6B4A36", "#7A3B32"]
const FLOWER_COLOURS: Array = ["#E84A7A", "#F6C453", "#FF8FA3", "#B07CD8"]
const TRIMS: Array = ["#FFFDF7", "#F3EBD8", "#DCD5C6"]


## A box `along` metres along the wall, `out` deep and `high` tall. The wall runs along one
## of the two ground axes, so the box stays square to them.
static func _ws(t: Vector3, n: Vector3, along: float, out: float, high: float) -> Vector3:
	return Vector3(absf(t.x) * along + absf(n.x) * out, high, absf(t.z) * along + absf(n.z) * out)


## How far a long part under the roof runs past the low end (x) and the high end (y) of the street wall: `reach`
## at an end that faces a street, or `short` of a wall shared with a neighbour.
static func _past(p: Dictionary, reach: float, short: float) -> Vector2:
	return Vector2(reach if bool(p["open_lo"]) else -short, reach if bool(p["open_hi"]) else -short)


## A box along a wall of width `w`, longer or shorter at each end by `past` (see _past).
static func _along(g, c: Vector3, t: Vector3, n: Vector3, w: float, out: float, high: float, past: Vector2, col: Color) -> void:
	g.box(c + t * ((past.y - past.x) * 0.5), _ws(t, n, w + past.x + past.y, out, high), col)


## A number from 0 to 1 that is always the same for one house (`sd`, its seed) and one use (`k`).
static func _rand(sd: int, k: int) -> float:
	var v: int = (sd * 73 + k * 151 + 17) % 1009
	return float(v) / 1009.0


static func _pick(sd: int, k: int, count: int) -> int:
	var v: int = (sd * 31 + k * 1013 + 7) % 9973
	return v % count


## The colour of the shop floor's walls: a darker or paler band under the painted upper floors.
static func base_colour(facade: Color, sd: int) -> Color:
	var kind: int = _pick(sd, 5, 4)
	if kind == 0:
		return facade.darkened(0.14)
	if kind == 1:
		return Color("#D9D2C2")
	if kind == 2:
		return facade.lightened(0.3)
	return facade


static func trim_colour(sd: int) -> Color:
	return Color(String(TRIMS[_pick(sd, 3, TRIMS.size())]))


## 0 = a pitched roof, 1 = a mansard, 2 = a flat roof. Tall inner-city houses lean to mansards.
static func roof_kind(sd: int, inner: bool) -> int:
	var r: int = _pick(sd, 1, 10)
	if inner:
		if r < 5:
			return 1
		if r < 7:
			return 2
		return 0
	if r < 6:
		return 0
	if r < 9:
		return 1
	return 2


## Draws one house. `glass` takes the see-through shop windows. p holds: edge (the middle of the street wall, on the ground), n (out to the
## street), t (along the wall), w, depth, floors, bays, facade (Color), base (Color of the shop
## floor), kind ("shop", "cafe", "home", "bike"), stoop (bool), awning (Color), seed, detail,
## inner (bool), flowers (one entry per window place: a colour number, -1 for none, -2 for no
## window there), balconies (one bool per window place), open_lo and open_hi (a side wall that
## faces a street, at the low or high end along t).
static func house(g, panes, glass, p: Dictionary) -> void:
	var edge: Vector3 = p["edge"]
	var n: Vector3 = p["n"]
	var t: Vector3 = p["t"]
	var w: float = p["w"]
	var depth: float = p["depth"]
	var floors: int = p["floors"]
	var bays: int = p["bays"]
	var facade: Color = p["facade"]
	var base: Color = p["base"]
	var kind: String = p["kind"]
	var stoop: bool = p["stoop"]
	var sd: int = p["seed"]
	var detail: int = p["detail"]
	var inner: bool = p["inner"]
	var flowers: Array = p["flowers"]
	var balconies: Array = p["balconies"]
	var up: Vector3 = Vector3(0, 1, 0)
	var h: float = float(floors) * FLOOR_H
	var hw: float = w * 0.5
	var hd: float = depth * 0.5
	var c: Vector3 = edge - n * hd
	var trim: Color = p["trim"]          # the trim and the roof are chosen by the architecture (city.gd, _lot)
	var style: int = _pick(sd, 2, 3)
	var sides: Array = [[edge - t * hw - n * hd, t * -1.0, bool(p["open_lo"])], [edge + t * hw - n * hd, t, bool(p["open_hi"])]]

	# One collider for the whole house, then the shop floor you can see into
	g.solids.append([c + up * (h * 0.5), Vector3(absf(t.x) * w + absf(n.x) * depth, h, absf(t.z) * w + absf(n.z) * depth)])
	var sills: Array = _ground(g, glass, p, trim)

	# Upper walls, shaded under the eaves, and the ceiling of the shop floor
	_face(g, edge, t * hw, FLOOR_H, h, n, facade)
	_face(g, edge - n * depth, t * hw, FLOOR_H, h, n * -1.0, facade.darkened(0.06))
	for side in sides:
		var at: Vector3 = side[0]
		var out: Vector3 = side[1]
		_face(g, at, n * hd, FLOOR_H, h, out, facade.darkened(0.03))
	g.quad(c + up * FLOOR_H, t * hw, n * hd, up * -1.0, facade.darkened(0.3))

	# The strip of shade on the pavement at the foot of the street wall
	_contact(g, edge, t * hw, n)
	for side in sides:
		if bool(side[2]):
			var foot: Vector3 = side[0]
			var away: Vector3 = side[1]
			_contact(g, foot, n * hd, away)

	# Cornice under the roof, and the band between the shop floor and the floors above
	# They run past the house only at an end that faces a street. At a wall shared with a neighbour they stop short:
	# two houses of one height used to push their cornices into each other, and the two trim colours flickered.
	# The strip in front ends 2 cm further out than the cornice behind it, so their ends are not in one plane.
	# The same goes for the back of a corner house, where the next house on the side street begins.
	var corner: bool = bool(p["open_lo"]) or bool(p["open_hi"])
	var rear: float = -0.03 if corner else 0.12
	_along(g, c + n * ((0.12 - rear) * 0.5) + up * (h - 0.2), t, n, w, depth + 0.12 + rear, 0.3, _past(p, 0.12, 0.03), trim)
	_along(g, edge + n * 0.16 + up * (h - 0.1), t, n, w, 0.32, 0.14, _past(p, 0.05, 0.01), trim.darkened(0.04))
	if detail >= 1:
		g.box(edge + n * 0.045 + up * (FLOOR_H - 0.02), _ws(t, n, w, 0.09, 0.16), trim)
		# A downpipe near one end, between the corner pilaster and the frame of the last shop window
		g.box(edge + t * (hw - 0.45) + n * 0.11 + up * (h * 0.5), _ws(t, n, 0.09, 0.09, h - 0.5), ZINC)
	if detail >= 2:
		# Pilasters frame the shop floor, and paler corner strips run up the floors above
		for end in [-1.0, 1.0]:
			var sx: float = float(end) * (hw - 0.202)       # a hair inside the lot, so its end is not the plinth's end
			g.box(edge + t * sx + n * 0.04 + up * (FLOOR_H * 0.5 - 0.06), _ws(t, n, 0.38, 0.08, FLOOR_H - 0.12), base.lightened(0.18))
			if style != 2:
				g.box(edge + t * sx + n * 0.025 + up * ((FLOOR_H + h) * 0.5 + 0.05), _ws(t, n, 0.34, 0.05, h - FLOOR_H - 0.5), facade.lightened(0.22))
	if detail >= 1:
		# The stone course at the foot of the wall, open at the door
		var gap: float = 1.08 if stoop else 0.78
		# The outer end stops 2 cm short of the house corner. At the block edge it shared a plane with a face of the same
		# kerb colour, and the scan found the pair flickering from the street (1,100 visible pairs, tools/zfight_scan.gd).
		var run: float = hw - gap - 0.02
		if run > 0.3:
			for end in [-1.0, 1.0]:
				var mid: float = float(end) * (gap + run * 0.5)
				# The back of the course is 1 cm out from the wall line, so it does not share a plane with the pavement's
				# side face at the block edge (QA round 6: the two faces flickered from the block side)
				g.box2(edge + t * mid + n * 0.035 + up * 0.26, _ws(t, n, run, 0.05, 0.52), STONE.darkened(0.22), STONE)

	# Windows, flower boxes and balconies on the street side
	var bay_w: float = w / float(bays)
	for f in range(floors):
		for b in range(bays):
			var slot: int = f * bays + b
			var flower: int = flowers[slot]
			if flower == -2:
				continue
			var tpos: float = -hw + (float(b) + 0.5) * bay_w
			var foot_p: Vector3 = edge + t * tpos + up * (float(f) * FLOOR_H)
			var balcony: bool = bool(balconies[slot]) and f >= 1
			if f >= 1:
				var lit: float = _rand(sd, slot + 20)
				if balcony:
					_window(g, panes, foot_p + up * 1.34, n, t, WIN_HW, 1.2, trim, style, detail, lit, true, sd)
					# In the last bay it ends clear of the downpipe
					var wide: float = minf(bay_w * 0.9, 3.0)
					_balcony(g, foot_p, n, t, minf(wide, bay_w - 1.2) if b == bays - 1 else wide, trim, detail)
				else:
					_window(g, panes, foot_p + up * WIN_Y, n, t, WIN_HW, WIN_HH, trim, style, detail, lit, false, sd)
			if flower >= 0 and not balcony:
				var sill_y: float = float(sills[b]) if f == 0 else WIN_Y - WIN_HH
				_flower_box(g, foot_p + up * sill_y, n, t, Color(String(FLOWER_COLOURS[flower % FLOWER_COLOURS.size()])), detail)

	# A side wall that faces a street gets windows too, so a corner house is not blank there
	for side in sides:
		if not bool(side[2]):
			continue
		var mid_p: Vector3 = side[0]
		var out_n: Vector3 = side[1]
		var cols: int = maxi(2, int(depth / 3.6))
		for f in range(floors):
			for k in range(cols):
				var along: float = -hd + (float(k) + 0.5) * depth / float(cols)
				var wp: Vector3 = mid_p + n * along + up * (float(f) * FLOOR_H)
				var lit2: float = _rand(sd, f * 7 + k + 60)
				if f == 0:
					_window(g, panes, wp + up * 1.9, out_n, n, 0.46, 0.6, trim, 0, mini(detail, 1), lit2, false, sd)
				else:
					_window(g, panes, wp + up * WIN_Y, out_n, n, WIN_HW, WIN_HH, trim, style, detail, lit2, false, sd)
		if detail >= 1:
			g.box(mid_p + out_n * 0.045 + up * (FLOOR_H - 0.02), _ws(n, out_n, depth, 0.09, 0.16), trim)

	# The door, with its step or its frame, and the awning over a shop door
	_door(g, panes, edge, n, t, kind, stoop, trim, sd, detail)
	if kind != "home":
		var awning: Color = p["awning"]
		_awning(g, edge, n, t, awning, detail)
		if detail >= 2:
			var px: float = 1.42 if stoop else 1.08
			for end in [-1.0, 1.0]:
				var pp: Vector3 = edge + t * (float(end) * px) + n * 0.24
				g.box2(pp + up * (PAVEMENT_Y + 0.2), _ws(t, n, 0.46, 0.36, 0.4), POT.darkened(0.25), POT)
				g.box2(pp + up * (PAVEMENT_Y + 0.62), _ws(t, n, 0.4, 0.3, 0.46), SHRUB.darkened(0.3), SHRUB.lightened(0.12))

	# The roof
	var roof: int = int(p["roof"])
	if roof == 0:
		_roof_gable(g, panes, edge, n, t, w, depth, h, facade, trim, bays, sd, detail)
	elif roof == 1:
		_roof_mansard(g, panes, edge, n, t, w, depth, h, facade, trim, bays, sd, detail)
	else:
		_roof_flat(g, edge, n, t, w, depth, h, facade, trim, sd, detail, _past(p, 0.04, 0.01))


## The shop floor: a room you can see into through its windows (floor, walls, a counter and
## shelves, or a sofa in a home), the street front around the windows, and the steps of a
## stoop. Returns the sill height of each bay's window, for the flower boxes.
static func _ground(g, glass, p: Dictionary, trim: Color) -> Array:
	var edge: Vector3 = p["edge"]
	var n: Vector3 = p["n"]
	var t: Vector3 = p["t"]
	var w: float = p["w"]
	var depth: float = p["depth"]
	var bays: int = p["bays"]
	var base: Color = p["base"]
	var kind: String = p["kind"]
	var stoop: bool = p["stoop"]
	var sd: int = p["seed"]
	var detail: int = p["detail"]
	var flowers: Array = p["flowers"]
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = w * 0.5
	var c: Vector3 = edge - n * (depth * 0.5)
	var floor_y: float = 0.6 if stoop else 0.0
	g.quad(Vector3(c.x, floor_y + 0.03, c.z), t * (hw - 0.2), n * (depth * 0.5 - 0.2), up, ROOM_FLOOR)
	for end in [-1.0, 1.0]:
		g.box(c + t * (float(end) * (hw - 0.1)) + up * (FLOOR_H * 0.5), _ws(t, n, 0.2, depth, FLOOR_H), base)
	g.box(edge - n * (depth - 0.15) + up * (FLOOR_H * 0.5), _ws(t, n, w, 0.3, FLOOR_H), base)
	var back: Vector3 = edge - n * (depth * 0.7)
	if kind == "home":
		g.box(Vector3(back.x, floor_y + 0.25, back.z), _ws(t, n, 1.8, 0.8, 0.45), SOFA)
	else:
		g.box(Vector3(back.x, floor_y + 0.525, back.z), _ws(t, n, w * 0.55, 0.7, 1.05), WOOD)
		var shelf: Vector3 = edge - n * (depth - 0.6)
		g.box(Vector3(shelf.x, floor_y + 1.0, shelf.z), _ws(t, n, w * 0.6, 0.35, 2.0), SHELF)
		if detail >= 1:
			# Goods on the shelves: rows of coloured boxes
			var goods: int = int(w * 0.6 / 0.8)
			for row in range(2):
				for k in range(goods):
					var gx: float = -w * 0.3 + (float(k) + 0.5) * w * 0.6 / float(goods)
					var gc: Color = Color(String(GOODS[_pick(sd, 40 + k + row * 9, GOODS.size())]))
					g.quad2(Vector3(shelf.x, floor_y + 0.75 + float(row) * 0.75, shelf.z) + t * gx + n * 0.19, t * 0.3, up * 0.2, n, gc.darkened(0.2), gc)

	# The windows of the street front. A shop has wide, low display windows; a home has
	# smaller ones. No window stands in the door's way.
	var shop: bool = kind != "home"
	var sill: float = 0.62 if shop else SHOP_SILL
	var head: float = 2.56 if shop else SHOP_HEAD
	var bay_w: float = w / float(bays)
	var frame: Color = trim if _pick(sd, 10, 2) == 0 else DARK_FRAME
	var sills: Array = []
	var at: float = -hw
	for b in range(bays):
		sills.append(sill)
		var slot: int = b
		if int(flowers[slot]) == -2:
			continue
		var tx: float = -hw + (float(b) + 0.5) * bay_w
		var half: float = 0.5
		if shop:
			half = clampf(minf(bay_w * 0.5 - 0.5, absf(tx) - 0.85), 0.45, 1.35)
		var a: float = tx - half
		var e: float = tx + half
		if a > at:
			_front_piece(g, edge, n, t, at, a, 0.0, FLOOR_H, base)
		_front_piece(g, edge, n, t, a, e, 0.0, sill, base.darkened(0.08) if shop else base)
		_front_piece(g, edge, n, t, a, e, head, FLOOR_H, base)
		at = e
		# The frame and the glass
		var mid: Vector3 = edge + t * tx + up * ((sill + head) * 0.5) + n * 0.1
		var high: float = head - sill
		if detail >= 1:
			_ring(g, mid - n * 0.1, n, t, half - 0.09, high * 0.5 - 0.11, 0.09, 0.2, frame)
		glass.quad(mid + n * 0.06, t * (half - 0.08), up * (high * 0.5 - 0.12), n, GLASS)
	if hw > at:
		_front_piece(g, edge, n, t, at, hw, 0.0, FLOOR_H, base)
	if stoop:
		_stoop(g, edge, n, t)
	return sills


## One piece of the street front, from x0 to x1 along it and y0 to y1 high. The wall is
## 0.3 m thick, from the street face inward.
static func _front_piece(g, edge: Vector3, n: Vector3, t: Vector3, x0: float, x1: float, y0: float, y1: float, col: Color) -> void:
	var mid: Vector3 = edge + t * ((x0 + x1) * 0.5) + Vector3(0, 1, 0) * ((y0 + y1) * 0.5) - n * 0.15
	g.box(mid, _ws(t, n, x1 - x0, 0.3, y1 - y0), col)


## Four steps up to a door, two metres wide and centred on it. The steps are stone blocks
## that people walk through (they are only seen). One sloped collider runs up through the
## middle of each tread, so a person can walk up without stepping onto the blocks.
static func _stoop(g, edge: Vector3, n: Vector3, t: Vector3) -> void:
	var riser: float = 0.15
	var tread: float = 0.22
	for k in range(4):
		var high: float = riser * float(4 - k)          # the tread against the wall is the highest
		var mid: Vector3 = edge + n * (tread * (float(k) + 0.5))
		g.box2(Vector3(mid.x, high * 0.5, mid.z), _ws(t, n, 2.0, tread, high), STONE.darkened(0.15), STONE)
	# The slope passes 0.675 m up at the wall and 0.075 m up at the outer edge, through the
	# middle of each tread. It is under 40 degrees, so it can be walked up.
	var reach: float = tread * 4.0
	var pts: PackedVector3Array = PackedVector3Array()
	for end in [-1.0, 1.0]:
		var across: Vector3 = t * float(end)
		pts.append(edge + across)
		pts.append(edge + across + Vector3(0, 1, 0) * (riser * 4.5))
		pts.append(edge + across + n * reach)
		pts.append(edge + across + n * reach + Vector3(0, 1, 0) * (riser * 0.5))
	g.hull(pts)


## A frame round an opening: its front, its outer edges and the reveals inside it. `c` is the
## middle of the opening on the wall, `hw` and `hh` are half the opening, `thick` is how wide
## the frame's members are and `out` how far they stand from the wall.
static func _ring(g, c: Vector3, n: Vector3, t: Vector3, hw: float, hh: float, thick: float, out: float, col: Color) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var shade: Color = col.darkened(0.14)
	for end in [-1.0, 1.0]:
		var s: float = float(end)
		# The two jambs, then the head and the bottom rail
		g.quad(c + t * (s * (hw + thick * 0.5)) + n * out, t * (thick * 0.5), up * (hh + thick), n, col)
		g.quad(c + up * (s * (hh + thick * 0.5)) + n * out, t * hw, up * (thick * 0.5), n, col)
		g.quad(c + t * (s * (hw + thick)) + n * (out * 0.5), n * (out * 0.5), up * (hh + thick), t * s, shade)
		g.quad(c + up * (s * (hh + thick)) + n * (out * 0.5), t * (hw + thick), n * (out * 0.5), up * s, col if s > 0.0 else shade)
		g.quad(c + t * (s * hw) + n * (out * 0.5), n * (out * 0.5), up * hh, t * -s, shade)
		g.quad(c + up * (s * hh) + n * (out * 0.5), t * hw, n * (out * 0.5), up * -s, shade if s > 0.0 else col)


## A thin upright bar seen from both sides (a railing bar): two flat faces, back to back.
static func _bar(g, c: Vector3, half_w: Vector3, half_h: Vector3, n: Vector3) -> void:
	g.quad(c + n * 0.004, half_w, half_h, n, IRON)
	g.quad(c - n * 0.004, half_w, half_h, n * -1.0, IRON)


## A ledge that stands out from a wall (a window sill): its front, top, underside and two ends.
static func _ledge(g, c: Vector3, n: Vector3, t: Vector3, half: float, out: float, half_high: float, col: Color) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	g.quad(c + n * out, t * half, up * half_high, n, col)
	g.quad(c + n * (out * 0.5) + up * half_high, t * half, n * (out * 0.5), up, col.lightened(0.05))
	g.quad(c + n * (out * 0.5) - up * half_high, t * half, n * (out * 0.5), up * -1.0, col.darkened(0.25))
	for end in [-1.0, 1.0]:
		g.quad(c + t * (float(end) * half) + n * (out * 0.5), n * (out * 0.5), up * half_high, t * float(end), col.darkened(0.1))


## One wall face from y0 to y1. `at` is the middle of the wall's foot, `half` runs along it.
## The top 0.8 m darkens towards the eaves, where a real wall is in the shade of its cornice.
static func _face(g, at: Vector3, half: Vector3, y0: float, y1: float, n: Vector3, col: Color) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var split: float = y1 - 0.8
	if split - y0 < 0.4:
		g.quad(at + up * ((y0 + y1) * 0.5), half, up * ((y1 - y0) * 0.5), n, col)
		return
	g.quad(at + up * ((y0 + split) * 0.5), half, up * ((split - y0) * 0.5), n, col)
	g.quad2(at + up * ((split + y1) * 0.5), half, up * ((y1 - split) * 0.5), n, col, col.darkened(0.2))


## Shade on the pavement where a wall meets it: dark at the wall, fading out over 0.7 m.
static func _contact(g, at: Vector3, half: Vector3, n: Vector3) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	g.quad2(at + n * 0.35 + up * (PAVEMENT_Y + 0.025), half, n * -0.35, up, KERB, KERB.darkened(0.3))


## A window. `c` is its middle on the wall. `lit` (0 to 1) rides along in the glass colour's
## alpha: the window shader lights some windows at night with it.
static func _window(g, panes, c: Vector3, n: Vector3, t: Vector3, hw: float, hh: float, trim: Color, style: int, detail: int, lit: float, door: bool, sd: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var glass_at: float = 0.09
	if detail >= 2:
		# A frame that stands out from the wall: two jambs, a head and a bottom rail
		glass_at = 0.03
		_ring(g, c, n, t, hw, hh, 0.1, 0.1, trim)
	else:
		g.quad(c + n * 0.05, t * (hw + 0.09), up * (hh + 0.1), n, trim)
	panes.quad2(c + n * glass_at, t * hw, up * hh, n, Color(GLASS_LO, lit), Color(GLASS_HI, lit))
	if detail >= 1:
		# Glazing bars: a post up the middle and a bar a third of the way down
		var bar_at: float = glass_at + 0.03
		g.quad(c + n * bar_at, t * 0.03, up * hh, n, trim)
		g.quad(c + n * bar_at + up * (hh * 0.36), t * hw, up * 0.028, n, trim)
		if not door:
			var sill: Vector3 = c - up * (hh + 0.14)
			if detail >= 2:
				g.box(sill + n * 0.09, _ws(t, n, hw * 2.0 + 0.36, 0.18, 0.08), trim.darkened(0.05))
			else:
				_ledge(g, sill, n, t, hw + 0.18, 0.18, 0.04, trim.darkened(0.05))
	if detail >= 2 and style == 1 and not door:
		# A hood over the window
		g.box(c + n * 0.08 + up * (hh + 0.2), _ws(t, n, hw * 2.0 + 0.44, 0.16, 0.1), trim)
	if detail >= 1 and style == 2 and not door:
		# Shutters folded back on the wall
		var shutter: Color = Color(String(SHUTTER_COLOURS[_pick(sd, 6, SHUTTER_COLOURS.size())]))
		for end in [-1.0, 1.0]:
			var sc: Vector3 = c + t * (float(end) * (hw + 0.36))
			g.quad2(sc + n * 0.06, t * 0.22, up * hh, n, shutter.darkened(0.12), shutter)


## A box of flowers on a window sill. `at` is the middle of the sill line on the wall.
static func _flower_box(g, at: Vector3, n: Vector3, t: Vector3, flower: Color, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	g.box(at + n * 0.2 - up * 0.02, _ws(t, n, 0.92, 0.24, 0.2), WOOD)
	if detail >= 1:
		g.box2(at + n * 0.2 + up * 0.15, _ws(t, n, 0.8, 0.18, 0.16), SHRUB, flower)
	else:
		g.quad(at + n * 0.2 + up * 0.09, t * 0.42, n * 0.1, up, flower)
		g.quad(at + n * 0.32 + up * 0.13, t * 0.42, up * 0.05, n, flower)


## A balcony in front of a window that is a door. `foot` is on the wall at the floor's level.
static func _balcony(g, foot: Vector3, n: Vector3, t: Vector3, wide: float, trim: Color, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	g.box2(foot + n * 0.5 + up * 0.06, _ws(t, n, wide, 1.0, 0.12), trim.darkened(0.3), trim.darkened(0.05))
	if detail == 0:
		g.box(foot + n * 0.97 + up * 0.6, _ws(t, n, wide, 0.06, 0.92), trim)
		return
	var rail_y: float = 1.12
	g.box(foot + n * 0.97 + up * rail_y, _ws(t, n, wide, 0.06, 0.06), IRON)
	g.box(foot + n * 0.97 + up * 0.2, _ws(t, n, wide, 0.04, 0.04), IRON)
	for end in [-1.0, 1.0]:
		g.box(foot + t * (float(end) * (wide * 0.5 - 0.03)) + n * 0.5 + up * rail_y, _ws(t, n, 0.06, 0.94, 0.06), IRON)
	var step: float = 0.2 if detail >= 2 else 0.6
	var thick: float = 0.016 if detail >= 2 else 0.028
	var count: int = int(wide / step)
	for k in range(1, count):
		var x: float = -wide * 0.5 + wide * float(k) / float(count)
		_bar(g, foot + t * x + n * 0.97 + up * 0.66, t * thick, up * 0.45, n)
	var side_count: int = 4 if detail >= 2 else 2
	for end in [-1.0, 1.0]:
		for k in range(1, side_count):
			var out: float = 0.97 * float(k) / float(side_count)
			_bar(g, foot + t * (float(end) * (wide * 0.5 - 0.03)) + n * out + up * 0.66, n * thick, up * 0.45, t)


## The front door in the middle of the street wall.
static func _door(g, panes, edge: Vector3, n: Vector3, t: Vector3, kind: String, stoop: bool, trim: Color, sd: int, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var y0: float = 0.6 if stoop else 0.0
	var leaf_h: float = 2.1
	var leaf: Color = Color(String(DOOR_COLOURS[_pick(sd, 4, DOOR_COLOURS.size())]))
	var mid: Vector3 = edge + up * (y0 + leaf_h * 0.5)
	if detail == 0:
		g.quad(mid + n * 0.1, t * 0.55, up * (leaf_h * 0.5), n, leaf)
		return
	g.quad2(mid + n * 0.06, t * 0.55, up * (leaf_h * 0.5), n, leaf.darkened(0.2), leaf)
	# Jambs and a head: the frame stands out from the wall
	for end in [-1.0, 1.0]:
		g.box(edge + t * (float(end) * 0.62) + n * 0.07 + up * (y0 + leaf_h * 0.5 + 0.06), _ws(t, n, 0.14, 0.14, leaf_h + 0.12), trim)
	var head_y: float = y0 + leaf_h + 0.07
	if kind == "home" and not stoop:
		# A fanlight over a house door, then the head
		panes.quad2(edge + n * 0.06 + up * (y0 + leaf_h + 0.2), t * 0.55, up * 0.2, n, Color(GLASS_LO, 0.05), Color(GLASS_HI, 0.05))
		head_y = y0 + leaf_h + 0.47
	g.box(edge + n * 0.09 + up * head_y, _ws(t, n, 1.5, 0.18, 0.14), trim)
	if not stoop:
		g.box2(edge + n * 0.22 + up * (PAVEMENT_Y + 0.02), _ws(t, n, 1.5, 0.44, 0.1), STONE.darkened(0.15), STONE.lightened(0.1))
	if detail >= 2:
		# Two sunk panels and a brass handle
		for k in range(2):
			var py: float = y0 + 0.55 + float(k) * 0.95
			g.quad(edge + n * 0.075 + up * py, t * 0.36, up * 0.34, n, leaf.darkened(0.22))
		g.box(edge + t * 0.4 + n * 0.1 + up * (y0 + 1.02), _ws(t, n, 0.05, 0.06, 0.16), Color("#C9A44A"))


## A sloping awning over a shop door, in stripes of the shop's colour and cream.
static func _awning(g, edge: Vector3, n: Vector3, t: Vector3, col: Color, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var half: float = 1.3
	var top: Vector3 = edge + n * 0.1 + up * 3.04
	var front: Vector3 = edge + n * 1.3 + up * 2.75
	var slope_n: Vector3 = (n * (top.y - front.y) + up * 1.2).normalized()
	var stripes: int = 6 if detail >= 1 else 1
	var cream: Color = Color("#FFF8EE")
	for k in range(stripes):
		var a: float = -half + 2.0 * half * float(k) / float(stripes)
		var b: float = -half + 2.0 * half * float(k + 1) / float(stripes)
		var sc: Color = col if k % 2 == 0 else cream
		g.face4(top + t * a, top + t * b, front + t * b, front + t * a, slope_n, sc, sc, sc.darkened(0.12), sc.darkened(0.12))
	# The underside, seen from the pavement, and the two cheeks
	g.face4(top + t * -half, top + t * half, front + t * half, front + t * -half, slope_n * -1.0, col.darkened(0.45), col.darkened(0.45), col.darkened(0.3), col.darkened(0.3))
	for end in [-1.0, 1.0]:
		var e: Vector3 = t * (float(end) * half)
		g.tri(top + e, front + e, edge + n * 0.1 + up * 2.75 + e, t * float(end), col.darkened(0.2))


## A pitched roof with its ridge along the street: tiles or slate, gable walls at the ends,
## a gutter, a ridge, chimneys and dormer windows.
static func _roof_gable(g, panes, edge: Vector3, n: Vector3, t: Vector3, w: float, depth: float, h: float, facade: Color, trim: Color, bays: int, sd: int, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = w * 0.5
	var hd: float = depth * 0.5
	var eave: float = 0.34
	var run: float = hd + eave
	var rise: float = clampf(depth * 0.3, 2.6, 3.8)
	var col: Color = ROOF_TILE if _pick(sd, 7, 10) < 7 else ROOF_SLATE
	var at_wall: float = rise * eave / run          # how high the slope is where it crosses the wall
	var ridge: Vector3 = edge - n * hd + up * (h + rise)
	for dir in [1.0, -1.0]:
		var o: Vector3 = n * float(dir)
		var foot: Vector3 = edge - n * hd + o * run + up * h
		var slope_n: Vector3 = (o * rise + up * run).normalized()
		var lo: Color = col.darkened(0.16)
		var hi: Color = col.lightened(0.05)
		g.face4(foot - t * hw, foot + t * hw, ridge + t * hw, ridge - t * hw, slope_n, lo, lo, hi, hi)
		# The gutter along the eaves
		# The gutter top sat 2 cm above the eave, in the same plane as another surface, so the two flickered.
		# It is raised 8 cm: the scan (tools/zfight_scan.tscn) no longer pairs them.
		# It ends 2 cm inside the house: at a block corner its end lay in the plane of the next house's wall.
		g.box(foot - o * 0.06 + up * 0.03, _ws(t, n, w - 0.04, 0.14, 0.12), ZINC.darkened(0.2))
	# Gable walls at both ends
	for end in [-1.0, 1.0]:
		var e: Vector3 = t * (float(end) * hw)
		var out: Vector3 = t * float(end)
		var a: Vector3 = edge + e + up * h
		var b: Vector3 = edge + e + up * (h + at_wall)
		var d: Vector3 = edge - n * depth + e + up * (h + at_wall)
		var f: Vector3 = edge - n * depth + e + up * h
		var wall: Color = facade.darkened(0.05)
		g.face4(a, b, d, f, out, wall, wall, wall, wall)
		g.tri(b, ridge + e, d, out, wall)
	if detail >= 1:
		g.box(ridge + up * 0.02, _ws(t, n, w - 0.02, 0.34, 0.12), col.darkened(0.25))
	# Chimneys near the end walls, in front of the ridge
	var stacks: int = 1 + _pick(sd, 8, 2)
	for k in range(stacks):
		var side: float = -1.0 if k == 0 else 1.0
		var back: float = 1.3 + _rand(sd, 9 + k) * 1.2
		var slope_y: float = h + rise * (run - back) / run
		_chimney(g, edge - n * (hd - back) + t * (side * (hw - 0.75)) + up * (slope_y - 0.4), n, t, h + rise + 0.75, trim, detail)
	# Dormer windows on the street slope
	if detail >= 1 and _rand(sd, 12) < 0.6:
		var inset: float = 1.25
		var base_y: float = h + rise * (eave + inset) / run
		var count: int = mini(bays, 3)
		for k in range(count):
			var x: float = -hw + (float(k) + 0.5) * w / float(count)
			if absf(absf(x) - (hw - 0.75)) < 1.0:
				continue          # not under a chimney
			_dormer(g, panes, edge + t * x - n * inset + up * base_y, n, t, 1.1, 1.2, 1.2 * run / rise, trim, col, _rand(sd, 30 + k))


## A mansard: a steep lower roof in sheet metal with a dormer over each bay, and a low top.
static func _roof_mansard(g, panes, edge: Vector3, n: Vector3, t: Vector3, w: float, depth: float, h: float, facade: Color, trim: Color, bays: int, sd: int, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = w * 0.5
	var hd: float = depth * 0.5
	var out: float = 0.14
	var inset: float = 0.8
	var steep: float = 2.2
	var col: Color = ROOF_METAL if _pick(sd, 7, 10) < 7 else ROOF_COPPER
	var centre: Vector3 = edge - n * hd
	for dir in [1.0, -1.0]:
		var o: Vector3 = n * float(dir)
		var foot: Vector3 = centre + o * (hd + out) + up * h
		var top: Vector3 = centre + o * (hd - inset) + up * (h + steep)
		var slope_n: Vector3 = (o * steep + up * (inset + out)).normalized()
		var lo: Color = col.darkened(0.12)
		var hi: Color = col.lightened(0.08)
		g.face4(foot - t * hw, foot + t * hw, top + t * hw, top - t * hw, slope_n, lo, lo, hi, hi)
		# The edge board starts inside the wall: 3 cm clear of it, its back lay in the plane of a cornice end round the corner
		g.box(foot - o * 0.07 + up * -0.04, _ws(t, n, w - 0.04, 0.16, 0.1), col.darkened(0.3))
	# The low top, rising a little to a ridge so it sheds rain
	var crown: float = 0.45
	var ridge: Vector3 = centre + up * (h + steep + crown)
	for dir in [1.0, -1.0]:
		var o2: Vector3 = n * float(dir)
		var low: Vector3 = centre + o2 * (hd - inset) + up * (h + steep)
		var top_n: Vector3 = (o2 * crown + up * (hd - inset)).normalized()
		g.face4(low - t * hw, low + t * hw, ridge + t * hw, ridge - t * hw, top_n, col.lightened(0.1), col.lightened(0.1), col.lightened(0.16), col.lightened(0.16))
	# End walls, in the shape of the roof
	for end in [-1.0, 1.0]:
		var e: Vector3 = t * (float(end) * hw)
		var wall: Color = facade.darkened(0.05)
		var a: Vector3 = edge + e + up * h
		var b: Vector3 = centre + n * (hd - inset) + e + up * (h + steep)
		var d: Vector3 = centre - n * (hd - inset) + e + up * (h + steep)
		var f: Vector3 = edge - n * depth + e + up * h
		g.face4(a, b, d, f, t * float(end), wall, wall, wall, wall)
		g.tri(b, ridge + e, d, t * float(end), wall)
	_chimney(g, centre + t * (hw - 0.75) + up * (h + steep - 0.3), n, t, h + steep + crown + 0.8, trim, detail)
	if _pick(sd, 8, 2) == 1:
		_chimney(g, centre - t * (hw - 0.75) + n * (hd * 0.4) + up * (h + steep - 0.3), n, t, h + steep + crown + 0.8, trim, detail)
	if detail >= 1:
		# A dormer over each bay of windows
		var slope: float = steep / (inset + out)
		var base_y: float = 0.42
		var front: float = out - base_y / slope
		for k in range(bays):
			var x: float = -hw + (float(k) + 0.5) * w / float(bays)
			_dormer(g, panes, edge + t * x + n * front + up * (h + base_y), n, t, 1.15, 1.3, 1.3 / slope, trim, col, _rand(sd, 30 + k))


## A flat roof behind a parapet, with a stair hut and a plant unit on it.
static func _roof_flat(g, edge: Vector3, n: Vector3, t: Vector3, w: float, depth: float, h: float, facade: Color, trim: Color, sd: int, detail: int, past: Vector2) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = w * 0.5
	var hd: float = depth * 0.5
	var centre: Vector3 = edge - n * hd
	g.quad(centre + up * (h + 0.04), t * hw, n * hd, up, ROOF_FLAT)
	for dir in [1.0, -1.0]:
		g.box2(centre + n * (float(dir) * (hd - 0.12)) + up * (h + 0.32), _ws(t, n, w, 0.24, 0.64), facade.darkened(0.12), facade)
		g.box2(centre + t * (float(dir) * (hw - 0.12)) + up * (h + 0.32), _ws(t, n, 0.24, depth - 0.48, 0.64), facade.darkened(0.12), facade)
	_along(g, centre + n * (hd - 0.12) + up * (h + 0.67), t, n, w, 0.32, 0.06, past, trim)
	if detail >= 1:
		var side: float = -1.0 if _pick(sd, 8, 2) == 0 else 1.0
		g.box2(centre + t * (side * hw * 0.4) - n * (hd * 0.3) + up * (h + 1.2), _ws(t, n, 2.4, 2.2, 2.4), facade.darkened(0.25), facade.darkened(0.08))
		g.box2(centre - t * (side * hw * 0.45) + n * (hd * 0.2) + up * (h + 0.5), _ws(t, n, 1.4, 1.0, 0.9), ZINC.darkened(0.25), ZINC)


## A chimney stack from `at` (its foot, inside the roof) up to height `top`, with a cap and pots.
static func _chimney(g, at: Vector3, n: Vector3, t: Vector3, top: float, trim: Color, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var high: float = top - at.y
	var mid: Vector3 = Vector3(at.x, at.y + high * 0.5, at.z)
	g.box2(mid, _ws(t, n, 0.72, 0.56, high), BRICK.darkened(0.2), BRICK)
	g.box(Vector3(at.x, top + 0.05, at.z), _ws(t, n, 0.86, 0.7, 0.1), trim.darkened(0.25))
	if detail >= 1:
		for k in [-1.0, 1.0]:
			g.box(Vector3(at.x, top + 0.24, at.z) + t * (float(k) * 0.18), _ws(t, n, 0.2, 0.2, 0.28), POT)


## A dormer window standing on a roof slope. `base` is the middle of the foot of its front,
## `back` is how far its top runs back before it meets the slope.
static func _dormer(g, panes, base: Vector3, n: Vector3, t: Vector3, wide: float, high: float, back: float, trim: Color, roof: Color, lit: float) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = wide * 0.5
	g.quad(base + up * (high * 0.5), t * hw, up * (high * 0.5), n, trim)
	panes.quad2(base + n * 0.03 + up * (high * 0.5 - 0.02), t * (hw - 0.16), up * (high * 0.5 - 0.2), n, Color(GLASS_LO, lit), Color(GLASS_HI, lit))
	g.quad(base + n * 0.05 + up * (high * 0.5 - 0.02), t * 0.025, up * (high * 0.5 - 0.2), n, trim)
	for end in [-1.0, 1.0]:
		var e: Vector3 = t * (float(end) * hw)
		g.tri(base + e, base + e + up * high, base + e + up * high - n * back, t * float(end), trim.darkened(0.12))
	g.box(base + up * (high + 0.02) - n * (back * 0.5 - 0.08), _ws(t, n, wide + 0.2, back + 0.16, 0.08), roof.darkened(0.12))
