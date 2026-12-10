#!/usr/bin/env python3
"""Synthesize the island's chimes into assets/sounds/*.wav.

Pure standard library (wave + math), so the sounds are reproducible and
carry no third-party audio. Each note is a soft bell: a sine fundamental
with a few inharmonic partials, a 6 ms attack and an exponential decay.

    python3 tools/make-sounds.py
"""
import math
import os
import struct
import wave

RATE = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "sounds")

# (ratio to fundamental, relative amplitude, decay multiplier)
BELL = [(1.0, 1.0, 1.0), (2.0, 0.32, 1.6), (2.76, 0.16, 2.3), (5.4, 0.05, 3.5)]


def note(freq, start, length, decay, gain=1.0):
    return {"freq": freq, "start": start, "length": length, "decay": decay, "gain": gain}


def render(notes, total, master=0.5):
    n = int(total * RATE)
    buf = [0.0] * n
    for nt in notes:
        s0 = int(nt["start"] * RATE)
        ln = int(nt["length"] * RATE)
        for i in range(ln):
            idx = s0 + i
            if idx >= n:
                break
            t = i / RATE
            attack = min(1.0, t / 0.006)
            v = 0.0
            for ratio, amp, dmul in BELL:
                v += amp * math.sin(2 * math.pi * nt["freq"] * ratio * t) * math.exp(-t * nt["decay"] * dmul)
            buf[idx] += v * attack * nt["gain"]
    peak = max(1e-9, max(abs(x) for x in buf))
    scale = master / peak
    # 12 ms fade at the very end so nothing clicks.
    fade = int(0.012 * RATE)
    for i in range(fade):
        buf[n - 1 - i] *= i / fade
    return [x * scale for x in buf]


def write(name, samples):
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32767)) for x in samples))
    print("wrote", os.path.relpath(path, os.path.join(HERE, "..")))


def main():
    os.makedirs(OUT, exist_ok=True)
    # Attention: a rising two-note call (E5 -> B5), played twice, unmistakable but soft.
    write("attention.wav", render([
        note(659.25, 0.00, 0.9, 5.0),
        note(987.77, 0.11, 1.0, 4.2),
        note(659.25, 0.42, 0.9, 5.0, 0.8),
        note(987.77, 0.53, 1.2, 3.6, 0.8),
    ], 1.6, 0.55))
    # Done: one gentle high ping with a fifth under it.
    write("done.wav", render([
        note(1046.5, 0.00, 1.0, 4.5),
        note(1567.98, 0.06, 0.9, 5.5, 0.45),
    ], 1.0, 0.42))
    # Server: a low falling pair, distinct from the agent sounds.
    write("server.wav", render([
        note(587.33, 0.00, 0.8, 5.0),
        note(440.00, 0.16, 1.1, 4.0),
    ], 1.3, 0.5))


if __name__ == "__main__":
    main()
