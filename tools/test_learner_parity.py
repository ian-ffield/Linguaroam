#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Parity checks: the conversation picker's learner inputs (QA cycle 2).

Usage:  python3 -I tools/test_learner_parity.py     (exit 0 = all good, 1 = a check failed)

Checks
  1. Rules from learner.gd, srs.gd and conversation_panel.gd, with negative cases.
  2. Opening greetings: no greeting after the first line of any talk, for every person in the world.
  3. Live parity: a talk predicted from the learner save copied from the browser
     (tools/fixtures/learner_live.json) equals the talk the game showed (live_talks).

Not run here: Godot. The GDScript is not parsed or run by this file.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lesson_picker_port as lp  # noqa: E402
import learner_port as lr  # noqa: E402

ROOT = lp.ROOT
FAILS = []
COUNT = [0]


def check(name, ok, detail=""):
    COUNT[0] += 1
    if not ok:
        FAILS.append(name)
        print("FAIL", name, detail)


def fresh_learner(extra=None):
    base = {"words": {}, "history": [], "skills": {}, "recent_results": [], "friendship": {}}
    base.update(extra or {})
    return lr.Learner(base, now=1_000_000.0)


data = lp.Data()
world = json.load(open(os.path.join(ROOT, "data", "sv", "world.json"), encoding="utf-8"))
moods = {n["id"]: n.get("mood", "kind") for n in world.get("npcs", []) + world.get("townsfolk", [])}
fixture = json.load(open(os.path.join(HERE, "fixtures", "learner_live.json"), encoding="utf-8"))

# --- 1. Rules -----------------------------------------------------------------------------------
L = fresh_learner({"words": {"a": {"rec": 0.45}, "b": {"rec": 0.5}}})
check("known: rec 0.45 is not known", "a" not in L.knowledge())
check("known: rec 0.5 is known", "b" in L.knowledge())

L = fresh_learner()
L.expose(["x"], ["x"])
check("expose: one new-word presentation leaves the word unknown", "x" not in L.knowledge(),
      str(L.words.get("x")))
L.expose(["x"], ["x"])
check("expose: two new-word presentations make it known", "x" in L.knowledge(), str(L.words.get("x")))

L = fresh_learner({"words": {"k": {"rec": 0.6}}})
L.expose(["k"], [])
check("expose: a known word gains 0.05, not 0.25", abs(L.words["k"]["rec"] - 0.65) < 1e-9, str(L.words["k"]))

L = fresh_learner()
L.expose(["w"], ["w"])
check("due: a new word's card is due straight away", "w" in L.due_set())
L.record_reply(["w"], [], True, "ex1")
check("due: after a correct reply the word is not due", "w" not in L.due_set())
L2 = fresh_learner()
L2.expose(["v"], ["v"])
L2.record_reply(["v"], [], False, "ex1")
check("due: a wrong reply brings the word back in 10 minutes, not at once",
      "v" not in L2.due_set() and abs(L2.words["v"]["card"]["due"] - (L2.now + 600.0)) < 1.0,
      str(L2.words["v"]["card"]))
L2.now += 601.0
check("due: after 10 minutes the wrong-reply word is due", "v" in L2.due_set())

def weak_for(recent):
    return "s" in fresh_learner({"skills": {"s": {"recent": recent, "ok": 0, "err": 0}}}).weak_skills()

check("weak: 2 replies is too few", not weak_for([0, 0]))
check("weak: 3 replies with 1 error (33%) is weak", weak_for([0, 1, 1]))
check("weak: 20 replies with 3 errors (15%) is not weak (needs more than 15%)",
      not weak_for([0, 0, 0] + [1] * 17))
check("weak: 20 replies with 4 errors (20%) is weak", weak_for([0, 0, 0, 0] + [1] * 16))

check("new words: 2 when fewer than 25 known and success 0.6",
      fresh_learner({"recent_results": [1, 0, 1, 0, 1, 1, 1, 1, 1, 1]}).allowed_new_words() == 2)
check("new words: 1 when success is below 0.6",
      fresh_learner({"recent_results": [0, 0, 0, 0, 0, 0, 1, 1, 1, 1]}).allowed_new_words() == 1)
check("new words: no history means success 0.9, so 2",
      fresh_learner().allowed_new_words() == 2)

ex_base = next(e for e in data.exchanges if e["id"] == "open_och_du")
ctx = fresh_learner().context("nils", data)
ctx_recent = dict(ctx, recent=["open_och_du"])
s_free = lp.score(data, ex_base, ctx)["score"]
s_recent = lp.score(data, ex_base, ctx_recent)["score"]
check("recency: a line used last in an earlier talk loses 30 points", abs((s_free - s_recent) - 30.0) < 1e-9,
      "%s vs %s" % (s_free, s_recent))

synth = {"id": "synth_fr", "npc": "any", "topic": "greetings", "npc_line": "Hej!", "model_reply": "Hej!",
         "min_friendship": 6, "difficulty": 1, "skills": []}
check("friendship: a line needing 6 is not eligible at 0",
      lp.score(data, synth, dict(ctx, friendship=0))["eligible"] is False)
check("friendship: the same line is eligible at 6",
      lp.score(data, synth, dict(ctx, friendship=6))["eligible"] is True)
synth_rain = dict(synth, id="synth_rain", weather="rain", min_friendship=0)
check("weather: a rain line is not eligible in the sun", lp.score(data, synth_rain, ctx)["eligible"] is False)
check("weather: a rain line is eligible in rain",
      lp.score(data, synth_rain, dict(ctx, weather="rain"))["eligible"] is True)

L = lr.Learner(fixture["learner"], fixture["now"], fixture["weather"], moods)
turns, why = lr.talk(data, L, "goran")
check("friendship: a grumpy person adds 3 per answered line",
      L.friendship("goran") == 3 * len(turns), "%s after %d lines" % (L.friendship("goran"), len(turns)))
L = lr.Learner(fixture["learner"], fixture["now"], fixture["weather"], moods)
turns, why = lr.talk(data, L, "nils")
check("friendship: an ordinary person adds 6 per answered line",
      L.friendship("nils") == 6 * len(turns), "%s after %d lines" % (L.friendship("nils"), len(turns)))

# --- 2. Opening greetings ---------------------------------------------------------------------
for npc in [n["id"] for n in world["npcs"] + world["townsfolk"]]:
    L = lr.Learner(fixture["learner"], fixture["now"], fixture["weather"], moods)
    turns, why = lr.talk(data, L, npc)
    for i, t in enumerate(turns):
        opener = next(e for e in data.exchanges if e["id"] == t["id"]).get("opener", False)
        check("opener: %s line %d (%s) is not a greeting after the first line" % (npc, i, t["id"]),
              not (opener and i > 0))
    check("talk: %s ends with a reason" % npc, why in ("nothing more to ask", "turn cap"))

# --- 3. Live parity -----------------------------------------------------------------------------
for npc, rec in fixture.get("live_talks", {}).items():
    L = lr.Learner(fixture["learner"], fixture["now"], fixture["weather"], moods)
    replies = {i: text for i, text in enumerate(rec["typed"])}
    turns, why = lr.talk(data, L, npc, replies=replies)
    lines = [t["id"] for t in turns]
    check("live: %s lines match the game (%s)" % (npc, " > ".join(rec["lines"])),
          lines == rec["lines"], "predicted %s" % lines)
    shown = [data_ex["npc_line"] for data_ex in (next(e for e in data.exchanges if e["id"] == i) for i in lines)]
    check("live: %s first lines shown match" % npc, shown == rec["shown"], "predicted %s" % shown)
    check("live: %s ends the talk the same way" % npc, why == rec["end"], why)
    check("live: %s friendship after the talk" % npc,
          L.friendship(npc) == rec["friendship_after"], "predicted %s" % L.friendship(npc))

drift = lp.check_port_drift()
check("drift: the picker mirror still matches lesson_picker.gd and conversation_panel.gd", not drift, str(drift))

print("%d checks, %d failed" % (COUNT[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
