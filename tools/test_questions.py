"""Question bank (0.9.85): every question a learner might ask should get a logical reply from the NPC, not a generic
sidestep. Each question is run for each NPC in PEOPLE; a reply that is one of the generic sidesteps counts as a miss.
Run from the tools folder: python3 test_questions.py  (prints a table and the misses; exit 1 when any miss is found
in the categories listed in MUST_ANSWER)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as t

# Questions by kind. Each has the kind of answer that counts as logical: a fact, a yes/no, or an honest "I don't know".
BANK = {
    "personal": ["Vad heter din hund?", "Har du en hund?", "Vad heter din katt?", "Har du en katt?", "Har du syskon?",
                 "Vad heter din syster?", "Vad heter din bror?", "Har du barn?", "Vad heter din dotter?", "Har du familj?",
                 "Var bor du?", "Var kommer du ifrån?", "Vad jobbar du med?", "Vad gillar du?", "Hur gammal är du?",
                 "Vad heter du?", "Hur mår du?", "Har du en fru?", "Vad har du för hobby?", "Spelar du något instrument?"],
    "place": ["Var ligger biblioteket?", "Var är apoteket?", "Hur kommer jag till stationen?", "Vad finns det i parken?",
              "Var kan jag köpa bröd?", "Finns det en bank här?", "Var ligger torget?", "Hur långt är det till skolan?"],
    "time": ["Hur mycket är klockan?", "Vilken dag är det idag?", "När öppnar caféet?", "När stänger affären?",
             "Hur länge har du jobbat här?", "Vad är det för väder idag?"],
    "shop": ["Hur mycket kostar en kaffe?", "Har ni bröd?", "Vad kostar en biljett?", "Har ni fisk?", "Säljer ni mjölk?",
             "Vad kostar ett gymkort?"],
    "opinion": ["Tycker du om Solberga?", "Vad tycker du om musik?", "Är det kallt idag?", "Är du trött?",
                "Gillar du fotboll?", "Tycker du om att baka?"],
    "general": ["Vad är Sveriges huvudstad?", "Hur många invånare finns det i Solberga?", "Varför är du här?",
                "Hur gör man bullar?", "Vad betyder «fika»?", "Vad heter Sveriges största sjö?"],
}

# Replies that sidestep a question without answering it (generic lines the talk falls back to)
GENERIC = ["Det berättar jag kanske en annan gång", "Det frågar man inte", "Familjen är viktig för mig",
           "Hundar är fina", "Katter är så mysiga", "Musik är härlig", "Jaså? Berätta mer", "Hmm, det vet jag inte säkert",
           "Hmm, jag förstår inte riktigt", "Förlåt, jag förstår inte", "Vad menar du med", "Haha! Det är en hemlighet",
           "Okej, det gör inget. Vi pratar om något annat", "Javisst! Kom in", "Det vet jag inte", "Det förstår jag inte"]

MUST_ANSWER = ["personal", "place", "time", "shop", "opinion"]

def is_generic(sv):
    return any(g.lower() in sv.lower() for g in GENERIC)

def main():
    eng = t.load_engine()
    who_list = sorted(set(t.PEOPLE.keys()) | set(t.PROFILES.keys()))  # every NPC profile in chat.json
    misses = {}
    total = {}
    examples = []
    for kind, qs in BANK.items():
        for q in qs:
            for who in who_list:
                st = eng["new_state"]()
                eng["opening"](st, t.ctx_for(who))
                r = eng["turn"](q, st, t.ctx_for(who))
                total[kind] = total.get(kind, 0) + 1
                if is_generic(r["sv"]):
                    misses[kind] = misses.get(kind, 0) + 1
                    if len(examples) < 400:
                        examples.append((kind, who, q, r["sv"]))
    print("%-10s %8s %8s" % ("kind", "asked", "generic"))
    for kind in BANK:
        print("%-10s %8d %8d" % (kind, total.get(kind, 0), misses.get(kind, 0)))
    print("npcs:", len(who_list), "questions:", sum(len(v) for v in BANK.values()))
    seen = set()
    for kind, who, q, sv in examples:
        key = (kind, q)
        if key in seen:
            continue
        seen.add(key)
        print("MISS %-9s %-8s %-40s => %s" % (kind, who, q, sv[:90]))
    bad = sum(misses.get(k, 0) for k in MUST_ANSWER)
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
