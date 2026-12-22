# LinguaRoam QA cycle 10: progress log

Brief: the attached QA brief (cfd1). The attachment ends mid-sentence in Segment A ("Compare the Python"). Segments B to F, the output requirements and the closing report are not in the file. I used the cycle 9 definitions for B to F. See decisions.md, decision 1.

This pass is **partial**. Source fixes, tests and the portrait measurements are done. The browser walk through Segments A, B, C, E and F is not done, and neither are the three learner states. Those are listed under "Not done" below.

## Setup (done)

| Item | Result |
|---|---|
| Source package | linguaroam-0.9.83-qa11-candidate-source.zip (303 entries), the newest candidate in outputs |
| Pristine base | /tmp/qa/r33/pristine/base, extracted into an empty directory, read-only. No __pycache__ inside. |
| Scratch baseline | /tmp/qa/r33/scratch-base. 31 suites and validators, each exit code recorded (logs/baseline_exitcodes.txt). All 0. |
| Working copy | /tmp/qa/r33/work. All changes are here. |
| Scratch after | /tmp/qa/r33/scratch-after. 32 suites and validators (31 + test_card_guards). All 0. No __pycache__. |
| Python | 3.13.18; Pillow 13.0.0; fontTools 4.67.0; numpy 2.5.3 |
| Godot | Not installed. No re-export possible. Every change below is "needs re-export, not browser-verified". |
| Browser | Claude's built-in browser (Browser pane). built-in-browser skill read first. |
| Web folder | /home/user/Downloads/linguaroam-web (the owner's connected folder; not modified) |
| Engine that made the export | Godot 4.7.2 (PCK header). The pin is 4.4 and was not changed (O-5). |

## Changes (in /tmp/qa/r33/work; patch: linguaroam-qa12-cycle10.patch)

| File | Change | Bug |
|---|---|---|
| scripts/core/srs.gd | New card_of(word, fallback): returns the card only if it is a Dictionary | R-01 |
| scripts/autoload/learner.gd | due_lemmas checks `card is Dictionary`; record_reply and record_review use card_of | R-01 |
| scripts/ui/progress_window.gd | My words: a word with no card is not "review due" | R-01b |
| scripts/ui/service_window.gd | _on_row: a null action result shows nothing; other results as text, as before | R-02 |
| scripts/ui/ui_theme.gd | ItemList theme: font colours TEXT, panel FIELD, selected ACCENT_LIGHT (palette only) | C-05 |
| tools/test_card_guards.py | New: 12 source-pattern checks (11 fail on the old source) | R-01, R-01b, R-02 |
| tools/test_contrast.py | +2 ItemList checks (48 total; the old source fails the ItemList check) | C-05 |

Verification:
- test_card_guards: 12 of 12 pass on the fixed copy. On the old source 11 fail (check 1f for progress_window passes on the old source because it matches only one pattern).
- test_contrast: 48 of 48 pass on the fixed copy. On the old source the ItemList check fails.
- All 32 suites: exit 0 on scratch-after.
- The patch applies to the pristine base with `patch -p1` and reproduces the working copy exactly.
- GDScript was reviewed by reading. It was not compiled. Godot's ItemList theme names (panel, selected, selected_focus, focus; font_color, font_selected_color, font_hovered_color, font_hovered_selected_color) were checked against the Godot 4 class reference.

## Findings this pass

| ID | Status | One line |
|---|---|---|
| C-05 | Fixed in source | My words list text 1.25:1 on its row (browser, canvas sampling at 1280x800) |
| R-01 | Fixed in source | is_due called with a null card on every status refresh (console) |
| R-01b | Fixed in source | My words shows a card-less word as "review due" (source reading only) |
| R-02 | Fixed in source | String() on a null action result (console) |
| R-03 | Open | Three 404 resources on load, not identified |
| D-01 | Measured | Inventory at 360, 375, 390 px: height scales to the stretch scale, width does not |
| D-02 | Measured | Inventory width is narrower than the stretch scale at each portrait size; cause open |
| D-03 | Measured | Conversation panel at 390 px covers the right half of the screen and runs to the edge |
| D-04 | Open | Conversation header subtitle cut mid-word at 390 px |
| T-01 | Open | Inventory captions about 3.7 CSS px wide at 390 px (design question, O-4) |
| C-07 | Observed | NPC name labels very large at 390 px when the NPC is close |
| X-01 | Open | Cut-off "on!" and "e" at the left edge at 375 px, not identified |

Full table with evidence: bugs.md.

## Learner states

| State | Status |
|---|---|
| Owner's Save 2 | Played at the end of this pass (Level 2, 130/360 XP, Reviews due 0). Saved once at the start with Save now (same state). |
| Save 1 (test save) | Used for every test in this pass. Level 1, 43/120 XP, 55 words met. Not saved by this pass; whether the game autosaves is not verified. |
| Fresh (zero known words) | Not reached. |
| Mid-game | Not reached. |
| Near-complete | Not reached. |

## Owner's game left in place

At the end of the pass the playing save is Save 2 (the owner's), the viewport is at the pane's desktop size, and all dialogs are closed. The save-slots dialog still labelled Save 1 "playing now" for a moment after the switch. The status bar showed Save 2's values after the switch.

## Not done (for the next pass)

- **Segment A (learner states and NPCs).** Reach the fresh state (a new save slot or the placement test; both slots are in use, so a slot would have to be freed, which needs the owner's OK). Reach mid-game and near-complete. Play every NPC through every topic. Check the rules in play: minimum lines per state, budgets, no repeated question, no word introduced before it is taught unless gated, no cut-off, duplicated or placeholder text. Persistent session: one save, all 20 NPCs in sequence. Maja's talk. Follow-up lines for Elsa, Fatima, Ingrid and Leo. Opening lines for each NPC (generated by dialogue.gd opening()).
- **O-3.** Several talks in a row at the starter band, recording lines per talk.
- **E-02.** Above 25 known words, the picker reads the known-word count live per line.
- **E-03.** Save, quit, reload, check whether the session counters reset.
- **E-01.** Describe how the per-talk budget was observed in play.
- **C-01 to C-04.** Check each contrast fix on screen (phone badge, two shop boards, charging-station sign, home plate).
- **O-0, O-1.** Not tested (need the fresh state and the talks).
- **Segment B.** World and map. Light-blue roads (find what draws them; keep #4A4D55). Objects clipping into each other. Black text on dark grey. Flickering fonts.
- **Segment C beyond contrast.** NPC name labels (C-07 at other distances), My words after the re-export.
- **Segment D.** Placement window at every portrait size. Conversation panel at 360 and 375 px. Layout at each window size beyond the inventory.
- **Segment E.** Long sessions.
- **Segment F.** In-game controls.
- **R-03.** Identify the three 404 resources (read_network_requests on a reload).
- **Re-export.** Needed before any of the fixes can be seen running. Until then, nothing here is browser-verified.
- **Packaging.** A QA candidate zip with the patch history and these records, when the browser passes are done. No version bump; export gate not met.

## Method notes

- Canvas pixels can be read with javascript_tool (getImageData on the game canvas). The helper is lost on each reload; install it inline in each call.
- The canvas is 720x1480 at 360x740 and 780x1688 at 390x844 (DPR 2). Divide canvas pixels by DPR to get CSS px.
- Screenshots are JPEG and downscaled. Use canvas sampling for any colour or size measurement.
- The game clock runs while the game is open. Timing checks must note the clock.
- Escape closes the save dialog but not the Inventory window. Use the window's X button.
- The first screenshot after a reload can come back grey. A second screenshot after a short wait is correct.
- Resizing below 768 px also switches the pane to touch emulation. Reset with preset "desktop" when finished.
