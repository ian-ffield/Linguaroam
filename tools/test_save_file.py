# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The save file survives damage, an interrupted write and a full disk (scripts/autoload/storage.gd). The settings and the
study clock (settings.gd, clock.gd) are tested in the same run, in two time zones.

Usage:  GODOT=/path/to/godot python3 tools/test_save_file.py

Runs tests/save_file_test.gd headless with a temporary folder for the saves and for the home folder, so no real save is
read or written. The full disk is a limit on how large a file may grow: a write fails partway, as it does on a disk with
no room left. Windows has no such limit, so that part is left out there.
Exit code 0 = all good, 1 = a check failed.
"""
import os
import shutil
import signal
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT") or shutil.which("godot") or shutil.which("godot4") or os.path.expanduser("~/Downloads/Godot_v4.7.2-stable_linux.x86_64")
FILE_LIMIT = 8192       # bytes: more than the small saves in the test, less than the large ones


def no_room():
    import resource
    signal.signal(signal.SIGXFSZ, signal.SIG_IGN)       # the write returns an error instead of ending the program
    resource.setrlimit(resource.RLIMIT_FSIZE, (FILE_LIMIT, FILE_LIMIT))


def run(script, extra, limit, zone, seconds=120):
    """Runs tests/<script> headless with a folder of its own. Returns whether it passed, and its lines worth showing."""
    with tempfile.TemporaryDirectory(prefix="linguaroam-save-", ignore_cleanup_errors=True) as tmp:
        saves = os.path.join(tmp, "saves") + "/"
        os.makedirs(saves)
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=os.path.join(tmp, "data"), TZ=zone)
        p = subprocess.run([GODOT, "--headless", "--path", ROOT, "--script", "res://tests/" + script, "--", "--dir=" + saves, *extra],
                           env=env, capture_output=True, text=True, timeout=seconds, preexec_fn=no_room if limit else None)
    out = p.stdout + p.stderr
    ok = p.returncode == 0 and " passed, 0 failed" in out and "SCRIPT ERROR" not in out
    lines, shown = out.splitlines(), []
    for i, l in enumerate(lines):
        if "SCRIPT ERROR" in l:
            step = next((s for s in reversed(lines[:i]) if s.startswith("STEP ")), "")
            shown.append(" ".join([l, *lines[i + 1:i + 2], step]))       # the error, its place in the code, what was being done
        elif l.startswith("FAIL:") or " passed, " in l:
            shown.append(l)
    return ok, shown


def main():
    good = True
    # At any hour the date differs from the UTC date in one of the first two places, which the study clock must not mind
    for what, extra, limit, zone in (("saves, settings and the study clock, 12 hours behind UTC", [], False, "Etc/GMT+12"),
                                     ("saves, settings and the study clock, 14 hours ahead of UTC", [], False, "Etc/GMT-14"),
                                     ("a full disk", ["--full-disk"], True, "UTC")):
        if limit and os.name == "nt":
            print("skipped: %s (Windows has no file-size limit)" % what)
            continue
        ok, lines = run("save_file_test.gd", extra, limit, zone)
        good = good and ok
        print("\n".join(["%s: %s" % (what, "OK" if ok else "FAILED")] + ["  " + l for l in lines]))
    print("save file: %s" % ("OK" if good else "FAILED"))
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
