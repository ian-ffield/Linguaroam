# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## User settings, saved to user://settings.cfg (a plain text file you can edit).
extends Node

const SafeFile := preload("res://scripts/core/safe_file.gd")

signal changed(key: String)

const PATH := "user://settings.cfg"

var values := {
	"voice_rate": 1.0,            # 0.5 = half speed, 1.5 = faster
	"graphics_quality": 1,        # 0 Low, 1 Medium, 2 High, 3 Ultra
	"render_scale": 0,            # size of the 3D picture in percent (30 to 100); 0 = chosen by the graphics level
	"show_console_on_load": true,
	"show_touch_controls": false,
	"show_task_hints": true,
	"break_reminder": true,      # 0.9.41: a gentle line of text after some play; turn off in Settings
	"break_minutes": 60,         # 0.9.65: minutes of play between break reminders (15 to 120). Old saves get 60.
	"word_hints": true,           # point at a word in NPC talk to see its meaning; new words in red. Off = the challenge.
	"show_corrections": true,     # 0.9.73: one short note on a form after a turn you were understood in. Off = no notes.
	"detailed_corrections": false, # 0.9.73: the same note with the rule behind it (only when show_corrections is on).
	"show_hud": true,
	"text_size": 18,
	"daily_goal_minutes": 20,
	"music_volume": 0.35,
	"sfx_volume": 0.7,
	"voice_volume": 1.0,
	"piper_path": "",             # e.g. /home/you/piper/piper
	"piper_model": "",            # e.g. /home/you/piper/sv_SE-nst-medium.onnx (male)
	"piper_model_female": "",     # optional dedicated female voice (.onnx)
	"female_pitch": 1.2,          # pitch shift used when no female model exists (0.9.56: 1.2; 0.9.52 to 0.9.55: 1.15, 0.9.48 to 0.9.51: 1.25). 0.9.48: the Swedish Piper voice (nst) is a
	                              # male voice, so it is kept as it is for men and pitched up for women.
	"male_pitch": 1.0,
	"voice_pitch_set": 1,         # 5 once the 0.9.56 voice pitches have been applied (see load_settings)
	"whisper_path": "",           # e.g. /home/you/whisper.cpp/build/bin/whisper-cli
	"whisper_model": "",          # e.g. /home/you/whisper.cpp/models/ggml-base.bin
	"target_language": "sv",
	"learner_name": "",
}


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in values.keys():
			values[k] = cfg.get_value("settings", k, values[k])
		Log.ok("Settings loaded from %s" % ProjectSettings.globalize_path(PATH))
		# 0.9.48: the new voice pitches replace the old saved ones once (the built-in voice is male, so women
		# are pitched up from it and men are left as they are)
		if int(values.get("voice_pitch_set", 1)) < 3:
			values["female_pitch"] = 1.25
			values["male_pitch"] = 1.0
			values["voice_pitch_set"] = 3
			save()
		# 0.9.52: women at 1.15 with the new EQ, once (1.25 sounded thin and synthetic)
		if int(values.get("voice_pitch_set", 1)) < 4:
			values["female_pitch"] = 1.15
			values["voice_pitch_set"] = 4
			save()
		# 0.9.56: 1.15 sounded too deep, so women go up to 1.2, once (the slider in the settings window still sets it)
		if int(values.get("voice_pitch_set", 1)) < 5:
			values["female_pitch"] = 1.2
			values["voice_pitch_set"] = 5
			save()
	else:
		if DisplayServer.is_touchscreen_available():
			values.show_touch_controls = true
		values["voice_pitch_set"] = 5   # a new install starts with the 0.9.56 voice pitches
		Log.info("No settings file yet; using defaults.")
	_autodetect_tools()


## A volume from the settings (0 to 1) in decibels. Volume 0 is silence.
func db(volume: float) -> float:
	return linear_to_db(maxf(0.0001, volume))


func get_value(key: String):
	return values.get(key)


func set_value(key: String, v) -> void:
	values[key] = v
	save()
	changed.emit(key)


func save() -> void:
	var cfg := ConfigFile.new()
	for k in values.keys():
		cfg.set_value("settings", k, values[k])
	if not SafeFile.write(PATH, cfg.encode_to_text()):
		Log.warn("The settings could not be saved. The disk may be full.")


## Looks in common places for Piper (voice) and whisper.cpp (speech recognition).
func _autodetect_tools() -> void:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return
	var home := OS.get_environment("HOME")
	var lang: String = values.target_language
	var installed := ProjectSettings.globalize_path("user://voices")
	if not FileAccess.file_exists(String(values.piper_path)):
		values.piper_path = ""
	if not FileAccess.file_exists(String(values.piper_model)):
		values.piper_model = ""
	if values.piper_path == "":
		for p in [installed + "/piper/piper", home + "/.local/bin/piper", "/usr/local/bin/piper", "/usr/bin/piper", home + "/piper/piper"]:
			if FileAccess.file_exists(p):
				values.piper_path = p
				break
	if values.piper_model == "":
		for dir in [installed, home + "/.local/share/piper", home + "/piper", "/usr/share/piper-voices"]:
			var found := _first_file(dir, lang + "_", ".onnx")
			if found != "":
				values.piper_model = found
				break
	if values.whisper_path == "":
		for p in [home + "/.local/bin/whisper-cli", "/usr/local/bin/whisper-cli", "/usr/bin/whisper-cli",
				home + "/whisper.cpp/build/bin/whisper-cli"]:
			if FileAccess.file_exists(p):
				values.whisper_path = p
				break
	if values.whisper_model == "":
		for dir in [home + "/whisper.cpp/models", home + "/.local/share/whisper"]:
			var found := _first_file(dir, "ggml-", ".bin")
			if found != "":
				values.whisper_model = found
				break


func _first_file(dir: String, prefix: String, suffix: String) -> String:
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for f in d.get_files():
		if f.begins_with(prefix) and f.ends_with(suffix):
			return dir + "/" + f
	return ""
