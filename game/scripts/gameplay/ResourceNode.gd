extends StaticBody3D
class_name ResourceNode

const MODEL_PATHS := {
	"wood": "res://assets/models/tree_node.glb",
	"bush": "res://assets/models/clutter_bush.glb",
	"stone": "res://assets/models/stone_node.glb",
	"copper": "res://assets/models/copper_node.glb",
	"tin": "res://assets/models/tin_node.glb",
	"hide": "res://assets/models/hide_cache.glb",
}

const NODE_MAX_HP := {
	"wood": 60,
	"bush": 30,
	"stone": 75,
	"copper": 90,
	"tin": 90,
	"hide": 50,
}

const RESPAWN_SECONDS: float = 35.0

var node_uid: String = ""
var resource_type: String = "wood"
var hp: int = 60
var max_hp: int = 60
var depleted: bool = false
var respawn_timer: float = 0.0

var _mesh_holder: Node3D
var _collider: CollisionShape3D
var _label: Label3D


func _ready() -> void:
	collision_layer = 4 # Layer 3
	collision_mask = 0
	_build_visuals()


func setup(uid: String, r_type: String, pos: Vector3, yaw: float = 0.0) -> void:
	node_uid = uid
	resource_type = r_type
	max_hp = int(NODE_MAX_HP.get(r_type, 60))
	hp = max_hp
	depleted = false
	respawn_timer = 0.0
	position = pos
	rotation.y = yaw
	if is_inside_tree():
		_build_visuals()


func _build_visuals() -> void:
	if _mesh_holder:
		_mesh_holder.queue_free()
	_mesh_holder = Node3D.new()
	add_child(_mesh_holder)

	var model_path: String = MODEL_PATHS.get(resource_type, MODEL_PATHS["stone"])
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			if resource_type == "bush":
				inst.scale = Vector3(1.35, 1.35, 1.35)
			_mesh_holder.add_child(inst)

	if not _collider:
		_collider = CollisionShape3D.new()
		add_child(_collider)
	var shape := CylinderShape3D.new()
	if resource_type == "wood":
		shape.radius = 0.85
		shape.height = 4.5
		_collider.position = Vector3(0, 2.25, 0)
	elif resource_type == "bush":
		shape.radius = 0.90
		shape.height = 1.25
		_collider.position = Vector3(0, 0.625, 0)
	elif resource_type == "hide":
		shape.radius = 1.0
		shape.height = 1.5
		_collider.position = Vector3(0, 0.75, 0)
	else:
		shape.radius = 1.35
		shape.height = 1.6
		_collider.position = Vector3(0, 0.8, 0)
	_collider.shape = shape

	if not _label:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 36
		_label.outline_size = 6
		_label.modulate = Color(0.95, 0.95, 0.88)
		add_child(_label)
	_label.position = Vector3(0, 3.2 if resource_type == "wood" else (1.7 if resource_type == "bush" else 2.4), 0)
	_label.text = "Bush (Wood)" if resource_type == "bush" else GameConfig.RESOURCE_LABELS.get(resource_type, resource_type.capitalize())
	_update_depleted_visuals()


func _process(delta: float) -> void:
	if depleted and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			respawn_node()


func apply_harvest(damage: int, tool_tier: int = 1) -> Dictionary:
	if depleted:
		return {"amount": 0, "depleted": true}
	hp = maxi(0, hp - damage)
	var yield_resource: String = "wood" if resource_type == "bush" else resource_type
	var base_yield: int = 2
	if resource_type in ["stone", "copper", "tin"] and tool_tier >= 2:
		base_yield = 4
	elif resource_type in ["wood", "bush"] and tool_tier >= 2:
		base_yield = 3
	var bonus: int = (1 if resource_type == "bush" else 2) if hp == 0 else 0
	var total_yield: int = base_yield + bonus
	if hp == 0:
		depleted = true
		respawn_timer = RESPAWN_SECONDS
	_update_depleted_visuals()
	return {"amount": total_yield, "depleted": depleted, "resource": yield_resource}


func set_depleted_state(is_depleted: bool, new_hp: int) -> void:
	depleted = is_depleted
	hp = new_hp
	if depleted and respawn_timer <= 0.0:
		respawn_timer = RESPAWN_SECONDS
	_update_depleted_visuals()


func respawn_node() -> void:
	depleted = false
	hp = max_hp
	respawn_timer = 0.0
	_update_depleted_visuals()


func _update_depleted_visuals() -> void:
	if _mesh_holder:
		_mesh_holder.visible = not depleted
	if _collider:
		_collider.disabled = depleted
	if _label:
		_label.visible = not depleted
