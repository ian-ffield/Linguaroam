# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Chooses what a character says next: the "n+1" engine.
##
## Rules, in order of importance:
##  1. Comprehensible input: across the session, at least 95% of the words the
##     learner hears should already be known. Each line adds at most the number
##     of new words the learner model allows (0, 1 or 2) and every new word must
##     be guessable: it has a picture, or the situation (intent) explains it.
##  2. Reviews in context: lines that contain words due for spaced repetition
##     are preferred, so reviews happen in real conversations.
##  3. Problem areas: lines that practise the learner's weakest skills are
##     preferred (for example word order or en/ett).
##  4. Variety: recently used lines are avoided.
## Pure logic: all learner state is passed in, so it can be unit-tested.
extends RefCounted

const TextUtil := preload("res://scripts/core/text_util.gd")


## Splits the text of an exchange into lemma ids.
## Returns {"lemmas": Array[String], "unknown_tokens": Array[String], "token_count": int}
static func analyze(text: String, form_index: Dictionary, names: Dictionary) -> Dictionary:
	var lemmas: Array = []
	var unknown: Array = []
	var count := 0
	for tok in TextUtil.tokens(text.replace("*", " ")):
		if names.has(tok):
			continue
		count += 1
		if form_index.has(tok):
			lemmas.append(form_index[tok])   # Array of candidate lemma ids
		else:
			unknown.append(tok)
	return {"lemmas": lemmas, "unknown_tokens": unknown, "token_count": count}


## knowledge: lemma id -> true when the learner knows it.
## Returns the new (unknown) lemma ids in the text, in order, without duplicates.
static func new_lemmas(analysis: Dictionary, knowledge: Dictionary) -> Array:
	var out: Array = []
	for candidates in analysis.lemmas:
		var known := false
		for c in candidates:
			if knowledge.has(c):
				known = true
				break
		if not known and not out.has(candidates[0]):
			out.append(candidates[0])
	return out


## ctx keys:
##   knowledge: Dictionary lemma->true      due: Dictionary lemma->true
##   weak: Dictionary skill->weight 0..1    recent: Array of exchange ids (newest last)
##   max_new: int                          friendship: int
##   unlocked_topics: Dictionary           pictures_for: Dictionary lemma->pic key
##   form_index, names
static func score(ex: Dictionary, ctx: Dictionary) -> Dictionary:
	var text: String = (ex.npc_line + " " + ex.model_reply).replace("{npc}", "")
	var a := analyze(text, ctx.form_index, ctx.names)
	var fresh := new_lemmas(a, ctx.knowledge)
	var out := {"id": ex.id, "score": 0.0, "new_words": fresh, "eligible": true, "reason": ""}

	# Repair lines (e.g. "Förstår du?") are never a new topic: the talk panel asks them
	# only after a reply did not fit.
	if bool(ex.get("repair_only", false)):
		out.eligible = false
		out.reason = "repair only"
		return out
	if not ctx.unlocked_topics.has(ex.topic):
		out.eligible = false
		out.reason = "topic locked"
		return out
	# QA cycle 8: a line for learners who hold the starter set is not offered to a learner below it.
	if int(ex.get("min_known", 0)) > int(ctx.get("known_count", 0)):
		out.eligible = false
		out.reason = "needs more known words"
		return out
	if int(ex.get("min_friendship", 0)) > int(ctx.friendship):
		out.eligible = false
		out.reason = "needs more friendship"
		return out
	if ex.has("weather") and ex.weather != ctx.get("weather", "sun"):
		out.eligible = false
		out.reason = "wrong weather"
		return out

	var s := 0.0
	# Each person prefers their own topics over the general small talk.
	if ex.npc != "any" and ex.npc == ctx.get("speaker", ""):
		s += 9.0
	var n_new := fresh.size()
	var max_new: int = ctx.max_new
	if n_new > max_new:
		s -= 100.0 * (n_new - max_new)
	elif n_new == max_new:
		s += 10.0
	else:
		s += 6.0 - 2.0 * (max_new - n_new)

	# New words must be guessable from the situation.
	var pics: Array = ex.get("pictures", []) + ex.get("followup_pictures", [])
	for lemma in fresh:
		var p: String = ctx.pictures_for.get(lemma, "")
		if p != "" and pics.has(p):
			s += 3.0

	var due_hits := 0
	for candidates in a.lemmas:
		for c in candidates:
			if ctx.due.has(c):
				due_hits += 1
				break
	s += minf(12.0, 4.0 * due_hits)

	for skill in ex.get("skills", []):
		s += 8.0 * float(ctx.weak.get(skill, 0.0))

	var recent: Array = ctx.recent
	var idx := recent.rfind(ex.id)
	if idx >= 0:
		var age := recent.size() - 1 - idx   # 0 = just used
		s -= maxf(0.0, 30.0 - 4.0 * age)

	s -= 2.0 * maxf(0.0, float(ex.get("difficulty", 1)) - 1.0) * (1.0 if ctx.knowledge.size() < 40 else 0.0)
	out.score = s
	return out


## QA cycle 8: fresh-learner talks. A learner who holds the starter set (STARTER_KNOWN words) and has not passed the
## second placement band (fewer than FRESH_BELOW known) introduces at most TALK_NEW_LIMIT distinct new words per talk.
## Words met earlier in the same talk count as familiar for later picks (the caller adds them to knowledge), but the
## learner's own record is not changed. Mirrors tools/learner_port.py and tools/lesson_picker_port.py.
const TALK_NEW_LIMIT := 2
const STARTER_KNOWN := 58
const FRESH_BELOW := 117


## How many more distinct new words this talk may introduce. 9999 when the per-talk limit does not apply.
static func talk_new_left(known_count: int, introduced_in_talk: int) -> int:
	if known_count < STARTER_KNOWN or known_count >= FRESH_BELOW:
		return 9999
	return maxi(0, TALK_NEW_LIMIT - introduced_in_talk)


## Returns the best exchange from candidates, or {} if none is eligible.
## People talk about their OWN topics first (their personality); general small
## talk is only used when they have nothing suitable left to say.
static func pick(candidates: Array, ctx: Dictionary) -> Dictionary:
	var speaker: String = ctx.get("speaker", "")
	var own_best: Dictionary = {}
	var own_score := -INF
	var any_best: Dictionary = {}
	var any_score := -INF
	for ex in candidates:
		var r := score(ex, ctx)
		if not r.eligible:
			continue
		# QA cycle 8: the per-talk limit is hard. A line that would go over it is not picked, whatever its score.
		if r.new_words.size() > int(ctx.get("talk_left", 9999)):
			continue
		var is_own: bool = speaker != "" and ex.npc == speaker
		if is_own:
			# Their own lines may stretch a little further (pictures + context help).
			if r.new_words.size() > int(ctx.max_new) + 2:
				continue
			var sc: float = r.score + 100.0 * maxf(0.0, r.new_words.size() - int(ctx.max_new))
			if sc > own_score:
				own_score = sc
				own_best = {"exchange": ex, "new_words": r.new_words, "score": sc}
		elif r.score > any_score:
			any_score = r.score
			any_best = {"exchange": ex, "new_words": r.new_words, "score": r.score}
	if not own_best.is_empty() and own_score > -25.0:
		return own_best
	if any_best.is_empty():
		return own_best
	if own_best.is_empty():
		return any_best
	return own_best if own_score >= any_score else any_best


## How many brand-new words the next line may contain.
## session_tokens/session_new: words heard / new words heard this session.
## success_rate: share of recent replies that were right without help (0..1).
## known_count: how many words the learner knows.
static func allowed_new_words(session_tokens: int, session_new: int, success_rate: float, known_count: int) -> int:
	if known_count < 25:
		# Bootstrap: total beginners can't reach 95% yet. Teach with pictures,
		# one or two words at a time.
		return 2 if success_rate >= 0.6 else 1
	var ratio := float(session_new) / maxf(1.0, float(session_tokens))
	if ratio > 0.05:
		return 0           # above the 5% budget: review-only lines for now
	if success_rate > 0.97:
		return 2           # too easy: stretch a little
	if success_rate < 0.85:
		return 0           # struggling: consolidate before adding more
	return 1
