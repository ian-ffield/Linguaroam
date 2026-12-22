# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The learner model: what you know, how well, and where you struggle.
##
## Per word it keeps a spaced-repetition card plus two strengths:
##   rec  - receptive: you understand it when you hear/read it
##   prod - productive: you can say it yourself
## Per skill (greetings, word order, en/ett...) it keeps your recent results so
## the app can find your problem areas and practise them more.
extends Node

signal changed

const Srs := preload("res://scripts/core/srs.gd")
const LessonPicker := preload("res://scripts/core/lesson_picker.gd")
const AnswerChecker := preload("res://scripts/core/answer_checker.gd")

const KNOWN_AT := 0.5
const SKILL_WINDOW := 12

var data := {}
# Session counters for the 95% comprehensible-input budget
var session_tokens := 0
var session_new := 0
var new_today: Array = []

const SKILL_NAMES := {
	"greetings": "Greetings", "politeness": "Polite phrases", "food": "Food words",
	"numbers_money": "Numbers & prices", "questions": "Asking questions",
	"directions": "Directions", "transport": "Trains & buses", "social": "Small talk",
	"work": "Work talk", "culture": "Swedish customs",
	"grammar_gender": "en / ett (noun gender)", "grammar_word_order": "Word order (verb second)",
	"listening": "Listening", "pronunciation": "Pronunciation",
}


const Cefr := preload("res://scripts/core/cefr.gd")


## The learner's step on the CEFR ladder (cefr.gd, 0.9.83). Saves from before 0.9.83 take it from the placement label.
func ladder_index() -> int:
	if not data.has("ladder"):
		start_ladder(str(data.placement.get("cefr", "")))
	return int(data.ladder.get("index", 0))


## The label of the step, such as "A1.7" (cefr.gd label_of).
func ladder_label() -> String:
	return Cefr.label_of(ladder_index())


## The in-game day of the last weekly test (the start, when there was none yet).
func ladder_tested_day() -> int:
	if not data.has("ladder"):
		start_ladder(str(data.placement.get("cefr", "")))
	return int(data.ladder.get("tested_day", 0))


## What the Progress window says about the weekly test (cefr.gd due_text).
func weekly_text() -> String:
	return Cefr.due_text(Progress.game_day(), ladder_tested_day())


## Sets the step from a placement label (the first test, or a save with no ladder yet), and today as the test day.
func start_ladder(cefr: String) -> void:
	var at: int = Cefr.index_of(cefr)
	if at < 0:
		at = 0
	data["ladder"] = {"index": at, "tested_day": Progress.game_day()}
	save()


## The weekly test (0.9.83): its band moves the step towards it, within the limits in cefr.gd. Returns the steps before and after.
func apply_weekly(cefr: String) -> Dictionary:
	var before: int = ladder_index()
	var after: int = Cefr.after_test(before, cefr)
	data["ladder"] = {"index": after, "tested_day": Progress.game_day()}
	save()
	return {"before": before, "after": after, "before_label": Cefr.label_of(before), "after_label": Cefr.label_of(after)}


func load_state() -> void:
	data = Storage.get_doc("learner")
	for k in ["words", "skills", "errors", "stats", "friendship", "placement"]:
		if not data.has(k):
			data[k] = {}
	if not data.has("history"):
		data["history"] = []
	for k in ["replies", "spoken", "correct", "hints", "shadowing"]:
		if not data.stats.has(k):
			data.stats[k] = 0
	Log.ok("Learner: %d words known, %d due for review" % [known_count(), due_lemmas().size()])


func save() -> void:
	Storage.put_doc("learner", data)


func has_placement() -> bool:
	return not data.placement.is_empty()


func now() -> float:
	return Time.get_unix_time_from_system()


func word_state(id: String) -> Dictionary:
	return data.words.get(id, {})


func knowledge() -> Dictionary:
	var k := {}
	for id in data.words:
		if float(data.words[id].get("rec", 0.0)) >= KNOWN_AT:
			k[id] = true
	return k


func known_count() -> int:
	return knowledge().size()


func due_lemmas() -> Array:
	var t := now()
	var out: Array = []
	for id in data.words:
		var w: Dictionary = data.words[id]
		var card = w.get("card")
		if card is Dictionary and Srs.is_due(card, t):
			out.append(id)
	return out


func due_set() -> Dictionary:
	var d := {}
	for id in due_lemmas():
		d[id] = true
	return d


## A word was heard in context. New words get a card due the same day.
func expose(lemmas: Array, new_ids: Array) -> void:
	session_tokens += lemmas.size()
	session_new += new_ids.size()
	var t := now()
	for id in lemmas:
		var w: Dictionary = data.words.get(id, {})
		if w.is_empty():
			w = {"rec": 0.0, "prod": 0.0, "seen": 0, "first": t, "card": Srs.new_card(t)}
			if not new_today.has(id):
				new_today.append(id)
		w.seen = int(w.get("seen", 0)) + 1
		# Seeing a word in a picture-supported situation builds understanding.
		w.rec = minf(1.0, float(w.get("rec", 0.0)) + (0.25 if new_ids.has(id) else 0.05))
		data.words[id] = w
	changed.emit()


## Records a reply in a conversation and updates cards, skills and stats.
func record_reply(ex: Dictionary, result: Dictionary, used_help: bool, spoken: bool) -> void:
	var ok := AnswerChecker.is_success(result)
	data.stats.replies += 1
	if spoken:
		data.stats.spoken += 1
	if used_help:
		data.stats.hints += 1
	if ok and not used_help:
		data.stats.correct += 1

	var grade := Srs.GOOD
	if not ok:
		grade = Srs.AGAIN
	elif used_help or result.verdict == "close":
		grade = Srs.HARD
	var t := now()
	for id in Content.lemmas_in(result.get("best", ex.model_reply)):
		var w: Dictionary = data.words.get(id, {"rec": 0.0, "prod": 0.0, "seen": 0, "first": t, "card": Srs.new_card(t)})
		w.card = Srs.review(Srs.card_of(w, Srs.new_card(t)), grade, t)
		if ok:
			w.prod = minf(1.0, float(w.get("prod", 0.0)) + (0.1 if used_help else 0.25))
			w.rec = minf(1.0, float(w.get("rec", 0.0)) + 0.1)
		else:
			w.prod = maxf(0.0, float(w.get("prod", 0.0)) - 0.1)
		data.words[id] = w

	var skills: Array = ex.get("skills", []).duplicate()
	var err: String = result.get("error_type", "")
	if err == "gender" and not skills.has("grammar_gender"):
		skills.append("grammar_gender")
	if err == "word_order" and not skills.has("grammar_word_order"):
		skills.append("grammar_word_order")
	for s in skills:
		var rec: Dictionary = data.skills.get(s, {"ok": 0, "err": 0, "recent": []})
		var recent: Array = rec.recent
		var good: bool = ok
		if not ok and err != "" and String(s).begins_with("grammar_") and not _skill_matches_error(s, err):
			good = true
		recent.append(1 if good else 0)
		while recent.size() > SKILL_WINDOW:
			recent.pop_front()
		rec.recent = recent
		if good:
			rec.ok = int(rec.ok) + 1
		else:
			rec.err = int(rec.err) + 1
		data.skills[s] = rec
	if err != "":
		data.errors[err] = int(data.errors.get(err, 0)) + 1

	data.history.append(ex.id)
	while data.history.size() > 30:
		data.history.pop_front()
	save()
	changed.emit()


func _skill_matches_error(skill: String, err: String) -> bool:
	return (skill == "grammar_gender" and err == "gender") or (skill == "grammar_word_order" and err == "word_order")


## Flashcard-style review result (Review window).
func record_review(id: String, grade: int) -> void:
	var t := now()
	var w: Dictionary = data.words.get(id, {"rec": 0.0, "prod": 0.0, "seen": 0, "first": t})
	w.card = Srs.review(Srs.card_of(w, Srs.new_card(t)), grade, t)
	if grade >= Srs.GOOD:
		w.prod = minf(1.0, float(w.get("prod", 0.0)) + 0.2)
		w.rec = minf(1.0, float(w.get("rec", 0.0)) + 0.1)
	data.words[id] = w
	save()
	changed.emit()


## Skill -> weakness weight 0..1 (only skills with enough attempts).
func weak_skills() -> Dictionary:
	var out := {}
	for s in data.skills:
		var recent: Array = data.skills[s].get("recent", [])
		if recent.size() < 3:
			continue
		var errs := 0
		for r in recent:
			if int(r) == 0:
				errs += 1
		var rate := float(errs) / recent.size()
		if rate > 0.15:
			out[s] = rate
	return out


## Sorted list for the Weak spots screen: [{skill, name, errors, attempts, rate}]
func weak_report() -> Array:
	var out: Array = []
	for s in data.skills:
		var recent: Array = data.skills[s].get("recent", [])
		var errs := 0
		for r in recent:
			if int(r) == 0:
				errs += 1
		out.append({"skill": s, "name": SKILL_NAMES.get(s, s.capitalize()), "errors": errs,
			"attempts": recent.size(), "rate": float(errs) / maxf(1.0, recent.size())})
	out.sort_custom(func(a, b): return a.rate > b.rate)
	return out


## Share of the last 20 replies that were right without help.
func success_rate() -> float:
	var hist: Array = data.get("recent_results", [])
	if hist.is_empty():
		return 0.9
	var s := 0
	for r in hist:
		s += int(r)
	return float(s) / hist.size()


func push_result(success_without_help: bool) -> void:
	if not data.has("recent_results"):
		data.recent_results = []
	data.recent_results.append(1 if success_without_help else 0)
	while data.recent_results.size() > 20:
		data.recent_results.pop_front()


func allowed_new_words() -> int:
	return LessonPicker.allowed_new_words(session_tokens, session_new, success_rate(), known_count())


func friendship(npc_id: String) -> int:
	return int(data.friendship.get(npc_id, 0))


func add_friendship(npc_id: String, amount: int) -> void:
	data.friendship[npc_id] = clampi(friendship(npc_id) + amount, 0, 100)


## Seeds knowledge from the placement test so nobody restarts from zero.
func apply_placement(result: Dictionary) -> void:
	var t := now()
	var kr: int = result.known_rank
	var wrong: Array = result.wrong_ids
	var prod_ratio: float = result.productive_ratio
	var seeded := 0
	for w in Content.words:
		if int(w.rank) <= kr and not wrong.has(w.id):
			var card := Srs.new_card(t)
			card = Srs.review(card, Srs.GOOD, t)
			card = Srs.review(card, Srs.GOOD, t)
			# Spread first reviews over the next days so they don't all come at once.
			card.due = t + (1.0 + float(seeded % 7)) * Srs.DAY
			data.words[w.id] = {"rec": 0.8, "prod": 0.5 * prod_ratio + 0.2, "seen": 2, "first": t, "card": card}
			seeded += 1
	for id in wrong:
		var cw: Dictionary = data.words.get(id, {})
		if not cw.is_empty():
			cw.rec = 0.3
			data.words[id] = cw
	data.placement = {"date": Time.get_date_string_from_system(), "cefr": result.cefr,
		"known_rank": kr, "questions": result.questions}
	save()
	Log.ok("Placement applied: %s, %d words marked as known" % [result.cefr, seeded])
	changed.emit()


func reset() -> void:
	data = {}
	Storage.put_doc("learner", {})
	load_state()
	session_tokens = 0
	session_new = 0
	new_today.clear()
	changed.emit()
