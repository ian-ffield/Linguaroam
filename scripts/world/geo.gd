# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Collects boxes and flat panels into ONE mesh with vertex colours. A city
## chunk or a room becomes a single draw call, which is what makes the game
## usable on old computers and in virtual machines. Boxes marked `solid` also
## get a collider when the mesh is attached.
extends RefCounted

## Each face: outward normal, and two axes u, v with u × v = normal.
const FACES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
]

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()
var solids: Array = []     # [centre, size] of boxes that block walking
var hulls: Array = []      # PackedVector3Array of sloped solids (ramps, bridge decks)


## An axis-aligned box centred on `center`.
func box(center: Vector3, size: Vector3, col: Color, solid: bool = false) -> void:
	var h := size * 0.5
	for f in FACES:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := center + n * h.dot(n.abs())
		quad(c, u * h.dot(u.abs()), v * h.dot(v.abs()), n, col)
	if solid:
		solids.append([center, size])


## A flat rectangle: centre `c`, half-sizes `du` and `dv`, facing `n`. The
## winding is fixed here, so the panel is visible from the side it faces.
func quad(c: Vector3, du: Vector3, dv: Vector3, n: Vector3, col: Color) -> void:
	var a := c - du - dv
	var b := c + du - dv
	var d := c + du + dv
	var e := c - du + dv
	var p := PackedVector3Array([a, b, d, e])
	# a, b, d run counter-clockwise when seen from the side n points to. Godot
	# treats clockwise as the front, so swap two corners when that is the case.
	if du.cross(dv).dot(n) > 0.0:
		p = PackedVector3Array([a, e, d, b])
	var base := verts.size()
	var lin := col.srgb_to_linear()
	for i in 4:
		verts.append(p[i])
		norms.append(n)
		cols.append(lin)
	idx.append(base)
	idx.append(base + 1)
	idx.append(base + 2)
	idx.append(base)
	idx.append(base + 2)
	idx.append(base + 3)


## A flat rectangle whose colour runs from `col_lo` at its -dv edge to `col_hi` at its +dv
## edge. This is how shading is painted into the mesh: a wall that is darker at its foot or
## under its eaves costs nothing to draw, so it works on the lowest graphics level too.
func quad2(c: Vector3, du: Vector3, dv: Vector3, n: Vector3, col_lo: Color, col_hi: Color) -> void:
	face4(c - du - dv, c + du - dv, c + du + dv, c - du + dv, n, col_lo, col_lo, col_hi, col_hi)


## A four-cornered face that need not be a rectangle (a roof slope, for one). The corners
## run round the face in either direction, each with its own colour. The winding is fixed
## here, so the face is visible from the side `n` points to.
func face4(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var p := PackedVector3Array([a, b, c, d])
	var pc := PackedColorArray([ca, cb, cc, cd])
	if (b - a).cross(c - a).dot(n) > 0.0:
		p = PackedVector3Array([a, d, c, b])
		pc = PackedColorArray([ca, cd, cc, cb])
	var base := verts.size()
	for i in 4:
		verts.append(p[i])
		norms.append(n)
		cols.append(pc[i].srgb_to_linear())
	idx.append(base)
	idx.append(base + 1)
	idx.append(base + 2)
	idx.append(base)
	idx.append(base + 2)
	idx.append(base + 3)


## A box whose sides run from `col_lo` at the bottom to `col_hi` at the top. The top face is
## `col_hi` and the bottom face `col_lo`.
func box2(center: Vector3, size: Vector3, col_lo: Color, col_hi: Color, solid: bool = false) -> void:
	var h := size * 0.5
	var up := Vector3(0, h.y, 0)
	quad(center + up, Vector3(0, 0, h.z), Vector3(h.x, 0, 0), Vector3.UP, col_hi)
	quad(center - up, Vector3(h.x, 0, 0), Vector3(0, 0, h.z), Vector3.DOWN, col_lo)
	quad2(center + Vector3(h.x, 0, 0), Vector3(0, 0, h.z), up, Vector3.RIGHT, col_lo, col_hi)
	quad2(center - Vector3(h.x, 0, 0), Vector3(0, 0, h.z), up, Vector3.LEFT, col_lo, col_hi)
	quad2(center + Vector3(0, 0, h.z), Vector3(h.x, 0, 0), up, Vector3.BACK, col_lo, col_hi)
	quad2(center - Vector3(0, 0, h.z), Vector3(h.x, 0, 0), up, Vector3.FORWARD, col_lo, col_hi)
	if solid:
		solids.append([center, size])


## A solid with a sloped top (a ramp or a bridge deck piece): the convex hull
## of its corner points. Walkable and drivable like a box.
func hull(points: PackedVector3Array) -> void:
	hulls.append(points)


## One triangle, facing the side that `n` points to. Its winding is fixed here.
func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var p := PackedVector3Array([a, b, c])
	if (b - a).cross(c - a).dot(n) > 0.0:
		p = PackedVector3Array([a, c, b])
	var base := verts.size()
	var lin := col.srgb_to_linear()
	for i in 3:
		verts.append(p[i])
		norms.append(n)
		cols.append(lin)
	idx.append(base)
	idx.append(base + 1)
	idx.append(base + 2)


## A smooth solid built from cross-section rings laid one after another along an axis.
## Every ring has the same number of points, in the same order. Each face takes the
## colour of the first band whose height limit is above its middle: bands is
## [[limit, colour], ...]. Both ends are closed with a fan.
func loft(rings: Array, bands: Array) -> void:
	for i in rings.size() - 1:
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		var axis := (_ring_centre(r0) + _ring_centre(r1)) * 0.5
		var count := r0.size()
		for j in count:
			var k := (j + 1) % count
			var a: Vector3 = r0[j]
			var b: Vector3 = r0[k]
			var c: Vector3 = r1[k]
			var d: Vector3 = r1[j]
			var mid := (a + b + c + d) * 0.25
			var n := (b - a).cross(d - a).normalized()
			if n.dot(mid - axis) < 0.0:
				n = -n
			var col := _band_colour(mid.y, bands)
			tri(a, b, c, n, col)
			tri(a, c, d, n, col)
	for end_index in [0, rings.size() - 1]:
		var ring: PackedVector3Array = rings[end_index]
		var other: PackedVector3Array = rings[1 if end_index == 0 else rings.size() - 2]
		var centre := _ring_centre(ring)
		var face := (centre - _ring_centre(other)).normalized()
		var cap_col := _band_colour(centre.y, bands)
		for j in ring.size():
			tri(centre, ring[j], ring[(j + 1) % ring.size()], face, cap_col)


func _ring_centre(ring: PackedVector3Array) -> Vector3:
	var total := Vector3.ZERO
	for p in ring:
		total += p
	return total / float(ring.size())


func _band_colour(y: float, bands: Array) -> Color:
	for band in bands:
		if y < float(band[0]):
			var col: Color = band[1]
			return col
	var last: Color = bands[bands.size() - 1][1]
	return last


## The merged mesh, or null when nothing was added.
func mesh() -> ArrayMesh:
	if verts.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## Puts the merged mesh under `root`, with colliders for the solid boxes.
func attach(root: Node3D, material: Material) -> MeshInstance3D:
	var am := mesh()
	var mi: MeshInstance3D = null
	if am != null:
		mi = MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = material
		root.add_child(mi)
	if not solids.is_empty() or not hulls.is_empty():
		var body := StaticBody3D.new()
		root.add_child(body)
		for s in solids:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = s[1]
			cs.shape = shape
			cs.position = s[0]
			body.add_child(cs)
		for pts in hulls:
			var hs := CollisionShape3D.new()
			var convex := ConvexPolygonShape3D.new()
			convex.points = pts
			hs.shape = convex
			body.add_child(hs)
	return mi
