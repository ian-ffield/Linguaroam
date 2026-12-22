# LinguaRoam 0.9.83 · QA cycle 8 (package qa10)

Base: `linguaroam-0.9.83-qa9-source.zip`. VERSION is unchanged (0.9.83).
Patch: `patches/linguaroam-qa-cycle8.patch` (apply from the folder above `linguaroam/` with `patch -p1`).

## What changed

1. **Fresh-learner talks** (brief item 1)
   - `scripts/core/lesson_picker.gd`: constants `TALK_NEW_LIMIT = 2`, `STARTER_KNOWN = 58`, `FRESH_BELOW = 117`;
     `talk_new_left(known, introduced)`; `pick()` skips any line that would exceed the talk's remaining limit
     (a hard rule; it also closes the old "own line may go two over" loophole inside that band); `score()` gates
     `min_known`.
   - `scripts/ui/conversation_panel.gd`: `open()` fixes the talk's starting known count; `_next_exchange()` charges
     the picked new words to the talk; `_context()` passes `known_count` and `talk_left`, and inside the limit treats
     words already introduced in this talk as familiar for the picker. The learner's record is not changed.
   - `data/sv/exchanges.json`: four authored follow-ups, 76 to 80 exchanges, no new words: `elsa_gillar_musik_too`,
     `fatima_har_familj`, `ingrid_hur_stan`, `leo_ar_du_har`. Each has `min_known: 58` and `after_greeting: true`, so
     it is offered only to a learner who holds the starter set and only once the talk has started.
   - Ports: `tools/learner_port.py` `talk()` and `tools/lesson_picker_port.py` mirror the above turn by turn.
     `check_port_drift()` now also checks the new GDScript lines.

2. **Narrow-screen HUD** (brief item 2)
   - `scripts/ui/phone.gd`: the phone frame and its three tabs are drawn at `PORTRAIT_SCALE = 2.0` when the window
     is portrait (aspect below `PORTRAIT_ASPECT = 0.75`). Landscape windows use 1.0, so their layout is unchanged.
   - No global scaling. Stretch settings, the text-size setting and all other windows are unchanged.

3. **Tests**
   - `tools/test_fresh_talk.py` (new, 352 checks): the limit function; four or more lines and at most two new words
     for all 20 NPCs at 58 and 116 known; the cap has teeth (without it, 20 of 20 starter talks exceed two new
     words); the authored lines are not offered to a zero-word learner; GDScript wiring.
   - `tools/test_phone_layout.py` (new, 45 checks): geometry only. Landscape at 1280x800, 1024x640, 800x528, 800x600
     and 1920x1080 gives the old positions exactly. Portrait at 375x812, 390x844 and 360x740 keeps the phone and tabs
     on screen, clear of the minimap, with no tab overlap, and a larger phone label.
   - `tools/test_opening.py`: comment only. Its four-turn check runs `talk_turns`, a zero-word model, so the four-line
     rule for the starter set is now in `test_fresh_talk.py`. No expectation changed.

## Design decision (provisional; the owner should decide)

A fresh-learner talk introduces at most two distinct new words once the learner holds the starter set (58 known words,
the first placement band), and before they have passed the second band (117 known). Within that range every starter
talk now has exactly four lines.

**Zero-word learners are exempt.** A complete beginner who skips placement, a learner who fails the first band, and a
zero-word save all have fewer than 58 known words. For them a talk cannot have four real lines with at most two new
words. A zero-word learner under the cap gets one line. So the old per-line budget is kept for them. This is the part
of the brief that is not met for brand-new players, and it is the main open decision:

- (a) Treat the first band as known for complete beginners. This changes placement semantics: a learner who said they
  were a beginner would start with 58 words marked known. Not done.
- (b) Introduce the first band as ordinary new words with a higher cap for the first days. Not done.
- (c) Accept the exception as it stands.

Placement (`placement.gd`, `placement_window.gd`) is unchanged.

## Verification

Run from the extracted package: `python3 tools/<name>.py`, plus `python3 tools/validate_data.py`.

| Command | Result |
| --- | --- |
| `validate_data.py` | Checked 80 exchanges, 287 words: OK (qa9: 76 exchanges) |
| `test_fresh_talk.py` | Checks: 352, failed: 0 (new) |
| `test_phone_layout.py` | Checks: 45, failed: 0 (new) |
| `test_learner_parity.py` | 108 checks, 0 failed (same as base) |
| `test_opening.py` | Checks: 249, failed: 0 (same as base) |
| `test_repeat_question.py` | Checks: 23, failed: 0 (same as base) |
| `test_understanding.py` | Checks: 799, failed: 0 (base 771; +28 from the four exchanges) |
| `test_context.py` | Checks: 205, failed: 0 (base 199; +6 from the four exchanges) |
| `test_intro_once.py` | Checks: 7, failed: 0 |
| `test_labels.py`, `test_wording.py`, `test_closing.py`, `test_clarify.py` | 9 / 13 / 9 / 12 checks, 0 failed |
| `test_dialogue.py` | Checked 178 talks: OK |
| `test_placement.py` | Checks: 14, failed: 0 (placement unchanged) |
| `test_body.py` | Exit 1, `NameError: name 'gd2py' is not defined`. Pre-existing and identical on the qa9 base. |

The other suites passed with the same counts as the qa9 base: activities 348, calendar 78, conversation 56, declines 120, finds 488, fishing 31, geometry 83, missions 75, plans 92, race 54, visits 64, streets (all checks passed).

Measurements from `learner_port.talk`, the turn-by-turn port:
- 58 known: 20 of 20 NPCs get four or more lines (min 4, max 4). The starter talks end at four lines, when the cap
  leaves nothing to ask ("nothing more to ask"). Without the cap, lines per talk range from 3 to 6 and 20 of 20 talks
  introduce more than two new words.
- 116 known: 20 of 20 NPCs get four or more lines, min 4, no talk over two new words.
- Each of the four authored lines is picked once, in its own NPC's starter-set talk.

Godot: not installed (`command -v godot` finds nothing). Nothing was parsed, exported or run in Godot. The GDScript
edits were checked by reading, by tab indentation, and by the drift check, which reads the source text. Treat the
GDScript as unverified until a Godot run passes.

Browser: the served build at localhost:8000 is the player's build, not this source, so no browser check covers qa10.

## Limits and open items

- **Zero-word learners**: exempt from the cap and the four-line rule (see above). Open decision.
- **Phone size is a guess**: at 375 px wide the phone's smallest label goes from about 3.5 to about 7.0 CSS pixels.
  That is better but still small. `PORTRAIT_SCALE` is the one constant to tune on a device.
- **Other windows at narrow widths are unchanged**: the conversation panel, placement window, inventory, calendar and
  the rest still draw at about 0.29 scale on a 375 px window. The phone was the only HUD element addressed.
- **Phone geometry is not visually verified**: `test_phone_layout.py` computes positions from the same formulas. It
  does not render.
- **Not verified in a browser or in Godot** (see Verification).
- **`talk_turns` is not the game's behaviour**: it marks words known within a talk. Tests that use it check the
  opener, repeat and budget rules only.
- **Own-line allowance outside the fresh band**: for learners below 58 known or at 117 and above, the picker still lets
  a person's own line go two words over the normal limit (unchanged from qa9). Inside the band the hard cap applies.
- **Pre-existing**: `test_body.py` fails standalone (see Verification).
- **Not tested live**: Maja's own talk has not been played live in qa9 or qa10.
