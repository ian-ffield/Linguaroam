# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Hidden finds (0.9.41, expanded in 0.9.42): small gold objects tucked away in corners of the town, and four
## secret easter eggs with no object at all. They are not on the map. Walk up to one and press E to pick it up.
## Each gives a little kronor and a Swedish phrase with its meaning, kept in the Finds book. Where each one is
## fixed, so nothing is random, and nothing is for sale. Secret ones have no hint and no list entry until found.
##
## Fields: id, name (Swedish), name_en, phrase (Swedish), phrase_en, fact (what it means in Sweden), reward (kronor),
## hint (where it is, shown in the book until found; empty for secrets), pos (x, y, z in the town; y is 0 on the ground),
## secret (optional; true for an easter egg).
const LIST := [
	{"id": "lagom", "name": "Lagom", "name_en": "Just right", "phrase": "Lagom är bäst.", "phrase_en": "Just enough is best.",
		"fact": "Lagom means not too much and not too little. Many Swedes use it as a way of life.",
		"reward": 20, "hint": "by a garden fence, west of the centre", "pos": Vector3(-67.5, 0, -16.5)},
	{"id": "allemansratten", "name": "Allemansrätten", "name_en": "Right of public access", "phrase": "Du får gå här.", "phrase_en": "You may walk here.",
		"fact": "Allemansrätten lets people walk, camp for a night and pick wild berries on most land, as long as they respect it.",
		"reward": 25, "hint": "just past the south-east corner of a garden plot", "pos": Vector3(-30.5, 0, 17.0)},
	{"id": "fika", "name": "Fika", "name_en": "Coffee break", "phrase": "Ska vi ta en fika?", "phrase_en": "Shall we have a coffee break?",
		"fact": "Fika is a coffee break, usually with something sweet, and it is a social habit as much as a drink.",
		"reward": 30, "hint": "at the north edge of the forest", "pos": Vector3(-64.0, 0, 20.5)},
	{"id": "lordagsgodis", "name": "Lördagsgodis", "name_en": "Saturday sweets", "phrase": "Får jag en påse?", "phrase_en": "May I have a bag?",
		"fact": "Lördagsgodis is the Saturday sweets tradition: many families let children choose sweets once a week.",
		"reward": 35, "hint": "beside a garden plot's north-east corner", "pos": Vector3(-30.5, 0, -18.5)},
	{"id": "tack_for_maten", "name": "Tack för maten", "name_en": "Thanks for the food", "phrase": "Tack för maten!", "phrase_en": "Thanks for the food!",
		"fact": "Swedes often say this after a meal, to the cook or the host, even when eating at home.",
		"reward": 40, "hint": "in the park, on the east side", "pos": Vector3(60.0, 0, -16.0)},
	{"id": "hej_da", "name": "Hej då", "name_en": "Goodbye", "phrase": "Hej då, vi ses!", "phrase_en": "Bye, see you!",
		"fact": "Hej då means goodbye. Vi ses means see you, and it is a friendly way to end a meeting.",
		"reward": 50, "hint": "in the park, by the gate's side path", "pos": Vector3(34.0, 0, 16.0)},
	{"id": "godmorgon", "name": "Godmorgon", "name_en": "Good morning", "phrase": "God morgon!", "phrase_en": "Good morning!",
		"fact": "God morgon is said until about the middle of the day. In the evening people say god kväll instead.",
		"reward": 15, "hint": "north-east of the square, by the shop", "pos": Vector3(18.0, 0, -19.5)},
	{"id": "tack_sa_mycket", "name": "Tack så mycket", "name_en": "Thank you very much", "phrase": "Tack så mycket!", "phrase_en": "Thank you very much!",
		"fact": "Adding så mycket to tack makes it warmer. Swedes use it often, even for small favours.",
		"reward": 20, "hint": "by the allotments' east fence", "pos": Vector3(-29.5, 0, -15.0)},
	{"id": "ursakta", "name": "Ursäkta", "name_en": "Excuse me", "phrase": "Ursäkta, var är tåget?", "phrase_en": "Excuse me, where is the train?",
		"fact": "Ursäkta means excuse me or sorry, and it is the polite way to get someone's attention.",
		"reward": 20, "hint": "in the allotments, west of the paths", "pos": Vector3(-52.0, 0, -2.0)},
	{"id": "jag_forstar_inte", "name": "Jag förstår inte", "name_en": "I don't understand", "phrase": "Jag förstår inte.", "phrase_en": "I don't understand.",
		"fact": "This is one of the most useful sentences for a learner. Swedes are usually glad to slow down or say it another way.",
		"reward": 25, "hint": "in the park, near the centre", "pos": Vector3(30.0, 0, 4.0)},
	{"id": "kanelbulle", "name": "Kanelbulle", "name_en": "Cinnamon bun", "phrase": "En kanelbulle, tack.", "phrase_en": "A cinnamon bun, please.",
		"fact": "The kanelbulle is a sweet roll with cinnamon. Sweden even has a cinnamon bun day, on 4 October.",
		"reward": 25, "hint": "in the square, near a bench", "pos": Vector3(-6.0, 0, 8.0)},
	{"id": "glad_midsommar", "name": "Glad midsommar!", "name_en": "Happy midsummer", "phrase": "Glad midsommar!", "phrase_en": "Happy midsummer!",
		"fact": "Midsummer is one of the biggest Swedish holidays, celebrated in late June with flowers, dancing and herring.",
		"reward": 30, "hint": "by the station square", "pos": Vector3(-11.0, 0, 15.0)},
	{"id": "varsagod", "name": "Varsågod", "name_en": "Here you are", "phrase": "Varsågod.", "phrase_en": "Here you are. / You're welcome.",
		"fact": "Varsågod is said when you hand something over, or when you invite someone to go ahead.",
		"reward": 30, "hint": "on the west side of the square", "pos": Vector3(-11.0, 0, -3.0)},
	{"id": "ha_en_bra_dag", "name": "Ha en bra dag", "name_en": "Have a good day", "phrase": "Ha en bra dag!", "phrase_en": "Have a good day!",
		"fact": "Ha en bra dag is a friendly goodbye in shops and offices, and it is often said with a smile.",
		"reward": 35, "hint": "in the allotments, between the plots", "pos": Vector3(-48.0, 0, 4.0)},
	{"id": "vilken_fin_dag", "name": "Vilken fin dag!", "name_en": "What a lovely day!", "phrase": "Vilken fin dag!", "phrase_en": "What a lovely day!",
		"fact": "Swedes talk about the weather a lot, and a sunny day is often the start of a conversation.",
		"reward": 40, "hint": "in the park, on the east side", "pos": Vector3(50.0, 0, -8.0)},
	{"id": "det_ar_morkt_ute", "name": "Det är mörkt ute", "name_en": "It is dark outside", "phrase": "Det är mörkt ute nu.", "phrase_en": "It is dark outside now.",
		"fact": "In winter the days are short in Sweden, and this is a common remark about the time of day.",
		"reward": 45, "hint": "down by the harbour", "pos": Vector3(-10.0, 0, -50.0)},
	{"id": "egg_tomten", "name": "Tomten", "name_en": "The tomte", "phrase": "Tomten kommer på julafton.", "phrase_en": "The tomte comes on Christmas Eve.",
		"fact": "A tomte is a small gnome from Swedish folklore who looks after the house and the animals. Many people leave porridge out for him at Christmas.",
		"reward": 60, "hint": "", "pos": Vector3(-30.0, 0, 30.0), "secret": true},
	{"id": "egg_bank", "name": "Här sitter man bra", "name_en": "A good place to sit", "phrase": "Här sitter man bra.", "phrase_en": "One sits well here.",
		"fact": "A cosy saying Swedes use when they find a good place to rest for a while.",
		"reward": 60, "hint": "", "pos": Vector3(62.0, 0, 14.0), "secret": true},
	{"id": "egg_blasten", "name": "Det blåser idag", "name_en": "It is windy today", "phrase": "Det blåser idag.", "phrase_en": "It's windy today.",
		"fact": "Swedes talk about the weather all the time. Det blåser is a common way to start small talk.",
		"reward": 60, "hint": "", "pos": Vector3(8.0, 0, -40.0), "secret": true},
	{"id": "egg_vanta", "name": "Vänta här", "name_en": "Wait here", "phrase": "Vänta här, tack.", "phrase_en": "Wait here, please.",
		"fact": "A useful phrase on a station platform, and everywhere else you need someone to wait for you.",
		"reward": 60, "hint": "", "pos": Vector3(14.0, 0, 22.0), "secret": true},
]


## The find with this id, or {} when there is none.
static func get_find(id: String) -> Dictionary:
	for f in LIST:
		var d: Dictionary = f
		if String(d.get("id", "")) == id:
			return d
	return {}


## How many finds are not secret: the ones listed in the book (0.9.42).
static func regular_count() -> int:
	var n := 0
	for f in LIST:
		if not bool((f as Dictionary).get("secret", false)):
			n += 1
	return n
