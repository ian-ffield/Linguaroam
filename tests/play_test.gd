# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Plays the whole game without a screen and looks for script errors: the first start, every menu command, every button in
## every window, a talk with each person in town, and every kind of building with the things in it.
## Run by tools/test_play.py, which gives it a temporary home folder and reports the script errors:
##   godot --headless --path . --script res://tests/play_test.gd -- --dir=/abs/folder/ [--part=windows|people|buildings]
extends SceneTree

## Buttons and commands left alone: they end the game, download, or write beside the program.
const NOT_PRESSED := ["Quit", "Install", "Download"]
const PRESSES := 40            # at most this many buttons in one window
const LINES := ["Hej!", "Vad heter du?", "Jag vill köpa bröd", "Vad kostar det?", "asdf qwer", "Jag söker jobb", "Tack, hej då!"]
var passed := 0
var failed := 0
var game: Node
var world: Node
var rng := RandomNumberGenerator.new()
var pressed := 0
var talks := 0
var rooms := 0
var used := 0
var step := ""


func _initialize() -> void:
	await process_frame      # the autoloads exist from the first frame
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.substr(7)
	rng.seed = 7
	seed(7)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var end := Time.get_ticks_msec() + 60000
	while (game.get("_loading") == null or game._loading.visible or not game.character_win.visible) and Time.get_ticks_msec() < end:
		await process_frame
	check(game.character_win.visible, "a new game asks for your character first")
	world = game.world
	await _first_start()
	if part != "people":      # the streets stand still while windows and rooms are tried, which takes half the time
		for mover in [world.traffic, world.transit]:
			mover.process_mode = Node.PROCESS_MODE_DISABLED
	match part:
		"windows":
			await _test_menus()
		"people":
			await _test_people()
		"buildings":
			await _test_buildings()
	_healthy("at the end")
	print("%s: %d buttons pressed, %d talks, %d rooms, %d things used" % [part, pressed, talks, rooms, used])
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Says in the output what is being done, so a script error can be placed.
func doing(what: String) -> void:
	step = what
	print("STEP " + what)


## The state no button may break.
func _healthy(when: String) -> void:
	var life: Node = root.get_node("Life")
	for need in ["hunger", "thirst", "energy", "toilet", "fitness", "health"]:
		check(life.get(need) >= 0.0 and life.get(need) <= 100.0, "%s: %s is %s" % [when, need, life.get(need)])
	check(world.player.global_position.is_finite(), when + ": you are somewhere")
	check(life.basket.is_empty() or world.is_inside(), when + ": no basket outdoors")


# ------------------------------------------------------------------ pressing

func _all(n: Node, out: Array = []) -> Array:
	out.append(n)
	for c in n.get_children():
		_all(c, out)
	return out


func _name_of(b: BaseButton) -> String:
	return (b.text if "text" in b and b.text != "" else b.tooltip_text).replace("\n", " ").left(50)


func _shown(n: Node) -> bool:
	while n != null and n != root:
		if (n is CanvasItem or n is Window) and not n.visible:
			return false
		n = n.get_parent()
	return true


func _use(c: Control) -> void:
	if c is OptionButton:
		if c.item_count > 0:
			var i: int = rng.randi() % int(c.item_count)
			c.select(i)
			c.item_selected.emit(i)
	elif c is BaseButton:
		if c.toggle_mode:
			c.button_pressed = not c.button_pressed
		c.pressed.emit()
	elif c is Slider:
		c.value = rng.randf_range(c.min_value, c.max_value)
	elif c is LineEdit:
		c.text = ["", "hej", "Åsa", "jag"][rng.randi() % 4]
		c.text_changed.emit(c.text)
		c.text_submitted.emit(c.text)


## Uses everything that can be pressed, moved or typed in under a node, each thing once, until nothing new shows up.
func press_all(under: Node, limit: int = PRESSES) -> void:
	var done := {}
	for turn in limit:
		if not is_instance_valid(under) or not _shown(under):
			return
		var choice: Control = null
		for c in _all(under):
			if not (c is BaseButton or c is Slider or c is LineEdit) or not _shown(c):
				continue
			if c is BaseButton and (c.disabled or NOT_PRESSED.any(func(w): return _name_of(c).contains(w))):
				continue
			var key := "%s %s" % [c.get_class(), _name_of(c)] if c is BaseButton else str(c.get_instance_id())
			if not done.has(key):
				done[key] = true
				choice = c
				break
		if choice == null:
			return
		print("  press " + (_name_of(choice) if choice is BaseButton else choice.get_class()))
		pressed += 1
		_use(choice)
		await frames(2)


func open_windows() -> Array:
	return _all(root).filter(func(n): return n is Window and n != root and n.visible and not (n is PopupMenu) and _shown(n))


## Presses everything in the windows that are open now, then closes them, and the ones they opened.
func try_windows() -> void:
	for round_ in 4:
		var open := open_windows()
		if open.is_empty():
			return
		for w in open:
			if is_instance_valid(w) and w.visible:
				await press_all(w)
			if is_instance_valid(w) and w.visible:
				w.close_requested.emit()
				await frames(2)
				if is_instance_valid(w) and w.visible:
					w.hide()
	check(open_windows().is_empty(), step + ": the windows close")


# -------------------------------------------------------------------- parts

func _first_start() -> void:
	doing("first start")
	game.character_win._name.text = "Testare"
	game.character_win.look["name"] = "Testare"
	game.character_win._done()
	await frames(3)
	check(game.placement.visible, "the placement test follows")
	game.placement._begin()
	var answers := 0
	while game.placement._options.visible or game.placement._answer_row.visible:
		var q: Dictionary = game.placement.test.question
		game.placement._submit(String(q.word.sv if q.kind == "produce" else q.word.en) if answers % 3 != 2 else "")
		answers += 1
		await process_frame
		if answers > 200:
			break
	check(answers > 3 and answers <= 200, "the placement test ends (%d answers)" % answers)
	game.placement._done()
	await frames(3)
	check(root.get_node("Learner").has_placement(), "the result is kept")
	var names := open_windows().map(func(w): return w.title)
	check(names.size() == 1 and String(names[0]).begins_with("Welcome to"), "then the town welcomes you: %s" % [names])
	await try_windows()


func _test_menus() -> void:
	for id in game.Menu.values():
		if id in [game.Menu.FILE_QUIT, game.Menu.VIEW_RENDERER]:
			continue
		doing("menu " + String(game.Menu.find_key(id)))
		game._on_menu(id)
		await frames(3)
		if game.pause_menu.visible:
			await press_all(game.pause_menu)
		if game.conversation.visible:
			game.conversation._close()
		await try_windows()
		if paused:
			paused = false
	doing("phone")
	game._hud.visible = true
	await press_all(game._hud)
	await try_windows()
	for kind in ["food", "cafe", "clothes", "furniture", "bike", "ticket", "pharmacy"]:
		doing("shop list " + kind)
		root.get_node("Life").kronor = 20000
		game._open_shop(kind)
		await frames(2)
		await try_windows()
	for kind in ["farm", "swap"]:
		doing("market " + kind)
		game._open_market(kind)
		await frames(2)
		await try_windows()
	for what in ["_open_fridge", "_open_wardrobe", "_open_inventory", "_open_fishing"]:
		doing(what)
		game.call(what)
		await frames(2)
		await try_windows()


func talk(npc: Node3D) -> void:
	talks += 1
	game._start_talk(npc)
	await frames(3)
	if not game.conversation.visible:      # the test centre and the teacher open a window of their own
		await try_windows()
		return
	for line in LINES:
		if not game.conversation.visible:
			return
		game.conversation._typed.text = line
		game.conversation._check_typed()
		await frames(2)
	if game.conversation.visible:
		await press_all(game.conversation, 25)
	if game.conversation.visible:
		game.conversation._close()
	await frames(2)
	await try_windows()


func _test_people() -> void:
	var people := _all(world).filter(func(n): return n.has_method("face") and n.get("data") is Dictionary)
	var passers: Array = world.traffic.people()
	check(people.size() >= 20 and passers.size() > 100, "%d people are about, %d of them passers-by" % [people.size(), passers.size()])
	people = people.filter(func(n): return not passers.has(n) and not world.students.has(n)) + passers.slice(0, 5)
	for p in people:
		if is_instance_valid(p):
			doing("talk to " + String(p.data.get("id", "")))
			await talk(p)
	for s in world.students.slice(0, 2):
		doing("talk to a student")
		await talk(s)
	doing("passers-by walk")
	await _test_walking()


## Passers-by further off take fewer and longer steps, and come as far as those close to you.
func _test_walking() -> void:
	var walkers: Array = world.traffic._vehicles.filter(func(v): return v.kind == "person" and v.state == "walk")
	var start := walkers.map(func(v): return [v.node.global_position, v.dir, v.axis])
	var from := Engine.get_physics_frames()
	await create_timer(3.0).timeout
	var seconds := float(Engine.get_physics_frames() - from) / Engine.physics_ticks_per_second
	var near: Array = []
	var far: Array = []
	for i in walkers.size():
		var v: Dictionary = walkers[i]
		if v.state != "walk" or v.dir != start[i][1] or v.axis != start[i][2]:
			continue
		var pace: float = v.node.global_position.distance_to(start[i][0]) / seconds / float(v.speed)
		(far if world.traffic._step_time(v) > 0.0 else near).append(pace)
	far.sort()
	near.sort()
	check(far.size() > 20 and absf(far[far.size() / 2] - 1.0) < 0.1, "%d people far off walk at their own speed" % far.size())
	check(near.is_empty() or absf(near[near.size() / 2] - 1.0) < 0.15, "%d people close by walk at their own speed" % near.size())


func _test_buildings() -> void:
	var doors: Array = world._town_doors.duplicate()
	var kinds := {}
	for d in world.city.loaded_doors():
		var key := "%s %s" % [d.get("kind", ""), String(d.get("name", "")).get_slice(" ", 0)]
		if not kinds.has(key):
			kinds[key] = true
			doors.append(d)
	check(doors.size() >= 15, "%d doors to try" % doors.size())
	for d in doors:
		doing("enter %s (%s)" % [d.get("name", ""), d.get("kind", "")])
		root.get_node("Life").energy = 100.0
		root.get_node("Life").kronor = 20000
		if not world.enter_door(d):
			continue
		rooms += 1
		await frames(3)
		check(world.is_inside(), step + ": you are inside")
		for thing in world._inside_things.duplicate():
			if not world.is_inside():
				break
			print("  use %s (%s)" % [thing.get("id", ""), thing.get("action", "")])
			used += 1
			game._use_thing(thing)
			await frames(2)
			await try_windows()
		var who = world.inside_npc()
		if who != null and world.is_inside():
			await talk(who)
		if not game._shift.is_empty():
			print("  a shift")
			for i in 12:
				if game._shift.is_empty():
					break
				for thing in world._inside_things.duplicate():
					if not game._shift.is_empty():
						game._use_thing(thing)
				await frames(2)
			if not game._shift.is_empty():
				game._end_shift(true)
		world.leave_building()
		await frames(2)
		await try_windows()
		_healthy(step)
	check(rooms >= 15 and used >= 50, "%d rooms were entered and %d things used" % [rooms, used])
