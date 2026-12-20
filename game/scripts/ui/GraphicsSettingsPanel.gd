extends VBoxContainer
class_name GraphicsSettingsPanel

var overall_opt: OptionButton = null
var technique_opts: Dictionary = {} # tech_id -> OptionButton
var _syncing: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build_ui()
	if GraphicsManager != null and not GraphicsManager.settings_changed.is_connected(sync_from_manager):
		GraphicsManager.settings_changed.connect(sync_from_manager)
	sync_from_manager()


func _exit_tree() -> void:
	if GraphicsManager != null and GraphicsManager.settings_changed.is_connected(sync_from_manager):
		GraphicsManager.settings_changed.disconnect(sync_from_manager)


func _build_ui() -> void:
	# Master overall preset bar + 1-click quick preset buttons
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	add_child(top_row)

	var o_lbl := Label.new()
	o_lbl.text = "Overall Quality:"
	o_lbl.add_theme_color_override("font_color", Color(0.92, 0.78, 0.45))
	o_lbl.custom_minimum_size = Vector2(126, 0)
	top_row.add_child(o_lbl)

	overall_opt = OptionButton.new()
	overall_opt.custom_minimum_size = Vector2(128, 30)
	for lbl: String in GraphicsManager.PRESET_LABELS:
		overall_opt.add_item(lbl)
	overall_opt.item_selected.connect(_on_overall_selected)
	top_row.add_child(overall_opt)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	for p_idx in range(3):
		var btn := Button.new()
		btn.text = "Set All %s" % GraphicsManager.QUALITY_LABELS[p_idx]
		btn.custom_minimum_size = Vector2(102, 30)
		var captured_idx: int = p_idx
		btn.pressed.connect(func():
			AudioManager.play_sfx_2d("ui_click", -6.0)
			GraphicsManager.apply_preset(captured_idx)
		)
		top_row.add_child(btn)

	add_child(HSeparator.new())

	# 2-column grid with all 10 individual graphical technique selectors
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)

	technique_opts.clear()
	for tech: Dictionary in GraphicsManager.TECHNIQUES:
		var tid: String = String(tech["id"])
		var tlabel: String = String(tech["label"])
		var tdesc: String = String(tech["desc"])

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		row.tooltip_text = tdesc
		grid.add_child(row)

		var lbl := Label.new()
		lbl.text = tlabel
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.tooltip_text = tdesc
		row.add_child(lbl)

		var opt := OptionButton.new()
		opt.custom_minimum_size = Vector2(98, 28)
		opt.tooltip_text = tdesc
		for ql: String in GraphicsManager.QUALITY_LABELS:
			opt.add_item(ql)
		var captured_id: String = tid
		opt.item_selected.connect(func(idx: int):
			if _syncing:
				return
			AudioManager.play_sfx_2d("ui_click", -8.0)
			GraphicsManager.set_setting(captured_id, idx)
		)
		row.add_child(opt)
		technique_opts[tid] = opt

	var hint := Label.new()
	hint.text = "Changes apply live and save automatically. Higher settings increase visual richness; lower settings boost FPS on modest GPUs."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	add_child(hint)


func _on_overall_selected(idx: int) -> void:
	if _syncing:
		return
	if idx >= GraphicsManager.QUALITY_LOW and idx <= GraphicsManager.QUALITY_HIGH:
		AudioManager.play_sfx_2d("ui_click", -6.0)
		GraphicsManager.apply_preset(idx)


func sync_from_manager() -> void:
	if GraphicsManager == null:
		return
	_syncing = true
	if overall_opt != null:
		overall_opt.selected = GraphicsManager.get_overall_preset()
	for tid_v in technique_opts.keys():
		var tid: String = String(tid_v)
		var opt: OptionButton = technique_opts[tid]
		if opt != null:
			opt.selected = GraphicsManager.get_setting(tid)
	_syncing = false
