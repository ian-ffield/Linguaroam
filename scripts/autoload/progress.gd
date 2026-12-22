# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Levels, XP, the skill tree, map districts and story moments.
## XP rewards effort and consistency. Mistakes still earn XP: nothing is ever
## taken away, because stress and fear of failure hurt learning.
extends Node

signal xp_changed(xp: int, level: int)
signal leveled_up(level: int, unlocked: Array)
signal story(text: String)
signal notice(text: String, sound: String)

const Missions := preload("res://scripts/core/missions.gd")
const TextUtil := preload("res://scripts/core/text_util.gd")

const XP := {
	"correct": 10, "close": 8, "attempt": 3, "spoken_bonus": 3, "review": 2,
	"minute": 1, "native_week": 100, "test_pass": 150, "new_word": 2,
}

var data := {}

## True when a new day began (see roll). main.gd says so once, when the game is loaded.
var new_day_today := false

## The town clock's hour (0 to 24), set by world.gd every frame and saved with the progress, so a game
## carries on at the same time of day (0.9.76). It starts at 10:00 for a new game.
var clock_hour: float = 10.0


func load_state() -> void:
	data = Storage.get_doc("progress")
	if not data.has("xp"):
		data["xp"] = 0
	if not data.has("flags"):
		data["flags"] = {}
	if not data.has("certified"):
		data["certified"] = ""
	clock_hour = float(data.get("clock_hour", 10.0))
	roll()
	Log.ok("Progress: level %d, %d XP, %d topics unlocked" % [level(), xp(), unlocked_topics().size()])


func save() -> void:
	data["clock_hour"] = clock_hour
	Storage.put_doc("progress", data)


# ------------------------------------------------------------------ the in-game calendar (0.9.76)
# The rules live in scripts/core/calendar.gd, fishing.gd and race.gd (tested by tools/test_calendar.py,
# test_fishing.py and test_race.py). This part keeps the counters: the game day, the fishing day and the race record.


## The in-game day: 0 is Monday 4 May 2026. It goes up each time the town clock passes midnight (advance_day).
func game_day() -> int:
	return int(data.get("game_day", 0))


## Called by world.gd when the town clock passes midnight: a new game day.
func advance_day() -> void:
	data["game_day"] = game_day() + 1
	save()


## The fishing record (fishing.gd new_state): the casts used today, the fish caught and the kronor earned.
func fishing_state() -> Dictionary:
	if not data.has("fishing"):
		data["fishing"] = {"day": -1, "casts": 0, "caught": {}, "kr": 0}
	return data["fishing"]


## The race record (race.gd new_record): the best time on each route, and the finishes paid today.
func race_record() -> Dictionary:
	if not data.has("race"):
		data["race"] = {"day": -1, "paid": 0, "best": {}}
	return data["race"]


func xp() -> int:
	return int(data.get("xp", 0))


## Level n needs 60 * n * (n - 1) XP in total: 0, 120, 360, 720, 1200...
static func level_for_xp(x: int) -> int:
	var n := 1
	while 60 * (n + 1) * n <= x:
		n += 1
	return n


static func xp_for_level(n: int) -> int:
	return 60 * n * (n - 1)


func level() -> int:
	return level_for_xp(xp())


func add_xp(kind: String, times: int = 1) -> void:
	grant(int(XP.get(kind, 0)) * times)


## XP from anything that is not one action: missions, the chest and streak milestones.
func grant(amount: int) -> void:
	if amount <= 0:
		return
	var before := level()
	var before_topics := unlocked_topics()
	data.xp = xp() + amount
	save()
	var after := level()
	xp_changed.emit(xp(), after)
	if after > before:
		var newly: Array = []
		for t in unlocked_topics():
			if not before_topics.has(t):
				newly.append(t)
		Log.ok("Level up! Now level %d" % after)
		leveled_up.emit(after, newly)


## topic id -> true for every unlocked skill-tree node.
func unlocked_topics() -> Dictionary:
	var lvl := level()
	var out := {}
	var changed := true
	while changed:
		changed = false
		for n in Content.skill_nodes:
			if out.has(n.id) or int(n.level) > lvl:
				continue
			var ok := true
			for r in n.requires:
				if not out.has(r):
					ok = false
			if ok:
				out[n.id] = true
				changed = true
	return out


func node_title(id: String) -> String:
	for n in Content.skill_nodes:
		if n.id == id:
			return n.title
	return id


func node_level(id: String) -> int:
	for n in Content.skill_nodes:
		if n.id == id:
			return int(n.level)
	return 99


func district_unlocked(d: Dictionary) -> bool:
	return level() >= int(d.get("unlock_level", 1))


func flag(name: String) -> bool:
	return data.flags.has(name)


func set_flag(name: String, text: String) -> void:
	if flag(name):
		return
	data.flags[name] = Time.get_date_string_from_system()
	if text != "":
		add_message(text, false)
		story.emit(text)
	save()


## Adds a message to the phone's Messages app.
func add_message(text: String, do_save: bool = true) -> void:
	if not data.has("messages"):
		data.messages = []
	data.messages.append({"date": Time.get_datetime_string_from_system().replace("T", " ").left(16), "text": text})
	if do_save:
		save()


func set_certified(cefr: String) -> void:
	data.certified = cefr
	save()


func reset() -> void:
	data = {}
	Storage.put_doc("progress", {})
	load_state()
	xp_changed.emit(0, 1)


# ------------------------------------------------------------------ daily missions, streak and chest
# The rules live in scripts/core/missions.gd (tested by tools/test_missions.py). This part keeps the
# state in data.missions, pays the rewards and tells the player.


func today_number() -> int:
	var d: Dictionary = Time.get_date_dict_from_system()
	return Missions.day_number(int(d["year"]), int(d["month"]), int(d["day"]))


## Starts a new day's missions when the date has changed, and writes the morning message.
func roll() -> void:
	var today: int = today_number()
	var old: Dictionary = data.get("missions", {})
	if int(old.get("day", -1)) == today:
		return
	var word: String = Missions.word_for(today, _common_words(), Learner.knowledge())
	data["missions"] = Missions.new_day(old, today, word)
	new_day_today = true
	var lines: PackedStringArray = PackedStringArray(["God morgon! Dagens uppdrag · Good morning! Today's missions:"])
	for id in data["missions"]["picks"]:
		lines.append("• " + mission_title(String(id)))
	add_message("\n".join(lines), false)
	save()


func today_missions() -> Dictionary:
	roll()
	return data["missions"]


func current_streak() -> int:
	roll()
	return Missions.current_streak(data["missions"], today_number())


func words_known() -> int:
	return Learner.known_count()


## The next word milestone above known, or 0 when none is left.
func next_word_milestone(known: int) -> int:
	for t in Missions.WORD_MILESTONES:
		if known < int(t):
			return int(t)
	return 0


## What a mission asks for, in Swedish and English.
func mission_title(id: String) -> String:
	var missions: Dictionary = data.get("missions", {})
	if id == "word":
		var w: Dictionary = Content.word_by_id.get(String(missions.get("word", "")), {})
		return "Använd dagens ord «%s» (= %s) · Use today's word" % [w.get("sv", "?"), w.get("en", "?")]
	var mi: Dictionary = Missions.mission_of(id)
	return "%s · %s" % [mi.get("sv", id), mi.get("en", "")]


## A short label for the tracker under the needs bar.
func mission_short(id: String) -> String:
	var missions: Dictionary = data.get("missions", {})
	if id == "word":
		var w: Dictionary = Content.word_by_id.get(String(missions.get("word", "")), {})
		return "Dagens ord «%s»" % w.get("sv", "?")
	var mi: Dictionary = Missions.mission_of(id)
	return String(mi.get("short", mi.get("sv", id)))


## Where a mission stands today: its title, how far it has got, its target and whether it is done.
func mission_status(id: String) -> Dictionary:
	roll()
	var m: Dictionary = data["missions"]
	var minutes: int = int(Clock.today_seconds() / 60.0)
	return {"title": mission_title(id), "short": mission_short(id), "value": Missions.progress_of(m, id, minutes),
		"target": int(Missions.mission_of(id).get("target", 1)), "done": (id in m["done"])}


## Something the learner did. kind is a kind from Missions.POOL or "word"; who is the person's id for "people".
func note(kind: String, n: int = 1, who: String = "") -> void:
	roll()
	_completed(Missions.record(data["missions"], kind, n, who))


## Typed or spoken words: using today's word completes the word mission.
func note_text(text: String) -> void:
	roll()
	var missions: Dictionary = data["missions"]
	var word: String = String(missions.get("word", ""))
	if word == "" or not Content.word_by_id.has(word):
		return
	var w: Dictionary = Content.word_by_id[word]
	var toks: PackedStringArray = TextUtil.tokens(text)
	for f in w.get("forms", [w.get("sv", "")]):
		if toks.has(TextUtil.normalize(String(f))):
			note("word")
			return


## Called about once a second. Starts the streak when the daily goal is first met today, counts
## today's minutes and celebrates word milestones.
func check() -> void:
	roll()
	var m: Dictionary = data["missions"]
	var today: int = today_number()
	var minutes: int = int(Clock.today_seconds() / 60.0)
	var goal: int = int(Settings.get_value("daily_goal_minutes"))
	if minutes >= goal and int(m.get("last_met", -1)) != today:
		_streak_news(Missions.goal_met(m, today))
		save()
	_completed(Missions.sync_minutes(m, minutes))
	_check_words()


## Missions completed: XP and a notice for each, then the chest once all of today's are done.
func _completed(ids: Array) -> void:
	if ids.size() == 0 and not Missions.chest_ready(data["missions"]):
		return
	for id in ids:
		grant(Missions.MISSION_XP)
		notice.emit("Uppdrag klart · Mission done: %s  (+%d XP)" % [mission_title(String(id)), Missions.MISSION_XP], "correct")
	if Missions.chest_ready(data["missions"]):
		_open_chest()
	save()


## The daily chest: more XP and kronor the longer the streak, and a little extra that changes each day.
func _open_chest() -> void:
	var m: Dictionary = data["missions"]
	m["chest"] = true
	var day: int = today_number()
	var streak: int = Missions.current_streak(m, day)
	var xp_gain: int = Missions.chest_xp(streak)
	var kronor: int = Missions.chest_kronor(streak, day)
	Life.earn(kronor)
	grant(xp_gain)
	notice.emit("Dagens kista öppnad · Daily chest: +%d kr, +%d XP" % [kronor, xp_gain], "levelup")
	add_message("Dagens kista: %d kr och %d XP. Bra jobbat! (Daily chest: %d kr and %d XP. Well done!)" % [kronor, xp_gain, kronor, xp_gain], false)


## What a day that met the goal brings: a freeze used or earned, a milestone, or a plain "goal met".
func _streak_news(r: Dictionary) -> void:
	var streak: int = int(r["streak"])
	if bool(r["freeze_used"]):
		notice.emit("Streak freeze used · one missed day did not break your %d-day streak" % streak, "message")
	if bool(r["freeze_earned"]):
		notice.emit("Streak freeze earned · a missed day will not break your streak", "message")
	var milestone: int = int(r["milestone"])
	if milestone > 0:
		grant(Missions.MILESTONE_XP)
		notice.emit("%d dagar i rad · %d days in a row  (+%d XP)" % [milestone, milestone, Missions.MILESTONE_XP], "levelup")
		add_message("%d dagar i rad! Du övar varje dag. (%d days in a row! You practise every day.)" % [milestone, milestone], false)
	else:
		notice.emit("Dagens mål klart · Daily goal met. Streak: %d" % streak, "correct")


## Word milestones: 25, 50, 100 and so on words the learner knows.
func _check_words() -> void:
	var m: Dictionary = data["missions"]
	# QA cycle 5: read the saved list through announced_ints, so a reload does not celebrate a milestone twice.
	var saved: Array = m.get("words_announced", [])
	var announced: Array = Missions.announced_ints(saved)
	# QA cycle 6: write back a saved list that repeats entries now, before the early return below, so a load
	# normalises it without waiting for a new milestone. Nothing is saved when the list is already clean.
	if Missions.announced_needs_cleanup(saved):
		m["words_announced"] = announced
		save()
	var known: int = Learner.known_count()
	var t: int = Missions.word_milestone(known, announced)
	if t <= 0:
		return
	for u in Missions.WORD_MILESTONES:
		if int(u) <= t and not (int(u) in announced):
			announced.append(int(u))
	m["words_announced"] = announced
	grant(Missions.MILESTONE_XP)
	# QA cycle 5: t is the milestone reached (200), not how many words are known (287). "You know 200"
	# was wrong for a learner who knows more, so the text says the milestone was reached.
	notice.emit("Milstolpe: %d svenska ord · Milestone: you have reached %d Swedish words  (+%d XP)" % [t, t, Missions.MILESTONE_XP], "levelup")
	add_message("Du har nått %d svenska ord. (You have reached %d Swedish words.)" % [t, t], false)
	save()


## The 200 most common words, in rank order: the word of the day is picked from these.
func _common_words() -> Array:
	var ids: Array = []
	for w in Content.word_by_id.values():
		if int(w.get("rank", 999)) <= 200:
			ids.append(String(w["id"]))
	return ids
