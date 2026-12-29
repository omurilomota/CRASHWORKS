# VERIFIED vs UNVERIFIED

## Verified statically

- The workspace contains procedural GDScript assets and no C# source files.
- EN and PT-BR localization tables are being checked for identical unique key sets.
- `tools/validate.py` checks required files, prohibited APIs, WAV format/mappings and project/export settings.
- The normal seed is `202603`; player cap is 8; body budget is 70; debris tiers are 36/24/14 with pool cap 60; replay is capped at 1800 fixed 1/60 s frames and speed 0.05–2.0.

## Verified in this continuation

- Headless Godot 4.8 import and all 12 headless runners passed after the restart lifecycle fix.
- `determinism_runner` compared three consecutive 90-physics-tick runs using the production `restart_run()` path with seed `202603`; metrics, impact counts, chassis transforms, and broken-part lists matched, with `DETERMINISM_FAILURES=0`.
- `workflow_runner` completed the launch/replay/report flow and 10 restarts with `WORKFLOW_FAILURES=0`.
- Static validation passed with 28 required files, 18 WAVs, and `VALIDATE_FAILURES=0`.

## Not yet verified in this continuation

- Real rendering, audio output, photo capture, and chamber draw-call count; headless rendering monitors do not measure these.
- Save migration in a second process.
- Full Web export and real Chrome/Edge/Firefox audio, touch, resize, FPS/draw calls and payload checks.

## Web status

**export web NÃO validado**

Until official Godot 4.8 Web templates and real browsers are available, do not claim Web export or browser validation. Required manual steps are recorded in README.md.
