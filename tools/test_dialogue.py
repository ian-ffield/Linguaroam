#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Runs the talk engine (scripts/core/dialogue.gd) without Godot.

Usage:  python3 tools/test_dialogue.py          (all checks)
        python3 tools/test_dialogue.py -v       (also prints every talk)

dialogue.gd is written in a plain subset of GDScript. This tool turns it into
Python line by line, then plays whole conversations against it and checks what
the people answer and what happens (a ticket is sold, a shift starts, the talk
ends). Exit code 0 = all good, 1 = a check failed.
"""
import json, os, re, sys
from types import SimpleNamespace

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERBOSE = "-v" in sys.argv


def to_python(src: str) -> str:
    out = []
    for line in src.split("\n"):
        if line.startswith("extends ") or line.startswith("class_name "):
            continue
        if re.match(r"^const \w+ := preload\(", line):
            continue  # the module is loaded by load_engine() and passed in by name
        m = re.match(r"^(\s*)static func (\w+)\((.*)\)\s*->\s*[\w\[\]]+\s*:\s*$", line)
        if m:
            args = []
            for a in [a.strip() for a in m.group(3).split(",") if a.strip()]:
                name = a.split(":")[0].strip()
                default = (" = " + a.split("=", 1)[1].strip()) if "=" in a else ""
                args.append(name + default)
            out.append("%sdef %s(%s):" % (m.group(1), m.group(2), ", ".join(args)))
            continue
        line = re.sub(r"^(\s*)var (\w+)\s*:\s*[\w\[\]]+\s*=", r"\1\2 =", line)
        line = re.sub(r"^const (\w+)\s*:\s*\w+\s*=", r"\1 =", line)
        line = line.replace(".to_lower()", ".lower()").replace(".to_upper()", ".upper()")
        line = line.replace(".strip_edges()", ".strip()").replace(".begins_with(", ".startswith(")
        line = line.replace(".ends_with(", ".endswith(").replace('.split(" ", false)', ".split()")
        line = re.sub(r"\.left\(([^()]+)\)", r"[:\1]", line)
        line = line.replace(".substr(len(key))", "[len(key):]")
        line = re.sub(r"\.substr\(0, (\w+)\)", r"[:\1]", line)
        line = re.sub(r"\.substr\(([^()]+)\)", r"[\1:]", line)
        out.append(line)
    return "\n".join(out)


def load_module(name):
    """Runs one plain-subset script from scripts/core and returns its functions and constants as a module-like object."""
    src = open(os.path.join(ROOT, "scripts", "core", name), encoding="utf-8").read()
    env = {"true": True, "false": False, "null": None}
    exec(compile(to_python(src), name, "exec"), env)
    return SimpleNamespace(**{k: v for k, v in env.items() if not k.startswith("__")})


def load_engine():
    src = open(os.path.join(ROOT, "scripts", "core", "dialogue.gd"), encoding="utf-8").read()
    env = {"true": True, "false": False, "null": None}
    # const NAME := preload("res://scripts/core/FILE.gd") makes NAME a module the talk uses (0.9.73: tutor.gd)
    for name, fname in re.findall(r'^const (\w+) := preload\("res://scripts/core/([\w.]+)"\)', src, re.M):
        env[name] = load_module(fname)
    exec(compile(to_python(src), "dialogue.gd", "exec"), env)
    return env


TUTOR = load_module("tutor.gd")
SCENES = json.load(open(os.path.join(ROOT, "data", "sv", "scenes.json"), encoding="utf-8"))


def products(cats, kiosk_only_food=False):
    """The same list Life.products_for() makes (scripts/autoload/life.gd)."""
    life = json.load(open(os.path.join(ROOT, "data", "sv", "life.json"), encoding="utf-8"))
    out = []
    for cat in cats:
        items = life.get(cat, [])
        if cat == "bike":
            items = [{"id": "bicycle", "name": "Cykel", "name_en": "bicycle", "price": life["bike_price"],
                      "words": ["cykel", "cykeln"], "say": "en cykel", "pl": "cyklar"}]
        for it in items:
            if cat == "food" and kiosk_only_food and not it.get("kiosk"):
                continue
            name = it["name"]
            sec = life.get("sections", {}).get(it.get("section", ""), {})
            out.append({"cat": cat, "id": it["id"], "name": name, "name_en": it["name_en"], "price": int(it["price"]),
                        "words": [w.lower() for w in it.get("words", [name.lower()])],
                        "say": it.get("say", name.lower()), "pl": it.get("pl", name.lower()),
                        "def": it.get("def", it.get("say", name.lower())),
                        "where_sv": sec.get("sv", ""), "where_en": sec.get("en", ""),
                        "section": it.get("section", ""), "restaurant": bool(it.get("restaurant", False))})
    return out


ALL = products(["food", "cafe", "ticket", "clothes", "furniture", "bike"])


def cafe_range():
    """The café's own shelves: the cafe list without the restaurant's food (Life.products_for_service "cafe", 0.9.72)."""
    life = json.load(open(os.path.join(ROOT, "data", "sv", "life.json"), encoding="utf-8"))
    junk = set(it["id"] for it in life["cafe"] if it.get("restaurant"))
    return [p for p in products(["cafe"]) if p["id"] not in junk]
PEOPLE = {
    "erik": {"name": "Erik", "mood": "grumpy", "service": "ticket", "place": "station",
             "products": products(["ticket", "food"], True), "work": "ok", "pay": 90,
             "profile": {"live": ["Det är privat.", "That's private."], "work": ["Jag säljer biljetter. I trettio år.", "I sell tickets. For thirty years."]}},
    "astrid": {"name": "Astrid", "mood": "kind", "service": "cafe", "place": "cafe", "products": cafe_range(), "work": "ok", "pay": 70,
               "profile": {"live": ["Jag bor ovanför konditoriet.", "I live above the café."], "from": ["Jag kommer från Göteborg.", "I'm from Gothenburg."]}},
    "maja": {"name": "Maja", "mood": "shy", "service": "food", "place": "shop", "products": products(["food"]), "work": "ok", "pay": 85},
    "viktor": {"name": "Viktor", "mood": "grumpy", "service": "gym", "place": "gym", "products": [], "work": "level", "work_level": 3,
               "member_price": 150, "member_days": 0},
    "elsa": {"name": "Elsa", "mood": "chatty", "service": "", "place": "", "products": [], "work": "none",
             "profile": {"like": ["Jag gillar gitarr och dansbandsmusik!", "I like guitar and dance-band music!"], "from": ["Jag kommer från Umeå.", "I'm from Umeå."]}},
}


SHOP_WORDS = json.load(open(os.path.join(ROOT, "data", "sv", "life.json"), encoding="utf-8")).get("shop_words", {})


GLOSSARY: dict = {}  # Swedish word form (folded) -> English, built as conversation_panel.gd _build_glossary does (0.9.73)
EN_SV: dict = {}     # English word -> Swedish, the same way


def build_glossary(eng):
    lex = json.load(open(os.path.join(ROOT, "data", "sv", "lexicon.json"), encoding="utf-8"))
    for w in lex["words"]:
        en = str(w.get("en", ""))
        for form in w.get("forms", []):
            GLOSSARY[eng["fold"](str(form).lower())] = en
        key = en.lower()
        if key.startswith("to "):
            key = key[3:]
        cut = key.find(" (")
        if cut > 0:
            key = key[:cut]
        if key != "" and key not in EN_SV:
            EN_SV[key] = str(w.get("sv", ""))


PROFILES = json.load(open(os.path.join(ROOT, "data", "sv", "chat.json"), encoding="utf-8"))["profiles"]


def ctx_for(who, at_work=True, **more):
    # Any profile without a PEOPLE entry (chat.json has more NPCs) gets the neutral base of Maja, with its own name
    c = dict(PEOPLE[who]) if who in PEOPLE else dict(PEOPLE["maja"], name=who.title())
    # The game passes the NPC's profile from chat.json (conversation_panel.gd _talk_ctx), so the harness does too
    c["profile"] = PROFILES.get(who, c.get("profile", {}))
    c.update({"at_work": at_work, "kronor": 300, "hour": 14.0, "weather": "sun", "met": False, "you_name": "",
              "basket": [], "owned": [], "all_products": ALL, "glossary": GLOSSARY, "en_sv": EN_SV})
    c.update(more)
    # What the shop calls its goods (Life.shop_words, 0.9.56): the place's service decides it
    c["shop_words"] = SHOP_WORDS.get(str(c.get("service", "")), {})
    # The scene's goal for the hint (Content.scene_for, 0.9.73) and the tutor part of the context (level A1, tips on)
    c["scene"] = SCENES.get(str(c.get("service", "")), {})
    c.setdefault("tutor", TUTOR.profile("A1", True, False))
    return c


FAILS = []
STATS = {"replies": 0, "longest": 0}  # every NPC reply checked, and the longest one in words (0.9.73)


class Talk:
    def __init__(self, eng, title, ctx, open_it=True):
        self.eng, self.ctx, self.title = eng, ctx, title
        self.st = eng["new_state"]()
        self.log = []
        self.last = None
        if open_it:
            self.last = eng["opening"](self.st, ctx)
            self.log.append(("  " + ctx["name"], self.last["sv"]))

    def say(self, text, has=None, hasnt=None, effect=None, no_effect=False, close=None, understood=None,
            tip_has=None, tip_hasnt=None):
        r = self.eng["turn"](text, self.st, self.ctx)
        self.last = r
        self.log.append(("  You", text))
        note = ""
        if r["effects"]:
            note = "   " + str([e for e in r["effects"]])
        if r["tip"]:
            note += "   [tip: " + r["tip"] + "]"
        self.log.append(("  " + self.ctx["name"], r["sv"] + note + ("   [talk ends]" if r["close"] else "")))
        def fail(msg):
            FAILS.append("%s: after «%s»: %s\n      got: %s" % (self.title, text, msg, r["sv"]))
        for h in ([tip_has] if isinstance(tip_has, str) else (tip_has or [])):
            if h.lower() not in r["tip"].lower():
                fail("expected «%s» in the tip, got «%s»" % (h, r["tip"]))
        if tip_hasnt is not None and tip_hasnt.lower() in r["tip"].lower():
            fail("did not expect «%s» in the tip" % tip_hasnt)
        # The length budget (0.9.73): an NPC's reply has at most as many words as the learner's level allows
        level = int(self.ctx.get("tutor", {}).get("level", 2))
        cap = TUTOR.word_cap(level)
        STATS["replies"] += 1
        STATS["longest"] = max(STATS["longest"], TUTOR.word_count(r["sv"]))
        if TUTOR.word_count(r["sv"]) > cap:
            fail("%d words, more than %d for level %d" % (TUTOR.word_count(r["sv"]), cap, level))
        for h in ([has] if isinstance(has, str) else (has or [])):
            if h.lower() not in r["sv"].lower():
                fail("expected «%s» in the answer" % h)
        for h in ([hasnt] if isinstance(hasnt, str) else (hasnt or [])):
            if h.lower() in r["sv"].lower():
                fail("did not expect «%s» in the answer" % h)
        if effect is not None:
            if not any(all(e.get(k) == v for k, v in effect.items()) for e in r["effects"]):
                fail("expected the effect %s, got %s" % (effect, r["effects"]))
        if no_effect and [e for e in r["effects"] if e["type"] not in ("name", "slow", "slower", "english")]:
            fail("expected nothing to happen, got %s" % r["effects"])
        if close is not None and r["close"] != close:
            fail("expected close=%s" % close)
        if understood is not None and r["understood"] != understood:
            fail("expected understood=%s" % understood)
        if r["sv"].count("?") > 1 and "«" not in r["sv"]:
            fail("more than one question in a turn")
        if r["sv"].strip() == "" or "  " in r["sv"]:
            fail("empty or badly joined answer")
        return r

    def show(self):
        print("\n== " + self.title)
        for who, line in self.log:
            print("%-9s %s" % (who + ":", line))


def main():
    eng = load_engine()
    build_glossary(eng)
    talks = []

    # 1. The station: a name and a request in one turn, then the ticket sequence to its close.
    t = Talk(eng, "Station: name + ticket in one turn", ctx_for("erik")); talks.append(t)
    t.say("jag heter ian. Kan jag köp biljett?", has=["Ian", "Vilken", "43", "180"], no_effect=True)
    t.say("enkel", has=["43 kronor", "biljett"], effect={"type": "buy", "cat": "ticket", "id": "enkel"})
    t.say("nej tack", hasnt="?", no_effect=True, close=False)
    t.say("hej då", has="Hej då", close=True)

    t = Talk(eng, "Station: one-turn order with a destination", ctx_for("erik")); talks.append(t)
    t.say("En biljett till Uppsala, tack.", effect={"type": "buy", "id": "enkel"}, has="Något annat?")
    t.say("Vad kostar ett dagkort?", has="180", no_effect=True)
    t.say("När går tåget?", has="12.05", no_effect=True)
    t.say("Tack, det var allt.", close=True)

    t = Talk(eng, "Station: typo, repair and choosing by position", ctx_for("erik")); talks.append(t)
    t.say("jag vill ha en bilett", has="Vilken", no_effect=True)
    t.say("vad sa du?", has="Jag sa", effect={"type": "slow"})
    t.say("den andra", effect={"type": "buy", "id": "dagkort"})

    t = Talk(eng, "Station: not enough money", ctx_for("erik", kronor=20)); talks.append(t)
    t.say("ett dagkort tack", has=["180", "20", "Tyvärr"], no_effect=True)

    # 2. The café
    t = Talk(eng, "Café: the learner's own wording", ctx_for("astrid")); talks.append(t)
    t.say("kan jag ha en kopp kaffe", effect={"type": "buy", "id": "kaffe", "qty": 1}, has=["40 kronor", "Något annat?"])
    t.say("ja, två bullar", effect={"type": "buy", "id": "kanelbulle", "qty": 2}, has=["två kanelbullar", "90"])
    t.say("nej tack det är bra så", close=False, hasnt="?")
    t.say("tack detsamma", close=True)

    t = Talk(eng, "Café: greeting, question, list, two things at once", ctx_for("astrid")); talks.append(t)
    t.say("Hej! Hur mår du?", has=["mår bra", "Och du?"], no_effect=True)
    t.say("Bra tack. Vad har ni?", has=["Vad bra", "kaffe", "kanelbulle", "Vad vill du ha?"], no_effect=True)
    t.say("en kaffe och en bulle", effect={"type": "buy", "id": "kanelbulle"}, has="85 kronor")
    t.say("Har ni mjölk?", has=["mataffären"], no_effect=True)
    t.say("Kan jag jobba här?", has=["70 kronor", "Vill du börja nu?"], no_effect=True)
    t.say("ja", effect={"type": "work"}, close=True)

    t = Talk(eng, "Café: outside, the owner asks you in", ctx_for("astrid", at_work=False), open_it=False); talks.append(t)
    t.say("Hej! En kaffe, tack.", has="Kom in", no_effect=True)

    # 2a. A passer-by who is given a name and a question in one turn answers the question (0.9.38)
    t = Talk(eng, "Passer-by: name and a question in one turn",
             ctx_for("elsa", at_work=False, profile={}, service="", products=[], work="none", place="")); talks.append(t)
    t.say("jag heter ian. Kommer du ifrån?", has=["Ian", "Solberga"], hasnt="förstod inte", no_effect=True)

    # 2a2. The nurse at the hospital desk: a question about her work is answered, not taken as a place (0.9.38)
    nurse = json.load(open(os.path.join(ROOT, "data", "sv", "chat.json"), encoding="utf-8"))["profiles"]["nurse"]
    t = Talk(eng, "Nurse: where do you work, asked after a where-from question",
             ctx_for("elsa", at_work=True, profile=nurse, service="hospital", products=[], work="none", place="hospital")); talks.append(t)
    t.say("Hej! Jag heter Ian. Kommer du ifrån?", has=["Ian", "Göteborg"], no_effect=True)
    t.say("Var jobbar du?", has="sjukhuset", hasnt="från Var", no_effect=True)

    # 2b. The bakery shares the grocery's service but sells only the bread shelf (0.9.37)
    bakery_range = [p for p in products(["food"]) if p["id"] in ("brod", "smorgas", "ragbrod", "wienerbrod")]
    t = Talk(eng, "Bakery: only bread, not the grocery's range", ctx_for("maja", products=bakery_range, place="shop")); talks.append(t)
    t.say("Hej! Vad har ni?", has=["rågbröd", "wienerbröd"], no_effect=True)
    t.say("Har ni mjölk?", has="mataffären", hasnt="kylen", no_effect=True)
    t.say("Ett rågbröd, tack.", effect={"type": "buy", "cat": "food", "id": "ragbrod"}, has="40 kronor")

    # 2c. The pharmacy sells toothpaste and supplements (0.9.38); the restaurant sells its junk food and salad
    pharm = products(["pharmacy"])
    t = Talk(eng, "Pharmacy: toothpaste, then a buy", ctx_for("maja", products=pharm, place="pharmacy", service="pharmacy")); talks.append(t)
    t.say("Hej! Vad har ni?", has=["tandkräm", "kosttillskott"], no_effect=True)
    t.say("Har ni tandkräm?", has="hyllan till höger", no_effect=True)
    t.say("En tandkräm, tack.", effect={"type": "buy", "cat": "pharmacy", "id": "tandkram"}, has="49 kronor")
    rest = [p for p in products(["cafe"]) if p["id"] in ("pizza", "gronsallad", "lask")]
    t = Talk(eng, "Restaurant: pizza or salad", ctx_for("astrid", products=rest, place="cafe", service="restaurant")); talks.append(t)
    t.say("Hej! Vad har ni?", has=["pizza", "grönsallad"], no_effect=True)
    t.say("En pizza, tack.", effect={"type": "buy", "cat": "cafe", "id": "pizza"}, has="140 kronor")

    # 3. The grocery store
    t = Talk(eng, "Grocery: where things are, then an order", ctx_for("maja")); talks.append(t)
    t.say("Ursäkta, var finns mjölken?", has=["Mjölken finns i kylen"], no_effect=True)
    t.say("Jag vill köpa mjölk och bröd", effect={"type": "buy", "id": "brod"}, has="58 kronor")
    t.say("Har ni fisk?", has=["tyvärr", "Vi har"], no_effect=True)
    t.say("Vad kostar bananerna?", has="25 kronor", no_effect=True)

    basket = [p for p in products(["food"]) if p["id"] in ("mjolk", "apple")] + [p for p in products(["food"]) if p["id"] == "mjolk"]
    t = Talk(eng, "Grocery: paying for a basket at the till", ctx_for("maja", basket=basket)); talks.append(t)
    if "66 kronor" not in t.last["sv"] or "två liter mjölk" not in t.last["sv"].lower():
        FAILS.append("basket opening: " + t.last["sv"])
    t.say("Ja, med kort.", effect={"type": "pay_basket"}, has="kvitto")
    t.say("Nej tack. Hej då!", close=True)

    # 3b. Card or cash at the till (0.9.75): the till names both, the method is kept, and a bare "yes" asks again
    t = Talk(eng, "Grocery: the till names card and cash", ctx_for("maja", basket=basket)); talks.append(t)
    if "kort eller kontant" not in t.last["sv"]:
        FAILS.append("till question should name card or cash: " + t.last["sv"])
    t.say("Ja.", has="Med kort eller kontant", hasnt="Tack", no_effect=True)
    t.say("Kontant, tack.", effect={"type": "pay_basket", "method": "cash"}, has=["kontanter", "kvitto"])
    t.say("Nej tack. Hej då!", close=True)

    t = Talk(eng, "Grocery: 'med kort' pays by card", ctx_for("maja", basket=basket)); talks.append(t)
    t.say("Med kort, tack.", effect={"type": "pay_basket", "method": "card"}, has="kvitto")
    t.say("Nej tack. Hej då!", close=True)

    t = Talk(eng, "Café: 'can I pay in cash?' after a sale", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("En kaffe, tack.", effect={"type": "buy", "id": "kaffe"})
    t.say("Kan jag betala kontant?", has="kontanter", hasnt="Vad vill du köpa", no_effect=True)

    # 4. The gym
    t = Talk(eng, "Gym: card, and a job that needs a higher level", ctx_for("viktor")); talks.append(t)
    t.say("Jag vill köpa ett gymkort", has=["150 kronor", "Vill du köpa ett?"], no_effect=True)
    t.say("ja tack", effect={"type": "membership"})
    t.say("Har du ett jobb åt mig?", has="Inte än", no_effect=True)

    # 5. Small talk in the street
    t = Talk(eng, "Street: first meeting with a chatty person", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej! Jag heter Ian.", has="Trevligt att träffas, Ian", effect={"type": "name", "name": "Ian"})
    t.say("Jag kommer från USA. Och du?", has=["från USA", "Umeå"])
    t.say("Vad gillar du?", has="gitarr")
    t.say("Jag gillar musik", has="Musik")
    t.say("Var ligger biblioteket?", has="Biblioteket ligger")
    t.say("Vad är klockan?", has="två")
    t.say("Jag måste gå nu", close=True)

    t = Talk(eng, "Street: someone you know, feelings both ways", ctx_for("elsa", at_work=False, met=True, you_name="Ian")); talks.append(t)
    if "Ian" not in t.last["sv"]:
        FAILS.append("known name not used in the opening: " + t.last["sv"])
    t.say("Inte så bra. Jag är trött. Och du?", has=["Åh nej", "mår bra"], hasnt="Jättebra")
    t.say("okej", close=False)

    # 6. Repair when the person does not understand, and when you do not
    t = Talk(eng, "Repair: not understood twice, then help", ctx_for("astrid")); talks.append(t)
    t.say("blorp snurgel", has=["snurgel", "Vad menar du med"], understood=False, no_effect=True)
    t.say("zzz qqq", understood=False)
    t.say("xxx yyy", has="till exempel", understood=False)
    t.say("Jag förstår inte", has="långsamt", effect={"type": "english"})
    t.say("Vad betyder kopp?", has="cup")
    t.say("Kan du prata långsammare?", effect={"type": "slower"})
    t.say("Jag heter Ian. Flurb glorp.", has=["Ian", "glorp"], understood=True)

    # 0.9.49: things the learner tells about their own life are answered with their own words
    t = Talk(eng, "Statement: a thing you have", ctx_for("astrid")); talks.append(t)
    t.say("Jag har tre katter och en hund", has=["tre katter och en hund"], hasnt=["Katter är så mysiga"], no_effect=True)
    t = Talk(eng, "Statement: a person who lives somewhere", ctx_for("astrid")); talks.append(t)
    t.say("Min mamma bor i Göteborg", has=["Din mamma bor i Göteborg"], hasnt="Familjen är viktig", no_effect=True)
    t = Talk(eng, "Statement: a thing of yours that is broken", ctx_for("astrid")); talks.append(t)
    t.say("Min cykel är trasig", has=["Din cykel är trasig", "tråkigt"], hasnt="cykelbanor", no_effect=True)
    t = Talk(eng, "Statement: pain", ctx_for("astrid")); talks.append(t)
    t.say("Jag har ont i huvudet", has="ont i huvudet", no_effect=True)
    t = Talk(eng, "Statement: a forgotten thing", ctx_for("astrid")); talks.append(t)
    t.say("Jag har glömt min nyckel", has=["glömt din nyckel"], no_effect=True)
    t = Talk(eng, "Statement: a trip", ctx_for("astrid")); talks.append(t)
    t.say("Vi åker till Stockholm på lördag", has=["till Stockholm", "Vad ska ni göra"], no_effect=True)
    t = Talk(eng, "Statement: something bought is not a request to buy", ctx_for("astrid")); talks.append(t)
    t.say("Jag köpte en ny tröja", has=["Var köpte du den"], hasnt="tyvärr", no_effect=True)
    t = Talk(eng, "Statement: how a day was", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Det var en lång dag", has="lång dag", no_effect=True)
    t = Talk(eng, "Statement: children", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Mina barn går i skolan", has="dina barn", hasnt="Familjen", no_effect=True)
    t = Talk(eng, "Statement: how you feel after work", ctx_for("astrid")); talks.append(t)
    t.say("Jag är trött efter jobbet", has="trött", hasnt="70 kronor", no_effect=True)

    # 0.9.49: a sentence nobody expects is answered with the player's own word, not a stock line
    t = Talk(eng, "Unknown statement: echoes the topic word", ctx_for("astrid")); talks.append(t)
    t.say("Det regnar mycket idag", has=["regnar"], hasnt=["solen", "Jaha, okej", "Mm."], no_effect=True)
    t.say("Mina grannar målar huset blått", has=["Åh, blått", "fin färg"], hasnt=["Vad menar du", "Jaha, okej", "Mm."], no_effect=True)     # 0.9.57: a colour is answered as a colour
    t = Talk(eng, "Like without a known topic: asks why, with the word", ctx_for("astrid")); talks.append(t)
    t.say("Jag gillar att simma", has=["simma", "Hur ofta simmar du?"], hasnt=["Vad kul", "Varför"], no_effect=True)     # 0.9.57: a like asks how often, with the verb
    t = Talk(eng, "Love: not a «what you like» answer", ctx_for("astrid")); talks.append(t)
    t.say("Jag älskar dig", has="känner inte varandra", hasnt="Vad kul", no_effect=True)

    t = Talk(eng, "Asking the wrong person", ctx_for("elsa", at_work=False), open_it=False); talks.append(t)
    t.say("Kan jag köpa en biljett?", has="stationen", hasnt="Det har jag tyvärr inte här", no_effect=True)     # 0.9.67: a passer-by says where to go
    t.say("Kan jag jobba här?", has="inget jobb", no_effect=True)
    t.say("Jag vill köpa ett gymkort", has="gymmet", no_effect=True)

    t = Talk(eng, "Clothes shop: one word for three shirts", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind")); talks.append(t)
    t.say("Jag skulle vilja ha en t-shirt", has=["Vilken", "röd", "blå", "gul", "kronor styck"], hasnt="179 kronor, ", no_effect=True)     # 0.9.67: one price for three shirts of one price
    t.say("den blå, tack", effect={"type": "buy", "id": "tshirt_blue"}, has="179")
    t.say("Vad kostar jeansen?", has="499", no_effect=True)
    t.say("Tack!", has="Varsågod")

    # 0.9.56: the shop names its kinds of goods, says what it does not sell, and takes near misses
    t = Talk(eng, "Clothes shop: kläder lists the range, klänning is not sold here", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind", kronor=900)); talks.append(t)
    t.say("Jag behöver kläder", has=["t-shirts", "jackor", "Vilken"], no_effect=True)
    t.say("klänning?", has="Det har vi tyvärr inte här", hasnt="t-shirts", no_effect=True)     # 0.9.67: the range is named once, not again
    t.say("Då tar jag en grå tröja, tack", effect={"type": "buy", "id": "troja_gra"}, has="329")

    t = Talk(eng, "Clothes shop: a misspelt kläder still means the range", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind", kronor=900)); talks.append(t)
    t.say("Jag behöver klädder", has=["t-shirts", "Vilken"], no_effect=True)
    t.say("den gröna jackan, tack", effect={"type": "buy", "id": "jacka_gron"}, has="599")

    t = Talk(eng, "Food shop: mat lists the groceries", ctx_for("maja", products=products(["food"]), service="food", place="shop")); talks.append(t)
    t.say("Vad finns det för mat?", has=["mjölk", "Vi har", "Vilken"], no_effect=True)

    t = Talk(eng, "Street: small things", ctx_for("elsa", at_work=False, met=True, you_name="Ian", mood="kind")); talks.append(t)
    t.say("Bra, tack! Och du?", has=["Vad bra", "mår bra"])
    t.say("Gillar du katter?", has="katter")
    t.say("Fint väder idag!", has="solen")
    t.say("Ursäkta?", has="Jag sa")
    t.say("Var bor du?", has="studentkorridor")  # Elsa's chat.json profile, as the game passes it
    t.say("Jag bor nära stationen", has="stationen")
    t.say("Tack för pratet!", close=True)

    # 7. Splitting a turn into clauses
    cl = eng["clauses"]
    checks = [("Jag heter Ian och jag vill köpa en biljett", 2), ("En kaffe och en bulle, tack", 1),
              ("Bra, tack. Och du?", 2), ("Hej, jag heter Ian", 2), ("Ja, lite mjölk, tack.", 1)]
    for text, n in checks:
        if len(cl(text)) != n:
            FAILS.append("clauses(%r) gave %r, expected %d parts" % (text, cl(text), n))

    # 8. Lesson answers must not be mistaken for business (see conversation_panel.gd)
    st = eng["new_state"]()
    weak = ["Ja, gärna!", "Nej tack.", "Bra, tack. Och du?", "Jag heter Ian", "Ja, jag är ny här.", "Kanelbullar!", "Verkligen?",
            "Ja, det är skönt!", "Nej, inte så mycket."]
    for text in weak:
        moves = []
        for c in cl(text):
            moves += eng["moves_of"](c, st, ctx_for("elsa", at_work=False))
        if eng["has_strong"](moves):
            FAILS.append("lesson answer %r was read as business: %r" % (text, [m["k"] for m in moves]))
    strong = ["Kan jag köp biljett?", "Var ligger stationen?", "Hur mår du?", "Vad sa du?", "Kan jag jobba här?", "Hej då!"]
    for text in strong:
        moves = eng["moves_of"](text, st, ctx_for("erik"))
        if not eng["has_strong"](moves):
            FAILS.append("%r was not read as business: %r" % (text, [m["k"] for m in moves]))

    # 9. Gentle corrections: the person understood you; the note is about the verb form
    rc = eng["recast"]
    for text, word in [("jag heter ian. Kan jag köp biljett?", "köpa"), ("Jag vill köper en kaffe", "köpa"),
                       ("Kan jag betalar med kort?", "betala")]:
        if word not in rc(text):
            FAILS.append("recast(%r) should mention %r, got %r" % (text, word, rc(text)))
    for text in ["Kan jag köpa en biljett?", "Kan du säga vad ni har?", "Jag vill ha en kaffe", "Jag har en fråga",
                 "Kan jag få ett jobb?", "Jag köper en biljett"]:
        if rc(text) != "":
            FAILS.append("recast(%r) should be empty, got %r" % (text, rc(text)))
    r = eng["turn"]("jag heter ian. Kan jag köp biljett?", eng["new_state"](), ctx_for("erik"))
    if "köpa" not in r["tip"]:
        FAILS.append("the turn with «köp» should carry the note about «köpa», got %r" % r["tip"])

    # 10. A new topic is marked («Förresten, ...» / «Du, ...»), never dropped in cold
    t = Talk(eng, "Street: a new topic is marked", ctx_for("elsa", at_work=False, met=True, you_name="Ian")); talks.append(t)
    t.say("Bra, tack! Och du?")
    t.say("okej", has=["Du, var kommer du ifrån?"])

    # 11. The hair salon, and "what should I do?"
    sanna = {"name": "Sanna", "mood": "chatty", "service": "salon", "place": "salon", "products": [], "work": "none"}
    PEOPLE["sanna"] = sanna
    t = Talk(eng, "Salon: a haircut", ctx_for("sanna")); talks.append(t)
    t.say("Hej! Jag vill klippa håret.", has="stolen", no_effect=True)
    t.say("låt oss börja", has="frisyr", hasnt="stolen", no_effect=True)     # 0.9.57: the seat is offered once; then "let's start" moves on to the style window
    t = Talk(eng, "Street: a haircut is asked of the wrong person", ctx_for("elsa", at_work=False), open_it=False); talks.append(t)
    t.say("Kan du klippa mig?", has="frisören", no_effect=True)
    t = Talk(eng, "Café: what should I do?", ctx_for("astrid")); talks.append(t)
    t.say("Vad ska jag göra?", has="Vill du börja nu?", no_effect=True)
    t.say("Ja!", effect={"type": "work"}, close=True)
    t = Talk(eng, "Library: asking back for a name is one question", ctx_for("astrid", service="library", products=[], work="none")); talks.append(t)
    t.say("Vad heter du?", has="Och du?", hasnt="vad heter du")     # 0.9.57: the learner just asked it, so the talk asks back simply

    # 12. English is met with a friendly "in Swedish, please" and the words you need
    t = Talk(eng, "Station: English", ctx_for("erik")); talks.append(t)
    r = t.say("I want a ticket", has="svenska", no_effect=True, understood=False)
    if "biljett" not in r["tip"]:
        FAILS.append("the note after English should give «biljett», got %r" % r["tip"])
    t.say("En biljett till Uppsala, tack.", effect={"type": "buy", "id": "enkel"})
    t = Talk(eng, "Street: English is not taken for a name", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("where is the station", has="svenska", understood=False)
    t.say("Jag heter Ian. Trevligt att träffas!", has="Trevligt att träffas, Ian", hasnt="Detsamma", effect={"type": "name", "name": "Ian"})     # 0.9.67: "likewise" is left out when the name is answered
    t = Talk(eng, "Café: a small word at the counter is not an order", ctx_for("astrid")); talks.append(t)
    t.say("ja", has="Vad", no_effect=True)

    # 0.9.58: natural flow. The shop lists its range once, a goodbye is said once, a shop's goodbye fits a shop,
    # time words are not echoed, and a reply never carries a second question.
    t = Talk(eng, "Grocery: the range is listed once, then a short no", ctx_for("maja")); talks.append(t)
    t.say("Har ni fisk?", has="Vi har", no_effect=True)
    t.say("Har ni fisk också?", has="Vad vill du ha?", hasnt="Vi har", no_effect=True)
    t.say("Jag måste gå nu. Hej då!", has="Ha en fin dag", hasnt=["Trevligt att prata", "Hej då! Hej då"], close=True)

    t = Talk(eng, "Passer-by: a goodbye with 'I must go' is said once", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag måste gå nu. Hej då!", has="Hej då", hasnt="Hej då! Hej då", close=True)

    t = Talk(eng, "Passer-by: pets get the question how old they are", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag har två katter.", has="Hur gamla är de?", no_effect=True)

    # 0.9.65: a bare pet ("Jag har katter") at the café counter gets the same reply as on the street, not the café's
    # topic line about cats, and the age question
    t = Talk(eng, "Café counter: a bare pet is a thing you have, with the age question", ctx_for("astrid", service="cafe", products=cafe_range(), work="ok", pay=70, place="cafe")); talks.append(t)
    t.say("Jag har katter.", has=["du har katter", "Hur gamla är de?"], hasnt="Katter är så mysiga", no_effect=True)

    t = Talk(eng, "Passer-by: a time word is not echoed back", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag cyklar varje dag.", has="cykla", hasnt=["varje", "Vad menar du"], no_effect=True)     # 0.9.67: a topic answers the question about the name, not "what do you mean"
    t = Talk(eng, "Passer-by: somras is not echoed, and no second question", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag var i Grekland i somras.", has=["du var i Grekland", "Hur var det?"], hasnt=["somras", "var kommer du ifrån", "Vad menar du"], no_effect=True)     # 0.9.67: a trip to any place

    # 0.9.67: the talk answers what the learner said, and does not ask about it
    t = Talk(eng, "Passer-by: a name question with no name is asked once more", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Flurb glorp snurk.", has="Förlåt, vad heter du?", hasnt="Vad menar du", no_effect=True)
    t.say("Det regnar mycket.", hasnt="Förlåt, vad heter du?", no_effect=True)

    t = Talk(eng, "Trip: a place the talk does not know is kept as written", ctx_for("astrid")); talks.append(t)
    t.say("Jag åkte till Uppsala i somras.", has=["du åkte till Uppsala", "Hur var det?"], hasnt=["somras", "Vad menar du"], no_effect=True)
    t.say("Det var bra.", no_effect=True)
    t = Talk(eng, "Trip: a trip to a place, with the perfect tense", ctx_for("astrid")); talks.append(t)
    t.say("Jag har varit i Spanien", has=["du har varit i Spanien", "Hur var det?"], hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Clothes: the shop names its range once, then only asks", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind", kronor=900)); talks.append(t)
    t.say("Vad finns det för kläder?", has=["t-shirts", "Vilken"], no_effect=True)
    t.say("Har ni klänningar?", has=["Det har vi tyvärr inte här", "Vilken vill du ha?"], hasnt="t-shirts", no_effect=True)
    t.say("Har ni kjolar?", has="Vilken vill du ha?", hasnt="t-shirts", no_effect=True)

    t = Talk(eng, "Passer-by: a name answered with a like, and the like is answered", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag gillar att simma.", has=["simma", "Hur ofta simmar du?"], hasnt="Vad menar du", no_effect=True)

    # 0.9.67: how long someone has lived somewhere, a person described, and a pet
    t = Talk(eng, "Street: how long here: asked and said back", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur länge har du bott här?", has="Jag har bott här länge", hasnt=["Nej, tyvärr", "Det har jag inte"], no_effect=True)
    t.say("Jag har bott här i två år.", has=["i två år", "Då känner du stan"], hasnt="Hur menar du", no_effect=True)
    t = Talk(eng, "Street: how long in a town that is also a place to travel to", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur länge har du bott i Uppsala?", has="Jag har bott här länge", hasnt=["Biljetter", "stationen"], no_effect=True)
    t = Talk(eng, "Street: a long stay said without a question", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag har bott här i hela mitt liv.", has="Då känner du stan", hasnt=["Förlåt", "Hur menar du"], no_effect=True)
    t = Talk(eng, "Street: a town where you live is not a stay", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag bor i Stockholm.", has="Stockholm", hasnt="Då känner du stan", no_effect=True)
    t = Talk(eng, "Passer-by: a cat, then a remark about it", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag har en katt.", has=["du har en katt", "Hur gammal är den?"], hasnt="Hur gamla är de?", no_effect=True)
    t.say("Hon är gammal.", has="Jaså, hon är gammal!", hasnt="Vad menar du", no_effect=True)
    t = Talk(eng, "Passer-by: a person described is taken as said", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Han är snäll.", has=["Jaså, han är snäll", "Vad fint"], hasnt=["Förlåt", "Vad menar du"], no_effect=True)

    # 0.9.68: the ticket counter sells Uppsala C only; a train question is answered, not sold
    t = Talk(eng, "Station: a platform question is answered, not sold", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vilket spår går tåget till Uppsala?", has="spår ett", hasnt=["Här är din biljett", "Något annat"], no_effect=True)

    t = Talk(eng, "Station: a town the counter does not sell tickets to", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill åka till Stockholm.", has=["Till Stockholm har vi inga biljetter här", "Vill du köpa en biljett till Uppsala C?"], hasnt="Stockholm är en stor stad", no_effect=True)
    t.say("Ja, tack.", effect={"type": "buy", "id": "enkel"})

    t = Talk(eng, "Station: a trip to Uppsala is offered a ticket, not sold", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill åka till Uppsala klockan tre.", has=["Då behöver du en biljett", "Vill du ha den?"], hasnt="Här är din biljett", no_effect=True)
    t.say("Ja.", effect={"type": "buy", "id": "enkel"})

    t = Talk(eng, "Station: return tickets are not sold; a single is offered", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("En biljett till Uppsala, tur och retur.", has=["Tur och retur har vi inte", "Vill du ha den?"], hasnt="Här är din biljett", no_effect=True)
    t.say("Nej tack.", hasnt="Här är din biljett", no_effect=True)

    t = Talk(eng, "Station: a price for a town the counter does not serve", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad kostar en biljett till Göteborg?", has="Göteborg", hasnt="43 kronor", no_effect=True)

    # 0.9.68: "say it again" repeats the open question, not the introduction or the greeting
    t = Talk(eng, "Street: I don't understand repeats the question, not the introduction", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej! Jag heter Ian.", no_effect=True)
    t.say("Jag förstår inte.", has="Var kommer du ifrån?", hasnt=["Trevligt att träffas", "Hej, hej"], no_effect=True)

    t = Talk(eng, "Street: please say it slowly with the name still open asks the name", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan du säga det långsammare?", has="Vad heter du?", hasnt="Hej, hej", no_effect=True)

    # 0.9.69: the talk answers what was asked, as a person would
    t = Talk(eng, "Café: paying by card after the sale needs no question", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("En kaffe, tack.", effect={"type": "buy", "id": "kaffe"})
    t.say("Kan jag betala med kort?", has="går bra med kort", hasnt="Vad vill du köpa", no_effect=True)

    t = Talk(eng, "Café: asking what is good gets the menu", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad är gott?", has="Vi har", hasnt="Vad kan jag hjälpa dig med", no_effect=True)

    t = Talk(eng, "Grocery: two kilos of the apples just asked about", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur mycket kostar äpplen?", has="30 kronor", no_effect=True)
    t.say("Jag tar två kilo.", has=["Två kilo äpplen", "60 kronor"], hasnt="Vad menar du", effect={"type": "buy", "id": "apple"})

    t = Talk(eng, "Gym: the price after the membership offer", ctx_for("viktor")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill bli medlem.", has="Vill du köpa ett?", no_effect=True)
    t.say("Vad kostar det?", has="Ett gymkort kostar 150 kronor", hasnt="Vad undrar du över", no_effect=True)

    t = Talk(eng, "Pharmacy: painkillers for the headache", ctx_for("maja", products=products(["pharmacy"]), place="pharmacy", service="pharmacy")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag har ont i huvudet.", no_effect=True)
    t.say("Har ni något för det?", has=["värktabletterna", "Ja"], hasnt="Nej, tyvärr", no_effect=True)

    t = Talk(eng, "Street: living here is not where you are from", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej! Jag heter Ian.", no_effect=True)
    t.say("Jag bor här.", has=["du bor här nu", "Var kommer du ifrån, från början?"], hasnt="Vad menar du", no_effect=True)
    t.say("Jag kommer från Kina.", has="Kina", hasnt="Vad menar du", no_effect=True)

    # 0.9.69: the talk answers what was said, and does not repeat or tack on a question
    t = Talk(eng, "Street: someone you know lives somewhere", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag har en syster.", no_effect=True)
    t.say("Hon bor i Umeå.", has=["Jaså, hon bor i Umeå", "Hur ofta träffar du henne?"], hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Café: a feeling before a sale does not add a question to the sale", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag är trött. Kan jag få en kaffe?", has=["Det blir 40 kronor", "Något annat?"], hasnt="Har du sovit bra", effect={"type": "buy", "id": "kaffe"})

    t = Talk(eng, "Street: 'And you?' answers the question asked, and does not ask it back", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag gillar fotboll.", has="Var kommer du ifrån?", no_effect=True)
    t.say("Och du?", has="Jag kommer från Umeå", hasnt="Och du, var kommer du ifrån?", no_effect=True)

    t = Talk(eng, "Street: what do you do at the weekend is answered about the weekend", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad gör du i helgen?", has="i helgen", hasnt="Jag jobbar", no_effect=True)

    t = Talk(eng, "Street: a new arrival is welcomed, and not asked again whether they like the town", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej! Jag heter Ian.", no_effect=True)
    t.say("Jag har bott här i två månader.", has="Då är du ganska ny här", hasnt="Trivs du här?", no_effect=True)

    # Round E (0.9.70): the talk after a price, a goodbye wish, the menu question, and "how are you" replies
    t = Talk(eng, "Café: a price, then 'then I take one' sells one of it", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad kostar en kanelbulle?", has="45 kronor", no_effect=True)
    t.say("Okej, då tar jag en.", effect={"type": "buy", "cat": "cafe", "id": "kanelbulle"}, has="45 kronor", hasnt="Vill du köpa")

    t = Talk(eng, "Grocery: a price for bananas, then 'I take one' sells the bananas", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad kostar bananerna?", has="25 kronor", no_effect=True)
    t.say("Okej, då tar jag en.", effect={"type": "buy", "cat": "food", "id": "banan"}, has="25 kronor")

    t = Talk(eng, "Restaurant: 'what is today's dish?' gets the menu, not a repair question", ctx_for("astrid", products=[p for p in products(["cafe"]) if p["id"] in ("pizza", "hamburgare", "lask", "glass", "gronsallad")], place="cafe", service="restaurant")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad är dagens rätt?", has="pizza", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Street: 'have a nice day' is a goodbye and the talk ends", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Ha en fin dag!", has="Hej då", hasnt="vad fint", close=True)

    t = Talk(eng, "Street: 'have a nice day' after an introduction is a goodbye too", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej! Jag heter Ian.", no_effect=True)
    t.say("Ha en trevlig dag!", has="Hej då", close=True)

    t = Talk(eng, "Café: 'and you?' after a reaction does not repeat 'really great'", ctx_for("astrid", mood="chatty")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur mår du?", has="Och du?", no_effect=True)
    t.say("Bra, tack! Och du?", has=["Vad bra", "Själv mår jag också bra"], hasnt="jättebra", no_effect=True)

    t = Talk(eng, "Café: 'fine, thanks, and you?' with no question before does not say 'fine by me'", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Bra, tack! Och du?", has="Jag mår bra, tack", hasnt="bra med mig", no_effect=True)

    # Round F (0.9.71): the day, "say it again", the gym offer, the receipt, the fitting room, the till
    t = Talk(eng, "Street: 'what day is it?' points to the phone, and does not ask the name again", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vilken dag är det?", has="telefonen", hasnt="vad heter du", no_effect=True)

    t = Talk(eng, "Café: 'say it again' repeats the line as a yes, 'what did you say?' gives 'I said'", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan du säga det igen?", has="Javisst! Hej, hej!", hasnt="Jag sa:", no_effect=True)
    t.say("Vad sa du?", has="Jag sa: Hej, hej!", hasnt="Javisst", no_effect=True)

    t = Talk(eng, "Gym: 'I want to start training' is the membership offer, not a remark about the trainer", ctx_for("viktor")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill börja träna.", has=["Kul att du vill träna", "150 kronor"], hasnt="tränar gärna", no_effect=True)

    t = Talk(eng, "Gym: 'can I train here?' gets 'of course' and the card price", ctx_for("viktor")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag träna här?", has=["Ja, visst", "150 kronor"], no_effect=True)

    t = Talk(eng, "Café: 'a receipt?' before a sale asks what to buy first, after a sale gives the receipt", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag få ett kvitto?", has="Vad vill du köpa först?", no_effect=True)
    t.say("Jag vill ha en kanelbulle.", effect={"type": "buy", "cat": "cafe", "id": "kanelbulle"}, has="45 kronor")
    t.say("Kan jag få ett kvitto?", has="Här är ditt kvitto", no_effect=True)

    t = Talk(eng, "Clothes shop: 'can I try it on?' points to the fitting room", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag prova den?", has="Provrummet", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Grocery: 'where is the till?' gives the place by the door", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Var är kassan?", has="till vänster", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Café: 'where is the till?' gives the counter", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Var är kassan?", has="vid disken", no_effect=True)

    t = Talk(eng, "Grocery: 'I am going to the till' is a short reply, not a repair", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag går till kassan.", has="Okej, bra!", hasnt="Vad menar du", no_effect=True)

    # Round G (0.9.71): "I'll take it", "just looking", "I understand", learning Swedish, the town's name, goodbyes
    t = Talk(eng, "Clothes: 'I'll take it' after its price buys it", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=500, kronor=500)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad kostar tröjan?", has="329 kronor", no_effect=True)
    t.say("Ja, jag tar den.", effect={"type": "buy", "cat": "clothes", "id": "troja_gra"}, has="329 kronor", hasnt="Hur menar du")

    t = Talk(eng, "Clothes: 'just looking' is not a like, and the talk offers help", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=500)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Nej tack, jag tittar bara.", has="Titta gärna", hasnt="Varför", no_effect=True)

    t = Talk(eng, "Street: 'I understand' is a short reply, not an echo", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag förstår.", has="Vad bra", hasnt="förstår?", no_effect=True)

    t = Talk(eng, "Street: 'I want to learn Swedish' is welcomed, not praised for speaking well", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill lära mig svenska.", has="lära dig svenska", hasnt="pratar bra svenska", no_effect=True)

    t = Talk(eng, "Street: 'what is this town called?' gives the name", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad heter den här staden?", has="Den heter Solberga", hasnt="Fråga Eva", no_effect=True)

    t = Talk(eng, "Street: a question the talk does not know, while it waits for the name, says so and asks the name", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad är det här?", has="vet jag inte", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Café: 'that's all, thanks' after a sale says goodbye once, with no 'Varsågod'", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill ha en kanelbulle.", effect={"type": "buy", "cat": "cafe", "id": "kanelbulle"}, has="45 kronor")
    t.say("Nej, det var allt. Tack!", has="Hej då", hasnt="Varsågod", close=True)

    # Round H (0.9.71): seats, prices said as opinions, "see you again?", "hello" in Swedish, praise for a product
    t = Talk(eng, "Café: 'may I sit here?' is answered yes, not a repair", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag sitta här?", has="Sätt dig gärna", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Café: 'that is expensive' is an opinion, the price is called reasonable, and nothing is sold", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Det är dyrt.", has="rimligt", hasnt=["Där har du", "Vad menar du"], no_effect=True)

    t = Talk(eng, "Grocery: 'is it cheap?' is answered yes", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Är det billigt?", has="ganska billigt", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Street: 'see you again?' is answered with hope, not as a name question", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Ses vi igen?", has="hoppas", hasnt="vad heter du", no_effect=True)

    t = Talk(eng, "Café: 'how do you say hello in Swedish?' gives hej", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur säger man hello på svenska?", has="hej", hasnt="Fråga Eva", no_effect=True)

    t = Talk(eng, "Café: 'the coffee is good!' is praise, and no coffee is sold", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kaffet är gott!", has="Tack, vad roligt", hasnt="Där har du", no_effect=True)

    # Round I (0.9.71): longer talks
    t = Talk(eng, "Gym: 'how much is the gym card?' then 'yes, I want one' buys it, and the card is not offered again", ctx_for("viktor")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur mycket kostar gymkortet?", has="150 kronor", hasnt="Menar du", no_effect=True)
    t.say("Ja, jag vill köpa ett.", effect={"type": "membership"}, hasnt="Vill du köpa ett")

    t = Talk(eng, "Station: 'how do I get to Uppsala?' offers the ticket and asks first", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur kommer jag till Uppsala?", has=["43 kronor", "Vill du ha den?"], no_effect=True)

    t = Talk(eng, "Café: 'that was good, thanks' after a sale is 'you're welcome', not a question about the talk", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill ha en kopp te.", effect={"type": "buy", "cat": "cafe", "id": "te"}, has="35 kronor")
    t.say("Vad kostar det?", has="kronor", no_effect=True)
    t.say("Tack, det var bra.", has="Varsågod", hasnt="Berätta mer", no_effect=True)

    t = Talk(eng, "Café: a thanks after 'Något annat?' is a goodbye, not a question about the talk", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill ha en kopp te.", effect={"type": "buy", "cat": "cafe", "id": "te"}, has="35 kronor")
    t.say("Tack, det var bra.", has="Tack så mycket", hasnt="Berätta mer", no_effect=True)

    t = Talk(eng, "Grocery: 'no, thanks. That's all' says goodbye once", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Nej, tack. Det var allt.", has="Hej då", hasnt="Okej. Okej", close=True)

    # Round J (0.9.72): what there is, a bag, and a day that was long
    t = Talk(eng, "Café: 'what fika is there?' lists the café's shelves, and sells nothing", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad finns för fika?", has="kanelbulle", hasnt=["Det blir", "Där har du", "pizza"], no_effect=True)

    t = Talk(eng, "Café: 'can I get a bag?' is answered, not a repair question", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag få en påse?", has="påse", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Grocery: 'can I get a bag?' is answered", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag få en påse?", has="påse", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Clothes: 'what colours do you have?' lists the range, and does not say no", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vilka färger har ni?", has="röd", hasnt=["Nej", "tyvärr"], no_effect=True)

    t = Talk(eng, "Street: 'my day was long' is answered as a day, not a name question", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Min dag var lång.", has="lång dag", hasnt="vad heter du", no_effect=True)
    if "long day" not in t.last["en"]:
        FAILS.append("Street: 'my day was long': English should say a long day, got: %s" % t.last["en"])

    t = Talk(eng, "Street: 'which languages do you speak?' is not a shop question", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vilka språk talar du?", hasnt="säljer ingenting", no_effect=True)

    t = Talk(eng, "Street: 'what colours do you have?' about the person is not a shop range", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vilka färger har du?", hasnt="säljer ingenting", no_effect=True)

    # Round K (0.9.72): "stor" is an adjective, not a shoe; milk, free, exchange, Swish, the platform, hours, the time and the bus
    t = Talk(eng, "Clothes: 'it is too big' is not a sale of the sneakers", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind", kronor=300)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Den är för stor.", has="välja något annat", hasnt=["Sneakers", "699", "skor"], no_effect=True)

    t = Talk(eng, "Café: 'can I have milk in the coffee?' offers the coffee with milk, and 'yes' buys it", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag få mjölk i kaffet?", has="med mjölk", hasnt="Där har du", no_effect=True)
    t.say("Ja, tack.", effect={"type": "buy", "cat": "cafe", "id": "kaffe"}, hasnt="Vad menar du")

    t = Talk(eng, "Grocery: 'is there anything free?' is answered, and the shelves are not listed", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Finns det något gratis?", has="inget är gratis", hasnt=["Vi har", "det har vi inte"], no_effect=True)

    t = Talk(eng, "Clothes: 'can I exchange?' is answered with the receipt", ctx_for("elsa", service="clothes", products=products(["clothes"]), work="ok", pay=80, mood="kind")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag byta?", has="kvittot", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Grocery: 'can I pay with Swish?' says no to Swish, and the card is still ok", ctx_for("maja")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan jag betala med Swish?", has="Swish tar vi inte", hasnt="Ja, du kan betala", no_effect=True)

    t = Talk(eng, "Station: 'where is the platform?' gets the train and the board", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Var är perrongen?", has="spår ett", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Station: 'the train is late' is a sympathy, not a repair", ctx_for("erik")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Tåget är försenat.", has="vad tråkigt", hasnt="Vad menar du", no_effect=True)

    t = Talk(eng, "Gym: 'when is it open?' says the staff know, and does not talk about training", ctx_for("viktor")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hur länge är gymmet öppet?", has="personalen", hasnt="tränar", no_effect=True)

    t = Talk(eng, "Street: 'do you know the time?' gives the time", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vet du hur mycket klockan är?", has="ungefär", hasnt="Vad heter du", no_effect=True)

    t = Talk(eng, "Street: 'does this bus go to the centre?' is sent to the station board", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Går den här bussen till centrum?", has="stationen", hasnt="Vad heter du", no_effect=True)

    # Round L (0.9.73): levels, the word budget, corrections, hints, scenes, fresh picks, paraphrases and examples
    unit = [
        (TUTOR.level_of(""), 1, "no placement yet is level 1"),
        (TUTOR.level_of("Pre-A1 (beginner)"), 1, "Pre-A1 is level 1"),
        (TUTOR.level_of("A1 (starting)"), 1, "A1 (starting) is level 1"),
        (TUTOR.level_of("A1"), 2, "A1 is level 2"),
        (TUTOR.level_of("A2"), 3, "A2 is level 3"),
        (TUTOR.level_of("B1"), 4, "B1 is level 4"),
        (TUTOR.word_count("En kaffe! Det blir 40 kronor. Varsågod!"), 7, "word count leaves out punctuation"),
        (TUTOR.word_count("Du sa «kan jag köpa» här."), 3, "the learner's own words, quoted back, are not counted"),
        (TUTOR.corrections({})["tip"], True, "corrections are on by default"),
        (TUTOR.corrections({})["detailed"], False, "detailed corrections are off by default"),
        (TUTOR.corrections({"corrections": False, "detailed": True})["tip"], False, "corrections can be turned off"),
        (TUTOR.corrections({"corrections": False, "detailed": True})["detailed"], False, "no detail without corrections"),
    ]
    for got, want, what in unit:
        if got != want:
            FAILS.append("tutor.gd: %s: got %r, want %r" % (what, got, want))

    CEFR_FOR_LEVEL = {1: "A1 (starting)", 2: "A1", 3: "A2", 4: "B1"}

    t = Talk(eng, "Corrections, brief: a verb after a modal gets one recast and no rule", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill köper en kaffe.", tip_has="köpa", tip_hasnt="Rule:", understood=True)

    t = Talk(eng, "Corrections, detailed: the same recast, with the rule behind it", ctx_for("astrid", tutor=TUTOR.profile("A2", True, True))); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill köper en kaffe.", tip_has=["köpa", "Rule:"], understood=True)

    t = Talk(eng, "Corrections off: the same sentence gets no note, and the sale still happens", ctx_for("astrid", tutor=TUTOR.profile("A1", False, True))); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill köper en kaffe.", tip_hasnt="köpa", understood=True, effect={"type": "buy", "cat": "cafe"})

    t = Talk(eng, "Beginner (level 1): a shop reply stays within the beginner's word budget", ctx_for("astrid", tutor=TUTOR.profile("Pre-A1 (beginner)", True, False))); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill ha en kanelbulle och en kaffe, tack.", understood=True)

    t = Talk(eng, "Help: the first request names the goal of the place, the second gives a sentence to try", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan du hjälpa mig?", has="hjälp", tip_has="Goal: Order something to drink", tip_hasnt="Try:", understood=True)
    t.say("Hjälp mig!", tip_has="Try: «Jag vill ha en kaffe, tack.»", understood=True)

    t = Talk(eng, "Help, beginner (level 1): the goal and a sentence to try at once", ctx_for("astrid", tutor=TUTOR.profile("Pre-A1 (beginner)", True, False))); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Hjälp mig!", tip_has=["Goal: Order something to drink", "Try: «Jag vill ha en kaffe, tack.»"], understood=True)

    t = Talk(eng, "Help on the street, with no place: a generic hint, not a shop goal", ctx_for("elsa", at_work=False)); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Kan du hjälpa mig?", tip_has="Tell them what you need", tip_hasnt="Goal:", understood=True)

    # Round L regressions: the repair names the unknown word, never a polite word ("tack"); the café's own list has only what it sells
    t = Talk(eng, "Repair names the unknown word, not 'tack' (0.9.73)", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Jag vill ha en fisk, tack.", has="Vad menar du med «fisk»", hasnt="«tack»", understood=False)

    t = Talk(eng, "Café: 'what do you have?' lists the café's own shelves, not the restaurant's", ctx_for("astrid")); talks.append(t)
    t.say("Hej!", no_effect=True)
    t.say("Vad har ni?", has=["kaffe", "kanelbulle"], hasnt=["pizza", "hamburgare", "glass"], no_effect=True)

    # Every place's model sentence must be understood there: the hint never sends the learner to a sentence the talk cannot follow
    SCENE_WHO = {
        "food": ("maja", {}),
        "cafe": ("astrid", {}),
        "ticket": ("erik", {}),
        "clothes": ("elsa", {"service": "clothes", "products": products(["clothes"]), "work": "ok", "pay": 80, "mood": "kind"}),
        "gym": ("viktor", {}),
    }
    for svc, (who, more) in SCENE_WHO.items():
        t = Talk(eng, "Scene (%s): the model sentence is understood in the place" % svc, ctx_for(who, **more)); talks.append(t)
        t.say("Hej!", no_effect=True)
        t.say(SCENES[svc]["model_sv"], understood=True, hasnt="Vad menar du")
    for svc, scene in SCENES.items():
        if svc == "note":
            continue
        for key in ["goal_sv", "goal_en", "model_sv", "model_en"]:
            if str(scene.get(key, "")).strip() == "":
                FAILS.append("scenes.json: %s has no %s" % (svc, key))

    # Fresh picks: three ways to say a thing come out as three different ways in a row, not the same one again
    st_pick = eng["new_state"]()
    opts = [["Javisst!", "Of course!"], ["Absolut!", "Absolutely!"], ["Ja, gärna!", "Yes, gladly!"]]
    picks = [eng["_turn_pick"](st_pick, opts)[0] for _ in range(3)]
    if len(set(picks)) != 3:
        FAILS.append("picks: three ways in a row should be three different ways, got %s" % picks)

    # Paraphrases (data/sv/paraphrases.json): each way of saying an intent is answered for that intent
    PARA = json.load(open(os.path.join(ROOT, "data", "sv", "paraphrases.json"), encoding="utf-8"))
    for g in PARA["groups"]:
        for phrase in g["say"]:
            t = Talk(eng, "Paraphrase (%s): «%s»" % (g["intent"], phrase), ctx_for(g["who"])); talks.append(t)
            t.say("Hej!", no_effect=True)
            t.say(phrase, has=g["answer_has"], hasnt="Vad menar du", understood=True)

    # Dialogue examples (data/sv/dialogue_examples.json): the five exchanges the design asks for
    EX = json.load(open(os.path.join(ROOT, "data", "sv", "dialogue_examples.json"), encoding="utf-8"))
    for ex in EX["examples"]:
        lvl = int(ex.get("level", 2))
        t = Talk(eng, "Example (%s): «%s»" % (ex["kind"], ex["you"]), ctx_for(ex["who"], tutor=TUTOR.profile(CEFR_FOR_LEVEL[lvl], True, False))); talks.append(t)
        t.say(ex["you"], has=ex["npc_has"], hasnt=ex["npc_hasnt"], understood=bool(ex["understood"]), tip_has=ex.get("tip_has"))

    if VERBOSE:
        for t in talks:
            t.show()
    print("Replies checked: %d; longest NPC reply: %d words (level-2 budget %d)" % (STATS["replies"], STATS["longest"], TUTOR.word_cap(2)))
    print("\nChecked %d talks: %s" % (len(talks), "OK" if not FAILS else "%d problem(s)" % len(FAILS)))
    for f in FAILS:
        print("  - " + f)
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
