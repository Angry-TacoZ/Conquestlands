extends StaticBody3D
class_name Structure

var struct_uid: String = ""
var struct_type: String = "wood_palisade"
var owner_team: int = GameConfig.TEAM_RED
var hp: int = 180
var max_hp: int = 180
var linked_node_id: String = ""

var _hp_label: Label3D
var _team_marker: MeshInstance3D


func _ready() -> void:
	collision_layer = 8 # Layer 4
	collision_mask = 0
	_build_visuals()


func setup(uid: String, s_type: String, team: int, pos: Vector3, yaw: float, node_id: String, bonus_hp: int = 0) -> void:
	struct_uid = uid
	struct_type = s_type
	owner_team = team
	linked_node_id = node_id
	var stats := TechTree.get_structure_stats(s_type)
	max_hp = int(stats.get("max_hp", 180)) + maxi(0, bonus_hp)
	hp = max_hp
	position = pos
	rotation.y = yaw
	if is_inside_tree():
		_build_visuals()


func _build_visuals() -> void:
	for child in get_children():
		child.queue_free()

	var stats := TechTree.get_structure_stats(struct_type)
	var model_path: String = str(stats.get("model", "res://assets/models/wall_wood.glb"))
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			add_child(packed.instantiate())

	var size: Vector3 = stats.get("size", Vector3(3.2, 2.8, 0.65))
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = Vector3(0, size.y * 0.5, 0)
	add_child(col)

	# Small team banner strip at top so ownership is unmistakable
	_team_marker = MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(0.7, 0.16, 0.25)
	_team_marker.mesh = strip
	_team_marker.position = Vector3(0, size.y + 0.18, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GameConfig.get_team_color(owner_team)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 0.8
	_team_marker.material_override = mat
	add_child(_team_marker)

	_hp_label = Label3D.new()
	_hp_label.position = Vector3(0, size.y + 0.55, 0)
	_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_label.font_size = 32
	_hp_label.outline_size = 6
	add_child(_hp_label)
	_refresh_hp_label()


func apply_damage(amount: int) -> bool:
	hp = maxi(0, hp - amount)
	_refresh_hp_label()
	return hp == 0


func set_hp_value(new_hp: int) -> void:
	hp = clampi(new_hp, 0, max_hp)
	_refresh_hp_label()


func _refresh_hp_label() -> void:
	if not _hp_label:
		return
	if hp < max_hp:
		_hp_label.visible = true
		_hp_label.text = "%d / %d HP" % [hp, max_hp]
		_hp_label.modulate = Color(1.0, 0.72, 0.35)
	else:
		_hp_label.visible = false
