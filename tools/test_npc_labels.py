#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Every resident's label shows a job on its second line, never a shop or place name (qa15 cycle 12, class 7).

Usage:  python3 tools/test_npc_labels.py

The label is "<name>\\n<role_sv>" (npc.gd). This reads data/sv/world.json and checks each resident's role_sv against
the list of Swedish jobs and roles, and against the building signs, which are place names.

Exit code 0 = all good, 1 = a check failed.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data", "sv", "world.json")

# The Swedish jobs and roles a resident label may show. Keep in step with JOBS_SV in tools/audit_scene.gd.
JOBS_SV = {
    "Konditor", "Butiksbiträde", "Biljettförsäljare", "Trädgårdsodlare", "Bibliotekarie",
    "Frisör", "Gymmedlem", "Dansledare", "Språkexaminator", "SFI-lärare", "Naturguide",
    "Pensionär", "Student", "Turist", "Granne", "Skejtare", "Busschaufför", "Vandrare", "Konditoriägare",
}

failures = []
checked = 0


def check(ok: bool, what: str) -> None:
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL: " + what)


def main() -> int:
    with open(DATA, encoding="utf-8") as fh:
        world = json.load(fh)
    signs = set()
    for b in world.get("buildings", []):
        if b.get("sign"):
            signs.add(b["sign"])
    for npc in world.get("npcs", []):
        role = npc.get("role_sv", "")
        check(role in JOBS_SV, "%s: role_sv \"%s\" is not a Swedish job in the list" % (npc.get("id"), role))
        check(role not in signs, "%s: role_sv \"%s\" is a shop or place sign" % (npc.get("id"), role))
    print("checked %d, failed %d" % (checked, len(failures)))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
