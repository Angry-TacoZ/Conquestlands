extends Node3D
## Real CharacterBody3D motion on two inclined collision planes, fixed at 60 Hz.
var animals: Array[Animal] = []
var frame := -5
var caption := Label.new()
var folder: String

func _ready() -> void:
	folder = ProjectSettings.globalize_path("res://../build/transitions")
	DirAccess.make_dir_recursive_absolute(folder)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.4
	camera.position = Vector3(0, 0, 8)
	add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("20313c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.72
	camera.environment = env
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 25, 0)
	add_child(light)
	for i in 2:
		var angle := deg_to_rad(8.0 if i == 0 else -8.0)
		var lane := StaticBody3D.new()
		lane.position = Vector3(0, 0.40 if i == 0 else -2.18, 0)
		lane.rotation.z = angle
		lane.collision_layer = 1 << i
		add_child(lane)
		var floor_shape := CollisionShape3D.new()
		floor_shape.shape = BoxShape3D.new()
		floor_shape.shape.size = Vector3(20, 0.08, 2)
		floor_shape.position.y = -0.04
		lane.add_child(floor_shape)
		_bar(lane, 0, -0.04, 20, 0.08, "84aa9a")
		for m in range(-10, 11):
			_bar(lane, m, -0.12, 0.02, 0.16, "587e77")
		var a := Animal.new()
		add_child(a)
		a.setup(str(i), "deer" if i == 0 else "rabbit", lane.to_global(Vector3(-4.2, 0.015, 0)), -PI / 2, null)
		a.collision_mask = lane.collision_layer
		a.set_physics_process(false)
		a._label.hide()
		animals.append(a)
	caption.position = Vector2(30, 20)
	caption.add_theme_font_size_override("font_size", 24)
	caption.modulate = Color("c8eadb")
	add_child(caption)

func _bar(lane: Node3D, x: float, y: float, w: float, h: float, tint: String) -> void:
	var bar := MeshInstance3D.new()
	bar.mesh = BoxMesh.new()
	bar.mesh.size = Vector3(w, h, 0.1)
	bar.position = Vector3(x, y, 0)
	bar.material_override = StandardMaterial3D.new()
	bar.material_override.albedo_color = Color(tint)
	lane.add_child(bar)

func _physics_process(dt: float) -> void:
	frame += 1
	if frame >= 210:
		get_tree().quit()
		return
	var flee := (frame >= 57 and frame < 86) or (frame >= 139 and frame < 158)
	var walk := (frame >= 15 and frame < 57) or (frame >= 86 and frame < 104)
	caption.text = "08°    /    " + ("FLEE" if flee else ("WALK + HOP" if walk else "STOP"))
	for a in animals:
		a.velocity = Vector3(a.run_speed if flee else (a.walk_speed if walk else 0.0), -0.1, 0.0)
		a.move_and_slide()
		if a.is_on_floor():
			a._align_to_floor(dt, a.get_floor_normal())
		a.update_procedural_animation(dt, absf(a.get_position_delta().x) / dt, flee)
		if frame in [12, 135, 205]:
			var normal := a.get_floor_normal()
			var plane := Vector3(0, 0.40 if a.species == "deer" else -2.18, 0)
			var heights := []
			for leg in a._legs:
				var low := INF
				for vertex in leg.foot.mesh.get_faces():
					low = minf(low, normal.dot(leg.foot.global_transform * vertex - plane))
				heights.append(low)
			print("SLOPE ", frame, " ", a.species, " ", normal, " ", heights)
	if frame >= 0:
		var index := frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("%03d.png" % index))
