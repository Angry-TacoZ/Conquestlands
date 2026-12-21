extends Control

const TalentTreeViewScript = preload("res://scripts/ui/TalentTreeView.gd")
const SurvivorRigScript = preload("res://scripts/gameplay/SurvivorRig.gd")

var _world: World = null

var _score_red_lbl: Label
var _score_blue_lbl: Label
var _timer_lbl: Label
var _node_pills: Dictionary = {}

var _hp_bar: ProgressBar
var _stam_bar: ProgressBar
var _xp_bar: ProgressBar
var _lvl_lbl: Label
var _armor_lbl: Label
var _tp_lbl: Label
var _inv_lbl: Label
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
var _resource_row: HBoxContainer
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


func _build_hud() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Center Crosshair
	var cross := ColorRect.new()
	cross.color = Color(1, 1, 1, 0.85)
	cross.size = Vector2(6, 6)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position -= Vector2(3, 3)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cross)

	# Top Match Bar
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 180
	top_bar.offset_right = -180
	top_bar.offset_top = 10
	top_bar.offset_bottom = 62
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bar)

	# Top-Left Compact Performance Overlay (toggle with F3)
	_perf_panel = PanelContainer.new()
	_perf_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_perf_panel.offset_left = 14
	_perf_panel.offset_top = 10
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var perf_sb := StyleBoxFlat.new()
	perf_sb.bg_color = Color(0.06, 0.07, 0.09, 0.78)
	perf_sb.border_color = Color(0.32, 0.36, 0.42, 0.75)
	perf_sb.set_border_width_all(1)
	perf_sb.set_corner_radius_all(4)
	perf_sb.set_content_margin_all(6)
	_perf_panel.add_theme_stylebox_override("panel", perf_sb)
	add_child(_perf_panel)

	_perf_lbl = Label.new()
	_perf_lbl.add_theme_font_size_override("font_size", 12)
	_perf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.add_child(_perf_lbl)
	_refresh_perf_overlay()

	var top_hb := HBoxContainer.new()
	top_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hb.add_theme_constant_override("separation", 16)
	top_bar.add_child(top_hb)

	_score_red_lbl = Label.new()
	_score_red_lbl.text = "CRIMSON: 0 / 300"
	_score_red_lbl.add_theme_font_size_override("font_size", 18)
	_score_red_lbl.add_theme_color_override("font_color", Color(0.95, 0.4, 0.38))
	top_hb.add_child(_score_red_lbl)

	var pills_row := HBoxContainer.new()
	pills_row.add_theme_constant_override("separation", 6)
	top_hb.add_child(pills_row)
	for def in GameConfig.NODE_DEFINITIONS:
		var pill := ColorRect.new()
		pill.custom_minimum_size = Vector2(22, 22)
		pill.color = GameConfig.get_team_color(GameConfig.TEAM_NONE)
		pills_row.add_child(pill)
		_node_pills[def["id"]] = pill

	_timer_lbl = Label.new()
	_timer_lbl.text = "60:00"
	_timer_lbl.add_theme_font_size_override("font_size", 20)
	top_hb.add_child(_timer_lbl)

	_score_blue_lbl = Label.new()
	_score_blue_lbl.text = "COBALT: 0 / 300"
	_score_blue_lbl.add_theme_font_size_override("font_size", 18)
	_score_blue_lbl.add_theme_color_override("font_color", Color(0.4, 0.72, 0.98))
	top_hb.add_child(_score_blue_lbl)

	# Top-Right Event Feed
	var feed_box := PanelContainer.new()
	feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed_box.offset_left = -330
	feed_box.offset_right = -14
	feed_box.offset_top = 74
	feed_box.offset_bottom = 200
	feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(feed_box)

	_feed_lbl = Label.new()
	_feed_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feed_lbl.add_theme_font_size_override("font_size", 13)
	_feed_lbl.text = "Match started! Claim nodes with [E]."
	feed_box.add_child(_feed_lbl)

	# Bottom-Left Player Stats + Inventory
	var stats_box := PanelContainer.new()
	stats_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stats_box.offset_left = 14
	stats_box.offset_right = 370
	stats_box.offset_top = -202
	stats_box.offset_bottom = -14
	stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stats_box)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	stats_box.add_child(svb)

	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.custom_minimum_size = Vector2(0, 20)
	svb.add_child(_hp_bar)

	_stam_bar = ProgressBar.new()
	_stam_bar.max_value = 100
	_stam_bar.value = 100
	_stam_bar.custom_minimum_size = Vector2(0, 14)
	svb.add_child(_stam_bar)

	_xp_bar = ProgressBar.new()
	_xp_bar.max_value = GameConfig.get_xp_for_next_level(1)
	_xp_bar.value = 0
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 12)
	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.11, 0.12, 0.16, 0.95)
	xp_bg.set_corner_radius_all(3)
	var xp_fill := StyleBoxFlat.new()
	xp_fill.bg_color = Color(0.92, 0.72, 0.24, 0.96)
	xp_fill.set_corner_radius_all(3)
	_xp_bar.add_theme_stylebox_override("background", xp_bg)
	_xp_bar.add_theme_stylebox_override("fill", xp_fill)
	svb.add_child(_xp_bar)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 10)
	svb.add_child(meta_row)
	_lvl_lbl = Label.new()
	_lvl_lbl.text = "Lv.1 | XP: 0/100"
	_lvl_lbl.add_theme_color_override("font_color", Color(0.96, 0.84, 0.42))
	_lvl_lbl.add_theme_font_size_override("font_size", 13)
	meta_row.add_child(_lvl_lbl)
	_armor_lbl = Label.new()
	_armor_lbl.text = "Armor: 0%"
	_armor_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armor_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta_row.add_child(_armor_lbl)
	_tp_lbl = Label.new()
	_tp_lbl.text = "TP: 2"
	_tp_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	meta_row.add_child(_tp_lbl)

	_inv_lbl = Label.new()
	_inv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inv_lbl.add_theme_font_size_override("font_size", 13)
	_inv_lbl.text = "Wood: 0 | Stone: 0 | Hide: 0 | Copper: 0 | Tin: 0 | Bronze: 0 | Arrows: 0"
	svb.add_child(_inv_lbl)

	# Bottom-Center Prompt + Hotbar
	_prompt_lbl = Label.new()
	_prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_lbl.offset_left = -280
	_prompt_lbl.offset_right = 280
	_prompt_lbl.offset_top = -125
	_prompt_lbl.offset_bottom = -95
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 16)
	_prompt_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.55))
	add_child(_prompt_lbl)

	var hotbar_box := PanelContainer.new()
	hotbar_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_box.offset_left = -390
	hotbar_box.offset_right = 390
	hotbar_box.offset_top = -76
	hotbar_box.offset_bottom = -14
	hotbar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hotbar_box)

	_hotbar_lbl = Label.new()
	_hotbar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hotbar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hotbar_lbl.add_theme_font_size_override("font_size", 14)
	hotbar_box.add_child(_hotbar_lbl)

	# Center-Top Toast
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -260
	_toast_lbl.offset_right = 260
	_toast_lbl.offset_top = 80
	_toast_lbl.offset_bottom = 112
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 17)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	add_child(_toast_lbl)

	# --- TALENT TREE MODAL (T) ---
	_tech_panel = _make_modal("TALENT TREE [T] — Spend Tech Points (Tier N = N TP)", Vector2(1180, 600))
	var tech_root: VBoxContainer = _tech_panel.get_child(0)
	_tech_summary_lbl = Label.new()
	_tech_summary_lbl.text = "Level 1  |  XP: 0 / 100  |  Available Tech Points: 2  |  Unlock Tier 1 in a branch before advancing to Tier 2+"
	_tech_summary_lbl.add_theme_font_size_override("font_size", 13)
	_tech_summary_lbl.add_theme_color_override("font_color", Color(0.95, 0.84, 0.45))
	tech_root.add_child(_tech_summary_lbl)
	var tech_scroll := ScrollContainer.new()
	tech_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tech_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tech_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tech_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tech_root.add_child(tech_scroll)
	_talent_tree_view = TalentTreeViewScript.new()
	tech_scroll.add_child(_talent_tree_view)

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

	_resource_row = HBoxContainer.new()
	_resource_row.add_theme_constant_override("separation", 6)
	bag_panel.add_child(_resource_row)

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
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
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
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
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
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.14, 0.95)
	sb.border_color = Color(0.75, 0.58, 0.28, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	p.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var lbl := Label.new()
	lbl.text = title_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 19)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.76, 0.42))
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
		var lbl := "Stick (+2 Wood)" if gp.pickup_kind == "stick" else "Loose Stone (+2 Stone)"
		_prompt_lbl.text = "[E / LMB] Pick up %s" % lbl
		return

	if p._camera != null:
		var space := _world.get_world_3d().direct_space_state
		var origin: Vector3 = p._camera.global_position
		var aim_dir: Vector3 = -p._camera.global_transform.basis.z
		var rq := PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * 4.5, 4)
		var r_hit := space.intersect_ray(rq)
		if not r_hit.is_empty():
			var hit_col: Object = r_hit["collider"]
			if hit_col is ResourceNode and not hit_col.depleted and hit_col.resource_type == "wood":
				var t_name: String = str(ResourceNode.TREE_LABELS.get(hit_col.tree_variant, "Tree (Wood)"))
				_prompt_lbl.text = "[LMB with Axe] Chop %s" % t_name
				return

	if p.axe_tier_id == "" and p.pick_tier_id == "":
		_prompt_lbl.text = "Gather Sticks & Stones [E], then craft Stone Axe & Pickaxe [C]!"
		return

	_prompt_lbl.text = "[M] Map  |  [Tab] Inventory  |  [T] Tech Tree  |  [C] Craft & Smelt  |  [1-6] Hotbar"


func _refresh_map_panel() -> void:
	if _map_panel == null or _world == null:
		return
	var cap: int = _world.point_cap
	var r_pts: int = int(_world.scores.get(GameConfig.TEAM_RED, 0))
	var b_pts: int = int(_world.scores.get(GameConfig.TEAM_BLUE, 0))
	var secs: int = int(ceil(maxf(0.0, _world.time_remaining)))
	if _map_score_lbl:
		_map_score_lbl.text = "CRIMSON: %d/%d  |  COBALT: %d/%d  |  %02d:%02d" % [r_pts, cap, b_pts, cap, secs / 60, secs % 60]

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
	var cap: int = _world.point_cap if _world else GameConfig.DEFAULT_POINT_CAP
	_score_red_lbl.text = "CRIMSON: %d / %d" % [int(scores.get(GameConfig.TEAM_RED, 0)), cap]
	_score_blue_lbl.text = "COBALT: %d / %d" % [int(scores.get(GameConfig.TEAM_BLUE, 0)), cap]
	var secs := int(ceil(maxf(0.0, time_left)))
	_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]
	for nid in t_nodes:
		if _node_pills.has(nid):
			_node_pills[nid].color = GameConfig.get_team_color(t_nodes[nid].owner_team)
	if _map_panel != null:
		_refresh_map_panel()


func refresh_player(p: Player) -> void:
	_hp_bar.value = p.hp
	var req_xp: int = GameConfig.get_xp_for_next_level(p.level)
	if _xp_bar:
		_xp_bar.max_value = req_xp
		_xp_bar.value = p.xp
	if _lvl_lbl:
		_lvl_lbl.text = "Lv.%d | XP: %d/%d" % [p.level, p.xp, req_xp]
	_tp_lbl.text = "TP: %d" % p.tech_points
	var dr_pct: int = int(round(p.get_total_armor_reduction() * 100.0))
	_armor_lbl.text = "Armor: %d%%" % dr_pct
	var inv := p.inventory
	_inv_lbl.text = "Wood:%d  Stone:%d  Hide:%d  Copper:%d  Tin:%d  Bronze:%d  Arrows:%d" % [
		int(inv.get("wood", 0)),
		int(inv.get("stone", 0)),
		int(inv.get("hide", 0)),
		int(inv.get("copper", 0)),
		int(inv.get("tin", 0)),
		int(inv.get("bronze", 0)),
		int(inv.get("arrows", 0)),
	]
	refresh_hotbar(p)
	if _tech_panel.visible:
		_rebuild_tech_tree()
	if _craft_panel.visible:
		_rebuild_crafting()
	if _inv_panel and _inv_panel.visible:
		_rebuild_inventory_panel()


func refresh_hotbar(p: Player) -> void:
	var axe_lbl := "BronzeAxe" if p.axe_tier_id == "bronze_axe" else ("StoneAxe" if p.axe_tier_id == "stone_axe" else "Axe(Empty)")
	var pick_lbl := "BronzePick" if p.pick_tier_id == "bronze_pickaxe" else ("StonePick" if p.pick_tier_id == "stone_pickaxe" else "Pick(Empty)")
	var spear_lbl := "BronzeSpear" if p.spear_tier_id == "bronze_spear" else ("StoneSpear" if p.spear_tier_id == "spear" else "Spear(Locked)")
	var labels := [
		"1:" + axe_lbl,
		"2:" + pick_lbl,
		"3:" + spear_lbl,
		"4:" + ("Bow" if p.has_bow else "Bow(Locked)"),
		"5:" + ("BronzeWall" if p.wall_variant == "reinforced_wall" else "Palisade"),
		"6:" + ("Smelter" if p.unlocked_techs.has("bronze_smelter") else "Smelter(Locked)"),
	]
	for i in range(labels.size()):
		if i == p.active_slot:
			labels[i] = "[" + labels[i] + "]"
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
		_tech_summary_lbl.text = "Level %d  |  XP: %d / %d  |  Available Tech Points: %d  |  Unlock a Tier 1 node in a branch before advancing to Tier 2+" % [p.level, p.xp, req_xp, p.tech_points]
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
	if not _world or not _world.local_player or not _resource_row or not _bag_grid:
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

	# 2. Refresh 7 Resources Pouch icon tiles
	for c in _resource_row.get_children():
		_resource_row.remove_child(c)
		c.queue_free()
	for r_id: String in ["wood", "stone", "hide", "copper", "tin", "bronze", "arrows"]:
		var r_slot := InventorySlot.new()
		r_slot.setup_slot("resource", "", -1, r_id, int(p.inventory.get(r_id, 0)), "", str(GameConfig.RESOURCE_LABELS.get(r_id, r_id)))
		_resource_row.add_child(r_slot)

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
