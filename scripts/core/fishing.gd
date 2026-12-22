# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Fishing from the harbour quay (0.9.76): the rules of a cast, a bite and a catch.
##
## Nothing is rolled. Each cast has a fixed bite time and a fixed species, worked out from the in-game day
## and the cast's number in that day, so the same day always gives the same casts. A fish is caught only when
## the player presses in the short window after the bite: skill, not chance. Each species pays a fixed number
## of in-game kronor; the first catch of each species also gives an XP bonus. There is no rare catch and no
## random reward: every reward is fixed and known in advance (the design doc, section 4). A day allows MAX_CASTS
## casts, which caps what fishing can pay in one game day.
##
## Written in the plain subset of GDScript that tools/test_fishing.py can run without Godot (see calendar.gd).
extends RefCounted

const SPECIES: Array = [
	{"id": "abborre", "sv": "Abborre", "en": "perch", "kr": 25, "xp": 12},
	{"id": "moerts", "sv": "Mört", "en": "roach", "kr": 15, "xp": 8},
	{"id": "gadda", "sv": "Gädda", "en": "pike", "kr": 45, "xp": 20},
	{"id": "braxen", "sv": "Braxen", "en": "bream", "kr": 30, "xp": 15},
	{"id": "id", "sv": "Id", "en": "ide", "kr": 35, "xp": 16},
]
const MAX_CASTS: int = 12        # casts in one in-game day
const BITE_FROM: float = 3.0     # seconds from the cast to the bite, at the earliest
const BITE_STEPS: int = 40       # the bite comes 3.0 to 6.9 seconds after the cast (tenths of a second)
const WINDOW: float = 0.8        # seconds after the bite that the player has to press
const SPOT_X: float = -11.5      # where the player stands to fish: on the west harbour quay piece, clear of its edges (the bridge gap is x -8..8)
const SPOT_Z: float = -54.5      # (the quay is walkable from z -56.5 to -53.5, see world.gd)


## A new fishing record: the day it belongs to, the casts used that day, the fish caught by species, and the
## kronor earned.
static func new_state() -> Dictionary:
	return {"day": -1, "casts": 0, "caught": {}, "kr": 0}


## Starts a new in-game day's casts when the day has changed. Returns the same state.
static func roll(state: Dictionary, game_day: int) -> Dictionary:
	if int(state["day"]) != game_day:
		state["day"] = game_day
		state["casts"] = 0
	return state


## A number that depends only on the day and the cast number. The species and the bite come from it.
static func mix(game_day: int, cast_no: int) -> int:
	return (game_day * 7919 + cast_no * 104729 + 12345) % 1000003


## The species (an index into SPECIES) that a cast takes.
static func species_of(game_day: int, cast_no: int) -> int:
	return mix(game_day, cast_no) % SPECIES.size()


## Seconds from the cast to the bite: 3.0 to 6.9, the same for the same cast.
static func bite_after(game_day: int, cast_no: int) -> float:
	var h: int = int(float(mix(game_day, cast_no)) / float(SPECIES.size()))
	return BITE_FROM + float(h % BITE_STEPS) / 10.0


## Uses one of the day's casts. Returns {ok, cast_no, bite, species}. ok is false when the day's casts are used up.
static func cast(state: Dictionary, game_day: int) -> Dictionary:
	roll(state, game_day)
	var n: int = int(state["casts"])
	if n >= MAX_CASTS:
		return {"ok": false, "cast_no": n, "bite": 0.0, "species": -1}
	var cast_no: int = n + 1
	state["casts"] = cast_no
	return {"ok": true, "cast_no": cast_no, "bite": bite_after(game_day, cast_no), "species": species_of(game_day, cast_no)}


## Judges a press at press_t seconds after the cast, for a fish that bites at bite_t. Returns:
## "none" (no press), "early" (before the bite), "hooked" (inside the window) or "late" (after the window).
static func judge(press_t: float, bite_t: float) -> String:
	if press_t < 0.0:
		return "none"
	if press_t < bite_t:
		return "early"
	if press_t <= bite_t + WINDOW:
		return "hooked"
	return "late"


## Records a catch of species idx. Returns {kr, xp, first}: kronor are fixed per species; the XP is 2 for every fish,
## and the species' own XP the first time it is caught.
static func record_catch(state: Dictionary, idx: int) -> Dictionary:
	var sp: Dictionary = SPECIES[idx]
	var id: String = sp["id"]
	var caught: Dictionary = state["caught"]
	var before: int = int(caught.get(id, 0))
	caught[id] = before + 1
	state["kr"] = int(state["kr"]) + int(sp["kr"])
	var first: bool = before == 0
	var xp: int = 2
	if first:
		xp = int(sp["xp"])
	return {"kr": int(sp["kr"]), "xp": xp, "first": first}


## The number of fish of one species caught so far.
static func count_of(state: Dictionary, idx: int) -> int:
	var sp: Dictionary = SPECIES[idx]
	var caught: Dictionary = state["caught"]
	return int(caught.get(sp["id"], 0))


## How many species have been caught at least once.
static func species_found(state: Dictionary) -> int:
	var n: int = 0
	var caught: Dictionary = state["caught"]
	for i in range(SPECIES.size()):
		if int(caught.get(SPECIES[i]["id"], 0)) > 0:
			n = n + 1
	return n
