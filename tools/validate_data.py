#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks a language pack for mistakes before you run the game.

Usage:  python3 tools/validate_data.py sv

It makes sure that:
  * every word the characters say (and every accepted reply) is in the lexicon,
    so the n+1 system can tell which words are new;
  * every picture referenced exists in assets/pictures;
  * every topic exists in the skill tree and every character exists in world.json.
Exit code 0 = all good, 1 = problems found.
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PUNCT = re.compile(r"[.,!?;:\"«»()\[\]…–—→↓·]")

def normalize(text: str) -> str:
    # Must match scripts/core/text_util.gd normalize()
    t = PUNCT.sub(" ", text.lower())
    return " ".join(t.split())

def main(lang: str) -> int:
    d = os.path.join(ROOT, "data", lang)
    lex = json.load(open(os.path.join(d, "lexicon.json"), encoding="utf-8"))
    ex = json.load(open(os.path.join(d, "exchanges.json"), encoding="utf-8"))
    world = json.load(open(os.path.join(d, "world.json"), encoding="utf-8"))
    tree = json.load(open(os.path.join(ROOT, "data", "skilltree.json"), encoding="utf-8"))

    forms = set(lex["names"])
    for w in lex["words"]:
        for f in w["forms"]:
            forms.add(normalize(f))
    topics = {n["id"] for n in tree["nodes"]}
    npcs = {n["id"] for n in world["npcs"]} | {n["id"] for n in world.get("townsfolk", [])} | {"any"}
    pics = {os.path.splitext(p)[0] for p in os.listdir(os.path.join(ROOT, "assets", "pictures")) if p.endswith(".svg")}
    for w in lex["words"]:
        if w["pic"] and w["pic"] not in pics:
            print(f"lexicon '{w['id']}': picture '{w['pic']}.svg' is missing")

    problems = 0
    ids = set()
    for e in ex["exchanges"]:
        eid = e["id"]
        if eid in ids:
            print(f"{eid}: duplicate id"); problems += 1
        ids.add(eid)
        if e["topic"] not in topics:
            print(f"{eid}: topic '{e['topic']}' not in skilltree.json"); problems += 1
        if e["npc"] not in npcs:
            print(f"{eid}: npc '{e['npc']}' not in world.json"); problems += 1
        for p in e.get("pictures", []) + e.get("followup_pictures", []):
            if p not in pics:
                print(f"{eid}: picture '{p}.svg' missing"); problems += 1
        texts = [e["npc_line"], e["followup"], e["model_reply"]] + e["replies"]
        for t in texts:
            t = t.replace("{npc}", "astrid").replace("{me}", "alex").replace("*", " ")
            for tok in normalize(t).split():
                if tok not in forms and tok != "alex":
                    print(f"{eid}: word '{tok}' (in \"{t}\") is not in the lexicon"); problems += 1
        if not any(normalize(e["model_reply"].replace("{me}", "Alex")) == normalize(r) or "*" in r for r in e["replies"]):
            print(f"{eid}: model_reply is not one of the accepted replies"); problems += 1
    print(f"Checked {len(ex['exchanges'])} exchanges, {len(lex['words'])} words: "
          + ("OK" if problems == 0 else f"{problems} problem(s)"))
    return 0 if problems == 0 else 1

if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "sv"))
