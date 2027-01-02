# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Save data. Uses SQLite when the godot-sqlite add-on (MIT licence) is installed,
## otherwise a JSON file. Both live in the user data folder and work offline.
## Data is stored as named documents (learner, clock, progress) so the two
## back-ends behave identically.
##
## A JSON save is never written over in place. The new text goes to <slot>.json.tmp and takes the old file's place only
## when all of it reached the disk, so a full disk costs the newest change and not the whole save. <slot>.json.bak is the
## save as it was when the slot was last opened; it is used when the save itself cannot be read.
extends Node

signal save_failed          # a save could not be written (sent once, until a save works again)

var folder := "user://"     # where the saves are; the tests use a folder of their own
var recovered := ""         # what the player is told when a damaged save was replaced by an earlier copy, else ""
var two_step_replace := OS.has_feature("windows")     # Windows cannot rename a file over another one
var _failing := false
var backend_name := ""
var _db = null
var _docs := {}
var _json_path := ""
var slot := "default"          # the save slot being played (0.9.44): each slot is its own file
const SLOT_FILE := "linguaroam_slot.txt"   # in the save folder: remembers which slot to open at start-up


## Opens a save slot (default: the one you played last). Each slot is a file of its own, so starting over
## makes a new slot and the others are left alone (0.9.44).
func open(profile: String = "") -> void:
	if profile == "":
		profile = remembered_slot()
	slot = profile
	if ClassDB.class_exists("SQLite"):
		_db = ClassDB.instantiate("SQLite")
		_db.path = folder + "linguaroam_%s" % profile
		_db.verbosity_level = 0
		if _db.open_db():
			_db.query("CREATE TABLE IF NOT EXISTS docs (k TEXT PRIMARY KEY, v TEXT NOT NULL);")
			backend_name = "SQLite database (%s.db)" % ProjectSettings.globalize_path(_db.path)
			Log.ok("Save data: " + backend_name)
			return
		Log.warn("SQLite add-on found but the database could not be opened; using JSON instead.")
		_db = null
	_json_path = folder + "linguaroam_%s.json" % profile
	backend_name = "JSON file (%s)" % ProjectSettings.globalize_path(_json_path)
	recovered = ""
	_open_json()
	Log.ok("Save data: " + backend_name + "  (install the godot-sqlite add-on to use SQLite)")


## Reads the save. One that is damaged is kept as .broken, and the newest readable copy is used in its place. When there is
## no save at all only .tmp counts: it is there when the game stopped halfway through replacing the save.
func _open_json() -> void:
	var there := FileAccess.file_exists(_json_path)
	var found = _read_json(_json_path)
	if found is Dictionary:
		_docs = found
		if not _docs.is_empty():
			_write(_json_path + ".bak", JSON.stringify(_docs))
		return
	if there:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(_json_path), ProjectSettings.globalize_path(_json_path + ".broken"))
	for suffix in [".tmp", ".bak"] if there else [".tmp"]:
		found = _read_json(_json_path + suffix)
		if found is Dictionary and not found.is_empty():
			_docs = found
			recovered = "Your save file could not be read, so an earlier copy of it was opened. Your newest progress may be missing."
			Log.warn("The save file could not be read; its copy %s was opened." % (_json_path + suffix).get_file())
			_flush()
			return
	if there:
		recovered = "Your save file could not be read, and there was no earlier copy. A new save was started; the old file was kept."
		Log.warn("Save file was unreadable; a backup copy was kept and a fresh one started.")


## The documents in a save file, or null when it is missing or damaged.
func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	return json.data


## The slot you played last ("default" before there were slots).
func remembered_slot() -> String:
	if FileAccess.file_exists(folder + SLOT_FILE):
		var s := FileAccess.get_file_as_string(folder + SLOT_FILE).strip_edges()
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
	var f := FileAccess.open(folder + SLOT_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(profile)
		f.close()
	_flush()


func slot_exists(profile: String) -> bool:
	return FileAccess.file_exists(folder + "linguaroam_%s.json" % profile) or FileAccess.file_exists(folder + "linguaroam_%s.db" % profile)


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
	for f in DirAccess.get_files_at(folder):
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
	for suffix in [".json", ".json.tmp", ".json.broken", ".json.bak", ".json.bak.tmp", ".db", ".db-wal", ".db-shm", ".db-journal"]:
		var path: String = folder + "linguaroam_%s%s" % [profile, suffix]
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
	if _json_path != "" and FileAccess.file_exists(_json_path + ".bak"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_json_path + ".bak"))
	_flush()


func _flush() -> void:
	if _json_path == "":
		return
	if _write(_json_path, JSON.stringify(_docs)):
		_failing = false
	elif not _failing:
		_failing = true
		Log.error("Could not write the save file. The last good save is kept: %s" % ProjectSettings.globalize_path(_json_path))
		save_failed.emit()


## Writes a whole file, or leaves the one that is there alone. Returns false when it could not be written.
func _write(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var bytes := text.to_utf8_buffer()
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	# A full disk does not always show as an error while writing, so the finished file is measured
	f = FileAccess.open(tmp, FileAccess.READ)
	var whole := f != null and f.get_length() == bytes.size()
	f = null
	var to := ProjectSettings.globalize_path(path)
	if not whole:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return false
	if two_step_replace and FileAccess.file_exists(path):
		DirAccess.remove_absolute(to)
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), to) == OK
