# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Shared set-up for the visual QA tools (audit_scene.gd and render_shots.gd).
## It builds the town the same way main.gd does (language pack, input actions, graphics
## level, world.build), but without the game UI, the saves or the learner state.
## Both tools must run as a scene (see tools/audit_scene.tscn): a plain --script run cannot
## see the autoloads (Content, Settings, Log) that the world code uses.
extends RefCounted

const WorldScript := preload("res://scripts/world/world.gd")
const Mat := preload("res://scripts/world/materials.gd")


## Builds the town under `parent` with the clock at `hour`. Returns the world node.
static func build_town(parent: Node, hour: float) -> Node:
	setup_input()
	if not Content.load_language("sv"):
		push_error("qa_boot: could not load the language pack")
	Mat.set_quality(int(Settings.get_value("graphics_quality")))
	var world = WorldScript.new()
	world.name = "World"
	parent.add_child(world)
	world.build(Content.world)
	world.apply_quality(int(Settings.get_value("graphics_quality")))
	world.day_hour = hour
	return world


## The same actions main.gd sets up, so the player and the camera scripts can read them.
static func setup_input() -> void:
	var actions := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"turn_left": [KEY_A, KEY_LEFT], "turn_right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "jump": [KEY_SPACE],
	}
	for action in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in actions[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
