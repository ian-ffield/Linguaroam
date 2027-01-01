# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The tunnelbana: three lines and seven stations under the city, like Stockholm's. A station is entered at its
## street entrance (a glass pavilion with a blue T on a pole, see city.gd, _metro_plaza). Under the street is a
## concourse with a ticket machine, shop kiosks and a step-free lift, and beyond a glass barrier a platform with a
## train in the tunnel. The train takes you to any other station on a line that calls at yours, for the same fare
## as a bus or a tram.
##
## Station rooms are built like the shops (see interior.gd): the room is built far away, and you walk out through
## its front door onto the pavement by the station's pavilion (see world.gd, _enter_metro and metro_go).
const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")
const InteriorScript := preload("res://scripts/world/interior.gd")

const FARE := 43                # kronor, as for a bus or a tram (SL single ticket, 2026)
const W := 22.0                 # the width of a station room (x)
const D := 44.0                 # its depth (z): the concourse at the front, the platform and the track at the back
const H := 3.4                  # the ceiling, as in the shops
const BARRIER_Z := -2.0         # the glass barrier between the concourse and the platform
const EDGE_Z := -12.0           # the platform's edge, beside the track
const TRAIN_Z := -16.0          # the middle of the train in the track
const TRAIN_HALF := 2.8         # half the train's depth
const GAP := 4.0                # the way through the barrier, from x = -GAP to GAP
const TILE := Color("#BFBBB2")
const PLATFORM := Color("#9AA0A8")
const TRACK := Color("#2B2F36")
const TACTILE := Color("#F4C430")   # yellow tactile paving: a guide for people who cannot see well
const WHITE := Color("#F3F1EC")
const WALL := Color("#D6CFC0")       # the walls: warm off-white tiles, not the bright white of a shop (0.9.95)
const CEILING := Color("#7D8087")    # the ceiling: a darker grey, with the lights set in it (0.9.95)
## The render layer (bit) the station room is drawn on. The sun does not light this layer (world.gd _sun_underground), so
## a station is lit by its own lamps, as a real one is (0.9.95: it was bright white, lit by the sun from outside).
const UNDERGROUND_LAYER := 19
const GLASS_WALL := Color("#B9DDEA")
const BLUE_SIGN := Color("#1F4E8C")
const SILVER := Color("#C9CED6")

## The lines, as on Stockholm's network: each has a number, a colour and its stations in order.
const LINES := [
	{"no": 1, "name": "Röda linjen", "name_en": "red line", "colour": "#E3262E",
		"stops": ["Västergården", "Centrum", "Kvarnen"]},
	{"no": 2, "name": "Gröna linjen", "name_en": "green line", "colour": "#1E9E4A",
		"stops": ["Hamnen", "Centrum", "Östergården"]},
	{"no": 3, "name": "Blå linjen", "name_en": "blue line", "colour": "#1F6FB5",
		"stops": ["Nordbyn", "Parkvägen", "Centrum"]},
]

## The stations. `block` is the city block whose street side holds the station's entrance (see city.gd).
## `en` says what the Swedish name means, for learners.
const STATIONS := [
	{"name": "Centrum", "en": "centre", "block": Vector2i(0, 2)},
	{"name": "Kvarnen", "en": "the mill", "block": Vector2i(3, 2)},
	{"name": "Västergården", "en": "the west farm", "block": Vector2i(-3, 2)},
	{"name": "Hamnen", "en": "the harbour", "block": Vector2i(0, -3)},
	{"name": "Östergården", "en": "the east farm", "block": Vector2i(0, 5)},
	{"name": "Nordbyn", "en": "the north village", "block": Vector2i(-3, -3)},
	{"name": "Parkvägen", "en": "the park road", "block": Vector2i(-3, 0)},
]


## The index of the station whose entrance is on this block, or -1.
static func station_at(block: Vector2i) -> int:
	for k in STATIONS.size():
		if STATIONS[k]["block"] == block:
			return k
	return -1


## The lines that call at a station, as their LINES entries.
static func lines_of(index: int) -> Array:
	var stop_name := String(STATIONS[index]["name"])
	var out: Array = []
	for L in LINES:
		if (L["stops"] as Array).has(stop_name):
			out.append(L)
	return out


## Where you can ride to from a station: {index, line} for each other stop on each line that calls here.
static func destinations(index: int) -> Array:
	var here := String(STATIONS[index]["name"])
	var out: Array = []
	for L in lines_of(index):
		for stop in L["stops"]:
			if String(stop) == here:
				continue
			out.append({"index": station_index_named(String(stop)), "line": L})
	return out


## The index of the station with this name, or -1.
static func station_index_named(stop_name: String) -> int:
	for k in STATIONS.size():
		if String(STATIONS[k]["name"]) == stop_name:
			return k
	return -1


## The line names for a station's signs, such as "Röda linjen 1 · Blå linjen 3".
static func line_names(index: int) -> String:
	var parts: Array = []
	for L in lines_of(index):
		parts.append("%s %d" % [String(L["name"]), int(L["no"])])
	return " · ".join(parts)


## Builds the station room for station `index` under `root`. Returns the spawn point (at the way in), the
## platform spawn point (for arriving by train), the way out, the room's things and its size.
static func build(root: Node3D, index: int) -> Dictionary:
	var g := Geo.new()
	var name_sv := String(STATIONS[index]["name"])
	var lines := lines_of(index)
	var line_col := BLUE_SIGN
	if not lines.is_empty():
		line_col = Color(String((lines[0] as Dictionary)["colour"]))

	# The shell: floor, ceiling and walls. The front wall has the way in; the back wall is the tunnel's end.
	g.box(Vector3(0, -0.05, 0), Vector3(W, 0.1, D), TILE, true)
	g.box(Vector3(0, H + 0.05, 0), Vector3(W, 0.1, D), CEILING, true)
	g.box(Vector3(0, H * 0.5, -D * 0.5), Vector3(W, H, 0.2), WALL, true)
	for s in [-1.0, 1.0]:
		g.box(Vector3(s * W * 0.5, H * 0.5, 0), Vector3(0.2, H, D), WALL, true)
	var side_w := (W - InteriorScript.DOOR_W) * 0.5
	for s in [-1.0, 1.0]:
		g.box(Vector3(s * (InteriorScript.DOOR_W * 0.5 + side_w * 0.5), H * 0.5, D * 0.5), Vector3(side_w, H, 0.2), WALL, true)
	g.box(Vector3(0, (InteriorScript.DOOR_H + H) * 0.5, D * 0.5), Vector3(InteriorScript.DOOR_W, H - InteriorScript.DOOR_H, 0.2), WALL, true)

	# The platform (between the barrier and the edge) and the track behind it, drawn just above the floor
	g.quad(Vector3(0, 0.005, (BARRIER_Z + EDGE_Z) * 0.5), Vector3(W * 0.5 - 0.2, 0, 0),
		Vector3(0, 0, (BARRIER_Z - EDGE_Z) * 0.5), Vector3.UP, PLATFORM)
	g.quad(Vector3(0, 0.004, (-D * 0.5 + EDGE_Z) * 0.5), Vector3(W * 0.5 - 0.2, 0, 0),
		Vector3(0, 0, (EDGE_Z + D * 0.5) * 0.5), Vector3.UP, TRACK)
	for rz in [-20.0, -21.4]:
		g.box(Vector3(0, 0.03, rz), Vector3(W - 0.6, 0.06, 0.12), SILVER)

	# Yellow tactile paving along the barrier and along the platform's edge, with raised dots between the ways through
	for z in [BARRIER_Z - 0.4, EDGE_Z + 0.4]:
		g.quad(Vector3(0, 0.007, z), Vector3(W * 0.5 - 0.2, 0, 0), Vector3(0, 0, 0.3), Vector3.UP, TACTILE)
		var x := -W * 0.5 + 0.8
		while x < W * 0.5 - 0.8:
			if absf(x) > GAP + 0.6:
				g.box(Vector3(x, 0.03, z), Vector3(0.14, 0.04, 0.14), TACTILE)
			x += 0.6

	# The barrier: a glass wall with a gap in the middle, and the ways through it
	var side := W * 0.5 - GAP
	for s in [-1.0, 1.0]:
		var bx: float = s * (GAP + side * 0.5)
		g.box(Vector3(bx, 1.2, BARRIER_Z), Vector3(side, 2.4, 0.15), GLASS_WALL, true)
	g.box(Vector3(0, 2.9, BARRIER_Z), Vector3(W, 1.0, 0.15), WALL, true)

	# The platform screen at the edge: a glass wall with a rail on top, so nobody walks onto the track
	g.box(Vector3(0, 0.6, EDGE_Z - 0.1), Vector3(W - 0.4, 1.2, 0.12), GLASS_WALL, true)
	g.box(Vector3(0, 1.22, EDGE_Z - 0.1), Vector3(W - 0.4, 0.06, 0.2), SILVER)

	# The train in the track: a long body in the line's colour, with windows that face the platform
	g.box(Vector3(0, 1.5, TRAIN_Z), Vector3(W - 0.6, 2.9, TRAIN_HALF * 2.0), WALL, true)
	g.box(Vector3(0, 0.55, TRAIN_Z), Vector3(W - 0.6, 0.5, TRAIN_HALF * 2.0), line_col, true)
	g.box(Vector3(0, 2.25, TRAIN_Z), Vector3(W - 0.6, 0.35, TRAIN_HALF * 2.0), line_col, true)
	for k in 6:
		var wx := -W * 0.5 + 2.2 + float(k) * 3.4
		g.quad(Vector3(wx, 1.8, TRAIN_Z + TRAIN_HALF + 0.01), Vector3(1.2, 0, 0), Vector3(0, 0.45, 0),
			Vector3(0, 0, 1), GLASS_WALL)
	# The tunnel's mouth, dark, on the back wall
	g.quad(Vector3(0, H * 0.4, -D * 0.5 + 0.12), Vector3(W * 0.35, 0, 0), Vector3(0, H * 0.35, 0),
		Vector3(0, 0, 1), TRACK)

	# The concourse: a ticket machine, the step-free lift, and shop kiosks along the left wall
	var things: Array = []
	var ticket_x := W * 0.5 - 2.0
	g.box(Vector3(ticket_x, 0.9, 13.0), Vector3(0.9, 1.8, 0.6), BLUE_SIGN, true)
	g.quad(Vector3(ticket_x, 1.5, 12.69), Vector3(0.3, 0, 0), Vector3(0, 0.2, 0), Vector3(0, 0, -1), Color("#FFD60A"))
	InteriorScript._thing(things, "biljett", "machine", Vector3(ticket_x, 0, 13.0), Vector3(ticket_x, 0, 11.0),
		"Biljettautomaten", "Ticket machine", 1.8, 0.8)
	var lift_x := W * 0.5 - 2.0
	g.box(Vector3(lift_x, 1.6, 4.0), Vector3(1.8, 3.2, 2.2), WHITE, true)
	g.quad(Vector3(lift_x, 1.5, 2.88), Vector3(0.7, 0, 0), Vector3(0, 1.0, 0), Vector3(0, 0, -1), GLASS_WALL)
	InteriorScript._thing(things, "hiss", "info", Vector3(lift_x, 0, 4.0), Vector3(lift_x, 0, 2.2),
		"Hiss · tillgänglig för alla", "Lift: step-free for everyone, including wheelchairs and prams", 1.6, 1.0)
	InteriorScript._text(root, "Tillgänglig · step-free", Vector3(W * 0.5 - 0.15, 2.7, 4.0), -PI * 0.5, 34, BLUE_SIGN)
	var kiosks := [["Bageriet", "bakery kiosk: bread and buns"], ["Kiosken", "newsstand: papers and sweets"],
		["Blomsterbutiken", "flower shop: flowers for the way home"]]
	for k in kiosks.size():
		var z := 6.0 + float(k) * 4.0
		var x := -W * 0.5 + 1.4
		g.box(Vector3(x, 1.2, z), Vector3(2.2, 2.4, 3.2), Color("#F6F3EA"), true)
		g.quad(Vector3(x + 1.11, 1.1, z), Vector3(0, 0, 1.3), Vector3(0, 0.7, 0), Vector3(1, 0, 0), GLASS_WALL)
		g.box(Vector3(x, 2.6, z), Vector3(2.4, 0.3, 3.4), line_col)
		InteriorScript._text(root, String(kiosks[k][0]), Vector3(x + 1.2, 2.6, z), PI * 0.5, 30, WHITE)
		InteriorScript._thing(things, "kiosk%d" % k, "info", Vector3(x + 1.1, 0, z), Vector3(x + 2.6, 0, z),
			String(kiosks[k][0]), String(kiosks[k][1]), 1.2, 1.4)
	InteriorScript._bin(g, 3.0, 17.5)
	InteriorScript._bin(g, -3.0, 17.5)

	# The barrier's signs: the station name for the concourse, and the lines for the platform
	InteriorScript._text(root, "Tunnelbana · %s" % name_sv, Vector3(0, 2.7, BARRIER_Z + 0.1), 0.0, 52, WHITE)
	InteriorScript._text(root, "Plattform · %s" % line_names(index), Vector3(0, 2.7, BARRIER_Z - 0.1), PI, 40, WHITE)

	# Benches on the platform
	InteriorScript._bench(g, -6.0, -6.0, 1.0)
	InteriorScript._bench(g, 6.0, -6.0, 1.0)

	# The ride: the train, where you press E to choose where to go
	InteriorScript._thing(things, "tag", "train", Vector3(0, 0, EDGE_Z + 0.6), Vector3(0, 0, EDGE_Z + 2.4),
		"Tåget · åk till en annan station", "The train: ride to another station", 2.2, 1.6)

	# Lights: a row of lamps in the ceiling, each with its own light (the station has no sun, so they light it)
	for lx in [-W * 0.25, W * 0.25]:
		for lz in [10.0, 0.0, -7.0]:
			g.box(Vector3(float(lx), H - 0.1, lz), Vector3(0.9, 0.2, 0.9), Color("#FFF2B3"))
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(float(lx), H - 0.6, lz)
			lamp.light_color = Color("#FFF0CC")
			lamp.light_energy = 0.75
			lamp.omni_range = W * 0.55
			lamp.shadow_enabled = false
			root.add_child(lamp)
	g.attach(root, Mat.vertex_colored(false))
	underground_layer(root)

	return {"spawn": Vector3(0, 0, D * 0.5 - 1.2), "platform_spawn": Vector3(0, 0, EDGE_Z + 3.0),
		"exit": Vector3(0, 0, D * 0.5 + 0.9), "things": things, "jobs": [], "width": W, "depth": D}


## Puts every drawn part of a station room on the underground layer (see UNDERGROUND_LAYER), so only its own lamps light it.
static func underground_layer(root: Node3D) -> void:
	for n in root.find_children("*", "VisualInstance3D", true, false):
		(n as VisualInstance3D).layers = 1 << UNDERGROUND_LAYER
