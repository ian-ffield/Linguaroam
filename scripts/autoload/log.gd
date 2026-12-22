# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The console. Everything the app does is written here in plain language,
## shown on the loading screen and in View > Console.
extends Node

signal line_added(text: String)

var lines: PackedStringArray = []


func info(msg: String) -> void:
	_add("INFO", msg)


func ok(msg: String) -> void:
	_add(" OK ", msg)


func warn(msg: String) -> void:
	_add("WARN", msg)


func error(msg: String) -> void:
	_add("FAIL", msg)
	push_error(msg)


func _add(level: String, msg: String) -> void:
	var line := "[%s] %s  %s" % [Time.get_time_string_from_system(), level, msg]
	lines.append(line)
	if lines.size() > 2000:
		lines.remove_at(0)
	print(line)
	line_added.emit(line)
