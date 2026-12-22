# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Smooth, shaped meshes for characters: ellipsoids (heads, hands, eyes, shoes),
## revolved profiles (the torso, skirts) and tapered limbs. Every builder gives smooth
## normals and triangles that face outwards, so the parts can be baked together like any
## other part (MeshBaker reads the normals and the node scale).
extends RefCounted


## An ellipsoid with radii (x, y, z), centred on the origin. `lat0` and `lat1` (radians,
## -PI/2 at the bottom, PI/2 at the top) cut it into a bowl or a cap, which is how the hair
## caps are made.
static func ellipsoid(radii: Vector3, segs: int = 16, rings: int = 10, lat0: float = -PI * 0.5, lat1: float = PI * 0.5) -> ArrayMesh:
	var pos: Array = []
	var nrm: Array = []
	for i in rings + 1:
		var lat := lerpf(lat0, lat1, float(i) / rings)
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		for j in segs:
			var lon := TAU * float(j) / segs
			var p := Vector3(radii.x * cos(lat) * cos(lon), radii.y * sin(lat), radii.z * cos(lat) * sin(lon))
			# The normal of an ellipsoid is the gradient of its equation: p divided by radii squared
			var n := Vector3(p.x / (radii.x * radii.x), p.y / (radii.y * radii.y), p.z / (radii.z * radii.z)).normalized()
			row_p.append(p)
			row_n.append(n)
		pos.append(row_p)
		nrm.append(row_n)
	return _grid(pos, nrm, segs)


## A solid of revolution around the Y axis. `profile` lists (radius, height) pairs from the
## top downwards along the outside, so the normals face outwards. Scale the node that
## holds the mesh afterwards to make an oval body: the normals follow the scale.
static func revolve(profile: PackedVector2Array, segs: int = 16) -> ArrayMesh:
	var pos: Array = []
	var nrm: Array = []
	var last := profile.size() - 1
	for i in profile.size():
		var t: Vector2 = profile[mini(i + 1, last)] - profile[maxi(i - 1, 0)]
		var n2: Vector2 = Vector2(-t.y, t.x).normalized() if t.length() > 0.000001 else Vector2(1.0, 0.0)
		var p: Vector2 = profile[i]
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		for j in segs:
			var a := TAU * float(j) / segs
			row_p.append(Vector3(p.x * cos(a), p.y, p.x * sin(a)))
			row_n.append(Vector3(n2.x * cos(a), n2.y, n2.x * sin(a)))
		pos.append(row_p)
		nrm.append(row_n)
	return _grid(pos, nrm, segs)


## A tapered limb hanging down from the origin: a rounded top, a body that is `mid_r`
## thick in the middle, and a rounded bottom. `length` runs between the two ends of the body.
static func tapered(top_r: float, mid_r: float, bottom_r: float, length: float, segs: int = 12) -> ArrayMesh:
	var profile := PackedVector2Array()
	var caps := 4
	for k in caps + 1:
		var a := PI * 0.5 * (1.0 - float(k) / caps)
		profile.append(Vector2(top_r * cos(a), top_r * sin(a)))
	for k in range(1, 6):
		var t := float(k) / 6.0
		var r := lerpf(top_r, bottom_r, t) + (mid_r - (top_r + bottom_r) * 0.5) * 4.0 * t * (1.0 - t)
		profile.append(Vector2(r, -length * t))
	for k in caps + 1:
		var a := -PI * 0.5 * float(k) / caps
		profile.append(Vector2(bottom_r * cos(a), -length + bottom_r * sin(a)))
	return revolve(profile, segs)


## A smooth tube along the Y axis whose cross-sections are ovals of any size, each with its
## own centre. `rings` lists [y, rx, rz, ox, oz] from the top downwards: an oval rx wide (half)
## and rz deep (half), centred on (ox, oz). A ring with rx = 0 closes that end. This is how
## the torso gets shoulders, a chest, a waist and hips, and a calf sits behind its shin.
static func tube(rings: Array, segs: int = 16) -> ArrayMesh:
	var pos: Array = []
	var nrm: Array = []
	var last := rings.size() - 1
	for i in rings.size():
		var r: Array = rings[i]
		var above: Array = rings[maxi(i - 1, 0)]
		var below: Array = rings[mini(i + 1, last)]
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		for j in segs:
			var a := TAU * float(j) / segs
			var ca := cos(a)
			var sa := sin(a)
			var p := Vector3(float(r[3]) + float(r[1]) * ca, float(r[0]), float(r[4]) + float(r[2]) * sa)
			var n := Vector3.UP if i == 0 else Vector3.DOWN
			if float(r[1]) > 0.000001 and float(r[2]) > 0.000001:
				# Across the ring and along the tube: the normal is square to both, and points outwards
				var round_it := Vector3(-float(r[1]) * sa, 0.0, float(r[2]) * ca)
				var p_up := Vector3(float(above[3]) + float(above[1]) * ca, float(above[0]), float(above[4]) + float(above[2]) * sa)
				var p_down := Vector3(float(below[3]) + float(below[1]) * ca, float(below[0]), float(below[4]) + float(below[2]) * sa)
				n = round_it.cross(p_down - p_up).normalized()
				if n.dot(Vector3(ca, 0.0, sa)) < 0.0:
					n = -n
			row_p.append(p)
			row_n.append(n)
		pos.append(row_p)
		nrm.append(row_n)
	return _grid(pos, nrm, segs)


## A box with flat faces, centred on the origin (eyebrows, soles).
static func box(size: Vector3) -> ArrayMesh:
	var h := size * 0.5
	var verts: Array = []
	var norms: Array = []
	var idx: Array = []
	var faces := [[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)]]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h.dot(n.abs())
		var du := u * h.dot(u.abs())
		var dv := v * h.dot(v.abs())
		_emit(verts, norms, idx, c - du - dv, c + du - dv, c + du + dv, n, n, n)
		_emit(verts, norms, idx, c - du - dv, c + du + dv, c - du + dv, n, n, n)
	return _mesh(verts, norms, idx)


## Joins rings of points into triangles. Each ring has `segs` points, and the last point of
## a ring joins back to the first. Every point is stored once and shared by the triangles
## round it (an indexed mesh), which makes a character about a fifth of the size it was.
static func _grid(pos: Array, nrm: Array, segs: int) -> ArrayMesh:
	var verts: Array = []
	var norms: Array = []
	var idx: Array = []
	for r in pos.size():
		var p: PackedVector3Array = pos[r]
		var n: PackedVector3Array = nrm[r]
		for j in segs:
			verts.append(p[j])
			norms.append(n[j])
	for r in pos.size() - 1:
		for j in segs:
			var k: int = (j + 1) % segs
			var a: int = r * segs + j
			var b: int = r * segs + k
			var c: int = (r + 1) * segs + k
			var d: int = (r + 1) * segs + j
			_tri(verts, norms, idx, a, b, c)
			_tri(verts, norms, idx, a, c, d)
	return _mesh(verts, norms, idx)


## One triangle between three stored points. Godot shows the side whose winding is clockwise,
## so (b - a) x (c - a) must point against the outward normals: the corners are swapped when
## it does not. A triangle with no area (at the pole of a ball) is left out.
static func _tri(verts: Array, norms: Array, idx: Array, a: int, b: int, c: int) -> void:
	var pa: Vector3 = verts[a]
	var pb: Vector3 = verts[b]
	var pc: Vector3 = verts[c]
	var face: Vector3 = (pb - pa).cross(pc - pa)
	if face.length_squared() < 0.00000000000001:
		return
	var na: Vector3 = norms[a]
	var nb: Vector3 = norms[b]
	var nc: Vector3 = norms[c]
	if face.dot(na + nb + nc) > 0.0:
		idx.append_array([a, c, b])
	else:
		idx.append_array([a, b, c])


## One triangle with a normal per corner. Godot shows the side whose winding is clockwise,
## so (b - a) x (c - a) must point against the outward normal: swap two corners when it does not.
static func _emit(verts: Array, norms: Array, idx: Array, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	var base := verts.size()
	verts.append_array([a, b, c])
	norms.append_array([na, nb, nc])
	idx.append_array([base, base + 1, base + 2])


static func _mesh(verts: Array, norms: Array, idx: Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts)
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array(norms)
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(idx)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
