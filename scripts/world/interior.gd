# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The inside of a building, built when you walk in and freed when you walk
## out. Every kind of place has its own room: a grocery store with a cooler,
## shelves with price tags and a till; a café with a chalkboard menu; the
## station hall with a departure board, ticket machines and a kiosk; a gym, a
## library, a classroom, a hair salon, clothes, furniture and bicycle shops,
## the dance pavilion, the garden shed and your home.
##
## There are no marked spots on the floor. What you can do in a room is done
## in one of two ways:
##   * through the person who works there (ordering, paying, asking for work);
##   * by walking up to a real object and pressing E, or clicking it: the bed,
##     the fridge, a treadmill, a ticket machine, a product on a shelf.
## Each such object is a "thing" (see _thing). A work shift is a list of
## "jobs": sentences the person says ("Torka av bordet vid fönstret."), each
## with the thing you have to go to.
extends RefCounted

const Geo := preload("res://scripts/world/geo.gd")
const Goods := preload("res://scripts/world/goods.gd")
const Mat := preload("res://scripts/world/materials.gd")
const BicycleModel := preload("res://scripts/world/bicycle.gd")
const SIGN_FONT := "res://assets/fonts/FreeSerifBold.ttf"

const H := 3.4         # ceiling height
## How far inside the front wall you come in. The camera needs room behind you (world.gd, _room_reach): at 1.2 m it sat in the door.
const SPAWN_IN := 2.2
## Rooms where the chairs stand just inside the door: there you come in at the old depth, or the person to talk to is out of reach
## from the spawn (tools/check_rooms.py checks it).
const SPAWN_IN_BY_SERVICE := {"library": 1.2}
const DOOR_W := 1.6
const DOOR_H := 2.6
const PX := 0.006      # the size of one text pixel on signs and price tags

## Room sizes (width x, depth z) by kind. The door is in the +z wall.
const SIZES := {
	"shop": Vector2(12.0, 9.0), "cafe": Vector2(13.0, 10.0), "class": Vector2(12.0, 9.0),
	"home": Vector2(10.0, 8.0), "gym": Vector2(16.0, 12.0), "bike": Vector2(12.0, 9.0),
	"pavilion": Vector2(14.0, 12.0), "shed": Vector2(10.0, 8.0), "pharmacy": Vector2(12.0, 9.0),
}
## Some services need another size than their kind (the station hall, the grocery).
const SERVICE_SIZES := {
	"ticket": Vector2(20.0, 14.0), "food": Vector2(16.0, 12.0), "gym": Vector2(16.0, 12.0),
	"salon": Vector2(10.0, 8.0), "hospital": Vector2(14.0, 10.0),
	"books": Vector2(12.0, 9.0), "flowers": Vector2(12.0, 9.0),
}
## Sign colours (plate, letters) by service, or by kind when there is no service.
const PLATES := {
	"food": [Color("#2E7D4F"), Color("#FFFFFF")], "ticket": [Color("#1F4E8C"), Color("#FFD60A")],
	"cafe": [Color("#7A4A2A"), Color("#FFF3DC")], "clothes": [Color("#8E3B6B"), Color("#FFFFFF")],
	"furniture": [Color("#6B5A3A"), Color("#FFFFFF")], "bike": [Color("#2B6E4E"), Color("#FFFFFF")],
	"gym": [Color("#2B2F36"), Color("#FF8A3D")], "library": [Color("#3A4F7A"), Color("#FFFFFF")],
	"sfi": [Color("#3A4F7A"), Color("#FFFFFF")], "class": [Color("#2F4F3F"), Color("#F4F4EE")],
	"home": [Color("#4F6C86"), Color("#FFFFFF")], "pavilion": [Color("#A4553C"), Color("#FFF2D5")],
	"shed": [Color("#6B4E2E"), Color("#FFF2D5")], "salon": [Color("#B0457A"), Color("#FFFFFF")],
	"testcenter": [Color("#3A4F7A"), Color("#FFFFFF")], "hospital": [Color("#C8102E"), Color("#FFFFFF")],
	"bakery": [Color("#8A5A2B"), Color("#FFF3DC")], "pharmacy": [Color("#1E7A5A"), Color("#FFFFFF")],
	"books": [Color("#6A3FA0"), Color("#FFFFFF")], "flowers": [Color("#2E6B2E"), Color("#FFFFFF")],
}

## The rooms whose walls and floors vary from one door to the next (0.9.36). Each takes a colour pair from
## the choices below by its seed.
const VARIED_ROOMS := ["food", "bakery", "pharmacy", "cafe", "shop", "clothes", "furniture", "salon", "flat"]
const WALL_CHOICES := [Color("#F2E6CF"), Color("#E8F0E4"), Color("#F5D9C2"), Color("#DCE8F0"), Color("#EDE3F0"),
	Color("#F4EFD9"), Color("#E4DCCB"), Color("#D8EBE6")]
## The sofas, rugs and wood of the city flats (0.9.36, see _flat).
const FLAT_SOFAS := [Color("#6B8EAD"), Color("#B5533C"), Color("#5F7A4E"), Color("#8C6A8F"), Color("#C9A36B"),
	Color("#3E5C76"), Color("#D08C60")]
const FLAT_RUGS := [Color("#C0392B"), Color("#2E86AB"), Color("#E9C46A"), Color("#7A9E7E"), Color("#D9B8A0"),
	Color("#4E6E8E")]
const FLAT_WOOD := [Color("#8B5A3C"), Color("#B68D5E"), Color("#D8C3A5"), Color("#5E4632")]
const FLOOR_CHOICES := [Color("#A67C52"), Color("#8C6A48"), Color("#C9A36B"), Color("#9A9A94"), Color("#B79F86"),
	Color("#D8D2C4"), Color("#7D6A55"), Color("#B38B5D")]

const SHOP_GOODS := ["#E63946", "#FFD166", "#4D9DE0", "#90BE6D", "#F4A261", "#C77DDB"]
const BOOKS := ["#B03A2E", "#2E6F9E", "#E0A030", "#3F7D4F", "#7A4A8C", "#C96F3B", "#3A4F7A", "#D9C7A3"]
## Places where you can work a shift (see "jobs" in data/sv/life.json).
const WORK_SERVICES := ["cafe", "food", "clothes", "library", "ticket", "gym", "sfi", "shed"]
## How each product looks on a shelf: colour, width, height.
const LOOK := {
	"mjolk": ["#FDFDFD", 0.2, 0.42], "yoghurt": ["#F6A6C1", 0.2, 0.22], "ost": ["#F2C230", 0.34, 0.2],
	"agg": ["#C9C2B2", 0.4, 0.14], "pasta": ["#9CCB6B", 0.3, 0.18], "brod": ["#B9793F", 0.5, 0.24],
	"smorgas": ["#EBD9A8", 0.32, 0.18], "vatten": ["#6EC1F0", 0.16, 0.44], "juice": ["#F59B23", 0.2, 0.4],
	"apple": ["#D8382E", 0.22, 0.22], "banan": ["#F4D53A", 0.4, 0.14],
	"ragbrod": ["#7A4A2B", 0.5, 0.2], "wienerbrod": ["#E8A658", 0.24, 0.14],
		"kosttillskott": ["#C98B3C", 0.12, 0.2], "hostmedicin": ["#B8442E", 0.1, 0.2], "varktabletter": ["#2F6FB5", 0.12, 0.18],
		"tandkram": ["#3F8FD2", 0.2, 0.05], "tandborste": ["#2EC4B6", 0.18, 0.03],
}
const CLOTHES_LOOK := {
	"tshirt_red": "#D0342C", "tshirt_blue": "#2E86DE", "tshirt_yellow": "#F2C230", "skjorta_vit": "#F7F7F2",
	"byxor_jeans": "#3B5B8C", "kepsen": "#2B2F36", "sneakers": "#E8E8E8",
	"troja_gra": "#8A8F98", "jacka_gron": "#2F7D4F",
}

## The size of the room being built (set by build, read by the helpers).
static var _w := 10.0
static var _d := 8.0


## Builds the room under `root`. Returns where the player starts ("spawn"),
## where the person who works here stands ("npc"), the way out ("exit"), the
## things you can use ("things"), the jobs of a shift ("jobs") and the room's
## "width" and "depth", all in room coordinates (the room's centre is the
## origin, the door is in the +z wall). `service` says what the place offers.
## `owned_furniture` lists what the owner has bought, and `owner` is true for
## your home. `products` are the things sold here (see Life.products_for).
static func build(root: Node3D, kind: String, sign_text: String, sign_en: String, seed_value: int,
		service: String = "none", owned_furniture: Array = [], owner: bool = false,
		products: Array = []) -> Dictionary:
	var size: Vector2 = SERVICE_SIZES.get(service, SIZES.get(kind, Vector2(10.0, 8.0)))
	_w = size.x
	_d = size.y
	var w: float = _w
	var d: float = _d
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var room: String = _room_of(kind, service)
	var walls := Color("#F2E6CF")
	var floor_c := Color("#A67C52")
	var ceil_c := Color("#F7F3EA")
	var windows: Array = [-1.0, 1.0]       # which side walls have a window
	match room:
		"food":
			walls = Color("#EEF6EC")
			floor_c = Color("#D8D2C4")
			windows = [1.0]
		"ticket":
			walls = Color("#E3EAF2")
			floor_c = Color("#9AA0A8")
			windows = [1.0]
		"cafe":
			walls = Color("#F5D9A8")
			floor_c = Color("#8E6A45")
			windows = [1.0]
		"sfi", "testcenter":
			walls = Color("#E9EEDF")
			floor_c = Color("#B8925F")
		"library":
			walls = Color("#EFE6D2")
			floor_c = Color("#8C6A48")
			windows = [1.0]
		"home", "flat":
			walls = Color("#D6E4EC")
			floor_c = Color("#C9A36B")
			windows = [1.0]
		"gym":
			walls = Color("#E4E9EE")
			floor_c = Color("#5B6572")
			windows = []
		"bike":
			walls = Color("#E8F1E4")
			floor_c = Color("#9A9A94")
		"pavilion":
			walls = Color("#FFF4DE")
			floor_c = Color("#D9A86C")
		"shed":
			walls = Color("#CDB58F")
			floor_c = Color("#8B6B4E")
		"salon":
			walls = Color("#F6E4EC")
			floor_c = Color("#CFC8C0")
			windows = [1.0]
		"hospital":
			# Not white: near-white walls under the ceiling lamp washed out the whole room (0.9.36)
			walls = Color("#B5CBC3")
			floor_c = Color("#647F7B")
			ceil_c = Color("#E3EBE8")
			windows = [1.0]
		"bakery":
			walls = Color("#F3E3C8")
			floor_c = Color("#B98A5E")
			windows = [1.0]
		"pharmacy":
			walls = Color("#E6F1EC")
			floor_c = Color("#C5CFCB")
			windows = [1.0]
		"clothes":
			walls = Color("#F3ECF2")
			floor_c = Color("#B79F86")
			windows = [1.0]
		"furniture":
			walls = Color("#EFEBE0")
			floor_c = Color("#A88A66")
			windows = [1.0]
		"books":
			walls = Color("#F3EBDD")
			floor_c = Color("#8F6E4E")
			windows = [1.0]
		"flowers":
			walls = Color("#EEF6EC")
			floor_c = Color("#C9B79C")
			windows = [-1.0, 1.0]
	# Each shop and flat takes its own colours from its seed, so no two look alike (0.9.36).
	# The owner's home keeps its own look.
	if VARIED_ROOMS.has(room) and not (room == "home" and owner):
		walls = WALL_CHOICES[rng.randi() % WALL_CHOICES.size()]
		floor_c = FLOOR_CHOICES[rng.randi() % FLOOR_CHOICES.size()]

	var g := Geo.new()
	# Floor, ceiling and walls (all solid)
	g.box(Vector3(0, -0.05, 0), Vector3(w, 0.1, d), floor_c, true)
	g.box(Vector3(0, H + 0.05, 0), Vector3(w, 0.1, d), ceil_c, true)
	g.box(Vector3(0, H * 0.5, -d * 0.5), Vector3(w, H, 0.2), walls, true)
	g.box(Vector3(-w * 0.5, H * 0.5, 0), Vector3(0.2, H, d), walls, true)
	g.box(Vector3(w * 0.5, H * 0.5, 0), Vector3(0.2, H, d), walls, true)
	var side_w: float = (w - DOOR_W) * 0.5
	g.box(Vector3(-(DOOR_W * 0.5 + side_w * 0.5), H * 0.5, d * 0.5), Vector3(side_w, H, 0.2), walls, true)
	g.box(Vector3(DOOR_W * 0.5 + side_w * 0.5, H * 0.5, d * 0.5), Vector3(side_w, H, 0.2), walls, true)
	g.box(Vector3(0, (DOOR_H + H) * 0.5, d * 0.5), Vector3(DOOR_W, H - DOOR_H, 0.2), walls, true)
	# The door frame, and a mat in front of it
	for s in [-1.0, 1.0]:
		var sf: float = s
		g.box(Vector3(sf * (DOOR_W * 0.5 + 0.05), DOOR_H * 0.5, d * 0.5 - 0.12), Vector3(0.1, DOOR_H, 0.08), Color("#6B4A2E"), true)
	g.box(Vector3(0, DOOR_H + 0.05, d * 0.5 - 0.12), Vector3(DOOR_W + 0.2, 0.1, 0.08), Color("#6B4A2E"))
	g.quad(Vector3(0, 0.012, d * 0.5 - 0.75), Vector3(0.7, 0, 0), Vector3(0, 0, 0.45), Vector3.UP, Color("#5A5F58"))
	# Windows with a frame and a sill
	for s in windows:
		var sw: float = s
		var wx: float = sw * (w * 0.5 - 0.11)
		g.quad(Vector3(wx, 1.9, 0.5), Vector3(0, 0, 1.6), Vector3(0, 0.8, 0), Vector3(-sw, 0, 0), Color("#BFE3F5"))
		g.box(Vector3(wx - sw * 0.02, 1.9, 0.5), Vector3(0.05, 1.7, 0.07), Color("#FAFAF5"))
		g.box(Vector3(wx - sw * 0.02, 1.9, 0.5), Vector3(0.05, 0.07, 3.3), Color("#FAFAF5"))
		g.box(Vector3(wx - sw * 0.08, 1.06, 0.5), Vector3(0.22, 0.06, 3.4), Color("#FAFAF5"))
	# A darker skirting along the walls, so the room has a base
	g.box(Vector3(0, 0.12, -d * 0.5 + 0.12), Vector3(w - 0.2, 0.24, 0.04), walls.darkened(0.25))
	for s in [-1.0, 1.0]:
		var sk: float = s
		g.box(Vector3(sk * (w * 0.5 - 0.12), 0.12, 0), Vector3(0.04, 0.24, d - 0.2), walls.darkened(0.25))

	var things: Array = []
	var jobs: Array = []
	var npc_spot := Vector3(0, 0, -2.6)
	match room:
		"food":
			npc_spot = _food_room(g, root, rng, things, jobs, products)
		"ticket":
			npc_spot = _ticket_hall(g, root, things, jobs, products)
		"cafe":
			npc_spot = _cafe(g, root, things, jobs, products)
		"sfi":
			npc_spot = _class(g, root, things, jobs)
		"library":
			npc_spot = _library(g, root, things, jobs)
		"testcenter":
			npc_spot = _test_room(g, root, things)
		"home":
			npc_spot = _home(g, root, things, owned_furniture)
		"flat":
			npc_spot = _flat(g, rng, w, d)
		"bakery":
			npc_spot = _bakery_room(g, root, things, jobs, products)
		"pharmacy":
			npc_spot = _pharmacy_room(g, root, things, products)
		"gym":
			npc_spot = _gym(g, root, things, jobs)
		"bike":
			npc_spot = _bikes(g, root, products)
		"pavilion":
			npc_spot = _pavilion(g, things)
		"shed":
			npc_spot = _shed(g, root, things, jobs)
		"salon":
			npc_spot = _salon(g, root, things)
		"hospital":
			npc_spot = _hospital_room(g, root, things)
		"clothes":
			npc_spot = _clothes(g, root, things, jobs, products)
		"furniture":
			npc_spot = _furniture(g, root, products)
		"books":
			npc_spot = _books(g, root, products)
		"flowers":
			npc_spot = _flowers(g, root, products)
		_:
			npc_spot = _plain_shop(g, rng)
	if WORK_SERVICES.has(service) and not jobs.is_empty():
		# The floor by the door: a place to sweep on a shift
		_thing(things, "dorr", "", Vector3(0, 0, d * 0.5 - 1.7), Vector3(0, 0, d * 0.5 - 1.7), "", "", 0.4, 1.1)
		_job(jobs, "Sopa golvet vid dörren.", "Sweep the floor by the door.", "dorr")

	# Ceiling lamps (glowing shades; the light itself is added below)
	for lx in [-w * 0.25, w * 0.25]:
		var lf: float = lx
		g.box(Vector3(lf, H - 0.1, 0), Vector3(0.9, 0.2, 0.9), Color("#FFF2B3"))
	g.attach(root, Mat.vertex_colored(false))

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, H - 0.6, 0)
	lamp.light_color = Color("#FFE9B0")
	lamp.light_energy = 1.4
	lamp.omni_range = maxf(w, d) * 0.9
	lamp.shadow_enabled = false
	root.add_child(lamp)

	_sign(root, kind, service, sign_text, sign_en, w, d)
	return {"spawn": Vector3(0, 0, d * 0.5 - float(SPAWN_IN_BY_SERVICE.get(service, SPAWN_IN))), "npc": npc_spot, "exit": Vector3(0, 0, d * 0.5 + 0.9),
		"things": things, "jobs": jobs, "width": w, "depth": d}


## Which room to build for a kind of building and what it offers.
static func _room_of(kind: String, service: String) -> String:
	# A bakery and a pharmacy have rooms of their own, though their service is the grocery's (or none) (0.9.36)
	if kind == "bakery" or kind == "pharmacy":
		return kind
	match service:
		"food", "ticket", "cafe", "library", "sfi", "testcenter", "gym", "salon", "clothes", "furniture", "bike", "shed", "hospital", "books", "flowers":
			return service
	match kind:
		"cafe":
			return "cafe"
		"class":
			return "sfi"
		"home":
			return "home" if service == "home" else "flat"
		"gym", "bike", "pavilion", "shed":
			return kind
	return "shop"


## Something in the room you can walk up to and use with E or a click.
##   id      what it is ("bed", "mjolk", "treadmill"): the jobs of a shift name it
##   action  what E does: "sleep", "fridge", "wardrobe", "exercise", "machine",
##           "take" (a product, into your basket), "classroom", "review", "test",
##           "character", "haircut" (the salon chair); "" for a thing that is only used on a shift
##   pos     the middle of the object, on the floor
##   stand   where you stand to use it (a free place next to it)
##   sv, en  the prompt: "Öppna kylskåpet" / "open the fridge"
##   top     how high the object is (the prompt floats above it)
##   radius  how big it is (for clicks, and for how close you have to be)
static func _thing(things: Array, id: String, action: String, pos: Vector3, stand: Vector3, sv: String, en: String,
		top: float = 1.2, radius: float = 0.8) -> Dictionary:
	var t: Dictionary = {"id": id, "action": action, "pos": pos, "stand": stand, "sv": sv, "en": en,
		"top": top, "radius": radius, "reach": radius + 1.5}
	things.append(t)
	return t


## One job of a shift: what the person says, what it means, and the thing to go to.
static func _job(jobs: Array, sv: String, en: String, target: String) -> void:
	jobs.append({"sv": sv, "en": en, "target": target})


## The name of the place, on a plate high on the back wall. The plate is as wide
## as the name needs, so the letters are never cut off.
static func _sign(root: Node3D, kind: String, service: String, text: String, text_en: String, w: float, d: float) -> void:
	# A bakery or pharmacy has its own plate colour, though its service is the grocery's (or none)
	var key: String = kind if (kind == "bakery" or kind == "pharmacy") else service
	var colours: Array = PLATES.get(key, PLATES.get(kind, [Color("#3A3A3A"), Color("#FFFFFF")]))
	var en: String = text_en
	var cut: int = en.find(" (")
	if cut > 0:
		en = en.left(cut)            # the explanation in brackets is for the hint outside
	var max_w: float = w - 2.0
	# 0.9.52: the size is measured with the sign font itself, not guessed per character
	var fs: int = _fit_size(text, 40, max_w - 0.5)
	var fs_en: int = maxi(int(fs * 0.6), 14)     # never so small that the English is unreadable (0.6 of the Swedish)
	if en != "":
		fs_en = _fit_size(en, fs_en, max_w - 0.5)
	var plate_w: float = clampf(maxf(_text_width(text, fs), _text_width(en, fs_en)) + 0.5, 2.6, max_w)
	var plate_h: float = 0.78 if en != "" else 0.56
	var y: float = H - 0.08 - plate_h * 0.5
	var z: float = -d * 0.5 + 0.12
	var g := Geo.new()
	g.box(Vector3(0, y, z), Vector3(plate_w + 0.1, plate_h + 0.1, 0.03), (colours[0] as Color).lightened(0.35))
	g.box(Vector3(0, y, z + 0.02), Vector3(plate_w, plate_h, 0.04), colours[0])
	g.attach(root, Mat.vertex_colored(false))
	# In front of the plate by a clear gap (0.03 m): text this close to a face flickered as the camera moved (0.9.52)
	_text(root, text, Vector3(0, y + (0.14 if en != "" else 0.0), z + 0.07), 0.0, fs, colours[1])
	if en != "":
		_text(root, en, Vector3(0, y - 0.2, z + 0.07), 0.0, fs_en, colours[1])


## The width in metres of the widest line of `text` at font size `size`, measured with the sign font.
static func _text_width(text: String, size: int) -> float:
	if text == "" or size <= 0:
		return 0.0
	var f: Font = load(SIGN_FONT)
	var widest: float = 0.0
	for line in text.split("\n"):
		widest = maxf(widest, f.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest * PX


## The largest font size, from `top` down to 16, at which `text` is no wider than `max_m` metres.
static func _fit_size(text: String, top: int, max_m: float) -> int:
	var size: int = top
	while size > 16 and _text_width(text, size) > max_m:
		size -= 2
	return size


# ------------------------------------------------------------------ helpers

## Flat text on a wall, a sign or a tag. `yaw` 0 faces the door (+z), PI/2
## faces +x, -PI/2 faces -x and PI faces the back wall.
static func _text(root: Node3D, text: String, pos: Vector3, yaw: float, font_size: int, col: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = load(SIGN_FONT)
	label.font_size = font_size
	label.pixel_size = PX
	label.outline_size = 0
	# Opaque in the depth prepass: transparent text on a sign was sorted differently frame to frame and flickered (0.9.52)
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	label.modulate = col
	label.position = pos
	label.rotation.y = yaw
	root.add_child(label)
	return label


## The way a surface with this yaw faces, and the direction along it.
static func _facing(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


static func _along(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


## A box placed relative to a point `o` that faces `yaw`: `along` to the side,
## `y` up, `out` towards the viewer. `size` is (along, height, depth).
static func _lbox(g: Geo, o: Vector3, yaw: float, along: float, y: float, out: float, size: Vector3, col: Color, solid: bool = false) -> void:
	var n: Vector3 = _facing(yaw)
	var t: Vector3 = _along(yaw)
	var c: Vector3 = o + t * along + n * out + Vector3(0, y, 0)
	var s := Vector3(absf(t.x) * size.x + absf(n.x) * size.z, size.y, absf(t.z) * size.x + absf(n.z) * size.z)
	g.box(c, s, col, solid)


## A flat coloured plate on a wall (a poster, a mirror, a tag), facing `yaw`.
static func _plate(g: Geo, pos: Vector3, yaw: float, wide: float, high: float, col: Color) -> void:
	g.quad(pos, _along(yaw) * (wide * 0.5), Vector3(0, high * 0.5, 0), _facing(yaw), col)


## Width of one character of the tag font, as a share of its size (a rough upper estimate for FreeSerifBold).
const TAG_CHAR := 0.56

## The largest font size (12 to 26) at which the longest name still fits in one bay of a shelf (0.9.48:
## the names used to run into their neighbours' tags).
static func _tag_font(longest: int, bay: float) -> int:
	var room: float = bay - 0.12
	var size: float = (room - 0.16) / (maxf(float(longest), 1.0) * TAG_CHAR * PX)
	return int(clampf(size, 16.0, 26.0))     # 16 at least: smaller prices were too small to read across a shop


## A price tag: a cream plate with the name and the price.
static func _tag(g: Geo, root: Node3D, name_sv: String, price: int, pos: Vector3, yaw: float, font_size: int = 26) -> void:
	# The price is the big line, the shopper's first read; the name is smaller under it (0.9.84)
	var price_size: int = int(round(float(font_size) * 1.2))
	var name_size: int = maxi(16, int(round(float(font_size) * 0.72)))
	var price_text: String = "%d kr" % price
	var wide: float = maxf(0.4, maxf(_text_width(name_sv, name_size), _text_width(price_text, price_size)) + 0.16)
	var ph: float = float(price_size) * PX * 1.15
	var nh: float = float(name_size) * PX * 1.15
	var high: float = ph + nh + 0.06
	_plate(g, pos, yaw, wide, high, Color("#FFFDF2"))
	_plate(g, pos - _facing(yaw) * 0.004, yaw, wide + 0.05, high + 0.05, Color("#2B2F36"))
	var price_y: float = high * 0.5 - 0.03 - ph * 0.5
	var name_y: float = -high * 0.5 + 0.03 + nh * 0.5
	_text(root, price_text, pos + Vector3(0, price_y, 0) + _facing(yaw) * 0.015, yaw, price_size, Color("#1B1B1B"))
	_text(root, name_sv, pos + Vector3(0, name_y, 0) + _facing(yaw) * 0.015, yaw, name_size, Color("#1B1B1B"))


## A coloured header board with a word and its meaning ("KYL · cooler").
static func _header(g: Geo, root: Node3D, sv: String, en: String, pos: Vector3, yaw: float, col: Color, wide: float = 0.0) -> void:
	var text: String = sv if en == "" else "%s  ·  %s" % [sv, en]
	# On a shelf or a counter the lettering shrinks to fit its width instead of the board growing past it (0.9.52)
	var size: int = _fit_size(text, 34, wide - 0.2) if wide > 0.0 else 34
	var need: float = _text_width(text, size) + 0.4
	_lbox(g, pos, yaw, 0.0, 0.0, -0.04, Vector3(maxf(need, wide), 0.36, 0.08), col)
	_text(root, text, pos + _facing(yaw) * 0.015, yaw, size, Color("#FFFFFF"))


## A shop counter across the room at depth `z`, `width` wide, centred on `x`.
static func _counter(g: Geo, z: float, width: float, x: float = 0.0) -> void:
	g.box(Vector3(x, 0.55, z), Vector3(width, 1.1, 0.9), Color("#8B5A3C"), true)
	g.box(Vector3(x, 1.14, z), Vector3(width + 0.2, 0.08, 1.05), Color("#C9A27E"))
	g.box(Vector3(x, 0.6, z + 0.46), Vector3(width, 0.16, 0.02), Color("#5A3E2B"))


## A cash register on a counter.
static func _till(g: Geo, pos: Vector3) -> void:
	g.box(pos + Vector3(0, 0.14, 0), Vector3(0.5, 0.28, 0.4), Color("#2B2F36"))
	g.box(pos + Vector3(0, 0.4, -0.12), Vector3(0.36, 0.26, 0.05), Color("#7FD1E8"))


## Colours for real-looking goods on the rear shelves (0.9.40): labels and packs, not plain squares.
const GOODS_COLOURS := ["#2E7D4F", "#A0522D", "#D9A441", "#2E86AB", "#C0392B", "#F2C230", "#7A4A8C",
	"#3F7D4F", "#E8A658", "#4D9DE0", "#E63946", "#F4F1E6", "#6B8E23", "#8B4513"]


## One real-looking item standing with its base on `base` (0.9.40): a bottle with a cap and a label
## (kind 0), a can with a coloured band (1), a carton with a label (2), a jar with a lid (3), or a
## folded bundle of clothes with a stripe (4). `c` is its main colour.
static func _goods_item(g: Geo, base: Vector3, kind: int, c: Color) -> void:
	var k: int = kind % 5
	if k == 0:
		g.box(base + Vector3(0, 0.12, 0), Vector3(0.09, 0.24, 0.09), c)
		g.box(base + Vector3(0, 0.27, 0), Vector3(0.05, 0.05, 0.05), c)
		g.box(base + Vector3(0, 0.32, 0), Vector3(0.045, 0.04, 0.045), Color("#2B2F36"))
		g.box(base + Vector3(0, 0.11, 0.046), Vector3(0.095, 0.1, 0.008), Color("#F4F1E6"))
	elif k == 1:
		g.box(base + Vector3(0, 0.07, 0), Vector3(0.08, 0.14, 0.08), Color("#B8C2CC"))
		g.box(base + Vector3(0, 0.1, 0), Vector3(0.084, 0.05, 0.084), c)
		g.box(base + Vector3(0, 0.146, 0), Vector3(0.07, 0.008, 0.07), Color("#8E99A4"))
	elif k == 2:
		g.box(base + Vector3(0, 0.11, 0), Vector3(0.16, 0.22, 0.1), c)
		g.box(base + Vector3(0, 0.13, 0.052), Vector3(0.1, 0.1, 0.006), Color("#FFFFFF"))
	elif k == 3:
		g.box(base + Vector3(0, 0.08, 0), Vector3(0.12, 0.15, 0.12), c)
		g.box(base + Vector3(0, 0.158, 0), Vector3(0.125, 0.03, 0.125), Color("#C9A227"))
	else:
		g.box(base + Vector3(0, 0.05, 0), Vector3(0.22, 0.1, 0.16), c)
		g.box(base + Vector3(0, 0.102, 0), Vector3(0.23, 0.02, 0.1), Color("#FFFFFF"))


## A row of real-looking goods along a shelf (0.9.40): `base` is the first item's spot on the shelf,
## `along` the way the shelf runs (a unit vector), `span` its length and `step` the spacing.
static func _goods_row(g: Geo, rng: RandomNumberGenerator, base: Vector3, along: Vector3, span: float, step: float) -> void:
	var n: int = maxi(1, int(span / step))
	for k in n:
		var p: Vector3 = base + along * (float(k) * step + step * 0.5)
		p += Vector3(-along.z, 0.0, along.x) * (float(rng.randi() % 25) - 12.0) * 0.001
		_goods_item(g, p, rng.randi() % 5, Color(String(GOODS_COLOURS[rng.randi() % GOODS_COLOURS.size()])))


## A plain shelf unit along the z axis, with goods on three shelves.
static func _gondola(g: Geo, rng: RandomNumberGenerator, x: float, z0: float, z1: float) -> void:
	var mid: float = (z0 + z1) * 0.5
	var length: float = z1 - z0
	g.box(Vector3(x, 1.1, mid), Vector3(0.8, 2.2, length), Color("#AEB7C2"), true)
	for y in [0.5, 1.1, 1.7]:
		var yf: float = y
		for s in [-1.0, 1.0]:
			var sf: float = s
			_goods_row(g, rng, Vector3(x + sf * 0.3, yf + 0.025, z0 + 0.1), Vector3(0, 0, 1), length - 0.2, 0.22)
		g.box(Vector3(x, yf, mid), Vector3(0.96, 0.05, length), Color("#7B8794"), true)
	g.box(Vector3(x, 2.24, mid), Vector3(0.96, 0.08, length), Color("#7B8794"), true)


## A bench with a back. `facing` is +1 when you sit looking at the door wall,
## -1 when you sit looking at the back wall.
static func _bench(g: Geo, x: float, z: float, facing: float = 1.0) -> void:
	g.box(Vector3(x, 0.45, z), Vector3(2.2, 0.08, 0.6), Color("#8B5A3C"), true)
	g.box(Vector3(x, 0.72, z - facing * 0.27), Vector3(2.2, 0.5, 0.06), Color("#8B5A3C"))
	for sx in [-0.95, 0.95]:
		var sf: float = sx
		g.box(Vector3(x + sf, 0.22, z), Vector3(0.08, 0.44, 0.5), Color("#4A3426"))


## A plant in a pot.
static func _plant(g: Geo, x: float, z: float, s: float = 1.0) -> void:
	g.box(Vector3(x, 0.25 * s, z), Vector3(0.5 * s, 0.5 * s, 0.5 * s), Color("#B5673D"), true)
	g.box(Vector3(x, 0.85 * s, z), Vector3(0.7 * s, 0.7 * s, 0.7 * s), Color("#3F8A3A"), true)
	g.box(Vector3(x, 1.3 * s, z), Vector3(0.4 * s, 0.4 * s, 0.4 * s), Color("#4FA046"))


## A waste bin.
static func _bin(g: Geo, x: float, z: float) -> void:
	g.box(Vector3(x, 0.38, z), Vector3(0.46, 0.76, 0.46), Color("#3F6B4F"), true)
	g.box(Vector3(x, 0.78, z), Vector3(0.52, 0.06, 0.52), Color("#2B4A37"))


## A table with a top and one leg, and chairs to its left and right.
static func _table(g: Geo, x: float, z: float, top: Color, chairs: bool = true) -> void:
	g.box(Vector3(x, 0.75, z), Vector3(1.2, 0.08, 1.2), top, true)
	g.box(Vector3(x, 0.36, z), Vector3(0.14, 0.72, 0.14), Color("#5A3E2B"), true)
	g.box(Vector3(x, 0.03, z), Vector3(0.6, 0.06, 0.6), Color("#5A3E2B"))
	if not chairs:
		return
	for s in [-1.0, 1.0]:
		var sf: float = s
		_chair(g, x + sf * 0.95, z, sf)


## A chair. `back` is +1 when its back is on the +x side, -1 on the -x side.
static func _chair(g: Geo, x: float, z: float, back: float) -> void:
	g.box(Vector3(x, 0.45, z), Vector3(0.48, 0.07, 0.48), Color("#B5673D"), true)
	g.box(Vector3(x + back * 0.21, 0.82, z), Vector3(0.06, 0.7, 0.48), Color("#B5673D"))
	for lx in [-0.19, 0.19]:
		for lz in [-0.19, 0.19]:
			var lxf: float = lx
			var lzf: float = lz
			g.box(Vector3(x + lxf, 0.21, z + lzf), Vector3(0.05, 0.42, 0.05), Color("#6B4A2E"))


## A checkered floor: every other tile gets the colour `b`.
static func _tiles(g: Geo, b: Color, step: float) -> void:
	var nx: int = int(ceil(_w / step))
	var nz: int = int(ceil(_d / step))
	for i in nx:
		for j in nz:
			if (i + j) % 2 == 0:
				continue
			var x0: float = -_w * 0.5 + float(i) * step
			var z0: float = -_d * 0.5 + float(j) * step
			var x1: float = minf(x0 + step, _w * 0.5 - 0.1)
			var z1: float = minf(z0 + step, _d * 0.5 - 0.1)
			x0 = maxf(x0, -_w * 0.5 + 0.1)
			z0 = maxf(z0, -_d * 0.5 + 0.1)
			if x1 <= x0 or z1 <= z0:
				continue
			g.quad(Vector3((x0 + x1) * 0.5, 0.006, (z0 + z1) * 0.5), Vector3((x1 - x0) * 0.5, 0, 0), Vector3(0, 0, (z1 - z0) * 0.5), Vector3.UP, b)


## A row of one product on a shelf, `wide` metres along the shelf.
static func _stock(g: Geo, id: String, o: Vector3, yaw: float, along: float, y: float, out: float, wide: float) -> void:
	var look: Array = LOOK.get(id, ["#C9C2B2", 0.24, 0.26])
	var col := Color(String(look[0]))
	var iw: float = float(look[1])
	var ih: float = float(look[2])
	var n: int = maxi(1, int((wide - 0.1) / (iw + 0.06)))
	var step: float = iw + 0.06
	for k in n:
		var a: float = along + (float(k) - float(n - 1) * 0.5) * step
		var base: Vector3 = o + _along(yaw) * a + _facing(yaw) * out + Vector3(0.0, y, 0.0)
		Goods.item(g, id, base, _along(yaw), _facing(yaw), iw, ih, col)


## A shelf unit with products you can take, against a wall or free in the room.
## `o` is the middle of its front edge on the floor and `yaw` the way it faces.
## Every product gets its goods on two shelves, a price tag and a "thing".
static func _shelf_unit(g: Geo, root: Node3D, things: Array, o: Vector3, yaw: float, length: float, title: String, title_en: String,
		colour: Color, body: Color, products: Array) -> void:
	var n: Vector3 = _facing(yaw)
	var t: Vector3 = _along(yaw)
	_lbox(g, o, yaw, 0.0, 0.45, -0.45, Vector3(length, 0.9, 0.9), body, true)
	_lbox(g, o, yaw, 0.0, 1.25, -0.84, Vector3(length, 2.5, 0.12), body.darkened(0.12), true)
	_lbox(g, o, yaw, 0.0, 1.62, -0.03, Vector3(length, 0.46, 0.06), Color("#DDE2E6"))
	_lbox(g, o, yaw, 0.0, 1.88, -0.42, Vector3(length, 0.06, 0.82), Color("#9AA4AE"))
	_lbox(g, o, yaw, 0.0, 2.34, -0.42, Vector3(length, 0.34, 0.9), colour)
	_text(root, title if title_en == "" else "%s  ·  %s" % [title, title_en], o + Vector3(0, 2.34, 0) + n * 0.045, yaw, 34, Color("#FFFFFF"))
	for s in [-1.0, 1.0]:
		var sf: float = s
		_lbox(g, o, yaw, sf * (length * 0.5 - 0.03), 1.25, -0.45, Vector3(0.06, 2.5, 0.9), body.darkened(0.2), true)
	var count: int = products.size()
	if count == 0:
		return
	var bay: float = length / float(count)
	var longest: int = 0
	for p in products:
		var pd: Dictionary = p
		var name_len: int = String(pd.get("name", "")).length()
		if name_len > longest:
			longest = name_len
	var tag_size: int = _tag_font(longest, bay)
	for i in count:
		var p: Dictionary = products[i]
		var a: float = (float(i) - float(count - 1) * 0.5) * bay
		var id: String = String(p.get("id", ""))
		_stock(g, id, o, yaw, a, 0.9, -0.3, bay - 0.25)
		_stock(g, id, o, yaw, a, 0.9, -0.62, bay - 0.25)
		_stock(g, id, o, yaw, a, 1.91, -0.3, bay - 0.25)
		if i > 0:
			_lbox(g, o, yaw, a - bay * 0.5, 1.25, -0.45, Vector3(0.04, 2.5, 0.88), body.darkened(0.2), true)
		_tag(g, root, String(p.get("name", "")), int(p.get("price", 0)), o + t * a + Vector3(0, 1.62, 0) + n * 0.005, yaw, tag_size)
		var thing: Dictionary = _thing(things, id, "take", o + t * a, o + t * a + n * 1.0,
			"Ta " + String(p.get("say", p.get("name", ""))), "take: %s · %d kr" % [String(p.get("name_en", "")), int(p.get("price", 0))], 2.2, 0.7)
		thing["product"] = p


static func _only(products: Array, cat: String, section: String = "", kiosk: bool = false) -> Array:
	var out: Array = []
	for p in products:
		var prod: Dictionary = p
		if String(prod.get("cat", "")) != cat:
			continue
		if section != "" and String(prod.get("section", "")) != section:
			continue
		out.append(prod)
	if kiosk and out.size() > 4:
		out.resize(4)
	return out


# -------------------------------------------------------------------- rooms

## The grocery store. The cooler is along the back wall, the bread shelf on the
## left, the drinks in the middle and the fruit to the right of the door (the
## people say the same when you ask where something is). The till is on the
## left by the door. Returns where the cashier stands.
static func _food_room(g: Geo, root: Node3D, rng: RandomNumberGenerator, things: Array, jobs: Array, products: Array) -> Vector3:
	_tiles(g, Color("#C4CBBF"), 2.0)
	_shelf_unit(g, root, things, Vector3(0, 0, -5.0), 0.0, 12.4, "KYL", "cooler", Color("#2E6FB0"), Color("#EEF3F6"), _only(products, "food", "kyl"))
	_shelf_unit(g, root, things, Vector3(-7.0, 0, -1.6), PI * 0.5, 4.0, "BRÖD", "bread", Color("#A8632C"), Color("#C9A27E"), _only(products, "food", "brod"))
	_shelf_unit(g, root, things, Vector3(0, 0, -0.8), 0.0, 4.4, "DRYCK", "drinks", Color("#2E7D4F"), Color("#D5DBE0"), _only(products, "food", "dryck"))
	# Fruit crates to the right of the door, with a sign on the wall above them
	var fruit: Array = _only(products, "food", "frukt")
	_header(g, root, "FRUKT", "fruit", Vector3(5.6, 2.2, 5.86), PI, Color("#C0562B"), 3.0)
	for i in fruit.size():
		var p: Dictionary = fruit[i]
		var fx: float = 4.7 + float(i) * 1.8
		var id: String = String(p.get("id", ""))
		g.box(Vector3(fx, 0.4, 5.25), Vector3(1.5, 0.8, 1.1), Color("#9C7A54"), true)
		g.box(Vector3(fx, 0.84, 5.25), Vector3(1.6, 0.08, 1.2), Color("#7A5C3C"))
		# wooden slats across the front, so the crate reads as a crate and not a block (0.9.60)
		for sy in [0.18, 0.4, 0.62]:
			g.box(Vector3(fx, sy, 5.8), Vector3(1.52, 0.06, 0.02), Color("#7A5C3C"))
		for row in 3:
			_stock(g, id, Vector3(fx, 0, 5.25), 0.0, 0.0, 0.88, -0.36 + float(row) * 0.36, 1.4)
		_tag(g, root, String(p.get("name", "")), int(p.get("price", 0)), Vector3(fx, 1.5, 5.86), PI)
		var thing: Dictionary = _thing(things, id, "take", Vector3(fx, 0, 5.0), Vector3(fx, 0, 3.9),
			"Ta " + String(p.get("say", "")), "take: %s · %d kr" % [String(p.get("name_en", "")), int(p.get("price", 0))], 1.6, 0.8)
		thing["product"] = p
	# More goods on the right, so the store looks full
	_gondola(g, rng, 4.6, -3.4, 0.6)
	# The till on the left by the door: a counter with a belt and a cash register
	g.box(Vector3(-4.6, 0.5, 3.6), Vector3(0.9, 1.0, 2.6), Color("#5E6B78"), true)
	g.box(Vector3(-4.6, 1.02, 3.3), Vector3(0.7, 0.04, 1.8), Color("#1E2226"))
	_till(g, Vector3(-4.6, 1.0, 4.5))
	_header(g, root, "KASSA", "till", Vector3(-4.1, 2.4, 3.6), PI * 0.5, Color("#2E7D4F"), 2.2)
	g.box(Vector3(-4.14, 2.9, 3.6), Vector3(0.04, 0.7, 0.04), Color("#8C8C8C"))
	# Shopping baskets by the door
	for k in 3:
		g.box(Vector3(-1.7, 0.14 + float(k) * 0.2, 5.4), Vector3(0.6, 0.18, 0.44), Color("#D0342C"))
	_thing(things, "kassa", "", Vector3(-4.6, 0, 3.6), Vector3(-3.5, 0, 3.6), "", "", 1.1, 1.0)
	_job(jobs, "Fyll på mjölken.", "Restock the milk.", "mjolk")
	_job(jobs, "Fyll på osten.", "Restock the cheese.", "ost")
	_job(jobs, "Fyll på brödet.", "Restock the bread.", "brod")
	_job(jobs, "Ställ vattnet på hyllan.", "Put the water on the shelf.", "vatten")
	_job(jobs, "Fyll på äpplena.", "Restock the apples.", "apple")
	_job(jobs, "Torka av kassan.", "Wipe the till.", "kassa")
	return Vector3(-5.9, 0, 3.6)


## The café: a bar with an espresso machine and a pastry case, a chalkboard
## menu, a sink behind the bar and three tables (by the window, in the middle
## and by the door). Returns where the owner stands.
static func _cafe(g: Geo, root: Node3D, things: Array, jobs: Array, products: Array) -> Vector3:
	_counter(g, -2.4, 6.0, 0.0)
	# Espresso machine and pastry case on the bar
	g.box(Vector3(-1.6, 1.46, -2.5), Vector3(1.0, 0.56, 0.6), Color("#C0C6CC"))
	g.box(Vector3(-1.6, 1.78, -2.5), Vector3(1.04, 0.08, 0.64), Color("#B5322A"))
	for k in 2:
		g.box(Vector3(-1.8 + float(k) * 0.4, 1.24, -2.14), Vector3(0.1, 0.12, 0.1), Color("#FFFFFF"))
	g.box(Vector3(1.9, 1.42, -2.4), Vector3(1.8, 0.5, 0.7), Color("#DDF3FA"))
	for k in 4:
		g.box(Vector3(1.2 + float(k) * 0.46, 1.3, -2.3), Vector3(0.3, 0.14, 0.3), Color("#C27C3C"))
		g.box(Vector3(1.2 + float(k) * 0.46, 1.38, -2.3), Vector3(0.16, 0.05, 0.16), Color("#F5E6C8"))
	_till(g, Vector3(0.2, 1.18, -2.5))
	# Shelves with cups on the back wall, and a sink in the back left corner
	for y in [1.4, 1.95]:
		var yf: float = y
		g.box(Vector3(0.6, yf, -4.75), Vector3(5.0, 0.06, 0.3), Color("#8B5A3C"))
		for k in 9:
			g.box(Vector3(-1.6 + float(k) * 0.55, yf + 0.12, -4.75), Vector3(0.16, 0.18, 0.16), Color("#FFFFFF") if k % 2 == 0 else Color("#E58FA0"))
	g.box(Vector3(-4.6, 0.45, -4.45), Vector3(2.2, 0.9, 0.7), Color("#C9CED3"), true)
	g.box(Vector3(-4.6, 0.92, -4.4), Vector3(1.0, 0.04, 0.46), Color("#5E6B78"))
	g.box(Vector3(-4.6, 1.1, -4.72), Vector3(0.06, 0.36, 0.06), Color("#8C8C8C"))
	g.box(Vector3(-4.6, 1.26, -4.6), Vector3(0.06, 0.05, 0.26), Color("#8C8C8C"))
	for k in 3:
		g.box(Vector3(-5.4 + float(k) * 0.2, 0.98, -4.4), Vector3(0.14, 0.12, 0.14), Color("#FFFFFF"))
	# The chalkboard menu on the left wall, with a bench under it
	_plate(g, Vector3(-6.38, 1.95, -0.6), PI * 0.5, 3.4, 1.9, Color("#6B4A2E"))
	_plate(g, Vector3(-6.37, 1.95, -0.6), PI * 0.5, 3.2, 1.7, Color("#2E3B35"))
	var menu: PackedStringArray = PackedStringArray(["MENY"])
	for p in _only(products, "cafe"):
		var prod: Dictionary = p
		var nm: String = String(prod.get("name", ""))
		var short: int = nm.find(" (")
		if short > 0:
			nm = nm.left(short)
		menu.append("%s  %d kr" % [nm, int(prod.get("price", 0))])
	var board := "\n".join(menu)
	_text(root, board, Vector3(-6.35, 1.95, -0.6), PI * 0.5, _fit_size(board, 34, 2.9), Color("#F4F1E6"))
	g.box(Vector3(-6.0, 0.25, -0.6), Vector3(0.8, 0.5, 3.2), Color("#7A4A2A"), true)
	g.box(Vector3(-6.0, 0.54, -0.6), Vector3(0.8, 0.1, 3.2), Color("#C96F5A"))
	# Three tables, a big plant and lamps over the bar
	_table(g, 5.0, -0.2, Color("#F5EBDD"))
	_table(g, 2.0, 1.6, Color("#F5EBDD"))
	_table(g, -2.6, 3.4, Color("#F5EBDD"))
	_plant(g, 5.7, -4.2, 1.2)
	for x in [-2.0, 0.0, 2.0]:
		var xf: float = x
		g.box(Vector3(xf, H - 0.5, -2.4), Vector3(0.03, 0.8, 0.03), Color("#3A3A3A"))
		g.box(Vector3(xf, H - 0.95, -2.4), Vector3(0.36, 0.26, 0.36), Color("#E9B44C"))
	_thing(things, "disk", "", Vector3(-4.6, 0, -4.45), Vector3(-4.6, 0, -3.5), "", "", 1.2, 1.0)
	_thing(things, "bord_fonster", "", Vector3(5.0, 0, -0.2), Vector3(5.0, 0, 1.0), "", "", 0.9, 1.0)
	_thing(things, "bord_mitten", "", Vector3(2.0, 0, 1.6), Vector3(2.0, 0, 2.8), "", "", 0.9, 1.0)
	_thing(things, "bord_dorr", "", Vector3(-2.6, 0, 3.4), Vector3(-2.6, 0, 2.2), "", "", 0.9, 1.0)
	_thing(things, "blomma", "", Vector3(5.7, 0, -4.2), Vector3(4.9, 0, -3.4), "", "", 1.7, 0.7)
	_thing(things, "bullar", "", Vector3(1.9, 0, -2.2), Vector3(1.9, 0, -1.3), "", "", 1.7, 0.9)
	_thing(things, "kaffemaskin", "", Vector3(-1.6, 0, -2.2), Vector3(-1.6, 0, -1.3), "", "", 1.9, 0.6)
	_job(jobs, "Diska kopparna.", "Wash the cups.", "disk")
	_job(jobs, "Torka av bordet vid fönstret.", "Wipe the table by the window.", "bord_fonster")
	_job(jobs, "Torka av bordet i mitten.", "Wipe the table in the middle.", "bord_mitten")
	_job(jobs, "Torka av bordet vid dörren.", "Wipe the table by the door.", "bord_dorr")
	_job(jobs, "Vattna blomman.", "Water the plant.", "blomma")
	_job(jobs, "Fyll på kanelbullarna.", "Put out more cinnamon buns.", "bullar")
	_job(jobs, "Gör rent kaffemaskinen.", "Clean the coffee machine.", "kaffemaskin")
	return Vector3(0, 0, -3.5)


## The station hall: the departure board, the ticket counter with the clerk,
## two ticket machines, a kiosk and benches. Returns where the clerk stands.
static func _ticket_hall(g: Geo, root: Node3D, things: Array, jobs: Array, products: Array) -> Vector3:
	var back: float = -_d * 0.5
	_tiles(g, Color("#8A9098"), 2.0)
	# Departure board (dark panel with bright text) and a clock
	g.box(Vector3(0, 1.75, back + 0.12), Vector3(7.4, 1.5, 0.08), Color("#101418"))
	var departures := "AVGÅNGAR  ·  DEPARTURES\nUppsala C        12.05     Spår 1\nStockholm C    12.12     Spår 2\nEnköping        12.20     Spår 1"
	_text(root, departures, Vector3(0, 1.75, back + 0.18), 0.0, _fit_size(departures, 40, 7.0), Color("#FFB000"))
	_plate(g, Vector3(5.2, 1.9, back + 0.12), 0.0, 0.9, 0.9, Color("#FAFAF5"))
	_plate(g, Vector3(5.2, 2.05, back + 0.13), 0.0, 0.05, 0.34, Color("#1B1B1B"))
	_plate(g, Vector3(5.32, 1.9, back + 0.13), 0.0, 0.26, 0.05, Color("#1B1B1B"))
	# The ticket counter with the clerk behind it
	_counter(g, -1.2, 4.6, -2.0)
	_till(g, Vector3(-3.4, 1.18, -1.3))
	_header(g, root, "BILJETTER", "tickets", Vector3(-2.0, 2.45, -0.75), 0.0, Color("#1F4E8C"), 3.2)
	for sx in [-3.5, -0.5]:
		var sf: float = sx
		g.box(Vector3(sf, 2.95, -0.79), Vector3(0.04, 0.7, 0.04), Color("#8C8C8C"))
	# Two ticket machines on the right wall
	for z in [-3.0, -1.0]:
		var zf: float = z
		g.box(Vector3(_w * 0.5 - 0.6, 1.0, zf), Vector3(0.9, 2.0, 0.9), Color("#F2C200"), true)
		_plate(g, Vector3(_w * 0.5 - 1.06, 1.35, zf), -PI * 0.5, 0.6, 0.5, Color("#7FD1E8"))
		_plate(g, Vector3(_w * 0.5 - 1.06, 0.85, zf), -PI * 0.5, 0.5, 0.12, Color("#1B1B1B"))
		_text(root, "BILJETTER", Vector3(_w * 0.5 - 1.07, 1.8, zf), -PI * 0.5, 26, Color("#1B1B1B"))
		_thing(things, "automat", "machine", Vector3(_w * 0.5 - 0.6, 0, zf), Vector3(_w * 0.5 - 2.0, 0, zf),
			"Köp biljett i automaten", "buy a ticket at the machine", 2.1, 0.7)
	# The kiosk on the left wall
	_shelf_unit(g, root, things, Vector3(-_w * 0.5 + 1.0, 0, -3.0), PI * 0.5, 4.4, "KIOSK", "", Color("#C0392B"), Color("#D5DBE0"), _only(products, "food", "", true))
	# Benches on both sides of the door, a waste bin and a route map
	_bench(g, -5.0, 6.3, -1.0)
	_bench(g, 5.0, 6.3, -1.0)
	_bin(g, 2.2, 6.4)
	_plate(g, Vector3(_w * 0.5 - 0.11, 1.8, 3.4), -PI * 0.5, 2.0, 1.3, Color("#FAFAF5"))
	_plate(g, Vector3(_w * 0.5 - 0.12, 1.8, 3.4), -PI * 0.5, 1.7, 0.06, Color("#1F4E8C"))
	_plate(g, Vector3(_w * 0.5 - 0.12, 2.05, 3.0), -PI * 0.5, 0.06, 0.5, Color("#C0392B"))
	_text(root, "Linjekarta", Vector3(_w * 0.5 - 0.13, 2.28, 3.4), -PI * 0.5, 24, Color("#1B1B1B"))
	_thing(things, "bank", "", Vector3(-5.0, 0, 6.3), Vector3(-5.0, 0, 5.3), "", "", 1.0, 1.2)
	_thing(things, "bank", "", Vector3(5.0, 0, 6.3), Vector3(5.0, 0, 5.3), "", "", 1.0, 1.2)
	_thing(things, "papperskorg", "", Vector3(2.2, 0, 6.4), Vector3(2.2, 0, 5.5), "", "", 1.0, 0.6)
	_job(jobs, "Torka av bänkarna.", "Wipe the benches.", "bank")
	_job(jobs, "Töm papperskorgen.", "Empty the waste bin.", "papperskorg")
	_job(jobs, "Torka av biljettautomaten.", "Wipe the ticket machine.", "automat")
	_job(jobs, "Fyll på vatten i kiosken.", "Restock the water in the kiosk.", "vatten")
	return Vector3(-2.0, 0, -2.4)


## The SFI classroom: desks, the teacher's desk, a blackboard with today's
## phrases, a bookshelf and posters. Returns where the teacher stands.
static func _class(g: Geo, root: Node3D, things: Array, jobs: Array) -> Vector3:
	var back: float = -_d * 0.5
	for row in 2:
		for x in [-3.6, -1.8, 1.8, 3.6]:
			var xf: float = x
			var z: float = 0.4 + float(row) * 1.7
			g.box(Vector3(xf, 0.75, z), Vector3(1.2, 0.06, 0.7), Color("#D9B48F"), true)
			for lx in [-0.5, 0.5]:
				var lf: float = lx
				g.box(Vector3(xf + lf, 0.37, z), Vector3(0.06, 0.72, 0.6), Color("#4A4A4A"))
			g.box(Vector3(xf, 0.45, z + 0.62), Vector3(0.44, 0.06, 0.44), Color("#4D7EA8"))
			g.box(Vector3(xf, 0.75, z + 0.82), Vector3(0.44, 0.6, 0.05), Color("#4D7EA8"))
	# Teacher's desk and the blackboard
	g.box(Vector3(0, 0.75, -2.4), Vector3(2.4, 0.08, 0.9), Color("#8B5A3C"), true)
	g.box(Vector3(0, 0.36, -2.4), Vector3(2.2, 0.72, 0.06), Color("#6B4A2E"))
	g.box(Vector3(0.7, 0.86, -2.4), Vector3(0.3, 0.14, 0.24), Color("#C0392B"))
	_plate(g, Vector3(0, 1.72, back + 0.11), 0.0, 5.4, 1.5, Color("#8B5A3C"))
	_plate(g, Vector3(0, 1.72, back + 0.12), 0.0, 5.2, 1.3, Color("#2F4F3F"))
	_text(root, "Hej!  Jag heter …\nVad heter du?\nJag kommer från …", Vector3(0, 1.72, back + 0.14), 0.0, 40, Color("#F4F4EE"))
	g.box(Vector3(0, 1.03, back + 0.16), Vector3(5.2, 0.05, 0.1), Color("#8B5A3C"))
	# Bookshelf on the right, posters on the left, a clock and a waste bin
	g.box(Vector3(5.6, 1.0, -2.4), Vector3(0.5, 2.0, 2.2), Color("#A67C52"), true)
	for k in 3:
		for b in 6:
			g.box(Vector3(5.33, 0.5 + float(k) * 0.62, -3.2 + float(b) * 0.32), Vector3(0.1, 0.4, 0.24), Color(String(BOOKS[(k * 3 + b) % BOOKS.size()])))
	_plate(g, Vector3(-5.88, 1.9, -2.6), PI * 0.5, 1.2, 1.5, Color("#2E6FB0"))
	_plate(g, Vector3(-5.87, 1.9, -2.6), PI * 0.5, 0.22, 1.5, Color("#F2C230"))
	_plate(g, Vector3(-5.87, 1.95, -2.6), PI * 0.5, 1.2, 0.22, Color("#F2C230"))
	_text(root, "Å  Ä  Ö", Vector3(-5.87, 2.75, 3.0), PI * 0.5, 40, Color("#2F4F3F"))
	_plate(g, Vector3(4.2, 2.3, back + 0.12), 0.0, 0.7, 0.7, Color("#FAFAF5"))
	_plate(g, Vector3(4.2, 2.42, back + 0.13), 0.0, 0.04, 0.26, Color("#1B1B1B"))
	_bin(g, -5.3, 3.8)
	_thing(things, "bank1", "classroom", Vector3(-1.8, 0, 0.6), Vector3(-0.8, 0, 1.0), "Sätt dig och öva", "sit down and practise in a lesson", 1.0, 0.8)
	_thing(things, "tavla", "", Vector3(2.0, 0, back + 0.2), Vector3(2.0, 0, -3.3), "", "", 2.4, 1.2)
	_thing(things, "papperskorg", "", Vector3(-5.3, 0, 3.8), Vector3(-4.4, 0, 3.4), "", "", 1.0, 0.6)
	_thing(things, "bokhylla", "", Vector3(5.6, 0, -2.4), Vector3(4.5, 0, -2.4), "", "", 2.1, 1.0)
	_thing(things, "fonster", "", Vector3(5.9, 0, 0.5), Vector3(4.9, 0, -0.5), "", "", 2.3, 0.9)
	_job(jobs, "Torka av tavlan.", "Wipe the blackboard.", "tavla")
	_job(jobs, "Töm papperskorgen.", "Empty the waste bin.", "papperskorg")
	_job(jobs, "Ställ böckerna på hyllan.", "Put the books on the shelf.", "bokhylla")
	_job(jobs, "Öppna fönstret.", "Open the window.", "fonster")
	return Vector3(-2.4, 0, -3.2)


## A wall bookcase facing `yaw`, `length` wide, full of books.
static func _bookcase(g: Geo, root: Node3D, o: Vector3, yaw: float, length: float, title: String, title_en: String) -> void:
	_lbox(g, o, yaw, 0.0, 1.03, -0.25, Vector3(length, 2.06, 0.5), Color("#8B5A3C"), true)
	var n: int = int((length - 0.2) / 0.16)
	for k in 4:
		for b in n:
			var hgt: float = 0.3 + float((b * 7 + k * 3) % 4) * 0.03
			_lbox(g, o, yaw, -length * 0.5 + 0.18 + float(b) * 0.16, 0.14 + float(k) * 0.5 + hgt * 0.5, 0.0,
				Vector3(0.13, hgt, 0.06), Color(String(BOOKS[(b + k * 3) % BOOKS.size()])))
		_lbox(g, o, yaw, 0.0, 0.1 + float(k) * 0.5, 0.0, Vector3(length, 0.04, 0.08), Color("#6B4A2E"))
	if title != "":
		_header(g, root, title, title_en, o + Vector3(0, 2.24, 0), yaw, Color("#3A4F7A"), length)


## The library: bookcases with their sections, a reading table where you can
## review your words, a newspaper rack and the librarian's desk.
static func _library(g: Geo, root: Node3D, things: Array, jobs: Array) -> Vector3:
	var back: float = -_d * 0.5
	_bookcase(g, root, Vector3(-3.6, 0, back + 0.6), 0.0, 3.0, "ROMANER", "novels")
	_bookcase(g, root, Vector3(0.0, 0, back + 0.6), 0.0, 3.0, "FAKTA", "non-fiction")
	_bookcase(g, root, Vector3(3.6, 0, back + 0.6), 0.0, 3.0, "BARNBÖCKER", "children's books")
	_bookcase(g, root, Vector3(-_w * 0.5 + 0.6, 0, -0.6), PI * 0.5, 3.4, "SPRÅK", "languages")
	# The reading table with a green lamp and four chairs
	g.box(Vector3(-1.6, 0.75, 1.5), Vector3(2.6, 0.08, 1.2), Color("#A67C52"), true)
	for lx in [-1.15, 1.15]:
		var lf: float = lx
		g.box(Vector3(-1.6 + lf, 0.36, 1.5), Vector3(0.1, 0.72, 1.0), Color("#6B4A2E"))
	g.box(Vector3(-1.6, 0.86, 1.5), Vector3(0.1, 0.16, 0.1), Color("#C9A227"))
	g.box(Vector3(-1.6, 1.0, 1.5), Vector3(0.5, 0.12, 0.24), Color("#2F7D4F"))
	g.box(Vector3(-2.3, 0.81, 1.4), Vector3(0.36, 0.04, 0.26), Color("#B03A2E"))
	g.box(Vector3(-0.9, 0.81, 1.6), Vector3(0.36, 0.04, 0.26), Color("#2E6F9E"))
	for x in [-2.2, -1.0]:
		var xf: float = x
		g.box(Vector3(xf, 0.45, 2.45), Vector3(0.46, 0.07, 0.46), Color("#7A4A2A"))
		g.box(Vector3(xf, 0.8, 2.66), Vector3(0.46, 0.64, 0.05), Color("#7A4A2A"))
		g.box(Vector3(xf, 0.45, 0.55), Vector3(0.46, 0.07, 0.46), Color("#7A4A2A"))
		g.box(Vector3(xf, 0.8, 0.34), Vector3(0.46, 0.64, 0.05), Color("#7A4A2A"))
	# Newspapers on the right wall, the desk by the door, a plant and a bin
	g.box(Vector3(_w * 0.5 - 0.35, 0.9, -2.3), Vector3(0.4, 1.8, 2.0), Color("#C9A27E"), true)
	for k in 4:
		for b in 3:
			g.box(Vector3(_w * 0.5 - 0.58, 0.4 + float(k) * 0.42, -2.9 + float(b) * 0.6), Vector3(0.05, 0.3, 0.44), Color("#F4F1E6") if (k + b) % 2 == 0 else Color("#DCD6C4"))
	_header(g, root, "TIDNINGAR", "newspapers", Vector3(_w * 0.5 - 0.56, 2.0, -2.3), -PI * 0.5, Color("#3A4F7A"), 2.0)
	g.box(Vector3(3.6, 0.55, 2.2), Vector3(2.2, 1.1, 0.8), Color("#8B5A3C"), true)
	g.box(Vector3(3.6, 1.14, 2.2), Vector3(2.4, 0.08, 0.95), Color("#C9A27E"))
	_text(root, "LÅN  ·  loans", Vector3(3.6, 0.7, 1.79), PI, 30, Color("#FFF3DC"))
	_plant(g, -5.2, 3.6)
	_bin(g, 5.4, 3.9)
	g.quad(Vector3(-1.6, 0.011, 1.5), Vector3(2.2, 0, 0), Vector3(0, 0, 1.6), Vector3.UP, Color("#7A3B3B"))
	_thing(things, "bord", "review", Vector3(-1.6, 0, 1.5), Vector3(0.3, 0, 1.5), "Läs och repetera dina ord", "read, and review your words", 1.1, 0.8)
	_thing(things, "bokhylla", "", Vector3(0, 0, back + 0.4), Vector3(0, 0, -2.9), "", "", 2.4, 1.4)
	_thing(things, "tidningar", "", Vector3(_w * 0.5 - 0.35, 0, -2.3), Vector3(_w * 0.5 - 1.5, 0, -2.3), "", "", 1.9, 1.0)
	_thing(things, "blomma", "", Vector3(-5.2, 0, 3.6), Vector3(-4.2, 0, 3.4), "", "", 1.5, 0.6)
	_thing(things, "papperskorg", "", Vector3(5.4, 0, 3.9), Vector3(4.6, 0, 3.6), "", "", 1.0, 0.6)
	_job(jobs, "Ställ böckerna på hyllan.", "Put the books on the shelf.", "bokhylla")
	_job(jobs, "Torka av bordet.", "Wipe the table.", "bord")
	_job(jobs, "Sortera tidningarna.", "Sort the newspapers.", "tidningar")
	_job(jobs, "Vattna blomman.", "Water the plant.", "blomma")
	_job(jobs, "Töm papperskorgen.", "Empty the waste bin.", "papperskorg")
	return Vector3(3.6, 0, 3.3)


## The language centre: desks for the test, certificates on the wall and a clock.
static func _test_room(g: Geo, root: Node3D, things: Array) -> Vector3:
	var back: float = -_d * 0.5
	for row in 2:
		for x in [-3.0, 3.0]:
			var xf: float = x
			var z: float = 0.2 + float(row) * 1.9
			g.box(Vector3(xf, 0.75, z), Vector3(1.4, 0.06, 0.8), Color("#E3D5BC"), true)
			g.box(Vector3(xf, 0.37, z - 0.3), Vector3(1.3, 0.72, 0.05), Color("#8C8C8C"))
			g.box(Vector3(xf, 0.8, z), Vector3(0.3, 0.02, 0.4), Color("#FFFFFF"))
			g.box(Vector3(xf, 0.45, z + 0.7), Vector3(0.44, 0.06, 0.44), Color("#3A4F7A"))
			g.box(Vector3(xf, 0.75, z + 0.9), Vector3(0.44, 0.6, 0.05), Color("#3A4F7A"))
	g.box(Vector3(0, 0.75, -2.6), Vector3(2.6, 0.08, 0.9), Color("#8B5A3C"), true)
	g.box(Vector3(0, 0.36, -2.6), Vector3(2.4, 0.72, 0.06), Color("#6B4A2E"))
	for k in 4:
		var fx: float = -3.6 + float(k) * 2.4
		_plate(g, Vector3(fx, 1.75, back + 0.11), 0.0, 0.9, 0.7, Color("#C9A227"))
		_plate(g, Vector3(fx, 1.75, back + 0.12), 0.0, 0.76, 0.56, Color("#FAFAF5"))
	_text(root, "A1    A2    B1    B2", Vector3(0, 1.2, back + 0.13), 0.0, 44, Color("#3A4F7A"))
	_plant(g, 5.2, -3.6)
	_thing(things, "prov", "test", Vector3(-3.0, 0, 0.4), Vector3(-1.8, 0, 0.9), "Gör språkprovet", "take the placement test", 1.0, 0.9)
	return Vector3(2.6, 0, -3.3)


## The hospital's waiting room (0.9.34): a reception desk on the back wall where you ask for help, a water
## dispenser, two beds along the side wall, and rows of waiting chairs. Nobody works here, so the
## desk is the thing that treats you (see Life.treat_at_desk).
static func _hospital_room(g: Geo, root: Node3D, things: Array) -> Vector3:
	var back: float = -_d * 0.5
	var white := Color("#FAFAFA")
	var steel := Color("#B8C2CC")
	var red := Color("#C8102E")
	# The red cross on the back wall, above the desk
	_plate(g, Vector3(0, 2.3, back + 0.11), 0.0, 1.1, 1.1, red)
	g.box(Vector3(0, 2.3, back + 0.13), Vector3(0.7, 0.2, 0.03), white)
	g.box(Vector3(0, 2.3, back + 0.13), Vector3(0.2, 0.7, 0.03), white)
	# The reception desk, with a counter top
	g.box(Vector3(0, 0.5, -3.4), Vector3(4.6, 1.0, 0.9), Color("#E9EEF2"), true)
	g.box(Vector3(0, 1.04, -3.4), Vector3(4.8, 0.08, 1.0), steel)
	_thing(things, "mottagning", "hospital", Vector3(0, 0, -3.4), Vector3(0, 0, -1.9), "Be om hjälp", "ask for help", 1.1, 2.4)
	# Two beds along the left wall, with pillows
	for z in [-1.0, 1.4]:
		var zf: float = z
		g.box(Vector3(-5.4, 0.3, zf), Vector3(1.2, 0.6, 2.2), steel, true)
		g.box(Vector3(-5.4, 0.66, zf), Vector3(1.1, 0.14, 2.1), white)
		g.box(Vector3(-5.4, 0.8, zf - 0.8), Vector3(0.8, 0.12, 0.4), white)
	# Waiting chairs along the right wall
	for z in [-2.0, -0.6, 0.8]:
		var cz: float = z
		g.box(Vector3(4.6, 0.45, cz), Vector3(0.6, 0.08, 0.6), Color("#5B6572"), true)
		g.box(Vector3(4.6, 0.8, cz - 0.27), Vector3(0.6, 0.6, 0.06), Color("#5B6572"))
	# The water dispenser on the back wall, with a tap
	g.box(Vector3(5.8, 0.6, -3.9), Vector3(0.6, 1.2, 0.6), Color("#E8F4FA"), true)
	g.box(Vector3(5.8, 1.25, -3.9), Vector3(0.5, 0.12, 0.5), Color("#2A9BD8"))
	_thing(things, "vattenautomat", "fountain", Vector3(5.8, 0, -3.9), Vector3(5.8, 0, -2.6), "Drick vatten", "drink water", 1.3, 0.8)
	_plant(g, -5.6, -3.8)
	# The nurse stands beside the desk, on the room's side of it, where you can walk up to her
	# (0.9.38; behind the desk she could not be reached). The desk's own spot is the same as before.
	return Vector3(-2.6, 0, -2.2)


## Your home: a bed, a kitchen corner with the fridge, a wardrobe, a sofa, a
## table, and the furniture you have bought.
static func _home(g: Geo, root: Node3D, things: Array, owned: Array) -> Vector3:
	var back: float = -_d * 0.5
	# Bed in the back left corner, with a pillow, a blanket and a bedside table
	g.box(Vector3(-3.9, 0.25, -2.5), Vector3(1.8, 0.5, 2.6), Color("#8B5A3C"), true)
	g.box(Vector3(-3.9, 0.58, -2.5), Vector3(1.7, 0.2, 2.5), Color("#F5F5F0"))
	g.box(Vector3(-3.9, 0.74, -3.4), Vector3(1.0, 0.16, 0.5), Color("#FFFFFF"))
	g.box(Vector3(-3.9, 0.7, back + 0.2), Vector3(1.8, 1.0, 0.1), Color("#6B4A2E"))
	g.box(Vector3(-2.6, 0.3, -3.5), Vector3(0.5, 0.6, 0.5), Color("#A67C52"), true)
	# A glass of water on the bedside table (0.9.40; it was a yellow square)
	g.box(Vector3(-2.6, 0.68, -3.5), Vector3(0.12, 0.16, 0.12), Color("#CFE9F5"))
	g.box(Vector3(-2.6, 0.65, -3.5), Vector3(0.1, 0.1, 0.1), Color("#4AA3DF"))
	# The blanket is its own node, so the bed animation can pull it back and draw it up again (0.9.40)
	var cover := MeshInstance3D.new()
	cover.name = "BedCover"
	var cover_mesh := BoxMesh.new()
	cover_mesh.size = Vector3(1.72, 0.1, 1.7)
	cover.mesh = cover_mesh
	cover.material_override = Mat.flat(Color("#7FA7D6"))
	cover.position = Vector3(-3.9, 0.7, -2.1)
	root.add_child(cover)
	# Sofa, a rug and a low table in the middle of the back wall
	g.box(Vector3(0.2, 0.25, -3.3), Vector3(2.4, 0.5, 0.9), Color("#6B8EAD"), true)
	g.box(Vector3(0.2, 0.7, -3.68), Vector3(2.4, 0.9, 0.2), Color("#5E7F9C"))
	for s in [-1.0, 1.0]:
		var sf: float = s
		g.box(Vector3(0.2 + sf * 1.1, 0.5, -3.3), Vector3(0.2, 0.5, 0.9), Color("#5E7F9C"))
	g.quad(Vector3(0.2, 0.011, -1.6), Vector3(1.5, 0, 0), Vector3(0, 0, 1.0), Vector3.UP, Color("#C0562B"))
	g.box(Vector3(0.2, 0.36, -1.7), Vector3(1.1, 0.06, 0.6), Color("#8B5A3C"), true)
	g.box(Vector3(0.2, 0.17, -1.7), Vector3(0.9, 0.34, 0.4), Color("#6B4A2E"))
	# Kitchen corner on the back right: worktop with a sink, and the fridge
	g.box(Vector3(2.8, 0.45, -3.55), Vector3(1.6, 0.9, 0.7), Color("#F2EEE6"), true)
	g.box(Vector3(2.8, 0.92, -3.55), Vector3(1.7, 0.05, 0.75), Color("#5E6B78"))
	g.box(Vector3(2.5, 0.96, -3.5), Vector3(0.5, 0.02, 0.4), Color("#C9CED3"))
	g.box(Vector3(2.5, 1.1, -3.8), Vector3(0.05, 0.3, 0.05), Color("#8C8C8C"))
	g.box(Vector3(2.8, 1.9, -3.72), Vector3(1.6, 0.6, 0.36), Color("#F2EEE6"))
	g.box(Vector3(4.3, 0.95, -3.4), Vector3(0.9, 1.9, 0.9), Color("#EDEFF2"), true)
	_plate(g, Vector3(4.3, 1.35, -2.94), 0.0, 0.8, 1.0, Color("#DCE1E6"))
	_plate(g, Vector3(4.3, 0.42, -2.94), 0.0, 0.8, 0.7, Color("#DCE1E6"))
	g.box(Vector3(3.98, 1.3, -2.92), Vector3(0.04, 0.5, 0.04), Color("#8C8C8C"))
	# Wardrobe on the left wall near the door (two doors with knobs)
	g.box(Vector3(-4.45, 1.1, 2.0), Vector3(0.9, 2.2, 1.6), Color("#8B5A3C"), true)
	_plate(g, Vector3(-3.99, 1.1, 1.61), PI * 0.5, 0.74, 2.0, Color("#A36F4B"))
	_plate(g, Vector3(-3.99, 1.1, 2.39), PI * 0.5, 0.74, 2.0, Color("#A36F4B"))
	g.box(Vector3(-3.96, 1.1, 1.92), Vector3(0.05, 0.14, 0.05), Color("#C9A227"))
	g.box(Vector3(-3.96, 1.1, 2.08), Vector3(0.05, 0.14, 0.05), Color("#C9A227"))
	# A small dining table by the window. It stands clear of the bathroom doorway (0.9.40).
	g.box(Vector3(3.2, 0.75, -0.4), Vector3(1.0, 0.06, 1.0), Color("#D9B48F"), true)
	g.box(Vector3(3.2, 0.36, -0.4), Vector3(0.12, 0.72, 0.12), Color("#6B4A2E"))
	_chair(g, 2.0, -0.4, -1.0)
	g.box(Vector3(3.2, 0.84, -0.4), Vector3(0.16, 0.14, 0.16), Color("#E58FA0"))
	_plate(g, Vector3(-1.4, 1.8, back + 0.11), 0.0, 0.5, 0.5, Color("#FAFAF5"))
	var bed := _thing(things, "sang", "sleep", Vector3(-3.9, 0, -2.5), Vector3(-2.5, 0, -2.2), "Lägg dig och sov", "go to sleep", 0.9, 1.3)
	# The bed is 2.6 m long along z, with the pillow at the headboard end (-z): a sleeper lies along it
	bed["head"] = Vector3(0, 0, -1)
	bed["cover"] = cover
	bed["cover_rest"] = cover.position
	_thing(things, "kylskap", "fridge", Vector3(4.3, 0, -3.4), Vector3(4.1, 0, -2.2), "Öppna kylskåpet", "open the fridge", 2.0, 0.6)
	# A separate bathroom in the front right corner (0.9.40): partition walls with a doorway on the
	# side of the flat, tiled floor, your toilet with its bowl facing into the room, and a shower.
	# The partition walls: x 2.2 (the bathroom's left side) and z 2.0 (its back), with a doorway at x 2.4..3.6 (wide enough to walk through).
	g.box(Vector3(2.2, 1.1, 3.0), Vector3(0.12, 2.2, 2.0), Color("#EEF3F5"), true)
	g.box(Vector3(2.3, 1.1, 2.0), Vector3(0.2, 2.2, 0.12), Color("#EEF3F5"), true)
	g.box(Vector3(4.3, 1.1, 2.0), Vector3(1.4, 2.2, 0.12), Color("#EEF3F5"), true)
	g.quad(Vector3(3.6, 0.012, 3.0), Vector3(1.4, 0, 0), Vector3(0, 0, 1.0), Vector3.UP, Color("#DCEFF5"))
	g.box(Vector3(4.25, 0.2, 3.4), Vector3(0.5, 0.4, 0.5), Color("#F4F4F0"), true)
	g.box(Vector3(4.25, 0.45, 3.4), Vector3(0.44, 0.08, 0.5), Color("#FFFFFF"))
	g.box(Vector3(4.25, 0.72, 3.9), Vector3(0.44, 0.5, 0.2), Color("#F4F4F0"), true)
	_thing(things, "wc", "toilet", Vector3(4.25, 0, 3.4), Vector3(4.25, 0, 2.6), "Använd toaletten", "use the toilet", 0.9, 0.7)
	# The shower: a raised tray in the far corner, a steel pipe up the partition, and a head over the tray
	g.box(Vector3(2.7, 0.03, 3.5), Vector3(1.0, 0.06, 1.0), Color("#E9EEF2"), true)
	g.box(Vector3(2.3, 1.1, 3.5), Vector3(0.06, 2.2, 0.06), Color("#C7CED6"))
	g.box(Vector3(2.45, 2.15, 3.5), Vector3(0.3, 0.1, 0.2), Color("#C7CED6"))
	_thing(things, "dusch", "shower", Vector3(2.7, 0, 3.5), Vector3(3.0, 0, 2.6), "Duscha", "take a shower", 2.3, 0.9)
	# A stovetop oven on the kitchen worktop: a dark hob with four rings, and an oven door under it
	g.box(Vector3(3.1, 0.95, -3.55), Vector3(0.55, 0.02, 0.5), Color("#2B2B2E"))
	for hx in [-0.13, 0.13]:
		for hz in [-0.12, 0.12]:
			g.box(Vector3(3.1 + hx, 0.97, -3.55 + hz), Vector3(0.12, 0.01, 0.12), Color("#5C5C60"))
	g.box(Vector3(3.1, 0.45, -3.18), Vector3(0.5, 0.5, 0.03), Color("#3A3A3E"))
	g.box(Vector3(3.1, 0.62, -3.15), Vector3(0.36, 0.12, 0.02), Color("#8FA3B0"))
	# Wall art on the right wall: a landscape and a small abstract, and an indoor plant by the bed (every home, 0.9.40)
	_plate(g, Vector3(4.87, 1.55, 0.2), -PI * 0.5, 0.9, 0.65, Color("#2E3B4E"))
	_plate(g, Vector3(4.86, 1.55, 0.2), -PI * 0.5, 0.78, 0.5, Color("#F2C14E"))
	_plate(g, Vector3(4.85, 1.45, 0.2), -PI * 0.5, 0.78, 0.2, Color("#3E7C59"))
	_plate(g, Vector3(4.87, 1.55, -0.85), -PI * 0.5, 0.5, 0.5, Color("#D9D2C5"))
	_plate(g, Vector3(4.86, 1.55, -0.85), -PI * 0.5, 0.36, 0.36, Color("#C0562B"))
	_plant(g, -4.45, 0.4)
	_thing(things, "garderob", "wardrobe", Vector3(-4.45, 0, 2.0), Vector3(-3.2, 0, 2.0), "Öppna garderoben", "open the wardrobe", 2.3, 0.9)
	# Things you have bought
	for id in owned:
		match String(id):
			"vaxt":
				_plant(g, 4.4, -0.3)
			"tavla":
				_plate(g, Vector3(-4.88, 1.9, -0.4), PI * 0.5, 1.3, 0.95, Color("#6B4A2E"))
				_plate(g, Vector3(-4.87, 1.9, -0.4), PI * 0.5, 1.1, 0.75, Color("#E9B44C"))
				_plate(g, Vector3(-4.86, 1.75, -0.4), PI * 0.5, 1.1, 0.4, Color("#4D9DE0"))
			"matta":
				g.quad(Vector3(-1.4, 0.012, 1.6), Vector3(1.1, 0, 0), Vector3(0, 0, 0.8), Vector3.UP, Color("#4A7C8C"))
				g.quad(Vector3(-1.4, 0.013, 1.6), Vector3(0.8, 0, 0), Vector3(0, 0, 0.5), Vector3.UP, Color("#E3D5BC"))
			"lampa":
				g.box(Vector3(-1.5, 0.9, -3.5), Vector3(0.06, 1.8, 0.06), Color("#3A3A3A"))
				g.box(Vector3(-1.5, 0.03, -3.5), Vector3(0.36, 0.06, 0.36), Color("#3A3A3A"))
				g.box(Vector3(-1.5, 1.85, -3.5), Vector3(0.45, 0.35, 0.45), Color("#FFF2B3"))
			"bokhylla":
				_bookcase(g, root, Vector3(2.2, 0, _d * 0.5 - 0.6), PI, 1.6, "", "")
	_home_books_and_flowers(g, owned)
	return Vector3(1.5, 0, 0.6)


## Somebody else's flat: a sofa, a table and a rug.
## A city flat (0.9.36, it was one fixed room): one of three layouts, picked from its seed, each with its own
## sofa, rug, wood and plant. The room is 10 x 8 m (x -5..5, z -4..4), the door in the +z wall, and the middle
## is kept clear from the door. Returns a spot to stand, clear of the furniture.
static func _flat(g: Geo, rng: RandomNumberGenerator, w: float, d: float) -> Vector3:
	var layout: int = rng.randi() % 3
	var sofa_c: Color = FLAT_SOFAS[rng.randi() % FLAT_SOFAS.size()]
	var rug_c: Color = FLAT_RUGS[rng.randi() % FLAT_RUGS.size()]
	var wood: Color = FLAT_WOOD[rng.randi() % FLAT_WOOD.size()]
	var cushion := sofa_c.lightened(0.25)
	if layout == 0:
		# A living room: a sofa on the back wall, a low table on a rug, a bookcase and a plant
		g.box(Vector3(0, 0.3, -3.5), Vector3(2.8, 0.6, 1.0), sofa_c, true)
		g.box(Vector3(0, 0.8, -3.85), Vector3(2.8, 0.5, 0.3), sofa_c, true)
		g.box(Vector3(-0.6, 0.66, -3.3), Vector3(0.9, 0.12, 0.5), cushion)
		g.box(Vector3(0, 0.22, -1.6), Vector3(1.2, 0.44, 0.7), wood, true)
		g.box(Vector3(0, 0.012, 0.6), Vector3(3.0, 0.02, 2.2), rug_c)
		g.box(Vector3(-4.6, 1.0, -1.0), Vector3(0.4, 2.0, 1.6), wood, true)
		_plant(g, 4.2, 2.8)
	elif layout == 1:
		# A bedroom corner with a wardrobe, and an armchair by the rug
		g.box(Vector3(2.6, 0.3, -2.6), Vector3(2.0, 0.6, 2.2), wood, true)
		g.box(Vector3(2.6, 0.66, -2.6), Vector3(1.9, 0.14, 2.1), Color("#F4F1EA"))
		g.box(Vector3(2.6, 0.8, -3.4), Vector3(1.2, 0.12, 0.5), Color("#FFFFFF"))
		g.box(Vector3(-3.9, 1.0, -3.2), Vector3(1.6, 2.0, 0.7), wood, true)
		g.box(Vector3(-2.4, 0.3, -0.6), Vector3(0.9, 0.6, 0.9), sofa_c, true)
		g.box(Vector3(0.4, 0.012, 1.0), Vector3(2.6, 0.02, 2.0), rug_c)
		_plant(g, 4.2, 2.8)
	else:
		# A kitchen along the left wall, a dining table and a sofa on the back wall
		g.box(Vector3(-4.3, 0.45, -1.2), Vector3(1.0, 0.9, 4.2), wood, true)
		g.box(Vector3(-4.3, 0.92, -1.2), Vector3(1.05, 0.06, 4.2), Color("#D9DEE0"))
		g.box(Vector3(-4.3, 0.95, -2.2), Vector3(0.8, 0.02, 0.6), Color("#2B2F36"))
		g.box(Vector3(1.6, 0.38, -0.3), Vector3(1.6, 0.76, 1.0), wood, true)
		g.box(Vector3(1.6, 0.25, -1.2), Vector3(0.5, 0.5, 0.5), wood, true)
		g.box(Vector3(1.6, 0.25, 0.6), Vector3(0.5, 0.5, 0.5), wood, true)
		g.box(Vector3(2.6, 0.3, -3.5), Vector3(2.2, 0.6, 1.0), sofa_c, true)
		g.box(Vector3(2.6, 0.8, -3.85), Vector3(2.2, 0.5, 0.3), sofa_c, true)
		g.box(Vector3(0.0, 0.012, 1.4), Vector3(1.8, 0.02, 1.2), rug_c)
		_plant(g, 4.2, 2.8)
	if layout != 2:
		# A little kitchen corner against the right wall: a worktop with a stovetop and an oven door (0.9.40)
		g.box(Vector3(4.3, 0.45, -0.8), Vector3(0.9, 0.9, 1.2), Color("#F2EEE6"), true)
		g.box(Vector3(4.3, 0.92, -0.8), Vector3(0.95, 0.04, 1.25), Color("#5E6B78"))
		g.box(Vector3(4.3, 0.95, -0.8), Vector3(0.55, 0.02, 0.5), Color("#2B2F36"))
		g.box(Vector3(3.84, 0.45, -0.8), Vector3(0.02, 0.5, 0.9), Color("#3A3A3E"))
	# A picture on the back wall, above the sofa or the bed (0.9.40): one of three, by the seed
	var art: int = rng.randi() % 3
	var art_cols: Array = [[Color("#2E3B4E"), Color("#F2C14E")], [Color("#D9D2C5"), Color("#C0562B")], [Color("#3E7C59"), Color("#F4F1E6")]]
	_plate(g, Vector3(-0.6, 1.7, -d * 0.5 + 0.03), 0.0, 1.0, 0.7, art_cols[art][0])
	_plate(g, Vector3(-0.6, 1.7, -d * 0.5 + 0.04), 0.0, 0.7, 0.4, art_cols[art][1])
	return Vector3(-1.2, 0, 1.6)


## The bakery (Bageriet, 0.9.36): a bread wall along the back with the loaves on its shelves, a counter with a
## glass case of pastries, an oven in the back corner and a till at the end of the counter. Its products are the
## bakery's (see Life.bakery_products). Returns where the baker stands, behind the counter.
static func _bakery_room(g: Geo, root: Node3D, things: Array, jobs: Array, products: Array) -> Vector3:
	var wood := Color("#8B5A3C")
	var steel := Color("#B8C2CC")
	var glass := Color("#CFE8F2")
	# The bread wall along the back, with the loaves on its shelves
	_shelf_unit(g, root, things, Vector3(-2.0, 0, -5.0), 0.0, 9.0, "BRÖD", "bread", Color("#A8632C"), Color("#E9C9A0"), _only(products, "food", "brod"))
	# The oven in the back corner, with its door to the room
	g.box(Vector3(5.2, 1.0, -4.9), Vector3(2.4, 2.0, 1.4), steel, true)
	g.quad(Vector3(5.2, 0.8, -4.18), Vector3(0.9, 0, 0), Vector3(0, 0.5, 0), Vector3(0, 0, 1), Color("#3A2A22"))
	_header(g, root, "BAGERI", "bakery", Vector3(5.2, 2.5, -4.85), 0.0, Color("#8A5A2B"), 2.4)
	# The counter across the middle, with a glass case on top of it for the pastries
	g.box(Vector3(-2.0, 0.55, -0.6), Vector3(7.0, 1.1, 1.2), wood, true)
	g.box(Vector3(-2.0, 1.3, -0.6), Vector3(7.0, 0.36, 1.1), glass)
	for k in 5:
		g.box(Vector3(-4.8 + float(k) * 1.4, 1.22, -0.6), Vector3(0.9, 0.2, 0.7), Color("#B5773E"))
	# The till at the end of the counter, on the room side
	g.box(Vector3(3.6, 0.55, -0.6), Vector3(1.6, 1.1, 1.2), wood, true)
	_till(g, Vector3(3.6, 1.1, -0.6))
	_thing(things, "kassa", "", Vector3(3.6, 0, -0.6), Vector3(3.6, 0, 0.6), "", "", 1.1, 1.0)
	g.box(Vector3(-7.9, 1.6, -1.0), Vector3(0.05, 1.0, 1.8), Color("#2B2B2B"))
	_job(jobs, "Fyll på bröden i hyllan.", "Restock the bread on the shelf.", "brod")
	_job(jobs, "Torka av kassan.", "Wipe the till.", "kassa")
	return Vector3(-2.0, 0, -2.2)


## The pharmacy (Apoteket, 0.9.36): cabinets of drawers along the back wall with a green name board, a counter
## and a till, and a waiting bench by the door. Its range (0.9.38): toothpaste, toothbrushes,
## supplements and medicine, on a shelf in the room (see Life.products_for_service). Returns where the pharmacist
## stands, behind the counter. (0.9.48: no glass screen on the counter, so the pharmacist can be seen.)
static func _pharmacy_room(g: Geo, root: Node3D, things: Array, products: Array) -> Vector3:
	var green := Color("#1E7A5A")
	var cab := Color("#F2F7F4")
	var back: float = -_d * 0.5
	# Cabinets of drawers along the back wall
	g.box(Vector3(0, 1.1, back + 0.45), Vector3(11.0, 2.2, 0.9), cab, true)
	for k in 6:
		var x: float = -4.6 + float(k) * 1.84
		for r in 3:
			var y: float = 0.5 + float(r) * 0.7
			g.box(Vector3(x, y, back + 0.91), Vector3(1.6, 0.06, 0.02), Color("#9AA9A2"))
			g.box(Vector3(x, y + 0.28, back + 0.93), Vector3(0.5, 0.05, 0.05), green)
	_header(g, root, "APOTEK", "pharmacy", Vector3(0, 2.7, back + 0.95), 0.0, green, 3.0)
	# The counter across the room, open so the pharmacist can be seen, and a till
	g.box(Vector3(0, 0.55, -0.6), Vector3(9.0, 1.1, 1.0), cab, true)
	_till(g, Vector3(-3.0, 1.1, -0.5))
	# A waiting bench by the door
	_bench(g, -4.6, 2.6, 0.0)
	# The shelf of goods, free in the room on the right, in front of the counter
	_shelf_unit(g, root, things, Vector3(2.6, 0, 2.0), 0.0, 4.0, "APOTEK", "pharmacy", green, cab, _only(products, "pharmacy"))
	return Vector3(0, 0, -2.0)


## The gym: treadmills, a weight bench, dumbbells, exercise bikes, lockers and
## the reception desk. Returns where the host stands.
static func _gym(g: Geo, root: Node3D, things: Array, jobs: Array) -> Vector3:
	var back: float = -_d * 0.5
	# Mirror wall at the back and an orange stripe around the room
	_plate(g, Vector3(0, 1.45, back + 0.11), 0.0, 10.0, 1.9, Color("#CFE8F5"))
	for s in [-1.0, 1.0]:
		var sf: float = s
		g.box(Vector3(sf * (_w * 0.5 - 0.11), 2.4, 0), Vector3(0.02, 0.2, _d - 0.3), Color("#FF8A3D"))
	# Rubber mats
	g.quad(Vector3(3.2, 0.008, -2.0), Vector3(4.2, 0, 0), Vector3(0, 0, 2.4), Vector3.UP, Color("#2B2F36"))
	g.quad(Vector3(-3.0, 0.008, 3.4), Vector3(1.8, 0, 0), Vector3(0, 0, 1.2), Vector3.UP, Color("#2B2F36"))
	# Three treadmills along the left wall
	for z in [-3.0, -1.0, 1.0]:
		var zf: float = z
		g.box(Vector3(-6.6, 0.15, zf), Vector3(2.0, 0.3, 0.9), Color("#2B2F36"), true)
		g.box(Vector3(-6.6, 0.31, zf), Vector3(1.8, 0.03, 0.66), Color("#111316"))
		for s in [-1.0, 1.0]:
			var sg: float = s
			g.box(Vector3(-7.4, 0.8, zf + sg * 0.4), Vector3(0.08, 1.3, 0.08), Color("#C0392B"))
		g.box(Vector3(-7.4, 1.45, zf), Vector3(0.14, 0.3, 0.9), Color("#2B2F36"))
		_plate(g, Vector3(-7.32, 1.48, zf), PI * 0.5, 0.5, 0.2, Color("#7FD1E8"))
		_thing(things, "treadmill", "exercise", Vector3(-6.6, 0, zf), Vector3(-5.0, 0, zf), "Spring på löpbandet", "run on the treadmill", 1.7, 1.0)
	# The weight bench with a bar, and the dumbbell rack on the right wall
	g.box(Vector3(2.0, 0.42, -2.0), Vector3(0.6, 0.14, 1.7), Color("#B0302A"), true)
	g.box(Vector3(2.0, 0.2, -2.6), Vector3(0.5, 0.4, 0.1), Color("#3B3B44"))
	g.box(Vector3(2.0, 0.2, -1.4), Vector3(0.5, 0.4, 0.1), Color("#3B3B44"))
	for s in [-1.0, 1.0]:
		var sf: float = s
		g.box(Vector3(2.0 + sf * 0.55, 0.6, -2.6), Vector3(0.07, 1.2, 0.07), Color("#8C8C8C"))
		g.box(Vector3(2.0 + sf * 0.95, 1.15, -2.6), Vector3(0.1, 0.5, 0.5), Color("#1B1B1B"))
	g.box(Vector3(2.0, 1.15, -2.6), Vector3(2.2, 0.05, 0.05), Color("#C9CED3"))
	g.box(Vector3(7.3, 0.5, -2.0), Vector3(0.9, 1.0, 3.6), Color("#5A5A66"), true)
	for k in 7:
		g.box(Vector3(7.1, 1.08, -3.5 + float(k) * 0.5), Vector3(0.4, 0.14, 0.14), Color("#1B1B1B"))
		g.box(Vector3(7.1, 0.62, -3.5 + float(k) * 0.5), Vector3(0.5, 0.18, 0.18), Color("#2E6FB0"))
	# Exercise bikes near the front, lockers and a water cooler
	for x in [-3.8, -2.2]:
		var xf: float = x
		g.box(Vector3(xf, 0.3, 3.5), Vector3(0.34, 0.6, 1.0), Color("#4D9DE0"), true)
		g.box(Vector3(xf, 0.82, 3.8), Vector3(0.3, 0.08, 0.34), Color("#1B1B1B"))
		g.box(Vector3(xf, 0.8, 3.1), Vector3(0.06, 1.0, 0.06), Color("#2B2F36"))
		g.box(Vector3(xf, 1.26, 3.1), Vector3(0.5, 0.06, 0.06), Color("#2B2F36"))
	g.box(Vector3(-7.55, 1.0, 4.4), Vector3(0.6, 2.0, 2.6), Color("#5E7F9C"), true)
	for k in 4:
		g.box(Vector3(-7.24, 1.0, 3.3 + float(k) * 0.72), Vector3(0.02, 1.9, 0.03), Color("#3D5A80"))
	g.box(Vector3(7.4, 0.5, 5.0), Vector3(0.5, 1.0, 0.5), Color("#F2EEE6"), true)
	g.box(Vector3(7.4, 1.25, 5.0), Vector3(0.36, 0.5, 0.36), Color("#6EC1F0"))
	# Reception desk
	g.box(Vector3(4.8, 0.55, 3.2), Vector3(2.4, 1.1, 0.8), Color("#2B2F36"), true)
	g.box(Vector3(4.8, 1.13, 3.2), Vector3(2.6, 0.07, 0.95), Color("#FF8A3D"))
	_text(root, "RECEPTION", Vector3(4.8, 0.62, 2.79), PI, 34, Color("#FF8A3D"))
	var press := _thing(things, "bench", "exercise", Vector3(2.0, 0, -2.0), Vector3(0.9, 0, -1.6), "Kör bänkpress", "do bench presses", 1.3, 1.0)
	# The bench runs along z, with the bar and its rack at the -z end: the head goes there
	press["head"] = Vector3(0, 0, -1)
	_thing(things, "weights", "exercise", Vector3(7.3, 0, -2.0), Vector3(6.0, 0, -2.0), "Lyft hantlar", "lift dumbbells", 1.3, 1.5)
	_thing(things, "bike", "exercise", Vector3(-3.8, 0, 3.5), Vector3(-3.0, 0, 2.4), "Cykla på motionscykeln", "ride the exercise bike", 1.4, 0.7)
	_thing(things, "bike", "exercise", Vector3(-2.2, 0, 3.5), Vector3(-3.0, 0, 2.4), "Cykla på motionscykeln", "ride the exercise bike", 1.4, 0.7)
	_job(jobs, "Torka av löpbanden.", "Wipe the treadmills.", "treadmill")
	_job(jobs, "Lägg tillbaka hantlarna.", "Put the dumbbells back.", "weights")
	_job(jobs, "Torka av bänken.", "Wipe the bench.", "bench")
	_job(jobs, "Torka av cyklarna.", "Wipe the exercise bikes.", "bike")
	return Vector3(4.8, 0, 4.3)


## The bicycle shop: bicycles on a row, helmets, a workbench and the counter.
static func _bikes(g: Geo, root: Node3D, products: Array) -> Vector3:
	var back: float = -_d * 0.5
	var cols: Array = ["#C0392B", "#2E86DE", "#2F7D4F", "#E0A030"]
	for k in 4:
		var stand := Node3D.new()
		stand.position = Vector3(-4.4 + float(k) * 2.0, 0.0, back + 1.1)
		root.add_child(stand)
		BicycleModel.build(stand, Color.WHITE, Color.WHITE, false, Color(String(cols[k])))
		g.box(Vector3(-4.4 + float(k) * 2.0, 0.04, back + 1.1), Vector3(1.7, 0.08, 0.5), Color("#5E6B78"))
	var price: int = 1200
	for p in products:
		var prod: Dictionary = p
		if String(prod.get("id", "")) == "bicycle":
			price = int(prod.get("price", 1200))
	_tag(g, root, "Cykel", price, Vector3(-1.4, 2.0, back + 0.12), 0.0, 40)
	# Helmets on a shelf, tyres on the wall and a workbench with tools
	g.box(Vector3(4.6, 1.5, back + 0.3), Vector3(2.2, 0.06, 0.4), Color("#8B5A3C"))
	for k in 4:
		g.box(Vector3(3.8 + float(k) * 0.55, 1.66, back + 0.3), Vector3(0.34, 0.24, 0.34), Color(String(BicycleModel.HELMETS[k])))
	for z in [-3.4, -2.3]:
		var zf: float = z
		_plate(g, Vector3(-_w * 0.5 + 0.12, 1.9, zf), PI * 0.5, 0.9, 0.9, Color("#23262B"))
		_plate(g, Vector3(-_w * 0.5 + 0.13, 1.9, zf), PI * 0.5, 0.56, 0.56, Color("#E8F1E4"))
	g.box(Vector3(-5.3, 0.85, 2.4), Vector3(0.8, 0.1, 2.2), Color("#8B5A3C"), true)
	g.box(Vector3(-5.3, 0.4, 2.4), Vector3(0.7, 0.8, 2.0), Color("#6B4A2E"), true)
	g.box(Vector3(-5.3, 0.96, 2.0), Vector3(0.4, 0.12, 0.2), Color("#C0392B"))
	g.box(Vector3(-5.3, 0.93, 2.8), Vector3(0.1, 0.06, 0.5), Color("#8C8C8C"))
	_counter(g, -0.4, 2.6, 3.9)
	_till(g, Vector3(4.4, 1.18, -0.4))
	return Vector3(3.9, 0, -1.7)


## The dance pavilion: a dance floor, a stage with speakers, coloured lights
## and benches along the walls.
static func _pavilion(g: Geo, things: Array) -> Vector3:
	var back: float = -_d * 0.5
	for i in 6:
		for j in 5:
			var c := Color("#E8C49A") if (i + j) % 2 == 0 else Color("#C9955F")
			g.quad(Vector3(-2.5 + float(i) * 1.0, 0.012, -1.6 + float(j) * 1.0), Vector3(0.5, 0, 0), Vector3(0, 0, 0.5), Vector3.UP, c)
	g.box(Vector3(0, 0.3, back + 1.2), Vector3(7.0, 0.6, 1.8), Color("#8B5A3C"), true)
	for s in [-1.0, 1.0]:
		var sf: float = s
		g.box(Vector3(sf * 2.9, 1.3, back + 0.9), Vector3(0.8, 1.4, 0.7), Color("#1E1E1E"), true)
		_plate(g, Vector3(sf * 2.9, 1.5, back + 1.26), 0.0, 0.5, 0.5, Color("#5E6B78"))
		_bench(g, sf * 5.6, 3.2, 1.0)
	g.box(Vector3(0, 0.95, back + 0.9), Vector3(1.6, 0.7, 0.6), Color("#2B2F36"), true)
	g.box(Vector3(0, 1.36, back + 0.9), Vector3(0.6, 0.12, 0.4), Color("#C9CED3"))
	var lights: Array = ["#E63946", "#FFD166", "#4D9DE0", "#90BE6D", "#C77DDB"]
	for k in 12:
		var lx: float = -6.0 + float(k) * 1.1
		g.box(Vector3(lx, H - 0.35 - absf(sin(float(k) * 0.9)) * 0.2, -1.0), Vector3(0.16, 0.16, 0.16), Color(String(lights[k % 5])))
		g.box(Vector3(lx, H - 0.35 - absf(cos(float(k) * 0.9)) * 0.2, 2.6), Vector3(0.16, 0.16, 0.16), Color(String(lights[(k + 2) % 5])))
	_thing(things, "dance", "exercise", Vector3(0, 0, 0.4), Vector3(0, 0, 0.4), "Dansa", "dance", 1.9, 2.4)
	return Vector3(-4.6, 0, -2.6)


## The garden shed: a workbench with seed trays, tools on the wall, flower
## pots, a water barrel and a wheelbarrow.
static func _shed(g: Geo, root: Node3D, things: Array, jobs: Array) -> Vector3:
	var back: float = -_d * 0.5
	g.box(Vector3(0, 0.9, back + 0.6), Vector3(4.0, 0.1, 0.9), Color("#8B5A3C"), true)
	for x in [-1.8, 1.8]:
		var xf: float = x
		g.box(Vector3(xf, 0.44, back + 0.6), Vector3(0.12, 0.88, 0.8), Color("#6B4A2E"))
	for k in 3:
		g.box(Vector3(-1.0 + float(k) * 1.0, 0.99, back + 0.6), Vector3(0.7, 0.08, 0.5), Color("#3A3A3A"))
		for s in 4:
			g.box(Vector3(-1.24 + float(k) * 1.0 + float(s) * 0.16, 1.07, back + 0.6), Vector3(0.06, 0.1, 0.06), Color("#4FA046"))
	# Spade, rake and fork on the wall
	for k in 3:
		var tx: float = -4.2 + float(k) * 0.6
		g.box(Vector3(tx, 1.5, back + 0.14), Vector3(0.05, 1.5, 0.05), Color("#A67C52"))
		g.box(Vector3(tx, 0.7, back + 0.14), Vector3(0.26 + float(k) * 0.08, 0.3, 0.04), Color("#8C8C8C"))
	# Flowers on a bench under the window, pots, a barrel with a watering can
	g.box(Vector3(4.5, 0.45, 0.5), Vector3(0.7, 0.9, 2.6), Color("#A67C52"), true)
	var flowers: Array = ["#E63946", "#FFD166", "#C77DDB", "#F4A261", "#E58FA0"]
	for k in 5:
		g.box(Vector3(4.5, 1.0, -0.5 + float(k) * 0.5), Vector3(0.3, 0.2, 0.3), Color("#B5673D"))
		g.box(Vector3(4.5, 1.22, -0.5 + float(k) * 0.5), Vector3(0.26, 0.26, 0.26), Color(String(flowers[k])))
	for k in 5:
		g.box(Vector3(3.2 + float(k % 3) * 0.42, 0.2 + float(k / 3) * 0.36, 3.2), Vector3(0.36, 0.38, 0.36), Color("#C9825A"))
	g.box(Vector3(-4.3, 0.5, 0.6), Vector3(0.8, 1.0, 0.8), Color("#3D6B8C"), true)
	g.box(Vector3(-4.3, 1.02, 0.6), Vector3(0.7, 0.03, 0.7), Color("#6EC1F0"))
	g.box(Vector3(-3.6, 0.2, 1.3), Vector3(0.4, 0.4, 0.3), Color("#2F7D4F"))
	g.box(Vector3(-3.3, 0.3, 1.3), Vector3(0.3, 0.06, 0.06), Color("#2F7D4F"))
	g.box(Vector3(-3.4, 0.35, 3.0), Vector3(1.2, 0.4, 0.7), Color("#5E6B78"), true)
	g.box(Vector3(-2.6, 0.2, 3.0), Vector3(0.4, 0.4, 0.1), Color("#1E1E1E"))
	_text(root, "FRÖN  ·  seeds", Vector3(0, 1.75, back + 0.12), 0.0, 30, Color("#FFF2D5"))
	_thing(things, "fron", "", Vector3(0, 0, back + 0.6), Vector3(0, 0, -2.3), "", "", 1.2, 1.4)
	_thing(things, "spade", "", Vector3(-3.6, 0, back + 0.2), Vector3(-3.6, 0, -2.6), "", "", 2.3, 1.0)
	_thing(things, "blommor", "", Vector3(4.5, 0, 0.5), Vector3(3.5, 0, 0.5), "", "", 1.5, 1.2)
	_thing(things, "krukor", "", Vector3(3.6, 0, 3.2), Vector3(3.0, 0, 2.2), "", "", 0.9, 0.8)
	_thing(things, "vattenkanna", "", Vector3(-4.0, 0, 0.9), Vector3(-3.0, 0, 0.6), "", "", 1.2, 0.9)
	_job(jobs, "Vattna blommorna.", "Water the flowers.", "blommor")
	_job(jobs, "Hämta spaden.", "Fetch the spade.", "spade")
	_job(jobs, "Plantera fröna.", "Plant the seeds.", "fron")
	_job(jobs, "Fyll vattenkannan.", "Fill the watering can.", "vattenkanna")
	_job(jobs, "Ställ undan krukorna.", "Put the pots away.", "krukor")
	return Vector3(1.8, 0, -1.2)


## The hair salon: two chairs with mirrors, a wash basin, a sofa to wait on.
## Sit down in a chair to change your hairstyle.
static func _salon(g: Geo, root: Node3D, things: Array) -> Vector3:
	var back: float = -_d * 0.5
	_tiles(g, Color("#F2EEE6"), 1.0)
	for z in [-1.6, 0.8]:
		var zf: float = z
		_plate(g, Vector3(-_w * 0.5 + 0.11, 1.7, zf), PI * 0.5, 1.3, 1.6, Color("#C9A227"))
		_plate(g, Vector3(-_w * 0.5 + 0.12, 1.7, zf), PI * 0.5, 1.1, 1.4, Color("#DDE8EE"))
		g.box(Vector3(-_w * 0.5 + 0.35, 0.85, zf), Vector3(0.5, 0.06, 1.3), Color("#F2EEE6"))
		for k in 3:
			# Hair products on the shelf by the mirror (0.9.40): bottles and a jar, not squares
			_goods_item(g, Vector3(-_w * 0.5 + 0.3, 0.88, zf - 0.4 + float(k) * 0.3), k * 2 + (1 if k == 1 else 0), Color(String(GOODS_COLOURS[k * 3])))
		g.box(Vector3(-3.6, 0.5, zf), Vector3(0.6, 0.12, 0.6), Color("#2B2F36"), true)
		g.box(Vector3(-3.6, 0.25, zf), Vector3(0.12, 0.5, 0.12), Color("#C9CED3"))
		g.box(Vector3(-3.6, 0.03, zf), Vector3(0.5, 0.06, 0.5), Color("#C9CED3"))
		g.box(Vector3(-3.32, 0.9, zf), Vector3(0.08, 0.7, 0.6), Color("#2B2F36"))
		_thing(things, "frisorstol", "haircut", Vector3(-3.6, 0, zf), Vector3(-2.5, 0, zf), "Sätt dig för en klippning", "sit down for a haircut", 1.4, 0.7)
	# Wash basin at the back, the reception desk and a sofa by the door
	g.box(Vector3(2.6, 0.45, back + 0.5), Vector3(1.4, 0.9, 0.7), Color("#F2EEE6"), true)
	g.box(Vector3(2.6, 0.93, back + 0.55), Vector3(0.7, 0.05, 0.44), Color("#5E6B78"))
	g.box(Vector3(2.6, 1.14, back + 0.24), Vector3(0.05, 0.4, 0.05), Color("#8C8C8C"))
	g.box(Vector3(-0.6, 1.6, back + 0.3), Vector3(2.4, 0.06, 0.34), Color("#F2EEE6"))
	# Hair products on the back shelf (0.9.40), standing on the shelf top
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_goods_row(g, rng, Vector3(-1.8, 1.63, back + 0.3), Vector3(1, 0, 0), 2.6, 0.34)
	_text(root, "Klippning 550 kr  ·  haircut", Vector3(-0.6, 2.1, back + 0.12), 0.0, 28, Color("#B0457A"))
	# A menu board on the wall between the mirrors (0.9.40): the services on it, with the price of a cut
	_plate(g, Vector3(-_w * 0.5 + 0.1, 1.55, -0.4), PI * 0.5, 0.9, 1.3, Color("#2B2F36"))
	_text(root, "MENY\nKlippning 550 kr\nHårtvätt\nFärgning\nSkägg", Vector3(-_w * 0.5 + 0.13, 1.6, -0.4), PI * 0.5, 22, Color("#F4F1E6"))
	g.box(Vector3(3.9, 0.25, 2.9), Vector3(1.8, 0.5, 0.8), Color("#C96F8E"), true)
	g.box(Vector3(3.9, 0.7, 3.24), Vector3(1.8, 0.8, 0.14), Color("#B0457A"))
	g.box(Vector3(2.4, 0.3, 2.9), Vector3(0.6, 0.6, 0.6), Color("#F2EEE6"), true)
	g.box(Vector3(2.4, 0.63, 2.9), Vector3(0.4, 0.04, 0.3), Color("#E63946"))
	_plant(g, 4.4, -3.4)
	return Vector3(-1.6, 0, -0.4)


## The clothes shop (0.9.56). Every piece on show has its price tag and is a thing to take. The t-shirts, the shirt and
## the jeans hang on the rail above the low cabinet, the grey jumpers are folded in a pile on the table, the jackets hang
## on the rack, and the caps and sneakers stand on the wall shelf. Each garment is built from boxes with its own detail
## (sleeves, a collar, buttons, ribbed cuffs), so the kinds do not look alike.
static func _clothes(g: Geo, root: Node3D, things: Array, jobs: Array, products: Array) -> Vector3:
	var back: float = -_d * 0.5
	var wall: float = back + 0.4
	g.box(Vector3(-1.5, 1.9, wall), Vector3(8.6, 0.05, 0.05), Color("#8C8C8C"))
	# The wall shelf for the caps and the sneakers, in front of the back wall
	g.box(Vector3(2.4, 1.3, back + 0.3), Vector3(3.0, 0.06, 0.5), Color("#9C7A54"))
	var rail: int = 0
	for p in _only(products, "clothes"):
		var prod: Dictionary = p
		var id: String = String(prod.get("id", ""))
		var label: String = String(prod.get("name", ""))
		var price: int = int(prod.get("price", 0))
		var c: Color = Color(String(CLOTHES_LOOK.get(id, "#C9C2B2")))
		if id == "kepsen" or id == "sneakers":
			var sx: float = 1.4 if id == "kepsen" else 3.1
			_shelf_good(g, id, sx, back + 0.3, c)
			_tag(g, root, label, price, Vector3(sx, 1.42, back + 0.6), 0.0, 20)
			_product_thing(things, prod, Vector3(sx, 1.4, back + 0.3), Vector3(sx, 0, back + 1.2), 1.5)
		elif id == "troja_gra":
			_fold_pile(g, Vector3(-2.2, 0.9, 0.8), c)
			_tag(g, root, label, price, Vector3(-2.2, 1.0, 1.34), 0.0, 20)
			_product_thing(things, prod, Vector3(-2.2, 1.0, 0.8), Vector3(-2.2, 0, 1.9), 1.2)
		elif id == "jacka_gron":
			_hung(g, 1.45, 1.2, id, c)
			_hung(g, 2.15, 1.2, id, c)
			_tag(g, root, label, price, Vector3(1.8, 0.7, 1.34), 0.0, 20)
			_product_thing(things, prod, Vector3(1.45, 1.4, 1.2), Vector3(1.45, 0, 2.3), 1.9)
		else:
			var x: float = -4.2 + float(rail) * 1.05
			_hung(g, x, wall, id, c)
			_tag(g, root, label, price, Vector3(x, 0.72, wall + 0.04), 0.0, 20)
			_product_thing(things, prod, Vector3(x, 1.4, wall), Vector3(x, 0, wall + 1.0), 1.9)
			rail += 1
	g.box(Vector3(-2.2, 0.25, back + 0.4), Vector3(7.4, 0.5, 0.5), Color("#B79F86"), true)
	# The table where the jumpers are folded, the rack of jackets, a mirror and a booth
	g.box(Vector3(-2.2, 0.45, 0.8), Vector3(2.0, 0.9, 1.0), Color("#D9C7A3"), true)
	g.box(Vector3(1.8, 0.03, 1.2), Vector3(0.8, 0.06, 0.8), Color("#8C8C8C"))
	g.box(Vector3(1.8, 0.95, 1.2), Vector3(0.06, 1.9, 0.06), Color("#8C8C8C"), true)
	g.box(Vector3(1.8, 1.9, 1.2), Vector3(1.3, 0.05, 0.05), Color("#8C8C8C"))
	g.box(Vector3(1.8, 0.03, 1.2), Vector3(0.8, 0.06, 0.8), Color("#8C8C8C"))
	_plate(g, Vector3(-_w * 0.5 + 0.11, 1.4, 2.6), PI * 0.5, 1.0, 2.0, Color("#C9A227"))
	_plate(g, Vector3(-_w * 0.5 + 0.12, 1.4, 2.6), PI * 0.5, 0.84, 1.84, Color("#DDE8EE"))
	g.box(Vector3(5.2, 1.2, 3.4), Vector3(1.4, 2.4, 0.08), Color("#8E3B6B"))
	g.box(Vector3(4.5, 1.2, 3.9), Vector3(0.08, 2.4, 1.0), Color("#F3ECF2"), true)
	_text(root, "Provrum", Vector3(5.2, 2.55, 3.35), PI, 24, Color("#8E3B6B"))
	_counter(g, -0.6, 2.6, 4.0)
	_till(g, Vector3(4.5, 1.18, -0.6))
	_thing(things, "trojor", "", Vector3(-2.2, 0, 0.8), Vector3(-2.2, 0, 1.9), "", "", 1.4, 1.1)
	_thing(things, "jacka", "", Vector3(1.8, 0, 1.2), Vector3(1.8, 0, 2.3), "", "", 1.9, 0.9)
	_thing(things, "spegel", "", Vector3(-_w * 0.5 + 0.2, 0, 2.6), Vector3(-_w * 0.5 + 1.3, 0, 2.6), "", "", 2.5, 0.8)
	_job(jobs, "Vik tröjorna.", "Fold the jumpers.", "trojor")
	_job(jobs, "Häng upp jackan.", "Hang up the jacket.", "jacka")
	_job(jobs, "Putsa spegeln.", "Polish the mirror.", "spegel")
	return Vector3(4.0, 0, -1.9)


## A thing to take in a shop: the product, with its name and price (0.9.56). The stand is where you press E.
static func _product_thing(things: Array, prod: Dictionary, pos: Vector3, stand: Vector3, top: float) -> void:
	var thing: Dictionary = _thing(things, String(prod.get("id", "")), "take", pos, stand,
		"Ta " + String(prod.get("say", prod.get("name", ""))),
		"take: %s · %d kr" % [String(prod.get("name_en", "")), int(prod.get("price", 0))], top, 0.7)
	thing["product"] = prod


## One garment hung in the plane `z` of a rail or a rack (0.9.56). Its shape and its detail depend on the kind.
static func _hung(g: Geo, x: float, z: float, id: String, c: Color) -> void:
	var t: float = z + 0.12
	var dark: Color = Color("#2B2F36")
	var ribbed: Color = c.darkened(0.22)
	var white: Color = Color("#F4F1E6")
	g.box(Vector3(x, 1.88, z + 0.06), Vector3(0.3, 0.03, 0.03), Color("#9AA4AE"))
	if id == "byxor_jeans":
		g.box(Vector3(x - 0.13, 1.25, t), Vector3(0.22, 1.1, 0.06), c)
		g.box(Vector3(x + 0.13, 1.25, t), Vector3(0.22, 1.1, 0.06), c)
		g.box(Vector3(x, 1.8, t + 0.01), Vector3(0.5, 0.12, 0.07), ribbed)
		g.box(Vector3(x, 1.8, t + 0.05), Vector3(0.05, 0.05, 0.01), Color("#C9A227"))
		g.box(Vector3(x - 0.13, 1.25, t + 0.04), Vector3(0.01, 0.95, 0.005), ribbed)
		g.box(Vector3(x + 0.13, 1.25, t + 0.04), Vector3(0.01, 0.95, 0.005), ribbed)
	elif id == "jacka_gron":
		g.box(Vector3(x, 1.47, t), Vector3(0.44, 0.82, 0.08), c)
		g.box(Vector3(x - 0.27, 1.45, t), Vector3(0.14, 0.78, 0.07), c)
		g.box(Vector3(x + 0.27, 1.45, t), Vector3(0.14, 0.78, 0.07), c)
		g.box(Vector3(x, 1.47, t + 0.045), Vector3(0.025, 0.8, 0.01), dark)
		g.box(Vector3(x, 1.86, t + 0.01), Vector3(0.3, 0.07, 0.09), ribbed)
		g.box(Vector3(x - 0.12, 1.18, t + 0.045), Vector3(0.14, 0.07, 0.01), ribbed)
		g.box(Vector3(x + 0.12, 1.18, t + 0.045), Vector3(0.14, 0.07, 0.01), ribbed)
	elif id == "skjorta_vit":
		g.box(Vector3(x, 1.45, t), Vector3(0.5, 0.8, 0.08), c)
		g.box(Vector3(x - 0.34, 1.4, t), Vector3(0.16, 0.7, 0.07), c)
		g.box(Vector3(x + 0.34, 1.4, t), Vector3(0.16, 0.7, 0.07), c)
		g.box(Vector3(x - 0.08, 1.84, t + 0.05), Vector3(0.12, 0.08, 0.05), ribbed)
		g.box(Vector3(x + 0.08, 1.84, t + 0.05), Vector3(0.12, 0.08, 0.05), ribbed)
		g.box(Vector3(x - 0.14, 1.6, t + 0.045), Vector3(0.14, 0.12, 0.01), ribbed)
		for yy in [1.7, 1.55, 1.4, 1.25]:
			g.box(Vector3(x, yy, t + 0.045), Vector3(0.03, 0.03, 0.01), dark)
	elif id == "troja_gra":
		g.box(Vector3(x, 1.47, t), Vector3(0.5, 0.7, 0.08), c)
		g.box(Vector3(x - 0.34, 1.42, t), Vector3(0.16, 0.7, 0.07), c)
		g.box(Vector3(x + 0.34, 1.42, t), Vector3(0.16, 0.7, 0.07), c)
		g.box(Vector3(x - 0.34, 1.06, t + 0.02), Vector3(0.16, 0.08, 0.09), ribbed)
		g.box(Vector3(x + 0.34, 1.06, t + 0.02), Vector3(0.16, 0.08, 0.09), ribbed)
		g.box(Vector3(x, 1.11, t + 0.02), Vector3(0.5, 0.08, 0.09), ribbed)
		g.box(Vector3(x, 1.82, t + 0.02), Vector3(0.24, 0.06, 0.09), ribbed)
		for yy in [1.3, 1.5]:
			g.box(Vector3(x, yy, t + 0.045), Vector3(0.44, 0.012, 0.01), ribbed)
	else:
		# A t-shirt: body, short sleeves, a collar and a hem band, with a print that tells the colours apart
		g.box(Vector3(x, 1.5, t), Vector3(0.5, 0.62, 0.08), c)
		g.box(Vector3(x - 0.34, 1.7, t), Vector3(0.2, 0.2, 0.08), c)
		g.box(Vector3(x + 0.34, 1.7, t), Vector3(0.2, 0.2, 0.08), c)
		g.box(Vector3(x, 1.82, t + 0.02), Vector3(0.16, 0.06, 0.09), ribbed)
		g.box(Vector3(x, 1.2, t + 0.045), Vector3(0.5, 0.06, 0.01), ribbed)
		if id == "tshirt_red":
			g.box(Vector3(x, 1.5, t + 0.045), Vector3(0.38, 0.05, 0.01), white)
		elif id == "tshirt_blue":
			g.box(Vector3(x, 1.52, t + 0.045), Vector3(0.12, 0.12, 0.01), white)
		else:
			g.box(Vector3(x, 1.3, t + 0.045), Vector3(0.5, 0.05, 0.01), dark)


## A cap or a pair of sneakers on the wall shelf, standing at `z` (0.9.56).
static func _shelf_good(g: Geo, id: String, x: float, z: float, c: Color) -> void:
	var dark: Color = Color("#2B2F36")
	if id == "kepsen":
		g.box(Vector3(x, 1.4, z), Vector3(0.3, 0.16, 0.26), c)
		g.box(Vector3(x, 1.36, z + 0.2), Vector3(0.3, 0.03, 0.16), c.darkened(0.12))
		g.box(Vector3(x, 1.49, z), Vector3(0.04, 0.03, 0.04), dark)
		g.box(Vector3(x, 1.42, z + 0.135), Vector3(0.1, 0.06, 0.01), Color("#F4F1E6"))
	else:
		g.box(Vector3(x, 1.36, z), Vector3(0.36, 0.06, 0.16), Color("#F4F4F4"))
		g.box(Vector3(x, 1.45, z), Vector3(0.34, 0.12, 0.15), c)
		g.box(Vector3(x - 0.02, 1.52, z + 0.01), Vector3(0.24, 0.02, 0.06), Color("#FFFFFF"))
		g.box(Vector3(x - 0.2, 1.42, z), Vector3(0.03, 0.1, 0.14), c.darkened(0.2))


## The jumpers folded in a pile on the table (0.9.56): three folds, each with a ribbed band and a cuff.
static func _fold_pile(g: Geo, base: Vector3, c: Color) -> void:
	var ribbed: Color = c.darkened(0.22)
	for k in 3:
		var y: float = base.y + float(k) * 0.11
		var dx: float = 0.03 if k % 2 == 0 else -0.03
		g.box(Vector3(base.x + dx, y + 0.055, base.z), Vector3(0.46, 0.1, 0.36), c)
		g.box(Vector3(base.x + dx, y + 0.108, base.z), Vector3(0.46, 0.025, 0.36), ribbed)
		g.box(Vector3(base.x + dx + 0.18, y + 0.06, base.z + 0.19), Vector3(0.1, 0.07, 0.02), ribbed)


## The colours of the books for sale, and of the ones you own (the bookshop, and your shelf at home).
const BOOK_COLOURS := {"lattlast": "#4D9DE0", "ordbok": "#2E7D4F", "sagobok": "#D9A441", "pocketbok": "#C0392B", "kokbok": "#E8A658"}
## The colours of the flowers for sale, and of the ones in your vase (the flower shop, and the vase at home).
const FLOWER_COLOURS := {"tulpaner": "#E63946", "rosor": "#C2185B", "solrosor": "#F2C230", "liljor": "#F2A7C3"}


## The bookshop (0.9.84): bookcases along the back and the right wall, a table with the books for sale and a price on
## each, and the counter with the till by the door. Its products are the books; the clerk sells them in talk.
static func _books(g: Geo, root: Node3D, products: Array) -> Vector3:
	var back: float = -_d * 0.5
	_bookcase(g, root, Vector3(-2.2, 0, back + 0.6), 0.0, 7.0, "BÖCKER", "books")
	_bookcase(g, root, Vector3(_w * 0.5 - 0.6, 0, -0.6), -PI * 0.5, 3.4, "", "")
	# The table in the middle, with the books stacked on it and a tag in front of each
	g.box(Vector3(-0.2, 0.8, 0.4), Vector3(6.0, 0.08, 1.2), Color("#A67C52"), true)
	for lx in [-2.9, 2.5]:
		var lf: float = lx
		g.box(Vector3(lf, 0.4, 0.4), Vector3(0.1, 0.8, 1.0), Color("#6B4A2E"))
	var i: int = 0
	for p in _only(products, "books"):
		var prod: Dictionary = p
		var id: String = String(prod.get("id", ""))
		var x: float = -2.6 + float(i) * 1.2
		var c: Color = Color(String(BOOK_COLOURS.get(id, "#4D9DE0")))
		g.box(Vector3(x, 0.9, 0.4), Vector3(0.5, 0.14, 0.36), c, true)
		g.box(Vector3(x + 0.03, 1.0, 0.4), Vector3(0.44, 0.1, 0.32), c.darkened(0.25))
		_tag(g, root, String(prod.get("name", "")), int(prod.get("price", 0)), Vector3(x, 1.08, 1.04), 0.0, 18)
		i += 1
	_counter(g, 2.2, 2.4, 3.6)
	_till(g, Vector3(3.6, 1.18, 2.0))
	return Vector3(3.6, 0, 1.0)


## The flower shop (0.9.84): shelves of vases on the back wall, a table of four buckets with a price on each, and the
## counter with the till by the door. Its products are the flowers; the clerk sells them in talk.
static func _flowers(g: Geo, root: Node3D, products: Array) -> Vector3:
	var back: float = -_d * 0.5
	var wood := Color("#9C7A54")
	for sy in [1.3, 2.0]:
		var sh: float = sy
		g.box(Vector3(0, sh, back + 0.3), Vector3(8.0, 0.06, 0.5), wood)
		for vx in [-3.6, -1.2, 1.2, 3.6]:
			var vf: float = vx
			g.box(Vector3(vf, sh + 0.17, back + 0.3), Vector3(0.3, 0.28, 0.3), Color("#7FB7D6"), true)
	# The table in the middle, with a bucket for each kind of flower
	g.box(Vector3(0, 0.85, 0.2), Vector3(8.0, 0.08, 1.0), wood, true)
	for lx in [-3.9, 3.9]:
		var lf: float = lx
		g.box(Vector3(lf, 0.42, 0.2), Vector3(0.1, 0.84, 0.9), Color("#6B4A2E"))
	var i: int = 0
	for p in _only(products, "flowers"):
		var prod: Dictionary = p
		var id: String = String(prod.get("id", ""))
		var x: float = -2.7 + float(i) * 1.8
		var c: Color = Color(String(FLOWER_COLOURS.get(id, "#E63946")))
		g.box(Vector3(x, 1.0, 0.2), Vector3(0.7, 0.3, 0.7), Color("#8E887C"), true)
		# A bunch: seven blooms in a ring of different heights, each on its own stem out of the bucket
		for k in 7:
			var a: float = TAU * float(k) / 7.0
			var bx: float = cos(a) * 0.13
			var bz: float = sin(a) * 0.13
			var by: float = 1.62 + float(k % 3) * 0.07
			g.box(Vector3(x + bx * 0.4, (1.15 + by) * 0.5, 0.2 + bz * 0.4), Vector3(0.025, by - 1.15, 0.025), Color("#3F7D4F"))
			g.box(Vector3(x + bx, by, 0.2 + bz), Vector3(0.17, 0.17, 0.17), c)
		_tag(g, root, String(prod.get("name", "")), int(prod.get("price", 0)), Vector3(x, 1.0, 0.74), 0.0, 18)
		i += 1
	_counter(g, 2.2, 2.4, 3.6)
	_till(g, Vector3(3.6, 1.18, 2.0))
	return Vector3(3.6, 0, 1.0)


## What you have bought for the home (0.9.84): your books stand on a shelf on the left wall, and your flowers in a vase on
## the dining table. Nothing is drawn for a thing you do not own.
static func _home_books_and_flowers(g: Geo, owned: Array) -> void:
	var books: Array = []
	var flowers: Array = []
	for id in owned:
		if BOOK_COLOURS.has(String(id)):
			books.append(String(id))
		elif FLOWER_COLOURS.has(String(id)):
			flowers.append(String(id))
	if not books.is_empty():
		var o := Vector3(-4.86, 0, -0.9)
		_lbox(g, o, PI * 0.5, 0.0, 1.0, 0.1, Vector3(1.5, 0.04, 0.24), Color("#8B5A3C"), true)
		for k in books.size():
			var hgt: float = 0.2 + float(k % 3) * 0.03
			var along: float = -0.5 + float(k) * 0.16
			_lbox(g, o, PI * 0.5, along, 1.02 + hgt * 0.5, 0.06, Vector3(0.12, hgt, 0.1), Color(String(BOOK_COLOURS[books[k]])))
	if not flowers.is_empty():
		var vase := Vector3(3.2, 0.93, -0.4)
		g.box(vase, Vector3(0.16, 0.3, 0.16), Color("#7FB7D6"), true)
		var offs: Array = [Vector3(-0.06, 0.2, -0.03), Vector3(0.07, 0.24, 0.02), Vector3(0.0, 0.3, -0.05), Vector3(-0.02, 0.27, 0.07)]
		for k in flowers.size():
			var off: Vector3 = offs[k % offs.size()]
			g.box(vase + off, Vector3(0.14, 0.14, 0.14), Color(String(FLOWER_COLOURS[flowers[k]])))


## A shop for things for your home: each one on show with its price.
static func _furniture(g: Geo, root: Node3D, products: Array) -> Vector3:
	var back: float = -_d * 0.5
	var prices: Dictionary = {}
	var names: Dictionary = {}
	for p in _only(products, "furniture"):
		var prod: Dictionary = p
		prices[String(prod.get("id", ""))] = int(prod.get("price", 0))
		names[String(prod.get("id", ""))] = String(prod.get("name", ""))
	# A plant, a painting, a rug, a floor lamp and a bookcase
	_plant(g, -5.0, -3.6, 1.2)
	_plate(g, Vector3(-2.8, 1.7, back + 0.11), 0.0, 1.3, 0.95, Color("#6B4A2E"))
	_plate(g, Vector3(-2.8, 1.7, back + 0.12), 0.0, 1.1, 0.75, Color("#E9B44C"))
	_plate(g, Vector3(-2.8, 1.55, back + 0.13), 0.0, 1.1, 0.4, Color("#4D9DE0"))
	g.box(Vector3(-0.6, 0.12, -3.4), Vector3(1.8, 0.24, 1.2), Color("#D9C7A3"), true)
	g.box(Vector3(-0.6, 0.26, -3.4), Vector3(1.6, 0.04, 1.0), Color("#4A7C8C"))
	g.box(Vector3(-0.6, 0.29, -3.4), Vector3(1.2, 0.02, 0.6), Color("#E3D5BC"))
	g.box(Vector3(1.4, 0.9, -3.8), Vector3(0.06, 1.8, 0.06), Color("#3A3A3A"))
	g.box(Vector3(1.4, 0.03, -3.8), Vector3(0.36, 0.06, 0.36), Color("#3A3A3A"), true)
	g.box(Vector3(1.4, 1.85, -3.8), Vector3(0.45, 0.35, 0.45), Color("#FFF2B3"))
	_bookcase(g, root, Vector3(-_w * 0.5 + 0.6, 0, 0.6), PI * 0.5, 1.8, "", "")
	var spots: Dictionary = {"vaxt": Vector3(-5.0, 2.2, back + 0.12), "tavla": Vector3(-2.8, 2.5, back + 0.12),
		"matta": Vector3(-0.6, 1.0, back + 0.12), "lampa": Vector3(1.6, 2.4, back + 0.12)}
	for id in spots:
		if names.has(id):
			_tag(g, root, String(names[id]), int(prices[id]), spots[id], 0.0, 22)
	if names.has("bokhylla"):
		_tag(g, root, String(names["bokhylla"]), int(prices["bokhylla"]), Vector3(-_w * 0.5 + 0.62, 2.45, 0.6), PI * 0.5, 22)
	_counter(g, -0.6, 2.6, 4.0)
	_till(g, Vector3(4.5, 1.18, -0.6))
	return Vector3(4.0, 0, -1.9)


## Any other shop: a counter and shelves of goods on the back wall.
static func _plain_shop(g: Geo, rng: RandomNumberGenerator) -> Vector3:
	var back: float = -_d * 0.5 + 0.3
	_counter(g, -1.6, 5.0)
	_till(g, Vector3(1.6, 1.18, -1.6))
	for k in 3:
		var y: float = 0.9 + float(k) * 0.6
		g.box(Vector3(0, y, back), Vector3(_w - 2.0, 0.08, 0.5), Color("#9C7A54"), true)
		# Real goods on the shelf (0.9.40), not coloured squares
		_goods_row(g, rng, Vector3(-(_w - 2.4) * 0.5, y + 0.04, back), Vector3(1, 0, 0), _w - 2.4, 0.2)
	return Vector3(0, 0, -2.6)
