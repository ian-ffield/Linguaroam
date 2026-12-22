# LinguaRoam round 27: context-dependent, elliptical replies

Status: implemented and checked with the Python port and the test suites. Godot was not run in this sandbox, so the GDScript changes have not been parsed or executed by the editor. The in-game version string (scripts/main.gd, project.godot) still says 0.9.73; it was not bumped.

## Request

The NPC Leo asks "Kan du åka skateboard?" and the learner answers "Bara cykel." The learner means "I can only ride a bicycle". The NPCs did not understand, and the reply was "Hmm, jag förstår inte riktigt. Kan du säga det igen?". The fix had to work for every NPC and every dialogue path that uses the shared conversation system, not for this one example.

## Root cause

- Lessons: answer_checker.gd `_meaning` understands an answer only when it shares words with the reply or is a plain yes or no. "Bara cykel." is neither, so it came back `unclear`.
- Free talk: dialogue.gd had no way to read a fragment against the question the NPC had just asked. The lesson path sets `_st["pending"]` to an empty dictionary, so a limited fragment became unknown or topic moves.
- The lesson's only reaction to a limited answer was the exchange's followup ("Jag kan lära dig!").

## General solution

One shared reader, `scripts/core/context_reply.gd` (pure functions, plain GDScript subset, no autoloads). It reads a fragment against the NPC's last yes/no question. The question's verb and subject are borrowed; the limit word and the new word take the place of the asked word.

Readings (`kind`):
- `no`: a limit to a different word where the question asks about ability or liking (kan, vill, ska, får, gillar, tycker, älskar, orkar). "Bara cykel." to "Kan du åka skateboard?" is no, and only a bike.
- `limit`: the same limit for a question without an ability verb ("Har du familj här i Sverige?" "Bara mamma.").
- `yes`: a yes with a time or place ("Bara på lördag"), a degree ("Bara lite", "Ibland"), or the question's own word ("Bara skateboard").
- `unclear`: shaped like an answer but not clear. A bare limit ("Bara."), a limit on a verb ("Bara sjunger."), "Också cykel.", "Ja, bara cykel." to an ability question, a bare noun ("Cykel."), "Kanske bara cykel.".
- `""`: not an elliptical answer; the usual rules decide.

A fragment is never read this way when it contains a subject ("Jag bor bara här."), a determiner ("Bara en kaffe, tack." is an order), or an unsure word. Verbs are recognised from the lexicon's part-of-speech data (`Content.verb_forms`), so no per-word lists are needed.

Callers:
- answer_checker.gd: the reader runs once per check, for non-strict exchanges only. The extras rule does not count an elliptical or unframed-verb fragment as a plain answer with extra words (this closes the round-26 leak where "Nej, katten sjunger." and "Blåbär sjunger nej." counted as alt). `_unmodelled_verb` asks about a game verb that neither the question nor the replies contain. The meaning branch uses the reader's kind before `_meaning`, and an understood result carries the limit.
- conversation_panel.gd: `_talk_ctx` and `_check_opts` pass the verb forms; `_present` records the question line in `last_question_sv`; `_detail_reaction` gives the limit reply; a limited answer gets the acknowledgement before the exchange's followup; `declined` needs an empty detail word.
- dialogue.gd: `_context_moves`, the first step of `respond`, maps topic, unknown, yes, no and ack moves on an elliptical fragment to `lim` or `unknown` moves. `_handle` gains `lim`.
- content.gd: `verb_forms`, built from lexicon entries whose part of speech is verb.
- tools/checker_port.py: ports the reader, the two helpers and the limit field. `check_port_drift()` now also compares the reader's word lists and numbers, the helper functions, and the preloads.

## Files changed (against round 26)

- scripts/core/context_reply.gd (new)
- scripts/core/answer_checker.gd
- scripts/core/dialogue.gd
- scripts/autoload/content.gd
- scripts/ui/conversation_panel.gd
- tools/checker_port.py
- tools/test_visits.py (the lesson mirror passes the verb forms, as the game does)
- tools/test_context.py (new regression suite)

## Behaviour checked

Lesson, exchange leo_skate ("Kan du åka skateboard?"):
- "Bara cykel." and "Bara cykel" are understood as no, cykel.
- "Nej, bara cykel." is understood as no, cykel.
- "Ja, bara cykel." is unclear (asked about).
- "Bara lite." and "Ibland." are understood as yes. "Bara på lördag." is understood as yes, på lördag. "Bara skateboard." is understood as yes.
- "Cykel.", "Bara.", "Kanske bara cykel.", "Också cykel." are unclear.
- "Bara sjunger.", "Blåbär sjunger mig.", "Nej, katten sjunger.", "Blåbär sjunger nej." are unclear.
- "Jag åker cykel." is unclear, as in round 26 (its own subject, so not read against the question).
- Unchanged: "Nej.", "Nej tack.", "Ja, gärna!", "Nej, tyvärr.", "Bara en kaffe, tack."

Free talk, for erik, astrid, maja, viktor and elsa (the same reader):
- "Bara cykel." and "Nej, bara cykel." are answered "Okej, då bara «cykel»." and understood.
- "Cykel." and "Bara sjunger." ask what was meant. "Jag åker cykel." keeps the round-26 topic reply.
- "Har du familj här i Sverige?" with "Bara mamma." is answered "Okej, bara «mamma»."
- "Vill du ha kaffe?" with "Bara te." is answered "Okej, då bara «te»." With "Ja, bara lite." it is "Okej, bra!". With "Ja, bara te." the engine asks back (see known limits).
- Shop orders ("Kaffe, tack.", "Jag vill ha en kaffe, tack.", "Ja, kaffe tack.", "Nej, tack.") are unchanged on every NPC.

Wider effect, measured against the round-26 tree:
- Lessons, all 72 exchanges times 26 fragments (1872 checks): 36 exchanges change verdict. Every change is an elliptical fragment, or a nonsense sentence that is now asked about rather than counted. No plain answer changes. No strict drill changes.
- Free talk, 80 cases: 33 change, all of them elliptical fragments.

## Tests (round-27 tree)

- tools/test_context.py: 195 checks, 0 failed (new)
- tools/test_dialogue.py: 178 talks OK
- tools/test_understanding.py: 743 checks, 0 failed
- tools/test_visits.py: 64 checks, 0 failed
- tools/test_plans.py: 92 checks, 0 failed
- tools/test_declines.py: 120 checks, 0 failed
- tools/test_conversation.py: 56 checks, 0 failed
- tools/test_missions.py: 66 checks, 0 failed
- tools/test_finds.py: 488 checks, 0 failed
- tools/test_fishing.py: 31 checks, 0 failed
- tools/test_race.py: 54 checks, 0 failed
- tools/test_calendar.py: 78 checks, 0 failed
- tools/test_streets.py (holds the traffic-mirror checks): all passed
- tools/test_activities.py: 348 checks, 0 failed (345 on round 26; the three extra checks are existence checks for the new `context_reply.gd` preload in the three touched files)
- tools/test_geometry.py: 83 checks, 0 failed
- check_call_types: 0 mismatches
- check_glosses: every NPC word has a meaning
- check_names: 0 duplicates
- check_placement: OK
- check_rooms: OK (19 rooms, 118 builds)
- validate_data: OK (72 exchanges, 287 words)
- checker_port drift: port matches answer_checker.gd and text_util.gd
- tools/test_body.py: fails with NameError gd2py, as before (known baseline; exit 1)

## Known limits (not fixed in this round)

1. No semantic categories. A limit to any known or unknown noun is read as a limit. "Bara cykel." to "Vill du ha något att äta?" is read as "no, only a bike". "Ja, bara cykel." to "Pratar du svenska?" is understood as yes, cykel. A fix needs a category per noun in the lexicon.
2. Unknown verb forms are read as nouns. "Bara springer.", "Bara simmar." and "Bara cyklar." are understood as limits to an unknown word, and the reply echoes that word back, so a misreading is visible. Known verb forms ("sjunger", "åker") are asked about instead. A fix needs part-of-speech data for the whole vocabulary.
3. Only yes/no questions are read. Questions that start with a question word ("Vilken sport gillar du?") are not.
4. Clarification wording in free talk is the NPC's existing fallback. It varies: "Hur menar du?", "Hur då?", and "Vill du köpa något?" for the shopkeeper. The question is asked, but its wording is not specific to the fragment.
5. A limited answer to a non-ability question ("Bara cykel." to "Lyssnar du på musik?") counts as understood. Conversation exchanges are not drills, so this is intended.
6. Godot was not run. The GDScript changes are checked by the Python port, the transpiler used by the free-talk tests, indentation and bracket checks only.

## Baseline items (reported, not changed)

- tools/test_body.py fails alone with NameError: gd2py.
- The five stale traffic-mirror failures from earlier notes did not reproduce on this tree: tools/test_streets.py passes.
- validate_data passes on this tree (it failed earlier only because the uploads tree lacked assets/pictures).

## Naming and delivery

The zip is linguaroam-0.9.74.zip, following the 0.9.xx naming set in this round. This patch and these notes are in linguaroam/patches/. The round-25 and round-26 patches are kept there as before.
