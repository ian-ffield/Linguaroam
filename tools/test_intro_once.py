#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Regression check: a word is new once per talk (QA cycle 7). No Godot needed.

Usage:  python3 tools/test_intro_once.py

Inside one talk a word that was introduced earlier must not be exposed as new again. Otherwise two +0.25 steps can
take it past the known threshold (0.5) inside a single conversation, and XP for the word is paid twice. The panel
(conversation_panel.gd _present) keeps the words it has introduced in _talk_new_ids and exposes only first
introductions; learner_port.talk mirrors that.

Checks:
  1. The GDScript wiring: _talk_new_ids is declared, reset in open(), filled in _present, and used for expose and XP.
  2. The Python mirror, on the real lexicon and exchanges, for fresh and partly known learners: no word is exposed as
     new more than once in a talk.

Honest limit: in QA cycle 7 a search over the current content, for fresh and partly known learners, found no talk in
which a new word repeats. Check 2 therefore guards a future case rather than a defect that players hit today.
The GDScript side is read from source only; Godot is not run here.

Exit code 0 = all good, 1 = a check failed.
"""
import json, os, sys

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
sys.path.insert(0, TOOLS)
import lesson_picker_port as lp  # noqa: E402
import learner_port as lr  # noqa: E402

FAILS = []
COUNT = [0]


def read(*parts: str) -> str:
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as f:
        return f.read()


def check(what: str, ok: bool) -> None:
    COUNT[0] += 1
    if ok:
        print("PASS  " + what)
    else:
        FAILS.append(what)
        print("FAIL  " + what)


def func_body(src: str, name: str) -> str:
    start = src.index("\nfunc " + name + "(") + 1
    nxt = src.find("\nfunc ", start + 1)
    return src[start:] if nxt < 0 else src[start:nxt]


def fresh_learner():
    base = {"words": {}, "history": [], "skills": {}, "recent_results": [], "friendship": {}}
    return lr.Learner(base, now=1_000_000.0)


def talk_new_exposures(data, lex, npc: str, known: int):
    """One talk; returns the new-word lists passed to expose, in order."""
    L = fresh_learner()
    for w in lex[:known]:
        L.words[w["id"]] = {"rec": 0.8, "card": None, "seen": 1}
    calls = []
    orig = L.expose

    def spy(lemmas, new_ids):
        calls.append(list(new_ids))
        return orig(lemmas, new_ids)

    L.expose = spy
    lr.talk(data, L, npc)
    return calls


def main() -> int:
    # 1. GDScript wiring (source only).
    panel = read("scripts", "ui", "conversation_panel.gd")
    check("conversation_panel.gd declares _talk_new_ids", "var _talk_new_ids: Array = []" in panel)
    check("open() resets _talk_new_ids", "_talk_new_ids = []" in func_body(panel, "open"))
    present = func_body(panel, "_present")
    check("_present filters first introductions into first_time",
          "var first_time: Array = new_words.filter(func(id): return not _talk_new_ids.has(id))" in present)
    check("_present exposes only first_time", "Learner.expose(line_lemmas, first_time)" in present)
    check("_present records the introduced words", "_talk_new_ids.append_array(first_time)" in present)
    check("XP for new words counts first_time only",
          'Progress.add_xp("new_word", first_time.size())' in present)

    # 2. Python mirror on the real content.
    data = lp.Data()
    lex = sorted(json.load(open(os.path.join(ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"],
                 key=lambda w: w["rank"])
    bad = []
    for known in (0, 10, 40, 90):
        for npc in sorted(data.npc_ids):
            calls = talk_new_exposures(data, lex, npc, known)
            flat = [w for c in calls for w in c]
            repeats = sorted({w for w in flat if flat.count(w) > 1})
            if repeats:
                bad.append((known, npc, repeats))
    check("no word is exposed as new twice in one talk (fresh and known 10, 40, 90; all NPCs)", not bad)
    for b in bad[:5]:
        print("      " + str(b))

    print()
    print("Checks: %d, failed: %d" % (COUNT[0], len(FAILS)))
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
