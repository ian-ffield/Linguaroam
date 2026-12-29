#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The game's window title shows the build name (qa15 cycle 12, bug 9): "LinguaRoam <BUILD>".

Usage:  python3 tools/test_window_title.py          (needs an X display; GODOT env var, or the default path below)

It starts the game windowed (tools/window_title_check.tscn boots scenes/main.tscn) with a temporary HOME and
XDG_DATA_HOME, so the player's save and logs are never touched; the temporary folder is removed afterwards.
It reads the window's _NET_WM_NAME
with xprop until it shows the build name or 40 seconds pass, and checks that it starts with "LinguaRoam " + BUILD.
A debug build adds " (DEBUG)" after it, which is allowed; a release build does not.

Exit code 0 = passed or skipped (no X display), 1 = the title is wrong.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", os.path.expanduser("~/Downloads/Godot_v4.7.2-stable_linux.x86_64"))


def build_name() -> str:
    with open(os.path.join(ROOT, "scripts", "main.gd"), encoding="utf-8") as fh:
        m = re.search(r'const BUILD := "([^"]+)"', fh.read())
    if not m:
        raise SystemExit("no BUILD constant in scripts/main.gd")
    return m.group(1)


def game_titles(pid: int) -> list:
    """The titles of the windows that process `pid` owns (its _NET_WM_PID), so a window left by another run is ignored."""
    out = subprocess.run(["xwininfo", "-root", "-tree"], stdout=subprocess.PIPE, text=True).stdout
    titles = []
    for line in out.splitlines():
        if "LinguaRoam" not in line and "Godot" not in line:
            continue
        wid = line.split()[0]
        props = subprocess.run(["xprop", "-id", wid, "_NET_WM_NAME", "_NET_WM_PID"], stdout=subprocess.PIPE,
                               text=True).stdout
        pid_m = re.search(r"_NET_WM_PID\(CARDINAL\) = (\d+)", props)
        if pid_m is None or int(pid_m.group(1)) != pid:
            continue
        m = re.search(r'_NET_WM_NAME\(UTF8_STRING\) = "(.*)"', props)
        if m:
            titles.append(m.group(1))
    return titles


def main() -> int:
    if not os.environ.get("DISPLAY") or not shutil.which("xwininfo") or not shutil.which("xprop"):
        print("SKIPPED: needs an X display and the xwininfo and xprop tools")
        return 0
    want = "LinguaRoam " + build_name()
    # A temporary HOME and XDG_DATA_HOME: the game writes its save and logs there, never to the player's folder.
    iso = tempfile.mkdtemp(prefix="linguaroam-title-")
    env = dict(os.environ, HOME=iso, XDG_DATA_HOME=os.path.join(iso, "xdg"))
    proc = subprocess.Popen([GODOT, "--path", ROOT, "--rendering-method", "gl_compatibility",
                             "--scene", "res://tools/window_title_check.tscn"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env)
    titles: list = []
    try:
        deadline = time.time() + 40
        while time.time() < deadline:
            time.sleep(1.0)
            titles = game_titles(proc.pid)
            if any(t.startswith(want) for t in titles):
                break
    finally:
        proc.kill()
        proc.wait()
        shutil.rmtree(iso, ignore_errors=True)
    ok = any(t.startswith(want) for t in titles)
    print("window titles seen: %s" % titles)
    if ok:
        print("passed: window title starts with \"%s\"" % want)
        return 0
    print("FAIL: no window title starts with \"%s\"" % want)
    return 1


if __name__ == "__main__":
    sys.exit(main())
