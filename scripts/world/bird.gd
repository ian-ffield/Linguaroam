# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Little birds: sparrows hop and peck on the ground and fly off when you
## come close, then land somewhere else. Gulls circle over the harbour.
extends Node3D

const Mat := preload("res://scripts/world/materials.gd")

var kind := "sparrow"           # or "gull"
var landing_spots: Array = []
var player: Node3D
var state := "ground"
var _wings: Array = []
var _t := 0.0
var _timer := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _ctrl := Vector3.ZERO
var _fly_t := 0.0
var _fly_dur := 1.0
var _circle_center := Vector3.ZERO
var _circle_r := 8.0
var _circle_phase := 0.0
var _voice: AudioStreamPlayer3D
var _tweet_t := 0.0

const TWEETS := ["res://assets/sfx/tweet1.wav", "res://assets/sfx/tweet2.wav", "res://assets/sfx/tweet3.wav"]
const GULL_CALL := "res://assets/sfx/gull.wav"


func setup(bird_kind: String, spots: Array, player_node: Node3D, start: Vector3) -> void:
	kind = bird_kind
	landing_spots = spots
	player = player_node
	position = start
	var s := 1.0 if kind == "sparrow" else 2.6
	var body_c := Color("#8B6B4A") if kind == "sparrow" else Color("#F4F4F2")
	var wing_c := Color("#6B4F35") if kind == "sparrow" else Color("#B9C0C7")
	_part(SphereMesh.new(), Vector3(0, 0.1, 0) * s, Vector3(0.09, 0.08, 0.13) * s, body_c)
	_part(SphereMesh.new(), Vector3(0, 0.17, -0.1) * s, Vector3(0.06, 0.06, 0.06) * s, body_c.lightened(0.1))
	_part(BoxMesh.new(), Vector3(0, 0.16, -0.17) * s, Vector3(0.025, 0.02, 0.05) * s, Color("#E8A33D"))
	_part(BoxMesh.new(), Vector3(0, 0.12, 0.15) * s, Vector3(0.06, 0.015, 0.08) * s, wing_c)
	for side in [-1, 1]:
		var pivot := Node3D.new()
		pivot.position = Vector3(0.07 * side, 0.13, 0) * s
		add_child(pivot)
		var wing := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(0.16, 0.012, 0.09) * s
		wing.mesh = wm
		wing.position = Vector3(0.08 * side, 0, 0) * s
		wing.material_override = Mat.toon(wing_c)
		pivot.add_child(wing)
		_wings.append([pivot, side])
	if kind == "gull":
		state = "circle"
		_circle_center = start
		_circle_r = randf_range(6.0, 12.0)
		_circle_phase = randf() * TAU
	_timer = randf_range(0.3, 1.5)
	# The voice is in 3D on the bird: you only hear it when you are near
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 2.5
	_voice.max_distance = 26.0
	_voice.volume_db = -2.0 if kind == "sparrow" else 2.0
	var path: String = GULL_CALL
	if kind == "sparrow":
		path = String(TWEETS[randi() % TWEETS.size()])
	if ResourceLoader.exists(path):
		_voice.stream = load(path)
	add_child(_voice)
	_tweet_t = randf_range(1.0, 4.0)


func _part(mesh, pos: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mesh is SphereMesh:
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 10
		mesh.rings = 5
		mi.scale = size
	elif mesh is BoxMesh:
		mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = Mat.toon(c)
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t += delta
	match state:
		"ground": _ground(delta)
		"fly": _fly(delta)
		"circle": _circle(delta)
	_sing(delta)


## Now and then the bird tweets (or calls, for a gull). Only when the player is
## close enough to hear it, so far-away birds stay quiet.
func _sing(delta: float) -> void:
	if _voice == null or _voice.stream == null:
		return
	_tweet_t -= delta
	if _tweet_t > 0.0 or _voice.playing:
		return
	_tweet_t = randf_range(5.0, 12.0) if kind == "sparrow" else randf_range(10.0, 20.0)
	if player == null or player.global_position.distance_to(global_position) > 24.0:
		return
	_voice.play()


func _flap(speed: float, amount: float) -> void:
	for w in _wings:
		w[0].rotation.z = sin(_t * speed) * amount * w[1]


func _ground(delta: float) -> void:
	_flap(0.0, 0.0)
	_timer -= delta
	# Peck: tip forward now and then
	rotation.x = lerpf(rotation.x, 0.5 if fmod(_t, 2.3) < 0.25 else 0.0, delta * 12.0)
	if _timer <= 0.0:
		_timer = randf_range(0.4, 1.6)
		var hop := Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
		position += hop
		rotation.y = atan2(-hop.x, -hop.z)
	if player and player.global_position.distance_to(global_position) < 3.5:
		_take_off()
	elif randf() < 0.0008:
		_take_off()


func _take_off() -> void:
	if landing_spots.is_empty():
		return
	state = "fly"
	_from = position
	_to = landing_spots.pick_random() + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	_ctrl = (_from + _to) / 2.0 + Vector3(0, randf_range(5.0, 9.0), 0)
	_fly_dur = maxf(1.5, _from.distance_to(_to) / 6.0)
	_fly_t = 0.0
	rotation.x = 0


func _fly(delta: float) -> void:
	_flap(28.0, 1.1)
	_fly_t += delta / _fly_dur
	var t := minf(1.0, _fly_t)
	var p := _from.lerp(_ctrl, t).lerp(_ctrl.lerp(_to, t), t)
	var dir := p - position
	if dir.length() > 0.001:
		rotation.y = atan2(-dir.x, -dir.z)
	position = p
	if t >= 1.0:
		state = "ground"
		_timer = randf_range(0.5, 2.0)


func _circle(delta: float) -> void:
	_circle_phase += delta * 0.35
	var p := _circle_center + Vector3(cos(_circle_phase) * _circle_r, sin(_t * 0.7) * 0.6, sin(_circle_phase) * _circle_r)
	var dir := p - position
	if dir.length() > 0.001:
		rotation.y = atan2(-dir.x, -dir.z)
		rotation.z = -0.25
	position = p
	_flap(6.0, 0.25 if fmod(_t, 5.0) < 1.2 else 0.05)
