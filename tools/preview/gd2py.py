# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Runs geometry scripts of the game in Python, without Godot.

The game's mesh builders (scripts/world/geo.gd, human_mesh.gd, facade.gd, body_plan.gd)
are written in a plain subset of GDScript. This module turns such a script into Python,
line by line, and gives it small stand-ins for the Godot types it uses (Vector3, Color,
packed arrays). The preview tools then build the same meshes the game builds and draw
them, so shapes can be looked at and tested without starting the game.

Two kinds of script are handled:
  * a script with only `static func` (a module of functions), and
  * a script with member variables and methods (it becomes a Python class with .new()).

What the subset allows: typed or inferred `var`, `const`, `static func` / `func` with a
one-line signature, if / elif / else, for, while, return, the usual operators, array and
dictionary literals, and calls. Not allowed: match, lambdas, signals, await, string
formatting with %, and integer division (write float(a) / b or int(a / b) on purpose).
"""
import math
import os
import random
import re
import types

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


# ----------------------------------------------------------------- Godot stand-ins

class Vector3:
    __slots__ = ("x", "y", "z")

    def __init__(self, x=0.0, y=0.0, z=0.0):
        self.x = float(x)
        self.y = float(y)
        self.z = float(z)

    def __add__(self, o):
        return Vector3(self.x + o.x, self.y + o.y, self.z + o.z)

    def __sub__(self, o):
        return Vector3(self.x - o.x, self.y - o.y, self.z - o.z)

    def __mul__(self, o):
        if isinstance(o, Vector3):
            return Vector3(self.x * o.x, self.y * o.y, self.z * o.z)
        return Vector3(self.x * o, self.y * o, self.z * o)

    __rmul__ = __mul__

    def __truediv__(self, o):
        if isinstance(o, Vector3):
            return Vector3(self.x / o.x, self.y / o.y, self.z / o.z)
        return Vector3(self.x / o, self.y / o, self.z / o)

    def __neg__(self):
        return Vector3(-self.x, -self.y, -self.z)

    def __eq__(self, o):
        return isinstance(o, Vector3) and self.x == o.x and self.y == o.y and self.z == o.z

    def __repr__(self):
        return "Vector3(%g, %g, %g)" % (self.x, self.y, self.z)

    def dot(self, o):
        return self.x * o.x + self.y * o.y + self.z * o.z

    def cross(self, o):
        return Vector3(self.y * o.z - self.z * o.y, self.z * o.x - self.x * o.z, self.x * o.y - self.y * o.x)

    def length(self):
        return math.sqrt(self.dot(self))

    def length_squared(self):
        return self.dot(self)

    def normalized(self):
        l = self.length()
        return Vector3(self.x / l, self.y / l, self.z / l) if l > 0.0 else Vector3()

    def abs(self):
        return Vector3(abs(self.x), abs(self.y), abs(self.z))

    def lerp(self, o, w):
        return self + (o - self) * w

    def distance_to(self, o):
        return (self - o).length()

    def tuple(self):
        return (self.x, self.y, self.z)


Vector3.ZERO = Vector3(0, 0, 0)
Vector3.ONE = Vector3(1, 1, 1)
Vector3.UP = Vector3(0, 1, 0)
Vector3.DOWN = Vector3(0, -1, 0)
Vector3.RIGHT = Vector3(1, 0, 0)
Vector3.LEFT = Vector3(-1, 0, 0)
Vector3.BACK = Vector3(0, 0, 1)
Vector3.FORWARD = Vector3(0, 0, -1)


class Vector2:
    __slots__ = ("x", "y")

    def __init__(self, x=0.0, y=0.0):
        self.x = float(x)
        self.y = float(y)

    def __add__(self, o):
        return Vector2(self.x + o.x, self.y + o.y)

    def __sub__(self, o):
        return Vector2(self.x - o.x, self.y - o.y)

    def __mul__(self, o):
        if isinstance(o, Vector2):
            return Vector2(self.x * o.x, self.y * o.y)
        return Vector2(self.x * o, self.y * o)

    __rmul__ = __mul__

    def __truediv__(self, o):
        return Vector2(self.x / o, self.y / o)

    def __neg__(self):
        return Vector2(-self.x, -self.y)

    def __repr__(self):
        return "Vector2(%g, %g)" % (self.x, self.y)

    def length(self):
        return math.hypot(self.x, self.y)

    def normalized(self):
        l = self.length()
        return Vector2(self.x / l, self.y / l) if l > 0.0 else Vector2()

    def dot(self, o):
        return self.x * o.x + self.y * o.y

    def lerp(self, o, w):
        return self + (o - self) * w


Vector2.ZERO = Vector2(0, 0)
Vector2.ONE = Vector2(1, 1)


def _srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _lin_to_srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055


class Color:
    __slots__ = ("r", "g", "b", "a")

    def __init__(self, r=0.0, g=None, b=0.0, a=1.0):
        if isinstance(r, Color):
            self.r, self.g, self.b = r.r, r.g, r.b
            self.a = r.a if g is None else float(g)
            return
        if isinstance(r, str):
            s = r.lstrip("#")
            self.r = int(s[0:2], 16) / 255.0
            self.g = int(s[2:4], 16) / 255.0
            self.b = int(s[4:6], 16) / 255.0
            self.a = int(s[6:8], 16) / 255.0 if len(s) >= 8 else 1.0
            if g is not None:
                self.a = float(g)
            return
        self.r = float(r)
        self.g = float(g or 0.0)
        self.b = float(b)
        self.a = float(a)

    def __repr__(self):
        return "Color(%.3f, %.3f, %.3f, %.3f)" % (self.r, self.g, self.b, self.a)

    def __mul__(self, o):
        if isinstance(o, Color):
            return Color(self.r * o.r, self.g * o.g, self.b * o.b, self.a * o.a)
        return Color(self.r * o, self.g * o, self.b * o, self.a * o)

    def darkened(self, amount):
        return Color(self.r * (1.0 - amount), self.g * (1.0 - amount), self.b * (1.0 - amount), self.a)

    def lightened(self, amount):
        return Color(self.r + (1.0 - self.r) * amount, self.g + (1.0 - self.g) * amount,
                     self.b + (1.0 - self.b) * amount, self.a)

    def lerp(self, o, w):
        return Color(self.r + (o.r - self.r) * w, self.g + (o.g - self.g) * w,
                     self.b + (o.b - self.b) * w, self.a + (o.a - self.a) * w)

    def srgb_to_linear(self):
        return Color(_srgb_to_lin(self.r), _srgb_to_lin(self.g), _srgb_to_lin(self.b), self.a)

    def linear_to_srgb(self):
        return Color(_lin_to_srgb(self.r), _lin_to_srgb(self.g), _lin_to_srgb(self.b), self.a)

    def get_luminance(self):
        return 0.2126 * self.r + 0.7152 * self.g + 0.0722 * self.b

    def to_html(self, with_alpha=True):
        v = [self.r, self.g, self.b] + ([self.a] if with_alpha else [])
        return "".join("%02x" % int(round(max(0.0, min(1.0, c)) * 255)) for c in v)


Color.WHITE = Color(1, 1, 1, 1)
Color.BLACK = Color(0, 0, 0, 1)


class Packed(list):
    """A packed array or a plain Array made by a constructor: a list with Godot's method names."""

    def size(self):
        return len(self)

    def is_empty(self):
        return len(self) == 0

    def append_array(self, other):
        self.extend(other)

    def has(self, v):
        return v in self

    def resize(self, n):
        del self[n:]
        while len(self) < n:
            self.append(None)


def _packed(*args):
    return Packed(args[0]) if args else Packed()


class Rng:
    """RandomNumberGenerator. The numbers differ from Godot's; the preview only needs variety."""

    def __init__(self):
        self._r = random.Random(0)
        self._seed = 0

    @classmethod
    def new(cls):
        return cls()

    @property
    def seed(self):
        return self._seed

    @seed.setter
    def seed(self, v):
        self._seed = v
        self._r = random.Random(v)

    def randf(self):
        return self._r.random()

    def randi(self):
        return self._r.getrandbits(32)

    def randf_range(self, a, b):
        return a + (b - a) * self._r.random()

    def randi_range(self, a, b):
        return self._r.randint(a, b)


class ArrayMesh:
    """Keeps the arrays a script hands to add_surface_from_arrays, so the preview can read them."""

    def __init__(self):
        self.surfaces = []

    @classmethod
    def new(cls):
        return cls()

    def add_surface_from_arrays(self, primitive, arrays):
        self.surfaces.append(arrays)


class _Mesh:
    ARRAY_VERTEX = 0
    ARRAY_NORMAL = 1
    ARRAY_TANGENT = 2
    ARRAY_COLOR = 3
    ARRAY_TEX_UV = 4
    ARRAY_INDEX = 12
    ARRAY_MAX = 13
    PRIMITIVE_TRIANGLES = 3


def _it(x):
    """`for i in 4:` counts from 0 to 3 in GDScript."""
    if isinstance(x, bool):
        raise TypeError("cannot loop over a bool")
    if isinstance(x, int):
        return range(x)
    if isinstance(x, float):
        return range(int(x))
    return x


def _size(x):
    return len(x)


def _empty(x):
    return len(x) == 0


def _resize(x, n):
    del x[n:]
    while len(x) < n:
        x.append(None)


def _clamp(v, lo, hi):
    return max(lo, min(hi, v))


def _lerp(a, b, t):
    return a + (b - a) * t


def _sign(v):
    return (v > 0) - (v < 0)


def _posmod(a, b):
    return a % b


BUILTINS = {
    "true": True, "false": False, "null": None,
    "PI": math.pi, "TAU": math.tau, "INF": math.inf,
    "Vector3": Vector3, "Vector2": Vector2, "Color": Color,
    "PackedVector3Array": _packed, "PackedVector2Array": _packed, "PackedColorArray": _packed,
    "PackedInt32Array": _packed, "PackedFloat32Array": _packed, "PackedStringArray": _packed,
    "Array": _packed, "Dictionary": dict, "String": str,
    "RandomNumberGenerator": Rng, "ArrayMesh": ArrayMesh, "Mesh": _Mesh,
    "sin": math.sin, "cos": math.cos, "tan": math.tan, "atan2": math.atan2, "sqrt": math.sqrt,
    "pow": math.pow, "floor": math.floor, "ceil": math.ceil, "fmod": math.fmod,
    "absf": abs, "absi": abs, "abs": abs, "minf": min, "maxf": max, "mini": min, "maxi": max,
    "min": min, "max": max, "clampf": _clamp, "clampi": _clamp, "clamp": _clamp,
    "lerpf": _lerp, "lerp": _lerp, "signf": _sign, "signi": _sign, "floori": lambda v: int(math.floor(v)),
    "ceili": lambda v: int(math.ceil(v)), "roundi": lambda v: int(round(v)), "floorf": math.floor,
    "ceilf": math.ceil, "deg_to_rad": math.radians, "rad_to_deg": math.degrees, "posmod": _posmod,
    "fposmod": _posmod, "smoothstep": lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(_clamp((x - a) / (b - a), 0.0, 1.0)),
    "int": int, "float": float, "str": str, "len": len, "range": range, "hash": hash,
    "_it": _it, "_size": _size, "_empty": _empty, "_resize": _resize,
}


# ----------------------------------------------------------------- the translator

_TYPE = r"[\w\.]+(?:\[[\w\., ]*\])?"


def _split_args(s):
    out, depth, cur, quote = [], 0, "", ""
    for ch in s:
        if quote:
            cur += ch
            if ch == quote:
                quote = ""
            continue
        if ch in "\"'":
            quote = ch
            cur += ch
        elif ch in "([{":
            depth += 1
            cur += ch
        elif ch in ")]}":
            depth -= 1
            cur += ch
        elif ch == "," and depth == 0:
            out.append(cur)
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur)
    return out


def _args(sig):
    names = []
    for a in _split_args(sig):
        a = a.strip()
        m = re.match(r"^(\w+)\s*(?::=\s*(.+)|:\s*%s\s*(?:=\s*(.+))?|=\s*(.+))?$" % _TYPE, a)
        if not m:
            raise SyntaxError("cannot read argument: " + a)
        default = m.group(2) or m.group(3) or m.group(4)
        names.append(m.group(1) + ((" = " + default) if default else ""))
    return names


def _code_part(line):
    """Splits a line into (code, comment) at the first # that is not inside a string."""
    quote = ""
    for i, ch in enumerate(line):
        if quote:
            if ch == quote and line[i - 1] != "\\":
                quote = ""
        elif ch in "\"'":
            quote = ch
        elif ch == "#":
            return line[:i], line[i:]
    return line, ""


def _expr(code):
    code = re.sub(r"\.append_array\(", ".extend(", code)
    code = re.sub(r"((?:self\.)?[A-Za-z_][\w\.]*(?:\[[^\[\]]*\])*)\.size\(\)", r"_size(\1)", code)
    code = re.sub(r"((?:self\.)?[A-Za-z_][\w\.]*(?:\[[^\[\]]*\])*)\.is_empty\(\)", r"_empty(\1)", code)
    code = re.sub(r"((?:self\.)?[A-Za-z_][\w\.]*)\.resize\(([^()]*)\)", r"_resize(\1, \2)", code)
    return code


def to_python(src, name="script"):
    """Returns (python source, is_class)."""
    lines = src.split("\n")
    is_class = any(re.match(r"^func\s+\w+", l) for l in lines)
    members, methods, statics = [], [], []
    if is_class:
        for l in lines:
            m = re.match(r"^var\s+(\w+)", l)
            if m:
                members.append(m.group(1))
            m = re.match(r"^func\s+(\w+)", l)
            if m:
                methods.append(m.group(1))
            m = re.match(r"^static func\s+(\w+)", l)
            if m:
                statics.append(m.group(1))

    def selfify(code):
        for nm in members + methods:
            code = re.sub(r"(?<![\w\.\"'])%s\b" % re.escape(nm), "self." + nm, code)
        return code

    head, init, body = [], [], []
    in_method = False        # inside an instance method (class mode): indent once more
    in_string = False
    for raw in lines:
        if raw.count('"""') % 2 == 1:
            in_string = not in_string
            (body if in_method or not is_class else head).append(("\t" if in_method else "") + raw)
            continue
        if in_string:
            (body if in_method or not is_class else head).append(("\t" if in_method else "") + raw)
            continue
        code, comment = _code_part(raw)
        stripped = code.strip()
        top = not raw.startswith(("\t", " "))
        if top and stripped:
            in_method = False
        if stripped.startswith(("extends ", "class_name ", "signal ", "@")):
            continue
        m = re.match(r"^(\s*)const\s+(\w+)\s*(?::=|:\s*%s\s*=|=)\s*preload\(\"(.+)\"\)\s*$" % _TYPE, code)
        if m:
            head.append("%s%s = _preload(\"%s\")" % (m.group(1), m.group(2), m.group(3)))
            continue
        m = re.match(r"^(\s*)const\s+(\w+)\s*(?::=|:\s*%s\s*=|=)\s*(.*)$" % _TYPE, code)
        if m:
            (head if top else body).append(("\t" if in_method and not top else "") + "%s%s = %s" % (m.group(1), m.group(2), _expr(m.group(3))))
            continue
        m = re.match(r"^(\s*)(static\s+)?func\s+(\w+)\((.*)\)\s*(?:->\s*%s\s*)?:\s*$" % _TYPE, code)
        if m:
            args = _args(m.group(4))
            if is_class and not m.group(2):
                in_method = True
                body.append("\tdef %s(%s):" % (m.group(3), ", ".join(["self"] + args)))
            else:
                (body if not is_class else head).append("def %s(%s):" % (m.group(3), ", ".join(args)))
            continue
        m = re.match(r"^(\s*)(?:static\s+)?var\s+(\w+)\s*(.*)$", code)
        if m:
            rest = m.group(3).strip()
            if rest.startswith(":="):
                value = rest[2:].strip()
            elif rest.startswith("="):
                value = rest[1:].strip()
            elif rest.startswith(":"):
                mm = re.match(r"^:\s*%s\s*(?:=\s*(.*))?$" % _TYPE, rest)
                if not mm:
                    raise SyntaxError("%s: cannot read: %s" % (name, raw))
                value = mm.group(1) if mm.group(1) is not None else "None"
            else:
                value = "None"
            value = _expr(value)
            if top and is_class:
                init.append("\t\tself.%s = %s" % (m.group(2), value))
            else:
                line = "%s%s = %s" % (m.group(1), m.group(2), selfify(value) if in_method else value)
                (body if in_method or not is_class else head).append(("\t" if in_method else "") + line)
            continue
        m = re.match(r"^(\s*)for\s+(\w+)\s+in\s+(.+):\s*$", code)
        if m:
            it = _expr(m.group(3))
            line = "%sfor %s in _it(%s):" % (m.group(1), m.group(2), selfify(it) if in_method else it)
            (body if in_method or not is_class else head).append(("\t" if in_method else "") + line)
            continue
        code = _expr(code)
        if in_method:
            code = selfify(code)
        (body if in_method or not is_class else head).append(("\t" if in_method else "") + code)
    if not is_class:
        return "\n".join(head + body), False
    out = head + ["class _Script:", "\tdef __init__(self):"] + (init or ["\t\tpass"]) + [
        "\t@classmethod", "\tdef new(cls):", "\t\treturn cls()"] + body
    for s in statics:
        out.append("_Script.%s = staticmethod(%s)" % (s, s))
    return "\n".join(out), True


_loaded = {}
_stubs = {}


def stub(res_path, obj):
    """Gives preload() of a script the preview does not run (materials, for one) a stand-in."""
    _stubs[res_path] = obj


def load(res_path):
    """Loads res://... as a Python class (scripts with methods) or a namespace (static scripts)."""
    if res_path in _stubs:
        return _stubs[res_path]
    if res_path in _loaded:
        return _loaded[res_path]
    path = os.path.join(ROOT, res_path.replace("res://", ""))
    src = open(path, encoding="utf-8").read()
    py, is_class = to_python(src, res_path)
    env = dict(BUILTINS)
    env["_preload"] = load
    try:
        exec(compile(py, res_path, "exec"), env)
    except SyntaxError as e:
        bad = py.split("\n")[(e.lineno or 1) - 1]
        raise SyntaxError("%s line %s: %s\n    %s" % (res_path, e.lineno, e.msg, bad))
    obj = env["_Script"] if is_class else types.SimpleNamespace(**{k: v for k, v in env.items() if k not in BUILTINS})
    _loaded[res_path] = obj
    return obj


if __name__ == "__main__":
    import sys
    print(to_python(open(sys.argv[1], encoding="utf-8").read())[0])
