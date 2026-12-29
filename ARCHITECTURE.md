# ARCHITECTURE — CRASHWORKS

## Process and contracts

- Godot 4.8 typed GDScript, GL Compatibility, single-threaded Web target. No C#.
- `main.gd` owns `Phase { LAB, RUN, REPLAY, REPORT, PAUSED }` and the existing HUD action protocol. Physics moves bodies in `_physics_process`; presentation, scrub and camera updates are in `_process`.
- `restart_run()` replaces `LabWorld` and the viewport's `World3D`, then reconnects the configurator and impact signal. This gives each run a fresh physics space instead of inheriting solver/broadphase history from the previous run.
- `LabWorld` owns the chamber, physics groups (`crash_body`, `replay_body`, `replay_prop`, `obstacles`), snapshots, metrics and public camera delegations. Physics changes from callbacks are deferred where required.
- `GameState` is the only persistent progression/settings store. Save v2 is additive to v1. Thumbnails and replay frames are memory-only and are stripped before JSON serialization.
- `AudioManager` plays imported `AudioStreamWAV` resources on SFX/UI/Ambient buses. `tools/generate_sfx.gd` is editor-only synthesis; runtime has no generator, reverb or Doppler.
- `ThemeFactory` retains the palette/helpers and now provides focus/44 px accessibility and an optional high-contrast theme. `L10n.tr_text` retains EN/PT-BR lookup and fallback.

## Procedural art and effects

`MeshKit` caches geometry and textures by deterministic geometry/material keys. Vehicle panels keep their base meshes and localized damage state; dent variants are quantized and bounded. Brick walls use MultiMesh. ImpactDirector allocates particle/quad pools during setup, not per impact. CPUParticles only; no GPUParticles, Decal, SDFGI, VoxelGI, volumetric fog or ReflectionProbe.

## Replay data flow

1. `ReplayRecorder` captures fixed 1/60 s transforms, prop visibility, events, trauma and chassis speed, capped at 1800 frames.
2. Stable procedural replay IDs are assigned from sorted node paths so rebuilding a chamber does not invalidate ID→body caches. `sample()` remains a binary search.
3. `LabWorld.apply_replay_frame()` applies cached transforms/visibility and trauma. `reset_replay_events()` and `dispatch_replay_events()` keep scrub silent while playback/frame-step can synchronize events.
4. The timeline emits the existing `seek_requested` action. Main owns play/pause, A/B loop, exact frame-step, 0.05–2.0 speed and camera yaw override.
5. History stores at most three in-memory replay buffers. Save JSON contains metrics/setup only.

## Configuration and simulation

`ConfiguratorCommand` executes and undoes commands against stable obstacle UIDs. Placement, clear, move, rotate, duplicate, delete and randomize share the world API. Initial layout obstacles are not player-owned; only player obstacles count toward the cap of 8. Snap is 0.5 m and rotation is 15°. Launch power and displayed km/h use the same inverse formula, including vehicle power and upgrades.

## Content and performance

`ContractBook` defines six sequential contracts evaluated from CrashMetrics. GameState owns Zen/daily statistics, two garage cosmetics and persisted tutorial dismissal. `QualityDirector` chooses auto tiers using hysteresis over FPS, draw calls and active bodies; `LabWorld` enforces the 70-body budget and debris tiers 36/24/14 with pool cap 60. `DebugOverlay` retains F3 and adds phase/camera/particles/frame-time telemetry. `stress.gd` deliberately exceeds the normal budget for device measurement.

## Validation boundaries

Static analysis is not Godot parse/runtime validation. Each runner prints its own failure count and exit code. Draw calls require a renderer that reports them; headless zero is recorded as not measured. Web export and real Chrome/Edge/Firefox audio/touch/resize/FPS/draw/payload checks remain separate and are **not validated** until officially performed.
