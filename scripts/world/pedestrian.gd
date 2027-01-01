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
## The daily routine (0.9.85): the errands a townsperson runs, by the time of day (the weights are relative). An errand is a
## shop, cafe, station, library, class or salon door (they go in, out of sight for a while) or a bench in the square (they sit).
const STOP_WEIGHTS := {
	"morning": {"door_shop": 3.0, "door_cafe": 2.0, "door_station": 2.0, "door_sfi": 1.0, "bench_north": 1.0, "bench_east": 1.0},
	"midday": {"door_cafe": 3.0, "door_shop": 1.0, "door_library": 0.5, "bench_north": 2.0, "bench_west": 2.0, "bench_east": 1.0},
	"afternoon": {"door_shop": 2.0, "door_library": 2.0, "door_salon": 1.0, "door_cafe": 1.0, "door_testcenter": 0.5,
		"door_sfi": 1.0, "bench_west": 1.0, "bench_east": 1.0},
	"evening": {"bench_north": 3.0, "bench_west": 3.0, "bench_east": 2.0, "door_cafe": 1.0, "door_shop": 1.0},
}
const WALK_STOP_CHANCE := 0.2    # at a point of the square with no errand on, how often the next errand is taken then
const DAY_HOUR_SECONDS := 120.0   # one game hour (world.gd: 48 real minutes make a day)
const ERRAND_PATIENCE := 40.0     # seconds without reaching the next point of an errand before they give it up (someone stands in the way)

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
var _blocked: Dictionary = {}   # "from>to" -> seconds left: something solid stood on that way, so errands do not take it meanwhile
var _route: Array = []          # the points still to walk through on the way to the errand
var _errand := ""               # where the errand takes them ("" when they have none)
var _stay := 0.0                # seconds left inside a door (out of sight) or sitting on a bench
var _hidden := false            # inside a door, or at home for the night: not drawn, and nobody's way
var _sitting := false
var _errand_wait := 0.0         # seconds since they last got nearer to the errand's stop (see ERRAND_PATIENCE)
var _errand_best := 0.0         # the nearest they have been to the errand's stop so far
var _unreachable: Dictionary = {}  # stop -> seconds left: an errand there was given up, so it is not tried again for a while
var _replan := false            # turned back on the way to an errand: the route is worked out again at the next point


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
	# Walking about, nobody goes into a shop or sits on a bench: those are for their errands
	var plain: Array = options.filter(func(o): return not _is_stop(String(o)))
	if plain.size() > 0:
		options = plain
	_prev = _cur
	_target = options.pick_random() if options.size() > 0 else _cur


## The daily routine runs for the townspeople of the square (the forest hikers walk their trail only).
func _routine() -> bool:
	return graph.has("door_shop")


func _is_stop(key: String) -> bool:
	return key.begins_with("door_") or key.begins_with("bench_")


func _hour() -> float:
	return float(Progress.clock_hour)


func _is_night() -> bool:
	var h := _hour()
	return h >= 22.0 or h < 7.0


func _period() -> String:
	var h := _hour()
	if h < 11.0:
		return "morning"
	if h < 14.0:
		return "midday"
	if h < 18.0:
		return "afternoon"
	return "evening"


## The errand for now, drawn from the weights of the time of day ("" when none).
func _choose_errand() -> String:
	var weights: Dictionary = STOP_WEIGHTS[_period()]
	var total := 0.0
	for k in weights:
		if not _unreachable.has(k):
			total += float(weights[k])
	var roll := randf() * total
	for k in weights:
		if _unreachable.has(k):
			continue
		roll -= float(weights[k])
		if roll <= 0.0:
			return String(k)
	return ""


## Straight-line distance on the ground from here to a point of the square (or a stop).
func _dist_to(key: String) -> float:
	if not points.has(key):
		return 0.0
	var d: Vector3 = points[key] - position
	d.y = 0
	return d.length()


## The shortest way along the walking graph from `from` to `to`, not counting `from`; [] when there is none.
func _route_to(from: String, to: String) -> Array:
	if from == to:
		return []
	var came := {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var n: String = queue.pop_front()
		if n == to:
			break
		for m in graph.get(n, []):
			var mk := String(m)
			if came.has(mk) or _avoid.has("%s>%s" % [n, mk]) or _blocked.has("%s>%s" % [n, mk]):
				continue
			came[mk] = n
			queue.append(mk)
	if not came.has(to):
		return []
	var out: Array = []
	var k := to
	while k != from:
		out.push_front(k)
		k = String(came[k])
	return out


## Sets off for an errand from the point they are at. False when there is no way there.
func _start_errand(stop: String) -> bool:
	if stop == "":
		return false
	var route := _route_to(_cur, stop)
	if route.is_empty() and stop != _cur:
		return false
	_errand = stop
	_route = route
	_errand_wait = 0.0
	_errand_best = _dist_to(stop)
	if not _route.is_empty():
		_target = _route.pop_front()
	return true


## The nearest door they can walk to (for the night).
func _nearest_door() -> String:
	var best := ""
	var best_len := 1000000
	for k in graph.keys():
		var key := String(k)
		if key.begins_with("door_") and not _unreachable.has(key):
			var r := _route_to(_cur, key)
			if not r.is_empty() and r.size() < best_len:
				best_len = r.size()
				best = key
	return best


## Seconds until seven in the morning, at the game's pace.
func _seconds_until_morning() -> float:
	var left := fmod(7.0 - _hour() + 24.0, 24.0)
	return maxf(20.0, left * DAY_HOUR_SECONDS)


func _arrive_errand() -> void:
	var stop := _errand
	_errand = ""
	position = points[stop]
	if stop.begins_with("door_"):
		_hidden = true
		_stay = _seconds_until_morning() if _is_night() else randf_range(10.0, 25.0)
		visible = false
		_set_solid(false)
	else:
		_sit(stop)


func _sit(stop: String) -> void:
	var links: Array = graph.get(stop, [])
	var face := Vector3.ZERO
	if not links.is_empty():
		face = points[links[0]] - points[stop]
	face.y = 0
	rotation.y = atan2(-face.x, -face.z)
	character.walking = false
	character.play_pose("sit", Vector3(0.0, 0.15, 0.0))
	_sitting = true
	_stay = randf_range(15.0, 40.0)


func _stand_up() -> void:
	_sitting = false
	_stay = 0.0
	character.stop_pose()
	_pick_next()


func _show_again() -> void:
	_hidden = false
	_stay = 0.0
	visible = true
	_set_solid(true)
	_pick_next()


## A solid body (the townsperson's own, which others bump into) is off while they are inside a door.
func _set_solid(on: bool) -> void:
	for c in get_children():
		if c is StaticBody3D:
			(c as StaticBody3D).collision_layer = 1 if on else 0


## What they are doing, for the playtest report.
func routine_text() -> String:
	if not _routine():
		return ""
	return "errand %s, route %d, hidden %s, sitting %s" % [_errand, _route.size(), str(_hidden), str(_sitting)]


## Physics step, so the scenery check (obstacles.gd) can query the physics space (0.9.62).
func _physics_process(delta: float) -> void:
	_greeted_recently -= delta
	for k in _avoid.keys():
		_avoid[k] = float(_avoid[k]) - delta
		if float(_avoid[k]) <= 0.0:
			_avoid.erase(k)
	for k in _blocked.keys():
		_blocked[k] = float(_blocked[k]) - delta
		if float(_blocked[k]) <= 0.0:
			_blocked.erase(k)
	for k in _unreachable.keys():
		_unreachable[k] = float(_unreachable[k]) - delta
		if float(_unreachable[k]) <= 0.0:
			_unreachable.erase(k)
	if _bubble.visible:
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			_bubble.visible = false
	if _hidden:
		_stay -= delta
		if _stay <= 0.0:
			_show_again()
		return
	var to_player := player.global_position - global_position
	to_player.y = 0
	var near := to_player.length()
	if _face_target != null:
		# In a conversation: stand still and look at the player.
		character.walking = false
		var d: Vector3 = _face_target - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 6.0)
		return
	if _sitting:
		character.walking = false
		_stay -= delta
		if _stay <= 0.0:
			_stand_up()
		return
	# Polite: stop and look at you if you're right in the way.
	if near < 1.4:
		character.walking = false
		rotation.y = lerp_angle(rotation.y, atan2(-to_player.x, -to_player.z), delta * 6.0)
		return
	if near < 3.0 and _greeted_recently <= 0.0:
		_maybe_greet()
	# An errand that gets no nearer its stop for a while (someone stands in the way, or the way is blocked) is given up
	# for a random walk, and that stop is not tried again for a while
	if _errand != "":
		var now_d := _dist_to(_errand)
		if now_d < _errand_best - 1.0:
			_errand_best = now_d
			_errand_wait = 0.0
		else:
			_errand_wait += delta
		if _errand_wait > ERRAND_PATIENCE:
			_unreachable[_errand] = 600.0
			_errand = ""
			_route.clear()
			_replan = false
			_errand_wait = 0.0
			_pause = randf_range(1.0, 3.0)
			return
	if _pause > 0.0:
		_pause -= delta
		character.walking = false
		return
	var to: Vector3 = points[_target] - position
	to.y = 0
	if to.length() < 0.2:
		_cur = _target
		if _errand != "" and _replan:
			# Turned back on the way: the way on is worked out again from this point
			_replan = false
			_route = _route_to(_cur, _errand)
		if not _route.is_empty():
			_target = _route.pop_front()
			return
		if _errand != "" and _cur == _errand:
			_arrive_errand()
			return
		_errand = ""
		if _routine() and _is_night():
			if _start_errand(_nearest_door()):
				return
		elif _routine() and randf() < WALK_STOP_CHANCE:
			if _start_errand(_choose_errand()):
				return
		if randf() < 0.3:
			_pause = randf_range(1.5, 4.0)
		_pick_next()
		return
	var dir := to.normalized()
	# Don't walk through other people: wait, or turn around.
	for o in others:
		if o == self or not is_instance_valid(o):
			continue
		if o is Node3D and not (o as Node3D).visible:
			continue
		var off: Vector3 = o.global_position - global_position
		off.y = 0
		if off.length() < 1.1 and dir.dot(off.normalized()) > 0.4:
			_pause = randf_range(0.5, 1.2)
			if randf() < 0.5:
				var back := _target
				_target = _cur
				_cur = back
				_replan = true
			character.walking = false
			return
	# Scenery in the way (a pole, a bench, a tree, a wall): turn back the way they came, as they do for other people
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var here := global_position
	var ahead := here + dir * speed * delta
	if Obstacles.refuses(space, here, ahead, _skip):
		_avoid["%s>%s" % [_cur, _target]] = 25.0
		_blocked["%s>%s" % [_cur, _target]] = 300.0
		_blocked["%s>%s" % [_target, _cur]] = 300.0
		var prev_t := _target
		_target = _cur
		_cur = prev_t
		_replan = true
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
