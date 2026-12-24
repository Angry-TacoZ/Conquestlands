# Conquestlands Benchmarks

Performance benchmark log for **Conquestlands** (`Forward+` Vulkan renderer). All current runs execute with **VSync disabled** and **no FPS cap** so results reflect true frame-time differences across hardware, scenes, and graphics presets.

---

## Methodology

- **Uncapped enforcement:** Every rendering benchmark invokes `game/tests/PerfTestUtil.gd` (`PerfTestUtil.uncap_framerate()`), which sets:
  - `DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)` (verified logged as `vsync=0`)
  - `Engine.max_fps = 0`
  - Gameplay defaults in `game/project.godot` and `game/scripts/autoload/GraphicsManager.gd` are untouched.
- **Resolution:** `1280×720` windowed viewport.
- **Warmup & sampling window:**
  - `30` warmup frames after preset/biome changes (`15` on overview camera moves, `10` on standalone forest test shots).
  - Timed loop runs until **at least `60` frames and `500 ms`** have elapsed (capped at `2000 ms`).
  - Reports average FPS, average frame time (`Avg ms`), 95th-percentile frame time (`P95 ms`), sampled frame count (`n`), draw calls, primitives, active grass instances, and Godot engine-reported VRAM (`RENDER_VIDEO_MEM_USED`, `RENDER_TEXTURE_MEM_USED`, `RENDER_BUFFER_MEM_USED` in MiB).
  - Windows WDDM process **Dedicated GPU Memory** is sampled externally via `Get-Counter "\GPU Process Memory(pid_<id>_*)\Dedicated Usage"` on the direct Godot `win64.exe` process every `400 ms` (includes Vulkan allocator pools, swapchain, MSAA/SSAO/SSIL render targets, and shadow atlas).
- **Metrics notes:** `P95 ms` captures occasional frame spikes within the 500 ms window (such as background GPU/OS scheduling or scene transitions), so compare `Avg ms` and draw/primitive counts alongside `P95 ms` when evaluating single-run deltas.

### Reproduction Commands

Run from the repository root (substitute your Godot 4.8 console executable for `godot`):

```powershell
# 1. Graphics quality tiers (Open Scenic Vista + Dense Appalachian Forest Interior)
godot --path game res://tests/capture_graphics_tiers.tscn

# 2. Standalone 150m x 150m Appalachian forest test area (4 camera angles, High preset)
godot --path game res://tests/forest_test_area.tscn

# 3. Full-map overview & forest interior capture (High preset)
godot --path game res://tests/capture_shots.tscn -- --prefix tmp_bench

# 4. Headless CPU generation & streaming timings
godot --headless --path game --script res://tests/perf_probe.gd
```

*(Delete `art/previews/tmp_bench_*.png` after running command 3.)*

---

## Reference Test Environment

| Component | Spec |
|---|---|
| **Engine** | Godot `4.8-stable` (`Forward+`, Vulkan 1.4.357) |
| **GPU** | NVIDIA GeForce RTX 4090 |
| **CPU** | 13th Gen Intel Core i9-13900KF |
| **RAM** | 32 GB (31.8 GB usable) |
| **OS** | Windows |

---

## Baseline Uncapped Run — 2026-12-20 (`272aea4`)

- **Commit:** `272aea4` (`Uncap framerate in benchmark and capture test scripts`)
- **Mode verified:** `[GFX_BENCH]`, `[TEST_AREA]`, `[CAPTURE]` all logged `vsync=0 (0=DISABLED) max_fps=0`.
- **World density:** `dense=484 trees/ha | canopy_mean=91.6% p10=85.1% | L1=6814 L2=7854 L3=4976 L4=12632 L5=[logs=1044 br=7140 rk=4531 oc=384 mush=2609]`.

### 1. Graphics Quality Tiers — Open Scenic Vista (`capture_graphics_tiers.tscn`)

Overlooks the river, arched bridge, Central Citadel Island, meadow clutter, sky clouds, and distant Appalachian forest (`FOV 62°`).

| Tier | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives | Grass Instances | Speedup vs High |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Low** | **585.8** | 1.71 | 4.92 | 293 | 709 (`-42%`) | 193,930 (`-45%`) | 16,279 (`-65%`) | **3.96×** |
| **Medium** | **283.4** | 3.53 | 10.73 | 142 | 1,090 (`-11%`) | 291,160 (`-18%`) | 30,172 (`-35%`) | **1.92×** |
| **High** | **147.8** | 6.77 | 14.05 | 74 | 1,227 | 355,034 | 46,358 | 1.00× |

### 2. Graphics Quality Tiers — Dense Appalachian Forest Interior (`capture_graphics_tiers.tscn`)

Ground-level (`1.7 m` eye height) inside the dense NE forest looking through overlapping trunks and canopy (`FOV 68°`).

| Tier | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives | Grass Instances | Speedup vs High |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Low** | **326.4** | 3.06 | 11.47 | 164 | 321 (`-61%`) | 319,178 (`-93%`) | 8,457 (`-65%`) | **1.38×** |
| **Medium** | **295.1** | 3.39 | 8.96 | 148 | 607 (`-27%`) | 2,888,259 (`-37%`) | 15,713 (`-35%`) | **1.25×** |
| **High** | **235.9** | 4.24 | 8.44 | 119 | 828 | 4,594,453 | 24,042 | 1.00× |

### 3. Full-Map Overview & Forest Interior (`capture_shots.tscn`, High Preset)

Includes 2 player rigs and full scene capture state.

| View | Canopy | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Panoramic Overview** | — | **234.7** | 4.26 | 9.38 | 119 | 1,313 | 407,308 |
| **Dense NE Forest Interior** | 92.1% | **144.5** | 6.92 | 14.31 | 74 | 852 | 4,677,073 |

### 4. Standalone 150m × 150m Forest Test Area (`forest_test_area.tscn`, High Preset)

- **Ecosystem build time:** `78.5 ms` (`dense=478 trees/ha | canopy_mean=93.2% p10=85.2% | clr=24.6% meadow=2.3% | L1=328 L2=401 L3=232 L4=691 L5=[logs=57 br=391 rk=248 oc=21 mush=143]`)
- **Ground vegetation:** `grass=8471`, `ferns=2613`, `flowers=428`

| Camera Angle | Canopy | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Horizontal Interior** | 97.6% | **261.9** | 3.82 | 4.38 | 131 | 795 | 4,097,628 |
| **Upward Canopy** | 97.6% | **299.2** | 3.34 | 4.28 | 150 | 616 | 3,552,064 |
| **Forest Edge (Sunlit)** | 0.0% | **448.8** | 2.23 | 2.60 | 225 | 612 | 1,923,212 |
| **Interior Clearing** | 0.0% | **290.6** | 3.44 | 4.01 | 146 | 705 | 3,239,646 |

### 5. CPU Generation & Streaming Timings (`perf_probe.gd`, Headless)

| Metric | Time (ms) | Notes |
|---|---:|---|
| **Full-world Appalachian forest build** | `5,356.4` | `capture_graphics_tiers`: `5,223.1 ms`; `capture_shots`: `5,324.0 ms` (dominated by `ForestEcosystem.generate()` + `14,668` `ResourceNode` colliders) |
| **Tactical map bake (`256×256`)** | `1,231.4` | One-time bake on match start / `[M]` map setup |
| **Full clutter refresh** | `714.8` | Full streaming window rebuild around camera |
| **Single clutter chunk step** | `77.8` | One `32 m` chunk boundary step |

### 6. VRAM Usage (`1280×720`, `Forward+` Vulkan, `capture_graphics_tiers.tscn`)

Godot's engine-reported allocations reflect exact texture/buffer/total resource usage, while Windows WDDM Dedicated GPU Memory reflects total process VRAM including Vulkan driver/VMA block allocations (`256 MiB` slabs), swapchain, MSAA/SSAO/SSIL render targets, and directional shadow atlases.

| Scene | Tier | Engine Total (MiB) | Textures (MiB) | Buffers (MiB) | % of 24,564 MiB |
|---|---|---:|---:|---:|---:|
| **Open Scenic Vista** | Low | `375.2` | `270.7` | `35.8` | 1.5% |
| **Open Scenic Vista** | Medium | `413.9` | `308.5` | `36.7` | 1.7% |
| **Open Scenic Vista** | High | `472.7` | `366.2` | `37.8` | 1.9% |
| **Dense Forest Interior** | Low | `374.7` | `270.7` | `35.4` | 1.5% |
| **Dense Forest Interior** | Medium | `413.1` | `308.5` | `35.9` | 1.7% |
| **Dense Forest Interior** | High | `471.5` | `366.2` | `36.6` | 1.9% |

- **Windows WDDM Dedicated GPU Memory** (`win64.exe`, 17 samples @ `400 ms` across Low -> Medium -> High sweep):
  - **Steady average** (last 65%, `n=12`): **`706.7 MiB`** (`2.9%` of RTX 4090 VRAM)
  - **Peak (High preset):** **`933.6 MiB`** (`3.8%` of RTX 4090 VRAM)
  - **Range across full run:** `149.9 MiB` (boot) -> `675.6–677.7 MiB` (Low/Medium plateau) -> `933.6 MiB` (High plateau)

### Notable Observations & Limits
- **Open Vista scaling is steep:** `Low` is **3.96× faster** than `High` (`585.8` vs `147.8` FPS) and `Medium` is **1.92× faster** (`283.4` vs `147.8` FPS).
- **Dense Forest scaling is moderate on RTX 4090:** Average FPS scales `1.38×` (`326.4` vs `235.9` FPS) even though `Low` cuts primitives by **93%** (`319k` vs `4.59M`). The `P95 ms` tail in `capture_graphics_tiers.tscn` (`8.44–14.31 ms`) is noticeably noisier than the isolated `forest_test_area.tscn` (`2.60–4.38 ms`), indicating occasional full-world CPU/frame-time spikes worth investigating alongside lower-end GPU testing.
- **Known non-fatal logs during runs:**
  - `capture_graphics_tiers.tscn` printed 2 `WARNING: Vector3 cannot be normalized, the elements must be finite` warnings.
  - `perf_probe.gd` printed `4 ObjectDB instances were leaked` / `2 resources still in use` at headless exit.
- **Single-run scope:** Each table reflects one run per scene on one RTX 4090 machine; repeat runs and lower-tier GPU measurements are recommended before making optimization claims across hardware classes.

---

## Historical Note (Superseded Capped Measurements)

Measurements reported earlier on commits `3321aed` and `7f2b256` (~`59.0–63.4 FPS` / `15.78–16.96 ms`) were **VSync-capped at the display refresh rate (`59.94 Hz`)** before `PerfTestUtil.gd` was introduced. Do **not** compare those numbers against uncapped entries above.

---

## Run — 2026-12-20 (2K PBR Terrain, Displacement, Remodeled Clutter & Distance-Scaled Grass)

- **Changes:** Upgraded all 5 Terrain3D layers to `2048×2048` RGBA8 PBR (height + per-pixel roughness) with bump/AO/3D displacement (`High`), remodeled 3D grass/ferns/wildflowers/trail pebbles with bump-mapped backlit `wind_foliage.gdshader`, added `Texture Quality` (mip bias + anisotropy) and independent `Foliage Wind`, switched `Ground Clutter` to distance-based streaming (`5×5=25` / `7×7=49` / `9×9=81` chunks, identical `720/chunk` close-up density on all tiers).
- **Environment:** Godot `4.8-stable` (`Forward+`, Vulkan 1.4.357) | RTX 4090 | i9-13900KF | 32 GB RAM | Windows | `1280×720` off-screen (`tools/run_godot_bg.ps1`)
- **Mode verified:** `vsync=0 (0=DISABLED) max_fps=0`

| Scene | Tier | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives | Grass | Engine VRAM (MiB) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Open Scenic Vista** | Low | **503.5** | 1.99 | 4.93 | 252 | 688 | 190,692 | 16,184 | `608.2` (`tex=473.7`) |
| **Open Scenic Vista** | Medium | **327.5** | 3.05 | 8.31 | 164 | 1,102 | 287,920 | 29,215 | `646.9` (`tex=511.5`) |
| **Open Scenic Vista** | High | **112.1** | 8.92 | 16.39 | 60 | 1,341 | 360,072 | 46,358 | `705.8` (`tex=569.2`) |
| **Dense Forest Interior** | Low | **411.9** | 2.43 | 11.16 | 207 | 305 | 302,382 | 4,074 | `607.5` (`tex=473.7`) |
| **Dense Forest Interior** | Medium | **248.0** | 4.03 | 10.84 | 124 | 606 | 2,857,127 | 11,691 | `645.9` (`tex=511.5`) |
| **Dense Forest Interior** | High | **204.0** | 4.90 | 9.51 | 102 | 848 | 4,535,927 | 24,042 | `704.6` (`tex=569.2`) |
| **Panoramic Overview (`capture_shots`)** | High | **289.1** | 3.46 | 8.86 | 145 | 1,331 | 411,922 | — | `706.0` |
| **Forest Interior (`capture_shots`)** | High | **157.6** | 6.35 | 14.57 | 79 | 872 | 4,612,893 | — | `705.6` |

- **Key tradeoffs:**
  - Engine VRAM rose **`+233 MiB`** (`472.7 → 705.8 MiB` High, still `< 3%` of 24 GiB RTX 4090 VRAM) from the 5 `2048×2048` RGBA8 albedo+normal mip chains.
  - Open Vista High remains well above 60 FPS average (**`112.1 FPS`**, `8.92 ms` avg), though **`P95 ms` hit `16.39 ms`** right near the `16.67 ms` 60 FPS ceiling (due to full 2K displacement + V-creased bump-mapped grass + trail pebbles). Low is **4.49× faster** (`503.5 FPS`) and Medium is **2.92× faster** (`327.5 FPS`) while **keeping 100% full close-up grass density**.

---

## Run — 2026-12-20 (Graphics Tier Separation: 300 m LOD0, Horizon Grass & Full-Res SSAO/SSIL)

- **Changes:** Forest `lod0` widened to `22 / 100 / 300 m` with `VISIBILITY_RANGE_FADE_SELF` (`16 m` fade margins); denser near/mid clutter (`g_target=1150`, `fl_target=68` across all tiers); added static `16×16` crossed-quad horizon grass layer (`OFF` Low / `82–280 m` Med / `105–780 m` High); full-resolution (`half_size = false`) `ENV_SSAO_QUALITY_HIGH` & `ENV_SSIL_QUALITY_HIGH` on High with stronger intensity/light-affect; shadows widened to `45 / 110 / 180 m` (`HARD` / `SOFT_LOW` / `SOFT_HIGH`).
- **Environment:** Godot `4.8-stable` (`Forward+`, Vulkan 1.4.357) | RTX 4090 | i9-13900KF | 32 GB RAM | Windows | `1280×720` off-screen (`tools/run_godot_bg.ps1`)
- **Mode verified:** `vsync=0 (0=DISABLED) max_fps=0`

| Scene | Tier | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives | Grass (Near/Mid) | Engine VRAM (MiB) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Open Scenic Vista** | Low | **471.7** | 2.12 | 5.11 | 236 | 854 | 206,674 | 25,911 | `617.9` (`tex=473.7 buf=40.3`) |
| **Open Scenic Vista** | Medium | **199.5** | 5.01 | 10.71 | 100 | 1,810 | 2,119,030 | 46,789 | `657.1` (`tex=511.5 buf=41.7`) |
| **Open Scenic Vista** | High | **78.3** | 12.78 | 17.15 | 60 | 3,194 | 13,667,765 | 74,372 | `730.0` (`tex=582.6 buf=43.5`) |
| **Dense Forest Interior** | Low | **275.8** | 3.63 | 11.56 | 138 | 601 | 4,506,491 | 6,811 | `616.8` (`tex=473.7 buf=39.1`) |
| **Dense Forest Interior** | Medium | **152.6** | 6.55 | 11.80 | 77 | 2,213 | 33,071,811 | 19,350 | `655.5` (`tex=511.5 buf=40.1`) |
| **Dense Forest Interior** | High | **111.5** | 8.97 | 14.96 | 60 | 2,364 | 36,675,428 | 39,233 | `728.0` (`tex=582.6 buf=41.4`) |

- **Repeat-run stability note:** First capture run measured Vista High `60.7 FPS` (`16.47 ms`, `p95=19.64 ms`) and Forest High `105.7 FPS` (`9.46 ms`, `p95=15.36 ms`). Warm second run measured Vista High `78.3 FPS` (`12.78 ms`, `p95=17.15 ms`) and Forest High `111.5 FPS` (`8.97 ms`, `p95=14.96 ms`). Both runs stayed **above 60 FPS avg** on RTX 4090 even while drawing **`13.7M–36.7M` primitives** and full-res SSAO/SSIL.
- **Tier scaling (warm run):** Low is **6.02× faster** than High in Vista (`471.7` vs `78.3 FPS`) and **2.47× faster** in Forest (`275.8` vs `111.5 FPS`); Medium is **2.55× faster** in Vista and **1.37× faster** in Forest.
- **VRAM impact:** High Engine VRAM rose only **`+24.2 MiB`** (`705.8 → 730.0 MiB`, `< 3%` of RTX 4090 VRAM) for the horizon grass buffers + full-res SSAO/SSIL render targets.

---

## Entry Template for Future Runs

Copy and fill out this section when logging a new hardware test or optimization run:

```markdown
## Run — YYYY-MM-DD (`<short-commit-sha>`)

- **Reason / Change:** <what changed or what hardware is being tested>
- **Environment:** Godot `<ver>` | GPU `<model>` | CPU `<model>` | RAM `<GB>` | OS `<os>` | Resolution `<WxH>`
- **Mode verified:** `vsync=0 max_fps=0`

| Scene / View | Tier | Avg FPS | Avg ms | P95 ms | Frames (`n`) | Draw Calls | Primitives | Grass | VRAM (MiB) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Vista | Low | | | | | | | | |
| Vista | Medium | | | | | | | | |
| Vista | High | | | | | | | | |
| Forest | Low | | | | | | | | |
| Forest | Medium | | | | | | | | |
| Forest | High | | | | | | | | |
```

## BUG-015

[All 24 samples](art/previews/bug-015/performance.csv) and [reproduction instructions](visual_comparisons.md#reproduction). RTX 4090, Godot 4.8 Forward+ Vulkan, 2560×1440, VSync disabled, uncapped. One pass per build with 30 warmup frames per view/tier, at least 60 measured frames and 0.5 s per sample. Only AA and Texture Quality varied. Other settings stayed High.

| High view | FPS before → after | Mean ms before → after | P95 ms before → after | VRAM MiB before → after |
| --- | --- | --- | --- | --- |
| Spawn pad | 71.07 → 73.57 | 14.07 → 13.59 | 19.31 → 18.95 | 1100.06 → 1102.53 |
| Wooden bridge | 107.70 → 107.67 | 9.29 → 9.29 | 15.45 → 14.59 | 1099.94 → 1102.41 |
| Dense forest | 75.67 → 72.09 | 13.21 → 13.87 | 19.43 → 21.03 | 1097.57 → 1100.05 |
| Distant trees | 75.74 → 80.59 | 13.20 → 12.41 | 18.78 → 18.66 | 1099.63 → 1102.10 |

Medium at the pad dropped from 66.02 to 57.42 FPS and P95 rose from 19.07 to 29.72 ms. Repeat longer runs before drawing performance conclusions. One short run cannot separate load variation from rendering cost.

## PR #15 — Loading optimization (2026-12-22)

Headless chunked menu-preview world build (same machine, Godot 4.8). Two baseline runs and two post-change runs were recorded; the post-change figures quoted earlier as 7.4 s and 7.9 s are these two separate runs, documented here explicitly:

| Run | Build (`_ready` to `build_complete`) | Probe total incl. scene load |
| --- | --- | --- |
| Baseline A (instrumented profile) | 12.74 s | 13.34 s |
| Baseline B (instrumented profile) | 12.81 s | 13.41 s |
| Post-change A (instrumented profile) | 7.42 s | 8.00 s |
| Post-change B (final, uninstrumented probe) | ≈7.86 s (8.50 s total − 0.64 s scene load) | 8.50 s |

Headline: 12.7–12.8 s → 7.4–7.9 s (−38% to −42% across runs). Phase detail from the instrumented runs: terrain/environment 1884 ms → 703 ms (VRAM textures); forest presample 2045 ms → 500 ms (4 m grid); forest generation 4905 ms → 3140 ms; prop-chunk layers ~450 ms wall each → ~10 ms each (50 ms time-sliced yields). Pure CPU sync build after all changes: 7.2 s.

Sizes: Windows exe 293.4 MB → 266.7 MB; packager zip (same tool, temp share) 210.8 MB → 150.5 MB.

Capture draws/prims unchanged (overview 3556→3559 draws); steady FPS overview 100.9 → 117.8 and forest 69.5 → 74.0 (short 60-frame reads, treat as indicative). VRAM overview and forest: 877 MB → 507 MB after VRAM compression; packed-terrain normal fix (BUG-025) keeps the same full-RGBA variant size, VRAM unchanged at 506.7 MB.

## Water goals 1-3 (feat/water-reflections, 2026-12-22)

Goal 1 reflections (capture_shots fixture, 60-frame steady reads): overview 112.9 FPS (was 117.8 pre-reflection final), forest 73.8 FPS (was 74.0). VRAM: probes +524 MB (1043 MB total vs 507 MB), SSR +12 MB (519 MB with probes disabled). Reflection atlas size setting had no measurable effect. Probes gated to Medium tier and above.

Goal 2 flow and goal 3 swimming add no measured frame cost in captures; swim buoyancy is analytic (no physics bodies). Bot swim-state unit checks settle at float height (y = water_y - 1.33 within 0.01 m in suite).

Review cleanup (PR #16 fixes `d4c0ebe`, merged at `af4563e`, 2026-12-23): removed the 12 static `UPDATE_ONCE` `ReflectionProbe`s so night/dusk water no longer shows baked noon reflections and VRAM drops back to dynamic SSR + sky radiance. Verification overview capture (`verify_water.gd`, High water tier with SSR on, no probes, `world.tscn` sync build): **414.8 MB VRAM** (`281.6 MB` texture memory).
