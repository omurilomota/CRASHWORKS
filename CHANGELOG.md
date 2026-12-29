# CHANGELOG

## PROMPT v0.3 — implementação em andamento

### M1 — Procedural art and localized damage
- Added cached `MeshKit` geometry/textures, distinct Buggy/Van/Truck silhouettes, robot details, obstacle/environment upgrades and MultiMesh brick walls.
- Replaced global-only crumple with per-panel `INTACT`/`DENTED`/`DESTROYED` damage and seeded part breaks.
- **Validation:** static analyzer only; Godot runtime, rendering and chamber draw-call measurement are pending.

### M2 — Pooled impact direction and audio
- Added pooled CPUParticles/quad effects, trauma/FOV/letterbox/skids and event callbacks.
- Extended `tools/generate_sfx.gd` and `AudioManager` to 17 SFX plus ambient (18 WAVs total).
- **Validation:** WAV generation/import and runtime audio tests are pending.

### M3 — CameraDirector
- Added orbit/close/chase/hood/cockpit/wheel/side/top/free/photo modes, auto cuts, anti-clip, gestures and photo capture while preserving the original camera API and floor picking.
- **Validation:** `camera_runner` has not run in Godot yet.

### M4 — Replay 2.0
- Added fixed-step event/trauma/speed recording, stable ID caches, colored timeline markers, play/pause, A/B loop, exact 1/60 frame-step, 0.05–2.0 speed and replay yaw override.
- **Validation:** `replay_timeline_runner` has not run in Godot yet.

### M5 — Configurator, simulation and history
- Added exact km/h inverse, snap/rotation/duplicate/delete/undo/redo/presets/randomize, simulation pause/frame-step/time-scale, save v2 migration, in-memory thumbnails and three-replay ring, comparison/favorite/setup export.
- **Validation:** `configurator_runner` and `save_migration_runner` have not run in Godot yet.

### M6 — Contracts, cosmetics, Zen, daily and tutorial
- Expanded to six contracts, two functional garage cosmetics, Zen stats, date-seeded daily challenge and dismissible contextual tutorial.
- **Validation:** `contracts_runner` and `l10n_runner` have not run in Godot yet.

### M7 — Settings, accessibility and performance
- Added persistent settings, EN/PT-BR parity, keyboard/gamepad/touch input, F3 telemetry, auto-quality and body/debris budget enforcement.
- **Validation:** `perf_budget_runner` and real device/Web checks are pending.

### M8 — Runners, validation and documentation
- Added eight requested runners/scenes and `tools/validate.py`; documentation and verified-vs-unverified reporting are being maintained.
- **Web:** `export web NÃO validado`.
