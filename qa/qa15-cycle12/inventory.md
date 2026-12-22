# LinguaRoam QA cycle 11: inventory (what was seen)

Partial. The full survey (all 11 districts, every building interior, every window and menu, all 20 NPCs, three learner states) is NOT done. This file lists what was seen in this pass, and nothing else.

## Town and places seen

- Town: Solberga (boot log: 11 residents, 11 buildings).
- Torget (the town square): sign "Torget"; central fountain; hint line at the bottom of the screen.
- Konditori Kanel (café/bakery, red and white awning, red building): owner Astrid.
- Hamnen (harbour): sign "Hamnen".
- "Görans Pensionär" (guesthouse) near the fountain: label seen.
- Several shop boards and signs at the edge of the screen were visible but not read in full.
- The street to the north with a red-and-white kerb, and a grey pavement area by the harbour (Segment B questions not checked).

## Residents seen (name only; no talk unless stated)

- Astrid (Konditori owner). Talked to in Save 1: "Hej! Vad vill du ha?" (the menu offers kaffe, kanelbulle, te). Panel opened and left.
- Ingrid Granne: seen in Save 2.
- Leo (teenager on a skateboard, talks slang): seen in Save 2 and in the portrait view.
- A resident labelled "Görans Pensionär" beside the fountain (not talked to).

## Learner states reached

- Save 2: Level 2, 130/360 XP, 50 words known, 0 reviews due, 7 topics unlocked, 3000 kr. Mid-game.
- Save 1: Level 1, 43/120 XP, 10 reviews due, 3000 kr. Early (not zero-word; known count not read).
- Fresh zero-word learner: NOT REACHED.
- Near-complete learner: NOT REACHED.

## Menus and windows opened

- File menu (New slot, Save now, My character, Start over, Save slots, Quit): opened. Save slots: opened, read only.
- Inventory: opened at 390x844 and closed. Three tabs wrap inside the window (0.9.83 fix).
- Conversation panel (Astrid): opened at 390x844, left with "Leave conversation".
- Not opened: My words, Progress, Service, Placement, Phone, City map, Settings, Help.

## Layout observations at portrait (390x844, emulated)

- Conversation panel covers the right half (D-03).
- Inventory window about 238 CSS px wide (D-02).
- HUD and status-bar text small (T-02).
- Hint line and the three buttons (City map, Inventory, Phone) fit at the bottom.
- Large outlined shop sign "Konditori Kanel" at the left edge at close range (explains the X-01 "…Kanel" cut-off text; the "on!" and "e" at 375 px were not reproduced).

---------------------------------------------------------------------------
## ROUND 2 additions (brief d50e5ce6). Build: index.* re-extracted 22:43:56 UTC; same sizes; readable script strings identical to the 22:12 build; index.pck bytes differ.

### Learner states reached (part 4f: how each was reached)
- Fresh zero-word learner: Save 3, created by File > Start over > "Start over in a new save", then placement "I'm a complete beginner" -> "Starting fresh" (HUD: Level 1, 0/120 XP, 0 reviews due, 0 h 00 min). Reached this round.
- Early learner (Level 1, 43/120 XP, 10 reviews due): Save 1, from round 1. Not played this round.
- Mid-game (Level 2, 130/360 XP, 50 words known): Save 2, the owner's save. Not played this round.
- Near-complete: NOT REACHED.
- Mid-game in a test save: NOT REACHED.

### Scenes and regions seen this round
- Torget (the town square): sign "Torget · The town square" (notice on arrival); the central fountain; benches; a notice "Torget · The town square".
- Solberga Livs (grocery): red-and-white awning; shop sign "Solberga Livs"; a sign "Mat & dryck" with hours on a board; a person outside labelled "Maja, Solberga Livs" (Maja's talk not started).
- Språkcentrum (language centre): sign "Språkcentrum", not entered.
- Solberga C (train station): sign "Solberga C · Biljetter · Spår 1–3", notice "Stationen · The train station". Entered on one reload (N-07).
- Hamnen (harbour): sign "Hamnen", not entered.
- Konditori Kanel (café, Astrid): seen from outside (round 1); Astrid's opening line from round 1 ("Hej! Vad vill du ha?"). Not talked to this round.
- Cykelbana: a large road sign by the square (close range, C-07).

### NPCs seen or talked to this round
| NPC | Where | Label / role | Opening line (talk) | Talked to this round |
|---|---|---|---|---|
| Nils | Outside Solberga Livs (the square) | "Nils Turist"; "A visitor who keeps getting lost" | "God morgon!" (English: Good morning!) | Yes, two talks. Talk 1: "God morgon!" -> reply "god morgon" -> "Välkommen till Solberga!" -> "Keep talking" -> "Bra?" (English: All good?). Talk 2: "Hej! Hur är läget?" (English: Hi! How are things?) -> reply "bra tack" -> "Vad bra! Det gläder mig." (English: Good! I'm glad to hear it). |
| Leo | The station (Solberga C) | "Leo Skejtare"; "Teenager on a skateboard, talks slang" | "Hej, hej! Jag heter Leo. Vad heter du?" | Yes, opened; one line. Not continued. |
| Astrid | Konditori Kanel | "Astrid (Konditori owner)" | "Hej! Vad vill du ha?" (round 1, Save 1) | No (round 1 only). |
| Maja | Outside Solberga Livs | "Maja, Solberga Livs" | not captured | No (a click on her this round did not start a talk; not reached). |
| Ingrid Granne | The square | "Ingrid Granne"; "Curious neighbour, knows everyone" | not captured | No (seen, label read). |
| Fatima | Not located this round | "Fatima (Loves baking and fika)" (hint, Save 3 arrival) | not captured | No. |
| Görans Pensionär | The fountain area | label only | not captured | No. |

### Window and stretch settings (measured this round)
- Stretch: canvas_items, expand (project.godot). Design 1280 x 800. Desktop pane 1415 x 903 gives scale 1.105.
- Inventory box (flood fill, CSS px): desktop 991 x 704; 390 x 844 236.5 x 194; 375 x 812 218 x 186; 360 x 740 201 x 178.5. Expected widths at the stretch scale: 995, 274, 263, 253. Heights match. The width does not follow the scale (D-02).
- Conversation panel (flood fill): 360 x 740: 177 x 718, x 180.5 to 357.5 (right half).
- Character window ("Your character"): about 272 CSS px wide at 390 (estimate from screenshot).

### Build and console
- Boot log, every load this round: "LinguaRoam 0.9.83", "Godot Engine v4.7.2.stable.official.ed1daf0bf", "Emscripten 4.0.20, single-threaded, no GDExtension support", "Lexicon: 287 words, 498 word forms", "Conversations: 80", "Town: Solberga, 11 residents, 11 buildings", "Skill tree: 14 topics", "Graphics quality: Medium".
- Voice: "no built-in recordings yet"; "no voice found for 'sv'"; "Speech recognition: not set up".

### Not captured this round (carry-forward)
- All 20 NPCs (ID, location, opening lines, topics): 6 captured above; the rest not captured.
- All 11 districts and building interiors: not captured beyond the scenes above.
- Conversation data and topics per NPC: not captured.
- Mid-game and near-complete learner states: not reached.

===========================================================================
## ROUND 3 additions (QA AND REPAIR BRIEF, cycle 12)

### Build fingerprint (part 3)
- Web folder /home/user/Downloads/linguaroam-web. Served at http://localhost:8000/index.html?v=20.
- index.html 5,442 B, sha256 8c8fc6713c13d4dab7d4898ef29b10666f4a3ea07752ca3a46018c1edd718f5f, modified 2026-12-12 22:43:57 UTC.
- index.js 315,645 B, sha256 ffc3898b59fba6f5af0c02f76e5ee526cc061e65c7d2d6f4f98186876cea15c4, modified 22:43:56 UTC.
- index.pck 25,977,608 B, sha256 63c21668572e035fa423ee98b1c10cdebcb039a8911cf205e88be4f2a969bbdb, modified 22:43:56 UTC.
- index.wasm 37,902,138 B, modified 22:43:57 UTC (not hashed this round).
- Engine boot log: "LinguaRoam 0.9.83"; "Godot Engine v4.7.2.stable.official.ed1daf0bf"; "Emscripten 4.0.20, single-threaded". Lexicon 287 words, 498 forms; conversations 80; Solberga with 11 residents and 11 buildings.
- linguaroam.* set (2026-12-06, not served) untouched.

### Save slots (how each learner state was reached)
- Save 2 (owner's): found active on load. Time 00:14, Level 2 - 130/360 XP, Today 1/20 min, Total 0 h 01 min, Reviews due 0, 3000 kr. Not played this round; switched away from (see progress.md).
- Save 3 (test, zero known words): Time 00:25 at start; Level 1 - 19/120 XP; Reviews due 3; Today 0/20; 3000 kr. Boot log: "Learner: 0 words known, 3 due for review". Used for the talk prompt checks.
- Save 1 (test): not touched this round.

### NPCs and places reached this round (prompts and walk only, no talk)
| NPC | Where | Seen | Talk |
|---|---|---|---|
| Leo Skejtare ("Teenager on a skateboard, talks slang") | Torget, the square | label, prompt | not started (player walked; NPC moved) |
| Ingrid Granne ("Curious neighbour, knows everyone") | Torget | prompt "is here. Press E" | not started (E refused; NPC walked) |
| Mohammed ("Bus driver on his break, loves jokes") | Torget | prompt "is here. Press E" | not started (E moved the player to Centrum; N-11) |
- Torget: fountain, benches, flag, Språkcentrum sign, Cykelbana (round 2). Sign "Torget".
- Centrum (city centre): reached via N-11. Planters with red and yellow fruit, white fence, street lamp, tall tree. Notice "Centrum · The city centre".
- Solberga C (station), Konditori Kanel, Solberga Livs, Hamnen: not visited this round.

### Measured text (this round)
- Placeholder widths at text size 18 (FreeSerif, Pillow): old reply placeholder 293.0 px, old free-talk placeholder 302.3 px; visible field 232 to 237 px (round 2 cut on screen).
- New placeholders: "Type your answer" 126.0 px (210 px at size 30); "Say it in Swedish" 120.6 px (201 px at size 30). Limit used by the test: 225 px.
- Settings text size: 14 to 30 (settings_window.gd, SpinBox min/max). Default 18 (settings.gd).

### Not captured this round (carry forward)
- All 20 NPCs (only the three above had prompts); all 11 districts; building interiors; every window and menu (only File and Save slots were opened); My words (C-05); the portrait measures (not reopened).

## Continuation (round 4, same round folder)
- Save slots: Save 1 (not played; untouched), Save 2 (owner's save; played only at the start and end, clock shown at each switch), Save 3 (test save; Level 1, 25/120 XP at 08:03, Nils talk left open).
- Town clock: the played save's clock follows the switch after the E-04 fix (source; browser check pending on a re-export).
- NPC Nils (Torget, \"A visitor who keeps getting lost\"): greeting "God morgon! Hur är läget?" opens in free talk for a zero-word learner with 3 reviews due. No lesson task line. Measured on screen with two replies (see bugs.md N-01).
- Title bar "LinguaRoam (DEBUG)" still present (N-13).
