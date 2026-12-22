#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA cycle 9: the session new-word guard, reply success history, and the per-talk budget.
Run from anywhere: python3 tools/test_session_budget.py

Rules under test:
  1. Above 25 known words, a session whose new words are more than 5% of the words heard gets no new words
     (lesson_picker.gd allowed_new_words). The port did not model this rule, so it could not see it.
  2. Success history comes from replies: conversation_panel.gd calls Learner.push_result, so the port must too.
  3. A talk's new-word budget is decided once, when the talk starts (conversation_panel.gd open()). It must not
     move while the talk runs, even though the session counts it is computed from do move during the talk.

Checks 1 and 2 fail on the port as it was before cycle 9. Check 3b fails on it too, because the session counts it
needs did not exist. Check 3a fails if the freeze (learner_port.py talk, ctx["max_new"] = max_new0) is removed.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import lesson_picker_port as lp  # noqa: E402
import learner_port as lr  # noqa: E402

_failures = 0
_checked = 0


def check(label, cond, detail=""):
    global _failures, _checked
    _checked += 1
    if not cond:
        _failures += 1
    print("%s %s%s" % ("ok  " if cond else "FAIL", label, ("  -- " + detail) if (detail and not cond) else ""))


LEX = sorted(json.load(open(os.path.join(ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"],
             key=lambda w: w["rank"])
data = lp.Data(ROOT)


def learner_upto(top):
    base = {"words": {}, "history": [], "skills": {}, "recent_results": [], "friendship": {}}
    L = lr.Learner(base, now=1_000_000.0)
    for w in LEX:
        if w["rank"] <= top:
            L.words[w["id"]] = {"rec": 0.8, "card": None, "seen": 2}
    return L


# --- 1. The session ratio guard -------------------------------------------------------------------------------
L = learner_upto(58)
L.session_tokens, L.session_new = 100, 10          # 10% of the words heard this session were new
check("1a. over the 5% ratio, a 58-known learner gets no new words", L.allowed_new_words() == 0,
      "budget %s" % L.allowed_new_words())

L = learner_upto(58)
L.session_tokens, L.session_new = 100, 4           # 4%: under the guard
check("1b. under the 5% ratio, the budget is kept", L.allowed_new_words() >= 1,
      "budget %s" % L.allowed_new_words())

L = learner_upto(20)
L.session_tokens, L.session_new = 100, 50          # the guard starts at 25 known words, not before
check("1c. a learner under 25 known is not held by the ratio", L.allowed_new_words() >= 1,
      "budget %s" % L.allowed_new_words())

# --- 2. Success history from replies --------------------------------------------------------------------------
L = learner_upto(58)
has_push = hasattr(L, "push_result")
if has_push:
    for _ in range(20):
        L.push_result(True)
check("2a. right replies move the success rate (push_result exists and is fed)",
      has_push and L.success_rate() == 1.0, "success %s" % (L.success_rate() if has_push else "no push_result"))
check("2b. a streak of right replies lifts the 58-known budget to 2",
      has_push and L.allowed_new_words() == 2, "budget %s" % (L.allowed_new_words() if has_push else "n/a"))

# --- 3. The budget is fixed for the talk ----------------------------------------------------------------------
seen = []
orig_pick = lp.pick
L = learner_upto(58)


def spy(data_, cands, ctx):
    seen.append((ctx.get("max_new"), getattr(L, "session_new", 0), getattr(L, "session_tokens", 0)))
    return orig_pick(data_, cands, ctx)


lp.pick = spy
try:
    turns, reason = lr.talk(data, L, "annika")
finally:
    lp.pick = orig_pick

check("3-setup. the spy saw the talk's picks", len(seen) >= 2, "picks %d" % len(seen))
budgets = [m for m, _, _ in seen]
check("3a. the talk's new-word budget is the same at every pick", len(set(budgets)) == 1,
      "budgets seen %s" % budgets)
check("3b. the session counts did move during the talk, so 3a means something",
      len(seen) >= 2 and seen[-1][1] > seen[0][1],
      "session_new went %s -> %s" % (seen[0][1], seen[-1][1]) if seen else "no picks")

print("Checks: %d, failed: %d" % (_checked, _failures))
sys.exit(1 if _failures else 0)
