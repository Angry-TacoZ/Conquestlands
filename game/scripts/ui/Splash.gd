extends Control
## Startup splash: shows the Tacovia Creations loading overlay while the
## main menu scene streams in on a worker thread, so engine/scene load
## time reads as intentional branding instead of a blank delayed window.
## The menu's own loading overlay covers the heavier preview-world build.

const MENU_PATH := "res://scenes/main_menu_live.tscn"
const MIN_DISPLAY_MSEC := 800

var _start_msec: int = 0
var _menu_scene: PackedScene = null
var _transitioned: bool = false


func _ready() -> void:
	_start_msec = Time.get_ticks_msec()
	print("[SPLASH] Tacovia Creations splash ready tms=", _start_msec)
	add_child(LoadingOverlay.new(1, "Loading"))
	ResourceLoader.load_threaded_request(MENU_PATH)


func _process(_delta: float) -> void:
	if _transitioned:
		return
	if _menu_scene == null:
		var status := ResourceLoader.load_threaded_get_status(MENU_PATH)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			# Cache the scene once; load_threaded_get consumes the token,
			# so re-polling status afterwards would report INVALID and
			# could bypass the minimum display hold below.
			_menu_scene = ResourceLoader.load_threaded_get(MENU_PATH) as PackedScene
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_transitioned = true
			if is_inside_tree():
				get_tree().change_scene_to_file(MENU_PATH)
			return
	if _menu_scene != null and Time.get_ticks_msec() - _start_msec >= MIN_DISPLAY_MSEC:
		_transitioned = true
		if is_inside_tree():
			get_tree().change_scene_to_packed(_menu_scene)
