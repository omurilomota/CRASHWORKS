#!/usr/bin/env python3
"""Static CRASHWORKS acceptance checks (standard library only).

This is deliberately not a Godot parser or a rendering/browser test. Runtime
runners and a real Web export remain separate validation steps.
"""
from __future__ import annotations

import argparse
import re
import sys
import wave
from pathlib import Path


REQUIRED = [
    "scripts/art/mesh_kit.gd",
    "scripts/fx/impact_director.gd",
    "scripts/camera/camera_director.gd",
    "scripts/replay_recorder.gd",
    "scripts/ui/replay_timeline.gd",
    "scripts/configurator.gd",
    "scripts/configurator_command.gd",
    "scripts/quality_director.gd",
    "scripts/input_setup.gd",
    "scripts/tutorial.gd",
    "test/camera_runner.gd",
    "test/configurator_runner.gd",
    "test/replay_timeline_runner.gd",
    "test/contracts_runner.gd",
    "test/l10n_runner.gd",
    "test/save_migration_runner.gd",
    "test/determinism_runner.gd",
    "test/perf_budget_runner.gd",
    "tools/generate_sfx.gd",
    "README.md",
    "CHANGELOG.md",
    "AUDIT.md",
    "FEATURE_MAP.md",
    "ARCHITECTURE.md",
]

PROHIBITED = {
    "GPUParticles3D": re.compile(r"\bGPUParticles3D\s*\.new\s*\("),
    "Decal": re.compile(r"\bDecal\s*\.new\s*\("),
    "SDFGI": re.compile(r"\bSDFGI\b"),
    "VoxelGI": re.compile(r"\bVoxelGI\b"),
    "VolumetricFog": re.compile(r"\bVolumetricFog\b"),
    "ReflectionProbe": re.compile(r"\bReflectionProbe\b"),
    "AudioStreamGenerator": re.compile(r"\bAudioStreamGenerator\b"),
    "AudioEffectReverb": re.compile(r"\bAudioEffectReverb\b"),
}


def language_key_list(text: str, name: str) -> list[str]:
    match = re.search(rf"const\s+{name}\s*:\s*Dictionary\s*=\s*\{{(.*?)\n\}}", text, re.S)
    if not match:
        return []
    return re.findall(r'^\s*"([^"]+)"\s*:', match.group(1), re.M)


def language_keys(text: str, name: str) -> set[str]:
    return set(language_key_list(text, name))


def strip_comments(text: str) -> str:
    # Enough for source scans: remove line comments and block comments, while
    # retaining identifiers such as CheckerDecal (which are not Decal nodes).
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"#.*", "", text)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[1]))
    args = parser.parse_args()
    root = Path(args.root).resolve()
    failures: list[str] = []

    def check(condition: bool, message: str) -> None:
        if not condition:
            failures.append(message)

    for relative in REQUIRED:
        check((root / relative).is_file(), f"missing required file: {relative}")
    for relative in [
        "test/camera_runner.tscn", "test/configurator_runner.tscn",
        "test/replay_timeline_runner.tscn", "test/contracts_runner.tscn",
        "test/l10n_runner.tscn", "test/save_migration_runner.tscn",
        "test/determinism_runner.tscn", "test/perf_budget_runner.tscn",
    ]:
        check((root / relative).is_file(), f"missing runner scene: {relative}")
    check(not list(root.rglob("*.cs")), "C# source files are not allowed")

    source_files = list((root / "scripts").rglob("*.gd")) + list((root / "autoload").rglob("*.gd")) + list((root / "tools").rglob("*.gd"))
    for path in source_files:
        text = strip_comments(path.read_text(encoding="utf-8"))
        for name, pattern in PROHIBITED.items():
            check(not pattern.search(text), f"prohibited {name} in {path.relative_to(root)}")

    l10n_path = root / "autoload/l10n.gd"
    if l10n_path.is_file():
        text = l10n_path.read_text(encoding="utf-8")
        en_list = language_key_list(text, "EN")
        pt_list = language_key_list(text, "PT")
        en = set(en_list)
        pt = set(pt_list)
        check(bool(en) and en == pt, f"EN/PT-BR parity failed (EN={len(en)}, PT={len(pt)})")
        check(len(en_list) == len(en), "duplicate EN localization keys")
        check(len(pt_list) == len(pt), "duplicate PT-BR localization keys")
        check(len(en) >= 200, "localization table is unexpectedly small")

    audio_dir = root / "audio"
    wavs = sorted(audio_dir.glob("*.wav"))
    check(len(wavs) == 18, f"expected 18 WAV files, found {len(wavs)}")
    for path in wavs:
        try:
            with wave.open(str(path), "rb") as wav:
                check(wav.getnchannels() == 1, f"WAV is not mono: {path.name}")
                check(wav.getsampwidth() == 2, f"WAV is not 16-bit PCM: {path.name}")
                check(wav.getframerate() == 22050, f"WAV rate is not 22050 Hz: {path.name}")
                check(wav.getnframes() > 0, f"WAV is empty: {path.name}")
        except (wave.Error, EOFError) as exc:
            failures.append(f"invalid WAV {path.name}: {exc}")
    audio_manager = root / "autoload/audio_manager.gd"
    if audio_manager.is_file():
        text = audio_manager.read_text(encoding="utf-8")
        block = re.search(r"const\s+SFX_FILES\s*:\s*Dictionary\s*=\s*\{(.*?)\n\}", text, re.S)
        sfx_paths = re.findall(r'"(res://audio/[^"]+\.wav)"', block.group(1)) if block else []
        check(len(sfx_paths) == 17, f"expected 17 SFX mappings plus ambient, found {len(sfx_paths)}")
        for mapped in sfx_paths:
            check((root / mapped.removeprefix("res://")).is_file(), f"missing mapped audio: {mapped}")
    generator = root / "tools/generate_sfx.gd"
    if generator.is_file():
        check(len(re.findall(r'_save_wav\("', generator.read_text(encoding="utf-8"))) == 18, "generator does not emit 18 WAVs")

    project = (root / "project.godot").read_text(encoding="utf-8") if (root / "project.godot").is_file() else ""
    check("gl_compatibility" in project, "Compatibility renderer is not configured")
    check("physics_ticks_per_second=60" in project, "physics tick rate is not explicitly 60 Hz")
    export_presets = (root / "export_presets.cfg").read_text(encoding="utf-8") if (root / "export_presets.cfg").is_file() else ""
    check("variant/thread_support=false" in export_presets, "Web export is not single-threaded")

    print(f"STATIC_FILES={len(source_files)} WAVS={len(wavs)}")
    print("DRAW_CALLS=not_measured_by_static_validation")
    print("export web NÃO validado")
    for failure in failures:
        print("VALIDATE_FAIL:", failure, file=sys.stderr)
    print("VALIDATE_FAILURES=", len(failures))
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
