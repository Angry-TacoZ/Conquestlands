extends Node3D

## Standalone 150m x 150m representative Appalachian PA summer temperate deciduous forest test area.
## Captures ground-level (1.7m eye height) Forward+ Vulkan verification shots:
## - art/previews/forest_test_horizontal.png
## - art/previews/forest_test_upward.png
## - art/previews/forest_test_edge.png
## - art/previews/forest_test_clearing.png

const HALF: float = 75.0
const WIND_SHADER := preload("res://assets/shaders/wind_foliage.gdshader")
const SKY_SHADER := preload("res://assets/shaders/sky_clouds.gdshader")
const TERRAIN_SHADER := preload("res://assets/shaders/forest_test_terrain.gdshader")

var ecosystem: ForestEcosystem = null
var _env: Environment = null


func _ready() -> void:
	call_deferred("_run_test")


func _sample_height(x: float, z: float) -> float:
	# Rolling Appalachian hillside with shallow depressions, low ridges & curving drainage swale
	var base: float = 2.6 + (HALF - z) * 0.038 # ~5.7m rise toward north
	var roll: float = 1.15 * sin(x * 0.052 + z * 0.034) + 0.72 * cos(x * 0.088 - z * 0.072)
	var micro: float = 0.34 * sin(x * 0.17 + z * 0.13) + 0.22 * cos(x * 0.24 - z * 0.21)
	# Sinuous shallow drainage channel curving through interior
	var swale_x: float = -12.0 + sin(z * 0.055) * 14.0
	var d_swale: float = absf(x - swale_x)
	var swale_cut: float = 1.35 * exp(-(d_swale * d_swale) / (7.5 * 7.5))
	return base + roll + micro - swale_cut


func _sample_normal(x: float, z: float) -> Vector3:
	var eps: float = 0.75
	var hx: float = _sample_height(x + eps, z) - _sample_height(x - eps, z)
	var hz: float = _sample_height(x, z + eps) - _sample_height(x, z - eps)
	return Vector3(-hx, 2.0 * eps, -hz).normalized()


func _sample_moisture(x: float, z: float) -> float:
	var swale_x: float = -12.0 + sin(z * 0.055) * 14.0
	var d_swale: float = absf(x - swale_x)
	var swale_m: float = clampf(1.0 - d_swale / 15.0, 0.0, 1.0)
	var low_m: float = clampf(0.45 + 0.28 * cos(x * 0.07 - z * 0.06), 0.0, 1.0)
	return clampf(maxf(swale_m * 0.92, low_m), 0.0, 1.0)


func _sample_forest_mask(x: float, z: float) -> float:
	# Deep Appalachian forest north of z = +34m; irregular sunny meadow south of z = +42m
	var edge_z: float = 34.0 + 7.5 * sin(x * 0.085) + 4.0 * cos(x * 0.16 + 1.2)
	var t: float = clampf((edge_z - z) / 14.0, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _make_seamless_noise_tex(n_seed: int, freq: float, octaves: int) -> NoiseTexture2D:
	var fnl := FastNoiseLite.new()
	fnl.seed = n_seed
	fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fnl.frequency = freq
	fnl.fractal_type = FastNoiseLite.FRACTAL_FBM
	fnl.fractal_octaves = octaves
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = fnl
	return nt


func _build_env() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("cloud_noise", _make_seamless_noise_tex(104729, 0.011, 5))
	sky_mat.set_shader_parameter("detail_noise", _make_seamless_noise_tex(324528, 0.024, 4))
	sky.sky_material = sky_mat
	_env.sky = sky

	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.68, 0.78, 0.64)
	_env.ambient_light_sky_contribution = 0.58
	_env.ambient_light_energy = 0.62

	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.08
	_env.tonemap_white = 6.0

	_env.ssao_enabled = true
	_env.ssao_radius = 1.35
	_env.ssao_intensity = 1.85
	_env.ssao_power = 1.35
	_env.ssao_detail = 0.55
	_env.ssao_light_affect = 0.22

	_env.ssil_enabled = true
	_env.ssil_radius = 4.5
	_env.ssil_intensity = 0.65

	_env.fog_enabled = true
	_env.fog_light_color = Color(0.58, 0.68, 0.70)
	_env.fog_density = 0.0011
	_env.fog_aerial_perspective = 0.30
	_env.fog_sky_affect = 0.10

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 2.20
	sun.shadow_enabled = true
	sun.shadow_blur = 1.35
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_split_1 = 0.09
	sun.directional_shadow_split_2 = 0.24
	sun.directional_shadow_split_3 = 0.50
	sun.directional_shadow_blend_splits = true
	add_child(sun)


func _build_terrain(canopy_tex: ImageTexture) -> void:
	var segs: int = 150
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride: int = segs + 1
	var step: float = (HALF * 2.0) / float(segs)
	for gz in range(stride):
		var wz: float = -HALF + float(gz) * step
		for gx in range(stride):
			var wx: float = -HALF + float(gx) * step
			var wy: float = _sample_height(wx, wz)
			st.set_normal(_sample_normal(wx, wz))
			st.set_uv(Vector2(float(gx) / float(segs), float(gz) / float(segs)))
			st.add_vertex(Vector3(wx, wy, wz))
	for gz in range(segs):
		for gx in range(segs):
			var i0: int = gz * stride + gx
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("meadow_albedo", load("res://assets/terrain/textures/t3d_grass_albedo.png") as Texture2D)
	mat.set_shader_parameter("meadow_normal", load("res://assets/terrain/textures/t3d_grass_normal.png") as Texture2D)
	mat.set_shader_parameter("forest_albedo", load("res://assets/terrain/textures/t3d_forest_albedo.png") as Texture2D)
	mat.set_shader_parameter("forest_normal", load("res://assets/terrain/textures/t3d_forest_normal.png") as Texture2D)
	mat.set_shader_parameter("rock_albedo", load("res://assets/terrain/textures/t3d_rock_albedo.png") as Texture2D)
	mat.set_shader_parameter("rock_normal", load("res://assets/terrain/textures/t3d_rock_normal.png") as Texture2D)
	mat.set_shader_parameter("canopy_tex", canopy_tex)
	mat.set_shader_parameter("bounds_min", Vector2(-HALF, -HALF))
	mat.set_shader_parameter("bounds_size", Vector2(HALF * 2.0, HALF * 2.0))

	var mi := MeshInstance3D.new()
	mi.name = "TestTerrain"
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


func _extract_first_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var m := _find_mesh_recursive(inst)
	inst.free()
	return m


func _find_mesh_recursive(n: Node) -> Mesh:
	if n is MeshInstance3D and n.mesh != null:
		return n.mesh
	for c in n.get_children():
		var m := _find_mesh_recursive(c)
		if m != null:
			return m
	return null


func _spawn_static_prop_group(group_name: String, glb_path: String, records: Array[Dictionary], align_slope: bool, cast_sh: int, vis_end: float) -> void:
	if records.is_empty() or not ResourceLoader.exists(glb_path):
		return
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_mesh_instances(inst, mesh_nodes)
	if mesh_nodes.is_empty():
		inst.free()
		return
	var root_grp := Node3D.new()
	root_grp.name = group_name
	add_child(root_grp)

	for m_idx in range(mesh_nodes.size()):
		var src_mi: MeshInstance3D = mesh_nodes[m_idx]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = src_mi.mesh
		mm.instance_count = records.size()
		for i in range(records.size()):
			var r: Dictionary = records[i]
			var sc: float = float(r["scale"])
			var b: Basis
			if align_slope and r.has("normal"):
				b = ForestEcosystem.align_basis_to_normal(r["normal"] as Vector3, float(r["yaw"]), sc)
			else:
				b = Basis(Vector3.UP, float(r["yaw"])).scaled(Vector3(sc, sc, sc))
			mm.set_instance_transform(i, Transform3D(b, r["pos"] as Vector3))
			var shade: float = lerpf(1.0, 0.56, clampf(float(r.get("canopy_at_pos", 0.5)), 0.0, 1.0))
			mm.set_instance_color(i, Color(shade, shade, shade))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [group_name, m_idx]
		mmi.multimesh = mm
		mmi.cast_shadow = cast_sh
		mmi.visibility_range_end = vis_end
		mmi.visibility_range_end_margin = 14.0
		var active_mat: Material = src_mi.get_active_material(0)
		if active_mat != null:
			var dup_mat: Material = active_mat.duplicate()
			if dup_mat is StandardMaterial3D:
				(dup_mat as StandardMaterial3D).vertex_color_use_as_albedo = true
				if group_name == "Layer4_Shrubs" and src_mi.name.contains("Foliage"):
					(dup_mat as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					(dup_mat as StandardMaterial3D).alpha_scissor_threshold = 0.34
					(dup_mat as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			mmi.material_override = dup_mat
		root_grp.add_child(mmi)
	inst.free()


func _collect_mesh_instances(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and n.mesh != null:
		out.append(n)
	for c in n.get_children():
		_collect_mesh_instances(c, out)


func _make_wind_mat(base_c: Color, tip_c: Color, h_m: float, str_v: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = WIND_SHADER
	sm.set_shader_parameter("base_color", base_c)
	sm.set_shader_parameter("tip_color", tip_c)
	sm.set_shader_parameter("gust_highlight_color", Color(0.50, 0.64, 0.24))
	sm.set_shader_parameter("blade_height", h_m)
	sm.set_shader_parameter("wind_strength", str_v)
	sm.set_shader_parameter("wind_speed", 1.25)
	sm.set_shader_parameter("gust_color_strength", 0.34)
	sm.set_shader_parameter("use_instance_color", true)
	return sm


func _spawn_ground_vegetation() -> void:
	var grass_mesh := _extract_first_mesh("res://assets/models/clutter_grass_tuft.glb")
	var fern_mesh := _extract_first_mesh("res://assets/models/clutter_fern.glb")
	var flower_mesh := _extract_first_mesh("res://assets/models/clutter_wildflower.glb")

	var rng := RandomNumberGenerator.new()
	rng.seed = 40991

	var g_xf: Array[Transform3D] = []
	var g_col: Array[Color] = []
	var f_xf: Array[Transform3D] = []
	var f_col: Array[Color] = []
	var fl_xf: Array[Transform3D] = []

	for _i in range(26000):
		var px: float = rng.randf_range(-HALF + 1.0, HALF - 1.0)
		var pz: float = rng.randf_range(-HALF + 1.0, HALF - 1.0)
		var w: Dictionary = ecosystem.get_ground_cover_weights(px, pz)
		var can: float = float(w["canopy"])
		var py: float = _sample_height(px, pz)

		var grass_p: float = maxf(float(w["meadow_grass"]) * 0.90, float(w["shade_grass"]) * 0.85)
		if rng.randf() < grass_p:
			var sc: float = rng.randf_range(0.75, 1.32) * (1.0 if can < 0.45 else 0.72)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc * 1.4, sc * 0.92, sc * 1.4))
			g_xf.append(Transform3D(b, Vector3(px, py - 0.04, pz)))
			var sh: float = lerpf(1.0, 0.36, smoothstep(0.25, 0.90, can))
			g_col.append(Color(sh * rng.randf_range(0.90, 1.08), sh * rng.randf_range(0.94, 1.06), sh * rng.randf_range(0.84, 1.0)))

		if rng.randf() < float(w["fern"]) * 0.16:
			var sc_f: float = rng.randf_range(0.85, 1.55)
			f_xf.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_f, sc_f, sc_f)), Vector3(px, py - 0.04, pz)))
			var sh_f: float = lerpf(0.92, 0.50, smoothstep(0.35, 0.92, can))
			f_col.append(Color(sh_f * 0.92, sh_f * 1.02, sh_f * 0.86))

		if rng.randf() < float(w["wildflower"]) * 0.06:
			var sc_fl: float = rng.randf_range(0.85, 1.25)
			fl_xf.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc_fl, sc_fl, sc_fl)), Vector3(px, py - 0.03, pz)))

	if grass_mesh != null and not g_xf.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = grass_mesh
		mm.instance_count = g_xf.size()
		for i in range(g_xf.size()):
			mm.set_instance_transform(i, g_xf[i])
			mm.set_instance_color(i, g_col[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.material_override = _make_wind_mat(Color(0.11, 0.24, 0.08), Color(0.34, 0.52, 0.18), 0.50, 0.22)
		add_child(mmi)

	if fern_mesh != null and not f_xf.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = fern_mesh
		mm.instance_count = f_xf.size()
		for i in range(f_xf.size()):
			mm.set_instance_transform(i, f_xf[i])
			mm.set_instance_color(i, f_col[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.material_override = _make_wind_mat(Color(0.12, 0.28, 0.09), Color(0.30, 0.52, 0.16), 0.44, 0.10)
		add_child(mmi)

	if flower_mesh != null and not fl_xf.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = flower_mesh
		mm.instance_count = fl_xf.size()
		for i in range(fl_xf.size()):
			mm.set_instance_transform(i, fl_xf[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

	print("[TEST_AREA] Ground vegetation: grass=%d ferns=%d flowers=%d" % [g_xf.size(), f_xf.size(), fl_xf.size()])


func _nudge_clear_of_trunks(target: Vector2, min_d: float = 2.0) -> Vector2:
	var p: Vector2 = target
	for _iter in range(6):
		var moved: bool = false
		for rec: Dictionary in ecosystem.layer1_trees:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < min_d:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(1.0, 0.0)
				p = tp + dir * (min_d + 0.25)
				moved = true
		for rec: Dictionary in ecosystem.layer2_trees:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < min_d * 0.85:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(0.0, 1.0)
				p = tp + dir * (min_d * 0.85 + 0.20)
				moved = true
		for rec: Dictionary in ecosystem.layer3_saplings:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < 1.85:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(-1.0, 0.0)
				p = tp + dir * 2.15
				moved = true
		for rec: Dictionary in ecosystem.layer4_shrubs:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < 2.2:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(0.0, -1.0)
				p = tp + dir * 2.55
				moved = true
		if not moved:
			break
	return p


func _apply_camera_ambient(pos: Vector3) -> void:
	var c: float = ecosystem.sample_canopy(pos.x, pos.z)
	_env.ambient_light_energy = lerpf(0.78, 0.64, smoothstep(0.18, 0.92, c))
	_env.ambient_light_sky_contribution = lerpf(0.72, 0.48, smoothstep(0.18, 0.92, c))
	_env.ambient_light_color = Color(0.74, 0.80, 0.72).lerp(Color(0.60, 0.70, 0.56), smoothstep(0.18, 0.92, c))


func _run_test() -> void:
	var t0: int = Time.get_ticks_usec()
	_build_env()

	ecosystem = ForestEcosystem.new()
	ecosystem.generate({
		"bounds_min": Vector2(-HALF, -HALF),
		"bounds_max": Vector2(HALF, HALF),
		"cell_size": 1.0,
		"seed_val": 77321,
		"target_trees_per_ha": 485.0,
		"include_meadow_scatter": false,
		"enable_auto_clearings": false,
		"clearing_centers": [[Vector2(-32.0, -24.0), 13.0]],
		"height_fn": _sample_height,
		"normal_fn": _sample_normal,
		"forest_mask_fn": _sample_forest_mask,
		"moisture_fn": _sample_moisture,
	})
	print("[TEST_AREA] Ecosystem built in %.1fms | %s" % [(Time.get_ticks_usec() - t0) / 1000.0, ecosystem.get_telemetry_summary()])

	var canopy_tex := ImageTexture.create_from_image(ecosystem.build_canopy_image())
	_build_terrain(canopy_tex)

	var lod_specs: Array = [
		{"key": "lod0", "begin": 0.0, "end": 28.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON},
		{"key": "lod1", "begin": 24.0, "end": 68.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON},
		{"key": "lod2", "begin": 62.0, "end": 145.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF},
		{"key": "impostor", "begin": 138.0, "end": 450.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF},
	]
	var canopy_all: Array[Dictionary] = []
	canopy_all.append_array(ecosystem.layer1_trees)
	canopy_all.append_array(ecosystem.layer2_trees)
	ForestEcosystem.build_tree_multimesh_chunks(self, canopy_all, ecosystem.catalog, Vector2(-HALF, -HALF), Vector2(HALF, HALF), 3, lod_specs, "CanopyTrees")

	var sap_specs: Array = [
		{"key": "lod0", "begin": 0.0, "end": 34.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED},
		{"key": "lod1", "begin": 30.0, "end": 85.0, "shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF},
	]
	ForestEcosystem.build_tree_multimesh_chunks(self, ecosystem.layer3_saplings, ecosystem.catalog, Vector2(-HALF, -HALF), Vector2(HALF, HALF), 3, sap_specs, "Saplings")

	_spawn_static_prop_group("Layer4_Shrubs", "res://assets/models/forest_shrub.glb", ecosystem.layer4_shrubs, false, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 95.0)
	_spawn_static_prop_group("Layer5_Logs", "res://assets/models/forest_log.glb", ecosystem.layer5_logs, true, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 90.0)
	_spawn_static_prop_group("Layer5_Branches", "res://assets/models/forest_branches.glb", ecosystem.layer5_branches, true, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 68.0)
	_spawn_static_prop_group("Layer5_Rocks", "res://assets/models/forest_rock_small.glb", ecosystem.layer5_rocks, true, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 72.0)
	_spawn_static_prop_group("Layer5_Outcrops", "res://assets/models/forest_outcrop.glb", ecosystem.layer5_outcrops, true, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 160.0)
	_spawn_static_prop_group("Layer5_Mushrooms", "res://assets/models/forest_mushroom.glb", ecosystem.layer5_mushrooms, false, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 42.0)

	_spawn_ground_vegetation()

	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.1
	cam.far = 600.0
	add_child(cam)
	cam.current = true

	var out_dir: String = ProjectSettings.globalize_path("res://../art/previews")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var interior_2d: Vector2 = _nudge_clear_of_trunks(Vector2(14.0, -10.0), 2.3)
	var interior_pos := Vector3(interior_2d.x, _sample_height(interior_2d.x, interior_2d.y) + 1.7, interior_2d.y)
	var clr_2d: Vector2 = _nudge_clear_of_trunks(Vector2(-28.0, -24.0), 2.0)
	var clr_pos := Vector3(clr_2d.x, _sample_height(clr_2d.x, clr_2d.y) + 1.7, clr_2d.y)
	var edge_pos := Vector3(4.0, _sample_height(4.0, 56.0) + 1.7, 56.0)

	var shots: Array[Dictionary] = [
		{"name": "forest_test_horizontal.png", "pos": interior_pos, "target": interior_pos + Vector3(-0.35, 0.02, -1.0) * 18.0},
		{"name": "forest_test_upward.png", "pos": interior_pos, "target": interior_pos + Vector3(0.08, 12.0, -0.8)},
		{"name": "forest_test_edge.png", "pos": edge_pos, "target": Vector3(2.0, _sample_height(2.0, 12.0) + 6.0, 12.0)},
		{"name": "forest_test_clearing.png", "pos": clr_pos, "target": Vector3(-38.0, _sample_height(-38.0, -24.0) + 3.2, -24.0)},
	]

	# Warm up GPU shaders/shadows before timing steady-state FPS
	cam.global_position = interior_pos
	cam.look_at(interior_pos + Vector3(-0.35, 0.02, -1.0) * 18.0, Vector3.UP)
	_apply_camera_ambient(interior_pos)
	for _w in range(35):
		await get_tree().process_frame

	for s: Dictionary in shots:
		var sp: Vector3 = s["pos"]
		cam.global_position = sp
		cam.look_at(s["target"] as Vector3, Vector3.UP)
		_apply_camera_ambient(sp)
		for _f in range(6):
			await get_tree().process_frame
		var t_start: int = Time.get_ticks_usec()
		var n_timed: int = 15
		for _f in range(n_timed):
			await get_tree().process_frame
		var avg_ms: float = float(Time.get_ticks_usec() - t_start) / (1000.0 * float(n_timed))
		var real_fps: float = 1000.0 / maxf(avg_ms, 0.01)
		var img := get_viewport().get_texture().get_image()
		var p_out: String = out_dir.path_join(String(s["name"]))
		img.save_png(p_out)
		print("[SHOT] %s | cam_canopy=%.1f%% | FPS=%.1f (%.2fms) draw_calls=%d prims=%d" % [
			String(s["name"]),
			ecosystem.sample_canopy(sp.x, sp.z) * 100.0,
			real_fps,
			avg_ms,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		])

	get_tree().quit(0)
