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

## Chubs

Turn around at Crimson spawn and look for the little thatched house by the market stall. Walk within 3 m of Chubs and press **E** to hear his recorded bark and toss a ball. Either team can play. Wait for him to return and wag before throwing again.

## Rengar at Cobalt

Behind the blue spawn pad, look toward the market stall for the padded blue chair. Stand in front of Rengar within 2.6 m and press **E** to dangle a string. Either team can play. Rengar watches, bats at the toy and settles down again.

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

### LAN Build Sharing & Version Archive (Host + Second PC)
Every time you export on the host PC, the script keeps the **5 most recent builds** in two places (both inside the gitignored `build/` folder):
- **Downloadable zips for the second PC:** `build/share/conquestlands_builds/conquestlandsv001.zip`, `v002.zip`, …
- **Ready-to-run local copies for the host PC:** `build/local_builds/conquestlandsv001/Conquestlands.exe`, `v002/`, …

Only `Conquestlands.exe` and `libterrain.windows.release.x86_64.dll` go into each new ZIP and local copy. A build appears for download once both the local copy and metadata are ready. On Windows an active download can temporarily keep extra builds. Packaging retries locked ZIPs and local folders on the next run.

When using `--share-dir`, use the same path for packaging, listing, serving and launching. A share named `share` uses a sibling `local_builds` directory. Other shares use their own `local_builds` subdirectory. You can override this with `--local-dir`.

#### 1. Create a Versioned Build (Host PC)
```powershell
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
```
*(Optional: pass `-SkipPackage` to skip archiving, or `-MaxBuilds 10` to keep more than 5 builds.)*

#### 2. Start the Python Download Server (Host PC)
```powershell
python tools/serve_builds.py
```
The terminal prints your **`LAN URL`** (for example, `http://192.168.1.42:8000/`). If Windows Firewall asks for access, allow **Private networks** only.

#### 3. Find & Download on the Second PC
1. Make sure the second PC is on the **same Wi-Fi/router** (or the same **Tailscale** network).
2. Open any web browser (Edge, Chrome, Firefox) and type the **`LAN URL`** printed on the host PC (for example, `http://192.168.1.42:8000/`).
3. Click **`conquestlands_builds/`**. The newest build is at the top marked **`LATEST`**.
4. Click the `.zip` you want (for example, `conquestlandsv005.zip`) to download it.
5. Right-click the downloaded `.zip` → **Extract All...** (this keeps `Conquestlands.exe` and `libterrain.windows.release.x86_64.dll` together in one folder).
6. Open the extracted folder and double-click **`Conquestlands.exe`**. If Windows SmartScreen appears, click **More info → Run anyway**.

*(Nothing needs to be installed on the second PC — just a browser and Windows' built-in zip extraction.)*

#### 4. Test an Earlier Version Together (Both PCs)
To compare or playtest an older archived version, both PCs just pick the same build number:
- **See all available builds on the host PC:**
  ```powershell
  python tools/serve_builds.py --list
  ```
- **Launch any kept version locally on the host PC:**
  ```powershell
  python tools/serve_builds.py --launch v003
  ```
  *(Or double-click `build\local_builds\conquestlandsv003\Conquestlands.exe` directly. If a local folder was deleted, `--launch` automatically re-extracts it from its `.zip`.)*
- **On the second PC:** Download and extract the matching `conquestlandsv003.zip` from `conquestlands_builds/`.

#### 5. Stop the Server
Press **`Ctrl+C`** in the host PC's PowerShell window when you are done transferring files. (Only use this server on a trusted home LAN or Tailscale.)

## Asset & Audio Pipeline
- See [art/README.md](art/README.md) for editing Blender `.blend` models and Krita `.kra` textures.
- **SFX:** `python tools/generate_sfx.py` generates 16 procedural 3D/2D `.wav` sound effects into `game/assets/audio/sfx/`. Matching MP3s take priority for chopping, mining ore and building placement. Unarmed hits on players and animals use the punch. Bronze axes, pickaxes and spears clang on armor and structures. Deer call when fleeing and bears warn when chasing. Regenerating WAVs preserves the recordings.
- **Music:** `menu_theme.mp3` loops in the main menu and lobby. `explore_theme.ogg` (out-of-combat) and `combat_theme.ogg` (attacking / under attack) are installed and crossfade dynamically. Add a victory track (`victory_theme` as `.ogg`, `.mp3`, or `.wav`) into `game/assets/audio/music/` (see [game/assets/audio/music/README.txt](game/assets/audio/music/README.txt)) and run `powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1` to rebuild `build/windows/Conquestlands.exe`.
