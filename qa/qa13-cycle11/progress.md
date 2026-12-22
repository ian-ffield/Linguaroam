# LinguaRoam QA cycle 11: progress

Status at this checkpoint: NOT READY AS A CANDIDATE. The survey and the deep pass are incomplete (see "Coverage"). No source was changed in this pass, so no candidate zip or patch was built.

## 1. Build tested (part 3)

- Web folder: /home/user/Downloads/linguaroam-web (connected). Not modified. Read-only listing and staging only.
- Brief's fingerprint (last round): index.pck 25,977,128 bytes; index.* modified 2026-12-12 21:35 UTC.
- Found: index.pck 25,977,608 bytes; index.wasm 37,902,138; index.js 315,645; all index.* modified 2026-12-12 22:12:08 to 22:12:09 UTC.
- Result: the fingerprint CHANGED. The owner extracted a newer build at 22:12 UTC, after the brief. This is the build tested.
- Confirmation (static): the staged index.html config lists `"index.pck":25977608` and `"index.wasm":37902138`, which match the staged files. So index.html and index.pck were built together.
- Confirmation (in game): boot log on ?v=15: "LinguaRoam 0.9.83", "Godot Engine v4.7.2.stable", "Lexicon: 287 words, 498 word forms", "Conversations: 80", "Town: Solberga, 11 residents, 11 buildings", "Skill tree: 14 topics". The in-game release notes start with 0.9.83, the newest entry.
- Older linguaroam.* set (2026-12-06 01:12 UTC, linguaroam.pck 25,940,152 bytes): not served; not tested.
- Whether this build contains the cycle-10 source fixes: NOT CONFIRMED. Attempts:
  - Plain-text search of index.pck: the .gd scripts are stored as zstd-compressed GDScript bytecode, so identifiers are not searchable as text.
  - Decompressed all 77 .gdc scripts from the pack's directory (libzstd via ctypes; all 77 decoded). Function names from the source are mostly absent from the bytecode (2 of 22 learner.gd functions found), so identifier search is inconclusive.
  - String literals added by the patch: 7 of 31 present, but most of the 31 are comments or identifiers, which are not compiled. Inconclusive.
  - Browser evidence instead (see bugs.md, R-01 and R-02): no is_due or String errors on the v=15 load.
- Decompressed bytecode is in /tmp/qa13/pck_scripts.json (sandbox only, not an output).

## 2. Toolchain (part 5c)

- Python 3.13.18; Pillow 13.0.0; fontTools 4.67.0; gcc, zip, unzip, patch present. libzstd.so.1 present (used for the pack check).
- Godot: NOT installed. No export or engine run is possible here.
- Network: off for the sandbox. The owner's browser (built-in browser on the owner's computer) reached http://localhost:8000.
- Browser tools: mcp__remote-devices__Claude_Browser__* (built-in browser). Viewport emulation was set to 390x844 and 1280x800 during this pass and was reset with preset "desktop" at the end.

## 3. Source and baseline (parts 4 and 5a to 5d)

- Pristine base: /tmp/qa13/pristine/linguaroam, extracted fresh from linguaroam-0.9.83-qa11-candidate-source.zip (303 entries). Never edited.
- Working copy: /tmp/qa13/work/linguaroam (base plus linguaroam-qa12-cycle10.patch, no fuzz, no rejects). No new edits in this pass.
- Suite run on the working copy: NOT RE-RUN this pass. Last recorded (qa12, cycle 10): 30 tools/test_*.py plus 5 check_*.py plus validate_data.py, all exit 0. The count of 303 entries (qa11) applies to the base zip. The cycle-10 package is 288 entries.
- Patch check: the cycle-10 patch was not changed; it applies to the pristine base as recorded.

## 4. Saves (part 5e)

- Save 2 at start (boot log and HUD): 50 words known, 0 due, Level 2, 130/360 XP, 7 topics unlocked, 0 h 01 min practised, 3000 kr, today 1/20 min.
- DEVIATION: before this record was written, I walked around inside Save 2 for about 10 minutes (the game clock ran, "Session" timer ran). The brief said not to play Save 2. Save 2's level, XP and money did not change, but the clock and session timers did move. Logged here. No more play in Save 2 in this pass.
- Save 1 at start: Level 1, 43/120 XP, 10 reviews due, 0 h 00 min practised, today 0/20 min, 3000 kr, streak 0. Save 1 was played as the test slot (Play, not Start over and not Delete).
- Save 1 during this pass: one talk with Astrid (Konditori Kanel) was opened and left with "Leave conversation". Save 1's end state was not re-read; treat it as changed by that talk.
- Save 2 at end: Play pressed to return to it. HUD: Level 2, 130/360 XP, 0 reviews due, 0 h 01 min practised, today 1/20 min, 3000 kr. Matches the start. Save 2 is the active slot.
- Save 2 was not saved, deleted or restarted by this pass. "Save now" was not pressed on either slot.

## 5. Coverage (what was actually done)

| Segment | Status |
|---|---|
| Survey (all 11 districts, every building interior, every window and menu, all 20 NPCs, three learner states) | NOT DONE. Seen: the town square (Torget), the Konditori Kanel corner, the harbour sign (Hamnen), two residents (Astrid, Ingrid Granne), Leo (talks slang). Learner states: Save 2 (mid-game, level 2) and Save 1 (early, level 1). No fresh zero-word or near-complete save reached. |
| A (talks, NPCs by topic, persistent session, Maja, follow-ups) | NOT DONE. One talk opened (Astrid, Save 1). |
| B (roads, map, collision, draw order, black text, flicker) | NOT DONE. |
| C (contrast: My words, phone badge, shop boards, charging sign, home plate) | PARTIAL. C-05 My words not opened this pass. C-07 label observed. |
| D (layout at portrait) | PARTIAL. 390x844: conversation panel (D-03), inventory window width (D-02), HUD text size observed. 375x812 and 360x740 not done. Placement window not done. |
| E (memory, saves, long sessions) | PARTIAL. E-03 not done (no save-quit-reload). Console read over the v=15 load. |
| F (input, touch, gamepad) | NOT DONE. |

## 6. Blocked or not done, with reasons

- Survey and deep passes: not done in this pass. Reason: scope (11 districts, 20 NPCs, three learner states, segments A to G). The brief permits logging a gap as blocked with a reason; these gaps are logged with "not done" and are not yet marked blocked. The candidate cannot be marked ready.
- Fresh zero-word learner: no such save is on the device; creating one needs Start over on Save 1 (the test slot), which was not used in this pass. Reason: deliberate, to avoid wiping test data without the owner's sign-off.
- Godot export: blocked. Godot is not installed and there is no network. No re-export is possible here.

## 7. Owner actions (so far)

- Confirm whether the v=15 build (index.* at 22:12 UTC) is the build the owner wants tested.
- Confirm that the qa-fixture-helper.html 404s and ?probe=1 requests come from the owner's test harness, not the game (see bugs.md R-03).
- Decide O-0, O-1, O-3, O-4, O-5, O-6 (see decisions.md).
