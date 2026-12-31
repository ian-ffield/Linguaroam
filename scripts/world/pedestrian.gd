# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A townsperson who walks around the streets, stops now and then, says hello
## when you pass by, and can be talked to (press E or click them). Each has
## their own personality and topics (data/sv/world.json "townsfolk").
extends Node3D
const Fonts := preload("res://scripts/core/fonts.gd")

const CuteCharacter := preload("res://scripts/world/cute_character.gd")
const Obstacles := preload("res://scripts/world/obstacles.gd")
const GREETINGS := ["Hej!", "Hej hej!", "God morgon!", "Hej då!"]

static var _last_greeting := -100.0

var data: Dictionary = {}       # name, role, gender... (like a resident)
var others: Array = []          # other people to avoid bumping into
var points: Dictionary = {}
var graph: Dictionary = {}
var player: Node3D
var _voice: Dictionary = {}
var speed := 1.3
var character: CuteCharacter
var _cur := ""
var _prev := ""
var _target := ""
var _pause := 0.0
var _bubble: Label3D
var _bubble_t := 0.0
var _greeted_recently := 0.0
var _face_target: Variant = null
var _skip: Array[RID] = []      # bodies the scenery check ignores: their own, and the player's (obstacles.gd)
var _avoid: Dictionary = {}     # "from>to" -> seconds left: something solid is in the way that way (see _physics_process)


func setup(look: Dictionary, pts: Dictionary, links: Dictionary, start: String, player_node: Node3D, v: Dictionary, person: Dictionary = {}) -> void:
	data = person
	points = pts
	graph = links
	player = player_node
	if player_node is CollisionObject3D:
		_skip.append((player_node as CollisionObject3D).get_rid())
	_voice = v
	_cur = start
	position = points[start]
	speed = randf_range(1.0, 1.6)
	character = CuteCharacter.new()
	add_child(character)
	character.build(look)
	if not data.is_empty():
		set_meta("npc_id", data.id)
		var body := StaticBody3D.new()
		body.set_meta("npc_id", data.id)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.4
		cyl.height = 1.8
		cs.shape = cyl
		cs.position.y = 0.9
		body.add_child(cs)
		add_child(body)
		_skip.append(body.get_rid())
		var tag := Label3D.new()
		tag.text = "%s\n%s" % [data.name, data.role_sv]
		tag.font = Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf")
		tag.font_size = 34
		tag.pixel_size = 0.006
		tag.outline_size = 10
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		# Same as the NPC name (npc.gd): just above the head at this height, not half a metre over it.
		tag.position.y = 1.92 * float(look.get("height", 1.0)) + (0.15 if look.get("hair_style", "") == "bun" else 0.0)
		tag.add_to_group("name_tags")
		add_child(tag)
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font = Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf")
	_bubble.font_size = 44
	_bubble.pixel_size = 0.006
	_bubble.outline_size = 12
	_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_bubble.position.y = 2.5 * float(look.get("height", 1.0)) + (0.75 if not data.is_empty() else 0.1)
	_bubble.visible = false
	add_child(_bubble)
	_pick_next()


func _pick_next() -> void:
	var options: Array = graph.get(_cur, []).duplicate()
	if options.size() > 1:
		options.erase(_prev)
	# A way that a wall or a pole blocks is not picked again for a while: they bounced between it and the corner
	var open: Array = options.filter(func(o): return not _avoid.has("%s>%s" % [_cur, o]))
	if open.size() > 0:
		options = open
	_prev = _cur
	_target = options.pick_random() if options.size() > 0 else _cur


## Physics step, so the scenery check (obstacles.gd) can query the physics space (0.9.62).
func _physics_process(delta: float) -> void:
	_greeted_recently -= delta
	for k in _avoid.keys():
		_avoid[k] = float(_avoid[k]) - delta
		if float(_avoid[k]) <= 0.0:
			_avoid.erase(k)
	if _bubble.visible:
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			_bubble.visible = false
	var to_player := player.global_position - global_position
	to_player.y = 0
	var near := to_player.length()
	if _face_target != null:
		# In a conversation: stand still and look at the player.
		character.walking = false
		var d: Vector3 = _face_target - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 6.0)
		return
	# Polite: stop and look at you if you're right in the way.
	if near < 1.4:
		character.walking = false
		rotation.y = lerp_angle(rotation.y, atan2(-to_player.x, -to_player.z), delta * 6.0)
		return
	if near < 3.0 and _greeted_recently <= 0.0:
		_maybe_greet()
	if _pause > 0.0:
		_pause -= delta
		character.walking = false
		return
	var to: Vector3 = points[_target] - position
	to.y = 0
	if to.length() < 0.2:
		_cur = _target
		if randf() < 0.3:
			_pause = randf_range(1.5, 4.0)
		_pick_next()
		return
	var dir := to.normalized()
	# Don't walk through other people: wait, or turn around.
	for o in others:
		if o == self or not is_instance_valid(o):
			continue
		var off: Vector3 = o.global_position - global_position
		off.y = 0
		if off.length() < 1.1 and dir.dot(off.normalized()) > 0.4:
			_pause = randf_range(0.5, 1.2)
			if randf() < 0.5:
				var back := _target
				_target = _cur
				_cur = back
			character.walking = false
			return
	# Scenery in the way (a pole, a bench, a tree, a wall): turn back the way they came, as they do for other people
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var here := global_position
	var ahead := here + dir * speed * delta
	if Obstacles.refuses(space, here, ahead, _skip):
		_avoid["%s>%s" % [_cur, _target]] = 25.0
		var prev_t := _target
		_target = _cur
		_cur = prev_t
		_pause = randf_range(0.2, 0.6)
		character.walking = false
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), delta * 5.0)
	position += dir * speed * delta
	character.walking = true


func _maybe_greet() -> void:
	_greeted_recently = 30.0
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_greeting < 12.0 or Voice.speaking or Clock.activity != "explore":
		return
	_last_greeting = now
	var g: String = GREETINGS.pick_random()
	_bubble.text = g
	_bubble.visible = true
	_bubble_t = 2.5
	Voice.speak(g, -1.0, _voice)


## Same interface as a resident (used by conversations).
func voice() -> Dictionary:
	return {"gender": data.get("gender", "f"), "pitch": float(data.get("voice_pitch", 1.0)), "id": String(data.get("id", data.get("name", "")))}


func face(target_pos: Vector3) -> void:
	_face_target = target_pos


func stop_facing() -> void:
	_face_target = null
