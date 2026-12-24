extends Node
func _ready():
	call_deferred("run")

func run():
	seed(15015)
	NetworkManager.players={1:{"name":"Audit","team":GameConfig.TEAM_RED,"ready":true}}
	var world:World=load("res://scenes/world.tscn").instantiate()
	get_tree().root.add_child(world)
	for i in 6: await get_tree().process_frame
	var counts := {"reed":0,"tall_grass":0}
	for plant in world.resource_nodes.values():
		if counts.has(plant.resource_type):
			counts[plant.resource_type] += 1
			assert(not world._near_bridge(Vector2(plant.position.x,plant.position.z)))
	assert(counts.reed > 0 and counts.tall_grass > 0)
	print("Generated patches ", counts)
	world.hud.hide()
	world.players[1].hide()
	var cam=Camera3D.new()
	world.add_child(cam)
	cam.current=true
	cam.fov=70
	world.set_time_of_day_hours(14.0,true)
	var out=ProjectSettings.globalize_path("res://../build/"+("high_before" if "--before" in OS.get_cmdline_user_args() else "high_after")+"/")
	DirAccess.make_dir_recursive_absolute(out)
	const Perf=preload("res://tests/PerfTestUtil.gd")
	Perf.uncap_framerate("GRASS")
	for tier in [0,1,2]:
		GraphicsManager.apply_preset(tier,false)
		for label in ["slope","bank","far","near","village","dawn","bark"]:
			cam.fov=70
			world.set_time_of_day_hours(7.0 if label=="dawn" else 14.0,true)
			if label=="village" or label=="dawn":
				cam.global_position=Vector3(-385,world.get_terrain_height(-385,64)+6,64)
				cam.look_at(Vector3(-440,18,50))
			elif label=="bark":
				var tree: ResourceNode
				var best := INF
				for node: ResourceNode in world.resource_nodes.values():
					if node.resource_type=="wood" and node.position.distance_to(Vector3(-426,16,76)) < best:
						tree=node
						best=node.position.distance_to(Vector3(-426,16,76))
				cam.global_position=tree.position+Vector3(2.3,1.7,1.5)
				cam.look_at(tree.position+Vector3.UP*2.4)
			elif label=="slope":
				cam.global_position=Vector3(191,world.get_terrain_height(191,80)+0.38,80)
				cam.look_at(cam.global_position+Vector3(0.42,0.09,-1))
			elif label=="bank":
				cam.global_position=Vector3(56,world.get_terrain_height(56,263)+2,263)
				cam.look_at(Vector3(68,TerrainMath.get_water_level(68,242),242))
			elif label=="far":
				var target=Vector3(-442,16,50)
				cam.global_position=target+Vector3(1,0.46,0).normalized()*205
				cam.look_at(target)
				cam.fov=rad_to_deg(2*atan(14.0/205))
			else:
				cam.global_position=Vector3(-426,world.get_terrain_height(-426,76)+1.7,76)
				cam.look_at(cam.global_position+Vector3(-20,-4,-8))
			world.force_refresh_clutter_around(cam.global_position)
			var m=await Perf.measure_steady_fps(get_tree(),12,30,500000)
			print("GRASS ",tier,label," ",m["fps"]," ",m["p95_ms"]," ",m["vram_mb"])
			get_viewport().get_texture().get_image().save_png(out+label+str(tier)+".png")
	get_tree().quit()
