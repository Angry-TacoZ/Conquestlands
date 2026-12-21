extends Control
class_name TalentTreeView
## Technology tree styled after the reference mock: age column plates on
## top, branch lanes down the side, icon tiles joined by prereq connector
## lines, and a detail panel (right) with the unlock action. Clicking a
## tile selects it; the detail panel's button spends the TP.

const LEFT_MARGIN: float = 92.0
const HEADER_H: float = 44.0
const AGE_Y: float = 52.0
const AGE_H: float = 40.0
const TOP_MARGIN: float = 104.0
const CARD_W: float = 124.0
const CARD_H: float = 118.0
const COL_GAP: float = 14.0
const ROW_GAP: float = 10.0
const BRANCH_GAP: float = 12.0
const COLS: int = 6
const ROWS: int = 8
const DETAIL_W: float = 204.0
const ROMAN: Array[String] = ["0", "I", "II", "III", "IV", "V"]

var _unlocked: Array = []
var _tech_points: int = 0
var _unlock_cb: Callable = Callable()
var _close_cb: Callable = Callable()
var _selected: String = ""
var _node_cards: Dictionary = {} # tech_id -> {"root","sb","badge","cost_lbl","name_lbl"}
var _total_w: float = 0.0
var _total_h: float = 0.0
var _font_display: Font
var _font_body: Font

var _detail_name: Label
var _detail_icon: TextureRect
var _detail_glyph: Label
var _detail_badge: Label
var _detail_desc: Label
var _detail_btn: Button


func _init() -> void:
	_total_w = LEFT_MARGIN + float(COLS) * CARD_W + float(COLS - 1) * COL_GAP + 16.0 + DETAIL_W + 16.0
	_total_h = _row_y(ROWS - 1) + CARD_H + 16.0
	custom_minimum_size = Vector2(_total_w, _total_h)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_PASS
	_load_fonts()


func _load_fonts() -> void:
	if ResourceLoader.exists("res://assets/fonts/Cinzel-Variable.ttf"):
		var cinzel := load("res://assets/fonts/Cinzel-Variable.ttf") as Font
		if cinzel != null:
			var fv := FontVariation.new()
			fv.base_font = cinzel
			fv.variation_opentype = {"wght": 700}
			_font_display = fv
	if ResourceLoader.exists("res://assets/fonts/AlegreyaSans-Regular.ttf"):
		_font_body = load("res://assets/fonts/AlegreyaSans-Regular.ttf") as Font


func _row_y(row: int) -> float:
	var branch_breaks: int = int(floor(float(row) / 2.0))
	return TOP_MARGIN + float(row) * (CARD_H + ROW_GAP) + float(branch_breaks) * BRANCH_GAP


func _get_card_rect(col: int, row: int) -> Rect2:
	var x: float = LEFT_MARGIN + float(col) * (CARD_W + COL_GAP)
	var y: float = _row_y(row)
	return Rect2(x, y, CARD_W, CARD_H)


func _detail_x() -> float:
	return LEFT_MARGIN + float(COLS) * CARD_W + float(COLS - 1) * COL_GAP + 16.0


func rebuild(unlocked_list: Array, tech_points: int, on_unlock_cb: Callable, on_close_cb: Callable = Callable()) -> void:
	_unlocked = unlocked_list.duplicate()
	_tech_points = tech_points
	_unlock_cb = on_unlock_cb
	_close_cb = on_close_cb
	for c: Node in get_children():
		c.queue_free()
	_node_cards.clear()
	if _selected != "" and not TechTree.TECHS.has(_selected):
		_selected = ""

	_build_header_row()
	_build_branch_plates()
	_build_age_headers()
	_build_tiles()
	_build_detail_panel()

	if _selected == "":
		_selected = _default_selection()
	_refresh_card_styles()
	_update_detail_panel()
	queue_redraw()


func _default_selection() -> String:
	for tid_v in TechTree.TECHS.keys():
		var tid: String = String(tid_v)
		if bool(TechTree.can_unlock(tid, _unlocked, _tech_points).get("ok", false)):
			return tid
	for tid_v in TechTree.TECHS.keys():
		if bool(TechTree.TECHS[tid_v].get("implemented", false)):
			return String(tid_v)
	return ""


func _build_header_row() -> void:
	# Title and Close live in the HUD modal header; this row only carries
	# the TP badge above the detail panel (reference layout).
	var tp_plate := PanelContainer.new()
	tp_plate.position = Vector2(_detail_x(), 6.0)
	tp_plate.size = Vector2(104.0, 32.0)
	var tp_sb := StyleBoxFlat.new()
	tp_sb.bg_color = Color(0.36, 0.13, 0.12, 0.98)
	tp_sb.border_color = Color(0.85, 0.62, 0.25, 1.0)
	tp_sb.set_border_width_all(2)
	tp_sb.set_corner_radius_all(6)
	tp_plate.add_theme_stylebox_override("panel", tp_sb)
	tp_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tp_plate)
	var tp_lbl := Label.new()
	tp_lbl.text = "TP: %d" % _tech_points
	tp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tp_lbl.add_theme_font_size_override("font_size", 16)
	tp_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.80))
	tp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp_plate.add_child(tp_lbl)

	# Close lives in the HUD modal header (Close [Esc] / [T] toggle).


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = bg.lightened(0.18)
	btn.add_theme_stylebox_override("hover", hov)
	var dis := sb.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.10, 0.10, 0.11, 0.9)
	dis.border_color = Color(0.32, 0.34, 0.38, 0.9)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76))
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.62))


func _build_branch_plates() -> void:
	for br: Dictionary in TechTree.BRANCHES:
		var br_rows: Array = br["rows"]
		var r0: float = _row_y(int(br_rows[0]))
		var r1: float = _row_y(int(br_rows[br_rows.size() - 1])) + CARD_H
		var plate := PanelContainer.new()
		plate.position = Vector2(4.0, (r0 + r1) * 0.5 - 21.0)
		plate.size = Vector2(84.0, 42.0)
		var col: Color = br["color"] as Color
		var sb := StyleBoxFlat.new()
		var plate_bg: Color = col.darkened(0.55)
		plate_bg.a = 0.95
		sb.bg_color = plate_bg
		sb.border_color = col
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		plate.add_theme_stylebox_override("panel", sb)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(plate)
		var lbl := Label.new()
		var short_name: String = String(br["name"]).split(" &")[0]
		lbl.text = short_name
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _font_display != null:
			lbl.add_theme_font_override("font", _font_display)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", col.lightened(0.45))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(lbl)


func _build_age_headers() -> void:
	for era_v in TechTree.ERAS:
		var era: Dictionary = era_v
		var era_id: int = int(era.get("id", 0))
		var min_col: int = 99
		var max_col: int = -1
		for tid_v in TechTree.TECHS.keys():
			var t: Dictionary = TechTree.TECHS[tid_v]
			if int(t.get("era", 0)) == era_id:
				min_col = mini(min_col, int(t.get("col", 0)))
				max_col = maxi(max_col, int(t.get("col", 0)))
		if max_col < 0:
			continue
		var x0: float = _get_card_rect(min_col, 0).position.x
		var x1: float = _get_card_rect(max_col, 0).position.x + CARD_W
		var cx: float = (x0 + x1) * 0.5
		var plate := PanelContainer.new()
		var plate_w: float = clampf(x1 - x0, 116.0, 200.0)
		plate.position = Vector2(cx - plate_w * 0.5, AGE_Y)
		plate.size = Vector2(plate_w, AGE_H)
		var impl: bool = bool(era.get("implemented", false))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.14, 0.10, 0.98) if impl else Color(0.11, 0.12, 0.15, 0.92)
		sb.border_color = Color(0.85, 0.66, 0.30, 1.0) if impl else Color(0.34, 0.37, 0.43, 0.9)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(7)
		plate.add_theme_stylebox_override("panel", sb)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(plate)
		var lbl := Label.new()
		var era_name: String = String(era.get("name", ""))
		var era_short: String = era_name.split(": ")[1] if era_name.contains(": ") else era_name
		lbl.text = "AGE %d\n%s" % [era_id, era_short.to_upper()]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _font_display != null:
			lbl.add_theme_font_override("font", _font_display)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.80, 0.40) if impl else Color(0.55, 0.59, 0.66))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(lbl)


func _icon_for_tech(tid: String) -> Texture2D:
	for rid_v in TechTree.RECIPES.keys():
		var rid: String = String(rid_v)
		var recipe: Dictionary = TechTree.RECIPES[rid]
		if String(recipe.get("tech", "")) == tid:
			var item: Dictionary = TechTree.ITEM_DATA.get(rid, {})
			var path: String = String(item.get("icon", ""))
			if path != "" and ResourceLoader.exists(path):
				return load(path) as Texture2D
	var direct: Dictionary = TechTree.ITEM_DATA.get(tid, {})
	var direct_path: String = String(direct.get("icon", ""))
	if direct_path != "" and ResourceLoader.exists(direct_path):
		return load(direct_path) as Texture2D
	return null


func _build_tiles() -> void:
	var branch_color_map := {}
	for br: Dictionary in TechTree.BRANCHES:
		branch_color_map[String(br["id"])] = br["color"] as Color

	for tid_v in TechTree.TECHS.keys():
		var tid: String = String(tid_v)
		var t: Dictionary = TechTree.TECHS[tid]
		var col: int = int(t.get("col", 0))
		var row: int = int(t.get("row", 0))
		var tier: int = int(t.get("tier", 0))
		var impl: bool = bool(t.get("implemented", false))
		var br_col: Color = branch_color_map.get(String(t.get("branch", "")), Color(0.65, 0.70, 0.78))

		var root := Control.new()
		var rect: Rect2 = _get_card_rect(col, row)
		root.position = rect.position
		root.size = rect.size
		root.custom_minimum_size = rect.size
		root.mouse_filter = Control.MOUSE_FILTER_STOP

		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(2)
		var panel := PanelContainer.new()
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		panel.add_theme_stylebox_override("panel", sb)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(panel)

		var tex: Texture2D = _icon_for_tech(tid)
		if tex != null:
			var icon := TextureRect.new()
			icon.texture = tex
			icon.position = Vector2((CARD_W - 48.0) * 0.5, 6.0)
			icon.size = Vector2(48.0, 48.0)
			icon.custom_minimum_size = Vector2(48.0, 48.0)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(icon)
		else:
			var glyph := Label.new()
			glyph.text = ROMAN[clampi(tier, 0, 5)]
			glyph.position = Vector2(0.0, 12.0)
			glyph.size = Vector2(CARD_W, 44.0)
			glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			if _font_display != null:
				glyph.add_theme_font_override("font", _font_display)
			glyph.add_theme_font_size_override("font_size", 26)
			glyph.add_theme_color_override("font_color", br_col.lightened(0.25) if impl else Color(0.50, 0.54, 0.60))
			glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(glyph)

		var name_lbl := Label.new()
		var display_name: String = String(t.get("name", tid))
		if display_name.length() > 18:
			var words: PackedStringArray = display_name.split(" ")
			var mid: int = display_name.length() / 2
			var best: int = 0
			var acc: int = 0
			for wi in range(words.size() - 1):
				acc += words[wi].length() + 1
				if acc <= mid:
					best = wi + 1
			if best > 0 and best < words.size():
				display_name = " ".join(words.slice(0, best)) + "\n" + " ".join(words.slice(best))
		name_lbl.text = display_name
		name_lbl.position = Vector2(6.0, 58.0)
		name_lbl.size = Vector2(CARD_W - 12.0, 36.0)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.clip_text = true
		if _font_body != null:
			name_lbl.add_theme_font_override("font", _font_body)
		var name_font_size: int = 10 if String(t.get("name", "")).length() > 18 else 11
		name_lbl.add_theme_font_size_override("font_size", name_font_size)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(name_lbl)

		var cost_lbl := Label.new()
		cost_lbl.position = Vector2(6.0, 94.0)
		cost_lbl.size = Vector2(CARD_W - 12.0, 16.0)
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if _font_body != null:
			cost_lbl.add_theme_font_override("font", _font_body)
		cost_lbl.add_theme_font_size_override("font_size", 11)
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(cost_lbl)

		var badge := ColorRect.new()
		badge.position = Vector2(CARD_W - 17.0, 6.0)
		badge.size = Vector2(10.0, 10.0)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(badge)

		root.gui_input.connect(_on_card_gui_input.bind(tid))
		add_child(root)
		_node_cards[tid] = {"root": root, "sb": sb, "badge": badge, "cost_lbl": cost_lbl, "name_lbl": name_lbl}


func _on_card_gui_input(event: InputEvent, tid: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_tech(tid)


func _select_tech(tid: String) -> void:
	if _selected == tid:
		return
	_selected = tid
	_refresh_card_styles()
	_update_detail_panel()
	queue_redraw()


func _refresh_card_styles() -> void:
	for tid_v in _node_cards.keys():
		var tid: String = String(tid_v)
		var card: Dictionary = _node_cards[tid]
		var t: Dictionary = TechTree.TECHS[tid]
		var tier: int = int(t.get("tier", 0))
		var cost: int = int(t.get("cost_tp", 0))
		var impl: bool = bool(t.get("implemented", false))
		var is_unlocked: bool = _unlocked.has(tid)
		var can_buy: bool = bool(TechTree.can_unlock(tid, _unlocked, _tech_points).get("ok", false))
		var is_selected: bool = tid == _selected
		var sb: StyleBoxFlat = card["sb"]
		if is_selected:
			sb.bg_color = Color(0.26, 0.20, 0.11, 0.99)
			sb.border_color = Color(0.98, 0.82, 0.32, 1.0)
			sb.set_border_width_all(3)
		elif is_unlocked:
			sb.bg_color = Color(0.10, 0.20, 0.13, 0.97)
			sb.border_color = Color(0.38, 0.85, 0.48, 0.98)
			sb.set_border_width_all(2)
		elif can_buy:
			sb.bg_color = Color(0.19, 0.17, 0.11, 0.97)
			sb.border_color = Color(0.96, 0.78, 0.30, 1.0)
			sb.set_border_width_all(2)
		elif not impl:
			sb.bg_color = Color(0.08, 0.09, 0.12, 0.88)
			sb.border_color = Color(0.30, 0.33, 0.39, 0.7)
			sb.set_border_width_all(1)
		else:
			sb.bg_color = Color(0.11, 0.13, 0.17, 0.95)
			sb.border_color = Color(0.45, 0.48, 0.55, 0.9)
			sb.set_border_width_all(2)
		var badge: ColorRect = card["badge"]
		if is_unlocked:
			badge.color = Color(0.38, 0.90, 0.52, 1.0)
		elif can_buy:
			badge.color = Color(0.98, 0.82, 0.32, 1.0)
		elif not impl:
			badge.color = Color(0.45, 0.48, 0.54, 1.0)
		else:
			badge.color = Color(0.40, 0.44, 0.52, 1.0)
		var cost_lbl: Label = card["cost_lbl"]
		cost_lbl.text = "STARTER" if tier == 0 else ("%d TP" % cost)
		cost_lbl.add_theme_color_override("font_color", Color(0.62, 0.95, 0.68) if is_unlocked else (Color(0.98, 0.84, 0.36) if can_buy else Color(0.60, 0.64, 0.70)))
		var name_lbl: Label = card["name_lbl"]
		name_lbl.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92) if impl else Color(0.62, 0.66, 0.72))


func _build_detail_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(_detail_x(), HEADER_H + 8.0)
	panel.size = Vector2(DETAIL_W, 470.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.11, 0.09, 0.98)
	sb.border_color = Color(0.72, 0.58, 0.28, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	_detail_name = Label.new()
	_detail_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_name.custom_minimum_size = Vector2(0, 56)
	if _font_display != null:
		_detail_name.add_theme_font_override("font", _font_display)
	_detail_name.add_theme_font_size_override("font_size", 18)
	_detail_name.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76))
	vb.add_child(_detail_name)

	var icon_center := CenterContainer.new()
	icon_center.custom_minimum_size = Vector2(0, 92)
	vb.add_child(icon_center)
	_detail_icon = TextureRect.new()
	_detail_icon.custom_minimum_size = Vector2(88, 88)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_center.add_child(_detail_icon)
	_detail_glyph = Label.new()
	_detail_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_display != null:
		_detail_glyph.add_theme_font_override("font", _font_display)
	_detail_glyph.add_theme_font_size_override("font_size", 44)
	_detail_glyph.add_theme_color_override("font_color", Color(0.85, 0.70, 0.42))
	icon_center.add_child(_detail_glyph)

	_detail_badge = Label.new()
	_detail_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_body != null:
		_detail_badge.add_theme_font_override("font", _font_body)
	_detail_badge.add_theme_font_size_override("font_size", 14)
	vb.add_child(_detail_badge)

	_detail_desc = Label.new()
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _font_body != null:
		_detail_desc.add_theme_font_override("font", _font_body)
	_detail_desc.add_theme_font_size_override("font_size", 13)
	_detail_desc.add_theme_color_override("font_color", Color(0.84, 0.86, 0.90))
	vb.add_child(_detail_desc)

	_detail_btn = Button.new()
	_detail_btn.custom_minimum_size = Vector2(0, 38)
	_detail_btn.add_theme_font_size_override("font_size", 14)
	_detail_btn.pressed.connect(_on_detail_unlock_pressed)
	vb.add_child(_detail_btn)


func _on_detail_unlock_pressed() -> void:
	if _unlock_cb.is_valid() and _selected != "":
		_unlock_cb.call(_selected)


func _update_detail_panel() -> void:
	if _detail_name == null or _selected == "" or not TechTree.TECHS.has(_selected):
		return
	var t: Dictionary = TechTree.TECHS[_selected]
	var era: int = int(t.get("era", 1))
	var tier: int = int(t.get("tier", 0))
	var cost: int = int(t.get("cost_tp", 0))
	var impl: bool = bool(t.get("implemented", false))
	var is_unlocked: bool = _unlocked.has(_selected)
	var check: Dictionary = TechTree.can_unlock(_selected, _unlocked, _tech_points)
	var can_buy: bool = bool(check.get("ok", false))

	_detail_name.text = String(t.get("name", _selected))
	var tex: Texture2D = _icon_for_tech(_selected)
	_detail_icon.texture = tex
	_detail_icon.visible = tex != null
	_detail_glyph.visible = tex == null
	if tex == null:
		_detail_glyph.text = ROMAN[clampi(tier, 0, 5)]

	if tier == 0:
		_detail_badge.text = "AGE %d · STARTER" % era
	elif not impl:
		_detail_badge.text = "AGE %d · %d TP · PLANNED" % [era, cost]
	else:
		_detail_badge.text = "AGE %d · %d TP" % [era, cost]
	_detail_badge.add_theme_color_override("font_color", Color(0.95, 0.82, 0.42) if impl else Color(0.58, 0.62, 0.68))
	_detail_desc.text = String(t.get("desc", ""))

	if is_unlocked:
		_detail_btn.text = "Unlocked"
		_detail_btn.disabled = true
		_style_button(_detail_btn, Color(0.14, 0.30, 0.18, 0.98), Color(0.42, 0.80, 0.52, 1.0))
	elif not impl:
		_detail_btn.text = "Planned — Future Age"
		_detail_btn.disabled = true
		_style_button(_detail_btn, Color(0.12, 0.12, 0.14, 0.95), Color(0.36, 0.39, 0.45, 0.9))
	elif can_buy:
		_detail_btn.text = "UNLOCK (%d TP)" % cost
		_detail_btn.disabled = false
		_style_button(_detail_btn, Color(0.68, 0.50, 0.14, 1.0), Color(0.98, 0.84, 0.38, 1.0))
	else:
		_detail_btn.text = String(check.get("reason", "Locked"))
		_detail_btn.disabled = true
		_style_button(_detail_btn, Color(0.14, 0.13, 0.12, 0.95), Color(0.45, 0.42, 0.36, 0.9))


func _draw() -> void:
	# Branch lane bands + accent strips behind the tiles.
	for br: Dictionary in TechTree.BRANCHES:
		var br_rows: Array = br["rows"]
		var r0: float = _row_y(int(br_rows[0])) - 7.0
		var r1: float = _row_y(int(br_rows[br_rows.size() - 1])) + CARD_H + 7.0
		var accent: Color = br["color"] as Color
		var grid_w: float = float(COLS) * CARD_W + float(COLS - 1) * COL_GAP
		draw_rect(Rect2(LEFT_MARGIN - 14.0, r0, grid_w + 28.0, r1 - r0), Color(accent.r, accent.g, accent.b, 0.10), true)
		draw_rect(Rect2(LEFT_MARGIN - 14.0, r0, 4.0, r1 - r0), Color(accent.r, accent.g, accent.b, 0.55), true)

	# Prerequisite connector polylines behind cards.
	for tid_v in TechTree.TECHS.keys():
		var tid: String = String(tid_v)
		var child_t: Dictionary = TechTree.TECHS[tid]
		var c_col: int = int(child_t.get("col", 0))
		var c_row: int = int(child_t.get("row", 0))
		var c_rect: Rect2 = _get_card_rect(c_col, c_row)
		var c_unlocked: bool = _unlocked.has(tid)
		var c_impl: bool = bool(child_t.get("implemented", false))
		var c_can_buy: bool = bool(TechTree.can_unlock(tid, _unlocked, _tech_points).get("ok", false))

		for req_v in child_t.get("prereqs", []):
			var req_id: String = String(req_v)
			if not TechTree.TECHS.has(req_id):
				continue
			var p_t: Dictionary = TechTree.TECHS[req_id]
			var p_col: int = int(p_t.get("col", 0))
			var p_row: int = int(p_t.get("row", 0))
			var p_rect: Rect2 = _get_card_rect(p_col, p_row)
			var p_unlocked: bool = _unlocked.has(req_id)

			var line_col: Color
			if not c_impl:
				line_col = Color(0.32, 0.35, 0.42, 0.45)
			elif p_unlocked and c_unlocked:
				line_col = Color(0.38, 0.85, 0.48, 0.92)
			elif p_unlocked and c_can_buy:
				line_col = Color(0.96, 0.78, 0.30, 0.95)
			elif p_unlocked:
				line_col = Color(0.55, 0.68, 0.86, 0.78)
			else:
				line_col = Color(0.36, 0.42, 0.54, 0.55)
			var w: float = 2.6 if (p_unlocked and (c_unlocked or c_can_buy)) else 2.0
			if tid == _selected or req_id == _selected:
				line_col.a = 1.0
				w = 3.4

			if p_col == c_col:
				var start_p := Vector2(p_rect.position.x + p_rect.size.x * 0.5, p_rect.position.y + p_rect.size.y)
				var end_p := Vector2(c_rect.position.x + c_rect.size.x * 0.5, c_rect.position.y)
				draw_line(start_p, end_p, line_col, w, true)
				draw_circle(end_p, 3.2, line_col)
			else:
				var start_p := Vector2(p_rect.position.x + p_rect.size.x, p_rect.position.y + p_rect.size.y * 0.5)
				var end_p := Vector2(c_rect.position.x, c_rect.position.y + c_rect.size.y * 0.5)
				var elbow_x: float = (start_p.x + end_p.x) * 0.5
				if absf(float(p_row - c_row)) >= 2:
					elbow_x = end_p.x - COL_GAP * 0.38
				var pts := PackedVector2Array([
					start_p,
					Vector2(elbow_x, start_p.y),
					Vector2(elbow_x, end_p.y),
					end_p,
				])
				draw_polyline(pts, line_col, w, true)
				var tip := PackedVector2Array([
					end_p,
					end_p + Vector2(-6.0, -4.0),
					end_p + Vector2(-6.0, 4.0),
				])
				draw_colored_polygon(tip, line_col)
