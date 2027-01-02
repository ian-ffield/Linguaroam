# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Tests of the save file (scripts/autoload/storage.gd). Run by tools/test_save_file.py, which gives it a temporary folder:
##   godot --headless --path . --script res://tests/save_file_test.gd -- --dir=/abs/folder/ [--full-disk]
## With --full-disk the caller has limited how large a file may grow, so a large save fails partway.
extends SceneTree

const BIG := 2000      # words in a save that does not fit in the --full-disk limit
var passed := 0
var failed := 0
var dir := ""


func _initialize() -> void:
	await process_frame      # the autoloads (Log) exist from the first frame
	var full_disk := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
		full_disk = full_disk or a == "--full-disk"
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		print("FAIL: --dir is missing")
		quit(1)
		return
	if full_disk:
		_test_full_disk()
	else:
		_test_round_trip()
		_test_damaged()
		_test_interrupted()
		_test_slots()
		_test_settings()
		_test_clock()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


func storage(profile: String) -> Node:
	var s: Node = load("res://scripts/autoload/storage.gd").new()
	s.folder = dir
	s.open(profile)
	return s


func path(profile: String, suffix: String = "") -> String:
	return dir + "linguaroam_%s.json%s" % [profile, suffix]


func put(file: String, text: String) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func words_in(s: Node) -> int:
	return (s.get_doc("learner").get("words", {}) as Dictionary).size()


func learner(count: int) -> Dictionary:
	var words := {}
	for i in count:
		words["ord %d å" % i] = {"rec": 0.5}
	return {"words": words}


func _test_round_trip() -> void:
	for two_step in [false, true]:      # the second way is the one Windows needs
		var name := "trip_%s" % two_step
		var s := storage(name)
		s.two_step_replace = two_step
		check(s.recovered == "" and s.get_doc("learner").is_empty(), "a new slot starts empty, with no message")
		s.put_doc("learner", learner(3))
		s.put_doc("clock", {"day": 2})
		s.free()
		s = storage(name)
		check(words_in(s) == 3 and int(s.get_doc("clock")["day"]) == 2, "what was saved is read back (two steps: %s)" % two_step)
		check(s.recovered == "", "a good save opens with no message")
		check(FileAccess.file_exists(path(name, ".bak")) and not FileAccess.file_exists(path(name, ".tmp")), "opening a save keeps a copy and leaves no half-written file")
		s.get_doc("learner")["words"]["changed"] = 1
		check(words_in(s) == 3, "changing a document that was read does not change the save")
		s.free()


func _test_damaged() -> void:
	for text in ["", "{\"learner\": {\"words\": {\"ord", "[1, 2]"]:
		var s := storage("damaged")
		s.put_doc("learner", learner(5))
		s.free()
		storage("damaged").free()            # a second start makes the copy
		put(path("damaged"), text)
		s = storage("damaged")
		check(words_in(s) == 5, "a damaged save (%s) is replaced by its copy" % text)
		check(s.recovered != "", "the player is told that an earlier copy was opened")
		check(FileAccess.get_file_as_string(path("damaged", ".broken")) == text, "the damaged file is kept")
		s.free()
		s = storage("damaged")
		check(words_in(s) == 5 and s.recovered == "", "the next start is normal")
		s.free()
	put(path("hopeless"), "{")
	var h := storage("hopeless")
	check(h.get_doc("learner").is_empty() and h.recovered != "", "a damaged save with no copy starts afresh and says so")
	h.free()


func _test_interrupted() -> void:
	# the game stopped after the old save was removed and before the new one took its name (only possible in two steps)
	put(path("halfway", ".tmp"), JSON.stringify({"learner": learner(7)}))
	var s := storage("halfway")
	check(words_in(s) == 7, "a save that was being replaced is found again")
	s.free()
	# the game stopped while writing the new text: the old save is whole, so it is the one to open
	put(path("writing"), JSON.stringify({"learner": learner(4)}))
	put(path("writing", ".tmp"), "{\"learner\": {\"wor")
	s = storage("writing")
	check(words_in(s) == 4 and s.recovered == "", "a half-written new save does not disturb the old one")
	s.free()
	# a save the player removed by hand stays removed
	put(path("removed", ".bak"), JSON.stringify({"learner": learner(9)}))
	s = storage("removed")
	check(s.get_doc("learner").is_empty(), "a save that was removed by hand does not come back from its copy")
	s.free()


func _test_slots() -> void:
	var s := storage("default")
	s.put_doc("learner", learner(1))
	var second: String = s.new_slot_name()
	s.switch_to(second)
	check(s.get_doc("learner").is_empty() and s.remembered_slot() == second, "a new slot is empty, and is the one remembered")
	s.put_doc("learner", learner(2))
	s.switch_to("default")
	s.switch_to(second)
	check(words_in(s) == 2, "each slot keeps its own save")
	check(s.slots().count("default") == 1 and s.slots().count(second) == 1, "the list names each slot once, copies left out: %s" % [s.slots()])
	check(not s.delete_slot(second), "the slot being played is not deleted")
	s.switch_to("default")
	check(s.delete_slot(second), "another slot is deleted")
	var left: Array = Array(DirAccess.get_files_at(dir)).filter(func(f: String) -> bool: return f.begins_with("linguaroam_%s." % second))
	check(left.is_empty(), "no file of a deleted slot is left: %s" % [left])
	s.wipe()
	check(s.get_doc("learner").is_empty() and not FileAccess.file_exists(path("default", ".bak")), "wiping a save wipes its copy")
	s.free()


## The settings file (in the temporary home folder that tools/test_save_file.py sets).
func _test_settings() -> void:
	var s: Node = load("res://scripts/autoload/settings.gd").new()
	s.set_value("learner_name", "Åsa \"Ö\"")
	s.set_value("daily_goal_minutes", 35)
	s.free()
	s = load("res://scripts/autoload/settings.gd").new()
	s.load_settings()
	check(s.get_value("learner_name") == "Åsa \"Ö\"" and int(s.get_value("daily_goal_minutes")) == 35, "the settings are read back as they were saved")
	check(int(s.get_value("text_size")) == 18, "a setting nobody changed keeps its default")
	s.free()


## The study clock: today is always one of the days of this week, and the average covers the last seven days.
func _test_clock() -> void:
	var c: Node = load("res://scripts/autoload/clock.gd").new()
	var lang: String = root.get_node("Content").lang
	var days := {}
	for i in 8:
		days[c.Dates.days_back(c.today(), i)] = {lang: 600.0 if i < 7 else 99999.0}
	c.data = {"total": {lang: 4200.0}, "days": days, "kinds": {}, "weeks": {}, "native": {}}
	check(is_equal_approx(c.average_minutes_7d(), 10.0), "ten minutes on each of seven days is an average of ten (got %.2f)" % c.average_minutes_7d())
	var ago := int((Time.get_unix_time_from_datetime_string(c.today()) - Time.get_unix_time_from_datetime_string(c.week_key())) / 86400)
	check(ago >= 0 and ago <= 6, "today (%s) is in this week (%s)" % [c.today(), c.week_key()])
	c.add_spoken_reply()
	check(c.spoken_this_week() == 1, "a spoken reply counts to this week")
	c.free()


func _test_full_disk() -> void:
	var s := storage("full")
	var told := [0]
	s.save_failed.connect(func() -> void: told[0] += 1)
	s.put_doc("learner", learner(3))
	check(told[0] == 0, "a small save fits")
	s.put_doc("learner", learner(BIG))
	s.put_doc("learner", learner(BIG))
	check(told[0] == 1, "the player is told once that saving fails (told %d times)" % told[0])
	check(not FileAccess.file_exists(path("full", ".tmp")), "the half-written file is removed")
	var on_disk := storage("full")
	check(words_in(on_disk) == 3 and on_disk.recovered == "", "the last good save is still there, whole")
	on_disk.free()
	s.put_doc("learner", learner(4))
	s.put_doc("learner", learner(BIG))
	check(told[0] == 2, "after a save that worked, a new failure is reported again")
	s.free()
