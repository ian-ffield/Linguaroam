# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
extends Node
const Obstacles := preload("res://scripts/world/obstacles.gd")
## Plays the real game (scenes/main.tscn) from a script of steps, for the bug-hunt passes. It sends keys, input
## actions and mouse clicks through the viewport, saves screenshots, and writes the visible text of the screen to
## report.txt, so a run can be read afterwards. It needs a window (headless cannot draw).
##
##   godot --path <project> --rendering-method gl_compatibility --scene res://tools/playtest.tscn \
##         -- --steps=/abs/steps.json --out=/abs/review/playtest/run01
##
## The steps file is a JSON array. Each step is an object with one of these keys:
##   {"wait": secs}                        let the game run
##   {"hold": "move_forward", "secs": 2}   hold an input action (move_forward, move_back, turn_left, turn_right, run, jump)
##   {"tap": "interact"}                   press and release an input action
##   {"key": "Escape"}                     press and release a key, by name
##   {"click": [x, y]}                     left click at a viewport position
##   {"click_text": "Start"}               click the visible button whose text contains this
##   {"wait_for": "is here", "timeout": 20} wait until a visible text contains this (NPCs move, so wait, do not time)
##   {"shot": "name"}                      save <out>/<name>.png
##   {"report": "label"}                   write the visible text and the player position to report.txt
##   {"note": "text"}                      write a line to report.txt
##   {"focus": "Type your answer"}         give keyboard focus to the text field with this placeholder
##   {"type": "Hej!"}                      type text into the focused field, one key event per character (å ä ö too)
##   {"resize": [1920, 1080]}           change the game window size (layout check at other sizes)
##   {"doors": 1}                        write every loaded door (name, kind, front), to find a shop
##   {"to_door": "Bageriet"}               stand at that shop's door (test-only teleport); then {"tap": "interact"} goes in
##   {"people": 1}                        write every townsperson, resident, student and passer-by: place, facing, state, overlaps
##   {"stuck": 1}                          say whether the player overlaps a solid thing (a bad spawn point)
##   {"camera": 1}                         write the camera and player positions (debugging views)
##   {"leave": 1}                         step out of the building you are in (what F does at the exit)
##   {"to_thing": "kepsen"}               inside a building, stand at the thing with this id; then {"tap": "interact"} uses it
##   {"to_till": 1}                       inside a building, stand in front of the person who works there
##   {"out_door": 1}                      walk out through the door of the room, without pressing a key
##   {"life": 1}                          write the money, the basket and what you own to report.txt
##   {"walk_to": "viktor"}                 stand the player 1.4 m from the NPC with this id (test-only teleport)

var _out := "user://playtest"
var _steps: Array = []
var _report: FileAccess
var _person_shape: CylinderShape3D = null
var _overview: Camera3D = null


func _ready() -> void:
	var steps_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--steps="):
			steps_path = a.substr(8)
		elif a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_report = FileAccess.open(_out.path_join("report.txt"), FileAccess.WRITE)
	var f := FileAccess.open(steps_path, FileAccess.READ)
	_steps = JSON.parse_string(f.get_as_text())
	add_child(load("res://scenes/main.tscn").instantiate())
	_play.call_deferred()


func _play() -> void:
	for step in _steps:
		await _do(step)
	_note("done")
	get_tree().quit(0)


func _do(s: Dictionary) -> void:
	if s.has("wait"):
		await get_tree().create_timer(float(s["wait"])).timeout
	elif s.has("hold"):
		var act := String(s["hold"])
		Input.action_press(act)
		await get_tree().create_timer(float(s.get("secs", 1.0))).timeout
		Input.action_release(act)
	elif s.has("tap"):
		var act := String(s["tap"])
		Input.action_press(act)
		await get_tree().process_frame
		Input.action_release(act)
	elif s.has("key"):
		var code := OS.find_keycode_from_string(String(s["key"]))
		_key(code, true)
		await get_tree().process_frame
		_key(code, false)
	elif s.has("click"):
		var p: Array = s["click"]
		await _click(Vector2(float(p[0]), float(p[1])))
	elif s.has("click_text"):
		var b := _find_button(String(s["click_text"]))
		if b == null:
			_note("NOT FOUND (no visible button contains): " + String(s["click_text"]))
		else:
			_note("click button: %s rect %s viewport %s" % [b.text, str(b.get_global_rect()), str(get_viewport().get_visible_rect().size)])
			await _click(_viewport_centre(b))
	elif s.has("wait_for"):
		# wait until a visible text contains this (NPCs walk, so a prompt can only be waited for, not timed)
		var needle := String(s["wait_for"])
		var limit := float(s.get("timeout", 20.0))
		var t := 0.0
		while t < limit and _find_text(needle) == null:
			await get_tree().create_timer(0.5).timeout
			t += 0.5
		var found := _find_text(needle) != null
		_note("wait_for '%s': %s after %.1f s" % [needle, "found" if found else "NOT found", t])
	elif s.has("shot"):
		await _shot(String(s["shot"]))
	elif s.has("report"):
		_report_screen(String(s["report"]))
	elif s.has("focus"):
		var field := _find_field(String(s["focus"]))
		if field == null:
			_note("NOT FOUND (no field with placeholder): " + String(s["focus"]))
		else:
			# A click, as a player makes: grab_focus alone leaves the keys going to the game's shortcuts (K opens Progress)
			field.grab_focus()
			await _click(field.get_global_rect().get_center())
			_note("focus field: %s (clicked at %s)" % [String(s["focus"]), str(field.get_global_rect().get_center())])
	elif s.has("type"):
		await _type_text(String(s["type"]))
	elif s.has("doors"):
		# {"doors": 1}: write every door that is loaded now (name, kind, front), to find a shop by name
		var world := _world_node()
		if world == null:
			_note("NOT FOUND (no world node)")
		else:
			for d in _all_doors(world):
				_note("door %s | %s | %s | front %s" % [d.get("name", ""), d.get("name_en", ""), d.get("kind", ""), str(d.get("front", ""))])
	elif s.has("passers"):
		# {"passers": 1}: one line per city passer-by with what decides whether they move (traffic.gd debug_rows)
		for w in _all(get_tree().root):
			if w is Node and w.get_script() != null and String(w.get_script().resource_path).ends_with("traffic.gd"):
				for r in (w as Object).call("debug_rows"):
					_note("passer | %s | %s | hold %s | stuck %d | axis %d line %d pos %s dir %s off %s | at %s %s | refused %s crowded %s town %s" % [
						r.id, r.state, str(r.hold), int(r.stuck), int(r.axis), int(r.line), str(r.pos), str(r.dir), str(r.off),
						str(r.x), str(r.z), str(r.refused), str(r.crowded), str(r.in_town)])
	elif s.has("people"):
		# {"people": 1}: write every townsperson, resident, student and passer-by, one line each, for the NPC audit.
		# people | kind | id | x | y | z | yaw | walking | talking | waiting | facing | pause | dist to you | overlaps
		var pl3 := get_tree().root.find_child("Player", true, false) as Node3D
		if _person_shape == null:
			_person_shape = CylinderShape3D.new()
			_person_shape.radius = 0.3
			_person_shape.height = 1.5
		for c in _all(get_tree().root):
			if not (c is Node3D) or c.get_script() == null:
				continue
			var path := String(c.get_script().resource_path)
			var n3 := c as Node3D
			var who := String(n3.get_meta("npc_id", ""))
			var data: Variant = n3.get("data")
			if who == "" and data is Dictionary:
				who = String((data as Dictionary).get("id", "?"))
			var kind := ""
			if path.ends_with("pedestrian.gd"):
				kind = "townsperson"
			elif path.ends_with("npc.gd"):
				kind = "resident"
			elif path.ends_with("city_person.gd"):
				kind = "student" if (data is Dictionary and String((data as Dictionary).get("profile", "")) == "student") else "passer"
			else:
				continue
			var ch: Variant = n3.get("character")
			var walking: bool = ch != null and bool((ch as Object).get("walking"))
			var talking: bool = n3.get("talking") == true
			var waiting: bool = n3.get("waiting") == true
			var facing: bool = n3.get("_face_target") != null
			var pz: Variant = n3.get("_pause")
			var pause := float(pz) if pz != null else 0.0
			var dist := -1.0
			if pl3 != null:
				dist = Vector2(n3.global_position.x - pl3.global_position.x, n3.global_position.z - pl3.global_position.z).length()
			var excl: Array[RID] = []
			for co in n3.find_children("*", "CollisionObject3D", true, false):
				excl.append((co as CollisionObject3D).get_rid())
			if pl3 is CollisionObject3D:
				excl.append((pl3 as CollisionObject3D).get_rid())
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = _person_shape
			q.transform = Transform3D(Basis(), n3.global_position + Vector3(0, 0.9, 0))
			q.exclude = excl
			var hits: Array = n3.get_world_3d().direct_space_state.intersect_shape(q, 8)
			var names: Array = []
			for h in hits:
				var col: Object = (h as Dictionary).get("collider")
				if col is Node:
					names.append("%s/%s" % [str((col as Node).get_parent().name), str((col as Node).name)])
			_note("people | %s | %s | %.2f | %.2f | %.2f | %.3f | %s | %s | %s | %s | %.2f | %.1f | %s" % [kind, who,
				n3.global_position.x, n3.global_position.y, n3.global_position.z, n3.rotation.y, str(walking), str(talking),
				str(waiting), str(facing), pause, dist, "-" if names.is_empty() else str(names)])
			# The townsperson's daily routine (0.9.85): what errand they are on, and whether they are out of sight
			if n3.has_method("routine_text") and String(n3.call("routine_text")) != "":
				_note("routine | %s | %s | visible %s" % [who, String(n3.call("routine_text")), str(n3.visible)])
				# What stands between them and their next point (a ray from the chest), when they are walking to one
				var pts_v: Variant = n3.get("points")
				var tgt_v: Variant = n3.get("_target")
				if pts_v is Dictionary and tgt_v != null and (pts_v as Dictionary).has(tgt_v) and n3.visible:
					var rq := PhysicsRayQueryParameters3D.create(n3.global_position + Vector3(0, 0.9, 0),
						(pts_v as Dictionary)[tgt_v] + Vector3(0, 0.9, 0))
					rq.exclude = excl
					var rh: Dictionary = n3.get_world_3d().direct_space_state.intersect_ray(rq)
					var hit_name := "-"
					if not rh.is_empty():
						var hc: Object = rh["collider"]
						var hp: Vector3 = rh["position"]
						hit_name = "%s/%s at %.2f,%.2f" % [str((hc as Node).get_parent().name), str((hc as Node).name), hp.x, hp.z]
					_note("ray | %s | to %s | hits %s" % [who, str(tgt_v), hit_name])
	elif s.has("map"):
		# {"map": 1}: a one-metre map of the square as the walkers see it: '#' where a person cannot stand (solid scenery
		# at walking height), '.' where they can, and the walking points (letters a..l) and the stops (lower case stops marked *)
		var mw := _world_node()
		if mw == null:
			_note("NOT FOUND (no world)")
		else:
			var space: PhysicsDirectSpaceState3D = mw.get_world_3d().direct_space_state
			var rg: Dictionary = mw.call("routine_graph")
			var marks := {}
			for k in (rg["points"] as Dictionary).keys():
				var pv: Vector3 = (rg["points"] as Dictionary)[k]
				marks["%d,%d" % [int(round(pv.x)), int(round(pv.z))]] = String(k).substr(0, 1) if not String(k).begins_with("door_") and not String(k).begins_with("bench_") else ("D" if String(k).begins_with("door_") else "B")
			_note("map x from -14 to 17 (one column a metre), z from -26 to 27 (one row a metre)")
			for zi in range(-26, 28):
				var row := "%4d " % zi
				for xi in range(-14, 18):
					var key := "%d,%d" % [xi, zi]
					if marks.has(key):
						row += String(marks[key])
					elif Obstacles.clear(space, Vector3(xi, 0, zi), []):
						row += "."
					else:
						row += "#"
				_note("map | " + row)
	elif s.has("probe"):
		# {"probe": [x, y]}: test-only, writes every visible control under this viewport point, top first, with its
		# window and mouse filter, to see what would receive a click there
		var pp: Array = s["probe"]
		var at := Vector2(float(pp[0]), float(pp[1]))
		_note("probe at %s" % str(at))
		for c in _all(get_tree().root):
			if c is Control and c.is_visible_in_tree() and Rect2(_viewport_rect(c)).has_point(at):
				var win: Window = c.get_window()
				_note("  %s name=%s text=%s filter=%d disabled=%s window=%s rect=%s" % [c.get_class(), c.name,
					String(c.get("text")) if c.get("text") != null else "", c.mouse_filter,
					str(c.get("disabled")), win.title if win else "?", str(c.get_global_rect())])
	elif s.has("give"):
		# {"give": "apple:3,tandborste:1"}: test-only, puts food or care things in the cupboard at home (Life.add_stock)
		for part in String(s["give"]).split(","):
			var kv := part.split(":")
			if kv.size() == 2 and String(kv[0]).strip_edges() == "cloth":
				if not Life.owned_clothes.has(String(kv[1]).strip_edges()):
					Life.owned_clothes.append(String(kv[1]).strip_edges())
			elif kv.size() == 2:
				Life.add_stock(String(kv[0]).strip_edges(), int(kv[1]))
		_note("given: " + String(s["give"]))
	elif s.has("rows"):
		# {"rows": 1}: test-only, writes where the rows of parked cars are on the street lines near the middle of the town
		# (their centre, in the world), so a run can aim a camera at one
		var cs = load("res://scripts/world/city.gd")
		var found := 0
		for k in range(-4, 5):
			var line_z: float = float(cs.call("line_of", 1, k))
			for i in range(-4, 5):
				var r: Rect2 = cs.call("block_rect", i, k)
				for side in [-1.0, 1.0]:
					var row: Array = cs.call("_row_in", true, k, r.position.x - 5.0, r.end.x + 5.0, side)
					if row.size() == 4 and found < 30:
						found += 1
						_note("row street z=%.1f side %+.0f along x %.1f..%.1f centre %.1f block %s" % [line_z, side,
							float(row[0]), float(row[1]), float(row[2]), str(row[3])])
		_note("rows listed: %d" % found)
	elif s.has("tip_en"):
		# {"tip_en": ["English of a sentence", ...]}: test-only, sets the English lines the conversation panel keeps for its tips.
		# The real talk fills them from the NPC's lines; this lets the "In this sentence" line be checked without opening a talk.
		var tip_found := false
		for c in _all(get_tree().root):
			if c.has_method("_on_word_hover") and c.has_method("_word_tip"):
				var cur: Variant = c.get("_tip_en")
				if cur is PackedStringArray:
					c.set("_tip_en", PackedStringArray(s["tip_en"]))
				else:
					c.set("_tip_en", s["tip_en"])
				tip_found = true
				break
		if not tip_found:
			_note("tip_en: NOT FOUND (no conversation panel)")
	elif s.has("tip_word"):
		# {"tip_word": "vad"}: test-only, shows the hint a learner gets when the pointer rests on this word in the open talk
		# (the conversation panel's own hover handler, with the newest sentence's English), then the screen is shot by a later step
		var found := false
		for c in _all(get_tree().root):
			if c.has_method("_on_word_hover") and c.has_method("_word_tip"):
				var tip_id := int(c.get("_tip_en").size()) - 1
				c.call("_on_word_hover", "g:%s:%d" % [String(s["tip_word"]), tip_id])
				var tip_node: Variant = c.get("_tip")
				if tip_node is Control:
					# the pointer is not on the game window in a run, so the tip is put where the word is (the talk's text)
					(tip_node as Control).global_position = Vector2(660, 150)
					(tip_node as Control).visible = true
					_note("tip shown at %s, panel has %d sentence(s) for tips" % [str((tip_node as Control).global_position), int(c.get("_tip_en").size())])
				_note("tip for %s (id %d): %s" % [String(s["tip_word"]), tip_id, String(c.call("_word_tip", String(s["tip_word"]), tip_id)).replace("\n", " | ")])
				found = true
				break
		if not found:
			_note("NOT FOUND (no conversation panel)")
	elif s.has("turn_preview"):
		# {"turn_preview": 1.2}: test-only, turns the inventory's figure by this many radians (as a drag does) and
		# writes the figure's angle, so a run shows whether the turn is kept (0 only reads the angle)
		for c in _all(get_tree().root):
			var pv: Variant = c.get("_preview")
			if pv is Node3D and (pv as Node).has_method("turn_by"):
				(pv as Node).call("turn_by", float(s["turn_preview"]))
				_note("figure turned by %.2f, now at %.2f rad" % [float(s["turn_preview"]), (pv as Node3D).rotation.y])
	elif s.has("hour"):
		# {"hour": 19.5}: set the time of day, to see the townspeople's evening and night routines (the clock keeps running)
		var hw := _world_node()
		if hw == null:
			_note("NOT FOUND (no world)")
		else:
			hw.set("day_hour", float(s["hour"]))
			Progress.clock_hour = float(s["hour"])
			_note("time set to %.1f" % float(s["hour"]))
	elif s.has("clear_at"):
		# {"clear_at": [[x, z], ...]}: test-only, for each ground point, says whether the player's body fits there (its own
		# shape, lifted as the stuck step lifts it), so a walkway blocked by a new post or sign can be found
		var cbody := get_tree().root.find_child("Player", true, false) as CharacterBody3D
		var cshape: CollisionShape3D = null
		if cbody != null:
			for c in cbody.find_children("*", "CollisionShape3D", true, false):
				cshape = c as CollisionShape3D
				break
		if cbody == null or cshape == null or cshape.shape == null:
			_note("clear_at: NOT FOUND (no player body or shape)")
		else:
			var cspace := cbody.get_world_3d().direct_space_state
			var coff := cshape.global_transform.origin.y - cbody.global_transform.origin.y
			for pt in s["clear_at"]:
				# the floor under this point: the first solid top below 1.0 m (a platform at 0.8 m counts, a road counts as 0)
				var crq := PhysicsRayQueryParameters3D.create(Vector3(float(pt[0]), 1.0, float(pt[1])), Vector3(float(pt[0]), -3.0, float(pt[1])))
				crq.exclude = [cbody.get_rid()]
				crq.collision_mask = cbody.collision_mask
				var crh := cspace.intersect_ray(crq)
				var cfloor := (crh["position"] as Vector3).y if not crh.is_empty() else 0.0
				var cq := PhysicsShapeQueryParameters3D.new()
				cq.shape = cshape.shape
				var cat := cshape.global_transform
				cat.origin = Vector3(float(pt[0]), cfloor + coff + 0.15, float(pt[1]))
				cq.transform = cat
				cq.exclude = [cbody.get_rid()]
				cq.collide_with_bodies = true
				cq.collision_mask = cbody.collision_mask
				var chits := cspace.intersect_shape(cq, 1)
				_note("clear %.3f %.3f %s" % [float(pt[0]), float(pt[1]), "no" if chits.size() > 0 else "yes"])
				if chits.size() > 0:
					var chn := chits[0]["collider"] as Node
					var chp := chn as Node3D
					_note("  hit %s at %s" % [str(chn.get_path()) if chn else "?", str(chp.global_position) if chp else "?"])
					if chn != null:
						var chc := {}
						for cc in chn.get_children():
							if cc is CollisionShape3D and (cc as CollisionShape3D).shape != null:
								var ck: String = (cc as CollisionShape3D).shape.get_class()
								chc[ck] = int(chc.get(ck, 0)) + 1
						_note("    hit shape index %d, body shapes %s" % [int(chits[0]["shape"]), str(chc)])
						var chs := chn.find_children("*", "CollisionShape3D", false, false)
						var hidx := int(chits[0]["shape"])
						if hidx < chs.size() and (chs[hidx] as CollisionShape3D).shape != null:
							var hcs := chs[hidx] as CollisionShape3D
							var hsz: String = str(hcs.shape.get("size")) if hcs.shape.get("size") != null else hcs.shape.get_class()
							_note("    hit child %s at %s size %s" % [str(hcs.name), str(hcs.global_position), hsz])
	elif s.has("walk_past"):
		# {"walk_past": [[x, z], ...]}: test-only. Walks the real player on foot past each point from all four sides (+z, -z, +x, -x),
		# in five lanes across it (-0.6 to +0.6 m). A lane gets past when the body reaches 1.0 m beyond the point on the far side.
		# A point is passable if any lane from any side gets past. "no move" means the body could not move at all from its start.
		var wbody := get_tree().root.find_child("Player", true, false) as CharacterBody3D
		if wbody == null:
			_note("walk_past: NOT FOUND (no player body)")
		else:
			var wspace := wbody.get_world_3d().direct_space_state
			for pt in s["walk_past"]:
				var wx := float(pt[0])
				var wz := float(pt[1])
				var found_lane := ""
				var tried := 0
				for axis in ["z", "x"]:
					for d in [1.0, -1.0]:
						for off in [-0.6, -0.3, 0.0, 0.3, 0.6]:
							tried += 1
							var sx: float = (wx + off) if axis == "z" else (wx - 2.0 * d)
							var sz: float = (wz - 2.0 * d) if axis == "z" else (wz + off)
							var yaw: float = (PI if d > 0.0 else 0.0) if axis == "z" else (-PI * 0.5 if d > 0.0 else PI * 0.5)
							var label := "%s%s" % ["+" if d > 0.0 else "-", axis]
							var wrq := PhysicsRayQueryParameters3D.create(Vector3(sx, 1.0, sz), Vector3(sx, -3.0, sz))
							wrq.exclude = [wbody.get_rid()]
							wrq.collision_mask = wbody.collision_mask
							var wrh := wspace.intersect_ray(wrq)
							var wfloor: float = (wrh["position"] as Vector3).y if not wrh.is_empty() else 0.0
							wbody.global_position = Vector3(sx, wfloor + 0.05, sz)
							wbody.rotation.y = yaw
							wbody.velocity = Vector3.ZERO
							await get_tree().create_timer(0.4).timeout
							var st := wbody.global_position
							Input.action_press("move_forward")
							await get_tree().create_timer(1.2).timeout
							Input.action_release("move_forward")
							await get_tree().create_timer(0.2).timeout
							var pp := wbody.global_position
							var got: bool = ((pp.z - wz) * d >= 1.0) if axis == "z" else ((pp.x - wx) * d >= 1.0)
							var moved := st.distance_to(pp)
							var status := "past" if got else ("no move" if moved < 0.05 else "stopped")
							_note("  walk %s lane %s: %s, moved %.2f m (end %.2f %.2f)" % [label, str(off), status, moved, pp.x, pp.z])
							if got and found_lane == "":
								found_lane = "%s lane %s" % [label, str(off)]
				_note("walk %.3f %.3f %s" % [wx, wz, ("passable: " + found_lane) if found_lane != "" else ("BLOCKED in all %d lanes" % tried)])
	elif s.has("stuck"):
		# {"stuck": 1}: say whether the player's body overlaps a solid thing right now (a bad spawn point)
		var body := get_tree().root.find_child("Player", true, false) as CharacterBody3D
		if body == null:
			_note("NOT FOUND (no player body)")
		else:
			var shape_node: CollisionShape3D = null
			for c in body.find_children("*", "CollisionShape3D", true, false):
				shape_node = c as CollisionShape3D
				break
			if shape_node == null or shape_node.shape == null:
				_note("NOT FOUND (no collision shape on the player)")
			else:
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = shape_node.shape
				var lifted := shape_node.global_transform
				lifted.origin += Vector3(0, 0.15, 0)     # lifted, so the floor under the feet is not counted
				q.transform = lifted
				q.exclude = [body.get_rid()]
				q.collide_with_bodies = true
				var hits: Array = body.get_world_3d().direct_space_state.intersect_shape(q, 8)
				var names: Array = []
				for h in hits:
					var col: Object = (h as Dictionary).get("collider")
					names.append("%s (%s)" % [str(col.name) if col != null else "?", str(col.get_parent().name) if col != null and (col as Node).get_parent() != null else "?"])
				_note("stuck check at %s: %s %s" % [str(body.global_position), "OVERLAPS" if not hits.is_empty() else "clear", str(names)])
	elif s.has("camera"):
		# {"camera": 1}: write the camera and player positions and where the camera looks (debugging views)
		var cam: Camera3D = get_viewport().get_camera_3d()
		var pl3 := get_tree().root.find_child("Player", true, false) as Node3D
		if cam != null and pl3 != null:
			_note("camera at %s looks %s | player at %s facing %s" % [str(cam.global_position), str(-cam.global_transform.basis.z), str(pl3.global_position), str(-pl3.global_transform.basis.z)])
	elif s.has("leave"):
		# {"leave": 1}: step out of the building you are in (what F does at the exit), to test-visit the next shop
		var wld := _world_node()
		if wld != null and wld.is_inside():
			wld.leave_building()
			_note("stepped out")
		await get_tree().create_timer(1.0).timeout
	elif s.has("to_door"):
		# {"to_door": "Bageriet"}: stand at the door of the first loaded shop whose name or kind contains this (test-only teleport)
		await _to_door(String(s["to_door"]))
	elif s.has("to_thing"):
		_to_thing(String(s["to_thing"]))
	elif s.has("to_till"):
		var till := _world_node()
		var who: Node3D = till.inside_npc()
		till.player.global_position = who.global_position + Vector3(0, 0.1, 1.6)
	elif s.has("out_door"):
		var room := _world_node()
		room.player.global_position = room.INTERIOR_BASE + Vector3(0, 0.1, float(room.get("_room_depth")) * 0.5 - 0.2)
	elif s.has("life"):
		_note("life: %d kr, basket %s, owns %s, stock %s, wears %s" % [Life.kronor, Life.basket.map(func(b): return b["id"]), Life.owned_ids(), Life.stock, Life.worn])
	elif s.has("walk_to"):
		await _walk_to(String(s["walk_to"]))
	elif s.has("stalls"):
		# {"stalls": 1}: write every bridge-corner stall that has been built: its tag, kind and E spot
		var wn := _world_node()
		var city_node: Object = wn.get("city") if wn != null else null
		if city_node == null:
			_note("stalls: no city")
		else:
			var stalls: Dictionary = city_node.get("market_stalls")
			for k in stalls.keys():
				_note("stall %s | %s | at %s" % [k, stalls[k].get("id", ""), str(stalls[k].get("pos", Vector3.ZERO))])
			_note("stalls built: %d" % stalls.size())
	elif s.has("goto_stall"):
		# {"goto_stall": "farm"}: stand at the E spot of the first loaded stall of that kind (farm or swap), waiting for the city
		await _goto_stall(String(s["goto_stall"]))
	elif s.has("windows"):
		# {"windows": 1}: write the title of every window that is shown, to report.txt (finding a window that takes Esc)
		var shown: Array = []
		for w in get_tree().root.find_children("*", "Window", true, false):
			if (w as Window).visible:
				shown.append("%s (%s)" % [(w as Window).title, w.get_class()])
		_note("windows shown: " + str(shown))
	elif s.has("tags"):
		# {"tags": 1}: write every name tag: its text, distance, and whether it is shown (debugging the name layout)
		var cam: Camera3D = get_viewport().get_camera_3d()
		for node in get_tree().get_nodes_in_group("name_tags"):
			var t3 := node as Label3D
			if t3 == null or cam == null:
				continue
			var d := cam.global_position.distance_to(t3.global_position)
			var behind := cam.is_position_behind(t3.global_position)
			var at := cam.unproject_position(t3.global_position) if not behind else Vector2.ZERO
			_note("tag %s | dist %.1f | shown %s | behind %s | screen (%d,%d) | holder visible %s" % [t3.text.replace("\n", " / "), d, str(t3.visible), str(behind), int(at.x), int(at.y), str(t3.get_parent().is_visible_in_tree())])
	elif s.has("resize"):
		# {"resize": [w, h]}: change the game window size, to check the layout at other sizes
		var wh: Array = s["resize"]
		DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
		await get_tree().create_timer(1.5).timeout
		_note("window is now %s (asked %s)" % [str(DisplayServer.window_get_size()), str(wh)])
	elif s.has("props"):
		# {"props": 1}: write every solid thing for tools/check_props.py: box and cylinder colliders (trunks, poles,
		# walls, benches, signs), every street sign, every bench piece, and every bush and tree crown (multimesh
		# instances), each with its place in the world.
		var nsolid := 0
		for c in _all(get_tree().root):
			if c is CollisionShape3D and c.get_parent() is StaticBody3D:
				var cs := c as CollisionShape3D
				var gt := cs.global_transform
				var owner_name := String(cs.get_parent().get_parent().name) if cs.get_parent().get_parent() != null else "?"
				if cs.shape is BoxShape3D:
					var sz: Vector3 = (cs.shape as BoxShape3D).size
					_note("prop | box | %.3f | %.3f | %.3f | %.3f | %.3f | %.3f | %.4f | %.4f | %s" % [gt.origin.x, gt.origin.z, sz.x, sz.z, gt.origin.y - sz.y * 0.5, gt.origin.y + sz.y * 0.5, gt.basis.x.x, gt.basis.x.z, owner_name])
					nsolid += 1
				elif cs.shape is CylinderShape3D:
					var cy := cs.shape as CylinderShape3D
					_note("prop | cyl | %.3f | %.3f | %.3f | %.3f | %.3f | %s" % [gt.origin.x, gt.origin.z, cy.radius, gt.origin.y - cy.height * 0.5, gt.origin.y + cy.height * 0.5, owner_name])
					nsolid += 1
			elif c is MultiMeshInstance3D and (c as MultiMeshInstance3D).multimesh != null:
				var mm := (c as MultiMeshInstance3D).multimesh
				var base := (c as Node3D).global_transform
				for k in mm.instance_count:
					var gm := base * mm.get_instance_transform(k)
					_note("prop | inst | %s | %.3f | %.3f | %.3f | %.3f | %s" % [String(c.name), gm.origin.x, gm.origin.z, gm.origin.y, gm.basis.x.length(), _mesh_kind(mm.mesh)])
			elif c is MeshInstance3D and c.has_meta("town_bench"):
				var mi := c as MeshInstance3D
				var bsz: Vector3 = (mi.mesh as BoxMesh).size if mi.mesh is BoxMesh else Vector3.ZERO
				if bsz.y < 0.15 and bsz.x > 1.0:       # the seat only: one line per bench
					_note("prop | bench | %.3f | %.3f | %.3f | %.3f | %.4f | %.4f" % [mi.global_position.x, mi.global_position.z, bsz.x, bsz.z, mi.global_basis.x.x, mi.global_basis.x.z])
			elif c is Node3D and String(c.name).begins_with("StreetSign "):
				var n3 := c as Node3D
				_note("prop | sign | %s | %.3f | %.3f | %.2f" % [String(c.name).trim_prefix("StreetSign "), n3.global_position.x, n3.global_position.z, n3.rotation_degrees.y])
		_note("props written: %d solid boxes and cylinders" % nsolid)
	elif s.has("signs"):
		# {"signs": 1}: every world sign (a Label3D with text, not UI) and how many solid things lie within 0.35 m of its
		# box, for tools/check_props.py. The margin is a board's depth and its bracket: a sign on a wall, a post or an arm
		# counts as held. A sign with nothing solid in reach, above the ground, floats. Characters and cars are not solid
		# here: only StaticBody3D colliders count (walls, posts, plates, the ground).
		var space := get_viewport().world_3d.direct_space_state
		var nsign := 0
		for c in _all(get_tree().root):
			if c is Label3D and (c as Label3D).text.strip_edges() != "" and (c as Label3D).is_visible_in_tree():
				var lb := c as Label3D
				var g: Transform3D = lb.global_transform
				var aabb: AABB = lb.get_aabb()
				var ctr: Vector3 = g * (aabb.position + aabb.size * 0.5)
				var box := BoxShape3D.new()
				box.size = aabb.size.abs() + Vector3(0.7, 0.7, 0.7)
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = box
				q.transform = Transform3D(g.basis.orthonormalized(), ctr)
				var solid := 0
				for h in space.intersect_shape(q, 16):
					if h.collider is StaticBody3D:
						solid += 1
				var bottom: float = ctr.y - aabb.size.y * 0.5
				_note("prop | label | %s | %.3f | %.3f | %.3f | %d | %.3f" % [lb.text.replace("|", "/").replace("\n", " "), ctr.x, ctr.y, ctr.z, solid, bottom])
				nsign += 1
		_note("signs written: %d" % nsign)
	elif s.has("overview"):
		# {"overview": [x, y, z, tx, tz, fov]}: a test-only camera at (x, y, z) looking at (tx, 0, tz), for a plan view
		# of the town (spotting props that stand in a walkway). The player's camera is set back by overview_off.
		var ov: Array = s["overview"]
		if _overview == null:
			_overview = Camera3D.new()
			get_tree().root.add_child(_overview)
		_overview.global_position = Vector3(float(ov[0]), float(ov[1]), float(ov[2]))
		_overview.look_at(Vector3(float(ov[3]), 0.0, float(ov[4])), Vector3(0, 0, -1))
		_overview.fov = float(ov[5]) if ov.size() > 5 else 50.0
		# the plan camera uses the player camera's environment, so an indoor view is as the player sees it (0.9.95)
		var hw := _world_node()
		var pcam: Variant = hw.get("camera") if hw != null else null
		if pcam is Camera3D:
			_overview.environment = (pcam as Camera3D).environment
		_overview.current = true
		await get_tree().create_timer(0.4).timeout
	elif s.has("overview_off"):
		if _overview != null:
			_overview.current = false
	elif s.has("note"):
		_note(String(s["note"]))
	await get_tree().process_frame


func _key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await get_tree().process_frame


## A control's rectangle in the game viewport's coordinates. A control in a sub-window (the inventory, the placement
## test) has its rectangle in its own window, so the window's position is added (test-only; see click_text).
func _viewport_rect(c: Control) -> Rect2:
	var r: Rect2 = c.get_global_rect()
	var w: Window = c.get_window()
	if w != null and w != get_tree().root:
		r.position += Vector2(w.position)
	return r


func _viewport_centre(c: Control) -> Vector2:
	return _viewport_rect(c).get_center()


func _find_button(text: String) -> Button:
	for c in _all(get_tree().root):
		if c is Button and c.is_visible_in_tree() and String(c.text).contains(text):
			return c
	return null


func _find_text(needle: String) -> Node:
	for c in _all(get_tree().root):
		if c is Control and c.is_visible_in_tree():
			var text := ""
			if c is Label or c is Button:
				text = c.text
			elif c is RichTextLabel:
				text = c.get_parsed_text()
			if text.contains(needle):
				return c
	return null


## One placeholder, or several separated by "|" (the talk field's placeholder changes after the first line)
func _find_field(placeholders: String) -> LineEdit:
	var wanted := placeholders.split("|")
	for c in _all(get_tree().root):
		if c is LineEdit and c.is_visible_in_tree() and String(c.placeholder_text) in wanted:
			return c
	return null


## Each character is sent as a key press with its unicode value, the way a keyboard types it.
func _type_text(text: String) -> void:
	for i in text.length():
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = text.unicode_at(i)
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout


## Matches an NPC by its id, or by its talk profile (the hospital's nurse has the profile "nurse").
## The player stands 1 m from her, on the side away from the nearest other NPC, so the talk is with her (E picks the nearest).
## The world node: the one with the door functions (the town, its streamed city and its doors).
func _world_node() -> Node:
	for c in _all(get_tree().root):
		if c.has_method("nearby_door") and c.has_method("doorway_walked_through"):
			return c
	return null


## Every door that is loaded: the town's own doors, and the city blocks streamed in around the player.
func _all_doors(world: Node) -> Array:
	var out: Array = []
	var town: Variant = world.get("_town_doors")
	if town is Array:
		out.append_array(town)
	var city: Variant = world.get("city")
	if city != null and city.has_method("loaded_doors"):
		out.append_array(city.loaded_doors())
	return out


## Teleports the player to the front of the first door whose name or kind has this text, waiting for the city
## blocks to stream in (up to 25 s). Press E there (a "tap": "interact" step) to go in.
func _to_door(query: String) -> void:
	var world := _world_node()
	var pl := get_tree().root.find_child("Player", true, false)
	if world == null or not (pl is Node3D):
		_note("NOT FOUND (no world or player)")
		return
	var q := query.to_lower()
	var found: Dictionary = {}
	var t := 0.0
	while t < 25.0 and found.is_empty():
		for d in _all_doors(world):
			var text := ("%s %s %s" % [d.get("name", ""), d.get("name_en", ""), d.get("kind", "")]).to_lower()
			if text.contains(q):
				found = d
				break
		if found.is_empty():
			await get_tree().create_timer(0.5).timeout
			t += 0.5
	if found.is_empty():
		_note("NOT FOUND (no loaded door matches): " + query)
		return
	var fp: Vector3 = found["front"]
	(pl as Node3D).global_position = Vector3(fp.x, (pl as Node3D).global_position.y, fp.z)
	_note("at the door of %s (%s, %s) after %.1f s" % [found.get("name", ""), found.get("name_en", ""), found.get("kind", ""), t])
	await get_tree().create_timer(1.0).timeout


func _goto_stall(kind: String) -> void:
	var wn := _world_node()
	var pl := get_tree().root.find_child("Player", true, false)
	if wn == null or not (pl is Node3D):
		_note("NOT FOUND (no world or player)")
		return
	var city_node: Object = wn.get("city")
	var t := 0.0
	var found: Dictionary = {}
	while t < 25.0 and found.is_empty():
		var stalls: Dictionary = city_node.get("market_stalls")
		for k in stalls.keys():
			if String(stalls[k].get("id", "")) == kind:
				found = stalls[k]
				break
		if found.is_empty():
			await get_tree().create_timer(0.5).timeout
			t += 0.5
	if found.is_empty():
		_note("NOT FOUND (no loaded stall of this kind): " + kind)
		return
	var sp: Vector3 = found["pos"]
	(pl as Node3D).global_position = Vector3(sp.x, (pl as Node3D).global_position.y, sp.z + 1.0)
	_note("at the %s stall, E spot %s, after %.1f s" % [kind, str(sp), t])
	await get_tree().create_timer(1.0).timeout


func _walk_to(npc_id: String) -> void:
	var pl := get_tree().root.find_child("Player", true, false)
	var target: Node3D = null
	var people: Array = []
	for c in _all(get_tree().root):
		if not (c is Node3D and c.has_meta("npc_id")):
			continue
		people.append(c)
		var data: Variant = c.get("data")
		var profile := String(data.get("profile", "")) if data is Dictionary else ""
		if target == null and (String(c.get_meta("npc_id")) == npc_id or profile == npc_id):
			target = c
	if target == null or not (pl is Node3D):
		_note("NOT FOUND (no npc with id or profile): " + npc_id)
		return
	var away := Vector3(0.0, 0.0, 1.0)
	var other_d := INF
	for c in people:
		if c == target:
			continue
		var d: float = (c as Node3D).global_position.distance_to(target.global_position)
		if d < other_d:
			other_d = d
			var v: Vector3 = target.global_position - (c as Node3D).global_position
			v.y = 0.0
			if v.length() > 0.01:
				away = v.normalized()
	var spot: Vector3 = target.global_position + away * 1.0
	(pl as Node3D).global_position = Vector3(spot.x, target.global_position.y, spot.z)
	_note("walked to %s (npc at %s)" % [npc_id, str(target.global_position)])
	await get_tree().create_timer(0.5).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(name + ".png"))
	_note("shot " + name)


func _report_screen(label: String) -> void:
	_note("== report: %s ==" % label)
	var pl := get_tree().root.find_child("Player", true, false)
	if pl is Node3D:
		_note("player at %s" % str((pl as Node3D).global_position))
	var lines := 0
	for c in _all(get_tree().root):
		if lines >= 300:
			break
		if not (c is Control) or not c.is_visible_in_tree():
			continue
		var text := ""
		if c is Label:
			text = c.text
		elif c is Button:
			text = c.text
		elif c is RichTextLabel:
			text = c.get_parsed_text()
		elif c is LineEdit:
			text = c.text
		if text.strip_edges() != "":
			_note("  %s: %s" % [c.get_class(), text.replace("\n", " / ")])
			lines += 1


func _all(root: Node) -> Array:
	var out: Array = [root]
	var i := 0
	while i < out.size():
		for ch in out[i].get_children():
			out.append(ch)
		i += 1
	return out


func _note(text: String) -> void:
	print("playtest: " + text)
	if _report != null:
		_report.store_line(text)
		_report.flush()


## What a multimesh draws, for the placement audit: a sphere's radius, or the class of the mesh.
func _mesh_kind(m: Mesh) -> String:
	if m is SphereMesh:
		return "sphere r%.2f" % (m as SphereMesh).radius
	return m.get_class() if m != null else "none"


## Stands at a thing in the room, where you stand to use it.
func _to_thing(id: String) -> void:
	var world := _world_node()
	for thing in world.get("_inside_things"):
		if String(thing["id"]) == id:
			world.player.cancel_target()
			world.player.global_position = Vector3(thing["stand"]) + Vector3(0, 0.1, 0)
			world.player.look_at(Vector3(thing["pos"].x, world.player.global_position.y, thing["pos"].z), Vector3.UP)
			return
	_note("no thing called " + id + " here")
