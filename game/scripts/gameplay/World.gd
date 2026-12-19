extends Node3D
class_name World

const RESOURCE_SCENE := preload("res://scenes/resource_node.tscn")
const PICKUP_SCENE := preload("res://scenes/ground_pickup.tscn")
const ANIMAL_SCENE := preload("res://scenes/animal.tscn")
const TERRITORY_SCENE := preload("res://scenes/territory_node.tscn")
const STRUCTURE_SCENE := preload("res://scenes/structure.tscn")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const HUD_SCENE := preload("res://scenes/hud.tscn")
const WIND_SHADER := preload("res://assets/shaders/wind_foliage.gdshader")

var territory_nodes: Dictionary = {} # node_id -> TerritoryNode
var resource_nodes: Dictionary = {} # node_uid -> ResourceNode
var ground_pickups: Dictionary = {} # pickup_uid -> GroundPickup
var animals: Dictionary = {} # animal_uid -> Animal
var structures: Dictionary = {} # struct_uid -> Structure
var players: Dictionary = {} # peer_id -> Player

var scores := {GameConfig.TEAM_RED: 0, GameConfig.TEAM_BLUE: 0}
var point_cap: int = GameConfig.DEFAULT_POINT_CAP
var time_remaining: float = GameConfig.DEFAULT_MATCH_DURATION_SEC
var match_over: bool = false
var winner_team: int = GameConfig.TEAM_NONE

var _score_accum: float = 0.0
var _tp_grant_accum: float = 0.0
var _animal_sync_accum: float = 0.0
var _struct_counter: int = 0
var _nodes_root: Node3D
var _resources_root: Node3D
var _pickups_root: Node3D
var _animals_root: Node3D
var _structures_root: Node3D
var _players_root: Node3D
var _projectiles_root: Node3D

var hud: Control = null
var local_player: Player = null


func _ready() -> void:
	point_cap = int(NetworkManager.match_settings.get("point_cap", GameConfig.DEFAULT_POINT_CAP))
	time_remaining = float(NetworkManager.match_settings.get("match_duration_sec", GameConfig.DEFAULT_MATCH_DURATION_SEC))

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

	_build_environment_and_terrain()
	_spawn_territory_nodes()
	_spawn_ground_pickups()
	_spawn_resource_nodes()
	_spawn_animals()
	_spawn_ground_clutter()
	_spawn_players()

	if not NetworkManager.autotest_mp:
		hud = HUD_SCENE.instantiate()
		add_child(hud)
		hud.bind_world(self)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		AudioManager.play_music("explore_theme")


func is_ui_blocking_input() -> bool:
	if match_over:
		return true
	if hud and hud.is_modal_open():
		return true
	return false


func _build_environment_and_terrain() -> void:
	# Golden afternoon procedural sky + ACES filmic tonemapping + subtle fog & glow
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.40, 0.76)
	sky_mat.sky_horizon_color = Color(0.62, 0.76, 0.88)
	sky_mat.ground_bottom_color = Color(0.16, 0.22, 0.14)
	sky_mat.ground_horizon_color = Color(0.36, 0.44, 0.34)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.58, 0.70, 0.82)
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_strength = 0.75
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.65
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.15
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.90, 0.74)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 135.0
	add_child(sun)

	# Ground collider + PBR grass textured floor
	var ground_body := StaticBody3D.new()
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	add_child(ground_body)

	var ground_col := CollisionShape3D.new()
	var box_col := BoxShape3D.new()
	box_col.size = Vector3(176.0, 1.0, 176.0)
	ground_col.shape = box_col
	ground_col.position = Vector3(0, -0.5, 0)
	ground_body.add_child(ground_col)

	var ground_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(176.0, 176.0)
	ground_mesh.mesh = plane
	var g_mat := StandardMaterial3D.new()
	var grass_tex := load("res://assets/textures/grass.png") as Texture2D
	var grass_nrm := load("res://assets/textures/grass_normal.png") as Texture2D
	if grass_tex:
		g_mat.albedo_texture = grass_tex
		g_mat.uv1_scale = Vector3(32.0, 32.0, 1.0)
	else:
		g_mat.albedo_color = Color(0.28, 0.42, 0.20)
	if grass_nrm:
		g_mat.normal_enabled = true
		g_mat.normal_texture = grass_nrm
		g_mat.normal_scale = 0.85
	g_mat.roughness = 0.92
	ground_mesh.material_override = g_mat
	ground_body.add_child(ground_mesh)

	# Distant outer valley floor beyond the arena cliff rim
	var outer_floor := MeshInstance3D.new()
	var outer_plane := PlaneMesh.new()
	outer_plane.size = Vector2(520.0, 520.0)
	outer_floor.mesh = outer_plane
	outer_floor.position = Vector3(0.0, -0.25, 0.0)
	var outer_mat := StandardMaterial3D.new()
	if grass_tex:
		outer_mat.albedo_texture = grass_tex
		outer_mat.uv1_scale = Vector3(88.0, 88.0, 1.0)
	outer_mat.albedo_color = Color(0.76, 0.80, 0.72)
	outer_mat.roughness = 0.95
	outer_floor.material_override = outer_mat
	add_child(outer_floor)

	# Packed dirt frontier trails linking camps and territory nodes
	var path_mat := StandardMaterial3D.new()
	var dirt_tex := load("res://assets/textures/dirt_path.png") as Texture2D
	var dirt_nrm := load("res://assets/textures/dirt_path_normal.png") as Texture2D
	if dirt_tex:
		path_mat.albedo_texture = dirt_tex
		path_mat.uv1_triplanar = true
		path_mat.uv1_world_triplanar = true
		path_mat.uv1_scale = Vector3(0.28, 0.28, 0.28)
	else:
		path_mat.albedo_color = Color(0.45, 0.34, 0.24)
	if dirt_nrm:
		path_mat.normal_enabled = true
		path_mat.normal_texture = dirt_nrm
		path_mat.normal_scale = 0.75
	path_mat.roughness = 0.95

	var trail_specs := [
		[Vector3(0.0, 0.02, 0.0), Vector2(132.0, 4.2)],
		[Vector3(0.0, 0.025, 0.0), Vector2(4.2, 88.0)],
	]
	for spec in trail_specs:
		var t_mesh := MeshInstance3D.new()
		var t_plane := PlaneMesh.new()
		t_plane.size = spec[1]
		t_mesh.mesh = t_plane
		t_mesh.position = spec[0]
		t_mesh.material_override = path_mat
		add_child(t_mesh)

	# Invisible arena perimeter collision walls + natural cliff boulder outcrops
	var border_specs := [
		[Vector3(0, 3.0, -GameConfig.ARENA_HALF_EXTENT), Vector3(160.0, 6.0, 3.0)],
		[Vector3(0, 3.0, GameConfig.ARENA_HALF_EXTENT), Vector3(160.0, 6.0, 3.0)],
		[Vector3(-GameConfig.ARENA_HALF_EXTENT, 3.0, 0), Vector3(3.0, 6.0, 160.0)],
		[Vector3(GameConfig.ARENA_HALF_EXTENT, 3.0, 0), Vector3(3.0, 6.0, 160.0)],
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

	var cliff_scene := load("res://assets/models/stone_node.glb") as PackedScene
	if cliff_scene:
		var cliff_rng := RandomNumberGenerator.new()
		cliff_rng.seed = 4090
		var edge := GameConfig.ARENA_HALF_EXTENT + 0.6
		for side in range(4):
			var pos_along: float = -edge
			while pos_along <= edge:
				var pos := Vector3.ZERO
				if side == 0:
					pos = Vector3(pos_along, -0.3, -edge)
				elif side == 1:
					pos = Vector3(pos_along, -0.3, edge)
				elif side == 2:
					pos = Vector3(-edge, -0.3, pos_along)
				else:
					pos = Vector3(edge, -0.3, pos_along)
				var cliff := cliff_scene.instantiate()
				cliff.position = pos
				cliff.rotation.y = cliff_rng.randf_range(0.0, TAU)
				var sx := cliff_rng.randf_range(2.6, 3.8)
				var sy := cliff_rng.randf_range(2.4, 4.2)
				cliff.scale = Vector3(sx, sy, sx)
				add_child(cliff)
				pos_along += cliff_rng.randf_range(4.2, 5.8)

		# Deep mixed-species backdrop forest beyond the arena cliffs (~144 Cosmo LOD2 trees batched into 4 MultiMeshes)
		var bg_variant_paths: Array[Array] = [
			["pine", "res://assets/models/cosmo_trees/pine_0.scn"],
			["oak", "res://assets/models/cosmo_trees/oak_0.scn"],
			["birch", "res://assets/models/cosmo_trees/birch_0.scn"],
			["autumn", "res://assets/models/cosmo_trees/autumn_0.scn"],
		]
		var bg_transforms: Dictionary = {"pine": [], "oak": [], "birch": [], "autumn": []}
		var bg_rng := RandomNumberGenerator.new()
		bg_rng.seed = 77331
		for side in range(4):
			for _i in range(36):
				var along: float = bg_rng.randf_range(-edge - 24.0, edge + 24.0)
				var depth: float = bg_rng.randf_range(3.8, 25.0)
				var t_pos := Vector3.ZERO
				if side == 0:
					t_pos = Vector3(along, 0.0, -edge - depth)
				elif side == 1:
					t_pos = Vector3(along, 0.0, edge + depth)
				elif side == 2:
					t_pos = Vector3(-edge - depth, 0.0, along)
				else:
					t_pos = Vector3(edge + depth, 0.0, along)
				var pick_idx: int = bg_rng.randi_range(0, bg_variant_paths.size() - 1)
				var v_key: String = str(bg_variant_paths[pick_idx][0])
				var ts: float = bg_rng.randf_range(0.95, 1.55)
				var basis := Basis(Vector3.UP, bg_rng.randf_range(0.0, TAU)).scaled(Vector3(ts, ts, ts))
				bg_transforms[v_key].append(Transform3D(basis, t_pos))

		for entry in bg_variant_paths:
			var v_key: String = str(entry[0])
			var t_mesh := _extract_lod_mesh(str(entry[1]), "_LOD2")
			var t_list: Array = bg_transforms[v_key]
			if t_mesh == null or t_list.is_empty():
				continue
			var bg_mm := MultiMesh.new()
			bg_mm.transform_format = MultiMesh.TRANSFORM_3D
			bg_mm.instance_count = t_list.size()
			bg_mm.mesh = t_mesh
			for i in range(t_list.size()):
				bg_mm.set_instance_transform(i, t_list[i])
			var bg_mmi := MultiMeshInstance3D.new()
			bg_mmi.name = "BackdropTrees_" + v_key
			bg_mmi.multimesh = bg_mm
			bg_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(bg_mmi)

	# Team Base Camp stone-brick platforms + warm camp braziers
	var camp_mat := StandardMaterial3D.new()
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
		var camp_x := -66.0 if t == GameConfig.TEAM_RED else 66.0
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 6.2
		cyl.bottom_radius = 6.8
		cyl.height = 0.22
		pad.mesh = cyl
		pad.position = Vector3(camp_x, 0.11, 0.0)
		pad.material_override = camp_mat
		add_child(pad)

		var trim := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 5.95
		ring.outer_radius = 6.25
		ring.rings = 32
		ring.ring_segments = 6
		trim.mesh = ring
		trim.position = Vector3(camp_x, 0.22, 0.0)
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = GameConfig.get_team_color(t)
		trim_mat.emission_enabled = true
		trim_mat.emission = GameConfig.get_team_color(t)
		trim_mat.emission_energy_multiplier = 0.9
		trim.material_override = trim_mat
		add_child(trim)

		for bz in [-5.2, 5.2]:
			var bx := camp_x + (3.2 if t == GameConfig.TEAM_RED else -3.2)
			var brazier := MeshInstance3D.new()
			var b_cyl := CylinderMesh.new()
			b_cyl.top_radius = 0.48
			b_cyl.bottom_radius = 0.36
			b_cyl.height = 0.95
			brazier.mesh = b_cyl
			brazier.position = Vector3(bx, 0.48, bz)
			brazier.material_override = camp_mat
			add_child(brazier)

			var ember := MeshInstance3D.new()
			var e_sph := SphereMesh.new()
			e_sph.radius = 0.28
			ember.mesh = e_sph
			ember.position = Vector3(bx, 1.02, bz)
			var e_mat := StandardMaterial3D.new()
			e_mat.albedo_color = Color(1.0, 0.45, 0.10)
			e_mat.emission_enabled = true
			e_mat.emission = Color(1.0, 0.42, 0.08)
			e_mat.emission_energy_multiplier = 2.4
			ember.material_override = e_mat
			add_child(ember)

			var light := OmniLight3D.new()
			light.position = Vector3(bx, 1.55, bz)
			light.light_color = Color(1.0, 0.65, 0.32)
			light.light_energy = 1.6
			light.omni_range = 11.0
			add_child(light)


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


func _is_clutter_excluded(pos: Vector3, allow_on_path: bool) -> bool:
	if absf(pos.x) > GameConfig.ARENA_HALF_EXTENT - 4.0 or absf(pos.z) > GameConfig.ARENA_HALF_EXTENT - 4.0:
		return true
	# Exclude team spawn camps
	if Vector2(pos.x + 66.0, pos.z).length() < 8.5 or Vector2(pos.x - 66.0, pos.z).length() < 8.5:
		return true
	# Exclude territory node inner pedestals
	for def in GameConfig.NODE_DEFINITIONS:
		var np: Vector3 = def["pos"]
		if Vector2(pos.x - np.x, pos.z - np.z).length() < 4.5:
			return true
	# Exclude dirt trails for grass & bushes (pebbles allowed sparsely near trail edges)
	if not allow_on_path:
		if absf(pos.z) < 2.8 and absf(pos.x) < 67.0:
			return true
		if absf(pos.x) < 2.8 and absf(pos.z) < 45.0:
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
	sm.set_shader_parameter("roughness_val", 0.86)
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
		dup_mesh.surface_set_material(s_idx, sm)
	return dup_mesh


func _spawn_ground_clutter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217

	# 1. Dense moving-gust grass meadow partitioned into 4x4 spatial chunks for fast culling
	var grass_mesh := _extract_first_mesh("res://assets/models/clutter_grass_tuft.glb")
	if grass_mesh != null:
		var grass_root := Node3D.new()
		grass_root.name = "GrassClutter"
		add_child(grass_root)

		var grid_n: int = 4
		var chunk_count: int = grid_n * grid_n
		var chunk_transforms: Array = []
		var chunk_tints: Array = []
		for _c in range(chunk_count):
			var t_arr: Array[Transform3D] = []
			var c_arr: Array[Color] = []
			chunk_transforms.append(t_arr)
			chunk_tints.append(c_arr)

		var target_grass: int = 30000
		var half_ext: float = GameConfig.ARENA_HALF_EXTENT
		var span: float = half_ext * 2.0
		var placed: int = 0
		var attempts: int = 0
		var max_attempts: int = target_grass * 4
		while placed < target_grass and attempts < max_attempts:
			attempts += 1
			var px: float = rng.randf_range(-half_ext + 4.0, half_ext - 4.0)
			var pz: float = rng.randf_range(-half_ext + 4.0, half_ext - 4.0)
			var pos := Vector3(px, 0.0, pz)
			if _is_clutter_excluded(pos, false):
				continue
			var sc: float = rng.randf_range(0.85, 1.42)
			var yaw: float = rng.randf_range(0.0, TAU)
			var scale_vec := Vector3(sc * 1.48, sc * 0.92, sc * 1.48)
			var basis := Basis(Vector3.UP, yaw).scaled(scale_vec)
			var tone: float = rng.randf_range(0.82, 1.16)
			var warm: float = rng.randf_range(-0.05, 0.07)
			var tint := Color(clampf(tone + warm, 0.72, 1.24), clampf(tone + 0.02, 0.76, 1.24), clampf(tone - warm * 0.5, 0.68, 1.16))

			var gx: int = clampi(int(((px + half_ext) / span) * float(grid_n)), 0, grid_n - 1)
			var gz: int = clampi(int(((pz + half_ext) / span) * float(grid_n)), 0, grid_n - 1)
			var idx: int = gz * grid_n + gx
			var t_bucket: Array[Transform3D] = chunk_transforms[idx]
			var c_bucket: Array[Color] = chunk_tints[idx]
			t_bucket.append(Transform3D(basis, pos))
			c_bucket.append(tint)
			placed += 1

		var grass_mat := _make_wind_material(
			Color(0.11, 0.27, 0.08),
			Color(0.38, 0.60, 0.18),
			0.50,
			0.26,
			1.35,
			true,
			0.075,
			0.055,
			0.42
		)
		for gz in range(grid_n):
			for gx in range(grid_n):
				var idx: int = gz * grid_n + gx
				var t_list: Array[Transform3D] = chunk_transforms[idx]
				var c_list: Array[Color] = chunk_tints[idx]
				if t_list.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.instance_count = t_list.size()
				mm.mesh = grass_mesh
				for i in range(t_list.size()):
					mm.set_instance_transform(i, t_list[i])
					mm.set_instance_color(i, c_list[i])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "GrassChunk_%d_%d" % [gx, gz]
				mmi.multimesh = mm
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.extra_cull_margin = 2.5
				mmi.visibility_range_end = 56.0
				mmi.visibility_range_end_margin = 14.0
				mmi.material_override = grass_mat
				grass_root.add_child(mmi)

	# 2. Secondary woodland/meadow wind clutter layers
	var clutter_specs := [
		["FernClutter", "res://assets/models/clutter_fern.glb", 1600, 0.78, 1.32, false, 58.0, 0.11, 1.35, true, 0.22],
		["WildflowerClutter", "res://assets/models/clutter_wildflower.glb", 1400, 0.85, 1.28, false, 50.0, 0.18, 1.35, false, 0.20],
		["BushClutter", "res://assets/models/clutter_bush.glb", 160, 0.36, 0.52, false, 80.0, 0.05, 1.35, false, 0.08],
	]

	for spec in clutter_specs:
		var node_name: String = str(spec[0])
		var model_path: String = str(spec[1])
		var target_count: int = int(spec[2])
		var min_sc: float = float(spec[3])
		var max_sc: float = float(spec[4])
		var allow_path: bool = bool(spec[5])
		var vis_end: float = float(spec[6])
		var w_strength: float = float(spec[7])
		var w_speed: float = float(spec[8])
		var use_inst_tint: bool = bool(spec[9])
		var gust_col_val: float = float(spec[10])

		var mesh := _extract_first_mesh(model_path)
		if mesh == null:
			continue

		var transforms: Array[Transform3D] = []
		var tints: Array[Color] = []
		var attempts: int = 0
		var max_attempts: int = target_count * 4
		while transforms.size() < target_count and attempts < max_attempts:
			attempts += 1
			var px := rng.randf_range(-GameConfig.ARENA_HALF_EXTENT + 4.0, GameConfig.ARENA_HALF_EXTENT - 4.0)
			var pz := rng.randf_range(-GameConfig.ARENA_HALF_EXTENT + 4.0, GameConfig.ARENA_HALF_EXTENT - 4.0)
			var pos := Vector3(px, 0.0, pz)
			if _is_clutter_excluded(pos, allow_path):
				continue
			if node_name == "BushClutter":
				var near_res := false
				for uid in resource_nodes:
					var rn: ResourceNode = resource_nodes[uid]
					if Vector2(pos.x - rn.global_position.x, pos.z - rn.global_position.z).length() < 3.0:
						near_res = true
						break
				if near_res:
					continue
			elif node_name == "FernClutter":
				# Bias ferns toward lush woodland groves and outer arena floor
				var center_dist: float = Vector2(pos.x, pos.z).length()
				if center_dist < 22.0 and rng.randf() < 0.72:
					continue

			var sc := rng.randf_range(min_sc, max_sc)
			var yaw := rng.randf_range(0.0, TAU)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
			transforms.append(Transform3D(basis, pos))
			if use_inst_tint:
				var tone: float = rng.randf_range(0.78, 1.18)
				var warm: float = rng.randf_range(-0.06, 0.08)
				tints.append(Color(clampf(tone + warm, 0.65, 1.25), clampf(tone + 0.02, 0.70, 1.25), clampf(tone - warm * 0.5, 0.62, 1.18)))

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		if use_inst_tint:
			mm.use_colors = true
		mm.instance_count = transforms.size()
		if node_name == "FernClutter":
			mm.mesh = mesh
		else:
			var h_m: float = 0.50 if node_name == "WildflowerClutter" else 0.90
			mm.mesh = _apply_per_surface_wind(mesh, h_m, w_strength, w_speed, gust_col_val)

		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
			if use_inst_tint:
				mm.set_instance_color(i, tints[i])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = node_name
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if node_name == "BushClutter" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 2.5
		mmi.visibility_range_end = vis_end
		mmi.visibility_range_end_margin = 10.0
		if node_name == "FernClutter":
			mmi.material_override = _make_wind_material(Color(0.14, 0.34, 0.11), Color(0.36, 0.62, 0.20), 0.42, w_strength, w_speed, true, 0.075, 0.045, gust_col_val)
		add_child(mmi)


func _spawn_territory_nodes() -> void:
	for def in GameConfig.NODE_DEFINITIONS:
		var node: TerritoryNode = TERRITORY_SCENE.instantiate()
		_nodes_root.add_child(node)
		node.setup(def)
		territory_nodes[node.node_id] = node


func _is_tree_spot_clear(pos: Vector3, placed_positions: Array[Vector3]) -> bool:
	# Exclude team spawn camps
	if Vector2(pos.x + 66.0, pos.z).length() < 11.5 or Vector2(pos.x - 66.0, pos.z).length() < 11.5:
		return false
	# Keep all 5 territory node 14m buildable perimeters clear (+ 2.5m margin)
	var min_node_dist: float = GameConfig.NODE_PERIMETER_RADIUS + 2.5
	for def in GameConfig.NODE_DEFINITIONS:
		var np: Vector3 = def["pos"]
		if Vector2(pos.x - np.x, pos.z - np.z).length() < min_node_dist:
			return false
	# Keep main dirt roads wide open for combat and readability
	if absf(pos.z) < 4.5 and absf(pos.x) < 68.0:
		return false
	if absf(pos.x) < 4.5 and absf(pos.z) < 48.0:
		return false
	# Avoid overlapping starter/lane ground pickups
	for uid in ground_pickups:
		var gp: GroundPickup = ground_pickups[uid]
		if Vector2(pos.x - gp.global_position.x, pos.z - gp.global_position.z).length() < 3.4:
			return false
	# Minimum spacing against existing resource nodes and already-placed trees (plus mirrored counterpart)
	var mirror := Vector3(-pos.x, 0.0, -pos.z)
	if Vector2(pos.x - mirror.x, pos.z - mirror.z).length() < 4.6:
		return false
	for p in placed_positions:
		if Vector2(pos.x - p.x, pos.z - p.z).length() < 4.6:
			return false
		if Vector2(mirror.x - p.x, mirror.z - p.z).length() < 4.6:
			return false
	return true


func _pick_tree_variant(rng: RandomNumberGenerator) -> String:
	var roll: float = rng.randf()
	if roll < 0.32:
		return "pine"
	elif roll < 0.62:
		return "oak"
	elif roll < 0.82:
		return "birch"
	return "autumn"


func _spawn_resource_nodes() -> void:
	# Symmetric resource distribution across West & East halves (static Hide caches replaced by wildlife!)
	var half_defs: Array[Array] = [
		# Stone Boulders
		["stone", Vector3(-54.0, 0.0, -8.0)],
		["stone", Vector3(-54.0, 0.0, 8.0)],
		["stone", Vector3(-24.0, 0.0, 36.0)],
		["stone", Vector3(-24.0, 0.0, -36.0)],
		["stone", Vector3(-14.0, 0.0, -14.0)],
		["stone", Vector3(-14.0, 0.0, 14.0)],
		# Age 2 Copper & Tin Veins (richer closer to center/contested lanes)
		["copper", Vector3(-30.0, 0.0, -12.0)],
		["copper", Vector3(-30.0, 0.0, 12.0)],
		["copper", Vector3(-10.0, 0.0, -26.0)],
		["tin", Vector3(-30.0, 0.0, -48.0)],
		["tin", Vector3(-30.0, 0.0, 48.0)],
		["tin", Vector3(-10.0, 0.0, 26.0)],
		# Harvestable Woodland Bushes (Axe -> Wood)
		["bush", Vector3(-56.0, 0.0, -13.0)],
		["bush", Vector3(-56.0, 0.0, 13.0)],
		["bush", Vector3(-38.0, 0.0, -22.0)],
		["bush", Vector3(-38.0, 0.0, 22.0)],
		["bush", Vector3(-22.0, 0.0, -46.0)],
		["bush", Vector3(-22.0, 0.0, 46.0)],
		["bush", Vector3(-12.0, 0.0, -34.0)],
		["bush", Vector3(-12.0, 0.0, 34.0)],
	]

	var placed_positions: Array[Vector3] = []
	var idx: int = 0
	for item in half_defs:
		var r_type: String = item[0]
		var pos_w: Vector3 = item[1]
		var pos_e := Vector3(-pos_w.x, pos_w.y, -pos_w.z)
		for pos in [pos_w, pos_e]:
			idx += 1
			var uid := "res_%03d" % idx
			var rn: ResourceNode = RESOURCE_SCENE.instantiate()
			_resources_root.add_child(rn)
			rn.setup(uid, r_type, pos, float(idx) * 0.7)
			resource_nodes[uid] = rn
			placed_positions.append(pos)

	# Dense symmetric multi-species forest (48 mirrored pairs = 96 harvestable trees)
	var tree_rng := RandomNumberGenerator.new()
	tree_rng.seed = 90421
	var tree_pairs_target: int = 48
	var tree_pairs_placed: int = 0
	var attempts: int = 0
	while tree_pairs_placed < tree_pairs_target and attempts < 2400:
		attempts += 1
		var tx: float = tree_rng.randf_range(-73.0, -3.5)
		var tz: float = tree_rng.randf_range(-72.0, 72.0)
		var pos_w := Vector3(tx, 0.0, tz)
		if not _is_tree_spot_clear(pos_w, placed_positions):
			continue
		var variant: String = _pick_tree_variant(tree_rng)
		var v_scale: float = tree_rng.randf_range(0.92, 1.24)
		var yaw_w: float = tree_rng.randf_range(0.0, TAU)
		var pos_e := Vector3(-pos_w.x, 0.0, -pos_w.z)
		for entry in [[pos_w, yaw_w], [pos_e, yaw_w + PI]]:
			idx += 1
			var uid := "res_%03d" % idx
			var rn: ResourceNode = RESOURCE_SCENE.instantiate()
			_resources_root.add_child(rn)
			rn.setup(uid, "wood", entry[0], float(entry[1]), variant, v_scale)
			resource_nodes[uid] = rn
			placed_positions.append(entry[0])
		tree_pairs_placed += 1


func _spawn_animals() -> void:
	# 9 mirrored West/East pairs = 18 roaming animals (8 Rabbits, 6 Deer, 4 Bears)
	var half_animals: Array[Array] = [
		["rabbit", Vector3(-48.0, 0.0, -24.0)],
		["rabbit", Vector3(-48.0, 0.0, 24.0)],
		["rabbit", Vector3(-20.0, 0.0, -26.0)],
		["rabbit", Vector3(-20.0, 0.0, 26.0)],
		["deer", Vector3(-38.0, 0.0, -34.0)],
		["deer", Vector3(-38.0, 0.0, 34.0)],
		["deer", Vector3(-16.0, 0.0, -56.0)],
		["bear", Vector3(-54.0, 0.0, -48.0)],
		["bear", Vector3(-54.0, 0.0, 48.0)],
	]
	var idx: int = 0
	for item in half_animals:
		var sp: String = item[0]
		var pos_w: Vector3 = item[1]
		var pos_e := Vector3(-pos_w.x, pos_w.y, -pos_w.z)
		for pos in [pos_w, pos_e]:
			idx += 1
			var uid := "ani_%03d" % idx
			var an: Animal = ANIMAL_SCENE.instantiate()
			_animals_root.add_child(an)
			an.setup(uid, sp, pos, float(idx) * 1.1, self)
			animals[uid] = an


func _spawn_ground_pickups() -> void:
	# Symmetric fallen sticks & loose stones on the ground (gatherable bare-handed for starter tools)
	var half_pickups: Array[Array] = [
		# Right outside Spawn Camp (-66, 0) so players can craft Stone Axe & Pickaxe right away
		["stick", Vector3(-58.0, 0.0, -6.5)],
		["stick", Vector3(-57.0, 0.0, 5.5)],
		["stick", Vector3(-61.0, 0.0, -11.0)],
		["stick", Vector3(-61.0, 0.0, 11.0)],
		["stick", Vector3(-53.0, 0.0, -3.5)],
		["stick", Vector3(-53.0, 0.0, 3.5)],
		["stone", Vector3(-59.5, 0.0, -3.2)],
		["stone", Vector3(-59.5, 0.0, 3.2)],
		["stone", Vector3(-55.5, 0.0, -9.0)],
		["stone", Vector3(-55.5, 0.0, 9.0)],
		["stone", Vector3(-51.5, 0.0, 6.8)],
		["stone", Vector3(-51.5, 0.0, -6.8)],
		# Mid-map & outpost lanes
		["stick", Vector3(-46.0, 0.0, -15.0)],
		["stick", Vector3(-46.0, 0.0, 15.0)],
		["stick", Vector3(-34.0, 0.0, -9.0)],
		["stick", Vector3(-34.0, 0.0, 9.0)],
		["stick", Vector3(-26.0, 0.0, -28.0)],
		["stick", Vector3(-26.0, 0.0, 28.0)],
		["stick", Vector3(-18.0, 0.0, -8.0)],
		["stick", Vector3(-18.0, 0.0, 8.0)],
		["stick", Vector3(-8.0, 0.0, -20.0)],
		["stick", Vector3(-8.0, 0.0, 20.0)],
		["stone", Vector3(-45.0, 0.0, -6.0)],
		["stone", Vector3(-45.0, 0.0, 6.0)],
		["stone", Vector3(-32.0, 0.0, -20.0)],
		["stone", Vector3(-32.0, 0.0, 20.0)],
		["stone", Vector3(-22.0, 0.0, -12.0)],
		["stone", Vector3(-22.0, 0.0, 12.0)],
		["stone", Vector3(-14.0, 0.0, -24.0)],
		["stone", Vector3(-14.0, 0.0, 24.0)],
		["stone", Vector3(-9.0, 0.0, -6.0)],
		["stone", Vector3(-9.0, 0.0, 6.0)],
	]

	var idx: int = 0
	for item in half_pickups:
		var kind: String = item[0]
		var pos_w: Vector3 = item[1]
		var pos_e := Vector3(-pos_w.x, pos_w.y, -pos_w.z)
		for pos in [pos_w, pos_e]:
			idx += 1
			var uid := "pick_%03d" % idx
			var gp: GroundPickup = PICKUP_SCENE.instantiate()
			_pickups_root.add_child(gp)
			gp.setup(uid, kind, pos, float(idx) * 0.9)
			ground_pickups[uid] = gp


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
	if match_over:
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

	# Passive Tech Point grant every 45 seconds so players naturally climb Eras
	_tp_grant_accum += delta
	if _tp_grant_accum >= 45.0:
		_tp_grant_accum -= 45.0
		for pid in players:
			var p: Player = players[pid]
			p.tech_points += 1
			p.push_player_state()
			p.notify_toast.rpc_id(pid, "+1 Tech Point earned!")

	# Sync wildlife positions to remote clients at 10 Hz
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_animal_sync_accum += delta
		if _animal_sync_accum >= 0.10:
			_animal_sync_accum = 0.0
			var snapshot := {}
			for uid in animals:
				var an: Animal = animals[uid]
				if an.is_alive:
					snapshot[uid] = [an.global_position, an.rotation.y]
			if not snapshot.is_empty():
				sync_animals_snapshot.rpc(snapshot)


func step_scoring_tick(elapsed_sec: float) -> Dictionary:
	if match_over:
		return {"match_over": true, "winner": winner_team}

	time_remaining = maxf(0.0, time_remaining - elapsed_sec)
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
			if s.global_position.distance_to(pos) <= GameConfig.SMELTER_INTERACT_RADIUS:
				return true
	return false


func validate_structure_placement(team: int, inv: Dictionary, unlocked: Array, struct_id: String, pos: Vector3) -> Dictionary:
	var stats := TechTree.get_structure_stats(struct_id)
	if stats.is_empty():
		return {"valid": false, "reason": "Unknown structure."}
	var req_tech := str(stats.get("tech", ""))
	if req_tech != "" and not unlocked.has(req_tech):
		return {"valid": false, "reason": "Tech locked (%s)." % req_tech}

	var linked_node_id := ""
	for nid in territory_nodes:
		var tn: TerritoryNode = territory_nodes[nid]
		if tn.is_point_in_build_perimeter(pos):
			if tn.owner_team != team:
				return {"valid": false, "reason": "Claim %s before building in its perimeter!" % tn.node_name}
			linked_node_id = nid
			break

	if linked_node_id == "":
		return {"valid": false, "reason": "Must build inside an allied node's 14m perimeter (outside core)!"}

	var cost: Dictionary = stats.get("cost", {})
	if not TechTree.can_afford(inv, cost):
		return {"valid": false, "reason": "Insufficient resources to build %s." % stats["name"]}

	return {"valid": true, "linked_node_id": linked_node_id, "reason": ""}


func try_place_structure(team: int, inv: Dictionary, unlocked: Array, struct_id: String, pos: Vector3, yaw: float) -> Dictionary:
	var check := validate_structure_placement(team, inv, unlocked, struct_id, pos)
	if not check["valid"]:
		return {"ok": false, "reason": check["reason"]}
	var stats := TechTree.get_structure_stats(struct_id)
	TechTree.deduct_cost(inv, stats["cost"])
	_struct_counter += 1
	var uid := "struct_%04d" % _struct_counter
	var s := _spawn_structure_local(uid, struct_id, team, pos, yaw, check["linked_node_id"])
	return {"ok": true, "uid": uid, "structure": s}


func _spawn_structure_local(uid: String, struct_id: String, team: int, pos: Vector3, yaw: float, node_id: String) -> Structure:
	var s: Structure = STRUCTURE_SCENE.instantiate()
	_structures_root.add_child(s)
	s.setup(uid, struct_id, team, pos, yaw, node_id)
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
	var stats := TechTree.get_weapon_stats(weapon_id)
	var range_m: float = float(stats["range"])
	var dmg: int = int(stats["damage"])
	var harvest_mult: int = int(stats["harvest_mult"])
	var struct_dmg: int = maxi(4, int(round(dmg * float(stats.get("structure_mult", 1.0)))))

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(cam_pos, cam_pos + cam_dir.normalized() * range_m, 31)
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
		if not check["ok"]:
			attacker.notify_toast.rpc_id(attacker.peer_id, check["reason"])
			attacker.play_local_ui_sfx.rpc_id(attacker.peer_id, "ui_click")
			return
		var tool_tier := 2 if weapon_id in ["bronze_axe", "bronze_pickaxe"] else 1
		var res: Dictionary = col.apply_harvest(20 * harvest_mult, tool_tier)
		var amt: int = int(res.get("amount", 0))
		if amt > 0:
			var r_type: String = str(res["resource"])
			attacker.inventory[r_type] = int(attacker.inventory.get(r_type, 0)) + amt
			attacker.push_player_state()
			attacker.notify_toast.rpc_id(attacker.peer_id, "+%d %s" % [amt, GameConfig.RESOURCE_LABELS.get(r_type, r_type)])
			var sfx_map := {
				"wood": "chop_wood",
				"bush": "chop_wood",
				"stone": "mine_stone",
				"copper": "mine_ore",
				"tin": "mine_ore",
				"hide": "harvest_hide",
			}
			_emit_world_sfx(sfx_map.get(col.resource_type, "mine_stone"), hit_pos, 0.0)
			if bool(res.get("depleted", false)):
				_emit_world_sfx("node_break", hit_pos, 1.0)
		if multiplayer.has_multiplayer_peer():
			sync_resource_node.rpc(col.node_uid, col.depleted, col.hp)
	elif col is Player:
		if col.team != attacker.team and not col.is_dead:
			apply_damage_to_player(col.peer_id, dmg, attacker.peer_id)
	elif col is Animal:
		if col.is_alive:
			apply_damage_to_animal(col.animal_uid, dmg, attacker.peer_id)
	elif col is Structure:
		if col.owner_team != attacker.team:
			apply_damage_to_structure(col.struct_uid, struct_dmg, attacker.peer_id)


func server_handle_fire_bow(shooter: Player, origin: Vector3, dir: Vector3) -> void:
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
	p.inventory[r_type] = int(p.inventory.get(r_type, 0)) + amt
	p.push_player_state()
	p.notify_toast.rpc_id(p.peer_id, "+%d %s" % [amt, GameConfig.RESOURCE_LABELS.get(r_type, r_type)])
	_emit_world_sfx("harvest_hide", gp.global_position, -2.0)
	if multiplayer.has_multiplayer_peer():
		sync_ground_pickup.rpc(gp.pickup_uid, true)


func server_handle_interact(p: Player) -> void:
	var tn := get_nearest_territory_node(p.global_position, 4.4)
	if tn:
		var res := tn.try_claim(p.team, p.inventory)
		if not res["ok"]:
			p.notify_toast.rpc_id(p.peer_id, res["reason"])
			return
		p.tech_points += 1
		p.push_player_state()
		var was_steal := int(res["prev_team"]) != GameConfig.TEAM_NONE
		if was_steal:
			_trigger_combat_for_peer(p.peer_id, 12.0)
			_trigger_combat_for_team_near(int(res["prev_team"]), tn.global_position, 35.0, 12.0)
		var msg := "%s %s %s!" % [GameConfig.get_team_name(p.team), "STOLE" if was_steal else "claimed", tn.node_name]
		if multiplayer.has_multiplayer_peer():
			sync_territory_owner.rpc(tn.node_id, p.team, msg, was_steal)
		else:
			sync_territory_owner(tn.node_id, p.team, msg, was_steal)
		return

	var gp := get_nearest_ground_pickup(p.global_position, 3.6)
	if gp:
		_collect_ground_pickup_for_player(p, gp)
		return

	p.notify_toast.rpc_id(p.peer_id, "Move closer to a Ground Stick/Stone or Territory Obelisk.")


func server_handle_place_structure(p: Player, struct_id: String, pos: Vector3, yaw: float) -> void:
	var res := try_place_structure(p.team, p.inventory, p.unlocked_techs, struct_id, pos, yaw)
	if not res["ok"]:
		p.notify_toast.rpc_id(p.peer_id, res["reason"])
		return
	p.push_player_state()
	var s: Structure = res["structure"]
	if multiplayer.has_multiplayer_peer():
		sync_spawn_structure.rpc(s.struct_uid, struct_id, p.team, pos, yaw, s.linked_node_id)
	_emit_world_sfx("build_place", pos, 0.0)


func server_handle_smelt_bronze(p: Player) -> void:
	var res := try_smelt_bronze(p.team, p.inventory, p.global_position)
	p.notify_toast.rpc_id(p.peer_id, res["reason"])
	if res["ok"]:
		p.push_player_state()
		_emit_world_sfx("smelt_bronze", p.global_position, -1.0)


func apply_damage_to_animal(animal_uid: String, damage: int, attacker_peer: int) -> Dictionary:
	if not animals.has(animal_uid):
		return {"killed": false, "hide_yield": 0}
	var an: Animal = animals[animal_uid]
	if not an.is_alive:
		return {"killed": false, "hide_yield": 0}
	var res: Dictionary = an.apply_damage(damage, attacker_peer)
	_emit_world_sfx("hit_flesh", an.global_position + Vector3(0, 0.7, 0), -1.0)
	if an.behavior == "aggressive" and attacker_peer > 0:
		_trigger_combat_for_peer(attacker_peer, 12.0)
	if bool(res.get("killed", false)):
		var yield_amt: int = int(res.get("hide_yield", 0))
		if yield_amt > 0 and players.has(attacker_peer):
			var att: Player = players[attacker_peer]
			att.inventory["hide"] = int(att.inventory.get("hide", 0)) + yield_amt
			att.push_player_state()
			if multiplayer.has_multiplayer_peer():
				att.notify_toast.rpc_id(attacker_peer, "+%d Hide (Hunted %s)" % [yield_amt, str(res.get("name", "Animal"))])
		_emit_world_sfx("harvest_hide", an.global_position + Vector3(0, 0.6, 0), 0.0)
	if multiplayer.has_multiplayer_peer():
		sync_animal_state.rpc(animal_uid, an.is_alive, an.hp, an.global_position, an.rotation.y)
	return res


func apply_damage_to_player(target_peer: int, raw_damage: int, attacker_peer: int) -> void:
	if not players.has(target_peer):
		return
	var target: Player = players[target_peer]
	if target.is_dead:
		return
	var reduction: float = target.get_total_armor_reduction()
	var final_dmg := maxi(1, int(round(float(raw_damage) * (1.0 - reduction))))
	target.hp = maxi(0, target.hp - final_dmg)
	_emit_world_sfx("hit_flesh", target.global_position + Vector3(0, 1.1, 0), 0.0)
	_trigger_combat_for_peer(target_peer, 12.0)
	if attacker_peer > 0:
		_trigger_combat_for_peer(attacker_peer, 12.0)
	if target.hp == 0:
		target.is_dead = true
		target.respawn_timer = GameConfig.RESPAWN_TIME_SEC
		if players.has(attacker_peer):
			var att: Player = players[attacker_peer]
			att.tech_points += 1
			att.push_player_state()
			var feed := "%s eliminated %s (+1 TP)" % [att.player_name, target.player_name]
			if multiplayer.has_multiplayer_peer():
				push_event_feed.rpc(feed)
			else:
				push_event_feed(feed)
	target.push_player_state()


func apply_damage_to_structure(struct_uid: String, damage: int, attacker_peer: int = 0) -> bool:
	if not structures.has(struct_uid):
		return false
	var s: Structure = structures[struct_uid]
	var s_pos := s.global_position + Vector3(0, 1.2, 0)
	var def_team := s.owner_team
	var destroyed := s.apply_damage(damage)
	if destroyed:
		structures.erase(struct_uid)
		s.queue_free()
		_emit_world_sfx("structure_destroy", s_pos, 1.0)
	else:
		_emit_world_sfx("hit_structure", s_pos, -1.0)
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
func sync_spawn_structure(uid: String, struct_id: String, team: int, pos: Vector3, yaw: float, node_id: String) -> void:
	if not structures.has(uid):
		_spawn_structure_local(uid, struct_id, team, pos, yaw, node_id)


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
