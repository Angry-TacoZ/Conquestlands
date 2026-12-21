extends Control

var _name_edit: LineEdit
var _host_port_edit: LineEdit
var _mode_opt: OptionButton
var _cap_opt: OptionButton
var _time_opt: OptionButton
var _lan_ip_label: Label

var _join_ip_edit: LineEdit
var _join_port_edit: LineEdit

var _status_label: Label
var _red_list: Label
var _blue_list: Label
var _host_btn: Button
var _join_btn: Button
var _switch_btn: Button
var _start_btn: Button
var _leave_btn: Button
var _solo_team_opt: OptionButton
var _solo_btn: Button
var _music_slider: HSlider
var _music_pct_lbl: Label
var _sfx_slider: HSlider
var _sfx_pct_lbl: Label
var _gfx_quick_opt: OptionButton
var _graphics_modal: PanelContainer
var _graphics_settings_panel: GraphicsSettingsPanel
var _syncing_gfx: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	NetworkManager.lobby_updated.connect(_refresh_lobby)
	NetworkManager.connection_failed.connect(_on_conn_failed)
	NetworkManager.connection_succeeded.connect(_on_conn_ok)
	AudioManager.volumes_changed.connect(_on_audio_volumes_changed)
	_on_audio_volumes_changed(AudioManager.sfx_volume, AudioManager.music_volume)
	if GraphicsManager != null and not GraphicsManager.settings_changed.is_connected(_sync_gfx_quick_opt):
		GraphicsManager.settings_changed.connect(_sync_gfx_quick_opt)
	_sync_gfx_quick_opt()
	_refresh_lobby()
	if not NetworkManager.autotest_mp:
		AudioManager.play_music("menu_theme")


func _exit_tree() -> void:
	if GraphicsManager != null and GraphicsManager.settings_changed.is_connected(_sync_gfx_quick_opt):
		GraphicsManager.settings_changed.disconnect(_sync_gfx_quick_opt)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.11, 1.0)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 16)
	margin.add_child(root_vbox)

	# Header
	var title := Label.new()
	title.text = "CONQUESTLANDS"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.92, 0.72, 0.36))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_vbox.add_child(title)

	var sub := Label.new()
	sub.text = "First-Person Survival Crafting & Territorial Control (1v1 / 2v2)"
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_vbox.add_child(sub)

	# Player name bar
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Survivor Name:"
	name_row.add_child(name_lbl)

	_name_edit = LineEdit.new()
	_name_edit.text = "Survivor_%d" % (randi() % 90 + 10)
	_name_edit.custom_minimum_size = Vector2(220, 32)
	name_row.add_child(_name_edit)

	# Solo Playtest bar (no other player required)
	var solo_panel := PanelContainer.new()
	var solo_sb := StyleBoxFlat.new()
	solo_sb.bg_color = Color(0.14, 0.16, 0.21, 1.0)
	solo_sb.border_color = Color(0.55, 0.45, 0.25, 1.0)
	solo_sb.set_border_width_all(2)
	solo_sb.set_corner_radius_all(6)
	solo_sb.set_content_margin_all(10)
	solo_panel.add_theme_stylebox_override("panel", solo_sb)
	root_vbox.add_child(solo_panel)

	var solo_row := HBoxContainer.new()
	solo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	solo_row.add_theme_constant_override("separation", 12)
	solo_panel.add_child(solo_row)

	var solo_lbl := Label.new()
	solo_lbl.text = "SOLO PLAYTEST (No Other Player Needed):"
	solo_lbl.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	solo_row.add_child(solo_lbl)

	_solo_team_opt = OptionButton.new()
	_solo_team_opt.add_item("Crimson (Red)")
	_solo_team_opt.add_item("Cobalt (Blue)")
	_solo_team_opt.custom_minimum_size = Vector2(150, 32)
	solo_row.add_child(_solo_team_opt)

	_solo_btn = Button.new()
	_solo_btn.text = "Launch Solo Test"
	_solo_btn.custom_minimum_size = Vector2(170, 34)
	_solo_btn.pressed.connect(_on_solo_test_pressed)
	solo_row.add_child(_solo_btn)

	# 3-Column main area: Host | Join | Lobby Roster
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root_vbox.add_child(cols)

	# --- HOST PANEL ---
	var host_panel := _make_card(cols, "HOST MATCH (Listen Server)")
	_host_port_edit = _add_labeled_input(host_panel, "UDP Port:", str(GameConfig.DEFAULT_PORT))

	_mode_opt = _add_labeled_option(host_panel, "Match Mode:", ["1v1", "2v2"])
	_cap_opt = _add_labeled_option(host_panel, "Point Cap:", ["1500 pts", "3000 pts", "5000 pts"])
	_cap_opt.selected = 2
	_time_opt = _add_labeled_option(host_panel, "Match Timer:", ["15 min", "30 min", "60 min"])
	_time_opt.selected = 2

	_lan_ip_label = Label.new()
	_lan_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ips := NetworkManager.get_local_ipv4_addresses()
	_lan_ip_label.text = "LAN IPv4: " + (", ".join(ips) if not ips.is_empty() else "127.0.0.1")
	_lan_ip_label.add_theme_color_override("font_color", Color(0.65, 0.85, 0.95))
	host_panel.add_child(_lan_ip_label)

	_host_btn = Button.new()
	_host_btn.text = "Host Match"
	_host_btn.custom_minimum_size = Vector2(0, 38)
	_host_btn.pressed.connect(_on_host_pressed)
	host_panel.add_child(_host_btn)

	# --- JOIN PANEL ---
	var join_panel := _make_card(cols, "JOIN MATCH")
	_join_ip_edit = _add_labeled_input(join_panel, "Host IP:", "127.0.0.1")
	_join_port_edit = _add_labeled_input(join_panel, "Port:", str(GameConfig.DEFAULT_PORT))

	var join_hint := Label.new()
	join_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	join_hint.text = "Use 127.0.0.1 for same-PC testing, LAN IPv4 for a second PC on your network, or Tailscale/forwarded IP for online friends."
	join_hint.add_theme_color_override("font_color", Color(0.7, 0.74, 0.8))
	join_panel.add_child(join_hint)

	_join_btn = Button.new()
	_join_btn.text = "Join Match"
	_join_btn.custom_minimum_size = Vector2(0, 38)
	_join_btn.pressed.connect(_on_join_pressed)
	join_panel.add_child(_join_btn)

	# --- LOBBY PANEL ---
	var lobby_panel := _make_card(cols, "MATCH LOBBY")
	_red_list = Label.new()
	_red_list.text = "Crimson (Red):\n  (empty)"
	_red_list.add_theme_color_override("font_color", Color(0.95, 0.45, 0.42))
	lobby_panel.add_child(_red_list)

	_blue_list = Label.new()
	_blue_list.text = "Cobalt (Blue):\n  (empty)"
	_blue_list.add_theme_color_override("font_color", Color(0.45, 0.72, 0.98))
	lobby_panel.add_child(_blue_list)

	var lobby_btns := HBoxContainer.new()
	lobby_btns.add_theme_constant_override("separation", 8)
	lobby_panel.add_child(lobby_btns)

	_switch_btn = Button.new()
	_switch_btn.text = "Switch Team"
	_switch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switch_btn.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		NetworkManager.request_switch_team.rpc_id(1)
	)
	lobby_btns.add_child(_switch_btn)

	_leave_btn = Button.new()
	_leave_btn.text = "Disconnect"
	_leave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leave_btn.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		NetworkManager.leave_game()
	)
	lobby_btns.add_child(_leave_btn)

	_start_btn = Button.new()
	_start_btn.text = "Start Match"
	_start_btn.custom_minimum_size = Vector2(0, 42)
	_start_btn.pressed.connect(_on_start_pressed)
	lobby_panel.add_child(_start_btn)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = "Not connected. Host or Join a match."
	lobby_panel.add_child(_status_label)

	# Audio Mix bar (Music & SFX volume sliders)
	var audio_panel := PanelContainer.new()
	var audio_sb := StyleBoxFlat.new()
	audio_sb.bg_color = Color(0.13, 0.14, 0.18, 1.0)
	audio_sb.border_color = Color(0.32, 0.28, 0.22, 1.0)
	audio_sb.set_border_width_all(2)
	audio_sb.set_corner_radius_all(6)
	audio_sb.set_content_margin_all(10)
	audio_panel.add_theme_stylebox_override("panel", audio_sb)
	root_vbox.add_child(audio_panel)

	var audio_row := HBoxContainer.new()
	audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	audio_row.add_theme_constant_override("separation", 16)
	audio_panel.add_child(audio_row)

	var audio_hdr := Label.new()
	audio_hdr.text = "AUDIO MIX:"
	audio_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	audio_row.add_child(audio_hdr)

	var mus_lbl := Label.new()
	mus_lbl.text = "Music"
	audio_row.add_child(mus_lbl)

	_music_slider = HSlider.new()
	_music_slider.min_value = 0.0
	_music_slider.max_value = 1.0
	_music_slider.step = 0.05
	_music_slider.custom_minimum_size = Vector2(160, 20)
	_music_slider.value_changed.connect(func(val: float): AudioManager.set_music_volume(val))
	audio_row.add_child(_music_slider)

	_music_pct_lbl = Label.new()
	_music_pct_lbl.custom_minimum_size = Vector2(44, 0)
	audio_row.add_child(_music_pct_lbl)

	var sfx_lbl := Label.new()
	sfx_lbl.text = "SFX"
	audio_row.add_child(sfx_lbl)

	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 1.0
	_sfx_slider.step = 0.05
	_sfx_slider.custom_minimum_size = Vector2(160, 20)
	_sfx_slider.value_changed.connect(func(val: float): AudioManager.set_sfx_volume(val))
	audio_row.add_child(_sfx_slider)

	_sfx_pct_lbl = Label.new()
	_sfx_pct_lbl.custom_minimum_size = Vector2(44, 0)
	audio_row.add_child(_sfx_pct_lbl)

	var test_sfx_btn := Button.new()
	test_sfx_btn.text = "Test SFX"
	test_sfx_btn.pressed.connect(func(): AudioManager.play_sfx_2d("chop_wood", -2.0))
	audio_row.add_child(test_sfx_btn)

	var gfx_sep := VSeparator.new()
	audio_row.add_child(gfx_sep)

	var gfx_hdr := Label.new()
	gfx_hdr.text = "GRAPHICS:"
	gfx_hdr.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	audio_row.add_child(gfx_hdr)

	_gfx_quick_opt = OptionButton.new()
	_gfx_quick_opt.custom_minimum_size = Vector2(102, 28)
	for lbl: String in GraphicsManager.PRESET_LABELS:
		_gfx_quick_opt.add_item(lbl)
	_gfx_quick_opt.item_selected.connect(func(idx: int):
		if _syncing_gfx:
			return
		if idx >= GraphicsManager.QUALITY_LOW and idx <= GraphicsManager.QUALITY_HIGH:
			AudioManager.play_sfx_2d("ui_click", -6.0)
			GraphicsManager.apply_preset(idx)
	)
	audio_row.add_child(_gfx_quick_opt)

	var gfx_more_btn := Button.new()
	gfx_more_btn.text = "Graphics Options..."
	gfx_more_btn.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		if _graphics_modal != null:
			_graphics_modal.visible = true
			if _graphics_settings_panel != null:
				_graphics_settings_panel.sync_from_manager()
	)
	audio_row.add_child(gfx_more_btn)

	# Graphics Options Modal Overlay
	_graphics_modal = PanelContainer.new()
	_graphics_modal.visible = false
	_graphics_modal.set_anchors_preset(Control.PRESET_CENTER)
	_graphics_modal.custom_minimum_size = Vector2(740, 485)
	_graphics_modal.offset_left = -370
	_graphics_modal.offset_right = 370
	_graphics_modal.offset_top = -242
	_graphics_modal.offset_bottom = 243
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(0.10, 0.11, 0.14, 0.98)
	gsb.border_color = Color(0.75, 0.58, 0.28, 1.0)
	gsb.set_border_width_all(2)
	gsb.set_corner_radius_all(8)
	gsb.set_content_margin_all(18)
	_graphics_modal.add_theme_stylebox_override("panel", gsb)
	add_child(_graphics_modal)

	var g_vb := VBoxContainer.new()
	g_vb.add_theme_constant_override("separation", 12)
	_graphics_modal.add_child(g_vb)

	var g_hdr_row := HBoxContainer.new()
	g_vb.add_child(g_hdr_row)
	var g_title := Label.new()
	g_title.text = "GRAPHICS SETTINGS"
	g_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g_title.add_theme_font_size_override("font_size", 20)
	g_title.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	g_hdr_row.add_child(g_title)
	var g_close_top := Button.new()
	g_close_top.text = "Close"
	g_close_top.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		_graphics_modal.visible = false
	)
	g_hdr_row.add_child(g_close_top)

	_graphics_settings_panel = GraphicsSettingsPanel.new()
	_graphics_settings_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g_vb.add_child(_graphics_settings_panel)

	var g_close_btn := Button.new()
	g_close_btn.text = "Done"
	g_close_btn.custom_minimum_size = Vector2(0, 36)
	g_close_btn.pressed.connect(func():
		AudioManager.play_sfx_2d("ui_click", -6.0)
		_graphics_modal.visible = false
	)
	g_vb.add_child(g_close_btn)

	# Bottom Rules / Controls footer
	var footer := PanelContainer.new()
	root_vbox.add_child(footer)
	var f_lbl := Label.new()
	f_lbl.text = "RULES: Start empty-handed—gather ground Sticks/Stones [E] to craft Stone Axe & Pickaxe! Hunt Rabbits, Deer & Bears for Hide. Craft individual armor pieces & shields, equip in [Tab]! 5 Territory Nodes (+1 pt/sec); steal for 2x cost. | CONTROLS: WASD Move | LMB Action | E Gather/Claim | Tab Inventory | T Tech | C Craft | 1-6 Hotbar"
	f_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	f_lbl.add_theme_font_size_override("font_size", 13)
	footer.add_child(f_lbl)


func _make_card(parent: Control, header_text: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.18, 1.0)
	sb.border_color = Color(0.32, 0.28, 0.22, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var h := Label.new()
	h.text = header_text
	h.add_theme_font_size_override("font_size", 17)
	h.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	vb.add_child(h)
	return vb


func _add_labeled_input(parent: Control, label_txt: String, default_txt: String) -> LineEdit:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(95, 0)
	row.add_child(lbl)
	var edit := LineEdit.new()
	edit.text = default_txt
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	return edit


func _add_labeled_option(parent: Control, label_txt: String, items: Array[String]) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(95, 0)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		opt.add_item(it)
	row.add_child(opt)
	return opt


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
	var settings := _get_selected_match_settings()
	var err := NetworkManager.start_solo_test(_name_edit.text, team, settings, true)
	if err != OK:
		_status_label.text = "Failed to launch Solo Test Mode (error %d)." % err


func _on_join_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	var port := int(_join_port_edit.text)
	if port <= 0:
		port = GameConfig.DEFAULT_PORT
	_status_label.text = "Connecting to %s:%d..." % [_join_ip_edit.text, port]
	var err := NetworkManager.join_game(_join_ip_edit.text, port, _name_edit.text)
	if err != OK:
		_status_label.text = "Join failed (error %d)." % err


func _on_start_pressed() -> void:
	AudioManager.play_sfx_2d("ui_click", -6.0)
	NetworkManager.start_match()


func _on_conn_ok() -> void:
	_status_label.text = "Connected to host!"


func _on_conn_failed(reason: String) -> void:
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


func _sync_gfx_quick_opt() -> void:
	if _gfx_quick_opt == null or GraphicsManager == null:
		return
	_syncing_gfx = true
	_gfx_quick_opt.selected = GraphicsManager.get_overall_preset()
	_syncing_gfx = false


func _refresh_lobby() -> void:
	var connected := multiplayer.has_multiplayer_peer()
	var hosting := NetworkManager.is_host()
	_switch_btn.disabled = not connected
	_leave_btn.disabled = not connected
	_start_btn.disabled = not hosting

	var reds: Array[String] = []
	var blues: Array[String] = []
	for pid in NetworkManager.players:
		var p: Dictionary = NetworkManager.players[pid]
		var tag := "  - %s%s" % [p["name"], " (Host)" if int(pid) == 1 else ""]
		if int(p["team"]) == GameConfig.TEAM_RED:
			reds.append(tag)
		else:
			blues.append(tag)

	_red_list.text = "Crimson (Red):\n" + ("\n".join(reds) if not reds.is_empty() else "  (empty)")
	_blue_list.text = "Cobalt (Blue):\n" + ("\n".join(blues) if not blues.is_empty() else "  (empty)")

	if connected:
		var s := NetworkManager.match_settings
		_status_label.text = "Lobby [%s | Cap %d pts | %d min] — %d player(s) connected." % [
			s.get("mode", "1v1"),
			int(s.get("point_cap", GameConfig.DEFAULT_POINT_CAP)),
			int(float(s.get("match_duration_sec", 600.0)) / 60.0),
			NetworkManager.players.size(),
		]
