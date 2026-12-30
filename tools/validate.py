#!/usr/bin/env python3
"""Static acceptance checks for OPEN DRIVE (standard library only).

These checks support the real runners, windowed capture and browser validation;
they never replace them. Run: python tools/validate.py
"""
from __future__ import annotations

import re
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

REQUIRED = [
    "project.godot",
    "export_presets.cfg",
    "default_bus_layout.tres",
    "scenes/main.tscn",
    "scenes/car.tscn",
    "autoload/settings.gd",
    "autoload/l10n.gd",
    "autoload/audio_manager.gd",
    "autoload/debug_overlay.gd",
    "scripts/main.gd",
    "scripts/drive/car.gd",
    "scripts/drive/car_model.gd",
    "scripts/camera/chase_camera.gd",
    "scripts/world/world.gd",
    "scripts/world/atmosphere.gd",
    "scripts/world/color_grade.gd",
    "scripts/world/color_grade.gdshader",
    "scripts/world/infinite/infinite_world.gd",
    "scripts/world/infinite/road_field.gd",
    "scripts/world/infinite/biome_field.gd",
    "scripts/world/infinite/chunk_builder.gd",
    "scripts/world/infinite/road_proxy.gd",
    "scripts/world/infinite/landmark_field.gd",
    "scripts/world/map_presets.gd",
    "scripts/drive/artist_kit.gd",
    "scripts/drive/speed_score.gd",
    "scripts/world/infinite/terrain_snow.gdshader",
    "scripts/world/region.gd",
    "scripts/drive/car_kit.gd",
    "models/cars/kenney/sedan-sports.glb",
    "models/cars/kenney/hatchback-sports.glb",
    "models/cars/kenney/van.glb",
    "models/cars/kenney/truck.glb",
    "models/cars/kenney/License.txt",
    "scripts/drive/damage.gd",
    "scripts/drive/drift_score.gd",
    "scripts/traffic/traffic_system.gd",
    "scripts/world/props.gd",
    "scripts/world/infinite_field.gd",
    "scripts/fx/drive_fx.gd",
    "scripts/weather/weather_system.gd",
    "scripts/ui/hud.gd",
    "scripts/ui/race_gauge.gd",
    "scripts/ui/pause_menu.gd",
    "scripts/ui/start_menu.gd",
    "scripts/art/mesh_kit.gd",
    "scripts/art/mesh_merge.gd",
    "test/car_runner.gd",
    "test/car_model_runner.gd",
    "test/car_showcase_runner.gd",
    "test/world_runner.gd",
    "test/infinite_world_runner.gd",
    "test/infinite_world_runner.tscn",
    "test/infinite_probe_runner.gd",
    "test/infinite_probe_runner.tscn",
    "test/drive_runner.gd",
    "test/props_runner.gd",
    "test/audio_runner.gd",
    "test/atmosphere_runner.gd",
    "test/atmosphere_runner.tscn",
    "test/atmosphere_capture_runner.gd",
    "test/atmosphere_capture_runner.tscn",
    "test/weather_runner.gd",
    "test/weather_runner.tscn",
    "test/region_runner.gd",
    "test/region_runner.tscn",
    "test/car_styles_runner.gd",
    "test/car_styles_runner.tscn",
    "test/traffic_runner.gd",
    "test/traffic_runner.tscn",
    "test/physics_runner.gd",
    "test/physics_runner.tscn",
    "test/damage_runner.gd",
    "test/damage_runner.tscn",
    "test/drift_runner.gd",
    "test/drift_runner.tscn",
    "test/landmark_runner.gd",
    "test/landmark_runner.tscn",
    "test/boost_runner.gd",
    "test/boost_runner.tscn",
    "test/map_runner.gd",
    "test/map_runner.tscn",
    "test/chase_camera_runner.gd",
    "test/chase_camera_runner.tscn",
    "test/traffic_flow_runner.gd",
    "test/traffic_flow_runner.tscn",
    "test/garage_runner.gd",
    "test/garage_runner.tscn",
    "test/perf_runner.gd",
    "test/bench_infinite_headless.gd",
    "test/bench_infinite_headless.tscn",
    "test/bench_infinite_window.gd",
    "test/bench_infinite_window.tscn",
    "test/bench_infinite_capture.gd",
    "test/bench_infinite_capture.tscn",
    "test/capture_runner.gd",
    "docs/research/infinite-world.md",
    "tools/generate_audio.py",
    "tools/serve_web.py",
    "README.md",
    "VALIDATION.md",
]

REQUIRED_AUDIO = [
    "engine_loop.wav",
    "skid_loop.wav",
    "wind_loop.wav",
    "gravel_loop.wav",
    "ambient_loop.wav",
    "rain_loop.wav",
    "snow_loop.wav",
    "splash.wav",
    "thud.wav",
    "bump.wav",
    "metal.wav",
    "click.wav",
]

PROHIBITED_PATTERNS = {
    "GPUParticles3D": re.compile(r"\bGPUParticles3D\b"),
    "Decal": re.compile(r"\bDecal\b"),
    "SDFGI": re.compile(r"\bSDFGI\b"),
    "VoxelGI": re.compile(r"\bVoxelGI\b"),
    "VolumetricFog": re.compile(r"\bVolumetricFog\b"),
    "ReflectionProbe": re.compile(r"\bReflectionProbe\b"),
    "AudioStreamGenerator": re.compile(r"\bAudioStreamGenerator\b"),
    "Thread": re.compile(r"\bThread\s*\.\s*new\s*\("),
    "HTTPRequest": re.compile(r"\bHTTPRequest\b"),
}

LEGACY_TOKENS = [
    "GameState",
    "ContractBook",
    "Configurator",
    "ImpactDirector",
    "ReplayRecorder",
    "VehicleAssembly",
    "DummyRagdoll",
    "CrashMetrics",
    "LabWorld",
    "CameraDirector",
    "ThemeFactory",
    "AdsBridge",
]

failures: list[str] = []
checks: list[str] = []


def ok(label: str, condition: bool, detail: str = "") -> None:
    if condition:
        checks.append(f"PASS {label} {detail}".rstrip())
    else:
        failures.append(f"FAIL {label} {detail}".rstrip())


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def main() -> int:
    for rel in REQUIRED:
        ok(f"exists:{rel}", (ROOT / rel).is_file())

    project = read("project.godot")
    ok("main_scene", 'run/main_scene="res://scenes/main.tscn"' in project)
    ok("project_name", 'config/name="OPEN DRIVE"' in project)
    ok("godot_4_8", 'PackedStringArray("4.8", "GL Compatibility")' in project)
    ok("compatibility_renderer", 'renderer/rendering_method="gl_compatibility"' in project)
    ok("physics_60", "common/physics_ticks_per_second=60" in project)
    for name in ["Settings", "L10n", "AudioManager", "DebugOverlay"]:
        ok(f"autoload:{name}", f'{name}="*res://autoload/' in project)
    ok("no_legacy_autoloads", "GameState=" not in project and "AdsBridge=" not in project)

    preset = read("export_presets.cfg")
    ok("web_preset", 'platform="Web"' in preset)
    ok("web_single_thread", "variant/thread_support=false" in preset)
    ok("web_export_path", 'export_path="build/index.html"' in preset)
    ok("web_no_extensions", "variant/extensions_support=false" in preset)

    ok("no_csharp_files", not list(ROOT.rglob("*.cs")))
    ok("no_csproj", not list(ROOT.rglob("*.csproj")))

    scripts = list((ROOT / "scripts").rglob("*.gd")) + list((ROOT / "autoload").rglob("*.gd")) + list((ROOT / "test").rglob("*.gd"))
    ok("script_count", len(scripts) >= 15, f"count={len(scripts)}")
    typed_missing: list[str] = []
    for script in scripts:
        text = script.read_text(encoding="utf-8")
        rel = script.relative_to(ROOT).as_posix()
        for token in LEGACY_TOKENS:
            if re.search(rf"\b{token}\b", text):
                failures.append(f"FAIL legacy_token:{token} in {rel}")
        for name, pattern in PROHIBITED_PATTERNS.items():
            if pattern.search(text):
                failures.append(f"FAIL prohibited:{name} in {rel}")
        if script.parent.name != "tools" and "extends " not in text:
            typed_missing.append(rel)
    ok("scripts_have_extends", not typed_missing, ",".join(typed_missing))

    # Scene files must reference scripts that exist.
    for scene in ROOT.rglob("*.tscn"):
        text = scene.read_text(encoding="utf-8")
        for path in re.findall(r'path="res://([^"]+\.(?:gd|tscn))"', text):
            if not (ROOT / path).exists():
                failures.append(f"FAIL missing_scene_ref:{path} in {scene.name}")
    ok("scene_references", True)

    # Audio set: existing, 16-bit mono at 22.05 kHz, compact.
    total_bytes = 0
    for name in REQUIRED_AUDIO:
        path = ROOT / "audio" / name
        if not path.is_file():
            failures.append(f"FAIL audio_missing:{name}")
            continue
        total_bytes += path.stat().st_size
        with wave.open(str(path), "rb") as handle:
            ok(f"audio:{name}", handle.getnchannels() == 1 and handle.getsampwidth() == 2 and handle.getframerate() == 22050,
               f"{handle.getnframes()} frames")
    ok("audio_payload", total_bytes < 2_000_000, f"{total_bytes // 1024} KB")
    stray_audio = sorted(p.name for p in (ROOT / "audio").glob("*.wav") if p.name not in REQUIRED_AUDIO)
    ok("no_stray_audio", not stray_audio, ",".join(stray_audio))

    # Audio manager references every required file.
    audio_manager = read("autoload/audio_manager.gd")
    for name in REQUIRED_AUDIO:
        ok(f"audio_registered:{name}", name in audio_manager)

    # Runners print a failures counter and use exit codes.
    for runner in ["car_runner", "car_model_runner", "world_runner", "infinite_world_runner", "infinite_probe_runner", "drive_runner", "props_runner", "audio_runner", "atmosphere_runner", "weather_runner", "region_runner", "car_styles_runner", "traffic_runner", "physics_runner", "damage_runner", "drift_runner", "landmark_runner", "boost_runner", "map_runner", "chase_camera_runner", "traffic_flow_runner", "garage_runner", "perf_runner", "bench_infinite_headless", "bench_infinite_window"]:
        text = read(f"test/{runner}.gd")
        ok(f"runner:{runner}", "FAILURES=" in text and "quit(" in text)

    infinite_field = read("scripts/world/infinite_field.gd")
    ok("infinite_fastnoise", "FastNoiseLite" in infinite_field and "_value_noise" in infinite_field)
    ok("infinite_seam_halo", "halo" in infinite_field and "diagonal" in infinite_field)
    ok("infinite_heightmap_collider", "HeightMapShape3D" in infinite_field)
    research = read("docs/research/infinite-world.md")
    ok("infinite_research_numbers", "INFINITE_BENCH_FAILURES" in read("test/bench_infinite_headless.gd") and "fast_value_noise" in research and "HeightMapShape3D" in research)
    world_text = read("scripts/world/world.gd")
    ok("infinite_world_wired", "InfiniteWorld.new()" in world_text and "InfiniteRoadProxy.new()" in world_text and "stream_update" in world_text)
    ok("infinite_streaming_in_main", "stream_update(car.global_position, car.linear_velocity)" in read("scripts/main.gd"))
    ok("infinite_biomes_change", all(f'"{biome}"' in read("scripts/world/infinite/biome_field.gd") for biome in ["vale_sereno", "alta_montanha", "costa_dourada"]) and "biome_at(" in read("scripts/world/infinite/biome_field.gd"))
    ok("infinite_cloud_layer", "CloudInstances" in world_text and "_place_clouds" in world_text)
    snow_shader = read("scripts/world/infinite/terrain_snow.gdshader")
    car_text = read("scripts/drive/car.gd")
    ok("boost_system", "boost_amount" in car_text and "BOOST_TORQUE" in car_text and "boost_input" in car_text)
    ok("boost_hud", "RaceGauge" in read("scripts/ui/hud.gd") and "set_race(" in read("scripts/ui/hud.gd") and "set_race(" in read("scripts/main.gd"))
    ok("drive_feel", "STEER_INPUT_CURVE" in car_text and "throttle_pedal" in car_text and "ASSIST_STEER_MAX" in car_text)
    ok("camera_interpolated", "get_global_transform_interpolated" in read("scripts/camera/chase_camera.gd"))
    ok("landmarks_wired", "InfiniteLandmarkField" in read("scripts/world/infinite/chunk_builder.gd") and "InfiniteLandmarkField.new()" in read("scripts/world/infinite/infinite_world.gd"))
    ok("landmark_window_glow", "glow_energy" in read("scripts/world/atmosphere.gd") and "glow_energy" in read("scripts/world/infinite/infinite_world.gd"))
    ok("stream_travel_strip", "ahead_radius" in read("scripts/world/infinite/infinite_world.gd") and "travel" in read("scripts/world/infinite/infinite_world.gd"))
    ok("snow_terrain_shader", "snow_level" in snow_shader and "mix(" in snow_shader and "COLOR.rgb" in snow_shader and "set_wet_level" in read("scripts/world/infinite/infinite_world.gd"))
    ok("cars_use_car_kit", "CarKit" in read("scripts/drive/car_model.gd"))
    drift = read("scripts/drive/drift_score.gd")
    ok("drift_scoring", "MIN_SLIP_DEG" in drift and "multiplier" in drift and "banked.emit(" in drift)
    ok("drift_persisted", "best_drift" in read("autoload/settings.gd") and "set_best_drift" in drift)
    ok("drift_hud_wired", "set_drift" in read("scripts/ui/hud.gd") and "drift.update_state(car, delta)" in read("scripts/main.gd"))

    # Atmosphere profiles: named looks and the smooth-apply entry point.
    atmosphere = read("scripts/world/atmosphere.gd")
    ok("atmosphere_apply_api", "func apply_profile(" in atmosphere and "func cycle_profile(" in atmosphere)
    for profile in ["morning", "golden", "overcast", "dusk", "night"]:
        ok(f"atmosphere_profile:{profile}", f'"{profile}": {{' in atmosphere)
    ok("atmosphere_default_profile", "DEFAULT_PROFILE" in atmosphere and "TONE_MAPPER_ACES" in atmosphere)

    # Sourced from the approved plan: no runtime procedural audio generation.
    ok("no_audio_generator_runtime", "AudioStreamGenerator" not in "".join(read(p) for p in ["autoload/audio_manager.gd"]))

    for line in checks:
        if line.startswith("FAIL"):
            continue
    for line in checks:
        print(line)
    for line in failures:
        print(line)
    print(f"VALIDATE_FAILURES={len(failures)} (checks={len(checks)})")
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
