extends Control
## Startup splash: shows the Tacovia Creations name while the main menu
## scene streams in on a worker thread, so engine/scene load time reads
## as intentional branding instead of a blank delayed window. The menu's
## own loading overlay covers the heavier preview-world build after this.

const MENU_PATH := "res://scenes/main_menu_live.tscn"
const MIN_DISPLAY_MSEC := 800

var _start_msec: int = 0
var _loading_label: Label
var _dots_t: float = 0.0
var _dots_i: int = 0
var _transitioned: bool = false


func _ready() -> void:
	_start_msec = Time.get_ticks_msec()
	print("[SPLASH] Tacovia Creations splash ready tms=", _start_msec)
	_build_ui()
	ResourceLoader.load_threaded_request(MENU_PATH)


func _process(delta: float) -> void:
	_dots_t += delta
	if _dots_t >= 0.35:
		_dots_t = 0.0
		_dots_i = (_dots_i + 1) % 4
		if _loading_label != null:
			_loading_label.text = "Loading" + ["", " .", " . .", " . . ."][_dots_i]
	if _transitioned:
		return
	var status := ResourceLoader.load_threaded_get_status(MENU_PATH)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get(MENU_PATH)
		if Time.get_ticks_msec() - _start_msec >= MIN_DISPLAY_MSEC:
			_transitioned = true
			get_tree().change_scene_to_file(MENU_PATH)
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_transitioned = true
		get_tree().change_scene_to_file(MENU_PATH)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.045, 0.035, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	center.add_child(vbox)

	var studio := Label.new()
	studio.text = "TACOVIA CREATIONS"
	studio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var display_font := _load_display_font()
	if display_font != null:
		studio.add_theme_font_override("font", display_font)
	studio.add_theme_font_size_override("font_size", 40)
	studio.add_theme_color_override("font_color", Color(0.85, 0.70, 0.42))
	vbox.add_child(studio)

	var sep_wrap := CenterContainer.new()
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(220, 2)
	sep.color = Color(0.68, 0.53, 0.28, 0.8)
	sep_wrap.add_child(sep)
	vbox.add_child(sep_wrap)

	var game_label := Label.new()
	game_label.text = "C O N Q U E S T L A N D S"
	game_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var body_font := _load_body_font()
	if body_font != null:
		game_label.add_theme_font_override("font", body_font)
	game_label.add_theme_font_size_override("font_size", 17)
	game_label.add_theme_color_override("font_color", Color(0.93, 0.88, 0.78))
	vbox.add_child(game_label)

	_loading_label = Label.new()
	_loading_label.text = "Loading"
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if body_font != null:
		_loading_label.add_theme_font_override("font", body_font)
	_loading_label.add_theme_font_size_override("font_size", 15)
	_loading_label.add_theme_color_override("font_color", Color(0.75, 0.72, 0.66))
	vbox.add_child(_loading_label)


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
