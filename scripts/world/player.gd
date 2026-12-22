# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The player character. Plain controls only:
##   W / Up arrow     walk forward        A / Left arrow   turn left
##   S / Down arrow   walk backward       D / Right arrow  turn right
##   Hold Shift to run. Press Q to auto-run forward (S or Q stops it).   Space to jump.
##   F at a door to go in (and F again to go out).
##   Click / tap on the ground to walk there. Click a person to talk.
## On-screen buttons set the `touch_*` flags.
extends CharacterBody3D

const CuteCharacter := preload("res://scripts/world/cute_character.gd")
const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")
const BicycleModel := preload("res://scripts/world/bicycle.gd")

signal arrived_at_target

const SPEED := 5.0
const RUN_SPEED := 9.5
const BIKE_SPEED := 8.5
const TURN_SPEED := 2.6
const JUMP_SPEED := 6.4          # about one metre high
const JUMP_BUFFER := 0.2         # a press counts for this long, even if the frame was slow

var controls_enabled := true
var touch_forward := false
var touch_back := false
var touch_left := false
var touch_right := false
var character: CuteCharacter
var _target: Variant = null
var _gravity := 20.0
var _jump_wanted := 0.0
var riding := false          # on the bicycle (press B when you own one)
var always_run := false      # Q: auto-run forward at a run (main.gd toggles it; S or Q stops it)
var _bike_node: Node3D = null


## Gets on or off the bicycle. The bike is built the first time you ride.
func set_riding(on: bool) -> void:
	riding = on
	if on and _bike_node == null:
		_bike_node = Node3D.new()
		add_child(_bike_node)
		# The same bicycle as the ones on the streets, without a second rider:
		# the player's own character is the rider. It faces -z, the way the
		# player walks.
		BicycleModel.build(_bike_node, Color("#2E86DE"), Color("#F4D03F"), false)
		_bike_node.rotation.y = PI * 0.5
	if _bike_node != null:
		_bike_node.visible = on


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("jump") and not event.is_echo():
		_jump_wanted = JUMP_BUFFER


func setup(start: Vector3) -> void:
	position = start
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	character = CuteCharacter.new()
	add_child(character)
	apply_look(Storage.get_doc("character"))


## Rebuilds the player's appearance from a character-creator look.
func apply_look(look: Dictionary) -> void:
	if look.is_empty():
		look = {"skin": "#F3CDB0", "hair": "#5B3A29", "shirt": "#5DADE2", "hair_style": "short"}
	character.build(Life.body_look(look))


func walk_to(p: Vector3) -> void:
	_target = Vector3(p.x, position.y, p.z)


func cancel_target() -> void:
	_target = null


func _physics_process(delta: float) -> void:
	var fwd := 0.0
	var turn := 0.0
	if controls_enabled:
		if Input.is_action_pressed("move_forward") or touch_forward:
			fwd += 1.0
		if Input.is_action_pressed("move_back") or touch_back:
			fwd -= 1.0
		if Input.is_action_pressed("turn_left") or touch_left:
			turn += 1.0
		if Input.is_action_pressed("turn_right") or touch_right:
			turn -= 1.0
	# Auto-run (Q): keep going forward at a run, with no key held. S, Q or talking stops it.
	if always_run:
		if fwd < 0.0 or not controls_enabled:
			always_run = false
		else:
			fwd = 1.0
	# Lying in bed, on a bench or sitting: a move or a jump gets you up first. The body rises over
	# a moment (CuteCharacter.RISE_TIME), and you can walk on once it has.
	if (fwd != 0.0 or turn != 0.0 or _jump_wanted > 0.0) and character.pose != "":
		character.stop_pose()
	if character.is_rising():
		fwd = 0.0
		turn = 0.0
		_jump_wanted = 0.0
		_target = null
	if fwd != 0.0 or turn != 0.0:
		_target = null

	var move := Vector3.ZERO
	# Too hungry to run (food under 10 %, 0.9.39): you walk, and slower the emptier the food bar is.
	var running := controls_enabled and (always_run or Input.is_action_pressed("run")) and not Life.cannot_run()
	var speed := BIKE_SPEED if riding else (RUN_SPEED if running else SPEED)
	if not riding:
		speed *= Life.hunger_speed_factor()
	if _target != null:
		var to: Vector3 = _target - position
		to.y = 0
		if to.length() < 0.4:
			_target = null
			arrived_at_target.emit()
		else:
			var want := atan2(-to.x, -to.z)
			rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 10.0))
			move = to.normalized() * speed
	else:
		rotation.y += turn * TURN_SPEED * delta
		move = -transform.basis.z * fwd * speed * (0.6 if fwd < 0 else 1.0)

	velocity.x = move.x
	velocity.z = move.z
	_jump_wanted = maxf(0.0, _jump_wanted - delta)
	if is_on_floor():
		velocity.y = 0.0
		if controls_enabled and _jump_wanted > 0.0:
			velocity.y = JUMP_SPEED
			_jump_wanted = 0.0
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	# If we bump into something while walking to a target, stop there. That
	# counts as arriving: the counter you walked up to is in the way on purpose.
	if _target != null and get_slide_collision_count() > 0 and get_real_velocity().length() < 0.5:
		_target = null
		arrived_at_target.emit()
	character.walking = Vector2(velocity.x, velocity.z).length() > 0.3
	if character.walking:
		character.stop_pose()     # getting up from the bed, the bench or the bike
		if riding:
			Life.cycled(delta)           # cycling builds form too (0.9.44)
		else:
			Life.moved(delta, running)   # walking and running on foot build fitness (0.9.39)
	character.anim_speed = 1.6 if running else 1.0
