# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Checks a learner's reply and writes gentle, specific feedback.
##
## Verdicts:
##   "correct" - matches an accepted reply
##   "close"   - accepted, with a small note (spelling / speech-recognition noise,
##               or a missing "tack")
##   "alt"     - accepted: a different but valid way to say it (extra polite
##               words like "ja"/"hej", or extra known words such as "gärna")
##   "wrong"   - a real mistake; error_type says which kind so the learner
##               model can find problem areas
##   "understood" - the same meaning as an accepted reply, in other words (0.9.81): a yes or no with extra
##               words (a place, a follow-up), or one part swapped for a name or place. Accepted; `detail` may
##               hold the place the learner named, so the person in the talk can answer it
##   "unclear" - the meaning is not clear (0.9.81): asked in character, and not counted as a miss
##   "empty"   - nothing was said or typed
## Error types: "word_order", "gender", "missing_word", "vocab".
## Exercises: opts {"strict": true} judges a grammar drill word by word, with no reading of the meaning (0.9.81).
extends RefCounted

const TextUtil := preload("res://scripts/core/text_util.gd")
const ContextReply := preload("res://scripts/core/context_reply.gd")

const CLOSE_ENOUGH := 0.85
## Small words that don't change the meaning of a reply.
const FILLERS := ["hej", "tack", "ursäkta", "okej", "ja", "jo", "så", "och", "du", "hm", "va"]
## Words that DO change the meaning: never accept them as harmless extras.
const MEANING_CHANGERS := ["inte", "ingen", "inget", "inga", "nej", "aldrig", "eller"]
## Yes and no words (0.9.81): a short answer is read for its yes or no, with its extra words.
const YES_WORDS := ["ja", "jo", "jaa", "visst", "absolut", "gärna", "jarna", "garna"]
const NO_WORDS := ["nej", "nä", "inte", "ingen", "inget", "inga", "aldrig"]
## Words that say the learner is not sure ("Kanske.", "Jag vet inte."): asked in character, never judged (0.9.81).
const UNSURE_WORDS := ["kanske", "tveksamt", "säker", "hm", "hmm"]
## Words before a place ("från Arizona", "i Göteborg"); "fran" is the same word typed without å (0.9.81).
const PLACE_WORDS := ["från", "fran", "ifrån", "i", "på"]
## Words that join a place to a sentence, so they are never read as the place (0.9.81).
const LINKING_WORDS := ["är", "bor", "och", "att", "som", "med", "det", "den", "de", "han", "hon", "jag", "du", "vi", "min", "mitt", "mina", "din", "ditt", "dina", "sin", "hans", "hennes", "här", "där", "hemma", "kvar", "borta", "till", "hos", "vid", "nära", "en", "ett"]
## Most extra words an answer may carry and still mean the same as the reply (0.9.81).
const MAX_EXTRA_WORDS := 8
## Punctuation taken off the ends of a word when it is shown back (0.9.81).
const EDGE_PUNCT := ".,!?;:\"«»()[]…–—"
## What the person in the talk says when the meaning is unclear (0.9.81). In Swedish, in character.
const CLARIFY_SV := "Hmm, jag förstår inte riktigt. Kan du säga det igen?"
## QA cycle 6: after a second unclear reply to the same line, the person moves on instead of asking the same
## question again (Maja's loop). Nothing is counted as a miss, and the line is not asked again in this talk.
const MOVE_ON_SV := "Okej, det gör inget. Vi pratar om något annat."
## Question words (round 26): a yes/no question has no question word first ("Vill du ...?" yes, "Vad vill du?" no).
const WH_WORDS := ["vad", "var", "när", "vem", "vilken", "vilket", "vilka", "hur", "varför", "vart", "varifrån"]
## Subject words that follow the verb in a yes/no question ("Vill du", "Ska vi", "Kan jag").
const SUBJECT_WORDS := ["du", "ni", "vi", "jag", "man", "han", "hon", "den", "det", "de"]
## Words that open a follow-up rather than a yes/no question ("Och du?", "Men du?", "Ja du?").
const CONNECTIVE_WORDS := ["och", "men", "eller", "så", "ju", "alltså", "ja", "nej", "jo", "hm"]
## Words a plain decline may use beside its "nej" (round 26): "Nej, tyvärr." and "Nej, någon annan gång." A word outside
## the polite, linking, yes and no words and this list means the line says more than the talk models, so it is not a
## decline. "Nej, katten sjunger." is not one.
const DECLINE_WORDS := ["tyvärr", "inte", "idag", "ikväll", "imorgon", "just", "nu", "tid", "har", "vill", "orkar", "kan", "ska", "någon", "annan", "gång", "dag", "förlåt", "ursäkta", "nix", "nä"]


## vocab: optional set of known words (surface forms). Extra words are accepted as "another valid way" if
## they are real words from this set, or if at most two of them are not in the set (a name or a place).
## opts (0.9.81): "strict" for a grammar drill (judged word by word); "npc_line" the line being answered.
static func check(user_text: String, accepted: Array, model_reply: String, vocab: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var res := {"verdict": "wrong", "error_type": "", "message": "", "best": model_reply, "similarity": 0.0, "detail": {}}
	var u := TextUtil.normalize(user_text)
	if u.is_empty():
		res.verdict = "empty"
		res.message = "I didn't catch anything. Try again, or type your answer."
		return res

	# Round 27: a short answer that leaves words out, read against the question it answers ("Bara cykel" to "Kan du åka
	# skateboard?"). Read here, before the extra-words check, so "Nej, bara cykel." is a no with a limit and not a plain "Nej."
	# with extra words. Used only where it reads as one (context_reply.gd); a conversation only, never a grammar drill.
	var elliptic: Dictionary = {"kind": "", "detail": ""}
	if not bool(opts.get("strict", false)):
		elliptic = ContextReply.read(ContextReply.tokens_of(user_text), ContextReply.question_of(String(opts.get("npc_line", ""))), opts.get("verbs", {}), vocab)

	var best_sim := -1.0
	var best_plain := ""
	var best_key := -1.0
	for a in accepted:
		var pattern: String = a
		if pattern.contains("*"):
			# A name slot ("Jag heter *", or a bare * after "Vad heter du?") takes a name, not a sentence of the lesson:
			# "Kaffe, tack." and "Hej då!" are not names (round 20). Other slots (a food, a place) are unchanged.
			var name_slot: bool = _name_cue(pattern) or _name_cue(String(opts.get("npc_line", "")))
			if TextUtil.pattern_regex(pattern).search(u) != null and (not name_slot or _new_name_words(u, pattern, vocab)):
				res.verdict = "correct"
				res.similarity = 1.0
				res.best = pattern
				res.message = _praise(u)
				return res
			continue
		var na := TextUtil.normalize(pattern)
		if u == na:
			res.verdict = "correct"
			res.similarity = 1.0
			res.best = pattern
			res.message = _praise(u)
			return res
		var sim := TextUtil.similarity(u, na)
		if sim > best_sim:
			best_sim = sim
		# The reply judged against is the one that shares the most words with the answer (0.9.84); spelling breaks a tie.
		# Before, the closest spelling won, so "Jag jordgubbar älskar" was judged against "Jag gillar ost" and named its words.
		var key := float(_shared_words(u, na)) + 0.5 * sim + (2.0 if _same_words(u, na) else 0.0)
		if key > best_key:
			best_key = key
			best_plain = pattern
	if best_plain.is_empty():
		best_plain = model_reply
		best_sim = TextUtil.similarity(u, TextUtil.normalize(model_reply))
	res.best = best_plain
	res.similarity = best_sim

	var ut := TextUtil.tokens(user_text)
	var bt := TextUtil.tokens(best_plain)

	# en/ett mix-up (grammatical gender)
	for i in ut.size():
		if ut[i] == "en" or ut[i] == "ett":
			var swapped := ut.duplicate()
			swapped[i] = "ett" if ut[i] == "en" else "en"
			for a in accepted:
				if not String(a).contains("*") and " ".join(swapped) == TextUtil.normalize(a):
					res.verdict = "wrong"
					res.error_type = "gender"
					res.best = a
					res.message = "So close! This word takes [b]%s[/b], not [b]%s[/b]: «%s». Swedish nouns are either en-words or ett-words; you learn which one with the noun." % [swapped[i], ut[i], a]
					return res

	# Right words, wrong order (Swedish puts the verb second)
	for a in accepted:
		if String(a).contains("*"):
			continue
		# Polite words ("tack", "ja") are not part of the order: "Nej, det behövs inte, tack" is right (0.9.81)
		var at := _core(TextUtil.tokens(a))
		var order_u := _core(ut)
		# In a drill the order is judged; in a talk the same words in another order are understood (0.9.81)
		if bool(opts.get("strict", false)) and at.size() == order_u.size() and at.size() > 1 and _sorted(at) == _sorted(order_u) and " ".join(at) != " ".join(order_u):
			res.verdict = "wrong"
			res.error_type = "word_order"
			res.best = a
			res.message = "All the right words, just a different order: «%s». In Swedish questions and many sentences, the verb comes early (often second)." % a
			return res

	# Small typos (one wrong letter, or å/ä/ö typed as a/o): accepted, and pointed out
	var typo := _typo_match(ut, accepted, vocab)
	if not typo.is_empty():
		res.verdict = "close"
		res.best = typo.best
		res.similarity = 0.95
		var fixes: Array = typo.fixes
		res.message = "Almost perfect! Small typo%s: %s. It's written: «%s»." % ["s" if fixes.size() > 1 else "", ", ".join(fixes), typo.best]
		return res

	# Same meaning with or without small polite words ("Ja, en kaffe" = "En kaffe, tack")
	var u_core := _core(TextUtil.tokens(user_text))
	for a in accepted:
		if String(a).contains("*"):
			continue
		var a_core := _core(TextUtil.tokens(a))
		if a_core.size() > 0 and " ".join(a_core) == " ".join(u_core) and _polarity(ut) != "mixed":
			res.verdict = "correct"
			res.similarity = 1.0
			res.best = a
			res.message = _praise(u)
			return res
	# Polite words only ("Tack!", "Okej, tack!"): the same reply when the learner says the same polite words, however
	# often ("Tack, tack!", round 20). A different polite word is not: "Hej, tack" is not a reply to "God morgon!".
	if u_core.is_empty():
		var u_polite := _polite_set(ut)
		if not u_polite.is_empty():
			for a in accepted:
				if String(a).contains("*"):
					continue
				var at_polite := TextUtil.tokens(a)
				if _core(at_polite).is_empty() and _polite_set(at_polite) == u_polite:
					res.verdict = "alt"
					res.similarity = 1.0
					res.best = a
					res.message = "That works! Another common way to say it: «%s»." % a
					return res
	# Another valid way: all the words of an accepted reply, in the same order,
	# plus up to 3 extra real words that don't change the meaning.
	for a in accepted:
		if String(a).contains("*"):
			continue
		var a_core := _core(TextUtil.tokens(a))
		if a_core.size() == 0:
			continue
		var extras = _extras_if_subsequence(a_core, u_core)
		# A limited answer is read by context_reply.gd, not as extra words (round 27), and a verb with no subject is not an
		# extra word: "Blåbär sjunger nej." is not a "nej" with words added (_unframed_verb)
		if extras != null and extras.size() <= 3 and _polarity(ut) != "mixed" and String(elliptic.kind) == "" and not _unframed_verb(extras, ut, opts) and not _drill_extras(extras, opts, user_text, a_core):
			# Up to two words the lesson does not list are a name or a place, and are fine (0.9.81)
			var ok := true
			var unknown := 0
			for x in extras:
				if MEANING_CHANGERS.has(x):
					ok = false
				elif not vocab.is_empty() and not vocab.has(x):
					unknown += 1
			if unknown > 2:
				ok = false
			if ok:
				res.verdict = "alt"
				res.similarity = 1.0
				res.best = a
				res.message = "That works! Another common way to say it: «%s»." % a
				return res

	# Spelling or speech-recognition noise: accept, but show the exact form
	if best_sim >= CLOSE_ENOUGH:
		res.verdict = "close"
		res.message = "Yes! Small difference only. It's written: «%s»." % best_plain
		return res

	# A conversation, not a grammar drill (0.9.81): the meaning of a short answer counts, not one expected sentence
	# A verb the lesson never uses, in a sentence with no subject ("Nej, katten sjunger."): it is asked about, not counted (round 27)
	if not bool(opts.get("strict", false)) and _unmodelled_verb(ut, accepted, TextUtil.tokens(String(opts.get("npc_line", ""))), opts):
		res.verdict = "unclear"
		var asked_line: String = String(opts.get("npc_line", ""))
		res.message = "I'm not sure what you mean yet." + (" They asked: «%s»" % asked_line if asked_line != "" else "")
		return res
	var meant := {"kind": "", "place": "", "reply": best_plain}
	if not bool(opts.get("strict", false)):
		var npc_line: String = String(opts.get("npc_line", ""))
		if String(elliptic.kind) != "":
			meant = {"kind": String(elliptic.kind), "place": String(elliptic.detail), "reply": best_plain, "limit": String(elliptic.kind)}
		else:
			meant = _meaning(user_text, ut, accepted, best_plain, vocab, TextUtil.tokens(npc_line), is_yes_no_question(npc_line))
	if meant.kind == "unclear":
		res.verdict = "unclear"
		var asked := String(opts.get("npc_line", ""))
		res.message = "I'm not sure what you mean yet." + (" They asked: «%s»" % asked if asked != "" else "")
		return res
	if meant.kind != "":
		res.verdict = "understood"
		res.best = meant.reply
		res.detail = {"word": meant.place} if meant.place != "" else {}
		# Round 27: a limited answer names its kind ("limit", "no" or "yes"), so the talk can answer the limit it names
		if meant.has("limit"):
			res.detail["limit"] = meant.limit
		res.message = "I understood what you meant."
		# The natural form is offered only when there is no place to answer (the talk answers a place), and only
		# when it is a rephrase of what the learner said: it shares a word with the answer (0.9.81). Not for a limited
		# answer, which is not a rephrase of a reply (round 27).
		var rephrase := _shares(_core(ut), _core(TextUtil.tokens(meant.reply)))
		var rephrased_kind: bool = meant.kind == "yes" or meant.kind == "no" or meant.kind == "order"
		if rephrased_kind and meant.place == "" and not meant.has("limit") and rephrase and TextUtil.normalize(user_text) != TextUtil.normalize(meant.reply):
			res.message += " Here's a more natural way to say it: «%s»." % meant.reply
		return res

	# Missing words. Only words that are absent from the answer are named (0.9.81)
	var missing := _absent(ut, bt)
	if missing.size() > 0 and _all_in(ut, bt):
		if missing.size() == 1 and missing[0] == "tack":
			res.verdict = "close"
			res.message = "Good! Adding [b]tack[/b] at the end makes it polite: «%s»." % best_plain
			return res
		res.verdict = "wrong"
		res.error_type = "missing_word"
		res.message = "Nearly! You left out [b]%s[/b]: «%s»." % [", ".join(missing), best_plain]
		return res

	# A close reply with a word left out and a word that does not fit (0.9.64): name both, so the learner sees
	# what to fix. The error type stays "vocab", so the learner's problem areas are counted as before.
	# A yes where a no is needed, or the other way round (0.9.66), goes to the message below, which explains it.
	# The learner's words that the reply does not have are said in their own sentence, never joined to the
	# words left out (0.9.81). A word that is in the answer is never named as left out.
	var left_out := _absent(ut, bt)
	var wrong_words := _missing(bt, ut)
	var yes_no := _yes_no_note(ut, bt)
	if yes_no == "" and left_out.size() > 0 and left_out.size() <= 2 and wrong_words.size() <= 2:
		res.verdict = "wrong"
		res.error_type = "vocab"
		res.message = "Nearly! You left out [b]%s[/b]: «%s»." % [", ".join(left_out), best_plain]
		if not wrong_words.is_empty():
			res.message += " These do not fit this answer: %s." % _word_list(Array(wrong_words))
		return res

	# Anything else says what is missing and what does not fit, most useful first (0.9.66). The verdict and
	# the error type stay as they were, so the learner model counts the same mistakes.
	var skip: Array = ["ja", "nej"] if yes_no != "" else []
	var parts := _sort_mistakes(left_out, wrong_words, skip)
	var lines: Array = []
	if yes_no != "":
		lines.append(yes_no)
	lines.append_array(parts[0])
	var missing_txt := _word_list(parts[1])
	if missing_txt != "":
		lines.append("You left out %s." % missing_txt)
	var stray_txt := _word_list(parts[2])
	if stray_txt != "":
		lines.append("These do not fit here: %s." % stray_txt)
	var head := " ".join(lines)
	var prefix := (head + " ") if head != "" else "Not quite. "
	# The way to say it that is shown has the same yes or no as the learner's words (round 21): a "Nej" is not answered
	# with "Ja, jag vill gärna komma." The model reply is shown when it has the same side, as before.
	var shown: String = model_reply
	var side: String = _polarity(ut)
	if side != "" and side != "mixed" and _polarity(TextUtil.tokens(model_reply)) != side and _same_side(side, accepted):
		shown = _same_side_reply(side, accepted, model_reply)
	res.verdict = "wrong"
	res.error_type = "vocab"
	res.message = prefix + ("Here is one way to say it: «%s». Listen once more, then try it yourself." % shown)
	res.best = model_reply
	return res


## A yes where a no is needed, or a no where a yes is needed: the mix-up that changes the meaning most (0.9.66).
## Returns "" when the reply has no such mix-up.
static func _yes_no_note(ut: PackedStringArray, bt: PackedStringArray) -> String:
	if ut.has("nej") and bt.has("ja") and not ut.has("ja"):
		return "You wrote [b]nej[/b] (no), but this reply needs [b]ja[/b] (yes)."
	if ut.has("ja") and bt.has("nej") and not bt.has("ja"):
		return "You wrote [b]ja[/b] (yes), but this reply needs [b]nej[/b] (no)."
	return ""


## Sorts the words the reply left out and the words that do not fit (0.9.66). A word that does not fit and
## a missing word that is a typo of it ("har" for "här") become one fix. Words in `skip` (the yes/no word,
## already named) are left out. Returns [fixes, left out, does not fit].
static func _sort_mistakes(missing: PackedStringArray, extra: PackedStringArray, skip: Array) -> Array:
	var fixes: Array = []
	var left: Array = []
	var stray: Array = []
	for m in missing:
		if not skip.has(m):
			left.append(m)
	for w in extra:
		if not skip.has(w):
			stray.append(w)
	var i := 0
	while i < stray.size():
		var paired := false
		for j in left.size():
			if is_typo(stray[i], left[j]):
				fixes.append("«%s» should be «%s»." % [stray[i], left[j]])
				stray.remove_at(i)
				left.remove_at(j)
				paired = true
				break
		if not paired:
			i += 1
	return [fixes, left, stray]


## Up to three of the words, in bold, for a message: "a, b, c and more".
static func _word_list(words: Array) -> String:
	var shown: Array = []
	for w in words:
		if shown.size() == 3:
			return ", ".join(shown) + " and more"
		shown.append("[b]%s[/b]" % w)
	return ", ".join(shown)


static func is_success(result: Dictionary) -> bool:
	return result.verdict in ["correct", "close", "alt", "understood"]


static func _core(tokens: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for t in tokens:
		if not FILLERS.has(t):
			out.append(t)
	return out


## The polite words of an answer, each once, sorted (round 20): "Tack, tack" and "Tack" have the same set.
static func _polite_set(tokens: PackedStringArray) -> Array:
	var out: Array = []
	for t in tokens:
		if not out.has(t):
			out.append(t)
	out.sort()
	return out


## True if the words ask for a name: "heter" or "namn" (round 20). The name slot of a reply then takes names only.
static func _name_cue(text: String) -> bool:
	for t in TextUtil.tokens(text):
		if t == "heter" or t == "namn":
			return true
	return false


## True if a name slot takes only words the lesson does not teach (round 20): "Anna" yes, "Kaffe", "Hej" or "Va" no. The
## words the pattern gives are not the slot. With no vocabulary given, nothing is restricted.
static func _new_name_words(u: String, pattern: String, vocab: Dictionary) -> bool:
	if vocab.is_empty():
		return true
	var left: Array = Array(TextUtil.tokens(pattern.replace("*", " ")))
	for t in TextUtil.tokens(u):
		var i := left.find(t)
		if i >= 0:
			left.remove_at(i)
		elif vocab.has(t) or FILLERS.has(t):
			# "Va?", "Hm" and "Ja" are interjections the lesson lists as names, not names (round 20)
			return false
	return true


## If `needle` appears in order inside `hay`, returns the extra words of `hay`;
## otherwise returns null.
static func _extras_if_subsequence(needle: PackedStringArray, hay: PackedStringArray):
	var extras: Array = []
	var i := 0
	for t in hay:
		if i < needle.size() and t == needle[i]:
			i += 1
		else:
			extras.append(t)
	return extras if i == needle.size() else null


## True when a grammar drill's answer has an extra word that is not a polite word, in the same sentence as the answer
## (round 21). "Nej, för kallt." is not another way to say "Nej tack.": the drill asks for the short answer. A remark
## after a full stop, once the answer is complete ("Ja, jag är ny här. Jag är trött."), is a second sentence, and is not
## counted here (round 20). In a conversation a reason is fine.
static func _drill_extras(extras: Array, opts: Dictionary, user_text: String, a_core: PackedStringArray) -> bool:
	if not bool(opts.get("strict", false)):
		return false
	var content: bool = false
	for x in extras:
		if not FILLERS.has(str(x)):
			content = true
	if not content:
		return false
	# The first sentence: the text up to its first full stop, question mark or exclamation mark
	var head: String = user_text
	for mark in [".", "!", "?"]:
		var parts: PackedStringArray = head.split(mark)
		head = parts[0] if parts.size() > 0 else ""
	# No sentence break at all: the extra words are in the answer's own sentence
	if head == user_text:
		return true
	# A break: the words after it are a remark when the first sentence is the whole answer; otherwise they are part of
	# the answer's sentence, and the drill does not take them
	return " ".join(_core(TextUtil.tokens(head))) != " ".join(a_core)


static func _praise(u: String) -> String:
	var options := ["Perfect!", "Exactly right!", "Great, that's natural Swedish!", "Yes! Well said."]
	return options[absi(u.hash()) % options.size()]


static func _sorted(a: PackedStringArray) -> Array:
	var arr := Array(a)
	arr.sort()
	return arr


static func _missing(user: PackedStringArray, target: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	var pool := Array(user)
	for t in target:
		var idx := pool.find(t)
		if idx >= 0:
			pool.remove_at(idx)
		else:
			out.append(t)
	return out


static func _all_in(user: PackedStringArray, target: PackedStringArray) -> bool:
	for t in user:
		if not target.has(t):
			return false
	return true


## The words of the reply that the answer does not have anywhere (0.9.81).
static func _absent(user: PackedStringArray, target: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for t in _missing(user, target):
		if not user.has(t):
			out.append(t)
	return out


## The yes or no in a list of words: "yes", "no", "mixed" (both) or "" (neither) (0.9.81).
static func _polarity(tokens: PackedStringArray) -> String:
	var yes := false
	var no := false
	for t in tokens:
		if YES_WORDS.has(t):
			yes = true
		elif NO_WORDS.has(t):
			no = true
	if yes and no:
		return "mixed"
	if yes:
		return "yes"
	return "no" if no else ""


## True if the learner says they are not sure: "kanske", "inte säker", "vet inte" (0.9.81).
static func _unsure(tokens: PackedStringArray) -> bool:
	for i in tokens.size():
		if UNSURE_WORDS.has(tokens[i]):
			return true
		if tokens[i] == "vet" and i + 1 < tokens.size() and (tokens[i + 1] == "inte" or tokens[i + 1] == "ej"):
			return true
	return false


## True if an accepted reply (not a pattern) has the same yes or no as `p` (0.9.81).
static func _same_side(p: String, accepted: Array) -> bool:
	for a in accepted:
		if not String(a).contains("*") and _polarity(TextUtil.tokens(a)) == p:
			return true
	return false


## True if the line ends on a yes/no question: its last sentence starts with a verb and then its subject ("Vill du ...?",
## "Ska vi ...?"). "Vad vill du?" and "Hej! Hur mår du?" are not, and nor is a line that ends on a statement (round 26).
static func is_yes_no_question(line: String) -> bool:
	var s := line.strip_edges()
	if not s.ends_with("?"):
		return false
	var head := s.substr(0, s.length() - 1)
	var cut := maxi(head.rfind("."), maxi(head.rfind("!"), head.rfind("?")))
	var seg := head.substr(cut + 1) if cut >= 0 else head
	var f := TextUtil.tokens(seg)
	# "Och du?" ("And you?") and "Vill du A eller B?" (a choice) do not ask for a yes or a no
	return f.size() >= 2 and not WH_WORDS.has(f[0]) and not CONNECTIVE_WORDS.has(f[0]) and not f.has("eller") and SUBJECT_WORDS.has(f[1])


## "yes" or "no" when the reply is only that (no other yes or no in it), else "" (round 26). The lesson uses it to answer
## a refusal: "Nej, tyvärr." is "no", and "Ja, nej" is not one side.
static func yes_no_of(user_text: String) -> String:
	var p := _polarity(TextUtil.tokens(user_text))
	return p if (p == "yes" or p == "no") else ""


## True if the learner's words are a plain "no" and nothing that the talk does not model: a no with polite, linking,
## yes, no and decline words only (DECLINE_WORDS) (round 26). "Nej, tyvärr." and "Nej tack." pass; "Nej, katten sjunger."
## does not.
static func _plain_no(ut: PackedStringArray) -> bool:
	var has_no := false
	for t in ut:
		if NO_WORDS.has(t):
			has_no = true
		elif not (FILLERS.has(t) or LINKING_WORDS.has(t) or YES_WORDS.has(t) or DECLINE_WORDS.has(t)):
			return false
	return has_no


## True if the learner's extra words hold a verb of the game and the sentence has no subject: "Blåbär sjunger nej." (round 27).
## A verb with a subject is a sentence the talk can follow ("Jag vill ha kaffe, tack."), so it is not taken here.
static func _unframed_verb(extras: Array, ut: PackedStringArray, opts: Dictionary) -> bool:
	var verbs: Dictionary = opts.get("verbs", {})
	if verbs.is_empty():
		return false
	var has_verb := false
	for x in extras:
		if verbs.has(String(x)):
			has_verb = true
	if not has_verb:
		return false
	for w in ut:
		if SUBJECT_WORDS.has(w):
			return false
	return true


## True if the learner says a verb of the game that the question and the replies never use, with no subject: "Nej, katten
## sjunger." (round 27). The talk does not model that verb, so the line is asked about. A verb the lesson uses is not taken.
static func _unmodelled_verb(ut: PackedStringArray, accepted: Array, asked: PackedStringArray, opts: Dictionary) -> bool:
	var verbs: Dictionary = opts.get("verbs", {})
	if verbs.is_empty():
		return false
	var known: Array = []
	for a in accepted:
		for t in TextUtil.tokens(String(a)):
			known.append(t)
	var has_verb := false
	for w in ut:
		if verbs.has(w) and not (w in asked) and not (w in known):
			has_verb = true
	if not has_verb:
		return false
	for w in ut:
		if SUBJECT_WORDS.has(w):
			return false
	return true


## The first accepted reply with the same yes or no as `p`, else `fallback` (0.9.81).
static func _same_side_reply(p: String, accepted: Array, fallback: String) -> String:
	for a in accepted:
		if not String(a).contains("*") and _polarity(TextUtil.tokens(a)) == p:
			return String(a)
	return fallback


## True if the answer and the reply have the same words in any order, not counting the small polite ones (0.9.84).
## "får Vi se" and "Vi får se" have the same words, so the order is the only difference.
static func _same_words(user_norm: String, reply_norm: String) -> bool:
	var a := _core(TextUtil.tokens(user_norm))
	var b := _core(TextUtil.tokens(reply_norm))
	if a.is_empty() or a.size() != b.size():
		return false
	a.sort()
	b.sort()
	return a == b


## How many of the answer's words (not the small polite ones) the reply also has (0.9.84).
static func _shared_words(user_norm: String, reply_norm: String) -> int:
	var reply_words := _core(TextUtil.tokens(reply_norm))
	var n := 0
	for t in _core(TextUtil.tokens(user_norm)):
		if reply_words.has(t):
			n += 1
	return n


## True if the two word lists share a word (0.9.81).
static func _shares(a: PackedStringArray, b: PackedStringArray) -> bool:
	for t in a:
		if b.has(t):
			return true
	return false


## Reads the meaning of a short answer in a talk (0.9.81). Returns {kind, place, reply}:
##   "yes" / "no": the same yes or no as an accepted reply, with any extra words (a place, a follow-up);
##   "slot":       the same sentence with one part swapped for a name or place the lesson does not list;
##   "no":         a plain no to a yes/no question, where no accepted reply says no (round 26; see _plain_no);
##   "unclear":    not sure, a yes and a no together, or nothing shared with the reply and no yes or no to go on.
## kind "" means neither reading applies, and the usual checks decide.
static func _meaning(user_text: String, ut: PackedStringArray, accepted: Array, best_plain: String, vocab: Dictionary, asked: PackedStringArray, asks_yes_no: bool = false) -> Dictionary:
	var out := {"kind": "", "place": "", "reply": best_plain}
	var bt := TextUtil.tokens(best_plain)
	var uc := _core(ut)
	var bc := _core(bt)
	var p_user := _polarity(ut)
	if _unsure(ut) or p_user == "mixed":
		out.kind = "unclear"
		return out
	# Round 26: a plain "nej" to a yes/no question is understood, even where no accepted reply says no. The lesson's
	# replies are all yes, so a refusal used to be judged wrong and answered with the yes ("Ja, gärna!"). Only a plain
	# decline counts (_plain_no): a no with other words in it is not taken.
	if asks_yes_no and p_user == "no" and _plain_no(ut) and not _same_side(p_user, accepted):
		out.kind = "no"
		return out
	if p_user != "" and _same_side(p_user, accepted) and _missing(bc, uc).size() <= MAX_EXTRA_WORDS:
		out.place = _place(user_text, ut, bc, asked)
		# "Ja, i Arizona" to "Har du familj här i Sverige?" contradicts the question, so it is asked about. "Ja från Arizona"
		# (a place of origin) does not, so it is understood, with the place for the talk to answer (0.9.84)
		if out.place != "" and p_user == "yes" and _place_is_location(ut, bc, asked):
			out.place = ""
			out.kind = "unclear"
			return out
		out.kind = p_user
		out.reply = best_plain if _polarity(bt) == p_user else _same_side_reply(p_user, accepted, best_plain)
		return out
	if not vocab.is_empty() and _slot(uc, bc, vocab, asked):
		out.kind = "slot"
		out.place = _place(user_text, ut, bc, asked)
		return out
	if _shares(uc, bc) and uc.size() == bc.size() and _sorted(uc) == _sorted(bc) and uc != bc:
		# The same words in another order: "På konditoriet, där borta" for "Där borta, på konditoriet" (0.9.81)
		out.kind = "order"
		return out
	if not _shares(uc, bc) and (p_user == "" or _polarity(bt) == ""):
		out.kind = "unclear"
	return out


## True if the learner's words are the reply with one middle part swapped for a name or place that the
## lesson does not list ("Jag bor i Göteborg" for "Jag bor nära stationen") (0.9.81). The swapped part is at
## most three words, has a word the lesson does not list, and keeps the rest of the sentence or names a place.
## A place alone, with none of the rest of the sentence, is taken only when the line asks where ("Och var bor du?"),
## so "I Solberga." is not a slot for "God morgon!" (round 20).
static func _slot(uc: PackedStringArray, bc: PackedStringArray, vocab: Dictionary, asked: PackedStringArray) -> bool:
	var start := 0
	while start < uc.size() and start < bc.size() and uc[start] == bc[start]:
		start += 1
	var end := 0
	while end < uc.size() - start and end < bc.size() - start and uc[uc.size() - 1 - end] == bc[bc.size() - 1 - end]:
		end += 1
	var mid_u := uc.slice(start, uc.size() - end)
	var mid_b := bc.slice(start, bc.size() - end)
	if mid_u.is_empty() or mid_b.is_empty() or mid_u.size() > 3:
		return false
	var unknown := 0
	var place_word := false
	for t in mid_u:
		if MEANING_CHANGERS.has(t) or YES_WORDS.has(t) or NO_WORDS.has(t):
			return false
		if PLACE_WORDS.has(t):
			place_word = true
		elif vocab.has(t):
			return false
		else:
			unknown += 1
	if unknown == 0:
		return false
	if start + end >= 1:
		return true
	return place_word and (asked.has("var") or asked.has("vart"))


## The place the learner names after "från" or "i" ("från Arizona", "i Göteborg"), with a capital, or "" (0.9.81).
## A place the question already names ("i Sverige") is not news, so it is not taken.
static func _place(user_text: String, ut: PackedStringArray, reply_core: PackedStringArray, asked: PackedStringArray) -> String:
	var i := _place_at(ut, reply_core, asked)
	if i < 0:
		return ""
	var raw := _raw_word(user_text, ut[i + 1])
	if raw == raw.to_upper():
		raw = raw.to_lower()
	return raw.substr(0, 1).to_upper() + raw.substr(1)


## The index of the place word ("från", "i", ...) that the place follows, or -1 (0.9.84).
static func _place_at(ut: PackedStringArray, reply_core: PackedStringArray, asked: PackedStringArray) -> int:
	for i in range(ut.size() - 1):
		if not PLACE_WORDS.has(ut[i]):
			continue
		var w: String = ut[i + 1]
		if FILLERS.has(w) or LINKING_WORDS.has(w) or PLACE_WORDS.has(w) or reply_core.has(w) or asked.has(w) or YES_WORDS.has(w) or NO_WORDS.has(w):
			continue
		return i
	return -1


## True if the place says where someone is ("i Arizona", "på Kuba"), or the line asks where (var, vart). A place of
## origin ("från Arizona") does not contradict a question about being here, so it is understood (0.9.84).
static func _place_is_location(ut: PackedStringArray, reply_core: PackedStringArray, asked: PackedStringArray) -> bool:
	if asked.has("var") or asked.has("vart"):
		return true
	var i := _place_at(ut, reply_core, asked)
	return i >= 0 and (ut[i] == "i" or ut[i] == "på")


## The word as the learner typed it (with its capitals), or the word itself if it is not found (0.9.81).
static func _raw_word(user_text: String, word: String) -> String:
	for raw in user_text.split(" ", false):
		if TextUtil.normalize(_bare(raw)) == word:
			return _bare(raw)
	return word


## The word with punctuation taken off both ends (0.9.81).
static func _bare(raw: String) -> String:
	var s := raw.strip_edges()
	while s.length() > 0 and EDGE_PUNCT.contains(s.substr(0, 1)):
		s = s.substr(1)
	while s.length() > 0 and EDGE_PUNCT.contains(s.substr(s.length() - 1, 1)):
		s = s.substr(0, s.length() - 1)
	return s



## Finds an accepted reply that differs from the user's words only by small
## typos. Returns {best, fixes} or {}.
static func _typo_match(ut: PackedStringArray, accepted: Array, vocab: Dictionary) -> Dictionary:
	for a in accepted:
		if String(a).contains("*"):
			continue
		var at := TextUtil.tokens(a)
		for pair in [[ut, at], [_core(ut), _core(at)]]:
			var u: PackedStringArray = pair[0]
			var t: PackedStringArray = pair[1]
			if u.size() == 0 or u.size() != t.size():
				continue
			var fixes: Array = []
			var ok := true
			for i in u.size():
				if u[i] == t[i]:
					continue
				if is_typo(u[i], t[i]) and not _other_word(u[i], t[i], vocab):
					fixes.append("«%s» → [b]%s[/b]" % [u[i], t[i]])
				else:
					ok = false
					break
			if ok and fixes.size() > 0:
				return {"best": a, "fixes": fixes}
	return {}


## True if `typed` is probably a typo of `word` (not a different word).
static func is_typo(typed: String, word: String) -> bool:
	if _no_dots(typed) == _no_dots(word):
		return true                      # å/ä/ö typed as a/o
	var shortest := mini(typed.length(), word.length())
	if shortest <= 2:
		return false                     # en/ett, du/de...: real grammar differences
	var d := TextUtil.levenshtein(typed, word)
	return d <= 1 or (shortest >= 6 and d <= 2)


static func _no_dots(t: String) -> String:
	return t.replace("å", "a").replace("ä", "a").replace("ö", "o")


## True if the typed word is a word the lesson knows and is not the reply's word ("nej" for "hej", "hem" for "hej"): a
## different word, not a misspelling (round 20). The å/ä/ö typing is still a typo ("far" for "får").
static func _other_word(typed: String, word: String, vocab: Dictionary) -> bool:
	return not vocab.is_empty() and vocab.has(typed) and _no_dots(typed) != _no_dots(word)
