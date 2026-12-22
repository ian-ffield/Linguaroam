# LinguaRoam QA cycle 5 (package qa7), notes

Base: 0.9.83 pristine tree. The in-game VERSION stays 0.9.83.
Patch: `patches/linguaroam-qa-cycle5.patch` is cumulative against the pristine base (all rounds and cycles).
Apply: place a pristine `linguaroam/` folder in a parent directory, then run `patch -p1` from that parent.
Checked: applied to a fresh pristine copy; the result is identical to this package's source (excluding caches and patches).

Naming: the zip is `qa7` (the qa6 package was the export the user has now built and served). Code comments
and this file call the work `QA cycle 5`. Package N carries the cycle N-2 patch by the same numbering; the
patch name is the cycle, not the package.

## Summary

- Live on the qa6 export (the build served now): the goodbye fix works in one live run (Elsa). After "Hej då! Ha
  en bra dag!" was answered, the talk ended with no further NPC line.
- Live on the qa6 export: the milestone notice now reads "you have reached 200 Swedish words".
- Found live: the 200-word milestone is announced again on every page load, and its XP is paid again each time.
  The learner's saved list holds six copies of the four milestones. This was also true on qa5 (the old wording
  appeared on each load). Fixed in source (this package); needs a re-export to verify live.
- Not fixed: a fresh learner gets two NPC lines per talk, not four (decision needed).
- Not fixed: the narrow-screen layout at 375×812 (text too small; the stretch setting needs a decision and Godot).
- Not verified: Leo's talk (not reached in any live run).

## Change log (qa6 and qa7 together)

Source and data:

1. `data/sv/exchanges.json`: `greet_bye` has `"closing": true`.
2. `scripts/ui/conversation_panel.gd`:
   - `_goodbye_said`, set from the presented line's `closing` flag, reset in `open()`.
   - `_next_exchange()`: a goodbye on screen closes the talk instead of asking another line.
   - `_respond()`: after a closing line is answered, the talk closes through `_close_soon()`.
3. `tools/learner_port.py` `talk()` and `tools/lesson_picker_port.py` `talk_turns()`: the simulated talk stops after a
   closing line (reason `goodbye`), matching the game.
4. `scripts/core/missions.gd` (qa7): new `announced_ints()` turns every saved milestone into a whole number and drops
   repeats. `word_milestone()` tests against that list.
5. `scripts/autoload/progress.gd` (qa6 text; qa7 logic): `_check_words()` reads the saved list through
   `Missions.announced_ints()`. The notice and the chat line say the milestone was reached ("Milstolpe: 200 svenska
   ord · Milestone: you have reached 200 Swedish words (+30 XP)").
6. `scripts/ui/placement_window.gd` (qa6): beginner tooltip "Skip the test and start with the most common everyday words
   in our starter set, used in short phrases." Result text "You already seem to know the most common words in our
   starter set." (source only).
7. `scripts/world/npc.gd`, `scripts/world/pedestrian.gd` (cycle 2): name labels at 1.92 × height (bun +0.15).

Tests and validators:

- NEW `tools/test_closing.py` (9 checks): the goodbye line is flagged; no opener is flagged; a synthetic talk ends after
  the goodbye even when a further line would be eligible; the GDScript has the guard and close calls (text checks only).
  Mutation (flag removed): 3 checks fail.
- `tools/test_missions.py` (qa7): +4 checks (66 → 70). A saved list read back as whole numbers, each once; no repeat
  celebration after a reload; 300 still celebrated after a reload. Python compares 25.0 and 25 as equal, so these
  checks cover the rule, not the Godot type behaviour.
- `tools/test_wording.py` (qa6 8 checks; qa7 11): milestone wording (qa6), plus three qa7 text checks that the helper is
  defined, that `word_milestone` tests against the normalised list, and that `_check_words` reads through the helper.
  Mutation A (progress reads the raw list): 1 check fails. Mutation B (word_milestone reads the raw list): 1 check fails.
- NEW `tools/test_repeat_question.py` (23 checks, from the qa5 package).
- NEW `tools/test_labels.py` (9 checks, cycle 2).
- NEW `tools/test_placement.py` (14), `tools/test_opening.py` (249), `tools/test_learner_parity.py` (108).
- CHANGED `tools/test_understanding.py`, `PLACE_MISS_KNOWN`: two expected misses added for the `open_hej_van` line
  ("Hej från Arizona.", "Hej, hej från Arizona."). These are greetings with an origin, not answers, matching the rule
  already pinned for `greet_morning`. The set is exact: a new miss or a case that starts to pass still fails.

No test was weakened or removed. No test was edited to hide a failure.

## Verification split

### (a) Verified in source and tests (qa7 tree, and the patch applied to pristine)

All exit 0:

- `test_closing` 9/0; `test_repeat_question` 23/0; `test_wording` 11/0; `test_missions` 70/0; `test_labels` 9/0;
  `test_placement` 14/0; `test_learner_parity` 108/0; `test_opening` 249/0
- `validate_data`: 76 exchanges, 287 words, OK (assets and pictures present)
- `check_glosses`: OK; `check_rooms`: 19 rooms, 118 builds, OK; `check_placement`: 11 buildings, 9 garden plots, clear
- `check_names`: exit 0, output `total unique (file, name): 0`; `check_call_types`: 0 mismatched calls
- `test_activities` 348/0; `test_calendar` 78/0; `test_context` 199/0; `test_conversation` 56/0; `test_declines` 120/0;
  `test_dialogue` 178 talks OK; `test_finds` 488/0; `test_fishing` 31/0; `test_geometry` 83/0; `test_plans` 92/0;
  `test_race` 54/0; `test_streets` passed; `test_understanding` 771/0; `test_visits` 64/0

Known baselines:

- `test_body.py`: exit 1, `NameError: name 'gd2py' is not defined`. Same on the pristine tree. A baseline, not a regression.
- Traffic mirror: no traffic test file exists in this tree. The "five stale traffic failures" cannot be checked here.

Godot is not available here. Nothing in this package is a parse or editor check of the GDScript; the GDScript changes
are checked by text tests and by the Python ports only.

### (b) Verified in the exported build (qa6 export, served at 127.0.0.1:8000, `?v=12`)

- Identity: the PC export `index.pck` is 25,977,080 bytes (qa5: 25,976,872). The served files match the PC listing
  byte for byte (index.html 5442, index.js 315645, index.wasm 37902138, index.pck 25977080, worklets 7298 and 2973).
  Boot banner `LinguaRoam 0.9.83`; `Lexicon: 287 words, 498 word forms`; `Conversations: 76`; `Skill tree: 14 topics`.
- Goodbye fix, one live run (Elsa, Music student):
  "Hej! Gillar du musik?" → ja → "Jag spelar gitarr!…" → ja → "Jag pluggar svenska också…" → ja → "Vi kan öva
  tillsammans!" → "Jag har en konsert ikväll! Vill du komma?" → ja → "Toppen! Klockan sju på dansbanan." → pizza →
  "Mm! Jag också!" → "Bra?" → bra → "Bra att höra!" → "Och du?" → bra → "Jag mår bra också!" → **"Hej då! Ha en bra
  dag!"** (the goodbye) → "tack detsamma" (Perfect!) → "Hej då!" (the reply's follow-up). Then the panel closed with no
  further NPC line, checked about 2 s and about 7 s after the answer. No "Läget?" appeared. Friendship 0 → 42%.
  This is one run. The earlier defect appeared in Ingrid's talk, which is not repeated here.
- Milestone text, live: the boot-time notice on this page load reads "Milstolpe: 200 svenska ord · Milestone: you
  have reached 200 Swedish words (+30 XP)". This is the qa6 wording.
- Milestone re-announce, live and in the save:
  - The 200 notice (and +30 XP) fires on every page load, not only when the milestone is first reached. The qa5 loads
    show the old wording at 10:57, 11:08 and 11:10; the qa6 load shows the new wording at 11:18.
  - The saved `missions.words_announced` holds `[25,50,100,200]` six times (24 entries). Each announcement appended
    four entries. One award is correct, so about five repeat awards (about 150 XP) are in this learner's save.
    The save was read only and has not been changed.
  - The pristine logic is the same: the qa6 change to `progress.gd` only touched the notice text.
- Ingrid (qa5 build, earlier run, unchanged): no repeated greeting in the talk; "New topic" hidden when exhausted. The
  qa6 run did not re-test Ingrid.
- Learner state read from the save (read only): 287 known words, 76 conversations loaded at boot.

### (c) Verified in the browser at narrow and regression sizes (qa5 build, `?v=11`)

Unchanged from the previous report: 800×528 and 1024×640 readable and unclipped; 375×812 text too small to read.
Not re-measured on qa6; no layout code changed in qa6 or qa7.

Additional observations in this run (qa6 build, desktop pane):

- Maja (grocer): the answer "okej" to "Äpplen kostar tjugo kronor." was not understood. Maja asked
  "Hmm, jag förstår inte riktigt. Kan du säga det igen?", which is the in-character unclear path. Then the answer "ja"
  (to "Kan du säga det igen?") got the same question again, word for word. The unclear path is designed not to count as a
  miss, but the identical question repeating is the pattern the repeat rule is meant to stop. Needs review (see ledger).
- Karin (Språkcentrum) is the level examiner. Talking to her opened the placement window. The window was closed with its
  X without starting the test, so the save was not touched.

### (d) Source-only, not verified live

- Milestone re-announce fix (qa7): needs the qa7 export, then a reload, then the save to show one copy of each
  milestone, and no notice on reload. Expected: the notice does not appear on load.
- Placement result text: needs a finished placement test on the new build.
- NPC label offset (cycle 2): the 800×528 screenshot shows "Ingrid Granne" above her head. Not measured.

### (e) Not verified

- Leo's talk and the brief's target sequence ("Tjena! Läget?" → "Bra och du" → no repeated "Läget?" → "Och du?" →
  "Bra?"). Leo was not reached in any live run. Elsa's talk (a different NPC) did show "Bra?" and later "Och du?", but
  in a different order from the brief's sequence, so it is not evidence for Leo's sequence.
- Narrow-screen usability at 375×812: not fixed, so not re-verified.
- Learn menu at 800×528 and 1024×640: not opened.
- Fresh-learner talk length in a live run: the two-line result comes from the Python analysis (see judgement calls).
- Traffic mirror: not in the tree.
- Whether other saved numeric lists have the same issue: not reviewed. The milestone list is the one confirmed.

## Issue ledger

| # | Issue | Status | Evidence |
|---|---|---|---|
| 1 | "Läget?" after "Hej då!" (greeting goodbye) | Fixed; verified live once (qa6) | Elsa talk; `test_closing` 9/0 |
| 2 | "You know 200 Swedish words" with 287 known | Fixed; new wording verified live at load (qa6) | boot notice; `test_wording` 11/0 |
| 3 | 200-word milestone re-announced and re-paid on every load | Fixed in source (qa7); not verified live | save shows 6 copies; `test_missions` 70/0; mutation checks |
| 4 | Placement result wording | Source only; tooltip verified live | `test_wording` |
| 5 | Repeated NPC question loops | Fixed in source and tests; Ingrid verified live (qa5) | `test_repeat_question` 23/0 |
| 6 | "New topic" shown when exhausted | Verified live (qa5) | Ingrid talk |
| 7 | Leo's repeat | Source and tests only; Leo not reached | — |
| 8 | Unclear-answer question repeats word for word (Maja) | Open; needs review | Maja talk (qa6) |
| 9 | Fresh learner gets 2 NPC lines, brief asks for 4 | Not changed; decision needed | Python analysis |
| 10 | Placement "hennes"/"hon" | No change; behaviour correct | `placement.gd` comment; `test_placement` |
| 11 | 375×812 usability | Not fixed; decision needed (stretch policy) | measured at 3 sizes |
| 12 | NPC label overlap | Offset fixed in cycle 2; not measured | `test_labels` 9/0 |
| 13 | `test_body.py` `NameError: gd2py` | Known baseline | exit 1, same as pristine |
| 14 | Traffic mirror five stale failures | Cannot check; no traffic test in tree | — |

## Judgement calls

1. Milestone fix (issue 3). The cause on the web build is not confirmed (no Godot). The observed fact: the saved list is
   read back and its entries do not match the `in` test, so each load appends and celebrates again. The fix reads every
   entry through `int()` before the test and removes repeats on write. It works whichever numeric type the saved value
   has. It does not change the learner's save; the six copies and the ~150 XP already paid stay until someone decides how
   to correct them.
2. Fresh-learner talk length (issue 9): kept two lines. The reason is the per-line new-word budget (max 2), and the
   placement promise of "one or two new words". Options: count talk-shown words as known (risks "how are you" loops),
   raise the budget (a product change), or write fresh-friendly lines. Needs an owner decision.
3. Narrow screens (issue 11): no change. A fix changes the stretch or layout of the whole game and affects 800×528 and
   1024×640, which look right now. Needs a scale-policy decision, then a re-export and checks at all three sizes.
4. Placement "hennes"/"hon" (issue 10): scoring is correct; no per-question verdict is shown by design; no change.
5. `test_understanding.py` allowance (see change log): consistent with the existing greeting rule.

## Next actions

1. Re-export from this package (qa7). Then: reload once and confirm the 200 notice does not appear again; read the saved
   `words_announced` (should be one copy of each milestone after the first load of qa7).
2. Review the unclear-answer repeat (issue 8): identical clarifying question after a second unclear answer.
3. Leo's talk with a time limit.
4. Decide the fresh-learner talk length (issue 9) and the narrow-screen scale policy (issue 11).
5. Decide how to correct this learner's save, if at all (six copies of the milestones, about 150 XP repeated).
