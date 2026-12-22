extends CharacterBody3D
class_name Animal

const GRAVITY: float = 14.5

# Ground travel per complete cycle, in metres.
const DEER_WALK := 1.31
const DEER_RUN := 3.64
const RABBIT_HOP := 0.80
const RABBIT_RUN := 1.54

const SPECIES_DATA := {
	"rabbit": {
		"name": "Rabbit",
		"model": "res://assets/models/animal_rabbit.glb",
		"max_hp": 20,
		"hide_yield": 2,
		"walk_speed": 2.2,
		"run_speed": 6.4,
		"behavior": "flee",
		"flee_radius": 9.0,
		"aggro_radius": 0.0,
		"leash_radius": 18.0,
		"attack_damage": 0,
		"attack_range": 0.0,
		"attack_cooldown": 1.5,
		"respawn_sec": 30.0,
		"col_radius": 0.45,
		"col_height": 0.70,
		"label_y": 0.95,
		"hop_height": 0.22,
	},
	"deer": {
		"name": "Deer",
		"model": "res://assets/models/animal_deer.glb",
		"max_hp": 48,
		"hide_yield": 4,
		"walk_speed": 2.5,
		"run_speed": 8.2,
		"behavior": "flee",
		"flee_radius": 11.0,
		"aggro_radius": 0.0,
		"leash_radius": 22.0,
		"attack_damage": 0,
		"attack_range": 0.0,
		"attack_cooldown": 1.5,
		"respawn_sec": 40.0,
		"col_radius": 0.68,
		"col_height": 1.45,
		"label_y": 1.95,
		"hop_height": 0.10,
	},
	"bear": {
		"name": "Bear",
		"model": "res://assets/models/animal_bear.glb",
		"max_hp": 110,
		"hide_yield": 7,
		"walk_speed": 2.3,
		"run_speed": 6.2,
		"behavior": "aggressive",
		"flee_radius": 0.0,
		"aggro_radius": 10.5,
		"leash_radius": 24.0,
		"attack_damage": 18,
		"attack_range": 2.3,
		"attack_cooldown": 1.35,
		"respawn_sec": 55.0,
		"col_radius": 0.92,
		"col_height": 1.50,
		"label_y": 2.05,
		"hop_height": 0.05,
	},
}

var animal_uid: String = ""
var species: String = "rabbit"
var display_name: String = "Rabbit"
var home_pos: Vector3 = Vector3.ZERO
var hp: int = 20
var max_hp: int = 20
var hide_yield: int = 2
var behavior: String = "flee"
var walk_speed: float = 2.2
var run_speed: float = 6.4
var flee_radius: float = 9.0
var aggro_radius: float = 0.0
var leash_radius: float = 18.0
var attack_damage: int = 0
var attack_range: float = 0.0
var attack_cooldown: float = 1.5
var respawn_sec: float = 30.0
var hop_height: float = 0.12
var is_alive: bool = true
var respawn_timer: float = 0.0
var world_ref: Node = null

var _state: String = "idle"
var _target_peer_id: int = 0
var _call_cd := 0.0
var _flee_timer: float = 0.0
var _attack_cd: float = 0.0
var _state_timer: float = 1.5
var _move_dir: Vector3 = Vector3.ZERO
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0

var _legs: Array[GaitLeg] = []
var _anim_phase: float = 0.0
enum Gait { IDLE, WALK, FLEE }
const BLEND_SECONDS := 0.16
var _gait := Gait.IDLE
var _remaining := 0.0
var _weight := 1.0
var _foot_step := INF
const GALLOP := [0.0, 0.085, 0.35, 0.435]
const WALK := [0.25, 0.75, 0.71, 0.21]
var _idle_phase: float = 0.0
var _remote_speed: float = 0.0
var _rng := RandomNumberGenerator.new()

var _mesh_holder: Node3D
var _rig_body: Node3D
var _body_rest_pos: Vector3 = Vector3.ZERO
var _rig_neck_head: Node3D
var _rig_tail: Node3D
var _rig_head: Node3D
var _rig_ear_l: Node3D
var _rig_ear_r: Node3D
var _collider: CollisionShape3D
var _label: Label3D


## Planar leg rig. The upper and distal links stay parallel so their combined
## length and the middle link form a solvable triangle. Godot forward is -Z.
class GaitLeg:
	var upper: Node3D
	var shin: Node3D
	var ankle: Node3D
	var foot: Node3D
	var outer_length: float
	var middle_length: float
	var rest_outer: float
	var rest_middle: float
	var rest_drop: float
	var bend: float
	# Forward reach, clearance above the resting sole and toe pitch.
	var target := Vector3.ZERO
	var start := Vector3.ZERO

	func _init(root: Node3D) -> void:
		upper = root
		shin = upper.get_node(str(root.name) + "_shin")
		ankle = shin.get_node(str(root.name) + "_ankle")
		foot = ankle.get_node(str(root.name) + "_foot")
		outer_length = shin.position.length() + foot.position.length()
		middle_length = ankle.position.length()
		rest_outer = atan2(-shin.position.z, -shin.position.y)
		rest_middle = atan2(-ankle.position.z, -ankle.position.y)
		rest_drop = -(shin.position.y + ankle.position.y + foot.position.y)
		bend = signf(rest_outer)

	func place(forward: float, drop: float, pitch: float, toe: float) -> void:
		var span := clampf(Vector2(forward, drop).length(), absf(outer_length - middle_length) + 0.0001, outer_length + middle_length - 0.0001)
		var direction := atan2(forward, drop)
		var difference := outer_length * outer_length - middle_length * middle_length
		var outer := direction + bend * acos(clampf((span * span + difference) / (2 * span * outer_length), -1, 1))
		var middle := direction - bend * acos(clampf((span * span - difference) / (2 * span * middle_length), -1, 1))
		var swing := outer - rest_outer
		upper.rotation.x = swing - pitch
		shin.rotation.x = middle - rest_middle - swing
		ankle.rotation.x = -shin.rotation.x
		foot.rotation.x = toe - swing

	func solve(body: Node3D, lift: float) -> void:
		var shift := body.basis * upper.position - upper.position
		place(target.x + shift.z, rest_drop + lift + shift.y - target.y, body.rotation.x, target.z)


func _ready() -> void:
	collision_layer = 16 # Layer 5: wildlife (hit by mask 31 raycasts)
	collision_mask = 13 # Layers 1 (ground/cliffs) + 3 (resource nodes) + 4 (structures)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45
	_rng.randomize()
	_build_visuals()


func setup(uid: String, sp: String, spawn_pos: Vector3, yaw: float, world: Node) -> void:
	animal_uid = uid
	species = sp if SPECIES_DATA.has(sp) else "rabbit"
	var d: Dictionary = SPECIES_DATA[species]
	display_name = str(d["name"])
	max_hp = int(d["max_hp"])
	hp = max_hp
	hide_yield = int(d["hide_yield"])
	behavior = str(d["behavior"])
	walk_speed = float(d["walk_speed"])
	run_speed = float(d["run_speed"])
	flee_radius = float(d["flee_radius"])
	aggro_radius = float(d["aggro_radius"])
	leash_radius = float(d["leash_radius"])
	attack_damage = int(d["attack_damage"])
	attack_range = float(d["attack_range"])
	attack_cooldown = float(d["attack_cooldown"])
	respawn_sec = float(d["respawn_sec"])
	hop_height = float(d["hop_height"])

	home_pos = spawn_pos
	global_position = spawn_pos
	_target_pos = spawn_pos
	rotation.y = yaw
	_target_yaw = yaw
	world_ref = world
	is_alive = true
	respawn_timer = 0.0
	_state = "idle"
	_target_peer_id = 0
	_call_cd = 0.0
	_flee_timer = 0.0
	_attack_cd = 0.0
	_state_timer = _rng.randf_range(0.8, 2.4)
	_move_dir = Vector3.ZERO
	_rng.seed = hash(uid) + 77
	if is_inside_tree():
		_build_visuals()


func _build_visuals() -> void:
	var d: Dictionary = SPECIES_DATA.get(species, SPECIES_DATA["rabbit"])
	if _mesh_holder:
		_mesh_holder.queue_free()
	_mesh_holder = Node3D.new()
	add_child(_mesh_holder)

	_legs.clear()
	_gait = Gait.IDLE
	_remaining = 0.0
	_weight = 1.0
	_rig_body = null
	_rig_neck_head = null
	_rig_tail = null
	_rig_head = null
	_rig_ear_l = null
	_rig_ear_r = null

	var model_path: String = str(d["model"])
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			_mesh_holder.add_child(inst)
			var joints: Array[String] = []
			if species == "rabbit":
				joints = ["rabbit_front_l", "rabbit_front_r", "rabbit_hind_l", "rabbit_hind_r"]
				_rig_body = inst.find_child("rabbit_body", true, false) as Node3D
				_rig_head = inst.find_child("rabbit_head", true, false) as Node3D
				_rig_ear_l = inst.find_child("rabbit_ear_l", true, false) as Node3D
				_rig_ear_r = inst.find_child("rabbit_ear_r", true, false) as Node3D
				_rig_tail = inst.find_child("rabbit_tail", true, false) as Node3D
			elif species == "deer":
				joints = ["deer_leg_fl", "deer_leg_fr", "deer_leg_bl", "deer_leg_br"]
				_rig_body = inst.find_child("deer_body", true, false) as Node3D
				_rig_neck_head = inst.find_child("deer_neck_head", true, false) as Node3D
				_rig_tail = inst.find_child("deer_tail", true, false) as Node3D
			if _rig_body:
				for joint in joints:
					_legs.append(GaitLeg.new(_rig_body.get_node(joint)))
				_body_rest_pos = _rig_body.position

	if not _collider:
		_collider = CollisionShape3D.new()
		add_child(_collider)
	var shape := CapsuleShape3D.new()
	shape.radius = float(d["col_radius"])
	shape.height = maxf(float(d["col_height"]), shape.radius * 2.0)
	_collider.shape = shape
	_collider.position = Vector3(0.0, shape.height * 0.5, 0.0)

	if not _label:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 34
		_label.outline_size = 6
		_label.visibility_range_end = 24.0
		_label.visibility_range_end_margin = 4.0
		add_child(_label)
	_label.position = Vector3(0.0, float(d["label_y"]), 0.0)
	_label.modulate = Color(1.0, 0.55, 0.45) if species == "bear" else Color(0.95, 0.94, 0.86)
	_refresh_visual_state()


func _enter_alert(next_state: String) -> void:
	if _state == next_state:
		return
	_state = next_state
	if _call_cd > 0.0 or not world_ref or world_ref.preview_mode:
		return
	if species == "bear" or species == "deer":
		var cue := "bear_warning" if species == "bear" else "deer_call"
		world_ref._emit_world_sfx(cue, global_position + Vector3.UP, -3.0)
		_call_cd = 5.0


func apply_damage(damage: int, attacker_peer: int) -> Dictionary:
	if not is_alive:
		return {"killed": false, "hide_yield": 0, "hp": 0, "species": species, "name": display_name}
	hp = maxi(0, hp - damage)
	if hp == 0:
		is_alive = false
		respawn_timer = respawn_sec
		_state = "idle"
		_target_peer_id = 0
		_move_dir = Vector3.ZERO
		_refresh_visual_state()
		return {"killed": true, "hide_yield": hide_yield, "hp": 0, "species": species, "name": display_name}

	if behavior == "flee":
		_enter_alert("flee")
		_target_peer_id = attacker_peer
		_flee_timer = 5.0
	else:
		_enter_alert("chase")
		if attacker_peer > 0:
			_target_peer_id = attacker_peer
	_refresh_visual_state()
	return {"killed": false, "hide_yield": 0, "hp": hp, "species": species, "name": display_name}


func _reset_respawn_pose() -> void:
	# A stationary client has no new travel from which to infer the spawn grade.
	if not _rig_body:
		return
	_mesh_holder.transform = Transform3D.IDENTITY
	_remote_speed = 0.0
	_anim_phase = 0.0
	_idle_phase = 0.0
	_gait = Gait.IDLE
	_remaining = 0.0
	_weight = 1.0
	for leg in _legs:
		leg.start = Vector3.ZERO
	_apply_idle(0.0)


func set_synced_state(alive: bool, new_hp: int, pos: Vector3, yaw: float) -> void:
	if alive and not is_alive:
		_reset_respawn_pose()
	is_alive = alive
	hp = new_hp
	_target_pos = pos
	_target_yaw = yaw
	global_position = pos
	rotation.y = yaw
	_refresh_visual_state()


func set_synced_transform(pos: Vector3, yaw: float) -> void:
	_target_pos = pos
	_target_yaw = yaw


func respawn_animal() -> void:
	if not is_alive:
		_reset_respawn_pose()
	is_alive = true
	hp = max_hp
	respawn_timer = 0.0
	global_position = home_pos
	_target_pos = home_pos
	velocity = Vector3.ZERO
	_state = "idle"
	_target_peer_id = 0
	_call_cd = 0.0
	_flee_timer = 0.0
	_attack_cd = 0.0
	_move_dir = Vector3.ZERO
	_refresh_visual_state()


func _refresh_visual_state() -> void:
	if _mesh_holder:
		_mesh_holder.visible = is_alive
	if _collider:
		_collider.disabled = not is_alive
	if _label:
		_label.visible = is_alive
		if hp < max_hp:
			_label.text = "%s (%d/%d)" % [display_name, hp, max_hp]
		else:
			_label.text = display_name


func _is_inside_spawn_camp(pos: Vector3, pad_radius: float = 16.0) -> bool:
	var near_pad: bool = Vector2(pos.x + GameConfig.CAMP_X, pos.z - GameConfig.CAMP_Z).length() < pad_radius or Vector2(pos.x - GameConfig.CAMP_X, pos.z - GameConfig.CAMP_Z).length() < pad_radius
	return near_pad or World.is_inside_camp_village(pos.x, pos.z, 2.0)


func _find_nearest_player(max_dist: float, ignore_spawn_camp: bool) -> Node:
	if world_ref == null:
		return null
	var best: Node = null
	var best_d: float = max_dist
	for pid in world_ref.players:
		var p: Node = world_ref.players[pid]
		if p == null or p.is_dead:
			continue
		if ignore_spawn_camp and _is_inside_spawn_camp(p.global_position):
			continue
		var d: float = Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
		if d <= best_d:
			best_d = d
			best = p
	return best


func _physics_process(delta: float) -> void:
	var in_preview: bool = world_ref != null and bool(world_ref.get("preview_mode"))
	var is_auth: bool = in_preview or (not multiplayer.has_multiplayer_peer()) or multiplayer.is_server()
	if not is_auth:
		if is_alive:
			var previous := global_position
			global_position = global_position.lerp(_target_pos, minf(1.0, delta * 10.0))
			var travel := global_position - previous
			var inst_speed := Vector2(travel.x, travel.z).length() / maxf(delta, 0.001)
			_remote_speed = lerpf(_remote_speed, inst_speed, minf(1.0, delta * 8.0))
			rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 10.0))
			# Clients have no floor collision. Estimate only the grade along
			# displayed travel and retain the last slope when coming to rest.
			if _rig_body and inst_speed > 0.2:
				var direction := Vector3(travel.x, 0.0, travel.z)
				var grade := clampf(travel.y / direction.length(), -0.5, 0.5)
				_align_to_floor(delta, (Vector3.UP - direction.normalized() * grade).normalized())
			# Smooth the gait choice, but advance each stride by the displayed distance.
			update_procedural_animation(delta, inst_speed, _remote_speed > walk_speed * 1.45)
		return

	if not is_alive:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			respawn_animal()
			if world_ref and multiplayer.has_multiplayer_peer() and not in_preview:
				world_ref.sync_animal_state.rpc(animal_uid, true, hp, global_position, rotation.y)
		return

	_call_cd = maxf(0.0, _call_cd - delta)
	if _attack_cd > 0.0:
		_attack_cd -= delta

	var speed: float = 0.0
	var desired_dir: Vector3 = Vector3.ZERO
	var home_dist: float = Vector2(global_position.x - home_pos.x, global_position.z - home_pos.z).length()

	if behavior == "flee":
		var threat: Node = null
		if _target_peer_id > 0 and world_ref and world_ref.players.has(_target_peer_id):
			var tp: Node = world_ref.players[_target_peer_id]
			if tp != null and not tp.is_dead:
				threat = tp
		var near_p: Node = _find_nearest_player(flee_radius, false)
		if near_p != null:
			threat = near_p
			_target_peer_id = int(near_p.peer_id)
			_enter_alert("flee")
			_flee_timer = 4.0

		if _state == "flee":
			_flee_timer -= delta
			if _flee_timer <= 0.0 and near_p == null:
				_state = "return" if home_dist > leash_radius * 0.7 else "idle"
				_target_peer_id = 0
			elif threat != null:
				var away := Vector3(global_position.x - threat.global_position.x, 0.0, global_position.z - threat.global_position.z)
				if away.length_squared() > 0.01:
					desired_dir = away.normalized()
					# Steer smoothly away from arena boundary walls
					var limit: float = GameConfig.ARENA_HALF_EXTENT - 7.5
					if absf(global_position.x) > limit:
						desired_dir.x -= signf(global_position.x) * 1.4
					if absf(global_position.z) > limit:
						desired_dir.z -= signf(global_position.z) * 1.4
					desired_dir = desired_dir.normalized()
					speed = run_speed
		elif _state == "return":
			var to_home := Vector3(home_pos.x - global_position.x, 0.0, home_pos.z - global_position.z)
			if to_home.length() <= 3.0:
				_state = "idle"
				_state_timer = _rng.randf_range(1.5, 3.0)
			else:
				desired_dir = to_home.normalized()
				speed = walk_speed
		else:
			_state_timer -= delta
			if _state_timer <= 0.0:
				if _state == "idle":
					_state = "wander"
					_state_timer = _rng.randf_range(2.0, 4.5)
					if home_dist > leash_radius * 0.65:
						_move_dir = Vector3(home_pos.x - global_position.x, 0.0, home_pos.z - global_position.z).normalized()
					else:
						var ang: float = _rng.randf_range(0.0, TAU)
						_move_dir = Vector3(cos(ang), 0.0, sin(ang))
				else:
					_state = "idle"
					_state_timer = _rng.randf_range(1.5, 3.5)
			if _state == "wander":
				desired_dir = _move_dir
				speed = walk_speed
	else:
		# Aggressive bear AI
		var target_p: Node = null
		if _target_peer_id > 0 and world_ref and world_ref.players.has(_target_peer_id):
			var tp: Node = world_ref.players[_target_peer_id]
			if tp != null and not tp.is_dead and not _is_inside_spawn_camp(tp.global_position):
				target_p = tp
			else:
				_target_peer_id = 0

		if target_p == null:
			var near_p: Node = _find_nearest_player(aggro_radius, true)
			if near_p != null:
				target_p = near_p
				_target_peer_id = int(near_p.peer_id)
				_enter_alert("chase")

		if _state == "chase":
			if target_p == null or home_dist > leash_radius:
				_target_peer_id = 0
				_state = "return"
			else:
				var to_t := Vector3(target_p.global_position.x - global_position.x, 0.0, target_p.global_position.z - global_position.z)
				var t_dist: float = to_t.length()
				if t_dist <= attack_range:
					desired_dir = to_t.normalized() if t_dist > 0.05 else Vector3.ZERO
					speed = 0.0
					if _attack_cd <= 0.0 and world_ref:
						_attack_cd = attack_cooldown
						world_ref.apply_damage_to_player(_target_peer_id, attack_damage, 0)
				else:
					desired_dir = to_t.normalized()
					speed = run_speed
		elif _state == "return":
			var to_home := Vector3(home_pos.x - global_position.x, 0.0, home_pos.z - global_position.z)
			if to_home.length() <= 3.0:
				_state = "idle"
				_state_timer = _rng.randf_range(1.5, 3.0)
			else:
				desired_dir = to_home.normalized()
				speed = walk_speed
		else:
			_state_timer -= delta
			if _state_timer <= 0.0:
				if _state == "idle":
					_state = "wander"
					_state_timer = _rng.randf_range(2.2, 4.5)
					if home_dist > leash_radius * 0.6:
						_move_dir = Vector3(home_pos.x - global_position.x, 0.0, home_pos.z - global_position.z).normalized()
					else:
						var ang: float = _rng.randf_range(0.0, TAU)
						_move_dir = Vector3(cos(ang), 0.0, sin(ang))
				else:
					_state = "idle"
					_state_timer = _rng.randf_range(1.6, 3.4)
			if _state == "wander":
				desired_dir = _move_dir
				speed = walk_speed

	# Gently steer animals away from deep river water
	if desired_dir.length_squared() > 0.01 and world_ref != null and world_ref.has_method("get_terrain_height"):
		var probe_x: float = global_position.x + desired_dir.x * 3.5
		var probe_z: float = global_position.z + desired_dir.z * 3.5
		if float(world_ref.get_terrain_height(probe_x, probe_z)) < TerrainMath.get_water_level(probe_x, probe_z) + 0.2:
			var turn_dir := Vector3(-desired_dir.z, 0.0, desired_dir.x)
			if float(world_ref.get_terrain_height(global_position.x + turn_dir.x * 4.0, global_position.z + turn_dir.z * 4.0)) > float(world_ref.get_terrain_height(global_position.x - turn_dir.x * 4.0, global_position.z - turn_dir.z * 4.0)):
				desired_dir = turn_dir.normalized()
			else:
				desired_dir = (-turn_dir).normalized()

	velocity.x = desired_dir.x * speed
	velocity.z = desired_dir.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	# Keep wildlife inside arena borders and out of spawn camp safe pads
	var clamp_lim: float = GameConfig.ARENA_HALF_EXTENT - 6.0
	global_position.x = clampf(global_position.x, -clamp_lim, clamp_lim)
	global_position.z = clampf(global_position.z, -clamp_lim, clamp_lim)
	for camp_x in [-GameConfig.CAMP_X, GameConfig.CAMP_X]:
		var off := Vector2(global_position.x - camp_x, global_position.z - GameConfig.CAMP_Z)
		if off.length() < 16.0:
			var push_dir := off.normalized() if off.length() > 0.01 else Vector2(1.0 if camp_x < 0.0 else -1.0, 0.0)
			global_position.x = camp_x + push_dir.x * 16.0
			global_position.z = push_dir.y * 16.0

	# Blender +Y maps to Godot -Z, so yaw = atan2(-dir.x, -dir.z) faces travel direction
	if desired_dir.length_squared() > 0.01:
		var target_yaw: float = atan2(-desired_dir.x, -desired_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 7.5))

	if _rig_body and is_on_floor():
		_align_to_floor(delta, get_floor_normal())
	var travel := get_position_delta()
	var horiz_speed := Vector2(travel.x, travel.z).length() / maxf(delta, 0.001)
	var is_running: bool = (_state == "flee" or _state == "chase")
	update_procedural_animation(delta, horiz_speed, is_running)


func update_procedural_animation(delta: float, horiz_speed: float, is_running: bool) -> void:
	if _rig_body:
		var next := Gait.IDLE if horiz_speed <= 0.2 else (Gait.FLEE if is_running else Gait.WALK)
		if next != _gait:
			if next != Gait.IDLE:
				_match_stance(is_running)
			_gait = next
			_remaining = BLEND_SECONDS
			for leg in _legs:
				leg.start = leg.target
		# Retarget the last evaluated pose, including when interrupted mid-blend.
		_weight = 1.0 if _remaining <= delta else delta / maxf(delta, _remaining * 0.55)
		# Cap pose catch-up on bursty client snapshots, never actual travel.
		# Both rigs peak around 8.2 m/s relative to the body during flight or stance.
		_foot_step = 9.0 * delta
		_remaining = maxf(0.0, _remaining - delta)
		if next == Gait.IDLE:
			_apply_idle(delta)
		elif species == "rabbit":
			var stride := RABBIT_RUN if is_running else RABBIT_HOP
			_anim_phase = fposmod(_anim_phase + delta * horiz_speed / stride, 1.0)
			_apply_rabbit_hop_pose(_anim_phase, is_running)
		else:
			var stride := DEER_RUN if is_running else DEER_WALK
			_anim_phase = fposmod(_anim_phase + TAU * delta * horiz_speed / stride, TAU)
			_apply_deer_gait_pose(_anim_phase, is_running)
		return

	if _mesh_holder:
		if horiz_speed > 0.25:
			_anim_phase += delta * (8.5 + horiz_speed * 0.8)
			_mesh_holder.position.y = absf(sin(_anim_phase)) * hop_height
		else:
			_mesh_holder.position.y = lerpf(_mesh_holder.position.y, 0.0, minf(1.0, delta * 10.0))


func _match_stance(running: bool) -> void:
	# Start the new cycle at the same distance through a supporting foot's
	# contact. Prefer the foot with the most stance left. In flight keep phase.
	var deer := species == "deer"
	var stride := (DEER_RUN if running else DEER_WALK) if deer else (RABBIT_RUN if running else RABBIT_HOP)
	var best := -INF
	for i in 4:
		var foot := _legs[i].target
		if foot.y > 0.001 or foot.x <= best:
			continue
		best = foot.x
		if deer:
			var offset: float = GALLOP[i] if running else WALK[i]
			_anim_phase = TAU * (offset + (0.33 - foot.x) / stride)
		else:
			var offset := 0.0 if i >= 2 else 1.0 - 0.16 / stride
			_anim_phase = offset + (0.08 - foot.x) / stride


func _move_foot(leg: GaitLeg, goal: Vector3) -> void:
	var diff := goal - leg.target
	var distance := Vector2(diff.x, diff.y).length()
	var weight := _weight
	if goal.y < 0.001 and leg.target.y < 0.001 and distance <= _foot_step:
		weight = 1.0
	if distance > _foot_step:
		weight = minf(weight, _foot_step / distance)
	leg.target = leg.target.lerp(goal, weight)
	leg.solve(_rig_body, _rig_body.position.y - _body_rest_pos.y)


func _align_to_floor(delta: float, floor_normal: Vector3) -> void:
	# Use the existing capsule contact. The visual pivot sits below its lower sphere.
	var normal := global_basis.inverse() * floor_normal
	var tilt := Quaternion(Vector3.UP, normal)
	var k := minf(1.0, 22.0 * delta)
	_mesh_holder.quaternion = _mesh_holder.quaternion.slerp(tilt, k)
	var radius := (_collider.shape as CapsuleShape3D).radius
	_mesh_holder.position.y = lerpf(_mesh_holder.position.y, radius * (1.0 - 1.0 / normal.y), k)


func _body_pose(lift: float, pitch: float) -> void:
	_rig_body.position.y = lerpf(_rig_body.position.y, _body_rest_pos.y + lift, _weight)
	_rig_body.rotation.x = lerpf(_rig_body.rotation.x, pitch, _weight)


func _apply_idle(delta: float) -> void:
	_idle_phase += delta
	var rabbit := species == "rabbit"
	if rabbit:
		_anim_phase = 0.0
		_rig_head.rotation.x = lerpf(_rig_head.rotation.x, sin(_idle_phase * 1.4) * 0.05, _weight)
		_rig_ear_l.rotation.x = lerpf(_rig_ear_l.rotation.x, sin(_idle_phase * 1.9) * 0.08, _weight)
		_rig_ear_r.rotation.x = lerpf(_rig_ear_r.rotation.x, sin(_idle_phase * 1.9 + 0.7) * 0.08, _weight)
	else:
		_rig_neck_head.rotation.x = lerpf(_rig_neck_head.rotation.x, sin(_idle_phase * 1.4) * 0.07, _weight)
		_rig_neck_head.rotation.y = lerpf(_rig_neck_head.rotation.y, sin(_idle_phase * 0.65) * 0.18, _weight)
	_rig_tail.rotation.x = lerpf(_rig_tail.rotation.x, 0.0 if rabbit else sin(_idle_phase * 2.2) * 0.08, _weight)
	_body_pose(sin(_idle_phase * 2.5) * 0.006 if rabbit else sin(_idle_phase * 1.8) * 0.012, 0.0)
	# Recover in diagonal pairs. Lift returning feet rather than dragging them
	# along the ground. Breathing changes hip height, never the settled sole.
	var progress := 1.0 - _remaining / BLEND_SECONDS
	for i in 4:
		var leg := _legs[i]
		var delay := 0.25 if i in [1, 2] and leg.start.y < 0.001 else 0.0
		var t := smoothstep(delay, delay + 0.75, progress)
		leg.target = leg.start * (1.0 - t)
		leg.target.y += sin(PI * t) * absf(leg.start.x) * 0.14
		leg.solve(_rig_body, _rig_body.position.y - _body_rest_pos.y)


func set_animation_pose(phase: float, is_running: bool) -> void:
	# Explicit pose sampling is in model space, independent of the last terrain contact.
	if _mesh_holder:
		_mesh_holder.transform = Transform3D.IDENTITY
	_anim_phase = phase
	_foot_step = INF
	_gait = Gait.FLEE if is_running else Gait.WALK
	_remaining = 0.0
	_weight = 1.0
	if species == "rabbit" and _rig_body:
		_apply_rabbit_hop_pose(fmod(maxf(phase, 0.0), 1.0), is_running)
	elif species == "deer" and _rig_body:
		_apply_deer_gait_pose(phase, is_running)


func _apply_rabbit_hop_pose(t: float, is_running: bool) -> void:
	# Hind push, suspended extension, forepaw catch, then the hind feet gather.
	var stride := RABBIT_RUN if is_running else RABBIT_HOP
	# One pair supports the body on each side of the cycle boundary.
	var contact := 0.16 / stride
	var flight := clampf((t - contact) / (1.0 - 2.0 * contact), 0.0, 1.0)
	var arc := 4.0 * flight * (1.0 - flight)
	var crouch := maxf(0.0, 1.0 - minf(t, 1.0 - t) / contact)
	var lift := arc * (0.305 if is_running else 0.142) - crouch * 0.011
	var pitch := sin(TAU * flight) * (0.23 if is_running else 0.15)
	_body_pose(lift, pitch)
	_rig_head.rotation.x = lerpf(_rig_head.rotation.x, -_rig_body.rotation.x * 0.45, _weight)
	_rig_ear_l.rotation.x = lerpf(_rig_ear_l.rotation.x, 0.52 * arc - crouch * 0.09, _weight)
	_rig_ear_r.rotation.x = lerpf(_rig_ear_r.rotation.x, _rig_ear_l.rotation.x * 0.92, _weight)
	_rig_tail.rotation.x = lerpf(_rig_tail.rotation.x, 0.26 * arc, _weight)
	var extension := sin(TAU * flight)
	var stretch := arc * (1.0 if is_running else 0.48)
	for i in 4:
		var hind := i >= 2
		var start := 0.0 if hind else 1.0 - contact
		var u := fposmod(t - start, 1.0)
		var swing := clampf((u - contact) / (1.0 - contact), 0, 1)
		var recovery := sin(PI * swing)
		var leg := _legs[i]
		var reach := 0.08 - stride * minf(u, contact)
		if u > contact:
			reach = -0.08 * cos(PI * swing)
		# Keep the toes trailing after push-off before drawing the feet under the belly.
		if hind:
			reach -= 0.105 * arc
		else:
			reach += 0.061 * arc
		var drop := leg.rest_drop + minf(lift, 0.0) - recovery * 0.035
		drop += stretch * (0.065 + 0.048 * extension if hind else -0.028 * extension)
		# Convert hip-relative hop keys into the same ground frame as idle.
		var shift := Basis(Vector3.RIGHT, pitch) * leg.upper.position - leg.upper.position
		var clearance := leg.rest_drop + lift + shift.y - drop
		var goal := Vector3(reach - shift.z, clearance, -stretch * (0.93 if hind else 0.46))
		_move_foot(leg, goal)


func _apply_deer_gait_pose(phase: float, is_running: bool) -> void:
	var t := fposmod(phase / TAU, 1.0)
	var stride := DEER_RUN if is_running else DEER_WALK
	var contact := 0.66 / stride
	var bound := sin(PI * clampf((t - 0.65) / 0.35, 0.0, 1.0))
	var lift := 0.148 * bound - 0.034 if is_running else -0.016 * pow(sin(phase), 2)
	var pitch := -0.08 * sin(phase) if is_running else 0.018 * sin(phase * 2)
	_body_pose(lift, pitch)
	_rig_neck_head.rotation.x = lerpf(_rig_neck_head.rotation.x, -0.14 - pitch if is_running else sin(phase * 2 - 0.6) * 0.085, _weight)
	_rig_neck_head.rotation.y = lerpf(_rig_neck_head.rotation.y, 0.0, _weight)
	_rig_tail.rotation.x = lerpf(_rig_tail.rotation.x, (0.38 if is_running else 0.0) + sin(phase * 2) * 0.16, _weight)
	# Left/right fore, left/right hind. Stagger strikes as the trot opens into a gallop.
	for i in 4:
		var leg := _legs[i]
		var u := fposmod(t - (GALLOP[i] if is_running else WALK[i]), 1.0)
		var swing := clampf((u - contact) / (1.0 - contact), 0, 1)
		var recovery := sin(PI * swing)
		var reach := 0.33 - stride * minf(u, contact)
		if u > contact:
			reach = -0.33 * cos(PI * swing) - 0.065 * sin(TAU * swing)
		var clearance := recovery * (0.197 if is_running else 0.102)
		var goal := Vector3(reach, clearance, -recovery * (0.91 if is_running else 0.55))
		_move_foot(leg, goal)
