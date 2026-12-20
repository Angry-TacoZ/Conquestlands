extends SceneTree

const MAP_DIR: String = "res://assets/terrain/map_1km"
const ASSETS_PATH: String = "res://assets/terrain/map_1km_assets.tres"
const TEX_DIR: String = "res://assets/terrain/textures"

const IMG_SIZE: int = 1024
const VERTEX_SPACING: float = 1.25
const ORIGIN_OFFSET: float = -640.0 # 1024 * 1.25 = 1280m span -> [-640 .. +640]


func _init() -> void:
	call_deferred("_bake")


func _bake() -> void:
	await process_frame
	var map_abs_dir: String = ProjectSettings.globalize_path(MAP_DIR)
	DirAccess.make_dir_recursive_absolute(map_abs_dir)
	var old_dir := DirAccess.open(map_abs_dir)
	if old_dir != null:
		old_dir.list_dir_begin()
		var fname: String = old_dir.get_next()
		while fname != "":
			if not old_dir.current_is_dir() and fname.ends_with(".res"):
				old_dir.remove(fname)
			fname = old_dir.get_next()
		old_dir.list_dir_end()

	print("=== BAKING 1KM x 1KM TERRAIN3D MAP ===")
	var t0: int = Time.get_ticks_usec()

	# 1. Build 4 Terrain3DTextureAsset layers and save Terrain3DAssets resource
	var assets := Terrain3DAssets.new()
	var tex_specs: Array[Dictionary] = [
		{"id": 0, "name": "MeadowGrass", "prefix": "t3d_grass", "uv_scale": 0.08, "dr": 0.75, "ds": 0.65},
		{"id": 1, "name": "DirtTrail", "prefix": "t3d_dirt", "uv_scale": 0.15, "dr": 0.30, "ds": 0.30},
		{"id": 2, "name": "RiverPebble", "prefix": "t3d_riverbed", "uv_scale": 0.18, "dr": 0.40, "ds": 0.40},
		{"id": 3, "name": "AlpineRock", "prefix": "t3d_rock", "uv_scale": 0.09, "dr": 0.65, "ds": 0.65},
		{"id": 4, "name": "ForestFloor", "prefix": "t3d_forest", "uv_scale": 0.36, "dr": 0.65, "ds": 0.55},
	]
	for spec: Dictionary in tex_specs:
		var ta := Terrain3DTextureAsset.new()
		ta.id = int(spec["id"])
		ta.name = String(spec["name"])
		var pfx: String = String(spec["prefix"])
		ta.albedo_texture = load("%s/%s_albedo.png" % [TEX_DIR, pfx]) as Texture2D
		ta.normal_texture = load("%s/%s_normal.png" % [TEX_DIR, pfx]) as Texture2D
		ta.uv_scale = float(spec["uv_scale"])
		ta.detiling_rotation = float(spec["dr"])
		ta.detiling_shift = float(spec["ds"])
		assets.set_texture_asset(int(spec["id"]), ta)
	assets.update_texture_list()
	var assets_err := ResourceSaver.save(assets, ASSETS_PATH)
	if assets_err != OK:
		push_error("Failed saving Terrain3DAssets: " + error_string(assets_err))
		quit(1)
		return
	print("[OK] Saved ", ASSETS_PATH)

	# 1b. Run deterministic canopy-first ForestEcosystem (same seed 90421 as World.gd) so Terrain3D
	#     floor textures & ambient color map match actual placed interlocking tree crowns!
	var eco := ForestEcosystem.new()
	var eco_excl := func(ex: float, ez: float) -> bool:
		var eh: float = TerrainMath.get_height(ex, ez)
		var ew: float = TerrainMath.get_water_level(ex, ez)
		if eh < ew + 1.0 or eh > 44.0:
			return true
		if Vector2(ex + GameConfig.CAMP_X, ez - GameConfig.CAMP_Z).length() < 22.0 or Vector2(ex - GameConfig.CAMP_X, ez - GameConfig.CAMP_Z).length() < 22.0:
			return true
		var min_nd: float = GameConfig.NODE_PERIMETER_RADIUS + 3.5
		for def in GameConfig.NODE_DEFINITIONS:
			var np: Vector3 = def["pos"]
			if Vector2(ex - np.x, ez - np.z).length() < min_nd:
				return true
		if TerrainMath.get_trail_distance(ex, ez) < 7.0:
			return true
		return false
	eco.generate({
		"bounds_min": Vector2(-495.0, -495.0),
		"bounds_max": Vector2(495.0, 495.0),
		"cell_size": 2.0,
		"seed_val": 90421,
		"target_trees_per_ha": 520.0,
		"include_meadow_scatter": true,
		"meadow_trees_per_ha": 5.5,
		"enable_auto_clearings": true,
		"height_fn": TerrainMath.get_height,
		"forest_mask_fn": TerrainMath.get_forest_density,
		"moisture_fn": TerrainMath.get_moisture,
		"exclusion_fn": eco_excl,
	})
	print("[OK] Ecosystem pre-pass for Terrain3D | ", eco.get_telemetry_summary())

	# 2. Sample symmetric heightmap + canopy-driven splat control map + canopy ambient color map
	var height_img := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RF)
	var control_img := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RF)
	var color_img := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RGB8)

	var min_h: float = 99999.0
	var max_h: float = -99999.0
	var water_pixels: int = 0
	var trail_pixels: int = 0
	var rock_pixels: int = 0
	var forest_pixels: int = 0

	for pz in range(IMG_SIZE):
		var wz: float = ORIGIN_OFFSET + float(pz) * VERTEX_SPACING
		for px in range(IMG_SIZE):
			var wx: float = ORIGIN_OFFSET + float(px) * VERTEX_SPACING
			var h: float = TerrainMath.get_height(wx, wz)
			var water_y: float = TerrainMath.get_water_level(wx, wz)
			if h < min_h:
				min_h = h
			if h > max_h:
				max_h = h
			if h < water_y:
				water_pixels += 1
			height_img.set_pixel(px, pz, Color(h, 0.0, 0.0, 1.0))

			# Finite-difference slope estimate
			var hx: float = TerrainMath.get_height(wx + VERTEX_SPACING, wz)
			var hz: float = TerrainMath.get_height(wx, wz + VERTEX_SPACING)
			var slope: float = sqrt((hx - h) * (hx - h) + (hz - h) * (hz - h)) / VERTEX_SPACING

			var main_d: float = TerrainMath.get_main_river_distance(wx, wz)
			var trib_d: float = TerrainMath.get_tributary_distance(wx, wz)
			var trail_d: float = TerrainMath.get_trail_distance(wx, wz)
			var can_d: float = eco.sample_canopy(wx, wz)
			var moist_d: float = eco.sample_moisture(wx, wz)

			var base_id: int = 0
			var over_id: int = 0
			var blend_f: float = 0.0

			if h < water_y + 1.4 or main_d < 15.5 or trib_d < 9.2:
				over_id = 2 # Riverbed/bank pebble
				var mb_w: float = clampf((15.5 - main_d) / 5.0, 0.0, 1.0)
				var tb_w: float = clampf((9.2 - trib_d) / 3.8, 0.0, 1.0)
				var low_w: float = clampf((water_y + 1.8 - h) / 1.6, 0.0, 1.0)
				blend_f = maxf(maxf(mb_w, tb_w), low_w)
			elif trail_d < 5.2 and h > water_y + 0.6:
				over_id = 1 # Dirt trail
				blend_f = clampf((5.2 - trail_d) / 2.2, 0.0, 1.0)
				trail_pixels += 1
			elif slope > 0.48 or h > 36.0:
				over_id = 3 # Steep rocky slopes & far-north alpine mountains
				var s_w: float = clampf((slope - 0.48) / 0.24, 0.0, 1.0)
				var alt_w: float = clampf((h - 36.0) / 10.0, 0.0, 1.0)
				blend_f = maxf(s_w, alt_w)
				rock_pixels += 1
			elif can_d > 0.26:
				over_id = 4 # Canopy-driven leaf-litter/humus/moss forest floor
				blend_f = clampf((can_d - 0.26) / 0.44, 0.0, 0.96)
				forest_pixels += 1

			var blend_u8: int = clampi(int(round(blend_f * 255.0)), 0, 255)
			var ctrl_u32: int = Terrain3DUtil.enc_base(base_id) | Terrain3DUtil.enc_overlay(over_id) | Terrain3DUtil.enc_blend(blend_u8)
			control_img.set_pixel(px, pz, Color(Terrain3DUtil.as_float(ctrl_u32), 0.0, 0.0, 1.0))

			# Bake canopy-driven forest-floor shade & damp moss tint into Terrain3D color map
			var shade_t: float = clampf((can_d - 0.22) / 0.68, 0.0, 1.0)
			shade_t = shade_t * shade_t * (3.0 - 2.0 * shade_t)
			var shade_v: float = lerpf(1.0, 0.62, shade_t)
			var damp_t: float = clampf((moist_d - 0.55) / 0.35, 0.0, 1.0) * shade_t
			var col_r: float = shade_v * lerpf(1.0, 0.86, damp_t)
			var col_g: float = shade_v * lerpf(1.0, 0.94, damp_t)
			var col_b: float = shade_v * lerpf(1.0, 0.78, damp_t)
			color_img.set_pixel(px, pz, Color(col_r, col_g, col_b, 1.0))

	print("[OK] Sampled 1024x1024 maps | min_h=%.2fm max_h=%.2fm | water=%d trail=%d rock=%d forest=%d" % [
		min_h, max_h, water_pixels, trail_pixels, rock_pixels, forest_pixels
	])

	# 3. Import into Terrain3D (region_size=256, vertex_spacing=1.25 -> 4x4 = 16 regions matching World.gd) and save to disk
	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.region_size = 256
	terrain.vertex_spacing = VERTEX_SPACING
	terrain.assets = assets
	root.add_child(terrain)
	await process_frame
	await process_frame

	var images: Array[Image] = [height_img, control_img, color_img]
	terrain.data.import_images(images, Vector3(ORIGIN_OFFSET, 0.0, ORIGIN_OFFSET), 0.0, 1.0)
	terrain.data.update_maps(3, true, false)
	terrain.data.save_directory(MAP_DIR)

	var n_mtn: float = terrain.data.get_height(Vector3(0.0, 0.0, -470.0))
	var nw_nd: float = terrain.data.get_height(Vector3(-335.0, 0.0, -285.0))
	var ne_nd: float = terrain.data.get_height(Vector3(185.0, 0.0, -240.0))
	var test_h: float = terrain.data.get_height(Vector3(0.0, 0.0, 60.0))
	var test_w: float = terrain.data.get_height(Vector3(-48.0, 0.0, 60.0))
	var test_e: float = terrain.data.get_height(Vector3(48.0, 0.0, 60.0))
	var test_n: float = terrain.data.get_height(Vector3(0.0, 0.0, 12.0))
	var test_s: float = terrain.data.get_height(Vector3(0.0, 0.0, 108.0))
	var s_plain: float = terrain.data.get_height(Vector3(0.0, 0.0, 440.0))
	var nw_trib: float = terrain.data.get_height(Vector3(-260.0, 0.0, -225.0))
	var e_trib: float = terrain.data.get_height(Vector3(285.0, 0.0, -35.0))
	var elapsed_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("[OK] Saved Terrain3D regions to %s in %.1fms | N_mtn=%.2f NW_node=%.2f NE_node=%.2f citadel=%.2f(w=%.2f) moat=[W=%.2f E=%.2f N=%.2f S=%.2f] S_plain=%.2f tribs=[NW=%.2f(w=%.2f) E=%.2f(w=%.2f)]" % [
		MAP_DIR, elapsed_ms, n_mtn, nw_nd, ne_nd, test_h, TerrainMath.get_water_level(0.0, 60.0),
		test_w, test_e, test_n, test_s, s_plain,
		nw_trib, TerrainMath.get_water_level(-260.0, -225.0),
		e_trib, TerrainMath.get_water_level(285.0, -35.0),
	])

	terrain.queue_free()
	quit(0)
