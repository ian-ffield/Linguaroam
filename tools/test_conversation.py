#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Regression checks for the conversation engine (0.9.78): one person's line through the talk.

Usage:  python3 tools/test_conversation.py        (exit code 0 = all good, 1 = a check failed)

What this runs
  - scripts/core/dialogue.gd, the plain subset transpiled by tools/test_dialogue.py: moves, clause splitting,
    the lesson split (split_lesson_turn), the free-talk reply (turn), recast, and the replies themselves.
  - The lesson turn follows scripts/ui/conversation_panel.gd (_lesson_turn) step by step. The panel is GDScript
    and is not run here, so lesson_turn() below is a hand copy of its steps. check_panel_wiring() fails if the
    panel stops calling the functions this copy relies on.

What this does NOT run
  - scripts/core/answer_checker.gd. It is not in the plain subset. The "right answer" judgement here is a stand-in:
    a line counts as right when it matches an accepted reply after case, punctuation and spaces are ignored. The
    real checker also accepts small typos and some extra words, so a real run accepts more than this stand-in.
  - Godot. Nothing here has been run in the Godot editor. Compile safety of the GDScript is checked only by
    tools/check_call_types.py and the existing lint tools.
  - Real player data. Every line is written for this test.
"""
import json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td  # loads and transpiles dialogue.gd

ROOT = td.ROOT
ENG = td.load_engine()
EXCHANGES = json.load(open(os.path.join(ROOT, "data", "sv", "exchanges.json"), encoding="utf-8"))["exchanges"]
GREET = [e for e in EXCHANGES if e["id"] == "greet_speak"][0]
ACCEPTED = list(GREET["replies"])
FOLLOW, FOLLOW_EN = GREET["followup"], GREET["followup_en"]
FAILS = []
REPORT = []


def check(name, cond, detail=""):
    REPORT.append(("PASS" if cond else "FAIL", name, detail))
    if not cond:
        FAILS.append(name)


def norm(s):
    s = str(s).lower().replace("—", " ").replace("–", " ")
    s = re.sub(r"[.,!?;:«»\"'“”…()]", " ", s)
    return " ".join(s.split())


def stand_in(clause, accepted):
    """Stand-in for AnswerChecker.is_success: an exact match once case and punctuation are ignored."""
    return norm(clause) in {norm(a) for a in accepted}


def fresh(ctx_extra=None, profile=None):
    ctx = td.ctx_for("astrid", at_work=False, name="Liv")
    if profile is not None:
        ctx["profile"] = profile
    if ctx_extra:
        ctx.update(ctx_extra)
    return ENG["new_state"](), ctx


def lesson_turn(text, st, ctx, accepted=ACCEPTED):
    """A hand copy of conversation_panel.gd _lesson_turn (0.9.79). Returns what the person hears and the path taken.

    As the panel does: the accepted clause is the answer; the other clauses are answered as talk; the followup is the
    reaction, placed after the answer and any question (Dialogue.respond); a line with a question beside a wrong answer
    drops to free talk.

    0.9.84: the whole line is checked first, as the panel does; an accepted line is one answer, not cut at a comma.
    The stand-in judge accepts only an exact match, so the whole line is the one clause when it matches."""
    all_moves, clause_texts, clause_moves, verdicts = [], [], [], []
    clauses = [str(c) for c in ENG["clauses"](text)]
    moved = [ENG["moves_of"](c, st, ctx) for c in clauses]
    answer_only = all(ENG["is_answer_only"](ms) for ms in moved)
    asks = any(ENG["asks"](c, text) for c in clauses)
    pieces = [text] if stand_in(text, accepted) and (answer_only or not asks) else clauses
    for c in pieces:
        found = ENG["moves_of"](str(c), st, ctx)
        clause_texts.append(str(c))
        clause_moves.append(found)
        all_moves.extend(found)
        verdicts.append(stand_in(str(c), accepted))
    sp = ENG["split_lesson_turn"](clause_texts, clause_moves, verdicts)
    answer, side, any_heard = sp["answer"], sp["side"], sp["heard"]
    if answer == "":
        r = ENG["respond"](side, st, ctx) if side else {"sv": ""}
        return {"path": "side_only", "accepted": False, "npc": r["sv"], "tip": ""}
    judged = str(sp["ok_clause"]) if sp["answer_ok"] else answer
    ok = stand_in(judged, accepted)
    if not ok and side:
        r = ENG["turn"](text, st, ctx)
        return {"path": "drop", "accepted": False, "npc": r["sv"], "tip": r["tip"]}
    npc = []
    tip = ""
    if ok:
        if side:
            sv = ENG["respond"](side, st, ctx, {"sv": FOLLOW, "en": FOLLOW_EN})["sv"]
            npc.append(sv if sv else FOLLOW)
        else:
            npc.append(FOLLOW)
        if td.TUTOR.corrections(ctx.get("tutor", {}))["tip"]:
            tip = ENG["recast"](text)
        return {"path": "ok", "accepted": True, "npc": " ".join(x for x in npc if x), "tip": tip}
    if not any_heard:
        r = ENG["respond"](all_moves, st, ctx)
        npc.append(r["sv"])
    return {"path": "wrong", "accepted": False, "npc": " ".join(x for x in npc if x), "tip": tip}


def check_panel_wiring():
    """The panel must still make the calls this copy relies on, so the copy cannot drift quietly."""
    src = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
    body = src[src.index("func _lesson_turn"):src.index("func _side_only")]
    for needle in ["Dialogue.split_lesson_turn(", "Dialogue.recast(text)", "Dialogue.respond(all_moves", "any_heard",
                   "whole.verdict", "Dialogue.is_answer_only("]:
        check("panel calls " + needle, needle in body, "conversation_panel.gd _lesson_turn")
    check("panel no longer asks 'Förstår du?' after every miss", "Förstår du?" not in body, "")


SEEN = []  # every line the person hears in these checks, for the global rules


def hears(r):
    SEEN.append(r.get("npc", ""))


def main():
    check_panel_wiring()
    ACC = "Ja, lite."

    # --- the example from the brief: two acts, one answered, one question that the data cannot answer
    st, ctx = fresh()
    r = lesson_turn("Ja, lite. Var är dina mamma", st, ctx)
    hears(r)
    check("acceptance: 'Ja, lite. Var är dina mamma' is accepted", r["accepted"], str(r))
    check("acceptance: the question is answered in character, not with a stock line",
          "berättar jag kanske en annan gång" in r["npc"], r["npc"])
    check("acceptance: the recast 'din mamma' is shown as a tip", "din mamma" in r["tip"], r["tip"])
    check("acceptance: the recast does not block (accepted, no repair question)", "Förstår" not in r["npc"], r["npc"])

    variants = [
        ("with a question mark", "Ja, lite. Var är dina mamma?", True, "din mamma"),
        ("already correct form", "Ja, lite. Var är din mamma?", True, ""),
        ("other wording for the answer", "Jag kan lite svenska. Vart tog din mamma vägen?", True, ""),
        ("dash joins the two acts", "Ja, lite svenska—och var är din mamma?", True, ""),
        ("answer plus an unrelated follow-up", "Ja, lite. Hur mår du?", True, ""),
    ]
    for label, text, want_ok, want_tip in variants:
        st, ctx = fresh()
        r = lesson_turn(text, st, ctx)
        hears(r)
        check("variant accepted (%s)" % label, r["accepted"] == want_ok, "%s -> %s" % (text, r))
        if label == "answer plus an unrelated follow-up":
            check("follow-up answered: 'Hur mår du?' gets the NPC's own answer",
                  "Jag mår bra" in r["npc"], r["npc"])
        elif want_tip:
            check("variant recast (%s)" % label, want_tip in r["tip"], "tip=" + r["tip"])
        else:
            check("variant no recast needed (%s)" % label, r["tip"] == "", "tip=" + r["tip"])
        if label != "answer plus an unrelated follow-up":
            check("variant question answered in character (%s)" % label,
                  "berättar jag kanske en annan gång" in r["npc"], r["npc"])

    # --- English beside Swedish: understood as a question, the answer not accepted, no lesson penalty
    st, ctx = fresh()
    r = lesson_turn("A little. Where's your mom?", st, ctx)
    hears(r)
    check("English question is understood (not 'I don't understand')",
          "förstår inte" not in r["npc"] and "berättar jag kanske" in r["npc"], r["npc"])
    check("English line goes to free talk, not counted as a miss", r["path"] in ("drop", "wrong"), r["path"])

    # --- a genuinely unclear line: ask what is meant, in character, using the person's own word
    st, ctx = fresh()
    r = lesson_turn("Mamma?", st, ctx)
    hears(r)
    check("unclear 'Mamma?' is not answered with a stock line about family", "Familjen" not in r["npc"], r["npc"])
    check("unclear 'Mamma?' asks what is meant", "vad menar du med «mamma»?" in r["npc"].lower(), r["npc"])
    check("unclear 'Mamma?' is not accepted", not r["accepted"], str(r))

    # --- understood but not right: no 'Do you understand?' from the NPC, since it did understand
    st, ctx = fresh()
    r = lesson_turn("Ja, lite i Uppsala", st, ctx)
    hears(r)
    check("understood-but-wrong does not ask 'Förstår du?'", "Förstår" not in r["npc"], r["npc"])

    # --- the free talk (no lesson line) answers the question too, not a stock line
    for text in ["Vart tog din mamma vägen?", "Var är dina mamma?", "Har du familj?", "Mamma?"]:
        st, ctx = fresh()
        r = ENG["turn"](text, st, ctx)
        hears({"npc": r["sv"]})
        check("free talk does not answer family with a stock line: " + text, "Familjen är viktig" not in r["sv"], r["sv"])
    st, ctx = fresh()
    r = ENG["turn"]("Vart tog din mamma vägen?", st, ctx)
    check("free talk answers the mother question in character", "berättar jag kanske en annan gång" in r["sv"], r["sv"])
    st, ctx = fresh()
    r = ENG["turn"]("Mamma?", st, ctx)
    check("free talk asks what 'Mamma?' means", "vad menar du med «mamma»?" in r["sv"].lower(), r["sv"])

    # --- 'Har du familj?' used to claim family in Solberga for everyone (an invented fact)
    st, ctx = fresh()
    r = ENG["turn"]("Har du familj?", st, ctx)
    check("'Har du familj?' states no invented place", "Solberga" not in r["sv"], r["sv"])

    # --- grounded answers: a profile line for family is the only way the talk states a family fact
    st, ctx = fresh(profile={"family": ["Min syster bor i Uppsala.", "My sister lives in Uppsala."]})
    r = ENG["turn"]("Var är din syster?", st, ctx)
    check("family answered from the profile when the profile has it", r["sv"] == "Min syster bor i Uppsala.", r["sv"])

    # --- the existing grounded answers still work
    st, ctx = fresh()
    r = ENG["turn"]("Var bor du?", st, ctx)
    check("'Var bor du?' still answers from the profile", "konditoriet" in r["sv"], r["sv"])

    # --- recast: a tip only, and only for the form it names
    check("recast: 'dina mamma' gets the 'din mamma' tip", "din mamma" in ENG["recast"]("Ja, lite. Var är dina mamma"), "")
    check("recast: 'din mamma' gets no tip", ENG["recast"]("Ja, lite. Var är din mamma?") == "", "")
    check("recast: 'dina barn' is left alone (plural)", ENG["recast"]("Var är dina barn?") == "", "")

    # --- the dash splits acts
    check("dash splits two acts", len(ENG["clauses"]("Ja, lite svenska—och var är din mamma?")) == 2,
          str(ENG["clauses"]("Ja, lite svenska—och var är din mamma?")))

    # --- global rules over every line the person hears here
    for line in sorted(set(SEEN)):
        check("no stock family line in any reply", "Familjen är viktig" not in line, line)
        check("no invented Solberga family claim in any reply", "familj här i Solberga" not in line, line)

    width = max(len(n) for _, n, _ in REPORT)
    for status, name, detail in REPORT:
        if status == "FAIL" or "-v" in sys.argv:
            print("%s  %s%s" % (status, name, ("   [" + detail + "]") if detail else ""))
    print("")
    print("Checks: %d, failed: %d" % (len(REPORT), len(FAILS)))
    print("Stand-in for the answer checker: exact match after case and punctuation. Godot not run.")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
