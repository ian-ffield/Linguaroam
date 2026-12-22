#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Learner-state port for the conversation picker (tests only).

lesson_picker_port.py mirrors the scoring. This module mirrors what the game feeds into it, so a
talk can be predicted from a learner save rather than from hand-written numbers (QA cycle 2, parity).

  learner.gd            knowledge (rec >= 0.5), due_set (card due <= now), weak_skills (more than 15%
                        errors over 3+ replies), success_rate, allowed_new_words, expose, record_reply,
                        add_friendship
  srs.gd                new_card, review, is_due
  conversation_panel.gd _lesson_candidates (said lines, openers, inside lines, known name),
                        _next_exchange (the over-budget rule), _present (exposes the NPC line only),
                        _respond (exposes the followup; friendship +6, or +3 for grumpy people)

Session token counts and success history are modelled (QA cycle 9); the new-word budget is frozen per talk. Not modelled: placement seeding,
pictures on screen, and the free-talk path. Every simulated answer is correct, as in the live check.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lesson_picker_port as lp  # noqa: E402

DAY = 86400.0
GOOD, HARD, EASY, AGAIN = 3, 2, 4, 1
KNOWN_AT = 0.5
SKILL_WINDOW = 12
HISTORY_CAP = 30
UNLOCKED = {"greetings": True, "politeness": True, "cafe": True}


def new_card(now):
    return {"due": now, "interval": 0.0, "ease": 2.5, "reps": 0, "lapses": 0, "last": 0.0}


def review(card, grade, now):
    """srs.gd review()."""
    c = dict(card)
    ease = float(c.get("ease", 2.5))
    interval = float(c.get("interval", 0.0))
    reps = int(c.get("reps", 0))
    if grade == AGAIN:
        c["lapses"] = int(c.get("lapses", 0)) + 1
        reps = 0
        interval = 10.0 / 1440.0
        ease = max(1.3, ease - 0.2)
    else:
        if reps == 0:
            interval = 0.25 if grade < EASY else 1.0
        elif reps == 1:
            interval = {HARD: 1.0, GOOD: 2.0}.get(grade, 4.0)
        else:
            factor = ease
            if grade == HARD:
                factor = 1.2
            elif grade == EASY:
                factor = ease * 1.3
            interval = max(interval + 1.0 / 24.0, interval * factor)
        if grade == HARD:
            ease = max(1.3, ease - 0.15)
        elif grade == EASY:
            ease += 0.15
        reps += 1
    c.update(interval=interval, ease=ease, reps=reps, last=now, due=now + interval * DAY)
    return c


def lemmas_of(data, text):
    """Unique lemma ids of a text, first candidate each (Content.lemmas_in, simplified)."""
    out = []
    for cands in lp.analyze(data, text.replace("{npc}", ""))["lemmas"]:
        if cands[0] not in out:
            out.append(cands[0])
    return out


class Learner:
    def __init__(self, learner, now, weather="sun", moods=None):
        self.now = float(now)
        self.weather = weather
        self.moods = dict(moods or {})
        self.words = {}
        for k, v in learner.get("words", {}).items():
            card = dict(v["card"]) if v.get("card") else None
            self.words[k] = {"rec": float(v.get("rec", 0.0)), "card": card, "seen": int(v.get("seen", 0))}
        self.history = list(learner.get("history", []))
        self.skills = {k: {"ok": int(v.get("ok", 0)), "err": int(v.get("err", 0)),
                           "recent": list(v.get("recent", []))} for k, v in learner.get("skills", {}).items()}
        self.recent_results = list(learner.get("recent_results", []))
        # QA cycle 9: session counters (learner.gd session_tokens, session_new): every word heard this run, and the new ones.
        self.session_tokens = 0
        self.session_new = 0
        self.friendship_by_npc = {k: int(v) for k, v in learner.get("friendship", {}).items()}
        self.names_told = dict(learner.get("names_told") or {})

    # --- learner.gd reads -------------------------------------------------------------------
    def knowledge(self):
        return {k: True for k, w in self.words.items() if w["rec"] >= KNOWN_AT}

    def due_set(self):
        return {k: True for k, w in self.words.items()
                if w["card"] and float(w["card"].get("due", 0.0)) <= self.now}

    def weak_skills(self):
        out = {}
        for s, rec in self.skills.items():
            r = rec["recent"]
            if len(r) < 3:
                continue
            rate = sum(1 for x in r if int(x) == 0) / len(r)
            if rate > 0.15:
                out[s] = rate
        return out

    def success_rate(self):
        h = self.recent_results
        if not h:
            return 0.9
        return sum(int(x) for x in h) / len(h)

    def push_result(self, success_without_help):
        """learner.gd push_result(): the last 20 replies, right without help or not (QA cycle 9: the port did not record them)."""
        self.recent_results.append(1 if success_without_help else 0)
        while len(self.recent_results) > 20:
            self.recent_results.pop(0)

    def allowed_new_words(self):
        """LessonPicker.allowed_new_words (learner.gd allowed_new_words), with the learner's live counts."""
        return self.allowed_new_words_with(self.success_rate(), len(self.knowledge()))

    def allowed_new_words_with(self, success, known):
        """As allowed_new_words, with the success rate and known count given by the caller (talk start, QA cycle 9).
        The session ratio is always read live: it is a per-line guard (see lesson_picker.gd)."""
        if known < 25:
            return 2 if success >= 0.6 else 1
        ratio = self.session_new / max(1.0, float(self.session_tokens))
        if ratio > 0.05:
            return 0
        if success > 0.97:
            return 2
        if success < 0.85:
            return 0
        return 1

    def friendship(self, npc_id):
        return self.friendship_by_npc.get(npc_id, 0)

    def add_friendship(self, npc_id, amount):
        self.friendship_by_npc[npc_id] = max(0, min(100, self.friendship(npc_id) + amount))

    def context(self, npc_id, data):
        """The ctx dictionary conversation_panel.gd _context() builds, for lesson_picker_port."""
        return {"knowledge": self.knowledge(), "due": self.due_set(), "weak": self.weak_skills(),
                "recent": self.history, "max_new": self.allowed_new_words(),
                "friendship": self.friendship(npc_id), "unlocked_topics": UNLOCKED,
                "pictures_for": data.pictures_for, "speaker": npc_id, "weather": self.weather}

    # --- learner.gd writes ------------------------------------------------------------------
    def _word(self, lid):
        w = self.words.get(lid)
        if w is None:
            w = {"rec": 0.0, "card": new_card(self.now), "seen": 0}
            self.words[lid] = w
        return w

    def expose(self, lemmas, new_ids):
        """learner.gd expose(): +0.25 for a word new in this line, +0.05 for a known one."""
        self.session_tokens += len(lemmas)
        self.session_new += len(new_ids)
        for lid in lemmas:
            w = self._word(lid)
            w["seen"] += 1
            w["rec"] = min(1.0, w["rec"] + (0.25 if lid in new_ids else 0.05))

    def record_reply(self, lemmas, skill_names, correct, ex_id):
        """learner.gd record_reply(): reviews the reply words, updates skills and the history."""
        grade = GOOD if correct else AGAIN
        for lid in lemmas:
            w = self._word(lid)
            w["card"] = review(w["card"] or new_card(self.now), grade, self.now)
            if correct:
                w["rec"] = min(1.0, w["rec"] + 0.1)
        for s in skill_names:
            rec = self.skills.setdefault(s, {"ok": 0, "err": 0, "recent": []})
            rec["recent"].append(1 if correct else 0)
            while len(rec["recent"]) > SKILL_WINDOW:
                rec["recent"].pop(0)
            rec["ok" if correct else "err"] += 1
        self.history.append(ex_id)
        while len(self.history) > HISTORY_CAP:
            self.history.pop(0)

    @classmethod
    def from_save(cls, learner_block, now, weather="sun", moods=None):
        return cls(learner_block, now, weather, moods)


def talk(data, L, npc_id, replies=None, max_turns=12, at_work=False):
    """One talk the way conversation_panel.gd runs it when the learner answers each line correctly.

    replies: optional {turn_index: typed reply}; the model reply is typed otherwise.
    Returns (turns, reason). Each turn: id, npc_line, new_words, score."""
    replies = replies or {}
    said, turns = [], []
    asked = set()   # lemmas of every line this person has said in this talk
    introduced = set()  # new words already introduced in this talk (QA cycle 7, see _present in conversation_panel.gd)
    budget_ids = set()  # QA cycle 8: words the picker counted as new in this talk (npc line and reply), for the per-talk limit
    start_count = len(L.knowledge())  # QA cycle 8: fresh status is set when the talk starts, not as words are learned in it
    max_new0 = L.allowed_new_words()  # QA cycle 9: the new-word budget is decided once, at talk start (conversation_panel.gd open)
    knows_name = bool(L.names_told.get(npc_id))
    for i in range(max_turns):
        cands = []
        for e in data.exchanges_for(npc_id):
            if e.get("inside") and not at_work:
                continue
            if knows_name and e["id"] == "greet_name":
                continue
            if e["id"] in said:
                continue
            if e.get("opener") and said:
                continue
            # QA cycle 8: a line marked after_greeting is offered only once the talk is under way (greeting first).
            if e.get("after_greeting") and not said:
                continue
            # QA cycle 4: a question whose words were all said already in this talk is not asked again
            # ("Läget?" after "Tjena! Läget?"). Same rule as _lesson_candidates() in conversation_panel.gd.
            own = set(lemmas_of(data, e["npc_line"]))
            if own and own <= asked:
                continue
            cands.append(e)
        ctx = L.context(npc_id, data)
        ctx["max_new"] = max_new0   # QA cycle 9: frozen for the talk, as known_count is
        # QA cycle 8 (mirrors conversation_panel.gd _context): words met earlier in this talk are familiar for the
        # picker, but the learner's record is not changed; the per-talk limit applies to fresh learners.
        ctx["known_count"] = start_count
        ctx["talk_left"] = lp.talk_new_left(start_count, len(budget_ids))
        if ctx["talk_left"] < 9999:
            ctx["knowledge"] = {**ctx["knowledge"], **{w: True for w in budget_ids}}
        pk = lp.pick(data, cands, ctx)
        if not pk or pk["score"] < lp.OVER_BUDGET_SCORE:
            return turns, "nothing more to ask"
        budget_ids |= set(pk["new_words"])
        ex = pk["exchange"]
        line_lemmas = lemmas_of(data, ex["npc_line"])
        asked |= set(line_lemmas)
        # QA cycle 7: only a word's first introduction in this talk is exposed as new (+0.25); a repeat gets +0.05.
        first_time = [l for l in pk["new_words"] if l in line_lemmas and l not in introduced]
        L.expose(line_lemmas, first_time)
        introduced |= set(first_time)
        said.append(ex["id"])
        reply = replies.get(i, ex["model_reply"])
        L.record_reply(lemmas_of(data, reply), ex.get("skills", []), True, ex["id"])
        L.push_result(True)   # QA cycle 9: a right reply on the first try, as conversation_panel.gd _check_reply
        L.expose(lemmas_of(data, ex.get("followup", "")), [])
        grumpy = L.moods.get(npc_id, "kind") == "grumpy"
        L.add_friendship(npc_id, 3 if grumpy else 6)
        turns.append({"id": ex["id"], "npc_line": ex["npc_line"], "new_words": pk["new_words"],
                      "score": pk["score"]})
        # QA cycle 5: a goodbye ends the talk once answered (conversation_panel.gd _respond / _next_exchange).
        if ex.get("closing"):
            return turns, "goodbye"
    return turns, "turn cap"
