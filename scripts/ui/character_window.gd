# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Character creator: name, voice, looks. Live 3D preview on the left.
extends "res://scripts/ui/ui_window.gd"

signal saved(look: Dictionary)

const CuteCharacter := preload("res://scripts/world/cute_character.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

const SKINS := [["#FBE0CF", "Very light"], ["#F3CDB0", "Light"], ["#E3AE88", "Medium light"],
	["#C68B59", "Medium"], ["#A0663D", "Medium dark"], ["#6B4128", "Dark"]]
const HAIR_COLORS := [["#1F1A17", "Black"], ["#5B3A29", "Dark brown"], ["#8B5A2B", "Brown"], ["#D9A441", "Blond"],
	["#F2D98B", "Light blond"], ["#B5562B", "Red"], ["#C8C8C8", "Grey"], ["#C77DDB", "Lilac"], ["#4D9DE0", "Blue"]]
const EYE_COLORS := [["#2b2233", "Dark"], ["#5B3A29", "Brown"], ["#2E6F9E", "Blue"], ["#3F7D4A", "Green"], ["#7A6A9E", "Grey-violet"]]
const OUTFIT_COLORS := [["#5DADE2", "Sky blue"], ["#E58FA0", "Pink"], ["#8FC28A", "Green"], ["#F0A04B", "Orange"],
	["#E8C66A", "Yellow"], ["#C77DDB", "Purple"], ["#D9534F", "Red"], ["#3D5A80", "Navy"], ["#F2EFE6", "White"]]
const STYLES := [["short", "Short"], ["long", "Long"], ["ponytail", "Ponytail"], ["bun", "Bun"], ["curly", "Curly"], ["bald", "No hair"]]

var look := {}
var _preview: Node3D
var _name: LineEdit
var _gender: OptionButton
var _voice: OptionButton
var _style: OptionButton
var _outfit: OptionButton
var _lashes: CheckBox
var _build: OptionButton
var _height: HSlider
var _rot := 0.0


func _init() -> void:
	super("Your character", Vector2i(900, 680))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)

	# --- 3D preview
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(300, 440)
	svc.tooltip_text = "Preview of your character. It turns slowly so you can see all sides."
	row.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	svc.add_child(sv)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#CFE7F7")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.86, 0.9)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	we.environment = env
	sv.add_child(we)
	# The portrait has its own light, apart from the town's: a broad warm key from the front-left and above, a soft
	# shadow under the chin, a cool rim from behind, and the sky fill (0.9.94)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 150, 0)
	sun.light_energy = 1.15
	sun.light_color = Color("#FFF1DC")
	sun.shadow_enabled = true
	sun.shadow_blur = 4.0
	sun.directional_shadow_max_distance = 6.0
	sv.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -150, 0)
	rim.light_energy = 0.35
	rim.light_color = Color("#CFE3FF")
	sv.add_child(rim)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.15, -3.0)
	cam.fov = 40
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.95, 0) - cam.position, Vector3.UP), cam.position)
	sv.add_child(cam)
	_preview = CuteCharacter.new()
	sv.add_child(_preview)

	# --- form
	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	row.add_child(form)
	_name = LineEdit.new()
	_name.placeholder_text = "Your name in the game"
	_name.tooltip_text = "People in town will use this name. Characters say it, and it appears in the example answers."
	_name.text_changed.connect(func(t): look.name = t)
	_field(form, "Name:", _name)
	_gender = _options(["Woman", "Man", "Prefer not to say"], "Used for how people in town talk to you. You choose your voice separately below.")
	_gender.item_selected.connect(_on_gender)
	_field(form, "I am:", _gender)
	var vrow := HBoxContainer.new()
	_voice = _options(["Female voice", "Male voice"], "The voice that reads out the correct answers and reviews: the voice you'll copy when you practise.")
	_voice.item_selected.connect(func(i): look.voice = "f" if i == 0 else "m")
	vrow.add_child(_voice)
	var sample := Button.new()
	sample.text = "Play sample"
	sample.tooltip_text = "Hear what this voice sounds like."
	sample.pressed.connect(func(): Voice.speak("Hej! Jag heter %s." % _display_name(), -1.0, {"gender": look.get("voice", "f"), "pitch": 1.0}))
	vrow.add_child(sample)
	_field(form, "My voice:", vrow)
	_field(form, "Skin tone:", _swatches(SKINS, "skin"))
	_build = _options(["Slim", "Average", "Muscular", "Round"], "Your body type.")
	_build.item_selected.connect(func(i): _set_look("build", ["slim", "average", "muscular", "round"][i]))
	_field(form, "Body type:", _build)
	_height = HSlider.new()
	_height.min_value = 0.85
	_height.max_value = 1.15
	_height.step = 0.01
	_height.tooltip_text = "Left = shorter, right = taller."
	_height.value_changed.connect(func(v): _set_look("height", v))
	_field(form, "Height:", _height)
	var st: Array = []
	for s in STYLES:
		st.append(s[1])
	_style = _options(st, "Your hairstyle.")
	_style.item_selected.connect(func(i): _set_look("hair_style", STYLES[i][0]))
	_field(form, "Hairstyle:", _style)
	_field(form, "Hair colour:", _swatches(HAIR_COLORS, "hair"))
	_field(form, "Eye colour:", _swatches(EYE_COLORS, "eyes"))
	_outfit = _options(["Shirt and trousers", "Dress"], "What your character wears.")
	_outfit.item_selected.connect(func(i): _set_look("outfit", "shirt" if i == 0 else "dress"))
	_field(form, "Outfit:", _outfit)
	_field(form, "Outfit colour:", _swatches(OUTFIT_COLORS, "shirt"))
	_lashes = CheckBox.new()
	_lashes.text = "Eyelashes"
	_lashes.toggled.connect(func(on): _set_look("lashes", on))
	_field(form, "", _lashes)

	var buttons := HBoxContainer.new()
	var rnd := Button.new()
	rnd.text = "Surprise me"
	rnd.tooltip_text = "Pick random looks. You can still change anything afterwards."
	rnd.pressed.connect(_randomize)
	buttons.add_child(rnd)
	var done := Button.new()
	done.text = "Done"
	done.tooltip_text = "Save your character. You can change it any time from File > My character."
	done.pressed.connect(_done)
	buttons.add_child(done)
	form.add_child(buttons)


func start() -> void:
	look = Storage.get_doc("character")
	if look.is_empty():
		look = {"name": "", "gender": "f", "voice": "f", "skin": SKINS[1][0], "hair": HAIR_COLORS[1][0],
			"eyes": EYE_COLORS[0][0], "hair_style": "long", "outfit": "shirt", "shirt": OUTFIT_COLORS[0][0], "lashes": true}
	_name.text = look.get("name", "")
	_gender.select(["f", "m", "x"].find(look.get("gender", "f")))
	_voice.select(0 if look.get("voice", "f") == "f" else 1)
	for i in STYLES.size():
		if STYLES[i][0] == look.get("hair_style", "short"):
			_style.select(i)
	_outfit.select(0 if look.get("outfit", "shirt") == "shirt" else 1)
	_lashes.set_pressed_no_signal(look.get("lashes", false))
	_build.select(maxi(0, ["slim", "average", "muscular", "round"].find(look.get("build", "average"))))
	_height.set_value_no_signal(float(look.get("height", 1.0)))
	_rebuild()
	open()


func _process(delta: float) -> void:
	if visible and _preview:
		_rot += delta * 0.6
		_preview.rotation.y = sin(_rot) * 0.9


func _field(parent: Control, label: String, control: Control) -> void:
	var r := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(130, 0)
	r.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(control)
	parent.add_child(r)


func _options(items: Array, tip: String) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.tooltip_text = tip
	return o


func _swatches(colors: Array, key: String) -> HFlowContainer:
	var box := HFlowContainer.new()
	for c in colors:
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 30)
		b.tooltip_text = c[1]
		for state in ["normal", "hover", "pressed", "focus"]:
			var sb := UiTheme.box(Color(c[0]), UiTheme.ACCENT if state != "normal" else Color("#555555"), 3 if state != "normal" else 1, 4, 0, 0)
			b.add_theme_stylebox_override(state, sb)
		b.pressed.connect(_set_look.bind(key, c[0]))
		box.add_child(b)
	return box


func _set_look(key: String, value) -> void:
	look[key] = value
	_rebuild()


func _rebuild() -> void:
	_preview.build(look)


func _on_gender(i: int) -> void:
	look.gender = ["f", "m", "x"][i]
	if i < 2:
		look.voice = look.gender
		_voice.select(i)


func _display_name() -> String:
	var n := String(look.get("name", "")).strip_edges()
	return n if n != "" else "Alex"


func _randomize() -> void:
	look.skin = SKINS.pick_random()[0]
	look.hair = HAIR_COLORS.pick_random()[0]
	look.eyes = EYE_COLORS.pick_random()[0]
	look.shirt = OUTFIT_COLORS.pick_random()[0]
	look.hair_style = STYLES.pick_random()[0]
	look.outfit = ["shirt", "dress"].pick_random()
	look.lashes = randf() < 0.5
	look.build = ["slim", "average", "muscular", "round"].pick_random()
	look.height = randf_range(0.88, 1.12)
	_build.select(["slim", "average", "muscular", "round"].find(look.build))
	_height.set_value_no_signal(look.height)
	for i in STYLES.size():
		if STYLES[i][0] == look.hair_style:
			_style.select(i)
	_outfit.select(0 if look.outfit == "shirt" else 1)
	_lashes.set_pressed_no_signal(look.lashes)
	_rebuild()


func _done() -> void:
	look.name = _display_name()
	Storage.put_doc("character", look)
	Log.ok("Character saved: %s" % look.name)
	hide()
	saved.emit(look)
