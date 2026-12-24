extends Node

const PerfTestUtil = preload("res://tests/PerfTestUtil.gd")

func _ready() -> void:
	PerfTestUtil.configure_background_test_window()
	call_deferred("_capture")


func _capture() -> void:
	PerfTestUtil.uncap_framerate("CAPTURE")
	NetworkManager.players = {
		1: {"name": "CrimsonTester", "team": GameConfig.TEAM_RED, "ready": true},
		2: {"name": "CobaltRival", "team": GameConfig.TEAM_BLUE, "ready": true},
	}
	var world_scene := load("res://scenes/world.tscn") as PackedScene
	var world: World = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	if world.hud:
		world.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var p1: Player = world.players.get(1)
	var pet := world.chubs
	p1.global_position = pet.global_position + Vector3(2.3, 0.1, 0.65)
	p1.look_at(pet.global_position)
	p1._camera.rotation.x = -0.51
	world.force_refresh_clutter_around(p1.global_position)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = pet.global_position + Vector3(2.4, 0.86, 1.6)
	cam.look_at(pet.global_position + Vector3(-0.8, 0.52, 0))
	cam.fov = 38
	p1.hide()
	cam.current = true
	await get_tree().create_timer(1.0).timeout
	await shot("house")
	p1.show()
	p1._camera.current = true
	world.hud.visible = true
	await shot("prompt")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().create_timer(0.22).timeout
	if not pet.playing:
		push_error("E did not start fetch")
		get_tree().quit(1)
		return
	await shot("bark")
	p1.hide()
	world.hud.visible = false
	cam.current = true
	cam.global_position = pet.global_position + Vector3(3.3, 1.1, 0.9)
	cam.look_at(pet.global_position + Vector3(-0.4, 0.45, -1.1))
	cam.fov = 45
	await get_tree().create_timer(1.3).timeout
	await shot("throw")
	await get_tree().create_timer(2.2).timeout
	await shot("return")
	get_tree().quit()


func shot(label: String) -> void:
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../build/" + label + ".png"))
