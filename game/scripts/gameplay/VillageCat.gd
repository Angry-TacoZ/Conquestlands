class_name VillageCat
extends Node3D
## Rengar keeps his seat. The host sends one cue and the animation drives the toy.

const SEAT_HEIGHT := 0.55
var player: AnimationPlayer
var playing := false
var _fold_next := true
var thread := MeshInstance3D.new()
var pom := MeshInstance3D.new()


func _ready() -> void:
	var chair := preload("res://assets/models/rengar_chair.glb").instantiate()
	var cat := preload("res://assets/models/rengar.glb").instantiate()
	for model: Node3D in [chair, cat]:
		add_child(model)
		model.position.y = SEAT_HEIGHT
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			mesh.visibility_range_end = 44.0
	player = cat.find_child("AnimationPlayer", true, false)
	player.get_animation("Rest").loop_mode = Animation.LOOP_NONE
	player.animation_finished.connect(_finished)
	player.play("Rest")
	var cord := CylinderMesh.new()
	cord.height = 0.32
	cord.top_radius = 0.002
	cord.bottom_radius = 0.002
	thread.mesh = cord
	var yarn := SphereMesh.new()
	yarn.radius = 0.025
	yarn.height = 0.05
	var wool := StandardMaterial3D.new()
	wool.albedo_color = Color("e68796")
	yarn.material = wool
	pom.mesh = yarn
	add_child(thread)
	thread.add_child(pom)
	pom.position.y = -0.16
	thread.hide()
	set_process(false)


func nearby(pos: Vector3) -> bool:
	var local := to_local(pos)
	return local.z > 0 and local.length() < 2.6


func play() -> void:
	playing = true
	player.play("Play", 0.12 if player.current_animation == "Rest" else 0.74)
	thread.show()
	set_process(true)
	_process(0)


func _process(_delta: float) -> void:
	var t := player.current_animation_position / player.current_animation_length
	var swing := sin(TAU * t)
	var raise := 1.0 - smoothstep(0, 0.22, t) + smoothstep(0.73, 1, t)
	# The paw reaches its highest point at 44% of the clip.
	var tap := smoothstep(0.43, 0.49, t) * (1 - smoothstep(0.49, 0.7, t))
	thread.rotation.z = -0.45 * tap
	thread.position = Vector3(-0.055 + 0.19 * swing, SEAT_HEIGHT + 0.338 + 0.18 * raise, 0.217)
	thread.scale = Vector3.ONE * maxf(0.001, 1 - raise)


func _finished(clip: StringName) -> void:
	match clip:
		"Play":
			playing = false
			set_process(false)
			thread.hide()
			player.play("Rest", 0.16)
		"Rest":
			player.play("Fold" if _fold_next else "Curl")
			_fold_next = not _fold_next
		"Fold":
			player.play("Curl")
		"Curl":
			player.play("Rest" if player.current_animation_position < 0.01 else "Sleep")
		"Sleep":
			player.play_backwards("Curl")
