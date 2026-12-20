extends Node

const PerfTestUtil = preload("res://tests/PerfTestUtil.gd")


func _ready() -> void:
	PerfTestUtil.configure_background_test_window()
	call_deferred("_run")


func _run() -> void:
	PerfTestUtil.uncap_framerate("GFX_BENCH")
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
		var m: Dictionary = await PerfTestUtil.measure_steady_fps(get_tree(), 30, 60, 500000)
		var grass_cnt: int = _sum_mmi(world.find_child("GrassClutter", true, false))
		var img := get_viewport().get_texture().get_image()
		var p_out: String = out_dir.path_join(fname)
		img.save_png(p_out)
		print("[GFX_VISTA_%s] FPS=%.1f (avg=%.2fms p95=%.2fms n=%d) draws=%d prims=%d grass=%d vram=%.1fMB(tex=%.1f buf=%.1f) -> %s" % [
			label,
			float(m["fps"]),
			float(m["avg_ms"]),
			float(m["p95_ms"]),
			int(m["frames"]),
			int(m["draws"]),
			int(m["prims"]),
			grass_cnt,
			float(m["vram_mb"]),
			float(m["tex_mb"]),
			float(m["buf_mb"]),
			fname,
		])

	# Dense NE Appalachian forest interior telemetry pass (1.7m eye height, nudged clear of trunks)
	var f_pt: Vector2 = _nudge_clear_of_forest(world.forest_ecosystem, Vector2(135.0, -175.0), 2.3)
	var f_cam_x: float = f_pt.x
	var f_cam_z: float = f_pt.y
	var f_cam_y: float = world.get_terrain_height(f_cam_x, f_cam_z) + 1.7
	var f_tgt_x: float = f_cam_x + 28.0
	var f_tgt_z: float = f_cam_z - 36.0
	var f_tgt_y: float = world.get_terrain_height(f_tgt_x, f_tgt_z) + 2.2
	cam.fov = 68.0
	cam.global_position = Vector3(f_cam_x, f_cam_y, f_cam_z)
	cam.look_at(Vector3(f_tgt_x, f_tgt_y, f_tgt_z), Vector3.UP)
	for t in tiers:
		var lvl_f: int = int(t[0])
		var label_f: String = String(t[2])
		GraphicsManager.apply_preset(lvl_f, false)
		world.force_refresh_clutter_around(Vector3(f_cam_x, f_cam_y, f_cam_z))
		var mf: Dictionary = await PerfTestUtil.measure_steady_fps(get_tree(), 30, 60, 500000)
		var f_grass_cnt: int = _sum_mmi(world.find_child("GrassClutter", true, false))
		print("[GFX_FOREST_%s] FPS=%.1f (avg=%.2fms p95=%.2fms n=%d) draws=%d prims=%d grass=%d vram=%.1fMB(tex=%.1f buf=%.1f)" % [
			label_f,
			float(mf["fps"]),
			float(mf["avg_ms"]),
			float(mf["p95_ms"]),
			int(mf["frames"]),
			int(mf["draws"]),
			int(mf["prims"]),
			f_grass_cnt,
			float(mf["vram_mb"]),
			float(mf["tex_mb"]),
			float(mf["buf_mb"]),
		])

	# Close-up ground/road-edge shot on High preset (meadow grass, wildflowers & dirt trail seam)
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)
	var edge_x: float = -82.0
	var edge_z: float = 82.0
	# Walk north/south from (-82, 82) to land right on the trail edge (dist ~= 3.6m from centerline)
	var best_z: float = edge_z
	var best_err: float = 999.0
	for dz in range(-28, 29):
		var tz: float = edge_z + float(dz) * 0.5
		var err: float = absf(TerrainMath.get_trail_distance(edge_x, tz) - 3.6)
		if err < best_err:
			best_err = err
			best_z = tz
	var c_y: float = world.get_terrain_height(edge_x, best_z) + 1.65
	cam.fov = 58.0
	cam.global_position = Vector3(edge_x, c_y, best_z)
	cam.look_at(Vector3(edge_x + 2.35, world.get_terrain_height(edge_x + 2.35, best_z), best_z), Vector3.UP)
	world.force_refresh_clutter_around(Vector3(edge_x, c_y, best_z))
	for _w in range(20):
		await get_tree().process_frame
	var c_img := get_viewport().get_texture().get_image()
	c_img.save_png(out_dir.path_join("gfx_closeup_high.png"))
	print("[GFX_CLOSEUP] Saved gfx_closeup_high.png at (%.1f, %.1f, %.1f) trail_d=%.2f" % [edge_x, c_y, best_z, TerrainMath.get_trail_distance(edge_x, best_z)])

	# Restore High preset and Vista camera pose for clean Graphics Settings modal screenshot
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)
	cam.fov = 62.0
	cam.global_position = Vector3(cam_x, cam_y, cam_z)
	cam.look_at(Vector3(18.0, 18.0, 16.0), Vector3.UP)
	world.force_refresh_clutter_around(Vector3(cam_x, cam_y, cam_z))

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


func _nudge_clear_of_forest(eco: ForestEcosystem, target: Vector2, min_d: float = 2.3) -> Vector2:
	if eco == null:
		return target
	var p: Vector2 = target
	for _iter in range(6):
		var moved: bool = false
		for rec: Dictionary in eco.layer1_trees:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < min_d:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(1.0, 0.0)
				p = tp + dir * (min_d + 0.25)
				moved = true
		for rec: Dictionary in eco.layer2_trees:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < min_d * 0.85:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(0.0, 1.0)
				p = tp + dir * (min_d * 0.85 + 0.20)
				moved = true
		for rec: Dictionary in eco.layer3_saplings:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < 1.9:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(-1.0, 0.0)
				p = tp + dir * 2.2
				moved = true
		for rec: Dictionary in eco.layer4_shrubs:
			var tp := Vector2((rec["pos"] as Vector3).x, (rec["pos"] as Vector3).z)
			var d: float = p.distance_to(tp)
			if d < 2.2:
				var dir: Vector2 = (p - tp).normalized() if d > 0.01 else Vector2(0.0, -1.0)
				p = tp + dir * 2.5
				moved = true
		if not moved:
			break
	return p
