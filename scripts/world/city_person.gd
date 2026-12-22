# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A person walking the pavements of the city. They are made like the townsfolk of the old
## town (the same body, a name and a voice), so you can talk to any of them: walk up and press E,
## or click them. Traffic walks them along the pavement (traffic.gd). While you talk they stop,
## turn to face you and show their name.
extends Node3D

const CuteCharacter := preload("res://scripts/world/cute_character.gd")
const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")
const FONT := "res://assets/fonts/FreeSerifBold.ttf"
## The collision layer of a passer-by's body: you click them on this layer (see main.gd), and
## the player walks through them, so they never block the pavement.
const BODY_LAYER := 8

const NAMES := [["Anna", "f"], ["Maria", "f"], ["Sofia", "f"], ["Ebba", "f"], ["Elsa", "f"],
	["Lena", "f"], ["Ingrid", "f"], ["Saga", "f"], ["Alva", "f"], ["Vera", "f"], ["Karin", "f"],
	["Liv", "f"], ["Erik", "m"], ["Karl", "m"], ["Johan", "m"], ["Lars", "m"], ["Nils", "m"],
	["Olof", "m"], ["Viktor", "m"], ["Axel", "m"], ["Hugo", "m"], ["Filip", "m"], ["Anders", "m"],
	["Gustav", "m"]]
const SKINS := ["#FBE0CF", "#F3CDB0", "#E3AE88", "#C68B59", "#A0663D", "#6B4128"]
const HAIRS := ["#1F1A17", "#5B3A29", "#8B5A2B", "#D9A441", "#F2D98B", "#B5562B", "#C8C8C8"]
const SHIRTS := ["#5DADE2", "#E58FA0", "#8FC28A", "#F0A04B", "#E8C66A", "#C77DDB", "#D9534F",
	"#3D5A80", "#F5F5F0", "#2B2F36"]
const TROUSERS := ["#3B5B8C", "#3A3A44", "#6B5B4B", "#8A9A5B", "#F5F5F0"]
const MOODS := ["kind", "kind", "chatty", "shy", "grumpy"]
const BUILDS := ["slim", "average", "average", "muscular", "round"]
const FEMALE_HAIR := ["long", "ponytail", "bun", "short", "curly"]
const MALE_HAIR := ["short", "short", "curly", "bald"]

var data: Dictionary = {}
var character: CuteCharacter
var talking := false
var waiting := false           # standing at a kerb while the traffic passes (traffic.gd)
var _face_target: Variant = null
var _tag: Label3D
var _dog: Node3D = null         # the dog on a lead, if this person walks one (add_dog)
var _bob := 0.0


## Makes a person from a seed, so the same seed always gives the same person.
func setup(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pick: Array = NAMES[rng.randi() % NAMES.size()]
	var female := String(pick[1]) == "f"
	var height := rng.randf_range(0.9, 1.08)
	var hair_style: String = FEMALE_HAIR[rng.randi() % FEMALE_HAIR.size()] if female else MALE_HAIR[rng.randi() % MALE_HAIR.size()]
	var look := {
		"skin": SKINS[rng.randi() % SKINS.size()],
		"hair": HAIRS[rng.randi() % HAIRS.size()],
		"shirt": SHIRTS[rng.randi() % SHIRTS.size()],
		"pants": TROUSERS[rng.randi() % TROUSERS.size()],
		"hair_style": hair_style,
		"outfit": "dress" if female and rng.randf() < 0.35 else "shirt",
		"lashes": female,
		"mood": MOODS[rng.randi() % MOODS.size()],
		"build": BUILDS[rng.randi() % BUILDS.size()],
		"height": height,
	}
	character = CuteCharacter.new()
	add_child(character)
	character.build(look)

	data = {"id": "passer_%d" % seed_value, "name": String(pick[0]), "gender": String(pick[1]),
		"voice_pitch": rng.randf_range(0.9, 1.12), "role": "Passer-by", "role_sv": "Förbipasserande",
		"mood": String(look.mood), "building": "", "special": ""}

	# A body for clicks (on its own layer, so it does not block you)
	var body := StaticBody3D.new()
	body.collision_layer = BODY_LAYER
	body.collision_mask = 0
	body.set_meta("npc_id", data.id)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.4
	cyl.height = 1.8
	shape.shape = cyl
	shape.position.y = 0.9
	body.add_child(shape)
	add_child(body)

	# The name shows above the head while you talk
	_tag = Label3D.new()
	_tag.text = "%s\n%s" % [data.name, data.role_sv]
	_tag.font = load(FONT)
	_tag.font_size = 30
	_tag.pixel_size = 0.006
	_tag.outline_size = 10
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_tag.position.y = 2.1 * height + (0.25 if hair_style == "bun" else 0.0)
	_tag.visible = false
	add_child(_tag)


## The voice this person speaks with (see Voice.speak).
func voice() -> Dictionary:
	return {"gender": data.get("gender", "f"), "pitch": float(data.get("voice_pitch", 1.0)), "id": String(data.get("id", data.get("name", "")))}


## Stops and turns to face `target_pos` (you, when you talk to them).
func face(target_pos: Vector3) -> void:
	_face_target = target_pos
	talking = true


func stop_facing() -> void:
	_face_target = null
	talking = false


## Makes this person a student on the campus (0.9.33): they can be talked to, and answer from the
## "student" profile in data/sv/chat.json. The id changes with them, and so does the body you click.
func make_student(index: int) -> void:
	data["id"] = "student_%d" % index
	data["role"] = "Student"
	data["role_sv"] = "Student"
	data["profile"] = "student"
	for child in get_children():
		if child is StaticBody3D:
			child.set_meta("npc_id", data["id"])
	_tag.text = "%s\n%s" % [data["name"], data["role_sv"]]


## Sits on a park bench (on) or stands up (off). Seated, the hips (0.42 m up on the model) are
## lifted 0.15 m, so the thighs rest on the seat, which is 0.47 m high.
func sit(on: bool) -> void:
	if on:
		character.play_pose("sit", Vector3(0.0, 0.15, 0.0))
	else:
		character.stop_pose()


func _process(delta: float) -> void:
	character.walking = not (talking or waiting)
	_tag.visible = talking
	if _dog != null and character.walking:
		_bob += delta * 9.0
		_dog.position.y = absf(sin(_bob)) * 0.03
	if _face_target != null:
		var d: Vector3 = _face_target - global_position
		d.y = 0.0
		if d.length() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, delta * 6.0))


## A runner: the same townsfolk body, but the arms and legs work faster, as in a jog.
func make_runner() -> void:
	character.anim_speed = 1.7


## Gives this person a dog on a lead. The dog is a child of the person, so it walks beside them
## and turns with them; the lead joins their hand to the dog's collar.
func add_dog(seed_value: int) -> void:
	var coats := ["#8B5A2B", "#1F1A17", "#D9A441", "#F5F5F0", "#7A7A7A"]
	var coat := Color(String(coats[seed_value % coats.size()]))
	var dog := Node3D.new()
	dog.name = "Dog"
	dog.position = Vector3(0.42, 0.0, 0.3)
	add_child(dog)
	var g := Geo.new()
	g.box(Vector3(0.0, 0.36, 0.0), Vector3(0.22, 0.26, 0.56), coat)
	g.box(Vector3(0.0, 0.5, -0.36), Vector3(0.17, 0.19, 0.2), coat)
	g.box(Vector3(0.0, 0.46, -0.52), Vector3(0.1, 0.09, 0.14), coat.darkened(0.2))
	for leg in [Vector3(-0.08, 0.0, -0.2), Vector3(0.08, 0.0, -0.2), Vector3(-0.08, 0.0, 0.2), Vector3(0.08, 0.0, 0.2)]:
		g.box(leg + Vector3(0.0, 0.11, 0.0), Vector3(0.06, 0.22, 0.06), coat.darkened(0.15))
	g.box(Vector3(0.0, 0.5, 0.36), Vector3(0.05, 0.05, 0.22), coat)
	g.attach(dog, Mat.vertex_colored(false))
	_dog = dog
	# The lead: a thin rope from the hand (at the side) to the collar (in front of the dog)
	var hand := Vector3(0.29, 0.78, -0.02)      # where the right hand hangs (see body_plan.gd)
	var collar := Vector3(0.42, 0.55, 0.0)
	var lead_vec := collar - hand
	var lead := MeshInstance3D.new()
	var rope := BoxMesh.new()
	rope.size = Vector3(0.018, 0.018, lead_vec.length())
	lead.mesh = rope
	lead.material_override = Mat.flat(Color("#2B2F36"))
	lead.transform = Transform3D(Basis.looking_at(lead_vec.normalized()), (hand + collar) * 0.5)
	add_child(lead)
