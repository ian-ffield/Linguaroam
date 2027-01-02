# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A resident of the town. Stands near their workplace, turns to face you
## when you talk, and shows their name above their head.
extends StaticBody3D
const Fonts := preload("res://scripts/core/fonts.gd")

const CuteCharacter := preload("res://scripts/world/cute_character.gd")

var data: Dictionary = {}
var character: CuteCharacter
var _home_yaw := 0.0
var _face_target: Variant = null


func setup(d: Dictionary) -> void:
	data = d
	name = "Npc_" + String(d.id)
	position = Vector3(d.pos[0], 0, d.pos[1])
	set_meta("npc_id", d.id)

	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.45
	cyl.height = 1.9
	shape.shape = cyl
	shape.position.y = 0.95
	add_child(shape)

	character = CuteCharacter.new()
	add_child(character)
	character.build({"skin": d.skin, "hair": d.hair, "shirt": d.shirt, "mood": d.get("mood", "kind"),
		"hair_style": d.get("hair_style", "short"), "outfit": d.get("outfit", "shirt"), "lashes": d.get("lashes", false),
		"build": d.get("build", "average"), "height": d.get("height", 1.0)})

	var label := Label3D.new()
	label.text = "%s\n%s" % [d.name, d.role_sv]
	label.font = Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf")
	label.font_size = 40
	label.pixel_size = 0.006
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Text grows upwards from just above the head (and above a hair bun). The crown is at 1.78 m
	# (HEAD_Y + the top of the head, body_plan.gd) at height 1.0, so the name sits about 0.14 m above it.
	# The old offset (2.35 m) left the name about half a metre over the head, detached from the person.
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.position.y = 1.92 * float(d.get("height", 1.0)) + (0.15 if d.get("hair_style", "") == "bun" else 0.0)
	label.no_depth_test = false
	label.add_to_group("name_tags")   # hidden while you talk to someone else (world.gd)
	add_child(label)

	# Face the middle of the street (towards the town centre)
	look_at_flat(Vector3.ZERO if position.length() > 1.0 else Vector3(0, 0, 10))
	_home_yaw = rotation.y


## The voice this character speaks with (see Voice.speak).
func voice() -> Dictionary:
	return {"gender": data.get("gender", "f"), "pitch": float(data.get("voice_pitch", 1.0)), "id": String(data.get("id", data.get("name", "")))}


func look_at_flat(target: Vector3) -> void:
	var dir := target - global_position if is_inside_tree() else target - position
	dir.y = 0
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func face(target_pos: Vector3) -> void:
	_face_target = target_pos


func stop_facing() -> void:
	_face_target = null


func _process(delta: float) -> void:
	var goal := _home_yaw
	if _face_target != null:
		var dir: Vector3 = _face_target - global_position
		goal = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, goal, minf(1.0, delta * 6.0))
