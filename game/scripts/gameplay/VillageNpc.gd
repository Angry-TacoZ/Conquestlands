class_name VillageNpc
extends Node3D

## Ambient camp villager NPC with zero blocking collider or RPC overhead.
## Loops smoothly through walking, bending over to tend village pots, and
## sitting on a wooden log by the campfire.

const WALK_SPEED := 1.55
const BEND_DURATION := 4.5
const SIT_DURATION := 5.5
const IDLE_DURATION := 2.0
const POSE_BLEND_IN := 0.6

var rig: SurvivorRig = null
var current_state: String = "walk"

var _sub_state: String = "walk_to_work"
var _timer: float = 0.0
var _phase: float = 0.0
var _pose_blend: float = 0.0
var _waypoints: Array[Vector3] = []
var _seat_pos: Vector3 = Vector3.ZERO
var _seat_face_pos: Vector3 = Vector3.ZERO
var _work_pos: Vector3 = Vector3.ZERO
var _work_face_pos: Vector3 = Vector3.ZERO
var _height_fn: Callable = Callable()


func setup(
	waypoints: Array[Vector3],
	seat_pos: Vector3,
	seat_face_pos: Vector3,
	work_pos: Vector3,
	work_face_pos: Vector3,
	height_fn: Callable,
	team_id: int = GameConfig.TEAM_RED,
	gender: String = "male"
) -> void:
	_waypoints = waypoints.duplicate()
	_seat_pos = seat_pos
	_seat_face_pos = seat_face_pos
	_work_pos = work_pos
	_work_face_pos = work_face_pos
	_height_fn = height_fn

	rig = SurvivorRig.new()
	rig.name = "VillagerRig"
	add_child(rig)
	rig.build(false, gender)
	rig.set_team(team_id)
	rig.set_render_layer_and_shadows(1, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)

	if not _waypoints.is_empty():
		global_position = _ground_point(_waypoints[0])
	else:
		global_position = _ground_point(_work_pos)
	_sub_state = "walk_to_work"
	current_state = "walk"
	_timer = 0.0
	_pose_blend = 0.0
	_face_toward(_work_pos, 1.0)
	rig.apply_villager_pose("walk", 0.0, 1.0)


func _ground_point(p: Vector3) -> Vector3:
	if _height_fn.is_valid():
		return Vector3(p.x, float(_height_fn.call(p.x, p.z)), p.z)
	return p


func _face_toward(target: Vector3, weight: float) -> void:
	var dir := Vector3(target.x - position.x, 0.0, target.z - position.z)
	if dir.length_squared() < 0.0001:
		return
	# SurvivorRig is rotated PI so character faces local -Z
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(weight, 0.0, 1.0))


func _move_toward_target(target: Vector3, delta: float) -> bool:
	var cur := Vector2(position.x, position.z)
	var dst := Vector2(target.x, target.z)
	var to := dst - cur
	var dist := to.length()
	if dist <= 0.14:
		var snapped := _ground_point(target)
		position = snapped
		return true
	var step := minf(dist, WALK_SPEED * delta)
	var nxt := cur + to.normalized() * step
	var wp := _ground_point(Vector3(nxt.x, position.y, nxt.y))
	_face_toward(wp, minf(1.0, delta * 6.0))
	position = wp
	return false


func _process(delta: float) -> void:
	step_sim(delta)


func step_sim(delta: float) -> void:
	if rig == null or delta <= 0.0:
		return
	_phase += delta
	_timer += delta

	match _sub_state:
		"walk_to_work":
			current_state = "walk"
			_pose_blend = maxf(0.0, _pose_blend - delta * 2.5)
			if _move_toward_target(_work_pos, delta):
				_sub_state = "bend_over"
				_timer = 0.0
				_pose_blend = 0.0
			else:
				rig.apply_villager_pose("walk", _phase, 1.0)
		"bend_over":
			current_state = "bend_over"
			_face_toward(_work_face_pos, minf(1.0, delta * 5.0))
			if _timer < POSE_BLEND_IN:
				_pose_blend = _timer / POSE_BLEND_IN
			elif _timer > BEND_DURATION - POSE_BLEND_IN:
				_pose_blend = maxf(0.0, (BEND_DURATION - _timer) / POSE_BLEND_IN)
			else:
				_pose_blend = 1.0
			rig.apply_villager_pose("bend_over", _phase, _pose_blend)
			if _timer >= BEND_DURATION:
				_sub_state = "walk_to_seat"
				_timer = 0.0
		"walk_to_seat":
			current_state = "walk"
			_pose_blend = maxf(0.0, _pose_blend - delta * 2.5)
			if _move_toward_target(_seat_pos, delta):
				_sub_state = "sit"
				_timer = 0.0
				_pose_blend = 0.0
			else:
				rig.apply_villager_pose("walk", _phase, 1.0)
		"sit":
			current_state = "sit"
			_face_toward(_seat_face_pos, minf(1.0, delta * 5.0))
			if _timer < 0.7:
				_pose_blend = _timer / 0.7
			elif _timer > SIT_DURATION - 0.7:
				_pose_blend = maxf(0.0, (SIT_DURATION - _timer) / 0.7)
			else:
				_pose_blend = 1.0
			rig.apply_villager_pose("sit", _phase, _pose_blend)
			if _timer >= SIT_DURATION:
				_sub_state = "walk_roam"
				_timer = 0.0
		"walk_roam":
			current_state = "walk"
			var roam_target := _waypoints[0] if not _waypoints.is_empty() else _work_pos
			if _move_toward_target(roam_target, delta):
				_sub_state = "idle"
				_timer = 0.0
			else:
				rig.apply_villager_pose("walk", _phase, 1.0)
		"idle":
			current_state = "idle"
			rig.apply_villager_pose("idle", _phase, 1.0)
			if _timer >= IDLE_DURATION:
				_sub_state = "walk_to_work"
				_timer = 0.0
