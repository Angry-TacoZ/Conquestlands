extends CanvasLayer
class_name LoadingOverlay
## Shared loading plate for splash, main-menu preview load, and match
## entry: studio name plus animated spaced dots after the loading text
## ("Loading world . . ."), so a load reads as active, not frozen.

var _base_text: String = "Loading world"
var _label: Label
var _dots_t: float = 0.0
var _dots_i: int = 0
var _root: Control


func _init(p_layer: int = 1, p_base_text: String = "Loading world") -> void:
	layer = p_layer
	_base_text = p_base_text


func _ready() -> void:
	_build()


func _process(delta: float) -> void:
	_dots_t += delta
	if _dots_t >= 0.35:
		_dots_t = 0.0
		_dots_i = (_dots_i + 1) % 4
		if _label != null:
			_label.text = _base_text + ["", " .", " . .", " . . ."][_dots_i]


func fade_out() -> void:
	if _root == null or not is_instance_valid(_root):
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.045, 0.035, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	center.add_child(vbox)

	var display_font := _load_display_font()
	var body_font := _load_body_font()

	var studio := Label.new()
	studio.text = "TACOVIA CREATIONS"
	studio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if display_font != null:
		studio.add_theme_font_override("font", display_font)
	studio.add_theme_font_size_override("font_size", 26)
	studio.add_theme_color_override("font_color", Color(0.85, 0.70, 0.42))
	studio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(studio)

	_label = Label.new()
	_label.text = _base_text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if body_font != null:
		_label.add_theme_font_override("font", body_font)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(0.93, 0.88, 0.78))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_label)


func _load_display_font() -> Font:
	if ResourceLoader.exists("res://assets/fonts/Cinzel-Variable.ttf"):
		var cinzel := load("res://assets/fonts/Cinzel-Variable.ttf") as Font
		if cinzel != null:
			var fv := FontVariation.new()
			fv.base_font = cinzel
			fv.variation_opentype = {"wght": 700}
			return fv
	return null


func _load_body_font() -> Font:
	if ResourceLoader.exists("res://assets/fonts/AlegreyaSans-Regular.ttf"):
		return load("res://assets/fonts/AlegreyaSans-Regular.ttf") as Font
	return null
