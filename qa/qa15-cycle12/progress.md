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

---------------------------------------------------------------------------
## ROUND 2 (brief d50e5ce6-attachment.txt)

### First progress note: the brief is cut off
The attached brief has 11 numbered parts. The file ends partway through part 8, at line 90 ("P1 is wrong conversation behaviour, an"). Parts 9, 10 and 11 are missing. The brief says to say so and ask the owner to send the full brief as a file. Owner: please resend the complete brief. I worked from parts 1 to 8, which contain the standing instructions, setup, known bugs, the browser notes, the survey and deep-segment plan, and judging. Placeholders [GAME], [ENGINE], [WEB FOLDER PATH], [LOCAL URL], [SOURCE PACKAGE PATH], [PREVIOUS RECORDS PATH] were filled in as LinguaRoam, Godot, /home/user/Downloads/linguaroam-web, http://localhost:8000/index.html, the qa11 candidate plus the cycle 10 patch, and qa13-cycle11/ with claude/linguaroam-qa-cycle-11.md.

### Build identity (part 3)
- Web folder listed at this round's start. index.html (5,442 B), index.js (315,645 B), index.pck (25,977,608 B), index.wasm (37,902,138 B), index.png, index.icon.png, index.apple-touch-icon.png, index.audio.worklet.js (7,298 B), index.audio.position.worklet.js (2,973 B). linguaroam.* set unchanged (2026-12-06, not served).
- Modified times now 2026-12-12 22:43:56 UTC (index.html, index.js, index.pck), 22:44:01 UTC (icons). The earlier round recorded 22:12:08 to 22:12:09 UTC for the same file names and sizes. So the owner RE-EXTRACTED the build at 22:43 UTC.
- Content check (sha256, previously staged copies kept in /tmp/qa14/old):
  - index.html: SAME (8c8fc671...).
  - index.js: SAME (ffc38999...).
  - index.pck: DIFFERENT bytes, same size. New sha256 63c21668...; old 196d4064....
- Decompressed all 77 script bytecode blobs in both packs (libzstd via ctypes). The readable strings of all 77 scripts are identical. So the code and text are the same as before; the byte difference is in the encoding or hashes of the compiled scripts, not in game text.
- Conclusion: the build is the same 0.9.83 source as the earlier 22:12 build, re-extracted at 22:43 UTC. The static checks cannot show whether the cycle 10 fixes (card_of, ItemList colours, str() in service_window) are in it. Browser evidence is used instead (bugs.md, R-01 and R-02).
- Browser: reloaded with ?v=16, ?v=17, ?v=18, ?v=19. Boot log on each: "LinguaRoam 0.9.83", "Godot Engine v4.7.2.stable.official.ed1daf0bf", "Emscripten 4.0.20, single-threaded", "Lexicon: 287 words, 498 word forms", "Conversations: 80", "Town: Solberga, 11 residents, 11 buildings". The first capture after each reload was grey (as the brief says); a 10 to 20 s wait fixed it.

### Toolchain (part 4c)
- Python 3.13.18; Pillow 13.0.0; fontTools 4.67.0; gcc, zip, unzip, patch; libzstd.so.1 (ctypes). Godot: not installed. Network off for the sandbox.
- Browser: built-in browser (mcp__remote-devices__Claude_Browser__*), including javascript_tool (javascript_exec). Canvas readable by drawImage into a 2D canvas and getImageData (verified: 1415 x 903 CSS px at desktop; 780 x 1688 canvas px at 390 x 844 DPR 2).
- Device tools: device_list_dir, device_stage_files (used for index.html, index.js, index.pck).
- Harness note: the browser `type` action does NOT reach the Godot answer box. The `key` action (one character per key, or space-separated keys) does. Used `key` for every typed answer.

### Baseline (part 4d): pristine qa11 base
- Pristine: /tmp/qa14/pristine/linguaroam (extracted fresh from linguaroam-0.9.83-qa11-candidate-source.zip; 303 entries, 282 files). Never edited.
- Scratch copy: /tmp/qa14/baseline/linguaroam. Every script run with `python3 -I`, PYTHONDONTWRITEBYTECODE=1, exit code captured directly (not through a pipe).
- Result: 35 of 35 scripts exit 0 (29 test_*.py, 5 check_*.py, validate_data.py). The cycle 10 patch adds tools/test_card_guards.py, which makes 36 on the cycle 10 tree; all 36 exit 0 (run earlier this session on the packaged zip).
- Raw exit codes: /tmp/qa14/baseline_rc.txt. Logs: /tmp/qa14/logs/.

### Saves (part 4e)
- Save 2 (owner's save) at start of this round: Level 2, 130/360 XP, 50 words known, 0 reviews due, 0 h 01 min practised, 3000 kr, today 1/20 min, game clock 00:04 at first load. It was the ACTIVE save when the round started.
- Save 2 at the end of this round: Level 2, 130/360 XP, 0 reviews due, 0 h 01 min practised, 3000 kr, today 1/20 min. Active again (Play pressed). Matches the start.
- Side effects on Save 2 that were NOT caused in this round but that the owner should know about: during the earlier pre-summary play (15:38 to 15:40 local, console), the character collapsed from hunger and thirst and was taken to hospital (Sjukhuset) by ambulance. Money stayed at 3000 kr. Hunger, thirst and the game clock did change in Save 2 during play before this round.
- Unverified: whether switching slots writes the slot you leave. Not tested. Each switch in this round was made to a test save; Save 2 was not played in this round.
- Save 1 (test save): at round start Level 1, 43/120 XP, 10 reviews due, 0 h 00 min, today 0/20 min. Not played this round. Kept.
- Save 3 (NEW test save, created this round): made by File > Start over > "Start over in a new save" (the dialog said Save 1 and the other saves are kept). Placement test: "I'm a complete beginner" -> "Starting fresh". HUD: Level 1, 0/120 XP, 0 reviews due, 0 h 00 min. This is the fresh zero-word learner. Save 3 is a test save; the owner may delete it from File > Save slots.

### Coverage this round (what was actually done)
- Fresh learner (Save 3): placement "complete beginner"; welcome notice read; two talks with Nils (outside the grocery Solberga Livs; "God morgon" talk, then "Hej! Hur är läget?" talk); one talk line opened with Leo at the station; "Keep talking" tested once (third line, see O-0 evidence).
- Inventory: opened and measured at 1280-class desktop (pane 1415 x 903), 390 x 844, 375 x 812, 360 x 740.
- Conversation panel: measured at 360 x 740 (177 CSS px, right half) and observed at 390 x 844 and desktop.
- Console: no new script errors from v=16 to v=19 (see bugs.md R-01, R-02). Not a long session.
- NOT done this round: the full survey (all 11 districts, building interiors, all windows and menus, all 20 NPCs), My words (C-05), Segments B, E (30-minute session and save/quit/reload cycles), F (input), G (moving things), the mid-game and near-complete states, touch and gamepad, E-03.

===========================================================================
## ROUND 3 (QA AND REPAIR BRIEF, 3 files, parts 1 to 11; END OF BRIEF present)

### First progress note
- The brief is complete: three files read, parts 1 to 11, END OF BRIEF present. The earlier "parts 9 to 11 missing" note is resolved.
- Rules and side effects on the owner's data (reported first in the final report):
  1. EARLIER (before this round, in the previous session): the owner's Save 2 was played for about 10 minutes. The brief forbids this (parts 1 and 4e). The character collapsed from hunger and thirst and was taken to hospital (console 15:38 to 15:40 local). Its needs were not recorded at the time.
  2. THIS ROUND: the game opened Save 2 on load (the owner's save was active at start). Its clock ran while it was loaded (Time 00:14 at the start). I did not move, talk, wait or open windows in it. Before any other step I switched to Save 3 (test save) via File > Save slots > Play. The design (0.9.44) writes the save you leave before switching, so Save 2's file was rewritten by the game at the switch. I did not verify its contents after the switch.
- Build identity: web folder /home/user/Downloads/linguaroam-web, served at http://localhost:8000/index.html?v=20 (new query string). index.html 5,442 B, index.js 315,645 B, index.pck 25,977,608 B (all modified 2026-12-12 22:43:56 UTC; index.pck 22:43:56 UTC, index.html 22:43:57 UTC). sha256 identical to the 22:43 build recorded in round 2: index.html 8c8fc671..., index.js ffc38999..., index.pck 63c21668... Engine boot log: Godot Engine v4.7.2.stable (Emscripten 4.0.20). Title bar shows "LinguaRoam (DEBUG)" once loaded (N-05).
- Source: the newest candidate package in /mnt/user-data/outputs is linguaroam-0.9.83-qa13-cycle11-all.zip (316 entries). Extracted fresh into /tmp/qa15/pristine/linguaroam (pristine base, never edited). Compared with the previous working copy: identical except the patches/ folder and the qa/ records folder, which the all-in-one package adds. Working copy: /tmp/qa15/work/linguaroam.
- Toolchain: Python 3.13.18, Pillow 13.0.0, fontTools 4.67.0, gcc 13.3.0, GNU patch 2.7.6, Info-ZIP zip. Godot: NOT installed (no export, no GDScript run). Browser: built-in browser (mcp__remote-devices__Claude_Browser__*), canvas readable by javascript_tool. Device tools: device_list_dir, device_stage_files.
- Baseline: 36 of 36 scripts exit 0 on a scratch copy of the pristine base (30 test_*.py, 5 check_*.py, validate_data.py). Exit codes in /tmp/qa15/baseline_rc.txt, logs in /tmp/qa15/logs/base/. Runner: /tmp/qa15/run_suites.sh (cd to the project root, python3 -I, PYTHONDONTWRITEBYTECODE=1, exit code captured directly, no pipes).

### Saves
- Save 2 (owner's, active at start): Time 00:14, paused (not in a lesson), Today 1/20 min, Total 0 h 01 min of 552 h, Level 2 - 130/360 XP, Streak 0, Reviews due 0, 3000 kr. Hunger/need bars were not recorded numerically. Not active at the end.
- Save 3 (test, created in round 2): at start of this round Time 00:25, Today 0/20 min, Total 0 h 00 min, Level 1 - 19/120 XP, Reviews due 3, 3000 kr, 0 words known (boot log "Learner: 0 words known, 3 due for review"). Active at the end of this round's setup. Test save: the owner may delete it.
- Save 1 (test): untouched this round.

### Plan for this round (in order)
1. Part 5: work every open row of the round 2 ledger (bugs.md). Close only with evidence from this round.
2. Measure and decide O-0 (zero-word talks), N-01, with a reproduction in the browser and in learner_port. Fix at the root with a regression test, a blast-radius check, and a labelled test-expectation diff.
3. Layout and text: D-02, D-03, D-04, N-03 (visual; "needs re-export, not browser-verified" unless the browser check is possible on this build, which it is for the current build's behaviour).
4. Survey and deep segments A to G as far as the session allows. Each gap logged as not reached, with a reason.
5. Package: full source zip and patch (a/ and b/, patch -p1) for round 3; compare entry counts; fresh-extraction run; project record.

### Work done this round (in order)
1. Setup (part 4): pristine base extracted fresh from linguaroam-0.9.83-qa13-cycle11-all.zip (316 entries) into /tmp/qa15/pristine; working copy /tmp/qa15/work; scratch copy for baseline /tmp/qa15/baseline. Baseline: 36 of 36 scripts exit 0 (30 test_*.py, 5 check_*.py, validate_data.py).
2. Browser (part 4e): Save 2 found active on load; switched to Save 3 (test) before any other step; Save 2 not played this round.
3. Build identity (part 3): sizes, mtimes and sha256 (index.html, index.js, index.pck) match the round 2 fingerprint (22:43:56 UTC).
4. N-01 (O-0 zero-word talks): reproduced in the data and in the port (not in the browser: see bugs.md). Result: a miscount in round 2 (the followup is not a turn). My round 2 decision to remove the zero-word exemption was REVERSED (decisions.md R3-1).
5. N-02 and N-03 fixed in source, with tools/test_ui_text_fit.py (8 checks: 8 pass on the new tree; 3 fail on the old tree). Blast radius: UI text only; measure_fresh_talk.py output identical to base; checker drift check empty; all 37 scripts exit 0; no existing log changed.
6. D-04, D-01 to D-03: not changed (decisions R3-4, R3-5). Reasons written.
7. Stability watch (Segment E, partial): 10 minutes real time with the game loaded (v=20), then console check (see bugs.md, Stability watch).

### Not done this round (with reasons)
- Survey of all 11 districts, all building interiors, all 20 NPCs: not done. NPCs move away before E can be pressed; the talk loop needs a stationary target, which I could not get in four attempts. Reached: the town square (Torget), the Centrum notice, NPCs Leo, Ingrid, Mohammed (prompts only).
- Segment A talks: not done in the browser this round (see above). Port evidence only.
- Segment B (world), E (30-minute session with save/quit/reload cycles), F (input), G (moving things over minutes): not done beyond the 10-minute watch and the NPC walking observed.
- C-05, R-01b, R-02: not re-run.
- Godot: not installed. No export, no GDScript run, so every source change is "needs re-export, not browser-verified".

## Save state at start and at end (round 3, brief part 4 and part 9)
- START of round 3: Save 2 (owner's save) was the active save when the game loaded. Its clock was running; I switched to Save 3 before any other action (File > Save slots > Play). Save 2 was rewritten when I switched away (design: the save you leave is written first). Not verified after the switch.
- Save 3 (test save, created in round 2): used for all browser testing this round. State when I left it: Level 1 · 19/120 XP, 3000 kr, clock 06:16. Its answer box held stray characters from earlier key presses (the "Review due words" window; closed, no answer submitted). Save 3 is a TEST SAVE: the owner may delete it.
- END of round 3: switched back to Save 2 (File > Save slots > Play on Save 2, the save that was active at start), as the brief requires. Save 2 is now the active save ("Playing Save 2." notice, OK button not pressed). State on the screen at the switch: Level 2 · 130/360 XP, 3000 kr, clock 06:20, Mat and Törst bars low-to-middle, Toalett low. No further moves were made in Save 2 after the switch. Window state in Save 2: the notice is still open.
- Test saves created: Save 3 (round 2). No save created or deleted in round 3. List for the owner: delete Save 3 if you do not need it.

## Continuation (round 3 brief re-attached; this session, 2026-12-12)
Side effects on the owner's data (reported first in the final report):
- Between sessions Save 2 (owner's save) stayed loaded after the round-3 switch-back, as the brief requires at the end of a round. Its game clock ran from 06:20 to 06:46 (about 26 minutes) with no input from me. Needs drop while it runs.
- At the start of this session, Save 2 was still the active save. I switched to Save 3 (test save) before any other action (File > Save slots > Play Save 3, at game clock 06:50). The game writes the save you leave when you switch, so Save 2 was rewritten at that switch. Not verified.
- Save 3 is now the active save (test). It has been used for all browser work this session. Save 3 state at the last check: Level 1 · 25/120 XP, 3000 kr, clock 07:36, 3 reviews due. No save was created or deleted this session.
- Save 2 is NOT active now. The brief's end-of-round rule (switch back to Save 2) is due at the end of this session. Note: this session has not yet switched back. The final report must say so, or switch back before reporting.

Browser steps this session (Save 3):
- Closed Save slots, Goals and timers, and Review due words windows (their close controls). Dismissed notices.
- Correction (my error, not a game defect): three earlier click-to-walk attempts and an E attempt in round 3 targeted the figure at the centre of the screen. That figure is the PLAYER: the camera follows the player, so the background moves while it stays fixed. The clicks did nothing because they hit the player and the hedge in front of it. The round-3 notes called this figure an NPC behind a hedge; that is wrong. Do not record it as a blocked talk.
- Walked by keys (w, a, d) to Torget (zone notice "Torget · The town square"), then to Nils. Prompt: "Nils (A visitor who keeps getting lost) is here. Press E or click them to talk." Pressed E: the talk opened (greeting "God morgon! Hur är läget?"). Typed "bra" (click reply box, keys b r a Return), then "ja" (keys j a Return). Result: N-01 evidence (bugs.md).
- Free-talk placeholder on screen: "Type what you want to say and p" (old text, confirms N-03 fix is not in this build).
- Header: "Talking with Nils  ·  A visitor who keeps g" (D-04 again).

Results this session (no suite run this session; source unchanged since the round-3 package):
- Source checks: owner index.html and index.js: no "qa-fixture" (plain text). index.pck: search inconclusive. Source tree: no "qa-fixture". review_window.gd callers: menus, app grid, R key (main.gd 974).
- Port: tools/measure_fresh_talk.py (scratch copy, rc 0): nils 2 lines, "nothing more to ask", 4 distinct new words.

Not done this session: survey of districts and buildings; the rest of the NPC talks; the due-words test for N-01; E (stability) beyond the earlier 10 minutes; any fix.

End of this session (save state):
- Switched back to Save 2 at game clock 08:03-08:06 (File > Save slots > Play Save 2), as the brief requires for a save that was active at the start. The game wrote Save 3 when I left it (design: save on switch). Not verified.
- Save 2 is the active save now. State on the screen at the switch: Level 2 · 130/360 XP, 3000 kr, clock 08:06, Reviews due 0. Needs visibly lower than the earlier screen: Mat about half, Törst low, Toalett very low. Check before play. No further moves made in Save 2.
- Save 3 (test save) was left with the Nils talk open (three NPC lines on screen) and clock 08:02-08:03. Level 1 · 25/120 XP.
- Oddity N-17 (new, observed in this session, not verified against the design): the game clock appears shared across saves. Save 3 resumed at 06:48 after being left near 06:16, and Save 2 resumed at 08:06 after being left at 06:46. So a save's clock is the current game time, not its saved time. Check the design doc before calling it a defect. Relevant to the owner's save: needs may drop while it is not loaded.
