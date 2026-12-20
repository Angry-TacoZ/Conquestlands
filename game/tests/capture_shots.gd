extends Node

var _prefix: String = "before"


func _ready() -> void:
	var all_args: Array[String] = []
	for a in OS.get_cmdline_args():
		all_args.append(a)
	for a in OS.get_cmdline_user_args():
		all_args.append(a)
	for i in range(all_args.size()):
		if all_args[i] == "--prefix" and i + 1 < all_args.size():
			_prefix = all_args[i + 1]

	call_deferred("_capture")


func _capture() -> void:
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
	var p2: Player = world.players.get(2)
	var fp_x: float = -82.0
	var fp_z: float = 82.0
	var fp_y: float = world.get_terrain_height(fp_x, fp_z)
	if p1:
		p1.global_position = Vector3(fp_x, fp_y + 0.15, fp_z)
		p1.look_at(Vector3(12.0, 18.0, 15.0), Vector3.UP)
		p1.rotation.x = 0.0
		p1.rotation.z = 0.0
		p1._camera.rotation.x = 0.04
	if p2:
		var p2_x: float = -16.0
		var p2_z: float = 64.0
		p2.global_position = Vector3(p2_x, world.get_terrain_height(p2_x, p2_z) + 0.15, p2_z)
		p2._target_pos = p2.global_position
		p2.look_at(Vector3(fp_x, fp_y + 1.6, fp_z), Vector3.UP)
		p2.rotation.x = 0.0
		p2.rotation.z = 0.0
		p2._target_yaw = p2.rotation.y
	world.force_refresh_clutter_around(Vector3(fp_x, fp_y, fp_z))

	for _i in range(6):
		await get_tree().process_frame

	var out_dir := ProjectSettings.globalize_path("res://../art/previews")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var fp_img := get_viewport().get_texture().get_image()
	var fp_path := out_dir.path_join("%s_fp.png" % _prefix)
	fp_img.save_png(fp_path)
	print("[CAPTURE] Saved ", fp_path)

	# Elevated panoramic overview facing north: coastal plain -> 360° island + bridges -> dense mixed forests -> northern mountains & clouds
	var ov_cam := Camera3D.new()
	ov_cam.fov = 60.0
	ov_cam.far = 1600.0
	world.add_child(ov_cam)
	ov_cam.global_position = Vector3(-120.0, 145.0, 290.0)
	ov_cam.look_at(Vector3(0.0, 15.0, -40.0), Vector3.UP)
	ov_cam.current = true
	world.force_refresh_clutter_around(Vector3(-12.0, 12.6, 60.0))

	for _i in range(6):
		await get_tree().process_frame

	var ov_img := get_viewport().get_texture().get_image()
	var ov_path := out_dir.path_join("%s_overview.png" % _prefix)
	ov_img.save_png(ov_path)
	var ov_t0: int = Time.get_ticks_usec()
	for _i in range(15):
		await get_tree().process_frame
	var ov_ms: float = float(Time.get_ticks_usec() - ov_t0) / (1000.0 * 15.0)
	print("[CAPTURE] Saved %s | steady FPS=%.1f (%.2fms) draws=%d prims=%d" % [
		ov_path, 1000.0 / maxf(ov_ms, 0.01), ov_ms,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
	])

	# Dense NE Appalachian forest interior view (1.7m eye height, nudged clear of trunks/saplings/shrubs)
	var f_pt: Vector2 = _nudge_clear_of_forest(world.forest_ecosystem, Vector2(135.0, -175.0), 2.3)
	var f_cam_x: float = f_pt.x
	var f_cam_z: float = f_pt.y
	var f_cam_y: float = world.get_terrain_height(f_cam_x, f_cam_z) + 1.7
	var f_tgt_x: float = f_cam_x + 28.0
	var f_tgt_z: float = f_cam_z - 36.0
	var f_tgt_y: float = world.get_terrain_height(f_tgt_x, f_tgt_z) + 2.2
	var f_cam := Camera3D.new()
	f_cam.fov = 68.0
	f_cam.far = 1400.0
	world.add_child(f_cam)
	f_cam.global_position = Vector3(f_cam_x, f_cam_y, f_cam_z)
	f_cam.look_at(Vector3(f_tgt_x, f_tgt_y, f_tgt_z), Vector3.UP)
	f_cam.current = true
	world.force_refresh_clutter_around(Vector3(f_cam_x, f_cam_y, f_cam_z))

	for _i in range(30):
		await get_tree().process_frame
	var f_t0: int = Time.get_ticks_usec()
	for _i in range(15):
		await get_tree().process_frame
	var f_ms: float = float(Time.get_ticks_usec() - f_t0) / (1000.0 * 15.0)

	var f_img := get_viewport().get_texture().get_image()
	var f_path := out_dir.path_join("%s_forest.png" % _prefix)
	f_img.save_png(f_path)
	var f_can: float = world.forest_ecosystem.sample_canopy(f_cam_x, f_cam_z) * 100.0 if world.forest_ecosystem != null else 0.0
	print("[CAPTURE] Saved %s | canopy=%.1f%% steady FPS=%.1f (%.2fms) draws=%d prims=%d" % [
		f_path, f_can, 1000.0 / maxf(f_ms, 0.01), f_ms,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
	])

	# Upward canopy shot inside dense NE forest at 1.7m eye height
	f_cam.look_at(Vector3(f_cam_x + 0.5, f_cam_y + 18.0, f_cam_z - 1.5), Vector3.UP)
	for _i in range(6):
		await get_tree().process_frame
	var fu_img := get_viewport().get_texture().get_image()
	var fu_path := out_dir.path_join("%s_forest_upward.png" % _prefix)
	fu_img.save_png(fu_path)
	print("[CAPTURE] Saved ", fu_path)

	# Forest edge view from sunlit open meadow looking into the dark NE Appalachian forest wall
	var fe_pt: Vector2 = _nudge_clear_of_forest(world.forest_ecosystem, Vector2(6.0, -76.0), 3.5)
	var fe_x: float = fe_pt.x
	var fe_z: float = fe_pt.y
	var fe_y: float = world.get_terrain_height(fe_x, fe_z) + 1.7
	f_cam.global_position = Vector3(fe_x, fe_y, fe_z)
	f_cam.look_at(Vector3(105.0, world.get_terrain_height(105.0, -180.0) + 9.0, -180.0), Vector3.UP)
	world.force_refresh_clutter_around(Vector3(fe_x, fe_y, fe_z))
	for _i in range(6):
		await get_tree().process_frame
	var fe_img := get_viewport().get_texture().get_image()
	var fe_path := out_dir.path_join("%s_forest_edge.png" % _prefix)
	fe_img.save_png(fe_path)
	print("[CAPTURE] Saved ", fe_path)

	# Close-up wildlife & forest shot: stage 2 rabbits (crouch + mid-air hop) and 2 deer (walk stride + gallop bound)
	var deer_list: Array[Animal] = []
	var rabbit_list: Array[Animal] = []
	var bear_inst: Animal = null
	for uid in world.animals:
		var an: Animal = world.animals[uid]
		if an.species == "deer":
			deer_list.append(an)
		elif an.species == "rabbit":
			rabbit_list.append(an)
		elif an.species == "bear" and bear_inst == null:
			bear_inst = an

	# Stage wildlife on an open sunlit western meadow slope outside the 360° Citadel moat
	var w_cx: float = -90.0
	var w_cz: float = 88.0
	var sight_mid := Vector2(w_cx, w_cz + 3.6)
	for uid in world.resource_nodes:
		var rn: ResourceNode = world.resource_nodes[uid]
		if rn.resource_type == "wood" and Vector2(rn.global_position.x, rn.global_position.z).distance_to(sight_mid) < 10.0:
			rn.visible = false
	if rabbit_list.size() >= 2:
		rabbit_list[0].set_physics_process(false)
		rabbit_list[0].global_position = Vector3(w_cx - 3.6, world.get_terrain_height(w_cx - 3.6, w_cz + 1.4), w_cz + 1.4)
		rabbit_list[0].rotation.y = 1.35
		rabbit_list[0].set_animation_pose(0.11, false)
		rabbit_list[1].set_physics_process(false)
		rabbit_list[1].global_position = Vector3(w_cx - 2.3, world.get_terrain_height(w_cx - 2.3, w_cz + 0.9), w_cz + 0.9)
		rabbit_list[1].rotation.y = 1.40
		rabbit_list[1].set_animation_pose(0.46, true)
	if deer_list.size() >= 2:
		deer_list[0].set_physics_process(false)
		deer_list[0].global_position = Vector3(w_cx - 0.5, world.get_terrain_height(w_cx - 0.5, w_cz + 0.2), w_cz + 0.2)
		deer_list[0].rotation.y = 1.45
		deer_list[0].set_animation_pose(PI * 0.5, false)
		deer_list[1].set_physics_process(false)
		deer_list[1].global_position = Vector3(w_cx + 2.1, world.get_terrain_height(w_cx + 2.1, w_cz - 0.5), w_cz - 0.5)
		deer_list[1].rotation.y = 1.45
		deer_list[1].set_animation_pose(PI * 0.35, true)
	if bear_inst:
		bear_inst.set_physics_process(false)
		bear_inst.global_position = Vector3(w_cx + 4.8, world.get_terrain_height(w_cx + 4.8, w_cz - 1.1), w_cz - 1.1)
		bear_inst.rotation.y = 0.85

	var w_cam_x: float = w_cx
	var w_cam_z: float = w_cz + 7.2
	var w_cam_y: float = world.get_terrain_height(w_cam_x, w_cam_z) + 2.1
	var w_target_y: float = world.get_terrain_height(w_cx, w_cz) + 0.95
	var w_cam := Camera3D.new()
	w_cam.fov = 52.0
	w_cam.far = 1400.0
	world.add_child(w_cam)
	w_cam.global_position = Vector3(w_cam_x, w_cam_y, w_cam_z)
	w_cam.look_at(Vector3(w_cx, w_target_y, w_cz), Vector3.UP)
	w_cam.current = true
	world.force_refresh_clutter_around(Vector3(w_cx, w_target_y, w_cz))

	for _i in range(6):
		await get_tree().process_frame

	var w_img := get_viewport().get_texture().get_image()
	var w_path := out_dir.path_join("%s_wildlife.png" % _prefix)
	w_img.save_png(w_path)
	print("[CAPTURE] Saved ", w_path)

	# Character & Inventory [Tab] panel screenshot with populated gear & resources
	if p1 and world.hud:
		p1.inventory = {"wood": 24, "stone": 18, "hide": 11, "copper": 6, "tin": 4, "bronze": 5, "arrows": 14}
		p1.equipment = {
			"head": "bronze_helm",
			"chest": "hide_tunic",
			"legs": "leather_trousers",
			"feet": "hide_boots",
			"wrists": "bronze_vambraces",
			"weapon": "bronze_spear",
			"off_hand": "bronze_buckler",
		}
		p1.bag_items = ["stone_axe", "stone_pickaxe", "light_bow", "wood_shield", "hide_hood", "bronze_cuirass", "leather_boots"]
		world.hud.visible = true
		world.hud._inv_panel.visible = true
		world.hud.refresh_player(p1)
		world.hud._rebuild_inventory_panel()
		for _i in range(4):
			await get_tree().process_frame
		var inv_img := get_viewport().get_texture().get_image()
		var inv_path := out_dir.path_join("%s_inventory.png" % _prefix)
		inv_img.save_png(inv_path)
		print("[CAPTURE] Saved ", inv_path)

		# Tactical Map [M] screenshot with Neutral, Crimson, and Cobalt nodes
		world.hud._inv_panel.visible = false
		if world.territory_nodes.has("citadel"):
			world.territory_nodes["citadel"].set_owner_team(GameConfig.TEAM_RED)
		if world.territory_nodes.has("west_outpost"):
			world.territory_nodes["west_outpost"].set_owner_team(GameConfig.TEAM_RED)
		if world.territory_nodes.has("east_outpost"):
			world.territory_nodes["east_outpost"].set_owner_team(GameConfig.TEAM_BLUE)
		world.scores = {GameConfig.TEAM_RED: 64, GameConfig.TEAM_BLUE: 42}
		world.hud.toggle_map_panel()
		world.hud._refresh_map_panel()
		if world.hud._map_view:
			world.hud._map_view.queue_redraw()
		for _i in range(4):
			await get_tree().process_frame
		var map_img := get_viewport().get_texture().get_image()
		var map_path := out_dir.path_join("%s_map.png" % _prefix)
		map_img.save_png(map_path)
		print("[CAPTURE] Saved ", map_path)

	world.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)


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
