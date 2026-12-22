# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The weekly race (0.9.76): three timed loops through the town's new streets, from one start and finish.
##
## A route is a list of crossings [i, j]: street i along x and street j along z (city.gd, City.line_x and
## City.line_z turn them into metres). Point 0 is the start and finish, the others are checkpoints. Checkpoints
## must be taken in order, and the run ends back at point 0 after the last one. Stopping early costs nothing.
## The route for the week is the one the calendar gives (calendar.gd, race_route), so there is always a reason
## to run again. Rewards: XP for a finish (at most REWARD_LIMIT finishes a game day are paid), and a bonus
## when the time beats the player's best for that route. Nothing expires.
##
## Written in the plain subset of GDScript that tools/test_race.py can run without Godot (see calendar.gd).
extends RefCounted

const ROUTES: Array = [
	{"id": "ostra", "sv": "Östra rundan", "en": "The east loop", "points": [[2, 2], [5, 2], [5, 4], [2, 4]]},
	{"id": "sodra", "sv": "Södra rundan", "en": "The south loop", "points": [[2, 2], [2, 4], [4, 4], [4, 2]]},
	{"id": "vastra", "sv": "Västra rundan", "en": "The west loop", "points": [[2, 2], [-1, 2], [-1, 4], [2, 4]]},
]
const REACH_M: float = 7.0        # a checkpoint counts when the runner is this close to it, in metres
const XP_FINISH: int = 20
const XP_BEST: int = 30           # on top of XP_FINISH, for a new best time on the route
const REWARD_LIMIT: int = 3       # finishes that pay XP in one game day (the times are still kept)


## A run that has not started yet, on route index `route`.
static func new_run(route: int) -> Dictionary:
	return {"route": route, "state": "ready", "next": 1, "elapsed": 0.0, "splits": []}


## How many points the route has (the start and finish counts as one).
static func points_count(route: int) -> int:
	var pts: Array = ROUTES[route]["points"]
	return pts.size()


## The crossing [i, j] of point k on the route.
static func point_of(route: int, k: int) -> Array:
	var pts: Array = ROUTES[route]["points"]
	return pts[k]


## The route's name in Swedish and English, joined with " · ".
static func route_name(route: int) -> String:
	var r: Dictionary = ROUTES[route]
	return "%s · %s" % [r["sv"], r["en"]]


## Starts the run at the start. A finished run ("done") or one not begun ("ready") can be started again; a run
## already going cannot. Returns false when it is already running.
static func start(run: Dictionary) -> bool:
	if run["state"] == "running":
		return false
	run["state"] = "running"
	run["next"] = 1
	run["elapsed"] = 0.0
	run["splits"] = []
	return true


## Counts the time while the run is going.
static func tick(run: Dictionary, delta: float) -> void:
	if run["state"] == "running":
		run["elapsed"] = float(run["elapsed"]) + delta


## The point the runner must reach next: the next checkpoint, then the start and finish. -1 when not running.
static func next_point(run: Dictionary) -> int:
	if run["state"] != "running":
		return -1
	var n: int = points_count(int(run["route"]))
	var nxt: int = int(run["next"])
	if nxt < n:
		return nxt
	return 0


## The runner is at point k. Returns "split" (the next checkpoint, in order), "finish" (back at the start after the
## last checkpoint) or "ignored" (any other point, or the run is not going).
static func reach(run: Dictionary, k: int) -> String:
	if run["state"] != "running":
		return "ignored"
	var n: int = points_count(int(run["route"]))
	var nxt: int = int(run["next"])
	if k == nxt and k < n:
		var splits: Array = run["splits"]
		splits.append(float(run["elapsed"]))
		run["next"] = nxt + 1
		return "split"
	if k == 0 and nxt >= n:
		run["state"] = "done"
		return "finish"
	return "ignored"


## Stops the run without a penalty. Its time is lost, and it can be started again at once.
static func stop(run: Dictionary) -> void:
	run["state"] = "ready"
	run["next"] = 1
	run["elapsed"] = 0.0
	run["splits"] = []


## "1:23.4" for 83.4 seconds.
static func time_text(seconds: float) -> String:
	var total_tenths: int = int(seconds * 10.0 + 0.5)
	var mins: int = int(float(total_tenths) / 600.0)
	var rest: int = total_tenths - mins * 600
	var secs: int = int(float(rest) / 10.0)
	var tenth: int = rest - secs * 10
	return "%d:%02d.%d" % [mins, secs, tenth]


## The race record: the best time per route, and how many finishes were paid on the game day `day`.
static func new_record() -> Dictionary:
	return {"day": -1, "paid": 0, "best": {}}


## Starts a new game day's count of paid finishes when the day has changed.
static func roll_record(record: Dictionary, game_day: int) -> Dictionary:
	if int(record["day"]) != game_day:
		record["day"] = game_day
		record["paid"] = 0
	return record


## A finish on route `route` in `time` seconds. Updates the best time, and pays XP while the day's limit lasts.
## Returns {xp, best (a new best time), paid, previous (the old best, 0 for none)}.
static func finish(record: Dictionary, route: int, game_day: int, time: float) -> Dictionary:
	roll_record(record, game_day)
	var key: String = ROUTES[route]["id"]
	var best: Dictionary = record["best"]
	var before: float = float(best.get(key, 0.0))
	var is_best: bool = before <= 0.0 or time < before
	if is_best:
		best[key] = time
	var paid: bool = int(record["paid"]) < REWARD_LIMIT
	var xp: int = 0
	if paid:
		record["paid"] = int(record["paid"]) + 1
		xp = XP_FINISH
		if is_best:
			xp = XP_FINISH + XP_BEST
	return {"xp": xp, "best": is_best, "paid": paid, "previous": before}
