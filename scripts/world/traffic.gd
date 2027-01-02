# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Life on the streets of the city: cars on the right-hand side of the road, cyclists in
## the bike lanes and people walking on the pavements. At each cross street a vehicle or a
## person may turn left or right. Nobody goes into the old town, onto the tram avenue, or into
## the river. Vehicles and people are made near you and wander off when they are far away, so
## you see a lively street wherever you walk. Motorcyclists ride in the car lane. On the bridges
## they follow the deck. The buses and trams run on their own timetables (transit.gd), and
## the cars give way to them. Traffic keeps to the right, as in Sweden, and at a junction a
## vehicle gives way to traffic coming from its right (högerregeln). Where a junction has zebras it
## has traffic lights (city.gd, signal_state): a car stops for amber or red, and people cross on red.
extends Node3D

const City := preload("res://scripts/world/city.gd")
const CarModel := preload("res://scripts/world/car_model.gd")
const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")
const BicycleModel := preload("res://scripts/world/bicycle.gd")
const CityPersonScript := preload("res://scripts/world/city_person.gd")
const Obstacles := preload("res://scripts/world/obstacles.gd")

const CAR_COLOURS := ["#E63946", "#2E86DE", "#F6C453", "#F5F5F0", "#2B2F36", "#90BE6D", "#9B5DE5", "#F4A261"]
const SHIRT_COLOURS := ["#E63946", "#2E86DE", "#F6C453", "#90BE6D", "#9B5DE5", "#F4A261", "#F5F5F0", "#2B2F36"]
const CAR_LANE := 1.75          # the car's centre from the street centre
const BIKE_LANE := 4.25         # the bike lane's centre
const PAVEMENT := 6.5           # a person walks in the middle of the pavement
const TURN_CHANCE := 0.3
const PERSON_TURN_CHANCE := 0.5
const SEE_DISTANCE := 230.0     # vehicles and people beyond this are hidden
const FAR_DISTANCE := 520.0     # beyond this they are moved to a new street near you
const CAR_COUNT := 28          # 0.9.95: was 18, so the streets have more cars (and more of them pass the parked rows)
const BIKE_COUNT := 10
const PERSON_COUNT := 320       # city people on Medium and up: each one can be talked to (city_person.gd)
const PERSON_COUNT_LOW := 150   # on Low (the software renderer): fewer, so the frame rate holds
const PERSON_TURN := 190.0       # a passer-by walking away from you turns round this far off, so nobody walks out of sight (0.9.59)
const PERSON_DRIFT := 1.0        # a turned-round passer-by walks over to the pavement on their side at this speed (metres per second, 0.9.59)
const PERSON_NEAR_MIN := 12.0   # at the start, a passer-by is placed this far from you, at least
const PERSON_NEAR_MAX := 95.0   # and no further than this, so the streets round you are full (set once, never moved again)
const RUNNER_CHANCE := 0.12     # a passer-by out for a jog (about 3 m/s, arms and legs faster)
const DOG_CHANCE := 0.08        # a passer-by walking a dog on a lead (city_person.gd add_dog)
const MOTO_COUNT := 8
const MOTO_LANE := 1.3          # a motorcycle rides a little nearer the middle than a car

## Swedish road rules. A car follows a bus or tram in front of it on the same street, waits
## behind one that has stopped, and gives way at a junction to a bus or tram coming to it. At an
## unmarked junction a vehicle gives way to traffic coming from its right (högerregeln).
const GAP_FOLLOW := 30.0        # a car this close behind a bus or tram slows to follow it
const REST_GAP := 8.0           # it stops this far behind a stopped bus or tram
const STOP_LINE := 16.0         # a vehicle starts to give way this far from a junction
const STOP_MIN := 6.0           # closer than this, a vehicle is too close to stop and carries on
const LOOK := 40.0              # a road vehicle this close to a junction counts as coming to it
const LOOK_TRANSIT := 45.0      # a moving bus or tram counts from this far
const GIVE_UP := 8.0            # seconds a vehicle waits at a junction before it goes anyway
const BRAKE := 6.0              # the most speed lost each second when slowing down
const ACCEL := 3.0              # the most speed gained each second when pulling away
## People at the kerb: they cross on the zebra only on a red light, with time to get over, and when
## no traffic is still coming to the junction (the light's phases are City.signal_state).
const CROSS_SPEED := 1.3        # metres per second across the road
const STUCK_STEPS := 12          # refused this many steps in a row, a passer-by is walled in: they wait, then walk back (QA round 7)
const PERSON_SPACE := 0.6        # two passers-by never come closer than this (a body is about 0.5 m across; QA round 7)
const KERB := 5.5               # a person waits this far from the junction's centre
const CORNER := 6.5             # a person decides what to do this far from the junction's centre
const CROSS_TIME := 9.0         # a person steps out only when the red has this long left (the crossing takes 8.5 s)
const CLEAR_STILL := 5.5        # a vehicle standing this close to the junction's centre holds the crossing
const CLEAR_NEAR := 9.5         # a moving vehicle this close holds it too: its body reaches the zebra (5.3 to 7.7 m out)
const CLEAR_FAR := 24.0         # a vehicle still coming this close holds it too, until it has stopped
const SIGNAL_SEE := 40.0        # a driver sees the lights from this far, and stops for them if they can
const LIGHT_STOP := 10.0        # a car stops for a light with its centre this far out, so its front stays clear of the zebra
const LIT_CLEAR := 6.0          # at a lit junction a cross-street vehicle this close still gives way
const FOLLOW_GAP := 30.0        # a vehicle this close behind one in its lane keeps a safe distance from it

const VISIT_CHANCE := 0.06      # a passer-by who is walking past a door on their side goes in, about once every 16 s
const DOOR_SEEK := 40.0         # the door must be this close along the pavement (and in the same block)
const STEP_SPEED := 1.0         # a visitor steps off the pavement to a door's front, or back, at this speed
const INSIDE_MIN := 4.0         # a visitor stays out of sight this long, at least
const INSIDE_MAX := 9.0         # and this long, at most
const DOOR_REFRESH := 1.0       # the list of doors is rebuilt this often (seconds)
const SEAT_CHANCE := 0.05       # a passer-by on the side of a park may sit on a bench there, about once every 20 s
const SEAT_NEAR := 40.0         # the bench must be this close, in a straight line
const SEAT_WALK := 1.3          # a passer-by walks onto the lawn to the bench, and back, at this speed (metres per second)
const SEAT_MIN := 12.0          # they sit this long, at least
const KID_COUNT := 10          # children playing in the playgrounds of the parks (city.gd _playground)
const KID_SCALE := 0.62         # a child is this size of a grown-up
const KID_VOICE := 1.42         # a child's voice is this much higher than the pitch the grown-up voices use
const KID_SPEED := 0.9          # metres per second, running about the playground
const KID_PAUSE := 0.3          # the chance a child stops for a moment when they reach a spot
const SEAT_MAX := 40.0          # and this long, at most
## How often a passer-by takes a step, by how far off they are: [closer than (metres), seconds between two steps]. Close to
## you that is every frame.
const WALK_STEPS := [[30.0, 0.0], [70.0, 0.066], [130.0, 0.125], [INF, 0.2]]
const WALK_LONGEST := 0.45       # no step is longer than this (metres), so nobody steps past a pole or a wall
const USER_FAR := 62.0           # a driver looks no further than this: LOOK_TRANSIT from a junction STOP_LINE away
const PAVE_LO := 5.6            # a passer-by walks between these distances from the street's centre (the pavement runs 5 to 8 m)
const PAVE_HI := 7.4
const PASS_RANGE := 1.2         # someone this close ahead of a passer-by is passed on one side (_sidestep)
const PASS_RATE := 1.0          # the lane moves across the pavement at this speed to pass (metres per second)
const TURN_RATE := 4.0          # a passer-by's body turns at this many radians a second, so they never snap round
const TURN_TOLERANCE := 0.35    # they walk once they are within this many radians of the way they go (_turning)

var player: Node3D
var transit = null              # the buses and trams (transit.gd): cars give way to them
var _vehicles: Array = []
var _people: Array = []         # the city people (their nodes), so you can talk to them
var _rng := RandomNumberGenerator.new()
var city = null                 # the city (city.gd): its doors, for passers-by to visit
var _doors: Dictionary = {}     # Vector3i(axis, street line, side) -> [{along, lat, front}], see _rebuild_doors
var _door_t := 0.0
var _since := 0.0               # the physics time since the people last walked
var _walked_in := -1            # the drawn frame they last walked in
var _skip: Array[RID] = []      # the player's body: passers-by do not treat it as scenery (obstacles.gd)


func setup(player_node: Node3D) -> void:
	player = player_node
	if player_node is CollisionObject3D:
		_skip.append((player_node as CollisionObject3D).get_rid())
	_rng.seed = 2026
	# On the Low graphics level the city has about half as many people and vehicles: each one
	# is drawn and moved every frame, which is what a slow computer has least to spare
	var low: bool = int(Settings.get_value("graphics_quality")) == 0
	for k in (12 if low else CAR_COUNT):
		_spawn("car")
	for k in (6 if low else BIKE_COUNT):
		_spawn("bike")
	for k in (PERSON_COUNT_LOW if low else PERSON_COUNT):
		_spawn("person")
	for k in (6 if low else KID_COUNT):
		_spawn("kid")
	for k in (4 if low else MOTO_COUNT):
		_spawn("moto")


func _process(delta: float) -> void:
	var users := _road_users()
	_door_t -= delta
	if _door_t <= 0.0:
		_door_t = DOOR_REFRESH
		_rebuild_doors()
	# Vehicles move here. The people move in _physics_process, where each step can be checked against the scenery (0.9.62)
	for v in _vehicles:
		if String(v["kind"]) == "person":
			continue
		if not _held(v):
			_step(v, delta, users)
		_place(v)


## The people (passers-by, children, bench and doorway visitors) walk in the physics step, so that each step is
## checked against the solid scenery (obstacles.gd) and refused if it would go into it (0.9.62).
## They walk once for each frame that is drawn. When the computer is behind, several physics steps run for one frame:
## walking in each of them took more time than it made up for, and the game fell to a few frames a second.
func _physics_process(delta: float) -> void:
	_since += delta
	if Engine.get_process_frames() == _walked_in:
		return
	_walked_in = Engine.get_process_frames()
	var passed := _since
	_since = 0.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var users := _road_users()
	_rebuild_grid()
	for v in _vehicles:
		if String(v["kind"]) != "person":
			continue
		var owed: float = float(v.get("owed", 0.0)) + passed
		if owed < _step_time(v):
			v["owed"] = owed
			continue
		v["owed"] = 0.0
		if not _held(v):
			_walk_person(v, minf(owed, WALK_LONGEST / float(v["speed"])), users, space)
		_place(v)


## How long a passer-by waits between two steps, by how far off they are. Their arms and legs move as often.
func _step_time(v: Dictionary) -> float:
	if player == null:
		return 0.0
	var node := v["node"] as Node3D
	var d := player.global_position.distance_to(node.global_position)
	for s in WALK_STEPS:
		if d < float(s[0]):
			var wait := minf(float(s[1]), 0.9 * WALK_LONGEST / float(v["speed"]))      # a runner steps more often
			node.get("character").pose_every = wait
			return wait
	return 0.0


## The city people, for talking to them (world.gd and main.gd).
func people() -> Array:
	return _people


## For the play-test driver: one row per city passer-by (not kids), with what decides whether they move: their state,
## hold, stuck count, where they are on the street, whether they would be refused the next step, and whether they are crowded.
func debug_rows() -> Array:
	var out: Array = []
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for v in _vehicles:
		if String(v["kind"]) != "person" or bool(v.get("kid", false)):
			continue
		var node := v["node"] as Node3D
		var here := _person_feet(v)
		var h := _heading(v)
		var ahead := here + Vector3(h.x, 0.0, h.y) * 0.25
		out.append({"id": String(node.get("data").get("id", "?")), "state": String(v["state"]), "hold": snappedf(float(v.get("hold", 0.0)), 0.01),
			"stuck": int(v.get("stuck", 0)), "axis": int(v["axis"]), "line": int(v["line"]), "pos": snappedf(float(v["pos"]), 0.01),
			"dir": float(v["dir"]), "off": snappedf(float(v["off"]), 0.01), "x": snappedf(node.global_position.x, 0.01),
			"z": snappedf(node.global_position.z, 0.01), "refused": Obstacles.refuses(space, here, ahead, _skip),
			"crowded": _crowded(v, _ground_xz(v)), "in_town": _in_town(v)})
	return out


## A person who is talking to you stands still until the talk is over.
func _held(v: Dictionary) -> bool:
	if String(v["kind"]) != "person":
		return false
	var n = v["node"]
	return n.get("talking") == true


func _spawn(kind: String) -> void:
	var node: Node3D
	var g: Geo = Geo.new()
	var runner := false
	# A child is a person who plays in a playground, at a smaller size, and never walks the streets
	var kid := kind == "kid"
	if kid:
		kind = "person"
	if kind == "person":
		var p := CityPersonScript.new()
		p.setup(_rng.randi())
		# Some passers-by are runners, and some walk a dog on a lead
		var roll := _rng.randf()
		runner = roll < RUNNER_CHANCE and not kid
		if runner:
			p.make_runner()
		elif roll < RUNNER_CHANCE + DOG_CHANCE and not kid:
			p.add_dog(_rng.randi())
		if kid:
			p.scale = Vector3.ONE * KID_SCALE
			p.data["voice_pitch"] = KID_VOICE + _rng.randf_range(-0.04, 0.04)
		node = p
	else:
		node = Node3D.new()
	add_child(node)
	match kind:
		"bike":
			_bike_model(node)
		"moto":
			_moto_model(node, g)
		"person":
			pass
		_:
			_car_model(g)
	# 0.9.64: a bicycle has no solid geometry of its own (its model is built elsewhere), so it gets one collider
	# box that moves with it. A person cannot walk through a cyclist.
	if kind == "bike":
		_collider(node, Vector3(0.0, 0.9, 0.0), Vector3(1.6, 1.8, 0.6))
	if kind != "bike" and kind != "person":
		g.attach(node, Mat.vertex_colored(false))
	var speed := 6.5
	match kind:
		"car":
			speed = _rng.randf_range(7.5, 10.5)
		"bike":
			speed = _rng.randf_range(4.0, 5.5)
		"moto":
			speed = _rng.randf_range(8.5, 11.0)
		"person":
			speed = _rng.randf_range(3.0, 3.6) if runner else _rng.randf_range(1.1, 1.6)
	if kind == "person":
		# The legs go round at the pace of the walk: a faster walker takes longer strides, not quicker ones on the spot
		var ch = node.get("character")
		ch.anim_speed = speed / (2.2 if runner else 1.3)
	var v := {"node": node, "kind": kind, "axis": 0, "line": 0, "pos": 0.0, "dir": 1.0,
		"speed": speed, "cur": speed, "off": 0.0, "wait": 0.0, "state": "walk", "cross": 0, "wait_t": 0.0, "lane": PAVEMENT,
		"owed": _rng.randf() * 0.2}      # so that those far off do not all step in the same frame
	# Everyone starts on a pavement near you (0.9.56), a child too, not at the origin in the old town
	_respawn(v)
	if kid:
		v["kid"] = true
		_kid_assign(v)
	_vehicles.append(v)
	if kind == "person":
		_people.append(node)


## A collision-only box under `node` (0.9.64), for a vehicle whose visible parts are not in a Geo. It moves with `node`.
func _collider(node: Node3D, centre: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = centre
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	node.add_child(body)


func _car_model(g: Geo) -> void:
	# 0.9.39: the shared car model (scripts/world/car_model.gd), along x like the old one
	var c := Color(CAR_COLOURS[_rng.randi() % CAR_COLOURS.size()])
	CarModel.add(g, Vector3.ZERO, c, true)


func _bike_model(root: Node3D) -> void:
	# A bicycle with a rider on it (facing +x), with a random shirt and helmet
	var shirt := Color(SHIRT_COLOURS[_rng.randi() % SHIRT_COLOURS.size()])
	var helmet := Color(BicycleModel.HELMETS[_rng.randi() % BicycleModel.HELMETS.size()])
	BicycleModel.build(root, shirt, helmet, true)


## A motorcycle with a rider in a helmet, facing +x like the bicycle. The frame is in `g`;
## the two round wheels are separate meshes under `root`.
func _moto_model(root: Node3D, g: Geo) -> void:
	var paint := Color(CAR_COLOURS[_rng.randi() % CAR_COLOURS.size()])
	var helmet := Color(BicycleModel.HELMETS[_rng.randi() % BicycleModel.HELMETS.size()])
	var jacket := Color(SHIRT_COLOURS[_rng.randi() % SHIRT_COLOURS.size()])
	g.box(Vector3(-0.15, 0.55, 0), Vector3(1.2, 0.22, 0.32), Color("#2B2F36"))   # frame and engine
	g.box(Vector3(0.1, 0.8, 0), Vector3(0.6, 0.24, 0.42), paint)                # tank
	g.box(Vector3(-0.45, 0.9, 0), Vector3(0.7, 0.12, 0.3), Color("#1E1E1E"))   # seat
	g.box(Vector3(0.6, 0.85, 0), Vector3(0.12, 0.7, 0.12), Color("#9A9AA0"))   # front fork
	g.box(Vector3(0.55, 1.2, 0), Vector3(0.1, 0.1, 0.6), Color("#2B2F36"))     # handlebar
	g.box(Vector3(0.7, 1.0, 0), Vector3(0.12, 0.18, 0.3), Color("#FFF6D5"))    # headlight
	g.box(Vector3(-0.2, 1.35, 0), Vector3(0.42, 0.6, 0.42), jacket)            # rider's body
	g.box(Vector3(0.05, 1.82, 0), Vector3(0.36, 0.36, 0.36), helmet)           # helmet
	# 0.9.64: one solid box round the machine and its rider, so a person cannot walk through a motorbike
	g.solids.append([Vector3(0.0, 1.0, 0.0), Vector3(2.0, 2.0, 0.6)])
	for wx in [-0.7, 0.7]:
		var wheel := MeshInstance3D.new()
		var tyre := CylinderMesh.new()
		tyre.top_radius = 0.34
		tyre.bottom_radius = 0.34
		tyre.height = 0.16
		tyre.radial_segments = 10
		wheel.mesh = tyre
		wheel.material_override = Mat.toon(Color("#1E1E1E"))
		wheel.rotation_degrees.x = 90.0
		wheel.position = Vector3(wx, 0.34, 0)
		root.add_child(wheel)


## Puts a vehicle or a person on a street away from you (not in the old town),
## and sets the lane it uses.
func _respawn(v: Dictionary) -> void:
	_release_seat(v)
	v["state"] = "walk"
	if String(v["kind"]) == "person" and player != null:
		_respawn_near_player(v)
	else:
		_respawn_anywhere(v)
	if String(v["kind"]) == "person":
		_keep_off_corner(v)


## A person placed just short of a junction would turn at once and jump to the corner, so they are
## set back until the next junction is at least CORNER + 2 m ahead.
func _keep_off_corner(v: Dictionary) -> void:
	var dj := float(_next_cross(v)[0])
	var want := CORNER + 2.0
	if dj < want:
		v["pos"] = float(v["pos"]) - float(v["dir"]) * (want - dj)


## People are placed on the pavements 30 to 170 m from you, on any street, so the city
## around you is busy wherever you are (not only in the old centre).
func _respawn_near_player(v: Dictionary) -> void:
	var here := _flat(player.global_position)
	for attempt in 40:
		var axis := _rng.randi() % 2
		var across := here.y if axis == 0 else here.x        # the street is near you across this
		var line := clampi(City.cell_of(1 - axis, across) + _rng.randi_range(-2, 2), -City.LIMIT + 1, City.LIMIT - 1)
		if axis == 0 and line == City.AVENUE_K:
			continue
		var along := (here.x if axis == 0 else here.y) + _rng.randf_range(-160.0, 160.0)
		var lim := float(City.LIMIT) * float(City.PITCH) - 20.0
		v["axis"] = axis
		v["line"] = line
		v["pos"] = clampf(along, -lim, lim)
		v["dir"] = 1.0 if _rng.randf() < 0.5 else -1.0
		_set_lane(v)
		var d := _world_xz(v).distance_to(here)
		if _in_town(v) or (String(v["kind"]) == "person" and _in_lot(v)) or d < PERSON_NEAR_MIN or d > PERSON_NEAR_MAX:
			continue
		if _ahead_of_you(_world_xz(v)) or _crowded(v, _world_xz(v)):
			continue
		return
	_respawn_anywhere(v)


## Puts a vehicle on a street away from you (not in the old town), and sets its lane.
func _respawn_anywhere(v: Dictionary) -> void:
	var lim := float(City.LIMIT) * float(City.PITCH) - 20.0
	for attempt in 60:
		var axis := _rng.randi() % 2
		var line := _rng.randi_range(-City.LIMIT + 1, City.LIMIT - 1)
		if axis == 0 and line == City.AVENUE_K:
			continue
		var pos := _rng.randf_range(-lim, lim)
		v["axis"] = axis
		v["line"] = line
		v["pos"] = pos
		v["dir"] = 1.0 if _rng.randf() < 0.5 else -1.0
		_set_lane(v)
		if _in_town(v) or (String(v["kind"]) == "person" and _in_lot(v)):
			continue
		if player != null and _world_xz(v).distance_to(_flat(player.global_position)) < SEE_DISTANCE + 20.0:
			continue
		return


## A cyclist's lateral offset (0.9.95): in the bike lane, and moved into the space by a row of parked cars, past it, and
## back. Other road users keep their offset. `axis` 1 streets run the other way across, so their side is reversed.
func _lane_off(v: Dictionary) -> float:
	var off := float(v["off"])
	if String(v["kind"]) != "bike":
		return off
	var side := signf(off) * (1.0 if int(v["axis"]) == 0 else -1.0)
	var w := City.parking_weight(int(v["axis"]), int(v["line"]), float(v["pos"]), side)
	return lerpf(off, signf(off) * City.PARK_BIKE, w)


## Everyone keeps to the right: a vehicle's lane is fixed by its direction, and people
## walk on the right-hand pavement, as they do in Sweden.
func _set_lane(v: Dictionary) -> void:
	var d := float(v["dir"])
	match String(v["kind"]):
		"bike":
			v["off"] = d * BIKE_LANE
		"moto":
			v["off"] = d * MOTO_LANE
		"person":
			v["off"] = d * PAVEMENT
		_:
			v["off"] = d * CAR_LANE


func _in_town(v: Dictionary) -> bool:
	return City.TOWN.has_point(_world_xz(v))


## True when a vehicle or passer-by at position `new_pos` along its street would be inside the old town (0.9.39).
## The streets stop at the town's edge, so such a walker or driver turns round there, instead of being hidden
## some way short of it (which made people and cars vanish at the end of the road and in the parking lot).
func _would_enter_town(v: Dictionary, new_pos: float) -> bool:
	var keep: float = float(v["pos"])
	v["pos"] = new_pos
	var inside := City.TOWN.has_point(_world_xz(v))
	v["pos"] = keep
	return inside


## True when a passer-by is inside a car park beside the bridge. Its pavement runs into the parked cars (QA round 7:
## people bounced there for ever), so they turn back at its edge.
var _grid := {}   # cell (2 m square) -> the passers-by whose body is there, rebuilt every physics frame


func _grid_key(xz: Vector2) -> Vector2i:
	return Vector2i(floori(xz.x / 2.0), floori(xz.y / 2.0))


func _rebuild_grid() -> void:
	_grid.clear()
	for w in _vehicles:
		if String(w["kind"]) != "person" or _unchecked(w):
			continue
		var k := _grid_key(_ground_xz(w))
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append(w)


## True when another passer-by stands closer than PERSON_SPACE to `xz` (their bodies would overlap). With `was`
## (where the person was before the step), only a step that brings them closer to that someone counts: a step that
## opens the gap is always allowed, so two people who already overlap can separate instead of freezing (QA round 7).
func _crowded(v: Dictionary, xz: Vector2, was = null) -> bool:
	var c := _grid_key(xz)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := Vector2i(c.x + dx, c.y + dz)
			if not _grid.has(k):
				continue
			for w in _grid[k]:
				if is_same(w, v):
					continue
				var wxz := _ground_xz(w)
				var d := wxz.distance_to(xz)
				if d < PERSON_SPACE and (was == null or d < wxz.distance_to(was) or d < 0.05):
					return true
	return false


func _in_lot(v: Dictionary) -> bool:
	var p := _world_xz(v)
	if p.y < City.CAR_PARK_Z.x or p.y > City.CAR_PARK_Z.y:
		return false
	for r in City.CAR_PARK_X:
		if p.x >= r.x and p.x <= r.y:
			return true
	return false


## True when a passer-by at position `new_pos` would step from outside a car park into it. Someone already inside may
## walk on, so they are never turned round in place.
func _would_enter_lot(v: Dictionary, new_pos: float) -> bool:
	var was_in := _in_lot(v)
	var keep: float = float(v["pos"])
	v["pos"] = new_pos
	var inside := _in_lot(v)
	v["pos"] = keep
	return inside and not was_in


## True when a spot is in front of you, within 60 m: where people would pop into view. New passers-by are never placed there.
func _ahead_of_you(xz: Vector2) -> bool:
	if player == null:
		return false
	var here := _flat(player.global_position)
	var to := xz - here
	if to.length() > 60.0:
		return false
	var b: Basis = player.global_transform.basis
	var fwd := -Vector2(b.z.x, b.z.z)
	if fwd.length() < 0.001:
		return false
	return to.normalized().dot(fwd.normalized()) > 0.34


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _world_xz(v: Dictionary) -> Vector2:
	var fixed := City.line_of(1 - int(v["axis"]), int(v["line"]))
	var along := float(v["pos"])
	var off := _lane_off(v)
	if int(v["axis"]) == 0:
		return Vector2(along, fixed + off)
	return Vector2(fixed - off, along)


func _step(v: Dictionary, delta: float, users: Array) -> void:
	var p := float(City.PITCH)
	var old: float = float(v["pos"])
	var dir: float = float(v["dir"])
	var speed := _drive(v, delta, users)
	var new_pos: float = old + dir * speed * delta
	var lim: float = float(City.LIMIT) * p
	if absf(new_pos) > lim:
		v["dir"] = -dir
		_set_lane(v)
		new_pos = clampf(new_pos, -lim, lim)
	elif _would_enter_town(v, new_pos):
		# The street ends at the old town: turn round at its edge (0.9.39)
		v["dir"] = -dir
		_set_lane(v)
		return
	# Did we pass a cross street this frame?
	var cross := -999
	var ax := int(v["axis"])
	if dir > 0.0:
		var k := City.first_line_after(ax, old)
		if City.line_of(ax, k) <= new_pos:
			cross = k
	else:
		var k2 := City.cell_of(ax, old)
		if City.line_of(ax, k2) >= new_pos:
			cross = k2
	v["pos"] = new_pos
	if cross == -999 or absi(cross) > City.LIMIT - 1:
		return
	var chance := PERSON_TURN_CHANCE if String(v["kind"]) == "person" else TURN_CHANCE
	if _rng.randf() >= chance:
		return
	var axis := int(v["axis"])
	var new_axis := 1 - axis
	# Never onto the tram avenue, which runs along x at z = AVENUE_Z
	if new_axis == 0 and cross == City.AVENUE_K:
		return
	var old_line := int(v["line"])
	v["axis"] = new_axis
	v["line"] = cross
	v["pos"] = City.line_of(new_axis, old_line)
	v["dir"] = 1.0 if _rng.randf() < 0.5 else -1.0
	_set_lane(v)


## The cars, bikes and motorcycles on the road, and the buses and trams, for giving way to.
## Each is {v, xz, h, speed, transit, moving}: its place and heading on the ground, and its speed.
func _road_users() -> Array:
	var users: Array = []
	for v in _vehicles:
		if String(v["kind"]) == "person":
			if String(v["state"]) == "cross":
				users.append({"v": v, "xz": _world_xz(v), "h": _heading(v), "speed": float(v["speed"]),
					"transit": false, "moving": true, "person": true})
			continue
		users.append({"v": v, "xz": _world_xz(v), "h": _heading(v), "speed": float(v["cur"]),
			"transit": false, "moving": true})
	if transit != null and transit.has_method("road_users"):
		users.append_array(transit.road_users())
	return users


## The direction a vehicle travels, as a unit vector on the ground (x, z).
func _heading(v: Dictionary) -> Vector2:
	var d := float(v["dir"])
	if int(v["axis"]) == 0:
		return Vector2(d, 0.0)
	return Vector2(0.0, d)


## The next cross street ahead of a vehicle: how far away it is, and its line number.
func _next_cross(v: Dictionary) -> Array:
	var ax := int(v["axis"])
	var pos := float(v["pos"])
	if float(v["dir"]) > 0.0:
		var k := City.first_line_after(ax, pos)
		return [City.line_of(ax, k) - pos, k]
	var k2 := City.cell_of(ax, pos)
	return [pos - City.line_of(ax, k2), k2]


## The place on the ground where a vehicle's street meets cross street `k`.
func _junction_point(v: Dictionary, k: int) -> Vector2:
	var fixed := City.line_of(1 - int(v["axis"]), int(v["line"]))
	var across := City.line_of(int(v["axis"]), k)
	if int(v["axis"]) == 0:
		return Vector2(across, fixed)
	return Vector2(fixed, across)


## How fast a vehicle goes this frame. People keep their own pace; a vehicle slows or pulls
## away gently towards the speed it wants.
func _drive(v: Dictionary, delta: float, users: Array) -> float:
	if String(v["kind"]) == "person":
		v["cur"] = float(v["speed"])
		return float(v["speed"])
	var want := _wanted_speed(v, users, delta)
	var cur := float(v["cur"])
	cur = move_toward(cur, want, (BRAKE if want < cur else ACCEL) * delta)
	v["cur"] = cur
	return cur


## The speed a vehicle wants: its own, unless it is behind another vehicle in its lane (it follows,
## and joins a queue), a bus or tram is in front of it on the same street (it follows), it has to give
## way at a junction, or the light is not green and it can stop for it.
func _wanted_speed(v: Dictionary, users: Array, delta: float) -> float:
	var here := _world_xz(v)
	var h := _heading(v)
	var right := Vector2(-h.y, h.x)
	var want := float(v["speed"])
	var boost := 0.0
	var junc: Array = _next_cross(v)
	var dj := float(junc[0])
	var k := int(junc[1])
	var at_junction := absi(k) <= City.LIMIT - 1 and dj > STOP_MIN and dj < STOP_LINE
	var at := _junction_point(v, k)
	var light := _light(v, k, City.signal_now())
	var give_way := false
	for u in users:
		if is_same(u["v"], v):
			continue
		var uxz: Vector2 = u["xz"]
		var uh: Vector2 = u["h"]
		var rel := uxz - here
		if absf(rel.x) > USER_FAR or absf(rel.y) > USER_FAR:
			continue
		var ahead := rel.dot(h)
		var beside := absf(rel.dot(right))
		var along := uh.dot(h)
		if bool(u.get("person", false)):
			# A person on the zebra, crossing the road this car is on: the car gives way
			if absf(along) < 0.7 and (uxz - at).length() < 9.0:
				give_way = true
			continue
		if along > 0.7:
			# The same street, the same way. A car or bike in front in the same lane is followed,
			# so a queue forms behind a red light instead of cars driving through each other.
			var us := float(u["speed"])
			if not bool(u["transit"]):
				# The fastest it can go and still stop short of the one in front (6 m, centre to centre)
				if ahead > 0.5 and ahead < FOLLOW_GAP and beside < 1.2:
					want = minf(want, us + sqrt(2.0 * BRAKE * maxf(0.0, ahead - 6.0)))
				continue
			# A bus or tram in front is followed, never overtaken
			if ahead > 0.0 and ahead < GAP_FOLLOW and beside < 2.5:
				want = minf(want, us + maxf(0.0, ahead - REST_GAP) * 0.6)
			elif ahead <= 0.0 and ahead > -12.0 and beside < 2.5:
				boost = maxf(boost, us + 2.0)
			continue
		if along < -0.7 or not at_junction:
			continue
		# A cross street: give way to a bus or tram coming to the junction, and to traffic from the right
		var to_junction := uxz - at
		if to_junction.dot(uh) >= 0.0:
			continue
		if light >= 0 and not bool(u["transit"]):
			# At a lit junction the lights say who goes, so the right-hand rule does not apply;
			# a vehicle already in the junction still gives way
			if to_junction.length() < LIT_CLEAR:
				give_way = true
			continue
		var look := LOOK_TRANSIT if bool(u["transit"]) else LOOK
		if to_junction.length() > look:
			continue
		if bool(u["transit"]):
			if bool(u["moving"]):
				give_way = true
		elif uh.dot(right) < 0.0:
			give_way = true
	want = maxf(want, boost)
	if give_way and at_junction:
		v["wait"] = float(v["wait"]) + delta
		if float(v["wait"]) < GIVE_UP:
			want = 0.0
	else:
		v["wait"] = 0.0
	# Amber or red: stop short of the zebra if the car can stop in time; if it cannot, it goes on
	if light > City.GREEN and dj <= SIGNAL_SEE:
		var stop_d := float(v["cur"]) * float(v["cur"]) / (2.0 * BRAKE)
		if stop_d < dj - LIGHT_STOP:
			want = 0.0
	return want


## A person walking the pavements. At a junction they turn right round the corner, or cross the
## road on the zebra: they stop at the kerb, wait for the light to turn red for the road they cross,
## and then walk across once no traffic is still coming.
## Where there is no zebra they always turn. People never turn left, so they never walk into the road.
func _step_person(v: Dictionary, delta: float, users: Array) -> void:
	var p := float(City.PITCH)
	var dir := float(v["dir"])
	if _is_kid(v) and String(v["state"]) != "walk":
		_step_kid(v, delta)
		# No playground near: the child walks the pavement like a passer-by (0.9.56), so never goes out of sight
		if String(v["state"]) != "idle":
			return
		v["state"] = "walk"
	var mode := String(v["state"])
	if mode == "to_door" or mode == "step_in" or mode == "inside" or mode == "step_out":
		_step_visit(v, delta)
		return
	if _is_seat(v):
		_step_seat(v, delta)
		return
	if String(v["state"]) == "walk":
		# Now and then a passer-by goes in at a door on their side of the street, or sits on a bench
		if _rng.randf() < VISIT_CHANCE * _busyness() * delta and _start_visit(v):
			return
		if _rng.randf() < SEAT_CHANCE * _busyness() * delta and _start_seat(v):
			return
		var junc: Array = _next_cross(v)
		var nk := int(junc[1])
		if float(junc[0]) <= CORNER and absi(nk) <= City.LIMIT:
			if not _crossable_here(v, nk) or _rng.randf() < PERSON_TURN_CHANCE:
				_turn_right(v, nk)
				return
			v["cross"] = nk
			v["state"] = "approach"
	var state := String(v["state"])
	if state == "approach":
		var gap := (City.line_of(int(v["axis"]), int(v["cross"])) - float(v["pos"])) * dir - KERB
		if gap > 0.0:
			v["pos"] = float(v["pos"]) + dir * minf(float(v["speed"]) * delta, gap)
			return
		v["state"] = "wait"
		v["wait_t"] = 0.0
		state = "wait"
	if state == "wait":
		v["wait_t"] = float(v["wait_t"]) + delta
		if _may_step_out(v, int(v["cross"]), users):
			v["state"] = "cross"
		return
	if state == "cross":
		v["pos"] = float(v["pos"]) + dir * CROSS_SPEED * delta
		if (float(v["pos"]) - City.line_of(int(v["axis"]), int(v["cross"]))) * dir >= KERB:
			v["state"] = "walk"
		return
	# Walking along the pavement
	_drift(v, delta)
	if _walking_away_far(v):
		_turn_person(v)
		return
	var lim := float(City.LIMIT) * p
	var new_pos := float(v["pos"]) + dir * float(v["speed"]) * delta
	if absf(new_pos) > lim:
		_turn_person(v)
		new_pos = clampf(new_pos, -lim, lim)
	elif _would_enter_town(v, new_pos):
		# A dead end at the old town: a passer-by turns round at its edge (0.9.39)
		_turn_person(v)
		return
	elif _would_enter_lot(v, new_pos):
		# A dead end at a car park beside the bridge: the pavement runs into the parked cars, so turn round at its edge
		_turn_person(v)
		return
	v["pos"] = new_pos


## One step of a person in the physics step (0.9.62). The step is taken as before, then refused if the new spot is in
## solid scenery: the person goes back to where they were, and turns round or goes back onto the pavement.
func _walk_person(v: Dictionary, delta: float, users: Array, space: PhysicsDirectSpaceState3D) -> void:
	if float(v.get("hold", 0.0)) > 0.0:
		v["hold"] = float(v["hold"]) - delta
		v["still"] = true
		return
	v["still"] = false
	if _unchecked(v):
		# Seated, or at a doorway: the body is set by its own code, so it simply faces the way it is set to
		v["yaw"] = _target_yaw(v)
		_step_person(v, delta, users)
		return
	# They turn to face the way they go before they walk on, so nobody walks sideways or backwards (_turning)
	if _turning(v, delta):
		v["still"] = true
		return
	_sidestep(v, delta)
	var before: Dictionary = v.duplicate()
	var start_xz := _ground_xz(v)
	var from: Vector3 = _person_feet(before)
	_step_person(v, delta, users)
	if _unchecked(v):
		return
	if Obstacles.refuses(space, from, _person_feet(v), _skip):
		v.assign(before)
		v["stuck"] = int(v.get("stuck", 0)) + 1
		if int(v["stuck"]) >= STUCK_STEPS:
			# Walled in (QA round 7): wait a moment, then walk back the way they came. No respawn, so nobody pops in or out.
			v["stuck"] = 0
			v["hold"] = randf_range(2.0, 3.5)
			_turn_person(v)
			return
		_blocked(v)
		return
	if _crowded(v, _ground_xz(v), start_xz):
		# Someone is in the way: this step is kept back and they pass on one side instead. There is no timed stop,
		# so nobody stands still with their legs going (see the audit, round 40).
		v.assign(before)
		v["still"] = true
		_sidestep(v, delta)
		return
	v["stuck"] = 0


## The body's yaw that faces the way a person is going.
func _target_yaw(v: Dictionary) -> float:
	var h := _facing(v)
	return atan2(-h.x, -h.y)


## Turns the body towards the way the person goes, at TURN_RATE. True while it is still well off that way: then
## the person turns on the spot and does not move (see _walk_person).
func _turning(v: Dictionary, delta: float) -> bool:
	var want := _target_yaw(v)
	var yaw := float(v.get("yaw", want))
	var err := wrapf(want - yaw, -PI, PI)
	yaw += clampf(err, -TURN_RATE * delta, TURN_RATE * delta)
	v["yaw"] = yaw
	return absf(err) > TURN_TOLERANCE


## The direction across the pavement, in the ground plane: the way +off points.
func _lateral(v: Dictionary) -> Vector2:
	return Vector2(0.0, 1.0) if int(v["axis"]) == 0 else Vector2(-1.0, 0.0)


## Someone ahead of a passer-by within PASS_RANGE is passed on the side away from them: the lane moves across the
## pavement (PAVE_LO to PAVE_HI). With nobody in the way the lane eases back to the middle of the pavement.
func _sidestep(v: Dictionary, delta: float) -> void:
	var lane := float(v.get("lane", PAVEMENT))
	var here := _ground_xz(v)
	var ahead := _heading(v)
	var lat := _lateral(v)
	var push := 0.0
	var seen := false
	var k := _grid_key(here)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var cell := Vector2i(k.x + dx, k.y + dz)
			if not _grid.has(cell):
				continue
			for w in _grid[cell]:
				if is_same(w, v):
					continue
				var rel := _ground_xz(w) - here
				# Someone right on the spot (an exact overlap, which a dot product cannot place) is passed too
				if rel.length() > PASS_RANGE or (rel.length() > 0.05 and rel.dot(ahead) <= 0.0):
					continue
				seen = true
				var side := rel.dot(lat)
				if absf(side) < 0.05:
					# Dead level with them: the one with the smaller id goes to the +side, so two never pick the same side
					side = 1.0 if (v["node"] as Object).get_instance_id() < (w["node"] as Object).get_instance_id() else -1.0
				push -= signf(side)
	if seen:
		lane = clampf(lane + push * float(v["dir"]) * PASS_RATE * delta, PAVE_LO, PAVE_HI)
	else:
		lane = move_toward(lane, PAVEMENT, 0.4 * delta)
	v["lane"] = lane
	# The lateral move is made here too, not only by _drift inside the step: a step that is kept back (someone is close)
	# is undone by _walk_person, and this move must survive that, or two people on one spot never part.
	v["off"] = move_toward(float(v["off"]), float(v["dir"]) * lane, PASS_RATE * delta)


## The states where a person is placed against scenery on purpose: on a bench, at a doorway, and in a vehicle's seat.
func _unchecked(v: Dictionary) -> bool:
	var s := String(v["state"])
	return s == "to_seat" or s == "seated" or s == "from_seat" or s == "step_in" or s == "inside" or s == "step_out"


## Where a person's feet are on the ground: the same spot _place puts them, on the bridge's deck or the road where it is raised.
func _person_feet(v: Dictionary) -> Vector3:
	var xz := _ground_xz(v)
	var y := 0.12
	if int(v["axis"]) == 1 and not _is_seat(v):
		y += City.road_y(xz.y)
	return Vector3(xz.x, y, xz.y)


## A step into scenery was refused (0.9.62). A child picks another spot to run to in the playground. Anyone else
## gives up the errand they were on and turns round to walk back the way they came.
func _blocked(v: Dictionary) -> void:
	if String(v["state"]) == "play":
		v["play_to"] = _in_rect(v["rect"])
		return
	if String(v["state"]) == "to_door":
		v["door"] = {}
	v["state"] = "walk"
	_turn_person(v)


## A passer-by walking away from you, once PERSON_TURN metres off, turns round, so nobody walks out of sight (0.9.59).
## Only along the street they are on: someone across the road is not moving away from you along it.
func _walking_away_far(v: Dictionary) -> bool:
	if player == null:
		return false
	var here := _flat(player.global_position)
	var at := _world_xz(v)
	if at.distance_to(here) < PERSON_TURN:
		return false
	var along := at.x - here.x if int(v["axis"]) == 0 else at.y - here.y
	return along * float(v["dir"]) > 0.0


## A passer-by turns round on the pavement (0.9.59). They keep their side of the road for now and walk over to the side
## they now keep to (_drift), so they never jump across the road.
func _turn_person(v: Dictionary) -> void:
	v["dir"] = -float(v["dir"])


## A turned-round passer-by drifts across the pavement to the side they now keep to, PERSON_DRIFT metres a second (0.9.59).
func _drift(v: Dictionary, delta: float) -> void:
	var goal := float(v["dir"]) * float(v.get("lane", PAVEMENT))
	v["off"] = move_toward(float(v["off"]), goal, PERSON_DRIFT * delta)


## Where a passer-by is on the ground: on a bench errand, a child in their playground, or on the pavement.
func _ground_xz(v: Dictionary) -> Vector2:
	if _is_seat(v):
		return _seat_xz(v)
	if _is_kid(v) and String(v["state"]) == "play":
		return v["play_xz"]
	return _world_xz(v)


## Which way a passer-by faces: a child, towards where they are running; otherwise as they walk.
func _facing(v: Dictionary) -> Vector2:
	if _is_seat(v):
		return _seat_heading(v)
	if String(v["state"]) == "step_in" or String(v["state"]) == "step_out":
		var goal := float(v["door"]["lat"]) if String(v["state"]) == "step_in" else float(v["home_off"])
		return _lateral(v) * signf(goal - float(v["off"]))
	if _is_kid(v) and String(v["state"]) == "play":
		var d: Vector2 = v["play_to"] - v["play_xz"]
		return d.normalized() if d.length() > 0.01 else Vector2(0.0, -1.0)
	return _heading(v)


func _is_kid(v: Dictionary) -> bool:
	return bool(v.get("kid", false))


## A child picks a playground near the player to play in, from those loaded. With none near, the child
## waits out of sight until one is.
func _kid_assign(v: Dictionary) -> void:
	v["state"] = "idle"
	if city == null or player == null:
		return
	var here := _flat(player.global_position)
	var near: Array = []
	for r in city.loaded_playgrounds():
		var rect: Rect2 = r
		if rect.get_center().distance_to(here) < FAR_DISTANCE:
			near.append(rect)
	if near.is_empty():
		return
	var pick: Rect2 = near[_rng.randi() % near.size()]
	v["rect"] = pick
	v["play_xz"] = _in_rect(pick)
	v["play_to"] = _in_rect(pick)
	v["play_wait"] = 0.0
	v["state"] = "play"


## Whether a child's playground is still loaded, and near the player.
func _kid_ok(v: Dictionary) -> bool:
	var rect: Rect2 = v["rect"]
	if city == null or not city.loaded_playgrounds().has(rect):
		return false
	return player == null or rect.get_center().distance_to(_flat(player.global_position)) < FAR_DISTANCE


## A spot on the ground in a playground, a little in from its edges.
func _in_rect(rect: Rect2) -> Vector2:
	return Vector2(rect.position.x + 0.8 + _rng.randf() * (rect.size.x - 1.6),
		rect.position.y + 0.8 + _rng.randf() * (rect.size.y - 1.6))


## A child plays in their playground: running about, and now and then standing still for a moment.
## A child whose playground is gone, or too far off, goes to another near the player.
func _step_kid(v: Dictionary, delta: float) -> void:
	if String(v["state"]) != "play" or not _kid_ok(v):
		_kid_assign(v)
		return
	var wait := float(v["play_wait"])
	if wait > 0.0:
		v["play_wait"] = wait - delta
		return
	var cur: Vector2 = v["play_xz"]
	var to: Vector2 = v["play_to"]
	var step := KID_SPEED * delta
	if cur.distance_to(to) <= step:
		v["play_xz"] = to
		if _rng.randf() < KID_PAUSE:
			v["play_wait"] = _rng.randf_range(1.5, 4.0)
		v["play_to"] = _in_rect(v["rect"])
		return
	v["play_xz"] = cur + (to - cur).normalized() * step


## The doors of the city, grouped by the street each one opens onto and the side of that street.
## A door's front stands on the pavement's edge, so its offset from the street's centre line is
## where a visitor steps to. Rebuilt every DOOR_REFRESH seconds.
func _rebuild_doors() -> void:
	_doors.clear()
	if city == null:
		return
	for d in city.loaded_doors():
		var axis := int(d.get("street", -1))
		if axis < 0:
			continue
		var fp: Vector3 = d["front"]
		if axis == 0:
			var line_z := _nearest_line(1, fp.z)
			var lat_z := fp.z - City.line_of(1, line_z)
			_add_door(Vector3i(0, line_z, 1 if lat_z > 0.0 else -1), fp.x, lat_z, fp)
		else:
			var line_x := _nearest_line(0, fp.x)
			var lat_x := City.line_of(0, line_x) - fp.x      # along a street that runs along z, x = line - off
			_add_door(Vector3i(1, line_x, 1 if lat_x > 0.0 else -1), fp.z, lat_x, fp)


## The street index on axis `d` whose line is nearest to `pos`.
func _nearest_line(d: int, pos: float) -> int:
	var k := City.cell_of(d, pos)
	if pos - City.line_of(d, k) <= City.line_of(d, k + 1) - pos:
		return k
	return k + 1


func _add_door(key: Vector3i, along: float, lat: float, front: Vector3) -> void:
	if not _doors.has(key):
		_doors[key] = []
	_doors[key].append({"along": along, "lat": lat, "front": front})


## A passer-by walking past a door on their side of the street may go in. This picks one in the same
## block, a few metres ahead or behind, and turns them to walk to it. False when there is none.
## How busy the town is by the clock (0.9.85): the commute and the evening bring more people into the shops and onto the
## benches, the middle of the day is normal, and at night few are out. Scales VISIT_CHANCE and SEAT_CHANCE.
func _busyness() -> float:
	var h := float(Progress.clock_hour)
	if h < 7.0 or h >= 22.0:
		return 0.1
	if h < 9.0 or (h >= 17.0 and h < 20.0):
		return 1.5
	if h >= 20.0:
		return 0.5
	return 1.0


func _start_visit(v: Dictionary) -> bool:
	var side := 1 if float(v["off"]) > 0.0 else -1
	var key := Vector3i(int(v["axis"]), int(v["line"]), side)
	if not _doors.has(key):
		return false
	var pos := float(v["pos"])
	var block := City.cell_of(int(v["axis"]), pos)
	var options: Array = []
	for d in _doors[key]:
		var along := float(d["along"])
		if absf(along - pos) <= DOOR_SEEK and City.cell_of(int(v["axis"]), along) == block:
			options.append(d)
	if options.is_empty():
		return false
	var door: Dictionary = options[_rng.randi() % options.size()]
	v["door"] = door
	v["home_off"] = v["off"]
	v["dir"] = 1.0 if float(door["along"]) > pos else -1.0
	v["state"] = "to_door"
	return true


## One step of a visit: walk along to the door, step off the pavement to its front, wait there for a few
## seconds in view, then step back onto the pavement and carry on. Nobody goes out of sight (0.9.56).
func _step_visit(v: Dictionary, delta: float) -> void:
	var door: Dictionary = v["door"]
	var state := String(v["state"])
	if state == "to_door":
		var along := float(door["along"])
		var pos := float(v["pos"])
		var step := float(v["speed"]) * delta
		if absf(along - pos) <= step:
			v["pos"] = along
			v["state"] = "step_in"
		else:
			v["pos"] = pos + signf(along - pos) * step
		return
	if state == "step_in" or state == "step_out":
		var goal := float(door["lat"]) if state == "step_in" else float(v["home_off"])
		var off := float(v["off"])
		var move := STEP_SPEED * delta
		if absf(goal - off) <= move:
			v["off"] = goal
			if state == "step_in":
				v["state"] = "inside"
				v["hide_t"] = _rng.randf_range(INSIDE_MIN, INSIDE_MAX)
			else:
				v["state"] = "walk"
				v["door"] = {}
		else:
			v["off"] = off + signf(goal - off) * move
		return
	# At the door front, waiting, until the time is up
	v["hide_t"] = float(v["hide_t"]) - delta
	if float(v["hide_t"]) <= 0.0:
		v["state"] = "step_out"


## A passer-by walking past a park may sit on a bench there, if one is free, on their side of the
## street and in the same block, so the walk to it never crosses the road. False when there is none.
func _start_seat(v: Dictionary) -> bool:
	if city == null:
		return false
	var here := _world_xz(v)
	var side := 1.0 if float(v["off"]) > 0.0 else -1.0
	var axis := int(v["axis"])
	var line := City.line_of(1 - axis, int(v["line"]))
	var pos := float(v["pos"])
	var best: Dictionary = {}
	var best_d := SEAT_NEAR
	for s in city.loaded_seats():
		if bool(s["taken"]):
			continue
		var sp: Vector3 = s["pos"]
		var d := here.distance_to(Vector2(sp.x, sp.z))
		if d >= best_d:
			continue
		# A street that runs along x has its pavements at z = line + off; one along z, at x = line - off
		var across: float = (sp.z - line) if axis == 0 else (line - sp.x)
		var along: float = sp.x if axis == 0 else sp.z
		if signf(across) != side or City.cell_of(axis, along) != City.cell_of(axis, pos):
			continue
		best = s
		best_d = d
	if best.is_empty():
		return false
	best["taken"] = true
	v["seat"] = best
	v["seat_p"] = 0.0
	v["seat_len"] = maxf(0.1, best_d)
	v["state"] = "to_seat"
	return true


## Sitting down: walk onto the lawn to the bench, sit for a while, then walk back to the pavement.
## The person's place on the pavement is not moved while they are away, so they return to it.
func _step_seat(v: Dictionary, delta: float) -> void:
	var state := String(v["state"])
	var node: Object = v["node"]
	var step := SEAT_WALK * delta / float(v["seat_len"])
	if state == "to_seat":
		v["seat_p"] = float(v["seat_p"]) + step
		if float(v["seat_p"]) >= 1.0:
			v["state"] = "seated"
			v["seat_t"] = _rng.randf_range(SEAT_MIN, SEAT_MAX)
			node.call("sit", true)
		return
	if state == "seated":
		v["seat_t"] = float(v["seat_t"]) - delta
		if float(v["seat_t"]) <= 0.0:
			v["state"] = "from_seat"
			v["seat_p"] = 0.0
			node.call("sit", false)
		return
	v["seat_p"] = float(v["seat_p"]) + step
	if float(v["seat_p"]) >= 1.0:
		_release_seat(v)
		v["state"] = "walk"


## 1 when x is across a street that crosses the river (within the width of its bridge deck), else 0.
static func _on_bridge(x: float) -> float:
	for k in range(-City.LIMIT, City.LIMIT + 1):
		if absf(x - City.line_x(k)) <= City.ROAD * 0.5 + City.WALK:
			return 1.0
	return 0.0


func _is_seat(v: Dictionary) -> bool:
	var s := String(v["state"])
	return s == "to_seat" or s == "seated" or s == "from_seat"


## Where a passer-by on a bench errand is on the ground: between the pavement and the bench while
## walking, and at the bench while sitting.
func _seat_xz(v: Dictionary) -> Vector2:
	var pave := _world_xz(v)
	var sp: Vector3 = (v["seat"])["pos"]
	var at := Vector2(sp.x, sp.z)
	var k := clampf(float(v["seat_p"]), 0.0, 1.0)
	var state := String(v["state"])
	if state == "to_seat":
		return pave.lerp(at, k)
	if state == "from_seat":
		return at.lerp(pave, k)
	return at


## Which way a passer-by on a bench errand faces: down the lawn, away from the street, while sitting
## (the bench's backrest is behind them), and towards the bench or the pavement while walking.
func _seat_heading(v: Dictionary) -> Vector2:
	var state := String(v["state"])
	if state == "seated":
		# The way the bench faces (see City._bench), so the sitter faces the lawn or the path
		return (v["seat"])["face"]
	var pave := _world_xz(v)
	var sp: Vector3 = (v["seat"])["pos"]
	var at := Vector2(sp.x, sp.z)
	var to := at - pave if state == "to_seat" else pave - at
	return to.normalized() if to.length() > 0.01 else Vector2(0.0, -1.0)


## Frees the bench a passer-by was using, if they had one.
func _release_seat(v: Dictionary) -> void:
	if v.has("seat"):
		var seat: Dictionary = v["seat"]
		seat["taken"] = false
		v.erase("seat")
	# Someone moved on from the bench (even if they were put somewhere else): they stand up
	if String(v["state"]) == "seated":
		var node: Object = v["node"]
		node.call("sit", false)


## Whether the junction `k` ahead of this person is one they may cross on a zebra.
func _crossable_here(v: Dictionary, k: int) -> bool:
	if int(v["axis"]) == 0:
		return City.crossable(k, int(v["line"]))
	# Walking a cross street, the road they would cross is the row at k. The tram avenue has no
	# zebra, so people turn at that junction instead of crossing the rails.
	if k == City.AVENUE_K:
		return false
	return City.crossable(int(v["line"]), k)


## Turns a person right, round the corner onto the cross street, where their pavement carries on.
## The corner is where they already stand, so they do not jump.
func _turn_right(v: Dictionary, k: int) -> void:
	var h := _heading(v)
	var r := Vector2(-h.y, h.x)
	var here := _world_xz(v)
	var new_axis := 1 - int(v["axis"])
	var new_dir := r.y if new_axis == 1 else r.x
	v["axis"] = new_axis
	v["dir"] = 1.0 if new_dir > 0.0 else -1.0
	v["line"] = k
	v["pos"] = here.y if new_axis == 1 else here.x
	v["off"] = float(v["dir"]) * float(v.get("lane", PAVEMENT))
	v["state"] = "walk"


## Whether a person at the kerb may step out at junction `k`: the road they cross must be on red,
## with enough of the red left to get across, and the crossing must be clear of traffic still coming.
func _may_step_out(v: Dictionary, k: int, users: Array) -> bool:
	var idx := _junction_idx(v, k)
	var crossed := 1 - int(v["axis"])
	var now := City.signal_now()
	if City.signal_state(idx.x, idx.y, crossed, now) != City.RED:
		return false
	if City.red_left(idx.x, idx.y, crossed, now) < CROSS_TIME:
		return false
	return _crossing_clear(v, k, users)


## True when no vehicle is in the junction the person must cross, and none is still coming to it.
## A vehicle stopped at its stop line does not count: it is waiting for the light. The traffic that
## runs along the person's own street does not cross their path, so it does not count either.
func _crossing_clear(v: Dictionary, k: int, users: Array) -> bool:
	var at := _junction_point(v, k)
	var h := _heading(v)
	for u in users:
		if bool(u.get("person", false)):
			continue
		var uh: Vector2 = u["h"]
		if absf(uh.dot(h)) > 0.7:
			continue
		var to_j: Vector2 = u["xz"] - at
		var d := to_j.length()
		var moving := float(u["speed"]) > 1.0
		if d < CLEAR_STILL:
			return false
		if moving and d < CLEAR_NEAR:
			return false
		if moving and to_j.dot(uh) < 0.0 and d < CLEAR_FAR:
			return false
	return true


## The grid junction where a vehicle's or person's street meets cross street `k`, as (x index, z index).
func _junction_idx(v: Dictionary, k: int) -> Vector2i:
	if int(v["axis"]) == 0:
		return Vector2i(k, int(v["line"]))
	return Vector2i(int(v["line"]), k)


## The light a vehicle meets at junction `k`: -1 where the junction has none, otherwise its state.
func _light(v: Dictionary, k: int, now: float) -> int:
	var idx := _junction_idx(v, k)
	if not City.crossable(idx.x, idx.y):
		return -1
	return City.signal_state(idx.x, idx.y, int(v["axis"]), now)


func _place(v: Dictionary) -> void:
	var node: Node3D = v["node"]
	var talking: bool = String(v["kind"]) == "person" and bool(node.get("talking"))
	var xz := _ground_xz(v)
	# A passer-by is never moved to another street and never hidden for being in the old town or far off. Walking
	# on, they can be followed for as long as you like (0.9.56). Only vehicles are moved on, as before.
	if not talking and not _is_kid(v) and String(v["kind"]) != "person":
		if _in_town(v):
			node.visible = false
			_respawn(v)
			return
		if player != null and xz.distance_to(_flat(player.global_position)) > FAR_DISTANCE:
			_respawn(v)
			xz = _world_xz(v)
	# Height: the road, or the bridge deck over the river; people are on the kerb
	# A seated passer-by is at the bench's height, which is the model's own (sit pose), so the root is at 0
	var seated := String(v["state"]) == "seated"
	var base := 0.12 if String(v["kind"]) == "person" else 0.06
	var y := 0.0 if seated else base
	if not _is_seat(v):
		# The bridge decks are drawn on every street that crosses the river, so a passer-by on one is raised to it
		# whichever way they walk. Before, only people walking along z were raised, and the rest sank into the ramps.
		y += City.road_y(xz.y) * _on_bridge(xz.x)
	node.position = Vector3(xz.x, y, xz.y)
	if String(v["kind"]) == "person":
		var kid_pause := _is_kid(v) and float(v.get("play_wait", 0.0)) > 0.0
		node.set("waiting", String(v["state"]) == "wait" or seated or kid_pause or bool(v.get("still", false)))
	if talking:
		return      # turning to face you is done by the person (city_person.gd)
	var d := float(v["dir"])
	if String(v["kind"]) == "person":
		# A person's model faces -z (as city_person.gd's face() assumes), so it is turned to
		# face the way it walks. Before, people were turned 90 degrees and walked sideways.
		node.rotation.y = float(v.get("yaw", 0.0))
	elif int(v["axis"]) == 0:
		node.rotation.y = 0.0 if d > 0.0 else PI
	else:
		node.rotation.y = -PI * 0.5 if d > 0.0 else PI * 0.5
	# A passer-by is never hidden (0.9.59): they turn round before they can walk out of sight (_walking_away_far), and the
	# camera's far plane is the only edge there is. Vehicles are still hidden beyond SEE_DISTANCE.
	if String(v["kind"]) == "person":
		node.visible = true
	else:
		node.visible = player == null or node.global_position.distance_to(player.global_position) < SEE_DISTANCE
