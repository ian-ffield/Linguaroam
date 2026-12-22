# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The details of a wooden house in the old town: a tiled roof with eaves, white barge boards
## and gable walls, windows with frames, glazing bars and sills on every side, a panelled door
## with a step, a stone foot round the house, a chimney, and a board between the two floors
## of a tall house. world.gd makes the plank walls, the corner boards, the sign and the
## awning, and calls details() here for the rest.
##
## Everything is in the house's own space: the front faces +Z, the house stands on y = 0 and
## is w wide (along X), d deep (along Z) and h high to the eaves.
##
## Written in the plain subset of GDScript that tools/preview/gd2py.py can run (see facade.gd).
## `g` takes the solid parts and `panes` the window glass (scripts/world/geo.gd).
extends RefCounted

const Facade := preload("res://scripts/world/facade.gd")

const STONE: Color = Color("#A9A296")
const BRICK: Color = Color("#8E5A4A")
const RISE: float = 2.2             # from the eaves up to the ridge
const OVERHANG: float = 0.4         # how far the roof reaches past the walls
const FLOWER_COLOURS: Array = ["#E84A7A", "#F6C453", "#FF8FA3", "#B07CD8"]


## p holds: w, d, h, style ("gable", "tall", "flat" or "tower"), wall, trim, roof and door
## (Colors), seed (a number of the house's own, for small choices) and detail (0 on the Low
## graphics level, where the smallest parts are left out).
static func details(g, panes, p: Dictionary) -> void:
	var w: float = p["w"]
	var d: float = p["d"]
	var h: float = p["h"]
	var style: String = p["style"]
	var wall: Color = p["wall"]
	var trim: Color = p["trim"]
	var roof: Color = p["roof"]
	var door: Color = p["door"]
	var sd: int = p["seed"]
	var detail: int = p["detail"]
	var x_axis: Vector3 = Vector3(1, 0, 0)
	var z_axis: Vector3 = Vector3(0, 0, 1)
	var up: Vector3 = Vector3(0, 1, 0)
	var tall: bool = style == "tall"
	var rows: Array = [2.2, 4.9] if tall else [2.2]

	# A stone foot round the house, open at the door
	var foot_lo: Color = STONE.darkened(0.25)
	for end in [-1.0, 1.0]:
		var s: float = float(end)
		var run: float = w * 0.5 - 0.8
		# The side pieces run past the corners, so the front and back pieces stop at the walls
		g.box2(Vector3(s * (0.8 + run * 0.5), 0.2, d * 0.5 + 0.035), Vector3(run, 0.4, 0.07), foot_lo, STONE)
		g.box2(Vector3(s * (w * 0.5 + 0.035), 0.2, 0.0), Vector3(0.07, 0.4, d + 0.14), foot_lo, STONE)
	g.box2(Vector3(0.0, 0.2, -d * 0.5 - 0.035), Vector3(w, 0.4, 0.07), foot_lo, STONE)

	# Windows: two on the front beside the door, three at the back, one or two on each side
	var front_x: Array = [-w * 0.5 + 1.3, w * 0.5 - 1.3]
	var side_z: Array = [0.0]
	if d >= 5.6:
		side_z = [-d * 0.24, d * 0.24]
	var count: int = 0
	for row in range(rows.size()):
		var y: float = float(rows[row])
		for x in front_x:
			_window(g, panes, Vector3(float(x), y, d * 0.5), z_axis, x_axis, trim, detail, Facade._rand(sd, count))
			if row == 0 and Facade._rand(sd, 40 + count) < 0.45:
				Facade._flower_box(g, Vector3(float(x), y - 0.52, d * 0.5), z_axis, x_axis, Color(String(FLOWER_COLOURS[Facade._pick(sd, count, 4)])), detail)
			count += 1
		if row == 1:
			_window(g, panes, Vector3(0.0, y, d * 0.5), z_axis, x_axis, trim, detail, Facade._rand(sd, count))
			count += 1
		for x in [front_x[0], 0.0, front_x[1]]:
			if w < 6.0 and float(x) == 0.0:
				continue
			_window(g, panes, Vector3(float(x), y, -d * 0.5), z_axis * -1.0, x_axis, trim, detail, Facade._rand(sd, count))
			count += 1
		for z in side_z:
			for end in [-1.0, 1.0]:
				_window(g, panes, Vector3(float(end) * w * 0.5, y, float(z)), x_axis * float(end), z_axis, trim, detail, Facade._rand(sd, count))
				count += 1
	if tall:
		# A white board round the house between its two floors
		g.box(Vector3(0.0, 3.5, d * 0.5 + 0.03), Vector3(w + 0.1, 0.14, 0.06), trim)
		g.box(Vector3(0.0, 3.5, -d * 0.5 - 0.03), Vector3(w + 0.1, 0.14, 0.06), trim)
		for end in [-1.0, 1.0]:
			g.box(Vector3(float(end) * (w * 0.5 + 0.03), 3.5, 0.0), Vector3(0.06, 0.14, d + 0.1), trim)

	_door(g, Vector3(0.0, 0.0, d * 0.5), z_axis, x_axis, door, trim, detail)

	if style == "flat":
		return
	# The roof: its ridge runs along the longer side of the house
	if w >= d:
		_roof(g, panes, x_axis, z_axis, w, d, h, wall, trim, roof, detail, Facade._rand(sd, 90))
	else:
		_roof(g, panes, z_axis, x_axis, d, w, h, wall, trim, roof, detail, Facade._rand(sd, 90))
	# The chimney, through the back slope
	var stack: Vector3 = Vector3(w * 0.25, h + 1.55, -d * 0.15)
	g.box2(stack, Vector3(0.6, 1.9, 0.6), BRICK.darkened(0.25), BRICK)
	g.box(stack + up * 1.0, Vector3(0.74, 0.1, 0.74), BRICK.darkened(0.35))


## A window on a wall. `c` is its middle on the wall, `n` points out of the wall and `t` runs
## along it. A frame that stands out, a cross of glazing bars and a sill; the glass goes to `panes`.
static func _window(g, panes, c: Vector3, n: Vector3, t: Vector3, trim: Color, detail: int, lit: float) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = 0.43
	var hh: float = 0.5
	if detail >= 1:
		Facade._ring(g, c, n, t, hw, hh, 0.11, 0.07, trim)
		Facade._ledge(g, c - up * (hh + 0.15), n, t, hw + 0.2, 0.16, 0.04, trim)
	else:
		g.quad(c + n * 0.04, t * (hw + 0.11), up * (hh + 0.11), n, trim)
	var glass_at: float = 0.02 if detail >= 1 else 0.06
	panes.quad2(c + n * glass_at, t * hw, up * hh, n, Color(Facade.GLASS_LO, lit), Color(Facade.GLASS_HI, lit))
	g.quad(c + n * (glass_at + 0.025), t * 0.028, up * hh, n, trim)
	g.quad(c + n * (glass_at + 0.025), t * hw, up * 0.028, n, trim)


## The front door: a painted leaf with two panels in a white frame, a brass handle and a stone step.
static func _door(g, foot: Vector3, n: Vector3, t: Vector3, col: Color, trim: Color, detail: int) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var hw: float = 0.56
	var high: float = 2.1
	var mid: Vector3 = foot + up * (high * 0.5 + 0.13)
	g.quad2(mid + n * 0.03, t * hw, up * (high * 0.5), n, col.darkened(0.22), col)
	if detail >= 1:
		Facade._ring(g, mid, n, t, hw, high * 0.5, 0.12, 0.08, trim)
		for k in range(2):
			g.quad(mid + n * 0.045 + up * (-0.5 + float(k) * 0.95), t * 0.36, up * 0.34, n, col.darkened(0.2))
		g.box(mid + t * 0.4 + n * 0.07 - up * 0.05, Vector3(0.05, 0.16, 0.05), Color("#C9A44A"))
	else:
		g.quad(mid + n * 0.02, t * (hw + 0.12), up * (high * 0.5 + 0.12), n, trim)
	g.box2(foot + n * 0.3 + up * 0.06, Vector3(absf(t.x) * 1.6 + absf(n.x) * 0.6, 0.12, absf(t.z) * 1.6 + absf(n.z) * 0.6), STONE.darkened(0.2), STONE.lightened(0.08))


## A pitched roof. `a` runs along the ridge and `c` across it; `length` is the house's size
## along the ridge and `span` across it. Tiles on top, a darker underside, white boards along
## the eaves and up the gables, and a gable wall at each end with a small attic window.
static func _roof(g, panes, a: Vector3, c: Vector3, length: float, span: float, h: float, wall: Color, trim: Color, roof: Color, detail: int, lit: float) -> void:
	var up: Vector3 = Vector3(0, 1, 0)
	var la: float = length * 0.5 + OVERHANG
	var sc: float = span * 0.5 + OVERHANG
	var thick: float = 0.1
	var lo: Color = roof.darkened(0.14)
	var hi: Color = roof.lightened(0.06)
	var under: Color = trim.darkened(0.3)
	var ridge: Vector3 = up * (h + RISE)
	for dir in [1.0, -1.0]:
		var o: Vector3 = c * float(dir)
		var eave: Vector3 = o * sc + up * h
		var slope_n: Vector3 = (o * RISE + up * sc).normalized()
		var lift: Vector3 = up * thick
		# The tiles, the underside, and the board along the eaves
		g.face4(eave + lift - a * la, eave + lift + a * la, ridge + lift + a * la, ridge + lift - a * la, slope_n, lo, lo, hi, hi)
		g.face4(eave - a * la, eave + a * la, ridge + a * la, ridge - a * la, slope_n * -1.0, under, under, under, under)
		g.quad(eave + up * 0.02, a * la, up * 0.1, o, trim)
		# Tile courses (0.9.58): thin dark seams across the tiles, every 0.22 m up the slope, from detail 1
		if detail >= 1:
			var seam_dir: Vector3 = (ridge - eave).normalized()
			var seam_len: float = (ridge - eave).length()
			var seam_n: int = int(seam_len / 0.22)
			for k in range(1, seam_n):
				var seam_t: float = float(k) / float(seam_n)
				var seam_c: Vector3 = eave + lift + (ridge - eave) * seam_t + slope_n * 0.01
				g.quad(seam_c, a * (la * 0.98), seam_dir * 0.02, slope_n, roof.darkened(0.3))
		# White barge boards up each gable, at the edge of the roof
		for end in [-1.0, 1.0]:
			var e: Vector3 = a * (float(end) * la)
			g.face4(eave + e - up * 0.1, eave + e + lift, ridge + e + lift, ridge + e - up * 0.1, a * float(end), trim, trim, trim, trim)
	if detail >= 1:
		g.box(ridge + up * (thick + 0.02), Vector3(absf(a.x) * (la * 2.0 - 0.04) + absf(c.x) * 0.3, 0.1, absf(a.z) * (la * 2.0 - 0.04) + absf(c.z) * 0.3), roof.darkened(0.25))
	# The gable walls, flush with the walls below, up to the underside of the roof
	var at_wall: float = RISE * OVERHANG / sc
	for end in [-1.0, 1.0]:
		var out: Vector3 = a * float(end)
		var base: Vector3 = out * (length * 0.5)
		var p0: Vector3 = base - c * (span * 0.5) + up * h
		var p1: Vector3 = base - c * (span * 0.5) + up * (h + at_wall)
		var p2: Vector3 = base + c * (span * 0.5) + up * (h + at_wall)
		var p3: Vector3 = base + c * (span * 0.5) + up * h
		var top: Vector3 = base + up * (h + RISE)
		g.face4(p0, p1, p2, p3, out, wall, wall, wall, wall)
		g.tri(p1, top, p2, out, wall)
		# A small attic window
		var mid: Vector3 = base + up * (h + 0.72)
		g.quad(mid + out * 0.03, c * 0.3, up * 0.34, out, trim)
		panes.quad2(mid + out * 0.05, c * 0.22, up * 0.26, out, Color(Facade.GLASS_LO, lit), Color(Facade.GLASS_HI, lit))
	# The soffit under the eaves, from the wall out to the edge
	for dir in [1.0, -1.0]:
		var o2: Vector3 = c * float(dir)
		g.quad(o2 * (span * 0.5 + OVERHANG * 0.5) + up * (h - 0.001), a * (length * 0.5), o2 * (OVERHANG * 0.5), up * -1.0, under)
