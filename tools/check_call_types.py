#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Finds argument-type mismatches at call sites in the GDScript files, without Godot.

Usage:  python3 tools/check_call_types.py

Godot checks argument types when a script compiles, and a mismatch stops every script that loads it. The Python
tests run the logic but ignore those types, so they cannot see this. This checker reads the typed parameters of
each function, the declared types of the locals and parameters in each function, and the literals passed in,
and reports a call whose argument is clearly a different kind from its parameter: a String where an Array is
expected, a Dictionary where a String is expected, and so on.

It is a heuristic. It only judges arguments whose type it can read (literals, and plain variables with a
declared type). It does not replace Godot's own check, which still has to be run.

Exit code 0 = no mismatches found, 1 = at least one found.
"""
import glob
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ROOT = os.path.abspath(ROOT)

# Kinds of value. Types that Godot converts between implicitly (int and float) share a kind. Types the checker
# does not judge (Variant, objects, packed arrays) map to None and are never reported.
KIND = {
    "String": "str", "StringName": "str",
    "Array": "arr",
    "Dictionary": "dict",
    "bool": "bool",
    "int": "num", "float": "num",
    "Vector2": "Vector2", "Vector2i": "Vector2", "Vector3": "Vector3", "Color": "Color",
}


def strip_comment(line: str) -> str:
    """The line without a trailing # comment (a # inside a string does not count)."""
    out = []
    quote = None
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            out.append(c)
            if c == "\\" and i + 1 < len(line):
                out.append(line[i + 1])
                i += 2
                continue
            if c == quote:
                quote = None
        elif c in "\"'":
            quote = c
            out.append(c)
        elif c == "#":
            break
        else:
            out.append(c)
        i += 1
    return "".join(out)


def mask_strings(line: str) -> str:
    """The same line with the inside of each string replaced by underscores, so the positions still match."""
    out = []
    quote = None
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\" and i + 1 < len(line):
                out.append("__")
                i += 2
                continue
            if c == quote:
                quote = None
                out.append(c)
            else:
                out.append("_")
        elif c in "\"'":
            quote = c
            out.append(c)
        else:
            out.append(c)
        i += 1
    return "".join(out)


def top_split(text: str) -> list:
    """Splits on commas that are not inside brackets or strings."""
    parts, depth, quote, cur = [], 0, None, []
    i = 0
    while i < len(text):
        c = text[i]
        if quote:
            cur.append(c)
            if c == "\\" and i + 1 < len(text):
                cur.append(text[i + 1])
                i += 2
                continue
            if c == quote:
                quote = None
        elif c in "\"'":
            quote = c
            cur.append(c)
        elif c in "([{":
            depth += 1
            cur.append(c)
        elif c in ")]}":
            depth -= 1
            cur.append(c)
        elif c == "," and depth == 0:
            parts.append("".join(cur).strip())
            cur = []
        else:
            cur.append(c)
        i += 1
    tail = "".join(cur).strip()
    if tail:
        parts.append(tail)
    return parts


def close_paren(masked: str, open_at: int) -> int:
    """Index of the ')' matching the '(' at open_at, or -1 when the call runs on to another line."""
    depth = 0
    for i in range(open_at, len(masked)):
        if masked[i] == "(":
            depth += 1
        elif masked[i] == ")":
            depth -= 1
            if depth == 0:
                return i
    return -1


def literal_kind(arg: str, declared: dict):
    if arg[:1] in "\"'":
        return "str"
    if arg.startswith("["):
        return "arr"
    if arg.startswith("{"):
        return "dict"
    if arg in ("true", "false"):
        return "bool"
    if re.fullmatch(r"-?\d+", arg) or re.fullmatch(r"-?\d+\.\d*", arg):
        return "num"
    if re.match(r"Vector2\(", arg):
        return "Vector2"
    if re.match(r"Vector3\(", arg):
        return "Vector3"
    if re.match(r"Color\(", arg):
        return "Color"
    if re.fullmatch(r"\w+", arg):
        return param_kind(declared.get(arg))
    if re.fullmatch(r"len\(.*\)", arg):
        return "num"
    return None


def param_kind(type_name):
    return KIND.get(type_name) if type_name else None


def autoloads() -> dict:
    """Autoload name -> the script it loads, from project.godot."""
    out = {}
    section = None
    with open(os.path.join(ROOT, "project.godot"), encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line.startswith("["):
                section = line
                continue
            m = re.match(r'^(\w+)="\*res://(.+)"$', line)
            if m and section == "[autoload]":
                out[m.group(1)] = m.group(2)
    return out


def main() -> int:
    files = sorted(glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True))
    rel = {f: os.path.relpath(f, ROOT).replace(os.sep, "/") for f in files}
    texts = {f: open(f, encoding="utf-8").read().split("\n") for f in files}

    # 1. Every function's typed parameters, per file.
    funcs = {}
    for f in files:
        table = {}
        for line in texts[f]:
            code = strip_comment(line)
            m = re.match(r"^(?:static\s+)?func\s+(\w+)\s*\((.*)\)\s*(?:->\s*[\w\[\]]+)?\s*:\s*$", code)
            if not m:
                continue
            params = []
            for p in top_split(m.group(2)):
                p = p.split("=")[0].strip()
                pm = re.match(r"^(\w+)\s*(?::\s*([\w\[\]]+))?$", p)
                if pm:
                    params.append((pm.group(1), pm.group(2)))
            table[m.group(1)] = params
        funcs[rel[f]] = table

    # 2. Aliases for preloaded scripts (const X := preload(...)) and the autoloads.
    auto = {name: path for name, path in autoloads().items()}

    problems = []
    for f in files:
        lines = texts[f]
        aliases = {}
        for line in lines:
            m = re.match(r'^const\s+(\w+)\s*(?::\s*\w+)?\s*:?=\s*preload\("res://([^"]+)"\)', strip_comment(line))
            if m:
                aliases[m.group(1)] = m.group(2)

        # Walk the function bodies: each starts at column 0 and runs to the next column-0 line.
        body = None
        declared = {}
        for n, raw in enumerate(lines, 1):
            code = strip_comment(raw)
            if code.strip() and not code[0].isspace():
                m = re.match(r"^(?:static\s+)?func\s+(\w+)\s*\((.*)\)", code)
                body = m.group(1) if m else None
                declared = {}
                if m:
                    for p in top_split(m.group(2)):
                        p = p.split("=")[0].strip()
                        pm = re.match(r"^(\w+)\s*:\s*([\w\[\]]+)$", p)
                        if pm:
                            declared[pm.group(1)] = pm.group(2)
                continue
            if body is None or not code.strip():
                continue
            # Locals: typed ones are kept; anything else with that name is marked unknown.
            for lm in re.finditer(r"\b(?:var|const)\s+(\w+)\s*(?::\s*([\w\[\]]+))?", code):
                name, typ = lm.group(1), lm.group(2)
                if typ and declared.get(name, typ) != typ:
                    declared[name] = None
                elif typ:
                    declared[name] = typ
                else:
                    declared[name] = None
            for fm in re.finditer(r"\bfor\s+(\w+)\s+in\b", code):
                declared[fm.group(1)] = None

            masked = mask_strings(code)
            for cm in re.finditer(r"(?:(\w+)\.)?(\w+)\s*\(", masked):
                alias, name = cm.group(1), cm.group(2)
                if alias is None and name not in funcs[rel[f]]:
                    continue
                if alias is not None and alias not in aliases and alias not in auto:
                    continue
                if name in ("func", "if", "while", "for", "return", "match", "elif"):
                    continue
                # The table that holds the called function.
                if alias is None:
                    target = funcs[rel[f]]
                    where = rel[f]
                elif alias in aliases:
                    where = "scripts/" + aliases[alias]
                    target = funcs.get(where, {})
                else:
                    where = "scripts/" + auto[alias]
                    target = funcs.get(where, {})
                if name not in target:
                    continue
                open_at = cm.end() - 1
                close_at = close_paren(masked, open_at)
                if close_at < 0:
                    continue
                args = top_split(code[open_at + 1:close_at])
                params = target[name]
                for i, arg in enumerate(args):
                    if i >= len(params):
                        break
                    pname, ptype = params[i]
                    want = param_kind(ptype)
                    got = literal_kind(arg, declared)
                    if want is None or got is None or want == got:
                        continue
                    problems.append((rel[f], n, "%s(%s): argument %d is %s, but %s takes %s for '%s'" % (
                        name, arg, i + 1, got, name, ptype, pname)))

    for path, n, text in problems:
        print("%s:%d  %s" % (path, n, text))
    print()
    print("%d call(s) with an argument of a different kind from its parameter" % len(problems))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
