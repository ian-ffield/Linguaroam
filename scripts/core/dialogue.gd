# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Natural talk with the people in town. Offline and rule-based.
##
## A talk is built the way real conversation is built:
##   * Turns hold "moves". One thing you say can do several things at once
##     ("Jag heter Ian. Kan jag köpa en biljett?" is an introduction and a
##     request). Every move gets its own answer, in order.
##   * Adjacency pairs: a greeting gets a greeting, a question an answer, a
##     request a yes (short and direct) or a no (softened, with a reason and
##     an alternative).
##   * Openings and closings: a greeting and "what can I do for you" at the
##     start; "Något annat?" before the end, then the goodbyes.
##   * Sequences: a request can need a question back ("Enkel eller dagkort?")
##     before it is answered. The talk remembers what is still open (`pending`).
##   * Repair: "Vad sa du?", "Långsammare", "Jag förstår inte" and "Vad betyder
##     ...?" all work. When the person does not understand you, they say which
##     part, offer a guess ("Menar du «biljett»?") and then give an example.
##   * Topics: the person answers your questions about them, asks the same
##     thing back ("Och du?"), reacts to your answer, and asks at most one
##     question per turn.
##
## The talk state `st` is a Dictionary made by new_state(); `ctx` describes the
## person and the place (see conversation_panel.gd, _talk_ctx). The functions
## here are pure (no scene, no autoloads), so tools/test_dialogue.py can run
## them. Keep to the plain subset of GDScript used here: that test turns this
## file into Python line by line.
extends RefCounted

const Tutor := preload("res://scripts/core/tutor.gd")
const ContextReply := preload("res://scripts/core/context_reply.gd")
const STRIP_MARKS: Array =[".", ",", "!", "?", ";", ":", "«", "»", "\"", "'", "(", ")", "…", "”", "“"]
const HELLO: Array = ["hej", "hejsan", "halla", "tjena", "tja", "tjenare", "hejhej", "morsning", "hallo", "hello", "hi"]
## Greetings and thanks the talk can translate when the lexicon has no English word for them (0.9.71)
const GREET_EN: Dictionary = {"hello": "hej", "hi": "hej", "goodbye": "hej då", "bye": "hej då", "good morning": "god morgon", "good evening": "god kväll", "thank you": "tack", "thanks": "tack"}
const DAYPARTS: Array = ["morgon", "dag", "kvall", "eftermiddag", "middag", "formiddag"]
## English for the adjective in "en lång dag" (how a day was). Unknown adjectives are kept as they are (0.9.72)
const DAY_EN: Dictionary = {"lang": "long", "bra": "good", "fin": "nice", "trevlig": "nice", "tuff": "tough", "tung": "heavy", "jobbig": "tough"}
## "järna", "gerna" and "garne" are common misspellings of "gärna" (0.9.79), so they are yes too.
const YES: Array = ["ja", "jo", "japp", "jajaman", "javisst", "absolut", "garna", "jarna", "gerna", "garne", "visst", "sjalvklart", "jada", "yes", "jajamen", "jovisst"]
const NO: Array = ["nej", "na", "naa", "nix", "nope", "nae", "no"]
const ACK: Array = ["okej", "ok", "okey", "aha", "jaha", "jasa", "mm", "mhm", "precis", "forstar", "bra", "kul", "roligt",
	"intressant", "verkligen", "oj", "wow", "haha", "toppen", "perfekt", "fint", "harligt", "spannande", "sant", "trevligt",
	"jattebra", "super", "kanon", "underbart", "gott", "mysigt", "coolt", "najs", "exakt", "just"]
const POS_WORDS: Array = ["bra", "jattebra", "toppen", "fint", "kanon", "underbart", "super", "harligt", "utmarkt", "finfint", "prima", "glad", "pigg"]
const NEG_WORDS: Array = ["daligt", "dalig", "trott", "sjuk", "ledsen", "stressad", "illa", "hemskt", "jobbigt", "forkyld", "hungrig", "svart", "jatteledsen", "jattetrott", "jattedalig", "jattesjuk"]
const MID_WORDS: Array = ["okej", "ok", "sadar", "hyfsat", "lugnt", "helt", "gar"]
const NUM: Dictionary = {"en": 1, "ett": 1, "tva": 2, "tre": 3, "fyra": 4, "fem": 5, "sex": 6, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6}
const NUM_WORD: Array = ["noll", "ett", "två", "tre", "fyra", "fem", "sex", "sju", "åtta", "nio", "tio", "elva", "tolv"]
const BUY_VERBS: Array = ["kopa", "kop", "koper", "handla", "bestalla", "bestall", "bestaller", "kopte"]
const WANT_WORDS: Array = ["vill", "skulle", "tar", "ta", "far", "fa", "ha", "onskar", "behover", "ge"]
const PRICE_WORDS: Array = ["kostar", "kosta", "pris", "priset", "kostade"]
const WORK_WORDS: Array = ["jobba", "jobb", "jobbet", "arbete", "arbeta", "jobbpass", "extrajobb", "jobbar", "arbetar", "pass"]
const GYM_WORDS: Array = ["medlemskap", "gymkort", "medlem", "medlemskort", "traningskort", "kort"]
const OPINION_VERBS: Array = ["tycker", "gillar", "alskar"]
const CLAUSE_START: Array = ["jag", "kan", "far", "var", "vad", "hur", "har", "finns", "vill", "skulle", "nar", "vem", "vart", "vilken", "vilket", "kommer"]
## The question words that can start a new clause after a short yes (0.9.79).
const QUESTION_STARTS: Array = ["nar", "var", "vad", "hur", "vem", "vart", "vilken", "vilket"]
## A yes followed by a visit or a place ("Ja, gärna hemma hos mig", "Ja gärna kan du komma hem till mig?"): the
## proposal is said apart from the answer (0.9.82). "Ja, jag kommer gärna" stays one answer: only a question form splits.
const PROPOSAL_SUBJECTS: Array = ["du", "ni"]


## True when the word at `i` starts a visit or a place after a short yes ("Ja gärna kommer du...", "Ja gärna hemma hos mig").
static func _proposal_at(toks: Array, i: int, cur: Array) -> bool:
	var yes_here: bool = false
	for t in cur:
		if _bare(str(t)) in YES:
			yes_here = true
	if len(cur) == 0 or len(cur) > 5 or not yes_here:
		return false
	var w: String = _bare(str(toks[i]))
	var nxt: String = _bare(str(toks[i + 1])) if i + 1 < len(toks) else ""
	if w == "kommer" or w == "kan" or w == "vill":
		return nxt in PROPOSAL_SUBJECTS
	if w == "kom":
		return nxt in ["hem", "hit", "over"]
	if w == "hemma":
		return nxt == "hos"
	return w == "hos"
## Helping verbs (folded -> as written). The verb after one keeps its basic form.
const MODALS: Dictionary = {"kan": "kan", "vill": "vill", "far": "får", "ska": "ska", "maste": "måste", "skulle": "skulle"}
## Verb forms beginners use after a helping verb (folded) -> the basic form.
const VERB_FIX: Dictionary = {"kop": "köpa", "koper": "köpa", "bestall": "beställa", "bestaller": "beställa",
	"betal": "betala", "betalar": "betala", "jobbar": "jobba", "arbetar": "arbeta", "pratar": "prata",
	"hjalper": "hjälpa", "ater": "äta", "dricker": "dricka", "tar": "ta", "har": "ha", "gar": "gå"}
## Words that are English and not Swedish: two of them in a turn mean you spoke English.
const ENGLISH: Array = ["want", "the", "please", "would", "like", "buy", "much", "where", "have", "what", "you", "are", "my", "don", "didn",
	"name", "thanks", "thank", "does", "this", "that", "with", "and", "need", "speak", "how", "ticket", "coffee", "your",
	"it", "there", "do", "get", "give", "me", "one", "two", "sorry", "understand", "don't", "dont", "know", "work", "here"]
## Words that are not a name, even alone: "Ursäkta" and "Jaha" are not "Vad heter du?" answered (0.9.67).
const SKIP_NAMES: Array = ["inte", "jag", "och", "du", "det", "inget", "ingen", "ursakta", "forlat", "sorry", "oj", "va", "vad",
	"hur", "var", "vart", "vem", "nar", "varfor", "tack", "snalla", "kanske", "jaha", "hm", "eh", "mm", "precis", "vet", "okej"]
## Endings a noun can carry (the, plural, of): a product word still matches with one of these.
const ENDINGS: Array = ["n", "en", "et", "t", "a", "ar", "er", "or", "r", "na", "arna", "erna", "orna", "s", "ens", "ets"]

## Kinds of move that are business: when one is in a turn, that part of the turn
## is not an answer to the person's own question (see conversation_panel.gd).
const STRONG: Array = ["buy", "price", "menu", "buy_what", "have", "where", "pay", "work", "member", "help", "haircut", "todo", "directions",
	"time", "day", "till", "receipt", "try_on", "train", "repeat", "slower", "lost", "meaning", "english", "how_say", "bye", "leaving", "q_name", "q_live",
	"q_work", "q_like", "q_from", "q_free", "q_age", "q_family", "q_relative", "q_long", "how_q", "opinion_q", "elsewhere", "category", "absent", "maybe", "milk", "exchange", "size_no", "free", "swish", "when_q", "invite", "when_at", "visit", "missed", "unstocked"]
## Kinds of move that may be the answer to a question the person asked.
const ANSWERISH: Array = ["yes", "no", "state", "ack", "unknown"]
## Kinds of move that only keep contact (a greeting, a name, thanks): never an answer.
const PHATIC: Array = ["greet", "intro", "thanks", "sorry", "nice", "same", "meet"]

## Things people have an opinion about. Keys are folded (å ä ö written a a o).
const TOPICS: Array = [
	{"keys": ["katt", "katter", "katten"], "sv": "Katter är så mysiga! Jag älskar katter.", "en": "Cats are so cosy! I love cats."},
	{"keys": ["hund", "hundar", "hunden"], "sv": "Hundar är fina. Jag går ofta en promenad med min hund.", "en": "Dogs are lovely. I often take a walk with my dog."},
	{"keys": ["djur", "fagel", "faglar"], "sv": "Djur är fina. Fåglarna i parken sjunger på morgonen.", "en": "Animals are lovely. The birds in the park sing in the morning."},
	{"keys": ["fika", "kaffe", "bulle", "bullar", "kanelbulle", "kanelbullar"], "sv": "Fika är det bästa! En kaffe och en bulle, varje dag.", "en": "Fika is the best! A coffee and a bun, every day."},
	{"keys": ["musik", "sjunga", "sang", "lat", "gitarr", "spela"], "sv": "Jag gillar musik! Jag lyssnar gärna när jag går.", "en": "I like music! I listen gladly when I walk."},
	{"keys": ["fotboll"], "sv": "Fotboll är kul! Jag tittar gärna på matcher.", "en": "Football is fun! I like to watch matches."},
	{"keys": ["fotboll", "sport", "trana", "tranar", "lopning", "springa", "springer", "gym", "gymmet"], "sv": "Jag tränar gärna. Det är bra för kroppen.", "en": "I like to work out. It's good for the body."},
	{"keys": ["film", "filmer", "serie", "serier", "tv", "bio"], "sv": "Jag tittar på film ibland, mest på kvällen.", "en": "I watch films sometimes, mostly in the evening."},
	{"keys": ["bok", "bocker", "lasa", "laser"], "sv": "Böcker är fina. Biblioteket här är bra.", "en": "Books are nice. The library here is good."},
	{"keys": ["stockholm"], "sv": "Stockholm är en stor stad! Det är roligt att åka dit.", "en": "Stockholm is big! It's fun to go there."},
	{"keys": ["uppsala"], "sv": "Uppsala är en fin stad. Tåget dit tar inte så lång tid.", "en": "Uppsala is lovely. The train there doesn't take long."},
	{"keys": ["svenska", "svenskan", "sprak"], "sv": "Du pratar bra svenska! Fortsätt så.", "en": "You speak Swedish well! Keep going."},
	{"keys": ["mat", "ata", "middag", "frukost", "lunch", "laga"], "sv": "Mat är viktigt. Jag äter gärna något varmt på kvällen.", "en": "Food is important. I like to eat something warm in the evening."},
	{"keys": ["familj", "barn", "syster", "bror", "mamma", "pappa"], "sv": "Familjen är viktig för mig.", "en": "Family is important to me."},
	{"keys": ["resa", "reser", "semester"], "sv": "Jag reser gärna. Sommaren är bäst för resor.", "en": "I like travelling. Summer is the best time for trips."},
	{"keys": ["natur", "naturen", "skog", "skogen", "vandra", "promenad", "promenader"], "sv": "Naturen här är fin. Gå gärna naturstigen i skogen.", "en": "The nature here is lovely. Do walk the nature trail in the forest."},
	{"keys": ["dansa", "dans", "dansar"], "sv": "Att dansa är roligt! Gå till dansbanan i parken.", "en": "Dancing is fun! Go to the dance pavilion in the park."},
	{"keys": ["spel", "spelar", "dator", "datorspel", "tv-spel"], "sv": "Spel är roligt. Men man måste gå ut ibland också!", "en": "Games are fun. But you have to go outside sometimes too!"},
	{"keys": ["cykla", "cyklar", "cykel", "cykeln"], "sv": "Att cykla är härligt. Här finns cykelbanor överallt.", "en": "Cycling is lovely. There are bike lanes everywhere here."},
]

## Places people can point you to. "self" is the building id the place belongs to.
## Places a learner can say they come from, folded and lower case (spaces as underscores). A place that is not here
## is asked about, not cheered (0.9.95).
const KNOWN_PLACES: Array = [
	"stockholm", "goteborg", "malmo", "uppsala", "vasteras", "orebro", "linkoping", "helsingborg", "jonkoping",
	"norrkoping", "lund", "umea", "gavle", "boras", "eskilstuna", "sodertalje", "karlstad", "vaxjo", "halmstad",
	"sundsvall", "lulea", "ostersund", "kalmar", "kristianstad", "karlskrona", "skovde", "varberg",
	"trollhattan", "kiruna", "visby", "falun", "gotland", "lappland", "norrland", "skane", "dalarna", "smaland",
	"halland", "vastergotland", "blekinge", "varmland", "harjedalen", "jamtland", "medelpad", "gastrikland",
	"bohuslan", "oland", "solberga", "gnesta", "vaxholm", "sigtuna", "kalix", "pajala", "sverige", "finland",
	"norge", "danmark", "island", "tyskland", "polen", "italien", "spanien", "frankrike", "grekland", "turkiet",
	"irak", "iran", "syrien", "afghanistan", "somalia", "eritrea", "etiopien", "kina", "japan", "indien",
	"thailand", "vietnam", "filippinerna", "ryssland", "ukraina", "estland", "lettland", "litauen",
	"storbritannien", "england", "skottland", "irland", "wales", "usa", "amerika", "kanada", "mexiko",
	"brasilien", "argentina", "chile", "colombia", "peru", "kuba", "egypten", "marocko", "algeriet", "tunisien",
	"nigeria", "kenya", "sydafrika", "ghana", "australien", "nya_zeeland", "portugal", "belgien",
	"nederlanderna", "schweiz", "osterrike", "ungern", "rumanien", "bulgarien", "kroatien", "serbien",
	"bosnien", "kosovo", "albanien", "makedonien", "georgien", "armenien", "azerbajdzjan", "kazakstan",
	"uzbekistan", "pakistan", "bangladesh", "sri_lanka", "nepal", "libanon", "jordanien", "saudiarabien",
	"forenade_arabemiraten", "israel", "palestina", "mongoliet", "sydkorea", "nordkorea", "taiwan", "malaysia",
	"indonesien", "singapore", "kambodja", "laos", "myanmar", "burma", "tjeckien", "slovakien", "slovenien",
	"montenegro", "moldavien", "cypern", "malta", "luxemburg", "liechtenstein", "monaco", "arizona",
	"kalifornien", "texas", "florida", "new_york", "chicago", "los_angeles", "miami", "boston", "seattle",
	"denver", "las_vegas", "phoenix", "paris", "london", "berlin", "rom", "madrid", "barcelona", "wien", "prag",
	"warszawa", "krakow", "kiev", "moskva", "istanbul", "kairo", "nairobi", "tokyo", "peking", "shanghai",
	"seoul", "bangkok", "delhi", "mumbai", "teheran", "bagdad", "damaskus", "beirut", "amman", "jerusalem",
	"dubai", "kabul", "sydney", "melbourne", "toronto", "montreal", "vancouver", "lissabon", "bryssel",
	"amsterdam", "kopenhamn", "oslo", "helsingfors", "reykjavik", "riga", "tallinn", "vilnius", "budapest",
	"bukarest", "sofia", "belgrad", "zagreb", "ljubljana", "athen", "stuttgart", "hamburg", "munchen", "koln",
	"frankfurt"
]

## Words that are not places even where a place goes: the talk says so and asks again (0.9.95).
const NOT_PLACES: Array = ["fuck", "fucking", "shit", "skit", "skita", "fan", "fanken", "helvete", "javla", "javlar", "kuk", "hora", "fitta"]
## A single word that is not a name when the talk asks for one (an English word, a filler, nonsense) (0.9.95).
const NOT_NAMES: Array = ["what", "sorry", "hmm", "ooo", "oo", "oh", "ah", "asdf", "xyz", "blabla", "understand", "kanske", "where",
	"why", "how", "who", "when", "please", "thanks", "hello", "yes", "no", "okay", "maybe", "dont", "know", "mm", "eh", "uh", "aa"]
## English words the talk does not echo back as unknown words ("I don't understand" is not "Jaså, understand?") (0.9.95).
const ENGLISH_WORDS: Array = ["understand", "sorry", "please", "thanks", "really", "think", "where", "what", "know", "want", "need",
	"hello", "station", "today", "because", "maybe", "okay", "something", "nothing", "tomorrow", "much", "there", "here"]


const PLACES: Array = [
	{"id": "station", "keys": ["station", "stationen", "tagstation", "tagstationen", "taget", "tag", "centralen"],
		"sv": "Stationen ligger söder om torget. Gå rakt fram längs gatan.", "en": "The station is south of the square. Go straight ahead along the street."},
	{"id": "cafe", "keys": ["konditori", "konditoriet", "kafe", "kafeet", "cafe", "cafet", "fik", "fiket"],
		"sv": "Konditoriet ligger vid torget, på västra sidan. Det är det röda huset.", "en": "The pastry shop is on the square, on the west side. It's the red house."},
	{"id": "shop", "keys": ["livs", "mataffar", "mataffaren", "affar", "affaren", "matbutik", "matbutiken", "butik", "butiken"],
		"sv": "Mataffären Solberga Livs ligger vid torget, på östra sidan.", "en": "The grocery store Solberga Livs is on the square, on the east side."},
	{"id": "library", "keys": ["bibliotek", "biblioteket"],
		"sv": "Biblioteket ligger vid torget, bredvid mataffären.", "en": "The library is on the square, next to the grocery store."},
	{"id": "salon", "keys": ["frisor", "frisoren", "salong", "salongen"],
		"sv": "Frisören ligger vid torget, bredvid konditoriet.", "en": "The hairdresser is on the square, next to the pastry shop."},
	{"id": "testcenter", "keys": ["sprakcentrum", "sprakcentret", "sprakcenter", "provet", "sprakprov", "sprakprovet"],
		"sv": "Språkcentrum ligger norr om torget.", "en": "The Language Centre is north of the square."},
	{"id": "gym", "keys": ["gym", "gymmet"],
		"sv": "Gymmet ligger i parken, öster om torget.", "en": "The gym is in the park, east of the square."},
	{"id": "pavilion", "keys": ["dansbana", "dansbanan"],
		"sv": "Dansbanan ligger i parken, öster om torget.", "en": "The dance pavilion is in the park, east of the square."},
	{"id": "sfi", "keys": ["sfi", "skola", "skolan", "klassrum", "klassrummet"],
		"sv": "SFI ligger nära stationen, söder om torget.", "en": "SFI is near the station, south of the square."},
	{"id": "pharmacy", "keys": ["apotek", "apoteket"],
		"sv": "Apoteket finns i stan. Titta på stadskartan, så ser du var det ligger.", "en": "The pharmacy is in town. Look at the city map to see where it is."},
	{"id": "hospital", "keys": ["sjukhus", "sjukhuset"],
		"sv": "Sjukhuset finns på stadskartan. Titta där, så ser du var det ligger.", "en": "The hospital is on the city map. Look there to see where it is."},
	{"id": "shed", "keys": ["tradgard", "tradgarden", "kolonin", "gemenskapstradgarden"],
		"sv": "Trädgården ligger väster om torget.", "en": "The gardens are west of the square."},
	{"id": "terminal", "keys": ["hamn", "hamnen", "farja", "farjan", "terminal", "terminalen"],
		"sv": "Hamnen ligger norr om torget, vid vattnet.", "en": "The harbour is north of the square, by the water."},
	{"id": "forest", "keys": ["skog", "skogen", "naturstig", "naturstigen"],
		"sv": "Skogen ligger sydväst om torget. Följ naturstigen.", "en": "The forest is south-west of the square. Follow the nature trail."},
	{"id": "square", "keys": ["torg", "torget", "centrum"],
		"sv": "Torget ligger mitt i stan.", "en": "The square is in the middle of town."},
	{"id": "park", "keys": ["park", "parken"],
		"sv": "Parken ligger öster om torget.", "en": "The park is east of the square."},
	{"id": "toilet", "keys": ["toalett", "toaletten", "toa"],
		"sv": "Det finns en toalett på stationen.", "en": "There is a toilet at the station."},
]

## Where the things one kind of place sells are bought (said by people who do not sell them).
const ELSEWHERE: Dictionary = {
	"food": ["Mat köper du i mataffären vid torget.", "You buy food at the grocery store on the square."],
	"cafe": ["Kaffe och bullar köper du på konditoriet vid torget.", "You buy coffee and buns at the pastry shop on the square."],
	"ticket": ["Biljetter köper du på stationen.", "You buy tickets at the station."],
	"clothes": ["Kläder köper du i en klädbutik i staden.", "You buy clothes at a clothes shop in the city."],
	"furniture": ["Möbler köper du i en möbelbutik i staden.", "You buy furniture at a furniture shop in the city."],
	"books": ["Böcker köper du i bokhandeln i staden.", "You buy books at the bookshop in the city."],
	"flowers": ["Blommor köper du i blomsterbutiken i staden.", "You buy flowers at the flower shop in the city."],
	"bike": ["Cyklar köper du i cykelbutiken i staden.", "You buy bicycles at the bicycle shop in the city."],
}

## Questions the person asks you, to keep the talk going. Each is asked once.
const QUESTIONS: Array = [
	{"id": "d_from", "sv": "Var kommer du ifrån?", "en": "Where are you from?"},
	{"id": "d_like", "sv": "Trivs du här i Solberga?", "en": "Do you like it here in Solberga?"},
	{"id": "d_free", "sv": "Vad gör du på fritiden?", "en": "What do you do in your free time?"},
	{"id": "d_long", "sv": "Hur länge har du bott här?", "en": "How long have you lived here?"},
	{"id": "d_swedish", "sv": "Hur går det med svenskan?", "en": "How is the Swedish going?"},
	{"id": "d_place", "sv": "Har du en favoritplats i stan?", "en": "Do you have a favourite place in town?"},
]

## Towns that are not Uppsala C: the ticket counter sells no tickets to them (keys folded, 0.9.68).
const TOWN_NAMES: Dictionary = {"stockholm": "Stockholm", "goteborg": "Göteborg", "malmo": "Malmö", "umea": "Umeå", "vasteras": "Västerås", "orebro": "Örebro", "linkoping": "Linköping", "norrkoping": "Norrköping", "jonkoping": "Jönköping", "helsingborg": "Helsingborg", "gavle": "Gävle", "sundsvall": "Sundsvall", "karlstad": "Karlstad", "lulea": "Luleå", "vaxjo": "Växjö", "kalmar": "Kalmar", "lund": "Lund", "falun": "Falun"}

const SYSTEM_PROMPT: String = "You are a friendly Swedish townsperson in the town of Solberga. The learner is practising Swedish at a beginner level. Reply in simple Swedish, in one or two short sentences. Answer what they said first; you may then ask one short question back. Use only simple words. Never use English."


# ---------------------------------------------------------------- the talk

## A new talk: nothing said yet.
static func new_state() -> Dictionary:
	return {"pending": {}, "asked": {}, "told": {}, "you_name": "", "greeted": false, "named": false,
		"bought": 0, "spent_total": 0, "closing": false, "miss": 0, "last_sv": "", "last_en": "", "last_product": "",
		"last_topic": "", "last_q": "", "n": 0, "quiet": 1, "more_asked": 0, "said": "", "listed": 0, "last_question_sv": "", "last_question_en": "", "proposal": {}, "spoken": {}, "last_repair": false, "real_sv": "", "real_en": "", "real_q_sv": "", "real_q_en": ""}


## How the person opens the talk when they have no lesson line of their own: a
## greeting, then what a person in their place would say next.
static func opening(st: Dictionary, ctx: Dictionary) -> Dictionary:
	var r: Dictionary = _new_reply()
	var mood: String = str(ctx.get("mood", "kind"))
	var you: String = str(ctx.get("you_name", ""))
	st["you_name"] = you
	var hello_sv: String = "Hej!"
	var hello_en: String = "Hi!"
	var hour: float = float(ctx.get("hour", 12.0))
	if hour >= 5.0 and hour < 10.0:
		hello_sv = "God morgon!"
		hello_en = "Good morning!"
	elif mood == "chatty":
		hello_sv = "Hej, hej!"
		hello_en = "Hi there!"
	if you != "" and bool(ctx.get("met", false)) and mood != "grumpy":
		hello_sv = "Hej igen, " + you + "!"
		hello_en = "Hi again, " + you + "!"
	st["greeted"] = true
	var basket: Array = ctx.get("basket", [])
	if bool(ctx.get("at_work", false)) and len(basket) > 0:
		_say(r, hello_sv, hello_en)
		_checkout(st, ctx, r)
		return _finish(st, ctx, r)
	if bool(ctx.get("at_work", false)) and str(ctx.get("service", "")) != "":
		var line: Array = _service_opener(ctx)
		if mood == "grumpy":
			_say(r, str(line[0]), str(line[1]))
		else:
			_say(r, hello_sv + " " + str(line[0]), hello_en + " " + str(line[1]))
		st["pending"] = {"t": "what"}
		return _finish(st, ctx, r)
	if you == "" and not bool(ctx.get("met", false)):
		st["named"] = true
		_say(r, hello_sv + " Jag heter " + str(ctx.get("name", "")) + ". Vad heter du?",
			hello_en + " My name is " + str(ctx.get("name", "")) + ". What's your name?")
		st["pending"] = {"t": "q", "id": "r_name"}
		st["last_q"] = "r_name"
		st["asked"]["r_name"] = true
		return _finish(st, ctx, r)
	if mood == "grumpy":
		_say(r, "Hej. Ja?", "Hi. Yes?")
		return _finish(st, ctx, r)
	_say(r, hello_sv + " Hur är läget?", hello_en + " How are things?")
	st["pending"] = {"t": "how"}
	st["last_q"] = "how"
	st["asked"]["how"] = true
	return _finish(st, ctx, r)


## One turn: what the person answers to what you said. Returns "sv" and "en"
## (their line), "effects" (things that now happen: see conversation_panel.gd),
## "close" (the talk is over), "understood" (false when nothing was understood)
## and "tip" (a short note in English about how to say it, or "").
## A line about how the person is ("Hur mår du?", "Hur är läget?", "Allt bra") answers "how are you"; any other question does not (0.9.89)
static func _is_how_text(text: String) -> bool:
	var f: String = fold(text.to_lower())
	for k in ["hur mar", "mar du", "laget", "hur gar det", "hur ar det", "allt bra", "hur gar", "vad hander"]:
		if str(k) in f:
			return true
	return false


## A line that opens with a question word or a question verb: "Kan du simma?", "Vad kostar det?" (0.9.89)
static func _opens_question(text: String) -> bool:
	var ws: Array = words(text)
	return len(ws) > 0 and str(ws[0]) in ["vad", "vem", "vilken", "vilket", "vilka", "hur", "var", "nar", "varfor", "kan", "ar", "har", "vill", "gor", "vet", "gillar", "tycker", "finns", "ska", "far", "bor", "jobbar", "kommer", "skulle"]


## "Jag vill ha en te... nej, en kaffe.": at the counter a "nej" with a thing after it is a correction, so the order is
## what comes after it (round 30). "" when the turn is not a correction.
static func _correction_tail(text: String, ctx: Dictionary) -> String:
	if not bool(ctx.get("at_work", false)):
		return ""
	var at: int = text.to_lower().find("nej,")
	if at < 0:
		return ""
	if len(find_products(words(text.substr(0, at)), ctx.get("all_products", []))) == 0:
		return ""
	var tail: String = text.substr(at + 4).strip_edges()
	if len(find_products(words(tail), ctx.get("all_products", []))) == 0:
		return ""
	return tail


static func turn(text_in: String, st: Dictionary, ctx: Dictionary) -> Dictionary:
	st["turn_raw"] = text_in   # the whole learner turn, so a reply can tell "bra, och du?" from another "and you?" (0.9.95)
	var text: String = text_in
	var tail: String = _correction_tail(text_in, ctx)
	if tail != "":
		text = tail
	# On a returning visit the talk asks how the person is ("Hur är läget?"). A question typed then ("Kan du simma?") gets its
	# own answer, not "Jaså, simma? Berätta mer!". "Bra, tack! Och du?" is still an answer to it (0.9.89)
	if str(st.get("pending", {}).get("t", "")) == "how" and "?" in text and _opens_question(text) and not _is_how_text(text):
		st["pending"] = {}
	var moves: Array = []
	for c in clauses(text):
		for m in moves_of(str(c), st, ctx):
			moves.append(m)
	# "Jag ändrade mig, kan jag få pengarna tillbaka?" asks for money back: the turn is not "still deciding", whichever clause says it (0.9.84)
	if _any(_alias(words(text)), ["pengarna", "tillbaka", "aterbetala", "retur"]):
		moves = _without_kind(moves, "undecided")
		moves = _without_kind(moves, "understood")
	var r: Dictionary = respond(moves, st, ctx)
	# A fact the talk does not know (where something is, how far, the NPC's own pets or family): the NPC says so, and does
	# not make it up or ask the learner to repeat a repair (0.9.87). The local model is not asked these (is_fact_question).
	# Solberga has no bank (no bank in its data): that is the answer, not "ask someone in the square"
	if is_fact_question(text) and _any(words(text), ["banken", "bank"]):
		r["sv"] = "Det finns ingen bank i Solberga, tyvärr."
		r["en"] = "There is no bank in Solberga, sorry."
		r["understood"] = true
	elif is_fact_question(text) and (not bool(r["understood"]) or _repair_text(str(r["sv"]))):
		r["sv"] = "Det vet jag inte säkert, tyvärr. Fråga någon på torget!"
		r["en"] = "I'm not sure, sorry. Ask someone in the square!"
		r["understood"] = true
	# Corrections are a setting (tutor.gd): on by default, the rule behind them only when detailed
	var corr: Dictionary = Tutor.corrections(ctx.get("tutor", {}))
	if str(r["tip"]) == "" and bool(r["understood"]) and bool(corr["tip"]):
		r["tip"] = recast(text)
		if str(r["tip"]) != "" and bool(corr["detailed"]):
			r["tip"] = str(r["tip"]) + " " + str(Tutor.RULE_NOTE)
	return r


## A gentle correction, the way a friendly listener does it: they understood
## you and answered, and you get a short note about the form. Returns "" when
## there is nothing to say. (After «kan», «vill», «får», «ska» and «måste» the
## verb keeps its basic form: «Kan jag köpa ...», not «köp» or «köper».)
static func recast(text: String) -> String:
	for c in clauses(text):
		var f: Array = words(str(c))
		var modal: String = ""
		var at: int = -9
		var i: int = 0
		while i < len(f):
			var w: String = str(f[i])
			# "dina" is for more than one; with one person, "din" (0.9.78). A tip only: the line is still understood.
			if w == "dina" and i + 1 < len(f) and str(f[i + 1]) in SINGULAR_FAMILY:
				var one: String = str(f[i + 1])
				return "You were understood. A small thing: «dina» is for more than one. With one " + one + ", say «din " + one + "»."
			if w in MODALS:
				modal = str(MODALS[w])
				at = i
			elif modal != "" and i - at <= 2 and w in VERB_FIX:
				var before: String = ""
				if i > 0:
					before = str(f[i - 1])
				if not (before in ["en", "ett", "nagot", "mitt", "ditt", "det"]):
					return "You were understood. A small thing: after «" + modal + "» the verb keeps its basic form: «" + str(VERB_FIX[w]) + "». For example: «Kan jag " + str(VERB_FIX[w]) + " …?»"
			i += 1
	return ""


## A short answer that leaves words out, read against the yes/no question the talk asked last (round 27, context_reply.gd).
## "Bara cykel" to "Kan du åka skateboard?" becomes a limit the talk answers ("lim"). A fragment that does not resolve goes to
## the unknown-word repair, which asks what is meant. Only a turn made of answer-like moves is read this way, so a request
## or a greeting is never taken for an answer.
static func _context_moves(moves: Array, st: Dictionary, ctx: Dictionary) -> Array:
	var question: Array = ContextReply.question_of(str(st.get("last_question_sv", "")))
	if len(question) == 0:
		return moves
	for m in moves:
		if not (str(m["k"]) in ["unknown", "topic", "yes", "no", "ack"]):
			return moves
	var verbs: Dictionary = ctx.get("verb_forms", {})
	var vocab: Dictionary = ctx.get("form_index", {})
	var out: Array = []
	var done: Dictionary = {}   # the moves of one clause share its text: each text is read once
	for m in moves:
		var text: String = str(m.get("t", ""))
		var rd: Dictionary = ContextReply.read(ContextReply.tokens_of(text), question, verbs, vocab)
		var kind: String = str(rd["kind"])
		if kind == "":
			out.append(m)
			continue
		if text in done:
			continue
		done[text] = true
		if kind == "unclear":
			out.append({"k": "unknown", "t": text})
		else:
			out.append({"k": "lim", "kind": kind, "detail": str(rd["detail"]), "t": text})
	return out


## Answers a list of moves (see moves_of).
## reaction (0.9.79): a line said after the answer and any question, e.g. the exchange's followup. It never
## replaces the answer.
static func respond(moves: Array, st: Dictionary, ctx: Dictionary, reaction: Dictionary = {}) -> Dictionary:
	moves = _context_moves(moves, st, ctx)
	# "Och du, hur mår du?" is one question. The how-are-you answer already says "and you?", so the "and you" part is left out (0.9.84)
	if _has_kind(moves, "how_q"):
		moves = _without_kind(moves, "recip")
	# "Och du, var är du från?" is one question too: the answer about where the talk is from, without "and you" (0.9.91)
	if _has_kind(moves, "q_from"):
		moves = _without_kind(moves, "recip")
	# Two clauses that both say "still deciding" get one answer, not two (0.9.84)
	var seen_undecided: bool = false
	var once: Array = []
	for m in moves:
		if str(m["k"]) == "undecided":
			if seen_undecided:
				continue
			seen_undecided = true
		once.append(m)
	moves = once
	var r: Dictionary = _new_reply()
	# A plan that was turned down gets no "how nice, I'll bake" reaction: that is said of a yes (0.9.79).
	if _has_kind(moves, "plan_no"):
		reaction = {}
	r["reaction"] = reaction
	st["n"] = int(st["n"]) + 1
	var before: Dictionary = st["pending"]
	st["pending"] = {}
	r["before"] = before
	# English is noticed before anything else, so it is never taken for an answer
	var all_unknown: bool = len(moves) > 0
	var raw_said: String = ""
	for m in moves:
		if str(m["k"]) != "unknown":
			all_unknown = false
		raw_said += " " + str(m.get("t", ""))
	if all_unknown and is_english(raw_said):
		_in_english(raw_said, st, ctx, r, before)
		return _finish(st, ctx, r)
	var left: Array = _resolve_pending(before, moves, st, ctx, r)
	var settled: bool = left != moves or len(r["parts"]) > 0 or len(r["ask"]) > 0
	r["solo"] = len(moves) == 1
	var unknown: int = 0
	var known: int = 0
	var unknown_raw: String = ""
	var has_leaving: bool = false
	var heard: bool = false
	var heard_q: bool = false
	for m in left:
		if str(m["k"]) == "leaving":
			has_leaving = true
	# "Jag heter Ian. Trevligt att träffas!": the name is answered, and "likewise" is left out (0.9.67)
	var has_intro: bool = _has_kind(moves, "intro")
	for m in left:
		var mv: Dictionary = m
		if has_leaving and str(mv["k"]) in ["bye", "thanks", "no"]:
			continue
		if has_intro and str(mv["k"]) == "meet":
			continue
		if str(mv["k"]) == "price" and _price_said_already(mv, left):
			continue
		# An item this place does not stock, and no shop sells (round 23): "Glass har vi inte."
		if str(mv["k"]) == "unstocked":
			known += 1
			var pr: Dictionary = mv["p"]
			_say(r, _cap(_plain(str(pr["name"])).to_lower()) + " har vi inte.", "We don't have " + _plain(str(pr["name_en"])) + ".")
			continue
		# A part of an order that the shop does not follow is said back as not caught (round 23). It is a statement, so the
		# question the reply ends with stays the only one.
		if str(mv["k"]) == "missed":
			known += 1
			_say(r, "Jag förstod inte «" + str(mv.get("t", "")) + "».", "I didn't catch “" + str(mv.get("t", "")) + "”.")
			continue
		if str(mv["k"]) == "unknown":
			# Only everyday words the talk does not model: heard, not asked about (0.9.84)
			if _heard(str(mv.get("t", ""))):
				heard = true
				if "?" in str(mv.get("t", "")):
					heard_q = true
				continue
			unknown += 1
			unknown_raw += " " + str(mv.get("t", ""))
			continue
		known += 1
		_handle(mv, st, ctx, r)
	if len(r["parts"]) > 0 or len(r["effects"]) > 0 or bool(r["close"]):
		known += 1
	# A greeting and a question the talk does not follow: the greeting is said, and the question still gets its answer (0.9.92)
	var only_greet: bool = true
	for m in left:
		if str(m["k"]) != "greet" and str(m["k"]) != "unknown":
			only_greet = false
	if heard and unknown == 0 and (known == 0 or only_greet) and (len(r["parts"]) == 0 or only_greet) and len(r["effects"]) == 0 and not bool(r["close"]):
		# A question the talk does not know is answered as a person would: not knowing, and turning it back (0.9.85)
		var nat: Array = _natural_fallback(raw_said, heard_q)
		_say(r, str(nat[0]), str(nat[1]))
		st["miss"] = 0
	if unknown > 0 and known == 0:
		if len(_reaction_in(unknown_raw)) > 0:
			_react(r, unknown_raw)
			st["miss"] = 0
			st["pending"] = before
		else:
			_not_understood(st, ctx, r, before, unknown_raw)
	elif unknown > 0:
		# A person who followed most of a turn does not stop to ask about one ordinary word (curveball round, 0.9.83).
		# The words they did follow are answered; a word with a feeling or the weather in it gets its reaction.
		st["miss"] = 0
		if len(_reaction_in(unknown_raw)) > 0 and not bool(r["answered"]):
			_react(r, unknown_raw)
		else:
			# Several words the talk cannot follow, and not words its own reply already used ("kronor" said back is understood): ask about the last one
			var unknown_left: Array = _unknown_tokens(unknown_raw, _join(r["parts"], " "))
			if len(unknown_left) >= 2:
				var asked_word: String = str(unknown_left[len(unknown_left) - 1])
				r["reaction"] = {}
				if fold(asked_word.to_lower()) in TOPIC_WORDS:
					_say(r, "Jaså, " + asked_word + "? Berätta mer!", "Oh, " + asked_word + "? Tell me more!")
				else:
					r["repair"] = true
					_say(r, "Vad menar du med «" + asked_word + "»?", "What do you mean by “" + asked_word + "”?")
	else:
		st["miss"] = 0
	# A question that is still open stays open when you only said hello or your name.
	if not settled and len(st["pending"]) == 0 and len(r["ask"]) == 0 and str(before.get("t", "")) in ["how", "q", "what"] and is_phatic(moves):
		st["pending"] = before
	_small_talk(st, ctx, r)
	if len(r["parts"]) == 0 and len(r["ask"]) == 0 and not bool(r["close"]):
		if str(before.get("t", "")) == "what" and bool(ctx.get("at_work", false)) and len(st["pending"]) == 0:
			# At the counter a small word is not an order: they ask again what you would like
			var sorry_now: bool = _has_kind(moves, "sorry") or _any(words(raw_said), ["forlat", "ursakta"])
			_ask(r, 3, "Ingen fara! Vad vill du ha?" if sorry_now else "Säg gärna vad du vill ha!", "No worries! What would you like?" if sorry_now else "Just tell me what you'd like!", {"t": "what"})
		elif str(ctx.get("mood", "kind")) == "grumpy":
			_say(r, "Mm.", "Mm.")
		elif str(before.get("id", "")) in ["d_from", "r_from"] and (_any(words(raw_said), YES) or _any(words(raw_said), NO)):
			_say(r, "Från vilket land eller vilken stad?", "From which country or town?")
		else:
			_echo_say(r, raw_said, "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Hur då?", "How so?")
	return _finish(st, ctx, r)


## The buttons to show under the talk: things you could say right now.
static func suggestions(st: Dictionary, ctx: Dictionary) -> Array:
	var out: Array = []
	var p: Dictionary = st["pending"]
	var kind: String = str(p.get("t", ""))
	if kind == "choose":
		for o in p.get("options", []):
			var op: Dictionary = o
			out.append({"sv": _cap(str(op["say"])) + ", tack.", "en": str(op["name_en"])})
		out.append({"sv": "Nej tack.", "en": "No thanks."})
		return out
	if kind == "work" or kind == "member" or kind == "pay" or kind == "confirm":
		out.append({"sv": "Ja, tack.", "en": "Yes, please."})
		out.append({"sv": "Nej tack.", "en": "No thanks."})
		return out
	if kind == "more":
		out.append({"sv": "Nej tack, det är bra så.", "en": "No thanks, that's all."})
	if bool(ctx.get("at_work", false)):
		var n: int = 0
		for pr in ctx.get("products", []):
			var prod: Dictionary = pr
			if n >= 4:
				break
			out.append({"sv": _cap(str(prod["say"])) + ", tack.", "en": str(prod["name_en"]) + " · " + str(int(prod["price"])) + " kr"})
			n += 1
		if len(ctx.get("products", [])) > 0:
			out.append({"sv": "Vad har ni?", "en": "What do you have?"})
		if str(ctx.get("service", "")) == "gym":
			out.append({"sv": "Jag vill köpa ett gymkort.", "en": "I'd like to buy a gym card."})
		if str(ctx.get("work", "none")) != "none":
			out.append({"sv": "Kan jag jobba här?", "en": "Can I work here?"})
	else:
		var asked: Dictionary = st["asked"]
		var ideas: Array = [["how", "Hur mår du?", "How are you?"], ["q_live", "Var bor du?", "Where do you live?"],
			["q_work", "Vad jobbar du med?", "What do you do for work?"], ["q_like", "Vad gillar du?", "What do you like?"],
			["q_from", "Var kommer du ifrån?", "Where are you from?"]]
		var shown: int = 0
		for idea in ideas:
			if shown >= 3:
				break
			if str(idea[0]) in asked:
				continue
			out.append({"sv": str(idea[1]), "en": str(idea[2])})
			shown += 1
	out.append({"sv": "Vad sa du?", "en": "What did you say? (they repeat it slowly)"})
	out.append({"sv": "Hej då!", "en": "Goodbye!"})
	return out


## The messages for an optional local language model (Ollama-style /api/chat), 0.9.86 prototype.
## `history` is the chat so far, ending with the learner's latest line. `ctx` is the talk's context: the NPC's profile
## lines are the only facts the model is given about the NPC, so it does not make them up.
static func model_body(npc_name: String, history: Array, model_name: String, ctx: Dictionary) -> Dictionary:
	var prof: Dictionary = ctx.get("profile", {})
	var facts: String = ""
	for key in ["live", "work", "like", "from", "pet", "family"]:
		var line: Array = prof.get(key, [])
		if len(line) >= 1:
			facts += " " + str(line[0])
	var system: String = SYSTEM_PROMPT + " Your name is " + npc_name + "."
	if facts == "":
		system += " You have no facts about yourself to share here."
	else:
		system += " These are the only facts about you:" + facts
	system += " If you are asked about anything else, say that you do not know, in one short sentence. Do not invent places, prices or people."
	var messages: Array = [{"role": "system", "content": system}]
	for m in history:
		messages.append(m)
	# llama.cpp's server (POST /v1/chat/completions, the one the game bundles, 0.9.87) takes these top-level fields
	return {"model": model_name, "stream": false, "messages": messages, "temperature": 0.3, "max_tokens": 60}


## Limits for a reply from the local model (0.9.86 prototype): short, in Swedish, and only words the learner knows.
const LLM_MAX_SENTENCES: int = 2
const LLM_MAX_WORDS: int = 28
const LLM_MAX_UNKNOWN: int = 1
const LLM_ENGLISH: Array = ["the", "and", "you", "are", "what", "that", "with", "have", "this", "your", "dont", "yes", "thanks", "how", "why", "they", "there", "im", "from"]


## Whether a reply from the local model may be shown (0.9.86 prototype). `allowed` holds the learner's known words, folded.
## The reply must be one or two sentences, at most LLM_MAX_WORDS words, have no English word, and have at most
## LLM_MAX_UNKNOWN words that are neither the learner's nor small words of the language. Otherwise the rules' reply is used.
static func llm_reply_ok(text: String, allowed: Dictionary) -> bool:
	var s: String = text.strip_edges()
	if s == "":
		return false
	# A sentence ends in a word that ends in . ! or ? (the count is per word, so it does not depend on how split() treats dots)
	var ends: int = 0
	for tok in s.split(" ", false):
		var tk: String = str(tok)
		if tk.ends_with(".") or tk.ends_with("!") or tk.ends_with("?"):
			ends += 1
	if ends > LLM_MAX_SENTENCES:
		return false
	var ws: Array = words(s)
	if len(ws) == 0 or len(ws) > LLM_MAX_WORDS:
		return false
	var unknown: int = 0
	for w in ws:
		var lw: String = str(w)
		if lw in LLM_ENGLISH:
			return false
		# Only the learner's own words and the small words of the language count as known; TOLERATED does not
		if not (lw in FUNCTION_WORDS or lw in allowed):
			unknown += 1
	return unknown <= LLM_MAX_UNKNOWN


## A reply that is a repair, not an answer (it asks what the learner meant, or says it did not understand) (0.9.87)
static func _repair_text(sv: String) -> bool:
	return "förstår inte" in sv or "Vad menar du med" in sv or "Kan du säga det igen" in sv or "Vad sa du" in sv


## A question the local model is never asked, and the talk never answers with a made-up fact (0.9.87): where something is,
## how far, how old, opening hours, a price, the NPC's own pets, relatives or car. The trial showed the model invents these
## (an age, a pharmacy "in the centre", shop hours, a dog called Luna).
## The raw words of a line, lower case, marks taken out (not folded, so the words can be said back as written).
static func _raw_words(said: String) -> Array:
	var clean: String = said.to_lower()
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	return clean.split(" ", false)


## One of several answers, picked by the words of the line, so the same line always gets the same answer (0.9.92).
static func _pick_pair(said: String, options: Array) -> Array:
	var n: int = 0
	for w in words(said):
		n += len(str(w))
	var pair: Array = options[n % len(options)]
	return [str(pair[0]), str(pair[1])]


## What a person says back to a line that no other rule answers (0.9.92). It used to be "Jaså? Berätta mer!" and
## "Hmm, det vet jag inte säkert. Och du?" for almost everything: now the answer fits what was said. Returns [sv, en].
static func _natural_fallback(said: String, is_q: bool, generic: bool = true) -> Array:
	var f: Array = words(said)
	var raw: Array = _raw_words(said)
	# A greeting or a filler in front ("Hej! Kan du simma?") is not part of the question: the words after it are read
	var off: int = 0
	while off < len(f) - 2 and str(f[off]) in ["hej", "hejsan", "tja", "hallo", "god", "ursakta", "ja", "nej", "okej", "men", "och", "ah", "ah", "aa", "oj", "aha", "jaha"]:
		off += 1
	if off > 0:
		var f2: Array = []
		var raw2: Array = []
		for i in range(off, len(f)):
			f2.append(f[i])
		for i in range(off, len(raw)):
			raw2.append(raw[i])
		f = f2
		raw = raw2
	var w0: String = str(f[0]) if len(f) > 0 else ""
	var w1: String = str(f[1]) if len(f) > 1 else ""
	var w2: String = str(raw[2]) if len(raw) > 2 else ""
	# The returning remarks come before the question or statement split: "Jag kommer tillbaka, okej?" is both (0.9.92)
	if w0 == "jag" and w1 == "var" and "har" in f:
		return ["Jaha, då har vi setts förut! Kul att du är tillbaka.", "Oh, so we've met before! Nice that you're back."]
	if "tillbaka" in f and ("okej" in f or "stund" in f or "komma" in f or "kommer" in f):
		return ["Okej, ta din tid! Jag finns här.", "Okay, take your time! I'm here."]
	if w0 == "jag" and "igen" in f:
		return ["Vad kul att du är tillbaka!", "How nice that you're back!"]
	if is_q:
		if w0 == "ar" and w1 == "du":
			if "robot" in f:
				return ["Nej, jag är ingen robot. Jag är en vanlig människa.", "No, I'm not a robot. I'm an ordinary person."]
			for praise in ["vacker", "snygg", "söt", "trevlig", "rolig", "snäll", "duktig", "fin", "vänlig"]:
				if praise in f:
					return _pick_pair(said, [["Tack, vad snällt att du säger det!", "Thank you, that's kind of you to say!"],
						["Åh, tack! Och du?", "Oh, thanks! And you?"]])
			return _pick_pair(said, [["Ja, lite grann. Och du?", "Yes, a little. And you?"],
				["Nej, inte riktigt. Hur är det med dig?", "Not really. How about you?"],
				["Hmm, det kan man nog säga. Och du?", "Hmm, you could say that. And you?"]])
		if w0 == "kan" and w1 == "du":
			return _pick_pair(said, [["Ja, det kan jag. Och du?", "Yes, I can. And you?"],
				["Nej, inte så bra. Men jag försöker!", "Not very well. But I try!"],
				["Ja, lite grann. Varför frågar du?", "Yes, a little. Why do you ask?"]])
		if w0 in ["kan", "far", "ska", "vill"] and w1 == "jag":
			return _pick_pair(said, [["Ja, visst! Vad gäller det?", "Yes, sure! What is it about?"],
				["Ja, gärna!", "Yes, gladly!"],
				["Säg gärna vad du behöver!", "Just tell me what you need!"]])
		if w0 == "har" and w1 == "du":
			return _pick_pair(said, [["Ja, ibland. Och du?", "Yes, sometimes. And you?"],
				["Nej, inte än. Har du?", "Not yet. Have you?"],
				["Hmm, det har jag nog. Och du?", "Hmm, I probably have. And you?"]])
		# A question about the world while the talk waits for the name: it says it does not know (the name branch's own line)
		if not generic and w0 in ["varfor", "vad", "hur", "var", "nar", "vilken", "vilka", "vem"]:
			return []
		if w0 == "varfor":
			return _pick_pair(said, [["Hmm, jag har inte tänkt på det. Varför undrar du?", "Hmm, I haven't thought about it. Why do you ask?"],
				["Jag vet inte riktigt varför. Vad tror du?", "I don't really know why. What do you think?"]])
		if w0 == "vad" and (w1 == "tycker" or w1 == "tror"):
			return _pick_pair(said, [["Jag tycker att det är ganska bra. Och du?", "I think it's quite good. And you?"],
				["Hmm, jag har inte riktigt bestämt mig. Vad tycker du?", "Hmm, I haven't quite made up my mind. What do you think?"]])
		if w0 == "hur" and w1 == "mycket":
			return ["Hmm, det vet jag inte riktigt. Fråga i kassan, där vet de.", "Hmm, I don't really know. Ask at the till, they'll know."]
		if w0 == "vad":
			return _pick_pair(said, [["Hmm, jag är inte säker. Vad tycker du?", "Hmm, I'm not sure. What do you think?"],
				["Jag förstår inte riktigt. Vad menar du?", "I don't quite follow. What do you mean?"]])
		if w0 == "var" or w0 == "nar" or w0 == "vilken" or w0 == "vilka" or w0 == "vem":
			return ["Hmm, det vet jag inte säkert. Fråga någon på torget!", "Hmm, I'm not sure. Ask someone in the square!"]
		if not generic:
			return []
		return _pick_pair(said, [["Hmm, jag har inte tänkt på det. Och du?", "Hmm, I haven't thought about that. And you?"],
			["Hmm, jag vet inte riktigt. Vad tycker du?", "Hmm, I don't really know. What do you think?"]])
	# statements
	if w0 == "jag" and w1 == "ar":
		var adj: String = str(f[2]) if len(f) > 2 else ""
		if "inte" in f or adj in ["har", "her", "ha", "hemma", "ute", "inne", "idag", "nu", "just"]:
			adj = ""
		if adj in ["glad", "jatteglad", "lycklig", "nojd", "gladare"]:
			return _pick_pair(said, [["Vad roligt! Varför är du så glad?", "How nice! Why are you so happy?"],
				["Vad kul att höra!", "Great to hear!"]])
		if adj in ["full", "berusad"]:
			return ["Oj, då ska du nog dricka lite vatten och ta det lugnt.", "Oh, then you should drink some water and take it easy."]
		if adj in ["trott", "sliten", "utmattad"]:
			return ["Ja, det är lätt att bli trött. Ta det lugnt idag.", "Yes, it's easy to get tired. Take it easy today."]
		if adj in ["sjuk", "forkyld", "dalig"]:
			return ["Åh, vad tråkigt. Hoppas att du blir bättre snart!", "Oh, that's too bad. I hope you feel better soon!"]
		if adj in ["nervos", "orolig", "radd"]:
			return ["Oroa dig inte, det går nog bra!", "Don't worry, it will probably be fine!"]
		if adj in ["ledsen", "besviken", "ensam"]:
			return ["Åh nej, vad tråkigt. Vill du berätta?", "Oh no, how sad. Do you want to tell me?"]
		if adj in ["hungrig"]:
			return ["Då kan du ta en fika här!", "Then you can have a fika here!"]
		if adj in ["torstig"]:
			return ["Vill du ha något att dricka?", "Would you like something to drink?"]
		if adj in ["ny", "nykomling"] or "forsta" in f:
			return ["Välkommen till Solberga!", "Welcome to Solberga!"]
		if adj in ["frisk", "pigg"]:
			return ["Vad bra att du är frisk!", "Good that you're healthy!"]
		if adj in ["kall"]:
			return ["Brr, ja, det är kallt. Ta på dig något varmt!", "Brr, yes, it's cold. Put on something warm!"]
		if adj in ["tung", "stressad"]:
			return ["Oj, det låter tungt. Ta det lugnt.", "Oh, that sounds heavy. Take it easy."]
		if adj in ["tidig", "tidigt"]:
			return ["Ja, det är tidigt! Har du sovit bra?", "Yes, it's early! Did you sleep well?"]
		if adj in ["fattig", "skyldig"]:
			return ["Det är lugnt, det går bra.", "It's all right, it will be fine."]
		if adj in ["saker", "redo", "klar"]:
			return ["Bra, då kör vi!", "Good, then let's go!"]
		if adj in ["liten", "stor", "lång", "kort"]:
			return ["Jaså, du är " + adj + ". Hur gammal är du?", "Oh, you're " + adj + ". How old are you?"]
		if adj != "":
			return _pick_pair(said, [["Jaså, du är " + adj + ". Hur mår du annars?", "Oh, you're " + adj + ". How are you otherwise?"],
				["Jaså, så är det. Och du?", "Oh, is that so. And you?"]])
		return _pick_pair(said, [["Jaså, det var trevligt att höra. Och du?", "Oh, good to hear. And you?"],
			["Jaså, så är det. Hur mår du annars?", "Oh, is that so. How are you otherwise?"]])
	if w0 == "jag" and w1 == "kan" and w2 != "":
		return _pick_pair(said, [["Jaså, du kan " + w2 + "! Vad bra.", "Oh, you can " + w2 + "! Nice."],
			["Vad bra att du kan " + w2 + "!", "How good that you can " + w2 + "!"]])
	if w0 == "jag" and w1 == "har":
		if "inte" in f or "ingen" in f or "inget" in f:
			return ["Åh, det var tråkigt. Men det ordnar sig nog!", "Oh, that's a shame. But it will probably work out!"]
		return ["Jaså, du har det! Det låter trevligt.", "Oh, you have that! That sounds nice."]
	if w0 == "jag" and w1 == "tanker":
		return ["Jaså, det låter spännande! Berätta mer.", "Oh, that sounds exciting! Tell me more."]
	if w0 == "jag" and (w1 == "ska" or w1 == "kommer"):
		return _pick_pair(said, [["Jaså! När ska du det?", "Oh! When are you going to?"],
			["Okej, då ses vi då!", "Okay, then see you!"]])
	if w0 == "jag" and (w1 == "tycker" or w1 == "gillar" or w1 == "alskar"):
		return _pick_pair(said, [["Jaså, tycker du det? Varför då?", "Oh, you think so? Why?"],
			["Jaså, det var intressant. Varför tycker du så?", "Oh, that's interesting. Why do you think so?"]])
	if w0 == "du" and w1 == "ar":
		for bad in ["dum", "tradig", "konstig", "larvig", "fel", "elak", "dalig", "taskig"]:
			if bad in f:
				return _pick_pair(said, [["Oj, det var inte snällt.", "Oh, that wasn't nice."],
					["Åh, säg inte så.", "Oh, don't say that."]])
		for good in ["snäll", "trevlig", "duktig", "bra", "fin", "söt", "vacker", "snygg", "rolig"]:
			if good in f:
				return ["Tack så mycket, vad snällt!", "Thank you, how kind!"]
	if w0 == "du" and w1 == "pratar":
		return ["Jaha, pratar jag konstigt? Säg till om jag pratar för fort.", "Oh, do I talk strangely? Tell me if I talk too fast."]
	if "forlat" in f or "ursakta" in f or "sorry" in f:
		return ["Det är lugnt, ingen fara!", "No problem, no worries!"]
	if "tack" in f:
		return _pick_pair(said, [["Ingen orsak!", "You're welcome!"], ["Det var så lite!", "It was nothing!"]])
	if "haha" in f or "hehe" in f or "ha" in f:
		return ["Haha, roligt!", "Haha, fun!"]
	if not generic:
		return []
	return _pick_pair(said, [["Jaså, så var det. Och du?", "Oh, is that so. And you?"],
		["Jaså! Berätta mer.", "Oh! Tell me more."],
		["Oj, det var något nytt. Hur då?", "Oh, that was something new. How so?"],
		["Vad spännande! Hur gick det?", "How exciting! How did it go?"]])


static func is_fact_question(text: String) -> bool:
	var f: Array = words(text)
	var place: bool = _ph(f, "var ligger") or _ph(f, "var finns") or _ph(f, "var hittar") \
		or (_ph(f, "var ar") and not ("du" in f) and not ("ni" in f))
	if place or _ph(f, "hur langt") or _ph(f, "hur gammal") or _ph(f, "nar oppnar") or _ph(f, "nar stanger") \
			or _ph(f, "hur mycket") or _ph(f, "kostar"):
		return true
	var own: Array = ["barn", "familj", "syskon", "hund", "katt", "kanin", "fagel", "hast", "djur", "syster", "bror", "fru", "man", "son", "dotter", "mamma", "pappa", "bil"]
	if (_ph(f, "har du") or _ph(f, "vad heter din") or _ph(f, "vad heter ditt") or _ph(f, "ar du gift")) and _any(f, own):
		return true
	return false


# ------------------------------------------------------------ understanding

## Lower-case words without punctuation, with å ä ö folded to a a o, so a
## missing dot over a letter still matches.
static func words(text: String) -> Array:
	var clean: String = text.to_lower()
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	var out: Array = []
	for w in clean.split(" ", false):
		out.append(fold(str(w)))
	return out


static func fold(w: String) -> String:
	return w.replace("å", "a").replace("ä", "a").replace("ö", "o").replace("é", "e")


## English words the talk reads as their Swedish, so a mixed line is understood ("Where's your mom?"). Used for
## the moves only; the check for English (is_english) still sees the words as written (0.9.78).
const ENGLISH_ALIAS: Dictionary = {"where": "var", "much": "mycket", "thank": "tack", "thanks": "tack", "your": "din", "mom": "mamma", "mum": "mamma", "mother": "mamma",
	"dad": "pappa", "father": "pappa", "sister": "syster", "brother": "bror", "family": "familj"}


static func _alias(f: Array) -> Array:
	var out: Array = []
	for w in f:
		var s: String = str(w)
		if s in ENGLISH_ALIAS:
			out.append(str(ENGLISH_ALIAS[s]))
		else:
			out.append(s)
	return out


## Sentences end at . ! ? and at a line break. A "?" stays on its sentence.
static func segments(text: String) -> Array:
	var out: Array = []
	var cur: String = ""
	for ch in text:
		# A dash joins two acts in one line ("Ja, lite—och var är din mamma?"): each act is its own clause (0.9.78)
		if ch == "." or ch == "!" or ch == "\n" or ch == "—" or ch == "–":
			if cur.strip_edges() != "":
				out.append(cur.strip_edges())
			cur = ""
		elif ch == "?":
			if cur.strip_edges() != "":
				out.append(cur.strip_edges() + "?")
			cur = ""
		else:
			cur += ch
	if cur.strip_edges() != "":
		out.append(cur.strip_edges())
	return out


## Sentences, cut once more where a new clause starts after "och", "men" or a
## comma ("Jag heter Ian och jag vill köpa en biljett" is two clauses, but "en
## kaffe och en bulle" is one).
static func clauses(text: String) -> Array:
	var out: Array = []
	for seg in segments(text):
		var toks: Array = []
		for t in str(seg).split(" ", false):
			toks.append(str(t))
		var cur: Array = []
		for i in range(len(toks)):
			var tok: String = toks[i]
			var w: String = _bare(tok)
			if len(cur) > 0 and i + 1 < len(toks) and (w == "och" or w == "men") and _bare(str(toks[i + 1])) in CLAUSE_START:
				out.append(_join(cur, " "))
				cur = []
				continue
			if len(cur) > 0 and str(cur[len(cur) - 1]).ends_with(",") and w in CLAUSE_START:
				out.append(_join(cur, " "))
				cur = []
			# "Ja järna när ska vi äta" (no comma): a short yes, then a question about when, where, what (0.9.79)
			elif len(cur) > 0 and len(cur) <= 2 and w in QUESTION_STARTS and _bare(str(cur[0])) in YES:
				out.append(_join(cur, " "))
				cur = []
			elif _proposal_at(toks, i, cur):
				out.append(_join(cur, " "))
				cur = []
			cur.append(tok)
		if len(cur) > 0:
			out.append(_join(cur, " "))
	return out


## "Jag heter Ian" or "Mitt namn är Ian" gives "Ian". Empty when the clause is
## not an introduction.
static func intro_name(seg: String) -> String:
	var raw: Array = []
	var clean: String = seg
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	for t in clean.split(" ", false):
		raw.append(str(t))
	var f: Array = []
	for t in raw:
		f.append(fold(str(t).to_lower()))
	var at: int = -1
	for i in range(len(f)):
		if str(f[i]) in ["heter", "hetter", "hette", "heder"] and i >= 1 and str(f[i - 1]) == "jag":
			at = i + 1
			break
		if str(f[i]) == "namn" and i >= 1 and str(f[i - 1]) == "mitt" and i + 1 < len(f) and str(f[i + 1]) == "ar":
			at = i + 2
			break
	if at < 0 or at >= len(raw):
		return ""
	var nm: String = raw[at]
	if len(nm) < 2 or str(f[at]) in SKIP_NAMES:
		return ""
	return _cap(nm)


## Notes the name you gave, without answering (used when your sentence was the
## answer to a lesson line).
static func note_name(text: String, st: Dictionary) -> void:
	for c in clauses(text):
		var nm: String = intro_name(str(c))
		if nm != "":
			st["you_name"] = nm


## True when one of the moves is business (see STRONG).
static func has_strong(moves: Array) -> bool:
	for m in moves:
		if str(m["k"]) in STRONG:
			return true
	return false


## True when the moves could be the answer to a question (yes, no, a feeling,
## a word the person does not know) and not side talk.
static func has_answerish(moves: Array) -> bool:
	for m in moves:
		if str(m["k"]) in ANSWERISH:
			return true
	return false


## True when the moves only keep contact: a greeting, your name, thanks.
static func is_phatic(moves: Array) -> bool:
	for m in moves:
		if not (str(m["k"]) in PHATIC):
			return false
	return len(moves) > 0


## True when every move in a clause is part of an answer: a yes, a no, a state, an ack or a phatic word. A question,
## a request or a word nothing is known about is not, so a line that asks something is never taken as one answer.
static func is_answer_only(moves: Array) -> bool:
	for m in moves:
		var k: String = str(m["k"])
		if not (k in ["yes", "no", "state", "ack"] or k in PHATIC):
			return false
	return true


## True when a part of a line asks something (round 20): it ends with a question mark, or it opens with a question word
## and the line does not end in a full stop or an exclamation mark ("Var finns mjölken"). The clauses have lost their
## marks by then, so the whole line is what says whether "Vad skönt!" is a remark. A statement with a strong word
## ("jobba") does not ask.
static func asks(part: String, line: String) -> bool:
	if part.strip_edges().ends_with("?"):
		return true
	var mark: String = line.strip_edges()
	if mark.ends_with("!") or mark.ends_with("."):
		return false
	var f: Array = words(part)
	return len(f) > 0 and str(f[0]) in QUESTION_STARTS


## Polite words that belong to any answer, folded as words() folds them. The same list as the checker's FILLERS.
const POLITE_WORDS: Array = ["hej", "tack", "ursakta", "okej", "ja", "jo", "sa", "och", "du", "hm", "va"]
## The words a talk line can open with before a second request (round 21): a yes, a no, a greeting.
const LEAD_WORDS: Array = ["ja", "nej", "hej", "okej", "jo", "hejsan", "hallo"]
## The kinds of move that, after a lead word, make the rest of the line a request or thanks the talk answers apart (round 21).
const SECOND_KINDS: Array = ["buy", "elsewhere", "lost", "thanks"]


## The words the replies are made of, folded as words() folds them (round 20). A reply with a * adds nothing: its
## words are not fixed.
static func reply_words(replies: Array) -> Array:
	var out: Array = []
	for r in replies:
		var s: String = str(r)
		if "*" in s:
			continue
		for w in words(s):
			if not (w in out):
				out.append(w)
	return out


## The words of a part of a line that are not polite words (round 20).
static func _content_words(clause: String) -> Array:
	var out: Array = []
	for w in words(clause):
		if not (w in POLITE_WORDS):
			out.append(w)
	return out


## True when a part of a grammar drill's line is fine (round 20): only polite words, the reply's own words, or a
## question the talk answers (asks). Any other part is a remark the drill does not ask for, so the whole line is judged
## as the answer, and one part that matches does not get the rest accepted. A statement with a strong word ("Jag förstår
## inte") is not a question, so it is not let through (round 20).
static func drill_part_ok(clause: String, reply: Array, line: String) -> bool:
	var content: Array = _content_words(clause)
	if len(content) == 0:
		return true
	for w in content:
		if not (w in reply):
			return asks(clause, line)
	return true


## The moves a part of a drill's line is given (round 20). None when the part is the reply's own words, or when the
## whole line is the answer; otherwise the moves it has. Taking the moves away keeps "kaffe" (a buy word) from making
## a word-order mistake into a request for coffee.
static func drill_moves(clause: String, moves: Array, reply: Array, whole: bool) -> Array:
	if whole:
		return []
	var content: Array = _content_words(clause)
	if len(content) > 0:
		var own: bool = true
		for w in content:
			if not (w in reply):
				own = false
		if own:
			return []
	return moves


## A talk line that opens with a yes, a no or a greeting, then asks for something else or says thanks ("Ja, en kanelbulle,
## tack.", "Hej, tack") (round 21). The opening word is the answer; the rest is side talk the NPC answers, so the request is
## not absorbed into the answer. The moves of the rest decide, not the commas: "Ja en kanelbulle tack" is cut the same way.
## [] when the line is not cut.
static func lead_split(text: String, st: Dictionary, ctx: Dictionary) -> Array:
	var toks: Array = []
	for t in text.strip_edges().split(" ", false):
		toks.append(str(t))
	if len(toks) < 2:
		return []
	var lead_tok: String = str(toks[0])
	if not (_bare(lead_tok) in LEAD_WORDS):
		return []
	var rest_toks: Array = []
	for i in range(1, len(toks)):
		rest_toks.append(str(toks[i]))
	var rest: String = _join(rest_toks, " ")
	for m in moves_of(rest, st, ctx):
		if str(m["k"]) in SECOND_KINDS:
			return [lead_tok.replace(",", ""), rest]
	return []


## True when every move is of one kind (round 21).
static func _only_kind(moves: Array, kind: String) -> bool:
	if len(moves) == 0:
		return false
	for m in moves:
		if str(m["k"]) != kind:
			return false
	return true


## True when a greeting is followed by an origin phrase: "från" and a place (round 21). "Från" is the only word that makes
## a greeting's leftover words a place; "Hej, välkommen" and "Hej, trevlig dag" stay greetings, and so does "Hej Maja".
static func _origin_after_greeting(f: Array) -> bool:
	return "fran" in f


## True when the moves hold an order that can be carried out here and now.
static func is_order(moves: Array, ctx: Dictionary) -> bool:
	if not bool(ctx.get("at_work", false)):
		return false
	for m in moves:
		if str(m["k"]) == "buy":
			return true
	return false


## Splits the person's line in a lesson (one line that answers the line the NPC just said), clause by clause.
## verdicts[i] is true when the answer checker accepts clause i on its own (0.9.78, 0.9.79).
## When some clause is accepted, that clause is the answer, and every other clause is talk for the NPC to answer
## (0.9.79). Nothing the person said is dropped: a question ("När ska vi äta?") is answered, not lost. When no clause is
## accepted, the line is judged as a whole, and business, a greeting or thanks is answered as talk.
## Returns "answer", "ok_clause", "answer_ok", "side" (the moves to answer as talk) and "heard" (true when any clause was
## understood, so a repair question is asked only when nothing was).
static func split_lesson_turn(clauses: Array, moves: Array, verdicts: Array) -> Dictionary:
	var side: Array = []
	var heard: bool = false
	for i in range(len(clauses)):
		var ms: Array = moves[i]
		for m in ms:
			if str(m["k"]) != "unknown":
				heard = true
	var ok_index: int = -1
	for i in range(len(clauses)):
		if bool(verdicts[i]):
			ok_index = i
			break
	if ok_index >= 0:
		var ok_text: String = str(clauses[ok_index])
		for i in range(len(clauses)):
			if i == ok_index:
				continue
			var rest: Array = moves[i]
			for m in rest:
				# A clause the checker accepts is part of the answer ("jag vill gärna" after "Ja,"): its unknown words are not a question (0.9.82)
				if bool(verdicts[i]) and str(m["k"]) == "unknown":
					continue
				side.append(m)
		return {"answer": ok_text, "ok_clause": ok_text, "answer_ok": true, "side": side, "heard": heard}
	var answer: Array = []
	for i in range(len(clauses)):
		var clause: String = str(clauses[i])
		var here: Array = moves[i]
		if has_strong(here) or is_phatic(here):
			for m in here:
				side.append(m)
		else:
			answer.append(clause)
	return {"answer": _join(answer, " "), "ok_clause": "", "answer_ok": false, "side": side, "heard": heard}


## An injured learner who asks whether they can still train ("Kan jag träna ändå?"): rest first, not the talk's view of sport (0.9.90).
## The pain may be named in this clause, or earlier in the talk (st "said" is "pain").
static func _injury_train(f: Array, st: Dictionary) -> bool:
	if not _any(f, ["trana", "tranar"]) or not _any(f, ["kan", "far", "ska"]):
		return false
	return _any(f, ["ont", "skada", "skadad", "vark", "smarta", "sjuk", "anda"]) or str(st.get("said", "")) == "pain"


## The moves in one clause. A move is a Dictionary with "k" (its kind) and what
## that kind needs. A clause nothing is known about gives one "unknown" move.
static func moves_of(seg: String, st: Dictionary, ctx: Dictionary) -> Array:
	var f: Array = _alias(words(seg))
	if len(f) == 0:
		return []
	# "Tack för kaffet!" is a thanks, not an order; a goodbye after it is still a goodbye (0.9.91)
	if _ph(f, "tack for") and not _any(f, ["vill", "ha", "kop", "far", "fa", "behover", "till", "hej", "hejdo", "ses", "da"]) and len(f) <= 5 and (len(find_products(f, ctx.get("all_products", []))) > 0 or _any(f, ["maten", "fikat"])):
		return [{"k": "thanks", "t": seg}]
# "Jag tycker inte om att träna" is said as a dislike (0.9.91)
	if _ph(f, "tycker inte om") and _any(f, ["trana", "gymmet", "gym"]):
		return [{"k": "statement", "sv": "Ingen fara, det är inte för alla!", "en": "No worries, it's not for everyone!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Får jag använda gymmet idag?" at the gym: a card is needed (0.9.91)
	if str(ctx.get("service", "")) == "gym" and _any(f, ["gymmet"]) and _any(f, ["far", "kan"]) and "?" in seg:
		return [{"k": "statement", "sv": "Du behöver ett gymkort för att träna här.", "en": "You need a gym card to train here.", "tag": "", "q_sv": "Vill du köpa ett?", "q_en": "Would you like to buy one?", "t": seg}]
# "Vad händer på gymmet?" at the gym: what goes on there (0.9.91)
	if str(ctx.get("service", "")) == "gym" and _any(f, ["gymmet"]) and "?" in seg and not _any(f, ["oppet", "oppnar", "lange", "tid", "stangt"]):
		return [{"k": "statement", "sv": "Här tränar många, och du kan börja när du vill!", "en": "Many people train here, and you can start whenever you like!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Har du något sött?" at the café: the cinnamon bun, priced (0.9.91)
	if bool(ctx.get("at_work", false)) and str(ctx.get("service", "")) == "cafe" and _any(f, ["sott", "sotsaker"]):
		for pr in ctx.get("products", []):
			if str(pr["id"]) == "kanelbulle":
				return [{"k": "price", "items": [{"p": pr, "qty": 1, "amb": false}], "t": seg}]
# "Vad heter kaffet?" at the counter: the name of a thing sold here (0.9.91)
	if _any(f, ["heter"]) and "?" in seg and len(find_products(f, ctx.get("all_products", []))) > 0:
		var named: Array = find_products(f, ctx.get("all_products", []))
		return [{"k": "statement", "sv": "Det heter " + str(named[0]["p"]["name"]).to_lower() + ".", "en": "It's called " + str(named[0]["p"]["name_en"]).to_lower() + ".", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad heter den?" asked of the talk about a pet it does not know the name of (0.9.91)
	if (_ph(f, "vad heter den") or _ph(f, "vad heter det")) and not _any(f, ["har", "staden", "stad", "byn", "stationen"]):
		return [{"k": "statement", "sv": "Det vet jag inte! Berätta, vad heter den?", "en": "I don't know! Tell me, what's its name?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag mår bra" said as a fact: glad to hear it (0.9.91)
	if _ph(f, "jag mar bra") and str(st["pending"].get("t", "")) != "how":
		return [{"k": "statement", "sv": "Vad bra att du mår bra!", "en": "Good that you're doing well!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Hur är det där?" about a place the talk has just heard of (0.9.91)
	if _ph(f, "hur ar det dar"):
		return [{"k": "statement", "sv": "Det är en fin stad, tycker jag!", "en": "It's a nice town, I think!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Jag tycker inte om kaffe" at the counter: they choose something else (0.9.91)
	if bool(ctx.get("at_work", false)) and _ph(f, "tycker inte om") and len(find_products(f, ctx.get("all_products", []))) > 0:
		return [{"k": "statement", "sv": "Okej, då får du välja något annat!", "en": "Okay, then choose something else!", "tag": "", "q_sv": "Vad vill du ha?", "q_en": "What would you like?", "t": seg}]
# "Är det här kaffet varmt?" at the counter: how the thing is, not an order (0.9.91)
	if bool(ctx.get("at_work", false)) and _any(f, ["varmt", "kallt"]) and "?" in seg and len(find_products(f, ctx.get("all_products", []))) > 0:
		return [{"k": "statement", "sv": "Ja, den är " + ("varm!" if _any(f, ["varmt"]) else "kall!"), "en": "Yes, it's " + ("hot!" if _any(f, ["varmt"]) else "cold!"), "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Var är biljettautomaten?" at the station: where the machine is (0.9.91)
	if bool(ctx.get("at_work", false)) and str(ctx.get("service", "")) == "ticket" and _any(f, ["biljettautomaten", "automaten", "automat"]) and _any(f, ["var"]):
		return [{"k": "statement", "sv": "Automaten står där borta, vid ingången.", "en": "The machine is over there, by the entrance.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Har du något bra tips för att träna?" at the gym: a tip (0.9.91)
	if _any(f, ["tips"]) and _any(f, ["trana", "tranar", "traning"]):
		return [{"k": "statement", "sv": "Börja lugnt och värm upp först!", "en": "Start slowly and warm up first!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Har du några tips för att lära mig svenska?": a tip for learning Swedish (round 28)
	if _any(f, ["tips"]) and _any(f, ["svenska", "lara"]):
		return [{"k": "statement", "sv": "Prata lite varje dag, även när det känns svårt. Det hjälper mest!", "en": "Talk a little every day, even when it feels hard. That helps the most!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# The gym: how long a card lasts, and what it includes (round 31). The card is offered again after the answer.
	if str(ctx.get("service", "")) == "gym":
		if _ph(f, "hur lange") and _any(f, ["medlem", "medlemskap", "gymkort", "kortet"]):
			return [{"k": "gym_info", "sv": "Man betalar för en vecka i taget.", "en": "You pay for one week at a time.", "t": seg}]
		if _ph(f, "vad ingar"):
			return [{"k": "gym_info", "sv": "Allt på gymmet ingår, med vikter och maskiner!", "en": "Everything at the gym is included, with weights and machines!", "t": seg}]
		if _any(f, ["pass", "traningspass", "traningspasset"]) and _any(f, ["kostar", "pris"]):
			return [{"k": "gym_info", "sv": "Man betalar för gymkortet, inte per pass!", "en": "You pay for the gym card, not per session!", "t": seg}]
		# "Kan jag få ett gymkort för en dag?": the card is for a week (round 33)
		if _ph(f, "for en dag") or _any(f, ["dagkort", "endags"]):
			return [{"k": "gym_info", "sv": "Man betalar för en vecka i taget, inte för en dag.", "en": "You pay for one week at a time, not for one day.", "t": seg}]
	# "Vad kostar SFI?": SFI is a free course, as the town sign says (round 34)
	if _any(f, ["sfi"]) and _any(f, ["kostar", "pris", "avgift", "gratis", "betala"]):
		return [{"k": "statement", "sv": "SFI är gratis! Man betalar inget för kursen.", "en": "SFI is free! You don't pay anything for the course.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Var står jag?": the learner stands in front of the NPC; "Var är jag?": the town (round 34)
	if _ph(f, "var star jag") and len(f) <= 4:
		return [{"k": "statement", "sv": "Du står precis framför mig!", "en": "You're standing right in front of me!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	if _ph(f, "var ar jag") and len(f) <= 3:
		return [{"k": "statement", "sv": "Du är i Solberga!", "en": "You are in Solberga!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Kan jag få pengar tillbaka?": a clerk does not know the refund rules, a colleague does (round 36). Not "Vad bra!"
	if _any(f, ["pengar"]) and _any(f, ["tillbaka"]) and "?" in seg:
		if bool(ctx.get("at_work", false)):
			return [{"k": "statement", "sv": "Pengar tillbaka får du fråga en kollega om, tyvärr.", "en": "You have to ask a colleague about refunds, sorry.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		return [{"k": "statement", "sv": "Det vet jag inte. Fråga personalen på stationen!", "en": "I don't know. Ask the staff at the station!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Varför är du trött?": a reason, not the mood again (round 36)
	if _any(f, ["varfor"]) and _any(f, ["trott"]) and "?" in seg:
		return [{"k": "statement", "sv": "Jag har gått mycket idag, och det tar på krafterna.", "en": "I've walked a lot today, and it wears me out.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Kan du lära mig ...?": the talk is no teacher (round 36). Swedish lessons have their own answer below
	if _ph(f, "kan du lara mig") and "?" in seg and not _any(f, ["svenska", "svenskan", "svenskt"]):
		return [{"k": "statement", "sv": "Det kan jag tyvärr inte, jag är ingen lärare.", "en": "I'm afraid I can't, I'm not a teacher.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Jag tycker om din tröja": a thank-you, not a question about why (round 36)
	if _any(f, ["tycker"]) and not _any(f, ["inte"]) and _any(f, ["troja", "trojan", "jacka", "jackan", "klanning", "klanningen", "skjorta", "skjortan", "byxor", "kjol", "kjolen", "klader", "skor", "mossa", "halsduk"]) and "?" not in seg:
		return [{"k": "statement", "sv": "Tack, så snällt!", "en": "Thank you, how kind!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Din frisyr är fin!": a thank-you and an offer of a cut, at the salon (round 34)
	if str(ctx.get("service", "")) == "salon" and _any(f, ["frisyr", "frisyren"]) and _any(f, ["fin", "fint", "snygg", "bra"]) and "?" not in seg:
		return [{"k": "statement", "sv": "Tack! Vill du ha en klippning idag?", "en": "Thank you! Would you like a haircut today?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vilken tid?" after "När passar det dig?": the NPC suggests a time (round 34)
	if str(st.get("pending", {}).get("t", "")) == "plan_when" and _any(f, ["vilken", "nar"]) and _any(f, ["tid", "klockan"]) and "?" in seg:
		return [{"k": "statement", "sv": "Vad sägs om klockan tolv?", "en": "How about twelve o'clock?", "tag": "", "q_sv": "Passar det dig?", "q_en": "Does that suit you?", "t": seg}]
	# "Och dusch?" at the gym: the changing room has one (round 35)
	if str(ctx.get("service", "")) == "gym" and _any(f, ["dusch", "duschen", "duscha"]):
		return [{"k": "statement", "sv": "Ja, det finns dusch i omklädningsrummet.", "en": "Yes, there is a shower in the changing room.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vem är din bästa vän?": the answer matches "Har du några vänner här?" (round 35)
	if _any(f, ["basta"]) and _any(f, ["van"]) and "?" in seg:
		return [{"k": "statement", "sv": "Jag har ingen bästa vän här än, tyvärr.", "en": "I don't have a best friend here yet, sorry.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad är bra att göra här?": the town's places, not the shop (round 35)
	if _ph(f, "vad ar bra att gora") or _ph(f, "vad kan man gora"):
		return [{"k": "statement", "sv": "Du kan besöka biblioteket, gymmet eller kaféet!", "en": "You can visit the library, the gym or the café!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Finns det ett bibliotek?": there is one in Solberga (round 35)
	if _any(f, ["finns"]) and _any(f, ["bibliotek", "biblioteket"]) and "?" in seg:
		return [{"k": "statement", "sv": "Ja, det finns ett bibliotek här i Solberga!", "en": "Yes, there is a library here in Solberga!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Var då?" after "När passar det dig?": the place to meet is the café (round 35)
	if str(st.get("pending", {}).get("t", "")) == "plan_when" and len(f) <= 2 and _any(f, ["var"]):
		return [{"k": "statement", "sv": "På kaféet!", "en": "At the café!", "tag": "", "q_sv": "Passar det dig?", "q_en": "Does that suit you?", "t": seg}]
	# "Ja, tack" to "Vill du ha en?" at the café: the learner names the bun to get it (round 35)
	if str(ctx.get("service", "")) == "cafe" and ((_any(f, ["ja", "garna"]) and (len(f) <= 3 or _any(f, ["kaka", "kanelbulle"]))) or _ph(f, "det blir bra")) \
			and "Vill du ha en" in str(st.get("last_question_sv", "")):
		return [{"k": "statement", "sv": "Säg kanelbulle, så får du en!", "en": "Say cinnamon bun, and you get one!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad kostar en kaka?": the café has cinnamon buns, not cakes (round 35)
	if str(ctx.get("service", "")) == "cafe" and _any(f, ["kaka", "kakor", "kakan"]) \
			and not _any(f, ["gott", "god", "goda", "bra", "fint", "fin", "fina", "harlig", "smakar", "mums", "ljuvlig", "jattegod", "jattegott", "ser"]):
		var kb: Array = find_products(["kanelbulle"], ctx.get("products", []))
		if _any(f, ["kostar", "pris"]) and len(kb) > 0:
			return [{"k": "statement", "sv": "Kakor har vi inte, men en kanelbulle kostar " + str(int(kb[0]["p"]["price"])) + " kronor.", "en": "We don't have cakes, but a cinnamon bun costs " + str(int(kb[0]["p"]["price"])) + " kronor.", "tag": "", "q_sv": "Vill du ha en?", "q_en": "Would you like one?", "t": seg}]
		return [{"k": "statement", "sv": "Kakor har vi inte, men vi har kanelbullar.", "en": "We don't have cakes, but we have cinnamon buns.", "tag": "", "q_sv": "Vill du ha en?", "q_en": "Would you like one?", "t": seg}]
	# The library: books in English are on the shelves, and a book is lent at the desk (round 31)
	if str(ctx.get("service", "")) == "library":
		if _any(f, ["engelska"]) and _any(f, ["bok", "bocker", "boken"]):
			return [{"k": "statement", "sv": "Titta i hyllorna, där står böckerna!", "en": "Look on the shelves, the books are there!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _ph(f, "hur lange") and _any(f, ["lana", "lanar", "lanetiden"]):
			return [{"k": "statement", "sv": "Det står vid disken, där får du veta.", "en": "It is written at the desk, you can find out there.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _any(f, ["manga"]) and _any(f, ["bocker", "bok"]) and "?" in seg:
			return [{"k": "statement", "sv": "Ja, vi har många böcker! Titta i hyllorna.", "en": "Yes, we have many books! Look on the shelves.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _any(f, ["bibliotekskort", "lanekort", "kort"]) and "?" in seg:
			return [{"k": "statement", "sv": "Det kan du få vid disken! Fråga där.", "en": "You can get one at the desk! Ask there.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _any(f, ["behover"]) and _any(f, ["for"]):
			return [{"k": "statement", "sv": "Det får du veta vid disken, där står det.", "en": "You find out at the desk, it's written there.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _ph(f, "kan jag lana"):
			return [{"k": "statement", "sv": "Ja, visst! Välj en bok och kom till disken.", "en": "Yes, of course! Choose a book and come to the desk.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		# "Vilken bok rekommenderar du?": the books are on the shelves, and the librarian does not pick one (round 33)
		if _any(f, ["rekommenderar", "tips"]) and _any(f, ["bok", "bocker", "boken"]):
			return [{"k": "statement", "sv": "Det är svårt att välja! Titta i hyllorna, där står böckerna.", "en": "It's hard to choose! Look on the shelves, the books are there.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Har du hört något nytt?": nothing new, and the question goes back (round 32)
	if _ph(f, "har du hort") and not _any(f, ["talas"]) and "?" in seg:
		return [{"k": "statement", "sv": "Nej, inget nytt just nu. Och du?", "en": "No, nothing new right now. And you?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad säger folk?": the town talks about the weather (round 32)
	if _ph(f, "vad sager folk"):
		return [{"k": "statement", "sv": "Folk pratar mest om vädret, som vanligt!", "en": "People mostly talk about the weather, as usual!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# A time said on its own ("Klockan fyra, tack.") is agreed when no plan is open (round 32)
	if _any(f, ["klockan"]) and _has_time(f) and len(f) <= 3 and "?" not in seg and not _plan_verb(f) and str(st.get("proposal", {}).get("act", "")) == "" \
			and str(st.get("pending", {}).get("t", "")) != "plan_when":
		return [{"k": "statement", "sv": "Okej, det passar bra!", "en": "Okay, that suits me!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# A lone "Varför?" answers the NPC's own "Varför då?" (round 30). After anything else the talk does not know why, and asks back (round 32)
	if len(f) == 1 and str(f[0]) == "varfor":
		if "Varför" in str(st.get("last_question_sv", "")):
			return [{"k": "statement", "sv": "För att jag tycker om det!", "en": "Because I like it!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		return [{"k": "statement", "sv": "Det vet jag inte. Varför tror du det?", "en": "I don't know. Why do you think so?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Jag hoppas att du sover bättre!": a thank-you for the wish (round 32)
	if _any(f, ["hoppas"]) and not _any(f, ["ses", "hej", "vi"]):
		return [{"k": "statement", "sv": "Tack, det hoppas jag också!", "en": "Thank you, I hope so too!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad hände?" on its own: the talk asks the person to tell it (round 32)
	if _ph(f, "vad hande") and len(f) <= 2:
		return [{"k": "statement", "sv": "Vill du berätta vad som hände?", "en": "Do you want to tell me what happened?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Jag har inte sovit bra": sympathy for a bad night, and gladness for a good one (round 32)
	if _any(f, ["sovit"]) and "?" not in seg:
		if _any(f, ["inte", "dalig", "daligt"]):
			return [{"k": "statement", "sv": "Åh nej, det var tråkigt! Vila lite idag.", "en": "Oh no, that's too bad! Rest a bit today.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _any(f, ["bra", "gott"]):
			return [{"k": "statement", "sv": "Vad bra! Det gläder mig.", "en": "How nice! I'm glad to hear it.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Måste jag stanna hemma?" and "Hur länge ska jag vila?": the advice is to rest (round 32)
	if _ph(f, "stanna hemma"):
		return [{"k": "statement", "sv": "Ja, stanna hemma och vila lite!", "en": "Yes, stay home and rest a little!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	if _any(f, ["vila"]):
		return [{"k": "statement", "sv": "Vila tills du mår bättre!", "en": "Rest until you feel better!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Jag jobbar imorgon, tyvärr": a pity, not a remark about the job (round 33)
	if _any(f, ["tyvarr"]) and _any(f, ["jobbar", "jobba"]) and "?" not in seg:
		return [{"k": "statement", "sv": "Jaha, det var synd!", "en": "Oh, that's a pity!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Men på söndag har jag tid!": a time that suits the person (round 33)
	if (_ph(f, "jag har tid") or _ph(f, "har jag tid")) and not _any(f, ["inte"]) and "?" not in seg:
		return [{"k": "statement", "sv": "Vad bra! Det passar mig också.", "en": "That's good! That suits me too.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Har du tid imorgon?": a yes, and the time is asked. At the salon a haircut is a booking too (round 36; before, it went to the chair, round 33)
	if _ph(f, "har du tid") and _any(f, ["imorgon", "idag", "ikvall"]) and (not _any(f, ["klippa", "klipp", "klippning"]) or str(ctx.get("service", "")) == "salon"):
		if str(ctx.get("service", "")) == "salon":
			return [{"k": "avail", "t": seg}]
		return [{"k": "statement", "sv": "Ja, det har jag!", "en": "Yes, I do!", "tag": "", "q_sv": "Vilken tid passar dig?", "q_en": "What time suits you?", "t": seg}]
	# "Jag har feber. Kan jag få medicin?": the pharmacy has the medicine (round 33)
	if _any(f, ["medicin", "tabletter"]) and "?" in seg:
		return [{"k": "statement", "sv": "Fråga på apoteket, de vet vad som hjälper.", "en": "Ask at the pharmacy, they know what helps.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Hur lång tid tar resan?": the times are on the board (round 32)
	if _ph(f, "hur lang tid") and _any(f, ["resan", "resa"]):
		return [{"k": "statement", "sv": "Det står på tavlan, där ser du tiderna.", "en": "It's on the board, where you can see the times.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Hur lär jag mig bäst?": a study tip (round 30)
	if _ph(f, "lar jag mig") and "?" in seg:
		return [{"k": "statement", "sv": "Prata och lyssna varje dag! Det hjälper mest.", "en": "Talk and listen every day! That helps the most.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad heter jag?": the name the learner told the talk (round 29). Without one, the talk asks
	if _ph(f, "vad heter jag") and "?" in seg:
		var my_name: String = str(st.get("you_name", ""))
		if my_name != "":
			return [{"k": "statement", "sv": "Du heter " + my_name + "!", "en": "Your name is " + my_name + "!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		return [{"k": "statement", "sv": "Det vet jag inte. Berätta!", "en": "I don't know. Tell me!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Hur länge har du jobbat här?": how long the person has worked here, not lived (round 29)
	if _ph(f, "hur lange har du") and _any(f, ["jobbat", "arbetat"]):
		return [{"k": "statement", "sv": "Jag har jobbat här i många år!", "en": "I have worked here for many years!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad betyder «ta det lugnt»?": an idiom the talk explains (round 29)
	if _any(f, ["betyder"]) and _any(f, ["lugnt"]) and _any(f, ["ta"]):
		return [{"k": "statement", "sv": "Det betyder att man inte ska stressa.", "en": "It means not to rush.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Hur var din helg?": a short answer about the weekend (round 28)
	if _ph(f, "hur var din helg") or _ph(f, "hur var helgen"):
		return [{"k": "statement", "sv": "Den var lugn och bra. Och din?", "en": "It was calm and good. And yours?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Kan du rekommendera ett bra ställe att äta?": a place to eat (round 28). "Vad rekommenderar du?" stays the shop's
	if (_any(f, ["rekommendera"]) and _any(f, ["stalle", "ata"]) or _any(f, ["restaurang"]) and _any(f, ["bast", "godast"])) and "?" in seg:
		return [{"k": "statement", "sv": "Prova konditoriet vid torget! De har goda bullar.", "en": "Try the pastry shop by the square! They have good buns.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad vill du ha till middag?": a meal answer, and the learner is asked back (round 28)
	if _ph(f, "vad vill du ha") and _any(f, ["middag", "lunch", "frukost", "kvallen"]):
		return [{"k": "statement", "sv": "Något varmt och gott, tror jag! Och du, vad vill du ha?", "en": "Something warm and tasty, I think! And you, what would you like?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad är ditt favoritställe i stan?" is answered with a place (0.9.91)
	if _any(f, ["favoritstalle", "favoritstallet", "favoritplats"]):
		return [{"k": "statement", "sv": "Jag tycker om parken, den är fin!", "en": "I like the park, it's lovely!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag tycker om att laga mat" is a hobby, and the talk asks what it cooks (0.9.91)
	if _any(f, ["laga"]) and _any(f, ["mat"]) and _any(f, ["tycker", "gillar"]):
		return [{"k": "statement", "sv": "Det låter gott! Vad lagar du helst?", "en": "That sounds good! What do you like to cook?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Har du rest?" asked of the talk: it has travelled (0.9.91)
	if _ph(f, "har du rest") or _ph(f, "har du resat"):
		return [{"k": "statement", "sv": "Jag har rest till Italien och Grekland!", "en": "I have travelled to Italy and Greece!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag har ingen bil" said as a fact: the bus and the bike work (0.9.91)
	if _ph(f, "jag har ingen bil"):
		return [{"k": "statement", "sv": "Det går bra! Man kan åka buss eller cykla.", "en": "That's fine! You can take the bus or cycle.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad är tack på svenska?" asks the meaning of a Swedish word (0.9.91)
	if "vad" in f and "ar" in f and "svenska" in f and not ("du" in f or "ni" in f):
		var sv_word: String = _raw_after(seg, ["ar"], ["pa", "svenska", "engelska", "det", "ordet"]).to_lower()
		if sv_word != "":
			return [{"k": "meaning", "word": sv_word, "t": seg}]
# "Vad lagar du?" asked of the talk: what it cooks (0.9.91)
	if _ph(f, "vad lagar du"):
		return [{"k": "statement", "sv": "Jag lagar mest pasta och soppa!", "en": "I mostly cook pasta and soup!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag är nervös för att prata svenska" is said to the talk: encouragement, not praise (0.9.91)
	if _any(f, ["nervos"]) and _any(f, ["svenska"]):
		return [{"k": "statement", "sv": "Ingen fara! Du gör det bra, och det blir lättare.", "en": "No worries! You're doing well, and it gets easier.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad kostar det?" after a purchase, with no product named: the total of what was bought in this talk (0.9.91)
	if _ph(f, "vad kostar det") and "?" in seg and int(st["bought"]) > 0 and len(find_products(f, ctx.get("all_products", []))) == 0:
		return [{"k": "total", "t": seg}]
# "Hur stavar man Lisa?" asks how a word is spelled: the letters, with dashes (0.9.91)
	if _ph(f, "stavar man") or _ph(f, "hur stavar"):
		var sp_at: int = _at(f, "man") if _ph(f, "stavar man") else _at(f, "stavar")
		var sp_word: String = _join(_rest(f, sp_at + 1, ["det", "ordet", "pa", "svenska"]), " ")
		if sp_word != "":
			return [{"k": "spell", "word": sp_word, "t": seg}]
# "Har du mjölk utan laktos?" at the counter: the shop has only the usual kind (0.9.91)
	if bool(ctx.get("at_work", false)) and _any(f, ["utan"]) and _any(f, ["har"]) and "?" in seg and len(find_products(f, ctx.get("all_products", []))) > 0:
		return [{"k": "statement", "sv": "Nej, tyvärr, den sorten har vi inte. Vi har den vanliga.", "en": "No, sorry, we don't have that kind. We have the usual one.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Har du något för huvudvärk?" asked at a shop: the pharmacy has the medicine (0.9.91)
	if _any(f, ["huvudvark", "feber", "snuva", "halsont", "magont"]) and _any(f, ["nagot", "har"]) and "?" in seg and not _any(f, ["jag"]):
		return [{"k": "statement", "sv": "Fråga på apoteket, de vet vad som hjälper.", "en": "Ask at the pharmacy, they know what helps.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag tycker inte om att vänta" is a dislike of waiting: it does not take long (0.9.91)
	if _ph(f, "tycker inte om") and _any(f, ["vanta"]):
		return [{"k": "statement", "sv": "Ingen fara, det tar inte lång tid!", "en": "No worries, it won't take long!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Hur länge tar det?" asks how long a wait is (0.9.91)
	if _ph(f, "hur lange tar det") and "?" in seg:
		return [{"k": "statement", "sv": "Det tar ungefär tio minuter.", "en": "It takes about ten minutes.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag har precis flyttat hit" said to the talk: a welcome to the town (0.9.91)
	if _any(f, ["flyttat"]) and _any(f, ["hit"]):
		return [{"k": "statement", "sv": "Välkommen till Solberga! Det är en fin liten stad.", "en": "Welcome to Solberga! It's a nice little town.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad ska du göra idag?" asked of the talk: it is working today (0.9.91)
	if _ph(f, "vad ska du gora idag") or _ph(f, "vad gor du idag"):
		if str(ctx.get("service", "")) == "":
			return [{"k": "statement", "sv": "Inte så mycket idag. Och du?", "en": "Not much today. And you?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		return [{"k": "statement", "sv": "Jag jobbar här idag.", "en": "I'm working here today.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad kostar det att träna?" at the gym: the weekly price of a card, and the offer (0.9.91)
	if str(ctx.get("service", "")) == "gym" and _any(f, ["kostar", "pris"]) and _any(f, ["trana", "gymmet", "medlem"]) and "?" in seg:
		return [{"k": "statement", "sv": "Ett gymkort kostar " + str(int(ctx.get("member_price", 150))) + " kronor i veckan.", "en": "A gym card costs " + str(int(ctx.get("member_price", 150))) + " kronor a week.", "tag": "", "q_sv": "Vill du köpa ett?", "q_en": "Would you like to buy one?", "t": seg}]
# "Jag tränar på måndagar" gives the day, so the talk does not ask how often (0.9.91)
	if _ph(f, "jag tranar") and not _any(f, ["inte", "aldrig"]) and _any(f, ["pa", "varje", "ofta", "ibland", "helgen", "mandag", "mandagar", "tisdag", "tisdagar", "onsdag", "onsdagar", "torsdag", "torsdagar", "fredag", "fredagar", "lordag", "lordagar", "sondag", "sondagar"]):
		return [{"k": "statement", "sv": "Vad bra att du tränar!", "en": "Good that you train!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Hur ofta kan jag träna?" at the gym: as often as you like, with a card (0.9.91)
	if str(ctx.get("service", "")) == "gym" and _ph(f, "hur ofta") and _any(f, ["jag"]) and _any(f, ["trana", "gymmet"]) and "?" in seg:
		return [{"k": "statement", "sv": "Så ofta du vill, men du behöver ett gymkort.", "en": "As often as you like, but you need a gym card.", "tag": "", "q_sv": "Vill du köpa ett?", "q_en": "Would you like to buy one?", "t": seg}]
# "Var promenerar du?" asks where the talk walks (0.9.91)
	if _any(f, ["promenerar"]) and _any(f, ["var"]) and "?" in seg:
		return [{"k": "statement", "sv": "Jag promenerar i parken, runt sjön.", "en": "I walk in the park, around the lake.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Jag är hungrig" said to the talk: it should eat (0.9.91)
	if _any(f, ["hungrig"]) and _any(f, ["jag"]) and not _any(f, ["kan", "vill", "far", "ha", "ta", "kop"]):
		return [{"k": "statement", "sv": "Då behöver du äta något! Det är bra att äta lite.", "en": "Then you need to eat something! It's good to eat a little.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Vad tycker du om Solberga?" asks the talk's opinion of the town (0.9.91)
	if _any(f, ["solberga"]) and _any(f, ["tycker", "gillar"]) and "?" in seg:
		return [{"k": "statement", "sv": "Jag tycker att Solberga är en fin liten stad!", "en": "I think Solberga is a nice little town!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Pluggar du svenska?" asks whether the talk studies Swedish: it studies psychology (0.9.91)
	if _ph(f, "pluggar du svenska"):
		if not _is_student(ctx):
			var jobs_v: Array = ctx.get("profile", {}).get("work", [])
			return [{"k": "statement", "sv": "Nej. " + str(jobs_v[0]), "en": "No. " + str(jobs_v[1]), "tag": "", "q_sv": "Och du, hur går det med svenskan?", "q_en": "And you, how is your Swedish going?", "t": seg}]
		return [{"k": "statement", "sv": "Nej, jag pluggar psykologi.", "en": "No, I study psychology.", "tag": "", "q_sv": "Och du, hur går det med svenskan?", "q_en": "And you, how is your Swedish going?", "t": seg}]
# "Jag har tappat bort min telefon" said to the talk: a sympathy (0.9.91)
	if _any(f, ["tappat"]) and _any(f, ["bort"]):
		return [{"k": "statement", "sv": "Åh nej, det var tråkigt! Leta ordentligt, så hittar du den.", "en": "Oh no, that's a shame! Look properly, and you'll find it.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
# "Och du, var är du från?" asks where the talk is from: that answer alone, not a reply to "how are you" (0.9.91)
	if _ph(f, "var ar du") and _any(f, ["fran", "ifran"]) and "?" in seg:
		return [{"k": "q_from"}]
# "Hur mycket blir det totalt?" at the counter: the total of what was bought (0.9.91)
	if bool(ctx.get("at_work", false)) and (_any(f, ["totalt", "tillsammans"]) or _ph(f, "hur mycket blir det") or _ph(f, "hur manga kronor blir det")) and len(find_products(f, ctx.get("all_products", []))) == 0:
		return [{"k": "total", "t": seg}]
	# "Jag har bara tio kronor" at the counter: a small sum buys little (0.9.91)
	if bool(ctx.get("at_work", false)) and _any(f, ["kronor"]) and _any(f, ["bara"]) and len(find_products(f, ctx.get("all_products", []))) == 0:
		return [{"k": "statement", "sv": "Då får du nog välja något billigt.", "en": "Then you'd better choose something cheap.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad är det billigaste?" at the counter: the cheapest thing sold (0.9.91)
	if bool(ctx.get("at_work", false)) and (_any(f, ["billigaste"]) or _ph(f, "finns det nagot billigt")) and "?" in seg:
		return [{"k": "cheapest", "t": seg}]
	# "Jag tränar varje dag" is said as a fact, and the talk asks how often (0.9.91)
	if _ph(f, "jag tranar") and not _any(f, ["inte", "aldrig"]):
		return [{"k": "statement", "sv": "Vad bra att du tränar!", "en": "Good that you train!", "tag": "", "q_sv": "Hur ofta tränar du?", "q_en": "How often do you train?", "t": seg}]
	# "Vad kostar en månad?" at the gym: the card is by the week (0.9.91)
	if str(ctx.get("service", "")) == "gym" and _any(f, ["manad", "manaden"]) and _any(f, ["kostar", "pris"]):
		return [{"k": "statement", "sv": "Vi har bara gymkort per vecka, " + str(int(ctx.get("member_price", 150))) + " kronor i veckan. Vill du köpa ett?", "en": "We only have gym cards by the week, " + str(int(ctx.get("member_price", 150))) + " kronor a week. Would you like to buy one?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Har ni glutenfri mat?" at the counter: the shop says what it sells, and gluten-free is not among it (0.9.91)
	if bool(ctx.get("at_work", false)) and _any(f, ["gluten", "glutenfri", "glutenfritt"]):
		return [{"k": "have", "items": []}]
	# "Är det bra för kroppen?" is answered yes (0.9.91)
	if _ph(f, "bra for kroppen"):
		return [{"k": "statement", "sv": "Ja, det är bra för kroppen!", "en": "Yes, it's good for the body!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad ska jag göra om jag har feber?": health advice, not the talk's job offer (round 28)
	if "?" in seg and _ph(f, "vad ska jag gora") and _any(f, ["feber", "ont", "sjuk", "hosta", "snuva"]):
		return [{"k": "statement", "sv": "Vila och drick mycket vatten. Om det blir värre, gå till sjukhuset!", "en": "Rest and drink lots of water. If it gets worse, go to the hospital!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# What the person's profile says (round 26): their job, their home place, an instrument they play, weather they complain about
	var jobs: Array = ctx.get("profile", {}).get("work", [])
	var from_line: Array = ctx.get("profile", {}).get("from", [])
	var play: Array = ctx.get("profile", {}).get("play", [])
	# "Jag glömde plånboken.": a shop answers a forgotten wallet (round 26)
	if _any(f, ["glomde", "glomt"]) and _any(f, ["planboken", "pengar", "kortet"]):
		return [{"k": "statement", "sv": "Oj då, det var tråkigt! Då kan du betala när du kommer tillbaka.", "en": "Oh no, that's a shame! Then you can pay when you come back.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Hur många gånger i veckan ska jag träna?": a trainer gives a number (round 26)
	if _any(f, ["trana", "tranar"]) and _any(f, ["ska", "borde"]) and (_ph(f, "hur manga ganger") or _ph(f, "hur ofta")):
		return [{"k": "statement", "sv": "Tre gånger i veckan är bra för de flesta. Börja lugnt!", "en": "Three times a week is good for most people. Start gently!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Är du lärare?": yes or no, from the person's own job line (round 26)
	if len(jobs) == 2 and _ph(f, "ar du larare") and "?" in seg:
		if "lärare" in str(jobs[0]):
			return [{"k": "statement", "sv": "Ja. " + str(jobs[0]), "en": "Yes. " + str(jobs[1]), "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		return [{"k": "statement", "sv": "Nej. " + str(jobs[0]), "en": "No. " + str(jobs[1]), "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Spelar du musik?" and "Kan du spela gitarr?": a musician says what they play, from the "work" line (round 33)
	if len(jobs) == 2 and _any(f, ["spelar", "spela"]) and "?" in seg and "spelar" in str(jobs[0]):
		return [{"k": "statement", "sv": str(jobs[0]), "en": str(jobs[1]), "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vilken låt gillar du?": the person's own like, from the profile (round 33)
	var like_line: Array = ctx.get("profile", {}).get("like", [])
	if len(like_line) == 2 and _any(f, ["lat", "last", "musik"]) and _any(f, ["vilken", "vilket"]):
		return [{"k": "statement", "sv": str(like_line[0]), "en": str(like_line[1]), "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad tycker du om Umeå?": the person's home place, from their profile ("Jag kommer från Umeå.") (round 26)
	if len(from_line) == 2 and "?" in seg and _any(f, ["tycker"]):
		var home: String = str(from_line[0]).replace("Jag kommer från ", "").replace(".", "")
		if home != "" and home in seg:
			return [{"k": "statement", "sv": "Jag tycker mycket om " + home + "! Det är ju min hemtrakt.", "en": "I like " + home + " a lot! It's my home area.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Spelar du gitarr?": a person who plays says so (the profile's "play" line) (round 26)
	if len(play) == 2 and _ph(f, "spelar du") and _any(f, ["gitarr", "piano", "fiol", "trummor", "instrument"]):
		return [{"k": "statement", "sv": str(play[0]), "en": str(play[1]), "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# A person who complains about the weather (the profile says so) agrees with a learner who complains (round 26)
	if len(jobs) == 2 and "klagar" in str(jobs[0]) and _any(f, ["hemskt", "daligt", "kallt", "regnar", "regn"]):
		return [{"k": "statement", "sv": "Ja, verkligen! Jag klagar alltid på vädret.", "en": "Yes, really! I always complain about the weather.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Har du sovit bra?" asked of the talk: it did sleep well (0.9.91)
	if _ph(f, "har du sovit"):
		return [{"k": "statement", "sv": "Ja, jag sov bra, tack!", "en": "Yes, I slept well, thanks!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad är din favoritmat?" is answered, and the learner is asked back (0.9.91)
	# "Vad är din favoritfärg?" and "Vad är ditt favoritbröd?" (round 28): each is one compound word, so it is matched whole
	if _any(f, ["favoritfarg", "favoritfargen"]):
		return [{"k": "statement", "sv": "Jag tycker om blått! Och du?", "en": "I like blue! And you?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	if _any(f, ["favoritbrod", "favoritbrodet"]):
		return [{"k": "statement", "sv": "Jag tycker om nybakat bröd! Och du?", "en": "I like freshly baked bread! And you?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	if _ph(f, "favoritmat") or _ph(f, "din favorit"):
		return [{"k": "statement", "sv": "Jag tycker om pannkakor! Och du?", "en": "I like pancakes! And you?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad studerar du?" asked of the talk: what it studies (0.9.91)
	if _ph(f, "vad studerar du") or _ph(f, "vad pluggar du") or _ph(f, "vad laser du") or _ph(f, "pluggar du"):
		var study: Array = ctx.get("profile", {}).get("study", [])
		if len(study) == 2:
			return [{"k": "statement", "sv": str(study[0]) + " Och du, vad pluggar du?", "en": str(study[1]) + " And you, what do you study?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if not _is_student(ctx):
			var jobs_s: Array = ctx.get("profile", {}).get("work", [])
			var nej_sv: String = ""
			var nej_en: String = ""
			if _ph(f, "pluggar du") and not _ph(f, "vad pluggar du"):
				nej_sv = "Nej. "
				nej_en = "No. "
			return [{"k": "statement", "sv": nej_sv + str(jobs_s[0]) + " Och du, vad pluggar du?", "en": nej_en + str(jobs_s[1]) + " And you, what do you study?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		return [{"k": "statement", "sv": "Jag pluggar psykologi. Och du, vad läser du?", "en": "I study psychology. And you, what do you study?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Jag mår dåligt" said as a fact: sympathy, and the talk asks what happened (0.9.91)
	if _ph(f, "jag mar daligt") or _ph(f, "jag mar dalig"):
		return [{"k": "statement", "sv": "Åh nej. Jag hoppas att det blir bättre snart.", "en": "Oh no. I hope it gets better soon.", "tag": "", "q_sv": "Vad har hänt?", "q_en": "What happened?", "qt": "happened", "t": seg}]
	# "Är kanelbullen god?" asks about the taste, not an order (0.9.91)
	if _any(f, ["god", "gott", "goda"]) and "?" in seg and len(find_products(f, ctx.get("all_products", []))) > 0:
		return [{"k": "statement", "sv": "Ja, den är jättegod!", "en": "Yes, it's really good!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "När stänger affären?" and "När öppnar caféet?": the signs say when (world.json: shop open 8-22, café open 7-18)
	if _any(f, ["oppnar", "stanger", "oppet", "oppettider"]) and not (bool(ctx.get("at_work", false)) and str(ctx.get("service", "")) in ["cafe", "food"]):
		if _any(f, ["affar", "affaren", "butik", "butiken", "livs", "mataffar", "mataffaren"]):
			return [{"k": "statement", "sv": "Mataffären har öppet från åtta på morgonen till tio på kvällen.", "en": "The grocery store is open from eight in the morning to ten in the evening.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
		if _any(f, ["cafe", "cafet", "cafeet", "kafe", "kafet", "kafeet", "konditoriet", "fiket"]):
			return [{"k": "statement", "sv": "Konditoriet har öppet från sju på morgonen till sex på kvällen.", "en": "The pastry shop is open from seven in the morning to six in the evening.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad ska jag göra?" after a pain: rest, and see a doctor if it does not get better (0.9.91)
	if _any(f, ["gora"]) and _any(f, ["vad"]) and str(st.get("said", "")) == "pain":
		return [{"k": "statement", "sv": "Vila lite och drick varmt. Om det inte blir bättre, gå till läkaren.", "en": "Rest a little and drink something warm. If it does not get better, see a doctor.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad ska jag undvika?" after a pain: no running and no heavy lifting until it is better
	if _any(f, ["undvika", "undvik"]) and _any(f, ["vad"]) and str(st.get("said", "")) == "pain":
		return [{"k": "statement", "sv": "Undvik att springa och att lyfta tungt tills det känns bättre.", "en": "Avoid running and lifting heavy things until it feels better.", "tag": "pain", "q_sv": "", "q_en": "", "t": seg}]
	# "Vad ska jag ta?" after a pain: the pharmacy knows what helps (0.9.91)
	if _any(f, ["ta"]) and _any(f, ["vad"]) and str(st.get("said", "")) == "pain":
		return [{"k": "statement", "sv": "Fråga på apoteket, de vet vad som hjälper.", "en": "Ask at the pharmacy, they know what helps.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Det är allt" is the end of the talk, said with or after a purchase (0.9.91)
	if _any(f, ["allt"]) and _any(f, ["ar"]) and _any(f, ["det"]) and not _any(f, ["nej", "var"]) and len(f) <= 6:
		return [{"k": "done", "t": seg}]
	# "Jag tränar inte" is a no, not "what you like" (0.9.91)
	if _ph(f, "jag tranar") and _any(f, ["inte", "aldrig"]):
		return [{"k": "statement", "sv": "Ingen fara! Det är bra att vila också.", "en": "No worries! Resting is good too.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Vilket lag?" is asked of the talk: it names a team and asks back (0.9.91)
	if _any(f, ["vilket"]) and _any(f, ["lag"]) and len(f) <= 3:
		return [{"k": "statement", "sv": "Jag gillar Djurgården! Och du, vilket lag tycker du om?", "en": "I like Djurgården! And you, which team do you like?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Ska jag gå hem?" with a question of feeling bad: yes, go home and rest (0.9.91)
	if _any(f, ["ga"]) and _any(f, ["hem"]) and _any(f, ["ska", "far", "kan"]) and "?" in seg:
		return [{"k": "statement", "sv": "Om du mår dåligt, ja, gå hem och vila!", "en": "If you feel bad, yes, go home and rest!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Solberga är ju här": the town is where the learner already is (0.9.91)
	if _any(f, ["solberga"]) and _any(f, ["biljett", "tag", "resa"]):
		return [{"k": "statement", "sv": "Solberga är ju här, du behöver ingen biljett dit!", "en": "Solberga is here, you don't need a ticket there!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Hur är Sverige?" (0.9.91)
	if _any(f, ["sverige"]) and _any(f, ["hur", "vad", "tycker"]):
		return [{"k": "statement", "sv": "Sverige är ett fint land! Hur är det i ditt hemland?", "en": "Sweden is a lovely country! How is it in your home country?", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Är det här konditoriet?" at the counter: yes, it is (0.9.91)
	if _any(f, ["konditoriet", "cafeet"]) and "?" in seg and bool(ctx.get("at_work", false)):
		return [{"k": "statement", "sv": "Ja, här är konditoriet!", "en": "Yes, this is the pastry shop!", "tag": "", "q_sv": "Vad vill du ha?", "q_en": "What would you like?", "t": seg}]
	# "Och yoghurten?" asks the price of an item, not an order (0.9.91)
	if len(f) >= 2 and str(f[0]) == "och" and "?" in seg and not _any(f, WANT_WORDS) and not _any(f, BUY_VERBS) and bool(ctx.get("at_work", false)):
		var priced: Array = find_products(f, ctx.get("all_products", []))
		if len(priced) > 0:
			return [{"k": "price", "items": priced, "t": seg}]
	# "Kan jag betala senare?" at the counter: you pay when you buy (0.9.91)
	if _any(f, ["betala"]) and _any(f, ["senare"]) and bool(ctx.get("at_work", false)) and len(ctx.get("products", [])) > 0:
		return [{"k": "statement", "sv": "Tyvärr, man betalar när man handlar här.", "en": "Sorry, you pay when you buy something here.", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Kan du cykla?" asks what the talk can do, which it does not know: not an opinion on the topic (0.9.91)
	if len(f) == 3 and f[0] == "kan" and f[1] == "du" and _has_topic(f):
		return [{"k": "statement", "sv": "Hmm, det vet jag inte säkert.", "en": "Hmm, I'm not sure about that.", "tag": "", "q_sv": "Och du?", "q_en": "And you?", "t": seg}]
	# "Kan jag låna din cykel?": the talk does not lend its things, and sends the learner to the bike shop (0.9.91)
	if _any(f, ["lana", "lanar"]) and _any(f, ["kan", "far"]) and "cykel" in f:
		return [{"k": "statement", "sv": "Tyvärr, jag lånar inte ut min cykel. Fråga i cykelbutiken!", "en": "Sorry, I don't lend out my bike. Ask at the bicycle shop!", "tag": "", "q_sv": "", "q_en": "", "t": seg}]
	# "Kan jag träna ändå?" after an injury: rest first (0.9.90)
	if _injury_train(f, st):
		return [{"k": "statement", "sv": "Vänta tills det blir bättre, sen tränar du försiktigt!", "en": "Wait until it gets better, then train carefully!", "tag": "pain", "q_sv": "", "q_en": "", "t": seg}]
	var out: Array = _detect(seg, f, st, ctx)
	if len(out) > 0:
		# A greeting followed by an origin phrase ("Hej från Arizona") keeps the phrase as unknown, so the talk says it did
		# not catch it rather than dropping it (round 21)
		if _only_kind(out, "greet") and _origin_after_greeting(f):
			out.append({"k": "unknown", "t": seg})
		return _with_text(out, seg)
	# Nothing matched: was one word a slip of the tongue or a typo?
	var guess: Dictionary = _fuzzy(f, ctx)
	if len(guess) > 0:
		var f2: Array = []
		for i in range(len(f)):
			f2.append(str(guess["to"]) if i == int(guess["at"]) else str(f[i]))
		var again: Array = _detect(_join(f2, " "), f2, st, ctx)
		if len(again) > 0:
			if int(guess["d"]) <= 1:
				return _with_text(again, seg)
			return _with_text([{"k": "maybe", "word": str(guess["shown"]), "moves": again}], seg)
	var away: Array = _unstocked_only(f, ctx)
	if len(away) > 0 and not _any(f, ["bara"]) and str(st.get("pending", {}).get("t", "")) not in ["confirm", "choose"]:
		return _with_text(away, seg)
	return [{"k": "unknown", "t": seg}]


## Every move remembers the words it came from, as written (0.9.49).
static func _with_text(out: Array, seg: String) -> Array:
	for m in out:
		var mv: Dictionary = m
		if not ("t" in mv):
			mv["t"] = seg
	return out


static func _detect(seg: String, f: Array, st: Dictionary, ctx: Dictionary) -> Array:
	var out: Array = []
	var is_q: bool = seg.strip_edges().ends_with("?")
	var n: int = len(f)
	var first: String = f[0]
	var pend: Dictionary = st["pending"]
	var pend_t: String = str(pend.get("t", ""))

	# --- general facts about Sweden (0.9.85): "Vad är Sveriges huvudstad?" got a repair about the word "huvudstad"
	if is_q:
		var fact: String = ""
		if "huvudstad" in f:
			fact = "capital"
		elif "storsta" in f and "sjo" in f:
			fact = "lake"
		elif "storsta" in f and "stad" in f:
			fact = "city"
		elif "hogsta" in f and "berg" in f:
			fact = "mountain"
		if fact != "":
			out.append({"k": "q_fact", "w": fact})
			return out

	# --- goodbyes
	if _ph(f, "hej da") or "hejda" in f or "adjo" in f or (_any(f, ["hej"]) and _any(f, ["tack"]) and len(f) <= 2) or (len(f) == 1 and str(f[0]) == "ses") or (_any(f, ["tack"]) and _ph(f, "da gar jag") and len(f) <= 4) or _goodbye_vi_ses(f, st) or _ph(f, "ha det bra") or _ph(f, "ha det sa bra") or (_ph(f, "ha det") and len(f) <= 3) \
			or _ph(f, "ha en bra dag") or _ph(f, "ha en fin dag") or _ph(f, "ha en trevlig dag") or _ph(f, "god natt") or _ph(f, "vi hors") or _ph(f, "pa aterseende") or "bye" in f:
		out.append({"k": "bye"})
		return out
	if _ph(f, "maste ga") or _ph(f, "ska ga nu") or _ph(f, "maste dra") or _ph(f, "maste sticka") or _ph(f, "det var allt") \
			or _ph(f, "tack for hjalpen") or _ph(f, "tack for idag") or _ph(f, "tack for pratet"):
		out.append({"k": "leaving"})
		return out

	# --- repair
	if _ph(f, "vad sa du") or _ph(f, "va sa du") or _ph(f, "en gang till") or _ph(f, "saga det igen") or _ph(f, "sag det igen") \
			or "upprepa" in f or _ph(f, "hur sa") or _ph(f, "saga det en gang") or _ph(f, "kan du repetera") \
			or (is_q and n == 1 and first in ["forlat", "ursakta", "va", "vad", "vadda"]):
		out.append({"k": "repeat", "again": _ph(f, "saga det igen") or _ph(f, "sag det igen") or "upprepa" in f or _ph(f, "en gang till") or _ph(f, "kan du repetera") or _ph(f, "saga det en gang")})
		return out
	if "langsammare" in f or "langsamt" in f or "sakta" in f or "saktare" in f or _ph(f, "inte sa fort") or _ph(f, "for fort") \
			or _ph(f, "for snabbt") or _ph(f, "lite langsammare"):
		out.append({"k": "slower"})
		return out
	if _ph(f, "forstar inte") or _ph(f, "fattar inte") or _ph(f, "forstod inte") or _ph(f, "forstar ej") or _ph(f, "hanger inte med") \
			or _ph(f, "forstar ingenting") or _ph(f, "inte forstar"):
		out.append({"k": "lost"})
		return out
	var bet: int = _at(f, "betyder")
	if bet >= 0 and bet + 1 < n:
		out.append({"k": "meaning", "word": _raw_after(seg, ["betyder"], ["det", "ordet", "pa", "svenska", "engelska"]).to_lower()})
		return out
	# "Vad heter den här staden?" asks the town's name, not the word for "staden" (0.9.71)
	if _any(f, ["staden", "stad"]) and _any(f, ["heter", "namn"]):
		out.append({"k": "town_name"})
		return out
	if _ph(f, "hur sager man") or (_ph(f, "vad heter") and not _any(f, ["din", "ditt", "dina", "ert", "era", "hans", "hennes"])):
		var hs: int = _at(f, "man") if _ph(f, "hur sager man") else _at(f, "heter")
		var asked_word: String = _join(_rest(words(seg), hs + 1, ["pa", "svenska", "engelska", "det", "du"]), " ")
		if asked_word != "" and not _ph(f, "vad heter du"):
			if "engelska" in f:
				out.append({"k": "meaning", "word": asked_word})
			else:
				out.append({"k": "how_say", "word": asked_word})
			return out
	# "Vad är mjölk på engelska?" asks for the English word: the same answer as "Vad betyder mjölk?" (0.9.73)
	if "vad" in f and "ar" in f and "engelska" in f and not ("du" in f or "ni" in f):
		var en_word: String = _raw_after(seg, ["ar"], ["pa", "engelska", "det", "ordet", "svenska"]).to_lower()
		if en_word.begins_with("en "):
			en_word = en_word.substr(3)
		elif en_word.begins_with("ett "):
			en_word = en_word.substr(4)
		if en_word != "":
			out.append({"k": "meaning", "word": en_word})
			return out
	if ("engelska" in f and ("du" in f or "ni" in f or "prata" in f or "talar" in f or "saga" in f or "sag" in f)) or "english" in f:
		out.append({"k": "english"})
		return out

	# --- things the person tells you (0.9.49): answered with their own words, before the topic words are read
	# A health answer is a statement even when the NPC has just asked how you are (round 34)
	if (pend_t != "how" or _ph(f, "jag har ont") or _ph(f, "jag har feber") or _ph(f, "jag har snuva")) and not is_q and not _any(f, HELLO):
		var sm: Dictionary = _statement(seg, f)
		if len(sm) > 0:
			out.append(sm)
			return out

	# --- greeting, introduction
	if first in HELLO or (first == "god" and n >= 2 and str(f[1]) in DAYPARTS) or (first == "goddag"):
		var part: String = ""
		if first == "god" and str(f[1]) in ["morgon", "kvall"]:
			part = str(f[1])
		# "Hej, är det mycket folk här?" is a greeting and a question: the question is not taken into the greeting (0.9.92)
		var greet_only: bool = "?" not in seg or n <= 2
		if greet_only:
			out.append({"k": "greet", "part": part})
		else:
			out.append({"k": "greet", "part": part, "t": "Hej"})
			for c in clauses(seg):
				if str(c) != "" and "?" in str(c):
					out.append({"k": "unknown", "t": str(c)})
	var nm: String = intro_name(seg)
	if nm != "":
		out.append({"k": "intro", "name": nm})

	# --- how are you, and "and you?"
	if _ph(f, "hur mar du") or _ph(f, "hur ar det") or _ph(f, "hur ar laget") or _ph(f, "hur har du det") or _ph(f, "hur star det till") \
			or (_ph(f, "allt bra") and (is_q or pend_t != "how")) or _ph(f, "hur gar det") or (("laget" in f) and n <= 2) or _ph(f, "mar du bra") or _ph(f, "om du mar") \
			or (_ph(f, "vad hander") and n <= 3):       # "Vad händer?" is how things are, asked in passing
		out.append({"k": "how_q"})
	elif ((_ph(f, "och du") or _ph(f, "du da") or _ph(f, "och sjalv") or _ph(f, "du sjalv")) and n <= 3) or (n == 1 and first == "sjalv") \
			or (n >= 2 and str(f[n - 2]) == "och" and str(f[n - 1]) == "du"):
		out.append({"k": "recip", "t": seg})

	# --- questions about the person
	if _ph(f, "vad heter du") or _ph(f, "vem ar du") or _ph(f, "ditt namn"):
		out.append({"k": "q_name"})
	if _ph(f, "var bor du") or _ph(f, "bor du har") or _ph(f, "bor du i") or _ph(f, "vart bor du"):
		out.append({"k": "q_live"})
	if (_ph(f, "pa fritiden") or _ph(f, "i helgen") or _ph(f, "pa helgen") or (_ph(f, "vad gor du") and _any(f, ["sondag", "lordag", "fredag"]))) and ("du" in f) and not ("jag" in f):
		out.append({"k": "q_free"})
	elif _ph(f, "vad jobbar du") or _ph(f, "var jobbar du") or _ph(f, "vad gor du") or _ph(f, "jobbar du har") or _ph(f, "ditt jobb") or _ph(f, "vad arbetar du") \
			or _ph(f, "vad ar ditt yrke"):
		out.append({"k": "q_work"})
	if (_ph(f, "vad gillar du") or _ph(f, "vad tycker du om") or _ph(f, "vad alskar du")) and n <= 6 and not _has_topic(f) and not ("vadret" in f or "vader" in f) \
			and not _has_kind(out, "q_like"):
		out.append({"k": "q_like"})
	# "ifrån" folds to "ifran" (0.9.38): "Kommer du ifrån?" was missed before, so the talk did not answer it
	if _ph(f, "var kommer du") or "varifran" in f or _ph(f, "kommer du fran") or _ph(f, "vart kommer du") \
			or (_ph(f, "kommer du") and "ifran" in f):
		out.append({"k": "q_from"})
	# "Var är du från?" asks where the talk is from, as "Var kommer du ifrån?" does (0.9.91)
	if _ph(f, "var ar du") and _any(f, ["fran", "ifran"]):
		out.append({"k": "q_from"})
	if _ph(f, "hur gammal ar du") or _ph(f, "hur gammal du"):
		out.append({"k": "q_age"})
	# --- the NPC's own state (0.9.85): "Är du trött?" got a repair about "trött"; "Varför är du här?" got a repair
	if is_q and (_ph(f, "ar du") or _ph(f, "mar du")):
		for w in f:
			if str(w) in STATE_REPLY:
				out.append({"k": "q_state", "w": str(w)})
				return out
	# "Vad har du på dig idag?": what the person is wearing (round 27)
	if is_q and _ph(f, "pa dig"):
		out.append({"k": "q_clothes"})
		return out
	if is_q and _ph(f, "varfor ar du"):
		out.append({"k": "q_why"})
		return out
	# --- the NPC's own pets and family (0.9.85). "Vad heter din hund?" and "Har du en katt?" got the topic line about dogs,
	# or the shop's stock list. A question about an own pet or relative is answered here, and the other checks are skipped.
	if is_q and (_ph(f, "vad heter din") or _ph(f, "vad heter ditt") or _ph(f, "har du") or _ph(f, "ar du gift")):
		for w in f:
			if str(w) in KIN_REPLY:
				out.append({"k": "q_kin", "w": str(w)})
				return out
	if _ph(f, "har du familj") or _ph(f, "har du barn") or _ph(f, "ar du gift") or _ph(f, "har du syskon"):
		out.append({"k": "q_family"})
	if _ph(f, "hur lange har du") and ("du" in f):
		out.append({"k": "q_long"})

	# --- the time, trains, the way
	if _ph(f, "vad ar klockan") or _ph(f, "hur mycket ar klockan") or _ph(f, "vad ar klockan nu") or _ph(f, "hur sent ar det") or _ph(f, "hur sent ar klockan") or (_any(f, ["klockan"]) and _any(f, ["vet", "vad"])):
		out.append({"k": "time"})
	if _ph(f, "vilken dag ar det") or _ph(f, "vad for dag ar det") or _ph(f, "vilket datum ar det") or _ph(f, "vad ar datum"):
		out.append({"k": "day", "tomorrow": _any(f, ["imorgon"])})
	# "Hur länge är gymmet öppet?" and "När öppnar ni?": the hours are not told here (0.9.72)
	if (_any(f, ["oppet", "oppna", "stanger"]) and _any(f, ["lange", "nar", "tider", "sent", "nu", "ar"])) or _ph(f, "nar oppnar") or _ph(f, "nar stanger") \
			or (_any(f, ["tider"]) and _any(f, ["har"]) and not _any(f, ["tag", "buss", "bussen"])) \
			or (_any(f, ["kvallen", "kvall"]) and _any(f, ["kan"]) and not _any(f, ["vi", "traffas", "ses", "ska"])):
		out.append({"k": "hours", "evening": _any(f, ["kvallen", "kvall"])})
	# Discounts ("Kan jag få rabatt?") are asked of the staff; a train that is late ("Är tåget försenat?") is on the station board (0.9.84)
	# Lockers, machines and gym clothes are for the staff too (0.9.84)
	if _any(f, ["rabatt", "biljettpriset", "las", "skapet", "maskin", "benen", "traningsklader", "pappmugg", "fonstret", "handduk"]) or _ph(f, "visa mig"):
		out.append({"k": "ask_staff"})
	# "Kan jag få pengar tillbaka?" is asked of the staff, not answered as a question the talk does not know (0.9.91)
	if is_q and "tillbaka" in f and "pengar" in f:
		out.append({"k": "ask_staff"})
	if is_q and ("taget" in f or str(ctx.get("service", "")) == "ticket") and ("forsenat" in f or "installt" in f) and not ("tillbaka" in f):
		out.append({"k": "train_late"})
	# "Hur länge måste jag vänta?" is a different question from "Är tåget försenat?": its own answer, so a repeat is not the same line (0.9.84)
	if is_q and ("taget" in f or str(ctx.get("service", "")) == "ticket") and "vanta" in f and not ("tillbaka" in f):
		out.append({"k": "train_wait"})
	var rides: bool = "tag" in f or "taget" in f or "buss" in f or "bussen" in f or "farjan" in f
	# "Går den här bussen till centrum?" is asked where the times are: the station board (0.9.72)
	var bus_q: bool = is_q and rides and (("till" in f and _any(f, ["gar", "kor"])) or _any(f, ["stannar", "hallplatsen"]))
	var unsold_place: String = _unsold_town(f, ctx)
	if unsold_place != "":
		out.append({"k": "not_sold_town", "place": unsold_place, "items": find_products(["uppsala"], ctx.get("products", []))})
	elif _any(f, ["perrong", "perrongen", "perrongerna"]) and _asks_where(f) and str(ctx.get("service", "")) != "ticket":
		out.append({"k": "platform"})
	elif (rides and (_ph(f, "nar gar") or _ph(f, "nar kommer") or _ph(f, "vilken tid") or _ph(f, "nar avgar") or _ph(f, "vart gar") or _ph(f, "vad tid"))) \
			or _ph(f, "vilket spar") or _ph(f, "vilket tag") or _ph(f, "vilken tag") or _ph(f, "nasta tag") or bus_q or _any(f, ["perrong", "perrongen", "perrongerna"]):
		out.append({"k": "train", "track": _ph(f, "vilket spar")})
	elif _looks_for(f) or _ph(f, "hur langt") or _ph(f, "ar det langt"):
		var place: Dictionary = _place(f)
		if len(place) > 0:
			out.append({"k": "directions", "place": place, "far": _ph(f, "hur langt")})
		elif _ph(f, "hur langt") or _ph(f, "ar det langt"):
			out.append({"k": "directions", "place": {}, "far": true})

	# "Kan jag få ett kvitto?", "Kan jag prova den?" and "Var är kassan?" at the till and in the clothes shop (0.9.71)
	if _any(f, ["kvitto", "kvittot", "kvitton"]):
		out.append({"k": "receipt"})
	if "prova" in f and str(ctx.get("service", "")) == "clothes":
		out.append({"k": "try_on"})
	if _any(f, ["kassa", "kassan", "kassorna"]) and str(ctx.get("service", "")) in ["food", "cafe"]:
		out.append({"k": "till", "ask": "var" in f})

	# "Finns det något gratis?" (0.9.72)
	if "gratis" in f and is_q:
		out.append({"k": "free"})
	# "Kan jag byta?" in the clothes shop (0.9.72)
	if "byta" in f and str(ctx.get("service", "")) == "clothes":
		out.append({"k": "exchange"})
	# "Den är för stor." in the clothes shop: the shelves have no other sizes (0.9.72)
	if str(ctx.get("service", "")) == "clothes" and (_ph(f, "for stor") or _ph(f, "for liten") or _ph(f, "for lang") or _ph(f, "for kort")):
		out.append({"k": "size_no"})
	# --- shopping, work, the gym card
	# Plans: "Ska vi fika?", "När ska vi äta?", "på fredag" (0.9.79). A plan is never a shop order.
	var plan_moves: Array = _plan_moves(seg, f, st, ctx)
	for pm in plan_moves:
		out.append(pm)
	for vm in _visit_moves(seg, f, ctx, plan_moves):
		# A visit that gives its own time takes it: the plan's "då ses vi på fredag" for the same time is not said again (0.9.82)
		if str(vm["k"]) == "visit" and str(vm.get("phrase", "")) != "":
			out = _without_kind(out, "when_at")
		out.append(vm)
	var gym_talk: bool = "medlemskap" in f or "gymkort" in f or "gymkortet" in f or "medlem" in f or "medlemskort" in f or "medlemskortet" in f or "traningskort" in f \
			or (str(ctx.get("service", "")) == "gym" and "kort" in f and not ("betala" in f)) \
			or (str(ctx.get("service", "")) == "gym" and _any(f, ["trana", "tranar"]) and _any(f, ["vill", "borja", "kan", "far"]) and not _any(f, ["ont", "skada", "skadad", "vark", "smarta", "sjuk", "anda"]) and str(st.get("said", "")) != "pain")
	var shop_moves: Array = []
	# At the salon, "låt oss börja" (let's start) means the haircut (0.9.51)
	var hair_talk: bool = "klippa" in f or "klippning" in f or "klipper" in f or "frisyr" in f or "frisyren" in f or (str(ctx.get("service", "")) == "salon" and "haret" in f) or _ph(f, "klipp mig") \
			or (str(ctx.get("service", "")) == "salon" and "borja" in f)
	var todo_talk: bool = _ph(f, "vad ska jag gora") or _ph(f, "vad kan jag gora") or _ph(f, "vad gor jag")
	if gym_talk:
		var gym_intro: String = ""
		if _any(f, ["trana", "tranar"]):
			gym_intro = "vill" if _any(f, ["vill", "borja"]) else ("kan" if _any(f, ["kan", "far"]) else "")
		out.append({"k": "member", "intro": gym_intro})
	elif str(ctx.get("service", "")) == "salon" and _any(f, ["farga", "fargar", "fargning"]):
		out.append({"k": "statement", "sv": "Vi klipper håret här, men vi färgar inte.", "en": "We cut hair here, but we don't dye it.", "tag": "", "q_sv": "", "q_en": "", "t": seg})
	elif (hair_talk or _ph(f, "hur mycket")) and _any(f, ["kostar", "pris"]) and str(ctx.get("service", "")) == "salon":
		out.append({"k": "haircut_price"})
	elif hair_talk:
		out.append({"k": "haircut"})
	elif todo_talk:
		out.append({"k": "todo"})
	elif not (_has_kind(out, "train") or _has_kind(out, "not_sold_town") or _has_kind(out, "visit") or len(plan_moves) > 0):
		shop_moves = _shop_moves(f, st, ctx)
	for m in shop_moves:
		out.append(m)
	if len(shop_moves) == 0 and not gym_talk and not hair_talk and not todo_talk and len(plan_moves) == 0 and not _has_kind(out, "visit"):
		var worky: bool = _any(f, WORK_WORDS)
		var mine: bool = _ph(f, "jag jobbar") or _ph(f, "jag arbetar") or _ph(f, "jobbar inte") or _ph(f, "mitt jobb")
		# "Jag cyklar till jobbet varje morgon." tells the talk about the learner's own day, not a job to ask for (0.9.89)
		if len(f) >= 3 and str(f[0]) == "jag" and not _any(f, ["vill", "kan", "har", "finns", "behover", "soker", "ska", "far"]):
			mine = true
		var yours: bool = ("du" in f or "ditt" in f) and not (_ph(f, "har du") or _ph(f, "behover du") or _ph(f, "kan du ge") or _ph(f, "hos dig"))
		if worky and not mine and not yours and not _has_kind(out, "q_work"):
			out.append({"k": "work"})
		elif _ph(f, "kan jag hjalpa") or _ph(f, "behover ni hjalp") or _ph(f, "behover du hjalp"):
			out.append({"k": "work"})
		elif ("hjalp" in f or "hjalpa" in f or "hjalper" in f) and not ("tack" in f and "for" in f):
			# "Hjälp mig, tack." is a request; "Tack för hjälp" is thanks (0.9.73: "tack" alone no longer hides a request)
			out.append({"k": "help"})
		if "swish" in f:
			out.append({"k": "swish"})
		elif "betala" in f or (n <= 3 and ("kort" in f or "kontant" in f)) or _ph(f, "med kort"):
			out.append({"k": "pay", "m": _pay_method(f)})

	# --- the weather
	if "vadret" in f or "vader" in f or "regnar" in f or "regn" in f or _ph(f, "solen skiner") or (("kallt" in f or "varmt" in f) and n <= 5):
		out.append({"k": "weather"})

	# --- things you tell about yourself
	if len(out) == 0 or (len(out) == 1 and str(out[0]["k"]) == "greet"):
		var me: Dictionary = _about_me(seg, f, pend_t, str(pend.get("id", "")))
		if len(me) > 0:
			out.append(me)

	# "Jag tittar bara", "Jag förstår" and "Jag vill lära mig svenska" (0.9.71)
	if _ph(f, "jag tittar bara") or _ph(f, "bara tittar") or _ph(f, "jag bara tittar"):
		out.append({"k": "browse"})
	if _ph(f, "jag forstar") and not ("inte" in f) and n <= 3:
		out.append({"k": "understood"})
	if _any(f, ["svenska", "svenskan"]) and _any(f, ["lara", "lar"]) and not is_q and not _ph(f, "lar mig"):
		out.append({"k": "learn_wish"})
	if _any(f, ["dyrt", "dyr", "dyra", "billigt", "billig", "billiga"]):
		out.append({"k": "price_opinion", "cheap": _any(f, ["billigt", "billig", "billiga"]), "neg": "inte" in f, "q": is_q})
	if str(ctx.get("service", "")) == "cafe" and _any(f, ["sitta", "sitter", "satta"]) and _any(f, ["kan", "far"]):
		out.append({"k": "sit"})
	if _ph(f, "ses vi"):
		out.append({"k": "see_again"})

	# --- a question about someone's family: "Var är dina mamma?" (0.9.78). Nothing in the data says where anyone's
	# family is, so the talk does not answer with a stock line about family. It answers in character (q_relative).
	if len(out) == 0 and _relative_of(f) != "" and _asks_where(f):
		out.append({"k": "q_relative", "who": _relative_of(f)})

	# --- opinions and topics
	if len(out) == 0:
		if _any(f, OPINION_VERBS) and ("du" in f) and not ("jag" in f):
			var t: Dictionary = _topic(f)
			out.append({"k": "opinion_q", "topic": t})
		else:
			var t2: Dictionary = _topic(f)
			# A lone "Mamma?" is not a topic to talk about: it is unclear, and the talk asks what is meant (0.9.78)
			if len(t2) > 0 and not _any(f, YES) and not _any(f, NO) and not _family_alone(f) \
					and _topic_claim(is_q, f, pend_t):
				out.append({"k": "topic", "topic": t2})

	# --- thanks, sorry, kind words
	if len(out) == 0:
		if "detsamma" in f or _ph(f, "du med") or _ph(f, "du ocksa") or _ph(f, "tack sjalv"):
			out.append({"k": "same"})
		elif ("tack" in f or "tackar" in f) and _only(f, ["tack", "tackar", "sa", "mycket", "tusen", "snalla", "for", "det", "ska", "du", "ha",
				"hemskt", "jattemycket", "hjalpen", "snallt", "vad", "oj"]):
			out.append({"k": "thanks"})
		# "Tack, det var bra." is thanks too (0.9.71)
		elif "tack" in f and _ph(f, "det var") and _only(f, ["tack", "det", "var", "bra", "gott", "fint", "trevligt", "roligt", "kul", "verkligen", "allt", "sa", "mycket", "for", "ska", "du", "ha"]):
			out.append({"k": "thanks"})
		elif _only(f, ["forlat", "ursakta", "mig", "sorry", "oj"]):
			out.append({"k": "sorry"})
		elif "trevligt" in f and ("traffas" in f or "traffa" in f or "motas" in f):
			out.append({"k": "meet"})
		elif _ph(f, "du ar snall") or _ph(f, "du ar trevlig") or _ph(f, "du ar rolig") or _ph(f, "vad snallt") or _ph(f, "du ar bra") \
				or _ph(f, "vad gott") or "jattegott" in f or _ph(f, "det var gott") or _ph(f, "vad fint"):
			out.append({"k": "nice"})

	# --- yes, no, a feeling, a small word
	var light: bool = true
	for m in out:
		if not (str(m["k"]) in ["greet", "recip"]):
			light = false
	if light and (len(out) == 0 or n > 1):
		var feel: String = _feeling(f)
		var yes: bool = first in YES or _ph(f, "det vill jag") or _ph(f, "det gor jag") or _ph(f, "ja tack")
		var no: bool = first in NO or _ph(f, "inte nu") or _ph(f, "har inte tid") or _ph(f, "det ar bra sa") or _ph(f, "det racker") or _ph(f, "ingenting") \
				or _ph(f, "inget mer") or _ph(f, "inget annat") or _ph(f, "det behovs inte")
		if _has_kind(out, "plan_no"):
			no = false
		if no:
			out.append({"k": "no", "t": seg})
		elif pend_t == "how" and feel != "":
			out.append({"k": "state", "v": feel})
		elif yes and _only(f, YES + ["tack", "det", "vill", "jag", "gor", "garna", "snalla", "okej", "ok", "bra", "da", "sa"]):
			out.append({"k": "yes", "t": seg})
		elif feel != "" and (_ph(f, "jag mar") or _ph(f, "det ar") or _ph(f, "allt ar") or _ph(f, "jag ar") or _ph(f, "mar")):
			out.append({"k": "state", "v": feel})
		elif len(out) == 0 and _only(f, ACK + YES + ["tack", "det", "var", "ar", "vad", "sa", "ju", "da", "later", "lat", "jag", "hor"]):
			out.append({"k": "ack", "t": seg})
		elif len(out) == 0 and yes:
			out.append({"k": "yes", "t": seg})
	return out


## The shopping moves in a clause: an order, a price, the list, where a thing is.
## A shop's own words for a whole kind of goods ("kläder", "mat"), or for a kind it does not sell ("klänning").
## The words come from life.json (shop_words) through ctx["shop_words"]. {} when none of them is in the words.
static func _shop_word(f: Array, sw: Dictionary) -> Dictionary:
	if len(sw) == 0:
		return {}
	for w in sw.get("category", []):
		if _key_at(f, fold(str(w))) >= 0:
			return {"k": "category", "word": str(w)}
	for w in sw.get("absent", []):
		if _key_at(f, fold(str(w))) >= 0:
			return {"k": "absent", "word": str(w)}
	return {}


## The shop names what it has in that kind, in one sentence, and asks which one (0.9.56).
static func _shop_category(ctx: Dictionary, r: Dictionary, st: Dictionary) -> void:
	r["business"] = true
	if not bool(ctx.get("at_work", false)):
		_come_in(ctx, r)
		return
	var sw: Dictionary = ctx.get("shop_words", {})
	st["listed"] = 1
	_ask(r, 6, str(sw.get("category_sv", "")) + " Vilken vill du ha?",
		str(sw.get("category_en", "")) + " Which one would you like?", {"t": "what"})


## The shop does not sell that kind of goods. It says so, then names what it does have (0.9.56).
## Once the range has been named, it is not read out again (0.9.67): the next "no" is short.
static func _shop_absent(ctx: Dictionary, r: Dictionary, st: Dictionary) -> void:
	r["business"] = true
	if not bool(ctx.get("at_work", false)):
		_come_in(ctx, r)
		return
	if int(st.get("listed", 0)) == 1:
		_ask(r, 6, "Det har vi tyvärr inte här. Vilken vill du ha?",
			"Sorry, we don't have that here. Which one would you like?", {"t": "what"})
		return
	var sw: Dictionary = ctx.get("shop_words", {})
	st["listed"] = 1
	_ask(r, 6, "Det har vi tyvärr inte här. " + str(sw.get("category_sv", "")) + " Vilken vill du ha?",
		"Sorry, we don't have that here. " + str(sw.get("category_en", "")) + " Which one would you like?", {"t": "what"})


## The town the person wants a ticket to, when the counter does not sell tickets there ("" otherwise) (0.9.68).
static func _unsold_town(f: Array, ctx: Dictionary) -> String:
	if str(ctx.get("service", "")) != "ticket" or not ("till" in f):
		return ""
	for w in f:
		if str(w) in TOWN_NAMES:
			return str(TOWN_NAMES[str(w)])
	return ""

## "Åka till Uppsala" or "tur och retur": a ticket is offered, not sold, unless the person asked to buy (0.9.68).
static func _counter_offer(f: Array) -> bool:
	if "retur" in f:
		return true
	var trip: bool = _any(f, ["aka", "akte", "reser", "resa"]) or _ph(f, "hur kommer jag") or _ph(f, "hur tar jag") \
			or _ph(f, "hur tar man") or _ph(f, "hur kommer man")
	return trip and not _any(f, ["biljett", "biljetten", "enkel", "enkelbiljett"])

## A remark about the price ("dyra", "dyrt", "billig") with no word that asks for something is a remark, not an order (0.9.84)
static func _price_remark(f: Array) -> bool:
	return _any(f, ["dyrt", "dyr", "dyra", "billigt", "billig", "billiga"]) and not _any(f, WANT_WORDS)


static func _shop_moves(f: Array, st: Dictionary, ctx: Dictionary) -> Array:
	var out: Array = []
	var n: int = len(f)
	# "Jag hade tänkt köpa en kaffe" and "jag ändrade mig när jag såg priset": the person is still deciding, so nothing is bought (0.9.84)
	if (("tankt" in f and not ("pa" in f)) or _any(f, ["funderar", "funderade"]) or (_any(f, ["andrade"]) and "mig" in f)) and not _any(f, ["tack", "tackar", "pengarna", "tillbaka", "aterbetala", "retur"]):
		out.append({"k": "undecided"})
		return out
	var here: Array = ctx.get("products", [])
	var hits: Array = find_products(f, here)
	var asks_price: bool = _any(f, PRICE_WORDS) or _ph(f, "hur mycket")
	var asks_where: bool = (("var" in f or "vart" in f) and ("finns" in f or "ar" in f or "ligger" in f or "hittar" in f or "star" in f or "har" in f)) \
			or _ph(f, "letar efter") or _ph(f, "hittar inte")
	var asks_have: bool = (_ph(f, "har ni") or _ph(f, "har du") or _ph(f, "finns det") or _ph(f, "saljer ni") or _ph(f, "saljer du") or _ph(f, "att ni har") or _ph(f, "stammer det")) \
			and not _any(f, ["lange", "bott", "bor", "gammal", "gratis", "tider"])
	var opinion: bool = _any(f, OPINION_VERBS) and ("du" in f) and not ("jag" in f)
	# "Kaffet är gott!" is a remark about the product, not an order (0.9.71)
	if len(hits) > 0 and (_at(f, "ar") > 0 or ("har" in f and not asks_have)) and _any(f, ["gott", "god", "goda", "bra", "fint", "fin", "fina"]) and not _any(f, WANT_WORDS):
		out.append({"k": "compliment"})
		return out
	# "Vilka färger har ni?" and "Vad finns för fika?" ask what there is, not for one item (0.9.72)
	var asks_range: bool = len(here) > 0 and ((_any(f, ["farg", "farger"]) and _any(f, ["vilka", "vilken", "har", "finns"]) and _any(f, ["ni", "det"])) \
			or _ph(f, "vad finns for"))
	if asks_range and not asks_price and not _any(f, WANT_WORDS):
		out.append({"k": "menu"})
		return out
	# "Kan jag få en påse?" in a shop that gives out bags (0.9.72)
	if len(hits) == 0 and _any(f, ["pase", "pasen", "pasar"]) and str(ctx.get("service", "")) in ["food", "cafe"]:
		out.append({"k": "bag"})
		return out
	# "Kan jag få mjölk i kaffet?": the coffee, offered with milk (0.9.72)
	if len(hits) > 0 and "mjolk" in f and "i" in f and _any(f, ["kan", "far"]) and str(ctx.get("service", "")) == "cafe":
		out.append({"k": "milk", "items": hits})
		return out
	if len(hits) > 0 and not opinion and _past_purchase(f):
		out.append({"k": "understood"})
	elif len(hits) > 0 and not opinion:
		if asks_price:
			out.append({"k": "price", "items": hits})
		elif asks_where:
			out.append({"k": "where", "items": hits})
		elif asks_have and not (_any(f, WANT_WORDS) and "jag" in f):
			out.append({"k": "have", "items": hits})
		elif _ph(f, "jag gillar") or _ph(f, "jag alskar") or _ph(f, "jag tycker om"):
			pass
		elif str(ctx.get("service", "")) == "ticket" and _counter_offer(f):
			out.append({"k": "ticket_offer", "items": hits, "retur": "retur" in f})
		elif _price_remark(f):
			pass  # "Det är lite märkligt att bullarna är så dyra" is a remark about the price, answered by price_opinion (0.9.84)
		else:
			out.append({"k": "buy", "items": hits})
			_order_parts(f, ctx, out)
		return out
	if opinion:
		return out
	# Nothing sold here was named. Is it sold somewhere else?
	var other: Array = find_products(f, ctx.get("all_products", []))
	if len(other) > 0 and (asks_price or asks_have or asks_where or _any(f, BUY_VERBS) or (_any(f, WANT_WORDS) and ("jag" in f or "tack" in f)) \
			or ("tack" in f and n <= 4)):
		for m in _missing_moves(other):
			out.append(m)
		return out
	# "Var kan jag köpa blommor?": something this shop does not sell, asked where to buy it (round 28)
	if _ph(f, "var kan jag kopa") and len(find_products(f, ctx.get("all_products", []))) == 0:
		out.append({"k": "where_else"})
		return out
	var word_hit: Dictionary = _shop_word(f, ctx.get("shop_words", {}))
	if len(word_hit) > 0:
		out.append(word_hit)
		return out
	if asks_price and (("det" in f) or ("den" in f) or ("de" in f) or ("dom" in f) or n <= 3):
		out.append({"k": "price", "items": []})
		return out
	# "Vad är gott?" and "Vad rekommenderar du?" at the counter name one thing the shop has (round 30)
	if _ph(f, "vad rekommenderar") and bool(ctx.get("at_work", false)) and len(ctx.get("products", [])) > 0:
		out.append({"k": "recommend"})
		return out
	if "meny" in f or "menyn" in f or _ph(f, "dagens ratt") or _ph(f, "vad har ni") or _ph(f, "vad finns") or _ph(f, "vad saljer") or _ph(f, "vad kan jag kopa") \
			or _ph(f, "vad rekommenderar") or (_ph(f, "vad har du") and not _ph(f, "pa dig")) or _ph(f, "vad kan jag fa") or _ph(f, "vad finns det") or _ph(f, "vad ar gott") or _ph(f, "vad ar bra") or _ph(f, "vad ar godast") or _ph(f, "vad ar bast") or _ph(f, "vad ska jag kopa"):
		out.append({"k": "menu"})
		return out
	if _ph(f, "nagot att ata") or _ph(f, "nagot att dricka") or _ph(f, "nat att ata") or _ph(f, "nat att dricka"):
		out.append({"k": "buy_what"})
		return out
	# "Har ni något för det?" at the pharmacy: "det" is the pain, so the painkillers are offered (0.9.69)
	if asks_have and "det" in f and str(ctx.get("service", "")) == "pharmacy":
		var pain_hits: Array = []
		for pr in ctx.get("products", []):
			if str(pr["id"]) == "varktabletter":
				pain_hits.append({"p": pr, "qty": 1, "amb": false})
		if len(pain_hits) > 0:
			out.append({"k": "have", "items": pain_hits})
			return out
	# "Jag vill ha en kaka" at the counter: nothing here sells it, so the shop says what it has (0.9.91)
	if len(hits) == 0 and bool(ctx.get("at_work", false)) and str(ctx.get("service", "")) in ["cafe", "food"] and ((_any(f, ["vill", "far"]) and _any(f, ["ha", "fa"])) or _any(f, ["tar"])) and len(f) >= 3 and str(f[len(f) - 2]) in ["en", "ett"]:
		out.append({"k": "have", "items": []})
		return out
	if asks_have and n >= 3 and not ("familj" in f or "barn" in f or "syskon" in f or "tid" in f) and not _any(f, WORK_WORDS) and not _any(f, ["varit", "bott", "bor", "gjort", "sett", "hort", "haft", "vart"]):
		out.append({"k": "have", "items": []})
		return out
	# "Jag tar två kilo" after a product sold by the kilo was asked about: that many kilos of it (0.9.69)
	if "kilo" in f and _any(f, WANT_WORDS) and len(hits) == 0:
		for pr in ctx.get("products", []):
			if str(pr["id"]) == str(st["last_product"]) and "kilo" in str(pr.get("pl", "")):
				out.append({"k": "buy", "items": [{"p": pr, "qty": _qty(f, _at(f, "kilo")), "amb": false}]})
				return out
	# "Jag tar två, tack." right after a price: that many of the priced product (0.9.91)
	if _any(f, ["tar", "ta", "vill"]) and "jag" in f and len(hits) == 0 and str(st["last_product"]) != "":
		var nq: int = 0
		for w in f:
			if str(w) in NUM and int(NUM[str(w)]) >= 2:
				nq = int(NUM[str(w)])
		if nq > 0:
			for pr in ctx.get("products", []):
				if str(pr["id"]) == str(st["last_product"]):
					out.append({"k": "buy", "items": [{"p": pr, "qty": nq, "amb": false}]})
					return out
	# "Okej, då tar jag en." right after a price: one of the product that was priced (0.9.70)
	if _any(f, ["tar", "ta"]) and "jag" in f and _any(f, ["en", "ett", "den", "det"]) and not ("inte" in f) and len(hits) == 0 and str(st["last_product"]) != "":
		for pr in ctx.get("products", []):
			if str(pr["id"]) == str(st["last_product"]):
				out.append({"k": "buy", "items": [{"p": pr, "qty": 1, "amb": false}]})
				return out
	if _any(f, BUY_VERBS) or _ph(f, "jag vill ha nagot") or _ph(f, "skulle vilja ha nagot"):
		out.append({"k": "buy_what"})
		return out
	return out


## The products named in the words: [{"p": product, "qty": n}]. A shared word
## ("biljett" for two kinds of ticket) gives every match, marked "amb": true.
static func find_products(f: Array, products: Array) -> Array:
	var found: Array = []      # [product, [keys that matched], position]
	for pr in products:
		var p: Dictionary = pr
		var matched: Array = []
		var pos: int = -1
		for key in p.get("words", []):
			var at: int = _key_at(f, fold(str(key)))
			if at >= 0:
				matched.append(fold(str(key)))
				if pos < 0 or at < pos:
					pos = at
		if len(matched) > 0:
			found.append([p, matched, pos])
	if len(found) == 0:
		return []
	var specific: Array = []
	for i in range(len(found)):
		var own: bool = false
		for key in found[i][1]:
			var shared: bool = false
			for j in range(len(found)):
				if j != i and key in found[j][1]:
					shared = true
			if not shared:
				own = true
		if own:
			specific.append(found[i])
	var out: Array = []
	if len(specific) > 0:
		for s in specific:
			out.append({"p": s[0], "qty": _qty(f, int(s[2])), "amb": false})
		return out
	for s in found:
		out.append({"p": s[0], "qty": 1, "amb": len(found) > 1})
	return out


## Where a product word is in the words. A single word also matches with a
## common ending on it ("biljetten", "bullarna", "jeansen").
static func _key_at(f: Array, key: String) -> int:
	if " " in key:
		return _ph_at(f, key)
	for i in range(len(f)):
		var w: String = f[i]
		if w == key:
			return i
		if len(key) >= 3 and len(w) > len(key) and w.begins_with(key) and w.substr(len(key)) in ENDINGS:
			return i
	return -1


## The number said just before a product ("två kaffe"), at most six.
static func _qty(f: Array, pos: int) -> int:
	for back in [1, 2]:
		var i: int = pos - int(back)
		if i >= 0 and str(f[i]) in NUM:
			return int(NUM[str(f[i])])
	return 1


## A word that is one or two letters away from a word the person knows.
static func _fuzzy(f: Array, ctx: Dictionary) -> Dictionary:
	var vocab: Array = ["biljett", "jobba", "betala", "meny", "kostar", "hjalp", "langsammare", "gymkort", "kopa", "heter", "station"]
	var shown: Dictionary = {}
	var sw: Dictionary = ctx.get("shop_words", {})
	for key in sw.get("category", []) + sw.get("absent", []):
		var kf: String = fold(str(key))
		if not (" " in kf) and len(kf) >= 4:
			vocab.append(kf)
			shown[kf] = str(key)
	for pr in ctx.get("products", []):
		for key in pr.get("words", []):
			var k: String = fold(str(key))
			if not (" " in k) and len(k) >= 4:
				vocab.append(k)
				shown[k] = str(key)
	var best: Dictionary = {}
	for i in range(len(f)):
		var w: String = f[i]
		if len(w) < 4 or w in PERSON_ADJ:
			continue
		for v in vocab:
			var word: String = v
			var limit: int = 2 if len(word) >= 7 else 1
			if abs(len(word) - len(w)) > limit:
				continue
			var d: int = _lev(w, word)
			if d > 0 and d <= limit and (len(best) == 0 or d < int(best["d"])):
				best = {"at": i, "to": word, "d": d, "shown": str(shown.get(word, word))}
	return best


## Something you tell about yourself. `pend_t` and `q` say what you were asked.
static func _about_me(seg: String, f: Array, pend_t: String, q: String) -> Dictionary:
	var n: int = len(f)
	var fr: int = _at(f, "fran")
	if fr < 0:
		fr = _at(f, "ifran")
	var en_from: int = _at(f, "from")
	if en_from >= 1 and en_from <= 2 and en_from + 1 < n and (str(f[0]) == "i" or str(f[0]) == "im"):
		return {"k": "me_from", "place": _cap(_raw_after(seg, ["from"], []))}
	if (_ph(f, "jag kommer fran") or _ph(f, "jag ar fran") or _ph(f, "kommer fran") or (fr == 0 and n >= 2)) and fr + 1 < n:
		return {"k": "me_from", "place": _cap(_raw_after(seg, ["fran", "ifran"], ["borjan"]))}
	if _ph(f, "jag bor") or (f[0] == "bor" and n >= 2):
		return {"k": "me_live", "t": _raw_after(seg, ["bor"], [])}
	if _ph(f, "jag ar ny") or _ph(f, "ar ny har") or _ph(f, "nyinflyttad"):
		return {"k": "me_new"}
	if _ph(f, "lar mig svenska") or _ph(f, "pluggar svenska") or _ph(f, "laser svenska") or _ph(f, "min svenska") \
			or _ph(f, "pratar inte sa") or _ph(f, "talar inte sa") or _ph(f, "pratar lite svenska") or _ph(f, "kan lite svenska"):
		return {"k": "me_learn"}
	if _ph(f, "jag ar hungrig") or _ph(f, "ar hungrig") or f == ["hungrig"]:
		return {"k": "me_hungry"}
	if _ph(f, "jag ar torstig") or _ph(f, "ar torstig"):
		return {"k": "me_thirsty"}
	if _ph(f, "jag ar trott") or _ph(f, "ar sa trott") or _ph(f, "ar jattetrott"):
		return {"k": "me_tired"}
	if _ph(f, "jag jobbar") or _ph(f, "jag arbetar") or _ph(f, "jag pluggar") or _ph(f, "jag studerar") or _ph(f, "jag ar student") \
			or _ph(f, "jag ar larare") or _ph(f, "jobbar inte") or _ph(f, "arbetslos") or _ph(f, "jag ar pensionar") or _ph(f, "soker jobb"):
		var kind: String = "work"
		if "pluggar" in f or "studerar" in f or "student" in f:
			kind = "study"
		if _ph(f, "jobbar inte") or "arbetslos" in f or _ph(f, "soker jobb") or _ph(f, "inget jobb"):
			kind = "none"
		return {"k": "me_job", "v": kind}
	if _ph(f, "jag gillar") or _ph(f, "jag alskar") or _ph(f, "jag tycker om") or _ph(f, "jag spelar") or _ph(f, "jag laser") \
			or _ph(f, "jag tranar") or _ph(f, "jag lyssnar") or (_ph(f, "jag tittar") and not ("bara" in f)):
		# 0.9.48: "jag älskar dig" (I love you) is flagged, so it does not get a "what you like" reply
		return {"k": "me_like", "topic": _topic(f), "love": _any(f, ["dig", "dej"]) and "alskar" in f}
	if ("ar" in f and "gammal" in f and "jag" in f) or (_ph(f, "jag ar") and n >= 4 and str(f[n - 1]) == "ar"):
		return {"k": "me_age"}
	if pend_t == "q" and q == "r_name" and n == 1 and not (str(f[0]) in YES) and not (str(f[0]) in NO) and not (str(f[0]) in ACK) \
			and not (str(f[0]) in HELLO) and not (str(f[0]) in SKIP_NAMES) and not (str(f[0]) in NOT_NAMES):
		return {"k": "intro", "name": _cap(_raw_after("x " + seg, ["x"], []))}
	return {}


static func _feeling(f: Array) -> String:
	if _ph(f, "inte sa bra") or _ph(f, "inte bra") or _ph(f, "sa dar") or _ph(f, "inget vidare") or _ph(f, "mar daligt") or _ph(f, "mar dalig"):
		return "neg" if not _ph(f, "sa dar") else "mid"
	if _any(f, NEG_WORDS):
		return "neg"
	if _any(f, POS_WORDS):
		return "pos"
	if _any(f, MID_WORDS):
		return "mid"
	return ""


## What a talk can propose, folded: the words for it and the activity they mean (0.9.79). "Fika" and "kaffe" are one
## plan, and so are the meal words. The reply keeps the words as the talk chooses them.
const PLAN_ACTS: Dictionary = {"fika": "fika", "fikar": "fika", "fikat": "fika", "kaffe": "fika", "ata": "ata",
	"middag": "ata", "lunch": "ata", "ses": "ses", "traffas": "ses", "fotboll": "ses"}
## The ways a person asks about a plan (folded phrases) (0.9.79).
const PLAN_VERBS: Array = ["ska vi", "kan vi", "vill du", "vill ni", "ska du", "kan du", "passar", "funkar"]
## Words that name a day, or a part of the day (folded) (0.9.79).
const WEEKDAY_SV: Array = ["måndag", "tisdag", "onsdag", "torsdag", "fredag", "lördag", "söndag"]
const WEEKDAY_EN: Array = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const TIME_DAYS: Array = ["mandag", "tisdag", "onsdag", "torsdag", "fredag", "lordag", "sondag"]
const TIME_PARTS: Array = ["imorgon", "idag", "ikvall", "morgon", "morgonen", "formiddag", "formiddagen", "eftermiddag",
	"eftermiddagen", "kvall", "kvallen", "klockan"]
## Words that make a question about opening times, trains or buses, not a plan (folded) (0.9.79).
const NOT_PLAN: Array = ["oppet", "oppnar", "stanger", "tider", "tag", "taget", "buss", "bussen", "bussar", "perrong", "perrongen"]
## Words that refuse a plan: "Nej, inte idag" (0.9.79).
const PLAN_NO_WORDS: Array = ["nej", "inte", "ingen", "inget", "ej", "aldrig", "nja"]


## The activity a plan talks about, from its words: "fika", "ata", "ses", or "" (0.9.79).
static func _plan_act(f: Array) -> String:
	for w in f:
		var s: String = str(w)
		if s in PLAN_ACTS:
			return str(PLAN_ACTS[s])
	return ""


static func _plan_verb(f: Array) -> bool:
	for v in PLAN_VERBS:
		if _ph(f, str(v)):
			return true
	return false


static func _is_num(tok: String) -> bool:
	if tok == "":
		return false
	# Spelled-out hours: "klockan tre" keeps its hour in a plan ("på fredag klockan tre") (0.9.89). "en" and "ett" are left out (articles)
	if tok in ["tva", "tre", "fyra", "fem", "sex", "sju", "atta", "nio", "tio", "elva", "tolv"]:
		return true
	for ch in tok:
		if not (str(ch) in "0123456789"):
			return false
	return true


## "Jag har köpt en biljett" tells of a purchase already made (round 31).
static func _past_purchase(f: Array) -> bool:
	return _any(f, ["kopt", "kopte"]) and _any(f, ["har", "jag", "hade"]) and not _any(f, ["vill", "kan", "skulle"])


static func _has_time(f: Array) -> bool:
	for w in f:
		var s: String = str(w)
		if s in TIME_DAYS or s in TIME_PARTS or _is_num(s):
			return true
	return false


## The salon has a free chair today: yes, and the time is asked as a plan (round 36), so "klockan fyra" is a booking
static func _avail_reply(r: Dictionary) -> void:
	r["answered"] = true
	_say(r, "Ja, det har jag!", "Yes, I do!")
	_ask(r, 6, "När passar det dig?", "When suits you?", {"t": "plan_when", "act": "klippa"})


## A clock time for a plan: a part of the day or a number, not a day. "I morgon" and "på lördag" name a day only (round 36)
const DAY_ONLY: Array = ["mandag", "tisdag", "onsdag", "torsdag", "fredag", "lordag", "sondag", "imorgon", "idag", "morgon"]

static func _has_clock(f: Array) -> bool:
	for w in f:
		var s: String = str(w)
		if (s in TIME_PARTS and not (s in DAY_ONLY)) or _is_num(s):
			return true
	return false


## The time as the person wrote it: "på fredag eftermiddag" (0.9.79). "" when the clause names no time.
static func _time_phrase(seg: String) -> String:
	if _ph(words(seg), "nasta vecka"):
		return "nästa vecka"
	var raw: Array = _raw_tokens(seg)
	var i: int = -1
	for j in range(len(raw)):
		var w: String = fold(str(raw[j]).to_lower())
		if w in TIME_DAYS or w in TIME_PARTS or _is_num(w):
			i = j
			break
	if i < 0:
		return ""
	var start: int = i
	if i > 0 and fold(str(raw[i - 1]).to_lower()) in ["pa", "i", "vid", "klockan"]:
		start = i - 1
	var stop: int = i
	while stop + 1 < len(raw):
		var nxt: String = fold(str(raw[stop + 1]).to_lower())
		if nxt in TIME_DAYS or nxt in TIME_PARTS or _is_num(nxt):
			stop += 1
		else:
			break
	var picked: Array = []
	for j in range(start, stop + 1):
		picked.append(str(raw[j]))
	# Lower case, so it reads inside a sentence ("då ses vi på fredag", not "vi På fredag") (0.9.79)
	return _join(picked, " ").to_lower()


## Plans (0.9.79): a question about when ("När ska vi äta?"), an invitation ("Ska vi fika någon dag?"), or the time
## given for a plan ("på fredag", after "När passar det dig?"). Each is talk about a time, never a shop order, so
## "Ska vi fika?" is not a sale. The activity is the open plan when there is one: "äta" in a talk about fika means the
## fika. Returns [] when the clause is not about a plan.
static func _plan_moves(seg: String, f: Array, st: Dictionary, ctx: Dictionary) -> Array:
	var out: Array = []
	# A recommendation or a "what do you want" question is not a plan (round 28)
	if _any(f, NOT_PLAN) or _any(f, ["rekommendera"]) or _ph(f, "vad vill du ha"):
		return out
	var act: String = _plan_act(f)
	var proposal: Dictionary = st.get("proposal", {})
	var open_act: String = str(proposal.get("act", ""))
	var pending: Dictionary = st.get("pending", {})
	var asks_when: bool = ("nar" in f) or _ph(f, "vilken tid") or _ph(f, "vilken dag") or _ph(f, "vilket datum") or _ph(f, "vad passar")
	var phrase: String = _time_phrase(seg)
	# A "no" about a plan ("Nej, inte idag") is never a yes. It is answered, and the question about when stays open (0.9.79).
	var declined: bool = _any(f, PLAN_NO_WORDS)
	if asks_when and (_plan_verb(f) or act != "" or (open_act != "" and len(f) <= 3)):
		out.append({"k": "when_q", "act": act})
	elif declined and (_plan_verb(f) or act != "" or (open_act != "" and phrase != "")):
		out.append({"k": "plan_no", "act": act, "phrase": phrase})
	elif _plan_verb(f) and act != "" and not asks_when:
		out.append({"k": "invite", "act": act, "phrase": phrase})
	elif phrase != "" and (_has_time(f) or _ph(f, "nasta vecka")) and (str(pending.get("t", "")) == "plan_when" or open_act != "") and (len(f) <= 5 or _plan_verb(f) or _any(f, ["kan", "passar", "funkar", "kommer", "ses", "vill"])):
		# A long line with a time in it and no plan in it is a statement ("Jag cyklar varje morgon."), not the answer to "När passar det dig?" (0.9.89)
		out.append({"k": "when_at", "phrase": phrase})
	return out


## Visits (0.9.82): "Kommer du hem till mig?" asks the NPC to come to the person's home. What is asked is the visit,
## not one expected sentence: "på min hus" (for "till mitt hus"), a slip of spelling, or "Kom hem till mig!" are all the same
## question. A place on its own ("Kommer du hit?") is asked about, never guessed. [] when the clause is not a visit.
const VISIT_COME: Array = ["komma", "kommer", "kom", "kommit"]
const VISIT_HOME: Array = ["hem", "hemma", "hus", "lagenhet"]


static func _visit_moves(seg: String, f: Array, ctx: Dictionary, plan_moves: Array) -> Array:
	var out: Array = []
	var comes: bool = _any(f, VISIT_COME)
	var home: bool = _any(f, VISIT_HOME) or "till" in f or "pa" in f
	var obj_me: bool = _any(f, ["mig", "mitt", "min"])
	var obj_you: bool = _any(f, ["dig", "din", "ditt"])
	var jag: bool = "jag" in f
	var du: bool = "du" in f
	var imperative: bool = len(f) > 0 and str(f[0]) == "kom"
	var phrase: String = _time_phrase(seg)
	# "Ska vi fika hemma hos mig?": a place in an invitation belongs to the plan, not to a visit of its own
	if "hos" in f and obj_me:
		var where: String = "hemma hos dig" if "hemma" in f else "hos dig"
		for pm in plan_moves:
			if str(pm["k"]) == "invite" or str(pm["k"]) == "when_at":
				pm["where"] = where
				return out
		if len(plan_moves) == 0:
			out.append({"k": "visit", "to": "where", "where": where, "phrase": phrase})
		return out
	if comes and obj_me and (du or imperative) and not jag and home:
		out.append({"k": "visit", "to": "npc", "phrase": phrase})
	elif comes and jag and obj_you and home:
		out.append({"k": "visit", "to": "me", "phrase": phrase})
	elif comes and (du or imperative) and not obj_me and not bool(ctx.get("at_work", false)) and _any(f, ["hit", "dit", "hem", "hemma"]):
		# "Kommer du hit?": which place is meant is not known, so the NPC asks
		var word: String = "hit" if _any(f, ["hit", "dit"]) else "hem"
		out.append({"k": "visit", "to": "unclear", "word": word})
	return out


## The NPC's answer to a visit (0.9.82). What it says comes from what the NPC knows: the profile's "visit" line (it comes
## to the person's home) or "host" line (the person comes to it), said as written. Without one it says it does not know
## when it is free. At work, or in a grumpy mood, it says what is true at that moment. A time is asked for, never invented.
static func _visit_reply(m: Dictionary, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["answered"] = true
	var to: String = str(m.get("to", ""))
	var mood: String = str(ctx.get("mood", "kind"))
	var at_work: bool = bool(ctx.get("at_work", false))
	var prof: Dictionary = ctx.get("profile", {})
	if to == "unclear":
		r["reaction"] = {}
		if str(m.get("word", "")) == "hit":
			_say(r, "Hit? Menar du hem till dig, eller någon annanstans?", "Here? Do you mean your home, or somewhere else?")
		else:
			_say(r, "Hem? Menar du hem till mig, eller hem till dig?", "Home? Do you mean my home, or yours?")
		return
	var phrase: String = str(m.get("phrase", ""))
	var proposal: Dictionary = st.get("proposal", {})
	var open_act: String = str(proposal.get("act", ""))
	var act: String = open_act if open_act != "" else "ses"
	st["proposal"] = {"act": act}
	if to == "where":
		_say(r, _cap(str(m.get("where", "hos dig"))) + "? Det låter bra!", "At your place? That sounds good!")
	elif mood == "grumpy":
		_say(r, "Kanske. Jag vet inte.", "Maybe. I don't know.")
		return
	elif at_work:
		_say(r, "Jag jobbar just nu. Kanske en annan dag?", "I'm working right now. Maybe another day?")
		return
	else:
		var key: String = "visit" if to == "npc" else "host"
		var line: Array = prof.get(key, [])
		if len(line) >= 2:
			_say(r, str(line[0]), str(line[1]))
		elif phrase == "" and to == "npc":
			_say(r, "Kanske! Jag vet inte när jag är ledig.", "Maybe! I don't know when I'm free.")
		elif phrase == "":
			_say(r, "Kanske! Jag vet inte när jag är hemma.", "Maybe! I don't know when I'm home.")
	if phrase != "":
		st["proposal"] = {"act": act, "when": phrase}
		if to == "npc":
			_say(r, "Bra, då kommer jag " + phrase + "!", "Good, I'll come then!")
		else:
			_say(r, "Bra, då ses vi " + phrase + "!", "Good, see you then!")
		return
	_plan_ask(r, ctx, act)


## "Ja, tack" answers the question open, so a thanks with a yes word is a yes (0.9.91).
static func _yes_thanks_fix(moves: Array) -> Array:
	var out: Array = []
	for m in moves:
		if str(m["k"]) == "thanks" and _any(words(str(m.get("t", ""))), ["ja", "jo", "japp", "garna", "absolut"]):
			out.append({"k": "yes", "t": str(m.get("t", ""))})
		else:
			out.append(m)
	return out


static func _without_kind(moves: Array, kind: String) -> Array:
	var out: Array = []
	for m in moves:
		if str(m["k"]) != kind:
			out.append(m)
	return out


static func _act_verb(act: String) -> String:
	if act == "fika":
		return "fika"
	if act == "ata":
		return "äta"
	return "ses"


static func _act_verb_en(act: String) -> String:
	if act == "fika":
		return "have fika"
	if act == "ata":
		return "eat"
	return "meet"


## The answer to a plan. The NPC proposes a time only when the profile names one (key "slot": [Swedish, English],
## e.g. "på lördag eftermiddag"). Without one, the NPC does not invent a time: it asks what suits the person (0.9.79).
static func _plan_ask(r: Dictionary, ctx: Dictionary, act: String) -> void:
	var prof: Dictionary = ctx.get("profile", {})
	var slot: Array = prof.get("slot", [])
	if len(slot) >= 2:
		_say(r, "Vi kan " + _act_verb(act) + " " + str(slot[0]) + ".", "We can " + _act_verb_en(act) + " " + str(slot[1]) + ".")
		_ask(r, 6, "Passar det dig?", "Does that suit you?", {"t": "plan_when", "act": act})
	else:
		_ask(r, 6, "När passar det dig?", "When suits you?", {"t": "plan_when", "act": act})


## An invitation is accepted first. A question about when is answered with what the NPC knows (see _plan_ask) (0.9.79).
static func _plan_reply(m: Dictionary, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["answered"] = true
	var k: String = str(m["k"])
	var proposal: Dictionary = st.get("proposal", {})
	var open_act: String = str(proposal.get("act", ""))
	var act: String = str(m.get("act", ""))
	if open_act != "" and (act == "" or k == "when_q"):
		act = open_act
	if act == "":
		act = "ses"
	st["proposal"] = {"act": act}
	var phrase: String = str(m.get("phrase", ""))
	if k == "invite":
		_say(r, "Ja, gärna!", "Yes, gladly!")
		var where: String = str(m.get("where", ""))
		if where != "":
			_say(r, _cap(where) + "? Det låter bra!", "At your place? That sounds good!")
		if phrase != "":
			_say(r, _cap(phrase) + " låter bra!", "That sounds good!")
			var pw: Array = words(phrase)
			var has_part: bool = _has_clock(pw)
			if not has_part:
				_ask(r, 6, "Vilken tid passar dig?", "What time suits you?", {"t": "plan_when", "act": act})
			return
	_plan_ask(r, ctx, act)


## The time the person gives for the plan: "Bra, då ses vi på fredag!" (0.9.79).
static func _plan_when_at(m: Dictionary, st: Dictionary, r: Dictionary) -> void:
	r["answered"] = true
	var phrase: String = str(m.get("phrase", ""))
	var where: String = str(m.get("where", ""))
	if where != "":
		_say(r, _cap(where) + "? Det låter bra!", "At your place? That sounds good!")
	var proposal: Dictionary = st.get("proposal", {})
	st["proposal"] = {"act": str(proposal.get("act", "ses")), "when": phrase}
	_say(r, "Bra, då ses vi " + phrase + "!", "Good, see you then!")


## What the talk says to a plain "no" that answers its own yes/no question, in a lesson (round 26). A turn with anything
## besides the refusal ("Nej, tack. Kommer du hem till mig?", or a plan refusal "Nej, inte idag") is answered as a whole by
## respond, so no question in it is dropped. A bare refusal, with words the talk does not model ("Nej, jag har inte tid."),
## is declined here: with a plan open, the plan is declined and the time is asked, as for a plain "no" to a plan; with no
## plan, a short "Okej." leaves the next line to the learner, with no new question. The pending question is set the way
## respond sets it.
static func decline(moves: Array, st: Dictionary, ctx: Dictionary) -> Dictionary:
	var has_side: bool = false
	for m in moves:
		var k: String = str(m["k"])
		if k != "no" and k != "unknown":
			has_side = true
	if has_side:
		return respond(moves, st, ctx)
	var r: Dictionary = _new_reply()
	st["n"] = int(st["n"]) + 1
	st["pending"] = {}
	var proposal: Dictionary = st.get("proposal", {})
	if str(proposal.get("act", "")) != "":
		_plan_no({"act": "", "phrase": ""}, st, r)
	else:
		_say(r, "Okej.", "Okay.")
	return _finish(st, ctx, r)


## The person turns a plan down: "Nej, inte idag". The NPC does not confirm a time. It says so and asks again (0.9.79).
static func _plan_no(m: Dictionary, st: Dictionary, r: Dictionary) -> void:
	r["answered"] = true
	var phrase: String = str(m.get("phrase", ""))
	var proposal: Dictionary = st.get("proposal", {})
	var act: String = str(m.get("act", ""))
	if act == "":
		act = str(proposal.get("act", ""))
	if act == "":
		act = "ses"
	st["proposal"] = {"act": act}
	if phrase != "":
		_say(r, "Okej, inte " + phrase + " då.", "Okay, not " + phrase + " then.")
	else:
		_say(r, "Okej, det var synd.", "Okay, that's a pity.")
	_ask(r, 6, "När passar det dig då?", "When suits you then?", {"t": "plan_when", "act": act})


## "Vi ses" is a goodbye, unless it is a plan: "Ska vi ses på lördag?", or "Vi ses på fredag" after the NPC asked when (0.9.79).
static func _goodbye_vi_ses(f: Array, st: Dictionary) -> bool:
	if not (_ph(f, "vi ses") or (_ph(f, "ses vi") and not _has_time(f) and not _any(f, ["igen"]))):
		return false
	if _plan_verb(f):
		return false
	var prop: Dictionary = st.get("proposal", {})
	var open_act: String = str(prop.get("act", ""))
	if _has_time(f) and open_act != "":
		return false
	return true


## A plan is open (the exchange said one, or the person proposed it), so the talk can refer to it (0.9.79).
static func propose(st: Dictionary, act: String) -> void:
	st["proposal"] = {"act": act}


## A word for family in the words, folded ("mamma", "syster", "familjen", ...), or "" (0.9.78).
static func _relative_of(f: Array) -> String:
	for w in f:
		var s: String = str(w)
		if s in FAMILY_HER or s in FAMILY_HIM or s in ["familj", "familjen", "barn"]:
			return s
	return ""


## The words ask where, or who, someone is ("var", "vart", "vem") (0.9.78).
static func _asks_where(f: Array) -> bool:
	return _any(f, ["var", "vart", "vem"])


## Just a family word with nothing else: "Mamma?" (0.9.78).
static func _family_alone(f: Array) -> bool:
	return _relative_of(f) != "" and len(f) <= 2 and not _asks_where(f)


static func _topic(f: Array) -> Dictionary:
	# "fotboll" is in two entries: the fan's line answers an opinion question ("Gillar du fotboll?"), and the training line
	# answers everything else about football ("Spelar du fotboll?", "Fotboll på kvällen.") (round 25)
	var opinion_q: bool = _any(f, ["gillar", "gilla", "tycker"])
	# "Vill du spela fotboll?" is football, not playing an instrument (round 31)
	var sport: bool = "fotboll" in f and not _any(f, ["musik", "sjunga", "sang", "lat", "gitarr"])
	for t in TOPICS:
		if sport and "spela" in t["keys"]:
			continue
		if _any(f, t["keys"]):
			if len(t["keys"]) == 1 and str(t["keys"][0]) == "fotboll" and not opinion_q:
				continue
			return t
	return {}


## Whether the person is a student (round 27). No job line, or a student's job line, keeps the psychology answer;
## anyone else answers from their job line, so a hairdresser does not say she studies psychology.
static func _is_student(ctx: Dictionary) -> bool:
	var jobs: Array = ctx.get("profile", {}).get("work", [])
	if len(jobs) != 2:
		return true
	return "student" in str(jobs[0]) or "plugg" in str(jobs[0])


static func _has_topic(f: Array) -> bool:
	return len(_topic(f)) > 0


## Words that say when something happens or how often (round 24): "Springer varje dag." says what the learner does.
const TIME_WORDS: Array = ["varje", "ofta", "ibland", "alltid", "sallan", "nastan", "kvall", "kvallen", "morgon", "morgonen",
	"helg", "helgen", "vecka", "veckan", "idag", "imorse", "ikvall"]


## Copula words that say what a thing is like: "Katter är söta." (round 24)
const COPULAS: Array = ["ar", "var", "blir"]


## True when the word is one of the topic words (round 24).
static func _is_topic_word(w: String) -> bool:
	for t in TOPICS:
		if w in t["keys"]:
			return true
	return false


## Whether a clause that names a topic says something about it (round 24). With no question open, a topic is answered with
## its opinion only when the clause is a question, about the learner ("Jag cyklar.", "Jag springer fort."), gives a time
## ("Springer varje dag."), says what the topic is like ("Katter är söta."), or ends on a topic word, as a noun phrase or a
## list does ("Söta katter!", "Katter och hundar."). Otherwise the word is asked about: "Katten sjunger." has a verb that
## does not go with the topic, so the talk says it does not know «sjunger». An open question gives the words their context,
## so it is read as before.
static func _topic_claim(is_q: bool, f: Array, pend_t: String) -> bool:
	if pend_t != "" or is_q or "jag" in f or "vi" in f or _any(f, TIME_WORDS) or _any(f, COPULAS):
		return true
	return len(f) > 0 and _is_topic_word(str(f[len(f) - 1]))


static func _place(f: Array) -> Dictionary:
	for p in PLACES:
		if _any(f, p["keys"]):
			return p
	return {}


## Is the clause asking the way ("var ligger", "hur kommer jag till", "jag letar efter")?
static func _looks_for(f: Array) -> bool:
	if _ph(f, "var ligger") or _ph(f, "var ar") or _ph(f, "var finns") or _ph(f, "vart ligger") or _ph(f, "hur kommer jag") \
			or _ph(f, "letar efter") or _ph(f, "vagen till") or _ph(f, "hittar jag") or _ph(f, "hur gar jag") or _ph(f, "hittar inte"):
		return true
	return false


# -------------------------------------------------------------- answering

## What was open from the turn before (a question, a choice) is settled first.
## Returns the moves that are still to be answered.
static func _resolve_pending(p: Dictionary, moves: Array, st: Dictionary, ctx: Dictionary, r: Dictionary) -> Array:
	var kind: String = str(p.get("t", ""))
	if kind == "":
		return moves
	var left: Array = []
	var used: bool = false
	# "Ja, tack" (yes, please) answers the question open: a thanks with a yes word is a yes (0.9.91)
	moves = _yes_thanks_fix(moves)
	if kind == "confirm":
		for m in moves:
			var k: String = str(m["k"])
			if k == "yes" and not used:
				used = true
				for inner in p.get("moves", []):
					left.append(inner)
			elif k == "no" and not used:
				used = true
				_say(r, str(p.get("no_sv", "Okej, förlåt! Kan du säga det igen?")), str(p.get("no_en", "Okay, sorry! Can you say it again?")))
			else:
				left.append(m)
		return left
	if kind == "choose":
		var options: Array = p.get("options", [])
		for m in moves:
			var k: String = str(m["k"])
			if used or k == "buy" or k == "price" or k in STRONG:
				left.append(m)
				continue
			var text_words: Array = words(str(m.get("t", "")))
			var pick: Dictionary = _pick_option(text_words, options)
			if len(pick) > 0:
				used = true
				left.append({"k": "buy", "items": [{"p": pick, "qty": int(p.get("qty", 1)), "amb": false}]})
			elif k == "no":
				used = true
				_say(r, "Okej, inga problem.", "Okay, no problem.")
			elif k == "yes" and len(options) == 1:
				used = true
				left.append({"k": "buy", "items": [{"p": options[0], "qty": int(p.get("qty", 1)), "amb": false}]})
			elif (k == "yes" or k == "unknown" or k == "ack") and not _has_kind(moves, "buy"):
				used = true
				if int(p.get("tries", 0)) >= 1:
					_say(r, "Okej. Säg till om du vill ha något.", "Okay. Tell me if you want something.")
				else:
					_ask(r, 9, "Vilken vill du ha? " + _or_list(options) + "?", "Which one would you like? " + _or_list_en(options) + "?",
						{"t": "choose", "options": options, "qty": int(p.get("qty", 1)), "tries": 1})
			else:
				left.append(m)
		return left
	# The NPC asked when the plan is. A bare yes or no is not a time, so the NPC asks for the day again (0.9.79).
	if kind == "plan_when":
		var act_p: String = str(p.get("act", "ses"))
		for m in moves:
			var kp: String = str(m["k"])
			if not used and kp == "yes":
				used = true
				_ask(r, 6, "Bra! Vilken dag passar dig?", "Good! Which day suits you?", {"t": "plan_when", "act": act_p})
			elif kp == "no":
				if not used:
					_ask(r, 6, "Okej. Vilken dag passar dig då?", "Okay. Which day suits you then?", {"t": "plan_when", "act": act_p})
				used = true
			else:
				left.append(m)
		return left
	if kind == "more":
		# "Det är allt" ends the shopping, as "Nej, tack" does (0.9.91)
		for m in moves:
			if _any(words(str(m.get("t", ""))), ["allt"]) and _any(words(str(m.get("t", ""))), ["det"]) and _any(words(str(m.get("t", ""))), ["ar"]) and not _any(words(str(m.get("t", ""))), ["nej", "var"]) and not used:
				used = true
				_pre_close(st, ctx, r)
		if used:
			return []
		for m in moves:
			var k: String = str(m["k"])
			if k == "no" and not used:
				used = true
				if _has_kind(moves, "bye") or _has_kind(moves, "leaving"):
					st["closing"] = true
				else:
					_pre_close(st, ctx, r)
			elif k == "yes" and not used and len(moves) == 1:
				used = true
				_ask(r, 6, "Vad vill du ha?", "What would you like?", {"t": "what"})
			elif (k == "thanks" or k == "ack") and not used and len(moves) == 1:
				used = true
				_pre_close(st, ctx, r)
			else:
				left.append(m)
		return left
	if kind == "work":
		for m in moves:
			var k: String = str(m["k"])
			if (k == "yes" or k == "ack") and not used:
				used = true
				_say(r, "Bra! Jag säger vad du ska göra. Lyssna noga!", "Good! I'll tell you what to do. Listen carefully!")
				r["effects"].append({"type": "work"})
				r["close"] = true
			elif k == "no" and not used:
				used = true
				_say(r, "Okej, kanske en annan dag.", "Okay, maybe another day.")
			else:
				left.append(m)
		return left
	if kind == "member":
		for m in moves:
			var k: String = str(m["k"])
			if (k == "yes" or k == "ack" or k == "pay") and not used:
				used = true
				_sell_membership(st, ctx, r)
			elif k == "no" and not used:
				used = true
				_say(r, "Okej. Säg till om du ändrar dig.", "Okay. Tell me if you change your mind.")
			else:
				left.append(m)
		return left
	if kind == "pay":
		for m in moves:
			var k: String = str(m["k"])
			if (k == "yes" or k == "ack" or k == "pay" or k == "thanks") and not used:
				used = true
				_pay_turn(st, ctx, r, str(m.get("m", "")))
			elif k == "no" and not used:
				used = true
				_say(r, "Okej. Säg till när du vill betala.", "Okay. Tell me when you want to pay.")
			else:
				left.append(m)
		return left
	if kind == "happened":
		# "Vad har hänt?" answered with a yes or a thanks, not a story: the talk waits for the story (0.9.91)
		for m in moves:
			var k: String = str(m["k"])
			if (k == "ack" or k == "yes" or k == "thanks") and not used:
				used = true
				_say(r, "Berätta gärna!", "Please, tell me!")
			else:
				left.append(m)
		return left
	if kind == "how":
		for m in moves:
			var k: String = str(m["k"])
			if (k == "state" or k == "ack" or k == "yes" or k == "thanks") and not used:
				used = true
				var v: String = str(m.get("v", "pos" if k != "ack" else _feeling(words(str(m.get("t", ""))))))
				_receipt_how(v, ctx, r)
				st["told"]["how"] = true
			elif k == "recip":
				left.append({"k": "how_q"})
			elif k == "unknown" and not used:
				used = true
				_echo_say(r, str(m.get("t", "")), "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaha. Hur då?", "I see. How so?")
			else:
				left.append(m)
		return left
	if kind == "q":
		var id: String = str(p.get("id", ""))
		for m in moves:
			var k: String = str(m["k"])
			if k == "recip" and not (id == "r_name" and bool(st["told"].get("like", false))):
				left.append({"k": _recip_kind(id)})
			elif used:
				left.append(m)
			elif k in ["ack", "yes", "no"] and not (id in ["d_like", "d_place", "d_swedish"]):
				left.append(m)
				st["pending"] = p
			elif k == "unknown" and len(_reaction_in(str(m.get("t", "")))) > 0:
				# "Mina grannar målar huset blått" while a question is open: react, and keep the question open (0.9.57)
				used = true
				_react(r, str(m.get("t", "")))
				st["pending"] = p
			elif k in ["unknown", "ack", "yes", "no", "state", "me_from", "me_live", "me_like", "me_job", "me_new", "me_learn", "me_age", "topic", "intro"] \
					and not (k == "intro" and id != "r_name"):
				used = true
				st["pending"] = {}
				_receipt(id, m, st, ctx, r)
			else:
				left.append(m)
		return left
	return moves


## Where a learner asks about a Swedish word: the SFI teacher. Eva herself is "din lärare" (0.9.91).
## A greeting in front of the question is not said again when the talk repeats it (0.9.91)
static func _no_greeting(s: String) -> String:
	if s.begins_with("Hej! ") or s.begins_with("Hej. "):
		return s.substr(5)
	if s.begins_with("Hi! ") or s.begins_with("Hi. "):
		return s.substr(4)
	return s


static func _sfi_sv(ctx: Dictionary) -> String:
	if str(ctx.get("name", "")) == "Eva":
		return "Fråga din lärare på SFI!"
	return "Fråga Eva på SFI!"


static func _sfi_en(ctx: Dictionary) -> String:
	if str(ctx.get("name", "")) == "Eva":
		return "Ask your teacher at SFI!"
	return "Ask Eva at SFI!"


## Carries out one move.
static func _handle(m: Dictionary, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	var k: String = str(m["k"])
	var mood: String = str(ctx.get("mood", "kind"))
	var npc: String = str(ctx.get("name", ""))
	var at_work: bool = bool(ctx.get("at_work", false))
	if k.begins_with("me_") or k in ["intro", "topic", "ack", "yes", "no", "state", "nice", "weather"]:
		r["social"] = true
	if k in ["q_age", "q_family", "q_kin", "q_fact", "q_state", "q_why", "q_clothes", "q_relative", "q_long", "opinion_q", "time", "day", "town_name", "train", "directions", "repeat", "slower", "lost", "meaning",
			"how_say", "english", "maybe", "help", "recip", "bag", "hours", "ask_staff", "train_late", "train_wait", "free", "exchange", "swish", "size_no", "milk"]:
		r["answered"] = true
	if k == "greet":
		if bool(st["greeted"]) and not bool(r["solo"]):
			return
		st["greeted"] = true
		if str(m.get("part", "")) == "morgon":
			_say(r, "God morgon!", "Good morning!")
		elif str(m.get("part", "")) == "kvall":
			_say(r, "God kväll!", "Good evening!")
		elif mood == "grumpy":
			_say(r, "Hej.", "Hi.")
		else:
			_say(r, "Hej, hej!", "Hi there!")
	elif k == "intro":
		var nm: String = str(m["name"])
		var again: bool = str(st["you_name"]) == nm
		st["you_name"] = nm
		r["effects"].append({"type": "name", "name": nm})
		if again:
			_say(r, "Ja, " + nm + "! Det minns jag.", "Yes, " + nm + "! I remember.")
		elif mood == "grumpy":
			_say(r, "Jaha. Hej, " + nm + ".", "I see. Hello, " + nm + ".")
		else:
			_say(r, "Trevligt att träffas, " + nm + "!", "Nice to meet you, " + nm + "!")
		if not bool(st["named"]) and not bool(ctx.get("met", false)) and mood != "grumpy":
			st["named"] = true
			_say(r, "Jag heter " + npc + ".", "My name is " + npc + ".")
	elif k == "how_q":
		st["asked"]["how_me"] = true
		st["last_q"] = "how"
		r["answered"] = true
		if bool(r["sympathy"]):
			_say(r, "Jag mår bra, tack.", "I'm fine, thanks.")
		elif mood == "grumpy":
			_say(r, "Hm. Det är okej, antar jag.", "Hm. It's okay, I suppose.")
		elif mood == "shy":
			_say(r, "Bra... tack.", "Good... thanks.")
		elif mood == "chatty":
			var chatty: Array = _nth(st, "how_said", [["Jättebra! Allt är toppen idag!", "Great! Everything is wonderful today!"],
				["Själv mår jag också bra, tack!", "I'm fine too, thanks!"], ["Mycket bra idag, tack!", "Very good today, thanks!"]])
			_say(r, str(chatty[0]), str(chatty[1]))
		else:
			var calm: Array = _nth(st, "how_said", [["Jag mår bra, tack!", "I'm fine, thanks!"], ["Jo, tack, det går bra!", "Yes, thanks, it's going well!"],
				["Tack, bara bra!", "Thanks, just fine!"]])
			_say(r, str(calm[0]), str(calm[1]))
		if not ("how" in st["told"]) and not ("how" in st["asked"]) and mood != "grumpy":
			st["asked"]["how"] = true
			_ask(r, 4, "Och du?", "And you?", {"t": "how"})
	elif k == "recip":
		var last_q: String = str(st["last_q"])
		if last_q == "how":
			_handle({"k": "how_q"}, st, ctx, r)
		elif _recip_kind(last_q) != "recip" and not (last_q == "r_name" and bool(st["told"].get("like", false))):
			_handle({"k": _recip_kind(last_q)}, st, ctx, r)
		elif bool(st["told"].get("like", false)):
			_say(r, "Ja, jag tycker om det också!", "Yes, I like it too!")
		elif "trivs" in str(st["last_sv"]).to_lower():
			_say(r, "Jag trivs bra också!", "I like it here too!")
		elif "sovit" in str(st["last_sv"]):
			_say(r, "Ja, jag sov bra, tack!", "Yes, I slept well, thanks!")
		else:
			# "And you?" after a yes-or-no question answers that question about the speaker, not how she feels (0.9.95)
			var lsv: Array = words(str(st["last_sv"]))
			if (str(st["last_sv"]) == "Och du?" and bool(st["asked"].get("how", false))) or _any_word(words(str(st.get("turn_raw", ""))), ["bra", "mar"]):
				# "Bra, tack! Och du?" and "Och du?" after "how are you" are answered as "how are you" (0.9.95)
				_say(r, "Jag mår bra, tack!", "I'm fine, thanks!")
			elif "sov bra" in str(st["last_sv"]).to_lower():
				# "Ja, jag sov bra, tack! … Och du?" asks the same of the learner's own sleep (0.9.95): it is not a "what?"
				_say(r, "Jag sov bra också, tack!", "I slept well too, thanks!")
			elif "mår bra" in str(st["last_sv"]).to_lower():
				_say(r, "Jag mår bra också, tack!", "I'm fine too, thanks!")
			elif "svenska" in lsv:
				_say(r, "Ja, jag pratar svenska också!", "Yes, I speak Swedish too!")
			elif len(lsv) >= 2 and str(lsv[0]) == "ar" and str(lsv[1]) == "du":
				_say(r, "Ja, det är jag också!", "Yes, I am too!")
			elif len(lsv) >= 2 and str(lsv[0]) == "har" and str(lsv[1]) == "du":
				_say(r, "Ja, det har jag också!", "Yes, I do too!")
			elif _any_word(words(str(st.get("turn_raw", ""))), ["fran", "ifran"]):
				# "Jag kommer från Tyskland. Och du?" asks where the talk is from (0.9.95)
				_say(r, "Jag kommer från Solberga.", "I'm from Solberga.")
			elif _any_word(words(str(st.get("turn_raw", ""))), ["svenska"]):
				_say(r, "Ja, jag pratar svenska också!", "Yes, I speak Swedish too!")
			elif str(st["last_sv"]).ends_with("?"):
				_say(r, "Ja, det gör jag också!", "Yes, I do too!")
			else:
				# Nothing was asked before it: the talk asks what the learner wants to know (0.9.95)
				_say(r, "Jag? Vad vill du veta?", "Me? What do you want to know?")
	elif k == "q_name":
		st["named"] = true
		r["answered"] = true
		_say(r, "Jag heter " + npc + ".", "My name is " + npc + ".")
		if str(st["you_name"]) == "" and mood != "grumpy":
			st["asked"]["r_name"] = true
			_ask(r, 4, "Och du?", "And you?", {"t": "q", "id": "r_name"})
	elif k == "q_live" or k == "q_work" or k == "q_like" or k == "q_from" or k == "q_free":
		var key: String = k.replace("q_", "")
		st["asked"][k] = true
		st["last_q"] = "r_" + key
		r["answered"] = true
		var prof: Dictionary = ctx.get("profile", {})
		var ans: Array = prof.get(key, _default_profile(key, ctx))
		_say(r, str(ans[0]), str(ans[1]))
		var back: String = "r_" + key
		if mood != "grumpy" and not (back in st["asked"]) and not (("d_" + key) in st["asked"]) and not (_told_key(key) in st["told"]):
			st["asked"][back] = true
			var qs: Dictionary = {"live": ["Och du, var bor du?", "And you, where do you live?"],
				"work": ["Och du, vad jobbar du med?", "And you, what do you do for work?"],
				"like": ["Och du, vad gillar du?", "And you, what do you like?"],
				"from": ["Och du, var kommer du ifrån?", "And you, where are you from?"],
					"free": ["Och du, vad gör du i helgen?", "And you, what do you do at the weekend?"]}
			_ask(r, 4, str(qs[key][0]), str(qs[key][1]), {"t": "q", "id": back})
	elif k == "q_age":
		# Each NPC has an age in the profile (chat.json). A grumpy one answers it tersely; the secret is kept only where there is none
		var age_ans: Array = ctx.get("profile", {}).get("age", [])
		if len(age_ans) == 2 and mood == "grumpy":
			_say(r, str(age_ans[0]) + " Vad vill du?", str(age_ans[1]) + " What do you want?")
		elif len(age_ans) == 2:
			_say(r, str(age_ans[0]), str(age_ans[1]))
		elif mood == "grumpy":
			_say(r, "Det frågar man inte.", "You don't ask that.")
		else:
			_say(r, "Haha! Det är en hemlighet.", "Haha! That's a secret.")
	elif k == "visit":
		_visit_reply(m, st, ctx, r)
	elif k == "avail":
		_avail_reply(r)
	elif k == "when_q" or k == "invite":
		_plan_reply(m, st, ctx, r)
	elif k == "when_at":
		_plan_when_at(m, st, r)
	elif k == "plan_no":
		_plan_no(m, st, r)
	elif k == "q_kin":
		_kin_reply(m, ctx, r)
	elif k == "q_fact":
		_fact_reply(m, r)
	elif k == "q_state":
		_state_reply(m, r)
	elif k == "q_why":
		_why_reply(ctx, r)
	elif k == "q_clothes":
		_say(r, "Vanliga kläder idag. Och du?", "Just everyday clothes today. And you?")
	elif k == "q_family" or k == "q_relative":
		# Family is answered only from the person's profile (chat.json). Nothing in the data says where anyone's
		# family is, so without a profile line the talk says it might tell another time. It used to claim "I have
		# family here in Solberga" for every person: an invented fact (0.9.78).
		if mood == "grumpy":
			_say(r, "Det är privat.", "That's private.")
		else:
			var fam_prof: Dictionary = ctx.get("profile", {})
			var fam: Array = fam_prof.get("family", [])
			if len(fam) >= 2:
				_say(r, str(fam[0]), str(fam[1]))
			else:
				_say(r, "Det berättar jag kanske en annan gång.", "I might tell you another time.")
	elif k == "q_long":
		_say(r, "Jag har bott här länge. Många år!", "I've lived here a long time. Many years!")
	elif k == "time":
		var hour: int = int(float(ctx.get("hour", 12.0)))
		var h12: int = hour % 12
		if h12 == 0:
			h12 = 12
		# A second question about the time says it again as "Som sagt" (round 32), so the talk does not repeat itself
		if "clock" in st["told"]:
			_say(r, "Som sagt, klockan är ungefär " + str(NUM_WORD[h12]) + ".", "As I said, it's about " + str(h12) + " o'clock.")
		else:
			_say(r, "Klockan är ungefär " + str(NUM_WORD[h12]) + ".", "It's about " + str(h12) + " o'clock.")
		st["told"]["clock"] = true
	elif k == "day":
		var wd0: int = int(ctx.get("weekday", -1))
		if wd0 >= 0:
			var tomorrow: bool = bool(m.get("tomorrow", false))
			var day_i: int = wd0
			var prefix: String = "Idag"
			var prefix_en: String = "Today"
			if tomorrow:
				day_i = (wd0 + 1) % 7
				prefix = "Imorgon"
				prefix_en = "Tomorrow"
			_say(r, prefix + " är det " + WEEKDAY_SV[day_i] + "!", prefix_en + " is " + WEEKDAY_EN[day_i] + "!")
		else:
			_say(r, "Kolla i telefonen, där står dagen och datumet.", "Check your phone, the day and date are on it.")
	elif k == "exchange":
		r["business"] = true
		_say(r, "Ja, visst! Ta med kvittot, så byter vi.", "Of course! Bring the receipt, and we'll exchange it.")
	elif k == "free":
		_say(r, "Nej, tyvärr, inget är gratis här.", "No, sorry, nothing is free here.")
	elif k == "size_no":
		r["business"] = true
		_ask(r, 6, "Okej, då får du välja något annat. Vad vill du ha?", "Okay, then you can choose something else. What would you like?", {"t": "what"})
	elif k == "swish":
		r["business"] = true
		_say(r, "Swish tar vi inte, men du kan betala med kort.", "We don't take Swish, but you can pay by card.")
	elif k == "hours" and bool(ctx.get("at_work", false)):
		# The person works here: the hours are on the door, not "ask the staff" (0.9.91)
		var door: bool = str(ctx.get("service", "")) in ["cafe", "food"]
		if str(ctx.get("service", "")) == "gym" and bool(m.get("evening", false)):
			# The gym's hours are on its sign, as the café's are on its door (round 36)
			_say(r, "Kvällstiderna står på skylten. Personalen vet också.", "The evening hours are on the sign. The staff know too.")
		elif str(ctx.get("service", "")) == "gym":
			_say(r, "Öppettiderna står på skylten. Personalen vet också.", "The opening hours are on the sign. The staff know too.")
		elif door and bool(m.get("evening", false)):
			_say(r, "Kvällstiderna står också på dörren!", "The evening hours are on the door too!")
		elif door:
			_say(r, "Öppettiderna står på dörren!", "The opening hours are on the door!")
		elif bool(m.get("evening", false)):
			_say(r, "Kvällstiderna vet personalen också!", "The staff know the evening hours too!")
		else:
			_say(r, "Fråga personalen, de vet öppettiderna!", "Ask the staff, they know the opening hours!")
	elif k == "ask_staff" and bool(ctx.get("at_work", false)):
		# The person works here: the talk does not send them to the staff (0.9.91)
		if _any(words(str(m.get("t", ""))), ["rabatt"]):
			_say(r, "Rabatt ger vi tyvärr inte. Priserna är fasta.", "Sorry, we don't give discounts. The prices are fixed.")
		elif _any(words(str(m.get("t", ""))), ["pengar", "tillbaka"]):
			# A clerk does not know the refund rules by heart: a colleague does (round 32)
			_say(r, "Pengar tillbaka får du fråga en kollega om, tyvärr.", "You have to ask a colleague about refunds, sorry.")
		else:
			_say(r, "Det vet jag inte, tyvärr.", "I don't know, sorry.")
	elif k == "hours" and str(ctx.get("service", "")) == "gym" and bool(m.get("evening", false)):
		# A regular asks about the evening: the staff know it (round 36; the same line twice read badly)
		_say(r, "Kvällstiderna vet personalen också!", "The staff know the evening hours too!")
	elif k == "hours":
		_say(r, "Fråga personalen om öppettiderna!", "Ask the staff about the opening hours!")
	elif k == "ask_staff":
		_say(r, "Det vet jag inte, tyvärr. Fråga personalen!", "I don't know, sorry. Ask the staff!")
	elif k == "platform":
		r["answered"] = true
		_say(r, "Perrongen är ute, genom dörren.", "The platform is outside, through the door.")
	elif k == "train_wait" and bool(ctx.get("at_work", false)):
		_say(r, "Titta på tavlan där borta, där står när tåget går.", "Look at the board over there, it shows when the train goes.")
	elif k == "train_wait":
		_say(r, "Titta på tavlan på stationen, där står när tåget går.", "Look at the board at the station, where it says when the train goes.")
	elif k == "train_late" and bool(ctx.get("at_work", false)):
		# At the counter, the board is over there, not "at the station" (0.9.91)
		_say(r, "Det vet jag inte. Titta på tavlan där borta, där står alla tider.", "I don't know. Look at the board over there, it shows all the times.")
	elif k == "train_late":
		_say(r, "Det vet jag inte. Fråga på stationen, de har en tavla med alla tider.", "I don't know. Ask at the station, they have a board with all the times.")
	elif k == "milk":
		r["business"] = true
		var milk_p: Dictionary = m["items"][0]["p"]
		_ask(r, 6, "Ja, visst! Vill du ha ett kaffe med mjölk?", "Of course! Would you like a coffee with milk?",
				{"t": "choose", "options": [milk_p], "qty": 1, "tries": 0})
	elif k == "bag":
		r["business"] = true
		_say(r, "Ja, visst! Du får en påse när du köper något.", "Of course! You get a bag when you buy something.")
	elif k == "receipt":
		r["business"] = true
		if not at_work:
			_say(r, "Kvitton får du när du handlar.", "You get receipts when you shop.")
		elif int(st["bought"]) > 0:
			_say(r, "Visst! Här är ditt kvitto.", "Sure! Here is your receipt.")
		else:
			_say(r, "Visst! Vad vill du köpa först?", "Sure! What would you like to buy first?")
	elif k == "try_on":
		r["business"] = true
		_say(r, "Ja, visst! Provrummet är där borta.", "Yes, of course! The fitting room is over there.")
	elif k == "till":
		r["business"] = true
		if not bool(m.get("ask", false)):
			_say(r, "Okej, bra!", "Okay, good!")
		elif str(ctx.get("room", "")) == "bakery" or str(ctx.get("service", "")) == "cafe":
			_say(r, "Kassan är här vid disken.", "The till is here at the counter.")
		else:
			_say(r, "Kassan är vid dörren, till vänster.", "The till is by the door, on the left.")
	elif k == "undecided":
		_say(r, "Ingen fara! Säg till när du har bestämt dig.", "No problem! Tell me when you've decided.")
	elif k == "browse":
		_say(r, "Titta gärna! Säg till om du behöver hjälp.", "Feel free to look! Let me know if you need help.")
	elif k == "understood":
		_say(r, "Vad bra!", "Good!")
	elif k == "learn_wish":
		_say(r, "Vad bra att du vill lära dig svenska!", "Good that you want to learn Swedish!")
	elif k == "town_name":
		_say(r, "Den heter Solberga. Det är en liten stad.", "It's called Solberga. It's a small town.")
	elif k == "sit":
		_say(r, "Ja, visst! Sätt dig gärna.", "Yes, of course! Please sit down.")
	elif k == "see_again":
		_say(r, "Ja, det hoppas jag!", "I hope so!")
	elif k == "price_opinion":
		var po_q: bool = bool(m.get("q", false))
		if bool(m.get("neg", false)):
			_say(r, "Nej, det tycker jag också!", "No, I think so too!")
		elif bool(m.get("cheap", false)):
			if po_q:
				_say(r, "Ja, det är ganska billigt!", "Yes, it's fairly cheap!")
			else:
				_say(r, "Ja, det tycker jag också!", "Yes, I think so too!")
		elif po_q:
			_say(r, "Nej, priset är rimligt.", "No, the price is reasonable.")
		else:
			_say(r, "Jaså, tycker du det? Priset är rimligt.", "Oh, do you think so? The price is reasonable.")
	elif k == "compliment":
		_say(r, "Tack, vad roligt!", "Thanks, how nice!")
	elif k == "train":
		if str(ctx.get("service", "")) == "ticket" and bool(m.get("track", false)):
			# "Vilket spår?" is the track, not the time (round 30)
			_say(r, "Spår ett. Det står på tavlan.", "Track one. It's on the board.")
		elif str(ctx.get("service", "")) == "ticket":
			_say(r, "Nästa tåg till Uppsala går klockan 12.05 från spår ett. Det står på tavlan.",
				"The next train to Uppsala leaves at 12.05 from platform one. It's on the board.")
		else:
			_say(r, "Det vet jag inte. Fråga på stationen, de har en tavla med alla tider.",
				"I don't know. Ask at the station: they have a board with all the times.")
	elif k == "directions":
		var place: Dictionary = m["place"]
		if len(place) == 0:
			# "Hur långt är det?" with no place named: the talk asks where (round 30)
			if not ("where" in st["told"]):
				st["told"]["where"] = true
				_say(r, "Det beror på vart du ska! Vart vill du gå?", "It depends on where you're going! Where do you want to go?")
			else:
				_say(r, "Säg var du ska, så säger jag hur långt det är!", "Tell me where you're going, and I'll tell you how far it is!")
		elif str(place["id"]) == str(ctx.get("place", "-")):
			if at_work:
				_say(r, "Det är här! Du är framme.", "It's here! You've arrived.")
			else:
				_say(r, "Det är precis här, bakom mig.", "It's right here, behind me.")
		else:
			var far: bool = bool(m.get("far", false))
			_say(r, ("Det är inte långt. " if far else "") + str(place["sv"]), ("It's not far. " if far else "") + str(place["en"]))
	elif k == "weather":
		# 0.9.49: the weather they name comes first ("Det regnar" is answered about rain, even if the sun is out)
		var said: Array = words(str(m.get("t", "")))
		var w: String = str(ctx.get("weather", "sun"))
		if _any(said, ["regn", "regnar", "regnade", "regnet"]):
			w = "rain"
		elif _any(said, ["sol", "solen", "solig"]):
			w = "sun"
		elif _any(said, ["moln", "molnig", "grat", "gratt"]):
			w = "cloudy"
		# The cold or the warm the learner names is answered as theirs: "Det är kallt" is not "solen skiner" (0.9.67)
		var cold: bool = _any(said, ["kallt", "kall", "kyla", "kylig"])
		var warm: bool = _any(said, ["varmt", "varm", "hett", "het"])
		if cold and w != "rain":
			_say(r, "Ja, det är kallt idag! Ta på dig en varm jacka.", "Yes, it's cold today! Put on a warm jacket.")
		elif warm and w != "rain":
			_say(r, "Ja, det är varmt idag! Vad skönt.", "Yes, it's warm today! How nice.")
		elif w == "rain":
			_say(r, "Usch, det regnar. Men det är bra för blommorna.", "Ugh, it's raining. But it's good for the flowers.")
		elif w == "cloudy":
			_say(r, "Ja, det är lite grått idag.", "Yes, it's a bit grey today.")
		else:
			_say(r, "Ja, solen skiner! Så skönt.", "Yes, the sun is shining! So nice.")
	elif (k == "repeat" or k == "slower" or k == "lost") and not bool(r["repeated"]):
		r["repeated"] = true
		var last_sv: String = str(st["last_sv"])
		var last_en: String = str(st["last_en"])
		# 0.9.68: "say it again" repeats the question still open, not the whole last line with its greeting
		var again_sv: String = last_sv
		var again_en: String = last_en
		if k != "repeat":
			if bool(st["last_repair"]) and str(st["real_sv"]) != "":
				again_sv = str(st["real_q_sv"]) if str(st["real_q_sv"]) != "" else str(st["real_sv"])
				again_en = str(st["real_q_en"]) if str(st["real_q_en"]) != "" else str(st["real_en"])
			elif str(st["last_question_sv"]) != "":
				again_sv = str(st["last_question_sv"])
				again_en = str(st["last_question_en"])
			elif str(r["before"].get("id", "")) == "r_name":
				again_sv = "Vad heter du?"
				again_en = "What's your name?"
		r["effects"].append({"type": "slower" if k == "slower" else "slow"})
		r["keep_last"] = true
		if last_sv == "":
			_say(r, "Jag har inte sagt något än!", "I haven't said anything yet!")
		elif k == "repeat" and bool(m.get("again", false)):
			_say(r, "Javisst! " + last_sv, "Of course! " + last_en)
		elif k == "repeat":
			_say(r, "Jag sa: " + last_sv, "I said: " + last_en)
		elif k == "slower":
			_say(r, "Javisst, jag pratar långsammare. " + again_sv, "Of course, I'll speak more slowly. " + again_en)
		else:
			r["effects"].append({"type": "english"})
			_say(r, "Inga problem! Jag säger det igen, långsamt. " + _no_greeting(again_sv), "No problem! I'll say it again, slowly. " + _no_greeting(again_en))
		st["pending"] = r["before"]
	elif k == "meaning":
		var word: String = str(m["word"])
		var gloss: Dictionary = ctx.get("glossary", {})
		if fold(word) in gloss:
			_say(r, "«" + word + "» betyder «" + str(gloss[fold(word)]) + "» på engelska.", "“" + word + "” means “" + str(gloss[fold(word)]) + "” in English.")
		else:
			_say(r, "Hm, «" + word + "»... Det kan jag inte förklara. " + _sfi_sv(ctx), "Hm, “" + word + "”... I can't explain that. " + _sfi_en(ctx))
		r["keep_last"] = true  # the dictionary answer is not what "Vad sa du?" repeats (0.9.67)
		st["pending"] = r["before"]
	elif k == "how_say":
		var en_word: String = str(m["word"])
		var back_gloss: Dictionary = ctx.get("en_sv", {})
		if en_word in back_gloss:
			_say(r, "«" + en_word + "» heter «" + str(back_gloss[en_word]) + "» på svenska.", "“" + en_word + "” is “" + str(back_gloss[en_word]) + "” in Swedish.")
		elif en_word in GREET_EN:
			_say(r, "«" + en_word + "» heter «" + str(GREET_EN[en_word]) + "» på svenska.", "“" + en_word + "” is “" + str(GREET_EN[en_word]) + "” in Swedish.")
		else:
			_say(r, "Hm, det vet jag inte. " + _sfi_sv(ctx), "Hm, I don't know. " + _sfi_en(ctx))
		r["keep_last"] = true  # the dictionary answer is not what "Vad sa du?" repeats (0.9.67)
		st["pending"] = r["before"]
	elif k == "english":
		_say(r, "Lite. Men vi pratar svenska, det går bra! Jag pratar långsamt.", "A little. But let's speak Swedish, you're doing fine! I'll speak slowly.")
		r["effects"].append({"type": "slow"})
	elif k == "maybe":
		_ask(r, 10, "Menar du «" + str(m["word"]) + "»?", "Do you mean “" + str(m["word"]) + "”?", {"t": "confirm", "moves": m["moves"]})
	elif k == "not_sold_town":
		_not_sold_town(m, st, ctx, r)
	elif k == "ticket_offer":
		_ticket_offer(m, st, ctx, r)
	elif k == "buy":
		r["keep_all"] = true  # a purchase always names what was bought, so its sentences are not dropped as repeats (0.9.91)
		_buy(m["items"], st, ctx, r)
	elif k == "price":
		_price(m["items"], st, ctx, r)
	elif k == "where" or k == "have":
		_where(m["items"], k, st, ctx, r)
	elif k == "category":
		_shop_category(ctx, r, st)
	elif k == "absent":
		_shop_absent(ctx, r, st)
	elif k == "elsewhere":
		var item: Dictionary = m["items"][0]["p"]
		var spot: Array = ELSEWHERE.get(str(item["cat"]), ["Det köper du i en annan butik.", "You buy that at another shop."])
		r["business"] = true
		# Someone who sells nothing here says where to go, not "I don't have that here" (0.9.67)
		if bool(ctx.get("at_work", false)):
			_say(r, "Det har jag tyvärr inte här. " + str(spot[0]), "Sorry, I don't have that here. " + str(spot[1]))
		else:
			_say(r, str(spot[0]), str(spot[1]))
	elif k == "where_else":
		r["business"] = true
		if str(ctx.get("service", "")) == "hospital":
			_say(r, "Det har vi inte här. Fråga på apoteket!", "We don't have that here. Ask at the pharmacy!")
		else:
			_say(r, "Det säljer vi inte här. Fråga någon på torget!", "We don't sell that here. Ask someone in the square!")
	elif k == "gym_info":
		r["answered"] = true
		_say(r, str(m["sv"]), str(m["en"]))
		# The card is offered again, unless the last reply already offered it (round 33)
		if not ("köpa ett" in str(st.get("last_question_sv", ""))):
			_member(st, ctx, r, "")
	elif k == "recommend":
		r["business"] = true
		var pick: Dictionary = ctx["products"][0]
		_say(r, "Prova " + str(pick["def"]) + "! Det är gott.", "Try the " + str(pick["name_en"]) + "! It's good.")
	elif k == "menu" or k == "buy_what":
		_menu(k, st, ctx, r)
	elif k == "pay":
		var basket: Array = ctx.get("basket", [])
		if at_work and len(basket) > 0:
			_checkout(st, ctx, r)
		elif at_work:
			if int(st["bought"]) > 0:
				_card_reply(r, str(m.get("m", "")), 0)
			else:
				_card_reply(r, str(m.get("m", "")), 1)
		else:
			_card_reply(r, str(m.get("m", "")), 2)
	elif k == "work":
		_work(st, ctx, r)
	elif k == "member":
		_member(st, ctx, r, str(m.get("intro", "")))
	elif k == "haircut_price":
		r["business"] = true
		_say(r, "En klippning kostar " + str(int(ctx.get("haircut_price", 550))) + " kronor.", "A haircut costs " + str(int(ctx.get("haircut_price", 550))) + " kronor.")
	elif k == "haircut":
		r["business"] = true
		if str(ctx.get("service", "")) != "salon":
			_say(r, "Klippa håret? Det gör du hos frisören vid torget.", "A haircut? You get that at the hairdresser's by the square.")
		elif not bool(ctx.get("at_work", false)):
			_come_in(ctx, r)
		elif "seat" in st["asked"]:
			_say(r, "Bra, då börjar vi! Välj en frisyr i fönstret.", "Good, then we'll start! Choose a style in the window.")
		else:
			st["asked"]["seat"] = true
			_say(r, "Javisst! Sätt dig i stolen vid spegeln, så börjar vi.", "Of course! Sit down in the chair by the mirror and we'll start.")
			r["tip"] = "Walk to a chair by a mirror and press E. A window opens: choose your style, then press the button to have your hair cut (550 kr)."
	elif k == "todo":
		var job_state: String = str(ctx.get("work", "none"))
		var said_now: String = str(st.get("said", ""))
		if said_now == "child":
			_say(r, "Vila och drick mycket vatten. Kom tillbaka hit om det blir värre.", "Let them rest and drink plenty of water. Come back here if it gets worse.")
		elif said_now == "homework":
			_say(r, "Gör den hemma ikväll. Imorgon kan du fråga mig!", "Do it at home tonight. Tomorrow you can ask me!")
		elif job_state == "busy":
			_say(r, "Lyssna på mig, så säger jag det igen.", "Listen to me and I'll say it again.")
		elif job_state == "ok" and bool(ctx.get("at_work", false)):
			r["business"] = true
			_ask(r, 8, "Du kan hjälpa mig här! Du får " + str(int(ctx.get("pay", 80))) + " kronor för ett pass. Vill du börja nu?",
				"You can help me here! You get " + str(int(ctx.get("pay", 80))) + " kronor for a shift. Do you want to start now?", {"t": "work"})
		elif job_state != "none" and bool(ctx.get("at_work", false)):
			_work(st, ctx, r)
		elif bool(ctx.get("at_work", false)) and len(ctx.get("products", [])) > 0:
			_menu("menu", st, ctx, r)
		else:
			_say(r, "Du kan gå runt i stan och prata med folk. Det är bra för din svenska!", "You can walk around town and talk to people. That's good for your Swedish!")
	elif k == "help":
		if mood == "grumpy":
			_ask(r, 5, "Ja, vad behöver du?", "Yes, what do you need?", {"t": "what"})
		else:
			_ask(r, 5, "Javisst! Vad behöver du hjälp med?", "Of course! What do you need help with?", {"t": "what"})
		# A hint, not a lesson (0.9.73): the first time the goal of the place, the second time a sentence to try
		var asked_before: int = int(st.get("helps", 0))
		st["helps"] = asked_before + 1
		var level: int = int(ctx.get("tutor", {}).get("level", 2))
		r["tip"] = _hint(ctx.get("scene", {}), asked_before, level)
	elif k == "spell":
		r["answered"] = true
		var spelled: String = _spelled(str(m["word"]))
		_say(r, "Det stavas " + spelled + ".", "It's spelled " + spelled + ".")
	elif k == "statement":
		r["answered"] = true
		_say(r, str(m["sv"]), str(m["en"]))
		if str(m.get("tag", "")) != "":
			st["said"] = str(m["tag"])
		if str(m.get("q_sv", "")) != "":
			var st_q_pending: Dictionary = {}
			if str(m.get("qt", "")) != "":
				st_q_pending = {"t": str(m["qt"])}
			_ask(r, 2, str(m["q_sv"]), str(m["q_en"]), st_q_pending)
	elif k == "opinion_q" or k == "topic":
		var t: Dictionary = m["topic"]
		if len(t) > 0:
			st["last_topic"] = str(t["sv"])
			_say(r, str(t["sv"]), str(t["en"]))
		elif mood == "grumpy":
			_say(r, "Nja. Inte så mycket.", "Well. Not that much.")
		else:
			_say(r, "Ja, det gillar jag!", "Yes, I like that!")
	elif k == "me_from":
		st["told"]["from"] = true
		_origin_reply(r, str(m["place"]), true)
	elif k == "me_live":
		st["told"]["live"] = true
		if fold(str(m.get("t", "")).to_lower()) == "har":
			_say(r, "Jaså, du bor här!", "Oh, so you live here!")
			_ask(r, 3, "Trivs du här?", "Do you like it here?", {"t": "q", "id": "d_like"})
		else:
			_echo_say(r, str(m.get("t", "")), "Jaha, {w}! Hur trivs du där?", "Oh, {w}! How do you like it there?", "Jaha, där! Hur trivs du där?", "Oh, there! How do you like it there?")
	elif k == "me_new":
		_say(r, "Välkommen till Solberga! Det är en fin liten stad.", "Welcome to Solberga! It's a lovely little town.")
	elif k == "me_learn":
		_say(r, "Vad bra! Du pratar redan bra svenska. Fortsätt så!", "Good for you! You already speak Swedish well. Keep going!")
	elif k == "me_hungry":
		if at_work and str(ctx.get("service", "")) in ["cafe", "food"]:
			_ask(r, 5, "Då har du kommit rätt! Vad vill du ha?", "Then you've come to the right place! What would you like?", {"t": "what"})
		else:
			_say(r, "Då ska du gå till konditoriet vid torget. De har goda bullar!", "Then you should go to the pastry shop on the square. They have good buns!")
	elif k == "me_thirsty":
		if at_work and str(ctx.get("service", "")) in ["cafe", "food"]:
			_ask(r, 5, "Då har du kommit rätt! Vad vill du dricka?", "Then you've come to the right place! What would you like to drink?", {"t": "what"})
		else:
			_say(r, "Köp något att dricka i mataffären eller på konditoriet.", "Buy something to drink at the grocery store or the pastry shop.")
	elif k == "me_tired":
		if not bool(r["sympathy"]):
			_say(r, "Oj då. Gå hem och vila lite!", "Oh dear. Go home and rest a little!")
	elif k == "me_job":
		st["told"]["work"] = true
		_receipt_job(str(m["v"]), r)
	elif k == "me_like":
		st["told"]["like"] = true
		var lt: Dictionary = m["topic"]
		if bool(m.get("love", false)):
			_say(r, "Oj! Vi känner inte varandra så väl än.", "Oh! We don't know each other that well yet.")
		elif len(lt) > 0:
			_say(r, "Jaså! " + str(lt["sv"]), "Really! " + str(lt["en"]))
		else:
			var verb_forms: Array = _verb_in(m)
			if len(verb_forms) > 0:
				_say(r, "Jaså, du gillar att " + str(verb_forms[0]) + "!", "Oh, you like to " + str(verb_forms[2]) + "!")
				_ask(r, 3, "Hur ofta " + str(verb_forms[1]) + " du?", "How often do you " + str(verb_forms[2]) + "?", {})
			else:
				_echo_say(r, str(m.get("t", "")), "Jaså, {w}! Varför tycker du om det?", "Oh, {w}! Why do you like it?", "Jaså, du gillar det! Varför då?", "Oh, you like that! Why is that?")
	elif k == "me_age":
		_say(r, "Jaha!", "I see!")
	elif k == "total":
		r["business"] = true
		if int(st["bought"]) > 0:
			var tot_txt: String = str(int(st.get("spent_total", 0)))
			_say(r, "Det blir " + tot_txt + " kronor.", "That comes to " + tot_txt + " kronor.")
		else:
			_say(r, "Säg vad du vill ha, så räknar jag ihop det.", "Tell me what you want, and I'll add it up.")
	elif k == "cheapest":
		r["business"] = true
		var cheap: Dictionary = {}
		for pr in ctx.get("products", []):
			if len(cheap) == 0 or int(pr["price"]) < int(cheap["price"]):
				cheap = pr
		if len(cheap) > 0:
			_say(r, "Det billigaste är " + str(cheap["say"]) + ", " + str(int(cheap["price"])) + " kronor.", "The cheapest is " + str(cheap["name_en"]) + ", " + str(int(cheap["price"])) + " kronor.")
			_ask(r, 4, "Vad vill du ha?", "What would you like?", {"t": "what"})
	elif k == "done":
		_pre_close(st, ctx, r)
		r["close"] = true
	elif k == "thanks":
		if bool(st["closing"]):
			_say(r, "Tack själv! Hej då!", "Thank you! Goodbye!")
			r["close"] = true
		elif mood == "grumpy":
			_say(r, "Ja, ja.", "Yeah, yeah.")
		else:
			if int(st["bought"]) > 0:
				_say(r, "Varsågod!", "You're welcome!")
			else:
				_say(r, "Ingen orsak!", "Don't mention it!")
	elif k == "same":
		_say(r, "Tack!", "Thanks!")
		if bool(st["closing"]):
			r["close"] = true
	elif k == "sorry":
		if bool(r["solo"]):
			_say(r, "Ingen fara!", "No problem!")
	elif k == "meet":
		if mood == "grumpy":
			_say(r, "Jaha. Ja.", "I see. Yes.")
		else:
			_say(r, "Detsamma!", "Likewise!")
	elif k == "nice":
		if mood == "grumpy":
			_say(r, "Hm. Tack.", "Hm. Thanks.")
		else:
			_say(r, "Tack, vad snällt!", "Thank you, how kind!")
	elif k == "bye":
		if int(st["bought"]) == 0:
			_callback(st, mood, r)
		if int(st["bought"]) > 0 and mood != "grumpy":
			_say(r, "Tack och hej då! Välkommen åter!", "Thanks and goodbye! Come again!")
		elif mood == "grumpy":
			_say(r, "Hej då.", "Bye.")
		elif mood == "chatty":
			_say(r, "Hej då! Ha det så bra! Vi ses snart!", "Bye! Take care! See you soon!")
		else:
			_say(r, "Hej då! Vi ses!", "Bye! See you!")
		r["close"] = true
	elif k == "leaving":
		_callback(st, mood, r)
		if mood == "grumpy":
			_say(r, "Okej. Hej då.", "Okay. Bye.")
		elif bool(ctx.get("at_work", false)) and len(ctx.get("products", [])) > 0:
			_say(r, "Okej! Ha en fin dag! Hej då!", "Okay! Have a nice day! Goodbye!")
		else:
			_say(r, "Okej! Trevligt att prata med dig. Hej då!", "Okay! Nice talking to you. Goodbye!")
		r["close"] = true
	elif k == "yes" or k == "ack":
		if bool(st["closing"]):
			_say(r, "Hej då!", "Goodbye!")
			r["close"] = true
		else:
			r["acked"] = true
	elif k == "no":
		if bool(st["closing"]):
			_say(r, "Hej då!", "Goodbye!")
			r["close"] = true
		else:
			_say(r, "Okej.", "Okay.")
	elif k == "lim":
		# A limited answer ("Bara cykel"): the talk answers the limit it names, and the question stays answered (round 27)
		var said: Dictionary = ContextReply.reply(str(m["kind"]), str(m["detail"]))
		_say(r, str(said["sv"]), str(said["en"]))
	elif k == "state" and not bool(st["closing"]):
		_receipt_how(str(m["v"]), ctx, r)
		st["told"]["how"] = true


## The counter sells no tickets to this town; it sells only Uppsala C, and offers that ticket (0.9.68).
static func _not_sold_town(m: Dictionary, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	var place: String = str(m["place"])
	_say(r, "Till " + place + " har vi inga biljetter här.", "We don't have tickets to " + place + " here.")
	var items: Array = m.get("items", [])
	if len(items) > 0:
		# "Hur mycket kostar det?" after the offer is the price of this ticket (round 33)
		st["last_product"] = str(items[0]["p"]["id"])
		_ask(r, 5, "Vill du köpa en biljett till Uppsala C?", "Would you like to buy a ticket to Uppsala C?", {"t": "confirm", "moves": [{"k": "buy", "items": [items[0]]}], "no_sv": "Okej, säg till om du ändrar dig!", "no_en": "Okay, let me know if you change your mind!"})

## At the counter, a travel wish or "tur och retur" gets the ticket offered, with the price (0.9.68).
static func _ticket_offer(m: Dictionary, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	var items: Array = m["items"]
	if len(items) == 0:
		return
	var p: Dictionary = items[0]["p"]
	if bool(m.get("retur", false)):
		_say(r, "Tur och retur har vi inte, bara enkelbiljetter.", "We don't have return tickets, only single ones.")
	else:
		_say(r, "Då behöver du en biljett!", "Then you need a ticket!")
	_say(r, _cap(str(p["say"])) + " kostar " + str(int(p["price"])) + " kronor.", _cap(str(p["name_en"])) + " costs " + str(int(p["price"])) + " kronor.")
	_ask(r, 6, "Vill du ha den?", "Would you like it?", {"t": "confirm", "moves": [{"k": "buy", "items": [items[0]]}], "no_sv": "Okej, säg till om du ändrar dig!", "no_en": "Okay, let me know if you change your mind!"})

static func _buy(items: Array, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	var mood: String = str(ctx.get("mood", "kind"))
	if not bool(ctx.get("at_work", false)):
		_come_in_items(items, ctx, r)
		return
	if bool(st["closing"]) and len(items) > 0:
		# The talk is closing: a purchase said after "Nej, tack" is not made a second time (0.9.91)
		return
	if len(items) > 0 and bool(items[0]["amb"]):
		var options: Array = []
		for it in items:
			options.append(it["p"])
		var hi: Array = _turn_pick(st, [["Javisst!", "Of course!"], ["Absolut!", "Absolutely!"], ["Ja, gärna!", "Yes, gladly!"]])
		_ask(r, 9, str(hi[0]) + " Vilken vill du ha? " + _priced_list(options) + ".", str(hi[1]) + " Which one would you like? " + _priced_list_en(options) + ".",
			{"t": "choose", "options": options, "qty": 1, "tries": 0})
		return
	var total: int = 0
	var names: Array = []
	var names_en: Array = []
	var owned: Array = ctx.get("owned", [])
	for it in items:
		var p: Dictionary = it["p"]
		var qty: int = int(it["qty"])
		if str(p["id"]) in owned:
			_say(r, _cap(str(p["say"])) + "? Den har du redan!", _cap(str(p["name_en"])) + "? You already have that!")
			return
		total += int(p["price"]) * qty
		names.append(_counted(p, qty))
		names_en.append(_counted_en(p, qty))
	var money: int = int(ctx.get("kronor", 0)) - int(r["spent"])
	if total > money:
		_say(r, "Oj, " + _and_list(names) + " kostar " + str(total) + " kronor, men du har bara " + str(money) + " kronor. Tyvärr!",
			"Oh, " + _and_list_en(names_en) + " costs " + str(total) + " kronor, but you only have " + str(money) + ". Sorry!")
		var alt: Dictionary = _cheaper(items, money, ctx)
		if len(alt) > 0:
			_ask(r, 6, "Vill du ha " + _counted(alt, 1) + " för " + str(alt["price"]) + " kronor i stället?",
				"Would you like the " + str(alt["name_en"]) + " for " + str(alt["price"]) + " kronor instead?",
				{"t": "confirm", "moves": [{"k": "buy", "items": [{"p": alt, "qty": 1, "amb": false}]}],
				"no_sv": "Okej. Vad vill du ha då?", "no_en": "Okay. What would you like, then?"})
		return
	for it in items:
		var p2: Dictionary = it["p"]
		r["effects"].append({"type": "buy", "cat": str(p2["cat"]), "id": str(p2["id"]), "qty": int(it["qty"])})
		st["last_product"] = str(p2["id"])
	r["spent"] = int(r["spent"]) + total
	st["spent_total"] = int(st.get("spent_total", 0)) + total
	st["bought"] = int(st["bought"]) + 1
	var tail: Array = _turn_pick(st, [["Varsågod!", "Here you go!"], ["Här har du!", "There you are!"], ["Där har du!", "Here you are!"]])
	var tail_sv: String = str(tail[0])
	var tail_en: String = str(tail[1])
	var cat: String = str(items[0]["p"]["cat"])
	if cat == "ticket":
		tail_sv = "Här är din biljett. Trevlig resa!"
		tail_en = "Here is your ticket. Have a nice trip!"
	elif cat == "food":
		tail_sv = "Varsågod! Jag lägger det i en påse åt dig."
		tail_en = "Here you go! I'll put it in a bag for you."
	var main_sv: String = _cap(_and_list(names)) + ". " + str(total) + " kronor."
	var main_en: String = _cap(_and_list_en(names_en)) + ". " + str(total) + " kronor."
	if mood != "grumpy":
		main_sv = _cap(_and_list(names)) + "! Det blir " + str(total) + " kronor."
		main_en = _cap(_and_list_en(names_en)) + "! That's " + str(total) + " kronor."
	_say(r, main_sv, main_en)
	# the ticket's "Här är din biljett" is news; the shop's "Varsågod!" and bag line are courtesy (0.9.84)
	if cat == "ticket":
		_say(r, tail_sv, tail_en)
	else:
		_extra(r, tail_sv, tail_en)
	if int(st["more_asked"]) < 2:
		_ask(r, 3, "Något annat?", "Anything else?", {"t": "more"})


static func _price(items: Array, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	var list: Array = items
	if len(list) == 0:
		var last: String = str(st["last_product"])
		for pr in ctx.get("products", []):
			if str(pr["id"]) == last:
				list = [{"p": pr, "qty": 1, "amb": false}]
	if len(list) == 0:
		if str(st["last_product"]) == "gymkort":
			_say(r, "Ett gymkort kostar " + str(int(ctx.get("member_price", 150))) + " kronor i veckan, som sagt.", "A gym card costs " + str(int(ctx.get("member_price", 150))) + " kronor a week, as I said.")
			# The price is said and the membership is offered again, so a yes after it is a yes to the card (0.9.91)
			_ask(r, 8, "Vill du köpa ett?", "Would you like to buy one?", {"t": "member"})
			return
		_ask(r, 5, "Vad vill du köpa? Då säger jag vad det kostar.", "What would you like to buy? Then I'll tell you the price.", {"t": "what"})
		return
	for it in list:
		var p: Dictionary = it["p"]
		st["last_product"] = str(p["id"])
		_say(r, _cap(str(p["say"])) + " kostar " + str(int(p["price"])) + " kronor.", _cap(str(p["name_en"])) + " costs " + str(int(p["price"])) + " kronor.")


static func _where(items: Array, k: String, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	if len(items) == 0:
		var all: Array = ctx.get("products", [])
		if len(all) == 0:
			_say(r, "Nej, tyvärr. Det har jag inte.", "No, sorry. I don't have that.")
		elif int(st.get("listed", 0)) == 0:
			st["listed"] = 1
			# Three things, not the whole shelf: a shopkeeper names a few items, not the list of everything (0.9.93)
			var some: Array = []
			for i in range(min(3, len(all))):
				some.append(all[i])
			_ask(r, 4, "Nej, tyvärr, det har vi inte. Vi har " + _name_list(some) + ". Vad vill du ha?", "No, sorry, we don't have that. We have " + _name_list_en(some) + ". What would you like?", {"t": "what"})
		else:
			_ask(r, 6, "Nej, tyvärr, det har vi inte. Vad vill du ha?", "No, sorry, we don't have that. What would you like?", {"t": "what"})
		return
	if not bool(ctx.get("at_work", false)):
		_come_in_items(items, ctx, r)
		return
	for it in items:
		var p: Dictionary = it["p"]
		st["last_product"] = str(p["id"])
		var where_sv: String = str(p.get("where_sv", ""))
		if where_sv != "":
			_say(r, ("Ja! " if k == "have" else "") + _cap(str(p.get("def", p["say"]))) + " finns " + where_sv + ".",
				("Yes! " if k == "have" else "") + "The " + str(p["name_en"]) + " is " + str(p.get("where_en", "")) + ".")
		else:
			_say(r, "Ja, det har vi! " + _cap(str(p["say"])) + " kostar " + str(int(p["price"])) + " kronor.",
				"Yes, we have that! " + _cap(str(p["name_en"])) + " costs " + str(int(p["price"])) + " kronor.")
	if str(items[0]["p"].get("where_sv", "")) != "":
		_say(r, "Ta det du vill ha och kom till kassan.", "Take what you want and come to the till.")
		_extra(r, "Eller säg vad du vill ha, så hämtar jag det.", "Or tell me what you want and I'll get it.")
	else:
		_ask(r, 3, "Vill du ha det?", "Would you like it?", {"t": "choose", "options": [items[0]["p"]], "qty": 1, "tries": 0})


static func _menu(k: String, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	var all: Array = ctx.get("products", [])
	if len(all) == 0:
		if str(ctx.get("service", "")) == "gym":
			if int(r["spent"]) == 0:
				_member(st, ctx, r, "")
		else:
			_say(r, "Jag säljer ingenting. Men det finns affärer vid torget och i staden.", "I don't sell anything. But there are shops on the square and in the city.")
		return
	if not bool(ctx.get("at_work", false)):
		_come_in(ctx, r)
		return
	if k == "buy_what":
		_ask(r, 6, "Javisst! Vad vill du ha? Vi har " + _name_list(all) + ".", "Of course! What would you like? We have " + _name_list_en(all) + ".", {"t": "what"})
	else:
		_ask(r, 6, "Vi har " + _name_list(all) + ". Vad vill du ha?", "We have " + _name_list_en(all) + ". What would you like?", {"t": "what"})


static func _work(st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	var state: String = str(ctx.get("work", "none"))
	if state == "none":
		_say(r, "Nej, tyvärr, jag har inget jobb åt dig. Fråga i butikerna och på kaféerna!", "No, sorry, I have no job for you. Ask in the shops and cafés!")
	elif not bool(ctx.get("at_work", false)):
		_come_in(ctx, r)
	elif state == "level":
		_say(r, "Inte än, tyvärr. Du behöver prata lite mer svenska först. Kom tillbaka senare!",
			"Not yet, sorry. You need to speak a little more Swedish first. Come back later! (This job needs level " + str(int(ctx.get("work_level", 2))) + ".)")
	elif state == "wait":
		_say(r, "Du har ju precis jobbat! Kom tillbaka om en stund.", "You've only just worked! Come back in a while.")
	elif state == "tired":
		_say(r, "Du ser trött ut. Gå hem och sov först.", "You look tired. Go home and sleep first.")
	elif state == "busy":
		_say(r, "Du jobbar ju redan! Gör klart det först.", "You're already working! Finish that first.")
	else:
		_ask(r, 8, "Ja, gärna! Jag behöver hjälp idag. Du får " + str(int(ctx.get("pay", 80))) + " kronor för ett pass. Vill du börja nu?",
			"Yes, gladly! I need help today. You get " + str(int(ctx.get("pay", 80))) + " kronor for a shift. Do you want to start now?", {"t": "work"})


static func _member(st: Dictionary, ctx: Dictionary, r: Dictionary, intro: String) -> void:
	r["business"] = true
	if str(ctx.get("service", "")) != "gym":
		_say(r, "Gymkort köper du på gymmet i parken.", "You buy a gym card at the gym in the park.")
	elif not bool(ctx.get("at_work", false)):
		_come_in(ctx, r)
	else:
		var days: int = int(ctx.get("member_days", 0))
		var lead_sv: String = ""
		var lead_en: String = ""
		if intro == "vill":
			lead_sv = "Kul att du vill träna! "
			lead_en = "Nice that you want to train! "
		elif intro == "kan":
			lead_sv = "Ja, visst! "
			lead_en = "Yes, of course! "
		if days > 0:
			lead_sv = "Du har redan ett kort i " + str(days) + " dagar till. "
			lead_en = "You already have a card for " + str(days) + " more days. "
		st["last_product"] = "gymkort"
		_ask(r, 8, lead_sv + "Ett gymkort kostar " + str(int(ctx.get("member_price", 150))) + " kronor i veckan. Vill du köpa ett?",
			lead_en + "A gym card costs " + str(int(ctx.get("member_price", 150))) + " kronor a week. Would you like to buy one?", {"t": "member"})


static func _sell_membership(st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	var price: int = int(ctx.get("member_price", 150))
	var money: int = int(ctx.get("kronor", 0)) - int(r["spent"])
	if money < price:
		_say(r, "Oj, det kostar " + str(price) + " kronor, men du har bara " + str(money) + " kronor. Tyvärr!",
			"Oh, it costs " + str(price) + " kronor, but you only have " + str(money) + ". Sorry!")
		return
	r["effects"].append({"type": "membership"})
	r["spent"] = int(r["spent"]) + price
	st["spent_total"] = int(st.get("spent_total", 0)) + price
	st["bought"] = int(st["bought"]) + 1
	_say(r, "Varsågod, här är ditt gymkort! Nu kan du träna här i sju dagar.", "Here is your gym card! Now you can work out here for seven days.")


## The till: what is in your basket, what it costs, and how you pay.
static func _checkout(st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	r["business"] = true
	var basket: Array = ctx.get("basket", [])
	var total: int = 0
	var names: Array = []
	var names_en: Array = []
	var seen: Array = []
	for b in basket:
		total += int(b["price"])
		if str(b["id"]) in seen:
			continue
		seen.append(str(b["id"]))
		var count: int = 0
		for other in basket:
			if str(other["id"]) == str(b["id"]):
				count += 1
		names.append(_counted(b, count))
		names_en.append(_counted_en(b, count))
	var money: int = int(ctx.get("kronor", 0))
	if total > money:
		_say(r, _cap(_and_list(names)) + ". Det blir " + str(total) + " kronor, men du har bara " + str(money) + " kronor. Lägg tillbaka något, tack.",
			_cap(_and_list_en(names_en)) + ". That's " + str(total) + " kronor, but you only have " + str(money) + ". Please put something back.")
		return
	_ask(r, 9, _cap(_and_list(names)) + ". Det blir " + str(total) + " kronor. Betalar du med kort eller kontant?",
		_cap(_and_list_en(names_en)) + ". That's " + str(total) + " kronor. Are you paying by card or cash?", {"t": "pay"})


## The helpers for card or cash (0.9.75). A move says "card", "cash" or "" (neither was said).
## f is the segment's word list, as _detect has it (0.9.76: it was declared as a String, which Godot rejects at
## the call in _detect). Each word is checked for the stem, as the String version checked the whole text.
static func _pay_method(f: Array) -> String:
	for w in f:
		if "kontant" in str(w):
			return "cash"
	for w in f:
		if "kort" in str(w):
			return "card"
	return ""


## No method named at the till: ask again, with both options named.
static func _ask_method(r: Dictionary) -> void:
	_ask(r, 9, "Med kort eller kontant?", "By card or cash?", {"t": "pay"})


## Turn at the till: pay by the method named, or ask again when none was named.
static func _pay_turn(st: Dictionary, ctx: Dictionary, r: Dictionary, method: String) -> void:
	if method == "":
		_ask_method(r)
	else:
		_pay_basket(st, ctx, r, method)


## What the till says when asked about card or cash, before anything is bought (0.9.75).
## mode 0: you have bought something already; 1: at the till, nothing bought yet; 2: not at a till.
static func _card_reply(r: Dictionary, method: String, mode: int) -> void:
	var cash: bool = method == "cash"
	if mode == 0:
		if cash:
			_say(r, "Ja, det går bra med kontanter!", "Yes, cash is fine!")
		else:
			_say(r, "Ja, det går bra med kort!", "Yes, cards are fine!")
	elif mode == 1:
		if cash:
			_say(r, "Ja, du kan betala med kontanter. Vad vill du köpa?", "Yes, you can pay in cash. What would you like to buy?")
		else:
			_say(r, "Ja, du kan betala med kort. Vad vill du köpa?", "Yes, you can pay by card. What would you like to buy?")
	elif cash:
		_say(r, "Kontanter går bra, men kort går nästan överallt i Sverige.", "Cash is fine, but cards work almost everywhere in Sweden.")
	else:
		_say(r, "Kort går bra nästan överallt i Sverige.", "Cards work almost everywhere in Sweden.")


## The reply once you have paid: the same receipt, with the method named (0.9.75).
static func _paid_reply(r: Dictionary, method: String) -> void:
	if method == "cash":
		_say(r, "Tack för kontanterna! Här är ditt kvitto.", "Thank you for the cash! Here is your receipt.")
	else:
		_say(r, "Tack! Här är ditt kvitto.", "Thank you! Here is your receipt.")


static func _pay_basket(st: Dictionary, ctx: Dictionary, r: Dictionary, method: String = "card") -> void:
	r["business"] = true
	r["effects"].append({"type": "pay_basket", "method": method})
	st["bought"] = int(st["bought"]) + 1
	_paid_reply(r, method)
	_ask(r, 3, "Något annat?", "Anything else?", {"t": "more"})


## You asked for something the person only does at their place of work.
static func _come_in(ctx: Dictionary, r: Dictionary) -> void:
	_come_in_say(r, "Javisst! Kom in, så hjälper jag dig.", "Of course! Come inside and I'll help you.")


## Words that end a phrase in an order (round 23): "en kaffe och en fisk" has two phrases, "kaffe" and "fisk".
const ORDER_BREAKS: Array = ["och", "med", "tack", "eller", "i", "for", "ja", "nej", "bara", "just", "har", "vill", "kan", "far", "fa", "ska", "da", "nu", "ju", "pa", "ar", "sa", "istallet", "anda", "vanta"]


## Some of an order is sold here and some is not (round 23). Each part that is not sold here is answered as it would be on its
## own: a thing sold at another shop gets that shop's line (elsewhere), and a word the talk does not know is said back as not
## caught, never guessed at. It is called only for a buy move, so it reads the items after "en" or "ett" in an order.
## An item this place does not stock, named on its own ("Och ett bröd."): the line for where it is sold (round 32).
static func _unstocked_only(f: Array, ctx: Dictionary) -> Array:
	var here: Array = ctx.get("products", [])
	var missing: Array = []
	for it in find_products(f, ctx.get("all_products", [])):
		if not _same_product(it, here):
			missing.append(it)
	return _missing_moves(missing)


static func _order_parts(f: Array, ctx: Dictionary, out: Array) -> void:
	var here: Array = ctx.get("products", [])
	var missing: Array = []
	for it in find_products(f, ctx.get("all_products", [])):
		# "En kaffe med mjölk" is a drink with milk, not milk to buy here (0.9.91)
		if str(it["p"]["id"]) == "mjolk" and "med" in f and _any(f, ["kaffe", "te", "choklad"]):
			continue
		if not _same_product(it, here):
			missing.append(it)
	for m in _missing_moves(missing):
		out.append(m)
	for w in _unsold_words(f, here, ctx.get("all_products", [])):
		out.append({"k": "missed", "t": w})


## What to say about items this place does not stock (round 23). Most items are on some shop's shelves, so they get that shop's
## line (elsewhere). A restaurant item (flagged in life.json) is on no shop's shelves, so it gets "not here" and no shop: the
## elsewhere line for its section would name this very café.
static func _missing_moves(found: Array) -> Array:
	var away: Array = []
	var out: Array = []
	for it in found:
		if bool(it["p"].get("restaurant", false)):
			out.append({"k": "unstocked", "p": it["p"]})
		else:
			away.append(it)
	if len(away) > 0:
		out.insert(0, {"k": "elsewhere", "items": away})
	return out


## True when the match (from find_products) is one of the products in the list, by product id (round 23).
static func _same_product(it: Dictionary, products: Array) -> bool:
	for p in products:
		if str(p["id"]) == str(it["p"]["id"]):
			return true
	return false


## The head word of each phrase after "en" or "ett" that is not a product here or anywhere (round 23). A phrase runs to the next
## break word, and its head is the last word before that break: "en stor fisk" has the head "fisk", and "en stor kaffe" has none.
static func _unsold_words(f: Array, here: Array, all: Array) -> Array:
	var out: Array = []
	for i in range(len(f)):
		if str(f[i]) != "en" and str(f[i]) != "ett":
			continue
		var head: String = ""
		var j: int = i + 1
		while j < len(f) and not (str(f[j]) in ORDER_BREAKS):
			if str(f[j]) != "ocksa" and str(f[j]) != "till":
				head = str(f[j])
			j += 1
		if head == "" or len(find_products([head], here)) > 0 or len(find_products([head], all)) > 0:
			continue
		if not (head in out):
			out.append(head)
	return out


## Where the things a place sells are, for a reply given outside it (round 22). Only the services a talk in the street can
## name, under the keys ELSEWHERE uses for them (cafe, food, bike). Any other service keeps the general line.
const INSIDE_SV: Dictionary = {"cafe": "konditoriet", "food": "mataffären", "bike": "cykelbutiken"}
const INSIDE_EN: Dictionary = {"cafe": "the pastry shop", "food": "the grocery store", "bike": "the bicycle shop"}


## You asked for something this place sells, outside it (round 22): the person says where it is inside, and asks you to come
## in. "Javisst! Det har vi inne i konditoriet. Kom in, så hjälper jag dig." It names the thing's place, so it is not the
## shop's general line (which stays for the other replies and for a service with no name here).
static func _come_in_items(items: Array, ctx: Dictionary, r: Dictionary) -> void:
	var service: String = str(ctx.get("service", ""))
	if len(items) == 0 or not (service in INSIDE_SV):
		_come_in(ctx, r)
		return
	var sv_det: String = "Det har vi" if len(items) == 1 else "De här har vi"
	var en_det: String = "We have that" if len(items) == 1 else "We have those"
	_come_in_say(r, "Javisst! " + sv_det + " inne i " + str(INSIDE_SV[service]) + ". Kom in, så hjälper jag dig.",
		"Of course! " + en_det + " inside " + str(INSIDE_EN[service]) + ". Come inside and I'll help you.")


## Says the come-in line once per reply (the guard is on the reply record, which is new each turn), with the tip on how to
## get inside (round 22: split out of _come_in).
static func _come_in_say(r: Dictionary, sv: String, en: String) -> void:
	if int(r["came_in"]) > 0:
		return
	r["came_in"] = 1
	_say(r, sv, en)
	r["tip"] = "They help you inside their workplace. Walk to the door behind them and press F, then talk to them again."


## "Okej! Ha en bra dag!": the talk may end now (the goodbye comes next).
static func _pre_close(st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	st["closing"] = true
	if str(ctx.get("mood", "kind")) == "grumpy":
		_say(r, "Okej. Hej då.", "Okay. Bye.")
	elif int(st["bought"]) > 0:
		_say(r, "Okej! Tack så mycket. Ha en bra dag!", "Okay! Thank you very much. Have a nice day!")
	else:
		_say(r, "Okej! Ha en bra dag!", "Okay! Have a nice day!")


## The English for a pet the learner has: "a cat", not the Swedish words (0.9.91)
static func _have_en(f: Array, obj: String) -> String:
	var table: Dictionary = {"katt": "a cat", "katter": "cats", "hund": "a dog", "hundar": "dogs", "kanin": "a rabbit", "kaniner": "rabbits", "fagel": "a bird", "faglar": "birds", "hast": "a horse", "hastar": "horses", "djur": "an animal", "syster": "a sister", "bror": "a brother", "bil": "a car", "cykel": "a bike", "hus": "a house", "syskon": "siblings", "barn": "children"}
	for w in f:
		if str(w) in table:
			return str(table[str(w)])
	return obj


## The letters of a word, in capitals with dashes: "lisa" is "L-I-S-A" (0.9.91)
static func _spelled(w: String) -> String:
	var parts: Array = []
	for ch in w:
		parts.append(str(ch).to_upper())
	return _join(parts, "-")


## What the person says to your answer to "Hur mår du?".
static func _receipt_how(v: String, ctx: Dictionary, r: Dictionary) -> void:
	var mood: String = str(ctx.get("mood", "kind"))
	r["social"] = true
	if v == "neg":
		r["sympathy"] = true
		_say(r, "Åh nej. Jag hoppas att det blir bättre snart.", "Oh no. I hope it gets better soon.")
		_ask(r, 3, "Vad har hänt?", "What happened?", {"t": "happened"})
	elif v == "mid":
		_say(r, "Okej. Sådana dagar finns.", "Okay. There are days like that.")
	elif mood == "grumpy":
		_say(r, "Jaha. Bra.", "I see. Good.")
	else:
		_say(r, "Vad bra! Det gläder mig.", "Good! I'm glad to hear it.")


static func _receipt_job(v: String, r: Dictionary) -> void:
	if v == "study":
		_say(r, "Jaha, du pluggar! Lycka till.", "Oh, you study! Good luck.")
	elif v == "none":
		_say(r, "Okej. Det finns jobb här i stan. Fråga i butikerna och på kaféerna!", "Okay. There is work here in town. Ask in the shops and cafés!")
	else:
		_say(r, "Jaha! Det låter intressant.", "I see! That sounds interesting.")


## What the person says to your answer to one of their own questions.
static func _receipt(id: String, m: Dictionary, st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	var k: String = str(m["k"])
	var f: Array = words(str(m.get("t", "")))
	r["social"] = true
	st["told"][_told_key(id.replace("r_", "").replace("d_", ""))] = true
	if k == "me_like" and not (id in ["d_free", "r_like"]):
		_handle(m, st, ctx, r)
		return
	# "Jag jobbar på ett kontor" to "Var kommer du ifrån?": it gets its own answer, and the question is left (0.9.67)
	if k in ["me_job", "me_learn", "me_new", "me_hungry", "me_thirsty", "me_tired", "me_age"] or (k == "topic" and not (id in ["d_free", "r_like"])):
		_handle(m, st, ctx, r)
		return
	if id == "r_name":
		if k == "intro":
			_handle(m, st, ctx, r)
		elif k == "unknown" or k == "ack" or k == "yes" or k == "no":
			# Not a name: ask once more, then let the talk move on (0.9.67). It used to say "What do you mean by ...?"
			if not ("r_name_again" in st["asked"]):
				st["asked"]["r_name_again"] = true
				var said_sv: String = "Förlåt, vad heter du?"
				var said_en: String = "Sorry, what's your name?"
				if k == "unknown" and "?" in str(m.get("t", "")):
					# A question that is not a name is not a failed name: it is answered, then the name is asked (0.9.89, 0.9.92).
					# A question about the world says it does not know, then asks the name (0.9.89)
					said_sv = "Hmm, det vet jag inte säkert. Vad heter du?"
					said_en = "Hmm, I'm not sure about that. What's your name?"
					var qa: Array = _natural_fallback(str(m.get("t", "")), true, false)
					if len(qa) > 0 and "?" in str(qa[0]):
						_say(r, str(qa[0]), str(qa[1]))
						said_sv = ""
					elif len(qa) > 0:
						said_sv = str(qa[0]) + " Vad heter du?"
						said_en = str(qa[1]) + " What's your name?"
				elif k == "unknown":
					# A statement with its own reaction (0.9.92): the reaction, then the name if the reaction asks nothing
					var sa: Array = _natural_fallback(str(m.get("t", "")), false, false)
					if len(sa) == 0:
						sa = ["Förlåt, vad heter du?", "Sorry, what's your name?"]
						said_sv = str(sa[0])
						said_en = str(sa[1])
					elif "?" in str(sa[0]):
						_say(r, str(sa[0]), str(sa[1]))
						said_sv = ""
					elif len(sa) > 0:
						said_sv = str(sa[0]) + " Vad heter du förresten?"
						said_en = str(sa[1]) + " What's your name, by the way?"
				if said_sv != "":
					_ask(r, 4, said_sv, said_en, {"t": "q", "id": "r_name"})
		else:
			# Something else was said (a topic, a like, a trip): it gets its own answer, and the name is left (0.9.67)
			_handle(m, st, ctx, r)
	elif id == "d_from" or id == "r_from":
		if k == "me_from":
			_handle(m, st, ctx, r)
		elif k == "me_live" and fold(str(m.get("t", "")).to_lower()) == "har":
			# "Jag bor här" answers where you are from with where you live now, so the talk asks again (0.9.69)
			_say(r, "Jaså, du bor här nu!", "Oh, so you live here now!")
			_ask(r, 3, "Var kommer du ifrån, från början?", "Where are you from originally?", {"t": "q", "id": "d_from"})
		elif k == "yes" or k == "no":
			# "Ja" is not a place: the talk asks which country or town (0.9.95)
			_say(r, "Från vilket land eller vilken stad?", "From which country or town?")
		elif k == "unknown" and len(f) <= 4 and _any_word(f, ["later", "bra", "tack", "okej", "den", "det"]):
			# "Den låter bra. Tack!" is not a place: the talk agrees, and asks again (round 33)
			_say(r, "Ja, det låter bra!", "Yes, that sounds good!")
			_ask(r, 3, "Var kommer du ifrån?", "Where are you from?", {"t": "q", "id": "d_from"})
		elif len(f) > 0 and len(f) <= 3 and k == "unknown" and not _any_word(f, ["var", "vad", "hur", "vart", "vem", "du", "jag"]):
			# A short reply that is a question is not a place (0.9.38): "Var jobbar du?" was taken as "från Var jobbar du"
			var place: String = _cap(_raw_after("x " + str(m.get("t", "")), ["x"], ["fran", "ifran", "jag", "kommer", "ar"]))
			_origin_reply(r, place, true)
		elif "?" in str(m.get("t", "")):
			# A question asked while the talk waits for the place: it is answered, and the place is asked again (0.9.92)
			_answer_aside(r, str(m.get("t", "")), "Var kommer du ifrån?", "Where are you from?", {"t": "q", "id": "d_from"}, 3)
		else:
			var from_nat: Array = _natural_fallback(str(m.get("t", "")), false, false)
			if len(from_nat) > 0:
				_say(r, str(from_nat[0]), str(from_nat[1]))
			else:
				_echo_say(r, str(m.get("t", "")), "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Hur då? Berätta mer!", "How so? Tell me more!")
	elif id == "d_like":
		if k == "no" or (k == "state" and str(m.get("v", "")) == "neg"):
			_say(r, "Åh. Det blir bättre, ska du se!", "Oh. It gets better, you'll see!")
		elif k == "yes" or k == "ack" or k == "state":
			_say(r, "Vad roligt! Jag trivs också här.", "How nice! I like it here too.")
		elif "?" in str(m.get("t", "")):
			# A question asked while the talk waits for what the learner likes: it is answered, and the question is asked again (0.9.92)
			_answer_aside(r, str(m.get("t", "")), "Vad tycker du om?", "What do you like?", {"t": "q", "id": "d_like"}, 3)
		elif k == "me_from" or k == "me_live":
			# "Från Thailand" or "Jag bor i Solberga" while the talk waits on the town: answered like any other origin or home (0.9.95)
			_handle(m, st, ctx, r)
		else:
			var like_nat: Array = _natural_fallback(str(m.get("t", "")), false, false)
			if len(like_nat) > 0:
				_say(r, str(like_nat[0]), str(like_nat[1]))
			else:
				_echo_say(r, str(m.get("t", "")), "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaha. Hur då?", "I see. How so?")
	elif id == "d_free" or id == "r_like":
		var t: Dictionary = m.get("topic", _topic(f))
		if len(t) > 0:
			_say(r, "Vad kul! " + str(t["sv"]), "How fun! " + str(t["en"]))
		else:
			_echo_say(r, str(m.get("t", "")), "Vad kul! Berätta mer om {w}!", "How fun! Tell me more about {w}!", "Vad kul! Berätta mer!", "How fun! Tell me more!")
	elif id == "d_long":
		# 0.9.48: "alltid" (always), "hela livet", "sedan barnsben" and the like are long stays. Short-stay
		# words are checked first, so "Jag är ny här" is not taken for a long time because of "är".
		if _any(f, ["ny", "nyss", "precis", "idag", "imorse", "vecka", "veckor", "manad", "manader"]):
			_say(r, "Jaså! Då är du ganska ny här. Välkommen!", "Really! Then you're quite new here. Welcome!")
		elif _any(f, ["alltid", "hela", "lange", "manga", "sedan", "fodd", "barndom", "evig"]) or ("ar" in f and not ("ett" in f)):
			_say(r, "Jaha, så länge! Då känner du stan.", "Oh, that long! Then you know the town.")
		else:
			_echo_say(r, str(m.get("t", "")), "Jaha, {w}? Berätta mer om det!", "Oh, {w}? Tell me more about it!", "Jaha. Berätta mer!", "I see. Tell me more!")
	elif id == "d_swedish":
		if k == "unknown":
			_echo_say(r, str(m.get("t", "")), "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaha. Berätta mer!", "I see. Tell me more!")
		elif k == "no" or _any(f, NEG_WORDS) or _ph(f, "inte sa bra"):
			_say(r, "Svenska är svårt, men du pratar bra! Fortsätt så.", "Swedish is hard, but you speak well! Keep going.")
		else:
			_say(r, "Det märks! Du pratar bra.", "It shows! You speak well.")
	elif id == "d_place":
		var pl: Dictionary = _place(f)
		if len(pl) > 0:
			_say(r, "Ja, där är det fint!", "Yes, it's nice there!")
		elif k == "no":
			_say(r, "Inte än? Gå till parken, den är fin.", "Not yet? Go to the park, it's lovely.")
		else:
			_echo_say(r, str(m.get("t", "")), "Jaha, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaha, det låter fint. Berätta mer!", "I see, that sounds nice. Tell me more!")
	elif id == "r_live":
		if "station" in f or "stationen" in f:
			_say(r, "Jaha, nära stationen! Då har du nära till tåget.", "Oh, near the station! Then the train is close.")
		else:
			_echo_say(r, str(m.get("t", "")), "Jaha, {w}! Hur trivs du där?", "Oh, {w}! How do you like it there?", "Jaha, där! Hur trivs du där?", "Oh, there! How do you like it there?")
	elif id == "r_work":
		if k == "me_job":
			_receipt_job(str(m["v"]), r)
		elif k == "no" or _ph(f, "jobbar inte") or _ph(f, "inget jobb"):
			_receipt_job("none", r)
		else:
			_receipt_job("work", r)
	else:
		_echo_say(r, str(m.get("t", "")), "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaha. Berätta mer!", "I see. Tell me more!")


## Nothing in the turn was understood: say so, offer a guess, then an example.
## True when what you said looks like English (two English words, or one in a very short turn).
static func is_english(text: String) -> bool:
	var f: Array = words(text)
	var hits: int = 0
	for w in f:
		if str(w) in ENGLISH:
			hits += 1
	return hits >= 2 or (hits == 1 and len(f) <= 2)


## Ways to ask for Swedish, used in turn so the same one is not said twice in a talk (0.9.83).
const ENGLISH_SAYS: Array = [["Förlåt, jag förstår inte. Kan du säga det på svenska?", "Sorry, I don't understand. Can you say it in Swedish?"], ["Hmm, det var engelska. Kan du säga det på svenska?", "Hmm, that was English. Can you say it in Swedish?"], ["Jag förstår bara svenska. Prova igen, på svenska?", "I only understand Swedish. Try again, in Swedish?"]]

## You spoke English: they ask for Swedish, and the note gives you the words.
static func _in_english(text: String, st: Dictionary, ctx: Dictionary, r: Dictionary, before: Dictionary) -> void:
	r["understood"] = false
	r["keep_last"] = true
	st["pending"] = before
	r["repair"] = true
	if str(ctx.get("mood", "kind")) == "grumpy":
		_say(r, "På svenska, tack.", "In Swedish, please.")
	else:
		var said_en: Array = _nth(st, "english_said", ENGLISH_SAYS)
		_say(r, str(said_en[0]), str(said_en[1]))
	var en_sv: Dictionary = ctx.get("en_sv", {})
	var hints: Array = []
	for w in words(text):
		var word: String = str(w)
		if word in en_sv and len(hints) < 3 and not (word in ["i", "a", "to", "is", "in"]):
			hints.append("«" + word + "» = «" + str(en_sv[word]) + "»")
	if len(hints) > 0:
		r["tip"] = "Try it in Swedish: " + _join(hints, ", ") + ". The buttons under the talk are things you can say."
	else:
		r["tip"] = "Try it in Swedish. The buttons under the talk are things you can say; «Hur säger man …?» asks for a word."


## Words that carry no topic, so a reply never echoes them (0.9.49). Folded, lower case.
const ECHO_SKIP: Array = ["jag", "du", "det", "den", "detta", "dessa", "och", "att", "som", "inte", "med", "for", "fran", "little",
	"pa", "har", "hade", "ar", "var", "vara", "men", "eller", "nu", "mig", "dig",
	"till", "hemma", "hem", "mitt", "hit", "dit", "komma", "kom", "hos", "ifran", "efter", "under", "genom", "utan", "mot", "vid", "han", "hon", "vi", "ni", "dom", "sig",
	"min", "din", "sin", "vad", "hur", "nar", "vem", "varfor", "kan", "ska", "vill", "gillar", "tycker", "alskar", "om",
	"mycket", "lite", "bara", "ocksa", "ganska", "valdigt", "verkligen", "jattemycket", "idag", "imorse", "igar",
	"ikvall", "alltid", "aldrig", "inget", "nagot", "nagon", "bor", "bott", "kommer", "fick", "blev", "gar", "gjorde",
	"finns", "skulle", "trivs", "tanker", "tror", "menar", "sager", "bra", "gott", "lagom", "okej", "dar",
	"allt", "alla", "allting", "sadan", "sadant", "annat", "riktigt", "prata", "pratar", "basta", "garna", "snart",
	"ibland", "kanske", "faktiskt", "jatte", "ocksa", "annars", "sen", "precis", "typ", "liksom",
	"varje", "somras", "vintern", "sommaren", "hosten", "varen", "morgonen", "kvallen", "natten", "dagen",
	"veckan", "manaden", "aret", "forra", "nasta", "redan", "dagligen",
	"tack", "tackar", "tusen", "varsagod", "hejdo", "hejsan", "snalla", "varit", "bott", "gjort", "istallet", "anda", "vanta", "annat", "langsamt"]


## The word of the player's own words that a reply can echo: the last one that carries a topic, as written
## (capital letters and å ä ö kept). "" when there is none (0.9.49).
static func _has_swear(raw: String) -> bool:
	for w in words(raw):
		if str(w) in NOT_PLACES:
			return true
	return false


static func _echo_word(raw: String) -> String:
	var clean: String = raw
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	var best: String = ""
	var unknown_best: String = ""
	for t in clean.split(" ", false):
		var tok: String = str(t)
		var w: String = fold(tok.to_lower())
		if len(w) < 4 or w in ECHO_SKIP or w in NOT_PLACES or w in ENGLISH_WORDS:
			continue
		best = tok
		# "Hur lång tid tar resan?" asks about "lång", not about "resan", which the talk knows (0.9.89)
		if not _known_form(w):
			unknown_best = tok
	if unknown_best != "":
		return unknown_best
	return best


## Says a line that uses the player's own word, when there is one, and a plain line when there is none.
## `{w}` in the templates is replaced by the word (0.9.49). Stock lines like "Jaha, okej." are not used for
## things the person actually said.
## A question that came while the talk was waiting for something else: the answer that fits it (_natural_fallback), then the
## waiting question again, unless the answer already asks one (0.9.92).
static func _answer_aside(r: Dictionary, raw: String, again_sv: String, again_en: String, pending: Dictionary, ask_k: int) -> void:
	var nat: Array = _natural_fallback(raw, true)
	if len(nat) == 0:
		nat = ["Hmm, det vet jag inte säkert.", "Hmm, I'm not sure about that."]
	if "?" in str(nat[0]):
		_say(r, str(nat[0]), str(nat[1]))
	else:
		_say(r, str(nat[0]), str(nat[1]))
		_ask(r, ask_k, again_sv, again_en, pending)


## The answer to "Jag kommer från X": a known place is welcomed, a swear word is not a place, and a name the talk does not
## know is asked about (0.9.95). `again` keeps the place question open when the talk is waiting for it.
static func _origin_reply(r: Dictionary, place: String, again: bool) -> void:
	var p: String = fold(place.to_lower()).replace(" ", "_")
	if p in NOT_PLACES:
		_say(r, "Ojsan, det ordet säger vi inte här!", "Oops, we don't say that word here!")
		if again:
			_ask(r, 3, "Var kommer du ifrån egentligen?", "Where are you really from?", {"t": "q", "id": "d_from"})
	elif p in KNOWN_PLACES:
		_say(r, "Jaha, från " + place + "! Vad spännande.", "Oh, from " + place + "! How exciting.")
	else:
		_say(r, "Jag känner inte till " + place + ". Var ligger det?", "I don't know " + place + ". Where is it?")


static func _echo_say(r: Dictionary, raw: String, sv_tpl: String, en_tpl: String, plain_sv: String, plain_en: String) -> void:
	var w: String = _echo_word(raw)
	if w == "" and _has_swear(raw):
		_say(r, "Ojsan, det ordet säger vi inte här!", "Oops, we don't say that word here!")
	elif w == "" and is_english(raw):
		_say(r, "Förlåt, jag förstår inte. Kan du säga det på svenska?", "Sorry, I don't understand. Can you say it in Swedish?")
	elif w == "":
		_say(r, plain_sv, plain_en)
	else:
		_say(r, sv_tpl.replace("{w}", w), en_tpl.replace("{w}", w))


## The words of a turn the talk did not follow, as written: four letters or more, not a small word, and not a word the talk's own
## reply already used (0.9.83). Each word once.
static func _unknown_tokens(raw: String, said: String) -> Array:
	var clean: String = raw
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	var said_words: Array = words(said)
	var keep: Array = []
	var seen: Array = []
	for t in clean.split(" ", false):
		var tok: String = str(t)
		var w: String = fold(tok.to_lower())
		if len(w) < 4 or w in ECHO_SKIP or w in said_words or w in seen:
			continue
		seen.append(w)
		keep.append(tok)
	return keep


## A line that is a sentence of its own, not an attempt at the open line (0.9.85): three words or more with two common
## words, or a question. A request ("Jag vill ha en fisk") is left to the shop. Used by the panel, so the talk answers it.
static func is_own_sentence(text: String) -> bool:
	var ws: Array = words(text)
	if len(ws) < 3:
		return false
	var fw: int = 0
	var wanting: bool = false
	for w in ws:
		var lw: String = fold(str(w).to_lower())
		if lw == "vill" or lw == "ha" or lw == "kop" or lw == "kostar":
			wanting = true
		if lw in FUNCTION_WORDS:
			fw += 1
	if wanting:
		return false
	return fw >= 2 or ("?" in text)


## Endings that give an inflected form of a known word: "odlar" is "odla", "pengarna" is "pengar" (0.9.89)
const STEM_ENDINGS: Array = ["na", "en", "et", "ar", "er", "de", "te", "r", "a", "n", "t", "s"]


## A word the talk knows, exactly or as a form of one (0.9.89)
static func _known_form(tw: String) -> bool:
	if tw in TOLERATED or tw in HEARD_WORDS or tw in TOPIC_WORDS:
		return true
	for e in STEM_ENDINGS:
		var ending: String = str(e)
		if tw.ends_with(ending) and len(tw) - len(ending) >= 3:
			var cut: int = len(tw) - len(ending)
			var stem: String = tw.substr(0, cut)
			if stem in TOLERATED or stem in HEARD_WORDS or stem in TOPIC_WORDS:
				return true
			# "springer" is the verb "springa": a present form drops the -a of the infinitive (0.9.89)
			if (ending == "er" or ending == "ar") and (stem + "a") in HEARD_WORDS:
				return true
	return false


static func _heard(raw: String) -> bool:
	# An English line is not heard as Swedish, even when its words are short or common; "and you?" is still a reply (0.9.95)
	if is_english(raw) and not ("you" in words(raw)):
		return false
	var toks: Array = _unknown_tokens(raw, "")
	if len(toks) == 0:
		# Only short words: heard when they make a sentence ("Är du ny?"), not when they are gibberish (0.9.89)
		var fw0: int = 0
		for w0 in words(raw):
			if str(w0) in FUNCTION_WORDS:
				fw0 += 1
		return fw0 >= 2
	# A feeling or the weather in it gets its own reaction ("varmt"), so it is not passed over as heard
	if len(_reaction_in(raw)) > 0:
		return false
	# A plain statement of three words or more is heard, even when the talk does not model its words: "Jag har en ny bil." gets
	# "Jaså? Berätta mer!" instead of "Jag förstår inte" (0.9.85)
	if not ("?" in raw) and len(words(raw)) >= 3:
		var fw: int = 0
		var wanting: bool = false
		for w in words(raw):
			var lw: String = fold(str(w).to_lower())
			if lw == "vill" or lw == "ha" or lw == "kop" or lw == "kostar":
				wanting = true
			if lw in FUNCTION_WORDS:
				fw += 1
		# A request ("Jag vill ha en fisk") is not a plain statement: the shop answers what it has
		if fw >= 2 and not wanting:
			return true
	# A request ("Jag vill ha en fisk") is not heard by the word list: the shop answers what it has (0.9.89)
	var asks_for: bool = false
	for w1 in words(raw):
		if str(w1) in ["vill", "ha", "skulle"] or str(w1) in BUY_VERBS:
			asks_for = true
	# A lone word ("Cykel.") is ambiguous, so the talk asks what it means; only a word in a sentence is heard (0.9.89)
	var lone: bool = len(words(raw)) < 2
	for t in toks:
		var tw: String = fold(str(t).to_lower())
		var ok: bool = tw in TOLERATED or (tw in HEARD_WORDS and not asks_for and not lone)
		if not ok and not asks_for and not lone and _known_form(tw):
			ok = true
		if not ok:
			return false
	return true


static func _not_understood(st: Dictionary, ctx: Dictionary, r: Dictionary, before: Dictionary, raw: String) -> void:
	r["understood"] = false
	r["reaction"] = {}
	r["keep_last"] = true
	r["repair"] = true
	st["miss"] = int(st["miss"]) + 1
	st["pending"] = before
	var service: bool = bool(ctx.get("at_work", false)) and len(ctx.get("products", [])) > 0
	var w: String = _echo_word(raw)
	# The same word again, after a repair question about it: say so, and ask for it another way (0.9.49)
	var repeated: bool = w != "" and w == str(st.get("last_echo", ""))
	st["last_echo"] = w
	if repeated:
		_say(r, "Jag förstår fortfarande inte «" + w + "». Kan du säga det på ett annat sätt?", "I still don't understand “" + w + "”. Can you say it another way?")
	elif len(words(raw)) >= 4 and int(st["miss"]) <= 2 and not _any(words(raw), WANT_WORDS) and not _any(words(raw), BUY_VERBS) and not ("?" in raw):
		# A long sentence with one word not known is not a question about that word: show interest and ask for more (0.9.83)
		_echo_say(r, raw, "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaså? Berätta mer!", "Oh? Tell me more!")
	elif w != "" and fold(w.to_lower()) in TOPIC_WORDS:
		# A real word the talk does not model yet: show interest instead of asking what it means (0.9.84)
		_echo_say(r, raw, "Jaså, {w}? Berätta mer!", "Oh, {w}? Tell me more!", "Jaså? Berätta mer!", "Oh? Tell me more!")
	elif w != "" or int(st["miss"]) <= 2:
		if service:
			_echo_say(r, raw, "Vad menar du med «{w}»?", "What do you mean by “{w}”?", "Vill du köpa något?", "Would you like to buy something?")
		else:
			_echo_say(r, raw, "Vad menar du med «{w}»?", "What do you mean by “{w}”?", "Hur menar du?", "What do you mean?")
	else:
		var example: String = "Hur mår du?"
		if service:
			example = _cap(str(ctx["products"][0]["say"])) + ", tack."
		elif str(before.get("t", "")) == "q" or str(before.get("t", "")) == "how":
			example = "Jag vet inte."
		_say(r, "Jag förstår inte riktigt. Du kan säga till exempel: «" + example + "»", "I don't quite understand. You can say, for example: “" + example + "”")
	r["tip"] = "Stuck? The buttons under the talk are things you can say. «Vad sa du?» makes them repeat slowly."


## Keeps the talk going: after your answer, the person may ask you something.
static func _small_talk(st: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	if len(r["ask"]) > 0 or bool(r["close"]) or bool(st["closing"]) or not bool(r["understood"]) or len(st["pending"]) > 0:
		return
	for part in r["parts"]:
		if "?" in str(part):
			return
	var mood: String = str(ctx.get("mood", "kind"))
	if int(r["came_in"]) > 0 or bool(r["business"]):
		return
	if bool(ctx.get("at_work", false)) and len(ctx.get("products", [])) > 0:
		if bool(r["acked"]) and int(st["bought"]) > 0 and int(st["more_asked"]) < 2:
			_ask(r, 2, "Något annat?", "Anything else?", {"t": "more"})
		return
	if bool(ctx.get("no_questions", false)) or not bool(r["social"]) or bool(r["answered"]):
		return
	st["quiet"] = int(st["quiet"]) + 1
	var every: int = 2
	if mood == "chatty":
		every = 1
	elif mood == "grumpy" or mood == "shy":
		every = 3
	if int(st["quiet"]) < every and not (bool(r["acked"]) and len(r["parts"]) == 0 and mood != "grumpy"):
		return
	for q in QUESTIONS:
		var id: String = str(q["id"])
		if id in st["asked"] or _told_key(id.replace("d_", "")) in st["told"]:
			continue
		st["asked"][id] = true
		st["quiet"] = 0
		# A new topic is marked, so it does not come out of nowhere
		var lead_sv: String = "Du, "
		var lead_en: String = "Say, "
		if len(r["parts"]) > 0:
			lead_sv = "Förresten, "
			lead_en = "By the way, "
		if int(st["n"]) <= 1:
			# Right after the hellos a first question needs no marker
			_ask(r, 1, str(q["sv"]), str(q["en"]), {"t": "q", "id": id})
			return
		_ask(r, 1, lead_sv + _low(str(q["sv"])), lead_en + _low(str(q["en"])), {"t": "q", "id": id})
		return


# ------------------------------------------------------------ statements (0.9.49)

## Numbers and small words that come before a thing one has ("jag har tre katter").
const HAVE_DET: Array = ["en", "ett", "tre", "tva", "fyra", "fem", "sex", "sju", "atta", "nio", "tio", "flera", "nagra", "manga"]
## Words a learner says about a person or a thing ("Hon är gammal"), folded, with the English (0.9.67).
const PERSON_ADJ: Dictionary = {"gammal": "old", "ung": "young", "liten": "small", "stor": "big", "ny": "new", "lang": "tall", "kort": "short", "snall": "kind", "sot": "sweet", "glad": "happy", "trevlig": "nice", "rolig": "fun", "fin": "nice", "sjuk": "ill", "trott": "tired", "ledsen": "sad"}
## Words for how a person feels, and what the learner hears back for it (folded).
const FEELING_REPLY: Dictionary = {
	"trott": ["Åh, du är trött. Det är bra att vila lite.", "Oh, you are tired. It's good to rest a little."],
	"hungrig": ["Då ska du äta något!", "Then you should eat something!"],
	"torstig": ["Då ska du dricka något!", "Then you should drink something!"],
	"sjuk": ["Åh nej, det var tråkigt. Ta hand om dig!", "Oh no, that's a shame. Take care of yourself!"],
	"ledsen": ["Åh nej, varför är du ledsen?", "Oh no, why are you sad?"],
	"glad": ["Vad roligt! Varför är du glad?", "How nice! Why are you happy?"],
	"stressad": ["Ta det lugnt! Det ordnar sig.", "Take it easy! It will work out."],
	"ledig": ["Vad bra! Vad ska du göra?", "How nice! What will you do?"],
}
## Things that are broken or bad, and things that are good (folded), for "min cykel är trasig".
const FUNCTION_WORDS: Array = ["jag", "du", "han", "hon", "det", "den", "en", "ett", "ar", "har", "ha", "ska", "vill", "min", "mitt", "din", "och", "ocksa", "att", "i", "pa", "med", "for", "som", "inte", "men", "nu", "kan", "var", "fran", "hos", "sa"]
const TOLERATED: Array = ["much", "thank", "thanks", "kronor", "kaka", "choklad", "bulle", "brod", "ocksa", "mjolk", "ost", "smor", "frukt", "banan", "tomat", "gurka", "apple", "applen", "applena", "kott", "te", "vatten", "gradde", "kex", "kilo", "pase", "lott", "lotten", "resan", "resa", "taget", "bussen", "buss", "biljett", "biljetten", "spar", "perrong", "stationen", "pengar", "tillbaka", "kort", "kontant", "pris", "billig", "dyr", "dyrt", "galler", "lovar", "sondag", "lordag", "mandag", "tisdag", "onsdag", "torsdag", "fredag", "imorgon", "idag", "ikvall", "morgon", "kvall", "vecka", "stund", "gangen", "gang", "tid", "oppnar", "stanger", "borja", "slut", "vattna", "forbereda", "undvika", "aka", "komma", "vanta", "bo", "bott", "odla", "plantera", "tranat", "springa", "sova", "betala", "kopa", "saknar", "tanka", "fraga", "saga", "visa", "hjalpa", "titta", "star", "ga", "park", "gymmet", "cafeet", "butiken", "staden", "centrum", "tradgarden", "hem", "hemma", "skor", "saker", "klader", "tidning", "bok", "telefon", "nyckel", "vidare", "harifran", "egen", "lite", "mycket", "roligt", "trevligt", "kul", "sen", "tidig", "snabbt", "langsamt", "bra", "daligt"]
const TOPIC_WORDS: Array = ["fotbollen", "folk", "regeringen", "tidningen", "kanel", "lange"]
## Real Swedish words the talk hears without modelling them (0.9.89): "Kan du simma?" is heard, not asked about. Folded
## like Dialogue.fold. Generated from the curveball bank (tools/test_curveball_levels.py) plus the words it found missing.
const HEARD_WORDS: Array = ["katt", "hund", "bok", "fisk", "kott", "sallad", "apple", "skap", "nyckel", "stol", "bord", "fonster", "dorr", "trappa", "hiss", "gata", "vag", "park", "skog", "sjo", "hav", "strand", "berg", "stad", "by", "land", "hamn", "bro", "kyrka", "bibliotek", "skola", "larare", "elev", "sjukhus", "apotek", "tandlakare", "frisor", "polis", "brevlada", "paket", "planbok", "kvitto", "tval", "handduk", "lampa", "matta", "soffa", "sang", "kudde", "filt", "spegel", "hylla", "kopp", "tallrik", "gaffel", "kniv", "sked", "kastrull", "ugn", "kyl", "disk", "tvattmaskin", "dammsugare", "cykel", "bil", "buss", "sparvagn", "taxi", "flygplan", "bat", "vagg", "tak", "golv", "kallare", "vind", "balkong", "tradgard", "van", "syster", "bror", "mormor", "morfar", "barnbarn", "granne", "kollega", "chef", "kund", "gast", "pojke", "flicka", "moln", "regn", "sno", "dimma", "aska", "blixt", "sol", "mane", "stjarna", "dagbok", "tidning", "film", "konsert", "teater", "museum", "konstnar", "musiker", "dansare", "simhall", "gym", "lekplats", "sandlada", "ballong", "leksak", "docka", "pussel", "dator", "mobil", "kamera", "bild", "tavla", "vaska", "ryggsack", "paraply", "hatt", "mossa", "halsduk", "vantar", "skjorta", "byxor", "klanning", "kjol", "strumpor", "skor", "simma", "cykla", "sova", "vakna", "duscha", "tvatta", "stada", "laga", "bada", "lasa", "skriva", "sjunga", "dansa", "mala", "bygga", "flytta", "resa", "promenera", "springa", "hoppa", "klattra", "fiska", "odla", "vattna", "plocka", "kora", "parkera", "boka", "betala", "lana", "lamna", "hamta", "leverera", "oppna", "stanga", "borja", "sluta", "vanta", "glomma", "minnas", "forsta", "lyssna", "prata", "viska", "skratta", "grata", "tvivla", "fundera", "hjalpa", "beratta", "fraga", "svara", "skicka", "ringa", "handla", "baka", "grilla", "koka", "steka", "diska", "torka", "trott", "ledsen", "glad", "arg", "radd", "hungrig", "torstig", "nyfiken", "lugn", "stressad", "sjuk", "frisk", "trevlig", "trakig", "rolig", "varm", "kall", "blot", "torr", "mork", "ljus", "tung", "latt", "tom", "full", "ny", "gammal", "ung", "tjock", "smal", "snabb", "tidig", "sen", "dyr", "billig", "rik", "fattig", "stark", "svag", "tyst", "orolig", "lycklig", "nojd", "besviken", "forvanad", "generad", "skyldig", "arlig", "snall", "elak", "stolt", "saker", "osaker", "upptagen", "ledig", "klar", "redo", "fardig", "vacker", "ful", "stor", "liten", "snart", "ofta", "ibland", "aldrig", "alltid", "genast", "annu", "redan", "nyss", "tidigt", "sent", "ensam", "tillsammans", "ungefar", "kanske", "sakert", "forresten", "tyvarr", "faktiskt", "overallt", "nagonstans", "ingenstans", "nere", "uppe", "igen", "tillbaka", "borta", "framme", "forsenat", "galler", "harifran", "klockan", "oppnar", "andas", "blinka", "frysa", "fanga", "gaspa", "gomma", "hacka", "hosta", "kasta", "klia", "knacka", "knuffa", "leta", "ligga", "losa", "nicka", "nysa", "rulla", "sitta", "skynda", "snarka", "snubbla", "spola", "sticka", "tappa", "vanda", "bekymrad", "bister", "bred", "fuktig", "glansig", "klok", "lurig", "laskig", "modig", "rosig", "rund", "tuff", "vass", "angslig", "dessvarre", "dock", "forut", "just", "numera", "nastan", "sedan", "snett", "tvartom", "lang", "langt", "lange", "maskiner", "vilken", "vilket", "vilka", "varfor", "eftersom", "medan", "trots", "dessutom", "darfor", "alltsa", "aven", "fast", "biljettpriset", "anvanda", "arbeta", "behalla", "berora", "besoka", "betyda", "dricka", "do", "fa", "forklara", "forlora", "gifta", "ga", "gora", "halla", "kalla", "kanna", "klara", "knyta", "komma", "kunna", "kopa", "lagga", "leva", "lova", "lyckas", "lata", "mota", "na", "orka", "passa", "planera", "producera", "publicera", "radda", "regna", "sakna", "satsa", "se", "segra", "skota", "skapa", "sla", "slappna", "smaka", "snacka", "spela", "spara", "stiga", "stoppa", "studera", "salja", "saga", "satta", "ta", "tro", "tycka", "titta", "undra", "upptacka", "vara", "vilja", "vinna", "vanja", "valja", "vacka", "valkomna", "ata", "ova", "anlanda", "avga", "bestamma", "byta", "badda", "diskutera", "dyka", "fira", "folja", "gilla", "gissa", "hora", "inga", "introducera", "isolera", "jobba", "klippa", "korta", "kyssa", "landa", "leka", "lyfta", "motas", "namna", "njuta", "nyttja", "observera", "ordna", "peka", "prova", "rensa", "reparera", "rengora", "riskera", "ropa", "rusa", "rycka", "radfraga", "roka", "samarbeta", "sammanfatta", "samla", "skydda", "sorja", "starta", "stava", "testa", "tillaga", "tjana", "trivas", "tanka", "undersoka", "utbilda", "vandra", "allvarlig", "annorlunda", "ansvarsfull", "bekvam", "beromd", "enkel", "exakt", "farlig", "fri", "frasch", "fullstandig", "farsk", "gladlynt", "glomsk", "gravid", "gratis", "grov", "hard", "inbjudande", "intelligent", "intressant", "jobbig", "kar", "kraftig", "kreativ", "kvick", "lik", "lyxig", "mjuk", "nara", "nodvandig", "nykter", "oandlig", "osannolik", "pigg", "pinsam", "praktisk", "prydlig", "rar", "ratt", "ra", "sann", "skadad", "skarp", "skicklig", "skon", "slarvig", "slo", "sorglig", "sval", "sur", "svar", "sallsynt", "tacksam", "tokig", "viktig", "vilsen", "vit", "odmjuk", "oppen", "overraskad", "saledes", "eventuellt", "fortfarande", "framfor", "hela", "igenom", "inne", "kring", "mer", "mindre", "ocksa", "oftare", "rakt", "tvart", "utanfor", "darefter", "egentligen", "tillrackligt", "stundtals", "standigt", "formodligen", "sannolikt", "utomlands", "sett", "gjort", "sagt", "tagit", "fatt", "varit", "haft", "kommit", "bott", "sovit", "atit", "gatt", "bruka", "favoritmat", "favoritfarg", "favoritbok", "favoritmusik", "favoritsport"]
const BAD_ADJ: Array = ["trasig", "trasigt", "sjuk", "forsenad", "stangd", "borta", "kall", "smutsig", "trist", "dyr"]
const GOOD_ADJ: Array = ["fin", "fint", "snygg", "rolig", "snall", "bra", "gammal", "ny", "god", "snabb", "trevlig",
	"gron", "bla", "rod", "gul", "vit"]
## Pets: a learner who has them is asked how old they are (0.9.57). Folded, as the words are.
const PETS: Array = ["katt", "katter", "hund", "hundar", "djur", "fagel", "faglar", "kanin", "kaniner", "hast", "hastar"]

# General facts about Sweden (0.9.85), [Swedish, English]. True facts; the talk knows nothing else of this kind.
const FACT_REPLY: Dictionary = {
	"capital": ["Stockholm, så klart!", "Stockholm, of course!"],
	"lake": ["Vänern, den största sjön!", "Vänern, the largest lake!"],
	"city": ["Stockholm är störst!", "Stockholm is the largest!"],
	"mountain": ["Kebnekaise, i norra Sverige.", "Kebnekaise, in northern Sweden."],
}

# The NPC's own state, asked as a question (0.9.85): [Swedish, English]
const STATE_REPLY: Dictionary = {
	"trott": ["Ja, lite trött. Och du?", "Yes, a bit tired. And you?"],
	"hungrig": ["Ja, lite hungrig. Och du?", "Yes, a bit hungry. And you?"],
	"torstig": ["Lite törstig, ja. Och du?", "A little thirsty, yes. And you?"],
	"glad": ["Ja, jag är glad idag! Och du?", "Yes, I'm happy today! And you?"],
	"ledsen": ["Nej, inte alls. Det är en bra dag. Och du?", "No, not at all. It's a good day. And you?"],
	"sjuk": ["Nej, jag mår bra. Och du?", "No, I'm well. And you?"],
	"arg": ["Nej, jag är inte arg. Bara lite trött. Och du?", "No, I'm not angry. Just a bit tired. And you?"],
}

# Answers about the NPC's own pets and relatives (0.9.85): [Swedish, English]. The profile's "pet" or "family" line
# (chat.json) is used when the NPC has one; otherwise the answer says the NPC has none and asks the learner back.
const KIN_REPLY: Dictionary = {
	"hund": ["Jag har ingen hund, tyvärr. Har du någon?", "I don't have a dog, sorry. Do you have one?"],
	"hundar": ["Jag har inga hundar, tyvärr. Har du några?", "I don't have any dogs, sorry. Do you have any?"],
	"katt": ["Jag har ingen katt, tyvärr. Har du någon?", "I don't have a cat, sorry. Do you have one?"],
	"katter": ["Jag har inga katter, tyvärr. Har du några?", "I don't have any cats, sorry. Do you have any?"],
	"kanin": ["Jag har ingen kanin, tyvärr. Har du någon?", "I don't have a rabbit, sorry. Do you have one?"],
	"kaniner": ["Jag har inga kaniner, tyvärr. Har du några?", "I don't have any rabbits, sorry. Do you have any?"],
	"fagel": ["Jag har ingen fågel, tyvärr. Har du någon?", "I don't have a bird, sorry. Do you have one?"],
	"faglar": ["Jag har inga fåglar, tyvärr. Har du några?", "I don't have any birds, sorry. Do you have any?"],
	"hast": ["Jag har ingen häst, tyvärr. Har du någon?", "I don't have a horse, sorry. Do you have one?"],
	"hastar": ["Jag har inga hästar, tyvärr. Har du några?", "I don't have any horses, sorry. Do you have any?"],
	"djur": ["Jag har inget djur, tyvärr. Har du något?", "I don't have an animal, sorry. Do you have one?"],
	"syster": ["Jag har ingen syster, tyvärr. Har du någon?", "I don't have a sister, sorry. Do you have one?"],
	"bror": ["Jag har ingen bror, tyvärr. Har du någon?", "I don't have a brother, sorry. Do you have one?"],
	"dotter": ["Jag har ingen dotter, tyvärr. Har du någon?", "I don't have a daughter, sorry. Do you have one?"],
	"son": ["Jag har ingen son, tyvärr. Har du någon?", "I don't have a son, sorry. Do you have one?"],
	"fru": ["Jag har ingen fru, tyvärr. Är du gift?", "I'm not married, sorry. Are you married?"],
	"man": ["Jag har ingen man, tyvärr. Är du gift?", "I don't have a husband, sorry. Are you married?"],
	"mamma": ["Jag pratar inte om min mamma, tyvärr. Har du en mamma?", "I don't talk about my mother, sorry. Do you have a mother?"],
	"pappa": ["Jag pratar inte om min pappa, tyvärr. Har du en pappa?", "I don't talk about my father, sorry. Do you have a father?"],
	"barn": ["Jag har inga barn, tyvärr. Och du, har du barn?", "I don't have any children, sorry. And you, do you have children?"],
	"syskon": ["Jag har inga syskon, tyvärr. Och du, har du syskon?", "I don't have any siblings, sorry. And you, do you have any?"],
	"familj": ["Jag har tyvärr ingen familj att berätta om. Och du, har du familj?", "I don't have any family to tell you about, sorry. And you, do you have family?"],
}
## Relatives the talk asks about: "her" or "him" (0.9.57).
const FAMILY_HER: Array = ["mamma", "syster", "moster", "faster"]
const FAMILY_HIM: Array = ["pappa", "bror", "morbror", "farbror", "farfar", "morfar"]
## One person, common gender: "dina" is wrong before these (0.9.78, recast).
const SINGULAR_FAMILY: Array = ["mamma", "pappa", "syster", "bror", "moster", "faster", "kusin", "dotter", "kompis"]
## Colours in a sentence the talk did not follow (folded), as [Swedish, English] (0.9.57).
const COLOURS: Dictionary = {"blatt": ["blått", "blue"], "bla": ["blå", "blue"], "rott": ["rött", "red"], "rod": ["röd", "red"],
	"gront": ["grönt", "green"], "gron": ["grön", "green"], "gult": ["gult", "yellow"], "gul": ["gul", "yellow"],
	"vitt": ["vitt", "white"], "vit": ["vit", "white"], "gratt": ["grått", "grey"], "gra": ["grå", "grey"], "svart": ["svart", "black"]}
## Words that show what the learner thinks of something (folded): a good thing, a bad thing (0.9.57).
const GOOD_FORMS: Array = ["fin", "fint", "fina", "snygg", "snygga", "rolig", "roligt", "roliga", "trevlig", "trevligt", "trevliga",
	"mysig", "mysigt", "mysiga", "god", "gott", "goda"]
const BAD_FORMS: Array = ["trist", "trakigt", "trakig", "jobbigt", "jobbig", "hemskt", "dalig", "daligt", "usch"]
## Things people like to do (folded): [infinitive, present tense, English verb] (0.9.57).
const VERBS: Dictionary = {"simma": ["simma", "simmar", "swim"], "lasa": ["läsa", "läser", "read"],
	"mala": ["måla", "målar", "paint"], "sjunga": ["sjunga", "sjunger", "sing"], "springa": ["springa", "springer", "run"],
	"baka": ["baka", "bakar", "bake"], "trana": ["träna", "tränar", "work out"], "vandra": ["vandra", "vandrar", "hike"],
	"promenera": ["promenera", "promenerar", "go for a walk"], "fiska": ["fiska", "fiskar", "fish"], "rita": ["rita", "ritar", "draw"],
	"skriva": ["skriva", "skriver", "write"], "sova": ["sova", "sover", "sleep"], "aka": ["åka", "åker", "travel"]}


## The words of `seg` as written, with the marks taken out, in the same order as `f` (0.9.49).
static func _raw_tokens(seg: String) -> Array:
	var clean: String = seg
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	var out: Array = []
	for t in clean.split(" ", false):
		out.append(str(t))
	return out


## Possessive words turned to the listener's (min → din), as written.
static func _your(tok: String) -> String:
	var w: String = fold(tok.to_lower())
	if w == "min":
		return "din"
	if w == "mitt":
		return "ditt"
	if w == "mina":
		return "dina"
	return tok


## English for body parts, and for things a learner says they forgot or bought (0.9.91). Keys are folded Swedish.
const BODY_EN: Dictionary = {"huvudet": "head", "huvud": "head", "axeln": "shoulder", "knat": "knee", "magen": "stomach", "ryggen": "back", "foten": "foot", "benet": "leg", "armen": "arm", "handen": "hand", "halsen": "throat", "tanden": "tooth", "orat": "ear", "ogat": "eye", "kroppen": "body"}
const THING_EN: Dictionary = {"planbok": "wallet", "planboken": "wallet", "nyckel": "key", "nyckeln": "key", "telefon": "phone", "mobil": "phone", "paraply": "umbrella", "vaska": "bag", "vaskan": "bag", "glasogon": "glasses", "jacka": "jacket", "troja": "sweater", "mossa": "hat", "handskar": "gloves", "pengar": "money", "biljett": "ticket", "kvitto": "receipt", "bok": "book", "boken": "book", "cykel": "bike"}


## The English for a pain: "your head hurts" (0.9.91).
static func _pain_en(w: String) -> String:
	var en: String = str(BODY_EN.get(fold(w.to_lower()), ""))
	if en == "":
		return "Oh no, that's a shame. Rest a little."
	return "Oh no, your " + en + " hurts! That's a shame. Rest a little."


## The English for a thing the learner forgot or bought: "your wallet", or "it" when the talk has no word for it (0.9.91).
static func _thing_en(f: Array) -> String:
	for w in f:
		var en: String = str(THING_EN.get(str(w), ""))
		if en != "":
			return "your " + en
	return "it"


## A statement the learner makes about their own things, answered with their own words. Returns {} when
## the sentence is not one of these patterns (0.9.49). The reply always has the learner's words in it.
static func _statement(seg: String, f: Array) -> Dictionary:
	var raw: Array = _raw_tokens(seg)
	var n: int = len(f)
	if n < 3 or len(raw) != n:
		return {}
	# "Jag har tre katter och en hund" (a thing you have). With pets, the talk asks how old they are (0.9.57)
	# A bare pet with no number ("Jag har katter") is a thing you have too (0.9.65). Without this, at the café
	# counter it fell through to the café's topic line about cats, and outside it got an echo question.
	var bare_pet: bool = f[2] in PETS
	if f[0] == "jag" and f[1] == "har" and _any(f, ["fraga", "fragor"]) and not (f[2] in ["ingen", "inget", "inte"]):
		# "Jag har en fråga" is a question to ask, not a thing you have: no praise, the talk invites the question (0.9.90)
		return _st("Ja, fråga på!", "Yes, go ahead and ask!", "", {})
	if f[0] == "jag" and f[1] == "har" and _any(f, ["problem"]) and not (f[2] in ["ingen", "inget", "inte"]):
		return _st("Oj, vad är problemet?", "Oh, what's the problem?", "", {})
	if f[0] == "jag" and f[1] == "har" and ((n >= 4 and f[2] in HAVE_DET) or bare_pet):
		var parts: Array = []
		for i in range(2, n):
			parts.append(_your(str(raw[i])))
		var obj: String = _join(parts, " ")
		var pet: Dictionary = {}
		if _any(f, PETS) and f[2] in ["en", "ett"]:
			pet = {"q_sv": "Hur gammal är den?", "q_en": "How old is it?"}
		elif _any(f, PETS):
			pet = {"q_sv": "Hur gamla är de?", "q_en": "How old are they?"}
		return _st("Jaså, du har " + obj + "! Vad roligt.", "Oh, you have " + _have_en(f, obj) + "! How nice.", "have", pet)
		# "Jag har snuva": a cold is rest and warm tea, and the talk asks what you took (0.9.91)
	if f[0] == "jag" and "snuva" in f and "har" in f:
		return _st("Åh nej, du har snuva! Vila och drick varm te.", "Oh no, you have a cold! Rest and drink warm tea.", "pain", {"q_sv": "Har du tagit något för det?", "q_en": "Have you taken anything for it?"})
# "Jag har feber": a fever is rest and fluids, and the talk asks what you took (0.9.91)
	if f[0] == "jag" and "feber" in f and "har" in f:
		return _st("Åh nej, du har " + ("ont och feber" if "ont" in f else "feber") + "! Vila och drick mycket vatten.", ("Oh no, you have pain and a fever!" if "ont" in f else "Oh no, you have a fever!") + " Rest and drink plenty of water.", "pain", {"q_sv": "Har du tagit något för det?", "q_en": "Have you taken anything for it?"})
	# "Jag har ont i huvudet" (pain). The talk asks whether you took anything for it (0.9.57)
	if f[0] == "jag" and "ont" in f and "har" in f:
		var w: String = _echo_word(seg)
		var med: Dictionary = {"q_sv": "Har du tagit något för det?", "q_en": "Have you taken anything for it?"}
		if w != "":
			return _st("Åh nej, du har ont i " + w + "! Det var tråkigt. Vila lite.", _pain_en(w), "pain", med)
		return _st("Åh nej, det var tråkigt. Vila lite!", "Oh no, that's a shame. Rest a little!", "pain", med)
	# "Min mamma bor i Göteborg" (a person of yours lives somewhere). The talk asks how often you see them (0.9.57)
	if f[0] in ["min", "mitt", "mina"] and "bor" in f and n >= 4:
		var at: int = _at(f, "bor")
		if at >= 2:
			var a: Array = []
			for i in range(0, at):
				a.append(_your(str(raw[i])))
			var b: Array = []
			for i in range(at + 1, n):
				b.append(str(raw[i]))
			var sa: String = _cap(_join(a, " "))
			var sb: String = _join(b, " ")
			var seen: Dictionary = {}
			if _any(f, FAMILY_HER):
				seen = {"q_sv": "Hur ofta träffar du henne?", "q_en": "How often do you see her?"}
			elif _any(f, FAMILY_HIM):
				seen = {"q_sv": "Hur ofta träffar du honom?", "q_en": "How often do you see him?"}
			return _st(sa + " bor " + sb + "! Vad fint.", "How nice! (" + sa + " lives " + sb + ")", "family", seen)
	# "Hon bor i Umeå" (someone the learner knows lives somewhere): the talk asks how often they see them (0.9.69)
	if f[0] in ["hon", "han"] and "bor" in f and n >= 3 and _at(f, "bor") == 1:
		var b_he: Array = []
		for i in range(2, n):
			b_he.append(str(raw[i]))
		var she: bool = f[0] == "hon"
		var seen_he: Dictionary = {"q_sv": "Hur ofta träffar du henne?", "q_en": "How often do you see her?"} if she else {"q_sv": "Hur ofta träffar du honom?", "q_en": "How often do you see him?"}
		return _st("Jaså, " + ("hon" if she else "han") + " bor " + _join(b_he, " ") + "! Vad fint.", "Oh, " + ("she" if she else "he") + " lives " + _en_place(b_he) + "! How nice.", "family", seen_he)
	# "Min cykel är trasig" (a thing of yours is good or bad). Broken, the talk asks what you will do about it
	if f[0] in ["min", "mitt", "mina"] and n >= 4 and f[2] == "ar" and (f[n - 1] in BAD_ADJ or f[n - 1] in GOOD_ADJ):
		var a2: Array = []
		for i in range(0, 2):
			a2.append(_your(str(raw[i])))
		var noun: String = _cap(_join(a2, " "))
		var adj: String = str(raw[n - 1])
		if f[n - 1] in BAD_ADJ:
			return _st("Åh nej, " + _low(noun) + " är " + adj + "! Vad tråkigt.", "Oh no, that's a shame! (" + noun + " is " + adj + ")", "broken",
				{"q_sv": "Vad ska du göra åt det?", "q_en": "What are you going to do about it?"})
		return _st(noun + " är " + adj + "! Vad fint.", "How lovely! (" + noun + " is " + adj + ")", "", {})
	# "Hon är min bästa vän" (someone of yours)
	if f[0] in ["hon", "han"] and f[1] == "ar" and f[2] in ["min", "mitt", "mina"] and n >= 4:
		var rest: Array = []
		for i in range(3, n):
			rest.append(str(raw[i]))
		var who: String = "hon" if f[0] == "hon" else "han"
		var who_en: String = "she" if f[0] == "hon" else "he"
		return _st("Vad fint att " + who + " är din " + _join(rest, " ") + "!", "How nice that " + who_en + " is your " + _join(rest, " ") + "!", "family", {})
	# "Jag vet inte riktigt" (you do not know)
	if f[0] == "jag" and f[1] == "vet" and "inte" in f and n <= 4:
		return _st("Det gör inget! Vad tycker du om vädret?", "That's fine! What do you think about the weather?", "", {})
	# "Jag har bott här i två år" (how long you have lived somewhere). A short stay means you are new (0.9.67)
	if f[0] == "jag" and ("bott" in f or "bor" in f) and _at(f, "i") >= 2 and _any(f, ["ar", "manad", "manader", "vecka", "veckor", "hela", "livet", "alltid", "sedan", "fodd", "barndom", "lange"]):
		var span_parts: Array = []
		for wi in range(_at(f, "i") + 1, n):
			span_parts.append(str(raw[wi]))
		var span: String = _join(span_parts, " ")
		var like_q: Dictionary = {"q_sv": "Trivs du här?", "q_en": "Do you like it here?"}
		if span != "" and _any(f, ["manad", "manader", "vecka", "veckor"]):
			return _st("Jaså, i " + span + "! Då är du ganska ny här. Välkommen!", "Oh, so you're quite new here. Welcome!", "", {})
		if span != "":
			return _st("Jaså, i " + span + "! Då känner du stan ganska bra.", "Oh, so you've lived here a while. You know the town well.", "", like_q)
	# "Hon är gammal", "Han är snäll", "Den är fin": what the learner says about a person or a thing (0.9.67)
	if n == 3 and f[0] in ["hon", "han", "den"] and f[1] == "ar" and str(f[2]) in PERSON_ADJ:
		var adj_en: String = str(PERSON_ADJ[str(f[2])])
		var pro_en: String = "she" if f[0] == "hon" else ("he" if f[0] == "han" else "it")
		var tail_sv: String = ""
		var tail_en: String = ""
		if str(f[2]) in ["snall", "sot", "glad", "trevlig", "rolig"]:
			tail_sv = " Vad fint!"
			tail_en = " How lovely!"
		elif str(f[2]) in ["sjuk", "trott", "ledsen"]:
			tail_sv = " Åh nej, det var tråkigt."
			tail_en = " Oh no, that's a shame."
		return _st("Jaså, " + _low(str(raw[0])) + " är " + _low(str(raw[2])) + "!" + tail_sv, "Oh, " + pro_en + " is " + adj_en + "!" + tail_en, "", {})
	# "Jag köpte en ny tröja" (something you bought; not a request to buy)
	if f[0] == "jag" and f[1] == "kopte" and n >= 3:
		var parts3: Array = []
		for i in range(2, n):
			parts3.append(_your(str(raw[i])))
		var obj3: String = _join(parts3, " ")
		return _st("Vad roligt att du köpte " + obj3 + "! Var köpte du den?", "How nice that you bought " + _thing_en(f) + "! Where did you buy it?", "", {})
	# "Tåget är försenat" (a train that is late)
	if _ph(f, "taget ar forsenat") or _ph(f, "taget ar sent"):
		return _st("Åh nej, vad tråkigt!", "Oh no, how annoying!", "", {})
	# "Det var en lång dag" and "Min dag var lång" (how a day was). The English names the adjective in English (0.9.72)
	var day_word: String = ""
	if n == 5 and f[0] == "det" and f[1] == "var" and f[2] in ["en", "ett"] and f[4] == "dag":
		day_word = str(raw[3])
	elif n == 4 and f[0] in ["min", "mitt"] and f[1] == "dag" and f[2] == "var":
		day_word = str(raw[3])
	if day_word != "":
		var day_en: String = str(DAY_EN.get(fold(day_word), day_word))
		return _st("Åh, en " + day_word + " dag! Vad hände?", "Oh, a " + day_en + " day! What happened?", "", {})
	# "Mitt barn är sjukt": a child who is ill, not a fun remark (round 35)
	if _any(f, ["barn", "barnet", "dotter", "son"]) and _any(f, ["sjukt", "sjuk", "sjuka"]) and "?" not in seg:
		return _st("Åh nej, ditt barn är sjukt! Det var tråkigt.", "Oh no, your child is ill! That's sad.", "child", {"q_sv": "Har barnet feber?", "q_en": "Does the child have a fever?"})
	# "Mina barn går i skolan" (children)
	if f[0] in ["mina", "min", "mitt"] and "barn" in f and n >= 3:
		return _st("Vad roligt! Hur gamla är dina barn?", "How nice! How old are your children?", "family", {})
	# "Jag har glömt min nyckel" (a thing you forgot)
	if f[0] == "jag" and f[1] == "har" and f[2] == "glomt" and n >= 4:
		var parts2: Array = []
		for i in range(3, n):
			parts2.append(_your(str(raw[i])))
		var obj2: String = _join(parts2, " ")
		return _st("Åh nej, du har glömt " + obj2 + ". Det var tråkigt.", "Oh no, you forgot " + _thing_en(f) + ". That's a shame.", ("homework" if "laxa" in f else ""), {})
	# "Jag är trött efter jobbet" (how you feel). Tired, the talk asks whether you slept well (0.9.57)
	if f[0] == "jag" and f[1] == "ar" and str(f[2]) in FEELING_REPLY:
		var fr: Array = FEELING_REPLY[str(f[2])]
		var sleep: Dictionary = {}
		if str(f[2]) == "trott":
			sleep = {"q_sv": "Har du sovit bra?", "q_en": "Did you sleep well?"}
		var feel_tag: String = "tired" if str(f[2]) == "trott" else ("sick" if str(f[2]) == "sjuk" else "")
		return _st(str(fr[0]), str(fr[1]), feel_tag, sleep)
	# "Vi åker till Stockholm på lördag" (a trip)
	if (f[0] == "vi" or f[0] == "jag") and f[1] in ["aker", "reser"] and "till" in f:
		var at2: int = _at(f, "till")
		if at2 >= 1 and at2 + 1 < n:
			var where: String = str(raw[at2 + 1])
			return _st("Åh, vad roligt att åka till " + where + "! Vad ska ni göra där?", "Oh, how fun to go to " + where + "! What will you do there?", "trip", {})
	# "Jag var i Grekland i somras", "Jag åkte till Uppsala", "Jag har varit i Spanien": a trip already taken (0.9.67).
	# The place is kept as the learner wrote it, and the talk asks how it was. No goodbye callback: it is in the past.
	if f[0] == "jag" and n >= 4:
		var prep: int = -1
		if f[1] in ["var", "akte", "reste"] and f[2] in ["i", "till"]:
			prep = 2
		elif f[1] == "har" and n >= 5 and f[2] == "varit" and f[3] in ["i", "till"]:
			prep = 3
		if prep >= 0 and prep + 1 < n:
			var verb_parts: Array = []
			for wi in range(1, prep + 1):
				verb_parts.append(str(raw[wi]))
			var place: String = str(raw[prep + 1])
			var en_verb: String = "were in"
			if str(f[prep]) == "till":
				en_verb = "went to"
			elif prep == 3:
				en_verb = "have been in"
			return _st("Jaså, du " + _join(verb_parts, " ") + " " + place + "!", "Oh, you " + en_verb + " " + place + "!", "",
				{"q_sv": "Hur var det?", "q_en": "How was it?"})
	return {}


## A statement with what the talk remembers of it (`tag`) and an optional question back (0.9.57).
## A place as the English reads it: "i Umeå" is "in Umeå"; the rest is kept as written (0.9.69).
static func _en_place(words: Array) -> String:
	if len(words) == 0:
		return ""
	var first: String = fold(str(words[0]).to_lower())
	var rest: Array = []
	for i in range(1, len(words)):
		rest.append(str(words[i]))
	if first == "i":
		return "in " + _join(rest, " ")
	if first == "pa":
		return "on " + _join(rest, " ")
	return _join(words, " ")

static func _st(sv: String, en: String, tag: String, q: Dictionary) -> Dictionary:
	var out: Dictionary = {"k": "statement", "sv": sv, "en": en, "tag": tag, "q_sv": "", "q_en": ""}
	if len(q) > 0:
		out["q_sv"] = str(q["q_sv"])
		out["q_en"] = str(q["q_en"])
	return out


## What the learner said about themselves earlier, said again as the talk ends (0.9.57): "Vila gärna lite nu!"
static func _callback(st: Dictionary, mood: String, r: Dictionary) -> void:
	var tag: String = str(st["said"])
	st["said"] = ""
	if mood == "grumpy" or tag == "":
		return
	if tag == "tired":
		_say(r, "Vila gärna lite nu!", "Do rest a little now!")
	elif tag == "pain" or tag == "sick":
		_say(r, "Hoppas att du mår bättre snart!", "I hope you feel better soon!")
	elif tag == "broken":
		_say(r, "Hoppas att det blir bra snart!", "I hope it gets fixed soon!")
	elif tag == "trip":
		_say(r, "Ha en fin resa!", "Have a lovely trip!")
	elif tag == "family":
		_say(r, "Hälsa till din familj!", "Say hello to your family!")


## A thing the learner says they like to do, as [infinitive, present, English] (0.9.57), or [] when none.
static func _verb_in(m: Dictionary) -> Array:
	for w in words(str(m.get("t", ""))):
		if str(w) in VERBS:
			return VERBS[str(w)]
	return []


## A colour in a sentence the talk did not follow, as [Swedish, English] (0.9.57), or [] when none.
static func _colour_in(text: String) -> Array:
	for w in words(text):
		if str(w) in COLOURS:
			return COLOURS[str(w)]
	return []


## What the talk says to a sentence it did not follow, when the sentence shows a colour or a feeling about a thing (0.9.57).
## Returns [Swedish, English], or [] when there is nothing to react to.
static func _reaction_in(text: String) -> Array:
	var colour: Array = _colour_in(text)
	if len(colour) > 0:
		return ["Åh, " + str(colour[0]) + "! Vilken fin färg.", "Oh, " + str(colour[1]) + "! What a lovely colour."]
	for w in words(text):
		if str(w) in GOOD_FORMS:
			return ["Ja, vad fint!", "Yes, how nice!"]
		if str(w) in BAD_FORMS:
			return ["Åh nej, vad tråkigt!", "Oh no, how sad!"]
	for w in words(text):
		if str(w) in REACT_WORDS:
			return REACT_WORDS[str(w)]
	return []


## Weather, food and feelings the talk may not follow in full, folded as words() gives them; each has its reaction (0.9.83).
const REACT_WORDS: Dictionary = {"saknar": ["Åh, det är tråkigt att sakna någon. Berätta mer!", "Oh, that's sad to miss someone. Tell me more!"], "typiskt": ["Ja, det är typiskt! Tråkigt.", "Yes, typical! That's annoying."], "varmt": ["Ja, det är varmt idag! Så skönt.", "Yes, it's warm today! So nice."], "kallt": ["Ja, det är kallt idag. Ta på dig en jacka!", "Yes, it's cold today. Put on a jacket!"], "sno": ["Ja, det snöar! Vilket väder.", "Yes, it's snowing! What weather."], "solen": ["Ja, solen skiner! Så skönt.", "Yes, the sun is shining! So nice."], "gott": ["Tack, vad roligt att du tycker det!", "Thanks, I'm glad you like it!"], "goda": ["Tack, vad roligt att du tycker det!", "Thanks, I'm glad you like it!"], "jattegod": ["Tack! Vad snällt av dig.", "Thanks! How kind of you."], "jattegott": ["Tack! Vad snällt av dig.", "Thanks! How kind of you."], "sot": ["Åh, vad gulligt!", "Oh, how cute!"], "sota": ["Åh, vad gulligt!", "Oh, how cute!"], "jattesot": ["Åh, vad gulligt!", "Oh, how cute!"], "gullig": ["Åh, vad gulligt!", "Oh, how cute!"], "mysig": ["Ja, det är mysigt!", "Yes, it's cosy!"], "harlig": ["Ja, verkligen härligt!", "Yes, really lovely!"], "skon": ["Ja, det är skönt!", "Yes, it's nice!"], "dyrt": ["Jaså, tycker du det? Vi har billigare saker också.", "Oh, do you think so? We have cheaper things too."], "jattedyrt": ["Jaså, tycker du det? Vi har billigare saker också.", "Oh, do you think so? We have cheaper things too."]}


## Says the reaction to a sentence (see _reaction_in). The caller checks that there is one.
static func _react(r: Dictionary, text: String) -> void:
	var rx: Array = _reaction_in(text)
	r["answered"] = true
	_say(r, str(rx[0]), str(rx[1]))


## The next of several ways to say a thing, counted per key, so the same line is not said twice (0.9.67).
static func _nth(st: Dictionary, key: String, options: Array) -> Array:
	var used: int = int(st.get(key, 0))
	st[key] = used + 1
	return options[used % len(options)]


## One of several ways to say the same thing. Each set of ways is used in turn within the talk, so the same line is not
## said twice in a row (0.9.73; before, the turn count chose, and a talk could repeat itself).
static func _turn_pick(st: Dictionary, options: Array) -> Array:
	return _nth(st, "pick " + str(options[0][0]), options)


## The hint for a help request (0.9.73), in English like the other tips. Scene data comes from data/sv/scenes.json.
## Beginners (tutor level 1) get the goal and a sentence to try at once. Higher levels get the goal the first time,
## and the sentence to try when they ask again, which the scene's own check tests.
static func _hint(scene: Dictionary, asked_before: int, level: int) -> String:
	if len(scene) == 0:
		return "Tell them what you need: say what you want, like «Jag vill ha ..., tack.», then ask your question."
	var goal: String = "Goal: " + str(scene.get("goal_en", ""))
	if str(scene.get("model_sv", "")) == "":
		return goal
	var model: String = "Try: «" + str(scene["model_sv"]) + "» (" + str(scene.get("model_en", "")) + ")"
	if level <= 1:
		return goal + " " + model
	if asked_before == 0:
		return goal
	return model


## The best cheaper thing of the same kind that the learner can pay for (0.9.57), or {} when there is none.
static func _cheaper(items: Array, money: int, ctx: Dictionary) -> Dictionary:
	if len(items) != 1:
		return {}
	var p: Dictionary = items[0]["p"]
	var owned: Array = ctx.get("owned", [])
	var best: Dictionary = {}
	for q in ctx.get("products", []):
		var pq: Dictionary = q
		if str(pq["cat"]) != str(p["cat"]) or str(pq["id"]) == str(p["id"]) or str(pq["id"]) in owned:
			continue
		var price: int = int(pq["price"])
		if price >= int(p["price"]) or price > money:
			continue
		if len(best) == 0 or price > int(best["price"]):
			best = pq
	return best


# ------------------------------------------------------------ small helpers

static func _new_reply() -> Dictionary:
	return {"parts": [], "parts_en": [], "effects": [], "ask": {}, "ask_pri": 0, "extras": [], "close": false, "understood": true,
		"tip": "", "count": 0, "spent": 0, "came_in": 0, "acked": false, "keep_last": false, "before": {}, "solo": false,
		"business": false, "social": false, "answered": false, "sympathy": false, "reaction": {}, "repair": false, "repeated": false}


static func _say(r: Dictionary, sv: String, en: String) -> void:
	r["parts"].append(sv)
	r["parts_en"].append(en)
	r["count"] = int(r["count"]) + 1


## A courtesy line the shop adds after its answer ("Varsågod! ..."). It is said, but it is the first thing to go when the
## reply is over the word cap (0.9.84).
static func _extra(r: Dictionary, sv: String, en: String) -> void:
	_say(r, sv, en)
	r["extras"].append({"sv": sv, "en": en})


## True when the reply asks a question outside quoted words («…»): a quoted word is not the question (0.9.84).
static func _asks(text: String) -> bool:
	var outside: String = ""
	var quoted: bool = false
	for ch in text:
		if ch == "«":
			quoted = true
		elif ch == "»":
			quoted = false
		elif not quoted:
			outside = outside + ch
	return "?" in outside


## The words the reply would say, with the question and the reaction when they are used (0.9.84).
static func _reply_words(r: Dictionary, use_ask: bool, use_reaction: bool) -> int:
	var text: String = _join(r["parts"], " ")
	if use_ask:
		text = text + " " + str(r["ask"]["sv"])
	if use_reaction:
		text = text + " " + str(r["reaction"]["sv"])
	return Tutor.word_count(text)


## Takes out one whole part (an exact match) from the sv and en lists, keeping them in step (0.9.84).
static func _drop_part(r: Dictionary, text: String) -> void:
	var idx: int = -1
	for i in range(len(r["parts"])):
		if idx < 0 and str(r["parts"][i]) == text:
			idx = i
	if idx >= 0:
		var sv_out: Array = []
		var en_out: Array = []
		for i in range(len(r["parts"])):
			if i != idx:
				sv_out.append(r["parts"][i])
				en_out.append(r["parts_en"][i])
		r["parts"] = sv_out
		r["parts_en"] = en_out


## Takes out the last part, keeping the sv and en lists in step (0.9.84).
static func _drop_last(r: Dictionary) -> void:
	var sv_out: Array = []
	var en_out: Array = []
	for i in range(len(r["parts"]) - 1):
		sv_out.append(r["parts"][i])
		en_out.append(r["parts_en"][i])
	r["parts"] = sv_out
	r["parts_en"] = en_out


## A question to end the turn with. Only the most important one is asked.
static func _ask(r: Dictionary, pri: int, sv: String, en: String, pending: Dictionary) -> void:
	if pri > int(r["ask_pri"]):
		r["ask"] = {"sv": sv, "en": en, "pending": pending}
		r["ask_pri"] = pri


## The sentences of a line, each with its end mark, so a repeat can be left out (0.9.83).
static func _sentences(text: String) -> Array:
	var out: Array = []
	var cur: String = ""
	for i in range(len(text)):
		var ch: String = text[i]
		cur += ch
		if ch in [".", "!", "?"] and (ch != "." or i + 1 >= len(text) or text[i + 1] == " "):
			out.append(cur.strip_edges())
			cur = ""
	if cur.strip_edges() != "":
		out.append(cur.strip_edges())
	return out


static func _finish(st: Dictionary, ctx: Dictionary, r: Dictionary) -> Dictionary:
	# A sentence the talk has already said is not said again ("Musik är härlig." twice reads robotic). Short lines of three
	# words or fewer may repeat, and a reply never loses all of its lines (0.9.83).
	var said: Dictionary = st["spoken"]
	var fresh: Array = []
	var fresh_en: Array = []
	# A repeat ("Kan du säga det igen?") says the line again on purpose, so it is not left out (0.9.83)
	var dedupe_n: int = 0 if (bool(r["repeated"]) or bool(r.get("keep_all", false))) else len(r["parts"])
	var seen_now: Dictionary = {}
	for i in range(dedupe_n):
		var part: String = str(r["parts"][i])
		var part_en: String = str(r["parts_en"][i])
		var sv_sents: Array = _sentences(part)
		var en_sents: Array = _sentences(part_en)
		if len(sv_sents) != len(en_sents):
			sv_sents = [part]
			en_sents = [part_en]
		var kept_sv: Array = []
		var kept_en: Array = []
		var prev_dropped: bool = false
		for j in range(len(sv_sents)):
			var key: String = fold(str(sv_sents[j]).strip_edges().to_lower())
			# The honest "I don't know" is the answer to the question, so it is never dropped as a repeat: without it the reply
			# is a bare "Och du?" (0.9.89)
			if len(words(str(sv_sents[j]))) > 3 and bool(said.get(key, false)) and not ("vet jag inte" in key):
				prev_dropped = true
				continue
			# A sentence said earlier in this same reply is not said twice (0.9.95)
			if bool(seen_now.get(key, false)) and not ("vet jag inte" in key):
				prev_dropped = true
				continue
			seen_now[key] = true
			# "Fortsätt så." only follows the praise it belongs to: when that praise is left out as a repeat, so is this (0.9.95)
			if prev_dropped and key in ["fortsatt sa.", "fortsatt sa!"]:
				prev_dropped = false
				continue
			prev_dropped = false
			said[key] = true
			kept_sv.append(str(sv_sents[j]))
			kept_en.append(str(en_sents[j]))
		if len(kept_sv) > 0:
			fresh.append(_join(kept_sv, " "))
			fresh_en.append(_join(kept_en, " "))
	if len(fresh) > 0:
		r["parts"] = fresh
		r["parts_en"] = fresh_en
	# One question per reply (0.9.84): a repair question or an echo already asks one, so the offer or the name question
	# after it is left out. The learner answers one question at a time.
	var asks_parts: bool = _asks(_join(r["parts"], " "))
	# A repair question ("Vad menar du med «tidningen»?") takes the place of a question after it. A low-priority question
	# (an offer, "Något annat?", the name again, priority under 5) is left out when the reply already asks one. A flow
	# question of priority 5 and up ("När passar det dig?") is still asked (0.9.84)
	var repair_parts: bool = "menar du" in _join(r["parts"], " ").to_lower()
	var use_ask: bool = len(r["ask"]) > 0 and not bool(r["close"]) and not repair_parts and not (asks_parts and int(r["ask_pri"]) < 5)
	var use_reaction: bool = len(r["reaction"]) > 0 and not bool(r["close"])
	if use_reaction and asks_parts and _asks(str(r["reaction"]["sv"])):
		use_reaction = false
	# Word cap (0.9.84): the reply stays within the word cap of the learner's tutor level. What goes first: the reaction,
	# the question, the shop's courtesy lines (last one first), then whole parts from the end. The first part, which
	# answers, is never dropped.
	var tut: Dictionary = ctx.get("tutor", {})
	var cap: int = Tutor.word_cap(int(tut.get("level", 4)))
	if use_reaction and _reply_words(r, use_ask, use_reaction) > cap:
		use_reaction = false
	if use_ask and _reply_words(r, use_ask, use_reaction) > cap:
		use_ask = false
	var k: int = len(r["extras"]) - 1
	while k >= 0 and _reply_words(r, use_ask, use_reaction) > cap:
		_drop_part(r, str(r["extras"][k]["sv"]))
		k = k - 1
	while len(r["parts"]) > 1 and _reply_words(r, use_ask, use_reaction) > cap:
		_drop_last(r)
	if use_ask:
		r["parts"].append(str(r["ask"]["sv"]))
		r["parts_en"].append(str(r["ask"]["en"]))
		st["pending"] = r["ask"]["pending"]
		if str(st["pending"].get("t", "")) == "q":
			st["last_q"] = str(st["pending"].get("id", ""))
		elif str(st["pending"].get("t", "")) == "how":
			st["last_q"] = "how"
		else:
			st["last_q"] = ""
		if str(st["pending"].get("t", "")) == "more":
			st["more_asked"] = int(st["more_asked"]) + 1
	if not use_ask and len(st["pending"]) == 0:
		st["last_q"] = ""
	if use_reaction:
		r["parts"].append(str(r["reaction"]["sv"]))
		r["parts_en"].append(str(r["reaction"]["en"]))
	var sv: String = _join(r["parts"], " ")
	var en: String = _join(r["parts_en"], " ")
	if not bool(r["keep_last"]):
		st["last_sv"] = sv
		st["last_en"] = en
		# the question this reply asked, so "say it again" can repeat just that (0.9.68)
		var asked: bool = use_ask
		st["last_question_sv"] = str(r["ask"]["sv"]) if asked else ""
		st["last_question_en"] = str(r["ask"]["en"]) if asked else ""
		st["last_repair"] = bool(r["repair"])
		if not bool(r["repair"]):
			st["real_sv"] = sv
			st["real_en"] = en
			st["real_q_sv"] = str(r["ask"]["sv"]) if asked else ""
			st["real_q_en"] = str(r["ask"]["en"]) if asked else ""
	return {"sv": sv, "en": en, "effects": r["effects"], "close": bool(r["close"]), "understood": bool(r["understood"]), "tip": str(r["tip"])}


static func _service_opener(ctx: Dictionary) -> Array:
	var service: String = str(ctx.get("service", ""))
	var mood: String = str(ctx.get("mood", "kind"))
	if mood == "grumpy":
		if service == "gym":
			return ["Hej. Ska du träna?", "Hi. Are you working out?"]
		return ["Hej. Vad vill du ha?", "Hi. What would you like?"]
	if service == "cafe" or service == "restaurant":
		return ["Vad får det lov att vara?", "What can I get you?"]
	if service == "food":
		return ["Kan jag hjälpa dig med något?", "Can I help you with anything?"]
	if service == "ticket":
		return ["Vad kan jag hjälpa dig med?", "What can I help you with?"]
	if service == "gym":
		return ["Ska du träna idag?", "Are you working out today?"]
	if service == "library":
		return ["Letar du efter en bok?", "Are you looking for a book?"]
	if service == "sfi":
		return ["Välkommen till SFI! Kan jag hjälpa dig med något?", "Welcome to SFI! Can I help you with anything?"]
	if service == "shed":
		return ["Vad roligt att du kom! Kan jag hjälpa dig med något?", "How nice that you came! Can I help you with anything?"]
	return ["Säg till om du behöver hjälp.", "Tell me if you need help."]


static func _fact_reply(m: Dictionary, r: Dictionary) -> void:
	var pair: Array = FACT_REPLY.get(str(m.get("w", "")), [])
	if len(pair) >= 2:
		_say(r, str(pair[0]), str(pair[1]))


static func _state_reply(m: Dictionary, r: Dictionary) -> void:
	var pair: Array = STATE_REPLY.get(str(m.get("w", "")), [])
	if len(pair) >= 2:
		_say(r, str(pair[0]), str(pair[1]))


static func _why_reply(ctx: Dictionary, r: Dictionary) -> void:
	if bool(ctx.get("at_work", false)):
		_say(r, "Jag jobbar här. Och du, varför är du här?", "I work here. And you, why are you here?")
	else:
		_say(r, "Jag hänger bara här. Och du, varför är du här?", "I'm just hanging around here. And you, why are you here?")


static func _kin_reply(m: Dictionary, ctx: Dictionary, r: Dictionary) -> void:
	var w: String = str(m.get("w", ""))
	var prof: Dictionary = ctx.get("profile", {})
	var line: Array = []
	if w in PETS:
		line = prof.get("pet", [])
	else:
		line = prof.get("family", [])
	if len(line) >= 2:
		_say(r, str(line[0]), str(line[1]))
		return
	var pair: Array = KIN_REPLY.get(w, [])
	if len(pair) >= 2:
		_say(r, str(pair[0]), str(pair[1]))


static func _default_profile(key: String, ctx: Dictionary) -> Array:
	if key == "live":
		return ["Jag bor här i Solberga.", "I live here in Solberga."]
	if key == "work":
		if str(ctx.get("service", "")) != "":
			return ["Jag jobbar här.", "I work here."]
		return ["Jag jobbar i stan.", "I work in town."]
	if key == "free":
		return ["Jag tränar ibland och handlar mat i helgen.", "I sometimes work out and shop for food at the weekend."]
	if key == "like":
		return ["Jag gillar att prata med folk.", "I like talking to people."]
	return ["Jag kommer från Solberga.", "I'm from Solberga."]


static func _recip_kind(id: String) -> String:
	if id == "r_name":
		return "q_name"
	if id == "r_live":
		return "q_live"
	if id == "r_work":
		return "q_work"
	if id == "d_free":
		return "q_free"
	if id == "r_like":
		return "q_like"
	if id == "r_from" or id == "d_from":
		return "q_from"
	if id == "d_long":
		return "q_long"
	return "recip"


static func _told_key(key: String) -> String:
	if key == "free":
		return "like"
	return key


static func _pick_option(f: Array, options: Array) -> Dictionary:
	var hits: Array = find_products(f, options)
	if len(hits) == 1:
		return hits[0]["p"]
	var order: Dictionary = {"forsta": 0, "ena": 0, "andra": 1, "tredje": 2, "sista": len(options) - 1}
	for w in f:
		if str(w) in order and int(order[str(w)]) < len(options):
			return options[int(order[str(w)])]
	if "billigaste" in f or "billiga" in f:
		var cheap: Dictionary = options[0]
		for o in options:
			if int(o["price"]) < int(cheap["price"]):
				cheap = o
		return cheap
	return {}


## "två kaffe", "en kanelbulle": the thing with its number.
static func _counted(p: Dictionary, qty: int) -> String:
	if qty <= 1:
		return str(p["say"])
	return str(NUM_WORD[qty]) + " " + str(p.get("pl", str(p["name"]).to_lower()))


static func _counted_en(p: Dictionary, qty: int) -> String:
	if qty <= 1:
		return str(p["name_en"])
	return str(qty) + " × " + str(p["name_en"])


## "kaffe, te och kanelbulle": what a place sells, at most six things by name.
static func _name_list(products: Array) -> String:
	var names: Array = []
	for p in products:
		if len(names) < 6:
			names.append(_plain(str(p["name"])).to_lower())
	if len(products) > 6:
		return _join(names, ", ") + " och mycket mer"
	return _and_list(names)


static func _name_list_en(products: Array) -> String:
	var names: Array = []
	for p in products:
		if len(names) < 6:
			names.append(_plain(str(p["name_en"])))
	if len(products) > 6:
		return _join(names, ", ") + " and much more"
	return _and_list_en(names)


## A name without what is in brackets after it: "Fika (kaffe och bulle)" gives "Fika".
static func _plain(name: String) -> String:
	var cut: int = name.find(" (")
	if cut > 0:
		return name.left(cut)
	return name


## "En röd t-shirt för 179 kronor, en blå t-shirt för 179 kronor": when every price is the same, it is said once (0.9.67).
static func _priced_list(products: Array) -> String:
	if _same_price(products):
		var same: Array = []
		for p in products:
			same.append(str(p["say"]))
		return "Jag har " + _or_join(same, "eller") + ". Det kostar " + str(int(products[0]["price"])) + " kronor styck"
	var names: Array = []
	for p in products:
		names.append(str(p["say"]) + " för " + str(int(p["price"])) + " kronor")
	return "Jag har " + _or_join(names, "eller")


static func _priced_list_en(products: Array) -> String:
	if _same_price(products):
		var same: Array = []
		for p in products:
			same.append(str(p["name_en"]))
		return "I have " + _or_join(same, "or") + ". They cost " + str(int(products[0]["price"])) + " kronor each"
	var names: Array = []
	for p in products:
		names.append(str(p["name_en"]) + " for " + str(int(p["price"])) + " kronor")
	return "I have " + _or_join(names, "or")


## True when a price asked in this turn is already said with a purchase in the same turn: "En kaffe, tack. Hur mycket
## kostar den?" (0.9.67). An asked price with no purchase is not covered and is still said.
static func _price_said_already(m: Dictionary, moves: Array) -> bool:
	var items: Array = m.get("items", [])
	if len(items) == 0:
		return _has_kind(moves, "buy")
	for it in items:
		var pid: String = str(it["p"]["id"])
		var found: bool = false
		for b in moves:
			if str(b["k"]) == "buy":
				for bi in b["items"]:
					if str(bi["p"]["id"]) == pid:
						found = true
		if not found:
			return false
	return true


## True when there are two or more things and they all cost the same (0.9.67).
static func _same_price(products: Array) -> bool:
	if len(products) < 2:
		return false
	for p in products:
		if int(p["price"]) != int(products[0]["price"]):
			return false
	return true


static func _or_list(products: Array) -> String:
	var names: Array = []
	for p in products:
		names.append(_cap(str(p["say"])) if len(names) == 0 else str(p["say"]))
	return _or_join(names, "eller")


static func _or_list_en(products: Array) -> String:
	var names: Array = []
	for p in products:
		names.append(_cap(str(p["name_en"])) if len(names) == 0 else str(p["name_en"]))
	return _or_join(names, "or")


static func _and_list(names: Array) -> String:
	return _or_join(names, "och")


static func _and_list_en(names: Array) -> String:
	return _or_join(names, "and")


## "a", "a och b", "a, b och c".
static func _or_join(names: Array, word: String) -> String:
	if len(names) == 0:
		return ""
	if len(names) == 1:
		return str(names[0])
	var head: Array = []
	for i in range(len(names) - 1):
		head.append(str(names[i]))
	return _join(head, ", ") + " " + word + " " + str(names[len(names) - 1])


static func _cap(s: String) -> String:
	if s == "":
		return s
	return s.left(1).to_upper() + s.substr(1)


## The same sentence with a small first letter (after "Förresten, ").
static func _low(s: String) -> String:
	if s == "":
		return s
	return s.left(1).to_lower() + s.substr(1)


static func _bare(tok: String) -> String:
	var t: String = tok.to_lower()
	for mark in STRIP_MARKS:
		t = t.replace(str(mark), "")
	return fold(t)


static func _join(parts: Array, sep: String) -> String:
	var out: String = ""
	for i in range(len(parts)):
		if i > 0:
			out += sep
		out += str(parts[i])
	return out


## The words from `start` on, without the words in `skip`.
static func _rest(f: Array, start: int, skip: Array) -> Array:
	var out: Array = []
	for i in range(start, len(f)):
		if not (str(f[i]) in skip):
			out.append(str(f[i]))
	return out


## The words of `seg` that come after the first word in `keys`, as they were
## written (capital letters and å ä ö kept), without the words in `skip`.
static func _raw_after(seg: String, keys: Array, skip: Array) -> String:
	var clean: String = seg
	for mark in STRIP_MARKS:
		clean = clean.replace(str(mark), " ")
	var out: Array = []
	var on: bool = false
	for t in clean.split(" ", false):
		var w: String = fold(str(t).to_lower())
		if on:
			if not (w in skip):
				out.append(str(t))
		elif w in keys:
			on = true
	return _join(out, " ")


static func _has_kind(moves: Array, kind: String) -> bool:
	for m in moves:
		if str(m["k"]) == kind:
			return true
	return false


static func _at(f: Array, w: String) -> int:
	for i in range(len(f)):
		if str(f[i]) == w:
			return i
	return -1


static func _any(f: Array, keys: Array) -> bool:
	for k in keys:
		if str(k) in f:
			return true
	return false


## True when every word is one of `allowed`.
static func _only(f: Array, allowed: Array) -> bool:
	for w in f:
		if not (str(w) in allowed):
			return false
	return len(f) > 0


## Is the phrase (folded words with spaces between) in the words, in order and together?
static func _ph(f: Array, phrase: String) -> bool:
	return _ph_at(f, phrase) >= 0


## True when one of the folded words `f` is in `words` (0.9.38).
static func _any_word(f: Array, words: Array) -> bool:
	for w in f:
		if str(w) in words:
			return true
	return false


static func _ph_at(f: Array, phrase: String) -> int:
	var need: Array = []
	for w in phrase.split(" ", false):
		need.append(str(w))
	var n: int = len(need)
	if n == 0 or n > len(f):
		return -1
	for i in range(len(f) - n + 1):
		var ok: bool = true
		for j in range(n):
			if str(f[i + j]) != str(need[j]):
				ok = false
				break
		if ok:
			return i
	return -1


## Edit distance between two words.
static func _lev(a: String, b: String) -> int:
	var n: int = len(a)
	var m: int = len(b)
	if n == 0:
		return m
	if m == 0:
		return n
	var prev: Array = []
	for j in range(m + 1):
		prev.append(j)
	for i in range(1, n + 1):
		var cur: Array = [i]
		for j in range(1, m + 1):
			var cost: int = 0 if a[i - 1] == b[j - 1] else 1
			cur.append(min(min(int(prev[j]) + 1, int(cur[j - 1]) + 1), int(prev[j - 1]) + cost))
		prev = cur
	return int(prev[m])
