#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Plays the conversations in tools/ingame/conversations.json through the real talk engine in Godot.

Godot runs tools/ingame/ingame_talk.gd headless, which calls scripts/core/dialogue.gd itself. The Python mirror
(tools/test_dialogue.py) plays the same talks; every NPC line must match the Godot line exactly, and every reply
must fit the word cap for the learner's level.

Usage:  python3 tools/test_ingame_talk.py       (GODOT env var, or the default path below)
        python3 tools/test_ingame_talk.py -v    (also prints every talk)

Godot runs in a temporary HOME and XDG_DATA_HOME, so the owner's save folder is not touched.
Every talk is also checked for curveball errors (talk_errors): a learner line the engine did not understand, a reply
that answers nothing, the same reply twice in a row, a talk that ends on a line that is not a goodbye, and a goodbye
that does not end the talk, and a reply that says the same sentence twice. A conversation may list lines where one of these is intended in "allow".
Exit code 0 = every talk ran, the mirror agrees and there are no errors, 1 = a line differs, is too long or is an
error, 2 = Godot did not run.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import test_dialogue as t  # the Python mirror, and ctx_for (the game's talk context, as the harness builds it)

VERBOSE = "-v" in sys.argv
GODOT = (os.environ.get("GODOT") or shutil.which("godot") or shutil.which("godot4")
         or os.path.expanduser("~/Downloads/Godot_v4.7.2-stable_linux.x86_64"))
CONVERSATIONS = os.path.join(ROOT, "tools", "ingame", "conversations.json")


def _town_services() -> dict:
    """Building id -> service, as scripts/world/world.gd gives it (TOWN_SERVICE)."""
    src = open(os.path.join(ROOT, "scripts", "world", "world.gd"), encoding="utf-8").read()
    body = re.search(r"const TOWN_SERVICE := \{(.*?)\}", src, re.S).group(1)
    return dict(re.findall(r'"(\w+)": "(\w+)"', body))


WORLD = json.load(open(os.path.join(ROOT, "data", "sv", "world.json"), encoding="utf-8"))
LIFE = json.load(open(os.path.join(ROOT, "data", "sv", "life.json"), encoding="utf-8"))
NPCS = {n["id"]: n for n in WORLD["npcs"]}
TOWN = _town_services()
JOB_PAY = {str(j["service"]): int(j["pay"]) for j in LIFE["jobs"]}


def service_products(service: str) -> list:
    """What a place sells, as Life.products_for_service gives it (the parts the mirror's products() can name)."""
    if service in ("food", "clothes", "furniture", "bike", "pharmacy"):
        return t.products([service])
    if service == "cafe":
        return t.cafe_range()
    if service == "ticket":
        return t.products(["ticket", "food"], True)
    return []


def talk_ctx(conv: dict) -> dict:
    """The talk's context as the game builds it (conversation_panel.gd _talk_ctx). The mirror has hand-made profiles for a
    few NPCs; every other NPC gets the place, stock, mood and pay she has in the town (world.json, world.gd TOWN_SERVICE).
    Before this, those NPCs all got the grocery shop's context, so their talks tested the wrong place (round 33)."""
    more = conv.get("more", {})
    c = t.ctx_for(conv["who"], at_work=conv.get("at_work", True), **more)
    c["haircut_price"] = int(LIFE.get("haircut_price", 550))
    c["weekday"] = 0  # Monday: the game calendar shows "mån 4 maj" (round 36)
    if conv["who"] == "nurse":
        c["name"] = "Elin"  # world.gd names the hospital nurse Elin (round 36); she is not "Nurse"
    if conv["who"] in t.PEOPLE or "service" in more:
        return c
    npc = NPCS.get(conv["who"], {})
    building = str(npc.get("building", ""))
    service = "hospital" if conv["who"] == "nurse" else TOWN.get(building, "")
    c.update({"mood": npc.get("mood", "kind"), "service": service, "place": building,
              "products": service_products(service), "work": "ok" if service in JOB_PAY else "none",
              "pay": JOB_PAY.get(service, 0)})
    c["shop_words"] = t.SHOP_WORDS.get(service, {})
    c["scene"] = t.SCENES.get(service, {})
    return c


def mirror_npc_lines(eng, conv: dict) -> list:
    """The NPC's lines in the Python mirror, up to the talk's end, as the engine gives them."""
    ctx = talk_ctx(conv)
    st = eng["new_state"]()
    lines = [str(eng["opening"](st, ctx)["sv"])]
    for line in conv["lines"]:
        r = eng["turn"](line, st, ctx)
        lines.append(str(r["sv"]))
        if r["close"]:
            break
    return lines


GOODBYE_MARKS = ["hej", "ses", "adjö", "adjo", "ha det", "ha en bra", "tack för", "vi hörs", "går jag"]
# Replies that answer nothing: the talk falls back on them instead of answering what was said
SIDESTEPS = ["Jaså? Berätta mer!", "Mm.",
             "Hmm, det vet jag inte säkert", "Det vet jag inte, tyvärr."]


def talk_errors(conv: dict, turns: list) -> list:
    """The curveball errors in one talk (see the docstring); each is one line naming the talk and the exchange."""
    found = []
    allow = set(conv.get("allow", []))
    prev_npc = None
    last_you = ""
    closed = False
    for x in turns:
        if x["who"] == "you":
            last_you = x["text"]
            continue
        text = x["text"]
        where = "%s «%s» → «%s»" % (conv["id"], last_you, text)
        if not x.get("understood", True) and last_you not in allow:
            found.append("not understood: " + where)
        if last_you not in allow and any(text.startswith(s) for s in SIDESTEPS):
            found.append("answers nothing: " + where)
        if text == prev_npc:
            found.append("said twice in a row: " + where)
        sentences = [w.strip() for w in re.split(r"[.!?]+", text) if w.strip()]
        if len(sentences) != len(set(sentences)):
            found.append("says the same sentence twice: " + where)
        if x.get("close"):
            closed = True
            if not any(m in last_you.lower() for m in GOODBYE_MARKS):
                found.append("talk ended without a goodbye: " + where)
        prev_npc = text
    if not closed and any(m in last_you.lower() for m in GOODBYE_MARKS):
        found.append("goodbye did not end the talk: %s «%s»" % (conv["id"], last_you))
    return found


def main() -> int:
    convs = json.load(open(CONVERSATIONS, encoding="utf-8"))["conversations"]
    eng = t.load_engine()
    t.build_glossary(eng)
    payload = {"conversations": [{"id": c["id"], "ctx": talk_ctx(c), "lines": c["lines"]} for c in convs]}
    tmp = tempfile.mkdtemp(prefix="ingame-talk-")
    home, data = os.path.join(tmp, "home"), os.path.join(tmp, "data")
    os.makedirs(home)
    os.makedirs(data)
    payload_path, out_path = os.path.join(tmp, "payload.json"), os.path.join(tmp, "out.json")
    with open(payload_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False)
    cmd = [GODOT, "--headless", "--path", ROOT, "--script", "res://tools/ingame/ingame_talk.gd", "--", payload_path, out_path]
    try:
        res = subprocess.run(cmd, env=dict(os.environ, HOME=home, XDG_DATA_HOME=data),
                             capture_output=True, text=True, timeout=600)
    except (OSError, subprocess.TimeoutExpired) as e:
        print("Godot did not run: %s" % e)
        return 2
    if res.returncode != 0 or not os.path.exists(out_path):
        print("Godot failed (exit %d)" % res.returncode)
        print(res.stdout[-2000:])
        print(res.stderr[-2000:])
        return 2
    got = json.load(open(out_path, encoding="utf-8"))["conversations"]

    problems = []
    learner_lines = 0
    for conv, g in zip(convs, got):
        turns = g["turns"]
        learner_lines += sum(1 for x in turns if x["who"] == "you")
        godot_lines = [x["text"] for x in turns if x["who"] == "npc"]
        mirror_lines = mirror_npc_lines(eng, conv)
        level = int(talk_ctx(conv).get("tutor", {}).get("level", 2))
        cap = t.TUTOR.word_cap(level)
        if VERBOSE:
            print("== %s (%s, level %d)" % (conv["id"], conv["who"], level))
            for x in turns:
                tag = "  You " if x["who"] == "you" else "  " + conv["who"].title() + " "
                extra = ""
                if x["who"] == "npc" and not x.get("understood", True):
                    extra += "   [not understood]"
                if x["who"] == "npc" and x.get("close"):
                    extra += "   [talk ends]"
                print(tag + x["text"] + extra)
        problems.extend(talk_errors(conv, turns))
        if godot_lines != mirror_lines:
            problems.append("%s: the Godot engine and the Python mirror differ:\n    godot:  %s\n    mirror: %s"
                            % (conv["id"], godot_lines, mirror_lines))
        for line in godot_lines:
            if t.TUTOR.word_count(line) > cap:
                problems.append("%s: %d words, more than %d for level %d: %s"
                                % (conv["id"], t.TUTOR.word_count(line), cap, level, line))
    print("ingame talks: %d conversations, %d learner lines, Godot ran them all" % (len(got), learner_lines))
    for p in problems:
        print("FAIL " + p)
    print("mirror, word caps and curveball errors: %s" % ("OK" if not problems else "%d problem(s)" % len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
