# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Text helpers shared by the whole app. Pure functions, no engine state,
## so they can be unit-tested headless.
## Keep normalize() identical to tools/validate_data.py.
extends RefCounted

const PUNCT := ".,!?;:\"«»()[]…–—→↓·"


static func normalize(text: String) -> String:
	var t := text.to_lower()
	for ch in PUNCT:
		t = t.replace(ch, " ")
	var parts := t.split(" ", false)
	return " ".join(parts)


static func tokens(text: String) -> PackedStringArray:
	return normalize(text).split(" ", false)


## Splits a word from the punctuation round it: [before, the word, after]. "«Hej!»" gives
## ["«", "Hej", "!»"]. Letters are any character with a capital form, so å, ä and ö count.
static func split_word(raw: String) -> Array:
	var a := 0
	var b := raw.length()
	while a < b and not _is_letter(raw.substr(a, 1)):
		a += 1
	while b > a and not _is_letter(raw.substr(b - 1, 1)):
		b -= 1
	return [raw.substr(0, a), raw.substr(a, b - a), raw.substr(b)]


static func _is_letter(ch: String) -> bool:
	return ch.to_lower() != ch.to_upper()


## Edit distance between two strings (characters) or two arrays (words).
static func levenshtein(a, b) -> int:
	var n: int = a.size() if a is Array or a is PackedStringArray else a.length()
	var m: int = b.size() if b is Array or b is PackedStringArray else b.length()
	if n == 0:
		return m
	if m == 0:
		return n
	var prev := PackedInt32Array()
	prev.resize(m + 1)
	for j in m + 1:
		prev[j] = j
	var cur := PackedInt32Array()
	cur.resize(m + 1)
	for i in range(1, n + 1):
		cur[0] = i
		for j in range(1, m + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			cur[j] = mini(mini(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost)
		var tmp := prev
		prev = cur
		cur = tmp
	return prev[m]


## 1.0 = identical, 0.0 = completely different (character level).
static func similarity(a: String, b: String) -> float:
	var longest := maxi(a.length(), b.length())
	if longest == 0:
		return 1.0
	return 1.0 - float(levenshtein(a, b)) / float(longest)


## Turns a reply pattern like "Jag heter *" into a RegEx over normalized text. The * stands for a
## name, a food or a place: one to three words (0.9.38). Longer, it swallowed the rest of a message
## such as "Jag heter Ian. Kommer du ifrån?", so the question was never answered.
static func pattern_regex(pattern: String) -> RegEx:
	var norm := normalize(pattern.replace("*", " WILDCARDX "))
	var parts := norm.split(" ", false)
	var rx_parts: PackedStringArray = []
	for p in parts:
		if p == "wildcardx":
			# A word that starts a question or a sentence of its own ("du", "jag", "kommer" ...) cannot be
			# part of the * either, so "Jag heter Ian. Kommer du?" leaves its question to the talk.
			# A yes, a no, "vet inte" or "kanske" is not a name either (0.9.81), so a bare name can be a * answer.
			var word: String = "(?!(?:du|jag|ar|kommer|vad|var|har|kan|vill|nej|ja|vet|inte|kanske|ingen)(?: |$))\\S+"
			rx_parts.append("%s(?: %s){0,2}" % [word, word])
		else:
			rx_parts.append(_escape(p))
	var rx := RegEx.new()
	rx.compile("^" + " ".join(rx_parts) + "$")
	return rx


static func _escape(s: String) -> String:
	var out := ""
	for ch in s:
		if "\\^$.|?*+()[]{}".contains(ch):
			out += "\\" + ch
		else:
			out += ch
	return out


## "1 thing" or "3 things": the count with the word that fits it (0.9.53).
static func count(n: int, one: String, many: String) -> String:
	return "%d %s" % [n, one if n == 1 else many]


static func format_duration(seconds: float) -> String:
	var s := int(seconds)
	var h := int(s / 3600.0)
	var m := int((s % 3600) / 60.0)
	if h > 0:
		return "%d h %02d min" % [h, m]
	return "%d min %02d s" % [m, s % 60]
