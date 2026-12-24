class_name VillagePug
extends Node3D
## One reliable start event per game. The dog and ball are cosmetic on every peer.

const MODEL = preload("res://assets/models/chubs.glb")
const RANGE := 3.0
const RUN_TIME := 1.6
const THROW_TIME := 0.9
var playing := false
var dog: Node3D
var ball := MeshInstance3D.new()
var player: AnimationPlayer
var round_tween: Tween
var _height: Callable


func setup(house: Vector3, height: Callable) -> void:
	_height = height
	global_position = _ground(house + Vector3.RIGHT * 1.4)
	dog = MODEL.instantiate()
	add_child(dog)
	dog.rotation.y = PI / 2
	dog.find_child("Tank", true, false).hide()
	player = dog.find_child("AnimationPlayer", true, false)
	for clip in ["Idle", "Run", "Wag"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play("Idle")
	for mesh in dog.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 45.0
	var sphere := SphereMesh.new()
	sphere.radius = 0.075
	sphere.height = 0.15
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color("ee4827")
	sphere.material = leather
	ball.mesh = sphere
	add_child(ball)
	ball.hide()


func _ground(point: Vector3) -> Vector3:
	point.y = _height.call(point.x, point.z)
	return point


func nearby(pos: Vector3) -> bool:
	return global_position.distance_to(pos) <= RANGE or dog.global_position.distance_to(pos) <= RANGE


func in_yard(pos: Vector3) -> bool:
	var offset := pos - global_position
	return absf(offset.x + 0.7) < 2.4 and absf(offset.z) < 4.1


func fetch(from_pos: Vector3) -> void:
	playing = true
	var delta_pos := from_pos - global_position
	# Toss across the yard, away from the player's feet.
	var lane := Vector3.FORWARD if delta_pos.z > 0 else Vector3.BACK
	var end := _ground(global_position + lane * 2.4)
	var target := _ground(end + lane * 0.36) + Vector3.UP * 0.075
	var yaw := dog_yaw(delta_pos)
	dog.rotation.y = yaw
	player.play("Bark", 0.08)
	AudioManager.play_sfx_3d("chubs_bark", global_position, -3, 18, 0)
	round_tween = create_tween()
	var t := round_tween
	t.tween_interval(THROW_TIME)
	t.tween_callback(ball.show)
	t.tween_callback(player.play.bind("Run", 0.08, 1.5))
	t.tween_method(_throw.bind(from_pos + Vector3.UP * 1.1, target), 0.0, 1.0, 0.85)
	t.parallel().tween_property(dog, "rotation:y", yaw + angle_difference(yaw, dog_yaw(lane)), 0.25)
	t.parallel().tween_method(_run.bind(end, false), 0.0, 1.0, RUN_TIME).set_delay(0.21)
	t.tween_callback(player.play.bind("Idle", 0.08))
	t.tween_method(_pickup.bind(target), 0.0, 1.0, 0.2)
	t.tween_method(_turn.bind(dog_yaw(lane)), 0.0, PI, 0.42)
	t.tween_callback(player.play.bind("Run", 0.08, 1.5))
	t.tween_method(_run.bind(end, true), 1.0, 0.0, RUN_TIME)
	t.tween_callback(player.play.bind("Wag", 0.1))
	var return_yaw := yaw + angle_difference(yaw, dog_yaw(-lane))
	t.tween_method(_turn.bind(return_yaw), 0.0, yaw - return_yaw, 0.28)
	var drop := _ground(global_position + Vector3(sin(yaw), 0, cos(yaw)) * 0.52)
	t.tween_method(_drop.bind(drop + Vector3.UP * 0.075), 0.0, 1.0, 0.28)
	t.tween_interval(1.2)
	t.tween_property(dog, "rotation:y", yaw + angle_difference(yaw, PI / 2), 0.38)
	t.tween_callback(_finish)


func dog_yaw(direction: Vector3) -> float:
	return atan2(direction.x, direction.z)


func _throw(f: float, origin: Vector3, target: Vector3) -> void:
	ball.global_position = origin.lerp(target, f) + Vector3.UP * (3.2 * f * (1.0 - f))


func _mouth() -> Vector3:
	return dog.to_global(Vector3(0, 0.29, 0.36))


func _pickup(f: float, target: Vector3) -> void:
	ball.global_position = target.lerp(_mouth(), f)


func _turn(angle: float, start: float) -> void:
	dog.rotation.y = start + angle
	ball.global_position = _mouth()


func _run(f: float, end: Vector3, carrying: bool) -> void:
	dog.global_position = _ground(global_position.lerp(end, f))
	if carrying:
		ball.global_position = _mouth()


func _drop(f: float, target: Vector3) -> void:
	ball.global_position = _mouth().lerp(target, f * f)
	ball.scale = Vector3.ONE * (1.0 - maxf(f - 0.8, 0.0) * 5.0)


func _finish() -> void:
	ball.hide()
	ball.scale = Vector3.ONE
	player.play("Idle", 0.12)
	playing = false
