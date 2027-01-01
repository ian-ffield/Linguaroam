# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Builds the town from data/<lang>/world.json using simple shapes, so the
## download stays tiny and runs on phones. Swedish small-town style: falu-red
## wooden houses with white corners, a square (torget) with a fountain, a train
## station, allotment gardens, a park with a dance pavilion and a harbour.
extends Node3D
const Fonts := preload("res://scripts/core/fonts.gd")

const Mat := preload("res://scripts/world/materials.gd")
const Geo := preload("res://scripts/world/geo.gd")
const CarModel := preload("res://scripts/world/car_model.gd")
const NpcScript := preload("res://scripts/world/npc.gd")
const Obstacles := preload("res://scripts/world/obstacles.gd")
const FindsData := preload("res://scripts/core/finds.gd")
const PlayerScript := preload("res://scripts/world/player.gd")
const PedestrianScript := preload("res://scripts/world/pedestrian.gd")
const BirdScript := preload("res://scripts/world/bird.gd")
const MeshBaker := preload("res://scripts/world/mesh_baker.gd")
const CityScript := preload("res://scripts/world/city.gd")
const Cottage := preload("res://scripts/world/cottage.gd")
const InteriorScript := preload("res://scripts/world/interior.gd")
const MetroScript := preload("res://scripts/world/metro.gd")
const TrafficScript := preload("res://scripts/world/traffic.gd")
const CityPersonScript := preload("res://scripts/world/city_person.gd")
const TransitScript := preload("res://scripts/world/transit.gd")
const CrossingTickScript := preload("res://scripts/world/crossing_tick.gd")

## What each town building offers inside (see scripts/world/interior.gd).
const TOWN_SERVICE := {"station": "ticket", "cafe": "cafe", "shop": "food", "salon": "salon",
	"library": "library", "testcenter": "testcenter", "gym": "gym", "terminal": "ticket",
	"sfi": "sfi", "shed": "shed", "pavilion": "none"}

## The people who serve you in shops that have nobody of their own.
const CLERK_ROLES := {"food": ["Shop assistant", "Butiksbiträde"], "cafe": ["Works at the café", "Kafébiträde"],
	"clothes": ["Shop assistant", "Butiksbiträde"], "furniture": ["Shop assistant", "Butiksbiträde"],
	"books": ["Shop assistant", "Butiksbiträde"], "flowers": ["Shop assistant", "Butiksbiträde"],
	"bike": ["Bicycle mechanic", "Cykelmekaniker"], "ticket": ["Ticket clerk", "Biljettförsäljare"],
	"salon": ["Hairdresser", "Frisör"], "pharmacy": ["Pharmacist", "Farmaceut"],
	"hospital": ["Nurse", "Sjuksköterska"], "restaurant": ["Cook", "Kock"]}
const CLERKS := [["Anna", "f"], ["Johan", "m"], ["Sara", "f"], ["Ali", "m"], ["Emma", "f"], ["Lars", "m"], ["Fatima", "f"], ["Oskar", "m"]]
const CLERK_SKINS := ["#F3CDB0", "#E8B58F", "#C68E5F", "#F0C4A4", "#8D5B3A"]
const CLERK_HAIR := ["#5B3A29", "#2A2A2A", "#C9A227", "#B5562B", "#8C8C8C"]

## Where the rooms of buildings are built: far away from the town and the city.
const INTERIOR_BASE := Vector3(2000, 0, 0)

## Walking routes for townspeople around the square and the station street.
const WALK_POINTS := {
	"a": Vector3(-7, 0, -13), "b": Vector3(7, 0, -13), "c": Vector3(7, 0, 3), "d": Vector3(4, 0, 13),
	"e": Vector3(0, 0, 19), "f": Vector3(-4, 0, 13), "g": Vector3(-7, 0, 3), "h": Vector3(-4.2, 0, -4),
	"i": Vector3(0, 0, 0.5), "j": Vector3(4.2, 0, -4), "k": Vector3(3, 0, 23), "l": Vector3(-3, 0, 23),
}
const WALK_LINKS := {
	"a": ["b", "g", "h"], "b": ["a", "c", "j"], "c": ["b", "d", "j"], "d": ["c", "e"],
	"e": ["d", "f", "k", "l"], "f": ["e", "g"], "g": ["f", "a", "h"], "h": ["a", "g", "i"],
	"i": ["h", "j"], "j": ["i", "b", "c"], "k": ["e"], "l": ["e"],
}
## The places the townspeople go on an errand (0.9.85): the front of each door they visit, and the benches in the square.
## Each hangs off the nearest square point (the last value). The stops are dead ends: only errands go to them.
const ROUTINE_STOPS := {
	"door_station": [Vector3(0, 0, 25.3), "k"], "door_cafe": [Vector3(-5.3, 0, -21.5), "a"],
	"door_shop": [Vector3(14.8, 0, -13.0), "b"], "door_testcenter": [Vector3(8.5, 0, -18.8), "b"],
	"door_library": [Vector3(15.0, 0, 9.8), "c"], "door_sfi": [Vector3(-7.8, 0, 21.0), "l"],
	"door_salon": [Vector3(-23.5, 0, 10.3), "g"],
	"bench_north": [Vector3(-10.5, 0, -11.0), "a"], "bench_west": [Vector3(-10.5, 0, -2.0), "g"], "bench_east": [Vector3(10.5, 0, -2.0), "c"],
}
const TOWNSFOLK_COLORS := ["#5DADE2", "#E58FA0", "#8FC28A", "#F0A04B", "#E8C66A", "#C77DDB", "#D9534F", "#3D5A80"]

signal district_changed(district: Dictionary)
signal area_entered(district: Dictionary)     # for "you are entering ..." messages

const HINT_LAYER := 2       # invisible boxes on signs, used for the English hover hints

const HOUSE_COLORS := {
	"red": Color("#9B2D20"), "yellow": Color("#E8C468"), "white": Color("#F2EFE6"), "pavilion": Color("#F2EFE6"),
}
const TRIM := Color("#FAFAF5")
const ROOF := Color("#3B3B44")

var player: PlayerScript
var camera: Camera3D
var npcs: Dictionary = {}       # id -> npc node
var students: Array = []        # the students on the campus, who can be talked to (city_person.gd, make_student)
var current_district: Dictionary = {}
var sun: DirectionalLight3D
var env: Environment
var _lamps: Array = []
var _music: AudioStreamPlayer
var _missing_music_logged := {}
const CITY_MUSIC := "stad"     # the one playlist for the whole city (0.9.48: no music per district)
var _music_base := ""          # the playlist now playing ("" until the first song starts)
var _music_next := {}          # playlist key -> index of the next song to play
var _cam_yaw := 0.0
var _ferry: Node3D
var _ferry_root: Node3D
var _ferry_dir := 1.0           # +1 sails east, -1 sails west
var _room_depth := 8.0          # the room you are in (for walking out through the doorway)
var _room_width := 10.0
var _cloud_level := 0.0         # 0 = sun, 0.5 = clouds, 1 = thick cloud (eased over time)
var _rain_level := 0.0          # 0 = no rain, 1 = full rain (eased over time)
var _snow_level := 0.0          # 0 = no snow, 1 = full snow (eased over time)
var _firm_ground := Vector3.ZERO  # where you last stood on solid ground (see _process)
var waypoint := Vector2.ZERO       # a point you set on the map (x and z), shown on both maps
var has_waypoint := false


## Sets the waypoint at a point on the ground (x, z).
func set_waypoint(p: Vector2) -> void:
	waypoint = p
	has_waypoint = true


func clear_waypoint() -> void:
	has_waypoint = false


## How far the waypoint is from you, in metres (on the ground).
func waypoint_distance() -> float:
	if not has_waypoint or player == null:
		return 0.0
	return Vector2(player.position.x, player.position.z).distance_to(waypoint)
var _birds: Array = []              # birds waiting to be given the player (see _process)
var _inside_things: Array = []      # things to use in the room you are in (world coordinates; see interior.gd)
var _inside_jobs: Array = []        # the jobs of a work shift in that room
var _inside_service := ""           # what that room offers
var _inside_kind := ""              # the kind of room you are in ("bakery", "shop", ...), or "" (0.9.37)
var _inside_metro := -1             # the tunnelbana station you are in (its index in metro.gd), or -1
var _prompt: Label3D = null         # the "press E" prompt above the thing you are next to
var transit = null                  # boarding the buses and trams (scripts/world/transit.gd)
var traffic = null                  # the cars and buses (scripts/world/traffic.gd)
var crossing_tick = null            # the ticking at the walk lights (scripts/world/crossing_tick.gd)
var _t := 0.0
var _label_font: Font
var _canopies: Array = []
var _music_fading := false
var _bush_xforms: Array = []
var _bush_colors: Array = []
var _leaf_xforms: Array = []     # the crowns of the town's trees: one shared mesh (see _birch)
var _leaf_colors: Array = []
var cam_distance := 7.5
var talk_target: Node3D = null
var _tags_for: Node = null      # whom the name tags were last set for (see _sync_name_tags)
var _tags_set := false
const CAM_INDOOR_MIN := 0.9       # the closest the camera comes to you indoors (see _room_reach)
const NAME_TAG_RANGE := 14.0      # a name further off than this is not shown (see _layout_name_tags)
var _last_announced := ""
var _announce_cooldown := {}
var _window_mat := StandardMaterial3D.new()
var city: CityScript
var _town_doors: Array = []      # doors of the hand-built town
var _inside_npc: Node3D = null    # the person who works in the room you are in
var _inside: Node3D = null       # the room you are in, if any
var _exit_local := Vector3.ZERO  # where the way out is, in room coordinates
var _return_pos := Vector3.ZERO  # the doorstep you came in by
var _moved_npcs: Array = []      # [node, home position] of people who came into a room with you
var _snap_camera := false        # move the camera at once (after entering or leaving)
var _cull_npcs := false          # Low quality: people far away stop being drawn and updated
var _cull_t := 0.0
var _city_detail := -1            # the detail level the city was last built at (see apply_quality)
# Things out in the city that E uses on foot: drinking fountains and public toilets
# (see _build_street_things and nearest_street_thing)
var street_things: Array = []
# The garden vegetables you can click to pick (0.9.44): each record has key, pos and k (its index in the
# crop MultiMesh; the leaf above it is k + 1). _crop_xf holds the resting transforms.
var _crops: Array = []
var _crop_xf: Array = []
var _crop_mm: MultiMeshInstance3D
const CROP_TOP := 0.5          # the height the click ray is checked at, just above the soil
## Public toilets (WC) by the kerb, near each tunnelbana station and in Centrum (0.9.29: seven). Each has a
## drinking fountain beside it (0.9.30: the fountains now stand only here, for simplicity). Spots are
## (street index i, street index j, side +1 east or -1 west), see city.gd kerb_spot.
const TOILET_SPOTS := [Vector3i(1, 2, 1), Vector3i(3, 2, 1), Vector3i(-3, 2, 1), Vector3i(0, -3, 1),
	Vector3i(0, 5, 1), Vector3i(-3, -3, 1), Vector3i(-3, 0, 1),
	Vector3i(1, 2, -1)]   # 0.9.39: by the Centrum (block 1, 2), on the west pavement, clear of the bus shelter
## How far the fountain stands along the pavement from its WC, so the two never overlap. It stands behind the WC, so the
## WC door has the walkway in front of it (0.9.95: it was 2.7 m in front of the door, on the kerb side).
const FOUNTAIN_OFFSET_Z := -2.4
## The WC stands against the house line, this far from the street's centre (the pavement runs from 5 to 8 m), not on the
## kerb (0.9.95: it stood at 5.55 m, on the kerb, with its door facing the road).
const WC_SET_BACK := 7.2
## and it stands this far along the block from the block's middle, where the street lamp of the pavement stands (city.gd _street_lamp)
const WC_ALONG := 9.0


## Flat walkway surfaces recorded by _box_in: {rect: footprint on the ground (x, z), top: height}.
var _walk_tops: Array = []
const WALK_TOP_MAX := 0.2


## The height of the walkway under the point (x, z): the highest recorded surface whose footprint holds it, or 0
## on the grass. A person or a street prop stands at this height, so its base is not buried (class 6).
func ground_height(p: Vector2) -> float:
	var h := 0.0
	for s in _walk_tops:
		if s["rect"].has_point(p) and float(s["top"]) > h:
			h = float(s["top"])
	return h


## The point p0 moved to the ground height under it, keeping its x and z.
func _on_ground(p0: Vector3) -> Vector3:
	return Vector3(p0.x, ground_height(Vector2(p0.x, p0.z)), p0.z)


func build(world: Dictionary) -> void:
	_label_font = Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf")
	_build_environment()
	_build_ground()
	Log.info("Building streets and hedges...")
	_build_streets()
	_build_hedges()
	var bush := SphereMesh.new()
	bush.radius = 0.85
	bush.height = 1.6
	bush.radial_segments = 12
	bush.rings = 6
	_multimesh(bush, _bush_xforms, _bush_colors, true)
	Log.info("Building %d buildings..." % world.get("buildings", []).size())
	for b in world.get("buildings", []):
		if b.color == "pavilion":
			_build_pavilion(b)
		else:
			_build_house(b)
	for s in world.get("street_signs", []):
		_street_sign(s.text, Vector3(s.pos[0], 0, s.pos[1]), float(s.rot), s.get("text_en", ""))  # grounded inside _street_sign
	_build_square()
	_build_station_area()
	_build_gardens(world.get("garden_plots", []))
	_build_street_things(world.get("garden_plots", []))
	_build_harbour()
	_build_nature()
	_multimesh(_leaf_mesh(), _leaf_xforms, _leaf_colors, true)
	_town_doors = _make_town_doors(world.get("buildings", []))
	city = CityScript.new()
	add_child(city)
	city.setup()
	Log.info("Placing %d residents..." % world.get("npcs", []).size())
	for n in world.get("npcs", []):
		var npc := NpcScript.new()
		npc.setup(n)
		# Stands on the walkway under the spot (class 6: Linnea's feet were 12 cm below her kerb)
		npc.position.y = ground_height(Vector2(float(n.pos[0]), float(n.pos[1])))
		add_child(npc)
		npcs[n.id] = npc

	_spawn_life()
	_build_sky_extras()
	_build_forest()
	player = PlayerScript.new()
	player.name = "Player"
	add_child(player)
	player.setup(Vector3(0, 0.1, 14))
	player.rotation.y = 0.0      # facing -Z: towards the square

	camera = Camera3D.new()
	camera.fov = 60
	camera.near = 0.8     # a bigger near plane keeps distant walls from flickering (depth precision)
	camera.far = 400
	add_child(camera)
	camera.position = player.position + Vector3(0, 9.0, 12.0)    # starts high, then glides in
	camera.current = true

	_music = AudioStreamPlayer.new()
	_music.volume_db = -80
	_music.finished.connect(_on_music_finished)
	add_child(_music)
	for c in get_children():
		if c.has_method("setup") and (c.get_script() == PedestrianScript or c.get_script() == BirdScript):
			c.set("player", player)
	Sfx.set_ambience(1.0)


# ------------------------------------------------------------------ runtime

func _process(delta: float) -> void:
	_t += delta
	if player == null:
		return
	_sync_name_tags()
	# Remember the last firm ground; if you fall out of the world, you are put back there
	if player.is_on_floor() and player.global_position.y > -1.0:
		_firm_ground = player.global_position
	elif player.global_position.y < -8.0:
		player.global_position = _firm_ground + Vector3(0, 1.0, 0)
		player.velocity = Vector3.ZERO
	# Wind in the trees
	for c in _canopies:
		c[0].rotation.z = sin(_t * 1.3 + c[1]) * 0.035
		c[0].rotation.x = cos(_t * 0.9 + c[1]) * 0.025

	if talk_target != null and is_instance_valid(talk_target):
		# Over-the-shoulder view: the person you talk to appears on the left,
		# beside the conversation panel (which is on the right).
		# First-person-ish view from your own eyes (your character is hidden),
		# so nothing blocks the face of the person you're talking to.
		player.character.visible = false
		var back_dir := player.global_basis.z
		var cam_pos := player.global_position + Vector3(0, 1.65, 0) + back_dir * 0.6
		camera.position = camera.position.lerp(cam_pos, minf(1.0, delta * 4.0))
		camera.look_at(_talk_aim(talk_target.global_position + Vector3(0, 1.6, 0)), Vector3.UP)
	elif transit != null and transit.is_riding():
		# On a bus or a tram the camera sits behind and above the vehicle and looks ahead, so you
		# can see where it is going. Your character is hidden while you ride.
		player.character.visible = false
		var rc: Dictionary = transit.ride_camera()
		camera.position = camera.position.lerp(rc["pos"], minf(1.0, delta * 4.0))
		camera.look_at(rc["look"], Vector3.UP)
	else:
		player.character.visible = true
		# Third-person camera: behind and above the player, smoothly following.
		_cam_yaw = lerp_angle(_cam_yaw, player.rotation.y, minf(1.0, delta * 3.0))
		var back := Vector3(sin(_cam_yaw), 0, cos(_cam_yaw))
		var reach := cam_distance if _inside == null else _room_reach(back)
		var want := player.position + back * reach + Vector3(0, 1.2 + reach * 0.4, 0)
		# Keep the camera out of walls: if something is between the player and
		# the camera, move the camera in front of it.
		var head := player.position + Vector3(0, 1.4, 0)
		var q := PhysicsRayQueryParameters3D.create(head, want, 1, [player.get_rid()])
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			want = hit.position + (head - want).normalized() * 0.4
			camera.position = want
		elif _snap_camera:
			camera.position = want
		else:
			camera.position = camera.position.lerp(want, minf(1.0, delta * 5.0))
		_snap_camera = false
		camera.look_at(player.position + Vector3(0, 1.4, 0), Vector3.UP)

	if _music and _music.playing and not _music_fading:
		_music.volume_db = lerpf(_music.volume_db, _music_db(), minf(1.0, delta * 4.0))
	_update_train(delta)
	_update_sky(delta)
	# The birds and the traffic need the player, who is made after them
	if player != null and not _birds.is_empty():
		for b in _birds:
			b.player = player
		_birds.clear()
	if traffic == null and player != null:
		traffic = TrafficScript.new()
		add_child(traffic)
		traffic.setup(player)
		transit = TransitScript.new()
		add_child(transit)
		transit.setup(player, self, _label_font)
		traffic.transit = transit
		traffic.city = city
		# The audible crossing signal: the ticking at the walk lights, heard from the nearest zebra
		crossing_tick = CrossingTickScript.new()
		add_child(crossing_tick)
		crossing_tick.setup(city, player)
	if _ferry:
		_ferry.position.y = sin(_t * 1.2) * 0.12
		_ferry.rotation.z = sin(_t * 0.9) * 0.02
	_sail(delta)
	# The city loads around you, or around the doorstep while you are inside
	var anchor := player.position if _inside == null else _return_pos
	city.update_stream(anchor, delta)
	if _cull_npcs:
		_cull_people(delta)

	if _inside != null and player != null:
		var local := player.position - INTERIOR_BASE
		var half_d := _room_depth * 0.5
		if local.z > half_d - 0.3 and absf(local.x) < InteriorScript.DOOR_W * 0.5:
			leave_building()           # you walked out through the door
		elif local.y < -2.0 or absf(local.x) > _room_width * 0.5 + 1.0 or local.z > half_d + 1.5:
			leave_building()           # never fall off the edge of a room
	_ensure_music()
	if _inside == null:
		var d := district_at(player.position)
		if d.get("id", "") != current_district.get("id", ""):
			current_district = d
			district_changed.emit(d)
		_check_announce()


## The ferry sails the river from one end of the city to the other and back,
## passing under every bridge between the piers.
func _sail(delta: float) -> void:
	if _ferry_root == null:
		return
	_ferry_root.position.x += _ferry_dir * 4.5 * delta
	if absf(_ferry_root.position.x) > 380.0:
		_ferry_dir = -_ferry_dir
		_ferry_root.position.x = clampf(_ferry_root.position.x, -380.0, 380.0)
	_ferry_root.rotation.y = 0.0 if _ferry_dir > 0.0 else PI


## Mouse wheel: closer (negative) or further away (positive).
func zoom(amount: float) -> void:
	cam_distance = clampf(cam_distance + amount, 3.0, 16.0)


## "You're entering ..." only fires inside the area itself (e.g. the actual
## cobbled square, not its outskirts), and not again within 30 seconds.
func _check_announce() -> void:
	var inside := ""
	for d in Content.world.get("districts", []):
		var r: Array = d.get("announce_rect", d.rect)
		var p := player.position
		if p.x >= r[0] and p.x <= r[0] + r[2] and p.z >= r[1] and p.z <= r[1] + r[3]:
			inside = d.id
			if inside != _last_announced and _t - float(_announce_cooldown.get(inside, -100.0)) > 30.0:
				_announce_cooldown[inside] = _t
				area_entered.emit(d)
			break
	_last_announced = inside


func district_at(p: Vector3) -> Dictionary:
	for d in Content.world.get("districts", []):
		var r: Array = d.rect
		if p.x >= r[0] and p.x <= r[0] + r[2] and p.z >= r[1] and p.z <= r[1] + r[3]:
			return d
	return {}


func nearest_npc(max_dist: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist
	for n in _all_people():
		# Someone out of sight (inside a building, or far off and culled) cannot be spoken to
		if not n.visible:
			continue
		var dist: float = n.global_position.distance_to(player.global_position)
		if dist < best_d:
			best_d = dist
			best = n
	return best


## Everyone you can talk to out on the street: the town's people, the students and the passers-by.
func _all_people() -> Array:
	var all: Array = npcs.values()
	all.append_array(students)
	if traffic != null and is_instance_valid(traffic):
		all.append_array(traffic.people())
	return all


## Stops everyone who turned to face you while you talked to them.
func stop_all_facing() -> void:
	for n in _all_people():
		if is_instance_valid(n) and n.has_method("stop_facing"):
			n.call("stop_facing")


## The node for a person by id: a townsperson, a student, or a passer-by on the street. Null if there is none.
func person_node(id: String) -> Node3D:
	if npcs.has(id):
		return npcs[id]
	for s in students:
		if is_instance_valid(s) and String(s.data["id"]) == id:
			return s
	if traffic != null and is_instance_valid(traffic):
		for p in traffic.people():
			if String(p.data.id) == id:
				return p
	return null


## Low quality is for old computers and virtual machines: no shadows,
## a smaller picture, a shorter view, fewer city chunks, and far
## people are switched off. Higher levels see further and look nicer.
func apply_quality(q: int) -> void:
	q = clampi(q, 0, 3)
	var vp := get_viewport()
	Mat.set_quality(q)
	sun.shadow_enabled = q >= 1
	match q:
		0:
			vp.msaa_3d = Viewport.MSAA_DISABLED
		1:
			vp.msaa_3d = Viewport.MSAA_2X
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
		2:
			vp.msaa_3d = Viewport.MSAA_4X
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
		_:
			vp.msaa_3d = Viewport.MSAA_8X
			RenderingServer.directional_shadow_atlas_set_size(8192, true)
	# The size of the 3D picture: 60% on Low (the menus and text stay sharp), full size above.
	# View > Settings can set it by hand, for a computer that needs more speed or can afford more.
	var chosen: int = int(Settings.get_value("render_scale"))
	vp.scaling_3d_scale = (0.6 if q == 0 else 1.0) if chosen <= 0 else clampf(float(chosen) / 100.0, 0.3, 1.0)
	# Low has no multisampling, so its edges shimmer and stair-step. Fast anti-aliasing
	# (FXAA) smooths them for little cost; Medium and up use multisampling instead.
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED

	# Sun shadows: further, in four steps and softer on High; soft with distance on Ultra
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var shadow_reach: Array = [45.0, 45.0, 90.0, 140.0]
	sun.directional_shadow_max_distance = float(shadow_reach[q])
	# The normal bias is 4 (the engine default is 2). At 2 the shadow map shifts as the camera moves, and the
	# road, pavements and grass sparkle while the player walks or pans (QA round 6). At 4 the shadows hold still.
	sun.shadow_normal_bias = 4.0
	sun.set("directional_shadow_blend_splits", q >= 2)
	sun.set("light_angular_distance", 0.4 if q >= 2 else 0.0)
	_rs("directional_soft_shadow_filter_set_quality", [[0, 2, 4, 5][q]])
	_rs("positional_soft_shadow_filter_set_quality", [[0, 2, 3, 4][q]])

	# Ambient occlusion (soft darkening in corners, under eaves and along kerbs) from Medium up
	env.ssao_enabled = q >= 1
	# Contact shading in the corners and along the kerbs: a small radius, and a gentle strength so it reads as shade, not as dirt (0.9.94)
	env.set("ssao_radius", 0.8 if q < 2 else 1.2)
	env.set("ssao_intensity", 1.5 if q < 2 else 1.8)
	_rs("environment_set_ssao_quality", [[0, 1, 3, 4][q], q < 2, 0.5, 2, 50.0, 300.0])
	# Light bouncing off nearby surfaces, and reflections in water, windows and wet streets, from High
	env.ssil_enabled = q >= 2
	_rs("environment_set_ssil_quality", [[0, 1, 2, 3][q], q < 3, 0.5, 4, 50.0, 300.0])
	env.set("ssr_enabled", q >= 2)
	env.set("ssr_max_steps", 96 if q >= 3 else 48)
	# A soft glow round bright things from High; a little bloom on Ultra
	env.glow_enabled = q >= 2
	env.set("glow_bloom", 0.06 if q >= 3 else 0.0)
	_rs("environment_glow_set_use_bicubic_upscale", [q >= 3])
	# Distance haze that takes the sky's colour from High (set each frame in _update_sky)
	env.set("fog_aerial_perspective", 0.5 if q >= 2 else 0.0)
	env.set("fog_sun_scatter", 0.12 if q >= 2 else 0.0)
	# SDFGI (bounced light between houses), volumetric fog and the far blur (depth of field) are off on
	# every level (0.9.29). They are the heaviest effects, and on Ultra they hid most of the city on a
	# computer without a graphics card. Ultra keeps the sharper shadows, 8x multisampling and bloom.
	env.set("sdfgi_enabled", false)
	env.set("volumetric_fog_enabled", false)
	_cull_npcs = q == 0
	if city != null:
		city.radius = 1 if q == 0 else 2
		# Rebuild the city only when its detail really changes. High and Ultra share one detail level, and
		# dropping every chunk on each change emptied the streets until they were built again.
		var detail: int = [0, 1, 2, 2][q]
		if detail != _city_detail:
			city.set_detail(detail)
			_city_detail = detail
	if camera != null:
		var view_far: Array = [220.0, 440.0, 460.0, 520.0]
		camera.far = float(view_far[q])
		camera.set("attributes", null)
	Log.info("Graphics quality: %s" % ["Low", "Medium", "High", "Ultra"][q])


## Calls a RenderingServer setting by name, if this version of Godot has it. The finer
## settings differ a little between versions; one that is missing is skipped, not an error.
func _rs(method: String, args: Array) -> void:
	if RenderingServer.has_method(method):
		RenderingServer.callv(method, args)


# ------------------------------------------------------------- buildings

## The doorstep of each town building that has a door ("door" in world.json).
func _make_town_doors(buildings: Array) -> Array:
	var out: Array = []
	for b in buildings:
		var kind := String(b.get("door", ""))
		if kind == "":
			continue
		var id := String(b.id)
		if id == "gym" or id == "pavilion" or id == "shed":
			kind = id
		var depth := float(b["size"][1])
		var local := Vector3(0, 0, depth * 0.5 + 0.7)
		var front := Vector3(float(b.pos[0]), 0.0, float(b.pos[1])) + Basis(Vector3.UP, deg_to_rad(float(b.rot))) * local
		# "inward" points into the building (0.9.75): the walk-through check uses it (see doorway_walked_through)
		var inward := -(Basis(Vector3.UP, deg_to_rad(float(b.rot))) * Vector3(0, 0, 1))
		out.append({"front": front, "kind": kind, "name": b.sign, "name_en": b.get("sign_en", ""),
			"npc": b.get("resident", ""), "seed": hash(id), "service": String(TOWN_SERVICE.get(id, "none")),
			"owner": false, "inward": inward})
	return out


func is_inside() -> bool:
	return _inside != null


## Is the way out of the room close to you?
func exit_near() -> bool:
	if _inside == null:
		return false
	var local := player.position - INTERIOR_BASE
	return Vector2(local.x - _exit_local.x, local.z - _exit_local.z).length() < 2.4


## The door closest to you (within `reach` metres), or {} when there is none.
func nearby_door(reach: float = 2.2) -> Dictionary:
	if _inside != null or player == null:
		return {}
	# Both lists are read in place (0.9.75): this runs several times a second, and copying the city's doors each time was wasted work
	var lists: Array = [_town_doors]
	if city != null:
		lists.append(city.loaded_doors())
	var best: Dictionary = {}
	var best_d := reach
	for list in lists:
		for d in list:
			var fp: Vector3 = d["front"]
			var dist := Vector2(fp.x - player.position.x, fp.z - player.position.z).length()
			if dist < best_d:
				best_d = dist
				best = d
	return best


## The door whose doorway you are walking through, into its building (0.9.75), or {} when there is none.
## To count you must be moving in: towards the door (within about 60 degrees of straight in), and within a metre
## of the doorway, to either side. Standing still, or passing along the pavement, does not count. Metro entrances
## and the hospital have no `inward` direction, so they are not walked into: use F there.
func doorway_walked_through(walk: Vector3) -> Dictionary:
	if _inside != null or player == null or walk.length() < 0.5:
		return {}
	var w := Vector2(walk.x, walk.z)
	var p := Vector2(player.position.x, player.position.z)
	var lists: Array = [_town_doors]
	if city != null:
		lists.append(city.loaded_doors())
	var best: Dictionary = {}
	var best_s := 1000.0
	for list in lists:
		for d in list:
			if not d.has("inward"):
				continue
			var fp: Vector3 = d["front"]
			var inv: Vector3 = d["inward"]
			var inward := Vector2(inv.x, inv.z).normalized()
			var rel := p - Vector2(fp.x, fp.z)
			var s := rel.dot(inward)                          # metres in from the front of the door (its wall is 0.7 m in)
			var lateral := absf(rel.dot(Vector2(-inward.y, inward.x)))
			if s < 0.35 or s > 1.4 or lateral > 1.0:
				continue
			if w.dot(inward) < 0.5 * w.length():              # walking in, within about 60 degrees
				continue
			if s < best_s:
				best_s = s
				best = d
	return best


## The doorstep you came in by or left by: the spot outside the building (see leave_building).
func doorstep() -> Vector3:
	return _return_pos


## The person who works in the room you are in (or null).
func inside_npc() -> Node3D:
	return _inside_npc


## What the room you are in offers ("food", "cafe", "ticket", ...), or "".
func inside_service() -> String:
	return _inside_service


## The kind of room you are in ("bakery" for the bakery, "" elsewhere). A bakery
## shares the grocery's service, so its talk needs this to offer only bread (0.9.37).
func inside_kind() -> String:
	return _inside_kind


## The jobs of a work shift in the room you are in: [{"sv", "en", "target"}].
func inside_jobs() -> Array:
	return _inside_jobs


## How far you are from the middle of a thing in a room (metres, on the floor).
func thing_distance(t: Dictionary) -> float:
	var p: Vector3 = t["pos"]
	return Vector2(p.x - player.position.x, p.z - player.position.z).length()


## The thing closest to you that is within reach (the bed, the fridge, a shelf,
## a treadmill ...), or {} when there is none. With `working` (you are on a
## shift) the things that are only used for jobs count too.
func nearby_thing(working: bool = false) -> Dictionary:
	if _inside == null or player == null:
		return {}
	var best: Dictionary = {}
	var best_d: float = 100000.0
	for it in _inside_things:
		var t: Dictionary = it
		if not working and String(t.get("action", "")) == "":
			continue
		var dist: float = thing_distance(t)
		if dist <= float(t.get("reach", 2.0)) and dist < best_d:
			best_d = dist
			best = t
	return best


## The thing in the room that is under a point on the screen (for clicks), or {}.
func thing_at_screen(point: Vector2, working: bool = false) -> Dictionary:
	if _inside == null or camera == null:
		return {}
	var best: Dictionary = {}
	var best_d: float = 100000.0
	var right: Vector3 = camera.global_transform.basis.x
	for it in _inside_things:
		var t: Dictionary = it
		if not working and String(t.get("action", "")) == "":
			continue
		var half_h: float = maxf(0.3, float(t.get("top", 1.0)) * 0.5)
		var centre: Vector3 = (t["pos"] as Vector3) + Vector3(0, half_h, 0)
		if camera.is_position_behind(centre):
			continue
		var mid: Vector2 = camera.unproject_position(centre)
		var size_x: float = maxf(26.0, mid.distance_to(camera.unproject_position(centre + right * float(t.get("radius", 0.8)))))
		var size_y: float = maxf(26.0, mid.distance_to(camera.unproject_position(centre + Vector3(0, half_h, 0))))
		var dx: float = (point.x - mid.x) / size_x
		var dy: float = (point.y - mid.y) / size_y
		var dist: float = dx * dx + dy * dy
		if dist <= 1.3 and dist < best_d:
			best_d = dist
			best = t
	return best


## Shows the "press E" prompt above a thing in the room.
func show_prompt(t: Dictionary, text: String) -> void:
	if _inside == null:
		return
	if _prompt == null or not is_instance_valid(_prompt):
		_prompt = Label3D.new()
		_prompt.font = _label_font
		_prompt.font_size = 18
		_prompt.pixel_size = 0.006
		_prompt.outline_size = 14
		_prompt.outline_modulate = Color("#14161A")
		_prompt.modulate = Color("#FFE27A")
		_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_prompt.no_depth_test = false     # behind a shelf or a counter it is hidden, not drawn over them
		_prompt.render_priority = 5
		_inside.add_child(_prompt)
	_prompt.text = text
	_prompt.position = (t["pos"] as Vector3) - INTERIOR_BASE + Vector3(0, float(t.get("top", 1.2)) + 0.45, 0)
	_prompt.visible = true


func hide_prompt() -> void:
	if _prompt != null and is_instance_valid(_prompt):
		_prompt.visible = false


## Somebody to serve you in a shop that has nobody of its own (the shops in
## the city). The same few people work in shops of the same kind.
func _make_clerk(service: String, seed_value: int, spot: Vector3) -> Node3D:
	var roles: Array = CLERK_ROLES.get(service, ["Shop assistant", "Butiksbiträde"])
	var n: int = absi(seed_value) % CLERKS.size()
	var pick: Array = CLERKS[n]
	var woman: bool = String(pick[1]) == "f"
	var d: Dictionary = {"id": "clerk_%s_%d" % [service, n], "name": String(pick[0]), "gender": String(pick[1]),
		"voice_pitch": 0.94 + float(n % 4) * 0.04, "role": String(roles[0]), "role_sv": String(roles[1]), "pos": [0.0, 0.0],
		"mood": "kind", "skin": String(CLERK_SKINS[n % CLERK_SKINS.size()]), "hair": String(CLERK_HAIR[(n * 3) % CLERK_HAIR.size()]),
		"shirt": String(TOWNSFOLK_COLORS[(n * 5) % TOWNSFOLK_COLORS.size()]), "hair_style": "long" if woman else "short",
		"outfit": "shirt", "lashes": woman, "build": "average", "height": 1.0, "building": ""}
	# The nurse at the hospital's desk is one named person with her own talk (chat.json, "nurse")
	if service == "hospital":
		d["name"] = "Elin"
		d["gender"] = "f"
		d["lashes"] = true
		d["hair_style"] = "long"
		d["profile"] = "nurse"
	var node := NpcScript.new()
	_inside.add_child(node)
	node.setup(d)
	node.position = spot
	return node


## Walks in through a door. The room is built far away. The person who works
## there comes inside with you; a shop with nobody of its own gets a clerk.
func enter_door(d: Dictionary) -> bool:
	if _inside != null or d.is_empty():
		return false
	change_song_for_building()
	if String(d.get("kind", "")) == "metro":
		_enter_metro(int(d.get("index", 0)), d["front"], false)
		return true
	_return_pos = d["front"]
	_inside = Node3D.new()
	_inside.name = "Inside"
	_inside.position = INTERIOR_BASE
	add_child(_inside)
	var owner := bool(d.get("owner", false))
	var owned: Array = (Life.owned_furniture + Life.owned_books + Life.owned_flowers) if owner else []
	var service := String(d.get("service", "none"))
	var info: Dictionary = InteriorScript.build(_inside, String(d.get("kind", "shop")), String(d.get("name", "")),
		String(d.get("name_en", "")), int(d.get("seed", 1)), service, owned, owner, Life.products_for_service(service))
	_exit_local = info["exit"]
	_room_depth = float(info["depth"])
	_room_width = float(info["width"])
	_inside_service = service
	_inside_kind = String(d.get("kind", ""))
	_inside_jobs = info["jobs"]
	_inside_things = []
	for it in info["things"]:
		var copy: Dictionary = (it as Dictionary).duplicate()
		copy["pos"] = INTERIOR_BASE + (it["pos"] as Vector3)
		copy["stand"] = INTERIOR_BASE + (it["stand"] as Vector3)
		_inside_things.append(copy)
	player.cancel_target()
	player.velocity = Vector3.ZERO
	player.position = INTERIOR_BASE + info["spawn"]
	player.rotation.y = 0.0
	var who := String(d.get("npc", ""))
	if who != "" and npcs.has(who):
		var node: Node3D = npcs[who]
		_moved_npcs.append([node, node.position])
		node.position = INTERIOR_BASE + info["npc"]
		_inside_npc = node
	elif CLERK_ROLES.has(service):
		_inside_npc = _make_clerk(service, int(d.get("seed", 1)), info["npc"])
	if _inside_npc != null and _inside_npc.has_method("face"):
		_inside_npc.call("face", player.position)
	_snap_camera = true
	return true


## Walks into a tunnelbana station from the pavement, or arrives by train at its platform. `front` is the
## pavement in front of that station, where you come out again.
func _enter_metro(index: int, front: Vector3, at_platform: bool) -> void:
	_return_pos = front
	_inside = Node3D.new()
	_inside.name = "Inside"
	_inside.position = INTERIOR_BASE
	add_child(_inside)
	var info: Dictionary = MetroScript.build(_inside, index)
	_set_underground(true)
	_exit_local = info["exit"]
	_room_depth = float(info["depth"])
	_room_width = float(info["width"])
	_inside_service = "none"
	_inside_kind = ""
	_inside_jobs = []
	_inside_metro = index
	_inside_things = []
	for it in info["things"]:
		var copy: Dictionary = (it as Dictionary).duplicate()
		copy["pos"] = INTERIOR_BASE + (it["pos"] as Vector3)
		copy["stand"] = INTERIOR_BASE + (it["stand"] as Vector3)
		_inside_things.append(copy)
	var spawn: Vector3 = info["platform_spawn"] if at_platform else info["spawn"]
	player.cancel_target()
	player.velocity = Vector3.ZERO
	player.position = INTERIOR_BASE + spawn
	player.rotation.y = 0.0
	_snap_camera = true


## Rides the tunnelbana from the station you are in to another station on a line that calls there. The room is
## swapped for the other station's platform, and walking out brings you onto the pavement by that station.
func metro_go(index: int) -> bool:
	if _inside == null or _inside_metro < 0:
		return false
	remove_child(_inside)
	_inside.queue_free()
	_inside = null
	_inside_npc = null
	_prompt = null
	_enter_metro(index, CityScript.station_front(MetroScript.STATIONS[index]["block"]), true)
	return true


## The tunnelbana station you are in, as its index in metro.gd, or -1 when you are not in one.
func inside_metro() -> int:
	return _inside_metro


## A station is underground (0.9.95). Its room is on its own render layer (metro.gd UNDERGROUND_LAYER), which the sun
## leaves out, and the camera uses a dim, plain environment while you are in it, lit by the room's own lamps. Outside,
## the camera goes back to the town's environment (a null environment on the camera means the world's).
var _underground_env: Environment = null

func _set_underground(on: bool) -> void:
	if sun != null:
		sun.light_cull_mask = (0xFFFFFFFF & ~(1 << MetroScript.UNDERGROUND_LAYER)) if on else 0xFFFFFFFF
	if camera != null:
		camera.environment = _station_environment() if on else null


func _station_environment() -> Environment:
	if _underground_env == null:
		_underground_env = Environment.new()
		_underground_env.background_mode = Environment.BG_COLOR
		_underground_env.background_color = Color("#1E2024")
		_underground_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_underground_env.ambient_light_color = Color("#8A8F99")
		_underground_env.ambient_light_energy = 0.4
		_underground_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_underground_env.glow_enabled = false
		_underground_env.fog_enabled = false
	return _underground_env


## Walks out again, back to the doorstep. People go back to where they stood.
func leave_building() -> bool:
	if _inside == null:
		return false
	_set_underground(false)
	_inside_npc = null
	_prompt = null
	for pair in _moved_npcs:
		var node: Node3D = pair[0]
		node.position = pair[1]
		if node.has_method("stop_facing"):
			node.call("stop_facing")
	_moved_npcs.clear()
	_inside.queue_free()
	_inside = null
	_inside_things = []
	_inside_jobs = []
	_inside_service = ""
	_inside_kind = ""
	_inside_metro = -1
	player.cancel_target()
	player.velocity = Vector3.ZERO
	player.position = _return_pos
	_snap_camera = true
	return true


## Low quality: people far away are hidden and stop thinking (their _process
## is switched off) until you come closer again.
## On Low, a townsperson far off stops animating, to save the processor. They stay in view (0.9.56): nobody
## is switched off or hidden, so the people you have seen are still there when you turn round.
func _cull_people(delta: float) -> void:
	_cull_t -= delta
	if _cull_t > 0.0:
		return
	_cull_t = 0.5
	for id in npcs:
		var n: Node3D = npcs[id]
		var far := n.global_position.distance_to(player.global_position) > 60.0
		if far:
			# Settled before they are switched off, so a walker stops in a standing pose, not mid-stride
			var ch: Variant = n.get("character")
			if ch != null and ch.has_method("settle"):
				ch.settle()
		n.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT


## The music (0.9.48): one playlist for the whole city, <stad>.ogg, <stad_2>.ogg and so on. Each song plays
## to the end, and then the next one starts. The song changes only when you go into a building (see
## change_song_for_building). Walking between districts never changes it.
func _ensure_music() -> void:
	if _music_base == "":
		_play_music(CITY_MUSIC)


## Going into a building starts the next song in the city playlist (0.9.48).
func change_song_for_building() -> void:
	_music_base = CITY_MUSIC
	_play_next_in(CITY_MUSIC)


func _play_music(key: String) -> void:
	if key == "":
		key = CITY_MUSIC
	if key == _music_base:
		return                       # same playlist: keep the song playing
	_music_base = key
	_play_next_in(key)


func _playlist(base: String) -> Array:
	var out: Array = []
	for n in range(1, 10):
		var track: String = base if n == 1 else "%s_%d" % [base, n]
		if ResourceLoader.exists("res://assets/music/%s.ogg" % track):
			out.append(track)
		else:
			break
	if out.is_empty() and not _missing_music_logged.has(base):
		_missing_music_logged[base] = true
		Log.info("Music: no tracks for '%s' yet (add assets/music/%s.ogg)" % [base, base])
	return out


func _play_next_in(base: String) -> void:
	var tracks := _playlist(base)
	if tracks.is_empty():
		return
	var i: int = int(_music_next.get(base, 0)) % tracks.size()
	_music_next[base] = (i + 1) % tracks.size()
	_start_track(tracks[i])


func _on_music_finished() -> void:
	if _music_base != "":
		_play_next_in(_music_base)


func _start_track(track_name: String) -> void:
	var path := "res://assets/music/%s.ogg" % track_name
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", -40.0, 0.8)
	tw.tween_callback(_swap_music.bind(path))
	tw.tween_property(_music, "volume_db", _music_db(), 1.5)
	tw.tween_callback(func(): _music_fading = false)
	_music_fading = true


## The students on the campus quad (0.9.27): twelve people standing in twos and threes round the statue,
## turned towards it. They stand still, and from 0.9.33 you can talk to them (make_student).
func _spawn_students() -> void:
	var spots: Array = CityScript.campus_spots()
	var centre := Vector3.ZERO
	for sp in spots:
		centre += sp
	centre /= float(spots.size())
	for k in spots.size():
		var st := CityPersonScript.new()
		add_child(st)
		st.setup(9001 + k * 37)
		st.make_student(k)
		st.position = spots[k]
		st.waiting = true
		st.face(centre)
		students.append(st)


## Townspeople walking around and birds (sparrows on the square, gulls at sea).
## Takes out of the routines' walking graph every link whose straight line runs into solid scenery (the fountain, planters,
## a forecourt): nobody's route is then sent into it, and an errand does not stall against it (0.9.85). The test is the
## same capsule the walkers use (obstacles.gd), sampled along each link at walking height. Walkers' own bodies are ignored.
func _prune_walk_graph(routine: Dictionary, people_now: Array) -> void:
	var space := get_world_3d().direct_space_state
	var skip: Array[RID] = []
	for p in people_now:
		if is_instance_valid(p):
			for co in (p as Node).find_children("*", "CollisionObject3D", true, false):
				skip.append((co as CollisionObject3D).get_rid())
	var pts: Dictionary = routine["points"]
	var links: Dictionary = routine["links"]
	# A walkway point that stands inside scenery is moved to the nearest clear spot (within 3 m), so its links can be tested
	var moved: Array = []
	for q in pts.keys():
		if String(q).begins_with("door_") or String(q).begins_with("bench_"):
			continue
		if Obstacles.clear(space, pts[q], skip):
			continue
		var found := false
		for r in [1.0, 1.5, 2.0, 2.5, 3.0]:
			for k in 12:
				var ang := TAU * float(k) / 12.0
				var cand: Vector3 = (pts[q] as Vector3) + Vector3(cos(ang), 0, sin(ang)) * float(r)
				if Obstacles.clear(space, cand, skip):
					pts[q] = cand
					moved.append(String(q))
					found = true
					break
			if found:
				break
	# Each link that runs into scenery is replaced by a detour through a clear point beside it, if there is one
	var cut: Array = []
	for a in links.keys():
		var kept: Array = []
		for b in links[a]:
			if _walk_clear(space, pts[a], pts[b], skip):
				kept.append(b)
			elif String(a) < String(b):
				cut.append([String(a), String(b)])
		links[a] = kept
	var detours := 0
	var lost: Array = []
	for pair in cut:
		var a: String = pair[0]
		var b: String = pair[1]
		var pa: Vector3 = pts[a]
		var pb: Vector3 = pts[b]
		var along := pb - pa
		along.y = 0
		var side := Vector3(-along.z, 0, along.x).normalized()
		var placed := false
		for t in [0.5, 0.35, 0.65, 0.2, 0.8]:
			if placed:
				break
			for off in [1.0, -1.0, 2.0, -2.0, 3.0, -3.0, 4.0, -4.0, 5.0, -5.0, 6.0, -6.0]:
				var m: Vector3 = pa.lerp(pb, float(t)) + side * float(off)
				if _walk_clear(space, pa, m, skip) and _walk_clear(space, m, pb, skip):
					var nm := "%s~%s" % [a, b]
					pts[nm] = m
					links[nm] = [a, b]
					(links[a] as Array).append(nm)
					(links[b] as Array).append(nm)
					detours += 1
					placed = true
					break
		if not placed:
			lost.append("%s-%s" % [a, b])
	# A stop whose way in was lost joins the nearest walkway point it can see (within 25 m)
	for k in ROUTINE_STOPS:
		if (links.get(k, []) as Array).is_empty():
			var best := ""
			var best_d := 25.0
			for q in pts.keys():
				if String(q).begins_with("door_") or String(q).begins_with("bench_") or String(q) == k:
					continue
				var dq: float = pts[q].distance_to(pts[k])
				if dq < best_d and _walk_clear(space, pts[k], pts[q], skip):
					best_d = dq
					best = String(q)
			if best != "":
				links[k] = [best]
				(links[best] as Array).append(k)
				detours += 1
	# Which stops can still be reached from the square's centre point (a, the first of the square's points)
	var seen := {"a": true}
	var queue: Array = ["a"]
	while not queue.is_empty():
		var n: String = queue.pop_front()
		for m in links.get(n, []):
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	var unreached: Array = []
	for k in ROUTINE_STOPS:
		if not seen.has(k):
			unreached.append(k)
	var blocked_points: Array = []
	for q in pts.keys():
		if not Obstacles.clear(space, pts[q], skip):
			blocked_points.append(String(q))
	Log.info("Routines: %d walkway links ran into scenery; %d went round it, %d were dropped %s; stops not reachable: %s; points moved out of scenery: %s, still inside: %s" % [cut.size(), detours, lost.size(), str(lost), str(unreached), str(moved), str(blocked_points)])


static func _walk_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array[RID]) -> bool:
	var length := from.distance_to(to)
	var steps := maxi(1, int(ceil(length / 0.4)))
	for i in range(steps + 1):
		var at := from.lerp(to, float(i) / float(steps))
		if not Obstacles.clear(space, at, skip):
			return false
	return true


## The walking graph for the townspeople's routines: the square's points, and the stops joined to them.
static func routine_graph() -> Dictionary:
	var pts: Dictionary = WALK_POINTS.duplicate()
	var links: Dictionary = {}
	for k in WALK_LINKS:
		links[k] = (WALK_LINKS[k] as Array).duplicate()
	for k in ROUTINE_STOPS:
		var stop: Array = ROUTINE_STOPS[k]
		pts[k] = stop[0]
		links[k] = [stop[1]]
		(links[stop[1]] as Array).append(k)
	return {"points": pts, "links": links}


## A plain wooden bench (0.9.85) at `at`, facing the point `toward`: a seat at the height a sitter's hips meet, a back
## behind it, and four legs. Nothing solid, so people can cross it; the sitter is placed on it (pedestrian.gd _sit).
func _town_bench(at: Vector3, toward: Vector3) -> void:
	var d := toward - at
	var col := Color("#7A5A3A")
	# The legs stand on the ground here, not at y 0: on the cobbles (0.06 m up) the legs had sunk into the paving (0.9.94)
	var y0 := ground_height(Vector2(at.x, at.z))
	if absf(d.z) >= absf(d.x):
		var sz: float = signf(d.z)
		_bench_box(Vector3(at.x, y0 + 0.42, at.z), Vector3(1.6, 0.1, 0.5), col)
		_bench_box(Vector3(at.x, y0 + 0.72, at.z - sz * 0.26), Vector3(1.6, 0.5, 0.08), col)
		for x in [-0.7, 0.7]:
			_bench_box(Vector3(at.x + float(x), y0 + 0.21, at.z), Vector3(0.08, 0.42, 0.5), col)
	else:
		var sx: float = signf(d.x)
		_bench_box(Vector3(at.x, y0 + 0.42, at.z), Vector3(0.5, 0.1, 1.6), col)
		_bench_box(Vector3(at.x - sx * 0.26, y0 + 0.72, at.z), Vector3(0.08, 0.5, 1.6), col)
		for z in [-0.7, 0.7]:
			_bench_box(Vector3(at.x, y0 + 0.21, at.z + float(z)), Vector3(0.5, 0.42, 0.08), col)


func _bench_box(centre: Vector3, size: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Mat.flat(col)
	mi.position = centre
	mi.name = "TownBench"     # found by the placement audit (tools/playtest.gd props)
	mi.set_meta("town_bench", true)
	add_child(mi)


func _spawn_life() -> void:
	var skins := ["#FBE0CF", "#F3CDB0", "#E3AE88", "#C68B59", "#A0663D", "#6B4128"]
	var hairs := ["#1F1A17", "#5B3A29", "#8B5A2B", "#D9A441", "#F2D98B", "#B5562B", "#C8C8C8"]
	var starts := WALK_POINTS.keys()
	var people: Array = []
	var idx := 0
	var routine := routine_graph()
	for k in ROUTINE_STOPS:
		if String(k).begins_with("bench_"):
			_town_bench(ROUTINE_STOPS[k][0], WALK_POINTS[ROUTINE_STOPS[k][1]])
	for person in Content.world.get("townsfolk", []):
		var p := PedestrianScript.new()
		add_child(p)
		var female: bool = person.get("gender", "f") == "f"
		var look := {"skin": skins.pick_random(), "hair": hairs.pick_random(), "shirt": TOWNSFOLK_COLORS.pick_random(),
			"hair_style": person.get("hair_style", "short"), "outfit": person.get("outfit", "shirt"), "lashes": female,
			"build": person.get("build", "average"), "height": float(person.get("height", 1.0)), "mood": person.get("mood", "kind")}
		var pts: Dictionary = routine["points"]
		var links: Dictionary = routine["links"]
		var start_key: String = starts[idx % starts.size()]
		if person.get("area", "") == "forest":
			pts = {}
			links = {}
			var trail: Array = Content.world.get("forest_trail", [])
			for k in trail.size() - 1:
				pts["t%d" % k] = Vector3(trail[k][0], 0, trail[k][1])
				links["t%d" % k] = ["t%d" % ((k + 1) % (trail.size() - 1)), "t%d" % ((k - 1 + trail.size() - 1) % (trail.size() - 1))]
			start_key = "t%d" % (idx % (trail.size() - 1))
		p.setup(look, pts, links, start_key, self,
			{"gender": person.get("gender", "f"), "pitch": float(person.get("voice_pitch", 1.0)), "id": String(person.get("id", ""))}, person)
		npcs[person.id] = p
		people.append(p)
		idx += 1
	for n in npcs.values():
		if not people.has(n):
			people.append(n)        # residents standing still are obstacles too
	for p in people:
		if p.get_script() == PedestrianScript:
			p.others = people
	# A moment later, once the scenery is in the physics world, the walkways that run through solid things are cut
	get_tree().create_timer(0.3).timeout.connect(_prune_walk_graph.bind(routine, people))
	_spawn_students()
	var spots: Array = []
	for i in 14:
		var a := randf() * TAU
		var r := randf_range(4.0, 10.0)
		spots.append(Vector3(cos(a) * r, 0.05, -4 + sin(a) * r))
	for b in Content.world.get("buildings", []):
		spots.append(Vector3(b.pos[0], 6.35, b.pos[1]))
	# Fewer birds on Low quality (old computers and virtual machines)
	var low := int(Settings.get_value("graphics_quality")) == 0
	for i in (4 if low else 8):
		var bird := BirdScript.new()
		add_child(bird)
		bird.setup("sparrow", spots, null, spots[i])
		_birds.append(bird)
	for i in 3:
		var gull := BirdScript.new()
		add_child(gull)
		gull.setup("gull", [], null, Vector3(randf_range(-10, 10), randf_range(7, 10), -64))
		_birds.append(gull)


func _swap_music(path: String) -> void:
	var st = load(path)
	if st is AudioStreamOggVorbis:
		st.loop = false              # songs play through once; the 'finished' signal starts the next
	_music.stream = st
	_music.play()


## Music volume in dB: quieter than the voices, and quieter still while
## someone is speaking (so you can hear every word).
func _music_db() -> float:
	var v := linear_to_db(maxf(0.01, float(Settings.get_value("music_volume")))) - 22.0
	return v - 8.0 if Voice.speaking else v


# ------------------------------------------------------------- environment

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#5DB0EC")
	sky_mat.sky_horizon_color = Color("#D8EEF8")
	sky_mat.ground_horizon_color = Color("#E4ECE6")
	sky_mat.ground_bottom_color = Color("#8FA86E")
	sky.sky_material = sky_mat
	_sky_mat = sky_mat
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = 0.08
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55   # the sky fill; the sun carries the modelling of each wall (0.9.94: was 0.95)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	# 0.9.63: brighter, more saturated colours, as in a life sim, with a little less contrast so the
	# painted surfaces read clean rather than dark
	# Saturated but not neon, with a little more value contrast so the walls, roofs and lawns separate (0.9.94)
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.05
	env.glow_intensity = 0.2
	env.fog_light_color = Color("#E6EEF0")
	env.fog_density = 0.004
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.1
	sun.light_color = Color("#FFF2D8")
	sun.directional_shadow_max_distance = 45
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# A broad, soft sun: the shadow edges are wide and gentle rather than hard (0.9.94)
	sun.shadow_blur = 4.0
	add_child(sun)


func _build_ground() -> void:
	# Big enough for the whole city (the sky covers the rest). The river is cut out of the
	# grass: its banks are the cut edges, and its bed lies well below the water, so the waves
	# can never show the grass underneath.
	var grass := Mat.grass()
	var z0: float = CityScript.RIVER_Z0
	var z1: float = CityScript.RIVER_Z1
	var half_x: float = CityScript.RIVER.size.x * 0.5
	var pieces: Array = [
		[Vector3(0, -1.5, (-600.0 + z0) * 0.5), Vector3(1200, 3, z0 + 600.0)],
		[Vector3(0, -1.5, (z1 + 600.0) * 0.5), Vector3(1200, 3, 600.0 - z1)],
		[Vector3(-(600.0 + half_x) * 0.5, -1.5, (z0 + z1) * 0.5), Vector3(600.0 - half_x, 3, z1 - z0)],
		[Vector3((600.0 + half_x) * 0.5, -1.5, (z0 + z1) * 0.5), Vector3(600.0 - half_x, 3, z1 - z0)],
	]
	for piece in pieces:
		var ground := _box(piece[0], piece[1], Color("#86C46B"), true)
		ground.material_override = grass
	# The river bed, under the water
	var bed := _box(Vector3(0, CityScript.RIVER_BED - 0.3, (z0 + z1) * 0.5), Vector3(half_x * 2.0, 0.6, z1 - z0), Color("#4A5D52"), true)
	bed.material_override = Mat.toon(Color("#4A5D52"))


func _build_streets() -> void:
	var road := CityScript.ASPHALT
	var kerb := CityScript.KERB
	# The west and east roads run from the edge of the old town (x 72 and -72, where the city
	# streets begin) to the cobbled square (x 13 and -13), 10 m wide like the city streets.
	# The north road runs up to the square's north edge. 0.9.38: the old town carries pedestrians,
	# not traffic, so these lanes are asphalt like the city's (0.9.60), with kerbs where they meet the square.
	for r in [[Vector3(-42.5, 0.03, 0), Vector3(59, 0.06, 10)], [Vector3(42.5, 0.03, 0), Vector3(59, 0.06, 10)],
			[Vector3(0, 0.03, -34.5), Vector3(6, 0.06, 35)], [Vector3(0, 0.02, 21), Vector3(7, 0.05, 10)]]:
		_box(r[0], r[1], road)
	# Pavements (kerbs up to 0.12) along both sides of the west and east roads, meeting the city pavements
	for side in [-1.0, 1.0]:
		_box(Vector3(-45.0, 0.06, side * 6.5), Vector3(64, 0.12, 3), kerb)
		_box(Vector3(45.0, 0.06, side * 6.5), Vector3(64, 0.12, 3), kerb)
	# bike lane (cykelbana) painted red beside the station road
	_box(Vector3(-4.6, 0.03, 21), Vector3(2, 0.05, 10), CityScript.BIKE_LANE)
	# kerbs where the roads meet the square, so each road ends in a clear line of kerb, not a colour change (0.9.60)
	# Each kerb stands on the square's side of the road's end (0.3 m in), so it does not sit over the asphalt (class 3)
	for k in [[Vector3(-12.7, 0.06, 0), Vector3(0.6, 0.12, 10)], [Vector3(12.7, 0.06, 0), Vector3(0.6, 0.12, 10)], [Vector3(0, 0.06, -16.7), Vector3(6, 0.12, 0.6)]]:
		_box(k[0], k[1], kerb)
	_build_dead_end_lot()


## Car parks either side of the bridge, at the ends of the z -50 road (0.9.39; the east one added in 0.9.56).
## Each lot is 33 m by 15 m, with two rows of bays and an aisle between them, and sixteen cars. The west lot is
## where the road stops at the old town's west edge, so the cars turn round in its aisle (see traffic.gd). The
## east lot is the same on the other side of the bridge, 7 m from its road.
func _build_dead_end_lot() -> void:
	_car_park(-90.0, -57.0, -1.0)
	_car_park(57.0, 90.0, 1.0)
	# the footpath from the west car park to the old town: east along z -50, under the bridge, to the north road at x -6
	_box(Vector3(-31.5, 0.07, -50.0), Vector3(51.0, 0.04, 3.0), CityScript.KERB)   # from x -57 to x -6
	# the same footpath from the east car park, under the east bridge, to the north road at x 6 (0.9.56)
	_box(Vector3(31.5, 0.07, -50.0), Vector3(51.0, 0.04, 3.0), CityScript.KERB)    # from x 6 to x 57


## One car park from x0 to x1. `side` is -1 for the west lot and 1 for the east lot. The P sign stands at the
## first bay's corner (x0 side), which is clear of the cars.
func _car_park(x0: float, x1: float, side: float) -> void:
	var top := 0.13
	var asphalt := CityScript.ASPHALT
	var paint := Color("#F4F4F0")
	var z0 := -57.0
	var z1 := -42.0
	var aisle_n := -52.0          # the north row runs from z0 to here
	var aisle_s := -47.0          # the south row runs from here to z1
	var bay_w := 2.75
	var lw := x1 - x0
	_box(Vector3((x0 + x1) * 0.5, top, (z0 + z1) * 0.5), Vector3(lw, 0.02, z1 - z0), asphalt)
	# lines: the edges of the lot and of the aisle, and a line between each pair of bays in both rows
	for z in [z0, aisle_n, aisle_s, z1]:
		_box(Vector3((x0 + x1) * 0.5, top + 0.02, z), Vector3(lw, 0.02, 0.12), paint)
	var bays := int(floor(lw / bay_w))
	for k in range(bays + 1):
		var x := x0 + float(k) * bay_w
		_box(Vector3(x, top + 0.02, (z0 + aisle_n) * 0.5), Vector3(0.12, 0.02, aisle_n - z0), paint)
		_box(Vector3(x, top + 0.02, (aisle_s + z1) * 0.5), Vector3(0.12, 0.02, z1 - aisle_s), paint)
	# sixteen cars: most bays are taken, and each row keeps some free bays
	var colours := [Color("#B33A3A"), Color("#E8E8E8"), Color("#3A6EA5"), Color("#2B2F36"), Color("#F6C453"), Color("#90BE6D")]
	var g := Geo.new()
	var n := 0
	for k in range(bays):
		var x := x0 + (float(k) + 0.5) * bay_w
		if k % 3 != 2:
			CarModel.add(g, Vector3(x, top, (z0 + aisle_n) * 0.5), colours[(n * 5) % colours.size()], false, true)
			n += 1
		if k % 3 != 0:
			CarModel.add(g, Vector3(x, top, (aisle_s + z1) * 0.5), colours[(n * 5 + 2) % colours.size()], false, true)
			n += 1
	g.attach(self, Mat.vertex_colored(false))
	# a blue P sign at the first bay's corner, on the x0 side. That bay has no car in the south row, so the post
	# never stands inside a car (the east lot's post used to sit in bay 11, inside a parked car). On the east lot
	# x0 is the corner nearest the road.
	var sx: float = x0 + 1.2
	_cyl(Vector3(sx, top + 1.2, z1 - 0.8), 0.06, 2.4, Color("#8E9AA6"), true)
	_box(Vector3(sx, top + 2.5, z1 - 0.8), Vector3(1.1, 0.9, 0.08), Color("#1F4E8C"))
	_label(self, "P · Parkering", Vector3(sx, top + 2.5, z1 - 0.72), 30, Color("#FFFFFF"), false,
		"the car park: drive in and park in an empty bay")


func _build_hedges() -> void:
	var h := Color("#3E7D3A")
	# The hedges that boxed in the town square are gone: you can walk into the
	# square from every side. The long south hedge stays, with a gap for the road,
	# so the harbour is still marked off from the rest of the town.
	# Gaps for the three roads that cross it: the central road (x -4..4) and the two bridge roads at
	# x ±50 (0.9.38: they ran through the hedge's bushes). Each bridge road is 10 m wide, so its gap
	# runs from 44 to 56 (and -56 to -44), leaving the bushes 1 m clear of the kerb.
	_wall(Vector3(-68, 0, -27.5), Vector3(-56, 0, -27.5), h)
	_wall(Vector3(-44, 0, -27.5), Vector3(-4, 0, -27.5), h)
	_wall(Vector3(4, 0, -27.5), Vector3(44, 0, -27.5), h)
	_wall(Vector3(56, 0, -27.5), Vector3(68, 0, -27.5), h)
	# No outer hedge any more: the city continues beyond the town (see city.gd)


## Houses come in a few shapes (data "style"): "gable" (classic pitched roof),
## "tall" (two storeys), "flat" (modern flat roof with a parapet) and "tower"
## (pitched roof plus a tower; the station's tower has a clock).
## "awning": true adds a striped shop awning over the front.
func _build_house(b: Dictionary) -> void:
	var root := Node3D.new()
	root.position = Vector3(b.pos[0], 0, b.pos[1])
	root.rotation_degrees.y = float(b.rot)
	add_child(root)
	var style: String = b.get("style", "gable")
	var w: float = b["size"][0]
	var d: float = b["size"][1]
	var h := 6.8 if style == "tall" else 4.2
	var wall: Color = HOUSE_COLORS.get(b.color, HOUSE_COLORS.red)
	var walls := _box_in(root, Vector3(0, h / 2, 0), Vector3(w, h, d), wall, true)
	walls.material_override = Mat.planks(wall) if style != "flat" else Mat.toon(wall)
	# White corner boards: the classic Swedish look
	if style != "flat":
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				_box_in(root, Vector3(sx * (w / 2), h / 2, sz * (d / 2)), Vector3(0.3, h, 0.3), TRIM)
	if style == "flat":
		# Flat roof with a parapet (modern buildings)
		_box_in(root, Vector3(0, h + 0.1, 0), Vector3(w + 0.3, 0.2, d + 0.3), Color("#6E6E72"))
		for edge in [[Vector3(0, h + 0.45, d / 2), Vector3(w + 0.3, 0.5, 0.25)], [Vector3(0, h + 0.45, -d / 2), Vector3(w + 0.3, 0.5, 0.25)],
				[Vector3(w / 2, h + 0.45, 0), Vector3(0.25, 0.5, d + 0.3)], [Vector3(-w / 2, h + 0.45, 0), Vector3(0.25, 0.5, d + 0.3)]]:
			_box_in(root, edge[0], edge[1], wall.darkened(0.15))
	if style == "tower":
		var tx := -w / 2 + 1.3
		_box_in(root, Vector3(tx, (h + 4.0) / 2, 0), Vector3(2.4, h + 4.0, 2.4), wall.lightened(0.05), true)
		var spire := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 1.95
		cone.height = 2.6
		cone.radial_segments = 4
		spire.mesh = cone
		spire.rotation_degrees.y = 45
		spire.material_override = Mat.toon(Color("#2F5D50"))
		spire.position = Vector3(tx, h + 4.0 + 1.3, 0)
		root.add_child(spire)
		if b.id == "station":
			var face := _cyl(Vector3.ZERO, 0.85, 0.08, Color.WHITE)
			remove_child(face)
			root.add_child(face)
			face.position = Vector3(tx, h + 2.8, 1.25)
			face.rotation_degrees.x = 90
			_box_in(root, Vector3(tx, h + 3.05, 1.31), Vector3(0.07, 0.55, 0.03), Color("#222222"))
			var hand := _box_in(root, Vector3(tx + 0.15, h + 2.8, 1.31), Vector3(0.38, 0.06, 0.03), Color("#222222"))
			hand.rotation_degrees.z = 20
	# The roof with its eaves, barge boards and gable walls, the windows on every side, the
	# door, the stone foot and the chimney: built as two meshes (see cottage.gd)
	var parts := Geo.new()
	var panes := Geo.new()
	var doors: Array = ["#5A3E2B", "#2F4F3E", "#27425E", "#7A2E2E"]
	var own: int = absi(hash(String(b.id))) % 10000
	Cottage.details(parts, panes, {"w": w, "d": d, "h": h, "style": style, "wall": wall, "trim": TRIM,
		"roof": ROOF if b.color != "yellow" else Color("#7A3B2E"), "door": Color(String(doors[own % doors.size()])),
		"seed": own, "detail": 0 if Mat.quality == 0 else 1})
	parts.attach(root, Mat.vertex_colored(false))
	panes.attach(root, Mat.window_panes())
	if b.get("awning", false):
		var stripes := 8
		var aw_w := minf(w - 0.6, 7.0)
		var awning := Node3D.new()
		awning.position = Vector3(0, 3.05, d / 2 + 0.6)
		awning.rotation_degrees.x = 22
		root.add_child(awning)
		for k in stripes:
			var c := Color("#C0392B") if k % 2 == 0 else Color("#FFF8EE")
			_box_in(awning, Vector3(-aw_w / 2 + aw_w / stripes * (k + 0.5), 0, 0), Vector3(aw_w / stripes, 0.06, 1.3), c)
	# Name sign above the door + smaller info line
	var sign_y := h - 0.6 if style != "tall" else 3.6
	# Each line is sized to its board or wall, so a long name stays on the white board (0.9.52)
	var board_w: float = minf(w - 1.0, 6.5)
	var sign_board := _box_in(root, Vector3(0, sign_y, d / 2 + 0.08), Vector3(board_w, 0.9, 0.1), Color("#FFFDF5"))
	sign_board.name = "SignBoard"
	_label(root, b.sign, Vector3(0, sign_y, d / 2 + 0.18), _fit_label(String(b.sign), 64, board_w - 0.4), Color("#2B2B2B"), false, b.get("sign_en", ""))
	MeshBaker.bake_static(root)
	var sub_top: int = 40 if b.id == "station" else 30
	_label(root, b.sub, Vector3(0, 2.75 + 0.55 if not b.get("awning", false) else 2.5, d / 2 + 0.15 + (1.3 if b.get("awning", false) else 0.0)), _fit_label(String(b.sub), sub_top, w - 0.4), Color("#FFFFFF"), true, b.get("sub_en", ""))


func _build_pavilion(b: Dictionary) -> void:
	var root := Node3D.new()
	root.position = Vector3(b.pos[0], 0, b.pos[1])
	root.rotation_degrees.y = float(b.rot)
	add_child(root)
	var w: float = b["size"][0]
	_box_in(root, Vector3(0, 0.25, 0), Vector3(w, 0.5, w), Color("#C9A27E"), true)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box_in(root, Vector3(sx * (w / 2 - 0.3), 2.0, sz * (w / 2 - 0.3)), Vector3(0.3, 3.5, 0.3), TRIM, true)
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(w + 1, 2, w + 1)
	roof.mesh = prism
	roof.material_override = Mat.toon(Color("#B23A3A"))
	roof.position = Vector3(0, 4.7, 0)
	root.add_child(roof)
	# Bunting
	var colors := [Color("#E63946"), Color("#FFD166"), Color("#4D9DE0"), Color("#90BE6D")]
	for i in 9:
		_box_in(root, Vector3(-w / 2 + 0.5 + i * (w - 1) / 8.0, 3.5, w / 2 - 0.3), Vector3(0.35, 0.35, 0.05), colors[i % 4])
	MeshBaker.bake_static(root)
	_label(root, b.sign, Vector3(0, 4.3, w / 2 + 0.3), _fit_label(String(b.sign), 64, w - 0.4), Color("#2B2B2B"), false, b.get("sign_en", ""))
	_label(root, b.sub, Vector3(0, 0.9, w / 2 + 0.05), _fit_label(String(b.sub), 30, w - 0.4), Color("#2B2B2B"), false, b.get("sub_en", ""))


func _build_square() -> void:
	var torg := _box(Vector3(0, 0.03, -4), Vector3(26, 0.06, 26), Color("#BDB39E"))   # cobbled torg
	torg.material_override = Mat.cobble_surface()
	var street := _box(Vector3(0, 0.035, 14), Vector3(7, 0.06, 10), Color("#BDB39E"))  # cobbled street to the station
	street.material_override = Mat.cobble_surface()
	# Fountain: a round stone basin (a ring), water inside it, a column and a jet
	var basin_floor := _cyl(Vector3(0, 0.12, -4), 2.45, 0.24, Color("#A9A296"), true)
	basin_floor.name = "Fountain"
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.05
	torus.outer_radius = 2.55
	torus.rings = 48
	torus.ring_segments = 12
	rim.mesh = torus
	rim.material_override = Mat.toon(Color("#C9C2B4"))
	rim.position = Vector3(0, 0.55, -4)
	rim.scale = Vector3(1, 1.6, 1)
	add_child(rim)
	var rim_col := StaticBody3D.new()
	var rim_shape := CollisionShape3D.new()
	var rim_cyl := CylinderShape3D.new()
	rim_cyl.radius = 2.55
	rim_cyl.height = 0.9
	rim_shape.shape = rim_cyl
	rim_col.position = Vector3(0, 0.45, -4)
	rim_col.add_child(rim_shape)
	add_child(rim_col)
	var pool := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.15
	disc.bottom_radius = 2.15
	disc.height = 0.04
	disc.radial_segments = 40
	disc.rings = 6
	pool.mesh = disc
	var pool_mat := Mat.shader_mat(Mat.WATER_SHADER).duplicate() as ShaderMaterial
	pool_mat.set_shader_parameter("wave", 0.01)
	pool_mat.set_shader_parameter("speed", 2.5)
	pool.material_override = pool_mat
	pool.position = Vector3(0, 0.6, -4)
	add_child(pool)
	_cyl(Vector3(0, 1.2, -4), 0.3, 1.4, Color("#B8B2A6"))
	_cyl(Vector3(0, 1.95, -4), 0.65, 0.14, Color("#B8B2A6"))
	# Water jet
	var jet := CPUParticles3D.new()
	jet.position = Vector3(0, 2.15, -4)
	jet.amount = 160
	jet.lifetime = 1.1
	jet.direction = Vector3.UP
	jet.spread = 14.0
	jet.initial_velocity_min = 3.2
	jet.initial_velocity_max = 3.8
	jet.gravity = Vector3(0, -9.8, 0)
	jet.scale_amount_min = 0.6
	jet.scale_amount_max = 1.2
	var drop := SphereMesh.new()
	drop.radius = 0.05
	drop.height = 0.1
	drop.radial_segments = 6
	drop.rings = 3
	jet.mesh = drop
	jet.material_override = Mat.flat(Color("#BFE6F7"))
	add_child(jet)
	# Swedish flag
	# The flag pole stands on the cobble under it (class 6: its base was 6 cm below the surface)
	_cyl(Vector3(6, ground_height(Vector2(6, -12)) + 4.0, -12), 0.08, 8, Color("#FFFFFF"), true)
	# Flag waving in the wind (vertex shader)
	var flag := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(1.8, 1.1)
	fm.orientation = PlaneMesh.FACE_Z
	fm.subdivide_width = 24
	fm.subdivide_depth = 12
	flag.mesh = fm
	flag.material_override = Mat.shader_mat(Mat.FLAG_SHADER)
	flag.position = Vector3(6.08 + 0.9, 7.3, -12)
	add_child(flag)
	# Benches and lamps. Each one stands on the surface under it (_on_ground), so its base is not sunk into the
	# cobble, the road or the kerb (class 6). The four town lamps at x ±30 and ±50 stood at z 3.6, in the E-W
	# road's white line and bike lane (class 11); they now stand on the south pavement, at z 7.5, like the lamps
	# of the streets (city.gd _street_lamp). The station-road lamp at (-4, 17) stood on the red bike lane; it is at -7.
	# Three benches on the square's outer band, facing the fountain. They stood on the walking ring before (round 43:
	# at (±6, 3) and (±6, -11), and the routine benches in the middle of the cobbles), so people walked into them.
	for p0 in [Vector3(10.5, 0, 5.0), Vector3(-10.5, 0, 5.0), Vector3(10.5, 0, -11.0)]:
		_town_bench(p0, Vector3(0, 0, -4))
	for p0 in [Vector3(-11, 0, -16), Vector3(11, 0, -16), Vector3(-11, 0, 13), Vector3(11, 0, 8.2), Vector3(4, 0, 22),
			Vector3(-7, 0, 17), Vector3(-30, 0, 7.5), Vector3(-50, 0, 7.5), Vector3(30, 0, 7.5), Vector3(50, 0, 7.5),
			Vector3(3.6, 0, -32), Vector3(3.6, 0, -46)]:
		var p := _on_ground(p0)
		_cyl(p + Vector3(0, 1.8, 0), 0.07, 3.6, Color("#2F2F2F"), true)
		_cyl(p + Vector3(0, 3.62, 0), 0.32, 0.08, Color("#2F2F2F"))
		_lamp_bulbs.append(_sphere(p + Vector3(0, 3.45, 0), 0.24, Color("#FFF2B3")))
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, 3.6, 0)
		l.light_color = Color("#FFE9A8")
		l.omni_range = 7
		l.light_energy = 1.4
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lamps.append(l)


func _build_station_area() -> void:
	# The platform starts 4 m south of the station hall, which leaves a forecourt between
	# them. The tracks run along z 43.3 and 44.7, and the train stops at TRAIN_Z.
	# A long platform with a yellow warning strip at the track edge
	_box(Vector3(0, 0.4, 40), Vector3(60, 0.8, 4), Color("#B9B3A8"), true)
	_box(Vector3(0, 0.82, 42.1), Vector3(60, 0.04, 0.5), Color("#F2C230"))
	# Gravel track bed, then the sleepers and the rails
	_box(Vector3(0, 0.02, 44), Vector3(124, 0.06, 4.6), Color("#8C8577"))
	var sleeper_x: Array = []
	var sleeper_c: Array = []
	for x in range(-60, 61, 2):
		sleeper_x.append(Transform3D(Basis(), Vector3(x, 0.08, 44)))
		sleeper_c.append(Color("#6B4F3A"))
	var sl := BoxMesh.new()
	sl.size = Vector3(0.4, 0.12, 3)
	_multimesh(sl, sleeper_x, sleeper_c)
	_box(Vector3(0, 0.2, 43.3), Vector3(124, 0.12, 0.12), Color("#7A7A7A"))
	_box(Vector3(0, 0.2, 44.7), Vector3(124, 0.12, 0.12), Color("#7A7A7A"))
	_build_train()
	# Canopy: steel columns and a pale glass roof over the platform
	for x in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		_box(Vector3(x, 2.4, 38.4), Vector3(0.3, 4.8, 0.3), Color("#5B6572"), true)
		_box(Vector3(x, 2.4, 41.6), Vector3(0.3, 4.8, 0.3), Color("#5B6572"), true)
	_box(Vector3(0, 4.9, 40.0), Vector3(54, 0.12, 4.6), Color("#7F8A96"))
	_box(Vector3(0, 4.7, 40.0), Vector3(53.6, 0.08, 4.2), Color("#9FD3EB"))
	# Platform furniture: a bench under the canopy and a litter bin
	_box(Vector3(-17.0, 0.9, 38.7), Vector3(2.2, 0.08, 0.45), Color("#8B5A3C"), true)
	_box(Vector3(-17.0, 0.5, 38.7), Vector3(2.0, 0.08, 0.4), Color("#8B5A3C"))
	_box(Vector3(-17.0, 1.25, 38.5), Vector3(2.2, 0.6, 0.06), Color("#8B5A3C"))
	_cyl(Vector3(16.0, 0.6, 38.6), 0.28, 1.2, Color("#2E7D4F"), true)
	# A ramp up onto the platform from the forecourt (0.9.38): ground at z 34, the platform top (0.82 m)
	# at z 38, 3 m wide, between the canopy columns at x -12 and 0. The box is tilted about x, and its
	# collider tilts with it, so you walk up it. Before, nothing led onto the platform.
	# 0.9.39: moved to x -9.5 (it spans -11 to -8), so it no longer runs into the hall's west wall at x -7.
	var ramp_angle := atan2(0.82, 4.0)
	var ramp := _box(Vector3(-9.5, 0.36, 36.0),Vector3(3.0, 0.2, sqrt(4.0 * 4.0 + 0.82 * 0.82)), Color("#B9B3A8"), true)
	ramp.rotation.x = -ramp_angle
	# Departure board at the platform's west end, out of the station hall's shadow (the hall spans x -7 to 7).
	# It faces north, to the forecourt, and its letters are bigger so they can be read from there.
	var dep := Node3D.new()
	dep.position = Vector3(-27.0, 2.4, 38.2)
	dep.rotation_degrees.y = 180.0
	add_child(dep)
	_box_in(dep, Vector3(0, 0, 0), Vector3(5.2, 2.4, 0.1), Color("#111111"), true)
	_box_in(dep, Vector3(0, -1.8, 0), Vector3(0.12, 1.2, 0.12), Color("#3A424C"), true)    # a post from the platform up to the board
	MeshBaker.bake_static(dep)
	_label(dep, "AVGÅNG · DEPARTURES", Vector3(0, 0.78, 0.07), 40, Color("#FFD200"), false,
		"Departures: the trains that leave from this platform")
	_label(dep, "11:04  Uppsala C    1", Vector3(0, 0.2, 0.07), 38, Color("#FFFFFF"))
	_label(dep, "11:19  Stockholm C  2", Vector3(0, -0.2, 0.07), 38, Color("#FFFFFF"))
	_label(dep, "11:34  Uppsala C    1", Vector3(0, -0.6, 0.07), 38, Color("#FFFFFF"))
	# Ticket machine by the stairs, with its label facing the station hall
	_box(Vector3(-22.0, 1.0, 38.6), Vector3(0.8, 2.0, 0.6), Color("#2B2F36"), true)
	_box(Vector3(-22.0, 1.6, 38.27), Vector3(0.5, 0.4, 0.04), Color("#7FD1E8"))
	var tickets := _label(self, "Biljetter", Vector3(-22.0, 2.5, 38.2), 44, Color("#0B3D91"), true,
		"Tickets: buy at the machine or at the counter in the station building")
	tickets.rotation_degrees.y = 180.0
	# Platform signs (blue, white text), facing the station hall. One at each end of the platform (0.9.38):
	# they were at x ±10, behind the hall, so they could not be seen from the street.
	for sx in [-20.0, 27.0]:
		var ps := Node3D.new()
		ps.position = Vector3(sx, 0.8, 38.3)
		ps.rotation_degrees.y = 180
		add_child(ps)
		_box_in(ps, Vector3(-0.9, 1.0, 0), Vector3(0.1, 2.0, 0.1), Color("#555555"))
		_box_in(ps, Vector3(0.9, 1.0, 0), Vector3(0.1, 2.0, 0.1), Color("#555555"))
		_box_in(ps, Vector3(0, 2.1, 0), Vector3(2.2, 0.7, 0.08), Color("#1F4E9C"))
		MeshBaker.bake_static(ps)
		_label(ps, "Spår 1", Vector3(0, 2.1, 0.06), 60, Color("#FFFFFF"), false, "Platform 1 (spår = track)")
	# Railway fences: low white fences along the back of the platform, out past its ends
	for seg in [[-66.0, -31.0], [31.0, 66.0]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		_box(Vector3((x0 + x1) / 2.0, 0.55, 38.0), Vector3(x1 - x0, 0.08, 0.08), Color("#F2EFE6"), true)
		_box(Vector3((x0 + x1) / 2.0, 0.85, 38.0), Vector3(x1 - x0, 0.08, 0.08), Color("#F2EFE6"))
		var posts: Array = []
		var post_c: Array = []
		var x := x0
		while x <= x1:
			posts.append(Transform3D(Basis(), Vector3(x, 0.5, 38.0)))
			post_c.append(Color("#F2EFE6"))
			x += 2.0
		var post := BoxMesh.new()
		post.size = Vector3(0.12, 1.0, 0.12)
		_multimesh(post, posts, post_c)
	# Bus stop: a bench and a small shelter next to the "Hållplats" sign
	_box(Vector3(9.6, 0.45, 20), Vector3(0.6, 0.12, 2.2), Color("#8B5A3C"), true)
	_box(Vector3(10.1, 1.3, 20), Vector3(0.08, 2.6, 2.6), Color("#BFD9EA"), true)
	_box(Vector3(9.7, 2.62, 20), Vector3(1.0, 0.08, 2.8), Color("#555555"))
	# Bikes parked by the station (with a simple rack)
	var bike_cols := [Color("#E63946"), Color("#4D9DE0"), Color("#90BE6D"), Color("#FFD166")]
	for i in 4:
		_bike(Vector3(-7.6 + i * 0.75, 0, 23.2), bike_cols[i])
	_box(Vector3(-6.5, 0.25, 22.55), Vector3(3.2, 0.06, 0.06), Color("#8C8C8C"))


## A bicycle: two thin wheels, a diamond frame, saddle and handlebars.
func _bike(pos: Vector3, c: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var tire := TorusMesh.new()
	tire.inner_radius = 0.27
	tire.outer_radius = 0.33
	tire.rings = 20
	tire.ring_segments = 6
	for wz in [-0.5, 0.5]:
		var wheel := MeshInstance3D.new()
		wheel.mesh = tire
		wheel.material_override = Mat.toon(Color("#2A2A2A"))
		wheel.rotation_degrees.z = 90
		wheel.position = Vector3(0, 0.33, wz)
		root.add_child(wheel)
		_rod(root, Vector3(0, 0.33, wz - 0.3), Vector3(0, 0.33, wz + 0.3), 0.008, Color("#9A9A9A"))   # spokes
	var rear := Vector3(0, 0.33, -0.5)
	var front := Vector3(0, 0.33, 0.5)
	var crank := Vector3(0, 0.3, -0.02)
	var seat := Vector3(0, 0.78, -0.18)
	var head := Vector3(0, 0.78, 0.36)
	_rod(root, rear, crank, 0.022, c)
	_rod(root, crank, seat, 0.025, c)
	_rod(root, rear, seat, 0.02, c)
	_rod(root, crank, head, 0.025, c)
	_rod(root, seat, head, 0.022, c)
	_rod(root, head, front, 0.02, Color("#B0B0B0"))         # fork
	_rod(root, head, head + Vector3(0, 0.16, 0.03), 0.02, Color("#B0B0B0"))
	_rod(root, head + Vector3(-0.24, 0.17, 0.0), head + Vector3(0.24, 0.17, 0.0), 0.018, Color("#2A2A2A"))   # handlebar
	_box_in(root, seat + Vector3(0, 0.05, 0), Vector3(0.12, 0.05, 0.24), Color("#2A2A2A"))   # saddle
	_box_in(root, Vector3(0, 0.62, -0.62), Vector3(0.14, 0.03, 0.22), Color("#555555"))      # rack
	MeshBaker.bake_static(root)


## A thin rod (cylinder) from a to b.
func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = Mat.toon(c)
	var dir := (b - a).normalized()
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (a + b) / 2.0)
	parent.add_child(mi)


# ------------------------------------------------------------------- train
## A commuter train arrives, stops, passengers get off and on, and it leaves.
var _train: Node3D
var _train_state := "away"
var _train_timer := 8.0
var _train_x := -140.0
const TRAIN_STOP_X := 0.0
const WalkerScript := preload("res://scripts/world/walker.gd")


const TRAIN_Z := 44.0        # the tracks run at z 43.3 and 44.7 (see _build_station_area)
# The shell of the train from the middle of the body (x 12.4) to the front (x 14.6). Each row:
# [x, half width, middle height, half height, roundness]. Roundness 2 is an ellipse; higher
# values give flatter sides and squarer corners.
const NOSE_KEYS := [[12.4, 1.43, 1.9, 1.35, 3.4], [13.4, 1.36, 1.86, 1.27, 3.0], [14.2, 1.16, 1.8, 1.12, 2.6], [14.6, 0.95, 1.75, 0.95, 2.3]]


func _build_train() -> void:
	# A Swedish regional train: one smooth grey shell with rounded roof corners and a rounded
	# nose at each end, a blue skirt, an orange stripe, a windscreen and lamps in each cab,
	# and a lowered pantograph. No horn: Swedish trains do not sound one when they leave.
	_train = Node3D.new()
	_train.position = Vector3(_train_x, 0, TRAIN_Z)
	add_child(_train)
	var g := Geo.new()
	var grey := Color("#E9ECEF")
	var blue := Color("#1F4E8C")
	var orange := Color("#F39C12")
	var glass := Color("#2F3B4A")
	var dark := Color("#3A4A5A")
	# The shell: one cross-section per row of NOSE_KEYS, from the back nose to the front nose
	var rings: Array = []
	for i in range(NOSE_KEYS.size() - 1, -1, -1):
		var k: Array = NOSE_KEYS[i]
		rings.append(_train_ring(-float(k[0]), float(k[1]), float(k[2]), float(k[3]), float(k[4])))
	for row in NOSE_KEYS:
		rings.append(_train_ring(float(row[0]), float(row[1]), float(row[2]), float(row[3]), float(row[4])))
	g.loft(rings, [[1.35, blue], [1.5, orange], [99.0, grey]])
	# Side windows on both sides; the platform side (-z) also has doors at the car centres
	for wx in [-11.0, -8.0, -5.0, -2.5, 2.5, 5.0, 8.0, 11.0]:
		g.quad(Vector3(wx, 2.3, 1.46), Vector3(0.42, 0, 0), Vector3(0, 0.3, 0), Vector3(0, 0, 1), glass)
		g.quad(Vector3(wx, 2.3, -1.46), Vector3(0.42, 0, 0), Vector3(0, 0.3, 0), Vector3(0, 0, -1), glass)
	for dx in [-9.5, 0.0, 9.5]:
		g.quad(Vector3(dx, 1.6, -1.46), Vector3(0.45, 0, 0), Vector3(0, 0.6, 0), Vector3(0, 0, -1), dark)
	# Windscreen and lamps in each cab: white headlights at the front, red lamps at the back
	for sx in [-1.0, 1.0]:
		g.quad(Vector3(sx * 14.66, 2.2, 0), Vector3(0, 0, 0.6), Vector3(0, 0.3, 0), Vector3(sx, 0, 0), glass)
		var lamp := Color("#FFF6D5") if sx > 0.0 else Color("#C0392B")
		for lz in [-0.55, 0.55]:
			g.quad(Vector3(sx * 14.66, 1.3, lz), Vector3(0, 0, 0.14), Vector3(0, 0.1, 0), Vector3(sx, 0, 0), lamp)
	# Air conditioning on the roof of the outer cars, and the lowered pantograph in the middle
	for cx in [-9.5, 9.5]:
		g.box(Vector3(cx, 3.38, 0), Vector3(3.0, 0.3, 1.9), Color("#C7CDD3"))
	g.box(Vector3(0, 3.3, 0), Vector3(1.6, 0.18, 0.8), Color("#2B2F36"))
	g.box(Vector3(0, 3.5, 0), Vector3(2.2, 0.08, 0.12), Color("#2B2F36"))
	# Bogies (the wheel frames) under the body, sitting on the rails
	for bx in [-11.0, -5.0, 5.0, 11.0]:
		g.box(Vector3(bx, 0.42, 0), Vector3(1.9, 0.3, 2.3), Color("#2B2F36"))
	# The body is solid, as the buses and trams are (it moves with the train), so the boards on its side stand on it
	g.solids.append([Vector3(0, 1.9, 0), Vector3(29.4, 2.7, 2.9)])
	g.attach(_train, Mat.vertex_colored(false))
	# Destination boards above the doors on the platform side, set just off the curved side
	for cx in [-9.5, 0.0, 9.5]:
		var side_z := _train_side_z(1.43, 1.9, 1.35, 3.4, 2.85)
		var board := _label(_train, "Uppsala C", Vector3(cx, 2.85, -side_z - 0.03), 40, Color("#FFBF00"))
		board.rotation_degrees.y = 180.0
		board.pixel_size = 0.009


## One cross-section of the train body: a rounded shape (a superellipse) at position x,
## with half width a, centred at height yc with half height b. ex is the roundness (NOSE_KEYS).
func _train_ring(x: float, a: float, yc: float, b: float, ex: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for j in 28:
		var t := TAU * float(j) / 28.0
		var cs := cos(t)
		var sn := sin(t)
		pts.append(Vector3(x, yc + b * signf(sn) * pow(absf(sn), 2.0 / ex), a * signf(cs) * pow(absf(cs), 2.0 / ex)))
	return pts


## How far the body's side is from the middle line at a given height (same shape as _train_ring).
func _train_side_z(a: float, yc: float, b: float, ex: float, y: float) -> float:
	var t := clampf(absf(y - yc) / b, 0.0, 1.0)
	return a * pow(maxf(0.0, 1.0 - pow(t, ex)), 1.0 / ex)


func _update_train(delta: float) -> void:
	if _train == null:
		return
	_train_timer -= delta
	match _train_state:
		"away":
			if _train_timer <= 0.0:
				_train_state = "arriving"
				_train_timer = 10.0
				_train_x = -140.0
				_train.visible = true
				_station_voice("Nu kommer tåget från Stockholm.")
		"arriving":
			var t := clampf(1.0 - _train_timer / 10.0, 0.0, 1.0)
			_train_x = lerpf(-140.0, TRAIN_STOP_X, 1.0 - pow(1.0 - t, 3.0))
			if _train_timer <= 0.0:
				_train_state = "stopped"
				_train_timer = 22.0
				_passengers(true)
		"stopped":
			if _train_timer <= 9.0 and not _train.has_meta("boarding"):
				_train.set_meta("boarding", true)
				_passengers(false)
				_station_voice("Tåget till Uppsala går från spår ett.")
			if _train_timer <= 0.0:
				_train.remove_meta("boarding")
				_train_state = "leaving"
				_train_timer = 10.0
		"leaving":
			var t := clampf(1.0 - _train_timer / 10.0, 0.0, 1.0)
			_train_x = lerpf(TRAIN_STOP_X, 150.0, t * t * t)
			if _train_timer <= 0.0:
				_train_state = "away"
				_train_timer = randf_range(40.0, 70.0)
				_train.visible = false
	_train.position.x = _train_x


## How many passengers who have got off the train may stand about the square at once (0.9.59). A train that comes
## when they are all there leaves its passengers on board, so nobody is left standing about from nowhere.
const IDLE_MAX := 8

## Passengers get off (and walk away past the station) or come and get on.
func _passengers(getting_off: bool) -> void:
	if getting_off and get_tree().get_nodes_in_group("idle_passenger").size() >= IDLE_MAX:
		return
	var skins := ["#FBE0CF", "#F3CDB0", "#E3AE88", "#C68B59", "#A0663D", "#6B4128"]
	for k in randi_range(2, 4):
		var door_x := -9.5 + 9.5 * (k % 3)
		var side := -9.0 if door_x <= 0.0 else 9.0
		# The walk ends on the grass by the station road, clear of the bike lane (0.9.59: it was on the bike lane)
		var path: Array = [Vector3(door_x, 0.8, 42.3), Vector3(door_x, 0.8, 39.3), Vector3(side, 0.8, 39.3),
			Vector3(side, 0.0, 37.6), Vector3(side, 0.0, 30.0), Vector3(side * (6.0 / 9.0), 0.0, 22.0)]
		if not getting_off:
			path.reverse()
		var w := WalkerScript.new()
		add_child(w)
		w.setup({"skin": skins.pick_random(), "hair": ["#1F1A17", "#5B3A29", "#D9A441", "#C8C8C8"].pick_random(),
			"shirt": TOWNSFOLK_COLORS.pick_random(), "hair_style": ["short", "long", "bun", "curly", "ponytail"].pick_random(),
			"outfit": ["shirt", "dress"].pick_random(), "build": ["slim", "average", "round"].pick_random(),
			"height": randf_range(0.9, 1.1)}, path)
		w.boards = not getting_off
		w.position += Vector3(0, 0, 0.6 * k) if getting_off else Vector3.ZERO


## Where the platform's loudspeaker stands, and how far off its announcements can be heard.
const PLATFORM_SPEAKER := Vector3(0, 0, 30)
const PLATFORM_HEARD := 35.0

## Station announcements, through the platform's megaphone speaker. Only heard when you are near the
## platform, and quieter the further off you are (none at all beyond PLATFORM_HEARD).
func _station_voice(text: String) -> void:
	if player == null or Clock.activity != "explore" or Voice.speaking:
		return
	var d: float = player.global_position.distance_to(PLATFORM_SPEAKER)
	if d >= PLATFORM_HEARD:
		return
	var near: float = 1.0 - d / PLATFORM_HEARD
	Voice.speak(text, -1.0, {"gender": "f", "pitch": 0.95}, {"megaphone": true, "gain": 0.5 * near})


# --------------------------------------------------------- sky and weather
## A full day lasts DAY_MINUTES real minutes: sunrise, a bright day, a golden
## sunset and a starry blue night with street lights and glowing windows.
## The weather changes every few minutes between sun, clouds and rain.
## 0.9.39: 48 real minutes a day, so one in-game minute is 2 real seconds (30 times the old 1 second).
const DAY_MINUTES := 48.0
## The harbour fishing spot (0.9.76): on the quay's walkable middle. The same as fishing.gd SPOT_X and SPOT_Z.
## The quay is two pieces with the bridge gap between them (x -8..8), so the spot is the west piece's middle.
const FISH_SPOT := Vector2(-11.5, -54.5)
## The weekly race's start and finish (0.9.76): the crossing of street 2 with street 2 (city.gd line_x, line_z).
## The same as the first point of every route in race.gd.
const RACE_START := Vector2i(2, 2)
const CLOUD_CLUSTERS := 40          # clouds in the sky (each is a few puffs)
const CLOUD_SPAN := 800.0           # the sky of clouds wraps around every 800 m
var day_hour := 10.0
var weather := "sun"
var _weather_timer := 240.0
var _clouds: Array = []
var _rain: CPUParticles3D
var _snow: CPUParticles3D
var _sky_mat: ProceduralSkyMaterial
var _lamp_bulbs: Array = []
var _cloud_mat: Material
var _cloud_mm: MultiMeshInstance3D
var _sun_disc: MeshInstance3D


func _build_sky_extras() -> void:
	# All clouds are ONE multimesh (one draw call); each cloud is a few puffs.
	_cloud_mat = Mat.toon(Color("#FFFFFF")).duplicate()     # own copy: it changes colour with the weather
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 10
	puff.rings = 5
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = puff
	var puffs: Array = []
	# The camera looks down about 20 degrees, so the top of the picture only reaches
	# about 10 degrees above the horizon. Clouds sit low (about 30 m up) and far
	# enough away (150 m and more) to show in that strip of sky, spread over the
	# whole city so one is almost always in view.
	for i in CLOUD_CLUSTERS:
		var centre := Vector3(rng.randf_range(-CLOUD_SPAN * 0.5, CLOUD_SPAN * 0.5), rng.randf_range(26.0, 34.0), rng.randf_range(-CLOUD_SPAN * 0.5, CLOUD_SPAN * 0.5))
		for k in rng.randi_range(4, 6):
			var r := rng.randf_range(4.5, 8.0)
			puffs.append([i, centre + Vector3(k * 5.0 - 12.0 + rng.randf_range(-2, 2), rng.randf_range(-1, 2), rng.randf_range(-4, 4)),
				Vector3(r, r * 0.6, r)])
	mm.instance_count = puffs.size()
	_cloud_mm = MultiMeshInstance3D.new()
	_cloud_mm.multimesh = mm
	_cloud_mm.material_override = _cloud_mat
	_cloud_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cloud_mm)
	_clouds = puffs
	_place_clouds(0.0)
	# Rain: falling streaks that follow the player
	_rain = CPUParticles3D.new()
	_rain.amount = 350
	_rain.lifetime = 1.2
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(22, 0.5, 22)
	_rain.direction = Vector3.DOWN
	_rain.spread = 3.0
	_rain.initial_velocity_min = 16.0
	_rain.initial_velocity_max = 20.0
	_rain.gravity = Vector3(0, -9.8, 0)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.02, 0.45, 0.02)
	_rain.mesh = streak
	_rain.material_override = Mat.flat(Color("#B9C9DA"))
	_rain.emitting = false
	add_child(_rain)
	# Snow: slow flakes that drift down around the player (the same follow as the rain)
	_snow = CPUParticles3D.new()
	_snow.amount = 300
	_snow.lifetime = 6.0
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(24, 0.5, 24)
	_snow.direction = Vector3.DOWN
	_snow.spread = 30.0
	_snow.initial_velocity_min = 0.8
	_snow.initial_velocity_max = 1.2
	_snow.gravity = Vector3(0.15, -0.25, 0.1)
	var flake := BoxMesh.new()
	flake.size = Vector3(0.07, 0.07, 0.07)
	_snow.mesh = flake
	_snow.material_override = Mat.flat(Color("#FFFFFF"))
	_snow.emitting = false
	add_child(_snow)
	_window_mat.albedo_color = Color("#9CC9E8")
	_window_mat.emission_enabled = true
	_window_mat.emission = Color("#FFD27A")
	_window_mat.emission_energy_multiplier = 0.0


func _update_sky(delta: float) -> void:
	if _sky_mat == null:
		return
	var prev_hour := day_hour
	day_hour = fmod(day_hour + delta * 24.0 / (DAY_MINUTES * 60.0), 24.0)
	# The clock passed midnight: a new game day in the calendar (0.9.76). The hour is kept for the saves.
	if day_hour < prev_hour:
		Progress.advance_day()
	Progress.clock_hour = day_hour
	# Sun height: +1 at noon, 0 at 6:00 and 18:00, negative at night
	var h := sin((day_hour - 6.0) / 12.0 * PI)
	var elev := h * 62.0
	sun.rotation_degrees = Vector3(-maxf(elev, 8.0), lerpf(-110.0, 110.0, clampf((day_hour - 5.0) / 14.0, 0.0, 1.0)), 0)
	var daylight := clampf(h * 3.0, 0.0, 1.0)           # 0 = night, 1 = full day
	var golden := clampf(1.0 - absf(h) * 4.0, 0.0, 1.0)  # sunrise/sunset glow
	var cloud_target := 0.0 if weather == "sun" else (0.5 if weather == "cloudy" else 1.0)
	_cloud_level = move_toward(_cloud_level, cloud_target, delta / 30.0)
	_rain_level = move_toward(_rain_level, 1.0 if weather == "rain" else 0.0, delta / 25.0)
	_snow_level = move_toward(_snow_level, 1.0 if weather == "snow" else 0.0, delta / 25.0)
	Sfx.set_rain_level(_rain_level)
	Sfx.set_indoors(is_inside())
	var cloudiness := _cloud_level
	sun.light_energy = lerpf(0.12, 1.1, daylight) * (1.0 - 0.6 * cloudiness)
	sun.light_color = Color("#FFF2D8").lerp(Color("#FFB070"), golden).lerp(Color("#9DB4FF"), 1.0 - daylight)
	sun.shadow_enabled = daylight > 0.2 and int(Settings.get_value("graphics_quality")) >= 1 and cloudiness < 0.9
	var day_top := Color("#5DB0EC").lerp(Color("#7F8C99"), cloudiness)
	var day_hor := Color("#D8EEF8").lerp(Color("#B8C2CC"), cloudiness)
	var top := Color("#0B1026").lerp(day_top, daylight)
	var hor := Color("#1F2A4A").lerp(day_hor, daylight).lerp(Color("#F4A261"), golden * 0.7 * (1.0 - cloudiness))
	_sky_mat.sky_top_color = top
	_sky_mat.sky_horizon_color = hor
	_sky_mat.ground_horizon_color = hor
	# The sky fill is gentler in the day, so the sun carries the modelling of the walls (0.9.94: was 0.35 to 0.95)
	env.ambient_light_energy = lerpf(0.3, 0.55, daylight) * (1.0 - 0.25 * cloudiness)
	# Fog: a light haze in the rain (kept thin, so you can still see far), thicker only on Ultra
	var haze: Array = [0.0, 0.0, 0.001, 0.0016]
	var base_fog: float = float(haze[clampi(int(Settings.get_value("graphics_quality")), 0, 3)])
	env.fog_enabled = base_fog > 0.0 or _rain_level > 0.02 or _snow_level > 0.02
	env.fog_density = base_fog + 0.0012 * _rain_level + 0.0016 * _snow_level
	# Street lights and windows at night
	var night := 1.0 - daylight
	_window_mat.emission_energy_multiplier = night * 1.6
	Mat.set_night(night)             # the city's windows light up one by one
	Mat.set_wet(_rain_level)         # streets and roofs turn dark and glossy in the rain
	var lights_on := night > 0.5
	for l in _lamps:
		l.visible = lights_on and int(Settings.get_value("graphics_quality")) >= 1
	for bulb in _lamp_bulbs:
		bulb.material_override = Mat.flat(Color("#FFE9A8") if lights_on else Color("#D8D8D0"))
	# Clouds drift with the wind; grey in bad weather
	if Engine.get_process_frames() % 3 == 0:
		_place_clouds(_t * 1.6)
	var cloud_c := Color("#FFFFFF").lerp(Color("#8E979F"), cloudiness).lerp(Color("#2A3350"), 1.0 - daylight)
	_cloud_mat.set_shader_parameter("albedo", cloud_c)
	var shown := int(lerpf(18.0, float(CLOUD_CLUSTERS), _cloud_level))
	var count := 0
	for pf in _clouds:
		if pf[0] < shown:
			count += 1
	_cloud_mm.multimesh.visible_instance_count = count
	# Rain follows the player, and fades in and out with the weather
	_rain.emitting = _rain_level > 0.02
	_rain.scale_amount_min = 0.25 + 0.75 * _rain_level
	_rain.scale_amount_max = 0.35 + 0.65 * _rain_level
	if _rain.emitting:
		_rain.global_position = player.global_position + Vector3(0, 16, 0)
	_snow.emitting = _snow_level > 0.02
	if _snow.emitting:
		_snow.global_position = player.global_position + Vector3(0, 14, 0)
	_weather_timer -= delta
	if _weather_timer <= 0.0:
		_weather_timer = randf_range(150.0, 300.0)
		# Weather changes step by step: sun, then clouds, then sun, rain or snow, then clouds again
		var next := "cloudy"
		if weather == "cloudy":
			var roll := randf()
			next = "rain" if roll < 0.35 else ("snow" if roll < 0.5 else "sun")
		elif weather == "rain" or weather == "snow":
			next = "cloudy"
		set_weather(next)


func _place_clouds(drift: float) -> void:
	var mm := _cloud_mm.multimesh
	for i in _clouds.size():
		var pf: Array = _clouds[i]
		var pos: Vector3 = pf[1]
		pos.x = fposmod(pos.x + drift + CLOUD_SPAN * 0.5, CLOUD_SPAN) - CLOUD_SPAN * 0.5
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(pf[2]), pos))


func set_weather(w: String) -> void:
	if w == weather:
		return
	weather = w
	# The talk knows sun, cloudy and rain; snow reads as cloudy there
	Content.weather = "cloudy" if w == "snow" else w
	var q := int(Settings.get_value("graphics_quality"))
	_rain.amount = 120 if q == 0 else 350
	_snow.amount = 160 if q == 0 else 420
	Sfx.set_ambience(1.0 if w == "sun" else (0.4 if w == "cloudy" else 0.0))
	var sv := "Solen skiner!"
	var en := "The sun is shining!"
	if w == "cloudy":
		sv = "Det blir molnigt."
		en = "It's getting cloudy."
	elif w == "rain":
		sv = "Det börjar regna!"
		en = "It's starting to rain!"
	elif w == "snow":
		sv = "Det börjar snöa!"
		en = "It's starting to snow!"
	area_entered.emit({"name": sv, "name_en": en})


# ------------------------------------------------------------------ forest
## The nature trail: a winding dirt path through pines and birches, a lake,
## rocks, mushrooms, blueberries and signs. Sven the guide and two hikers
## teach nature words here.
const FOREST_RECT := Rect2(-66, 17, 40, 20)     # stays south of the railway (z 38-44)


func _build_forest() -> void:
	var trail: Array = []
	for p in Content.world.get("forest_trail", []):
		trail.append(Vector3(p[0], 0, p[1]))
	if trail.is_empty():
		return
	# Dirt path
	for i in trail.size() - 1:
		var a: Vector3 = trail[i]
		var b: Vector3 = trail[i + 1]
		var seg := _box((a + b) / 2.0 + Vector3(0, 0.025, 0), Vector3(2.2, 0.05, a.distance_to(b) + 1.2), Color("#9C7A54"))
		seg.rotation.y = atan2(b.x - a.x, b.z - a.z)
	var lake_d: Array = Content.world.get("lake", [-50, 35, 4.5])
	var lake := Vector3(lake_d[0], 0, lake_d[1])
	var lake_r: float = lake_d[2]
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = lake_r
	disc.bottom_radius = lake_r
	disc.height = 0.04
	disc.radial_segments = 32
	water.mesh = disc
	var wm := Mat.shader_mat(Mat.WATER_SHADER).duplicate() as ShaderMaterial
	wm.set_shader_parameter("wave", 0.02)
	water.material_override = wm
	water.position = lake + Vector3(0, 0.06, 0)
	add_child(water)
	var lake_body := StaticBody3D.new()
	var lcs := CollisionShape3D.new()
	var lcyl := CylinderShape3D.new()
	lcyl.radius = lake_r
	lcyl.height = 2.0
	lcs.shape = lcyl
	lake_body.position = lake + Vector3(0, 1, 0)
	lake_body.add_child(lcs)
	add_child(lake_body)
	# Trees, rocks, mushrooms and berries, kept off the path and out of the lake
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var trunks: Array = []
	var trunk_c: Array = []
	var cones: Array = []
	var cone_c: Array = []
	var crowns: Array = []
	var crown_c: Array = []
	var rocks: Array = []
	var rock_c: Array = []
	var shrooms: Array = []
	var shroom_c: Array = []
	var berries: Array = []
	var berry_c: Array = []
	var placed := 0
	var tries := 0
	while placed < 60 and tries < 600:
		tries += 1
		var p := Vector3(rng.randf_range(FOREST_RECT.position.x + 1, FOREST_RECT.end.x - 1), 0, rng.randf_range(FOREST_RECT.position.y + 1, FOREST_RECT.end.y - 1))
		if _dist_to_path(p, trail) < 2.6 or p.distance_to(lake) < lake_r + 2.0:
			continue
		placed += 1
		var sc := rng.randf_range(0.9, 1.5)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.3 * sc
		cyl.height = 3.0
		cs.shape = cyl
		body.position = p + Vector3(0, 1.5, 0)
		body.add_child(cs)
		add_child(body)
		if rng.randf() < 0.65:
			trunks.append(Transform3D(Basis.from_scale(Vector3(0.22, 1.0, 0.22) * sc), p + Vector3(0, 0.9 * sc, 0)))
			trunk_c.append(Color("#6B4A33"))
			for k in 3:
				cones.append(Transform3D(Basis.from_scale(Vector3(1.8 - k * 0.45, 1.0, 1.8 - k * 0.45) * sc), p + Vector3(0, (2.0 + k * 1.2) * sc, 0)))
				cone_c.append(Color("#2F6B3A").lerp(Color("#3F8A45"), rng.randf()))
		else:
			trunks.append(Transform3D(Basis.from_scale(Vector3(0.16, 1.9, 0.16) * sc), p + Vector3(0, 1.9 * sc, 0)))
			trunk_c.append(Color("#F2F2EC"))
			crowns.append(Transform3D(Basis.from_scale(Vector3.ONE * 1.6 * sc), p + Vector3(0, 4.4 * sc, 0)))
			crown_c.append(Color("#8CC63F").lerp(Color("#6FAE3A"), rng.randf()))
			crowns.append(Transform3D(Basis.from_scale(Vector3.ONE * 1.1 * sc), p + Vector3(0.7, 3.8 * sc, 0.4)))
			crown_c.append(Color("#7DB733"))
	for i in 40:
		var p := Vector3(rng.randf_range(FOREST_RECT.position.x + 1, FOREST_RECT.end.x - 1), 0, rng.randf_range(FOREST_RECT.position.y + 1, FOREST_RECT.end.y - 1))
		if p.distance_to(lake) < lake_r + 0.5:
			continue
		var on_path := _dist_to_path(p, trail) < 1.3
		match i % 4:
			0:
				if on_path:
					continue
				var r := rng.randf_range(0.3, 0.9)
				rocks.append(Transform3D(Basis.from_scale(Vector3(r * 1.3, r * 0.7, r)), p + Vector3(0, r * 0.3, 0)))
				rock_c.append(Color("#8E8E8A").lerp(Color("#A9A9A3"), rng.randf()))
			1:
				if on_path:
					continue
				shrooms.append(Transform3D(Basis.from_scale(Vector3(0.05, 0.12, 0.05)), p + Vector3(0, 0.12, 0)))
				shroom_c.append(Color("#F4EFE0"))
				shrooms.append(Transform3D(Basis.from_scale(Vector3(0.16, 0.09, 0.16)), p + Vector3(0, 0.25, 0)))
				shroom_c.append(Color("#E63946") if rng.randf() < 0.6 else Color("#D9A441"))
			_:
				if on_path:
					continue
				berries.append(Transform3D(Basis.from_scale(Vector3(0.45, 0.3, 0.45)), p + Vector3(0, 0.2, 0)))
				berry_c.append(Color("#4F8A3C"))
				for k in 3:
					berries.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.06), p + Vector3(randf_range(-0.3, 0.3), 0.42, randf_range(-0.3, 0.3))))
					berry_c.append(Color("#3B4CB8"))
	var unit := SphereMesh.new()
	unit.radius = 1.0
	unit.height = 2.0
	unit.radial_segments = 12
	unit.rings = 6
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 1.0
	trunk_mesh.bottom_radius = 1.0
	trunk_mesh.height = 2.0
	trunk_mesh.radial_segments = 8
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.0
	cone_mesh.bottom_radius = 1.0
	cone_mesh.height = 1.8
	cone_mesh.radial_segments = 10
	_multimesh(trunk_mesh, trunks, trunk_c)
	_multimesh(cone_mesh, cones, cone_c)
	_multimesh(_leaf_mesh(), crowns, crown_c, true)
	_multimesh(unit, rocks, rock_c)
	_multimesh(unit, shrooms, shroom_c)
	_multimesh(unit, berries, berry_c)
	# A big rock by the trail (Sven's "Akta dig för stenen!")
	var big := _sphere(Vector3(-44, 0.6, 21.5), 1.0, Color("#8E8E8A"))
	big.scale = Vector3(1.4, 0.8, 1.1)
	# Signs (point at them for English)
	_street_sign("Naturstig", Vector3(-36, 0, 17.5), 0, "Nature trail. A walk with nature words on the way.")
	_street_sign("Allemansrätten", Vector3(-41, 0, 18.5), 0,
		"The right of public access: everyone may walk in nature, pick berries and flowers, and camp one night, as long as you take care of nature.")
	var moose := Node3D.new()
	moose.position = Vector3(-47, 0, 26)
	moose.rotation_degrees.y = 60
	add_child(moose)
	_box_in(moose, Vector3(0, 1.0, 0), Vector3(0.08, 2.0, 0.08), Color("#555555"), true)
	var tri := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.7
	tm.height = 1.1
	tm.radial_segments = 3
	tri.mesh = tm
	tri.material_override = Mat.toon(Color("#FFD400"))
	tri.rotation_degrees = Vector3(90, 0, 0)
	tri.position = Vector3(0, 2.4, 0)
	tri.scale = Vector3(1, 0.1, 1)
	moose.add_child(tri)
	_label(moose, "ÄLG", Vector3(0, 2.3, 0.08), 44, Color("#111111"), false, "Moose crossing! (älg = moose). Moose are big and wild: keep your distance.")
	# Bench by the lake
	_box(lake + Vector3(0, 0.45, lake_r + 1.6), Vector3(2.2, 0.12, 0.6), Color("#8B5A3C"), true)


func _dist_to_path(p: Vector3, pts: Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _build_gardens(plots: Array) -> void:
	var veg := [Color("#F77F00"), Color("#E63946"), Color("#6A994E"), Color("#D4A373")]
	var veg_x: Array = []
	var veg_c: Array = []
	_crops = []
	var i := 0
	for p in plots:
		var c := Vector3(p[0], 0, p[1])
		_box(c + Vector3(0, 0.15, 0), Vector3(7, 0.3, 6), Color("#6B4A33"), true)
		for row in 3:
			for col in 5:
				var pos := c + Vector3(-2.6 + col * 1.3, 0.42, -1.8 + row * 1.8)
				# 0.9.44: each vegetable can be clicked to pick it (see crop_key_at)
				_crops.append({"key": "%d_%d_%d" % [i, row, col], "pos": pos, "k": veg_x.size()})
				veg_x.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.22), pos))
				veg_c.append(veg[(i + row) % veg.size()])
				veg_x.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.14), pos + Vector3(0, 0.25, 0)))
				veg_c.append(Color("#4F8A3C"))
		# Small white fence
		for fx in range(-3, 4):
			_box(c + Vector3(fx, 0.45, 3.2), Vector3(0.12, 0.9, 0.12), TRIM, true)
		_box(c + Vector3(0, 0.7, 3.2), Vector3(7, 0.1, 0.08), TRIM, true)
		i += 1
	var unit := SphereMesh.new()
	unit.radius = 1.0
	unit.height = 2.0
	unit.radial_segments = 12
	unit.rings = 6
	_crop_xf = veg_x.duplicate()
	_crop_mm = _multimesh(unit, veg_x, veg_c)
	refresh_gardens()
	# A sign at the gardens, with the English shown when you hover over it
	if plots.size() > 0:
		var first: Array = plots[0]
		_street_sign("Gemenskapsträdgården", Vector3(float(first[0]) - 4.6, 0, float(first[1]) + 4.2), 0.0,
			"Community gardens (gemenskapsträdgård = a garden that neighbours share and grow food in together)")


## Things out in the city that E uses on foot: the drinking fountain in the square, fountains and
## public toilets (WC) on the pavements, and a crate by each community garden plot to pick
## vegetables from. Each has a position, how far away you can be, and what it does (main.gd).
## The harbour fishing spot and the weekly race's start (0.9.76). Both are street things: press E to use them.
## The race start has a post and a plate on the pavement corner, off the road; the runner starts and stops there.
func _build_activities() -> void:
	var spot := Vector3(FISH_SPOT.x, 0.0, FISH_SPOT.y)
	_add_street_thing("fish", "quay", spot, 2.2)
	_label(self, "Fiske · Fishing", spot + Vector3(0.0, 2.4, 0.0), 26, Color("#1F4E8C"), true,
		"fishing from the harbour quay: press E to fish, when it is open (the calendar is in Goals)")
	var start := Vector3(CityScript.line_x(RACE_START.x), 0.0, CityScript.line_z(RACE_START.y))
	var sign_at := start + Vector3(-6.0, 0.0, -6.0)
	_box(sign_at + Vector3(0.0, 1.1, 0.0), Vector3(0.12, 2.2, 0.12), Color("#5A3E2B"), true)
	_box(sign_at + Vector3(0.0, 2.5, 0.0), Vector3(1.4, 0.55, 0.08), Color("#FFFFFF"), false)
	_add_street_thing("race", "start", sign_at, 3.0)
	_label(self, "Start · Mål", sign_at + Vector3(0.0, 3.1, 0.0), 26, Color("#1F4E8C"), true,
		"the weekly race: press E at the start to begin, and again to stop")


func _build_street_things(plots: Array) -> void:
	street_things = []
	_build_activities()
	# The hidden finds (0.9.41): a small gold object in a fixed corner, for each find you have not made yet
	for f in FindsData.LIST:
		var fd: Dictionary = f
		var fid := String(fd.get("id", ""))
		if Life.found_ids.has(fid):
			continue
		var fpos: Vector3 = fd.get("pos", Vector3.ZERO)
		# A secret (an easter egg) has no object: only the E prompt, when you stand right next to it (0.9.42)
		if bool(fd.get("secret", false)):
			_add_street_thing("find", fid, fpos, 1.6)
			continue
		var coin := _cyl(fpos + Vector3(0, 0.04, 0), 0.1, 0.03, Color("#E9C46A"))
		coin.name = "Find_" + fid
		_add_street_thing("find", fid, fpos, 2.2)
	# (0.9.48: the big fountain in the centre no longer has a drink action; its water is not potable.
	# The drinking fountains beside the public toilets below are still there.)
	for k in TOILET_SPOTS:
		var kerb_at := CityScript.kerb_spot(k.x, k.y, k.z)
		var at := Vector3(kerb_at.x + float(k.z) * (WC_SET_BACK - CityScript.KERB_SPOT_X), kerb_at.y, kerb_at.z + WC_ALONG)
		var id := "%d_%d_%d" % [k.x, k.y, k.z]
		_toilet(at, float(k.z))
		_add_street_thing("toilet", id, at, 2.6)
		var fountain_at := at + Vector3(0.0, 0.0, FOUNTAIN_OFFSET_Z)
		_fountain(fountain_at, float(k.z))
		_add_street_thing("fountain", id, fountain_at, 2.6)
	# 0.9.39: the mini centrums. E at the square's centre counts the visit; the kiosk's two counters sell
	# two café things each (E buys one: it is paid for and eaten or drunk at once).
	for k in CityScript.MINI_NAMES.keys():
		var sq: Vector2i = k
		var name_sq := String(CityScript.MINI_NAMES[sq])
		var c: Vector2 = CityScript.block_rect(sq.x, sq.y).get_center()
		_add_street_thing("square", name_sq, Vector3(c.x, 0.0, c.y), 5.0)
		_label(self, name_sq + " · torget", Vector3(c.x, 6.4, c.y - 10.0), 44, Color("#1F4E8C"), true,
			"a small square with a kiosk and a fountain: press E in the middle to count your visit")
		var sells: Array = CityScript.MINI_SELLS[sq]
		for n in sells.size():
			var kid := String(sells[n])
			var kat := Vector3(c.x + (-1.4 if n == 0 else 1.4), 0.0, c.y - 12.4)
			_add_street_thing("kiosk", kid, kat, 2.2)
			_label(self, "%s · %d kr" % [Life.cafe_name(kid), Life.price_of("cafe", kid)], kat + Vector3(0.0, 1.5, 0.0), 26,
				Color("#7A4A2A"), true, "the kiosk: press E to buy one. It is paid for and eaten or drunk at once.")


## Takes a hidden find out of the town once you have picked it up (0.9.41): its gold object and its E prompt.
func remove_find(id: String) -> void:
	var node := get_node_or_null("Find_" + id)
	if node != null:
		node.queue_free()
	street_things = street_things.filter(func(t): return not (String(t.get("action", "")) == "find" and String(t.get("id", "")) == id))


func _add_street_thing(action: String, id: String, pos: Vector3, reach: float) -> void:
	street_things.append({"action": action, "id": id, "pos": pos, "reach": reach})


## A drinking fountain on the pavement, beside a WC (0.9.30; 0.9.95: set back from the road, with its sign on an arm
## fixed to the column, at the height of a person's eyes, instead of a plate floating over the basin). `side` is +1 for
## the east pavement, -1 for the west one: the sign faces the road, so it can be read from the walkway.
func _fountain(at: Vector3, side: float) -> void:
	# a low round plinth in light concrete, a slim brushed-steel column, a steel bowl with a thin glass rim and water on top
	_cyl(at + Vector3(0, 0.07, 0), 0.34, 0.14, Color("#D9DEE3"), true)
	_cyl(at + Vector3(0, 0.16, 0), 0.3, 0.04, Color("#5FA8D3"))
	_cyl(at + Vector3(0, 0.62, 0), 0.04, 0.9, Color("#C7CED6"), true)
	_cyl(at + Vector3(0, 1.1, 0), 0.17, 0.07, Color("#AEB7C2"))
	_cyl(at + Vector3(0, 1.15, 0), 0.12, 0.02, Color("#9FD3EB"))
	# the sign: a white plate on a short arm from the column, so it is fixed to the fountain and stands at about 1.6 m
	var arm_x := side * -0.2
	_box(at + Vector3(arm_x * 0.5, 1.6, 0), Vector3(absf(arm_x), 0.03, 0.03), Color("#C7CED6"))
	_box(at + Vector3(arm_x, 1.6, 0), Vector3(0.025, 0.3, 0.46), Color("#FFFFFF"), true)
	var board := _label(self, "Drinking fountain\nDricksfontän", at + Vector3(arm_x - side * 0.02, 1.6, 0), 14, Color("#1F4E8C"), true,
		"a drinking fountain: press E, or click it")
	board.rotation.y = -side * PI * 0.5


## A public toilet (WC) against the house line (0.9.30; 0.9.95: its door faces along the walkway, not the road, and it stands
## set back from the kerb). A Falu-red brick cabin with a plinth, a flat roof with an overhang, a blue door on the walkway end,
## two small windows on the road side and a blue WC sign above the door. The walls are solid, so people walk round it.
## `side` is +1 for the east pavement, -1 for the west one: the cabin's back is to the house, its front to the road.
func _toilet(at: Vector3, side: float) -> void:
	var brick := Color("#8C3B2E")
	_box(at + Vector3(0, 0.15, 0), Vector3(1.0, 0.3, 1.84), Color("#6B7078"))              # plinth
	_box(at + Vector3(0, 1.45, 0), Vector3(1.0, 2.3, 1.8), brick, true)                    # walls (solid)
	_box(at + Vector3(0, 2.68, 0), Vector3(1.1, 0.16, 1.9), Color("#3F454E"))              # flat roof with overhang
	# The door on the walkway end (+z), in a dark frame, with a handle
	var dz := 0.905
	_box(at + Vector3(0, 1.25, dz), Vector3(0.9, 1.96, 0.04), Color("#3B3F46"))
	_box(at + Vector3(0, 1.25, dz + 0.012), Vector3(0.78, 1.9, 0.03), Color("#2F6F9F"))
	_box(at + Vector3(0.28, 1.25, dz + 0.035), Vector3(0.05, 0.12, 0.03), Color("#E8C66A"))
	# Two small frosted windows on the road side, either side of the middle
	for z in [-0.5, 0.5]:
		_box(at + Vector3(side * 0.505, 1.95, z), Vector3(0.03, 0.34, 0.34), Color("#BFD9E3"))
	# The WC sign above the door: a blue fascia with the letters on it
	_box(at + Vector3(0, 2.42, dz), Vector3(0.96, 0.3, 0.04), Color("#1F4E8C"))
	_label(self, "WC", at + Vector3(0, 2.42, dz + 0.03), 40, Color("#FFFFFF"), true,
		"a public toilet: press E, or click it")


## Shows the vegetables that are still in the garden, and hides the ones picked today (0.9.44).
## They come back when you sleep (Life.sleep clears the list).
func refresh_gardens() -> void:
	if _crop_mm == null or _crop_mm.multimesh == null:
		return
	var mm := _crop_mm.multimesh
	for cr in _crops:
		var c: Dictionary = cr
		var gone: bool = Life.picked_today.has(c["key"])
		for k in [int(c["k"]), int(c["k"]) + 1]:
			var xf: Transform3D = _crop_xf[k]
			if gone:
				xf.basis = Basis.from_scale(Vector3.ZERO)
			mm.set_instance_transform(k, xf)


## The garden vegetable under the mouse, as its key, or "" (0.9.44). The click ray is cut where the
## vegetables are (CROP_TOP) and the nearest one that is still growing within a short distance wins.
func crop_key_at(screen: Vector2) -> String:
	if camera == null or _crops.is_empty():
		return ""
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.001:
		return ""
	var t := (CROP_TOP - from.y) / dir.y
	if t <= 0.0:
		return ""
	var hit := from + dir * t
	var best := ""
	var best_d := 0.5
	for cr in _crops:
		var c: Dictionary = cr
		if Life.picked_today.has(c["key"]):
			continue
		var p: Vector3 = c["pos"]
		var d := Vector2(p.x - hit.x, p.z - hit.z).length()
		if d < best_d:
			best_d = d
			best = String(c["key"])
	return best


## The garden vegetable nearest to you within `reach` metres that is still growing, or "" (0.9.45: E picks it).
func nearest_crop(reach: float) -> String:
	if player == null or _crops.is_empty():
		return ""
	var here: Vector3 = player.global_position
	var best := ""
	var best_d := reach
	for cr in _crops:
		var c: Dictionary = cr
		if Life.picked_today.has(c["key"]):
			continue
		var p: Vector3 = c["pos"]
		var d := Vector2(p.x - here.x, p.z - here.z).length()
		if d <= best_d:
			best_d = d
			best = String(c["key"])
	return best


## Where a garden vegetable is, by its key ("" keys give the origin).
func crop_position(key: String) -> Vector3:
	for cr in _crops:
		var c: Dictionary = cr
		if String(c["key"]) == key:
			return c["pos"]
	return Vector3.ZERO


## The street thing (fountain, toilet or garden crate) close enough to use, or {}.
## The street things, and the bridge-corner stalls (city.gd market_stalls), for the E prompt.
func _all_street_things() -> Array:
	var out: Array = street_things.duplicate()
	if city != null:
		out.append_array(city.market_stalls.values())
	return out


func nearest_street_thing() -> Dictionary:
	if player == null or is_inside():
		return {}
	var best: Dictionary = {}
	var best_d: float = 100000.0
	var here: Vector3 = player.global_position
	for it in _all_street_things():
		var t: Dictionary = it
		var at: Vector3 = t.pos
		var d: float = Vector2(at.x - here.x, at.z - here.z).length()
		if d <= float(t.get("reach", 2.6)) and d < best_d:
			best_d = d
			best = t
	return best


## Where the ambulance puts you down, outside the hospital's door.
func hospital_front() -> Vector3:
	return CityScript.hospital_front()


func _build_harbour() -> void:
	# The river runs the whole width of the city, from the west edge to the east
	# edge, and the harbour in front of the old town is part of it.
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(840, 16)
	plane.subdivide_width = 84
	plane.subdivide_depth = 4
	water.mesh = plane
	water.material_override = Mat.shader_mat(Mat.WATER_SHADER)
	water.position = Vector3(0, CityScript.RIVER_WATER, -66)
	add_child(water)
	# Stone quay in front of the town, along the north bank. It is cut where the bridge comes ashore (x = 0), a gap
	# 16 m wide (the bridge with its pavements), so the bridge can be reached from the street.
	_box(Vector3(-11.5, 0.3, -55), Vector3(7, 0.6, 3), Color("#8B6B4E"), true)
	_box(Vector3(11.5, 0.3, -55), Vector3(7, 0.6, 3), Color("#8B6B4E"), true)
	# Invisible wall so nobody walks into the water in the town. It has a gap across each street that crosses the river,
	# as the city's river walls do, so the bridges can be reached from the bank (it was one 136 m piece across them).
	var wall_x := -68.0
	for k in [-1, 0, 1]:
		var lx: float = CityScript.line_x(k)
		_sea_wall_piece(wall_x, lx - 8.0)
		wall_x = lx + 8.0
	_sea_wall_piece(wall_x, 68.0)
	_build_ferry()


## One invisible piece of the town's river wall, from x0 to x1 along the north bank.
func _sea_wall_piece(x0: float, x1: float) -> void:
	if x1 - x0 < 0.5:
		return
	var piece := _box(Vector3((x0 + x1) * 0.5, 1, -57), Vector3(x1 - x0, 2, 0.5), Color.BLACK, true)
	piece.visible = false


## M/S Östersjön: a small white passenger ferry with a navy hull, a red stripe,
## two passenger decks, a funnel and railings. It rocks gently in the river.
func _build_ferry() -> void:
	var ferry_root := Node3D.new()
	# The hull's bottom (0.14 above the root once scaled) sits on the water
	ferry_root.position = Vector3(6, CityScript.RIVER_WATER - 0.14, -66)
	# A smaller ferry, so its funnel passes under the bridge deck
	ferry_root.scale = Vector3.ONE * 0.7
	_ferry_root = ferry_root
	add_child(ferry_root)
	_ferry = Node3D.new()
	ferry_root.add_child(_ferry)
	var g := Geo.new()
	var white := Color("#F7F7F2")
	var navy := Color("#1D3557")
	var glass := Color("#8FBFDD")
	# Hull: navy below, a red stripe, white above, with a sloping bow
	g.box(Vector3(0, 0.75, 0), Vector3(14.6, 1.1, 4.6), navy, true)
	g.box(Vector3(8.6, 0.75, 0), Vector3(1.0, 1.1, 3.6), navy, true)
	g.box(Vector3(0, 1.35, 0), Vector3(15.0, 0.16, 4.62), Color("#C0392B"))
	g.box(Vector3(0, 1.95, 0), Vector3(14.6, 0.9, 4.5), white, true)
	# Open deck with a light grey floor, railings and posts
	g.box(Vector3(0, 2.46, 0), Vector3(14.4, 0.12, 4.2), Color("#D9DEE4"))
	for sz in [-1.0, 1.0]:
		g.box(Vector3(0, 2.92, sz * 2.08), Vector3(14.2, 0.06, 0.06), white)
		for x in range(-6, 7, 2):
			g.box(Vector3(float(x), 2.72, sz * 2.08), Vector3(0.06, 0.44, 0.06), white)
	# Passenger saloon with a row of windows on each side
	g.box(Vector3(-1.0, 3.15, 0), Vector3(10.0, 1.5, 3.6), white, true)
	for x in [-5.5, -3.5, -1.5, 0.5, 2.5]:
		for sz in [-1.0, 1.0]:
			g.quad(Vector3(x, 3.25, sz * 1.81), Vector3(0.7, 0, 0), Vector3(0, 0.4, 0), Vector3(0, 0, sz), glass)
	# Upper deck with the wheelhouse and its front windows
	g.box(Vector3(-2.5, 4.5, 0), Vector3(5.0, 1.2, 3.0), white, true)
	for sz in [-1.0, 1.0]:
		for x in [-4.0, -2.5, -1.0]:
			g.quad(Vector3(x, 4.6, sz * 1.51), Vector3(0.45, 0, 0), Vector3(0, 0.35, 0), Vector3(0, 0, sz), glass)
	g.box(Vector3(-2.5, 5.6, 0), Vector3(3.0, 0.9, 2.2), white)
	g.quad(Vector3(-1.0, 5.6, 0), Vector3(0, 0, 1.0), Vector3(0, 0.3, 0), Vector3(1, 0, 0), glass)
	g.box(Vector3(-2.5, 6.12, 0), Vector3(3.3, 0.12, 2.5), navy)
	g.box(Vector3(-2.5, 5.2, 0), Vector3(5.4, 0.14, 3.4), navy)
	# Lifebelts and lifeboats hanging out at the sides
	for sz in [-1.0, 1.0]:
		g.box(Vector3(2.0, 2.75, sz * 2.3), Vector3(2.2, 0.5, 0.7), Color("#F4A261"))
	g.attach(_ferry, Mat.vertex_colored(false))
	# Funnel with a black cap, and a mast with the flag pole
	var funnel := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.5
	fc.bottom_radius = 0.55
	fc.height = 1.8
	funnel.mesh = fc
	funnel.material_override = Mat.toon(Color("#C0392B"))
	funnel.position = Vector3(3.5, 4.8, 0)
	_ferry.add_child(funnel)
	var cap := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.55
	cc.bottom_radius = 0.55
	cc.height = 0.2
	cap.mesh = cc
	cap.material_override = Mat.toon(Color("#2B2F36"))
	cap.position = Vector3(3.5, 5.8, 0)
	_ferry.add_child(cap)
	_box_in(_ferry, Vector3(-6.5, 4.6, 0), Vector3(0.1, 1.6, 0.1), Color("#8C8C8C"))
	_label(_ferry, "M/S Östersjön", Vector3(-1.0, 3.25, 1.84), 46, Color("#1D3557"), false,
		"Motor ship 'Östersjön' (the Baltic Sea): a passenger ferry")


func _build_nature() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Birches in the park, pines around the gardens, a few trees in town
	for i in 26:
		var p := Vector3(rng.randf_range(28, 64), 0, rng.randf_range(-22, 22))
		if absf(p.z) < 9 or (p.x > 36 and p.x < 52 and absf(p.z) < 16):
			continue
		_birch(p, rng.randf_range(0.8, 1.2))
	for i in 22:
		var p := Vector3(rng.randf_range(-66, -28), 0, rng.randf_range(-22, 44))
		if absf(p.z) < 9 or (p.x < -40 and p.z > -18 and p.z < 12) or p.z > 16:
			continue     # the forest north of the gardens is built by _build_forest()
		_pine(p, rng.randf_range(0.8, 1.3))
	for p in [Vector3(-20, 0, -20), Vector3(20, 0, -20), Vector3(-20, 0, 18), Vector3(20, 0, 18), Vector3(-15, 0, 52), Vector3(15, 0, 30)]:
		_birch(p, 1.0)
	# Flowers
	var flower_cols := [Color("#FF8FAB"), Color("#FFD166"), Color("#FFFFFF"), Color("#9B5DE5")]
	var fx: Array = []
	var fc: Array = []
	for i in 260:
		var p := Vector3(rng.randf_range(-66, 66), 0.12, rng.randf_range(-24, 47))
		if absf(p.x) < 26 and p.z > -26:
			continue
		if absf(p.z) < 9 or (p.z > 36.0 and p.z < 47.0):
			continue
		fx.append(Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.08, 0.15)), p))
		fc.append(flower_cols[i % 4])
	var unit := SphereMesh.new()
	unit.radius = 1.0
	unit.height = 2.0
	unit.radial_segments = 8
	unit.rings = 4
	_multimesh(unit, fx, fc)


func _birch(p: Vector3, s: float) -> void:
	_cyl(p + Vector3(0, 2.0 * s, 0), 0.16 * s, 4.0 * s, Color("#F2F2EC"), true)
	for k in 3:
		_box(p + Vector3(0, (0.8 + k * 1.1) * s, 0.16 * s), Vector3(0.2, 0.08, 0.02) * s, Color("#333333"))
	var crown_at := p + Vector3(0, 3.6 * s, 0)
	# A full, uneven crown: overlapping blobs in a few greens, a little flattened, so it reads
	# as leaves rather than one ball
	var blobs := [
		[Vector3(0, 1.0, 0), 1.45, "#8CC63F", Vector3(1.0, 0.8, 1.0)],
		[Vector3(0.62, 0.45, 0.36), 0.95, "#7DB733", Vector3(1.0, 0.8, 1.0)],
		[Vector3(-0.56, 0.52, -0.4), 0.9, "#9ACD4F", Vector3(1.0, 0.85, 1.0)],
		[Vector3(0.1, 1.6, -0.1), 0.82, "#A6D65A", Vector3(1.0, 0.9, 1.0)],
		[Vector3(-0.3, 0.95, 0.62), 0.8, "#79B234", Vector3(1.0, 0.85, 1.0)],
	]
	# Every crown in town is drawn in one go, with the leaf shader (lumps, light and dark
	# patches, wind), instead of five separate balls a tree
	for blob in blobs:
		var offset: Vector3 = blob[0]
		var squash: Vector3 = blob[3]
		_leaf_xforms.append(Transform3D(Basis.from_scale(squash * (float(blob[1]) * s)), crown_at + offset * s))
		_leaf_colors.append(Color(String(blob[2])))


func _pine(p: Vector3, s: float) -> void:
	_cyl(p + Vector3(0, 0.8 * s, 0), 0.2 * s, 1.6 * s, Color("#6B4A33"), true)
	# Four tiers of needles: the upper ones a little lighter, each turned a little, so the
	# tree is not a stack of identical cones
	var greens := ["#2A5E35", "#2F6B3A", "#33743E", "#3B7F46"]
	for k in 4:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = (1.7 - k * 0.36) * s
		cm.height = (1.9 - k * 0.1) * s
		cm.radial_segments = 9
		cone.mesh = cm
		cone.material_override = Mat.toon(Color(greens[k]))
		cone.position = p + Vector3(0, (1.9 + k * 0.95) * s, 0)
		cone.rotation.y = k * 0.7
		add_child(cone)


# ---------------------------------------------------------------- helpers

## Many copies of one mesh in a single draw call (much faster than separate nodes).
func _multimesh(mesh: Mesh, xforms: Array, colors: Array, leaves: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		mm.set_instance_color(k, Color(colors[k]).srgb_to_linear())
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Mat.canopy() if leaves else Mat.toon(Color.WHITE)
	add_child(mi)
	return mi


## A ball for tree crowns and bushes: the leaf shader shapes and shades it. Rounder from Medium up.
func _leaf_mesh() -> SphereMesh:
	var low: bool = Mat.quality == 0
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10 if low else 16
	ball.rings = 5 if low else 9
	return ball


func _box(pos: Vector3, size: Vector3, c: Color, solid: bool = false) -> MeshInstance3D:
	return _box_in(self, pos, size, c, solid)


func _box_in(parent: Node3D, pos: Vector3, size: Vector3, c: Color, solid: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Mat.toon(c)
	mi.set_meta("qa_col", c)      # the colour the QA audit reads (tools/audit_scene.gd); no effect on the look
	mi.position = pos
	parent.add_child(mi)
	# A flat walkway surface (road, cobble, kerb: top at most 0.2 m) that people and street props stand on.
	# Only boxes straight under the world root are unrotated, so only those are recorded.
	var top := pos.y + size.y * 0.5
	if parent == self and size.y > 0.0 and top <= WALK_TOP_MAX:
		_walk_tops.append({"rect": Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z), "top": top})
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	return mi


func _cyl(pos: Vector3, r: float, h: float, c: Color, solid: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = Mat.toon(c)
	mi.set_meta("qa_col", c)      # for the QA audit (tools/audit_scene.gd); no effect on the look
	mi.position = pos
	add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = r
		shape.height = h
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	return mi


func _sphere(pos: Vector3, r: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = Mat.toon(c)
	mi.position = pos
	add_child(mi)
	return mi


func _wall(a: Vector3, b: Vector3, c: Color) -> void:
	var mid := (a + b) / 2.0
	var length := a.distance_to(b)
	var along_x := absf(b.x - a.x) > absf(b.z - a.z)
	var size := Vector3(length, 1.6, 1.2) if along_x else Vector3(1.2, 1.6, length)
	var hedge := _box(mid + Vector3(0, 0.8, 0), size, c, true)
	hedge.visible = false     # collider only; the visible hedge is round bushes
	var steps := int(length / 1.1)
	for i in steps + 1:
		var p := a.lerp(b, float(i) / maxf(1, steps))
		if absf(p.z - TRAIN_Z) < 3.2 and absf(b.z - a.z) > 1.0:
			continue      # no bushes on the railway (the invisible wall still blocks walking)
		var sc := randf_range(0.85, 1.15)
		_bush_xforms.append(Transform3D(Basis.from_scale(Vector3(sc, sc * 0.9, sc))
			.rotated(Vector3.UP, randf() * TAU), p + Vector3(0, 0.75, 0)))
		_bush_colors.append(Color("#3F8A3A").lerp(Color("#6BB24E"), randf()))


## The width in metres of the widest line of `text` at `size`, measured with the label font.
func _text_width_m(text: String, size: int) -> float:
	var f: Font = _label_font
	var widest: float = 0.0
	for line in text.split("\n"):
		widest = maxf(widest, f.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest * 0.008


## The largest size (16 up to `top`) at which `text` is no wider than `max_m` metres.
func _fit_label(text: String, top: int, max_m: float) -> int:
	var size: int = top
	while size > 16 and _text_width_m(text, size) > max_m:
		size -= 2
	return size


func _label(parent: Node3D, text: String, pos: Vector3, font_size: int, color: Color, outline: bool = false, hint: String = "") -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _label_font
	l.font_size = font_size
	l.pixel_size = 0.008
	# Opaque in the depth prepass, so the lettering does not flicker against its board (0.9.52)
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.modulate = color
	l.outline_size = 12 if outline else 0
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.position = pos
	l.double_sided = false
	parent.add_child(l)
	if hint != "":
		# Invisible box over the text: pointing at it shows the English hint.
		var body := StaticBody3D.new()
		body.collision_layer = HINT_LAYER
		body.collision_mask = 0
		body.set_meta("hint", "%s\n= %s" % [text, hint])
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(0.6, text.length() * font_size * l.pixel_size * 0.55), font_size * l.pixel_size * 1.4, 0.1)
		cs.shape = shape
		body.add_child(cs)
		l.add_child(body)
	return l


func _street_sign(text: String, pos: Vector3, rot: float, hint: String = "") -> void:
	var root := Node3D.new()
	root.name = "StreetSign " + text      # named so the audit tools can say which sign a blocked cell is
	# The post stands on the ground here, not at y 0: on a raised walkway or ramp a sign at y 0 sank into the paving (0.9.93)
	root.position = _on_ground(pos)
	root.rotation_degrees.y = rot
	add_child(root)
	# The post ends under the board. A post through the middle of the board hid the middle letters of the name
	# (play-test: "To|get" on the Torget sign). The board hangs from the top of the post, 2.23 m up.
	_box_in(root, Vector3(0, 1.115, 0), Vector3(0.08, 2.23, 0.08), Color("#555555"), true)
	# The blue board is as wide as the measured text, not a guess per letter (0.9.52)
	var size: int = _fit_label(text, 40, 5.0)
	var w: float = _text_width_m(text, size) + 0.6
	# Two boards cross over the top of the post, so the name reads from all four directions, not only from the front (0.9.93).
	# Each board carries the lettering on both faces. The lettering stands 0.06 off the board's centre: 0.03 clear of each face,
	# so it does not flicker at a distance.
	for turn in [0.0, 90.0]:
		var arm := Node3D.new()
		arm.rotation_degrees.y = turn
		root.add_child(arm)
		_box_in(arm, Vector3(0, 2.5, 0), Vector3(w, 0.55, 0.06), Color("#1F4E9C"))
		_label(arm, text, Vector3(0, 2.5, 0.06), size, Color("#FFFFFF"), false, hint)
		var back := _label(arm, text, Vector3(0, 2.5, -0.06), size, Color("#FFFFFF"), false, hint)
		back.rotation_degrees.y = 180
	MeshBaker.bake_static(root)


## The point the talk camera looks at, so the face of the person you talk to sits in the free part of the window:
## the left half, beside the talk panel, a little below the middle. A fixed aim put them at the top left, under the
## needs panel. Whatever the window's size, the camera turns until the face is where it should be.
func _talk_aim(head: Vector3) -> Vector3:
	var vp := get_viewport().get_visible_rect().size
	var goal := Vector2(vp.x * 0.25, vp.y * 0.58)
	var focal := (vp.y * 0.5) / tan(deg_to_rad(camera.fov) * 0.5)
	var aim := head
	for i in 3:
		camera.look_at(aim, Vector3.UP)
		if camera.is_position_behind(head):
			break
		var err := goal - camera.unproject_position(head)
		var k := camera.global_position.distance_to(head) / focal
		aim += (camera.global_basis.x * (-err.x) + camera.global_basis.y * err.y) * k
	return aim


## The name tags of the people around you. While you talk to someone, only that person's name shows. Otherwise the
## names are laid out every frame: a name is hidden when its person is far off, when it would be cut by the edge of
## the window, or when it would sit on a name already shown (the nearer person keeps theirs). Names used to be big
## over the scene, overlapping each other and covering faces.
func _sync_name_tags() -> void:
	var target: Node = talk_target if (talk_target != null and is_instance_valid(talk_target)) else null
	if target != null:
		if _tags_set and target == _tags_for:
			return
		_tags_set = true
		_tags_for = target
		for tag in get_tree().get_nodes_in_group("name_tags"):
			(tag as Node3D).visible = tag.get_parent() == target
		return
	_tags_set = false
	_tags_for = null
	_layout_name_tags()


func _layout_name_tags() -> void:
	if camera == null:
		return
	if _inside != null:
		# Indoors no names are drawn: at arm's length they were huge and covered the shelves and the signs. The line at
		# the bottom of the screen names the person you are next to.
		for node in get_tree().get_nodes_in_group("name_tags"):
			(node as Node3D).visible = false
		return
	var vp := get_viewport().get_visible_rect().size
	var focal := (vp.y * 0.5) / tan(deg_to_rad(camera.fov) * 0.5)
	var candidates: Array = []
	for node in get_tree().get_nodes_in_group("name_tags"):
		var tag := node as Label3D
		if tag == null:
			continue
		tag.visible = false
		var holder := tag.get_parent() as Node3D
		if holder == null or not holder.is_visible_in_tree():
			continue
		var at := tag.global_position
		if camera.is_position_behind(at):
			continue
		var dist := camera.global_position.distance_to(at)
		if dist > NAME_TAG_RANGE:
			continue
		# Someone right beside you: the name would fill the screen and cover the game's text, so it is not drawn (0.9.94)
		if dist < 2.6:
			continue
		var size := _tag_size_px(tag, dist, focal)
		var p := camera.unproject_position(at)
		# The text is bottom aligned: it grows up from the point, so its box is above it
		var box := Rect2(p.x - size.x * 0.5, p.y - size.y, size.x, size.y)
		if box.position.x < 0.0 or box.position.y < 0.0 or box.end.x > vp.x or box.end.y > vp.y:
			continue
		candidates.append({"tag": tag, "dist": dist, "box": box})
	candidates.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	var placed: Array = []
	for c in candidates:
		var box: Rect2 = c["box"]
		var clash := false
		for other in placed:
			if (other as Rect2).intersects(box.grow(3.0)):
				clash = true
				break
		if clash:
			continue
		placed.append(box)
		(c["tag"] as Label3D).visible = true


## Indoors the camera stays in the room. Seven and a half metres back it hung outside the shop, so the first view was
## grass and a washed-out far wall. It comes in as close as the walls need, and never closer than CAM_INDOOR_MIN.
func _room_reach(back: Vector3) -> float:
	var local := player.position - INTERIOR_BASE
	var half_w := _room_width * 0.5 - 0.3
	var half_d := _room_depth * 0.5 - 0.3
	var reach := cam_distance
	while reach > CAM_INDOOR_MIN:
		var p := local + back * reach
		if absf(p.x) <= half_w and absf(p.z) <= half_d:
			return reach
		reach -= 0.2
	return CAM_INDOOR_MIN


## A name's size on the screen, in pixels: its widest line, and its lines, at this distance.
func _tag_size_px(tag: Label3D, dist: float, focal: float) -> Vector2:
	var lines := tag.text.split("\n")
	var w := 0.0
	if tag.font != null:
		for line in lines:
			w = maxf(w, tag.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size).x)
	var k := tag.pixel_size * focal / maxf(dist, 0.1)
	var line_h := float(tag.font_size) * 1.15
	return Vector2((w + float(tag.outline_size) * 2.0) * k, (line_h * lines.size() + float(tag.outline_size)) * k)
