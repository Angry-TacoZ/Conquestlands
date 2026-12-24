extends Node3D
class_name World

signal build_complete

const RESOURCE_SCENE := preload("res://scenes/resource_node.tscn")
const PICKUP_SCENE := preload("res://scenes/ground_pickup.tscn")
const ANIMAL_SCENE := preload("res://scenes/animal.tscn")
const TERRITORY_SCENE := preload("res://scenes/territory_node.tscn")
const STRUCTURE_SCENE := preload("res://scenes/structure.tscn")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const HUD_SCENE := preload("res://scenes/hud.tscn")
const WIND_SHADER := preload("res://assets/shaders/wind_foliage.gdshader")
const WATER_SHADER := preload("res://assets/shaders/river_water.gdshader")
const SKY_SHADER := preload("res://assets/shaders/sky_clouds.gdshader")

const CLUTTER_CHUNK_SIZE: float = 32.0
const CLUTTER_GRID_RADIUS: int = 4 # 9x9 = 81 active chunks around camera (288m x 288m, +-144m)
const TERRAIN_VISUAL_HALF_EXTENT: float = 634.0 # Visual Terrain3D skirt ([-640..+640] minus 6m safety margin)
const VILLAGE_BACK_OFFSET: float = 16.0
const VILLAGE_CLEAR_RADIUS: float = 20.5
const DAY_START_HOUR: float = 12.0
const MINERAL_DEPOSIT_MIN_CENTER_DIST: float = 52.0
const MINERAL_DEPOSIT_BOUND: float = 470.0

var terrain: Terrain3D = null
var forest_ecosystem: ForestEcosystem = null
var territory_nodes: Dictionary = {} # node_id -> TerritoryNode
var base_villages: Dictionary = {} # team_id -> BaseVillage
var resource_nodes: Dictionary = {} # node_uid -> ResourceNode
var mineral_deposits: Array[Dictionary] = [] # Randomized field deposits: {type, center, size, positions, uids}
var world_seed: int = 0
var _next_resource_idx: int = 0
var ground_pickups: Dictionary = {} # pickup_uid -> GroundPickup
var animals: Dictionary = {} # animal_uid -> Animal
var structures: Dictionary = {} # struct_uid -> Structure
var players: Dictionary = {} # peer_id -> Player

var _clutter_root: Node3D = null
var _fern_root: Node3D = null
var _flower_root: Node3D = null
var _pebble_root: Node3D = null
var _horizon_grass_root: Node3D = null
var _grass_mesh: Mesh = null
var _fine_grass_mesh: Mesh
var _horizon_grass_mesh: Mesh
var _fine_horizon_grass_mesh: Mesh
var _fern_mesh: Mesh = null
var _flower_mesh: Mesh = null
var _pebble_mesh: Mesh = null
var _fiber_materials := {}
var _bridge_footprints: Array[Vector4] = []
var _bridge_clearances: Array[float] = []
var _grass_mat: ShaderMaterial = null
var _fern_mat: ShaderMaterial = null
var _pebble_mat: StandardMaterial3D = null
var _flower_mats: Array[ShaderMaterial] = []
var _tree_leaf_mats: Array[ShaderMaterial] = []
var _last_clutter_chunk := Vector2i(99999, 99999)
var _chunk_slot_by_coord: Dictionary = {} # Vector2i -> int
var _slot_coord: Array[Vector2i] = []
var _grass_chunks: Array[MultiMeshInstance3D] = []
var _fern_chunks: Array[MultiMeshInstance3D] = []
var _flower_chunks: Array[MultiMeshInstance3D] = []
var _pebble_chunks: Array[MultiMeshInstance3D] = []
var _horizon_grass_chunks: Array[MultiMeshInstance3D] = []
var _clutter_active_radius: int = CLUTTER_GRID_RADIUS
var _pebble_draw_end: float = 85.0
var _last_pebble_scale := Vector3.ZERO

var scores := {GameConfig.TEAM_RED: 0, GameConfig.TEAM_BLUE: 0}
var point_cap: int = GameConfig.DEFAULT_POINT_CAP
var match_duration_sec: float = GameConfig.DEFAULT_MATCH_DURATION_SEC
var time_remaining: float = GameConfig.DEFAULT_MATCH_DURATION_SEC
var time_of_day_hours: float = DAY_START_HOUR
var match_over: bool = false
var winner_team: int = GameConfig.TEAM_NONE

var _time_of_day_override: bool = false
var preview_mode: bool = false
var _base_ambient_energy: float = 0.46
var _base_ambient_sky_contrib: float = 0.76
var _base_fog_light_color: Color = Color(0.48, 0.64, 0.80)
var _base_fog_sun_scatter: float = 0.12
var _current_night_factor: float = 0.0
var _camp_brazier_lights: Array[OmniLight3D] = []

var _score_accum: float = 0.0
var _animal_sync_accum: float = 0.0
var _struct_counter: int = 0
var _nodes_root: Node3D
var _resources_root: Node3D
var _pickups_root: Node3D
var _animals_root: Node3D
var _structures_root: Node3D
var _players_root: Node3D
var _projectiles_root: Node3D

var _world_env_res: Environment = null
var _valley_mist: FogVolume
var _sun_light: DirectionalLight3D = null
var _water_mat: ShaderMaterial = null
var _sky_mat: ShaderMaterial = null
var _forest_lod_groups: Dictionary = {} # group_key -> Array[MultiMeshInstance3D]
var _clutter_density_mult: float = 1.0
var _applied_clutter_quality: int = -1
var hud: Control = null
var local_player: Player = null
var chunked_build: bool = false
var _is_chunked: bool = false
var _build_complete: bool = false
var _loading_layer: LoadingOverlay = null


func _ready() -> void:
	point_cap = int(NetworkManager.match_settings.get("point_cap", GameConfig.DEFAULT_POINT_CAP))
	match_duration_sec = maxf(60.0, float(NetworkManager.match_settings.get("match_duration_sec", GameConfig.DEFAULT_MATCH_DURATION_SEC)))
	time_remaining = match_duration_sec
	time_of_day_hours = DAY_START_HOUR
	_is_chunked = chunked_build or bool(NetworkManager.match_settings.get("chunked_world_build", false))

	_nodes_root = Node3D.new()
	_nodes_root.name = "TerritoryNodes"
	add_child(_nodes_root)

	_resources_root = Node3D.new()
	_resources_root.name = "ResourceNodes"
	add_child(_resources_root)

	_pickups_root = Node3D.new()
	_pickups_root.name = "GroundPickups"
	add_child(_pickups_root)

	_animals_root = Node3D.new()
	_animals_root.name = "Animals"
	add_child(_animals_root)

	_structures_root = Node3D.new()
	_structures_root.name = "Structures"
	add_child(_structures_root)

	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)

	_projectiles_root = Node3D.new()
	_projectiles_root.name = "Projectiles"
	add_child(_projectiles_root)

	if _is_chunked and not preview_mode:
		_build_loading_layer()
	_build_environment_and_terrain()
	await _chunk_yield()
	if not is_inside_tree():
		return
	_spawn_territory_nodes()
	await _chunk_yield()
	if not is_inside_tree():
		return
	_spawn_ground_pickups()
	await _chunk_yield()
	if not is_inside_tree():
		return
	await _spawn_resource_nodes()
	await _chunk_yield()
	if not is_inside_tree():
		return
	_spawn_animals()
	await _chunk_yield()
	if not is_inside_tree():
		return
	if not preview_mode:
		_spawn_players()
	await _chunk_yield()
	if not is_inside_tree():
		return
	_spawn_ground_clutter()
	_fiber_materials = {
		"reed": _make_wind_material(Color(0.12,0.19,0.035), Color(0.66,0.66,0.22), 1.45, 0.12, 1.1, true),
		"tall_grass": _make_wind_material(Color(0.08,0.16,0.025), Color(0.58,0.63,0.17), 0.8, 0.12, 1.1, true),
	}
	# Terrain3D loads a square grid of regions centered on the world origin.
	# Share one height image across grass materials; reeds retain their waterline placement.
	var heights := terrain.data.layered_to_image(Terrain3DRegion.TYPE_HEIGHT)
	var height_texture := ImageTexture.create_from_image(heights)
	for mat: ShaderMaterial in [_grass_mat, _fiber_materials["tall_grass"]]:
		mat.set_shader_parameter("ground_blades", true)
		mat.set_shader_parameter("grass_heights", height_texture)
		mat.set_shader_parameter("grid_spacing", terrain.vertex_spacing)
	preload("res://scripts/gameplay/FiberPatches.gd").populate(self, _resources_root, _fiber_materials)
	await _chunk_yield()
	if not is_inside_tree():
		return
	if GraphicsManager != null and not GraphicsManager.settings_changed.is_connected(apply_graphics_settings):
		GraphicsManager.settings_changed.connect(apply_graphics_settings)
	apply_graphics_settings()
	_apply_time_of_day(true)
	await _chunk_yield()
	if not is_inside_tree():
		return
	var init_center: Vector3 = local_player.global_position if local_player != null else Vector3(0.0, 0.0, 0.0)
	force_refresh_clutter_around(init_center)

	if not preview_mode and not NetworkManager.autotest_mp:
		hud = HUD_SCENE.instantiate()
		add_child(hud)
		hud.bind_world(self)
		GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
		if not GameConfig.automated_test_mode:
			AudioManager.play_music("explore_theme")
	_build_complete = true
	if _loading_layer != null:
		_loading_layer.queue_free()
		_loading_layer = null
	build_complete.emit()


func _chunk_yield() -> void:
	# Chunked builds spread the synchronous build stages across frames so
	# loading screens keep animating (and the window stays responsive)
	# instead of one multi-second main-thread freeze. No-op when sync.
	if _is_chunked and is_inside_tree() and get_tree() != null:
		await get_tree().process_frame


var _last_slice_msec: int = 0


func _yield_if_slice_expired() -> void:
	# Time-sliced variant for tight per-chunk loops: yielding once per
	# chunk wastes a full frame wait per chunk (hundreds of chunks), which
	# dominates wall-clock load time. Yield at most every 50 ms of work;
	# loading animations stay smooth at that cadence.
	if _is_chunked and is_inside_tree() and get_tree() != null:
		var now: int = Time.get_ticks_msec()
		if now - _last_slice_msec >= 50:
			_last_slice_msec = now
			await get_tree().process_frame


func _build_loading_layer() -> void:
	# Match-entry loading plate (menu preview uses the menu's own overlay).
	# Shown from the first frame of _ready until the build completes.
	_loading_layer = LoadingOverlay.new(10)
	add_child(_loading_layer)


func _exit_tree() -> void:
	if GraphicsManager != null and GraphicsManager.settings_changed.is_connected(apply_graphics_settings):
		GraphicsManager.settings_changed.disconnect(apply_graphics_settings)


func is_ui_blocking_input() -> bool:
	if match_over:
		return true
	if hud and hud.is_modal_open():
		return true
	return false


func get_terrain_height(x: float, z: float) -> float:
	if terrain != null and is_instance_valid(terrain) and terrain.data != null:
		var h: float = terrain.data.get_height(Vector3(x, 0.0, z))
		if not is_nan(h) and not is_inf(h):
			return h
	return TerrainMath.get_height(x, z)


func _make_seamless_noise_tex(noise_seed: int, freq: float, octaves: int, lacunarity: float = 2.05, gain: float = 0.50, sz: int = 256) -> NoiseTexture2D:
	var fnl := FastNoiseLite.new()
	fnl.seed = noise_seed
	fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fnl.frequency = freq
	fnl.fractal_type = FastNoiseLite.FRACTAL_FBM
	fnl.fractal_octaves = octaves
	fnl.fractal_lacunarity = lacunarity
	fnl.fractal_gain = gain
	var nt := NoiseTexture2D.new()
	nt.width = sz
	nt.height = sz
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = fnl
	return nt


func _build_environment_and_terrain() -> void:
	# Shared seamless FBM NoiseTextures for drifting sky clouds and realistic flowing river water
	var noise_macro := _make_seamless_noise_tex(104729, 0.011, 5, 2.02, 0.50, 256)
	var noise_detail := _make_seamless_noise_tex(324528, 0.024, 4, 2.10, 0.52, 256)

	# Golden summer afternoon procedural sky with drifting cumulus + cirrus clouds & ACES tonemapping
	var env := Environment.new()
	_world_env_res = env
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	_sky_mat = sky_mat
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("cloud_noise", noise_macro)
	sky_mat.set_shader_parameter("detail_noise", noise_detail)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.64, 0.72, 0.64)
	env.ambient_light_sky_contribution = 0.76
	env.ambient_light_energy = 0.46
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.00
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.13
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 140.0
	env.fog_depth_end = 1350.0
	env.fog_depth_curve = 1.25
	env.fog_light_color = Color(0.48, 0.64, 0.80)
	env.fog_light_energy = 0.85
	env.fog_sun_scatter = 0.12
	env.fog_aerial_perspective = 0.16
	env.fog_sky_affect = 0.08
	env.glow_enabled = true
	env.glow_intensity = 0.20
	env.glow_strength = 0.65
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 2.4
	env.ssao_intensity = 3.6
	env.ssao_power = 1.85
	env.ssao_detail = 1.2
	env.ssao_horizon = 0.04
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.62
	env.ssao_ao_channel_affect = 0.55
	env.ssil_enabled = true
	env.ssil_radius = 6.5
	env.ssil_intensity = 1.65
	env.ssil_sharpness = 0.85
	env.ssil_normal_rejection = 0.80
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Keep the air clear overhead. A slowly advected fog layer hugs the valley floor.
	_valley_mist = FogVolume.new()
	_valley_mist.name = "ValleyMist"
	_valley_mist.size = Vector3(1300, 52, 1300)
	_valley_mist.position.y = 9.0
	var mist := ShaderMaterial.new()
	mist.shader = preload("res://assets/shaders/valley_mist.gdshader")
	mist.set_shader_parameter("cloud_noise", noise_macro)
	_valley_mist.material = mist
	_valley_mist.visible = false
	add_child(_valley_mist)
	env.volumetric_fog_density = 0.00028
	env.volumetric_fog_length = 180.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_ambient_inject = 0.45

	var sun := DirectionalLight3D.new()
	_sun_light = sun
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.79)
	sun.light_energy = 2.55
	sun.shadow_enabled = true
	sun.shadow_blur = 1.45
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 180.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = true
	add_child(sun)

	# 1 km x 1 km sculpted valley terrain powered by Terrain3D v1.1.0
	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.region_size = 256
	terrain.vertex_spacing = 1.25
	terrain.assets = load("res://assets/terrain/map_1km_assets.tres") as Terrain3DAssets
	terrain.data_directory = "res://assets/terrain/map_1km"
	add_child(terrain)
	terrain.collision_mode = 3 # Terrain3DCollision.FULL_GAME (must be set after add_child)
	terrain.collision_layer = 1
	if terrain.material != null:
		terrain.material.macro_variation_enabled = true
		terrain.material.dual_scaling_enabled = true

	# Sloped downhill river & tributary water mesh (Forward+ multi-octave flowing water shader).
	# Built as four z-bands so each band's MeshInstance can select its local
	# reflection probes (probe selection is per-object).
	var w_mat := ShaderMaterial.new()
	_water_mat = w_mat
	w_mat.shader = WATER_SHADER
	w_mat.set_shader_parameter("wave_noise", noise_macro)
	w_mat.set_shader_parameter("detail_noise", noise_detail)
	var sun_fwd: Vector3 = -sun.global_transform.basis.z if sun.is_inside_tree() else Basis.from_euler(sun.rotation).z * -1.0
	w_mat.set_shader_parameter("sun_dir", sun_fwd.normalized())
	var water_bands: Array = [[-640.0, -200.0], [-200.0, 60.0], [60.0, 260.0], [260.0, 640.0]]
	for band_idx in range(water_bands.size()):
		var band: Array = water_bands[band_idx]
		var water_mesh := MeshInstance3D.new()
		water_mesh.name = "RiverWater_B%d" % band_idx
		water_mesh.mesh = _build_sloped_water_mesh(128, 1280.0, float(band[0]), float(band[1]))
		water_mesh.position = Vector3(0.0, 0.0, float(band[0]))
		water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water_mesh.material_override = w_mat
		add_child(water_mesh)

	# 4 arched timber bridges (2 on Central Citadel 360° moat + 2 East tributary road crossings)
	_build_bridge_between("CitadelBridge_West", Vector2(-69.0, 60.0), Vector2(-27.0, 60.0), 5.4)
	_build_bridge_between("CitadelBridge_East", Vector2(27.0, 60.0), Vector2(69.0, 60.0), 5.4)
	_build_bridge_between("EastTribBridge_Main", Vector2(197.0, 59.0), Vector2(233.0, 59.0), 4.6)
	_build_bridge_between("EastTribBridge_South", Vector2(114.0, 155.0), Vector2(140.0, 200.0), 4.4)

	# Invisible 1 km x 1 km arena perimeter collision walls
	var edge: float = GameConfig.ARENA_HALF_EXTENT
	var border_specs := [
		[Vector3(0.0, 55.0, -edge), Vector3(edge * 2.04, 140.0, 4.0)],
		[Vector3(0.0, 55.0, edge), Vector3(edge * 2.04, 140.0, 4.0)],
		[Vector3(-edge, 55.0, 0.0), Vector3(4.0, 140.0, edge * 2.04)],
		[Vector3(edge, 55.0, 0.0), Vector3(4.0, 140.0, edge * 2.04)],
	]
	for spec in border_specs:
		var b_body := StaticBody3D.new()
		b_body.collision_layer = 1
		b_body.position = spec[0]
		var b_col := CollisionShape3D.new()
		var b_box := BoxShape3D.new()
		b_box.size = spec[1]
		b_col.shape = b_box
		b_body.add_child(b_col)
		add_child(b_body)

	# Team Base Camp stone-brick platforms + warm camp braziers (at +-CAMP_X, CAMP_Z)
	var camp_mat := StandardMaterial3D.new()
	camp_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var brick_tex := load("res://assets/textures/stone_brick.png") as Texture2D
	var brick_nrm := load("res://assets/textures/stone_brick_normal.png") as Texture2D
	if brick_tex:
		camp_mat.albedo_texture = brick_tex
		camp_mat.uv1_triplanar = true
		camp_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	if brick_nrm:
		camp_mat.normal_enabled = true
		camp_mat.normal_texture = brick_nrm
	camp_mat.roughness = 0.88

	for t in [GameConfig.TEAM_RED, GameConfig.TEAM_BLUE]:
		var camp_x: float = -GameConfig.CAMP_X if t == GameConfig.TEAM_RED else GameConfig.CAMP_X
		var camp_z: float = GameConfig.CAMP_Z
		var camp_y: float = get_terrain_height(camp_x, camp_z)
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 6.2
		cyl.bottom_radius = 6.8
		cyl.height = 0.22
		pad.mesh = cyl
		pad.position = Vector3(camp_x, camp_y + 0.11, camp_z)
		pad.material_override = camp_mat
		add_child(pad)

		var trim := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 5.95
		ring.outer_radius = 6.25
		ring.rings = 32
		ring.ring_segments = 6
		trim.mesh = ring
		trim.position = Vector3(camp_x, camp_y + 0.22, camp_z)
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = GameConfig.get_team_color(t)
		trim_mat.emission_enabled = true
		trim_mat.emission = GameConfig.get_team_color(t)
		trim_mat.emission_energy_multiplier = 0.9
		trim.material_override = trim_mat
		add_child(trim)

		for bz_off in [-5.2, 5.2]:
			var bx: float = camp_x + (3.2 if t == GameConfig.TEAM_RED else -3.2)
			var bz: float = camp_z + bz_off
			var by: float = get_terrain_height(bx, bz)
			var brazier := MeshInstance3D.new()
			var b_cyl := CylinderMesh.new()
			b_cyl.top_radius = 0.48
			b_cyl.bottom_radius = 0.36
			b_cyl.height = 0.95
			brazier.mesh = b_cyl
			brazier.position = Vector3(bx, by + 0.48, bz)
			brazier.material_override = camp_mat
			add_child(brazier)

			var ember := MeshInstance3D.new()
			var e_sph := SphereMesh.new()
			e_sph.radius = 0.28
			ember.mesh = e_sph
			ember.position = Vector3(bx, by + 1.02, bz)
			var e_mat := StandardMaterial3D.new()
			e_mat.albedo_color = Color(1.0, 0.45, 0.10)
			e_mat.emission_enabled = true
			e_mat.emission = Color(1.0, 0.42, 0.08)
			e_mat.emission_energy_multiplier = 2.4
			ember.material_override = e_mat
			add_child(ember)

			var light := OmniLight3D.new()
			light.position = Vector3(bx, by + 1.55, bz)
			light.light_color = Color(1.0, 0.65, 0.32)
			light.light_energy = 1.6
			light.omni_range = 11.0
			add_child(light)
			_camp_brazier_lights.append(light)

		# Ambient team Base Village in the clearing behind each spawn pad (Age 1 -> Age 5 swap ready)
		var village := BaseVillage.new()
		add_child(village)
		village.setup(t, Vector3(camp_x, camp_y, camp_z), get_terrain_height, 1)
		base_villages[t] = village


static func is_inside_camp_village(x: float, z: float, margin: float = 0.0) -> bool:
	var r: float = VILLAGE_CLEAR_RADIUS + margin
	var r_sq: float = r * r
	var red_cx: float = -GameConfig.CAMP_X - VILLAGE_BACK_OFFSET
	var blue_cx: float = GameConfig.CAMP_X + VILLAGE_BACK_OFFSET
	var dz: float = z - GameConfig.CAMP_Z
	var dx_r: float = x - red_cx
	var dx_b: float = x - blue_cx
	return (dx_r * dx_r + dz * dz < r_sq) or (dx_b * dx_b + dz * dz < r_sq)


static func compute_time_of_day_hours(time_left: float, total_duration: float) -> float:
	var dur: float = maxf(60.0, total_duration)
	var elapsed: float = clampf(dur - time_left, 0.0, dur)
	return fposmod(DAY_START_HOUR + (elapsed / dur) * 24.0, 24.0)


static func format_time_of_day(hours: float) -> String:
	var wrapped: float = fposmod(hours, 24.0)
	var total_min: int = int(floor(wrapped * 60.0 + 0.0001)) % 1440
	var h24: int = total_min / 60
	var m: int = total_min % 60
	var suffix: String = "AM" if h24 < 12 else "PM"
	var h12: int = h24 % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, m, suffix]


func get_time_of_day_label() -> String:
	return format_time_of_day(time_of_day_hours)


func is_night_time() -> bool:
	return _current_night_factor >= 0.5


func set_time_of_day_hours(hours: float, lock_override: bool = false) -> void:
	time_of_day_hours = fposmod(hours, 24.0)
	_time_of_day_override = lock_override
	_apply_time_of_day(true)
	if hud != null:
		hud.refresh_match_bar(scores, time_remaining, territory_nodes)


func _apply_time_of_day(snap_ambient: bool = false) -> void:
	var hour_angle: float = (time_of_day_hours - 12.0) / 24.0 * TAU
	var to_sun := Vector3(
		-sin(hour_angle),
		cos(hour_angle) * cos(deg_to_rad(28.0)),
		cos(hour_angle) * sin(deg_to_rad(28.0))
	).normalized()
	var to_moon := Vector3(
		sin(hour_angle),
		-cos(hour_angle) * cos(deg_to_rad(38.0)),
		-cos(hour_angle) * sin(deg_to_rad(38.0))
	).normalized()
	var sun_elev: float = to_sun.y

	var day_t: float = smoothstep(-0.04, 0.26, sun_elev)
	var twilight_t: float = clampf(1.0 - absf(sun_elev - 0.03) / 0.22, 0.0, 1.0)
	var night_t: float = smoothstep(0.06, -0.16, sun_elev)
	var sun_vis: float = smoothstep(-0.06, 0.06, sun_elev)
	var moon_vis: float = smoothstep(-0.02, 0.14, to_moon.y) * smoothstep(0.18, -0.06, sun_elev)
	var star_t: float = smoothstep(0.02, -0.18, sun_elev)
	_current_night_factor = night_t

	var sun_col := Color(1.0, 0.62, 0.34).lerp(Color(1.0, 0.95, 0.85), smoothstep(-0.02, 0.35, sun_elev))
	if _sun_light != null:
		if sun_elev >= -0.02:
			var ray_dir := Vector3(-to_sun.x, minf(-to_sun.y, -0.14), -to_sun.z).normalized()
			_sun_light.basis = Basis.looking_at(ray_dir, Vector3.UP)
			_sun_light.light_color = sun_col
			_sun_light.light_energy = lerpf(0.75, 2.70, smoothstep(-0.02, 0.38, sun_elev))
		else:
			var moon_ray := Vector3(-to_moon.x, minf(-to_moon.y, -0.18), -to_moon.z).normalized()
			_sun_light.basis = Basis.looking_at(moon_ray, Vector3.UP)
			_sun_light.light_color = Color(0.62, 0.74, 0.98)
			_sun_light.light_energy = lerpf(0.32, 0.58, smoothstep(-0.02, -0.22, sun_elev))

	var sky_top := Color(0.012, 0.022, 0.058).lerp(Color(0.08, 0.29, 0.74), day_t).lerp(Color(0.14, 0.20, 0.44), twilight_t * 0.75)
	var sky_horizon := Color(0.045, 0.075, 0.145).lerp(Color(0.50, 0.69, 0.89), day_t).lerp(Color(0.95, 0.48, 0.24), twilight_t * 0.88)
	var ground_horizon := Color(0.035, 0.055, 0.100).lerp(Color(0.46, 0.62, 0.78), day_t).lerp(Color(0.62, 0.36, 0.26), twilight_t * 0.75)
	var ground_bottom := Color(0.015, 0.022, 0.032).lerp(Color(0.14, 0.19, 0.14), day_t)
	var cloud_lit := Color(0.18, 0.24, 0.38).lerp(Color(1.0, 0.98, 0.94), day_t).lerp(Color(1.0, 0.64, 0.36), twilight_t * 0.90)
	var cloud_shadow := Color(0.04, 0.06, 0.12).lerp(Color(0.38, 0.48, 0.64), day_t).lerp(Color(0.34, 0.22, 0.34), twilight_t * 0.75)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("use_explicit_celestial", true)
		_sky_mat.set_shader_parameter("sun_dir_to", to_sun)
		_sky_mat.set_shader_parameter("sun_tint", sun_col)
		_sky_mat.set_shader_parameter("sun_visibility", sun_vis)
		_sky_mat.set_shader_parameter("moon_dir_to", to_moon)
		_sky_mat.set_shader_parameter("moon_visibility", moon_vis)
		_sky_mat.set_shader_parameter("star_intensity", star_t)
		_sky_mat.set_shader_parameter("sky_top_color", sky_top)
		_sky_mat.set_shader_parameter("sky_horizon_color", sky_horizon)
		_sky_mat.set_shader_parameter("ground_horizon_color", ground_horizon)
		_sky_mat.set_shader_parameter("ground_bottom_color", ground_bottom)
		_sky_mat.set_shader_parameter("cloud_lit_color", cloud_lit)
		_sky_mat.set_shader_parameter("cloud_shadow_color", cloud_shadow)

	if _world_env_res != null:
		_base_ambient_energy = lerpf(0.34, 0.47, day_t) + twilight_t * 0.14
		_base_ambient_sky_contrib = lerpf(0.52, 0.76, day_t)
		var amb_col := Color(0.32, 0.42, 0.68).lerp(Color(0.64, 0.72, 0.66), day_t).lerp(Color(0.84, 0.62, 0.48), twilight_t * 0.55)
		_world_env_res.ambient_light_color = amb_col
		if snap_ambient:
			_world_env_res.ambient_light_energy = _base_ambient_energy
			_world_env_res.ambient_light_sky_contribution = _base_ambient_sky_contrib
		var fog_col := Color(0.055, 0.085, 0.16).lerp(Color(0.48, 0.64, 0.80), day_t).lerp(Color(0.76, 0.46, 0.34), twilight_t * 0.70)
		_base_fog_light_color = fog_col
		_base_fog_sun_scatter = lerpf(0.02, 0.12, day_t) + twilight_t * 0.16
		if _valley_mist != null:
			var mist := _valley_mist.material as ShaderMaterial
			mist.set_shader_parameter("density", 0.0012 + 0.005 * twilight_t + 0.0011 * night_t + 0.0025 * day_t * (1.0 - smoothstep(0.10, 0.42, sun_elev)))
		_world_env_res.fog_light_energy = lerpf(0.55, 0.85, day_t)
		_update_underwater_fog()

	if _water_mat != null and _sun_light != null:
		_water_mat.set_shader_parameter("sky_horizon_col", sky_horizon)
		_water_mat.set_shader_parameter("sky_zenith_col", sky_top)
		_water_mat.set_shader_parameter("cloud_refl_col", cloud_lit)
		_water_mat.set_shader_parameter("sun_dir", -_sun_light.basis.z)
		_water_mat.set_shader_parameter("sun_color", _sun_light.light_color * (1.0 if sun_elev >= -0.02 else 0.42))

	for brazier: OmniLight3D in _camp_brazier_lights:
		if is_instance_valid(brazier):
			brazier.light_energy = lerpf(1.6, 2.7, night_t)
			brazier.omni_range = lerpf(11.0, 16.0, night_t)
	for v in base_villages.values():
		if v != null and is_instance_valid(v):
			v.set_night_factor(night_t)


static func is_on_team_spawn_pad(team: int, x: float, z: float, pad_radius: float = 6.5) -> bool:
	if team != GameConfig.TEAM_RED and team != GameConfig.TEAM_BLUE:
		return false
	var pad_cx: float = -GameConfig.CAMP_X if team == GameConfig.TEAM_RED else GameConfig.CAMP_X
	return Vector2(x - pad_cx, z - GameConfig.CAMP_Z).length() < pad_radius


static func is_in_team_base_camp(team: int, x: float, z: float) -> bool:
	if team != GameConfig.TEAM_RED and team != GameConfig.TEAM_BLUE:
		return false
	var pad_cx: float = -GameConfig.CAMP_X if team == GameConfig.TEAM_RED else GameConfig.CAMP_X
	var back_dir: float = -1.0 if team == GameConfig.TEAM_RED else 1.0
	var village_cx: float = pad_cx + back_dir * VILLAGE_BACK_OFFSET
	var near_pad: bool = Vector2(x - pad_cx, z - GameConfig.CAMP_Z).length() < 22.0
	var near_village: bool = Vector2(x - village_cx, z - GameConfig.CAMP_Z).length() < VILLAGE_CLEAR_RADIUS
	return near_pad or near_village


func _build_sloped_water_mesh(grid_segs: int, span: float, z_min: float = -640.0, z_max: float = 640.0) -> ArrayMesh:
	# One z-band of the river sheet in local coordinates (instance sits at
	# z=z_min). Vertex step stays ~10 m; UVs keep the global mapping.
	var half: float = span * 0.5
	var band_h: float = z_max - z_min
	var z_segs: int = maxi(1, int(round(band_h / (span / float(grid_segs)))))
	var step_z: float = band_h / float(z_segs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row_stride: int = grid_segs + 1
	var step_x: float = span / float(grid_segs)
	for gz in range(z_segs + 1):
		var vz_local: float = float(gz) * step_z
		var vz: float = z_min + vz_local
		var v_uv: float = (vz + half) / span
		var wy: float = TerrainMath.get_water_level(0.0, vz)
		var wy_p: float = TerrainMath.get_water_level(0.0, vz + 2.0)
		var nrm := Vector3(0.0, 2.0, -(wy_p - wy)).normalized()
		for gx in range(row_stride):
			var vx: float = -half + float(gx) * step_x
			# Bake the downstream flow field: UV = (across_m, along_m),
			# COLOR = (dir.x, dir.y packed 0..1, speed/1.2, half_width/16).
			var flow: Dictionary = TerrainMath.get_flow_at(vx, vz)
			var fdir: Vector2 = flow["dir"]
			st.set_color(Color(fdir.x * 0.5 + 0.5, fdir.y * 0.5 + 0.5, clampf(float(flow["speed"]) / 1.2, 0.0, 1.0), clampf(float(flow["half_width"]) / 16.0, 0.0, 1.0)))
			st.set_normal(nrm)
			st.set_uv(Vector2(float(flow["across"]), float(flow["along"])))
			st.add_vertex(Vector3(vx, wy, vz_local))
	for gz in range(z_segs):
		for gx in range(grid_segs):
			var i0: int = gz * row_stride + gx
			var i1: int = i0 + 1
			var i2: int = i0 + row_stride
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)
	return st.commit()


func _update_underwater_fog() -> void:
	if _world_env_res == null:
		return
	var active_cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if active_cam != null and active_cam.global_position.y < TerrainMath.get_water_level(active_cam.global_position.x, active_cam.global_position.z):
		_world_env_res.fog_depth_begin = 0.3
		_world_env_res.fog_depth_end = 7.0
		_world_env_res.fog_light_color = Color(0.05, 0.23, 0.28)
		_world_env_res.fog_aerial_perspective = 0.0
		_world_env_res.fog_sun_scatter = 0.0
		_world_env_res.fog_sky_affect = 1.0
	else:
		_world_env_res.fog_depth_begin = 140.0
		_world_env_res.fog_depth_end = 1350.0
		_world_env_res.fog_light_color = _base_fog_light_color
		_world_env_res.fog_aerial_perspective = 0.16
		_world_env_res.fog_sun_scatter = _base_fog_sun_scatter
		_world_env_res.fog_sky_affect = 0.08


func _build_bridge_between(bridge_name: String, p_start: Vector2, p_end: Vector2, width: float = 5.4) -> void:
	_bridge_footprints.append(Vector4(p_start.x, p_start.y, p_end.x, p_end.y))
	_bridge_clearances.append(width * 0.5 + 1.0)
	var bridge_root := StaticBody3D.new()
	bridge_root.name = bridge_name
	bridge_root.collision_layer = 1
	bridge_root.collision_mask = 0
	var delta_2d: Vector2 = p_end - p_start
	var span_len: float = delta_2d.length()
	var mid_2d: Vector2 = (p_start + p_end) * 0.5
	var yaw: float = -atan2(delta_2d.y, delta_2d.x)
	bridge_root.position = Vector3(mid_2d.x, 0.0, mid_2d.y)
	bridge_root.rotation.y = yaw
	add_child(bridge_root)

	var plank_mat := StandardMaterial3D.new()
	plank_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var p_tex := load("res://assets/textures/wood_plank.png") as Texture2D
	var p_nrm := load("res://assets/textures/wood_plank_normal.png") as Texture2D
	if p_tex:
		plank_mat.albedo_texture = p_tex
		plank_mat.uv1_triplanar = true
		plank_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	else:
		plank_mat.albedo_color = Color(0.46, 0.31, 0.18)
	if p_nrm:
		plank_mat.normal_enabled = true
		plank_mat.normal_texture = p_nrm
	plank_mat.roughness = 0.88

	var post_mat := StandardMaterial3D.new()
	post_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var b_tex := load("res://assets/textures/wood_bark.png") as Texture2D
	if b_tex:
		post_mat.albedo_texture = b_tex
		post_mat.uv1_triplanar = true
		post_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	else:
		post_mat.albedo_color = Color(0.32, 0.21, 0.12)
	post_mat.roughness = 0.90

	var y0: float = maxf(get_terrain_height(p_start.x, p_start.y), TerrainMath.get_water_level(p_start.x, p_start.y) + 1.2)
	var y1: float = maxf(get_terrain_height(p_end.x, p_end.y), TerrainMath.get_water_level(p_end.x, p_end.y) + 1.2)
	var segs: int = maxi(8, int(ceil(span_len / 3.5)))
	var seg_len: float = span_len / float(segs)
	var half_span: float = span_len * 0.5
	var min_water: float = minf(TerrainMath.get_water_level(p_start.x, p_start.y), TerrainMath.get_water_level(p_end.x, p_end.y))
	var post_bot_y: float = min_water - 3.2

	for i in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var tm: float = (t0 + t1) * 0.5
		var xm: float = lerpf(-half_span, half_span, tm)
		var ym0: float = lerpf(y0, y1, t0) + sin(t0 * PI) * 1.15 + 0.14
		var ym1: float = lerpf(y0, y1, t1) + sin(t1 * PI) * 1.15 + 0.14
		var ym: float = (ym0 + ym1) * 0.5
		var slope_rad: float = atan2(ym1 - ym0, seg_len)

		var deck_mi := MeshInstance3D.new()
		var deck_box := BoxMesh.new()
		deck_box.size = Vector3(seg_len + 0.35, 0.36, width)
		deck_mi.mesh = deck_box
		deck_mi.position = Vector3(xm, ym - 0.18, 0.0)
		deck_mi.rotation.z = slope_rad
		deck_mi.material_override = plank_mat
		bridge_root.add_child(deck_mi)

		var deck_col := CollisionShape3D.new()
		var c_box := BoxShape3D.new()
		c_box.size = deck_box.size
		deck_col.shape = c_box
		deck_col.position = deck_mi.position
		deck_col.rotation.z = slope_rad
		bridge_root.add_child(deck_col)

		if i % 2 == 0 or i == segs - 1:
			for sz in [-width * 0.46, width * 0.46]:
				var post := MeshInstance3D.new()
				var p_cyl := CylinderMesh.new()
				var post_top_y: float = ym + 1.05
				p_cyl.top_radius = 0.14
				p_cyl.bottom_radius = 0.18
				p_cyl.height = maxf(1.2, post_top_y - post_bot_y)
				post.mesh = p_cyl
				post.position = Vector3(xm, (post_top_y + post_bot_y) * 0.5, sz)
				post.material_override = post_mat
				bridge_root.add_child(post)

		for sz in [-width * 0.46, width * 0.46]:
			var rail := MeshInstance3D.new()
			var r_box := BoxMesh.new()
			r_box.size = Vector3(seg_len + 0.30, 0.14, 0.14)
			rail.mesh = r_box
			rail.position = Vector3(xm, ym + 0.96, sz)
			rail.rotation.z = slope_rad
			rail.material_override = post_mat
			bridge_root.add_child(rail)


func _extract_first_mesh(glb_path: String) -> Mesh:
	if not ResourceLoader.exists(glb_path):
		return null
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var found_mesh := _find_mesh_recursive(inst)
	inst.free()
	return found_mesh


func _extract_lod_mesh(scene_path: String, preferred_suffix: String) -> Mesh:
	if not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var preferred := _find_mesh_by_suffix(inst, preferred_suffix)
	var found_mesh: Mesh = preferred if preferred != null else _find_mesh_recursive(inst)
	inst.free()
	return found_mesh


func _find_mesh_by_suffix(node: Node, suffix: String) -> Mesh:
	if node is MeshInstance3D and node.mesh != null and String(node.name).ends_with(suffix):
		return node.mesh
	for c in node.get_children():
		var m := _find_mesh_by_suffix(c, suffix)
		if m != null:
			return m
	return null


func _find_mesh_recursive(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for c in node.get_children():
		var m := _find_mesh_recursive(c)
		if m != null:
			return m
	return null


func _near_bridge(point: Vector2) -> bool:
	for i in _bridge_footprints.size():
		var b := _bridge_footprints[i]
		var closest := Geometry2D.get_closest_point_to_segment(point, Vector2(b.x,b.y), Vector2(b.z,b.w))
		if point.distance_to(closest) < _bridge_clearances[i]:
			return true
	return false


func _is_clutter_excluded(pos: Vector3, allow_on_path: bool, known_h: float = -1000000000.0) -> bool:
	if absf(pos.x) > TERRAIN_VISUAL_HALF_EXTENT or absf(pos.z) > TERRAIN_VISUAL_HALF_EXTENT:
		return true
	# Exclude river channel, wet lower banks, and high bare alpine rock peaks (sloped watershed)
	# Callers that already sampled the height pass it in (known_h) to avoid
	# a duplicate terrain lookup per clutter attempt; value is identical.
	var h: float = known_h if known_h > -999999999.0 else get_terrain_height(pos.x, pos.z)
	if h < TerrainMath.get_water_level(pos.x, pos.z) + 0.65:
		return true
	if h > 42.0:
		return true
	# Exclude team spawn camps & inner base village courtyards
	if Vector2(pos.x + GameConfig.CAMP_X, pos.z - GameConfig.CAMP_Z).length() < 9.5 or Vector2(pos.x - GameConfig.CAMP_X, pos.z - GameConfig.CAMP_Z).length() < 9.5:
		return true
	if is_inside_camp_village(pos.x, pos.z, -2.5):
		return true
	# Exclude territory node inner pedestals
	for def in GameConfig.NODE_DEFINITIONS:
		var np: Vector3 = def["pos"]
		if Vector2(pos.x - np.x, pos.z - np.z).length() < 4.5:
			return true
	# Exclude dirt trails for grass/ferns/flowers
	if not allow_on_path and (TerrainMath.get_trail_distance(pos.x, pos.z) < 4.5 or _near_bridge(Vector2(pos.x,pos.z))):
		return true
	return false


func _make_wind_material(
	base_col: Color,
	tip_col: Color,
	height_m: float,
	strength: float,
	speed: float,
	use_inst_col: bool,
	gust_scale_val: float = 0.075,
	flutter_val: float = 0.055,
	gust_color_val: float = 0.40
) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = WIND_SHADER
	sm.set_shader_parameter("base_color", base_col)
	sm.set_shader_parameter("tip_color", tip_col)
	sm.set_shader_parameter("gust_highlight_color", Color(0.70, 0.84, 0.34))
	sm.set_shader_parameter("blade_height", height_m)
	sm.set_shader_parameter("wind_direction", Vector2(0.85, 0.52))
	sm.set_shader_parameter("wind_strength", strength)
	sm.set_shader_parameter("wind_speed", speed)
	sm.set_shader_parameter("gust_scale", gust_scale_val)
	sm.set_shader_parameter("flutter_strength", flutter_val)
	sm.set_shader_parameter("gust_color_strength", gust_color_val)
	sm.set_shader_parameter("use_instance_color", use_inst_col)
	sm.set_shader_parameter("roughness_val", 0.64)
	sm.set_shader_parameter("quality_level", 2)
	return sm


func _apply_per_surface_wind(mesh: Mesh, height_m: float, strength: float, speed: float, gust_color_val: float = 0.20) -> Mesh:
	var dup_mesh: Mesh = mesh.duplicate()
	for s_idx in range(dup_mesh.get_surface_count()):
		var orig_mat: Material = dup_mesh.surface_get_material(s_idx)
		var col := Color(0.28, 0.50, 0.16)
		if orig_mat is StandardMaterial3D:
			col = orig_mat.albedo_color
		var base_c := col.darkened(0.28)
		var tip_c := col.lightened(0.18)
		var sm := _make_wind_material(base_c, tip_c, height_m, strength, speed, false, 0.075, 0.045, gust_color_val)
		sm.set_shader_parameter("backlight_color", col.lightened(0.22))
		dup_mesh.surface_set_material(s_idx, sm)
		_flower_mats.append(sm)
	return dup_mesh


func _spawn_ground_clutter() -> void:
	# Dynamic camera-centered 9x9 streaming pool (active radius scales 5x5 / 7x7 / 9x9 by Ground Clutter setting)
	_grass_mesh = _build_grass_tuft_mesh(false)
	_fine_grass_mesh = _build_grass_tuft_mesh(false, true)
	_fern_mesh = _extract_first_mesh("res://assets/models/clutter_fern.glb")
	_pebble_mesh = _extract_first_mesh("res://assets/models/clutter_pebbles.glb")
	_flower_mats.clear()
	var raw_flower_mesh := _extract_first_mesh("res://assets/models/clutter_wildflower.glb")
	if raw_flower_mesh != null:
		_flower_mesh = _apply_per_surface_wind(raw_flower_mesh, 0.50, 0.18, 1.35, 0.20)

	_tree_leaf_mats.clear()
	for leaf_path: String in [
		"res://assets/models/cosmo_trees/leaves_autumn.tres",
		"res://assets/models/cosmo_trees/leaves_beech.tres",
		"res://assets/models/cosmo_trees/leaves_birch.tres",
		"res://assets/models/cosmo_trees/leaves_hemlock.tres",
		"res://assets/models/cosmo_trees/leaves_maple.tres",
		"res://assets/models/cosmo_trees/leaves_oak.tres",
		"res://assets/models/cosmo_trees/leaves_pine.tres",
	]:
		if ResourceLoader.exists(leaf_path):
			var lm := load(leaf_path) as ShaderMaterial
			if lm != null:
				_tree_leaf_mats.append(lm)

	_grass_mat = _make_wind_material(
		Color(0.15, 0.25, 0.07),
		Color(0.36, 0.48, 0.17),
		0.33,
		0.22,
		1.25,
		true,
		0.075,
		0.048,
		0.24
	)
	_grass_mat.set_shader_parameter("gust_highlight_color", Color(0.40, 0.55, 0.17))
	_fern_mat = _make_wind_material(
		Color(0.08, 0.21, 0.06),
		Color(0.22, 0.40, 0.11),
		0.44,
		0.10,
		1.25,
		true,
		0.075,
		0.040,
		0.16
	)
	_fern_mat.set_shader_parameter("gust_highlight_color", Color(0.32, 0.48, 0.15))

	_clutter_root = Node3D.new()
	_clutter_root.name = "GrassClutter"
	add_child(_clutter_root)
	_fern_root = Node3D.new()
	_fern_root.name = "FernClutter"
	add_child(_fern_root)
	_flower_root = Node3D.new()
	_flower_root.name = "WildflowerClutter"
	add_child(_flower_root)
	_pebble_root = Node3D.new()
	_pebble_root.name = "TrailPebbleClutter"
	add_child(_pebble_root)
	_pebble_mat = StandardMaterial3D.new()
	_pebble_mat.albedo_color = Color(0.54, 0.44, 0.34)
	_pebble_mat.roughness = 0.92
	_pebble_mat.metallic = 0.0

	_grass_chunks.clear()
	_fern_chunks.clear()
	_flower_chunks.clear()
	_pebble_chunks.clear()
	_chunk_slot_by_coord.clear()
	_slot_coord.clear()
	var total_chunks: int = (CLUTTER_GRID_RADIUS * 2 + 1) * (CLUTTER_GRID_RADIUS * 2 + 1)
	for i in range(total_chunks):
		_slot_coord.append(Vector2i(999999, 999999))
		if _grass_mesh != null:
			var g_mm := MultiMesh.new()
			g_mm.transform_format = MultiMesh.TRANSFORM_3D
			g_mm.use_colors = true
			g_mm.mesh = _grass_mesh
			var g_mmi := MultiMeshInstance3D.new()
			g_mmi.name = "GrassChunk_%02d" % i
			g_mmi.multimesh = g_mm
			g_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_mmi.extra_cull_margin = 2.5
			g_mmi.visibility_range_end = 124.0
			g_mmi.visibility_range_end_margin = 24.0
			g_mmi.material_override = _grass_mat
			_clutter_root.add_child(g_mmi)
			_grass_chunks.append(g_mmi)
		if _fern_mesh != null:
			var f_mm := MultiMesh.new()
			f_mm.transform_format = MultiMesh.TRANSFORM_3D
			f_mm.use_colors = true
			f_mm.mesh = _fern_mesh
			var f_mmi := MultiMeshInstance3D.new()
			f_mmi.name = "FernChunk_%02d" % i
			f_mmi.multimesh = f_mm
			f_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f_mmi.extra_cull_margin = 2.5
			f_mmi.visibility_range_end = 140.0
			f_mmi.visibility_range_end_margin = 24.0
			f_mmi.material_override = _fern_mat
			_fern_root.add_child(f_mmi)
			_fern_chunks.append(f_mmi)
		if _flower_mesh != null:
			var fl_mm := MultiMesh.new()
			fl_mm.transform_format = MultiMesh.TRANSFORM_3D
			fl_mm.mesh = _flower_mesh
			var fl_mmi := MultiMeshInstance3D.new()
			fl_mmi.name = "FlowerChunk_%02d" % i
			fl_mmi.multimesh = fl_mm
			fl_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fl_mmi.extra_cull_margin = 2.5
			fl_mmi.visibility_range_end = 128.0
			fl_mmi.visibility_range_end_margin = 20.0
			_flower_root.add_child(fl_mmi)
			_flower_chunks.append(fl_mmi)
		if _pebble_mesh != null:
			var pb_mm := MultiMesh.new()
			pb_mm.transform_format = MultiMesh.TRANSFORM_3D
			pb_mm.mesh = _pebble_mesh
			var pb_mmi := MultiMeshInstance3D.new()
			pb_mmi.name = "PebbleChunk_%02d" % i
			pb_mmi.multimesh = pb_mm
			pb_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pb_mmi.extra_cull_margin = 1.5
			pb_mmi.visibility_range_end = 85.0
			pb_mmi.visibility_range_end_margin = 14.0
			pb_mmi.material_override = _pebble_mat
			_pebble_root.add_child(pb_mmi)
			_pebble_chunks.append(pb_mmi)

	_build_horizon_grass_layer()


func _build_grass_tuft_mesh(far: bool, fine := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var blade_count: int = 6 if far else (36 if fine else 16)
	var blade_uvs := [
		Vector2(0.0, 1.0), Vector2(1.0, 1.0),
		Vector2(0.0, 0.44), Vector2(1.0, 0.44), Vector2(0.5, 0.0),
	]
	var blade_indices := [0, 1, 4] if far else [0, 1, 3, 0, 3, 2, 2, 3, 4]
	if fine and not far:
		blade_uvs = [
			Vector2(0.0, 1.0), Vector2(1.0, 1.0),
			Vector2(0.0, 0.62), Vector2(1.0, 0.62),
			Vector2(0.0, 0.24), Vector2(1.0, 0.24), Vector2(0.5, 0.0),
		]
		blade_indices = [0, 1, 3, 0, 3, 2, 2, 3, 5, 2, 5, 4, 4, 5, 6]
	for i in range(blade_count):
		var angle: float = TAU * float(i) / float(blade_count) + rng.randf_range(-0.38, 0.38)
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-outward.z, 0.0, outward.x)
		var root: Vector3
		var blade: Array[Vector3]
		if fine and not far:
			root = outward * (0.40 * sqrt(rng.randf())) + side * rng.randf_range(-0.08, 0.08)
			var height := rng.randf_range(0.14, 0.40)
			var width := rng.randf_range(0.0085, 0.014)
			var lean := height * rng.randf_range(0.20, 0.65)
			var curl := side * rng.randf_range(-0.29, 0.29) * height
			var lower := root + Vector3.UP * height * 0.38 + outward * lean * 0.13
			var upper := root + Vector3.UP * height * 0.76 + outward * lean * 0.55 + curl * 0.42
			var tip := root + Vector3.UP * height + outward * lean + curl
			blade = [
				root - side * width, root + side * width,
				lower - side * width * 0.88, lower + side * width * 0.88,
				upper - side * width * 0.45, upper + side * width * 0.45, tip,
			]
		else:
			root = outward * rng.randf_range(0.06, 0.34) + side * rng.randf_range(-0.08, 0.08)
			var height := rng.randf_range(0.16, 0.34)
			var width := rng.randf_range(0.014, 0.030) * (2.6 if far else 1.0)
			var lean := rng.randf_range(0.07, 0.18)
			if fine:
				# Preserve the six-triangle distant silhouette while filling wider gaps.
				root = outward * rng.randf_range(0.11, 0.39) + side * rng.randf_range(-0.10, 0.10)
				height = rng.randf_range(0.18, 0.41)
				width *= rng.randf_range(1.04, 1.28)
				lean = height * rng.randf_range(0.30, 0.67)
			var middle := root + Vector3.UP * height * 0.56 + outward * lean * 0.25
			var tip := root + Vector3.UP * height + outward * lean + side * width * 0.40
			blade = [
				root - side * width, root + side * width,
				middle - side * width * 0.58, middle + side * width * 0.58, tip,
			]
		# UV2 carries the blade's undeformed root for every vertex, including the tip.
		st.set_uv2(Vector2(root.x, root.z))
		for index: int in blade_indices:
			st.set_uv(blade_uvs[index])
			st.add_vertex(blade[index])
	st.generate_normals()
	st.generate_tangents()
	st.index()
	return st.commit()


func _grass_pickup_positions(min_x: float, min_z: float, size: float) -> PackedVector2Array:
	var bounds := Rect2(min_x, min_z, size, size).grow(1.2)
	var positions := PackedVector2Array()
	for pickup: GroundPickup in ground_pickups.values():
		var pos := Vector2(pickup.global_position.x, pickup.global_position.z)
		if bounds.has_point(pos):
			positions.append(pos)
	return positions


func _grass_obscures_pickup(point: Vector2, pickups: PackedVector2Array) -> bool:
	for pos: Vector2 in pickups:
		# Reserve clearance through the full harvest / respawn cycle.
		if point.distance_squared_to(pos) < 1.2 * 1.2:
			return true
	return false


func _build_horizon_grass_layer() -> void:
	_horizon_grass_chunks.clear()
	if _horizon_grass_root != null and is_instance_valid(_horizon_grass_root):
		_horizon_grass_root.queue_free()
	_horizon_grass_root = Node3D.new()
	_horizon_grass_root.name = "HorizonGrassClutter"
	add_child(_horizon_grass_root)

	_horizon_grass_mesh = _build_grass_tuft_mesh(true)
	_fine_horizon_grass_mesh = _build_grass_tuft_mesh(true, true)
	var grid_n: int = 20
	var world_min: float = -TERRAIN_VISUAL_HALF_EXTENT
	var world_span: float = TERRAIN_VISUAL_HALF_EXTENT * 2.0
	var cell_sz: float = world_span / float(grid_n) # 63.4m

	for gz in range(grid_n):
		for gx in range(grid_n):
			var min_x: float = world_min + float(gx) * cell_sz
			var min_z: float = world_min + float(gz) * cell_sz
			var mid_x: float = min_x + cell_sz * 0.5
			var mid_z: float = min_z + cell_sz * 0.5

			# Skip cells fully under dense canopy (center + 4 corners > 0.72)
			if forest_ecosystem != null:
				var c0: float = forest_ecosystem.sample_canopy(mid_x, mid_z)
				var c1: float = forest_ecosystem.sample_canopy(min_x + 4.0, min_z + 4.0)
				var c2: float = forest_ecosystem.sample_canopy(min_x + cell_sz - 4.0, min_z + 4.0)
				var c3: float = forest_ecosystem.sample_canopy(min_x + 4.0, min_z + cell_sz - 4.0)
				var c4: float = forest_ecosystem.sample_canopy(min_x + cell_sz - 4.0, min_z + cell_sz - 4.0)
				if c0 > 0.72 and c1 > 0.72 and c2 > 0.72 and c3 > 0.72 and c4 > 0.72:
					continue

			var rng := RandomNumberGenerator.new()
			rng.seed = int(gx * 92837111) ^ int(gz * 689287499) ^ 420193
			var xf_list: Array[Transform3D] = []
			var col_list: Array[Color] = []
			var pickups := _grass_pickup_positions(min_x, min_z, cell_sz)
			var sample_side: int = 43
			var step: float = cell_sz / float(sample_side)
			for sample_index in range(sample_side * sample_side):
				@warning_ignore("integer_division")
				var row: int = sample_index / sample_side
				var px: float = min_x + (float(sample_index % sample_side) + rng.randf()) * step
				var pz: float = min_z + (float(row) + rng.randf()) * step
				var can_v: float = forest_ecosystem.sample_canopy(px, pz) if forest_ecosystem != null else 0.0
				if can_v >= 0.55 or _grass_obscures_pickup(Vector2(px, pz), pickups):
					continue
				var py: float = get_terrain_height(px, pz)
				var pos := Vector3(px, py - 0.05, pz)
				if _is_clutter_excluded(pos, false, py):
					continue
				var sc: float = rng.randf_range(0.74, 1.24)
				var yaw: float = rng.randf_range(0.0, TAU)
				var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc * 1.50, sc * 0.95, sc * 1.50))
				xf_list.append(Transform3D(basis, pos))
				var shade_g: float = lerpf(1.0, 0.36, smoothstep(0.25, 0.90, can_v))
				var tone: float = rng.randf_range(0.86, 1.12) * shade_g
				var warm: float = rng.randf_range(-0.04, 0.06) * shade_g
				col_list.append(Color(clampf(tone + warm, 0.22, 1.18), clampf(tone + 0.02 * shade_g, 0.26, 1.18), clampf(tone - warm * 0.5, 0.20, 1.12)))

			if xf_list.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = _horizon_grass_mesh
			mm.instance_count = xf_list.size()
			for i in range(xf_list.size()):
				mm.set_instance_transform(i, xf_list[i])
				mm.set_instance_color(i, col_list[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "HorizonGrass_%02d_%02d" % [gx, gz]
			mmi.multimesh = mm
			mmi.material_override = _grass_mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.extra_cull_margin = 3.0
			mmi.visibility_range_begin = 90.0
			mmi.visibility_range_begin_margin = 18.0
			mmi.visibility_range_end = 780.0
			mmi.visibility_range_end_margin = 45.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			_horizon_grass_root.add_child(mmi)
			_horizon_grass_chunks.append(mmi)


func force_refresh_clutter_around(center_pos: Vector3) -> void:
	_last_clutter_chunk = Vector2i(99999, 99999)
	_chunk_slot_by_coord.clear()
	for i in range(_slot_coord.size()):
		_slot_coord[i] = Vector2i(999999, 999999)
	_update_clutter_streaming(center_pos)


func _update_clutter_streaming(center_pos: Vector3) -> void:
	if _clutter_root == null:
		return
	var cx: int = int(floor(center_pos.x / CLUTTER_CHUNK_SIZE))
	var cz: int = int(floor(center_pos.z / CLUTTER_CHUNK_SIZE))
	var chunk_key := Vector2i(cx, cz)
	if chunk_key == _last_clutter_chunk:
		return
	_last_clutter_chunk = chunk_key

	var desired: Dictionary = {}
	for dz in range(-_clutter_active_radius, _clutter_active_radius + 1):
		for dx in range(-_clutter_active_radius, _clutter_active_radius + 1):
			desired[Vector2i(cx + dx, cz + dz)] = true

	var free_slots: Array[int] = []
	for slot in range(_slot_coord.size()):
		var cur_coord: Vector2i = _slot_coord[slot]
		if not desired.has(cur_coord):
			_chunk_slot_by_coord.erase(cur_coord)
			_slot_coord[slot] = Vector2i(999999, 999999)
			free_slots.append(slot)

	for coord in desired.keys():
		var c_vec: Vector2i = coord
		if not _chunk_slot_by_coord.has(c_vec):
			if free_slots.is_empty():
				break
			var slot_idx: int = free_slots.pop_back()
			_slot_coord[slot_idx] = c_vec
			_chunk_slot_by_coord[c_vec] = slot_idx
			_populate_clutter_slot(slot_idx, c_vec.x, c_vec.y)

	# Clear and hide unused slots outside active draw radius (5x5 Low, 7x7 Medium, 9x9 High)
	for unused_slot: int in free_slots:
		_clear_clutter_slot(unused_slot)


func _clear_clutter_slot(slot: int) -> void:
	if slot < _grass_chunks.size():
		_grass_chunks[slot].multimesh.instance_count = 0
		_grass_chunks[slot].visible = false
	if slot < _fern_chunks.size():
		_fern_chunks[slot].multimesh.instance_count = 0
		_fern_chunks[slot].visible = false
	if slot < _flower_chunks.size():
		_flower_chunks[slot].multimesh.instance_count = 0
		_flower_chunks[slot].visible = false
	if slot < _pebble_chunks.size():
		_pebble_chunks[slot].multimesh.instance_count = 0
		_pebble_chunks[slot].visible = false


func _populate_clutter_slot(slot: int, cx: int, cz: int) -> void:
	var min_x: float = float(cx) * CLUTTER_CHUNK_SIZE
	var min_z: float = float(cz) * CLUTTER_CHUNK_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cx * 73856093) ^ int(cz * 19349663) ^ 20261217

	# 1. Jittered meadow coverage with fewer, shorter plants under closed canopy.
	if slot < _grass_chunks.size():
		var grass_rng := RandomNumberGenerator.new()
		grass_rng.seed = rng.seed ^ 409927
		var g_transforms: Array[Transform3D] = []
		var g_tints: Array[Color] = []
		var pickups := _grass_pickup_positions(min_x, min_z, CLUTTER_CHUNK_SIZE)
		var sample_side: int = 47
		var step: float = CLUTTER_CHUNK_SIZE / float(sample_side)
		for sample_index in range(sample_side * sample_side):
			@warning_ignore("integer_division")
			var row: int = sample_index / sample_side
			var px: float = min_x + (float(sample_index % sample_side) + grass_rng.randf()) * step
			var pz: float = min_z + (float(row) + grass_rng.randf()) * step
			var can_g: float = forest_ecosystem.sample_canopy(px, pz) if forest_ecosystem != null else 0.0
			var meadow_p: float = pow(clampf(1.0 - can_g, 0.0, 1.0), 1.35)
			var grass_p: float = maxf(meadow_p, 0.17 * smoothstep(0.25, 0.70, can_g))
			if grass_rng.randf() > grass_p or _grass_obscures_pickup(Vector2(px, pz), pickups):
				continue
			var py: float = get_terrain_height(px, pz)
			var pos := Vector3(px, py - 0.04, pz)
			if _is_clutter_excluded(pos, false, py):
				continue
			var sc: float = grass_rng.randf_range(0.76, 1.28) * lerpf(1.0, 0.74, can_g)
			var yaw: float = grass_rng.randf_range(0.0, TAU)
			var scale_vec := Vector3(sc * 1.18, sc, sc * 1.18)
			var basis := Basis(Vector3.UP, yaw).scaled(scale_vec)
			g_transforms.append(Transform3D(basis, pos))
			var shade_g: float = lerpf(1.0, 0.36, smoothstep(0.25, 0.90, can_g))
			var tone: float = grass_rng.randf_range(0.86, 1.12) * shade_g
			var warm: float = grass_rng.randf_range(-0.04, 0.06) * shade_g
			g_tints.append(Color(clampf(tone + warm, 0.22, 1.18), clampf(tone + 0.02 * shade_g, 0.26, 1.18), clampf(tone - warm * 0.5, 0.20, 1.12)))
		var g_mm: MultiMesh = _grass_chunks[slot].multimesh
		g_mm.instance_count = g_transforms.size()
		for i in range(g_transforms.size()):
			g_mm.set_instance_transform(i, g_transforms[i])
			g_mm.set_instance_color(i, g_tints[i])
		_grass_chunks[slot].visible = not g_transforms.is_empty()

	# 2. Canopy-driven woodland ferns (thrive beneath shaded moist canopy)
	if slot < _fern_chunks.size():
		var f_transforms: Array[Transform3D] = []
		var f_tints: Array[Color] = []
		var f_target: int = 92
		var f_attempts: int = 0
		var f_max_attempts: int = 280
		while f_transforms.size() < f_target and f_attempts < f_max_attempts:
			f_attempts += 1
			var px: float = min_x + rng.randf() * CLUTTER_CHUNK_SIZE
			var pz: float = min_z + rng.randf() * CLUTTER_CHUNK_SIZE
			var py: float = get_terrain_height(px, pz)
			var pos := Vector3(px, py - 0.04, pz)
			if _is_clutter_excluded(pos, false, py):
				continue
			var can_f: float = forest_ecosystem.sample_canopy(px, pz) if forest_ecosystem != null else 0.0
			var fern_p: float = 0.20 if forest_ecosystem == null else maxf(0.06, float(forest_ecosystem.get_ground_cover_weights(px, pz)["fern"]))
			if rng.randf() > fern_p:
				continue
			var sc: float = rng.randf_range(0.82, 1.48)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc))
			f_transforms.append(Transform3D(basis, pos))
			var shade_f: float = lerpf(0.95, 0.50, smoothstep(0.35, 0.92, can_f))
			var tone: float = rng.randf_range(0.82, 1.12) * shade_f
			f_tints.append(Color(tone * 0.92, tone * 1.02, tone * 0.86))
		var f_mm: MultiMesh = _fern_chunks[slot].multimesh
		f_mm.instance_count = f_transforms.size()
		for i in range(f_transforms.size()):
			f_mm.set_instance_transform(i, f_transforms[i])
			f_mm.set_instance_color(i, f_tints[i])
		_fern_chunks[slot].visible = not f_transforms.is_empty()

	# 3. Canopy-driven wildflowers (sun-loving meadows & forest clearings only)
	if slot < _flower_chunks.size():
		var fl_transforms: Array[Transform3D] = []
		var fl_target: int = 68
		var fl_attempts: int = 0
		while fl_transforms.size() < fl_target and fl_attempts < 160:
			fl_attempts += 1
			var px: float = min_x + rng.randf() * CLUTTER_CHUNK_SIZE
			var pz: float = min_z + rng.randf() * CLUTTER_CHUNK_SIZE
			var py: float = get_terrain_height(px, pz)
			var pos := Vector3(px, py - 0.03, pz)
			if _is_clutter_excluded(pos, false, py):
				continue
			if forest_ecosystem != null:
				var fl_p: float = float(forest_ecosystem.get_ground_cover_weights(px, pz)["wildflower"])
				if rng.randf() > fl_p:
					continue
			var sc: float = rng.randf_range(0.85, 1.28)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc))
			fl_transforms.append(Transform3D(basis, pos))
		var fl_mm: MultiMesh = _flower_chunks[slot].multimesh
		fl_mm.instance_count = fl_transforms.size()
		for i in range(fl_transforms.size()):
			fl_mm.set_instance_transform(i, fl_transforms[i])
		_flower_chunks[slot].visible = not fl_transforms.is_empty()

	# 4. Small 3D trail pebbles along dirt roads & banks (Medium/High clutter)
	if slot < _pebble_chunks.size():
		if _pebble_draw_end <= 0.0:
			_pebble_chunks[slot].multimesh.instance_count = 0
			_pebble_chunks[slot].visible = false
		else:
			var pb_transforms: Array[Transform3D] = []
			var pb_target: int = 28
			var pb_attempts: int = 0
			while pb_transforms.size() < pb_target and pb_attempts < 240:
				pb_attempts += 1
				var px: float = min_x + rng.randf() * CLUTTER_CHUNK_SIZE
				var pz: float = min_z + rng.randf() * CLUTTER_CHUNK_SIZE
				if TerrainMath.get_trail_distance(px, pz) > 4.8:
					continue
				var py: float = get_terrain_height(px, pz)
				if py < TerrainMath.get_water_level(px, pz) + 0.35:
					continue
				var sc: float = rng.randf_range(0.24, 0.44)
				var sc_vec := Vector3(sc, sc * rng.randf_range(0.28, 0.42), sc)
				_last_pebble_scale = sc_vec
				var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(sc_vec)
				pb_transforms.append(Transform3D(basis, Vector3(px, py - 0.018, pz)))
			var pb_mm: MultiMesh = _pebble_chunks[slot].multimesh
			pb_mm.instance_count = pb_transforms.size()
			for i in range(pb_transforms.size()):
				pb_mm.set_instance_transform(i, pb_transforms[i])
			_pebble_chunks[slot].visible = not pb_transforms.is_empty()


func _spawn_territory_nodes() -> void:
	for raw_def in GameConfig.NODE_DEFINITIONS:
		var def: Dictionary = raw_def.duplicate(true)
		var np: Vector3 = def["pos"]
		def["pos"] = Vector3(np.x, get_terrain_height(np.x, np.z), np.z)
		var node: TerritoryNode = TERRITORY_SCENE.instantiate()
		_nodes_root.add_child(node)
		node.setup(def)
		territory_nodes[node.node_id] = node


func _is_tree_spot_ok(px: float, pz: float, h: float, min_dist: float, spatial_hash: Dictionary, cell_size: float) -> bool:
	var water_y: float = TerrainMath.get_water_level(px, pz)
	if h < water_y + 1.0 or h > 44.0:
		return false
	if Vector2(px + GameConfig.CAMP_X, pz - GameConfig.CAMP_Z).length() < 22.0 or Vector2(px - GameConfig.CAMP_X, pz - GameConfig.CAMP_Z).length() < 22.0:
		return false
	if is_inside_camp_village(px, pz, 4.0):
		return false
	var min_node_dist: float = GameConfig.NODE_PERIMETER_RADIUS + 3.5
	for def in GameConfig.NODE_DEFINITIONS:
		var np: Vector3 = def["pos"]
		if Vector2(px - np.x, pz - np.z).length() < min_node_dist:
			return false
	if TerrainMath.get_trail_distance(px, pz) < 7.0:
		return false
	var gx: int = int(floor(px / cell_size))
	var gz: int = int(floor(pz / cell_size))
	var rad: int = int(ceil(min_dist / cell_size))
	var min_sq: float = min_dist * min_dist
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var key := Vector2i(gx + dx, gz + dz)
			if not spatial_hash.has(key):
				continue
			var pts: Array = spatial_hash[key]
			for pt_v in pts:
				var pt: Vector2 = pt_v
				var ddx: float = px - pt.x
				var ddz: float = pz - pt.y
				if ddx * ddx + ddz * ddz < min_sq:
					return false
	return true


func _add_to_spatial_hash(spatial_hash: Dictionary, px: float, pz: float, cell_size: float) -> void:
	var key := Vector2i(int(floor(px / cell_size)), int(floor(pz / cell_size)))
	if not spatial_hash.has(key):
		spatial_hash[key] = []
	spatial_hash[key].append(Vector2(px, pz))


func _pick_tree_variant(rng: RandomNumberGenerator, z: float = 0.0) -> String:
	var roll: float = rng.randf()
	# More pine in northern mountain/highland forests, lush oak/birch/autumn mixed everywhere
	var pine_cutoff: float = 0.44 if z < -140.0 else 0.30
	if roll < pine_cutoff:
		return "pine"
	elif roll < pine_cutoff + 0.30:
		return "oak"
	elif roll < pine_cutoff + 0.48:
		return "birch"
	return "autumn"


func _spawn_resource_nodes() -> void:
	# Guaranteed camp starters stay fixed so both teams always have a known
	# first stone/bush source. Field minerals are re-planned every round
	# from the synced match seed (NetworkManager.match_settings
	# ["world_seed"], set by the host in start_match): sparse deposits are
	# a single node, large deposits are a tight group of 4-5 individually
	# mineable nodes. Every peer plans the same deposits in a round.
	var t0: int = Time.get_ticks_usec()
	var spatial_hash: Dictionary = {}
	var cell_size: float = 8.0
	_next_resource_idx = 0

	var starter_defs: Array[Array] = [
		# Near Crimson Base (-425, 50) & mirrored near Cobalt Base (+425, 50)
		["stone", Vector3(-398.0, 0.0, 34.0)],
		["stone", Vector3(-398.0, 0.0, 68.0)],
		["stone", Vector3(-355.0, 0.0, 22.0)],
		["stone", Vector3(-355.0, 0.0, 82.0)],
		["bush", Vector3(-404.0, 0.0, 28.0)],
		["bush", Vector3(-404.0, 0.0, 74.0)],
		["bush", Vector3(-365.0, 0.0, 14.0)],
		["bush", Vector3(-365.0, 0.0, 92.0)],
	]
	for item in starter_defs:
		var r_type: String = item[0]
		var pos_w_raw: Vector3 = item[1]
		var coords_list: Array = [pos_w_raw]
		if pos_w_raw.x < -300.0 and pos_w_raw.z > 0.0 and pos_w_raw.z < 110.0:
			# Mirror camp starter nodes symmetrically across East/West around (0, CAMP_Z)
			coords_list.append(Vector3(-pos_w_raw.x, 0.0, pos_w_raw.z))
		for raw_pos in coords_list:
			var h: float = get_terrain_height(raw_pos.x, raw_pos.z)
			if h < TerrainMath.get_water_level(raw_pos.x, raw_pos.z) + 0.9:
				continue
			var pos := Vector3(raw_pos.x, h, raw_pos.z)
			_spawn_mineral_node(r_type, pos, float(_next_resource_idx + 1) * 0.7, spatial_hash, cell_size)

	# Randomized field deposits for this round.
	world_seed = int(NetworkManager.match_settings.get("world_seed", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed if world_seed != 0 else 90210
	mineral_deposits = _plan_mineral_deposits(rng)
	var placed_nodes: int = 0
	for dep in mineral_deposits:
		var uids: Array = []
		for m_pos in dep["positions"]:
			var p: Vector3 = m_pos
			uids.append(_spawn_mineral_node(String(dep["type"]), p, rng.randf_range(0.0, TAU), spatial_hash, cell_size))
			placed_nodes += 1
		dep["uids"] = uids

	# Keep trees clear of pickups
	for p_uid in ground_pickups:
		var gp: GroundPickup = ground_pickups[p_uid]
		_add_to_spatial_hash(spatial_hash, gp.global_position.x, gp.global_position.z, cell_size)

	print("[WORLD] Mineral deposits: %d field deposits / %d nodes (seed=%d) in %.1fms" % [mineral_deposits.size(), placed_nodes, world_seed, (Time.get_ticks_usec() - t0) / 1000.0])
	await _spawn_harvestable_forest(spatial_hash, cell_size, _next_resource_idx)


func _spawn_mineral_node(r_type: String, pos: Vector3, yaw: float, spatial_hash: Dictionary, cell_size: float) -> String:
	_next_resource_idx += 1
	var uid := "res_%04d" % _next_resource_idx
	var rn := ResourceNode.new()
	rn.setup(uid, r_type, pos, yaw)
	_resources_root.add_child(rn)
	resource_nodes[uid] = rn
	_add_to_spatial_hash(spatial_hash, pos.x, pos.z, cell_size)
	return uid


func _plan_mineral_deposits(rng: RandomNumberGenerator) -> Array[Dictionary]:
	# Pure planning (no nodes spawned): same RNG seed + same terrain gives
	# the same deposits on every peer. Quotas are deposits, not nodes:
	# stone is common, iron is rarest. Bushes plan as sparse singles only.
	var plan: Array[Dictionary] = []
	var centers: Array[Vector2] = []
	var quotas: Array[Array] = [
		["stone", 24],
		["copper", 12],
		["tin", 8],
		["bush", 14],
		["iron", 6],
	]
	for q in quotas:
		var r_type: String = String(q[0])
		var quota: int = int(q[1])
		for _i in range(quota):
			var dep: Dictionary = _plan_one_deposit(rng, r_type, centers)
			if dep.is_empty():
				continue
			centers.append(dep["center2d"])
			plan.append(dep)
	return plan


func _plan_one_deposit(rng: RandomNumberGenerator, r_type: String, centers: Array) -> Dictionary:
	var size: int = 1
	if r_type != "bush":
		var roll: float = rng.randf()
		size = 1 if roll < 0.45 else (4 if roll < 0.85 else 5)
	for _attempt in range(800):
		var cx: float = rng.randf_range(-MINERAL_DEPOSIT_BOUND, MINERAL_DEPOSIT_BOUND)
		var cz: float = rng.randf_range(-MINERAL_DEPOSIT_BOUND, MINERAL_DEPOSIT_BOUND)
		if r_type == "bush" and TerrainMath.get_forest_density(cx, cz) < 0.25:
			continue
		if not _is_valid_mineral_center(cx, cz, centers):
			continue
		var offsets: Array[Vector2] = _deposit_offsets(rng, size)
		var positions: Array[Vector3] = []
		var ok: bool = true
		for off in offsets:
			var mx: float = cx + off.x
			var mz: float = cz + off.y
			if not _is_valid_mineral_spot(mx, mz):
				ok = false
				break
			positions.append(Vector3(mx, get_terrain_height(mx, mz), mz))
		if not ok:
			continue
		return {
			"type": r_type,
			"center": Vector3(cx, get_terrain_height(cx, cz), cz),
			"center2d": Vector2(cx, cz),
			"size": size,
			"positions": positions,
		}
	return {}


func _deposit_offsets(rng: RandomNumberGenerator, size: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = [Vector2.ZERO]
	if size <= 1:
		return offsets
	var base_angle: float = rng.randf_range(0.0, TAU)
	var ring: int = size - 1
	for i in range(ring):
		var ang: float = base_angle + TAU * float(i) / float(ring) + rng.randf_range(-0.22, 0.22)
		var rad: float = rng.randf_range(3.0, 3.6)
		offsets.append(Vector2(cos(ang) * rad, sin(ang) * rad))
	return offsets


func _is_valid_mineral_center(x: float, z: float, centers: Array) -> bool:
	if not _is_valid_mineral_spot(x, z):
		return false
	var p := Vector2(x, z)
	for c in centers:
		var center2d: Vector2 = c
		if p.distance_to(center2d) < MINERAL_DEPOSIT_MIN_CENTER_DIST:
			return false
	return true


func _is_valid_mineral_spot(x: float, z: float) -> bool:
	var h: float = get_terrain_height(x, z)
	if h < TerrainMath.get_water_level(x, z) + 1.2 or h > 44.0:
		return false
	# Gentle ground only: sampled 3 m neighbours must stay near this height.
	var h_max: float = h
	var h_min: float = h
	for off in [Vector2(3.0, 0.0), Vector2(-3.0, 0.0), Vector2(0.0, 3.0), Vector2(0.0, -3.0)]:
		var nh: float = get_terrain_height(x + off.x, z + off.y)
		h_max = maxf(h_max, nh)
		h_min = minf(h_min, nh)
	if h_max - h_min > 2.4:
		return false
	if Vector2(x + GameConfig.CAMP_X, z - GameConfig.CAMP_Z).length() < 24.0:
		return false
	if Vector2(x - GameConfig.CAMP_X, z - GameConfig.CAMP_Z).length() < 24.0:
		return false
	if is_inside_camp_village(x, z, 2.0):
		return false
	var min_node_dist: float = GameConfig.NODE_PERIMETER_RADIUS + 6.0
	for def in GameConfig.NODE_DEFINITIONS:
		var np: Vector3 = def["pos"]
		if Vector2(x - np.x, z - np.z).length() < min_node_dist:
			return false
	if TerrainMath.get_trail_distance(x, z) < 5.0:
		return false
	return true


func _spawn_harvestable_forest(_spatial_hash: Dictionary, _cell_size: float, start_idx: int) -> void:
	# Canopy-first Appalachian PA summer deciduous forest ecosystem (all 5 vertical layers,
	# Beer-Lambert canopy map, 4-tier MultiMesh + octahedral Impostor_LOD3, 100% harvestable Layer 1 & 2 timber).
	var t0: int = Time.get_ticks_usec()
	forest_ecosystem = ForestEcosystem.new()
	var excl_fn := func(ex: float, ez: float) -> bool:
		# Cheap checks first; the expensive height/trail math runs only
		# for candidates that pass everything else. All checks are pure,
		# so the boolean result is unchanged.
		if Vector2(ex + GameConfig.CAMP_X, ez - GameConfig.CAMP_Z).length() < 22.0 or Vector2(ex - GameConfig.CAMP_X, ez - GameConfig.CAMP_Z).length() < 22.0:
			return true
		if is_inside_camp_village(ex, ez, 4.0):
			return true
		var min_nd: float = GameConfig.NODE_PERIMETER_RADIUS + 3.5
		for def in GameConfig.NODE_DEFINITIONS:
			var np: Vector3 = def["pos"]
			if Vector2(ex - np.x, ez - np.z).length() < min_nd:
				return true
		if TerrainMath.get_trail_distance(ex, ez) < 7.0:
			return true
		var eh: float = TerrainMath.get_height(ex, ez)
		var ew: float = TerrainMath.get_water_level(ex, ez)
		if eh < ew + 1.0 or eh > 44.0:
			return true
		return false

	await forest_ecosystem.generate({
		"bounds_min": Vector2(-495.0, -495.0),
		"bounds_max": Vector2(495.0, 495.0),
		"cell_size": 4.0,
		"seed_val": 90421,
		"chunked_build": _is_chunked,
		"target_trees_per_ha": 520.0,
		"include_meadow_scatter": true,
		"meadow_trees_per_ha": 5.5,
		"enable_auto_clearings": true,
		"height_fn": get_terrain_height,
		"forest_mask_fn": TerrainMath.get_forest_density,
		"moisture_fn": TerrainMath.get_moisture,
		"exclusion_fn": excl_fn,
	})

	await _chunk_yield()
	if not is_inside_tree():
		return
	var forest_root := Node3D.new()
	forest_root.name = "AppalachianForest"
	add_child(forest_root)

	var lod_specs: Array = [
		{"key": "lod0", "begin": 0.0, "end": 300.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON},
		{"key": "lod1", "begin": 280.0, "end": 460.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON},
		{"key": "lod2", "begin": 440.0, "end": 680.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF},
		{"key": "impostor", "begin": 650.0, "end": 1200.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF},
	]
	var canopy_records: Array[Dictionary] = []
	canopy_records.append_array(forest_ecosystem.layer1_trees)
	canopy_records.append_array(forest_ecosystem.layer2_trees)

	var bindings: Array[Dictionary] = ForestEcosystem.build_tree_multimesh_chunks(
		forest_root, canopy_records, forest_ecosystem.catalog,
		Vector2(-495.0, -495.0), Vector2(495.0, 495.0), 12, lod_specs, "HarvestableTrees"
	)

	# Register EVERY Layer 1 & Layer 2 canopy tree as a lightweight harvestable ResourceNode
	# CRITICAL: set use_shared_multimesh = true BEFORE add_child(rn) so _ready() never spawns pine_0.scn!
	var idx: int = start_idx
	var _reg_count: int = 0
	for bind: Dictionary in bindings:
		var rec: Dictionary = bind["rec"]
		var mm_entries: Array = bind["mm_entries"]
		var variant: String = String(rec["variant"])
		var sp_name: String = String(rec["species"])
		var info: Dictionary = forest_ecosystem.catalog.get(variant, {})
		var t_rad: float = float(info.get("trunk_radius", 0.42))
		idx += 1
		var uid := "res_%05d" % idx
		var rn := ResourceNode.new()
		rn.setup_multimesh_tree(uid, rec["pos"] as Vector3, float(rec["yaw"]), sp_name, float(rec["scale"]), mm_entries, t_rad)
		_resources_root.add_child(rn)
		resource_nodes[uid] = rn
		_reg_count += 1
		if _reg_count % 2000 == 0:
			await _chunk_yield()
			if not is_inside_tree():
				return

	await _chunk_yield()
	if not is_inside_tree():
		return
	# Layer 3: Young Trees & Saplings (2-10m) — chunked MultiMesh
	var sap_specs: Array = [
		{"key": "lod0", "begin": 0.0, "end": 160.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON},
		{"key": "lod1", "begin": 145.0, "end": 300.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF},
	]
	ForestEcosystem.build_tree_multimesh_chunks(
		forest_root, forest_ecosystem.layer3_saplings, forest_ecosystem.catalog,
		Vector2(-495.0, -495.0), Vector2(495.0, 495.0), 10, sap_specs, "Saplings"
	)

	# Layer 4 (shrubs) & Layer 5 (logs, branches, mossy rocks, outcrops, mushrooms) — chunked MultiMesh
	await _chunk_yield()
	if not is_inside_tree():
		return
	await _spawn_forest_prop_chunks(forest_root, "Layer4_Shrubs", "res://assets/models/forest_shrub.glb", forest_ecosystem.layer4_shrubs, false, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 220.0, 8)
	await _chunk_yield()
	if not is_inside_tree():
		return
	await _spawn_forest_prop_chunks(forest_root, "Layer5_Logs", "res://assets/models/forest_log.glb", forest_ecosystem.layer5_logs, true, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 200.0, 8)
	await _chunk_yield()
	if not is_inside_tree():
		return
	await _spawn_forest_prop_chunks(forest_root, "Layer5_Branches", "res://assets/models/forest_branches.glb", forest_ecosystem.layer5_branches, true, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 140.0, 8)
	await _chunk_yield()
	if not is_inside_tree():
		return
	await _spawn_forest_prop_chunks(forest_root, "Layer5_Rocks", "res://assets/models/forest_rock_small.glb", forest_ecosystem.layer5_rocks, true, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 160.0, 8)
	await _chunk_yield()
	if not is_inside_tree():
		return
	# Large forest outcrops used to be decorative MultiMesh with no
	# collider. They are boulder-sized, so players read them as mineable
	# stone and get nothing. Spawn every one as a real mineable stone
	# ResourceNode instead (scaled stone boulder), keeping the
	# same positions, yaw, and scale the ecosystem generated. The small
	# Layer5_Rocks above stay as forest-floor detail: at ~0.8 m wide they
	# are far below mineable-boulder size and carry no such promise.
	var converted_outcrops: int = 0
	for rec in forest_ecosystem.layer5_outcrops:
		var out_pos: Vector3 = rec["pos"]
		idx += 1
		var out_uid := "res_%05d" % idx
		var out_rn := ResourceNode.new()
		out_rn.setup(out_uid, "stone", out_pos, float(rec.get("yaw", 0.0)), "outcrop", float(rec.get("scale", 1.0)))
		_resources_root.add_child(out_rn)
		resource_nodes[out_uid] = out_rn
		converted_outcrops += 1
	print("[WORLD] Forest outcrops converted to mineable stone nodes: %d" % converted_outcrops)
	await _chunk_yield()
	if not is_inside_tree():
		return
	await _spawn_forest_prop_chunks(forest_root, "Layer5_Mushrooms", "res://assets/models/forest_mushroom.glb", forest_ecosystem.layer5_mushrooms, false, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 85.0, 8)
	await _chunk_yield()
	if not is_inside_tree():
		return

	_index_forest_lod_groups(forest_root)
	print("[WORLD] Appalachian forest built in %.1fms | %s" % [(Time.get_ticks_usec() - t0) / 1000.0, forest_ecosystem.get_telemetry_summary()])


func _index_forest_lod_groups(forest_root: Node3D) -> void:
	_forest_lod_groups = {
		"lod0": [],
		"lod1": [],
		"lod2": [],
		"impostor": [],
		"sap_lod0": [],
		"sap_lod1": [],
		"shrubs": [],
		"logs": [],
		"branches": [],
		"rocks": [],
		"outcrops": [],
		"mushrooms": [],
	}
	for child: Node in forest_root.get_children():
		var cname: String = child.name
		if cname.begins_with("HarvestableTrees_"):
			for m: Node in child.get_children():
				var mmi := m as MultiMeshInstance3D
				if mmi == null:
					continue
				if mmi.name.ends_with("_lod0"):
					(_forest_lod_groups["lod0"] as Array).append(mmi)
				elif mmi.name.ends_with("_lod1"):
					(_forest_lod_groups["lod1"] as Array).append(mmi)
				elif mmi.name.ends_with("_lod2"):
					(_forest_lod_groups["lod2"] as Array).append(mmi)
				elif mmi.name.ends_with("_impostor"):
					(_forest_lod_groups["impostor"] as Array).append(mmi)
		elif cname.begins_with("Saplings_"):
			for m: Node in child.get_children():
				var mmi := m as MultiMeshInstance3D
				if mmi == null:
					continue
				if mmi.name.ends_with("_lod0"):
					(_forest_lod_groups["sap_lod0"] as Array).append(mmi)
				elif mmi.name.ends_with("_lod1"):
					(_forest_lod_groups["sap_lod1"] as Array).append(mmi)
		elif cname == "Layer4_Shrubs":
			_append_mmis(child, _forest_lod_groups["shrubs"] as Array)
		elif cname == "Layer5_Logs":
			_append_mmis(child, _forest_lod_groups["logs"] as Array)
		elif cname == "Layer5_Branches":
			_append_mmis(child, _forest_lod_groups["branches"] as Array)
		elif cname == "Layer5_Rocks":
			_append_mmis(child, _forest_lod_groups["rocks"] as Array)
		elif cname == "Layer5_Outcrops":
			_append_mmis(child, _forest_lod_groups["outcrops"] as Array)
		elif cname == "Layer5_Mushrooms":
			_append_mmis(child, _forest_lod_groups["mushrooms"] as Array)


func _append_mmis(parent: Node, out: Array) -> void:
	for c: Node in parent.get_children():
		if c is MultiMeshInstance3D:
			out.append(c)


func _set_group_range(key: String, begin_d: float, end_d: float) -> void:
	if not _forest_lod_groups.has(key):
		return
	var arr: Array = _forest_lod_groups[key]
	var b_margin: float = 16.0 if begin_d > 0.0 else 0.0
	for item in arr:
		var mmi: MultiMeshInstance3D = item
		if is_instance_valid(mmi):
			mmi.visibility_range_begin = begin_d
			mmi.visibility_range_begin_margin = b_margin
			mmi.visibility_range_end = end_d
			mmi.visibility_range_end_margin = 16.0 if end_d > 0.0 else 0.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _set_group_shadow(key: String, mode: int) -> void:
	if not _forest_lod_groups.has(key):
		return
	var arr: Array = _forest_lod_groups[key]
	for item in arr:
		var mmi: MultiMeshInstance3D = item
		if is_instance_valid(mmi):
			mmi.cast_shadow = mode


func apply_graphics_settings() -> void:
	GraphicsManager.apply_global_render_settings(get_viewport())

	# 1. Shadows
	var sh_q: int = GraphicsManager.get_setting("shadows")
	if _sun_light != null:
		_sun_light.shadow_opacity = 0.88 if sh_q == GraphicsManager.QUALITY_HIGH else 1.0
		match sh_q:
			GraphicsManager.QUALITY_LOW:
				_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				_sun_light.directional_shadow_max_distance = 45.0
				_sun_light.directional_shadow_split_1 = 0.30
				_sun_light.shadow_blur = 1.15
			GraphicsManager.QUALITY_MEDIUM:
				_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				_sun_light.directional_shadow_max_distance = 110.0
				_sun_light.shadow_blur = 1.0
				_sun_light.directional_shadow_split_1 = 0.09
				_sun_light.directional_shadow_split_2 = 0.24
				_sun_light.directional_shadow_split_3 = 0.50
			_:
				_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				_sun_light.directional_shadow_max_distance = 245.0
				_sun_light.shadow_blur = 0.95
				_sun_light.directional_shadow_split_1 = 0.08
				_sun_light.directional_shadow_split_2 = 0.22
				_sun_light.directional_shadow_split_3 = 0.48
	var sh_on: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var sh_off: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_set_group_shadow("lod0", sh_on)
	_set_group_shadow("lod1", sh_off if sh_q == GraphicsManager.QUALITY_LOW else sh_on)
	_set_group_shadow("sap_lod0", sh_on if sh_q >= GraphicsManager.QUALITY_HIGH else sh_off)
	_set_group_shadow("shrubs", sh_on if sh_q >= GraphicsManager.QUALITY_HIGH else sh_off)
	_set_group_shadow("logs", sh_off if sh_q == GraphicsManager.QUALITY_LOW else sh_on)
	_set_group_shadow("rocks", sh_on if sh_q >= GraphicsManager.QUALITY_HIGH else sh_off)
	_set_group_shadow("outcrops", sh_off if sh_q == GraphicsManager.QUALITY_LOW else sh_on)

	# 2. SSAO, SSIL, Post-FX & Atmospheric Perspective
	if _world_env_res != null:
		match GraphicsManager.get_setting("ssao"):
			GraphicsManager.QUALITY_LOW:
				_world_env_res.ssao_enabled = false
			GraphicsManager.QUALITY_MEDIUM:
				_world_env_res.ssao_enabled = true
				_world_env_res.ssao_radius = 1.6
				_world_env_res.ssao_intensity = 2.4
				_world_env_res.ssao_power = 1.6
				_world_env_res.ssao_detail = 0.7
				_world_env_res.ssao_horizon = 0.05
				_world_env_res.ssao_light_affect = 0.42
				_world_env_res.ssao_ao_channel_affect = 0.35
			_:
				_world_env_res.ssao_enabled = true
				_world_env_res.ssao_radius = 1.85
				_world_env_res.ssao_intensity = 2.9
				_world_env_res.ssao_power = 1.85
				_world_env_res.ssao_detail = 1.2
				_world_env_res.ssao_horizon = 0.04
				_world_env_res.ssao_light_affect = 0.45
				_world_env_res.ssao_ao_channel_affect = 0.55

		match GraphicsManager.get_setting("ssil"):
			GraphicsManager.QUALITY_LOW:
				_world_env_res.ssil_enabled = false
			GraphicsManager.QUALITY_MEDIUM:
				_world_env_res.ssil_enabled = true
				_world_env_res.ssil_radius = 4.5
				_world_env_res.ssil_intensity = 0.85
				_world_env_res.ssil_sharpness = 0.90
				_world_env_res.ssil_normal_rejection = 0.90
			_:
				_world_env_res.ssil_enabled = true
				_world_env_res.ssil_radius = 8.0
				_world_env_res.ssil_intensity = 2.05
				_world_env_res.ssil_sharpness = 0.85
				_world_env_res.ssil_normal_rejection = 0.80

		var mist_enabled := GraphicsManager.get_setting("post_fx") == GraphicsManager.QUALITY_HIGH
		_world_env_res.volumetric_fog_enabled = mist_enabled
		_valley_mist.visible = mist_enabled
		match GraphicsManager.get_setting("post_fx"):
			GraphicsManager.QUALITY_LOW:
				_world_env_res.glow_enabled = false
				_world_env_res.glow_bloom = 0.0
				_world_env_res.fog_aerial_perspective = 0.0
				_world_env_res.fog_sky_affect = 0.0
			GraphicsManager.QUALITY_MEDIUM:
				_world_env_res.glow_enabled = true
				_world_env_res.glow_intensity = 0.15
				_world_env_res.glow_bloom = 0.0
				_world_env_res.fog_aerial_perspective = 0.10
				_world_env_res.fog_sky_affect = 0.03
			_:
				_world_env_res.glow_enabled = true
				_world_env_res.glow_intensity = 0.20
				_world_env_res.glow_bloom = 0.0
				_world_env_res.fog_aerial_perspective = 0.16
				_world_env_res.fog_sky_affect = 0.08

	# 3. Forest LOD & Draw Distances (GPU dithered cross-fade)
	var forest_quality := GraphicsManager.get_setting("forest_lod")
	for group in ["lod0", "sap_lod0"]:
		ForestEcosystem.apply_high_tree_detail(_forest_lod_groups.get(group, []), forest_quality == GraphicsManager.QUALITY_HIGH)
	match forest_quality:
		GraphicsManager.QUALITY_LOW:
			_set_group_range("lod0", 0.0, 22.0)
			_set_group_range("lod1", 18.0, 60.0)
			_set_group_range("lod2", 52.0, 130.0)
			_set_group_range("impostor", 120.0, 460.0)
			_set_group_range("sap_lod0", 0.0, 20.0)
			_set_group_range("sap_lod1", 16.0, 55.0)
			_set_group_range("shrubs", 0.0, 50.0)
			_set_group_range("logs", 0.0, 50.0)
			_set_group_range("branches", 0.0, 34.0)
			_set_group_range("rocks", 0.0, 38.0)
			_set_group_range("outcrops", 0.0, 100.0)
			_set_group_range("mushrooms", 0.0, 22.0)
		GraphicsManager.QUALITY_MEDIUM:
			_set_group_range("lod0", 0.0, 100.0)
			_set_group_range("lod1", 88.0, 210.0)
			_set_group_range("lod2", 195.0, 380.0)
			_set_group_range("impostor", 360.0, 800.0)
			_set_group_range("sap_lod0", 0.0, 75.0)
			_set_group_range("sap_lod1", 65.0, 160.0)
			_set_group_range("shrubs", 0.0, 130.0)
			_set_group_range("logs", 0.0, 120.0)
			_set_group_range("branches", 0.0, 85.0)
			_set_group_range("rocks", 0.0, 95.0)
			_set_group_range("outcrops", 0.0, 220.0)
			_set_group_range("mushrooms", 0.0, 50.0)
		_:
			_set_group_range("lod0", 0.0, 300.0)
			_set_group_range("lod1", 280.0, 460.0)
			_set_group_range("lod2", 440.0, 680.0)
			_set_group_range("impostor", 650.0, 1200.0)
			_set_group_range("sap_lod0", 0.0, 160.0)
			_set_group_range("sap_lod1", 145.0, 300.0)
			_set_group_range("shrubs", 0.0, 220.0)
			_set_group_range("logs", 0.0, 200.0)
			_set_group_range("branches", 0.0, 140.0)
			_set_group_range("rocks", 0.0, 160.0)
			_set_group_range("outcrops", 0.0, 360.0)
			_set_group_range("mushrooms", 0.0, 85.0)

	# 4. Ground Clutter (100% close-up density on ALL tiers; scales active radius, draw distance, horizon grass, pebbles & bump detail)
	var cl_q: int = GraphicsManager.get_setting("clutter")
	_clutter_density_mult = 1.0
	var g_end: float = 120.0
	var f_end: float = 160.0
	var fl_end: float = 165.0
	var peb_end: float = 85.0
	var fol_q: int = 2
	var hg_vis: bool = true
	var hg_begin: float = 88.0
	var hg_end: float = 830.0
	match cl_q:
		GraphicsManager.QUALITY_LOW:
			_clutter_active_radius = 2 # 5x5 = 25 chunks
			g_end = 58.0
			f_end = 64.0
			fl_end = 58.0
			peb_end = 0.0
			fol_q = 0
			hg_vis = false
		GraphicsManager.QUALITY_MEDIUM:
			_clutter_active_radius = 3 # 7x7 = 49 chunks
			g_end = 96.0
			f_end = 110.0
			fl_end = 98.0
			peb_end = 46.0
			fol_q = 1
			hg_vis = true
			hg_begin = 70.0
			hg_end = 280.0
		_:
			_clutter_active_radius = 4 # 9x9 = 81 chunks
	_pebble_draw_end = peb_end
	var high_grass := cl_q == GraphicsManager.QUALITY_HIGH
	var tuft := _fine_grass_mesh if high_grass else _grass_mesh
	for mmi: MultiMeshInstance3D in _grass_chunks:
		if mmi.multimesh.mesh != tuft:
			mmi.multimesh.mesh = tuft
		mmi.visibility_range_end = g_end
		mmi.visibility_range_end_margin = 18.0 if high_grass else 24.0
		mmi.visibility_range_fade_mode = (
			GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if high_grass
			else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		)
	for mmi: MultiMeshInstance3D in _fern_chunks:
		mmi.visibility_range_end = f_end
	for mmi: MultiMeshInstance3D in _flower_chunks:
		mmi.visibility_range_end = fl_end
	for mmi: MultiMeshInstance3D in _pebble_chunks:
		mmi.visibility_range_end = peb_end
		if peb_end <= 0.0:
			mmi.visible = false
	var horizon_tuft := _fine_horizon_grass_mesh if high_grass else _horizon_grass_mesh
	for mmi: MultiMeshInstance3D in _horizon_grass_chunks:
		if mmi.multimesh.mesh != horizon_tuft:
			mmi.multimesh.mesh = horizon_tuft
		mmi.visible = hg_vis
		mmi.visibility_range_begin = hg_begin
		mmi.visibility_range_begin_margin = 32.0 if high_grass else 18.0
		mmi.visibility_range_end = hg_end
		mmi.visibility_range_end_margin = 60.0 if high_grass else 45.0
	if _grass_mat != null:
		_grass_mat.set_shader_parameter("quality_level", fol_q)
	if _fern_mat != null:
		_fern_mat.set_shader_parameter("quality_level", fol_q)
	for fm: ShaderMaterial in _flower_mats:
		fm.set_shader_parameter("quality_level", fol_q)
	if _applied_clutter_quality != -1 and _applied_clutter_quality != cl_q:
		var active_cam := get_viewport().get_camera_3d()
		var center: Vector3 = active_cam.global_position if active_cam != null else (local_player.global_position if local_player != null else Vector3.ZERO)
		force_refresh_clutter_around(center)
	_applied_clutter_quality = cl_q

	# 4b. Independent Foliage Wind (grass, ferns, wildflowers & tree canopy sway)
	var wind_q: int = GraphicsManager.get_setting("wind")
	var g_wind: float = 0.22
	var g_flut: float = 0.050
	var f_wind: float = 0.10
	var f_flut: float = 0.042
	var fl_wind: float = 0.18
	var fl_flut: float = 0.045
	var tree_wind: float = 0.075
	match wind_q:
		GraphicsManager.QUALITY_LOW:
			g_wind = 0.0
			g_flut = 0.0
			f_wind = 0.0
			f_flut = 0.0
			fl_wind = 0.0
			fl_flut = 0.0
			tree_wind = 0.0
		GraphicsManager.QUALITY_MEDIUM:
			g_wind = 0.16
			g_flut = 0.022
			f_wind = 0.07
			f_flut = 0.018
			fl_wind = 0.12
			fl_flut = 0.018
			tree_wind = 0.04
	for mat: ShaderMaterial in _fiber_materials.values():
		mat.set_shader_parameter("wind_strength", g_wind * 0.6)
		mat.set_shader_parameter("flutter_strength", g_flut)
		mat.set_shader_parameter("quality_level", fol_q)
	if _grass_mat != null:
		_grass_mat.set_shader_parameter("wind_strength", g_wind)
		_grass_mat.set_shader_parameter("flutter_strength", g_flut)
	if _fern_mat != null:
		_fern_mat.set_shader_parameter("wind_strength", f_wind)
		_fern_mat.set_shader_parameter("flutter_strength", f_flut)
	for fm: ShaderMaterial in _flower_mats:
		fm.set_shader_parameter("wind_strength", fl_wind)
		fm.set_shader_parameter("flutter_strength", fl_flut)
	for lm: ShaderMaterial in _tree_leaf_mats:
		lm.set_shader_parameter("wind_strength", tree_wind)

	# 5. Water & Sky Shader Tiers
	if _water_mat != null:
		_water_mat.set_shader_parameter("quality_level", GraphicsManager.get_setting("water"))
	if _world_env_res != null:
		# Screen-space reflections on High tier only (half-size by project
		# default). Probes + sky radiance carry Medium/Low.
		_world_env_res.ssr_enabled = GraphicsManager.get_setting("water") >= GraphicsManager.QUALITY_HIGH
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("quality_level", GraphicsManager.get_setting("sky_clouds"))

	# 6. Terrain3D Detail (bump/AO/filtering/3D displacement)
	if terrain != null and is_instance_valid(terrain):
		var ter_q: int = GraphicsManager.get_setting("terrain")
		terrain.cast_shadows = sh_off if ter_q == GraphicsManager.QUALITY_LOW else sh_on
		if terrain.material != null:
			terrain.material.macro_variation_enabled = ter_q >= GraphicsManager.QUALITY_MEDIUM
			terrain.material.dual_scaling_enabled = ter_q >= GraphicsManager.QUALITY_HIGH
			terrain.material.output_ambient_occlusion = ter_q >= GraphicsManager.QUALITY_MEDIUM
			terrain.material.displacement_scale = 1.0 if ter_q >= GraphicsManager.QUALITY_HIGH else 0.0
			terrain.material.displacement_sharpness = 0.35
			terrain.material.texture_filtering = 1 if ter_q == GraphicsManager.QUALITY_LOW else 0
			preload("res://scripts/gameplay/TerrainVisuals.gd").apply(terrain.material, ter_q == GraphicsManager.QUALITY_HIGH)


func _collect_mesh_instances_recursive(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and n.mesh != null:
		out.append(n)
	for c in n.get_children():
		_collect_mesh_instances_recursive(c, out)


func _spawn_forest_prop_chunks(parent: Node3D, grp_name: String, glb_path: String, records: Array[Dictionary], align_slope: bool, cast_sh: int, vis_end: float, grid_n: int) -> void:
	if records.is_empty() or not ResourceLoader.exists(glb_path):
		return
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(inst, mesh_nodes)
	if mesh_nodes.is_empty():
		inst.free()
		return

	var grp_root := Node3D.new()
	grp_root.name = grp_name
	parent.add_child(grp_root)

	var chunk_count: int = grid_n * grid_n
	var buckets: Array = []
	for _ci in range(chunk_count):
		buckets.append([])
	var _rec_i: int = 0
	for r: Dictionary in records:
		var p: Vector3 = r["pos"]
		var gx: int = clampi(int(((p.x + 495.0) / 990.0) * float(grid_n)), 0, grid_n - 1)
		var gz: int = clampi(int(((p.z + 495.0) / 990.0) * float(grid_n)), 0, grid_n - 1)
		buckets[gz * grid_n + gx].append(r)
		_rec_i += 1
		if _rec_i % 2000 == 0:
			await _yield_if_slice_expired()
			if not is_inside_tree():
				return

	var shared_mats: Array[Material] = []
	for src_mi: MeshInstance3D in mesh_nodes:
		var am: Material = src_mi.get_active_material(0)
		var dm: Material = am.duplicate() if am != null else null
		if dm is StandardMaterial3D:
			var sm := dm as StandardMaterial3D
			sm.vertex_color_use_as_albedo = true
			if grp_name == "Layer4_Shrubs" and src_mi.name.contains("Foliage"):
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				sm.alpha_scissor_threshold = 0.34
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		shared_mats.append(dm)

	for ci in range(chunk_count):
		await _yield_if_slice_expired()
		if not is_inside_tree():
			return
		var crecs: Array = buckets[ci]
		if crecs.is_empty():
			continue
		for m_idx in range(mesh_nodes.size()):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = mesh_nodes[m_idx].mesh
			mm.instance_count = crecs.size()
			for i in range(crecs.size()):
				var r: Dictionary = crecs[i]
				var sc: float = float(r["scale"])
				var b: Basis = ForestEcosystem.align_basis_to_normal(r["normal"] as Vector3, float(r["yaw"]), sc) if (align_slope and r.has("normal")) else Basis(Vector3.UP, float(r["yaw"])).scaled(Vector3(sc, sc, sc))
				mm.set_instance_transform(i, Transform3D(b, r["pos"] as Vector3))
				var sh: float = lerpf(1.0, 0.56, clampf(float(r.get("canopy_at_pos", 0.5)), 0.0, 1.0))
				mm.set_instance_color(i, Color(sh, sh, sh))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "C%02d_%d" % [ci, m_idx]
			mmi.multimesh = mm
			mmi.cast_shadow = cast_sh
			mmi.visibility_range_end = vis_end
			mmi.visibility_range_end_margin = 14.0
			if shared_mats[m_idx] != null:
				mmi.material_override = shared_mats[m_idx]
			grp_root.add_child(mmi)

	inst.free()


func _spawn_animals() -> void:
	# 18 mirrored pairs = 36 roaming animals (16 Rabbits, 12 Deer, 8 Bears), grounded dry across watershed
	var animal_defs: Array[Array] = [
		["rabbit", Vector3(-392.0, 0.0, 32.0)],
		["rabbit", Vector3(-392.0, 0.0, 72.0)],
		["rabbit", Vector3(-280.0, 0.0, 12.0)],
		["rabbit", Vector3(-280.0, 0.0, 96.0)],
		["rabbit", Vector3(-165.0, 0.0, 26.0)],
		["rabbit", Vector3(-155.0, 0.0, 108.0)],
		["rabbit", Vector3(-86.0, 0.0, 42.0)],
		["rabbit", Vector3(-88.0, 0.0, 86.0)],
		["rabbit", Vector3(392.0, 0.0, 32.0)],
		["rabbit", Vector3(392.0, 0.0, 72.0)],
		["rabbit", Vector3(280.0, 0.0, 14.0)],
		["rabbit", Vector3(280.0, 0.0, 94.0)],
		["rabbit", Vector3(165.0, 0.0, 24.0)],
		["rabbit", Vector3(155.0, 0.0, 106.0)],
		["rabbit", Vector3(88.0, 0.0, 42.0)],
		["rabbit", Vector3(88.0, 0.0, 86.0)],
		["deer", Vector3(-315.0, 0.0, -52.0)],
		["deer", Vector3(-285.0, 0.0, 155.0)],
		["deer", Vector3(-155.0, 0.0, -108.0)],
		["deer", Vector3(-135.0, 0.0, 195.0)],
		["deer", Vector3(-92.0, 0.0, 78.0)],
		["deer", Vector3(-215.0, 0.0, -195.0)],
		["deer", Vector3(315.0, 0.0, -68.0)],
		["deer", Vector3(295.0, 0.0, 165.0)],
		["deer", Vector3(145.0, 0.0, -125.0)],
		["deer", Vector3(165.0, 0.0, 245.0)],
		["deer", Vector3(95.0, 0.0, 78.0)],
		["deer", Vector3(245.0, 0.0, -185.0)],
		["bear", Vector3(-335.0, 0.0, -145.0)],
		["bear", Vector3(-195.0, 0.0, 290.0)],
		["bear", Vector3(-155.0, 0.0, -255.0)],
		["bear", Vector3(-120.0, 0.0, 325.0)],
		["bear", Vector3(165.0, 0.0, -210.0)],
		["bear", Vector3(120.0, 0.0, -280.0)],
		["bear", Vector3(355.0, 0.0, 195.0)],
		["bear", Vector3(140.0, 0.0, 350.0)],
	]
	var idx: int = 0
	for item in animal_defs:
		var sp: String = item[0]
		var raw_pos: Vector3 = item[1]
		var px: float = raw_pos.x
		var pz: float = raw_pos.z
		var h: float = get_terrain_height(px, pz)
		if h < TerrainMath.get_water_level(px, pz) + 0.6:
			px += -26.0 if px < 0.0 else 26.0
			h = get_terrain_height(px, pz)
		idx += 1
		var uid := "ani_%03d" % idx
		var an: Animal = ANIMAL_SCENE.instantiate()
		_animals_root.add_child(an)
		an.setup(uid, sp, Vector3(px, h + 0.15, pz), float(idx) * 1.1, self)
		animals[uid] = an


func _spawn_ground_pickups() -> void:
	# Guaranteed starter pairs outside both camps (+-425, 50) and on Central Citadel Island (0, 60)
	var starter_pickups: Array[Array] = [
		["stick", Vector3(-413.0, 0.0, 44.5)],
		["stick", Vector3(-413.0, 0.0, 55.5)],
		["stick", Vector3(-408.0, 0.0, 40.5)],
		["stick", Vector3(-408.0, 0.0, 59.5)],
		["stick", Vector3(-402.0, 0.0, 46.0)],
		["stick", Vector3(-402.0, 0.0, 54.0)],
		["stone", Vector3(-414.5, 0.0, 46.8)],
		["stone", Vector3(-414.5, 0.0, 53.2)],
		["stone", Vector3(-406.0, 0.0, 42.8)],
		["stone", Vector3(-406.0, 0.0, 57.2)],
		["stone", Vector3(-398.0, 0.0, 55.8)],
		["stone", Vector3(-398.0, 0.0, 44.2)],
		["yarrow", Vector3(-410.0, 0.0, 40.0)],
		["yarrow", Vector3(-410.0, 0.0, 60.0)],
		# Mirror for Cobalt Base (+425, 50)
		["stick", Vector3(413.0, 0.0, 44.5)],
		["stick", Vector3(413.0, 0.0, 55.5)],
		["stick", Vector3(408.0, 0.0, 40.5)],
		["stick", Vector3(408.0, 0.0, 59.5)],
		["stick", Vector3(402.0, 0.0, 46.0)],
		["stick", Vector3(402.0, 0.0, 54.0)],
		["stone", Vector3(414.5, 0.0, 46.8)],
		["stone", Vector3(414.5, 0.0, 53.2)],
		["stone", Vector3(406.0, 0.0, 42.8)],
		["stone", Vector3(406.0, 0.0, 57.2)],
		["stone", Vector3(398.0, 0.0, 55.8)],
		["stone", Vector3(398.0, 0.0, 44.2)],
		["yarrow", Vector3(410.0, 0.0, 40.0)],
		["yarrow", Vector3(410.0, 0.0, 60.0)],
		# Central Citadel Island (0, 60) -> 2 sticks + 2 stones + 1 yarrow
		["stick", Vector3(-18.0, 0.0, 49.0)],
		["stick", Vector3(18.0, 0.0, 71.0)],
		["stone", Vector3(-17.0, 0.0, 73.0)],
		["stone", Vector3(17.0, 0.0, 47.0)],
		["yarrow", Vector3(-15.0, 0.0, 58.0)],
	]

	var placed_2d: Array[Vector2] = []
	var idx: int = 0
	for item in starter_pickups:
		var kind: String = item[0]
		var raw_pos: Vector3 = item[1]
		var h: float = get_terrain_height(raw_pos.x, raw_pos.z)
		if h < TerrainMath.get_water_level(raw_pos.x, raw_pos.z) + 0.5:
			continue
		idx += 1
		var uid := "pick_%03d" % idx
		var gp: GroundPickup = PICKUP_SCENE.instantiate()
		_pickups_root.add_child(gp)
		gp.setup(uid, kind, Vector3(raw_pos.x, h, raw_pos.z), float(idx) * 0.9)
		ground_pickups[uid] = gp
		placed_2d.append(Vector2(raw_pos.x, raw_pos.z))

	# Procedural balanced scatter across the entire 1 km x 1 km watershed (~315 total pickups)
	var pick_rng := RandomNumberGenerator.new()
	pick_rng.seed = 51823
	var scatter_target: int = 282
	var scatter_placed: int = 0
	var attempts: int = 0
	while scatter_placed < scatter_target and attempts < 10000:
		attempts += 1
		var px: float = pick_rng.randf_range(-478.0, 478.0)
		var pz: float = pick_rng.randf_range(-450.0, 478.0)
		var h_p: float = get_terrain_height(px, pz)
		var water_y: float = TerrainMath.get_water_level(px, pz)
		if h_p < water_y + 0.85 or h_p > 42.0:
			continue
		var p2 := Vector2(px, pz)
		if p2.distance_to(Vector2(-GameConfig.CAMP_X, GameConfig.CAMP_Z)) < 10.0 or p2.distance_to(Vector2(GameConfig.CAMP_X, GameConfig.CAMP_Z)) < 10.0:
			continue
		if is_inside_camp_village(px, pz, 1.0):
			continue
		var blocked: bool = false
		for def in GameConfig.NODE_DEFINITIONS:
			var np: Vector3 = def["pos"]
			if p2.distance_to(Vector2(np.x, np.z)) < 5.0:
				blocked = true
				break
		if blocked:
			continue
		for existing in placed_2d:
			if p2.distance_to(existing) < 16.0:
				blocked = true
				break
		if blocked:
			continue

		var f_dens: float = TerrainMath.get_forest_density(px, pz)
		var river_d: float = TerrainMath.get_river_signed_distance(px, pz)
		var stone_prob: float = 0.65 if (h_p > 22.0 or river_d < 26.0) else (0.34 if f_dens >= 0.45 else 0.48)
		# Yarrow is a sun-loving meadow/edge herb: only in open or lightly
		# forested ground, roughly 1 in 10 eligible scatter spots.
		var kind_s: String = "stone" if pick_rng.randf() < stone_prob else "stick"
		if f_dens < 0.50 and pick_rng.randf() < 0.10:
			kind_s = "yarrow"
		idx += 1
		var uid := "pick_%03d" % idx
		var gp: GroundPickup = PICKUP_SCENE.instantiate()
		_pickups_root.add_child(gp)
		gp.setup(uid, kind_s, Vector3(px, h_p, pz), pick_rng.randf_range(0.0, TAU))
		ground_pickups[uid] = gp
		placed_2d.append(p2)
		scatter_placed += 1


func _spawn_players() -> void:
	var roster := NetworkManager.players
	if roster.is_empty():
		# Fallback solo spawn if world.tscn is launched directly in editor
		roster = {1: {"name": "Survivor", "team": GameConfig.TEAM_RED}}

	var team_counts := {GameConfig.TEAM_RED: 0, GameConfig.TEAM_BLUE: 0}
	var sorted_ids := roster.keys()
	sorted_ids.sort()
	for pid in sorted_ids:
		var info: Dictionary = roster[pid]
		var p_team: int = int(info.get("team", GameConfig.TEAM_RED))
		var t_idx: int = int(team_counts.get(p_team, 0))
		team_counts[p_team] = t_idx + 1
		var spawn_pos := GameConfig.get_spawn_position(p_team, t_idx)
		spawn_pos.y = get_terrain_height(spawn_pos.x, spawn_pos.z) + 0.35

		var p: Player = PLAYER_SCENE.instantiate()
		p.name = "Player_%d" % pid
		_players_root.add_child(p)
		p.configure(int(pid), str(info.get("name", "Player")), p_team, spawn_pos, self)
		if p_team == GameConfig.TEAM_BLUE:
			p.rotation.y = PI * 0.5
		else:
			p.rotation.y = -PI * 0.5
		players[int(pid)] = p
		if p.is_local_player():
			local_player = p


func _process(delta: float) -> void:
	if not _build_complete:
		# Still building (chunked): LoadingOverlay animates its own dots.
		return
	if not preview_mode and not match_over and not _time_of_day_override:
		time_of_day_hours = fposmod(time_of_day_hours + (24.0 / maxf(60.0, match_duration_sec)) * delta, 24.0)
		_apply_time_of_day(false)

	# Stream lush grass/ferns/wildflowers around active viewport camera & modulate ambient by canopy
	var active_cam := get_viewport().get_camera_3d()
	var cam_pos: Vector3 = active_cam.global_position if active_cam != null else (local_player.global_position if local_player != null else Vector3.ZERO)
	_update_clutter_streaming(cam_pos)
	_update_underwater_fog()
	if _water_mat != null and local_player != null:
		# Ripple rings only while actually swimming (not when crossing a
		# bridge over deep water, where terrain depth also exceeds 1.15 m).
		var ripple_pos: Vector3 = local_player.global_position if bool(local_player.get("is_swimming")) else Vector3(-9999.0, -9999.0, -9999.0)
		_water_mat.set_shader_parameter("player_pos", ripple_pos)
	if _world_env_res != null and forest_ecosystem != null:
		var c_here: float = forest_ecosystem.sample_canopy(cam_pos.x, cam_pos.z)
		var shade_t: float = smoothstep(0.18, 0.92, c_here)
		var day_fill := 1.85 if GraphicsManager.get_setting("ssil") == GraphicsManager.QUALITY_HIGH else 1.38
		var canopy_energy_target: float = _base_ambient_energy * lerpf(1.0, lerpf(day_fill, 0.82, _current_night_factor), shade_t)
		var canopy_sky_target: float = lerpf(_base_ambient_sky_contrib, _base_ambient_sky_contrib * 0.45, shade_t)
		_world_env_res.ambient_light_energy = lerpf(_world_env_res.ambient_light_energy, canopy_energy_target, clampf(delta * 4.0, 0.0, 1.0))
		_world_env_res.ambient_light_sky_contribution = lerpf(_world_env_res.ambient_light_sky_contribution, canopy_sky_target, clampf(delta * 4.0, 0.0, 1.0))

	if match_over:
		return
	if preview_mode:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	# Respawn timers
	for pid in players:
		var p: Player = players[pid]
		if p.is_dead:
			p.respawn_timer -= delta
			if p.respawn_timer <= 0.0:
				_respawn_player(p)

	# 1-second scoring tick: +1 point/sec per owned TerritoryNode
	_score_accum += delta
	if _score_accum >= 1.0:
		_score_accum -= 1.0
		step_scoring_tick(1.0)
		_broadcast_match_state()

	# Sync wildlife positions to remote clients at 10 Hz in MTU-safe batches (<= 14 animals per RPC)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_animal_sync_accum += delta
		if _animal_sync_accum >= 0.10:
			_animal_sync_accum = 0.0
			var batch := {}
			for uid in animals:
				var an: Animal = animals[uid]
				if an.is_alive:
					batch[uid] = [an.global_position, an.rotation.y]
					if batch.size() >= 14:
						sync_animals_snapshot.rpc(batch)
						batch = {}
			if not batch.is_empty():
				sync_animals_snapshot.rpc(batch)


func step_scoring_tick(elapsed_sec: float) -> Dictionary:
	if match_over:
		return {"match_over": true, "winner": winner_team}

	time_remaining = maxf(0.0, time_remaining - elapsed_sec)
	if not _time_of_day_override:
		time_of_day_hours = compute_time_of_day_hours(time_remaining, match_duration_sec)
		_apply_time_of_day(false)
	for nid in territory_nodes:
		var tn: TerritoryNode = territory_nodes[nid]
		if tn.owner_team == GameConfig.TEAM_RED or tn.owner_team == GameConfig.TEAM_BLUE:
			scores[tn.owner_team] = int(scores.get(tn.owner_team, 0)) + 1

	return evaluate_match_state()


func evaluate_match_state() -> Dictionary:
	if int(scores[GameConfig.TEAM_RED]) >= point_cap:
		match_over = true
		winner_team = GameConfig.TEAM_RED
	elif int(scores[GameConfig.TEAM_BLUE]) >= point_cap:
		match_over = true
		winner_team = GameConfig.TEAM_BLUE
	elif time_remaining <= 0.0:
		match_over = true
		var r := int(scores[GameConfig.TEAM_RED])
		var b := int(scores[GameConfig.TEAM_BLUE])
		if r > b:
			winner_team = GameConfig.TEAM_RED
		elif b > r:
			winner_team = GameConfig.TEAM_BLUE
		else:
			winner_team = GameConfig.TEAM_NONE

	if match_over and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_match_over.rpc(winner_team, scores)
	return {"match_over": match_over, "winner": winner_team}


# ==============================================================================
# SERVER GAMEPLAY HANDLERS (ALSO CALLABLE IN UNIT TESTS)
# ==============================================================================

func get_nearest_territory_node(pos: Vector3, max_dist: float = 4.2) -> TerritoryNode:
	var best: TerritoryNode = null
	var best_d := max_dist
	for nid in territory_nodes:
		var tn: TerritoryNode = territory_nodes[nid]
		var d := Vector2(pos.x - tn.global_position.x, pos.z - tn.global_position.z).length()
		if d <= best_d:
			best_d = d
			best = tn
	return best


func get_nearest_ground_pickup(pos: Vector3, max_dist: float = 3.6) -> GroundPickup:
	var best: GroundPickup = null
	var best_d := max_dist
	for uid in ground_pickups:
		var gp: GroundPickup = ground_pickups[uid]
		if gp.collected:
			continue
		var d := Vector2(pos.x - gp.global_position.x, pos.z - gp.global_position.z).length()
		if d <= best_d:
			best_d = d
			best = gp
	return best


func has_allied_smelter_nearby(team: int, pos: Vector3) -> bool:
	for sid in structures:
		var s: Structure = structures[sid]
		if s.struct_type == "smelter" and s.owner_team == team:
			if Vector2(s.global_position.x - pos.x, s.global_position.z - pos.z).length() <= GameConfig.SMELTER_INTERACT_RADIUS:
				return true
	return false


func validate_structure_placement(team: int, inv: Dictionary, unlocked: Array, struct_id: String, pos: Vector3) -> Dictionary:
	var stats := TechTree.get_structure_stats(struct_id)
	if stats.is_empty():
		return {"valid": false, "reason": "Unknown structure."}
	var req_tech := str(stats.get("tech", ""))
	if req_tech != "" and not unlocked.has(req_tech):
		return {"valid": false, "reason": "Tech locked (%s)." % req_tech}

	if get_terrain_height(pos.x, pos.z) < TerrainMath.get_water_level(pos.x, pos.z) + 0.35:
		return {"valid": false, "reason": "Cannot build inside river water!"}

	var linked_node_id := ""
	for nid in territory_nodes:
		var tn: TerritoryNode = territory_nodes[nid]
		if tn.is_point_in_build_perimeter(pos):
			if tn.owner_team != team:
				return {"valid": false, "reason": "Claim %s before building in its perimeter!" % tn.node_name}
			linked_node_id = nid
			break

	if linked_node_id == "" and struct_id == "smelter":
		if is_on_team_spawn_pad(team, pos.x, pos.z):
			return {"valid": false, "reason": "Move off the stone spawn pad to place Stone Smelter."}
		elif is_in_team_base_camp(team, pos.x, pos.z):
			linked_node_id = "base_red" if team == GameConfig.TEAM_RED else "base_blue"
		else:
			var enemy_team: int = GameConfig.TEAM_BLUE if team == GameConfig.TEAM_RED else GameConfig.TEAM_RED
			if is_in_team_base_camp(enemy_team, pos.x, pos.z):
				return {"valid": false, "reason": "Cannot build inside the enemy Base Camp!"}

	if linked_node_id == "":
		if struct_id == "smelter":
			return {"valid": false, "reason": "Place Stone Smelter at your Base Camp/Village or inside an allied node's 14m ring!"}
		return {"valid": false, "reason": "Must build inside an allied node's 14m perimeter (outside core)!"}

	var cost: Dictionary = stats.get("cost", {})
	if not TechTree.can_afford(inv, cost):
		return {"valid": false, "reason": "Insufficient resources to build %s." % stats["name"]}

	return {"valid": true, "linked_node_id": linked_node_id, "reason": ""}


func try_place_structure(team: int, inv: Dictionary, unlocked: Array, struct_id: String, pos: Vector3, yaw: float) -> Dictionary:
	var check := validate_structure_placement(team, inv, unlocked, struct_id, pos)
	if not check["valid"]:
		return {"ok": false, "reason": check["reason"]}
	var grounded_pos := Vector3(pos.x, get_terrain_height(pos.x, pos.z), pos.z)
	var stats := TechTree.get_structure_stats(struct_id)
	TechTree.deduct_cost(inv, stats["cost"])
	_struct_counter += 1
	var uid := "struct_%04d" % _struct_counter
	var bonus_hp: int = 50 if unlocked.has("masonry") else 0
	var s := _spawn_structure_local(uid, struct_id, team, grounded_pos, yaw, check["linked_node_id"], bonus_hp)
	return {"ok": true, "uid": uid, "structure": s, "bonus_hp": bonus_hp}


func _spawn_structure_local(uid: String, struct_id: String, team: int, pos: Vector3, yaw: float, node_id: String, bonus_hp: int = 0) -> Structure:
	var s: Structure = STRUCTURE_SCENE.instantiate()
	_structures_root.add_child(s)
	s.setup(uid, struct_id, team, pos, yaw, node_id, bonus_hp)
	structures[uid] = s
	return s


func try_smelt_bronze(team: int, inv: Dictionary, pos: Vector3) -> Dictionary:
	if not has_allied_smelter_nearby(team, pos):
		return {"ok": false, "reason": "Stand within 6m of an allied Stone Smelter."}
	var cost := {"copper": 2, "tin": 1}
	if not TechTree.can_afford(inv, cost):
		return {"ok": false, "reason": "Need 2 Copper + 1 Tin to smelt 2 Bronze."}
	TechTree.deduct_cost(inv, cost)
	inv["bronze"] = int(inv.get("bronze", 0)) + 2
	return {"ok": true, "reason": "Smelted +2 Bronze Ingots!"}


func server_handle_melee(attacker: Player, cam_pos: Vector3, cam_dir: Vector3, weapon_id: String) -> void:
	if not _build_complete:
		return
	var stats := TechTree.get_weapon_stats(weapon_id)
	var range_m: float = float(stats["range"])
	var dmg: int = int(stats["damage"])
	var harvest_mult: int = int(stats["harvest_mult"])
	var struct_dmg: int = maxi(4, int(round(dmg * float(stats.get("structure_mult", 1.0)))))

	var space := get_world_3d().direct_space_state
	var blade := TechTree.is_fiber_blade(weapon_id)
	var owned: bool = attacker.equipment.get("weapon", "") == weapon_id or attacker.bag_items.has(weapon_id)
	if weapon_id == "stone_sickle" and not owned:
		return
	var mask := 31
	if blade and owned and cam_pos.distance_to(attacker.global_position) <= 2.2:
		mask |= ResourceNode.FIBER_COLLISION_LAYER
	var query := PhysicsRayQueryParameters3D.create(cam_pos, cam_pos + cam_dir.normalized() * range_m, mask)
	query.exclude = [attacker.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return

	var col = hit["collider"]
	var hit_pos: Vector3 = hit.get("position", col.global_position)
	if col is GroundPickup:
		_collect_ground_pickup_for_player(attacker, col)
	elif col is ResourceNode:
		var check := TechTree.can_tool_harvest_node(weapon_id, col.resource_type)
		if check["ok"] and col.resource_type in GameConfig.MINERALS:
			# weapon_id arrives from the client RPC; verify pickaxe
			# ownership against server-side gear state before any
			# harvesting damage, multiplier, bonus yield or XP.
			if weapon_id == "bronze_pickaxe" and attacker.pick_tier_id != "bronze_pickaxe":
				var reason := "You don't own a Bronze Pickaxe!"
				if col.resource_type == "iron":
					reason = "Requires a Bronze Pickaxe to mine Iron"
				check = {"ok": false, "reason": reason}
			elif weapon_id == "stone_pickaxe" and attacker.pick_tier_id == "":
				check = {"ok": false, "reason": "Craft a Stone Pickaxe [C] to mine stone and ore!"}
		if not check["ok"]:
			attacker.notify_toast.rpc_id(attacker.peer_id, check["reason"])
			attacker.play_local_ui_sfx.rpc_id(attacker.peer_id, "ui_click")
			return
		var tool_tier := 2 if weapon_id in ["bronze_axe", "bronze_pickaxe"] else 1
		if weapon_id == "stone_sickle":
			tool_tier = 3
		var res: Dictionary = col.apply_harvest(20 * harvest_mult, tool_tier)
		var amt: int = int(res.get("amount", 0))
		if amt > 0:
			if col.resource_type in GameConfig.MINERALS and weapon_id == "bronze_pickaxe":
				amt += 1
			var r_type: String = str(res["resource"])
			attacker.inventory[r_type] = int(attacker.inventory.get(r_type, 0)) + amt
			var xp_key: String = "harvest_ore" if col.resource_type in GameConfig.MINERALS and col.resource_type != "stone" else ("harvest_stone" if col.resource_type == "stone" else "harvest_wood")
			var xp_gain: int = int(GameConfig.XP_REWARDS[xp_key])
			if bool(res.get("depleted", false)):
				xp_gain += int(GameConfig.XP_REWARDS["node_depleted_bonus"])
			attacker.notify_toast.rpc_id(attacker.peer_id, "+%d %s (+%d XP)" % [amt, GameConfig.RESOURCE_LABELS.get(r_type, r_type), xp_gain])
			attacker.grant_xp(xp_gain, "harvest")
			var sfx_map := {
				"wood": "chop_wood",
				"bush": "chop_wood",
				"reed": "chop_wood",
				"tall_grass": "chop_wood",
				"stone": "mine_ore",
				"copper": "mine_ore",
				"tin": "mine_ore",
				"iron": "mine_ore",
				"hide": "harvest_hide",
			}
			var harvest_sid: String = str(sfx_map.get(col.resource_type, "mine_ore"))
			var harvest_vol: float = 6.0 if col.resource_type == "stone" else 0.0
			_emit_world_sfx(harvest_sid, hit_pos, harvest_vol)
			if bool(res.get("depleted", false)):
				_emit_world_sfx("node_break", hit_pos, 1.0)
		if multiplayer.has_multiplayer_peer():
			sync_resource_node.rpc(col.node_uid, col.depleted, col.hp)
	elif col is Player:
		if col.team != attacker.team and not col.is_dead:
			apply_damage_to_player(col.peer_id, dmg, attacker.peer_id, weapon_id)
	elif col is Animal:
		if col.is_alive:
			apply_damage_to_animal(col.animal_uid, dmg, attacker.peer_id, weapon_id)
	elif col is Structure:
		if col.owner_team != attacker.team:
			apply_damage_to_structure(col.struct_uid, struct_dmg, attacker.peer_id, weapon_id)


func server_handle_fire_bow(shooter: Player, origin: Vector3, dir: Vector3) -> void:
	if not _build_complete:
		return
	if not shooter.has_bow or int(shooter.inventory.get("arrows", 0)) <= 0:
		return
	shooter.inventory["arrows"] = int(shooter.inventory["arrows"]) - 1
	shooter.push_player_state()
	var dmg: int = int(TechTree.get_weapon_stats("light_bow")["damage"])
	if multiplayer.has_multiplayer_peer():
		spawn_arrow_visual.rpc(origin, dir, shooter.peer_id, shooter.team, dmg)
	else:
		spawn_arrow_visual(origin, dir, shooter.peer_id, shooter.team, dmg)


@rpc("authority", "call_local", "reliable")
func spawn_arrow_visual(origin: Vector3, dir: Vector3, shooter_pid: int, shooter_team: int, dmg: int) -> void:
	if not _build_complete:
		return
	var arrow := ArrowProjectile.new()
	_projectiles_root.add_child(arrow)
	var is_auth := (not multiplayer.has_multiplayer_peer()) or multiplayer.is_server()
	arrow.setup(origin, dir, shooter_pid, shooter_team, dmg, is_auth)
	AudioManager.play_sfx_3d("bow_release", origin, -2.0)
	if is_auth:
		arrow.on_hit_player_cb = apply_damage_to_player
		arrow.on_hit_structure_cb = apply_damage_to_structure
		arrow.on_hit_animal_cb = apply_damage_to_animal


func _collect_ground_pickup_for_player(p: Player, gp: GroundPickup) -> void:
	var res := gp.try_collect()
	if not res["ok"]:
		return
	var r_type: String = str(res["resource"])
	var amt: int = int(res["amount"])
	var xp_gain: int = int(GameConfig.XP_REWARDS["pickup_ground"])
	p.inventory[r_type] = int(p.inventory.get(r_type, 0)) + amt
	p.notify_toast.rpc_id(p.peer_id, "+%d %s (+%d XP)" % [amt, GameConfig.RESOURCE_LABELS.get(r_type, r_type), xp_gain])
	p.grant_xp(xp_gain, "pickup")
	p.trigger_grab_anim_net()
	_emit_world_sfx("harvest_hide", gp.global_position, -2.0)
	if multiplayer.has_multiplayer_peer():
		sync_ground_pickup.rpc(gp.pickup_uid, true)


func server_handle_interact(p: Player) -> void:
	if not _build_complete:
		return
	var tn := get_nearest_territory_node(p.global_position, 4.4)
	if tn:
		var res := tn.try_claim(p.team, p.inventory)
		if not res["ok"]:
			p.notify_toast.rpc_id(p.peer_id, res["reason"])
			return
		var was_steal := int(res["prev_team"]) != GameConfig.TEAM_NONE
		var xp_gain: int = int(GameConfig.XP_REWARDS["steal_node" if was_steal else "claim_node"])
		p.grant_xp(xp_gain, "territory")
		if was_steal:
			_trigger_combat_for_peer(p.peer_id, 12.0)
			_trigger_combat_for_team_near(int(res["prev_team"]), tn.global_position, 35.0, 12.0)
		var msg := "%s %s %s! (+%d XP)" % [GameConfig.get_team_name(p.team), "STOLE" if was_steal else "claimed", tn.node_name, xp_gain]
		if multiplayer.has_multiplayer_peer():
			sync_territory_owner.rpc(tn.node_id, p.team, msg, was_steal)
		else:
			sync_territory_owner(tn.node_id, p.team, msg, was_steal)
		return

	var gp := get_nearest_ground_pickup(p.global_position, 3.6)
	if gp:
		_collect_ground_pickup_for_player(p, gp)
		return

	p.notify_toast.rpc_id(p.peer_id, "Move closer to a Ground Stick/Stone/Yarrow or Territory Obelisk.")


func server_handle_place_structure(p: Player, struct_id: String, pos: Vector3, yaw: float) -> void:
	if not _build_complete:
		return
	var res := try_place_structure(p.team, p.inventory, p.unlocked_techs, struct_id, pos, yaw)
	if not res["ok"]:
		p.notify_toast.rpc_id(p.peer_id, res["reason"])
		return
	var s: Structure = res["structure"]
	var bonus_hp: int = int(res.get("bonus_hp", 0))
	p.grant_xp(int(GameConfig.XP_REWARDS["build_structure"]), "build")
	if multiplayer.has_multiplayer_peer():
		sync_spawn_structure.rpc(s.struct_uid, struct_id, p.team, s.global_position, yaw, s.linked_node_id, bonus_hp)
	_emit_world_sfx("build_place", pos, 0.0)


func server_handle_smelt_bronze(p: Player) -> void:
	if not _build_complete:
		return
	var res := try_smelt_bronze(p.team, p.inventory, p.global_position)
	if res["ok"]:
		var xp_gain: int = int(GameConfig.XP_REWARDS["smelt_bronze"])
		p.notify_toast.rpc_id(p.peer_id, "%s (+%d XP)" % [res["reason"], xp_gain])
		p.grant_xp(xp_gain, "smelt")
		_emit_world_sfx("smelt_bronze", p.global_position, -1.0)
	else:
		p.notify_toast.rpc_id(p.peer_id, res["reason"])


static func impact_sfx(weapon_id: String, structure: bool, armored: bool = false) -> String:
	if (structure or armored) and weapon_id in ["bronze_axe", "bronze_pickaxe", "bronze_spear"]:
		return "metal_clang"
	if structure:
		return "hit_structure"
	return "punch" if weapon_id == "hands" else "hit_flesh"


func apply_damage_to_animal(animal_uid: String, damage: int, attacker_peer: int, weapon_id: String = "") -> Dictionary:
	if not animals.has(animal_uid):
		return {"killed": false, "hide_yield": 0}
	var an: Animal = animals[animal_uid]
	if not an.is_alive:
		return {"killed": false, "hide_yield": 0}
	var res: Dictionary = an.apply_damage(damage, attacker_peer)
	_emit_world_sfx(impact_sfx(weapon_id, false), an.global_position + Vector3(0, 0.7, 0), -1.0)
	if an.behavior == "aggressive" and attacker_peer > 0:
		_trigger_combat_for_peer(attacker_peer, 12.0)
	if bool(res.get("killed", false)):
		var yield_amt: int = int(res.get("hide_yield", 0))
		if yield_amt > 0 and players.has(attacker_peer):
			var att: Player = players[attacker_peer]
			var hunt_xp: int = int(GameConfig.XP_REWARDS.get("hunt_" + an.species, 25))
			att.inventory["hide"] = int(att.inventory.get("hide", 0)) + yield_amt
			if multiplayer.has_multiplayer_peer():
				att.notify_toast.rpc_id(attacker_peer, "+%d Hide (+%d XP — Hunted %s)" % [yield_amt, hunt_xp, str(res.get("name", "Animal"))])
			att.grant_xp(hunt_xp, "hunt")
		_emit_world_sfx("harvest_hide", an.global_position + Vector3(0, 0.6, 0), 0.0)
	if multiplayer.has_multiplayer_peer():
		sync_animal_state.rpc(animal_uid, an.is_alive, an.hp, an.global_position, an.rotation.y)
	return res


func apply_damage_to_player(target_peer: int, raw_damage: int, attacker_peer: int, weapon_id: String = "") -> void:
	if not players.has(target_peer):
		return
	var target: Player = players[target_peer]
	if target.is_dead:
		return
	var reduction: float = target.get_total_armor_reduction()
	var final_dmg := maxi(1, int(round(float(raw_damage) * (1.0 - reduction))))
	target.hp = maxi(0, target.hp - final_dmg)
	_emit_world_sfx(impact_sfx(weapon_id, false, reduction > 0.0), target.global_position + Vector3(0, 1.1, 0), 0.0)
	_trigger_combat_for_peer(target_peer, 12.0)
	if attacker_peer > 0:
		_trigger_combat_for_peer(attacker_peer, 12.0)
	if target.hp == 0:
		target.is_dead = true
		target.respawn_timer = GameConfig.RESPAWN_TIME_SEC
		if players.has(attacker_peer):
			var att: Player = players[attacker_peer]
			var kill_xp: int = int(GameConfig.XP_REWARDS["kill_player"])
			att.grant_xp(kill_xp, "kill")
			var feed := "%s eliminated %s (+%d XP)" % [att.player_name, target.player_name, kill_xp]
			if multiplayer.has_multiplayer_peer():
				push_event_feed.rpc(feed)
			else:
				push_event_feed(feed)
	target.push_player_state()


func apply_damage_to_structure(struct_uid: String, damage: int, attacker_peer: int = 0, weapon_id: String = "") -> bool:
	if not structures.has(struct_uid):
		return false
	var s: Structure = structures[struct_uid]
	var s_pos := s.global_position + Vector3(0, 1.2, 0)
	var def_team := s.owner_team
	var destroyed := s.apply_damage(damage)
	var impact := impact_sfx(weapon_id, true)
	if not destroyed or impact == "metal_clang":
		_emit_world_sfx(impact, s_pos, -1.0)
	if destroyed:
		structures.erase(struct_uid)
		s.queue_free()
		_emit_world_sfx("structure_destroy", s_pos, 1.0)
	if attacker_peer > 0:
		_trigger_combat_for_peer(attacker_peer, 12.0)
	_trigger_combat_for_team_near(def_team, s_pos, 28.0, 12.0)
	if multiplayer.has_multiplayer_peer():
		sync_structure_hp.rpc(struct_uid, s.hp if not destroyed else 0, destroyed)
	return destroyed


func _trigger_combat_for_peer(pid: int, duration_sec: float = 12.0) -> void:
	if pid <= 0 or not players.has(pid):
		return
	if multiplayer.has_multiplayer_peer():
		notify_combat_music.rpc_id(pid, duration_sec)
	elif pid == 1:
		notify_combat_music(duration_sec)


func _trigger_combat_for_team_near(team_id: int, origin: Vector3, radius: float, duration_sec: float = 12.0) -> void:
	for pid in players:
		var p: Player = players[pid]
		if p.team == team_id and not p.is_dead and p.global_position.distance_to(origin) <= radius:
			_trigger_combat_for_peer(int(pid), duration_sec)


@rpc("authority", "call_local", "reliable")
func notify_combat_music(duration_sec: float = 12.0) -> void:
	AudioManager.trigger_combat_music(duration_sec)


func _respawn_player(p: Player) -> void:
	p.is_dead = false
	p.hp = p.max_hp
	p.stamina = 100.0
	var spawn := GameConfig.get_spawn_position(p.team, p.peer_id)
	spawn.y = get_terrain_height(spawn.x, spawn.z) + 0.35
	p.global_position = spawn
	if multiplayer.has_multiplayer_peer():
		p.apply_respawn_teleport.rpc_id(p.peer_id, spawn)
	p.push_player_state()


func _broadcast_match_state() -> void:
	var node_owners := {}
	for nid in territory_nodes:
		node_owners[nid] = territory_nodes[nid].owner_team
	if multiplayer.has_multiplayer_peer():
		sync_match_hud.rpc(scores, time_remaining, node_owners)


# ==============================================================================
# STATE SYNC RPCS TO CLIENTS
# ==============================================================================

@rpc("authority", "call_local", "reliable")
func sync_resource_node(uid: String, is_depleted: bool, new_hp: int) -> void:
	if resource_nodes.has(uid):
		resource_nodes[uid].set_depleted_state(is_depleted, new_hp)


@rpc("authority", "call_local", "reliable")
func sync_ground_pickup(uid: String, is_collected: bool) -> void:
	if ground_pickups.has(uid):
		ground_pickups[uid].set_collected_state(is_collected)


@rpc("authority", "call_local", "reliable")
func sync_animal_state(uid: String, alive: bool, new_hp: int, pos: Vector3, yaw: float) -> void:
	if animals.has(uid):
		animals[uid].set_synced_state(alive, new_hp, pos, yaw)


@rpc("authority", "call_remote", "unreliable")
func sync_animals_snapshot(snapshot: Dictionary) -> void:
	for uid in snapshot:
		if animals.has(uid):
			var entry: Array = snapshot[uid]
			animals[uid].set_synced_transform(entry[0], float(entry[1]))


func _emit_world_sfx(sfx_id: String, pos: Vector3, vol_db: float = 0.0) -> void:
	if multiplayer.has_multiplayer_peer():
		play_world_sfx.rpc(sfx_id, pos, vol_db)
	else:
		play_world_sfx(sfx_id, pos, vol_db)


@rpc("authority", "call_local", "unreliable")
func play_world_sfx(sfx_id: String, pos: Vector3, vol_db: float = 0.0) -> void:
	AudioManager.play_sfx_3d(sfx_id, pos, vol_db)


@rpc("authority", "call_local", "reliable")
func sync_territory_owner(node_id: String, new_team: int, feed_msg: String, was_steal: bool = false) -> void:
	if territory_nodes.has(node_id):
		territory_nodes[node_id].set_owner_team(new_team)
	AudioManager.play_sfx_2d("node_steal" if was_steal else "node_claim", -1.0, 0.02)
	if hud:
		hud.add_event(feed_msg)
		hud.refresh_match_bar(scores, time_remaining, territory_nodes)


@rpc("authority", "call_remote", "reliable")
func sync_spawn_structure(uid: String, struct_id: String, team: int, pos: Vector3, yaw: float, node_id: String, bonus_hp: int = 0) -> void:
	if not structures.has(uid):
		_spawn_structure_local(uid, struct_id, team, pos, yaw, node_id, bonus_hp)


@rpc("authority", "call_remote", "reliable")
func sync_structure_hp(uid: String, new_hp: int, destroyed: bool) -> void:
	if not structures.has(uid):
		return
	var s: Structure = structures[uid]
	if destroyed:
		structures.erase(uid)
		s.queue_free()
	else:
		s.set_hp_value(new_hp)


@rpc("authority", "call_local", "unreliable")
func sync_match_hud(new_scores: Dictionary, new_time: float, node_owners: Dictionary) -> void:
	scores = new_scores.duplicate(true)
	time_remaining = new_time
	if not _time_of_day_override:
		var synced_h: float = compute_time_of_day_hours(time_remaining, match_duration_sec)
		var diff: float = absf(synced_h - time_of_day_hours)
		diff = minf(diff, 24.0 - diff)
		if diff > 0.02:
			time_of_day_hours = synced_h
			_apply_time_of_day(false)
	for nid in node_owners:
		if territory_nodes.has(nid):
			var t := int(node_owners[nid])
			if territory_nodes[nid].owner_team != t:
				territory_nodes[nid].set_owner_team(t)
	if hud:
		hud.refresh_match_bar(scores, time_remaining, territory_nodes)


@rpc("authority", "call_local", "reliable")
func push_event_feed(msg: String) -> void:
	if hud:
		hud.add_event(msg)


@rpc("authority", "call_local", "reliable")
func sync_match_over(win_team: int, final_scores: Dictionary) -> void:
	match_over = true
	winner_team = win_team
	scores = final_scores.duplicate(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.play_music("victory_theme")
	if hud:
		hud.show_match_over(winner_team, scores)
