# FEATURE_MAP — PROMPT v0.3

| Requirement | Implementation | Runtime check |
|---|---|---|
| Cached procedural mesh kit | `scripts/art/mesh_kit.gd` | Godot import + `camera_runner`/`perf_budget_runner` |
| Buggy / Van / Truck silhouettes | `scripts/vehicle_assembly.gd`, `MeshKit` | visual chamber inspection pending |
| Localized three-state panel damage | `VehicleAssembly.panel_damage`, `PanelState` | `determinism_runner` + visual inspection pending |
| Robot/obstacle/environment upgrades | `dummy_ragdoll.gd`, `obstacle.gd`, `lab_world.gd`, `MeshKit` | smoke/workflow + visual inspection pending |
| Chamber draw calls ≤150 | static geometry/MultiMesh; measured by `perf_budget_runner` | **not measured in headless yet** |
| Pooled ImpactDirector | `scripts/fx/impact_director.gd` | workflow + stress runners pending |
| Trauma/FOV/letterbox/skids | ImpactDirector + CameraDirector | camera/workflow runners pending |
| Event-synchronized audio / 18 WAVs | `autoload/audio_manager.gd`, `tools/generate_sfx.gd`, `audio/` | generation/import/audio runner pending |
| Camera modes and auto-director | `scripts/camera/camera_director.gd` | `camera_runner` pending |
| Public camera API and floor picking | `LabWorld` delegations + `main._pointer_on_floor` | `camera_runner`/`workflow_runner` pending |
| Replay events/trauma/speed and ID cache | `replay_recorder.gd`, `lab_world.gd` | `replay_timeline_runner` pending |
| Colored markers/play/A-B/frame-step/angle/speed | `replay_timeline.gd`, `main.gd`, `hud.gd` | `replay_timeline_runner` pending |
| Configurator and exact km/h | `configurator.gd`, `configurator_command.gd` | `configurator_runner` pending |
| Simulation pause/step/time-scale | `main.gd`, HUD actions | workflow/replay runners pending |
| Save v2 migration/history | `autoload/game_state.gd` | `save_migration_runner` pending |
| Thumbnails/3 replays/comparison/favorite/export | GameState + history HUD | save runner pending |
| Six contracts/two cosmetics/Zen/daily/tutorial | `contract_book.gd`, GameState, vehicle, HUD, `tutorial.gd` | contracts/l10n runners pending |
| Persistent settings and EN/PT-BR | GameState, AudioManager, L10n, HUD | l10n/workflow runners pending |
| Keyboard/gamepad/touch accessibility | `input_setup.gd`, main input, ThemeFactory | camera/workflow + device checks pending |
| Debug telemetry/stress/auto-quality/budgets | `debug_overlay.gd`, `quality_director.gd`, `stress.gd` | perf/stress runners pending |
| Requested runners and validator | `test/*_runner.*`, `tools/validate.py` | **not executed in Godot yet** |
| Web export/browser checks | `export_presets.cfg` | **export web NÃO validado** |

Initial layout obstacles do not count toward the player cap. The player cap is 8, and the HUD shows `player_count/8`. Replay speed is clamped to 0.05–2.0. The normal run seed is integer `202603`; daily runs use a deterministic UTC-date seed.
