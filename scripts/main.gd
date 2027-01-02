# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Starts the app: loading screen with console, then the town, menus and status bar.
extends Node
const Fonts := preload("res://scripts/core/fonts.gd")

const VERSION := "0.9.83 (natural voices: the game ships ten Swedish voices, six male and four female, so there is nothing to install; each character keeps the same one; fixes from play-testing: the phone's clock and date are the town's, as the status bar's are; the hint line sits above the Phone, Inventory and City map buttons, not over them; the inventory's three tabs wrap instead of running off the window). 0.9.82 (visits: a visit to the home is understood and answered from what the NPC knows, with the time if one is given; a yes before a question is said apart; a function word is not echoed as unknown; a clarifying question gets no reaction that assumes understanding). 0.9.81 (understanding: the talk reads the meaning of a short answer, not one expected sentence. A yes or no with extra words, a name, a place or a rephrase is understood; the person in the talk answers a place the learner named; an unclear answer is asked about in character and is not counted as a miss; a word the learner typed is never named as left out; a grammar drill stays strict and names its practice goal). 0.9.80 (copy: a Copy talk button in the talk puts the talk on the clipboard, titled with the person's name and role, ready to paste into another app). 0.9.79 (plans: an invitation is answered, and the question about when is asked before the friendly reaction, so \"Ja, gärna. När ska vi äta?\" gets \"När passar det dig?\"; a refusal is not a yes; \"Ska vi ses?\" is a plan, not a goodbye; a time is said as a sentence; a yes with no comma before the question is understood; the spellings järna and gerna count as gärna). 0.9.78 (conversation: a question beside a right answer is answered, not judged wrong; a question about someone's family is answered in character, with no invented family facts; a lone Mamma asks what is meant; dina mamma is a tip, not a block; a dash joins two acts; the Do you understand question only when nothing was understood; English little and mom are understood in mixed lines). 0.9.77 (fix: a card-or-cash helper in dialogue.gd passed a word list where a String was declared, a compile error that stopped the game from loading; 0.9.76 the calendar: game days, seasons and the clock kept in saves;fishing from the harbour quay; a weekly timed race on three loops; 0.9.75 pause menu with resume, save and quit;the minimap zooms with the wheel; cash or card at the till; walk through a door to go in; less per-frame work in the clock, the phone and the city map; 0.9.74 visuals: house walls, windows, the square's cobbles, the water and the flag use the town's soft light; secondary and warning text darker for contrast; 0.9.73 talk: asking for help gives a hint, then a sentence to try; corrections are a setting, with the rule if you want it; replies stay short; the café lists only what it sells; more ways to say prices, thanks, help and meanings; many small talk fixes since 0.9.66)"
const BUILD := "0.9.83-qa15-cycle12-r8"   # short build name: console, window title, About. An export without a build line is the earlier r4 repack.
const PICK_REACH := 2.6   # how close you must be to click a garden vegetable to pick it (0.9.44)
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const MinimapScript := preload("res://scripts/ui/minimap.gd")
const WorldScript := preload("res://scripts/world/world.gd")
const ConversationPanel := preload("res://scripts/ui/conversation_panel.gd")
const PlacementWindow := preload("res://scripts/ui/placement_window.gd")
const GoalsWindow := preload("res://scripts/ui/goals_window.gd")
const FindsWindow := preload("res://scripts/ui/finds_window.gd")
const ProgressWindow := preload("res://scripts/ui/progress_window.gd")
const ReviewWindow := preload("res://scripts/ui/review_window.gd")
const SettingsWindow := preload("res://scripts/ui/settings_window.gd")
const UiWindow := preload("res://scripts/ui/ui_window.gd")
const TextUtil := preload("res://scripts/core/text_util.gd")
const CharacterWindow := preload("res://scripts/ui/character_window.gd")
const HaircutWindow := preload("res://scripts/ui/haircut_window.gd")
const InventoryScript := preload("res://scripts/ui/inventory_window.gd")
const BigMapScript := preload("res://scripts/ui/big_map.gd")
const VoiceInstaller := preload("res://scripts/ui/voice_installer.gd")
const ClassroomWindow := preload("res://scripts/ui/classroom_window.gd")
const Phone := preload("res://scripts/ui/phone.gd")
const Mat := preload("res://scripts/world/materials.gd")
const MetroScript := preload("res://scripts/world/metro.gd")
const ServiceWindowScript := preload("res://scripts/ui/service_window.gd")
const NeedsBarScript := preload("res://scripts/ui/needs_bar.gd")
const PauseMenuScript := preload("res://scripts/ui/pause_menu.gd")

const TALK_REACH_INSIDE := 3.4     # inside a room you can talk across a counter
const SHIFT_JOBS := 4              # how many jobs one shift has

enum Menu {
	FILE_SAVE, FILE_NEW_PROFILE, FILE_QUIT, FILE_CHARACTER, FILE_SLOTS,
	VIEW_CONSOLE, VIEW_SETTINGS, VIEW_TOUCH, VIEW_VOICES, VIEW_HUD, VIEW_FPS, VIEW_RENDERER, VIEW_MAP, VIEW_PAUSE,
	LEARN_TALK, LEARN_CLASS, LEARN_REVIEW, LEARN_BEDTIME, LEARN_PLACEMENT, LEARN_CALL_HOME,
	PROG_GOALS, PROG_TREE, PROG_WEAK, PROG_INVENTORY, PROG_FINDS,
	HELP_HOW, HELP_KEYS, HELP_VOICE, HELP_ABOUT,
}

var world   # the town (scripts/world/world.gd)
var ui: Control
var theme: Theme
var conversation
var placement
var goals
var finds_win         # the Finds book: savings goal and hidden finds (0.9.41)
var progress_win
var review
var settings_win
var console_win
var character_win
var haircut_win
var inventory_win
var classroom
var _sign_tip: PanelContainer
var _sign_tip_label: Label
var _view_menu: PopupMenu   # the View menu, so its renderer item can show ON or OFF (0.9.39)
var _hover_acc := 0.0
var voice_installer
var _hud      # the phone (scripts/ui/phone.gd)
var _messages_win
var _load_layer: CanvasLayer
var _fps_on := false
var _loading: Control
var _console_text: RichTextLabel
var _loading_bar: ProgressBar
var _status: Dictionary = {}
var _hint: Label
var _hint_box: PanelContainer
var minimap   # the small map (scripts/ui/minimap.gd, a Control with refresh() and zoom; untyped so refresh() is allowed)
var big_map: Window              # the city map window (big_map.gd): View > City map, M, the phone, or a click on the small map
var _shift: Dictionary = {}    # a work shift in progress: service, jobs, i (the job you are on), first_try, missed, show_en
var _toast: PanelContainer
var _toast_label: Label
var _toast_timer := 0.0
var _toast_beside := false      # the message stands beside the conversation panel (see _place_toast)
var _touch: Control
var _talk_after_walk = null
var _use_after_walk: Dictionary = {}     # a thing in a room that you clicked: used when you arrive
var _status_acc := 0.0
var _windows: Array = []
var shop_win                 # the fridge, wardrobe and ticket machine lists (scripts/ui/service_window.gd)
var needs_bar                # kronor and the needs bars, top left (scripts/ui/needs_bar.gd)
var pause_menu               # Esc: the pause menu (scripts/ui/pause_menu.gd, 0.9.75)
var _fishing_win = null         # the harbour fishing window (scripts/ui/fishing_window.gd, 0.9.76), made when first used
var _race_runner = null         # the weekly race's timer (scripts/ui/race_runner.gd, 0.9.76), made when first used
var _life_acc := 0.0
var _warned_hunger := false
var _warned_thirst := false
var _warned_toilet := false
var _notices: Array = []   # news waiting for its toast (see _on_notice)
var _warned_energy := false
var _warned_empty := false      # hunger or thirst at zero
var _passed_out := false        # lying asleep on the street (see _start_passout)
var _doorway_t := 0.0           # walking through a front door: the check runs every tenth of a second (0.9.75)
var _doorway_cool := 0.0        # after a door, no walking in for a moment
var _doorway_rest := Vector3.ZERO    # the doorstep you last went in or out by
var _doorway_rest_set := false       # true until you have walked two metres away from that doorstep


func _ready() -> void:
	_setup_input()
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(ui)
	_load_layer = CanvasLayer.new()
	_load_layer.layer = 50          # always above the game UI while loading
	add_child(_load_layer)
	ui.modulate.a = 0.0             # the game UI fades in after loading
	_apply_theme(18)
	_build_loading_screen()
	_boot()


# ------------------------------------------------------------------ boot

func _boot() -> void:
	Log.info("LinguaRoam build %s" % BUILD)
	DisplayServer.window_set_title("LinguaRoam " + BUILD)
	# Setting the native title alone left the window showing "LinguaRoam (DEBUG)" with no build name (bug 9, checked in
	# X11). Setting the root window's title as well keeps the build name in the window title.
	get_window().title = "LinguaRoam " + BUILD
	Log.info("LinguaRoam %s" % VERSION)
	Log.info("Running on %s, renderer: %s, graphics: %s (%s)" % [OS.get_name(), RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()])
	await _step(0.05)
	var first_run := not FileAccess.file_exists(Settings.PATH)
	Settings.load_settings()
	_apply_theme(int(Settings.get_value("text_size")))
	_check_gpu(first_run)
	_console_text.get_parent().visible = Settings.get_value("show_console_on_load")
	await _step(0.15)
	Storage.save_failed.connect(func() -> void:
		_toast_show("Your progress could not be saved. The disk may be full. Your last good save is kept.", 12.0))
	Storage.open()
	await _step(0.25)
	if not Content.load_language(Settings.get_value("target_language")):
		Log.error("Could not load the language pack. Please reinstall the app or check the data folder.")
		return
	await _step(0.4)
	Learner.load_state()
	Clock.load_state()
	Progress.load_state()
	Life.load_state()
	await _step(0.5)
	Voice.setup()
	await _step(0.6)
	Log.info("Building the town of %s..." % Content.world.get("town", ""))
	# The materials know the graphics level before anything is built (every level uses the same surface shader since 0.9.63)
	Mat.set_quality(int(Settings.get_value("graphics_quality")))
	world = WorldScript.new()
	add_child(world)
	world.build(Content.world)
	world.day_hour = Progress.clock_hour     # the town clock carries on from the saved time of day (0.9.76)
	minimap = MinimapScript.new()
	minimap.name = "Minimap"
	ui.add_child(minimap)
	minimap.setup(world)
	minimap.connect("wants_full_map", _open_big_map)
	big_map = BigMapScript.new()
	big_map.name = "CityMap"
	big_map.setup(world)
	world.apply_quality(int(Settings.get_value("graphics_quality")))
	world.area_entered.connect(_on_district)
	world.player.arrived_at_target.connect(_on_arrived)
	Life.look_changed.connect(world.player.apply_look)
	world.basket_put_back.connect(func(): _toast_show("You put the things in your basket back and step outside.", 3.0))
	Progress.notice.connect(_on_notice)
	await _step(0.85)
	_build_ui()
	await _step(1.0)
	Log.ok("Ready. Välkommen!")
	var cont := Button.new()
	cont.text = "Continue"
	cont.tooltip_text = "Close the loading screen and start."
	cont.pressed.connect(_finish_loading)
	_loading.get_node("Box").add_child(cont)
	cont.grab_focus()
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(_loading) and _loading.visible:
		_finish_loading()


## Virtual machines and computers without a graphics driver render 3D on the
## CPU ("software rendering"), which is very slow. Detect it and explain.
func _check_gpu(first_run: bool) -> void:
	var gpu := (RenderingServer.get_video_adapter_name() + " " + RenderingServer.get_video_adapter_vendor()).to_lower()
	var software := false
	for hint in ["llvmpipe", "lavapipe", "softpipe", "swiftshader", "svga", "virgl", "virtio", "basic render", "vmware", "virtualbox", "parallels"]:
		if gpu.contains(hint):
			software = true
	if software:
		Log.warn("Graphics: '%s' is a virtual or software graphics device. 3D will be slow. Tips: enable 3D acceleration in the VM settings, or start the game with:  --rendering-method gl_compatibility" % RenderingServer.get_video_adapter_name())
		if RenderingServer.get_current_rendering_method() != "gl_compatibility":
			Log.warn("Tip: View > Fast renderer on/off switches to the OpenGL renderer, which is much faster here.")
		if first_run:
			Settings.values.graphics_quality = 0
			Settings.values.render_scale = 50       # a smaller 3D picture: the biggest saving when the processor draws it
			Settings.save()
			Log.info("Graphics quality set to Low and the 3D picture to 50% for this device (change them in View > Settings).")


## Where Godot reads start-up overrides: the project folder when run from the
## editor, or next to the game program for exported builds.
func _override_path() -> String:
	if OS.has_feature("editor") or OS.has_feature("debug"):
		return ProjectSettings.globalize_path("res://override.cfg")
	return OS.get_executable_path().get_base_dir().path_join("override.cfg")


## True when this run uses the fast OpenGL renderer.
func _running_fast() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## True when the preference file asks for the fast renderer on the next start (0.9.39: the menu reads
## this, so it does not depend on the renderer this run happens to use).
func _preferred_fast() -> bool:
	var path := _override_path()
	return FileAccess.file_exists(path) and FileAccess.get_file_as_string(path).contains("gl_compatibility")


## The View menu's renderer item: ON or OFF now, and what the next start will use when they differ.
func _refresh_renderer_item() -> void:
	if _view_menu == null:
		return
	var idx := _view_menu.get_item_index(Menu.VIEW_RENDERER)
	if idx < 0:
		return
	var running := _running_fast()
	var pref := _preferred_fast()
	var text := ""
	if running == pref:
		text = "Fast renderer is %s. Click to turn it %s (restart)..." % ["ON" if running else "OFF", "OFF" if running else "ON"]
	elif running:
		text = "Fast renderer is ON now, OFF after restart..."
	else:
		text = "Fast renderer is OFF now, ON after restart..."
	_view_menu.set_item_text(idx, text)


func _toggle_renderer() -> void:
	var path := _override_path()
	# The preference decides which way this click goes, so clicking twice before a restart flips back.
	if _preferred_fast():
		DirAccess.remove_absolute(path)
		_story_dialog("Full renderer", "The game will use the full renderer next time you start it.\n(Please quit and start the game again.)")
	else:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_story_dialog("Fast renderer", "Couldn't write %s. Start the game with:\n  --rendering-method gl_compatibility" % path)
			return
		f.store_string("[rendering]\n\nrenderer/rendering_method=\"gl_compatibility\"\nrenderer/rendering_method.mobile=\"gl_compatibility\"\n")
		f.close()
		_story_dialog("Fast renderer", "The game will use the fast OpenGL renderer next time you start it. In a virtual machine with 3D acceleration (virgl), this uses your real graphics card.\n(Please quit and start the game again. Switch back from the same menu.)")
	_refresh_renderer_item()
	Log.info("Renderer preference written to " + path)


func _step(fraction: float) -> void:
	_loading_bar.value = fraction * 100.0
	await get_tree().process_frame


func _finish_loading() -> void:
	if not _loading.visible or _loading.has_meta("closing"):
		return
	_loading.set_meta("closing", true)
	# Fade the loading screen out and the game UI in, while the camera glides down.
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 0.6)
	tw.tween_callback(_loading.hide)
	tw.tween_property(ui, "modulate:a", 1.0, 0.5)
	await tw.finished
	if Storage.get_doc("character").is_empty():
		character_win.start()
	elif not Learner.has_placement():
		placement.start(false)
	elif VoiceInstaller.supported() and (not Voice.piper_ready() or Voice.library_count == 0):
		_toast_show("Tip: open the phone (P) > Röster/Voices to install or update the natural voices (one time, works offline afterwards).", 9.0)
	elif Learner.due_lemmas().size() > 0:
		_toast_show("Welcome back! %d words are ready for review (Learn > Review due words, or just talk to people)." % Learner.due_lemmas().size(), 7.0)
	if Progress.new_day_today and Learner.has_placement():
		Progress.new_day_today = false
		_toast_show("New daily missions · Nya dagliga uppdrag. Press G for Goals and missions.", 7.0)
	if Storage.recovered != "":
		_toast_show(Storage.recovered, 15.0)     # last, so no other message takes its place


func _build_loading_screen() -> void:
	_loading = ColorRect.new()
	_loading.color = UiTheme.BG
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.theme = theme
	_load_layer.add_child(_loading)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 60
	box.offset_right = -60
	box.offset_top = 40
	box.offset_bottom = -40
	box.add_theme_constant_override("separation", 12)
	_loading.add_child(box)
	var title := Label.new()
	title.text = "LinguaRoam"
	title.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", UiTheme.ACCENT)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Learn a language by living it. Loading, step by step:"
	box.add_child(sub)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(0, 24)
	box.add_child(_loading_bar)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(panel)
	_console_text = RichTextLabel.new()
	_console_text.scroll_following = true
	_console_text.add_theme_font_override("normal_font", Fonts.load_font("res://assets/fonts/FreeMono.ttf"))
	_console_text.add_theme_font_size_override("normal_font_size", 15)
	_console_text.tooltip_text = "The console: what the app is doing right now, in plain words."
	panel.add_child(_console_text)
	for l in Log.lines:
		_console_text.add_text(l + "\n")
	Log.line_added.connect(func(line): _console_text.add_text(line + "\n"))


# --------------------------------------------------------------------- UI

func _build_ui() -> void:
	# Menu bar
	var bar_bg := PanelContainer.new()
	bar_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	ui.add_child(bar_bg)
	var bar := MenuBar.new()
	bar.flat = true
	bar_bg.add_child(bar)
	_menu(bar, "File", [
		[Menu.FILE_SAVE, "Save now", KEY_MASK_CTRL | KEY_S, "Progress saves automatically. This saves right now."],
		[Menu.FILE_CHARACTER, "My character...", KEY_C, "Change your name, voice and looks."],
		[Menu.FILE_NEW_PROFILE, "Start over...", 0, "Start again in a new save. Your current save is kept (asks first)."],
		[Menu.FILE_SLOTS, "Save slots...", 0, "Your saves. Pick one to play it."],
		[-1], [Menu.FILE_QUIT, "Quit", KEY_MASK_CTRL | KEY_Q, "Save and close LinguaRoam."]])
	_menu(bar, "View", [
		[Menu.VIEW_CONSOLE, "Console", KEY_F12, "Show what the app is doing (voice, saving, loading)."],
		[Menu.VIEW_SETTINGS, "Settings...", 0, "Voice speed, speech recognition, graphics quality, text size."],
		[Menu.VIEW_VOICES, "Install natural voices...", 0, "Download natural male and female voices once (about 90 MB); they then work offline."],
		[Menu.VIEW_HUD, "Show/hide the phone", 0, "The phone at the bottom right with all the shortcuts (Tab takes it out)."],
		[Menu.VIEW_MAP, "City map...", KEY_M, "The whole city on one map: streets, parks, stations, toilets and drinking fountains. Click to set a waypoint."],
		[Menu.VIEW_PAUSE, "Pause...", 0, "Pause the game: nothing moves, and the learning clock stops. Press Esc to carry on."],
		[Menu.VIEW_RENDERER, "Fast renderer is OFF. Click to turn it ON (restart)...", 0, "Switch between the fast OpenGL renderer (best for virtual machines and older graphics) and the full renderer. Takes effect after restarting the game."],
		[Menu.VIEW_FPS, "Show/hide frames per second", 0, "Shows how smoothly the game runs (in the status bar). 30+ is fine, 60 is smooth."],
		[Menu.VIEW_TOUCH, "Show/hide on-screen buttons", 0, "Big Forward/Back/Turn buttons for touch screens."]])
	# 0.9.39: the renderer item states whether the fast renderer is ON or OFF, now and after a restart
	_view_menu = bar.get_node_or_null("View") as PopupMenu
	_refresh_renderer_item()
	_menu(bar, "Learn", [
		[Menu.LEARN_TALK, "Talk to the nearest person", KEY_E, "Start a conversation with whoever is closest to you."],
		[Menu.LEARN_CLASS, "SFI classroom", KEY_L, "Learn the phrases of a topic, with meanings and pictures, before you use them in town."],
		[Menu.LEARN_REVIEW, "Review due words", KEY_R, "Spaced repetition: words that are about to be forgotten, in real sentences."],
		[Menu.LEARN_BEDTIME, "Before-bed review", 0, "Review today's new words. Sleep after reviewing helps them stick."],
		[Menu.LEARN_PLACEMENT, "Retake placement test", 0, "Re-check your level. Words you already know are kept."],
		[Menu.LEARN_CALL_HOME, "Call home (English break)", KEY_H, "Take a short break and talk to your family in English. The timer pauses."]])
	_menu(bar, "Progress", [
		[Menu.PROG_GOALS, "Goals & timers", KEY_G, "Daily and weekly goals, total time, native-speaker goal."],
		[Menu.PROG_TREE, "Skill tree", KEY_K, "Topics you have unlocked and what comes next."],
		[Menu.PROG_WEAK, "Weak spots", 0, "Your problem areas. They get extra practice automatically."],
		[Menu.PROG_INVENTORY, "Inventory (food, medicine and clothes)", KEY_I, "What you carry: eat or drink what you have, use medicine and washing things, and put on clothes like in a game inventory. Wearing changes how you look."],
		[Menu.PROG_FINDS, "Finds & savings (Samlingen)", 0, "Hidden finds to look for, and what you are saving up for. Saving is a target you choose; nothing is bought for you."]])
	_menu(bar, "Help", [
		[Menu.HELP_HOW, "How to play", KEY_F1, "A short guide to everything in the app."],
		[Menu.HELP_KEYS, "Keyboard and mouse", 0, "All the keys and clicks you can use."],
		[Menu.HELP_VOICE, "Voice setup", 0, "Install a natural voice and speech recognition (free, offline)."],
		[Menu.HELP_ABOUT, "About and licences", 0, "Version, licences and credits."]])

	# Status bar
	var status_bg := PanelContainer.new()
	status_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_bg.offset_top = -32
	ui.add_child(status_bg)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 10)
	status.clip_contents = true     # what does not fit is cut at the edge, never drawn over the rest
	status_bg.add_child(status)
	# The clock comes first, so it is always on screen: the items after it are the ones that can overflow.
	for key in ["clock", "session", "today", "total", "level", "streak", "due"]:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.add_theme_font_size_override("font_size", 15)
		status.add_child(l)
		status.add_child(VSeparator.new())
		_status[key] = l
	_status.session.tooltip_text = "Active learning time this session. It only counts while you're in a conversation, review or test, and pauses after 60 seconds without activity, during breaks, or when the window isn't focused."
	_status.today.tooltip_text = "Today's practice compared with your daily goal (Progress > Goals & timers)."
	_status.total.tooltip_text = "All your practice time compared with the FSI estimate for reaching a professional level."
	_status.level.tooltip_text = "Your level and XP. Levels unlock new topics and new parts of town."
	_status.streak.tooltip_text = "Your streak: days in a row on which you met your daily goal (Goals & missions, G). A streak freeze saves one missed day."
	_status.due.tooltip_text = "Words ready for spaced-repetition review. Click Learn > Review due words, or meet them in conversations."
	_status.clock.tooltip_text = "The time in town. A day in town takes about 48 minutes (one town minute is 2 seconds): the shops, the trams and the people follow it."
	# The prompt: a box in the middle of the bottom edge, above the status bar. It wraps
	# its text instead of cutting it off, and it shows "Press F to enter" at doors.
	_hint_box = PanelContainer.new()
	_hint_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_box.offset_bottom = -84    # 0.9.83: above the row of Phone, Inventory and City map buttons, which it used to cover
	_hint_box.custom_minimum_size = Vector2(600, 0)
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.07, 0.08, 0.1, 0.86), UiTheme.ACCENT, 2, 10, 16, 10))
	ui.add_child(_hint_box)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(568, 0)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER     # 0.9.48: centred in its box, not sitting high
	_hint.add_theme_color_override("font_color", Color("#FFFFFF"))
	_hint.add_theme_font_size_override("font_size", 20)
	_hint_box.add_child(_hint)

	_build_touch_controls()
	_build_hud()
	_build_toast()
	# The conversation panel is added after the toast, so it covers the toast. Before, the tip drawn over the dialogue
	# hid the top of its letters (the dots of Ä and i) and the "Friends" bar.
	conversation = ConversationPanel.new()
	ui.add_child(conversation)
	conversation.closed.connect(_on_conversation_closed)
	conversation.test_requested.connect(func(): placement.start(true))
	conversation.classroom_requested.connect(func(): classroom.start())
	conversation.work_requested.connect(_on_shop_work)
	_build_sign_tip()
	needs_bar = NeedsBarScript.new()
	ui.add_child(needs_bar)
	# The pause menu (0.9.75): Esc, or View > Pause. Save and quit are the same as File's.
	pause_menu = PauseMenuScript.new()
	pause_menu.can_open = Callable(self, "_can_pause")
	pause_menu.save_requested.connect(_save_all)
	pause_menu.quit_requested.connect(_quit)
	add_child(pause_menu)
	shop_win = ServiceWindowScript.new("Affär · Shop", Vector2i(620, 520))
	shop_win.message.connect(_toast_show)
	shop_win.theme = theme

	placement = PlacementWindow.new()
	goals = GoalsWindow.new()
	finds_win = FindsWindow.new()
	progress_win = ProgressWindow.new()
	review = ReviewWindow.new()
	settings_win = SettingsWindow.new()
	console_win = UiWindow.new("Console", Vector2i(860, 480))
	var console_text := RichTextLabel.new()
	console_text.custom_minimum_size = Vector2(800, 400)
	console_text.scroll_following = true
	console_text.add_theme_font_override("normal_font", Fonts.load_font("res://assets/fonts/FreeMono.ttf"))
	console_text.add_theme_font_size_override("normal_font_size", 14)
	console_text.text = "\n".join(Log.lines) + "\n"
	Log.line_added.connect(func(line): console_text.add_text(line + "\n"))
	console_win.body.add_child(console_text)
	classroom = ClassroomWindow.new()
	character_win = CharacterWindow.new()
	haircut_win = HaircutWindow.new()
	inventory_win = InventoryScript.new()
	voice_installer = VoiceInstaller.new()
	_windows.append_array([placement, goals, finds_win, progress_win, review, settings_win, console_win, character_win, haircut_win, voice_installer, classroom, shop_win, inventory_win, big_map])
	for w in _windows:
		ui.add_child(w)
	placement.finished.connect(_on_placement_done)
	character_win.saved.connect(_on_character_saved)
	haircut_win.cut.connect(_on_haircut)
	settings_win.install_voices.connect(func(): voice_installer.start())
	settings_win.graphics_changed.connect(func(q): world.apply_quality(q))
	settings_win.ui_changed.connect(_apply_text_size)

	Progress.leveled_up.connect(_on_level_up)
	Progress.story.connect(_on_story)
	Clock.ticked.connect(_refresh_status)
	_refresh_status()
	needs_bar.refresh()


func _menu(bar: MenuBar, title: String, items: Array) -> void:
	var pm := PopupMenu.new()
	pm.name = title
	bar.add_child(pm)
	for it in items:
		if it[0] == -1:
			pm.add_separator()
			continue
		pm.add_item(it[1], it[0], it[2])
		pm.set_item_tooltip(pm.get_item_index(it[0]), it[3])
	pm.id_pressed.connect(_on_menu)


func _build_touch_controls() -> void:
	_touch = HBoxContainer.new()
	_touch.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_touch.offset_top = -110
	_touch.offset_left = 12
	_touch.offset_bottom = -40
	_touch.add_theme_constant_override("separation", 8)
	ui.add_child(_touch)
	for spec in [["Turn left", "touch_left"], ["Forward", "touch_forward"], ["Back", "touch_back"], ["Turn right", "touch_right"]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(110, 64)
		b.tooltip_text = "Hold to %s." % spec[0].to_lower()
		b.button_down.connect(func(): world.player.set(spec[1], true))
		b.button_up.connect(func(): world.player.set(spec[1], false))
		_touch.add_child(b)
	var talk := Button.new()
	talk.text = "Talk"
	talk.custom_minimum_size = Vector2(110, 64)
	talk.tooltip_text = "Talk to the nearest person."
	talk.pressed.connect(_interact)
	_touch.add_child(talk)
	_touch.visible = Settings.get_value("show_touch_controls")


## The phone (bottom right): all the shortcuts, like a phone in an open-world game.
func _build_hud() -> void:
	_hud = Phone.new()
	# The phone shows the town's clock and day, the same as the status bar (0.9.83)
	_hud.game_hour_source = func(): return world.day_hour if world != null else -1.0
	_hud.game_day_source = func(): return Progress.game_day()
	ui.add_child(_hud)
	_hud.app_opened.connect(_on_app)
	_hud.inventory_pressed.connect(_open_inventory)
	_hud.map_pressed.connect(_toggle_big_map)
	_hud.visible = Settings.get_value("show_hud")
	_messages_win = UiWindow.new("Meddelanden · Messages", Vector2i(620, 520))
	_windows.append(_messages_win)     # added to the screen with the other windows


func _on_app(id: String) -> void:
	match id:
		"class": classroom.start()
		"review": review.start(false)
		"goals": goals.open()
		"map": _open_big_map()
		"skills": _open_progress(0)
		"call": _call_home()
		"messages": _show_messages()
		"me": character_win.start()
		"voices": voice_installer.start()
		"settings": settings_win.open()
		"help": _help("how")


func _show_messages() -> void:
	for c in _messages_win.body.get_children():
		c.queue_free()
	var msgs: Array = Progress.data.get("messages", [])
	if msgs.is_empty():
		var l := Label.new()
		l.text = "No messages yet. Talk to people in town: things will happen."
		_messages_win.body.add_child(l)
	for i in range(msgs.size() - 1, -1, -1):
		var m: Dictionary = msgs[i]
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UiTheme.box(Color("#EAF2FB"), Color("#9DB7D9"), 1, 8, 12, 8))
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(540, 0)
		l.text = "%s\n%s" % [m.get("date", ""), m.get("text", "")]
		box.add_child(l)
		_messages_win.body.add_child(box)
	_messages_win.open()


## Short news from the progress system (missions, the chest, streaks, words). They queue, so
## each one gets its own toast and sound.
func _on_notice(text: String, sound: String) -> void:
	if _notices.size() >= 5:
		_notices.pop_front()
	_notices.append([text, sound])


func _on_story(text: String) -> void:
	Sfx.play("message")
	_toast_show(text, 10.0)
	_hud.notify_message()


## The haircut is paid for and the new style is set: the character changes at once (0.9.51).
func _on_haircut(look: Dictionary, note: String) -> void:
	world.player.apply_look(look)
	_toast_show(note, 6.0)


func _on_character_saved(look: Dictionary) -> void:
	world.player.apply_look(look)
	if not Learner.has_placement():
		placement.start(false)
	else:
		_toast_show("Looking good, %s!" % look.get("name", ""), 3.0)


func _build_sign_tip() -> void:
	_sign_tip = PanelContainer.new()
	_sign_tip.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.TIP, Color("#767676"), 1, 0, 8, 6))
	_sign_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign_tip.visible = false
	_sign_tip_label = Label.new()
	_sign_tip_label.add_theme_color_override("font_color", Color("#1B1B1B"))
	_sign_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign_tip.add_child(_sign_tip_label)
	ui.add_child(_sign_tip)


func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 46
	_toast.offset_left = -330
	_toast.offset_right = 330
	_toast.visible = false
	var sb := UiTheme.box(UiTheme.TIP, UiTheme.ACCENT, 2, 4, 14, 10)
	_toast.add_theme_stylebox_override("panel", sb)
	ui.add_child(_toast)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_toast.add_child(row)
	# 0.9.48: the text and the OK button share one middle line (the text used to sit high beside the button)
	_toast_label = Label.new()
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.custom_minimum_size = Vector2(540, 0)
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_toast_label.add_theme_color_override("font_color", Color("#1B1B1B"))
	row.add_child(_toast_label)
	var ok := Button.new()
	ok.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ok.text = "OK"
	ok.pressed.connect(func(): _toast.visible = false)
	row.add_child(ok)


func _toast_show(text: String, seconds: float = 6.0) -> void:
	if _toast_label == null:
		return    # UI not built yet (still loading)
	_toast_label.text = text
	_toast.visible = true
	_toast.move_to_front()     # the windows were added later, and hid messages behind them
	_toast_timer = seconds
	_place_toast()
	Log.info("Message: " + text.replace("\n", " "))


## A message stands at the middle of the top. During a talk it stands to the left of the conversation panel, which fills
## the right half of the screen, so it covers neither the words nor the buttons of the talk.
func _place_toast() -> void:
	var beside: bool = conversation != null and conversation.visible
	if beside == _toast_beside:
		return
	_toast_beside = beside
	_toast.anchor_left = 0.0 if beside else 0.5
	_toast.anchor_right = 0.5
	_toast.offset_left = 240.0 if beside else -330.0      # right of the needs bars
	_toast.offset_right = -8.0 if beside else 330.0
	_toast.offset_bottom = 0.0                            # as high as its text needs
	_toast_label.custom_minimum_size.x = 200.0 if beside else 540.0
	_toast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if beside else Control.SIZE_FILL


# --------------------------------------------------------------- runtime

var _session_secs := 0.0      # how long this session has run (0.9.41, for the break reminder)
var _breaks_shown := 0        # how many break reminders this session has shown


## Seconds of play between break reminders (0.9.65): the setting, kept between 15 and 120 minutes.
func _break_secs() -> float:
	return clampf(float(Settings.get_value("break_minutes")), 15.0, 120.0) * 60.0


func _process(delta: float) -> void:
	# A gentle break reminder (0.9.41): every so many minutes of play (0.9.65: the setting break_minutes, an hour by default),
	# a line of text. It never costs anything, and it can be turned off.
	_session_secs += delta
	if bool(Settings.get_value("break_reminder")) and _session_secs >= _break_secs() * float(_breaks_shown + 1):
		_breaks_shown += 1
		var minutes := int(round(_break_secs() / 60.0 * float(_breaks_shown)))
		_toast_show("You have been playing for %d minutes. Stretch, have some water, and come back any time: your progress is saved." % minutes, 8.0)
	# Green fumes while you have gone more than a week without a shower (0.9.40)
	if world != null and world.player != null and world.player.character != null:
		world.player.character.set_stink(Life.stinks())
	if world == null or world.player == null or _hint == null:
		return
	if _toast_timer > 0.0:
		_toast_timer -= delta
		_place_toast()      # a talk may begin or end while the message shows
		if _toast_timer <= 0.0:
			_toast.visible = false
	if _toast_timer <= 0.0 and _notices.size() > 0:
		var nxt: Array = _notices.pop_front()
		Sfx.play(String(nxt[1]), 0.8)
		_toast_show(String(nxt[0]), 6.0)
	var emergency: String = Life.tick(delta)
	if emergency != "":
		_on_emergency(emergency)
	_life_acc += delta
	if _life_acc > 0.25:
		_life_acc = 0.0
		needs_bar.refresh()
		_check_needs()
	world.player.controls_enabled = not _ui_blocking() and not (world.transit != null and world.transit.is_riding()) and not _passed_out
	Clock.activity = _current_activity()
	_hud.visible = Settings.get_value("show_hud") and not conversation.visible
	if _ui_blocking() and _hud.is_open:
		_hud.close()
	_hover_acc += delta
	if _hover_acc > 0.08:
		_hover_acc = 0.0
		_update_sign_tip()
	_status_acc += delta
	if _status_acc > 0.25:
		_status_acc = 0.0
		_update_hint()
		_hint_box.visible = _hint.text != ""
	if minimap != null:
		minimap.visible = Settings.get_value("show_hud") and not conversation.visible and not world.is_inside()
		minimap.refresh()          # redraws only when something it shows has changed (0.9.75)
	_check_doorway(delta)
	if not _shift.is_empty() and not world.is_inside():
		_end_shift(true)


## Walking through a front door goes in, with no F (0.9.75). Checked ten times a second (see world.gd,
## doorway_walked_through). After you come out, or go in, nothing goes in again until you have walked two
## metres away from that doorstep, and for a second after each change, so a doorway cannot send you in and
## out again by accident.
func _check_doorway(delta: float) -> void:
	_doorway_cool = maxf(_doorway_cool - delta, 0.0)
	_doorway_t -= delta
	if _doorway_t > 0.0:
		return
	_doorway_t = 0.1
	if world.is_inside():
		_doorway_rest = world.doorstep()          # inside: the way out is the doorstep you come out on
		_doorway_rest_set = true
		return
	var pl = world.player
	if pl == null or not pl.controls_enabled or pl.riding or _passed_out:
		return
	if world.transit != null and world.transit.is_riding():
		return
	if _doorway_rest_set:
		var away: Vector3 = pl.position - _doorway_rest
		if Vector2(away.x, away.z).length() < 2.0:
			return
		_doorway_rest_set = false
	if _doorway_cool > 0.0:
		return
	var v: Vector3 = pl.velocity
	var door: Dictionary = world.doorway_walked_through(Vector3(v.x, 0.0, v.z))
	if door.is_empty():
		return
	_doorway_rest = door["front"]
	_doorway_rest_set = true
	_doorway_cool = 1.0
	if world.enter_door(door):
		_toast_show("Inside: %s · %s" % [door.name, door.get("name_en", "")], 3.0)


## What the learner is doing right now (the clock only counts learning).
func _current_activity() -> String:
	if conversation.visible:
		return "shadowing" if conversation.shadow_mode else ("conversation" if not conversation.ex.is_empty() else "explore")
	if review.visible and review.current != "":
		return "review"
	if placement.visible and placement.test != null and not placement.test.finished:
		return "placement"
	if classroom.visible and classroom.index < classroom.items.size() and classroom.items.size() > 0:
		return "class"
	return "explore"


## English hint when the mouse points at a sign in the town.
func _update_sign_tip() -> void:
	var mouse := get_viewport().get_mouse_position()
	var over_gui := get_viewport().gui_get_hovered_control() != null
	var text := ""
	if not over_gui and not _ui_blocking():
		var cam: Camera3D = world.camera
		var from := cam.project_ray_origin(mouse)
		var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(mouse) * 80.0, world.HINT_LAYER)
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.collider.has_meta("hint"):
			text = hit.collider.get_meta("hint")
	_sign_tip.visible = text != ""
	if text != "":
		_sign_tip_label.text = text
		_sign_tip.position = mouse + Vector2(18, 18)
		_sign_tip.reset_size()


## Whether the game may be paused now (0.9.75): not while loading, and not while a window or a conversation is open.
func _can_pause() -> bool:
	return world != null and not _loading.visible and not _ui_blocking()


func _ui_blocking() -> bool:
	if conversation and conversation.visible:
		return true
	for w in _windows:
		if w.visible:
			return true
	return false


func _update_hint() -> void:
	if conversation.visible:
		_hint.text = ""
		world.hide_prompt()
		return
	if world.is_inside():
		_hint.text = _inside_hint()
		return
	if world.transit != null:
		var ride_hint: String = world.transit.hint_text()
		if ride_hint != "":
			_hint.text = ride_hint
			return
	var door: Dictionary = world.nearby_door()
	if not door.is_empty():
		_hint.text = "Walk through the door to go in, or press F: %s (%s)." % [door.name, door.get("name_en", "")]
		return
	# A vegetable in a garden close by (0.9.45)
	var crop: String = world.nearest_crop(PICK_REACH)
	if crop != "" and world.nearest_npc(1.6) == null:
		_hint.text = "Press E, or click the vegetable, to pick it. Picked food goes in your bag (I)."
		return
	# A toilet or fountain close by: say what E does there (0.9.39)
	var st: Dictionary = world.nearest_street_thing()
	if not st.is_empty() and world.nearest_npc(1.6) == null:
		_hint.text = "Press E to %s." % _street_thing_verb(String(st.get("action", "")))
		return
	var n = world.nearest_npc(3.5)
	if n:
		_hint.text = "%s (%s) is here. Press E or click them to talk." % [n.data.name, n.data.role]
	else:
		_hint.text = "Walk with WASD or the arrow keys (hold Shift to run, Q to auto-run), or click the ground. Click a person to talk, or a vegetable in a garden to pick it (3 a day). Tab = phone." + (" B = ride the bicycle." if Life.bike else "")


## What E does at a street thing, for the prompt (0.9.39).
func _street_thing_verb(action: String) -> String:
	if action == "toilet":
		return "use the toilet (toalett)"
	if action == "fountain":
		return "drink at the fountain (dricksfontän)"
	if action == "kiosk":
		return "buy from the kiosk (köp)"
	if action == "market":
		return "buy or sell at the stall (köp, sälj)"
	if action == "square":
		return "count your visit to this square (besök torget)"
	if action == "find":
		return "search for the hidden find (leta)"
	if action == "fish":
		return "go fishing from the quay (fiska)"
	if action == "race":
		return "take part in the weekly race (lopp)"
	return "use this"


## The full-size map opens in the middle of the screen; clicking it sets or clears the waypoint.
## The city map (View > City map, M, the phone's Map app, or a click on the small map).
func _open_big_map() -> void:
	big_map.open_map()


func _toggle_big_map() -> void:
	if big_map.visible:
		big_map.hide()
	else:
		_open_big_map()


func _refresh_status() -> void:
	if _status.is_empty():
		return
	Progress.check()
	_status.session.text = "Session " + TextUtil.format_duration(Clock.session_seconds)
	var goal_min := int(Settings.get_value("daily_goal_minutes"))
	var today_min := int(Clock.today_seconds() / 60.0)
	_status.today.text = "Today %d / %d min%s" % [today_min, goal_min, "  (goal met!)" if today_min >= goal_min else ""]
	var target := Clock.target_hours()
	_status.total.text = "Total %s of %d h (%.1f%%)" % [Clock.format_hours(Clock.total_seconds()), int(target), 100.0 * Clock.total_seconds() / (target * 3600.0)]
	var lvl := Progress.level()
	_status.level.text = "Level %d · %d / %d XP" % [lvl, Progress.xp(), Progress.xp_for_level(lvl + 1)]
	_status.streak.text = "Streak %d" % Progress.current_streak()
	_status.due.text = "Reviews due: %d" % Learner.due_lemmas().size()
	var why := Clock.pause_reason()
	if why != "":
		_status.session.text += " (paused: %s)" % why
	if world != null:
		var hour: float = world.day_hour
		var hh := int(hour)
		var mm := int((hour - float(hh)) * 60.0)
		_status.clock.text = "Time %02d:%02d" % [hh, mm]
		if world.player != null and world.player.always_run:
			_status.session.text += "  ·  Auto-run (Q)"
		if world.has_waypoint:
			_status.session.text += "  ·  Waypoint %d m" % int(world.waypoint_distance())
	if _hud:
		_hud.set_badge("review", Learner.due_lemmas().size())
	if _fps_on:
		_status.session.text += "  ·  %d FPS" % Engine.get_frames_per_second()


## Q keeps you running without holding Shift, like the auto-run of a role-playing game. Q again walks.
func _toggle_always_run() -> void:
	if world == null or world.player == null:
		return
	world.player.always_run = not world.player.always_run
	Sfx.play("click", 0.6)


func _unhandled_input(event: InputEvent) -> void:
	if world == null or _loading.visible:
		return
	Clock.poke()
	if event is InputEventMouseButton and event.pressed and not _ui_blocking():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			world.zoom(-0.8)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			world.zoom(0.8)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _ui_blocking():
		var cam: Camera3D = world.camera
		var from := cam.project_ray_origin(event.position)
		var to := from + cam.project_ray_normal(event.position) * 200.0
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 9))
		_use_after_walk = {}
		_talk_after_walk = null
		# A vegetable in a community garden: click it to pick it (0.9.44). Far away, walk over first.
		if not world.is_inside():
			var crop: String = world.crop_key_at(event.position)
			if crop != "":
				var cpos: Vector3 = world.crop_position(crop)
				if world.player.global_position.distance_to(cpos) <= PICK_REACH:
					_pick_crop(crop)
				else:
					_use_after_walk = {"action": "crop", "key": crop}
					world.player.walk_to(cpos)
				get_viewport().set_input_as_handled()
				return
		# A person: walk up to them and talk
		if not hit.is_empty() and hit.collider.has_meta("npc_id"):
			var npc_node: Node3D = world.person_node(String(hit.collider.get_meta("npc_id")))
			if npc_node == null:
				npc_node = hit.collider as Node3D
			var reach: float = TALK_REACH_INSIDE if world.is_inside() else 3.0
			if _npc_distance(npc_node) < reach:
				_start_talk(npc_node)
			else:
				var dir: Vector3 = (world.player.global_position - npc_node.global_position)
				dir.y = 0
				world.player.walk_to(npc_node.global_position + dir.normalized() * 1.6)
				_talk_after_walk = npc_node
			get_viewport().set_input_as_handled()
			return
		# A thing in a room (the bed, a shelf, a machine): walk up to it and use it
		if world.is_inside():
			var thing: Dictionary = world.thing_at_screen(event.position, not _shift.is_empty())
			if not thing.is_empty():
				if world.thing_distance(thing) <= float(thing.get("reach", 2.0)):
					_use_thing(thing)
				else:
					_use_after_walk = thing
					world.player.walk_to(thing["stand"])
				get_viewport().set_input_as_handled()
				return
		if hit.is_empty():
			return
		world.player.walk_to(hit.position)
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	Clock.poke()
	if world == null or _loading.visible or not event.pressed or event.is_echo():
		return
	if _ui_blocking():
		return
	var k: InputEventKey = event
	match k.keycode:
		KEY_E: _interact()
		KEY_B: _toggle_bike()
		KEY_R: review.start(false)
		KEY_G: goals.open()
		KEY_K: _open_progress(0)
		KEY_M: _toggle_big_map()
		KEY_I: _open_inventory()
		KEY_H: _call_home()
		KEY_C: character_win.start()
		KEY_L: classroom.start()
		KEY_F: _use_door()
		KEY_TAB, KEY_P:
			Sfx.play("click", 0.6)
			_hud.toggle()
		KEY_F1: _help("how")
		KEY_F12: console_win.open()
		KEY_Q:
			if not k.ctrl_pressed:
				_toggle_always_run()


func _input(event: InputEvent) -> void:
	# Any input means the learner is active (for the idle timer).
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		Clock.poke()


## Picks a garden vegetable (0.9.44), if you are close enough to it. Then the garden shows the change.
func _pick_crop(key: String) -> void:
	if world.player.global_position.distance_to(world.crop_position(key)) > PICK_REACH + 0.8:
		_toast_show("Get a bit closer to the vegetables.", 3.0)
		return
	_toast_show(Life.pick_crop(key), 5.0)
	world.refresh_gardens()


func _on_arrived() -> void:
	if not _use_after_walk.is_empty():
		var thing := _use_after_walk
		_use_after_walk = {}
		if String(thing.get("action", "")) == "crop":
			_pick_crop(String(thing.get("key", "")))
		elif world.is_inside() and world.thing_distance(thing) <= float(thing.get("reach", 2.0)) + 0.6:
			_use_thing(thing)
	if _talk_after_walk != null and is_instance_valid(_talk_after_walk):
		var reach: float = TALK_REACH_INSIDE if world.is_inside() else 3.0
		if _npc_distance(_talk_after_walk) < reach:
			_start_talk(_talk_after_walk)
	_talk_after_walk = null


## F: go in at a door close by, or go out when you are inside a building.
func _use_door() -> void:
	if _passed_out:
		return
	if world.transit != null and world.transit.is_riding():
		_toast_show("You are on the bus or tram: press E at a stop to get off first.", 4.0)
		return
	if world.is_inside():
		if world.exit_near():
			_toast_show("You step outside.", 3.0)      # before leaving: a message about the basket takes its place
			world.leave_building()
		else:
			_toast_show("Walk to the door to go out, then press F.", 3.0)
		return
	var door: Dictionary = world.nearby_door()
	if door.is_empty():
		_toast_show("No door close by. Walk up to a door: the name of the place shows when you are close.", 4.0)
		return
	if world.player.riding:
		world.player.set_riding(false)      # the bicycle stays outside
	if world.enter_door(door):
		_toast_show("Inside: %s · %s" % [door.name, door.get("name_en", "")], 3.0)


func _talk_nearest() -> void:
	var n = world.nearest_npc(3.5)
	if n == null:
		_toast_show("Nobody is close enough. Walk up to someone first (their name floats above their head).", 4.0)
		return
	_start_talk(n)


## How far a person is from you (metres, on the ground).
func _npc_distance(n) -> float:
	if n == null or not is_instance_valid(n):
		return 100000.0
	var a: Vector3 = n.global_position
	var b: Vector3 = world.player.global_position
	return Vector2(a.x - b.x, a.z - b.z).length()


func _start_talk(n) -> void:
	world.player.cancel_target()
	n.face(world.player.global_position)
	if _npc_distance(n) > 0.2:
		world.player.look_at(Vector3(n.global_position.x, world.player.global_position.y, n.global_position.z), Vector3.UP)
	# On a shift the person you work for tells you the job again
	if not _shift.is_empty() and n == world.inside_npc():
		_say_job(true)
		return
	Progress.note("people", 1, String(n.data.get("id", "")))
	var place: Dictionary = _talk_place(n)
	var special: String = String(n.data.get("special", ""))
	if special == "" or (special == "classroom" and bool(place.get("at_work", false))):
		world.talk_target = n
	conversation.open(n.data, n, place)


## Where a talk happens, for the talk engine: what the person's workplace
## offers, whether you are inside it with them, the time of day.
func _talk_place(n) -> Dictionary:
	var at_work: bool = world.is_inside() and n == world.inside_npc()
	var building: String = String(n.data.get("building", ""))
	var service: String = world.inside_service() if at_work else String(WorldScript.TOWN_SERVICE.get(building, ""))
	if service == "none":
		service = ""
	var room: String = world.inside_kind() if at_work else ""
	return {"service": service, "at_work": at_work, "place": building, "room": room, "hour": float(world.day_hour), "busy": not _shift.is_empty()}


func _on_conversation_closed() -> void:
	world.talk_target = null
	world.stop_all_facing()
	_refresh_status()


func _on_district(d: Dictionary) -> void:
	if not d.is_empty():
		_toast_show("%s · %s" % [d.name, d.name_en], 3.0)


func _on_level_up(level: int, unlocked: Array) -> void:
	Sfx.play("levelup")
	var titles: PackedStringArray = []
	for t in unlocked:
		titles.append(Progress.node_title(t))
	var opened: PackedStringArray = []
	for d in Content.world.districts:
		if int(d.unlock_level) == level:
			opened.append(d.name_en)
	var msg := "Level %d!" % level
	if titles.size() > 0:
		msg += "  New topics: " + ", ".join(titles) + "."
	if opened.size() > 0:
		msg += "  The road to " + ", ".join(opened) + " is open now."
	_toast_show(msg, 9.0)


func _on_placement_done(result: Dictionary) -> void:
	if result.is_empty():
		return
	if placement.test_mode == "level_test":
		# The weekly test (0.9.83) always counts: its band moves the step on the ladder, and words it shows are known.
		var before_known := int(Learner.data.placement.get("known_rank", 0))
		if int(result.known_rank) > before_known:
			Learner.apply_placement(result)
		var move: Dictionary = Learner.apply_weekly(str(result.cefr))
		Progress.set_certified(str(move.after_label))
		Progress.add_xp("test_pass")
		if int(move.after) > int(move.before):
			_toast_show("Weekly test: you moved up from %s to %s. +%d XP" % [move.before_label, move.after_label, Progress.XP.test_pass], 8.0)
		else:
			_toast_show("Weekly test done. Your level is %s. +%d XP" % [move.after_label, Progress.XP.test_pass], 8.0)
		return
	Learner.apply_placement(result)
	Learner.start_ladder(str(result.cefr))
	if not Progress.flag("intro_seen"):
		Progress.set_flag("intro_seen", "")
		Progress.add_message("Moster Lena (your aunt): Welcome to Solberga! Go to Konditori Kanel on the square and ask for Astrid. And sign up at SFI by the station: Eva is a great teacher. Kram! (= hugs)")
		_hud.notify_message()
		_story_dialog("Welcome to %s" % Content.world.town, Content.world.intro_en)
	_refresh_status()


func _on_menu(id: int) -> void:
	match id:
		Menu.FILE_SAVE:
			_save_all()
			Settings.save()
			_toast_show("Saved.", 2.0)
		Menu.VIEW_PAUSE:
			if _can_pause():
				pause_menu.open()
		Menu.FILE_NEW_PROFILE:
			var c := ConfirmationDialog.new()
			c.title = "Start over?"
			c.dialog_text = "This starts %s for %s in a new save with the placement test. Your current save (%s) is kept as it is, and you can go back to it from File > Save slots." % [Storage.slot_label(Storage.new_slot_name()), Content.lang_info.name, Storage.slot_label(Storage.slot)]
			c.ok_button_text = "Start over in a new save"
			c.cancel_button_text = "Keep playing"
			c.confirmed.connect(_start_over)
			ui.add_child(c)
			c.popup_centered()
		Menu.FILE_SLOTS:
			shop_win.show_list("Save slots", Callable(self, "_slot_rows"), "No saves yet.")
		Menu.FILE_QUIT:
			_quit()
		Menu.FILE_CHARACTER:
			character_win.start()
		Menu.VIEW_MAP:
			_toggle_big_map()
		Menu.VIEW_VOICES:
			voice_installer.start()
		Menu.VIEW_RENDERER:
			_toggle_renderer()
		Menu.VIEW_FPS:
			_fps_on = not _fps_on
		Menu.VIEW_HUD:
			_hud.visible = not _hud.visible
			Settings.set_value("show_hud", _hud.visible)
		Menu.VIEW_CONSOLE:
			console_win.open()
		Menu.VIEW_SETTINGS:
			settings_win.open()
		Menu.VIEW_TOUCH:
			_touch.visible = not _touch.visible
			Settings.set_value("show_touch_controls", _touch.visible)
		Menu.LEARN_TALK:
			_interact()
		Menu.LEARN_REVIEW:
			review.start(false)
		Menu.LEARN_CLASS:
			classroom.start()
		Menu.LEARN_BEDTIME:
			review.start(true)
		Menu.LEARN_PLACEMENT:
			placement.start(false)
		Menu.LEARN_CALL_HOME:
			_call_home()
		Menu.PROG_GOALS:
			goals.open()
		Menu.PROG_FINDS:
			finds_win.open()
		Menu.PROG_TREE:
			_open_progress(0)
		Menu.PROG_WEAK:
			_open_progress(1)
		Menu.PROG_INVENTORY:
			_open_inventory()
		Menu.HELP_HOW:
			_help("how")
		Menu.HELP_KEYS:
			_help("keys")
		Menu.HELP_VOICE:
			_help("voice")
		Menu.HELP_ABOUT:
			_help("about")


func _open_progress(tab: int) -> void:
	progress_win.show_tab(tab)


func _call_home() -> void:
	var calls: Array = Content.world.get("parents_call", [])
	if calls.is_empty():
		return
	var idx := int(Progress.data.get("call_index", 0))
	Progress.data.call_index = idx + 1
	Progress.save()
	Clock.active = false
	var d := _story_dialog("Calling home (English break)",
		calls[idx % calls.size()] + "\n\n(Breaks are healthy. The learning timer is paused during calls.)")
	d.confirmed.connect(func(): Clock.active = true)
	d.canceled.connect(func(): Clock.active = true)


func _story_dialog(title: String, text: String) -> AcceptDialog:
	var d := AcceptDialog.new()
	d.title = title
	d.dialog_text = text
	d.dialog_autowrap = true
	d.min_size = Vector2i(620, 200)
	d.ok_button_text = "OK"
	ui.add_child(d)
	d.popup_centered(Vector2i(620, 0))
	return d


func _help(topic: String) -> void:
	var texts := {
		"how": ["How to play",
			"You've just moved to a small Swedish town. Walk around and talk to people.\n\n" +
			"• Talking: walk up to someone and press E (or click them). They speak and show pictures. Words in red are new: point at them to see the meaning.\n" +
			"• Side talk: you can add a question or an introduction to your answer, like «Jag heter Ian. Hur mår du idag?». They answer it, then check your answer.\n" +
			"• Buildings: walk through the front door to go in (or press F when you are at it). Some people work inside.\n" +
"• Life: your kronor and needs (food, thirst, toilet, energy, form, health, appearance) are at the top left. Sleep at home to restore energy; every seventh night the rent is paid. Form grows when you sleep, from the gym, dancing, walking, running and cycling during the day.\n" +
"• Health and looks: medicine and toothpaste are used from your inventory (I) under Use, and a shower at home freshens you. Good food and clothes you wear help too.\n" +
"• Garden: click a vegetable in a community garden to pick it. You can pick 3 a day; the garden grows back when you sleep.\n" +
"• Shops: you buy things by talking to the person who works there, in Swedish: «En kaffe, tack.», «Vad kostar ett dagkort?». In the grocery store you can also take things from the shelves (E) and pay at the till, by card or in cash.\n" +
"• Things: walk up to the bed, the fridge, the wardrobe, a treadmill or a ticket machine. A sign shows above it: press E, or click it.\n" +
"• Work: ask «Kan jag jobba här?». The person tells you each job in Swedish; go to the right place and press E. Ask again (E next to them) to hear it slowly and see what it means. Some jobs need a higher level.\n" +
"• Bicycle: buy one at the bicycle shop, then press B to ride. Park it outside before you go in.\n" +
			"• Answering: press Start speaking and say your answer, or type it. Try first, even if unsure: you learn more that way. You'll get gentle feedback right away.\n" +
			"• Slow voice: use the Voice speed slider in every conversation.\n" +
			"• Reviews: words come back just before you'd forget them, in conversations or via Learn > Review due words.\n" +
			"• Levels: everything you do earns XP. Levels unlock topics (Progress > Skill tree) and new parts of town (closed roads open up).\n" +
			"• Goals: Progress > Goals & timers shows daily and weekly goals based on research, and your total time.\n" +
			"• Level tests: visit Karin at the Språkcentrum.\n" +
			"• Breaks: Learn > Call home lets you talk to your family in English. The timer pauses.\n\n" +
			"The app adapts to you: it tracks what you know and where you make mistakes, and chooses what people say so that you understand almost everything, plus one or two new words."],
		"keys": ["Keyboard and mouse",
			"W or Up arrow: walk forward\nS or Down arrow: walk backward\nA / D or Left / Right arrow: turn\nHold Shift to run. Q auto-runs forward (S or Q stops it).\n" +
			"Click the ground: walk there\nClick a person: walk to them and talk\n" +
			"Space: jump\nWalk through a front door to go in (or F at the door), and F to go out again\n" +
			"Mouse wheel: camera closer / further. Over the small map: zoom it (Reset view puts it back)\nPoint at a sign: see what it means in English\n\n" +
			"Click a thing in a room (the bed, a shelf, a machine): walk to it and use it\nClick a vegetable in a community garden: pick it (3 a day)\n" +
			"E: talk to the nearest person, or use the thing you are standing at (a sign shows above it)\nB: get on or off your bicycle\nL: SFI classroom\nR: review due words\nG: goals & timers\nK: skill tree\nM: city map (toilets, fountains and places)\nI: inventory (food, medicine and clothes)\n" +
			"H: call home\nF1: this help\nF12: console\nEsc: pause (Esc again, or Resume, carries on); also leaves a conversation\nCtrl+S: save   Ctrl+Q: quit\nFile > Save slots: keep more than one save and play any of them"],
		"voice": ["Voice setup (free and offline)",
			"Status now: speaking with %s; listening with %s.\n\n" % [Voice.engine_name, Voice.stt_name] +
			"On Ubuntu, the simplest voice:\n    sudo apt install speech-dispatcher espeak-ng\n\n" +
			"For a natural voice, install Piper and a Swedish voice (sv_SE-nst-medium), then enter both paths in View > Settings.\n\n" +
			"To answer by speaking, build whisper.cpp and download a model (ggml-base.bin, or ggml-small.bin for better accuracy), " +
			"then enter the paths to whisper-cli and the model in View > Settings and press Apply voice settings.\n\n" +
			"Full step-by-step commands are in README.md."],
		"about": ["About LinguaRoam",
			"LinguaRoam build %s (version %s)\nFree software under the GNU General Public License, version 3 or later.\n\n" % [BUILD, VERSION] +
			"Built with the Godot Engine (MIT). Fonts: GNU FreeFont, a Times-style serif and a Courier-style mono (GPL version 3 or later, with the font exception). " +
			"Optional: Piper text-to-speech (MIT), whisper.cpp speech recognition (MIT), godot-sqlite (MIT).\n\n" +
						"Study-time targets: US Department of State, Foreign Service Institute.\nPictures and town: made for this project."],
	}
	var t: Array = texts[topic]
	_story_dialog(t[0], t[1])


## Starts again in a new save slot (0.9.44). The save you leave is written first and never wiped.
func _start_over() -> void:
	_switch_slot(Storage.new_slot_name(), true)
	_toast_show("Starting over in %s. Your other saves are kept." % Storage.slot_label(Storage.slot), 4.0)
	character_win.start()      # as at the very first start; the placement test follows


## Plays a save slot (File > Save slots).
func _play_slot(slot_name: String) -> void:
	if slot_name == Storage.slot:
		return
	_switch_slot(slot_name, false)
	if Storage.recovered != "":
		_toast_show(Storage.recovered, 15.0)
	else:
		_toast_show("Playing %s." % Storage.slot_label(slot_name), 3.0)


## The rows of the Save slots window: each save, and whether it is the one you are playing.
func _slot_rows() -> Array:
	var rows: Array = []
	for n in Storage.slots():
		var slot_name := String(n)
		var now := slot_name == Storage.slot
		rows.append({"text": Storage.slot_label(slot_name) + ("  (playing now)" if now else ""),
			"button": "Playing" if now else "Play", "disabled": now,
			"action": Callable(self, "_play_slot").bind(slot_name),
			"delete": Callable(self, "_confirm_delete_slot").bind(slot_name), "delete_disabled": now})
	return rows


## Asks before a save slot is deleted (0.9.65). Deleting cannot be undone, so the dialog says so.
func _confirm_delete_slot(slot_name: String) -> String:
	var label := Storage.slot_label(slot_name)
	var c := ConfirmationDialog.new()
	c.title = "Delete %s?" % label
	c.dialog_text = "Everything in %s is removed for good, and this cannot be undone. The save you are playing is not touched." % label
	c.ok_button_text = "Delete it"
	c.cancel_button_text = "Keep it"
	c.confirmed.connect(_delete_slot.bind(slot_name))
	c.confirmed.connect(c.queue_free)
	c.canceled.connect(c.queue_free)
	ui.add_child(c)
	c.popup_centered()
	return ""


## Deletes a save slot chosen in File > Save slots, then shows the list again (0.9.65).
func _delete_slot(slot_name: String) -> void:
	var label := Storage.slot_label(slot_name)
	if slot_name == Storage.slot:
		_toast_show("%s is the save you are playing, so it was not deleted." % label, 4.0)
	elif Storage.delete_slot(slot_name):
		_toast_show("%s is deleted." % label, 3.0)
	else:
		_toast_show("Some files of %s could not be removed." % label, 6.0)
	shop_win.show_list("Save slots", Callable(self, "_slot_rows"), "No saves yet.")


## Saves what you are playing into its slot, then loads the slot given. A fresh slot starts from nothing.
func _switch_slot(slot_name: String, fresh: bool) -> void:
	_save_all()
	Storage.switch_to(slot_name)
	if fresh:
		Learner.reset()
		Progress.reset()
		Life.reset()
		Clock.data = {}
	else:
		Learner.load_state()
		Progress.load_state()
		Life.load_state()
	Clock.load_state()
	world.day_hour = Progress.clock_hour     # the played save's own time of day (round 4, E-04): the world clock is not reset on a switch otherwise
	world.player.set_riding(false)
	if world.is_inside():
		world.leave_building()
	world.refresh_gardens()
	_save_all()
	_refresh_status()


## Writes everything you are playing to its slot.
func _save_all() -> void:
	Learner.save()
	Clock.save()
	Progress.save()
	Life.save()


# ---------------------------------------------------------- everyday life

## E: inside a building, use the thing you are standing at (the bed, the
## fridge, a shelf, a machine) or talk to the person who works there, whichever
## is closer. Outside, talk to the nearest person.
func _interact() -> void:
	if _passed_out:
		return
	if not world.is_inside():
		# At a stop with a bus or tram waiting, or riding one: E gets on or off (transit.gd)
		if world.transit != null and (world.transit.is_riding() or not world.transit.boarding_car().is_empty()):
			_toast_show(world.transit.press_e(), 5.0)
			return
		# A vegetable in a community garden close by: E picks it, the same as a click (0.9.45)
		var crop: String = world.nearest_crop(PICK_REACH)
		if crop != "" and world.nearest_npc(1.6) == null:
			_pick_crop(crop)
			return
		# A fountain or a public toilet close by, with nobody close enough to talk to
		var st: Dictionary = world.nearest_street_thing()
		if not st.is_empty() and world.nearest_npc(1.6) == null:
			_use_street_thing(st)
			return
		_talk_nearest()
		return
	var thing: Dictionary = world.nearby_thing(not _shift.is_empty())
	var who = world.inside_npc()
	var who_d: float = _npc_distance(who)
	if not thing.is_empty() and (who_d >= TALK_REACH_INSIDE or world.thing_distance(thing) <= who_d):
		_use_thing(thing)
	elif who_d < TALK_REACH_INSIDE:
		_start_talk(who)
	elif who != null:
		_toast_show("Walk up to %s to talk, or walk up to something you want to use (a sign shows above it when you are close enough)." % who.data.name, 5.0)
	else:
		_toast_show("Walk up to something you want to use: a sign shows above it when you are close enough. Then press E.", 5.0)


## What the character does at a thing: lying in bed, pressing a bench, pedalling
## the bike, running on the treadmill, sitting at a desk, or reaching for a shelf.
## The pose holds until you walk off (see scripts/world/cute_character.gd).
func _show_pose(thing: Dictionary) -> void:
	var action := String(thing.get("action", ""))
	if action == "" and _shift.is_empty():
		return
	var which := "work"
	var lie := 0.0           # the height of the surface you lie on
	var on_thing := false    # move onto the thing (bed, bench, bike) rather than stay at the stand
	match action:
		"sleep":
			which = "sleep"
			lie = 0.55
			on_thing = true
		"exercise":
			match String(thing.get("id", "")):
				"treadmill", "dance":
					which = "run"
					on_thing = true
				"bench":
					which = "bench"
					lie = 0.5
					on_thing = true
				"bike":
					which = "bike"
					on_thing = true
				_:
					which = "curl"
		"classroom", "test", "character", "haircut":
			which = "sit"
			on_thing = true
		"review":
			which = "read"
			on_thing = true
	# A bed has its own sequence: pull the covers back, get in, pull them up, rest (0.9.40)
	if which == "sleep" and thing.has("cover"):
		_bed_routine(thing)
		return
	var player: Node3D = world.player
	var at := Vector3.ZERO
	var turn := 0.0
	if on_thing:
		var pos: Vector3 = thing.get("pos", Vector3.ZERO)
		var stand: Vector3 = thing.get("stand", pos)
		at = player.to_local(pos)
		at.y = lie
		# The head of a sleeper points to the far side of the bed; anyone else faces
		# the person standing where you stood.
		var dir := stand - pos
		if which == "sleep" or which == "bench":
			dir = pos - stand
		if thing.has("head"):
			dir = thing["head"] as Vector3       # a bed: the sleeper lies along its length, head at the pillow
		dir.y = 0.0
		var local := player.global_basis.inverse() * dir
		if which == "sleep" or which == "bench":
			turn = atan2(local.x, local.z)
		else:
			turn = atan2(-local.x, -local.z)
	world.player.character.play_pose(which, at, turn)
	# A bed or a bench is used for a while, then the character gets up on their own
	if which == "sleep" or which == "bench":
		_get_up_later(which, BED_SECONDS if which == "sleep" else BENCH_SECONDS)


## The bed sequence (0.9.40). You stand at the side of the bed and reach over to pull the covers
## back; you lie down on the mattress; the covers come up over you; a Zzz label floats above you
## while you rest; then the covers go back and you get up. Each step waits for the one before, and
## the sequence stops at once if you walk away (its serial number changes, or the pose is cleared).
func _bed_routine(thing: Dictionary) -> void:
	_pose_serial += 1
	var mine := _pose_serial
	var ch = world.player.character          # the character (its pose methods are not on Node3D)
	var player: Node3D = world.player
	var cover: MeshInstance3D = thing.get("cover") as MeshInstance3D
	var rest: Vector3 = thing.get("cover_rest", Vector3.ZERO)
	var folded := rest + Vector3(0.0, 0.04, 1.2)     # the covers pulled back, lying at the foot of the bed
	var over := Vector3(rest.x, 0.98, rest.z)         # the covers drawn up over a sleeper
	var pos: Vector3 = thing.get("pos", Vector3.ZERO)
	var stand: Vector3 = thing.get("stand", pos)
	var head: Vector3 = thing.get("head", Vector3(0, 0, -1))
	# Where the character stands to pull the covers, facing the bed; and where the sleeper lies
	var side_dir := stand - pos      # from the bed to the stand: the character faces back at the bed
	side_dir.y = 0.0
	var side_turn := atan2(-(player.global_basis.inverse() * side_dir).x, -(player.global_basis.inverse() * side_dir).z)
	var side_at: Vector3 = player.to_local(stand)
	side_at.y = 0.0
	var lie_dir: Vector3 = head
	lie_dir.y = 0.0
	var lie_local := player.global_basis.inverse() * lie_dir
	var lie_turn := atan2(lie_local.x, lie_local.z)
	var lie_at: Vector3 = player.to_local(pos)
	lie_at.y = 0.7                                    # the mattress top, see cute_character.gd
	# 1. Stand at the side and pull the covers back
	ch.play_pose("tuck", side_at, side_turn)
	if cover != null and is_instance_valid(cover):
		create_tween().tween_property(cover, "position", folded, 1.1)
	await get_tree().create_timer(1.3, false).timeout     # false: a pause stops the sequence (0.9.75)
	if not _bed_alive(mine):
		_bed_end(cover, folded)
		return
	# 2. Get in: lie down on the mattress, and draw the covers up over you
	ch.play_pose("sleep", lie_at, lie_turn)
	await get_tree().create_timer(0.9, false).timeout
	if not _bed_alive(mine):
		_bed_end(cover, folded)
		return
	if cover != null and is_instance_valid(cover):
		create_tween().tween_property(cover, "position", over, 1.0)
	await get_tree().create_timer(1.1, false).timeout
	if not _bed_alive(mine):
		_bed_end(cover, folded)
		return
	# 3. Rest, with a Zzz label floating above
	_show_zzz(ch)
	await get_tree().create_timer(BED_SECONDS, false).timeout
	if not _bed_alive(mine):
		_bed_end(cover, folded)
		return
	# 4. Wake: the Zzz goes, the covers come back, and you get up
	_clear_zzz()
	if cover != null and is_instance_valid(cover):
		create_tween().tween_property(cover, "position", folded, 0.9)
	await get_tree().create_timer(1.0, false).timeout
	if _bed_alive(mine):
		world.player.character.stop_pose()
	_bed_end(cover, folded)


## True while the bed sequence `mine` is still the one on screen.
func _bed_alive(mine: int) -> bool:
	if mine != _pose_serial or world == null or world.player == null:
		return false
	var pose: String = world.player.character.pose
	return pose == "tuck" or pose == "sleep"


## Tidies up after the bed sequence: no Zzz label, and the covers lie back at the foot. The covers have no type here: they
## are gone when you left the room in your sleep, and Godot refuses a freed object for a typed argument.
func _bed_end(cover, folded: Vector3) -> void:
	_clear_zzz()
	if cover != null and is_instance_valid(cover):
		cover.position = folded


var _zzz: Label3D = null        # the Zzz label above a sleeper (0.9.40)


func _show_zzz(ch: Node) -> void:
	_clear_zzz()
	_zzz = Label3D.new()
	_zzz.text = "Z z z"
	_zzz.font_size = 56
	_zzz.outline_size = 12
	_zzz.modulate = Color(0.3, 0.42, 0.85)
	_zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zzz.position = Vector3(0.0, 1.1, 0.0)
	ch.add_child(_zzz)
	# It floats gently up and down while you sleep
	var tw := _zzz.create_tween().set_loops()
	tw.tween_property(_zzz, "position:y", 1.3, 1.2)
	tw.tween_property(_zzz, "position:y", 1.1, 1.2)


func _clear_zzz() -> void:
	if _zzz != null and is_instance_valid(_zzz):
		_zzz.queue_free()
	_zzz = null


## How long a sleep in bed lasts on screen, and a set of bench presses, before you get up.
const BED_SECONDS := 9.0
const BENCH_SECONDS := 10.0
var _pose_serial := 0           # counts the timed poses: an old timer does nothing once a newer pose has begun


## Gets up from the bed or bench after `secs`, unless you have already left it or started another pose.
func _get_up_later(which: String, secs: float) -> void:
	_pose_serial += 1
	var mine := _pose_serial
	await get_tree().create_timer(secs, false).timeout
	if mine != _pose_serial or world == null or world.player == null:
		return
	if world.player.character.pose != which:
		return
	world.player.character.stop_pose()


## Uses a thing in a room (see scripts/world/interior.gd).
func _use_thing(thing: Dictionary) -> void:
	world.player.cancel_target()
	_show_pose(thing)
	if not _shift.is_empty():
		_shift_try(thing)
		return
	var id := String(thing.get("id", ""))
	match String(thing.get("action", "")):
		"take":
			_take(thing)
		"machine":
			_open_shop("ticket")
		"sleep":
			_toast_show(Life.sleep(), 5.0)
			world.refresh_gardens()   # the garden grows back overnight (0.9.44)
		"fridge":
			_open_fridge()
		"shower":
			_toast_show(Life.shower(), 5.0)
		"wardrobe":
			_open_wardrobe()
		"exercise":
			_toast_show(Life.exercise("dance" if id == "dance" else "gym", id), 5.0)
		"classroom":
			classroom.start()
		"review":
			review.start(false)
		"test":
			placement.start(true)
		"character":
			character_win.start()
		"haircut":
			haircut_win.start()
		"train":
			_open_train()
		"toilet":
			Sfx.play("flush", 0.9)
			_toast_show(Life.use_toilet(), 4.0)
		"hospital":
			_toast_show(Life.treat_at_desk(), 8.0)
		"fountain":
			Progress.note("care")
			_toast_show(Life.drink_fountain(), 4.0)
		"info":
			_toast_show("%s · %s" % [String(thing.get("sv", "")), String(thing.get("en", ""))], 5.0)


## The tunnelbana's timetable in the station you are in: each stop you can ride to, its line, and the fare.
func _open_train() -> void:
	if world.inside_metro() < 0:
		return
	shop_win.show_list("Tunnelbana · Metro", Callable(self, "_train_rows"), "No trains from here.")


func _train_rows() -> Array:
	var rows: Array = []
	var here: int = world.inside_metro()
	if here < 0:
		return rows
	for d in MetroScript.destinations(here):
		var to := int(d["index"])
		var line: Dictionary = d["line"]
		var stop: Dictionary = MetroScript.STATIONS[to]
		rows.append({"text": "%s %d → %s (%s)" % [String(line["name"]), int(line["no"]), String(stop["name"]), String(stop["en"])],
			"button": "Åk · %d kr" % MetroScript.FARE, "disabled": Life.kronor < MetroScript.FARE,
			"action": Callable(self, "_ride_metro").bind(to)})
	return rows


## Rides the train to the chosen station: pays the fare, then the platform there. Returns the toast text.
func _ride_metro(to: int) -> String:
	if world.inside_metro() < 0:
		return ""
	if not Life.pay_fare(MetroScript.FARE):
		return "A ride costs %d kr, and you do not have that much." % MetroScript.FARE
	Progress.note("ride")
	world.metro_go(to)
	var stop: Dictionary = MetroScript.STATIONS[to]
	# Over the train's own speaker: a megaphone, and quieter than the talk
	Voice.speak("%s." % String(stop["name"]), -1.0, {"gender": "f", "pitch": 1.0}, {"megaphone": true, "gain": 0.4})
	return "Paid %d kr. You are at %s (%s). Walk to the exit when you are ready." % [MetroScript.FARE,
		String(stop["name"]), String(stop["en"])]


## Takes a product from a shelf: it goes into your basket. You pay the person
## at the till (talk to them).
func _take(thing: Dictionary) -> void:
	var p: Dictionary = thing.get("product", {})
	if p.is_empty():
		return
	var problem := Life.basket_add(p)
	if problem != "":
		_toast_show(problem, 4.0)
		return
	Sfx.play("click", 0.6)
	var who = world.inside_npc()
	var pay: String = ""
	if who != null:
		pay = " Talk to %s to pay." % who.data.name
	_toast_show("%s (%s) is in your basket: %s, %d kr.%s" % [p.get("name", ""), p.get("name_en", ""),
		TextUtil.count(Life.basket.size(), "thing", "things"), Life.basket_total(), pay], 4.5)


# ----------------------------------------------------------------- shifts
# A shift is real work in Swedish: the person you work for tells you what to
# do ("Torka av bordet vid fönstret."), and you go to the right place and
# press E. Not sure? Walk up to them and press E: they say it again, slowly,
# and you see what it means.

## Starts a shift in the room you are in.
func _start_shift(service: String) -> void:
	if not _shift.is_empty():
		_toast_show("You are already on a shift.", 4.0)
		return
	if not world.is_inside():
		return
	var problem := Life.shift_problem(service)
	if problem != "":
		_toast_show(problem, 5.0)
		return
	var jobs: Array = world.inside_jobs().duplicate()
	if jobs.is_empty():
		_toast_show("There is nothing to do here right now.", 4.0)
		return
	jobs.shuffle()
	if jobs.size() > SHIFT_JOBS:
		jobs.resize(SHIFT_JOBS)
	_shift = {"service": service, "jobs": jobs, "i": 0, "first_try": 0, "missed": false, "show_en": false}
	var who = world.inside_npc()
	var boss: String = "them"
	if who != null:
		boss = String(who.data.name)
	_toast_show("Your shift starts: %d jobs. Listen to what %s says, go to the right place and press E. Not sure what it means? Walk up to %s and press E to hear it again." % [jobs.size(), boss, boss], 9.0)
	_say_job(false)


## The job you are on now.
func _shift_job() -> Dictionary:
	var jobs: Array = _shift.get("jobs", [])
	var i: int = int(_shift.get("i", 0))
	if i < 0 or i >= jobs.size():
		return {}
	return jobs[i]


## The person says the job. With `again` they say it slowly and you see what it means.
func _say_job(again: bool) -> void:
	var job: Dictionary = _shift_job()
	if job.is_empty():
		return
	var sv: String = String(job.get("sv", ""))
	var who = world.inside_npc()
	var rate: float = float(Settings.get_value("voice_rate"))
	if again:
		_shift["show_en"] = true
		rate = maxf(0.5, rate - 0.2)
		_toast_show("«%s»\n= %s" % [sv, String(job.get("en", ""))], 6.0)
	if who != null:
		Voice.speak(sv, rate, who.voice())
	else:
		Voice.speak(sv, rate)
	_hint.text = _inside_hint()


## You pressed E at a thing while on a shift: was it the right place?
func _shift_try(thing: Dictionary) -> void:
	var job: Dictionary = _shift_job()
	var jobs: Array = _shift.get("jobs", [])
	var who = world.inside_npc()
	if String(thing.get("id", "")) == String(job.get("target", "")):
		Sfx.play("correct")
		if bool(_shift.get("missed", false)):
			Progress.add_xp("attempt")
		else:
			_shift["first_try"] = int(_shift.get("first_try", 0)) + 1
			Progress.add_xp("correct")
		_shift["i"] = int(_shift.get("i", 0)) + 1
		_shift["missed"] = false
		_shift["show_en"] = false
		if int(_shift["i"]) >= jobs.size():
			_end_shift(false)
		else:
			_toast_show("Bra! (Good!) Job %d of %d is done. Listen for the next one." % [int(_shift["i"]), jobs.size()], 3.0)
			_say_job(false)
		return
	Sfx.play("wrong")
	_shift["missed"] = true
	_shift["show_en"] = true
	var sv: String = String(job.get("sv", ""))
	var rate: float = maxf(0.5, float(Settings.get_value("voice_rate")) - 0.15)
	if who != null:
		Voice.speak("Nej, inte där. " + sv, rate, who.voice())
	_toast_show("«Nej, inte där.» (No, not there.)\n«%s» = %s" % [sv, String(job.get("en", ""))], 6.0)
	_hint.text = _inside_hint()


## The shift is over (all jobs done, or you walked out): you are paid for what you did.
func _end_shift(left_early: bool) -> void:
	var jobs: Array = _shift.get("jobs", [])
	var done: int = int(_shift.get("i", 0))
	var service: String = String(_shift.get("service", ""))
	var first: int = int(_shift.get("first_try", 0))
	_shift = {}
	world.hide_prompt()
	var pay: String = "Nothing was paid."
	if done > 0:
		pay = Life.finish_shift(service, done, jobs.size(), first)
	if done > 0 and not left_early:
		Progress.note("shift")
	if left_early:
		_toast_show("You left the shift early. " + pay, 7.0)
		return
	var who = world.inside_npc()
	if who != null:
		Voice.speak("Tack för hjälpen! Bra jobbat!", float(Settings.get_value("voice_rate")), who.voice())
	_toast_show("«Tack för hjälpen! Bra jobbat!» (Thanks for the help! Well done!)\n" + pay, 8.0)


## You agreed on a shift with the person in the shop: it starts when the talk has closed.
func _on_shop_work(service: String) -> void:
	_start_shift(service)


## The prompt at the bottom of the screen while you are inside a building. It
## also places the "press E" sign above the thing you are standing at.
func _inside_hint() -> String:
	var working: bool = not _shift.is_empty()
	var thing: Dictionary = world.nearby_thing(working)
	var who = world.inside_npc()
	var who_d: float = _npc_distance(who)
	var who_near: bool = who_d < TALK_REACH_INSIDE
	var who_name: String = "them"
	if who != null:
		who_name = String(who.data.name)
	if not thing.is_empty() and who_near and who_d < world.thing_distance(thing):
		thing = {}
	var lines: PackedStringArray = PackedStringArray()
	if working:
		var job: Dictionary = _shift_job()
		var jobs: Array = _shift.get("jobs", [])
		var said: String = "Job %d of %d:  «%s»" % [int(_shift.get("i", 0)) + 1, jobs.size(), String(job.get("sv", ""))]
		if bool(_shift.get("show_en", false)):
			said += "  = " + String(job.get("en", ""))
		lines.append(said)
	if not thing.is_empty():
		if working:
			world.show_prompt(thing, "E · Jobba här")
			lines.append("Press E to do the job here (jobba här = work here).")
		else:
			world.show_prompt(thing, "E · " + String(thing.get("sv", "")))
			lines.append("Press E: %s (%s)." % [String(thing.get("sv", "")), String(thing.get("en", ""))])
	else:
		world.hide_prompt()
		if who_near and working:
			lines.append("Press E to hear %s say it again, slowly." % who_name)
		elif who_near:
			lines.append("Press E to talk to %s (%s)." % [who_name, String(who.data.role)])
		elif working:
			lines.append("Go to the right place and press E. Walk up to %s to hear it again. Leaving the building ends the shift." % who_name)
		elif world.exit_near():
			pass
		elif who != null:
			lines.append("%s works here: walk up and press E (or click) to talk. Things you can use show a sign when you are close." % who_name)
		else:
			lines.append("Walk up to something to use it: a sign shows above it when you are close. Then press E, or click it.")
	if not working and not Life.basket.is_empty():
		var till: String = ""
		if who != null:
			till = ": talk to " + who_name
		lines.append("Basket: %s, %d kr. Pay at the till%s." % [TextUtil.count(Life.basket.size(), "thing", "things"), Life.basket_total(), till])
	if world.exit_near():
		lines.append("Press F to go out.")
	return "\n".join(lines)


func _open_shop(category: String) -> void:
	var heads := {"food": "Mataffär · Food shop", "cafe": "Kafé · Café",
		"clothes": "Kläder · Clothes", "furniture": "Möbler · Furniture", "bike": "Cykelaffär · Bicycle shop",
		"ticket": "Biljettautomat · Ticket machine"}
	world.player.cancel_target()
	shop_win.show_list(String(heads.get(category, "Butik · Shop")), Callable(self, "_shop_rows").bind(category))


func _shop_rows(category: String) -> Array:
	var rows: Array = []
	for item in Life.catalog(category):
		var id := String(item.get("id", ""))
		var text := "%s (%s) · %d kr" % [item.get("name", id), item.get("name_en", ""), int(item.get("price", 0))]
		var button := "Buy"
		var owned := false
		match category:
			"food":
				text += "  · at home: %d%s" % [int(Life.stock.get(id, 0)), _effects_text(item)]
			"cafe":
				button = "Order"
				text += _effects_text(item)
			"clothes":
				owned = Life.owned_clothes.has(id)
			"furniture":
				owned = Life.owned_furniture.has(id)
			"bike":
				owned = Life.bike
			"ticket":
				text += "\nYou carry %s · Du har %d biljett%s" % [TextUtil.count(Life.tickets, "ticket", "tickets"), Life.tickets, "" if Life.tickets == 1 else "er"]
		if owned:
			button = "Owned"
		rows.append({"text": text, "button": button, "disabled": owned, "action": Life.buy.bind(category, id)})
	return rows


## A stall at the bridge corners (city.gd _market_stall). The farmers' stall sells fruit by the kilo; the swap meet sells
## clothes and buys back the ones you do not wear, at half their price.
func _open_market(kind: String) -> void:
	world.player.cancel_target()
	var heading := "Torghandel · Farmers' stall" if kind == "farm" else "Loppis · Swap meet"
	shop_win.show_list(heading, Callable(self, "_market_rows").bind(kind))


func _market_rows(kind: String) -> Array:
	var rows: Array = []
	if kind == "farm":
		for item in Life.catalog("food"):
			if String(item.get("section", "")) != "frukt":
				continue
			var id := String(item.get("id", ""))
			var text := "%s · %s · %d kr  · at home: %d" % [item.get("name", id), item.get("name_en", ""),
				int(item.get("price", 0)), int(Life.stock.get(id, 0))]
			rows.append({"text": text, "button": "Buy", "action": Life.buy.bind("food", id)})
		# What you carry from the garden or bought here: the stall buys one back for half its price
		for sid in Life.stock.keys():
			var item: Dictionary = Life.farm_item(String(sid))
			var count := int(Life.stock.get(sid, 0))
			if not item.is_empty() and count > 0:
				var back := maxi(1, int(item.get("price", 0)) / 2)
				var text := "%s · you have %d · sell one for %d kr" % [item.get("name", sid), count, back]
				rows.append({"text": text, "button": "Sell", "action": Life.sell_produce.bind(String(sid))})
		return rows
	for item in Life.catalog("clothes"):
		var id := String(item.get("id", ""))
		var price := int(item.get("price", 0))
		if Life.owned_clothes.has(id):
			if Life.worn.values().has(id):
				rows.append({"text": "%s (%s) · you are wearing it" % [item.get("name", id), item.get("name_en", "")],
					"button": "Worn", "disabled": true, "action": Callable()})
			else:
				var text := "%s (%s) · you can sell it for %d kr" % [item.get("name", id), item.get("name_en", ""), price / 2]
				rows.append({"text": text, "button": "Sell", "action": Life.sell_clothes.bind(id)})
		else:
			var text := "%s (%s) · %d kr" % [item.get("name", id), item.get("name_en", ""), price]
			rows.append({"text": text, "button": "Buy", "action": Life.buy.bind("clothes", id)})
	return rows


func _effects_text(item: Dictionary) -> String:
	var parts := PackedStringArray()
	if int(item.get("hunger", 0)) > 0:
		parts.append("food +%d" % int(item.get("hunger", 0)))
	if int(item.get("thirst", 0)) > 0:
		parts.append("drink +%d" % int(item.get("thirst", 0)))
	if int(item.get("energy", 0)) > 0:
		parts.append("energy +%d" % int(item.get("energy", 0)))
	var h := int(item.get("health", 0))
	if h != 0:
		parts.append("health %+d" % h)
	return "  (" + ", ".join(parts) + ")" if parts.size() > 0 else ""


func _open_fridge() -> void:
	world.player.cancel_target()
	shop_win.show_list("Kylskåp · Fridge", Callable(self, "_fridge_rows"),
		"Your fridge is empty. Buy food in a grocery store (mataffär), or medicine at the pharmacy (apotek): it is put in here.")


func _fridge_rows() -> Array:
	var rows: Array = []
	for id in Life.stock.keys():
		var item: Dictionary = Life.find_food(String(id))   # shop food, or garden produce
		var eat := int(item.get("hunger", 0)) >= int(item.get("thirst", 0))
		var button := "Eat" if eat else "Drink"
		if int(item.get("hunger", 0)) == 0 and int(item.get("thirst", 0)) == 0:
			button = "Use"                                   # medicine and toiletries (0.9.38)
		rows.append({"text": "%s (%s) · you have %d%s" % [item.get("name", id), item.get("name_en", ""), int(Life.stock[id]), _effects_text(item)],
			"button": button, "action": Life.eat_from_stock.bind(String(id))})
	return rows


## I: the inventory. Food and drink you carry, and the clothes you own. Clothes are worn in four
## places (shirt, trousers, shoes and a hat), and the body shows the shirt, trousers and shoes.
## The inventory: a bag of slots with a picture of each thing, and your character to turn (inventory_window.gd).
func _open_inventory() -> void:
	world.player.cancel_target()
	inventory_win.start()


func _open_wardrobe() -> void:
	world.player.cancel_target()
	shop_win.show_list("Garderob · Wardrobe", Callable(self, "_wardrobe_rows"),
		"Your wardrobe is empty. Buy clothes in a clothes shop (Second hand), then put them on here.")


func _wardrobe_rows() -> Array:
	var rows: Array = []
	var clothes: Array = Life.catalog("clothes")
	for id in Life.owned_clothes:
		var item := _item_in(clothes, String(id))
		var slot := String(item.get("slot", "shirt"))
		var worn := String(Life.worn.get(slot, "")) == String(id)
		rows.append({"text": "%s (%s)" % [item.get("name", id), item.get("name_en", "")],
			"button": "Wearing" if worn else "Wear", "disabled": worn, "action": Life.wear.bind(String(id))})
	return rows


func _item_in(list: Array, id: String) -> Dictionary:
	for it in list:
		if it is Dictionary and String(it.get("id", "")) == id:
			return it
	return {}


## B: get on or off the bicycle (outside only, and only once you own one).
func _toggle_bike() -> void:
	if world.transit != null and world.transit.is_riding():
		_toast_show("Get off the bus or tram first (press E at a stop).", 3.0)
		return
	if not Life.bike:
		_toast_show("You do not have a bicycle yet. The bicycle shop (cykelaffär) sells them.", 5.0)
		return
	if world.is_inside():
		_toast_show("Leave the building first, then press B.", 3.0)
		return
	var on: bool = not world.player.riding
	world.player.set_riding(on)
	_toast_show("You get on your bicycle. Press B to get off." if on else "You get off your bicycle.", 3.0)


## Warns once when hunger or thirst gets low (the warning resets when they recover).
func _check_needs() -> void:
	if _ui_blocking():
		return
	if Life.hunger < 15.0 and not _warned_hunger:
		_warned_hunger = true
		_toast_show("You are very hungry. Eat at a café or shop, or from your bag (I) or your fridge at home.", 6.0)
	elif Life.hunger > 35.0:
		_warned_hunger = false
	if Life.thirst < 15.0 and not _warned_thirst:
		_warned_thirst = true
		_toast_show("You are very thirsty. Drink at a café or shop, or from your fridge at home.", 6.0)
	elif Life.thirst > 35.0:
		_warned_thirst = false
	if (Life.hunger <= 0.0 or Life.thirst <= 0.0) and not _warned_empty:
		_warned_empty = true
		_toast_show("You are collapsing from hunger or thirst. Eat or drink now, or an ambulance takes you to hospital.", 7.0)
	elif Life.hunger > 15.0 and Life.thirst > 15.0:
		_warned_empty = false
	if Life.toilet < 15.0 and not _warned_toilet:
		_warned_toilet = true
		_toast_show("You urgently need the toilet. Find a public toilet (WC) on a pavement, or go home.", 6.0)
	elif Life.toilet > 35.0:
		_warned_toilet = false
	if Life.energy < 10.0 and not _warned_energy:
		_warned_energy = true
		_toast_show("You are very tired. Sleep at home soon, or you will fall asleep on the street.", 6.0)
	elif Life.energy > 35.0:
		_warned_energy = false


## The three emergencies (see life.gd, _emergency). Hunger or thirst empty for too long sends you
## to hospital; the toilet empty for too long is an accident; energy empty for too long means you
## fall asleep on the street. An event waits until nothing else is on screen, and nothing is reset
## until it is handled, so it is not lost while a panel is open.
func _on_emergency(ev: String) -> void:
	if _passed_out or _ui_blocking() or (world.transit != null and world.transit.is_riding()):
		return
	match ev:
		"hospital":
			if world.is_inside():
				world.leave_building()
			if world.player.riding:
				world.player.set_riding(false)
			world.player.cancel_target()
			world.player.global_position = world.hospital_front()
			_toast_show(Life.treat_hospital(), 9.0)
		"accident":
			_toast_show(Life.accident(), 7.0)
		"passout":
			if world.is_inside() or world.player.riding:
				return      # on the street only: indoors, you go to bed at home instead
			_start_passout()


## Falling asleep on the street: you lie down where you stand and cannot walk for a few seconds.
func _start_passout() -> void:
	_passed_out = true
	world.player.cancel_target()
	world.player.character.play_pose("sleep", Vector3.ZERO, 0.0)
	var secs: float = Life.passout_seconds()
	_toast_show("Your energy ran out and you fell asleep on the street. Wait while you sleep.", secs)
	await get_tree().create_timer(secs, false).timeout
	world.player.character.stop_pose()
	_passed_out = false
	_toast_show(Life.wake_up(), 6.0)


## E at a fountain or a public toilet (see world.gd, _build_street_things).
func _use_street_thing(st: Dictionary) -> void:
	world.player.cancel_target()
	match String(st.get("action", "")):
		"fountain":
			Progress.note("care")
			_toast_show(Life.drink_fountain(), 4.0)
		"toilet":
			Progress.note("care")
			Sfx.play("flush", 0.9)
			_toast_show(Life.use_toilet(), 4.0)
		"square":
			Progress.note("care")
			_toast_show(Life.visit_square(String(st.get("id", ""))), 6.0)
		"kiosk":
			_toast_show(Life.buy("cafe", String(st.get("id", ""))), 4.0)
		"market":
			_open_market(String(st.get("id", "")))
		"find":
			var fid := String(st.get("id", ""))
			_toast_show(Life.collect_find(fid), 7.0)
			world.remove_find(fid)
		"fish":
			_open_fishing()
		"race":
			_race_press()


## The harbour fishing window (0.9.76). It is made the first time it is opened, so a fault in it cannot stop the game
## from starting. It counts as a window, so the walking keys stop while it is open.
func _open_fishing() -> void:
	if _fishing_win == null:
		var fishing_script = load("res://scripts/ui/fishing_window.gd")
		_fishing_win = fishing_script.new()
		_fishing_win.name = "FishingWindow"
		_fishing_win.setup(world)
		_fishing_win.message.connect(_toast_show)
		add_child(_fishing_win)
		_windows.append(_fishing_win)
	_fishing_win.open_window()


## E at the race start (0.9.76): starts the weekly race, or stops it with no penalty. The runner is made the first
## time it is used (scripts/ui/race_runner.gd).
func _race_press() -> void:
	if _race_runner == null:
		var runner_script = load("res://scripts/ui/race_runner.gd")
		_race_runner = runner_script.new()
		_race_runner.name = "RaceRunner"
		_race_runner.setup(world)
		_race_runner.message.connect(_toast_show)
		add_child(_race_runner)
	_race_runner.press()


func _apply_text_size() -> void:
	_apply_theme(int(Settings.get_value("text_size")))


## The UI lives under a CanvasLayer, which does not pass themes down from the
## window, so the theme is set on the UI root as well as the window.
func _apply_theme(font_size: int) -> void:
	theme = UiTheme.build(font_size)
	get_tree().root.theme = theme
	if ui:
		ui.theme = theme
	for w in _windows:
		w.theme = theme
	if _loading:
		_loading.theme = theme


func _quit() -> void:
	Learner.save()
	Clock.save()
	Progress.save()
	Settings.save()
	Life.save()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Learner.save()
		Progress.save()
		Life.save()


func _setup_input() -> void:
	var actions := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"turn_left": [KEY_A, KEY_LEFT], "turn_right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "jump": [KEY_SPACE],
	}
	for action in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in actions[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
