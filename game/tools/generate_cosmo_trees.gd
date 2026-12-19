extends SceneTree

const OUT_DIR: String = "res://assets/models/cosmo_trees"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	# Tune LOD distances & triangle ratios for Conquestlands' 150m arena
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod1_distance", 32.0)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod2_distance", 68.0)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod1_ratio", 0.40)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod2_ratio", 0.16)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod_end_distance", 0.0)

	# Build 2 lightweight shared material variants reusing Cosmo's existing textures & shader
	var bark_base: StandardMaterial3D = load("res://addons/cosmo_tree_gen/materials/bark.tres") as StandardMaterial3D
	var bark_birch_path: String = OUT_DIR + "/bark_birch.tres"
	var bark_birch: StandardMaterial3D = bark_base.duplicate() as StandardMaterial3D
	bark_birch.albedo_color = Color(0.92, 0.90, 0.86)
	var b_err := ResourceSaver.save(bark_birch, bark_birch_path)
	if b_err != OK:
		push_error("Failed saving %s: %s" % [bark_birch_path, error_string(b_err)])
		quit(1)
		return
	var saved_bark_birch: Material = load(bark_birch_path) as Material

	var leaves_base: ShaderMaterial = load("res://addons/cosmo_tree_gen/materials/leaves_01.tres") as ShaderMaterial
	var leaves_autumn_path: String = OUT_DIR + "/leaves_autumn.tres"
	var leaves_autumn: ShaderMaterial = leaves_base.duplicate() as ShaderMaterial
	leaves_autumn.set_shader_parameter("albedo", Color(1.0, 0.62, 0.24, 1.0))
	leaves_autumn.set_shader_parameter("backlight", Color(0.65, 0.35, 0.12))
	var l_err := ResourceSaver.save(leaves_autumn, leaves_autumn_path)
	if l_err != OK:
		push_error("Failed saving %s: %s" % [leaves_autumn_path, error_string(l_err)])
		quit(1)
		return
	var saved_leaves_autumn: Material = load(leaves_autumn_path) as Material

	var specs: Array[Dictionary] = [
		{
			"species": "pine",
			"preset": "res://addons/cosmo_tree_gen/extra_presets/spruce.tres",
			"seeds": [101, 202, 303],
			"h_min": 0.84,
			"h_max": 1.05,
			"sink_depth": 0.14,
			"trunk_mat": null,
			"foliage_mat": null,
		},
		{
			"species": "oak",
			"preset": "res://addons/cosmo_tree_gen/presets/ash.tres",
			"seeds": [404, 505, 606],
			"h_min": 1.02,
			"h_max": 1.24,
			"sink_depth": 0.16,
			"trunk_mat": null,
			"foliage_mat": null,
		},
		{
			"species": "birch",
			"preset": "res://addons/cosmo_tree_gen/extra_presets/laurel.tres",
			"seeds": [707, 808, 909],
			"h_min": 1.38,
			"h_max": 1.62,
			"sink_depth": 0.14,
			"trunk_mat": saved_bark_birch,
			"foliage_mat": null,
		},
		{
			"species": "autumn",
			"preset": "res://addons/cosmo_tree_gen/presets/ash.tres",
			"seeds": [1111, 1212, 1313],
			"h_min": 0.96,
			"h_max": 1.18,
			"sink_depth": 0.16,
			"trunk_mat": null,
			"foliage_mat": saved_leaves_autumn,
		},
	]

	print("=== COSMO TREE GEN BATCH EXPORT ===")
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

			if spec["trunk_mat"] != null:
				tree.trunk_material = spec["trunk_mat"]
			if spec["foliage_mat"] != null:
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
