# LinguaRoam 0.9.83 qa9: QA cycle 7 notes

Base: `linguaroam-0.9.83-qa8-source.zip`. The VERSION constant stays 0.9.83. The patch `patches/linguaroam-qa-cycle7.patch` applies to qa8 with `patch -p1` (checked with a dry run).

## Change log (qa9 against qa8)

1. **A word is new once per talk** (source and Python mirror; defensive). `scripts/ui/conversation_panel.gd`: new `_talk_new_ids`, reset in `open()`. `_present()` exposes and pays XP only for a word's first introduction in the talk, so a repeat gets the familiar +0.05 rather than +0.25. `tools/learner_port.py` `talk()` mirrors this.
   - This is a guard, not a fix for a live defect. A search over fresh and partly known learners (known ranks 0 to 90, all 20 NPCs) found no talk in which a new word repeats.
2. **New test** `tools/test_intro_once.py` (7 checks). It checks the GDScript wiring by reading the source, and checks on the real lexicon and exchanges that no word is exposed as new twice in one talk. On the qa8 source the six wiring checks fail, so the test does detect the missing change.

Nothing else in the source changed. The qa8 changes (milestone cleanup on load, the unclear-reply move-on line) are carried unchanged.

## 1. Source and tests (no Godot in this environment)

- Full suite on this package: every test passes except `tools/test_body.py`. That failure is pre-existing (`NameError: gd2py`), it also fails on qa7, and the file is unchanged.
- Counts: activities 348, calendar 78, clarify 12, closing 9, dialogue 178 talks, finds 488, fishing 31, geometry 83, labels 9, learner parity 108, missions 75, opening 249, placement 14, race 54, repeat question 23, wording 13, intro once 7. Streets, context, conversation, declines, plans, understanding and visits also exit 0.
- No test was weakened or removed, and no expected value was changed.
- Milestone cleanup and the unclear-reply rule were verified in source and tests on qa8 (missions 75, clarify 12) and are now also checked in the browser below.

## 2. Exported build

- **Not performed.** Godot is not installed in this environment, so there is no export and no Godot parse. The GDScript edits in `conversation_panel.gd` are unparsed. Please parse and run them in Godot before relying on them.

## 3. Browser (build served at localhost:8000, debug build)

I cannot read the served files from this sandbox. The `.pck` check was inconclusive because GDScript string constants are not stored as plain text. The build's identity is therefore inferred from its behaviour. The game showed the qa8 move-on line, which exists only in qa8 source, and the qa8 milestone cleanup. So this served build contains the qa8 changes. It is not confirmed to be the qa8 zip itself.

Isolated save: the game's save is `linguaroam_save_2.json` in the `localhost:8000` origin. I backed it up first, to IndexedDB key `qa9_backup_linguaroam_save_2.json`. Fixtures were written from a same-origin helper page, so the running game did not overwrite them. The player's `127.0.0.1` origin was not opened.

- **Milestones, cleanup with no new milestone:** the saved list `[25,25,25]` with 3 known words became `[25]` on load. XP stayed at 100 and the save was rewritten.
- **Milestones, new milestone:** `[25,25,25]` with 50 known words gave one +30 (XP 100 to 130), and the list became `[25,50]`. A reload left the save unchanged: XP 130, `[25,50]`, same timestamp. No repeated reward.
- **Unclear replies:** I tested this in Leo's talk on the shared "Och du?" line, not in Maja's. The first unclear reply ("okej") got "Hmm, jag förstår inte riktigt. Kan du säga det igen?". The second unclear reply to the same line ("ja") got "Okej, det gör inget. Vi pratar om något annat.", and the talk then said "Leo has nothing more to ask right now." The question was not repeated.
- **Leo, controlled state (och and du known):** transcript "Tjena! Läget?" / bra / "Lugnt, lugnt." / "Bra?" / bra / "Bra att höra!" / "Och du?". "Läget?" and the greeting did not repeat. The target path was reached with an equivalent natural progression.
- **Narrow screens:** at 375×812 the game canvas is 375 CSS pixels wide, a scale of 0.293 from the 1280-pixel layout. Source font sizes of 12 to 22 project pixels therefore come to about 3.5 to 6.5 CSS pixels, which is illegible. At 800×528 and 1024×640 the HUD, bottom buttons and hint text were all visible; these sizes were checked by screenshot only. I changed nothing for narrow screens, because a responsive HUD needs Godot to build and verify.

## 4. Unverified or open

- **Maja's own talk** was not played live. I could not locate her on the city map quickly. The port predicts the rule for her lines: on `greet_understand` "okej" is unclear and "ja" is understood, and on `shop_look` and `shop_price` "ja" is unclear.
- **Fresh-learner requirement: not met.** The brief asks for at least four NPC lines and at most two genuinely new words per talk. The measurement (port, real lexicon): all 20 NPCs give talks of two NPC lines with four distinct new words, because the per-line budget allows two new words per line. A prototype with a strict two-word per-talk cap gave one line per talk. Closing this needs a product decision: (a) a defined starter vocabulary for "fresh", (b) fresh-friendly exchanges, or (c) keeping the per-line budget and changing the requirement. I did not change the picker's budget, because that would be a product decision.
- **Narrow-screen layout:** not implemented. A responsive HUD is the right fix, but it cannot be built or checked without Godot. Touch-target sizes were not measured.
- **Localhost-only results:** the milestone, unclear-reply and Leo checks ran on the served debug build, not on an export of this package.
