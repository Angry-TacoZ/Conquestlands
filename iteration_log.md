# Conquestlands — Iteration Log

Chronological log of iterative improvements, design decisions, and major passes driven by our development conversations.

| # | Commit | Area | Summary of Improvement |
|---|---|---|---|
| 1 | `5c96cb3` | Prototype | Initial **Conquestlands** 1v1/2v2 first-person survival crafting & territorial control prototype (5 nodes, always-vulnerable `2×` steal rule, `14 m` build perimeter, Age 1–5 tech tree design, Blender/Krita asset pipeline). |
| 2 | `0cac34e` | Packaging | Added Windows x86_64 standalone export preset and `tools/build_windows.ps1`. |
| 3 | `5894bce` | Testing UX | Added **Solo Playtest** mode in the launcher (join either team alone to test gameplay) plus in-game Pause menu (`Esc`). |
| 4 | `4bfd4bc`–`9f003a7` | Audio | Added 16 procedural 3D/2D SFX (`tools/generate_sfx.py`), dynamic combat music (`combat_theme.ogg` on attack/under attack), out-of-combat track (`explore_theme.ogg`), and saved Music/SFX volume sliders in Main & Pause menus. |
| 5 | `0586f9d` | Visual Pass 1 | Upgraded lighting (ACES), PBR normal maps, ground clutter, and sculpted player/tool models. |
| 6 | `66c467d` | Survival Loop | Removed starting tools; added collectible ground Sticks & Loose Stones, harvestable bushes, and strict Axe (wood/bush) vs. Pickaxe (stone/ore) rules. |
| 7 | `84e2984` & `d2f9315` | Wildlife | Replaced static hide nodes with roaming huntable **Rabbits** (hopping animation), **Deer** (walking/galloping animation), and aggressive **Bears**; expanded multi-species forest. |
| 8 | `8ec016f` | Inventory UI | Added `[Tab]` Character & Inventory panel with 7 gear slots (Head, Chest, Legs, Feet, Wrists, Weapon, Off-Hand), 24-slot bag, drag-and-drop, individual armor pieces, and shields. |
| 9 | `df7c7ca` | Telemetry | Added `F3`-toggleable HUD FPS, frame-time, draw-call, triangle, and node-count overlay. |
| 10 | `0e0ed22` & `3c5be13` | Renderer & Grass | Switched to **Forward+** Vulkan with real-time SSAO, `4096` soft shadows, `2×` MSAA, and moving-gust wind grass shader. |
| 11 | `778ef61`–`de5ab09` | Trees | Tested and locked in **`cosmo_tree_gen`** (`LOD0–LOD2` + bark/birch/autumn textures + wind alignment). |
| 12 | `251c0f0`–`c139dcb` | World Scale & Map | Upgraded to **`1 km × 1 km` Terrain3D valley** with meandering river, bridges, Central Citadel `360°` river island, world-wide stick/stone pickups, doubled clutter distance, and **`[M]` Tactical Map**. |
| 13 | `e78be4d` | Watershed | Reshaped map to match hand-drawn reference (northern mountains → rolling hills → southern coastal plain, river + tributaries), added flowing water shader and drifting sky clouds. |
| 14 | `3321aed` | Forest Breakthrough | Redesigned forest into a **canopy-first Appalachian PA summer ecosystem** (`484 trees/ha`, `91.6%` mean canopy, 5 vertical ecological layers, leaf-litter floor, MultiMesh LOD + octahedral impostors). Documented in `visual_comparisons.md` Milestone 1. |
| 15 | `7f2b256`–`298b5cd` | Graphics & Benchmarks | Added Low/Medium/High graphics options across rendering techniques, uncapped benchmark utility (`PerfTestUtil.gd`), `benchmarks.md` baseline on RTX 4090, and VRAM telemetry. |
| 16 | `033e0dd` | Lighting & Contrast | Eliminated washed-out look (`AgX`, `glow_bloom = 0.0`, depth fog `140–1350 m`, sun `-34°`, balanced forest ambient) with before/after documentation in `visual_comparisons.md` Milestone 2. |
| 17 | `90774b7` | Dev Workflow | Added `GameConfig.automated_test_mode` and `tools/run_godot_bg.ps1` so tests/captures run off-screen with Dummy audio and never steal mouse focus. |
| 18 | `d8155bd` | Ground PBR Pass | Upgraded all 5 Terrain3D layers to `2048×2048` PBR (height + per-pixel roughness) with bump/displacement, remodeled 3D clutter (V-creased grass/ferns, 5-petal flowers, trail pebbles), split `Foliage Wind`, switched `Ground Clutter` to distance-based scaling (100% close-up on all tiers), and added Texture Quality + Resolution/Display Mode controls (`12` techniques total). |
| 19 | `0e63f45` | Tier Separation | Widened Low/Medium/High separation: forest `LOD0` out to `300 m` on High with GPU dithered cross-fade, denser mid-field meadows (`1150/chunk`) + static `16×16` horizon grass (`780 m`), full-res (`half_size = false`) SSAO/SSIL on High, and `180 m` soft shadows (`benchmarks.md` & `visual_comparisons.md` Milestone 4). |
| 20 | `f45d4a6` | Match Pacing | Raised default match time limit to **1 hour (`60 min` / `3600 s`)** with launcher options `15 / 30 / 60 min`. |
| 21 | `d1000f1` | World Border | Extended near/mid clutter and `20×20` horizon grass across the `±634 m` outer visual terrain skirt while keeping collision walls at `±500 m`. |
| 22 | `8bb2ec8` | XP & Talent Tree | Replaced the 45-second passive TP timer (and raw `+1 TP` drops) with gameplay **XP → Level → TP** progression (`Lv.1→2 = 100 XP`, `+50 XP/level`), added `Ore Prospecting` and `Timber & Stone Masonry` Tier 1 branch roots, enforced `Tier N = N TP` and Tier-1 branch gating, and built the visual branching **`TalentTreeView`** modal (`[T]`) + bottom-left XP bar. |
| 23 | `ee8d08b` | Player Body, Rig & Docs | Built reusable articulated `SurvivorRig` with live 3D armor pieces (Head/Chest/Legs/Feet/Wrists across Hide/Leather/Bronze) and held Weapon/Off-Hand models; fixed remote-player visibility bug; added animated **first-person look-down legs/feet** and **arms/fists** (alternating punches + loose-resource grab); added live draggable **3D `SURVIVOR` preview** in `[Tab]`; toned down `TrailPebbleClutter` into tiny earthy road gravel; created `bugs_fixed.md` and `iteration_log.md`. |
| 24 | `b7e4200` | Windows multiplayer | Preserve paths with spaces in both launchers. Isolate loopback logs per run and require both world load messages. Keep the checks aligned with the messages in `NetworkManager.gd`. |
| 25 | `01a03f7` | Texture sampling and High AA | Restored 27 mip chains and enabled anisotropy for textured models, pads and bridges. Added FXAA to High for smoother edges at some cost to sharpness. See `3e5c87a` for the motion probe, CSVs and matched captures. |
| 26 | `PR #2` | LAN Build Distributor | Added stdlib Python packager & HTTP server (`tools/serve_builds.py`), rolling 5-build retention (`conquestlandsv001.zip`..`vNNN.zip` under `build/share/conquestlands_builds/` plus ready-to-run local copies under `build/local_builds/conquestlandsvNNN/`), `--list`/`--launch` helpers, auto-packaging in `tools/build_windows.ps1` (`-SkipPackage`, `-MaxBuilds`), step-by-step LAN instructions in `README.md`, and unit/HTTP/boundary tests (`tools/test_build_distributor.py`). |
| 27 | `PR #2` | LAN Distributor Hardening (`BUG-017`–`BUG-019`) | Scoped custom `--share-dir` local caches and retention ownership, published ZIPs only after local snapshot + metadata succeed with rollback and deferred locked-file cleanup, restricted archives strictly to `Conquestlands.exe` + `libterrain.windows.release.x86_64.dll`, and added 7 regression tests including an unmocked Windows file-lock download test. |
| 28 | `PR #3` | Age 1 Base Villages | Polished Muse Ember 1.1's `Round Hut` and `Longhouse` (real scale, closed gaps, `-0.75 m` slope skirts, baked PBR textures, single merged mesh) and added all 7 reference-sheet village models (`Medium Cottage`, `Market Stall`, `Palisade Wall`, `Campfire`, `Drying Rack`, `Firewood Pile`, `Clay Pots`) via permanent generators (`tools/generate_age1_textures.py`, `tools/generate_age1_village.py`); wired reusable `BaseVillage.gd` (Age-swap ready, neutral-linen `TeamAccent` tinting) behind both Crimson and Cobalt spawn pads. |

---

## Planned Fixes & Backlog

Items confirmed during investigation and queued for upcoming PRs. Once implemented and verified, move each item into the chronological table above (and update its matching entry in `bugs_fixed.md` if applicable).
