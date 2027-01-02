# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A character built from smooth, shaped parts (no external models needed): a life-sim body
## about 6.3 heads tall, with a smooth head and a face (almond eyes, lips, brows that show the
## mood), hair in sculpted masses, and clothes. The shapes are listed in body_plan.gd, which
## can be drawn and tested without Godot; this script builds the meshes from that list and
## moves the limbs. Faces -Z, like every Godot node. Call build(look) to (re)build, then set
## `walking` to animate.
##
## look keys (all optional):
##   skin, hair, shirt, eyes, pants : colour strings like "#F2C9A0"
##   hair_style : "short", "long", "ponytail", "bun", "curly", "bald"
##   outfit     : "shirt" or "dress"
##   mood       : "kind", "shy", "grumpy", "chatty" (changes the eyebrows and mouth)
##   lashes     : true for longer eyelashes
##   build      : "slim", "average", "muscular", "round"
##   height     : 0.85 (short) .. 1.15 (tall)
extends Node3D

const Mat := preload("res://scripts/world/materials.gd")
const MeshBaker := preload("res://scripts/world/mesh_baker.gd")
const Human := preload("res://scripts/world/human_mesh.gd")
const BodyPlan := preload("res://scripts/world/body_plan.gd")

const HAIR_STYLES := ["short", "long", "ponytail", "bun", "curly", "bald"]
const BUILDS := ["slim", "average", "muscular", "round"]

## Rig heights in metres, feet on the ground at 0. Limbs hang from the hips and the
## shoulders, and the poses bend them from there.
## The same numbers as in body_plan.gd (tools/test_geometry.py checks that they agree).
const HIP_Y := 0.88
const SHOULDER_Y := 1.4
const HEAD_Y := 1.645
const ARM_REST := 9.0           # degrees the arms hang out from the body
const COLOURS := {"skin": "#F2C9A0", "hair": "#5B3A29", "shirt": "#5DADE2", "eyes": "#2b2233", "pants": "#4a5a78", "shoe": "#4a3b35", "hat": "#2F7D4F"}
## A seated character keeps its hips at 0.42 m, the height the chairs and benches expect.
const SEAT_DROP := HIP_Y - 0.42
## Seconds it takes to get up from a bed, a bench or a chair (the body rises and the player waits)
const RISE_TIME := 0.6

## The soft dark patch under a character's feet. It is drawn without light or depth, so it
## reads as shade on the ground at every quality level (the sun's own shadow comes on at Medium).
const BLOB_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float strength = 0.42;
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.1, 0.07, 0.06);
	ALPHA = (1.0 - smoothstep(0.25, 1.0, d)) * strength;
}
"""
static var _blob_mesh: PlaneMesh = null
static var _mesh_cache := {}    # shape and sizes -> mesh: most parts are the same from one character to the next

var walking := false
var pose_every := 0.0       # seconds between two movements of the body: 0 is every frame (traffic.gd sets more for people far off)
var _pose_wait := 0.0
var anim_speed := 1.0
var mood := "kind"
var pose := ""                  # "" = standing; see _targets() for the poses
var _t := 0.0
var _pose_t := 0.0              # time spent in the current pose
var _body: Node3D
var _arms: Array = []           # shoulder pivots, [left, right]: arms swing and lift from here
var _elbows: Array = []         # elbow pivots, [left, right]: the forearm and hand bend here
var _hands: Array = []          # markers at each palm, [left, right]: the bar rests on them
var _bar: Node3D = null         # the barbell of the bench press (shown only in that pose)
var _target_pos := Vector3.ZERO # where the root goes for the pose (it slides there, it does not jump)
var _target_turn := 0.0
var _rise_t := 0.0              # seconds left of getting up (the player cannot move until it is 0)
var _legs: Array = []           # hip pivots, [left, right]: legs swing, and bend when sitting
var _knees: Array = []          # knee pivots, [left, right]: shins fold back at the knee
var _shadow: MeshInstance3D = null  # the contact shadow on the ground, under the feet


func build(look: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	_arms.clear()
	_elbows.clear()
	_hands.clear()
	_legs.clear()
	_knees.clear()
	mood = look.get("mood", "kind")
	scale = Vector3.ONE * clampf(float(look.get("height", 1.0)), 0.8, 1.2)

	_body = Node3D.new()
	add_child(_body)
	# A soft shadow on the ground under the feet, so the character stands on it instead of
	# floating. It hangs off the root, not the body, so it stays on the ground when the body
	# lies down or sits (_process moves it fore and aft with the body).
	_shadow = MeshInstance3D.new()
	_shadow.mesh = _shadow_mesh()
	_shadow.material_override = Mat.shader_mat(BLOB_SHADER)
	_shadow.position = Vector3(0, 0.02, 0)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)

	# The hinges: each arm hangs from a shoulder, each leg from a hip, each shin from a knee
	var piv: Dictionary = BodyPlan.pivots(look)
	var nodes: Dictionary = {"body": _body}
	for side_name in ["l", "r"]:
		var sd: String = String(side_name)
		var sign_x: float = -1.0 if sd == "l" else 1.0
		var arm := Node3D.new()
		arm.position = piv["arm_" + sd]
		arm.rotation_degrees.z = ARM_REST * sign_x
		arm.set_meta("limb", true)
		_body.add_child(arm)
		_arms.append(arm)
		nodes["arm_" + sd] = arm
		# The elbow hinge: the forearm and hand hang from it (body_plan.gd, group fore_)
		var elbow := Node3D.new()
		elbow.position = piv["elbow_" + sd]
		elbow.set_meta("limb", true)
		arm.add_child(elbow)
		_elbows.append(elbow)
		nodes["fore_" + sd] = elbow
		# A marker at the palm, so the barbell can rest on the hands
		var palm := Marker3D.new()
		palm.position = Vector3(0, -0.3, 0)
		elbow.add_child(palm)
		_hands.append(palm)
		var hip := Node3D.new()
		hip.position = piv["leg_" + sd]
		hip.set_meta("limb", true)
		_body.add_child(hip)
		_legs.append(hip)
		nodes["leg_" + sd] = hip
		var knee := Node3D.new()
		knee.position = piv["knee_" + sd]
		knee.set_meta("limb", true)
		hip.add_child(knee)
		_knees.append(knee)
		nodes["knee_" + sd] = knee

	# The parts, from the plan. Low graphics uses about half the points.
	var limb_parts: Dictionary = {}
	for item in BodyPlan.parts(look, 0 if Mat.quality == 0 else 1):
		var part: Dictionary = item
		var group: String = part["group"]
		var parent: Node3D = nodes[group]
		var col: Color = _colour(part, look)
		var detail: bool = bool(part["detail"])
		var mat: Material = Mat.flat(col) if bool(part["flat"]) else Mat.toon(col, not detail)
		var at: Vector3 = part["pos"]
		var mi := _add(parent, _mesh_of(part), at, mat)
		var turn: Vector3 = part["rot"]
		var size: Vector3 = part["scale"]
		mi.rotation_degrees = turn
		mi.scale = size
		if detail:
			mi.set_meta("detail", true)
		if group != "body":
			if not limb_parts.has(group):
				limb_parts[group] = []
			var list: Array = limb_parts[group]
			list.append(mi)
	# Each limb becomes one mesh on its hinge; then the body and the face details are merged
	for group in limb_parts:
		var limb: Node3D = nodes[group]
		var merged: Array = limb_parts[group]
		MeshBaker.bake(limb, merged, true, 90.0)
	_bake()
	_bar = _make_bar()
	add_child(_bar)


## The barbell for the bench press: a bar with a plate at each end. Its length runs along the
## body's sideways axis, so it lies across the chest when the body lies on the bench.
func _make_bar() -> Node3D:
	var bar := Node3D.new()
	bar.visible = false
	var steel := Mat.toon(Color("#B8C0CA"), true)
	var black := Mat.toon(Color("#2B2F36"), true)
	var shaft := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.014
	rod.bottom_radius = 0.014
	rod.height = 1.5
	shaft.mesh = rod
	shaft.rotation_degrees = Vector3(0, 0, 90)
	shaft.material_override = steel
	bar.add_child(shaft)
	for side in [-1.0, 1.0]:
		var plate := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.2
		disc.bottom_radius = 0.2
		disc.height = 0.07
		plate.mesh = disc
		plate.rotation_degrees = Vector3(0, 0, 90)
		plate.position = Vector3(side * 0.6, 0, 0)
		plate.material_override = black
		bar.add_child(plate)
	return bar


## The colour of a part: one of the look's colours (or a colour of its own), with its tone.
## Lips and blush are the skin's colour turned rosier, so they suit every skin.
static func _colour(part: Dictionary, look: Dictionary) -> Color:
	var key: String = part["col"]
	var col := Color.WHITE
	if key == "lip" or key == "blush":
		var skin := Color(look.get("skin", COLOURS["skin"]))
		var amount: float = 0.3
		if key == "lip":
			amount = 0.62 if bool(look.get("lashes", false)) else 0.42
		col = skin.lerp(Color("#C2566A"), amount)
	elif key.begins_with("#"):
		col = Color(key)
	else:
		col = Color(look.get(key, COLOURS[key]))
	var tone: float = part["tone"]
	if tone > 0.0:
		col = col.darkened(tone)
	elif tone < 0.0:
		col = col.lightened(-tone)
	return col


## The mesh of a part (see body_plan.gd for the shapes). Meshes are kept and shared.
static func _mesh_of(part: Dictionary) -> Mesh:
	var a: Array = part["a"]
	var shape: String = part["shape"]
	var key: String = shape + str(a)
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh: Mesh = null
	if shape == "ellipsoid":
		mesh = Human.ellipsoid(Vector3(float(a[0]), float(a[1]), float(a[2])), int(a[3]), int(a[4]), float(a[5]), float(a[6]))
	elif shape == "tube":
		var rings: Array = a[0]
		mesh = Human.tube(rings, int(a[1]))
	elif shape == "tapered":
		mesh = Human.tapered(float(a[0]), float(a[1]), float(a[2]), float(a[3]), int(a[4]))
	else:
		mesh = Human.box(Vector3(float(a[0]), float(a[1]), float(a[2])))
	_mesh_cache[key] = mesh
	return mesh


## Merge the body parts into 2 meshes (the body with its outline, and the face details
## without one) so each character is drawn in a few steps instead of 30+.
func _bake() -> void:
	var body_parts: Array = []
	var details: Array = []
	_gather(_body, body_parts, details)
	MeshBaker.bake(_body, body_parts, true, 90.0)
	MeshBaker.bake(_body, details, false, 30.0)


func _gather(n: Node, body_parts: Array, details: Array) -> void:
	for c in n.get_children():
		if c.has_meta("limb"):
			continue          # arms and legs are already merged, and keep their pivots
		if c is MeshInstance3D:
			if c.material_override is StandardMaterial3D or c.has_meta("detail"):
				details.append(c)
			else:
				body_parts.append(c)
		_gather(c, body_parts, details)


## The height of the walkway under this character, from the world it stands in (world.gd ground_height), or 0 when
## it is not in a world.
func _walk_height() -> float:
	var n: Node = get_parent()
	while n != null and not n.has_method("ground_height"):
		n = n.get_parent()
	if n == null:
		return 0.0
	return float(n.ground_height(Vector2(global_position.x, global_position.z)))


## One frame of the pose, the limbs easing towards their targets.
func _process(delta: float) -> void:
	_pose_wait += delta
	if _pose_wait < pose_every:
		return
	_pose(_pose_wait, minf(1.0, _pose_wait * 7.0))
	_pose_wait = 0.0


## Turns the figure by `angle` radians, kept: the pose eases towards the turn it is given, so a turn made by hand (the
## inventory's drag) is set as that target too, or the figure turns back to it (0.9.95).
func turn_by(angle: float) -> void:
	_target_turn += angle
	rotation.y = _target_turn


## Stands the figure still in one step, with no easing. A person switched off far away (world.gd, _cull_people) keeps
## whatever pose they had at that moment, so a walker would freeze mid-stride: they are settled first.
func settle() -> void:
	walking = false
	_pose(0.0, 1.0)


## One frame of the pose. `k` is how far the limbs move towards their targets this frame (1 means all the way).
func _pose(delta: float, k: float) -> void:
	if _body == null or not is_instance_valid(_body):
		return
	_rise_t = maxf(0.0, _rise_t - delta)
	# The root slides to the pose's place (a bed, a bench, a chair) and back, rather than jumping
	var kp := minf(1.0, delta * 5.0)
	position = position.lerp(_target_pos, kp)
	rotation.y = lerp_angle(rotation.y, _target_turn, kp)
	# "run" is a pose too (the treadmill): the legs go on moving as they do when walking
	var moving := walking or pose == "run"
	_t += delta * (9.0 * anim_speed if moving else 2.0)
	_pose_t += delta
	var tg := _targets(moving)
	_body.rotation_degrees.x = lerpf(_body.rotation_degrees.x, float(tg["tilt"]), k)
	_body.rotation.y = lerpf(_body.rotation.y, float(tg["yaw"]), k)
	_body.rotation.z = lerpf(_body.rotation.z, float(tg["roll"]), k)
	_body.position.y = lerpf(_body.position.y, float(tg["up"]), k)
	_body.position.z = lerpf(_body.position.z, float(tg["fwd"]), k)
	# The shadow stays under the body's middle, so it trails a lying or seated figure
	if _shadow != null:
		_shadow.position.z = _body.position.z
		# and its height follows the walkway under the character: 2 cm above it. At a fixed 2 cm it sat under the
		# cobble (top 6 cm) and the kerb (12 cm), so it did not show there (class 12)
		_shadow.position.y = _walk_height() + 0.02 - global_position.y
	# The fumes of someone who has not washed for a week rise and drift (see set_stink)
	if _fumes != null:
		var now := Time.get_ticks_msec() / 1000.0
		var puffs := _fumes.get_children()
		for i in puffs.size():
			var puff: Node3D = puffs[i]
			var phase := fposmod(now * 0.35 + float(i) * 0.25, 1.0)
			puff.position.y = 1.2 + 0.7 * phase
			puff.scale = Vector3.ONE * (0.6 + 0.6 * phase)
	var arm_x: Array = tg["arm_x"]
	var arm_z: Array = tg["arm_z"]
	for i in _arms.size():
		var arm: Node3D = _arms[i]
		arm.rotation_degrees.x = lerpf(arm.rotation_degrees.x, float(arm_x[i]), k)
		arm.rotation_degrees.z = lerpf(arm.rotation_degrees.z, float(arm_z[i]), k)
	var elbow_x: Array = tg["elbow_x"]
	for i in _elbows.size():
		var elbow: Node3D = _elbows[i]
		elbow.rotation_degrees.x = lerpf(elbow.rotation_degrees.x, float(elbow_x[i]), k)
	var leg_x: Array = tg["leg_x"]
	var knee_x: Array = tg["knee_x"]
	for i in _legs.size():
		var leg: Node3D = _legs[i]
		leg.rotation_degrees.x = lerpf(leg.rotation_degrees.x, float(leg_x[i]), k)
		var knee: Node3D = _knees[i]
		knee.rotation_degrees.x = lerpf(knee.rotation_degrees.x, float(knee_x[i]), k)
	# The barbell rests on the two palms during the bench press
	if _bar != null:
		_bar.visible = pose == "bench" and _hands.size() == 2
		if _bar.visible:
			var mid: Vector3 = (_hands[0].global_position + _hands[1].global_position) * 0.5
			_bar.global_transform = Transform3D(_body.global_transform.basis, mid)
	if moving:
		_body.scale = Vector3.ONE
	else:
		# Gentle idle "breathing" squash
		_body.scale = Vector3(1.0 + sin(_t) * 0.012, 1.0 - sin(_t) * 0.012, 1.0)


## The angles for this frame. Walking and running swing each arm against the leg on the other
## side, bend the knees as each leg comes forward, bend the elbows, and bob and twist the body.
## Standing still holds the body straight; a pose lies, sits or lifts the character to match what
## the thing is for (a bed, a bench, a bike, a desk, a shelf).
func _targets(moving: bool) -> Dictionary:
	var tg := {"tilt": 0.0, "roll": 0.0, "yaw": 0.0, "up": 0.0, "fwd": 0.0,
		"arm_x": [0.0, 0.0], "arm_z": [-ARM_REST, ARM_REST], "elbow_x": [8.0, 8.0],
		"leg_x": [0.0, 0.0], "knee_x": [0.0, 0.0]}
	if moving:
		return _gait(tg, pose == "run" or anim_speed > 1.3)
	var s := sin(_pose_t * 1.6)
	match pose:
		"sleep":
			# On the back in bed, face up, arms by the sides. 0.9.40: the body rests on the
			# mattress (the root is at the mattress top, the body's middle a little above it).
			tg["tilt"] = 90.0
			tg["up"] = 0.1
			tg["fwd"] = -0.7
			tg["arm_z"] = [-40.0, 40.0]
			tg["elbow_x"] = [4.0, 4.0]
		"tuck":
			# Standing at the side of the bed, reaching over to pull the covers back (0.9.40)
			var r := sin(_pose_t * 2.0)
			tg["arm_x"] = [70.0 + 8.0 * r, 70.0 + 8.0 * r]
			tg["arm_z"] = [-12.0, 12.0]
			tg["elbow_x"] = [20.0, 20.0]
		"bench":
			# On a bench, pressing the bar up and down: the arms go out a little, the upper arms
			# lift the bar and the elbows open out as it goes down (p = 0 at the bottom, 1 at the top)
			var p := (s + 1.0) * 0.5
			tg["tilt"] = 90.0
			tg["up"] = 0.12
			tg["fwd"] = -0.7
			tg["arm_x"] = [lerpf(35.0, 90.0, p), lerpf(35.0, 90.0, p)]
			tg["arm_z"] = [-32.0, 32.0]
			tg["elbow_x"] = [lerpf(60.0, 2.0, p), lerpf(60.0, 2.0, p)]
		"sit":
			# Seated: thighs forward, shins down (the chair takes the weight)
			tg["leg_x"] = [90.0, 90.0]
			tg["knee_x"] = [-90.0, -90.0]
			tg["up"] = -SEAT_DROP
			tg["fwd"] = 0.08
			tg["elbow_x"] = [20.0, 20.0]
		"read":
			tg["leg_x"] = [90.0, 90.0]
			tg["knee_x"] = [-90.0, -90.0]
			tg["up"] = -SEAT_DROP
			tg["fwd"] = 0.08
			tg["arm_x"] = [60.0, 60.0]
			tg["arm_z"] = [-8.0, 8.0]
			tg["elbow_x"] = [50.0, 50.0]
		"bike":
			# Pedalling: the thighs take turns, and the shins follow the pedals
			tg["leg_x"] = [90.0 + 25.0 * s, 90.0 - 25.0 * s]
			tg["knee_x"] = [-90.0 - 10.0 * s, -90.0 + 10.0 * s]
			tg["up"] = -SEAT_DROP
			tg["fwd"] = 0.08
			tg["arm_x"] = [70.0, 70.0]
			tg["elbow_x"] = [25.0, 25.0]
		"curl":
			# Standing, lifting dumbbells: arms up and down, the elbows bending with them
			var lift := 45.0 + 45.0 * s
			tg["arm_x"] = [lift, lift]
			tg["arm_z"] = [-6.0, 6.0]
			tg["elbow_x"] = [lerpf(10.0, 120.0, (s + 1.0) * 0.5), lerpf(10.0, 120.0, (s + 1.0) * 0.5)]
		"work":
			# Standing at a shelf or counter, reaching forward with one hand
			tg["arm_x"] = [0.0, 60.0 + 15.0 * s]
			tg["arm_z"] = [-ARM_REST, 12.0]
			tg["elbow_x"] = [8.0, 30.0]
	return tg


## The gait of walking (or of running, when `run`): the legs step, the arms swing against them,
## each knee bends as its leg comes forward, the elbows bend, and the body bobs, leans and twists.
## _t runs round the gait cycle: the left leg is forward when cos(_t) is negative.
func _gait(tg: Dictionary, run: bool) -> Dictionary:
	var c := cos(_t)
	var sw := sin(_t)
	# How far the limbs swing, how much the knees and elbows bend, and how the body moves
	# 0.9.39: the arms follow the stride. Their swing is the leg's swing times a fixed ratio, so a
	# longer stride swings the arms further, and the arms are about a fifth less than before.
	var leg_a := 40.0 if run else 28.0
	var arm_a := leg_a * (1.1 if run else 0.85)
	var knee_a := 95.0 if run else 60.0
	var elbow_base := 80.0 if run else 12.0
	var elbow_a := 15.0 if run else 25.0
	# Left arm and right leg go forward together, and the other pair.
	tg["arm_x"] = [sw * arm_a, -sw * arm_a]
	tg["leg_x"] = [-sw * leg_a, sw * leg_a]
	# A knee bends while its leg is coming forward (the foot is off the ground then)
	tg["knee_x"] = [-knee_a * maxf(0.0, -c), -knee_a * maxf(0.0, c)]
	# The elbow bends more as the arm comes forward
	tg["elbow_x"] = [elbow_base + elbow_a * maxf(0.0, c), elbow_base + elbow_a * maxf(0.0, -c)]
	# The body bobs twice per stride (|sin| peaks at each step), leans forward, and turns with the arms
	tg["up"] = absf(sw) * (0.12 if run else 0.05)
	tg["roll"] = sw * (0.07 if run else 0.04)
	tg["yaw"] = sw * (8.0 if run else 4.0) * PI / 180.0
	tg["tilt"] = -(10.0 if run else 3.0)
	return tg


## Green fumes around the character, for someone who has not had a shower for over a week (0.9.40).
## They are children of this node, so they go where the character goes.
var _fumes: Node3D = null


func set_stink(on: bool) -> void:
	if on and _fumes == null:
		_fumes = Node3D.new()
		_fumes.name = "Fumes"
		add_child(_fumes)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.85, 0.3, 0.5)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mesh := SphereMesh.new()
		mesh.radius = 0.1
		mesh.height = 0.2
		for i in 4:
			var puff := MeshInstance3D.new()
			puff.mesh = mesh
			puff.material_override = mat
			puff.position = Vector3(-0.2 + 0.13 * i, 1.2, 0.1 * float(i % 2))
			_fumes.add_child(puff)
	elif not on and _fumes != null:
		_fumes.queue_free()
		_fumes = null


## Shows a pose at `at` (relative to where the character stands), turned by `turn`
## radians. It holds until stop_pose(), which the player's walking calls.
func play_pose(which: String, at: Vector3 = Vector3.ZERO, turn: float = 0.0) -> void:
	if which != pose:
		_pose_t = 0.0
	pose = which
	_rise_t = 0.0
	_target_pos = at
	_target_turn = turn


## Gets up: back to standing, on the spot. The body rises over RISE_TIME seconds (it does not
## jump), and is_rising() is true meanwhile, so the player cannot walk off mid-rise.
func stop_pose() -> void:
	if pose == "":
		return
	pose = ""
	_rise_t = RISE_TIME
	_target_pos = Vector3.ZERO
	_target_turn = 0.0


## True while the character is getting up from a pose.
func is_rising() -> bool:
	return _rise_t > 0.0


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## One flat square shared by every character's contact shadow (about 0.75 m across).
static func _shadow_mesh() -> PlaneMesh:
	if _blob_mesh == null:
		_blob_mesh = PlaneMesh.new()
		_blob_mesh.size = Vector2(0.75, 0.75)
	return _blob_mesh
