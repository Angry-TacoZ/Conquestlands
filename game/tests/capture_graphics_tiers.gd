extends Node

func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var orig_settings: Dictionary = GraphicsManager.settings.duplicate(true)
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)

	NetworkManager.players = {
		1: {"name": "GfxCompare", "team": GameConfig.TEAM_RED, "ready": true},
	}
	var world_scene := load("res://scenes/world.tscn") as PackedScene
	var world: World = world_scene.instantiate()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	if world.hud:
		world.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Viewpoint overlooking river, arched bridge, Central Citadel Island, meadow clutter, clouds & dense Appalachian forest
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 1500.0
	world.add_child(cam)
	var cam_x: float = -82.0
	var cam_z: float = 82.0
	var cam_y: float = world.get_terrain_height(cam_x, cam_z) + 2.8
	cam.global_position = Vector3(cam_x, cam_y, cam_z)
	cam.look_at(Vector3(18.0, 18.0, 16.0), Vector3.UP)
	cam.current = true

	var out_dir: String = ProjectSettings.globalize_path("res://../art/previews")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var tiers: Array[Array] = [
		[GraphicsManager.QUALITY_LOW, "gfx_low.png", "LOW"],
		[GraphicsManager.QUALITY_MEDIUM, "gfx_medium.png", "MEDIUM"],
		[GraphicsManager.QUALITY_HIGH, "gfx_high.png", "HIGH"],
	]
	for t in tiers:
		var lvl: int = int(t[0])
		var fname: String = String(t[1])
		var label: String = String(t[2])
		GraphicsManager.apply_preset(lvl, false)
		world.force_refresh_clutter_around(Vector3(cam_x, cam_y, cam_z))
		for _w in range(25):
			await get_tree().process_frame
		var t0: int = Time.get_ticks_usec()
		var n_timed: int = 15
		for _f in range(n_timed):
			await get_tree().process_frame
		var avg_ms: float = float(Time.get_ticks_usec() - t0) / (1000.0 * float(n_timed))
		var fps: float = 1000.0 / maxf(avg_ms, 0.01)
		var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var grass_cnt: int = _sum_mmi(world.find_child("GrassClutter", true, false))
		var img := get_viewport().get_texture().get_image()
		var p_out: String = out_dir.path_join(fname)
		img.save_png(p_out)
		print("[GFX_%s] FPS=%.1f (%.2fms) draws=%d prims=%d grass=%d -> %s" % [label, fps, avg_ms, draws, prims, grass_cnt, fname])

	# Capture in-game Graphics Settings modal open cleanly over the live world
	if world.hud:
		world.hud.visible = true
		world.hud._graphics_panel.visible = true
		if world.hud._graphics_settings_panel:
			world.hud._graphics_settings_panel.sync_from_manager()
		for _w in range(8):
			await get_tree().process_frame
		var m_img := get_viewport().get_texture().get_image()
		m_img.save_png(out_dir.path_join("gfx_menu.png"))
		print("[GFX_MENU] Saved gfx_menu.png")

	world.queue_free()
	await get_tree().process_frame
	GraphicsManager.settings = orig_settings.duplicate(true)
	GraphicsManager.apply_global_render_settings()
	GraphicsManager.save_settings()
	get_tree().quit(0)


func _sum_mmi(root_node: Node) -> int:
	if root_node == null:
		return 0
	var total: int = 0
	for c: Node in root_node.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null:
			total += mmi.multimesh.instance_count
	return total
