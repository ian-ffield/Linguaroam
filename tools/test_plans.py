#!/usr/bin/env python3
"""Regression suite for plans and the order of replies (0.9.79).

The brief: when one message answers an invitation and asks when ("Ja, järna. När ska vi äta?"), the NPC answers the
question, and the friendly reaction comes after it. A plan never invents a time; a refusal is not a yes; "vi ses" is a
goodbye unless it is a plan; the time reads as a sentence ("då ses vi på fredag").

The lesson path is driven the way conversation_panel.gd _lesson_turn does it (clauses, moves, the answer checker,
split_lesson_turn, respond with the followup as the reaction, turn for a line that drops out). The answer checker is
the Python port in checker_port.py, checked against answer_checker.gd by check_port_drift(). Godot is not run here.

Run:  python3 tools/test_plans.py        (add -v to print every reply)
"""
import json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td  # loads and transpiles dialogue.gd
import checker_port as cp   # the answer checker, ported (see check_port_drift)

ROOT = td.ROOT
ENG = td.load_engine()
D = os.path.join(ROOT, "data", "sv")
EX = {e["id"]: e for e in json.load(open(os.path.join(D, "exchanges.json"), encoding="utf-8"))["exchanges"]}
CHAT = json.load(open(os.path.join(D, "chat.json"), encoding="utf-8"))
LEX = json.load(open(os.path.join(D, "lexicon.json"), encoding="utf-8"))
VOCAB = {cp.normalize(f) for w in LEX["words"] for f in w["forms"]}
FATIMA = CHAT["profiles"]["fatima"]          # no "slot": Fatima's schedule is not known, so she must ask
FAILS = []
REPORT = []
VERBOSE = "-v" in sys.argv

# Any day, part of a day, or clock time. An NPC reply must not contain one unless the person said it or the profile did.
INVENTED = re.compile(r"(måndag|tisdag|onsdag|torsdag|fredag|lördag|söndag|imorgon|ikväll|klockan|\d)", re.IGNORECASE)


def check(name, cond, detail=""):
    REPORT.append(("PASS" if cond else "FAIL", name, detail))
    if not cond:
        FAILS.append(name)


def ctx_fatima(profile=None):
    ctx = td.ctx_for("astrid", at_work=False, name="Fatima")
    ctx["profile"] = dict(FATIMA, **(profile or {}))
    return ctx


def lesson(text, exid="fatima_fika", profile=None, st=None):
    """_lesson_turn for an exchange: returns the NPC line, the path, and the state."""
    e = EX[exid]
    ctx = ctx_fatima(profile)
    st = st if st is not None else ENG["new_state"]()
    if e.get("plan"):
        ENG["propose"](st, str(e["plan"]))          # conversation_panel _present: the plan is open
    # conversation_panel._check_opts: a grammar_* drill is strict; the whole line is checked first (0.9.84)
    strict = bool(e.get("strict", False)) or any(str(s).startswith("grammar_") for s in e.get("skills", []))
    opts = {"strict": strict, "npc_line": e.get("npc_line", "")}
    whole = cp.check(text, e["replies"], e["model_reply"], VOCAB, opts)
    # The whole line is one answer only when the checker accepts it and no part of it asks anything (0.9.85)
    clauses = [str(c) for c in ENG["clauses"](text)]
    moved = [ENG["moves_of"](c, st, ctx) for c in clauses]
    answer_only = all(ENG["is_answer_only"](ms) for ms in moved)
    asks = any(ENG["asks"](c, text) for c in clauses)
    pieces = [text] if whole["verdict"] in ("correct", "close", "alt") and (answer_only or not asks) else clauses
    texts, moves, verdicts = [], [], []
    for c in pieces:
        found = ENG["moves_of"](str(c), st, ctx)
        texts.append(str(c))
        moves.append(found)
        verdicts.append(cp.is_success(cp.check(str(c), e["replies"], e["model_reply"], VOCAB, opts)))
    sp = ENG["split_lesson_turn"](texts, moves, verdicts)
    answer, side = sp["answer"], sp["side"]
    if answer == "":
        npc = ENG["respond"](side, st, ctx)["sv"] if side else ""
        return {"path": "side_only", "ok": False, "npc": npc, "st": st}
    judged = str(sp["ok_clause"]) if sp["answer_ok"] else answer
    res = cp.check(judged, e["replies"], e["model_reply"], VOCAB, opts)
    ok = cp.is_success(res)
    if not ok and side:
        r = ENG["turn"](text, st, ctx)              # the person went on to something else: their line is dropped
        return {"path": "drop", "ok": False, "npc": r["sv"], "st": st}
    if not ok:
        return {"path": "wrong", "ok": False, "npc": "", "st": st}
    # Round 26 (conversation_panel _lesson_turn): a plain "no" to their question is understood, and the talk answers
    # the refusal (Dialogue.decline), not the yes that the followup is
    if res["verdict"] == "understood" and cp.yes_no_of(answer) == "no":
        all_moves = [m for ms in moves for m in ms]
        r = ENG["decline"](all_moves, st, ctx)
        return {"path": "ok", "ok": True, "npc": str(r["sv"]), "st": st, "declined": True}
    followup = str(e["followup"])
    npc = followup
    if side:
        sv = str(ENG["respond"](side, st, ctx, {"sv": followup, "en": str(e["followup_en"])})["sv"])
        if sv != "":
            npc = sv
    return {"path": "ok", "ok": True, "npc": npc, "st": st}


def talk(text, st, profile=None):
    """Free talk: one line from the NPC, with the state it leaves."""
    r = ENG["turn"](text, st, ctx_fatima(profile))
    return str(r["sv"])


def invented_ok(player, npc, label):
    """No time in the reply unless the person named one."""
    if INVENTED.search(player):
        return
    check("no invented time (%s)" % label, not INVENTED.search(npc), "player=%r npc=%r" % (player, npc))


def show(label, text, npc):
    if VERBOSE:
        print("%-44s | %s\n%-44s   NPC: %s" % (label, text, "", npc))


def main():
    # --- the brief's example: a yes with a misspelling, then a question about when
    r = lesson("Ja, järna. När ska vi äta")
    show("lesson example", "Ja, järna. När ska vi äta", r["npc"])
    check("example: the yes is accepted", r["ok"], r["path"])
    check("example: the NPC asks when, and says so first", r["npc"].startswith("När passar det dig?"), r["npc"])
    check("example: the friendly reaction comes after the question", "Vad trevligt" in r["npc"]
          and r["npc"].index("När passar") < r["npc"].index("Vad trevligt"), r["npc"])
    check("example: the NPC is waiting for a time", str(r["st"]["pending"].get("t", "")) == "plan_when", str(r["st"]["pending"]))
    check("example: the plan is still the fika", str(r["st"]["proposal"].get("act", "")) == "fika", str(r["st"]["proposal"]))
    invented_ok("Ja, järna. När ska vi äta", r["npc"], "example")

    # --- spelling of the yes: gärna, with the usual misspellings (the checker's typo rule, and the free-talk YES list)
    for text in ["Ja, gärna! När ska vi äta?", "Ja, järna. När ska vi äta", "Ja, garna. Nar ska vi ata?",
                 "Ja, gerna, nar passar det dig", "Ja, gärne. När ska vi äta?"]:
        r = lesson(text)
        show("spelling", text, r["npc"])
        check("spelling accepted: " + text, r["ok"], r["path"])
        check("spelling asks when: " + text, "När passar det dig?" in r["npc"], r["npc"])
        invented_ok(text, r["npc"], text)

    # --- "jarna" (no ä, and a wrong first letter) is two edits from "gärna". Since 0.9.81 the answer is read for its
    # meaning: "Ja" is the yes, and "jarna" is a known spelling of gärna, so "Ja, jarna" is understood (not a typo rule).
    # The NPC still asks when. This replaces the 0.9.79 pin that it was not counted as a yes.
    r = lesson("Ja, jarna. När ska vi fika?")
    show("spelling of gärna after ja", "Ja, jarna. När ska vi fika?", r["npc"])
    check("'Ja, jarna' is understood as a yes (0.9.81 meaning check)", r["ok"], r["path"])
    check("'Ja, jarna': the NPC still asks when", "När passar det dig?" in r["npc"], r["npc"])

    # --- no comma: "Ja järna när ska vi fika" is two acts, split before the question word (0.9.79)
    for text in ["Ja järna när ska vi fika", "Ja, järna när ska vi fika"]:
        r = lesson(text)
        show("no comma", text, r["npc"])
        check("no comma accepted: " + text, r["ok"], r["path"])
        check("no comma asks when: " + text, "När passar det dig?" in r["npc"], r["npc"])
    check("splitter: a yes and a question without a comma are two clauses",
          len(ENG["clauses"]("Ja järna när ska vi fika")) == 2, str(ENG["clauses"]("Ja järna när ska vi fika")))
    check("splitter: a yes then 'vad' is split too",
          len(ENG["clauses"]("Ja järna vad kostar det")) == 2, str(ENG["clauses"]("Ja järna vad kostar det")))

    # --- alternative ways to ask when: all get the NPC's own question, never a made-up time
    for text in ["Ja, järna. När kan vi träffas?", "Ja, gärna. Vilken tid?", "Ja, gärna någon dag. När?",
                 "Ja, järna. Vilken dag passar dig?", "Ja, gärna! När passar det dig?", "Ja, gärna. När kan vi ses?"]:
        r = lesson(text)
        show("when-question", text, r["npc"])
        check("when-question accepted: " + text, r["ok"], r["path"])
        check("when-question asks back: " + text, "När passar det dig?" in r["npc"], r["npc"])
        invented_ok(text, r["npc"], text)

    # --- no availability known: the NPC asks, and proposes nothing
    r = lesson("Ja, järna. När ska vi äta")
    check("no availability: the NPC asks the player's time", "När passar det dig?" in r["npc"], r["npc"])
    check("no availability: no time is proposed", not INVENTED.search(r["npc"].split("Vad trevligt")[0]), r["npc"])

    # --- a profile that names a slot may propose it, and only it
    slot = {"slot": ["på lördag eftermiddag", "on Saturday afternoon"]}
    r = lesson("Ja, järna. När ska vi äta", profile=slot)
    show("slot", "Ja, järna. När ska vi äta (slot)", r["npc"])
    check("slot: the NPC proposes the slot the profile gives", "Vi kan fika på lördag eftermiddag." in r["npc"], r["npc"])
    check("slot: the NPC asks whether it suits", "Passar det dig?" in r["npc"], r["npc"])
    check("slot: the proposal comes before the reaction", r["npc"].index("Vi kan fika") < r["npc"].index("Vad trevligt"), r["npc"])

    # --- an enthusiastic acceptance must not swallow the question
    for text in ["Ja, gärna! Det låter jättebra! När ska vi äta?", "Ja, gärna, jag älskar fika! När ska vi träffas?"]:
        r = lesson(text)
        show("enthusiastic", text, r["npc"])
        check("enthusiastic accepted: " + text, r["ok"], r["path"])
        check("enthusiastic: the question is still asked: " + text, "När passar det dig?" in r["npc"], r["npc"])
        check("enthusiastic: question before reaction: " + text,
              "När passar det dig?" in r["npc"] and r["npc"].index("När passar") < r["npc"].index("Vad trevligt"), r["npc"])

    # --- a plain yes with no question gets only the scripted followup, as before
    r = lesson("Ja, gärna!")
    check("a plain yes gets only the scripted followup", r["npc"] == "Vad trevligt! Jag bakar något gott.", r["npc"])

    # --- a question the NPC can answer comes before its own question; the reaction last
    r = lesson("Ja, järna. När ska vi äta? Var bor du?")
    show("two questions", "Ja, järna. När ska vi äta? Var bor du?", r["npc"])
    check("two questions: where she lives is answered", "Jag bor nära torget." in r["npc"], r["npc"])
    check("two questions: answer, then the when-question, then the reaction",
          r["npc"].index("Jag bor") < r["npc"].index("När passar") < r["npc"].index("Vad trevligt"), r["npc"])

    # --- a refusal is never a yes: no confirmed time, the question stays open, the reaction is not said
    r = lesson("Ja, gärna. Nej, inte idag")
    show("refusal", "Ja, gärna. Nej, inte idag", r["npc"])
    check("refusal: the yes is accepted", r["ok"], r["path"])
    check("refusal: the NPC says it is not today, and asks again",
          r["npc"] == "Okej, inte idag då. När passar det dig då?", r["npc"])
    check("refusal: no 'ses vi idag' confirmation", "ses vi" not in r["npc"], r["npc"])
    check("refusal: no 'how nice' reaction after a refusal", "Vad trevligt" not in r["npc"], r["npc"])

    # --- the answer-checker's view: a line with only "När ska vi äta?" is not a yes, so it is not accepted
    r = lesson("När ska vi äta?")
    check("a bare question is not accepted as a yes", not r["ok"], r["path"])

    # --- FREE TALK: an invitation, a question about when, and a shop
    st = ENG["new_state"]()
    npc = talk("Ska vi fika någon dag?", st)
    show("free invite", "Ska vi fika någon dag?", npc)
    check("free invite: yes, then asks when", npc == "Ja, gärna! När passar det dig?", npc)
    check("free invite: not a shop order", not any(w in npc for w in ["kronor", "Kom in", "Javisst"]), npc)
    check("free invite: the NPC is waiting for a time", str(st["pending"].get("t", "")) == "plan_when", str(st["pending"]))

    st = ENG["new_state"]()
    npc = talk("När ska vi fika?", st)
    show("free when", "När ska vi fika?", npc)
    check("free when-question: asks the player's time", npc == "När passar det dig?", npc)
    check("free when-question: not a shop order", "kronor" not in npc, npc)

    st = ENG["new_state"]()
    npc = talk("Ska vi ta en fika?", st)
    show("free invite 2", "Ska vi ta en fika?", npc)
    check("free invitation with 'ta en fika' is a plan, not a sale", npc == "Ja, gärna! När passar det dig?", npc)

    st = ENG["new_state"]()
    npc = talk("Ska vi ses på lördag?", st)
    show("free invite lördag", "Ska vi ses på lördag?", npc)
    check("'Ska vi ses på lördag?' is an invitation, not a goodbye", "Hej då" not in npc, npc)
    check("'Ska vi ses på lördag?' accepts the day as the person gave it, then asks the time (round 36)", npc == "Ja, gärna! På lördag låter bra! Vilken tid passar dig?", npc)

    st = ENG["new_state"]()
    npc = talk("Ska vi ses på lördag eftermiddag?", st)
    check("'Ska vi ses på lördag eftermiddag?' keeps the whole time", npc == "Ja, gärna! På lördag eftermiddag låter bra!", npc)

    st = ENG["new_state"]()
    npc = talk("Vi ses!", st)
    check("'Vi ses!' with no plan is still a goodbye", "Hej då" in npc, npc)

    st = ENG["new_state"]()
    npc = talk("Vad kostar en fika?", st)
    check("the price question is still answered as a price", "kronor" in npc, npc)

    st = ENG["new_state"]()
    npc = talk("Jag vill köpa en fika", st)
    check("'Jag vill köpa en fika' is still a shop request", "Kom in" in npc, npc)

    st = ENG["new_state"]()
    npc = talk("När öppnar ni?", st)
    check("'När öppnar ni?' is about hours, not a plan", "När passar det dig" not in npc and "Fråga personalen" in npc, npc)

    # --- the time the person gives after the NPC asked: a sentence, lower case, no invented detail
    for given, want in [("På fredag", "Bra, då ses vi på fredag!"), ("Imorgon eftermiddag", "Bra, då ses vi imorgon eftermiddag!"),
                        ("Klockan 14", "Bra, då ses vi klockan 14!"), ("Vi ses på fredag", "Bra, då ses vi på fredag!")]:
        st = ENG["new_state"]()
        talk("Ska vi fika någon dag?", st)
        npc = talk(given, st)
        show("time given", given, npc)
        check("time given reads as a sentence: " + given, npc == want, npc)
        check("time given: nothing capitalised mid-sentence: " + given, not re.search(r"\s[A-ZÅÄÖ]", npc.rstrip("!")), npc)

    # --- a refusal after the NPC asked when
    st = ENG["new_state"]()
    talk("Ska vi fika någon dag?", st)
    npc = talk("Nej, inte idag", st)
    show("free refusal", "Nej, inte idag", npc)
    check("free refusal: asks again, confirms nothing", npc == "Okej, inte idag då. När passar det dig då?", npc)

    # --- a bare yes or no to "När passar det dig?" asks for the day again; it is not a question about where they live
    st = ENG["new_state"]()
    talk("Ska vi fika någon dag?", st)
    npc = talk("Ja", st)
    show("bare yes", "Ja", npc)
    check("bare yes asks which day", npc == "Bra! Vilken dag passar dig?", npc)
    st = ENG["new_state"]()
    talk("Ska vi fika någon dag?", st)
    npc = talk("Nej", st)
    check("bare no asks which day then", npc == "Okej. Vilken dag passar dig då?", npc)

    # --- a goodbye while a plan is open still ends the talk
    st = ENG["new_state"]()
    talk("Ska vi fika någon dag?", st)
    npc = talk("Hej då!", st)
    check("'Hej då' while a plan is open still says goodbye", "Hej då" in npc, npc)

    # --- the checker port has not drifted from answer_checker.gd
    problems = cp.check_port_drift()
    check("checker port matches answer_checker.gd", not problems, str(problems))

    width = max(len(n) for _, n, _ in REPORT)
    for status, name, detail in REPORT:
        if status == "FAIL" or VERBOSE:
            print("%s  %s%s" % (status, name, ("   [" + detail + "]") if detail else ""))
    print("")
    print("Checks: %d, failed: %d" % (len(REPORT), len(FAILS)))
    print("Answer checker: checker_port.py (Python port). Godot not run.")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
