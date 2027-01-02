#!/usr/bin/env python3
"""Run every automated check in the repository in one go.

Usage, from the repository root:  python3 -B tools/run_all_checks.py [--jobs N]

Runs each tools/check_*.py and tools/test_*.py, the data validator, and a
comparison of each tools/probes/probe_wide*.py output with its baseline.
Each line of output is one check with a status:
  PASS     the check exited 0 (or the probe output matches its baseline).
  FAIL     the check exited non-zero or timed out, or a probe printed a Traceback.
  SKIP     the check needs Godot or a display, or a Python module that is not installed.
  CHANGED  a probe output differs from its baseline. A person should judge it; it is not a failure.
The checks run N at a time (half the processor's cores unless --jobs says otherwise); each works in files of its own.
When a Python module is missing, a line under the summary names it and the checks it kept from running.
The exit code is 1 when any check FAILs, otherwise 0.
"""
import glob
import os
import re
import shutil
import subprocess
import sys
import difflib
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TIMEOUT = 900
NEEDS_GODOT_OR_DISPLAY = {"test_scene_audit.py", "test_window_title.py", "check_props.py"}   # check_props reads a play-test report
EXTRA_ARGS = {"validate_data.py": ["sv"]}
KEYWORDS = ("FAIL", "MISS", "NO MEANING", "Error", "Traceback", "failed")


def last_line(lines):
    lines = [line for line in lines if line.strip()]
    return lines[-1][:120] if lines else ""


def detail_lines(lines):
    hits = [line[:200] for line in lines if any(k in line for k in KEYWORDS)]
    return hits[:15] or [line[:200] for line in lines if line.strip()][-6:]


def run_check(path, args):
    try:
        p = subprocess.run([sys.executable, "-B", path, *args], cwd=ROOT,
                           capture_output=True, text=True, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        return "FAIL", "timed out after %d s" % TIMEOUT, []
    lines = (p.stdout + p.stderr).splitlines()
    text = "\n".join(lines)
    if p.returncode != 0 and "ModuleNotFoundError" in text:
        match = re.search(r"No module named '([^']+)'", text)
        return "SKIP", "missing Python module %s" % (match.group(1) if match else "?"), lines
    if p.returncode == 0:
        return "PASS", last_line(lines), lines
    return "FAIL", "exit %d: %s" % (p.returncode, last_line(lines)), lines


def run_probe(path):
    name = os.path.basename(path)
    base = os.path.join(ROOT, "tools", "probes", "baselines", name[:-3] + "_A2.txt")
    try:
        p = subprocess.run([sys.executable, "-B", "-I", path, "A2"], cwd=ROOT,
                           capture_output=True, text=True, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        return "FAIL", "timed out after %d s" % TIMEOUT, []
    output = p.stdout + p.stderr
    if "Traceback" in output or p.returncode != 0:
        return "FAIL", "probe error (exit %d)" % p.returncode, output.splitlines()
    if not os.path.exists(base):
        return "SKIP", "no baseline file", []
    with open(base, encoding="utf-8") as f:
        expected = f.read().splitlines()
    got = output.splitlines()
    if got == expected:
        return "PASS", "matches baseline", []
    changed = [l for l in difflib.unified_diff(expected, got, lineterm="", n=0)
               if l[:1] in "+-" and l[:3] not in ("+++", "---")]
    return "CHANGED", "%d changed lines vs baseline" % len(changed), changed[:20]


def main():
    jobs = max(1, (os.cpu_count() or 2) // 2)
    if "--jobs" in sys.argv[1:-1]:
        jobs = max(1, int(sys.argv[sys.argv.index("--jobs") + 1]))
    godot = shutil.which("godot") or shutil.which("godot4")
    print("INFO  godot on PATH: %s" % (godot or "no (in-game tests will be skipped)"))
    checks = [os.path.join("tools", "validate_data.py")]
    checks += [os.path.relpath(p, ROOT) for p in sorted(glob.glob(os.path.join(ROOT, "tools", "check_*.py")))]
    checks += [os.path.relpath(p, ROOT) for p in sorted(glob.glob(os.path.join(ROOT, "tools", "test_*.py")))]
    probes = sorted(glob.glob(os.path.join(ROOT, "tools", "probes", "probe_wide*.py")))

    def one_check(rel):
        name = os.path.basename(rel)
        if name in NEEDS_GODOT_OR_DISPLAY:
            return "SKIP", rel, "needs Godot or a display", []
        if name == "test_ingame_talk.py" and not (godot or os.environ.get("GODOT")):
            return "SKIP", rel, "needs Godot (set GODOT or put it on PATH)", []
        status, detail, lines = run_check(os.path.join(ROOT, rel), EXTRA_ARGS.get(name, []))
        return status, rel, detail, lines

    def one_probe(path):
        status, detail, lines = run_probe(path)
        return status, "tools/probes/" + os.path.basename(path), detail, lines

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        results = list(pool.map(one_check, checks)) + list(pool.map(one_probe, probes))
    for status, label, detail, _ in results:
        print("%-8s %-40s %s" % (status, label, detail))
    counts = {}
    for status, *_ in results:
        counts[status] = counts.get(status, 0) + 1
    print("SUMMARY " + ", ".join("%s %d" % (k, counts[k]) for k in sorted(counts)))
    missing = {}
    for status, label, detail, _ in results:
        if status == "SKIP" and detail.startswith("missing Python module "):
            missing.setdefault(detail.rsplit(" ", 1)[1], []).append(os.path.basename(label))
    for module in sorted(missing):
        print("NOT RUN for want of the Python module %s: %s" % (module, ", ".join(missing[module])))
    failures = [r for r in results if r[0] == "FAIL"]
    for status, label, detail, lines in failures:
        print("\n--- FAIL %s: %s" % (label, detail))
        for line in detail_lines(lines):
            print("    " + line)
    for status, label, detail, lines in results:
        if status == "CHANGED":
            print("\n--- CHANGED %s (first lines of the diff)" % label)
            for line in lines[:20]:
                print("    " + line[:200])
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
