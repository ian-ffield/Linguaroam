#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Composes and synthesises LinguaRoam's background music, from scratch, in code.

    python3 tools/compose_music.py              # every track (about 20 minutes)
    python3 tools/compose_music.py torget_2     # one track only

Every track is an original composition, made here with synthesisers and drum machines, so it
has no third-party rights (released under CC0 together with the game). Nothing is sampled.

The style is progressive funk and jazz fusion in the spirit of 1980s and 90s Japanese
synth-fusion (fast electric piano, slap-style synth bass, horn stabs, busy drums), with a
Swedish flavour: Dorian with a raised fourth, polska in three, hambo in two, a fiddle-like
synth lead with a bowed-string formant (after the nyckelharpa), and drones.

What each track has:
  * modes: Ionian, Dorian, Phrygian, Lydian, Mixolydian, Aeolian, Locrian, harmonic and melodic
    minor, Lydian dominant and Phrygian dominant (SCALES). A section can change key or mode.
  * chords with colour: 6ths, add9s, 9ths and 13ths, altered and sharp-nine dominants (QUALITY).
  * melodies built from a motif that is varied bar by bar (inverted, reversed, sequenced), with
    chord tones on the strong beats.
  * solos: an improvised line over the changes, on a synth, a fiddle, a flute or an electric piano.
  * mixed metres: bars of 3, 3.5, 4, 5 and 7 beats, in one track.
  * sections in a song: intro, verse, bridge, solo, return, outro. A breakdown or a key change moves
    the music on.

Each song is a loop-free piece that plays once, then the next song in its district's playlist
(world.gd). Writes assets/music/<name>.ogg, stereo, about 70 to 100 seconds each.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "music")
TARGET_RMS_DB = -16.0      # the same loudness as the older tracks
PEAK_DB = -1.2
NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6,
        "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}

SCALES = {                       # intervals from the tonic
    "ionian": [0, 2, 4, 5, 7, 9, 11],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
    "dorian#4": [0, 2, 3, 6, 7, 9, 10],        # Swedish and Nordic folk: Dorian with a raised fourth
    "phrygian": [0, 1, 3, 5, 7, 8, 10],
    "phrygian_dom": [0, 1, 4, 5, 7, 8, 10],    # the Middle Eastern and flamenco colour
    "lydian": [0, 2, 4, 6, 7, 9, 11],
    "lydian_dom": [0, 2, 4, 6, 7, 9, 10],
    "mixo": [0, 2, 4, 5, 7, 9, 10],
    "aeolian": [0, 2, 3, 5, 7, 8, 10],
    "locrian": [0, 1, 3, 5, 6, 8, 10],
    "harm_minor": [0, 2, 3, 5, 7, 8, 11],
    "melodic_minor": [0, 2, 3, 5, 7, 9, 11],
}

# Chord qualities: the intervals from the root, in semitones (9 = 9th, 14 = 9th, 17 = 11th, 18 = #11, 21 = 13th)
QUALITY = {
    "": [0, 4, 7], "m": [0, 3, 7], "6": [0, 4, 7, 9], "m6": [0, 3, 7, 9], "6/9": [0, 4, 7, 9, 14],
    "add9": [0, 4, 7, 14], "madd9": [0, 3, 7, 14], "dim7": [0, 3, 6, 9], "mMaj7": [0, 3, 7, 11],
    "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "maj7#11": [0, 4, 7, 11, 18],
    "maj9": [0, 4, 7, 11, 14], "maj9#11": [0, 4, 7, 11, 14, 18], "maj13": [0, 4, 7, 11, 21],
    "m7": [0, 3, 7, 10], "m9": [0, 3, 7, 10, 14], "m11": [0, 3, 7, 10, 17], "m13": [0, 3, 7, 10, 14, 21],
    "m7b5": [0, 3, 6, 10], "m9b5": [0, 3, 6, 10, 14],
    "9": [0, 4, 7, 10, 14], "9#11": [0, 4, 7, 10, 14, 18], "9sus": [0, 5, 7, 10, 14], "7sus": [0, 5, 7, 10],
    "13": [0, 4, 7, 10, 14, 21], "7alt": [0, 4, 10, 15, 20], "7b9": [0, 4, 7, 10, 13],
    "7#9": [0, 4, 7, 10, 15], "7#11": [0, 4, 7, 10, 18], "7b13": [0, 4, 7, 10, 20],
}


def parse_chord(sym):
    """'Bbmaj7#11' -> ('Bb', 'maj7#11')."""
    if len(sym) > 1 and sym[1] in "#b":
        root, q = sym[:2], sym[2:]
    else:
        root, q = sym[:1], sym[1:]
    return root, QUALITY[q]


def midi(name, octave):
    return 12 * (octave + 1) + NOTE[name]


def mtof(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def pan_gains(p):
    a = (p + 1.0) * np.pi / 4.0
    return np.cos(a), np.sin(a)


# ------------------------------------------------------------------ the stereo mix
class Mix:
    """A stereo buffer. Sounds that run past the end wrap round to the start."""

    def __init__(self, seconds):
        self.n = int(round(seconds * SR))
        self.L = np.zeros(self.n)
        self.R = np.zeros(self.n)

    def add(self, sig, at, pan=0.0, gain=1.0):
        if len(sig) == 0:
            return
        gl, gr = pan_gains(pan)
        s = sig * gain
        i0 = int(round(at * SR)) % self.n
        pos = 0
        while pos < len(s):
            k = min(len(s) - pos, self.n - i0)
            self.L[i0:i0 + k] += s[pos:pos + k] * gl
            self.R[i0:i0 + k] += s[pos:pos + k] * gr
            pos += k
            i0 = 0


def reverb(x, seed, t60=2.4):
    """Convolution with a noise tail (a darker room)."""
    rng = np.random.default_rng(seed)
    n_ir = int(2.6 * SR)
    t = np.arange(n_ir) / SR
    ir = rng.standard_normal(n_ir) * np.exp(-t * np.log(1000.0) / t60)
    ir[:int(0.018 * SR)] = 0.0
    b, a = butter(1, 3500 / (SR / 2), "low")
    ir = lfilter(b, a, ir)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-12
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, len(x)), len(x))


# ------------------------------------------------------------------ building blocks
def t_of(n):
    return np.arange(n) / SR


def shape(n, dur, attack=0.005, tau=1.0, rel=0.06):
    """Attack, then an exponential decay, then a short release after the note ends."""
    t = t_of(n)
    a = np.minimum(1.0, t / attack) if attack > 0 else np.ones(n)
    d = np.exp(-t / tau) if tau else np.ones(n)
    r = np.clip((dur + rel - t) / rel, 0.0, 1.0)
    return a * d * r


def bandpass(x, lo, hi):
    b, a = butter(2, [lo / (SR / 2), hi / (SR / 2)], "band")
    return lfilter(b, a, x)


def highpass(x, f):
    b, a = butter(2, f / (SR / 2), "high")
    return lfilter(b, a, x)


def lowpass(x, f):
    b, a = butter(2, f / (SR / 2), "low")
    return lfilter(b, a, x)


# The synth voices. Each returns a mono signal for one note (the note's length plus its release).
def ep(m, dur, vel=1.0):
    """Electric piano: two operators (FM), a bright tine at the start, and a gentle tremolo."""
    n = int((dur + 0.8) * SR)
    t = t_of(n)
    f = mtof(m)
    idx = 1.5 * np.exp(-t * 4.0) + 0.3
    car = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * t))
    tine = 0.2 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 10)
    trem = 1 + 0.08 * np.sin(2 * np.pi * 4.2 * t)
    return (car + tine) * trem * shape(n, dur, 0.003, 1.4, 0.15) * 0.2 * vel


def clav(m, dur, vel=1.0):
    """Clavinet: odd harmonics that die away fast, for funk chops."""
    n = int((dur + 0.1) * SR)
    t = t_of(n)
    f = mtof(m)
    s = sum(np.sin(2 * np.pi * k * f * t) / k for k in (1, 3, 5, 7))
    return s * shape(n, dur, 0.001, 0.13, 0.02) * 0.3 * vel


def bass(m, dur, vel=1.0):
    """Synth bass: a sawtooth whose top harmonics fade fast (a filter sweeping shut), plus a sub."""
    n = int((dur + 0.4) * SR)
    t = t_of(n)
    ph = 2 * np.pi * mtof(m) * t
    s = sum(np.sin(k * ph) / k * np.exp(-(k - 1) * t * 2.4) for k in range(1, 13))
    return (s * 0.8 + 0.6 * np.sin(ph)) * shape(n, dur, 0.004, 0.5, 0.05) * 0.4 * vel


def brass(m, dur, vel=1.0):
    """A synth horn: two detuned saws whose brightness falls away after the attack."""
    n = int((dur + 0.3) * SR)
    t = t_of(n)
    f = mtof(m)
    s = np.zeros(n)
    for det in (0.997, 1.003):
        ph = 2 * np.pi * f * det * t
        bright = 0.25 + 0.75 * np.exp(-t * 5.0)
        for k in range(1, 11):
            s += (bright ** (k - 1)) / k * np.sin(k * ph)
    return s * shape(n, dur, 0.03, 2.5, 0.07) * 0.1 * vel


def lead(m, dur, vel=1.0, vib=0.006):
    """A fiddle-like synth: sawtooth harmonics shaped by a bowed-string formant (the nyckelharpa's voice)."""
    n = int((dur + 0.3) * SR)
    t = t_of(n)
    f = mtof(m)
    fv = f * (1 + vib * np.sin(2 * np.pi * 5.3 * t) * np.clip((t - 0.18) / 0.4, 0, 1))
    ph = 2 * np.pi * np.cumsum(fv) / SR
    s = np.zeros(n)
    for k in range(1, 15):
        fk = k * f
        if fk > 0.45 * SR:
            break
        form = 0.3 + np.exp(-((fk - 1800) / 900) ** 2) + 0.4 * np.exp(-((fk - 600) / 400) ** 2)
        s += form / k * np.sin(k * ph)
    return s * shape(n, dur, 0.05, 2.2, 0.09) * 0.11 * vel


def synth_lead(m, dur, vel=1.0):
    """A bright synth lead: two detuned saws with the odd harmonics raised (a square-ish edge)."""
    n = int((dur + 0.2) * SR)
    t = t_of(n)
    f = mtof(m)
    s = np.zeros(n)
    for det in (0.996, 1.004):
        ph = 2 * np.pi * f * det * t
        for k in range(1, 9):
            s += (1.6 if k % 2 else 0.7) / k * np.sin(k * ph)
    return s * shape(n, dur, 0.012, 1.6, 0.06) * 0.07 * vel


def flute(m, dur, vel=1.0):
    """A soft FM flute with a slow vibrato and a breathy top."""
    n = int((dur + 0.3) * SR)
    t = t_of(n)
    f = mtof(m)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.2) / 0.5, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    s = np.sin(ph + 0.35 * np.sin(ph)) + 0.05 * np.sin(2 * ph)
    return s * shape(n, dur, 0.12, 3.0, 0.15) * 0.16 * vel


def pad(ms, dur, vel=1.0):
    """A slow pad: three detuned saws per note, darkened, with a long swell."""
    n = int((dur + 0.8) * SR)
    t = t_of(n)
    s = np.zeros(n)
    for m in ms:
        f = mtof(m)
        for det in (0.996, 1.0, 1.004):
            for k in range(1, 7):
                s += np.sin(2 * np.pi * k * f * det * t) / k ** 1.4
    s /= max(1, len(ms)) * 3
    return s * shape(n, dur, 0.4, 3.0, 0.5) * 0.4 * vel


def drone(m, dur, vel=1.0):
    """A sustained open drone (the hardanger and nyckelharpa sympathetic strings)."""
    n = int((dur + 1.0) * SR)
    t = t_of(n)
    f = mtof(m)
    s = sum(np.sin(2 * np.pi * k * f * t) / k for k in range(1, 9))
    return s * shape(n, dur, 1.2, 1e6, 1.2) * 0.12 * vel


def marimba(m, dur, vel=1.0):
    n = int((dur + 0.5) * SR)
    t = t_of(n)
    f = mtof(m)
    s = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * 4 * f * t) * np.exp(-t * 20)
    return s * np.exp(-t * 5) * 0.3 * vel


def bell(m, dur, vel=1.0):
    n = int((dur + 0.5) * SR)
    t = t_of(n)
    f = mtof(m)
    s = np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 6)
    return s * np.exp(-t * 2.5) * 0.16 * vel


# Drums (drum machine style)
RNG = np.random.default_rng(1)


def kick(vel=1.0):
    n = int(0.45 * SR)
    t = t_of(n)
    f = 42 + 95 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    click = RNG.standard_normal(n) * np.exp(-t * 300) * 0.25
    return (np.sin(ph) * np.exp(-t * 9) + click) * 0.85 * vel


def snare(vel=1.0):
    n = int(0.3 * SR)
    t = t_of(n)
    noise = bandpass(RNG.standard_normal(n), 1800, 5200) * np.exp(-t * 26)
    tone = np.sin(2 * np.pi * 185 * t) * np.exp(-t * 30) * 0.5
    return (0.8 * noise + 0.35 * tone) * vel


def hat(vel=1.0, open_=False):
    n = int((0.32 if open_ else 0.06) * SR)
    t = t_of(n)
    noise = highpass(RNG.standard_normal(n), 6500) * np.exp(-t * (9 if open_ else 85))
    return noise * 0.3 * vel


def ride(vel=1.0):
    n = int(0.8 * SR)
    t = t_of(n)
    s = sum(np.sin(2 * np.pi * f * t) for f in (3050, 4130, 5610, 7230))
    return highpass(s * np.exp(-t * 4.5), 2500) * 0.05 * vel


def shaker(vel=1.0):
    n = int(0.07 * SR)
    t = t_of(n)
    return highpass(RNG.standard_normal(n), 5000) * np.exp(-t * 60) * 0.22 * vel


def rim(vel=1.0):
    n = int(0.06 * SR)
    t = t_of(n)
    return (np.sin(2 * np.pi * 900 * t) * np.exp(-t * 90) + RNG.standard_normal(n) * np.exp(-t * 200) * 0.2) * 0.3 * vel


# ------------------------------------------------------------------ patterns (in beats)
# Bass: (beat, semitones above the chord root in the bass octave, length in beats)
BASS = {
    "funk": [
        [(0, 0, .5), (.75, 12, .25), (1.5, 0, .5), (2, 7, .5), (2.5, 0, .25), (3.25, 10, .25)],
        [(0, 0, .5), (.5, 0, .25), (1, 12, .25), (1.75, 0, .5), (2.5, 7, .25), (3, 12, .25), (3.5, 10, .25)],
        [(0, 0, .25), (.75, 0, .25), (1.25, 7, .25), (2, 0, .5), (2.75, 12, .25), (3.5, 0, .25)],
    ],
    "drive": [[(i * .5, 0 if i % 4 < 2 else (12 if i % 4 == 2 else 7), .4) for i in range(8)]],
    "hambo": [[(0, 0, .6), (1.5, 7, .4), (2, 0, .6), (3.5, 7, .4)]],
    "polska": [[(0, 0, .7), (1, 7, .4), (2, 7, .4)], [(0, 0, .7), (1.5, 12, .3), (2, 7, .5)]],
    "laid": [[(0, 0, 1.5), (2, 7, 1.0)], [(0, 0, 1.0), (1.5, 0, .5), (2.5, 7, 1.0)]],
    "walk": [[(0, 0, .9), (1, 5, .9), (2, 7, .9), (3, 10, .9)], [(0, 0, .9), (1, 3, .9), (2, 7, .9), (2.5, 6, .4), (3, 5, .9)]],
    "root8": [[(i * .5, 0, .35) for i in range(8)]],
    "sub": [[(0, 0, 3.8)]],
}

# Keys and comping: the beats where the chords are struck
COMP = {
    "funk": [0.5, 1.5, 2.75, 3.25],
    "laid": [0.0, 2.5],
    "hambo": [1.0, 3.0],
    "polska": [0.0, 1.5],
    "stab": [0.0, 0.75, 2.0, 2.75],
    "pad": [],
}

CLAV_16 = [0.5, 0.75, 1.75, 2.25, 2.5, 3.5]           # the off-beat chops of a clavinet

# Melody rhythms: (beat within the bar, length in beats)
RHYTHMS4 = [
    [(0, 1.5), (2, 1.0), (3.25, 0.75)],
    [(0, .5), (.5, .5), (1, 1), (2, .5), (2.5, .5), (3, .5), (3.5, .5)],
    [(0, 1), (1.5, .5), (2, 1), (3.5, .5)],
    [(.5, .5), (1, 1), (2.5, 1), (3.5, .5)],
]
RHYTHMS3 = [
    [(0, 1.0), (1.5, .5), (2, 1.0)],
    [(0, .5), (.5, .5), (1, 1), (2, 1)],
]


def drum_events(kit, beats, rng, swing):
    """(beat, sound, velocity) for one bar of a drum kit. Any bar length works."""
    ev = []
    if kit == "funk":
        for b in ([0, 2.5] if beats >= 4 else [0]):
            ev.append((b, "k", 0.95))
        if beats >= 4 and rng.random() < 0.5:
            ev.append((3.75, "k", 0.6))
        for b in ([1, 3] if beats >= 4 else [1]):
            ev.append((b, "s", 1.0))
        for b in (0.75, 2.25):
            if b < beats and rng.random() < 0.7:
                ev.append((b, "g", 0.35))
        for i in range(int(beats * 4)):
            acc = 0.9 if i % 4 == 0 else (0.6 if i % 2 == 0 else 0.4)
            ev.append((i * 0.25 + (swing * 0.25 if i % 2 else 0.0), "h", acc))
    elif kit == "driving":
        for b in range(int(beats)):
            ev.append((b, "k", 0.95))
        for b in ([1, 3] if beats >= 4 else [1]):
            ev.append((b, "s", 1.0))
        for i in range(int(beats * 4)):
            ev.append((i * 0.25, "h", 0.8 if i % 2 == 0 else 0.45))
    elif kit == "hambo":
        for b in ([0, 2] if beats >= 4 else [0]):
            ev.append((b, "k", 0.9))
        for b in ([1, 3] if beats >= 4 else [1]):
            ev.append((b, "s", 0.8))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "h", 0.6 if i % 2 == 0 else 0.4))
    elif kit == "polska":
        ev.append((0, "k", 0.9))
        ev.append((1, "s", 0.6))
        ev.append((2, "s", 0.85))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "h", 0.5 if i % 2 == 0 else 0.35))
    elif kit == "half":
        ev.append((0, "k", 0.8))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "a", 0.5 if i % 2 == 0 else 0.3))
        ev.append((beats - 1, "r", 0.7))
    elif kit == "lazy":
        ev.append((0, "k", 0.9))
        ev.append((2.5 if beats >= 4 else 1.5, "k", 0.7))
        ev.append((2, "s", 0.9) if beats >= 4 else (1, "s", 0.9))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "a", 0.45 if i % 2 == 0 else 0.3))
    elif kit == "ballad":
        ev.append((0, "k", 0.6))
        if beats >= 4:
            ev.append((2.5, "k", 0.5))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "a", 0.6 if i % 2 == 0 else 0.35))
        for b in ([1, 3] if beats >= 4 else [1]):
            ev.append((b, "r", 0.5))
    elif kit == "bossa":
        for o in (0, 1.5, 2.5):
            if o < beats:
                ev.append((o, "k", 0.85 if o == 0 else 0.55))
        for o in (0, 0.75, 1.5, 2.25, 3.0, 3.5):
            if o < beats:
                ev.append((o, "r", 0.7 if o in (0, 1.5, 3.0) else 0.45))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "a", 0.5 if i % 2 == 0 else 0.35))
    elif kit == "jazz":
        ev.append((0, "k", 0.45))
        for i in range(int(beats)):
            ev.append((i, "d", 0.7 if i % 2 == 0 else 0.5))
        for o in (1, 3):
            if o < beats:
                ev.append((o, "g", 0.45))
        for o in (1.5, 3.5):
            if o < beats:
                ev.append((o, "k", 0.35))
    elif kit == "odd":
        # Bars of 5 or 7 beats: the kick splits the bar, the snare falls near its end
        mid = float(int(beats / 2.0 * 2.0)) / 2.0
        ev.append((0.0, "k", 0.95))
        ev.append((mid, "k", 0.7))
        ev.append((beats - 1.0, "s", 0.9))
        for i in range(int(beats * 2)):
            ev.append((i * 0.5, "h", 0.6 if i % 2 == 0 else 0.4))
    elif kit == "lazy_odd":
        ev.append((0.0, "k", 0.8))
        ev.append((beats - 1.5, "s", 0.7))
    return ev


DRUM_SOUNDS = {"k": kick, "s": snare, "g": lambda v=1.0: snare(0.3 * v), "h": hat,
               "a": shaker, "r": rim, "d": ride}
DRUM_GAIN = {"k": 0.9, "s": 0.5, "g": 0.6, "h": 0.8, "a": 0.9, "r": 0.8, "d": 0.7}
DRUM_PAN = {"k": 0.0, "s": 0.05, "g": -0.1, "h": 0.35, "a": -0.3, "r": -0.2, "d": 0.25}


# ------------------------------------------------------------------ melody helpers
def nearest(pool, m):
    """The index in `pool` (sorted MIDI notes) of the note nearest to MIDI note m."""
    return int(np.argmin([abs(p - m) for p in pool]))


def snap(pool, i, ct, span=3):
    """The nearest chord tone to index i (within span steps), or i if there is none."""
    if pool[i] % 12 in ct:
        return i
    for d in range(1, span + 1):
        for j in (i - d, i + d):
            if 0 <= j < len(pool) and pool[j] % 12 in ct:
                return j
    return i


def pick_chord_tone(pool, i, ct, rng, span=4):
    """A random chord tone within span steps of index i (a strong beat's note in a solo)."""
    cands = [j for j in range(max(0, i - span), min(len(pool), i + span + 1)) if pool[j] % 12 in ct]
    return int(rng.choice(cands)) if cands else i


def make_motif(rng):
    """A short tune, as (scale steps, beats) that add up to a 4-beat bar."""
    notes = []
    total = 0.0
    while total < 4.0 and len(notes) < 6:
        step = int(rng.choice([-3, -2, -1, -1, 1, 1, 2, 3, 0]))
        dur = float(rng.choice([0.5, 0.5, 1.0, 1.5, 1.0]))
        if total + dur > 4.0:
            dur = 4.0 - total
        notes.append((step, dur))
        total += dur
    return notes


def vary(motif, rng):
    """The motif as it comes back in a bar: as it is, inverted, reversed, or sequenced up."""
    steps = [s for s, _ in motif]
    durs = [d for _, d in motif]
    kind = int(rng.integers(0, 4))
    if kind == 1:
        steps = [-s for s in steps]
    elif kind == 2:
        steps = steps[::-1]
        durs = durs[::-1]
    elif kind == 3:
        steps[0] += 2
    return list(zip(steps, durs))


VOICE = {"nyckel": lead, "synth": synth_lead, "flute": flute, "ep": ep, "brass": brass}


# ------------------------------------------------------------------ the arrangement engine
class Track:
    def __init__(self, cfg):
        self.cfg = cfg
        self.beat = 60.0 / cfg["bpm"]
        self.sections = []
        cur = 0.0
        for idx, (name, chords, default_beats, flags) in enumerate(cfg["sections"]):
            bars = []
            start = cur
            for tok in chords.split():
                sym, _, bb = tok.partition(":")
                beats = float(bb) if bb else float(default_beats)
                root, iv = parse_chord(sym)
                bars.append({"sym": sym, "root": NOTE[root], "iv": iv, "beats": beats, "start": cur})
                cur += beats
            self.sections.append({"name": name, "bars": bars, "flags": flags, "start": start,
                                  "index": idx, "end": cur})
        self.total_beats = cur
        self.mix = Mix(self.total_beats * self.beat)

    def pcs(self, f):
        """The pitch classes of the section's scale (a section may change key or mode)."""
        key = NOTE[f.get("key", self.cfg["key"])]
        return [(key + s) % 12 for s in SCALES[f.get("scale", self.cfg["scale"])]]

    def pool(self, f, lo, hi):
        pcs = self.pcs(f)
        return [m for m in range(lo, hi + 1) if m % 12 in pcs]

    def at(self, beat_pos):
        return beat_pos * self.beat

    def voicing(self, bar, octave=4, top=None):
        base = 12 * (octave + 1) + bar["root"]
        notes = [base + x for x in bar["iv"]]
        if top is not None:
            notes = [m for m in notes if m <= top]
        return notes

    def render(self):
        mx = self.mix
        for sec in self.sections:
            f = sec["flags"]
            rng = np.random.default_rng(f.get("seed", 1) * 1000 + sec["index"])
            for bi, bar in enumerate(sec["bars"]):
                self.bar(bar, f, rng, bi, sec)
            if f.get("solo"):
                self.solo(sec, f)
            elif f.get("lead"):
                self.lead_line(sec, f)
            if f.get("drone"):
                root = sec["bars"][0]["root"]
                for m in (36 + root, 43 + root):
                    mx.add(drone(m, (sec["end"] - sec["start"]) * self.beat), self.at(sec["start"]), 0.0, 0.5)
        return mx

    def bar(self, bar, f, rng, bi, sec):
        mx = self.mix
        beats = bar["beats"]
        b0 = bar["start"]
        swing = f.get("swing", 0.12)
        # Drums
        kit = f.get("kit", "none")
        if kit != "none":
            for off, snd, vel in drum_events(kit, beats, rng, swing):
                mx.add(DRUM_SOUNDS[snd](vel), self.at(b0 + off), DRUM_PAN[snd], DRUM_GAIN[snd])
            if kit in ("funk", "driving") and beats >= 4 and rng.random() < 0.5:
                mx.add(hat(0.5, open_=True), self.at(b0 + 3.5), 0.35, 0.5)
        # Bass: the riffs for 3 and 4 beat bars, and a simple two-note riff for any other length
        root_m = 36 + bar["root"]
        if beats in (3.0, 4.0):
            bass_kind = f.get("bass", "root8")
            patterns = BASS.get(bass_kind, BASS["root8"])
            if beats < 4 and bass_kind == "funk":
                patterns = [[(o, s, d) for (o, s, d) in p if o < beats] for p in BASS["polska"]]
            elif beats < 4:
                patterns = BASS["polska"]
            pat = patterns[int(rng.integers(len(patterns)))]
        else:
            pat = [(0, 0, .6), (beats * 0.5, 7, .5), (beats - 1.0, 10, .5)]
        for off, semis, dur in pat:
            if off < beats:
                mx.add(bass(root_m + semis, dur * self.beat, 0.9), self.at(b0 + off), 0.0, 0.8)
        # Keys: electric piano comping, or the clavinet's chops, or a pad
        comp = f.get("comp", "pad")
        if comp != "pad" and f.get("keys", True):
            vox = self.voicing(bar, 4, top=72)
            for off in COMP.get(comp, []):
                if off < beats:
                    for m in vox:
                        mx.add(ep(m, 1.2 * self.beat, 0.6), self.at(b0 + off), -0.25, 0.7 / len(vox) ** 0.5)
        if f.get("clav"):
            vox = self.voicing(bar, 4, top=79)
            pair = [vox[1] if len(vox) > 1 else vox[0], vox[3] if len(vox) > 3 else vox[-1]]
            for off in CLAV_16:
                if off < beats:
                    for m in pair:
                        mx.add(clav(m, 0.25 * self.beat, 0.8), self.at(b0 + off), 0.35, 0.45)
        if f.get("pad", False):
            vox = self.voicing(bar, 3, top=67)
            mx.add(pad(vox, beats * self.beat, 1.0), self.at(b0), -0.45, 0.8)
        # Horns: short stabs on the chord tones
        if f.get("horns"):
            vox = self.voicing(bar, 4, top=76)
            stabs = [0.0, 1.5, 2.5] if (bi % 2 == 0) else [0.5, 2.0, 3.0]
            for off in stabs:
                if off < beats:
                    for m in vox[1:4]:
                        mx.add(brass(m, 0.4 * self.beat, 0.8), self.at(b0 + off), 0.4, 0.55)
        # Percussion colour: marimba arpeggios or bell chirps
        if f.get("perc") == "marimba":
            vox = self.voicing(bar, 5, top=84)
            for i in range(int(beats * 2)):
                m = vox[int(rng.integers(len(vox)))]
                mx.add(marimba(m, 0.4 * self.beat, 0.7), self.at(b0 + i * 0.5), 0.5 if i % 2 else -0.5, 0.5)
        elif f.get("perc") == "bells":
            if rng.random() < 0.6:
                vox = self.voicing(bar, 5, top=84)
                mx.add(bell(vox[int(rng.integers(len(vox)))], 0.8 * self.beat, 0.8),
                       self.at(b0 + float(rng.integers(0, 4)) * 0.5), float(rng.uniform(-0.8, 0.8)), 0.5)
        elif f.get("perc") == "birds":
            if rng.random() < 0.3:
                mx.add(bell(84 + int(rng.integers(0, 5)), 0.3, 0.6), self.at(b0 + float(rng.uniform(0, beats))),
                       float(rng.uniform(-0.9, 0.9)), 0.35)

    def lead_line(self, sec, f):
        """A melody: one motif, varied bar by bar, with the chord tones on the strong beats.
        A section with the same seed repeats its tune, so verses come back as a theme."""
        mx = self.mix
        style = f.get("lead_voice", "nyckel")
        voice = VOICE.get(style, lead)
        lo, hi = {"synth": (60, 84), "ep": (58, 79)}.get(style, (62, 81))
        pool = self.pool(f, lo, hi)
        rng = np.random.default_rng(f.get("seed", 1) * 77 + 5)
        motif = make_motif(rng)
        i = nearest(pool, 74)
        for bar in sec["bars"]:
            beats = bar["beats"]
            k = beats / 4.0
            ct = {(bar["root"] + x) % 12 for x in bar["iv"]}
            notes = []
            t = 0.0
            for st, du in vary(motif, rng):
                i = min(len(pool) - 1, max(0, i + st))
                notes.append([t, du * k, i])
                t += du * k
            if notes:
                notes[0][2] = snap(pool, notes[0][2], ct) if rng.random() < 0.5 else notes[0][2]
                notes[-1][2] = snap(pool, notes[-1][2], ct)
                i = notes[-1][2]
            for off, dur, idx in notes:
                if off >= beats:
                    continue
                sig = voice(pool[idx], dur * self.beat, 1.0)
                mx.add(sig, self.at(bar["start"] + off), 0.0, 0.9)
                # A harmony a diatonic third above or below (or a sixth above), on the other side of the
                # stereo field, so the tune is sung in parallel with itself
                step = int(rng.choice([2, 2, -2, 5]))
                hidx = min(len(pool) - 1, max(0, idx + step))
                mx.add(voice(pool[hidx], dur * self.beat, 0.7), self.at(bar["start"] + off), -0.35, 0.42)
                # A dotted echo, bouncing from side to side
                echo = 0.75 * self.beat
                mx.add(sig, self.at(bar["start"] + off) + echo, 0.45, 0.32)
                mx.add(sig, self.at(bar["start"] + off) + 2 * echo, -0.45, 0.14)

    def solo(self, sec, f):
        """An improvised solo over the changes: eighth and quarter notes, rests, and chord tones on the
        strong beats, with the scale in between. It starts where the last bar ended, so it flows."""
        mx = self.mix
        style = f.get("solo_voice", "synth")
        voice = VOICE.get(style, synth_lead)
        lo, hi = {"synth": (64, 88), "ep": (60, 84), "brass": (60, 81)}.get(style, (64, 84))
        pool = self.pool(f, lo, hi)
        rng = np.random.default_rng(f.get("seed", 1) * 91 + 7)
        i = nearest(pool, 76)
        for bar in sec["bars"]:
            beats = bar["beats"]
            ct = {(bar["root"] + x) % 12 for x in bar["iv"]}
            off = 0.0
            while off < beats - 1e-6:
                dur = min(float(rng.choice([0.5, 0.5, 1.0])), beats - off)
                if rng.random() < 0.15:
                    off += dur                       # a rest
                    continue
                strong = off == 0.0 or abs(off % 2.0) < 1e-6
                if strong:
                    i = pick_chord_tone(pool, i, ct, rng)
                else:
                    i = min(len(pool) - 1, max(0, i + int(rng.choice([-2, -1, -1, 1, 1, 2]))))
                mx.add(voice(pool[i], dur * self.beat, 0.9), self.at(bar["start"] + off), 0.1, 0.75)
                if strong and dur >= 1.0:
                    # On the strong beats a third below, so the solo has a second line under it
                    below = min(len(pool) - 1, max(0, i - 2))
                    mx.add(voice(pool[below], dur * self.beat, 0.6), self.at(bar["start"] + off), -0.3, 0.4)
                off += dur

    def finish(self, seed):
        mx = self.mix
        wet_l = reverb(mx.L, seed * 2 + 1)
        wet_r = reverb(mx.R, seed * 2 + 2)
        L = mx.L + 0.16 * wet_l
        R = mx.R + 0.16 * wet_r
        # Gentle warmth on the mix bus (a little tape-like saturation)
        L = np.tanh(L * 1.15) / 1.15
        R = np.tanh(R * 1.15) / 1.15
        rms = np.sqrt((np.mean(L ** 2) + np.mean(R ** 2)) / 2)
        peak = max(np.max(np.abs(L)), np.max(np.abs(R)), 1e-9)
        gain = min(10 ** (TARGET_RMS_DB / 20) / max(rms, 1e-9), 10 ** (PEAK_DB / 20) / peak)
        return np.stack([L * gain, R * gain], axis=1), gain


def render(name, cfg, seed):
    tr = Track(cfg)
    tr.render()
    data, gain = tr.finish(seed)
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(data, -1, 1) * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        wavfile.write(f.name, SR, pcm)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f.name, "-c:a", "libvorbis", "-q:a", "2",
                        os.path.join(OUT, name + ".ogg")], check=True)
        os.unlink(f.name)
    print("wrote %-12s %5.1fs  %d sections  %d bars" % (name, len(data) / SR, len(tr.sections),
                                                        sum(len(s["bars"]) for s in tr.sections)))
    return data


# ------------------------------------------------------------------ the songs
# Each district has its playlist: <district>, <district>_2, <district>_3 (world.gd plays them in turn).
# "stad" (the city) plays wherever no district has music of its own.
TRACKS = {
    # ---- Torget, the market: funk in Dorian #4, a spice-market song, a song in Lydian dominant
    "torget": dict(bpm=118, key="D", scale="dorian#4", sections=[
        ("intro", "Dm9 G13 Cmaj7#11 A7sus", 4, dict(kit="half", bass="root8", comp="laid", pad=True, drone=True, perc="bells", seed=1)),
        ("A", "Dm9 G13 Cmaj7#11 A7alt Dm9 G13 Bbmaj7 A7sus", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, lead=True, seed=11)),
        ("B", "Bbmaj7#11 Am7 Gm11 C13 Fmaj7#11 Em7b5 Dm9 A7alt", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, horns=True, lead=True, lead_voice="nyckel", seed=21, swing=0.18)),
        ("solo", "Dm9 G13 Cmaj7#11 A7alt Dm9 G13 Bbmaj7 A7sus", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, solo=True, solo_voice="synth", seed=31)),
        ("A2", "Dm9 G13 Cmaj7#11 A7alt Dm9 G13 Bbmaj7 A7sus", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, horns=True, lead=True, seed=11, perc="bells")),
        ("outro", "Dm9 G13 Cmaj7#11 A7sus", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=1)),
    ]),
    "torget_2": dict(bpm=112, key="D", scale="phrygian_dom", sections=[
        ("intro", "Dm7 Eb6 Dm7 Eb6", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, seed=41)),
        ("A", "Dm7 Ebmaj7#11 Dm7 Ebmaj7#11 Am7 Bb6 Gm7 A7alt", 4, dict(kit="driving", bass="funk", comp="funk", clav=True, lead=True, lead_voice="brass", seed=42)),
        ("B", "Cmaj9 Bb6 Am9 A7b9 Dm7 Eb6 Fmaj9 A7alt", 4, dict(kit="driving", bass="funk", comp="funk", horns=True, lead=True, lead_voice="synth", seed=43)),
        ("solo", "Dm7 Ebmaj7#11 Dm7 Ebmaj7#11 Am7 Bb6 Gm7 A7alt", 4, dict(kit="driving", bass="funk", comp="funk", clav=True, solo=True, solo_voice="ep", seed=44)),
        ("breakdown", "Dm7 Eb6 Am7 A7sus", 4, dict(kit="half", bass="sub", comp="pad", pad=True, lead=True, lead_voice="flute", seed=45)),
        ("A2", "Dm7 Ebmaj7#11 Dm7 Ebmaj7#11 Am7 Bb6 Gm7 A7alt", 4, dict(kit="driving", bass="funk", comp="funk", clav=True, horns=True, lead=True, lead_voice="brass", seed=42)),
        ("outro", "Dm7 Eb6 Dm7 A7sus", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=41)),
    ]),
    "torget_3": dict(bpm=124, key="D", scale="lydian_dom", sections=[
        ("intro", "D7#11 Cmaj7#11 Bm9 E7sus", 4, dict(kit="lazy", bass="laid", comp="laid", pad=True, drone=True, seed=51)),
        ("A", "Dmaj7#11:4 Cmaj7#11:3 Bm7:5 E7sus:4 Dmaj7#11:4 Am7:4 G7#11:4 A7sus:4", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, lead=True, lead_voice="nyckel", seed=52)),
        ("B", "Gmaj9:4 Bm7:5 Em9:4 A7#9:3.5 Dmaj7#11:4 Fmaj7#11:4 E7alt:4", 4, dict(kit="odd", bass="walk", comp="funk", horns=True, lead=True, lead_voice="synth", seed=53)),
        ("solo", "Dmaj7#11:4 Cmaj7#11:4 Bm9:4 E7sus:4 Dmaj7#11:4 Am7:4 G7#11:4 A7sus:4", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, solo=True, solo_voice="brass", seed=54)),
        ("A2", "Dmaj7#11:4 Cmaj7#11:3 Bm7:5 E7sus:4 Dmaj7#11:4 Am7:4 G7#11:4 A7sus:4", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, horns=True, lead=True, lead_voice="nyckel", seed=52)),
        ("outro", "Dmaj7#11 Cmaj7#11 Bm9 E7sus", 4, dict(kit="lazy", bass="laid", comp="laid", pad=True, seed=51)),
    ]),

    # ---- Stationen, the commuter train: driving 16ths in E. A minor song, a song in 5/4, and a key change
    "stationen": dict(bpm=112, key="E", scale="aeolian", sections=[
        ("intro", "Em9 Cmaj7 Am9 B7alt", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, seed=61)),
        ("A", "Em9 Cmaj7 Am9 B7alt Em9 Cmaj7 Dm9 B7sus", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, lead=True, lead_voice="synth", seed=62)),
        ("B", "Gmaj7#11 Dm9 Em9 B7alt Cmaj7#11 Bm11 Am9 B7alt", 4, dict(kit="driving", bass="funk", comp="funk", clav=True, horns=True, lead=True, lead_voice="synth", seed=63)),
        ("solo", "Em9 Cmaj7 Am9 B7alt Em9 Cmaj7 Dm9 B7sus", 4, dict(kit="driving", bass="drive", comp="stab", horns=True, solo=True, solo_voice="synth", seed=64)),
        ("breakdown", "Em9 Em9 Am9 B7alt", 4, dict(kit="half", bass="sub", comp="pad", pad=True, lead=True, lead_voice="flute", seed=65)),
        ("A2", "Em9 Cmaj7 Am9 B7alt Em9 Cmaj7 Dm9 B7sus", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, horns=True, lead=True, lead_voice="synth", seed=62)),
        ("outro", "Em9 Cmaj7 Am9 B7alt", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=61)),
    ]),
    "stationen_2": dict(bpm=104, key="E", scale="harm_minor", sections=[
        ("intro", "Em9:5 Cmaj7:5 Am9:5 B7b9:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, seed=71)),
        ("A", "Em9:5 Cmaj7:5 Am9:5 B7b9:5 Em9:5 Fmaj7#11:5 Dm9:5 B7b9:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, lead=True, lead_voice="nyckel", seed=72)),
        ("B", "Cmaj7#11:4 B7b9:4 Em9:4 Am9:4 Cmaj7#11:3 Bm11:3", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, lead=True, lead_voice="synth", seed=73)),
        ("solo", "Em9:5 Cmaj7:5 Am9:5 B7b9:5 Em9:5 Fmaj7#11:5 Dm9:5 B7b9:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, solo=True, solo_voice="ep", seed=74)),
        ("A2", "Em9:5 Cmaj7:5 Am9:5 B7b9:5 Em9:5 Fmaj7#11:5 Dm9:5 B7b9:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, horns=True, lead=True, lead_voice="nyckel", seed=72)),
        ("outro", "Em9:5 Cmaj7:5 Am9:5 B7b9:5", 5, dict(kit="half", bass="root8", comp="laid", pad=True, seed=71)),
    ]),
    "stationen_3": dict(bpm=116, key="E", scale="melodic_minor", sections=[
        ("intro", "Em9 Am9 C#maj7#11 B7alt", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, seed=81)),
        ("A", "Em9 Am9 C#maj7#11 B7alt Em9 Am9 C#m7b5 F#7alt", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, lead=True, lead_voice="synth", seed=82)),
        ("modulate", "Gmaj9 Cmaj7#11 Dm9 A7sus Gmaj9 Em9 Cmaj7#11 D7#9", 4, dict(kit="driving", bass="funk", comp="funk", horns=True, lead=True, lead_voice="nyckel", key="G", seed=83)),
        ("solo", "Gmaj9 Cmaj7#11 Dm9 A7sus Gmaj9 Em9 Cmaj7#11 D7#9", 4, dict(kit="driving", bass="funk", comp="funk", horns=True, solo=True, solo_voice="synth", key="G", seed=84)),
        ("back", "Em9 Am9 C#maj7#11 B7alt Em9 Am9 C#m7b5 F#7alt", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, horns=True, lead=True, lead_voice="synth", seed=82)),
        ("outro", "Em9 Am9 C#maj7#11 B7alt", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=81)),
    ]),

    # ---- Kolonin, the colony: laid-back funk in G Mixolydian, a waltz on the veranda, a bossa-like song
    "kolonin": dict(bpm=92, key="G", scale="mixo", sections=[
        ("intro", "G13 Cmaj9 Em9 D9sus", 4, dict(kit="half", bass="laid", comp="laid", pad=True, seed=91)),
        ("A", "G13 Cmaj9 Em9 D9sus G13 Cmaj9 Am7 D7sus", 4, dict(kit="lazy", bass="laid", comp="laid", clav=True, lead=True, lead_voice="flute", seed=92)),
        ("waltz", "Am7:3 D7:3 Gmaj9:3 Cmaj9:3 Em9:3 D7sus:3", 3, dict(kit="polska", bass="polska", comp="polska", lead=True, lead_voice="flute", perc="bells", seed=93)),
        ("solo", "G13 Cmaj9 Em9 D9sus G13 Cmaj9 Am7 D7sus", 4, dict(kit="lazy", bass="laid", comp="laid", clav=True, solo=True, solo_voice="flute", seed=94)),
        ("A2", "G13 Cmaj9 Em9 D9sus G13 Cmaj9 Am7 D7sus", 4, dict(kit="lazy", bass="laid", comp="laid", clav=True, lead=True, lead_voice="flute", seed=92, pad=True)),
        ("outro", "G13 Cmaj9 Em9 D9sus", 4, dict(kit="half", bass="laid", comp="laid", pad=True, seed=91)),
    ]),
    "kolonin_2": dict(bpm=100, key="G", scale="ionian", sections=[
        ("intro", "Gmaj9:3 Em7:3 Am7:3 D13:3", 3, dict(kit="polska", bass="polska", comp="polska", pad=True, seed=101)),
        ("A", "Gmaj9:3 Em7:3 Am7:3 D13:3 Gmaj9:3 Bm7:3 Cmaj7#11:3 D7sus:3", 3, dict(kit="polska", bass="polska", comp="polska", lead=True, lead_voice="nyckel", seed=102)),
        ("B", "Cmaj7#11:4 Bm7:4 Em9:4 A7#9:4 Dmaj9:4 Cmaj7#11:4 Bm7:2 Em7:2", 4, dict(kit="lazy", bass="laid", comp="laid", horns=True, lead=True, lead_voice="nyckel", seed=103)),
        ("solo", "Gmaj9:3 Em7:3 Am7:3 D13:3 Gmaj9:3 Bm7:3 Cmaj7#11:3 D7sus:3", 3, dict(kit="polska", bass="polska", comp="polska", solo=True, solo_voice="nyckel", seed=104)),
        ("outro", "Gmaj9:3 Em7:3 Am7:3 D13:3", 3, dict(kit="polska", bass="polska", comp="polska", pad=True, seed=101)),
    ]),
    "kolonin_3": dict(bpm=96, key="G", scale="dorian", sections=[
        ("intro", "Gm9 C13 Fmaj7#11 D7alt", 4, dict(kit="bossa", bass="walk", comp="laid", pad=True, seed=111)),
        ("A", "Gm9 C13 Fmaj7#11 D7alt Gm9 Ebmaj7#11 Cm9 D7sus", 4, dict(kit="bossa", bass="walk", comp="laid", clav=True, lead=True, lead_voice="flute", seed=112)),
        ("B", "Cm9 F13 Bbmaj7#11 Eb6 Am7b5 D7#9 Gm9 Gm9", 4, dict(kit="jazz", bass="walk", comp="stab", horns=True, lead=True, lead_voice="synth", seed=113)),
        ("solo", "Gm9 C13 Fmaj7#11 D7alt Gm9 Ebmaj7#11 Cm9 D7sus", 4, dict(kit="jazz", bass="walk", comp="stab", solo=True, solo_voice="ep", seed=114)),
        ("A2", "Gm9 C13 Fmaj7#11 D7alt Gm9 Ebmaj7#11 Cm9 D7sus", 4, dict(kit="bossa", bass="walk", comp="laid", clav=True, lead=True, lead_voice="flute", seed=112, perc="bells")),
        ("outro", "Gm9 C13 Fmaj7#11 D7sus", 4, dict(kit="bossa", bass="walk", comp="laid", pad=True, seed=111)),
    ]),

    # ---- Parken, the dance pavilion: hambo in A, a polska in 3, a 7/8 bridge, and a key change
    "parken": dict(bpm=124, key="A", scale="dorian#4", sections=[
        ("intro", "Am9 D13 Cmaj7#11 E7alt", 4, dict(kit="hambo", bass="hambo", comp="hambo", clav=True, seed=121)),
        ("A", "Am9 D13 Cmaj7#11 E7alt Am9 D13 Gmaj7#11 E7sus", 4, dict(kit="hambo", bass="hambo", comp="hambo", horns=True, lead=True, lead_voice="nyckel", seed=122)),
        ("waltz", "Am7:3 Em7:3 Dmaj7:3 E7:3 Am7:3 Em7:3 Dmaj7:3 E7:3", 3, dict(kit="polska", bass="polska", comp="polska", horns=True, lead=True, lead_voice="nyckel", seed=123)),
        ("bridge", "Fmaj7#11:3.5 Gm11:3.5 Cmaj7#11:3.5 E7alt:3.5", 4, dict(kit="odd", bass="walk", comp="funk", clav=True, horns=True, lead=True, lead_voice="synth", seed=124)),
        ("solo", "Am9 D13 Cmaj7#11 E7alt Am9 D13 Gmaj7#11 E7sus", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, horns=True, solo=True, solo_voice="synth", seed=125)),
        ("A2", "Am9 D13 Cmaj7#11 E7alt Am9 D13 Gmaj7#11 E7sus", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, horns=True, lead=True, lead_voice="nyckel", seed=122)),
        ("outro", "Am9 D13 Cmaj7#11 E7alt", 4, dict(kit="half", bass="root8", comp="hambo", pad=True, seed=121)),
    ]),
    "parken_2": dict(bpm=120, key="A", scale="phrygian", sections=[
        ("intro", "Am7 Bbmaj7 Em7 E7b9", 4, dict(kit="hambo", bass="hambo", comp="hambo", clav=True, seed=131)),
        ("A", "Am7 Bbmaj7 Em7 E7b9 Am7 Bbmaj7 Gm7 E7sus", 4, dict(kit="hambo", bass="hambo", comp="hambo", horns=True, lead=True, lead_voice="brass", seed=132)),
        ("polska", "Am7:3 Bb:3 Em7:3 E7b9:3 Am7:3 Gm7:3 Bb:3 E7:3", 3, dict(kit="polska", bass="polska", comp="polska", lead=True, lead_voice="nyckel", perc="marimba", seed=133)),
        ("bridge", "Fmaj7#11:3.5 Gm11:3.5 Am7:3.5 E7b9:3.5", 4, dict(kit="odd", bass="walk", comp="funk", clav=True, horns=True, lead=True, lead_voice="synth", seed=134)),
        ("solo", "Am7 Bbmaj7 Em7 E7b9 Am7 Bbmaj7 Gm7 E7sus", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, solo=True, solo_voice="ep", seed=135)),
        ("A2", "Am7 Bbmaj7 Em7 E7b9 Am7 Bbmaj7 Gm7 E7sus", 4, dict(kit="hambo", bass="hambo", comp="hambo", horns=True, lead=True, lead_voice="brass", seed=132)),
        ("outro", "Am7 Bbmaj7 Em7 E7b9", 4, dict(kit="half", bass="root8", comp="hambo", pad=True, seed=131)),
    ]),
    "parken_3": dict(bpm=126, key="A", scale="lydian", sections=[
        ("intro", "Amaj9#11 Bm9 C#m7 Dmaj9#11", 4, dict(kit="lazy", bass="laid", comp="laid", pad=True, seed=141)),
        ("A", "Amaj9#11 Bm9 C#m7 Dmaj9#11 Amaj9#11 Bm9 Em7 Dmaj9#11", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, lead=True, lead_voice="synth", seed=142)),
        ("modulate", "Cmaj9 Gmaj7#11 Am9 Fmaj7#11 Cmaj9 Dm9 G7sus Cmaj9", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, lead=True, lead_voice="nyckel", key="C", scale="lydian", seed=143)),
        ("fiveFour", "Dmaj7#11:5 E7sus:5 Am9:5 F#7#11:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, horns=True, lead=True, lead_voice="synth", key="A", seed=144)),
        ("solo", "Amaj9#11 Bm9 C#m7 Dmaj9#11 Amaj9#11 Bm9 Em7 Dmaj9#11", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, solo=True, solo_voice="synth", seed=145)),
        ("outro", "Amaj9#11 Bm9 C#m7 Dmaj9#11", 4, dict(kit="lazy", bass="laid", comp="laid", pad=True, seed=141)),
    ]),

    # ---- Hamnen, the harbour: lydian and watery in F, a dark phrygian song, a lydian-dominant song in 7/8
    "hamnen": dict(bpm=96, key="F", scale="lydian", sections=[
        ("intro", "Fmaj9#11 Gm9 Em7 Dm9", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="bells", seed=151)),
        ("A", "Fmaj9#11 Gm9 Em7 Dm9 Cmaj7#11 Bbmaj7 Gm9 C7sus", 4, dict(kit="half", bass="sub", comp="laid", pad=True, lead=True, lead_voice="nyckel", seed=152)),
        ("B", "Dm9 Gm9 Em7 Fmaj9#11 Am7 D7sus Gmaj9 C13", 4, dict(kit="lazy", bass="laid", comp="laid", horns=True, lead=True, lead_voice="nyckel", seed=153, swing=0.1)),
        ("solo", "Fmaj9#11 Gm9 Em7 Dm9 Cmaj7#11 Bbmaj7 Gm9 C7sus", 4, dict(kit="half", bass="sub", comp="laid", pad=True, solo=True, solo_voice="ep", seed=154)),
        ("A2", "Fmaj9#11 Gm9 Em7 Dm9 Cmaj7#11 Bbmaj7 Gm9 C7sus", 4, dict(kit="half", bass="sub", comp="laid", pad=True, lead=True, lead_voice="nyckel", seed=152, perc="bells")),
        ("outro", "Fmaj9#11 Gm9 Em7 Dm9", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, seed=151)),
    ]),
    "hamnen_2": dict(bpm=84, key="F", scale="phrygian", sections=[
        ("intro", "Fm9 Gbmaj7#11 Ebmaj9 Bb7sus", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, perc="marimba", seed=161)),
        ("A", "Fm9 Gbmaj7#11 Ebmaj9 Bb7sus Fm9 Gbmaj7#11 Ab6 C7alt", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, lead=True, lead_voice="flute", seed=162)),
        ("B", "Db6 Cm7 Bbmaj7 Gb7#11 Fm9 Eb6 Ebmaj9 C7alt", 4, dict(kit="ballad", bass="laid", comp="laid", horns=True, lead=True, lead_voice="synth", seed=163)),
        ("solo", "Fm9 Gbmaj7#11 Ebmaj9 Bb7sus Fm9 Gbmaj7#11 Ab6 C7alt", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, solo=True, solo_voice="synth", seed=164)),
        ("outro", "Fm9 Gbmaj7#11 Ebmaj9 Bb7sus", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="marimba", seed=161)),
    ]),
    "hamnen_3": dict(bpm=100, key="F", scale="lydian_dom", sections=[
        ("intro", "Fmaj7#11 G7alt Am7 Bb13", 4, dict(kit="lazy", bass="laid", comp="laid", pad=True, seed=171)),
        ("A", "Fmaj7#11:3.5 G7alt:3.5 Am7:3.5 Bb13:3.5 Fmaj7#11:4 Em7b5:4 Am9:4 Bb13:4", 4, dict(kit="odd", bass="walk", comp="funk", clav=True, lead=True, lead_voice="nyckel", seed=172)),
        ("B", "Dm9:5 Gm9:5 C7#9:5 Fmaj7#11:5", 5, dict(kit="odd", bass="walk", comp="funk", horns=True, lead=True, lead_voice="brass", seed=173)),
        ("solo", "Fmaj7#11:4 G7alt:4 Am7:4 Bb13:4 Fmaj7#11:4 Em7b5:4 Am9:4 Bb13:4", 4, dict(kit="lazy", bass="laid", comp="laid", clav=True, solo=True, solo_voice="ep", seed=174)),
        ("outro", "Fmaj7#11 G7alt Am7 Bb13", 4, dict(kit="lazy", bass="laid", comp="laid", pad=True, seed=171)),
    ]),

    # ---- Skogen, the forest path: slow, spacious music in D; flute, marimba and birds
    "skogen": dict(bpm=72, key="D", scale="dorian#4", sections=[
        ("intro", "Dm9 Bbmaj7#11 Gmaj9 A7alt", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="marimba", seed=181)),
        ("A", "Dm9 Bbmaj7#11 Gmaj9 A7alt Dm9 Gmaj9 Em7 A7sus", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, lead=True, lead_voice="flute", seed=182)),
        ("B", "Fmaj7#11 Em9 Dm9 A7alt Bbmaj7#11 Gmaj9 Em7 A13", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, drone=True, perc="marimba", lead=True, lead_voice="flute", seed=183)),
        ("solo", "Dm9 Bbmaj7#11 Gmaj9 A7alt Dm9 Gmaj9 Em7 A7sus", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, solo=True, solo_voice="flute", seed=184)),
        ("A2", "Dm9 Bbmaj7#11 Gmaj9 A7alt Dm9 Gmaj9 Em7 A7sus", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, lead=True, lead_voice="flute", seed=182, perc="birds")),
        ("outro", "Dm9 Bbmaj7#11 Gmaj9 A7alt", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="birds", seed=181)),
    ]),
    "skogen_2": dict(bpm=84, key="D", scale="aeolian", sections=[
        ("intro", "Dm9:3 Bbmaj7:3 Gm9:3 A7sus:3", 3, dict(kit="ballad", bass="sub", comp="laid", pad=True, perc="marimba", seed=191)),
        ("A", "Dm9:3 Bbmaj7:3 Gm9:3 A7sus:3 Dm9:3 Fmaj7:3 Cmaj7:3 A7alt:3", 3, dict(kit="ballad", bass="sub", comp="laid", pad=True, lead=True, lead_voice="flute", seed=192)),
        ("B", "Gm9:4 Eb6:4 Dm9:4 A7alt:4 Bbmaj7#11:4 Gm9:4 A7sus:4 Dm9:4", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, drone=True, horns=False, lead=True, lead_voice="synth", seed=193)),
        ("solo", "Dm9:3 Bbmaj7:3 Gm9:3 A7sus:3 Dm9:3 Fmaj7:3 Cmaj7:3 A7alt:3", 3, dict(kit="ballad", bass="sub", comp="laid", pad=True, solo=True, solo_voice="ep", seed=194)),
        ("outro", "Dm9:3 Bbmaj7:3 Gm9:3 A7sus:3", 3, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="marimba", seed=191)),
    ]),
    "skogen_3": dict(bpm=76, key="D", scale="lydian", sections=[
        ("intro", "Dmaj9#11 Em7 F#m7 Gmaj7#11", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="birds", seed=201)),
        ("A", "Dmaj9#11 Em7 F#m7 Gmaj7#11 Bm7 A13 Dmaj9#11 Em7", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, lead=True, lead_voice="nyckel", seed=202)),
        ("B", "Gmaj7#11 Bm9 Em9 A7sus Dmaj9#11 F#m7 Bm7 A13", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, perc="marimba", lead=True, lead_voice="flute", seed=203)),
        ("solo", "Dmaj9#11 Em7 F#m7 Gmaj7#11 Bm7 A13 Dmaj9#11 Em7", 4, dict(kit="ballad", bass="sub", comp="laid", pad=True, solo=True, solo_voice="nyckel", seed=204)),
        ("outro", "Dmaj9#11 Em7 F#m7 Gmaj7#11", 4, dict(kit="none", bass="sub", comp="pad", pad=True, drone=True, perc="birds", seed=201)),
    ]),

    # ---- Stad, the city: music for the parts of town with no music of their own
    "stad": dict(bpm=104, key="Bb", scale="ionian", sections=[
        ("intro", "Bbmaj9 Gm9 Cm9 F13", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=211)),
        ("A", "Bbmaj9 Gm9 Cm9 F13 Bbmaj9 Gm9 Ebmaj7#11 F13", 4, dict(kit="funk", bass="funk", comp="funk", clav=True, lead=True, lead_voice="synth", seed=212)),
        ("B", "Dm9 G7alt Cm9 F7sus Bbmaj9 Am7 Dm7 G7#9", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, lead=True, lead_voice="synth", seed=213)),
        ("solo", "Bbmaj9 Gm9 Cm9 F13 Bbmaj9 Gm9 Ebmaj7#11 F13", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, solo=True, solo_voice="synth", seed=214)),
        ("outro", "Bbmaj9 Gm9 Cm9 F13", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=211)),
    ]),
    "stad_2": dict(bpm=110, key="Eb", scale="ionian", sections=[
        ("intro", "Ebmaj7#11 Cm7 Fm9 Bb13", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, seed=221)),
        ("A", "Ebmaj7#11 Cm7 Fm9 Bb13 Ebmaj7#11 Cm7 Ab6 Bb7sus", 4, dict(kit="driving", bass="drive", comp="stab", clav=True, lead=True, lead_voice="synth", seed=222)),
        ("B", "Abmaj7#11 Gm9 Fm9 Bb7#9 Ebmaj7#11 Cm7 Dm7b5 G7alt", 4, dict(kit="driving", bass="funk", comp="funk", horns=True, lead=True, lead_voice="brass", seed=223)),
        ("solo", "Ebmaj7#11 Cm7 Fm9 Bb13 Ebmaj7#11 Cm7 Ab6 Bb7sus", 4, dict(kit="driving", bass="drive", comp="stab", horns=True, solo=True, solo_voice="ep", seed=224)),
        ("outro", "Ebmaj7#11 Cm7 Fm9 Bb13", 4, dict(kit="half", bass="root8", comp="laid", pad=True, seed=221)),
    ]),
    "stad_3": dict(bpm=98, key="C", scale="dorian", sections=[
        ("intro", "Cm9:5 F13:5 Bbmaj7#11:5 Gm11:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, seed=231)),
        ("A", "Cm9:5 F13:5 Bbmaj7#11:5 Gm11:5 Cm9:5 Ab6:5 Dm7b5:5 G7alt:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, lead=True, lead_voice="nyckel", seed=232)),
        ("B", "Cm9:4 Fmaj7#11:4 Dm7b5:4 G7sus:4 Ebmaj9:4 Dm9:4 Cm9:4 G7alt:4", 4, dict(kit="funk", bass="funk", comp="funk", horns=True, lead=True, lead_voice="synth", seed=233)),
        ("solo", "Cm9:5 F13:5 Bbmaj7#11:5 Gm11:5 Cm9:5 Ab6:5 Dm7b5:5 G7alt:5", 5, dict(kit="odd", bass="walk", comp="funk", clav=True, solo=True, solo_voice="ep", seed=234)),
        ("outro", "Cm9:5 F13:5 Bbmaj7#11:5 Gm11:5", 5, dict(kit="half", bass="root8", comp="laid", pad=True, seed=231)),
    ]),
}


def main():
    names = sys.argv[1:] or list(TRACKS)
    for name in names:
        cfg = TRACKS[name]
        seed = sum(ord(c) for c in name)
        global RNG
        RNG = np.random.default_rng(seed)
        np.random.seed(seed)
        render(name, cfg, seed)
    with open(os.path.join(OUT, "CREDITS.txt"), "w", encoding="utf-8") as f:
        f.write("All music was composed and synthesised in code by tools/compose_music.py for LinguaRoam.\n"
                "Original work, released under CC0 1.0 (public domain). No samples or third-party material.\n")


if __name__ == "__main__":
    main()
