extends Node3D
## Fixed camera and fixed time step for comparing gait changes on the actual game models.
var animals: Array[Animal] = []
var frame := -5
var folder: String

func _ready() -> void:
	folder = ProjectSettings.globalize_path("res://../build/wildlife_motion")
	DirAccess.make_dir_recursive_absolute(folder)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.6
	camera.position = Vector3(0, 0, 8)
	camera.far = 15
	add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("23323a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.65
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	add_child(sun)
	for i in 4:
		var animal := Animal.new()
		add_child(animal)
		var rabbit := i >= 2
		var origin := Vector3(-1.88 if i % 2 == 0 else 1.57, -2.04 if rabbit else 0.12, 0)
		animal.setup(str(i), "rabbit" if rabbit else "deer", origin, -1.36, null)
		animal.set_physics_process(false)
		animal._label.hide()
		if rabbit:
			animal.scale = Vector3.ONE * 2.05
		animals.append(animal)
		var ground := MeshInstance3D.new()
		ground.mesh = BoxMesh.new()
		ground.mesh.size = Vector3(3.24, 0.015, 0.1)
		ground.position = Vector3(-1.72 if i % 2 == 0 else 1.72, origin.y - 0.008, 0)
		ground.material_override = StandardMaterial3D.new()
		ground.material_override.albedo_color = Color("8eac99")
		add_child(ground)
		var caption := Label.new()
		caption.text = ["DEER    /    WALK", "DEER    /    GALLOP", "RABBIT    /    HOP", "RABBIT    /    FLEE"][i]
		caption.position = Vector2(30 + 600 * (i % 2), 12 if i < 2 else 411)
		caption.add_theme_font_size_override("font_size", 19)
		caption.modulate = Color("cfe8db")
		add_child(caption)

func _process(_delta: float) -> void:
	frame += 1
	if frame < 0:
		return
	if frame >= 180:
		get_tree().quit()
		return
	for i in 4:
		var animal := animals[i]
		var run := i % 2 == 1
		animal.update_procedural_animation(1.0 / 60, animal.run_speed if run else animal.walk_speed, run)
	var index := frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("%03d.png" % index))
