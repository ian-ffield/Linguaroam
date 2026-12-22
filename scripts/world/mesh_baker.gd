# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Merges many small coloured shapes into ONE mesh (with vertex colours).
## Drawing one big mesh is far faster than drawing 30 small ones, especially
## on computers or virtual machines without a real graphics card.
extends RefCounted

const Mat := preload("res://scripts/world/materials.gd")


## Merges `parts` (MeshInstance3D nodes somewhere under `root`) into one new
## MeshInstance3D under `root` and removes the parts. Collision bodies that
## were attached to parts are kept (moved to `root`).
static func bake(root: Node3D, parts: Array, outline: bool, range_end: float = 0.0) -> MeshInstance3D:
	if parts.is_empty():
		return null
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for mi in parts:
		var arrays: Array = mi.mesh.get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(0)
		var xf := relative(root, mi)
		var col := color_of(mi.material_override).srgb_to_linear()
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ind = arrays[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var nb := xf.basis.inverse().transposed()
		for i in v.size():
			verts.append(xf * v[i])
			norms.append((nb * n[i]).normalized())
			cols.append(col)
		if ind is PackedInt32Array and ind.size() > 0:
			for k in ind:
				idx.append(base + k)
		else:
			for k in v.size():
				idx.append(base + k)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var out := MeshInstance3D.new()
	out.mesh = am
	out.material_override = Mat.vertex_colored(outline)
	if range_end > 0.0:
		out.visibility_range_end = range_end
	root.add_child(out)
	for mi in parts:
		for c in mi.get_children():
			if c is CollisionObject3D:
				var t: Transform3D = relative(root, mi) * c.transform
				mi.remove_child(c)
				root.add_child(c)
				c.transform = t
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	return out


## Bakes every plain coloured shape under root (skips textured, glowing
## window panes and other special materials).
static func bake_static(root: Node3D, keep: Array = []) -> void:
	var parts: Array = []
	_collect(root, parts, keep)
	if parts.size() > 1:
		bake(root, parts, false, 0.0)


static func _collect(n: Node, parts: Array, keep: Array) -> void:
	for c in n.get_children():
		if keep.has(c):
			continue
		if c is MeshInstance3D and c.mesh is PrimitiveMesh and _plain(c.material_override):
			parts.append(c)
		if not (c is Label3D):
			_collect(c, parts, keep)


static func _plain(m: Material) -> bool:
	if m is ShaderMaterial:
		return m.next_pass == null and m.get_shader_parameter("albedo") != null and m.shader.code.contains("void light()")
	if m is StandardMaterial3D:
		return m.albedo_texture == null and not m.emission_enabled and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	return false


static func color_of(m: Material) -> Color:
	if m is ShaderMaterial:
		var c = m.get_shader_parameter("albedo")
		return c if c is Color else Color.WHITE
	if m is StandardMaterial3D:
		return m.albedo_color
	return Color.WHITE


## Transform of `node` relative to `root` (works before entering the tree).
static func relative(root: Node, node: Node3D) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = p.transform * t
		p = p.get_parent()
	return t
