# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A car made of plain shapes (0.9.39): a body, a bonnet, a cabin with glass on every side, a dark roof,
## headlamps, tail lamps, bumpers and four tyres. The same model is used for the cars that drive on the
## streets and for the parked ones. The car's front is at +x, and its length runs along x when `along_x`,
## otherwise along z (front at +z).
const Geo := preload("res://scripts/world/geo.gd")

const GLASS := Color("#2E3A4A")
const TYRE := Color("#1E1E1E")
const TRIM := Color("#2B2F36")
const HEAD := Color("#FFF6D5")
const TAIL := Color("#C0392B")


## Adds a car to `g`, centred on `c`, painted `col`. A parked car is `solid` (its body is a wall to walk into, 0.9.62);
## a car on the road is not, because it moves and a collider cannot move with it.
static func add(g: Geo, c: Vector3, col: Color, along_x: bool, solid: bool = false) -> void:
	var roof := col.darkened(0.18)
	# the body and the bonnet (a little lower at the front), then the cabin on top
	_box(g, c, along_x, Vector3(0.0, 0.5, 0.0), Vector3(4.0, 0.72, 1.9), col, solid)
	_box(g, c, along_x, Vector3(1.22, 0.46, 0.0), Vector3(1.0, 0.56, 1.84), col, solid)
	_box(g, c, along_x, Vector3(-0.2, 1.12, 0.0), Vector3(2.1, 0.62, 1.74), roof, solid)
	# glass: a band on each side, the windscreen at the front and the rear window
	for side in [-1.0, 1.0]:
		_quad(g, c, along_x, Vector3(-0.2, 1.14, 0.875 * side), Vector3(0.95, 0.0, 0.0), Vector3(0.0, 0.24, 0.0),
			Vector3(0.0, 0.0, side), GLASS)
	_quad(g, c, along_x, Vector3(0.9, 1.14, 0.0), Vector3(0.0, 0.0, 0.8), Vector3(0.0, 0.24, 0.0), Vector3(1.0, 0.0, 0.0), GLASS)
	_quad(g, c, along_x, Vector3(-1.2, 1.14, 0.0), Vector3(0.0, 0.0, 0.8), Vector3(0.0, 0.24, 0.0), Vector3(-1.0, 0.0, 0.0), GLASS)
	# lamps and bumpers at each end
	for side in [-1.0, 1.0]:
		_box(g, c, along_x, Vector3(2.02, 0.62, 0.62 * side), Vector3(0.05, 0.14, 0.36), HEAD, solid)
		_box(g, c, along_x, Vector3(-2.02, 0.62, 0.62 * side), Vector3(0.05, 0.14, 0.36), TAIL, solid)
	_box(g, c, along_x, Vector3(2.03, 0.3, 0.0), Vector3(0.1, 0.24, 1.8), TRIM, solid)
	_box(g, c, along_x, Vector3(-2.03, 0.3, 0.0), Vector3(0.1, 0.24, 1.8), TRIM, solid)
	# four tyres, standing out a little from the sides
	for wx in [-1.3, 1.3]:
		for wz in [-0.98, 0.98]:
			_box(g, c, along_x, Vector3(wx, 0.25, wz), Vector3(0.72, 0.5, 0.24), TYRE, solid)


## A point or a size written for a car along x, turned to along z when needed.
static func _m(v: Vector3, along_x: bool) -> Vector3:
	return v if along_x else Vector3(v.z, v.y, v.x)


static func _box(g: Geo, c: Vector3, along_x: bool, p: Vector3, size: Vector3, col: Color, solid: bool = false) -> void:
	g.box(c + _m(p, along_x), _m(size, along_x), col, solid)


## A flat panel: `p` its centre, `du` and `dv` its half-sizes, `n` the way it faces.
static func _quad(g: Geo, c: Vector3, along_x: bool, p: Vector3, du: Vector3, dv: Vector3, n: Vector3, col: Color) -> void:
	g.quad(c + _m(p, along_x), _m(du, along_x), _m(dv, along_x), _m(n, along_x), col)
