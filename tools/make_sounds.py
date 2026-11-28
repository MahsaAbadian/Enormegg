#!/usr/bin/env python3
"""Makes the placeholder sounds for Enormegg (python3 standard library only).

Run from anywhere:  python3 tools/make_sounds.py
Writes audio/chirp.wav, hum.wav, wind.wav, rain.wav, creak.wav, sigh.wav, and for the
hatching crack.wav, pop.wav and tweet.wav. The looping ones carry WAV loop
points; the game also forces looping in code, so replacement files don't need them.
"""
import math
import random
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "audio"
RATE = 22050

random.seed(11)


def write(name, samples, loop=False):
    peak = max(1e-6, max(abs(s) for s in samples))
    if peak > 0.98:
        samples = [s * 0.98 / peak for s in samples]
    data = b"".join(struct.pack("<h", int(s * 32767)) for s in samples)
    fmt = struct.pack("<HHIIHH", 1, 1, RATE, RATE * 2, 2, 16)
    body = b"WAVE" + b"fmt " + struct.pack("<I", len(fmt)) + fmt
    body += b"data" + struct.pack("<I", len(data)) + data
    if loop:
        smpl = struct.pack("<9I", 0, 0, int(1e9 / RATE), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, len(samples) - 1, 0, 0)
        body += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / f"{name}.wav").write_bytes(b"RIFF" + struct.pack("<I", len(body)) + body)
    print("wrote", OUT / f"{name}.wav")


def seamless(samples, fade_seconds):
    """Crossfade the tail into the head so the sound loops without a click."""
    n = int(fade_seconds * RATE)
    head, body, tail = samples[:n], samples[n:-n], samples[-n:]
    mixed = [tail[i] * (1 - i / n) + head[i] * (i / n) for i in range(n)]
    return body + mixed


def chirp():
    out = []
    for start_f, end_f in ((2300, 3500), (2600, 3900)):
        n = int(0.09 * RATE)
        phase = 0.0
        for i in range(n):
            t = i / n
            f = start_f * (end_f / start_f) ** t
            phase += 2 * math.pi * f / RATE
            env = math.sin(math.pi * t) ** 2
            out.append(0.55 * env * (math.sin(phase) + 0.2 * math.sin(2 * phase)))
        out += [0.0] * int(0.06 * RATE)
    write("chirp", out)


def hum():
    seconds = 4  # every frequency below completes whole cycles in 4 s, so it loops cleanly
    out = []
    for i in range(seconds * RATE):
        t = i / RATE
        swell = 0.85 + 0.15 * math.sin(2 * math.pi * 0.5 * t)
        s = (0.5 * math.sin(2 * math.pi * 147 * t) + 0.35 * math.sin(2 * math.pi * 148 * t)
             + 0.22 * math.sin(2 * math.pi * 294 * t) + 0.08 * math.sin(2 * math.pi * 441 * t))
        out.append(0.4 * swell * s)
    write("hum", out, loop=True)


def wind():
    seconds, fade = 6, 0.6
    out, lp1, lp2 = [], 0.0, 0.0
    total = int((seconds + fade) * RATE)
    for i in range(total):
        t = i / RATE
        gust = 0.5 + 0.5 * math.sin(2 * math.pi * t / seconds - 1.2)
        a = 0.015 + 0.05 * gust
        lp1 += a * (random.uniform(-1, 1) - lp1)
        lp2 += a * (lp1 - lp2)
        out.append(lp2 * (0.35 + 0.65 * gust) * 9)
    write("wind", seamless(out, fade), loop=True)


def rain():
    seconds, fade = 4, 0.5
    total = int((seconds + fade) * RATE)
    out, lp, prev = [], 0.0, 0.0
    for i in range(total):
        n = random.uniform(-1, 1)
        lp += 0.35 * (n - lp)
        hiss = lp - prev  # rough band-pass
        prev = lp
        out.append(0.5 * hiss)
    for _ in range(int(seconds * 45)):  # individual drops
        at = random.randint(0, total - 800)
        f = random.uniform(1200, 3800)
        amp = random.uniform(0.08, 0.25)
        for k in range(600):
            out[at + k] += amp * math.exp(-k / 90) * math.sin(2 * math.pi * f * k / RATE)
    write("rain", seamless(out, fade), loop=True)


def creak():
    """Dry stick-slip creak: a run of tiny woody ticks that speeds up then slows."""
    total = int(0.55 * RATE)
    out = [0.0] * (total + 800)
    t = 0.0
    while t < 0.5:
        progress = t / 0.5
        gap = 0.02 - 0.012 * math.sin(math.pi * progress)
        at = int(t * RATE)
        f = random.uniform(380, 620)
        amp = 0.5 * math.sin(math.pi * progress) + 0.1
        for k in range(500):
            out[at + k] += amp * math.exp(-k / 70) * math.sin(2 * math.pi * f * k / RATE)
        t += gap * random.uniform(0.7, 1.3)
    write("creak", out[:total])


def sigh():
    """Soft sleepy sigh: breathy noise with a gentle falling tone."""
    total = int(1.3 * RATE)
    out, lp, phase = [], 0.0, 0.0
    for i in range(total):
        t = i / total
        env = math.sin(math.pi * min(1.0, t * 1.4)) ** 2 if t < 0.72 else 0.0
        lp += 0.12 * (random.uniform(-1, 1) - lp)
        f = 300 - 110 * t
        phase += 2 * math.pi * f / RATE
        out.append(env * (0.9 * lp + 0.18 * math.sin(phase)))
    write("sigh", out)


def crack():
    """A shell crack: a sharp tick followed by a little crackle."""
    total = int(0.35 * RATE)
    out = [0.0] * (total + 600)
    for at_s, amp, f in ((0.0, 0.9, 1800), (0.05, 0.4, 1400), (0.09, 0.3, 2100), (0.14, 0.2, 1600)):
        at = int(at_s * RATE)
        for k in range(600):
            out[at + k] += amp * math.exp(-k / 45) * (math.sin(2 * math.pi * f * k / RATE) + 0.6 * random.uniform(-1, 1))
    write("crack", out[:total])


def pop():
    """The shell top popping off: a soft thump and a bright upward swoop."""
    total = int(0.5 * RATE)
    out, phase = [], 0.0
    for i in range(total):
        t = i / total
        thump = 0.8 * math.exp(-i / 500) * math.sin(2 * math.pi * 120 * i / RATE)
        f = 500 * (6.0 ** min(1.0, t * 1.6))
        phase += 2 * math.pi * f / RATE
        swoop = 0.45 * math.sin(math.pi * min(1.0, t * 1.6)) * math.sin(phase)
        out.append(thump + swoop)
    write("pop", out)


def tweet():
    """The baby's happy little trill: three quick rising peeps."""
    out = []
    for k, (f0, f1) in enumerate(((1700, 2600), (1900, 2900), (2100, 3400))):
        n = int((0.08 if k < 2 else 0.16) * RATE)
        phase = 0.0
        for i in range(n):
            t = i / n
            f = f0 * (f1 / f0) ** t + 120 * math.sin(2 * math.pi * 28 * i / RATE)
            phase += 2 * math.pi * f / RATE
            env = math.sin(math.pi * t) ** 1.5
            out.append(0.5 * env * (math.sin(phase) + 0.25 * math.sin(2 * phase)))
        out += [0.0] * int(0.05 * RATE)
    write("tweet", out)


if __name__ == "__main__":
    chirp()
    hum()
    wind()
    rain()
    creak()
    sigh()
    crack()
    pop()
    tweet()
