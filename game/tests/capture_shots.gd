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
	if p1:
		p1.global_position = Vector3(-22.0, 0.1, 10.0)
		p1.look_at(Vector3(0.0, 1.5, 0.0), Vector3.UP)
		p1.rotation.x = 0.0
		p1.rotation.z = 0.0
	if p2:
		p2.global_position = Vector3(-16.5, 0.1, 7.5)
		p2._target_pos = p2.global_position
		p2.look_at(Vector3(-22.0, 1.5, 10.0), Vector3.UP)
		p2.rotation.x = 0.0
		p2.rotation.z = 0.0
		p2._target_yaw = p2.rotation.y

	for _i in range(4):
		await get_tree().process_frame

	var out_dir := ProjectSettings.globalize_path("res://../art/previews")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var fp_img := get_viewport().get_texture().get_image()
	var fp_path := out_dir.path_join("%s_fp.png" % _prefix)
	fp_img.save_png(fp_path)
	print("[CAPTURE] Saved ", fp_path)

	# Elevated overview camera
	var ov_cam := Camera3D.new()
	ov_cam.fov = 60.0
	ov_cam.far = 300.0
	world.add_child(ov_cam)
	ov_cam.global_position = Vector3(-32.0, 20.0, 34.0)
	ov_cam.look_at(Vector3(0.0, 1.5, 0.0), Vector3.UP)
	ov_cam.current = true

	for _i in range(4):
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

	if rabbit_list.size() >= 2:
		# Rabbit 1: grounded crouch preparing to spring
		rabbit_list[0].set_physics_process(false)
		rabbit_list[0].global_position = Vector3(-25.0, 0.0, 12.6)
		rabbit_list[0].rotation.y = 1.35
		rabbit_list[0].set_animation_pose(0.11, false)
		# Rabbit 2: mid-air hop apex with kicked-back hind legs & swept ears
		rabbit_list[1].set_physics_process(false)
		rabbit_list[1].global_position = Vector3(-23.7, 0.0, 12.1)
		rabbit_list[1].rotation.y = 1.40
		rabbit_list[1].set_animation_pose(0.46, true)
	if deer_list.size() >= 2:
		# Deer 1: classic diagonal walking stride
		deer_list[0].set_physics_process(false)
		deer_list[0].global_position = Vector3(-21.8, 0.0, 11.4)
		deer_list[0].rotation.y = 1.45
		deer_list[0].set_animation_pose(PI * 0.5, false)
		# Deer 2: fleeing bounding gallop
		deer_list[1].set_physics_process(false)
		deer_list[1].global_position = Vector3(-19.2, 0.0, 10.7)
		deer_list[1].rotation.y = 1.45
		deer_list[1].set_animation_pose(PI * 0.35, true)
	if bear_inst:
		bear_inst.set_physics_process(false)
		bear_inst.global_position = Vector3(-16.5, 0.0, 10.1)
		bear_inst.rotation.y = 0.85

	var w_cam := Camera3D.new()
	w_cam.fov = 52.0
	w_cam.far = 260.0
	world.add_child(w_cam)
	w_cam.global_position = Vector3(-21.2, 1.85, 17.6)
	w_cam.look_at(Vector3(-21.2, 0.95, 11.4), Vector3.UP)
	w_cam.current = true

	for _i in range(4):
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

	world.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)
