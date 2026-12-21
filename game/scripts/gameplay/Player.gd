extends CharacterBody3D
class_name Player

const MOVE_SPEED: float = 7.6
const SPRINT_SPEED: float = 12.8
const JUMP_VELOCITY: float = 5.2
const GRAVITY: float = 14.5
const MOUSE_SENSITIVITY: float = 0.0022

var peer_id: int = 1
var player_name: String = "Survivor"
var team: int = GameConfig.TEAM_RED

var hp: int = 100
var max_hp: int = 100
var stamina: float = 100.0
var is_dead: bool = false
var respawn_timer: float = 0.0

var inventory: Dictionary = {}
var bag_items: Array[String] = []
var equipment: Dictionary = {}
var tech_points: int = GameConfig.STARTING_TECH_POINTS
var level: int = 1
var xp: int = 0
var total_xp: int = 0
var unlocked_techs: Array[String] = []
var equipped_armor: String = "none"
var axe_tier_id: String = ""
var pick_tier_id: String = ""
var spear_tier_id: String = ""
var has_bow: bool = false

var active_slot: int = 0 # 0:Axe, 1:Pickaxe, 2:Spear, 3:Bow, 4:Wall, 5:Smelter
var wall_variant: String = "wood_palisade"
var build_yaw: float = 0.0

var _pitch: float = 0.0
var _attack_cooldown: float = 0.0
var _swing_anim: float = 0.0
var _bob_phase: float = 0.0
var _step_accum: float = 0.0
var _net_send_accum: float = 0.0
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0

var _head: Node3D
var _camera: Camera3D
var _vm_pivot: Node3D
var _vm_stone_axe: Node3D
var _vm_bronze_axe: Node3D
var _vm_stone_pick: Node3D
var _vm_bronze_pick: Node3D
var _vm_spear: Node3D
var _vm_bronze_spear: Node3D
var _vm_bow: Node3D
var _offhand_pivot: Node3D
var _vm_wood_shield: Node3D
var _vm_bronze_buckler: Node3D
var _tp_root: Node3D
var _nameplate: Label3D
var _ghost_root: Node3D
var _ghost_mesh: Node3D
var _ghost_mat: StandardMaterial3D
var _ghost_type: String = ""

var world_ref: Node = null


func _ready() -> void:
	collision_layer = 2 # Layer 2
	collision_mask = 31 # Layers 1..5
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.45
	if inventory.is_empty():
		inventory = GameConfig.create_empty_inventory()
	if equipment.is_empty():
		equipment = TechTree.create_empty_equipment()
	if unlocked_techs.is_empty():
		unlocked_techs = TechTree.get_starter_techs()
	_build_rig()
	_update_local_or_remote_setup()


func configure(p_id: int, p_name: String, p_team: int, spawn_pos: Vector3, world: Node) -> void:
	peer_id = p_id
	player_name = p_name
	team = p_team
	world_ref = world
	global_position = spawn_pos
	_target_pos = spawn_pos
	inventory = GameConfig.create_empty_inventory()
	bag_items = []
	equipment = TechTree.create_empty_equipment()
	tech_points = GameConfig.STARTING_TECH_POINTS
	level = 1
	xp = 0
	total_xp = 0
	unlocked_techs = TechTree.get_starter_techs()
	equipped_armor = "none"
	axe_tier_id = ""
	pick_tier_id = ""
	spear_tier_id = ""
	has_bow = false
	hp = max_hp
	stamina = 100.0
	is_dead = false
	if is_inside_tree():
		_update_local_or_remote_setup()


func is_local_player() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return peer_id == 1
	return peer_id == multiplayer.get_unique_id()


func _build_rig() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0, 0.89, 0)
	add_child(col)

	_head = Node3D.new()
	_head.position = Vector3(0, 1.58, 0)
	add_child(_head)

	_camera = Camera3D.new()
	_camera.fov = 75.0
	_camera.near = 0.06
	_camera.far = 1400.0
	# See Layer 1 (world/props) and Layer 3 (first-person viewmodels), hide Layer 2 (own 3rd-person body)
	_camera.cull_mask = 5
	_head.add_child(_camera)

	_vm_pivot = Node3D.new()
	_vm_pivot.position = Vector3(0.32, -0.28, -0.48)
	_camera.add_child(_vm_pivot)

	_vm_stone_axe = _load_viewmodel("res://assets/models/fp_stone_axe.glb", Vector3(0.02, -0.18, -0.05), Vector3(0.0, 0.14, 0.0))
	_vm_bronze_axe = _load_viewmodel("res://assets/models/fp_bronze_axe.glb", Vector3(0.02, -0.18, -0.05), Vector3(0.0, 0.14, 0.0))
	_vm_stone_pick = _load_viewmodel("res://assets/models/fp_stone_pickaxe.glb", Vector3(0.02, -0.18, -0.05), Vector3(0.0, 0.14, 0.0))
	_vm_bronze_pick = _load_viewmodel("res://assets/models/fp_bronze_pickaxe.glb", Vector3(0.02, -0.18, -0.05), Vector3(0.0, 0.14, 0.0))
	_vm_spear = _load_viewmodel("res://assets/models/fp_spear.glb", Vector3(0.04, -0.08, 0.22), Vector3(0.05, 0.06, 0.0))
	_vm_bronze_spear = _load_viewmodel("res://assets/models/fp_bronze_spear.glb", Vector3(0.04, -0.08, 0.22), Vector3(0.05, 0.06, 0.0))
	_vm_bow = _load_viewmodel("res://assets/models/fp_bow.glb", Vector3(-0.08, -0.04, -0.08), Vector3(0.0, 0.08, 0.0))

	_offhand_pivot = Node3D.new()
	_offhand_pivot.position = Vector3(-0.36, -0.26, -0.46)
	_camera.add_child(_offhand_pivot)
	_vm_wood_shield = _load_viewmodel_into(_offhand_pivot, "res://assets/models/fp_wood_shield.glb", Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 0.35, 0.0))
	_vm_bronze_buckler = _load_viewmodel_into(_offhand_pivot, "res://assets/models/fp_bronze_buckler.glb", Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 0.35, 0.0))

	# Third-person body (Layer 2)
	_tp_root = Node3D.new()
	add_child(_tp_root)
	var tp_path := "res://assets/models/player_character.glb"
	if ResourceLoader.exists(tp_path):
		var packed := load(tp_path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			_tp_root.add_child(inst)
	var team_badge := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.075, 0.28)
	team_badge.mesh = box
	team_badge.position = Vector3(0, 1.60, -0.012)
	var badge_mat := StandardMaterial3D.new()
	badge_mat.albedo_color = GameConfig.get_team_color(team)
	badge_mat.emission_enabled = true
	badge_mat.emission = badge_mat.albedo_color
	badge_mat.emission_energy_multiplier = 0.85
	team_badge.material_override = badge_mat
	_tp_root.add_child(team_badge)

	var cape_sash := MeshInstance3D.new()
	var sash_box := BoxMesh.new()
	sash_box.size = Vector3(0.30, 0.28, 0.04)
	cape_sash.mesh = sash_box
	cape_sash.position = Vector3(0, 1.04, 0.27)
	cape_sash.material_override = badge_mat
	_tp_root.add_child(cape_sash)

	_nameplate = Label3D.new()
	_nameplate.position = Vector3(0, 2.05, 0)
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.font_size = 36
	_nameplate.outline_size = 6
	_tp_root.add_child(_nameplate)

	_set_layer_recursive(_tp_root, 2)

	# Build ghost preview in world space
	_ghost_root = Node3D.new()
	_ghost_root.visible = false
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(0.2, 0.9, 0.35, 0.45)
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_child(_ghost_root)
	_ghost_root.top_level = true


func _load_viewmodel(path: String, offset: Vector3, rot: Vector3) -> Node3D:
	return _load_viewmodel_into(_vm_pivot, path, offset, rot)


func _load_viewmodel_into(parent_node: Node3D, path: String, offset: Vector3, rot: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = offset
	holder.rotation = rot
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			holder.add_child(inst)
	_set_layer_recursive(holder, 4) # Layer 3
	parent_node.add_child(holder)
	return holder


func _set_layer_recursive(node: Node, mask: int) -> void:
	if node is VisualInstance3D:
		node.layers = mask
	for child in node.get_children():
		_set_layer_recursive(child, mask)


func _update_local_or_remote_setup() -> void:
	var local := is_local_player()
	if _camera:
		_camera.current = local and not NetworkManager.autotest_mp
	if _vm_pivot:
		_vm_pivot.visible = local
	if _offhand_pivot:
		_offhand_pivot.visible = local
	if _nameplate:
		_nameplate.text = player_name
		_nameplate.modulate = GameConfig.get_team_color(team).lightened(0.2)
	_refresh_viewmodel_visibility()


func _refresh_viewmodel_visibility() -> void:
	if not _vm_pivot:
		return
	_vm_stone_axe.visible = (active_slot == 0) and (axe_tier_id == "stone_axe") and not is_dead
	_vm_bronze_axe.visible = (active_slot == 0) and (axe_tier_id == "bronze_axe") and not is_dead
	_vm_stone_pick.visible = (active_slot == 1) and (pick_tier_id == "stone_pickaxe") and not is_dead
	_vm_bronze_pick.visible = (active_slot == 1) and (pick_tier_id == "bronze_pickaxe") and not is_dead
	_vm_spear.visible = (active_slot == 2) and (spear_tier_id == "spear") and not is_dead
	_vm_bronze_spear.visible = (active_slot == 2) and (spear_tier_id == "bronze_spear") and not is_dead
	_vm_bow.visible = (active_slot == 3) and has_bow and not is_dead
	var off_hand: String = str(equipment.get("off_hand", ""))
	if _vm_wood_shield:
		_vm_wood_shield.visible = (off_hand == "wood_shield") and (active_slot != 3) and not is_dead
	if _vm_bronze_buckler:
		_vm_bronze_buckler.visible = (off_hand == "bronze_buckler") and (active_slot != 3) and not is_dead


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player() or is_dead or NetworkManager.autotest_mp:
		return
	if world_ref and world_ref.is_ui_blocking_input():
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENSITIVITY, -1.38, 1.38)
		_head.rotation.x = _pitch
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("slot_1"):
			_select_slot(0)
		elif event.is_action_pressed("slot_2"):
			_select_slot(1)
		elif event.is_action_pressed("slot_3"):
			_select_slot(2)
		elif event.is_action_pressed("slot_4"):
			_select_slot(3)
		elif event.is_action_pressed("slot_5"):
			if active_slot == 4 and unlocked_techs.has("reinforced_wall"):
				wall_variant = "reinforced_wall" if wall_variant == "wood_palisade" else "wood_palisade"
			_select_slot(4)
		elif event.is_action_pressed("slot_6"):
			_select_slot(5)
		elif event.is_action_pressed("toggle_build"):
			if active_slot == 4 and unlocked_techs.has("reinforced_wall"):
				wall_variant = "reinforced_wall" if wall_variant == "wood_palisade" else "wood_palisade"
			else:
				_select_slot(4)
		elif event.is_action_pressed("rotate_build"):
			build_yaw = wrapf(build_yaw + PI * 0.25, 0.0, TAU)
		elif event.is_action_pressed("interact"):
			request_interact.rpc_id(1)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
			return
		_perform_primary_action()


func _select_slot(slot: int) -> void:
	active_slot = clampi(slot, 0, 5)
	var target_weapon: String = ""
	if active_slot == 0:
		target_weapon = axe_tier_id
	elif active_slot == 1:
		target_weapon = pick_tier_id
	elif active_slot == 2:
		target_weapon = spear_tier_id
	elif active_slot == 3 and has_bow:
		target_weapon = "light_bow"
	if target_weapon != "" and str(equipment.get("weapon", "")) != target_weapon:
		if multiplayer.has_multiplayer_peer():
			request_select_hotbar_weapon.rpc_id(1, target_weapon)
		else:
			request_select_hotbar_weapon(target_weapon)
	_refresh_viewmodel_visibility()
	AudioManager.play_sfx_2d("ui_click", -10.0, 0.04)
	if world_ref and world_ref.hud:
		world_ref.hud.refresh_hotbar(self)


func get_active_build_structure_id() -> String:
	if active_slot == 4:
		return wall_variant
	if active_slot == 5:
		return "smelter"
	return ""


func _perform_primary_action() -> void:
	if _attack_cooldown > 0.0 or is_dead:
		return
	var build_id := get_active_build_structure_id()
	if build_id != "":
		var placement := _compute_build_placement(build_id)
		if placement["valid"]:
			request_place_structure.rpc_id(1, build_id, placement["pos"], build_yaw)
			_attack_cooldown = 0.25
		elif world_ref and world_ref.hud:
			world_ref.hud.show_toast(placement["reason"])
		return

	if active_slot == 3:
		if not has_bow:
			if world_ref and world_ref.hud:
				world_ref.hud.show_toast("Unlock & craft Light Bow first (T -> C).")
			return
		if int(inventory.get("arrows", 0)) <= 0:
			if world_ref and world_ref.hud:
				world_ref.hud.show_toast("Out of arrows! Craft Arrows in [C].")
			return
		_attack_cooldown = float(TechTree.get_weapon_stats("light_bow")["cooldown"])
		_swing_anim = 1.0
		AudioManager.trigger_combat_music(12.0)
		var origin := _camera.global_position + (-_camera.global_transform.basis.z * 0.6)
		var dir := -_camera.global_transform.basis.z
		request_fire_bow.rpc_id(1, origin, dir)
		return

	var weapon_id := "hands"
	if active_slot == 0:
		weapon_id = axe_tier_id if axe_tier_id != "" else "hands"
	elif active_slot == 1:
		weapon_id = pick_tier_id if pick_tier_id != "" else "hands"
	elif active_slot == 2:
		if spear_tier_id == "":
			if world_ref and world_ref.hud:
				world_ref.hud.show_toast("Craft a Stone or Bronze Spear first (T -> C).")
			return
		weapon_id = spear_tier_id
		AudioManager.trigger_combat_music(12.0)

	var stats := TechTree.get_weapon_stats(weapon_id)
	_attack_cooldown = float(stats["cooldown"])
	_swing_anim = 1.0
	AudioManager.play_sfx_2d("swing_whoosh", -6.0, 0.1)
	var cam_pos := _camera.global_position
	var cam_dir := -_camera.global_transform.basis.z
	request_melee_or_harvest.rpc_id(1, cam_pos, cam_dir, weapon_id)


func _compute_build_placement(struct_id: String) -> Dictionary:
	var cam_pos := _camera.global_position
	var cam_dir := -_camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var ray_end := cam_pos + cam_dir * 9.5
	var query := PhysicsRayQueryParameters3D.create(cam_pos, ray_end, 1 | 16)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	var pos: Vector3
	if not hit.is_empty():
		pos = hit["position"]
	else:
		var flat_dir := Vector3(cam_dir.x, 0.0, cam_dir.z).normalized()
		if flat_dir.length_squared() < 0.01:
			flat_dir = -global_transform.basis.z
		pos = global_position + flat_dir * 5.0
	if world_ref and world_ref.has_method("get_terrain_height"):
		pos.y = float(world_ref.get_terrain_height(pos.x, pos.z))
	else:
		pos.y = 0.0

	if world_ref:
		var check: Dictionary = world_ref.validate_structure_placement(team, inventory, unlocked_techs, struct_id, pos)
		check["pos"] = pos
		return check
	return {"valid": false, "pos": pos, "reason": "No world."}


func _physics_process(delta: float) -> void:
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)

	if is_local_player():
		_process_local_movement(delta)
		_update_build_ghost()
	else:
		global_position = global_position.lerp(_target_pos, minf(1.0, delta * 14.0))
		rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 14.0))
		if _head:
			_head.rotation.x = lerpf(_head.rotation.x, _target_pitch, minf(1.0, delta * 14.0))

	if _vm_pivot and is_local_player():
		var horiz := Vector2(velocity.x, velocity.z).length()
		var move_ratio := clampf(horiz / SPRINT_SPEED, 0.0, 1.0)
		_bob_phase += delta * (1.8 + move_ratio * 8.5)
		var bob_x := cos(_bob_phase) * (0.004 + move_ratio * 0.016)
		var bob_y := absf(sin(_bob_phase)) * (0.003 + move_ratio * 0.018)
		var swing_z := 0.0
		var swing_x_rot := 0.0
		if _swing_anim > 0.0:
			_swing_anim = maxf(0.0, _swing_anim - delta * 5.5)
			swing_x_rot = -sin(_swing_anim * PI) * 0.75
			swing_z = -sin(_swing_anim * PI) * 0.14
		_vm_pivot.position = Vector3(0.32 + bob_x, -0.28 - bob_y, -0.48 + swing_z)
		_vm_pivot.rotation.x = swing_x_rot
		if _offhand_pivot:
			_offhand_pivot.position = Vector3(-0.36 - bob_x * 0.65, -0.26 - bob_y * 0.85, -0.46)


func _process_local_movement(delta: float) -> void:
	if is_dead:
		velocity = Vector3.ZERO
		return
	var ui_blocked: bool = world_ref != null and bool(world_ref.is_ui_blocking_input())
	var input_dir := Vector2.ZERO
	if not ui_blocked and not NetworkManager.autotest_mp:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")

	var wish_dir := (global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var sprinting: bool = Input.is_action_pressed("sprint") and wish_dir.length_squared() > 0.1 and stamina > 4.0 and not ui_blocked
	var speed := SPRINT_SPEED if sprinting else MOVE_SPEED
	if global_position.y < TerrainMath.get_water_level(global_position.x, global_position.z) - 0.15:
		speed *= 0.72
	if sprinting:
		stamina = maxf(0.0, stamina - 22.0 * delta)
	else:
		stamina = minf(100.0, stamina + 16.0 * delta)

	velocity.x = wish_dir.x * speed
	velocity.z = wish_dir.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif not ui_blocked and not NetworkManager.autotest_mp and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	move_and_slide()
	global_position.x = clampf(global_position.x, -GameConfig.ARENA_HALF_EXTENT + 1.5, GameConfig.ARENA_HALF_EXTENT - 1.5)
	global_position.z = clampf(global_position.z, -GameConfig.ARENA_HALF_EXTENT + 1.5, GameConfig.ARENA_HALF_EXTENT - 1.5)

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 1.0 and not ui_blocked:
		_step_accum += delta
		var step_interval := 0.29 if sprinting else 0.42
		if _step_accum >= step_interval:
			_step_accum = 0.0
			AudioManager.play_sfx_2d("footstep", -13.0, 0.12)
	else:
		_step_accum = 0.18

	if multiplayer.has_multiplayer_peer():
		_net_send_accum += delta
		if _net_send_accum >= 0.05:
			_net_send_accum = 0.0
			sync_transform.rpc(global_position, rotation.y, _pitch)


func _update_build_ghost() -> void:
	if not _ghost_root:
		return
	var build_id := get_active_build_structure_id()
	if build_id == "" or is_dead or (world_ref and world_ref.is_ui_blocking_input()):
		_ghost_root.visible = false
		return

	if _ghost_type != build_id:
		_ghost_type = build_id
		if _ghost_mesh:
			_ghost_mesh.queue_free()
		var stats := TechTree.get_structure_stats(build_id)
		var model_path: String = str(stats.get("model", ""))
		if ResourceLoader.exists(model_path):
			var packed := load(model_path) as PackedScene
			if packed:
				_ghost_mesh = packed.instantiate()
				_ghost_root.add_child(_ghost_mesh)
				_apply_ghost_material(_ghost_mesh)

	var placement := _compute_build_placement(build_id)
	_ghost_root.visible = true
	_ghost_root.global_position = placement["pos"]
	_ghost_root.rotation.y = build_yaw
	if placement["valid"]:
		_ghost_mat.albedo_color = Color(0.22, 0.92, 0.42, 0.45)
	else:
		_ghost_mat.albedo_color = Color(0.95, 0.25, 0.22, 0.45)


func _apply_ghost_material(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = _ghost_mat
		node.layers = 4
	for child in node.get_children():
		_apply_ghost_material(child)


# ==============================================================================
# AUTHORITATIVE RPCS
# ==============================================================================

func _sender_matches_owner() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return true
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	return sender == peer_id


@rpc("any_peer", "call_remote", "unreliable_ordered")
func sync_transform(pos: Vector3, yaw: float, pitch_val: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id:
		return
	_target_pos = pos
	_target_yaw = yaw
	_target_pitch = pitch_val


@rpc("any_peer", "call_local", "reliable")
func request_melee_or_harvest(cam_pos: Vector3, cam_dir: Vector3, weapon_id: String) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if world_ref:
		world_ref.server_handle_melee(self, cam_pos, cam_dir, weapon_id)


@rpc("any_peer", "call_local", "reliable")
func request_fire_bow(origin: Vector3, dir: Vector3) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if world_ref:
		world_ref.server_handle_fire_bow(self, origin, dir)


@rpc("any_peer", "call_local", "reliable")
func request_interact() -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if world_ref:
		world_ref.server_handle_interact(self)


@rpc("any_peer", "call_local", "reliable")
func request_place_structure(struct_id: String, pos: Vector3, yaw: float) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if world_ref:
		world_ref.server_handle_place_structure(self, struct_id, pos, yaw)


@rpc("any_peer", "call_local", "reliable")
func request_unlock_tech(tech_id: String) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner():
		return
	var res := TechTree.can_unlock(tech_id, unlocked_techs, tech_points)
	if not res["ok"]:
		notify_toast.rpc_id(peer_id, res["reason"])
		return
	var cost: int = int(TechTree.TECHS[tech_id]["cost_tp"])
	tech_points -= cost
	unlocked_techs.append(tech_id)
	push_player_state()
	notify_toast.rpc_id(peer_id, "Unlocked: %s" % TechTree.TECHS[tech_id]["name"])
	play_local_ui_sfx.rpc_id(peer_id, "ui_click")


func get_total_armor_reduction() -> float:
	var eq_dr: float = TechTree.compute_total_armor_reduction(equipment)
	if eq_dr > 0.0:
		return eq_dr
	return TechTree.get_armor_reduction(equipped_armor)


func _recompute_derived_gear_from_state() -> void:
	var owned: Array[String] = []
	var eq_w: String = str(equipment.get("weapon", ""))
	if eq_w != "":
		owned.append(eq_w)
	for b_id: String in bag_items:
		owned.append(b_id)

	axe_tier_id = "bronze_axe" if owned.has("bronze_axe") else ("stone_axe" if owned.has("stone_axe") else "")
	pick_tier_id = "bronze_pickaxe" if owned.has("bronze_pickaxe") else ("stone_pickaxe" if owned.has("stone_pickaxe") else "")
	spear_tier_id = "bronze_spear" if owned.has("bronze_spear") else ("spear" if owned.has("spear") else "")
	has_bow = owned.has("light_bow")


func _slot_for_weapon_id(w_id: String) -> int:
	if w_id in ["stone_axe", "bronze_axe"]:
		return 0
	elif w_id in ["stone_pickaxe", "bronze_pickaxe"]:
		return 1
	elif w_id in ["spear", "bronze_spear"]:
		return 2
	elif w_id == "light_bow":
		return 3
	return active_slot


func grant_xp(amount: int, _reason: String = "") -> int:
	if amount <= 0:
		return 0
	xp += amount
	total_xp += amount
	var levels_gained: int = 0
	while xp >= GameConfig.get_xp_for_next_level(level):
		xp -= GameConfig.get_xp_for_next_level(level)
		level += 1
		tech_points += 1
		levels_gained += 1
	push_player_state()
	var has_mp: bool = is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer()
	if levels_gained > 0 and has_mp:
		notify_toast.rpc_id(peer_id, "LEVEL UP! Lv.%d (+%d TP)" % [level, levels_gained])
		play_local_ui_sfx.rpc_id(peer_id, "node_claim")
	elif not has_mp and world_ref != null and world_ref.hud != null and is_local_player():
		world_ref.hud.refresh_player(self)
	return levels_gained


@rpc("any_peer", "call_local", "reliable")
func request_craft_item(item_id: String) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	var recipe := TechTree.get_crafting_recipe(item_id)
	if recipe.is_empty():
		return
	var req_tech := str(recipe.get("tech", ""))
	if req_tech != "" and not unlocked_techs.has(req_tech):
		notify_toast.rpc_id(peer_id, "Unlock tech first in [T].")
		return
	var cost: Dictionary = recipe.get("cost", {})
	if not TechTree.can_afford(inventory, cost):
		notify_toast.rpc_id(peer_id, "Not enough resources.")
		return

	var cat: String = str(recipe.get("category", ""))
	if cat == "ammo":
		TechTree.deduct_cost(inventory, cost)
		inventory["arrows"] = int(inventory.get("arrows", 0)) + int(recipe.get("grant_arrows", 6))
		notify_toast.rpc_id(peer_id, "Crafted: %s (+%d XP)" % [recipe["name"], int(GameConfig.XP_REWARDS["craft_ammo"])])
		grant_xp(int(GameConfig.XP_REWARDS["craft_ammo"]), "craft_ammo")
		play_local_ui_sfx.rpc_id(peer_id, "ui_click")
		return

	var auto_equip_weapon: bool = (cat in ["tool", "weapon"]) and str(equipment.get("weapon", "")) == ""
	if not auto_equip_weapon and bag_items.size() >= 24:
		notify_toast.rpc_id(peer_id, "Bag is full (24/24)! Equip or free a slot.")
		return

	TechTree.deduct_cost(inventory, cost)
	if item_id == "light_bow":
		inventory["arrows"] = int(inventory.get("arrows", 0)) + 8

	var toast_msg: String = "Crafted: %s (+%d XP) — press [Tab] to equip!" % [str(recipe["name"]), int(GameConfig.XP_REWARDS["craft_item"])]
	if auto_equip_weapon:
		equipment["weapon"] = item_id
		if is_local_player():
			active_slot = _slot_for_weapon_id(item_id)
		toast_msg = "Crafted & Equipped: %s (+%d XP)" % [str(recipe["name"]), int(GameConfig.XP_REWARDS["craft_item"])]
	else:
		bag_items.append(item_id)

	_recompute_derived_gear_from_state()
	notify_toast.rpc_id(peer_id, toast_msg)
	grant_xp(int(GameConfig.XP_REWARDS["craft_item"]), "craft_item")
	play_local_ui_sfx.rpc_id(peer_id, "ui_click")


@rpc("any_peer", "call_local", "reliable")
func request_equip_bag_item(bag_index: int, target_slot: String = "") -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if bag_index < 0 or bag_index >= bag_items.size():
		return
	var item_id: String = bag_items[bag_index]
	var valid_slot: String = TechTree.get_item_slot(item_id)
	if valid_slot == "":
		return
	if target_slot != "" and target_slot != valid_slot:
		notify_toast.rpc_id(peer_id, "Cannot equip %s in %s slot." % [str(TechTree.get_item_data(item_id).get("name", item_id)), str(TechTree.EQUIP_SLOT_LABELS.get(target_slot, target_slot))])
		return

	var prev_item: String = str(equipment.get(valid_slot, ""))
	equipment[valid_slot] = item_id
	bag_items.remove_at(bag_index)
	if prev_item != "":
		bag_items.insert(mini(bag_index, bag_items.size()), prev_item)

	if valid_slot == "weapon" and is_local_player():
		active_slot = _slot_for_weapon_id(item_id)
	_recompute_derived_gear_from_state()
	push_player_state()
	play_local_ui_sfx.rpc_id(peer_id, "ui_click")


@rpc("any_peer", "call_local", "reliable")
func request_unequip_slot(slot_name: String) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if not TechTree.EQUIP_SLOTS.has(slot_name):
		return
	var cur_item: String = str(equipment.get(slot_name, ""))
	if cur_item == "":
		return
	if bag_items.size() >= 24:
		notify_toast.rpc_id(peer_id, "Bag is full (24/24)!")
		return
	equipment[slot_name] = ""
	bag_items.append(cur_item)
	_recompute_derived_gear_from_state()
	push_player_state()
	play_local_ui_sfx.rpc_id(peer_id, "ui_click")


@rpc("any_peer", "call_local", "reliable")
func request_select_hotbar_weapon(item_id: String) -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if str(equipment.get("weapon", "")) == item_id:
		return
	var idx: int = bag_items.find(item_id)
	if idx == -1 or TechTree.get_item_slot(item_id) != "weapon":
		return
	var prev_w: String = str(equipment.get("weapon", ""))
	equipment["weapon"] = item_id
	bag_items.remove_at(idx)
	if prev_w != "":
		bag_items.append(prev_w)
	_recompute_derived_gear_from_state()
	push_player_state()


@rpc("any_peer", "call_local", "reliable")
func request_smelt_bronze() -> void:
	if not multiplayer.is_server() or not _sender_matches_owner() or is_dead:
		return
	if world_ref:
		world_ref.server_handle_smelt_bronze(self)


func push_player_state() -> void:
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		return
	sync_player_state.rpc_id(
		peer_id,
		hp,
		is_dead,
		inventory.duplicate(true),
		tech_points,
		unlocked_techs.duplicate(),
		equipped_armor,
		axe_tier_id,
		pick_tier_id,
		spear_tier_id,
		has_bow,
		bag_items.duplicate(),
		equipment.duplicate(true),
		level,
		xp
	)


@rpc("authority", "call_local", "reliable")
func sync_player_state(
	p_hp: int,
	p_dead: bool,
	p_inv: Dictionary,
	p_tp: int,
	p_techs: Array,
	p_armor: String,
	p_axe: String,
	p_pick: String,
	p_spear: String,
	p_bow: bool,
	p_bag: Array,
	p_equip: Dictionary,
	p_level: int = 1,
	p_xp: int = 0
) -> void:
	hp = p_hp
	is_dead = p_dead
	inventory = p_inv.duplicate(true)
	tech_points = p_tp
	level = p_level
	xp = p_xp
	var next_techs: Array[String] = []
	for t in p_techs:
		next_techs.append(str(t))
	unlocked_techs = next_techs
	equipped_armor = p_armor
	var prev_axe := axe_tier_id
	var prev_pick := pick_tier_id
	axe_tier_id = p_axe
	pick_tier_id = p_pick
	spear_tier_id = p_spear
	has_bow = p_bow
	var next_bag: Array[String] = []
	for b in p_bag:
		next_bag.append(str(b))
	bag_items = next_bag
	equipment = p_equip.duplicate(true)
	if is_local_player():
		if prev_axe == "" and axe_tier_id != "":
			active_slot = 0
		elif prev_pick == "" and pick_tier_id != "":
			active_slot = 1
	_refresh_viewmodel_visibility()
	if _tp_root:
		_tp_root.visible = not is_dead
	if world_ref and world_ref.hud and is_local_player():
		world_ref.hud.refresh_player(self)


@rpc("authority", "call_local", "reliable")
func apply_respawn_teleport(pos: Vector3) -> void:
	global_position = pos
	_target_pos = pos
	velocity = Vector3.ZERO


@rpc("authority", "call_local", "reliable")
func notify_toast(msg: String) -> void:
	if world_ref and world_ref.hud and is_local_player():
		world_ref.hud.show_toast(msg)


@rpc("authority", "call_local", "reliable")
func play_local_ui_sfx(sfx_id: String) -> void:
	if is_local_player():
		AudioManager.play_sfx_2d(sfx_id, -6.0, 0.04)
