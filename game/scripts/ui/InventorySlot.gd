extends PanelContainer
class_name InventorySlot

signal slot_clicked(slot_kind: String, slot_name: String, bag_index: int, item_id: String)
signal gear_dropped(payload: Dictionary, target_kind: String, target_slot: String)

var slot_kind: String = "bag" # "equip" | "bag" | "resource"
var slot_name: String = ""
var bag_index: int = -1
var item_id: String = ""
var stack_count: int = 0
var empty_icon_path: String = ""
var slot_title: String = ""

var _icon_rect: TextureRect
var _title_lbl: Label
var _badge_lbl: Label
var _press_pos: Vector2 = Vector2.ZERO
var _is_pressing: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_visuals()


func setup_slot(
	p_kind: String,
	p_slot_name: String,
	p_bag_index: int,
	p_item_id: String,
	p_stack_count: int = 0,
	p_empty_icon: String = "",
	p_title: String = ""
) -> void:
	slot_kind = p_kind
	slot_name = p_slot_name
	bag_index = p_bag_index
	item_id = p_item_id
	stack_count = p_stack_count
	empty_icon_path = p_empty_icon
	slot_title = p_title
	if is_inside_tree():
		_refresh_visuals()


func _build_ui() -> void:
	var sz: Vector2 = Vector2(76, 76) if slot_kind == "equip" else Vector2(68, 68)
	custom_minimum_size = sz

	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_icon_rect = TextureRect.new()
	_icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon_rect.offset_left = 6
	_icon_rect.offset_right = -6
	_icon_rect.offset_top = 4
	_icon_rect.offset_bottom = -14
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_icon_rect)

	_title_lbl = Label.new()
	_title_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_title_lbl.offset_top = -17
	_title_lbl.offset_bottom = 0
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 10)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_title_lbl)

	_badge_lbl = Label.new()
	_badge_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_badge_lbl.offset_left = -36
	_badge_lbl.offset_right = -3
	_badge_lbl.offset_top = 1
	_badge_lbl.offset_bottom = 17
	_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge_lbl.add_theme_font_size_override("font_size", 11)
	_badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	_badge_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06))
	_badge_lbl.add_theme_constant_override("outline_size", 3)
	_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_badge_lbl)


func _refresh_visuals() -> void:
	if not _icon_rect:
		return
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(2)

	if item_id != "":
		var data: Dictionary = TechTree.get_item_data(item_id)
		var tier: int = int(data.get("tier", 1))
		var icon_path: String = str(data.get("icon", ""))
		if icon_path != "" and ResourceLoader.exists(icon_path):
			_icon_rect.texture = load(icon_path) as Texture2D
		else:
			_icon_rect.texture = null
		_icon_rect.modulate = Color(1, 1, 1, 1)

		if slot_kind == "equip":
			sb.bg_color = Color(0.18, 0.16, 0.13, 0.98)
			sb.border_color = Color(0.92, 0.68, 0.24, 1.0) if tier >= 2 else Color(0.76, 0.56, 0.30, 1.0)
		elif slot_kind == "resource":
			sb.bg_color = Color(0.13, 0.15, 0.18, 0.96)
			sb.border_color = Color(0.45, 0.52, 0.60, 0.9)
		else:
			sb.bg_color = Color(0.15, 0.16, 0.20, 0.96)
			sb.border_color = Color(0.84, 0.64, 0.26, 0.95) if tier >= 2 else Color(0.62, 0.52, 0.38, 0.95)

		_title_lbl.text = str(data.get("short", item_id))
		_title_lbl.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80))

		var dr: float = float(data.get("armor_pct", 0.0))
		if slot_kind == "resource":
			_badge_lbl.text = str(stack_count)
		elif dr > 0.0:
			_badge_lbl.text = "+%d%%" % int(round(dr * 100.0))
		else:
			_badge_lbl.text = ""

		var tip: String = "%s\n%s" % [str(data.get("name", item_id)), str(data.get("desc", ""))]
		if slot_kind == "equip":
			tip += "\n(Click or drag to Bag to unequip)"
		elif slot_kind == "bag":
			var eq_s: String = str(data.get("slot", ""))
			if eq_s != "":
				tip += "\n(Click or drag to %s slot to equip)" % str(TechTree.EQUIP_SLOT_LABELS.get(eq_s, eq_s))
		tooltip_text = tip
	else:
		if empty_icon_path != "" and ResourceLoader.exists(empty_icon_path):
			_icon_rect.texture = load(empty_icon_path) as Texture2D
		else:
			_icon_rect.texture = null
		_icon_rect.modulate = Color(1, 1, 1, 0.72)
		sb.bg_color = Color(0.10, 0.11, 0.14, 0.88)
		sb.border_color = Color(0.30, 0.33, 0.40, 0.82)
		_title_lbl.text = slot_title
		_title_lbl.add_theme_color_override("font_color", Color(0.58, 0.62, 0.70))
		_badge_lbl.text = ""
		tooltip_text = ("Empty %s slot" % slot_title) if slot_kind == "equip" else "Empty Bag Slot"

	add_theme_stylebox_override("panel", sb)


func _gui_input(event: InputEvent) -> void:
	if item_id == "" or slot_kind == "resource":
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press_pos = event.position
				_is_pressing = true
			elif _is_pressing:
				_is_pressing = false
				if event.position.distance_to(_press_pos) < 6.0:
					slot_clicked.emit(slot_kind, slot_name, bag_index, item_id)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			slot_clicked.emit(slot_kind, slot_name, bag_index, item_id)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if item_id == "" or slot_kind == "resource":
		return null
	var data: Dictionary = TechTree.get_item_data(item_id)
	var icon_path: String = str(data.get("icon", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var preview := TextureRect.new()
		preview.texture = load(icon_path) as Texture2D
		preview.custom_minimum_size = Vector2(56, 56)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.modulate = Color(1, 1, 1, 0.92)
		set_drag_preview(preview)
	return {
		"source_kind": slot_kind,
		"source_slot": slot_name,
		"bag_index": bag_index,
		"item_id": item_id,
	}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var payload: Dictionary = data
	var src_kind: String = str(payload.get("source_kind", ""))
	var dragged_id: String = str(payload.get("item_id", ""))
	if dragged_id == "":
		return false
	if slot_kind == "equip":
		return src_kind == "bag" and TechTree.get_item_slot(dragged_id) == slot_name
	if slot_kind == "bag":
		return src_kind == "equip"
	return false


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var payload: Dictionary = data
	gear_dropped.emit(payload, slot_kind, slot_name)
