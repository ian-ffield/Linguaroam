# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Loads a rules file written in the plain subset of GDScript as a Python namespace, without Godot.

The three activity-rule files of 0.9.76 (calendar.gd, fishing.gd, race.gd) are written in the plain subset:
typed `var x: T = ...`, `static func` with one-line signatures, no `:=`, no `.has()`, `.is_empty()`, `String()`,
`min()`, `max()`, `floor()` or `str()`. This loader turns each one into Python line by line, the same way
test_missions.py does for missions.gd, and runs it.

`check_plain_subset` scans a file for constructs that are outside the subset, so a file that the tests can load
is also a file the rules say is safe to keep plain.
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FORBIDDEN = [
    (":=", "the := operator"),
    (".is_empty()", ".is_empty()"),
    (".has(", ".has()"),
    ("String(", "String() cast"),
    ("min(", "min()"),
    ("max(", "max()"),
    ("floor(", "floor()"),
    ("str(", "str()"),
    ("match ", "match"),
    ("preload(", "preload()"),
]


def to_python(src: str) -> str:
    out = []
    for line in src.split("\n"):
        if line.startswith("extends "):
            continue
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
        line = re.sub(r"([\w\.\[\]\"]+)\.size\(\)", r"len(\1)", line)
        # GDScript's "fmt" % [a, b] is a Python tuple: "fmt" % (a, b,). The trailing comma keeps a one-item list a tuple.
        line = re.sub(r"%\s*\[(.*)\]\s*$", r"% (\1,)", line)
        out.append(line)
    return "\n".join(out)


def load(name: str) -> dict:
    """Runs scripts/core/<name> and returns its namespace (its constants and static functions)."""
    path = os.path.join(ROOT, "scripts", "core", name)
    src = open(path, encoding="utf-8").read()
    env = {"true": True, "false": False, "null": None, "__name__": name}
    exec(compile(to_python(src), name, "exec"), env)
    return env


def check_plain_subset(name: str) -> list:
    """Returns the list of constructs found in scripts/core/<name> that are outside the plain subset."""
    path = os.path.join(ROOT, "scripts", "core", name)
    found = []
    for n, line in enumerate(open(path, encoding="utf-8").read().split("\n"), 1):
        code = line.split("#", 1)[0]
        for token, label in FORBIDDEN:
            if token in code:
                found.append("%s:%d uses %s" % (name, n, label))
    return found
