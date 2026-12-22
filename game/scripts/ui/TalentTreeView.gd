extends VBoxContainer
class_name TalentTreeView
## Technology tree modal body: fixed header (TP balance), a scrolling
## grid on the left, and the persistent detail panel on the right. The
## grid scrolls independently; selection, TP, and the unlock button stay
## visible at every scroll position.

const DETAIL_W: float = 204.0

var _grid: TalentTreeGrid
var _detail_panel: TalentDetailPanel
var _scroll: ScrollContainer
var _tp_label: Label
var _detail_btn: Button

var _unlocked: Array = []
var _tech_points: int = 0
var _unlock_cb: Callable = Callable()


func _init() -> void:
	add_theme_constant_override("separation", 8)
	custom_minimum_size = Vector2(1140.0, 520.0)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	add_child(header)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)

	var tp_plate := PanelContainer.new()
	tp_plate.custom_minimum_size = Vector2(104.0, 32.0)
	var tp_sb := StyleBoxFlat.new()
	tp_sb.bg_color = Color(0.36, 0.13, 0.12, 0.98)
	tp_sb.border_color = Color(0.85, 0.62, 0.25, 1.0)
	tp_sb.set_border_width_all(2)
	tp_sb.set_corner_radius_all(6)
	tp_plate.add_theme_stylebox_override("panel", tp_sb)
	tp_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(tp_plate)
	_tp_label = Label.new()
	_tp_label.text = "TP: 0"
	_tp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tp_label.add_theme_font_size_override("font_size", 16)
	_tp_label.add_theme_color_override("font_color", Color(0.98, 0.92, 0.80))
	_tp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp_plate.add_child(_tp_label)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body.add_child(_scroll)

	_grid = TalentTreeGrid.new()
	_scroll.add_child(_grid)
	_grid.tech_selected.connect(_on_grid_selected)

	_detail_panel = TalentDetailPanel.new()
	_detail_panel.custom_minimum_size = Vector2(DETAIL_W, 0.0)
	body.add_child(_detail_panel)
	_detail_btn = _detail_panel.get("_btn") as Button


func rebuild(unlocked_list: Array, tech_points: int, on_unlock_cb: Callable) -> void:
	_unlocked = unlocked_list.duplicate()
	_tech_points = tech_points
	_unlock_cb = on_unlock_cb
	if _tp_label != null:
		_tp_label.text = "TP: %d" % tech_points
	if _grid != null:
		_grid.rebuild(unlocked_list, tech_points)
	_refresh_detail()


func _on_grid_selected(_tid: String) -> void:
	_refresh_detail()


func _refresh_detail() -> void:
	if _detail_panel != null and _grid != null:
		_detail_panel.refresh(_grid.get_selected(), _unlocked, _tech_points, _unlock_cb)
