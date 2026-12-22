#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the bird voices used by the game: three short sparrow tweets and one
gull call, written as 16-bit mono WAV files into assets/sfx/. They are made
from sine sweeps here, not recorded, so they are original and free to use.

Run once from the project folder:  python3 tools/make_tweets.py
Needs only the Python standard library.
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")


def chirp(length: float, f0: float, f1: float, amp: float, vib: float = 0.0) -> list:
    """One sweep from f0 to f1 Hz with a soft envelope; `vib` adds wobble."""
    n = int(RATE * length)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / max(1, n - 1)
        f = f0 + (f1 - f0) * t
        if vib:
            f *= 1.0 + vib * math.sin(2 * math.pi * 40 * (i / RATE))
        phase += 2 * math.pi * f / RATE
        env = min(1.0, t * 12.0) * (1.0 - t) ** 1.5
        out.append(amp * env * math.sin(phase))
    return out


def silence(length: float) -> list:
    return [0.0] * int(RATE * length)


def sparrow(rng: random.Random) -> list:
    """Two or three quick chirps, a little different each time."""
    samples: list = []
    base = rng.uniform(3000, 3800)
    for k in range(rng.choice([2, 3])):
        samples += chirp(rng.uniform(0.05, 0.08), base + k * 120, base + 1300 + rng.uniform(-200, 300), 0.5)
        samples += silence(rng.uniform(0.04, 0.08))
    return samples


def gull(rng: random.Random) -> list:
    """A rough, low call with some harmonics, about half a second long."""
    n = int(RATE * 0.55)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        f = 780 + 260 * math.sin(math.pi * min(1.0, t * 1.4)) + 40 * math.sin(2 * math.pi * 9 * t)
        phase += 2 * math.pi * f / RATE
        env = min(1.0, t * 20.0) * (1.0 - t) ** 0.7
        wave_v = math.sin(phase) + 0.35 * math.sin(2 * phase) + 0.15 * math.sin(3 * phase)
        out.append(0.45 * env * wave_v)
    return out


def write(name: str, samples: list) -> None:
    peak = max(1e-6, max(abs(s) for s in samples))
    scale = min(1.0, 0.9 / peak)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
        w.writeframes(frames)
    print("wrote", path, "%.2f s" % (len(samples) / RATE))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    rng = random.Random(7)
    for k in range(1, 4):
        write("tweet%d.wav" % k, sparrow(rng))
    write("gull.wav", gull(rng))
