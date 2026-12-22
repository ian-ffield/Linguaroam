#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks that every Swedish word an NPC can say has an English meaning for the hover.

Usage:  python3 tools/check_glosses.py

The NPC's Swedish comes from three places: the answers in data/sv/chat.json (pairs of
Swedish and English), the lines in scripts/core/dialogue.gd (the _say calls) and the scripted
conversations in data/sv/exchanges.json. A word counts as covered when the lexicon has it or
data/sv/glosses.json gives it a meaning. Exit code 0 = all covered, 1 = some word has none.
"""
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def walk_pairs(x, out):
    if isinstance(x, list):
        if len(x) == 2 and all(isinstance(i, str) for i in x):
            out.append(x[0])
        else:
            for i in x:
                walk_pairs(i, out)
    elif isinstance(x, dict):
        for v in x.values():
            walk_pairs(v, out)


def words(text):
    for t in re.sub(r"\{(npc|me|you|town|w)\}", " ", text).split():
        for w in re.findall(r"[a-zA-ZåäöÅÄÖéÉ]+", t):
            yield w.lower()


def main():
    sv_lines = []
    with open(os.path.join(ROOT, "data/sv/chat.json"), encoding="utf-8") as f:
        walk_pairs(json.load(f), sv_lines)
    with open(os.path.join(ROOT, "scripts/core/dialogue.gd"), encoding="utf-8") as f:
        code = f.read()
        sv_lines += re.findall(r'_say\(\w+,\s*"((?:[^"\\]|\\.)*)"', code)
        # The questions, the statement replies and the echo replies are Swedish the NPC says too (0.9.67)
        sv_lines += re.findall(r'_ask\(\w+,\s*\d+,\s*"((?:[^"\\]|\\.)*)"', code)
        sv_lines += re.findall(r'_st\(\s*"((?:[^"\\]|\\.)*)"', code)
        sv_lines += re.findall(r'_echo_say\(\w+,\s*[^,]+,\s*"((?:[^"\\]|\\.)*)"', code)
    with open(os.path.join(ROOT, "data/sv/exchanges.json"), encoding="utf-8") as f:
        for e in json.load(f)["exchanges"]:
            for k in ("npc_line", "followup"):
                if e.get(k):
                    sv_lines.append(e[k])
    with open(os.path.join(ROOT, "data/sv/lexicon.json"), encoding="utf-8") as f:
        lex = json.load(f)
    known = {form.lower() for w in lex["words"] for form in w["forms"]}
    known |= {n.lower() for n in lex.get("names", [])}
    with open(os.path.join(ROOT, "data/sv/glosses.json"), encoding="utf-8") as f:
        glosses = json.load(f)["words"]
    missing = set()
    total = set()
    for line in sv_lines:
        for w in words(line):
            total.add(w)
            if w not in known and w not in glosses:
                missing.add(w)
    print("NPC lines: %d, distinct words: %d, from the lexicon: %d, from glosses.json: %d"
          % (len(sv_lines), len(total), len(total & known), len(total - known)))
    if missing:
        print("NO MEANING for %d words: %s" % (len(missing), " ".join(sorted(missing))))
        return 1
    print("Every NPC word has a meaning: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
