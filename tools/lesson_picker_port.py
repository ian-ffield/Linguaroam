#!/usr/bin/env python3
"""Python port of scripts/core/lesson_picker.gd (analyze, new_lemmas, score, pick), for tests.

Only the parts the conversation tests need. Keep in step with the GDScript: check_port_drift() below
compares the constants and rule order it depends on. The UI rule for "nothing to say" lives in
scripts/ui/conversation_panel.gd (_next_exchange and _lesson_candidates); talk_turns() mirrors it.
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PUNCT = ".,!?;:\"'«»()"

# Threshold below which the UI treats the best pick as over the learner's new-word limit.
OVER_BUDGET_SCORE = -25.0

# QA cycle 8: fresh-learner talks. A learner who holds the starter set (STARTER_KNOWN words) and has not passed the
# second placement band (fewer than FRESH_BELOW known) introduces at most TALK_NEW_LIMIT distinct new words per talk.
# Words met earlier in the same talk are familiar for later picks (the caller puts them in ctx knowledge), but they
# are not marked known. Mirrors LessonPicker.talk_new_left in scripts/core/lesson_picker.gd.
TALK_NEW_LIMIT = 2
STARTER_KNOWN = 58
FRESH_BELOW = 117


def talk_new_left(known_count, introduced_in_talk):
    """How many more distinct new words this talk may introduce. 9999 when the per-talk limit does not apply."""
    if known_count < STARTER_KNOWN or known_count >= FRESH_BELOW:
        return 9999
    return max(0, TALK_NEW_LIMIT - introduced_in_talk)


def normalize(text):
    t = text.lower()
    for ch in PUNCT:
        t = t.replace(ch, " ")
    return t.split()


class Data:
    """Loads the real lexicon, exchanges, townsfolk and skill tree from the project folder."""

    def __init__(self, root=ROOT):
        self.root = root
        lex = json.load(open(os.path.join(root, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"]
        self.form_index = {}
        self.pictures_for = {}
        for w in lex:
            for f in w["forms"]:
                for tok in normalize(f):
                    cands = self.form_index.setdefault(tok, [])
                    if w["id"] not in cands:
                        cands.append(w["id"])
            if w.get("pic"):
                self.pictures_for[w["id"]] = w["pic"]
        world = json.load(open(os.path.join(root, "data", "sv", "world.json"), encoding="utf-8"))
        self.names = {}
        for n in world.get("npcs", []) + world.get("townsfolk", []):
            for tok in normalize(n["name"]):
                self.names[tok] = True
        self.npc_ids = sorted({n["id"] for n in world.get("townsfolk", []) + world.get("npcs", [])})
        raw = json.load(open(os.path.join(root, "data", "sv", "exchanges.json"), encoding="utf-8"))
        self.exchanges = raw["exchanges"]

    def exchanges_for(self, npc_id):
        return [e for e in self.exchanges if e["npc"] == npc_id or e["npc"] == "any"]


def analyze(data, text):
    lemmas, unknown, count = [], [], 0
    for tok in normalize(text.replace("*", " ")):
        if tok in data.names:
            continue
        count += 1
        if tok in data.form_index:
            lemmas.append(data.form_index[tok])
        else:
            unknown.append(tok)
    return {"lemmas": lemmas, "unknown_tokens": unknown, "token_count": count}


def new_lemmas(analysis, knowledge):
    out = []
    for cands in analysis["lemmas"]:
        if any(c in knowledge for c in cands):
            continue
        if cands[0] not in out:
            out.append(cands[0])
    return out


def score(data, ex, ctx):
    text = (ex["npc_line"] + " " + ex["model_reply"]).replace("{npc}", "")
    a = analyze(data, text)
    fresh = new_lemmas(a, ctx["knowledge"])
    out = {"id": ex["id"], "score": 0.0, "new_words": fresh, "eligible": True, "reason": ""}
    if ex.get("repair_only"):
        out.update(eligible=False, reason="repair only")
        return out
    if ex["topic"] not in ctx["unlocked_topics"]:
        out.update(eligible=False, reason="topic locked")
        return out
    # QA cycle 8: a line for learners who hold the starter set is not offered to a learner below it.
    if int(ex.get("min_known", 0)) > int(ctx.get("known_count", 0)):
        out.update(eligible=False, reason="needs more known words")
        return out
    if int(ex.get("min_friendship", 0)) > int(ctx["friendship"]):
        out.update(eligible=False, reason="needs more friendship")
        return out
    if "weather" in ex and ex["weather"] != ctx.get("weather", "sun"):
        out.update(eligible=False, reason="wrong weather")
        return out
    s = 0.0
    if ex["npc"] != "any" and ex["npc"] == ctx.get("speaker", ""):
        s += 9.0
    n_new = len(fresh)
    max_new = ctx["max_new"]
    if n_new > max_new:
        s -= 100.0 * (n_new - max_new)
    elif n_new == max_new:
        s += 10.0
    else:
        s += 6.0 - 2.0 * (max_new - n_new)
    pics = ex.get("pictures", []) + ex.get("followup_pictures", [])
    for lemma in fresh:
        p = data.pictures_for.get(lemma, "")
        if p and p in pics:
            s += 3.0
    due_hits = 0
    for cands in a["lemmas"]:
        if any(c in ctx["due"] for c in cands):
            due_hits += 1
    s += min(12.0, 4.0 * due_hits)
    for skill in ex.get("skills", []):
        s += 8.0 * float(ctx["weak"].get(skill, 0.0))
    recent = ctx["recent"]
    if ex["id"] in recent:
        idx = len(recent) - 1 - recent[::-1].index(ex["id"])
        age = len(recent) - 1 - idx
        s -= max(0.0, 30.0 - 4.0 * age)
    s -= 2.0 * max(0.0, float(ex.get("difficulty", 1)) - 1.0) * (1.0 if len(ctx["knowledge"]) < 40 else 0.0)
    out["score"] = s
    return out


def pick(data, candidates, ctx):
    """Mirrors LessonPicker.pick: own lines first, general small talk when nothing of their own fits.
    Returns {} or {"exchange", "new_words", "score"}; like the GDScript, the best eligible line is
    returned even when its score is negative."""
    speaker = ctx.get("speaker", "")
    own_best, own_score = {}, float("-inf")
    any_best, any_score = {}, float("-inf")
    for ex in candidates:
        r = score(data, ex, ctx)
        if not r["eligible"]:
            continue
        # QA cycle 8: the per-talk limit is hard. A line that would go over it is not picked, whatever its score.
        if len(r["new_words"]) > ctx.get("talk_left", 9999):
            continue
        if speaker != "" and ex["npc"] == speaker:
            if len(r["new_words"]) > ctx["max_new"] + 2:
                continue
            sc = r["score"] + 100.0 * max(0.0, len(r["new_words"]) - ctx["max_new"])
            if sc > own_score:
                own_score = sc
                own_best = {"exchange": ex, "new_words": r["new_words"], "score": sc}
        elif r["score"] > any_score:
            any_score = r["score"]
            any_best = {"exchange": ex, "new_words": r["new_words"], "score": r["score"]}
    if own_best and own_score > -25.0:
        return own_best
    if not any_best:
        return own_best
    if not own_best:
        return any_best
    return own_best if own_score >= any_score else any_best


def talk_turns(data, npc_id, max_turns=12, learner_max_new=2, unlocked=None, start_known=None):
    """Simulates one talk with a learner who answers each line correctly.

    Mirrors the UI rule in conversation_panel.gd: lines already said in this talk are left out before
    the pick, and a pick scoring below OVER_BUDGET_SCORE ends the talk ("nothing more to ask").
    Learner knowledge grows by the lemmas of every line said. Returns (lines, reason)."""
    unlocked = unlocked or {"greetings": True, "politeness": True, "cafe": True}
    knowledge = set(start_known or [])
    said, lines = [], []
    asked = set()   # lemmas of every line this person has said in this talk (QA cycle 4)
    for _ in range(max_turns):
        ctx = {"knowledge": {k: True for k in knowledge}, "due": {}, "weak": {}, "recent": list(said),
               "max_new": learner_max_new, "friendship": 0, "unlocked_topics": unlocked,
               "speaker": npc_id, "weather": "sun"}
        # A greeting (opener) starts a talk only; it is not offered once the talk is under way.
        # A question whose words were all said already in this talk is not asked again.
        cands = []
        for e in data.exchanges_for(npc_id):
            if e["id"] in said or (said and e.get("opener", False)):
                continue
            own = {c[0] for c in analyze(data, e["npc_line"])["lemmas"]}
            if own and own <= asked:
                continue
            cands.append(e)
        pk = pick(data, cands, ctx)
        if not pk or pk["score"] < OVER_BUDGET_SCORE:
            return lines, "nothing more to ask"
        e = pk["exchange"]
        lines.append((e["id"], list(pk["new_words"]), pk["score"]))
        said.append(e["id"])
        asked |= {c[0] for c in analyze(data, e["npc_line"])["lemmas"]}
        a = analyze(data, e["npc_line"] + " " + e["model_reply"])
        for cands_ in a["lemmas"]:
            knowledge.add(cands_[0])
        # QA cycle 5: a goodbye ends the talk once answered (same rule as conversation_panel.gd).
        if e.get("closing"):
            return lines, "goodbye"
    return lines, "turn cap"


def check_port_drift():
    """Compares the constants this port depends on with the GDScript sources. Returns a list of problems."""
    problems = []
    picker = open(os.path.join(ROOT, "scripts", "core", "lesson_picker.gd"), encoding="utf-8").read()
    panel = open(os.path.join(ROOT, "scripts", "ui", "conversation_panel.gd"), encoding="utf-8").read()
    for needle in ["s += 10.0", "s += 6.0 - 2.0 * (max_new - n_new)", "s -= 100.0 * (n_new - max_new)",
                   "s += 9.0", "min(12.0, 4.0 * due_hits)"]:
        if needle.replace("min(12.0", "minf(12.0") not in picker and needle not in picker:
            problems.append("lesson_picker.gd no longer has: %s" % needle)
    if "if not own_best.is_empty() and own_score > -25.0:" not in picker:
        problems.append("lesson_picker.gd own-line threshold changed")
    if "float(pick.get(\"score\", 0.0)) < -25.0" not in panel:
        problems.append("conversation_panel.gd over-budget threshold is not -25.0")
    for needle in ["const TALK_NEW_LIMIT := 2", "const STARTER_KNOWN := 58", "const FRESH_BELOW := 117",
                   "static func talk_new_left(", "if int(ex.get(\"min_known\", 0)) > int(ctx.get(\"known_count\", 0)):",
                   "if r.new_words.size() > int(ctx.get(\"talk_left\", 9999)):"]:
        if needle not in picker:
            problems.append("lesson_picker.gd no longer has: %s" % needle)
    for needle in ["\"talk_left\": talk_left", "_talk_budget_ids.append_array(pick.new_words)", "_talk_start_known = Learner.known_count()"]:
        if needle not in panel:
            problems.append("conversation_panel.gd no longer has: %s" % needle)
    if "_visit_used.has(String(e.get(\"id\", \"\")))" not in panel:
        problems.append("conversation_panel.gd no longer leaves out lines already said in the talk")
    # QA cycle 9: the new-word budget is decided at talk start, and the session ratio and success history feed it.
    for needle in ["_talk_max_new = Learner.allowed_new_words()", "\"max_new\": _talk_max_new",
                   "Learner.push_result(ok and not used_help)"]:
        if needle not in panel:
            problems.append("conversation_panel.gd no longer has: %s" % needle)
    for needle in ["var ratio := float(session_new) / maxf(1.0, float(session_tokens))", "if ratio > 0.05:"]:
        if needle not in picker:
            problems.append("lesson_picker.gd no longer has: %s" % needle)
    return problems


if __name__ == "__main__":
    d = Data()
    print("drift:", check_port_drift() or "none")
    for n in d.npc_ids[:3]:
        lines, why = talk_turns(d, n)
        print(n, len(lines), why, [l[0] for l in lines])
