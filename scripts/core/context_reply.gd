# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Reads a short answer that leaves words out, against the yes/no question the NPC has just asked (round 27).
##
## Pure functions, no scene and no autoloads, so tools/test_dialogue.py can run them the way it runs tutor.gd. The
## answer checker (lessons, answer_checker.gd) and the talk engine (free talk, dialogue.gd) both preload this file.
## Both give it words made the same way, by tokens_of(): lowercase, with å ä ö kept.
##
## The example: the NPC asks "Kan du åka skateboard?" and the learner says "Bara cykel." The learner's words leave out
## the verb and the rest of the question. The reading takes the verb from the question and puts the new word in the
## place of the asked one, so "Bara cykel" means "Jag kan bara åka cykel": the learner rides only a bike.
##
## Readings (kind):
##   "limit"   a limit to a different word, which says nothing about yes or no: "Har du familj här?" "Bara mamma."
##   "no"      a limit to a different word where the question asks about ability or liking (kan, vill, ska, får, gillar,
##             tycker, älskar): "Kan du åka skateboard?" "Bara cykel." is no for skateboard, and only a bike. "Nej, bara
##             cykel." is the same no, said outright.
##   "yes"     a yes with a limit: a time or a place ("Bara på lördag"), a degree ("Bara lite", "Ibland"), or the
##             question's own word ("Bara skateboard"). detail is the limit, or "" when there is none.
##   "unclear" shaped like an answer, but not clear: "Bara." on its own, a limit on a verb ("Bara sjunger."), "Också
##             cykel." (also: an addition, or a new thing?), "Ja, bara cykel." (yes and a different thing, for an ability).
##   ""        not an elliptical answer. The usual rules decide, and nothing changes.
##
## A fragment is never read this way when the learner is saying a sentence (a subject word: "Jag bor bara här."), when
## it is an order (a determiner: "Bara en kaffe, tack."), or when it is unsure ("Kanske bara cykel."). A noun on its own
## ("Cykel.") is left to the usual rules too: it may be an order.

const LIMIT_WORDS: Array = ["bara", "endast", "enbart"]
const ALSO_WORDS: Array = ["också", "ocksa", "dessutom"]
const DEGREE_WORDS: Array = ["lite", "ibland", "ganska"]
const YES_WORDS: Array = ["ja", "jo", "visst", "absolut", "gärna", "garna"]
const NO_WORDS: Array = ["nej", "nä", "inte", "ingen", "inget", "inga", "aldrig"]
const UNSURE_WORDS: Array = ["kanske", "tveksamt", "hm", "hmm", "säker"]
const ALL_SUBJECTS: Array = ["jag", "du", "vi", "ni", "han", "hon", "man", "de", "den", "det"]
const DETERMINERS: Array = ["en", "ett", "några", "något", "någon", "det", "den", "de"]
const WH_WORDS: Array = ["vad", "var", "när", "vem", "vilken", "vilket", "vilka", "hur", "varför", "vart", "varifrån"]
const CONNECTIVE_WORDS: Array = ["och", "men", "eller", "så", "ju", "alltså", "ja", "nej", "jo", "hm"]
const FUNCTION_WORDS: Array = ["och", "att", "som", "med", "till", "av", "för", "tack", "tackar", "hej", "okej", "ursäkta", "men", "ju", "då", "va"]
## The question's verb, when the answer is about what the learner can or likes to do.
const ABILITY_VERBS: Array = ["kan", "vill", "ska", "får", "gillar", "tycker", "älskar", "orkar"]
## Words that make a limit a time or a place: "Bara på lördag", "Bara efter skolan".
const TIME_WORDS: Array = ["idag", "imorgon", "ikväll", "nu", "varje", "lördag", "söndag", "måndag", "tisdag", "onsdag", "torsdag", "fredag", "morgon", "kväll", "helg", "helgen", "vecka", "dag", "timme", "förmiddag", "eftermiddag"]
const PLACE_TIME_WORDS: Array = ["på", "i", "efter", "under", "vid", "om"]
## Most words a limit may name, and most of them that the lesson does not know (a name or a place).
const MAX_DETAIL_WORDS: int = 3
const MAX_UNKNOWN_WORDS: int = 2


## The words of a line, lowercase, with punctuation taken away. å ä ö are kept.
static func tokens_of(text: String) -> Array:
	var s: String = text.to_lower()
	for ch in [".", ",", "!", "?", ";", ":", "\"", "«", "»", "(", ")", "…", "–", "—"]:
		s = s.replace(ch, " ")
	var out: Array = []
	for w in s.split(" ", false):
		out.append(w)
	return out


## The words of the last sentence of an NPC's line, when the line ends on a question. [] otherwise.
static func question_of(line: String) -> Array:
	var s: String = line.strip_edges()
	if not s.ends_with("?"):
		return []
	var cut: int = -1
	for i in range(len(s) - 1):
		if s[i] in [".", "!", "?"]:
			cut = i
	return tokens_of(s.substr(cut + 1))


## Reads the learner's fragment against the question's words (see the header). frag is tokens_of() of the learner's
## words, question is question_of() of the NPC's line, verbs holds the game's verb forms, and vocab the words the lesson
## knows. Returns {kind, detail}; kind "" means the usual rules decide.
static func read(frag: Array, question: Array, verbs: Dictionary = {}, vocab: Dictionary = {}) -> Dictionary:
	var none: Dictionary = {"kind": "", "detail": ""}
	var unclear: Dictionary = {"kind": "unclear", "detail": ""}
	# Only a yes/no question has a verb first, then a subject ("Kan du ...?"). "Vad vill du?" and "Och du?" have not.
	# A verb and a subject are enough: "Förstår du?" has nothing left to borrow, so "Bara lite." is still a yes.
	if len(question) < 2:
		return none
	var q_verb: String = str(question[0])
	if q_verb in WH_WORDS or q_verb in CONNECTIVE_WORDS or ("eller" in question) or not (str(question[1]) in ALL_SUBJECTS):
		return none
	var asked: Array = []
	for i in range(2, len(question)):
		asked.append(str(question[i]))
	var yes: bool = false
	var no: bool = false
	var limit: bool = false
	var also: bool = false
	var degree: bool = false
	var content: Array = []
	var rest: Array = []
	for w in frag:
		var word: String = str(w)
		if word in ALL_SUBJECTS or word in DETERMINERS or word in UNSURE_WORDS:
			return none
		if word in YES_WORDS:
			yes = true
		elif word in NO_WORDS:
			no = true
		elif word in LIMIT_WORDS:
			limit = true
		elif word in ALSO_WORDS:
			also = true
		elif word in DEGREE_WORDS:
			degree = true
		elif word in FUNCTION_WORDS:
			pass
		else:
			content.append(word)
			if not (word in asked):
				rest.append(word)
	if yes and no:
		return none

	if also:
		# "Också cykel": an addition to the question, or a new thing. Not guessed.
		if len(rest) > 0:
			return unclear
		if len(content) > 0 and not no:
			return {"kind": "yes", "detail": ""}
		return none

	if not limit:
		# "Lite." and "Ibland." on their own: a yes with a degree.
		if degree and len(content) == 0 and not no:
			return {"kind": "yes", "detail": ""}
		# A noun or two on their own, with no yes or no ("Cykel." to "Kan du åka skateboard?"): it may answer the question or
		# be an order or a topic, so it is asked about, not counted (round 27). A verb is not a noun: it is left alone.
		if not yes and not no and len(content) > 0 and len(content) <= 2:
			var has_verb: bool = false
			for w in content:
				if str(w) in verbs:
					has_verb = true
			if not has_verb:
				return unclear
		return none

	# A limit ("bara", "endast", "enbart"): only the question's own word, or a different word
	if len(rest) == 0:
		if len(content) == 0 and not degree:
			return unclear
		if no and degree:
			return unclear
		if no:
			return none
		return {"kind": "yes", "detail": ""}

	if len(rest) > MAX_DETAIL_WORDS:
		return unclear
	var unknown: int = 0
	var detail: String = ""
	var condition: bool = false
	for w in rest:
		var word: String = str(w)
		if word in verbs:
			return unclear
		if len(vocab) > 0 and not (word in vocab):
			unknown += 1
		if word in TIME_WORDS or word in PLACE_TIME_WORDS:
			condition = true
		detail = (detail + " " + word) if detail != "" else word
	if unknown > MAX_UNKNOWN_WORDS:
		return unclear

	var ability: bool = q_verb in ABILITY_VERBS
	if yes:
		if condition:
			return {"kind": "yes", "detail": detail}
		# "Ja, bara cykel" to "Kan du åka skateboard?": yes, and a different thing, which does not fit an ability
		if ability:
			return unclear
		return {"kind": "yes", "detail": detail}
	if no:
		return {"kind": "no", "detail": detail}
	if condition:
		return {"kind": "yes", "detail": detail}
	if ability:
		return {"kind": "no", "detail": detail}
	return {"kind": "limit", "detail": detail}


## What the talk says back to a limited answer (kind from read(), detail the limit). Swedish and English.
static func reply(kind: String, detail: String) -> Dictionary:
	if kind == "limit":
		return {"sv": "Okej, bara «" + detail + "».", "en": "Okay, only “" + detail + "”."}
	if kind == "no":
		return {"sv": "Okej, då bara «" + detail + "».", "en": "Okay, then only “" + detail + "”."}
	if kind == "yes":
		if detail == "":
			return {"sv": "Okej, bra!", "en": "Okay, good!"}
		return {"sv": "Okej, «" + detail + "» då.", "en": "Okay, “" + detail + "” then."}
	return {"sv": "", "en": ""}
