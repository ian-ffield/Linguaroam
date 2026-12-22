# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Short sound effects (correct, wrong, level up, message, click), the
## bird ambience and the rain. All sounds are original (tools/make_sfx.py).
extends Node

var _players: Array = []
var _sounds := {}
var _ambience: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _birds_amount := 0.0
var _bird_gap := 0.0
var _rain_wanted := 0.0     # how hard it is raining, 0 to 1 (the world sets this every frame)
var _rain_now := 0.0        # the rain sound's loudness right now; it eases towards the wanted level
var _indoors := false       # inside a room: the rain is muffled by the roof and walls
## The rain's loudness: this many dB below the old level (it was too loud), and indoors this
## fraction of the outdoor loudness on top of that.
const RAIN_DB := 16.0
const RAIN_INDOORS := 0.12


## The world tells us when the player is inside a room (the rain is much quieter there).
func set_indoors(on: bool) -> void:
	_indoors = on


func _ready() -> void:
	for n in ["correct", "wrong", "levelup", "message", "click", "horn", "flush"]:
		var path := "res://assets/sfx/%s.ogg" % n
		if ResourceLoader.exists(path):
			_sounds[n] = load(path)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_ambience = AudioStreamPlayer.new()
	add_child(_ambience)
	_rain = AudioStreamPlayer.new()
	add_child(_rain)


func play(name_: String, volume: float = 1.0) -> void:
	if not _sounds.has(name_):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sounds[name_]
			p.volume_db = linear_to_db(maxf(0.01, float(Settings.get_value("sfx_volume")) * volume))
			p.play()
			return


## The stream for a named short sound, for players that sit in the 3D world.
func get_stream(name_: String) -> AudioStream:
	if _sounds.has(name_):
		return _sounds[name_]
	return null


## Birdsong in the background (outdoors). amount 0 = off, 1 = full. The clip
## is played now and then with long quiet gaps, not as a constant loop.
func set_ambience(amount: float) -> void:
	if not ResourceLoader.exists("res://assets/sfx/birds.ogg"):
		return
	if _ambience.stream == null:
		var st = load("res://assets/sfx/birds.ogg")
		if st is AudioStreamOggVorbis:
			st.loop = false
		_ambience.stream = st
	if amount <= 0.0:
		_ambience.stop()
		_bird_gap = 0.0
		_birds_amount = 0.0
		return
	if _birds_amount <= 0.0:
		_bird_gap = 2.0
	_birds_amount = amount
	_ambience.volume_db = linear_to_db(maxf(0.01, amount * float(Settings.get_value("sfx_volume")))) - 20.0


func _process(delta: float) -> void:
	_update_rain(delta)
	if _birds_amount <= 0.0 or _ambience.stream == null or _ambience.playing:
		return
	_bird_gap -= delta
	if _bird_gap <= 0.0:
		_ambience.play()
		_bird_gap = randf_range(25.0, 60.0)


## Rain, by how hard it is raining (0 = dry, 1 = a downpour). The sound fades in and out with
## it, and a drizzle is much quieter than a downpour, so it never blasts in suddenly.
func set_rain_level(level: float) -> void:
	_rain_wanted = clampf(level, 0.0, 1.0)


## Rain on or off (the level is 1 or 0).
func set_rain(on: bool) -> void:
	set_rain_level(1.0 if on else 0.0)


func _update_rain(delta: float) -> void:
	# Ease the loudness towards the wanted level: about four seconds from silence to full rain
	_rain_now = move_toward(_rain_now, _rain_wanted, delta * 0.25)
	if _rain_now <= 0.01:
		if _rain.playing:
			_rain.stop()
		return
	if not ResourceLoader.exists("res://assets/sfx/rain.ogg"):
		return
	if _rain.stream == null:
		var st = load("res://assets/sfx/rain.ogg")
		if st is AudioStreamOggVorbis:
			st.loop = true
		_rain.stream = st
	# Squared, so light rain is much quieter than heavy rain. Indoors it is much quieter still:
	# a roof and walls take most of it (the world tells us, see set_indoors).
	var loud := _rain_now * _rain_now * (RAIN_INDOORS if _indoors else 1.0)
	_rain.volume_db = linear_to_db(maxf(0.0001, loud * float(Settings.get_value("sfx_volume")))) - RAIN_DB
	_rain.pitch_scale = 0.8 if _indoors else 1.0
	if not _rain.playing:
		_rain.play()
