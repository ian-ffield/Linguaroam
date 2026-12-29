"""Checks for the local-model fallback (0.9.86 prototype): the reply checker (Dialogue.llm_reply_ok) and the prompt
(Dialogue.model_body). No model runs here: canned replies stand in for the local model's output. Run from tools/:
python3 test_llm.py  (exit 1 on any failure)."""
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as t

eng = t.load_engine()
FAILS = []

def check(name, cond, detail=""):
    if not cond:
        FAILS.append("%s %s" % (name, detail))

fold = eng["fold"]
lex = json.load(open(os.path.join(t.ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"]
ALL = {}
for w in lex:
    for f in w.get("forms", [w.get("sv", "")]):
        for part in str(f).split(" "):
            ALL[fold(part.lower())] = True
STARTER = {fold(x) for x in ["jag", "bor", "och", "du", "är", "har", "bra", "tack", "ja", "nej", "här", "vad"]}
STARTER_ALLOWED = {x: True for x in STARTER}

# 1. Replies the learner can follow are accepted
good = [
    "Jag bor nära gymmet. Och du?",
    "Jag jobbar här. Och du, vad gillar du?",
    "Ja, lite trött. Och du?",
]
for r in good:
    check("accept: %r" % r, eng["llm_reply_ok"](r, ALL), "")

# 2. Replies to reject: English, too long, too many sentences, unknown words, empty
bad = {
    "English": "I live near the gym. And you?",
    "long": " ".join(["jag"] * 30) + ".",
    "three sentences": "Ja. Nej. Kanske. Och du?",
    "unknown words": "Blåbär sjunger mig. Kvällen dansar kraftigt till framtiden.",
    "two unknown words (a name and a word)": "Stockholm, så klart!",
    "empty": "   ",
}
for name, r in bad.items():
    check("reject %s: %r" % (name, r), not eng["llm_reply_ok"](r, ALL), "")

# 3. The learner's own words decide: with only starter words known, "nära gymmet" is one unknown word too many
check("starter words: two unknown words rejected", not eng["llm_reply_ok"]("Jag bor nära gymmet. Och du?", STARTER_ALLOWED), "")
check("starter words: one unknown word still allowed", eng["llm_reply_ok"]("Jag bor här. Och du, nära?", STARTER_ALLOWED), "")

# 4. The prompt carries the NPC's own profile lines and the rule not to invent facts
ctx = t.ctx_for("viktor")
body = eng["model_body"]("Viktor", [{"role": "user", "content": "Hej!"}], "llama3.2", ctx)
system = body["messages"][0]["content"]
check("prompt has Viktor's home", "Nära gymmet" in system, system[:200])
check("prompt has Viktor's work", "personlig tränare" in system, system[:200])
check("prompt says do not invent", "Do not invent" in system, "")
check("prompt is not streaming", body["stream"] is False, "")
check("prompt keeps the learner's line last", body["messages"][-1]["content"] == "Hej!", "")
check("prompt caps the reply length", body["max_tokens"] <= 80, str(body.get("max_tokens")))
check("prompt uses llama.cpp fields", "options" not in body and body["temperature"] == 0.3, str(sorted(body.keys())))
empty = eng["model_body"]("Nobody", [], "llama3.2", {"profile": {}})
check("no-profile prompt says no facts", "no facts about yourself" in empty["messages"][0]["content"], "")

# 5. Fact questions are never given to the model; opinions and help are (0.9.87)
for q in ["Var är apoteket?", "Hur långt är det till skolan?", "När öppnar caféet?", "Hur gammal är du?",
          "Hur mycket kostar en kaffe?", "Har du en katt?", "Vad heter din syster?"]:
    check("fact question goes to rules: %r" % q, eng["is_fact_question"](q), "")
for q in ["Vad tycker du om musik?", "Kan du hjälpa mig med bussen?", "Vad är din favoritmat?", "Hur mår du?"]:
    check("opinion or help goes to the model: %r" % q, not eng["is_fact_question"](q), "")

print("LLM checks:", "failed: %d" % len(FAILS) if FAILS else "all passed")
for f in FAILS:
    print("  - " + f)
sys.exit(1 if FAILS else 0)
