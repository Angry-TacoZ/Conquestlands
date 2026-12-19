# Conquestlands

A first-person survival crafting and territorial control prototype built for **1v1 and 2v2** multiplayer using **Godot 4.8**, **Blender 5.2.3 LTS**, and **Krita 5.3.5**.

## Core Gameplay
- **Survival Progression:** You start empty-handed! Pick up fallen **Sticks** and **Loose Stones** (`[E]` or `[LMB]`) to craft your **Stone Axe** (only harvests Trees & Bushes) and **Stone Pickaxe** (only mines Stone, Copper, and Tin).
- **Forest & Wildlife Hunting:** Explore a dense multi-species forest (Pine, Oak, Birch, and Autumn Maple trees) and hunt roaming **Rabbits** (`+2` Hide), **Deer** (`+4` Hide), and aggressive **Bears** (`+7` Hide) to craft Hide & Leather armor and Light Bows.
- **5 Strategic Territory Nodes:** Gather Wood and Stone to claim neutral nodes (`base_cost`).
- **Always-Vulnerable Stealing:** Enemies can steal an owned node at any time by paying **2x** the base resource cost—making perimeter fortifications essential.
- **14m Buildable Perimeter:** Claimed nodes unlock a 14m build radius around the obelisk where your team can build Wood Palisades, Reinforced Bronze-Stone Walls, and Stone Smelters.
- **Scoring:** +1 point/second per held node. First team to reach the Point Cap wins, or highest score when the match timer expires.
- **5-Era Tech Tree:**
  - **Age 1 (Primitive):** Stone Axe & Pickaxe, Wood Palisade, Stone Spear, Light Bow & Arrows, Animal Hide Armor *(playable)*
  - **Age 2 (Bronze Age):** Stone Smelter (`Copper + Tin -> Bronze`), Bronze Axe & Pickaxe, Bronze Spear, Improved Leather, Bronze Armor, Bronze-Braced Stone Wall *(playable)*
  - **Age 3 (Iron Age), Age 4 (Medieval), Age 5 (Gunpowder Age):** Roadmap tiers visible in the Tech Tree UI.

## Controls
- `W A S D` — Move | `Shift` — Sprint | `Space` — Jump
- `1`–`6` — Select Hotbar Slot (Axe, Pickaxe, Spear, Bow, Wall, Smelter)
- `LMB` — Harvest / Attack / Shoot Bow / Place Structure
- `E` — Pick up Ground Sticks/Stones or Claim/Steal nearby Territory Node
- `R` — Rotate Structure Ghost (when holding a buildable slot)
- `T` — Tech Tree | `C` — Crafting & Smelting | `Tab` — Character & Inventory (7 gear slots + 24-slot bag) | `Esc` — Toggle Mouse / Pause

## Running & Multiplayer Testing
### On One PC (2 Windows)
Run:
```powershell
powershell -ExecutionPolicy Bypass -File tools/launch_local_test.ps1
```
Host on one window (`127.0.0.1` / Port `7777`), join on the second window (`127.0.0.1` / Port `7777`).

### On Two LAN PCs
1. Host clicks **Host Match** in the Main Menu—the Host panel displays your machine's LAN IPv4 address(es).
2. On the second PC, enter that LAN IP and Port `7777`, then click **Join Match**.
3. Ensure Windows Firewall allows UDP port `7777` for Godot.

### With Online Friends
Either forward UDP port `7777` on the host's router, or have players join a shared Tailscale mesh network and connect using the host's Tailscale IP.

## Asset & Audio Pipeline
- See [art/README.md](art/README.md) for editing Blender `.blend` models and Krita `.kra` textures.
- **SFX:** `python tools/generate_sfx.py` generates 16 procedural 3D/2D `.wav` sound effects into `game/assets/audio/sfx/`.
- **Music:** `explore_theme.ogg` (out-of-combat) and `combat_theme.ogg` (attacking / under attack) are installed and crossfade dynamically. Drop additional tracks (`menu_theme`, `victory_theme` as `.ogg`, `.mp3`, or `.wav`) into `game/assets/audio/music/` (see [game/assets/audio/music/README.txt](game/assets/audio/music/README.txt)) and run `powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1` to rebuild `build/windows/Conquestlands.exe`.
