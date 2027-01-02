# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Everyday life in the town: kronor, hunger, thirst, energy, fitness, the food
## you carry at home, clothes, furniture, the bicycle, the gym membership and
## work shifts. Prices and jobs are in data/sv/life.json. The state is saved in
## the "life" document, next to the learner's progress.
extends Node

signal changed
signal look_changed(look: Dictionary)

const DATA_PATH := "res://data/sv/life.json"
const Finds := preload("res://scripts/core/finds.gd")

var kronor := 300
var payments: Dictionary = {"card": 0, "cash": 0}   # how the shop purchases were paid, counted (0.9.75)
var hunger := 80.0           # 0 = very hungry, 100 = full
var thirst := 80.0           # 0 = very thirsty, 100 = quenched
var energy := 90.0           # 0 = exhausted, 100 = rested
var toilet := 100.0          # 100 = just been, 0 = urgent: an accident follows if it stays empty too long
var fitness := 10.0          # form, 0 to 100. Grows only when you sleep (0.9.44, see training_pending)
# Form earned during the day (gym, walking, running, cycling) that is not yet in fitness. Sleeping adds it
# (capped at TRAINING_PER_NIGHT), so form is a night's reward rather than something that rises at the gym.
var training_pending := 0.0
var picked_today: Array = []   # garden vegetables picked since you last slept: keys like "2_1_3" (0.9.44)
var used_today: Array = []     # things used again and again (the toothbrush) that have helped since you last slept
const PICKS_PER_DAY := 3
const TRAINING_PER_NIGHT := 15.0
const CYCLING_PER_MIN := 0.3   # form per minute on the bike, between walking (0.1) and running (0.5)
var health := 70.0           # 0 = poorly, 100 = very well (0.9.38). Food matters most; exercise and pharmacy goods help a little
# How many seconds each need has been empty (0 while it is above empty). A long time empty is an emergency.
var _zero_t: Dictionary = {"hunger": 0.0, "thirst": 0.0, "energy": 0.0, "toilet": 0.0}
var membership_days := 0     # gym membership left, in days (one day = one night's sleep)
var bike := false
var tickets := 0             # train tickets bought at the ticket machine
var home := true             # the starter rental: you always have one
var nights := 0
var last_shower := 0         # the night count at your last shower (0.9.40: see stinks())
var found_ids: Array = []    # hidden finds you have picked up (0.9.41, see scripts/core/finds.gd)
var goal_cat := ""          # what you are saving up for: a shop category ("furniture", "clothes" or "bike") ...
var goal_id := ""           # ... and the item id (0.9.41). Saving is only a target: nothing is bought for you.
var stock: Dictionary = {}   # food id -> how many you have at home
var owned_clothes: Array = []
var owned_furniture: Array = []
var owned_books: Array = []     # one copy of each book you bought (the bookshop)
var owned_flowers: Array = []    # one bunch of each kind you bought (the flower shop)
var worn: Dictionary = {}    # clothes slot -> clothes id
var cooldowns: Dictionary = {}   # job id -> seconds until you can work it again
var squares_seen: Array = []  # the mini centrums (squares) you have been to, by name (0.9.39)
var basket: Array = []       # things you took from the shelves in the shop you are in, not paid yet (never saved)

var _data: Dictionary = {}
var _save_t := 0.0
var _unwell_shown := false   # whether the body was last drawn as unwell (see body_look)


func _ready() -> void:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		Log.error("Missing data file: %s" % DATA_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_data = parsed
	else:
		Log.error("Data file is not valid JSON: %s" % DATA_PATH)


func load_state() -> void:
	_start_values()
	var d: Dictionary = Storage.get_doc("life")
	if d.is_empty():
		return
	kronor = int(d.get("kronor", kronor))
	var saved_payments: Dictionary = d.get("payments", {})     # saves from before 0.9.75 have none: counts start at 0
	payments = {"card": int(saved_payments.get("card", 0)), "cash": int(saved_payments.get("cash", 0))}
	hunger = float(d.get("hunger", hunger))
	thirst = float(d.get("thirst", thirst))
	energy = float(d.get("energy", energy))
	toilet = float(d.get("toilet", toilet))
	fitness = float(d.get("fitness", fitness))
	training_pending = float(d.get("training_pending", 0.0))
	picked_today = d.get("picked_today", [])
	used_today = d.get("used_today", [])
	health = float(d.get("health", health))
	membership_days = int(d.get("membership_days", 0))
	bike = bool(d.get("bike", false))
	tickets = int(d.get("tickets", 0))
	nights = int(d.get("nights", 0))
	last_shower = int(d.get("last_shower", nights))
	found_ids = d.get("found_ids", [])
	goal_cat = String(d.get("goal_cat", ""))
	goal_id = String(d.get("goal_id", ""))
	stock = d.get("stock", {})
	owned_clothes = d.get("owned_clothes", [])
	owned_furniture = d.get("owned_furniture", [])
	owned_books = d.get("owned_books", [])
	owned_flowers = d.get("owned_flowers", [])
	worn = d.get("worn", {})
	cooldowns = d.get("cooldowns", {})
	squares_seen = d.get("squares", [])
	_unwell_shown = looks_unwell()
	look_changed.emit(Storage.get_doc("character"))


## Starts the everyday life again from the beginning (used by "Start over").
func reset() -> void:
	_start_values()
	_changed()
	look_changed.emit(Storage.get_doc("character"))


## What you have at the very beginning. A save is loaded on top of this, so nothing stays from the save played before it.
func _start_values() -> void:
	kronor = int(_data.get("start_kronor", 300))
	hunger = 80.0
	thirst = 80.0
	energy = 90.0
	toilet = 100.0
	_zero_t = {"hunger": 0.0, "thirst": 0.0, "energy": 0.0, "toilet": 0.0}
	fitness = 10.0
	training_pending = 0.0
	picked_today = []
	health = 70.0
	membership_days = 0
	bike = false
	tickets = 0
	nights = 0
	last_shower = 0
	found_ids = []
	goal_cat = ""
	goal_id = ""
	stock = {}
	owned_clothes = []
	owned_furniture = []
	owned_books = []
	owned_flowers = []
	worn = {}
	cooldowns = {}
	squares_seen = []
	basket = []
	payments = {"card": 0, "cash": 0}
	used_today = []


func save() -> void:
	Storage.put_doc("life", {
		"kronor": kronor, "hunger": hunger, "thirst": thirst, "energy": energy, "toilet": toilet, "fitness": fitness, "training_pending": training_pending, "picked_today": picked_today, "used_today": used_today, "health": health,
		"membership_days": membership_days, "bike": bike, "tickets": tickets, "nights": nights, "last_shower": last_shower, "found_ids": found_ids, "goal_cat": goal_cat, "goal_id": goal_id, "stock": stock,
		"owned_clothes": owned_clothes, "owned_furniture": owned_furniture, "owned_books": owned_books, "owned_flowers": owned_flowers, "worn": worn,
		"cooldowns": cooldowns, "squares": squares_seen, "payments": payments,
	})


## Called every frame: needs go down slowly, cooldowns count down. Returns the
## emergency that has gone on too long ("hospital", "accident" or "passout"), or ""
## (see _emergency). The caller acts on it; the matching timer is reset by the call
## that deals with it (treat_hospital, accident, wake_up).
func tick(delta: float) -> String:
	var decay: Dictionary = _data.get("decay_per_minute", {})
	var per_sec := delta / 60.0
	var hungry := hunger < 15.0 or thirst < 15.0
	hunger = maxf(0.0, hunger - float(decay.get("hunger", 1.0)) * per_sec)
	thirst = maxf(0.0, thirst - float(decay.get("thirst", 1.5)) * per_sec)
	energy = maxf(0.0, energy - float(decay.get("energy", 0.5)) * per_sec * (2.0 if hungry else 1.0))
	toilet = maxf(0.0, toilet - float(decay.get("toilet", 2.0)) * per_sec)
	_zero_t["hunger"] = (float(_zero_t["hunger"]) + delta) if hunger <= 0.0 else 0.0
	_zero_t["thirst"] = (float(_zero_t["thirst"]) + delta) if thirst <= 0.0 else 0.0
	_zero_t["energy"] = (float(_zero_t["energy"]) + delta) if energy <= 0.0 else 0.0
	_zero_t["toilet"] = (float(_zero_t["toilet"]) + delta) if toilet <= 0.0 else 0.0
	for id in cooldowns.keys():
		cooldowns[id] = maxf(0.0, float(cooldowns[id]) - delta)
	_save_t += delta
	if _save_t > 20.0:
		_save_t = 0.0
		save()
	changed.emit()
	return _emergency()


## The emergency that has lasted too long, most serious first. Hunger or thirst empty
## for too long sends you to hospital; the toilet empty for too long is an accident;
## energy empty for too long means you fall asleep where you are.
func _emergency() -> String:
	var em: Dictionary = _data.get("emergency", {})
	if maxf(float(_zero_t["hunger"]), float(_zero_t["thirst"])) >= float(em.get("hospital_after", 90.0)):
		return "hospital"
	if float(_zero_t["toilet"]) >= float(em.get("accident_after", 45.0)):
		return "accident"
	if float(_zero_t["energy"]) >= float(em.get("passout_after", 60.0)):
		return "passout"
	return ""


## Seconds you lie asleep on the street when your energy runs out.
func passout_seconds() -> float:
	return float(_data.get("emergency", {}).get("passout_seconds", 10.0))


## The ambulance takes you to hospital, where you are fed and given water. Returns the text.
func treat_hospital() -> String:
	var em: Dictionary = _data.get("emergency", {})
	hunger = maxf(hunger, float(em.get("treat_hunger", 55.0)))
	thirst = maxf(thirst, float(em.get("treat_thirst", 55.0)))
	energy = maxf(energy, float(em.get("treat_energy", 35.0)))
	health = maxf(0.0, health - 5.0)                 # collapsing takes its toll on health (0.9.38)
	_zero_t["hunger"] = 0.0
	_zero_t["thirst"] = 0.0
	_changed()
	return "You collapsed from hunger and thirst. An ambulance took you to the hospital (Sjukhuset). The nurses gave you food and water."


## The nurse at the hospital's reception desk (0.9.34). If you are hungry or thirsty, or your energy is low,
## she gives you food, water and a rest, the same as the ambulance does. If you are well, she says so and
## nothing changes, so the desk cannot be used to fill up for free. Returns the text.
func treat_at_desk() -> String:
	if hunger >= 40.0 and thirst >= 40.0 and energy >= 25.0:
		return "The nurse checks you over. You are well. Come back if you feel faint."
	var em: Dictionary = _data.get("emergency", {})
	hunger = maxf(hunger, float(em.get("treat_hunger", 55.0)))
	thirst = maxf(thirst, float(em.get("treat_thirst", 55.0)))
	energy = maxf(energy, float(em.get("treat_energy", 35.0)))
	_zero_t["hunger"] = 0.0
	_zero_t["thirst"] = 0.0
	_zero_t["energy"] = 0.0
	_changed()
	return "The nurse gives you food and water, and a rest. You feel better."


## You wake up on the street after falling asleep. Returns the text.
func wake_up() -> String:
	energy = float(_data.get("emergency", {}).get("wake_energy", 25.0))
	_zero_t["energy"] = 0.0
	_changed()
	return "You woke up on the street with %d energy. Sleep at home to fill it up." % int(energy)


## You did not reach a toilet in time. Which of the two it was is picked at random.
## Returns the text.
func accident() -> String:
	toilet = 100.0
	_zero_t["toilet"] = 0.0
	_changed()
	if randf() < 0.5:
		return "You did not reach a toilet in time and wet your pants. Use a public toilet (WC) sooner."
	return "You did not reach a toilet in time and soiled your pants. Use a public toilet (WC) sooner."


## A public toilet (WC) or the one in your home. Returns the text.
func use_toilet() -> String:
	toilet = 100.0
	_zero_t["toilet"] = 0.0
	_changed()
	return "You used the toilet. Much better."


## A drink from a drinking fountain (dricksfontän). Returns the text.
func drink_fountain() -> String:
	thirst = clampf(thirst + float(_data.get("fountain_thirst", 35.0)), 0.0, 100.0)
	_changed()
	return "Cool water from the drinking fountain. Thirst is now %d." % int(thirst)


## Picks one vegetable from the community garden (0.9.44: you click the vegetable). Up to PICKS_PER_DAY
## a day, and the garden grows back when you sleep. The food goes in your fridge at home. `key` is the
## vegetable's place in the garden (see world.gd, crop_key_at). Returns the text.
func pick_crop(key: String) -> String:
	if picked_today.has(key):
		return "You already picked that one. It grows back when you sleep."
	if picked_today.size() >= PICKS_PER_DAY:
		return "You have picked %d things from the garden today. It grows back when you sleep." % PICKS_PER_DAY
	var crops: Array = _data.get("garden_produce", [])
	if crops.is_empty():
		return "Nothing to pick here."
	var item: Dictionary = crops[randi() % crops.size()]
	var id := String(item.get("id", ""))
	stock[id] = int(stock.get(id, 0)) + 1
	picked_today.append(key)
	_changed()
	Progress.note("harvest")
	var left := PICKS_PER_DAY - picked_today.size()
	return "You picked %s. It is in your bag now: press I to eat it. %s" % [String(item.get("name_en", id)),
		("You can pick %d more today." % left) if left > 0 else "That was your last pick for today."]


## Puts food in the fridge at home (a gift, or garden produce).
func add_stock(id: String, n: int) -> void:
	stock[id] = int(stock.get(id, 0)) + n
	_changed()


## The name a food has in Swedish, for the fridge list and the feedback.
func name_of(id: String) -> String:
	return String(find_food(id).get("name", id))


## The Swedish name of a café thing (kiosks sell café things, 0.9.39).
func cafe_name(id: String) -> String:
	return String(_find(catalog("cafe"), id).get("name", id))


## The number of mini centrums (squares) to find for the bonus, and the bonus in kronor (0.9.39).
const SQUARES_TOTAL := 4
const SQUARE_BONUS := 50


## You stood in one of the mini centrums (squares). Each square counts once. Finding all of them pays a bonus.
## Returns the text to show.
func visit_square(name_sq: String) -> String:
	if squares_seen.has(name_sq):
		return "You have already been to %s." % name_sq
	squares_seen.append(name_sq)
	if squares_seen.size() >= SQUARES_TOTAL:
		kronor += SQUARE_BONUS
		_changed()
		return "%s: square %d of %d. You have found them all: %d kr bonus!" % [name_sq, squares_seen.size(), SQUARES_TOTAL, SQUARE_BONUS]
	_changed()
	return "%s: square %d of %d found. Keep exploring for the rest." % [name_sq, squares_seen.size(), SQUARES_TOTAL]


## A food you can eat: a thing from the shops, or garden produce. {} when unknown.
func find_food(id: String) -> Dictionary:
	var item := _find(catalog("food"), id)
	if item.is_empty():
		item = _find(_data.get("garden_produce", []), id)
	if item.is_empty():
		item = _find(catalog("pharmacy"), id)       # pharmacy goods are kept at home too (0.9.38)
	return item


## A neighbour's gift is given once per gift_cooldown_seconds, so talking again cannot
## farm it. Returns true when the gift may be given now (and starts the cooldown).
func gift_due(key: String) -> bool:
	var k := "gift_" + key
	if float(cooldowns.get(k, 0.0)) > 0.0:
		return false
	cooldowns[k] = float(_data.get("gift_cooldown_seconds", 600.0))
	return true


## The things you can buy in one kind of shop: "food", "cafe", "clothes",
## "furniture", "gym" or "bike".
func catalog(category: String) -> Array:
	match category:
		"food", "cafe", "clothes", "furniture", "gym", "ticket", "pharmacy", "books", "flowers":
			return _data.get(category, [])
		"bike":
			return [{"id": "bicycle", "name": "Cykel", "name_en": "bicycle",
				"price": int(_data.get("bike_price", 1200)), "words": ["cykel", "cykeln", "cyklar"],
				"say": "en cykel", "pl": "cyklar", "def": "cykeln"}]
	return []


func price_of(category: String, id: String) -> int:
	return int(_find(catalog(category), id).get("price", 0))


## Sells a piece of clothing you own back to the swap meet, at half its price. What you are wearing is not for sale.
func sell_clothes(id: String) -> String:
	var item := _find(catalog("clothes"), id)
	if item.is_empty() or not owned_clothes.has(id):
		return "You do not own that."
	if worn.values().has(id):
		return "You are wearing %s. Take it off first." % _both_names(item, id)
	var back := int(item.get("price", 0)) / 2
	owned_clothes.erase(id)
	kronor += back
	_changed()
	return "Sold %s for %d kr." % [_both_names(item, id), back]


## The goods the farmers' stall buys back: garden produce, and the fruit from the shop. {} for anything else.
func farm_item(id: String) -> Dictionary:
	var item := _find(_data.get("garden_produce", []), id)
	if item.is_empty():
		item = _find(catalog("food"), id)
		if String(item.get("section", "")) != "frukt":
			return {}
	return item


## The farmers' stall pays half of the price back for one of the goods you have at home.
func sell_produce(id: String) -> String:
	var item := farm_item(id)
	if item.is_empty() or int(stock.get(id, 0)) <= 0:
		return "You have none of that to sell."
	var back := maxi(1, int(item.get("price", 0)) / 2)
	stock[id] = int(stock[id]) - 1
	if int(stock[id]) <= 0:
		stock.erase(id)
	kronor += back
	_changed()
	return "Sold %s for %d kr." % [String(item.get("name", id)), back]


## Buys something. Returns a line of text for the player.
func buy(category: String, id: String) -> String:
	var item := _find(catalog(category), id)
	if item.is_empty():
		return "That is not sold here."
	var price := int(item.get("price", 0))
	var shown := _both_names(item, id)
	if _only_one(category) and owned_ids().has(id):
		return "You already have %s." % shown
	if kronor < price:
		return "%s costs %d kr. You have %d kr." % [shown, price, kronor]
	kronor -= price
	if category == "cafe":
		_apply(item, 1.0)
	else:
		_hand_over(category, id)
	Progress.note("buy")
	_changed()
	if category == "cafe":
		return "Enjoyed %s for %d kr." % [shown, price]
	return "Bought %s for %d kr." % [shown, price]


## Gives you one of a thing you have paid for, where things of its kind are kept.
func _hand_over(category: String, id: String) -> void:
	match category:
		"food", "pharmacy":
			stock[id] = int(stock.get(id, 0)) + 1
		"clothes":
			owned_clothes.append(id)
		"furniture":
			owned_furniture.append(id)
		"books":
			owned_books.append(id)
		"flowers":
			owned_flowers.append(id)
		"bike":
			bike = true
		"ticket":
			tickets += 1


## "Mjölk (milk)": the Swedish name with its English one in brackets, the way the game labels things (0.9.54).
func _both_names(item: Dictionary, id: String) -> String:
	var sv := String(item.get("name", id))
	var en := String(item.get("name_en", ""))
	return sv if en == "" else "%s (%s)" % [sv, en]


## Eats or drinks one of the things you carry at home.
func eat_from_stock(id: String) -> String:
	if int(stock.get(id, 0)) <= 0:
		return "You have none of that left."
	var item := find_food(id)
	var care: bool = not _find(catalog("pharmacy"), id).is_empty()
	# A toothbrush is used again and again: it stays in the cupboard (data/sv/life.json "reusable"), and helps once a day
	if bool(item.get("reusable", false)):
		if used_today.has(id):
			return "You have used the %s today. It helps again when you have slept." % String(item.get("name_en", id))
		used_today.append(id)
	else:
		stock[id] = int(stock[id]) - 1
		if int(stock[id]) <= 0:
			stock.erase(id)
	_apply(item, 1.0)
	_changed()
	# Medicine and washing things are not a meal, so they do not complete "eat something" (0.9.53)
	if not care:
		Progress.note("eat")
	var en: String = String(item.get("name_en", item.get("name", id)))
	if care:
		return String(item.get("done_en", "You used %s." % en))
	if bool(item.get("drink", false)):
		return "You drank %s." % en
	return "You had %s." % en


## The look key each clothes slot changes, and the look you start with. A hat has a key too: it is
## only in the look while a hat is worn (see _apply_slot), and the body draws a cap for it (body_plan.gd).
const LOOK_KEY := {"shirt": "shirt", "trousers": "pants", "shoes": "shoe", "hat": "hat"}
const DEFAULT_LOOK := {"shirt": "#5DADE2", "pants": "#4a5a78", "shoe": "#4a3b35"}


## Puts a piece of clothing on, in its slot (the one already worn there goes back to the wardrobe).
func wear(id: String) -> String:
	var item := _find(catalog("clothes"), id)
	if item.is_empty() or not owned_clothes.has(id):
		return "You do not own that."
	var slot := String(item.get("slot", "shirt"))
	_apply_slot(slot, String(item.get("color", "")))
	worn[slot] = id
	_changed()
	return "You put on %s." % String(item.get("name", id))


## Takes off the clothes in a slot, and the body goes back to its usual colour there.
func take_off(slot: String) -> String:
	if not worn.has(slot):
		return "You are not wearing that."
	var item := _find(catalog("clothes"), String(worn[slot]))
	worn.erase(slot)
	_apply_slot(slot, "")
	_changed()
	return "You take off %s." % String(item.get("name", "it"))


## Changes the body's colour for a slot and tells the player. An empty colour means your own, from before you put the
## clothes on: it is kept in the look under "own" while you wear them. Call it before `worn` changes to wear something.
func _apply_slot(slot: String, colour: String) -> void:
	if not LOOK_KEY.has(slot):
		return
	var key := String(LOOK_KEY[slot])
	var look: Dictionary = Storage.get_doc("character")
	if look.is_empty():
		return
	var own: Dictionary = look.get("own", {})
	if colour != "":
		if not worn.has(slot) and look.has(key):
			own[key] = look[key]
		look[key] = colour
	else:
		look[key] = String(own.get(key, DEFAULT_LOOK.get(key, "")))
		own.erase(key)
		if look[key] == "":
			look.erase(key)                          # no hat: the body draws none
	look["own"] = own
	Storage.put_doc("character", look)
	look_changed.emit(look)


## Saves the look made in the character window. A new outfit colour replaces the bought shirt you wear: the shirt goes
## back to the wardrobe.
func save_look(look: Dictionary) -> void:
	if worn.has("shirt") and look.get("shirt", "") != Storage.get_doc("character").get("shirt", ""):
		worn.erase("shirt")
		var own: Dictionary = look.get("own", {})
		own.erase("shirt")
	Storage.put_doc("character", look)
	_changed()


## Sleeping at home restores energy and every seventh night charges the rent.
func sleep() -> String:
	energy = 100.0
	hunger = maxf(0.0, hunger - 12.0)
	thirst = maxf(0.0, thirst - 12.0)
	nights += 1
	membership_days = maxi(0, membership_days - 1)
	var text := "You slept well. Energy is full."
	# Form from the day's training is added now, and only now (0.9.44).
	var gained := minf(training_pending, TRAINING_PER_NIGHT)
	training_pending = 0.0
	picked_today = []   # the garden has grown back overnight (0.9.44)
	used_today = []
	fitness = minf(100.0, fitness + gained)
	if gained >= 0.5:
		text += " Your training shows: form +%d." % int(round(gained))
	if nights % int(_data.get("rent_every_nights", 7)) == 0:
		var rent := int(_data.get("rent_per_week", 250))
		kronor -= rent
		text += " The rent was paid: -%d kr." % rent
	_changed()
	return text


func buy_membership() -> String:
	var price := int(_data.get("membership_price_per_week", 150))
	if kronor < price:
		return "A gym week costs %d kr. You have %d kr." % [price, kronor]
	kronor -= price
	membership_days += int(_data.get("membership_days_per_purchase", 7))
	_changed()
	return "You bought a gym membership for a week (%d days left)." % membership_days


## A haircut at the salon chair costs haircut_price kronor (data/sv/life.json, 0.9.52). The window sets the style.
func haircut_price() -> int:
	return int(_data.get("haircut_price", 550))


## Pays for a haircut. Returns the message; the kronor only go down when the cut is paid for.
func buy_haircut() -> String:
	var price: int = haircut_price()
	if kronor < price:
		return "A haircut costs %d kr. You have %d kr." % [price, kronor]
	kronor -= price
	_changed()
	return "Your haircut is done. It cost %d kr." % price


## The job a shift at this kind of place pays (the best one you qualify for), or {}.
func job_for(service: String) -> Dictionary:
	var pick: Dictionary = {}
	for j in _data.get("jobs", []):
		if String(j.get("service", "")) == service and Progress.level() >= int(j.get("min_level", 1)):
			if pick.is_empty() or int(j.get("pay", 0)) > int(pick.get("pay", 0)):
				pick = j
	return pick


## Why a shift cannot start here right now, or "" when it can.
func shift_problem(service: String) -> String:
	var job := job_for(service)
	if job.is_empty():
		return "There is no work here for you yet. Keep learning to unlock it."
	var left := float(cooldowns.get(String(job.get("id", "")), 0.0))
	if left > 0.0:
		return "You worked here recently. Come back in %d seconds." % int(ceilf(left))
	if energy < float(job.get("energy", 12)):
		return "You are too tired to work. Sleep at home first."
	return ""


## Pays for a shift in which `done` of `total` jobs were finished, `first_try`
## of them without going to the wrong place first. Half of the pay is for
## doing the jobs, half for getting them right the first time. Energy scales
## with the share done. (Without `first_try` the pay is the share done.)
func finish_shift(service: String, done: int, total: int, first_try: int = -1) -> String:
	var job := job_for(service)
	if job.is_empty() or total <= 0:
		return "The shift ended."
	var share := float(done) / float(total)
	var pay_share := share
	if first_try >= 0:
		pay_share = (float(done) + float(first_try)) / (2.0 * float(total))
	var pay := int(round(float(job.get("pay", 80)) * pay_share))
	var cost := float(job.get("energy", 12)) * maxf(0.5, share)
	kronor += pay
	energy = maxf(0.0, energy - cost)
	hunger = maxf(0.0, hunger - 8.0)
	thirst = maxf(0.0, thirst - 6.0)
	cooldowns[String(job.get("id", ""))] = float(_data.get("shift_cooldown_seconds", 90))
	_changed()
	var right := ""
	if first_try >= 0:
		right = ", %d right the first time" % first_try
	return "Shift as %s (%s): %d of %d jobs done%s. You were paid %d kr." % [job.get("name", ""), job.get("name_en", ""), done, total, right, pay]


## What the people here can sell, for the talk with them (see core/dialogue.gd):
## the category, the id, the names, the price, the word forms you can say
## ("words"), how the people say it ("say", "pl", "def") and, in the grocery
## store, where it stands ("where_sv", "where_en", "section"). `categories` is a
## list such as ["food", "ticket"]. With `kiosk_only`, only the food the station
## kiosk sells is listed.
func products_for(categories: Array, kiosk_only: bool = false) -> Array:
	var out: Array = []
	var shelf_info: Dictionary = _data.get("sections", {})
	for cat in categories:
		for item in catalog(String(cat)):
			if kiosk_only and String(cat) == "food" and not bool(item.get("kiosk", false)):
				continue
			var item_name: String = String(item.get("name", ""))
			var words: Array = []
			for wd in item.get("words", [item_name]):
				words.append(String(wd).to_lower())
			var say: String = String(item.get("say", item_name.to_lower()))
			var section: Dictionary = shelf_info.get(String(item.get("section", "")), {})
			out.append({"cat": String(cat), "id": String(item.get("id", "")), "name": item_name,
				"name_en": String(item.get("name_en", "")), "price": int(item.get("price", 0)), "words": words,
				"say": say, "pl": String(item.get("pl", item_name.to_lower())), "def": String(item.get("def", say)),
				"section": String(item.get("section", "")), "restaurant": bool(item.get("restaurant", false)),
				"where_sv": String(section.get("sv", "")), "where_en": String(section.get("en", ""))})
	return out


## What one room sells. A bakery shares the grocery's service but sells only the
## bread shelf (section "brod"), so its talk and its till match its shelves (0.9.37).
## Any other room sells what its service sells.
func products_for_room(service: String, room: String) -> Array:
	var all: Array = products_for_service(service)
	if room != "bakery":
		return all
	var bread: Array = []
	for p in all:
		if String(p.get("section", "")) == "brod":
			bread.append(p)
	return bread


## What one kind of place sells: "food" (the grocery store), "cafe", "ticket"
## (the station: tickets and the kiosk), "clothes", "furniture", "bike".
func products_for_service(service: String) -> Array:
	match service:
		"food", "clothes", "furniture", "bike", "pharmacy", "books", "flowers":
			return products_for([service])
		"cafe":
			return _without_restaurant(products_for(["cafe"]), false)
		"restaurant":
			return _without_restaurant(products_for(["cafe"]), true)
		"ticket":
			return products_for(["ticket", "food"], true)
	return []


## The cafe list also holds the restaurant's junk food and salad (flagged "restaurant"); each room gets its own part.
func _without_restaurant(list: Array, want: bool) -> Array:
	var out: Array = []
	for p in list:
		if bool(p.get("restaurant", false)) == want:
			out.append(p)
	return out


## What a shop calls its kinds of goods, and the kinds it does not sell (life.json "shop_words"), for the talk
## engine (0.9.56). Empty for a place that has no such words.
func shop_words(service: String) -> Dictionary:
	var all: Dictionary = _data.get("shop_words", {})
	var out: Dictionary = all.get(service, {})
	return out


## Everything that is sold anywhere (people use it to say where a thing is sold).
func all_products() -> Array:
	return products_for(["food", "cafe", "ticket", "clothes", "furniture", "bike", "pharmacy", "books", "flowers"])


## The shelves of the grocery store: section id -> {"name", "name_en", "sv", "en"}.
func food_sections() -> Dictionary:
	return _data.get("sections", {})


## The things you own that can only be bought once (clothes, furniture, the bicycle).
func owned_ids() -> Array:
	var out: Array = []
	out.append_array(owned_clothes)
	out.append_array(owned_furniture)
	out.append_array(owned_books)
	out.append_array(owned_flowers)
	if bike:
		out.append("bicycle")
	return out


func membership_price() -> int:
	return int(_data.get("membership_price_per_week", 150))


## Can you work a shift at this kind of place now? "state" is "ok", "none" (no
## job here), "level" (a job, but you need a higher level: "level"), "wait"
## (you just worked) or "tired". "pay" is what a full shift pays.
func shift_state(service: String) -> Dictionary:
	var lowest: int = 0
	for j in _data.get("jobs", []):
		if String(j.get("service", "")) == service:
			var need: int = int(j.get("min_level", 1))
			if lowest == 0 or need < lowest:
				lowest = need
	if lowest == 0:
		return {"state": "none", "level": 0, "pay": 0}
	var job: Dictionary = job_for(service)
	if job.is_empty():
		return {"state": "level", "level": lowest, "pay": 0}
	var pay: int = int(job.get("pay", 80))
	if float(cooldowns.get(String(job.get("id", "")), 0.0)) > 0.0:
		return {"state": "wait", "level": lowest, "pay": pay}
	if energy < float(job.get("energy", 12)):
		return {"state": "tired", "level": lowest, "pay": pay}
	return {"state": "ok", "level": lowest, "pay": pay}


## True for the kinds of things you only ever have one of each of.
func _only_one(category: String) -> bool:
	return category in ["clothes", "furniture", "books", "flowers", "bike"]


## Takes a thing from a shelf: it goes into your basket until you pay at the till. Returns "" or, when it stays on the
## shelf, the reason.
func basket_add(product: Dictionary) -> String:
	var id := String(product.get("id", ""))
	if _only_one(String(product.get("cat", ""))):
		if owned_ids().has(id):
			return "You already have %s." % _both_names(product, id)
		if basket.any(func(b): return String(b.get("id", "")) == id):
			return "%s is already in your basket." % _both_names(product, id)
	basket.append(product)
	changed.emit()
	return ""


func basket_total() -> int:
	var total: int = 0
	for b in basket:
		total += int(b.get("price", 0))
	return total


func basket_clear() -> void:
	basket = []
	changed.emit()


## Pays for everything in the basket, by card or in cash (method "card" or "cash"; 0.9.75). The money is the same
## either way; the method is counted in `payments` and named in the line of text returned for the player.
func pay_basket(method: String = "card") -> String:
	var total: int = basket_total()
	if basket.is_empty():
		return "Your basket is empty."
	if kronor < total:
		return "The basket costs %d kr. You have %d kr." % [total, kronor]
	var names: PackedStringArray = PackedStringArray()
	for b in basket:
		var cat: String = String(b.get("cat", "food"))
		var id: String = String(b.get("id", ""))
		names.append(String(b.get("name", id)))
		_hand_over(cat, id)
	kronor -= total
	var how: String = "cash" if method == "cash" else "card"
	payments[how] = int(payments.get(how, 0)) + 1
	basket = []
	_changed()
	Progress.note("buy")
	var paid_how: String = "in cash" if how == "cash" else "by card"
	return "Paid %d kr %s for %s. It is kept at home." % [total, paid_how, ", ".join(names)]


## Gym equipment, or dancing in the pavilion. Equipment needs a membership.
func exercise(kind: String, id: String) -> String:
	var item: Dictionary = _find(_data.get("gym", []), id)
	if kind == "dance":
		item = _data.get("dance", {})
	elif item.is_empty():
		return "Nothing to use here."
	if kind == "gym" and membership_days <= 0:
		return "You need a gym membership first (ask at the desk)."
	var cost := float(item.get("energy", 10))
	if energy < cost:
		return "You are too tired for that. Sleep at home first."
	energy -= cost
	hunger = maxf(0.0, hunger - float(item.get("hunger", 4)))
	thirst = maxf(0.0, thirst - float(item.get("thirst", 6)))
	var gain := float(item.get("fitness", 1.0)) * (1.0 - fitness / 120.0)
	training_pending += maxf(0.2, gain)   # form arrives when you sleep (0.9.44)
	health = clampf(health + float(item.get("health", 1.0)), 0.0, 100.0)   # moving the body helps health a little (0.9.38)
	_changed()
	return "%s. Form grows when you sleep." % item.get("name_en", "Exercise")


## Walking and running on the street build fitness (0.9.39): running about five times as fast as walking,
## and both less the fitter you already are, as with the gym. Called each physics frame while you move.
func moved(seconds: float, running: bool) -> void:
	var per_min := 0.5 if running else 0.1
	training_pending += per_min * seconds / 60.0 * (1.0 - fitness / 120.0)


## Cycling builds form too (0.9.44), the same way as walking and running. Called while you ride.
func cycled(seconds: float) -> void:
	training_pending += CYCLING_PER_MIN * seconds / 60.0 * (1.0 - fitness / 120.0)


## How far you can move at once, from hunger (0.9.39): above 10 % of food you move as normal. Below
## 10 % you slow down, to half speed when the food bar is empty. Running is not allowed (see cannot_run).
func hunger_speed_factor() -> float:
	if hunger >= 10.0:
		return 1.0
	return lerpf(0.5, 1.0, clampf(hunger / 10.0, 0.0, 1.0))


## True when you are too hungry to run: the food bar is under 10 % (0.9.39).
func cannot_run() -> bool:
	return hunger < 10.0


func _apply(item: Dictionary, scale: float) -> void:
	hunger = clampf(hunger + float(item.get("hunger", 0)) * scale, 0.0, 100.0)
	thirst = clampf(thirst + float(item.get("thirst", 0)) * scale, 0.0, 100.0)
	energy = clampf(energy + float(item.get("energy", 0)) * scale, 0.0, 100.0)
	health = clampf(health + float(item.get("health", 0)) * scale, 0.0, 100.0)   # food and medicine (0.9.38)


## How the look is judged, 0 to 100 (0.9.38): fitness, health, the clothes you wear and your haircut.
## Shown in the appearance bar. Health counts most.
func appearance() -> float:
	var clothes: float = clampf(float(worn.size()) / 3.0, 0.0, 1.0) * 100.0
	return 0.25 * fitness + 0.35 * health + 0.2 * clothes + 0.1 * haircut_score() + 0.1 * shower_score()


## Nights since your last shower (0.9.40).
func nights_unwashed() -> int:
	return nights - last_shower


## How fresh you are, 0 to 100 (0.9.40): full after a shower the same day, falling a little each night.
## Gone after a week (seven nights without one).
func shower_score() -> float:
	var n := nights_unwashed()
	return clampf(100.0 - float(maxi(0, n)) * (100.0 / 7.0), 0.0, 100.0)


## True when it has been more than a week since the last shower: you give off a stink (0.9.40).
func stinks() -> bool:
	return nights_unwashed() > 7


## Picks up a hidden find (0.9.41). Each one counts once; the kronor and the phrase go to your collection.
func collect_find(id: String) -> String:
	var f: Dictionary = Finds.get_find(id)
	if f.is_empty():
		return "Nothing here."
	if found_ids.has(id):
		return "You have already found %s." % String(f.get("name", id))
	found_ids.append(id)
	kronor += int(f.get("reward", 0))
	_changed()
	var text := "You found %s! +%d kr. \"%s\" means \"%s\". It is in your Finds book." % [
		String(f.get("name", id)), int(f.get("reward", 0)), String(f.get("phrase", "")), String(f.get("phrase_en", ""))]
	if bool(f.get("secret", false)):
		text = "A secret! " + text
	# Every ordinary find picked up: say so once, at the moment the last one is made (0.9.42)
	if not bool(f.get("secret", false)) and regular_found() == Finds.regular_count():
		text += " You have found every hidden find in Solberga!"
	return text


## How many of the ordinary (not secret) finds you have made (0.9.42).
func regular_found() -> int:
	var n := 0
	for f in Finds.LIST:
		var d: Dictionary = f
		if not bool(d.get("secret", false)) and found_ids.has(String(d.get("id", ""))):
			n += 1
	return n


## Sets what you are saving up for (0.9.41). Only a target: the price is shown, and you buy it at the shop yourself.
func set_goal(category: String, id: String) -> String:
	var item := _find(catalog(category), id)
	if item.is_empty():
		return "That is not sold here."
	goal_cat = category
	goal_id = id
	_changed()
	return "You are saving up for %s (%d kr)." % [String(item.get("name", id)), int(item.get("price", 0))]


func clear_goal() -> void:
	goal_cat = ""
	goal_id = ""
	_changed()


## The saving goal as numbers (0.9.41): the name, the price, how much you have, and whether you can buy it now.
## Empty when you are saving for nothing.
func goal_info() -> Dictionary:
	if goal_cat == "" or goal_id == "":
		return {}
	var item := _find(catalog(goal_cat), goal_id)
	if item.is_empty():
		return {}
	var price := int(item.get("price", 0))
	return {"name": String(item.get("name", goal_id)), "price": price, "have": kronor,
		"need": maxi(0, price - kronor), "affordable": kronor >= price, "owned": owned_ids().has(goal_id)}


## A shower in the bathroom at home (0.9.40). Fresh again; it helps how you look.
func shower() -> String:
	last_shower = nights
	_changed()
	return "You take a shower and feel fresh. Your look improves."


## How neat the haircut is, 0 to 100, from the hair style of the character.
func haircut_score() -> float:
	var look: Dictionary = Storage.get_doc("character")
	var style := String(look.get("hair_style", "short"))
	var scores := {"short": 85.0, "bun": 80.0, "ponytail": 75.0, "curly": 75.0, "long": 65.0, "bald": 60.0}
	return float(scores.get(style, 70.0))


## True when health is low enough that the body shows it: a heavier build, poor skin and long hair (0.9.38).
func looks_unwell() -> bool:
	return health < 40.0


## The look the body is drawn with (0.9.38). The saved look is kept as it is; when health is low the
## body is drawn heavier, with long hair and greyer, poorer skin.
func body_look(look: Dictionary) -> Dictionary:
	var out: Dictionary = look.duplicate()
	if not looks_unwell():
		return out
	out["build"] = "round"
	out["hair_style"] = "long"
	var skin := Color(String(look.get("skin", "#F3CDB0")))
	out["skin"] = "#" + skin.lerp(Color("#A7A38E"), 0.35).to_html(false)
	return out


## Pays for one ride on a bus or a tram. Returns false, and takes nothing, when you cannot pay.
func pay_fare(amount: int) -> bool:
	if kronor < amount:
		return false
	kronor -= amount
	_changed()
	return true


## Kronor from the daily chest and other rewards.
func earn(amount: int) -> void:
	kronor += amount
	_changed()


func _find(list: Array, id: String) -> Dictionary:
	for item in list:
		if item is Dictionary and String(item.get("id", "")) == id:
			return item
	return {}


func _changed() -> void:
	save()
	var unwell := looks_unwell()
	if unwell != _unwell_shown:                  # the body changes when health crosses the line (0.9.38)
		_unwell_shown = unwell
		look_changed.emit(Storage.get_doc("character"))
	changed.emit()
