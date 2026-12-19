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
	var fp_x: float = -68.0
	var fp_z: float = 16.0
	var fp_y: float = world.get_terrain_height(fp_x, fp_z)
	if p1:
		p1.global_position = Vector3(fp_x, fp_y + 0.15, fp_z)
		p1.look_at(Vector3(-26.0, 2.8, 0.0), Vector3.UP)
		p1.rotation.x = 0.0
		p1.rotation.z = 0.0
		p1._camera.rotation.x = -0.05
	if p2:
		var p2_x: float = -18.0
		var p2_z: float = 4.0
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

	# Elevated panoramic overview showing the meandering river, Citadel Island, bridges, rolling hills & 1 km² forest
	var ov_cam := Camera3D.new()
	ov_cam.fov = 60.0
	ov_cam.far = 1400.0
	world.add_child(ov_cam)
	ov_cam.global_position = Vector3(-150.0, 82.0, 160.0)
	ov_cam.look_at(Vector3(0.0, 4.0, 0.0), Vector3.UP)
	ov_cam.current = true
	world.force_refresh_clutter_around(Vector3(-12.0, 3.6, 12.0))

	for _i in range(6):
		await get_tree().process_frame

	var ov_img := get_viewport().get_texture().get_image()
	var ov_path := out_dir.path_join("%s_overview.png" % _prefix)
	ov_img.save_png(ov_path)
	print("[CAPTURE] Saved ", ov_path)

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

	# Stage wildlife on an open sunlit western meadow slope overlooking the meandering river & Citadel Island
	var w_cx: float = -64.0
	var w_cz: float = 22.0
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
