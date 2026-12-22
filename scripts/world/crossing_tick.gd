# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The audible crossing signal: the ticking that tells blind and partly sighted people when the walk
## light is on. It ticks from the nearest zebra whose walk light is on, at the height of that light, so
## it can be heard from across the junction and it gets quieter with distance.
extends AudioStreamPlayer3D

const REACH := 36.0          # only a crossing this close to the player ticks
const INTERVAL := 0.5        # seconds between ticks: a slow, steady tick
const WALK_HEIGHT := 2.6     # the walk light's height on its pole

var _city: Node = null
var _player: Node3D = null
var _wait := 0.0


func _ready() -> void:
	stream = make_tick()
	unit_size = 4.0
	max_distance = 40.0


func setup(city: Node, player: Node3D) -> void:
	_city = city
	_player = player


func _process(delta: float) -> void:
	if _city == null or _player == null:
		return
	var at: Vector3 = _city.nearest_walk_crossing(_player.global_position, REACH)
	if at == Vector3.INF:
		_wait = 0.0
		return
	global_position = at + Vector3(0.0, WALK_HEIGHT, 0.0)
	_wait -= delta
	if _wait <= 0.0:
		_wait = INTERVAL
		volume_db = linear_to_db(maxf(0.01, float(Settings.get_value("sfx_volume"))))
		play()


## A short click: a 2600 Hz tone that dies away in about 40 ms, as 16-bit mono sound.
static func make_tick() -> AudioStreamWAV:
	var rate := 22050
	var n := int(float(rate) * 0.04)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var s := sin(TAU * 2600.0 * t) * exp(-t * 110.0) * 0.7
		var v := int(clampf(s, -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.data = data
	return st
