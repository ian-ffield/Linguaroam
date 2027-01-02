#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Curveball sweep across the CEFR ladder: every step (A1.0 to C2.20) plays a wide bank of off-script learner lines.

The bank covers what a real learner says that the talk did not plan for: questions back, changes of subject, filler and
hesitation, requests to repeat, English and mixed-language lines, gibberish, money and bargaining, opinions, compliments,
insults, emotions, corrections of the NPC, several questions in one turn, numbers, slang, meta remarks, grammar and typing
mistakes, and multi-turn chains (changes of mind, a return visit, a goodbye that is not the end).

For each ladder step the talk gets that step's tutor profile (cefr.gd label -> tutor.gd level). Every talk is played
through the talk engine. Checks on every NPC reply:
  FAIL (exit code 1):
    * a crash in the engine;
    * an empty reply, the same line twice in a row, two questions in one reply, English in a Swedish reply;
    * a reply longer than word_cap(level) words for the learner's tutor level;
    * the talk ended without a goodbye from the learner;
    * the scenario's own rules (words it must not produce, words it must produce).
  REVIEW (listed in the report, not a failure):
    * a repair question "Vad menar du med ...?" (may be right for a real unknown word, so a person checks it);
    * a reply that repeats more than three words of the learner's line back word for word.
The report (first argument; default linguaroam-curveball-report.txt in the system temp folder, so the project folder
is never written) has the summary per CEFR band and every failed or reviewed transcript.

Usage: python3 tools/test_curveball_levels.py [report.txt]     exit 0 = no failures, 1 = a failure (the report says which)."""
import os, re, sys, tempfile, traceback
from collections import defaultdict
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dialogue as td

ENG = td.load_engine()
td.build_glossary(ENG)
TUTOR = td.TUTOR
CEFR = td.load_module("cefr.gd")
ENGLISH_MARKS = [" the ", " I ", " you ", " and ", " is ", " want ", " please ", " what ", " sorry "]
GOODBYE = ["hej då", "hejdå", "adjö", "vi ses", "ha det bra", "ha en bra dag", "tack för hjälp", "tack för idag", "tack, hej", "tack och hej"]
BANDS = ["A1", "A2", "B1", "B2", "C1", "C2"]

# Hand-written scenarios with rules. hasnt: words no reply may contain. has: words the last reply must contain.
# goodbye: the learner's last line is a goodbye, so the talk may end. kw: extra context for the talk.
SCENARIOS = [
    ("Café: weather mid-order", "astrid", ["Hej! Hur mår du?", "Bra, tack! Det är fint väder idag, eller hur?",
        "en kaffe, tack", "Tack! Och det är väldigt varmt här."], {"has": "varmt", "hasnt": ["menar"]}),
    ("Café: has she been there", "astrid", ["Hej! Hur mår du?", "Jag ska flytta till Stockholm nästa vecka.",
        "Har du varit där?"], {"hasnt": ["har vi inte"]}),
    ("Café: compliment on the cake", "astrid", ["Hej!", "Din kaka ser jättegod ut!"], {"has": "Tack", "hasnt": ["menar"]}),
    ("Café: asks her to repeat", "astrid", ["Förlåt, jag förstår inte. Kan du säga det igen?"],
        {"has": "Vad får det lov att vara", "hasnt": ["Hur menar du"]}),
    ("Café: then (då) ends an order", "astrid", ["Tack, en kaffe då."], {"hasnt": ["förstod"]}),
    ("Café: kronor in a long sentence", "astrid", ["Hej, jag skulle vilja ha en kaffe och en bulle, men jag har bara tjugo kronor."],
        {"hasnt": ["menar du med «kronor»"], "kw": {"kronor": 20}}),
    ("Café: what is best", "astrid", ["Vet inte. Vad är bäst?"], {"has": "Vi har"}),
    ("Café: her dog", "astrid", ["Vad heter din hund?"], {"hasnt": ["Fråga Eva"]}),
    ("Station: late, then leaves", "erik", ["Hej! Förlåt att jag är sen!", "Jag måste springa, hej då!"], {"goodbye": True}),
    ("Shop: rambling chatter", "maja", ["Hej! Det regnar så mycket idag.", "Jag tänker på att flytta till landet.",
        "Har du bott här länge?"], {"has_at": (2, "Berätta mer")}),
    ("Elsa: sudden question", "elsa", ["Hej Elsa!", "Vad gör du på fritiden?", "Gillar du musik?",
        "Jag gillar musik också. Hej då!"], {"goodbye": True, "max_count": {"Jag lyssnar mycket när jag går": 1}}),
    ("Gym: prices, then leaves", "viktor", ["Hej! Hur mycket kostar ett gymkort?", "Hm, det är dyrt. Tack ändå.",
        "Hej då!"], {"goodbye": True}),
]

# Single lines the talk did not plan for, said to each shopkeeper or passer-by.
PROBES = [
    # questions back and getting to know each other
    ("astrid", "Och du, hur mår du?"), ("astrid", "Vad gör du på jobbet?"), ("astrid", "Hur gammal är du?"),
    ("astrid", "Bor du här i stan?"), ("astrid", "Har du barn?"), ("erik", "Hur länge har du jobbat här?"),
    ("maja", "Vad heter du?"), ("viktor", "Har du tränat förut?"), ("elsa", "Var kommer du ifrån?"),
    # changes of subject
    ("astrid", "Har du sett fotbollen igår?"), ("erik", "Det snöar i Stockholm nu."), ("maja", "Jag har en ny bil."),
    ("viktor", "Min syster ska gifta sig."), ("elsa", "Jag läser ett språk just nu."), ("astrid", "Jag är så trött idag."),
    ("erik", "Jag väntar på min buss."), ("maja", "Jag tappade min plånbok."), ("viktor", "Jag var sjuk förra veckan."),
    ("astrid", "Jag ska träffa min vän här sen."), ("erik", "Jag är jätteglad idag!"),
    # filler and hesitation
    ("astrid", "Hmm..."), ("erik", "Öh, ja..."), ("maja", "Eh, vad heter det..."), ("viktor", "..."), ("elsa", "Ööh"),
    ("astrid", "Mm."), ("erik", "Ja, ja, ja."),
    # requests to repeat, or to slow down
    ("astrid", "Va?"), ("erik", "Vad sa du?"), ("maja", "Kan du prata långsammare?"), ("elsa", "Vad betyder det?"),
    ("viktor", "Kan du säga det på engelska?"), ("astrid", "Vad menar du?"),
    # English, and mixed languages
    ("astrid", "Thank you, that's all."), ("erik", "Can I buy a ticket?"), ("maja", "Sorry, I'm new here."),
    ("viktor", "How much is it?"), ("elsa", "Okay, sure."), ("astrid", "Okay, en kaffe please."),
    ("erik", "Jag want a ticket to Uppsala, please."),
    # gibberish and nonsense
    ("astrid", "Blabla kaka fisk"), ("erik", "Xyzzy plugh"), ("maja", "asdf qwer"), ("elsa", "Hahaha 😂"),
    # money and bargaining
    ("astrid", "Kan jag betala med kort?"), ("erik", "Kan jag få rabatt?"), ("maja", "Det är för dyrt!"),
    ("viktor", "Har du några billigare?"), ("elsa", "Vad kostar det med moms?"), ("astrid", "Kan jag betala senare?"),
    ("erik", "Hur mycket får du betalt?"),
    # opinions and recommendations
    ("astrid", "Vad tycker du om kaffet här?"), ("maja", "Vad rekommenderar du?"), ("erik", "Vilken tåg är bäst?"),
    ("viktor", "Är det svårt att jobba här?"), ("elsa", "Vad är din favoritmat?"),
    # compliments, flirting, rudeness
    ("astrid", "Du är jättesöt."), ("viktor", "Du är snygg idag."), ("erik", "Du är dum."),
    ("maja", "Det här är ju larvigt!"), ("elsa", "Du pratar konstigt."),
    # thanks and goodbyes
    ("astrid", "Tack så mycket!"), ("erik", "Hej då, ha en bra dag!"), ("maja", "Ha det bra!"), ("viktor", "Adjö!"),
    ("elsa", "Tack, tack, tack."),
    # no, yes, maybe, not today
    ("astrid", "Nej, jag vill inte ha något."), ("astrid", "Ja, nej, kanske."), ("erik", "Nej tack, inte idag."),
    ("maja", "Jo, jo."),
    # corrections of the NPC
    ("astrid", "Nej, jag menade tre bullar."), ("erik", "Jag sa två biljetter, inte en."),
    # several questions in one turn, numbers, slang, meta
    ("astrid", "Hur mår du och vad har du för bullar idag?"), ("astrid", "Tre kaffe och två bullar, tack."),
    ("astrid", "Läget?"), ("erik", "Typiskt!"), ("maja", "Gött!"), ("viktor", "Det här är ett spel, eller hur?"),
    ("elsa", "Är du en robot?"),
    # long remarks, grammar and typing mistakes
    ("maja", "Jag vill ha en kaffe och två bullar för min barn, och sen vill jag också ha lite mjölk och bröd, "
             "men jag har inte så mycket pengar idag, så jag vet inte om det går."),
    ("astrid", "Jag har inte pengar."), ("astrid", "en kafe tack"), ("erik", "Jag har glömt min biljett hemma."),
    ("maja", "Säljer ni tandborstar?"), ("elsa", "Vad finns i affären?"), ("viktor", "Hur sent är ni öppna?"),
    ("astrid", "När stänger ni idag?"), ("erik", "Går tåget till Göteborg också?"),
]

# Advanced and real-life lines a B1 to C2 learner says: complex sentences, hypotheticals, opinions, complaints, invitations.
ADVANCED = [
    ("astrid", "Eftersom jag inte har hunnit handla i veckan skulle jag vilja köpa lite av varje, om det går."),
    ("astrid", "Jag hade tänkt köpa en kaffe, men jag ändrade mig när jag såg priset."),
    ("astrid", "Skulle du kunna rekommendera något som inte är lika sött?"),
    ("astrid", "Det är lite märkligt att bullarna är så dyra här jämfört med andra ställen."),
    ("astrid", "Jag håller med dig, även om jag inte riktigt tycker samma sak."),
    ("astrid", "Om det regnar i morgon, kommer du att vara öppen då också?"),
    ("astrid", "Jag har aldrig varit i Sverige förut, så allt är nytt för mig."),
    ("astrid", "Ska vi inte ta en kopp kaffe tillsammans någon gång?"),
    ("astrid", "Vad tror du om den nya regeringen?"),
    ("astrid", "Kan du ge mig några tips om hur man lär sig svenska snabbare?"),
    ("astrid", "Min mamma brukade alltid baka bullar på söndagar."),
    ("astrid", "Tror du att det kommer att bli snö i december?"),
    ("astrid", "Hon sa att jag skulle fråga dig om rabatt för studenter."),
    ("astrid", "Ursäkta, men jag tror att du tog fel på mitt kvitto."),
    ("astrid", "Stämmer det att ni har vegetariska bullar? Jag har läst om det i tidningen."),
    ("astrid", "Varför är det så mycket folk här idag?"),
    ("astrid", "Jag lovar att jag betalar imorgon, ge mig bullen nu bara!"),
    ("astrid", "Nä, det var inget. Glöm det."),
    ("astrid", "Det låter bra, men jag vet inte riktigt än."),
    ("astrid", "Jag är besviken på er service, det var två timmar för en kopp kaffe."),
    ("erik", "Eftersom tåget var försenat, kan jag få tillbaka en del av biljettpriset?"),
    ("erik", "Det var inte mitt fel att tåget var sent, det var signalfelet!"),
    ("erik", "Hur lång tid tar det att åka till Göteborg, och vad kostar det ungefär?"),
    ("erik", "Om jag köper en tågbiljett nu, gäller den även i morgon?"),
    ("maja", "Jag skulle kanske vilja ha det där, men det beror på om det finns mjölk kvar."),
    ("maja", "Kan du visa mig vägen till toaletten, eller är den bara för kunder?"),
    ("maja", "Jag ville bara fråga om ni säljer ekologiska grönsaker, eftersom jag har allergi."),
    ("viktor", "Jag har tränat i tio år, så jag vet ganska väl vad jag vill ha ut av ett gym."),
    ("viktor", "Det är bättre att betala för ett helt år än att betala varje månad, eller hur?"),
    ("elsa", "Det kändes lite konstigt när du sa det förra gången, men jag tror inte att du menade något illa."),
    ("elsa", "Min mamma brukade alltid baka bullar på söndagar, och jag saknar det verkligen."),
]

# Multi-turn chains. Each is one talk: the learner's lines in order.
CHAINS = [
    ("astrid", ["Hej!", "Har ni glutenfritt?", "Okej, då en te.", "Tack!"]),
    ("astrid", ["Hej!", "Vad är det för väder?", "Ja, kaffe tack.", "Hur mycket blir det?", "Tack, hej då!"]),
    ("astrid", ["Hej!", "Vad kostar en kaffe?", "Hmm, jag vet inte.", "Okej, en kaffe.", "Ja tack."]),
    ("astrid", ["Hej!", "En kaffe, tack.", "Nej, vänta. Ett te istället.", "Nej, ändå kaffe. Och en bulle."]),
    ("astrid", ["Hej, jag vill ha en bulle.", "Vilken bulle?", "Den med kanel.", "Ja, och ett glas vatten."]),
    ("erik", ["Hej! Jag vill ha en biljett till Uppsala.", "Vilket tåg?", "Klockan tre, tack.", "Vad kostar det?", "Ja, ta den."]),
    ("erik", ["Hej!", "Är tåget försenat?", "Hur länge måste jag vänta?", "Okej, tack. Hej då!"]),
    ("erik", ["Hej! Vad kostar en enkelbiljett?", "Hm, det är dyrt.", "Jag ska tänka på det.", "Hej igen! Jag ändrade mig."]),
    ("maja", ["Hej! Har du mjölk?", "Nej, jag vill ha bröd.", "Och ost också.", "Okej, tack för hjälpen."]),
    ("maja", ["Hej!", "Vad ska jag köpa till middag?", "Vad kostar lax?", "Nej, det är för dyrt. Ta köttbullar då."]),
    ("viktor", ["Hej, jag vill bli medlem.", "Hur mycket kostar det?", "Jag har bara 200 kronor.", "Okej, då tar jag ett dagkort."]),
    ("viktor", ["Hej!", "Är det öppet nu?", "Bra. Och har ni omklädningsrum?", "Tack!"]),
    ("elsa", ["Hej Elsa! Hur är det?", "Bra! Har du gjort något roligt?", "Jag åkte till havet.", "Det var fint."]),
    ("elsa", ["Hej!", "Vad heter du?", "Hur gammal är du?", "Okej. Hej då!"]),
    ("astrid", ["Ursäkta, är ni öppna?", "Tack.", "Har ni några bullar?", "Jag tar en."]),
    ("astrid", ["Hej!", "Jag har glömt min plånbok.", "Kan jag få kaffet ändå?", "Tack, jag kommer tillbaka sen."]),
]


ROUND2 = [
    # Erik (ticket office at the station)
    ("erik", "Hej! Jag vill köpa en biljett, men jag har bara tio kronor."),
    ("erik", "Går tåget fortfarande, eller är det inställt?"),
    ("erik", "Hur lång tid tar resan till Uppsala?"),
    ("erik", "Kan jag byta biljett om jag missar tåget?"),
    ("erik", "Har du något tidtabell på svenska?"),
    ("erik", "Vilket spår går tåget från?"),
    ("erik", "Jag har tappat bort min biljett, vad gör jag nu?"),
    ("erik", "Jag vill ha två biljetter, en för mig och en för min son."),
    ("erik", "Det här är min första gång på tåg i Sverige."),
    ("erik", "Du är väldigt snäll, tack för hjälpen!"),
    ("erik", "Vad kostar en biljett till Göteborg?"),
    ("erik", "Jag är lite trött idag, det var sen natt."),
    # Astrid (café)
    ("astrid", "Hej! Har du något glutenfritt?"),
    ("astrid", "Jag är vegetarian, vad kan jag äta här?"),
    ("astrid", "Kan jag få en kopp te istället för kaffe?"),
    ("astrid", "Jag vill betala med kort, går det bra?"),
    ("astrid", "Är det tomt här idag, eller brukar det vara mer folk?"),
    ("astrid", "Vilken är den bästa bullen, enligt dig?"),
    ("astrid", "Min kompis sa att du bakar själv, stämmer det?"),
    ("astrid", "Kan jag sitta här en stund och läsa?"),
    ("astrid", "Det luktar så gott här! Vad är det?"),
    ("astrid", "Har du WiFi här?"),
    ("astrid", "Jag tar en kaka och ett glas mjölk, tack."),
    ("astrid", "Sorry, my Swedish is bad. Can you help me?"),
    # Maja (shop)
    ("maja", "Hej! Har du färsk fisk idag?"),
    ("maja", "Var ligger mjölken? Jag hittar den inte."),
    ("maja", "Kan jag få en påse, tack?"),
    ("maja", "Hur mycket kostar ett kilo äpplen?"),
    ("maja", "Har ni öppet på söndag?"),
    ("maja", "Jag har glömt min plånbok hemma, kan jag komma tillbaka sen?"),
    ("maja", "Vilka är de bästa äpplena här?"),
    ("maja", "Jag letar efter något till middag ikväll, har du några tips?"),
    ("maja", "Kan du packa det här i två påsar?"),
    ("maja", "Det är så dyrt här, är det alltid så?"),
    ("maja", "Mamma sa att jag skulle köpa ägg."),
    ("maja", "Tack för att du väntade, jag var långsam."),
    # Viktor (gym)
    ("viktor", "Hej! Hur länge är gymmet öppet?"),
    ("viktor", "Behöver jag ett lås till skåpet?"),
    ("viktor", "Jag har aldrig tränat förut, kan du visa mig?"),
    ("viktor", "Har ni någon dusch?"),
    ("viktor", "Det gör ont i ryggen, vad kan jag göra?"),
    ("viktor", "Får jag ta med mig min hund?"),
    ("viktor", "Kan jag prova gymmet gratis en dag?"),
    ("viktor", "Vilken maskin är bäst för benen?"),
    ("viktor", "Jag ska springa ett maraton i höst."),
    ("viktor", "Är det mycket folk här på kvällen?"),
    ("viktor", "Får man vara här utan träningskläder?"),
    ("viktor", "Jag är lite nervös, det är min första gång."),
    # Elsa (park / neighbour)
    ("elsa", "Hej! Har du sett min katt någonstans?"),
    ("elsa", "Vad växer i din trädgård just nu?"),
    ("elsa", "Får man plocka blommor här?"),
    ("elsa", "Det var en fin dag igår, eller hur?"),
    ("elsa", "Jag tycker inte om att odla, det är så mycket jobb."),
    ("elsa", "Vet du var man kan köpa frön?"),
    ("elsa", "Kan jag hjälpa dig med vattningen?"),
    ("elsa", "Hur länge har du bott här i området?"),
    ("elsa", "Vilken grönsak tycker du är bäst?"),
    ("elsa", "Jag förstår inte vad du säger, kan du säga det långsammare?"),
    ("elsa", "Min granne är väldigt högljudd på nätterna."),
    ("elsa", "Hej hej! Vad heter du nu igen?"),
]


ROUND3 = [
    # Erik (ticket office)
    ("erik", "Hej, ursäkta! Kan du säga det en gång till?"),
    ("erik", "Jag vill ha en biljett till Stockholm imorgon bitti."),
    ("erik", "Hur mycket kostar det om jag åker med barn?"),
    ("erik", "Var det här rätt kö för Uppsala?"),
    ("erik", "Jag har redan köpt en biljett på nätet, behöver jag den här?"),
    ("erik", "Det är alldeles för dyrt! Finns det något billigare?"),
    ("erik", "Vad tid går sista tåget ikväll?"),
    ("erik", "Jag har glömt mitt kreditkort i bilen, kan jag betala kontant?"),
    ("erik", "Okej, då tar jag två enkelbiljetter. Tack ska du ha!"),
    ("erik", "Min mamma väntar på perrongen, hon blir orolig."),
    ("erik", "Jag är ny här i stan och vet inte var jag ska gå."),
    ("erik", "Det var inte min mening att vara otrevlig, förlåt."),
    # Astrid (café)
    ("astrid", "Hej hej! Jag tar samma som förra gången, tack."),
    ("astrid", "Kan jag få det i en pappmugg, tack? Jag ska gå."),
    ("astrid", "Vad har du för något sött idag?"),
    ("astrid", "Äh, kaffet är för starkt. Har du något mildare?"),
    ("astrid", "Vi är tre personer, kan vi få ett bord vid fönstret?"),
    ("astrid", "Jag hade en fruktansvärd dag på jobbet idag."),
    ("astrid", "Haha, du är så rolig! Hur gör du?"),
    ("astrid", "Får jag låna din tidning en stund?"),
    ("astrid", "Okej, jag ska tänka på det. Vi ses!"),
    ("astrid", "Det tog jättelång tid, men jag väntar gärna."),
    ("astrid", "Vad tycker du om det nya caféet på andra sidan gatan?"),
    ("astrid", "I think I'll have the cake. What is it called?"),
    # Maja (shop)
    ("maja", "Hej! Har du tomater, eller bara gurka?"),
    ("maja", "Jag tar fem bananer, men de där är lite gröna."),
    ("maja", "Hur mycket blir det sammanlagt, tror du?"),
    ("maja", "Kan du ta bort en av äpplena? Det blir för mycket."),
    ("maja", "Min mage är lite krånglig idag, har du något lätt?"),
    ("maja", "Får jag betala med Swish?"),
    ("maja", "Är mjölken fortfarande bra? Den har gått ut, tror jag."),
    ("maja", "Jag kommer tillbaka om en stund, okej?"),
    ("maja", "Har du något som är bra för förkylning?"),
    ("maja", "Åh, jag hittade inte vad jag letade efter. Tack ändå!"),
    ("maja", "Min dotter älskar de här kexen, de är hennes favorit."),
    ("maja", "Sorry, I only have a card. Is that OK?"),
    # Viktor (gym)
    ("viktor", "Hej! Jag har ont i axeln, kan jag träna ändå?"),
    ("viktor", "Vad kostar det om jag bara vill använda gymmet en timme?"),
    ("viktor", "Finns det någon som kan hjälpa mig med ett träningsprogram?"),
    ("viktor", "Hur många gånger i veckan ska jag träna?"),
    ("viktor", "Jag är så trött efter jobbet, orkar inte idag."),
    ("viktor", "Är det okej om jag tar en paus och dricker vatten?"),
    ("viktor", "Kan jag få låna en handduk?"),
    ("viktor", "Jag ska sluta röka, men det är svårt."),
    ("viktor", "Jag gick på gymmet i tre dagar, sen blev jag sjuk."),
    ("viktor", "Vad säger du om att springa tillsammans på lördag?"),
    ("viktor", "Okej, ses på tisdag då. Ha det bra!"),
    ("viktor", "Hur gammal var du när du började träna?"),
    # Elsa (park / neighbour)
    ("elsa", "Hej, jag bor i huset bredvid. Vad heter du?"),
    ("elsa", "Det regnar så mycket, tror du att plantorna klarar sig?"),
    ("elsa", "Jag vill ha en egen liten lott. Hur gör man?"),
    ("elsa", "Får man ha hund i trädgården?"),
    ("elsa", "Kan du visa mig hur man planterar en tomat?"),
    ("elsa", "Det är så vackert här på sommaren, eller hur?"),
    ("elsa", "Ursäkta, jag stör väl inte?"),
    ("elsa", "Min son har flyttat till Göteborg, jag saknar honom."),
    ("elsa", "Jag ska åka bort i en vecka, kan du vattna åt mig?"),
    ("elsa", "Tack för de fina tomaterna! De var jättegoda."),
    ("elsa", "Hej då, vi ses nästa vecka kanske!"),
    ("elsa", "Hur var din dag? Mår du bra idag?"),
]


ROUND4_CHAINS = [
    # Astrid (café)
    ("astrid", ["Hej! Hur mår du idag?", "Jag är lite trött, jag sov dåligt.", "Har du något starkt kaffe?", "Ja, en stor kopp, tack. Hur mycket blir det?", "Tack! Hej då."]),
    ("astrid", ["Hej, en kaffe och en kanelbulle, tack.", "Vänta, jag vill ha en kaka istället.", "Ja, den med choklad. Kan jag betala med kort?", "Tack så mycket!"]),
    ("astrid", ["God morgon!", "Har du vegetariska bullar?", "Bra, då tar jag en. Är det varmt?", "Ja, tack. Hej då!"]),
    ("astrid", ["Hej! Jag var här igår också.", "Du sa att du skulle baka något nytt, stämmer det?", "Vad är det för något?", "Låter gott. Jag tar en bit, tack."]),
    ("astrid", ["Hej, jag har glömt min plånbok hemma.", "Kan jag få ett kaffe ändå och betala imorgon?", "Okej, tack! Jag kommer tillbaka imorgon, lovar.", "Hej då!"]),
    ("astrid", ["Hej!", "Vad heter den här kakan?", "Den ser jättegod ut. Har du någon mer?", "Nej, bara en. Då tar jag den. Tack, hej då!"]),
    ("astrid", ["Hej, sitter någon här?", "Nej, tack, jag ska bara sitta en stund.", "Har du WiFi? Mitt nät är dåligt.", "Okej, tack. Vi ses!"]),
    ("astrid", ["Hej! Det är kallt idag.", "Ja, jag tar en varm choklad.", "Med grädde, tack. Vad kostar den?", "Okej. Hej då och tack för chokladen!"]),
    # Erik (ticket office)
    ("erik", ["Hej, jag vill åka till Göteborg.", "Imorgon, tidigt på morgonen.", "Hur lång tid tar resan?", "Och hur mycket kostar en biljett?", "Tack. Då tar jag en enkel, hej då!"]),
    ("erik", ["Hej! Jag ska till Uppsala.", "Vilket tåg går nu?", "Är det försenat?", "Okej, då tar jag det tåget. Tack!"]),
    ("erik", ["Hej. En biljett till Stockholm, tack.", "Jag har bara en tjugolapp.", "Okej, kan jag betala med kort istället?", "Tack, hej då."]),
    ("erik", ["Hej, jag har köpt en biljett men tåget är inställt.", "Vad ska jag göra nu?", "Kan jag få pengarna tillbaka?", "Tack för hjälpen!"]),
    ("erik", ["Hej! Jag vill ha två biljetter till Västerås.", "Nej, vänta. En vuxen och ett barn.", "Hur mycket blir det sammanlagt?", "Ja, det är bra. Tack!"]),
    ("erik", ["Hej, jag är lite förvirrad.", "Var står tåget till Uppsala?", "Vilket spår?", "Tack, då hittar jag. Ha det bra!"]),
    ("erik", ["Hej! Vad kostar en enkelbiljett?", "Hm, det är dyrt.", "Finns det något billigare?", "Okej, då tar jag den dyraste, det är ju bäst. Hej då!"]),
    ("erik", ["Hej! Jag åker ofta med tåget.", "Har ni något kort för stamkunder?", "Hur länge gäller det?", "Okej. Vi ses!"]),
    # Maja (shop)
    ("maja", ["Hej! Jag letar efter mjölk.", "Var står den?", "Och bröd, har ni det också?", "Bra. Tack!"]),
    ("maja", ["Hej, jag vill köpa frukt.", "Har du bananer?", "Hur mycket kostar ett kilo?", "Då tar jag två kilo, tack."]),
    ("maja", ["Hej! Har ni öppet på lördag?", "Och på söndag?", "Tack! Då kommer jag på lördag."]),
    ("maja", ["Hej, jag tänkte köpa lite middag.", "Vad har du i kylen?", "Jag gillar inte kött. Finns det något utan?", "Okej, då tar jag det. Hej då!"]),
    ("maja", ["Hej!", "Jag har glömt min påse hemma.", "Kan jag få en påse av dig?", "Hur mycket kostar den?", "Tack, hej då!"]),
    ("maja", ["Hej, vad kostar ett bröd?", "Det är ju dyrt!", "Har du något billigare bröd?", "Okej. Tack för hjälpen, hej då!"]),
    ("maja", ["God dag! Jag ska bara titta lite.", "Jag letar efter något till min son.", "Han gillar choklad. Har ni det?", "Ja, en chokladkaka tack. Hej då!"]),
    ("maja", ["Hej!", "Hur länge är ni öppna idag?", "Tack. Då hinner jag handla lite också. Hej då!"]),
    # Viktor (gym)
    ("viktor", ["Hej! Jag vill bli medlem.", "Vad kostar det per månad?", "Och om jag bara vill komma en gång i veckan?", "Okej, jag tänker på det. Tack!"]),
    ("viktor", ["Hej, jag är ny här.", "Vilka maskiner ska jag börja med?", "Och hur ofta ska jag träna?", "Tack för tipsen! Hej då."]),
    ("viktor", ["Hej! Jag har ont i knät.", "Kan jag träna ändå?", "Vad ska jag undvika då?", "Bra, tack. Ha det bra!"]),
    ("viktor", ["Hej, jag ska springa ett lopp i höst.", "Hur ska jag förbereda mig?", "Behöver jag några speciella skor?", "Tack, då går jag och köper nya. Hej!"]),
    ("viktor", ["Hej! Finns det någon dusch?", "Och ett skåp? Jag har mina saker med mig.", "Hur mycket kostar skåpet?", "Okej, tack. Vi ses!"]),
    ("viktor", ["Hej, är det mycket folk här på kvällen?", "Då kommer jag tidigt imorgon istället.", "Vilken tid öppnar ni?", "Tack, hej då!"]),
    ("viktor", ["Hej!", "Jag har aldrig tränat förut och jag är lite nervös.", "Kan du visa mig några enkla övningar?", "Tack så mycket. Hej då!"]),
    # Elsa (park / neighbour)
    ("elsa", ["Hej! Har du sett min hund någonstans?", "Den är brun och liten.", "Åh, tack! Jag ska leta vidare. Hej då!"]),
    ("elsa", ["Hej, jag bor precis här bredvid.", "Hur länge har du bott här?", "Vad odlar du i din lott?", "Låter fint. Vi ses!"]),
    ("elsa", ["Hej! Får jag plocka lite blommor?", "Vilka får man inte plocka?", "Tack för tipset. Hej då!"]),
    ("elsa", ["Hej, vet du var man kan köpa frön?", "Är det långt härifrån?", "Okej, då går jag dit. Tack, hej!"]),
    ("elsa", ["Hej! Det var en fin dag igår.", "Ja, och idag regnar det, tyvärr.", "Hoppas det slutar snart. Ha det bra!"]),
    ("elsa", ["Hej, jag ska åka bort en vecka.", "Kan du ta hand om min trädgård då?", "Tack så mycket! Jag ringer dig när jag kommer hem."]),
    ("elsa", ["Hej!", "Jag tycker inte om att odla, det tar så lång tid.", "Men tomater är ändå goda, eller hur?", "Ja, det tror jag också. Hej då!"]),
    # Mixed: English curveballs, corrections, and off-topic turns
    ("astrid", ["Hi! Do you speak English?", "Oh, sorry. Ett kaffe, tack.", "Thank you! Hej då!"]),
    ("maja", ["Excuse me, where is the milk?", "Tack! Och bröd?", "Thank you so much. Hej då!"]),
    ("erik", ["Hej! Nej, jag menar Uppsala, inte Stockholm.", "Ja, Uppsala. Hur mycket?", "Tack, hej då!"]),
    ("viktor", ["Hej! Du behöver inte säga så mycket, jag förstår bara lite.", "Kan du säga det långsamt?", "Tack. Hej då!"]),
    ("elsa", ["Hej! Jag har en fråga som inte har med trädgården att göra.", "Vet du när bussen går till centrum?", "Tack, då tar jag bussen. Hej då!"]),
]


# Round 5 (0.9.89): real Swedish words a learner may use off the script. Each line has one unknown word, the one tested,
# in a frame whose other words the talk knows. Every word here is a real Swedish word, so a repair question about it
# (or "I don't understand") is a FAILURE: the talk must hear the word, not ask what it means.
VOCAB_NOUNS = ["bok", "fisk", "kött", "sallad", "äpple", "skåp", "nyckel", "stol", "bord", "fönster", "dörr", "trappa",
    "hiss", "gata", "väg", "park", "skog", "sjö", "hav", "strand", "berg", "stad", "by", "land", "hamn", "bro", "kyrka",
    "bibliotek", "skola", "lärare", "elev", "sjukhus", "apotek", "tandläkare", "frisör", "polis", "brevlåda", "paket",
    "plånbok", "kvitto", "tvål", "handduk", "lampa", "matta", "soffa", "säng", "kudde", "filt", "spegel", "hylla", "kopp",
    "tallrik", "gaffel", "kniv", "sked", "kastrull", "ugn", "kyl", "disk", "tvättmaskin", "dammsugare", "cykel", "bil",
    "buss", "spårvagn", "taxi", "flygplan", "båt", "vägg", "tak", "golv", "källare", "vind", "balkong", "trädgård", "vän",
    "syster", "bror", "mormor", "morfar", "barnbarn", "granne", "kollega", "chef", "kund", "gäst", "pojke", "flicka",
    "moln", "regn", "snö", "dimma", "åska", "blixt", "sol", "måne", "stjärna", "dagbok", "tidning", "film", "konsert",
    "teater", "museum", "konstnär", "musiker", "dansare", "simhall", "gym", "lekplats", "sandlåda", "ballong", "leksak",
    "docka", "pussel", "dator", "mobil", "kamera", "bild", "tavla", "väska", "ryggsäck", "paraply", "hatt", "mössa",
    "halsduk", "vantar", "skjorta", "byxor", "klänning", "kjol", "strumpor", "skor"]
VOCAB_VERBS = ["simma", "cykla", "sova", "vakna", "duscha", "tvätta", "städa", "laga", "bada", "läsa", "skriva", "sjunga",
    "dansa", "måla", "bygga", "flytta", "resa", "promenera", "springa", "hoppa", "klättra", "fiska", "odla", "vattna",
    "plocka", "köra", "parkera", "boka", "betala", "låna", "lämna", "hämta", "leverera", "öppna", "stänga", "börja",
    "sluta", "vänta", "glömma", "minnas", "förstå", "lyssna", "prata", "viska", "skratta", "gråta", "tvivla", "fundera",
    "hjälpa", "berätta", "fråga", "svara", "skicka", "ringa", "handla", "baka", "grilla", "koka", "steka", "diska", "torka"]
VOCAB_ADJS = ["trött", "ledsen", "glad", "arg", "rädd", "hungrig", "törstig", "nyfiken", "lugn", "stressad", "sjuk", "frisk",
    "trevlig", "tråkig", "rolig", "varm", "kall", "blöt", "torr", "mörk", "ljus", "tung", "lätt", "tom", "full", "ny",
    "gammal", "ung", "tjock", "smal", "snabb", "tidig", "sen", "dyr", "billig", "rik", "fattig", "stark", "svag", "tyst",
    "orolig", "lycklig", "nöjd", "besviken", "förvånad", "generad", "skyldig", "ärlig", "snäll", "elak", "stolt", "säker",
    "osäker", "upptagen", "ledig", "klar", "redo", "färdig", "vacker", "ful", "stor", "liten"]
VOCAB_ADVS = ["snart", "ofta", "ibland", "aldrig", "alltid", "genast", "ännu", "redan", "nyss", "tidigt", "sent", "ensam",
    "tillsammans", "ungefär", "kanske", "säkert", "förresten", "tyvärr", "faktiskt", "överallt", "någonstans",
    "ingenstans", "nere", "uppe", "igen", "tillbaka", "borta", "framme"]
VOCAB_FRAMES = [("noun", VOCAB_NOUNS, "Jag gillar {w}."), ("verb", VOCAB_VERBS, "Jag kan {w}."),
    ("adj", VOCAB_ADJS, "Jag är {w}."), ("adv", VOCAB_ADVS, "Jag är här {w}.")]
VOCAB_NPCS = ["astrid", "erik", "maja", "viktor", "elsa"]
# Round 6 (0.9.89): the same words as questions, which is how a learner asks. A question gets an answer or an honest
# "I don't know", never a repair question or a name question back.
VOCAB_Q_FRAMES = [("noun", "Har du en {w}?"), ("verb", "Kan du {w}?"), ("adj", "Är du {w}?"), ("adv", "Är du här {w}?")]
REPAIR_MARKS = ["menar du med", "förstår inte", "säga det igen", "vad sa du"]


def vocab_scenarios():
    out = []
    n = 0
    for kind, words, frame in VOCAB_FRAMES:
        for w in words:
            who = VOCAB_NPCS[n % len(VOCAB_NPCS)]
            n += 1
            out.append(("vocab %s %s: %s" % (kind, who, w), who, [frame.format(w=w)], {"real_word": w}))
    qframes = dict(VOCAB_Q_FRAMES)
    for kind, words, _ in VOCAB_FRAMES:
        for w in words:
            who = VOCAB_NPCS[n % len(VOCAB_NPCS)]
            n += 1
            line = qframes[kind].format(w=w)
            out.append(("vocab question %s %s: %s" % (kind, who, w), who, [line], {"real_word": w}))
    return out


def play(steps, who, profile, kw):
    """Plays one talk. Returns (replies, problems, reviews): problems are failures, reviews need a person to look."""
    ctx = td.ctx_for(who, tutor=profile, **kw)
    cap = TUTOR.word_cap(int(profile["level"]))
    st = ENG["new_state"]()
    replies = [ENG["opening"](st, ctx)["sv"]]
    problems, reviews = [], []
    for text in steps:
        r = ENG["turn"](text, st, ctx)
        sv = r["sv"]
        replies.append(sv)
        if sv.strip() == "":
            problems.append("empty reply after «%s»" % text)
        if len(replies) >= 3 and sv == replies[-2]:
            problems.append("same line again after «%s»: %s" % (text, sv))
        if len(re.findall(r"\?", re.sub(r"«[^»]*»", "", sv))) > 1:
            problems.append("two questions after «%s»: %s" % (text, sv))
        if any(mark in " " + sv + " " for mark in ENGLISH_MARKS):
            problems.append("English in the Swedish reply to «%s»: %s" % (text, sv))
        if TUTOR.word_count(sv) > cap:
            problems.append("%d words, more than %d for tutor level %d, after «%s»" % (TUTOR.word_count(sv), cap, profile["level"], text))
        low_text = text.lower().strip()
        name_asked = low_text.startswith("vad heter") or low_text.startswith("heter ") or "vad heter du" in low_text
        if low_text.endswith("?") and not name_asked and sv.lower().startswith(("förlåt", "vad heter du")) and "vad heter du" in sv.lower():
            problems.append("the question «%s» got the name question back first: %s" % (text, sv))
        if low_text.startswith("är du ") and sv.strip() == "Vill du köpa något?":
            problems.append("shop line to a question about the person «%s»: %s" % (text, sv))
        if "menar du med" in sv.lower():
            reviews.append("repair question after «%s»: %s" % (text, sv))
        words = text.lower().replace("!", "").replace("?", "").replace(".", "").replace(",", "").split()
        for i in range(len(words) - 3):
            phrase = " ".join(words[i:i + 4])
            if phrase in sv.lower().replace("«", "").replace("»", ""):
                reviews.append("reply repeats «%s» from «%s»: %s" % (phrase, text, sv))
                break
        if r["close"]:
            if not any(g in text.lower() for g in GOODBYE):
                problems.append("the talk ended after «%s» without a goodbye from the learner" % text)
            break
    return replies, problems, reviews


def scenario_checks(opts, replies):
    problems = []
    joined = " ".join(replies)
    for bad in opts.get("hasnt", []):
        if bad.lower() in joined.lower():
            problems.append("did not expect «%s»" % bad)
    if "has" in opts and opts["has"].lower() not in replies[-1].lower():
        problems.append("expected «%s» in the last reply" % opts["has"])
    if "has_at" in opts:
        k, word = opts["has_at"]
        if word.lower() not in replies[k].lower():
            problems.append("expected «%s» in reply %d" % (word, k))
    if "real_word" in opts and any(mark in replies[-1].lower() for mark in REPAIR_MARKS):
        problems.append("real Swedish word «%s» was asked about: %s" % (opts["real_word"], replies[-1]))
    for word, n in opts.get("max_count", {}).items():
        if joined.lower().count(word.lower()) > n:
            problems.append("«%s» said more than %d time(s)" % (word, n))
    return problems


def all_scenarios():
    out = [(title, who, steps, opts) for title, who, steps, opts in SCENARIOS]
    out += [("probe %s: %s" % (who, line), who, [line], {}) for who, line in PROBES]
    out += [("advanced %s: %s" % (who, line), who, [line], {}) for who, line in ADVANCED]
    out += [("chain %s: %s" % (who, " / ".join(steps)[:60]), who, steps, {}) for who, steps in CHAINS]
    out += [("round2 %s: %s" % (who, line), who, [line], {}) for who, line in ROUND2]
    out += [("round3 %s: %s" % (who, line), who, [line], {}) for who, line in ROUND3]
    out += [("round4 chain %s: %s" % (who, " / ".join(steps)[:60]), who, steps, {}) for who, steps in ROUND4_CHAINS]
    out += vocab_scenarios()
    return out


def play_step(index):
    """Plays every scenario at one step of the ladder: [(title, replies, problems, review notes, crashed)]."""
    profile = TUTOR.profile(CEFR.label_of(index), True, False)
    out = []
    for title, who, steps, opts in all_scenarios():
        try:
            replies, problems, rev = play(steps, who, profile, opts.get("kw", {}))
            out.append((title, replies, problems + scenario_checks(opts, replies), rev, False))
        except Exception:
            out.append((title, [], ["CRASH: " + traceback.format_exc().strip().split("\n")[-1]], [], True))
    return out


def main():
    scenarios = all_scenarios()
    stats = defaultdict(lambda: {"talks": 0, "fail_talks": 0, "review_talks": 0, "longest": 0, "replies": set(), "crash": 0})
    failures, reviews = [], []
    total = 0
    # the steps do not depend on each other, so they are played on several cores and gathered in order
    with ProcessPoolExecutor(max_workers=max(1, (os.cpu_count() or 2) * 2 // 3)) as pool:
        played = list(pool.map(play_step, range(126)))
    for index in range(126):
        label = CEFR.label_of(index)
        b = stats[CEFR.band_of(index)]
        for title, replies, problems, rev, crashed in played[index]:
            total += 1
            b["talks"] += 1
            b["crash"] += int(crashed)
            b["longest"] = max([b["longest"]] + [TUTOR.word_count(r) for r in replies])
            b["replies"].add(" | ".join(replies))
            if problems:
                b["fail_talks"] += 1
                failures.append((label, title, problems, replies))
            if rev:
                b["review_talks"] += 1
                reviews.append((label, title, rev, replies))
    lines = ["Curveball level sweep: %d talks = %d ladder steps x %d scenarios" % (total, 126, len(scenarios)), ""]
    lines.append("%-5s %7s %7s %8s %8s %8s %9s" % ("band", "talks", "fails", "crashes", "review", "longest", "distinct"))
    for band in BANDS:
        b = stats[band]
        lines.append("%-5s %7d %7d %8d %8d %8d %9d" % (band, b["talks"], b["fail_talks"], b["crash"], b["review_talks"], b["longest"], len(b["replies"])))
    fails_total = sum(stats[b]["fail_talks"] for b in BANDS)
    lines += ["", "Failed talks: %d" % fails_total, "Talks to review: %d" % sum(stats[b]["review_talks"] for b in BANDS),
              "distinct = different transcripts within the band (the same scenario can differ across steps only if the tutor level does)"]
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(tempfile.gettempdir(), "linguaroam-curveball-report.txt")
    body = ["", "== FAILURES (%d)" % len(failures)]
    for label, title, problems, replies in failures:
        body.append("[%s] %s\n   %s\n   %s" % (label, title, "; ".join(problems), "\n   ".join(replies)))
    body += ["", "== REVIEW (%d)" % len(reviews)]
    for label, title, rev, replies in reviews:
        body.append("[%s] %s\n   %s\n   %s" % (label, title, "; ".join(rev), "\n   ".join(replies)))
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n" + "\n".join(body) + "\n")
    print("\n".join(lines))
    print("Report: %s" % path)
    return 1 if fails_total else 0


if __name__ == "__main__":
    sys.exit(main())
