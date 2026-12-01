#!/usr/bin/env python3
"""Generates a 2-minute stereo test track (48 kHz, 16-bit WAV) for Omispeaker
listening tests. Pure Python, no dependencies.

    tools/make-test-song.py [output.wav]      (default: tools/test-song.wav)

Timeline, and what to listen for:
  0:00  Channel check: three plucks on the LEFT only, then three on the RIGHT only.
  0:04  Music: C - Am - F - G at 120 bpm (bass, panned arpeggio, pad, hi-hats).
        A steady beat makes dropouts and timing hiccups easy to hear.
  1:00  Sine sweep 100 Hz -> 4 kHz. Clicks, crackle and gaps are most obvious here.
  1:10  Silence: there should be no hiss, buzz or clicks.
  1:12  Music again until 2:00.
"""
import array
import math
import os
import random
import sys
import wave

RATE = 48_000
LENGTH_S = 120
BPM = 120
BEAT = 60 / BPM            # 0.5 s
BAR = 4 * BEAT             # 2 s, one chord per bar
C4 = 261.63

left = array.array("f", bytes(4 * RATE * LENGTH_S))
right = array.array("f", bytes(4 * RATE * LENGTH_S))
rng = random.Random(7)


def pan_gains(pan):
    """Constant-power pan, -1 = left only, +1 = right only."""
    a = (pan + 1) * math.pi / 4
    return math.cos(a), math.sin(a)


def pluck(start, freq, amp, pan=0.0, decay=6.0, length=1.0):
    """Plucked note: fast attack, exponential decay, a little harmonic colour."""
    gl, gr = pan_gains(pan)
    s0 = int(start * RATE)
    n = int(length * RATE)
    w = 2 * math.pi * freq / RATE
    attack = int(0.004 * RATE)
    for i in range(n):
        env = math.exp(-decay * i / RATE) * min(1.0, i / attack)
        if i > n - 480:                      # 10 ms fade at the end
            env *= (n - i) / 480
        x = amp * env * (math.sin(w * i) + 0.3 * math.sin(2 * w * i) + 0.1 * math.sin(3 * w * i))
        left[s0 + i] += gl * x
        right[s0 + i] += gr * x


def pad(start, freq, amp, length):
    """Soft sustained tone with slow attack and release."""
    s0 = int(start * RATE)
    n = int(length * RATE)
    w = 2 * math.pi * freq / RATE
    ramp = int(0.25 * RATE)
    for i in range(n):
        env = min(1.0, i / ramp, (n - i) / ramp)
        x = amp * env * math.sin(w * i)
        left[s0 + i] += x
        right[s0 + i] += x


def hihat(start, amp, pan):
    gl, gr = pan_gains(pan)
    s0 = int(start * RATE)
    n = int(0.05 * RATE)
    prev = 0.0
    for i in range(n):
        noise = rng.uniform(-1, 1)
        x = amp * math.exp(-90 * i / RATE) * (noise - prev)   # crude high-pass
        prev = noise
        left[s0 + i] += gl * x
        right[s0 + i] += gr * x


CHORDS = [(0, 4), (-3, 3), (5, 4), (7, 4)]   # (root semitones from C, third): C, Am, F, G
ARP = [0, 1, 2, 3, 2, 1, 0, 1]               # indices into (root, third, fifth, octave)


def music(start, bars):
    for b in range(bars):
        root, third = CHORDS[b % len(CHORDS)]
        t = start + b * BAR
        base = C4 * 2 ** (root / 12)
        tones = [0, third, 7, 12]
        for k in range(3):                                  # pad
            pad(t, base * 2 ** (tones[k] / 12), 0.035, BAR)
        for beat in range(4):                               # bass on every beat
            pluck(t + beat * BEAT, base / 4, 0.30, decay=4, length=BEAT)
        for e in range(8):                                  # arpeggio, 8th notes
            freq = base * 2 ** (tones[ARP[e]] / 12)
            pluck(t + e * BEAT / 2, freq, 0.12, pan=-0.6 if e % 2 == 0 else 0.6, decay=8, length=BEAT / 2)
        for beat in range(4):                               # hi-hat on the off-beats
            hihat(t + beat * BEAT + BEAT / 2, 0.08, pan=0.3)


def sweep(start, length, f0=100.0, f1=4000.0, amp=0.25):
    s0 = int(start * RATE)
    n = int(length * RATE)
    k = math.log(f1 / f0)
    fade = int(0.05 * RATE)
    for i in range(n):
        t = i / RATE
        phase = 2 * math.pi * f0 * length / k * (math.exp(k * t / length) - 1)
        x = amp * min(1.0, i / fade, (n - i) / fade) * math.sin(phase)
        left[s0 + i] += x
        right[s0 + i] += x


def main():
    default = os.path.join(os.path.dirname(os.path.abspath(__file__)), "test-song.wav")
    out = sys.argv[1] if len(sys.argv) > 1 else default

    for i in range(3):
        pluck(0.2 + 0.4 * i, 440, 0.4, pan=-1, length=0.4)   # left only
    for i in range(3):
        pluck(2.0 + 0.4 * i, 660, 0.4, pan=1, length=0.4)    # right only
    music(4, 28)          # 0:04 - 1:00
    sweep(60, 10)         # 1:00 - 1:10
    music(72, 24)         # 1:12 - 2:00

    peak = max(max(map(abs, left)), max(map(abs, right)))
    scale = 0.7 * 32767 / peak                               # peak about -3 dBFS
    pcm = array.array("h", bytes(2 * 2 * len(left)))
    pcm[0::2] = array.array("h", (int(v * scale) for v in left))
    pcm[1::2] = array.array("h", (int(v * scale) for v in right))
    if sys.byteorder == "big":
        pcm.byteswap()                                       # WAV is little-endian

    with wave.open(out, "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(pcm.tobytes())
    print(f"wrote {out} ({LENGTH_S} s)")


if __name__ == "__main__":
    main()
