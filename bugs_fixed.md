# Conquestlands — Bugs Fixed Log

Dedicated register of confirmed defects, root causes, fixes, and verification results across **Conquestlands** (`Godot 4.8`, `Forward+` Vulkan).

| ID | Date | Commit | Symptom | Root Cause | Status |
|---|---|---|---|---|---|
| `BUG-001` | 2026-12-18 | `ab6c055` | Unlocking Stone Tools in `[T]` still showed locked in `[C]` | `sync_player_state` `call_local` RPC wiped host/solo `unlocked_techs` array reference | Fixed & Verified |
| `BUG-002` | 2026-12-19 | `fcb35bc` | Unlabeled stone clumps next to collectible `Loose Stone` looked un-interactable | Decorative `PebbleClutter` and under-embedded boulders resembled collectible nodes | Fixed & Verified |
| `BUG-003` | 2026-12-19 | `3321aed` | Two tree species melded together in the same spot | `ResourceNode` spawned default `pine_0.scn` inside `_ready()` before `setup_multimesh_tree()` ran | Fixed & Verified |
| `BUG-004` | 2026-12-19 | `3321aed` | Shimmering / aliased forest-floor textures at distance | `t3d_forest_albedo/normal.png.import` had `mipmaps/generate = false` | Fixed & Verified |
| `BUG-005` | 2026-12-20 | `7f2b256` | Runtime script error toggling Terrain3D shadow casting | `Terrain3D` extends `Node3D`; property is `cast_shadows` (plural), not `cast_shadow` | Fixed & Verified |
| `BUG-006` | 2026-12-20 | `298b5cd` | Windows WDDM VRAM counter returned `0` samples | Console launcher stub spawns a child `win64.exe` process that owns the GPU context | Fixed & Verified |
| `BUG-007` | 2026-12-20 | `033e0dd` | Dark olive horizon band & crushed black forest interior shadows | First lighting pass darkened `ground_horizon_color` below sky horizon and cut forest ambient to `0.34` | Fixed & Verified |
| `BUG-008` | 2026-12-20 | `90774b7` | Automated test/capture windows stole mouse cursor and desktop focus | `World._ready()` always captured cursor & launched windows on primary monitor with live audio | Fixed & Verified |
| `BUG-009` | 2026-12-20 | `d8155bd` | Legacy unused `tree_*.glb` files re-exported by Blender generator | Generator still wrote pre-Cosmo tree files alongside active `cosmo_trees` assets | Fixed & Verified |
| `BUG-010` | 2026-12-20 | `0e63f45` | SSAO/SSIL A/B trunk test shots framed the rippling river instead of a tree base | `_find_sunlit_edge_tree()` checked canopy directly at the trunk center (`> 0.52`), falling back to riverbank | Fixed & Verified |
| `BUG-011` | 2026-12-20 | `d1000f1` | Grass stopped abruptly in a straight line at the `±500 m` playable border | `_is_clutter_excluded()` and `_build_horizon_grass_layer()` stopped at `±495–496 m` while Terrain3D extended to `±640 m` | Fixed & Verified |
| `BUG-012` | 2026-12-20 | `8bb2ec8` | `HUD.gd` failed to parse & out-of-tree `Player.grant_xp()` crashed on `null` multiplayer | New `TalentTreeView` class wasn't in class cache yet; `push_player_state()` assumed `multiplayer != null` | Fixed & Verified |
| `BUG-013` | 2026-12-20 | `ee8d08b` | Remote teammates and enemies were invisible to other players in multiplayer | `Player._build_rig()` put **all** players' `_tp_root` meshes on Visual Layer 2, while cameras use `cull_mask = 5` (Layers 1 + 3 only) | Fixed & Verified |
| `BUG-014` | 2026-12-20 | `ee8d08b` | Decorative gray trail pebbles next to `Loose Stone (+2 Stone)` looked like uncollectible pickups | `TrailPebbleClutter` reused bright gray stone shading at `0.65–1.35×` scale right along dirt paths | Fixed & Verified |
| `BUG-015` | 2026-12-20 | `01a03f7` | Spawn pad bricks shimmer/alias at 1440p with no visible improvement from Low to High AA | 27 non-icon 3D textures have `mipmaps/generate=false`, `StandardMaterial3D` defaults to non-anisotropic filter `3` (ignoring viewport AF), and High AA (`2x MSAA` only) does not antialias interior texture patterns | Fixed & Verified |
| `BUG-016` | 2026-12-20 | `b7e4200` | Multiplayer launches truncate project paths containing spaces | PowerShell joins `Start-Process` arguments without preserving the project path as one argument. | Fixed & Verified |
| `BUG-017` | 2026-12-20 | `PR #2` | Changing only `--share-dir` removes the previous share’s local archive | CLI reuses a single local root while retention only counts ZIPs from the selected share. | Fixed & Verified |
| `BUG-018` | 2026-12-20 | `PR #2` | A failed package can become LATEST without metadata | ZIP publication precedes local copy, retention and index update. A live download locks the oldest ZIP on Windows and aborts retention. | Fixed & Verified |
| `BUG-019` | 2026-12-20 | `PR #2` | Unrelated files enter shared builds | Packaging selects every file in the Windows output directory after checking the required pair. | Fixed & Verified |
| `BUG-020` | 2026-12-20 | `PR #3` | Researching Stone Smelter left no build option in `[C]`, showing only a greyed-out `Smelt Bronze` bar | `Stone Smelter` wasn't in `TechTree.RECIPES` or surfaced as a structure row in `[C]`, lacked hints, and placement only allowed claimed Territory Node rings (not Base Camp/Village) | Fixed & Verified |
| `BUG-022` | 2026-12-21 | `e5dfb9b` | Walking deer floated above the ground during a stride | Rigid legs rotated with no foot compensation and a positive body bounce | Fixed & Verified |
| `BUG-023` | 2026-12-22 | `298fdef` | Wildlife feet snap on gait changes and sink when stopping | Immediate stride switch and independent joint easing | Fixed & Verified |
| `BUG-024` | 2026-12-22 | `097ba2c` | Remote wildlife retains slope tilt after respawn | Stationary clients retain the previous life’s visual floor transform | Fixed & Verified |
| `BUG-025` | 2026-12-22 | `PR #15` | Terrain loses per-pixel roughness variation (all terrain surfaces uniformly rough) | PR #15 VRAM pass set `compress/normal_map=1` on the five packed Terrain3D normal textures; two-channel normal compression discards alpha, where the generator packs roughness (`t3d_*_normal.png`) | Fixed & Verified |
| `BUG-026` | 2026-12-23 | `4d72597` (`PR #16`) | Walking on bridges over deep river channels falsely triggered swimming, swim pose, and ripple rings | Swim entry checked terrain water depth (`water_y - bed_y > 1.15 m`) alone without checking whether the player's feet were actually below the water surface | Fixed & Verified |
| `BUG-027` | 2026-12-23 | `d4c0ebe` (`PR #16`) | Flow shader UVs sheared over long matches and stretched into streaks on tributary bends | Unbounded `TIME * flow_speed_mps * lat_profile` diverged center vs. bank phase over 1-hour matches, and origin-relative `dot(xz, flow_dir)` stretched across vertex-interpolated bends | Fixed & Verified |
| `BUG-028` | 2026-12-23 | `d4c0ebe` (`PR #16`) | 12 static `ReflectionProbe`s doubled VRAM (`507 → 1,043 MB`), showed noon water at night, and ignored runtime tier switches | Static `UPDATE_ONCE` probes only spawned during `_ready()` on Medium+ and never rebaked across the 24h cycle or freed when switching to Low | Fixed & Verified |
| `BUG-029` | 2026-12-23 | `d4c0ebe` (`PR #16`) | Underwater Snell's window cone missing, daylight sky leaked through teal fog, and fog froze when time-of-day paused | `VIEW` points toward the underwater camera (`vd.y < 0`), `fog_sky_affect` stayed `0.08`, and underwater fog only ran inside `_apply_time_of_day()` | Fixed & Verified |
| `BUG-030` | 2026-12-23 | `d4c0ebe` (`PR #16`) | Permanent phantom ripple rings radiated from `(0, 0)` in the main river on dry land; negative `sin()` erased shore foam | Non-swimming sentinel `Vector3(0, -9999, 0)` ignored `.y` in `distance(xz, player_pos.xz)`, and `(0, 0)` sits inside the main river channel | Fixed & Verified |
| `BUG-031` | 2026-12-23 | `d4c0ebe` (`PR #16`) | Submerged first-person arms created bright refraction and shore-foam halos; stationary swimming froze limbs mid-stroke | Layer 3 arms distorted/triggered shallow foam in adjacent water pixels; `_stride_phase` stopped advancing when horizontal speed was near zero | Fixed & Verified |

---

## Detailed Notes

### `BUG-001` — Tech unlock desync on Host/Solo (`ab6c055`)
- **Files:** `game/scripts/gameplay/Player.gd`
- **Fix:** Cloned arrays properly across `call_local` RPC boundaries so unlocking a tech in `[T]` stays immediately visible in `[C]`.

### `BUG-002` — Uncollectible stone clump lookalikes (`fcb35bc`)
- **Files:** `game/scripts/gameplay/World.gd`, `game/scripts/gameplay/ResourceNode.gd`
- **Fix:** Removed misleading scattered clumps and embedded stone/ore boulders solidly into terrain height.

### `BUG-003` — Melded dual-species trees (`3321aed`)
- **Files:** `game/scripts/gameplay/World.gd`, `game/scripts/gameplay/ResourceNode.gd`
- **Fix:** Set `use_shared_multimesh = true` inside `setup_multimesh_tree()` *before* calling `add_child()`, preventing `_ready()` from instantiating default pine geometry on top of Cosmo trees. Also replaced stale `"pine"` fallback key with `"oak"`.

### `BUG-011` — Abrupt grass cutoff at playable border (`d1000f1`)
- **Files:** `game/scripts/gameplay/World.gd`, `game/scripts/gameplay/ForestEcosystem.gd`
- **Fix:** Extended clutter bounds to `TERRAIN_VISUAL_HALF_EXTENT = 634.0` (while keeping collision walls at `±500 m`), excluded bare alpine peaks above `42 m`, expanded horizon grass to a `20×20` grid, and faded `sample_canopy()` linearly to `0.0` outside forest bounds.
- **Verification:** Off-screen screenshot looking west past `x = -500 m` showed continuous rolling grass (`51,685` outer instances); `test_runner.tscn` **647/647** passed.

### `BUG-013` — Remote players invisible in multiplayer (`ee8d08b`)
- **Files:** `game/scripts/gameplay/Player.gd`, `game/scripts/gameplay/SurvivorRig.gd`
- **Fix:** In `_update_local_or_remote_setup()`, remote players now render `_tp_rig` on **Visual Layer 1** (`SHADOW_CASTING_SETTING_ON`, nameplate visible), while the local player's `_tp_rig` stays on Visual Layer 1 with **`SHADOW_CASTING_SETTING_SHADOWS_ONLY`** (casts full-body shadows without blocking the first-person camera).
- **Verification:** Unit tests assert remote `layers == 1`, `SHADOW_CASTING_SETTING_ON`, `nameplate.visible == true`, and local `SHADOW_CASTING_SETTING_SHADOWS_ONLY`, `nameplate.visible == false`.

### `BUG-014` — Trail pebbles confused with collectible `Loose Stone` (`ee8d08b`)
- **Files:** `game/scripts/gameplay/World.gd`
- **Fix:** Assigned dedicated warm earthy gravel material (`_pebble_mat`: `Color(0.54, 0.44, 0.34)`, roughness `0.92`) and scaled `TrailPebbleClutter` down to flat road gravel (`0.24–0.44` horizontal, `0.28–0.42×` vertical, sunk `0.018 m` into dirt) so pebbles blend visually with the dirt trail instead of reading like gray collectible rock piles.
- **Verification:** Visual close-up screenshot (`trail_rocks_fixed.png`) + unit test confirming gravel material & compact scale bounds (`x <= 0.50`, `y <= 0.25`).

### `BUG-015` — Spawn pad 1440p texture aliasing & bypassed anisotropic filtering (`01a03f7`)
- **Files:** `game/assets/textures/*.import` (25 files), `game/assets/models/cosmo_trees/bark_birch.png.import`, `game/assets/models/cosmo_trees/branchlet_autumn.png.import`, `game/scripts/gameplay/World.gd`, `game/scripts/autoload/GraphicsManager.gd`, and runtime `StandardMaterial3D` / `.glb` materials.
- **Confirmed Root Cause:** Missing mipmaps (`HAS_MIP=false` on `stone_brick.png` and 26 other non-icon 3D textures), `StandardMaterial3D.texture_filter` defaulting to `3` (`LINEAR_WITH_MIPMAPS`) instead of `5` (`LINEAR_WITH_MIPMAPS_ANISOTROPIC`), and High AA using `2x MSAA` only (which does not filter interior texture detail). `stone_brick.png` also carries a top-edge riveted wall-trim band that repeats as thin orange stripes across the flat pad.
- **Fix** — Generated the 27 missing mip chains. Enabled viewport-controlled anisotropy in `World.gd` and in 27 textured GLBs via `game/tools/import_model_materials.gd`. High now combines 2× MSAA and FXAA in `GraphicsManager.gd`. The decorative trim is unchanged.
- **Verification** — `tools/audit_mipmaps.gd` reported zero failures across 338 rows. `game/tests/run_tests.gd` passed 689 checks. Both peers loaded the world, and the Windows export booted. See [captures](visual_comparisons.md#bug-015) and [timings](benchmarks.md#bug-015) for tradeoffs. Existing Terrain3D camera and export errors and shutdown resource diagnostics remain.

### `BUG-016` — Multiplayer launch paths containing spaces (`b7e4200`)
- **Files** — `tools/launch_local_test.ps1` and `tools/test_multiplayer_loopback.ps1`.
- **Fix** — Quote the project path for both processes in each launcher. Give each loopback run its own log directory and require both peers to confirm world load.
- **Verification** — Both peers exited 1 on the spaced path before the fix. Afterward, both reported world load and exited 0 with and without spaces. Each GUI launch produced two responsive Conquestlands windows. A zero-exit stub without world load messages correctly failed verification.

### `BUG-017` — Changing `--share-dir` pruned another share's local archive (`PR #2`)
- **Files** — `tools/serve_builds.py`, `tools/test_build_distributor.py`, `README.md`.
- **Fix** — Custom `--share-dir` values now default to `<share_dir>/local_builds` (preserving `build/share` + `build/local_builds` for the default layout), and retention only removes local folders paired with that share's expired ZIPs (comparing resolved paths).
- **Verification** — `test_cli_shares_preserve_each_others_local_builds` and `test_prune_only_matching_archives_with_explicit_local_root` pass.

### `BUG-018` — Failed package or active Windows download lock could corrupt LATEST / metadata (`PR #2`)
- **Files** — `tools/serve_builds.py`, `tools/test_build_distributor.py`.
- **Fix** — Stages both the local snapshot and ZIP from the same snapshot, writes the local folder and `.builds_index.json` *before* atomically publishing the ZIP filename, rolls back on publish/index/copy failure, defers locked ZIP/local-folder pruning to the next build, and handles concurrent deletion safely in `list_builds()` and HTTP serving.
- **Verification** — `test_failed_package_preserves_previous_release`, `test_locked_download_retries_pruning_on_next_package`, `test_locked_local_cleanup_retried_after_close`, and unmocked `test_real_windows_file_lock_during_concurrent_download_and_packaging` pass on Windows.

### `BUG-019` — Unrelated files in `build/windows/` leaked into distributed archives (`PR #2`)
- **Files** — `tools/serve_builds.py`, `tools/test_build_distributor.py`.
- **Fix** — Packages exclusively `REQUIRED_FILES` (`Conquestlands.exe` and `libterrain.windows.release.x86_64.dll`) into both the ZIP and local build folder.
- **Verification** — `test_only_required_artifacts_are_distributed` confirms extra files (`notes.txt`, `.debug`, `previous.exe`) are excluded from both outputs.

### `BUG-020` — Stone Smelter unbuildable from `[C]` & restricted to node rings (`PR #3`)
- **Files** — `game/scripts/autoload/TechTree.gd`, `game/scripts/gameplay/World.gd`, `game/scripts/gameplay/Player.gd`, `game/scripts/ui/HUD.gd`, `game/tests/run_tests.gd`.
- **Fix** — Added a `BUILD STRUCTURES (Direct Placement)` section at the top of `[C]` for `Stone Smelter` (`Place [6]`, `8 Stone, 2 Wood`), `Wood Palisade` (`Place [5]`), and `Bronze-Stone Wall` (`Place [5]`); updated Smelt Bronze header, `TechTree` descriptions, and the live build HUD prompt (priority above pickup/tree prompts) with exact cost and placement status; allowed placing `Stone Smelter` at the player's own Base Camp / Village (off the stone spawn pad, excluding enemy camps; walls remain Territory Node rings only); and replicated grounded `s.global_position` in `server_handle_place_structure()`.
- **Verification** — `710/710` headless unit tests pass (15 new assertions covering `[C]` locked/Need Res/Place `[6]` states, `enter_build_mode()`, spawn-pad/enemy/wall rejections, Base Camp smelter placement, and bronze smelting), plus 2-process ENet loopback pass.

### BUG-022 — Deer walk contact

- Changed the Blender wildlife generator, both animal GLBs, Animal.gd and run_tests.gd. The rig solves for a moving contact point relative to the torso using distance travelled.
- At 200 samples on a level plane, the walking deer kept at least one hoof within 1 mm of the ground. Each gait compensated for a 5 cm forward step during stance. See the [comparison](art/previews/comparisons/wildlife/gaits.mp4). No terrain sampling for individual feet.

### BUG-023 — Wildlife gait changes and settling

- `298fdef` updates Animal.gd to match the supporting foot, blend targets before the leg solver and compensate for breathing and ground tilt. Character travel and AI are unchanged.
- run_tests.gd and the gait_transitions and wildlife_transitions fixtures check the original GLBs. At 60 Hz, deer walk-to-flee fell from 0.701 to 0.150 m per frame and rabbit hop-to-flee from 0.246 to 0.143 m. Flat-ground settling stayed within 1 mm across 200 starting phases per gait. See [measurements and limits](visual_comparisons.md#wildlife-transitions--2026-12-22).

### BUG-024 — Stale terrain alignment across wildlife lives

- At `914a39f`, a remote animal on an 8° slope retained the old tilt and capsule height correction after dying and reappearing on level ground. Stationary interpolation supplies no grade to replace that transform.
- `097ba2c` resets the visual transform, stride and idle phases, displayed speed, and leg blend on the dead-to-alive edge in Animal.gd. Host respawn uses the same reset. Ordinary snapshots, stops and nonlethal health updates keep the slope.
- gait_transitions.gd and run_tests.gd cover deer and rabbits at 30, 60 and 120 Hz, including repeated cycles and death while blending. All 120 standalone checks passed. [Signed sole measurements](art/previews/comparisons/wildlife/respawn.csv) and [matched views](art/previews/comparisons/wildlife/respawn.png) show zero retained tilt and less than 0.001 mm of flat contact error after two seconds.

### BUG-025 — Packed terrain roughness discarded by two-channel normal compression (`PR #15`)

- **Files:** `game/assets/terrain/textures/t3d_{grass,dirt,forest,riverbed,rock}_normal.png.import`, `game/tests/run_tests.gd`.
- **Root cause:** `tools/generate_terrain_textures.py` packs per-pixel roughness into the alpha channel of the five Terrain3D normal PNGs (and height into albedo alpha). The PR #15 VRAM pass set `compress/normal_map=1` on every `*normal*` texture; that two-channel mode discards alpha, so imported roughness read 1.00 everywhere (grass source 0.651–0.894, imported 1.000). Audit of all 124 normal PNGs showed exactly these five carry varying alpha; the other 119 are constant 255 and are safe as two-channel.
- **Fix:** The five packed terrain normals now use `compress/mode=2` with `compress/normal_map=2` (full RGBA VRAM compression, same engine format 19 / `.s3tc.ctex` variant as the terrain albedos, 5.33 MB each). Conventional normal maps keep `normal_map=1`. The texture-policy test now distinguishes packed terrain maps and behaviorally decompresses all ten terrain normal/albedo imports, asserting sampled alpha varies and matches source within tolerance.
- **Verification:** Imported alpha ranges after fix match source (grass 0.651–0.882, dirt 0.498–0.929, forest 0.557–0.941, riverbed 0.239–0.553, rock 0.576–0.957; mean abs diff ≤0.005). Full suite 1906 passed including behavioral alpha checks. Low-angle before/after captures in `art/previews/comparisons/loading_optimization/`.

### `BUG-026` — Walking on bridges falsely triggered swimming (`4d72597` / `PR #16`)
- **Files:** `game/scripts/gameplay/Player.gd`, `game/scripts/gameplay/World.gd`, `game/tests/run_tests.gd`.
- **Root cause:** Initial swim entry checked terrain depth (`water_y - bed_y > 1.15 m`) without checking player elevation, so crossing bridges over deep channels triggered buoyancy, swim pose, and ripple rings.
- **Fix:** Entry now requires `global_position.y < water_y - 0.25` (exit if `> water_y + 0.2`), and the ripple uniform tracks the player only while `is_swimming` is true.
- **Verification:** Regression tests in `run_tests.gd` confirm walking on `CitadelBridge_West` stays grounded without swimming while dropping under the bridge enters swim.

### `BUG-027` — Flow-shader UV shearing over 1-hour matches & bend stretching (`d4c0ebe` / `PR #16`)
- **Files:** `game/assets/shaders/river_water.gdshader`.
- **Root cause:** `along_scroll = flow_local.y - t * flow_speed_mps * lat_profile` multiplied monotonically growing `TIME` by spatially varying lateral velocity, shearing center vs. bank phase tens of times over a 60-minute match, while origin-relative `dot(xz, flow_dir)` stretched textures across bends.
- **Fix:** Replaced with bounded two-phase periodic world-space flow advection (`cycle = 6.0`, triangle-wave blend across `p0` and `p1`) for flow normals, caustics, shore noise, and current streaks.
- **Verification:** Zero shader compile errors; `after_easttrib_bend.png` in [visual_comparisons.md](visual_comparisons.md#milestone-7--water-reflections-downstream-flow--swimming-pr-16-af4563e) confirms clean ripples around the bend with no foreground stretch streaks.

### `BUG-028` — Static `ReflectionProbe` VRAM regression, night staleness & tier mismatch (`d4c0ebe` / `PR #16`)
- **Files:** `game/scripts/gameplay/World.gd`, `game/tests/run_tests.gd`.
- **Root cause:** 12 static `UPDATE_ONCE` `ReflectionProbe`s added ~524 MB VRAM (`507 MB → 1,043 MB`), remained baked at noon across dusk/night, and were only created during `_ready()` on Medium+ without responding to runtime `water` setting changes.
- **Fix:** Removed `_add_water_reflection_probe*()` and all 12 static probes; retained the 4 river z-bands with dynamic sky radiance on Low/Medium and live half-size SSR on High.
- **Verification:** Unit tests assert `0` static `ReflectionProbe`s and verify Low/Medium/High `ssr_enabled` and `quality_level` toggles. High-SSR overview capture measures **414.8 MB VRAM** (`281.6 MB` texture mem); `after_dusk_swim.png` shows dark moonlit water with no baked daytime glow.

### `BUG-029` — Underwater Snell's window sign inversion, sky leak & frozen fog (`d4c0ebe` / `PR #16`)
- **Files:** `game/assets/shaders/river_water.gdshader`, `game/scripts/gameplay/World.gd`, `game/tests/run_tests.gd`.
- **Root cause:** In Godot 4 spatial shaders, `VIEW` points toward the camera so looking up underwater yields negative `vd.y`, clamping `clamp(vd.y, 0.0, 1.0)` to `0.0`. `fog_sky_affect` remained `0.08` (exposing clear daylight sky through underwater fog), and the fog swap only ran inside `_apply_time_of_day()`, freezing on `match_over` or time lock.
- **Fix:** Flipped to `clamp(-vd.y, 0.0, 1.0)` with Snell-cone alpha modulation, extracted `_update_underwater_fog()` setting `fog_sky_affect = 1.0` underwater, cached `_base_fog_light_color` / `_base_fog_sun_scatter`, and called `_update_underwater_fog()` every frame in `_process()`.
- **Verification:** Unit test verifies underwater fog activates and clears even with `_time_of_day_override = true`; `after_underwater_up.png` confirms the overhead Snell cone with no sky leak.

### `BUG-030` — Phantom ripple rings at `(0, 0)` on dry land & negative foam subtraction (`d4c0ebe` / `PR #16`)
- **Files:** `game/assets/shaders/river_water.gdshader`, `game/scripts/gameplay/World.gd`, `game/tests/run_tests.gd`.
- **Root cause:** Disabling ripples with `Vector3(0.0, -9999.0, 0.0)` ignored `.y` inside `distance(xz, player_pos.xz)`, continuously emitting rings from `(0, 0)` inside the main river channel whenever the player was dry. Unclamped `sin(...)` also subtracted from `foam_mask`.
- **Fix:** Changed default and dry-land sentinel to `Vector3(-9999.0, -9999.0, -9999.0)`, gated ripple math on `player_pos.y > -5000.0`, and clamped `max(0.0, sin(...))`.
- **Verification:** Unit tests verify sentinel on dry land and live tracking while swimming; `after_origin_clean.png` confirms zero phantom ripples at `(0, 0)`.

### `BUG-031` — Viewmodel wrist refraction/foam halos & frozen stationary treading (`d4c0ebe` / `PR #16`)
- **Files:** `game/assets/shaders/river_water.gdshader`, `game/scripts/gameplay/Player.gd`.
- **Root cause:** Foreground Layer 3 arms bled through `SCREEN_TEXTURE` refraction and produced negative/tiny `water_depth` values that triggered white shore foam directly around wrists. `_stride_phase` stopped advancing when horizontal speed dropped below `0.25 m/s`, freezing treading swimmers mid-stroke.
- **Fix:** Added refraction depth rejection (falling back to `SCREEN_UV` when refracted depth `<= 0.0`) and `near_vm_fade` on shore foam over submerged viewmodel distance (`0.55–1.15 m`). Advanced `_stride_phase += delta * 2.4` while stationary and swimming, scaling flutter/stroke/paddle amplitude by `swim_amp` (`0.45 → 1.0`).
- **Verification:** `after_day_swim.png` and `after_dusk_swim.png` confirm zero wrist/arm halos; full suite passed **1,934 / 1,934**.
