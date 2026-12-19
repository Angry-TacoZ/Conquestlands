extends CharacterBody3D
class_name Animal

const GRAVITY: float = 14.5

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
var _flee_timer: float = 0.0
var _attack_cd: float = 0.0
var _state_timer: float = 1.5
var _move_dir: Vector3 = Vector3.ZERO
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _anim_phase: float = 0.0
var _rng := RandomNumberGenerator.new()

var _mesh_holder: Node3D
var _collider: CollisionShape3D
var _label: Label3D


func _ready() -> void:
	collision_layer = 16 # Layer 5: wildlife (hit by mask 31 raycasts)
	collision_mask = 13 # Layers 1 (ground/cliffs) + 3 (resource nodes) + 4 (structures)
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

	var model_path: String = str(d["model"])
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			_mesh_holder.add_child(inst)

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
		_state = "flee"
		_target_peer_id = attacker_peer
		_flee_timer = 5.0
	else:
		_state = "chase"
		if attacker_peer > 0:
			_target_peer_id = attacker_peer
	_refresh_visual_state()
	return {"killed": false, "hide_yield": 0, "hp": hp, "species": species, "name": display_name}


func set_synced_state(alive: bool, new_hp: int, pos: Vector3, yaw: float) -> void:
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
	is_alive = true
	hp = max_hp
	respawn_timer = 0.0
	global_position = home_pos
	_target_pos = home_pos
	velocity = Vector3.ZERO
	_state = "idle"
	_target_peer_id = 0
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


func _is_inside_spawn_camp(pos: Vector3, pad_radius: float = 9.5) -> bool:
	return Vector2(pos.x + 66.0, pos.z).length() < pad_radius or Vector2(pos.x - 66.0, pos.z).length() < pad_radius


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
	var is_auth: bool = (not multiplayer.has_multiplayer_peer()) or multiplayer.is_server()
	if not is_auth:
		if is_alive:
			var dist: float = global_position.distance_to(_target_pos)
			global_position = global_position.lerp(_target_pos, minf(1.0, delta * 10.0))
			rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 10.0))
			if _mesh_holder:
				if dist > 0.05:
					_anim_phase += delta * 11.0
					_mesh_holder.position.y = absf(sin(_anim_phase)) * hop_height
				else:
					_mesh_holder.position.y = lerpf(_mesh_holder.position.y, 0.0, minf(1.0, delta * 10.0))
		return

	if not is_alive:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			respawn_animal()
			if world_ref and multiplayer.has_multiplayer_peer():
				world_ref.sync_animal_state.rpc(animal_uid, true, hp, global_position, rotation.y)
		return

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
			_state = "flee"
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
				_state = "chase"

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

	velocity.x = desired_dir.x * speed
	velocity.z = desired_dir.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	# Keep wildlife inside arena borders and out of spawn camp safe pads
	var clamp_lim: float = GameConfig.ARENA_HALF_EXTENT - 4.5
	global_position.x = clampf(global_position.x, -clamp_lim, clamp_lim)
	global_position.z = clampf(global_position.z, -clamp_lim, clamp_lim)
	for camp_x in [-66.0, 66.0]:
		var off := Vector2(global_position.x - camp_x, global_position.z)
		if off.length() < 9.5:
			var push_dir := off.normalized() if off.length() > 0.01 else Vector2(1.0 if camp_x < 0.0 else -1.0, 0.0)
			global_position.x = camp_x + push_dir.x * 9.5
			global_position.z = push_dir.y * 9.5

	# Blender +Y maps to Godot -Z, so yaw = atan2(-dir.x, -dir.z) faces travel direction
	if desired_dir.length_squared() > 0.01:
		var target_yaw: float = atan2(-desired_dir.x, -desired_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 7.5))

	if _mesh_holder:
		var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
		if horiz_speed > 0.25:
			_anim_phase += delta * (8.5 + horiz_speed * 0.8)
			_mesh_holder.position.y = absf(sin(_anim_phase)) * hop_height
		else:
			_mesh_holder.position.y = lerpf(_mesh_holder.position.y, 0.0, minf(1.0, delta * 10.0))
