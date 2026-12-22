extends Node3D
## Capture the real depletion path at 60 fps. Pass the resource name after --.
var node := ResourceNode.new()
var frame := -6
var folder: String

func _ready() -> void:
	var kind := OS.get_cmdline_user_args()[-1]
	folder = ProjectSettings.globalize_path("res://../build/mining/" + kind)
	DirAccess.make_dir_recursive_absolute(folder)
	node.setup("preview",kind,Vector3.ZERO,0)
	add_child(node)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0.7,2.7,5.0)
	cam.look_at(Vector3(0,0.75,0))
	cam.fov = 35
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("293843")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.72
	env.ambient_light_color = Color("e8f0ff")
	cam.environment = env
	var light := DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees = Vector3(-47,-36,0)
	light.light_energy = 1.42
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 12
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(30,30)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color("475850")
	add_child(ground)

func _process(_delta: float) -> void:
	frame += 1
	if frame < 0:
		return
	if frame == 24:
		node.apply_harvest(node.hp)
	if frame == 144:
		get_tree().quit()
		return
	var index := frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("%03d.png" % index))
