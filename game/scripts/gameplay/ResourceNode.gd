extends StaticBody3D
class_name ResourceNode

const BoulderBreak = preload("res://scripts/gameplay/BoulderBreak.gd")

const MODEL_PATHS := {
	"wood": "res://assets/models/cosmo_trees/oak_upper_0.scn",
	"bush": "res://assets/models/clutter_bush.glb",
	"stone": "res://assets/models/stone_node.glb",
	"copper": "res://assets/models/copper_node.glb",
	"tin": "res://assets/models/tin_node.glb",
	"iron": "res://assets/models/iron_node.glb",
}

const TREE_VARIANTS := {
	"oak": [
		"res://assets/models/cosmo_trees/oak_upper_0.scn",
		"res://assets/models/cosmo_trees/oak_upper_1.scn",
		"res://assets/models/cosmo_trees/oak_upper_2.scn",
		"res://assets/models/cosmo_trees/oak_mid_0.scn",
	],
	"maple": [
		"res://assets/models/cosmo_trees/maple_upper_0.scn",
		"res://assets/models/cosmo_trees/maple_upper_1.scn",
		"res://assets/models/cosmo_trees/maple_upper_2.scn",
		"res://assets/models/cosmo_trees/maple_mid_0.scn",
		"res://assets/models/cosmo_trees/maple_mid_1.scn",
	],
	"beech": [
		"res://assets/models/cosmo_trees/beech_upper_0.scn",
		"res://assets/models/cosmo_trees/beech_upper_1.scn",
		"res://assets/models/cosmo_trees/beech_mid_0.scn",
		"res://assets/models/cosmo_trees/beech_mid_1.scn",
	],
	"birch": [
		"res://assets/models/cosmo_trees/birch_mid_0.scn",
		"res://assets/models/cosmo_trees/birch_mid_1.scn",
	],
	"hemlock": [
		"res://assets/models/cosmo_trees/hemlock_upper_0.scn",
		"res://assets/models/cosmo_trees/hemlock_upper_1.scn",
	],
	"dead": [
		"res://assets/models/cosmo_trees/dead_snag_0.scn",
		"res://assets/models/cosmo_trees/dead_snag_1.scn",
		"res://assets/models/cosmo_trees/broken_trunk_0.scn",
	],
	"leaning": [
		"res://assets/models/cosmo_trees/leaning_tree_0.scn",
		"res://assets/models/cosmo_trees/leaning_tree_1.scn",
	],
	"sapling": [
		"res://assets/models/cosmo_trees/sapling_maple_0.scn",
		"res://assets/models/cosmo_trees/sapling_beech_0.scn",
		"res://assets/models/cosmo_trees/sapling_birch_0.scn",
		"res://assets/models/cosmo_trees/sapling_hemlock_0.scn",
	],
}

const TREE_LABELS := {
	"oak": "Oak Tree (Wood)",
	"maple": "Sugar Maple (Wood)",
	"beech": "American Beech (Wood)",
	"birch": "Birch Tree (Wood)",
	"hemlock": "Eastern Hemlock (Wood)",
	"dead": "Dead Snag (Wood)",
	"leaning": "Hardwood Tree (Wood)",
	"sapling": "Sapling (Wood)",
}

static var _shared_trunk_shapes: Dictionary = {}

const FIBER_TYPES := GameConfig.FIBER_PLANTS
const FIBER_COLLISION_LAYER := 32

const NODE_MAX_HP := {
	"wood": 60,
	"bush": 30,
	"tall_grass": 20,
	"reed": 20,
	"stone": 75,
	"copper": 90,
	"tin": 90,
	"iron": 90,
}

const RESPAWN_SECONDS: float = 35.0

var node_uid: String = ""
var resource_type: String = "wood"
var tree_variant: String = "pine"
var visual_scale: float = 1.0
var hp: int = 60
var max_hp: int = 60
var depleted: bool = false
var respawn_timer: float = 0.0
var use_shared_multimesh: bool = false
var _mm_entries: Array = [] # Array of [MultiMesh, int_index, Transform3D]
var _mm_hidden: bool = false
var _trunk_radius_override: float = 0.0
var _fiber_radius: float = 0.5
var _fiber_height: float = 0.8

var _fracture: BoulderBreak
var _mesh_holder: Node3D
var _collider: CollisionShape3D
var _label: Label3D
var _world_ref = null


func _ready() -> void:
	collision_mask = 0
	set_process(false)
	if get_parent() != null and get_parent().get_parent() != null:
		_world_ref = get_parent().get_parent()
	_build_visuals()


func setup(uid: String, r_type: String, pos: Vector3, yaw: float = 0.0, variant: String = "", v_scale: float = 1.0) -> void:
	node_uid = uid
	resource_type = r_type
	tree_variant = variant if variant != "" else "oak"
	visual_scale = v_scale
	max_hp = int(NODE_MAX_HP.get(r_type, 60))
	hp = max_hp
	depleted = false
	respawn_timer = 0.0
	position = pos
	rotation.y = yaw
	set_process(false)
	if is_inside_tree():
		_build_visuals()


func setup_multimesh_tree(uid: String, pos: Vector3, yaw: float, variant: String, v_scale: float, mm_entries: Array, trunk_rad: float = 0.45) -> void:
	node_uid = uid
	resource_type = "wood"
	tree_variant = variant if variant != "" else "oak"
	visual_scale = v_scale
	max_hp = int(NODE_MAX_HP.get("wood", 60))
	hp = max_hp
	depleted = false
	respawn_timer = 0.0
	use_shared_multimesh = true
	_mm_entries = mm_entries
	_trunk_radius_override = trunk_rad
	set_process(false)
	if _mesh_holder != null:
		_mesh_holder.queue_free()
		_mesh_holder = null
	if _label != null:
		_label.queue_free()
		_label = null
	position = pos
	rotation.y = yaw
	if is_inside_tree():
		_build_visuals()


func setup_multimesh_fiber(uid: String, kind: String, pos: Vector3, yaw: float, mm_entries: Array, radius: float, height: float) -> void:
	assert(kind in FIBER_TYPES)
	use_shared_multimesh = true
	_mm_entries = mm_entries
	_fiber_radius = radius
	_fiber_height = height
	setup(uid, kind, pos, yaw)


func _build_visuals() -> void:
	var is_fiber := resource_type in FIBER_TYPES
	collision_layer = FIBER_COLLISION_LAYER if is_fiber else 4
	if not use_shared_multimesh and not is_fiber:
		if _mesh_holder:
			_mesh_holder.queue_free()
		_mesh_holder = Node3D.new()
		add_child(_mesh_holder)

		var model_path: String = MODEL_PATHS.get(resource_type, MODEL_PATHS["stone"])
		if resource_type == "wood":
			var variant_list: Array = TREE_VARIANTS.get(tree_variant, TREE_VARIANTS["oak"])
			var pick_idx: int = absi(node_uid.hash()) % variant_list.size()
			model_path = String(variant_list[pick_idx])
		_fracture = null
		if ResourceLoader.exists(model_path):
			var packed := load(model_path) as PackedScene
			if packed:
				var inst := packed.instantiate()
				if resource_type == "bush":
					inst.scale = Vector3(1.35, 1.35, 1.35)
				elif resource_type in ["wood", "stone"] and visual_scale != 1.0:
					inst.scale = Vector3(visual_scale, visual_scale, visual_scale)
				if resource_type in GameConfig.MINERALS:
					if tree_variant == "outcrop":
						inst.scale *= Vector3(1.45, 0.86, 1.45)
					_fracture = BoulderBreak.new(inst, resource_type)
				_mesh_holder.add_child(inst)

	if not _collider:
		_collider = CollisionShape3D.new()
		add_child(_collider)
	if resource_type == "wood":
		var raw_r: float = (_trunk_radius_override if _trunk_radius_override > 0.0 else 0.45) * visual_scale
		var q_r: float = clampf(roundf(raw_r / 0.05) * 0.05, 0.20, 0.70)
		var key: String = "wood_%.2f" % q_r
		if not _shared_trunk_shapes.has(key):
			var cs := CylinderShape3D.new()
			cs.radius = q_r
			cs.height = 4.6
			_shared_trunk_shapes[key] = cs
		_collider.shape = _shared_trunk_shapes[key]
		_collider.position = Vector3(0, 2.3, 0)
	elif resource_type == "bush":
		var shape := CylinderShape3D.new()
		shape.radius = 0.90
		shape.height = 1.25
		_collider.shape = shape
		_collider.position = Vector3(0, 0.625, 0)
	elif is_fiber:
		var shape := CylinderShape3D.new()
		shape.radius = _fiber_radius
		shape.height = _fiber_height
		_collider.shape = shape
		_collider.position = Vector3(0, _fiber_height * 0.5, 0)
	elif resource_type == "stone" and tree_variant == "outcrop":
		# Wider, flatter boulder used in forest clearings.
		var shape := CylinderShape3D.new()
		shape.radius = 1.75 * visual_scale
		shape.height = 1.46 * visual_scale
		_collider.shape = shape
		_collider.position = Vector3(0, 0.73 * visual_scale, 0)
	else:
		var shape := CylinderShape3D.new()
		shape.radius = 1.35
		shape.height = 1.6
		_collider.shape = shape
		_collider.position = Vector3(0, 0.8, 0)

	if not use_shared_multimesh and not is_fiber:
		if not _label:
			_label = Label3D.new()
			_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_label.font_size = 36
			_label.outline_size = 6
			_label.modulate = Color(0.95, 0.95, 0.88)
			# No renderer distance cutoff (the fade margin would hide the
			# label inside 10 m); _is_label_wanted() enforces the 10 m gate.
			_label.visibility_range_end = 0.0
			_label.visibility_range_end_margin = 0.0
			add_child(_label)
		var label_y: float = 2.4
		if resource_type == "wood":
			label_y = 3.2
		elif resource_type == "bush":
			label_y = 1.7
		elif resource_type == "stone" and tree_variant == "outcrop":
			label_y = 2.0 * visual_scale
		_label.position = Vector3(0, label_y, 0)
		if resource_type == "wood":
			_label.text = TREE_LABELS.get(tree_variant, "Tree (Wood)")
		elif resource_type == "bush":
			_label.text = "Bush (Wood)"
		else:
			_label.text = GameConfig.RESOURCE_LABELS.get(resource_type, resource_type.capitalize())
	_update_depleted_visuals()


func _process(delta: float) -> void:
	# Only runs while depleted (respawn timer). Label visibility is pushed
	# by the local player's aim changes, not polled here.
	if depleted and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			respawn_node()
			if multiplayer.has_multiplayer_peer() and _world_ref is World:
				_world_ref.sync_resource_node.rpc(node_uid, false, hp)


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
	if depleted:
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


func apply_harvest(damage: int, tool_tier: int = 1) -> Dictionary:
	if depleted:
		return {"amount": 0, "depleted": true}
	hp = maxi(0, hp - damage)
	var is_fiber := resource_type in FIBER_TYPES
	var yield_resource: String = "wood" if resource_type == "bush" else resource_type
	var base_yield: int = 2
	if is_fiber:
		yield_resource = "plant_fiber"
		base_yield = clampi(tool_tier, 1, 3)
	elif resource_type in GameConfig.MINERALS and tool_tier >= 2:
		base_yield = 4
	elif resource_type in ["wood", "bush"] and tool_tier >= 2:
		base_yield = 3
	var bonus: int = (1 if resource_type == "bush" else 2) if hp == 0 and not is_fiber else 0
	var total_yield: int = base_yield + bonus
	if hp == 0:
		depleted = true
		respawn_timer = RESPAWN_SECONDS
		set_process(true)
	_update_depleted_visuals()
	return {"amount": total_yield, "depleted": depleted, "resource": yield_resource}


func set_depleted_state(is_depleted: bool, new_hp: int) -> void:
	depleted = is_depleted
	hp = new_hp
	if depleted and respawn_timer <= 0.0:
		respawn_timer = RESPAWN_SECONDS
	if not depleted:
		respawn_timer = 0.0
	set_process(depleted and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()))
	_update_depleted_visuals()


func respawn_node() -> void:
	depleted = false
	hp = max_hp
	respawn_timer = 0.0
	set_process(false)
	_update_depleted_visuals()


func _update_depleted_visuals() -> void:
	if use_shared_multimesh:
		_mm_hidden = depleted
		var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -1000.0, 0.0))
		for entry in _mm_entries:
			var mm: MultiMesh = entry[0]
			var idx: int = int(entry[1])
			var base_xf: Transform3D = entry[2]
			if mm != null and idx >= 0 and idx < mm.instance_count:
				mm.set_instance_transform(idx, hidden_xf if depleted else base_xf)
	elif _fracture:
		_fracture.set_broken(depleted)
	elif _mesh_holder:
		_mesh_holder.visible = not depleted
	if _collider:
		_collider.disabled = depleted
	if _label:
		_update_label_visibility()
