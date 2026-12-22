# LinguaRoam QA cycle 9: inventory and results

Base: the qa10 package, extracted fresh into a pristine base and never edited.
Candidate: linguaroam-0.9.83-qa11-candidate-source.zip. Not an export: VERSION is not bumped.

## Segment coverage

| Seg | Scope | Done this cycle | Not done / not verified |
|---|---|---|---|
| A | Conversation engine, every NPC and topic, three learner states (fresh, mid-game, near-complete), placement, level test and talk rules | Simulated with learner_port over 180 fresh-session talks (9 known-word states x 20 NPCs), and 180 persistent-session talks. Parity with learner.gd session counters and push_result. Four authored lines checked for gates | Played live in the engine. Maja's talk not played. Elsa, Fatima, Ingrid and Leo lines only checked statically |
| B | World and map | Not reached this cycle | Road colours, collision, draw order not checked (decision 12 keeps #4A4D55) |
| C | UI, HUD, text: contrast and glyphs | Contrast for every drawn text pair from source colours (46 checks in tools/test_contrast.py). Glyph coverage in the four bundled fonts (cmap only, not a render) | NPC name labels (Label3D, outline 10), needs bars, hints: not measured |
| D | Window sizes 800x528 to 1920x1080, portrait 360x740, 375x812, 390x844 and resizing | Derived the scale for portrait from project.godot (about 0.29 at 375 px) | No layout or screenshot checks. Geometry tests for each size not written |
| E | Stability, saves, mid-operation state recomputation | Per-talk budget frozen (E-01). Recomputation candidates read by grep (knowledge(), known_count(), allowed_new_words()) | Save and load, long sessions, memory: cannot run here. E-02 noted, not fixed |
| F | Input and controls | Static read: key map in main.gd, map and pause interplay, movement gating in player.gd, no key conflicts | Not played. No touch or gamepad test |

## Files changed (base to candidate)

| File | Change | Why |
|---|---|---|
| scripts/ui/conversation_panel.gd | `_talk_max_new` set in open(), used by _context() | E-01 |
| scripts/ui/phone.gd | badge #E53935 to #C62828 | C-01 |
| scripts/world/city.gd | two shop boards (C-02), charging brand (C-03) | C-02, C-03 |
| scripts/world/interior.gd | PLATES "home" #5B7C99 to #4F6C86 | C-04 |
| tools/learner_port.py | session counters, push_result, live ratio step, talk-start budget | P-01, E-01 |
| tools/lesson_picker_port.py | drift needles for the new GDScript lines | P-01, E-01 |
| tools/test_body.py | standalone path | TEST-01 |

## Files added

| File | Purpose |
|---|---|
| tools/test_contrast.py | 46 contrast checks read from source colours |
| tools/test_session_budget.py | 8 checks: session guard, success history, per-talk budget |
| patches/linguaroam-qa-cycle9.patch | the full cycle 9 diff from base_qa10 to work_qa11 |
| patches/linguaroam-qa-cycle9-bugs.md, -decisions.md, -inventory.md | this cycle's notes |

## Suites (work copy, exit code and counts)

| Suite | Result |
|---|---|
| test_activities | 348 checks, 0 failed |
| test_body | 20 checks, 0 failed (was rc 1 standalone) |
| test_calendar | 78 checks, 0 failed |
| test_clarify | 12 checks, 0 failed |
| test_closing | 9 checks, 0 failed |
| test_context | 205 checks, 0 failed |
| test_contrast (new) | 46 checks, 0 failed (pristine base: 5 failed) |
| test_conversation | 56 checks, 0 failed |
| test_declines | 120 checks, 0 failed |
| test_dialogue | 178 talks OK |
| test_finds | 488 checks, 0 failed |
| test_fishing | 31 checks, 0 failed |
| test_fresh_talk | 352 checks, 0 failed |
| test_geometry | 83 checks, 0 failed |
| test_intro_once | 7 checks, 0 failed |
| test_labels | 9 checks, 0 failed |
| test_learner_parity | 108 checks, 0 failed |
| test_missions | 75 checks, 0 failed |
| test_opening | 249 checks, 0 failed |
| test_phone_layout | 45 checks, 0 failed |
| test_placement | 14 checks, 0 failed |
| test_plans | 92 checks, 0 failed |
| test_race | 54 checks, 0 failed |
| test_repeat_question | 23 checks, 0 failed |
| test_session_budget (new) | 8 checks, 0 failed (pristine base: 4 failed; freeze removed: 1 failed) |
| test_streets | all street checks passed |
| test_understanding | 799 checks, 0 failed |
| test_visits | 64 checks, 0 failed |
| test_wording | 13 checks, 0 failed |
| validate_data | 80 exchanges, 287 words, OK |
| lesson_picker_port drift check | none |

Godot-side suite tests/run_tests.gd: not run (Godot not installed; network off).

## Blast radius (golden transcripts)

| Comparison | Talks | Changed |
|---|---|---|
| Fresh session per talk: work (frozen) vs pristine base | 180 | 0 |
| Fresh session per talk: work (live budget, before freeze) vs base | 180 | 88 (58: 15, 90: 16, 116: 16, 150: 18, 174: 19, 220: 4) |
| Persistent session per state: work vs base | 180 | 61 (20: 11, 58: 16, 90: 2, 116: 12, 150: 7, 174: 11, 220: 2). Net 943 to 935 lines |
| Persistent session: freeze's own effect (work vs work without freeze) | 180 | 49 (20: 12, 58: 4, 90: 5, 116: 11, 150: 11, 174: 6). Net 920 to 935 lines |

## Tools

golden.py (fresh per talk), golden_session.py (persistent per state), these live in the scratch area and are not packaged. Re-create them with the descriptions above if needed.

## Counts for the package

Previous package (qa10): 297 entries. Candidate: 297 + 6 = 303. Added: tools/test_contrast.py, tools/test_session_budget.py, patches/linguaroam-qa-cycle9.patch, and three cycle 9 notes. No entries removed; changed files keep their entries.
