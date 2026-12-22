#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Synthesises the short UI sounds (original, CC0) into assets/sfx/*.ogg.
    python3 tools/make_sfx.py      (needs numpy, scipy, ffmpeg)"""
import os, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sfx")

def tone(f, dur, decay=6.0, partials=((1, 1), (2, .3), (3, .12), (4.2, .05))):
    t = np.arange(int(dur * SR)) / SR
    s = sum(a * np.sin(2 * np.pi * f * m * t) for m, a in partials)
    attack = np.clip(t / 0.004, 0, 1)
    return s * np.exp(-t * decay) * attack

def seq(notes, gap):
    total = int((gap * len(notes) + 1.2) * SR)
    out = np.zeros(total)
    for i, (f, dur, amp) in enumerate(notes):
        s = tone(f, dur) * amp
        a = int(i * gap * SR)
        out[a:a + len(s)] += s
    return out

def write(name, x):
    x = x / max(1e-6, np.max(np.abs(x))) * 0.8
    nz = np.nonzero(np.abs(x) > 1e-3)[0]
    x = x[:nz[-1] + 1] if len(nz) else x
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        wavfile.write(f.name, SR, (x * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f.name, "-c:a", "libvorbis", "-q:a", "5", os.path.join(OUT, name + ".ogg")], check=True)
        os.unlink(f.name)
    print("wrote", name)

N = lambda m: 440 * 2 ** ((m - 69) / 12)
os.makedirs(OUT, exist_ok=True)
# Correct: bright rising "ding-ding!" (major third + fifth), like collecting a coin
write("correct", seq([(N(84), .5, .8), (N(88), .5, .7), (N(91), .9, .9)], 0.075))
# Wrong: soft, friendly two-note "boop-boop" going down (never harsh)
write("wrong", seq([(N(67), .35, .7), (N(62), .5, .6)], 0.13))
# Level up: little fanfare arpeggio
write("levelup", seq([(N(72), .4, .6), (N(76), .4, .6), (N(79), .4, .6), (N(84), 1.2, .9), (N(88), 1.2, .5)], 0.09))
# Message: phone "ping-ping"
write("message", seq([(N(93), .3, .7), (N(98), .5, .7)], 0.11))
# Click: tiny tick for opening the phone
t = np.arange(int(0.05 * SR)) / SR
write("click", np.sin(2 * np.pi * 1800 * t) * np.exp(-t * 120))
# Birds: a 20 s loop of random little chirps (ambience)
rng = np.random.default_rng(4)
amb = np.zeros(20 * SR)
for _ in range(38):
    start = rng.uniform(0, 19.3)
    f0 = rng.uniform(2800, 4800)
    for k in range(rng.integers(1, 4)):
        d = rng.uniform(0.05, 0.12)
        tt = np.arange(int(d * SR)) / SR
        sweep = f0 * (1 + rng.uniform(-0.25, 0.35) * tt / d)
        ch = np.sin(2 * np.pi * np.cumsum(sweep) / SR) * np.sin(np.pi * tt / d) ** 2 * rng.uniform(.2, .6)
        a = int((start + k * (d + 0.04)) * SR)
        amb[a:a + len(ch)] += ch[:max(0, len(amb) - a)]
write("birds", amb * 0.5)
# Train horn: two-tone chord, like a Swedish commuter train
t = np.arange(int(1.4 * SR)) / SR
horn = np.zeros_like(t)
for f0 in (311.1, 392.0):
    for h, a in ((1, 1), (2, .5), (3, .3), (4, .15)):
        horn += a * np.sin(2 * np.pi * f0 * h * t)
env = np.clip(t / 0.05, 0, 1) * np.clip((1.4 - t) / 0.2, 0, 1)
write("horn", horn * env)
# Rain: 12 s of soft filtered noise with little droplet ticks (loops)
from scipy.signal import butter, lfilter
n = 12 * SR
b, a = butter(2, [400 / (SR / 2), 6000 / (SR / 2)], "band")
rain = lfilter(b, a, rng.standard_normal(n)) * 0.35
for _ in range(900):
    p = rng.integers(0, n - 400)
    tt = np.arange(300) / SR
    rain[p:p + 300] += np.sin(2 * np.pi * rng.uniform(2000, 5000) * tt) * np.exp(-tt * 300) * rng.uniform(.05, .2)
fade = int(0.5 * SR)
rain[:fade] = rain[:fade] * np.linspace(0, 1, fade) + rain[-fade:] * np.linspace(1, 0, fade)
write("rain", rain[:-fade])
with open(os.path.join(OUT, "CREDITS.txt"), "w") as f:
    f.write("All sounds synthesised by tools/make_sfx.py for LinguaRoam. Original, CC0 1.0.\n")


def flush():
    """A toilet flush (0.9.30): a valve click, a rush of water filling the cistern, then a gurgle as it drains."""
    from scipy.signal import butter, lfilter
    rng = np.random.default_rng(30)
    dur = 4.2
    t = np.arange(int(dur * SR)) / SR
    noise = rng.standard_normal(len(t))
    def band(lo, hi):
        b, a = butter(2, [lo / (SR / 2), hi / (SR / 2)], btype="band")
        return lfilter(b, a, noise)
    # The rush: fast attack, held for about 1.8 s, then it trails off
    rush_env = np.clip(t / 0.15, 0, 1) * np.where(t < 1.8, 1.0, np.exp(-(t - 1.8) * 1.5))
    rush = band(1200, 3500) * rush_env * 0.7
    # The gurgle: bubbling noise that starts as the water drains, with a falling tone under it
    gurgle_env = np.clip((t - 1.0) / 0.4, 0, 1) * np.exp(-np.clip(t - 3.0, 0, None) * 2.5)
    bubbles = band(300, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * t)) * gurgle_env * 0.6
    tone_f = 240.0 - 40.0 * np.clip(t - 1.2, 0, None)
    phase = 2 * np.pi * np.cumsum(tone_f) / SR
    tone_part = 0.18 * np.sin(phase) * (0.5 + 0.5 * np.sin(2 * np.pi * 14 * t)) * gurgle_env
    # The valve: a short click at the start
    click = band(2000, 6000) * np.exp(-t * 200) * 0.6
    return rush + bubbles + tone_part + click

write("flush", flush())
