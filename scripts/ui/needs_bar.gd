# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Small panel at the top left: your kronor and seven bars. Mat (food), Törst
## (thirst), Toalett (toilet), Energi (energy), Form (fitness), Hälsa (health) and Utseende
## (appearance, 0.9.38). Hover over a bar for the English.
extends PanelContainer

const ROWS := [
	["hunger", "Mat", "Food: fill up at a café or shop, or eat from your fridge at home."],
	["thirst", "Törst", "Thirst: drink at a café or shop, or from a drinking fountain (dricksfontän)."],
	["toilet", "Toalett", "Toilet: use a public toilet (WC) on a pavement. If you wait too long, you have an accident."],
	["energy", "Energi", "Energy: sleep at home to fill it up. Shifts and exercise use it."],
	["fitness", "Form", "Form: the gym, dancing, walking, running and cycling all build form. It goes up only when you sleep, so the training of the day counts at bedtime. Gym needs a membership."],
	["health", "Hälsa", "Health: food matters most. Fruit, vegetables, water and wholegrain bread raise it; sweets, fizzy drinks and fast food lower it. Exercise and pharmacy goods help a little."],
	["looks", "Utseende", "Appearance: fitness, health, the clothes you wear, your haircut and a recent shower (at home). Low health shows on the body."],
]

var _money: Label
var _bars: Dictionary = {}
var _quests: Label
# The fill of each bar: green, yellow below 20 %, red below 10 % (0.9.39). Made once and shared.
var _fill_ok := StyleBoxFlat.new()
var _fill_low := StyleBoxFlat.new()
var _fill_empty := StyleBoxFlat.new()


func _ready() -> void:
	position = Vector2(12, 44)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_ok.bg_color = Color("#4CAF50")
	_fill_low.bg_color = Color("#E8C23A")
	_fill_empty.bg_color = Color("#D64545")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	add_child(box)
	_money = Label.new()
	_money.tooltip_text = "Kronor: your money. Earn it at a job, spend it at shops and cafés."
	box.add_child(_money)
	for row in ROWS:
		var line := HBoxContainer.new()
		line.tooltip_text = String(row[2])
		var lab := Label.new()
		lab.text = String(row[1])
		lab.custom_minimum_size = Vector2(56, 0)
		lab.tooltip_text = String(row[2])
		lab.mouse_filter = Control.MOUSE_FILTER_PASS
		line.add_child(lab)
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(130, 14)
		bar.tooltip_text = String(row[2])
		bar.mouse_filter = Control.MOUSE_FILTER_PASS
		bar.add_theme_stylebox_override("fill", _fill_ok)
		line.add_child(bar)
		box.add_child(line)
		_bars[String(row[0])] = bar
	_quests = Label.new()
	_quests.add_theme_font_size_override("font_size", 14)
	_quests.tooltip_text = "Today's three missions. Open Goals & missions (G) to see the details, the streak and the word of the day."
	_quests.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_quests)


func refresh() -> void:
	_money.text = "Kronor: %d kr" % Life.kronor
	_set_bar("hunger", Life.hunger)
	_set_bar("thirst", Life.thirst)
	_set_bar("toilet", Life.toilet)
	_set_bar("energy", Life.energy)
	_set_bar("fitness", Life.fitness)
	_set_bar("health", Life.health)
	_set_bar("looks", Life.appearance())
	var lines: PackedStringArray = PackedStringArray()
	for id in Progress.today_missions()["picks"]:
		var s: Dictionary = Progress.mission_status(String(id))
		lines.append("%s %s  %d / %d" % ["[x]" if bool(s["done"]) else "[ ]", s["short"], int(s["value"]), int(s["target"])])
	_quests.text = "Dagens uppdrag\n" + "\n".join(lines)


## Sets one bar, and colours its fill for how empty it is (0.9.39).
func _set_bar(id: String, value: float) -> void:
	var bar := _bars[id] as ProgressBar
	bar.value = value
	var style: StyleBoxFlat = _fill_ok
	if value < 10.0:
		style = _fill_empty
	elif value < 20.0:
		style = _fill_low
	bar.add_theme_stylebox_override("fill", style)
