#!/usr/bin/env python3
"""Builds OPEN DRIVE's WAV sound set from recorded CC0 / CC-BY sources.

Every sound in audio/ is cut, resampled, normalised and (for loops) crossfaded
from a real recording catalogued in CREDITS.md. Source files are downloaded on
first run into a local cache (override with OPEN_DRIVE_AUDIO_SRC) so later runs
work offline. Requires numpy and soundfile (``pip install numpy soundfile``);
the game itself only loads the committed 22.05 kHz mono 16-bit WAVs:

    python tools/generate_audio.py
"""
from __future__ import annotations

import io
import os
import urllib.request
import wave
import zipfile
from pathlib import Path

import numpy as np
import soundfile as sf

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "audio"
CACHE = Path(os.environ.get("OPEN_DRIVE_AUDIO_SRC", Path.home() / ".cache" / "open_drive_audio"))
USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) OpenDriveAudioBuild/1.0"

SOURCES: dict[str, tuple[str, str]] = {
    "engine": ("https://opengameart.org/sites/default/files/loop_2_0.wav", "loop_2.wav"),
    "skid": ("https://opengameart.org/sites/default/files/tires_squal_loop.wav", "tires_squal_loop.wav"),
    "wind_zip": ("https://opengameart.org/sites/default/files/wind.zip", "wind.zip"),
    "gravel": ("https://cdn.freesound.org/previews/341/341069_3366749-hq.mp3", "gravel_road_341069.mp3"),
    "ambient": ("https://opengameart.org/sites/default/files/park_ambience_birds.wav", "park_ambience_birds.wav"),
    "water_zip": ("https://opengameart.org/sites/default/files/water-splash-slime-sfx.zip", "water-splash-slime-sfx.zip"),
    "impact_zip": (
        "https://raw.githubusercontent.com/mge372585-png/kenney-audio-packs/HEAD/kenney_impact-sounds.zip",
        "kenney_impact-sounds.zip",
    ),
    "interface_zip": (
        "https://raw.githubusercontent.com/mge372585-png/kenney-audio-packs/HEAD/kenney_interface-sounds.zip",
        "kenney_interface-sounds.zip",
    ),
}


def fetch(name: str) -> Path:
    url, filename = SOURCES[name]
    CACHE.mkdir(parents=True, exist_ok=True)
    target = CACHE / filename
    if target.is_file() and target.stat().st_size > 1024:
        return target
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        target.write_bytes(response.read())
    return target


def member(archive: str, name: str) -> Path:
    """Extracts one member of a cached zip next to it and returns its path."""
    zip_path = fetch(archive)
    target = zip_path.parent / f"{zip_path.stem}_{Path(name).name}"
    if not target.is_file():
        with zipfile.ZipFile(zip_path) as handle:
            matches = [n for n in handle.namelist() if n.endswith(name)]
            if not matches:
                raise FileNotFoundError(f"{name} not in {zip_path.name}")
            target.write_bytes(handle.read(matches[0]))
    return target


def load(path: Path) -> tuple[np.ndarray, int]:
    data, rate = sf.read(str(path), dtype="float32")
    if data.ndim > 1:
        data = data.mean(axis=1)
    return data, rate


def lowpass(data: np.ndarray, rate: int, cutoff_hz: float, taps: int = 127) -> np.ndarray:
    n = np.arange(taps) - (taps - 1) / 2.0
    cutoff = cutoff_hz / rate
    kernel = 2.0 * cutoff * np.sinc(2.0 * cutoff * n) * np.hamming(taps)
    kernel /= kernel.sum()
    return np.convolve(data, kernel, mode="same").astype(np.float32)


def resample(data: np.ndarray, rate: int, target_rate: int = RATE) -> np.ndarray:
    if rate == target_rate:
        return data
    if target_rate < rate:
        data = lowpass(data, rate, target_rate * 0.45)
    count = int(round(len(data) * target_rate / rate))
    positions = np.arange(count) * (rate / target_rate)
    return np.interp(positions, np.arange(len(data)), data).astype(np.float32)


def tile(data: np.ndarray, total: int, fade: int) -> np.ndarray:
    """Repeats a loopable clip with equal-power-free linear crossfades."""
    step = max(1, len(data) - fade)
    out = np.zeros(total + fade, dtype=np.float32)
    k = 0
    while k * step < total + fade:
        chunk = data.copy()
        chunk[:fade] *= np.linspace(0.0, 1.0, fade, dtype=np.float32)
        chunk[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)
        start = k * step
        end = min(start + len(chunk), len(out))
        out[start:end] += chunk[: end - start]
        k += 1
    return out[: total + fade]


def loopify(data: np.ndarray, seconds: float, fade_s: float, peak: float) -> np.ndarray:
    length = int(round(seconds * RATE))
    fade = int(round(fade_s * RATE))
    tail = tile(data, length, fade)
    out = tail[:length].copy()
    ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
    out[:fade] = tail[:fade] * ramp + tail[length : length + fade] * (1.0 - ramp)
    return normalize(out, peak)


def normalize(data: np.ndarray, peak: float) -> np.ndarray:
    top = float(np.max(np.abs(data)))
    return data * (peak / max(top, 1e-9))


def trim(data: np.ndarray, threshold: float = 0.004) -> np.ndarray:
    loud = np.flatnonzero(np.abs(data) > threshold * float(np.max(np.abs(data))))
    if loud.size == 0:
        return data
    start = max(0, int(loud[0]) - int(0.003 * RATE))
    end = min(len(data), int(loud[-1]) + int(0.04 * RATE))
    return data[start:end]


def one_shot(data: np.ndarray, rate: int, seconds: float, peak: float) -> np.ndarray:
    mono = resample(data, rate)
    if len(mono) > int(seconds * RATE):
        mono = mono[: int(seconds * RATE)]
    mono = trim(mono)
    fade_in = min(len(mono) // 8, int(0.002 * RATE))
    fade_out = min(len(mono) // 2, int(0.02 * RATE))
    mono[:fade_in] *= np.linspace(0.0, 1.0, fade_in, dtype=np.float32)
    mono[-fade_out:] *= np.linspace(1.0, 0.0, fade_out, dtype=np.float32)
    return normalize(mono, peak)


def write_wav(name: str, samples: np.ndarray) -> None:
    pcm = np.clip(samples, -1.0, 1.0)
    data = np.round(pcm * 32767.0).astype("<i2").tobytes()
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(data)


def build() -> dict[str, np.ndarray]:
    engine, engine_rate = load(fetch("engine"))
    engine = resample(engine, engine_rate)
    wind, wind_rate = load(member("wind_zip", "Wind.ogg"))
    wind = resample(wind, wind_rate)
    soft_wind, soft_wind_rate = load(member("wind_zip", "Wind2.ogg"))
    soft_wind = lowpass(resample(soft_wind, soft_wind_rate), RATE, 380.0)
    gravel, gravel_rate = load(fetch("gravel"))
    gravel = resample(gravel[int(0.15 * gravel_rate) :], gravel_rate)
    ambience, ambience_rate = load(fetch("ambient"))
    ambience = ambience[int(345.0 * ambience_rate) :]
    ambience = resample(ambience, ambience_rate)
    rain, rain_rate = load(member("water_zip", "loop_rain.ogg"))
    rain = resample(rain, rain_rate)
    splash, splash_rate = load(member("water_zip", "splash_08.ogg"))
    skid, skid_rate = load(fetch("skid"))
    skid = resample(skid, skid_rate)
    thud, thud_rate = load(member("impact_zip", "impactSoft_heavy_000.ogg"))
    bump, bump_rate = load(member("impact_zip", "impactWood_medium_000.ogg"))
    metal, metal_rate = load(member("impact_zip", "impactMetal_medium_000.ogg"))
    click, click_rate = load(member("interface_zip", "click_001.ogg"))

    return {
        "engine_loop": loopify(engine, 2.0, 0.10, 0.80),
        "skid_loop": loopify(skid, 2.0, 0.25, 0.75),
        "wind_loop": loopify(wind, 3.0, 0.40, 0.55),
        "gravel_loop": loopify(gravel, 2.5, 0.20, 0.70),
        "ambient_loop": loopify(ambience, 6.0, 0.75, 0.55),
        "rain_loop": loopify(rain, 3.5, 0.30, 0.65),
        "snow_loop": loopify(soft_wind, 3.0, 0.50, 0.50),
        "splash": one_shot(splash, splash_rate, 0.60, 0.85),
        "thud": one_shot(thud, thud_rate, 0.50, 0.90),
        "bump": one_shot(bump, bump_rate, 0.33, 0.88),
        "metal": one_shot(metal, metal_rate, 0.30, 0.88),
        "click": one_shot(click, click_rate, 0.12, 0.80),
    }


def main() -> None:
    clips = build()
    for name, samples in clips.items():
        write_wav(name, samples)
    total = sum((OUT / f"{name}.wav").stat().st_size for name in clips)
    print(f"open drive audio: wrote {len(clips)} wav files to {OUT} ({total // 1024} KB)")


if __name__ == "__main__":
    main()
