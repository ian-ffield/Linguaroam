# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## The CEFR ladder (0.9.83): six bands, twenty-one steps each, from A1.0 to C2.20, and the weekly test that moves the learner on it.
##
## Pure functions, no scene and no autoloads, so tools/test_cefr.py can run them the way it runs tutor.gd.
## Written in the plain subset of GDScript that tools/test_dialogue.py reads (typed `var x: T = ...`, no `:=`).
##
## The ladder is one number, the index: 0 is A1.0, 20 is A1.20, 21 is A2.0 and 125 is C2.20.
## The weekly test is the same adaptive placement test (Karin at the Språkcentrum). Its result is a band; the learner
## moves towards the middle step of that band, by at most MAX_RISE steps up or MAX_FALL steps down a week.
## Nothing else moves the level: a talk builds up practice, the weekly test reassesses it.
extends RefCounted

const BANDS: Array = ["A1", "A2", "B1", "B2", "C1", "C2"]
const STEPS: int = 21            # steps 0 to 20 in every band
const TOP: int = 125             # C2.20, the last step
const WEEK_DAYS: int = 7         # the weekly test is due every seven game days (Calendar.WEEK_DAYS)
const MAX_RISE: int = 3          # a weekly test moves the learner at most this many steps up ...
const MAX_FALL: int = 2          # ... and at most this many down: one bad week does not undo a term
const MID: int = 10              # the middle step of a band, where a band's result puts the learner
## The old placement labels (scripts/core/placement.gd, cefr_for_rank) and the step each one means.
const LEGACY: Dictionary = {"Pre-A1 (beginner)": 0, "A1 (starting)": 3, "A1": 8, "A2": 31, "B1": 52, "B2": 73}


## The index of a label such as "A1.7" (any case). Old placement labels map to their step (LEGACY). -1 when unknown.
static func index_of(label: String) -> int:
	var s: String = label.strip_edges()
	if s in LEGACY:
		return int(LEGACY[s])
	var up: String = s.to_upper()
	if not ("." in up):
		var band_only: int = _band_number(up)
		if band_only >= 0:
			return band_only * STEPS + MID
		return -1
	var parts: PackedStringArray = up.split(".")
	if len(parts) != 2:
		return -1
	var band: int = _band_number(str(parts[0]))
	if band < 0 or not _digits(str(parts[1])):
		return -1
	var step: int = int(str(parts[1]))
	if step < 0 or step >= STEPS:
		return -1
	return band * STEPS + step


## True when the text is one or more digits, and nothing else.
static func _digits(text: String) -> bool:
	if text == "":
		return false
	for i in range(len(text)):
		if not (text[i] in "0123456789"):
			return false
	return true


## The band number (0 for A1 ... 5 for C2) of a band name, or -1.
static func _band_number(name: String) -> int:
	for i in range(len(BANDS)):
		if str(BANDS[i]) == name:
			return i
	return -1


## The label of an index: 0 is "A1.0", 125 is "C2.20". Indexes outside the ladder are moved to its nearest end.
static func label_of(index: int) -> String:
	var i: int = index
	if i < 0:
		i = 0
	if i > TOP:
		i = TOP
	var band: int = int(float(i) / float(STEPS))
	var step: int = i - band * STEPS
	return str(BANDS[band]) + "." + ("%d" % step)


## The band name of an index ("A1" ... "C2").
static func band_of(index: int) -> String:
	return label_of(index).split(".")[0]


## The Tutor level, 1 to 4, that goes with an index (the talk's word limit, tutor.gd): A1.0-A1.5 is 1, A1.6-A1.20 is 2,
## A2 is 3, and B1 and up is 4.
static func tutor_level(index: int) -> int:
	if index < 0:
		return 1
	if index <= 5:
		return 1
	if index <= 20:
		return 2
	if index <= 41:
		return 3
	return 4


## The ladder step of a conversation line from data/sv/exchanges.json: its "level" label when it has one, else from its
## difficulty (1 is A1.2, 2 is A1.12). A line never sits above the top of the ladder.
static func exchange_index(e: Dictionary) -> int:
	if "level" in e:
		var at: int = index_of(str(e["level"]))
		if at >= 0:
			return at
	if int(e.get("difficulty", 1)) >= 2:
		return 12
	return 2


## Days since the last weekly test that count as overdue: the number of whole weeks the test is late (0 while it is not due).
static func weeks_overdue(day: int, last_test_day: int) -> int:
	var since: int = day - last_test_day
	if since < WEEK_DAYS:
		return 0
	return int(float(since - WEEK_DAYS) / float(WEEK_DAYS)) + 1


## True when the weekly test is due: a week has passed since the last test (or since placement, when there is none).
static func test_due(day: int, last_test_day: int) -> bool:
	return day - last_test_day >= WEEK_DAYS


## The days left until the next weekly test is due (0 when it is due now or overdue).
static func days_until_due(day: int, last_test_day: int) -> int:
	var left: int = WEEK_DAYS - (day - last_test_day)
	if left < 0:
		return 0
	return left


## The new ladder index after a weekly test whose result is the label `result_label` (a band such as "A2", or an old
## placement label). The learner moves towards the result's step, by at most MAX_RISE up or MAX_FALL down. An unknown
## result leaves the level as it is.
static func after_test(current: int, result_label: String) -> int:
	var target: int = index_of(result_label)
	if target < 0:
		return current
	if target > current:
		var up: int = current + MAX_RISE
		if target < up:
			return target
		return up
	if target < current:
		var down: int = current - MAX_FALL
		if target > down:
			return target
		return down
	return current


## What the Progress window says about the weekly test (English, like the other labels).
static func due_text(day: int, last_test_day: int) -> String:
	if test_due(day, last_test_day):
		var weeks: int = weeks_overdue(day, last_test_day)
		if weeks <= 1:
			return "Weekly test due now: visit Karin at the Språkcentrum."
		return "Weekly test overdue by %d week(s): visit Karin at the Språkcentrum." % (weeks - 1)
	return "Next weekly test in %d day(s)." % days_until_due(day, last_test_day)
