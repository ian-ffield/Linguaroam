# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## What a character is made of: a list of shaped parts (where each one sits, how big it is,
## what colour it takes), and where the arms and legs hinge. cute_character.gd builds the
## meshes from this list; tools/preview/preview_character.py draws the same list without Godot,
## which is how the proportions were set.
##
## Proportions: about 6.3 heads tall (1.78 m), legs nearly half the height, shoulders wider
## than the hips for a masculine build and the other way round for a feminine one, arms that
## hang close to the body, hands with a thumb, shoes with soles, a collar and a belt. Faces
## keep their big eyes. The character faces -Z; all numbers are metres, feet on the ground at 0.
##
## Written in the plain subset of GDScript that tools/preview/gd2py.py can run: no `:=`, loops
## over range(), no integer division, no match.
extends RefCounted

const HIP_Y: float = 0.88           # the hip joints: the legs swing from here
const KNEE_DROP: float = 0.42       # from a hip down to its knee
const SHOULDER_Y: float = 1.4       # the shoulder joints
const HEAD_Y: float = 1.645         # the middle of the head
const ARM_REST: float = 9.0         # degrees the arms hang out from the body
const ELBOW_DROP: float = 0.3       # from a shoulder down to its elbow: the forearm and hand hang from the elbow hinge
const EYE_X: float = 0.043          # an eye's middle, out from the middle of the face
const EYE_Y: float = -0.004         # and its height against the middle of the head
## The head from the crown to the chin, as ovals: [height against the head's middle, half
## width, half depth, 0, how far the oval sits back]. Widest at the temples, slimmer through
## the cheeks to a small chin that sits forward: one smooth shape, with no seam at the jaw.
const HEAD_RINGS: Array = [
	[0.136, 0.0, 0.0, 0.0, 0.012],
	[0.13, 0.04, 0.046, 0.0, 0.012],
	[0.112, 0.074, 0.084, 0.0, 0.013],
	[0.08, 0.097, 0.108, 0.0, 0.013],
	[0.04, 0.107, 0.118, 0.0, 0.011],
	[0.0, 0.107, 0.117, 0.0, 0.007],
	[-0.035, 0.102, 0.11, 0.0, 0.002],
	[-0.066, 0.092, 0.099, 0.0, -0.004],
	[-0.092, 0.076, 0.085, 0.0, -0.011],
	[-0.113, 0.054, 0.064, 0.0, -0.018],
	[-0.128, 0.03, 0.038, 0.0, -0.024],
	[-0.134, 0.0, 0.0, 0.0, -0.026],
]


## One part. shape: "ellipsoid" [rx, ry, rz, segs, rings, lat0, lat1], "tube" [rings, segs],
## "tapered" [top_r, mid_r, bottom_r, length, segs] or "box" [x, y, z]. col: "skin", "shirt",
## "pants", "hair", "eyes", "shoe", "lip" (the skin, rosier), "blush" or a colour like "#FBFAF7". tone darkens (above 0) or
## lightens (below 0) it. A detail part has no outline; a flat part ignores the light.
static func _p(group: String, shape: String, a: Array, pos: Vector3, col: String, tone: float = 0.0) -> Dictionary:
	return {"group": group, "shape": shape, "a": a, "pos": pos, "rot": Vector3(0, 0, 0), "scale": Vector3(1, 1, 1),
		"col": col, "tone": tone, "detail": false, "flat": false}


## A small face part: no outline, and unshaded when `flat` (the whites and pupils of the eyes).
static func _d(shape: String, a: Array, pos: Vector3, col: String, flat: bool = false, tone: float = 0.0) -> Dictionary:
	var part: Dictionary = _p("body", shape, a, pos, col, tone)
	part["detail"] = true
	part["flat"] = flat
	return part


## Fewer segments on the Low graphics level (q = 0).
static func _s(n: int, q: int) -> int:
	if q >= 1:
		return n
	return maxi(6, int(float(n) * 0.5))


static func _ell(rx: float, ry: float, rz: float, segs: int, rings: int, q: int) -> Array:
	return [rx, ry, rz, _s(segs, q), _s(rings, q), -PI * 0.5, PI * 0.5]


## Where the limbs hinge. Arms and legs: in the body's space. Knees: below their hip.
static func pivots(look: Dictionary) -> Dictionary:
	var m: Dictionary = _measures(look)
	var sx: float = float(m["shoulder"]) + 0.012
	var hx: float = float(m["hip_x"])
	return {"arm_l": Vector3(-sx, SHOULDER_Y, 0), "arm_r": Vector3(sx, SHOULDER_Y, 0),
		"elbow_l": Vector3(0, -ELBOW_DROP, 0), "elbow_r": Vector3(0, -ELBOW_DROP, 0),
		"leg_l": Vector3(-hx, HIP_Y, 0), "leg_r": Vector3(hx, HIP_Y, 0),
		"knee_l": Vector3(0, -KNEE_DROP, 0), "knee_r": Vector3(0, -KNEE_DROP, 0)}


## The body's widths for a look: build ("slim", "average", "muscular", "round") and whether the
## figure is feminine (look "lashes").
static func _measures(look: Dictionary) -> Dictionary:
	var build: String = look.get("build", "average")
	var fem: bool = bool(look.get("lashes", false))
	var m: Dictionary = {"shoulder": 0.178, "chest": 0.168, "chest_d": 0.108, "waist": 0.138, "waist_d": 0.094,
		"hip": 0.158, "hip_d": 0.104, "limb": 1.0, "belly": 0.0, "bust": 0.0, "hip_x": 0.086}
	if fem:
		m["shoulder"] = 0.158
		m["chest"] = 0.15
		m["chest_d"] = 0.1
		m["waist"] = 0.118
		m["waist_d"] = 0.086
		m["hip"] = 0.168
		m["hip_d"] = 0.108
		m["limb"] = 0.9
		m["bust"] = 0.022
		m["hip_x"] = 0.088
	if build == "slim":
		for k in ["shoulder", "chest", "waist", "hip"]:
			m[k] = float(m[k]) * 0.93
		m["limb"] = float(m["limb"]) * 0.88
	elif build == "muscular":
		m["shoulder"] = float(m["shoulder"]) * 1.12
		m["chest"] = float(m["chest"]) * 1.12
		m["chest_d"] = float(m["chest_d"]) * 1.12
		m["limb"] = float(m["limb"]) * 1.22
	elif build == "round":
		m["chest"] = float(m["chest"]) * 1.06
		m["waist"] = float(m["waist"]) * 1.32
		m["waist_d"] = float(m["waist_d"]) * 1.42
		m["hip"] = float(m["hip"]) * 1.14
		m["hip_d"] = float(m["hip_d"]) * 1.16
		m["limb"] = float(m["limb"]) * 1.1
		m["belly"] = 0.03
	return m


## Every part of a character with this look. q is the graphics level's detail: 0 uses fewer segments.
static func parts(look: Dictionary, q: int = 1) -> Array:
	var out: Array = []
	var m: Dictionary = _measures(look)
	var dress: bool = String(look.get("outfit", "shirt")) == "dress"
	_torso(out, m, dress, q)
	_arms(out, m, q)
	_legs(out, m, dress, q)
	_head(out, look, q)
	_hair(out, String(look.get("hair_style", "short")), q)
	if String(look.get("hat", "")) != "":
		_hat(out, q)
	return out


## A cap worn over the hair (look key "hat", its colour): a crown that comes down to just above the
## ears, tilted back a little, and a peak over the forehead that tilts down at its front edge.
static func _hat(out: Array, q: int) -> void:
	var c: Vector3 = Vector3(0, HEAD_Y, 0)
	var crown: Dictionary = _p("body", "ellipsoid", [0.126, 0.104, 0.144, _s(24, q), _s(12, q), -0.05, PI * 0.5], c + Vector3(0, 0.082, 0.0), "hat")
	crown["rot"] = Vector3(10, 0, 0)
	out.append(crown)
	var peak: Dictionary = _p("body", "ellipsoid", [0.1, 0.008, 0.068, _s(16, q), _s(6, q), -0.05, PI * 0.5], c + Vector3(0, 0.062, -0.13), "hat")
	peak["rot"] = Vector3(-16, 0, 0)
	out.append(peak)


## The torso from the neck to the hips: a shirt (or the top of a dress) over the hips of the
## trousers, with a collar and a belt.
static func _torso(out: Array, m: Dictionary, dress: bool, q: int) -> void:
	var sh: float = m["shoulder"]
	var ch: float = m["chest"]
	var chd: float = m["chest_d"]
	var wa: float = m["waist"]
	var wad: float = m["waist_d"]
	var hip: float = m["hip"]
	var hipd: float = m["hip_d"]
	var belly: float = m["belly"]
	var bust: float = m["bust"]
	var hem: float = 0.96
	var shirt: Array = [
		[1.462, 0.046, 0.046, 0.0, 0.006],
		[1.458, 0.064, 0.06, 0.0, 0.006],
		[1.446, 0.09, 0.068, 0.0, 0.006],
		[1.428, sh * 0.76, 0.076, 0.0, 0.006],
		[1.405, sh * 0.96, 0.086, 0.0, 0.004],
		[1.37, sh, chd * 0.93, 0.0, 0.0],
		[1.31, ch + 0.012, chd + bust * 0.5, 0.0, -bust * 0.6],
		[1.26, ch, chd + bust, 0.0, -bust],
		[1.2, ch * 0.95, chd * 0.97 + belly * 0.4, 0.0, -belly * 0.4 - bust * 0.3],
		[1.12, wa, wad + belly, 0.0, -belly],
		[1.05, wa * 1.02, wad + belly * 1.1, 0.0, -belly * 1.1],
		[hem + 0.03, hip * 0.985 + 0.004, hipd + 0.004 + belly * 0.6, 0.0, -belly * 0.6],
		[hem, hip * 0.99 + 0.008, hipd + 0.008 + belly * 0.4, 0.0, -belly * 0.4],
		[hem + 0.012, hip * 0.9, hipd * 0.9, 0.0, 0.0],
	]
	out.append(_p("body", "tube", [shirt, _s(20, q)], Vector3(0, 0, 0), "shirt"))
	# The collar: a low ring round the neck, a shade darker
	out.append(_p("body", "tube", [[[1.468, 0.046, 0.046, 0.0, 0.008], [1.468, 0.066, 0.063, 0.0, 0.008], [1.455, 0.07, 0.066, 0.0, 0.008], [1.453, 0.046, 0.046, 0.0, 0.008]], _s(14, q)],
		Vector3(0, 0, 0), "shirt", 0.14))
	if dress:
		# A skirt that flares from the waist to above the knee
		var skirt: Array = [
			[hem + 0.02, hip * 0.98, hipd, 0.0, 0.0],
			[0.9, hip * 1.08, hipd * 1.12, 0.0, 0.0],
			[0.78, hip * 1.24, hipd * 1.38, 0.0, 0.0],
			[0.64, hip * 1.42, hipd * 1.66, 0.0, 0.0],
			[0.56, hip * 1.5, hipd * 1.8, 0.0, 0.0],
			[0.565, hip * 1.3, hipd * 1.5, 0.0, 0.0],
		]
		out.append(_p("body", "tube", [skirt, _s(20, q)], Vector3(0, 0, 0), "shirt", 0.08))
		return
	# The hips of the trousers, under the shirt's hem, and a belt
	var hips: Array = [
		[hem + 0.035, hip * 0.9, hipd * 0.9, 0.0, 0.0],
		[hem + 0.005, hip * 0.97, hipd * 0.98, 0.0, 0.0],
		[HIP_Y + 0.02, hip, hipd, 0.0, 0.0],
		[HIP_Y - 0.05, hip * 0.97, hipd * 0.98, 0.0, 0.0],
		[HIP_Y - 0.1, hip * 0.78, hipd * 0.9, 0.0, 0.0],
		[HIP_Y - 0.135, hip * 0.4, hipd * 0.7, 0.0, 0.0],
		[HIP_Y - 0.145, 0.0, 0.0, 0.0, 0.0],
	]
	out.append(_p("body", "tube", [hips, _s(18, q)], Vector3(0, 0, 0), "pants"))
	out.append(_p("body", "tube", [[[hem + 0.004, hip * 0.9, hipd * 0.9, 0.0, 0.0], [hem + 0.002, hip + 0.004, hipd + 0.004, 0.0, 0.0],
		[hem - 0.03, hip + 0.006, hipd + 0.006, 0.0, 0.0], [hem - 0.032, hip * 0.9, hipd * 0.9, 0.0, 0.0]], _s(18, q)], Vector3(0, 0, 0), "#3B2F2A"))


## The arms. Each hangs from its shoulder: a rounded shoulder and a short sleeve, a bare
## forearm, and a hand with a thumb. The palm faces the body.
static func _arms(out: Array, m: Dictionary, q: int) -> void:
	var limb: float = m["limb"]
	var r: float = 0.05 * limb
	for side in [-1.0, 1.0]:
		var g: String = "arm_l" if float(side) < 0.0 else "arm_r"
		var s: float = float(side)
		out.append(_p(g, "ellipsoid", _ell(r * 1.08, r * 1.3, r * 1.16, 14, 8, q), Vector3(-s * 0.014, -0.04, 0), "shirt"))
		out.append(_p(g, "tapered", [r * 1.08, r * 1.1, r * 1.1, 0.13, _s(12, q)], Vector3(0, -0.04, 0), "shirt"))
		# The sleeve's hem, a shade darker
		out.append(_p(g, "tube", [[[-0.16, r * 0.98, r * 0.98, 0.0, 0.0], [-0.162, r * 1.16, r * 1.16, 0.0, 0.0], [-0.18, r * 1.16, r * 1.16, 0.0, 0.0], [-0.182, r * 0.98, r * 0.98, 0.0, 0.0]], _s(12, q)],
			Vector3(0, 0, 0), "shirt", 0.12))
		out.append(_p(g, "tapered", [r * 0.98, r * 0.96, r * 0.84, 0.15, _s(12, q)], Vector3(0, -0.15, 0), "skin"))
		# The forearm (fuller below the elbow, slim at the wrist), elbow and hand hang from the
		# elbow hinge (group fore_), so they bend with it.
		# Their positions are measured from the elbow, which is ELBOW_DROP below the shoulder.
		var fg: String = "fore_l" if float(side) < 0.0 else "fore_r"
		out.append(_p(fg, "ellipsoid", _ell(r * 0.86, r * 0.86, r * 0.86, 10, 6, q), Vector3(0, 0, 0), "skin"))
		out.append(_p(fg, "tube", [[[0.0, r * 0.8, r * 0.82, 0.0, 0.0], [-0.07, r * 0.9, r * 0.94, 0.0, -0.004], [-0.16, r * 0.76, r * 0.78, 0.0, -0.002],
			[-0.24, r * 0.56, r * 0.6, 0.0, 0.0], [-0.262, r * 0.5, r * 0.56, 0.0, 0.0], [-0.27, 0.0, 0.0, 0.0, 0.0]], _s(12, q)], Vector3(0, 0, 0), "skin"))
		# Hand: a palm, the fingers curled a little forward, and a thumb in front
		out.append(_p(fg, "ellipsoid", _ell(0.02, 0.046, 0.04, 10, 6, q), Vector3(0, -0.3, -0.004), "skin"))
		var fingers: Dictionary = _p(fg, "ellipsoid", _ell(0.017, 0.042, 0.034, 10, 6, q), Vector3(0, -0.368, -0.012), "skin")
		fingers["rot"] = Vector3(-14, 0, 0)
		out.append(fingers)
		var thumb: Dictionary = _p(fg, "ellipsoid", _ell(0.014, 0.034, 0.015, 8, 5, q), Vector3(-s * 0.006, -0.31, -0.044), "skin")
		thumb["rot"] = Vector3(-28, 0, 0)
		out.append(thumb)


## The legs: a thigh from the hip to the knee, then (below the knee's hinge) a trouser leg or
## a bare shin with a calf, and a shoe with a sole.
static func _legs(out: Array, m: Dictionary, dress: bool, q: int) -> void:
	var limb: float = m["limb"]
	var cloth: String = "skin" if dress else "pants"
	for side in [-1.0, 1.0]:
		var leg: String = "leg_l" if float(side) < 0.0 else "leg_r"
		var knee: String = "knee_l" if float(side) < 0.0 else "knee_r"
		var t: float = 0.084 * limb
		# Thigh: full at the top, slimmer to the knee
		out.append(_p(leg, "tube", [[[0.02, 0.0, 0.0, 0.0, 0.0], [0.012, t * 0.86, t * 0.9, 0.0, 0.0], [-0.06, t * 1.02, t * 1.06, 0.0, 0.004],
			[-0.2, t * 0.92, t * 0.96, 0.0, 0.002], [-0.34, t * 0.76, t * 0.78, 0.0, 0.0], [-KNEE_DROP, t * 0.7, t * 0.72, 0.0, 0.0]], _s(14, q)], Vector3(0, 0, 0), cloth))
		out.append(_p(leg, "ellipsoid", _ell(t * 0.7, t * 0.7, t * 0.72, 12, 8, q), Vector3(0, -KNEE_DROP, 0), cloth))
		if dress:
			# A bare shin: the calf sits behind it
			out.append(_p(knee, "tube", [[[0.0, t * 0.68, t * 0.7, 0.0, 0.0], [-0.08, t * 0.7, t * 0.8, 0.0, 0.01], [-0.17, t * 0.6, t * 0.7, 0.0, 0.01],
				[-0.3, t * 0.42, t * 0.46, 0.0, 0.002], [-0.39, t * 0.4, t * 0.44, 0.0, 0.0], [-0.4, 0.0, 0.0, 0.0, 0.0]], _s(12, q)], Vector3(0, 0, 0), "skin"))
		else:
			# A trouser leg, straight from the knee, with its hem over the shoe
			out.append(_p(knee, "tube", [[[0.0, t * 0.7, t * 0.72, 0.0, 0.0], [-0.1, t * 0.72, t * 0.78, 0.0, 0.006], [-0.26, t * 0.64, t * 0.68, 0.0, 0.004],
				[-0.385, t * 0.62, t * 0.66, 0.0, 0.0], [-0.39, t * 0.5, t * 0.54, 0.0, 0.0]], _s(12, q)], Vector3(0, 0, 0), "pants"))
		# The shoe and its sole
		out.append(_p(knee, "ellipsoid", _ell(0.052, 0.046, 0.124, 12, 8, q), Vector3(0, -0.412, -0.042), "shoe"))
		out.append(_p(knee, "ellipsoid", _ell(0.056, 0.018, 0.13, 12, 6, q), Vector3(0, -0.442, -0.042), "shoe", 0.45))


## How far forward the face is at (x, y), against the head's middle: the z of the head's
## surface there (negative: the character faces -Z). Face parts are set on it.
static func face_z(x: float, y: float) -> float:
	var hi: Array = HEAD_RINGS[0]
	for i in range(1, HEAD_RINGS.size()):
		var lo: Array = HEAD_RINGS[i]
		if y >= float(lo[0]):
			var span: float = float(hi[0]) - float(lo[0])
			var k: float = (float(hi[0]) - y) / span
			var rx: float = lerpf(float(hi[1]), float(lo[1]), k)
			var rz: float = lerpf(float(hi[2]), float(lo[2]), k)
			var oz: float = lerpf(float(hi[4]), float(lo[4]), k)
			if rx <= 0.0001:
				return oz
			var u: float = clampf(x / rx, -1.0, 1.0)
			return oz - rz * sqrt(1.0 - u * u)
		hi = lo
	return float(hi[4])


## A face part set on the surface of the head at (x, y), `proud` metres in front of it.
static func _on_face(shape: String, a: Array, x: float, y: float, proud: float, col: String, flat: bool = false, tone: float = 0.0) -> Dictionary:
	return _d(shape, a, Vector3(x, HEAD_Y + y, face_z(x, y) - proud), col, flat, tone)


## Neck and head: one smooth head, ears, a small nose, almond eyes with an iris, a pupil, a
## highlight and a lash line, brows and a mouth that follow the mood, and a little blush.
static func _head(out: Array, look: Dictionary, q: int) -> void:
	var mood: String = look.get("mood", "kind")
	var lashes: bool = bool(look.get("lashes", false))
	out.append(_p("body", "tapered", [0.05, 0.05, 0.058, 0.12, _s(12, q)], Vector3(0, HEAD_Y - 0.098, 0.01), "skin"))
	out.append(_p("body", "tube", [HEAD_RINGS, _s(24, q)], Vector3(0, HEAD_Y, 0), "skin"))
	for side in [-1.0, 1.0]:
		var s: float = float(side)
		var ear: Dictionary = _d("ellipsoid", _ell(0.012, 0.027, 0.018, 10, 6, q), Vector3(0.107 * s, HEAD_Y - 0.012, 0.012), "skin", false, 0.05)
		ear["rot"] = Vector3(0, 0, -8.0 * s)
		out.append(ear)
	# Nose: a low bridge and a small tip
	out.append(_on_face("ellipsoid", _ell(0.0085, 0.026, 0.01, 8, 6, q), 0.0, -0.022, 0.001, "skin", false, 0.03))
	out.append(_on_face("ellipsoid", _ell(0.0125, 0.0105, 0.012, 10, 6, q), 0.0, -0.045, 0.006, "skin", false, 0.07))
	for side in [-1.0, 1.0]:
		var s2: float = float(side)
		var ex: float = EYE_X * s2
		# The eye sits in the face, so only a shallow dome of it shows
		var white: Dictionary = _on_face("ellipsoid", _ell(0.024, 0.0165, 0.012, 14, 8, q), ex, EYE_Y, -0.006, "#F6F3EE")
		white["rot"] = Vector3(0, 0, 4.0 * s2)
		out.append(white)
		out.append(_on_face("ellipsoid", _ell(0.0125, 0.013, 0.005, 12, 6, q), ex * 0.97, EYE_Y, 0.0035, "eyes"))
		out.append(_on_face("ellipsoid", _ell(0.0062, 0.0066, 0.003, 8, 5, q), ex * 0.97, EYE_Y, 0.0072, "#17121c", true))
		out.append(_on_face("ellipsoid", _ell(0.0034, 0.0034, 0.002, 6, 4, q), ex * 0.97 - 0.0045, EYE_Y + 0.005, 0.0096, "#FFFFFF", true))
		# The lash line along the top of the eye, heavier and winged for a feminine look
		var lash: Dictionary = _on_face("ellipsoid", _ell(0.0265, 0.0052 if lashes else 0.0036, 0.007, 12, 5, q), ex, EYE_Y + 0.0135, 0.0015, "#2b2233")
		lash["rot"] = Vector3(0, 0, 5.0 * s2)
		out.append(lash)
		if lashes:
			var wing: Dictionary = _on_face("ellipsoid", _ell(0.009, 0.0034, 0.004, 8, 4, q), ex + 0.024 * s2, EYE_Y + 0.0125, 0.001, "#2b2233")
			wing["rot"] = Vector3(0, 0, 28.0 * s2)
			out.append(wing)
		# The fold of the lid above it, in the skin's own colour a shade darker
		out.append(_on_face("ellipsoid", _ell(0.025, 0.0045, 0.006, 10, 4, q), ex, EYE_Y + 0.0215, -0.0025, "skin", false, 0.1))
		# Brow: its tilt shows the mood
		var brow: Dictionary = _on_face("ellipsoid", _ell(0.0235, 0.0052, 0.006, 10, 5, q), ex * 1.04, EYE_Y + 0.036, 0.001, "hair", false, 0.3)
		# Turning a brow this way lifts its outer end: a frown. The other way lifts the inner end.
		var tilt: float = -4.0
		if mood == "grumpy":
			tilt = 15.0
			brow["pos"] = Vector3(ex * 1.04, HEAD_Y + EYE_Y + 0.031, face_z(ex * 1.04, EYE_Y + 0.031) - 0.001)
		elif mood == "shy":
			tilt = -13.0
		brow["rot"] = Vector3(0, 0, tilt * s2)
		out.append(brow)
		# A little colour on the cheek, almost flat on the skin
		out.append(_on_face("ellipsoid", _ell(0.02, 0.013, 0.006, 10, 5, q), 0.064 * s2, -0.046, -0.0035, "blush"))
	# Mouth: two lips, with the line between them turned up or down at the corners
	var my: float = -0.079
	var half: float = 0.0185 if mood != "shy" else 0.014
	out.append(_on_face("ellipsoid", _ell(half, 0.0052, 0.0065, 12, 5, q), 0.0, my + 0.0048, 0.0005, "lip", false, 0.06))
	out.append(_on_face("ellipsoid", _ell(half * 0.86, 0.0066, 0.007, 12, 5, q), 0.0, my - 0.0042, 0.0005, "lip"))
	var turn: float = 0.0
	if mood == "kind" or mood == "chatty":
		turn = 18.0
	elif mood == "grumpy":
		turn = -16.0
	for side in [-1.0, 1.0]:
		var s3: float = float(side)
		var corner: Dictionary = _on_face("ellipsoid", _ell(half * 0.62, 0.0024, 0.004, 8, 4, q), half * 0.52 * s3, my + 0.0006 + absf(turn) * 0.00008 * (1.0 if turn > 0.0 else -1.0), 0.0026, "#6E2F3A")
		corner["rot"] = Vector3(0, 0, turn * s3)
		out.append(corner)


## One mass of hair: an ellipsoid set against the head's middle.
static func _lock(out: Array, at: Vector3, rx: float, ry: float, rz: float, q: int, tone: float = 0.0) -> Dictionary:
	var part: Dictionary = _p("body", "ellipsoid", _ell(rx, ry, rz, 16, 9, q), Vector3(0, HEAD_Y, 0) + at, "hair", tone)
	out.append(part)
	return part


## Hair in solid, sculpted masses: a cap that follows the skull and sits lower at the back,
## height on the crown, a fringe swept across the forehead, hair in front of the ears, then
## the style: "short", "long", "ponytail", "bun", "curly" or "bald".
static func _hair(out: Array, style: String, q: int) -> void:
	if style == "bald":
		return
	var c: Vector3 = Vector3(0, HEAD_Y, 0)
	# The cap is tilted back, so its edge is high over the forehead and low at the nape
	var cap: Dictionary = _p("body", "ellipsoid", [0.114, 0.142, 0.126, _s(24, q), _s(12, q), -0.05, PI * 0.5], c + Vector3(0, 0.006, 0.014), "hair")
	cap["rot"] = Vector3(26, 0, 0)
	out.append(cap)
	if style == "curly":
		# A full head of curls: two rings of them round the head and a crown, clear of the face
		for i in range(11):
			var a: float = TAU * float(i) / 11.0
			if cos(a) > 0.72:
				continue
			_lock(out, Vector3(sin(a) * 0.112, 0.03 + 0.016 * sin(a * 3.0), -cos(a) * 0.105 + 0.02), 0.05, 0.052, 0.05, q, 0.05 * sin(a * 5.0))
		for i in range(8):
			var a2: float = TAU * float(i) / 8.0 + 0.2
			_lock(out, Vector3(sin(a2) * 0.082, 0.102, -cos(a2) * 0.078 + 0.014), 0.05, 0.046, 0.05, q, 0.04 * cos(a2 * 3.0))
		_lock(out, Vector3(0, 0.138, 0.014), 0.062, 0.04, 0.064, q, -0.04)
		for side in [-1.0, 1.0]:
			_lock(out, Vector3(0.07 * float(side), 0.1, -0.085), 0.044, 0.036, 0.04, q, 0.02)
		return
	# Height on the crown, and a fringe in two sweeps across the forehead
	_lock(out, Vector3(0.0, 0.1, 0.02), 0.095, 0.058, 0.105, q, -0.03)
	var f1: Dictionary = _lock(out, Vector3(-0.03, 0.09, -0.086), 0.08, 0.03, 0.05, q, -0.05)
	f1["rot"] = Vector3(-12, 0, -20)
	var f2: Dictionary = _lock(out, Vector3(0.052, 0.094, -0.078), 0.06, 0.028, 0.05, q, 0.03)
	f2["rot"] = Vector3(-10, 0, 22)
	# Hair at the temples, running down in front of each ear
	var long_hair: bool = style == "long"
	for side in [-1.0, 1.0]:
		var sf: float = float(side)
		_lock(out, Vector3(0.09 * sf, 0.062, -0.05), 0.026, 0.046, 0.046, q, 0.02)
		if not long_hair:
			_lock(out, Vector3(0.1035 * sf, 0.018, -0.022), 0.011, 0.04, 0.028, q, 0.04)
	if style == "short":
		_lock(out, Vector3(0, -0.012, 0.074), 0.096, 0.082, 0.062, q, 0.03)
	elif style == "long":
		# A curtain down the back to the shoulder blades, and a strand in front of each shoulder
		_lock(out, Vector3(0, -0.05, 0.085), 0.112, 0.15, 0.07, q, 0.03)
		_lock(out, Vector3(0, -0.2, 0.092), 0.1, 0.14, 0.05, q, 0.06)
		for side in [-1.0, 1.0]:
			_lock(out, Vector3(0.103 * float(side), -0.05, 0.012), 0.02, 0.13, 0.062, q)
			_lock(out, Vector3(0.1 * float(side), -0.2, 0.01), 0.022, 0.1, 0.046, q, 0.05)
	elif style == "ponytail":
		_lock(out, Vector3(0, -0.004, 0.076), 0.094, 0.078, 0.06, q, 0.03)
		_lock(out, Vector3(0, 0.07, 0.142), 0.033, 0.033, 0.033, q, 0.12)
		var tail: Dictionary = _p("body", "tapered", [0.036, 0.046, 0.014, 0.3, _s(12, q)], c + Vector3(0, 0.07, 0.15), "hair")
		tail["rot"] = Vector3(-26, 0, 0)
		out.append(tail)
	elif style == "bun":
		_lock(out, Vector3(0, -0.004, 0.076), 0.094, 0.076, 0.06, q, 0.03)
		_lock(out, Vector3(0, 0.128, 0.09), 0.058, 0.054, 0.058, q, -0.03)
		_lock(out, Vector3(0, 0.098, 0.074), 0.04, 0.022, 0.04, q, 0.12)
