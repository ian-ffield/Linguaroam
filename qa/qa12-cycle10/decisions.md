# LinguaRoam QA cycle 10: decisions

Owner decisions are recorded here with evidence only. Nothing in this file changes an owner decision.

## Decisions I made in this cycle

1. **Brief truncated.** The attachment (16d8135d) ends mid-sentence in Segment A ("Compare the Python"). Segments B to F, the output requirements and the closing report are missing from it. I used the cycle 9 segment definitions for B to F and followed the visible text for everything else. The closing report is written as the cycle 9 record was.
2. **Web folder.** The brief's placeholder [WEB FOLDER PATH] was unfilled. I used /home/user/Downloads/linguaroam-web, which is the connected folder that holds the served build. Nothing in it was modified.
3. **Browser.** Claude's built-in browser (the Browser pane in the desktop app), as the "Preferred browser" setting says. The built-in-browser skill was read before the first browser step.
4. **Which save I played.** Save 2 is the owner's game. I played Save 1 for every test. Before anything else I pressed "Save now" on Save 2 at the start of the session, which rewrote Save 2 with the state it had loaded (no progress removed). Nothing has been saved to Save 2 since. No save has been deleted, and "Start over" was never used. Whether the game saves on its own is not verified, so Save 1's contents may have changed. Save 1 should be treated as test data. The owner's game should be left on Save 2 at the end of this pass.
5. **Source of the web build.** The served build cannot be traced to the candidate source (the cycle 9 identifiers are not visible in the pack). So browser results describe the build, not the source, until that is confirmed.
6. **C-05 colours.** The ItemList theme uses only colours already in the palette (TEXT, FIELD, BORDER, ACCENT, ACCENT_LIGHT). No new colour was added, so O-6 is not affected.
7. **Null card (R-01).** A null card is treated as "no card", which means not due, as learner_port.py already does. I did not invent a card to fill the gap, because that would change schedules.
8. **Service row results (R-02).** A null result shows nothing. Other results are shown as text with str(), which matches the old String() behaviour for everything that was not null.
9. **Scope of this pass.** Done: the baseline, two source fixes with tests, the portrait measurements (D-01), one conversation panel measurement at 390 px, the inventory and bug records. Not done: the browser walk through Segments A, B, C (except as listed), E and F; the three learner states; O-3; E-02; E-03. See progress.md.
10. **Packaging.** No version bump (VERSION is unchanged) and no export. The export gate is not met, because Godot is not installed and nothing has been browser-verified. The patch is named qa12 for this cycle, because the brief starts from the qa11 candidate.
11. **Owner questions not decided.** Low's picture size, the Sims-style settings, and the checker's sorry rule are untouched, as the brief requires.

## Owner decisions: evidence gathered this cycle

| ID | Decision (as recorded) | Evidence this cycle | Status |
|---|---|---|---|
| O-0 | Learners with zero known words get exactly two lines per talk | Not tested. The fresh (zero known words) state was not reached. | Open. Needs the fresh state. |
| O-1 | Own-line allowance can exceed the per-line budget (13 of 119 at 174 known, none near complete) | Not measured. | Open. |
| O-3 | Session new-word guard applies across talks | Not reproduced. Needs several talks in a row at the starter band, with lines per talk recorded. | Open. |
| O-4 | Portrait windows: record measurements only, do not redesign | Measured: inventory at 360, 375, 390 px (bugs.md, D-01 table); conversation panel at 390 px (D-03). Placement window not measured. No redesign. | Measurements recorded. |
| O-5 | Godot version: record the version the export used; do not change the 4.4 pin | The export used Godot 4.7.2 (PCK header at offsets 8, 12, 16 in both packs). project.godot still pins 4.4 (features "4.4", config/version 0.9.83). The pin was not changed. | Evidence recorded. |
| O-6 | Palette changes C-02 to C-04 keep the cycle 9 colours | C-05 uses the existing palette only. No palette change was made in this cycle. | Unchanged. |

## Items that must not change without the owner

- Road colour #4A4D55 (kept, decision 12 in the cycle 9 record).
- Low's picture size, Sims-style settings, the checker's sorry rule (open owner questions).
- The Godot 4.4 pin (O-5).
