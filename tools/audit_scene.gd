# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Visual audit of the built town and city. It draws nothing: it builds the town, builds every
## city chunk, walks the scene, and writes audit.json with the defects it can find from geometry.
##
##   class 1   a prop (shrub, bench, sign, bin) on a walkway: a kerb or pavement, or the NPCs'
##             walking line. A lamp on a pavement is not counted (see the design notes in bugs.md).
##   class 2   a garden plot (world data) on a road or a bike lane
##   class 3   a footpath (kerb) surface lying over asphalt
##   class 4   two visible surfaces whose top faces are within 2 mm of each other over a common area
##   class 6   a prop base, or an NPC's feet, more than 5 cm from the ground under it
##   class 7   an NPC label whose second line is a place name or not a job
##   class 8   the sky and light at 01:59 and at 10:00 (the same update the game runs each frame)
##   class 11  a lamp whose base stands in a road or bike lane
##
## Classes 5, 9, 10 and 12 need a render or a code read (see bugs.md).
##
## Run it as a scene, headless. A plain --script run cannot see the autoloads the world uses:
##   godot --headless --path <project> --scene res://tools/audit_scene.tscn -- --out=/abs/audit.json
##
## The check works on a 0.5 m grid. Each cell keeps up to K flat top surfaces, with their height
## and colour name, taken from the town's boxes and from the city chunks' triangles.
extends Node

const QaBoot := preload("res://tools/qa_boot.gd")
const CityScript := preload("res://scripts/world/city.gd")

const CELL := 0.5
const G0 := -420.0          # the grid runs from x and z = -420 to +420 m
const N := 1680             # 840 m / 0.5 m
const K := 4                # surfaces kept per cell
const ZF_TOL := 0.002       # class 4: top faces this close count as coplanar
const ZF_LIMIT := 400       # class 4 areas reported (largest first)
const WALK_BAND := 0.9      # class 1: a prop this close to a walking line stands on it
## The Swedish jobs and roles a resident label may show (class 7). A place name is never one of them.
const JOBS_SV := ["Konditor", "Butiksbiträde", "Biljettförsäljare", "Trädgårdsodlare", "Bibliotekarie",
	"Frisör", "Gymmedlem", "Dansledare", "Språkexaminator", "SFI-lärare", "Naturguide",
	"Pensionär", "Student", "Turist", "Granne", "Skejtare", "Busschaufför", "Vandrare", "Konditoriägare"]
## Colour names, by the hex the generator uses. Other colours are named by their hex.
const NAMES := {
	"#4A4D55": "asphalt", "#D6D0C2": "kerb", "#B83A2E": "bike_lane", "#F2F0EA": "paint",
	"#F4F4F0": "paint", "#BDB39E": "cobble", "#A8A193": "paving", "#8C8577": "platform",
}

var world: Node3D
var city: Node3D
var out_path := "audit.json"
var _cnt := PackedByteArray()
var _ys := PackedFloat32Array()
var _cs := PackedInt32Array()
var _overflow := 0
var _col_names: Array = []
var _col_lookup := {}
var _findings: Array = []
var _props: Array = []
var _stats := {"town_boxes": 0, "town_boxes_rotated": 0, "chunk_top_triangles": 0}
var _walk_segments: Array = []   # [Vector2 a, Vector2 b] of every NPC walking route


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	world = QaBoot.build_town(get_tree().root, 10.0)
	city = world.city
	_walk_segments = _routes()
	_build_all_chunks()
	_cnt.resize(N * N)
	_ys.resize(N * N * K)
	_cs.resize(N * N * K)
	for child in world.get_children():
		_walk_scene(child, true)
	for chunk in city.get_children():
		_walk_scene(chunk, false)
	print("audit: surfaces rasterised in %d ms (cells over %d surfaces: %d)" % [Time.get_ticks_msec() - t0, K, _overflow])
	_check_zfight()
	_check_kerb_over_road()
	_check_props()
	_check_npc_feet()
	_check_sky()
	_check_labels()
	_check_shadows()
	_write()
	print("audit: %d findings written to %s (%d ms)" % [_findings.size(), out_path, Time.get_ticks_msec() - t0])
	get_tree().quit(0)


# ------------------------------------------------------------------ build

## Builds every chunk of the city synchronously, so the whole grid is in the scene for the walk.
func _build_all_chunks() -> void:
	for kx in range(CityScript.CHUNK_MIN, CityScript.CHUNK_MAX + 1):
		for kz in range(CityScript.CHUNK_MIN, CityScript.CHUNK_MAX + 1):
			city._start_job(Vector2i(kx, kz), city.detail)
			var guard := 0
			while not city._job.is_empty() and guard < 500000:
				city._step_job()
				guard += 1


## The walking routes of the townspeople (world.gd WALK_POINTS and WALK_LINKS), as segments.
func _routes() -> Array:
	var out: Array = []
	var pts: Dictionary = world.WALK_POINTS
	var links: Dictionary = world.WALK_LINKS
	for a in links:
		for b in links[a]:
			if a < b:
				out.append([Vector2(pts[a].x, pts[a].z), Vector2(pts[b].x, pts[b].z)])
	return out


# ------------------------------------------------------------------ raster

func _col_id(c: Color) -> int:
	var hex := "#" + c.to_html(false).to_upper()
	if _col_lookup.has(hex):
		return _col_lookup[hex]
	var id := _col_names.size()
	_col_names.append(NAMES.get(hex, hex))
	_col_lookup[hex] = id
	return id


func _push(cell: int, y: float, col: int) -> void:
	var n := _cnt[cell]
	if n >= K:
		_overflow += 1
		return
	_ys[cell * K + n] = y
	_cs[cell * K + n] = col
	_cnt[cell] = n + 1


## Every cell whose centre lies in the rectangle [x0, x1] x [z0, z1] gets this surface.
func _fill_rect(x0: float, x1: float, z0: float, z1: float, y: float, col: int) -> void:
	var i0 := maxi(ceili((x0 - G0) / CELL - 0.5), 0)
	var i1 := mini(floori((x1 - G0) / CELL - 0.5), N - 1)
	var j0 := maxi(ceili((z0 - G0) / CELL - 0.5), 0)
	var j1 := mini(floori((z1 - G0) / CELL - 0.5), N - 1)
	for i in range(i0, i1 + 1):
		for j in range(j0, j1 + 1):
			_push(i * N + j, y, col)


## A flat triangle at height y. Cell centres inside it get the surface.
func _fill_tri(a: Vector2, b: Vector2, c: Vector2, y: float, col: int) -> void:
	var i0 := maxi(ceili((minf(a.x, minf(b.x, c.x)) - G0) / CELL - 0.5), 0)
	var i1 := mini(floori((maxf(a.x, maxf(b.x, c.x)) - G0) / CELL - 0.5), N - 1)
	var j0 := maxi(ceili((minf(a.y, minf(b.y, c.y)) - G0) / CELL - 0.5), 0)
	var j1 := mini(floori((maxf(a.y, maxf(b.y, c.y)) - G0) / CELL - 0.5), N - 1)
	var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(d) < 1e-9:
		return
	for i in range(i0, i1 + 1):
		var x := G0 + (float(i) + 0.5) * CELL
		for j in range(j0, j1 + 1):
			var z := G0 + (float(j) + 0.5) * CELL
			var l1 := ((b.y - c.y) * (x - c.x) + (c.x - b.x) * (z - c.y)) / d
			var l2 := ((c.y - a.y) * (x - c.x) + (a.x - c.x) * (z - c.y)) / d
			var l3 := 1.0 - l1 - l2
			if l1 >= -1e-6 and l2 >= -1e-6 and l3 >= -1e-6:
				_push(i * N + j, y, col)


## The scene walk. Scripted nodes (residents, the player, traffic, the city itself) are skipped:
## they are not part of the static town, and they move.
func _walk_scene(node: Node, town: bool) -> void:
	if node.get_script() != null and node != world:
		return
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		if mi.is_visible_in_tree():
			if mi.mesh is BoxMesh and town:
				_town_box(mi)
			elif mi.mesh is CylinderMesh and town:
				_town_pole(mi)
			elif mi.mesh is ArrayMesh and not town:
				_chunk_mesh(mi)
	elif node is MultiMeshInstance3D and town:
		_town_shrubs(node)
	for c in node.get_children():
		if c is StaticBody3D or c is CollisionShape3D:
			continue
		_walk_scene(c, town)


func _town_box(mi: MeshInstance3D) -> void:
	var size: Vector3 = (mi.mesh as BoxMesh).size
	var b := mi.global_transform.basis
	if not _axis_aligned(b):
		_stats["town_boxes_rotated"] += 1
		return
	_stats["town_boxes"] += 1
	var sx := b.x.length() * size.x
	var sy := b.y.length() * size.y
	var sz := b.z.length() * size.z
	var c := mi.global_position
	var col := _col_id(_colour_of(mi))
	if sy <= 0.3:
		_fill_rect(c.x - sx * 0.5, c.x + sx * 0.5, c.z - sz * 0.5, c.z + sz * 0.5, c.y + sy * 0.5, col)
	var base := c.y - sy * 0.5
	# A bench's back rests on its seat, not on the ground: only the legs of a town bench are props to stand on the ground (0.9.94)
	if mi.has_meta("town_bench") and base > 0.05:
		return
	if sy >= 0.2 and maxf(sx, sz) <= 3.0 and base > -0.5 and base < 0.5:
		_props.append({"name": "%s" % mi.name, "kind": "box", "x": c.x, "z": c.z, "r": maxf(sx, sz) * 0.5,
			"base": base, "node": str(mi.get_path())})


func _town_pole(mi: MeshInstance3D) -> void:
	var cm: CylinderMesh = mi.mesh
	var c := mi.global_position
	var h := cm.height * mi.global_transform.basis.y.length()
	var base := c.y - h * 0.5
	if base > -0.5 and base < 0.5 and h >= 0.5 and cm.top_radius <= 0.4:
		_props.append({"name": "%s" % mi.name, "kind": "lamp" if h >= 3.0 else "pole", "x": c.x, "z": c.z, "r": cm.top_radius,
			"base": base, "node": str(mi.get_path())})


func _town_shrubs(node: Node) -> void:
	var mmi: MultiMeshInstance3D = node
	var mm := mmi.multimesh
	if mm == null or not (mm.mesh is SphereMesh):
		return
	var sphere: SphereMesh = mm.mesh
	for k in mm.instance_count:
		var t := mmi.global_transform * mm.get_instance_transform(k)
		var p := t.origin
		var r := sphere.radius * t.basis.x.length()
		var base := p.y - sphere.height * 0.5 * t.basis.y.length()
		if r < 0.4 or base < -0.5 or base > 0.5:
			continue                # flowers, crops and tree crowns are not shrubs (a shrub is ground-level and about 0.8 m across)
		_props.append({"name": "%s[%d]" % [mmi.name, k], "kind": "shrub", "x": p.x, "z": p.z,
			"r": r, "base": base, "node": str(mmi.get_path())})


## A merged city chunk: its up-facing triangles are surfaces. The colour is the vertex colour.
func _chunk_mesh(mi: MeshInstance3D) -> void:
	var am: ArrayMesh = mi.mesh
	var xf := mi.global_transform
	for s in am.get_surface_count():
		var arrays := am.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cols = arrays[Mesh.ARRAY_COLOR]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var t := 0
		while t + 2 < idx.size():
			var ia := idx[t]
			var ib := idx[t + 1]
			var ic := idx[t + 2]
			t += 3
			var na: Vector3 = norms[ia]
			if na.y < 0.99:
				continue
			var pa := xf * verts[ia]
			var pb := xf * verts[ib]
			var pc := xf * verts[ic]
			var col := _col_id(cols[ia].linear_to_srgb()) if cols != null and cols.size() > 0 else _col_id(Color.WHITE)
			_stats["chunk_top_triangles"] += 1
			_fill_tri(Vector2(pa.x, pa.z), Vector2(pb.x, pb.z), Vector2(pc.x, pc.z), (pa.y + pb.y + pc.y) / 3.0, col)


func _axis_aligned(b: Basis) -> bool:
	return absf(b.x.y) < 1e-4 and absf(b.x.z) < 1e-4 and absf(b.y.x) < 1e-4 and absf(b.y.z) < 1e-4 \
		and absf(b.z.x) < 1e-4 and absf(b.z.y) < 1e-4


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


# ------------------------------------------------------------------ queries

func _cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - G0) / CELL), floori((z - G0) / CELL))


## The surfaces of a cell as [[y, colour name], ...], highest first.
func _cell_surfaces(i: int, j: int) -> Array:
	var out: Array = []
	if i < 0 or j < 0 or i >= N or j >= N:
		return out
	var cell := i * N + j
	for k in _cnt[cell]:
		out.append([_ys[cell * K + k], _col_names[_cs[cell * K + k]]])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out


## The highest surface under a point: [height, colour name]. Ground is 0 where nothing is drawn.
func _ground_at(x: float, z: float) -> Array:
	var c := _cell_of(x, z)
	for s in _cell_surfaces(c.x, c.y):
		if float(s[0]) <= 0.2:      # ground-level surfaces only: a bench seat or a roof is not the ground
			return s
	return [0.0, "none"]


## True when a cell under the rectangle has a surface of one of these colour names.
func _rect_has(x0: float, x1: float, z0: float, z1: float, names: Array) -> bool:
	var c0 := _cell_of(x0, z0)
	var c1 := _cell_of(x1, z1)
	for i in range(c0.x, c1.x + 1):
		for j in range(c0.y, c1.y + 1):
			for s in _cell_surfaces(i, j):
				if names.has(s[1]):
					return true
	return false


## The nearest cell with a surface of this colour name, within `reach` m (the nearest road).
func _nearest_named(x: float, z: float, name: String, reach: float) -> Dictionary:
	var c := _cell_of(x, z)
	var r := int(reach / CELL)
	var best := {}
	var best_d := INF
	for di in range(-r, r + 1):
		for dj in range(-r, r + 1):
			var i := c.x + di
			var j := c.y + dj
			var px := G0 + (float(i) + 0.5) * CELL
			var pz := G0 + (float(j) + 0.5) * CELL
			var d := Vector2(px - x, pz - z).length()
			if d >= best_d or d > reach:
				continue
			for s in _cell_surfaces(i, j):
				if s[1] == name:
					best_d = d
					best = {"x": snappedf(px, 0.01), "z": snappedf(pz, 0.01), "dist": snappedf(d, 0.01)}
					break
	return best


## The nearest junction of the city grid: the crossing of the nearest street along z and the nearest along x.
func _nearest_junction(x: float, z: float) -> Dictionary:
	var kx := 0
	var kz := 0
	var dx := INF
	var dz := INF
	for k in range(-CityScript.LIMIT - 1, CityScript.LIMIT + 2):
		if absf(CityScript.line_x(k) - x) < dx:
			dx = absf(CityScript.line_x(k) - x)
			kx = k
		if absf(CityScript.line_z(k) - z) < dz:
			dz = absf(CityScript.line_z(k) - z)
			kz = k
	var jx := CityScript.line_x(kx)
	var jz := CityScript.line_z(kz)
	return {"x": jx, "z": jz, "dist": snappedf(Vector2(jx - x, jz - z).length(), 0.01),
		"streets": ["x=%.1f" % jx, "z=%.1f" % jz]}


func _add(cls: int, name: String, pos: Vector3, footprint: Dictionary, overlaps: String, detail: String) -> void:
	_findings.append({"class": cls, "object": name,
		"position": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.001), snappedf(pos.z, 0.01)],
		"footprint": footprint, "nearest_road": _nearest_named(pos.x, pos.z, "asphalt", 40.0),
		"junction": _nearest_junction(pos.x, pos.z), "overlaps": overlaps, "detail": detail})


# ------------------------------------------------------------------ checks

## Class 4: two surfaces within ZF_TOL of each other over a common cell, grouped into areas.
func _check_zfight() -> void:
	var groups := {}
	for i in N:
		for j in N:
			var cell := i * N + j
			var n := _cnt[cell]
			if n < 2:
				continue
			for a in n:
				for b in range(a + 1, n):
					var ya := _ys[cell * K + a]
					var yb := _ys[cell * K + b]
					if absf(ya - yb) > ZF_TOL:
						continue
					var na: String = _col_names[_cs[cell * K + a]]
					var nb: String = _col_names[_cs[cell * K + b]]
					var lo: String = na if na <= nb else nb
					var hi: String = nb if na <= nb else na
					var x := G0 + (float(i) + 0.5) * CELL
					var z := G0 + (float(j) + 0.5) * CELL
					var tile := "%d,%d" % [floori(x / 40.0), floori(z / 40.0)]
					var kind := "duplicate" if lo == hi else "flicker"
					_group_add(groups, "%s|%.4f|%s|%s|%s" % [kind, ya, lo, hi, tile], i, j, ya, lo, hi)
	var keys := groups.keys()
	keys.sort_custom(func(p, q): return groups[p]["cells"] > groups[q]["cells"])
	_stats["class4_groups"] = keys.size()
	# Uncapped counts, so a test can read them even when the findings list below is cut at ZF_LIMIT
	var dup_groups := 0
	var seam_dups := 0
	var seam_examples: Array = []
	var ground_flickers := 0
	for key in keys:
		var kind := String(str(key).split("|")[0])
		var grp: Dictionary = groups[key]
		if kind == "duplicate":
			dup_groups += 1
			if _on_seam(grp):
				seam_dups += 1
				if seam_examples.size() < 30:
					seam_examples.append({"x0": grp["x0"], "x1": grp["x1"], "z0": grp["z0"], "z1": grp["z1"],
						"y": grp["y"], "colour": grp["ca"], "area_m2": snappedf(grp["cells"] * CELL * CELL, 0.01)})
		elif float(grp["y"]) < 0.1:
			ground_flickers += 1
	_stats["class4_duplicate_groups"] = dup_groups
	_stats["class4_seam_duplicate_groups"] = seam_dups
	_stats["class4_seam_examples"] = seam_examples
	_stats["class4_flicker_groups"] = keys.size() - dup_groups
	_stats["class4_flicker_ground_groups"] = ground_flickers
	# Flickers (two colours at one height: visible z-fighting) and duplicates (one colour twice: no visible
	# flicker) each get their own ZF_LIMIT, so the many duplicates cannot push the flickers out of the list.
	for want in ["flicker", "duplicate"]:
		var shown := 0
		for key in keys:
			if shown >= ZF_LIMIT:
				break
			if String(str(key).split("|")[0]) != want:
				continue
			shown += 1
			var g: Dictionary = groups[key]
			var cx: float = (g["x0"] + g["x1"]) * 0.5
			var cz: float = (g["z0"] + g["z1"]) * 0.5
			_add(4, "coplanar %s / %s (%s)" % [g["ca"], g["cb"], want], Vector3(cx, g["y"], cz),
				{"x0": g["x0"], "x1": g["x1"], "z0": g["z0"], "z1": g["z1"], "area_m2": snappedf(g["cells"] * CELL * CELL, 0.01)},
				"%s / %s" % [g["ca"], g["cb"]],
				"%s: two top faces at y %.4f m (within 2 mm) over %.2f m2" % [want, g["y"], g["cells"] * CELL * CELL])


## True if a surface group is a street laid twice along a chunk seam: a strip one road wide (under 12 m across) and at
## least 20 m long, centred on a street line where two chunks meet. Those lines are the chunk boundaries (city.gd).
## A junction square (10 m by 10 m, where a street crosses another) is not a strip and does not count.
func _on_seam(g: Dictionary) -> bool:
	var cx: float = (g["x0"] + g["x1"]) * 0.5
	var cz: float = (g["z0"] + g["z1"]) * 0.5
	var narrow_z: bool = (float(g["z1"]) - float(g["z0"])) < 12.0 and (float(g["x1"]) - float(g["x0"])) >= 20.0
	var narrow_x: bool = (float(g["x1"]) - float(g["x0"])) < 12.0 and (float(g["z1"]) - float(g["z0"])) >= 20.0
	for j in range(CityScript.CHUNK_MIN, CityScript.CHUNK_MAX + 2):
		if narrow_z and absf(cz - CityScript.line_z(j * CityScript.CHUNK)) < 1.0:
			return true
		if narrow_x and absf(cx - CityScript.line_x(j * CityScript.CHUNK)) < 1.0:
			return true
	return false


func _group_add(groups: Dictionary, key: String, i: int, j: int, y: float, ca: String, cb: String) -> void:
	var x := G0 + (float(i) + 0.5) * CELL
	var z := G0 + (float(j) + 0.5) * CELL
	if not groups.has(key):
		groups[key] = {"x0": x, "x1": x, "z0": z, "z1": z, "cells": 0, "y": y, "ca": ca, "cb": cb}
	var g: Dictionary = groups[key]
	g["x0"] = minf(g["x0"], x)
	g["x1"] = maxf(g["x1"], x)
	g["z0"] = minf(g["z0"], z)
	g["z1"] = maxf(g["z1"], z)
	g["cells"] += 1


## Class 3: a kerb (footpath) cell with asphalt lying below it, grouped into areas.
func _check_kerb_over_road() -> void:
	var groups := {}
	for i in N:
		for j in N:
			var cell := i * N + j
			var n := _cnt[cell]
			if n < 2:
				continue
			var kerb_y := -INF
			for a in n:
				if _col_names[_cs[cell * K + a]] == "kerb":
					kerb_y = maxf(kerb_y, _ys[cell * K + a])
			if kerb_y == -INF:
				continue
			for a in n:
				if _col_names[_cs[cell * K + a]] == "asphalt" and _ys[cell * K + a] < kerb_y - ZF_TOL:
					_group_add(groups, "kerb-over-asphalt", i, j, kerb_y, "kerb", "asphalt")
					break
	for key in groups:
		var g: Dictionary = groups[key]
		var cx: float = (g["x0"] + g["x1"]) * 0.5
		var cz: float = (g["z0"] + g["z1"]) * 0.5
		_add(3, "footpath over asphalt", Vector3(cx, g["y"], cz),
			{"x0": g["x0"], "x1": g["x1"], "z0": g["z0"], "z1": g["z1"], "area_m2": snappedf(g["cells"] * CELL * CELL, 0.01)},
			"kerb / asphalt", "footpath surface over a road surface, %.2f m2" % (g["cells"] * CELL * CELL))


## Props: classes 1, 6 and 11, plus class 2 for the garden plots in the world data.
func _check_props() -> void:
	for p in _props:
		var pos := Vector3(p.x, p.base, p.z)
		var fp := {"x0": p.x - p.r, "x1": p.x + p.r, "z0": p.z - p.r, "z1": p.z + p.r}
		var ground := _ground_at(p.x, p.z)
		var gap: float = float(p.base) - float(ground[0])
		if p.kind != "shrub" and absf(gap) > 0.05:
			_add(6, p.name, pos, fp, str(ground[1]),
				"%s base %.3f m, ground %.3f m (%s): %s" % [p.kind, p.base, ground[0], ground[1], "sunk" if gap < 0 else "floating"])
		if p.kind == "lamp" and _rect_has(fp.x0, fp.x1, fp.z0, fp.z1, ["asphalt", "bike_lane"]):
			_add(11, p.name, pos, fp, "asphalt or bike lane", "lamp base stands in a road or bike lane")
		elif p.kind != "lamp" and p.kind != "pole" and (_rect_has(fp.x0, fp.x1, fp.z0, fp.z1, ["kerb"]) or _near_walk_line(p.x, p.z, p.r)):
			_add(1, p.name, pos, fp, "walkway", "%s stands on a walkway (kerb or NPC walking line)" % p.kind)
	var data: Dictionary = Content.world
	for plot in data.get("garden_plots", []):
		var px := float(plot[0])
		var pz := float(plot[1])
		var fp := {"x0": px - 3.5, "x1": px + 3.5, "z0": pz - 3.0, "z1": pz + 3.0}
		if _rect_has(fp.x0, fp.x1, fp.z0, fp.z1, ["asphalt", "bike_lane"]):
			_add(2, "garden plot", Vector3(px, 0.0, pz), fp, "asphalt",
				"garden plot stands on a road or junction mouth")
		elif _rect_has(fp.x0, fp.x1, fp.z0, fp.z1, ["kerb"]) or _near_walk_line(px, pz, 3.5):
			_add(1, "garden plot", Vector3(px, 0.0, pz), fp, "walkway", "garden plot stands on a walkway")


func _near_walk_line(x: float, z: float, r: float) -> bool:
	for seg in _walk_segments:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var t := clampf((Vector2(x, z) - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
		if (a + ab * t).distance_to(Vector2(x, z)) <= WALK_BAND + r:
			return true
	return false


## Class 6 for people: the feet of each resident compared with the ground under them.
func _check_npc_feet() -> void:
	for n in world.get_children():
		if not (n.name as String).begins_with("Npc_"):
			continue
		var p: Vector3 = n.global_position
		var ground := _ground_at(p.x, p.z)
		var gap: float = p.y - float(ground[0])
		if absf(gap) > 0.005:
			_add(6, n.name, p, {"x0": p.x, "x1": p.x, "z0": p.z, "z1": p.z}, str(ground[1]),
				"feet at %.3f m, ground %.3f m (%s): %s" % [p.y, ground[0], ground[1], "buried" if gap < 0 else "floating"])


## Class 8: the sky and light at 01:59 and at 10:00, through the same update the game runs.
func _check_sky() -> void:
	var out := {}
	for hour in [1.99, 10.0]:
		world.day_hour = hour
		world._update_sky(0.0)
		var top: Color = world._sky_mat.sky_top_color
		var lit := 0
		for l in world._lamps:
			if l.visible:
				lit += 1
		out[str(hour)] = {"sky_top": "#" + top.to_html(false).to_upper(),
			"sun_energy": snappedf(world.sun.light_energy, 0.001),
			"window_emission": snappedf(world._window_mat.emission_energy_multiplier, 0.01),
			"street_lamps_lit": lit, "street_lamps": world._lamps.size()}
	_stats["sky"] = out


## Class 12: a resident's blob shadow must sit above the walkway under it, so it shows on cobble and kerb. The shadow
## is set in the character's _process. The check takes one resident, puts it on three walkway spots (the cobble square,
## a kerb, the road), runs one frame (delta 0) at each, reads the shadow's height in the world and puts the resident back.
func _check_shadows() -> void:
	var subject: Node3D = null
	for n in world.get_children():
		if (n.name as String).begins_with("Npc_") and n.get("character") != null:
			subject = n
			break
	if subject == null:
		return
	var ch = subject.get("character")
	var keep: Vector3 = subject.position
	var spots := [Vector3(0, 0, -4), Vector3(-45, 0, 6.5), Vector3(-30, 0, 0)]
	var n_bad := 0
	for at in spots:
		subject.position = at
		ch._process(0.0)
		var top: float = world.ground_height(Vector2(at.x, at.z))
		var sy: float = (ch.get("_shadow") as Node3D).global_position.y
		if sy <= top:
			n_bad += 1
			_add(12, subject.name, Vector3(at.x, top, at.z), {"x0": at.x, "x1": at.x, "z0": at.z, "z1": at.z}, "shadow",
				"blob shadow at y %.3f m is under the walkway top %.3f m" % [sy, top])
	subject.position = keep
	_stats["shadow_spots"] = spots.size()
	_stats["shadows_below_walkway"] = n_bad


## Class 7: each resident's second label line must be a job from JOBS_SV, and never a place name.
func _check_labels() -> void:
	var places := _place_names()
	var labels: Array = []
	for n in world.get_children():
		if not (n.name as String).begins_with("Npc_"):
			continue
		for c in n.get_children():
			if c is Label3D:
				var lines := (c.text as String).split("\n")
				var second := lines[1] if lines.size() > 1 else ""
				labels.append({"npc": n.name, "first": lines[0], "second": second})
				if places.has(second):
					_add(7, n.name, n.global_position, {"x0": 0, "x1": 0, "z0": 0, "z1": 0}, "label",
						"label second line \"%s\" is a place name, not a job" % second)
				elif not JOBS_SV.has(second):
					_add(7, n.name, n.global_position, {"x0": 0, "x1": 0, "z0": 0, "z1": 0}, "label",
						"label second line \"%s\" is not a job or role in the data" % second)
	_stats["labels"] = labels


## Every name the data gives to a place: district names, street signs, building signs and the garden names.
func _place_names() -> Dictionary:
	var out := {}
	var data: Dictionary = Content.world
	for d in data.get("districts", []):
		out[str(d.get("name", ""))] = true
	for s in data.get("street_signs", []):
		out[str(s.get("text", "")).replace(" →", "").replace(" ↑", "").replace(" ↓", "")] = true
	for b in data.get("buildings", []):
		if b.has("sign"):
			out[str(b.sign)] = true
	for plot in data.get("garden_plots", []):
		out["Gemenskapsträdgården"] = true
	return out


# ------------------------------------------------------------------ output

func _write() -> void:
	var by_class := {}
	for fd in _findings:
		var key := str(fd["class"])
		by_class[key] = int(by_class.get(key, 0)) + 1
	var doc := {"stats": _stats, "findings_by_class": by_class, "findings": _findings,
		"cells_over_k": _overflow, "colour_names": _col_names}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("audit: cannot write " + out_path)
		return
	f.store_string(JSON.stringify(doc, "  "))
	print("audit: findings by class: %s" % str(by_class))
