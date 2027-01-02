# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## What a named townsperson looks like. You get to know these people, so they look the same every time the game starts.
## Colours that data/<language>/world.json does not give are drawn from the person's id, never from the name.
extends RefCounted

const SKINS := ["#FBE0CF", "#F3CDB0", "#E3AE88", "#C68B59", "#A0663D", "#6B4128"]
const HAIRS := ["#1F1A17", "#5B3A29", "#8B5A2B", "#D9A441", "#F2D98B", "#B5562B", "#C8C8C8"]


static func of(person: Dictionary, shirts: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = String(person["id"]).hash()
	# all three are drawn, also when the data gives one, so that adding one to the data leaves the others as they were
	var skin: String = SKINS[rng.randi() % SKINS.size()]
	var hair: String = HAIRS[rng.randi() % HAIRS.size()]
	var shirt: String = shirts[rng.randi() % shirts.size()]
	return {"skin": person.get("skin", skin), "hair": person.get("hair", hair), "shirt": person.get("shirt", shirt),
		"hair_style": person.get("hair_style", "short"), "outfit": person.get("outfit", "shirt"),
		"lashes": person.get("gender", "f") == "f", "build": person.get("build", "average"),
		"height": float(person.get("height", 1.0)), "mood": person.get("mood", "kind")}
