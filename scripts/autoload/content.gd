# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Loads a language pack from data/<lang>/ and the shared data files.
extends Node

const TextUtil := preload("res://scripts/core/text_util.gd")

var lang := "sv"
var lang_info: Dictionary = {}
var languages: Array = []
var words: Array = []
var word_by_id: Dictionary = {}
var glosses: Dictionary = {}     # English meanings of NPC words that are not in the lexicon
var senses: Dictionary = {}      # every meaning of a word a learner may need, with an example (data/sv/senses.json, 0.9.95)
var form_index: Dictionary = {}     # surface form -> Array of lemma ids
var verb_forms: Dictionary = {}     # surface form of a lexicon verb -> true (round 27: a limit is never a verb)
var names: Dictionary = {}          # proper names: never counted as new words
var pictures_for: Dictionary = {}   # lemma id -> picture key
var exchanges: Array = []
var world: Dictionary = {}
var skill_nodes: Array = []
var _tex_cache := {}
var chat: Dictionary = {}     # follow-up questions and personal answers (chat.json)
var scenes: Dictionary = {}   # per place: the goal and one sentence to try, for the talk's help hints (scenes.json, 0.9.73)
var weather := "sun"          # set by the world: "sun", "cloudy", "rain"; some talk depends on it


func load_language(code: String) -> bool:
	lang = code
	var langs := _read_json("res://data/languages.json")
	languages = langs.get("languages", [])
	for l in languages:
		if l.code == code:
			lang_info = l
	if lang_info.is_empty():
		Log.error("Language '%s' is not in data/languages.json" % code)
		return false
	Log.info("Language: %s (FSI category %d, about %d class hours to professional level)" % [
		lang_info.name, int(lang_info.fsi_category), int(lang_info.class_hours)])

	var lex := _read_json("res://data/%s/lexicon.json" % code)
	words = lex.get("words", [])
	for n in lex.get("names", []):
		names[n] = true
	for w in words:
		word_by_id[w.id] = w
		if w.pic != "":
			pictures_for[w.id] = w.pic
		for f in w.forms:
			var key := TextUtil.normalize(f)
			if not form_index.has(key):
				form_index[key] = []
			if not form_index[key].has(w.id):
				form_index[key].append(w.id)
			if w.pos == "verb":
				verb_forms[key] = true
	Log.ok("Lexicon: %d words, %d word forms" % [words.size(), form_index.size()])

	if FileAccess.file_exists("res://data/%s/glosses.json" % code):
		glosses = _read_json("res://data/%s/glosses.json" % code).get("words", {})
	if FileAccess.file_exists("res://data/%s/senses.json" % code):
		senses = _read_json("res://data/%s/senses.json" % code).get("words", {})
	exchanges = _read_json("res://data/%s/exchanges.json" % code).get("exchanges", [])
	Log.ok("Conversations: %d" % exchanges.size())
	world = _read_json("res://data/%s/world.json" % code)
	Log.ok("Town: %s, %d residents, %d buildings" % [world.get("town", "?"),
		world.get("npcs", []).size(), world.get("buildings", []).size()])
	skill_nodes = _read_json("res://data/skilltree.json").get("nodes", [])
	if FileAccess.file_exists("res://data/%s/chat.json" % code):
		chat = _read_json("res://data/%s/chat.json" % code)
	if FileAccess.file_exists("res://data/%s/scenes.json" % code):
		scenes = _read_json("res://data/%s/scenes.json" % code)
	Log.ok("Skill tree: %d topics" % skill_nodes.size())
	return words.size() > 0 and exchanges.size() > 0


## The goal of a place and one sentence to try there, for the talk's help hints (0.9.73). {} when the place has none.
func scene_for(service: String) -> Dictionary:
	if service == "" or not scenes.has(service):
		return {}
	return scenes[service]


func exchanges_for(npc_id: String) -> Array:
	return exchanges.filter(func(e): return e.npc == npc_id or e.npc == "any")


## Every fixed sentence the game can speak (same list as tools/build_voice_pack.py).
func all_spoken_lines() -> PackedStringArray:
	var names: Array = ["Astrid"]
	for n in world.get("npcs", []):
		names.append(String(n.name))
	var seen := {}
	for e in exchanges:
		_add_line(seen, names, String(e.npc_line))
		_add_line(seen, names, String(e.followup))
		_add_line(seen, names, String(e.model_reply))
		for r in e.replies:
			_add_line(seen, names, String(r))
	for w in words:
		_add_line(seen, names, String(w.sv))
	for g in ["Hej! Välkommen till Solberga.", "Hej!", "Hej hej!", "God morgon!", "Hej då!",
			"Nu kommer tåget från Stockholm.", "Tåget till Uppsala går från spår ett."]:
		_add_line(seen, names, g)
	for k in chat.get("mood_answers", {}):
		_add_line(seen, names, String(chat.mood_answers[k][0]))
	for k in chat.get("generic", {}):
		_add_line(seen, names, String(chat.generic[k][0]))
	for pid in chat.get("profiles", {}):
		for k in chat.profiles[pid]:
			_add_line(seen, names, String(chat.profiles[pid][k][0]))
	var out := PackedStringArray(seen.keys())
	out.sort()
	return out


## The English meaning of a word (its normalised form): the lexicon first, then the glosses.
## Empty when the game has no meaning for it (a name, for example).
func gloss_of(key: String) -> String:
	if form_index.has(key):
		var w: Dictionary = word_by_id[form_index[key][0]]
		return String(w.get("en", ""))
	return String(glosses.get(key, ""))


## Every meaning of a word, for the hover tip (0.9.95): the senses file first, then the lexicon or gloss meaning split at ";".
func senses_of(key: String) -> Array:
	if senses.has(key):
		return senses[key]
	var out: Array = []
	for part in gloss_of(key).split(";"):
		var t: String = String(part).strip_edges()
		if t != "" and not out.has(t):
			out.append(t)
	return out


func _add_line(seen: Dictionary, names: Array, t: String) -> void:
	if t.contains("{me}") or t.contains("*"):
		return
	if t.contains("{npc}"):
		for n in names:
			seen[t.replace("{npc}", String(n)).strip_edges()] = true
	else:
		seen[t.strip_edges()] = true


func exchange_by_id(id: String) -> Dictionary:
	for e in exchanges:
		if e.id == id:
			return e
	return {}


func npc(npc_id: String) -> Dictionary:
	for n in world.get("npcs", []) + world.get("townsfolk", []):
		if n.id == npc_id:
			return n
	return {}


func lemmas_in(text: String) -> Array:
	var out: Array = []
	for tok in TextUtil.tokens(text.replace("{npc}", "")):
		if names.has(tok):
			continue
		if form_index.has(tok):
			var id: String = form_index[tok][0]
			if not out.has(id):
				out.append(id)
	return out


func picture(key: String) -> Texture2D:
	if key == "":
		return null
	if _tex_cache.has(key):
		return _tex_cache[key]
	var path := "res://assets/pictures/%s.svg" % key
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	_tex_cache[key] = tex
	return tex


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		Log.error("Missing data file: %s" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	Log.error("Data file is not valid JSON: %s" % path)
	return {}
