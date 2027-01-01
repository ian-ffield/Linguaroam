# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The conversation panel: a character speaks, shows pictures of what they are
## talking about, and you answer by speaking (or typing).
##
## Order of a turn (output first, then correction):
##   1. The character's line is spoken and shown. New words are highlighted;
##      point at one to see its meaning.
##   2. You try to answer first, even if unsure.
##   3. Gentle feedback right away. If it was wrong, you hear the correct
##      version and can try again or "Repeat after me".
##   4. The character answers you, and the friendship grows.
##
## Every talk runs through the talk engine (core/dialogue.gd), so it works like
## a real conversation. One thing you say can do several things ("Jag heter
## Ian. Kan jag köpa en biljett?"): each part is answered. You can order, ask a
## price, ask for work, ask them to repeat or slow down, chat, and say goodbye
## at any time, also while their own line is waiting for an answer. If you go
## on to something else, they follow you: their line is dropped, with no penalty.
extends PanelContainer
const Fonts := preload("res://scripts/core/fonts.gd")

signal closed
signal test_requested
signal classroom_requested
signal work_requested(service: String)   # you agreed on a shift here (the main game runs it)

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const LessonPicker := preload("res://scripts/core/lesson_picker.gd")
const AnswerChecker := preload("res://scripts/core/answer_checker.gd")
const TextUtil := preload("res://scripts/core/text_util.gd")
## What a grammar drill practises (0.9.81). Shown after a miss, so the learner sees the form being practised;
## a drill is judged word by word, so this is where the form is named.
const DRILL_GOALS := {
	"grammar_word_order": "Practice goal: word order. In a question or a main sentence, the verb comes second.",
	"grammar_gender": "Practice goal: en and ett. Learn each noun with its article."
}
const Dialogue := preload("res://scripts/core/dialogue.gd")
const Cal := preload("res://scripts/core/calendar.gd")
const LocalModel := preload("res://scripts/core/local_model.gd")
const Tutor := preload("res://scripts/core/tutor.gd")
const ContextReply := preload("res://scripts/core/context_reply.gd")
const Cefr := preload("res://scripts/core/cefr.gd")

const SPECIAL_CHARS := {"sv": ["å", "ä", "ö", "Å", "Ä", "Ö"]}

var npc: Dictionary = {}
var npc_node: Node3D
var ex: Dictionary = {}
var new_words: Array = []
var used_help := false
var attempts := 0
var _unclear_said := 0            # unclear replies to the line on screen (QA cycle 6): the second one moves on
var solved := false
var shadow_mode := false
var turns_this_visit := 0
var _visit_used: Array = []       # ids of the lines said in this talk: none is offered twice
# Stop repeats (0.9.85): the lines the last few talks opened with, across talks in this session. A new talk does not
# open with one of these again while another line fits, so "Bra?" does not start every talk.
var _recent_firsts: Array = []
const RECENT_FIRSTS := 3
var _visit_lemmas: Array = []     # words of the NPC's lines said in this talk: a question is not asked twice
var _talk_new_ids: Array = []     # new words already introduced in this talk: a repeat is not new again (QA cycle 7)
var _talk_budget_ids: Array = []  # QA cycle 8: words the picker counted as new in this talk (line and reply)
var _talk_start_known: int = 0    # QA cycle 8: known words when this talk started (fixed for the whole talk)
var _talk_max_new: int = 0        # QA cycle 9: new-word budget when this talk started (fixed for the whole talk)
var _exhausted := false           # nothing more fits this talk, so New topic is not offered (QA cycle 4)
var _goodbye_said := false        # the line on screen is a goodbye ("closing"): the talk ends after it (QA cycle 5)
var model := ""            # the example answer, with {me} filled in

const GOOD_BG := Color("#E3F1E4")
const GOOD_FG := "#14501A"
const WARN_BG := Color("#FFF0DC")
const WARN_FG := "#6B3500"
const INFO_BG := Color("#E8EEF8")

var _title: Label
var _friend: Label
var _pictures: HFlowContainer
var _npc_text: RichTextLabel
var _scroll: ScrollContainer = null   # the scrolling part of the talk; kept at the newest line
var _english: Label
var _word_info: Label
var _tip: PanelContainer
var _tip_label: Label
var _task: Label
var _speed: HSlider
var _speed_label: Label
var _english_btn: Button
var _speak_btn: Button
var _typed: LineEdit
var _check_btn: Button
var _idk_btn: Button
var _feedback: RichTextLabel
var _feedback_box: PanelContainer
var _hear_btn: Button
var _repeat_btn: Button
var _next_btn: Button
var _reply_row: HFlowContainer
var _after_row: HFlowContainer
var _right_btn: Button
var _leave_btn2: Button
var _copy_btn: Button               # "Copy talk": puts the talk on the clipboard (0.9.80)
var _copy_flash := 0                # counts the copy presses, so an old "Copied!" does not hide a new one
var _last_answer := ""
var _chat_box: VBoxContainer
var _ideas_btn: Button             # "Show ideas" / "Hide ideas" (0.9.48: the ideas are hidden until asked for)
var _ideas_on := false             # the ideas list is open; it closes again as soon as you start typing
var _in_chat := false
var _st: Dictionary = {}           # the state of the talk (see core/dialogue.gd, new_state)
var _service: String = ""          # what the person's workplace offers ("cafe", "ticket", ...), or ""
var _at_work: bool = false         # you are inside their workplace, so they can serve you
var _place: String = ""            # the building the person belongs to (for "Var ligger ...?")
var _room: String = ""             # the room inside it ("bakery" or ""), for "Var är kassan?" (0.9.71)
var _hour: float = 12.0            # the time of day in the town
var _busy: bool = false            # you are in the middle of a shift
var _products: Array = []          # what they sell (Life.products_for_service)
var _all_products: Array = []      # everything that is sold anywhere
var _glossary: Dictionary = {}     # Swedish word form (å ä ö folded) -> English
var _line_sv: String = ""          # the NPC line on screen, Swedish and English (its word tips show the sentence, 0.9.95)
var _line_en: String = ""
var _tip_en: Array = []            # the English of each sentence a word tip may show, by the tip's id (0.9.95)
var _en_sv: Dictionary = {}        # English word -> Swedish
var _work_after_close: bool = false   # a shift was agreed on: it starts when the talk closes
var _history: Array = []           # the talk so far, for the optional local model
var _llm: HTTPRequest = null       # the optional local language model (off unless Settings.llm_url is set)
var _llm_pending: Dictionary = {}
var _health: HTTPRequest = null   # asks the bundled server whether it is ready (0.9.87)
var _model_ready := false
var _health_tries := 0


func _ready() -> void:
	visible = false
	# A panel on the right half of the screen; the person you're talking to
	# is framed on the left half by the conversation camera.
	anchor_left = 0.5
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_top = 40             # below the menu bar
	offset_bottom = -36         # above the status bar
	offset_left = 0
	offset_right = -8
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	Voice.transcription_ready.connect(_on_transcription)
	_llm = HTTPRequest.new()
	_llm.timeout = 30.0
	add_child(_llm)
	_llm.request_completed.connect(_on_model_reply)
	_health = HTTPRequest.new()
	_health.timeout = 5.0
	add_child(_health)
	_health.request_completed.connect(_on_health)
	_begin_model()


func _build() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	_title = Label.new()
	_title.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The title wraps onto a second line when it is long, instead of being cut ("Loves baking a…"). It still
	# keeps to the header's width, so the buttons stay on screen.
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(60, 0)
	header.add_child(_title)
	_friend = Label.new()
	_friend.tooltip_text = "Friendship grows each time you talk. Some conversations only happen with friends."
	_friend.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_child(_friend)
	_copy_btn = _button("Copy talk", "Copy this talk to the clipboard, so you can paste it into another app.", _copy_talk)
	header.add_child(_copy_btn)
	header.add_child(_button("Leave (Esc)", "Say goodbye and walk away. Everything is saved.", _close))
	root.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_scroll = scroll
	# The reply box, buttons and feedback sit below the scroll area, so they are always in view
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	root.add_child(footer)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 8)
	scroll.add_child(center)

	_pictures = HFlowContainer.new()
	_pictures.tooltip_text = "Pictures of what is being talked about. They help you guess new words."
	center.add_child(_pictures)

	_npc_text = RichTextLabel.new()
	_npc_text.bbcode_enabled = true
	_npc_text.fit_content = true
	_npc_text.scroll_active = false
	_npc_text.add_theme_font_size_override("normal_font_size", 28)
	_npc_text.add_theme_font_size_override("bold_font_size", 28)
	_npc_text.meta_hover_started.connect(_on_word_hover)
	_npc_text.meta_hover_ended.connect(_hide_tip)
	_npc_text.meta_clicked.connect(_on_word_hover)
	# A new line makes the reply taller, which fires `resized`: follow it to the bottom
	_npc_text.resized.connect(_scroll_to_end)
	center.add_child(_npc_text)

	_english = Label.new()
	_english.add_theme_color_override("font_color", UiTheme.MUTED)
	_english.visible = false
	center.add_child(_english)
	_word_info = Label.new()
	_word_info.add_theme_color_override("font_color", UiTheme.ACCENT)
	_word_info.text = ""
	center.add_child(_word_info)
	# The meaning tip. Top level, so the containers around it do not resize it, and it never takes the mouse.
	_tip = PanelContainer.new()
	_tip.set_as_top_level(true)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.z_index = 20
	_tip.visible = false
	# a solid panel behind the hint, so it reads clearly over the talk's text (0.9.95: it was see-through)
	_tip.add_theme_stylebox_override("panel", UiTheme.box(Color("#FFFDF7"), UiTheme.ACCENT, 2, 8, 12, 8))
	_tip_label = Label.new()
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size = Vector2(380, 0)
	_tip_label.add_theme_font_size_override("font_size", 20)
	_tip_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(_tip_label)
	add_child(_tip)

	var voice_row := HFlowContainer.new()
	voice_row.add_theme_constant_override("separation", 8)
	footer.add_child(voice_row)
	voice_row.add_child(_button("Play again", "Hear the sentence again.", _replay))
	var sl := Label.new()
	sl.text = "Voice speed:"
	voice_row.add_child(sl)
	_speed = HSlider.new()
	_speed.min_value = 0.5
	_speed.max_value = 1.5
	_speed.step = 0.05
	_speed.custom_minimum_size = Vector2(160, 0)
	_speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_speed.tooltip_text = "Slower or faster speech. 1.00× is normal speed. Slow down while learning, speed up to challenge yourself."
	_speed.value_changed.connect(_on_speed)
	voice_row.add_child(_speed)
	_speed_label = Label.new()
	_speed_label.custom_minimum_size = Vector2(56, 0)
	voice_row.add_child(_speed_label)
	_english_btn = _button("Show English", "Show a translation of what they said. Try without it first: guessing helps you remember.", _toggle_english)
	_english_btn.toggle_mode = true
	voice_row.add_child(_english_btn)

	_task = Label.new()
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_task)

	_reply_row = HFlowContainer.new()
	_reply_row.add_theme_constant_override("separation", 6)
	footer.add_child(_reply_row)
	_speak_btn = _button("Start speaking", "", _toggle_speaking)
	_reply_row.add_child(_speak_btn)
	_typed = LineEdit.new()
	_typed.placeholder_text = "Type your answer"
	_typed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_typed.custom_minimum_size = Vector2(240, 0)     # wide enough to type in; the row wraps below it
	_typed.tooltip_text = "Type your reply in Swedish. Spelling mistakes are fine: you'll be shown the exact spelling."
	_typed.text_submitted.connect(func(_t): _check_typed())
	_typed.text_changed.connect(_on_typed_changed)
	_reply_row.add_child(_typed)
	for ch in SPECIAL_CHARS.get(Content.lang, []):
		var b := _button(ch, "Insert the letter %s" % ch, _insert_char.bind(ch))
		b.custom_minimum_size = Vector2(34, 0)
		_reply_row.add_child(b)
	_check_btn = _button("Check answer", "Check what you typed. (Enter)", _check_typed)
	_reply_row.add_child(_check_btn)
	_idk_btn = _button("I don't know: show me", "Hear and see one good answer, then say it yourself. No penalty: this is how you learn.", _show_me)
	_reply_row.add_child(_idk_btn)

	# Feedback sits on a soft tinted box with dark text, so it is easy to read.
	# Follow-up question ideas (after a conversation succeeds)
	_ideas_btn = _button("Show ideas", "Show a few things you could say, each with its English meaning. Remember one and type it yourself.", _toggle_ideas)
	_ideas_btn.visible = false
	footer.add_child(_ideas_btn)
	_chat_box = VBoxContainer.new()          # one idea per block: long sentences never widen the panel
	_chat_box.visible = false
	footer.add_child(_chat_box)
	_feedback_box = PanelContainer.new()
	_feedback_box.visible = false
	footer.add_child(_feedback_box)
	_feedback = RichTextLabel.new()
	_feedback.bbcode_enabled = true
	_feedback.fit_content = true
	_feedback.scroll_active = false
	_feedback.add_theme_color_override("default_color", Color("#1B1B1B"))
	_feedback.add_theme_font_size_override("normal_font_size", 21)
	_feedback.add_theme_font_size_override("bold_font_size", 21)
	_feedback.add_theme_font_override("bold_font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	_feedback_box.add_child(_feedback)

	_after_row = HFlowContainer.new()
	_after_row.add_theme_constant_override("separation", 6)
	footer.add_child(_after_row)
	_wrap_labels(root)
	_hear_btn = _button("Hear the correct answer", "Play a correct reply out loud.", _hear_correct)
	_repeat_btn = _button("Repeat after me", "Shadowing: listen, then say it right away, copying the rhythm and melody. Great for pronunciation.", _start_shadow)
	_next_btn = _button("Keep talking", "Continue the conversation with something new.", _next_exchange)
	_leave_btn2 = _button("Leave conversation", "Say goodbye and walk away. Everything is saved. (Esc)", _close)
	_right_btn = _button("My answer was right", "Sure your answer means the same thing? Click this: it will be accepted now and next time. (Your answer is also saved so the app can be improved.)", _accept_mine)
	for b in [_hear_btn, _repeat_btn, _right_btn, _next_btn, _leave_btn2]:
		_after_row.add_child(b)


## Every label in the panel wraps its text. A label that does not wrap is as wide
## as its longest line, which pushes the whole column past the edge of the window.
func _wrap_labels(node: Node) -> void:
	# Only labels stacked in a column get the full width, so only they wrap. A label in a
	# row or a flow has no width of its own, and wrapping it would print one letter a line.
	if node is Label and not (node as Label).clip_text and node.get_parent() is VBoxContainer:
		(node as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for c in node.get_children():
		_wrap_labels(c)


func _button(text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_ALL
	return b


## The talk as plain text, for the clipboard (0.9.80): the title, then every line as it reads on screen. The
## formatting is dropped by get_parsed_text, so the words paste as they are. "" when nothing has been said yet.
func talk_as_text() -> String:
	var body: String = _npc_text.get_parsed_text().strip_edges()
	if body == "":
		return ""
	return "%s\n\n%s\n" % [_title.text, body]


## Puts the talk on the clipboard, so it can be pasted into another app (0.9.80).
func _copy_talk() -> void:
	var text: String = talk_as_text()
	if text == "":
		_flash_copy("Nothing to copy yet")
		return
	DisplayServer.clipboard_set(text)
	_flash_copy("Copied!")


## Shows a short message on the copy button, then the usual label. A second press starts the wait again.
func _flash_copy(message: String) -> void:
	_copy_flash += 1
	var mine: int = _copy_flash
	_copy_btn.text = message
	await get_tree().create_timer(1.5).timeout
	if mine == _copy_flash and is_instance_valid(_copy_btn):
		_copy_btn.text = "Copy talk"


## Moves the reply box to its newest line. The scroll bar's range is only
## updated once the layout has run, so the move waits one frame.
func _scroll_to_end() -> void:
	await get_tree().process_frame
	if _scroll == null or not is_instance_valid(_scroll):
		return
	var bar := _scroll.get_v_scroll_bar()
	_scroll.scroll_vertical = int(bar.max_value)


# ------------------------------------------------------------------ flow

## Starts a talk. `where` says where it happens: "service" (what the person's
## workplace offers), "at_work" (you are inside it with them, so they can serve
## you), "place" (their building), "hour" (the time of day), "busy" (you are on
## a shift) and "say" (a sentence of yours to send at once).
func open(npc_data: Dictionary, node: Node3D, where: Dictionary = {}) -> void:
	_tip_en = []   # the word tips of the last talk are not kept (0.9.95)
	npc = npc_data
	npc_node = node
	turns_this_visit = 0
	_visit_used = []
	_visit_lemmas = []
	_talk_new_ids = []
	_talk_budget_ids = []
	_talk_start_known = Learner.known_count()
	# QA cycle 9: the budget is decided once, here. Session counts and success move during a talk (expose, push_result),
	# and reading them per line let a talk's budget change under the learner mid-talk (Segment E).
	_talk_max_new = Learner.allowed_new_words()
	_exhausted = false
	_goodbye_said = false
	_in_chat = false
	_history = []
	_work_after_close = false
	_service = String(where.get("service", ""))
	_at_work = bool(where.get("at_work", false))
	_place = String(where.get("place", ""))
	_room = String(where.get("room", ""))
	_hour = float(where.get("hour", 12.0))
	_busy = bool(where.get("busy", false))
	_products = Life.products_for_room(_service, _room)
	_all_products = Life.all_products()
	_st = Dialogue.new_state()
	_st["you_name"] = _known_name()
	if npc.get("special", "") == "test_center":
		test_requested.emit()
		return
	if npc.get("special", "") == "classroom" and not _at_work:
		classroom_requested.emit()      # in the street the teacher takes you to a lesson; inside you can talk (and ask for work)
		return
	visible = true
	_npc_text.text = ""
	_english.text = ""
	_speed.set_value_no_signal(float(Settings.get_value("voice_rate")))
	_speed_label.text = "%.2f×" % _speed.value
	var stt := Voice.stt_ready()
	_speak_btn.disabled = not stt
	_speak_btn.tooltip_text = ("Press, say it out loud, then press again." if stt
		else "Speaking needs speech recognition, which isn't set up yet. Type instead, or see Help > Voice setup.")
	_build_glossary()
	# At their counter they serve you: they greet you and you say what you want.
	# Anywhere else they bring up something of their own.
	var has_job: bool = _service != "" and String(Life.shift_state(_service).get("state", "none")) != "none"
	var serving: bool = _at_work and (not _products.is_empty() or _service == "gym" or not Life.basket.is_empty() or has_job)
	if serving:
		_open_free()
	else:
		_next_exchange()
	var say: String = String(where.get("say", ""))
	if say != "":
		_submit(say, false)


## The person opens the talk themselves (no line of their own to practise): a
## greeting and what someone in their place would say. From here you lead.
func _open_free() -> void:
	ex = {}
	solved = false
	shadow_mode = false
	_in_chat = true
	Clock.activity = "conversation"
	_refresh_header()
	_pictures_clear()
	var r: Dictionary = Dialogue.opening(_st, _talk_ctx())
	_line_sv = String(r.get("sv", ""))
	_line_en = String(r.get("en", ""))
	_npc_text.text = "[b]%s:[/b] [color=#1F3F7A]%s[/color]" % [npc.get("name", ""), _speech(String(r.get("sv", "")), [])]
	_english.text = "English: " + String(r.get("en", ""))
	_english.visible = _english_btn.button_pressed
	_word_info.text = ""
	_say_feedback("", "")
	_set_phase("talk")
	_free_hints()
	_refresh_suggestions()
	Voice.speak(String(r.get("sv", "")), _speed.value, _npc_voice())
	_typed.text = ""
	_typed.grab_focus()


## The help line and the answer box for free talk.
func _free_hints() -> void:
	var who: String = String(npc.get("name", ""))
	# Round 26: the help line names what you can do, not sentences to say. «Show ideas» gives words when you ask for them.
	if _at_work and not _products.is_empty():
		_task.text = "Say what you want in Swedish: order something, ask a price, ask for work, or just chat. Press «Show ideas» if you want words for it."
	elif _at_work and _service == "gym":
		_task.text = "Say what you want in Swedish: buy a gym card, ask for work, or just chat. Press «Show ideas» if you want words for it."
	elif _at_work:
		_task.text = "Talk freely in Swedish: ask %s something, ask for work, or say goodbye. Press «Show ideas» if you want words for it." % who
	else:
		_task.text = "Talk freely in Swedish: answer %s, ask something, or say goodbye. Press «Show ideas» if you want words for it." % who
	_typed.placeholder_text = "Say it in Swedish"
	_reply_row.visible = true
	_idk_btn.visible = false
	_ideas_btn.visible = true


## What is true around the two of you right now (for core/dialogue.gd).
func _talk_ctx() -> Dictionary:
	var id: String = String(npc.get("id", ""))
	var shift: Dictionary = {"state": "none", "level": 0, "pay": 0}
	if _service != "":
		shift = Life.shift_state(_service)
	var work: String = String(shift.get("state", "none"))
	if _busy and work == "ok":
		work = "busy"
	var basket: Array = []
	if _at_work:
		basket = Life.basket
	var profiles: Dictionary = Content.chat.get("profiles", {})
	return {
		"name": String(npc.get("name", "")), "mood": String(npc.get("mood", "kind")), "service": _service,
		"at_work": _at_work, "place": _place, "room": _room, "products": _products, "all_products": _all_products,
		"weekday": int(Cal.date_of(int(Progress.game_day()))["weekday"]),
		"shop_words": Life.shop_words(_service),
		"kronor": Life.kronor, "basket": basket, "owned": Life.owned_ids(),
		"work": work, "work_level": int(shift.get("level", 0)), "pay": int(shift.get("pay", 0)),
		"member_price": Life.membership_price(), "member_days": Life.membership_days, "haircut_price": Life.haircut_price(),
		"profile": profiles.get(String(npc.get("profile", id)), {}), "weather": Content.weather, "hour": _hour,
		"met": Learner.friendship(id) > 0, "you_name": _known_name(),
		"glossary": _glossary, "en_sv": _en_sv,
		# 0.9.73: the learner's level from the placement test (1 when not tested), the correction settings, and the place's goal for hints
		"tutor": Tutor.profile(Learner.ladder_label(), bool(Settings.get_value("show_corrections")), bool(Settings.get_value("detailed_corrections"))),
		"scene": Content.scene_for(_service),
	}


## The name you told this person in an earlier talk (or "").
func _known_name() -> String:
	var told: Dictionary = Learner.data.get("names_told", {})
	return String(told.get(String(npc.get("id", "")), ""))


func _remember_name(nm: String) -> void:
	if nm == "":
		return
	var told: Dictionary = Learner.data.get("names_told", {})
	told[String(npc.get("id", ""))] = nm
	Learner.data["names_told"] = told


## Word lists for "Vad betyder ...?" and "Hur säger man ...?", made once.
func _build_glossary() -> void:
	if not _glossary.is_empty():
		return
	for w in Content.words:
		var en: String = String(w.get("en", ""))
		for form in w.get("forms", []):
			_glossary[Dialogue.fold(String(form).to_lower())] = en
		var key: String = en.to_lower()
		if key.begins_with("to "):
			key = key.substr(3)
		var cut: int = key.find(" (")
		if cut > 0:
			key = key.left(cut)
		if key != "" and not _en_sv.has(key):
			_en_sv[key] = String(w.get("sv", ""))


func _next_exchange() -> void:
	# A goodbye was said: nothing more is asked, even if "Keep talking" or a skip asks for the next line (QA cycle 5).
	if _goodbye_said:
		_close_soon()
		return
	shadow_mode = false
	Clock.activity = "conversation"
	var pick := LessonPicker.pick(_lesson_candidates(), _context())
	_refresh_header()
	# Nothing left that fits the learner's words: the best line is over the new-word limit (score below -25),
	# or none is left. The talk then becomes free talk with an invitation to speak, not a line that is too hard.
	# Lines already said in this talk are left out before the pick (see _lesson_candidates), so none repeats.
	if pick.is_empty() or float(pick.get("score", 0.0)) < -25.0:
		if turns_this_visit == 0 and _npc_text.text == "":
			_open_free()
		else:
			# New topic would only repeat this message (QA cycle 4), so it is hidden until a line fits again.
			# The flag is set before _drop_lesson(), which redraws the buttons from it.
			_exhausted = true
			_drop_lesson()
			_say_feedback("%s has nothing more to ask right now. Say something of your own in Swedish, or come back later." % npc.get("name", ""), "info")
			_refresh_suggestions()
		return
	# QA cycle 8: the words this line counts as new are charged to the talk's fresh-learner limit.
	_talk_budget_ids.append_array(pick.new_words)
	if turns_this_visit == 0:
		_recent_firsts.append(String(pick.exchange.get("id", "")))
		while _recent_firsts.size() > RECENT_FIRSTS:
			_recent_firsts.pop_front()
	turns_this_visit += 1
	_visit_used.append(String(pick.exchange.get("id", "")))
	_visit_lemmas.append_array(Content.lemmas_in(String(pick.exchange.get("npc_line", ""))))
	_exhausted = false
	_present(pick.exchange, pick.new_words)


## The lines this person can bring up here. Lines that only make sense at their
## counter ("inside": true in exchanges.json) are left out in the street, and
## "Vad heter du?" is left out once they know your name.
func _lesson_candidates() -> Array:
	var out: Array = []
	var knows_name: bool = _known_name() != ""
	for e in Content.exchanges_for(String(npc.get("id", ""))):
		if bool(e.get("inside", false)) and not _at_work:
			continue
		if knows_name and String(e.get("id", "")) == "greet_name":
			continue
		# "God morgon!" is the morning greeting: it is not offered after ten, and not at night (0.9.94: the talk said it at 13:20)
		if String(e.get("id", "")) == "greet_morning" and (_hour < 5.0 or _hour >= 10.0):
			continue
		if _visit_used.has(String(e.get("id", ""))):
			continue
		# A question is not asked twice in one talk: "Läget?" is left out once "Tjena! Läget?" was said (QA cycle 4).
		var own_words: Array = Content.lemmas_in(String(e.get("npc_line", "")))
		if not own_words.is_empty() and _all_in(own_words, _visit_lemmas):
			continue
		# A greeting opens a talk. Once the talk is under way it is not offered again, so "God morgon"
		# is not said after "Bra att höra!" (QA cycle 2).
		if bool(e.get("opener", false)) and turns_this_visit > 0:
			continue
		out.append(e)
	# The ladder (0.9.83): lines up to one step above the learner's step come first; the rest only when there are fewer than two
	var at: int = Learner.ladder_index()
	var near: Array = []
	for e in out:
		if Cefr.exchange_index(e) <= at + 1:
			near.append(e)
	var chosen: Array = near if near.size() >= 2 else out
	if turns_this_visit == 0:
		var fresh: Array = []
		for e in chosen:
			if not _recent_firsts.has(String(e.get("id", ""))):
				fresh.append(e)
		if not fresh.is_empty():
			return fresh
	return chosen


## True when every word in `words` is also in `pool`.
func _all_in(words: Array, pool: Array) -> bool:
	for w in words:
		if not pool.has(w):
			return false
	return true


func _context() -> Dictionary:
	var knowledge: Dictionary = Learner.knowledge()
	var talk_left: int = LessonPicker.talk_new_left(_talk_start_known, _talk_budget_ids.size())
	# QA cycle 8: inside the fresh-learner limit, words already introduced in this talk count as familiar for the picker.
	# The learner's record is not changed (see expose in learner.gd).
	if talk_left < 9999:
		for w in _talk_budget_ids:
			knowledge[w] = true
	return {
		"knowledge": knowledge, "due": Learner.due_set(), "weak": Learner.weak_skills(),
		"known_count": _talk_start_known, "talk_left": talk_left,
		"recent": Learner.data.history, "max_new": _talk_max_new,
		"friendship": Learner.friendship(npc.id), "unlocked_topics": Progress.unlocked_topics(),
		"pictures_for": Content.pictures_for, "form_index": Content.form_index, "names": Content.names,
		"verb_forms": Content.verb_forms,
		"speaker": npc.get("id", ""), "weather": Content.weather,
	}


func _present(exchange: Dictionary, fresh: Array) -> void:
	ex = exchange
	_goodbye_said = bool(exchange.get("closing", false))
	# An exchange that proposes a plan ("Ska vi fika?") opens it, so "När ska vi äta?" is about it (0.9.79)
	if exchange.has("plan"):
		Dialogue.propose(_st, String(exchange.plan))
	_last_answer = ""
	_in_chat = false
	_chat_box.visible = false
	_ideas_btn.visible = false
	_set_ideas(false)
	_typed.placeholder_text = "Type your answer"
	attempts = 0
	_unclear_said = 0
	used_help = false
	solved = false
	var line := _line(ex.npc_line)
	# New words in the character's line (reply-only new words are taught after you try).
	var line_lemmas := Content.lemmas_in(line)
	new_words = fresh.filter(func(id): return line_lemmas.has(id))
	# QA cycle 7: only a word's first introduction in this talk counts as new. A repeat is exposed as familiar
	# (+0.05 in learner.gd expose, not +0.25), so it cannot become known inside one talk, and XP is paid once.
	var first_time: Array = new_words.filter(func(id): return not _talk_new_ids.has(id))
	Learner.expose(line_lemmas, first_time)
	_talk_new_ids.append_array(first_time)
	if first_time.size() > 0:
		Progress.add_xp("new_word", first_time.size())

	# The talk keeps its earlier lines, so your replies and theirs stay in view as the talk goes on (0.9.66).
	_line_sv = line
	_line_en = _line(ex.npc_line_en)
	var said: String = "[b]%s:[/b] %s" % [npc.name, _speech(line, new_words)]
	_npc_text.text = said if _npc_text.text == "" else _npc_text.text + "\n" + said
	_english.text = "English: " + _line(ex.npc_line_en)
	_english.visible = _english_btn.button_pressed
	_word_info.text = ("New word%s highlighted in red: point at %s to see the meaning." % [
		"s" if new_words.size() > 1 else "", "them" if new_words.size() > 1 else "it"]) if (new_words.size() > 0 and Settings.get_value("word_hints")) else ""
	# Round 26: a drill names the answer it wants (when the setting shows it). A conversation does not: the line is your own
	# answer, and «I don't know: show me» gives one way to say it when you ask for it.
	var drill_line: bool = bool(_check_opts(ex).get("strict", false))
	_task.text = ("What to do: " + ex.intent_en) if (drill_line and Settings.get_value("show_task_hints")) else "Answer in your own words, in Swedish."
	_show_pictures(ex.get("pictures", []))
	_say_feedback("", "")
	_typed.text = ""
	_set_phase("answer")
	model = _line(ex.model_reply)
	# The talk engine knows what they just said, so "Vad sa du?" repeats it.
	_st["greeted"] = true
	_st["pending"] = {}
	_st["closing"] = false
	_st["last_sv"] = line
	_st["last_en"] = _line(ex.npc_line_en)
	# The question the learner answers, so a short answer that leaves words out is read against it (round 27)
	_st["last_question_sv"] = line if line.ends_with("?") else ""
	Voice.speak(line, _speed.value, _npc_voice())
	_typed.grab_focus()


func _line(text: String) -> String:
	return _fill(text.replace("{npc}", String(npc.get("name", ""))))


## Fills in the learner's name.
func _fill(text: String) -> String:
	var me := String(Storage.get_doc("character").get("name", "Alex"))
	return text.replace("{me}", me if me != "" else "Alex")


func _npc_voice() -> Dictionary:
	if npc_node != null and npc_node.has_method("voice"):
		return npc_node.voice()
	return {"gender": npc.get("gender", "f"), "pitch": float(npc.get("voice_pitch", 1.0)), "id": String(npc.get("id", npc.get("name", "")))}


## What an NPC says, as BBCode. With word hints on, every word that has a meaning is a link:
## point at it and its English meaning appears in a small tip. A word that is new today is red
## and points at its meaning the same way. The meaning itself is never written into the text,
## so nothing can show up as raw tags. With hints off, the text is plain.
func _speech(text: String, fresh: Array) -> String:
	var hints: bool = Settings.get_value("word_hints")
	var out: PackedStringArray = []
	# A word's tip shows the English of its own sentence (0.9.95). The English is taken now, while the line is the one on
	# screen, and kept with the word, so a tip on an older line still shows that line's sentence.
	var raws: Array = text.split(" ")
	var en_of_sent: Array = _sentence_map(text)
	var sent_of: Array = []
	var sent_n: int = 0
	for raw0 in raws:
		sent_of.append(sent_n)
		var end0: String = String(raw0).strip_edges()
		if end0.ends_with(".") or end0.ends_with("!") or end0.ends_with("?"):
			sent_n += 1
	for i in range(len(raws)):
		var raw: String = String(raws[i])
		var parts: Array = TextUtil.split_word(raw)
		var core: String = parts[1]
		if core == "" or not hints:
			out.append(raw)
			continue
		var key := TextUtil.normalize(core)
		var shown := core
		var is_fresh := false
		for id in Content.form_index.get(key, []):
			if fresh.has(id):
				shown = "[url=%s][color=#B03A2E][b]%s[/b][/color][/url]" % [id, core]
				is_fresh = true
				break
		if not is_fresh and key != "" and Content.senses_of(key).size() > 0:
			# Words with a meaning are links (tap or hover). Godot draws a link in bright blue, so a whole sentence looked like
			# a page of hyperlinks; the text keeps its own colour, and only the underline shows the link.
			var sent_en: String = String(en_of_sent[min(int(sent_of[i]), len(en_of_sent) - 1)]) if len(en_of_sent) > 0 else ""
			_tip_en.append(sent_en)
			shown = "[url=g:%s:%d][color=#1B1B1B]%s[/color][/url]" % [key, _tip_en.size() - 1, core]
		out.append(String(parts[0]) + shown + String(parts[2]))
	return " ".join(out)


func _show_pictures(keys: Array) -> void:
	_pictures_clear()
	var pic_to_word := {}
	for id in Content.pictures_for:
		pic_to_word[Content.pictures_for[id]] = id
	for key in keys:
		var tex := Content.picture(key)
		if tex == null:
			continue
		var box := VBoxContainer.new()
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(80, 80)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var word: Dictionary = Content.word_by_id.get(pic_to_word.get(key, ""), {})
		var cap := Label.new()
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.custom_minimum_size = Vector2(80, 0)
		cap.text = word.get("sv", "")
		box.tooltip_text = "%s = %s" % [word.get("sv", key), word.get("en", "")]
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		tr.mouse_filter = Control.MOUSE_FILTER_PASS
		cap.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(tr)
		box.add_child(cap)
		_pictures.add_child(box)


func _pictures_clear() -> void:
	for c in _pictures.get_children():
		c.queue_free()


## kind: "good", "warn", "info" or "" (hide).
func _say_feedback(bbcode: String, kind: String) -> void:
	_feedback.text = bbcode
	_feedback_box.visible = bbcode != ""
	var bg := INFO_BG
	if kind == "good":
		bg = GOOD_BG
	elif kind == "warn":
		bg = WARN_BG
	var border := Color("#2E7D32") if kind == "good" else (Color("#B5651D") if kind == "warn" else Color("#2F5DA8"))
	var sb := UiTheme.box(bg, border, 2, 4, 12, 8)
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.border_width_left = 5
	_feedback_box.add_theme_stylebox_override("panel", sb)


func _set_phase(phase: String) -> void:
	if phase != "right" and phase != "talk":
		_chat_box.visible = false
		_ideas_btn.visible = false
	# The reply box stays open through the whole talk (0.9.51): after a wrong answer you
	# simply type again, so there is no "Try again" to click.
	_reply_row.visible = true
	_idk_btn.visible = phase == "answer" or phase == "wrong"
	_after_row.visible = true      # always shows at least "Leave conversation"
	_hear_btn.visible = phase in ["wrong", "right"]
	_repeat_btn.visible = phase in ["wrong", "right"]
	_right_btn.visible = phase == "wrong" and _last_answer != ""
	_next_btn.visible = phase in ["right", "wrong"] or (phase == "talk" and not _exhausted)
	_next_btn.text = "Keep talking"
	_next_btn.tooltip_text = "Continue the conversation with something new."
	if phase == "wrong":
		_next_btn.text = "Skip this one"
	elif phase == "talk":
		_next_btn.text = "New topic"
		_next_btn.tooltip_text = "They bring up something new and you answer it. The game picks a line with words you need to practise."


# ------------------------------------------------------------- answering

func _check_typed() -> void:
	_submit(_typed.text, false)


func _submit(text: String, spoken: bool) -> void:
	if shadow_mode:
		if not ex.is_empty():
			_check_shadow(text, spoken)
		return
	if text.strip_edges() == "":
		_say_feedback("[color=%s]I didn't catch anything. Try again, or type what you want to say.[/color]" % WARN_FG, "warn")
		return
	_typed.text = ""       # sent: the field is empty for the next answer (a lesson turn used to leave the text in it)
	Progress.note_text(text)
	var open_question: Dictionary = _st.get("pending", {})
	if _in_chat or ex.is_empty() or solved or not open_question.is_empty():
		_free_turn(text, spoken)
	else:
		_lesson_turn(text, spoken)


## A turn while the person's own line is waiting for an answer. The part of
## what you said that answers them is checked. Anything else you did in the
## same turn (a request, a question to them) is answered too. If you only did
## business, they follow you: their line is dropped, with no penalty.
func _lesson_turn(text: String, spoken: bool) -> void:
	var ctx: Dictionary = _talk_ctx()
	var accepted: Array = ex.replies + Learner.data.get("my_replies", {}).get(ex.id, [])
	var all_moves: Array = []
	var clause_texts: Array = []
	var clause_moves: Array = []
	var verdicts: Array = []
	var opts: Dictionary = _check_opts(ex)
	# A line the checker accepts as a whole is one answer, even where the clause split would cut it ("Wow, vad gott!"
	# was cut at the comma, and "vad, gott" was then reported as left out) (0.9.84). Only when no part of it asks
	# anything: "Ja, gärna. Vilken tid?" keeps its question as its own piece, so the person in the talk answers it.
	var whole: Dictionary = AnswerChecker.check(text, accepted, model, Content.form_index, opts)
	var pieces: Array = Dialogue.clauses(text)
	var answer_only: bool = true
	var asks: bool = false
	for c in pieces:
		var c_moves: Array = Dialogue.moves_of(String(c), _st, ctx)
		if not Dialogue.is_answer_only(c_moves):
			answer_only = false
		if Dialogue.asks(String(c), text):
			asks = true
	# A line the checker accepts whole, with no part that asks, is one answer: "Ja, jag vill jobba här." is not cut at its
	# comma and judged on "Ja" alone (round 20; the cut gave "Adding tack" for a correct sentence)
	if (answer_only or not asks) and whole.verdict in ["correct", "close", "alt"]:
		pieces = [text]
	# A talk line that opens with a yes, a no or a greeting, then asks for something else or says thanks, is cut after its
	# opening word (round 21): "Ja, en kanelbulle, tack." answers with "Ja", and the bun is side talk. Only where the clauses
	# did not already cut it, and never in a grammar drill.
	if not bool(opts.get("strict", false)) and pieces.size() == 1 and not (whole.verdict in ["correct", "close", "alt"]):
		var cut: Array = Dialogue.lead_split(text, _st, ctx)
		# Only when the opening word is itself a right answer: "Ja tack, tack" to "Akta dig för stenen!" is not cut
		if cut.size() > 0 and AnswerChecker.is_success(AnswerChecker.check(String(cut[0]), accepted, model, Content.form_index, opts)):
			pieces = cut
	# A grammar drill (round 20): each part must be the reply's own words, polite words, or a question the talk
	# answers. Any other part makes the whole line the answer, so one part that matches is not the whole answer.
	var drill: bool = bool(opts.get("strict", false))
	var reply_words: Array = Dialogue.reply_words(accepted)
	var drill_whole: bool = false
	if drill:
		for c in pieces:
			if not Dialogue.drill_part_ok(String(c), reply_words, text):
				drill_whole = true
		if drill_whole:
			pieces = [text]
	for c in pieces:
		var found: Array = Dialogue.moves_of(String(c), _st, ctx)
		if drill:
			found = Dialogue.drill_moves(String(c), found, reply_words, drill_whole)
		clause_texts.append(String(c))
		clause_moves.append(found)
		all_moves.append_array(found)
		# Each clause is checked on its own, so a question beside a right answer does not make the answer wrong (0.9.78)
		verdicts.append(AnswerChecker.is_success(AnswerChecker.check(String(c), accepted, model, Content.form_index, opts)))
	var turn_split: Dictionary = Dialogue.split_lesson_turn(clause_texts, clause_moves, verdicts)
	var answer: String = String(turn_split["answer"])
	var side: Array = turn_split["side"]
	var any_heard: bool = bool(turn_split["heard"])
	if answer == "":
		_side_only(text, side, ctx, spoken)
		return
	# A clause the checker accepts is judged as it is; the whole answer is judged only when no clause is right
	var judged: String = String(turn_split["ok_clause"]) if bool(turn_split["answer_ok"]) else answer
	var result: Dictionary = AnswerChecker.check(judged, accepted, model, Content.form_index, opts)
	var ok: bool = AnswerChecker.is_success(result)
	# A sentence of their own is talk, not an attempt at the open line (0.9.85): the person in the talk answers it,
	# instead of asking them to say it again.
	if not ok and Dialogue.is_own_sentence(text):
		_drop_lesson()
		_free_turn(text, spoken)
		return
	if not ok and not side.is_empty():
		# You went on to something else: they follow you, and their line is dropped.
		_drop_lesson()
		_free_turn(text, spoken)
		return
	# Your reply is listed in the dialog, under their line, as free talk lists it (0.9.66). Every try is listed,
	# so you can look back at what you said.
	_npc_text.text += "\n[b]You:[/b] %s" % text.replace("[", "[lb]")
	_last_answer = answer
	if result.verdict == "unclear":
		# Not clear what they meant: the person in the talk asks, in character. Nothing is counted as a miss, so the
		# learner can simply try again (0.9.81). QA cycle 6: the first unclear reply gets the question; a second one to
		# the same line moves on, so the same question does not come back word for word (Maja's loop).
		_unclear_said += 1
		var heard_unclear: String = ("You said: «%s»\n" % text) if spoken else ""
		_say_feedback("%s[color=%s]%s[/color]" % [heard_unclear, WARN_FG, _fill(String(result.message))], "warn")
		if _unclear_said == 1:
			_npc_text.text += "\n[b]%s:[/b] [color=#1F3F7A]%s[/color]" % [npc.name, _speech(AnswerChecker.CLARIFY_SV, [])]
			Voice.speak(AnswerChecker.CLARIFY_SV, _speed.value, _npc_voice())
			_typed.select_all()
			_typed.grab_focus()
			return
		# A natural transition: the line is dropped, not counted as a miss, and it is already in _visit_used, so it is not asked again
		_drop_lesson()
		_npc_text.text += "\n[b]%s:[/b] [color=#1F3F7A]%s[/color]" % [npc.name, _speech(AnswerChecker.MOVE_ON_SV, [])]
		Voice.speak(AnswerChecker.MOVE_ON_SV, _speed.value, _npc_voice())
		_next_exchange()
		return
	if attempts == 0:
		Learner.record_reply(ex, result, used_help, spoken)
		Learner.push_result(ok and not used_help)
		Progress.add_xp("correct" if result.verdict == "correct" else ("close" if ok else "attempt"))
		if spoken:
			Progress.add_xp("spoken_bonus")
			Clock.add_spoken_reply()
			Progress.note("spoken")
		if result.verdict == "correct":
			Progress.note("correct")
	attempts += 1
	var heard: String = ("You said: «%s»\n" % text) if spoken else ""
	if ok:
		Sfx.play("correct")
		solved = true
		_say_feedback("%s[color=%s][b]%s[/b][/color]" % [heard, GOOD_FG, result.message], "good")
		# A small note on the form, after the line is understood. It never blocks the talk (0.9.78)
		var corr: Dictionary = Tutor.corrections(ctx.get("tutor", {}))
		var tip: String = Dialogue.recast(text) if bool(corr["tip"]) else ""
		if tip != "":
			_feedback.text += "\n[color=%s]%s[/color]" % [GOOD_FG, tip]
		Dialogue.note_name(answer, _st)
		_remember_name(String(_st.get("you_name", "")))
		var side_reply: Dictionary = {}
		var order: Dictionary = {}
		# What they say next: an answer about a place the learner named (detail_reply), else the followup (0.9.81)
		var reaction: Dictionary = _detail_reaction(result)
		var followup: Dictionary = {"sv": _line(ex.followup), "en": _line(ex.followup_en)}
		if reaction.is_empty():
			reaction = followup
		elif String(result.get("detail", {}).get("limit", "")) != "":
			# A limited answer is acknowledged, and the exchange's own followup is said after it (round 27)
			reaction = {"sv": String(reaction.sv) + " " + String(followup.sv), "en": String(reaction.en) + " " + String(followup.en)}
		# Round 26: a plain "no" to their question is understood (answer_checker.gd). The talk answers the refusal
		# (a plan declined, the time asked, or "Okej."), not the yes that the lesson's followup is.
		# A "no" that names a limit ("Nej, bara cykel.") is answered by that limit, not as a refusal (round 27)
		var declined: bool = result.verdict == "understood" and AnswerChecker.yes_no_of(answer) == "no" and String(result.get("detail", {}).get("word", "")) == ""
		if declined:
			side_reply = Dialogue.decline(all_moves, _st, ctx)
		elif not side.is_empty():
			# Their answer first, then the reaction after it and any question of theirs (0.9.79)
			side_reply = Dialogue.respond(side, _st, ctx, reaction)
		elif Dialogue.is_order(all_moves, ctx):
			order = Dialogue.respond(all_moves, _st, ctx)      # a real order at their counter: it is carried out
		_respond(side_reply, order, reaction)
		var gifts: String = _gift_notes(answer)
		if gifts != "":
			_feedback.text += "\n[color=%s]%s[/color]" % [GOOD_FG, gifts]
		if _service == "salon" and String(ex.get("topic", "")) == "hair":
			# Agreeing to a haircut is not the cut itself: say where it starts (0.9.51)
			var next_step: String = "Now sit in a chair by a mirror and press E. The haircut starts there." if _at_work \
				else "Now go inside, ask for your haircut, then sit in a chair by a mirror and press E."
			_feedback.text += "\n[color=%s]%s[/color]" % [GOOD_FG, next_step]
		_set_phase("right")
		_start_chat()
	else:
		Sfx.play("wrong")
		# Teach the reply's words now that the learner has tried (output first).
		Learner.expose(Content.lemmas_in(result.best), [])
		var goal: String = _drill_goal()
		# Round 26: in a conversation a miss does not hand over the answer. The talk waits in the learner's own words.
		# The one way to say it is shown and spoken in a drill, or when the learner asks ("I don't know: show me").
		var drill_miss: bool = bool(_check_opts(ex).get("strict", false))
		var miss_text: String = _fill(result.message) if drill_miss else "I didn't quite follow that. Say it in your own words, or press «I don't know: show me» for one way to say it."
		_say_feedback("%s[color=%s][b]%s[/b][/color]%s" % [heard, WARN_FG, miss_text, ("\n" + goal) if goal != "" else ""], "warn")
		_set_phase("wrong")
		# Ready for another go at once: your words are selected, so typing replaces them (0.9.51)
		_typed.select_all()
		_typed.grab_focus()
		if drill_miss:
			Voice.speak(_fill(result.best), _speed.value)
		if attempts == 1 and not any_heard:
			# Nothing in the line was understood, so the person in the talk asks, in character, what is meant.
			# It used to ask "Do you understand?" after any answer the checker did not accept, even when they had
			# understood it (0.9.78).
			var repair: Dictionary = Dialogue.respond(all_moves, _st, ctx)
			var repair_sv: String = String(repair.get("sv", ""))
			if repair_sv != "":
				_npc_text.text += "\n[b]%s:[/b] [color=#1F3F7A]%s[/color]" % [npc.name, _speech(repair_sv, [])]


## What the checker is told about this exchange (0.9.81). A grammar drill (a strict flag, or a grammar skill) is
## judged word by word; a talk is judged by its meaning. `npc_line` is the line being answered, for a clarification.
func _check_opts(exchange: Dictionary) -> Dictionary:
	var strict: bool = bool(exchange.get("strict", false))
	for s in exchange.get("skills", []):
		if String(s).begins_with("grammar_"):
			strict = true
	# verbs: the game's verb forms, so a limited answer is never read as a verb (round 27, context_reply.gd)
	return {"strict": strict, "npc_line": _line(String(exchange.get("npc_line", ""))), "verbs": Content.verb_forms}


## The learning goal of a grammar drill, shown after a miss (0.9.81). "" for a talk, or a drill with no goal listed.
func _drill_goal() -> String:
	if not bool(_check_opts(ex).get("strict", false)):
		return ""
	for s in ex.get("skills", []):
		if DRILL_GOALS.has(String(s)):
			return String(DRILL_GOALS[String(s)])
	return ""


## What the person in the talk says about a place the learner named ("från Arizona"), when the exchange has a
## reply for it (detail_reply, 0.9.81). {} when there is none, so the followup is used.
func _detail_reaction(result: Dictionary) -> Dictionary:
	var detail: Dictionary = result.get("detail", {})
	var word: String = String(detail.get("word", ""))
	# A limited answer ("Bara cykel") is acknowledged in the talk's own words, in any exchange (round 27)
	if word != "" and String(detail.get("limit", "")) != "":
		var said: Dictionary = ContextReply.reply(String(detail.get("limit", "")), word)
		return {"sv": String(said.sv), "en": String(said.en)}
	if word == "" or not ex.has("detail_reply"):
		return {}
	return {
		"sv": _line(String(ex.detail_reply).replace("{place}", word)),
		"en": _line(String(ex.get("detail_reply_en", "")).replace("{place}", word))
	}


## You did not answer their line, but said something else. Small things (a
## greeting, your name, "Vad sa du?") are answered and their line stays open.
## Business makes them follow you.
func _side_only(text: String, side: Array, ctx: Dictionary, spoken: bool) -> void:
	var keeps: bool = true
	for m in side:
		if not (String(m.get("k", "")) in ["greet", "intro", "thanks", "sorry", "nice", "same", "repeat", "slower", "lost", "meaning", "how_say", "english"]):
			keeps = false
	if not keeps:
		_drop_lesson()
		_free_turn(text, spoken)
		return
	var r: Dictionary = Dialogue.respond(side, _st, ctx)
	var sv: String = String(r.get("sv", ""))
	_log_chat(text, sv, String(r.get("en", "")))
	var note: String = _apply(r)
	if note == "":
		note = "They answered you. Their question is still open: «%s»" % _line(ex.npc_line)
	_say_feedback(note, "info")
	Voice.speak(sv, _speech_rate(r), _npc_voice())
	_typed.text = ""
	_typed.grab_focus()


## Their own line is no longer waiting for an answer: the talk is free now.
func _drop_lesson() -> void:
	ex = {}
	solved = false
	shadow_mode = false
	_in_chat = true
	_set_phase("talk")
	_free_hints()


## A free turn: the talk engine answers everything you said (core/dialogue.gd).
func _free_turn(text: String, spoken: bool) -> void:
	var r: Dictionary = Dialogue.turn(text, _st, _talk_ctx())
	if spoken:
		Clock.add_spoken_reply()
		Progress.add_xp("spoken_bonus")
		Progress.note("spoken")
	_history.append({"role": "user", "content": text})
	if not bool(r.get("understood", true)) and _model_url() != "" and _model_ready and not (_at_work and not _products.is_empty()):
		_ask_model(text, r)
		return
	_finish_turn(text, r)


## Shows and speaks the person's answer, and makes what it says happen.
func _finish_turn(text: String, r: Dictionary) -> void:
	var sv: String = String(r.get("sv", ""))
	_log_chat(text, sv, String(r.get("en", "")))
	_history.append({"role": "assistant", "content": sv})
	while _history.size() > 12:
		_history.pop_front()
	var note: String = _apply(r)
	if bool(r.get("understood", true)):
		Learner.add_friendship(npc.id, 1)
		Progress.add_xp("attempt")
	_say_feedback(note, "info" if note != "" else "")
	Voice.speak(sv, _speech_rate(r), _npc_voice())
	_typed.text = ""
	_refresh_suggestions()
	_refresh_header()
	if bool(r.get("close", false)):
		_close_soon()
	else:
		_typed.grab_focus()


## Carries out what the person's answer made happen: a sale, a gym card, the
## start of a shift, your name remembered, slower speech. Returns a note for
## the feedback box (or "").
func _apply(r: Dictionary) -> String:
	var notes: PackedStringArray = PackedStringArray()
	for e in r.get("effects", []):
		match String(e.get("type", "")):
			"buy":
				var cat: String = String(e.get("cat", ""))
				var id: String = String(e.get("id", ""))
				for i in int(e.get("qty", 1)):
					notes.append(Life.buy(cat, id))
				if cat == "food":
					notes.append("It is in your fridge at home.")
				elif cat == "ticket":
					notes.append("You now carry %s." % TextUtil.count(Life.tickets, "ticket", "tickets"))
			"membership":
				notes.append(Life.buy_membership())
			"pay_basket":
				notes.append(Life.pay_basket(String(e.get("method", "card"))))
			"work":
				_work_after_close = true
			"name":
				_remember_name(String(e.get("name", "")))
			"slower":
				_speed.value = maxf(_speed.min_value, _speed.value - 0.15)
				notes.append("Voice speed is now %.2f×. The slider above changes it." % _speed.value)
			"english":
				_english_btn.set_pressed_no_signal(true)
				_english.visible = true
	var tip: String = String(r.get("tip", ""))
	if tip != "":
		notes.append(tip)
	return "\n".join(notes)


## How fast this answer is spoken: slower when you asked them to repeat it.
func _speech_rate(r: Dictionary) -> float:
	for e in r.get("effects", []):
		if String(e.get("type", "")) == "slow":
			return maxf(0.5, _speed.value - 0.25)
	return _speed.value


## The goodbyes are said: the panel closes after a moment, so you hear them.
func _close_soon() -> void:
	_reply_row.visible = false
	_chat_box.visible = false
	_ideas_btn.visible = false
	await get_tree().create_timer(2.8, false).timeout     # false: a pause holds the goodbye (0.9.75)
	if visible:
		_close()


## Their answer to your reply to their line. `side_reply` is their answer to
## what else you said in the same turn; `order` replaces the scripted answer
## when your reply was a real order at their counter.
func _respond(side_reply: Dictionary = {}, order: Dictionary = {}, reaction: Dictionary = {}) -> void:
	var follow: String = _line(ex.followup)
	var follow_en: String = _line(ex.followup_en)
	# The reaction (0.9.81) is the detail reply when the learner named a place, else the followup
	if not reaction.is_empty():
		follow = String(reaction.get("sv", follow))
		follow_en = String(reaction.get("en", follow_en))
	if not order.is_empty():
		follow = String(order.get("sv", follow))
		follow_en = String(order.get("en", follow_en))
	var said: String = follow
	var said_en: String = follow_en
	if not side_reply.is_empty() and String(side_reply.get("sv", "")) != "":
		# Their answer to what you said comes first, then their question, then the followup as a reaction. The
		# followup is inside side_reply (Dialogue.respond places it), so it never comes before the answer (0.9.79).
		said = String(side_reply.get("sv", ""))
		said_en = String(side_reply.get("en", ""))
	_line_sv = said
	_line_en = said_en
	_npc_text.text += "\n[b]%s:[/b] [color=#1F3F7A]%s[/color]" % [npc.name, _speech(said, [])]
	_english.text += "   /   " + said_en
	if ex.has("followup_pictures"):
		_show_pictures(ex.get("pictures", []) + ex.followup_pictures)
	Learner.expose(Content.lemmas_in(follow), [])
	var gain := 3 if npc.get("mood", "") == "grumpy" else 6
	Learner.add_friendship(npc.id, gain)
	Learner.save()
	_refresh_header()
	_st["last_sv"] = said
	_st["last_en"] = said_en
	var notes: PackedStringArray = PackedStringArray()
	for r in [side_reply, order]:
		var reply: Dictionary = r
		if reply.is_empty():
			continue
		var note: String = _apply(reply)
		if note != "":
			notes.append(note)
	if notes.size() > 0:
		_feedback.text += "\n" + "\n".join(notes)
	Voice.speak(said, _speed.value, _npc_voice())
	if ex.has("story"):
		Progress.set_flag(ex.story.flag, ex.story.text)
	if bool(side_reply.get("close", false)) or bool(order.get("close", false)):
		_close_soon()
	# An NPC's goodbye ends the talk once it has been answered (QA cycle 5: "Hej då!" was followed by "Läget?").
	if bool(ex.get("closing", false)):
		_close_soon()


## What a correct answer gives you: a neighbour's vegetables, put in the fridge at home.
## A gift is given once per gift cooldown, so talking again cannot farm it. Returns a
## note for the feedback box, or "".
func _gift_notes(answer: String) -> String:
	var notes := PackedStringArray()
	var low: String = answer.to_lower()
	for g in ex.get("gives", []):
		var when: Array = g.get("when", [])
		var unless: Array = g.get("unless", [])
		var wanted: bool = when.is_empty()
		for w in when:
			if low.contains(String(w)):
				wanted = true
		for u in unless:
			if low.contains(String(u)):
				wanted = false
		if not wanted:
			continue
		if not Life.gift_due(String(ex.get("id", ""))):
			continue
		var id: String = String(g.get("id", ""))
		var n: int = int(g.get("n", 1))
		Life.add_stock(id, n)
		notes.append("%d × %s: in your fridge at home." % [n, Life.name_of(id)])
	return "\n".join(notes)


## The learner is sure their answer was right: accept it now and from now on,
## and save it to a file so the language pack can be improved.
func _accept_mine() -> void:
	if _last_answer.strip_edges() == "" or ex.is_empty():
		return
	if not Learner.data.has("my_replies"):
		Learner.data.my_replies = {}
	var mine: Array = Learner.data.my_replies.get(ex.id, [])
	if not mine.has(_last_answer):
		mine.append(_last_answer)
	Learner.data.my_replies[ex.id] = mine
	Learner.save()
	var f := FileAccess.open("user://answer_reports.txt", FileAccess.READ_WRITE if FileAccess.file_exists("user://answer_reports.txt") else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line("%s\t%s\t%s" % [Time.get_datetime_string_from_system(), ex.id, _last_answer])
		f.close()
	Log.info("Accepted your answer for '%s' and saved it to answer_reports.txt." % ex.id)
	solved = true
	_say_feedback("[color=%s][b]Okay, accepted![/b][/color] Thanks. It will count as correct from now on." % GOOD_FG, "good")
	_respond()
	_set_phase("right")
	_start_chat()


# ------------------------------------------------------------ free talk
## After their line is answered the talk is free: ask them something, order,
## tell them about yourself. They answer in their own words and ask back.
func _start_chat() -> void:
	_in_chat = true
	_task.text = "Keep talking in Swedish: ask %s something, or press «Show ideas» for a hint. «New topic» brings something new to answer." % npc.get("name", "")
	_typed.placeholder_text = "Say it in Swedish"
	_reply_row.visible = true
	_idk_btn.visible = false
	_ideas_btn.visible = true
	_refresh_suggestions()


## The ideas are hidden until the player asks for them (0.9.48), and hidden again as soon as they start to
## type: the point is to remember a reply and type it, not to click one.
func _toggle_ideas() -> void:
	_set_ideas(not _ideas_on)
	_refresh_suggestions()


func _set_ideas(on: bool) -> void:
	_ideas_on = on
	_ideas_btn.text = "Hide ideas" if on else "Show ideas"
	_chat_box.visible = on


func _on_typed_changed(text: String) -> void:
	if text.strip_edges() != "" and _ideas_on:
		_set_ideas(false)


## The ideas you could say right now (see Dialogue.suggestions), each with its English meaning beside it.
## They are only read, not clicked: you type the reply yourself.
func _refresh_suggestions() -> void:
	for c in _chat_box.get_children():
		c.queue_free()
	var l := Label.new()
	l.text = "Ideas: remember one, then type it yourself."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chat_box.add_child(l)
	for idea in Dialogue.suggestions(_st, _talk_ctx()):
		var block := VBoxContainer.new()
		var sv := Label.new()
		sv.text = String(idea.get("sv", ""))
		sv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block.add_child(sv)
		var en := Label.new()
		en.text = "English: %s" % String(idea.get("en", ""))
		en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block.add_child(en)
		_chat_box.add_child(block)
	_chat_box.visible = _ideas_on


## The local language model's address, from Settings (llm_url). Empty = off.
func _model_url() -> String:
	return String(Settings.values.get("llm_url", "")).strip_edges()


## Starts the bundled model server (if the game has its files) and waits until it answers its health check (0.9.87).
## Until then, and whenever it is not there, the talk uses its rules alone.
func _begin_model() -> void:
	if _model_url() == "" or _model_ready or not LocalModel.start():
		return
	_health_tries = 0
	_poll_health()


func _poll_health() -> void:
	if _model_ready or _health == null or _health_tries >= 60:
		return
	_health_tries += 1
	_health.request(_model_url() + "/health")


func _on_health(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		_model_ready = true
		return
	get_tree().create_timer(2.0).timeout.connect(_poll_health)


## The words the learner knows, folded, for checking the model's reply (0.9.86): every form of a lexicon word the
## learner has learned (Learner.knowledge), as Dialogue.words folds them.
func _llm_allowed() -> Dictionary:
	var known: Dictionary = Learner.knowledge()
	var allowed: Dictionary = {}
	for form in Content.form_index:
		for id in Content.form_index[form]:
			if known.has(id):
				for w in str(form).split(" ", false):
					allowed[Dialogue.fold(str(w))] = true
				break
	return allowed


## Sends the talk to an Ollama-style local server (POST /api/chat). If the server
## is missing or slow, the offline answer is used instead.
func _ask_model(you: String, rule: Dictionary) -> void:
	while _history.size() > 12:
		_history.pop_front()
	var body := Dialogue.model_body(String(npc.get("name", "")), _history, String(Settings.values.get("llm_model", "")), _talk_ctx())
	var err := _llm.request(_model_url() + "/v1/chat/completions", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_finish_turn(you, rule)
		return
	_llm_pending = {"you": you, "rule": rule}


func _on_model_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var pending := _llm_pending
	_llm_pending = {}
	if pending.is_empty():
		return
	var content := ""
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		content = LocalModel.reply_text(body)
	# The model's reply is shown only if it passes the checks; otherwise the rules' reply stays (0.9.86)
	if content != "" and not Dialogue.llm_reply_ok(content, _llm_allowed()):
		content = ""
	var rule: Dictionary = pending.get("rule", {})
	if content != "":
		rule = rule.duplicate()
		rule["sv"] = content
		rule["en"] = "(from the local language model, not translated)"
		rule["understood"] = true
		_st["last_sv"] = content
		_st["last_en"] = String(rule["en"])
	_finish_turn(String(pending.get("you", "")), rule)


func _log_chat(you: String, sv: String, en: String) -> void:
	_line_sv = sv
	_line_en = en
	_npc_text.text += "\n[b]You:[/b] %s\n[b]%s:[/b] [color=#1F3F7A]%s[/color]" % [you, npc.name, _speech(sv, [])]
	_english.text += "   /   " + en


func _show_me() -> void:
	used_help = true
	if attempts == 0:
		Learner.record_reply(ex, {"verdict": "wrong", "error_type": "", "best": model}, true, false)
		Learner.push_result(false)
		Progress.add_xp("attempt")
		attempts = 1
	Learner.expose(Content.lemmas_in(model), [])
	_say_feedback("Here's one good way to say it: [b]«%s»[/b]\nNow say it yourself (or type it). Copying a correct answer is real practice." % model, "info")
	Voice.speak(model, _speed.value)
	_typed.text = ""
	_typed.grab_focus()


func _hear_correct() -> void:
	Voice.speak(model, _speed.value)


# -------------------------------------------------------------- shadowing

func _start_shadow() -> void:
	shadow_mode = true
	Clock.activity = "shadowing"
	Learner.data.stats.shadowing = int(Learner.data.stats.get("shadowing", 0)) + 1
	_say_feedback("Listen: [b]«%s»[/b]\nThen say it right away, copying the rhythm and melody. %s" % [
		model, "Press Start speaking when ready." if Voice.stt_ready() else "Say it out loud, then press Keep talking."], "info")
	_set_phase("shadow")
	_idk_btn.visible = false
	_after_row.visible = true
	_next_btn.visible = true
	_next_btn.text = "Keep talking"
	Voice.speak(model, _speed.value)


func _check_shadow(text: String, spoken: bool) -> void:
	var sim := TextUtil.similarity(TextUtil.normalize(text), TextUtil.normalize(model))
	if sim >= 0.8:
		_say_feedback("[color=%s][b]That sounded right![/b][/color] (%s)  Try once more at a faster speed if you like." % [GOOD_FG, "heard: «%s»" % text if spoken else "typed"], "good")
		Progress.add_xp("review")
		if spoken:
			Progress.note("spoken")
	else:
		_say_feedback("[color=%s][b]Close. I heard «%s». Listen again and copy the melody: «%s»[/b][/color]" % [WARN_FG, text, model], "warn")
		Voice.speak(model, _speed.value)


# ------------------------------------------------------------ voice input

func _toggle_speaking() -> void:
	if Voice.recording:
		_speak_btn.text = "Listening..."
		_speak_btn.disabled = true
		Voice.stop_and_transcribe()
	else:
		if Voice.start_recording():
			_speak_btn.text = "Stop and check"
			_say_feedback("[i]Recording... speak now, then press Stop and check.[/i]", "info")


func _on_transcription(text: String, ok: bool, message: String) -> void:
	if not visible:
		return
	_speak_btn.text = "Start speaking"
	_speak_btn.disabled = false
	if not ok:
		_say_feedback("[color=%s]%s[/color]" % [WARN_FG, message], "warn")
		return
	_typed.text = text
	_submit(text, true)


# ---------------------------------------------------------------- misc

func _insert_char(ch: String) -> void:
	_typed.insert_text_at_caret(ch)
	_typed.grab_focus()


func _replay() -> void:
	var last: String = String(_st.get("last_sv", ""))
	if last != "":
		Voice.speak(last, _speed.value, _npc_voice())
	elif not ex.is_empty():
		Voice.speak(_line(ex.npc_line), _speed.value, _npc_voice())


func _on_speed(v: float) -> void:
	_speed_label.text = "%.2f×" % v
	Settings.set_value("voice_rate", v)


func _toggle_english() -> void:
	_english.visible = _english_btn.button_pressed
	if _english_btn.button_pressed and not solved and attempts == 0:
		used_help = true


func _on_word_hover(meta) -> void:
	var s := String(meta)
	if s.begins_with("g:"):
		var bits: PackedStringArray = s.split(":")
		var key: String = String(bits[1]) if len(bits) > 1 else ""
		var tip_id: int = int(bits[2]) if len(bits) > 2 else -1
		_show_tip(_word_tip(key, tip_id))
		return
	var w: Dictionary = Content.word_by_id.get(s, {})
	if not w.is_empty():
		_word_info.text = "%s = %s" % [w.sv, w.en]


## The hint for a word (0.9.95): every meaning it has, then the English of the sentence it is in. "Vad" lists what, how
## (Vad spännande! = How exciting!) and the rest, so the meaning of the sentence is never guessed from one word.
func _word_tip(key: String, tip_id: int) -> String:
	var lines: PackedStringArray = []
	var sens: Array = Content.senses_of(key)
	if len(sens) > 1:
		lines.append("%s — could mean:" % key)
		for i in range(min(len(sens), 6)):
			lines.append("•  " + String(sens[i]))
	elif len(sens) == 1:
		lines.append("%s = %s" % [key, String(sens[0])])
	var en_line: String = String(_tip_en[tip_id]) if tip_id >= 0 and tip_id < len(_tip_en) else ""
	if en_line != "":
		lines.append("In this sentence: " + en_line)
	return "\n".join(lines)


## The English for each sentence of a Swedish text that is the line on screen (0.9.95). The whole English line is used when the
## sentences do not line up; a text that is not the line on screen has no English, so no wrong sentence is shown.
func _sentence_map(text: String) -> Array:
	if _line_en == "" or text != _line_sv:
		return []
	var sv_sents: Array = _split_sentences(_line_sv)
	var en_sents: Array = _split_sentences(_line_en)
	var out: Array = []
	for i in range(len(sv_sents)):
		out.append(String(en_sents[i]) if len(en_sents) == len(sv_sents) else _line_en)
	if len(out) == 0:
		out.append(_line_en)
	return out


## The sentences of a line, each with its end mark (0.9.95).
func _split_sentences(text: String) -> Array:
	var out: Array = []
	var cur: String = ""
	for i in range(len(text)):
		var ch: String = text.substr(i, 1)
		cur += ch
		if ch == "." or ch == "!" or ch == "?":
			if i + 1 >= len(text) or text.substr(i + 1, 1) == " ":
				out.append(cur.strip_edges())
				cur = ""
	if cur.strip_edges() != "":
		out.append(cur.strip_edges())
	return out


## The small tip that follows the mouse while a word is pointed at.
func _show_tip(text: String) -> void:
	if text == "":
		return
	_tip_label.text = text
	var pos := get_global_mouse_position() + Vector2(16, -44)
	var view := get_viewport_rect().size
	if pos.x + 400.0 > view.x:
		pos.x = view.x - 400.0
	_tip.global_position = pos
	_tip.visible = true


## Also called by meta_hover_ended, which passes the link's meta, so the argument is accepted and ignored.
func _hide_tip(_meta: Variant = null) -> void:
	_tip.visible = false


func _refresh_header() -> void:
	_title.text = "Talking with %s  ·  %s" % [npc.get("name", ""), npc.get("role", "")]
	_friend.text = "Friends: %d%%" % Learner.friendship(npc.get("id", ""))


func _close() -> void:
	_hide_tip()
	Voice.stop()
	if Voice.recording:
		Voice.stop_and_transcribe()
	visible = false
	Clock.activity = "explore"
	Learner.save()
	closed.emit()
	if _work_after_close:
		_work_after_close = false
		work_requested.emit(_service)


## Esc leaves the talk. This runs before the answer field: when the field has focus (it does when the talk
## opens) the field took the Esc, so "Leave (Esc)" did nothing until you clicked somewhere else.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
