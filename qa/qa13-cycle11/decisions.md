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
