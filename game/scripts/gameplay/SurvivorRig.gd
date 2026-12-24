extends Node3D
class_name SurvivorRig

## Realistically proportioned 3000-4000 BCE villager rig (Male & Female) loaded
## from Blender GLBs, bound to shared VRAM-compressed PBR textures with strict
## neutral base (#DCC7A4 linen / #B0926A wool) + Red (#A82E2E) or Blue (#224566)
## accent separation, optional local human_melee animation pack, and full
## procedural Skeleton3D fallback.

const MALE_MODEL_PATH := "res://assets/models/survivor_male.glb"
const FEMALE_MODEL_PATH := "res://assets/models/survivor_female.glb"
const LOCAL_ANIM_PATHS := {
	"male": "res://assets/local_packs/human_melee/melee_anims_male.glb",
	"female": "res://assets/local_packs/human_melee/melee_anims_female.glb",
}
const TEX_DIR := "res://assets/textures/survivor/"

const WEAPON_MODELS := {
	"stone_axe": "res://assets/models/fp_stone_axe.glb",
	"bronze_axe": "res://assets/models/fp_bronze_axe.glb",
	"stone_pickaxe": "res://assets/models/fp_stone_pickaxe.glb",
	"bronze_pickaxe": "res://assets/models/fp_bronze_pickaxe.glb",
	"spear": "res://assets/models/fp_spear.glb",
	"bronze_spear": "res://assets/models/fp_bronze_spear.glb",
	"light_bow": "res://assets/models/fp_bow.glb",
}

const OFFHAND_MODELS := {
	"wood_shield": "res://assets/models/fp_wood_shield.glb",
	"bronze_buckler": "res://assets/models/fp_bronze_buckler.glb",
}

# Exact 3000-4000 BCE villager reference sheet palette (strict Red vs Blue separation)
const COL_RED_PRIMARY := Color(0.659, 0.180, 0.180)    # #A82E2E madder red
const COL_RED_SECONDARY := Color(0.757, 0.290, 0.212)  # #C14A36 terracotta
const COL_RED_DEEP := Color(0.502, 0.110, 0.110)       # #801C1C brick red
const COL_BLUE_PRIMARY := Color(0.133, 0.271, 0.400)   # #224566 woad blue
const COL_BLUE_SECONDARY := Color(0.220, 0.380, 0.533) # #386188 indigo blue
const COL_BLUE_DEEP := Color(0.094, 0.184, 0.267)      # #182F44 deep slate blue

var lower_body_only: bool = false
var gender: String = "male"
var active_visual_slots: Dictionary = {} # slot_name -> item_id currently shown
var using_external_anims: bool = false

var _mats: Dictionary = {}
var _model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _bones: Dictionary = {} # bone_name -> int
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _action_playing: bool = false
var _last_action_code: int = 0
var _meshes: Array[MeshInstance3D] = []
var _armor_groups: Dictionary = {} # "head_hide" -> Array[Node3D]

var weapon_socket: Node3D = null
var offhand_socket: Node3D = null
var _loaded_weapon_id: String = ""
var _loaded_offhand_id: String = ""
var _current_layer_mask: int = 1
var _current_shadow_mode: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
var _built: bool = false


static func make_shared_materials(p_gender: String = "male", p_team: int = GameConfig.TEAM_RED) -> Dictionary:
	var mats: Dictionary = {}
	mats["SurvivorSkin"] = _pbr_mat("survivor_skin", Color.WHITE, 0.70, 0.0, 0.55, Vector3(2.0, 2.0, 1.0))
	mats["VillagerLinen"] = _pbr_mat("survivor_linen", Color.WHITE, 0.90, 0.0, 0.90, Vector3(2.4, 2.4, 1.0))
	mats["VillagerWool"] = _pbr_mat("survivor_wool", Color.WHITE, 0.94, 0.0, 0.95, Vector3(2.6, 2.6, 1.0))
	mats["TeamAccentPrimary"] = _pbr_mat("survivor_accent", COL_RED_PRIMARY, 0.88, 0.0, 0.85, Vector3(2.2, 2.2, 1.0))
	mats["TeamAccentSecondary"] = _pbr_mat("survivor_accent", COL_RED_SECONDARY, 0.88, 0.0, 0.85, Vector3(2.2, 2.2, 1.0))
	mats["TeamAccentDeep"] = _pbr_mat("survivor_accent", COL_RED_DEEP, 0.88, 0.0, 0.85, Vector3(2.2, 2.2, 1.0))
	# The woven edging wraps both mirrored sleeves and the skirt lining.
	for key in ["TeamAccentPrimary", "TeamAccentDeep"]:
		mats[key].cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["SurvivorHide"] = _pbr_mat("survivor_hide", Color.WHITE, 0.88, 0.0, 0.90, Vector3(2.2, 2.2, 1.0))
	mats["SurvivorLeather"] = _pbr_mat("survivor_leather", Color.WHITE, 0.64, 0.0, 0.82, Vector3(2.4, 2.4, 1.0))
	mats["SurvivorBronze"] = _pbr_mat("survivor_bronze", Color.WHITE, 0.34, 0.82, 0.72, Vector3(2.0, 2.0, 1.0))
	mats["SurvivorBronzeDark"] = _pbr_mat("survivor_bronze", Color(0.66, 0.63, 0.59), 0.44, 0.76, 0.75, Vector3(2.0, 2.0, 1.0))
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color(0.84, 0.78, 0.66)
	bone.roughness = 0.62
	mats["SurvivorBone"] = bone
	apply_team_colors_to_mats(mats, p_team)
	return mats


static func _pbr_mat(prefix: String, tint: Color, rough: float, metal: float, norm_scale: float, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var a_path := TEX_DIR + prefix + "_albedo.png"
	var n_path := TEX_DIR + prefix + "_normal.png"
	if ResourceLoader.exists(a_path):
		m.albedo_texture = load(a_path) as Texture2D
	if ResourceLoader.exists(n_path):
		m.normal_enabled = true
		m.normal_texture = load(n_path) as Texture2D
		m.normal_scale = norm_scale
	return m


static func apply_team_colors_to_mats(mats: Dictionary, team_id: int) -> void:
	var is_blue := (team_id == GameConfig.TEAM_BLUE)
	if mats.has("TeamAccentPrimary"):
		(mats["TeamAccentPrimary"] as StandardMaterial3D).albedo_color = COL_BLUE_PRIMARY if is_blue else COL_RED_PRIMARY
	if mats.has("TeamAccentSecondary"):
		(mats["TeamAccentSecondary"] as StandardMaterial3D).albedo_color = COL_BLUE_SECONDARY if is_blue else COL_RED_SECONDARY
	if mats.has("TeamAccentDeep"):
		(mats["TeamAccentDeep"] as StandardMaterial3D).albedo_color = COL_BLUE_DEEP if is_blue else COL_RED_DEEP


static func apply_shared_materials_recursive(node: Node, mats: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi := node as MeshInstance3D
		var surf_cnt := mi.mesh.get_surface_count()
		for si in range(surf_cnt):
			var src_mat := mi.mesh.surface_get_material(si)
			if src_mat == null:
				continue
			var mname := src_mat.resource_name
			# Match exact placeholder material name emitted by Blender
			if mats.has(mname):
				mi.set_surface_override_material(si, mats[mname])
	for c in node.get_children():
		apply_shared_materials_recursive(c, mats)


func build(p_lower_body_only: bool = false, p_gender: String = "male") -> void:
	if _built:
		return
	_built = true
	lower_body_only = p_lower_body_only
	gender = "female" if p_gender.to_lower() == "female" else "male"
	_mats = make_shared_materials(gender, GameConfig.TEAM_RED)
	_armor_groups.clear()
	_meshes.clear()
	_bones.clear()

	var model_path := FEMALE_MODEL_PATH if gender == "female" else MALE_MODEL_PATH
	if not ResourceLoader.exists(model_path):
		push_error("SurvivorRig missing model: " + model_path)
		return
	var packed := load(model_path) as PackedScene
	if packed == null:
		return
	_model_root = packed.instantiate()
	# Blender exports -Y forward -> glTF +Z forward; rotate PI so character faces Godot -Z forward
	_model_root.rotation.y = PI
	add_child(_model_root)

	apply_shared_materials_recursive(_model_root, _mats)
	_skeleton = _find_skeleton(_model_root)
	if _skeleton != null:
		for bi in range(_skeleton.get_bone_count()):
			_bones[_skeleton.get_bone_name(bi)] = bi

	_collect_and_classify_meshes(_model_root)
	_setup_sockets()
	_setup_local_animations()
	set_render_layer_and_shadows(_current_layer_mask, _current_shadow_mode)
	apply_equipment({})


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _armor_key_from_mesh_name(mname: String) -> String:
	var low := mname.to_lower()
	if not low.contains("armor_"):
		return ""
	for slot in ["head", "chest", "legs", "feet", "wrists"]:
		for tier in ["hide", "leather", "bronze"]:
			if low.contains("%s_%s" % [slot, tier]):
				return "%s_%s" % [slot, tier]
	return ""


func _is_upper_body_mesh(mname: String) -> bool:
	var low := mname.to_lower()
	return low.contains("head") or low.contains("neck") or low.contains("hair") or low.contains("torso") or low.contains("arm") or low.contains("chest_") or low.contains("wrists_")


func _collect_and_classify_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		_meshes.append(mi)
		var ak := _armor_key_from_mesh_name(mi.name)
		if ak != "":
			if not _armor_groups.has(ak):
				_armor_groups[ak] = []
			(_armor_groups[ak] as Array).append(mi)
			mi.visible = false
		elif lower_body_only and _is_upper_body_mesh(mi.name):
			mi.visible = false
	for c in n.get_children():
		_collect_and_classify_meshes(c)


func _setup_sockets() -> void:
	if _skeleton == null:
		return
	if _bones.has("B-handProp.R"):
		var ba_r := BoneAttachment3D.new()
		ba_r.name = "WeaponBoneAttachment"
		ba_r.bone_name = "B-handProp.R"
		_skeleton.add_child(ba_r)
		weapon_socket = Node3D.new()
		weapon_socket.name = "WeaponSocket"
		ba_r.add_child(weapon_socket)
	if _bones.has("B-handProp.L"):
		var ba_l := BoneAttachment3D.new()
		ba_l.name = "OffhandBoneAttachment"
		ba_l.bone_name = "B-handProp.L"
		_skeleton.add_child(ba_l)
		offhand_socket = Node3D.new()
		offhand_socket.name = "OffhandSocket"
		ba_l.add_child(offhand_socket)


func _setup_local_animations() -> void:
	using_external_anims = false
	if _skeleton == null:
		return
	var anim_path: String = str(LOCAL_ANIM_PATHS.get(gender, ""))
	if anim_path == "" or not ResourceLoader.exists(anim_path):
		return
	var packed := load(anim_path) as PackedScene
	if packed == null:
		return
	var temp_inst := packed.instantiate()
	var src_ap := _find_animation_player(temp_inst)
	if src_ap == null:
		temp_inst.free()
		return

	_anim_player = AnimationPlayer.new()
	_anim_player.name = "SurvivorAnimPlayer"
	_model_root.add_child(_anim_player)
	var skel_rel_path := str(_model_root.get_path_to(_skeleton))

	var lib := AnimationLibrary.new()
	var loaded_cnt: int = 0
	for anim_name in src_ap.get_animation_list():
		var src_anim := src_ap.get_animation(anim_name)
		if src_anim == null:
			continue
		var dup := src_anim.duplicate() as Animation
		for ti in range(dup.get_track_count()):
			var tp := dup.track_get_path(ti)
			var bone_sub := tp.get_concatenated_subnames()
			if bone_sub != "":
				dup.track_set_path(ti, NodePath("%s:%s" % [skel_rel_path, bone_sub]))
		var clean_name := String(anim_name).get_slice("/", 0)
		var loops := clean_name.begins_with("Idle") or clean_name.begins_with("CombatIdle") or clean_name.begins_with("Run")
		dup.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		if not lib.has_animation(clean_name):
			lib.add_animation(clean_name, dup)
			loaded_cnt += 1
	temp_inst.free()

	if loaded_cnt > 0:
		_anim_player.add_animation_library("", lib)
		using_external_anims = true
		if _anim_player.has_animation("Idle01"):
			_anim_player.play("Idle01")
			_current_anim = "Idle01"


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var f := _find_animation_player(c)
		if f != null:
			return f
	return null


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_bone_count() -> int:
	return _skeleton.get_bone_count() if _skeleton != null else 0


func get_bone_rotation(bone_name: String) -> Quaternion:
	if _skeleton == null or not _bones.has(bone_name):
		return Quaternion.IDENTITY
	return _skeleton.get_bone_pose_rotation(_bones[bone_name])


func _set_bone_euler(bone_name: String, euler: Vector3) -> void:
	if _skeleton == null or not _bones.has(bone_name):
		return
	var idx: int = _bones[bone_name]
	var rest_q: Quaternion = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(idx, rest_q * Quaternion.from_euler(euler))


func _set_bone_hips_offset(y_off: float) -> void:
	if _skeleton == null or not _bones.has("B-hips"):
		return
	var idx: int = _bones["B-hips"]
	var rest_p: Vector3 = _skeleton.get_bone_rest(idx).origin
	_skeleton.set_bone_pose_position(idx, rest_p + Vector3(0.0, y_off, 0.0))


func set_team(team_id: int) -> void:
	if _mats.is_empty():
		_mats = make_shared_materials(gender, team_id)
	else:
		apply_team_colors_to_mats(_mats, team_id)


func _armor_tier_key(slot: String, item_id: String) -> String:
	if item_id == "":
		return ""
	if item_id.begins_with("hide_"):
		return slot + "_hide"
	elif item_id.begins_with("leather_"):
		return slot + "_leather"
	elif item_id.begins_with("bronze_"):
		return slot + "_bronze"
	return ""


func apply_equipment(equip: Dictionary) -> void:
	active_visual_slots.clear()
	for grp_key in _armor_groups.keys():
		for node in (_armor_groups[grp_key] as Array):
			node.visible = false

	for slot: String in ["head", "chest", "legs", "feet", "wrists"]:
		var item_id: String = str(equip.get(slot, ""))
		var grp: String = _armor_tier_key(slot, item_id)
		if grp != "" and _armor_groups.has(grp):
			var hide_on_fp := lower_body_only and (slot in ["head", "chest", "wrists"])
			for node in (_armor_groups[grp] as Array):
				node.visible = not hide_on_fp
			active_visual_slots[slot] = item_id

	# Keep the fitted cap clear of the sculpted locks, braid and hair pins.
	for mesh in _meshes:
		if mesh.name == &"Body_Hair":
			mesh.visible = not lower_body_only and not active_visual_slots.has("head")

	if not lower_body_only and weapon_socket != null and offhand_socket != null:
		var w_id: String = str(equip.get("weapon", ""))
		var bow_in_offhand: bool = w_id == "light_bow"
		if w_id != _loaded_weapon_id:
			_loaded_weapon_id = w_id
			_clear_children(weapon_socket)
			_clear_children(offhand_socket)
			_loaded_offhand_id = ""
			if WEAPON_MODELS.has(w_id) and ResourceLoader.exists(WEAPON_MODELS[w_id]):
				var wp := load(WEAPON_MODELS[w_id]) as PackedScene
				if wp != null:
					var wi := wp.instantiate()
					if bow_in_offhand:
						wi.scale = Vector3(0.85, 0.85, 0.85)
						wi.position = Vector3.ZERO
						wi.rotation = Vector3(0.0, PI * 0.5, 0.0)
						offhand_socket.add_child(wi)
						_loaded_offhand_id = "__bow__"
					elif w_id in ["spear", "bronze_spear"]:
						# Align spear shaft along B-handProp.R's +Y handle axis through the closed fist
						wi.scale = Vector3(0.84, 0.84, 0.84)
						wi.position = Vector3(0.0, -0.59 if w_id == "bronze_spear" else -0.10, 0.0)
						wi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
						weapon_socket.add_child(wi)
					else:
						# Grip axes & pickaxes ~13 cm up the shaft with blade facing forward
						wi.scale = Vector3(0.92, 0.92, 0.92)
						wi.position = Vector3(0.0, -0.13, 0.0)
						wi.rotation = Vector3(0.0, 0.0, 0.0)
						weapon_socket.add_child(wi)
					_apply_layer_shadow_recursive(wi, _current_layer_mask, _current_shadow_mode)
		if w_id != "" and WEAPON_MODELS.has(w_id):
			active_visual_slots["weapon"] = w_id

		var off_id: String = str(equip.get("off_hand", ""))
		if bow_in_offhand:
			off_id = ""
		if not bow_in_offhand and off_id != _loaded_offhand_id:
			_loaded_offhand_id = off_id
			_clear_children(offhand_socket)
			if OFFHAND_MODELS.has(off_id) and ResourceLoader.exists(OFFHAND_MODELS[off_id]):
				var op := load(OFFHAND_MODELS[off_id]) as PackedScene
				if op != null:
					var oi := op.instantiate()
					oi.scale = Vector3(0.78, 0.78, 0.78)
					oi.position = Vector3(0.03, 0.02, -0.05)
					oi.rotation = Vector3(0.0, PI * 0.5, 0.0)
					offhand_socket.add_child(oi)
					_apply_layer_shadow_recursive(oi, _current_layer_mask, _current_shadow_mode)
		if off_id != "" and OFFHAND_MODELS.has(off_id):
			active_visual_slots["off_hand"] = off_id

		refresh_idle_pose_for_equipment()


func refresh_idle_pose_for_equipment() -> void:
	if lower_body_only or not using_external_anims or _anim_player == null:
		return
	if _current_anim == "" or _current_anim.begins_with("Idle") or _current_anim.begins_with("CombatIdle"):
		var target := _choose_locomotion_clip(Vector3.ZERO, _loaded_weapon_id)
		if target != "" and target != _current_anim and _anim_player.has_animation(target):
			_anim_player.play(target, 0.16, 1.0)
			_current_anim = target


func _clear_children(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _choose_locomotion_clip(local_vel: Vector3, weapon_id: String) -> String:
	var horiz := Vector2(local_vel.x, local_vel.z).length()
	if horiz < 0.35:
		if weapon_id in ["spear", "bronze_spear"]:
			return "CombatIdlePolearm01" if _anim_player.has_animation("CombatIdlePolearm01") else "Idle01"
		if weapon_id != "" and weapon_id != "light_bow":
			return "CombatIdle1H01" if _anim_player.has_animation("CombatIdle1H01") else "Idle01"
		return "Idle01"
	# Godot player faces -Z: forward has negative z, right has positive x
	var ang := rad_to_deg(atan2(local_vel.x, -local_vel.z))
	if absf(ang) <= 22.5:
		return "Run01_Forward"
	elif ang > 22.5 and ang <= 67.5:
		return "Run01_ForwardRight"
	elif ang > 67.5 and ang <= 112.5:
		return "Run01_Right"
	elif ang > 112.5 and ang <= 157.5:
		return "Run01_BackwardRight"
	elif ang < -22.5 and ang >= -67.5:
		return "Run01_ForwardLeft"
	elif ang < -67.5 and ang >= -112.5:
		return "Run01_Left"
	elif ang < -112.5 and ang >= -157.5:
		return "Run01_BackwardLeft"
	return "Run01_Backward"


func update_animation(
	local_vel: Vector3,
	is_swimming: bool,
	is_dead: bool,
	action_code: int,
	action_anim: float,
	weapon_id: String
) -> bool:
	if not using_external_anims or _anim_player == null or is_swimming:
		return false
	var target := ""
	var speed := 1.0
	if is_dead:
		target = "Death01"
	elif action_anim > 0.05 and not lower_body_only:
		match action_code:
			1: target = "Attack1H01_R"
			2: target = "Attack1H01_L"
			3:
				target = "AttackPolearm01" if (weapon_id in ["spear", "bronze_spear"]) else "Attack1H01_R"
			4: target = "Attack1H01_R"
			_: target = "Attack1H01_R"
		if target != "" and _anim_player.has_animation(target) and action_code != _last_action_code:
			_anim_player.play(target, 0.08, 1.35)
			_current_anim = target
			_action_playing = true
			_last_action_code = action_code
			return true
		if _action_playing:
			return true
	else:
		_action_playing = false
		_last_action_code = 0
		target = _choose_locomotion_clip(local_vel, weapon_id)
		var horiz := Vector2(local_vel.x, local_vel.z).length()
		if target.begins_with("Run"):
			speed = clampf(horiz / 7.5, 0.75, 1.45)

	if target != "" and _anim_player.has_animation(target) and target != _current_anim:
		_anim_player.play(target, 0.16, speed)
		_current_anim = target
	elif target.begins_with("Run"):
		_anim_player.speed_scale = speed
	return true


func apply_pose(
	l_hip_x: float,
	l_knee_x: float,
	r_hip_x: float,
	r_knee_x: float,
	l_arm_rot: Vector3 = Vector3.ZERO,
	r_arm_rot: Vector3 = Vector3.ZERO,
	pelvis_y_offset: float = 0.0,
	torso_twist_y: float = 0.0
) -> void:
	if _skeleton == null:
		return
	if _anim_player != null and _anim_player.is_playing():
		_anim_player.stop()
		_current_anim = ""
		_action_playing = false
	_set_bone_hips_offset(pelvis_y_offset)
	_set_bone_euler("B-thigh.L", Vector3(l_hip_x, 0.0, 0.0))
	_set_bone_euler("B-thigh.R", Vector3(r_hip_x, 0.0, 0.0))
	_set_bone_euler("B-shin.L", Vector3(l_knee_x, 0.0, 0.0))
	_set_bone_euler("B-shin.R", Vector3(r_knee_x, 0.0, 0.0))
	_set_bone_euler("B-spine", Vector3(0.0, torso_twist_y, 0.0))
	# Bring T-pose arms down naturally (~72 deg = 1.25 rad) plus animated offsets
	_set_bone_euler("B-upperArm.L", Vector3(l_arm_rot.x, l_arm_rot.y, l_arm_rot.z - 1.15))
	_set_bone_euler("B-upperArm.R", Vector3(r_arm_rot.x, r_arm_rot.y, r_arm_rot.z + 1.15))
	_set_bone_euler("B-forearm.L", Vector3(0.18 + maxf(0.0, l_arm_rot.x) * 0.25, 0.0, 0.0))
	_set_bone_euler("B-forearm.R", Vector3(0.18 + maxf(0.0, r_arm_rot.x) * 0.25, 0.0, 0.0))


func _reset_bone_poses() -> void:
	if _skeleton != null:
		_skeleton.reset_bone_poses()


func _aim_bone_dir(bone_name: String, child_bone_name: String, skel_target_dir: Vector3, blend: float = 1.0) -> void:
	if _skeleton == null or not _bones.has(bone_name) or not _bones.has(child_bone_name):
		return
	var idx: int = _bones[bone_name]
	var cidx: int = _bones[child_bone_name]
	var parent_idx: int = _skeleton.get_bone_parent(idx)
	var parent_gbasis: Basis = _skeleton.get_bone_global_pose(parent_idx).basis if parent_idx >= 0 else Basis.IDENTITY
	var cur_gpose: Transform3D = _skeleton.get_bone_global_pose(idx)
	var child_gpose: Transform3D = _skeleton.get_bone_global_pose(cidx)
	var cur_dir: Vector3 = (child_gpose.origin - cur_gpose.origin).normalized()
	var tgt_dir: Vector3 = skel_target_dir.normalized()
	if cur_dir.length_squared() < 0.001 or tgt_dir.length_squared() < 0.001:
		return
	var arc := Quaternion(cur_dir, tgt_dir)
	var new_gbasis: Basis = (Basis(arc) * cur_gpose.basis).orthonormalized()
	var new_lq: Quaternion = (parent_gbasis.inverse() * new_gbasis).get_rotation_quaternion()
	var rest_q: Quaternion = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(idx, rest_q.slerp(new_lq, clampf(blend, 0.0, 1.0)))


func apply_villager_pose(mode: String, phase: float, blend: float = 1.0) -> void:
	if _skeleton == null:
		return
	var b: float = clampf(blend, 0.0, 1.0)
	if mode == "walk":
		if using_external_anims and _anim_player != null and _anim_player.has_animation("Run01_Forward"):
			if _current_anim != "Run01_Forward" or not _anim_player.is_playing():
				_anim_player.play("Run01_Forward", 0.20, 0.56)
				_current_anim = "Run01_Forward"
			else:
				_anim_player.speed_scale = 0.56
		else:
			var l_hx := sin(phase * 3.8) * 0.44 * b
			var r_hx := -l_hx
			var l_kx := -maxf(0.0, -cos(phase * 3.8)) * 0.52 * b
			var r_kx := -maxf(0.0, cos(phase * 3.8)) * 0.52 * b
			apply_pose(l_hx, l_kx, r_hx, r_kx, Vector3(-l_hx * 0.65, 0.0, 0.0), Vector3(-r_hx * 0.65, 0.0, 0.0), -absf(sin(phase * 3.8)) * 0.025 * b, sin(phase * 3.8) * 0.07 * b)
		return
	if mode == "idle":
		if using_external_anims and _anim_player != null and _anim_player.has_animation("Idle01"):
			if _current_anim != "Idle01" or not _anim_player.is_playing():
				_anim_player.play("Idle01", 0.25, 1.0)
				_current_anim = "Idle01"
			else:
				_anim_player.speed_scale = 1.0
		else:
			apply_pose(0.0, 0.0, 0.0, 0.0, Vector3.ZERO, Vector3.ZERO, sin(phase * 1.4) * 0.008 * b, 0.0)
		return

	if _anim_player != null and _anim_player.is_playing():
		_anim_player.stop()
		_current_anim = ""
		_action_playing = false
	_reset_bone_poses()

	if mode == "bend_over":
		# Note: skeleton space before _model_root.rotation.y=PI has +Z FORWARD, +Y UP, +X LEFT, -X RIGHT
		var tend: float = sin(phase * 3.0) * 0.14 * b
		_set_bone_hips_offset(-0.04 * b)
		_set_bone_euler("B-spine", Vector3(0.48 * b, 0.0, 0.0))
		_set_bone_euler("B-chest", Vector3(0.40 * b, 0.0, 0.0))
		_set_bone_euler("B-head", Vector3(-0.34 * b, sin(phase * 0.9) * 0.12 * b, 0.0))
		# Aim limbs directly in skeleton space (independent of Blender bone roll / Euler order)
		_aim_bone_dir("B-thigh.L", "B-shin.L", Vector3(0.04, -0.97, 0.24), b)
		_aim_bone_dir("B-thigh.R", "B-shin.R", Vector3(-0.04, -0.97, 0.24), b)
		_aim_bone_dir("B-shin.L", "B-foot.L", Vector3(0.02, -0.98, -0.18), b)
		_aim_bone_dir("B-shin.R", "B-foot.R", Vector3(-0.02, -0.98, -0.18), b)
		_aim_bone_dir("B-upperArm.L", "B-forearm.L", Vector3(0.12, -0.92, 0.36 + tend), b)
		_aim_bone_dir("B-upperArm.R", "B-forearm.R", Vector3(-0.12, -0.92, 0.36 - tend), b)
		_aim_bone_dir("B-forearm.L", "B-hand.L", Vector3(0.08, -0.78, 0.62 + tend), b)
		_aim_bone_dir("B-forearm.R", "B-hand.R", Vector3(-0.08, -0.78, 0.62 - tend), b)
	elif mode == "sit":
		# Perched on front edge of 0.44m horizontal log: thighs horizontal forward (+Z), shins vertical down (-Y)
		var breathe: float = sin(phase * 1.4) * 0.03 * b
		_set_bone_hips_offset(-0.42 * b)
		_set_bone_euler("B-spine", Vector3(0.06 * b + breathe, 0.0, 0.0))
		_set_bone_euler("B-chest", Vector3(0.05 * b, 0.0, 0.0))
		_set_bone_euler("B-head", Vector3(0.04 * b, sin(phase * 0.65) * 0.22 * b, 0.0))
		_aim_bone_dir("B-thigh.L", "B-shin.L", Vector3(0.14, -0.06, 0.99), b)
		_aim_bone_dir("B-thigh.R", "B-shin.R", Vector3(-0.14, -0.06, 0.99), b)
		_aim_bone_dir("B-shin.L", "B-foot.L", Vector3(0.02, -0.99, 0.08), b)
		_aim_bone_dir("B-shin.R", "B-foot.R", Vector3(-0.02, -0.99, 0.08), b)
		_aim_bone_dir("B-upperArm.L", "B-forearm.L", Vector3(0.16, -0.80, 0.57), b)
		_aim_bone_dir("B-upperArm.R", "B-forearm.R", Vector3(-0.16, -0.80, 0.57), b)
		_aim_bone_dir("B-forearm.L", "B-hand.L", Vector3(-0.10, -0.22, 0.97), b)
		_aim_bone_dir("B-forearm.R", "B-hand.R", Vector3(0.10, -0.22, 0.97), b)


func set_render_layer_and_shadows(layer_mask: int, shadow_mode: int) -> void:
	_current_layer_mask = layer_mask
	_current_shadow_mode = shadow_mode
	_apply_layer_shadow_recursive(self, layer_mask, shadow_mode)


func _apply_layer_shadow_recursive(node: Node, layer_mask: int, shadow_mode: int) -> void:
	if node is VisualInstance3D:
		node.layers = layer_mask
		if node is GeometryInstance3D:
			node.cast_shadow = shadow_mode
	for child in node.get_children():
		_apply_layer_shadow_recursive(child, layer_mask, shadow_mode)
