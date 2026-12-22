# LinguaRoam 0.9.83 · QA cycle 4 · notes

Source package, not an export. Godot is not installed in this environment, so no GDScript was parsed, compiled or run by Godot. Export from the working tree and re-test in the browser before relying on the GDScript changes below.

Patch: `patches/linguaroam-qa-cycle4.patch` is cumulative against the round-27 base (apply with `patch -p1` from the `linguaroam/` folder). It was checked by applying it to a fresh copy of the base; the result matches this tree, excluding `patches/` and caches.

## What was tested in the browser (served build)

The served build is the cycle-2/3 export (qa4): `index.pck` 25968116 bytes, `index.wasm` 37902138, `index.js` 315645, matching the files on disk. The page is `http://127.0.0.1:8000/index.html?v=10`. Cache was ruled out by `fetch(..., {cache: 'reload'})` per file, then a new `?v=`. Boot log: `LinguaRoam 0.9.83`, `Lexicon: 287 words, 498 word forms`, `Conversations: 76`, `Town: Solberga, 11 residents, 11 buildings`, `Skill tree: 14 topics`.

Greeting openers (cycle 2 fix) are in the served build: `"opener": true` ×6 in the pck.

### Ingrid (learner state from `tools/fixtures/learner_ingrid.json`)
Prediction and live talk matched line for line.
1. Ingrid: "God morgon!" (greet_morning). You: "God morgon". Ingrid: "Välkommen till Solberga!" Friendship 12% → 18%.
2. Ingrid: "Läget?" (open_laget). You: "Bra tack". Ingrid: "Kul att höra!" Friendship 24%. A Level 2 notice appeared.
3. Ingrid: "Bra?" (open_bra). You: "Bra tack". Ingrid: "Bra att höra!" Friendship 30%.
4. Ingrid: "Och du?" (open_och_du). You: "Bra tack". Ingrid: "Jag mår bra också!" Friendship 36%.
5. "Ingrid has nothing more to ask right now…", free talk. Typed "Bra tack"; Ingrid: "Var kommer du ifrån?" Friendship 37%.
- The greeting did not repeat.
- "New topic" in the exhausted state showed the same message again and did nothing. Fixed in source (see below); not yet browser-verified.

### Leo (learner state from `tools/fixtures/learner_leo.json`)
Prediction (`learner_port.talk`) gave leo_hi, open_laget, open_och_du, open_bra, then nothing more. The live talk matched it.
1. Leo: "Tjena! Läget?" (leo_hi). You: "Bra och du". Leo: "Lugnt, lugnt." Friendship 18% → 24%.
2. Leo: "Läget?" (open_laget). **Repeats the question from line 1.** Fixed in source (see below); the served build still has it.
3. You: "Bra tack". Leo: "Kul att höra!" Friendship 30%.
4. Leo: "Och du?". You: "Bra tack". Leo: "Jag mår bra också!" Friendship 36%.
5. Leo: "Bra?". You: "Bra tack". Leo: "Bra att höra!" Friendship 42%.
6. "Leo has nothing more to ask right now…", free talk.
- No greeting in mid-talk. The opener rule holds in the browser.

### Placement test (served build)
- Full run, all 12 answers, every answer logged as right (`Placement check (debug)` lines in the console). Result: "Estimated level: A2". Console: `Placement applied: A2, 287 words marked as known`.
- The window said "the most common ~900 words". That number is the rank cutoff (`known_rank` 900), not a count. The lexicon has 287 words, all with rank ≤ 900. Fixed in source (see below).
- The notice "200 svenska ord kända" is a milestone from `Missions.WORD_MILESTONES`, not a count. Left as is; it is by design, but it can be read as a count.
- Debug near-miss: `Placement check (debug): answer 'hennes' for 'hon' is wrong` (console, served build). Marked wrong. The pane moved to the next question without showing a hint. I did not confirm whether a hint is meant to appear.
- The debug window was closed with X before it finished, so no second result was applied.
- Note for future live tests: the browser save now has the A2 placement (287 words marked known). Leo and Ingrid fixtures were captured before this run, so their predictions are still valid for the states they describe.

### Learn menu and viewports (served build)
- 800×528 and 1024×640 (scaled to 800×500): all six items readable.
- 375×812: items visible and not clipped, but the text is about 6 px and the top bar is cramped. Low priority.
- Other screens were not inspected in this cycle.

## Changes in this cycle (source only, not browser-verified)

1. **Repeated question in a talk** (`scripts/ui/conversation_panel.gd`, `tools/learner_port.py`, `tools/lesson_picker_port.py`). A line is not offered when all of its words were already said by that NPC in this talk (`_visit_lemmas`, helper `_all_in`). "Läget?" is no longer asked after "Tjena! Läget?". Ingrid's "Läget?" after her greeting is unchanged, since her talk never asked it before.
2. **New topic dead end** (`conversation_panel.gd`: `_exhausted`, `_set_phase`). "New topic" is hidden once nothing fits. The flag is set before `_drop_lesson()` redraws the buttons.
3. **Placement result text** (`scripts/ui/placement_window.gd`). "the most common ~%d words" → "the most common words in our starter set". The `%d` came from the rank cutoff, which overstated the count.
4. **Beginner button tooltip** (`placement_window.gd`). "the 500 most common words" → "the most common everyday words in our starter set". Same cause as 3.

## Automated results (all run from the working tree, `python3 -I`)

Exit 0 for all of the following:
- `test_repeat_question.py`: 23 checks, 0 failed (new). Mutation check: with the repeat rule disabled in the two Python ports (not the GDScript), 4 checks fail, so the test catches the defect.
- `test_learner_parity.py`: 108 checks, 0 failed.
- `test_opening.py`: 249 checks, 0 failed.
- `validate_data.py`: 76 exchanges, 287 words, OK.
- `check_call_types.py`: 0 mismatches. `check_glosses.py`: every NPC word has a meaning. `check_names.py`: 0. `check_placement.py`: 11 buildings and 9 garden plots clear. `check_rooms.py`: 19 rooms, 118 builds OK.
- `test_activities` 348, `test_calendar` 78, `test_context` 199, `test_conversation` 56, `test_declines` 120, `test_dialogue` 178 talks, `test_finds` 488, `test_fishing` 31, `test_geometry` 83, `test_labels` 9, `test_missions` 66, `test_placement` 14, `test_plans` 92, `test_race` 54, `test_streets` passed, `test_understanding` 771, `test_visits` 64: all 0 failed.

Known baseline failure, not a regression: `test_body.py` → `NameError: name 'gd2py' is not defined`. It fails the same way on the pristine tree.

Limit: `test_repeat_question.py` section 4 and 5 are text checks on the GDScript. They confirm the code is present, not that it runs.

## Judgement calls

- **Opening dialogue (fresh learner).** A learner who starts with no known words gets a two-line talk: "God morgon!" → "God morgon" → "Bra?". The new-word budget (max_new + 2 for the NPC's own line) rejects the other lines, since for a learner whose words are all still new each of them introduces more new words than that budget allows. I did not add a line. Adding one means authoring a Swedish NPC line with a gloss, and each new word must be in the lexicon. "Bra?" directly after the greeting is abrupt, so this is the open content decision, listed below.
- **Opening dialogue (Leo/Ingrid states).** Ingrid's four lines are coherent and were tested live. Leo's line set is three lines after the repeat fix (leo_hi, open_och_du, open_bra). I did not pad it.
- **greet_speak** keeps its opener flag. Un-flagging it made no difference in the simulation.
- The placement text no longer states any word count, because the game's count (287) and the rank cutoff (900) differ and the milestone notice already gives a number.

## Issue ledger

| # | Issue | Priority | Status |
|---|---|---|---|
| 1 | Leo repeats "Läget?" after "Tjena! Läget?" | High | Fixed in source; reproduced on served build; re-test needs export |
| 2 | "New topic" shows the same message and does nothing once a talk is exhausted | High | Fixed in source; reproduced on served build; re-test needs export |
| 3 | Placement text claims "~900 words"; lexicon has 287 | Medium | Fixed in source; re-test needs export |
| 4 | Beginner tooltip claims "500 most common words" | Medium | Fixed in source; re-test needs export |
| 5 | Fresh-learner talk is two lines, ending on "Bra?" right after the greeting | Medium (content) | Open. Needs one authored line within the lexicon |
| 6 | Leo's talk is three lines after the repeat fix | Low (content) | Open, same cause as 5 |
| 7 | Milestone notice "200 svenska ord kända" can read as a count | Low | Open, by design; wording may need changing |
| 8 | Near-miss "hennes" for "hon" is marked wrong; no hint visible in the pane | Unknown | Marked wrong on served build; intended hint not confirmed |
| 9 | Learn menu text about 6 px at 375×812; name labels overlap in a cluster; HUD text tiny | Low | Open |
| 10 | Toilet need reached empty during play; the game recorded an accident ("You did not reach a toilet in time…") | Note | Gameplay, not a defect |
| 11 | `test_body.py` baseline `NameError: gd2py` | Low | Pre-existing |

## Not done in this cycle

- Export from this tree. Godot is not available here, so every change above is source-only.
- Browser checks of the fixes (repeat rule, New topic, placement text, beginner tooltip) on the new build.
- Greeting checks at other learner states.
- Visual sweep of sinking/floating characters, prop intersections, colour and layering, flicker and text clipping at more viewport sizes.
- A decision and authored line for issues 5 and 6.

## Next action

Export the tree to the web folder. Then, in the browser: (a) one live Leo talk, expecting "Tjena! Läget?" → "Och du?" → "Bra?" with no second "Läget?"; (b) exhaust a talk and confirm "New topic" is hidden; (c) open the placement window and confirm the text no longer says "~900"; (d) one talk with a fresh learner, to see the two-line case.
