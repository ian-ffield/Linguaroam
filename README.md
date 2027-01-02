# LinguaRoam

A free software, offline language-learning game. You move to a small town
abroad and learn the language the way people really do: by talking to the baker,
the grumpy ticket clerk, the neighbour in the garden, and maybe someone special.

**Status: milestone 1, a playable Swedish vertical slice.** It has one town
(Solberga), 11 residents, 72 conversation exchanges and a 287-word starter lexicon. The
whole learning engine is in place: placement test, spaced repetition, n+1
comprehensible input, weak-spot detection, timers, goals, levels, skill tree
and map.

![The town of Solberga at Ultra graphics: the player on the cobbles beside the fountain, with residents around](docs/screenshot-town.png)

Licence: GNU General Public License, version 3 or later (see `LICENSE`). Engine: Godot 4.7 (MIT, compatible with the GPL). The project is tested with 4.7.2; older versions are untested.

---

## Run it on Ubuntu

### 1. Install Godot 4.7 (needed; tested with 4.7.2)

Pick one:

```bash
# Flatpak
flatpak install flathub org.godotengine.Godot
# or download the "Linux x86_64" build from https://godotengine.org/download/linux/
```

### 2. Voices

**Players: nothing to install.** The game ships with natural Swedish voices: ten Swedish voices (six male, four female, all Kokoro Swedish models). Each character keeps the same voice. They work offline on every platform.

**Developers: rebuilding the recordings.** The recordings are generated, so they are not stored in git (see `.gitignore`). To rebuild them:

```bash
python3 tools/build_voice_pack.py sv
```

It needs internet the first time. The voices need `espeak-ng` on your machine (`sudo apt install espeak-ng`). Viktor also needs `onnxruntime` and `numpy` (`python3 -m pip install onnxruntime numpy`). The other nine need PyTorch and the `kokoro` package (`python3 -m pip install torch kokoro misaki transformers loguru huggingface-hub`). The first run downloads about 84 MB for Viktor and about 330 MB for the shared Kokoro model, plus about 0.5 MB per voice. It renders every fixed sentence in the game (864 lines) in each of the ten voices into `assets/voice/sv/`, one file per sentence and voice (`<md5>__<voice>.wav`). That takes several hours. Then open the project in Godot once (or run `godot --headless --import`) so it imports them. Godot compresses them on import, so the exported game carries small files. The script does not use ffmpeg. Sentences that are not built in (typed answers, generated text) use live Piper or the system voice.

**Credits:** Viktor is Apache-2.0, trained on speech synthesized with VoxCPM2 (also Apache-2.0). The other nine voices come from the shared Swedish Kokoro model, Apache-2.0, fine-tuned on real NST (CC0) and LibriVox (public domain) speech. That model card does not list per-speaker licences, so those are still being checked before a release. The credits are in `assets/voice/sv/CREDITS.txt`.

**Live Piper (optional, for text the game makes up on the fly):** in the game, click **Voices** in the shortcut panel (or **View > Install natural voices**). It downloads Piper and a Swedish voice once (about 90 MB) into the app's own folder, and then works offline. It also records its own copy of the fixed sentences, which the built-in voices already cover.

- Each character keeps one of the built-in voices, picked by a hash of their name, so the same person always sounds the same. Text that is not built in is spoken by the male voice raised in pitch (**View > Settings > Female voice pitch**), unless you choose a female Piper voice file under "Female voice file".
- Every character has a slightly different pitch, so they don't all sound the same.
- Piper runs as a separate program, so its licence doesn't affect this app's.

**Fallback system voice** (robotic, but works without a download):

```bash
sudo apt install speech-dispatcher espeak-ng
```

### 3. Speech recognition (optional; you can type your answers instead)

```bash
sudo apt install build-essential cmake git
git clone https://github.com/ggml-org/whisper.cpp ~/whisper.cpp
cd ~/whisper.cpp
cmake -B build && cmake --build build -j --config Release
sh ./models/download-ggml-model.sh base     # "small" is more accurate but slower
```

The app looks for `~/whisper.cpp/build/bin/whisper-cli` and
`~/whisper.cpp/models/ggml-*.bin` automatically. Your microphone recording never
leaves your computer.

### 4. Run

```bash
cd linguaroam
godot --path .          # or: flatpak run org.godotengine.Godot --path .
```

You can also open the folder in the Godot editor and press **F5**. The first launch
takes a moment while Godot imports the pictures and fonts.

### 5. SQLite saves (optional)

By default, progress is saved to a JSON file in the user data folder. To use
SQLite instead, install the **godot-sqlite** add-on (MIT) from the editor's
AssetLib tab. The app detects it automatically.

The JSON save is replaced only when the new one has been written in full, so a full disk or a crash cannot damage it. A
copy from the last time the save was opened is kept beside it (`.json.bak`). When the save cannot be read, the game opens
that copy, says so, and keeps the damaged file as `.json.broken`.

---

## Tests

```bash
python3 tools/validate_data.py sv                         # checks the language pack
python3 tools/test_dialogue.py                            # plays whole conversations against the talk engine (add -v to read them)
python3 tools/check_rooms.py                              # builds every room and checks you can reach each thing and person
python3 tools/test_missions.py                            # checks the daily missions, the streak, the chest and the word of the day
python3 tools/check_glosses.py                           # every word an NPC says has an English meaning for the hover
python3 tools/check_names.py                              # no capitalised name is used without being declared
python3 tools/test_geometry.py                            # builds houses and people with the game's own code and checks every triangle (also runs test_body.py)
python3 tools/test_streets.py                             # checks the street grid, the stops, the shelters and the poles
python3 tools/preview/preview_city.py out 2               # draws a city street to out/ (detail 0 Low, 1 Medium, 2 High)
python3 tools/preview/preview_character.py out            # draws a line-up of people and their faces
python3 tools/preview/preview_town.py out                 # draws old-town houses
godot --headless --path . --import                        # first time only
godot --headless --path . --script res://tests/run_tests.gd
```

To run every automated check, those tests included (about a minute):

```bash
GODOT=/path/to/godot python3 -B tools/run_all_checks.py
```

Each check gets a temporary home folder, so your own save is not touched. `test_geometry.py` and `test_body.py` need
numpy. Without numpy or Godot the checks that need them are skipped, and the output names them.

The tests cover text matching, the spaced-repetition scheduler, the answer
checker (spelling, en/ett, word order, missing words), the n+1 picker and the
adaptive placement test.

> These scripts were written without access to a Godot binary, so the first run
> may show a few small script errors. Open **View > Console** (or look at the
> terminal), copy what it says, and they can be fixed quickly.

---

## How the evidence maps to features

| Research finding | Where it lives in the app |
|---|---|
| Spaced repetition | `scripts/core/srs.gd`. Due words are worked into conversations, plus **Learn > Review due words** |
| Sleep consolidation | New words get a same-day review; **Learn > Before-bed review** |
| Output before input | You answer first, then get the correction (`conversation_panel.gd`) |
| Immediate, gentle correction | `answer_checker.gd` gives specific, non-judgmental feedback right away |
| Comprehensible input (≈95%) / n+1 | `lesson_picker.gd`: 0–2 new words per line within a 5% session budget, and new words must have a picture or clear context |
| Sentence-level learning | Every word is learned and reviewed inside real sentences from town |
| Interleaving | Picker mixes topics, skills and reviews instead of blocking them |
| Problem areas | Per-skill error tracking. Weak skills get chosen more (**Progress > Weak spots**) |
| Shadowing | **Repeat after me** in every conversation; weekly shadowing goal |
| Consistency > intensity | Daily-minutes goal, 6-of-7-days goal, idle-aware timer, no streak punishment |
| Native-speaker conversation | Optional weekly honour-system goal with an XP bonus (never blocks progress) |
| Low stress | Mistakes still earn XP, no timers in tests, "I don't know" is always allowed |
| Receptive vs productive | Each word tracks "understand" and "say" separately (**Progress > My words**) |
| FSI hours | Status bar and **Goals & timers** compare your total time with FSI estimates |

## Project layout

```
data/            languages.json (FSI table), skilltree.json, sv/ (lexicon, conversations, town)
scripts/core/    pure learning logic (unit-tested)
scripts/autoload/ settings, saves, content, learner model, timers, XP, voice
scripts/world/   procedural town, cute characters, player
scripts/ui/      classic UI: menus, windows, conversation panel
assets/          fonts (GNU FreeFont, GPL with the font exception), pictures (SVG, made for this project)
tests/           headless tests        tools/  data validator
```

## Timer accuracy

The learning timer only counts time in a conversation, review, placement/level test
or shadowing. It also requires the window to be focused and some activity in the
last 60 seconds: typing, clicking, speaking, or a character talking. The status bar
says why it is paused ("not in a lesson", "idle", "break", "window not in focus").

## Music

Each area has its own loop in `assets/music/`, composed and synthesised in code by
`tools/compose_music.py`. No samples and no third-party material; released as CC0.

From 0.9.25 the style is progressive funk and jazz fusion: electric piano, clavinet, a
synth bass, horn stabs and drums, with a bowed-string lead after the nyckelharpa and the
fiddle. The Swedish flavour is in the modes (Dorian with a raised fourth), the dances (the
polska in three, the hambo in two), a 7/8 bridge in the dance pavilion, and a hardanger-style
drone in the harbour. Each loop is 65 to 107 seconds long and has sections (intro, verse,
bridge, a bridge in another metre, breakdown, outro) that bring instruments in and out.

Re-run `python3 tools/compose_music.py` to render them all, or give one name (`torget`).
It needs numpy, scipy and ffmpeg with Vorbis (a developer tool; players need nothing installed). The tracks are set in the `TRACKS` table at
the end of the file (tempo, key, scale, the chords of each section, and which instruments play).
Tracks crossfade as you walk between areas, and the music dips while someone speaks.

**Not heard yet.** The tracks were generated and measured (levels, loop joins, spectra and
how each section's energy changes), but nobody has listened to them. Tune by ear with `TRACKS`.

## Running in a virtual machine / slow graphics

Most VMs have no real graphics card, so Godot draws 3D on the CPU ("llvmpipe",
"SVGA3D" or "virgl" in the console). That's what makes it slow. In order of impact:

1. **virt-manager (QEMU/KVM):** shut the VM down, then in its details:
   - *Video*: Model **Virtio**, tick **3D acceleration**.
   - *Display Spice*: Listen type **None**, tick **OpenGL** (pick your host GPU).
   - *CPU*: tick "Copy host CPU configuration" (host-passthrough) and give it 4+ cores.
   Boot, then check with `glxinfo -B | grep renderer` (from `mesa-utils`): it should say
   **virgl**, not llvmpipe. Then use the fast renderer (below): virgl accelerates OpenGL;
   Vulkan in the guest usually stays on the CPU.
   VirtualBox: VMSVGA + Enable 3D Acceleration. VMware: "Accelerate 3D graphics".
2. In the game: **View > Fast renderer on/off (restart)**, or start with `./run_fast.sh`
   (OpenGL / Compatibility renderer).
3. Run the game on its own, not from inside the open editor (the editor also draws).
4. View > Settings > Graphics: Low. View > Show frames per second shows the result.

The game detects a virtual graphics device on first launch, sets Low quality, and
says so in the console.

## The city, buildings and speed (0.9)

- **The city** surrounds the old town: a grid of streets, house blocks with
  plastered facades in cream, ochre, sand and brick, slate roofs and rows of tall
  windows, parks with trees, and a tram line along the avenue. The layout is inspired by
  Gothenburg; it is not a map of the real city.
- **Going inside:** walk up to a door and press **F** (F again to go out). Shops,
  cafés, classrooms and flats have their own rooms. Some people work inside (Astrid
  at Konditori Kanel, Eva at SFI) and come in with you.
- **Jumping:** **Space**.
- **Speaking in one message:** you can write a question or an introduction next to
  your answer, e.g. «Jag heter Ian. Hur mår du idag?». The person answers it, and the
  rest of your message is checked as the lesson answer.
- **Speed:** the city is built in chunks as you walk, a few milliseconds per frame,
  so the game starts quickly. Each chunk is merged into a few meshes, and rooms are built
  only when you enter. On **Low** quality (also set automatically in virtual machines)
  there are no shadows or outlines, the picture is smaller, the view is shorter, fewer
  city chunks are loaded, people far away stop being updated, and there are fewer birds.

## Start-up fix (0.9.24)

0.9.23 did not start in Godot. Two things stopped it, and both are fixed:

- **`progress.gd` used `TextUtil` without declaring it** (a missing `const`). It is a Godot parse error, so the progress autoload never loaded. The daily-missions code from 0.9.22 uses it; the mistake was in that code.
- **Fonts failed to load** with "No loader found". Godot imports a font file before it can load it, and the zips leave out the `.godot` folder that holds the imports. All font loads now go through `scripts/core/fonts.gd`, which reads the `.ttf` file directly if the import is missing. The project-wide font setting that loaded first at start-up was removed; the theme sets the font itself.

`tools/check_names.py` is new. It finds any capitalised name a script uses without declaring it, which is the class of error above. Run it before each build.

**Not verified in Godot:** that the game starts; that `FileAccess` and `FontFile.data` load the fonts when the import is missing (this is what the fallback relies on; if it does not, the game falls back to Godot's built-in font, which is a visual change only).

## Hover meanings, sleeping, a home toilet and new music (0.9.25)

- **Hover any word an NPC says.** Point at a Swedish word in the talk and its English meaning
  appears as a tooltip. The meaning comes from the lexicon first, then from `data/sv/glosses.json`
  (149 words that NPCs say but the lexicon does not list). `Content.gloss_of` does the lookup and
  `conversation_panel.gd` `_speech` wraps each word in a `[hint]` tag. New words are still red.
  `tools/check_glosses.py` fails if any NPC word has no meaning (currently 486 words, all covered).
- **Sleeping and the bench press lie along the bed.** The bed and the gym bench now carry a
  `head` direction (`interior.gd`), and `main.gd` `_show_pose` uses it. Before, the sleeper's
  body was set from where you stood, so it lay across the bed.
- **A toilet in your home.** A toilet in the front right corner of the flat, with a thing to use
  (E or click). It resets the toilet bar like a public toilet. `tools/check_rooms.py` confirms
  you can reach it.
- **New music.** See the Music section above. The composer is new (`tools/compose_music.py`).
- **Checks run:** `check_glosses.py`, `check_rooms.py` (16 rooms), `test_geometry.py` (79),
  `test_missions.py` (66), `validate_data.py`, `test_dialogue.py` (29), `check_names.py`,
  `mirror_crossings.py` (41) and `sim_visits.py`.
- **Not verified in Godot:** the hover tooltips (the `[hint]` tag), the sleeping and bench poses,
  the home toilet's use, and every new track as it sounds in the game. The music's loop joins were
  measured in Python, not heard.

## Look and speed (0.9.23)

The houses, the roofs, the people and their faces are new, and the four graphics levels now
differ in what they build and draw, not only in a few switches. **None of it has been run in
Godot.** The shapes were checked with a small renderer of my own (`tools/preview/`), which runs
the game's mesh code in Python; the shaders and the post-processing could not be checked at all.

**What you see**

- **City houses** (`scripts/world/facade.gd`): real roofs (pitched tiles or slate, mansards in
  sheet metal with a dormer over each bay, flat roofs with a parapet), chimneys, gutters, a
  cornice, windows with frames, glazing bars and sills, shutters or hoods on some houses, iron
  balconies with a balcony door, flower boxes, wide shop windows you can see into with goods on
  the shelves, panelled doors in six colours with a frame and a step, striped sloping awnings,
  planters by shop doors, a stone course at the foot of the wall, a downpipe, and a side wall with
  windows where a house stands on a corner (it was blank).
- **Painted shading:** walls darken under the eaves and the pavement darkens along the foot of
  each wall. It is part of the mesh colours, so it costs nothing and shows on Low too.
- **Windows at night:** the city's window glass is its own material. Each pane is darker at the
  bottom and paler at the top, like sky in glass, and as night falls the windows light up one by
  one (`materials.gd`, `WINDOW_SHADER`).
- **Old-town houses** (`scripts/world/cottage.gd`): tiled roofs with eaves, white barge boards
  and gable walls with an attic window, windows on every side (the sides and backs were blank),
  panelled doors, a stone foot, and a white board between the floors of a tall house.
- **People** (`scripts/world/body_plan.gd`): about 6.3 heads tall, where they were about 4.6.
  Legs are nearly half the height. A torso with shoulders, chest, waist and hips; feminine and
  masculine figures differ; arms hang close to the body and have hands with a thumb; shoes have
  soles; shirts have a collar and trousers a belt.
- **Faces:** one smooth head with no seam at the jaw, almond eyes with an iris, a pupil, a
  highlight and a lash line, brows and a mouth that follow the mood, a small nose, lips in the
  skin's own colour turned rosier.
- **Hair** in sculpted masses: a cap that sits lower at the back, height on the crown, a swept
  fringe, then short, long, ponytail, bun or curly.
- **Trees and hedges:** crowns are lumpy, lighter on top and darker underneath, with patches of
  light and dark green, and they move in the wind in the shader. City trees have three balls of
  leaves from Medium up, each tree its own green.
- **Rain:** from Medium up, streets and roofs turn darker and glossy as it rains.

**The four levels** (View > Settings)

| | Low | Medium | High | Ultra |
|---|---|---|---|---|
| 3D picture | 60% size, FXAA | full, MSAA 2x | full, MSAA 4x | full, MSAA 8x |
| Shader | plain colour, one light step | grain, outlines | as Medium | as Medium |
| Sun shadows | none | 45 m, 2 steps | 90 m, 4 steps, soft | 140 m, 4 steps, softer with distance |
| Ambient occlusion | none | on | high quality | highest |
| Bounced light, reflections, glow, haze | none | none | on | on, with bloom |
| Light between houses (SDFGI), sunlit haze, far blur | none | none | none | on |
| Houses | simple | frames, sills, bars | full detail | full detail |
| People in the city | 60 | 130 | 130 | 130 |
| View distance | 220 m | 440 m | 460 m | 520 m |

- **3D picture size** is a new setting (40% to 100%, or automatic). The menus and text stay sharp
  at any size. On a computer that draws 3D on its processor, the first start now picks Low and 50%.
- **Changing the level** rebuilds the city in a few seconds and swaps the shader and the outlines
  at once. People already on screen keep their meshes until the game is started again.

**Speed**

- **People were about 30 000 vertices each** (every triangle had its own three points). They are
  now about 6 900 from Medium up and about 3 500 on Low (`human_mesh.gd`, `_grid`). With 130 people
  in the city that was the largest cost in the scene.
- **Low** has a shader with no grain texture (three texture reads per pixel are gone), no outlines,
  half the people and vehicles, and simple houses.
- **The city builds house by house** (it built block by block), so walking into a new part no
  longer stops the picture for a moment (`city.gd`, `_step_job`).
- **Only the chunks next to you are built in detail.** Chunks further away are built simple and
  rebuilt finer when you come near.
- **Town trees** were five separate balls each. All crowns in town are now one mesh.

**Tests** (`python3 tools/test_geometry.py`, 79 checks)

- Every triangle of 180 houses, 32 old-town houses and 105 people (at both levels of detail) faces the way its normal says.
  Godot draws only the front of a triangle, so one wound the wrong way is a hole in a wall.
- No two faces of different colours lie on top of each other in one plane (they would flicker).
  This found four real cases, which are fixed.
- Houses stay inside their lots; people stand on the ground, are 1.74 to 1.86 m tall, and face
  parts sit on the face.

**Not verified in Godot**

- Whether every script loads. The new mesh code runs in Python, which proves its arithmetic, not
  its GDScript.
- The shaders: the Low shader, the window shader and the tree shader have not been compiled.
- Every lighting and post-processing setting on High and Ultra. They are set by name, so a name
  this version of Godot lacks is skipped, not an error, but how they look is unknown.
- Frame rates. The vertex counts are measured; the speed on your computer is not.

**Not done**

- This is not The Sims 4. The shapes are still built from code, with no sculpted models or
  painted textures, so surfaces are flat colour with grain.
- The square, the station, the harbour, the vehicles and the rooms inside buildings are unchanged.
- People do not change when the graphics level changes until the game is restarted.

## Every day (0.9.22)

The game now has a reason to open it tomorrow as well as today.

- **Today's missions** (Goals & missions, G): three each day. The first is always the word of the
  day. The other two come from a list of eleven (say five things out loud, get ten answers right,
  review eight words, practise fifteen minutes, talk to three people, ride a bus, tram or metro, buy
  something, work a shift, look after yourself at a fountain or toilet, pick from the garden, eat from
  the fridge). Each one done gives 20 XP, with a notice and a sound. The pool comes round in turn, so
  the same set does not repeat for days (`scripts/core/missions.gd`, `POOL`, `picks`).
- **The word of the day:** a common Swedish word you do not know yet, shown with its English meaning.
  Use it in a reply in a conversation (typed or spoken) to finish that mission. It is the same all day
  and changes at midnight.
- **The daily chest:** finish all three missions to open it. It gives XP and kronor, more the longer
  your streak, plus a little extra that changes from day to day.
- **Streak:** the number of days in a row on which you met your daily goal (Settings, default 20
  minutes). It shows in the status bar. Freezes: one is earned every seven days in a row (two at most),
  and a freeze saves one missed day. There is no kronor penalty for a broken streak; the best streak is
  kept. Streaks of 3, 7, 14, 30, 60 and 100 days bring XP and a message.
- **Word milestones:** when you know 25, 50, 100 and so on words, you get a notice and XP.
- **A new day:** a morning message in Messages lists the day's missions, and a notice shows when the
  game opens on a new day.
- **Notices queue:** several rewards at once each get their own toast and sound, one after another.
- **Tests:** `tools/test_missions.py` runs the rules (the calendar, the picks, the streak and freeze,
  the chest, the milestones and the word of the day) and checks that every mission has a hook in the game.
- **Not verified in Godot.** The panel in Goals & missions, the status bar label, the notice queue, the
  word-of-the-day matching and the morning message have not been run. Python checks do not show that the
  scripts load.

## Fixes and survival (0.9.21)

- **Community garden food:** each plot in the garden has a crate ("Skörda · pick"). Picking gives
  two or three vegetables (carrots, potatoes or strawberries), which go into your fridge at home.
  A plot grows back after 240 seconds (`life.json`, `garden_cooldown_seconds`; `life.gd`, `harvest`).
- **Linnea's promise:** the woman by the garden now gives the food she offers. Answer her correctly
  in the lesson and the vegetables go into your fridge, once every 600 seconds
  (`exchanges.json`, `gives`; `conversation_panel.gd`, `_gift_notes`). If the answer is wrong, nothing is given.
- **Job pay:** every local job pays three times what it did (`life.json`).
- **Drinking fountains:** fountains stand on the pavements and in the square. Press E at one to
  drink; it restores 35 thirst (`world.gd`, `_build_street_things`).
- **Public toilets (WC):** blue cabins on the pavements. Press E to use one and the toilet bar fills
  again. The toilet bar drains faster than the others.
- **Hospital (Sjukhuset):** a new building on grid block (0, 1), with its door at (25, 59.5). If hunger or thirst
  stays at zero for 90 seconds, an ambulance takes you to its door. It feeds and waters you
  (`city.gd`, `_hospital`; `main.gd`, `_on_emergency`).
- **Accidents:** if the toilet bar stays at zero for 45 seconds, you wet or soil your pants. The
  toilet bar is reset to full. There is no kronor cost.
- **Sleeping on the street:** if energy stays at zero for 60 seconds on the street, you lie down
  where you stand and wait 10 seconds before waking with 25 energy (`main.gd`, `_start_passout`).
- **Warnings:** the game warns once when hunger, thirst, toilet or energy gets low.
- **Known gaps:** the hospital has no inside (the ambulance drops you at the door). Treatment is
  free. Accidents and sleeping on the street cost time, not money. The home has no toilet of its
  own; you use the public WC.
- **Not verified in Godot.** The hospital placement, the pavement fountains and toilets (their
  height is assumed to be 0.15 m above the pavement), the garden crates and the sleep pose have not
  been run. Python checks do not show that the scripts load.

## Look (0.9.20)

Your 0.9.19 screenshots were taken on **Low**. On a software graphics device the game starts
on Low and saves that choice, so the shadows, ambient occlusion, outlines and multisampling from
0.9.17 and 0.9.18 were all switched off. Change it in View > Settings (Medium or High) to see them.

- **Edges on Low:** fast anti-aliasing (FXAA) on Low, where there is no multisampling. The edges
  of buildings and characters were stair-stepping before (`world.gd`, `apply_quality`).
- **Contact shadows:** each character has a soft dark patch under its feet, so it stands on the
  ground rather than floating. It works at every quality level and follows the body when a
  character lies down or sits (`cute_character.gd`, `BLOB_SHADER`).
- **Round build:** the extra ellipsoid on the "round" build sat in front of the torso like a ball
  (the belly in the High-quality screenshot). It is smaller and set inside the torso's outline.
- **Warm light:** the shaded side of every toon surface now gets warm bounce light, not cool grey
  fill. The sun is a little stronger than the sky light, so the sunlit and shaded sides separate
  more (`materials.gd`, `TOON_SHADER`; `world.gd`, sun and ambient energy).
- **Colour:** saturation is back to 100% (it was 92%, which washed out the paint), with a little
  more contrast and brightness.
- **Texture:** the grain on walls, roads and kerbs is stronger (14%, was 10%) and the lawn has
  deeper greens with more patches of light and dark (`materials.gd`, `_set_grain`, `grass`).
- **Not done:** buildings are still boxes and the characters are still built from shapes. The
  Sims 4 look needs sculpted models and painted textures, which code alone does not produce.
- **Not verified in Godot.** The shaders, the contact shadows and the lighting levels have not
  been run. If the scene looks too dark, lower `ambient_light_energy` in `world.gd`; if it looks
  too bright, lower `sun.light_energy`.

## Fix (0.9.19)

- **Start-up error.** Godot 4.7 stopped at start-up on 0.9.18. In the character code, the eye loop declared a
  variable with `:=` from a value Godot could not type (the loop variable of `for side in [-1, 1]`). The
  character then failed to load, and so did the NPCs, the pedestrians and the town. The type is now written
  out (`cute_character.gd`, the eyes). Nothing else in the 0.9.18 log was a separate fault.
- **Checked, not played.** The validators, dialogue, rooms, lint (12 known false positives), scopes, the crossing
  mirror and the visit simulation pass. The lint did not catch this error, so the 0.9.18 "checked" note was wrong
  for the characters: the game has to be started to know that the scripts load.

## Look (0.9.18)

- **Characters rebuilt.** The proportions are closer to a life sim: a head about a fifth of the height
  (it was half), longer legs and arms, a narrower waist, and limbs that taper. The hips, shoulders and head
  sit at fixed heights, and seated poses keep the old seat height, so benches, chairs and beds still line up.
- **Faces.** Eyes have a white, an iris, a pupil and two highlights, under a lid line. There are brows, a nose,
  ears, lips and a little blush. Brows and mouth change with the mood.
- **Hair with volume.** A cap follows the skull, with a fringe. Long, ponytail, bun and curly styles are built
  from smooth shapes.
- **Clothes.** Short sleeves over bare forearms, a shaped skirt for dresses, and rounded shoes.
- **Walking.** The legs now swing against the arms and the knees fold as each leg comes forward. Before, only
  the feet slid.
- **Texture.** A fine grain is blended into the toon shader. Characters take it from their own surface, so it
  moves with them. Scenery takes it from the world, so walls and roads match across the city.
- **Outlines.** Thinner, so the characters look softer.
- **Water.** Ripples tilt the surface normal, so the sun catches them, the sky shows more at a glancing angle,
  and small glints show. The water is a little less see-through.
- **Trees.** Birches have a fuller, uneven crown. Pines have four tiers, each a little different.
- **Lighting.** Ambient occlusion (soft darkening in corners and under eaves) is on from Medium, not only High.
  Sun and sky colours are unchanged from 0.9.17.
- **Not done.** The city's buildings are still boxes, and no art-tool models were made. Hair and clothes are
  built from shapes, not sculpted.
- **Checked, not played.** Godot was not available. The validators, dialogue, room checks, lint (only the 12
  known false positives), scopes, the crossing mirror (41 pass) and the visit simulation pass. The shaders, the
  new shapes and the walking animation have not been compiled or looked at in the game. Send a screenshot of a
  character and of a street, and the next pass can aim at what you see.

## Look (0.9.17)

- **Softer shading.** The toon shader no longer has a hard light-and-shade band. Light wraps gradually
  onto the shaded side, which keeps a little cool fill light, so shapes read as soft and rounded.
- **Thinner outlines.** Characters have about half the outline thickness, in a warm brown instead of
  near-black, so faces and clothes look less like cut-out plastic.
- **Warmer light and sky.** The sun is a warmer white with softer shadows. The sky is a softer blue with a
  pale horizon, and the fog matches it.
- **Less saturated.** The picture was pushed to 115% saturation, which made colours toy-bright. It is now
  92%, with a little more contrast and much less glow.
- **Not done.** This is a first pass on light, shading and colour only. Characters are still built from
  spheres and capsules, and the city is still boxes. A Sims-like look needs sculpted, textured models, detailed
  faces and hair, and that is art work that needs iterating against screenshots. Send a screenshot of a
  street and one of a character, and the next pass can aim at what you see.
- **Checked, not played.** Godot was not available. The validators, dialogue, room checks, lint (only the
  12 known false positives), scopes and both Python models pass. The shader has not been compiled.

## Polish (0.9.16)

- **Tunnelbana.** Three lines (red, green and blue) call at seven stations, as on Stockholm's network. Each
  station has a glass pavilion with a blue T on a pole, and a step-free lift. Inside is a concourse with a
  ticket machine, three kiosks and a lift, then a glass barrier with a gap, and a platform behind a glass
  screen. Press E at the train to choose a station on your line. It costs the same as a bus or a tram.
- **Signals in the Swedish order.** Green for 12 seconds, amber for 2, red for 16, then red with amber for 2
  before green, the way it is done in Sweden. Traffic along z runs half a cycle after traffic along x.
- **Ticking at the walk lights.** When a walk light is on for you within about 36 metres, a short tick
  sounds every half second, from the crossing, for people who cannot see the light.
- **Bus and tram announcements.** On board, the voice says the next stop ("Nästa, Kallparken."), then the
  stop name as the vehicle arrives. It says each stop only once and never talks over itself.
- **Children sound like children.** Children speak with a higher voice.
- **Parks are all different.** Six layouts (a pond, a ring path, a diagonal path, a formal garden, a grove
  and a playground park) and three playground kinds (classic, climbing frame and roundabout). Benches face
  the path they sit beside.
- **Statues.** Five statues stand on plinths in the parks, each with a brass plaque: a girl with a book, a
  horse, a bird on a column, a vase and a poet.
- **Feels like Sweden.** Some facades are Falu red, about 40 per cent of the trees are birches, and some
  poles fly the blue and yellow flag.
- **Checked, not played.** Godot was not available for this round. The signal timing and crossings were
  checked with the Python model (41 of 41 checks pass), the validators, dialogue and room checks pass, lint
  shows only the 12 known false positives, scopes show none, and the visit simulation shows no failures.
  Please run it in Godot and say what you see, especially the tunnelbana, the bench facing, the statues and
  the child voices.
- **Still open.** The bridges that do not reach the road need the exact spot before they can be fixed; the
  north overpass at z = -50 is the likely one. Trams keep their own timetable and do not wait for the lights;
  buses and trams do not stop for people on the zebras. Streets are still flat, and the alleys are unused.
  The train arrives instantly, with no tunnel ride, and each platform has one colour.

## Polish (0.9.15)

- **Traffic lights and signal posts.** Each junction where people may cross has four corner poles: a
  traffic light facing each street and a walk light facing each crossing. The lights run on a 32-second
  cycle, and neighbouring junctions take turns. A car stops for amber or red and queues behind a stopped
  car. People cross only on red, and only when enough red is left to finish.
- **Stairs up to some doors.** About a third of the wider houses and shops have four stone steps up to
  the door, and you can walk up them.
- **You can see into the shops.** The ground-floor windows are open: you see the floor, the back wall,
  and a counter or a sofa inside. You still go in through the door; nobody walks into the room.
- **Passers-by go in.** Now and then someone walking past a door on their side of the street goes in,
  stays out of sight for a few seconds, and comes back out. A person inside cannot be talked to.
- **People sit on park benches.** Now and then a passer-by walks onto a park lawn, sits on a free bench
  for a while, and walks back to the pavement.
- **Playgrounds.** Some parks have a sandpit, a swing set and a slide with a platform. Ten children,
  at about 62 per cent of an adult's height, run about in the playgrounds that are near you.
- **Alleys.** Some gaps between houses are lanes, with one to three bicycles parked at the back and a
  wheelie bin by the street. Nobody walks in them.
- **Grass mounds.** About half the parks have a gentle mound in one corner that you can walk up. Streets
  are still flat: rising and falling streets need the road-building code redone, which is a bigger job.
- **Checked, not played.** Godot was not available for this round. The traffic lights and crossings were
  checked with a Python model of the rules, the visits, benches and playgrounds with a second model, and
  the project's validators, dialogue and room checks and lint all pass. Please run it in Godot and say what
  you see, especially the shop windows, the stairs and the mounds.
- Still open: trams keep their own timetable and do not wait for the lights; buses and trams do not stop
  for people on the zebras.

## Polish (0.9.14)

- **Bridges over the river.** The river deck was missing where a street runs through the old town's
  band (the old town's cut stopped the street at the river). The street now runs over the river, so
  the deck, its ramps and the lamps are built. The piers always stood, so the bridge looked unfinished.
- **No falling through the map.** The river bed has a collider now, so falling in lands on the bed.
  If you still drop out of the world, you are put back on the last firm ground you stood on.
- **Q auto-runs.** Press Q and you run forward by yourself; press S or Q to stop. Turning with A and D
  still works while auto-running. Talking also stops it.
- **Full map and waypoints.** Click the small map to open the full map. Left click on it sets a
  waypoint (a magenta pin; beyond the map's edge it sits on the edge). Right click clears it. The
  status bar shows how many metres away the waypoint is.
- **People face the way they walk.** Passers-by were turned 90 degrees, so they walked sideways.
- Not done yet: slight height changes in the ground and streets; the bridges have only been
  checked by reading the code and running the project's Python checks, not in Godot.

## Polish (0.9.13)

- **Clock.** The status bar shows the time in town, next to Reviews due. A day in town takes
  about 24 minutes.
- **Always run.** Press **Q** to keep running without holding Shift; press Q again to walk.
  Holding Shift still runs. The status bar says "Running (Q)" while it is on.
- **Rain fades in and out.** The rain sound follows how hard it is raining, so a drizzle is quiet
  and a downpour is loud. It no longer starts all at once.
- **Snow.** Snow can follow cloudy weather. Flakes drift down around you and the air gets a little
  hazier. The talk in town treats snow as cloudy.
- **Gothenburg trams.** The trams have the blue lower body of Göteborgs Spårvägar's blue-and-white
  livery, a stripe in the line's colour, a dark articulation joint, sloping windscreens, a pantograph,
  and the operator's name on each side.
- **Shop signs.** Each shop has one of four styles of sign: a flat board above the door, a board
  hanging out from the wall on a bracket, gold lettering on a dark fascia, or the name on the valance
  of the awning. Shops use one of three typefaces (serif bold, serif italic, or monospaced).
- **Runners and dog walkers.** About one passer-by in eight is out for a jog, and about one in
  twelve walks a dog on a lead. There are more people on the pavements too (130, up from 80).
- Not done yet, and still to come: the bridges behind the ferry terminal (they need a screenshot
  or a location to find them); alleys between big buildings with bikes and walkers; stair sets;
  see-through windows; benches with people sitting on them; playgrounds with children; traffic
  signal posts that change colour; and people going in and out of shops.
- Known limits: this version has not been run in Godot, so please report any errors from the log.
  Zebra crossings are still not in the old town.

## Polish (0.9.12)

- **Pedestrians wait at crossings.** At a junction in the city, people stop at the kerb, wait until no
  traffic is coming, and then cross on the zebra. They turn right round the corner instead about half
  the time, and always where there is no zebra, which includes the tram avenue. People never turn left,
  so they never walk into the road.
- **Zebra crossings** are painted on every city junction except in the old town and at the river and
  its bridges. People do not cross the tram avenue on foot; they turn at its junctions.
- **Cars give way to people on a zebra.** A car on the cross street stops before the crossing while
  someone is on it.
- **Waiting people stand still** at the kerb instead of walking on the spot.
- Known limits: buses and trams do not stop for people on a crossing, though people wait for them to
  pass; there are no zebras over the tram rails.

## Polish (0.9.11)

- **Swedish road rules.** Cars and bikes keep to the right, as in Sweden, and so do pedestrians on
  the pavement. At a junction a vehicle gives way to traffic coming from its right (högerregeln).
  Cars give way to buses and trams: a car behind a stopped bus or tram waits, a car behind a moving
  one follows it, and a car at a junction waits for a bus or tram coming to it. A car that has waited
  8 seconds at a junction goes anyway, so traffic cannot jam.
- **Licence.** LinguaRoam is free software under the GNU General Public License, version 3 or later
  (see `LICENSE`). This replaces the MIT licence.
- Known limit: pedestrians do not wait at crossings, and cars do not yet give way to people crossing.

## Polish (0.9.10)

- **Timetabled buses and trams.** Three bus lines (red 1, green 2, blue 3) and two tram lines (red 1,
  green 2) all start and end at Centrum. Each line sends a vehicle out every 15 minutes from each end,
  by the town clock. A bus or tram stands 10 seconds at each stop with its doors open.
- **Named stops.** Every stop has its name on a plate by the kerb, such as Kvarnen, Storgården or
  Parkvägen. While you ride, the hint at the bottom of the screen names the next three stops, so you
  know when to press E to get off.
- **Signs on the vehicle.** The digital sign at the front shows whether the vehicle is at a stop or
  coming to one, and the stop's name. The back shows where it is going. The line number is in the
  line's colour (red, green or blue).
- **Timetables at each stop.** Each shelter has a board with the next six departures and where they go,
  taken from the town clock.
- **Centrum hubs.** Every bus line and tram line calls at Centrum. Each line has its own shelter there,
  and a hub sign stands by the bus stops and another by the tram stops.
- **Ride camera.** While you ride, the camera sits behind and above the vehicle and looks ahead along
  the road, so you can see where you are going.
- **Passers-by you can talk to.** About 80 people walk the streets and pavements. They look like the
  townsfolk, and they stop and face you when you talk to them. Press E near one, or click them.
- **Talk panel.** The reply box follows the newest line, so you no longer scroll to find it.
- **Building flicker.** Houses that share a corner no longer overlap, shop signs no longer flicker
  where two faces meet, and the bike lane is clear of the edge line. These are fixes from the code;
  they have not yet been checked on a screen.

Known limits in this version:

- Buses and trams are not yet fitted into the traffic. A car can drive through a bus in the same lane.
- The timetable runs on the clock in the game, so a bus is only where its timetable says at that time.
- Nothing in this version has been run in Godot. The schedule arithmetic has been checked separately.

## Polish (0.9.9)

- **Buses and trams stop at stops.** Shelters with a sign (the name and the fare) stand on both
  pavements at every tram stop on the tram avenue and at every bus stop on the bus route. A tram
  or bus waits 12 seconds at each stop. Walk up to a stopped one and press E to get on: a ticket
  costs 20 kr, paid as you board. Press E at a stop to get off. While you ride, the camera looks
  down on the vehicle, and walking, F and B are off until you get off.
- **Bus route.** Four buses run along one street (the one at z = 100), two each way, and stop at
  every bus stop. The other buses in the city still drive around the streets and do not stop for you.
- **Motorcyclists** ride in the car lane. **Charging stations** and **petrol stations** stand on
  corner blocks. They are scenery for now: there is no refuelling or charging yet.
- **People on every street.** Pedestrians walk the pavements of all the streets near you, not only
  the city centre.
- **Talk panel.** The reply box sits below the scrolling text, so a scroll bar no longer hides it,
  and words wrap in lines instead of running vertically.
- **Station.** The platform and tracks are further from the station building, the departure board
  and the signs are larger, and the train has a rounded, Swedish-style nose with blue and orange
  bodywork, windows and doors.
- **Gardens and roads.** The community gardens sit on the verge, not in the road, and the grass
  gaps between a main street and its walkway are closed with pavement.
- **Bridges.** The ramps start at the edge of the street, so cars and cyclists no longer ride through
  the bottom of a bridge. Guardrails and pavements end at the adjoining street. Where a cross street
  is close to the river, that crossing is an overpass with clearance underneath.
- **River.** The river bed is deeper (about 2.4 m under the banks), so the waves no longer show green
  ground underneath.
- **Flickering buildings.** The camera's near plane is further out, and signs, glass and paths sit
  further from the walls they are on, which stops the flashing.

## Polish (0.9.8)

- **Talk text wraps.** Long replies, translations and the letter buttons (å, ä, ö) now wrap
  inside the talk panel instead of running off the edge of the window.
- **Repeat questions are rare.** «Förstår du?» only comes up after a reply did not fit the
  question. It is no longer a random line in a conversation.
- **Open town.** The road-work gates are gone, and so are the hedge walls around the square.
  Districts still show their new things at higher levels, but you can walk into all of them.
- **Poses.** The character lies in bed, presses the bench, pedals the bike, runs on the treadmill,
  lifts dumbbells, sits at a desk or reaches for a shelf. A pose holds until you walk off.
  Arms swing when you walk.
- **Bridges** have kerbed pavements, guardrails and street lights along the whole deck, ramps
  included.
- **Shop signs.** Each business in the city blocks has its own sign above the door: a board in
  its own colour, with a name made from the kind of place and its owner (for example
  «Bageriet Solbacken»).
- **Clouds** drift across the sky, low enough to show above the town.

## Talking, rooms and work (0.9.7)

- **Talking works like a real conversation.** One thing you say can do several things:
  «Jag heter Ian. Kan jag köpa en biljett?» is an introduction and a request, and both are
  answered, in order. A greeting gets a greeting, a question an answer, and a request a
  yes (short) or a no (softened, with a reason and where to go instead). People ask at
  most one question per turn, mark a new topic («Förresten, …», «Du, …»), ask «Något annat?»
  before the goodbyes, and say goodbye back.
- **When they do not understand you** they say so, offer a guess («Menar du «biljett»?») and
  then give an example. You can always say «Vad sa du?», «Långsammare», «Jag förstår inte»,
  «Vad betyder …?» and «Hur säger man …?».
- **Gentle corrections.** If you are understood but a form is off («Kan jag köp …»), the
  person just answers you, and a short note under the talk shows the form («köpa»).
- **Everything in a shop goes through the person who works there.** There are no marked
  squares on the floor any more. Order, ask a price, pay and ask for work by talking:
  «En kaffe, tack.», «Vad kostar ett dagkort?», «Kan jag jobba här?». Shops in the city
  have someone behind the counter too.
- **Real things you can use.** Walk up to the bed, the fridge, the wardrobe, a treadmill, a
  ticket machine, a salon chair or a desk in the classroom: a sign shows above it, and E
  (or a click) uses it. The fridge, wardrobe and ticket machine lists open inside the game
  and close with Esc, the Close button or any walking key.
- **The grocery store** has a cooler (KYL), a bread shelf (BRÖD), drinks (DRYCK) and fruit
  (FRUKT), each product with its name and price. Press E at a product to put it in your
  basket, then talk to the person at the till (KASSA) to pay; or just ask them for it.
  The station kiosk works the same way.
- **Work is real work, in Swedish.** Ask for a shift. The person then tells you each job
  («Torka av bordet vid fönstret.»): go to the right place and press E. Walk up to them and
  press E to hear it again, slowly, with the meaning. Half of the pay is for doing the
  jobs, half for finding the right place the first time. Leaving the building ends the shift.
- **Every room has its own look:** the café (chalkboard menu, espresso machine, pastry
  case, sink), the station hall (departure board, counter, yellow ticket machines, kiosk),
  the library (sections, a reading table where you review your words), the SFI classroom
  (blackboard, desks), the language centre, the gym, the hair salon (a chair where you
  change your hairstyle), clothes, furniture and bicycle shops, the dance pavilion, the
  garden shed and your home.
- **Minimap:** north is up. It shows the streets, the river and the buildings, with a
  picture sign for each place: a house (home), a shopping cart (grocery), a cup (café), a
  train (station), a dumbbell (gym), a book (library), a pencil (SFI), scissors
  (hairdresser), a T-shirt (clothes), a bicycle, a boat (ferry), a music note (dance
  pavilion), a flower (gardens). Your home and the town centre stay on the edge of the map
  when they are far away.

## Bridges and bicycles (0.9.6)

- **Bridges:** the deck has the same white edge lines, red-brown bike lanes and dashed
  centre line as the streets. Only the flat part over the river has pavements and railings;
  the ramps are as wide as the road, so the pavements beside them stay open at ground level
  between the houses.
- **Bicycles:** the bikes on the streets and the one you ride are built from frame tubes,
  spoked wheels, a saddle, handlebars, cranks and pedals. The riders on the streets sit on
  them with a helmet and their arms on the bars.

## Everyday life (0.9.5)

- **Needs and money:** the panel at the top left shows your kronor and four bars:
  food (Mat), thirst (Törst), energy (Energi) and fitness (Form). Food and thirst go
  down over time; energy drops faster when you are hungry or thirsty.
- **Shops and cafés:** walk inside and talk to the person who works there (see 0.9.7
  above). Food is bought for your fridge at home; cafés serve things at once. Clothes and
  furniture go to your wardrobe and home.
- **Home:** you always have a starter rental. Press **E** at the fridge, the wardrobe or
  the bed. Sleeping fills your energy; every seventh night the rent is paid.
- **Work:** ask the person who works there for a shift («Kan jag jobba här?»). Some jobs
  need a higher level. Shifts use energy and have a short cooldown.
- **Gym and dance:** buy a gym card from the person at the desk (it lasts seven days), then use the
  equipment to build fitness. The dance pavilion in the park needs no membership.
- **Bicycle:** buy one at the bicycle shop, then press **B** to get on and off outside.
  The roads have bike lanes, pavements and lane markings.
- **Town:** the river runs through the town with bridges, the harbour has a ferry,
  and the allotments are now called Gemenskapsträdgården (the community gardens).
  Trams, buses and cars run on the grid, and birds sing when you walk near them.
- **Tickets:** the ticket machine in the station sells single tickets (36 kr) and day
  cards (79 kr). Click it, or press **E** next to it. The station board shows the next train.
- **Click to use:** inside a building you can click a thing (a shelf, the machine, the
  bed) and the character walks over and uses it.
- **Bridges and the ferry:** the river is crossed by raised bridges with ramps and railings.
  The ferry sails under them, between the piers.
- **Streets and parks:** the buildings have Swedish-style street name plates, and small
  parks with lawns, paths, benches and trees sit between the tall buildings.
- **Traffic:** trams, cars, buses, cyclists and pedestrians move on the streets and the
  pavements, near you.
- **Weather:** rain builds up gradually. Fog thins while it rains, so you can see further.
- **Talk:** the talk engine is rule-based and works offline. A sentence it has no pattern for still gets "I didn't quite catch that" and an example.
- **Prompts:** a box in the middle of the bottom edge shows what you can do: "Press F to enter"
  at doors, "Press E" at things and people, and the job you are on during a shift.
- **Data:** prices, food, clothes, gym equipment, tickets and jobs are in `data/sv/life.json`;
  the state is saved with your progress.

## Known issues

**Coplanar faces in the town (z-fighting).** The headless scan (`tools/zfight_scan.tscn`, about two minutes) finds 35,319 pairs of faces that lie in one plane, face the same way, have different colours and sit under 16 mm apart. Each pair is marked visible or hidden. A pair is visible when its normal points up or sideways and a ray from the face gets 40 m away, straight out or tilted 60 degrees, without meeting the back of a surface that would hide it from a camera there. Glass hides nothing. That leaves 90 visible pairs in 14 colour pairs. The largest group is the 32 ends of tram rails, 0.01 m² each.

- An earlier version of this section gave 7,362 visible pairs. That was too many: the rays passed through walls from the inside, so faces inside houses counted. With the rays corrected, the same town had 3,653.
- The other 3,563 are gone. Most were the cornices of neighbouring houses, which overlapped by 24 cm at the wall they share. The rest were shop signs, gutters, downpipes, balconies and market stalls.
- The visibility test is an approximation. A shared wall, a corner and a hanging sign were compared on screen before and after; the other places were not.

`tools/test_geometry.py` checks this rule for single houses, for two neighbours, for a corner house with the next house on the side street, and for people. It needs numpy, and `tools/run_all_checks.py` says so when it has to skip it. The scan's output is checked by `python3 tools/test_zfight.py FILE.json`.

## Roadmap

1. **Milestone 1 (this):** engine and Swedish slice.
2. **Milestone 2:** a full corpus-based top-500 word list for Swedish, more interiors
   and residents, a story, music, and Piper/whisper on phones through a native plugin.
3. **Milestone 3:** store packaging (Flatpak, .deb, RPM, AUR, Windows Store,
   Google Play with asset packs, Apple App Store), then more languages, one pack at a time.
