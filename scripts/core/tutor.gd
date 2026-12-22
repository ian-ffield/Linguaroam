# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The learner's level and how the talk corrects them (0.9.73).
##
## Pure functions, no scene and no autoloads, so tools/test_dialogue.py can run
## them. dialogue.gd and conversation_panel.gd preload this file.
##
##   * Level: from the placement test's CEFR label (Learner.data.placement.cefr).
##     1 = just starting (Pre-A1 and A1 starting), 2 = A1, 3 = A2, 4 = B1 and up.
##     The level sets how many words an NPC's reply may have (word_cap, a budget
##     the tests check) and how much help a help request gives (dialogue.gd, _hint).
##     Not tested yet counts as level 1.
##   * Corrections are a choice in Settings. "show_corrections" (on by default)
##     allows one short recast after a turn the person was understood in.
##     "detailed_corrections" (off by default) adds the rule behind it. A wrong
##     form never stops the talk: it is noted, never required.
extends RefCounted

## The rule note the detailed mode adds after a recast (English, like every tip).
const RULE_NOTE: String = "Rule: after a modal verb (kan, vill, får, ska, måste) the verb keeps its basic form."
## What separates words when they are counted (word_count)
const WORD_BREAKS: String = " .,!?;:…-—()\""


## The level, 1 to 4, from a CEFR label such as "A2" or "A1 (starting)". Empty or unknown = 1.
static func level_of(cefr: String) -> int:
	var c: String = cefr.to_upper()
	# A step of the CEFR ladder, such as "A1.7" (0.9.83): the band and the step decide the level (cefr.gd tutor_level)
	if c.find(".") > 0:
		var parts: PackedStringArray = c.split(".")
		var step: int = int(parts[1])
		if parts[0] == "A1":
			return 1 if step <= 5 else 2
		if parts[0] == "A2":
			return 3
		return 4
	if c.begins_with("B"):
		return 4
	if c.begins_with("A2"):
		return 3
	if c.begins_with("A1") and c.find("START") < 0:
		return 2
	return 1


## The most words an NPC's reply may have at this level (word_count counts them). Words, not sentences:
## "En kaffe! Det blir 40 kronor. Varsågod!" is three short sentences and reads fine; a long paragraph does not.
static func word_cap(level: int) -> int:
	if level <= 1:
		return 25
	if level == 2:
		return 30
	if level == 3:
		return 35
	return 40


## How many words a reply has. Text inside «» is the person's own words, quoted back, so it is not counted.
static func word_count(text: String) -> int:
	var n: int = 0
	var quoted: bool = false
	var in_word: bool = false
	for ch in text:
		if ch == "«":
			quoted = true
			in_word = false
		elif ch == "»":
			quoted = false
			in_word = false
		elif quoted or ch in WORD_BREAKS:
			in_word = false
		elif not in_word:
			in_word = true
			n += 1
	return n


## Which corrections the talk may give, from the tutor part of the talk context (see conversation_panel.gd).
## Returns {"tip": bool, "detailed": bool}. Missing keys take the defaults: tips on, detail off.
static func corrections(tutor: Dictionary) -> Dictionary:
	var show: bool = bool(tutor.get("corrections", true))
	var detailed: bool = bool(tutor.get("detailed", false))
	return {"tip": show, "detailed": show and detailed}


## The tutor part of the talk context: level, and the two correction settings.
static func profile(cefr: String, show_corrections: bool, detailed_corrections: bool) -> Dictionary:
	return {"level": level_of(cefr), "cefr": cefr, "corrections": show_corrections, "detailed": detailed_corrections}
