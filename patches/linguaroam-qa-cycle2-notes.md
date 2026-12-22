# LinguaRoam QA cycle 2 (on round 27) — notes

Base: round 27 (`linguaroam-0.9.74.zip` tree). `patches/linguaroam-qa-cycle2.patch` is cumulative:
it contains everything changed since round 27 (the cycle 1 changes are included, and the
`linguaroam-qa-cycle1.patch` from the earlier zip is replaced by it).
Version string unchanged (0.9.83). Bump only when asked.

Apply from the root of a round-27 tree:

    patch -p1 < patches/linguaroam-qa-cycle2.patch

Reverse with `patch -p1 -R`. Verified on this build: forward apply to a pristine round-27 copy gives the
working tree exactly, and the reverse dry-run applies.

## Which build was tested in the browser

- **Export A (the QA2 export the user made, from the `linguaroam-0.9.83-qa2.zip` tree).** It has the
  ladder of three opening lines and the placement debug button. Boot log: 287 words, **75 conversations**.
- **Export B (this tree, not yet exported).** It adds the changes under "Build 3 changes" below. Nothing in
  Export B has been run in Godot or in the browser.

## Deployment note: stale browser cache (found in this round)

After the user's re-export, the game loaded the **old** `index.pck` from the browser's HTTP cache. The page
was reloaded with `?v=7` and the boot log still said "Conversations: 72". The new pack was served correctly
(`index.pck` contains `open_hej_van`), but the cached copy was used. The fix that worked: fetch the three
files with `cache: 'reload'` (index.pck, index.wasm, index.js), then reload the page. After that the boot log
said "Conversations: 75" and the debug button appeared.

For future exports: after re-exporting, do a hard reload (Ctrl+Shift+R), or turn on "Disable cache" in DevTools,
before judging the build. Check the boot log's "Conversations" count: 75 means the new data is loaded.
The `?v=` query does not change the pack's URL, so it does not bust this cache.

## Build 3 changes (this tree, Export B)

### A. A greeting opens a talk; it is not said mid-talk (shared rule)
- Found on Export A: Leo's talk went "Bra att höra!" → **"God morgon"** → "Välkommen till Solberga!". A greeting
  in the middle of a talk is incoherent.
- Fix: `data/sv/exchanges.json` marks `greet_morning`, `greet_name`, `greet_how` and `greet_speak` with
  `"opener": true`. `conversation_panel.gd` `_lesson_candidates()` leaves an opener out once a talk has a
  turn (`turns_this_visit > 0`). The same rule is in the Python port (`talk_turns`).
- The ladder lines (`open_*`) are not openers: they are the mid-talk path for beginners.

### B. Fifth rung of the ladder: `open_laget` ("Läget?", "What's up?")
- Needed because the opener rule removed the greeting that used to be the fifth turn (see A). It uses one new
  lemma, `läge` (the lexicon has the form `läget`), and replies only with lexicon words: "Bra, tack!", "Bra!",
  "Ja, bra!". Follow-up "Kul att höra!". Placed after `open_och_du`.
- Simulated talks (Python port): every NPC has 5 or 6 turns, e.g.
  `ingrid: greet_morning → open_hej_van → open_bra → open_och_du → open_laget`, then "nothing more to ask".

### C. Placement verdict is written to the log in debug builds
- The placement screen moves on at once after an answer and shows no verdict, so the "hennes" result
  could not be read on screen in Export A. Debug builds now log
  `Placement check (debug): answer 'hennes' for 'hon' is wrong` (and `right` for correct answers) via `Log.info`.
  Production builds do not log this.

### D. Name labels sit just above the head (shared offset)
- Cause: the character root is scaled by its height (0.85–1.15), but the name label was placed at 2.35 × height
  (NPC) and 2.5 × height (pedestrian tag). The crown is at 1.78 m × height, so the text bottom was about 0.5 m
  above the head.
- Fix: both use 1.92 × height; a bun adds 0.15 (was 0.3). The crown in `body_plan.gd` is HEAD_Y 1.645 + 0.136.
- `tools/test_labels.py` (new, 9 checks) reads the scripts and the body plan. It fails if the offset is
  outside the crown + 0.05 … + 0.25 range, or if the old 2.35 / 2.5 values come back.
- Not yet checked in the browser (needs Export B). A bun's real height was not measured.

## Build 2 changes (in Export A; already in the browser build above)

1. **Keep talking never offers the same line twice in one talk.** `_visit_used` is reset in `open()` and
   filtered in `_lesson_candidates()` before the pick. An over-budget best line (score below -25) ends the talk
   with "X has nothing more to ask right now. Say something of your own in Swedish, or come back later."
2. **Opening ladder** (`open_hej_van`, `open_bra`, `open_och_du`): each adds at most two new words, all
   `npc: "any"`, placed after `greet_morning` (ties go to the earlier file entry).
3. **"hennes" can be forced in a debug build.** `PlacementTest.force_next()` and the footer button
   "Debug: typed 'she'" (only when `OS.is_debug_build() and not level_test`). Production randomness is unchanged;
   `tools/test_placement.py` section 5 checks that. "hennes" is its own lexicon word (`hon` forms: `hon`,
   `henne`), so the typed-answer rule (`_is_other_word_form`, cycle 1) marks it wrong.

## Browser verification (what was observed on Export A)

Boot: `LinguaRoam 0.9.83`, 287 words, **75 conversations** (after the cache fix), town Solberga, 11 residents,
no error-level console messages.

**Ingrid (greeting path, from the stale 72-line build, before the cache fix):** "God morgon!" → "god morgon" →
"Exactly right!" → Keep talking: "Ingrid has nothing new to bring up right now." That was the old data.
Not re-run on Export A.

**Leo (found, on Export A with 75 lines). Exact path and dialogue:**
1. Found by the nearest-person hint: "Leo (Teenager on a skateboard, talks slang) is here. Press E or click them to talk."
2. Talk opened with **"Hej, vän!"** (`open_hej_van`) — "New words highlighted in red" (Hej, vän).
   Reply typed: `hej` → "Perfect!" → follow-up "Kul att du är här!".
3. Keep talking → **"Bra?"** (`open_bra`). Reply `bra tack` → "Exactly right!" → follow-up "Bra att höra!".
4. Keep talking → **"God morgon"** (`greet_morning`, mid-talk: fixed in Build 3 A). Reply `god morgon` → "Välkommen till Solberga!".
5. Keep talking → "Leo has nothing more to ask right now. Say something of your own in Swedish, or come back later."
   **No line was repeated.** The rung `open_och_du` was not offered; the mirror predicts it after "Bra att höra!",
   but the game chose the greeting. This disagreement is not resolved (Godot's scores can't be read from the browser).
- Keep talking with Leo: the repeat bug did not reproduce on Export A (no repeated line).

**Placement debug button (Export A):** the "Debug: typed 'she'" button appears on the placement start screen.
Its question is "How do you say 'she; her' in Swedish?". Typing `hennes` and pressing Enter (or Check) moves
straight on to the next question. **The verdict is not shown**, so "hennes" was not confirmed as wrong on screen.
The progress bar counts every answer (a wrong "sign" made it grow), so it does not show correctness.
Build 3 logs the verdict (C above).

**Screens (Export A):**
- Learn menu at 800×510: six readable entries, no clipping, no overlap.
- Hint box and bottom buttons (City map, Inventory, Phone): no overlap at 800×510.
- "Talk to the nearest person" with nobody close: a readable message; its OK button works.
- The commute notice dismisses with OK. The welcome-back notice dismisses with OK.
- Placement start screen: the three buttons are readable at 800×510.

**Name labels (Export A):** labels floated well above the heads (see D). Labels are visible at distance and
hide when a person is close (the hint text shows instead). The label fix is not yet verified.

## Tests (tree on disk, after Build 3)

Run from the tree root with `python3 -I tools/<name>.py`. All pass except the baseline below.

| Check | Result |
|---|---|
| test_opening.py | 293 checks, 0 failed (includes 4 new opener checks, and a check that the rule is what prevents mid-talk greetings) |
| test_labels.py (new) | 9 checks, 0 failed |
| test_placement.py | 14 checks, 0 failed |
| test_understanding.py | 771 checks, 0 failed |
| test_context.py | 199 checks, 0 failed |
| test_visits.py | 64 checks, 0 failed |
| test_dialogue.py | 178 talks OK |
| test_plans / test_declines / test_conversation / test_missions | 92 / 120 / 56 / 66, 0 failed |
| test_finds / test_fishing / test_race / test_calendar / test_geometry / test_activities | 488 / 31 / 54 / 78 / 83 / 348, 0 failed |
| test_streets, check_call_types, check_names | pass (exit 0) |
| validate_data.py | 76 exchanges, 287 words: OK |
| check_glosses / check_placement / check_rooms | OK |
| test_body.py | **baseline failure, not a regression**: `NameError: name 'gd2py' is not defined` (same on the pristine round-27 tree) |

These are Python checks of the data, a port of the answer checker and picker, and static reads of the GDScript.
They do not run GDScript.

## Not verified
- Godot was not run. The GDScript changes in Build 3 (`conversation_panel.gd` `_lesson_candidates`; `placement.gd`
  debug log line; `npc.gd` and `pedestrian.gd` label offsets) are unparsed.
- The web export cannot be produced in this environment. Re-export from this tree, clear the browser cache, then check:
  the boot log says "Conversations: 76"; a talk with Ingrid, then Leo, shows no mid-talk greeting and reaches
  "Läget?"; the placement log line appears for `hennes`; the name labels sit just above the heads at close and
  far range; a bun-haired NPC's label does not touch its hair.
- The Ingrid talk on Export A (75 lines) was not re-run.
- Visual checks at sizes other than 800×510 were not done.
- LICENSE-FreeFont.txt is still missing from every zip (copy it from the PC project if fonts ship).

## Remaining issues (priority order)
1. Re-export (Build 3), clear the browser cache, and run the checks above. Any parse error in the changed GDScript shows first here.
2. The mirror and the game disagree about the next rung after "Bra att höra!" (Leo). Find out why, using the picker's
   inputs in the game (history and the learner's words), or log the candidate scores in debug builds.
3. Beginners still get 5–6 turns, then a player-led message. More rungs need planned vocabulary (jag, heta, vad, prata, ja, nej).
4. Placement's verdict is shown nowhere (only the log in debug builds). Decide whether production should show one.
5. Placement read/listen questions require an exact match; the kind rotation is fixed (read, listen, produce, read); `_finish_band` needs review.
6. Visual: verify the label offset and the Learn-menu overlap seen on 0.9.81 at 800×510 and one other size.
