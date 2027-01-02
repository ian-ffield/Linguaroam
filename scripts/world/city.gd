# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The city around the old town. Streets run on a grid with pavements, painted
## lanes and red bike lanes. Blocks of tall Gothenburg-style houses stand
## between them: pastel plastered facades, cornices, terracotta roofs, window
## frames, flower boxes, balconies and awnings over the shop doors. There are
## parks with trees, a tram line along the avenue, a river that runs east to
## west with bridges where the streets cross it, and shops, cafés and flats you
## can walk into (press F at a door).
##
## It is built in chunks as you walk. Each chunk is merged into a few meshes,
## and building is spread over frames (BUDGET_MS per frame), so a slow computer
## only stalls for a moment instead of freezing at start-up. Chunks you leave
## behind are freed again.
extends Node3D

const Geo := preload("res://scripts/world/geo.gd")
const Mat := preload("res://scripts/world/materials.gd")
const MetroScript := preload("res://scripts/world/metro.gd")
const Facade := preload("res://scripts/world/facade.gd")
const CarModel := preload("res://scripts/world/car_model.gd")

const PITCH := 50.0           # from one street centre to the next
const ROAD := 10.0             # street width
const WALK := 3.0              # pavement width on each side of a street
const BLOCK_START := 8.0       # from a street centre to a house block: ROAD / 2 + WALK
const BLOCK := 34.0            # width of a house block: PITCH - 2 * BLOCK_START
const LIMIT := 8               # the grid runs from -8 to +8 pitches (about ±400 m)
const CHUNK := 4               # a chunk is 4 x 4 blocks
const CHUNK_SIZE := 200.0      # CHUNK * PITCH
const CHUNK_MIN := -2
const CHUNK_MAX := 1
const AVENUE_K := -3           # the tram avenue is the street at z = -150
const AVENUE_Z := -150.0
# Two blocks just south of the old town hold a petrol station and a charging station
const FUEL_BLOCK := Vector2i(1, 1)
const CHARGE_BLOCK := Vector2i(-2, 1)
# The hospital (Sjukhuset) stands on the block north of the railway, east of the old town. Going to
# hospital (see main.gd) puts you at its door.
## 0.9.36: the hospital moved north of the railway (it was on block (0, 1), past the tracks).
## 0.9.38: it moved from block (2, 0), which the starter home needs, to block (3, 0). The bike shop moved
## from (3, 0) to (4, 0). Both starter blocks stay north of the rails, reached from the street at z = 0.
const HOSPITAL_BLOCK := Vector2i(3, 0)
const TOWN := Rect2(-72, -78, 144, 132)     # the hand-built old town (see world.gd)
# The two car parks beside the bridge, at the end of the z -50 street (world.gd _build_dead_end_lot): their x ranges,
# and their z range. Passers-by turn back at their edge (traffic.gd), as they do at the old town.
const CAR_PARK_X := [Vector2(-90.0, -57.0), Vector2(57.0, 90.0)]
const CAR_PARK_Z := Vector2(-57.0, -42.0)
const RIVER_Z0 := -74.0        # the river: south bank
const RIVER_Z1 := -58.0        # the river: north bank
const RIVER := Rect2(-420, -74, 840, 16)
const RIVER_BED := -2.4         # the river bed: the water lies on it, about 2.4 m under the banks
const RIVER_WATER := -0.9       # the water surface (waves move it by about 0.2 m either way)
# The north ramp is this long. It climbs over the cross street at z -50 (an overpass with room
# underneath), so the street never runs into the slope.
const BRIDGE_PAD := 27.0
# The south ramp is shorter: it starts at the far kerb of the cross street at z -100 (ground level),
# so cars on that street never meet the deck.
const RAMP_SOUTH := 21.0
const DECK_TOP := 5.4          # the bridge deck is this high above the water: the ferry sails under it
# Each bridge has a sloped path up from the grass on each outer side, from the ramp foot (SIDE_PATH_END, where the
# deck is level with the ground) out to SIDE_PATH_FROM. Its guardrail is left out there, so the path reaches the
# pavement (QA round 11: the deck edge was 0.72 m high with no way up from the grass). Only the sides listed in
# SIDE_PATH_OPEN get a path: the walk audit's map of each bridge's outer side (addendum 12) shows open ground there.
# Every other side has a wall, fence or building against the pavement or on the path's grass, so it keeps its guardrail.
const SIDE_PATH_FROM := -42.0
const SIDE_PATH_END := -31.0
const SIDE_PATH_SLOPE := 0.2   # the same grade as the ramp itself (5.4 m over 27 m)
# [street index, side] pairs with a clear footprint for a path (side -1 west, 1 east)
const SIDE_PATH_OPEN := [
	[2, -1.0],                                            # the Vallgatan bridge's west side (addendum 10)
	[-5, 1.0], [-4, -1.0], [-2, 1.0], [-1, -1.0],
	[0, -1.0], [0, 1.0], [1, -1.0], [1, 1.0],
	[2, 1.0], [3, -1.0], [3, 1.0], [4, -1.0], [4, 1.0],   # the bridge corners cleared for them (addendum 14)
	[-7, -1.0], [-6, -1.0], [-5, -1.0], [-3, -1.0], [-2, -1.0], [5, -1.0], [7, -1.0],   # addendum 16, west sides
	[-7, 1.0], [-6, 1.0], [-4, 1.0], [-3, 1.0], [-1, 1.0], [6, 1.0], [7, 1.0],   # addendum 16, east sides
	[5, 1.0], [6, -1.0],   # addendum 18: the skyscraper block's two corners, with the podium's north corners open
	[8, -1.0],   # addendum 20: west of Björkgatan, where the houses meet the bridge's corner
]
const PLATE_BLUE := Color("#1F4E8C")
const LAWN := Color("#8CC47A")
const PATH_C := Color("#C9B99A")
const BENCH_C := Color("#8B5A3C")
const STONE := Color("#B9B2A6")
const WATER_C := Color("#4D9DE0")
## Swedish street names: one list for streets that run east-west, one for north-south.
const STREETS_EW := ["Storgatan", "Kungsgatan", "Västra Vägen", "Parkgatan", "Hamngatan", "Brogatan",
	"Nygatan", "Sjögatan", "Linnégatan", "Vasagatan", "Bergsgatan", "Skolgatan"]
const STREETS_NS := ["Drottninggatan", "Östra Allén", "Vallgatan", "Ringgatan", "Tegnérgatan",
	"Furugatan", "Ekgatan", "Lindgatan", "Björkgatan", "Älvsborgsgatan", "Lilla Gatan", "Kvarnbygatan"]
const BUDGET_MS := 4.0         # building time per frame
const FLOOR_H := 3.2
const FACADES := ["#F6E7CB", "#F2D49B", "#EFD0A8", "#E9E2D0", "#EFA98A", "#D9957E", "#CFE3BE", "#F6DC7A", "#8C3A2B"]
const FACADES_INNER := ["#F6E7CB", "#F2D49B", "#EFD0A8", "#E9E2D0", "#F7F3EA"]
const AWNINGS := ["#E4572E", "#F3A712", "#4C9F70", "#3C7DBE", "#F7F3E8"]
const FLOWERS := ["#E84A7A", "#F6C453", "#FF8FA3", "#B07CD8"]
const ROOF := Color("#B5573A")         # terracotta tiles
const GLASS := Color("#9FD3EB")
const FRAME := Color("#FFFDF7")
const WOOD := Color("#8A5A3B")
const DOOR := Color("#5A3E2B")
const PLAY_SAND := Color("#E8D08A")
const PLAY_RED := Color("#E63946")
const PLAY_YELLOW := Color("#F6C453")
const PLAY_BLUE := Color("#2E86DE")
const ALLEY_GAP := 2.4          # the lane between two houses, where there is one
const ALLEY_CHANCE := 0.35      # the chance a house gap is a lane rather than none
const ALLEY_GROUND := Color("#8C8A84")
const WHEEL := Color("#2B2B2B")
const BIN := Color("#2F5D50")
const BIKE_COLOURS := ["#E63946", "#2E86DE", "#F6C453", "#2A9D8F", "#5B6572"]
const MOUND_R := 3.4            # a park mound: its base radius, its top radius, and its height
const MOUND_TOP := 1.6
const MOUND_H := 1.1            # 0.9.30: was 0.55, a real hill to walk up
const KERB_SPOT_X := 5.55       # the kerb-side strip where a WC stands: its centre, this far from the street's centre (see kerb_spot)
## Street parking (0.9.95): in the middle of some block sides, the bike lane gives way to a row of parked cars, two bays
## long. The cars stand at PARK_ROAD from the street's centre, and a cyclist rides at PARK_BIKE, between the moving cars and them.
const PARK_RUN := 12.0          # a row of parked cars: its length along the street, in the middle of the block side
const PARK_RAMP := 3.0          # a cyclist moves over this far before and after a row
const PARK_ROAD := 4.2          # a parked car's centre from the street's centre
const PARK_BIKE := 2.85         # a cyclist past a row of parked cars rides here
const PARK_PERCENT := 35        # the share of block sides that have a row
const PARK_TAKEN := 70          # the share of bays with a car in them
const GARAGE_BLOCK := Vector2i(2, 1)   # the parking garage (P-hus), on a house block in the city
const PARK_STYLES := 6          # how many park layouts there are (see _park)
const PLAY_VARIANTS := 3        # how many playground designs there are (see _playground)
const STATUE_KINDS := 5         # how many statues there are (see _statue)
const STATUE_NAMES := ["Flickan med boken", "Hästen", "Fågeln", "Vattenbäraren", "Skalden"]
const LAWN_DARK := Color("#7DB86B")
## Offsets (m) of the north-south streets, by street index; a street not listed is on the grid.
const X_SHIFT := {-8: 3.0, -7: -1.0, -5: 1.0, -4: 2.0, -3: -1.0, 2: 2.0, 3: -2.0, 4: -1.0, 5: -1.0, 7: 1.0, 8: 4.0}
## Offsets (m) of the east-west streets, by street index; a street not listed is on the grid.
const Z_SHIFT := {-8: -1.0, -7: -3.0, -6: -3.0, -5: -2.0, -4: -2.0, 3: 2.0, 4: 4.0, 5: 4.0, 6: 4.0, 7: 3.0, 8: 4.0}

## Special blocks (0.9.27): a block that is not houses, a park or a station has one of these kinds.
## block_kind reads this table, and so does the map (scripts/ui/city_plan.gd).
const SPECIAL_BLOCKS := {
	Vector2i(-6, -4): "uni_hall", Vector2i(-5, -4): "uni_library", Vector2i(-5, -5): "uni_quad",
	Vector2i(-6, -5): "uni_science", Vector2i(4, 3): "mall", Vector2i(-5, 2): "dealer",
	Vector2i(5, -4): "track", Vector2i(-7, -3): "creek", Vector2i(6, 5): "forest",
	Vector2i(3, -3): "office", Vector2i(-5, -1): "church", Vector2i(1, -6): "memorial",
	# 0.9.39: four small squares spread over the city, each a reason to walk over and look around
	Vector2i(-6, -3): "minicentrum", Vector2i(4, -5): "minicentrum", Vector2i(6, 3): "minicentrum",
	Vector2i(-2, 7): "minicentrum",
	# 0.9.39: three skyscrapers, one east, one centre-south and one west, on blocks 34 to 36 m square
	Vector2i(5, -1): "skyscraper", Vector2i(3, 1): "skyscraper", Vector2i(-3, 1): "skyscraper",
}
## The four mini centrums (0.9.39): each square's name, and the two things its kiosk sells (café items in life.json).
const MINI_NAMES := {Vector2i(-6, -3): "Lindtorget", Vector2i(4, -5): "Kvarntorget",
	Vector2i(6, 3): "Blomtorget", Vector2i(-2, 7): "Solvikstorget"}
const MINI_SELLS := {Vector2i(-6, -3): ["lask", "glass"], Vector2i(4, -5): ["kaffe", "kanelbulle"],
	Vector2i(6, 3): ["te", "gronsallad"], Vector2i(-2, 7): ["fika", "pizza"]}
const SB_PAVING := Color("#A8A193")
const SB_STONE_LIGHT := Color("#E8DCC4")
const SB_STONE_DARK := Color("#CDBF9F")
const SB_BRICK := Color("#A65A3F")
const SB_GLASS := Color("#2F4858")
const SB_GLASS_LINE := Color("#3D5A6B")
const SB_GLASS_SCI := Color("#6F9DB8")
const SB_GLASS_SHOP := Color("#A9D3E6")
const SB_GLASS_OFFICE := Color("#7FA6BF")
const SB_GLASS_CHURCH := Color("#8FB3C9")
const SB_MALL := Color("#C9C2B4")
const SB_STEEL := Color("#D9DEE4")
const SB_CONCRETE := Color("#B9C7D1")
const SB_CHURCH := Color("#D9CFBD")
const SB_SLATE := Color("#4A5566")
const SB_GRAVE := Color("#B9B2A6")
const SB_TRACK := Color("#C4553B")
const SB_WATER := Color("#4D9DE0")
const SB_BANK := Color("#B9B2A6")
const SB_REED := Color("#6E8B3D")
const SB_WOOD := Color("#8A5A3B")
const SB_CAR := ["#E63946", "#2E86DE", "#F2F2F2", "#2B2B2B", "#C0C0C0", "#3E8E4E", "#F6C453"]
const SB_PENNANT := ["#F6C453", "#E63946", "#2E86DE"]
const ARCH_BRICK := ["#A65A3F", "#9C4A36", "#B26A4C"]
const ARCH_ART := ["#A8D5BA", "#BFE3D0", "#9ED2C6"]
const ARCH_CONCRETE := ["#E4E2DC", "#D6D4CD"]
const ARCH_GLASS := ["#6E97B4", "#5F8A9F"]
const ARCH_TIMBER := ["#F3E6C8", "#EFDDB5"]
const BIRCH_BARK := Color("#EDE8DF")   # birch trunks are white, with dark bands
const BIRCH_MARK := Color("#3B3B3B")
const BRASS := Color("#B98B3C")        # plaques and the book in a statue's hand
const FLAG_BLUE := Color("#006AA7")    # the Swedish flag
const FLAG_YELLOW := Color("#FECC00")
const SOIL := Color("#5B4030")
const ROPE := Color("#C9B37E")
const SIGN_FONTS := ["res://assets/fonts/FreeSerifBold.ttf", "res://assets/fonts/FreeSerifItalic.ttf",
	"res://assets/fonts/FreeMono.ttf"]
const PLATE_PIXEL := 0.0072     # metres per pixel of lettering on signs and plates
const GOLD_LEAF := Color("#E3B84F")     # gold lettering, as on an old shop window
const SIGN_DARK := Color("#23262B")     # the dark fascia behind gold lettering
const ASPHALT := Color("#4A4D55")
const KERB := Color("#D6D0C2")         # pavement and kerb
const PAINT := Color("#F2F0EA")        # white road paint
const BIKE_LANE := Color("#B83A2E")    # red bike lane
const PAINT_Y := 0.092                 # paint sits just above the asphalt
const BAY_LINE_LIFT := 0.02            # parking-bay lines sit 2 cm above the bike lane they overlap (past the 16 mm flicker limit)
const RAIL := Color("#9A9AA0")
const POLE := Color("#2F2F2F")
const LAMP_C := Color("#FFF1C1")     # street light glass
const WIRE := Color("#2F2F2F")
## Traffic lights. A junction with zebras has a pole on each corner. The states of a light:
const GREEN := 0
const AMBER := 1
const RED := 2
## Red and amber together: the Swedish signal that comes before green. Cars must stop for it.
const RED_AMBER := 3
## Seconds in one cycle. Each road runs the same pattern: green 0-12, amber 12-14, red 14-30, then red
## with amber 30-32 (the Swedish signal before green). The road along z (axis 1) runs half a cycle
## behind the road along x (axis 0), so the two take turns. A junction with an odd grid parity runs
## half a cycle behind the others too, so neighbouring junctions take turns as well.
const SIGNAL_CYCLE := 32.0
const SIGNAL_OFF := 5.4          # a pole stands this far out from a junction's centre, on each street
const LAMP_CHANNELS := 10        # per light group: 6 traffic lamps (axis, colour), 4 walk lights (crossed axis, stop or walk)
const LAMP_ON := ["#3DDC84", "#FFB020", "#FF3B30"]     # green, amber, red when lit
const LAMP_OFF := ["#15402A", "#4A3A14", "#4A1A17"]    # the same colours when dark
const SIDE_N := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
const SIDE_T := [Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, 1)]
# Bridge corners (addendum 14, extended in addendum 16): on the block row beside the river, a corner of BRIDGE_CORNER_W
# metres by BRIDGE_CORNER_D metres next to each bridge side listed in BRIDGE_CORNER_SIDES has no houses, so a sloped path
# can come up from the grass there. Only the corners of those sides are cleared. Lots inside these corners are still
# drawn (into a scratch Geo), so the random sequence, and every other house, stays the same.
# [street index, side] pairs, the same as SIDE_PATH_OPEN: the five from addendum 14, then the 14 from addendum 16.
const BRIDGE_CORNER_SIDES := [
	[2, 1.0], [3, -1.0], [3, 1.0], [4, -1.0], [4, 1.0],
	[-7, -1.0], [-6, -1.0], [-5, -1.0], [-3, -1.0], [-2, -1.0], [5, -1.0], [7, -1.0],
	[-7, 1.0], [-6, 1.0], [-4, 1.0], [-3, 1.0], [-1, 1.0], [6, 1.0], [7, 1.0],
	[8, -1.0],
]
const BRIDGE_CORNER_W := 14.0     # the path's grass end at the ramp's far edge (z -42) is 11.5 m out from the pavement
const BRIDGE_CORNER_D := 12.0
const MARKET_HOUSE_DEPTH_MAX := 13.0   # the deepest house (_build_block draws depths of 10 to 13 m): the markets stand by it
# The bridge-corner markets (addendum 22)
const MARKET_PRODUCE := ["#E84A3A", "#F3A712", "#4C9F70", "#E8C547", "#9CC85A"]
const MARKET_SHIRTS := ["#E84A3A", "#3C7DBE", "#4C9F70", "#F3A712", "#8E44AD", "#F6F3EA"]
const MARKET_SKIN := Color("#D9A783")
const MARKET_HAIR := Color("#3B2A1F")
const MARKET_TROUSERS := Color("#3B3B4F")
const MARKET_POST := Color("#6B5A4A")
const MARKET_TARP := Color("#3C7DBE")
const MARKET_GUITAR := Color("#8A4B2A")
const MARKET_AMP := Color("#2B2B2B")
const MARKET_CASE := Color("#C9B28A")

## The businesses behind the doors in the city blocks: the name of the kind of place
## (definite form), its English name and the service it gives (see data/sv/life.json).
## Each business is also named after its owner, so no two signs read the same.
## Each entry: sign name, English name, service, and (optionally) the room kind inside (interior.gd).
## Bakeries and pharmacies have rooms of their own (0.9.36); the others use their service's room.
const SHOP_KINDS := {
	"shop": [["Bageriet", "bakery", "food", "bakery"], ["Bokhandeln", "bookshop", "books"],
		["Blomsterbutiken", "flower shop", "flowers"], ["Secondhandbutiken", "second-hand shop", "clothes"],
		["Möbelhuset", "furniture shop", "furniture"],
		["Apoteket", "pharmacy", "pharmacy", "pharmacy"], ["Livsbutiken", "grocery", "food"], ["Frisörsalongen", "hair salon", "salon"]],
	"cafe": [["Kaféet", "café", "cafe"], ["Pizzerian", "pizzeria", "restaurant", "cafe"], ["Fikarummet", "coffee break café", "cafe"]],
}

## The owners' names on the signs.
const SHOP_OWNERS := ["Solbacken", "Ugglan", "Lillan", "Rosen", "Ekbacken", "Fyren", "Kanel", "Tallen",
	"Björken", "Gläntan", "Bron", "Stjärnan", "Rönnen", "Violen", "Älgen", "Svalan", "Kullen", "Nyckeln",
	"Pumpen", "Kvarnen", "Lyckan", "Sjöblicken", "Snöret", "Hallon", "Tiden", "Mårten", "Berit", "Gunnel", "Nils", "Ingrid"]

## Colours for the sign boards.
const SIGN_BOARDS := ["#2E6F40", "#8C2F39", "#1D3557", "#E9C46A", "#F4A261", "#264653", "#6D597A",
	"#9E5263", "#2F6E96", "#F7F3E8", "#5C4033"]   # QA cycle 9 (C-02): the rose and blue were 4.05 and 4.48:1 with the ink; now 5.37 and 5.44:1

## How far the city is built around you, in chunks (set by the graphics level).
var radius := 2
## How finely the houses are built (see facade.gd): 0 on Low, 1 on Medium, 2 on High and Ultra.
## Only the chunks next to you get it; chunks further off are built at 0 and rebuilt finer
## when you come near, so most of the city stays cheap.
var detail := 1

var _chunks: Dictionary = {}       # Vector2i -> Node3D (a built chunk)
var _chunk_doors: Dictionary = {}  # Vector2i -> Array of doors
var _known_doors: Dictionary = {}  # Vector2i -> Array of doors of every chunk built so far, kept for the city map (0.9.52)
var _known_list: Array = []        # all of _known_doors in one list, rebuilt only when a chunk is finished (0.9.54)
var _known_stale := true
var _loaded_list: Array = []       # all of _chunk_doors in one list (see loaded_doors, 0.9.75)
var _loaded_stale := true
var _chunk_seats: Dictionary = {}  # Vector2i -> Array of park bench seats (see _park)
var _chunk_play: Dictionary = {}   # Vector2i -> Array of playground rects (see _park)
var _chunk_detail: Dictionary = {} # Vector2i -> the detail a chunk was built at
var _job: Dictionary = {}          # the chunk being built, a little per frame
var _t := 0.0
var _lamp_mats: Array = []         # the lamp materials, 2 groups x LAMP_CHANNELS
var _lamp_on: Array = []           # whether each of those is lit now


## The bridge-corner stalls you can buy from or sell to (E at the counter): tag -> {action, id, pos, reach}. Filled as the
## corners are built, and read by world.gd (nearest_street_thing), so a stall that is streamed in again is the same one.
var market_stalls: Dictionary = {}


func setup() -> void:
	# An invisible wall around the whole city, so you cannot walk off the map
	_wall(Vector3(-420, 6, 0), Vector3(4, 12, 900))
	_wall(Vector3(420, 6, 0), Vector3(4, 12, 900))
	_wall(Vector3(0, 6, -420), Vector3(900, 12, 4))
	_wall(Vector3(0, 6, 420), Vector3(900, 12, 4))
	_build_river_walls()


## Called every frame with where the player is (or where to return to, while
## inside a building). Loads the nearby chunks and frees the far ones.
func update_stream(anchor: Vector3, delta: float) -> void:
	_t += delta
	var centre := Vector2i(clampi(floori(anchor.x / CHUNK_SIZE), CHUNK_MIN, CHUNK_MAX),
		clampi(floori(anchor.z / CHUNK_SIZE), CHUNK_MIN, CHUNK_MAX))
	var want := _wanted(centre)
	for key in _chunks.keys():
		if maxi(absi(key.x - centre.x), absi(key.y - centre.y)) > radius + 1:
			_drop_chunk(key)
	if not _job.is_empty() and not want.has(_job["key"]):
		_job = {}
	if _job.is_empty():
		for key in want:
			var ring: int = maxi(absi(key.x - centre.x), absi(key.y - centre.y))
			var wanted: int = detail if ring <= 1 else 0
			if not _chunks.has(key) or int(_chunk_detail.get(key, 0)) < wanted:
				_start_job(key, wanted)
				break
	_step_job()
	_update_lights()


func _drop_chunk(key: Vector2i) -> void:
	_chunks[key].queue_free()
	_chunks.erase(key)
	_chunk_doors.erase(key)
	_loaded_stale = true
	_chunk_seats.erase(key)
	_chunk_play.erase(key)
	_chunk_detail.erase(key)


## The graphics level changed: the city is built again at the new level of detail.
func set_detail(d: int) -> void:
	if d == detail:
		return
	detail = d
	_job = {}
	for key in _chunks.keys():
		_drop_chunk(key)


## Every door of the city chunks that are built now. Rebuilt only when a chunk is built or dropped (0.9.75): the minimap
## asks for it every frame. Callers only read it, so do not change the array you are given.
func loaded_doors() -> Array:
	if _loaded_stale:
		_loaded_list = []
		for key in _chunk_doors:
			_loaded_list.append_array(_chunk_doors[key])
		_loaded_stale = false
	return _loaded_list


## Every door of every chunk built so far in this game, including the ones streamed away again.
## The city map uses these, so the shops you have passed stay on it (0.9.52).
## The doors of every chunk built so far. The list is kept until a chunk changes, and the map asks
## for it every frame, so do not change the array you are given.
func known_doors() -> Array:
	if _known_stale:
		_known_list = []
		for key in _known_doors:
			_known_list.append_array(_known_doors[key])
		_known_stale = false
	return _known_list


## Where the starter bike shop stands, for the city map, before its block is built (0.9.59). It is the first lot on
## the street side of block (4, 0), and that lot's width is random, so the point is about a metre from its door.
func starter_bike_place() -> Vector3:
	var rect := block_rect(4, 0)
	return Vector3(rect.position.x + 5.0, 0.0, rect.position.y - 0.7)


## The park benches of the loaded chunks, as [{pos, taken}]. A passer-by sitting on one has `taken` set.
func loaded_seats() -> Array:
	var out: Array = []
	for key in _chunk_seats:
		out.append_array(_chunk_seats[key])
	return out

## The playgrounds of the loaded chunks, as Rect2s of the ground the children play on.
func loaded_playgrounds() -> Array:
	var out: Array = []
	for key in _chunk_play:
		out.append_array(_chunk_play[key])
	return out


# ------------------------------------------------------------ chunk building

func _wanted(centre: Vector2i) -> Array:
	var out: Array = []
	for r in range(0, radius + 1):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var key := centre + Vector2i(dx, dz)
				if key.x >= CHUNK_MIN and key.x <= CHUNK_MAX and key.y >= CHUNK_MIN and key.y <= CHUNK_MAX:
					out.append(key)
	return out


func _start_job(key: Vector2i, job_detail: int) -> void:
	var blocks: Array = []
	for i in range(key.x * CHUNK, key.x * CHUNK + CHUNK):
		for j in range(key.y * CHUNK, key.y * CHUNK + CHUNK):
			blocks.append(Vector2i(i, j))
	var g: Geo = Geo.new()
	var parked: Geo = Geo.new()      # parked cars and the car park, drawn flat and solid (0.9.95)
	var plates: Array = []
	_roads(g, key, parked, plates)
	var lamps: Array = []
	for i in 2 * LAMP_CHANNELS:
		lamps.append(Geo.new())
	_signals(g, lamps, key)
	var glass: Geo = Geo.new()
	var panes: Geo = Geo.new()
	_job = {"key": key, "blocks": blocks, "geo": g, "glass": glass, "panes": panes, "lamps": lamps, "doors": [], "parks": {"seats": [], "play": []},
		"canopy": [], "plates": plates, "lots": [], "detail": job_detail, "parked": parked}


func _step_job() -> void:
	if _job.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var budget := int(BUDGET_MS * 1000.0)
	var blocks: Array = _job["blocks"]
	var lots: Array = _job["lots"]
	var g: Geo = _job["geo"]
	# A block is laid out first (its streets, parks, doors and signs), which queues its houses.
	# The houses are then built one at a time, so no single frame carries a whole block.
	while Time.get_ticks_usec() - t0 < budget:
		if not lots.is_empty():
			var lot: Dictionary = lots.pop_back()
			Facade.house(g, _job["panes"], _job["glass"], lot)
		elif not blocks.is_empty():
			var b: Vector2i = blocks.pop_back()
			_build_block(g, _job["glass"], _job["parks"], _job["doors"], _job["canopy"], _job["plates"], b.x, b.y)
		else:
			break
	if blocks.is_empty() and lots.is_empty():
		_finish_job()


func _finish_job() -> void:
	var key: Vector2i = _job["key"]
	if _chunks.has(key):
		_chunks[key].queue_free()      # a coarse chunk makes way for its finer version
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [key.x, key.y]
	add_child(root)
	var g: Geo = _job["geo"]
	g.attach(root, Mat.facade())      # walls with their courses (0.9.52)
	var glass: Geo = _job["glass"]
	glass.attach(root, Mat.glass())
	var panes: Geo = _job["panes"]
	panes.attach(root, Mat.window_panes())
	var parked: Geo = _job["parked"]
	parked.attach(root, Mat.vertex_colored(false))
	if _lamp_mats.is_empty():
		_make_lamp_mats()
	var lamps: Array = _job["lamps"]
	for i in lamps.size():
		var lamp_geo: Geo = lamps[i]
		lamp_geo.attach(root, _lamp_mats[i])
	_add_canopy(root, _job["canopy"])
	_add_plates(root, _job["plates"])
	_chunks[key] = root
	_chunk_doors[key] = _job["doors"]
	_loaded_stale = true
	_known_doors[key] = _job["doors"]
	_known_stale = true
	_chunk_seats[key] = _job["parks"]["seats"]
	_chunk_play[key] = _job["parks"]["play"]
	_chunk_detail[key] = int(_job["detail"])
	_job = {}


# ------------------------------------------------------------------- streets

## The street offsets are in the tables above. A street sits on its grid line (PITCH times its index), moved
## by its offset. `d` 0 is the streets that run along z (their x positions), 1 the streets that run along x
## (their z positions). Every position in the city goes through these helpers, never through PITCH alone.
static func line_of(d: int, k: int) -> float:
	var table: Dictionary = Z_SHIFT if d == 1 else X_SHIFT
	return float(k) * PITCH + float(table.get(k, 0.0))

static func line_x(i: int) -> float:
	return line_of(0, i)

static func line_z(j: int) -> float:
	return line_of(1, j)

## The house block between street i and street i + 1 (along x) and street j and j + 1 (along z),
## inside the pavements. Its width and depth follow the streets, so blocks differ a little in size.
static func block_rect(i: int, j: int) -> Rect2:
	var x0 := line_x(i) + BLOCK_START
	var z0 := line_z(j) + BLOCK_START
	return Rect2(x0, z0, line_x(i + 1) - BLOCK_START - x0, line_z(j + 1) - BLOCK_START - z0)

## The index of the first street on axis `d` whose line lies beyond `pos`.
static func first_line_after(d: int, pos: float) -> int:
	var k := floori(pos / PITCH) - 2
	while line_of(d, k) <= pos:
		k += 1
	return k

## The index of the grid cell (block) that `pos` lies in on axis `d`: between street k and street k + 1.
static func cell_of(d: int, pos: float) -> int:
	return first_line_after(d, pos) - 1

## Streets of one chunk. Streets that run through the old town are skipped
## (the town has its own roads).
func _roads(g: Geo, key: Vector2i, parked: Geo, plates: Array) -> void:
	var x_lo := float(key.x * CHUNK) * PITCH
	var x_hi := x_lo + CHUNK_SIZE
	var z_lo := float(key.y * CHUNK) * PITCH
	var z_hi := z_lo + CHUNK_SIZE
	# Each street line is built once. A chunk builds the lines it starts (k from key * CHUNK up to, not including,
	# the next chunk's first line), and the top line only in the last chunk, where no chunk above builds it.
	# The old loops ran to and including the next chunk's first line, so every seam street was laid twice (class 4).
	var z_end := key.y * CHUNK + CHUNK + (1 if key.y == CHUNK_MAX else 0)
	for k in range(key.y * CHUNK, z_end):
		var z := line_z(k)
		for seg in _outside_town(x_lo, x_hi, z, true):
			_street(g, seg.x, seg.y, z, true, k == AVENUE_K, k, parked, plates)
	var x_end := key.x * CHUNK + CHUNK + (1 if key.x == CHUNK_MAX else 0)
	for k in range(key.x * CHUNK, x_end):
		var x := line_x(k)
		for seg in _outside_town(z_lo, z_hi, x, false):
			_street(g, seg.x, seg.y, x, false, false, k, parked, plates)
	# 0.9.38: the bridge stubs' last stretch, from the bridge's north end (z -31) to the E-W road's edge (z -5),
	# is paved for pedestrians, not asphalt (the stub asphalt stops at z -31, see _outside_town). The E-W road
	# (z -5 to 5) is the town's own road, so the paving must not run onto it (class 3).
	for x in [-50.0, 50.0]:
		if x >= x_lo and x < x_hi and z_lo <= -31.0 and z_hi >= -5.0:
			g.box(Vector3(x, 0.07, -18.0), Vector3(10.0, 0.04, 26.0), KERB)
			# 0.9.60: a kerb step where the bridge's asphalt meets this paving, so the road ends in an edge, not a colour
			g.box(Vector3(x, 0.07, -31.0), Vector3(10.0, 0.14, 0.6), KERB)


## The traffic lights and walk lights of the junctions in this chunk. Each junction the people may
## cross gets a pole on every corner: a traffic head facing each street, and a walk light facing each
## crossing. The lamps are meshes of their own, so `_update_lights` can colour them as the lights change.
func _signals(g: Geo, lamps: Array, key: Vector2i) -> void:
	for xi in range(key.x * CHUNK, key.x * CHUNK + CHUNK):
		for zi in range(key.y * CHUNK, key.y * CHUNK + CHUNK):
			if not crossable(xi, zi):
				continue
			var base := posmod(xi + zi, 2) * LAMP_CHANNELS
			var cx := line_x(xi)
			var cz := line_z(zi)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_corner_signal(g, lamps, base, cx + sx * SIGNAL_OFF, cz + sz * SIGNAL_OFF, sx, sz)


## One corner pole of a light. Its x face carries the head for traffic along x, and the walk light for
## the crossing of the z street; its z face carries the head for traffic along z, and the walk light for
## the crossing of the x street. The lamps are numbered as in `_lamp_lit`.
func _corner_signal(g: Geo, lamps: Array, base: int, px: float, pz: float, sx: float, sz: float) -> void:
	g.box(Vector3(px, 2.15, pz), Vector3(0.16, 4.3, 0.16), POLE, true)
	g.box(Vector3(px + sx * 0.17, 3.85, pz), Vector3(0.18, 1.3, 0.44), SIGN_DARK)
	g.box(Vector3(px, 3.85, pz + sz * 0.17), Vector3(0.44, 1.3, 0.18), SIGN_DARK)
	g.box(Vector3(px + sx * 0.14, 2.45, pz), Vector3(0.14, 0.52, 0.3), SIGN_DARK)
	g.box(Vector3(px, 2.45, pz + sz * 0.14), Vector3(0.3, 0.52, 0.14), SIGN_DARK)
	for k in 3:
		var y := 3.85 + 0.37 * float(k - 1)       # green lowest, red highest
		var x_lamp: Geo = lamps[base + k]
		x_lamp.box(Vector3(px + sx * 0.27, y, pz), Vector3(0.05, 0.27, 0.27), Color.WHITE)
		var z_lamp: Geo = lamps[base + 3 + k]
		z_lamp.box(Vector3(px, y, pz + sz * 0.27), Vector3(0.27, 0.27, 0.05), Color.WHITE)
	for w in 2:
		var wy := 2.6 - 0.3 * float(w)            # the stop man above the walk man
		var x_walk: Geo = lamps[base + 8 + w]
		x_walk.box(Vector3(px + sx * 0.22, wy, pz), Vector3(0.04, 0.2, 0.2), Color.WHITE)
		var z_walk: Geo = lamps[base + 6 + w]
		z_walk.box(Vector3(px, wy, pz + sz * 0.22), Vector3(0.2, 0.2, 0.04), Color.WHITE)


## The parts of the range [a, b] of a street at `fixed` that lie outside the
## old town. `horizontal` means the street runs along x.
func _outside_town(a: float, b: float, fixed: float, horizontal: bool) -> Array:
	var band_lo := TOWN.position.y if horizontal else TOWN.position.x
	var band_hi := TOWN.end.y if horizontal else TOWN.end.x
	# A vertical street through the old town's band still runs over the river: the town's cut
	# starts at the north end of the bridge, so the deck and its ramps are not left out
	# The asphalt of a vertical street stops at the bridge's north end (z -31), for the bridge streets (x = ±50) too:
	# their last stretch to the old town's road is paved (0.9.38, see _roads). Before, this cut ran to z 0 and laid
	# asphalt under that paving, which showed as a footpath over the road (class 3).
	var cut_lo := TOWN.position.x if horizontal else RIVER_Z1 + BRIDGE_PAD
	var cut_hi := TOWN.end.x if horizontal else TOWN.end.y
	var out: Array = []
	if fixed < band_lo or fixed > band_hi:
		out.append(Vector2(a, b))
		return out
	var e := minf(b, cut_lo)
	if a < e:
		out.append(Vector2(a, e))
	var s := maxf(a, cut_hi)
	if s < b:
		out.append(Vector2(s, b))
	return out


## Splits the range [a, b] of a street into parts. A vertical street that
## crosses the river gets a bridge part in the middle. Each part says where
## its pavement and paint are trimmed at the ends (half a road next to a cross
## street, nothing next to a bridge).
func _parts(a: float, b: float, vertical: bool) -> Array:
	var half := ROAD * 0.5
	var out: Array = []
	var lo_cut := RIVER_Z0 - RAMP_SOUTH
	var hi_cut := RIVER_Z1 + BRIDGE_PAD
	if not vertical or b <= lo_cut or a >= hi_cut:
		out.append([a, b, false, half, half])
		return out
	if a < lo_cut:
		out.append([a, lo_cut, false, half, 0.0])
	out.append([maxf(a, lo_cut), minf(b, hi_cut), true, 0.0, 0.0])
	if b > hi_cut:
		out.append([hi_cut, b, false, 0.0, half])
	return out


## The stretches between cross streets inside [lo, hi], each one shortened by
## half a road at the cross streets so the pavements stop at the road edge.
func _pieces(lo: float, hi: float, trim_lo: float, trim_hi: float, d: int) -> Array:
	var cuts: Array = [lo]
	for k in range(-LIMIT - 1, LIMIT + 2):
		var x := line_of(d, k)
		if x > lo and x < hi:
			cuts.append(x)
	cuts.append(hi)
	var half := ROAD * 0.5
	# At a junction the two pavements would both cover the corner square (WALK by WALK). A pavement along x (d 0)
	# therefore stops one WALK further back, at the far edge of the cross street's pavement, and the pavement along z
	# (d 1) keeps the corner. QA round 5: the two pavements overlapped there at the same height, and that flickered.
	var pad := half + WALK if d == 0 else half
	var out: Array = []
	for n in range(cuts.size() - 1):
		var p: float = float(cuts[n]) + (trim_lo if n == 0 else pad)
		var q: float = float(cuts[n + 1]) - (trim_hi if n == cuts.size() - 2 else pad)
		if q > p:
			out.append(Vector2(p, q))
	return out


## A street lamp on the pavement, mid-block (0.9.60). It stands on the outer part of the walk, clear of the kerb and
## of anyone crossing, and its head reaches out over the walk, never over the road. `at` is its place along the
## street, and `side` is +1 for the pavement on the far side of the road from the centre line (-1 for the other).
func _street_lamp(g: Geo, horizontal: bool, fixed: float, at: float, side: float) -> void:
	var across: float = fixed + side * (ROAD * 0.5 + WALK - 0.5)
	var base: Vector3 = Vector3(at, 0.12, across) if horizontal else Vector3(across, 0.12, at)
	var inward: Vector3 = Vector3(0, 0, -side) if horizontal else Vector3(-side, 0, 0)
	var arm: Vector3 = Vector3(0.14, 0.14, 0.5) if horizontal else Vector3(0.5, 0.14, 0.14)
	g.box(base + Vector3(0, 2.3, 0), Vector3(0.14, 4.6, 0.14), POLE, true)
	g.box(base + Vector3(0, 4.6, 0) + inward * 0.25, arm, POLE)
	g.box(base + Vector3(0, 4.5, 0) + inward * 0.5, Vector3(0.3, 0.14, 0.3), LAMP_C)


func _street(g: Geo, a: float, b: float, fixed: float, horizontal: bool, avenue: bool, index: int, parked: Geo, plates: Array) -> void:
	var half := ROAD * 0.5
	for part in _parts(a, b, not horizontal):
		var lo: float = part[0]
		var hi: float = part[1]
		if part[2]:
			_bridge(g, fixed, lo, hi)
			continue
		var mid := (lo + hi) * 0.5
		var len_ := hi - lo
		# The road surface
		if horizontal:
			g.box(Vector3(mid, 0.03, fixed), Vector3(len_, 0.06, ROAD), ASPHALT)
		else:
			g.box(Vector3(fixed, 0.03, mid), Vector3(ROAD, 0.06, len_), ASPHALT)
		if avenue:
			_avenue_extras(g, lo, hi)
		if not avenue:
			_zebras(g, fixed, lo, hi, horizontal, index)
		for piece in _pieces(lo, hi, float(part[3]), float(part[4]), 0 if horizontal else 1):
			var p: float = piece.x
			var q: float = piece.y
			var m := (p + q) * 0.5
			var l := q - p
			# Pavements on both sides, with the kerb as the step up
			for side in [-1.0, 1.0]:
				var off: float = side * (half + WALK * 0.5)
				if horizontal:
					g.box(Vector3(m, 0.06, fixed + off), Vector3(l, 0.12, WALK), KERB)
				else:
					g.box(Vector3(fixed + off, 0.06, m), Vector3(WALK, 0.12, l), KERB)
			# 0.9.60: a street lamp on each pavement, mid-block on the longer pieces, so the lamps line the walk, not the road
			if not avenue and l >= 14.0:
				for side in [-1.0, 1.0]:
					if not _entrance_in_front(horizontal, index, m, side):
						_street_lamp(g, horizontal, fixed, m, side)
			# White edge lines between the car lanes and the bike lanes
			for side in [-1.0, 1.0]:
				_paint(g, horizontal, m, fixed + side * 3.5, l * 0.5, 0.1, PAINT)
			if not avenue:
				# Red bike lanes on both sides and a dashed centre line
				# They run from 3.6 m out, where the white edge line ends, so the two never overlap. 0.9.95: a lane stops
				# where a row of parked cars is, and the cyclists ride past it in the car lane (parking_weight)
				for side in [-1.0, 1.0]:
					for seg in _lane_segments(horizontal, index, p, q, side):
						_paint(g, horizontal, (seg.x + seg.y) * 0.5, fixed + side * 4.3, (seg.y - seg.x) * 0.5, 0.7, BIKE_LANE)
					_parked_row(g, parked, plates, horizontal, index, fixed, p, q, side)
				var d := p + 1.0
				while d + 4.0 <= q:
					_paint(g, horizontal, d + 2.0, fixed, 2.0, 0.12, PAINT)
					d += 10.0


## A flat strip of paint on the road. `along` is the middle along the street,
## `across` the position across it. `lift` raises the strip above PAINT_Y: a strip that overlaps another
## strip at the same height (a bay line over the end of a bike lane) flickers, so it sits a little higher.
func _paint(g: Geo, horizontal: bool, along: float, across: float, half_len: float, half_w: float, col: Color, lift: float = 0.0) -> void:
	var y: float = PAINT_Y + lift
	if horizontal:
		g.quad(Vector3(along, y, across), Vector3(half_len, 0, 0), Vector3(0, 0, half_w), Vector3.UP, col)
	else:
		g.quad(Vector3(across, y, along), Vector3(0, 0, half_len), Vector3(half_w, 0, 0), Vector3.UP, col)


## Zebra crossings: white bars across a street where it meets a cross street, on each side of the
## junction. The bars are spaced across the road and run along it, so people walk across them. The
## tram avenue has no zebra, because of its rails.
func _zebras(g: Geo, fixed: float, lo: float, hi: float, horizontal: bool, me: int) -> void:
	var cross_d := 0 if horizontal else 1
	for n in range(-LIMIT - 1, LIMIT + 2):
		var at := line_of(cross_d, n)
		if at - 8.0 < lo or at + 8.0 > hi:
			continue
		var ok := crossable(n, me) if horizontal else crossable(me, n)
		if not ok:
			continue
		for side in [-1.0, 1.0]:
			var c: float = at + float(side) * (ROAD * 0.5 + WALK * 0.5)
			for b in [-3.2, -1.6, 0.0, 1.6, 3.2]:
				_paint(g, horizontal, c, fixed + float(b), 1.2, 0.35, PAINT)


## The x of every tram stop on the avenue (the stops of transit.gd LINES; tools/test_streets.py checks they match).
const TRAM_STOPS_X := [-325.0, -225.0, -125.0, -25.0, 25.0, 125.0, 225.0, 325.0]

## Whether a pole at this x would stand where a tram stop's shelter is.
static func near_tram_stop(x: float) -> bool:
	for s in TRAM_STOPS_X:
		if absf(x - float(s)) < 6.0:
			return true
	return false


## Two tram rails, the overhead wire and poles along the tram avenue.
func _avenue_extras(g: Geo, lo: float, hi: float) -> void:
	var mid := (lo + hi) * 0.5
	for sx in [-1.0, 1.0]:
		g.box(Vector3(mid, 0.1, AVENUE_Z + sx * 1.4), Vector3(hi - lo, 0.12, 0.1), RAIL)
	g.box(Vector3(mid, 6.2, AVENUE_Z), Vector3(hi - lo, 0.05, 0.05), WIRE)
	# The poles stand on the north kerb strip (5.5 m out, clear of the walking line at 6.5 m), at the
	# middle of each block, never in a junction or a lane, and not where a tram stops (its shelter is there).
	# An arm reaches out from each pole to the wire.
	var edge := AVENUE_Z - (ROAD * 0.5 + 0.5)
	for k in range(-LIMIT - 1, LIMIT + 1):
		var px := (line_x(k) + line_x(k + 1)) * 0.5
		if px <= lo or px >= hi or near_tram_stop(px):
			continue
		g.box(Vector3(px, 3.1, edge), Vector3(0.25, 6.2, 0.25), POLE, true)
		g.box(Vector3(px, 6.1, (edge + AVENUE_Z) * 0.5), Vector3(0.12, 0.12, absf(edge - AVENUE_Z)), POLE)


## How high the road is at this z, on a street that crosses the river. Flat at
## ground level, a ramp up to the deck, the deck over the water, then the ramp
## down on the other side.
## Whether people may cross the road at the junction of grid streets `xi` and `zi`: a junction
## in the city, away from the old town and from the river and its bridges.
static func crossable(xi: int, zi: int) -> bool:
	if absi(xi) > LIMIT - 1 or absi(zi) > LIMIT - 1:
		return false
	var z := line_z(zi)
	if z > RIVER_Z0 - RAMP_SOUTH - 10.0 and z < RIVER_Z1 + BRIDGE_PAD + 10.0:
		return false
	return not TOWN.grow(12.0).has_point(Vector2(line_x(xi), z))


## The phase of the light cycle for the road along `axis` at junction (xi, zi), at time `t` (seconds).
## A junction with an odd grid parity runs half a cycle behind the others, so neighbouring junctions
## take turns; the road along z runs half a cycle behind the road along x.
static func _axis_phase(xi: int, zi: int, axis: int, t: float) -> float:
	var offset := SIGNAL_CYCLE * 0.5 if posmod(xi + zi, 2) == 1 else 0.0
	var ph := fposmod(t + offset, SIGNAL_CYCLE)
	if axis == 1:
		ph = fposmod(ph + SIGNAL_CYCLE * 0.5, SIGNAL_CYCLE)
	return ph


## The state of the light on traffic along `axis` (0 along x, 1 along z) at junction (xi, zi), at time `t`.
static func signal_state(xi: int, zi: int, axis: int, t: float) -> int:
	var ph := _axis_phase(xi, zi, axis, t)
	if ph < 12.0:
		return GREEN
	if ph < 14.0:
		return AMBER
	if ph < 30.0:
		return RED
	return RED_AMBER


## Seconds of red still to run on that axis at the junction, at time `t`. Zero when it is not red.
static func red_left(xi: int, zi: int, axis: int, t: float) -> float:
	if signal_state(xi, zi, axis, t) != RED:
		return 0.0
	return 30.0 - _axis_phase(xi, zi, axis, t)


## The nearest zebra junction within `reach` metres of `pos` whose walk light is on for people now, as a
## point on the ground at its corner, or Vector3.INF when none is. The audible crossing signal follows it.
func nearest_walk_crossing(pos: Vector3, reach: float) -> Vector3:
	var now := signal_now()
	var best := Vector3.INF
	var best_d := reach
	var span := int(ceilf(reach / PITCH)) + 1
	var xi0 := cell_of(0, pos.x)
	var zi0 := cell_of(1, pos.z)
	for xi in range(xi0 - span, xi0 + span + 1):
		for zi in range(zi0 - span, zi0 + span + 1):
			if not crossable(xi, zi):
				continue
			var c := Vector3(line_x(xi), 0.0, line_z(zi))
			var d := Vector2(c.x - pos.x, c.z - pos.z).length()
			if d >= best_d:
				continue
			# The walk light for crossing a road is on when that road is red
			if signal_state(xi, zi, 0, now) == RED or signal_state(xi, zi, 1, now) == RED:
				best_d = d
				best = c
	return best


## The clock the lights run on. The cars, the people and the lamps all read it, so they agree.
static func signal_now() -> float:
	return float(Time.get_ticks_msec()) * 0.001


## Whether a lamp channel is lit in light group `group` (the junction's grid parity) at time `t`.
## Channels 0-5 are the traffic lamps (axis * 3 + state); 6-9 are the walk lights (crossed axis * 2
## + walk), lit on red for walking, and the stop man otherwise.
static func _lamp_lit(group: int, ch: int, t: float) -> bool:
	if ch < 6:
		# Traffic lamps: green, amber, red. Red with amber lights both the red and the amber lamp.
		var s := signal_state(group, 0, floori(ch / 3.0), t)
		var k := ch % 3
		return s == k or (s == RED_AMBER and k != GREEN)
	var crossed := floori((ch - 6) / 2.0)
	var walk := (ch - 6) % 2 == 1
	var red := signal_state(group, 0, crossed, t) == RED
	return red == walk


## The colour of a lamp channel, lit or dark. Walk lights: even channels are the stop man (red), odd
## ones the walk man (green).
static func _channel_colour(ch: int, lit: bool) -> Color:
	var k := ch % 3 if ch < 6 else (2 if (ch - 6) % 2 == 0 else 0)
	return Color(LAMP_ON[k] if lit else LAMP_OFF[k])


func _make_lamp_mats() -> void:
	_lamp_mats.clear()
	_lamp_on.clear()
	for i in 2 * LAMP_CHANNELS:
		var m := StandardMaterial3D.new()
		m.roughness = 0.35
		m.albedo_color = _channel_colour(i % LAMP_CHANNELS, false)
		_lamp_mats.append(m)
		_lamp_on.append(false)


## Lights each lamp that should be lit now, and darkens the ones that should not be.
func _update_lights() -> void:
	if _lamp_mats.is_empty():
		_make_lamp_mats()
	var now := signal_now()
	for g in 2:
		for ch in LAMP_CHANNELS:
			var i := g * LAMP_CHANNELS + ch
			var lit := _lamp_lit(g, ch, now)
			if lit == _lamp_on[i]:
				continue
			_lamp_on[i] = lit
			var m: StandardMaterial3D = _lamp_mats[i]
			m.albedo_color = _channel_colour(ch, lit)
			m.emission_enabled = lit
			m.emission = _channel_colour(ch, true)
			m.emission_energy_multiplier = 1.6


static func road_y(z: float) -> float:
	var z_lo := RIVER_Z0 - RAMP_SOUTH
	var z_hi := RIVER_Z1 + BRIDGE_PAD
	if z <= z_lo or z >= z_hi:
		return 0.0
	if z < RIVER_Z0:
		return DECK_TOP * (z - z_lo) / RAMP_SOUTH
	if z > RIVER_Z1:
		return DECK_TOP * (z_hi - z) / BRIDGE_PAD
	return DECK_TOP


## A bridge over the river: a sloped road deck, with kerbed pavements, guardrails
## and street lights the whole way across (the ramps too), so it reads as a
## finished road. Two piers stand in the water; the channel between them is left
## open for the ferry.
func _bridge(g: Geo, fixed: float, lo: float, hi: float) -> void:
	var half := ROAD * 0.5
	var street := _street_index(fixed)     # the grid street this bridge is on: see SIDE_PATH_OPEN
	# The centre line dashes, as on the streets: 4 m long, every 10 m
	var dashes: Array = []
	var dash_start: float = lo + 1.0
	while dash_start + 4.0 <= hi:
		dashes.append([dash_start, dash_start + 4.0])
		dash_start += 10.0
	# Cut the bridge where the ramps meet the flat span over the water
	var cuts: Array = [lo, hi]
	for c in [RIVER_Z0, RIVER_Z1]:
		var cf: float = c
		if cf > lo and cf < hi:
			cuts.append(cf)
	cuts.sort()
	for i in range(cuts.size() - 1):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		var z: float = a
		while z < b - 0.01:
			var z1: float = minf(z + 2.0, b)
			var m: float = (z + z1) * 0.5
			# The carriageway, with the same lines as the streets painted on top
			_deck_piece(g, fixed, half, z, z1, 0.0, ASPHALT)
			for side in [-1.0, 1.0]:
				var sx: float = side
				_deck_paint(g, fixed + sx * 3.5, 0.08, z, z1, PAINT)
				_deck_paint(g, fixed + sx * 4.28, 0.68, z, z1, BIKE_LANE)
			for dash in dashes:
				var da: float = dash[0]
				var db: float = dash[1]
				var s0: float = maxf(z, da)
				var s1: float = minf(z1, db)
				if s1 - s0 > 0.05:
					_deck_paint(g, fixed, 0.12, s0, s1, PAINT)
			# A kerbed pavement and a guardrail on the outer edge, on every stretch
			for side in [-1.0, 1.0]:
				var cx: float = fixed + side * (half + WALK * 0.5)
				_deck_piece(g, cx, WALK * 0.5, z, z1, 0.12, KERB)
				# No guardrail where the sloped path comes up from the grass on this side
				if z >= SIDE_PATH_FROM - 0.01 and z1 <= SIDE_PATH_END + 0.01 and _has_side_path(street, side):
					continue
				var rx: float = fixed + side * (half + WALK - 0.08)
				_deck_bar(g, rx, z, z1, 0.12 + 0.4, 0.08, 0.07, FRAME)
				_deck_bar(g, rx, z, z1, 0.12 + 0.85, 0.08, 0.07, FRAME)
				g.box(Vector3(rx, road_y(m) + 0.12 + 0.5, m), Vector3(0.1, 1.0, 0.1), FRAME)
			z = z1
	for side in [-1.0, 1.0]:
		if _has_side_path(street, side):
			_side_path(g, fixed + side * (half + WALK), side, SIDE_PATH_FROM, SIDE_PATH_END)
	# Street lights on both edges, about every 14 m, arms reaching over the pavement
	var lz: float = lo + 7.0
	while lz < hi:
		for side in [-1.0, 1.0]:
			var lx: float = fixed + side * (half + WALK * 0.5 + 0.2)
			var base_y: float = road_y(lz) + 0.12
			g.box(Vector3(lx, base_y + 2.3, lz), Vector3(0.14, 4.6, 0.14), POLE, true)
			g.box(Vector3(lx - side * 0.35, base_y + 4.6, lz), Vector3(0.7, 0.12, 0.2), POLE)
			g.box(Vector3(lx - side * 0.7, base_y + 4.5, lz), Vector3(0.3, 0.14, 0.3), LAMP_C)
		lz += 14.0
	for pz in [RIVER_Z0 + 4.0, RIVER_Z1 - 4.0]:
		# The piers stand on the river bed and carry the deck
		var pier_top := DECK_TOP - 0.4
		g.box(Vector3(fixed, (pier_top + RIVER_BED) * 0.5, pz), Vector3(3.0, pier_top - RIVER_BED, 2.0), STONE, true)


## The grid street index of the bridge at x = `fixed` (each bridge sits exactly on its street line, line_x(k)).
static func _street_index(fixed: float) -> int:
	for k in range(-LIMIT, LIMIT + 1):
		if absf(line_x(k) - fixed) < 0.01:
			return k
	return 999


## Whether the bridge on grid street `street` has a clear footprint for a sloped path on `side` (-1 west, 1 east).
static func _has_side_path(street: int, side: float) -> bool:
	for pair in SIDE_PATH_OPEN:
		if pair[0] == street and pair[1] == side:
			return true
	return false


## A sloped path from the grass up to a bridge's pavement, on its outer side (`side` -1 for the west, 1 for the east),
## from z0 to z1. Its top meets the pavement edge at `edge_x` and falls at SIDE_PATH_SLOPE to the ground, so a person
## can walk up it from the grass. It is cut into slices along z for the collider, but each slice takes the exact
## height at both of its ends, so neighbouring slices share an edge and the top is one continuous surface.
func _side_path(g: Geo, edge_x: float, side: float, z0: float, z1: float) -> void:
	var z := z0
	while z < z1 - 0.01:
		var zb := minf(z + 0.5, z1)
		# The pavement kerb's top at each end, and how far out the path reaches to the grass from there
		var ha: float = road_y(z) + 0.12
		var hb: float = road_y(zb) + 0.12
		var xa: float = edge_x + side * ha / SIDE_PATH_SLOPE
		var xb: float = edge_x + side * hb / SIDE_PATH_SLOPE
		var n := Vector3(side * SIDE_PATH_SLOPE, 1.0, 0.0).normalized()   # faces up and away from the deck
		g.face4(Vector3(xa, 0.0, z), Vector3(edge_x, ha, z), Vector3(edge_x, hb, zb), Vector3(xb, 0.0, zb),
			n, PATH_C, PATH_C, PATH_C, PATH_C)
		# A solid slice, so a person cannot walk through it (the top face is the path itself)
		g.hull(PackedVector3Array([Vector3(xa, 0.0, z), Vector3(xb, 0.0, zb), Vector3(xa, -0.4, z), Vector3(xb, -0.4, zb),
			Vector3(edge_x, ha, z), Vector3(edge_x, hb, zb), Vector3(edge_x, ha - 0.4, z), Vector3(edge_x, hb - 0.4, zb)]))
		z = zb


## A thin bar that follows the bridge deck from z0 to z1, `y_off` above the road,
## `wid` wide across the road and `hgt` tall, centred on x. Used for guardrails.
func _deck_bar(g: Geo, x: float, z0: float, z1: float, y_off: float, wid: float, hgt: float, col: Color) -> void:
	var h0: float = road_y(z0) + y_off
	var h1: float = road_y(z1) + y_off
	var dy: float = h1 - h0
	var dz: float = z1 - z0
	var mid_y: float = (h0 + h1) * 0.5
	var mid_z: float = (z0 + z1) * 0.5
	var up_n := Vector3(0, dz, -dy).normalized()
	var along := Vector3(0, dy * 0.5, dz * 0.5)
	g.quad(Vector3(x, mid_y + hgt, mid_z), Vector3(wid * 0.5, 0, 0), along, up_n, col)
	for side in [-1.0, 1.0]:
		g.quad(Vector3(x + side * wid * 0.5, mid_y + hgt * 0.5, mid_z), Vector3(0, hgt * 0.5, 0), along, Vector3(side, 0, 0), col)
	# The bar is solid too (0.9.62): a passer-by cannot walk through the guardrail and off the edge of the bridge
	var bar := PackedVector3Array()
	for zz in [z0, z1]:
		var yb: float = road_y(zz) + y_off
		for xx in [x - wid * 0.5, x + wid * 0.5]:
			bar.append(Vector3(xx, yb, zz))
			bar.append(Vector3(xx, yb + hgt, zz))
	g.hull(bar)


## A strip of paint on a bridge deck. It slopes with the deck, centred on `cx`
## and `half_w` either side, from z0 to z1.
func _deck_paint(g: Geo, cx: float, half_w: float, z0: float, z1: float, col: Color) -> void:
	var h0: float = road_y(z0) + 0.032
	var h1: float = road_y(z1) + 0.032
	var dy: float = h1 - h0
	var dz: float = z1 - z0
	var mid_y: float = (h0 + h1) * 0.5
	var mid_z: float = (z0 + z1) * 0.5
	var up_n := Vector3(0, dz, -dy).normalized()
	g.quad(Vector3(cx, mid_y, mid_z), Vector3(half_w, 0, 0), Vector3(0, dy * 0.5, dz * 0.5), up_n, col)


## One sloped strip of a bridge deck, `half_x` either side of `cx`, from z0 to
## z1, with its top `top_off` above the road height. It gets a walkable collider.
func _deck_piece(g: Geo, cx: float, half_x: float, z0: float, z1: float, top_off: float, col: Color) -> void:
	var thick := 0.4
	var h0 := road_y(z0) + top_off
	var h1 := road_y(z1) + top_off
	var dy := h1 - h0
	var dz := z1 - z0
	var mid_y := (h0 + h1) * 0.5
	var mid_z := (z0 + z1) * 0.5
	var up_n := Vector3(0, dz, -dy).normalized()
	g.quad(Vector3(cx, mid_y, mid_z), Vector3(half_x, 0, 0), Vector3(0, dy * 0.5, dz * 0.5), up_n, col)
	g.quad(Vector3(cx, mid_y - thick, mid_z), Vector3(half_x, 0, 0), Vector3(0, dy * 0.5, dz * 0.5), -up_n, col.darkened(0.25))
	for side in [-1.0, 1.0]:
		var x: float = cx + side * half_x
		g.quad(Vector3(x, mid_y - thick * 0.5, mid_z), Vector3(0, dy * 0.5, dz * 0.5), Vector3(0, thick * 0.5, 0),
			Vector3(side, 0, 0), col.darkened(0.12))
	var pts := PackedVector3Array()
	for x in [cx - half_x, cx + half_x]:
		pts.append(Vector3(x, h0, z0))
		pts.append(Vector3(x, h1, z1))
		pts.append(Vector3(x, h0 - thick, z0))
		pts.append(Vector3(x, h1 - thick, z1))
	g.hull(pts)


## Invisible walls along both river banks, with a gap where each bridge is.
func _build_river_walls() -> void:
	for k in range(-LIMIT, LIMIT):
		# The house row the river runs along (row -2): each block's own width and place
		var r := block_rect(k, -2)
		_wall(Vector3(r.get_center().x, 1.0, RIVER_Z0 - 0.25), Vector3(r.size.x, 2.0, 0.5))
		_wall(Vector3(r.get_center().x, 1.0, RIVER_Z1 + 0.25), Vector3(r.size.x, 2.0, 0.5))


# -------------------------------------------------------------------- blocks

## Which special block this is: "fuel" (petrol), "charge" (cars), "hospital" or "" (houses or a park).
func _station_kind(i: int, j: int) -> String:
	if Vector2i(i, j) == FUEL_BLOCK:
		return "fuel"
	if Vector2i(i, j) == CHARGE_BLOCK:
		return "charge"
	if Vector2i(i, j) == HOSPITAL_BLOCK:
		return "hospital"
	return ""


## Where you stand outside the hospital's front door (the ambulance puts you here).
static func hospital_front() -> Vector3:
	var r := block_rect(HOSPITAL_BLOCK.x, HOSPITAL_BLOCK.y)
	return Vector3(r.get_center().x, 0.0, r.position.y + 1.5)


## A spot on the pavement beside the city street at x = line_x(i): `side` 1 is the east
## pavement, -1 the west one, in the middle of the stretch of street between street j and
## the next street. Fountains and public toilets stand here (see world.gd).
static func pavement_spot(i: int, j: int, side: int) -> Vector3:
	return Vector3(line_x(i) + float(side) * (ROAD * 0.5 + WALK * 0.5), 0.15,
		(line_z(j) + line_z(j + 1)) * 0.5)


## A spot by the kerb of the pavement beside the street at x = line_x(i), in the stretch between
## street j and the next street: where a public toilet (WC) and the drinking fountain beside it stand (0.9.30).
## People walk 6.5 m from the street's centre (traffic.gd, PAVEMENT), and the visitors' door fronts stand
## about 7.3 m out, so this strip, from the kerb to about 6 m, is clear of both.
static func kerb_spot(i: int, j: int, side: int) -> Vector3:
	return Vector3(line_x(i) + float(side) * KERB_SPOT_X, 0.15, (line_z(j) + line_z(j + 1)) * 0.5)


## Where you stand on the pavement to go into the tunnelbana station on this block: just in front of its pavilion,
## at the same distance from the house line as a shop door.
static func station_front(block: Vector2i) -> Vector3:
	var r := block_rect(block.x, block.y)
	return Vector3(r.get_center().x, 0.0, r.position.y - 0.7)


## A tunnelbana station's entrance, filling its block: a paved plaza with a glass pavilion on the street side
## (its name on a blue fascia, and a door open onto the pavement), and a blue T sign on a pole beside it.
func _metro_plaza(g: Geo, glass: Geo, plates: Array, doors: Array, index: int, x0: float, z0: float, x1: float, z1: float) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var blue := Color("#1F4E8C")
	var white := Color("#F6F3EA")
	var steel := Color("#5B6572")
	var frame := Color("#3E4650")
	var glass_col := Color("#DDEFF2")     # the glass geo is translucent, so this reads as clear glass (0.9.95)
	var name_sv := String(MetroScript.STATIONS[index]["name"])
	var block: Vector2i = MetroScript.STATIONS[index]["block"]
	# A paved plaza over the whole block, with three darker bands across it
	g.box(Vector3(cx, 0.05, cz), Vector3(x1 - x0, 0.1, z1 - z0), Color("#8E8A82"))
	for band in [-9.0, 0.0, 9.0]:
		g.quad(Vector3(cx, 0.105, cz + band), Vector3((x1 - x0) * 0.5 - 1.0, 0, 0), Vector3(0, 0, 0.25), Vector3.UP,
			Color("#B8B2A6"))
	# The pavilion (0.9.95: it was a solid cyan box, 12 m wide, with a brown door quad). Now it is 8 m wide: a steel roof
	# on four posts, clear glass at the sides and back, and an open front with two glass panels and a glass door in a
	# steel frame, in the middle, where the way in is.
	var pw := 8.0
	var pz := z0 + 4.2                    # its middle, from the house line
	var front_z := z0 + 1.0               # the open front, on the pavement side
	var back_z := z0 + 6.9
	g.box(Vector3(cx, 3.2, pz), Vector3(pw + 0.6, 0.18, 6.0), steel, true)
	for sx in [-1.0, 1.0]:
		for sz in [front_z + 0.2, back_z - 0.1]:
			g.box(Vector3(cx + sx * pw * 0.5, 1.6, sz), Vector3(0.12, 3.2, 0.12), frame, true)
		glass.box(Vector3(cx + sx * pw * 0.5, 1.6, pz), Vector3(0.05, 3.1, 5.8), glass_col, true)
	glass.box(Vector3(cx, 1.6, back_z), Vector3(pw, 3.1, 0.05), glass_col, true)
	for sx in [-1.0, 1.0]:
		glass.quad(Vector3(cx + sx * 2.6, 1.55, front_z), Vector3(1.4, 0, 0), Vector3(0, 1.55, 0), Vector3(0, 0, -1), glass_col)
	glass.quad(Vector3(cx, 1.3, front_z), Vector3(1.1, 0, 0), Vector3(0, 1.3, 0), Vector3(0, 0, -1), glass_col)
	for sx in [-1.0, 1.0]:
		g.box(Vector3(cx + sx * 1.2, 1.3, front_z - 0.02), Vector3(0.12, 2.6, 0.08), frame)
	g.box(Vector3(cx, 2.65, front_z - 0.02), Vector3(2.5, 0.12, 0.08), frame)
	g.box(Vector3(cx + 0.75, 1.2, front_z - 0.08), Vector3(0.05, 0.9, 0.05), steel)
	# The fascia over the front, in blue, with the station's name on a white plate (as before)
	g.box(Vector3(cx, 3.0, front_z), Vector3(pw + 0.6, 0.3, 0.12), blue)
	plates.append([name_sv, Transform3D(Basis(Vector3.UP, PI), Vector3(cx, 3.0, front_z - 0.08)), white, 30])
	# A blue T on a pole, beside the pavilion
	g.box(Vector3(cx + 7.6, 1.7, z0 + 1.6), Vector3(0.14, 3.4, 0.14), steel, true)
	g.box(Vector3(cx + 7.6, 3.6, z0 + 1.6), Vector3(1.2, 1.2, 0.12), blue, true)
	plates.append(["T", Transform3D(Basis(Vector3.UP, PI), Vector3(cx + 7.6, 3.6, z0 + 1.5)), white, 90])
	# The way in: the door opens onto the pavement, which is where the player stands to walk in
	doors.append({"front": station_front(block), "kind": "metro", "name": "Tunnelbana · %s" % name_sv,
		"name_en": "Underground · %s" % String(MetroScript.STATIONS[index]["en"]), "seed": 100 + index,
		"npc": "", "service": "none", "owner": false, "street": 0, "index": index})


## True when a street lamp would stand on the walkway in front of a station's entrance or the hospital's door. Those doors
## are in the middle of their block's street side, so a lamp at the middle of the block blocks them (0.9.95: the Parkvägen
## lamp stood in front of its entrance). `line` is the street's index; only the south side of a horizontal street
## (side +1) has a block whose door faces it.
func _entrance_in_front(horizontal: bool, line: int, at: float, side: float) -> bool:
	if not horizontal or side < 0.0:
		return false
	for i in range(-LIMIT - 1, LIMIT + 2):
		var r := block_rect(i, line)
		if at < r.position.x or at > r.end.x:
			continue
		var b := Vector2i(i, line)
		if MetroScript.station_at(b) < 0 and b != HOSPITAL_BLOCK:
			return false
		return absf(at - r.get_center().x) < 9.0
	return false


## The hospital (Sjukhuset): a white block set back from the street, three floors of windows, a
## glass entrance under a canopy, a red sign with its name, and a red cross on a pole in the
## forecourt. The walls are solid; the entrance door opens onto the waiting room (interior.gd, _hospital_room),
## and the ambulance drops you at the same spot (hospital_front).
func _hospital(g: Geo, plates: Array, doors: Array, x0: float, z0: float, x1: float, z1: float) -> void:
	var cx := (x0 + x1) * 0.5
	var front := z0 + 3.0                  # the front wall, set back from the pavement
	var white := Color("#F6F3EA")
	var red := Color("#C8102E")
	var steel := Color("#5B6572")
	var glass_col := Color("#9FD3EB")
	# Forecourt over the whole block
	g.box(Vector3(cx, 0.05, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.1, z1 - z0), Color("#8E8A82"))
	# The building: three floors, a roof edge
	g.box(Vector3(cx, 5.0, front + 6.0), Vector3(26.0, 10.0, 12.0), white, true)
	g.box(Vector3(cx, 10.15, front + 6.0), Vector3(26.4, 0.3, 12.4), steel)
	for row in 3:
		for k in [-9.0, -6.0, -3.0, 3.0, 6.0, 9.0]:
			g.quad(Vector3(cx + float(k), 2.2 + float(row) * 2.6, front - 0.02), Vector3(1.0, 0, 0), Vector3(0, 0.8, 0), Vector3(0, 0, -1), glass_col)
	# The entrance (0.9.36): a 2.6 m glass door in a red frame, under a canopy, so it reads as a door from the
	# pavement. A sign at eye level on the canopy says where it goes, and the name is also high on the front.
	var door_w := 2.6
	g.quad(Vector3(cx, 1.3, front - 0.02), Vector3(door_w * 0.5, 0, 0), Vector3(0, 1.3, 0), Vector3(0, 0, -1), glass_col)
	for s in [-1.0, 1.0]:
		g.box(Vector3(cx + s * (door_w * 0.5 + 0.12), 1.35, front - 0.04), Vector3(0.24, 2.7, 0.12), red)
	g.box(Vector3(cx, 2.85, front - 0.04), Vector3(door_w + 0.5, 0.3, 0.12), red)
	g.box(Vector3(cx, 3.2, front - 1.2), Vector3(7.0, 0.25, 2.4), steel, true)
	g.box(Vector3(cx, 3.05, front - 2.42), Vector3(5.0, 0.46, 0.06), red, true)
	plates.append(["Entré · Akut", Transform3D(Basis(Vector3.UP, PI), Vector3(cx, 3.05, front - 2.47)), white, 40])
	# The name on a red sign high on the front
	g.box(Vector3(cx, 9.0, front - 0.06), Vector3(12.0, 1.6, 0.12), red)
	plates.append(["Sjukhuset", Transform3D(Basis(Vector3.UP, PI), Vector3(cx, 9.0, front - 0.14)), white, 40])
	# A red cross on a pole in the forecourt
	var px := cx + 8.5
	var pz := front - 2.0
	g.box(Vector3(px, 2.0, pz), Vector3(0.14, 4.0, 0.14), steel)
	g.box(Vector3(px, 4.4, pz), Vector3(1.6, 1.6, 0.12), white)
	g.box(Vector3(px, 4.4, pz - 0.01), Vector3(1.1, 0.3, 0.14), red)
	g.box(Vector3(px, 4.4, pz - 0.01), Vector3(0.3, 1.1, 0.14), red)
	# The way in: the glass doors open onto the forecourt, where the ambulance also sets you down (see hospital_front)
	doors.append({"front": hospital_front(), "kind": "hospital", "name": "Sjukhuset", "name_en": "Hospital",
		"seed": 400, "npc": "", "service": "hospital", "owner": false, "street": 0})


## A petrol station or a charging station filling a whole block: a concrete forecourt with
## painted bays, a canopy on four posts over the pumps (or chargers), and a small shop on the
## street side (north) with its name on the front.
func _forecourt(g: Geo, plates: Array, x0: float, z0: float, x1: float, z1: float, kind: String) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var fuel := kind == "fuel"
	var brand := Color("#D7263D") if fuel else Color("#1E7A6F")   # QA cycle 9 (C-03): was #2A9D8F, white sign 3.32:1; now 5.16:1
	var white := Color("#F6F3EA")
	var steel := Color("#5B6572")
	# Concrete apron over the whole block, with white bays painted on it
	g.box(Vector3(cx, 0.05, cz), Vector3(x1 - x0, 0.1, z1 - z0), Color("#8E8A82"))
	var pz := cz + 4.0            # the row of pumps or chargers
	for k in [-2, -1, 0, 1, 2]:
		g.quad(Vector3(cx + float(k) * 3.2, 0.14, pz + 3.0), Vector3(0.07, 0, 0), Vector3(0, 0, 2.0), Vector3.UP, PAINT)
	# The shop on the street side, facing north
	g.box(Vector3(cx, 1.7, z0 + 4.5), Vector3(16.0, 3.4, 7.0), white, true)
	g.box(Vector3(cx, 3.55, z0 + 4.5), Vector3(16.4, 0.3, 7.4), steel)
	g.quad(Vector3(cx - 1.5, 1.6, z0 + 0.9), Vector3(4.5, 0, 0), Vector3(0, 0.6, 0), Vector3(0, 0, -1), GLASS)
	g.quad(Vector3(cx + 5.0, 1.1, z0 + 0.9), Vector3(0.7, 0, 0), Vector3(0, 1.1, 0), Vector3(0, 0, -1), DOOR)
	g.box(Vector3(cx, 2.9, z0 + 0.92), Vector3(9.0, 1.0, 0.1), brand)
	var sign_text := "Bensinstation" if fuel else "Laddstation"
	var size := clampi(int(3.0 / (float(sign_text.length()) * 0.0036)), 22, 40)
	plates.append([sign_text, Transform3D(Basis(Vector3.UP, PI), Vector3(cx, 2.9, z0 + 0.8)), Color("#FFFFFF"), size])
	# The canopy over the pumps and the bays, on four posts
	g.box(Vector3(cx, 4.5, pz + 2.5), Vector3(16.0, 0.5, 8.0), brand)
	for sx in [-7.5, 7.5]:
		for sz in [pz - 1.0, pz + 6.0]:
			g.box(Vector3(cx + sx, 2.2, sz), Vector3(0.4, 4.4, 0.4), steel, true)
	# A pump island under each pump or charger
	g.box(Vector3(cx, 0.175, pz), Vector3(16.0, 0.15, 1.6), Color("#B9B3A8"))
	for px in [-5.0, 0.0, 5.0]:
		var body := Color("#F2F2F2") if fuel else white
		g.box(Vector3(cx + px, 0.9, pz), Vector3(0.8, 1.8, 0.5), body, true)
		g.box(Vector3(cx + px, 1.9, pz), Vector3(0.9, 0.2, 0.6), brand)
		g.quad(Vector3(cx + px, 1.3, pz - 0.3), Vector3(0.3, 0, 0), Vector3(0, 0.2, 0), Vector3(0, 0, -1), brand)
		if not fuel:
			g.quad(Vector3(cx + px, 0.8, pz - 0.3), Vector3(0.22, 0, 0), Vector3(0, 0.2, 0), Vector3(0, 0, -1), Color("#2A9D8F").lightened(0.3))


func _build_block(g: Geo, glass: Geo, parks: Dictionary, doors: Array, canopy: Array, plates: Array, i: int, j: int) -> void:
	var rect := block_rect(i, j)
	var x0 := rect.position.x
	var z0 := rect.position.y
	var x1 := rect.end.x
	var z1 := rect.end.y
	if rect.intersects(TOWN) or rect.intersects(RIVER):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(i, j))
	var metro := MetroScript.station_at(Vector2i(i, j))
	if metro >= 0:
		_metro_plaza(g, glass, plates, doors, metro, x0, z0, x1, z1)
		return
	var station := _station_kind(i, j)
	if station == "hospital":
		_hospital(g, plates, doors, x0, z0, x1, z1)
		return
	if station != "":
		_forecourt(g, plates, x0, z0, x1, z1, station)
		return
	var kind_name := String(SPECIAL_BLOCKS.get(Vector2i(i, j), ""))
	if kind_name != "":
		_special_block(g, parks, canopy, plates, kind_name, rng, x0, z0, x1, z1)
		return
	# 0.9.95: the multi-storey car park (P-hus) stands on its own house block. It is not in SPECIAL_BLOCKS, so the
	# street offsets (street_layout.py) stay as they are.
	if Vector2i(i, j) == GARAGE_BLOCK:
		_parking_garage(g, plates, _job["parked"], canopy, rng, (x0 + x1) * 0.5, (z0 + z1) * 0.5)
		return
	# The starter home and the bike shop are always built, never parks
	var special := j == 0 and (i == 2 or i == 3 or i == 4)
	# About one block in five is a park (lawn, paths, trees and benches) instead of houses
	if not special and rng.randf() < 0.2:
		_park(g, canopy, rng, x0, z0, x1, z1, parks, plates)
		return
	var inner := rect.get_center().length() < 170.0
	# Two houses must never share a corner of the block: their outer walls would lie in
	# the same plane and flicker. So one pair of opposite sides owns the corners and runs
	# the full length, and the other pair stops where the owning houses begin. Each side
	# has one house depth, so the corner houses meet exactly.
	var zones := _bridge_corner_zones(i, j, x0, z0, x1, z1)
	var north_south := special or rng.randf() < 0.5
	var depth: Array = []
	for side in 4:
		depth.append(rng.randf_range(10.0, 13.0))
	for side in 4:
		var owns := (side < 2) == north_south
		var run := (x1 - x0) if side < 2 else (z1 - z0)
		var lo := 0.0
		var hi := run
		if not owns and north_south:
			lo = float(depth[1])
			hi = run - float(depth[0])
		elif not owns:
			lo = float(depth[3])
			hi = run - float(depth[2])
		var span := hi - lo
		var s := 0.0
		while s < span - 4.0:
			var w := rng.randf_range(8.0, 12.5)
			if span - s - w < 7.0:
				w = span - s
			var edge := _edge(side, x0, z0, x1, z1, lo + s + w * 0.5)
			var forced := _forced_kind(i, j, side, lo + s)
			# The first and last house of a side that owns the block's corners show a side wall to the cross street
			var open_lo: bool = owns and s <= 0.001
			var open_hi: bool = owns and s + w >= span - 0.001
			if _clear_of(zones, _edge(side, x0, z0, x1, z1, lo + s), SIDE_T[side], SIDE_N[side], w, float(depth[side])):
				_lot(g, doors, plates, rng, edge, SIDE_N[side], SIDE_T[side], w, float(depth[side]), inner, forced, open_lo, open_hi)
			else:
				_lot(Geo.new(), [], [], rng, edge, SIDE_N[side], SIDE_T[side], w, float(depth[side]), inner, forced, open_lo, open_hi, true)
			s += w
			# Some gaps between houses are lanes, with bicycles and a bin. Not at the corner: a lot must still follow.
			if span - s > 7.0 and rng.randf() < ALLEY_CHANCE:
				var lane := _edge(side, x0, z0, x1, z1, lo + s + ALLEY_GAP * 0.5)
				var lane_free := _clear_of(zones, _edge(side, x0, z0, x1, z1, lo + s), SIDE_T[side], SIDE_N[side], ALLEY_GAP, float(depth[side]))
				_alley(g if lane_free else Geo.new(), rng, lane, SIDE_N[side], SIDE_T[side], float(depth[side]))
				s += ALLEY_GAP

	# The bridge corners the houses left empty (addendum 22): a market in each, beyond the sloped path
	if j == -1:
		# The markets move south, towards the houses on this block's south side. The far edge of each market (v 12 before
		# the move) ends at least 2 m in front of those houses, whose front lies at most 13 m in from z1 (the deepest house).
		var market_dv := _market_dv(z0, z1)
		if _corner_listed(i, 1.0):
			_bridge_market(g, Vector2i(i, j), x0, z0, 1.0, market_dv)
		if _corner_listed(i + 1, -1.0):
			_bridge_market(g, Vector2i(i, j), x1, z0, -1.0, market_dv)
	# Street name plates on the facades, facing the street
	for side in 4:
		if rng.randf() < 0.6:
			continue
		var line := j + 1 if side == 0 else (j if side == 1 else (i + 1 if side == 2 else i))
		var ew := side < 2
		var names: Array = STREETS_EW if ew else STREETS_NS
		var nm := String(names[posmod(line, names.size())])
		# At the corner of the block, where the facades meet, as on Swedish street signs
		var plate_at := _edge(side, x0, z0, x1, z1, 1.2)
		if _clear_point(zones, plate_at):
			_plate(g, plates, plate_at, SIDE_N[side], SIDE_T[side], nm)


## The zones kept clear of houses beside a bridge (see BRIDGE_CORNER_SIDES): only on the block row beside the river.
## This block's west corner is next to the east side of street i; its east corner is next to the west side of street i + 1.
func _bridge_corner_zones(i: int, j: int, x0: float, z0: float, x1: float, z1: float) -> Array:
	var zones: Array = []
	if j != -1:
		return zones
	# The market moves south by _market_dv: the zone reaches as far, or a house could stand on the market's far stall (0.9.93)
	var depth: float = BRIDGE_CORNER_D + _market_dv(z0, z1)
	if _corner_listed(i, 1.0):
		zones.append(Rect2(x0, z0, BRIDGE_CORNER_W, depth))
	if _corner_listed(i + 1, -1.0):
		zones.append(Rect2(x1 - BRIDGE_CORNER_W, z0, BRIDGE_CORNER_W, depth))
	return zones


## How far south the bridge-corner markets move on a block (see _build_block): the far edge of each market ends 2 m in front of the
## deepest house (0.9.93: one formula, used by the markets and by the zones kept clear for them).
static func _market_dv(z0: float, z1: float) -> float:
	return maxf(0.0, (z1 - z0) - MARKET_HOUSE_DEPTH_MAX - 2.0 - 12.0)


static func _corner_listed(street: int, side: float) -> bool:
	for pair in BRIDGE_CORNER_SIDES:
		if int(pair[0]) == street and float(pair[1]) == side:
			return true
	return false


## The world rectangle for a corner's local rectangle (addendum 22): u runs from the bridge edge into the block (dir,
## +1 for the west corner, -1 for the east), v from the block's north edge z0. Returns [centre, half size] on the ground.
static func _market_rect(edge_x: float, z0: float, dir: float, u0: float, u1: float, v0: float, v1: float) -> Array:
	var xa := edge_x + dir * u0
	var xb := edge_x + dir * u1
	return [Vector3((xa + xb) * 0.5, 0.0, z0 + (v0 + v1) * 0.5), Vector3(absf(xb - xa) * 0.5, 0.0, (v1 - v0) * 0.5)]


static func _market_point(edge_x: float, z0: float, dir: float, u: float, v: float) -> Vector3:
	return Vector3(edge_x + dir * u, 0.0, z0 + v)


## A market in one corner the houses left empty (addendum 22). The corner's sloped path comes up from the north
## edge along the bridge side, so the walk through the corner stays clear: everything here lies at u + v of 17 or
## more, with a walkway of about 5 m between it and the path. A paved square, two stalls (a farmers' stall with a
## striped canopy, or a swap-meet table under a blue cloth) and a musician with a guitar.
func _bridge_market(g: Geo, key: Vector2i, edge_x: float, z0: float, dir: float, dv: float = 0.0) -> void:
	var tag := "%d_%d_%d" % [key.x, key.y, int(dir)]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, int(dir)))
	# dv moves the whole market south by that many metres (see _build_block); the layout is unchanged otherwise.
	var sq: Array = _market_rect(edge_x, z0, dir, 9.0, 14.0, 5.0 + dv, 12.0 + dv)
	g.quad(Vector3(sq[0].x, 0.07, sq[0].z), Vector3(sq[1].x, 0.0, 0.0), Vector3(0.0, 0.0, sq[1].z), Vector3.UP, PATH_C)
	var first := "farm" if rng.randf() < 0.6 else "swap"
	var second := ("swap" if first == "farm" else "farm") if rng.randf() < 0.5 else first
	_market_stall(g, rng, _market_rect(edge_x, z0, dir, 9.0, 11.4, 8.0 + dv, 9.6 + dv), first, tag + "a")
	_market_stall(g, rng, _market_rect(edge_x, z0, dir, 11.6, 14.0, 5.4 + dv, 7.0 + dv), second, tag + "b")
	var base := _market_point(edge_x, z0, dir, 12.6, 10.4 + dv)
	_market_figure(g, base, Color(MARKET_SHIRTS[rng.randi() % MARKET_SHIRTS.size()]), true)
	# the open guitar case at his feet, with a few coins in it
	g.box(Vector3(base.x, 0.08, base.z + 0.7), Vector3(0.6, 0.16, 0.4), MARKET_CASE)
	# the amplifier beside him
	var amp := _market_point(edge_x, z0, dir, 13.4, 10.6 + dv)
	g.box(Vector3(amp.x, 0.25, amp.z), Vector3(0.5, 0.5, 0.4), MARKET_AMP, true)


## One stall on its counter: `rect` from _market_rect. A farmers' stall has a striped canopy on four posts and crates
## of produce; a swap-meet stall has a blue cloth and things for sale. A vendor stands behind the counter.
func _market_stall(g: Geo, rng: RandomNumberGenerator, rect: Array, kind: String, tag: String = "") -> void:
	var c: Vector3 = rect[0]
	var h: Vector3 = rect[1]
	# The counter's E spot is in front of the vendor, on the walking side: the farmers' stall sells fruit, the swap meet clothes
	market_stalls[tag] = {"action": "market", "id": kind, "pos": Vector3(c.x, 0.0, c.z + h.z + 0.55), "reach": 2.6}
	g.box(Vector3(c.x, 0.45, c.z), Vector3(h.x * 2.0, 0.9, h.z * 2.0), BENCH_C, true)
	if kind == "farm":
		var shift := rng.randi() % AWNINGS.size()
		for k in 4:
			var sx := c.x - h.x + (float(k) + 0.5) * h.x * 0.5
			g.quad(Vector3(sx, 2.6, c.z), Vector3(h.x * 0.25, 0.0, 0.0), Vector3(0.0, 0.0, h.z + 0.25), Vector3.UP,
				Color(AWNINGS[(k + shift) % AWNINGS.size()]))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				# 3 cm shorter than the canopy is high, so the post tops do not flicker through the cloth
				g.box(Vector3(c.x + sx * h.x, 1.285, c.z + sz * h.z), Vector3(0.08, 2.57, 0.08), MARKET_POST)
		for k in 3:
			g.box(Vector3(c.x - h.x * 0.6 + float(k) * h.x * 0.6, 1.05, c.z), Vector3(0.5, 0.3, 0.5),
				Color(MARKET_PRODUCE[rng.randi() % MARKET_PRODUCE.size()]))
	else:
		g.quad(Vector3(c.x, 0.92, c.z), Vector3(h.x, 0.0, 0.0), Vector3(0.0, 0.0, h.z), Vector3.UP, MARKET_TARP)
		for k in 3:
			g.box(Vector3(c.x - h.x * 0.6 + float(k) * h.x * 0.6, 1.07, c.z), Vector3(0.3, 0.25, 0.3),
				Color(MARKET_PRODUCE[rng.randi() % MARKET_PRODUCE.size()]))
	_market_figure(g, Vector3(c.x, 0.0, c.z + h.z + 0.55), Color(MARKET_SHIRTS[rng.randi() % MARKET_SHIRTS.size()]), false)


## A person standing at `base`, built from boxes: legs, a solid body, arms, head and hair. With `guitar`, a guitar
## hangs at the side.
func _market_figure(g: Geo, base: Vector3, shirt: Color, guitar: bool) -> void:
	var x := base.x
	var z := base.z
	g.box(Vector3(x - 0.1, 0.4, z), Vector3(0.15, 0.8, 0.17), MARKET_TROUSERS)
	g.box(Vector3(x + 0.1, 0.4, z), Vector3(0.15, 0.8, 0.17), MARKET_TROUSERS)
	g.box(Vector3(x, 1.11, z), Vector3(0.46, 0.62, 0.28), shirt, true)
	g.box(Vector3(x - 0.31, 1.08, z), Vector3(0.12, 0.56, 0.12), shirt)
	g.box(Vector3(x + 0.31, 1.08, z), Vector3(0.12, 0.56, 0.12), shirt)
	g.box(Vector3(x, 1.57, z), Vector3(0.22, 0.24, 0.22), MARKET_SKIN)
	g.box(Vector3(x, 1.72, z), Vector3(0.24, 0.07, 0.24), MARKET_HAIR)
	if guitar:
		g.box(Vector3(x + 0.2, 1.0, z + 0.16), Vector3(0.3, 0.42, 0.09), MARKET_GUITAR)
		g.box(Vector3(x + 0.31, 1.42, z + 0.08), Vector3(0.06, 0.5, 0.05), MARKET_GUITAR)      # the neck, clear of the arm's outer side


## Whether a lot (or lane) that starts at `a`, runs `along` metres along `t`, and goes `depth` metres inwards
## (against `n`) stays clear of every zone.
static func _clear_of(zones: Array, a: Vector3, t: Vector3, n: Vector3, along: float, depth: float) -> bool:
	if zones.is_empty():
		return true
	var b := a + t * along
	var c := a - n * depth
	var d := b - n * depth
	var lo := Vector2(minf(minf(a.x, b.x), minf(c.x, d.x)), minf(minf(a.z, b.z), minf(c.z, d.z)))
	var hi := Vector2(maxf(maxf(a.x, b.x), maxf(c.x, d.x)), maxf(maxf(a.z, b.z), maxf(c.z, d.z)))
	var box := Rect2(lo, hi - lo)
	for zone in zones:
		if zone.intersects(box):
			return false
	return true


static func _clear_point(zones: Array, p: Vector3) -> bool:
	for zone in zones:
		if zone.has_point(Vector2(p.x, p.z)):
			return false
	return true


## A blue street name plate on a facade, with the name written on it later.
func _plate(g: Geo, plates: Array, edge: Vector3, n: Vector3, t: Vector3, text: String) -> void:
	var p := edge + n * 0.12 + Vector3.UP * 3.4
	# A plate on a house front is held by the house. Where no solid stands behind it (the edge of a park, a gap), a pole
	# from the ground holds it up. The check is made before the plate itself is added, so the plate cannot hold itself.
	var held := _solid_near(g, p + n * 0.08)
	g.box(p, _wall_size(t, n, 2.2, 0.06, 0.5), PLATE_BLUE, true)
	if not held:
		g.box(Vector3(p.x, 1.575, p.z), Vector3(0.1, 3.15, 0.1), Color("#5B6572"), true)
	# Sized to the plate, as the shop signs are (0.9.52): a long street name ran past its edges
	var font := "res://assets/fonts/FreeSerifBold.ttf"
	var size := _fit_plate(text, font, 30, 1.9)
	plates.append([text, Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), p + n * 0.08), Color.WHITE, size, font])


## True when a solid of the geometry lies within 0.35 m of `point`: the reach that the sign check uses.
static func _solid_near(g: Geo, point: Vector3) -> bool:
	for s in g.solids:
		var c: Vector3 = s[0]
		var h: Vector3 = (s[1] as Vector3) * 0.5
		if absf(point.x - c.x) <= h.x + 0.35 and absf(point.y - c.y) <= h.y + 0.35 and absf(point.z - c.z) <= h.z + 0.35:
			return true
	return false


## A small park, in one of PARK_STYLES layouts, so that no two look alike. Each layout has its own
## shape, paths, planting and features. The benches and playgrounds it makes are recorded in `parks`.
func _park(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary, plates: Array) -> void:
	match rng.randi() % PARK_STYLES:
		0:
			_park_pond(g, canopy, rng, x0, z0, x1, z1, parks, plates)
		1:
			_park_ring(g, canopy, rng, x0, z0, x1, z1, parks, plates)
		2:
			_park_diagonal(g, canopy, rng, x0, z0, x1, z1, parks)
		3:
			_park_formal(g, canopy, rng, x0, z0, x1, z1, parks, plates)
		4:
			_park_grove(g, canopy, rng, x0, z0, x1, z1, parks, plates)
		_:
			_park_play(g, canopy, rng, x0, z0, x1, z1, parks)
	# Some parks fly the Swedish flag on a pole in one corner
	if rng.randf() < 0.3:
		_flag(g, Vector3(x1 - 3.0, 0.1, z0 + 3.0), 6.0)


## A park with a pond or a stone square, two crossing paths, a grass mound, benches, a playground
## on the north side, and trees.
func _park_pond(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary, plates: Array) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var hx := (x1 - x0) * 0.5
	var hz := (z1 - z0) * 0.5
	_lawn(g, x0, z0, x1, z1, LAWN if rng.randf() < 0.6 else LAWN_DARK)
	g.quad(Vector3(cx, 0.1, cz), Vector3(hx - 1.0, 0, 0), Vector3(0, 0, 0.9), Vector3.UP, PATH_C)
	g.quad(Vector3(cx, 0.1, cz), Vector3(0, 0, hz - 1.0), Vector3(0.9, 0, 0), Vector3.UP, PATH_C)
	if rng.randf() < 0.5:
		g.quad(Vector3(cx + 6.0, 0.13, cz - 6.0), Vector3(3.0, 0, 0), Vector3(0, 0, 3.0), Vector3.UP, WATER_C)
	else:
		g.box(Vector3(cx - 6.0, 0.35, cz - 6.0), Vector3(2.4, 0.7, 2.4), STONE, true)
		if rng.randf() < 0.6:
			_statue(g, plates, Vector3(cx - 6.0, 0.7, cz - 6.0), rng.randi() % STATUE_KINDS)
	# Some parks have a grass mound in the corner away from the pond and the stone
	var mound := Rect2()
	if rng.randf() < 0.5:
		_mound(g, cx - 11.0, cz - 11.0)
		mound = Rect2(cx - 14.4, cz - 14.4, 6.8, 6.8)
	for k in 2:
		_bench(g, parks, Vector3(cx - 3.0 + 6.0 * float(k), 0.0, cz + 3.6), Vector2(0.0, -1.0))
	var play := Rect2()
	if rng.randf() < 0.3:
		var px := cx + 5.0 if rng.randf() < 0.5 else cx - 14.0
		play = Rect2(px, cz + 5.0, 9.0, 9.0)
		_playground(g, play, rng.randi() % PLAY_VARIANTS)
		parks["play"].append(play)
	for k in 9:
		var p := Vector3(rng.randf_range(x0 + 3.0, x1 - 3.0), 0.0, rng.randf_range(z0 + 3.0, z1 - 3.0))
		if absf(p.x - cx) < 2.0 or absf(p.z - cz) < 2.0 or play.has_point(Vector2(p.x, p.z)) or mound.has_point(Vector2(p.x, p.z)):
			continue
		_tree_or_birch(g, canopy, rng, p, rng.randf_range(0.9, 1.3))


## A park with a round pond on a ring path: benches on the four sides turned to the middle, a fountain
## or a statue on an island in the pond, and trees round the edge.
func _park_ring(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary, plates: Array) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	_lawn(g, x0, z0, x1, z1, LAWN)
	_annulus(g, Vector3(cx, 0.1, cz), 7.6, 10.2, PATH_C)
	# A grass hill in one corner, clear of the ring path (0.9.30; fixed place, so no random draw changes)
	_mound(g, cx + 11.0, cz - 11.0)
	_disc(g, Vector3(cx, 0.09, cz), 6.2, STONE)
	_disc(g, Vector3(cx, 0.13, cz), 5.2, WATER_C)
	var island := Vector3(cx, 0.16, cz)
	_disc(g, island, 2.4, STONE)
	if rng.randf() < 0.5:
		_statue(g, plates, island, rng.randi() % STATUE_KINDS)
	else:
		g.box(Vector3(cx, 1.06, cz), Vector3(0.8, 1.8, 0.8), STONE, true)
		g.box(Vector3(cx, 2.06, cz), Vector3(1.6, 0.2, 1.6), STONE)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var c := Vector3(cx + cos(a) * 12.6, 0.0, cz + sin(a) * 12.6)
		_bench(g, parks, c, _face_toward(Vector2(c.x, c.z), Vector2(cx, cz)))
	for k in 8:
		var a := TAU * (float(k) + 0.5) / 8.0
		_tree_or_birch(g, canopy, rng, Vector3(cx + cos(a) * 14.6, 0.0, cz + sin(a) * 14.6), rng.randf_range(0.9, 1.2))


## A park with a diagonal path from one corner to the other, birches in pairs along it, benches on
## the lawn turned to the path, and sometimes a playground in the far corner.
func _park_diagonal(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary) -> void:
	_lawn(g, x0, z0, x1, z1, LAWN_DARK)
	var a := Vector3(x0 + 2.5, 0.1, z0 + 2.5)
	var b := Vector3(x1 - 2.5, 0.1, z1 - 2.5)
	_path_seg(g, a, b, 2.6, PATH_C)
	var side := Vector3(-(b - a).z, 0.0, (b - a).x).normalized() * 2.6
	for k in range(1, 6):
		var p := a.lerp(b, float(k) / 6.0)
		_birch(g, canopy, Vector3(p.x, 0.0, p.z) + side, rng.randf_range(0.9, 1.1))
		_birch(g, canopy, Vector3(p.x, 0.0, p.z) - side, rng.randf_range(0.9, 1.1))
	for t in [0.3, 0.7]:
		var p := a.lerp(b, t)
		var c := Vector3(p.x, 0.0, p.z) + side.normalized() * 5.2
		_bench(g, parks, c, _face_toward(Vector2(c.x, c.z), Vector2(p.x, p.z)))
	if rng.randf() < 0.6:
		var rect := Rect2(x1 - 12.0, z0 + 3.0, 9.0, 9.0)
		_playground(g, rect, rng.randi() % PLAY_VARIANTS)
		parks["play"].append(rect)


## A formal garden: a square path round a statue in the middle, flower beds in the four corners and
## a bench on each side, turned to the statue.
func _park_formal(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary, plates: Array) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	_lawn(g, x0, z0, x1, z1, LAWN)
	_square_ring(g, cx, cz, 4.4, 6.2, 0.1, PATH_C)
	_statue(g, plates, Vector3(cx, 0.1, cz), rng.randi() % STATUE_KINDS)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_flower_bed(g, rng, cx + sx * 10.5, cz + sz * 10.5)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var c := Vector3(cx + cos(a) * 12.6, 0.0, cz + sin(a) * 12.6)
		_bench(g, parks, c, _face_toward(Vector2(c.x, c.z), Vector2(cx, cz)))


## A birch grove: birches all over the lawn, and a round clearing in the middle with two benches
## facing a statue (most of the time).
func _park_grove(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary, plates: Array) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	_lawn(g, x0, z0, x1, z1, LAWN_DARK)
	_disc(g, Vector3(cx, 0.1, cz), 6.0, PATH_C)
	# A grass hill in one corner, among the birches (0.9.30; fixed place, so no random draw changes)
	_mound(g, cx - 11.0, cz + 11.0)
	for k in 18:
		var p := Vector3(rng.randf_range(x0 + 2.5, x1 - 2.5), 0.0, rng.randf_range(z0 + 2.5, z1 - 2.5))
		if Vector2(p.x - cx, p.z - cz).length() < 8.5:
			continue
		_birch(g, canopy, p, rng.randf_range(0.9, 1.4))
	_bench(g, parks, Vector3(cx - 6.6, 0.0, cz), Vector2(1.0, 0.0))
	_bench(g, parks, Vector3(cx + 6.6, 0.0, cz), Vector2(-1.0, 0.0))
	if rng.randf() < 0.6:
		_statue(g, plates, Vector3(cx, 0.1, cz), rng.randi() % STATUE_KINDS)


## A park built round its playground: the playground in the middle, four benches round it facing in,
## and a birch or a tree in each corner.
func _park_play(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float,
		parks: Dictionary) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	_lawn(g, x0, z0, x1, z1, LAWN)
	var rect := Rect2(cx - 4.5, cz - 4.5, 9.0, 9.0)
	_playground(g, rect, rng.randi() % PLAY_VARIANTS)
	parks["play"].append(rect)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var c := Vector3(cx + cos(a) * 7.0, 0.0, cz + sin(a) * 7.0)
		_bench(g, parks, c, _face_toward(Vector2(c.x, c.z), Vector2(cx, cz)))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_tree_or_birch(g, canopy, rng, Vector3(cx + sx * 13.0, 0.0, cz + sz * 13.0), 1.1)


## A bench at `c`, facing `face` (one of the four directions; (0, -1) faces -z). The sitter sits on the
## seat with the backrest behind them, and the seat is recorded for passers-by to use.
func _bench(g: Geo, parks: Dictionary, c: Vector3, face: Vector2) -> void:
	var across_x := absf(face.x) > 0.5      # facing along x, so the bench runs along z
	var seat := Vector3(0.5, 0.1, 1.6) if across_x else Vector3(1.6, 0.1, 0.5)
	var back := Vector3(0.08, 0.5, 1.6) if across_x else Vector3(1.6, 0.5, 0.08)
	var fw := Vector3(face.x, 0.0, face.y)
	g.box(Vector3(c.x, 0.42, c.z), seat, BENCH_C, true)
	g.box(Vector3(c.x, 0.72, c.z) - fw * 0.26, back, BENCH_C, true)
	parks["seats"].append({"pos": Vector3(c.x, 0.0, c.z) - fw * 0.06, "taken": false, "face": face})


## The bench direction (one of the four) that looks most nearly from `from` towards `to`.
func _face_toward(from: Vector2, to: Vector2) -> Vector2:
	var d := to - from
	if absf(d.x) > absf(d.y):
		return Vector2(signf(d.x), 0.0)
	return Vector2(0.0, signf(d.y))


## A lawn over the rectangle from (x0, z0) to (x1, z1).
func _lawn(g: Geo, x0: float, z0: float, x1: float, z1: float, col: Color) -> void:
	g.quad(Vector3((x0 + x1) * 0.5, 0.06, (z0 + z1) * 0.5), Vector3((x1 - x0) * 0.5, 0, 0),
		Vector3(0, 0, (z1 - z0) * 0.5), Vector3.UP, col)


## A straight path from a to b, `w` wide, on the ground.
func _path_seg(g: Geo, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := b - a
	var across := Vector3(-d.z, 0.0, d.x).normalized() * (w * 0.5)
	g.quad((a + b) * 0.5, d * 0.5, across, Vector3.UP, col)


## A square ring of path, from half-width r0 (inside) to r1 (outside), round (cx, cz) at height y.
func _square_ring(g: Geo, cx: float, cz: float, r0: float, r1: float, y: float, col: Color) -> void:
	var m := (r0 + r1) * 0.5
	var w := (r1 - r0) * 0.5
	g.quad(Vector3(cx, y, cz + m), Vector3(r1, 0, 0), Vector3(0, 0, w), Vector3.UP, col)
	g.quad(Vector3(cx, y, cz - m), Vector3(r1, 0, 0), Vector3(0, 0, w), Vector3.UP, col)
	g.quad(Vector3(cx + m, y, cz), Vector3(w, 0, 0), Vector3(0, 0, r0), Vector3.UP, col)
	g.quad(Vector3(cx - m, y, cz), Vector3(w, 0, 0), Vector3(0, 0, r0), Vector3.UP, col)


## A flat disc on the ground (or at height c.y), `r` across, as a fan of triangles.
func _disc(g: Geo, c: Vector3, r: float, col: Color, n: int = 24) -> void:
	for k in n:
		var a0 := TAU * float(k) / float(n)
		var a1 := TAU * float(k + 1) / float(n)
		g.tri(c, c + Vector3(cos(a0) * r, 0.0, sin(a0) * r), c + Vector3(cos(a1) * r, 0.0, sin(a1) * r), Vector3.UP, col)


## A flat ring from radius r0 (inside) out to r1 (outside), at the height of c: a path round a pond.
func _annulus(g: Geo, c: Vector3, r0: float, r1: float, col: Color, n: int = 24) -> void:
	for k in n:
		var a0 := TAU * float(k) / float(n)
		var a1 := TAU * float(k + 1) / float(n)
		var o0 := c + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
		var o1 := c + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		var i0 := c + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var i1 := c + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
		g.tri(o0, o1, i1, Vector3.UP, col)
		g.tri(o0, i1, i0, Vector3.UP, col)


## A solid frustum, such as a vase or a drum: a ring of radius ra at height ya, a ring of radius rb at
## height yb, and a flat top at yb. Its sides lean out or in, with their normals pointing out.
## A solid frustum (0.9.62): `solid` adds a convex collider of its rings, so people walk round it, not through it.
func _frustum(g: Geo, c: Vector3, ra: float, ya: float, rb: float, yb: float, col: Color, n: int = 12, solid: bool = false) -> void:
	var ring := PackedVector3Array()
	for k in n:
		var a0 := TAU * float(k) / float(n)
		var a1 := TAU * float(k + 1) / float(n)
		var p0 := Vector3(c.x + cos(a0) * ra, ya, c.z + sin(a0) * ra)
		var p1 := Vector3(c.x + cos(a1) * ra, ya, c.z + sin(a1) * ra)
		var q0 := Vector3(c.x + cos(a0) * rb, yb, c.z + sin(a0) * rb)
		var q1 := Vector3(c.x + cos(a1) * rb, yb, c.z + sin(a1) * rb)
		var mid := TAU * (float(k) + 0.5) / float(n)
		var nrm := Vector3(cos(mid) * (yb - ya), ra - rb, sin(mid) * (yb - ya)).normalized()
		g.tri(p0, p1, q1, nrm, col)
		g.tri(p0, q1, q0, nrm, col)
		ring.append(p0)
		ring.append(q0)
	_disc(g, Vector3(c.x, yb, c.z), rb, col, n)
	if solid:
		g.hull(ring)


## A flower bed: a stone kerb round a patch of soil, with a 3 by 3 block of flowers.
func _flower_bed(g: Geo, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	g.box(Vector3(cx, 0.2, cz), Vector3(4.4, 0.25, 4.4), STONE)
	g.quad(Vector3(cx, 0.33, cz), Vector3(1.9, 0, 0), Vector3(0, 0, 1.9), Vector3.UP, SOIL)
	for i in 3:
		for j in 3:
			var col := Color(FLOWERS[rng.randi() % FLOWERS.size()])
			g.box(Vector3(cx + (float(i) - 1.0) * 1.2, 0.5, cz + (float(j) - 1.0) * 1.2), Vector3(0.5, 0.36, 0.5), col)


## A birch: a white trunk with dark bands, and a slim, pale crown.
func _birch(g: Geo, canopy: Array, p: Vector3, s: float) -> void:
	if _on_street_band(p):
		return      # never on a road or a pavement (see _on_street_band)
	g.box(Vector3(p.x, 1.4 * s, p.z), Vector3(0.24, 2.8 * s, 0.24), BIRCH_BARK, true)
	for k in 3:
		g.box(Vector3(p.x, (0.7 + 0.8 * float(k)) * s, p.z), Vector3(0.26, 0.06 * s, 0.26), BIRCH_MARK)
	canopy.append(Transform3D(Basis.from_scale(Vector3(0.8, 1.2, 0.8) * s), Vector3(p.x, 3.4 * s, p.z)))


## A birch or a tree, at random (about two in five are birches).
func _tree_or_birch(g: Geo, canopy: Array, rng: RandomNumberGenerator, p: Vector3, s: float) -> void:
	if _on_street_band(p):
		return      # a tree is never on a road or a pavement: the special blocks place them at fixed offsets
	if rng.randf() < 0.4:
		_birch(g, canopy, p, s)
	else:
		_tree(g, canopy, p, s)


## True when a point is on a city street's road or its pavement, out to the building line: ROAD / 2 + WALK from the
## street's centre, on the street lines as line_of gives them (the grid moved by X_SHIFT and Z_SHIFT). The old town
## is built by hand (world.gd), and the river's bridges are not on this grid, so both are left alone.
static func _on_street_band(p: Vector3) -> bool:
	if TOWN.has_point(Vector2(p.x, p.z)):
		return false
	if p.z > RIVER_Z0 - 2.0 and p.z < RIVER_Z1 + 2.0:
		return false
	var reach := ROAD * 0.5 + WALK + 0.2
	for k in range(-LIMIT, LIMIT + 1):
		if absf(p.x - line_of(0, k)) < reach or absf(p.z - line_of(1, k)) < reach:
			return true
	return false


## A Swedish flag on a pole: a blue field with a yellow Nordic cross, flying from the top of the pole.
func _flag(g: Geo, base: Vector3, h: float) -> void:
	g.box(Vector3(base.x, base.y + h * 0.5, base.z), Vector3(0.08, h, 0.08), POLE, true)
	var fy := base.y + h - 0.8
	var fx := base.x + 0.7
	var fz := base.z
	g.quad(Vector3(fx, fy, fz), Vector3(0.7, 0, 0), Vector3(0, 0.45, 0), Vector3(0, 0, 1), FLAG_BLUE)
	g.quad(Vector3(fx, fy, fz), Vector3(0.7, 0, 0), Vector3(0, 0.45, 0), Vector3(0, 0, -1), FLAG_BLUE)
	g.quad(Vector3(base.x + 0.5, fy, fz + 0.01), Vector3(0.1, 0, 0), Vector3(0, 0.45, 0), Vector3(0, 0, 1), FLAG_YELLOW)
	g.quad(Vector3(fx, fy, fz + 0.01), Vector3(0.7, 0, 0), Vector3(0, 0.07, 0), Vector3(0, 0, 1), FLAG_YELLOW)


## A statue on a stone plinth, with a brass plaque on the pedestal's front (facing +z) that names it in
## Swedish. `base` is the ground under the plinth, or the top of a stone block.
func _statue(g: Geo, plates: Array, base: Vector3, kind: int) -> void:
	var bx := base.x
	var by := base.y
	var bz := base.z
	var bronze := Color("#5E6B4E")
	g.box(Vector3(bx, by + 0.15, bz), Vector3(1.3, 0.3, 1.3), STONE, true)
	g.box(Vector3(bx, by + 0.75, bz), Vector3(0.9, 0.9, 0.9), STONE, true)
	g.box(Vector3(bx, by + 1.25, bz), Vector3(1.1, 0.1, 1.1), STONE)
	var top := by + 1.3
	match kind:
		0:
			# A girl standing, holding a book
			g.box(Vector3(bx, top + 0.35, bz), Vector3(0.42, 0.7, 0.3), bronze)
			g.box(Vector3(bx, top + 0.92, bz), Vector3(0.26, 0.26, 0.26), bronze)
			g.box(Vector3(bx, top + 0.5, bz + 0.2), Vector3(0.28, 0.04, 0.22), BRASS)
		1:
			# A horse, facing +x
			g.box(Vector3(bx, top + 0.95, bz), Vector3(1.1, 0.5, 0.4), bronze)
			for sx in [-0.4, 0.4]:
				for sz in [-0.14, 0.14]:
					g.box(Vector3(bx + sx, top + 0.4, bz + sz), Vector3(0.1, 0.8, 0.1), bronze)
			g.box(Vector3(bx + 0.5, top + 1.3, bz), Vector3(0.25, 0.5, 0.25), bronze)
			g.box(Vector3(bx + 0.68, top + 1.5, bz), Vector3(0.38, 0.22, 0.26), bronze)
			g.box(Vector3(bx - 0.6, top + 1.0, bz), Vector3(0.18, 0.3, 0.1), bronze)
		2:
			# A bird on a tall column
			g.box(Vector3(bx, top + 0.9, bz), Vector3(0.4, 1.8, 0.4), STONE)
			g.box(Vector3(bx, top + 2.0, bz), Vector3(0.5, 0.3, 0.3), bronze)
			g.box(Vector3(bx + 0.25, top + 2.25, bz), Vector3(0.22, 0.22, 0.22), bronze)
			g.box(Vector3(bx - 0.05, top + 2.12, bz), Vector3(0.35, 0.06, 0.25), bronze)
		3:
			# A water carrier: a vase on a foot
			_frustum(g, Vector3(bx, 0.0, bz), 0.22, top, 0.42, top + 0.5, bronze)
			_frustum(g, Vector3(bx, 0.0, bz), 0.42, top + 0.5, 0.18, top + 1.0, bronze)
			g.box(Vector3(bx, top + 1.1, bz), Vector3(0.2, 0.2, 0.2), bronze)
		_:
			# A poet with a hat and a book in one hand
			g.box(Vector3(bx, top + 0.4, bz), Vector3(0.5, 0.8, 0.32), bronze)
			g.box(Vector3(bx, top + 1.02, bz), Vector3(0.26, 0.26, 0.26), bronze)
			g.box(Vector3(bx, top + 1.18, bz), Vector3(0.36, 0.06, 0.36), bronze)
			g.box(Vector3(bx, top + 1.27, bz), Vector3(0.22, 0.14, 0.22), bronze)
			g.box(Vector3(bx + 0.3, top + 0.5, bz + 0.1), Vector3(0.2, 0.03, 0.15), BRASS)
	g.box(Vector3(bx, by + 0.75, bz + 0.47), Vector3(0.7, 0.2, 0.03), BRASS)
	plates.append([STATUE_NAMES[kind], Transform3D(Basis.IDENTITY, Vector3(bx, by + 0.75, bz + 0.5)), Color("#2B2118"), 18])


## A gentle grass mound in a park's corner: an eight-sided frustum, 0.55 m high, that you can walk
## up. Its sides lean about 19 degrees, which is walkable, and its collider is the convex hull of its rings.
func _mound(g: Geo, cx: float, cz: float) -> void:
	var y0 := 0.07
	var y1 := y0 + MOUND_H
	var up := Vector3.UP
	var base := PackedVector3Array()
	var top := PackedVector3Array()
	for k in 8:
		var a := TAU * float(k) / 8.0
		base.append(Vector3(cx + cos(a) * MOUND_R, y0, cz + sin(a) * MOUND_R))
		top.append(Vector3(cx + cos(a) * MOUND_TOP, y1, cz + sin(a) * MOUND_TOP))
	var top_c := Vector3(cx, y1, cz)
	for k in 8:
		var k2 := (k + 1) % 8
		var mid := TAU * (float(k) + 0.5) / 8.0
		# The side leans in and up, so its outward normal is up as well as out
		var n := Vector3(cos(mid) * MOUND_H, MOUND_R - MOUND_TOP, sin(mid) * MOUND_H).normalized()
		g.tri(base[k], base[k2], top[k2], n, LAWN)
		g.tri(base[k], top[k2], top[k], n, LAWN)
		g.tri(top_c, top[k], top[k2], up, LAWN)
	g.hull(base + top)


## A playground on a park's lawn, in one of PLAY_VARIANTS designs: a sandpit, swings and a slide; a
## climbing frame with a ladder, a net and a slide; or a roundabout and a seesaw. `rect` is the ground
## the children play on (see _park); the equipment sits inside it.
func _playground(g: Geo, rect: Rect2, variant: int) -> void:
	var c := rect.get_center()
	match variant:
		1:
			_climbing_frame(g, c)
		2:
			_roundabout(g, c)
		_:
			_classic_play(g, c)


## The classic playground: a sandpit in a wooden frame, a swing set, and a platform with a slide.
func _classic_play(g: Geo, c: Vector2) -> void:
	var cx := c.x
	var cz := c.y
	# A sandpit: a wooden frame round a square of sand
	var sx := cx - 2.4
	var sz := cz - 2.0
	g.quad(Vector3(sx, 0.08, sz), Vector3(1.3, 0, 0), Vector3(0, 0, 1.3), Vector3.UP, PLAY_SAND)
	for side in [-1.0, 1.0]:
		g.box(Vector3(sx + side * 1.45, 0.14, sz), Vector3(0.2, 0.28, 3.1), WOOD, true)
		g.box(Vector3(sx, 0.14, sz + side * 1.45), Vector3(3.1, 0.28, 0.2), WOOD, true)
	# A swing set: two posts at each end, a bar across, and two seats on ropes
	var zs := cz + 2.9
	for x in [cx - 3.6, cx - 0.4]:
		for dz in [-0.6, 0.6]:
			g.box(Vector3(x, 1.15, zs + dz), Vector3(0.1, 2.3, 0.1), POLE, true)
	g.box(Vector3(cx - 2.0, 2.3, zs), Vector3(3.4, 0.12, 0.12), POLE, true)
	for x in [cx - 2.8, cx - 1.2]:
		g.box(Vector3(x, 1.1, zs), Vector3(0.45, 0.06, 0.3), PLAY_BLUE, true)
		for dx in [-0.18, 0.18]:
			g.box(Vector3(x + dx, 1.7, zs), Vector3(0.02, 1.15, 0.02), POLE, true)
	# A platform, with a slide down its far side to the ground
	g.box(Vector3(cx + 2.0, 0.8, cz - 2.2), Vector3(1.6, 1.6, 1.6), PLAY_YELLOW, true)
	_plank(g, Vector3(cx + 2.8, 1.6, cz - 2.2), Vector3(cx + 4.4, 0.0, cz - 2.2), 0.25, PLAY_RED)


## A climbing frame: a cube of yellow poles and rails, with a ladder up the west side, a rope net on
## the east side and a slide down the north side onto a patch of sand.
func _climbing_frame(g: Geo, c: Vector2) -> void:
	var cx := c.x
	var cz := c.y
	g.quad(Vector3(cx, 0.08, cz), Vector3(2.4, 0, 0), Vector3(0, 0, 2.4), Vector3.UP, PLAY_SAND)
	var h := 2.4
	for x in [cx - 1.5, cx + 1.5]:
		for z in [cz - 1.5, cz + 1.5]:
			g.box(Vector3(x, h * 0.5, z), Vector3(0.12, h, 0.12), PLAY_YELLOW, true)
	for side in [-1.0, 1.0]:
		g.box(Vector3(cx, h, cz + side * 1.5), Vector3(3.12, 0.12, 0.12), PLAY_YELLOW)
		g.box(Vector3(cx + side * 1.5, h, cz), Vector3(0.12, 0.12, 3.12), PLAY_YELLOW)
		g.box(Vector3(cx, 1.2, cz + side * 1.5), Vector3(3.0, 0.08, 0.08), PLAY_YELLOW, true)
		g.box(Vector3(cx + side * 1.5, 1.2, cz), Vector3(0.08, 0.08, 3.0), PLAY_YELLOW, true)
	# A ladder on the west side: two rails and the rungs between them
	var lx := cx - 2.0
	for dz in [-0.4, 0.4]:
		g.box(Vector3(lx, h * 0.5, cz + dz), Vector3(0.08, h, 0.08), WOOD, true)
	for k in 5:
		g.box(Vector3(lx, 0.3 + 0.45 * float(k), cz), Vector3(0.1, 0.06, 0.9), WOOD, true)
	# A rope net on the east side
	g.quad(Vector3(cx + 1.5, 1.2, cz), Vector3(0, 0, 1.2), Vector3(0, 1.2, 0), Vector3(1, 0, 0), ROPE)
	# A slide down the north side
	_plank(g, Vector3(cx, h, cz - 1.5), Vector3(cx, 0.05, cz - 3.6), 0.4, PLAY_RED)


## A roundabout (a drum with a roof on four posts) and a seesaw beside it.
func _roundabout(g: Geo, c: Vector2) -> void:
	var ctr := Vector3(c.x - 1.6, 0.0, c.y)
	_frustum(g, ctr, 2.0, 0.1, 2.0, 0.5, PLAY_RED, 16, true)
	for k in 4:
		var a := TAU * float(k) / 4.0 + PI * 0.25
		g.box(Vector3(ctr.x + cos(a) * 1.6, 1.2, ctr.z + sin(a) * 1.6), Vector3(0.1, 2.2, 0.1), POLE, true)
	_frustum(g, ctr + Vector3(0.0, 2.3, 0.0), 2.1, 2.3, 2.1, 2.4, PLAY_YELLOW, 16)
	# The seesaw: a post with a board across it, to the east
	g.box(Vector3(c.x + 2.6, 0.2, c.y), Vector3(0.3, 0.4, 0.3), POLE, true)
	g.box(Vector3(c.x + 2.6, 0.5, c.y), Vector3(3.6, 0.1, 0.5), PLAY_BLUE, true)


## A sloping panel from `a` down to `b`, `half_w` wide either side, facing up (a slide).
func _plank(g: Geo, a: Vector3, b: Vector3, half_w: float, col: Color) -> void:
	var dir := (b - a).normalized()
	var up_n := Vector3(-dir.y, dir.x, 0.0).normalized()
	g.quad((a + b) * 0.5, Vector3(0, 0, half_w), (b - a) * 0.5, up_n, col)


## The first lot on the street side of blocks (2, 0) and (4, 0): the starter
## home and the bike shop. (Block (3, 0) is the hospital, see HOSPITAL_BLOCK.)
func _forced_kind(i: int, j: int, side: int, s: float) -> String:
	if j != 0 or side != 1 or s > 0.5:
		return ""
	if i == 2:
		return "home"
	if i == 4:
		return "bike"
	return ""


## A point on one side of a block, `s` metres along it.
func _edge(side: int, x0: float, z0: float, x1: float, z1: float, s: float) -> Vector3:
	match side:
		0:
			return Vector3(x0 + s, 0.0, z1)
		1:
			return Vector3(x0 + s, 0.0, z0)
		2:
			return Vector3(x1, 0.0, z0 + s)
	return Vector3(x0, 0.0, z0 + s)


## A box `along` metres wide along the wall, `out` deep and `high` tall.
func _wall_size(t: Vector3, n: Vector3, along: float, out: float, high: float) -> Vector3:
	return Vector3(absf(t.x) * along + absf(n.x) * out, high, absf(t.z) * along + absf(n.z) * out)


## One house on a block side. `edge` is the middle of its street-facing wall, `n` points out
## to the street and `t` runs along the wall. This decides what the house is (its floors,
## colour, shop, flower boxes and balconies), records its door and makes its sign. The house
## itself is drawn later by facade.gd, from the choices queued here (see _step_job).
func _lot(g: Geo, doors: Array, plates: Array, rng: RandomNumberGenerator, edge: Vector3, n: Vector3, t: Vector3,
		w: float, depth: float, inner: bool, forced: String, open_lo: bool, open_hi: bool, cleared: bool = false) -> void:
	var floors := rng.randi_range(4, 6) if inner else rng.randi_range(3, 4)
	var palette: Array = FACADES_INNER if inner else FACADES
	var facade := Color(String(palette[rng.randi() % palette.size()]))
	# A stoop lifts the room floor to its top step (see facade.gd, _stoop)
	var stoop := w >= 3.4 and forced == "" and rng.randf() < 0.35
	# What kind of place is behind the door
	var kind := "shop"
	var r := rng.randf()
	if r >= 0.45 and r < 0.7:
		kind = "cafe"
	elif r >= 0.7:
		kind = "home"
	if forced != "":
		kind = forced
	# Flower boxes and balconies, one choice per window place (-2: no window, the door is there)
	var bays := maxi(2, int(w / 3.4))
	var bay_w := w / float(bays)
	var flowers: Array = []
	var balconies: Array = []
	for f in floors:
		for b in bays:
			var tpos := -w * 0.5 + (float(b) + 0.5) * bay_w
			if f == 0 and absf(tpos) < 1.3:
				flowers.append(-2)
				balconies.append(false)
				continue
			var flower: int = -1
			if rng.randf() < 0.3:
				flower = rng.randi() % FLOWERS.size()
			flowers.append(flower)
			balconies.append(f >= 1 and rng.randf() < 0.12)
	var awning := Color(String(AWNINGS[0]))
	if kind != "home":
		awning = Color(String(AWNINGS[rng.randi() % AWNINGS.size()]))
	# A number of its own for the house's looks (roof, trim, door colour), from where it stands
	var look: int = int(absf(edge.x * 7.3 + edge.z * 13.7) * 10.0) % 100000
	# The architecture of the house: brick, timber, concrete, glass or Art Nouveau, from its place
	var arch := _arch_for(look, inner)
	var lot_facade := facade
	var lot_trim := Facade.trim_colour(look)
	var lot_roof: int = Facade.roof_kind(look, inner)
	if arch == "brick":
		lot_facade = Color(String(ARCH_BRICK[look % ARCH_BRICK.size()]))
		lot_trim = Color("#F4EBDD")
		lot_roof = 0
	elif arch == "timber":
		lot_facade = Color(String(ARCH_TIMBER[look % ARCH_TIMBER.size()]))
		lot_trim = Color("#4A3425")
		lot_roof = 0
	elif arch == "modern":
		lot_facade = Color(String(ARCH_CONCRETE[look % ARCH_CONCRETE.size()]))
		lot_trim = Color("#3A3D42")
		lot_roof = 2
	elif arch == "glass":
		lot_facade = Color(String(ARCH_GLASS[look % ARCH_GLASS.size()]))
		lot_trim = Color("#263642")
		lot_roof = 2
	elif arch == "art":
		lot_facade = Color(String(ARCH_ART[look % ARCH_ART.size()]))
		lot_trim = Color("#3E6B5C")
		lot_roof = 1
	var lots: Array = _job["lots"]
	if not cleared:
		lots.append({"edge": edge, "n": n, "t": t, "w": w, "depth": depth, "floors": floors, "bays": bays,
		"facade": lot_facade, "base": Facade.base_colour(lot_facade, look), "trim": lot_trim, "roof": lot_roof,
		"kind": kind, "stoop": stoop, "awning": awning,
		"seed": look, "detail": int(_job["detail"]), "inner": inner, "flowers": flowers, "balconies": balconies,
		"open_lo": open_lo, "open_hi": open_hi})
	var service := "none"
	var door_name := ""
	var door_en := ""
	var door_kind := kind      # the room kind (interior.gd); a bakery or pharmacy has a room of its own
	if kind == "home" and forced == "home":
		door_name = "Ditt hem"
		door_en = "Your home (you rent it)"
		service = "home"
	elif kind == "bike":
		var bike_owner := String(SHOP_OWNERS[rng.randi() % SHOP_OWNERS.size()])
		door_name = "Cykelbutiken " + bike_owner
		door_en = bike_owner + "'s bike shop"
		service = "bike"
	elif kind == "home":
		door_name = "Lägenhet"
		door_en = "flat"
	else:
		var kinds: Array = SHOP_KINDS[kind]
		var pick: Array = kinds[rng.randi() % kinds.size()]
		var owner := String(SHOP_OWNERS[rng.randi() % SHOP_OWNERS.size()])
		door_name = "%s %s" % [String(pick[0]), owner]
		door_en = "%s %s" % [owner, String(pick[1])]
		service = String(pick[2])
		if pick.size() > 3:
			door_kind = String(pick[3])
	# "street" is the axis of the street the door opens onto (0 along x, 1 along z), for passers-by to visit
	# "inward" points into the building (0.9.75): the walk-through check (world.gd, doorway_walked_through) uses it
	var door := {"front": edge + n * 0.7, "kind": door_kind, "name": door_name, "name_en": door_en,
		"seed": rng.randi(), "npc": "", "service": service, "owner": forced == "home",
		"street": 0 if absf(n.z) > 0.5 else 1, "inward": -n}
	if not cleared:
		doors.append(door)
	if kind != "home":
		_shop_sign(g, plates, rng, edge, n, t, w, door_name)


## The lane between two houses: its ground, some bicycles parked back along it, and a wheelie bin
## by the street. Nobody walks in it; it is seen through the gap.
func _alley(g: Geo, rng: RandomNumberGenerator, edge: Vector3, n: Vector3, t: Vector3, depth: float) -> void:
	var up := Vector3.UP
	g.quad(edge - n * (depth * 0.5) + up * 0.04, t * (ALLEY_GAP * 0.5), n * (depth * 0.5), up, ALLEY_GROUND)
	var count := 1 + rng.randi() % 3
	for k in count:
		var across := (float(k) - float(count - 1) * 0.5) * 0.7
		var base := edge + t * across - n * (3.5 + rng.randf() * 2.0) + up * 0.04
		var col := Color(String(BIKE_COLOURS[rng.randi() % BIKE_COLOURS.size()]))
		_parked_bike(g, base, n, t, col)
	var bin := edge - n * 1.1 + t * (ALLEY_GAP * 0.5 - 0.5)
	g.box(bin + up * 0.55, _wall_size(t, n, 0.6, 0.8, 1.1), BIN)


## A bicycle standing on its base point, its length along `n` (the wall's depth), leaning nowhere.
## Two wheels as flat boxes, a frame tube, a handlebar and a saddle.
func _parked_bike(g: Geo, base: Vector3, n: Vector3, t: Vector3, col: Color) -> void:
	var up := Vector3.UP
	g.box(base + n * -0.55 + up * 0.33, _wall_size(t, n, 0.05, 0.66, 0.66), WHEEL, true)
	g.box(base + n * 0.55 + up * 0.33, _wall_size(t, n, 0.05, 0.66, 0.66), WHEEL, true)
	g.box(base + up * 0.6, _wall_size(t, n, 0.04, 1.1, 0.04), col, true)
	g.box(base + n * 0.5 + up * 1.0, _wall_size(t, n, 0.5, 0.04, 0.04), FRAME, true)
	g.box(base + n * -0.2 + up * 0.85, _wall_size(t, n, 0.06, 0.2, 0.06), WHEEL, true)


## A business sign above the shop door: a board in the business's own colour, with a
## stripe along its bottom and its name on the front, facing the street.
func _shop_sign(g: Geo, plates: Array, rng: RandomNumberGenerator, edge: Vector3, n: Vector3, t: Vector3, w: float, text: String) -> void:
	# Every shop has its own lettering, and one of four styles of sign
	var font := String(SIGN_FONTS[rng.randi() % SIGN_FONTS.size()])
	var style := rng.randi() % 4
	if style == 1:
		_hanging_sign(g, plates, rng, edge + t * minf(1.75, w * 0.5 - 0.5), n, t, text, font)
		return
	if style == 2:
		_gold_sign(g, plates, edge, n, t, w, text, font)
		return
	if style == 3:
		_valance_sign(g, plates, rng, edge, n, t, text, font)
		return
	var board := Color(String(SIGN_BOARDS[rng.randi() % SIGN_BOARDS.size()]))
	var dark := board.get_luminance() < 0.5
	var stripe := board.lightened(0.3) if dark else board.darkened(0.3)
	var ink := Color("#FFFDF5") if dark else Color("#2B2B2B")
	var width := minf(w - 1.0, 3.4)
	var p := edge + n * 0.08 + Vector3.UP * 3.65          # just above the awning, on the wall
	# The stripe below stands just proud of the board and is a little narrower,
	# so none of its faces lies in the same plane as a face of the board
	g.box(p, _wall_size(t, n, width, 0.12, 0.72), board)
	g.box(p + n * 0.15 + Vector3.DOWN * 0.31, _wall_size(t, n, width - 0.04, 0.06, 0.08), stripe)
	var size := _fit_plate(text, font, 40, width - 0.3)
	plates.append([text, Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), p + n * 0.2), ink, size, font])


## A sign hanging out from the wall on a bracket, so it can be read from along the street.
func _hanging_sign(g: Geo, plates: Array, rng: RandomNumberGenerator, edge: Vector3, n: Vector3, t: Vector3, text: String, font: String) -> void:
	var board := Color(String(SIGN_BOARDS[rng.randi() % SIGN_BOARDS.size()]))
	var ink := Color("#FFFDF5") if board.get_luminance() < 0.5 else Color("#2B2B2B")
	# The bracket lies on top of the board (3.2 m): with its top level with the board's, the two flickered
	g.box(edge + n * 0.35 + Vector3.UP * 3.205, _wall_size(t, n, 0.05, 0.7, 0.05), FRAME, true)
	var hang := edge + n * 0.7 + Vector3.UP * 2.9
	g.box(hang, _wall_size(t, n, 0.08, 1.3, 0.6), board, true)
	var fit := _fit_board(text, font, 36, 1.1, 0.56)
	for side: Vector3 in [t, -t]:      # the name is on both sides, for people coming from either way
		plates.append([fit[0], Transform3D(Basis(Vector3.UP, atan2(side.x, side.z)), hang + side * 0.08), ink, fit[1], font])


## Gold lettering on a dark fascia above the door, the way old shops are lettered.
func _gold_sign(g: Geo, plates: Array, edge: Vector3, n: Vector3, t: Vector3, w: float, text: String, font: String) -> void:
	var width := minf(w - 1.0, 3.4)
	var fascia := edge + n * 0.08 + Vector3.UP * 3.65
	g.box(fascia, _wall_size(t, n, width, 0.12, 0.72), SIGN_DARK)
	var size := _fit_plate(text, font, 40, width - 0.3)
	plates.append([text, Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), fascia + n * 0.12), GOLD_LEAF, size, font])


## The name on the valance of the awning over the door, like the edge of a shop umbrella.
func _valance_sign(g: Geo, plates: Array, rng: RandomNumberGenerator, edge: Vector3, n: Vector3, t: Vector3, text: String, font: String) -> void:
	var board := Color(String(SIGN_BOARDS[rng.randi() % SIGN_BOARDS.size()]))
	var ink := Color("#FFFDF5") if board.get_luminance() < 0.5 else Color("#2B2B2B")
	var valance := edge + n * 1.27 + Vector3.UP * 2.55
	g.box(valance, _wall_size(t, n, 2.6, 0.05, 0.36), board, true)
	# two arms from the wall carry the valance, so it is held by something solid
	for s in [-1.0, 1.0]:
		g.box(edge + t * s + n * 0.635 + Vector3.UP * 2.55, _wall_size(t, n, 0.08, 1.27, 0.08), FRAME, true)
	var size := _fit_plate(text, font, 30, 2.4)
	plates.append([text, Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), valance + n * 0.05), ink, size, font])


## A small tree: a trunk in the mesh, the leaves as one shared MultiMesh.
func _tree(g: Geo, canopy: Array, p: Vector3, s: float) -> void:
	if _on_street_band(p):
		return      # never on a road or a pavement (see _on_street_band)
	g.box2(Vector3(p.x, 1.3 * s, p.z), Vector3(0.28, 2.6 * s, 0.28), Color("#4E3828"), Color("#6B4F3A"), true)
	canopy.append(Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(p.x, 3.6 * s, p.z)))
	if _job.is_empty() or int(_job["detail"]) < 1:
		return
	# From Medium up a crown is three balls of leaves, turned differently on every tree
	var turn: float = fposmod(p.x * 12.9898 + p.z * 78.233, TAU)
	for blob in [[Vector3(0.95, -0.55, 0.4), 0.62], [Vector3(-0.85, -0.35, -0.5), 0.68]]:
		var off: Vector3 = blob[0]
		off = off.rotated(Vector3.UP, turn) * (1.8 * s)
		canopy.append(Transform3D(Basis.from_scale(Vector3.ONE * (s * float(blob[1]))), Vector3(p.x, 3.6 * s, p.z) + off))


## The largest font size (14 up to `top`) at which `text` is no wider than `max_m` metres, measured
## with the sign font at the pixel size the plates use (0.9.52: the sizes were guessed from the length).
static func _fit_plate(text: String, font: String, top: int, max_m: float) -> int:
	var f: Font = load(font)
	var size: int = top
	while size > 14 and _plate_width(f, text, size) > max_m:
		size -= 2
	return size


## The lettering for a sign board `max_m` wide and `max_h` high: [the text, its size]. A name that must shrink to fit on
## one line goes on two, broken at its first space, when the letters can then be larger.
static func _fit_board(text: String, font: String, top: int, max_m: float, max_h: float) -> Array:
	var size := _fit_plate(text, font, top, max_m)
	var gap := text.find(" ")
	if size == top or gap < 0:
		return [text, size]
	var two := text.substr(0, gap) + "\n" + text.substr(gap + 1)
	var f: Font = load(font)
	var size_two := _fit_plate(two, font, top, max_m)
	while size_two > 14 and f.get_height(size_two) * 2.0 * PLATE_PIXEL > max_h:
		size_two -= 2
	return [two, size_two] if size_two > size or _plate_width(f, text, size) > max_m else [text, size]


static func _plate_width(f: Font, text: String, size: int) -> float:
	var widest: float = 0.0
	for line in text.split("\n"):
		widest = maxf(widest, f.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest * PLATE_PIXEL


## The street names on the plates, and the business names on the shop signs, as
## labels that face the street. A plate is [text, transform], and a shop sign adds
## the ink colour and the font size.
func _add_plates(root: Node3D, plates: Array) -> void:
	for pl in plates:
		var label := Label3D.new()
		label.text = String(pl[0])
		label.font_size = int(pl[3]) if pl.size() > 3 else 30
		label.pixel_size = PLATE_PIXEL
		label.modulate = pl[2] if pl.size() > 2 else Color.WHITE
		label.outline_size = 0
		# Opaque in the depth prepass, so the lettering does not flicker against its board (0.9.52)
		label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		if pl.size() > 4 and String(pl[4]) != "":
			label.font = load(String(pl[4]))
		label.transform = pl[1]
		root.add_child(label)


func _add_canopy(root: Node3D, canopy: Array) -> void:
	if canopy.is_empty():
		return
	var low: bool = Mat.quality == 0
	var sm := SphereMesh.new()
	sm.radius = 1.8
	sm.height = 3.4
	sm.radial_segments = 8 if low else 14
	sm.rings = 5 if low else 8
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sm
	mm.instance_count = canopy.size()
	var dark := Color("#4B9A46")
	var pale := Color("#7CC45C")
	for k in canopy.size():
		var xf: Transform3D = canopy[k]
		mm.set_instance_transform(k, xf)
		# Each crown has its own green, so a row of trees is not one colour
		var mix: float = fposmod(xf.origin.x * 0.37 + xf.origin.z * 0.73 + xf.origin.y * 1.3, 1.0)
		mm.set_instance_color(k, dark.lerp(pale, mix).srgb_to_linear())
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Mat.canopy()
	root.add_child(mmi)


func _wall(centre: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = centre
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## ---------------------------------------------------------------- special blocks (0.9.27)
## The kinds in SPECIAL_BLOCKS. Each block is built inside its own 34 m square, facing the street on
## its south (+z) edge, except where a building's front faces the grid street to the north.

## The architecture of a house from its place (the same look is always the same house).
static func _arch_for(look: int, inner: bool) -> String:
	var r := look % 100
	if inner:
		if r < 60:
			return "classic"
		if r < 85:
			return "brick"
		return "timber"
	if r < 35:
		return "classic"
	if r < 50:
		return "brick"
	if r < 60:
		return "modern"
	if r < 70:
		return "glass"
	if r < 82:
		return "art"
	return "timber"


## What a block is: "none" (the old town and the river), "metro", "fuel", "charge", "hospital", a kind
## from SPECIAL_BLOCKS, "park", or "houses". The same order as _build_block, so the map agrees with the city.
static func block_kind(i: int, j: int) -> String:
	var b := Vector2i(i, j)
	var rect := block_rect(i, j)
	if rect.intersects(TOWN) or rect.intersects(RIVER):
		return "none"
	if MetroScript.station_at(b) >= 0:
		return "metro"
	if b == FUEL_BLOCK:
		return "fuel"
	if b == CHARGE_BLOCK:
		return "charge"
	if b == HOSPITAL_BLOCK:
		return "hospital"
	if b == GARAGE_BLOCK:
		return "parkhus"
	if SPECIAL_BLOCKS.has(b):
		return String(SPECIAL_BLOCKS[b])
	var starter := j == 0 and (i == 2 or i == 3 or i == 4)
	if not starter:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(b)
		if rng.randf() < 0.2:
			return "park"
	return "houses"


## Where the students of the campus stand on the quad: 12 spots round the statue, in pairs and threes.
static func campus_spots() -> Array:
	var quad := block_rect(-5, -5)
	var c := Vector3(quad.get_center().x, 0.0, quad.get_center().y)
	var out: Array = []
	for k in 12:
		var a := TAU * float(k) / 12.0 + 0.4 * float(k % 3)
		var r := 6.0 + 2.5 * float(k % 2)
		out.append(c + Vector3(cos(a) * r, 0.0, sin(a) * r))
	return out


## Points round a stadium-shaped track (two straights of half-length `half_len`, two ends of radius `r`).
## `t` runs from 0 to 1 once round, starting at the west end of the north straight.
static func _stadium(cx: float, cz: float, half_len: float, r: float, t: float) -> Vector2:
	var straight := 2.0 * half_len
	var arc := PI * r
	var perim := 2.0 * straight + 2.0 * arc
	var s := fposmod(t * perim, perim)
	if s < straight:
		return Vector2(cx - half_len + s, cz - r)
	s -= straight
	if s < arc:
		var a := -PI * 0.5 + s / r
		return Vector2(cx + half_len + cos(a) * r, cz + sin(a) * r)
	s -= arc
	if s < straight:
		return Vector2(cx + half_len - s, cz + r)
	s -= straight
	var b := PI * 0.5 + s / r
	return Vector2(cx - half_len + cos(b) * r, cz + sin(b) * r)


func _special_block(g: Geo, parks: Dictionary, canopy: Array, plates: Array, kind_name: String,
		rng: RandomNumberGenerator, x0: float, z0: float, x1: float, z1: float) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	if kind_name == "uni_hall":
		_uni_hall(g, plates, canopy, rng, cx, cz)
	elif kind_name == "uni_library":
		_uni_library(g, plates, canopy, rng, cx, cz)
	elif kind_name == "uni_science":
		_uni_science(g, plates, canopy, rng, cx, cz)
	elif kind_name == "uni_quad":
		_uni_quad(g, plates, parks, canopy, rng, cx, cz)
	elif kind_name == "mall":
		_mall(g, plates, canopy, rng, cx, cz)
	elif kind_name == "dealer":
		_dealer(g, plates, canopy, rng, cx, cz)
	elif kind_name == "track":
		_track(g, canopy, rng, cx, cz)
	elif kind_name == "creek":
		_creek(g, canopy, rng, cx, cz, x0)
	elif kind_name == "forest":
		_forest(g, canopy, rng, x0, z0)
	elif kind_name == "office":
		_office(g, plates, canopy, rng, cx, cz)
	elif kind_name == "church":
		_church(g, plates, canopy, rng, cx, cz)
	elif kind_name == "memorial":
		_memorial(g, plates, parks, canopy, rng, cx, cz)
	elif kind_name == "minicentrum":
		_mini_centrum(g, parks, canopy, rng, cx, cz)
	elif kind_name == "skyscraper":
		_skyscraper(g, cx, cz)


const NO_BLOCK := Vector2i(999, 999)


## How much a cyclist at `at` along a street is still in a row of parked cars, from 0 (not at all) to 1 (in the row).
## `side` is the side of the street in the world: +1 for +z on a street along x, and +x on a street along z. The traffic
## (traffic.gd) moves a cyclist over with this (0.9.95).
static func parking_weight(axis: int, line: int, at: float, side: float) -> float:
	var b := _row_block(axis, line, at, side)
	if b == NO_BLOCK or not _has_row(b, axis, side):
		return 0.0
	var r := block_rect(b.x, b.y)
	var c: float = r.get_center().x if axis == 0 else r.get_center().y
	return clampf((PARK_RUN * 0.5 + PARK_RAMP - absf(at - c)) / PARK_RAMP, 0.0, 1.0)


## The block whose side faces the street at this position, on this side of it (or NO_BLOCK).
static func _row_block(axis: int, line: int, at: float, side: float) -> Vector2i:
	if side == 0.0:
		return NO_BLOCK
	if axis == 0:
		var j := line if side > 0.0 else line - 1
		for i in range(-LIMIT - 1, LIMIT + 2):
			var r := block_rect(i, j)
			if at >= r.position.x and at <= r.end.x:
				return Vector2i(i, j)
	else:
		var i2 := line if side > 0.0 else line - 1
		for j2 in range(-LIMIT - 1, LIMIT + 2):
			var r2 := block_rect(i2, j2)
			if at >= r2.position.y and at <= r2.end.y:
				return Vector2i(i2, j2)
	return NO_BLOCK


## Whether a block side has a row of parked cars. Chosen by a fixed hash, so it is the same every time. The car park, the
## station, the hospital, the fuel and charging stations and the town have none.
static func _has_row(b: Vector2i, axis: int, side: float) -> bool:
	var kind := block_kind(b.x, b.y)
	if kind in ["none", "metro", "hospital", "fuel", "charge", "parkhus", "skyscraper"]:
		return false
	var face := 1 if side > 0.0 else 0
	return absi(hash(Vector3i(b.x, b.y, axis * 2 + face))) % 100 < PARK_PERCENT


## The row of parked cars on this side of a street piece from p to q along it, as [start, end, middle, block]; empty when
## there is none in this piece.
static func _row_in(horizontal: bool, line: int, p: float, q: float, side: float) -> Array:
	var axis := 0 if horizontal else 1
	var b := _row_block(axis, line, (p + q) * 0.5, side)
	if b == NO_BLOCK or not _has_row(b, axis, side):
		return []
	var r := block_rect(b.x, b.y)
	var c: float = r.get_center().x if axis == 0 else r.get_center().y
	var rs := c - PARK_RUN * 0.5
	var re := c + PARK_RUN * 0.5
	if re <= p or rs >= q:
		return []
	return [rs, re, c, b]


## The parts of a street piece's bike lane that are not taken by a row of parked cars.
func _lane_segments(horizontal: bool, line: int, p: float, q: float, side: float) -> Array:
	var row := _row_in(horizontal, line, p, q, side)
	# A row that is not wholly inside this piece is not drawn (see _parked_row), so the lane stays whole here too
	if row.is_empty() or float(row[0]) < p or float(row[1]) > q:
		return [Vector2(p, q)]
	var out: Array = []
	var rs: float = row[0]
	var re: float = row[1]
	if rs > p:
		out.append(Vector2(p, minf(rs, q)))
	if re < q:
		out.append(Vector2(maxf(re, p), q))
	return out


## Whether a bay of a row has a car in it (most do, as in a town).
static func _bay_taken(b: Vector2i, axis: int, side: float, bay: float) -> bool:
	var face := 1 if side > 0.0 else 0
	return absi(hash(Vector4i(b.x, b.y, axis * 2 + face, int(round(bay * 10.0))))) % 100 < PARK_TAKEN


## A row of parked cars on one side of a street (0.9.95): two bays of white lines across the lane, a car in most of
## them, and a blue P sign at the start of the row on the kerb. The cars are solid, so nobody walks into them.
func _parked_row(g: Geo, parked: Geo, plates: Array, horizontal: bool, line: int, fixed: float, p: float, q: float, side: float) -> void:
	var row := _row_in(horizontal, line, p, q, side)
	if row.is_empty():
		return
	var rs: float = row[0]
	var re: float = row[1]
	var c: float = row[2]
	var b: Vector2i = row[3]
	if rs < p or re > q:
		return
	var axis := 0 if horizontal else 1
	# the white lines across the lane: at the two ends and between the two bays
	# lifted: the lines reach 6 cm into the bike lane's ends, which sit at the same height (see _paint)
	for k in [rs, c, re]:
		_paint(g, horizontal, k, fixed + side * 4.25, 0.06, 0.75, PAINT, BAY_LINE_LIFT)
	# the cars, nose to the kerb-side of the street (their length along the street)
	for bay in [c - PARK_RUN * 0.25, c + PARK_RUN * 0.25]:
		if not _bay_taken(b, axis, side, bay):
			continue
		var col := Color(String(SB_CAR[absi(hash(Vector4i(b.x, b.y, int(round(bay * 10.0)), axis))) % SB_CAR.size()]))
		if horizontal:
			_car(parked, Vector3(bay, 0.06, fixed + side * PARK_ROAD), col, true)
		else:
			_car(parked, Vector3(fixed + side * PARK_ROAD, 0.06, bay), col, false)
	# the P sign: on a pole on the kerb, at the start of the row, with its face to the road
	var kx := fixed + side * 5.35
	if horizontal:
		g.box(Vector3(rs, 1.2, kx), Vector3(0.08, 2.4, 0.08), POLE, true)
		g.box(Vector3(rs, 2.5, kx), Vector3(0.6, 0.6, 0.05), PLATE_BLUE)
		plates.append(["P", Transform3D(Basis(Vector3.UP, PI if side > 0.0 else 0.0), Vector3(rs, 2.5, kx - side * 0.03)),
			Color("#FFFFFF"), 60])
	else:
		g.box(Vector3(kx, 1.2, rs), Vector3(0.08, 2.4, 0.08), POLE, true)
		g.box(Vector3(kx, 2.5, rs), Vector3(0.05, 0.6, 0.6), PLATE_BLUE)
		plates.append(["P", Transform3D(Basis(Vector3.UP, -PI * 0.5 if side > 0.0 else PI * 0.5), Vector3(kx - side * 0.03, 2.5, rs)),
			Color("#FFFFFF"), 60])


## A multi-storey car park, the P-hus (0.9.95): a concrete frame of four floors, open in dark bays on the front, with
## slab edges, a roof edge, a stair ramp up the side, a blue sign for the P-hus on the roof, and two cars on the forecourt.
func _parking_garage(g: Geo, plates: Array, parked: Geo, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	var r := block_rect(cell_of(0, cx), cell_of(1, cz))
	var w := minf(28.0, r.size.x - 10.0)
	var d := minf(16.0, r.size.y - 14.0)
	var floors := 4
	var fh := 3.3
	var top := float(floors) * fh
	var front := cz + d * 0.5
	var concrete := Color("#B7BEC7")
	var slab := Color("#DCE1E7")
	var dark := Color("#3A424C")
	var white := Color("#F6F3EA")
	g.box(Vector3(cx, top * 0.5, cz), Vector3(w, top, d), concrete, true)
	for f in range(1, floors + 1):
		g.box(Vector3(cx, float(f) * fh, front + 0.2), Vector3(w + 0.4, 0.3, 0.4), slab)
	g.box(Vector3(cx, top + 0.3, cz), Vector3(w + 0.4, 0.6, d + 0.4), slab, true)
	# the open bays on the front: a row of dark openings for each floor, with the way in on the ground floor
	var bays := 8
	for f in floors:
		for k in bays:
			var x := cx - w * 0.5 + w * (float(k) + 0.5) / float(bays)
			g.box(Vector3(x, float(f) * fh + 1.5, front + 0.04), Vector3(w / float(bays) * 0.7, 1.9, 0.12), dark)
	g.box(Vector3(cx - w * 0.25, 1.2, front + 0.05), Vector3(5.0, 2.4, 0.14), dark)
	# the ramp up to the first floor, on the side, in steps
	var rz := front - 2.5
	for s in 10:
		var step_h := float(s + 1) * fh / 10.0
		g.box(Vector3(cx + w * 0.5 + 4.0 - 0.5 * float(s), step_h * 0.5, rz), Vector3(0.5, step_h, 3.2), concrete, true)
	# the P-hus sign on the roof edge, facing the street
	g.box(Vector3(cx, top + 0.7, front + 0.2), Vector3(7.0, 0.2, 0.25), PLATE_BLUE, true)    # the mount, from the roof slab to the sign
	g.box(Vector3(cx, top + 1.6, front + 0.2), Vector3(7.0, 1.6, 0.25), PLATE_BLUE, true)
	plates.append(["P-HUS", Transform3D(Basis.IDENTITY, Vector3(cx, top + 1.6, front + 0.36)), white, 110])
	# two cars waiting on the forecourt, and a couple of trees by the corners
	_car(parked, Vector3(cx + w * 0.2, 0.06, front + 2.8), Color("#E8E8E8"), true)
	_car(parked, Vector3(cx + w * 0.2 + 4.6, 0.06, front + 2.8), Color("#3A6EA5"), true)
	_tree_or_birch(g, canopy, rng, Vector3(cx - w * 0.5 - 2.0, 0.0, front + 2.0), 1.0)
	_tree_or_birch(g, canopy, rng, Vector3(cx + w * 0.5 + 1.5, 0.0, front + 2.0), 1.0)


## A skyscraper (0.9.39): a grey stone podium, then a glass tower 80 m high with a floor band every 3.2 m,
## a crown and a mast. The tower is solid, so people walk round it.
func _skyscraper(g: Geo, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	# The podium's north corners are open (addendum 18), so the bridge corners beside streets 5 and 6 have room for
	# their sloped paths: the podium is two boxes, a 19 m deep block to the south and a 7 m wide piece in the middle
	# to the north. The tower stands 4 m further south, clear of those corners.
	g.box(Vector3(cx, 3.0, cz + 4.5), Vector3(28.0, 6.0, 19.0), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 3.0, cz - 9.5), Vector3(7.0, 6.0, 9.0), SB_STONE_LIGHT, true)
	var tz := cz + 4.0
	var h := 80.0
	g.box(Vector3(cx, 6.0 + h * 0.5, tz), Vector3(18.0, h, 18.0), SB_GLASS_OFFICE, true)
	var y := 9.0
	while y < 6.0 + h - 1.0:
		g.box(Vector3(cx, y, tz), Vector3(18.14, 0.18, 18.14), SB_GLASS_LINE)
		y += 3.2
	g.box(Vector3(cx, 6.0 + h + 1.5, tz), Vector3(12.0, 3.0, 12.0), SB_STONE_DARK, true)
	g.box(Vector3(cx, 6.0 + h + 6.0, tz), Vector3(0.4, 6.0, 0.4), Color("#8E9AA6"))


## A mini centrum (0.9.39): a small paved square with a round fountain in the middle, a kiosk on the
## north side, two benches and two trees. It sits inside a 34 m block like the other special blocks.
func _mini_centrum(g: Geo, parks: Dictionary, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	# the fountain: a stone basin, water in it and a short pillar in the middle
	_disc(g, Vector3(cx, 0.3, cz), 4.2, SB_STONE_DARK, 28)
	_disc(g, Vector3(cx, 0.45, cz), 3.4, Color("#7FB7D0"), 28)
	g.box(Vector3(cx, 0.9, cz), Vector3(1.2, 1.2, 1.2), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 1.7, cz), Vector3(0.5, 0.9, 0.5), SB_STONE_LIGHT)
	# the kiosk on the north side, with a brick awning
	var kz := cz - 10.0
	g.box(Vector3(cx, 1.6, kz), Vector3(5.0, 3.2, 3.4), SB_GLASS_SHOP, true)
	g.box(Vector3(cx, 3.5, kz - 0.3), Vector3(5.6, 0.3, 4.2), SB_BRICK)
	g.box(Vector3(cx, 2.9, kz - 2.0), Vector3(4.0, 0.5, 0.1), SB_GLASS_LINE)
	_bench(g, parks, Vector3(cx - 8.0, 0.0, cz + 5.0), Vector2(1.0, 0.0))
	_bench(g, parks, Vector3(cx + 8.0, 0.0, cz + 5.0), Vector2(-1.0, 0.0))
	_tree_or_birch(g, canopy, rng, Vector3(cx - 12.0, 0.0, cz + 12.0), 1.0)
	_tree_or_birch(g, canopy, rng, Vector3(cx + 12.0, 0.0, cz + 12.0), 1.0)


## The ground of a block, paved.
func _paved(g: Geo, cx: float, cz: float) -> void:
	# The paving fills the block it is in, exactly (block_rect), so it stops at the pavements. It was a fixed 34 m
	# square, which ran over the pavements and onto the grass of the blocks the street offsets make narrower or wider.
	var r := block_rect(cell_of(0, cx), cell_of(1, cz))
	g.quad(Vector3(cx, 0.04, cz), Vector3(r.size.x * 0.5, 0.0, 0.0), Vector3(0.0, 0.0, r.size.y * 0.5), Vector3.UP, SB_PAVING)


## A lawn rectangle (half-sizes hx and hz) at the centre (cx, cz).
func _lawn_rect(g: Geo, cx: float, cz: float, hx: float, hz: float) -> void:
	g.quad(Vector3(cx, 0.05, cz), Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, hz), Vector3.UP, LAWN)


## A flat tile on the ground: its centre c and half-sizes hx, hz.
func _tile(g: Geo, c: Vector3, hx: float, hz: float, col: Color) -> void:
	g.quad(c, Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, hz), Vector3.UP, col)


## Rows of window panes on a wall whose outward normal is +z (s = 1) or -z (s = -1).
func _panes_z(g: Geo, cx: float, zf: float, s: float, cols: int, spacing: float, rows: int, y0: float, dy: float, col: Color) -> void:
	for r in rows:
		for k in cols:
			var x := cx + (float(k) - float(cols - 1) * 0.5) * spacing
			g.box(Vector3(x, y0 + float(r) * dy, zf + s * 0.05), Vector3(spacing * 0.6, dy * 0.55, 0.1), col)


## A parked car (0.9.39: the shared car model, scripts/world/car_model.gd), along x or along z.
## A car parked in a car park or a square: solid, so it is a wall to walk into (0.9.62).
func _car(g: Geo, c: Vector3, col: Color, along_x: bool) -> void:
	CarModel.add(g, c, col, along_x, true)


func _uni_hall(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	_lawn_rect(g, cx, cz + 11.0, 13.0, 5.0)
	var bz := cz - 4.0
	var zf := bz + 7.0
	g.box(Vector3(cx, 6.0, bz), Vector3(26.0, 12.0, 14.0), SB_BRICK, true)
	g.box(Vector3(cx, 12.6, bz), Vector3(26.4, 0.5, 14.4), SB_STONE_LIGHT)
	_panes_z(g, cx, zf, 1.0, 9, 2.7, 3, 2.4, 3.6, SB_GLASS)
	# portico: steps, four columns and a pediment
	g.box(Vector3(cx, 0.2, zf + 2.0), Vector3(14.0, 0.4, 3.0), SB_STONE_LIGHT)
	for k in 4:
		g.box(Vector3(cx - 4.5 + 3.0 * float(k), 3.5, zf + 1.6), Vector3(0.7, 6.0, 0.7), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 7.4, zf + 1.6), Vector3(15.0, 1.2, 2.0), SB_STONE_LIGHT, true)
	# clock tower with a slate spire
	g.box(Vector3(cx, 15.5, bz), Vector3(5.0, 7.0, 5.0), SB_BRICK, true)
	g.box(Vector3(cx, 20.5, bz), Vector3(3.0, 4.0, 3.0), SB_SLATE, true)
	g.box(Vector3(cx, 24.0, bz), Vector3(1.2, 3.0, 1.2), SB_SLATE, true)
	_plate(g, plates, Vector3(cx, 0.0, zf + 0.01), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), "UNIVERSITETET")
	_flag(g, Vector3(cx + 11.0, 0.0, bz - 6.0), 9.0)
	for k in 6:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 12.0 + 4.8 * float(k), 0.0, cz + 15.0), 1.0)


func _uni_library(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	var bz := cz - 3.0
	var zf := bz + 5.0
	g.box(Vector3(cx, 4.5, bz), Vector3(28.0, 9.0, 10.0), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 9.3, bz), Vector3(28.4, 0.5, 10.4), SB_STONE_DARK)
	# a dome, stepped down to its lantern
	g.box(Vector3(cx, 10.4, bz), Vector3(8.0, 2.0, 8.0), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 12.0, bz), Vector3(6.0, 1.6, 6.0), SB_SLATE, true)
	g.box(Vector3(cx, 13.4, bz), Vector3(3.6, 1.2, 3.6), SB_SLATE, true)
	g.box(Vector3(cx, 14.6, bz), Vector3(1.0, 1.4, 1.0), BRASS, true)
	_panes_z(g, cx, zf, 1.0, 10, 2.4, 2, 2.2, 3.8, SB_GLASS)
	for k in 8:
		g.box(Vector3(cx - 8.4 + 2.4 * float(k), 3.5, zf + 1.4), Vector3(0.6, 6.0, 0.6), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 0.2, zf + 2.2), Vector3(20.0, 0.4, 3.0), SB_STONE_LIGHT)
	_lawn_rect(g, cx, cz + 11.0, 13.0, 5.0)
	for k in 6:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 12.0 + 4.8 * float(k), 0.0, cz + 15.0), 1.0)


func _uni_science(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	var tz := cz - 2.0
	# a tall glass tower, with a slab at every floor, and a lower brick wing
	g.box(Vector3(cx - 6.0, 16.0, tz), Vector3(12.0, 32.0, 12.0), SB_GLASS_SCI, true)
	for f in 10:
		g.box(Vector3(cx - 6.0, 3.0 + 3.1 * float(f), tz), Vector3(12.4, 0.35, 12.4), SB_GLASS_LINE)
	g.box(Vector3(cx + 9.0, 4.5, cz + 6.0), Vector3(16.0, 9.0, 10.0), SB_BRICK, true)
	_plate(g, plates, Vector3(cx - 6.0, 0.0, tz + 6.01), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), "INSTITUTIONEN")
	for k in 5:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 14.0 + 6.0 * float(k), 0.0, cz - 14.0), 1.0)


func _uni_quad(g: Geo, plates: Array, parks: Dictionary, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_lawn_rect(g, cx, cz, 16.0, 16.0)
	_tile(g, Vector3(cx, 0.06, cz), 16.0, 1.0, PATH_C)
	_tile(g, Vector3(cx, 0.06, cz), 1.0, 16.0, PATH_C)
	_statue(g, plates, Vector3(cx, 0.0, cz), 0)
	for k in 4:
		var bx := cx + (6.0 if k % 2 == 0 else -6.0)
		var bz := cz + (6.0 if k < 2 else -6.0)
		_bench(g, parks, Vector3(bx, 0.0, bz), Vector2(1.0, 0.0))
	for k in 4:
		var tx := cx + (13.0 if k % 2 == 0 else -13.0)
		var tz := cz + (13.0 if k < 2 else -13.0)
		_tree_or_birch(g, canopy, rng, Vector3(tx, 0.0, tz), 1.1)


func _mall(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	var bz := cz - 5.0
	g.box(Vector3(cx, 4.5, bz), Vector3(28.0, 9.0, 16.0), SB_MALL, true)
	g.box(Vector3(cx, 9.4, bz), Vector3(28.4, 0.6, 16.4), SIGN_DARK)
	# a glazed front with tall shop windows and an awning
	_panes_z(g, cx, bz + 8.0, 1.0, 6, 4.5, 2, 1.8, 3.4, SB_GLASS_SHOP)
	g.box(Vector3(cx, 7.4, bz + 9.0), Vector3(28.0, 0.5, 2.4), Color(String(AWNINGS[1])))
	_plate(g, plates, Vector3(cx, 0.0, bz + 8.01), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), "KÖPCENTRUM")
	# the car park in front, with rows of parked cars
	# The car park sits at the road's height (0.06), above the block's paving (0.04), so the two do not z-fight (class 4)
	g.quad(Vector3(cx, 0.06, cz + 9.5), Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 6.0), Vector3.UP, ASPHALT)
	for row in 2:
		for k in 6:
			var col := Color(String(SB_CAR[rng.randi() % SB_CAR.size()]))
			_car(g, Vector3(cx - 11.5 + 4.6 * float(k), 0.0, cz + 8.0 + 4.6 * float(row)), col, true)
	for k in 4:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 14.0 + 9.3 * float(k), 0.0, cz + 16.0), 1.0)


func _dealer(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	var bz := cz - 7.0
	# the showroom: a pale steel box with a big glass front
	g.box(Vector3(cx, 3.5, bz), Vector3(20.0, 7.0, 10.0), SB_STEEL, true)
	_panes_z(g, cx, bz + 5.0, 1.0, 5, 3.6, 1, 1.0, 4.8, SB_GLASS_SHOP)
	_plate(g, plates, Vector3(cx, 0.0, bz + 5.01), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), "BILHANDEL")
	# pennant poles along the lot
	for k in 6:
		var px := cx - 10.0 + 4.0 * float(k)
		g.box(Vector3(px, 2.5, cz + 0.5), Vector3(0.1, 5.0, 0.1), POLE, true)
		g.box(Vector3(px + 0.45, 4.8, cz + 0.5), Vector3(0.9, 0.5, 0.05), Color(String(SB_PENNANT[k % SB_PENNANT.size()])))
	# the stock: three rows of cars for sale
	for row in 3:
		for k in 5:
			var col := Color(String(SB_CAR[rng.randi() % SB_CAR.size()]))
			_car(g, Vector3(cx - 9.0 + 4.5 * float(k), 0.0, cz + 2.5 + 4.6 * float(row)), col, true)
	for k in 3:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 12.0 + 12.0 * float(k), 0.0, cz + 15.5), 1.0)


func _track(g: Geo, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_lawn_rect(g, cx, cz, BLOCK * 0.5 - 0.5, BLOCK * 0.5 - 0.5)
	var half_len := 9.0
	var outer := 6.5
	var mid_r := outer - 1.1
	# the red track as a ring of tiles, and the infield grass inside it
	var n := 64
	for k in n:
		var p := _stadium(cx, cz, half_len, mid_r, float(k) / float(n))
		_tile(g, Vector3(p.x, 0.06, p.y), 1.25, 1.25, SB_TRACK)
	_tile(g, Vector3(cx, 0.07, cz), half_len - 2.5, mid_r - 2.5, LAWN_DARK)
	# stands on the north side, and floodlights at the corners
	for row in 3:
		g.box(Vector3(cx, 0.4 + 0.5 * float(row), cz - outer - 3.0 - 1.0 * float(row)), Vector3(16.0, 0.8, 1.6), SB_WOOD, true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = cx + float(sx) * (half_len + 3.0)
			var pz: float = cz + float(sz) * (outer + 3.0)
			g.box(Vector3(px, 4.0, pz), Vector3(0.25, 8.0, 0.25), POLE, true)
			g.box(Vector3(px, 8.2, pz), Vector3(1.2, 0.5, 0.6), LAMP_C)
	for k in 4:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 15.0 + 10.0 * float(k), 0.0, cz + 15.0), 1.0)


func _creek(g: Geo, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float, x0: float) -> void:
	_lawn_rect(g, cx, cz, BLOCK * 0.5 - 0.5, BLOCK * 0.5 - 0.5)
	# the stream winds across the block; its banks are stone and its water is blue
	var steps := 60
	var span := BLOCK - 4.0
	for k in steps:
		var t := float(k) / float(steps - 1)
		var x := x0 + 2.0 + t * span
		var z := cz + 6.0 * sin(t * TAU * 1.5)
		_tile(g, Vector3(x, 0.03, z), 0.7, 2.8, SB_BANK)
		# The water lies 1 cm above the lawn it crosses (0.05), not at its height, so the two do not z-fight (class 4)
		_tile(g, Vector3(x, 0.06, z), 0.7, 1.5, SB_WATER)
		if k % 3 == 0:
			g.box(Vector3(x, 0.45, z + 2.9), Vector3(0.12, 0.9, 0.12), SB_REED)
			g.box(Vector3(x, 0.45, z - 2.9), Vector3(0.12, 0.9, 0.12), SB_REED)
	# a footbridge across the water, where the stream runs along x at the middle of the block
	g.box(Vector3(cx, 0.55, cz - 6.0), Vector3(3.0, 0.3, 5.0), SB_WOOD)
	for k in 12:
		_tree_or_birch(g, canopy, rng, Vector3(x0 + 4.0 + rng.randf() * (BLOCK - 8.0), 0.0, cz - 14.0 + rng.randf() * 28.0), rng.randf_range(0.9, 1.3))


func _forest(g: Geo, canopy: Array, rng: RandomNumberGenerator, x0: float, z0: float) -> void:
	_lawn_rect(g, x0 + BLOCK * 0.5, z0 + BLOCK * 0.5, BLOCK * 0.5 - 0.5, BLOCK * 0.5 - 0.5)
	# a winding footpath, and trees grown close together
	for k in 40:
		var t := float(k) / 39.0
		_tile(g, Vector3(x0 + 2.0 + t * (BLOCK - 4.0), 0.06, z0 + BLOCK * 0.5 + 7.0 * sin(t * TAU)), 0.7, 0.7, PATH_C)
	for k in 46:
		var p := Vector3(x0 + rng.randf() * BLOCK, 0.0, z0 + rng.randf() * BLOCK)
		_tree_or_birch(g, canopy, rng, p, rng.randf_range(0.9, 1.5))


func _office(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	# a tall glass tower and a smaller concrete one, each with a slab at every floor
	var ax := cx - 6.0
	var az := cz - 4.0
	g.box(Vector3(ax, 21.0, az), Vector3(12.0, 42.0, 12.0), SB_GLASS_OFFICE, true)
	for f in 12:
		g.box(Vector3(ax, 3.4 + 3.4 * float(f), az), Vector3(12.3, 0.3, 12.3), SB_GLASS_LINE)
	var bx := cx + 7.0
	var bz := cz + 5.0
	g.box(Vector3(bx, 14.0, bz), Vector3(9.0, 28.0, 9.0), SB_CONCRETE, true)
	for f in 8:
		g.box(Vector3(bx, 3.4 + 3.4 * float(f), bz), Vector3(9.3, 0.3, 9.3), SB_GLASS_LINE)
	_plate(g, plates, Vector3(bx, 0.0, bz + 4.51), Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), "KONTORSHUSET")
	for k in 4:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 13.0 + 8.0 * float(k), 0.0, cz + 14.0), 1.0)


func _church(g: Geo, plates: Array, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_lawn_rect(g, cx, cz, BLOCK * 0.5 - 0.5, BLOCK * 0.5 - 0.5)
	# the nave, its roof, and a tower at the north end with a spire and a cross
	var nz := cz + 2.0
	g.box(Vector3(cx, 5.0, nz), Vector3(10.0, 10.0, 16.0), SB_CHURCH, true)
	g.box(Vector3(cx, 11.4, nz), Vector3(9.4, 2.8, 15.4), SB_SLATE, true)
	var tz := cz - 8.5
	g.box(Vector3(cx, 12.0, tz), Vector3(5.5, 24.0, 5.0), SB_CHURCH, true)
	g.box(Vector3(cx, 26.0, tz), Vector3(4.2, 4.0, 4.2), SB_SLATE, true)
	g.box(Vector3(cx, 31.0, tz), Vector3(2.6, 6.0, 2.6), SB_SLATE, true)
	g.box(Vector3(cx, 35.6, tz), Vector3(0.3, 2.4, 0.3), BRASS)
	g.box(Vector3(cx, 35.0, tz), Vector3(1.2, 0.3, 0.3), BRASS)
	_panes_z(g, cx, nz + 8.0, 1.0, 3, 3.0, 2, 3.5, 4.0, SB_GLASS_CHURCH)
	# a churchyard of gravestones to the south
	for k in 14:
		g.box(Vector3(cx - 8.0 + 1.3 * float(k % 7), 0.45, cz + 12.0 + 1.6 * float(k / 7)), Vector3(0.5, 0.9, 0.15), SB_GRAVE, true)
	_plate(g, plates, Vector3(cx, 0.0, tz - 2.51), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), "KYRKAN 1868")
	for k in 4:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 13.0 + 26.0 * float(k % 2), 0.0, cz + 13.0 - 4.0 * float(k / 2)), 1.0)


func _memorial(g: Geo, plates: Array, parks: Dictionary, canopy: Array, rng: RandomNumberGenerator, cx: float, cz: float) -> void:
	_paved(g, cx, cz)
	# a stone obelisk on a plinth, with a brass cap and a plaque, and benches round it
	g.box(Vector3(cx, 0.25, cz), Vector3(16.0, 0.5, 16.0), SB_STONE_DARK)
	g.box(Vector3(cx, 1.0, cz), Vector3(4.0, 1.0, 4.0), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 3.2, cz), Vector3(2.8, 3.6, 2.8), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 7.4, cz), Vector3(1.9, 5.6, 1.9), SB_STONE_LIGHT, true)
	g.box(Vector3(cx, 10.6, cz), Vector3(1.0, 1.4, 1.0), BRASS, true)
	g.box(Vector3(cx, 2.0, cz + 2.05), Vector3(2.2, 1.0, 0.12), BRASS)
	_bench(g, parks, Vector3(cx - 6.5, 0.0, cz), Vector2(1.0, 0.0))
	_bench(g, parks, Vector3(cx + 6.5, 0.0, cz), Vector2(-1.0, 0.0))
	_bench(g, parks, Vector3(cx, 0.0, cz - 6.5), Vector2(0.0, 1.0))
	_bench(g, parks, Vector3(cx, 0.0, cz + 6.5), Vector2(0.0, -1.0))
	for k in 4:
		_tree_or_birch(g, canopy, rng, Vector3(cx - 13.0 + 26.0 * float(k % 2), 0.0, cz - 13.0 + 26.0 * float(k / 2)), 1.0)
