# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The SFI classroom (Svenska för invandrare = Swedish for immigrants).
## A calm place to learn the phrases of a topic BEFORE using them in town.
##
##   1. Learn: each mini-dialogue is shown with pictures, English, and the new
##      words explained. Listen, then repeat it out loud (shadowing).
##   2. Practise: see the English, try to say the Swedish answer yourself
##      first (output before input), get gentle feedback right away.
## Practised phrases go into spaced repetition, so they come back in town
## at the right time.
extends "res://scripts/ui/ui_window.gd"
const Fonts := preload("res://scripts/core/fonts.gd")

const AnswerChecker := preload("res://scripts/core/answer_checker.gd")
const TextUtil := preload("res://scripts/core/text_util.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

const TEACHER_VOICE := {"gender": "f", "pitch": 1.0}

var lesson_mode := "learn"
var topic := ""
var items: Array = []
var index := 0
var _topics: ItemList
var _topic_ids: Array = []
var _title: Label
var _pictures: HFlowContainer
var _dialogue: RichTextLabel
var _words: RichTextLabel
var _answer_row: HFlowContainer
var _answer: LineEdit
var _speak: Button
var _feedback: RichTextLabel
var _feedback_box: PanelContainer
var _nav: HFlowContainer
var _learn_btn: Button
var _practise_btn: Button
var _answered := false


func _init() -> void:
	super("SFI classroom: learn phrases before you use them", Vector2i(1060, 680))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 560)
	row.add_child(left)
	var lh := Label.new()
	lh.text = "Lessons (one per topic)"
	lh.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	left.add_child(lh)
	_topics = ItemList.new()
	_topics.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_topics.tooltip_text = "Pick a topic. Locked topics open as you level up."
	_topics.item_selected.connect(_on_topic)
	left.add_child(_topics)
	_learn_btn = Button.new()
	_learn_btn.text = "1. Learn the phrases"
	_learn_btn.tooltip_text = "See and hear each phrase with its meaning and pictures. Repeat it out loud."
	_learn_btn.pressed.connect(func(): _start("learn"))
	left.add_child(_learn_btn)
	_practise_btn = Button.new()
	_practise_btn.text = "2. Practise (quiz)"
	_practise_btn.tooltip_text = "Say the Swedish yourself from the English. Mistakes are fine: that's how you learn."
	_practise_btn.pressed.connect(func(): _start("practise"))
	left.add_child(_practise_btn)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	_title = Label.new()
	_title.add_theme_font_override("font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", UiTheme.ACCENT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_title)
	_pictures = HFlowContainer.new()
	right.add_child(_pictures)
	_dialogue = RichTextLabel.new()
	_dialogue.bbcode_enabled = true
	_dialogue.fit_content = true
	_dialogue.add_theme_font_size_override("normal_font_size", 24)
	_dialogue.add_theme_font_size_override("bold_font_size", 24)
	_dialogue.add_theme_font_size_override("italics_font_size", 19)
	right.add_child(_dialogue)
	_words = RichTextLabel.new()
	_words.bbcode_enabled = true
	_words.fit_content = true
	right.add_child(_words)
	_answer_row = HFlowContainer.new()
	right.add_child(_answer_row)
	_answer = LineEdit.new()
	_answer.keep_editing_on_text_submit = true      # Enter sends the answer, and the next one can be typed at once
	_answer.custom_minimum_size = Vector2(320, 0)
	_answer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answer.placeholder_text = "Type in Swedish and press Enter"
	_answer.text_submitted.connect(func(_t): _check(_answer.text, false))
	_answer_row.add_child(_answer)
	for ch in ["å", "ä", "ö"]:
		var b := Button.new()
		b.text = ch
		b.tooltip_text = "Insert the letter " + ch
		b.pressed.connect(_insert.bind(ch))
		_answer_row.add_child(b)
	_speak = Button.new()
	_speak.text = "Speak"
	_speak.pressed.connect(_toggle_speak)
	_answer_row.add_child(_speak)
	var check := Button.new()
	check.text = "Check"
	check.pressed.connect(func(): _check(_answer.text, false))
	_answer_row.add_child(check)
	# Feedback on a soft tinted box with dark, bold text (easy to read)
	_feedback_box = PanelContainer.new()
	_feedback_box.visible = false
	right.add_child(_feedback_box)
	_feedback = RichTextLabel.new()
	_feedback.bbcode_enabled = true
	_feedback.fit_content = true
	_feedback.add_theme_color_override("default_color", Color("#1B1B1B"))
	_feedback.add_theme_font_size_override("normal_font_size", 21)
	_feedback.add_theme_font_size_override("bold_font_size", 21)
	_feedback.add_theme_font_override("bold_font", Fonts.load_font("res://assets/fonts/FreeSerifBold.ttf"))
	_feedback_box.add_child(_feedback)
	_nav = HFlowContainer.new()
	right.add_child(_nav)
	Voice.transcription_ready.connect(_on_transcription)
	visibility_changed.connect(_on_closed)


func start() -> void:
	_fill_topics()
	if _topic_ids.size() > 0 and topic == "":
		_topics.select(0)
		_on_topic(0)
	elif topic != "":
		_show_overview()
	open()


func _fill_topics() -> void:
	_topics.clear()
	_topic_ids.clear()
	var unlocked := Progress.unlocked_topics()
	for n in Content.skill_nodes:
		var list := _items_for(n.id)
		if list.is_empty():
			continue
		var done := 0
		for e in list:
			if Learner.data.get("class_passed", {}).has(e.id):
				done += 1
		var open_now := unlocked.has(n.id)
		var label := "%s   (%d/%d practised)" % [n.title, done, list.size()] if open_now else "%s   (level %d)" % [n.title, int(n.level)]
		var idx := _topics.add_item(label)
		_topics.set_item_disabled(idx, not open_now)
		_topics.set_item_tooltip(idx, n.tip if open_now else "Unlocks at level %d." % int(n.level))
		_topic_ids.append(n.id)


func _items_for(topic_id: String) -> Array:
	return Content.exchanges.filter(func(e): return e.topic == topic_id)


func _on_topic(i: int) -> void:
	topic = _topic_ids[i]
	items = _items_for(topic)
	_show_overview()


func _show_overview() -> void:
	_clear()
	_title.text = "Lesson: %s" % Progress.node_title(topic)
	var lines: PackedStringArray = []
	for e in items:
		lines.append("• %s  [i]%s[/i]" % [_reply(e), e.model_reply_en.replace("{me}", _me())])
	_dialogue.text = "[b]Eva:[/b] Hej! Today we learn %d useful phrases. First press [b]1. Learn the phrases[/b], then [b]2. Practise[/b].\n\n%s" % [items.size(), "\n".join(lines)]
	_answer_row.visible = false


func _start(m: String) -> void:
	if items.is_empty():
		return
	lesson_mode = m
	index = 0
	_show_item()


func _speaker_name(e: Dictionary) -> String:
	if e.npc == "any":
		return "Eva"
	return String(Content.npc(e.npc).get("name", "Eva"))


func _line(e: Dictionary) -> String:
	return String(e.npc_line).replace("{npc}", _speaker_name(e))


func _reply(e: Dictionary) -> String:
	return String(e.model_reply).replace("{me}", _me())


func _me() -> String:
	var n := String(Storage.get_doc("character").get("name", "Alex"))
	return n if n != "" else "Alex"


func _show_item() -> void:
	_clear()
	if index >= items.size():
		_title.text = "Well done! Lesson finished: %s" % Progress.node_title(topic)
		_dialogue.text = ("[b]Eva:[/b] Bra jobbat! [i](Good job!)[/i]\n\nNow go and use these phrases in town. " +
			"People there will say them too, and you'll recognise them.") if lesson_mode == "practise" else \
			"[b]Eva:[/b] Toppen! Now try [b]2. Practise[/b] to say them yourself."
		_nav_button("Back to the lesson list", "", func(): _show_overview())
		_fill_topics()
		return
	var e: Dictionary = items[index]
	_title.text = "%s · phrase %d of %d · %s" % [Progress.node_title(topic), index + 1, items.size(), "Learn" if lesson_mode == "learn" else "Practise"]
	for key in e.get("pictures", []):
		var tex := Content.picture(key)
		if tex:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(72, 72)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_pictures.add_child(tr)
	var who := _speaker_name(e)
	var line := _line(e)
	var reply := _reply(e)
	var line_en := String(e.npc_line_en).replace("{npc}", who)
	var reply_en := String(e.model_reply_en).replace("{me}", _me())
	if lesson_mode == "learn":
		_dialogue.text = "[b]%s:[/b] %s\n      [i]%s[/i]\n[b]You:[/b] %s\n      [i]%s[/i]" % [who, line, line_en, reply, reply_en]
		_words.text = _word_notes(line + " " + reply)
		var lemmas := Content.lemmas_in(line + " " + reply)
		var known := Learner.knowledge()
		Learner.expose(lemmas, lemmas.filter(func(id): return not known.has(id)))
		Voice.speak(line, -1.0, TEACHER_VOICE)
		_nav_button("Hear %s's line" % who, "Play the first line again.", func(): Voice.speak(line, -1.0, TEACHER_VOICE))
		_nav_button("Hear the answer", "Play the answer. Then say it out loud yourself, copying the melody.", func(): Voice.speak(reply))
		_nav_button("Next phrase", "Go on to the next phrase.", _advance)
		_answer_row.visible = true
		_answer.placeholder_text = "Optional: type or say the answer to practise it"
	else:
		_dialogue.text = "[b]%s:[/b] %s\n      [i]%s[/i]\n[b]You:[/b] [i]%s[/i]  →  in Swedish?" % [who, line, line_en, reply_en]
		Voice.speak(line, -1.0, TEACHER_VOICE)
		_answered = false
		_answer_row.visible = true
		_answer.placeholder_text = "Say or type the answer in Swedish"
		_nav_button("I don't know: show me", "See and hear the answer, then try saying it.", _reveal)
	_speak.disabled = not Voice.stt_ready()
	_speak.tooltip_text = "Press, speak, press again." if Voice.stt_ready() else "Speech recognition isn't set up (Help > Voice setup). Type instead."
	_answer.grab_focus()


## Short list of the words in a phrase with their meanings (new ones first).
func _word_notes(text: String) -> String:
	var known := Learner.knowledge()
	var parts: PackedStringArray = []
	for id in Content.lemmas_in(text):
		var w: Dictionary = Content.word_by_id.get(id, {})
		if w.is_empty():
			continue
		var s := "%s = %s" % [w.sv, w.en]
		parts.append(("[color=#B03A2E][b]%s[/b][/color]" % s) if not known.has(id) else s)
	return "[b]Words:[/b] " + "  ·  ".join(parts) if parts.size() > 0 else ""


func _check(text: String, spoken: bool) -> void:
	if index >= items.size():
		return
	var e: Dictionary = items[index]
	var reply := _reply(e)
	var res := AnswerChecker.check(text, e.replies + Learner.data.get("my_replies", {}).get(e.id, []), reply, Content.form_index)
	if res.verdict == "empty":
		_say("[color=#6B3500]%s[/color]" % res.message, "warn")
		return
	var ok := AnswerChecker.is_success(res)
	var heard := ("You said: «%s»\n" % text) if spoken else ""
	if lesson_mode == "practise" and not _answered:
		_answered = true
		Learner.record_reply(e, res, false, spoken)
		Learner.push_result(ok)
		Progress.add_xp("correct" if ok else "attempt")
		if spoken:
			Clock.add_spoken_reply()
		if ok:
			if not Learner.data.has("class_passed"):
				Learner.data.class_passed = {}
			Learner.data.class_passed[e.id] = true
			Learner.save()
	if ok:
		Sfx.play("correct")
		_say("%s[color=#14501A][b]%s[/b][/color]" % [heard, res.message], "good")
		if lesson_mode == "practise":
			_clear_nav()
			_nav_button("Next phrase", "", _advance)
	else:
		Sfx.play("wrong")
		_say("%s[color=#6B3500][b]%s[/b][/color]" % [heard, res.message], "warn")
		Voice.speak(String(res.best))
		if lesson_mode == "practise":
			_clear_nav()
			_nav_button("Try again", "", func(): _say("", ""))
			_nav_button("Next phrase", "This phrase will come back soon for review.", _advance)


func _reveal() -> void:
	var e: Dictionary = items[index]
	var reply := _reply(e)
	_say("The answer: [b]«%s»[/b]. Now say it yourself (or type it)." % reply, "info")
	Voice.speak(reply)
	if not _answered:
		_answered = true
		Learner.record_reply(e, {"verdict": "wrong", "error_type": "", "best": reply}, true, false)
		Learner.push_result(false)


func _advance() -> void:
	index += 1
	_show_item()


func _clear() -> void:
	for c in _pictures.get_children():
		c.queue_free()
	_dialogue.text = ""
	_words.text = ""
	_say("", "")
	_answer.text = ""
	_clear_nav()


func _clear_nav() -> void:
	for c in _nav.get_children():
		c.queue_free()


func _nav_button(text: String, tip: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	_nav.add_child(b)


func _insert(ch: String) -> void:
	_answer.insert_text_at_caret(ch)
	_answer.grab_focus()


func _toggle_speak() -> void:
	if Voice.recording:
		_speak.text = "Speak"
		Voice.stop_and_transcribe()
	elif Voice.start_recording():
		_speak.text = "Stop"


func _on_transcription(text: String, ok: bool, msg: String) -> void:
	if not visible:
		return
	if not ok:
		_say(msg, "warn")
		return
	_answer.text = text
	_check(text, true)


## However the window is closed, the microphone goes off.
func _on_closed() -> void:
	if not visible:
		Voice.cancel_recording()
		_speak.text = "Speak"


## kind: "good", "warn", "info"; empty text hides the box.
func _say(bbcode: String, kind: String) -> void:
	_feedback.text = bbcode
	_feedback_box.visible = bbcode != ""
	var bg := Color("#E8EEF8")
	var border := Color("#2F5DA8")
	if kind == "good":
		bg = Color("#E3F1E4")
		border = Color("#2E7D32")
	elif kind == "warn":
		bg = Color("#FFF0DC")
		border = Color("#B5651D")
	var sb := UiTheme.box(bg, border, 0, 4, 12, 8)
	sb.border_width_left = 5
	_feedback_box.add_theme_stylebox_override("panel", sb)
