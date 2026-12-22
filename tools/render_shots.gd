# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Renders the shots listed in a manifest to PNG files, for the visual QA pass.
## It needs a window (headless cannot draw), so run it on a display:
##
##   godot --path <project> --rendering-method gl_compatibility --scene res://tools/render_shots.tscn \
##         -- --manifest=/abs/path/shots.json --out=/abs/path/review/before
##
## Each shot in the manifest is either
##   {"name": "...", "kind": "top", "centre": [x, z], "size": 60, "hour": 10, "stand": [x, z]}
##     an orthographic view straight down, `size` metres high, or
##   {"name": "...", "kind": "eye", "eye": [x, y, z], "target": [x, y, z], "fov": 60, "hour": 1.99, "stand": [x, z]}
##     a perspective view from `eye` towards `target`.
## `stand` moves the player there first, so the city streams in around that spot.
## The seed and the clock are fixed, so a before and an after run can be compared shot for shot.
extends Node

const QaBoot := preload("res://tools/qa_boot.gd")

var world: Node3D
var cam: Camera3D
var out_dir := ""
var _shot: Dictionary = {}
var _active := false
var _log: Array = []


func _ready() -> void:
	process_priority = 1000          # the camera is set after the world has moved its own
	var manifest_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--manifest="):
			manifest_path = a.substr(11)
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
	seed(20251215)
	_run.call_deferred(manifest_path)     # after the root is ready, so the world is in the tree


func _run(manifest_path: String) -> void:
	var file := FileAccess.open(manifest_path, FileAccess.READ)
	if file == null:
		push_error("render_shots: cannot read the manifest " + manifest_path)
		get_tree().quit(2)
		return
	var manifest: Dictionary = JSON.parse_string(file.get_as_text())
	DirAccess.make_dir_recursive_absolute(out_dir)
	world = QaBoot.build_town(get_tree().root, float(manifest.get("hour", 10.0)))
	cam = Camera3D.new()
	cam.current = true
	get_tree().root.add_child(cam)
	for shot in manifest.get("shots", []):
		await _render(shot)
	var index := FileAccess.open(out_dir.path_join("shots.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(_log, "  "))
	print("render_shots: %d shots written to %s" % [_log.size(), out_dir])
	get_tree().quit(0)


func _process(_delta: float) -> void:
	if _active:
		_place_camera()


func _render(shot: Dictionary) -> void:
	_shot = shot
	var stand: Array = shot.get("stand", [0.0, 0.0])
	world.player.global_position = Vector3(float(stand[0]), 0.1, float(stand[1]))
	world.player.velocity = Vector3.ZERO
	world.player.visible = not bool(shot.get("hide_player", false))
	world.day_hour = float(shot.get("hour", 10.0))
	_active = true
	# wait until the city has streamed in around the stand point
	var quiet := 0
	var frames := 0
	while frames < 6000:
		await get_tree().process_frame
		frames += 1
		quiet = quiet + 1 if world.city._job.is_empty() else 0
		if frames > 60 and quiet >= 6:
			break
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var name := String(shot.get("name", "shot"))
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	_active = false
	_log.append({"name": name, "kind": shot.get("kind", ""), "hour": float(shot.get("hour", 10.0)),
		"stand": stand, "frames_waited": frames, "file": path, "sky_top": "#" + world.get("_sky_mat").sky_top_color.to_html(false),
		"sun_energy": snappedf(world.sun.light_energy, 0.001)})
	print("render_shots: %s" % path)


func _place_camera() -> void:
	if String(_shot.get("kind", "eye")) == "top":
		var c: Array = _shot.get("centre", [0.0, 0.0])
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = float(_shot.get("size", 60.0))
		cam.near = 1.0
		cam.far = 900.0
		cam.global_position = Vector3(float(c[0]), 300.0, float(c[1]))
		cam.look_at(Vector3(float(c[0]), 0.0, float(c[1])), Vector3(0, 0, -1))
	else:
		var e: Array = _shot.get("eye", [0.0, 2.0, 0.0])
		var t: Array = _shot.get("target", [0.0, 1.0, 0.0])
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = float(_shot.get("fov", 60.0))
		cam.near = 0.3
		cam.far = 900.0
		cam.global_position = Vector3(float(e[0]), float(e[1]), float(e[2]))
		cam.look_at(Vector3(float(t[0]), float(t[1]), float(t[2])), Vector3.UP)
