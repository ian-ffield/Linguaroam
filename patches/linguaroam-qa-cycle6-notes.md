# LinguaRoam 0.9.83 · qa8 (QA cycle 6) notes

Base: the qa7 source zip (`linguaroam-0.9.83-qa7-source.zip`). The patch is `patches/linguaroam-qa-cycle6.patch`.
VERSION stays 0.9.83. Godot is not available in this environment, so no GDScript was parsed or run.

## What changed

1. **Milestone list cleanup on load** (`scripts/autoload/progress.gd` `_check_words`, `scripts/core/missions.gd`
   `announced_needs_cleanup`). A saved `words_announced` list with repeats is now written back on load, before the
   early return. It is saved only when it repeats. Saves are not edited and no XP is taken back. The fix is not
   verified live (no export); the qa7 build shows the gap, described below.
2. **Unclear-reply loop** (`scripts/ui/conversation_panel.gd` `_lesson_turn`, `_present`;
   `scripts/core/answer_checker.gd` `MOVE_ON_SV`). The first unclear reply to a line still gets the question
   (`CLARIFY_SV`, unchanged). A second unclear reply to the same line gets a short transition (`MOVE_ON_SV`), the line
   is dropped, and the next line is picked. The dropped line is already in `_visit_used`, so it is not asked again.
   Nothing is counted as a miss. Not verified live: Maja was not reached.
3. **Regression test** `tools/test_clarify.py` (12 checks, source-level). Mutant A (the counter does not increase)
   fails 2 checks. Mutant B (the second reply asks the question again) fails 1 check.
4. **Diagnostic** `tools/measure_fresh_talk.py`. It is a report, not a test. It runs the fresh-learner talk for every
   NPC and prints the lines and new words.

## Test changes (explained, nothing removed or weakened)

- `tools/test_missions.py`: +5 checks (70 to 75) for `announced_needs_cleanup` and for a repeated list.
- `tools/test_wording.py`: one existing check changed its text, from
  `var announced: Array = Missions.announced_ints(m.get("words_announced", []))` to
  `... announced_ints(saved)`, because the line changed. +2 checks (11 to 13) for the cleanup call and its place
  before the early return.
- `tools/test_clarify.py`: new.

## Verification split

**Live, in the browser** (qa7 build, served on localhost:8000; disposable save `linguaroam_save_2.json` on that
origin; the player's save on 127.0.0.1 was not touched):
- Milestones, case a: 32 known words, list with 12 repeat entries, no milestone reached. On load: no notice, XP stays
  at 44, the list stays at 12 entries. **The duplicates are not cleaned on load in qa7.** This is the gap that item 1
  fixes in source.
- Milestones, case b: 55 known words, list `[25,25,25]`. On load: XP 44 to 74 (one +30 award), list to `[25,50]`. The
  award is read from the save file; the milestone notice text was not captured in the console output.
- Milestones, case c: reload after case b. XP stays 74, list stays `[25,50]`, no new award, no repeat announcement.
- Leo: on the disposable save, the talk ran "Hej, vän!" → "hej" → "Kul att du är här!" → "Bra?" → "bra" → "Bra att
  höra!" → "Leo has nothing more to ask right now." "Läget?" never appeared. **The target opener "Tjena! Läget?" was
  not reached**, so Leo's specific path is not verified.
- Not live: Maja's unclear loop, a fresh-learner talk, narrow screens.

**Python and source**: every `tools/test_*.py` suite passes on this tree, except `test_body.py` (see below). Counts:
missions 75/0, wording 13/0, clarify 12/0, understanding 771/0, dialogue 178 talks OK, opening 249/0, learner_parity
108/0, repeat_question 23/0. The same suites give the same results on the qa7 snapshot, so there is no regression.

**Known baseline failure, not a regression**: `tools/test_body.py` fails with `NameError: gd2py is not defined` (line
14). It fails the same way on the qa7 snapshot. It was not changed.

## Fresh-learner talks (brief item 4): measured, not changed

`tools/measure_fresh_talk.py`: all 20 NPC talks from a learner with no known words stop after **two** NPC lines
("nothing more to ask"). Each line brings up to two new words, so a talk has up to four. The brief asks for at least
four NPC lines and at most two new words per talk, so the current behaviour misses both.

A scratch prototype with a per-talk budget (not in the package) reached one line at a budget of 2. Talks stayed
short up to a budget of 6. The limit is the content: almost every fresh-learner line brings in words the learner has
not met. Meeting the brief needs new fresh-friendly exchanges that reuse introduced words, and a rule for what counts
as introduced. That is content authoring and a design decision, so it was not done here. Note also that
`learner_port.expose` gives +0.25 per exposure and the known threshold is 0.5, so a word that appears in two lines of
one talk would count as known from the second. No talk in the current content hits this (measured: no repeats), but
the rule is not guarded.

## Narrow screens (brief item 5): assessed, not changed

From `project.godot` (viewport 1280 × 800, `canvas_items` stretch, `expand` aspect). These are computed, not measured:

- 375 × 812: scale about 0.29. The 1280-wide design is drawn at about 29% size. The height expands to about 2771
  design pixels.
- 800 × 528: scale about 0.63. Height expands to about 845 design pixels.
- 1024 × 640: scale 0.80, no expansion.

A responsive HUD is the better fix. It cannot be verified without Godot, so nothing was changed. The global stretch
was not changed.

## Environment notes

- On localhost:8000 the game reads `linguaroam_save_2.json`, as its boot log shows. That file was edited for the
  fixtures above (known words, announced list, XP). It is disposable and is not the player's save.
- `linguaroam_default.json` on the same origin was also edited in two early attempts. The game does not read it, so
  its contents are no longer original.
- `/mnt/user-data/uploads/linguaroam` was not modified.
