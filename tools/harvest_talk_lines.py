#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes data/sv/talk_lines.txt: every fixed line the talk engine says in the test corpora (test_dialogue.py and
test_curveball.py), so build_voice_pack.py records them too. Lines with a learner's own words in «» are left out (they
are made on the spot), and so are lines with a question about one word. Run it again when the talk's wording changes."""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import test_dialogue as td

LINES: set = set()
_orig_say = td.Talk.say
_orig_init = td.Talk.__init__


def _record(sv: str) -> None:
    if sv and "«" not in sv and "“" not in sv:
        LINES.add(sv.strip())


def _init(self, eng, title, ctx, open_it=True):
    _orig_init(self, eng, title, ctx, open_it)
    if self.last is not None:
        _record(self.last["sv"])


def _say(self, text, **kw):
    r = _orig_say(self, text, **kw)
    _record(r["sv"])
    return r


td.Talk.__init__ = _init
td.Talk.say = _say
import io, contextlib
with contextlib.redirect_stdout(io.StringIO()):
    td.main()
import test_curveball as cb
_orig_play = cb.play


def _play(title, who, steps, **more):
    replies = _orig_play(title, who, steps, **more)
    for sv in replies:
        _record(sv)
    return replies


cb.play = _play
with contextlib.redirect_stdout(io.StringIO()):
    cb.main()
out = os.path.join(ROOT, "data", "sv", "talk_lines.txt")
with open(out, "w", encoding="utf-8") as f:
    f.write("\n".join(sorted(LINES)) + "\n")
print("wrote %d lines to %s" % (len(LINES), out))
