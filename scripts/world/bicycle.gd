# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A bicycle with an optional rider, built from tubes, wheels with spokes, a
## saddle, handlebars, cranks and pedals, so it reads as a real bike. Used for
## the bikes on the streets and for the one the player rides.
##
## The bike faces +x: the front wheel is at +x, the rider's left is at +z.
extends RefCounted

const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")

const HELMETS := ["#F4D03F", "#2E86DE", "#E63946", "#F2F2F2", "#2B2F36"]
const FRAME_RED := Color("#C0392B")
const TYRE := Color("#23262B")
const RIM := Color("#C9CED6")
const METAL := Color("#8E969F")
const SKIN := Color("#D8A27C")
const TROUSERS := Color("#3B5B8C")
const SHOE := Color("#1E1E1E")

const WHEEL_R := 0.34
const REAR_HUB := Vector3(-0.56, WHEEL_R, 0.0)
const FRONT_HUB := Vector3(0.56, WHEEL_R, 0.0)
const BOTTOM_BRACKET := Vector3(-0.08, 0.30, 0.0)
const SEAT_TOP := Vector3(-0.22, 0.84, 0.0)
const HEAD_TOP := Vector3(0.42, 0.94, 0.0)
const HEAD_BOTTOM := Vector3(0.44, 0.78, 0.0)
const STEM_TOP := Vector3(0.44, 1.02, 0.0)


## Builds the bike onto `root`. With `rider` true a person sits on it, wearing
## a shirt of `shirt` colour and a helmet of `helmet` colour. `frame` is the
## colour of the bicycle's frame.
static func build(root: Node3D, shirt: Color, helmet: Color, rider: bool, frame: Color = FRAME_RED) -> void:
	var g: Geo = Geo.new()
	_wheel(g, REAR_HUB)
	_wheel(g, FRONT_HUB)
	# Frame: chain stays and seat stays to the back, tubes to the head
	_tube(g, BOTTOM_BRACKET, REAR_HUB, 0.018, frame)
	_tube(g, SEAT_TOP, REAR_HUB, 0.016, frame)
	_tube(g, BOTTOM_BRACKET, SEAT_TOP, 0.022, frame)
	_tube(g, SEAT_TOP, HEAD_TOP, 0.02, frame)
	_tube(g, BOTTOM_BRACKET, HEAD_BOTTOM, 0.024, frame)
	_tube(g, HEAD_TOP, HEAD_BOTTOM, 0.03, frame)
	# Front fork, stem and handlebar with grips
	_tube(g, HEAD_BOTTOM, FRONT_HUB, 0.02, METAL)
	_tube(g, HEAD_TOP, STEM_TOP, 0.018, METAL)
	_tube(g, STEM_TOP + Vector3(0.0, 0.0, -0.22), STEM_TOP + Vector3(0.0, 0.0, 0.22), 0.014, METAL)
	_tube(g, STEM_TOP + Vector3(0.0, 0.0, -0.24), STEM_TOP + Vector3(0.0, 0.0, -0.1), 0.03, TYRE)
	_tube(g, STEM_TOP + Vector3(0.0, 0.0, 0.1), STEM_TOP + Vector3(0.0, 0.0, 0.24), 0.03, TYRE)
	# Saddle on its post
	_tube(g, SEAT_TOP, SEAT_TOP + Vector3(-0.03, 0.08, 0.0), 0.014, METAL)
	g.box(SEAT_TOP + Vector3(-0.05, 0.11, 0.0), Vector3(0.26, 0.05, 0.11), TYRE)
	# Cranks and pedals: one crank points forward, the other back
	var front_pedal := BOTTOM_BRACKET + Vector3(0.16, 0.0, 0.1)
	var back_pedal := BOTTOM_BRACKET + Vector3(-0.16, 0.0, -0.1)
	_tube(g, BOTTOM_BRACKET + Vector3(0.0, 0.0, 0.1), front_pedal, 0.012, METAL)
	_tube(g, BOTTOM_BRACKET + Vector3(0.0, 0.0, -0.1), back_pedal, 0.012, METAL)
	g.box(front_pedal, Vector3(0.12, 0.03, 0.08), SHOE)
	g.box(back_pedal, Vector3(0.12, 0.03, 0.08), SHOE)
	if rider:
		_rider(g, shirt, helmet, front_pedal, back_pedal)
	g.attach(root, Mat.vertex_colored(false))


## A seated rider: torso leaning forward, helmet, arms to the bars, legs to the pedals.
static func _rider(g: Geo, shirt: Color, helmet: Color, front_pedal: Vector3, back_pedal: Vector3) -> void:
	var hip := SEAT_TOP + Vector3(-0.02, 0.1, 0.0)
	var shoulder := Vector3(0.1, 1.34, 0.0)
	_tube(g, hip, shoulder, 0.14, shirt)
	g.box(Vector3(0.2, 1.5, 0.0), Vector3(0.22, 0.24, 0.22), SKIN)
	g.box(Vector3(0.18, 1.66, 0.0), Vector3(0.27, 0.1, 0.27), helmet)
	for s in [-1.0, 1.0]:
		var side: float = s
		# Arms reach to the grips
		_tube(g, shoulder + Vector3(0.0, -0.02, side * 0.17), Vector3(0.42, 1.04, side * 0.2), 0.04, shirt)
		# Legs: the knee comes forward and up to the foot on its pedal
		var pedal: Vector3 = front_pedal if side > 0.0 else back_pedal
		var knee := Vector3(0.0, 0.62, side * 0.11) if side > 0.0 else Vector3(-0.02, 0.6, side * 0.11)
		var ankle := pedal + Vector3(0.0, 0.07, 0.0)
		_tube(g, hip + Vector3(0.0, -0.04, side * 0.1), knee, 0.075, TROUSERS)
		_tube(g, knee, ankle, 0.06, TROUSERS)


## A wheel in the side view: a tyre ring, spokes and a hub.
static func _wheel(g: Geo, hub: Vector3) -> void:
	var n := 14
	var pts: Array = []
	for i in n:
		var a: float = TAU * float(i) / float(n)
		pts.append(hub + Vector3(cos(a) * WHEEL_R, sin(a) * WHEEL_R, 0.0))
	for i in n:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % n]
		_tube(g, p0, p1, 0.03, TYRE)
	for i in range(0, n, 2):
		var rim: Vector3 = pts[i]
		_tube(g, hub, rim, 0.007, RIM)
	g.box(hub, Vector3(0.03, 0.05, 0.1), METAL)


## A straight round-ish bar from `a` to `b` with a square section of radius `r`.
static func _tube(g: Geo, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := b - a
	var len_ := d.length()
	if len_ < 0.001:
		return
	var dir := d / len_
	var ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var side := dir.cross(ref).normalized() * r
	var other := dir.cross(side).normalized() * r
	var half_axis := dir * (len_ * 0.5)
	var mid := (a + b) * 0.5
	g.quad(mid + side, half_axis, other, side.normalized(), col)
	g.quad(mid - side, half_axis, other, -side.normalized(), col)
	g.quad(mid + other, half_axis, side, other.normalized(), col)
	g.quad(mid - other, half_axis, side, -other.normalized(), col)
	g.quad(a, side, other, -dir, col)
	g.quad(b, side, other, dir, col)
