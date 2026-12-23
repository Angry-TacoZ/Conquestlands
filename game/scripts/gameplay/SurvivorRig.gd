extends Node3D
class_name SurvivorRig

const WEAPON_MODELS := {
	"stone_sickle": "res://assets/models/fp_stone_sickle.glb",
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

var lower_body_only: bool = false
var active_visual_slots: Dictionary = {} # slot_name -> item_id currently shown on 3D rig

var _mats: Dictionary = {}
var _team_mat: StandardMaterial3D = null

var pelvis_pivot: Node3D = null
var torso_pivot: Node3D = null
var head_pivot: Node3D = null
var left_hip: Node3D = null
var left_knee: Node3D = null
var right_hip: Node3D = null
var right_knee: Node3D = null
var left_shoulder: Node3D = null
var right_shoulder: Node3D = null
var weapon_socket: Node3D = null
var offhand_socket: Node3D = null

var _armor_groups: Dictionary = {} # "head_hide" -> Array[Node3D], etc.
var _loaded_weapon_id: String = ""
var _loaded_offhand_id: String = ""
var _current_layer_mask: int = 1
var _current_shadow_mode: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
var _built: bool = false


func _make_mat(col: Color, rough: float = 0.85, metal: float = 0.0, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emissive:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.72
	return m


func _init_materials() -> void:
	if not _mats.is_empty():
		return
	_team_mat = _make_mat(GameConfig.get_team_color(GameConfig.TEAM_RED), 0.55, 0.0, true)
	_mats = {
		"skin": _make_mat(Color(0.84, 0.67, 0.54), 0.78),
		"cloth": _make_mat(Color(0.38, 0.42, 0.46), 0.90),
		"cloth_dark": _make_mat(Color(0.24, 0.27, 0.31), 0.92),
		"hair": _make_mat(Color(0.20, 0.14, 0.10), 0.88),
		"boot_base": _make_mat(Color(0.26, 0.21, 0.17), 0.88),
		"belt_dark": _make_mat(Color(0.20, 0.14, 0.10), 0.80),
		"hide": _make_mat(Color(0.62, 0.45, 0.27), 0.86),
		"hide_trim": _make_mat(Color(0.76, 0.62, 0.44), 0.90),
		"leather": _make_mat(Color(0.34, 0.21, 0.12), 0.72),
		"leather_strap": _make_mat(Color(0.48, 0.31, 0.18), 0.68),
		"bronze": _make_mat(Color(0.78, 0.56, 0.25), 0.34, 0.75),
		"bronze_dark": _make_mat(Color(0.56, 0.39, 0.18), 0.42, 0.68),
		"team": _team_mat,
	}


func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, grp_key: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.layers = _current_layer_mask
	mi.cast_shadow = _current_shadow_mode
	parent.add_child(mi)
	if grp_key != "":
		if not _armor_groups.has(grp_key):
			_armor_groups[grp_key] = []
		(_armor_groups[grp_key] as Array).append(mi)
		mi.visible = false
	return mi


func _make_box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


func _make_cyl(top_r: float, bot_r: float, h: float, segs: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = segs
	return c


func _make_sph(r: float, h: float = -1.0, segs: int = 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h if h > 0.0 else r * 2.0
	s.radial_segments = segs
	s.rings = 6
	return s


func build(p_lower_body_only: bool = false) -> void:
	if _built:
		return
	_built = true
	lower_body_only = p_lower_body_only
	_init_materials()
	_armor_groups.clear()

	# Pelvis pivot (feet sit cleanly at y=0, facing -Z forward)
	pelvis_pivot = Node3D.new()
	pelvis_pivot.name = "PelvisPivot"
	pelvis_pivot.position = Vector3(0.0, 0.80, 0.0)
	add_child(pelvis_pivot)

	# Base waist shorts/tunic skirt & belt (skip chunky waist-box in first-person look-down legs so both feet stay clear)
	if not lower_body_only:
		_add_part(pelvis_pivot, _make_cyl(0.205, 0.225, 0.22, 12), _mats["cloth_dark"], Vector3(0.0, 0.02, 0.0))
		_add_part(pelvis_pivot, _make_box(Vector3(0.45, 0.075, 0.27)), _mats["belt_dark"], Vector3(0.0, 0.11, 0.0))
		_add_part(pelvis_pivot, _make_box(Vector3(0.095, 0.085, 0.05)), _mats["bronze"], Vector3(0.0, 0.11, -0.135))
		# Waist skirt overlays for Hide / Leather / Bronze legs
		_add_part(pelvis_pivot, _make_cyl(0.22, 0.25, 0.24, 12), _mats["hide"], Vector3(0.0, 0.01, 0.0), Vector3.ZERO, "legs_hide")
		_add_part(pelvis_pivot, _make_cyl(0.218, 0.24, 0.22, 12), _mats["leather"], Vector3(0.0, 0.02, 0.0), Vector3.ZERO, "legs_leather")
		_add_part(pelvis_pivot, _make_box(Vector3(0.47, 0.18, 0.295)), _mats["bronze_dark"], Vector3(0.0, 0.01, 0.0), Vector3.ZERO, "legs_bronze")

	# Articulated Legs (facing -Z forward: +rot_x swings hip FORWARD, -rot_x bends knee BACKWARD)
	left_hip = _build_leg(-0.125, "Left")
	right_hip = _build_leg(0.125, "Right")

	if lower_body_only:
		# FP look-down pelvis bridge: waist + abdomen connect thigh tops to torso mass
		_add_part(pelvis_pivot, _make_cyl(0.205, 0.225, 0.24, 12), _mats["cloth_dark"], Vector3(0.0, 0.03, 0.0))
		_add_part(pelvis_pivot, _make_cyl(0.22, 0.25, 0.20, 12), _mats["hide"], Vector3(0.0, 0.02, 0.0), Vector3.ZERO, "legs_hide")
		_add_part(pelvis_pivot, _make_cyl(0.218, 0.24, 0.22, 12), _mats["leather"], Vector3(0.0, 0.03, 0.0), Vector3.ZERO, "legs_leather")
		_add_part(pelvis_pivot, _make_box(Vector3(0.47, 0.18, 0.295)), _mats["bronze_dark"], Vector3(0.0, 0.01, 0.0), Vector3.ZERO, "legs_bronze")
		var fp_pelvis := _add_part(pelvis_pivot, _make_box(Vector3(0.34, 0.22, 0.23)), _mats["cloth"], Vector3(0.0, 0.20, 0.01), Vector3(0.12, 0.0, 0.0))
		fp_pelvis.name = "FPPelvis"
		return

	# Upper body / Torso pivot
	torso_pivot = Node3D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = Vector3(0.0, 0.12, 0.0) # y=0.92 world
	pelvis_pivot.add_child(torso_pivot)

	# Base cloth torso + backpack + team sash on back (+Z)
	_add_part(torso_pivot, _make_box(Vector3(0.41, 0.46, 0.24)), _mats["cloth"], Vector3(0.0, 0.24, 0.0))
	_add_part(torso_pivot, _make_box(Vector3(0.065, 0.47, 0.255)), _mats["belt_dark"], Vector3(0.0, 0.24, 0.0), Vector3(0.0, 0.0, 0.45))
	_add_part(torso_pivot, _make_box(Vector3(0.28, 0.30, 0.045)), _mats["team"], Vector3(0.0, 0.14, 0.15))
	_add_part(torso_pivot, _make_box(Vector3(0.28, 0.32, 0.13)), _mats["belt_dark"], Vector3(0.0, 0.26, 0.175))
	_add_part(torso_pivot, _make_cyl(0.068, 0.068, 0.34, 10), _mats["hide"], Vector3(0.0, 0.44, 0.19), Vector3(0.0, 0.0, PI * 0.5))

	# Chest Armor Overlays (Hide / Leather / Bronze)
	_add_part(torso_pivot, _make_box(Vector3(0.45, 0.44, 0.275)), _mats["hide"], Vector3(0.0, 0.24, 0.0), Vector3.ZERO, "chest_hide")
	_add_part(torso_pivot, _make_box(Vector3(0.47, 0.08, 0.295)), _mats["hide_trim"], Vector3(0.0, 0.42, 0.0), Vector3.ZERO, "chest_hide")
	_add_part(torso_pivot, _make_box(Vector3(0.455, 0.45, 0.28)), _mats["leather"], Vector3(0.0, 0.245, 0.0), Vector3.ZERO, "chest_leather")
	_add_part(torso_pivot, _make_box(Vector3(0.47, 0.09, 0.295)), _mats["leather_strap"], Vector3(0.0, 0.28, 0.0), Vector3.ZERO, "chest_leather")
	_add_part(torso_pivot, _make_box(Vector3(0.47, 0.45, 0.295)), _mats["bronze"], Vector3(0.0, 0.25, 0.0), Vector3.ZERO, "chest_bronze")
	_add_part(torso_pivot, _make_box(Vector3(0.14, 0.30, 0.315)), _mats["bronze_dark"], Vector3(0.0, 0.25, -0.01), Vector3.ZERO, "chest_bronze")
	for sx: float in [-0.27, 0.27]:
		_add_part(torso_pivot, _make_sph(0.115, 0.145), _mats["bronze"], Vector3(sx, 0.43, 0.0), Vector3.ZERO, "chest_bronze")
		_add_part(torso_pivot, _make_sph(0.105, 0.13), _mats["leather"], Vector3(sx, 0.42, 0.0), Vector3.ZERO, "chest_leather")

	# Head Pivot
	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.47, 0.0) # y=1.39 world
	torso_pivot.add_child(head_pivot)

	_add_part(head_pivot, _make_cyl(0.062, 0.072, 0.12, 10), _mats["skin"], Vector3(0.0, 0.05, 0.0))
	_add_part(head_pivot, _make_box(Vector3(0.23, 0.25, 0.235)), _mats["skin"], Vector3(0.0, 0.21, 0.0))
	# Simple readable eyes & brow facing -Z
	_add_part(head_pivot, _make_box(Vector3(0.042, 0.028, 0.02)), _mats["hair"], Vector3(-0.055, 0.225, -0.115))
	_add_part(head_pivot, _make_box(Vector3(0.042, 0.028, 0.02)), _mats["hair"], Vector3(0.055, 0.225, -0.115))
	_add_part(head_pivot, _make_box(Vector3(0.245, 0.10, 0.255)), _mats["hair"], Vector3(0.0, 0.31, 0.01))
	_add_part(head_pivot, _make_box(Vector3(0.248, 0.05, 0.255)), _mats["team"], Vector3(0.0, 0.275, -0.005))

	# Head Armor Overlays (Hide Hood / Leather Cap / Bronze Helm)
	_add_part(head_pivot, _make_box(Vector3(0.275, 0.18, 0.28)), _mats["hide"], Vector3(0.0, 0.295, 0.018), Vector3.ZERO, "head_hide")
	_add_part(head_pivot, _make_box(Vector3(0.285, 0.065, 0.29)), _mats["hide_trim"], Vector3(0.0, 0.245, -0.01), Vector3.ZERO, "head_hide")
	_add_part(head_pivot, _make_box(Vector3(0.27, 0.16, 0.275)), _mats["leather"], Vector3(0.0, 0.30, 0.005), Vector3.ZERO, "head_leather")
	_add_part(head_pivot, _make_box(Vector3(0.24, 0.04, 0.10)), _mats["leather_strap"], Vector3(0.0, 0.25, -0.13), Vector3(0.22, 0.0, 0.0), "head_leather")
	_add_part(head_pivot, _make_box(Vector3(0.275, 0.21, 0.28)), _mats["bronze"], Vector3(0.0, 0.285, 0.005), Vector3.ZERO, "head_bronze")
	_add_part(head_pivot, _make_box(Vector3(0.045, 0.15, 0.045)), _mats["bronze_dark"], Vector3(0.0, 0.215, -0.135), Vector3.ZERO, "head_bronze")
	_add_part(head_pivot, _make_box(Vector3(0.042, 0.085, 0.26)), _mats["team"], Vector3(0.0, 0.41, 0.01), Vector3.ZERO, "head_bronze")

	# Articulated Arms (shoulders -> upper arm -> forearm -> bracers -> fist)
	left_shoulder = _build_arm(-0.285, "Left", true)
	right_shoulder = _build_arm(0.285, "Right", false)

	apply_equipment({})


func _build_leg(side_x: float, side_name: String) -> Node3D:
	var hip := Node3D.new()
	hip.name = side_name + "Hip"
	hip.position = Vector3(side_x, -0.02, 0.0) # y=0.78 world
	pelvis_pivot.add_child(hip)

	# Thigh
	_add_part(hip, _make_cyl(0.095, 0.080, 0.36, 10), _mats["cloth"], Vector3(0.0, -0.18, 0.0))
	_add_part(hip, _make_cyl(0.106, 0.091, 0.32, 10), _mats["hide"], Vector3(0.0, -0.17, 0.0), Vector3.ZERO, "legs_hide")
	_add_part(hip, _make_cyl(0.105, 0.090, 0.33, 10), _mats["leather"], Vector3(0.0, -0.17, 0.0), Vector3.ZERO, "legs_leather")
	_add_part(hip, _make_cyl(0.108, 0.094, 0.32, 10), _mats["bronze"], Vector3(0.0, -0.17, 0.0), Vector3.ZERO, "legs_bronze")

	# Knee pivot
	var knee := Node3D.new()
	knee.name = side_name + "Knee"
	knee.position = Vector3(0.0, -0.36, 0.0) # y=0.42 world
	hip.add_child(knee)

	if side_name == "Left":
		left_knee = knee
	else:
		right_knee = knee

	# Shin + Greave armor overlays
	_add_part(knee, _make_cyl(0.078, 0.068, 0.30, 10), _mats["cloth"], Vector3(0.0, -0.15, 0.0))
	_add_part(knee, _make_cyl(0.088, 0.078, 0.25, 10), _mats["hide"], Vector3(0.0, -0.13, 0.0), Vector3.ZERO, "legs_hide")
	_add_part(knee, _make_cyl(0.087, 0.077, 0.26, 10), _mats["leather"], Vector3(0.0, -0.13, 0.0), Vector3.ZERO, "legs_leather")
	_add_part(knee, _make_cyl(0.092, 0.082, 0.27, 10), _mats["bronze"], Vector3(0.0, -0.14, -0.008), Vector3.ZERO, "legs_bronze")

	# Base boot + cuff (toe extends forward toward -Z, bottom sits cleanly at y=0)
	_add_part(knee, _make_cyl(0.078, 0.072, 0.14, 10), _mats["boot_base"], Vector3(0.0, -0.31, 0.0))
	_add_part(knee, _make_box(Vector3(0.13, 0.085, 0.24)), _mats["boot_base"], Vector3(0.0, -0.377, -0.045))

	# Foot Armor Overlays (Hide / Leather / Bronze Sabatons)
	_add_part(knee, _make_cyl(0.092, 0.086, 0.16, 10), _mats["hide"], Vector3(0.0, -0.30, 0.0), Vector3.ZERO, "feet_hide")
	_add_part(knee, _make_cyl(0.096, 0.090, 0.055, 10), _mats["hide_trim"], Vector3(0.0, -0.23, 0.0), Vector3.ZERO, "feet_hide")
	_add_part(knee, _make_box(Vector3(0.145, 0.098, 0.26)), _mats["hide"], Vector3(0.0, -0.372, -0.048), Vector3.ZERO, "feet_hide")

	_add_part(knee, _make_cyl(0.091, 0.085, 0.17, 10), _mats["leather"], Vector3(0.0, -0.30, 0.0), Vector3.ZERO, "feet_leather")
	_add_part(knee, _make_box(Vector3(0.145, 0.098, 0.265)), _mats["leather"], Vector3(0.0, -0.372, -0.050), Vector3.ZERO, "feet_leather")

	_add_part(knee, _make_cyl(0.095, 0.088, 0.18, 10), _mats["bronze"], Vector3(0.0, -0.295, -0.004), Vector3.ZERO, "feet_bronze")
	_add_part(knee, _make_box(Vector3(0.155, 0.105, 0.28)), _mats["bronze"], Vector3(0.0, -0.368, -0.055), Vector3.ZERO, "feet_bronze")

	return hip


func _build_arm(side_x: float, side_name: String, is_left: bool) -> Node3D:
	var shoulder := Node3D.new()
	shoulder.name = side_name + "Shoulder"
	shoulder.position = Vector3(side_x, 0.41, 0.0)
	torso_pivot.add_child(shoulder)

	_add_part(shoulder, _make_sph(0.072), _mats["skin"], Vector3(0.0, 0.0, 0.0))
	_add_part(shoulder, _make_cyl(0.068, 0.060, 0.27, 10), _mats["skin"], Vector3(0.0, -0.14, 0.0))
	_add_part(shoulder, _make_cyl(0.058, 0.048, 0.25, 10), _mats["skin"], Vector3(0.0, -0.36, -0.03), Vector3(0.24, 0.0, 0.0))
	_add_part(shoulder, _make_sph(0.062, 0.065), _mats["skin"], Vector3(0.0, -0.49, -0.065))
	for fi in range(4):
		var fx: float = -0.033 + float(fi) * 0.022
		_add_part(shoulder, _make_box(Vector3(0.019, 0.058, 0.023)), _mats["skin"], Vector3(fx, -0.545, -0.082), Vector3(-0.85, 0.0, 0.0))
		_add_part(shoulder, _make_box(Vector3(0.017, 0.046, 0.020)), _mats["skin"], Vector3(fx, -0.578, -0.104), Vector3(-1.65, 0.0, 0.0))
	var thumb_x: float = 0.052 if is_left else -0.052
	_add_part(shoulder, _make_box(Vector3(0.022, 0.060, 0.024)), _mats["skin"], Vector3(thumb_x, -0.52, -0.08), Vector3(-0.7, 0.0, 0.35 * (1.0 if is_left else -1.0)))

	# Wrist bracer overlays
	_add_part(shoulder, _make_cyl(0.070, 0.060, 0.17, 10), _mats["hide"], Vector3(0.0, -0.38, -0.035), Vector3(0.24, 0.0, 0.0), "wrists_hide")
	_add_part(shoulder, _make_cyl(0.071, 0.061, 0.18, 10), _mats["leather"], Vector3(0.0, -0.38, -0.035), Vector3(0.24, 0.0, 0.0), "wrists_leather")
	_add_part(shoulder, _make_cyl(0.074, 0.063, 0.19, 10), _mats["bronze"], Vector3(0.0, -0.38, -0.035), Vector3(0.24, 0.0, 0.0), "wrists_bronze")

	if is_left:
		offhand_socket = Node3D.new()
		offhand_socket.name = "OffhandSocket"
		offhand_socket.position = Vector3(-0.08, -0.37, -0.05)
		offhand_socket.rotation = Vector3(0.0, PI * 0.5, 0.0)
		shoulder.add_child(offhand_socket)
	else:
		weapon_socket = Node3D.new()
		weapon_socket.name = "WeaponSocket"
		weapon_socket.position = Vector3(0.03, -0.47, -0.09)
		weapon_socket.rotation = Vector3(-0.35, 0.0, 0.0)
		shoulder.add_child(weapon_socket)

	return shoulder


func set_team(team_id: int) -> void:
	_init_materials()
	if _team_mat != null:
		var col: Color = GameConfig.get_team_color(team_id)
		_team_mat.albedo_color = col
		_team_mat.emission = col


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
			for node in (_armor_groups[grp] as Array):
				node.visible = true
			active_visual_slots[slot] = item_id

	if not lower_body_only:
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
						wi.position = Vector3(-0.07, -0.12, -0.08)
						wi.rotation = Vector3(-1.30, -PI * 0.5, 0.0)
						offhand_socket.add_child(wi)
						_loaded_offhand_id = "__bow__"
					elif w_id in ["spear", "bronze_spear"]:
						wi.scale = Vector3(0.84, 0.84, 0.84)
						wi.position = Vector3(0.0, 0.14, -0.05)
						wi.rotation = Vector3(1.32, 0.0, 0.0)
						weapon_socket.add_child(wi)
					else:
						wi.scale = Vector3(0.92, 0.92, 0.92)
						weapon_socket.add_child(wi)
					_apply_layer_shadow_recursive(wi, _current_layer_mask, _current_shadow_mode)
		if w_id != "" and WEAPON_MODELS.has(w_id):
			active_visual_slots["weapon"] = w_id

		var off_id: String = str(equip.get("off_hand", ""))
		if bow_in_offhand:
			off_id = "" # Bow owns the left hand; shield visuals suppressed while bow is equipped
		if not bow_in_offhand and off_id != _loaded_offhand_id:
			_loaded_offhand_id = off_id
			_clear_children(offhand_socket)
			if OFFHAND_MODELS.has(off_id) and ResourceLoader.exists(OFFHAND_MODELS[off_id]):
				var op := load(OFFHAND_MODELS[off_id]) as PackedScene
				if op != null:
					var oi := op.instantiate()
					oi.scale = Vector3(0.78, 0.78, 0.78)
					offhand_socket.add_child(oi)
					_apply_layer_shadow_recursive(oi, _current_layer_mask, _current_shadow_mode)
		if off_id != "" and OFFHAND_MODELS.has(off_id):
			active_visual_slots["off_hand"] = off_id


func _clear_children(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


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
	if pelvis_pivot != null:
		pelvis_pivot.position.y = 0.80 + pelvis_y_offset
	if left_hip != null:
		left_hip.rotation.x = l_hip_x
	if left_knee != null:
		left_knee.rotation.x = l_knee_x
	if right_hip != null:
		right_hip.rotation.x = r_hip_x
	if right_knee != null:
		right_knee.rotation.x = r_knee_x
	if torso_pivot != null:
		torso_pivot.rotation.y = torso_twist_y
	if left_shoulder != null:
		left_shoulder.rotation = l_arm_rot
	if right_shoulder != null:
		right_shoulder.rotation = r_arm_rot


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
