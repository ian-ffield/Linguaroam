# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
## Z-fighting scan (QA flicker pass). Finds pairs of surfaces that face the same way, lie within MAX_GAP of each other
## and have different colours. The depth buffer cannot tell such a pair apart, so it shimmers as the camera moves.
## The audit's class 4 looks only at horizontal top faces; this scan reads every visible static triangle: walls,
## facades, window frames, roofs, paving, kerbs and props. Moving things (people, traffic) are skipped, as in the audit.
##
## Depth precision: with near plane NEAR and a 24-bit depth buffer, two surfaces a gap s apart are told apart only
## out to d* = sqrt(s * NEAR * 2^24) metres; beyond d* they can flicker, up to the view's far plane. Each pair is put
## in a zone by d*: near (under ZONE_NEAR metres), mid (under ZONE_MID) and far (under ZONE_FAR, the High far plane).
##
## Usage (headless, as a scene; see tools/test_zfight.py):
##   godot --headless --path <project> --scene res://tools/zfight_scan.tscn -- --out=/abs/path/zfight.json

const QaBoot := preload("res://tools/qa_boot.gd")
const CityScript := preload("res://scripts/world/city.gd")

const NEAR := 0.8              # camera.near in world.gd
const MAX_GAP := 0.016         # pairs further apart than 16 mm cannot flicker within the High far plane (460 m)
const BIN := 0.002             # offset bin (m) for the plane buckets; a pair sits in the same or the next bin
const CELL := 8.0              # 3D hash cell (m) inside a bucket
const BIG := 20.0              # a triangle spanning more than this (m) is compared with the whole bucket
const EPS := 1e-4              # separating-axis tolerance (0.1 mm): edge contact is not an overlap
const OFF_BIAS := 1 << 20      # keeps the packed bin index positive
const BIN_BITS := 1 << 21
const ZONE_NEAR := 100.0
const ZONE_MID := 220.0
const ZONE_FAR := 460.0
const DEPTH_STEPS := 16777216.0   # 2^24
const VIS_LIFT := 0.02           # the visibility ray starts this far in front of the face (m), clear of its own plane
const VIS_RANGE := 40.0          # rays that test a face reach this far (m): a room is shallower than this, a street is not
const VIS_TILT := 0.5            # cosine of the tilt of the side rays from the normal (60 degrees)
const CHECK_AT := Vector3(0, 2000, 0)   # where _rays_work keeps its two triangles, far from the town
const VIS_GROUND := -0.5         # a normal pointing more down than this faces the ground: a camera above never sees it

var world: Node3D
var out_path := "zfight.json"
var _p := PackedVector3Array()    # three corners per triangle, in world space
var _n := PackedVector3Array()    # intended facing normal per triangle (see _add)
var _col := PackedInt32Array()
var _own := PackedInt32Array()
var _area := PackedFloat32Array()
var _clear := PackedByteArray()   # 1 for glass: it is scanned, but it does not hide what is behind it
var _col_names: Array = []
var _col_lookup := {}
var _own_names: Array = []
var _own_lookup := {}
var _stats := {"triangles": 0, "box_meshes": 0, "array_meshes": 0, "meshes_not_scanned": 0,
	"same_colour_coplanar_pairs": 0, "flicker_pairs": 0, "visible_pairs": 0}
var _pairs: Array = []
var _probe := Vector3.ZERO
var _probe_r := -1.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--probe="):
			# --probe=x,y,z,r: list every triangle whose centre is within r metres of (x, y, z), and stop there
			var v := a.substr(8).split(",")
			_probe = Vector3(float(v[0]), float(v[1]), float(v[2]))
			_probe_r = float(v[3])
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	world = QaBoot.build_town(get_tree().root, 10.0)
	_build_all_chunks()
	for child in world.get_children():
		_walk(child, true)
	for chunk in world.city.get_children():
		_walk(chunk, false)
	print("zfight: %d triangles (%d box meshes, %d chunk meshes, %d other meshes not scanned) in %d ms" % [
		_stats["triangles"], _stats["box_meshes"], _stats["array_meshes"], _stats["meshes_not_scanned"],
		Time.get_ticks_msec() - t0])
	if _probe_r > 0.0:
		_dump_probe()
		get_tree().quit(0)
		return
	var t1 := Time.get_ticks_msec()
	_find_pairs()
	print("zfight: %d flicker pairs, %d same-colour coplanar pairs, in %d ms" % [_stats["flicker_pairs"],
		_stats["same_colour_coplanar_pairs"], Time.get_ticks_msec() - t1])
	await _classify_visibility()
	_write()
	get_tree().quit(0)


## Marks each pair visible or hidden. A camera sees a face only from its front, so a pair is visible when its normal points
## up or sideways and some ray from it meets no surface within VIS_RANGE. The ray is tested against every scanned triangle:
## the scene's own colliders are not enough, because house walls are drawn without them.
func _classify_visibility() -> void:
	await get_tree().physics_frame
	var body := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_blockers())
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	world.add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	if not _rays_work(space):
		push_error("zfight: the rays do not stop at the surfaces a camera sees; the visible flags would be wrong")
		get_tree().quit(1)
		return
	for f in _pairs:
		var n := Vector3(f["normal"][0], f["normal"][1], f["normal"][2])
		var at := Vector3(f["x"], f["y"], f["z"])
		var seen := false
		if n.y >= VIS_GROUND:
			seen = _sees(space, at, n.normalized())
		f["visible"] = seen
		if seen:
			_stats["visible_pairs"] += 1
	print("zfight: %d of %d flicker pairs are visible" % [_stats["visible_pairs"], _pairs.size()])


## The triangles that hide things from a camera, wound for the rays. A camera sees only the front of a triangle, so a wall
## hides what is behind it. A ray here runs the other way, from the face to the camera, and meets that wall from behind;
## a one-sided collision triangle stops a ray only at its front. So each triangle is turned round. Glass is left out.
## Two triangles far above the town, one facing up and one facing down, let _rays_work check this.
func _blockers() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in _n.size():
		if _clear[i] == 0:
			_turned(out, _p[i * 3], _p[i * 3 + 1], _p[i * 3 + 2], _n[i])
	for k in 2:
		var o := CHECK_AT + Vector3(10.0 * k, 0, 0)
		_turned(out, o + Vector3(-1, 0, -1), o + Vector3(1, 0, -1), o + Vector3(0, 0, 1), Vector3.UP if k == 0 else Vector3.DOWN)
	return out


## Adds a triangle whose collision front is the side away from `n`. Godot's front is clockwise.
func _turned(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var swap := (b - a).cross(c - a).dot(n) < 0.0
	out.append(a)
	out.append(c if swap else b)
	out.append(b if swap else c)


## A surface facing up hides what is under it from a camera above, and nothing else; one facing down, the reverse.
func _rays_work(space: PhysicsDirectSpaceState3D) -> bool:
	for k in 2:
		var o := CHECK_AT + Vector3(10.0 * k, 0, 0)
		var up_free := space.intersect_ray(PhysicsRayQueryParameters3D.create(o + Vector3.DOWN, o + Vector3.UP)).is_empty()
		var down_free := space.intersect_ray(PhysicsRayQueryParameters3D.create(o + Vector3.UP, o + Vector3.DOWN)).is_empty()
		if up_free != (k == 1) or down_free != (k == 0):
			return false
	return true


## True when some ray from just in front of the face reaches VIS_RANGE unobstructed: the ray straight out, or one of eight
## rays tilted from it. A face at the back of a room is blocked on every side; a face on a street is not.
func _sees(space: PhysicsDirectSpaceState3D, at: Vector3, n: Vector3) -> bool:
	var start := at + n * VIS_LIFT
	var t1: Vector3 = n.cross(Vector3.UP) if absf(n.y) < 0.9 else n.cross(Vector3.RIGHT)
	t1 = t1.normalized()
	var t2 := n.cross(t1)
	var dirs: Array = [n]
	for k in range(8):
		var a := TAU * float(k) / 8.0
		dirs.append(n * VIS_TILT + (t1 * cos(a) + t2 * sin(a)) * sqrt(1.0 - VIS_TILT * VIS_TILT))
	for d in dirs:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + d * VIS_RANGE)).is_empty():
			return true
	return false


## Builds every chunk of the city synchronously, so the whole grid is in the scene for the scan (as in the audit).
func _build_all_chunks() -> void:
	for kx in range(CityScript.CHUNK_MIN, CityScript.CHUNK_MAX + 1):
		for kz in range(CityScript.CHUNK_MIN, CityScript.CHUNK_MAX + 1):
			world.city._start_job(Vector2i(kx, kz), world.city.detail)
			var guard := 0
			while not world.city._job.is_empty() and guard < 500000:
				world.city._step_job()
				guard += 1


func _walk(node: Node, town: bool) -> void:
	if node.get_script() != null and node != world:
		return
	if node is MeshInstance3D and node.mesh != null and node.is_visible_in_tree():
		var mi: MeshInstance3D = node
		if town and mi.mesh is BoxMesh:
			_box(mi)
		elif not town and mi.mesh is ArrayMesh:
			_array(mi)
		else:
			_stats["meshes_not_scanned"] += 1
	elif node is MultiMeshInstance3D:
		_stats["meshes_not_scanned"] += 1
	for c in node.get_children():
		if c is StaticBody3D or c is CollisionShape3D:
			continue
		_walk(c, town)


func _box(mi: MeshInstance3D) -> void:
	var h: Vector3 = (mi.mesh as BoxMesh).size * 0.5
	var xf := mi.global_transform
	var col := _colour_id(_colour_of(mi))
	var own := _owner_id(mi)
	_stats["box_meshes"] += 1
	for k in 3:
		var u := (k + 1) % 3
		var v := (k + 2) % 3
		for s in [-1.0, 1.0]:
			var c := Vector3.ZERO
			c[k] = s * h[k]
			var eu := Vector3.ZERO
			eu[u] = h[u]
			var ev := Vector3.ZERO
			ev[v] = h[v]
			var axis_dir := Vector3.ZERO
			axis_dir[k] = s
			var outward: Vector3 = xf.basis * axis_dir
			var q0 := xf * (c - eu - ev)
			var q1 := xf * (c + eu - ev)
			var q2 := xf * (c + eu + ev)
			var q3 := xf * (c - eu + ev)
			_add(q0, q1, q2, col, own, outward)
			_add(q0, q2, q3, col, own, outward)


func _array(mi: MeshInstance3D) -> void:
	var am: ArrayMesh = mi.mesh
	var xf := mi.global_transform
	var own := _owner_id(mi)
	_stats["array_meshes"] += 1
	for s in am.get_surface_count():
		var arrays := am.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cols = arrays[Mesh.ARRAY_COLOR]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var indexed := not idx.is_empty()
		var count := idx.size() if indexed else verts.size()
		var mat := mi.get_active_material(s)
		var clear := mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		var t := 0
		while t + 2 < count:
			var ia: int = idx[t] if indexed else t
			var ib: int = idx[t + 1] if indexed else t + 1
			var ic: int = idx[t + 2] if indexed else t + 2
			t += 3
			var col_c := Color.WHITE
			if cols != null and cols.size() > ia:
				col_c = cols[ia].linear_to_srgb()
			var hint: Vector3 = (xf.basis * norms[ia]) if norms.size() > ia else Vector3.UP
			_add(xf * verts[ia], xf * verts[ib], xf * verts[ic], _colour_id(col_c), own, hint, clear)


## Stores one triangle. Its facing is the normal the mesh intends (`hint`: the outward direction of a box face, or the
## vertex normal of a chunk), so a face whose winding is reversed still counts as facing where it is meant to face.
func _add(a: Vector3, b: Vector3, c: Vector3, col: int, own: int, hint: Vector3, clear: bool = false) -> void:
	var n := (b - a).cross(c - a)
	var len := n.length()
	if len < 1e-10:
		return
	n /= len
	if n.dot(hint) < 0.0:
		n = -n
	_p.append(a)
	_p.append(b)
	_p.append(c)
	_n.append(n)
	_col.append(col)
	_own.append(own)
	_area.append(0.5 * len)
	_clear.append(1 if clear else 0)
	_stats["triangles"] += 1


func _colour_of(mi: MeshInstance3D) -> Color:
	if mi.has_meta("qa_col"):
		return mi.get_meta("qa_col")
	var m := mi.material_override
	if m is StandardMaterial3D:
		return (m as StandardMaterial3D).albedo_color
	if m is ShaderMaterial:
		var v = m.get_shader_parameter("albedo")
		if v is Color:
			return v
	return Color.WHITE


func _colour_id(c: Color) -> int:
	var hex := "#" + c.to_html(false).to_upper()
	if _col_lookup.has(hex):
		return _col_lookup[hex]
	var id := _col_names.size()
	_col_names.append(hex)
	_col_lookup[hex] = id
	return id


func _owner_id(mi: Node) -> int:
	var name := str(mi.get_path())
	if _own_lookup.has(name):
		return _own_lookup[name]
	var id := _own_names.size()
	_own_names.append(name)
	_own_lookup[name] = id
	return id


# ------------------------------------------------------------------ pairs

func _normal_key(n: Vector3) -> int:
	var qx := int(roundf(n.x * 1000.0)) + 1000
	var qy := int(roundf(n.y * 1000.0)) + 1000
	var qz := int(roundf(n.z * 1000.0)) + 1000
	return (qx * 2048 + qy) * 2048 + qz


func _bucket_key(normal_key: int, off: float) -> int:
	return normal_key * BIN_BITS + int(floorf(off / BIN)) + OFF_BIAS


## Pairs are compared within a bucket (same facing, same offset bin) and against the next bin, so every pair is
## compared once, from the lower bin.
func _find_pairs() -> void:
	var buckets := {}
	for t in _n.size():
		var off: float = _n[t].dot(_p[3 * t])
		var key := _bucket_key(_normal_key(_n[t]), off)
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(t)
	# a pair needs two triangles; most buckets hold one, so skip them before any work
	var work: Array = []
	for key in buckets:
		var b_list: Array = buckets.get(key + 1, [])
		if buckets[key].size() + b_list.size() >= 2:
			work.append([buckets[key], b_list])
	# The buckets are shared out over the processor's cores, the largest first. Each one writes only its own result.
	work.sort_custom(func(a, b): return a[0].size() + a[1].size() > b[0].size() + b[1].size())
	print("zfight: %d plane buckets, %d to check" % [buckets.size(), work.size()])
	var results: Array = []
	results.resize(work.size())
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var res := {"pairs": [], "same": 0}
		_check_bucket(work[i][0], work[i][1], res)
		results[i] = res, work.size(), -1, true)      # high priority: the others get a third of the threads
	WorkerThreadPool.wait_for_group_task_completion(task)
	for res in results:
		_pairs.append_array(res["pairs"])
		_stats["same_colour_coplanar_pairs"] += res["same"]
	_stats["flicker_pairs"] = _pairs.size()


func _check_bucket(a_list: Array, b_list: Array, res: Dictionary) -> void:
	var idx: Array = a_list + b_list
	# two triangles of one colour cannot flicker against each other, so a bucket of one colour is skipped
	var first_col: int = _col[idx[0]]
	var mixed := false
	for t in idx:
		if _col[t] != first_col:
			mixed = true
			break
	if not mixed:
		return
	var in_a := {}
	for t in a_list:
		in_a[t] = true
	var grid := {}
	var big: Array = []
	for t in idx:
		var box := _tri_box(t)
		if box.size.length() > BIG:
			big.append(t)
			continue
		var lo := Vector3i(floori(box.position.x / CELL), floori(box.position.y / CELL), floori(box.position.z / CELL))
		var hi := Vector3i(floori(box.end.x / CELL), floori(box.end.y / CELL), floori(box.end.z / CELL))
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var ck := Vector3i(x, y, z)
					if not grid.has(ck):
						grid[ck] = []
					grid[ck].append(t)
	var seen := {}
	for ck in grid:
		var cell: Array = grid[ck]
		for i in cell.size():
			for j in range(i + 1, cell.size()):
				_try_pair(cell[i], cell[j], in_a, seen, res)
	# a big triangle meets only the small triangles in the cells its box covers (not the whole bucket)
	for t in big:
		var box := _tri_box(t)
		var lo := Vector3i(floori(box.position.x / CELL), floori(box.position.y / CELL), floori(box.position.z / CELL))
		var hi := Vector3i(floori(box.end.x / CELL), floori(box.end.y / CELL), floori(box.end.z / CELL))
		var cand := {}
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var ck := Vector3i(x, y, z)
					if grid.has(ck):
						for u in grid[ck]:
							cand[u] = true
		for u in cand:
			_try_pair(t, u, in_a, seen, res)
	for i in big.size():
		for j in range(i + 1, big.size()):
			_try_pair(big[i], big[j], in_a, seen, res)


func _tri_box(t: int) -> AABB:
	var box := AABB(_p[3 * t], Vector3.ZERO)
	box = box.expand(_p[3 * t + 1])
	box = box.expand(_p[3 * t + 2])
	return box


func _try_pair(a: int, b: int, in_a: Dictionary, seen: Dictionary, res: Dictionary) -> void:
	if a == b or (not in_a.has(a) and not in_a.has(b)):
		return
	var lo := mini(a, b)
	var hi := maxi(a, b)
	var pk := lo * 4294967296 + hi
	if seen.has(pk):
		return
	seen[pk] = true
	var na: Vector3 = _n[a]
	var nb: Vector3 = _n[b]
	if na.dot(nb) < 0.9999:
		return
	var ca := (_p[3 * a] + _p[3 * a + 1] + _p[3 * a + 2]) / 3.0
	var cb := (_p[3 * b] + _p[3 * b + 1] + _p[3 * b + 2]) / 3.0
	var gap := maxf(absf(na.dot(cb - _p[3 * a])), absf(nb.dot(ca - _p[3 * b])))
	if gap > MAX_GAP:
		return
	var drop := _drop_axis(na)
	var ta: Array = [_project(_p[3 * a], drop), _project(_p[3 * a + 1], drop), _project(_p[3 * a + 2], drop)]
	var tb: Array = [_project(_p[3 * b], drop), _project(_p[3 * b + 1], drop), _project(_p[3 * b + 2], drop)]
	if not _tri2_overlap(ta, tb):
		return
	if _col[a] == _col[b]:
		res["same"] += 1
		return
	res["pairs"].append(_record(a, b, gap, cb if _area[b] <= _area[a] else ca))


func _drop_axis(n: Vector3) -> int:
	var ax := absf(n.x)
	var ay := absf(n.y)
	var az := absf(n.z)
	if ay >= ax and ay >= az:
		return 1
	if ax >= az:
		return 0
	return 2


func _project(v: Vector3, drop: int) -> Vector2:
	match drop:
		0:
			return Vector2(v.y, v.z)
		1:
			return Vector2(v.x, v.z)
	return Vector2(v.x, v.y)


func _tri2_overlap(a: Array, b: Array) -> bool:
	for tri in [a, b]:
		for i in 3:
			var e: Vector2 = tri[(i + 1) % 3] - tri[i]
			var axis := Vector2(-e.y, e.x)
			var len := axis.length()
			if len < 1e-12:
				continue
			axis /= len
			var a_min := INF
			var a_max := -INF
			var b_min := INF
			var b_max := -INF
			for p in a:
				var d: float = axis.dot(p)
				a_min = minf(a_min, d)
				a_max = maxf(a_max, d)
			for p in b:
				var d: float = axis.dot(p)
				b_min = minf(b_min, d)
				b_max = maxf(b_max, d)
			if a_max <= b_min + EPS or b_max <= a_min + EPS:
				return false
	return true


func _record(a: int, b: int, gap: float, at: Vector3) -> Dictionary:
	var d_star := sqrt(gap * NEAR * DEPTH_STEPS)
	var zone := "near"
	if d_star >= ZONE_FAR:
		zone = "beyond_far"
	elif d_star >= ZONE_MID:
		zone = "far"
	elif d_star >= ZONE_NEAR:
		zone = "mid"
	var ca_name: String = _col_names[_col[a]]
	var cb_name: String = _col_names[_col[b]]
	var lo_name: String = ca_name if ca_name <= cb_name else cb_name
	var hi_name: String = cb_name if ca_name <= cb_name else ca_name
	return {"zone": zone, "gap_mm": snappedf(gap * 1000.0, 0.01), "d_star_m": snappedf(d_star, 0.1),
		"colour_a": lo_name, "colour_b": hi_name,
		"owner_a": _own_names[_own[a]], "owner_b": _own_names[_own[b]],
		"x": snappedf(at.x, 0.01), "y": snappedf(at.y, 0.001), "z": snappedf(at.z, 0.01),
		"normal": [snappedf(_n[a].x, 0.01), snappedf(_n[a].y, 0.01), snappedf(_n[a].z, 0.01)],
		"tri_a": a, "tri_b": b,
		"area_m2": snappedf(minf(_area[a], _area[b]), 0.01)}


## Lists the triangles whose centre is within _probe_r of _probe: owner node, colour, normal, area and corners.
func _dump_probe() -> void:
	var n := 0
	for t in _n.size():
		var c := (_p[3 * t] + _p[3 * t + 1] + _p[3 * t + 2]) / 3.0
		if c.distance_to(_probe) > _probe_r:
			continue
		n += 1
		print("probe tri %d owner=%s col=%s n=(%.3f,%.3f,%.3f) area=%.3f" % [t, _own_names[_own[t]], _col_names[_col[t]],
			_n[t].x, _n[t].y, _n[t].z, _area[t]])
		for k in 3:
			var v := _p[3 * t + k]
			print("    v%d (%.3f, %.3f, %.3f)" % [k, v.x, v.y, v.z])
	print("probe: %d triangles within %.2f m of %s" % [n, _probe_r, str(_probe)])


func _write() -> void:
	var groups := {}
	for f in _pairs:
		var key: String = "%s | %s | %s" % [f["zone"], f["colour_a"], f["colour_b"]]
		if not groups.has(key):
			groups[key] = {"pairs": 0, "area_m2": 0.0}
		groups[key]["pairs"] += 1
		groups[key]["area_m2"] = snappedf(float(groups[key]["area_m2"]) + float(f["area_m2"]), 0.01)
	var visible_groups := {}
	for f in _pairs:
		if not f["visible"]:
			continue
		var vkey: String = "%s | %s | %s" % [f["zone"], f["colour_a"], f["colour_b"]]
		visible_groups[vkey] = int(visible_groups.get(vkey, 0)) + 1
	var doc := {"near_m": NEAR, "max_gap_m": MAX_GAP, "zone_limits_m": [ZONE_NEAR, ZONE_MID, ZONE_FAR],
		"graphics_quality": Settings.get_value("graphics_quality"), "stats": _stats, "groups": groups,
		"visible_groups": visible_groups, "findings": _pairs}
	var fh := FileAccess.open(out_path, FileAccess.WRITE)
	fh.store_string(JSON.stringify(doc, "  "))
	print("zfight: wrote %d flicker pairs in %d groups to %s" % [_pairs.size(), groups.size(), out_path])
