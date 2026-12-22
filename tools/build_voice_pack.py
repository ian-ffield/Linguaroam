#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Pre-renders every fixed line in a language pack with the game's Swedish voices, so they ship
*inside* the game: no download for players, and they work on every platform, including phones.

Ten voices, all Kokoro Swedish models (see tools/kokoro_render.py):
  male:    viktor, bjorn, lars, nils, anton, oskar
  female:  alice, elsa, ebba, stina

Run once (needs internet the first time, to fetch the models):

    python3 tools/build_voice_pack.py sv                       (all ten voices)
    python3 tools/build_voice_pack.py sv --voices alice,viktor (only these voices)

Developer machine only. Needs espeak-ng, onnxruntime and numpy for Viktor, and PyTorch with the
kokoro package for the other nine (see tools/kokoro_render.py). Nothing extra is needed to play the game.

Then open the project in Godot once (or run `godot --headless --import`) so it imports the new audio
files. Godot compresses them on import, so the exported game carries small files.
Output: assets/voice/<lang>/<md5 of the text>__<voice>.wav. These are generated, not stored in git
(see .gitignore). The game picks one voice for each character (see scripts/autoload/voice.gd).
Files are named by the MD5 of the exact sentence, which is how the game finds them.

Re-running keeps the files already rendered, so an interrupted build can be resumed.
"""
import argparse, hashlib, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MALE_VOICES = ["viktor", "bjorn", "lars", "nils", "anton", "oskar"]
FEMALE_VOICES = ["alice", "elsa", "ebba", "stina"]

VIKTOR_CREDIT = (
    "viktor (male): Viktor, Kokoro Swedish model, https://huggingface.co/okasi/kokoro-swedish-viktor-onnx-q8\n"
    "  (from Joakim/kokoro-sv-voices, https://huggingface.co/Joakim/kokoro-sv-voices).\n"
    "  Licence Apache-2.0, inheriting Kokoro-82M (https://huggingface.co/hexgrad/Kokoro-82M).\n"
    "  Trained on speech synthesized with VoxCPM2 (openbmb, Apache-2.0) from a designed voice, not a real person's voice.\n"
    "  Fine-tuned from a model trained on real NST and LibriVox speech.")


def shared_credit(voice_id, speaker, gender):
    return (
        f"{voice_id} ({gender}): speaker {speaker} in the shared Swedish Kokoro model, "
        "https://huggingface.co/Joakim/kokoro-sv-voices.\n"
        "  Licence Apache-2.0, inheriting Kokoro-82M (https://huggingface.co/hexgrad/Kokoro-82M).\n"
        "  The model was fine-tuned on 23 real Swedish speakers from NST (CC0, per the Piper nst model card)\n"
        "  and LibriVox (public domain), per the model card. The card does not list per-speaker licences.")


def collect_lines(lang):
    """Every sentence the game can speak, exactly as the game builds it."""
    d = os.path.join(ROOT, "data", lang)
    ex = json.load(open(os.path.join(d, "exchanges.json"), encoding="utf-8"))["exchanges"]
    world = json.load(open(os.path.join(d, "world.json"), encoding="utf-8"))
    lex = json.load(open(os.path.join(d, "lexicon.json"), encoding="utf-8"))
    names = [n["name"] for n in world["npcs"]] + [n["name"] for n in world.get("townsfolk", [])]
    lines = set()

    def add(t):
        if "{me}" in t or "*" in t:
            return          # contains the player's name: spoken live instead
        if "{npc}" in t:
            for n in names + ["Astrid"]:
                lines.add(t.replace("{npc}", n))
        else:
            lines.add(t)

    for e in ex:
        for t in [e["npc_line"], e["followup"], e["model_reply"]] + e["replies"]:
            add(t)
    for w in lex["words"]:
        add(w["sv"])
    chat_path = os.path.join(d, "chat.json")
    if os.path.exists(chat_path):
        chat = json.load(open(chat_path, encoding="utf-8"))
        for v in list(chat["mood_answers"].values()) + list(chat["generic"].values()):
            add(v[0])
        for prof in chat["profiles"].values():
            for v in prof.values():
                add(v[0])
    add("Hej! Välkommen till Solberga.")
    for g in ["Hej!", "Hej hej!", "God morgon!", "Hej då!", "Nu kommer tåget från Stockholm.", "Tåget till Uppsala går från spår ett."]:
        add(g)
    # Shop shifts (scripts/world/interior.gd, _job) and the worker's fixed replies (scripts/main.gd).
    interior = open(os.path.join(ROOT, "scripts", "world", "interior.gd"), encoding="utf-8").read()
    jobs = re.findall(r'_job\(\s*jobs,\s*"((?:[^"\\]|\\.)*)"', interior)
    for j in jobs:
        add(j)
        add("Nej, inte där. " + j)
    add("Nej, inte där.")
    add("Tack för hjälpen! Bra jobbat!")
    # Lines the talk engine says in its test corpora (tools/harvest_talk_lines.py, 0.9.83)
    talk_path = os.path.join(d, "talk_lines.txt")
    if os.path.exists(talk_path):
        for t in open(talk_path, encoding="utf-8").read().split("\n"):
            add(t)
    return sorted(l.strip() for l in lines if l.strip())


def key(text):
    return hashlib.md5(text.strip().encode("utf-8")).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("lang", nargs="?", default="sv")
    ap.add_argument("--voices", help="comma-separated voice ids to render (default: all ten)")
    a = ap.parse_args()
    if a.lang != "sv":
        sys.exit(f"No voices configured for '{a.lang}'. Add them to this script and to scripts/autoload/voice.gd.")

    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import kokoro_render

    voices = a.voices.split(",") if a.voices else MALE_VOICES + FEMALE_VOICES
    unknown = [v for v in voices if v not in kokoro_render.VOICES]
    if unknown:
        sys.exit(f"Unknown voice(s): {', '.join(unknown)}. Known: {', '.join(kokoro_render.VOICES)}")

    out_dir = os.path.join(ROOT, "assets", "voice", a.lang)
    os.makedirs(out_dir, exist_ok=True)
    lines = collect_lines(a.lang)
    kokoro_render.render_voices(lines, out_dir, key, voices)

    credits = [
        "Voice recordings. Each sentence is one file per voice: <md5 of the sentence>__<voice>.wav.",
        "Every voice is a Kokoro Swedish model, rendered on the developer's machine. Nothing else is needed to play.",
        VIKTOR_CREDIT,
    ]
    for vid in MALE_VOICES[1:]:
        credits.append(shared_credit(vid, kokoro_render.VOICES[vid][1], "male"))
    for vid in FEMALE_VOICES:
        credits.append(shared_credit(vid, kokoro_render.VOICES[vid][1], "female"))
    with open(os.path.join(out_dir, "CREDITS.txt"), "w", encoding="utf-8") as f:
        f.write("\n\n".join(credits) + "\n")
    print(f"Done. Voice files are in {out_dir}. Open the project in Godot once to import them.")


if __name__ == "__main__":
    main()
