# LinguaRoam QA cycle 9: owner decisions and corrections

These are product and design choices. None of them blocks this run. Each has two options and a recommended default. The default is what the candidate ships as.

## O-0. Learners under 25 known words get two lines per talk
Measured on the golden talks (fresh session per talk): at 0 and at 20 known words every talk has exactly two NPC lines, and both introduce new words. The 25-word bootstrap rule (one or two new words at a time, with pictures) causes this.
- Option A: keep. Placement is unchanged.
- Option B: allow longer talks for beginners by applying the 58-word starter rule below 25 words too. This changes the cycle 8 scope, which excluded learners under 58 known words.
- Default: A. Recorded from cycle 8.

## O-1. Own-line allowance can exceed the per-line budget
Lesson picker `pick()` lets the NPC's own line take two words more than the budget (`r.new_words.size() > max_new + 2` is skipped, and the score is reduced by 100 for each word over). Measured this cycle, one fresh talk per NPC:

| Known words | Lines over the per-line budget |
|---|---|
| 58 | 4 of 80 |
| 116 | 3 of 105 |
| 150 | 16 of 117 |
| 174 | 13 of 119 |
| 220 | 3 of 120 |
| 900 | 0 of 120 |

- Option A: keep the allowance. The NPC's own lines come with pictures and context, which help.
- Option B: cap NPC lines at the budget. Some talks get shorter, and some words no longer appear in their own lines.
- Default: A. Owner to decide.

## O-3. Session new-word guard applies across talks (now modelled in the port)
Above 25 known words, when new words make up more than 5% of the words heard in the session, the budget is zero. The port left this out until this cycle. It is now modelled, so the golden talks show what the game does.

With the budget frozen per talk (E-01), persistent sessions (one learner talking to all 20 NPCs in sequence) change 61 of 180 talks against the pristine base, a net change of 943 to 935 lines. Most changes are at the starter bands: once a session has taken in new words, later talks get fewer. The first talk of a fresh session still has four or more lines.

- Option A: keep the guard as written in lesson_picker.gd. The effect is part of the design (a per-session cap on new words).
- Option B: exempt learners under 117 known words (the fresh band) from the session ratio, so starter talks are not shortened across a session. This is a change to game code.
- Default: A. Owner to decide. The fresh-talk expectation of four lines holds for each talk's first conversation.

## O-4. Portrait windows (phone width, 375 px)
With the current stretch settings, a portrait window scales the whole canvas by about 0.29, so the conversation panel, placement window and inventory are too small to read on a phone. This is the largest open readability issue (D-01).

- Option A: redesign these three windows for a narrow layout (stacked panels, larger scale) and add geometry tests for each size.
- Option B: declare portrait unsupported for these windows and show a "use landscape" note.
- Default: A, starting with the conversation panel. Owner to decide.

## O-5. Godot version
project.godot declares "4.4" and "Forward Plus". The notes from earlier rounds say the build runs on Godot 4.7.2 with gl_compatibility (run_fast.sh runs it that way). This is logged as D-01 in the cycle notes.

- Option A: keep the 4.4 declaration and confirm it runs on 4.4.
- Option B: update the declaration and renderer to match the version that is run (4.7.2, gl_compatibility).
- Default: B, if the owner confirms 4.7.2 is the version played. Not changed in this candidate.

## O-6. Palette changes C-02, C-03, C-04
These are fixes to make contrast pass. The owner may revise the colours, provided each sign and plate still passes 4.5:1 with its ink (tools/test_contrast.py checks this).
- Default: keep the cycle 9 colours.

## Corrections to the cycle 8 notes
- The summary said `push_result` was never called, so success stayed at 0.9 and the adaptive budget (2, 1 or 0 by success) was inactive. That was wrong. conversation_panel.gd calls `Learner.push_result(ok and not used_help)` (line 897) and `push_result(false)` on the help path (line 1345), and classroom_window.gd calls it at lines 289 and 322. The success rate is live in the game. The port was the part that did not record results, and that is fixed.
- So O-2 ("wire or delete push_result") is retired. No decision is needed.
