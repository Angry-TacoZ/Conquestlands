extends Node

signal settings_changed()

const SETTINGS_PATH: String = "user://graphics_settings.cfg"

const QUALITY_LOW: int = 0
const QUALITY_MEDIUM: int = 1
const QUALITY_HIGH: int = 2
const PRESET_CUSTOM: int = 3

const QUALITY_LABELS: Array[String] = ["Low", "Medium", "High"]
const PRESET_LABELS: Array[String] = ["Low", "Medium", "High", "Custom"]

const TECHNIQUES: Array[Dictionary] = [
	{"id": "shadows", "label": "Shadows", "desc": "Sun shadow resolution, splits, range & casters"},
	{"id": "ssao", "label": "Ambient Occlusion (SSAO)", "desc": "Contact shadows under trees, rocks & props"},
	{"id": "ssil", "label": "Indirect Lighting (SSIL)", "desc": "Screen-space bounce light in forest shade"},
	{"id": "aa", "label": "Anti-Aliasing", "desc": "Off (Low), FXAA (Medium), 2x MSAA (High)"},
	{"id": "forest_lod", "label": "Forest LOD & Distance", "desc": "Tree LOD/impostor swap & understory distance"},
	{"id": "clutter", "label": "Ground Clutter & Wind", "desc": "Grass, fern & flower density, distance & sway"},
	{"id": "water", "label": "Water Shaders", "desc": "Refraction, underwater caustics, reflections & foam"},
	{"id": "sky_clouds", "label": "Sky & Clouds", "desc": "Cumulus self-shadowing & high cirrus cloud layer"},
	{"id": "terrain", "label": "Terrain Detail", "desc": "Terrain3D macro variation, dual scaling & shadows"},
	{"id": "post_fx", "label": "Post-Processing & Fog", "desc": "Bloom/glow & atmospheric aerial perspective"},
]

var settings: Dictionary = {}


func _ready() -> void:
	_init_defaults()
	load_settings()
	call_deferred("apply_global_render_settings")


func _init_defaults() -> void:
	settings.clear()
	for tech: Dictionary in TECHNIQUES:
		settings[String(tech["id"])] = QUALITY_HIGH


func load_settings() -> void:
	_init_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for tech: Dictionary in TECHNIQUES:
			var tid: String = String(tech["id"])
			var raw: Variant = cfg.get_value("graphics", tid, QUALITY_HIGH)
			settings[tid] = clampi(int(raw), QUALITY_LOW, QUALITY_HIGH)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for tech: Dictionary in TECHNIQUES:
		var tid: String = String(tech["id"])
		cfg.set_value("graphics", tid, clampi(int(settings.get(tid, QUALITY_HIGH)), QUALITY_LOW, QUALITY_HIGH))
	cfg.save(SETTINGS_PATH)


func get_setting(key: String) -> int:
	return clampi(int(settings.get(key, QUALITY_HIGH)), QUALITY_LOW, QUALITY_HIGH)


func get_overall_preset() -> int:
	var first_val: int = -1
	for tech: Dictionary in TECHNIQUES:
		var v: int = get_setting(String(tech["id"]))
		if first_val == -1:
			first_val = v
		elif v != first_val:
			return PRESET_CUSTOM
	return first_val if first_val >= 0 else QUALITY_HIGH


func set_setting(key: String, level: int, save: bool = true) -> void:
	if not settings.has(key):
		return
	var clamped: int = clampi(level, QUALITY_LOW, QUALITY_HIGH)
	settings[key] = clamped
	apply_global_render_settings()
	if save:
		save_settings()
	settings_changed.emit()


func apply_preset(preset_level: int, save: bool = true) -> void:
	var clamped: int = clampi(preset_level, QUALITY_LOW, QUALITY_HIGH)
	for tech: Dictionary in TECHNIQUES:
		settings[String(tech["id"])] = clamped
	apply_global_render_settings()
	if save:
		save_settings()
	settings_changed.emit()


func apply_global_render_settings(vp: Viewport = null) -> void:
	var target_vp: Viewport = vp if vp != null else get_viewport()

	# 1. Anti-Aliasing
	if target_vp != null:
		match get_setting("aa"):
			QUALITY_LOW:
				target_vp.msaa_3d = Viewport.MSAA_DISABLED
				target_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			QUALITY_MEDIUM:
				target_vp.msaa_3d = Viewport.MSAA_DISABLED
				target_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			_:
				target_vp.msaa_3d = Viewport.MSAA_2X
				target_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

	# 2. Directional Shadow Atlas & Soft Shadow Filter
	match get_setting("shadows"):
		QUALITY_LOW:
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		QUALITY_MEDIUM:
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		_:
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)

	# 3. SSAO Quality
	match get_setting("ssao"):
		QUALITY_MEDIUM:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 1, 40.0, 180.0)
		QUALITY_HIGH:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)

	# 4. SSIL Quality
	match get_setting("ssil"):
		QUALITY_MEDIUM:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_VERY_LOW, true, 0.5, 2, 40.0, 180.0)
		QUALITY_HIGH:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
