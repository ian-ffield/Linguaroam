# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Headless unit tests for the learning engine.
## Run from the project folder:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 = all passed.
extends SceneTree

const TextUtil := preload("res://scripts/core/text_util.gd")
const Srs := preload("res://scripts/core/srs.gd")
const AnswerChecker := preload("res://scripts/core/answer_checker.gd")
const LessonPicker := preload("res://scripts/core/lesson_picker.gd")
const PlacementTest := preload("res://scripts/core/placement.gd")
const SideTalk := preload("res://scripts/core/side_talk.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const TownLook := preload("res://scripts/world/town_look.gd")
const Dates := preload("res://scripts/core/dates.gd")
const City := preload("res://scripts/world/city.gd")

var passed := 0
var failed := 0


func _init() -> void:
	_test_text()
	_test_srs()
	_test_checker()
	_test_picker()
	_test_placement()
	_test_content_pack()
	_test_side_talk()
	_test_dialog_contrast()
	_test_shop_signs()
	_test_dates()
	_test_town_looks()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


func _test_text() -> void:
	check(TextUtil.normalize("  Hej, Jag heter Anna!  ") == "hej jag heter anna", "normalize strips punctuation and case")
	check(TextUtil.normalize("Var finns mjölken?") == "var finns mjölken", "normalize keeps å ä ö")
	check(TextUtil.levenshtein("kaffe", "kafe") == 1, "levenshtein chars")
	check(TextUtil.levenshtein(["a", "b"], ["b", "a"]) == 2, "levenshtein arrays")
	check(TextUtil.similarity("abc", "abc") == 1.0, "similarity identical")
	check(TextUtil.pattern_regex("Jag heter *").search("jag heter anna maria") != null, "wildcard matches names")
	check(TextUtil.pattern_regex("Jag heter *").search("jag heter") == null, "wildcard needs a word")


func _test_srs() -> void:
	var t := 1_000_000.0
	var c := Srs.new_card(t)
	check(Srs.is_due(c, t), "new card is due")
	c = Srs.review(c, Srs.GOOD, t)
	check(is_equal_approx(c.interval, 0.25), "first success: same-day review (before sleep)")
	c = Srs.review(c, Srs.GOOD, t + 0.25 * Srs.DAY)
	check(is_equal_approx(c.interval, 2.0), "second success: 2 days")
	var before: float = c.interval
	c = Srs.review(c, Srs.GOOD, t + 3 * Srs.DAY)
	check(c.interval > before * 2.0, "intervals grow")
	var lapsed := Srs.review(c, Srs.AGAIN, t + 10 * Srs.DAY)
	check(lapsed.interval < 0.01 and lapsed.lapses == 1, "forgotten card comes back in minutes")
	check(lapsed.ease < c.ease, "forgetting lowers ease")
	check(absf(Srs.retrievability(c, c.due) - 0.9) < 0.001, "retrievability is 0.9 at due time")


func _test_checker() -> void:
	var acc := ["En kaffe, tack.", "Ett te, tack.", "Kan jag betala med kort?"]
	check(AnswerChecker.check("en kaffe tack", acc, acc[0]).verdict == "correct", "exact (no punctuation) is correct")
	check(AnswerChecker.check("En kafe, tack", acc, acc[0]).verdict == "close", "small spelling slip is accepted")
	var g := AnswerChecker.check("En te, tack", acc, acc[0])
	check(g.verdict == "wrong" and g.error_type == "gender", "en/ett mix-up detected")
	var wo := AnswerChecker.check("Jag kan betala med kort?", acc, acc[2], {}, {"strict": true})
	check(wo.verdict == "wrong" and wo.error_type == "word_order", "word order detected")
	check(AnswerChecker.is_success(AnswerChecker.check("En kaffe", acc, acc[0])), "missing 'tack' is accepted")
	check(AnswerChecker.check("Ja, en kaffe tack", acc, acc[0]).verdict == "correct", "polite filler words are fine")
	var vocab := {"jag": true, "vill": true, "gärna": true, "ha": true, "en": true, "kaffe": true, "tack": true, "inte": true}
	check(AnswerChecker.check("Jag vill gärna ha en kaffe, tack", ["Jag vill ha en kaffe, tack."], "Jag vill ha en kaffe, tack.", vocab).verdict == "alt", "extra known word is another valid way")
	check(not AnswerChecker.is_success(AnswerChecker.check("Jag vill inte ha en kaffe", ["Jag vill ha en kaffe, tack."], "Jag vill ha en kaffe, tack.", vocab)), "'inte' changes the meaning")
	check(AnswerChecker.check("En te, tack", ["Ett te, tack.", "Te, tack."], "Ett te, tack.").error_type == "gender", "gender caught before lenient matching")
	var miss := AnswerChecker.check("Kan jag betala kort", acc, acc[2])
	check(miss.verdict != "correct", "missing word not marked correct")
	check(AnswerChecker.check("", acc, acc[0]).verdict == "empty", "empty answer")
	var ty := AnswerChecker.check("Tak!", ["Tack!"], "Tack!")
	check(ty.verdict == "close" and ty.message.contains("tack"), "one-letter typo is pointed out, not wrong")
	check(AnswerChecker.check("Ja garna", ["Ja, gärna!"], "Ja, gärna!").verdict == "close", "missing å/ä/ö dots is a typo")
	check(AnswerChecker.check("Hej jag heter Kim", ["Hej, jag heter *"], "Hej, jag heter Alex.").verdict == "correct", "wildcard reply")
	check(AnswerChecker.check("Pizza", acc, acc[0], {}, {"strict": true}).error_type == "vocab", "unrelated answer is a vocab error")


func _test_picker() -> void:
	var form_index := {"hej": ["hej"], "vill": ["vilja"], "du": ["du"], "ha": ["ha"], "kaffe": ["kaffe"],
		"en": ["en"], "tack": ["tack"], "te": ["te"], "ett": ["ett"], "jag": ["jag"]}
	var exs := [
		{"id": "a", "npc": "x", "topic": "cafe", "npc_line": "Hej! Vill du ha kaffe?", "model_reply": "En kaffe, tack.", "pictures": ["kaffe"], "skills": ["food"]},
		{"id": "b", "npc": "x", "topic": "cafe", "npc_line": "Vill du ha te?", "model_reply": "Ett te, tack.", "pictures": [], "skills": ["grammar_gender"]},
		{"id": "c", "npc": "x", "topic": "locked", "npc_line": "Hej", "model_reply": "Hej", "pictures": [], "skills": []},
	]
	var known := {"hej": true, "vilja": true, "du": true, "ha": true, "en": true, "tack": true, "ett": true, "jag": true}
	var ctx := {"knowledge": known, "due": {}, "weak": {}, "recent": [], "max_new": 1, "friendship": 0,
		"unlocked_topics": {"cafe": true}, "pictures_for": {"kaffe": "kaffe"}, "form_index": form_index, "names": {}}
	var pick := LessonPicker.pick(exs, ctx)
	check(not pick.is_empty() and pick.exchange.id == "a", "prefers the n+1 line whose new word has a picture")
	check(pick.new_words == ["kaffe"], "exactly one new word")
	ctx.weak = {"grammar_gender": 1.0}
	known["kaffe"] = true
	known["te"] = true
	ctx.max_new = 0
	pick = LessonPicker.pick(exs, ctx)
	check(pick.exchange.id == "b", "weak skill gets extra practice")
	ctx.recent = ["b"]
	pick = LessonPicker.pick(exs, ctx)
	check(pick.exchange.id == "a", "just-used line is avoided")
	check(LessonPicker.score(exs[2], ctx).eligible == false, "locked topic is never chosen")
	check(LessonPicker.allowed_new_words(100, 10, 0.9, 200) == 0, "over the 5% budget: no new words")
	check(LessonPicker.allowed_new_words(100, 2, 0.99, 200) == 2, "too easy: stretch")
	check(LessonPicker.allowed_new_words(100, 2, 0.9, 200) == 1, "normal: one new word")
	check(LessonPicker.allowed_new_words(0, 0, 0.5, 3) == 1, "beginner bootstrap")


func _test_placement() -> void:
	var words: Array = []
	for i in 100:
		words.append({"id": "w%d" % i, "sv": "ord%d" % i, "forms": ["ord%d" % i], "en": "meaning %d" % i, "pos": "noun", "rank": i + 1})
	# A learner who knows the first 60 words
	var t := PlacementTest.new(words, 5, 42)
	var guard := 0
	while not t.finished and guard < 100:
		guard += 1
		var q: Dictionary = t.next_question()
		if q.is_empty():
			break
		var knows: bool = int(q.word.rank) <= 60
		if q.kind == "produce":
			t.submit(q.word.sv if knows else "")
		else:
			t.submit(q.word.en if knows else "")
	var r := t.result()
	check(r.known_rank >= 40 and r.known_rank <= 60, "placement finds roughly the right level (got %d)" % r.known_rank)
	check(r.questions <= 20, "placement is short (%d questions)" % r.questions)
	var b := PlacementTest.new(words, 5, 1)
	b.skip_as_beginner()
	check(b.result().known_rank == 0, "beginner skip")
	# A total beginner who answers "I don't know" stops quickly
	var z := PlacementTest.new(words, 5, 3)
	guard = 0
	while not z.finished and guard < 100:
		guard += 1
		if z.next_question().is_empty():
			break
		z.submit("")
	check(z.result().known_rank == 0 and z.results.size() <= 6, "beginner test ends fast")


## Every accepted reply in the language pack must be accepted by the checker,
## and every exchange must have something in its line the learner can learn from.
func _test_content_pack() -> void:
	var f := FileAccess.open("res://data/sv/exchanges.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var bad := 0
	for e in data.exchanges:
		for r in e.replies:
			var probe: String = String(r).replace("*", "Kim")
			if not AnswerChecker.is_success(AnswerChecker.check(probe, e.replies, e.model_reply)):
				bad += 1
				print("  reply not accepted: %s / %s" % [e.id, r])
		if not AnswerChecker.is_success(AnswerChecker.check(e.model_reply, e.replies, e.model_reply)):
			bad += 1
			print("  model reply not accepted: %s" % e.id)
	check(bad == 0, "all accepted replies pass the checker")


## Side remarks inside a message: sentences are split, introductions and
## questions are recognised, and commas stay inside one sentence.
func _test_side_talk() -> void:
	var parts := SideTalk.segments("jag heter ian. Hur mår du idag?")
	check(parts.size() == 2 and parts[1] == "Hur mår du idag?", "segments split at . and ?")
	check(SideTalk.segments("Hej, jag heter Ian").size() == 1, "commas do not split a sentence")
	check(SideTalk.intro_name("jag heter ian") == "Ian", "jag heter gives the name")
	check(SideTalk.intro_name("Mitt namn är Sara.") == "Sara", "mitt namn är gives the name")
	check(SideTalk.intro_name("Jag är trött") == "", "jag är is not an introduction")
	check(SideTalk.intro_name("Jag heter inte") == "", "a non-name after heter is ignored")
	check(SideTalk.is_greeting("God morgon"), "god morgon is a greeting")
	check(not SideTalk.is_greeting("Jag bor i Solberga och jobbar"), "long sentences are not greetings")
	check(SideTalk.words_contain("hur mår du idag", ["Hur mår du?", "Hur är det?"]), "extra words still match a question")
	check(not SideTalk.words_contain("tack", ["Tack!"]), "a single word variant does not match alone")


## Dialogs (the welcome text, the help) must be readable: their text on their panel at least 4.5:1, as the rest of the
## theme. Before 0.9.x the AcceptDialog had no panel of its own, so the engine's dark one sat under near-black text.
func _test_dialog_contrast() -> void:
	var t: Theme = UiTheme.build(18)
	check(t.has_stylebox("panel", "AcceptDialog"), "dialogs have a panel style of their own")
	var box := t.get_stylebox("panel", "AcceptDialog") as StyleBoxFlat
	if box == null:
		return
	var ink: Color = t.get_color("font_color", "Label")   # the message of a dialog is a Label
	check(_contrast(ink, box.bg_color) >= 4.5, "dialog text reads on its panel (4.5:1 or better)")


func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _luminance(c: Color) -> float:
	return 0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b)


func _channel(v: float) -> float:
	return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)


## Every shop name the town can make fits its sign, in each lettering: a name that runs off the board cannot be read.
func _test_shop_signs() -> void:
	var names: Array = []
	for owner in City.SHOP_OWNERS:
		names.append("Cykelbutiken " + String(owner))
		for group in City.SHOP_KINDS:
			for kind in City.SHOP_KINDS[group]:
				names.append("%s %s" % [String(kind[0]), String(owner)])
	var off: Array = []
	for font_path in City.SIGN_FONTS:
		var font: Font = load(font_path)
		for name in names:
			# the boards of the hanging sign, the valance and the fascia: largest lettering, width and height (m)
			for board in [[36, 1.1, 0.6], [30, 2.4, 0.36], [40, 3.1, 0.72]]:
				var fit: Array = City._fit_board(name, font_path, board[0], board[1], board[2])
				var lines: int = String(fit[0]).split("\n").size()
				var high: float = font.get_height(int(fit[1])) * lines * City.PLATE_PIXEL
				if City._plate_width(font, String(fit[0]), int(fit[1])) > float(board[1]) or high > float(board[2]):
					off.append("%s (%s, %.1f m board)" % [name, String(font_path).get_file(), board[1]])
				if String(fit[0]).replace("\n", " ") != name:
					off.append("%s: the text was changed" % name)
	# The blue street plates hold one line, 1.9 m wide
	var bold: Font = load("res://assets/fonts/FreeSerifBold.ttf")
	for street in City.STREETS_EW + City.STREETS_NS:
		if City._plate_width(bold, street, City._fit_plate(street, "res://assets/fonts/FreeSerifBold.ttf", 30, 1.9)) > 1.9:
			off.append("%s (street plate)" % street)
	check(off.is_empty(), "%d of %d shop names run off their sign, e.g. %s" % [off.size(), names.size() * City.SIGN_FONTS.size() * 3, ", ".join(off.slice(0, 3))])


## The study clock's weeks: Monday to Sunday, across months, years, leap days and the nights the clocks change.
func _test_dates() -> void:
	for case in [["2027-01-03", "2026-12-28"], ["2027-01-04", "2027-01-04"], ["2027-01-01", "2026-12-28"], ["2028-03-01", "2028-02-28"],
			["2026-03-29", "2026-03-23"], ["2026-10-25", "2026-10-19"], ["2026-11-01", "2026-10-26"]]:
		check(Dates.monday_of(case[0]) == case[1], "the week of %s starts on %s (got %s)" % [case[0], case[1], Dates.monday_of(case[0])])
	check(Dates.days_back("2028-03-01", 1) == "2028-02-29" and Dates.days_back("2027-03-01", 1) == "2027-02-28", "the day before 1 March, in a leap year and not")
	check(Dates.days_back("2027-01-03", 0) == "2027-01-03" and Dates.days_back("2027-01-03", 6) == "2026-12-28", "seven days, today included, reach back to the Monday")
	# a whole year of days: each week has seven days, and every one of them gives the same Monday
	var weeks := {}
	for i in 364:
		var monday: String = Dates.monday_of(Dates.days_back("2027-01-03", i))
		weeks[monday] = int(weeks.get(monday, 0)) + 1
	check(weeks.size() == 52 and weeks.values().all(func(n: int) -> bool: return n == 7), "52 weeks of seven days")


## A named townsperson looks the same at every start, and the nine without colours in the data do not all look alike.
func _test_town_looks() -> void:
	var shirts := ["#E63946", "#4D9DE0", "#90BE6D", "#F4A261", "#C77DDB"]
	var people: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/sv/world.json"))["townsfolk"]
	var seen := {}
	var steady := true
	for person in people:
		var look: Dictionary = TownLook.of(person, shirts)
		randomize()
		steady = steady and look == TownLook.of(person, shirts)
		seen["%s %s %s" % [look["skin"], look["hair"], look["shirt"]]] = true
	check(people.size() > 0 and steady, "a townsperson looks the same each time")
	check(seen.size() == people.size(), "%d townspeople have %d different looks" % [people.size(), seen.size()])
	var fixed: Dictionary = TownLook.of({"id": "nils", "skin": "#123456"}, shirts)
	var drawn: Dictionary = TownLook.of({"id": "nils"}, shirts)
	check(fixed["skin"] == "#123456" and fixed["hair"] == drawn["hair"] and fixed["shirt"] == drawn["shirt"], "a colour in the data is used, and leaves the others alone")
