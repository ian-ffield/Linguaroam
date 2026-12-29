#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Visual placement audit, as a regression test (qa15 cycle 12).

Usage:  python3 tools/test_scene_audit.py            (GODOT env var, or the default path below)

Runs tools/audit_scene.tscn headless. It builds the town and all 16 city chunks, rasterises the flat surfaces and
checks the placement defects a player can see:

  class 3   a footpath (kerb) surface laid over a road surface
  class 4   a street laid twice along a chunk seam (a strip, not a junction); two colours at one height on the
            ground (visible z-fighting: the car park over the block paving, the stream over the lawn)
  class 6   a prop or person whose base sits in a walkway surface (cobble, asphalt, bike lane)
  class 6   an NPC whose feet are buried in the ground
  class 7   an NPC label whose second line is a shop name, not a job
  class 11  a street lamp base standing in a road or bike lane
  class 12  an NPC's blob shadow under the walkway it stands on (cobble, kerb, road)

Not asserted, reported only: same-colour duplicate faces away from the seams (they cannot be seen), and the roof
and upper-storey z-fighting (two colours at one height above 0.1 m), which is not yet fixed.

Each assertion names the defect it guards. Run it before a fix (the test fails) and after (it passes).
Godot must have its .godot import cache in the project (run `godot --headless --import` once if it is missing).

Exit code 0 = all good, 1 = a check failed.
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", os.path.expanduser("~/Downloads/Godot_v4.7.2-stable_linux.x86_64"))
failures = []
checked = 0


def check(ok: bool, what: str) -> None:
    global checked
    checked += 1
    if not ok:
        failures.append(what)
        print("FAIL: " + what)


def run_audit() -> dict:
    out_dir = tempfile.mkdtemp(prefix="scene_audit_")
    out = os.path.join(out_dir, "audit.json")
    cmd = [GODOT, "--headless", "--path", ROOT, "--scene", "res://tools/audit_scene.tscn", "--", "--out=" + out]
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=600)
    if proc.returncode != 0 or not os.path.exists(out):
        print(proc.stdout[-3000:])
        raise SystemExit("audit did not run: rc=%d" % proc.returncode)
    with open(out, encoding="utf-8") as fh:
        return json.load(fh)


def main() -> int:
    data = run_audit()
    stats = data.get("stats", {})
    findings = data.get("findings", [])
    by_class = data.get("findings_by_class", {})

    # Class 4: no street laid twice on a chunk seam (uncapped count from the audit's stats)
    seam = stats.get("class4_seam_duplicate_groups", -1)
    check(seam == 0, "class 4: %s street(s) built twice on a chunk seam" % seam)

    # Class 4: no visible z-fighting on the ground (two colours at one height, below 0.1 m): the car park over the
    # block paving, and the stream water over the lawn
    ground_fl = stats.get("class4_flicker_ground_groups", -1)
    check(ground_fl == 0, "class 4: %s ground-level z-fighting group(s) (two colours at one height)" % ground_fl)

    # Not asserted (reported only, see the report): same-colour duplicates away from the seams, which cannot be seen,
    # and the roof z-fighting above 0.1 m, which is not yet fixed
    print("info: %s same-colour duplicate groups (not seams), %s roof and upper z-fighting groups (not yet fixed)" % (
        stats.get("class4_duplicate_groups", -1) - stats.get("class4_seam_duplicate_groups", 0),
        stats.get("class4_flicker_groups", -1) - stats.get("class4_flicker_ground_groups", 0)))

    # Class 3: no footpath laid over road
    n3 = by_class.get("3", 0)
    check(n3 == 0, "class 3: %d footpath surface(s) over road (the bridge stub paving on the E-W road)" % n3)

    # Class 11: no lamp base in a road or bike lane
    n11 = by_class.get("11", 0)
    check(n11 == 0, "class 11: %d lamp base(s) in a road or bike lane" % n11)

    # Class 7: every NPC label's second line is a job
    n7 = by_class.get("7", 0)
    check(n7 == 0, "class 7: %d NPC label(s) show a shop or place name instead of a job" % n7)

    # Class 6: no NPC buried in the ground
    buried = [f for f in findings if f.get("class") == 6 and str(f.get("object", "")).startswith("Npc_")]
    check(not buried, "class 6: %d NPC(s) buried in the ground (feet below the surface)" % len(buried))

    # Class 6: no town prop sunk into a walkway surface (cobble, asphalt, bike lane)
    walk = [f for f in findings if f.get("class") == 6 and any(
        s in str(f.get("detail", "")) for s in ("(cobble)", "(asphalt)", "(bike_lane)"))]
    check(not walk, "class 6: %d prop base(s) sunk in cobble, asphalt or bike lane" % len(walk))

    # Class 12: each resident's blob shadow sits above the walkway under them (cobble, kerb), so it shows
    n12 = by_class.get("12", 0)
    check(n12 == 0, "class 12: %d resident(s) whose blob shadow is under the walkway" % n12)

    print("checked %d, failed %d" % (checked, len(failures)))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
