#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""QA cycle 10: guards for a word's card, and for the service list's action result.
Run from anywhere: python3 tools/test_card_guards.py

These are source-pattern checks. Godot is not available to run the game here, so the GDScript is read, not executed.
Each check fails on the source as it was before cycle 10 and passes after the fix. The browser build needs a re-export
before any of this is seen running, so the result is "needs re-export, not browser-verified".

Rules under test:
  1. A word's "card" can be JSON null. dict.get("card", default) returns that null, not the default, and a has() check
     passes for a null value. Srs.is_due(null) is a runtime error on every clock tick (learner.gd due_lemmas, called
     from main.gd _refresh_status). A word with no card is not due, as in learner_port.py (due_set: "if w[card] and ...").
  2. My words (progress_window.gd) must treat a word with no card the same way as the Reviews count: not "review due".
  3. service_window.gd _on_row: an action may return null. String(null) is an invalid call that stops the function
     before the list is rebuilt. A null result now shows nothing; any other result is shown as text, as before.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

_failures = 0
_checked = 0


def read(rel):
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()


def check(name, ok, detail=""):
    global _failures, _checked
    _checked += 1
    if not ok:
        _failures += 1
    print("%s %s%s" % ("ok  " if ok else "FAIL", name, ("  (%s)" % detail) if (detail and not ok) else ""))


srs = read("scripts/core/srs.gd")
learner = read("scripts/autoload/learner.gd")
progress = read("scripts/ui/progress_window.gd")
service = read("scripts/ui/service_window.gd")

# --- 1. The card is a Dictionary or it is absent -------------------------------------------------
check("1a. srs.gd defines card_of(word, fallback)",
      re.search(r"static func card_of\(word: Dictionary, fallback: Dictionary\) -> Dictionary:", srs) is not None)
check("1b. card_of returns the card only when it is a Dictionary",
      re.search(r"return c if c is Dictionary else fallback", srs) is not None)

due_fn = re.search(r"func due_lemmas\(\) -> Array:(.*?)\n\n\n", learner, re.S)
due_body = due_fn.group(1) if due_fn else ""
check("1c. due_lemmas does not use the has()-only guard (it passes a null card through)",
      "w.has(\"card\") and Srs.is_due(w.card" not in due_body, "old guard still present")
check("1d. due_lemmas checks that the card is a Dictionary before is_due",
      re.search(r"card is Dictionary and Srs\.is_due\(card, t\)", due_body) is not None)

for rel, src in (("scripts/autoload/learner.gd", learner), ("scripts/ui/progress_window.gd", progress)):
    check("1e. %s has no get(\"card\", default) passed to Srs (null would bypass the default)" % rel,
          re.search(r"get\(\"card\", ", src) is None)
    check("1f. %s has no Srs.is_due(w.card) on an unchecked value" % rel,
          re.search(r"Srs\.is_due\(w\.card", src) is None)

check("1g. learner.gd review writers use card_of (both record_reply and record_review)",
      len(re.findall(r"Srs\.review\(Srs\.card_of\(w, Srs\.new_card\(t\)\), grade, t\)", learner)) == 2)

# --- 2. My words: a word with no card is not "review due" ----------------------------------------
check("2a. progress_window.gd marks a word due only when it has a card",
      re.search(r"var due := w\.get\(\"card\"\) is Dictionary and Srs\.is_due\(card, now\)", progress) is not None)

# --- 3. Service list: a null action result is not a String ----------------------------------------
check("3a. service_window.gd no longer calls String() on an action result",
      re.search(r"String\(action\.call\(\)\)", service) is None)
check("3b. service_window.gd shows nothing for a null result and str() for the rest",
      re.search(r"var text := \"\" if result == null else str\(result\)", service) is not None)

print("Checks: %d, failed: %d" % (_checked, _failures))
sys.exit(1 if _failures else 0)
