# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Splits a message into sentences and works out which parts are side talk
## (a question to the person, an introduction, a greeting) and which parts are
## the answer to the lesson. Pure functions, so they can be tested without a
## scene.
extends RefCounted

const END_MARKS := ".!?"
const HELLO_WORDS := ["hej", "hallå", "hejsan", "tjena", "tja", "god"]
const HETER_WORDS := ["heter", "hetter", "hette", "heder"]


## Sentences end at . ! ? (commas stay inside a sentence, so "Hej, jag heter
## Ian" is one part).
static func segments(text: String) -> Array:
	var out: Array = []
	var cur := ""
	for ch in text:
		if END_MARKS.contains(ch):
			if cur.strip_edges() != "":
				# A question keeps its "?", as the splitter in dialogue.gd does, so it can still be told from a statement
				out.append(cur.strip_edges() + ("?" if ch == "?" else ""))
			cur = ""
		else:
			cur += ch
	if cur.strip_edges() != "":
		out.append(cur.strip_edges())
	return out


## Lower-case words with the punctuation taken away.
static func words(text: String) -> PackedStringArray:
	var clean := text.to_lower()
	for mark in [".", ",", "!", "?", ";", ":", "«", "»", "\"", "'", "-", "(", ")"]:
		clean = clean.replace(mark, " ")
	var out := PackedStringArray()
	for w in clean.split(" ", false):
		out.append(w)
	return out


## "Jag heter Ian" or "Mitt namn är Ian" gives "Ian". Empty if the sentence is
## not an introduction.
static func intro_name(seg: String) -> String:
	var clean := seg.strip_edges()
	for mark in [",", ".", "!", "?"]:
		clean = clean.replace(mark, " ")
	var parts := clean.split(" ", false)
	var lw: Array = []
	for p in parts:
		lw.append(String(p).to_lower())
	var at := -1
	if lw.size() >= 3 and lw[0] == "jag" and HETER_WORDS.has(lw[1]):
		at = 2
	elif lw.size() >= 4 and lw[0] == "mitt" and lw[1] == "namn" and (lw[2] == "är" or lw[2] == "ar"):
		at = 3
	if at == -1 or at >= parts.size():
		return ""
	var nm := String(parts[at])
	if nm.length() < 2 or ["inte", "jag", "och"].has(nm.to_lower()):
		return ""
	return nm.capitalize()


## A short greeting such as "Hej" or "God morgon".
static func is_greeting(seg: String) -> bool:
	var w := words(seg)
	if w.is_empty() or w.size() > 3:
		return false
	return HELLO_WORDS.has(w[0])


## True when every word of one of the variants appears in the text (in any
## order, with extra words allowed). Only variants of two or more words count,
## so a single word such as "Tack" does not match by accident.
static func words_contain(text: String, variants: Array) -> bool:
	var have := _folded(words(text))
	for v in variants:
		var need := _folded(words(String(v)))
		if need.size() < 2:
			continue
		var all_there := true
		for w in need:
			if not have.has(w):
				all_there = false
				break
		if all_there:
			return true
	return false


## "mår" and "mar" count as the same word (a missing dot over å, ä or ö is a
## small typo, like the answer checker allows).
static func _folded(ws: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for w in ws:
		out.append(String(w).replace("å", "a").replace("ä", "a").replace("ö", "o"))
	return out
