extends Node

const PerfTestUtil = preload("res://tests/PerfTestUtil.gd")


func _ready() -> void:
	PerfTestUtil.configure_background_test_window()
	call_deferred("_run")


func _run() -> void:
	PerfTestUtil.uncap_framerate("GFX_BENCH")
	if "--mip-check" in OS.get_cmdline_user_args():
		seed(15015)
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

	if "--mip-check" in OS.get_cmdline_user_args():
		var success := await _capture_mipmaps(world, cam)
		get_tree().quit(0 if success else 1)
		return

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
		world.hud._graphics_panel.visible = false
		world.hud.visible = false

	# Isolated SSAO/SSIL A/B trunk+grass proof shots near a sunlit forest-edge tree (away from rippling river)
	var cmp_dir: String = out_dir.path_join("comparisons/tier_separation_pass")
	DirAccess.make_dir_recursive_absolute(cmp_dir)
	var ab_info: Dictionary = _find_sunlit_edge_tree(world.forest_ecosystem, Vector2(-115.0, 55.0))
	var ab_tree_pos: Vector3 = ab_info["pos"]
	var ab_cam_dir: Vector2 = ab_info["dir"]
	var ab_base_y: float = world.get_terrain_height(ab_tree_pos.x, ab_tree_pos.z)
	var ab_cam_x: float = ab_tree_pos.x + ab_cam_dir.x * 5.2
	var ab_cam_z: float = ab_tree_pos.z + ab_cam_dir.y * 5.2
	var ab_cam_y: float = world.get_terrain_height(ab_cam_x, ab_cam_z) + 1.35
	cam.fov = 54.0
	cam.global_position = Vector3(ab_cam_x, ab_cam_y, ab_cam_z)
	cam.look_at(Vector3(ab_tree_pos.x, ab_base_y + 0.85, ab_tree_pos.z), Vector3.UP)
	GraphicsManager.apply_preset(GraphicsManager.QUALITY_HIGH, false)
	GraphicsManager.set_setting("wind", GraphicsManager.QUALITY_LOW, false)
	world.force_refresh_clutter_around(Vector3(ab_cam_x, ab_cam_y, ab_cam_z))

	var ab_specs: Array[Array] = [
		[GraphicsManager.QUALITY_LOW, GraphicsManager.QUALITY_LOW, "ab_ssao_off_ssil_off.png", "SSAO_OFF_SSIL_OFF"],
		[GraphicsManager.QUALITY_HIGH, GraphicsManager.QUALITY_LOW, "ab_ssao_high_ssil_off.png", "SSAO_HIGH_SSIL_OFF"],
		[GraphicsManager.QUALITY_HIGH, GraphicsManager.QUALITY_HIGH, "ab_ssao_high_ssil_high.png", "SSAO_HIGH_SSIL_HIGH"],
	]
	var ab_imgs: Dictionary = {}
	for ab in ab_specs:
		GraphicsManager.set_setting("ssao", int(ab[0]), false)
		GraphicsManager.set_setting("ssil", int(ab[1]), false)
		for _w in range(18):
			await get_tree().process_frame
		var img_ab := get_viewport().get_texture().get_image()
		var p_ab: String = cmp_dir.path_join(String(ab[2]))
		img_ab.save_png(p_ab)
		ab_imgs[String(ab[3])] = img_ab
		print("[AB_SHOT] Saved %s (tree=%.1f,%.1f canopy=%.2f cam_canopy=%.2f)" % [
			String(ab[2]),
			ab_tree_pos.x,
			ab_tree_pos.z,
			world.forest_ecosystem.sample_canopy(ab_tree_pos.x, ab_tree_pos.z) if world.forest_ecosystem != null else 0.0,
			world.forest_ecosystem.sample_canopy(ab_cam_x, ab_cam_z) if world.forest_ecosystem != null else 0.0,
		])
	var diff_ssao := _compute_img_diff(ab_imgs["SSAO_OFF_SSIL_OFF"] as Image, ab_imgs["SSAO_HIGH_SSIL_OFF"] as Image)
	var diff_ssil := _compute_img_diff(ab_imgs["SSAO_HIGH_SSIL_OFF"] as Image, ab_imgs["SSAO_HIGH_SSIL_HIGH"] as Image)
	print("[AB_DIFF] SSAO_OFF->HIGH mean_rgb_diff=%.4f mean_lum_delta=%.4f | SSIL_OFF->HIGH mean_rgb_diff=%.4f mean_lum_delta=%.4f" % [
		float(diff_ssao["mean_abs"]), float(diff_ssao["lum_delta"]),
		float(diff_ssil["mean_abs"]), float(diff_ssil["lum_delta"]),
	])

	world.queue_free()
	await get_tree().process_frame
	GraphicsManager.settings = orig_settings.duplicate(true)
	GraphicsManager.apply_global_render_settings()
	GraphicsManager.save_settings()
	get_tree().quit(0)


func _find_sunlit_edge_tree(eco: ForestEcosystem, ref_xz: Vector2) -> Dictionary:
	var fallback := {"pos": Vector3(ref_xz.x, 0.0, ref_xz.y), "dir": Vector2(-0.82, 0.57).normalized()}
	if eco == null:
		return fallback
	var dirs: Array[Vector2] = [
		Vector2(0.0, 1.0), Vector2(0.7, 0.7).normalized(), Vector2(1.0, 0.0),
		Vector2(0.7, -0.7).normalized(), Vector2(0.0, -1.0), Vector2(-0.7, -0.7).normalized(),
		Vector2(-1.0, 0.0), Vector2(-0.7, 0.7).normalized(),
	]
	var best := fallback
	var best_score: float = 1e9
	for rec: Dictionary in eco.layer1_trees:
		var p: Vector3 = rec["pos"]
		if absf(p.x) > 220.0 or absf(p.z) > 220.0:
			continue
		if absf(p.x) < 60.0: # Stay well away from the central river moat & water reflections
			continue
		var d_ref: float = Vector2(p.x, p.z).distance_to(ref_xz)
		if d_ref > best_score:
			continue
		# Require a sunlit open-meadow side 5.5m away from the trunk with low canopy and dry ground
		for dv: Vector2 in dirs:
			var cx: float = p.x + dv.x * 5.5
			var cz: float = p.z + dv.y * 5.5
			var cam_can: float = eco.sample_canopy(cx, cz)
			if cam_can > 0.28:
				continue
			if TerrainMath.get_height(cx, cz) < TerrainMath.get_water_level(cx, cz) + 2.5:
				continue
			# Also verify no other tree trunk sits directly between camera and target
			var blocked: bool = false
			var mid_x: float = p.x + dv.x * 2.8
			var mid_z: float = p.z + dv.y * 2.8
			for orec: Dictionary in eco.layer1_trees:
				var op: Vector3 = orec["pos"]
				if op.distance_squared_to(p) < 0.1:
					continue
				if Vector2(op.x - mid_x, op.z - mid_z).length() < 2.2:
					blocked = true
					break
			if blocked:
				continue
			best_score = d_ref
			best = {"pos": p, "dir": dv}
			break
	return best


func _compute_img_diff(a: Image, b: Image) -> Dictionary:
	if a == null or b == null:
		return {"mean_abs": 0.0, "lum_delta": 0.0}
	var w: int = mini(a.get_width(), b.get_width())
	var h: int = mini(a.get_height(), b.get_height())
	var step: int = 8
	var count: float = 0.0
	var abs_sum: float = 0.0
	var lum_sum: float = 0.0
	for y in range(0, h, step):
		for x in range(0, w, step):
			var ca: Color = a.get_pixel(x, y)
			var cb: Color = b.get_pixel(x, y)
			abs_sum += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			var la: float = 0.299 * ca.r + 0.587 * ca.g + 0.114 * ca.b
			var lb: float = 0.299 * cb.r + 0.587 * cb.g + 0.114 * cb.b
			lum_sum += (lb - la)
			count += 1.0
	return {
		"mean_abs": abs_sum / maxf(count, 1.0),
		"lum_delta": lum_sum / maxf(count, 1.0),
	}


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


# Keep unrelated settings on High. Use identical poses for every AA/texture pair.
func _capture_mipmaps(world: World, cam: Camera3D) -> bool:
	var output := ProjectSettings.globalize_path("res://../build/mip-check")
	DirAccess.make_dir_recursive_absolute(output)
	var camp := Vector3(-GameConfig.CAMP_X, world.get_terrain_height(-GameConfig.CAMP_X, GameConfig.CAMP_Z), GameConfig.CAMP_Z)
	var bridge := world.get_node("CitadelBridge_West").get_child(0) as MeshInstance3D
	var forest := _nudge_clear_of_forest(world.forest_ecosystem, Vector2(135, -175))
	var eye := Vector3(forest.x, world.get_terrain_height(forest.x, forest.y) + 1.7, forest.y)
	var views := {
		"pad": [camp + Vector3(-4, 1.85, 1), camp + Vector3(1, 0.22, 1)],
		"bridge": [bridge.global_position + Vector3(0, 1.7, 0), bridge.global_position + Vector3(10, 0.6, 0)],
		"forest": [eye, eye + Vector3(28, 0, -36)],
		"vista": [cam.global_position, Vector3(18, 18, 16)],
	}
	# A short fixed slide isolates subpixel changes on static masonry.
	if "--pad-motion" in OS.get_cmdline_user_args():
		cam.global_position = views.pad[0]
		cam.look_at(views.pad[1])
		world.force_refresh_clutter_around(cam.global_position)
		for frame in range(30):
			await get_tree().process_frame
		for step in range(16):
			cam.global_position = views.pad[0] + Vector3(0, 0, step * 0.002)
			await RenderingServer.frame_post_draw
			var frame_image := get_viewport().get_texture().get_image()
			if frame_image.get_size() != Vector2i(2560, 1440):
				return false
			var region := frame_image.get_region(Rect2i(480, 560, 1600, 320))
			if region.save_png(output.path_join("slide_%02d.png" % step)) != OK:
				return false
		return true

	for view in views:
		cam.global_position = views[view][0]
		cam.look_at(views[view][1])
		world.force_refresh_clutter_around(cam.global_position)
		for tier in range(3):
			GraphicsManager.settings["aa"] = tier
			GraphicsManager.settings["textures"] = tier
			GraphicsManager.apply_global_render_settings()
			var stats := await PerfTestUtil.measure_steady_fps(get_tree())
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var name_tag := "%s_%d" % [view, tier]
			if img.get_size() != Vector2i(2560, 1440) or img.save_png(output.path_join(name_tag + ".png")) != OK:
				push_error("Expected a writable 2560x1440 capture")
				return false
			print("MIP ", name_tag, " ", JSON.stringify(stats))
	return true
