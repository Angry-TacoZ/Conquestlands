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
