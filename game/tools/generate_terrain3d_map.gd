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

	# 2. Sample symmetric heightmap + slope/river/trail splat control map
	var height_img := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RF)
	var control_img := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RF)

	var min_h: float = 99999.0
	var max_h: float = -99999.0
	var water_pixels: int = 0
	var trail_pixels: int = 0
	var rock_pixels: int = 0

	for pz in range(IMG_SIZE):
		var wz: float = ORIGIN_OFFSET + float(pz) * VERTEX_SPACING
		for px in range(IMG_SIZE):
			var wx: float = ORIGIN_OFFSET + float(px) * VERTEX_SPACING
			var h: float = TerrainMath.get_height(wx, wz)
			if h < min_h:
				min_h = h
			if h > max_h:
				max_h = h
			if h < GameConfig.WATER_LEVEL:
				water_pixels += 1
			height_img.set_pixel(px, pz, Color(h, 0.0, 0.0, 1.0))

			# Finite-difference slope estimate
			var hx: float = TerrainMath.get_height(wx + VERTEX_SPACING, wz)
			var hz: float = TerrainMath.get_height(wx, wz + VERTEX_SPACING)
			var slope: float = sqrt((hx - h) * (hx - h) + (hz - h) * (hz - h)) / VERTEX_SPACING

			var river_d: float = TerrainMath.get_river_signed_distance(wx, wz)
			var trail_d: float = TerrainMath.get_trail_distance(wx, wz)
			var box_edge: float = maxf(absf(wx), absf(wz))

			var base_id: int = 0
			var over_id: int = 0
			var blend_f: float = 0.0

			if h < 1.5 or river_d < 15.5:
				over_id = 2 # Riverbed/bank pebble
				var bank_w: float = clampf((15.5 - river_d) / 5.0, 0.0, 1.0)
				var low_w: float = clampf((2.0 - h) / 1.6, 0.0, 1.0)
				blend_f = maxf(bank_w, low_w)
			elif trail_d < 5.2 and h > 0.6:
				over_id = 1 # Dirt trail
				blend_f = clampf((5.2 - trail_d) / 2.2, 0.0, 1.0)
				trail_pixels += 1
			elif slope > 0.54 or box_edge > 515.0:
				over_id = 3 # Steep rocky slopes & alpine rim
				var s_w: float = clampf((slope - 0.54) / 0.24, 0.0, 1.0)
				var rim_w: float = clampf((box_edge - 515.0) / 48.0, 0.0, 1.0)
				blend_f = maxf(s_w, rim_w)
				rock_pixels += 1

			var blend_u8: int = clampi(int(round(blend_f * 255.0)), 0, 255)
			var ctrl_u32: int = Terrain3DUtil.enc_base(base_id) | Terrain3DUtil.enc_overlay(over_id) | Terrain3DUtil.enc_blend(blend_u8)
			control_img.set_pixel(px, pz, Color(Terrain3DUtil.as_float(ctrl_u32), 0.0, 0.0, 1.0))

	print("[OK] Sampled 1024x1024 maps | min_h=%.2fm max_h=%.2fm | water=%d trail=%d rock=%d" % [
		min_h, max_h, water_pixels, trail_pixels, rock_pixels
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

	var images: Array[Image] = [height_img, control_img, null]
	terrain.data.import_images(images, Vector3(ORIGIN_OFFSET, 0.0, ORIGIN_OFFSET), 0.0, 1.0)
	terrain.data.update_maps(3, true, false)
	terrain.data.save_directory(MAP_DIR)

	var test_h: float = terrain.data.get_height(Vector3(0.0, 0.0, 0.0))
	var test_w: float = terrain.data.get_height(Vector3(-48.0, 0.0, 0.0))
	var test_e: float = terrain.data.get_height(Vector3(48.0, 0.0, 0.0))
	var test_n: float = terrain.data.get_height(Vector3(0.0, 0.0, -48.0))
	var test_s: float = terrain.data.get_height(Vector3(0.0, 0.0, 48.0))
	var test_ne: float = terrain.data.get_height(Vector3(34.0, 0.0, -34.0))
	var test_camp: float = terrain.data.get_height(Vector3(-400.0, 0.0, 0.0))
	var elapsed_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("[OK] Saved Terrain3D regions to %s in %.1fms | citadel=%.2f W=%.2f E=%.2f N=%.2f S=%.2f NE=%.2f camp=%.2f" % [
		MAP_DIR, elapsed_ms, test_h, test_w, test_e, test_n, test_s, test_ne, test_camp
	])

	terrain.queue_free()
	quit(0)
