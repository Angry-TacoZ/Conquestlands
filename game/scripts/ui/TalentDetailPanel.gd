extends PanelContainer
class_name TalentDetailPanel
## Fixed right-hand detail panel for the technology tree. Lives outside
## the grid's ScrollContainer so the selected tech, its prerequisites,
## and the unlock button stay visible at every scroll position.

const ROMAN: Array[String] = ["0", "I", "II", "III", "IV", "V"]

var _tid: String = ""
var _unlock_cb: Callable = Callable()
var _name: Label
var _icon: TextureRect
var _glyph: Label
var _badge: Label
var _desc: Label
var _prereqs: Label
var _btn: Button

var _font_display: Font
var _font_body: Font


func _init() -> void:
	custom_minimum_size = Vector2(204.0, 0.0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.11, 0.09, 0.98)
	sb.border_color = Color(0.72, 0.58, 0.28, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)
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


func _ready() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)

	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.custom_minimum_size = Vector2(0, 56)
	if _font_display != null:
		_name.add_theme_font_override("font", _font_display)
	_name.add_theme_font_size_override("font_size", 18)
	_name.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76))
	vb.add_child(_name)

	var icon_center := CenterContainer.new()
	icon_center.custom_minimum_size = Vector2(0, 92)
	vb.add_child(icon_center)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(88, 88)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_center.add_child(_icon)
	_glyph = Label.new()
	_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_display != null:
		_glyph.add_theme_font_override("font", _font_display)
	_glyph.add_theme_font_size_override("font_size", 44)
	_glyph.add_theme_color_override("font_color", Color(0.85, 0.70, 0.42))
	icon_center.add_child(_glyph)

	_badge = Label.new()
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_body != null:
		_badge.add_theme_font_override("font", _font_body)
	_badge.add_theme_font_size_override("font_size", 14)
	vb.add_child(_badge)

	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font_body != null:
		_desc.add_theme_font_override("font", _font_body)
	_desc.add_theme_font_size_override("font_size", 13)
	_desc.add_theme_color_override("font_color", Color(0.84, 0.86, 0.90))
	vb.add_child(_desc)

	_prereqs = Label.new()
	_prereqs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font_body != null:
		_prereqs.add_theme_font_override("font", _font_body)
	_prereqs.add_theme_font_size_override("font_size", 12)
	_prereqs.add_theme_color_override("font_color", Color(0.80, 0.78, 0.70))
	vb.add_child(_prereqs)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	_btn = Button.new()
	_btn.custom_minimum_size = Vector2(0, 38)
	_btn.add_theme_font_size_override("font_size", 14)
	_btn.pressed.connect(_on_unlock_pressed)
	vb.add_child(_btn)


func _on_unlock_pressed() -> void:
	if _unlock_cb.is_valid() and _tid != "":
		_unlock_cb.call(_tid)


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


func refresh(tid: String, unlocked_list: Array, tech_points: int, on_unlock_cb: Callable) -> void:
	_unlock_cb = on_unlock_cb
	_tid = tid
	if _name == null:
		return
	if tid == "" or not TechTree.TECHS.has(tid):
		_name.text = "Select a technology"
		_icon.texture = null
		_icon.visible = false
		_glyph.visible = false
		_badge.text = ""
		_desc.text = ""
		_prereqs.text = ""
		_btn.text = ""
		_btn.disabled = true
		return
	var t: Dictionary = TechTree.TECHS[tid]
	var era: int = int(t.get("era", 1))
	var tier: int = int(t.get("tier", 0))
	var cost: int = int(t.get("cost_tp", 0))
	var impl: bool = bool(t.get("implemented", false))
	var is_unlocked: bool = unlocked_list.has(tid)
	var check: Dictionary = TechTree.can_unlock(tid, unlocked_list, tech_points)
	var can_buy: bool = bool(check.get("ok", false))

	_name.text = String(t.get("name", tid))
	var tex: Texture2D = _icon_for_tech(tid)
	_icon.texture = tex
	_icon.visible = tex != null
	_glyph.visible = tex == null
	if tex == null:
		_glyph.text = ROMAN[clampi(tier, 0, 5)]

	if tier == 0:
		_badge.text = "AGE %d - STARTER" % era
	elif not impl:
		_badge.text = "AGE %d - %d TP - PLANNED" % [era, cost]
	else:
		_badge.text = "AGE %d - %d TP" % [era, cost]
	_badge.add_theme_color_override("font_color", Color(0.95, 0.82, 0.42) if impl else Color(0.58, 0.62, 0.68))
	_desc.text = String(t.get("desc", ""))

	var reqs: Array = t.get("prereqs", [])
	if reqs.is_empty():
		_prereqs.text = "No prerequisites."
	else:
		var lines: Array[String] = ["Requires:"]
		for req_v in reqs:
			var req_id: String = String(req_v)
			var req_name: String = req_id
			if TechTree.TECHS.has(req_id):
				req_name = String(TechTree.TECHS[req_id].get("name", req_id))
			var state: String = "unlocked" if unlocked_list.has(req_id) else "locked"
			lines.append("- %s (%s)" % [req_name, state])
		_prereqs.text = "\n".join(lines)

	if is_unlocked:
		_btn.text = "Unlocked"
		_btn.disabled = true
		_style_button(_btn, Color(0.14, 0.30, 0.18, 0.98), Color(0.42, 0.80, 0.52, 1.0))
	elif not impl:
		_btn.text = "Planned - Future Age"
		_btn.disabled = true
		_style_button(_btn, Color(0.12, 0.12, 0.14, 0.95), Color(0.36, 0.39, 0.45, 0.9))
	elif can_buy:
		_btn.text = "UNLOCK (%d TP)" % cost
		_btn.disabled = false
		_style_button(_btn, Color(0.68, 0.50, 0.14, 1.0), Color(0.98, 0.84, 0.38, 1.0))
	else:
		_btn.text = String(check.get("reason", "Locked"))
		_btn.disabled = true
		_style_button(_btn, Color(0.14, 0.13, 0.12, 0.95), Color(0.45, 0.42, 0.36, 0.9))
