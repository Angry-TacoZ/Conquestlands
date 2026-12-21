# Conquestlands — Engineering & Tool Guide

## Exact Tool Paths
- **Godot 4.8 Console:** `C:\Users\angry\AppData\Local\Godot48\Godot_v4.8-stable_win64_console.exe`
- **Godot 4.8 GUI:** `C:\Users\angry\AppData\Local\Godot48\Godot_v4.8-stable_win64.exe`
- **Blender 5.2.3 LTS:** `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe`
- **Krita 5.3.5:** `C:\Program Files\Krita (x64)\bin\krita.exe`
- **Python 3.15:** `python` (with `Pillow` and `numpy`)

## Architecture & Authority Rules
- **Server-authoritative ENet listen-server:** Peer `1` (the Host) owns all game state mutations: harvesting yield, node claiming/stealing, structure placement & perimeter checks, damage/armor mitigation, tech unlocks, crafting, bronze smelting, scoring ticks, and match win state.
- Clients send intent RPCs (`request_*`) and their own movement transforms (`sync_transform`), never mutating shared state directly.
- **Territory Capture & Always-Vulnerable Rule:**
  - 5 strategic `TerritoryNode` instances on the map.
  - Neutral claim cost = `base_cost`.
  - Enemy-owned steal cost = `base_cost * 2`. Nodes remain claimable at all times; defense structures inside the 14m perimeter are what protect them.
  - Each held node awards `+1` point/sec to its owning team. First to `point_cap` wins, or highest score when timer expires.
- **Tech Tree:** Data-driven 5-era structure in `game/scripts/autoload/TechTree.gd`. Ages 1 & 2 are playable; Ages 3–5 are defined roadmap tiers (`implemented = false`).

## Living Project Documentation
- **`bugs_fixed.md`** — Update whenever a bug is fixed (ID, date, commit, symptom, confirmed root cause, fix, files, verification).
- **`iteration_log.md`** — Update on every iterative improvement from user feedback (goal, key changes, tradeoffs, commit).
- **`benchmarks.md`** — Record uncapped RTX 4090 FPS/frame-time/VRAM runs.
- **`visual_comparisons.md`** — Record major visual milestones with relative `art/previews/` links.
- Keep all docs privacy-clean (no personal paths, usernames, or local IPs).
- **Recurring Rule (Clutter Clarity):** Never place boulder-sized uncollectible decorative rocks near collectible ground pickups; decorative trail pebbles must remain small, flattened, earthy-toned gravel distinct from pale-grey `Loose Stone` pickups.

## Verification Commands
```powershell
# 1. Regenerate textures
python tools/generate_textures.py

# 2. Regenerate Blender .glb models & showcase render
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/generate_blender_assets.py

# 2b. Regenerate procedural SFX WAV files
python tools/generate_sfx.py

# 3. Import Godot project resources
& "C:\Users\angry\AppData\Local\Godot48\Godot_v4.8-stable_win64_console.exe" --headless --path game --import

# 4. Run gameplay unit tests completely headless (zero desktop windows)
& "C:\Users\angry\AppData\Local\Godot48\Godot_v4.8-stable_win64_console.exe" --headless --path game res://tests/test_runner.tscn

# 4b. Run CPU/streaming probe headless
& "C:\Users\angry\AppData\Local\Godot48\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/perf_probe.gd

# 4c. Run GPU-rendered captures/benchmarks off-screen without stealing mouse/focus/audio
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 res://tests/capture_graphics_tiers.tscn
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 res://tests/capture_shots.tscn -- --prefix tmp_shot
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 res://tests/forest_test_area.tscn

# 5. Run 2-process ENet multiplayer loopback verification (headless)
powershell -ExecutionPolicy Bypass -File tools/test_multiplayer_loopback.ps1

# 6. Export standalone Windows EXE & smoke-boot off-screen
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 -Executable "$PWD\build\windows\Conquestlands.exe" --quit-after 5
```
