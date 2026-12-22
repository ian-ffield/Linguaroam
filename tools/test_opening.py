#!/usr/bin/env python3
"""Regression checks for the opening of a talk (Ingrid's dead end, 0.9.84 work).

What was wrong: a beginner's talk ended after one exchange with every NPC. After "God morgon!" no line
fitted the learner's two-word budget, so "Keep talking" said there was nothing new. The fix adds three
short opening lines (open_hej_van, open_bra, open_och_du) that each add at most two new words, and
the UI leaves out lines already said in the talk and ends a talk gently when nothing fits.

These checks run the real data through tools/lesson_picker_port.py. They are Python checks of the
picker logic, not browser or Godot checks.

Run:  python3 tools/test_opening.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lesson_picker_port as LP  # noqa: E402

FAILS = []
CHECKS = [0]


def check(name, cond, detail=""):
    CHECKS[0] += 1
    if not cond:
        FAILS.append(name)
        print("FAIL  %s  %s" % (name, detail))


D = LP.Data()
BY_ID = {e["id"]: e for e in D.exchanges}

# 1. The three opening lines exist, are for any NPC, and use only lexicon words.
OPEN = ["open_hej_van", "open_bra", "open_och_du"]
for oid in OPEN:
    e = BY_ID.get(oid)
    check("%s exists" % oid, e is not None)
    if e is None:
        continue
    check("%s is for any NPC" % oid, e["npc"] == "any", e["npc"])
    check("%s is in the greetings topic" % oid, e["topic"] == "greetings", e["topic"])
    for field in ("npc_line", "model_reply"):
        unknown = LP.analyze(D, e[field])["unknown_tokens"]
        check("%s %s uses only lexicon words" % (oid, field), not unknown, str(unknown))
    check("%s has a followup and English glosses" % oid,
          bool(e.get("followup")) and bool(e.get("followup_en")) and bool(e.get("npc_line_en")))

# 2. Each opening line adds at most two new words in the order the ladder is met (from a fresh learner).
knowledge = set()
for oid in ["greet_morning"] + OPEN + ["greet_how"]:
    e = BY_ID[oid]
    ctx = {"knowledge": {k: True for k in knowledge}, "due": {}, "weak": {}, "recent": [], "max_new": 2,
           "friendship": 0, "unlocked_topics": {"greetings": True, "politeness": True, "cafe": True},
           "speaker": "ingrid", "weather": "sun"}
    r = LP.score(D, e, ctx)
    limit = 2
    check("%s adds at most %d new words when reached" % (oid, limit), len(r["new_words"]) <= limit,
          "new=%s" % r["new_words"])
    for lemma_c in LP.analyze(D, e["npc_line"] + " " + e["model_reply"])["lemmas"]:
        knowledge.add(lemma_c[0])

# 3. A beginner's talk lasts at least MIN_TURNS turns with every NPC, starts with the greeting, and never repeats.
# MIN_TURNS was 5 (QA cycle 2, with "Hej, vän!" allowed mid-talk). The parity pass (learner_port, test_learner_parity)
# made "Hej, vän!" an opener, so talks are four turns. Five needs one more non-greeting line: a content decision,
# listed as an open item in patches/linguaroam-qa-cycle2-notes.md.
# QA cycle 8: talk_turns is a zero-word model (words become known within the talk). It checks the opener, repeat
# and budget rules, not the four-line rule for the game's fresh learners. That rule is in test_fresh_talk.py, which
# runs learner_port.talk (turn for turn with the game) for a learner who holds the starter set.
MIN_TURNS = 4
for npc in D.npc_ids:
    lines, why = LP.talk_turns(D, npc)
    ids = [l[0] for l in lines]
    check("%s talk starts with greet_morning" % npc, ids[:1] == ["greet_morning"], str(ids[:2]))
    check("%s talk has at least %d turns (was 1 before the ladder)" % (npc, MIN_TURNS), len(lines) >= MIN_TURNS,
          "turns=%d (%s) %s" % (len(lines), why, ids))
    check("%s talk repeats no line" % npc, len(set(ids)) == len(ids), str(ids))
    for lid, new, sc in lines:
        ex = BY_ID[lid]
        allowed = 4 if ex["npc"] == npc else 2   # the speaker's own lines may stretch by two words
        check("%s line %s within budget" % (npc, lid), len(new) <= allowed, "new=%s" % new)
        check("%s line %s is not over the threshold" % (npc, lid), sc >= LP.OVER_BUDGET_SCORE, "score=%s" % sc)

# 4. The talk ends gently once nothing fits: a further pick is not made from over-budget lines.
lines, why = LP.talk_turns(D, "ingrid", max_turns=30)
check("ingrid talk ends with 'nothing more to ask', not a line over budget", why in ("nothing more to ask", "turn cap"),
      why)

# 4b. A greeting opens a talk and is not said once the talk is under way (QA cycle 2: "God morgon" after
# "Bra att höra!" was an incoherent mid-talk greeting). Greeting formulas are flagged: the four greet_* lines,
# "Hej, vän!" (open_hej_van) and Leo's "Tjena! Läget?" (leo_hi). The how-are-you ladder ("Bra?", "Och du?",
# "Läget?") is not flagged: it continues the greeting on purpose (QA cycle 2, parity pass).
OPENERS = sorted(e["id"] for e in D.exchanges if e.get("opener"))
check("the openers are exactly the greeting formulas", OPENERS == ["greet_how", "greet_morning", "greet_name",
      "greet_speak", "leo_hi", "open_hej_van"], str(OPENERS))
check("every opener is offered to every NPC ('any') or is that person's own greeting",
      all(BY_ID[i]["npc"] in ("any", "leo") for i in OPENERS) and BY_ID["leo_hi"]["npc"] == "leo")
mid = []
for npc in D.npc_ids:
    lines, _why = LP.talk_turns(D, npc)
    mid += [(npc, lid) for lid, _n, _s in lines[1:] if BY_ID[lid].get("opener")]
check("no greeting is said after the first line of any talk", not mid, str(mid[:6]))
# The rule has teeth: with the flags removed the same simulated talks do include a mid-talk greeting.
saved = {i: BY_ID[i].pop("opener") for i in OPENERS}
try:
    mid_without = []
    for npc in D.npc_ids:
        lines, _why = LP.talk_turns(D, npc)
        mid_without += [(npc, lid) for lid, _n, _s in lines[1:] if lid in OPENERS]
finally:
    for i, v in saved.items():
        BY_ID[i]["opener"] = v
check("without the opener rule the check would fail (rule is what prevents it)", len(mid_without) > 0,
      "mid-talk greetings without the rule: %d" % len(mid_without))

# 5. The GDScript constants this test relies on still match the sources.
problems = LP.check_port_drift()
check("picker port matches lesson_picker.gd and conversation_panel.gd", not problems, "; ".join(problems))

print("Opening talks: turns per NPC min=%d max=%d over %d NPCs"
      % (min(len(LP.talk_turns(D, n)[0]) for n in D.npc_ids),
         max(len(LP.talk_turns(D, n)[0]) for n in D.npc_ids), len(D.npc_ids)))
print("Checks: %d, failed: %d" % (CHECKS[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
