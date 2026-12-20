extends Node

const OUT_DIR: String = "res://assets/models/cosmo_trees"
const CATALOG_PATH: String = "res://assets/models/cosmo_trees/tree_catalog.json"
const WIND_DIR := Vector3(0.85, 0.0, 0.52)

const ImpostorGen := preload("res://addons/cosmo_tree_gen/core/impostor_gen.gd")
const LEAVES_SHADER := preload("res://addons/cosmo_tree_gen/shaders/leaves.gdshader")


func _ready() -> void:
	call_deferred("_bake_all")


func _bake_all() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod1_distance", 34.0)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod2_distance", 78.0)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod1_ratio", 0.42)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod2_ratio", 0.18)
	ProjectSettings.set_setting("cosmo_tree_gen/generator/lod_end_distance", 0.0)
	ProjectSettings.set_setting("cosmo_tree_gen/impostor/octahedral_frames", 8)
	ProjectSettings.set_setting("cosmo_tree_gen/impostor/octahedral_resolution", 512)

	# 1. Shared Appalachian PBR bark materials
	var wood_bark_tex := load("res://assets/textures/wood_bark.png") as Texture2D
	var wood_bark_nrm := load("res://assets/textures/wood_bark_normal.png") as Texture2D
	var beech_bark_tex := load(OUT_DIR + "/bark_beech.png") as Texture2D
	var beech_bark_nrm := load(OUT_DIR + "/bark_beech_normal.png") as Texture2D
	var birch_bark_tex := load(OUT_DIR + "/bark_birch.png") as Texture2D
	var dead_bark_tex := load(OUT_DIR + "/bark_dead.png") as Texture2D

	var bark_woodland := _make_bark_mat(wood_bark_tex, wood_bark_nrm, Color(0.68, 0.62, 0.56), 0.90, 0.92)
	var bark_beech := _make_bark_mat(beech_bark_tex, beech_bark_nrm, Color(0.88, 0.88, 0.86), 0.65, 0.84)
	var bark_birch := _make_bark_mat(birch_bark_tex, wood_bark_nrm, Color(0.92, 0.90, 0.86), 0.45, 0.86)
	var bark_dead := _make_bark_mat(dead_bark_tex, wood_bark_nrm, Color(0.82, 0.78, 0.72), 0.75, 0.95)

	var m_bark_woodland := _save_and_load_mat(bark_woodland, OUT_DIR + "/bark_woodland.tres")
	var m_bark_beech := _save_and_load_mat(bark_beech, OUT_DIR + "/bark_beech.tres")
	var m_bark_birch := _save_and_load_mat(bark_birch, OUT_DIR + "/bark_birch.tres")
	var m_bark_dead := _save_and_load_mat(bark_dead, OUT_DIR + "/bark_dead.tres")

	# 2. Shared dense summer Appalachian foliage materials (muted natural greens, zero neon)
	var m_leaves_oak := _save_and_load_mat(
		_make_leaf_mat(OUT_DIR + "/leaf_oak.png", Color(0.86, 0.90, 0.80, 1.0), Color(0.24, 0.34, 0.12), 0.34, 0.72),
		OUT_DIR + "/leaves_oak.tres"
	)
	var m_leaves_maple := _save_and_load_mat(
		_make_leaf_mat(OUT_DIR + "/leaf_maple.png", Color(0.88, 0.92, 0.78, 1.0), Color(0.28, 0.38, 0.13), 0.34, 0.72),
		OUT_DIR + "/leaves_maple.tres"
	)
	var m_leaves_beech := _save_and_load_mat(
		_make_leaf_mat(OUT_DIR + "/leaf_beech.png", Color(0.84, 0.90, 0.78, 1.0), Color(0.22, 0.33, 0.11), 0.34, 0.74),
		OUT_DIR + "/leaves_beech.tres"
	)
	var m_leaves_birch := _save_and_load_mat(
		_make_leaf_mat(OUT_DIR + "/leaf_birch.png", Color(0.92, 0.96, 0.80, 1.0), Color(0.30, 0.40, 0.15), 0.34, 0.68),
		OUT_DIR + "/leaves_birch.tres"
	)
	var m_leaves_hemlock := _save_and_load_mat(
		_make_leaf_mat(OUT_DIR + "/leaf_hemlock.png", Color(0.76, 0.84, 0.72, 1.0), Color(0.14, 0.24, 0.09), 0.34, 0.76),
		OUT_DIR + "/leaves_hemlock.tres"
	)

	if m_bark_woodland == null or m_bark_beech == null or m_bark_birch == null or m_bark_dead == null \
		or m_leaves_oak == null or m_leaves_maple == null or m_leaves_beech == null or m_leaves_birch == null or m_leaves_hemlock == null:
		push_error("Failed saving shared Appalachian materials")
		get_tree().quit(1)
		return

	var conical_curve := Curve.new()
	conical_curve.add_point(Vector2(0.0, 1.05))
	conical_curve.add_point(Vector2(0.45, 0.82))
	conical_curve.add_point(Vector2(0.85, 0.38))
	conical_curve.add_point(Vector2(1.0, 0.16))

	var broad_curve := Curve.new()
	broad_curve.add_point(Vector2(0.0, 0.92))
	broad_curve.add_point(Vector2(0.55, 1.12))
	broad_curve.add_point(Vector2(1.0, 0.64))

	var specs: Array[Dictionary] = [
		# --- LAYER 1: UPPER CANOPY (20-30m tall, 8.0-12.8m broad crowns, tall clear lower trunks) ---
		{"name": "oak_upper_0", "species": "oak", "layer": 1, "seed": 1001, "opacity": 0.78, "bake_imp": true,
			"h": 17.5, "rb": 0.48, "rt": 0.13, "lean": 0.55, "wobble": 0.34, "flare": 0.88, "roots": 5, "qual": 1,
			"l0": {"count": 9, "start": 0.54, "end": 0.96, "angle": 54.0, "len": 0.23, "rad": 0.58, "seg": 3, "gnarl": 0.38, "up": 0.28, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.20, "end": 1.0, "angle": 48.0, "len": 0.44, "rad": 0.52, "seg": 2, "gnarl": 0.32, "up": 0.18},
			"fol": {"count": 10, "start": 0.08, "size": 2.35, "ang": 48.0, "grav": 0.08}, "tmat": m_bark_woodland, "fmat": m_leaves_oak},
		{"name": "oak_upper_1", "species": "oak", "layer": 1, "seed": 1002, "opacity": 0.78, "bake_imp": true,
			"h": 19.2, "rb": 0.52, "rt": 0.14, "lean": 0.78, "wobble": 0.32, "flare": 0.92, "roots": 5, "qual": 1,
			"l0": {"count": 9, "start": 0.56, "end": 0.97, "angle": 56.0, "len": 0.22, "rad": 0.56, "seg": 3, "gnarl": 0.42, "up": 0.24, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.18, "end": 1.0, "angle": 48.0, "len": 0.42, "rad": 0.50, "seg": 2, "gnarl": 0.34, "up": 0.16},
			"fol": {"count": 10, "start": 0.08, "size": 2.45, "ang": 50.0, "grav": 0.10}, "tmat": m_bark_woodland, "fmat": m_leaves_oak},
		{"name": "oak_upper_2", "species": "oak", "layer": 1, "seed": 1003, "opacity": 0.76, "bake_imp": true,
			"h": 16.4, "rb": 0.45, "rt": 0.12, "lean": 0.45, "wobble": 0.38, "flare": 0.80, "roots": 5, "qual": 1,
			"l0": {"count": 8, "start": 0.52, "end": 0.96, "angle": 52.0, "len": 0.24, "rad": 0.56, "seg": 3, "gnarl": 0.36, "up": 0.30, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.22, "end": 1.0, "angle": 48.0, "len": 0.44, "rad": 0.52, "seg": 2, "gnarl": 0.30, "up": 0.18},
			"fol": {"count": 10, "start": 0.08, "size": 2.30, "ang": 46.0, "grav": 0.06}, "tmat": m_bark_woodland, "fmat": m_leaves_oak},

		{"name": "maple_upper_0", "species": "maple", "layer": 1, "seed": 2001, "opacity": 0.80, "bake_imp": true,
			"h": 17.2, "rb": 0.44, "rt": 0.12, "lean": 0.48, "wobble": 0.26, "flare": 0.78, "roots": 5, "qual": 1,
			"l0": {"count": 9, "start": 0.50, "end": 0.97, "angle": 46.0, "len": 0.22, "rad": 0.54, "seg": 3, "gnarl": 0.30, "up": 0.32, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.20, "end": 1.0, "angle": 44.0, "len": 0.42, "rad": 0.50, "seg": 2, "gnarl": 0.26, "up": 0.24},
			"fol": {"count": 10, "start": 0.08, "size": 2.25, "ang": 48.0, "grav": 0.08}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},
		{"name": "maple_upper_1", "species": "maple", "layer": 1, "seed": 2002, "opacity": 0.80, "bake_imp": true,
			"h": 18.8, "rb": 0.47, "rt": 0.13, "lean": 0.62, "wobble": 0.30, "flare": 0.84, "roots": 5, "qual": 1,
			"l0": {"count": 9, "start": 0.52, "end": 0.98, "angle": 48.0, "len": 0.23, "rad": 0.54, "seg": 3, "gnarl": 0.32, "up": 0.28, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.18, "end": 1.0, "angle": 46.0, "len": 0.43, "rad": 0.50, "seg": 2, "gnarl": 0.28, "up": 0.20},
			"fol": {"count": 10, "start": 0.08, "size": 2.35, "ang": 48.0, "grav": 0.10}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},
		{"name": "maple_upper_2", "species": "maple", "layer": 1, "seed": 2003, "opacity": 0.78, "bake_imp": true,
			"h": 16.0, "rb": 0.41, "rt": 0.11, "lean": 0.38, "wobble": 0.28, "flare": 0.72, "roots": 4, "qual": 1,
			"l0": {"count": 8, "start": 0.48, "end": 0.96, "angle": 50.0, "len": 0.23, "rad": 0.54, "seg": 3, "gnarl": 0.30, "up": 0.26, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.20, "end": 1.0, "angle": 44.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.26, "up": 0.22},
			"fol": {"count": 9, "start": 0.08, "size": 2.20, "ang": 46.0, "grav": 0.08}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},

		{"name": "beech_upper_0", "species": "beech", "layer": 1, "seed": 3001, "opacity": 0.84, "bake_imp": true,
			"h": 17.8, "rb": 0.45, "rt": 0.12, "lean": 0.42, "wobble": 0.22, "flare": 0.92, "roots": 6, "qual": 1,
			"l0": {"count": 8, "start": 0.48, "end": 0.96, "angle": 64.0, "len": 0.23, "rad": 0.56, "seg": 3, "gnarl": 0.30, "up": 0.08, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.18, "end": 1.0, "angle": 52.0, "len": 0.43, "rad": 0.50, "seg": 2, "gnarl": 0.26, "up": 0.06},
			"fol": {"count": 10, "start": 0.08, "size": 2.30, "ang": 56.0, "grav": 0.12}, "tmat": m_bark_beech, "fmat": m_leaves_beech},
		{"name": "beech_upper_1", "species": "beech", "layer": 1, "seed": 3002, "opacity": 0.84, "bake_imp": true,
			"h": 19.0, "rb": 0.49, "rt": 0.13, "lean": 0.52, "wobble": 0.24, "flare": 0.96, "roots": 6, "qual": 1,
			"l0": {"count": 9, "start": 0.50, "end": 0.96, "angle": 62.0, "len": 0.22, "rad": 0.56, "seg": 3, "gnarl": 0.32, "up": 0.10, "term": true, "curve": broad_curve},
			"l1": {"count": 6, "start": 0.18, "end": 1.0, "angle": 50.0, "len": 0.42, "rad": 0.50, "seg": 2, "gnarl": 0.24, "up": 0.08},
			"fol": {"count": 10, "start": 0.08, "size": 2.35, "ang": 56.0, "grav": 0.12}, "tmat": m_bark_beech, "fmat": m_leaves_beech},

		{"name": "hemlock_upper_0", "species": "hemlock", "layer": 1, "seed": 4001, "opacity": 0.86, "bake_imp": true,
			"h": 21.0, "rb": 0.42, "rt": 0.06, "lean": 0.36, "wobble": 0.18, "flare": 0.72, "roots": 5, "qual": 1,
			"l0": {"count": 16, "start": 0.32, "end": 0.98, "angle": 78.0, "len": 0.19, "rad": 0.42, "seg": 2, "gnarl": 0.18, "up": -0.35, "term": true, "curve": conical_curve},
			"l1": {"count": 4, "start": 0.24, "end": 1.0, "angle": 52.0, "len": 0.38, "rad": 0.46, "seg": 2, "gnarl": 0.16, "up": -0.24},
			"fol": {"count": 8, "start": 0.08, "size": 2.05, "ang": 62.0, "grav": 0.35}, "tmat": m_bark_woodland, "fmat": m_leaves_hemlock},
		{"name": "hemlock_upper_1", "species": "hemlock", "layer": 1, "seed": 4002, "opacity": 0.86, "bake_imp": true,
			"h": 22.8, "rb": 0.46, "rt": 0.06, "lean": 0.48, "wobble": 0.20, "flare": 0.78, "roots": 5, "qual": 1,
			"l0": {"count": 17, "start": 0.34, "end": 0.98, "angle": 80.0, "len": 0.18, "rad": 0.42, "seg": 2, "gnarl": 0.20, "up": -0.38, "term": true, "curve": conical_curve},
			"l1": {"count": 4, "start": 0.22, "end": 1.0, "angle": 50.0, "len": 0.36, "rad": 0.46, "seg": 2, "gnarl": 0.16, "up": -0.26},
			"fol": {"count": 8, "start": 0.08, "size": 2.15, "ang": 64.0, "grav": 0.38}, "tmat": m_bark_woodland, "fmat": m_leaves_hemlock},

		# --- LAYER 2: SECONDARY CANOPY (10-20m tall, 5.5-9.5m crowns) + DEAD/BROKEN/LEANING ---
		{"name": "maple_mid_0", "species": "maple", "layer": 2, "seed": 5001, "opacity": 0.76, "bake_imp": true,
			"h": 10.6, "rb": 0.25, "rt": 0.07, "lean": 0.55, "wobble": 0.28, "flare": 0.55, "roots": 4, "qual": 1,
			"l0": {"count": 7, "start": 0.44, "end": 0.96, "angle": 50.0, "len": 0.23, "rad": 0.54, "seg": 2, "gnarl": 0.30, "up": 0.26, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 46.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.26, "up": 0.20},
			"fol": {"count": 9, "start": 0.08, "size": 1.85, "ang": 48.0, "grav": 0.10}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},
		{"name": "maple_mid_1", "species": "maple", "layer": 2, "seed": 5002, "opacity": 0.76, "bake_imp": true,
			"h": 12.6, "rb": 0.29, "rt": 0.08, "lean": 0.70, "wobble": 0.32, "flare": 0.62, "roots": 4, "qual": 1,
			"l0": {"count": 8, "start": 0.46, "end": 0.96, "angle": 52.0, "len": 0.23, "rad": 0.54, "seg": 2, "gnarl": 0.32, "up": 0.24, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 46.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.26, "up": 0.18},
			"fol": {"count": 9, "start": 0.08, "size": 1.95, "ang": 50.0, "grav": 0.10}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},

		{"name": "beech_mid_0", "species": "beech", "layer": 2, "seed": 5101, "opacity": 0.82, "bake_imp": true,
			"h": 9.8, "rb": 0.24, "rt": 0.07, "lean": 0.45, "wobble": 0.24, "flare": 0.64, "roots": 4, "qual": 1,
			"l0": {"count": 7, "start": 0.40, "end": 0.96, "angle": 64.0, "len": 0.24, "rad": 0.56, "seg": 2, "gnarl": 0.28, "up": 0.06, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 52.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.24, "up": 0.06},
			"fol": {"count": 9, "start": 0.08, "size": 1.85, "ang": 56.0, "grav": 0.12}, "tmat": m_bark_beech, "fmat": m_leaves_beech},
		{"name": "beech_mid_1", "species": "beech", "layer": 2, "seed": 5102, "opacity": 0.82, "bake_imp": true,
			"h": 11.8, "rb": 0.27, "rt": 0.08, "lean": 0.62, "wobble": 0.26, "flare": 0.68, "roots": 5, "qual": 1,
			"l0": {"count": 8, "start": 0.42, "end": 0.96, "angle": 62.0, "len": 0.24, "rad": 0.56, "seg": 2, "gnarl": 0.30, "up": 0.08, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 52.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.24, "up": 0.06},
			"fol": {"count": 9, "start": 0.08, "size": 1.95, "ang": 56.0, "grav": 0.12}, "tmat": m_bark_beech, "fmat": m_leaves_beech},

		{"name": "birch_mid_0", "species": "birch", "layer": 2, "seed": 5201, "opacity": 0.66, "bake_imp": true,
			"h": 11.6, "rb": 0.21, "rt": 0.06, "lean": 1.05, "wobble": 0.36, "flare": 0.42, "roots": 3, "qual": 1,
			"l0": {"count": 8, "start": 0.46, "end": 0.97, "angle": 46.0, "len": 0.21, "rad": 0.50, "seg": 2, "gnarl": 0.36, "up": 0.24, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.22, "end": 1.0, "angle": 44.0, "len": 0.40, "rad": 0.46, "seg": 2, "gnarl": 0.30, "up": 0.16},
			"fol": {"count": 8, "start": 0.10, "size": 1.75, "ang": 48.0, "grav": 0.18}, "tmat": m_bark_birch, "fmat": m_leaves_birch},
		{"name": "birch_mid_1", "species": "birch", "layer": 2, "seed": 5202, "opacity": 0.66, "bake_imp": true,
			"h": 13.6, "rb": 0.24, "rt": 0.07, "lean": 1.35, "wobble": 0.42, "flare": 0.46, "roots": 3, "qual": 1,
			"l0": {"count": 8, "start": 0.48, "end": 0.97, "angle": 44.0, "len": 0.20, "rad": 0.50, "seg": 2, "gnarl": 0.38, "up": 0.26, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.22, "end": 1.0, "angle": 42.0, "len": 0.40, "rad": 0.46, "seg": 2, "gnarl": 0.28, "up": 0.18},
			"fol": {"count": 8, "start": 0.10, "size": 1.85, "ang": 48.0, "grav": 0.20}, "tmat": m_bark_birch, "fmat": m_leaves_birch},

		{"name": "oak_mid_0", "species": "oak", "layer": 2, "seed": 5301, "opacity": 0.74, "bake_imp": true,
			"h": 12.2, "rb": 0.30, "rt": 0.09, "lean": 0.62, "wobble": 0.32, "flare": 0.65, "roots": 4, "qual": 1,
			"l0": {"count": 8, "start": 0.46, "end": 0.96, "angle": 54.0, "len": 0.23, "rad": 0.54, "seg": 2, "gnarl": 0.36, "up": 0.24, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 50.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.30, "up": 0.18},
			"fol": {"count": 9, "start": 0.08, "size": 1.95, "ang": 48.0, "grav": 0.08}, "tmat": m_bark_woodland, "fmat": m_leaves_oak},

		{"name": "dead_snag_0", "species": "dead", "layer": 2, "seed": 6001, "opacity": 0.0, "bake_imp": true,
			"h": 14.5, "rb": 0.30, "rt": 0.09, "lean": 1.15, "wobble": 0.45, "flare": 0.68, "roots": 4, "qual": 1,
			"l0": {"count": 6, "start": 0.44, "end": 0.96, "angle": 58.0, "len": 0.26, "rad": 0.50, "seg": 2, "gnarl": 0.52, "up": -0.10, "broken": 0.72, "term": false},
			"fol": {"none": true}, "tmat": m_bark_dead, "fmat": m_leaves_oak},
		{"name": "dead_snag_1", "species": "dead", "layer": 2, "seed": 6002, "opacity": 0.0, "bake_imp": true,
			"h": 17.8, "rb": 0.34, "rt": 0.08, "lean": 1.55, "wobble": 0.52, "flare": 0.72, "roots": 4, "qual": 1,
			"l0": {"count": 7, "start": 0.48, "end": 0.96, "angle": 62.0, "len": 0.25, "rad": 0.48, "seg": 2, "gnarl": 0.58, "up": -0.15, "broken": 0.78, "term": false},
			"fol": {"none": true}, "tmat": m_bark_dead, "fmat": m_leaves_oak},
		{"name": "broken_trunk_0", "species": "dead", "layer": 2, "seed": 6101, "opacity": 0.0, "bake_imp": true,
			"h": 7.6, "rb": 0.36, "rt": 0.22, "lean": 0.85, "wobble": 0.22, "flare": 0.80, "roots": 4, "qual": 1,
			"l0": {"count": 3, "start": 0.52, "end": 0.94, "angle": 64.0, "len": 0.22, "rad": 0.42, "seg": 2, "gnarl": 0.45, "up": -0.25, "broken": 0.95, "term": false},
			"fol": {"none": true}, "tmat": m_bark_dead, "fmat": m_leaves_oak},

		{"name": "leaning_tree_0", "species": "leaning", "layer": 2, "seed": 6201, "opacity": 0.72, "bake_imp": true,
			"h": 12.8, "rb": 0.28, "rt": 0.09, "lean": 2.95, "wobble": 0.50, "flare": 0.72, "roots": 5, "qual": 1,
			"l0": {"count": 7, "start": 0.48, "end": 0.96, "angle": 48.0, "len": 0.22, "rad": 0.52, "seg": 2, "gnarl": 0.38, "up": 0.34, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 46.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.28, "up": 0.26},
			"fol": {"count": 9, "start": 0.08, "size": 1.85, "ang": 48.0, "grav": 0.10}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},
		{"name": "leaning_tree_1", "species": "leaning", "layer": 2, "seed": 6202, "opacity": 0.72, "bake_imp": true,
			"h": 14.5, "rb": 0.31, "rt": 0.10, "lean": 3.25, "wobble": 0.48, "flare": 0.76, "roots": 5, "qual": 1,
			"l0": {"count": 7, "start": 0.50, "end": 0.96, "angle": 52.0, "len": 0.22, "rad": 0.52, "seg": 2, "gnarl": 0.42, "up": 0.32, "term": true, "curve": broad_curve},
			"l1": {"count": 5, "start": 0.20, "end": 1.0, "angle": 46.0, "len": 0.42, "rad": 0.48, "seg": 2, "gnarl": 0.28, "up": 0.24},
			"fol": {"count": 9, "start": 0.08, "size": 1.95, "ang": 50.0, "grav": 0.10}, "tmat": m_bark_woodland, "fmat": m_leaves_oak},

		# --- LAYER 3: YOUNG TREES & SAPLINGS (base 5.0-7.5m, scaled 0.45-1.35 -> 2-10m) ---
		{"name": "sapling_maple_0", "species": "sapling", "layer": 3, "seed": 7001, "opacity": 0.45, "bake_imp": false,
			"h": 4.8, "rb": 0.08, "rt": 0.022, "lean": 0.28, "wobble": 0.20, "flare": 0.28, "roots": 0, "qual": 1,
			"l0": {"count": 6, "start": 0.34, "end": 0.96, "angle": 46.0, "len": 0.26, "rad": 0.48, "seg": 2, "gnarl": 0.24, "up": 0.24, "term": true, "curve": broad_curve},
			"fol": {"count": 7, "start": 0.16, "size": 1.15, "ang": 48.0, "grav": 0.08}, "tmat": m_bark_woodland, "fmat": m_leaves_maple},
		{"name": "sapling_beech_0", "species": "sapling", "layer": 3, "seed": 7002, "opacity": 0.50, "bake_imp": false,
			"h": 4.4, "rb": 0.07, "rt": 0.020, "lean": 0.24, "wobble": 0.18, "flare": 0.26, "roots": 0, "qual": 1,
			"l0": {"count": 6, "start": 0.30, "end": 0.96, "angle": 60.0, "len": 0.27, "rad": 0.48, "seg": 2, "gnarl": 0.22, "up": 0.06, "term": true, "curve": broad_curve},
			"fol": {"count": 7, "start": 0.14, "size": 1.12, "ang": 56.0, "grav": 0.10}, "tmat": m_bark_beech, "fmat": m_leaves_beech},
		{"name": "sapling_birch_0", "species": "sapling", "layer": 3, "seed": 7003, "opacity": 0.40, "bake_imp": false,
			"h": 5.2, "rb": 0.07, "rt": 0.018, "lean": 0.52, "wobble": 0.28, "flare": 0.22, "roots": 0, "qual": 1,
			"l0": {"count": 6, "start": 0.36, "end": 0.97, "angle": 44.0, "len": 0.24, "rad": 0.46, "seg": 2, "gnarl": 0.28, "up": 0.20, "term": true, "curve": broad_curve},
			"fol": {"count": 6, "start": 0.18, "size": 1.05, "ang": 48.0, "grav": 0.16}, "tmat": m_bark_birch, "fmat": m_leaves_birch},
		{"name": "sapling_hemlock_0", "species": "sapling", "layer": 3, "seed": 7004, "opacity": 0.55, "bake_imp": false,
			"h": 4.4, "rb": 0.08, "rt": 0.018, "lean": 0.18, "wobble": 0.12, "flare": 0.26, "roots": 0, "qual": 1,
			"l0": {"count": 10, "start": 0.22, "end": 0.97, "angle": 74.0, "len": 0.24, "rad": 0.40, "seg": 2, "gnarl": 0.14, "up": -0.32, "term": true, "curve": conical_curve},
			"fol": {"count": 6, "start": 0.12, "size": 1.05, "ang": 62.0, "grav": 0.34}, "tmat": m_bark_woodland, "fmat": m_leaves_hemlock},
	]

	print("=== BAKING %d APPALACHIAN COSMO TREES + OCTAHEDRAL IMPOSTORS ===" % specs.size())
	var catalog: Dictionary = {}
	var total_saved: int = 0

	for spec: Dictionary in specs:
		var t_name: String = String(spec["name"])
		var t0 := Time.get_ticks_usec()
		var tree := CosmoTreeGen.new()
		tree.auto_generate = false
		tree.noise_seed = int(spec["seed"])
		tree.generate_lod = true
		tree.combine_trunk_and_foliage = true
		tree.lod_trunk_share = 0.24
		tree.trunk_material = spec["tmat"]
		tree.foliage_material = spec["fmat"]

		var tp := CosmoTrunkParams.new()
		tp.quality = int(spec["qual"])
		tp.amount = 1
		tp.height = float(spec["h"])
		tp.radius_bottom = float(spec["rb"])
		tp.radius_top = float(spec["rt"])
		tp.lean = float(spec["lean"])
		tp.wobble = float(spec["wobble"])
		tp.flare = float(spec["flare"])
		tp.flare_height = 0.14
		tp.flare_lobes = 0.72
		tp.sink_depth = 0.50
		var n_roots: int = int(spec["roots"])
		if n_roots > 0:
			var r_lvl := CosmoBranchLevel.new()
			r_lvl.count = n_roots
			r_lvl.start = 0.015
			r_lvl.end = 0.045
			r_lvl.angle = 82.0
			r_lvl.length = 0.095 if float(spec["h"]) > 18.0 else 0.085
			r_lvl.radius = 0.42
			r_lvl.segments = 2
			r_lvl.gnarl = 0.36
			r_lvl.up_force = -0.88
			tp.roots = r_lvl
		tree.trunk_params = tp

		var levels: Array[CosmoBranchLevel] = []
		if spec.has("l0"):
			var d0: Dictionary = spec["l0"]
			levels.append(_make_branch_level(d0))
		if spec.has("l1"):
			var d1: Dictionary = spec["l1"]
			levels.append(_make_branch_level(d1))
		tree.branch_levels = levels

		var fp := CosmoFoliageParams.new()
		var fdict: Dictionary = spec["fol"]
		if bool(fdict.get("none", false)):
			fp.type = CosmoFoliageParams.Type.NONE
		else:
			fp.type = CosmoFoliageParams.Type.LEAVES
			fp.leaf_count = int(fdict["count"])
			fp.leaf_start = float(fdict["start"])
			fp.leaf_size = float(fdict["size"])
			fp.leaf_size_variance = 0.24
			fp.leaf_angle = float(fdict["ang"])
			fp.leaf_gravity = float(fdict["grav"])
			fp.leaf_double = true
			fp.leaf_tip = true
			fp.leaf_canopy_normals = 0.88
			fp.leaf_inner_ao = 0.22
		tree.foliage_params = fp

		add_child(tree)
		tree.generate()

		var out_root := Node3D.new()
		out_root.name = t_name
		var meshes: Array[MeshInstance3D] = tree.get_meshes()
		var lod0_aabb := AABB()
		var lod_tris: Dictionary = {}
		for mi: MeshInstance3D in meshes:
			var dup_mi := mi.duplicate() as MeshInstance3D
			dup_mi.name = mi.name
			out_root.add_child(dup_mi)
			dup_mi.owner = out_root
			var tris: int = _count_mesh_tris(dup_mi.mesh)
			lod_tris[mi.name] = tris
			if mi.name.ends_with("_LOD0") or mi.name == "CosmoTree":
				lod0_aabb = lod0_aabb.merge(dup_mi.get_aabb())

		var has_imp: bool = false
		if bool(spec["bake_imp"]):
			var imp: MeshInstance3D = await ImpostorGen.bake(tree, ImpostorGen.Type.OCTAHEDRAL)
			if imp != null and imp.mesh != null:
				imp.name = "Impostor_LOD3"
				out_root.add_child(imp)
				imp.owner = out_root
				has_imp = true
			else:
				push_warning("Impostor bake returned null for " + t_name)

		var packed := PackedScene.new()
		var pack_err := packed.pack(out_root)
		if pack_err != OK:
			push_error("Failed packing %s: %s" % [t_name, error_string(pack_err)])
			get_tree().quit(1)
			return

		var out_path := "%s/%s.scn" % [OUT_DIR, t_name]
		var save_err := ResourceSaver.save(packed, out_path)
		if save_err != OK:
			push_error("Failed saving %s: %s" % [out_path, error_string(save_err)])
			get_tree().quit(1)
			return

		var crown_w: float = maxf(lod0_aabb.size.x, lod0_aabb.size.z)
		var height_m: float = lod0_aabb.end.y
		var gen_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		catalog[t_name] = {
			"path": out_path,
			"species": String(spec["species"]),
			"layer": int(spec["layer"]),
			"height": snappedf(height_m, 0.01),
			"crown_width": snappedf(crown_w, 0.01),
			"crown_radius": snappedf(crown_w * 0.5, 0.01),
			"trunk_radius": snappedf(float(spec["rb"]), 0.01),
			"opacity": float(spec["opacity"]),
			"has_impostor": has_imp,
			"lod_tris": lod_tris,
		}
		print("[OK] %s.scn | h=%.2fm crown=%.2fm r=%.2fm imp=%s | %.1fms | tris=%s" % [
			t_name, height_m, crown_w, crown_w * 0.5, str(has_imp), gen_ms, str(lod_tris)
		])
		total_saved += 1

		remove_child(tree)
		tree.free()
		out_root.free()

	var f := FileAccess.open(CATALOG_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Failed writing " + CATALOG_PATH)
		get_tree().quit(1)
		return
	f.store_string(JSON.stringify(catalog, "\t"))
	f.close()
	print("=== BAKED %d TREES & SAVED %s ===" % [total_saved, CATALOG_PATH])
	get_tree().quit(0)


func _make_branch_level(d: Dictionary) -> CosmoBranchLevel:
	var lvl := CosmoBranchLevel.new()
	lvl.count = int(d["count"])
	lvl.start = float(d["start"])
	lvl.end = float(d["end"])
	lvl.angle = float(d["angle"])
	lvl.length = float(d["len"])
	lvl.radius = float(d["rad"])
	lvl.segments = int(d["seg"])
	lvl.gnarl = float(d["gnarl"])
	lvl.up_force = float(d["up"])
	lvl.terminal = bool(d.get("term", false))
	lvl.broken_chance = float(d.get("broken", 0.0))
	if d.has("curve"):
		lvl.length_curve = d["curve"]
	return lvl


func _make_bark_mat(alb: Texture2D, nrm: Texture2D, tint: Color, nrm_scale: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.albedo_color = tint
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = nrm_scale
	m.roughness = rough
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _make_leaf_mat(tex_path: String, tint: Color, back_col: Color, scissor: float, ao_affect: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LEAVES_SHADER
	m.set_shader_parameter("albedo_texture", load(tex_path) as Texture2D)
	m.set_shader_parameter("albedo", tint)
	m.set_shader_parameter("alpha_scissor_threshold", scissor)
	m.set_shader_parameter("backlight", back_col)
	m.set_shader_parameter("ao_light_affect", ao_affect)
	m.set_shader_parameter("wind_direction", WIND_DIR)
	m.set_shader_parameter("wind_strength", 0.07)
	m.set_shader_parameter("wind_speed", 0.95)
	m.set_shader_parameter("wind_phase_scale", 1.6)
	return m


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
