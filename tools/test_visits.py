#!/usr/bin/env python3
"""Regression suite for visits and invitations (0.9.82).

The brief: Fatima asked "Ska vi fika någon dag?" and the player answered "ja, gjärna! kommer du på min hus?". The game
said "Hur menar du?" and then "Vad trevligt!", so the question was never answered. The engine must read the visit (the
NPC coming to the player's home, the player coming to the NPC, a place in an invitation), answer it from what the NPC
knows, ask one specific question when the place is unclear, and never give a time the NPC does not know.

What is run here: the lesson path the way conversation_panel.gd _lesson_turn does it (clauses, moves, the answer
checker port, split_lesson_turn, respond with the followup as the reaction), and free talk through the dialogue engine.
Every NPC with a chat profile is covered by the multi-NPC checks. Godot is not run here.

Run:  python3 tools/test_visits.py        (add -v to print the replies)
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
# Content.verb_forms in the game (round 27): every lexicon form whose part of speech is verb
VERBS = {cp.normalize(f): True for w in LEX["words"] if w["pos"] == "verb" for f in w["forms"]}
FAILS = []
REPORT = []
VERBOSE = "-v" in sys.argv

# Any day, part of a day, or clock time. A reply must not contain one unless the learner said one.
INVENTED = re.compile(r"(måndag|tisdag|onsdag|torsdag|fredag|lördag|söndag|imorgon|ikväll|klockan|\d)", re.IGNORECASE)
# Words the engine must never report as unknown: they are function words, not vocabulary gaps
FUNCTION_ECHO = ["«till»", "«mitt»", "«hemma»", "«komma»", "«hit»", "«hos»"]
# The NPC's answer to a visit is in one of these shapes; a reply that asks "what do you mean" is only for real gaps
MEANING_ASK = ["Hur menar du", "Vad menar du"]


def check(name, cond, detail=""):
    REPORT.append(("PASS" if cond else "FAIL", name, detail))
    if not cond:
        FAILS.append(name)


def show(label, text):
    if VERBOSE:
        print("%-60s %s" % (label, text))


def opts_for(exchange):
    """What conversation_panel.gd _check_opts gives: a grammar drill (grammar_* skill, or strict) is strict."""
    strict = bool(exchange.get("strict", False)) or any(str(s).startswith("grammar_") for s in exchange.get("skills", []))
    return {"strict": strict, "npc_line": exchange.get("npc_line", ""), "verbs": VERBS}


def npc_ctx(npc, at_work=False, mood=None):
    """A talk with this NPC: their chat profile (visit, host, live, work...) and their place."""
    c = td.ctx_for("astrid", at_work=at_work, name=npc.capitalize())
    c["profile"] = dict(CHAT["profiles"].get(npc, {}))   # conversation_panel _talk_ctx: no profile, no lines
    c["verb_forms"] = VERBS                              # _talk_ctx (round 27): the verbs a fragment is read against
    if mood:
        c["mood"] = mood
    return c


def lesson(text, exid="fatima_fika", at_work=False, mood=None, st=None):
    """_lesson_turn for an exchange. Returns the path ("ok", "drop", "wrong") and the NPC's line. Pass st to continue
    a talk (round 26: the state the exchange left open is used by the next line)."""
    e = EX[exid]
    ctx = npc_ctx(e["npc"], at_work, mood)
    if st is None:
        st = ENG["new_state"]()
        if e.get("plan"):
            ENG["propose"](st, str(e["plan"]))      # conversation_panel _present: the plan is open
    opts = opts_for(e)
    texts, moves, verdicts = [], [], []
    for c in ENG["clauses"](text):
        found = ENG["moves_of"](str(c), st, ctx)
        texts.append(str(c))
        moves.append(found)
        verdicts.append(cp.is_success(cp.check(str(c), e["replies"], e["model_reply"], VOCAB, opts)))
    sp = ENG["split_lesson_turn"](texts, moves, verdicts)
    answer, side = sp["answer"], sp["side"]
    if answer == "":
        npc = ENG["respond"](side, st, ctx)["sv"] if side else ""
        return {"path": "side_only", "npc": npc}
    judged = str(sp["ok_clause"]) if sp["answer_ok"] else answer
    res = cp.check(judged, e["replies"], e["model_reply"], VOCAB, opts)
    ok = cp.is_success(res)
    if not ok and side:
        r = ENG["turn"](text, st, ctx)              # the person went on to something else: their line is dropped
        return {"path": "drop", "npc": str(r["sv"])}
    if not ok:
        return {"path": "wrong", "npc": ""}
    # Round 26 (conversation_panel _lesson_turn): a plain "no" to their question is understood; the talk answers the refusal
    if res["verdict"] == "understood" and cp.yes_no_of(answer) == "no":
        all_moves = [m for ms in moves for m in ms]
        return {"path": "ok", "npc": str(ENG["decline"](all_moves, st, ctx)["sv"])}
    npc = str(e["followup"])
    if side:
        r = ENG["respond"](side, st, ctx, {"sv": str(e["followup"]), "en": str(e["followup_en"])})
        if str(r["sv"]) != "":
            npc = str(r["sv"])
    return {"path": "ok", "npc": npc}


def free(text, npc, at_work=False, mood=None):
    """Free talk with this NPC (no lesson): one line from the NPC."""
    return str(ENG["turn"](text, ENG["new_state"](), npc_ctx(npc, at_work, mood))["sv"])


ACCEPT = ["Ja, gärna!", "ja gjärna", "Ja, jag vill gärna", "JA GÄRNA!", "Ja, gärna, tack!", "Ja gärna", "ja garna"]
VISIT = ["kommer du på min hus?", "Kommer du hem till mig?", "Kommer du till mitt hus?", "kan du komma hem till mig?",
         "Vill du komma hem till mig?", "kom hem till mig!", "Kommer du hem till mig någon dag?", "Kommer du till min lägenhet?"]
FATIMA_VISIT = "Jag kommer gärna hem till dig."
# What an NPC says to a visit: Fatima's line, or a plain answer (not knowing when, busy, or a place or which home)
VISIT_MARKS = ["Kanske", "Jag jobbar", "Jag kommer gärna", "Ja, kom gärna", "Hemma hos", "Hit?", "Hem?"]


def brief_example():
    r = lesson("ja, gjärna! kommer du på min hus?")
    npc = r["npc"]
    show("brief example (lesson)", npc)
    check("brief: the acceptance is understood (path ok)", r["path"] == "ok", r["path"])
    check("brief: the visit is answered (Fatima comes to the home)", FATIMA_VISIT in npc, npc)
    check("brief: a time is asked for, not invented", "När passar det" in npc and not INVENTED.search(npc), npc)
    check("brief: the reaction comes after the answer", npc.find(FATIMA_VISIT) < npc.find("Vad trevligt"), npc)
    check("brief: no 'what do you mean' for an understood question", not any(m in npc for m in MEANING_ASK), npc)
    check("brief: the followup is kept", "Jag bakar något gott" in npc, npc)


def variants():
    ok = 0
    total = 0
    for a in ACCEPT:
        for v in VISIT:
            text = "%s %s" % (a, v)
            r = lesson(text)
            total += 1
            good = r["path"] == "ok" and FATIMA_VISIT in r["npc"] and not any(m in r["npc"] for m in MEANING_ASK)
            ok += 1 if good else 0
            if not good:
                check("variant %r" % text, False, "%s | %s" % (r["path"], r["npc"]))
            show("variant " + text, r["npc"])
    check("variants: every acceptance + visit form is answered (%d)" % total, ok == total, "%d of %d" % (ok, total))


def correct_and_misspelt_match():
    pairs = [("Ja, gärna! Kommer du hem till mig?", "ja, gjärna! kommer du på min hus?"),
             ("Ja gärna, kommer du hem till mig?", "ja gjärna kommer du på min hus")]
    for a, b in pairs:
        ra, rb = lesson(a), lesson(b)
        check("same answer for %r and %r" % (a, b), ra["npc"] == rb["npc"], "%r vs %r" % (ra["npc"], rb["npc"]))


def free_talk_visits():
    for v in VISIT:
        out = free(v, "fatima")
        show("free " + v, out)
        check("free talk: visit to Fatima answered %r" % v, FATIMA_VISIT in out, out)
        check("free talk: no function word echoed for %r" % v, not any(w in out for w in FUNCTION_ECHO), out)


def visit_me():
    r = lesson("Ja, gärna! Ska jag komma hem till dig?")
    show("visit me (lesson)", r["npc"])
    check("the learner asks to come: Fatima's host line", "Ja, kom gärna!" in r["npc"], r["npc"])
    check("the learner asks to come: a time is asked for", "När passar det" in r["npc"], r["npc"])
    check("the learner asks to come: Fatima does not say she is visiting", FATIMA_VISIT not in r["npc"], r["npc"])
    out = free("Får jag komma hem till dig?", "fatima")
    show("visit me (free)", out)
    check("free talk: 'Får jag komma hem till dig?' gets the host line", "Ja, kom gärna!" in out, out)


def ambiguous():
    r = lesson("Ja, gärna! Kommer du hit?")
    show("ambiguous hit", r["npc"])
    check("ambiguous 'hit': asks which place, in character", "Menar du hem till dig, eller någon annanstans?" in r["npc"], r["npc"])
    check("ambiguous 'hit': no reaction that presumes it is understood", "Vad trevligt" not in r["npc"], r["npc"])
    check("ambiguous 'hit': no visit is promised", FATIMA_VISIT not in r["npc"], r["npc"])
    r = lesson("Ja, gärna! Kommer du hem?")
    show("ambiguous hem", r["npc"])
    check("ambiguous 'hem': asks whose home, in character", "Menar du hem till mig, eller hem till dig?" in r["npc"], r["npc"])
    check("ambiguous 'hem': no reaction that presumes it is understood", "Vad trevligt" not in r["npc"], r["npc"])
    out = free("Kommer du hit?", "fatima")
    check("free talk: 'Kommer du hit?' is asked about", "Menar du hem till dig" in out, out)


def time_given():
    r = lesson("Ja, gärna! Kommer du till mitt hus på fredag?")
    show("visit with a time", r["npc"])
    check("a time in the visit is taken: 'Bra, då kommer jag på fredag!'", "Bra, då kommer jag på fredag!" in r["npc"], r["npc"])
    check("the time is not asked for again", "När passar det" not in r["npc"], r["npc"])
    check("the time is said once", r["npc"].count("Bra, då") == 1, r["npc"])
    r = lesson("Ja, gärna! Jag kommer hem till dig på fredag.")
    show("learner comes with a time", r["npc"])
    check("learner comes on Friday: said once", r["npc"].count("Bra, då ses vi på fredag!") == 1, r["npc"])
    check("learner comes on Friday: Fatima's host line", "Ja, kom gärna!" in r["npc"], r["npc"])


def place_suggestion():
    r = lesson("Ja, gärna! Ska vi fika hemma hos mig?")
    show("place suggestion", r["npc"])
    check("a place in the invitation is acknowledged", "Hemma hos dig? Det låter bra!" in r["npc"], r["npc"])
    check("the place is followed by a question about the time", "När passar det" in r["npc"], r["npc"])
    r = lesson("Ja, gärna hemma hos mig någon dag?")
    show("place without a comma", r["npc"])
    check("a yes with a place and no comma: the place is answered", "Hemma hos dig? Det låter bra!" in r["npc"], r["npc"])
    r = lesson("Ja, gärna! Hemma hos mig på fredag?")
    show("place with a time", r["npc"])
    check("a place with a time: place acknowledged once", r["npc"].count("Hemma hos dig?") == 1, r["npc"])
    check("a place with a time: the time is taken", "Bra, då ses vi på fredag!" in r["npc"], r["npc"])
    r = lesson("Ja, gärna! Ska vi fika hos mig?")
    check("place 'hos mig' in an invitation: acknowledged", "Hos dig? Det låter bra!" in r["npc"], r["npc"])


def grounded_and_unavailable():
    r = lesson("Ja, gärna! Kommer du hem till mig?", exid="cafe_fika")
    show("astrid (no visit line)", r["npc"])
    check("no visit line: Astrid does not commit to coming", FATIMA_VISIT not in r["npc"] and "Jag kommer gärna" not in r["npc"], r["npc"])
    check("no visit line: Astrid says she does not know when she is free", "Jag vet inte när jag är ledig" in r["npc"], r["npc"])
    check("no visit line: a time is asked for", "När passar det" in r["npc"], r["npc"])
    out = free("Kommer du hem till mig?", "ingrid", at_work=True)
    show("ingrid at work", out)
    check("at work: the NPC says what is true now (busy)", "Jag jobbar just nu" in out, out)
    check("at work: an alternative is offered (another day)", "Kanske en annan dag?" in out, out)
    check("at work: no time is asked for and nothing is promised", "När passar" not in out and "Jag kommer gärna" not in out, out)
    out = free("Kommer du hem till mig?", "erik", mood="grumpy")
    show("erik grumpy", out)
    check("grumpy: a short, honest 'maybe'", "Kanske. Jag vet inte." in out, out)
    check("grumpy: no promise", "Jag kommer gärna" not in out, out)


def several_npcs():
    lines = {
        "fatima": free("Kommer du hem till mig?", "fatima"),
        "astrid": free("Kommer du hem till mig?", "astrid"),
        "ingrid": free("Kommer du hem till mig?", "ingrid", at_work=True),
        "erik": free("Kommer du hem till mig?", "erik", mood="grumpy"),
        "leo": free("Kommer du hem till mig?", "leo"),
    }
    for k, v in lines.items():
        show("npc " + k, v)
    check("several NPCs: every one gives an answer", all(v != "" for v in lines.values()), str(lines))
    # NPCs whose state differs answer differently: Fatima's own line, the NPC at work, the grumpy one, and a plain NPC
    state = [lines["fatima"], lines["ingrid"], lines["erik"], lines["astrid"]]
    check("several NPCs: the answers differ where the state differs", len(set(state)) == len(state), str(state))
    # Known gap (content, not logic): NPCs without a "visit" line share one neutral reply. Per-NPC lines need the owner's
    # character notes, so none are invented here. Reported, not failed.
    if lines["astrid"] == lines["leo"]:
        print("NOTE: NPCs without a visit line share one neutral reply (Astrid and Leo). Per-NPC lines are content work.")
    check("several NPCs: Fatima's own line is hers alone", all(FATIMA_VISIT not in v for k, v in lines.items() if k != "fatima"), str(lines))
    check("several NPCs: no NPC gives a time the learner did not say", all(not INVENTED.search(v) for v in lines.values()), str(lines))
    check("several NPCs: no NPC asks what the learner means", all(not any(m in v for m in MEANING_ASK) for v in lines.values()), str(lines))


def echo_fix():
    out = free("Kommer du hem till mig någon dag?", "astrid")
    show("echo: function words", out)
    check("echo: 'till' is not reported as unknown", not any(w in out for w in FUNCTION_ECHO), out)
    out = free("Vad är ett blorpgrej?", "astrid")
    show("echo: a real unknown word", out)
    check("echo: a real unknown word is still asked about", "«blorpgrej»" in out, out)


def comma_and_refusal():
    r = lesson("Ja gärna, kommer du hem till mig?")
    show("comma-joined answer and visit", r["npc"])
    check("comma-joined: the answer is accepted and the visit answered", r["path"] == "ok" and FATIMA_VISIT in r["npc"], r["npc"])
    r = lesson("Nej, tack. Kommer du hem till mig?")
    show("refusal then a visit", r["npc"])
    # Round 26: "Nej, tack" is now understood (path ok), and the turn is answered as a whole, so the visit is still answered
    check("refusal then a visit: the visit is still answered, not as a yes", FATIMA_VISIT in r["npc"] and r["path"] in ("ok", "drop"), "%s | %s" % (r["path"], r["npc"]))


def every_talk_exchange():
    """The audit across NPCs: each talk exchange answered with its own model reply plus a visit, in two forms."""
    total = 0
    bad = []
    for eid, e in EX.items():
        if opts_for(e)["strict"]:
            continue                                  # a grammar drill is strict and asks for the exact words
        reply = str(e["model_reply"]).replace("{me}", "Anna").replace("{npc}", "Fatima")
        for visit in ["kommer du hem till mig?", "kan du komma hem till mig?"]:
            r = lesson("%s %s" % (reply, visit), exid=eid)
            total += 1
            answered = any(m in r["npc"] for m in VISIT_MARKS)
            if r["path"] != "ok" or not answered or any(w in r["npc"] for w in FUNCTION_ECHO) \
                    or any(m in r["npc"] for m in MEANING_ASK):
                bad.append("%s (%s) %r: %s | %s" % (eid, e["npc"], visit, r["path"], r["npc"]))
    check("every talk exchange answers a visit (%d cases)" % total, not bad, "\n     ".join(bad[:8]))


def main():
    brief_example()
    variants()
    correct_and_misspelt_match()
    free_talk_visits()
    visit_me()
    ambiguous()
    time_given()
    place_suggestion()
    grounded_and_unavailable()
    several_npcs()
    echo_fix()
    comma_and_refusal()
    every_talk_exchange()
    n = len(REPORT)
    print("Checks: %d, failed: %d" % (n, len(FAILS)))
    print("Answer checker: checker_port.py (Python port). Godot not run.")
    for status, name, detail in REPORT:
        if status == "FAIL":
            print("FAIL %s\n     %s" % (name, detail))
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
