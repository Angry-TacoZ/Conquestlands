extends RefCounted
class_name ForestEcosystem

## Canopy-first interconnected temperate deciduous forest generator (Appalachian PA summer).
## 1. Places Layer 1 (upper canopy 20-30m) & Layer 2 (secondary canopy 10-20m + dead/broken/leaning).
## 2. Rasterizes a spatial canopy coverage map from actual placed tree crown footprints & opacities.
## 3. Drives Layer 3 (saplings 2-10m), Layer 4 (shrubs 0.5-3m), Layer 5 (floor props 0-0.5m),
##    ground texture splatting, grass/wildflower suppression, and lighting directly from canopy_map.

const CATALOG_PATH: String = "res://assets/models/cosmo_trees/tree_catalog.json"

const LAYER1_OAK: Array[String] = ["oak_upper_0", "oak_upper_1", "oak_upper_2"]
const LAYER1_MAPLE: Array[String] = ["maple_upper_0", "maple_upper_1", "maple_upper_2"]
const LAYER1_BEECH: Array[String] = ["beech_upper_0", "beech_upper_1"]
const LAYER1_HEMLOCK: Array[String] = ["hemlock_upper_0", "hemlock_upper_1"]

const LAYER2_MAPLE: Array[String] = ["maple_mid_0", "maple_mid_1"]
const LAYER2_BEECH: Array[String] = ["beech_mid_0", "beech_mid_1"]
const LAYER2_BIRCH: Array[String] = ["birch_mid_0", "birch_mid_1"]
const LAYER2_OAK: Array[String] = ["oak_mid_0"]
const LAYER2_DEAD: Array[String] = ["dead_snag_0", "dead_snag_1", "broken_trunk_0"]
const LAYER2_LEANING: Array[String] = ["leaning_tree_0", "leaning_tree_1"]

const LAYER3_SAPLINGS: Array[String] = [
	"sapling_maple_0",
	"sapling_beech_0",
	"sapling_birch_0",
	"sapling_hemlock_0",
]

var catalog: Dictionary = {}
var bounds_min := Vector2(-75.0, -75.0)
var bounds_max := Vector2(75.0, 75.0)
var cell_size: float = 1.0
var chunked: bool = false
var grid_w: int = 150
var grid_h: int = 150

var canopy_map := PackedFloat32Array()
var moisture_map := PackedFloat32Array()
var forest_mask_map := PackedFloat32Array()

# Placed record arrays: Dictionaries {variant, pos, yaw, tilt_x, tilt_z, scale, layer, species, canopy_at_pos}
var layer1_trees: Array[Dictionary] = []
var layer2_trees: Array[Dictionary] = []
var layer3_saplings: Array[Dictionary] = []
var layer4_shrubs: Array[Dictionary] = []
var layer5_logs: Array[Dictionary] = []
var layer5_branches: Array[Dictionary] = []
var layer5_rocks: Array[Dictionary] = []
var layer5_outcrops: Array[Dictionary] = []
var layer5_mushrooms: Array[Dictionary] = []

# Quantitative telemetry
var interior_trees_per_ha: float = 0.0
var interior_mean_canopy: float = 0.0
var interior_p10_canopy: float = 0.0
var clearing_mean_canopy: float = 0.0
var meadow_mean_canopy: float = 0.0
var dense_cell_count: int = 0
var dense_tree_count: int = 0

var _height_fn: Callable
var _normal_fn: Callable
var _forest_mask_fn: Callable
var _moisture_fn: Callable
var _exclusion_fn: Callable

var _noise_density: FastNoiseLite
var _noise_clearing: FastNoiseLite
var _noise_species: FastNoiseLite
var _noise_edge: FastNoiseLite
var _noise_sapling: FastNoiseLite
var _noise_shrub: FastNoiseLite


static func load_catalog() -> Dictionary:
	if not FileAccess.file_exists(CATALOG_PATH):
		push_error("Missing tree catalog: " + CATALOG_PATH)
		return {}
	var txt: String = FileAccess.get_file_as_string(CATALOG_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _make_noise(seed_val: int, freq: float, octaves: int = 3) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	return n


func _clear_records() -> void:
	layer1_trees.clear()
	layer2_trees.clear()
	layer3_saplings.clear()
	layer4_shrubs.clear()
	layer5_logs.clear()
	layer5_branches.clear()
	layer5_rocks.clear()
	layer5_outcrops.clear()
	layer5_mushrooms.clear()


func _yield_if_chunked() -> void:
	if chunked:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			await tree.process_frame


func generate(config: Dictionary) -> void:
	_clear_records()
	catalog = config.get("catalog", {})
	if catalog.is_empty():
		catalog = load_catalog()

	bounds_min = config.get("bounds_min", Vector2(-75.0, -75.0))
	bounds_max = config.get("bounds_max", Vector2(75.0, 75.0))
	cell_size = maxf(0.5, float(config.get("cell_size", 1.0)))
	var seed_val: int = int(config.get("seed_val", 90421))
	chunked = bool(config.get("chunked_build", false))
	var target_trees_per_ha: float = float(config.get("target_trees_per_ha", 540.0))
	var include_meadow_scatter: bool = bool(config.get("include_meadow_scatter", false))
	var meadow_trees_per_ha: float = float(config.get("meadow_trees_per_ha", 6.0))
	var clearing_centers: Array = config.get("clearing_centers", []) # Array of [Vector2, radius]
	var enable_auto_clearings: bool = bool(config.get("enable_auto_clearings", true))

	_height_fn = config["height_fn"]
	_normal_fn = config.get("normal_fn", Callable())
	_forest_mask_fn = config["forest_mask_fn"]
	_moisture_fn = config.get("moisture_fn", Callable())
	_exclusion_fn = config.get("exclusion_fn", Callable())

	var span: Vector2 = bounds_max - bounds_min
	grid_w = maxi(4, int(ceil(span.x / cell_size)))
	grid_h = maxi(4, int(ceil(span.y / cell_size)))
	var total_cells: int = grid_w * grid_h

	canopy_map.resize(total_cells)
	canopy_map.fill(0.0)
	moisture_map.resize(total_cells)
	forest_mask_map.resize(total_cells)

	_noise_density = _make_noise(seed_val + 11, 0.022, 3)
	_noise_clearing = _make_noise(seed_val + 29, 0.020, 2)
	_noise_species = _make_noise(seed_val + 53, 0.036, 3)
	_noise_edge = _make_noise(seed_val + 71, 0.034, 3)
	_noise_sapling = _make_noise(seed_val + 97, 0.048, 2)
	_noise_shrub = _make_noise(seed_val + 131, 0.068, 3)

	# Pre-sample moisture & base forest mask grid
	for gz in range(grid_h):
		var wz: float = bounds_min.y + (float(gz) + 0.5) * cell_size
		var row_off: int = gz * grid_w
		for gx in range(grid_w):
			var wx: float = bounds_min.x + (float(gx) + 0.5) * cell_size
			var base_f: float = float(_forest_mask_fn.call(wx, wz))
			var edge_n: float = _noise_edge.get_noise_2d(wx, wz) * 0.22
			var f_val: float = clampf(base_f + (edge_n if base_f > 0.08 and base_f < 0.96 else 0.0), 0.0, 1.0)
			if enable_auto_clearings and f_val > 0.65:
				var clr_n: float = _noise_clearing.get_noise_2d(wx, wz)
				if clr_n > 0.58:
					var cw: float = clampf((clr_n - 0.58) / 0.14, 0.0, 1.0)
					f_val *= (1.0 - cw * 0.95)
			for cl in clearing_centers:
				var cpos: Vector2 = cl[0]
				var crad: float = float(cl[1])
				var d: float = Vector2(wx, wz).distance_to(cpos)
				var pert: float = crad * (1.0 + 0.22 * _noise_edge.get_noise_2d(wx * 1.9, wz * 1.9))
				if d < pert:
					var t_cl: float = clampf((pert - d) / maxf(crad * 0.35, 2.0), 0.0, 1.0)
					f_val *= (1.0 - t_cl)
			forest_mask_map[row_off + gx] = f_val
			moisture_map[row_off + gx] = clampf(float(_moisture_fn.call(wx, wz)), 0.0, 1.0) if _moisture_fn.is_valid() else 0.45

	await _yield_if_chunked()
	# =========================================================================
	# STAGE 1: PLACE CANOPY FIRST (Layer 1: 20-30m & Layer 2: 10-20m + snags)
	# =========================================================================
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var l1_hash: Dictionary = {}
	var l2_hash: Dictionary = {}
	var hash_cell: float = 5.0

	var area_ha: float = (span.x * span.y) / 10000.0
	var dense_mask_frac: float = 0.0
	for i in range(total_cells):
		if forest_mask_map[i] >= 0.45:
			dense_mask_frac += 1.0
	dense_mask_frac /= float(maxi(1, total_cells))
	var dense_ha: float = area_ha * dense_mask_frac

	# Target ~45% Layer 1 upper canopy + ~55% Layer 2 secondary canopy / dead / leaning
	var l1_target: int = maxi(0, int(round(dense_ha * target_trees_per_ha * 0.45)))
	var l2_target: int = maxi(0, int(round(dense_ha * target_trees_per_ha * 0.55)))

	# Layer 1 Placement (Upper Canopy: oak, maple, beech, hemlock)
	var l1_max_attempts: int = maxi(4000, l1_target * 26)
	var l1_placed: int = 0
	var attempts: int = 0
	while l1_placed < l1_target and attempts < l1_max_attempts:
		attempts += 1
		if chunked and attempts % 4000 == 0:
			await _yield_if_chunked()
		var wx: float = rng.randf_range(bounds_min.x + 1.5, bounds_max.x - 1.5)
		var wz: float = rng.randf_range(bounds_min.y + 1.5, bounds_max.y - 1.5)
		var f_mask: float = _sample_grid(forest_mask_map, wx, wz)
		if f_mask < 0.38:
			continue
		var d_noise: float = clampf(0.95 + _noise_density.get_noise_2d(wx, wz) * 0.55, 0.35, 1.38)
		var accept_prob: float = clampf(f_mask * d_noise, 0.0, 1.0)
		if rng.randf() > accept_prob:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		# Tight clustered spacing inside dense core -> crowns overlap extensively
		var min_d: float = lerpf(6.5, 4.1, clampf(d_noise - 0.15, 0.0, 1.0))
		if not _is_spot_clear(l1_hash, hash_cell, wx, wz, min_d):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		var moist: float = _sample_grid(moisture_map, wx, wz)
		var variant: String = _pick_layer1_variant(rng, wx, wz, moist)
		var sc: float = rng.randf_range(0.88, 1.12)
		var rec: Dictionary = {
			"variant": variant,
			"species": String(catalog.get(variant, {}).get("species", "oak")),
			"layer": 1,
			"pos": Vector3(wx, wy - 0.12, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"tilt_x": rng.randf_range(-0.045, 0.045),
			"tilt_z": rng.randf_range(-0.045, 0.045),
			"scale": sc,
			"canopy_at_pos": 0.85,
		}
		layer1_trees.append(rec)
		_hash_add(l1_hash, hash_cell, wx, wz)
		l1_placed += 1

	await _yield_if_chunked()
	# Layer 2 Placement (Secondary Canopy: maple, beech, birch, oak + dead/broken/leaning)
	var l2_max_attempts: int = maxi(5000, l2_target * 26)
	var l2_placed: int = 0
	attempts = 0
	while l2_placed < l2_target and attempts < l2_max_attempts:
		attempts += 1
		if chunked and attempts % 4000 == 0:
			await _yield_if_chunked()
		var wx: float = rng.randf_range(bounds_min.x + 1.5, bounds_max.x - 1.5)
		var wz: float = rng.randf_range(bounds_min.y + 1.5, bounds_max.y - 1.5)
		var f_mask: float = _sample_grid(forest_mask_map, wx, wz)
		if f_mask < 0.25:
			continue
		var d_noise: float = clampf(0.95 + _noise_density.get_noise_2d(wx + 41.0, wz - 27.0) * 0.55, 0.35, 1.38)
		if rng.randf() > clampf(f_mask * d_noise, 0.0, 1.0):
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		if not _is_spot_clear(l1_hash, hash_cell, wx, wz, 2.35):
			continue
		if not _is_spot_clear(l2_hash, hash_cell, wx, wz, 2.65):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		var moist: float = _sample_grid(moisture_map, wx, wz)
		var variant: String = _pick_layer2_variant(rng, wx, wz, moist, f_mask)
		var sc: float = rng.randf_range(0.84, 1.16)
		var rec: Dictionary = {
			"variant": variant,
			"species": String(catalog.get(variant, {}).get("species", "maple")),
			"layer": 2,
			"pos": Vector3(wx, wy - 0.12, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"tilt_x": rng.randf_range(-0.06, 0.06),
			"tilt_z": rng.randf_range(-0.06, 0.06),
			"scale": sc,
			"canopy_at_pos": 0.78,
		}
		layer2_trees.append(rec)
		_hash_add(l2_hash, hash_cell, wx, wz)
		l2_placed += 1

	# Optional light-green open meadow scatter (full 1km world only)
	if include_meadow_scatter:
		var m_target: int = int(round(area_ha * (1.0 - dense_mask_frac) * meadow_trees_per_ha))
		var m_placed: int = 0
		attempts = 0
		while m_placed < m_target and attempts < maxi(1200, m_target * 25):
			attempts += 1
			var wx: float = rng.randf_range(bounds_min.x + 8.0, bounds_max.x - 8.0)
			var wz: float = rng.randf_range(bounds_min.y + 8.0, bounds_max.y - 8.0)
			if _sample_grid(forest_mask_map, wx, wz) >= 0.30:
				continue
			if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
				continue
			if not _is_spot_clear(l1_hash, hash_cell, wx, wz, 14.0):
				continue
			if not _is_spot_clear(l2_hash, hash_cell, wx, wz, 14.0):
				continue
			var wy: float = float(_height_fn.call(wx, wz))
			var variant: String = _pick_layer1_variant(rng, wx, wz, _sample_grid(moisture_map, wx, wz))
			var sc: float = rng.randf_range(0.78, 1.04)
			var rec: Dictionary = {
				"variant": variant,
				"species": String(catalog.get(variant, {}).get("species", "oak")),
				"layer": 1,
				"pos": Vector3(wx, wy - 0.12, wz),
				"yaw": rng.randf_range(0.0, TAU),
				"tilt_x": rng.randf_range(-0.04, 0.04),
				"tilt_z": rng.randf_range(-0.04, 0.04),
				"scale": sc,
				"canopy_at_pos": 0.45,
			}
			layer1_trees.append(rec)
			_hash_add(l1_hash, hash_cell, wx, wz)
			m_placed += 1

	await _yield_if_chunked()
	# =========================================================================
	# STAGE 2: RASTERIZE SPATIAL CANOPY COVERAGE MAP (Beer-Lambert transmittance)
	# =========================================================================
	var trans := PackedFloat32Array()
	trans.resize(total_cells)
	trans.fill(1.0)

	for rec: Dictionary in layer1_trees:
		_stamp_crown(trans, rec)
	for rec: Dictionary in layer2_trees:
		_stamp_crown(trans, rec)

	for i in range(total_cells):
		canopy_map[i] = clampf(1.0 - trans[i], 0.0, 0.99)

	_compute_telemetry(clearing_centers)

	await _yield_if_chunked()
	# =========================================================================
	# STAGE 3: CANOPY-DEPENDENT LAYERS (Layer 3, Layer 4, Layer 5)
	# =========================================================================
	# Layer 3: Young Trees & Saplings (2-10m) — thrives in canopy gaps, edges, intermediate shade; avoids mature trunk footprints
	var sap_hash: Dictionary = {}
	var sap_target: int = maxi(0, int(round(dense_ha * 190.0)))
	var sap_placed: int = 0
	attempts = 0
	while sap_placed < sap_target and attempts < maxi(2000, sap_target * 18):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 1.5, bounds_max.x - 1.5)
		var wz: float = rng.randf_range(bounds_min.y + 1.5, bounds_max.y - 1.5)
		var can: float = sample_canopy(wx, wz)
		if can < 0.14 or can > 0.94:
			continue
		var s_n: float = clampf(0.55 + _noise_sapling.get_noise_2d(wx, wz) * 0.75, 0.0, 1.0)
		var gap_bonus: float = 1.15 if (can >= 0.25 and can <= 0.78) else 0.62
		if rng.randf() > s_n * gap_bonus:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		if not _is_spot_clear(l1_hash, hash_cell, wx, wz, 2.5):
			continue
		if not _is_spot_clear(l2_hash, hash_cell, wx, wz, 1.7):
			continue
		if not _is_spot_clear(sap_hash, hash_cell, wx, wz, 1.9):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		var moist: float = _sample_grid(moisture_map, wx, wz)
		var variant: String = LAYER3_SAPLINGS[rng.randi() % LAYER3_SAPLINGS.size()]
		if moist > 0.62 and rng.randf() < 0.45:
			variant = "sapling_hemlock_0"
		elif can < 0.55 and rng.randf() < 0.40:
			variant = "sapling_birch_0"
		var sc: float = rng.randf_range(0.45, 1.32) # 2.5m - 9.7m!
		layer3_saplings.append({
			"variant": variant,
			"species": "sapling",
			"layer": 3,
			"pos": Vector3(wx, wy - 0.08, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"tilt_x": rng.randf_range(-0.07, 0.07),
			"tilt_z": rng.randf_range(-0.07, 0.07),
			"scale": sc,
			"canopy_at_pos": can,
		})
		_hash_add(sap_hash, hash_cell, wx, wz)
		sap_placed += 1

	await _yield_if_chunked()
	# Layer 4: Shrubs & Understory (0.5-3.0m) — mountain laurel / woodland understory thickets
	var shrub_hash: Dictionary = {}
	var shrub_target: int = maxi(0, int(round(dense_ha * 460.0)))
	var shrub_placed: int = 0
	attempts = 0
	while shrub_placed < shrub_target and attempts < maxi(3000, shrub_target * 14):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 1.0, bounds_max.x - 1.0)
		var wz: float = rng.randf_range(bounds_min.y + 1.0, bounds_max.y - 1.0)
		var can: float = sample_canopy(wx, wz)
		if can < 0.16 or can > 0.96:
			continue
		var clump: float = clampf(0.48 + _noise_shrub.get_noise_2d(wx, wz) * 0.88, 0.0, 1.0)
		var edge_boost: float = 1.25 if (can >= 0.25 and can <= 0.78) else 0.78
		if rng.randf() > clump * edge_boost:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		if not _is_spot_clear(l1_hash, hash_cell, wx, wz, 1.35):
			continue
		if not _is_spot_clear(shrub_hash, hash_cell, wx, wz, 1.55):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		var sc: float = rng.randf_range(0.45, 1.42) # ~0.65m - 2.0m natural mountain-laurel understory
		layer4_shrubs.append({
			"variant": "forest_shrub",
			"layer": 4,
			"pos": Vector3(wx, wy - 0.06, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"scale": sc,
			"canopy_at_pos": can,
		})
		_hash_add(shrub_hash, hash_cell, wx, wz)
		shrub_placed += 1

	await _yield_if_chunked()
	# Layer 5: Ground Floor Props (logs, fallen branches, mossy rocks, outcrops, mushrooms)
	await _spawn_floor_props(rng, dense_ha, l1_hash, hash_cell)


func _spawn_floor_props(rng: RandomNumberGenerator, dense_ha: float, l1_hash: Dictionary, hash_cell: float) -> void:
	var log_target: int = maxi(0, int(round(dense_ha * 38.0)))
	var attempts: int = 0
	var log_positions: Array[Vector2] = []
	await _yield_if_chunked()
	while layer5_logs.size() < log_target and attempts < maxi(600, log_target * 25):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 2.5, bounds_max.x - 2.5)
		var wz: float = rng.randf_range(bounds_min.y + 2.5, bounds_max.y - 2.5)
		var can: float = sample_canopy(wx, wz)
		if can < 0.52:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		if not _is_spot_clear(l1_hash, hash_cell, wx, wz, 1.6):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		var nrm: Vector3 = _get_normal(wx, wz)
		layer5_logs.append({
			"pos": Vector3(wx, wy - 0.04, wz),
			"normal": nrm,
			"yaw": rng.randf_range(0.0, TAU),
			"scale": rng.randf_range(0.78, 1.32),
			"canopy_at_pos": can,
		})
		log_positions.append(Vector2(wx, wz))

	var br_target: int = maxi(0, int(round(dense_ha * 260.0)))
	attempts = 0
	await _yield_if_chunked()
	while layer5_branches.size() < br_target and attempts < maxi(1200, br_target * 12):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 1.5, bounds_max.x - 1.5)
		var wz: float = rng.randf_range(bounds_min.y + 1.5, bounds_max.y - 1.5)
		var can: float = sample_canopy(wx, wz)
		if can < 0.42:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		layer5_branches.append({
			"pos": Vector3(wx, wy - 0.02, wz),
			"normal": _get_normal(wx, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"scale": rng.randf_range(0.65, 1.35),
			"canopy_at_pos": can,
		})

	var rk_target: int = maxi(0, int(round(dense_ha * 165.0)))
	attempts = 0
	await _yield_if_chunked()
	while layer5_rocks.size() < rk_target and attempts < maxi(900, rk_target * 14):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 1.5, bounds_max.x - 1.5)
		var wz: float = rng.randf_range(bounds_min.y + 1.5, bounds_max.y - 1.5)
		var can: float = sample_canopy(wx, wz)
		if can < 0.30:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		layer5_rocks.append({
			"pos": Vector3(wx, wy - 0.04, wz),
			"normal": _get_normal(wx, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"scale": rng.randf_range(0.65, 1.55),
			"canopy_at_pos": can,
		})

	var oc_target: int = maxi(0, int(round(dense_ha * 14.0)))
	attempts = 0
	await _yield_if_chunked()
	while layer5_outcrops.size() < oc_target and attempts < maxi(350, oc_target * 25):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 4.0, bounds_max.x - 4.0)
		var wz: float = rng.randf_range(bounds_min.y + 4.0, bounds_max.y - 4.0)
		var can: float = sample_canopy(wx, wz)
		if can < 0.40:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		if not _is_spot_clear(l1_hash, hash_cell, wx, wz, 2.2):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		layer5_outcrops.append({
			"pos": Vector3(wx, wy - 0.25, wz),
			"normal": _get_normal(wx, wz),
			"yaw": rng.randf_range(0.0, TAU),
			"scale": rng.randf_range(0.75, 1.35),
			"canopy_at_pos": can,
		})

	# Mushrooms cluster preferentially near decaying logs & damp shaded hollows
	var mush_target: int = maxi(0, int(round(dense_ha * 95.0)))
	for lp: Vector2 in log_positions:
		if layer5_mushrooms.size() >= mush_target:
			break
		var n_cl: int = rng.randi_range(1, 3)
		for _k in range(n_cl):
			var wx: float = lp.x + rng.randf_range(-2.6, 2.6)
			var wz: float = lp.y + rng.randf_range(-2.6, 2.6)
			if wx < bounds_min.x + 1.0 or wx > bounds_max.x - 1.0 or wz < bounds_min.y + 1.0 or wz > bounds_max.y - 1.0:
				continue
			var wy: float = float(_height_fn.call(wx, wz))
			layer5_mushrooms.append({
				"pos": Vector3(wx, wy - 0.01, wz),
				"normal": Vector3.UP,
				"yaw": rng.randf_range(0.0, TAU),
				"scale": rng.randf_range(0.75, 1.45),
				"canopy_at_pos": sample_canopy(wx, wz),
			})
	attempts = 0
	await _yield_if_chunked()
	while layer5_mushrooms.size() < mush_target and attempts < maxi(600, mush_target * 12):
		attempts += 1
		var wx: float = rng.randf_range(bounds_min.x + 1.5, bounds_max.x - 1.5)
		var wz: float = rng.randf_range(bounds_min.y + 1.5, bounds_max.y - 1.5)
		var can: float = sample_canopy(wx, wz)
		if can < 0.65:
			continue
		if _exclusion_fn.is_valid() and bool(_exclusion_fn.call(wx, wz)):
			continue
		var wy: float = float(_height_fn.call(wx, wz))
		layer5_mushrooms.append({
			"pos": Vector3(wx, wy - 0.01, wz),
			"normal": Vector3.UP,
			"yaw": rng.randf_range(0.0, TAU),
			"scale": rng.randf_range(0.75, 1.38),
			"canopy_at_pos": can,
		})


func _pick_layer1_variant(rng: RandomNumberGenerator, wx: float, wz: float, moist: float) -> String:
	var sp_n: float = _noise_species.get_noise_2d(wx, wz)
	var roll: float = rng.randf()
	if moist > 0.62 and roll < 0.34:
		return LAYER1_HEMLOCK[rng.randi() % LAYER1_HEMLOCK.size()]
	if sp_n > 0.20:
		if roll < 0.50:
			return LAYER1_OAK[rng.randi() % LAYER1_OAK.size()]
		elif roll < 0.78:
			return LAYER1_MAPLE[rng.randi() % LAYER1_MAPLE.size()]
		return LAYER1_BEECH[rng.randi() % LAYER1_BEECH.size()]
	elif sp_n < -0.20:
		if roll < 0.44:
			return LAYER1_BEECH[rng.randi() % LAYER1_BEECH.size()]
		elif roll < 0.80:
			return LAYER1_MAPLE[rng.randi() % LAYER1_MAPLE.size()]
		return LAYER1_HEMLOCK[rng.randi() % LAYER1_HEMLOCK.size()]
	if roll < 0.36:
		return LAYER1_OAK[rng.randi() % LAYER1_OAK.size()]
	elif roll < 0.68:
		return LAYER1_MAPLE[rng.randi() % LAYER1_MAPLE.size()]
	elif roll < 0.89:
		return LAYER1_BEECH[rng.randi() % LAYER1_BEECH.size()]
	return LAYER1_HEMLOCK[rng.randi() % LAYER1_HEMLOCK.size()]


func _pick_layer2_variant(rng: RandomNumberGenerator, wx: float, wz: float, moist: float, f_mask: float) -> String:
	var special: float = rng.randf()
	if f_mask > 0.50 and special < 0.06:
		return LAYER2_DEAD[rng.randi() % LAYER2_DEAD.size()]
	if special < 0.13:
		return LAYER2_LEANING[rng.randi() % LAYER2_LEANING.size()]
	var roll: float = rng.randf()
	if moist > 0.58 and roll < 0.36:
		return LAYER2_BEECH[rng.randi() % LAYER2_BEECH.size()]
	var sp_n: float = _noise_species.get_noise_2d(wx + 31.0, wz - 17.0)
	if f_mask < 0.65 and roll < 0.38:
		return LAYER2_BIRCH[rng.randi() % LAYER2_BIRCH.size()]
	if sp_n > 0.15:
		return LAYER2_MAPLE[rng.randi() % LAYER2_MAPLE.size()] if roll < 0.55 else LAYER2_OAK[0]
	elif sp_n < -0.15:
		return LAYER2_BEECH[rng.randi() % LAYER2_BEECH.size()] if roll < 0.60 else LAYER2_BIRCH[rng.randi() % LAYER2_BIRCH.size()]
	if roll < 0.34:
		return LAYER2_MAPLE[rng.randi() % LAYER2_MAPLE.size()]
	elif roll < 0.62:
		return LAYER2_BEECH[rng.randi() % LAYER2_BEECH.size()]
	elif roll < 0.82:
		return LAYER2_BIRCH[rng.randi() % LAYER2_BIRCH.size()]
	return LAYER2_OAK[0]


func _stamp_crown(trans: PackedFloat32Array, rec: Dictionary) -> void:
	var variant: String = String(rec["variant"])
	var info: Dictionary = catalog.get(variant, {})
	var opacity: float = float(info.get("opacity", 0.0))
	if opacity <= 0.001:
		return
	var base_rad: float = float(info.get("crown_radius", 4.5))
	var sc: float = float(rec["scale"])
	var rad: float = base_rad * sc
	var pos: Vector3 = rec["pos"]
	var yaw: float = float(rec["yaw"])

	var fx: float = (pos.x - bounds_min.x) / cell_size
	var fz: float = (pos.z - bounds_min.y) / cell_size
	var pr: float = (rad * 1.15) / cell_size
	var x0: int = maxi(0, int(floor(fx - pr)))
	var x1: int = mini(grid_w - 1, int(ceil(fx + pr)))
	var z0: int = maxi(0, int(floor(fz - pr)))
	var z1: int = mini(grid_h - 1, int(ceil(fz + pr)))

	for gz in range(z0, z1 + 1):
		var wz: float = bounds_min.y + (float(gz) + 0.5) * cell_size
		var dz: float = wz - pos.z
		var row_off: int = gz * grid_w
		for gx in range(x0, x1 + 1):
			var wx: float = bounds_min.x + (float(gx) + 0.5) * cell_size
			var dx: float = wx - pos.x
			var dist: float = sqrt(dx * dx + dz * dz)
			var ang: float = atan2(dz, dx) + yaw
			var lobe: float = 1.0 + 0.14 * sin(ang * 3.0) + 0.08 * cos(ang * 5.0 - 0.7)
			var eff_r: float = rad * lobe
			if dist >= eff_r:
				continue
			var norm_r: float = dist / maxf(eff_r, 0.01)
			# Soft realistic rounded crown attenuation toward leaf-tip rim
			var profile: float = clampf(sqrt(maxf(0.0, 1.0 - norm_r * norm_r * 0.88)), 0.0, 1.0)
			var a: float = clampf(opacity * profile * 0.88, 0.0, 0.92)
			trans[row_off + gx] *= (1.0 - a)


func _compute_telemetry(clearing_centers: Array) -> void:
	dense_cell_count = 0
	var dense_vals: PackedFloat32Array = PackedFloat32Array()
	var meadow_sum: float = 0.0
	var meadow_cnt: int = 0
	var clr_sum: float = 0.0
	var clr_cnt: int = 0

	for gz in range(grid_h):
		var wz: float = bounds_min.y + (float(gz) + 0.5) * cell_size
		var row_off: int = gz * grid_w
		for gx in range(grid_w):
			var wx: float = bounds_min.x + (float(gx) + 0.5) * cell_size
			var f_val: float = forest_mask_map[row_off + gx]
			var c_val: float = canopy_map[row_off + gx]
			if f_val >= 0.72:
				dense_cell_count += 1
				dense_vals.append(c_val)
			elif f_val <= 0.10:
				var in_clr: bool = false
				for cl in clearing_centers:
					if Vector2(wx, wz).distance_to(cl[0]) < float(cl[1]) * 0.65:
						in_clr = true
						break
				if in_clr:
					clr_sum += c_val
					clr_cnt += 1
				else:
					meadow_sum += c_val
					meadow_cnt += 1

	dense_tree_count = 0
	for rec: Dictionary in layer1_trees:
		var p: Vector3 = rec["pos"]
		if _sample_grid(forest_mask_map, p.x, p.z) >= 0.72:
			dense_tree_count += 1
	for rec: Dictionary in layer2_trees:
		var p: Vector3 = rec["pos"]
		if _sample_grid(forest_mask_map, p.x, p.z) >= 0.72:
			dense_tree_count += 1

	var dense_area_ha: float = (float(dense_cell_count) * cell_size * cell_size) / 10000.0
	interior_trees_per_ha = float(dense_tree_count) / maxf(0.01, dense_area_ha)
	if not dense_vals.is_empty():
		var sum: float = 0.0
		for v in dense_vals:
			sum += v
		interior_mean_canopy = sum / float(dense_vals.size())
		dense_vals.sort()
		interior_p10_canopy = dense_vals[int(dense_vals.size() * 0.10)]
	clearing_mean_canopy = clr_sum / float(maxi(1, clr_cnt))
	meadow_mean_canopy = meadow_sum / float(maxi(1, meadow_cnt))


func sample_canopy(wx: float, wz: float) -> float:
	var dx: float = maxf(0.0, maxf(bounds_min.x - wx, wx - bounds_max.x))
	var dz: float = maxf(0.0, maxf(bounds_min.y - wz, wz - bounds_max.y))
	var out_d: float = maxf(dx, dz)
	if out_d >= 6.0:
		return 0.0
	var base_c: float = _sample_grid(canopy_map, wx, wz)
	return base_c * (1.0 - out_d / 6.0) if out_d > 0.0 else base_c


func sample_sunlight(wx: float, wz: float) -> float:
	return clampf(1.0 - _sample_grid(canopy_map, wx, wz), 0.0, 1.0)


func sample_moisture(wx: float, wz: float) -> float:
	return _sample_grid(moisture_map, wx, wz)


func get_ground_cover_weights(wx: float, wz: float) -> Dictionary:
	var c: float = sample_canopy(wx, wz)
	var m: float = sample_moisture(wx, wz)
	var meadow_grass: float = pow(clampf(1.0 - c * 1.18, 0.0, 1.0), 1.9)
	var wildflower: float = pow(clampf(1.0 - c * 1.38, 0.0, 1.0), 2.3)
	var shade_grass: float = clampf((c - 0.25) / 0.45, 0.0, 1.0) * 0.11
	var fern: float = smoothstep(0.32, 0.72, c) * (0.62 + 0.58 * m)
	return {
		"canopy": c,
		"moisture": m,
		"meadow_grass": meadow_grass,
		"shade_grass": shade_grass,
		"wildflower": wildflower,
		"fern": fern,
	}


func build_canopy_image() -> Image:
	var img := Image.create(grid_w, grid_h, false, Image.FORMAT_RGBA8)
	for gz in range(grid_h):
		var row_off: int = gz * grid_w
		for gx in range(grid_w):
			var c: float = canopy_map[row_off + gx]
			var m: float = moisture_map[row_off + gx]
			var litter: float = smoothstep(0.24, 0.76, c)
			var sun_dapple: float = clampf(1.0 - c, 0.0, 1.0)
			img.set_pixel(gx, gz, Color(c, m, litter, sun_dapple))
	return img


func get_telemetry_summary() -> String:
	return "dense=%.0f trees/ha | canopy_mean=%.1f%% p10=%.1f%% | clr=%.1f%% meadow=%.1f%% | L1=%d L2=%d L3=%d L4=%d L5=[logs=%d br=%d rk=%d oc=%d mush=%d]" % [
		interior_trees_per_ha,
		interior_mean_canopy * 100.0,
		interior_p10_canopy * 100.0,
		clearing_mean_canopy * 100.0,
		meadow_mean_canopy * 100.0,
		layer1_trees.size(),
		layer2_trees.size(),
		layer3_saplings.size(),
		layer4_shrubs.size(),
		layer5_logs.size(),
		layer5_branches.size(),
		layer5_rocks.size(),
		layer5_outcrops.size(),
		layer5_mushrooms.size(),
	]


func _sample_grid(arr: PackedFloat32Array, wx: float, wz: float) -> float:
	if arr.is_empty():
		return 0.0
	var fx: float = (wx - bounds_min.x) / cell_size - 0.5
	var fz: float = (wz - bounds_min.y) / cell_size - 0.5
	var x0: int = clampi(int(floor(fx)), 0, grid_w - 1)
	var z0: int = clampi(int(floor(fz)), 0, grid_h - 1)
	var x1: int = clampi(x0 + 1, 0, grid_w - 1)
	var z1: int = clampi(z0 + 1, 0, grid_h - 1)
	var tx: float = clampf(fx - float(x0), 0.0, 1.0)
	var tz: float = clampf(fz - float(z0), 0.0, 1.0)
	var v00: float = arr[z0 * grid_w + x0]
	var v10: float = arr[z0 * grid_w + x1]
	var v01: float = arr[z1 * grid_w + x0]
	var v11: float = arr[z1 * grid_w + x1]
	return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), tz)


func _get_normal(wx: float, wz: float) -> Vector3:
	if _normal_fn.is_valid():
		return (_normal_fn.call(wx, wz) as Vector3).normalized()
	var eps: float = 0.75
	var hx: float = float(_height_fn.call(wx + eps, wz)) - float(_height_fn.call(wx - eps, wz))
	var hz: float = float(_height_fn.call(wx, wz + eps)) - float(_height_fn.call(wx, wz - eps))
	return Vector3(-hx, 2.0 * eps, -hz).normalized()


func _is_spot_clear(sh: Dictionary, h_cell: float, wx: float, wz: float, min_dist: float) -> bool:
	var gx: int = int(floor(wx / h_cell))
	var gz: int = int(floor(wz / h_cell))
	var rad: int = int(ceil(min_dist / h_cell))
	var min_sq: float = min_dist * min_dist
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var key := Vector2i(gx + dx, gz + dz)
			if not sh.has(key):
				continue
			var pts: Array = sh[key]
			for pt_v in pts:
				var pt: Vector2 = pt_v
				var ddx: float = wx - pt.x
				var ddz: float = wz - pt.y
				if ddx * ddx + ddz * ddz < min_sq:
					return false
	return true


func _hash_add(sh: Dictionary, h_cell: float, wx: float, wz: float) -> void:
	var key := Vector2i(int(floor(wx / h_cell)), int(floor(wz / h_cell)))
	if not sh.has(key):
		sh[key] = []
	sh[key].append(Vector2(wx, wz))


static func align_basis_to_normal(nrm: Vector3, yaw: float, sc: float) -> Basis:
	var up: Vector3 = nrm.normalized()
	var ref_z := Vector3(sin(yaw), 0.0, cos(yaw))
	var right: Vector3 = up.cross(ref_z).normalized()
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	var fwd: Vector3 = right.cross(up).normalized()
	return Basis(right, up, fwd).scaled(Vector3(sc, sc, sc))


static func extract_tree_lod_meshes(scn_path: String) -> Dictionary:
	var result: Dictionary = {"lod0": null, "lod1": null, "lod2": null, "impostor": null}
	if not ResourceLoader.exists(scn_path):
		return result
	var packed := load(scn_path) as PackedScene
	if packed == null:
		return result
	var inst: Node = packed.instantiate()
	if inst == null:
		return result
	for c: Node in inst.get_children():
		if c is MeshInstance3D and c.mesh != null:
			var nm: String = c.name
			if nm.ends_with("_LOD0") or nm == "CosmoTree":
				result["lod0"] = c.mesh
			elif nm.ends_with("_LOD1"):
				result["lod1"] = c.mesh
			elif nm.ends_with("_LOD2"):
				result["lod2"] = c.mesh
			elif nm == "Impostor_LOD3":
				result["impostor"] = c.mesh
	inst.free()
	return result


static func apply_high_tree_detail(lod0_chunks: Array, enabled: bool) -> void:
	## Reuse the same MultiMeshes so harvesting keeps its transform bindings on every tier.
	for chunk: MultiMeshInstance3D in lod0_chunks:
		var variant_root := chunk.get_parent()
		if not variant_root.has_meta("tree_lod0"):
			continue
		var source := variant_root.get_meta("tree_lod0") as ArrayMesh
		var mesh: Mesh = source
		if enabled:
			if not variant_root.has_meta("high_tree_lod0"):
				variant_root.set_meta("high_tree_lod0", _build_high_tree_mesh(source))
			mesh = variant_root.get_meta("high_tree_lod0") as Mesh
		if chunk.multimesh.mesh != mesh:
			chunk.multimesh.mesh = mesh


static func _build_high_tree_mesh(source: ArrayMesh) -> ArrayMesh:
	var detailed := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var surface_name := source.surface_get_name(surface)
		var material := source.surface_get_material(surface)
		if surface_name == "bark":
			var bark := material as StandardMaterial3D
			if bark != null and bark.normal_enabled and bark.normal_texture != null:
				# Cosmo exports UVs and normals but omits the tangent basis needed by bark normal maps.
				if arrays[Mesh.ARRAY_TANGENT] == null:
					var tool := SurfaceTool.new()
					tool.create_from(source, surface)
					tool.generate_tangents()
					arrays = tool.commit_to_arrays()
				var relief := bark.duplicate() as StandardMaterial3D
				relief.normal_scale *= 1.22
				material = relief
		elif surface_name == "foliage":
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			# Cosmo emits four vertices per leaf card, starting with the two at its base.
			# Grow around that base so the larger sprays stay attached to their branches.
			for first in range(0, vertices.size() - 3, 4):
				var base := (vertices[first] + vertices[first + 1]) * 0.5
				for corner in range(first, first + 4):
					vertices[corner] = base + (vertices[corner] - base) * 1.14
			arrays[Mesh.ARRAY_VERTEX] = vertices
		detailed.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		detailed.surface_set_name(surface, surface_name)
		detailed.surface_set_material(surface, material)
	return detailed


static func build_tree_multimesh_chunks(
	parent: Node3D,
	records: Array[Dictionary],
	cat: Dictionary,
	b_min: Vector2,
	b_max: Vector2,
	grid_n: int,
	lod_specs: Array,
	prefix_name: String = "Trees"
) -> Array[Dictionary]:
	## Creates chunked MultiMeshInstance3D nodes across 4 LOD tiers (LOD0/LOD1/LOD2/Impostor_LOD3).
	## Returns an Array of per-tree harvest binding records: {rec, mm_entries}.
	var span: Vector2 = b_max - b_min
	var chunk_count: int = grid_n * grid_n
	var variant_buckets: Dictionary = {} # variant -> Array[Array[Dictionary]]
	for rec: Dictionary in records:
		var v: String = String(rec["variant"])
		if not variant_buckets.has(v):
			var clist: Array = []
			for _i in range(chunk_count):
				clist.append([])
			variant_buckets[v] = clist
		var p: Vector3 = rec["pos"]
		var gx: int = clampi(int(((p.x - b_min.x) / maxf(span.x, 1.0)) * float(grid_n)), 0, grid_n - 1)
		var gz: int = clampi(int(((p.z - b_min.y) / maxf(span.y, 1.0)) * float(grid_n)), 0, grid_n - 1)
		variant_buckets[v][gz * grid_n + gx].append(rec)

	var bindings: Array[Dictionary] = []
	var mesh_cache: Dictionary = {}
	for v_key in variant_buckets.keys():
		var variant: String = String(v_key)
		var info: Dictionary = cat.get(variant, {})
		var scn_path: String = String(info.get("path", ""))
		if scn_path == "":
			continue
		if not mesh_cache.has(variant):
			mesh_cache[variant] = extract_tree_lod_meshes(scn_path)
		var lod_map: Dictionary = mesh_cache[variant]
		var v_root := Node3D.new()
		v_root.name = "%s_%s" % [prefix_name, variant]
		parent.add_child(v_root)
		if lod_map["lod0"] is ArrayMesh:
			v_root.set_meta("tree_lod0", lod_map["lod0"])

		var chunks: Array = variant_buckets[variant]
		for ci in range(chunk_count):
			var crecs: Array = chunks[ci]
			if crecs.is_empty():
				continue
			var count: int = crecs.size()
			var chunk_mms: Array[MultiMesh] = []
			for ls in lod_specs:
				var m_key: String = String(ls["key"])
				var l_mesh: Mesh = lod_map.get(m_key, null) as Mesh
				if l_mesh == null:
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.instance_count = count
				mm.mesh = l_mesh
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "C%03d_%s" % [ci, m_key]
				mmi.multimesh = mm
				mmi.cast_shadow = int(ls["shadow"])
				mmi.visibility_range_begin = float(ls["begin"])
				mmi.visibility_range_begin_margin = 16.0 if float(ls["begin"]) > 0.0 else 0.0
				mmi.visibility_range_end = float(ls["end"])
				mmi.visibility_range_end_margin = 16.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.extra_cull_margin = 4.0
				v_root.add_child(mmi)
				chunk_mms.append(mm)

			for ri in range(count):
				var r: Dictionary = crecs[ri]
				var sc: float = float(r["scale"])
				var b := Basis.from_euler(Vector3(float(r.get("tilt_x", 0.0)), float(r["yaw"]), float(r.get("tilt_z", 0.0)))).scaled(Vector3(sc, sc, sc))
				var xf := Transform3D(b, r["pos"] as Vector3)
				var mm_entries: Array = []
				for mm: MultiMesh in chunk_mms:
					mm.set_instance_transform(ri, xf)
					mm_entries.append([mm, ri, xf])
				bindings.append({"rec": r, "mm_entries": mm_entries})

	return bindings
