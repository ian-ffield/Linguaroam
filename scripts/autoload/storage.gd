# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Save data. Uses SQLite when the godot-sqlite add-on (MIT licence) is installed,
## otherwise a JSON file. Both live in the user data folder and work offline.
## Data is stored as named documents (learner, clock, progress) so the two
## back-ends behave identically.
extends Node

var backend_name := ""
var _db = null
var _docs := {}
var _json_path := ""
var slot := "default"          # the save slot being played (0.9.44): each slot is its own file
const SLOT_FILE := "user://linguaroam_slot.txt"   # remembers which slot to open at start-up


## Opens a save slot (default: the one you played last). Each slot is a file of its own, so starting over
## makes a new slot and the others are left alone (0.9.44).
func open(profile: String = "") -> void:
	if profile == "":
		profile = remembered_slot()
	slot = profile
	if ClassDB.class_exists("SQLite"):
		_db = ClassDB.instantiate("SQLite")
		_db.path = "user://linguaroam_%s" % profile
		_db.verbosity_level = 0
		if _db.open_db():
			_db.query("CREATE TABLE IF NOT EXISTS docs (k TEXT PRIMARY KEY, v TEXT NOT NULL);")
			backend_name = "SQLite database (%s.db)" % ProjectSettings.globalize_path(_db.path)
			Log.ok("Save data: " + backend_name)
			return
		Log.warn("SQLite add-on found but the database could not be opened; using JSON instead.")
		_db = null
	_json_path = "user://linguaroam_%s.json" % profile
	backend_name = "JSON file (%s)" % ProjectSettings.globalize_path(_json_path)
	if FileAccess.file_exists(_json_path):
		var f := FileAccess.open(_json_path, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			_docs = parsed
		else:
			Log.warn("Save file was unreadable; a backup copy was kept and a fresh one started.")
			DirAccess.copy_absolute(ProjectSettings.globalize_path(_json_path),
				ProjectSettings.globalize_path(_json_path + ".broken"))
	Log.ok("Save data: " + backend_name + "  (install the godot-sqlite add-on to use SQLite)")


## The slot you played last ("default" before there were slots).
func remembered_slot() -> String:
	if FileAccess.file_exists(SLOT_FILE):
		var s := FileAccess.get_file_as_string(SLOT_FILE).strip_edges()
		if s != "" and not s.contains("/") and not s.contains("\\"):
			return s
	return "default"


## Plays another slot from now on: closes the current one (its data is already saved) and opens that one.
func switch_to(profile: String) -> void:
	if _db != null:
		_db.close_db()
		_db = null
	_docs = {}
	_json_path = ""
	open(profile)
	var f := FileAccess.open(SLOT_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(profile)
		f.close()
	_flush()


func slot_exists(profile: String) -> bool:
	return FileAccess.file_exists("user://linguaroam_%s.json" % profile) or FileAccess.file_exists("user://linguaroam_%s.db" % profile)


## A name for a new slot that is not used yet: save_2, save_3 ...
func new_slot_name() -> String:
	var n := 2
	while slot_exists("save_%d" % n):
		n += 1
	return "save_%d" % n


## What a slot is called on screen: the first one is "Save 1".
func slot_label(profile: String) -> String:
	if profile == "default":
		return "Save 1"
	return "Save " + profile.trim_prefix("save_")


## Every save slot on this computer, the first one first.
func slots() -> Array:
	var names: Array = []
	for f in DirAccess.get_files_at("user://"):
		var file := String(f)
		if not file.begins_with("linguaroam_") or file.ends_with(".tmp") or file.ends_with(".broken"):
			continue
		var n := ""
		if file.ends_with(".json"):
			n = file.trim_prefix("linguaroam_").trim_suffix(".json")
		elif file.ends_with(".db"):
			n = file.trim_prefix("linguaroam_").trim_suffix(".db")
		if n != "" and not names.has(n):
			names.append(n)
	if names.has("default"):
		names.erase("default")
		names.push_front("default")
	if not names.has(slot):
		names.append(slot)
	return names


## Deletes every file of a save slot (0.9.65). The slot being played is never deleted: play another one first.
## Returns false when a file could not be removed.
func delete_slot(profile: String) -> bool:
	if profile == "" or profile == slot:
		return false
	var ok := true
	for suffix in [".json", ".json.tmp", ".json.broken", ".db", ".db-wal", ".db-shm", ".db-journal"]:
		var path: String = "user://linguaroam_%s%s" % [profile, suffix]
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			ok = false
	if ok:
		Log.info("Save slot deleted: %s" % profile)
	return ok


func get_doc(key: String) -> Dictionary:
	if _db != null:
		_db.query_with_bindings("SELECT v FROM docs WHERE k = ?;", [key])
		if _db.query_result.size() > 0:
			var parsed = JSON.parse_string(_db.query_result[0]["v"])
			if parsed is Dictionary:
				return parsed
		return {}
	var d = _docs.get(key, {})
	return d.duplicate(true) if d is Dictionary else {}


func put_doc(key: String, value: Dictionary) -> void:
	var text := JSON.stringify(value)
	if _db != null:
		_db.query_with_bindings("INSERT OR REPLACE INTO docs (k, v) VALUES (?, ?);", [key, text])
		return
	_docs[key] = value.duplicate(true)
	_flush()


func wipe() -> void:
	if _db != null:
		_db.query("DELETE FROM docs;")
	_docs = {}
	_flush()


func _flush() -> void:
	if _json_path == "":
		return
	var tmp := _json_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		Log.error("Could not write save file: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(_docs))
	f.close()
	if OS.has_feature("windows") and FileAccess.file_exists(_json_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_json_path))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(_json_path))
