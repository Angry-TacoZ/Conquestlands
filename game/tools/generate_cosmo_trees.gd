extends SceneTree

const OUT_DIR: String = "res://assets/models/cosmo_trees"
const WIND_DIR := Vector3(0.85, 0.0, 0.52)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	# Tune LOD distances & triangle ratios for Conquestlands' 150m arena
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod1_distance", 32.0)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod2_distance", 68.0)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod1_ratio", 0.40)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod2_ratio", 0.16)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod_end_distance", 0.0)

	# 1. Shared crisp 512x512 PBR bark materials (replaces Cosmo's 128x128 nearest-neighbor bark)
	var wood_bark_tex: Texture2D = load("res://assets/textures/wood_bark.png") as Texture2D
	var wood_bark_nrm: Texture2D = load("res://assets/textures/wood_bark_normal.png") as Texture2D
	var birch_bark_tex: Texture2D = load(OUT_DIR + "/bark_birch.png") as Texture2D
	var autumn_leaf_tex: Texture2D = load(OUT_DIR + "/branchlet_autumn.png") as Texture2D

	var bark_woodland := StandardMaterial3D.new()
	bark_woodland.albedo_texture = wood_bark_tex
	bark_woodland.albedo_color = Color(0.92, 0.88, 0.82)
	bark_woodland.normal_enabled = true
	bark_woodland.normal_texture = wood_bark_nrm
	bark_woodland.normal_scale = 0.85
	bark_woodland.roughness = 0.90
	bark_woodland.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var saved_bark_woodland := _save_and_load_mat(bark_woodland, OUT_DIR + "/bark_woodland.tres")
	if saved_bark_woodland == null:
		quit(1)
		return

	var bark_birch := StandardMaterial3D.new()
	bark_birch.albedo_texture = birch_bark_tex
	bark_birch.normal_enabled = true
	bark_birch.normal_texture = wood_bark_nrm
	bark_birch.normal_scale = 0.45
	bark_birch.roughness = 0.84
	bark_birch.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var saved_bark_birch := _save_and_load_mat(bark_birch, OUT_DIR + "/bark_birch.tres")
	if saved_bark_birch == null:
		quit(1)
		return

	# 2. Shared wind-aligned foliage materials (matching grass gust wind direction)
	var leaves_pine := (load("res://addons/cosmo_tree_gen/materials/leaves_06.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	leaves_pine.set_shader_parameter("wind_direction", WIND_DIR)
	var saved_leaves_pine := _save_and_load_mat(leaves_pine, OUT_DIR + "/leaves_pine.tres")
	if saved_leaves_pine == null:
		quit(1)
		return

	var leaves_oak := (load("res://addons/cosmo_tree_gen/materials/leaves_01.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	leaves_oak.set_shader_parameter("wind_direction", WIND_DIR)
	var saved_leaves_oak := _save_and_load_mat(leaves_oak, OUT_DIR + "/leaves_oak.tres")
	if saved_leaves_oak == null:
		quit(1)
		return

	var leaves_birch := (load("res://addons/cosmo_tree_gen/materials/leaves_04.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	leaves_birch.set_shader_parameter("wind_direction", WIND_DIR)
	leaves_birch.set_shader_parameter("albedo", Color(1.06, 1.08, 0.92, 1.0))
	var saved_leaves_birch := _save_and_load_mat(leaves_birch, OUT_DIR + "/leaves_birch.tres")
	if saved_leaves_birch == null:
		quit(1)
		return

	var leaves_autumn := (load("res://addons/cosmo_tree_gen/materials/leaves_01.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	leaves_autumn.set_shader_parameter("albedo_texture", autumn_leaf_tex)
	leaves_autumn.set_shader_parameter("albedo", Color(1.0, 1.0, 1.0, 1.0))
	leaves_autumn.set_shader_parameter("backlight", Color(0.85, 0.48, 0.14))
	leaves_autumn.set_shader_parameter("wind_direction", WIND_DIR)
	var saved_leaves_autumn := _save_and_load_mat(leaves_autumn, OUT_DIR + "/leaves_autumn.tres")
	if saved_leaves_autumn == null:
		quit(1)
		return

	var specs: Array[Dictionary] = [
		{
			"species": "pine",
			"preset": "res://addons/cosmo_tree_gen/extra_presets/spruce.tres",
			"seeds": [101, 202, 303],
			"h_min": 0.84,
			"h_max": 1.05,
			"sink_depth": 0.14,
			"trunk_mat": saved_bark_woodland,
			"foliage_mat": saved_leaves_pine,
		},
		{
			"species": "oak",
			"preset": "res://addons/cosmo_tree_gen/presets/ash.tres",
			"seeds": [404, 505, 606],
			"h_min": 1.02,
			"h_max": 1.24,
			"sink_depth": 0.16,
			"trunk_mat": saved_bark_woodland,
			"foliage_mat": saved_leaves_oak,
		},
		{
			"species": "birch",
			"preset": "res://addons/cosmo_tree_gen/extra_presets/laurel.tres",
			"seeds": [707, 808, 909],
			"h_min": 1.38,
			"h_max": 1.62,
			"sink_depth": 0.14,
			"trunk_mat": saved_bark_birch,
			"foliage_mat": saved_leaves_birch,
		},
		{
			"species": "autumn",
			"preset": "res://addons/cosmo_tree_gen/presets/ash.tres",
			"seeds": [1111, 1212, 1313],
			"h_min": 0.96,
			"h_max": 1.18,
			"sink_depth": 0.16,
			"trunk_mat": saved_bark_woodland,
			"foliage_mat": saved_leaves_autumn,
		},
	]

	print("=== COSMO TREE GEN BATCH EXPORT (LOCKED MATERIALS) ===")
	var total_saved: int = 0
	for spec: Dictionary in specs:
		var species: String = String(spec["species"])
		var preset: CosmoTreePreset = load(String(spec["preset"])) as CosmoTreePreset
		if preset == null:
			push_error("Missing preset: " + String(spec["preset"]))
			quit(1)
			return
		var seeds: Array = spec["seeds"]
		for idx in range(seeds.size()):
			var seed_val: int = int(seeds[idx])
			var t0 := Time.get_ticks_usec()
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_val

			var tree := CosmoTreeGen.new()
			tree.auto_generate = false
			tree.noise_seed = seed_val
			tree.apply_preset(preset)

			tree.trunk_params.height *= rng.randf_range(float(spec["h_min"]), float(spec["h_max"]))
			tree.trunk_params.radius_bottom *= rng.randf_range(0.92, 1.08)
			tree.trunk_params.lean *= rng.randf_range(0.78, 1.22)
			tree.trunk_params.sink_depth = float(spec["sink_depth"])

			for level: CosmoBranchLevel in tree.branch_levels:
				level.angle *= rng.randf_range(0.92, 1.08)
				level.length *= rng.randf_range(0.92, 1.08)
				level.radius *= rng.randf_range(0.92, 1.08)
				level.end = minf(level.end * rng.randf_range(0.95, 1.05), 1.0)
				level.gnarl *= rng.randf_range(0.90, 1.10)

			if tree.foliage_params:
				tree.foliage_params.leaf_size *= rng.randf_range(0.92, 1.08)
				tree.foliage_params.leaf_angle *= rng.randf_range(0.92, 1.08)
				tree.foliage_params.leaf_start = minf(tree.foliage_params.leaf_start * rng.randf_range(0.92, 1.08), 1.0)

			tree.generate_lod = true
			tree.combine_trunk_and_foliage = true
			tree.trunk_material = spec["trunk_mat"]
			tree.foliage_material = spec["foliage_mat"]

			tree.generate()
			var gen_ms: float = (Time.get_ticks_usec() - t0) / 1000.0

			var out_root := Node3D.new()
			out_root.name = "%s_%d" % [species.capitalize(), idx]
			var meshes: Array[MeshInstance3D] = tree.get_meshes()
			var lod_tris: Array[String] = []
			for mi: MeshInstance3D in meshes:
				var dup_mi := mi.duplicate() as MeshInstance3D
				dup_mi.name = mi.name
				out_root.add_child(dup_mi)
				dup_mi.owner = out_root
				var tri_sum: int = _count_mesh_tris(dup_mi.mesh)
				lod_tris.append("%s=%d" % [dup_mi.name, tri_sum])

			var packed := PackedScene.new()
			var pack_err := packed.pack(out_root)
			if pack_err != OK:
				push_error("Failed packing %s_%d: %s" % [species, idx, error_string(pack_err)])
				tree.free()
				out_root.free()
				quit(1)
				return

			var out_path: String = "%s/%s_%d.scn" % [OUT_DIR, species, idx]
			var save_err := ResourceSaver.save(packed, out_path)
			if save_err != OK:
				push_error("Failed saving %s: %s" % [out_path, error_string(save_err)])
				tree.free()
				out_root.free()
				quit(1)
				return

			var abs_path := ProjectSettings.globalize_path(out_path)
			var size_kb: float = FileAccess.get_file_as_bytes(abs_path).size() / 1024.0
			print("[OK] %s_%d.scn | h=%.2fm | %.1fms | %.1fKB | %s" % [
				species, idx, tree.trunk_params.height, gen_ms, size_kb, ", ".join(lod_tris)
			])
			total_saved += 1

			tree.free()
			out_root.free()

	print("=== GENERATED %d COSMO TREE SCENES ===" % total_saved)
	quit(0)


func _save_and_load_mat(mat: Material, path: String) -> Material:
	var err := ResourceSaver.save(mat, path)
	if err != OK:
		push_error("Failed saving %s: %s" % [path, error_string(err)])
		return null
	return load(path) as Material


func _count_mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	var total: int = 0
	for s in range(m.get_surface_count()):
		var arrays := m.surface_get_arrays(s)
		if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			total += int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			total += int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
	return total
