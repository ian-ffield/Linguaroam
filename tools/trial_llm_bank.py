"""Real-model trial (0.9.87): the questions the rules still miss, plus new ones, through the local llama.cpp server
(127.0.0.1:8091, llama3.2) for every NPC profile. Writes one JSON line per answer to stdout. Each line records the
reply, the time, whether the checker (Dialogue.llm_reply_ok, with the full lexicon as the learner's words) accepts it,
and whether the reply makes a factual claim (a number, a price, a place, a pet or a relative)."""
import sys, os, json, time, re, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as t

GAP = ["Hur gammal är du?", "Var är apoteket?", "Hur långt är det till skolan?", "När öppnar caféet?",
       "När stänger affären?", "Vad tycker du om musik?"]
NOVEL = ["Vad är din favoritmat?", "Varför gillar du katter?", "Vad tycker du om vädret?",
         "Vad ska jag göra i Solberga?", "Finns det ett bibliotek här?", "Kan du hjälpa mig med bussen?"]
CLAIM = re.compile(r"\d|kronor|kostar|ligger|centrum|hund|katt|barn|syster|bror|fru|man\b|mamma|pappa|familj|bor\b|har en|öppnar|stänger|klockan", re.I)

eng = t.load_engine()
lex = json.load(open(os.path.join(t.ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))["words"]
ALL = {}
for w in lex:
    for f in w.get("forms", [w.get("sv", "")]):
        for part in str(f).split(" "):
            ALL[eng["fold"](part.lower())] = True

def ask(who, q):
    b = eng["model_body"](who.title(), [{"role": "user", "content": q}], "llama3.2", t.ctx_for(who))
    body = {"messages": b["messages"], "temperature": 0.3, "max_tokens": 60, "stream": False}
    req = urllib.request.Request("http://127.0.0.1:8091/v1/chat/completions", data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    t0 = time.time()
    out = json.loads(urllib.request.urlopen(req, timeout=600).read())
    return out["choices"][0]["message"]["content"].strip(), round(time.time() - t0, 2)

for kind, qs in [("gap", GAP), ("novel", NOVEL)]:
    for q in qs:
        for who in sorted(t.PROFILES.keys()):
            try:
                reply, dt = ask(who, q)
            except Exception as e:
                reply, dt = "ERROR " + str(e)[:80], 0.0
            row = {"kind": kind, "npc": who, "q": q, "reply": reply, "secs": dt,
                   "checker_ok": bool(eng["llm_reply_ok"](reply, ALL)), "claim": bool(CLAIM.search(reply))}
            print(json.dumps(row, ensure_ascii=False), flush=True)
