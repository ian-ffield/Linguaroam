# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Public transport: three bus lines and two tram lines, all of which start and end at Centrum.
## Each vehicle keeps to a timetable: a departure every 15 minutes from each end of its line.
## At each stop it stands with its doors open for a while, so you can get on (paying FARE kronor)
## or get off. The clock is the town clock, so the times on the shelter timetables match the time
## you see. The digital sign at the front of each vehicle shows the next stop, and while you ride
## the hint names the stops ahead of you.
##
## Times here are in game minutes. The town clock runs one game minute per 2 real seconds (0.9.39;
## it was one per second), so a dwell of DWELL game minutes is 2 * DWELL real seconds. Speeds are per
## game minute too, so they are doubled to keep the vehicles moving at the same speed on screen.
extends Node3D

const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")

const FARE := 43
const REACH := 9.0            # you can board a vehicle that is stopped this close to you
const HEADWAY := 15.0         # game minutes between departures from each end of a line
const DWELL := 5.0            # game minutes a vehicle stands at each stop (10 real seconds, 0.9.39)
const DAY := 1440.0
const SWING := 16.0           # metres over which a bus swings across the road as it turns round
const BUS_SPEED := 16.0       # metres per game minute (8 before 0.9.39, when a game minute was 1 real second)
const TRAM_SPEED := 18.0      # metres per game minute (9 before 0.9.39)
const LANE_BUS := 2.5         # a bus drives this far to the right of the road's centre line
const LANE_TRAM := 1.4        # the tram rails are this far either side of the avenue
const PAVEMENT := 6.5         # people walk in the middle of the pavement, this far from the road
# A shelter stands on the kerb strip, clear of that walking line (0.9.32). Distances from the road's centre.
const STAND_FRONT := 5.1      # the road side: posts and the name plate
const STAND_MID := 5.55       # the middle of the roof, the bench and the timetable boards
const STAND_BACK := 6.05      # the glass, on the walking side
const STAND_DEPTH := 1.1      # the roof, from the front post to the glass
const WHITE := Color("#F3EEE3")
const INK := Color("#1B1B1B")
const AMBER := Color("#FFB703")
const GLASS_C := Color("#9FD3EB")
const DOOR_C := Color("#BFD9E2")
const FRAME_C := Color("#3A3F47")
const ROOF_C := Color("#4A5A64")
const WOOD_C := Color("#8A5A3B")
const PLATE_C := Color("#1F4E8C")
const TYRE_C := Color("#1E1E1E")
const GS_BLUE := Color("#1F5A9E")     # the blue of Göteborgs Spårvägar's trams (blue and white)
const JOINT_C := Color("#3A3F47")     # the dark bellows where the two halves of an articulated tram meet
## Where the hub signs stand: on the pavement, near the stops of the lines that start there
## On the kerb strip (not the walking line): the bus hub at z 94.5 on the z = 100 street, the tram hub at -144.5 on the avenue.
const HUB_SIGN := {"bus": Vector2(-12.0, 94.5), "tram": Vector2(-12.0, -144.5)}
## The lines. Every line starts at Centrum (stop 0), and `d` is each stop's distance from it
## in metres along `dir`. The last stop is the terminus, where the line turns round.
const LINES := [
	{"kind": "bus", "no": 1, "colour": "#D62828", "name": "red", "sv": "röd",
		"from": [-25.0, 100.0], "dir": [-1.0, 0.0],
		"stops": [["Centrum", 0.0], ["Kvarnen", 100.0], ["Tallbacken", 200.0], ["Västergården", 300.0]]},
	{"kind": "bus", "no": 2, "colour": "#2A9D4B", "name": "green", "sv": "grön",
		"from": [25.0, 100.0], "dir": [1.0, 0.0],
		"stops": [["Centrum", 0.0], ["Storgården", 100.0], ["Hamnen", 200.0], ["Östergården", 300.0]]},
	{"kind": "bus", "no": 3, "colour": "#1D5FD1", "name": "blue", "sv": "blå",
		"from": [0.0, 125.0], "dir": [0.0, 1.0],
		"stops": [["Centrum", 0.0], ["Skolgatan", 50.0], ["Nordbyn", 150.0]]},
	{"kind": "tram", "no": 1, "colour": "#D62828", "name": "red", "sv": "röd",
		"from": [-25.0, -150.0], "dir": [-1.0, 0.0],
		"stops": [["Centrum", 0.0], ["Parkvägen", 100.0], ["Bruksgatan", 200.0], ["Västra Ängen", 300.0]]},
	{"kind": "tram", "no": 2, "colour": "#2A9D4B", "name": "green", "sv": "grön",
		"from": [25.0, -150.0], "dir": [1.0, 0.0],
		"stops": [["Centrum", 0.0], ["Trädgårdsgatan", 100.0], ["Ringen", 200.0], ["Östra Ängen", 300.0]]},
]

var player: Node3D = null
var _world: Node = null
var _font = null
var _sg: Geo = null                  # the shelters and hub signs, one mesh
var _lines: Array = []
var _boards: Array = []              # the timetable boards: {label, st, L, shown}
var _ride: Dictionary = {}           # the vehicle you are riding, or {}
var _clock := 0.0                    # game minutes since midnight of the first day
var _clock_on := false
var _last_hour := 0.0
var _board_t := 0.0


## `world_node` has the town clock (day_hour). `label_font` is the font for the signs.
func setup(player_node: Node3D, world_node: Node, label_font) -> void:
	player = player_node
	_world = world_node
	_font = label_font
	_sg = Geo.new()
	for spec in LINES:
		_lines.append(_make_line(spec))
	for L in _lines:
		for st in L.stands:
			_build_stand(L, st)
		for k in int(L.count):
			L.vehicles.append(_build_vehicle(L, k))
	_build_hubs()
	_sg.attach(self, Mat.vertex_colored(false))


func _process(delta: float) -> void:
	if player == null or _world == null or _lines.is_empty():
		return
	var t := _now()
	for L in _lines:
		for v in L.vehicles:
			_place(L, v, t)
	if is_riding():
		player.global_position = _ride.root.global_position + Vector3(0.0, 0.1, 0.0)
		player.velocity = Vector3.ZERO
	_board_t -= delta
	if _board_t <= 0.0:
		_board_t = 0.5
		_refresh_boards(t)


## The game clock, in game minutes, continuous across midnight. It follows the town clock,
## so a sleep that moves the clock on moves the buses on as well.
func _now() -> float:
	var h := float(_world.get("day_hour"))
	if not _clock_on:
		_clock_on = true
		_clock = h * 60.0
	else:
		_clock += (fposmod(h - _last_hour + 12.0, 24.0) - 12.0) * 60.0
	_last_hour = h
	return _clock


# ------------------------------------------------------------------ the timetable

## Works out one cycle of a line: out from Centrum to the terminus with a stop at each
## stop, then back to Centrum. A vehicle starts a cycle on leaving Centrum. The cycle is
## made as long as the vehicles need, so that one leaves Centrum every HEADWAY minutes.
func _make_line(spec: Dictionary) -> Dictionary:
	var is_bus: bool = String(spec.kind) == "bus"
	var speed := BUS_SPEED if is_bus else TRAM_SPEED
	var stops: Array = spec.stops
	var order: Array = []                  # [stop index, heading out?]
	for i in range(1, stops.size()):
		order.append([i, true])
	for i in range(stops.size() - 2, 0, -1):
		order.append([i, false])
	order.append([0, false])               # back at Centrum
	var travel := 0.0
	var at := 0.0
	for e in order:
		var to: float = stops[e[0]][1]
		travel += absf(to - at) / speed
		at = to
	var count := maxi(1, ceili((travel + DWELL * float(order.size())) / HEADWAY))
	var period := float(count) * HEADWAY
	var segs: Array = []                   # moves and stops, in order, covering one cycle
	var t := 0.0
	var d := 0.0
	for k in order.size():
		var e: Array = order[k]
		var prev_out: bool = order[(k - 1 + order.size()) % order.size()][1]
		var to: float = stops[e[0]][1]
		var leg := absf(to - d) / speed
		segs.append({"t0": t, "t1": t + leg, "move": true, "turn": prev_out != bool(e[1]), "d0": d, "d1": to, "out": e[1], "stop": e[0]})
		t += leg
		var wait := DWELL
		if k == order.size() - 1:
			wait = period - t              # Centrum: the rest of the cycle, so the next one leaves on time
		segs.append({"t0": t, "t1": t + wait, "move": false, "turn": false, "d0": to, "d1": to, "out": e[1], "stop": e[0]})
		t += wait
		d = to
	# Where the timetables stand: each stop with a stand, on the side the vehicle stops on
	var terminal: String = stops[stops.size() - 1][0]
	var stands: Array = []
	for k in segs.size():
		var s: Dictionary = segs[k]
		if s.move:
			continue
		var dep_out: bool = segs[(k + 1) % segs.size()].out
		stands.append({"stop": int(s.stop), "side": bool(s.out), "phase": fposmod(float(s.t1), HEADWAY),
			"dest": terminal if dep_out else String(stops[0][0])})
	var dir := Vector2(float(spec.dir[0]), float(spec.dir[1]))
	return {"kind": String(spec.kind), "no": int(spec.no), "colour": Color(String(spec.colour)),
		"name": String(spec.name), "sv": String(spec.sv), "stops": stops,
		"a": Vector2(float(spec.from[0]), float(spec.from[1])), "dir": dir,
		"lane": LANE_BUS if is_bus else LANE_TRAM, "speed": speed, "segs": segs,
		"period": period, "count": count, "stands": stands, "vehicles": []}


## Which way a vehicle is heading at segment `idx`: a stop is followed by the move that leaves it.
func _heading_out(L: Dictionary, idx: int) -> bool:
	var seg: Dictionary = L.segs[idx]
	if seg.move:
		return bool(seg.out)
	return bool(L.segs[(idx + 1) % L.segs.size()].out)


## The index of the cycle segment that `u` (minutes into the cycle) falls in.
func _seg_at(L: Dictionary, u: float) -> int:
	var segs: Array = L.segs
	for j in segs.size():
		var s: Dictionary = segs[j]
		if u >= float(s.t0) and u < float(s.t1):
			return j
	return segs.size() - 1


## The names of the next `count` stops after segment `idx`, going round the cycle.
func _ahead(L: Dictionary, idx: int, count: int) -> Array:
	var names: Array = []
	var segs: Array = L.segs
	for step in segs.size():
		var j := (idx + step) % segs.size()
		var s: Dictionary = segs[j]
		if s.move or j == idx:
			continue
		names.append(String(L.stops[int(s.stop)][0]))
		if names.size() >= count:
			break
	return names


# ------------------------------------------------------------------ the vehicles

## Puts a vehicle where its cycle says it is at time `t`.
func _place(L: Dictionary, v: Dictionary, t: float) -> void:
	var u := fposmod(t - float(v.k) * HEADWAY, float(L.period))
	var idx := _seg_at(L, u)
	var seg: Dictionary = L.segs[idx]
	var outbound: bool = seg.out
	var dsign := 1.0 if outbound else -1.0
	var moving: bool = seg.move
	var along := float(seg.d0)
	var lateral := dsign
	if moving:
		var f := (u - float(seg.t0)) / maxf(float(seg.t1) - float(seg.t0), 0.001)
		along = lerpf(float(seg.d0), float(seg.d1), f)
		if bool(seg.turn):
			# Turning round at a terminus or at Centrum: the vehicle swings across the road as it pulls away
			lateral = lerpf(-dsign, dsign, clampf(absf(along - float(seg.d0)) / SWING, 0.0, 1.0))
	var dir: Vector2 = L.dir
	var right := Vector2(-dir.y, dir.x)
	var c: Vector2 = L.a + dir * along + right * (lateral * float(L.lane))
	var root: Node3D = v.root
	root.position = Vector3(c.x, 0.06, c.y)
	root.rotation.y = atan2(-dir.y * dsign, dir.x * dsign)
	v.seg = idx
	v.cur = seg
	# The doors open while the vehicle stands at a stop
	var open := 0.0
	if not moving:
		open = clampf(minf(u - float(seg.t0), float(seg.t1) - u) * 1.2, 0.0, 1.0)
	v.open = open
	for door in v.leaves:
		var dl: MeshInstance3D = door.l
		var dr: MeshInstance3D = door.r
		var dx := float(door.x)
		dl.position.x = dx - 0.25 - open * 0.46
		dr.position.x = dx + 0.25 + open * 0.46
	# The front shows the stop it is at or going to; the back shows where it goes next
	var stop_name := String(L.stops[int(seg.stop)][0])
	var front_text := ("Nästa\n" if moving else "Nu\n") + stop_name
	var rear_text := "Mot\n" + _destination(L, _heading_out(L, idx))
	if front_text != String(v.shown[0]):
		v.shown[0] = front_text
		(v.front as Label3D).text = front_text
	if rear_text != String(v.shown[1]):
		v.shown[1] = rear_text
		(v.rear as Label3D).text = rear_text


## A bus or tram: the body, the doors, the signs at both ends. Its timetable place is `k`.
func _build_vehicle(L: Dictionary, k: int) -> Dictionary:
	var dims := _dims(String(L.kind))
	var half: float = dims.half
	var hw: float = dims.half_w
	var mid: float = dims.mid
	var high: float = dims.high
	var col: Color = L.colour
	var root := Node3D.new()
	add_child(root)
	var g: Geo = Geo.new()
	g.box(Vector3(0, mid, 0), Vector3(2.0 * half, high, 2.0 * hw), WHITE)
	# Gothenburg's blue-and-white livery: a blue lower body, with a stripe in the line's colour
	g.box(Vector3(0, 0.78, 0), Vector3(2.0 * half + 0.04, 1.05, 2.0 * hw + 0.02), GS_BLUE)
	g.box(Vector3(0, 1.33, 0), Vector3(2.0 * half + 0.05, 0.08, 2.0 * hw + 0.03), col)
	# The articulation: a dark joint across the middle, where the two halves of the tram meet
	g.box(Vector3(0, mid, 0), Vector3(1.1, high - 0.3, 2.0 * hw + 0.06), JOINT_C)
	# A sloping windscreen in each end (the glass of a low-floor tram)
	for end in [-1.0, 1.0]:
		g.quad(Vector3(end * (half + 0.02), mid + 0.2, 0), Vector3(0, 0, 0.9), Vector3(0, 0.55, 0), Vector3(end, 0, 0), GLASS_C)
	# The pantograph on the roof: a pole and a head bar that touches the wire
	g.box(Vector3(0, mid + high * 0.5 + 0.35, 0), Vector3(0.08, 0.7, 0.08), INK)
	g.box(Vector3(0, mid + high * 0.5 + 0.72, 0), Vector3(0.1, 0.07, 1.6), INK)
	g.box(Vector3(0, mid + high * 0.5 + 0.03, 0), Vector3(2.0 * half - 0.2, 0.08, 2.0 * hw - 0.1), INK)
	for side in [-1.0, 1.0]:
		for wx in dims.windows:
			g.quad(Vector3(float(wx), mid + 0.35, side * (hw + 0.01)), Vector3(0.45, 0, 0), Vector3(0, 0.42, 0),
				Vector3(0, 0, side), GLASS_C)
	for bx in dims.bogies:
		g.box(Vector3(float(bx), 0.3, 0), Vector3(2.0, 0.5, 2.2), TYRE_C)
	# The front and rear signs: a dark panel, the line's colour and number, and the text
	var sy: float = mid + high * 0.5 - 0.3
	for end in [-1.0, 1.0]:
		g.box(Vector3(end * (half + 0.03), sy, 0), Vector3(0.06, 0.62, 1.9), INK)
		g.box(Vector3(end * (half + 0.07), sy, -0.69), Vector3(0.04, 0.58, 0.48), col)
	# 0.9.64: the body is solid, from just above the rails to the roof, so a person or the player cannot
	# walk through a tram or bus. The solid is in the root's own space, so it moves with the vehicle.
	g.solids.append([Vector3(0, (0.05 + mid + high * 0.5) * 0.5, 0), Vector3(2.0 * half, mid + high * 0.5 - 0.05, 2.0 * hw)])
	g.attach(root, Mat.vertex_colored(false))
	var body := _body_of(root)
	# The doors: two leaves for each door, on the right-hand side (the side of the stops)
	var leaves: Array = []
	for dx in dims.doors:
		var left := _leaf(root, float(dx) - 0.25, hw + 0.05)
		var right := _leaf(root, float(dx) + 0.25, hw + 0.05)
		leaves.append({"l": left, "r": right, "x": float(dx)})
	var no := str(int(L.no))
	_label_in(root, Vector3(half + 0.1, sy, -0.69), 90.0, no, 36, WHITE, 0.011)
	var front := _label_in(root, Vector3(half + 0.1, sy, 0.2), 90.0, "", 22, AMBER, 0.008)
	_label_in(root, Vector3(-half - 0.1, sy, -0.69), -90.0, no, 36, WHITE, 0.011)
	var rear := _label_in(root, Vector3(-half - 0.1, sy, 0.2), -90.0, "", 22, AMBER, 0.008)
	# The operator's name in white on the blue lower body, between the doors (both sides)
	_label_in(root, Vector3(-4.6, 0.8, hw + 0.03), 0.0, "Göteborgs Spårvägar", 30, WHITE, 0.011)
	_label_in(root, Vector3(4.6, 0.8, -hw - 0.03), 180.0, "Göteborgs Spårvägar", 30, WHITE, 0.011)
	return {"root": root, "body": body, "k": k, "L": L, "seg": 0, "cur": {}, "open": 0.0, "leaves": leaves,
		"front": front, "rear": rear, "shown": ["", ""], "dims": dims}


## The solid body under a vehicle's root (0.9.64), so that the rider can be let through it.
func _body_of(root: Node3D) -> StaticBody3D:
	for c in root.get_children():
		if c is StaticBody3D:
			return c as StaticBody3D
	return null


func _dims(kind: String) -> Dictionary:
	if kind == "tram":
		return {"half": 7.5, "half_w": 1.3, "mid": 1.7, "high": 2.9, "lift": 7.5,
			"doors": [2.0, -2.0], "windows": [-6.0, -4.0, 4.0, 6.0], "bogies": [-5.0, 0.0, 5.0]}
	return {"half": 4.0, "half_w": 1.25, "mid": 1.6, "high": 2.8, "lift": 6.0,
		"doors": [2.7, -1.2], "windows": [-3.0, 0.2, 1.4], "bogies": [-2.4, 2.4]}


func _leaf(root: Node3D, x: float, z: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.46, 2.2, 0.08)
	m.mesh = box
	m.material_override = Mat.toon(DOOR_C)
	m.position = Vector3(x, 1.45, z)
	root.add_child(m)
	return m


# ------------------------------------------------------------------ stops and shelters

## A shelter on the kerb strip at a stop, on `side` of the road: a roof, a glass back, a
## bench, a name plate and a timetable board at each end. The strip runs from the kerb
## (5 m out from the road's centre) to the glass (6.05 m), so people walking the
## pavement (6.5 m out, see PAVEMENT) pass clear of it, and it stands clear of the houses'
## doors (about 7.3 m out).
func _build_stand(L: Dictionary, st: Dictionary) -> void:
	var d: float = float(L.stops[int(st.stop)][1])
	var side := 1.0 if bool(st.side) else -1.0
	var g := _sg
	_box2(g, L, d, 0.0, side * STAND_MID, 2.45, 5.6, STAND_DEPTH, 0.12, ROOF_C)
	_box2(g, L, d, 0.0, side * STAND_BACK, 0.5, 5.4, 0.04, 1.95, GLASS_C)
	for along in [-2.7, 2.7]:
		for across in [side * STAND_FRONT, side * STAND_BACK]:
			_box2(g, L, d, along, across, 0.0, 0.07, 0.07, 2.45, FRAME_C)
	_box2(g, L, d, 0.0, side * STAND_MID, 0.42, 2.2, 0.5, 0.08, WOOD_C)
	# The stop's name, on a plate at the road side of the shelter, facing the road
	_box2(g, L, d, 0.0, side * STAND_FRONT, 0.0, 0.08, 0.08, 1.9, FRAME_C, true)
	_box2(g, L, d, 0.0, side * STAND_FRONT, 1.9, 1.3, 0.05, 0.45, PLATE_C, true)
	var to_road := -side * _right(L)
	var p := _pt(L, d, 0.0, side * (STAND_FRONT - 0.05))
	_label_in(self, Vector3(p.x, 2.125, p.y), _yaw(to_road), String(L.stops[int(st.stop)][0]), 24, WHITE, 0.0075)
	# The timetable: a board at each end of the shelter, facing outwards along the pavement
	for s in [-1.0, 1.0]:
		_box2(g, L, d, s * 2.95, side * STAND_MID, 0.9, 0.05, 1.0, 1.3, WHITE, true)
		_box2(g, L, d, s * 2.95, side * STAND_MID, 0.0, 0.07, 0.07, 0.9, FRAME_C, true)    # its post, from the pavement up to the board
		var fwd: Vector2 = L.dir * s
		var q := _pt(L, d, s * 3.03, side * STAND_MID)     # 0.03 outside the board's face (its half-thickness is 0.025)
		var lab := _label_in(self, Vector3(q.x, 1.55, q.y), _yaw(fwd), "", 20, INK, 0.0062)
		_boards.append({"label": lab, "st": st, "L": L, "shown": ""})


## The bus station and tram station signs at Centrum, facing the road.
func _build_hubs() -> void:
	for kind in ["bus", "tram"]:
		var p: Vector2 = HUB_SIGN[kind]
		var towards := 1.0 if kind == "bus" else -1.0
		_sg.box(Vector3(p.x, 1.25, p.y), Vector3(0.1, 2.5, 0.1), FRAME_C, true)
		_sg.box(Vector3(p.x, 2.95, p.y), Vector3(2.6, 0.95, 0.06), PLATE_C, true)
		var text := "CENTRUM\nBuss 1 · 2 · 3" if kind == "bus" else "CENTRUM\nSpårvagn 1 · 2"
		_label_in(self, Vector3(p.x, 2.95, p.y + towards * 0.07), 0.0 if kind == "bus" else 180.0, text, 26, WHITE, 0.0085)


## Fills in the timetable boards for the time `t`: the next six departures from each stand.
func _refresh_boards(t: float) -> void:
	for b in _boards:
		var st: Dictionary = b.st
		var L: Dictionary = b.L
		var ph := float(st.phase)
		var first := ph + (floorf((t - ph) / HEADWAY) + 1.0) * HEADWAY
		var text := "%s %d (%s)" % [_name_sv(L), int(L.no), String(L.sv)]
		for j in 6:
			var m := fposmod(first + float(j) * HEADWAY, DAY)
			text += "\n%02d.%02d  %s" % [int(m / 60.0), int(fposmod(m, 60.0)), String(st.dest)]
		if text != String(b.shown):
			b.shown = text
			(b.label as Label3D).text = text
	_announce_ride()


## The spoken announcements in the vehicle you ride: "Nästa, Kvarnen." as it heads for the next stop,
## and the name of the stop as it stands at one. One announcement at a time, so the voice never talks
## over itself; a stop that was missed while someone else was talking is still called when the voice is free.
func _announce_ride() -> void:
	if not is_riding() or Voice.speaking:
		return
	var cur: Dictionary = _ride.cur
	var moving := bool(cur.move)
	var stop := int(cur.stop)
	var key := "%d%s" % [stop, "n" if moving else "s"]
	if String(_ride.get("said", "")) == key:
		return
	_ride["said"] = key
	var stop_name := String(_ride.L.stops[stop][0])
	# The vehicle's own speaker: a megaphone, and quieter than the talk
	Voice.speak(("Nästa, %s." if moving else "%s.") % stop_name, -1.0, {"gender": "f", "pitch": 1.0}, {"megaphone": true, "gain": 0.4})


# ------------------------------------------------------------------ boarding and riding

## The buses and trams on the road, for the cars to give way to (traffic.gd). Each is
## {v, xz, h, speed, transit, moving}: its place and heading on the ground, and its speed.
func road_users() -> Array:
	var out: Array = []
	for L in _lines:
		for v in L.vehicles:
			var seg: Dictionary = v.cur
			if seg.is_empty():
				continue        # not placed on the road yet (the first frames, before transit has run)
			var root: Node3D = v.root
			var f: Vector3 = root.global_basis.x
			var moving: bool = seg.move
			out.append({"v": null, "xz": Vector2(root.global_position.x, root.global_position.z),
				"h": Vector2(f.x, f.z).normalized(), "speed": float(L.speed) if moving else 0.0,
				"transit": true, "moving": moving})
	return out


func is_riding() -> bool:
	return not _ride.is_empty()


## The vehicle that stands at a stop near you with its doors open, or {} if there is none.
func boarding_car() -> Dictionary:
	if player == null or _lines.is_empty() or is_riding():
		return {}
	var best: Dictionary = {}
	var best_d := REACH
	var here := Vector2(player.global_position.x, player.global_position.z)
	for L in _lines:
		for v in L.vehicles:
			if float(v.open) < 0.5:
				continue
			var at: Vector3 = v.root.global_position
			var d := Vector2(at.x, at.z).distance_to(here)
			if d < best_d:
				best_d = d
				best = v
	return best


## What the hint says about buses and trams: where you are riding and the stops ahead,
## or that a vehicle is waiting here. "" if there is nothing to say.
func hint_text() -> String:
	if player == null or _lines.is_empty():
		return ""
	if is_riding():
		var L: Dictionary = _ride.L
		var ahead := _ahead(L, int(_ride.seg), 3)
		if float(_ride.open) >= 0.5:
			return "Stopped at %s. Press E to get off. This %s goes towards %s." % [
				String(L.stops[int(_ride.cur.stop)][0]), _name_en(L), _destination(L, _heading_out(L, int(_ride.seg)))]
		var next := String(ahead[0]) if not ahead.is_empty() else ""
		return "On %s %d (%s), towards %s. Next stop: %s. Then: %s. Press E at a stop to get off." % [
			_name_en(L), int(L.no), String(L.name), _destination(L, _heading_out(L, int(_ride.seg))), next, _join(ahead.slice(1))]
	var v := boarding_car()
	if v.is_empty():
		return ""
	var vl: Dictionary = v.L
	return "%s %d (%s) is at %s. Press E to get on: %d kr." % [
		_name_en(vl), int(vl.no), String(vl.name), String(vl.stops[int(v.cur.stop)][0]), FARE]


## Pays and gets on the vehicle at the stop, or gets off it if you are riding. Returns the
## message to show you ("" if there is nothing to do here).
func press_e() -> String:
	if player == null:
		return ""
	if is_riding():
		if float(_ride.open) < 0.5:
			var ahead := _ahead(_ride.L, int(_ride.seg), 1)
			return "Not yet. The next stop is %s: wait until the doors open there." % String(ahead[0] if not ahead.is_empty() else "Centrum")
		var stop_name := String(_ride.L.stops[int(_ride.cur.stop)][0])
		_alight()
		return "You got off at %s." % stop_name
	var v := boarding_car()
	if v.is_empty():
		return ""
	if bool(player.riding):
		return "Put the bicycle away first (B), then get on the bus or tram."
	if not Life.pay_fare(FARE):
		return "A ride costs %d kr, and you do not have that much." % FARE
	Progress.note("ride")
	_ride = v
	# 0.9.64: the rider is carried inside the vehicle's own body, so the two must not push each other
	if v.get("body") != null:
		player.add_collision_exception_with(v.body)
	player.cancel_target()
	player.controls_enabled = false
	var L: Dictionary = v.L
	var ahead := _ahead(L, int(v.seg), 3)
	return "Paid %d kr. %s %d towards %s. Next stop: %s." % [FARE, _name_en(L), int(L.no),
		_destination(L, _heading_out(L, int(v.seg))), String(ahead[0] if not ahead.is_empty() else "")]


## Where the camera goes while you ride: behind the vehicle and above it, looking forward
## along the road it is on, so you see where it is going.
func ride_camera() -> Dictionary:
	if not is_riding():
		return {}
	var root: Node3D = _ride.root
	var fwd: Vector3 = root.global_basis.x.normalized()
	var dims: Dictionary = _ride.dims
	var at: Vector3 = root.global_position
	var back := float(dims.half) * 2.0
	return {"pos": at - fwd * back + Vector3.UP * float(dims.lift), "look": at + fwd * 10.0 + Vector3.UP * 1.2}


func _alight() -> void:
	var L: Dictionary = _ride.L
	var seg: Dictionary = _ride.cur
	var side := 1.0 if bool(seg.out) else -1.0
	var at := _pt(L, float(seg.d0), 0.6, side * 5.2)
	player.global_position = Vector3(at.x, 0.12, at.y)
	player.velocity = Vector3.ZERO
	player.controls_enabled = true
	if _ride.get("body") != null:
		player.remove_collision_exception_with(_ride.body)
	_ride = {}


# ------------------------------------------------------------------ helpers

## A point `along` metres along the line from its stop `d` (in metres from Centrum), and
## `across` metres to the right of the direction of travel (negative is to the left).
func _pt(L: Dictionary, d: float, along: float, across: float) -> Vector2:
	var dir: Vector2 = L.dir
	return L.a + dir * (d + along) + _right(L) * across


func _right(L: Dictionary) -> Vector2:
	var dir: Vector2 = L.dir
	return Vector2(-dir.y, dir.x)


## A box on a stand: `along` and `across` are measured from the stop's point on the road.
## `bottom` is its lowest height; the box is `len_a` long along the line and `len_c` across it.
func _box2(g: Geo, L: Dictionary, d: float, along: float, across: float, bottom: float,
		len_a: float, len_c: float, height: float, col: Color, solid: bool = false) -> void:
	var c := _pt(L, d, along, across)
	var dir: Vector2 = L.dir
	var right := _right(L)
	var sx := absf(dir.x) * len_a + absf(right.x) * len_c
	var sz := absf(dir.y) * len_a + absf(right.y) * len_c
	g.box(Vector3(c.x, bottom + height * 0.5, c.y), Vector3(sx, height, sz), col, solid)


## Turns a direction on the ground (x, z) into degrees for a Label3D, which faces +z.
func _yaw(v: Vector2) -> float:
	return rad_to_deg(atan2(v.x, v.y))


func _label_in(parent: Node, pos: Vector3, yaw_deg: float, text: String, size: int, col: Color, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	if _font != null:
		l.font = _font
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = col
	l.outline_size = 0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = pos
	l.rotation_degrees.y = yaw_deg
	parent.add_child(l)
	return l


func _destination(L: Dictionary, out: bool) -> String:
	var stops: Array = L.stops
	return String(stops[stops.size() - 1][0]) if out else String(stops[0][0])


func _name_en(L: Dictionary) -> String:
	return "Bus" if String(L.kind) == "bus" else "Tram"


func _name_sv(L: Dictionary) -> String:
	return "Buss" if String(L.kind) == "bus" else "Spårvagn"


func _join(names: Array) -> String:
	var out := ""
	for i in names.size():
		out += (", " if i > 0 else "") + String(names[i])
	return out
