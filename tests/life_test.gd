# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Tests of everyday life in the town (scripts/autoload/life.gd): money, shops, food, clothes, work, sleep and the needs.
## Run by tools/test_daily_life.py, which gives it a temporary folder, so no real save is read or written:
##   godot --headless --path . --script res://tests/life_test.gd -- --dir=/abs/folder/
extends SceneTree

var passed := 0
var failed := 0
var life: Node
var storage: Node
var progress: Node


func _initialize() -> void:
	await process_frame      # the autoloads exist from the first frame
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		print("FAIL: --dir is missing")
		quit(1)
		return
	life = root.get_node("Life")
	storage = root.get_node("Storage")
	progress = root.get_node("Progress")
	storage.folder = dir
	storage.open("life_test")
	root.get_node("Learner").load_state()
	progress.load_state()
	for test in [_test_start, _test_buying, _test_basket, _test_selling, _test_food, _test_clothes, _test_own_colour,
			_test_sleep, _test_gym, _test_work, _test_needs, _test_garden_and_finds, _test_goal, _test_slots, _test_catalogue]:
		life.reset()
		test.call()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: " + what)


func product(category: String, id: String) -> Dictionary:
	for p in life.products_for([category]):
		if p["id"] == id:
			return p
	return {}


func first(category: String) -> Dictionary:
	return life.products_for([category])[0]


func wearable(slot: String) -> Array:
	return life.catalog("clothes").filter(func(c): return c.get("slot", "") == slot)


func _test_start() -> void:
	check(life.kronor == 3000, "you start with 3000 kr")
	check(life.stock.is_empty() and life.owned_ids().is_empty() and life.basket.is_empty(), "you start with nothing")
	life.payments["cash"] = 4
	life.reset()
	check(life.payments == {"card": 0, "cash": 0}, "starting over clears the count of payments")


func _test_buying() -> void:
	for category in ["clothes", "furniture", "books", "flowers", "bike"]:
		life.kronor = 100000
		var item := first(category)
		life.buy(category, item["id"])
		check(life.kronor == 100000 - int(item["price"]), "%s: you pay the price" % category)
		check(life.owned_ids().has(item["id"]), "%s: you own what you paid for" % category)
		life.buy(category, item["id"])
		check(life.kronor == 100000 - int(item["price"]), "%s: you do not pay for a second one" % category)
	life.kronor = 1
	var milk := first("food")
	life.buy("food", milk["id"])
	check(life.kronor == 1 and life.stock.is_empty(), "you cannot buy what you cannot pay for")
	check(life.buy("food", "no_such_thing") == "That is not sold here." and life.kronor == 1, "an unknown thing is not sold")
	life.kronor = 1000
	life.buy("ticket", first("ticket")["id"])
	check(life.tickets == 1, "a ticket is counted")
	check(not life.pay_fare(5000) and life.pay_fare(10), "a fare is taken only when you have the money")


## Everything you pay for at the till is yours, whatever kind of shop you took it in.
func _test_basket() -> void:
	for category in ["food", "pharmacy", "clothes", "books", "flowers", "furniture"]:
		life.reset()
		life.kronor = 100000
		var item := first(category)
		life.basket_add(item)
		check(life.basket_total() == int(item["price"]), "%s: the basket costs what is in it" % category)
		life.pay_basket("cash")
		check(life.kronor == 100000 - int(item["price"]) and life.basket.is_empty(), "%s: the basket is paid for" % category)
		check(life.owned_ids().has(item["id"]) or int(life.stock.get(item["id"], 0)) == 1, "%s: you get what you paid for at the till" % category)
	check(life.payments == {"card": 0, "cash": 1}, "a cash payment is counted")
	life.reset()
	var shirt := first("clothes")
	life.basket_add(shirt)
	life.basket_add(shirt)
	check(life.basket.size() == 1, "one of each garment is enough")
	life.pay_basket()
	life.basket_add(shirt)
	check(life.basket.is_empty() and life.owned_clothes == [shirt["id"]], "a garment you own does not go in the basket")
	var milk := first("food")
	life.basket_add(milk)
	life.basket_add(milk)
	check(life.basket.size() == 2, "you can take two of the same food")
	life.kronor = 1
	life.pay_basket()
	check(life.kronor == 1 and life.basket.size() == 2 and life.stock.is_empty(), "a basket you cannot pay for stays a basket")
	life.basket_clear()
	check(life.pay_basket() == "Your basket is empty." and life.kronor == 1, "an empty basket costs nothing")


func _test_selling() -> void:
	var shirt: Dictionary = wearable("shirt")[0]
	life.kronor = 10000
	life.buy("clothes", shirt["id"])
	var before: int = life.kronor
	life.wear(shirt["id"])
	life.sell_clothes(shirt["id"])
	check(life.kronor == before and life.owned_clothes.has(shirt["id"]), "what you wear is not for sale")
	life.take_off("shirt")
	life.sell_clothes(shirt["id"])
	check(life.kronor == before + int(shirt["price"]) / 2 and not life.owned_clothes.has(shirt["id"]), "a garment sells for half its price")
	life.sell_clothes(shirt["id"])
	check(life.kronor == before + int(shirt["price"]) / 2, "a garment is sold once")
	for item in life.catalog("food") + life.catalog("garden_produce"):
		if life.farm_item(item["id"]).is_empty():
			continue
		life.kronor = 1000
		life.stock = {item["id"]: 1}
		life.sell_produce(item["id"])
		check(life.kronor > 1000 and life.kronor <= 1000 + int(item["price"]) and life.stock.is_empty(), "%s sells for no more than it costs" % item["id"])


func _test_food() -> void:
	for item in life.catalog("food"):
		life.hunger = 50.0
		life.thirst = 50.0
		life.stock = {item["id"]: 2}
		life.eat_from_stock(item["id"])
		check(int(life.stock.get(item["id"], 0)) == 1, "%s is used up" % item["id"])
		check(life.hunger + life.thirst > 100.0, "%s feeds you" % item["id"])
	life.stock = {}
	check(life.eat_from_stock("no_such_thing") == "You have none of that left.", "you cannot eat what you do not have")
	# the toothbrush stays in the cupboard, and helps once a day
	life.health = 20.0
	life.stock = {"tandborste": 1}
	life.eat_from_stock("tandborste")
	var once: float = life.health
	for i in 10:
		life.eat_from_stock("tandborste")
	check(once > 20.0 and life.health == once and life.stock == {"tandborste": 1}, "brushing your teeth again the same day does not help more")
	life.sleep()
	life.eat_from_stock("tandborste")
	check(life.health > once, "brushing your teeth helps again the next day")
	life.thirst = 0.0
	life.drink_fountain()
	check(life.thirst == 35.0, "the drinking fountain gives water")


func _test_clothes() -> void:
	storage.put_doc("character", {"name": "Test", "shirt": "#E58FA0"})
	check(life.wear(wearable("shirt")[0]["id"]) == "You do not own that." and life.worn.is_empty(), "you cannot wear what you do not own")
	for item in life.catalog("clothes"):
		life.kronor = 10000
		life.buy("clothes", item["id"])
		life.wear(item["id"])
		check(life.worn.get(item["slot"]) == item["id"], "%s is worn" % item["id"])
		check(storage.get_doc("character").get(life.LOOK_KEY[item["slot"]]) == item["color"], "%s changes the body" % item["id"])
	check(life.worn.size() == 4, "one garment is worn in each slot")
	life.take_off("hat")
	check(not storage.get_doc("character").has("hat"), "no hat is drawn when you take it off")
	check(life.take_off("hat") == "You are not wearing that.", "a hat comes off once")


## The colour chosen in the character window comes back when bought clothes come off.
func _test_own_colour() -> void:
	var shirts := wearable("shirt")
	storage.put_doc("character", {"name": "Test", "shirt": "#E58FA0"})
	life.kronor = 10000
	for s in shirts:
		life.buy("clothes", s["id"])
		life.wear(s["id"])
	life.take_off("shirt")
	check(storage.get_doc("character")["shirt"] == "#E58FA0", "taking a bought shirt off brings your own colour back")
	life.wear(shirts[0]["id"])
	var look: Dictionary = storage.get_doc("character")
	look["shirt"] = "#8FC28A"
	life.save_look(look)
	check(not life.worn.has("shirt") and storage.get_doc("character")["shirt"] == "#8FC28A", "a new outfit colour goes on in place of the bought shirt")
	life.wear(shirts[0]["id"])
	look = storage.get_doc("character")
	look["name"] = "Other"
	life.save_look(look)
	check(life.worn.has("shirt"), "a new name leaves the clothes on")
	life.take_off("shirt")
	check(storage.get_doc("character")["shirt"] == "#8FC28A" and storage.get_doc("character")["name"] == "Other", "your own colour comes back after that too")


func _test_sleep() -> void:
	life.energy = 5.0
	life.training_pending = 40.0
	life.membership_days = 1
	life.sleep()
	check(life.energy == 100.0 and life.nights == 1 and life.membership_days == 0, "a night gives energy and uses a gym day")
	check(life.fitness == 10.0 + life.TRAINING_PER_NIGHT and life.training_pending == 0.0, "a night gives at most %d form" % life.TRAINING_PER_NIGHT)
	var before: int = life.kronor
	for i in 5:
		life.sleep()
	check(life.kronor == before, "no rent before the seventh night")
	life.sleep()
	check(life.kronor == before - 1300, "the rent is paid on the seventh night")
	check(not life.stinks() and life.nights_unwashed() == 7, "a week without a shower is the limit")
	life.sleep()
	check(life.stinks() and life.shower_score() == 0.0, "after more than a week you smell")
	life.shower()
	check(not life.stinks() and life.shower_score() == 100.0, "a shower helps")


func _test_gym() -> void:
	var id: String = life.catalog("gym")[0]["id"]
	check(life.exercise("gym", id).begins_with("You need a gym membership"), "the gym needs a membership")
	life.buy_membership()
	check(life.kronor == 2900 and life.membership_days == 7, "a gym week costs 100 kr and lasts seven days")
	life.energy = 100.0
	life.exercise("gym", id)
	check(life.energy < 100.0 and life.training_pending > 0.0 and life.fitness == 10.0, "training tires you, and form waits for the night")
	life.energy = 0.0
	check(life.exercise("dance", "dance").begins_with("You are too tired"), "you cannot dance without energy")


func _test_work() -> void:
	progress.data["xp"] = 0
	var state: Dictionary = life.shift_state("cafe")
	check(state["state"] == "ok" and life.shift_problem("cafe") == "", "there is work at the café from the start")
	check(life.shift_state("furniture")["state"] == "none", "there is no work at the furniture shop")
	check(life.shift_state("gym")["state"] == "level", "work at the gym needs a higher level")
	var before: int = life.kronor
	life.finish_shift("cafe", 4, 4, 4)
	check(life.kronor == before + int(state["pay"]), "a perfect shift gives the full pay")
	check(life.shift_state("cafe")["state"] == "wait" and life.shift_problem("cafe") != "", "then you have to wait")
	life.tick(life.cooldowns["diskare"])
	check(life.shift_state("cafe")["state"] == "ok", "after the wait there is work again")
	before = life.kronor
	life.finish_shift("cafe", 0, 4, 0)
	check(life.kronor == before, "a shift with nothing done pays nothing")
	life.cooldowns = {}
	life.energy = 1.0
	check(life.shift_state("cafe")["state"] == "tired", "you cannot work without energy")


func _test_needs() -> void:
	life.tick(60.0)
	check(life.hunger < 80.0 and life.thirst < 80.0 and life.energy < 90.0 and life.toilet < 100.0, "the needs go down with time")
	check(life.hunger_speed_factor() == 1.0 and not life.cannot_run(), "you run when you have eaten")
	life.hunger = 0.0
	check(life.hunger_speed_factor() == 0.5 and life.cannot_run(), "you walk slowly with an empty stomach")
	check(life.tick(89.0) == "" and life.tick(2.0) == "hospital", "hunger sends you to hospital after 90 seconds")
	life.treat_hospital()
	check(life.hunger == 55.0 and life.tick(0.1) != "hospital", "the hospital feeds you")
	life.reset()
	life.toilet = 0.0
	check(life.tick(46.0) == "accident", "an empty toilet bar ends in an accident")
	life.accident()
	check(life.toilet == 100.0 and life.tick(0.1) == "", "and then it is over")
	life.energy = 0.0
	check(life.tick(61.0) == "passout", "without energy you fall asleep")
	life.wake_up()
	check(life.energy == 25.0 and life.tick(0.1) == "", "and wake up with some")
	life.reset()
	life.energy = 0.0
	life.tick(50.0)
	life.reset()
	life.energy = 0.0
	check(life.tick(20.0) == "", "starting over clears how long a need has been empty")
	life.health = 39.0
	check(life.looks_unwell() and life.body_look({"build": "slim"})["build"] == "round", "low health shows")


func _test_garden_and_finds() -> void:
	for i in 5:
		life.pick_crop("bed_%d" % i)
	life.pick_crop("bed_0")
	var total := 0
	for id in life.stock:
		total += int(life.stock[id])
	check(total == life.PICKS_PER_DAY, "the garden gives %d things a day" % life.PICKS_PER_DAY)
	life.sleep()
	life.pick_crop("bed_0")
	check(life.picked_today == ["bed_0"], "the garden grows back overnight")
	var find: Dictionary = load("res://scripts/core/finds.gd").LIST[0]
	var before: int = life.kronor
	life.collect_find(find["id"])
	life.collect_find(find["id"])
	check(life.kronor == before + int(find["reward"]), "a hidden find pays once")
	before = life.kronor
	for name_sq in ["A", "B", "B", "C", "D", "D"]:
		life.visit_square(name_sq)
	check(life.kronor == before + life.SQUARE_BONUS, "the four squares pay one bonus")
	check(life.gift_due("anna") and not life.gift_due("anna") and life.gift_due("erik"), "a neighbour gives one gift at a time")


func _test_goal() -> void:
	check(life.goal_info().is_empty(), "there is no goal at first")
	life.set_goal("bike", "bicycle")
	var goal: Dictionary = life.goal_info()
	check(goal["price"] == 3500 and goal["need"] == 500 and not goal["affordable"] and not goal["owned"], "the goal says how much is missing")
	life.earn(500)
	life.buy("bike", "bicycle")
	check(life.goal_info()["owned"] and life.kronor == 0, "a goal you bought is reached")
	life.clear_goal()
	check(life.goal_info().is_empty(), "a goal can be dropped")


## Nothing of one save may show up in another.
func _test_slots() -> void:
	life.kronor = 777
	life.health = 90.0
	life.owned_furniture = ["soffa"]
	life.payments = {"card": 2, "cash": 3}
	life.save()
	var saved: Dictionary = storage.get_doc("life")
	life.reset()
	storage.put_doc("life", saved)
	life.load_state()
	check(life.kronor == 777 and life.health == 90.0 and life.owned_furniture == ["soffa"] and life.payments == {"card": 2, "cash": 3}, "a save comes back as it was")
	life.basket_add(first("food"))
	life.hunger = 0.0
	life.tick(80.0)
	storage.put_doc("life", {"kronor": 50, "nights": 9})      # an old save, from before most of the things here
	life.load_state()
	check(life.kronor == 50 and life.nights == 9 and life.last_shower == 9, "an old save keeps what it has")
	check(life.health == 70.0 and life.owned_furniture.is_empty(), "an old save gets nothing from the save played before it")
	check(life.basket.is_empty(), "the basket stays in the other save")
	life.hunger = 0.0
	check(life.tick(20.0) == "", "the time spent hungry stays in the other save")
	life.owned_furniture = ["soffa"]
	storage.put_doc("life", {})
	life.load_state()
	check(life.kronor == 3000 and life.owned_furniture.is_empty(), "a save without everyday life starts from the beginning")


func _test_catalogue() -> void:
	var seen := {}
	for p in life.all_products():
		check(not seen.has(p["id"]), "%s is sold under one id" % p["id"])
		seen[p["id"]] = true
		check(int(p["price"]) > 0 and p["name"] != "" and p["name_en"] != "" and not p["words"].is_empty(), "%s has a price, two names and words to say" % p["id"])
	for s in ["food", "cafe", "restaurant", "ticket", "clothes", "furniture", "bike", "pharmacy", "books", "flowers"]:
		check(not life.products_for_service(s).is_empty(), "%s sells something" % s)
	for p in life.products_for_room("food", "bakery"):
		check(p["section"] == "brod", "the bakery sells bread")
