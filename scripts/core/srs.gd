# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Spaced repetition scheduler (an SM-2 variant tuned for conversation practice).
##
## Evidence it follows:
##  * Spacing: each successful recall pushes the next review further out.
##  * Fast correction: a failed item comes back after 10 minutes.
##  * Sleep consolidation: a newly learned item is reviewed again the same day
##    (about 6 hours later), before the first night's sleep.
## Grades: 1 = forgot, 2 = hard, 3 = good, 4 = easy.
extends RefCounted

const AGAIN := 1
const HARD := 2
const GOOD := 3
const EASY := 4

const DAY := 86400.0
const MIN_EASE := 1.3


static func new_card(now: float) -> Dictionary:
	return {"due": now, "interval": 0.0, "ease": 2.5, "reps": 0, "lapses": 0, "last": 0.0}


static func review(card: Dictionary, grade: int, now: float) -> Dictionary:
	var c := card.duplicate()
	var ease: float = float(c.get("ease", 2.5))
	var interval: float = float(c.get("interval", 0.0))
	var reps: int = int(c.get("reps", 0))
	grade = clampi(grade, AGAIN, EASY)

	if grade == AGAIN:
		c["lapses"] = int(c.get("lapses", 0)) + 1
		reps = 0
		interval = 10.0 / 1440.0
		ease = maxf(MIN_EASE, ease - 0.2)
	else:
		if reps == 0:
			# Same-day consolidation review, or straight to tomorrow if easy.
			interval = 0.25 if grade < EASY else 1.0
		elif reps == 1:
			match grade:
				HARD: interval = 1.0
				GOOD: interval = 2.0
				_: interval = 4.0
		else:
			var factor := ease
			match grade:
				HARD: factor = 1.2
				EASY: factor = ease * 1.3
			interval = maxf(interval + 1.0 / 24.0, interval * factor)
		if grade == HARD:
			ease = maxf(MIN_EASE, ease - 0.15)
		elif grade == EASY:
			ease += 0.15
		reps += 1

	c["interval"] = interval
	c["ease"] = ease
	c["reps"] = reps
	c["last"] = now
	c["due"] = now + interval * DAY
	return c


## Estimated chance (0..1) you still remember the item now. 0.9 at the due time.
static func retrievability(card: Dictionary, now: float) -> float:
	var last: float = float(card.get("last", 0.0))
	var interval: float = float(card.get("interval", 0.0))
	if last <= 0.0 or interval <= 0.0:
		return 0.0
	var elapsed_days := maxf(0.0, (now - last) / DAY)
	return pow(0.9, elapsed_days / interval)


static func is_due(card: Dictionary, now: float) -> bool:
	return float(card.get("due", 0.0)) <= now


## The card stored on a word, or fallback when there is none. A save can hold "card": null, and get("card", default)
## returns that null rather than the default, so the type is checked here.
static func card_of(word: Dictionary, fallback: Dictionary) -> Dictionary:
	var c = word.get("card")
	return c if c is Dictionary else fallback
