# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The harbour fishing window (0.9.76): cast from the quay, wait for the bite, then press in the short window after
## it to hook the fish. The rules are in scripts/core/fishing.gd and the calendar in calendar.gd (tools/test_fishing.py).
## This window runs the timing and pays out through Life and Progress; it tells the game about a catch by a signal.
extends "res://scripts/ui/ui_window.gd"

const Fishing := preload("res://scripts/core/fishing.gd")
const Cal := preload("res://scripts/core/calendar.gd")

## A line for the game's toast: a catch, or the day's news.
signal message(text: String, seconds: float)

var _world = null               # the world (world.gd): the town clock's hour
var _day: int = 0               # the in-game day
var _hour: float = 10.0         # the clock's hour, kept up to date while the window is open
var _phase: String = "idle"     # "idle", "waiting" (the line is in the water) or "bite" (press now)
var _t: float = 0.0             # seconds since the cast
var _bite_t: float = 0.0        # seconds from the cast to the bite
var _species: int = -1          # the fish on this cast (an index into Fishing.SPECIES)
var _tick: float = 0.0          # counts to the next refresh of the day's text, once a second
var _info: RichTextLabel
var _status: RichTextLabel
var _cast_btn: Button


func _init() -> void:
	super("Fiske · Fishing", Vector2i(620, 460))
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.fit_content = true
	body.add_child(_info)

	_cast_btn = Button.new()
	_cast_btn.custom_minimum_size = Vector2(0, 44)
	_cast_btn.tooltip_text = "Cast the line, then press again when the fish bites. The press has to come inside the short window after the bite."
	_cast_btn.pressed.connect(_press)
	body.add_child(_cast_btn)

	_status = RichTextLabel.new()
	_status.bbcode_enabled = true
	_status.fit_content = true
	body.add_child(_status)

	var close_btn := Button.new()
	close_btn.text = "Stäng · Close (Esc)"
	close_btn.pressed.connect(close_window)
	body.add_child(close_btn)


## Lets the window read the town clock (world.gd, day_hour).
func setup(w) -> void:
	_world = w


## Opens the window for the current game day and hour.
func open_window() -> void:
	_day = Progress.game_day()
	if _world != null:
		_hour = float(_world.day_hour)
	_phase = "idle"
	_status.text = "Välj Kasta när du vill börja. · Choose Cast when you want to start."
	_refresh()
	open()


func close_window() -> void:
	hide()


## The day's state: the date, the season, what the fishing hours say now, the casts left and what has been caught.
func _refresh() -> void:
	_day = Progress.game_day()
	var st: Dictionary = Progress.fishing_state()
	Fishing.roll(st, _day)
	var left: int = Fishing.MAX_CASTS - int(st.get("casts", 0))
	_info.text = "[b]%s[/b]\n%s\n%s\n\nKast kvar idag · Casts left today: %d of %d.\nArter fångade · Species caught: %d of %d. Kronor från fisket · Kronor from fishing: %d kr." % [
		Cal.date_text(_day), Cal.season_text(_day), Cal.fishing_status(_day, _hour), left, Fishing.MAX_CASTS,
		Fishing.species_found(st), Fishing.SPECIES.size(), int(st.get("kr", 0))]
	if _phase == "waiting":
		_cast_btn.text = "Kastet ligger i vattnet · The line is in the water"
		_cast_btn.disabled = true
	elif _phase == "bite":
		_cast_btn.text = "Dra upp nu! · Hook it now!"
		_cast_btn.disabled = false
	else:
		_cast_btn.text = "Kasta · Cast (E or Space)"
		_cast_btn.disabled = not (Cal.fishing_open(_day, _hour) and left > 0)


func _process(delta: float) -> void:
	if not visible:
		return
	if _world != null:
		_hour = float(_world.day_hour)
	if _phase == "waiting":
		_t += delta
		if _t >= _bite_t:
			_phase = "bite"
			_status.text = "[b]Nu! · Now![/b] Tryck E eller Space nu, inom en kort stund · Press E or Space now, within a moment."
			_refresh()
	elif _phase == "bite":
		_t += delta
		if _t > _bite_t + Fishing.WINDOW:
			_phase = "idle"
			_status.text = "Fisken hann iväg. Kastet är förbrukat · The fish got away. That cast is used up."
			_refresh()
	_tick += delta
	if _tick >= 1.0:
		_tick = 0.0
		_refresh()


## E and Space act on the quay; Esc closes the window. The keys are taken here, before the pause menu sees Esc.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not visible or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE:
		close_window()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_E or key.keycode == KEY_SPACE:
		_press()
		get_viewport().set_input_as_handled()


## One press: casts the line when idle, or judges the press when a fish is on the line.
func _press() -> void:
	if not visible:
		return
	if _phase == "idle":
		_cast()
		return
	var verdict: String = Fishing.judge(_t, _bite_t)
	if verdict == "hooked":
		_catch()
		return
	_phase = "idle"
	if verdict == "early":
		_status.text = "För tidigt: fisken hade inte bitit än. Kastet är förbrukat · Too early: the fish had not bitten yet. That cast is used up."
	else:
		_status.text = "För sent. Kastet är förbrukat · Too late. That cast is used up."
	_refresh()


## Uses one of the day's casts and sets the bite time for it. Nothing is paid for a cast.
func _cast() -> void:
	if not Cal.fishing_open(_day, _hour):
		_status.text = Cal.fishing_status(_day, _hour)
		_refresh()
		return
	var st: Dictionary = Progress.fishing_state()
	var r: Dictionary = Fishing.cast(st, _day)
	if not r["ok"]:
		_status.text = "Dagens kast är slut. Kom tillbaka i morgon · Today's casts are used up. Come back tomorrow."
		_refresh()
		return
	Progress.save()
	_bite_t = float(r["bite"])
	_species = int(r["species"])
	_t = 0.0
	_phase = "waiting"
	_status.text = "Vänta på bettet. Trycker du för tidigt går fisken förlorad · Wait for the bite. Pressing too early loses the fish."
	_refresh()


## A hooked fish: the kronor and XP for the species, and the first catch of a species is a new one.
func _catch() -> void:
	var st: Dictionary = Progress.fishing_state()
	var c: Dictionary = Fishing.record_catch(st, _species)
	var sp: Dictionary = Fishing.SPECIES[_species]
	_phase = "idle"
	Life.earn(int(c["kr"]))
	Life.save()
	Progress.grant(int(c["xp"]))
	Progress.save()
	var new_text := ""
	if bool(c["first"]):
		new_text = " Ny art! · New species!"
	var text := "Fångad: %s · Caught: %s. +%d kr, +%d XP.%s" % [sp["sv"], sp["en"], int(c["kr"]), int(c["xp"]), new_text]
	_status.text = "[b]%s[/b]" % text
	message.emit(text, 6.0)
	_refresh()
