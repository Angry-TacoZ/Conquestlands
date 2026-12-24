extends CharacterBody3D
class_name Player

const SurvivorRigScript = preload("res://scripts/gameplay/SurvivorRig.gd")

const MOVE_SPEED: float = 7.6
const SPRINT_SPEED: float = 12.8
const JUMP_VELOCITY: float = 5.2
const GRAVITY: float = 14.5
const MOUSE_SENSITIVITY: float = 0.0022

var peer_id: int = 1
var player_name: String = "Survivor"
var team: int = GameConfig.TEAM_RED
var gender: String = "male"
var _built_gender: String = ""
var _fp_arm_mats: Dictionary = {}
var _fp_right_bracers: Dictionary = {}
var _fp_left_bracers: Dictionary = {}

var hp: int = 100
var max_hp: int = 100
var stamina: float = 100.0
var is_dead: bool = false
var respawn_timer: float = 0.0

var inventory: Dictionary = {}
var bag_items: Array[String] = []
var equipment: Dictionary = {}
var tech_points: int = GameConfig.STARTING_TECH_POINTS
var _tp_earned_total: int = GameConfig.STARTING_TECH_POINTS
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
var _punch_anim: float = 0.0
var _punch_side: int = 1
var _grab_anim: float = 0.0
var _grab_side: int = 1
var _bow_draw: float = 0.0
var _bow_drawing: bool = false
var _bow_draw_by_input: bool = false
var _bow_releasing: bool = false
var _bow_draw_remote: float = 0.0
var _bow_sync_accum: float = 0.0
var _bow_arrow_node: Node3D = null
var _bow_arrow_base: Vector3 = Vector3.ZERO
var _bow_string_top: MeshInstance3D = null
var _bow_string_bottom: MeshInstance3D = null
var _stride_phase: float = 0.0
var _stride_blend: float = 0.0
var _air_blend: float = 0.0
var is_swimming: bool = false
var _swim_blend: float = 0.0
var _target_swimming: bool = false
var _tp_action_anim: float = 0.0
var _tp_action_code: int = 0
var _remote_prev_pos: Vector3 = Vector3.ZERO
var _bob_phase: float = 0.0
var _step_accum: float = 0.0
var _net_send_accum: float = 0.0
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _last_visual_equip_key: String = ""

var _head: Node3D
var _camera: Camera3D
var aimed_resource: Object = null
var _vm_pivot: Node3D
var _fp_right_arm: Node3D
var _fp_right_bracer: MeshInstance3D
var _vm_stone_axe: Node3D
var _vm_bronze_axe: Node3D
var _vm_stone_pick: Node3D
var _vm_bronze_pick: Node3D
var _vm_spear: Node3D
var _vm_bronze_spear: Node3D
var _vm_bow: Node3D
var _offhand_pivot: Node3D
var _fp_left_arm: Node3D
var _fp_left_bracer: MeshInstance3D
var _vm_wood_shield: Node3D
var _vm_bronze_buckler: Node3D
var _fp_legs_root: Node3D
var _fp_legs_rig: Node3D
var _tp_root: Node3D
var _tp_rig: Node3D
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


func configure(p_id: int, p_name: String, p_team: int, spawn_pos: Vector3, world: Node, p_gender: String = "male") -> void:
	peer_id = p_id
	player_name = p_name
	team = p_team
	var new_gender: String = NetworkManager.sanitize_gender(p_gender)
	var gender_changed: bool = (new_gender != _built_gender)
	gender = new_gender
	world_ref = world
	global_position = spawn_pos
	_target_pos = spawn_pos
	inventory = GameConfig.create_empty_inventory()
	bag_items = []
	equipment = TechTree.create_empty_equipment()
	tech_points = GameConfig.STARTING_TECH_POINTS
	_tp_earned_total = GameConfig.STARTING_TECH_POINTS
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
	is_swimming = false
	_swim_blend = 0.0
	_target_swimming = false
	floor_snap_length = 0.45
	if is_inside_tree():
		if gender_changed:
			_rebuild_gender_rigs()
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
	var r_arm_built := _build_fp_arm(1.0)
	_fp_right_arm = r_arm_built["root"]
	_fp_right_bracer = r_arm_built["bracer"]
	_vm_pivot.add_child(_fp_right_arm)

	_vm_stone_axe = _load_viewmodel("res://assets/models/fp_stone_axe.glb", Vector3(0.016, -0.140, -0.080), Vector3(0.06, 0.14, 0.28))
	_vm_bronze_axe = _load_viewmodel("res://assets/models/fp_bronze_axe.glb", Vector3(0.016, -0.140, -0.080), Vector3(0.06, 0.14, 0.28))
	_vm_stone_pick = _load_viewmodel("res://assets/models/fp_stone_pickaxe.glb", Vector3(0.016, -0.140, -0.080), Vector3(0.06, 0.14, 0.28))
	_vm_bronze_pick = _load_viewmodel("res://assets/models/fp_bronze_pickaxe.glb", Vector3(0.016, -0.140, -0.080), Vector3(0.06, 0.14, 0.28))
	_vm_spear = _load_viewmodel("res://assets/models/fp_spear.glb", Vector3(-0.024, -0.002, 0.18), Vector3(0.06, 0.06, 0.0))
	_vm_bronze_spear = _load_viewmodel("res://assets/models/fp_bronze_spear.glb", Vector3(-0.024, -0.002, 0.18), Vector3(0.06, 0.06, 0.0))

	_offhand_pivot = Node3D.new()
	_offhand_pivot.position = Vector3(-0.36, -0.26, -0.46)
	_camera.add_child(_offhand_pivot)
	var l_arm_built := _build_fp_arm(-1.0)
	_fp_left_arm = l_arm_built["root"]
	_fp_left_bracer = l_arm_built["bracer"]
	_offhand_pivot.add_child(_fp_left_arm)
	_vm_bow = _load_viewmodel_into(_fp_left_arm, "res://assets/models/fp_bow.glb", Vector3(0.024, 0.0, -0.080), Vector3(0.0, 0.08, -0.26))
	_setup_bow_nodes()
	_vm_wood_shield = _load_viewmodel_into(_offhand_pivot, "res://assets/models/fp_wood_shield.glb", Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 0.35, 0.0))
	_vm_bronze_buckler = _load_viewmodel_into(_offhand_pivot, "res://assets/models/fp_bronze_buckler.glb", Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 0.35, 0.0))

	# First-person look-down lower body (Layer 3 / mask=4, shadows off so _tp_rig casts real shadow)
	_fp_legs_root = Node3D.new()
	_fp_legs_root.name = "FirstPersonLegs"
	_fp_legs_root.position = Vector3(0.0, 0.0, 0.22)
	add_child(_fp_legs_root)
	_fp_legs_rig = SurvivorRigScript.new()
	_fp_legs_rig.build(true, gender)
	_fp_legs_rig.set_team(team)
	_fp_legs_rig.set_render_layer_and_shadows(4, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_fp_legs_root.add_child(_fp_legs_rig)

	# Articulated Third-Person Body (Layer 1 for remote visibility; SHADOWS_ONLY for local player shadow)
	_tp_root = Node3D.new()
	_tp_root.name = "ThirdPersonBody"
	add_child(_tp_root)
	_tp_rig = SurvivorRigScript.new()
	_tp_rig.build(false, gender)
	_tp_rig.set_team(team)
	_tp_root.add_child(_tp_rig)
	_built_gender = gender

	_nameplate = Label3D.new()
	_nameplate.position = Vector3(0, 2.08, 0)
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.font_size = 36
	_nameplate.outline_size = 6
	_tp_root.add_child(_nameplate)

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


func _rebuild_gender_rigs() -> void:
	_built_gender = gender
	_fp_arm_mats = SurvivorRigScript.make_shared_materials(gender, team)
	if _fp_right_arm != null:
		_vm_pivot.remove_child(_fp_right_arm)
		_fp_right_arm.queue_free()
	var r_arm_built := _build_fp_arm(1.0)
	_fp_right_arm = r_arm_built["root"]
	_fp_right_bracer = r_arm_built["bracer"]
	_fp_right_bracers = r_arm_built["bracers"]
	_vm_pivot.add_child(_fp_right_arm)

	if _fp_left_arm != null:
		_offhand_pivot.remove_child(_fp_left_arm)
		_fp_left_arm.queue_free()
	var l_arm_built := _build_fp_arm(-1.0)
	_fp_left_arm = l_arm_built["root"]
	_fp_left_bracer = l_arm_built["bracer"]
	_fp_left_bracers = l_arm_built["bracers"]
	_offhand_pivot.add_child(_fp_left_arm)
	_vm_bow = _load_viewmodel_into(_fp_left_arm, "res://assets/models/fp_bow.glb", Vector3(0.024, 0.0, -0.080), Vector3(0.0, 0.08, -0.26))
	_setup_bow_nodes()

	if _fp_legs_rig != null:
		_fp_legs_root.remove_child(_fp_legs_rig)
		_fp_legs_rig.queue_free()
	_fp_legs_rig = SurvivorRigScript.new()
	_fp_legs_rig.build(true, gender)
	_fp_legs_rig.set_team(team)
	_fp_legs_rig.set_render_layer_and_shadows(4, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_fp_legs_root.add_child(_fp_legs_rig)

	if _tp_rig != null:
		_tp_root.remove_child(_tp_rig)
		_tp_rig.queue_free()
	_tp_rig = SurvivorRigScript.new()
	_tp_rig.build(false, gender)
	_tp_rig.set_team(team)
	_tp_root.add_child(_tp_rig)


func _build_fp_arm(side_sign: float) -> Dictionary:
	var arm_root := Node3D.new()
	var side_name := "right" if side_sign > 0.0 else "left"
	var arm_path := "res://assets/models/fp_survivor_arm_%s_%s.glb" % [side_name, gender]
	if _fp_arm_mats.is_empty():
		_fp_arm_mats = SurvivorRigScript.make_shared_materials(gender, team)
	var bracers: Dictionary = {}
	var first_bracer: MeshInstance3D = null
	if ResourceLoader.exists(arm_path):
		var packed := load(arm_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			# Blender -Y forward -> glTF +Z; rotate PI to face Godot -Z
			inst.rotation.y = PI
			arm_root.add_child(inst)
			SurvivorRigScript.apply_shared_materials_recursive(inst, _fp_arm_mats)
			var stack: Array[Node] = [inst]
			while not stack.is_empty():
				var cur: Node = stack.pop_back()
				if cur is MeshInstance3D:
					var mi := cur as MeshInstance3D
					var low := mi.name.to_lower()
					if low.contains("bracer_hide"):
						bracers["hide"] = mi
						mi.visible = false
						if first_bracer == null:
							first_bracer = mi
					elif low.contains("bracer_leather"):
						bracers["leather"] = mi
						mi.visible = false
					elif low.contains("bracer_bronze"):
						bracers["bronze"] = mi
						mi.visible = false
				for ch in cur.get_children():
					stack.append(ch)
	if side_sign > 0.0:
		_fp_right_bracers = bracers
	else:
		_fp_left_bracers = bracers
	_set_layer_recursive(arm_root, 4)
	_set_shadow_mode_recursive(arm_root, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	return {"root": arm_root, "bracer": first_bracer, "bracers": bracers}


func _set_shadow_mode_recursive(node: Node, shadow_mode: int) -> void:
	if node is GeometryInstance3D:
		node.cast_shadow = shadow_mode
	for child in node.get_children():
		_set_shadow_mode_recursive(child, shadow_mode)


func is_unarmed() -> bool:
	if is_dead:
		return false
	if active_slot == 0 and axe_tier_id == "":
		return true
	if active_slot == 1 and pick_tier_id == "":
		return true
	if active_slot == 2 and spear_tier_id == "":
		return true
	if active_slot == 3 and not has_bow:
		return true
	return false


func _update_local_or_remote_setup() -> void:
	var local := is_local_player()
	if _camera:
		_camera.current = local and not NetworkManager.autotest_mp
	if _vm_pivot:
		_vm_pivot.visible = local and not is_dead
	if _offhand_pivot:
		_offhand_pivot.visible = local and not is_dead
	if _fp_legs_root:
		_fp_legs_root.visible = local and not is_dead
	if _tp_rig:
		_tp_rig.set_team(team)
		if local:
			_tp_rig.set_render_layer_and_shadows(1, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		else:
			_tp_rig.set_render_layer_and_shadows(1, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	if _fp_legs_rig:
		_fp_legs_rig.set_team(team)
	if not _fp_arm_mats.is_empty():
		SurvivorRigScript.apply_team_colors_to_mats(_fp_arm_mats, team)
	if _nameplate:
		_nameplate.text = player_name
		_nameplate.modulate = GameConfig.get_team_color(team).lightened(0.2)
		_nameplate.layers = 1
		_nameplate.visible = not local
	_remote_prev_pos = global_position
	_refresh_viewmodel_visibility()


func _sync_rig_equipment() -> void:
	if _tp_rig:
		_tp_rig.apply_equipment(equipment)
	if _fp_legs_rig:
		_fp_legs_rig.apply_equipment(equipment)
	var wrist_id: String = str(equipment.get("wrists", ""))
	var w_tier := ""
	if wrist_id.begins_with("hide_"):
		w_tier = "hide"
	elif wrist_id.begins_with("leather_"):
		w_tier = "leather"
	elif wrist_id.begins_with("bronze_"):
		w_tier = "bronze"
	for bdict: Dictionary in [_fp_right_bracers, _fp_left_bracers]:
		for k in bdict:
			var bmi: MeshInstance3D = bdict[k]
			if bmi != null and is_instance_valid(bmi):
				bmi.visible = (k == w_tier)


func _refresh_viewmodel_visibility() -> void:
	if not _vm_pivot:
		return
	var local := is_local_player()
	_vm_pivot.visible = local and not is_dead
	if _offhand_pivot:
		_offhand_pivot.visible = local and not is_dead
	if _fp_legs_root:
		_fp_legs_root.visible = local and not is_dead

	_vm_stone_axe.visible = (active_slot == 0) and (axe_tier_id == "stone_axe") and not is_dead
	_vm_bronze_axe.visible = (active_slot == 0) and (axe_tier_id == "bronze_axe") and not is_dead
	_vm_stone_pick.visible = (active_slot == 1) and (pick_tier_id == "stone_pickaxe") and not is_dead
	_vm_bronze_pick.visible = (active_slot == 1) and (pick_tier_id == "bronze_pickaxe") and not is_dead
	_vm_spear.visible = (active_slot == 2) and (spear_tier_id == "spear") and not is_dead
	_vm_bronze_spear.visible = (active_slot == 2) and (spear_tier_id == "bronze_spear") and not is_dead
	_vm_bow.visible = (active_slot == 3) and has_bow and not is_dead
	if _bow_arrow_node != null and active_slot == 3 and has_bow and not is_dead and not _bow_releasing:
		_bow_arrow_node.visible = true
	var off_hand: String = str(equipment.get("off_hand", ""))
	var has_shield: bool = (off_hand == "wood_shield" or off_hand == "bronze_buckler") and (active_slot != 3) and not is_dead
	if _vm_wood_shield:
		_vm_wood_shield.visible = (off_hand == "wood_shield") and (active_slot != 3) and not is_dead
	if _vm_bronze_buckler:
		_vm_bronze_buckler.visible = (off_hand == "bronze_buckler") and (active_slot != 3) and not is_dead
	if _fp_right_arm:
		_fp_right_arm.visible = not is_dead
	if _fp_left_arm:
		_fp_left_arm.visible = not is_dead and (is_unarmed() or has_shield or (active_slot == 3 and has_bow) or _grab_anim > 0.01 or _punch_anim > 0.01)
	_sync_rig_equipment()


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
			if world_ref != null and world_ref.get_nearest_ground_pickup(global_position, 3.6) != null:
				_start_grab_anim()
			request_interact.rpc_id(1)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			GameConfig.set_mouse_mode_safe(Input.MOUSE_MODE_CAPTURED)
			return
		_perform_primary_action()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_release_bow_draw()


func _select_slot(slot: int) -> void:
	active_slot = clampi(slot, 0, 5)
	if active_slot != 3:
		_cancel_bow_draw()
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


func enter_build_mode(struct_id: String) -> void:
	if struct_id == "smelter":
		_select_slot(5)
	elif struct_id == "wood_palisade":
		wall_variant = "wood_palisade"
		_select_slot(4)
	elif struct_id == "reinforced_wall":
		wall_variant = "reinforced_wall"
		_select_slot(4)


func get_build_placement_preview(struct_id: String) -> Dictionary:
	return _compute_build_placement(struct_id)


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
		_start_bow_draw(true)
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
	var cam_pos := _camera.global_position
	var cam_dir := -_camera.global_transform.basis.z
	var aiming_pickup: bool = false
	var space := get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.create(cam_pos, cam_pos + cam_dir.normalized() * float(stats["range"]), 4)
	rq.exclude = [get_rid()]
	var hit := space.intersect_ray(rq)
	if not hit.is_empty() and hit["collider"] is GroundPickup:
		aiming_pickup = true

	if aiming_pickup:
		_start_grab_anim()
		if multiplayer.has_multiplayer_peer():
			play_action_anim.rpc(4)
	elif weapon_id == "hands":
		_start_punch_anim()
		if multiplayer.has_multiplayer_peer():
			play_action_anim.rpc(1 if _punch_side > 0 else 2)
		AudioManager.play_sfx_2d("swing_whoosh", -6.0, 0.14)
	else:
		_swing_anim = 1.0
		_tp_action_anim = 1.0
		_tp_action_code = 3
		if multiplayer.has_multiplayer_peer():
			play_action_anim.rpc(3)
		AudioManager.play_sfx_2d("swing_whoosh", -6.0, 0.1)
	request_melee_or_harvest.rpc_id(1, cam_pos, cam_dir, weapon_id)


func _start_punch_anim() -> void:
	_punch_side = -_punch_side
	_punch_anim = 1.0
	_tp_action_anim = 1.0
	_tp_action_code = 1 if _punch_side > 0 else 2
	if _fp_left_arm and not is_dead:
		_fp_left_arm.visible = true


func _start_grab_anim() -> void:
	_grab_anim = 1.0
	_grab_side = 1 if is_unarmed() else -1
	_tp_action_anim = 1.0
	_tp_action_code = 4
	if _fp_left_arm and not is_dead:
		_fp_left_arm.visible = true


func trigger_grab_anim_net() -> void:
	if is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer():
		play_action_anim.rpc(4)
	elif is_local_player():
		_start_grab_anim()


@rpc("any_peer", "call_remote", "unreliable")
func play_action_anim(anim_code: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id and sender != 1:
		return
	_tp_action_code = anim_code
	_tp_action_anim = 1.0
	if is_local_player() and anim_code == 4 and _grab_anim <= 0.1:
		_start_grab_anim()


func _compute_build_placement(struct_id: String) -> Dictionary:
	if _camera == null:
		return {"valid": false, "pos": global_position, "reason": "No camera."}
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


func _update_resource_aim() -> void:
	# Reticle target for resource labels: whatever gatherable the centre
	# ray hits first within 10 m this physics frame (null when nothing
	# aimed). The mask includes solid layers (terrain/village 1, bodies
	# 2, gatherables 4, structures 8, territory/animals 16) so a resource
	# behind a wall, hill, or building does not light up. Only the changed
	# old/new targets get a label refresh (O(1), no per-node polling).
	var prev_aimed = aimed_resource
	var new_target: Object = null
	if _camera != null and is_inside_tree():
		var ui_blocking: bool = world_ref != null and world_ref.has_method("is_ui_blocking_input") and bool(world_ref.call("is_ui_blocking_input"))
		if not ui_blocking:
			var space := get_world_3d().direct_space_state
			var cam_pos := _camera.global_position
			var cam_dir := -_camera.global_transform.basis.z
			var rq := PhysicsRayQueryParameters3D.create(cam_pos, cam_pos + cam_dir.normalized() * 10.0, 31)
			rq.exclude = [get_rid()]
			var hit := space.intersect_ray(rq)
			if not hit.is_empty():
				var col = hit["collider"]
				# Gate on origin distance, not just the ray hit: a collider
				# front surface is hit up to its radius before the origin
				# reaches 10 m. Using the same <=10.0 check as the label
				# owners keeps aimed_resource transitions in sync with
				# label visibility (no stuck-hidden labels while walking in).
				if (col is GroundPickup or col is ResourceNode) and col.global_position.distance_to(global_position) <= 10.0:
					new_target = col
	aimed_resource = new_target
	if prev_aimed != aimed_resource:
		if prev_aimed != null and is_instance_valid(prev_aimed):
			prev_aimed.call("_update_label_visibility")
		if aimed_resource != null:
			aimed_resource.call("_update_label_visibility")


func _physics_process(delta: float) -> void:
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if is_local_player() and active_slot == 3 and has_bow and not _bow_drawing and not _bow_releasing and _attack_cooldown <= 0.0 and int(inventory.get("arrows", 0)) > 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not (world_ref and world_ref.is_ui_blocking_input()):
		_start_bow_draw(true)
	if is_local_player() and _bow_drawing:
		_update_bow_draw(delta)
	elif _bow_releasing:
		_bow_draw = maxf(0.0, _bow_draw - delta * 7.0)
		if _bow_draw <= 0.0:
			_bow_releasing = false

	var anim_vel: Vector3 = Vector3.ZERO
	var anim_floor: bool = true
	if is_local_player():
		_process_local_movement(delta)
		_update_resource_aim()
		_update_build_ghost()
		anim_vel = velocity
		anim_floor = is_on_floor()
	else:
		var prev_p: Vector3 = global_position
		global_position = global_position.lerp(_target_pos, minf(1.0, delta * 14.0))
		rotation.y = lerp_angle(rotation.y, _target_yaw, minf(1.0, delta * 14.0))
		if _head:
			_head.rotation.x = lerpf(_head.rotation.x, _target_pitch, minf(1.0, delta * 14.0))
		anim_vel = (global_position - prev_p) / maxf(delta, 0.001)
		anim_floor = absf(anim_vel.y) < 1.2

	_animate_body(delta, anim_vel, anim_floor)


func _animate_body(delta: float, move_vel: Vector3, on_floor: bool) -> void:
	var local_vel: Vector3 = global_transform.basis.inverse() * move_vel
	var horiz: float = Vector2(local_vel.x, local_vel.z).length()
	var fwd_sign: float = -1.0 if local_vel.z > 0.6 else 1.0
	var target_blend: float = clampf(horiz / MOVE_SPEED, 0.0, 1.35) if horiz > 0.25 else 0.0
	_stride_blend = lerpf(_stride_blend, target_blend, minf(1.0, delta * 10.0))
	_air_blend = lerpf(_air_blend, 0.0 if on_floor else 1.0, minf(1.0, delta * 9.0))
	_swim_blend = lerpf(_swim_blend, 1.0 if (is_swimming or _target_swimming) else 0.0, minf(1.0, delta * 6.0))
	var swim_amp: float = lerpf(0.45, 1.0, clampf(_stride_blend, 0.0, 1.0))
	if _stride_blend > 0.02:
		_stride_phase += delta * (4.6 + clampf(horiz, 0.0, SPRINT_SPEED) * 0.72) * fwd_sign
	elif _swim_blend > 0.02:
		_stride_phase += delta * 2.4

	# Shared leg kinematics (+rot_x swings hip FORWARD toward -Z; -rot_x bends knee BACKWARD toward +Z)
	var l_hip_x: float = sin(_stride_phase) * 0.56 * _stride_blend
	var r_hip_x: float = -l_hip_x
	var l_knee_x: float = -maxf(0.0, -cos(_stride_phase)) * 0.68 * _stride_blend
	var r_knee_x: float = -maxf(0.0, cos(_stride_phase)) * 0.68 * _stride_blend
	var pelvis_y_off: float = -absf(sin(_stride_phase)) * 0.032 * _stride_blend
	if _air_blend > 0.01:
		l_hip_x = lerpf(l_hip_x, 0.52, _air_blend)
		l_knee_x = lerpf(l_knee_x, -0.75, _air_blend)
		r_hip_x = lerpf(r_hip_x, -0.25, _air_blend)
		r_knee_x = lerpf(r_knee_x, -0.45, _air_blend)
		pelvis_y_off = lerpf(pelvis_y_off, 0.04, _air_blend)
	if _swim_blend > 0.01:
		# Flutter kick: smaller, faster, opposite-phase legs, knees straighter.
		var flutter: float = sin(_stride_phase * 2.2) * swim_amp
		l_hip_x = lerpf(l_hip_x, flutter * 0.20, _swim_blend)
		r_hip_x = lerpf(r_hip_x, -flutter * 0.20, _swim_blend)
		l_knee_x = lerpf(l_knee_x, -0.10, _swim_blend)
		r_knee_x = lerpf(r_knee_x, -0.10, _swim_blend)
		pelvis_y_off = lerpf(pelvis_y_off, 0.02 * flutter, _swim_blend)

	var active_w_id: String = str(equipment.get("weapon", ""))
	if active_slot == 2 and spear_tier_id != "":
		active_w_id = spear_tier_id
	elif active_slot == 0 and axe_tier_id != "":
		active_w_id = axe_tier_id
	elif active_slot == 1 and pick_tier_id != "":
		active_w_id = pick_tier_id
	elif active_slot == 3 and has_bow:
		active_w_id = "light_bow"

	var use_ext_tp := false
	if _tp_rig != null and _tp_rig.using_external_anims and _swim_blend <= 0.05 and active_w_id != "light_bow":
		use_ext_tp = _tp_rig.update_animation(local_vel, is_swimming or _target_swimming, is_dead, _tp_action_code, _tp_action_anim, active_w_id)

	if _fp_legs_rig != null and is_local_player():
		_fp_legs_rig.apply_pose(l_hip_x, l_knee_x, r_hip_x, r_knee_x, Vector3.ZERO, Vector3.ZERO, pelvis_y_off, 0.0)

	# Decay action timers
	if _swing_anim > 0.0:
		_swing_anim = maxf(0.0, _swing_anim - delta * 5.2)
	if _punch_anim > 0.0:
		_punch_anim = maxf(0.0, _punch_anim - delta * 4.8)
	if _grab_anim > 0.0:
		_grab_anim = maxf(0.0, _grab_anim - delta * 3.6)
	if _tp_action_anim > 0.0:
		_tp_action_anim = maxf(0.0, _tp_action_anim - delta * 4.2)

	# Third-person animated limbs (procedural fallback / swim / bow)
	if _tp_rig != null and not use_ext_tp:
		var l_arm := Vector3(-l_hip_x * 0.65, 0.0, 0.0)
		var r_arm := Vector3(-r_hip_x * 0.65, 0.0, 0.0)
		var twist: float = sin(_stride_phase) * 0.08 * _stride_blend
		if _swim_blend > 0.01 and _tp_action_anim <= 0.0:
			var stroke: float = sin(_stride_phase * 2.2) * swim_amp
			l_arm.x = lerpf(l_arm.x, -0.7 + stroke * 0.65, _swim_blend)
			r_arm.x = lerpf(r_arm.x, -0.7 - stroke * 0.65, _swim_blend)
		if _tp_action_anim > 0.0:
			var act: float = sin(_tp_action_anim * PI)
			if _tp_action_code == 1:
				r_arm = Vector3(1.25 * act, 0.0, -0.15 * act)
				twist = -0.28 * act
			elif _tp_action_code == 2:
				l_arm = Vector3(1.25 * act, 0.0, 0.15 * act)
				twist = 0.28 * act
			elif _tp_action_code == 3:
				r_arm = Vector3(0.95 * act + 0.35, 0.0, -0.18 * act)
			elif _tp_action_code == 4:
				r_arm = Vector3(0.85 * act, 0.0, 0.25 * act)
		var bow_tp_draw: float = _bow_draw if is_local_player() else _bow_draw_remote
		if not is_dead and ((active_slot == 3 and has_bow) or str(equipment.get("weapon", "")) == "light_bow"):
			l_arm = Vector3(1.30, 0.0, 0.12)
			r_arm = Vector3(0.55 + 0.65 * bow_tp_draw, -0.45 * bow_tp_draw, -0.20 * bow_tp_draw)
			twist = -0.20 * bow_tp_draw
		_tp_rig.apply_pose(l_hip_x, l_knee_x, r_hip_x, r_knee_x, l_arm, r_arm, pelvis_y_off, twist)

	# First-person arms, angled guard, jab/cross punches, chop vs thrust, bow & grab
	if _vm_pivot and is_local_player():
		var move_ratio := clampf(horiz / SPRINT_SPEED, 0.0, 1.0)
		_bob_phase += delta * (1.8 + move_ratio * 8.5)
		var bob_x := cos(_bob_phase) * (0.004 + move_ratio * 0.018)
		var bob_y := absf(sin(_bob_phase)) * (0.004 + move_ratio * 0.020)
		var breathe := sin(_bob_phase * 0.55) * 0.006
		var unarmed := is_unarmed()

		var r_pos := Vector3((0.28 if unarmed else 0.30) + bob_x, (-0.19 if unarmed else -0.22) - bob_y + breathe, (-0.40 if unarmed else -0.44))
		var r_rot := Vector3(0.02 if unarmed else 0.0, -0.10 if unarmed else -0.06, 0.06 if unarmed else 0.02)
		var l_pos := Vector3((-0.28 if unarmed else -0.34) - bob_x * 0.65, (-0.19 if unarmed else -0.22) - bob_y * 0.85 + breathe, (-0.40 if unarmed else -0.44))
		var l_rot := Vector3(0.02 if unarmed else 0.0, 0.10 if unarmed else 0.08, -0.06 if unarmed else -0.02)
		if _swim_blend > 0.01:
			var paddling: float = sin(_stride_phase * 2.2) * swim_amp
			r_rot.x += paddling * 0.45 * _swim_blend
			l_rot.x += -paddling * 0.45 * _swim_blend
			r_pos.y -= 0.05 * _swim_blend
			l_pos.y -= 0.05 * _swim_blend

		if _swing_anim > 0.0:
			var sc := sin(_swing_anim * PI)
			if active_slot == 2:
				# Crisp forward spear thrust
				r_pos += Vector3(-0.04 * sc, 0.03 * sc, -0.28 * sc)
				r_rot += Vector3(-0.12 * sc, 0.06 * sc, 0.05 * sc)
			else:
				# Diagonal axe/pickaxe chop with natural wrist roll
				r_rot += Vector3(-0.82 * sc, 0.24 * sc, 0.30 * sc)
				r_pos += Vector3(-0.09 * sc, -0.06 * sc, -0.16 * sc)
		if _punch_anim > 0.0:
			var pc := sin(_punch_anim * PI)
			if _punch_side > 0:
				r_pos += Vector3(-0.11 * pc, 0.06 * pc, -0.32 * pc)
				r_rot += Vector3(0.18 * pc, 0.22 * pc, 0.48 * pc)
				l_pos += Vector3(0.0, -0.03 * pc, 0.07 * pc)
			else:
				l_pos += Vector3(0.11 * pc, 0.06 * pc, -0.32 * pc)
				l_rot += Vector3(0.18 * pc, -0.22 * pc, -0.48 * pc)
				r_pos += Vector3(0.0, -0.03 * pc, 0.07 * pc)
		if _grab_anim > 0.0:
			var gc := sin(_grab_anim * PI)
			if _grab_side >= 0:
				r_pos += Vector3(-0.08 * gc, -0.16 * gc, -0.26 * gc)
				r_rot += Vector3(-0.52 * gc, 0.18 * gc, 0.25 * gc)
			else:
				l_pos += Vector3(0.08 * gc, -0.16 * gc, -0.26 * gc)
				l_rot += Vector3(-0.52 * gc, -0.18 * gc, -0.25 * gc)

		if active_slot == 3 and has_bow and not is_dead:
			var bd_v: float = _bow_draw
			var draw_e: float = bd_v * bd_v * (3.0 - 2.0 * bd_v)
			l_pos += Vector3(0.16, 0.10, -0.10) * (0.35 + 0.65 * draw_e)
			l_rot += Vector3(-0.12 * draw_e, 0.10 * draw_e, 0.05 * draw_e)
			r_pos += Vector3(-0.49, 0.20, 0.31) * draw_e
			r_rot += Vector3(0.30 * draw_e, 0.45 * draw_e, -0.25 * draw_e)
			_update_bow_string(bd_v)
		elif _vm_bow != null:
			_update_bow_string(0.0)
		_vm_pivot.position = r_pos
		_vm_pivot.rotation = r_rot
		if _offhand_pivot:
			_offhand_pivot.position = l_pos
			_offhand_pivot.rotation = l_rot
		if _fp_left_arm and not is_dead:
			var off_hand: String = str(equipment.get("off_hand", ""))
			var has_shield: bool = (off_hand == "wood_shield" or off_hand == "bronze_buckler") and (active_slot != 3)
			_fp_left_arm.visible = unarmed or has_shield or (active_slot == 3 and has_bow) or _grab_anim > 0.01 or _punch_anim > 0.01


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
	# Swimming: analytic buoyancy against the water-level field. Depth uses
	# terrain height under the player (not feet position, which buoyancy
	# itself moves). Hysteresis (enter >1.15 m, exit <0.85 m) stops bank
	# flicker; shallower water stays wading with the existing slowdown.
	var water_y: float = TerrainMath.get_water_level(global_position.x, global_position.z)
	var bed_y: float = float(world_ref.call("get_terrain_height", global_position.x, global_position.z)) if world_ref != null else TerrainMath.get_height(global_position.x, global_position.z)
	var water_depth: float = water_y - bed_y
	# Depth alone is not enough: bridges cross deep channels, and terrain
	# depth under a deck would falsely trigger swimming (and its pose)
	# while walking over the river. Entry also requires the feet to
	# actually be in the water; exit also fires if feet rise above the
	# surface (e.g. landing on a deck while swimming).
	if not is_swimming and water_depth > 1.15 and global_position.y < water_y - 0.25:
		is_swimming = true
	elif is_swimming and (water_depth < 0.85 or global_position.y > water_y + 0.2):
		is_swimming = false
	if global_position.y < water_y - 0.15 or is_swimming:
		speed *= 0.72
	if sprinting:
		stamina = maxf(0.0, stamina - 22.0 * delta)
	else:
		stamina = minf(100.0, stamina + 16.0 * delta)

	velocity.x = wish_dir.x * speed
	velocity.z = wish_dir.z * speed
	if is_swimming:
		floor_snap_length = 0.0
		var float_target_y: float = water_y - 1.33
		# Acceleration-form spring (k=22, c=7.5, near-critical damping).
		# A velocity-form term without delta oscillates at physics rate.
		var spring_accel: float = (float_target_y - global_position.y) * 22.0 - velocity.y * 7.5
		velocity.y = clampf(velocity.y + spring_accel * delta, -3.0, 3.0)
		if not ui_blocked and Input.is_action_pressed("jump"):
			velocity.y = minf(velocity.y + 14.0 * delta, 1.6)
	else:
		floor_snap_length = 0.45
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif not ui_blocked and not NetworkManager.autotest_mp and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY

	move_and_slide()
	global_position.x = clampf(global_position.x, -GameConfig.ARENA_HALF_EXTENT + 1.5, GameConfig.ARENA_HALF_EXTENT - 1.5)
	global_position.z = clampf(global_position.z, -GameConfig.ARENA_HALF_EXTENT + 1.5, GameConfig.ARENA_HALF_EXTENT - 1.5)

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 1.0 and not ui_blocked and not is_swimming:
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
			sync_transform.rpc(global_position, rotation.y, _pitch, is_swimming)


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
func sync_transform(pos: Vector3, yaw: float, pitch_val: float, swimming: bool = false) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id:
		return
	_target_pos = pos
	_target_yaw = yaw
	_target_pitch = pitch_val
	_target_swimming = swimming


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
	var tp_gained: int = 0
	while xp >= GameConfig.get_xp_for_next_level(level):
		xp -= GameConfig.get_xp_for_next_level(level)
		level += 1
		if _tp_earned_total < GameConfig.MAX_TOTAL_TECH_POINTS:
			tech_points += 1
			_tp_earned_total += 1
			tp_gained += 1
		levels_gained += 1
	push_player_state()
	var has_mp: bool = is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer()
	if levels_gained > 0 and has_mp:
		var _lvl_msg: String = "LEVEL UP! Lv.%d" % level
		if tp_gained > 0:
			_lvl_msg += " (+%d TP)" % tp_gained
		notify_toast.rpc_id(peer_id, _lvl_msg)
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
		xp,
		_bow_draw,
		_tp_earned_total
	)


	if multiplayer.has_multiplayer_peer():
		var eq_key: String = JSON.stringify(equipment)
		if eq_key != _last_visual_equip_key:
			_last_visual_equip_key = eq_key
			sync_visual_equipment.rpc(equipment.duplicate(true))


@rpc("authority", "call_local", "reliable")
func sync_visual_equipment(p_equip: Dictionary) -> void:
	equipment = p_equip.duplicate(true)
	_sync_rig_equipment()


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
	p_xp: int = 0,
	p_bow_draw: float = 0.0,
	p_tp_earned: int = GameConfig.STARTING_TECH_POINTS
) -> void:
	hp = p_hp
	is_dead = p_dead
	inventory = p_inv.duplicate(true)
	tech_points = p_tp
	_tp_earned_total = p_tp_earned
	level = p_level
	xp = p_xp
	_bow_draw_remote = p_bow_draw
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
	is_swimming = false
	_swim_blend = 0.0
	_target_swimming = false
	floor_snap_length = 0.45


@rpc("authority", "call_local", "reliable")
func notify_toast(msg: String) -> void:
	if world_ref and world_ref.hud and is_local_player():
		world_ref.hud.show_toast(msg)


@rpc("authority", "call_local", "reliable")
func play_local_ui_sfx(sfx_id: String) -> void:
	if is_local_player():
		AudioManager.play_sfx_2d(sfx_id, -6.0, 0.04)


func _setup_bow_nodes() -> void:
	if _vm_bow == null:
		return
	_bow_arrow_node = _vm_bow.find_child("Arrow", true, false) as Node3D
	var glb_string := _vm_bow.find_child("String", true, false)
	if glb_string != null:
		glb_string.visible = false
	if _bow_arrow_node != null:
		_bow_arrow_base = _bow_arrow_node.position
	var seg_mat := StandardMaterial3D.new()
	seg_mat.albedo_color = Color(0.35, 0.26, 0.18)
	seg_mat.roughness = 0.9
	for key in ["top", "bottom"]:
		var seg := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0035
		cm.bottom_radius = 0.0035
		cm.height = 1.0
		cm.radial_segments = 6
		seg.mesh = cm
		seg.material_override = seg_mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.layers = 4
		_vm_bow.add_child(seg)
		if key == "top":
			_bow_string_top = seg
		else:
			_bow_string_bottom = seg
	_update_bow_string(0.0)


func _start_bow_draw(from_input: bool = false) -> void:
	if _attack_cooldown > 0.0 or _bow_drawing or is_dead:
		return
	_bow_drawing = true
	_bow_draw_by_input = from_input
	_bow_releasing = false
	_bow_draw = 0.0
	_bow_sync_accum = 0.0
	if _bow_arrow_node != null:
		_bow_arrow_node.visible = true


func _release_bow_draw() -> void:
	if not _bow_drawing:
		return
	_bow_drawing = false
	_bow_draw_by_input = false
	_bow_sync_accum = 0.0
	if _bow_draw < 0.25:
		_bow_draw = 0.0
		if is_local_player():
			push_player_state()
		return
	_attack_cooldown = float(TechTree.get_weapon_stats("light_bow")["cooldown"])
	AudioManager.trigger_combat_music(12.0)
	var origin := _camera.global_position + (-_camera.global_transform.basis.z * 0.6)
	var dir := -_camera.global_transform.basis.z
	request_fire_bow.rpc_id(1, origin, dir)
	_bow_releasing = true
	if _bow_arrow_node != null:
		_bow_arrow_node.visible = false
	if is_local_player():
		push_player_state()


func _cancel_bow_draw() -> void:
	_bow_drawing = false
	_bow_draw_by_input = false
	_bow_releasing = false
	_bow_draw = 0.0
	_bow_sync_accum = 0.0
	if is_local_player():
		push_player_state()


func _update_bow_draw(delta: float) -> void:
	if not _bow_drawing:
		return
	if _bow_draw_by_input and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_release_bow_draw()
		return
	if is_dead or active_slot != 3 or not has_bow or int(inventory.get("arrows", 0)) <= 0:
		_cancel_bow_draw()
		return
	_bow_draw = minf(1.0, _bow_draw + delta / 0.7)
	_bow_sync_accum += delta
	if _bow_sync_accum >= 0.1:
		_bow_sync_accum = 0.0
		push_player_state()


func _update_bow_string(draw01: float) -> void:
	if _bow_string_top == null or _bow_string_bottom == null:
		return
	var pull: float = draw01 * 0.30
	var apex := Vector3(0.028, 0.02, 0.068 + pull)
	_place_string_segment(_bow_string_top, Vector3(0.0, 0.54, 0.068), apex)
	_place_string_segment(_bow_string_bottom, Vector3(0.0, -0.54, 0.068), apex)
	if _bow_arrow_node != null:
		_bow_arrow_node.position = _bow_arrow_base + Vector3(0.0, 0.0, pull)


func _place_string_segment(seg: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.001:
		return
	var q := Quaternion(Vector3.UP, dir.normalized())
	seg.transform = Transform3D(Basis(q).scaled(Vector3(1.0, length, 1.0)), (a + b) * 0.5)
