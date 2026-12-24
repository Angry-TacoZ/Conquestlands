extends Node3D

# Fixed camera, team assignments and poses for artist comparisons.
func _ready() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.16
	camera.position = Vector3(0, 0.95, -5)
	camera.rotation.y = PI
	add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("303841")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.65
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 145, 0)
	sun.light_energy = 1.15
	add_child(sun)
	var rigs: Array[SurvivorRig] = []
	for i in 4:
		var rig := SurvivorRig.new()
		add_child(rig)
		rig.position.x = (1.5 - i) * 0.96
		rig.build(false, "male" if i < 2 else "female")
		rig.set_team(GameConfig.TEAM_RED if i % 2 == 0 else GameConfig.TEAM_BLUE)
		rig.apply_pose(0, 0, 0, 0)
		rigs.append(rig)
	for view in ["front", "back", "motion", "armor"]:
		for i in 4:
			var rig := rigs[i]
			rig.rotation.y = PI if view == "back" else 0.0
			if view == "motion":
				rig.rotation.y = 0.55
				camera.size = 2.36
				rig.position.x += 0.09
				rig.apply_villager_pose("walk" if i % 2 == 0 else "sit", 1.2)
			if view == "armor":
				rig.position.x = (1.5 - i) * 0.96
				rig.apply_pose(0, 0, 0, 0)
				var gear := {}
				for slot in ["head", "chest", "legs", "feet", "wrists"]:
					gear[slot] = ["hide_", "bronze_", "leather_", "bronze_"][i] + slot
				rig.apply_equipment(gear)
				assert(rig.active_visual_slots.size() == 5)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var result := get_viewport().get_texture().get_image().save_png("res://../build/" + view + ".png")
		if result != OK:
			get_tree().quit(1)
			return
	get_tree().quit()
