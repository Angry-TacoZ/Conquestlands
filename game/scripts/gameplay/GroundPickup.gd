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
	"yarrow": 1.4,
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
var _world_ref = null


func _ready() -> void:
	collision_layer = 4 # Layer 3 (raycastable & collectible)
	collision_mask = 0
	if get_parent() != null and get_parent().get_parent() != null:
		_world_ref = get_parent().get_parent()
	_build_visuals()
	# Label visibility is pushed by the local player's aim changes (O(1)
	# notifications); _process only ticks while collected (respawn timer).
	set_process(false)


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
			# Yarrow is a plant you scan for from a distance: its white
			# flower heads must render far beyond the 75 m pickup cull.
			# (Its import also disables auto-LOD generation, which was
			# collapsing the tiny petal meshes at range.)
			var vis_end: float = 260.0 if pickup_kind == "yarrow" else 75.0
			var vis_margin: float = 40.0 if pickup_kind == "yarrow" else 12.0
			_apply_mesh_cull_distance(inst, vis_end, vis_margin)
			_mesh_holder.add_child(inst)

	if not _collider:
		_collider = CollisionShape3D.new()
		add_child(_collider)
	var shape := SphereShape3D.new()
	shape.radius = 0.70 if pickup_kind == "yarrow" else 0.60
	_collider.shape = shape
	_collider.position = Vector3(0, 0.65 if pickup_kind == "yarrow" else 0.25, 0)

	if not _label:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 28
		_label.outline_size = 5
		_label.modulate = Color(0.95, 0.90, 0.65)
		# No renderer distance cutoff: the fade margin would shrink the
		# label approaching 10 m even when the aim gate wants it shown.
		# The 10 m limit is enforced by _is_label_wanted() instead.
		_label.visibility_range_end = 0.0
		_label.visibility_range_end_margin = 0.0
		add_child(_label)
	_label.position = Vector3(0, 1.55 if pickup_kind == "yarrow" else 0.85, 0)
	_label.text = get_label_text()
	_update_visuals()


func get_label_text() -> String:
	if pickup_kind == "stick":
		return "Stick (+%d Wood)" % amount
	if pickup_kind == "yarrow":
		return "Yarrow (+%d)" % amount
	return "Loose Stone (+%d Stone)" % amount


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
	set_process(true)
	_update_visuals()
	return {"ok": true, "amount": amount, "resource": resource_type, "kind": pickup_kind}


func set_collected_state(is_collected: bool) -> void:
	collected = is_collected
	if collected and respawn_timer <= 0.0:
		respawn_timer = RESPAWN_SECONDS
	set_process(collected)
	_update_visuals()


func respawn_pickup() -> void:
	collected = false
	respawn_timer = 0.0
	set_process(false)
	_update_visuals()


func _update_visuals() -> void:
	if _mesh_holder:
		_mesh_holder.visible = not collected
	if _collider:
		_collider.disabled = collected
	if _label:
		_update_label_visibility()


func _get_local_player() -> Node:
	if _world_ref != null and is_instance_valid(_world_ref) and "local_player" in _world_ref:
		return _world_ref.get("local_player")
	var scene = get_tree().current_scene
	if scene != null and "local_player" in scene:
		_world_ref = scene
		return scene.get("local_player")
	return null


func _is_label_wanted() -> bool:
	# Resource labels show only within 10 m with the reticle on them.
	if collected:
		return false
	var lp = _get_local_player()
	if lp == null:
		return false
	if global_position.distance_to(lp.global_position) > 10.0:
		return false
	return lp.get("aimed_resource") == self


func _update_label_visibility() -> void:
	if _label != null:
		_label.visible = _is_label_wanted()


func _apply_mesh_cull_distance(node: Node, end_dist: float, margin: float) -> void:
	if node is MeshInstance3D:
		node.visibility_range_end = end_dist
		node.visibility_range_end_margin = margin
	for c in node.get_children():
		_apply_mesh_cull_distance(c, end_dist, margin)
