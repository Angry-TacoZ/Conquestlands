extends Control

const TalentTreeViewScript = preload("res://scripts/ui/TalentTreeView.gd")
const SurvivorRigScript = preload("res://scripts/gameplay/SurvivorRig.gd")

var _world: World = null

var _score_red_lbl: Label
var _score_blue_lbl: Label
var _timer_lbl: Label
var _clock_icon: TextureRect
var _clock_lbl: Label
var _node_pills: Dictionary = {}

var _font_display: Font = null
var _font_body: Font = null
var _font_body_bold: Font = null
var _slot_style_normal: StyleBox = null
var _slot_style_active: StyleBox = null
var _icon_sun: Texture2D = null
var _icon_moon: Texture2D = null

var _hp_bar: ProgressBar
var _hp_val_lbl: Label
var _stam_bar: ProgressBar
var _xp_bar: ProgressBar
var _xp_lbl: Label
var _lvl_lbl: Label
var _armor_lbl: Label
var _tp_lbl: Label
var _inv_lbl: Label
var _hud_res_counts: Dictionary = {}
var _hotbar_slots: Array[Dictionary] = []
var _hotbar_lbl: Label
var _prompt_lbl: Label
var _toast_lbl: Label
var _toast_timer: float = 0.0
var _feed_lbl: Label
var _feed_lines: Array[String] = []

var _tech_panel: PanelContainer
var _tech_summary_lbl: Label
var _talent_tree_view: Control
var _craft_panel: PanelContainer
var _craft_list: VBoxContainer
var _inv_panel: PanelContainer
var _inv_stats_lbl: Label
var _inv_preview_vp: SubViewport
var _inv_preview_rig: Node3D
var _inv_preview_yaw: float = PI + 0.28
var _inv_preview_dragging: bool = false
var _inv_preview_time: float = 0.0
var _equip_slots: Dictionary = {} # slot_name -> InventorySlot
var _resource_grid: GridContainer
var _bag_grid: GridContainer
var _smelt_status_lbl: Label
var _smelt_btn: Button
var _end_panel: PanelContainer
var _end_title_lbl: Label
var _end_scores_lbl: Label
var _pause_panel: PanelContainer
var _pause_gfx_opt: OptionButton
var _graphics_panel: PanelContainer
var _graphics_settings_panel: GraphicsSettingsPanel
var _syncing_gfx: bool = false
var _sfx_slider: HSlider
var _sfx_pct_lbl: Label
var _mus_slider: HSlider
var _mus_pct_lbl: Label
var _perf_panel: PanelContainer
var _perf_lbl: Label
var _perf_accum: float = 0.0

var _map_panel: PanelContainer
var _map_view: WorldMapView
var _map_score_lbl: Label
var _map_node_rows: Dictionary = {} # node_id -> {"swatch": ColorRect, "status": Label, "name": Label}


func _ready() -> void:
	_build_hud()
	if GraphicsManager != null and not GraphicsManager.settings_changed.is_connected(_sync_pause_gfx_opt):
		GraphicsManager.settings_changed.connect(_sync_pause_gfx_opt)
	_sync_pause_gfx_opt()


func _exit_tree() -> void:
	if GraphicsManager != null and GraphicsManager.settings_changed.is_connected(_sync_pause_gfx_opt):
		GraphicsManager.settings_changed.disconnect(_sync_pause_gfx_opt)


func bind_world(w: World) -> void:
	_world = w
	if _map_view != null:
		_map_view.bake_from_world(w)
	_refresh_map_panel()
	refresh_match_bar(w.scores, w.time_remaining, w.territory_nodes)
	if w.local_player:
		refresh_player(w.local_player)
		refresh_hotbar(w.local_player)


func is_modal_open() -> bool:
	return (_tech_panel != null and _tech_panel.visible) or (_craft_panel != null and _craft_panel.visible) or (_inv_panel != null and _inv_panel.visible) or (_map_panel != null and _map_panel.visible) or (_graphics_panel != null and _graphics_panel.visible) or (_pause_panel != null and _pause_panel.visible) or (_end_panel != null and _end_panel.visible)


func toggle_map_panel() -> void:
	if _map_panel == null:
		return
	_toggle_modal(_map_panel)
	if _map_panel.visible:
		_refresh_map_panel()
		if _map_view != null:
			_map_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3 or event.physical_keycode == KEY_F3:
			toggle_perf_overlay()
			get_viewport().set_input_as_handled()
			return
		if _world and _world.match_over:
			return
		if event.is_action_pressed("toggle_inventory"):
			if _inv_panel:
				_toggle_modal(_inv_panel)
				if _inv_panel.visible:
					_rebuild_inventory_panel()
				get_viewport().set_input_as_handled()
		elif event.is_action_pressed("toggle_map"):
			if _map_panel:
				toggle_map_panel()
				get_viewport().set_input_as_handled()


func toggle_perf_overlay() -> void:
	if _perf_panel:
		_perf_panel.visible = not _perf_panel.visible
		if _perf_panel.visible:
			_refresh_perf_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if _world and _world.match_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("toggle_tech_tree"):
			_toggle_modal(_tech_panel)
			if _tech_panel.visible:
				_rebuild_tech_tree()
		elif event.is_action_pressed("toggle_crafting"):
			_toggle_modal(_craft_panel)
			if _craft_panel.visible:
				_rebuild_crafting()
		elif event.is_action_pressed("ui_cancel"):
			if is_modal_open():
				_tech_panel.visible = false
				_craft_panel.visible = false
				_inv_panel.visible = false
				if _map_panel:
					_map_panel.visible = false
				if _graphics_panel:
					_graphics_panel.visible = false
				_pause_panel.visible = false
				GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
			else:
				_sync_pause_audio_sliders()
				_sync_pause_gfx_opt()
				_pause_panel.visible = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _toggle_modal(target: PanelContainer) -> void:
	var was_open := target.visible
	_tech_panel.visible = false
	_craft_panel.visible = false
	_inv_panel.visible = false
	if _map_panel:
		_map_panel.visible = false
	if _graphics_panel:
		_graphics_panel.visible = false
	_pause_panel.visible = false
	target.visible = not was_open
	GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_VISIBLE if target.visible else Input.MOUSE_MODE_CAPTURED)


func _make_nine_patch_style(tex_path: String, margin_h: int, margin_v: int, pad_h: int, pad_v: int) -> StyleBox:
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			sb.texture_margin_left = margin_h
			sb.texture_margin_right = margin_h
			sb.texture_margin_top = margin_v
			sb.texture_margin_bottom = margin_v
			sb.content_margin_left = pad_h
			sb.content_margin_right = pad_h
			sb.content_margin_top = pad_v
			sb.content_margin_bottom = pad_v
			return sb
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color(0.14, 0.10, 0.08, 0.94)
	fb.border_color = Color(0.68, 0.50, 0.25, 1.0)
	fb.set_border_width_all(2)
	fb.set_corner_radius_all(6)
	fb.content_margin_left = pad_h
	fb.content_margin_right = pad_h
	fb.content_margin_top = pad_v
	fb.content_margin_bottom = pad_v
	return fb


func _make_bar_style(tex_path: String, fallback_col: Color, margin_h: int = 8, margin_v: int = 6) -> StyleBox:
	if ResourceLoader.exists(tex_path):
		var tex := load(tex_path) as Texture2D
		if tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			sb.texture_margin_left = margin_h
			sb.texture_margin_right = margin_h
			sb.texture_margin_top = margin_v
			sb.texture_margin_bottom = margin_v
			return sb
	var fb := StyleBoxFlat.new()
	fb.bg_color = fallback_col
	fb.set_corner_radius_all(4)
	return fb


func _style_text_outline(lbl: Label, outline_sz: int = 4, shadow_off: int = 2) -> void:
	lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.04, 0.96))
	lbl.add_theme_constant_override("outline_size", outline_sz)
	lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.03, 0.02, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 0 if shadow_off == 0 else 1)
	lbl.add_theme_constant_override("shadow_offset_y", shadow_off)


func _build_hud_theme() -> void:
	if ResourceLoader.exists("res://assets/fonts/Cinzel-Variable.ttf"):
		var cinzel := load("res://assets/fonts/Cinzel-Variable.ttf") as Font
		if cinzel != null:
			var fv := FontVariation.new()
			fv.base_font = cinzel
			fv.variation_opentype = {"wght": 700}
			_font_display = fv
	if ResourceLoader.exists("res://assets/fonts/AlegreyaSans-Regular.ttf"):
		_font_body = load("res://assets/fonts/AlegreyaSans-Regular.ttf") as Font
	if ResourceLoader.exists("res://assets/fonts/AlegreyaSans-Bold.ttf"):
		_font_body_bold = load("res://assets/fonts/AlegreyaSans-Bold.ttf") as Font

	_slot_style_normal = _make_nine_patch_style("res://assets/ui/hud_slot_frame.png", 14, 14, 4, 4)
	_slot_style_active = _make_nine_patch_style("res://assets/ui/hud_slot_active.png", 14, 14, 4, 4)
	if ResourceLoader.exists("res://assets/icons/icon_sun.png"):
		_icon_sun = load("res://assets/icons/icon_sun.png") as Texture2D
	if ResourceLoader.exists("res://assets/icons/icon_moon.png"):
		_icon_moon = load("res://assets/icons/icon_moon.png") as Texture2D

	var t := Theme.new()
	if _font_body != null:
		t.default_font = _font_body
		t.default_font_size = 14
	var btn_norm := StyleBoxFlat.new()
	btn_norm.bg_color = Color(0.20, 0.14, 0.10, 0.96)
	btn_norm.border_color = Color(0.68, 0.50, 0.25, 0.95)
	btn_norm.set_border_width_all(1)
	btn_norm.set_corner_radius_all(4)
	btn_norm.content_margin_left = 10
	btn_norm.content_margin_right = 10
	btn_norm.content_margin_top = 5
	btn_norm.content_margin_bottom = 5
	var btn_hov := btn_norm.duplicate() as StyleBoxFlat
	btn_hov.bg_color = Color(0.30, 0.21, 0.13, 0.98)
	btn_hov.border_color = Color(0.90, 0.70, 0.34, 1.0)
	var btn_dis := btn_norm.duplicate() as StyleBoxFlat
	btn_dis.bg_color = Color(0.13, 0.11, 0.09, 0.75)
	btn_dis.border_color = Color(0.34, 0.28, 0.22, 0.60)
	t.set_stylebox("normal", "Button", btn_norm)
	t.set_stylebox("hover", "Button", btn_hov)
	t.set_stylebox("pressed", "Button", btn_hov)
	t.set_stylebox("disabled", "Button", btn_dis)
	t.set_color("font_color", "Button", Color(0.96, 0.91, 0.78))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.96, 0.84))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.51, 0.45))
	if _font_body_bold != null:
		t.set_font("font", "Button", _font_body_bold)
	theme = t


func _build_hud() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud_theme()

	# Center Reticle (antique-gold hollow diamond)
	var cross := TextureRect.new()
	if ResourceLoader.exists("res://assets/ui/hud_crosshair.png"):
		cross.texture = load("res://assets/ui/hud_crosshair.png") as Texture2D
	cross.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cross.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cross.custom_minimum_size = Vector2(22, 22)
	cross.size = Vector2(22, 22)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -11
	cross.offset_right = 11
	cross.offset_top = -11
	cross.offset_bottom = 11
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cross)

	# Top-Left Compact Performance Overlay (toggle with F3)
	_perf_panel = PanelContainer.new()
	_perf_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_perf_panel.offset_left = 14
	_perf_panel.offset_top = 10
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var perf_sb := StyleBoxFlat.new()
	perf_sb.bg_color = Color(0.11, 0.08, 0.06, 0.78)
	perf_sb.border_color = Color(0.52, 0.40, 0.24, 0.78)
	perf_sb.set_border_width_all(1)
	perf_sb.set_corner_radius_all(4)
	perf_sb.set_content_margin_all(6)
	_perf_panel.add_theme_stylebox_override("panel", perf_sb)
	add_child(_perf_panel)

	_perf_lbl = Label.new()
	_perf_lbl.add_theme_font_size_override("font_size", 11)
	if _font_body != null:
		_perf_lbl.add_theme_font_override("font", _font_body)
	_perf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.add_child(_perf_lbl)
	_refresh_perf_overlay()

	# Top-Center Carved-Oak & Hammered-Bronze Match Banner
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_bar.offset_top = 8
	top_bar.offset_left = -275
	top_bar.offset_right = 275
	top_bar.custom_minimum_size = Vector2(540, 50)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_stylebox_override("panel", _make_nine_patch_style("res://assets/ui/hud_banner_top.png", 18, 16, 22, 8))
	add_child(top_bar)

	var top_hb := HBoxContainer.new()
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hb.add_theme_constant_override("separation", 14)
	top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_hb)

	_score_red_lbl = Label.new()
	_score_red_lbl.text = "CRIMSON  0"
	_score_red_lbl.add_theme_font_size_override("font_size", 17)
	if _font_display != null:
		_score_red_lbl.add_theme_font_override("font", _font_display)
	_score_red_lbl.add_theme_color_override("font_color", Color(0.99, 0.46, 0.40))
	_style_text_outline(_score_red_lbl, 4, 2)
	top_hb.add_child(_score_red_lbl)

	var pills_row := HBoxContainer.new()
	pills_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pills_row.add_theme_constant_override("separation", 4)
	pills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(pills_row)
	var gem_tex: Texture2D = load("res://assets/ui/hud_node_gem.png") as Texture2D if ResourceLoader.exists("res://assets/ui/hud_node_gem.png") else null
	for def in GameConfig.NODE_DEFINITIONS:
		var gem := TextureRect.new()
		gem.texture = gem_tex
		gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gem.custom_minimum_size = Vector2(22, 22)
		gem.self_modulate = GameConfig.get_team_color(GameConfig.TEAM_NONE)
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pills_row.add_child(gem)
		_node_pills[def["id"]] = gem

	# Center Timer + Time-of-Day Sun/Moon Clock Cluster
	var time_hb := HBoxContainer.new()
	time_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	time_hb.add_theme_constant_override("separation", 6)
	time_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_child(time_hb)

	_timer_lbl = Label.new()
	_timer_lbl.text = "60:00"
	_timer_lbl.add_theme_font_size_override("font_size", 19)
	if _font_display != null:
		_timer_lbl.add_theme_font_override("font", _font_display)
	_timer_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.76))
	_style_text_outline(_timer_lbl, 4, 2)
	time_hb.add_child(_timer_lbl)

	var t_div := Label.new()
	t_div.text = "·"
	t_div.add_theme_color_override("font_color", Color(0.76, 0.62, 0.36))
	_style_text_outline(t_div, 2, 1)
	time_hb.add_child(t_div)

	_clock_icon = TextureRect.new()
	_clock_icon.texture = _icon_sun
	_clock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_clock_icon.custom_minimum_size = Vector2(18, 18)
	_clock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_hb.add_child(_clock_icon)

	_clock_lbl = Label.new()
	_clock_lbl.text = "12:00 PM"
	_clock_lbl.add_theme_font_size_override("font_size", 13)
	if _font_body_bold != null:
		_clock_lbl.add_theme_font_override("font", _font_body_bold)
	_clock_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
	_style_text_outline(_clock_lbl, 3, 1)
	time_hb.add_child(_clock_lbl)

	_score_blue_lbl = Label.new()
	_score_blue_lbl.text = "COBALT  0"
	_score_blue_lbl.add_theme_font_size_override("font_size", 17)
	if _font_display != null:
		_score_blue_lbl.add_theme_font_override("font", _font_display)
	_score_blue_lbl.add_theme_color_override("font_color", Color(0.42, 0.72, 0.98))
	_style_text_outline(_score_blue_lbl, 4, 2)
	top_hb.add_child(_score_blue_lbl)

	# Top-Right Floating Outlined Event Feed (no semi-transparent box)
	var feed_box := VBoxContainer.new()
	feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed_box.offset_left = -360
	feed_box.offset_right = -18
	feed_box.offset_top = 74
	feed_box.offset_bottom = 200
	feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feed_box)

	_feed_lbl = Label.new()
	_feed_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed_lbl.add_theme_font_size_override("font_size", 14)
	if _font_body_bold != null:
		_feed_lbl.add_theme_font_override("font", _font_body_bold)
	_feed_lbl.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	_style_text_outline(_feed_lbl, 4, 2)
	_feed_lbl.text = "Match started! Claim nodes with [E]."
	feed_box.add_child(_feed_lbl)

	# Bottom-Left Stylized Vitals + Level Medallion + Iconized Resource Strip (no grey box)
	var stats_root := VBoxContainer.new()
	stats_root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stats_root.offset_left = 18
	stats_root.offset_right = 338
	stats_root.offset_top = -124
	stats_root.offset_bottom = -14
	stats_root.alignment = BoxContainer.ALIGNMENT_END
	stats_root.add_theme_constant_override("separation", 5)
	stats_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stats_root)

	var vitals_hb := HBoxContainer.new()
	vitals_hb.add_theme_constant_override("separation", 8)
	vitals_hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	vitals_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_root.add_child(vitals_hb)

	# Level Medallion Badge
	var lvl_badge := PanelContainer.new()
	lvl_badge.custom_minimum_size = Vector2(52, 52)
	lvl_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lvl_badge.add_theme_stylebox_override("panel", _slot_style_active)
	vitals_hb.add_child(lvl_badge)

	_lvl_lbl = Label.new()
	_lvl_lbl.text = "Lv.1"
	_lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lvl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lvl_lbl.add_theme_font_size_override("font_size", 15)
	if _font_display != null:
		_lvl_lbl.add_theme_font_override("font", _font_display)
	_lvl_lbl.add_theme_color_override("font_color", Color(0.98, 0.85, 0.45))
	_style_text_outline(_lvl_lbl, 3, 1)
	lvl_badge.add_child(_lvl_lbl)

	# Carved Painted Bars Stack (Crimson HP, Emerald Stamina, Gold XP)
	var bars_vb := VBoxContainer.new()
	bars_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	bars_vb.add_theme_constant_override("separation", 4)
	bars_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_hb.add_child(bars_vb)

	var trough_sb := _make_bar_style("res://assets/ui/hud_bar_trough.png", Color(0.11, 0.09, 0.08, 0.94), 8, 5)
	var hp_fill_sb := _make_bar_style("res://assets/ui/hud_bar_hp_fill.png", Color(0.76, 0.16, 0.15, 0.98), 6, 4)
	var stam_fill_sb := _make_bar_style("res://assets/ui/hud_bar_stam_fill.png", Color(0.24, 0.62, 0.28, 0.98), 6, 4)
	var xp_fill_sb := _make_bar_style("res://assets/ui/hud_bar_xp_fill.png", Color(0.88, 0.66, 0.20, 0.98), 6, 3)

	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(0, 21)
	_hp_bar.add_theme_stylebox_override("background", trough_sb)
	_hp_bar.add_theme_stylebox_override("fill", hp_fill_sb)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_vb.add_child(_hp_bar)

	_hp_val_lbl = Label.new()
	_hp_val_lbl.text = "100 / 100"
	_hp_val_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_val_lbl.add_theme_font_size_override("font_size", 12)
	if _font_body_bold != null:
		_hp_val_lbl.add_theme_font_override("font", _font_body_bold)
	_hp_val_lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.92))
	_style_text_outline(_hp_val_lbl, 3, 1)
	_hp_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_bar.add_child(_hp_val_lbl)

	_stam_bar = ProgressBar.new()
	_stam_bar.max_value = 100
	_stam_bar.value = 100
	_stam_bar.show_percentage = false
	_stam_bar.custom_minimum_size = Vector2(0, 12)
	_stam_bar.add_theme_stylebox_override("background", trough_sb)
	_stam_bar.add_theme_stylebox_override("fill", stam_fill_sb)
	_stam_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_vb.add_child(_stam_bar)

	_xp_bar = ProgressBar.new()
	_xp_bar.max_value = GameConfig.get_xp_for_next_level(1)
	_xp_bar.value = 0
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 8)
	_xp_bar.add_theme_stylebox_override("background", trough_sb)
	_xp_bar.add_theme_stylebox_override("fill", xp_fill_sb)
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_vb.add_child(_xp_bar)

	# Meta Stats Row (XP | Shield Armor % | TP)
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 10)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_root.add_child(meta_row)

	_xp_lbl = Label.new()
	_xp_lbl.text = "XP 0/100"
	_xp_lbl.add_theme_font_size_override("font_size", 13)
	if _font_body_bold != null:
		_xp_lbl.add_theme_font_override("font", _font_body_bold)
	_xp_lbl.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	_style_text_outline(_xp_lbl, 3, 1)
	meta_row.add_child(_xp_lbl)

	var armor_hb := HBoxContainer.new()
	armor_hb.add_theme_constant_override("separation", 4)
	armor_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armor_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	armor_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(armor_hb)
	if ResourceLoader.exists("res://assets/icons/icon_shield_stat.png"):
		var sh_ico := TextureRect.new()
		sh_ico.texture = load("res://assets/icons/icon_shield_stat.png") as Texture2D
		sh_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sh_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sh_ico.custom_minimum_size = Vector2(16, 16)
		sh_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		armor_hb.add_child(sh_ico)
	_armor_lbl = Label.new()
	_armor_lbl.text = "0%"
	_armor_lbl.add_theme_font_size_override("font_size", 13)
	if _font_body_bold != null:
		_armor_lbl.add_theme_font_override("font", _font_body_bold)
	_armor_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.95))
	_style_text_outline(_armor_lbl, 3, 1)
	armor_hb.add_child(_armor_lbl)

	_tp_lbl = Label.new()
	_tp_lbl.text = "TP: 2"
	_tp_lbl.add_theme_font_size_override("font_size", 14)
	if _font_display != null:
		_tp_lbl.add_theme_font_override("font", _font_display)
	_tp_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36))
	_style_text_outline(_tp_lbl, 3, 1)
	meta_row.add_child(_tp_lbl)

	# Resource strip (floating outlined icon + count pairs)
	var res_strip := HBoxContainer.new()
	res_strip.add_theme_constant_override("separation", 9)
	res_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_root.add_child(res_strip)
	_hud_res_counts.clear()
	for rk: String in GameConfig.RESOURCE_LABELS:
		var r_pair := HBoxContainer.new()
		r_pair.add_theme_constant_override("separation", 3)
		r_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		res_strip.add_child(r_pair)
		var ico_path := "res://assets/icons/%s.png" % rk
		if ResourceLoader.exists(ico_path):
			var ico := TextureRect.new()
			ico.texture = load(ico_path) as Texture2D
			ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ico.custom_minimum_size = Vector2(20, 20)
			ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r_pair.add_child(ico)
		var cnt_lbl := Label.new()
		cnt_lbl.text = "0"
		cnt_lbl.add_theme_font_size_override("font_size", 14)
		if _font_body_bold != null:
			cnt_lbl.add_theme_font_override("font", _font_body_bold)
		cnt_lbl.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
		_style_text_outline(cnt_lbl, 3, 1)
		r_pair.add_child(cnt_lbl)
		_hud_res_counts[rk] = cnt_lbl

	# Keep hidden synced summary label for backwards safety
	_inv_lbl = Label.new()
	_inv_lbl.visible = false
	stats_root.add_child(_inv_lbl)

	# Bottom-Center Floating Context Prompt (cleanly above hotbar)
	_prompt_lbl = Label.new()
	_prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_lbl.offset_left = -360
	_prompt_lbl.offset_right = 360
	_prompt_lbl.offset_top = -112
	_prompt_lbl.offset_bottom = -84
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 15)
	if _font_body_bold != null:
		_prompt_lbl.add_theme_font_override("font", _font_body_bold)
	_prompt_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.60))
	_style_text_outline(_prompt_lbl, 5, 2)
	add_child(_prompt_lbl)

	# Bottom-center hotbar
	var hotbar_row := HBoxContainer.new()
	hotbar_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hotbar_row.offset_left = -241
	hotbar_row.offset_right = 241
	hotbar_row.offset_top = -76
	hotbar_row.offset_bottom = -14
	hotbar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_row.add_theme_constant_override("separation", 8)
	hotbar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hotbar_row)

	_hotbar_slots.clear()
	for si in range(Player.SICKLE_SLOT + 1):
		var slot_p := PanelContainer.new()
		slot_p.custom_minimum_size = Vector2(62, 62)
		slot_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_p.add_theme_stylebox_override("panel", _slot_style_normal)
		hotbar_row.add_child(slot_p)

		var inner := Control.new()
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_p.add_child(inner)

		var icon_tr := TextureRect.new()
		icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_tr.set_anchors_preset(Control.PRESET_CENTER)
		icon_tr.offset_left = -19
		icon_tr.offset_right = 19
		icon_tr.offset_top = -22
		icon_tr.offset_bottom = 16
		icon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(icon_tr)

		var key_lbl := Label.new()
		key_lbl.text = str(si + 1)
		key_lbl.position = Vector2(4, 1)
		key_lbl.add_theme_font_size_override("font_size", 11)
		if _font_display != null:
			key_lbl.add_theme_font_override("font", _font_display)
		key_lbl.add_theme_color_override("font_color", Color(0.96, 0.84, 0.48))
		_style_text_outline(key_lbl, 3, 1)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(key_lbl)

		var tag_lbl := Label.new()
		tag_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		tag_lbl.offset_top = -15
		tag_lbl.offset_bottom = 2
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 10)
		if _font_body_bold != null:
			tag_lbl.add_theme_font_override("font", _font_body_bold)
		tag_lbl.add_theme_color_override("font_color", Color(0.94, 0.90, 0.78))
		_style_text_outline(tag_lbl, 3, 1)
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(tag_lbl)

		var badge_lbl := Label.new()
		badge_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		badge_lbl.offset_left = -28
		badge_lbl.offset_right = -4
		badge_lbl.offset_top = 1
		badge_lbl.offset_bottom = 16
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge_lbl.add_theme_font_size_override("font_size", 10)
		if _font_body_bold != null:
			badge_lbl.add_theme_font_override("font", _font_body_bold)
		badge_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.54))
		_style_text_outline(badge_lbl, 3, 1)
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(badge_lbl)

		_hotbar_slots.append({
			"panel": slot_p,
			"icon": icon_tr,
			"tag": tag_lbl,
			"badge": badge_lbl,
		})

	_hotbar_lbl = Label.new()
	_hotbar_lbl.visible = false
	add_child(_hotbar_lbl)

	# Center-Top Toast
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -320
	_toast_lbl.offset_right = 320
	_toast_lbl.offset_top = 74
	_toast_lbl.offset_bottom = 108
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 18)
	if _font_display != null:
		_toast_lbl.add_theme_font_override("font", _font_display)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	_style_text_outline(_toast_lbl, 5, 2)
	add_child(_toast_lbl)

	# --- TALENT TREE MODAL (T) ---
	_tech_panel = _make_modal("TECHNOLOGY TREE", Vector2(1180, 600))
	var tech_root: VBoxContainer = _tech_panel.get_child(0)
	_tech_summary_lbl = Label.new()
	_tech_summary_lbl.text = "Level 1  |  XP: 0 / 100  |  Available Tech Points: 2  |  Unlock Tier 1 in a branch before advancing to Tier 2+"
	_tech_summary_lbl.add_theme_font_size_override("font_size", 13)
	_tech_summary_lbl.add_theme_color_override("font_color", Color(0.95, 0.84, 0.45))
	tech_root.add_child(_tech_summary_lbl)
	_talent_tree_view = TalentTreeViewScript.new()
	_talent_tree_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_talent_tree_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tech_root.add_child(_talent_tree_view)

	# --- CRAFTING & SMELTING MODAL (C) ---
	_craft_panel = _make_modal("CRAFTING & BRONZE SMELTING [C]", Vector2(680, 520))
	var craft_root: VBoxContainer = _craft_panel.get_child(0)

	var smelt_box := HBoxContainer.new()
	craft_root.add_child(smelt_box)
	_smelt_status_lbl = Label.new()
	_smelt_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_smelt_status_lbl.text = "Stone Smelter: 2 Copper + 1 Tin -> 2 Bronze"
	smelt_box.add_child(_smelt_status_lbl)
	_smelt_btn = Button.new()
	_smelt_btn.text = "Smelt Bronze"
	_smelt_btn.pressed.connect(func():
		if _world and _world.local_player:
			_world.local_player.request_smelt_bronze.rpc_id(1)
	)
	smelt_box.add_child(_smelt_btn)

	var sep := HSeparator.new()
	craft_root.add_child(sep)

	var c_scroll := ScrollContainer.new()
	c_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	craft_root.add_child(c_scroll)
	_craft_list = VBoxContainer.new()
	_craft_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_list.add_theme_constant_override("separation", 8)
	c_scroll.add_child(_craft_list)

	# --- CHARACTER & INVENTORY MODAL (Tab) ---
	_inv_panel = _make_modal("CHARACTER & INVENTORY [TAB]", Vector2(980, 560))
	var inv_root: VBoxContainer = _inv_panel.get_child(0)
	var inv_cols := HBoxContainer.new()
	inv_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_cols.add_theme_constant_override("separation", 20)
	inv_root.add_child(inv_cols)

	# Left Column: Character Paper-Doll & Stats
	var char_panel := PanelContainer.new()
	char_panel.custom_minimum_size = Vector2(360, 0)
	var char_sb := StyleBoxFlat.new()
	char_sb.bg_color = Color(0.08, 0.09, 0.12, 0.94)
	char_sb.border_color = Color(0.38, 0.34, 0.28, 1.0)
	char_sb.set_border_width_all(1)
	char_sb.set_corner_radius_all(6)
	char_sb.set_content_margin_all(14)
	char_panel.add_theme_stylebox_override("panel", char_sb)
	inv_cols.add_child(char_panel)

	var char_vb := VBoxContainer.new()
	char_vb.add_theme_constant_override("separation", 10)
	char_panel.add_child(char_vb)

	var char_hdr := Label.new()
	char_hdr.text = "EQUIPPED GEAR (Drag or Click)"
	char_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	char_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	char_hdr.add_theme_font_size_override("font_size", 14)
	char_vb.add_child(char_hdr)

	var doll_hb := HBoxContainer.new()
	doll_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	doll_hb.add_theme_constant_override("separation", 14)
	char_vb.add_child(doll_hb)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 10)
	doll_hb.add_child(left_col)
	for s_name: String in ["head", "chest", "wrists"]:
		left_col.add_child(_create_equip_slot_widget(s_name))

	var figure_card := PanelContainer.new()
	figure_card.custom_minimum_size = Vector2(130, 248)
	var fig_sb := StyleBoxFlat.new()
	fig_sb.bg_color = Color(0.11, 0.12, 0.16, 0.92)
	fig_sb.border_color = Color(0.32, 0.36, 0.44, 0.9)
	fig_sb.set_border_width_all(1)
	fig_sb.set_corner_radius_all(8)
	fig_sb.set_content_margin_all(10)
	figure_card.add_theme_stylebox_override("panel", fig_sb)
	doll_hb.add_child(figure_card)

	var fig_vb := VBoxContainer.new()
	fig_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	fig_vb.add_theme_constant_override("separation", 6)
	figure_card.add_child(fig_vb)

	var fig_title := Label.new()
	fig_title.text = "SURVIVOR"
	fig_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fig_title.add_theme_color_override("font_color", Color(0.90, 0.82, 0.56))
	fig_title.add_theme_font_size_override("font_size", 12)
	fig_vb.add_child(fig_title)

	# Live rotatable 3D Survivor preview reflecting currently equipped armor & weapons
	var vp_box := SubViewportContainer.new()
	vp_box.custom_minimum_size = Vector2(174, 248)
	vp_box.stretch = true
	vp_box.mouse_filter = Control.MOUSE_FILTER_STOP
	vp_box.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			_inv_preview_dragging = ev.pressed
		elif ev is InputEventMouseMotion and _inv_preview_dragging:
			_inv_preview_yaw += ev.relative.x * 0.014
			if _inv_preview_rig != null:
				_inv_preview_rig.rotation.y = _inv_preview_yaw
	)
	fig_vb.add_child(vp_box)

	_inv_preview_vp = SubViewport.new()
	_inv_preview_vp.size = Vector2i(174, 248)
	_inv_preview_vp.own_world_3d = true
	_inv_preview_vp.transparent_bg = true
	_inv_preview_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_inv_preview_vp.msaa_3d = Viewport.MSAA_2X
	vp_box.add_child(_inv_preview_vp)

	var p_env_node := WorldEnvironment.new()
	var p_env := Environment.new()
	p_env.background_mode = Environment.BG_CLEAR_COLOR
	p_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	p_env.ambient_light_color = Color(0.76, 0.80, 0.90)
	p_env.ambient_light_energy = 0.90
	p_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	p_env_node.environment = p_env
	_inv_preview_vp.add_child(p_env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	key_light.light_color = Color(1.0, 0.95, 0.86)
	key_light.light_energy = 1.9
	_inv_preview_vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, -148.0, 0.0)
	rim_light.light_color = Color(0.62, 0.78, 1.0)
	rim_light.light_energy = 1.05
	_inv_preview_vp.add_child(rim_light)

	var p_cam := Camera3D.new()
	p_cam.fov = 34.0
	p_cam.position = Vector3(0.0, 0.98, 3.25)
	p_cam.look_at_from_position(Vector3(0.0, 0.98, 3.25), Vector3(0.0, 0.90, 0.0), Vector3.UP)
	_inv_preview_vp.add_child(p_cam)

	_inv_preview_rig = SurvivorRigScript.new()
	_inv_preview_rig.build(false)
	_inv_preview_rig.rotation.y = _inv_preview_yaw
	_inv_preview_rig.set_render_layer_and_shadows(1, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_inv_preview_vp.add_child(_inv_preview_rig)

	var drag_hint := Label.new()
	drag_hint.text = "Drag to rotate"
	drag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_hint.add_theme_font_size_override("font_size", 10)
	drag_hint.add_theme_color_override("font_color", Color(0.64, 0.68, 0.76))
	fig_vb.add_child(drag_hint)

	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override("separation", 10)
	doll_hb.add_child(right_col)
	for s_name: String in ["legs", "feet"]:
		right_col.add_child(_create_equip_slot_widget(s_name))

	var hand_row := HBoxContainer.new()
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.add_theme_constant_override("separation", 24)
	char_vb.add_child(hand_row)
	hand_row.add_child(_create_equip_slot_widget("weapon"))
	hand_row.add_child(_create_equip_slot_widget("off_hand"))

	_inv_stats_lbl = Label.new()
	_inv_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inv_stats_lbl.add_theme_font_size_override("font_size", 13)
	_inv_stats_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96))
	char_vb.add_child(_inv_stats_lbl)

	# Right Column: Resources Pouch + 24-Slot Gear Bag Grid
	var bag_panel := VBoxContainer.new()
	bag_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_panel.add_theme_constant_override("separation", 10)
	inv_cols.add_child(bag_panel)

	var res_hdr := Label.new()
	res_hdr.text = "RESOURCES POUCH"
	res_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	res_hdr.add_theme_font_size_override("font_size", 14)
	bag_panel.add_child(res_hdr)

	_resource_grid = GridContainer.new()
	_resource_grid.columns = 5
	_resource_grid.add_theme_constant_override("h_separation", 6)
	_resource_grid.add_theme_constant_override("v_separation", 6)
	bag_panel.add_child(_resource_grid)

	var bag_sep := HSeparator.new()
	bag_panel.add_child(bag_sep)

	var bag_hdr := Label.new()
	bag_hdr.text = "GEAR BAG (24 Slots — Drag or Click to Equip / Drop Here to Unequip)"
	bag_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	bag_hdr.add_theme_font_size_override("font_size", 14)
	bag_panel.add_child(bag_hdr)

	_bag_grid = GridContainer.new()
	_bag_grid.columns = 6
	_bag_grid.add_theme_constant_override("h_separation", 8)
	_bag_grid.add_theme_constant_override("v_separation", 8)
	bag_panel.add_child(_bag_grid)

	# --- TACTICAL MAP MODAL (M) ---
	_map_panel = _make_modal("TACTICAL MAP [M] — 1 km × 1 km Valley", Vector2(920, 565))
	var map_root: VBoxContainer = _map_panel.get_child(0)
	var map_cols := HBoxContainer.new()
	map_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_cols.add_theme_constant_override("separation", 18)
	map_root.add_child(map_cols)

	var map_frame := PanelContainer.new()
	map_frame.custom_minimum_size = Vector2(496, 496)
	var map_sb := StyleBoxFlat.new()
	map_sb.bg_color = Color(0.06, 0.07, 0.09, 0.96)
	map_sb.border_color = Color(0.45, 0.38, 0.25, 1.0)
	map_sb.set_border_width_all(1)
	map_sb.set_corner_radius_all(4)
	map_sb.set_content_margin_all(3)
	map_frame.add_theme_stylebox_override("panel", map_sb)
	map_cols.add_child(map_frame)

	_map_view = WorldMapView.new()
	_map_view.custom_minimum_size = Vector2(490, 490)
	map_frame.add_child(_map_view)

	var map_side := VBoxContainer.new()
	map_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_side.add_theme_constant_override("separation", 7)
	map_cols.add_child(map_side)

	_map_score_lbl = Label.new()
	_map_score_lbl.text = "CRIMSON: 0  |  COBALT: 0  |  10:00"
	_map_score_lbl.add_theme_font_size_override("font_size", 14)
	_map_score_lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.65))
	map_side.add_child(_map_score_lbl)

	var nodes_hdr := Label.new()
	nodes_hdr.text = "STRATEGIC TERRITORY NODES (5)"
	nodes_hdr.add_theme_font_size_override("font_size", 13)
	nodes_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	map_side.add_child(nodes_hdr)

	_map_node_rows.clear()
	for def in GameConfig.NODE_DEFINITIONS:
		var nid: String = str(def["id"])
		var card := PanelContainer.new()
		var card_sb := StyleBoxFlat.new()
		card_sb.bg_color = Color(0.08, 0.09, 0.12, 0.94)
		card_sb.border_color = Color(0.28, 0.30, 0.36, 0.85)
		card_sb.set_border_width_all(1)
		card_sb.set_corner_radius_all(4)
		card_sb.set_content_margin_all(6)
		card.add_theme_stylebox_override("panel", card_sb)
		map_side.add_child(card)

		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 10)
		card.add_child(row_hb)

		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(10, 38)
		swatch.color = GameConfig.get_team_color(GameConfig.TEAM_NONE)
		row_hb.add_child(swatch)

		var text_vb := VBoxContainer.new()
		text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vb.add_theme_constant_override("separation", 1)
		row_hb.add_child(text_vb)

		var n_lbl := Label.new()
		n_lbl.text = str(def["name"])
		n_lbl.add_theme_font_size_override("font_size", 14)
		text_vb.add_child(n_lbl)

		var s_lbl := Label.new()
		var res_label: String = str(GameConfig.RESOURCE_LABELS.get(def["resource"], def["resource"]))
		s_lbl.text = "Neutral — Claim: %d %s" % [int(def["base_cost"]), res_label]
		s_lbl.add_theme_font_size_override("font_size", 12)
		s_lbl.add_theme_color_override("font_color", Color(0.78, 0.81, 0.86))
		s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_vb.add_child(s_lbl)

		_map_node_rows[nid] = {"swatch": swatch, "name": n_lbl, "status": s_lbl}

	map_side.add_child(HSeparator.new())

	var legend_hdr := Label.new()
	legend_hdr.text = "MAP LEGEND"
	legend_hdr.add_theme_font_size_override("font_size", 13)
	legend_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	map_side.add_child(legend_hdr)

	var legend_grid := GridContainer.new()
	legend_grid.columns = 2
	legend_grid.add_theme_constant_override("h_separation", 14)
	legend_grid.add_theme_constant_override("v_separation", 5)
	map_side.add_child(legend_grid)

	var legend_items: Array = [
		[Color(0.47, 0.66, 0.30), "Grasslands"],
		[Color(0.12, 0.31, 0.14), "Dense Forest"],
		[Color(0.18, 0.49, 0.78), "River & Streams"],
		[Color(0.75, 0.64, 0.44), "Dirt Trails"],
		[Color(0.62, 0.42, 0.20), "Timber Bridges"],
		[Color(1.0, 0.88, 0.25), "You (Arrow)"],
		[Color(0.88, 0.25, 0.22), "Crimson Base"],
		[Color(0.22, 0.52, 0.92), "Cobalt Base"],
	]
	for item in legend_items:
		var l_hb := HBoxContainer.new()
		l_hb.add_theme_constant_override("separation", 6)
		var l_sw := ColorRect.new()
		l_sw.custom_minimum_size = Vector2(14, 14)
		l_sw.color = item[0]
		l_hb.add_child(l_sw)
		var l_lbl := Label.new()
		l_lbl.text = str(item[1])
		l_lbl.add_theme_font_size_override("font_size", 12)
		l_hb.add_child(l_lbl)
		legend_grid.add_child(l_hb)

	# --- MATCH END OVERLAY ---
	_end_panel = _make_modal("MATCH COMPLETE", Vector2(460, 260))
	var end_vb: VBoxContainer = _end_panel.get_child(0)
	_end_title_lbl = Label.new()
	_end_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title_lbl.add_theme_font_size_override("font_size", 26)
	end_vb.add_child(_end_title_lbl)
	_end_scores_lbl = Label.new()
	_end_scores_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_scores_lbl.add_theme_font_size_override("font_size", 18)
	end_vb.add_child(_end_scores_lbl)
	var back_btn := Button.new()
	back_btn.text = "Return to Main Menu"
	back_btn.custom_minimum_size = Vector2(0, 40)
	back_btn.pressed.connect(func():
		AudioManager.clear_combat_music()
		NetworkManager.leave_game()
		get_tree().change_scene_to_file("res://scenes/main_menu_live.tscn")
	)
	end_vb.add_child(back_btn)

	# --- PAUSE MODAL (Esc) ---
	_pause_panel = _make_modal("PAUSED", Vector2(430, 355))
	var pause_vb: VBoxContainer = _pause_panel.get_child(0)

	var sfx_row := HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", 8)
	pause_vb.add_child(sfx_row)
	var sfx_lbl := Label.new()
	sfx_lbl.text = "SFX Volume"
	sfx_lbl.custom_minimum_size = Vector2(105, 0)
	sfx_row.add_child(sfx_lbl)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 1.0
	_sfx_slider.step = 0.05
	_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_slider.value_changed.connect(func(val: float):
		AudioManager.set_sfx_volume(val)
		if _sfx_pct_lbl:
			_sfx_pct_lbl.text = "%d%%" % int(round(val * 100.0))
	)
	sfx_row.add_child(_sfx_slider)
	_sfx_pct_lbl = Label.new()
	_sfx_pct_lbl.custom_minimum_size = Vector2(44, 0)
	sfx_row.add_child(_sfx_pct_lbl)

	var mus_row := HBoxContainer.new()
	mus_row.add_theme_constant_override("separation", 8)
	pause_vb.add_child(mus_row)
	var mus_lbl := Label.new()
	mus_lbl.text = "Music Volume"
	mus_lbl.custom_minimum_size = Vector2(105, 0)
	mus_row.add_child(mus_lbl)
	_mus_slider = HSlider.new()
	_mus_slider.min_value = 0.0
	_mus_slider.max_value = 1.0
	_mus_slider.step = 0.05
	_mus_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mus_slider.value_changed.connect(func(val: float):
		AudioManager.set_music_volume(val)
		if _mus_pct_lbl:
			_mus_pct_lbl.text = "%d%%" % int(round(val * 100.0))
	)
	mus_row.add_child(_mus_slider)
	_mus_pct_lbl = Label.new()
	_mus_pct_lbl.custom_minimum_size = Vector2(44, 0)
	mus_row.add_child(_mus_pct_lbl)
	_sync_pause_audio_sliders()

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 8)
	pause_vb.add_child(gfx_row)
	var gfx_lbl := Label.new()
	gfx_lbl.text = "Graphics"
	gfx_lbl.custom_minimum_size = Vector2(105, 0)
	gfx_row.add_child(gfx_lbl)
	_pause_gfx_opt = OptionButton.new()
	_pause_gfx_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for lbl: String in GraphicsManager.PRESET_LABELS:
		_pause_gfx_opt.add_item(lbl)
	_pause_gfx_opt.item_selected.connect(func(idx: int):
		if _syncing_gfx:
			return
		if idx >= GraphicsManager.QUALITY_LOW and idx <= GraphicsManager.QUALITY_HIGH:
			AudioManager.play_sfx_2d("ui_click", -6.0)
			GraphicsManager.apply_preset(idx)
	)
	gfx_row.add_child(_pause_gfx_opt)
	_sync_pause_gfx_opt()

	var gfx_opts_btn := Button.new()
	gfx_opts_btn.text = "Graphics Options..."
	gfx_opts_btn.custom_minimum_size = Vector2(0, 34)
	gfx_opts_btn.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		_pause_panel.visible = false
		if _graphics_panel:
			_graphics_panel.visible = true
			if _graphics_settings_panel:
				_graphics_settings_panel.sync_from_manager()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	)
	pause_vb.add_child(gfx_opts_btn)

	var resume_btn := Button.new()
	resume_btn.text = "Resume"
	resume_btn.custom_minimum_size = Vector2(0, 38)
	resume_btn.pressed.connect(func():
		_pause_panel.visible = false
		GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
	)
	pause_vb.add_child(resume_btn)
	var quit_menu_btn := Button.new()
	quit_menu_btn.text = "Return to Main Menu"
	quit_menu_btn.custom_minimum_size = Vector2(0, 38)
	quit_menu_btn.pressed.connect(func():
		AudioManager.clear_combat_music()
		NetworkManager.leave_game()
		get_tree().change_scene_to_file("res://scenes/main_menu_live.tscn")
	)
	pause_vb.add_child(quit_menu_btn)

	# --- IN-GAME GRAPHICS SETTINGS MODAL ---
	_graphics_panel = _make_modal("GRAPHICS SETTINGS", Vector2(740, 505))
	var g_vb: VBoxContainer = _graphics_panel.get_child(0)
	_graphics_settings_panel = GraphicsSettingsPanel.new()
	_graphics_settings_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g_vb.add_child(_graphics_settings_panel)
	var g_back_btn := Button.new()
	g_back_btn.text = "Back to Pause Menu"
	g_back_btn.custom_minimum_size = Vector2(0, 36)
	g_back_btn.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		_graphics_panel.visible = false
		_sync_pause_audio_sliders()
		_sync_pause_gfx_opt()
		_pause_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	)
	g_vb.add_child(g_back_btn)


func _sync_pause_gfx_opt() -> void:
	if _pause_gfx_opt == null or GraphicsManager == null:
		return
	_syncing_gfx = true
	_pause_gfx_opt.selected = GraphicsManager.get_overall_preset()
	_syncing_gfx = false


func _sync_pause_audio_sliders() -> void:
	if _sfx_slider:
		_sfx_slider.set_value_no_signal(AudioManager.sfx_volume)
	if _sfx_pct_lbl:
		_sfx_pct_lbl.text = "%d%%" % int(round(AudioManager.sfx_volume * 100.0))
	if _mus_slider:
		_mus_slider.set_value_no_signal(AudioManager.music_volume)
	if _mus_pct_lbl:
		_mus_pct_lbl.text = "%d%%" % int(round(AudioManager.music_volume * 100.0))


func _make_modal(title_txt: String, modal_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.visible = false
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = modal_size
	p.offset_left = -modal_size.x * 0.5
	p.offset_right = modal_size.x * 0.5
	p.offset_top = -modal_size.y * 0.5
	p.offset_bottom = modal_size.y * 0.5
	p.add_theme_stylebox_override("panel", _make_nine_patch_style("res://assets/ui/hud_plate_panel.png", 18, 18, 20, 18))
	add_child(p)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	p.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var lbl := Label.new()
	lbl.text = title_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 20)
	if _font_display != null:
		lbl.add_theme_font_override("font", _font_display)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.80, 0.45))
	_style_text_outline(lbl, 3, 1)
	hdr.add_child(lbl)
	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	close_btn.pressed.connect(func():
		p.visible = false
		GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
	)
	hdr.add_child(close_btn)
	return p


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_lbl.text = ""

	if _perf_panel and _perf_panel.visible:
		_perf_accum += delta
		if _perf_accum >= 0.25:
			_perf_accum = 0.0
			_refresh_perf_overlay()

	if _map_panel and _map_panel.visible:
		if _map_view:
			_map_view.queue_redraw()
		_refresh_map_panel()

	if _inv_panel and _inv_panel.visible and _inv_preview_rig != null:
		_inv_preview_time += delta
		_inv_preview_rig.rotation.y = _inv_preview_yaw
		var breath: float = sin(_inv_preview_time * 2.1) * 0.012
		_inv_preview_rig.apply_pose(0.03, -0.04, -0.03, -0.04, Vector3(0.08 + breath, 0.0, 0.08), Vector3(0.18 - breath, 0.0, -0.08), breath * 0.6, 0.0)

	if _world and _world.local_player:
		var p := _world.local_player
		_stam_bar.value = p.stamina
		_update_context_prompt(p)


func _refresh_perf_overlay() -> void:
	if not _perf_lbl:
		return
	var fps: int = Engine.get_frames_per_second()
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var tris_str: String = ("%dk" % int(round(tris / 1000.0))) if tris >= 1000 else str(tris)
	_perf_lbl.text = "FPS: %d (%.1fms) [F3]\nD:%d T:%s N:%d" % [fps, frame_ms, draws, tris_str, nodes]
	if fps >= 55:
		_perf_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55))
	elif fps >= 30:
		_perf_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.35))
	else:
		_perf_lbl.add_theme_color_override("font_color", Color(0.98, 0.38, 0.35))


func _update_context_prompt(p: Player) -> void:
	if p.is_dead:
		_prompt_lbl.text = "ELIMINATED — Respawning in %.1fs..." % maxf(0.0, p.respawn_timer)
		return
	var b_id := p.get_active_build_structure_id()
	if b_id != "":
		var stats := TechTree.get_structure_stats(b_id)
		var b_name := str(stats.get("name", b_id))
		var cost_str := _format_cost_str(stats.get("cost", {}))
		var placement := p.get_build_placement_preview(b_id)
		if bool(placement.get("valid", false)):
			if b_id == "smelter":
				_prompt_lbl.text = "BUILD: %s (%s) | [LMB] Place | [R] Rotate | [1-4] Cancel" % [b_name, cost_str]
			else:
				_prompt_lbl.text = "BUILD: %s (%s) | [LMB] Place | [R] Rotate | [5/B] Toggle Wall" % [b_name, cost_str]
		else:
			_prompt_lbl.text = "BUILD: %s (%s) — %s" % [b_name, cost_str, str(placement.get("reason", "Cannot place here."))]
		return
	var tn := _world.get_nearest_territory_node(p.global_position, 4.4)
	if tn:
		var res_label: String = GameConfig.RESOURCE_LABELS.get(tn.required_resource, tn.required_resource)
		if tn.owner_team == p.team:
			_prompt_lbl.text = "%s [ALLIED] — Build defenses inside 14m ring!" % tn.node_name
		elif tn.owner_team == GameConfig.TEAM_NONE:
			_prompt_lbl.text = "[E] Claim %s (%d %s)" % [tn.node_name, tn.base_cost, res_label]
		else:
			_prompt_lbl.text = "[E] STEAL %s (%d %s — 2x Enemy Cost!)" % [tn.node_name, tn.base_cost * 2, res_label]
		return

	var gp := _world.get_nearest_ground_pickup(p.global_position, 3.6)
	if gp:
		_prompt_lbl.text = "[E / LMB] Pick up %s" % gp.get_label_text()
		return

	if p._camera != null:
		var space := _world.get_world_3d().direct_space_state
		var origin: Vector3 = p._camera.global_position
		var aim_dir: Vector3 = -p._camera.global_transform.basis.z
		var rq := PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * 4.5, 31 | ResourceNode.FIBER_COLLISION_LAYER)
		rq.exclude = [p.get_rid()]
		var r_hit := space.intersect_ray(rq)
		if not r_hit.is_empty():
			var hit_col: Object = r_hit["collider"]
			if hit_col is ResourceNode and not hit_col.depleted:
				if hit_col.resource_type == "wood":
					var t_name: String = str(ResourceNode.TREE_LABELS.get(hit_col.tree_variant, "Tree (Wood)"))
					_prompt_lbl.text = "[LMB with Axe] Chop %s" % t_name
					return
				if hit_col.resource_type in ResourceNode.FIBER_TYPES:
					var plant_name := "Tall Grass" if hit_col.resource_type == "tall_grass" else "Reeds"
					var cutter := ""
					if p.active_slot == 0:
						cutter = p.axe_tier_id
					elif p.active_slot == Player.SICKLE_SLOT and p.sickle_owned:
						cutter = "stone_sickle"
					var hit_position: Vector3 = r_hit["position"]
					if cutter.is_empty():
						_prompt_lbl.text = "Select an axe or sickle to cut %s for Plant Fiber" % plant_name
					elif origin.distance_to(hit_position) > float(TechTree.get_weapon_stats(cutter)["range"]):
						_prompt_lbl.text = "Move closer to cut %s" % plant_name
					else:
						_prompt_lbl.text = "[LMB] Cut %s for Plant Fiber" % plant_name
					return

	if p.axe_tier_id == "" and p.pick_tier_id == "":
		_prompt_lbl.text = "Gather Sticks & Stones [E], then craft Stone Axe & Pickaxe [C]!"
		return

	_prompt_lbl.text = "[M] Map  |  [Tab] Inventory  |  [T] Tech Tree  |  [C] Craft & Smelt  |  [1-7] Hotbar"


func _refresh_map_panel() -> void:
	if _map_panel == null or _world == null:
		return
	var r_pts: int = int(_world.scores.get(GameConfig.TEAM_RED, 0))
	var b_pts: int = int(_world.scores.get(GameConfig.TEAM_BLUE, 0))
	var secs: int = int(ceil(maxf(0.0, _world.time_remaining)))
	if _map_score_lbl:
		var tod_str: String = _world.get_time_of_day_label()
		_map_score_lbl.text = "CRIMSON: %d  |  COBALT: %d  |  %02d:%02d  |  %s" % [r_pts, b_pts, secs / 60, secs % 60, tod_str]

	var local_team: int = _world.local_player.team if _world.local_player else GameConfig.TEAM_NONE
	for nid in _world.territory_nodes:
		if not _map_node_rows.has(nid):
			continue
		var tn: TerritoryNode = _world.territory_nodes[nid]
		var row: Dictionary = _map_node_rows[nid]
		var sw: ColorRect = row["swatch"]
		var s_lbl: Label = row["status"]
		var t_col: Color = GameConfig.get_team_color(tn.owner_team)
		sw.color = t_col
		var res_label: String = str(GameConfig.RESOURCE_LABELS.get(tn.required_resource, tn.required_resource))
		if tn.owner_team == GameConfig.TEAM_NONE:
			s_lbl.text = "Neutral — Claim: %d %s" % [tn.base_cost, res_label]
			s_lbl.add_theme_color_override("font_color", Color(0.80, 0.83, 0.88))
		elif tn.owner_team == local_team:
			s_lbl.text = "%s (ALLIED) — +1 pt/s | Steal: %d %s" % [GameConfig.get_team_name(tn.owner_team), tn.base_cost * 2, res_label]
			s_lbl.add_theme_color_override("font_color", t_col.lightened(0.35))
		else:
			s_lbl.text = "%s (ENEMY) — Steal: %d %s (2x)" % [GameConfig.get_team_name(tn.owner_team), tn.base_cost * 2, res_label]
			s_lbl.add_theme_color_override("font_color", t_col.lightened(0.35))


func refresh_match_bar(scores: Dictionary, time_left: float, t_nodes: Dictionary) -> void:
	_score_red_lbl.text = "CRIMSON  %d" % int(scores.get(GameConfig.TEAM_RED, 0))
	_score_blue_lbl.text = "COBALT  %d" % int(scores.get(GameConfig.TEAM_BLUE, 0))
	var secs := int(ceil(maxf(0.0, time_left)))
	_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]
	if _clock_lbl != null and _world != null:
		_clock_lbl.text = _world.get_time_of_day_label()
		var h: float = _world.time_of_day_hours
		if _world.is_night_time():
			_clock_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.98))
			if _clock_icon != null and _icon_moon != null:
				_clock_icon.texture = _icon_moon
		elif (h >= 5.0 and h <= 7.5) or (h >= 16.5 and h <= 19.0):
			_clock_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.46))
			if _clock_icon != null and _icon_sun != null:
				_clock_icon.texture = _icon_sun
		else:
			_clock_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
			if _clock_icon != null and _icon_sun != null:
				_clock_icon.texture = _icon_sun
	for nid in t_nodes:
		if _node_pills.has(nid):
			var gem = _node_pills[nid]
			if gem is CanvasItem:
				gem.self_modulate = GameConfig.get_team_color(t_nodes[nid].owner_team)
	if _map_panel != null:
		_refresh_map_panel()


func refresh_player(p: Player) -> void:
	_hp_bar.value = p.hp
	if _hp_val_lbl != null:
		_hp_val_lbl.text = "%d / %d" % [p.hp, p.max_hp]
	var req_xp: int = GameConfig.get_xp_for_next_level(p.level)
	if _xp_bar:
		_xp_bar.max_value = req_xp
		_xp_bar.value = p.xp
	if _lvl_lbl:
		_lvl_lbl.text = "Lv.%d" % p.level
	if _xp_lbl:
		_xp_lbl.text = "XP %d/%d" % [p.xp, req_xp]
	_tp_lbl.text = "TP: %d" % p.tech_points
	var dr_pct: int = int(round(p.get_total_armor_reduction() * 100.0))
	_armor_lbl.text = "%d%%" % dr_pct
	var inv := p.inventory
	for rk: String in _hud_res_counts:
		var lbl: Label = _hud_res_counts[rk]
		lbl.text = str(int(inv.get(rk, 0)))
	_inv_lbl.text = "Wood:%d  Stone:%d  Hide:%d  Copper:%d  Tin:%d  Iron:%d  Bronze:%d  Arrows:%d  Yarrow:%d  Fiber:%d" % [
		int(inv.get("wood", 0)),
		int(inv.get("stone", 0)),
		int(inv.get("hide", 0)),
		int(inv.get("copper", 0)),
		int(inv.get("tin", 0)),
		int(inv.get("iron", 0)),
		int(inv.get("bronze", 0)),
		int(inv.get("arrows", 0)),
		int(inv.get("yarrow", 0)),
		int(inv.get("plant_fiber", 0)),
	]
	refresh_hotbar(p)
	if _tech_panel.visible:
		_rebuild_tech_tree()
	if _craft_panel.visible:
		_rebuild_crafting()
	if _inv_panel and _inv_panel.visible:
		_rebuild_inventory_panel()


func refresh_hotbar(p: Player) -> void:
	var axe_id := p.axe_tier_id if p.axe_tier_id != "" else "stone_axe"
	var pick_id := p.pick_tier_id if p.pick_tier_id != "" else "stone_pickaxe"
	var spear_id := p.spear_tier_id if p.spear_tier_id != "" else "spear"
	var wall_id := p.wall_variant if p.wall_variant in ["wood_palisade", "reinforced_wall"] else "wood_palisade"
	var arrows_n := int(p.inventory.get("arrows", 0))
	var slot_defs := [
		{"icon": axe_id, "avail": p.axe_tier_id != "", "tag": ("B.Axe" if p.axe_tier_id == "bronze_axe" else ("Axe" if p.axe_tier_id == "stone_axe" else "Empty")), "badge": ""},
		{"icon": pick_id, "avail": p.pick_tier_id != "", "tag": ("B.Pick" if p.pick_tier_id == "bronze_pickaxe" else ("Pick" if p.pick_tier_id == "stone_pickaxe" else "Empty")), "badge": ""},
		{"icon": spear_id, "avail": p.spear_tier_id != "", "tag": ("B.Spear" if p.spear_tier_id == "bronze_spear" else ("Spear" if p.spear_tier_id == "spear" else "Lock")), "badge": ""},
		{"icon": "light_bow", "avail": p.has_bow, "tag": ("Bow" if p.has_bow else "Lock"), "badge": ("x%d" % arrows_n if p.has_bow else "")},
		{"icon": wall_id, "avail": true, "tag": ("B.Wall" if wall_id == "reinforced_wall" else "Wall"), "badge": ""},
		{"icon": "smelter", "avail": p.unlocked_techs.has("bronze_smelter"), "tag": ("Smelt" if p.unlocked_techs.has("bronze_smelter") else "Lock"), "badge": ""},
		{"icon": "stone_sickle", "avail": p.sickle_owned, "tag": ("Sickle" if p.sickle_owned else "Empty"), "badge": ""},
	]
	var labels: Array[String] = []
	for i in range(slot_defs.size()):
		var sd: Dictionary = slot_defs[i]
		var is_active: bool = (i == p.active_slot)
		labels.append(("[%d:%s]" if is_active else "%d:%s") % [i + 1, str(sd["tag"])])
		if i < _hotbar_slots.size():
			var hs: Dictionary = _hotbar_slots[i]
			var panel: PanelContainer = hs["panel"]
			var icon_tr: TextureRect = hs["icon"]
			var tag_lbl: Label = hs["tag"]
			var badge_lbl: Label = hs["badge"]
			panel.add_theme_stylebox_override("panel", _slot_style_active if is_active else _slot_style_normal)
			var ipath := "res://assets/icons/%s.png" % str(sd["icon"])
			if ResourceLoader.exists(ipath):
				icon_tr.texture = load(ipath) as Texture2D
			var avail: bool = bool(sd["avail"])
			icon_tr.modulate = Color(1.0, 1.0, 1.0, 1.0) if avail else Color(0.45, 0.42, 0.38, 0.42)
			tag_lbl.text = str(sd["tag"])
			tag_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.62) if is_active else (Color(0.94, 0.90, 0.78) if avail else Color(0.62, 0.58, 0.52)))
			badge_lbl.text = str(sd["badge"])
	if _hotbar_lbl != null:
		_hotbar_lbl.text = "   ".join(labels)


func show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_timer = 2.8


func add_event(msg: String) -> void:
	_feed_lines.append(msg)
	if _feed_lines.size() > 5:
		_feed_lines.pop_front()
	_feed_lbl.text = "\n".join(_feed_lines)


func _rebuild_tech_tree() -> void:
	if not _world or not _world.local_player or _talent_tree_view == null:
		return
	var p := _world.local_player
	var req_xp: int = GameConfig.get_xp_for_next_level(p.level)
	if _tech_summary_lbl:
		var earned_tp: int = int(p.get("_tp_earned_total"))
		_tech_summary_lbl.text = "Level %d  |  XP: %d / %d  |  TP available: %d  |  Earned %d / %d this match (%d TP still earnable)" % [p.level, p.xp, req_xp, p.tech_points, earned_tp, GameConfig.MAX_TOTAL_TECH_POINTS, maxi(0, GameConfig.MAX_TOTAL_TECH_POINTS - earned_tp)]
	_talent_tree_view.rebuild(p.unlocked_techs, p.tech_points, func(tid: String):
		p.request_unlock_tech.rpc_id(1, tid)
	)


func _format_cost_str(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost:
		parts.append("%d %s" % [int(cost[k]), GameConfig.RESOURCE_LABELS.get(k, k)])
	return ", ".join(parts)


func _enter_structure_build_from_craft(struct_id: String) -> void:
	if not _world or not _world.local_player:
		return
	var s: Dictionary = TechTree.get_structure_stats(struct_id)
	_craft_panel.visible = false
	GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
	_world.local_player.enter_build_mode(struct_id)
	show_toast("Build mode: %s — aim & [LMB] to place, [R] to rotate." % str(s.get("name", struct_id)))


func _rebuild_crafting() -> void:
	for c in _craft_list.get_children():
		c.queue_free()
	if not _world or not _world.local_player:
		return
	var p := _world.local_player

	var near_smelter := _world.has_allied_smelter_nearby(p.team, p.global_position)
	var smelt_hint := ""
	if near_smelter:
		smelt_hint = "READY"
	elif p.unlocked_techs.has("bronze_smelter"):
		smelt_hint = "Place one below (or press [6]) & stand within 6m"
	else:
		smelt_hint = "Unlock Stone Smelter in [T] first"
	_smelt_status_lbl.text = "Stone Smelter (2 Copper + 1 Tin -> 2 Bronze) — " + smelt_hint
	_smelt_btn.disabled = not (near_smelter and TechTree.can_afford(p.inventory, {"copper": 2, "tin": 1}))

	var struct_hdr := Label.new()
	struct_hdr.text = "BUILD STRUCTURES (Direct Placement)"
	struct_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	struct_hdr.add_theme_font_size_override("font_size", 14)
	_craft_list.add_child(struct_hdr)

	for sid: String in ["smelter", "wood_palisade", "reinforced_wall"]:
		var s: Dictionary = TechTree.get_structure_stats(sid)
		if s.is_empty():
			continue
		var s_row := HBoxContainer.new()
		_craft_list.add_child(s_row)

		var s_info := Label.new()
		s_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_info.text = "%s — Cost: %s\n%s" % [str(s["name"]), _format_cost_str(s.get("cost", {})), str(s.get("desc", ""))]
		s_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s_row.add_child(s_info)

		var s_tech_ok := p.unlocked_techs.has(str(s.get("tech", "")))
		var s_afford := TechTree.can_afford(p.inventory, s.get("cost", {}))
		var s_btn := Button.new()
		s_btn.custom_minimum_size = Vector2(140, 36)
		s_btn.set_meta("struct_id", sid)
		if not s_tech_ok:
			s_btn.text = "Locked [T]"
			s_btn.disabled = true
		elif not s_afford:
			s_btn.text = "Need Res"
			s_btn.disabled = true
		else:
			s_btn.text = "Place [%s]" % str(s.get("hotkey", "5"))
			s_btn.pressed.connect(func(): _enter_structure_build_from_craft(sid))
		s_row.add_child(s_btn)

	var list_sep := HSeparator.new()
	_craft_list.add_child(list_sep)

	var recipe_hdr := Label.new()
	recipe_hdr.text = "CRAFT TOOLS, WEAPONS & ARMOR"
	recipe_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	recipe_hdr.add_theme_font_size_override("font_size", 14)
	_craft_list.add_child(recipe_hdr)

	for rid in TechTree.RECIPES:
		var r: Dictionary = TechTree.RECIPES[rid]
		var row := HBoxContainer.new()
		_craft_list.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.text = "%s — Cost: %s\n%s" % [r["name"], _format_cost_str(r["cost"]), r["desc"]]
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(info)

		var tech_ok := p.unlocked_techs.has(r["tech"])
		var afford := TechTree.can_afford(p.inventory, r["cost"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(140, 36)
		btn.set_meta("recipe_id", rid)
		if not tech_ok:
			btn.text = "Locked [T]"
			btn.disabled = true
		elif not afford:
			btn.text = "Need Res"
			btn.disabled = true
		else:
			btn.text = "Craft"
			btn.pressed.connect(func(): p.request_craft_item.rpc_id(1, rid))
		row.add_child(btn)


func _create_equip_slot_widget(slot_name: String) -> InventorySlot:
	var s := InventorySlot.new()
	s.slot_clicked.connect(_on_inventory_slot_clicked)
	s.gear_dropped.connect(_on_inventory_gear_dropped)
	s.setup_slot(
		"equip",
		slot_name,
		-1,
		"",
		0,
		"res://assets/icons/slot_%s.png" % slot_name,
		str(TechTree.EQUIP_SLOT_LABELS.get(slot_name, slot_name.capitalize()))
	)
	_equip_slots[slot_name] = s
	return s


func _rebuild_inventory_panel() -> void:
	if not _world or not _world.local_player or not _resource_grid or not _bag_grid:
		return
	var p: Player = _world.local_player

	if _inv_preview_rig != null:
		_inv_preview_rig.set_team(p.team)
		_inv_preview_rig.apply_equipment(p.equipment)

	# 1. Refresh 7 character equipment slots
	for s_name: String in TechTree.EQUIP_SLOTS:
		if _equip_slots.has(s_name):
			var slot_w: InventorySlot = _equip_slots[s_name]
			var eq_item: String = str(p.equipment.get(s_name, ""))
			slot_w.setup_slot(
				"equip",
				s_name,
				-1,
				eq_item,
				0,
				"res://assets/icons/slot_%s.png" % s_name,
				str(TechTree.EQUIP_SLOT_LABELS.get(s_name, s_name.capitalize()))
			)

	# Live character summary
	var dr_pct: int = int(round(p.get_total_armor_reduction() * 100.0))
	var w_id: String = str(p.equipment.get("weapon", ""))
	var w_name: String = str(TechTree.get_item_data(w_id).get("name", "Empty Hands")) if w_id != "" else "Empty Hands"
	var w_dmg: int = int(TechTree.get_weapon_stats(w_id if w_id != "" else "hands")["damage"])
	var off_id: String = str(p.equipment.get("off_hand", ""))
	var off_name: String = str(TechTree.get_item_data(off_id).get("name", "None")) if off_id != "" else "None"
	_inv_stats_lbl.text = "HP: %d/%d   |   Armor DR: %d%%\nWeapon: %s (%d DMG)   |   Off-Hand: %s" % [p.hp, p.max_hp, dr_pct, w_name, w_dmg, off_name]

	# 2. Refresh resource pouch icon tiles
	for c in _resource_grid.get_children():
		_resource_grid.remove_child(c)
		c.queue_free()
	for r_id: String in GameConfig.RESOURCE_LABELS:
		var r_slot := InventorySlot.new()
		r_slot.setup_slot("resource", "", -1, r_id, int(p.inventory.get(r_id, 0)), "", str(GameConfig.RESOURCE_LABELS.get(r_id, r_id)))
		_resource_grid.add_child(r_slot)

	# 3. Refresh 24-slot Gear Bag grid
	for c in _bag_grid.get_children():
		_bag_grid.remove_child(c)
		c.queue_free()
	for idx in range(24):
		var b_slot := InventorySlot.new()
		b_slot.slot_clicked.connect(_on_inventory_slot_clicked)
		b_slot.gear_dropped.connect(_on_inventory_gear_dropped)
		var b_item: String = p.bag_items[idx] if idx < p.bag_items.size() else ""
		b_slot.setup_slot("bag", "", idx, b_item, 0, "", "")
		_bag_grid.add_child(b_slot)


func _on_inventory_slot_clicked(slot_kind: String, slot_name: String, bag_index: int, item_id: String) -> void:
	if not _world or not _world.local_player or item_id == "":
		return
	var p: Player = _world.local_player
	if slot_kind == "bag":
		p.request_equip_bag_item.rpc_id(1, bag_index, "")
	elif slot_kind == "equip":
		p.request_unequip_slot.rpc_id(1, slot_name)


func _on_inventory_gear_dropped(payload: Dictionary, target_kind: String, target_slot: String) -> void:
	if not _world or not _world.local_player:
		return
	var p: Player = _world.local_player
	var src_kind: String = str(payload.get("source_kind", ""))
	if target_kind == "equip" and src_kind == "bag":
		p.request_equip_bag_item.rpc_id(1, int(payload.get("bag_index", -1)), target_slot)
	elif target_kind == "bag" and src_kind == "equip":
		p.request_unequip_slot.rpc_id(1, str(payload.get("source_slot", "")))


func show_match_over(win_team: int, final_scores: Dictionary) -> void:
	_tech_panel.visible = false
	_craft_panel.visible = false
	if _inv_panel:
		_inv_panel.visible = false
	if _map_panel:
		_map_panel.visible = false
	_end_panel.visible = true
	if win_team == GameConfig.TEAM_NONE:
		_end_title_lbl.text = "DRAW!"
	else:
		_end_title_lbl.text = "%s VICTORY!" % GameConfig.get_team_name(win_team).to_upper()
		_end_title_lbl.add_theme_color_override("font_color", GameConfig.get_team_color(win_team).lightened(0.2))
	_end_scores_lbl.text = "Crimson: %d pts   |   Cobalt: %d pts" % [
		int(final_scores.get(GameConfig.TEAM_RED, 0)),
		int(final_scores.get(GameConfig.TEAM_BLUE, 0)),
	]
