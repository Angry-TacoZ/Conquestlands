extends Control
class_name TalentTreeView

const LEFT_MARGIN: float = 152.0
const TOP_MARGIN: float = 54.0
const CARD_W: float = 192.0
const CARD_H: float = 114.0
const COL_GAP: float = 40.0
const ROW_GAP: float = 16.0
const BRANCH_GAP: float = 18.0
const COLS: int = 6
const ROWS: int = 8

const COL_HEADERS: Array[String] = [
	"STARTER\n(0 TP)",
	"TIER 1 • AGE 1\n(1 TP)",
	"TIER 2 • AGE 2\n(2 TP)",
	"TIER 3 • AGE 3\n(3 TP)",
	"TIER 4 • AGE 4\n(4 TP)",
	"TIER 5 • AGE 5\n(5 TP)",
]

var _unlocked: Array = []
var _tech_points: int = 0
var _node_cards: Dictionary = {} # tech_id -> PanelContainer
var _total_w: float = 0.0
var _total_h: float = 0.0


func _init() -> void:
	_total_w = LEFT_MARGIN + float(COLS) * CARD_W + float(COLS - 1) * COL_GAP + 24.0
	_total_h = _row_y(ROWS - 1) + CARD_H + 24.0
	custom_minimum_size = Vector2(_total_w, _total_h)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_PASS


func _row_y(row: int) -> float:
	var branch_breaks: int = int(floor(float(row) / 2.0))
	return TOP_MARGIN + float(row) * (CARD_H + ROW_GAP) + float(branch_breaks) * BRANCH_GAP


func _get_card_rect(col: int, row: int) -> Rect2:
	var x: float = LEFT_MARGIN + float(col) * (CARD_W + COL_GAP)
	var y: float = _row_y(row)
	return Rect2(x, y, CARD_W, CARD_H)


func rebuild(unlocked_list: Array, tech_points: int, on_unlock_cb: Callable) -> void:
	_unlocked = unlocked_list.duplicate()
	_tech_points = tech_points
	for c: Node in get_children():
		c.queue_free()
	_node_cards.clear()

	# Branch lane header labels (left column)
	for br: Dictionary in TechTree.BRANCHES:
		var br_rows: Array = br["rows"]
		var r0: float = _row_y(int(br_rows[0]))
		var r1: float = _row_y(int(br_rows[br_rows.size() - 1])) + CARD_H
		var lbl := Label.new()
		lbl.text = String(br["name"])
		lbl.position = Vector2(12.0, r0)
		lbl.size = Vector2(LEFT_MARGIN - 24.0, r1 - r0)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", (br["color"] as Color).lightened(0.28))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)

	# Tier column headers (top row)
	for col in range(COLS):
		var h_lbl := Label.new()
		h_lbl.text = COL_HEADERS[col]
		h_lbl.position = Vector2(LEFT_MARGIN + float(col) * (CARD_W + COL_GAP), 6.0)
		h_lbl.size = Vector2(CARD_W, TOP_MARGIN - 10.0)
		h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h_lbl.add_theme_font_size_override("font_size", 12)
		var hdr_col := Color(0.95, 0.80, 0.40) if col <= 2 else Color(0.58, 0.62, 0.70)
		h_lbl.add_theme_color_override("font_color", hdr_col)
		h_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(h_lbl)

	# Build positioned talent cards
	var branch_color_map := {}
	for br: Dictionary in TechTree.BRANCHES:
		branch_color_map[String(br["id"])] = br["color"] as Color

	for tid_v in TechTree.TECHS.keys():
		var tid: String = String(tid_v)
		var t: Dictionary = TechTree.TECHS[tid]
		var col: int = int(t.get("col", 0))
		var row: int = int(t.get("row", 0))
		var tier: int = int(t.get("tier", 0))
		var cost: int = int(t.get("cost_tp", 0))
		var impl: bool = bool(t.get("implemented", false))
		var is_unlocked: bool = _unlocked.has(tid)
		var check: Dictionary = TechTree.can_unlock(tid, _unlocked, _tech_points)
		var can_buy: bool = bool(check.get("ok", false))
		var br_col: Color = branch_color_map.get(String(t.get("branch", "")), Color(0.65, 0.70, 0.78))

		var card := PanelContainer.new()
		var rect: Rect2 = _get_card_rect(col, row)
		card.position = rect.position
		card.size = rect.size
		card.custom_minimum_size = rect.size

		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(2)
		sb.set_content_margin_all(7)
		if is_unlocked:
			sb.bg_color = Color(0.11, 0.21, 0.14, 0.96)
			sb.border_color = Color(0.38, 0.85, 0.48, 0.98)
		elif can_buy:
			sb.bg_color = Color(0.19, 0.17, 0.11, 0.97)
			sb.border_color = Color(0.96, 0.78, 0.30, 1.0)
		elif not impl:
			sb.bg_color = Color(0.09, 0.10, 0.13, 0.82)
			sb.border_color = Color(0.24, 0.27, 0.32, 0.65)
		else:
			sb.bg_color = Color(0.11, 0.13, 0.17, 0.92)
			sb.border_color = br_col.darkened(0.42)
		card.add_theme_stylebox_override("panel", sb)
		add_child(card)
		_node_cards[tid] = card

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		card.add_child(vb)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 4)
		vb.add_child(top_row)

		var name_lbl := Label.new()
		name_lbl.text = String(t.get("name", tid))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.clip_text = true
		name_lbl.add_theme_color_override("font_color", Color(0.96, 0.96, 0.94) if impl else Color(0.62, 0.66, 0.72))
		top_row.add_child(name_lbl)

		var badge_lbl := Label.new()
		badge_lbl.text = "STARTER" if tier == 0 else ("T%d • %dTP" % [tier, cost])
		badge_lbl.add_theme_font_size_override("font_size", 10)
		var b_col: Color = Color(0.46, 0.90, 0.56) if is_unlocked else (Color(0.98, 0.84, 0.36) if can_buy else br_col.lightened(0.2))
		if not impl:
			b_col = Color(0.50, 0.54, 0.60)
		badge_lbl.add_theme_color_override("font_color", b_col)
		top_row.add_child(badge_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = String(t.get("desc", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_font_size_override("font_size", 10)
		desc_lbl.add_theme_color_override("font_color", Color(0.76, 0.80, 0.86) if impl else Color(0.50, 0.54, 0.60))
		vb.add_child(desc_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 24)
		btn.add_theme_font_size_override("font_size", 10)
		btn.clip_text = true
		if is_unlocked:
			btn.text = "Unlocked"
			btn.disabled = true
			var u_sb := StyleBoxFlat.new()
			u_sb.bg_color = Color(0.14, 0.32, 0.19, 0.95)
			u_sb.set_corner_radius_all(4)
			btn.add_theme_stylebox_override("disabled", u_sb)
			btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.95, 0.68))
		elif not impl:
			btn.text = "Planned (Future Age)"
			btn.disabled = true
		elif can_buy:
			btn.text = "Unlock (%d TP)" % cost
			var c_sb := StyleBoxFlat.new()
			c_sb.bg_color = Color(0.62, 0.44, 0.12, 1.0)
			c_sb.border_color = Color(0.98, 0.84, 0.38, 1.0)
			c_sb.set_border_width_all(1)
			c_sb.set_corner_radius_all(4)
			btn.add_theme_stylebox_override("normal", c_sb)
			var h_sb := c_sb.duplicate() as StyleBoxFlat
			h_sb.bg_color = Color(0.78, 0.56, 0.16, 1.0)
			btn.add_theme_stylebox_override("hover", h_sb)
			var id_cap: String = tid
			btn.pressed.connect(func():
				if on_unlock_cb.is_valid():
					on_unlock_cb.call(id_cap)
			)
		else:
			btn.text = String(check.get("reason", "Locked"))
			btn.disabled = true
		vb.add_child(btn)

	queue_redraw()


func _draw() -> void:
	# 1. Alternating subtle branch background bands & left accent strips
	for bi in range(TechTree.BRANCHES.size()):
		var br: Dictionary = TechTree.BRANCHES[bi]
		var br_rows: Array = br["rows"]
		var r0: float = _row_y(int(br_rows[0])) - 8.0
		var r1: float = _row_y(int(br_rows[br_rows.size() - 1])) + CARD_H + 8.0
		var bg_col := Color(0.11, 0.12, 0.16, 0.55) if (bi % 2 == 0) else Color(0.09, 0.10, 0.13, 0.55)
		draw_rect(Rect2(6.0, r0, _total_w - 14.0, r1 - r0), bg_col, true)
		var accent: Color = br["color"] as Color
		draw_rect(Rect2(6.0, r0, 5.0, r1 - r0), accent, true)

	# 2. Vertical tier column guide lines
	for col in range(COLS):
		var gx: float = LEFT_MARGIN + float(col) * (CARD_W + COL_GAP) - COL_GAP * 0.5
		if col > 0:
			draw_line(Vector2(gx, TOP_MARGIN - 8.0), Vector2(gx, _total_h - 10.0), Color(0.28, 0.31, 0.38, 0.35), 1.0)

	# 3. Prerequisite connector polylines behind cards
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
			if p_col == c_col:
				var start_p := Vector2(p_rect.position.x + p_rect.size.x * 0.5, p_rect.position.y + p_rect.size.y)
				var end_p := Vector2(c_rect.position.x + c_rect.size.x * 0.5, c_rect.position.y)
				draw_line(start_p, end_p, line_col, w, true)
				draw_circle(end_p, 3.2, line_col)
			else:
				var start_p := Vector2(p_rect.position.x + p_rect.size.x, p_rect.position.y + p_rect.size.y * 0.5)
				var end_p := Vector2(c_rect.position.x, c_rect.position.y + c_rect.size.y * 0.5)
				var elbow_x: float = (start_p.x + end_p.x) * 0.5
				# Offset cross-branch vertical segments slightly so long cables stay distinguishable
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
