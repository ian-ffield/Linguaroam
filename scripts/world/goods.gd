# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The goods on the shop shelves and the fruit stands (0.9.60). Each product is drawn as the thing it is: a carton
## of milk, a bottle of water, a loaf, a banana, a tube of toothpaste. Before, the shelves held plain coloured boxes.
## `item` picks the shape from the product's id. It is given the spot of one item on the shelf: its bottom centre
## (`base`), the way the shelf runs (`t`) and the way the item faces (`n`), and its width (`iw`) and height (`ih`),
## the same numbers the shelf layout uses.
extends RefCounted

const Geo := preload("res://scripts/world/geo.gd")
const SEG := 10                   # sides of each round shape: enough to read as round at arm's length
const UP := Vector3.UP


## One item of a product on a shelf, drawn as its own shape.
static func item(g: Geo, id: String, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float, col: Color) -> void:
	if id == "mjolk" or id == "juice":
		_carton(g, base, t, n, iw, ih, col, Color("#2E6FB0") if id == "mjolk" else Color("#FFF2D5"))
	elif id == "vatten" or id == "hostmedicin":
		_bottle(g, base, iw, ih, col)
	elif id == "yoghurt":
		_tub(g, base, iw, ih, col)
	elif id == "kosttillskott":
		_jar(g, base, iw, ih, col)
	elif id == "ost" or id == "smorgas":
		_wedge(g, base, t, n, iw, ih, col)
	elif id == "agg":
		_eggs(g, base, t, n, iw, ih)
	elif id == "brod" or id == "ragbrod":
		_loaf(g, base, t, iw, ih, col)
	elif id == "wienerbrod":
		_bun(g, base, iw, ih, col)
	elif id == "apple":
		_apple(g, base, iw, ih, col)
	elif id == "banan":
		_banana(g, base, t, iw, ih, col)
	elif id == "tandkram":
		_paste_tube(g, base, t, n, iw, ih, col)
	elif id == "tandborste":
		_toothbrush(g, base, t, n, iw, ih, col)
	else:
		_pack(g, base, t, n, iw, ih, col)


## The size of a box that runs `along` the shelf and `out` from it, `high` tall, with the box's axes
## turned to the shelf (the same reckoning as the shelf layout's boxes).
static func _size(t: Vector3, n: Vector3, along: float, out: float, high: float) -> Vector3:
	return Vector3(absf(t.x) * along + absf(n.x) * out, high, absf(t.z) * along + absf(n.z) * out)


## A box standing on `base`, `along` long, `out` deep and `high` tall.
static func _block(g: Geo, base: Vector3, t: Vector3, n: Vector3, along: float, out: float, high: float, col: Color) -> void:
	g.box(base + UP * (high * 0.5), _size(t, n, along, out, high), col)


## A ring of SEG points round `c`, in the plane of the unit vectors `u` and `v`, `r` from the centre.
static func _ring(c: Vector3, u: Vector3, v: Vector3, r: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for k in SEG:
		var a: float = TAU * float(k) / float(SEG)
		ring.append(c + (u * cos(a) + v * sin(a)) * r)
	return ring


## A solid of revolution along the points `pts`, with radius `rad[i]` at each point: a bottle, a loaf, a banana,
## a tube. Each ring lies across the path at its point, so the shape works along any direction.
static func _tube(g: Geo, pts: Array, rad: Array, col: Color) -> void:
	var rings: Array = []
	var last: int = pts.size() - 1
	for i in pts.size():
		var here: Vector3 = pts[i]
		var before: Vector3 = pts[maxi(i - 1, 0)]
		var after: Vector3 = pts[mini(i + 1, last)]
		var dir: Vector3 = after - before
		if dir.dot(dir) < 0.00000001:
			dir = UP
		dir = dir.normalized()
		var u: Vector3 = dir.cross(UP)
		if u.dot(u) < 0.000001:
			u = dir.cross(Vector3.RIGHT)
		u = u.normalized()
		var v: Vector3 = dir.cross(u).normalized()
		rings.append(_ring(here, u, v, maxf(float(rad[i]), 0.002)))
	g.loft(rings, [[1000.0, col]])


## A carton of milk or juice: a box with a gable top and a band of colour on the front.
static func _carton(g: Geo, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float, col: Color, band: Color) -> void:
	var depth: float = minf(iw, 0.3) * 0.9
	var body: float = ih * 0.8
	_block(g, base, t, n, iw, depth, body, col)
	_block(g, base + UP * body, t, n, iw * 0.92, depth * 0.8, ih * 0.2, col.darkened(0.06))
	g.box(base + UP * (body * 0.5) + n * (depth * 0.5 + 0.001), _size(t, n, iw * 0.92, 0.002, body * 0.28), band)


## A bottle with a dark cap: water, or a bottle of medicine.
static func _bottle(g: Geo, base: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = minf(iw * 0.5, 0.05)
	var pts: Array = [base, base + UP * ih * 0.1, base + UP * ih * 0.8, base + UP * ih * 0.9, base + UP * ih * 0.94]
	var rad: Array = [r * 0.85, r, r, r * 0.5, r * 0.38]
	_tube(g, pts, rad, col)
	_tube(g, [base + UP * ih * 0.93, base + UP * ih * 1.02], [r * 0.42, r * 0.42], Color("#2B2F36"))


## A pot of yoghurt: a slightly tapered cup with a white lid.
static func _tub(g: Geo, base: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = minf(iw * 0.5, 0.07)
	_tube(g, [base, base + UP * ih * 0.9], [r * 0.82, r], col)
	_tube(g, [base + UP * ih * 0.9, base + UP * ih * 0.97], [r * 1.02, r * 1.02], Color("#FFFFFF"))


## A jar with a lid: vitamin tablets.
static func _jar(g: Geo, base: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = minf(iw * 0.5, 0.06)
	_tube(g, [base, base + UP * ih * 0.85], [r * 0.92, r], col)
	_tube(g, [base + UP * ih * 0.85, base + UP * ih * 0.97], [r * 1.04, r * 1.04], Color("#FFFFFF"))


## A wedge of cheese, or a triangular sandwich: a triangular prism lying along `t`, its sloping face towards
## the front (`n`) and up. Its bottom rests on the shelf, so it has no bottom face.
static func _wedge(g: Geo, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float, col: Color) -> void:
	var a: float = iw * 0.5
	var d: float = minf(iw, 0.3) * 0.5
	var p0: Vector3 = base + t * (-a) + n * (-d)
	var p1: Vector3 = base + t * (-a) + n * d
	var p2: Vector3 = base + t * (-a) + UP * ih + n * (-d)
	var q0: Vector3 = base + t * a + n * (-d)
	var q1: Vector3 = base + t * a + n * d
	var q2: Vector3 = base + t * a + UP * ih + n * (-d)
	var slope: Vector3 = (UP + n).normalized()
	g.tri(p0, p1, p2, -t, col)
	g.tri(q0, q2, q1, t, col)
	g.tri(p1, p2, q2, slope, col)
	g.tri(p1, q2, q1, slope, col)
	g.tri(p0, q0, q2, -n, col)
	g.tri(p0, q2, p2, -n, col)


## A pack of six eggs: a cardboard tray with the eggs standing in two rows of three. Each egg is an ovoid,
## a swelling profile from a point at its base to a point at its top.
static func _eggs(g: Geo, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float) -> void:
	var tray: float = ih * 0.25
	_block(g, base, t, n, iw, minf(iw, 0.3) * 0.8, tray, Color("#B8A88A"))
	for k in 6:
		var col_i: int = k % 3
		var row_i: int = floori(float(k) / 3.0)
		var along: float = (float(col_i) - 1.0) * iw * 0.3
		var across: float = (float(row_i) - 0.5) * 0.09
		var c: Vector3 = base + t * along + n * across + UP * tray
		var pts: Array = []
		var rad: Array = []
		for m in 5:
			var s: float = float(m) / 4.0
			pts.append(c + UP * (0.05 * s))
			rad.append(0.021 * sin(PI * s))
		_tube(g, pts, rad, Color("#F4EDE0"))


## A loaf: a rounded log lying along `t`, its ends a little smaller.
static func _loaf(g: Geo, base: Vector3, t: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = ih * 0.5
	var a: float = iw * 0.5 - r * 0.2
	var lift: Vector3 = UP * (ih * 0.5)
	var pts: Array = [base + t * (-a) + lift, base + t * (-a * 0.5) + lift, base + lift, base + t * (a * 0.5) + lift, base + t * a + lift]
	_tube(g, pts, [r * 0.55, r * 0.95, r, r * 0.95, r * 0.55], col)


## A pastry (wienerbröd): a squat round bun with a domed top, wider than it is tall.
static func _bun(g: Geo, base: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = minf(iw * 0.42, ih * 0.9)
	_tube(g, [base + UP * 0.002, base + UP * ih * 0.45, base + UP * ih * 0.9], [r * 0.85, r, r * 0.4], col)


## An apple: a round ball, with a short stalk on top.
static func _apple(g: Geo, base: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = minf(minf(iw * 0.5, ih * 0.5), 0.045)
	var c: Vector3 = base + UP * r
	var pts: Array = []
	var rad: Array = []
	for k in 9:
		var phi: float = PI * (float(k) / 8.0 - 0.5)
		pts.append(c + UP * (r * sin(phi)))
		rad.append(r * cos(phi))
	_tube(g, pts, rad, col)
	_tube(g, [c + UP * (r * 0.95), c + UP * (r * 1.4)], [0.004, 0.004], Color("#5B4030"))


## A banana: a curved finger lying along `t`, lifted off the shelf in an arch.
static func _banana(g: Geo, base: Vector3, t: Vector3, iw: float, ih: float, col: Color) -> void:
	var pts: Array = []
	var rad: Array = []
	for k in 6:
		var s: float = float(k) / 5.0
		pts.append(base + t * (iw * (s - 0.5)) + UP * (0.012 + ih * 0.5 * sin(PI * s)))
		rad.append(0.013)
	_tube(g, pts, rad, col)


## A tube of toothpaste, lying along `t`, rounded at one end and capped at the other.
static func _paste_tube(g: Geo, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float, col: Color) -> void:
	var r: float = ih * 0.5
	var c: Vector3 = base + UP * r
	var a: float = iw * 0.4
	_tube(g, [c + t * (-a), c + t * a], [r, r * 0.7], col)
	g.box(c + t * (a + 0.012), _size(t, n, 0.024, r * 1.1, r * 1.1), Color("#F4F1E6"))


## A toothbrush lying flat: a handle, a thicker head and white bristles on the head.
static func _toothbrush(g: Geo, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float, col: Color) -> void:
	var h: float = ih * 0.4
	var head: float = h * 1.6
	g.box(base + UP * (h * 0.5) + t * (-iw * 0.125), _size(t, n, iw * 0.75, 0.016, h), col)
	g.box(base + UP * (head * 0.5) + t * (iw * 0.375), _size(t, n, iw * 0.25, 0.024, head), col)
	g.box(base + UP * (head + 0.004) + t * (iw * 0.375), _size(t, n, iw * 0.22, 0.02, 0.008), Color("#F4F1E6"))


## A packet or box with a white label on its front: pasta, cereal, tablets. Packaged goods are boxes, so it
## is drawn as one, with its name panel on the front.
static func _pack(g: Geo, base: Vector3, t: Vector3, n: Vector3, iw: float, ih: float, col: Color) -> void:
	var depth: float = minf(iw, 0.3)
	_block(g, base, t, n, iw, depth, ih, col)
	g.box(base + UP * (ih * 0.55) + n * (depth * 0.5 + 0.001), _size(t, n, iw * 0.7, 0.002, ih * 0.4), Color("#FFFFFF"))
