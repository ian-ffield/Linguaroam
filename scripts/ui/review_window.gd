# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Spaced-repetition review, always inside a real sentence from town.
## Output first: you see the meaning and the sentence with a gap, and you try
## to say or type the missing word before you see the answer.
extends "res://scripts/ui/ui_window.gd"

const Srs := preload("res://scripts/core/srs.gd")
const TextUtil := preload("res://scripts/core/text_util.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var queue: Array = []
var current := ""
var current_sentence := ""
var current_form := ""
var current_sentence_en := ""
var _done := 0
var _status: Label
var _pic: TextureRect
var _meaning: Label
var _sentence: RichTextLabel
var _answer: LineEdit
var _feedback: RichTextLabel
var _buttons: HBoxContainer
var _speak: Button


func _init() -> void:
	super("Review", Vector2i(720, 560))
	_status = Label.new()
	body.add_child(_status)
	_pic = TextureRect.new()
	_pic.custom_minimum_size = Vector2(110, 110)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	body.add_child(_pic)
	_meaning = Label.new()
	_meaning.add_theme_font_size_override("font_size", 22)
	body.add_child(_meaning)
	_sentence = RichTextLabel.new()
	_sentence.bbcode_enabled = true
	_sentence.fit_content = true
	_sentence.add_theme_font_size_override("normal_font_size", 28)
	_sentence.add_theme_font_size_override("bold_font_size", 28)
	body.add_child(_sentence)
	var row := HBoxContainer.new()
	_answer = LineEdit.new()
	_answer.keep_editing_on_text_submit = true      # Enter sends the answer, and the next one can be typed at once
	_answer.placeholder_text = "Type the missing word and press Enter"
	_answer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answer.text_submitted.connect(func(_t): _check(_answer.text, false))
	row.add_child(_answer)
	for ch in ["å", "ä", "ö"]:
		var b := Button.new()
		b.text = ch
		b.tooltip_text = "Insert the letter " + ch
		b.pressed.connect(_insert.bind(ch))
		row.add_child(b)
	_speak = Button.new()
	_speak.text = "Say it"
	_speak.pressed.connect(_toggle_speak)
	row.add_child(_speak)
	var check := Button.new()
	check.text = "Check"
	check.pressed.connect(func(): _check(_answer.text, false))
	row.add_child(check)
	var show_btn := Button.new()
	show_btn.text = "Show answer"
	show_btn.tooltip_text = "See the answer. The word will come back sooner so you can learn it."
	show_btn.pressed.connect(func(): _check("", false))
	row.add_child(show_btn)
	body.add_child(row)
	_feedback = RichTextLabel.new()
	_feedback.bbcode_enabled = true
	_feedback.fit_content = true
	body.add_child(_feedback)
	_buttons = HBoxContainer.new()
	body.add_child(_buttons)
	Voice.transcription_ready.connect(_on_transcription)
	visibility_changed.connect(_on_closed)


func start(bedtime: bool = false) -> void:
	title = "Before-bed review (today's new words)" if bedtime else "Review due words"
	queue = Learner.new_today.duplicate() if bedtime else Learner.due_lemmas()
	queue = queue.filter(func(id): return Content.word_by_id.has(id))
	queue.shuffle()
	_done = 0
	Clock.activity = "review"
	_speak.disabled = not Voice.stt_ready()
	_speak.tooltip_text = "Say the word out loud, then press again." if Voice.stt_ready() else "Speech recognition isn't set up. Type instead (Help > Voice setup)."
	open()
	_next()


func _next() -> void:
	for c in _buttons.get_children():
		c.queue_free()
	_feedback.text = ""
	_answer.text = ""
	if queue.is_empty():
		current = ""
		_pic.texture = null
		_meaning.text = ""
		_sentence.text = ("[b]All done![/b] %d words reviewed. Sleeping after reviewing helps your brain keep them." % _done) if _done > 0 \
			else "Nothing is due right now. Words come back when they're about to be forgotten. Go talk to people in town!"
		_status.text = ""
		var close := Button.new()
		close.text = "Close"
		close.pressed.connect(hide)
		_buttons.add_child(close)
		Clock.activity = "explore"
		return
	current = queue.pop_front()
	var w: Dictionary = Content.word_by_id[current]
	_status.text = "%d left" % (queue.size() + 1)
	_pic.texture = Content.picture(w.get("pic", ""))
	_meaning.text = "Meaning: " + w.en
	_find_sentence(w)
	_sentence.text = current_sentence.replace(current_form, "[b]_____[/b]") if current_form != "" else "[b]_____[/b]"
	_answer.grab_focus()


## Finds a sentence from town that uses this word, and which form it uses.
func _find_sentence(w: Dictionary) -> void:
	current_sentence = ""
	current_sentence_en = ""
	current_form = w.sv
	for e in Content.exchanges:
		var pairs := [[e.model_reply, e.get("model_reply_en", "")], [e.followup, e.followup_en], [e.npc_line, e.npc_line_en]]
		for pair in pairs:
			var text: String = pair[0]
			if text.contains("{me}"):
				continue
			var t: String = text.replace("{npc}", "Astrid")
			for raw in t.split(" "):
				var core := TextUtil.normalize(raw)
				if w.forms.has(core):
					current_sentence = t
					current_sentence_en = String(pair[1]).replace("{npc}", "Astrid")
					# keep the original capitalisation of the word in the sentence
					current_form = raw.rstrip(".,!?").lstrip("¿¡")
					return
	current_sentence = current_form


func _check(text: String, spoken: bool) -> void:
	if current == "":
		return
	var w: Dictionary = Content.word_by_id[current]
	var u := TextUtil.normalize(text)
	var ok := false
	for f in w.forms:
		if not u.is_empty() and TextUtil.similarity(u, TextUtil.normalize(f)) >= 0.8:
			ok = true
	var full := current_sentence
	_sentence.text = full.replace(current_form, "[color=#2E7D32][b]%s[/b][/color]" % current_form)
	Voice.speak(full)
	for c in _buttons.get_children():
		c.queue_free()
	var meaning := ("\n[i]The sentence means: %s[/i]" % current_sentence_en) if current_sentence_en != "" else ""
	if ok:
		Sfx.play("correct")
		Progress.note("review")
		_feedback.text = "[color=#14501A][b]Right![/b][/color] %s%s" % [("You said: «%s»" % text) if spoken else "", meaning]
		_grade_button("Next", "Go on. This word will come back later.", Srs.GOOD)
		_grade_button("That was easy", "Show this word less often.", Srs.EASY)
		_grade_button("That was hard", "Show it a bit sooner.", Srs.HARD)
	else:
		Sfx.play("wrong")
		_feedback.text = "The word is [b]%s[/b] (%s). It will come back in a few minutes so it sticks.%s" % [current_form, w.en, meaning]
		_grade_button("Next", "Go on.", Srs.AGAIN)


func _grade_button(text: String, tip: String, grade: int) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(_grade.bind(grade))
	_buttons.add_child(b)


func _grade(grade: int) -> void:
	Learner.record_review(current, grade)
	Progress.add_xp("review")
	_done += 1
	if grade == Srs.AGAIN:
		queue.append(current)    # see it again in this session too
	_next()


func _insert(ch: String) -> void:
	_answer.insert_text_at_caret(ch)
	_answer.grab_focus()


func _toggle_speak() -> void:
	if Voice.recording:
		_speak.text = "Say it"
		Voice.stop_and_transcribe()
	elif Voice.start_recording():
		_speak.text = "Stop"


func _on_transcription(text: String, ok: bool, msg: String) -> void:
	if not visible:
		return
	if not ok:
		_feedback.text = msg
		return
	_answer.text = text
	_check(text, true)


## However the window is closed, the microphone goes off and the lesson is over.
func _on_closed() -> void:
	if not visible:
		Voice.cancel_recording()
		_speak.text = "Say it"
		Clock.activity = "explore"
