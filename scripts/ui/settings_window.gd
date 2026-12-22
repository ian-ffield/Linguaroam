# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Settings: voice, speech recognition, graphics, text size, controls.
extends "res://scripts/ui/ui_window.gd"
const Fonts := preload("res://scripts/core/fonts.gd")

signal graphics_changed(q: int)
signal ui_changed
signal install_voices

const UiTheme := preload("res://scripts/ui/ui_theme.gd")

## The choices for the 3D picture size: [percent, label]. 0 means "chosen by the graphics level".
const SCALES := [[0, "Automatic"], [40, "40% (fastest)"], [50, "50%"], [60, "60%"], [75, "75%"], [100, "100% (sharpest)"]]

var _fields := {}
var _voice_status: Label


func _init() -> void:
	super("Settings", Vector2i(760, 680))
	_heading("Voice")
	_slider("voice_rate", "Voice speed", 0.5, 1.5, 0.05, "How fast characters speak. 1.00 is normal. You can also change it during a conversation.")
	_slider("voice_volume", "Voice volume", 0.0, 1.0, 0.05, "Loudness of the characters' voices.")
	_slider("music_volume", "Music volume", 0.0, 1.0, 0.05, "Loudness of the background music.")
	_slider("sfx_volume", "Sound effects", 0.0, 1.0, 0.05, "Loudness of the right/wrong tones, phone sounds and birdsong.")
	_slider("female_pitch", "Female voice pitch", 1.0, 1.5, 0.02, "How much higher female characters sound. Used when there is no separate female voice file. The built-in Swedish voice is male, so women are pitched up from it.")
	_slider("male_pitch", "Male voice pitch", 0.8, 1.1, 0.02, "Lower = deeper male voices. The built-in voice is male, so 1.0 keeps it natural.")
	var inst := Button.new()
	inst.text = "Install natural voices..."
	inst.tooltip_text = "Download Piper and a natural Swedish voice once (about 90 MB). Works offline afterwards."
	inst.pressed.connect(func(): install_voices.emit())
	body.add_child(inst)
	_voice_status = Label.new()
	_voice_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_voice_status)
	_path("piper_path", "Piper program", "Path to the Piper text-to-speech program (free, offline, natural voices).")
	_path("piper_model", "Male voice file", "Path to a Swedish Piper voice file ending in .onnx, e.g. sv_SE-nst-medium.onnx.")
	_path("piper_model_female", "Female voice file", "Optional: a female Swedish Piper voice (.onnx). If empty, female characters use the male voice with a higher pitch.")
	_path("whisper_path", "whisper.cpp program", "Path to whisper-cli from whisper.cpp (free, offline speech recognition).")
	_path("whisper_model", "Whisper model", "Path to a whisper model file such as ggml-base.bin or ggml-small.bin (small is more accurate).")
	var row := HBoxContainer.new()
	var test := Button.new()
	test.text = "Test the voice"
	test.tooltip_text = "Says a short Swedish sentence with the current settings."
	test.pressed.connect(func(): Voice.speak("Hej! Välkommen till Solberga."))
	row.add_child(test)
	var recheck := Button.new()
	recheck.text = "Apply voice settings"
	recheck.tooltip_text = "Use the paths above. Needed after changing them."
	recheck.pressed.connect(_apply_voice)
	row.add_child(recheck)
	body.add_child(row)

	_heading("Graphics")
	var q := OptionButton.new()
	for item in ["Low: fastest, for old or slow computers and phones", "Medium: shadows and soft light (default)",
			"High: detailed houses, reflections, soft shadows, glow", "Ultra: everything on, for strong graphics cards"]:
		q.add_item(item)
	q.selected = int(Settings.get_value("graphics_quality"))
	q.tooltip_text = ("Higher looks nicer but needs a stronger graphics card. Change it any time: the city is rebuilt at the new level in a few seconds.\n" +
		"Low: a small 3D picture, no shadows, simple houses, fewer people.\n" +
		"Medium: shadows, window frames and sills.\n" +
		"High: houses in full detail, reflections in windows, water and wet streets, soft shadows, light that bounces, glow, distance haze.\n" +
		"Ultra: also light bouncing between houses, sunlit haze in the air and softer distance.")
	q.item_selected.connect(_on_quality)
	body.add_child(q)
	var rs := HBoxContainer.new()
	var rl := Label.new()
	rl.text = "3D picture size:"
	rs.add_child(rl)
	var scale_box := OptionButton.new()
	for pair in SCALES:
		scale_box.add_item(String(pair[1]))
	var now: int = int(Settings.get_value("render_scale"))
	for k in SCALES.size():
		if int(SCALES[k][0]) == now:
			scale_box.selected = k
	scale_box.tooltip_text = ("How large the 3D picture is drawn before it is stretched to the window. Smaller is faster and softer. " +
		"The menus and text always stay sharp. Automatic uses 60% on Low and 100% otherwise.")
	scale_box.item_selected.connect(_on_scale)
	rs.add_child(scale_box)
	body.add_child(rs)

	_heading("Display and help")
	var ts := HBoxContainer.new()
	var tl := Label.new()
	tl.text = "Text size:"
	ts.add_child(tl)
	var spin := SpinBox.new()
	spin.min_value = 14
	spin.max_value = 30
	spin.value = int(Settings.get_value("text_size"))
	spin.tooltip_text = "Size of all menu and dialog text."
	spin.value_changed.connect(_on_text_size)
	ts.add_child(spin)
	body.add_child(ts)
	_check("show_console_on_load", "Show the console on the loading screen", "See exactly what the app is doing while it starts.")
	_check("show_task_hints", "Show an English hint of what to say", "Turn off when you're ready for a challenge: then you decide what to answer.")
	_check("word_hints", "Word meanings in talk (point at a word)", "Point at a Swedish word an NPC says to see its English meaning, and see new words in red. Turn off for the full challenge: no meanings, no red words.")
	_check("show_corrections", "Note a wrong form after I am understood", "After the people understand you, one short note on a form to say better next time. Turn off for no notes at all: the talk still answers what you meant.")
	_check("detailed_corrections", "Explain the rule behind a note", "Adds the rule in one line, for example the verb form after kan, vill and får. Only when notes are on.")
	_check("break_reminder", "Remind me to take a break", "A short line of text now and then while you play: stretch, have water, come back when you like. Nothing is lost by stopping.")
	_slider("break_minutes", "Break reminder every (min)", 15.0, 120.0, 5.0, "Minutes of play between break reminders. Only used when the box above is ticked.")
	_check("show_touch_controls", "Show on-screen movement buttons", "Large Forward/Back/Turn buttons. Useful on tablets and phones.")
	about_to_popup.connect(_refresh)


func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", UiTheme.ACCENT)
	body.add_child(l)


func _slider(key: String, label: String, lo: float, hi: float, step: float, tip: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(260, 0)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.tooltip_text = tip
	var v := Label.new()
	# Whole-number steps (such as minutes) show without decimals (0.9.65)
	var shown := "%d" if step >= 1.0 else "%.2f"
	s.value_changed.connect(func(val): v.text = shown % val)
	s.drag_ended.connect(func(_c): Settings.set_value(key, s.value))
	row.add_child(s)
	row.add_child(v)
	body.add_child(row)
	_fields[key] = s


func _path(key: String, label: String, tip: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.tooltip_text = tip
	e.placeholder_text = "not set"
	e.text_changed.connect(func(t): Settings.values[key] = t)
	row.add_child(e)
	body.add_child(row)
	_fields[key] = e


func _check(key: String, label: String, tip: String) -> void:
	var c := CheckBox.new()
	c.text = label
	c.tooltip_text = tip
	c.toggled.connect(func(on): Settings.set_value(key, on))
	body.add_child(c)
	_fields[key] = c


func _refresh() -> void:
	for key in _fields:
		var f = _fields[key]
		var v = Settings.get_value(key)
		if f is HSlider:
			f.value = float(v)
		elif f is LineEdit:
			f.text = String(v)
		elif f is CheckBox:
			f.set_pressed_no_signal(bool(v))
	_voice_status.text = "Speaking: %s.   Listening: %s." % [Voice.engine_name, Voice.stt_name]


func _apply_voice() -> void:
	Settings.save()
	Voice.setup_engines()
	_refresh()


func _on_quality(i: int) -> void:
	Settings.set_value("graphics_quality", i)
	graphics_changed.emit(i)


## The 3D picture size: stored in percent (0 = automatic), applied with the graphics level.
func _on_scale(i: int) -> void:
	Settings.set_value("render_scale", int(SCALES[i][0]))
	graphics_changed.emit(int(Settings.get_value("graphics_quality")))


func _on_text_size(v: float) -> void:
	Settings.set_value("text_size", int(v))
	ui_changed.emit()
