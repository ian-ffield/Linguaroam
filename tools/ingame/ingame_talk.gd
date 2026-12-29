# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Plays conversations through the real talk engine (scripts/core/dialogue.gd) in Godot, with the calls the
## conversation panel makes: Dialogue.new_state, Dialogue.opening and Dialogue.turn. Each conversation is a talk
## context (exported by tools/test_ingame_talk.py) and the learner's lines. Writes every line and reply to JSON.
##
## Usage: godot --headless --path <repo> --script res://tools/ingame/ingame_talk.gd -- <payload.json> <out.json>
extends SceneTree

const Dialogue := preload("res://scripts/core/dialogue.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("usage: -- <payload.json> <out.json>")
		quit(2)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if typeof(parsed) != TYPE_DICTIONARY:
		printerr("payload is not a JSON object: " + args[0])
		quit(2)
		return
	var results: Array = []
	for conv in parsed.get("conversations", []):
		results.append(_run(conv))
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	if out == null:
		printerr("cannot write " + args[1])
		quit(2)
		return
	out.store_string(JSON.stringify({"conversations": results}, "  "))
	out.close()
	print("ingame talks: %d conversations" % results.size())
	quit(0)


func _run(conv: Dictionary) -> Dictionary:
	var ctx: Dictionary = _norm(conv.get("ctx", {}))
	var st: Dictionary = Dialogue.new_state()
	var turns: Array = []
	var op: Dictionary = Dialogue.opening(st, ctx)
	turns.append({"who": "npc", "text": str(op.get("sv", "")), "en": str(op.get("en", ""))})
	for line in conv.get("lines", []):
		var text: String = str(line)
		var r: Dictionary = Dialogue.turn(text, st, ctx)
		turns.append({"who": "you", "text": text})
		turns.append({
			"who": "npc", "text": str(r.get("sv", "")), "en": str(r.get("en", "")),
			"understood": bool(r.get("understood", true)), "close": bool(r.get("close", false)),
			"effects": _norm(r.get("effects", [])), "tip": str(r.get("tip", "")),
		})
		if bool(r.get("close", false)):
			break
	return {"id": str(conv.get("id", "")), "turns": turns}


## JSON gives every number as a float; the game passes ints, so whole numbers go back to ints.
func _norm(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			if is_equal_approx(v, roundf(v)):
				return int(v)
			return v
		TYPE_ARRAY:
			var a: Array = []
			for x in v:
				a.append(_norm(x))
			return a
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k in v:
				d[k] = _norm(v[k])
			return d
	return v
