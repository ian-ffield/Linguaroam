#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds every room of the game (scripts/world/interior.gd) without Godot and
checks that you can actually use it.

Usage:  python3 tools/check_rooms.py              (all checks)
        python3 tools/check_rooms.py --draw DIR   (also saves a floor plan of each room as a PNG; needs Pillow)

interior.gd is turned into Python line by line and run against small stand-ins
for the Godot classes it uses. For every room the tool then checks:
  * the place you stand to use each thing is on free floor, inside the room,
    and close enough to the thing;
  * you can walk from the door to every thing and to the person who works
    there (a search over the floor, with the furniture in the way);
  * the person does not stand inside furniture;
  * every job of a shift names a thing that exists in the room.
Exit code 0 = all good, 1 = a check failed.
"""
import json, math, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLAYER_R = 0.4          # the player's capsule radius (scripts/world/player.gd)
TALK_REACH = 3.4        # TALK_REACH_INSIDE in scripts/main.gd
STEP = 0.1


# ---------------------------------------------------------------- stand-ins

class Vector3:
    def __init__(self, x=0.0, y=0.0, z=0.0):
        self.x, self.y, self.z = float(x), float(y), float(z)
    def __add__(self, o): return Vector3(self.x + o.x, self.y + o.y, self.z + o.z)
    def __sub__(self, o): return Vector3(self.x - o.x, self.y - o.y, self.z - o.z)
    def __mul__(self, k): return Vector3(self.x * k, self.y * k, self.z * k)
    __rmul__ = __mul__
    def __neg__(self): return Vector3(-self.x, -self.y, -self.z)
    def __repr__(self): return "(%.2f, %.2f, %.2f)" % (self.x, self.y, self.z)
    def length(self): return (self.x * self.x + self.y * self.y + self.z * self.z) ** 0.5
    def dot(self, o): return self.x * o.x + self.y * o.y + self.z * o.z
    def normalized(self):
        n = self.length() or 1.0
        return Vector3(self.x / n, self.y / n, self.z / n)
    def cross(self, o): return Vector3(self.y * o.z - self.z * o.y, self.z * o.x - self.x * o.z, self.x * o.y - self.y * o.x)
Vector3.UP = Vector3(0, 1, 0)
Vector3.RIGHT = Vector3(1, 0, 0)


class Vector2:
    def __init__(self, x=0.0, y=0.0):
        self.x, self.y = float(x), float(y)


class Color:
    def __init__(self, a="#000000", *rest):
        if isinstance(a, Color):
            self.rgb = a.rgb
        elif isinstance(a, str):
            h = a.lstrip("#")
            self.rgb = tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
        else:
            self.rgb = (int(a * 255), int(rest[0] * 255), int(rest[1] * 255))
    def darkened(self, k): return Color._of(tuple(int(c * (1 - k)) for c in self.rgb))
    def lightened(self, k): return Color._of(tuple(int(c + (255 - c) * k) for c in self.rgb))
    @staticmethod
    def _of(rgb):
        c = Color(); c.rgb = rgb; return c
Color.WHITE = Color("#FFFFFF")


class Node:
    def __init__(self):
        self.children = []
        self.position = Vector3()
        self.rotation = Vector3()
        self.text = ""
    @classmethod
    def new(cls): return cls()
    def add_child(self, c): self.children.append(c)

class Node3D(Node): pass
class Label3D(Node):
    ALPHA_CUT_OPAQUE_PREPASS = 2   # the enum value Godot uses (0.9.52 sign flicker fix)
class MeshInstance3D(Node):
    @classmethod
    def new(cls): return cls()
    # 0.9.40: the bed's blanket is its own node, so the room checker needs a stand-in for it
    def __init__(self):
        super().__init__(); self.position = Vector3(); self.name = ""; self.mesh = None; self.material_override = None
class BoxMesh:
    @classmethod
    def new(cls): return cls()
    def __init__(self): self.size = None
class OmniLight3D(Node): pass


class RandomNumberGenerator:
    # 0.9.36: the stand-in starts from its seed, so each seed gives its own sequence (before, the seeds
    # barely changed the numbers, and every flat came out the same)
    def __init__(self): self.seed = 1; self._s = None
    @classmethod
    def new(cls): return cls()
    def randi(self):
        if self._s is None:
            self._s = (int(self.seed) * 2654435761 + 12345) % (2 ** 31)
        self._s = (self._s * 1103515245 + 12345) % (2 ** 31)
        return self._s
    def randf(self): return (self.randi() % 1000) / 1000.0


class _FontStub:
    """The sign font, for the width the signs are fitted to (0.9.52): about half a font size per character."""
    def get_string_size(self, text, align, width, size):
        return Vector2(len(text) * 0.5 * size, float(size))


class Geo:
    def __init__(self): self.boxes = []; self.quads = []
    @classmethod
    def new(cls): return cls()
    def box(self, center, size, col, solid=False): ALL_BOXES.append((center, size, col, solid))
    def quad(self, c, du, dv, n, col): ALL_QUADS.append((c, du, dv, n, col))
    def tri(self, a, b, c, n, col): pass                 # goods.gd's triangles and rings: not checked for layout here
    def loft(self, rings, bands): pass
    def attach(self, root, material): return None


class _Mat:
    @staticmethod
    def vertex_colored(flag): return None
    @staticmethod
    def flat(c): return None

class _Bike:
    HELMETS = ["#F4D03F", "#2E86DE", "#E63946", "#F2F2F2", "#2B2F36"]
    @staticmethod
    def build(root, shirt, helmet, rider, frame=None): return None

class _T:
    def __getitem__(self, k): return k

ALL_BOXES, ALL_QUADS = [], []


def _it(v):
    return range(v) if isinstance(v, int) else v


def to_python(src):
    lines = src.split("\n")
    joined, i = [], 0
    while i < len(lines):                      # join signatures written on two lines
        line = lines[i]
        if re.match(r"^static func ", line) and not line.rstrip().endswith(":"):
            while not line.rstrip().endswith(":"):
                i += 1
                line = line.rstrip() + " " + lines[i].strip()
        joined.append(line)
        i += 1
    out, match_indent = [], []
    for line in joined:
        if line.startswith("extends "):
            continue
        m = re.match(r'^const (\w+) := preload\("res://scripts/world/(\w+)\.gd"\)', line)
        if m:
            continue
        indent = len(line) - len(line.lstrip("\t"))
        while match_indent and line.strip() and indent <= match_indent[-1]:
            match_indent.pop()
        m = re.match(r"^static func (\w+)\((.*)\)\s*->\s*[\w\[\]]+\s*:\s*$", line)
        if m:
            args = []
            depth, cur = 0, ""
            for ch in m.group(2) + ",":
                if ch in "([{": depth += 1
                if ch in ")]}": depth -= 1
                if ch == "," and depth == 0:
                    if cur.strip():
                        name = cur.split(":")[0].strip()
                        default = (" = " + cur.split("=", 1)[1].strip()) if "=" in cur else ""
                        args.append(name + default)
                    cur = ""
                else:
                    cur += ch
            out.append("def %s(%s):" % (m.group(1), ", ".join(args)))
            if m.group(1) == "build":
                out.append("\tglobal _w, _d")
            continue
        line = re.sub(r"^static var (\w+) := ", r"\1 = ", line)
        line = re.sub(r"^const (\w+)\s*(?::\s*\w+\s*)?:?=", r"\1 =", line)
        line = re.sub(r"^(\s*)var (\w+)\s*:\s*[\w\[\]]+\s*=", r"\1\2 =", line)
        line = re.sub(r"^(\s*)var (\w+)\s*:=", r"\1\2 =", line)
        if re.match(r"^\s*match .*:\s*$", line):
            match_indent.append(indent)
            line = line.replace("String(", "str(")
        elif match_indent and indent == match_indent[-1] + 1 and re.match(r'^\s*("[^:]*"|_)\s*:\s*$', line):
            body = line.strip()[:-1]
            line = "\t" * indent + "case " + " | ".join(p.strip() for p in body.split(",")) + ":"
        m = re.match(r"^(\s*)for (\w+) in (.*):\s*$", line)
        if m:
            line = "%sfor %s in _it(%s):" % (m.group(1), m.group(2), m.group(3))
        line = line.replace(".size()", ".__len__()").replace(".length()", ".__len__()").replace(".is_empty()", ".__len__() == 0")
        line = line.replace(".has(", ".__contains__(").replace("String(", "str(").replace("out.resize(4)", "del out[4:]")
        line = re.sub(r"\.left\(([^()]+)\)", r"[:\1]", line)
        line = re.sub(r" as \w+\)", ")", line)
        line = line.replace('" % [', '" % _T[').replace("float(k / 3)", "float(k // 3)")
        line = line.replace("PackedStringArray(", "list(")
        out.append(line)
    return "\n".join(out)


def load_rooms():
    src = open(os.path.join(ROOT, "scripts", "world", "interior.gd"), encoding="utf-8").read()
    env = {"true": True, "false": False, "null": None, "Vector3": Vector3, "Vector2": Vector2, "Color": Color,
           "Node3D": Node3D, "Label3D": Label3D, "OmniLight3D": OmniLight3D, "MeshInstance3D": MeshInstance3D, "BoxMesh": BoxMesh, "RandomNumberGenerator": RandomNumberGenerator,
           "Geo": Geo, "Mat": _Mat, "BicycleModel": _Bike, "_T": _T(), "_it": _it, "load": lambda p: _FontStub(), "String": str, "HORIZONTAL_ALIGNMENT_LEFT": 0,
           "PI": math.pi, "sin": math.sin, "cos": math.cos, "ceil": math.ceil, "floor": math.floor,
           "maxf": max, "minf": min, "maxi": max, "absf": abs,
           "clampf": lambda v, a, b: max(a, min(b, v)),
           "mini": min, "floori": lambda v: int(math.floor(v)), "TAU": math.tau, "PackedVector3Array": list}
    env["Goods"] = _Goods(_load_goods(env))
    exec(compile(to_python(src), "interior.gd", "exec"), env)
    return env


class _Goods:
    """goods.gd (0.9.60): its `item` is run here as well, so the shelf goods are built along with the rooms."""
    def __init__(self, item): self.item = item


def _load_goods(base):
    src = open(os.path.join(ROOT, "scripts", "world", "goods.gd"), encoding="utf-8").read()
    genv = dict(base)
    exec(compile(to_python(src), "goods.gd", "exec"), genv)
    return genv["item"]


def products(cats, kiosk_only_food=False):
    """The same list Life.products_for() makes (scripts/autoload/life.gd)."""
    life = json.load(open(os.path.join(ROOT, "data", "sv", "life.json"), encoding="utf-8"))
    out = []
    for cat in cats:
        items = life.get(cat, [])
        if cat == "bike":
            items = [{"id": "bicycle", "name": "Cykel", "name_en": "bicycle", "price": life["bike_price"], "say": "en cykel"}]
        for it in items:
            if cat == "food" and kiosk_only_food and not it.get("kiosk"):
                continue
            out.append({"cat": cat, "id": it["id"], "name": it["name"], "name_en": it["name_en"], "price": int(it["price"]),
                        "say": it.get("say", it["name"].lower()), "section": it.get("section", "")})
    return out


def products_for_service(service):
    if service in ("food", "cafe", "clothes", "furniture", "bike", "books", "flowers"):
        return products([service])
    if service == "ticket":
        return products(["ticket", "food"], True)
    return []


## Every room the game can build: (title, kind of door, what it offers, your home?)
ROOMS = [
    ("grocery", "shop", "food", False), ("station", "shop", "ticket", False), ("cafe", "cafe", "cafe", False),
    ("sfi", "class", "sfi", False), ("library", "class", "library", False), ("testcenter", "class", "testcenter", False),
    ("home", "home", "home", True), ("flat", "home", "none", False), ("gym", "gym", "gym", False),
    ("bike_shop", "bike", "bike", False), ("pavilion", "pavilion", "none", False), ("shed", "shed", "shed", False),
    ("salon", "shop", "salon", False), ("clothes", "shop", "clothes", False), ("furniture", "shop", "furniture", False),
    ("plain_shop", "shop", "none", False), ("hospital", "hospital", "hospital", False),
    ("bakery", "bakery", "food", False), ("pharmacy", "pharmacy", "pharmacy", False),
    ("bookshop", "shop", "books", False), ("flower_shop", "shop", "flowers", False),
]
WITH_PERSON = ["food", "ticket", "cafe", "sfi", "library", "testcenter", "gym", "bike", "shed", "salon", "clothes", "furniture",
               "bakery", "pharmacy", "bookshop", "flower_shop"]
# 0.9.36: these rooms take their colours, layouts and stock from their seed, so each is built for a dozen seeds
VARIED_TITLES = ["grocery", "cafe", "plain_shop", "clothes", "furniture", "salon", "flat", "bakery", "pharmacy"]
SEEDS = sorted(set([7] + list(range(1, 13))))
EXPANDED = []
for _t, _k, _s, _o in ROOMS:
    for _seed in (SEEDS if _t in VARIED_TITLES else [7]):
        EXPANDED.append((_t, _k, _s, _o, _seed))


def blocked_grid(w, d):
    """Floor cells the player's middle cannot be in: outside the walls or too close to furniture."""
    nx, nz = int(round(w / STEP)), int(round(d / STEP))
    grid = [[False] * nz for _ in range(nx)]
    for (c, s, col, solid) in ALL_BOXES:
        if not solid:
            continue
        lo, hi = c.y - s.y * 0.5, c.y + s.y * 0.5
        if hi < 0.12 or lo > 1.75:              # the floor, the ceiling, things above your head
            continue
        x0, x1 = c.x - s.x * 0.5 - PLAYER_R, c.x + s.x * 0.5 + PLAYER_R
        z0, z1 = c.z - s.z * 0.5 - PLAYER_R, c.z + s.z * 0.5 + PLAYER_R
        for i in range(max(0, int((x0 + w * 0.5) / STEP)), min(nx, int((x1 + w * 0.5) / STEP) + 1)):
            for j in range(max(0, int((z0 + d * 0.5) / STEP)), min(nz, int((z1 + d * 0.5) / STEP) + 1)):
                x = -w * 0.5 + (i + 0.5) * STEP
                z = -d * 0.5 + (j + 0.5) * STEP
                if x0 < x < x1 and z0 < z < z1:
                    grid[i][j] = True
    return grid, nx, nz


def reach_from(grid, nx, nz, w, d, start):
    si, sj = int((start.x + w * 0.5) / STEP), int((start.z + d * 0.5) / STEP)
    seen = [[False] * nz for _ in range(nx)]
    if not (0 <= si < nx and 0 <= sj < nz) or grid[si][sj]:
        return seen
    todo = [(si, sj)]
    seen[si][sj] = True
    while todo:
        i, j = todo.pop()
        for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            a, b = i + di, j + dj
            if 0 <= a < nx and 0 <= b < nz and not seen[a][b] and not grid[a][b]:
                seen[a][b] = True
                todo.append((a, b))
    return seen


def cell_free(grid, nx, nz, w, d, p):
    i, j = int((p.x + w * 0.5) / STEP), int((p.z + d * 0.5) / STEP)
    return 0 <= i < nx and 0 <= j < nz and not grid[i][j]


def any_reachable_within(seen, nx, nz, w, d, p, radius):
    for i in range(nx):
        for j in range(nz):
            if seen[i][j]:
                x = -w * 0.5 + (i + 0.5) * STEP
                z = -d * 0.5 + (j + 0.5) * STEP
                if math.hypot(x - p.x, z - p.z) <= radius:
                    return True
    return False


def draw(title, info, w, d, folder):
    from PIL import Image, ImageDraw
    k = 46
    pad = 30
    img = Image.new("RGB", (int(w * k) + pad * 2, int(d * k) + pad * 2), (250, 248, 242))
    dr = ImageDraw.Draw(img)
    def pt(x, z): return (pad + (x + w * 0.5) * k, pad + (z + d * 0.5) * k)
    dr.rectangle([pt(-w * 0.5, -d * 0.5), pt(w * 0.5, d * 0.5)], outline=(60, 60, 60), width=3)
    order = sorted(ALL_BOXES, key=lambda b: b[0].y + b[1].y * 0.5)
    for (c, s, col, solid) in order:
        if c.y - s.y * 0.5 > 2.9 or (s.x > w - 1 and s.z > d - 1):
            continue
        a, b = pt(c.x - s.x * 0.5, c.z - s.z * 0.5), pt(c.x + s.x * 0.5, c.z + s.z * 0.5)
        dr.rectangle([a, b], fill=col.rgb, outline=(40, 40, 40) if solid else None)
    for t in info["things"]:
        p, st = t["pos"], t["stand"]
        colr = (200, 30, 30) if t["action"] else (230, 140, 0)
        dr.ellipse([pt(p.x - 0.14, p.z - 0.14), pt(p.x + 0.14, p.z + 0.14)], fill=colr)
        dr.line([pt(p.x, p.z), pt(st.x, st.z)], fill=colr, width=2)
        dr.ellipse([pt(st.x - 0.1, st.z - 0.1), pt(st.x + 0.1, st.z + 0.1)], outline=(0, 130, 0), width=2)
        dr.text(pt(p.x + 0.16, p.z - 0.3), t["id"], fill=(20, 20, 20))
    n = info["npc"]
    dr.ellipse([pt(n.x - 0.3, n.z - 0.3), pt(n.x + 0.3, n.z + 0.3)], fill=(40, 90, 200))
    s = info["spawn"]
    dr.ellipse([pt(s.x - 0.3, s.z - 0.3), pt(s.x + 0.3, s.z + 0.3)], outline=(0, 0, 0), width=3)
    dr.text((pad, 6), "%s  %.0f x %.0f m   (door at the bottom; blue = the person; red = things to use; orange = shift places)" % (title, w, d), fill=(0, 0, 0))
    os.makedirs(folder, exist_ok=True)
    img.save(os.path.join(folder, title + ".png"))


def main():
    folder = sys.argv[sys.argv.index("--draw") + 1] if "--draw" in sys.argv else ""
    env = load_rooms()
    fails = []
    for title0, kind, service, owner, seed in EXPANDED:
        title = title0 if seed == 7 else "%s #%d" % (title0, seed)
        del ALL_BOXES[:]
        del ALL_QUADS[:]
        owned = ["vaxt", "tavla", "matta", "lampa", "bokhylla", "lattlast", "ordbok", "tulpaner", "rosor"] if owner else []
        try:
            info = env["build"](Node3D(), kind, "Skylt", "Sign (an explanation)", seed, service, owned, owner, products_for_service(service))
        except Exception as e:                     # a mistake in interior.gd that Godot would stop at too
            fails.append("%s: could not be built: %r" % (title, e))
            continue
        w, d = info["width"], info["depth"]
        grid, nx, nz = blocked_grid(w, d)
        seen = reach_from(grid, nx, nz, w, d, info["spawn"])
        if not cell_free(grid, nx, nz, w, d, info["spawn"]):
            fails.append("%s: you walk in on top of furniture" % title)
        ids = set()
        for t in info["things"]:
            ids.add(t["id"])
            p, st = t["pos"], t["stand"]
            if abs(p.x) > w * 0.5 or abs(p.z) > d * 0.5:
                fails.append("%s: %s is outside the room" % (title, t["id"]))
            if not cell_free(grid, nx, nz, w, d, st):
                fails.append("%s: the place to stand at %s %r is not free floor" % (title, t["id"], st))
            elif not seen[int((st.x + w * 0.5) / STEP)][int((st.z + d * 0.5) / STEP)]:
                fails.append("%s: you cannot walk to %s" % (title, t["id"]))
            if math.hypot(p.x - st.x, p.z - st.z) > t["reach"]:
                fails.append("%s: the place to stand at %s is out of its reach" % (title, t["id"]))
            if t["action"] and not t["sv"]:
                fails.append("%s: %s has no prompt text" % (title, t["id"]))
        for job in info["jobs"]:
            if job["target"] not in ids:
                fails.append("%s: the job «%s» names %r, which is not in the room" % (title, job["sv"], job["target"]))
        if service in WITH_PERSON:
            n = info["npc"]
            if not cell_free(grid, nx, nz, w, d, n):
                fails.append("%s: the person stands in furniture %r" % (title, n))
            if not any_reachable_within(seen, nx, nz, w, d, n, TALK_REACH - 0.6):
                fails.append("%s: you cannot get close enough to the person to talk" % title)
        if folder:
            draw(title, info, w, d, folder)
        print("%-11s %2.0f x %2.0f m   %2d things, %d jobs" % (title, w, d, len(info["things"]), len(info["jobs"])))
    print("\nChecked %d rooms (%d builds): %s" % (len(ROOMS), len(EXPANDED), "OK" if not fails else "%d problem(s)" % len(fails)))
    for f in fails:
        print("  - " + f)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
