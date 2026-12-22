#!/usr/bin/env python3
# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Renders the game's Swedish Kokoro voices for the voice pack.

Used by tools/build_voice_pack.py. Developer machine only: the game itself never runs this,
and players install nothing.

Two engines:
  viktor   okasi/kokoro-swedish-viktor-onnx-q8 (male). ONNX, run with onnxruntime.
  shared   Joakim/kokoro-sv-voices (five male and four female speakers). One PyTorch model,
           kokoro_sv.pth, and one voice file per speaker. Run with PyTorch and the kokoro package.

Needs, on the developer's machine:
    python3 -m pip install onnxruntime numpy            (Viktor)
    python3 -m pip install torch kokoro misaki transformers loguru huggingface-hub   (shared voices)
    sudo apt install espeak-ng                          (both)

Files are downloaded once into ~/.cache/linguaroam/kokoro/ (or the folder named by LINGUAROAM_KOKORO_DIR):
  viktor/  about 84 MB
  shared/  about 327 MB, plus about 0.5 MB per voice

Each shared voice is rendered at its own speed (SPEED), so its speech takes about as long as Viktor's (men) or the old Piper voice (women)
did. Every line is trimmed of the silence before and after the speech when it is saved.

Licences: see CREDITS.txt. Viktor is Apache-2.0 (trained on speech synthesized with VoxCPM2, Apache-2.0).
The shared voices are Apache-2.0 and were fine-tuned on real NST (CC0) and LibriVox (public domain) speech.
"""
import json, os, re, shutil, subprocess, sys, urllib.parse, urllib.request, wave

SAMPLE_RATE = 24000
# Symbols that espeak-ng produces for Swedish but the model's vocabulary lacks, and the closest symbols it has.
SUBS = {"ʉ": "y", "ɵ": "ø"}
PUNCT = set("!?.;:,—…")

VIKTOR = {
    "repo": "https://huggingface.co/okasi/kokoro-swedish-viktor-onnx-q8/resolve/main/",
    "files": ["Viktor-q8.onnx", "Viktor.f32", "Viktor-config.json"],
    "folder": "viktor",
}
SHARED = {
    "repo": "https://huggingface.co/Joakim/kokoro-sv-voices/resolve/main/",
    "files": ["kokoro_sv.pth", "config.json"],
    "folder": "shared",
}
# Voice id used in file names -> (engine, speaker name in the shared pack). Viktor has no speaker name.
VOICES = {
    "viktor": ("viktor", None),
    "bjorn": ("shared", "Björn"),
    "lars": ("shared", "Lars"),
    "nils": ("shared", "Nils"),
    "anton": ("shared", "Anton"),
    "oskar": ("shared", "Oskar"),
    "alice": ("shared", "Alice"),
    "elsa": ("shared", "Elsa"),
    "ebba": ("shared", "Ebba"),
    "stina": ("shared", "Stina"),
}


# Kokoro speed for each voice (above 1 speaks faster). The men are set so their speech takes about as long as
# Viktor's; the women so theirs take about as long as the old Piper voice did (alma). Viktor itself is 1.0.
# Speech gets shorter a little less than 1/speed, so these were corrected per voice from short test renders.
SPEED = {"viktor": 1.0, "bjorn": 1.31, "lars": 1.30, "nils": 1.44, "anton": 1.25, "oskar": 1.21,
         "alice": 1.34, "ebba": 1.48, "elsa": 1.66, "stina": 1.41}
# Silence kept before and after the speech when a line is saved, and the fade at each cut (seconds).
LEAD, TRAIL, FADE = 0.06, 0.20, 0.005


def model_dir():
    return os.environ.get("LINGUAROAM_KOKORO_DIR") or os.path.expanduser("~/.cache/linguaroam/kokoro")


def fetch_files(spec, folder, extra=()):
    os.makedirs(folder, exist_ok=True)
    for name in list(spec["files"]) + list(extra):
        dest = os.path.join(folder, name)
        if os.path.exists(dest) and os.path.getsize(dest) > 0:
            continue
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        url = spec["repo"] + urllib.parse.quote(name, safe="/")
        print(f"Downloading {url}")
        tmp = dest + ".part"
        with urllib.request.urlopen(url) as r, open(tmp, "wb") as f:
            shutil.copyfileobj(r, f)
        os.replace(tmp, dest)
    return folder


class _Phonemes:
    """espeak-ng Swedish phonemes, with the two symbols the model lacks substituted."""

    def phonemes(self, text):
        """espeak-ng Swedish IPA, word by word, keeping the punctuation so the voice pauses."""
        out = ""
        for part in re.split(r"([!?.;:,—…])", text):
            part = part.strip()
            if not part:
                continue
            if part in PUNCT:
                out += part
                continue
            ipa = subprocess.run(["espeak-ng", "-q", "-v", "sv", "--ipa", part],
                                 capture_output=True, text=True, check=True).stdout
            ipa = " ".join(ipa.split())
            if ipa:
                out += (" " if out and not out.endswith(" ") else "") + ipa
        for a, b in self.subs.items():
            out = out.replace(a, b)
        return out


def _check_espeak():
    if shutil.which("espeak-ng") is None:
        sys.exit("Swedish voices need espeak-ng: sudo apt install espeak-ng")


class ViktorVoice(_Phonemes):
    """The Viktor male voice (ONNX, onnxruntime, no PyTorch)."""

    def __init__(self, folder=None):
        try:
            import numpy as np
            import onnxruntime as ort
        except ImportError:
            sys.exit("Viktor needs onnxruntime and numpy: python3 -m pip install onnxruntime numpy")
        _check_espeak()
        self.np = np
        folder = fetch_files(VIKTOR, folder or os.path.join(model_dir(), VIKTOR["folder"]))
        cfg = json.load(open(os.path.join(folder, "Viktor-config.json"), encoding="utf-8"))
        self.vocab = cfg["vocab"]
        self.voices = np.fromfile(os.path.join(folder, "Viktor.f32"), dtype="<f4").reshape(510, 1, 256)
        self.sess = ort.InferenceSession(os.path.join(folder, "Viktor-q8.onnx"), providers=["CPUExecutionProvider"])
        self.subs = {a: b for a, b in SUBS.items() if b in self.vocab}

    def render(self, text):
        np = self.np
        ps = self.phonemes(text)
        ids = [self.vocab[c] for c in ps if c in self.vocab]
        if not ids:
            raise ValueError(f"No phonemes for: {text!r}")
        inp = np.array([[0] + ids + [0]], dtype=np.int64)
        ref = self.voices[len(ids) - 1].reshape(1, 256).astype(np.float32)
        audio = self.sess.run(None, {"input_ids": inp, "ref_s": ref})[0]
        return audio.astype(np.float32).reshape(-1)


class SharedVoices(_Phonemes):
    """The shared multi-speaker model (PyTorch, the kokoro package). Each speaker is one voice file."""

    def __init__(self, folder=None):
        try:
            import numpy as np
            import torch
            from kokoro import KModel
        except ImportError:
            sys.exit("The shared voices need PyTorch and the kokoro package: "
                     "python3 -m pip install torch kokoro misaki transformers loguru huggingface-hub")
        _check_espeak()
        self.np = np
        self.torch = torch
        speakers = sorted({s for _, s in VOICES.values() if s})
        folder = fetch_files(SHARED, folder or os.path.join(model_dir(), SHARED["folder"]),
                             extra=[f"voices/{s}.pt" for s in speakers])
        self.folder = folder
        cfg = json.load(open(os.path.join(folder, "config.json"), encoding="utf-8"))
        self.vocab = cfg["vocab"]
        self.subs = {a: b for a, b in SUBS.items() if b in self.vocab}
        self.model = KModel(config=cfg, model=os.path.join(folder, "kokoro_sv.pth")).eval()

    def load_voice(self, speaker):
        return self.torch.load(os.path.join(self.folder, "voices", speaker + ".pt"), weights_only=True)

    def render(self, voice, text, speed=1.0):
        np = self.np
        ps = self.phonemes(text)
        n = len([c for c in ps if c in self.vocab])
        if n == 0:
            raise ValueError(f"No phonemes for: {text!r}")
        ref = voice[n - 1].reshape(1, 256).float()
        with self.torch.no_grad():
            audio = self.model(ps, ref, speed=speed)
        return audio.detach().numpy().astype(np.float32).reshape(-1)


def trim_silence(samples, sample_rate=SAMPLE_RATE):
    """The line without the silence before and after the speech (keeps LEAD and TRAIL seconds, fades the cuts)."""
    import numpy as np
    x = np.asarray(samples, dtype=np.float32).reshape(-1)
    if x.size == 0:
        return x
    peak = float(np.max(np.abs(x)))
    loud = np.nonzero(np.abs(x) > max(40 / 32768, peak * 0.02))[0]
    if loud.size == 0:
        return x
    a = max(0, int(loud[0]) - int(LEAD * sample_rate))
    b = min(x.size, int(loud[-1]) + 1 + int(TRAIL * sample_rate))
    y = x[a:b].copy()
    f = min(int(FADE * sample_rate), y.size // 2)
    if f > 0:
        ramp = np.linspace(0.0, 1.0, f, endpoint=False, dtype=np.float32)
        y[:f] *= ramp
        y[-f:] *= ramp[::-1]
    return y


def write_wav(path, samples, sample_rate=SAMPLE_RATE):
    import numpy as np
    samples = trim_silence(samples, sample_rate)
    pcm = (np.clip(samples, -1.0, 1.0) * 32767).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sample_rate)
        w.writeframes(pcm)


def render_voices(lines, out_dir, key_fn, voice_ids):
    """Renders every line in every listed voice into <md5>__<voice id>.wav.
    A file that already exists is kept, so an interrupted build can be resumed."""
    viktor = shared = None
    for vid in voice_ids:
        engine, speaker = VOICES[vid]
        todo = [t for t in lines if not os.path.exists(os.path.join(out_dir, f"{key_fn(t)}__{vid}.wav"))]
        print(f"{vid}: {len(lines)} lines, {len(todo)} to render", flush=True)
        if not todo:
            continue
        if engine == "viktor":
            if viktor is None:
                viktor = ViktorVoice()
            render_one = viktor.render
        else:
            if shared is None:
                shared = SharedVoices()
            voice = shared.load_voice(speaker)
            render_one = lambda t, v=voice, s=SPEED[vid]: shared.render(v, t, s)
        for i, text in enumerate(todo, 1):
            write_wav(os.path.join(out_dir, f"{key_fn(text)}__{vid}.wav"), render_one(text))
            if i % 100 == 0 or i == len(todo):
                print(f"  {vid} {i}/{len(todo)}", flush=True)
