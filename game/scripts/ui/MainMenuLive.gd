extends Node3D
## Live main menu: lobby flow restyled with the in-game HUD design
## language (Cinzel/Alegreya, carved-oak 9-slice plates, gold trim)
## over a live preview world. Flow handlers mirror the former MainMenu.gd.

const WORLD_PATH := "res://scenes/world.tscn"

var _font_display: Font
var _font_body: Font
var _font_body_bold: Font
var _slot_normal: StyleBox
var _slot_active: StyleBox
var _plate_style: StyleBox
var _banner_style: StyleBox

var _name_edit: LineEdit
var _status_label: Label
var _nav_buttons: Dictionary = {}
var _panels: Dictionary = {}

var _solo_team_opt: OptionButton
var _solo_gender_opt: OptionButton
var _host_port_edit: LineEdit
var _mode_opt: OptionButton
var _cap_opt: OptionButton
var _time_opt: OptionButton
var _lan_ip_label: Label
var _join_ip_edit: LineEdit
var _join_port_edit: LineEdit

var _red_label: Label
var _blue_label: Label
var _switch_btn: Button
var _gender_btn: Button
var _leave_btn: Button
var _start_btn: Button

var _controls_lbl: Label
var _music_slider: HSlider
var _music_pct_lbl: Label
var _sfx_slider: HSlider
var _sfx_pct_lbl: Label
var _join_pending: bool = false
var _join_pending_text: String = ""
var _graphics_modal: PanelContainer
var _graphics_settings_panel: GraphicsSettingsPanel
var _ui_layer: CanvasLayer
var _loading_overlay: LoadingOverlay
var _preview_loading: bool = false
var _preview_chunked: bool = true
var _preview_finish_started: bool = false
var _preview_load_msec: int = 0
var _live_world: World
var _live_cam: Camera3D
var _live_center: Vector3 = Vector3.ZERO
var _orbit_angle: float = 0.6
var _orbit_radius: float = 26.0
var _tour_stops: Array = []
var _tour_index: int = 0
var _tour_timer: float = 0.0
var _cam_anchor: Vector3 = Vector3.ZERO
var _tour_radius_now: float = 26.0
var _tour_height_now: float = 6.5
var _tour_label: Label
var _capture_mode: bool = false
var _gfx_orig: Dictionary = {}
var _gfx_menu: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_load_fonts_and_styles()
	_apply_menu_preset()
	_build_ui()
	_build_loading_overlay()
	NetworkManager.lobby_updated.connect(_refresh_lobby)
	NetworkManager.connection_failed.connect(_on_conn_failed)
	NetworkManager.connection_succeeded.connect(_on_conn_ok)
	AudioManager.volumes_changed.connect(_on_audio_volumes_changed)
	_on_audio_volumes_changed(AudioManager.sfx_volume, AudioManager.music_volume)
	_refresh_lobby()
	_start_live_world()
	if not NetworkManager.autotest_mp:
		AudioManager.play_music("menu_theme")
	_show_panel("solo", true)
	_capture_mode = "--draft-capture" in OS.get_cmdline_user_args()
	if _capture_mode:
		_capture_sequence()


func _load_fonts_and_styles() -> void:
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
	_slot_normal = _nine_patch("res://assets/ui/hud_slot_frame.png", 14, 14, 4, 4)
	_slot_active = _nine_patch("res://assets/ui/hud_slot_active.png", 14, 14, 4, 4)
	_plate_style = _nine_patch("res://assets/ui/hud_plate_panel.png", 18, 18, 18, 14)
	_banner_style = _nine_patch("res://assets/ui/hud_banner_top.png", 18, 16, 22, 10)


func _nine_patch(tex_path: String, margin_h: int, margin_v: int, pad_h: int, pad_v: int) -> StyleBox:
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


func _make_theme() -> Theme:
	var t := Theme.new()
	if _font_body != null:
		t.default_font = _font_body
		t.default_font_size = 14
	t.set_color("font_color", "Label", Color(0.94, 0.90, 0.80))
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
	t.set_stylebox("focus", "Button", btn_hov)
	t.set_stylebox("disabled", "Button", btn_dis)
	t.set_color("font_color", "Button", Color(0.96, 0.91, 0.78))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.96, 0.84))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.51, 0.45))
	if _font_body_bold != null:
		t.set_font("font", "Button", _font_body_bold)
	var edit_sb := StyleBoxFlat.new()
	edit_sb.bg_color = Color(0.10, 0.08, 0.06, 0.97)
	edit_sb.border_color = Color(0.52, 0.40, 0.24, 1.0)
	edit_sb.set_border_width_all(1)
	edit_sb.set_corner_radius_all(4)
	edit_sb.content_margin_left = 10
	edit_sb.content_margin_right = 10
	edit_sb.content_margin_top = 5
	edit_sb.content_margin_bottom = 5
	var edit_focus := edit_sb.duplicate() as StyleBoxFlat
	edit_focus.border_color = Color(0.90, 0.70, 0.34, 1.0)
	t.set_stylebox("normal", "LineEdit", edit_sb)
	t.set_stylebox("focus", "LineEdit", edit_focus)
	t.set_stylebox("read_only", "LineEdit", edit_sb)
	t.set_color("font_color", "LineEdit", Color(0.97, 0.93, 0.82))
	t.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.56, 0.46))
	t.set_color("caret_color", "LineEdit", Color(0.95, 0.80, 0.45))
	t.set_color("selection_color", "LineEdit", Color(0.45, 0.34, 0.16, 0.9))
	var trough := StyleBoxFlat.new()
	trough.bg_color = Color(0.10, 0.08, 0.06, 0.97)
	trough.border_color = Color(0.52, 0.40, 0.24, 1.0)
	trough.set_border_width_all(1)
	trough.set_corner_radius_all(4)
	trough.content_margin_top = 4
	trough.content_margin_bottom = 4
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.78, 0.58, 0.27, 1.0)
	grab.set_corner_radius_all(4)
	grab.content_margin_left = 4
	grab.content_margin_right = 4
	grab.content_margin_top = 4
	grab.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", trough)
	t.set_stylebox("grabber_area", "HSlider", grab)
	t.set_stylebox("grabber_area_highlight", "HSlider", grab.duplicate())
	return t


func _label(text: String, size: int, color: Color, font_kind: String = "body", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	if font_kind == "display" and _font_display != null:
		l.add_theme_font_override("font", _font_display)
	elif font_kind == "bold" and _font_body_bold != null:
		l.add_theme_font_override("font", _font_body_bold)
	elif _font_body != null:
		l.add_theme_font_override("font", _font_body)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _outline(l: Label, sz: int = 5, off: int = 2) -> void:
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.04, 0.96))
	l.add_theme_constant_override("outline_size", sz)
	l.add_theme_color_override("font_shadow_color", Color(0.04, 0.03, 0.02, 0.72))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", off)


func _gold_rule() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 2)
	r.color = Color(0.68, 0.50, 0.25, 0.75)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _frame_button(text: String, min_h: float = 44.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	if _font_display != null:
		b.add_theme_font_override("font", _font_display)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color(0.97, 0.93, 0.80))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.84))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.96, 0.84))
	b.add_theme_stylebox_override("normal", _slot_normal)
	b.add_theme_stylebox_override("hover", _slot_active)
	b.add_theme_stylebox_override("pressed", _slot_active)
	b.add_theme_stylebox_override("focus", _slot_active)
	b.add_theme_stylebox_override("disabled", _slot_normal)
	return b


func _gold_button(text: String, min_h: float = 44.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	if _font_display != null:
		b.add_theme_font_override("font", _font_display)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.90))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.98, 0.90))
	b.add_theme_color_override("font_pressed_color", Color(0.97, 0.93, 0.80))
	b.add_theme_stylebox_override("normal", _slot_active)
	b.add_theme_stylebox_override("hover", _slot_active)
	b.add_theme_stylebox_override("pressed", _slot_normal)
	b.add_theme_stylebox_override("focus", _slot_active)
	b.add_theme_stylebox_override("disabled", _slot_normal)
	return b


func _nav_button(text: String, key: String) -> Button:
	var b := _frame_button(text, 44.0)
	b.pressed.connect(func() -> void: _show_panel(key))
	_nav_buttons[key] = b
	return b


func _labeled_row(parent: Control, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var lbl := _label(label_text, 14, Color(0.92, 0.82, 0.58), "bold", HORIZONTAL_ALIGNMENT_LEFT)
	lbl.custom_minimum_size = Vector2(118, 0)
	row.add_child(lbl)
	return row


func _input_row(parent: Control, label_text: String, default_text: String) -> LineEdit:
	var row := _labeled_row(parent, label_text)
	var edit := LineEdit.new()
	edit.text = default_text
	edit.custom_minimum_size = Vector2(0, 34)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _font_body != null:
		edit.add_theme_font_override("font", _font_body)
	edit.add_theme_font_size_override("font_size", 15)
	row.add_child(edit)
	return edit


func _option_row(parent: Control, label_text: String, items: Array[String]) -> OptionButton:
	var row := _labeled_row(parent, label_text)
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(0, 34)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		opt.add_item(it)
	row.add_child(opt)
	return opt


func _build_ui() -> void:
	var ui_layer := CanvasLayer.new()
	add_child(ui_layer)
	_ui_layer = ui_layer

	var grad := Gradient.new()
	grad.set_color(0, Color(0.04, 0.03, 0.02, 0.12))
	grad.set_color(1, Color(0.04, 0.03, 0.02, 0.62))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 16
	gt.height = 256
	gt.fill_from = Vector2(0.5, 0.20)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.fill = GradientTexture2D.FILL_LINEAR
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 28)
	margin.theme = _make_theme()
	ui_layer.add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	margin.add_child(root_vb)

	# Title banner with node gems flanking
	var banner_center := CenterContainer.new()
	root_vb.add_child(banner_center)
	_tour_label = _label("CRIMSON VILLAGE", 13, Color(0.92, 0.82, 0.58, 0.95), "display")
	_outline(_tour_label, 3, 1)
	root_vb.add_child(_tour_label)
	var banner_row := HBoxContainer.new()
	banner_row.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_row.add_theme_constant_override("separation", 14)
	banner_center.add_child(banner_row)
	var gem := TextureRect.new()
	if ResourceLoader.exists("res://assets/ui/hud_node_gem.png"):
		gem.texture = load("res://assets/ui/hud_node_gem.png") as Texture2D
	gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gem.custom_minimum_size = Vector2(34, 34)
	gem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gem.modulate = Color(1.0, 0.45, 0.40)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_row.add_child(gem)
	var banner := PanelContainer.new()
	banner.custom_minimum_size = Vector2(680, 0)
	banner.add_theme_stylebox_override("panel", _banner_style)
	banner_row.add_child(banner)
	var banner_gem := TextureRect.new()
	if ResourceLoader.exists("res://assets/ui/hud_node_gem.png"):
		banner_gem.texture = load("res://assets/ui/hud_node_gem.png") as Texture2D
	banner_gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_gem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner_gem.custom_minimum_size = Vector2(34, 34)
	banner_gem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banner_gem.modulate = Color(0.50, 0.72, 1.0)
	banner_gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_row.add_child(banner_gem)
	var banner_vb := VBoxContainer.new()
	banner_vb.add_theme_constant_override("separation", 1)
	banner.add_child(banner_vb)
	var title := _label("CONQUESTLANDS", 42, Color(0.97, 0.90, 0.68), "display")
	_outline(title, 7, 3)
	banner_vb.add_child(title)
	banner_vb.add_child(_label("FIRST-PERSON SURVIVAL & TERRITORIAL CONTROL", 13, Color(0.88, 0.82, 0.66), "bold"))

	# Main area: left nav plate + right content plate
	var main_row := HBoxContainer.new()
	main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 18)
	root_vb.add_child(main_row)

	var left_plate := PanelContainer.new()
	left_plate.custom_minimum_size = Vector2(296, 0)
	left_plate.add_theme_stylebox_override("panel", _plate_style)
	main_row.add_child(left_plate)
	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 10)
	left_plate.add_child(left_vb)
	left_vb.add_child(_label("SURVIVOR", 16, Color(0.95, 0.82, 0.45), "display", HORIZONTAL_ALIGNMENT_LEFT))
	_name_edit = LineEdit.new()
	_name_edit.text = "Survivor_%d" % (randi() % 90 + 10)
	_name_edit.custom_minimum_size = Vector2(0, 38)
	if _font_body != null:
		_name_edit.add_theme_font_override("font", _font_body)
	_name_edit.add_theme_font_size_override("font_size", 16)
	left_vb.add_child(_name_edit)
	left_vb.add_child(_gold_rule())
	left_vb.add_child(_nav_button("SOLO PLAYTEST", "solo"))
	left_vb.add_child(_nav_button("HOST MATCH", "host"))
	left_vb.add_child(_nav_button("JOIN MATCH", "join"))
	left_vb.add_child(_nav_button("OPTIONS", "options"))
	left_vb.add_child(_nav_button("QUIT", "quit"))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_vb.add_child(spacer)
	_status_label = _label("Not connected. Host or Join a match.", 12, Color(0.88, 0.84, 0.72), "body", HORIZONTAL_ALIGNMENT_LEFT)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_status_label.custom_minimum_size = Vector2(0, 52)
	left_vb.add_child(_status_label)

	var right_plate := PanelContainer.new()
	right_plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_plate.add_theme_stylebox_override("panel", _plate_style)
	main_row.add_child(right_plate)
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_plate.add_child(holder)
	_build_solo_panel(holder)
	_build_host_panel(holder)
	_build_join_panel(holder)
	_build_options_panel(holder)

	# Lobby bar
	var lobby_plate := PanelContainer.new()
	lobby_plate.add_theme_stylebox_override("panel", _nine_patch("res://assets/ui/hud_plate_panel.png", 18, 18, 14, 8))
	root_vb.add_child(lobby_plate)
	var lobby_row := HBoxContainer.new()
	lobby_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lobby_row.add_theme_constant_override("separation", 10)
	lobby_plate.add_child(lobby_row)
	lobby_row.add_child(_label("LOBBY", 15, Color(0.95, 0.82, 0.45), "display", HORIZONTAL_ALIGNMENT_LEFT))
	_red_label = _label("Crimson: —", 13, Color(0.99, 0.58, 0.52), "bold", HORIZONTAL_ALIGNMENT_LEFT)
	_red_label.custom_minimum_size = Vector2(140, 0)
	_red_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_red_label.clip_text = true
	lobby_row.add_child(_red_label)
	_blue_label = _label("Cobalt: —", 13, Color(0.55, 0.78, 1.0), "bold", HORIZONTAL_ALIGNMENT_LEFT)
	_blue_label.custom_minimum_size = Vector2(140, 0)
	_blue_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blue_label.clip_text = true
	lobby_row.add_child(_blue_label)
	_switch_btn = _frame_button("Switch Team", 34.0)
	_switch_btn.custom_minimum_size = Vector2(120, 34)
	_switch_btn.pressed.connect(_on_switch_pressed)
	lobby_row.add_child(_switch_btn)
	_gender_btn = _frame_button("Villager: Male", 34.0)
	_gender_btn.custom_minimum_size = Vector2(130, 34)
	_gender_btn.pressed.connect(_on_gender_pressed)
	lobby_row.add_child(_gender_btn)
	_leave_btn = _frame_button("Disconnect", 34.0)
	_leave_btn.custom_minimum_size = Vector2(124, 34)
	_leave_btn.pressed.connect(_on_leave_pressed)
	lobby_row.add_child(_leave_btn)
	_start_btn = _gold_button("START MATCH", 36.0)
	_start_btn.custom_minimum_size = Vector2(150, 36)
	_start_btn.pressed.connect(_on_start_pressed)
	lobby_row.add_child(_start_btn)

	banner.self_modulate = Color(1.0, 1.0, 1.0, 0.95)
	left_plate.self_modulate = Color(1.0, 1.0, 1.0, 0.85)
	right_plate.self_modulate = Color(1.0, 1.0, 1.0, 0.85)
	lobby_plate.self_modulate = Color(1.0, 1.0, 1.0, 0.85)




func _make_content_panel(holder: Control, key: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.visible = false
	holder.add_child(panel)
	_panels[key] = panel
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	return vb


func _panel_header(vb: VBoxContainer, text: String) -> void:
	var h := _label(text, 24, Color(0.95, 0.82, 0.45), "display", HORIZONTAL_ALIGNMENT_LEFT)
	_outline(h, 4, 2)
	vb.add_child(h)
	vb.add_child(_gold_rule())


func _build_solo_panel(holder: Control) -> void:
	var vb := _make_content_panel(holder, "solo")
	_panel_header(vb, "SOLO PLAYTEST")
	var desc := _label("No other player needed. Start a local match alone with the full world, the same rules, and a village behind your spawn pad.", 14, Color(0.92, 0.88, 0.76), "body", HORIZONTAL_ALIGNMENT_LEFT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)
	_solo_team_opt = _option_row(vb, "Team:", ["Crimson (Red)", "Cobalt (Blue)"])
	_solo_gender_opt = _option_row(vb, "Villager:", ["Male", "Female"])
	_solo_gender_opt.selected = 1 if NetworkManager.local_player_gender == "female" else 0
	var launch := _gold_button("LAUNCH SOLO TEST", 48.0)
	launch.pressed.connect(_on_solo_test_pressed)
	vb.add_child(launch)
	var hint := _label("Gather sticks and stones [E], craft a Stone Axe and Pickaxe [C], then claim territory nodes.", 12, Color(0.78, 0.74, 0.64), "body", HORIZONTAL_ALIGNMENT_LEFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)


func _build_host_panel(holder: Control) -> void:
	var vb := _make_content_panel(holder, "host")
	_panel_header(vb, "HOST MATCH")
	_host_port_edit = _input_row(vb, "UDP Port:", str(GameConfig.DEFAULT_PORT))
	_mode_opt = _option_row(vb, "Match Mode:", ["1v1", "2v2"])
	_cap_opt = _option_row(vb, "Point Cap:", ["1500 pts", "3000 pts", "5000 pts"])
	_cap_opt.selected = 2
	_time_opt = _option_row(vb, "Match Timer:", ["15 min", "30 min", "60 min"])
	_time_opt.selected = 2
	_lan_ip_label = _label("", 13, Color(0.85, 0.80, 0.64), "body", HORIZONTAL_ALIGNMENT_LEFT)
	_lan_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ips := NetworkManager.get_local_ipv4_addresses()
	_lan_ip_label.text = "LAN IPv4: " + (", ".join(ips) if not ips.is_empty() else "127.0.0.1")
	vb.add_child(_lan_ip_label)
	var host_btn := _gold_button("HOST MATCH", 46.0)
	host_btn.pressed.connect(_on_host_pressed)
	vb.add_child(host_btn)


func _build_join_panel(holder: Control) -> void:
	var vb := _make_content_panel(holder, "join")
	_panel_header(vb, "JOIN MATCH")
	_join_ip_edit = _input_row(vb, "Host IP:", "127.0.0.1")
	_join_port_edit = _input_row(vb, "Port:", str(GameConfig.DEFAULT_PORT))
	var hint := _label("Use 127.0.0.1 for same-PC testing, a LAN IPv4 address for a second PC on your network, or a Tailscale or forwarded IP for online friends.", 13, Color(0.82, 0.78, 0.68), "body", HORIZONTAL_ALIGNMENT_LEFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)
	var join_btn := _gold_button("JOIN MATCH", 46.0)
	join_btn.pressed.connect(_on_join_pressed)
	vb.add_child(join_btn)


func _build_options_panel(holder: Control) -> void:
	var vb := _make_content_panel(holder, "options")
	_graphics_modal = _panels["options"] as PanelContainer
	_panel_header(vb, "OPTIONS")
	var scroll := ScrollContainer.new()
	scroll.name = "OptionsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 12)
	scroll.add_child(inner)
	var gfx_panel := GraphicsSettingsPanel.new()
	_graphics_settings_panel = gfx_panel
	gfx_panel.name = "GraphicsSettingsPanel"
	gfx_panel.custom_minimum_size = Vector2(0, 376)
	inner.add_child(gfx_panel)
	inner.add_child(_gold_rule())
	var audio_hdr := _label("AUDIO MIX", 16, Color(0.95, 0.82, 0.45), "display", HORIZONTAL_ALIGNMENT_LEFT)
	_outline(audio_hdr, 4, 2)
	inner.add_child(audio_hdr)
	var music_row := _labeled_row(inner, "Music:")
	_music_slider = HSlider.new()
	_music_slider.min_value = 0.0
	_music_slider.max_value = 1.0
	_music_slider.step = 0.05
	_music_slider.custom_minimum_size = Vector2(160, 28)
	_music_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_slider.value_changed.connect(func(val: float) -> void: AudioManager.set_music_volume(val))
	music_row.add_child(_music_slider)
	_music_pct_lbl = _label("", 14, Color(0.94, 0.90, 0.80), "body", HORIZONTAL_ALIGNMENT_LEFT)
	_music_pct_lbl.custom_minimum_size = Vector2(44, 0)
	music_row.add_child(_music_pct_lbl)
	var sfx_row := _labeled_row(inner, "SFX:")
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 1.0
	_sfx_slider.step = 0.05
	_sfx_slider.custom_minimum_size = Vector2(160, 28)
	_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_slider.value_changed.connect(func(val: float) -> void: AudioManager.set_sfx_volume(val))
	sfx_row.add_child(_sfx_slider)
	_sfx_pct_lbl = _label("", 14, Color(0.94, 0.90, 0.80), "body", HORIZONTAL_ALIGNMENT_LEFT)
	_sfx_pct_lbl.custom_minimum_size = Vector2(44, 0)
	sfx_row.add_child(_sfx_pct_lbl)
	var test_row := HBoxContainer.new()
	inner.add_child(test_row)
	var test_spacer := Control.new()
	test_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	test_row.add_child(test_spacer)
	var test_btn := _frame_button("Test SFX", 32.0)
	test_btn.custom_minimum_size = Vector2(124, 32)
	test_btn.pressed.connect(func() -> void: AudioManager.play_sfx_2d("chop_wood", -2.0))
	test_row.add_child(test_btn)
	inner.add_child(_gold_rule())
	var controls_hdr := _label("CONTROLS", 16, Color(0.95, 0.82, 0.45), "display", HORIZONTAL_ALIGNMENT_LEFT)
	_outline(controls_hdr, 4, 2)
	inner.add_child(controls_hdr)
	_controls_lbl = _label("Mouse — Look around\nLMB — Action (hold with the bow to draw)\nWASD — Move · Shift — Sprint · Space — Jump / Swim up\nE — Gather / Interact\nTab — Inventory · M — Map · T — Technology · C — Craft\nB — Build mode · R — Rotate build · 1-6 — Hotbar slots\nEsc — Pause / Close panel", 13, Color(0.88, 0.84, 0.72), "body", HORIZONTAL_ALIGNMENT_LEFT)
	_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(_controls_lbl)


func _show_panel(key: String, silent: bool = false) -> void:
	if key == "quit":
		if not silent:
			AudioManager.play_sfx_2d("ui_click", -6.0)
		get_tree().quit()
		return
	for k in _panels.keys():
		(_panels[k] as Control).visible = (k == key)
	for k in _nav_buttons.keys():
		var b := _nav_buttons[k] as Button
		b.add_theme_stylebox_override("normal", _slot_active if k == key else _slot_normal)
	if key == "options":
		var gp := (_panels["options"] as Control).find_child("GraphicsSettingsPanel", true, false)
		if gp != null and gp.has_method("sync_from_manager"):
			gp.call("sync_from_manager")
	if not silent:
		AudioManager.play_sfx_2d("ui_click", -6.0)


func _get_selected_match_settings() -> Dictionary:
	var cap_vals := [1500, 3000, 5000]
	var time_vals := [900.0, 1800.0, 3600.0]
	return {
		"mode": "1v1" if _mode_opt.selected == 0 else "2v2",
		"point_cap": cap_vals[_cap_opt.selected],
		"match_duration_sec": time_vals[_time_opt.selected],
	}


func _on_host_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	var port := int(_host_port_edit.text)
	if port <= 0:
		port = GameConfig.DEFAULT_PORT
	var settings := _get_selected_match_settings()
	var err := NetworkManager.host_game(port, _name_edit.text, settings)
	if err == OK:
		_status_label.text = "Hosting on UDP %d. Waiting for players..." % port
	else:
		_status_label.text = "Failed to host on port %d (error %d)." % [port, err]


func _on_solo_test_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	var team := GameConfig.TEAM_RED if _solo_team_opt.selected == 0 else GameConfig.TEAM_BLUE
	var gender := "female" if (_solo_gender_opt != null and _solo_gender_opt.selected == 1) else "male"
	var settings := _get_selected_match_settings()
	var err := NetworkManager.start_solo_test(_name_edit.text, team, settings, true, gender)
	if err != OK:
		_status_label.text = "Failed to launch Solo Test Mode (error %d)." % err


func _on_join_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	var port := int(_join_port_edit.text)
	if port <= 0:
		port = GameConfig.DEFAULT_PORT
	_join_pending = true
	_join_pending_text = "Connecting to %s:%d..." % [_join_ip_edit.text, port]
	_status_label.text = _join_pending_text
	var err := NetworkManager.join_game(_join_ip_edit.text, port, _name_edit.text)
	if err != OK:
		_join_pending = false
		_status_label.text = "Join failed (error %d)." % err


func _on_start_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	NetworkManager.start_match()


func _on_switch_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	NetworkManager.request_switch_team.rpc_id(1)


func _on_gender_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	var connected: bool = multiplayer.has_multiplayer_peer() and not (multiplayer.get_multiplayer_peer() is OfflineMultiplayerPeer)
	if connected:
		NetworkManager.request_toggle_gender.rpc_id(1)
	else:
		NetworkManager.local_player_gender = "female" if NetworkManager.local_player_gender == "male" else "male"
		if _solo_gender_opt != null:
			_solo_gender_opt.selected = 1 if NetworkManager.local_player_gender == "female" else 0
		_refresh_lobby()


func _on_leave_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	_join_pending = false
	NetworkManager.leave_game()
	_refresh_lobby()


func _on_conn_ok() -> void:
	_join_pending = false
	_status_label.text = "Connected to host!"


func _on_conn_failed(reason: String) -> void:
	_join_pending = false
	_status_label.text = reason


func _on_audio_volumes_changed(sfx_vol: float, mus_vol: float) -> void:
	if _sfx_slider:
		_sfx_slider.set_value_no_signal(sfx_vol)
	if _sfx_pct_lbl:
		_sfx_pct_lbl.text = "%d%%" % int(round(sfx_vol * 100.0))
	if _music_slider:
		_music_slider.set_value_no_signal(mus_vol)
	if _music_pct_lbl:
		_music_pct_lbl.text = "%d%%" % int(round(mus_vol * 100.0))


func _refresh_lobby() -> void:
	if _switch_btn == null:
		return
	var connected: bool = multiplayer.has_multiplayer_peer() and not (multiplayer.get_multiplayer_peer() is OfflineMultiplayerPeer)
	var hosting := connected and NetworkManager.is_host()
	if connected:
		_join_pending = false
	_switch_btn.disabled = not connected
	if _gender_btn != null:
		var my_g: String = NetworkManager.local_player_gender
		var my_id: int = multiplayer.get_unique_id() if connected else 1
		if connected and NetworkManager.players.has(my_id):
			my_g = str(NetworkManager.players[my_id].get("gender", my_g))
		_gender_btn.text = "Villager: Female" if my_g == "female" else "Villager: Male"
		_gender_btn.disabled = false
	_leave_btn.disabled = not connected
	_start_btn.disabled = not hosting
	var reds: Array[String] = []
	var blues: Array[String] = []
	for pid in NetworkManager.players:
		var p: Dictionary = NetworkManager.players[pid]
		var g_tag: String = "[F]" if str(p.get("gender", "male")) == "female" else "[M]"
		var tag := "%s %s%s" % [p["name"], g_tag, " (Host)" if int(pid) == 1 else ""]
		if int(p["team"]) == GameConfig.TEAM_RED:
			reds.append(tag)
		else:
			blues.append(tag)
	_red_label.text = "Crimson: " + (", ".join(reds) if not reds.is_empty() else "—")
	_blue_label.text = "Cobalt: " + (", ".join(blues) if not blues.is_empty() else "—")
	if connected:
		var s := NetworkManager.match_settings
		_status_label.text = "Lobby [%s | Cap %d pts | %d min] — %d player(s) connected." % [
			s.get("mode", "1v1"),
			int(s.get("point_cap", 300)),
			int(float(s.get("match_duration_sec", 600.0)) / 60.0),
			NetworkManager.players.size(),
		]
	else:
		_status_label.text = _join_pending_text if _join_pending else "Not connected. Host or Join a match."


func _capture_sequence() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/menu-draft-check"))
	var waited: int = 0
	while _live_cam == null and waited < 900:
		await get_tree().process_frame
		waited += 1
	for i in range(30):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img1 := get_viewport().get_texture().get_image()
	var ok1: bool = img1.get_size() == Vector2i(1280, 720) and img1.save_png(ProjectSettings.globalize_path("res://../build/menu-draft-check/pr_menu_main.png")) == OK
	_show_panel("options", true)
	for i in range(15):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img2 := get_viewport().get_texture().get_image()
	var ok2: bool = img2.get_size() == Vector2i(1280, 720) and img2.save_png(ProjectSettings.globalize_path("res://../build/menu-draft-check/pr_menu_options.png")) == OK
	var sc := (_panels["options"] as Control).find_child("OptionsScroll", true, false) as ScrollContainer
	if sc != null:
		sc.scroll_vertical = 999999
	for i in range(8):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img3 := get_viewport().get_texture().get_image()
	var ok3: bool = img3.get_size() == Vector2i(1280, 720) and img3.save_png(ProjectSettings.globalize_path("res://../build/menu-draft-check/pr_menu_audio.png")) == OK
	_tour_advance()
	_cam_anchor = _tour_center_of(_tour_index)
	_tour_radius_now = _tour_radius_of(_tour_index)
	_tour_height_now = _tour_height_of(_tour_index)
	_place_cam(0.0, 0.016)
	for i in range(20):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img4 := get_viewport().get_texture().get_image()
	var ok4: bool = img4.get_size() == Vector2i(1280, 720) and img4.save_png(ProjectSettings.globalize_path("res://../build/menu-draft-check/pr_menu_tour.png")) == OK
	print("MENU_PROBE main=", ok1, " options=", ok2, " audio=", ok3, " tour=", ok4, " size=", img1.get_size())
	get_tree().quit(0 if ok1 and ok2 and ok3 and ok4 else 1)


func _build_loading_overlay() -> void:
	# Full-screen loading plate shown until the preview world is built and
	# has rendered a frame. Covers both the launch path (after the splash)
	# and return-to-menu from a match, where the menu used to appear
	# instantly but stay unclickable through the synchronous world build.
	if NetworkManager.autotest_mp or "--draft-capture" in OS.get_cmdline_user_args():
		return
	_loading_overlay = LoadingOverlay.new(2)
	add_child(_loading_overlay)


func _start_live_world() -> void:
	if NetworkManager.autotest_mp:
		return
	_preview_load_msec = Time.get_ticks_msec()
	if "--draft-capture" in OS.get_cmdline_user_args():
		_preview_chunked = false
		get_tree().create_timer(0.05).timeout.connect(_load_preview_world)
		return
	# Stream the world scene on a worker thread while the menu (behind
	# the loading overlay) stays responsive; instantiation still happens
	# on the main thread in _finish_load_preview_world.
	_preview_loading = true
	ResourceLoader.load_threaded_request(WORLD_PATH)


func _poll_preview_load() -> void:
	if not _preview_loading or _preview_finish_started:
		return
	var status := ResourceLoader.load_threaded_get_status(WORLD_PATH)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_preview_finish_started = true
		_finish_load_preview_world(ResourceLoader.load_threaded_get(WORLD_PATH) as PackedScene)
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_preview_finish_started = true
		_finish_load_preview_world(load(WORLD_PATH) as PackedScene)


func _load_preview_world() -> void:
	_finish_load_preview_world(load(WORLD_PATH) as PackedScene)


func _finish_load_preview_world(ws: PackedScene) -> void:
	if not is_inside_tree() or ws == null:
		return
	var w: World = ws.instantiate()
	w.preview_mode = true
	w.chunked_build = _preview_chunked
	add_child(w)
	_live_world = w
	if w.chunked_build:
		await w.build_complete
	if not is_inside_tree():
		return
	if w.hud:
		w.hud.visible = false
	w.set_time_of_day_hours(12.0, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_tour_stops()
	var cam := Camera3D.new()
	cam.name = "MenuOrbitCamera"
	cam.fov = 55.0
	cam.far = 2000.0
	add_child(cam)
	_live_cam = cam
	_orbit_angle = 0.6
	_tour_index = 0
	_tour_timer = 0.0
	_cam_anchor = _tour_center_of(0)
	_tour_radius_now = _tour_radius_of(0)
	_tour_height_now = _tour_height_of(0)
	_place_cam(0.0, 0.016)
	cam.current = true
	_update_tour_label()
	print("MENU_LIVE ready stops=", _tour_stops.size(), " center=", _cam_anchor, " in ", Time.get_ticks_msec() - _preview_load_msec, "ms")
	if _loading_overlay == null or not is_instance_valid(_loading_overlay):
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or _loading_overlay == null or not is_instance_valid(_loading_overlay):
		return
	var overlay_ref := _loading_overlay
	_loading_overlay = null
	overlay_ref.fade_out()



func _build_tour_stops() -> void:
	_tour_stops.clear()
	var pool: Array = []
	pool.append({"label": "COBALT VILLAGE", "x": GameConfig.CAMP_X + 16.0, "z": GameConfig.CAMP_Z, "radius": 17.0, "height": 6.5})
	for def_v in GameConfig.NODE_DEFINITIONS:
		var node_def: Dictionary = def_v
		var node_pos: Vector3 = node_def["pos"]
		pool.append({"label": "%s \u2014 CAPTURE NODE" % String(node_def.get("name", "Capture Node")).to_upper(), "x": node_pos.x, "z": node_pos.z, "radius": 12.0, "height": 5.0})
	var current := Vector2(-GameConfig.CAMP_X - 16.0, GameConfig.CAMP_Z)
	_tour_stops.append({"label": "CRIMSON VILLAGE", "x": current.x, "z": current.y, "radius": 17.0, "height": 6.5})
	while not pool.is_empty():
		var best_idx: int = 0
		var best_d: float = INF
		for i in range(pool.size()):
			var cand: Dictionary = pool[i]
			var d: float = current.distance_to(Vector2(float(cand["x"]), float(cand["z"])))
			if d < best_d:
				best_d = d
				best_idx = i
		var next_stop: Dictionary = pool[best_idx]
		pool.remove_at(best_idx)
		_tour_stops.append(next_stop)
		current = Vector2(float(next_stop["x"]), float(next_stop["z"]))


func _tour_center_of(i: int) -> Vector3:
	var s: Dictionary = _tour_stops[i]
	return Vector3(float(s["x"]), _live_world.get_terrain_height(float(s["x"]), float(s["z"])) + 2.0, float(s["z"]))


func _tour_radius_of(i: int) -> float:
	return float(_tour_stops[i]["radius"])


func _tour_height_of(i: int) -> float:
	return float(_tour_stops[i]["height"])


func _tour_label_of(i: int) -> String:
	return String(_tour_stops[i]["label"])


func _update_tour_label() -> void:
	if _tour_label != null:
		_tour_label.text = "\u2014 %s \u2014" % _tour_label_of(_tour_index)


func _tour_advance() -> void:
	if _tour_stops.is_empty():
		return
	_tour_index = (_tour_index + 1) % _tour_stops.size()
	_tour_timer = 0.0
	_update_tour_label()
	print("MENU_TOUR stop=", _tour_index, " label=", _tour_label_of(_tour_index))


func _place_cam(delta_angle: float, delta_time: float) -> void:
	_orbit_angle += delta_angle
	var target: Vector3 = _tour_center_of(_tour_index)
	_cam_anchor = _cam_anchor.move_toward(target, 28.0 * maxf(delta_time, 0.001))
	var k: float = 1.0 - exp(-0.6 * maxf(delta_time, 0.001))
	_tour_radius_now = lerpf(_tour_radius_now, _tour_radius_of(_tour_index), k)
	_tour_height_now = lerpf(_tour_height_now, _tour_height_of(_tour_index), k)
	var pos := _cam_anchor + Vector3(cos(_orbit_angle) * _tour_radius_now, 0.0, sin(_orbit_angle) * _tour_radius_now)
	var travel_blend: float = clampf(_cam_anchor.distance_to(target) / 80.0, 0.0, 1.0)
	var eff_h: float = lerpf(_tour_height_now, 16.0, travel_blend)
	pos.y = _live_world.get_terrain_height(pos.x, pos.z) + eff_h
	if _live_world.forest_ecosystem != null and _live_world.forest_ecosystem.sample_canopy(pos.x, pos.z) > 0.55:
		pos.y = maxf(pos.y, _live_world.get_terrain_height(pos.x, pos.z) + 14.0)
	_live_cam.global_position = pos
	_live_cam.look_at(_cam_anchor + Vector3(0.0, 1.5, 0.0), Vector3.UP)


func _process(delta: float) -> void:
	if _preview_loading:
		_poll_preview_load()
	if _live_cam == null or _live_world == null or _tour_stops.is_empty():
		return
	_tour_timer += delta
	var dwell: float = 6.0 if _capture_mode else 20.0
	if _tour_timer >= dwell:
		_tour_advance()
	_place_cam(delta * 0.045, delta)


func _apply_menu_preset() -> void:
	if GraphicsManager == null:
		return
	_gfx_orig = GraphicsManager.settings.duplicate(true)
	_gfx_menu = {
		"textures": GraphicsManager.QUALITY_HIGH,
		"shadows": GraphicsManager.QUALITY_HIGH,
		"ssao": GraphicsManager.QUALITY_HIGH,
		"ssil": GraphicsManager.QUALITY_HIGH,
		"aa": GraphicsManager.QUALITY_HIGH,
		"forest_lod": GraphicsManager.QUALITY_HIGH,
		"clutter": GraphicsManager.QUALITY_HIGH,
		"wind": GraphicsManager.QUALITY_HIGH,
		"water": GraphicsManager.QUALITY_HIGH,
		"sky_clouds": GraphicsManager.QUALITY_HIGH,
		"terrain": GraphicsManager.QUALITY_HIGH,
		"post_fx": GraphicsManager.QUALITY_HIGH,
	}
	for tid_v in _gfx_menu.keys():
		var tid: String = tid_v
		GraphicsManager.set_setting(tid, int(_gfx_menu[tid]), false)


func _exit_tree() -> void:
	if GraphicsManager == null or _gfx_orig.is_empty():
		return
	for tid_v in _gfx_menu.keys():
		var tid: String = tid_v
		if GraphicsManager.get_setting(tid) == int(_gfx_menu[tid]):
			GraphicsManager.set_setting(tid, int(_gfx_orig.get(tid, GraphicsManager.QUALITY_HIGH)), false)
