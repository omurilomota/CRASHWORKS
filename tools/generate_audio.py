#!/usr/bin/env python3
"""Synthesises OPEN DRIVE's small WAV sound set with the standard library.

All files are 16-bit mono, 22.05 kHz, and loop cleanly by construction
(frequencies are integer multiples of 1/duration). Run:

    python tools/generate_audio.py
"""
from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "audio"


def write_wav(name: str, samples: list[float], peak: float = 0.85) -> None:
    top = max(1e-9, max(abs(s) for s in samples))
    scale = peak / top
    data = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s * scale)) * 32767)
        data += struct.pack("<h", v)
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(bytes(data))


def periodic_noise(duration: float, seed: int, shape) -> list[float]:
    """Seamless looping noise: filtered white noise with an end-to-start crossfade."""
    rng = random.Random(seed)
    total = int(RATE * duration)
    fade = int(RATE * min(0.12, duration * 0.25))
    raw = [rng.uniform(-1.0, 1.0) for _ in range(total + fade)]
    low = 0.0
    low2 = 0.0
    shaped = [0.0] * (total + fade)
    for i, x in enumerate(raw):
        low += 0.18 * (x - low)
        low2 += 0.02 * (x - low2)
        shaped[i] = 0.55 * x + 0.9 * low + 1.6 * low2
    out = shaped[:total]
    for i in range(fade):
        w = i / fade
        out[i] = out[i] * w + shaped[total + i] * (1.0 - w)
    return out


def engine_loop() -> list[float]:
    duration = 1.0
    total = int(RATE * duration)
    base = 52.0
    harmonics = [(1, 1.0), (2, 0.62), (3, 0.44), (4, 0.3), (5, 0.2), (6, 0.12), (8, 0.07)]
    out = [0.0] * total
    for i in range(total):
        t = i / RATE
        value = 0.0
        for mult, amp in harmonics:
            value += amp * math.sin(2.0 * math.pi * base * mult * t + 0.3 * mult)
        lump = 0.82 + 0.18 * math.sin(2.0 * math.pi * 13.0 * t)
        out[i] = value * lump
    return out


def skid_loop() -> list[float]:
    duration = 0.8
    raw = periodic_noise(duration, 11, None)
    total = len(raw)
    out = [0.0] * total
    hp = 0.0
    for i in range(total):
        hp += 0.5 * (raw[i] - hp)
        wobble = 0.72 + 0.28 * math.sin(2.0 * math.pi * 5.0 * i / RATE)
        out[i] = (raw[i] - hp) * wobble
    return out


def wind_loop() -> list[float]:
    duration = 3.0
    raw = periodic_noise(duration, 23, None)
    total = len(raw)
    return [raw[i] * (0.65 + 0.35 * math.sin(2.0 * math.pi * (1.0 / duration) * i / RATE)) for i in range(total)]


def gravel_loop() -> list[float]:
    duration = 0.9
    raw = periodic_noise(duration, 37, None)
    total = len(raw)
    return [raw[i] * (0.55 + 0.45 * abs(math.sin(2.0 * math.pi * 7.0 * i / RATE * duration))) for i in range(total)]


def ambient_loop() -> list[float]:
    duration = 12.0
    total = int(RATE * duration)
    wind = periodic_noise(duration, 5, None)
    out = [wind[i] * 0.55 for i in range(total)]
    rng = random.Random(3)
    for _ in range(9):
        start = rng.uniform(0.4, duration - 0.6)
        base = rng.uniform(2100.0, 3100.0)
        length = rng.uniform(0.07, 0.16)
        sweep = rng.choice([-1.0, 1.0]) * rng.uniform(350.0, 800.0)
        count = int(length * RATE)
        start_i = int(start * RATE)
        for k in range(count):
            frac = k / count
            env = math.sin(math.pi * frac) ** 2
            freq = base + sweep * frac
            out[start_i + k] += 0.22 * env * math.sin(2.0 * math.pi * freq * (k / RATE))
    return out


def rain_loop() -> list[float]:
    duration = 3.0
    raw = periodic_noise(duration, 41, None)
    total = len(raw)
    out = [0.0] * total
    hp = 0.0
    for i in range(total):
        x = raw[i]
        hp += 0.35 * (x - hp)
        hiss = x - hp
        t = i / RATE
        swell = 0.72 + 0.28 * math.sin(2.0 * math.pi * (2.0 / duration) * t)
        out[i] = (raw[i] * 0.45 + hiss * 1.1) * swell
    rng = random.Random(47)
    for _ in range(44):
        center = rng.uniform(0.1, duration - 0.1)
        length = rng.uniform(0.008, 0.02)
        amp = rng.uniform(0.07, 0.2)
        count = max(1, int(length * RATE))
        start = int(center * RATE)
        for k in range(count):
            env = math.sin(math.pi * k / count) ** 2
            idx = (start + k) % total
            out[idx] += amp * env * rng.uniform(-1.0, 1.0)
    return out


def snow_loop() -> list[float]:
    duration = 4.0
    raw = periodic_noise(duration, 53, None)
    total = len(raw)
    out = [0.0] * total
    low = 0.0
    low2 = 0.0
    for i in range(total):
        low += 0.045 * (raw[i] - low)
        low2 += 0.01 * (raw[i] - low2)
        t = i / RATE
        swell = 0.62 + 0.38 * math.sin(2.0 * math.pi * (1.0 / duration) * t)
        out[i] = (low * 1.8 + low2 * 3.2) * swell
    return out


def splash() -> list[float]:
    rng = random.Random(9)
    duration = 0.55
    total = int(RATE * duration)
    out = [0.0] * total
    lowpass = 0.0
    for i in range(total):
        t = i / RATE
        env = min(1.0, t / 0.012) * math.exp(-t * 7.0)
        noise = rng.uniform(-1.0, 1.0)
        lowpass += 0.28 * (noise - lowpass)
        out[i] = (lowpass * 1.3 + 0.7 * noise * max(0.0, 1.0 - t * 3.5)) * env
        out[i] += 0.45 * math.sin(2.0 * math.pi * 165.0 * t) * math.exp(-t * 16.0)
    return out


def thud() -> list[float]:
    rng = random.Random(13)
    duration = 0.42
    total = int(RATE * duration)
    out = [0.0] * total
    for i in range(total):
        t = i / RATE
        body = math.sin(2.0 * math.pi * (72.0 - 26.0 * t) * t) * math.exp(-t * 11.0)
        click = rng.uniform(-1.0, 1.0) * math.exp(-t * 70.0) * 0.5
        out[i] = body + click
    return out


def bump() -> list[float]:
    rng = random.Random(19)
    duration = 0.3
    total = int(RATE * duration)
    out = [0.0] * total
    for i in range(total):
        t = i / RATE
        out[i] = 0.7 * math.sin(2.0 * math.pi * 96.0 * t) * math.exp(-t * 18.0)
        out[i] += 0.4 * rng.uniform(-1.0, 1.0) * math.exp(-t * 45.0)
    return out


def metal() -> list[float]:
    duration = 0.62
    total = int(RATE * duration)
    partials = [(392.0, 0.8, 9.0), (661.0, 0.6, 11.0), (1043.0, 0.5, 14.0), (1588.0, 0.35, 18.0), (2311.0, 0.22, 22.0)]
    out = [0.0] * total
    for i in range(total):
        t = i / RATE
        value = 0.0
        for freq, amp, decay in partials:
            value += amp * math.sin(2.0 * math.pi * freq * t) * math.exp(-t * decay)
        out[i] = value + 0.3 * math.sin(2.0 * math.pi * 110.0 * t) * math.exp(-t * 30.0)
    return out


def click() -> list[float]:
    duration = 0.07
    total = int(RATE * duration)
    return [math.sin(2.0 * math.pi * 1250.0 * i / RATE) * math.exp(-(i / RATE) * 90.0) for i in range(total)]


def main() -> None:
    write_wav("engine_loop", engine_loop(), 0.7)
    write_wav("skid_loop", skid_loop(), 0.6)
    write_wav("wind_loop", wind_loop(), 0.55)
    write_wav("gravel_loop", gravel_loop(), 0.5)
    write_wav("ambient_loop", ambient_loop(), 0.55)
    write_wav("rain_loop", rain_loop(), 0.5)
    write_wav("snow_loop", snow_loop(), 0.45)
    write_wav("splash", splash(), 0.8)
    write_wav("thud", thud(), 0.85)
    write_wav("bump", bump(), 0.8)
    write_wav("metal", metal(), 0.8)
    write_wav("click", click(), 0.6)
    names = ["engine_loop", "skid_loop", "wind_loop", "gravel_loop", "ambient_loop", "rain_loop", "snow_loop", "splash", "thud", "bump", "metal", "click"]
    print(f"open drive audio: wrote {len(names)} wav files to {OUT}")


if __name__ == "__main__":
    main()
