#!/usr/bin/env python3
"""Builds OPEN DRIVE's WAV sound set.

The engine loop and impact samples are synthesised procedurally (no external
source). The remaining sounds are cut, resampled, normalised and (for loops)
crossfaded from real CC0 / CC-BY recordings catalogued in CREDITS.md. Source
files are downloaded on first run into a local cache (override with
OPEN_DRIVE_AUDIO_SRC) so later runs work offline. Requires numpy and
soundfile (``pip install numpy soundfile``); the game itself only loads the
committed 22.05 kHz mono 16-bit WAVs:

    python tools/generate_audio.py                 # rebuild the whole set
    python tools/generate_audio.py engine_loop thud bump metal
"""
from __future__ import annotations

import os
import sys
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
    "skid": ("https://opengameart.org/sites/default/files/tires_squal_loop.wav", "tires_squal_loop.wav"),
    "wind_zip": ("https://opengameart.org/sites/default/files/wind.zip", "wind.zip"),
    "gravel": ("https://cdn.freesound.org/previews/341/341069_3366749-hq.mp3", "gravel_road_341069.mp3"),
    "water_zip": ("https://opengameart.org/sites/default/files/water-splash-slime-sfx.zip", "water-splash-slime-sfx.zip"),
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


def band_limit(data: np.ndarray, low_hz: float, high_hz: float) -> np.ndarray:
    """Circular smooth band gate: keeps loops periodic and one-shots clean."""
    n = len(data)
    spectrum = np.fft.rfft(data)
    freqs = np.fft.rfftfreq(n, 1.0 / RATE)
    gate = np.ones_like(freqs)
    if low_hz > 0.0:
        width = max(low_hz * 0.35, 1.0)
        gate *= np.clip((freqs - (low_hz - width)) / (2.0 * width), 0.0, 1.0)
    if high_hz > 0.0:
        width = max(high_hz * 0.18, 1.0)
        gate *= np.clip(((high_hz + width) - freqs) / (2.0 * width), 0.0, 1.0)
    gate = gate * gate * (3.0 - 2.0 * gate)
    return np.fft.irfft(spectrum * gate, n=n).astype(np.float32)


def synth_engine(seconds: float = 2.0, f0: float = 80.0, peak: float = 0.80) -> np.ndarray:
    """Seamless engine loop: exhaust harmonic stack + firing-pulsed growl + rasp."""
    n = int(round(seconds * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    theta = 2.0 * np.pi * f0 * t
    rng = np.random.default_rng(9107)
    body = np.zeros(n, dtype=np.float64)
    for h in range(1, 41):
        formant = (
            np.exp(-(((h - 2.1) / 2.3) ** 2))
            + 0.52 * np.exp(-(((h - 6.6) / 3.4) ** 2))
            + 0.20 * np.exp(-(((h - 13.5) / 5.5) ** 2))
        )
        amp = formant / (h ** 0.62)
        cycles = 1 + (h % 4)
        phase0 = rng.uniform(0.0, np.pi)
        wobble = 1.0 + 0.09 * np.sin(2.0 * np.pi * cycles * t / seconds + rng.uniform(0.0, 2.0 * np.pi))
        body += amp * wobble * np.sin(
            h * theta + phase0 + 0.28 * np.sin(2.0 * np.pi * (cycles + 1) * t / seconds + h * 0.7)
        )
    lope = 0.5 + 0.5 * np.sin(0.5 * theta + 0.35)
    body = (body + 0.34 * np.sin(0.5 * theta + 0.9)) * (0.70 + 0.30 * lope)
    pulse = (0.5 + 0.5 * np.sin(theta - 1.0)) ** 2.2
    growl = band_limit(rng.standard_normal(n).astype(np.float32), 160.0, 1350.0)
    growl = growl * (0.22 + 0.78 * pulse) * (0.82 + 0.18 * lope)
    rasp_gate = np.clip(np.sin(theta + 0.25), 0.0, 1.0) ** 3
    rasp = band_limit(rng.standard_normal(n).astype(np.float32), 1100.0, 4600.0)
    rasp = rasp * (0.12 + 0.88 * rasp_gate)
    out = body / max(float(np.max(np.abs(body))), 1e-9)
    out += 0.62 * growl / max(float(np.max(np.abs(growl))), 1e-9)
    out += 0.22 * rasp / max(float(np.max(np.abs(rasp))), 1e-9)
    out = np.tanh(out * 1.45)
    return normalize(out.astype(np.float32), peak)


def synth_impact(
    seconds: float,
    seed: int,
    low_start: float,
    low_end: float,
    boom_decay: float,
    crack_level: float,
    crunch_level: float,
    brightness_hz: float,
    peak: float,
) -> np.ndarray:
    """Short damped body thud + plastic/metal crack, no sustained bell ring."""
    n = int(round(seconds * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    rng = np.random.default_rng(seed)
    freq = low_end + (low_start - low_end) * np.exp(-t / 0.045)
    phase = 2.0 * np.pi * np.cumsum(freq) / RATE
    boom_env = (1.0 - np.exp(-t / 0.0018)) * np.exp(-t / boom_decay)
    boom_noise = band_limit(rng.standard_normal(n).astype(np.float32), 45.0, 260.0)
    boom = np.sin(phase) * boom_env + 0.30 * np.sin(2.0 * phase + 0.6) * np.exp(-t / (boom_decay * 0.45))
    boom = boom + 0.75 * boom_noise * boom_env
    boom = boom / max(float(np.max(np.abs(boom))), 1e-9)
    panel = band_limit(rng.standard_normal(n).astype(np.float32), 70.0, 620.0)
    panel = panel * (boom_env * 0.55 + 0.45 * np.exp(-t / 0.05))
    out = boom + 0.85 * panel / max(float(np.max(np.abs(panel))), 1e-9)
    onset = int(0.0015 * RATE)
    crack_env = np.zeros(n)
    crack_env[onset:] = np.exp(-(t[: n - onset]) / 0.012)
    crack = band_limit(rng.standard_normal(n).astype(np.float32), 450.0, brightness_hz * 1.6)
    crack = crack * crack_env
    out += crack_level * crack / max(float(np.max(np.abs(crack))), 1e-9)
    if crunch_level > 0.0:
        crunch = np.zeros(n, dtype=np.float64)
        modes = [
            (rng.uniform(380.0, 520.0), 0.026, 1.0),
            (rng.uniform(720.0, 940.0), 0.020, 0.8),
            (rng.uniform(1300.0, 1800.0), 0.012, 0.55),
            (rng.uniform(2300.0, 3100.0), 0.008, 0.35),
        ]
        for fc, decay, amp in modes:
            am = 0.55 + 0.45 * np.sin(2.0 * np.pi * rng.uniform(38.0, 90.0) * t + rng.uniform(0.0, 2.0 * np.pi))
            crunch += amp * np.sin(2.0 * np.pi * fc * t + rng.uniform(0.0, 2.0 * np.pi)) * np.exp(-t / decay) * am
        crunch *= np.clip(t / 0.003, 0.0, 1.0)
        out += crunch_level * crunch / max(float(np.max(np.abs(crunch))), 1e-9)
    rattle_gate = 0.35 + 0.65 * np.clip(
        0.5 + 0.5 * np.sin(2.0 * np.pi * rng.uniform(24.0, 41.0) * t + rng.uniform(0.0, 2.0 * np.pi)), 0.0, 1.0
    ) ** 2
    rattle = band_limit(rng.standard_normal(n).astype(np.float32), 180.0, brightness_hz)
    rattle = rattle * np.exp(-t / 0.06) * rattle_gate
    out += 0.35 * rattle / max(float(np.max(np.abs(rattle))), 1e-9)
    out = band_limit(out.astype(np.float32), 0.0, brightness_hz)
    out = np.tanh(out * 1.35) - float(np.mean(np.tanh(out * 1.35))) * 0.6
    fade_in = max(1, int(0.0008 * RATE))
    out[:fade_in] *= np.linspace(0.0, 1.0, fade_in, dtype=np.float32)
    fade_out = int(0.04 * RATE)
    out[-fade_out:] *= np.linspace(1.0, 0.0, fade_out, dtype=np.float32)
    return normalize(out.astype(np.float32), peak)


def write_wav(name: str, samples: np.ndarray) -> None:
    pcm = np.clip(samples, -1.0, 1.0)
    data = np.round(pcm * 32767.0).astype("<i2").tobytes()
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(data)


def build(selected: set[str] | None = None) -> dict[str, np.ndarray]:
    def want(name: str) -> bool:
        return selected is None or name in selected

    clips: dict[str, np.ndarray] = {}
    if want("engine_loop"):
        clips["engine_loop"] = synth_engine()
    if want("thud"):
        clips["thud"] = synth_impact(0.50, 101, 118.0, 50.0, 0.062, 1.10, 0.35, 2400.0, 0.90)
    if want("bump"):
        clips["bump"] = synth_impact(0.26, 202, 150.0, 72.0, 0.038, 0.95, 0.20, 2800.0, 0.88)
    if want("metal"):
        clips["metal"] = synth_impact(0.42, 303, 132.0, 58.0, 0.042, 1.50, 1.00, 4500.0, 0.88)
    if want("skid_loop"):
        skid, skid_rate = load(fetch("skid"))
        clips["skid_loop"] = loopify(resample(skid, skid_rate), 2.0, 0.25, 0.75)
    wind: np.ndarray | None = None
    soft_wind: np.ndarray | None = None
    if want("wind_loop") or want("ambient_loop") or want("snow_loop"):
        raw_wind, wind_rate = load(member("wind_zip", "Wind.ogg"))
        wind = resample(raw_wind, wind_rate)
        raw_soft, soft_rate = load(member("wind_zip", "Wind2.ogg"))
        soft_wind = lowpass(resample(raw_soft, soft_rate), RATE, 380.0)
    if want("wind_loop"):
        clips["wind_loop"] = loopify(wind, 3.0, 0.40, 0.55)
    if want("ambient_loop"):
        ambience = lowpass(lowpass(soft_wind, RATE, 700.0), RATE, 400.0)
        clips["ambient_loop"] = loopify(ambience, 6.0, 0.60, 0.38)
    if want("snow_loop"):
        clips["snow_loop"] = loopify(soft_wind, 3.0, 0.50, 0.50)
    if want("gravel_loop"):
        gravel, gravel_rate = load(fetch("gravel"))
        gravel = resample(gravel[int(0.15 * gravel_rate) :], gravel_rate)
        clips["gravel_loop"] = loopify(gravel, 2.5, 0.20, 0.70)
    if want("rain_loop"):
        rain, rain_rate = load(member("water_zip", "loop_rain.ogg"))
        clips["rain_loop"] = loopify(resample(rain, rain_rate), 3.5, 0.30, 0.65)
    if want("splash"):
        splash, splash_rate = load(member("water_zip", "splash_08.ogg"))
        clips["splash"] = one_shot(splash, splash_rate, 0.60, 0.85)
    if want("click"):
        click, click_rate = load(member("interface_zip", "click_001.ogg"))
        clips["click"] = one_shot(click, click_rate, 0.12, 0.80)
    return clips


def main() -> None:
    selected = {name.removesuffix(".wav") for name in sys.argv[1:]}
    clips = build(selected or None)
    for name, samples in clips.items():
        write_wav(name, samples)
    total = sum((OUT / f"{name}.wav").stat().st_size for name in clips)
    print(f"open drive audio: wrote {len(clips)} wav files to {OUT} ({total // 1024} KB)")


if __name__ == "__main__":
    main()
