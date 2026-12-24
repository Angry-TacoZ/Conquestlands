class_name BaseVillage
extends Node3D

## Ambient team base village positioned behind each spawn pad.
## Uses fixed plot slots and a neutral TeamAccent material slot so models can be
## swapped per-team when a new Age is unlocked (Age 1 -> Age 5).

const AGE_MODELS: Dictionary = {
	1: {
		"round_hut": "res://assets/models/village/age1_round_hut.glb",
		"longhouse": "res://assets/models/village/age1_longhouse.glb",
		"cottage": "res://assets/models/village/age1_medium_cottage.glb",
		"stall": "res://assets/models/village/age1_market_stall.glb",
		"palisade": "res://assets/models/village/age1_palisade_wall.glb",
		"campfire": "res://assets/models/village/age1_campfire.glb",
		"drying_rack": "res://assets/models/village/age1_drying_rack.glb",
		"firewood": "res://assets/models/village/age1_firewood_pile.glb",
		"clay_pots": "res://assets/models/village/age1_clay_pots.glb",
	},
}

const TEAM_ACCENT_COLORS := {
	GameConfig.TEAM_RED: Color(0.84, 0.21, 0.18, 1.0),
	GameConfig.TEAM_BLUE: Color(0.20, 0.46, 0.88, 1.0),
}

# Approximate collision shapes [kind, size_or_radius_height, y_offset]
const COLLIDER_SPECS := {
	"round_hut": ["cyl", Vector2(2.08, 3.0), 1.5],
	"longhouse": ["box", Vector3(4.8, 3.2, 7.0), 1.6],
	"cottage": ["box", Vector3(4.4, 3.1, 5.4), 1.55],
	"stall": ["box", Vector3(3.6, 2.3, 1.6), 1.15],
	"palisade": ["box", Vector3(4.35, 3.0, 0.55), 1.5],
	"campfire": ["cyl", Vector2(0.85, 0.6), 0.3],
}

var team_id: int = GameConfig.TEAM_RED
var current_age: int = 1
var camp_center: Vector3 = Vector3.ZERO
var _height_fn: Callable = Callable()
var _props_root: Node3D = null
var _team_accent_mat: StandardMaterial3D = null
var _scene_cache: Dictionary = {}
var _fire_light: OmniLight3D = null
var _npc: VillageNpc = null


func setup(p_team_id: int, p_camp_center: Vector3, height_fn: Callable, age: int = 1) -> void:
	team_id = p_team_id
	camp_center = p_camp_center
	_height_fn = height_fn
	name = "BaseVillage_%s" % ("Red" if team_id == GameConfig.TEAM_RED else "Blue")
	set_age(age)


func set_age(age: int) -> void:
	var resolved_age: int = age if AGE_MODELS.has(age) else 1
	current_age = resolved_age
	if _props_root != null and is_instance_valid(_props_root):
		remove_child(_props_root)
		_props_root.queue_free()
	_props_root = Node3D.new()
	_props_root.name = "Age%d" % current_age
	add_child(_props_root)
	_team_accent_mat = null
	_fire_light = null
	_npc = null
	_populate_layout(AGE_MODELS[current_age])


func get_npc() -> VillageNpc:
	return _npc


func set_night_factor(night_t: float) -> void:
	if _fire_light != null and is_instance_valid(_fire_light):
		var k: float = clampf(night_t, 0.0, 1.0)
		_fire_light.light_energy = lerpf(2.4, 3.9, k)
		_fire_light.omni_range = lerpf(15.0, 21.0, k)


func get_accent_color() -> Color:
	if _team_accent_mat != null:
		return _team_accent_mat.albedo_color
	return TEAM_ACCENT_COLORS.get(team_id, Color(0.8, 0.8, 0.8, 1.0))


func get_piece_count() -> int:
	return _props_root.get_child_count() if _props_root != null else 0


func has_piece_key(key: String) -> bool:
	if _props_root == null:
		return false
	for child: Node in _props_root.get_children():
		if String(child.get_meta("village_key", "")) == key:
			return true
	return false


func get_collider_count() -> int:
	var total: int = 0
	if _props_root == null:
		return 0
	for child: Node in _props_root.get_children():
		if child.find_children("*", "StaticBody3D", true, false).size() > 0:
			total += 1
	return total


func _load_model(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path) as PackedScene
	return _scene_cache[path] as PackedScene


func _sample_height(wx: float, wz: float) -> float:
	if _height_fn.is_valid():
		return float(_height_fn.call(wx, wz))
	return camp_center.y


func _to_world(back_dist: float, right_dist: float, back_dir: float) -> Vector3:
	# Looking from spawn pad toward village: forward = (back_dir, 0, 0), right = (0, 0, back_dir)
	var wx: float = camp_center.x + back_dir * back_dist
	var wz: float = camp_center.z + back_dir * right_dist
	return Vector3(wx, _sample_height(wx, wz), wz)


func _populate_layout(model_paths: Dictionary) -> void:
	var back_dir: float = -1.0 if team_id == GameConfig.TEAM_RED else 1.0
	var pad_target := Vector3(camp_center.x, camp_center.y, camp_center.z)
	var courtyard := _to_world(17.5, 0.0, back_dir)

	# Fixed plot slots matched to the reference village mockup behind the spawn pad
	var placements: Array[Dictionary] = [
		# Left cluster: Muse's polished Round Huts
		{"key": "round_hut", "back": 18.8, "right": -11.4, "face": pad_target, "sink": 0.05},
		{"key": "round_hut", "back": 24.8, "right": -5.6, "face": courtyard, "sink": 0.06},
		# Center courtyard: Campfire + Drying Rack
		{"key": "campfire", "back": 18.0, "right": 0.0, "face": pad_target, "sink": 0.02, "light": true},
		{"key": "drying_rack", "back": 16.4, "right": -4.6, "face": Vector3(camp_center.x + back_dir * 4.0, camp_center.y, camp_center.z + back_dir * 2.0), "sink": 0.02},
		# Right cluster: Market Stall + Medium Cottage + Muse's polished Longhouse
		{"key": "stall", "back": 19.6, "right": 4.9, "face": Vector3(camp_center.x + back_dir * 5.0, camp_center.y, camp_center.z - back_dir * 2.0), "sink": 0.03},
		{"key": "cottage", "back": 25.4, "right": 5.8, "face": courtyard, "sink": 0.06},
		{"key": "longhouse", "back": 17.6, "right": 12.2, "face": Vector3(camp_center.x + back_dir * 3.0, camp_center.y, camp_center.z + back_dir * 1.5), "sink": 0.06},
		# Grounded ambient storytelling props
		{"key": "firewood", "back": 14.8, "right": 8.8, "face": pad_target, "sink": 0.02},
		{"key": "firewood", "back": 15.6, "right": -8.6, "face": courtyard, "sink": 0.02},
		{"key": "clay_pots", "back": 17.6, "right": 7.6, "face": courtyard, "sink": 0.01},
		{"key": "clay_pots", "back": 21.0, "right": -2.4, "face": pad_target, "sink": 0.01},
	]

	for spec: Dictionary in placements:
		var key: String = String(spec["key"])
		var pos: Vector3 = _to_world(float(spec["back"]), float(spec["right"]), back_dir)
		pos.y -= float(spec.get("sink", 0.0))
		var face_pt: Vector3 = spec["face"]
		var dir := Vector3(face_pt.x - pos.x, 0.0, face_pt.z - pos.z)
		var yaw: float = atan2(dir.x, dir.z) if dir.length_squared() > 0.001 else 0.0
		_spawn_piece(key, String(model_paths.get(key, "")), pos, yaw, bool(spec.get("light", false)))

	# Curved 12-segment palisade wall framing the back & sides of the village (walkways face inward)
	var arc_center_back: float = 15.0
	var arc_radius: float = 16.5
	var seg_count: int = 12
	var start_deg: float = -88.0
	var end_deg: float = 88.0
	for i in range(seg_count):
		var t: float = float(i) / float(maxi(seg_count - 1, 1))
		var ang: float = deg_to_rad(lerpf(start_deg, end_deg, t))
		var p_back: float = arc_center_back + cos(ang) * arc_radius
		var p_right: float = sin(ang) * arc_radius
		var pos: Vector3 = _to_world(p_back, p_right, back_dir)
		pos.y -= 0.06
		var c_world := _to_world(arc_center_back, 0.0, back_dir)
		# Point sharpened front (+Z) outward away from the village center
		var out_dir := Vector3(pos.x - c_world.x, 0.0, pos.z - c_world.z)
		var yaw: float = atan2(out_dir.x, out_dir.z) if out_dir.length_squared() > 0.001 else 0.0
		_spawn_piece("palisade", String(model_paths.get("palisade", "")), pos, yaw, false)

	# Ambient Red villager NPC (walk, bend over tending pots, sit perched on front of campfire log)
	if team_id == GameConfig.TEAM_RED:
		var log_pos := _to_world(15.6, 2.0, back_dir)
		var fire_pos := _to_world(18.0, 0.0, back_dir)
		var to_fire := Vector3(fire_pos.x - log_pos.x, 0.0, fire_pos.z - log_pos.z).normalized()
		var seat_pos := Vector3(log_pos.x + to_fire.x * 0.22, _sample_height(log_pos.x + to_fire.x * 0.22, log_pos.z + to_fire.z * 0.22), log_pos.z + to_fire.z * 0.22)
		var work_pos := _to_world(19.2, -1.6, back_dir)
		var work_face := _to_world(21.0, -2.4, back_dir)
		var roam_pos := _to_world(14.5, -2.0, back_dir)
		_spawn_sitting_log(log_pos, fire_pos)
		var npc := VillageNpc.new()
		npc.name = "RedVillagerNpc"
		_props_root.add_child(npc)
		npc.setup([roam_pos], seat_pos, fire_pos, work_pos, work_face, _height_fn, GameConfig.TEAM_RED, "male")
		_npc = npc


func _spawn_sitting_log(seat_pos: Vector3, face_pos: Vector3) -> void:
	var log_root := Node3D.new()
	log_root.name = "NpcSittingLog"
	log_root.position = seat_pos
	var to_fire := Vector3(face_pos.x - seat_pos.x, 0.0, face_pos.z - seat_pos.z)
	if to_fire.length_squared() > 0.001:
		# Orient cylinder length tangent to campfire so villager faces fire while seated
		log_root.rotation.y = atan2(to_fire.x, to_fire.z)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.22
	cyl.height = 1.35
	cyl.radial_segments = 16
	mi.mesh = cyl
	mi.rotation.z = PI * 0.5
	mi.position = Vector3(0.0, 0.22, 0.0)
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.90
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists("res://assets/textures/wood_bark.png"):
		mat.albedo_texture = load("res://assets/textures/wood_bark.png") as Texture2D
	if ResourceLoader.exists("res://assets/textures/wood_bark_normal.png"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/wood_bark_normal.png") as Texture2D
	mi.material_override = mat
	log_root.add_child(mi)
	_props_root.add_child(log_root)


func _spawn_piece(key: String, path: String, world_pos: Vector3, yaw: float, add_fire_light: bool) -> void:
	if path.is_empty():
		return
	var packed := _load_model(path)
	if packed == null:
		push_warning("BaseVillage: missing model %s" % path)
		return
	var wrapper := Node3D.new()
	wrapper.name = "%s_%d" % [key, _props_root.get_child_count()]
	wrapper.set_meta("village_key", key)
	wrapper.position = world_pos
	wrapper.rotation = Vector3(0.0, yaw, 0.0)
	_props_root.add_child(wrapper)

	var inst := packed.instantiate()
	wrapper.add_child(inst)
	_apply_team_tint(inst)
	_add_collider(wrapper, key)

	if add_fire_light:
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 1.35, 0.0)
		light.light_color = Color(1.0, 0.62, 0.28)
		light.light_energy = 2.4
		light.omni_range = 15.0
		light.omni_attenuation = 1.2
		wrapper.add_child(light)
		_fire_light = light


func _apply_team_tint(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for si in range(node.mesh.get_surface_count()):
			var mat := node.get_active_material(si) as BaseMaterial3D
			if mat == null:
				continue
			if mat.resource_name.contains("TeamAccent"):
				if _team_accent_mat == null:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup != null:
						dup.albedo_color = TEAM_ACCENT_COLORS.get(team_id, Color(0.84, 0.21, 0.18, 1.0))
						dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
						_team_accent_mat = dup
				if _team_accent_mat != null:
					node.set_surface_override_material(si, _team_accent_mat)
	for child: Node in node.get_children():
		_apply_team_tint(child)


func _add_collider(parent: Node3D, key: String) -> void:
	if not COLLIDER_SPECS.has(key):
		return
	var spec: Array = COLLIDER_SPECS[key]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	if String(spec[0]) == "cyl":
		var params: Vector2 = spec[1]
		var cyl := CylinderShape3D.new()
		cyl.radius = params.x
		cyl.height = params.y
		col.shape = cyl
	else:
		var box := BoxShape3D.new()
		box.size = spec[1]
		col.shape = box
	col.position = Vector3(0.0, float(spec[2]), 0.0)
	body.add_child(col)
	parent.add_child(body)
