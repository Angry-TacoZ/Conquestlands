# Conquestlands — Engineering & Tool Guide

## Exact Tool Paths
- **Godot 4.8 Console:** `$env:LOCALAPPDATA\Godot48\Godot_v4.8-stable_win64_console.exe`
- **Godot 4.8 GUI:** `$env:LOCALAPPDATA\Godot48\Godot_v4.8-stable_win64.exe`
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

## Multi-Agent Handoff Protocol (All Agent Families)
This protocol applies to **every** coding agent working in this repository regardless of family (Antigravity, Codex, Claude Code, Gemini CLI, Cursor, etc.):
1. **At session start:** Read `AGENTS.md` and `agents_handoff.md`, then run `git status` and `git log -n 3 --oneline` to confirm the active branch, commit, and any caveats left by the previous agent.
2. **Before starting new features or fixes:** Check `iteration_log.md` (`## Planned Fixes & Backlog`) and `bugs_fixed.md` so you build on confirmed root causes and do not duplicate or contradict planned work.
3. **At the end of every completed turn:** Append **one concise line** to `agents_handoff.md` noting anything important for the next agent picking up from the last commit:
   ```markdown
   - YYYY-MM-DD | <AgentFamily> | <branch>@<ref> | <one-line status, caveats, and next priority>
   ```

4. **When a sub-agent finishes an assignment:** The worker submits one concise entry for [sub-agent-work-log.md](sub-agent-work-log.md) with the date, role, model and reasoning effort, completed work, checks, reference and any gaps. Mark unknown settings explicitly. The lead consolidates entries once per assignment, including read-only reviews, and reconciles overlapping edits before committing. Keep entries privacy-clean. Logging grants no authority to start work, push or merge.

## Living Project Documentation
Use each root markdown register consistently:
- **`agents_handoff.md`** — Cross-agent continuity ledger. Read at session start; append one concise line at the end of every completed turn.
- **`iteration_log.md`** — Chronological log of shipped iterations plus a **`## Planned Fixes & Backlog`** queue at the bottom. Record planned work (root cause, scope, verification criteria) under Planned Fixes; once shipped and verified, move the item into the main chronological table with its commit SHA.
- **`bugs_fixed.md`** — Defect register (`BUG-XXX`). Log newly confirmed defects immediately as `Confirmed — Planned Fix` with symptom and root cause. Once fixed and verified, update status to `Fixed & Verified`, record the commit SHA, and add a `### BUG-XXX` note listing changed files and verification evidence.
- **`benchmarks.md`** — Record uncapped GPU FPS, frame-time, and VRAM benchmark runs (with GPU/resolution/preset context).
- **`visual_comparisons.md`** — Record major visual milestones with relative `art/previews/` links (before/after captures at matching viewport/state).
- Keep all docs privacy-clean (no personal paths, usernames, tokens, or local IPs).
- **Recurring Rule (Clutter Clarity):** Never place boulder-sized uncollectible decorative rocks near collectible ground pickups; decorative trail pebbles must remain small, flattened, earthy-toned gravel distinct from pale-grey `Loose Stone` pickups.

## Verification Commands
```powershell
# 1. Regenerate textures
python tools/generate_textures.py

# 2. Regenerate Blender .glb models & showcase render
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/generate_blender_assets.py

# 2b. Regenerate Age 1 base village PBR textures (to build/age1_textures/) & 9 .glb models
python tools/generate_age1_textures.py
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/generate_age1_village.py

# 2c. Regenerate item/HUD icons & carved-oak/bronze 9-slice HUD chrome
python tools/generate_item_icons.py
python tools/generate_hud_chrome.py

# 2d. Regenerate procedural SFX WAV files
python tools/generate_sfx.py

# 3. Import Godot project resources
& "$env:LOCALAPPDATA\Godot48\Godot_v4.8-stable_win64_console.exe" --headless --path game --import

# 4. Run gameplay unit tests completely headless (zero desktop windows)
& "$env:LOCALAPPDATA\Godot48\Godot_v4.8-stable_win64_console.exe" --headless --path game res://tests/test_runner.tscn

# 4b. Run CPU/streaming probe headless
& "$env:LOCALAPPDATA\Godot48\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/perf_probe.gd

# 4c. Run GPU-rendered captures/benchmarks off-screen without stealing mouse/focus/audio
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 res://tests/capture_graphics_tiers.tscn
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 res://tests/capture_shots.tscn -- --prefix tmp_shot
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 res://tests/forest_test_area.tscn

# 5. Run 2-process ENet multiplayer loopback verification (headless)
powershell -ExecutionPolicy Bypass -File tools/test_multiplayer_loopback.ps1

# 6. Export standalone Windows EXE, package rolling 5-build zip & smoke-boot off-screen
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 -Executable "$PWD\build\windows\Conquestlands.exe" --quit-after 5

# 7. Test, inspect, launch & serve rolling LAN build distributor (stdlib Python HTTP server)
python -m unittest -v tools/test_build_distributor.py
python tools/serve_builds.py --list
python tools/serve_builds.py --launch latest
python tools/serve_builds.py
```
