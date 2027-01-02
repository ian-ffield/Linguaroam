# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Adaptive placement test.
##
## Words are grouped into frequency bands (most common first). The test starts
## in the second band and moves up when you do well and stops when a band is
## clearly too hard, so a beginner sees only a few questions and an advanced
## learner skips quickly past what they know. Every question has an
## "I don't know" choice: guessing would make the result less accurate.
##
## Question kinds:
##   "read"    - see + hear the word, pick the meaning   (receptive)
##   "listen"  - hear the word only, pick the meaning    (receptive, listening)
##   "produce" - see the meaning, say or type the word   (productive)
extends RefCounted

const TextUtil := preload("res://scripts/core/text_util.gd")

const PER_BAND := 4
const PASS_AT := 3
const FAIL_AT := 2
const KINDS := ["read", "listen", "produce", "read"]

var bands: Array = []          # Array of Arrays of word dictionaries
var band := 1
var asked_in_band := 0
var right_in_band := 0
var wrong_in_band := 0
var highest_passed := -1
var finished := false
var results: Array = []        # {id, kind, ok}
var question: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _all: Array = []
var _used := {}
var _forced: Dictionary = {}     # debug builds only: the next question, set by force_next()
var _productive_ok := 0
var _productive_total := 0


func _init(words: Array, band_count: int = 5, seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	_all = words.duplicate()
	_all.sort_custom(func(a, b): return int(a.rank) < int(b.rank))
	var size := maxi(1, ceili(float(_all.size()) / band_count))
	for i in band_count:
		var slice := _all.slice(i * size, mini((i + 1) * size, _all.size()))
		if slice.size() > 0:
			bands.append(slice)
	band = mini(1, bands.size() - 1)


func total_questions_estimate() -> int:
	return bands.size() * PER_BAND


## Debug builds only (the placement window shows its button): the next question is this word and kind,
## not a random one. Production never calls it, so the random draw is unchanged.
func force_next(word_id: String, kind: String) -> void:
	_forced = {"id": word_id, "kind": kind}


func next_question() -> Dictionary:
	if finished:
		return {}
	if not _forced.is_empty():
		var forced := _forced
		_forced = {}
		for w in _all:
			if String(w.id) == String(forced.id):
				_used[w.id] = true
				question = {"word": w, "kind": String(forced.kind), "band": band, "options": []}
				if question.kind != "produce":
					question.options = _options_for(w)
				return question
	var pool: Array = bands[band].filter(func(w): return not _used.has(w.id))
	if pool.is_empty():
		_finish_band(right_in_band >= mini(PASS_AT, asked_in_band))
		if finished:
			return {}
		return next_question()
	var w: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	_used[w.id] = true
	var kind: String = KINDS[asked_in_band % KINDS.size()]
	question = {"word": w, "kind": kind, "band": band, "options": []}
	if kind != "produce":
		question.options = _options_for(w)
	return question


## answer: for read/listen the chosen English meaning (or "" for I don't know);
## for produce the typed / spoken text (or "").
func submit(answer: String) -> bool:
	if question.is_empty():
		return false
	var w: Dictionary = question.word
	var ok := false
	if question.kind == "produce":
		_productive_total += 1
		var u := TextUtil.normalize(answer)
		# A typed word that is a real form of another word is that word, not a near miss: "hennes" is not
		# "hon", "igen" is not "ingen". Only a typo of the target's own forms counts (QA cycle 1).
		var other_word := _is_other_word_form(u, w)
		for f in w.forms:
			var form := TextUtil.normalize(f)
			if not u.is_empty() and (u == form or (not other_word and TextUtil.similarity(u, form) >= 0.8)):
				ok = true
		if ok:
			_productive_ok += 1
	else:
		ok = answer == w.en
	results.append({"id": w.id, "kind": question.kind, "ok": ok})
	# Debug builds only: the screen moves on at once, so the verdict is written to the log (QA cycle 2).
	if OS.is_debug_build():
		# The Log autoload is looked up by name: a script run outside the game (tests/run_tests.gd) has no autoloads
		var main_loop := Engine.get_main_loop() as SceneTree
		var log_node = main_loop.root.get_node_or_null("Log") if main_loop != null else null
		if log_node != null:
			log_node.info("Placement check (debug): answer '%s' for '%s' is %s" % [answer, w.id, "right" if ok else "wrong"])
	asked_in_band += 1
	if ok:
		right_in_band += 1
	else:
		wrong_in_band += 1
	question = {}
	if right_in_band >= PASS_AT:
		_finish_band(true)
	elif wrong_in_band >= FAIL_AT:
		_finish_band(false)
	elif asked_in_band >= PER_BAND:
		_finish_band(right_in_band >= PASS_AT)
	return ok


## True when the typed text is an exact form of a different word in this test.
func _is_other_word_form(u: String, w: Dictionary) -> bool:
	for other in _all:
		if other.id == w.id:
			continue
		for f in other.forms:
			if TextUtil.normalize(f) == u:
				return true
	return false


func skip_as_beginner() -> void:
	finished = true
	highest_passed = -1


func _finish_band(passed: bool) -> void:
	if passed:
		highest_passed = band
		if band + 1 < bands.size():
			band += 1
			asked_in_band = 0
			right_in_band = 0
			wrong_in_band = 0
			return
		finished = true
		return
	if band > 0 and highest_passed < 0 and band == 1:
		# Failed the starting band: check the easiest band before stopping.
		band = 0
		asked_in_band = 0
		right_in_band = 0
		wrong_in_band = 0
		return
	finished = true


## Highest frequency rank the learner seems to know (0 = complete beginner).
func known_rank() -> int:
	if highest_passed < 0:
		return 0
	var b: Array = bands[highest_passed]
	return int(b[b.size() - 1].rank)


func result() -> Dictionary:
	var kr := known_rank()
	var wrong_ids: Array = []
	var right_ids: Array = []
	for r in results:
		if r.ok:
			right_ids.append(r.id)
		else:
			wrong_ids.append(r.id)
	return {
		"known_rank": kr,
		"cefr": cefr_for_rank(kr),
		"productive_ratio": (float(_productive_ok) / _productive_total) if _productive_total > 0 else 0.0,
		"right_ids": right_ids,
		"wrong_ids": wrong_ids,
		"questions": results.size(),
	}


static func cefr_for_rank(rank: int) -> String:
	if rank < 50:
		return "Pre-A1 (beginner)"
	if rank < 150:
		return "A1 (starting)"
	if rank < 500:
		return "A1"
	if rank < 1000:
		return "A2"
	if rank < 2000:
		return "B1"
	return "B2"


func _options_for(w: Dictionary) -> Array:
	var same_pos: Array = _all.filter(func(o): return o.id != w.id and o.pos == w.pos and o.en != w.en)
	var others: Array = _all.filter(func(o): return o.id != w.id and o.en != w.en)
	var pool := same_pos if same_pos.size() >= 3 else others
	var picks: Array = []
	var guard := 0
	while picks.size() < 3 and guard < 200:
		guard += 1
		var o: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		if not picks.has(o.en):
			picks.append(o.en)
	picks.append(w.en)
	# Deterministic shuffle using our own RNG (so tests are repeatable)
	for i in range(picks.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = picks[i]
		picks[i] = picks[j]
		picks[j] = tmp
	return picks
