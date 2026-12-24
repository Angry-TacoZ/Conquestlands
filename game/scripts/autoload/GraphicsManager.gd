extends Node

signal settings_changed()

const SETTINGS_PATH: String = "user://graphics_settings.cfg"

const QUALITY_LOW: int = 0
const QUALITY_MEDIUM: int = 1
const QUALITY_HIGH: int = 2
const PRESET_CUSTOM: int = 3

const QUALITY_LABELS: Array[String] = ["Low", "Medium", "High"]
const PRESET_LABELS: Array[String] = ["Low", "Medium", "High", "Custom"]

const DISPLAY_MODE_WINDOWED: int = 0
const DISPLAY_MODE_BORDERLESS: int = 1
const DISPLAY_MODE_FULLSCREEN: int = 2
const DISPLAY_MODE_LABELS: Array[String] = ["Windowed", "Borderless", "Fullscreen"]

const RESOLUTIONS: Array[Dictionary] = [
	{"id": "1280x720", "label": "1280 × 720 (720p)", "size": Vector2i(1280, 720)},
	{"id": "1600x900", "label": "1600 × 900 (900p)", "size": Vector2i(1600, 900)},
	{"id": "1920x1080", "label": "1920 × 1080 (1080p)", "size": Vector2i(1920, 1080)},
	{"id": "2560x1440", "label": "2560 × 1440 (1440p)", "size": Vector2i(2560, 1440)},
	{"id": "3840x2160", "label": "3840 × 2160 (4K)", "size": Vector2i(3840, 2160)},
]

const TECHNIQUES: Array[Dictionary] = [
	{"id": "textures", "label": "Texture Quality", "desc": "Mipmap detail and anisotropic filtering (Off / 4x / 16x)"},
	{"id": "shadows", "label": "Shadows", "desc": "Sun shadow resolution, splits, range & casters"},
	{"id": "ssao", "label": "Ambient Occlusion (SSAO)", "desc": "Contact shadows under trees, rocks & props"},
	{"id": "ssil", "label": "Indirect Lighting (SSIL)", "desc": "Screen-space bounce light in forest shade"},
	{"id": "aa", "label": "Anti-Aliasing", "desc": "Off (Low), FXAA (Medium), 2x MSAA + FXAA (High)"},
	{"id": "forest_lod", "label": "Forest LOD & Distance", "desc": "Tree LOD/impostor swap & understory distance"},
	{"id": "clutter", "label": "Ground Clutter", "desc": "Full close-up grass on all tiers; scales draw distance, pebbles & bump detail"},
	{"id": "wind", "label": "Foliage Wind", "desc": "Grass, fern, wildflower & tree canopy wind sway and flutter"},
	{"id": "water", "label": "Water Shaders", "desc": "Refraction, underwater caustics, reflections & foam"},
	{"id": "sky_clouds", "label": "Sky & Clouds", "desc": "Cumulus self-shadowing & high cirrus cloud layer"},
	{"id": "terrain", "label": "Terrain Detail", "desc": "Slope projection, material blending, cavity AO and texture detail"},
	{"id": "post_fx", "label": "Post-Processing & Fog", "desc": "HDR glow, aerial perspective and drifting valley mist on High"},
]

var settings: Dictionary = {}
var resolution_id: String = "1280x720"
var display_mode: int = DISPLAY_MODE_WINDOWED


func _ready() -> void:
	_init_defaults()
	load_settings()
	call_deferred("apply_global_render_settings")


func _init_defaults() -> void:
	settings.clear()
	for tech: Dictionary in TECHNIQUES:
		settings[String(tech["id"])] = QUALITY_HIGH
	resolution_id = "1280x720"
	display_mode = DISPLAY_MODE_WINDOWED


func load_settings() -> void:
	_init_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for tech: Dictionary in TECHNIQUES:
			var tid: String = String(tech["id"])
			var raw: Variant = cfg.get_value("graphics", tid, QUALITY_HIGH)
			settings[tid] = clampi(int(raw), QUALITY_LOW, QUALITY_HIGH)
		var saved_res: String = String(cfg.get_value("display", "resolution", "1280x720"))
		resolution_id = saved_res if _find_resolution_index(saved_res) >= 0 else "1280x720"
		display_mode = clampi(int(cfg.get_value("display", "display_mode", DISPLAY_MODE_WINDOWED)), DISPLAY_MODE_WINDOWED, DISPLAY_MODE_FULLSCREEN)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for tech: Dictionary in TECHNIQUES:
		var tid: String = String(tech["id"])
		cfg.set_value("graphics", tid, clampi(int(settings.get(tid, QUALITY_HIGH)), QUALITY_LOW, QUALITY_HIGH))
	cfg.set_value("display", "resolution", resolution_id)
	cfg.set_value("display", "display_mode", clampi(display_mode, DISPLAY_MODE_WINDOWED, DISPLAY_MODE_FULLSCREEN))
	cfg.save(SETTINGS_PATH)


func _find_resolution_index(res_id: String) -> int:
	for i in range(RESOLUTIONS.size()):
		if String(RESOLUTIONS[i]["id"]) == res_id:
			return i
	return -1


func get_resolution_index() -> int:
	var idx: int = _find_resolution_index(resolution_id)
	return idx if idx >= 0 else 0


func get_resolution_size() -> Vector2i:
	return RESOLUTIONS[get_resolution_index()]["size"] as Vector2i


func set_resolution(res_id: String, save: bool = true) -> void:
	if _find_resolution_index(res_id) < 0:
		return
	resolution_id = res_id
	apply_display_settings()
	if save:
		save_settings()
	settings_changed.emit()


func set_display_mode(mode: int, save: bool = true) -> void:
	display_mode = clampi(mode, DISPLAY_MODE_WINDOWED, DISPLAY_MODE_FULLSCREEN)
	apply_display_settings()
	if save:
		save_settings()
	settings_changed.emit()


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
	# Keep user's chosen resolution and display mode intact across quality presets
	apply_global_render_settings()
	if save:
		save_settings()
	settings_changed.emit()


func apply_display_settings(vp: Viewport = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if GameConfig != null and GameConfig.automated_test_mode:
		return

	var target_vp: Viewport = vp if vp != null else get_viewport()
	var res_size: Vector2i = get_resolution_size()
	var screen_idx: int = DisplayServer.window_get_current_screen()
	var screen_size: Vector2i = DisplayServer.screen_get_size(screen_idx)

	match display_mode:
		DISPLAY_MODE_BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			if target_vp != null:
				target_vp.scaling_3d_scale = clampf(float(res_size.y) / float(maxi(screen_size.y, 1)), 0.5, 1.0)
		DISPLAY_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			if target_vp != null:
				target_vp.scaling_3d_scale = clampf(float(res_size.y) / float(maxi(screen_size.y, 1)), 0.5, 1.0)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(res_size)
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_idx)
			var cx: int = usable.position.x + maxi(0, (usable.size.x - res_size.x) / 2)
			var cy: int = usable.position.y + maxi(0, (usable.size.y - res_size.y) / 2)
			DisplayServer.window_set_position(Vector2i(cx, cy))
			if target_vp != null:
				target_vp.scaling_3d_scale = 1.0


func apply_global_render_settings(vp: Viewport = null) -> void:
	var target_vp: Viewport = vp if vp != null else get_viewport()

	# 1. Anti-Aliasing & Texture Quality (mipmap bias + anisotropic filtering)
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
				target_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

		match get_setting("textures"):
			QUALITY_LOW:
				target_vp.texture_mipmap_bias = 1.75
				target_vp.anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED
			QUALITY_MEDIUM:
				target_vp.texture_mipmap_bias = 0.85
				target_vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X
			_:
				target_vp.texture_mipmap_bias = 0.0
				target_vp.anisotropic_filtering_level = Viewport.ANISOTROPY_16X

	# 2. Directional Shadow Atlas & Soft Shadow Filter
	match get_setting("shadows"):
		QUALITY_LOW:
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		QUALITY_MEDIUM:
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		_:
			RenderingServer.directional_shadow_atlas_set_size(8192, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)

	# 3. SSAO Quality (full-res on High for crisp grass roots & bark crevices)
	match get_setting("ssao"):
		QUALITY_MEDIUM:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 220.0)
		QUALITY_HIGH:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.5, 3, 75.0, 380.0)

	# 4. SSIL Quality (full-res on High for rich bounce light & leaf/trunk contact shading)
	match get_setting("ssil"):
		QUALITY_MEDIUM:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 3, 50.0, 220.0)
		QUALITY_HIGH:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_HIGH, false, 0.5, 4, 75.0, 380.0)

	# 5. Resolution & Display Mode (no-op in headless/automated test mode)
	apply_display_settings(target_vp)
