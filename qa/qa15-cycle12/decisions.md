# LinguaRoam QA cycle 11: decisions

Owner decisions are recorded here with evidence only. Nothing in this file changes an owner decision. Each has two options and the default the candidate ships. The defaults come from the cycle 9 project record (claude/linguaroam-qa-cycle-9.md). Option text for O-0, O-1, O-3, O-4, O-6 and the cycle 9 open items comes from the cycle 9 and cycle 8 records. The full cycle 9 decision file (patches/linguaroam-qa-cycle9-decisions.md) was not opened in this pass, so where a second option is not written in those records, it is marked as such.

## Owner decisions

| ID | Question | Option A | Option B | Default (ships now) | Evidence this pass | Status |
|---|---|---|---|---|---|---|
| O-0 | Learners under 25 known words get two lines per talk, both with new words. | Keep the exemption for zero-word learners (two lines per talk). | Cycle 8 option (a): treat the first placement band as known for complete beginners. Cycle 8 option (b): introduce the first band as ordinary new words with a higher cap for the first days. | Keep (Option A). | Not tested. The fresh zero-word state was not reached. Save 1 (Level 1, 43/120 XP, 10 reviews due) and Save 2 (50 known) are both above zero. | Open. Needs the zero-word save. |
| O-1 | The NPC's own line may exceed the per-line word budget by up to two words. | Keep the two-word allowance. | Remove the allowance (the cycle 9 record does not write option B out; it is in the decision file I did not open). | Keep the allowance. | Not tested. Cycle 9 measured 13 of 119 lines over budget at 174 known, 16 of 117 at 150, 0 of 120 at 900. | Open. |
| O-3 | The session new-word guard applies across talks. | Keep the guard as written (default). | Option B exempts learners under 117 known words (cycle 9 record). | Keep the guard as written. | Not reproduced. Needs several talks in a row at the starter band, with lines per talk recorded. | Open. |
| O-4 | Portrait windows: redesign them, or declare portrait unsupported. | Redesign the conversation panel first (default). | Declare portrait unsupported for these windows (cycle 9 record). | Redesign the conversation panel first. | Re-observed this pass: the conversation panel covers the right half at 390 px (D-03 reproduced, conversation_panel.gd:125 to 126). The inventory window is about 238 CSS px wide at 390 px (D-02). The cause of the inventory width is only partly located (inventory_window.gd:67 to 69, min_size at :47). No layout was changed. | Measured. Decision open. |
| O-5 | The Godot pin (project.godot declares 4.4) against the export version. | Update the declaration to 4.7.2 (default, per the cycle 9 record: "update the declaration if 4.7.2 is the version played"). | Keep the 4.4 pin and treat 4.7.2 as the export version only. | Update the declaration to 4.7.2. | The boot log says "Godot Engine v4.7.2.stable" and "Emscripten 4.0.20", so 4.7.2 is the version played. The pin was not changed in this pass. | Evidence recorded. Decision open. |
| O-6 | Palette changes C-02 to C-04 may be revised if each sign still passes 4.5:1 with its ink. | Keep the cycle 9 colours (default). | Revise a colour if its sign still passes 4.5:1 (cycle 9 record). | Keep. | C-05 (cycle 10) uses existing palette colours only. No palette change this pass. | Unchanged. |

## Cycle 9 open items (owner questions, not decided)

| Item | Recorded options | Status |
|---|---|---|
| Low's picture size | The project record does not write options for this item. | Not decided. The owner must supply the options. |
| Sims-style settings | The project record does not write options for this item. | Not decided. The owner must supply the options. |
| The checker's sorry rule | The project record does not write options for this item. | Not decided. The owner must supply the options. |

## Decisions I made in this pass

1. **Build tested.** The owner's index.* files at 22:12 UTC were tested, not the brief's 21:35 UTC fingerprint. Reason: the fingerprint differs and the in-game version is 0.9.83. Recorded in progress.md section 1.
2. **Save 2 was walked before this record.** The brief said not to play Save 2. Logged as a deviation in progress.md section 4. No further play in Save 2.
3. **Save 1 was the test slot.** Opened with Play (not Start over, not Delete). Left with a talk open. Save 2 was made active again at the end.
4. **No candidate package this pass.** No source changed, so the package would equal the cycle 10 tree. The candidate is not ready (survey and deep passes not done). No linguaroam-0.9.83-qa13-candidate-source.zip or linguaroam-qa13-cycle11.patch was built.
5. **pck identifier check is inconclusive.** The compiled scripts were decompressed to check whether the cycle 10 fixes are in the build. Identifier and string checks could not settle it, so the browser evidence (R-01, R-02) is used instead, with the caveat in bugs.md.
6. **R-03 closed as a harness artefact.** The 404 URLs are not in the game's own files. The owner should confirm the harness.
7. **O-4 not decided.** D-03 is reproduced and its cause is located (conversation_panel.gd:125 to 126), but the fix needs a layout choice. Left for the owner.
8. **Viewport reset.** Preset "desktop" was used at the end.

---------------------------------------------------------------------------
## ROUND 2 (brief d50e5ce6). Owner decisions: new evidence only. Defaults kept.

| ID | Default (kept) | New evidence this round | Status |
|---|---|---|---|
| O-0 | Learners under 25 known words get two lines per talk, both with new words. | Save 3 (zero words, placement "complete beginner"): talk with Nils gave THREE NPC lines in one talk: "God morgon!", "Välkommen till Solberga!", then "Bra?" after "Keep talking" (N-01). The code keeps the zero-word exemption: test_fresh_talk.py says the fresh cap does not apply to fewer than 58 known words, and talk_new_left(0, 0) == 9999 (lines 13 and 73). So the implemented rule and the recorded default disagree. | OPEN. Options: (A) keep the zero-word exemption as the code has it (no line cap for zero-word learners; the default text would be updated to match); (B) enforce two lines per talk for under-25 learners, so "Keep talking" starts a new talk at that point. Default: keep (two lines per talk), as recorded. Not changed. |
| O-3 | The session new-word guard applies across talks. | Two talks with Nils in one session (zero words): the second talk showed no red new-word highlight (talk 1 showed red on "God morgon" and "Bra"). Not enough talks to test the guard. | OPEN. Needs more talks at the starter band. |
| O-4 | Redesign the conversation panel first. | Portrait layout evidence: conversation panel 177 CSS px wide at 360 (right half, x 180.5 to 357.5), and right half at 390. Inventory box 201 x 178.5 at 360, 218 x 186 at 375, 236.5 x 194 at 390, identical to round 1. Character window about 272 CSS px at 390 (estimate). | OPEN. Owner decides (A) redesign the conversation panel first (default) or (B) declare portrait unsupported for these windows. |
| O-5 | Update the project declaration to 4.7.2 (the version played). | The boot log says "Godot Engine v4.7.2.stable" and "Emscripten 4.0.20" on every load this round. project.godot still reads config/features "4.4". Not changed. | OPEN. Owner decides (A) update to 4.7.2 (default) or (B) keep 4.4 and note 4.7.2 as the export version. |
| O-6 | Keep the cycle 9 palette. | No palette change this round. | Unchanged. |

### New owner decision (O-7): debug aid in the placement test
- Question: the placement window shows a "Debug: typed 'she'" button in this build (N-05).
- Option A: keep it in QA builds, and remove it before a player build. (Default.)
- Option B: remove it now.
- Default: keep (Option A). Not changed. The owner decides.

### Cycle 9 open items (not decided; no option text in the project record)
- Low's picture size; Sims-style settings; the checker's sorry rule. Unchanged. The options text is not in the project record, so the owner must supply it.

## Decisions I made in this round (process)
1. Brief cut off. Parts 9, 10 and 11 are missing from the file. Logged in the first progress note; the owner is asked to resend the full brief. I worked from parts 1 to 8.
2. Build identity. The owner's build was re-extracted at 22:43:56 UTC. index.html and index.js are identical to the 22:12 copies; index.pck bytes differ, but its readable script strings are identical in all 77 scripts. Treated as the same 0.9.83 source. Whether the cycle 10 fixes are in it is still open; the browser is the evidence.
3. Test save. Save 3 was created with File > Start over > "Start over in a new save" (the game keeps Save 1 and the other saves). Save 3 is a test save. The owner may delete it.
4. Owner's save. Save 2 was active at the start and is active at the end. It was not played in this round. Switching slots from Save 2 may write Save 2 (the game's behaviour); the switch itself is recorded as a risk.
5. Input. The `key` action is used for typing in the answer box, because the `type` action does not reach it (harness behaviour, not a game defect).
6. R-03 closed as not a game defect (round 1 evidence, not rechecked).
7. Fixes. No source fix was made this round. The candidate is not ready (survey, deep passes, and part 5 rows are not complete). No new package was built.

---------------------------------------------------------------------------
## ROUND 2, PART 2: decisions taken on the owner's instruction "use your best judgement for all" (2026-12-12)

These are Claude's decisions, made because the owner asked for them. The owner can overturn any of them. No game source changed. No project-record value (colour, constant, wording) changed. Where a decision needs a code change, the change is listed as the next package item, not made.

Correction: my earlier note said the option text for the cycle 9 items was not in the project record. That was wrong. The options are in claude/linguaroam-qa-cycle-9.md (O-0 to O-6, decided list) and claude/linguaroam-design-and-roadmap.md items 16 to 18 (Sims-style settings, Low's picture size, the checker's sorry rule).

| ID | Decision | Reason | Implementation status |
|---|---|---|---|
| O-0 | Keep two lines per talk for learners under 25 known words. Apply it to zero-word learners too; the zero-word exemption is removed. | The owner's default is two lines per talk. The only part that breaks it is the zero-word exemption (test_fresh_talk.py asserts talk_new_left(0, 0) == 9999). The cycle 8 record calls that exemption a part of the brief that is not met for brand-new players. Save 3 (zero words) got three NPC lines in one talk (N-01). | NOT MADE. Next package: lesson_picker.gd and conversation_panel.gd (the Keep talking path), test_fresh_talk.py updated to match, then a Godot run and a browser check. |
| O-1 | Keep the two-word allowance on the NPC's own line. | Measured in cycle 9: 0 of 120 lines over budget at 900 known; 13 of 119 at 174 known. The allowance only matters in the middle bands. | No change needed. |
| O-3 | Keep the session new-word guard across talks, with no exemption under 117 known. | An exemption under 117 would switch the guard off for the learners it is meant for. Not yet tested in play: needs two or more talks in the starter band. | No change. Browser test pending (inventory, part 4 of the brief). |
| O-4 | Redesign the conversation panel first. Portrait is supported. | The brief's rows D-01 to D-04 are in scope, and the cycle 10 phone change shows portrait is wanted. conversation_panel.gd lines 125 to 126 fix the panel to the right half; that is the first fix. The inventory width (D-02) is the second. | NOT MADE. Next package, with a re-export and portrait checks at 360, 375, 390. |
| O-5 | Update the project declaration to 4.7.2 in the next source package. | The cycle 9 default says update it if 4.7.2 is the version played. The boot log shows 4.7.2 on every load this round, so the condition is met. | NOT MADE. project.godot can be checked only by a Godot run, and Godot is not installed here. Do it with the 4.7.2 re-export. |
| O-6 | Keep the cycle 9 palette. | No evidence against it. | No change. |
| O-7 (new) | Keep the "Debug: typed 'she'" button in QA builds. It must be removed before a player build. | It is useful for QA. A player build must not show it. | No change. Ship-blocker for the player build. |
| Low's picture size | Keep Low as it is. Players can raise the 3D picture size (40% to 100%) themselves. | Low's purpose is a good frame rate on weak machines, and the cycle 9 note says it holds one. Jagged edges are the cost of that. The slider already covers the rest. | No change. |
| Sims-style settings | Do not build now. | Each setting shown must do something. Several would have no effect (for example, uncompressed textures do not apply to a procedural game). A roadmap item, not for this round. | No change. |
| Checker sorry rule | (1) A clear "nej" without "förlåt" stays wrong. (2) The 0.9.66 reply "nej, men jag bor har bara tre månader sedan" stays wrong and is not added to the accepted list. (3) The grammar note already in 0.9.66 (yes/no mix-up, typo fix) stays. | (1) The lesson asks for the apology, and the feedback names the missing word. That is the designed behaviour from 0.9.64. (2) The reply has a wrong form ("har" for "här") and an extra word; adding it would be a content change for the owner, and round 25 found the talk cannot tell valid unmodelled speech from nonsense. (3) Already in place. | No change. |
| Build under test | The owner's build of 22:43:56 UTC (index.pck 25,977,608 bytes). | It is the build the owner put in the web folder. | Recorded. |
| R-03 (qa-fixture-helper 404s) | Closed as a test-harness request, not a game defect. | The URLs are not in index.html or index.js (round 1). | Recorded. The owner can confirm. |
| Save 3 (test save) | Kept. Not deleted. | Deleting a save is permanent, and the owner should choose that. It is one click in File > Save slots. | Recorded. |
| N-02 (wording: Keep talking) | The task line ("«Keep talking» brings a new topic.") does not match the button, which adds the next line in the same talk. The button tooltip is the accurate text. | Behaviour in code: the button calls _next_exchange, which adds a line. | NOT MADE. Next package: change the task line in conversation_panel.gd (line 1250). Project-record wording is not changed here. |
| Brief parts 9 to 11 | Not decided: their content is missing from the file. | | Owner to resend the brief. |
| Re-export | Not made. | No Godot here. | Needed after any source change in the next package. |

Summary of this part: no source change, no project-record change, no re-export. The next package items, in order: (1) O-0 zero-word cap; (2) O-4 panel anchor and inventory width; (3) O-5 declaration to 4.7.2 with the 4.7.2 re-export; (4) N-02 task line; (5) O-7 debug button removed for the player build.

===========================================================================
## ROUND 3 (QA AND REPAIR BRIEF, cycle 12). Design calls, options, reasons, reversal.

### R3-1. REVERSAL of my decision on O-0 (zero-word talks), made in round 2 part 2 on 2026-12-12 [REVISED in round 4: see the end of this file]
- What I had decided: remove the zero-word exemption so that zero-word learners get two lines per talk through the per-talk word cap.
- Why that was wrong: the premise was a miscount. In round 2 I recorded Save 3's talk with Nils as three NPC lines ("God morgon!", "Välkommen till Solberga!", "Bra?"). The data (data/sv/exchanges.json) shows that "Välkommen till Solberga!" is the `followup` of exchange `greet_morning`, not a separate line; "Bra?" is exchange `open_bra`. So the talk is two exchanges.
- Evidence this round: tools/measure_fresh_talk.py on the base and on the changed tree gives 2 exchanges for all 20 NPCs at zero known words ("nothing more to ask"); the two outputs are identical. The zero-word exemption (talk_new_left(0, 0) == 9999) is not what limits the talk length; the length comes from the per-line word budget (allowed_new_words: 1 or 2 new words under 25 known) and the picker's score threshold.
- Decision: O-0 Option A (the owner's default, recorded in cycle 8 and 9): learners under 25 known words get two lines per talk. The game does this. No code change.
- Options I rejected: (B) remove the zero-word exemption so a per-talk cap of two new words applies to zero-word learners. Rejected because it changes which lines a complete beginner can hear, not the line count the O-0 record describes, and no measured problem supports it.
- Reversal: none needed. If the owner wants longer talks for beginners, that is cycle 9 O-0 Option B (apply the 58-word starter rule below 25 words too).
- Status: N-01 closed as not a defect (round 2 miscount). The browser recount was not achieved this round (see bugs.md N-01).

### R3-2. N-02: the free-talk task line named the wrong button
- Problem: in free talk the button under the answer is "New topic" (conversation_panel.gd, the phase "talk" branch of the button update sets `_next_btn.text = "New topic"`), but the task line said «Keep talking» brings a new topic.
- Change (source only): the task line now reads «New topic» brings something new to answer. Other wording unchanged.
- Options considered: (a) name «New topic» as above (chosen; it is the button on screen in free talk); (b) name «Keep talking» with "gives the next line" (rejected: «Keep talking» is shown only after a lesson answer, not in free talk).
- Reversal: restore the old string. The test tools/test_ui_text_fit.py then fails on purpose.

### R3-3. N-03: the answer-box placeholders were cut mid-word
- Problem: the placeholder text is wider than the field. Measured with FreeSerif at the default text size 18: the old lesson placeholder is 293.0 px and the old free-talk placeholder is 302.3 px. The field shows about 232 to 237 px (the cut-off observed on screen: "Or type your answer here and pre", 236.5 px). The text size can be set from 14 to 30 (settings_window.gd), so the cut gets worse at larger sizes.
- Change (source only): lesson and reply placeholders "Or type your answer here and press Enter" becomes "Type your answer" (2 occurrences). Free-talk placeholder "Type what you want to say and press Enter" becomes "Say it in Swedish" (2 occurrences). Each new text is ≤ 126 px at size 18 and ≤ 210 px at size 30, under the 225 px limit at every size.
- Options considered: (a) short text that fits at every size (chosen); (b) keep the long text and widen the field (rejected: the field sits in a row that wraps, so a wider field changes the layout of the whole reply row, which is a visual change needing a re-export); (c) keep the long text and accept the cut (rejected: a visible readability defect, P2).
- What is lost: "or" and "press Enter" are no longer in the placeholder text. Enter still submits (text_submitted is connected in conversation_panel.gd). The reply field has a tooltip with the same meaning as before.
- Reversal: restore the old strings. The test then fails on purpose at every size.

### R3-4. D-04: header subtitle cut mid-word, NOT changed this round
- Problem: conversation_panel.gd sets `_title.clip_text = true` (line near 146). The owner's 4.7.2 build cuts the subtitle mid-word with no ellipsis (observed round 2).
- What the engine docs say: the fetched 4.4 class page did not return its property list, so I could not confirm from the pinned version which property draws an ellipsis. The search snippets list `clip_text` and `ellipsis_char` ("Ellipsis character used for text clipping") for 4.4, and a `text_overrun_behavior` property on later pages. Neither is verified for 4.7.2, and the game cannot be run here.
- Options (for the owner or the next package with Godot): (a) set text_overrun_behavior to trim with an ellipsis, if the 4.7.2 class reference has it; (b) rely on clip_text with ellipsis_char, if a Godot run shows an ellipsis; (c) let the role wrap to a second line (layout change).
- Default I would choose after a Godot run: (a) or (b), whichever shows an ellipsis at 360 px width. Not decided by guess.
- Status: OPEN, with reason.

### R3-5. D-01 / D-02 / D-03: portrait windows, NOT changed this round
- O-4 default (redesign the conversation panel first; portrait supported) is still the decision. It needs a camera framing change (the NPC is framed on the left half) and a Godot run. No change made without a run.
- Status: OPEN, with reason. Next package: conversation_panel.gd lines 125 to 126 (anchor_left 0.5) and inventory_window.gd open() size formula.

### R3-6. Unchanged decisions (rechecked this round)
- O-1 keep the two-word allowance (cycle 9 measurement).
- O-3 keep the session new-word guard as written. Browser test not achieved this round.
- O-5 declaration stays 4.4 in source until the 4.7.2 re-export (no Godot here to check project.godot).
- O-6 palette kept.
- O-7 debug button kept in QA builds; to be removed for the player build.
- Cycle 9 items: Low's picture size (keep Low; the player can raise the 3D picture size), Sims-style settings (not built), checker sorry rule (unchanged). Options are in claude/linguaroam-qa-cycle-9.md and claude/linguaroam-design-and-roadmap.md items 16 to 18. This is the correction to round 2, which said the option text was missing.


## ROUND 4 (continuation of the round-3 brief; same round folder, not renumbered)

### R3-1 REVISED (round 4): the O-0 "two lines per talk" default is not confirmed by the screen
- Round 3 kept O-0 Option A on the strength of the data and the port (two exchanges per talk, measure_fresh_talk.py, rc 0).
- Round 4 measured the same talk on screen. Save 3, zero known words, Nils: the panel went straight into free talk; three NPC lines appeared after two replies; no "nothing more to ask" message (bugs.md N-01). The screen and the port disagree, and the brief says the screen is the evidence.
- So R3-1's claim is withdrawn: the screen does not show two lines per talk for this learner. O-0 stays as the owner's default (it is the owner's rule, recorded in cycle 9), but the game does not yet match it on screen.
- Options: (a) make the free-talk path follow the O-0 cap for under-25 learners; (b) change the port and the O-0 wording to say free talk is open after the greeting; (c) keep both and wait for the owner's answer.
- Reasoning for not choosing (a) or (b) now: I have one talk on screen. The likeliest cause is the reviews-due state (Save 3 has 3 reviews due; the port's fixture has none), which would make (a) and (b) the wrong fix if it is the cause. So (c), with the next step below.
- Reversal: none needed (no code changed for N-01).
- Next step: run tools/learner_port.py with Save 3's three due words, and play two more zero-word NPCs on screen (the port says every NPC ends at two lines).

### R4-1 N-15 (review window) is explained, not changed
- The Review window opens from the menus, the app grid and the R key only (main.gd:974, 1188, 1192, 1633; review_window.gd start()). No automatic caller found. Decision: no code change; record the explanation. Reversal: none. If it reappears with no key press, reopen N-15 with a log of the input sequence.

### R4-2 R-03 (qa-fixture-helper.html 404s) narrowed, not closed
- The owner build's index.html and index.js (plain text) and the source tree do not mention the file. index.pck was searched, but the search could not show a known string, so it is inconclusive. Decision: no code change; the owner confirms the requester before closing. Reversal: none needed.

### R4-3 E-04 (town clock after a save switch): fixed by setting the world hour on every switch
- Options: (a) set world.day_hour = Progress.clock_hour in _switch_slot (chosen: one line, the same rule the game already uses at start, main.gd:156); (b) stop _update_sky writing Progress.clock_hour and read the saved hour only at start (rejected: the save would then never record the time played in the session); (c) save the world hour into the slot before switching and restore it after (rejected: more state, same result as (a)).
- Reasoning: the 0.9.76 rule is that a save carries on at its own saved hour; (a) is the smallest change that makes the switch follow that rule.
- Visible change: a new game started from the Save slots window now starts at 10:00, the default in progress.gd (clock_hour 10.0). Before the fix it started at the previous save's hour. This is the design's default for a new game, so I kept it. Reversal: delete the one line in _switch_slot (main.gd); the test then fails on purpose.
- Owner check: confirm the new-game time is 10:00 as intended.

