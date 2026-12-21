extends StaticBody3D
class_name GroundPickup

const MODEL_PATHS := {
	"stick": "res://assets/models/pickup_stick.glb",
	"stone": "res://assets/models/pickup_stone.glb",
	"yarrow": "res://assets/models/yarrow_plant.glb",
}

const KIND_SCALE := {
	"stick": 1.25,
	"stone": 1.25,
	"yarrow": 0.9,
}

const RESPAWN_SECONDS: float = 20.0

var pickup_uid: String = ""
var pickup_kind: String = "stick"
var resource_type: String = "wood"
var amount: int = 2
var collected: bool = false
var respawn_timer: float = 0.0

var _mesh_holder: Node3D
var _collider: CollisionShape3D
var _label: Label3D


func _ready() -> void:
	collision_layer = 4 # Layer 3 (raycastable & collectible)
	collision_mask = 0
	_build_visuals()


func setup(uid: String, kind: String, pos: Vector3, yaw: float = 0.0) -> void:
	pickup_uid = uid
	pickup_kind = kind
	resource_type = "wood" if kind == "stick" else ("yarrow" if kind == "yarrow" else "stone")
	amount = 1 if kind == "yarrow" else 2
	collected = false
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

	var model_path: String = MODEL_PATHS.get(pickup_kind, MODEL_PATHS["stick"])
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			var kind_scale: float = float(KIND_SCALE.get(pickup_kind, 1.25))
			inst.scale = Vector3(kind_scale, kind_scale, kind_scale)
			_apply_mesh_cull_distance(inst, 75.0, 12.0)
			_mesh_holder.add_child(inst)

	if not _collider:
		_collider = CollisionShape3D.new()
		add_child(_collider)
	var shape := SphereShape3D.new()
	shape.radius = 0.60
	_collider.shape = shape
	_collider.position = Vector3(0, 0.45 if pickup_kind == "yarrow" else 0.25, 0)

	if not _label:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 28
		_label.outline_size = 5
		_label.modulate = Color(0.95, 0.90, 0.65)
		_label.visibility_range_end = 24.0
		_label.visibility_range_end_margin = 4.0
		add_child(_label)
	_label.position = Vector3(0, 1.18 if pickup_kind == "yarrow" else 0.85, 0)
	if pickup_kind == "stick":
		_label.text = "Stick (+%d Wood)" % amount
	elif pickup_kind == "yarrow":
		_label.text = "Yarrow (+%d)" % amount
	else:
		_label.text = "Loose Stone (+%d Stone)" % amount
	_update_visuals()


func _process(delta: float) -> void:
	if collected and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			respawn_pickup()


func try_collect() -> Dictionary:
	if collected:
		return {"ok": false, "amount": 0, "resource": resource_type}
	collected = true
	respawn_timer = RESPAWN_SECONDS
	_update_visuals()
	return {"ok": true, "amount": amount, "resource": resource_type, "kind": pickup_kind}


func set_collected_state(is_collected: bool) -> void:
	collected = is_collected
	if collected and respawn_timer <= 0.0:
		respawn_timer = RESPAWN_SECONDS
	_update_visuals()


func respawn_pickup() -> void:
	collected = false
	respawn_timer = 0.0
	_update_visuals()


func _update_visuals() -> void:
	if _mesh_holder:
		_mesh_holder.visible = not collected
	if _collider:
		_collider.disabled = collected
	if _label:
		_label.visible = not collected


func _apply_mesh_cull_distance(node: Node, end_dist: float, margin: float) -> void:
	if node is MeshInstance3D:
		node.visibility_range_end = end_dist
		node.visibility_range_end_margin = margin
	for c in node.get_children():
		_apply_mesh_cull_distance(c, end_dist, margin)
