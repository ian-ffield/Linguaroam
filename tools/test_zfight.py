#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the output of the z-fighting scan (tools/zfight_scan.gd) without Godot.

The scan writes one record per flicker pair: its zone (from the gap and the camera's depth precision), its gap, and its two
colours. The rules checked here are the scan's own: a pair is a flicker only when its gap is under MAX_GAP and its two colours
differ; the zone follows from d* = sqrt(gap * NEAR * 2^24); and the groups and stats are totals of the findings.

Run from the repository root:   python3 tools/test_zfight.py            (made-up findings)
                                python3 tools/test_zfight.py FILE.json  (also checks a real scan file)
Exit code 1 on any failure.
"""
import json
import math
import sys

NEAR = 0.8                 # camera.near in world.gd, as zfight_scan.gd
DEPTH_STEPS = 2.0 ** 24    # a 24-bit depth buffer
MAX_GAP = 0.016            # metres, as zfight_scan.gd
ZONE_NEAR, ZONE_MID, ZONE_FAR = 100.0, 220.0, 460.0
LIMITS = [ZONE_NEAR, ZONE_MID, ZONE_FAR]


def d_star(gap_m):
    return math.sqrt(gap_m * NEAR * DEPTH_STEPS)


def zone_for(gap_m):
    d = d_star(gap_m)
    if d >= ZONE_FAR:
        return "beyond_far"
    if d >= ZONE_MID:
        return "far"
    if d >= ZONE_NEAR:
        return "mid"
    return "near"


def finding(gap_mm, colour_a="#9D978D", colour_b="#D6D0C2", normal=(0.0, 1.0, 0.0)):
    gap_m = gap_mm / 1000.0
    return {"zone": zone_for(gap_m), "gap_mm": gap_mm, "d_star_m": round(d_star(gap_m), 1),
            "colour_a": colour_a, "colour_b": colour_b, "normal": list(normal),
            "x": 0.0, "y": 0.0, "z": 0.0, "area_m2": 0.1}


def make_doc(findings):
    groups = {}
    for f in findings:
        key = "%s | %s | %s" % (f["zone"], f["colour_a"], f["colour_b"])
        g = groups.setdefault(key, {"pairs": 0, "area_m2": 0.0})
        g["pairs"] += 1
        g["area_m2"] += f["area_m2"]
    return {"near_m": NEAR, "max_gap_m": MAX_GAP, "zone_limits_m": LIMITS,
            "stats": {"flicker_pairs": len(findings)}, "groups": groups, "findings": findings}


def validate(doc):
    """Returns the list of problems with a scan document; an empty list means it is consistent."""
    problems = []
    if doc.get("zone_limits_m") != LIMITS:
        problems.append("zone limits %s differ from the scanner's %s" % (doc.get("zone_limits_m"), LIMITS))
    findings = doc.get("findings", [])
    for i, f in enumerate(findings):
        gap_m = f["gap_mm"] / 1000.0
        if gap_m >= MAX_GAP:
            problems.append("finding %d: gap %.2f mm is not under the %.0f mm limit" % (i, f["gap_mm"], MAX_GAP * 1000))
        if f["zone"] != zone_for(gap_m):
            problems.append("finding %d: zone %s, but a %.2f mm gap gives %s" % (i, f["zone"], f["gap_mm"], zone_for(gap_m)))
        if f["colour_a"] == f["colour_b"]:
            problems.append("finding %d: both sides are %s, which is not a flicker" % (i, f["colour_a"]))
        length = math.sqrt(sum(v * v for v in f["normal"]))
        if abs(length - 1.0) > 1e-3:
            problems.append("finding %d: normal %s is not a unit vector" % (i, f["normal"]))
    expected = {}
    for f in findings:
        key = "%s | %s | %s" % (f["zone"], f["colour_a"], f["colour_b"])
        expected[key] = expected.get(key, 0) + 1
    groups = doc.get("groups", {})
    for key, g in groups.items():
        if key.count(" | ") != 2:
            problems.append("group key '%s' is not 'zone | colour | colour'" % key)
        if g["pairs"] != expected.get(key, 0):
            problems.append("group '%s' counts %d pairs, the findings have %d" % (key, g["pairs"], expected.get(key, 0)))
    for key in expected:
        if key not in groups:
            problems.append("findings for '%s' have no group" % key)
    if doc.get("stats", {}).get("flicker_pairs") != len(findings):
        problems.append("stats say %s flicker pairs, the findings list %d"
                        % (doc.get("stats", {}).get("flicker_pairs"), len(findings)))
    if any("visible" in f for f in findings):
        seen = [f for f in findings if f.get("visible")]
        if doc.get("stats", {}).get("visible_pairs") != len(seen):
            problems.append("stats say %s visible pairs, the findings have %d"
                            % (doc.get("stats", {}).get("visible_pairs"), len(seen)))
        vg = {}
        for f in seen:
            key = "%s | %s | %s" % (f["zone"], f["colour_a"], f["colour_b"])
            vg[key] = vg.get(key, 0) + 1
        if doc.get("visible_groups", {}) != vg:
            problems.append("visible_groups do not match the visible findings")
    return problems


def with_visibility(doc, flags):
    """Sets each finding's visible flag, and the visible count and groups the scan writes."""
    groups = {}
    for f, v in zip(doc["findings"], flags):
        f["visible"] = v
        if v:
            key = "%s | %s | %s" % (f["zone"], f["colour_a"], f["colour_b"])
            groups[key] = groups.get(key, 0) + 1
    doc["visible_groups"] = groups
    doc["stats"]["visible_pairs"] = sum(1 for v in flags if v)
    return doc


def test_zone_rule():
    cases = [(0.0, "near"), (1.0, "mid"), (10.0, "far"), (16.0, "beyond_far")]
    return [("%.1f mm gives %s" % (gap, want), zone_for(gap / 1000.0) == want) for gap, want in cases]


def test_consistent_document_passes():
    doc = make_doc([finding(0.0), finding(1.0, "#493222", "#9D978D"), finding(10.0, "#2E323B", "#71777C")])
    return [("a consistent document has no problems", validate(doc) == [])]


def test_wrong_zone_is_caught():
    bad = finding(1.0)
    bad["zone"] = "near"
    return [("a mislabelled zone is caught", any("zone" in p for p in validate(make_doc([bad]))))]


def test_gap_over_limit_is_caught():
    return [("a 16 mm gap is not a flicker", any("limit" in p for p in validate(make_doc([finding(16.0)]))))]


def test_same_colour_is_caught():
    return [("two equal colours are not a flicker",
             any("not a flicker" in p for p in validate(make_doc([finding(0.0, "#D6D0C2", "#D6D0C2")]))))]


def test_consistent_visibility_passes():
    doc = with_visibility(make_doc([finding(0.0), finding(1.0, "#493222", "#9D978D")]), [True, False])
    return [("consistent visible flags and counts have no problems", validate(doc) == [])]


def test_visible_count_mismatch_is_caught():
    doc = with_visibility(make_doc([finding(0.0), finding(1.0, "#493222", "#9D978D")]), [True, False])
    doc["stats"]["visible_pairs"] = 2
    return [("a wrong visible count is caught", any("visible pairs" in p for p in validate(doc)))]


def test_visible_group_mismatch_is_caught():
    doc = with_visibility(make_doc([finding(0.0), finding(0.0)]), [True, False])
    doc["visible_groups"] = {next(iter(doc["visible_groups"])): 2}
    return [("a visible group that overcounts is caught", any("visible_groups" in p for p in validate(doc)))]


def test_group_total_is_caught():
    doc = make_doc([finding(0.0), finding(0.0)])
    key = next(iter(doc["groups"]))
    doc["groups"][key]["pairs"] = 1
    return [("a group that undercounts is caught", any("counts 1 pairs" in p for p in validate(doc)))]


def test_stats_total_is_caught():
    doc = make_doc([finding(0.0)])
    doc["stats"]["flicker_pairs"] = 5
    return [("stats that disagree with the findings are caught", any("stats say" in p for p in validate(doc)))]


def main():
    results = []
    for test in (test_zone_rule, test_consistent_document_passes, test_wrong_zone_is_caught,
                 test_gap_over_limit_is_caught, test_same_colour_is_caught, test_group_total_is_caught,
                 test_stats_total_is_caught, test_consistent_visibility_passes,
                 test_visible_count_mismatch_is_caught, test_visible_group_mismatch_is_caught):
        results.extend(test())
    if len(sys.argv) > 1:
        with open(sys.argv[1], encoding="utf-8") as fh:
            real = validate(json.load(fh))
        results.append(("the scan file %s is consistent (%d problems)" % (sys.argv[1], len(real)), not real))
        for p in real[:10]:
            print("  " + p)
    failed = [name for name, ok in results if not ok]
    for name, ok in results:
        print(("PASS " if ok else "FAIL ") + name)
    print("zfight checks: %d passed, %d failed" % (len(results) - len(failed), len(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
