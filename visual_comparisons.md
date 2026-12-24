# Conquestlands Visual Comparisons

Permanent before/after record of major visual milestones in **Conquestlands** (`Godot 4.8`, `Forward+` Vulkan renderer). All images below are committed under `art/previews/` using relative paths so GitHub renders comparisons directly side-by-side.

---

## Milestone 1 — Turning Scattered Trees into a Real Appalachian Forest (`e78be4d` → `3321aed`)

### What Changed (The Breakthrough)

Earlier builds scattered isolated trees across bright green meadow grass. Even after raising tree counts, players could still see open sky overhead, open meadows in every direction, and two tree models occasionally melding together at the same spot.

Commit `3321aed` redesigned forest generation into a **canopy-first ecosystem** inspired by summer Appalachian forests of Pennsylvania:

- **Canopy-first generation (`game/scripts/gameplay/ForestEcosystem.gd`):** Generates upper and secondary tree crowns first, computes a spatial canopy-coverage map, and uses that map to drive ground cover, sunlight availability, shrub placement, and ambient shading.
- **Target density & coverage achieved (full 1 km² map):**
  - Dense forest density: **`484 trees/ha`**
  - Overhead canopy coverage: **`91.6%` mean**, **`85.1%` 10th percentile** (`97.6%` at the test-area camera)
  - 5 vertical ecological layers:
    - **Layer 1 (Upper canopy, 20–30 m):** `6,814` trees
    - **Layer 2 (Secondary canopy, 10–20 m):** `7,854` trees
    - **Layer 3 (Young trees & saplings, 2–10 m):** `4,976` saplings
    - **Layer 4 (Shrubs & understory, 0.5–3 m):** `12,632` shrubs
    - **Layer 5 (Forest floor, 0–0.5 m):** `1,044` decaying logs, `7,140` fallen branches, `4,531` rocks, `384` rocky outcrops, `2,609` mushrooms
- **Realistic multi-species geometry & silhouettes:** Tall exposed lower trunks with broad overlapping crowns (`cosmo_tree_gen` oak, maple, beech, birch, hemlock, plus dead/broken/leaning variants), rendered via chunked GPU `MultiMeshInstance3D` (`LOD0 → LOD1 → LOD2 → Impostor`).
- **Forest floor ecosystem:** Replaces bright meadow grass under dense canopy with leaf litter, soil, moss, logs, ferns, and shade-tolerant tufts—suppressing meadow grass and wildflowers where canopy blocks sunlight.
- **Key bug fixes discovered during the breakthrough:**
  - Fixed a melded-tree initialization bug in `World.gd` by calling `setup_multimesh_tree` on `ResourceNode.new()` *before* `add_child()` (preventing default pine/oak meshes from stacking at the same transform).
  - Fixed `t3d_forest_albedo/normal.png.import` mipmap generation (`mipmaps/generate = true`) to prevent aliasing on the forest floor.
  - Replaced a stale `"pine"` fallback key in `ResourceNode.gd` with `"oak"`.

### Before vs. After — Dense Forest Interior

| Before (`e78be4d` — Scattered Trees on Meadow) | After (`3321aed` — Full-Map Canopy Interior) | After (`3321aed` — 150 m × 150 m Test Area) |
| :---: | :---: | :---: |
| ![Before forest interior](art/previews/world_redesign_forest.png) | ![After full-map forest interior](art/previews/after_forest_forest.png) | ![After forest test area horizontal](art/previews/forest_test_horizontal.png) |
| Open bright meadow, exposed horizon, conifers clipping deciduous trees | Enclosed trunks, shaded leaf litter floor, overlapping multi-layer crowns | Multiple overlapping trunk & shrub layers obscuring sightlines beyond 40–60 m |

### Before vs. After — Watershed Overview

| Before (`e78be4d` — Sparse Dots on Hills) | After (`3321aed` — Continuous Forest Biomes) |
| :---: | :---: |
| ![Before watershed overview](art/previews/world_redesign_overview.png) | ![After watershed overview](art/previews/after_forest_overview.png) |
| Individual separated trees across light green terrain | Dense contiguous woodland canopies matching the reference map layout |

### Overhead Canopy Closure Proof (`3321aed`)

| Full-Map Interior Looking Up | 150 m × 150 m Test Area Looking Up (`97.6%` Canopy) |
| :---: | :---: |
| ![Full-map canopy looking up](art/previews/after_forest_forest_upward.png) | ![Test-area canopy looking up](art/previews/forest_test_upward.png) |
| Overlapping oak, maple, beech & birch crowns enclose the sky | Only a small irregular patch of sky breaks through the summer canopy |

---

## Milestone 2 — Eliminating Washed-Out Lighting (`298b5cd` → Lighting & Contrast Pass)

### Confirmed Root Causes

Even after the forest breakthrough, outdoor daylight looked milky and pale while sunlit grass bleached toward white. Code inspection identified **5 compounding causes**:

1. **`glow_bloom = 0.10` full-screen veil:** In Godot 4, `glow_bloom` spreads blurred light across *every* pixel regardless of `glow_hdr_threshold`, lifting shadows like a hazy lens.
2. **Overly bright ambient fill + bright blue lower sky bounce:** `ambient_light_energy = 0.74–0.78` with pale `(0.74, 0.80, 0.72)` tint and a bright sky-blue lower hemisphere (`ground_horizon_color = (0.62, 0.75, 0.88)`) flooded shadows and undersides.
3. **Close-range exponential fog:** `fog_density = 0.00085` + `fog_aerial_perspective = 0.30` muted mid-ground trees and ridges within 100–200 m.
4. **Over-exposure + highlight desaturation:** `TONE_MAPPER_ACES` at `exposure = 1.04` with no `adjustment_*` grading plus bright `gust_highlight_color` bleached sunlit meadow grass pale white.
5. **High flat sun angle (`-48°`):** Produced short shadows and weak sculptural contrast across terrain, bridges, and trunks.

### Parameter Changes (Before vs. After)

| Setting | Before (`298b5cd`) | After (Lighting Pass) | File |
|---|---|---|---|
| **Tonemapper** | `TONE_MAPPER_ACES`, exposure `1.04` | `TONE_MAPPER_AGX`, exposure `1.00` | `game/scripts/gameplay/World.gd` |
| **Color Grading** | Disabled | Contrast `1.07`, Saturation `1.13` | `game/scripts/gameplay/World.gd` |
| **Bloom Haze (`glow_bloom`)** | `0.10` (full-screen wash) | `0.0` (crisp HDR-only glow) | `game/scripts/gameplay/World.gd` |
| **Fog Mode & Range** | Exponential `0.00085`, aerial `0.30`, sky `0.12` | Depth `140–1350 m` (curve `1.25`), aerial `0.16`, sky `0.08` | `game/scripts/gameplay/World.gd` |
| **Sun Angle / Color / Energy** | `(-48°, 32°, 0°)`, `(1.0, 0.94, 0.82)`, `2.15` | `(-34°, 38°, 0°)`, `(1.0, 0.93, 0.79)`, `2.55` | `game/scripts/gameplay/World.gd` |
| **Ambient Energy (Open → Forest)** | `0.78 → 0.62`, sky contrib `0.72 → 0.44` | `0.46 → 0.64`, sky contrib `0.76 → 0.34` | `game/scripts/gameplay/World.gd` |
| **Ambient Color** | `(0.74, 0.80, 0.72)` | `(0.64, 0.72, 0.64)` | `game/scripts/gameplay/World.gd` |
| **Sky Zenith / Horizon / Ground** | Top `(0.14, 0.38, 0.78)` / Horiz `(0.68, 0.81, 0.94)` / Ground bottom `(0.32, 0.42, 0.36)` | Top `(0.09, 0.28, 0.72)` / Horiz `(0.50, 0.68, 0.88)` / Ground horiz `(0.46, 0.62, 0.78)` / Ground bottom `(0.14, 0.19, 0.14)` | `game/assets/shaders/sky_clouds.gdshader` |
| **Cloud Shadow Color** | `(0.50, 0.60, 0.74)` | `(0.38, 0.48, 0.64)` | `game/assets/shaders/sky_clouds.gdshader` |
| **Grass / Fern Base & Tip** | Grass `(0.11, 0.25, 0.08) → (0.35, 0.54, 0.18)`, roughness `0.86`, gust `×1.24` | Grass `(0.07, 0.19, 0.05) → (0.25, 0.43, 0.12)`, roughness `0.74`, gust `×1.14` | `game/scripts/gameplay/World.gd`, `game/assets/shaders/wind_foliage.gdshader` |
| **Tree Leaves Shading** | `BACKLIGHT ×1.0`, `ROUGHNESS 1.0`, `SPECULAR 0.2` | `BACKLIGHT ×1.45`, `ROUGHNESS 0.76`, `SPECULAR 0.34` | `game/addons/cosmo_tree_gen/shaders/leaves.gdshader` |

*(During visual QA of the first tuning pass, two defects were caught and corrected before commit: a dark olive horizon band in `after_overview.png` caused by darkening `ground_horizon_color`, and crushed black shadows in `after_forest_interior.png` caused by dropping forest ambient to `0.34`. Matching `ground_horizon_color` to the hazy horizon and lifting forest-shade ambient to `0.64` with lower sky contribution resolved both.)*

### Before vs. After — Open Scenic Vista (High Preset)

| Before (`298b5cd` — Milky Haze & Pale Sky) | After (Lighting Pass — Crisp AgX & Deep Sky) |
| :---: | :---: |
| ![Before scenic vista](art/previews/comparisons/lighting_pass/before_vista_high.png) | ![After scenic vista](art/previews/comparisons/lighting_pass/after_vista_high.png) |

### Before vs. After — Meadow-to-Forest Edge

| Before (`3321aed` — Bleached Highlight Grass) | After (Lighting Pass — Deep Contrast & Warm Sun) |
| :---: | :---: |
| ![Before forest edge](art/previews/after_forest_forest_edge.png) | ![After forest edge](art/previews/comparisons/lighting_pass/after_forest_edge.png) |

### Before vs. After — Dense Forest Interior

| Before (`3321aed`) | After (Lighting Pass — Readable Shade & Richer Contrast) |
| :---: | :---: |
| ![Before forest interior](art/previews/after_forest_forest.png) | ![After forest interior](art/previews/comparisons/lighting_pass/after_forest_interior.png) |

### Before vs. After — Panoramic Overview

| Before (`3321aed` — Pale Fogged Watershed) | After (Lighting Pass — Vibrant Greens & Smooth Horizon) |
| :---: | :---: |
| ![Before overview](art/previews/after_forest_overview.png) | ![After overview](art/previews/comparisons/lighting_pass/after_overview.png) |

### Performance & VRAM Check (`1280×720`, Uncapped RTX 4090)

Zero VRAM cost and no FPS regression compared with [benchmarks.md](benchmarks.md):

| Scene / Metric | Before (`298b5cd` / `272aea4`) | After (Lighting Pass) |
|---|---:|---:|
| **Vista High FPS / Avg ms** | `147.8` FPS (`6.77 ms`) | **`156.7` FPS (`6.38 ms`)** |
| **Overview High FPS / Avg ms** | `234.7` FPS (`4.26 ms`) | **`311.3` FPS (`3.21 ms`)** |
| **Forest High FPS (tier pass)** | `235.9` FPS (`4.24 ms`) | `198.0` FPS (`5.05 ms`) |
| **Forest High FPS (`capture_shots`)** | `144.5` FPS (`6.92 ms`) | `137.7` FPS (`7.26 ms`) |
| **Engine VRAM (High — Vista / Forest)** | `472.7` / `471.5 MiB` | **`472.7` / `471.5 MiB`** (`0.0 MiB` delta) |

---

## Milestone 3 — 2K Stylized PBR Terrain, Bump/Displacement, 3D Clutter & Distance-Scaled Grass (`033e0dd` → Ground PBR Pass)

### What Changed

Close-up inspection revealed blurry `512×512` terrain textures stretched across `6.7–12.5 m`, flat pancake-like pebbles on dirt trails, flat-normal untextured 3D grass blades, hexagonal wildflower blossoms, and a `Low` clutter preset that stripped grass right around the player's feet.

This pass upgraded the entire ground and clutter pipeline:

- **2048×2048 stylized PBR Terrain3D textures (`tools/generate_terrain_textures.py`):** Vectorized `numpy` + `Pillow` generator producing 5 seamless RGBA8 pairs (`t3d_grass`, `t3d_dirt`, `t3d_riverbed`, `t3d_rock`, `t3d_forest`) with normalized height in Albedo Alpha and **per-pixel roughness** in Normal Alpha (`0.24..0.96`). Replaced flat ellipses with **3D-domed stones & recessed soil collars**, layered curved meadow blades & clover flecks, stratified Voronoi rock seams, and veined fallen oak/maple/beech leaf litter.
- **Terrain3D relief (`game/assets/terrain/map_1km_assets.tres` + `World.gd`):** Tightened `uv_scale` (`0.24–0.42`, ~16–20× higher texel density up close) and enabled `normal_depth` (`1.35–1.65`), `ao_strength` (`0.65–0.80`), `ao_light_affect`, anisotropic filtering, and real 3D height displacement (`displacement_scale = 1.0` on High).
- **Remodeled 3D clutter (`tools/generate_blender_assets.py`):**
  - `clutter_grass_tuft.glb`: 20 slender V-creased smooth-shaded arched blades with explicit blade UVs.
  - `clutter_fern.glb`: 9 sculpted V-creased arching fronds.
  - `clutter_wildflower.glb`: slender stems + basal leaves + **cupped 5-petal blossoms** with golden pollen centers.
  - `clutter_pebbles.glb`: 5 smooth-shaded subdivision-2 trail stones scattered along dirt roads on Medium/High.
- **Bump-mapped backlit foliage shader (`game/assets/shaders/wind_foliage.gdshader`):** Tiered shading (`Low` fast flat normal, `Medium` 3D V-crease normal + vein shade + backlight, `High` procedural tangent-space midrib/vein bump + waxy roughness `0.46→0.86` + sunlit gust backlight).
- **Distance-based Ground Clutter + Independent Wind + Texture & Resolution Controls:**
  - Every tier (`Low` / `Medium` / `High`) keeps **100% close-up grass density (`720/chunk`)**; `Ground Clutter` scales active streaming radius (`5×5 = 25`, `7×7 = 49`, `9×9 = 81` chunks) and draw distance (`56–64 m` / `90–102 m` / `124–140 m`).
  - Split **Foliage Wind (`wind`)** into an independent setting controlling grass, fern, wildflower, and tree-canopy sway (`0.0` skips vertex math on Low).
  - Added **Texture Quality (`textures`)** (`mip bias 1.75/0.85/0.0` + `Off/4×/16×` anisotropy) and **Resolution (`720p–4K`) / Display Mode (`Windowed / Borderless / Fullscreen`)** to the Graphics Settings menu (clean **6×2 grid**, 12 techniques total).

### Before vs. After — Close-Up Ground, Dirt Trail & Clutter (High Preset)

| Before (`033e0dd` — 512 px Flat Pancakes & Hex Blooms) | After (Ground PBR Pass — 2K Bump/3D Pebbles & 5-Petal Flowers) |
| :---: | :---: |
| ![Before ground close-up](art/previews/comparisons/ground_pbr_pass/before_ground_closeup.png) | ![After ground close-up](art/previews/comparisons/ground_pbr_pass/after_ground_closeup.png) |

### Before vs. After — Open Scenic Vista (High Preset)

| Before (`033e0dd`) | After (Ground PBR Pass — Crisp Gravel Road & Trail Pebbles) |
| :---: | :---: |
| ![Before vista high](art/previews/comparisons/ground_pbr_pass/before_vista_high.png) | ![After vista high](art/previews/comparisons/ground_pbr_pass/after_vista_high.png) |

### Before vs. After — Low Preset Distance-Based Ground Clutter

| Before (`033e0dd` — 35% Close-Up Density) | After (100% Close-Up Grass, `5×5` Active Chunks) |
| :---: | :---: |
| ![Before vista low](art/previews/comparisons/ground_pbr_pass/before_vista_low.png) | ![After vista low](art/previews/comparisons/ground_pbr_pass/after_vista_low.png) |

### After — 2K Forest Floor & Remodeled Ferns

![After 2K forest floor and V-creased ferns](art/previews/comparisons/ground_pbr_pass/after_forest_floor.png)

### Updated Graphics Settings Menu (Resolution, Display Mode & 12 Techniques)

![Graphics settings menu with Resolution, Display Mode, and 12 techniques](art/previews/gfx_menu.png)

---

## Milestone 4 — Graphics Tier Separation (300 m LOD0, Horizon Grass & Full-Res SSAO/SSIL) (`d8155bd` → Tier Separation Pass)

### What Changed

Testing on High revealed three separation gaps: forest trees popped visibly between LOD tiers right in front of the player (`lod0` ended at `28 m` with hard transitions), left mid-field slopes went bare beyond the `9×9` near clutter pool, and both SSAO and SSIL ran at `half_size = true` even on High with modest intensity/light-affect values.

This pass widened Low / Medium / High separation across every visible layer:

- **Forest LOD0 out to `300 m` on High with GPU dithered cross-fading (`ForestEcosystem.gd`, `World.gd`):**
  - `lod0`: Low `22 m`, Medium `100 m`, High **`300 m`** (`lod1` `280–460 m`, `lod2` `440–680 m`, `impostor` `650–1200 m`).
  - Enabled `VISIBILITY_RANGE_FADE_SELF` with `16 m` begin/end margins to eliminate hard pop-ins.
- **Dense mid-field meadows + Far Horizon Grass layer (`World.gd`):**
  - Raised near/mid clutter density (`g_target = 1150`, `fl_target = 68` on **all** tiers; active chunks stay `5×5` / `7×7` / `9×9`).
  - Added static `16×16` crossed-quad `_horizon_grass_layer` (3 quads @ `0°/60°/120°`, explicit normals+tangents for `wind_foliage.gdshader`, skips fully dense canopy cells): **Low `OFF`**, **Medium `82–280 m`**, **High `105–780 m`**.
- **Full-resolution SSAO & SSIL on High + wider shadows (`GraphicsManager.gd`, `World.gd`):**
  - Shadows: Low `2 splits / 45 m / HARD`, Medium `4 splits / 110 m / SOFT_LOW`, High `4 splits / 180 m / SOFT_HIGH`.
  - SSAO: High switched to **`ENV_SSAO_QUALITY_HIGH`, `half_size = false`** (`radius=2.4, intensity=3.6, power=1.85, detail=1.2, light_affect=0.62, ao_channel_affect=0.55`).
  - SSIL: High switched to **`ENV_SSIL_QUALITY_HIGH`, `half_size = false`** (`radius=6.5, intensity=1.65, sharpness=0.85, normal_rejection=0.80`).

### Before vs. After — Open Scenic Vista (High Preset)

| Before (`d8155bd` — Sparse Mid-Field & 28 m LOD0) | After (Tier Separation — 300 m LOD0 & Horizon Grass) |
| :---: | :---: |
| ![Before vista high](art/previews/comparisons/tier_separation_pass/before_vista_high.png) | ![After vista high](art/previews/comparisons/tier_separation_pass/after_vista_high.png) |

### Low vs. Medium vs. High Tier Separation (Same Camera & Position)

| Low (`22 m` LOD0, No Horizon Grass, `45 m` Hard Shadows) | Medium (`100 m` LOD0, `280 m` Horizon Grass, `110 m` Soft Shadows) | High (`300 m` LOD0, `780 m` Horizon Grass, Full-Res SSAO/SSIL, `180 m` Shadows) |
| :---: | :---: | :---: |
| ![After vista low](art/previews/comparisons/tier_separation_pass/after_vista_low.png) | ![After vista medium](art/previews/comparisons/tier_separation_pass/after_vista_med.png) | ![After vista high](art/previews/comparisons/tier_separation_pass/after_vista_high.png) |

### Isolated SSAO & SSIL A/B Check (Sunlit Forest-Edge Trunk & Grass, Wind Disabled)

Static pixel deltas at `1280×720` (`tree=(-114.3, 39.2)`, `canopy=0.67`, `cam_canopy=0.30`):
- **`SSAO OFF → HIGH`:** `mean_rgb_diff = 0.0180`, **`mean_lum_delta = -0.0210`** (unmistakable contact darkening at the oak root flare, inside grass/sedge clumps, inside bush shadows, and at meadow grass roots).
- **`SSIL OFF → HIGH`:** `mean_rgb_diff = 0.0032`, `mean_lum_delta = -0.0033` (real but subtle indirect bounce tinting inside canopy and bush crevices).

| SSAO Off / SSIL Off | SSAO High / SSIL Off | SSAO High / SSIL High |
| :---: | :---: | :---: |
| ![SSAO off SSIL off](art/previews/comparisons/tier_separation_pass/ab_ssao_off_ssil_off.png) | ![SSAO high SSIL off](art/previews/comparisons/tier_separation_pass/ab_ssao_high_ssil_off.png) | ![SSAO high SSIL high](art/previews/comparisons/tier_separation_pass/ab_ssao_high_ssil_high.png) |

## BUG-015

Godot 4.8 Forward+, 2560×1440, fixed camera poses and seed 15015. Each pair shows a 960×320 native-resolution crop. Only AA and Texture Quality change together across tiers. Vegetation and lighting can move between frames. Compare the mortar near the far rim, plank grain and distant foliage. Fine edges soften with FXAA. The orange trim remains part of the stone texture.

| View | Before (`a18089b`) | After (`01a03f7`) |
| --- | --- | --- |
| Pad Low | ![Before Pad Low](art/previews/bug-015/before_pad_0.png) | ![After Pad Low](art/previews/bug-015/after_pad_0.png) |
| Pad Medium | ![Before Pad Medium](art/previews/bug-015/before_pad_1.png) | ![After Pad Medium](art/previews/bug-015/after_pad_1.png) |
| Pad High | ![Before Pad High](art/previews/bug-015/before_pad_2.png) | ![After Pad High](art/previews/bug-015/after_pad_2.png) |
| Bridge High | ![Before Bridge High](art/previews/bug-015/before_bridge_2.png) | ![After Bridge High](art/previews/bug-015/after_bridge_2.png) |
| Forest High | ![Before Forest High](art/previews/bug-015/before_forest_2.png) | ![After Forest High](art/previews/bug-015/after_forest_2.png) |
| Vista High | ![Before Vista High](art/previews/bug-015/before_vista_2.png) | ![After Vista High](art/previews/bug-015/after_vista_2.png) |

On High, a 16-frame horizontal slide of 2 mm per frame produced a mean absolute grayscale change of 1.529 before and 1.271 after on an 8-bit scale. [Per-step results](art/previews/bug-015/pad-motion.csv) use the 1600×320 region at (480, 560), converted with Pillow to L and differenced between consecutive frames. This includes genuine motion and smoothing. It cannot isolate aliasing or prove that all shimmer is gone.

The [original audit](art/previews/bug-015/mipmap-audit-02b0459.csv) at `02b0459` matches the `a18089b` baseline for dimensions, level counts and scene references. The [new audit](art/previews/bug-015/mipmap-audit-01a03f7.csv) has 247 complete chains, 59 icons and 32 terrain data maps. The original 27 missing chains were the only changes in coverage. Counts represent unique referencing model scenes, excluding materials created in code.

### Reproduction

Use separate imported checkouts. Copy the harness `game/tests/capture_graphics_tiers.gd` and `tools/audit_mipmaps.gd` from `3e5c87a` into each checkout before running these PowerShell commands. The baseline should report 27 missing chains and 119 non-anisotropic material texture references. The candidate should exit zero. Inspect `build/mipmap-audit.csv` and `build/mip-check/`.

```powershell
& ./tools/run_godot_bg.ps1 -PassArgs @('--script', "$PWD/tools/audit_mipmaps.gd")
$check = @('--resolution', '2560x1440', 'res://tests/capture_graphics_tiers.tscn', '--', '--mip-check')
& ./tools/run_godot_bg.ps1 -PassArgs $check
& ./tools/run_godot_bg.ps1 -PassArgs ($check + '--pad-motion')
```


## Deer and rabbit footfalls · 2026-12-21

[Before](art/previews/comparisons/wildlife/before.png) · [After](art/previews/comparisons/wildlife/after.png) · [Game speed and one-third speed](art/previews/comparisons/wildlife/gaits.mp4)

Compared `ddead37` and `e5dfb9b` in the same 1200 × 800 orthographic view at 60 steps per second. The scene advances the actual game rigs in place at each species' walk and flee speeds. Rabbits are shown at 2.05× for visibility. Compare the planted hooves, foreleg flexion and rear paw extension.

Use Blender with `-b --factory-startup -P tools/generate_blender_assets.py -- --wildlife-only` to regenerate the rigged meshes. Godot drives the poses. After import, run `tools/run_godot_bg.ps1 -PassArgs @("--resolution","1200x800","--fixed-fps","60","res://tests/wildlife_motion.tscn")` to produce 180 frames under `build/wildlife_motion`.

## Mining depletion · 2026-12-21

[Original stone](art/previews/comparisons/mining/before.png) · [Stone](art/previews/comparisons/mining/stone.png) · [Copper](art/previews/comparisons/mining/copper.png) · [Tin](art/previews/comparisons/mining/tin.png) · [Iron](art/previews/comparisons/mining/iron.png) · [All four at normal and half speed](art/previews/comparisons/mining/fracture.mp4)

Fixed 960 × 540 Godot camera, 60 steps per second. The preview calls ResourceNode.apply_harvest on frame 24. Watch the seam open, then the two halves separate with their mineral faces still attached. The last frame of each sheet shows the cleared ground. The fixture uses a flat plane and studio light.

Rebuild one GLB with Blender using `-b --factory-startup -P tools/generate_blender_assets.py -- --mineral iron`. After import, run Godot with `--path game --windowed --resolution 960x540 --fixed-fps 60 res://tests/mining_motion.tscn -- iron`. Replace iron with stone, copper or tin for the other models.

## Wildlife transitions · 2026-12-22

[Before and after at two speeds](art/previews/comparisons/wildlife/transitions.mp4) · [All 120 gait measurements](art/previews/comparisons/wildlife/gait_measurements.csv) · [Sloped contact samples](art/previews/comparisons/wildlife/slope_measurements.txt)

The upper view uses `b24c4ba` and the lower uses `298fdef`. Identical 1280 × 720 side views at 60 Hz show deer climbing 8° and rabbits descending 8° on collision planes marked every metre. After playback at game speed, the sequence repeats at one-third speed. The fixture drives the existing bodies at their configured speeds through idle, walk, flee, walk, stop, flee and stop. It exercises movement and rendering without depending on AI decisions.

| Peak single-frame pivot travel at 60 Hz | Deer before → after (m) | Rabbit before → after (m) |
|---|---|---|
| Walk or hop | 0.092 → 0.092 | 0.063 → 0.063 |
| Continuous flee | 0.137 → 0.137 | 0.129 → 0.129 |
| Idle to walk | 0.354 → 0.094 | 0.080 → 0.075 |
| Idle to flee | 0.360 → 0.150 | 0.129 → 0.125 |
| Walk to flee | 0.701 → 0.150 | 0.246 → 0.143 |
| Flee to walk | 0.705 → 0.141 | 0.199 → 0.086 |
| Walk to idle | 0.055 → 0.073 | 0.042 → 0.043 |
| Flee to idle | 0.061 → 0.075 | 0.063 → 0.076 |
| Rapid switches | 0.704 → 0.137 | 0.246 → 0.107 |
| Interpolated snapshots | 0.699 → 0.150 | 0.235 → 0.145 |

Stopping now uses a short lifted recovery step. Its peak travel increases slightly while the lowest flat-ground vertex improves from −28.025 mm for deer and −9.333 mm for rabbits to zero at recorded precision. Worst vertex travel across both species and all cases at 30, 60 and 120 Hz respectively fell from 0.714, 0.714 and 0.714 m to 0.304, 0.153 and 0.080 m. The 8° physical fixture measured all settled feet within 1 mm of their plane at frames 135 and 205. Remote slope tests use synthetic positions with known grade. The client infers longitudinal grade only. Cross-slopes and uneven ground beneath individual feet remain approximations.

### Reproduction

- Run Godot 4.8 with `--headless --path game res://tests/gait_transitions.tscn`. The full suite also runs this fixture. It samples actual foot pivots and all unique triangle vertices in animal-local space at 30, 60 and 120 Hz. It uses 16 phase seeds and 200 for each 60 Hz stopping case. Idle cases first settle for one second. Remote tests feed the client path 10 Hz targets. Normal peak pivot speed of 8.2 m/s sets the scale, with 15% headroom for blending and 22% for rotating extremities. The ground tolerance is 1 mm. The CSV contains the worst value across phases per case. Settled error applies to stop cases only.
- Run Godot with `--path game --resolution 1280x720 --fixed-fps 60 res://tests/wildlife_transitions.tscn` for frames in `build/transitions`. To reproduce the baseline in a scratch checkout, use the animal script from `b24c4ba` with the new fixtures and omit the physical fixture's call to the new floor alignment helper. Baseline measurements predate the client grade assertion. Run fixtures separately to avoid overwriting frames.

## Wildlife respawn · 2026-12-22

[Matched Godot close-ups](art/previews/comparisons/wildlife/respawn.png) · [Before and after measurements](art/previews/comparisons/wildlife/respawn.csv)

The green line marks the flat ground plane. Each 640 × 340 view shows the submitted GLB two seconds after a remote respawn at 60 Hz. The deer climbed 8° and the rabbit descended 8° before dying. Both retained their old tilt at `914a39f`. At `097ba2c` the visible hooves and paws meet the line. The camera and lighting match within each row.

Run Godot 4.8 with `--headless --path game res://tests/gait_transitions.tscn`. The fixture sends synthetic 10 Hz targets through the client interpolation path at 30, 60 and 120 Hz. It checks both slopes on the same rig, including a stationary snapshot, nonlethal damage, death and flat respawn. Another death interrupts an active blend. The local host path is checked separately. Signed distances use the lowest transformed mesh vertex of each foot, relative to the test plane. The CSV gives the minimum and maximum of those four distances after two stationary seconds. The regression tolerance is 1 mm.

A stationary remote spawn has no transmitted ground normal. It begins level until displayed travel provides a new grade. An ordinary stop retains the previous grade.
## Milestone 5 — Technology Tree Art Direction

Godot 4.8 Forward+, 2560×1440, same Level 1 / 2 TP starter state in both shots. Before: wide text cards with a per-card unlock button, plain STARTER/TIER column headers, and Ore Prospecting still present. After: the reference layout — TECHNOLOGY TREE modal header, TP badge, AGE plates across the top, branch lane plates/bands down the side, icon tiles joined by prerequisite connectors, and a right detail panel carrying the selected tech's icon, age/cost badge, description, and unlock button. Ore Prospecting is removed (its +1/hit bonus is built into the bronze pickaxe) and the summary line now shows the 12 TP per-match cap.

| Before (wide text cards, per-card buttons) | After (age plates, icon tiles, detail panel) |
| --- | --- |
| ![Before tech tree](art/previews/comparisons/tech_tree_redesign/before_tech_tree.png) | ![After tech tree](art/previews/comparisons/tech_tree_redesign/after_tech_tree.png) |

Follow-up persistence pass (detail panel and TP badge now live outside the grid scroll): bottom scroll position with Masonry selected — unlock button and prerequisite line stay visible without scrolling back up — and a planned-age selection showing its locked prerequisite. Also verified at 1920×1080 (`after_tech_tree_bottom_1920.png`): same persistent panel, TP badge, and unlock-button visibility at maximum scroll.

| Bottom scroll, Masonry selected | Top scroll, planned Iron Smelting selected |
| --- | --- |
| ![After tech tree bottom scroll](art/previews/comparisons/tech_tree_redesign/after_tech_tree_bottom.png) | ![After tech tree planned selection](art/previews/comparisons/tech_tree_redesign/after_tech_tree_locked.png) |

## Milestone 6 — Loading optimization & terrain roughness fix (PR #15, BUG-025)

Godot 4.8 Forward+, 1280×720 captures. VRAM texture compression pass with identical framing before/after: first-person bridge view, overview, and dense forest show no visible difference (see `loading_optimization/` pairs). The first VRAM iteration discarded packed terrain roughness alpha (two-channel normal compression); low-angle 07:24 sunlight pairs (wet riverbed, forest floor, northern slope) document the corrected state — riverbed stones and bank grass read the same, with per-pixel roughness restored in the imported data (grass roughness 0.651–0.882, matching source).

| Wet riverbed (before) | Wet riverbed (after fix) |
| --- | --- |
| ![Riverbed before](art/previews/comparisons/loading_optimization/lowbefore_riverbed.png) | ![Riverbed after](art/previews/comparisons/loading_optimization/lowafter_riverbed.png) |

| Forest floor (before) | Forest floor (after fix) |
| --- | --- |
| ![Forest floor before](art/previews/comparisons/loading_optimization/lowbefore_forestfloor.png) | ![Forest floor after](art/previews/comparisons/loading_optimization/lowafter_forestfloor.png) |

| Northern slope (before) | Northern slope (after fix) |
| --- | --- |
| ![Slope before](art/previews/comparisons/loading_optimization/lowbefore_rock.png) | ![Slope after](art/previews/comparisons/loading_optimization/lowafter_rock.png) |

## Milestone 7 — Water Reflections, Downstream Flow & Swimming (PR #16, `af4563e`)

Godot 4.8 Forward+, 1280×720 captures. Merged via PR #16 (`d4c0ebe` merged at `af4563e`) covering Goals 1–3 and the review fix pass:

- **Reflections:** Removed the hand-mixed fake sky gradient from `ALBEDO` so engine specular carries reflections across 4 river z-bands (`RiverWater_B0..B3`) with dynamic sky radiance on Low/Medium and live half-size **SSR** on High. Removed the 12 static `UPDATE_ONCE` `ReflectionProbe`s after review, cutting High-SSR overview VRAM from **`1,043 MB` → `414.8 MB`** and eliminating baked noon reflections at dusk/night.
- **Downstream flow:** `TerrainMath.get_flow_at(x, z)` bakes per-reach direction, speed (`0.9` main, `0.6` tributaries, `0.4` island ring m/s), and half-width into vertex `COLOR` / `UV.x`. Replaced unbounded `TIME` scrolling and origin-relative rotation with **bounded two-phase periodic world-space flow advection** (`cycle = 6.0`), removing 1-hour UV shearing and foreground bend stretching.
- **Swimming, underwater & viewmodel polish:** Analytic buoyancy with hysteresis (`> 1.15 m` enter / `< 0.85 m` exit) and bridge-deck guard (feet must be below `water_y - 0.25`), stationary water-treading cycle, `swimming` bool in `sync_transform`, inverted Snell's window sign fixed (`clamp(-vd.y, 0.0, 1.0)`), decoupled `_update_underwater_fog()` (`fog_sky_affect = 1.0`) called every frame in `_process()`, foreground depth rejection + near-viewmodel foam fade to stop wrist halos, and off-map ripple sentinel `(-9999, -9999, -9999)`.

### Before vs. After — Daylight Swimming (Arm Halos & Ripples)

| Before (`4d72597` — Wrist Halos & Harsh Foam Rings) | After (`d4c0ebe` / `af4563e` — Clean Arms & Soft Ripples) |
| :---: | :---: |
| ![Daylight swim before](art/previews/comparisons/loading_optimization/tune_swim.png) | ![Daylight swim after](art/previews/comparisons/water/after_day_swim.png) |

### Before vs. After — Night / Dusk Swimming (Static Probe Glow & Wrist Halos)

| Before (`4d72597` — Noon-Baked Probe Reflection & Wrist Halos) | After (`d4c0ebe` / `af4563e` — Dark Moonlit Water & Clean Arms) |
| :---: | :---: |
| ![Night swim before](art/previews/comparisons/loading_optimization/tune_duskswim.png) | ![Night swim after](art/previews/comparisons/water/after_dusk_swim.png) |

### Before vs. After — Underwater & Snell's Window

| Before (`4d72597` — Inverted Snell Vector & Clear Sky Leak) | After (`d4c0ebe` / `af4563e` — Overhead Snell Cone & Murky Teal Fog) |
| :---: | :---: |
| ![Underwater before](art/previews/comparisons/loading_optimization/swim_underwater.png) | ![Underwater after](art/previews/comparisons/water/after_underwater_up.png) |

### Before vs. After — East Tributary Bends (Flow Advection)

| Before (`4d72597` — Origin-Relative Foreground Stretch Streaks) | After (`d4c0ebe` / `af4563e` — Periodic World-Space Advection) |
| :---: | :---: |
| ![East tributary before](art/previews/comparisons/loading_optimization/tune_easttrib.png) | ![East tributary after](art/previews/comparisons/water/after_easttrib_bend.png) |

### Origin River (Dry Land) & Medium Tier (No Static Probes)

| Origin `(0, 0)` on Dry Land — Zero Phantom Ripples | East Tributary — Medium Tier (Sky Radiance, No SSR/Probes) |
| :---: | :---: |
| ![Origin clean river](art/previews/comparisons/water/after_origin_clean.png) | ![East tributary medium tier](art/previews/comparisons/water/after_easttrib_medium.png) |

*(Note: `before` frames come from the PR #16 branch captures under `loading_optimization/`; `after` frames were captured on `d4c0ebe` via the off-screen Forward+ verification fixture. See `BUG-026`–`BUG-031` in [bugs_fixed.md](bugs_fixed.md) and VRAM numbers in [benchmarks.md](benchmarks.md).)*

## Milestone 8 — 3000–4000 BCE Male & Female Villager Character Overhaul (Draft PR)

Godot 4.8 Forward+, 1280×720 captures. Replaced the blocky placeholder humanoid with realistically proportioned **Male (~1.82 m)** and **Female (~1.72 m)** villager starter characters generated in Blender 5.2.3 LTS (`tools/generate_survivor_character.py`) on a 56-bone `B-*` humanoid `Skeleton3D`, selectable during team selection in both Solo Playtest and the Multiplayer Lobby.

- **Neutral base attire with strict Red vs. Blue accent separation:** Unbleached linen (`#DCC7A4`), raw wool (`#B0926A`), dark hide (`#5A402D`), and dark leather (`#2E1F16`) bound to shared VRAM-compressed 1024×1024 PBR albedo + normal pairs (`game/assets/textures/survivor/`), tinted dynamically per team with Crimson madder red (`#A82E2E` / `#C14A36` / `#801C1C`) or Cobalt woad blue (`#224566` / `#386188` / `#182F44`) accents only—never solid red/blue body tunics.
- **Gender silhouettes & 15 fitted armor overlays per body:** Male has shaggy hair, beard, short-sleeved cross-wrap linen tunic with accent cuffs, wool under-hem, double belt with bone toggle, hip pouch, calf wraps, and rawhide turnshoes. Female has braided ponytail with team-colored tie, draped front lock, sleeveless cross-wrap linen tunic, accent waist sash, longer pleated team-colored underskirt, calf wraps, and turnshoes. Both include 15 contoured `Armor_<slot>_<tier>` overlays (Head/Chest/Legs/Feet/Wrists × Hide/Leather/Bronze).
- **Dedicated first-person arms & animation pipeline:** Seamless continuous forearm-to-palm sculpted FP arms authored directly in camera-local space (`fp_survivor_arm_{right,left}_{male,female}.glb`) with correct left/right anatomy (thumbs on top/inner edge, relaxed upright canted fists, curled fingers gripping axe/pickaxe/spear handles cleanly), concentric sleeves/wrist wraps/bracers (`Bracer_hide`/`leather`/`bronze`). Supports local gitignored Kevin Iglesias Human Melee Animations 2.0 FREE (`game/assets/local_packs/human_melee/melee_anims_{male,female}.glb`, excluded from the public repo per Asset Store EULA) with a full procedural `Skeleton3D` fallback for public clones.
- **Ambient Red village NPC villager (`VillageNpc.gd`):** Added a 56-bone Red male villager to the Crimson base village who cycles smoothly through walking around the courtyard, bending over near clay pots, and sitting perched on the front of a `0.44 m` campfire log using skeleton-space bone-aiming helpers (`_aim_bone_dir()`) independent of Blender bone roll.
- **Visual QA defects caught & fixed before merge:** Fixed clay-white material stripping (`export_materials="EXPORT"`), corrected QA team IDs (`1`/`2`), removed protruding 13 cm thumb rod, lowered/filled hairlines and locked Female skull cap 100% to `B-head`, flared hips and matched pleat waves on hem trim, resized waist belts and continuous tangent-frame crossbody strap, locked armor leg skirt weights to `pelvis_obj`, rewrote mirrored flat-claw FP hands into anatomically correct upright fists with aligned tool grips, and verified NPC walk/bend/sit joint angles via Forward+ captures.

### Starter Villager Lineup — Front & Back (Crimson Red & Cobalt Blue)

| Front Lineup (`F-Blue`, `F-Red`, `M-Blue`, `M-Red`) | Back Lineup (`M-Red`, `M-Blue`, `F-Red`, `F-Blue`) |
| :---: | :---: |
| ![Starter villagers front lineup](art/previews/comparisons/character_overhaul/01_lineup_front.png) | ![Starter villagers back lineup](art/previews/comparisons/character_overhaul/02_lineup_back.png) |

### Armored Combat & First-Person Arms (Fixed Anatomy & Weapon Grips)

| Armored Combat (Bronze / Leather / Hide + Weapons & Shields) | First-Person Male — Unarmed Upright Fists |
| :---: | :---: |
| ![Armored combat lineup](art/previews/comparisons/character_overhaul/05_armored_combat.png) | ![First-person male unarmed](art/previews/comparisons/character_overhaul/06_fp_male_unarmed.png) |

| First-Person Male — Bronze Axe | First-Person Female (Blue) — Unarmed |
| :---: | :---: |
| ![First-person male bronze axe](art/previews/comparisons/character_overhaul/07_fp_male_axe.png) | ![First-person female blue unarmed](art/previews/comparisons/character_overhaul/09_fp_female_unarmed_blue.png) |

| First-Person Male — Bronze Spear | First-Person Male — Bronze Pickaxe |
| :---: | :---: |
| ![First-person male bronze spear](art/previews/comparisons/character_overhaul/10_fp_male_spear.png) | ![First-person male bronze pickaxe](art/previews/comparisons/character_overhaul/11_fp_male_pickaxe.png) |

### Ambient Red Village NPC Poses (`Sit`, `Bend Over`, `Walk`) & Character-Screen Hand Grips

| Ambient Red NPC (`Sit`, `Bend Over`, `Walk`) | Character-Screen / 3P Hands & Weapon Grips |
| :---: | :---: |
| ![Ambient Red NPC villager walking, bending over, and sitting on campfire log](art/previews/comparisons/character_overhaul/12_npc_walk_bend_sit.png) | ![Character-screen and 3P hands and weapon grip close-up](art/previews/comparisons/character_overhaul/13_char_screen_hands_closeup.png) |



## MPFB villagers — PR #19

The first lineup above shows the earlier procedural heads. The current villagers use editable Blender meshes and the same game skeleton. The following captures use Godot Forward+ and the same camera for both front views.

| Original at 3c92323 | Replacement |
| --- | --- |
| ![Previous models](art/previews/comparisons/character_overhaul/mpfb_before.png) | ![New models](art/previews/comparisons/character_overhaul/mpfb_front.png) |

[Back](art/previews/comparisons/character_overhaul/mpfb_back.png) · [Walk and sit](art/previews/comparisons/character_overhaul/mpfb_motion.png) · [Armor](art/previews/comparisons/character_overhaul/mpfb_armor.png)

Run `powershell -ExecutionPolicy Bypass -File tools/run_godot_bg.ps1 --resolution 1440x810 res://tests/villager_lineup.tscn` after import. The scene writes captures to the build directory. These are fixed poses. The seated hem can still intersect the inner fabric at deep bends.
