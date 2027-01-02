# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Placement test window. Finds your level so you don't start from scratch.
extends "res://scripts/ui/ui_window.gd"

signal finished(result: Dictionary)

const PlacementTest := preload("res://scripts/core/placement.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var test
var test_mode := "placement"     # or "level_test" (testing centre)
var _info: RichTextLabel
var _prompt: Label
var _progress: ProgressBar
var _options: VBoxContainer
var _answer_row: HBoxContainer
var _answer: LineEdit
var _play: Button
var _footer: HBoxContainer
var _result: Dictionary = {}
var _debug_force: Array = []      # debug builds only: a fixed first question (see _debug_hon)


func _init() -> void:
	super("Placement test", Vector2i(760, 600))
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	body.add_child(_info)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(0, 22)
	_progress.show_percentage = false
	_progress.tooltip_text = "How far through the test you are. It stops early when it has found your level."
	body.add_child(_progress)
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", 30)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_prompt)
	_play = Button.new()
	_play.text = "Play the word again"
	_play.tooltip_text = "Hear the word again. You can play it as often as you like."
	_play.pressed.connect(_play_word)
	body.add_child(_play)
	_options = VBoxContainer.new()
	body.add_child(_options)
	_answer_row = HBoxContainer.new()
	body.add_child(_answer_row)
	_answer = LineEdit.new()
	_answer.keep_editing_on_text_submit = true      # Enter sends the answer, and the next one can be typed at once
	_answer.placeholder_text = "Type the Swedish word (or leave empty if you don't know)"
	_answer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answer.text_submitted.connect(func(_t): _submit_typed())
	_answer_row.add_child(_answer)
	for ch in ["å", "ä", "ö"]:
		var b := Button.new()
		b.text = ch
		b.tooltip_text = "Insert the letter " + ch
		b.pressed.connect(_insert.bind(ch))
		_answer_row.add_child(b)
	var ok := Button.new()
	ok.text = "Check"
	ok.pressed.connect(_submit_typed)
	_answer_row.add_child(ok)
	var dunno := Button.new()
	dunno.text = "I don't know"
	dunno.tooltip_text = "Honest answers give the most accurate level."
	dunno.pressed.connect(func(): _submit(""))
	_answer_row.add_child(dunno)
	_footer = HBoxContainer.new()
	body.add_child(_footer)


func start(level_test: bool = false) -> void:
	test_mode = "level_test" if level_test else "placement"
	title = "Level test at the Språkcentrum" if level_test else "Placement test"
	_clear_footer()
	_prompt.text = ""
	_play.visible = false
	_options.visible = false
	_answer_row.visible = false
	_progress.visible = false
	if level_test:
		_info.text = ("[b]Karin:[/b] Hej! Välkommen till Språkcentrum.\n\n" +
			"This short test checks which everyday words you can understand and say. " +
			"This is your weekly test. It sets your step on the ladder (A1.0 to C2.20) and is due every seven days. Passing a higher band also gives bonus XP.\n\n" +
			"Take your time. There's no timer.")
	else:
		_info.text = ("[b]Welcome![/b] Let's find your Swedish level so you don't repeat what you already know.\n\n" +
			"• About 5–20 short questions; it stops as soon as it knows your level.\n" +
			"• Some questions play a word out loud, some show it, some ask you to say or type it.\n" +
			"• [b]Choose \"I don't know\" instead of guessing[/b]. Guessing makes the result less accurate.\n" +
			"• There is no timer.\n\nIf you have never studied Swedish, choose \"I'm a complete beginner\".")
	_footer_button("Start the test", "Begin. You can stop at any time; nothing is lost.", _begin)
	if not level_test:
		_footer_button("I'm a complete beginner", "Skip the test and start with the most common everyday words in our starter set, used in short phrases.", _beginner)
	# A developer's button for checking the near-miss rule. It is off for players, even in a debug build; a developer turns it
	# on with LINGUAROAM_DEV_TOOLS=1 in the environment (0.9.95).
	if OS.get_environment("LINGUAROAM_DEV_TOOLS") == "1" and not level_test:
		_footer_button("Debug: typed 'she'", "Development only. Starts with the question 'she' (hon) to type, to check the near-miss rule.", _debug_hon)
	open()


func _begin() -> void:
	test = PlacementTest.new(Content.words, 5)
	if not _debug_force.is_empty():
		test.force_next(String(_debug_force[0]), String(_debug_force[1]))
		_debug_force = []
	if test_mode == "level_test" and Learner.data.placement.has("known_rank"):
		# Start the level test one band below your current level.
		var kr := int(Learner.data.placement.known_rank)
		for i in test.bands.size():
			if int(test.bands[i][test.bands[i].size() - 1].rank) >= kr:
				test.band = maxi(0, i - 1)
				break
	Clock.activity = "placement"
	_clear_footer()
	_info.text = ""
	_progress.visible = true
	_progress.max_value = test.total_questions_estimate()
	_next()


## Development build only: the first question is 'hon' (she), to be typed as produce.
func _debug_hon() -> void:
	_debug_force = ["hon", "produce"]
	_begin()


func _beginner() -> void:
	test = PlacementTest.new(Content.words, 5)
	test.skip_as_beginner()
	_show_result()


func _next() -> void:
	var q: Dictionary = test.next_question()
	if q.is_empty():
		_show_result()
		return
	_progress.value = test.results.size()
	for c in _options.get_children():
		c.queue_free()
	var w: Dictionary = q.word
	match q.kind:
		"read":
			_prompt.text = "What does “%s” mean?" % w.sv
			Voice.speak(w.sv)
		"listen":
			_prompt.text = "Listen. What does the word mean?"
			Voice.speak(w.sv)
		"produce":
			_prompt.text = "How do you say “%s” in Swedish?" % w.en
	_play.visible = q.kind != "produce"
	_options.visible = q.kind != "produce"
	_answer_row.visible = q.kind == "produce"
	if q.kind == "listen" and not Voice.has_voice():
		_prompt.text = "What does “%s” mean? (no voice installed, so it's shown)" % w.sv
	if q.kind == "produce":
		_answer.text = ""
		_answer.grab_focus()
	else:
		for opt in q.options:
			var b := Button.new()
			b.text = opt
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(_submit.bind(opt))
			_options.add_child(b)
		var idk := Button.new()
		idk.text = "I don't know"
		idk.tooltip_text = "Honest answers give the most accurate level."
		idk.pressed.connect(_submit.bind(""))
		_options.add_child(idk)


func _insert(ch: String) -> void:
	_answer.insert_text_at_caret(ch)
	_answer.grab_focus()


func _play_word() -> void:
	if test and not test.question.is_empty():
		Voice.speak(test.question.word.sv)


func _submit_typed() -> void:
	_submit(_answer.text)


func _submit(ans: String) -> void:
	if test == null or test.question.is_empty():
		return
	test.submit(ans)
	_next()


func _show_result() -> void:
	_result = test.result()
	_prompt.text = ""
	_play.visible = false
	_options.visible = false
	_answer_row.visible = false
	_progress.visible = false
	var kr: int = _result.known_rank
	if test_mode == "level_test":
		var before := int(Learner.data.placement.get("known_rank", 0))
		if kr > before:
			_info.text = "[b]Grattis![/b] (Congratulations!)\n\nYou passed a higher band. Certified level: [b]%s[/b]." % _result.cefr
		else:
			_info.text = "Your level is still [b]%s[/b]. Keep talking to people in town and try again soon. Plateaus are normal: they're when your brain consolidates." % Learner.data.placement.get("cefr", _result.cefr)
	elif kr == 0:
		_info.text = ("[b]Starting fresh.[/b]\n\nYou'll start with the most common everyday words, always inside short phrases, " +
			"with pictures and context. Each conversation adds only one or two new words at a time.")
	else:
		# QA cycle 4: no word count here. known_rank is a frequency-rank cutoff (900), not how many words
		# the game holds (287), so a number here overstated what was marked as known.
		_info.text = ("[b]Estimated level: %s[/b]\n\nYou already seem to know the most common words in our starter set. " +
			"They've been marked as known (with spaced reviews over the next days to make sure). " +
			"Words you missed will come up in conversations first.") % _result.cefr
	_footer_button("Continue", "Close this window and go to town.", _done)


func _done() -> void:
	hide()
	Clock.activity = "explore"
	finished.emit(_result)


func _footer_button(text: String, tip: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	_footer.add_child(b)


func _clear_footer() -> void:
	for c in _footer.get_children():
		c.queue_free()
