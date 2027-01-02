#!/usr/bin/env python3
"""Regression checks for the placement test's typed-answer rule (QA cycle 1).

placement.gd submit(): a typed answer counts for a word when it is close (similarity >= 0.8) to one of the word's
forms. Before this cycle, that let a real different word pass as a near miss: "hennes" for "hon" (she), "igen"
for "ingen" (nobody), "sten" for "ost" (cheese), "allt" for "kallt" (cold). The fix: a typed answer that is an
exact form of a different word in the test is not counted as a near miss. Own forms and typos still count.

This file mirrors the GDScript rule in Python on the real lexicon. Godot is not run here, so the GDScript itself
is checked only by reading it and by the syntax checks in the handoff.

Run:  python3 tools/test_placement.py
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORDS = json.load(open(os.path.join(ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"]
PUNCT = ".,!?;:\"'«»()"
FAILS = []
CHECKS = [0]


def check(name, cond, detail=""):
    CHECKS[0] += 1
    if not cond:
        FAILS.append(name)
        print("FAIL  %s  %s" % (name, detail))


def normalize(text):
    t = text.lower()
    for ch in PUNCT:
        t = t.replace(ch, " ")
    return " ".join(t.split())


def levenshtein(a, b):
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def similarity(a, b):
    longest = max(len(a), len(b))
    if longest == 0:
        return 1.0
    return 1.0 - levenshtein(a, b) / longest


def forms_of(w):
    return [normalize(f) for f in w["forms"]]


def other_word_form(u, w, all_words):
    """placement.gd _is_other_word_form: u is an exact form of a different word."""
    for other in all_words:
        if other["id"] == w["id"]:
            continue
        if u in forms_of(other):
            return True
    return False


def produce_ok_new(answer, w, all_words):
    """placement.gd submit() for kind 'produce', after this cycle."""
    u = normalize(answer)
    if not u:
        return False
    other = other_word_form(u, w, all_words)
    for form in forms_of(w):
        if u == form or (not other and similarity(u, form) >= 0.8):
            return True
    return False


def produce_ok_old(answer, w, all_words):
    """placement.gd submit() for kind 'produce', before this cycle (for the before/after count)."""
    u = normalize(answer)
    if not u:
        return False
    return any(similarity(u, form) >= 0.8 for form in forms_of(w))


# 1. Own forms are always accepted (no false negatives on the correct answer).
own_rejected = []
for w in WORDS:
    for f in w["forms"]:
        if not produce_ok_new(f, w, WORDS):
            own_rejected.append((w["id"], f))
check("every lexicon form is accepted for its own word", not own_rejected, str(own_rejected[:5]))

# 2. Typos of a word's own form are still accepted: drop one interior letter from each long own form
#    (a one-letter slip). Typos that happen to spell another word are excluded, since those are rejected by design.
typo_tested = 0
typo_rejected = []
for w in WORDS:
    for f in forms_of(w):
        if len(f) < 5:
            continue
        typo = f[:2] + f[3:]
        if typo in forms_of(w) or other_word_form(typo, w, WORDS):
            continue
        typo_tested += 1
        if not produce_ok_new(typo, w, WORDS):
            typo_rejected.append((w["id"], f, typo))
check("own-form typos are still accepted (%d tested)" % typo_tested, typo_tested >= 50 and not typo_rejected,
      str(typo_rejected[:5]))

by_id = {}
for w in WORDS:
    by_id.setdefault(w["forms"][0], w)

# 3. Every cross-word near miss is rejected: a typed form of word B is not accepted for word A.
near_miss_old = 0
near_miss_new = 0
examples_new = []
for a in WORDS:
    for b in WORDS:
        if a["id"] == b["id"]:
            continue
        for typed in forms_of(b):
            if not typed:
                continue
            if produce_ok_old(typed, a, WORDS) and typed not in forms_of(a):
                near_miss_old += 1
                if produce_ok_new(typed, a, WORDS):
                    near_miss_new += 1
                    examples_new.append((a["id"], typed, b["id"]))
check("no cross-word form is accepted as a near miss after the fix", near_miss_new == 0, str(examples_new[:5]))
check("the old rule accepted some cross-word forms (the defect exists in this lexicon)", near_miss_old > 0)

# 4. The named examples from the QA run are rejected.
named = [("hon", "hennes"), ("ingen", "igen"), ("ost", "sten"), ("kall", "allt")]
for target, typed in named:
    w = by_id.get(target) or next((x for x in WORDS if target in x["forms"]), None)
    if w is None:
        continue
    check("named case: %r is not accepted for %r" % (typed, target), not produce_ok_new(typed, w, WORDS))

# 5. The debug hook (0.9.84) can only be reached from a debug-build button, and production never calls it.
#    Static checks: the GDScript cannot run here, so these read the source.
GD = os.path.join(ROOT, "scripts")
def read_gd(rel):
    return open(os.path.join(GD, rel), encoding="utf-8").read()
placement_gd = read_gd(os.path.join("core", "placement.gd"))
window_gd = read_gd(os.path.join("ui", "placement_window.gd"))
check("placement.gd has force_next and the forced branch", "func force_next(" in placement_gd and "if not _forced.is_empty():" in placement_gd)
check("the random draw is still the default path after the forced branch",
      placement_gd.index("if not _forced.is_empty():") < placement_gd.index("var w: Dictionary = pool[rng.randi_range"))
check("force_next is called only from the window's debug handler",
      [l for l in window_gd.split("\n") if "force_next(" in l] == ["\t\ttest.force_next(String(_debug_force[0]), String(_debug_force[1]))"])
debug_btn = window_gd.index('OS.get_environment("LINGUAROAM_DEV_TOOLS") == "1" and not level_test')
check("the debug button is shown only with LINGUAROAM_DEV_TOOLS=1, outside the level test",
      0 < debug_btn < window_gd.index(", _debug_hon)"), "")
check("_debug_hon is the debug button callback and its definition (plus one comment)",
      window_gd.count("_debug_hon") == 3 and window_gd.count("func _debug_hon()") == 1 and window_gd.count(", _debug_hon)") == 1)
check("the production 'Start the test' path does not set a forced question", "_debug_force = [\"hon\"" not in window_gd.split("func _begin()")[0])

print("Typed-answer rule: cross-word near misses accepted before this cycle: %d, after: %d (lexicon %d words)"
      % (near_miss_old, near_miss_new, len(WORDS)))
print("Checks: %d, failed: %d" % (CHECKS[0], len(FAILS)))
sys.exit(1 if FAILS else 0)
