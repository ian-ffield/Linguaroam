# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Daily missions, the streak and the daily chest: the rules that bring someone back every day.
##
## Written in the plain subset of GDScript that tools/test_missions.py can run without Godot:
## typed `var x: T = ...` (no `:=`), `.size()` only on arrays and strings, no `.has()`, `.is_empty()`,
## `min()`/`max()` or `String()`. Progress (scripts/autoload/progress.gd) keeps the state in
## data.missions and pays the rewards.
##
## Days are whole calendar days (see day_number), so "yesterday" is always day - 1.
extends RefCounted

const PER_DAY: int = 3              # the word of the day, plus two missions from POOL
const MISSION_XP: int = 20
const MILESTONE_XP: int = 30
const MAX_FREEZES: int = 2          # a streak freeze saves one missed day
const FREEZE_EVERY: int = 7         # one freeze earned every 7 days in a row
const STREAK_MILESTONES: Array = [3, 7, 14, 30, 60, 100]
const WORD_MILESTONES: Array = [25, 50, 100, 200, 300, 500, 750, 1000]
const WORD_MISSION: Dictionary = {"id": "word", "kind": "word", "target": 1, "short": "Dagens ord", "sv": "Använd dagens ord", "en": "Use today's word"}

## Each mission counts one kind of thing. target = how many. sv / en = the mission in words.
## The minutes mission is read from the practice clock; every other kind is counted by a hook.
const POOL: Array = [
	{"id": "spoken", "short": "Säg 5 saker högt", "kind": "spoken", "target": 5, "sv": "Säg fem saker högt", "en": "Say five things out loud"},
	{"id": "correct", "short": "10 rätta svar", "kind": "correct", "target": 10, "sv": "Få tio rätta svar", "en": "Get ten answers right"},
	{"id": "review", "short": "Repetera 8 ord", "kind": "review", "target": 8, "sv": "Repetera åtta ord", "en": "Review eight words"},
	{"id": "minutes", "short": "Öva 15 minuter", "kind": "minutes", "target": 15, "sv": "Öva i femton minuter", "en": "Practise for fifteen minutes"},
	{"id": "people", "short": "Prata med 3 personer", "kind": "people", "target": 3, "sv": "Prata med tre olika personer", "en": "Talk to three different people"},
	{"id": "ride", "short": "Åk buss, spårvagn eller tunnelbana", "kind": "ride", "target": 1, "sv": "Åk buss, spårvagn eller tunnelbana", "en": "Ride a bus, tram or metro"},
	{"id": "buy", "short": "Köp något", "kind": "buy", "target": 1, "sv": "Köp något i en affär", "en": "Buy something in a shop"},
	{"id": "shift", "short": "Arbeta ett pass", "kind": "shift", "target": 1, "sv": "Arbeta ett pass", "en": "Work one shift"},
	{"id": "care", "short": "Fontän och toalett", "kind": "care", "target": 2, "sv": "Ta hand om dig: en fontän eller en toalett, två gånger", "en": "Look after yourself: a fountain or a toilet, twice"},
	{"id": "harvest", "short": "Skörda i trädgården", "kind": "harvest", "target": 1, "sv": "Skörda i koloniträdgården", "en": "Pick from the community garden"},
	{"id": "eat", "short": "Ät från kylskåpet", "kind": "eat", "target": 1, "sv": "Ät något från kylskåpet", "en": "Eat something from your fridge"},
]


## Days since 1 January 1970 for a calendar date (proleptic Gregorian calendar). The same
## number the clock gives for the date; written out here so the rules can be tested.
static func day_number(year: int, month: int, day: int) -> int:
	var y: int = year
	if month <= 2:
		y = year - 1
	var era: int = int(float(y) / 400.0)
	var yoe: int = y - era * 400
	var mp: int = (month + 9) % 12
	var doy: int = int(float(153 * mp + 2) / 5.0) + day - 1
	var doe: int = yoe * 365 + int(float(yoe) / 4.0) - int(float(yoe) / 100.0) + doy
	return era * 146097 + doe - 719468


## The three missions for a day: the word of the day, then two from POOL. The pair moves on by
## two places each day, so the whole pool comes round in turn.
static func picks(day: int) -> Array:
	var n: int = POOL.size()
	var start: int = (day * 2) % n
	var first: String = POOL[start]["id"]
	var second: String = POOL[(start + 1) % n]["id"]
	return ["word", first, second]


## The mission with this id ("word" or an id from POOL), or {} when there is none.
static func mission_of(id: String) -> Dictionary:
	if id == "word":
		return WORD_MISSION
	for m in POOL:
		if m["id"] == id:
			return m
	return {}


## How far a mission has got today, capped at its target. minutes_today feeds the minutes mission.
static func progress_of(state: Dictionary, id: String, minutes_today: int) -> int:
	var m: Dictionary = mission_of(id)
	if m.size() == 0:
		return 0
	var kind: String = m["kind"]
	var v: int = 0
	if kind == "minutes":
		v = minutes_today
	elif kind == "people":
		v = state["people"].size()
	else:
		v = int(state["count"].get(kind, 0))
	var target: int = int(m["target"])
	if v > target:
		v = target
	return v


## A new day's missions. The streak, the best streak, freezes and the word milestones carry on.
static func new_day(old: Dictionary, day: int, word: String) -> Dictionary:
	var s: Dictionary = {"day": day, "picks": picks(day), "count": {}, "people": [], "done": [], "chest": false, "word": word}
	s["streak"] = int(old.get("streak", 0))
	s["best"] = int(old.get("best", 0))
	s["last_met"] = int(old.get("last_met", -1))
	s["freezes"] = int(old.get("freezes", 0))
	s["words_announced"] = old.get("words_announced", [])
	return s


## Counts something the learner did, and returns the ids of the missions it completed now.
## kind is a kind from POOL or "word". For "people", who is the person's id: each person counts once a day.
static func record(state: Dictionary, kind: String, n: int, who: String = "") -> Array:
	var completed: Array = []
	if kind == "people":
		if who == "" or (who in state["people"]):
			return completed
		state["people"].append(who)
	else:
		state["count"][kind] = int(state["count"].get(kind, 0)) + n
	for id in state["picks"]:
		if (id in state["done"]) or mission_of(id)["kind"] != kind:
			continue
		if progress_of(state, id, 0) >= int(mission_of(id)["target"]):
			state["done"].append(id)
			completed.append(id)
	return completed


## Keeps the minutes mission in step with today's practice time. Returns the ids completed now.
static func sync_minutes(state: Dictionary, minutes_today: int) -> Array:
	var completed: Array = []
	for id in state["picks"]:
		if mission_of(id)["kind"] != "minutes" or (id in state["done"]):
			continue
		if minutes_today >= int(mission_of(id)["target"]):
			state["done"].append(id)
			completed.append(id)
	return completed


## True once all of today's missions are done and the chest is still shut.
static func chest_ready(state: Dictionary) -> bool:
	return state["done"].size() >= PER_DAY and not state["chest"]


## The chest's XP: more the longer the streak, up to 30 days.
static func chest_xp(streak: int) -> int:
	var s: int = streak
	if s > 30:
		s = 30
	return 40 + 2 * s


## The chest's kronor: more the longer the streak, plus a little extra that changes from day to day.
static func chest_kronor(streak: int, day: int) -> int:
	var s: int = streak
	if s > 30:
		s = 30
	return 30 + 2 * s + (day * 37) % 25


## Today's daily goal has just been met for the first time today. The streak goes on when
## yesterday was met, uses a freeze over one missed day, or starts again at 1.
## Returns {"streak", "freeze_used", "freeze_earned", "milestone"}; milestone is the streak
## length when it is one of STREAK_MILESTONES, else 0.
static func goal_met(state: Dictionary, day: int) -> Dictionary:
	var last: int = int(state["last_met"])
	if last == day:
		return {"streak": int(state["streak"]), "freeze_used": false, "freeze_earned": false, "milestone": 0}
	var gap: int = day - last
	var freeze_used: bool = false
	if last < 0:
		state["streak"] = 1
	elif gap == 1:
		state["streak"] = int(state["streak"]) + 1
	elif gap == 2 and int(state["freezes"]) > 0:
		state["freezes"] = int(state["freezes"]) - 1
		freeze_used = true
		state["streak"] = int(state["streak"]) + 1
	else:
		state["streak"] = 1
	state["last_met"] = day
	var streak: int = int(state["streak"])
	if streak > int(state["best"]):
		state["best"] = streak
	var freeze_earned: bool = false
	if streak % FREEZE_EVERY == 0 and int(state["freezes"]) < MAX_FREEZES:
		state["freezes"] = int(state["freezes"]) + 1
		freeze_earned = true
	var milestone: int = 0
	if streak in STREAK_MILESTONES:
		milestone = streak
	return {"streak": streak, "freeze_used": freeze_used, "freeze_earned": freeze_earned, "milestone": milestone}


## The streak as it stands today. It stays alive until the day after it was last met, and for
## one more day when a freeze is in hand.
static func current_streak(state: Dictionary, day: int) -> int:
	var last: int = int(state["last_met"])
	if last < 0:
		return 0
	var gap: int = day - last
	if gap <= 1:
		return int(state["streak"])
	if gap == 2 and int(state["freezes"]) > 0:
		return int(state["streak"])
	return 0


## The announced milestones as whole numbers, each once. The list comes back from the save file, and on the
## web build an `in` test against the saved entries missed milestones that were there: each page load
## celebrated 200 words again, paid its XP again, and the saved list grew by four entries (QA cycle 5).
## Every entry is read through int() before the test. The Godot cause is not confirmed here (no Godot).
static func announced_ints(announced: Array) -> Array:
	var out: Array = []
	for a in announced:
		var v: int = int(a)
		if not (v in out):
			out.append(v)
	return out


## True when the saved list repeats a milestone, so it should be written back as announced_ints gives it.
## QA cycle 6: _check_words calls this on every check, so a repeated list is normalised on load and not only
## when a new milestone is reached.
static func announced_needs_cleanup(saved: Array) -> bool:
	var clean: Array = announced_ints(saved)
	return clean.size() != saved.size()


## The highest word milestone reached that has not been celebrated yet, or 0.
static func word_milestone(known: int, announced: Array) -> int:
	var found: int = 0
	var done: Array = announced_ints(announced)
	for t in WORD_MILESTONES:
		if known >= int(t) and not (int(t) in done):
			found = int(t)
	return found


## The word of the day: the first common word the learner does not know yet, moving on one word
## a day. ids lists word ids (common words first); known is the set of ids the learner knows.
static func word_for(day: int, ids: Array, known: Dictionary) -> String:
	var unknown: Array = []
	for id in ids:
		if not (id in known):
			unknown.append(id)
	var pool: Array = unknown
	if pool.size() == 0:
		pool = ids
	if pool.size() == 0:
		return ""
	var pick: String = pool[day % pool.size()]
	return pick
