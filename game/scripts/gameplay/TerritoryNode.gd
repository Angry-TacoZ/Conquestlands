extends StaticBody3D
class_name TerritoryNode

signal ownership_changed(node_id: String, new_team: int, prev_team: int)

var node_id: String = ""
var node_name: String = "Node"
var required_resource: String = "wood"
var base_cost: int = 10
var owner_team: int = GameConfig.TEAM_NONE

var _crystal_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _beacon_light: OmniLight3D
var _label: Label3D
var _crystal_mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 16 # Layer 5
	collision_mask = 0
	_build_visuals()


func setup(def: Dictionary) -> void:
	node_id = str(def.get("id", "node"))
	node_name = str(def.get("name", "Territory Node"))
	required_resource = str(def.get("resource", "wood"))
	base_cost = int(def.get("base_cost", 10))
	owner_team = int(def.get("owner_team", GameConfig.TEAM_NONE))
	position = def.get("pos", Vector3.ZERO)
	if is_inside_tree():
		_refresh_visuals()


func _build_visuals() -> void:
	# Pedestal collider
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.5
	cyl.height = 3.2
	col.shape = cyl
	col.position = Vector3(0, 1.6, 0)
	add_child(col)

	# Blender obelisk model
	var model_path := "res://assets/models/territory_node.glb"
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			add_child(packed.instantiate())

	# Glowing hovering faceted octahedron crystal indicator above obelisk collar
	_crystal_mesh = MeshInstance3D.new()
	var oct := SphereMesh.new()
	oct.radius = 0.42
	oct.height = 1.05
	oct.radial_segments = 4
	oct.rings = 1
	_crystal_mesh.mesh = oct
	_crystal_mesh.position = Vector3(0, 4.05, 0)
	_crystal_mat = StandardMaterial3D.new()
	_crystal_mat.emission_enabled = true
	_crystal_mat.emission_energy_multiplier = 2.0
	_crystal_mesh.material_override = _crystal_mat
	add_child(_crystal_mesh)

	# Tall translucent sky beam so nodes are visible across the 1 km² valley
	var beam := MeshInstance3D.new()
	var beam_cyl := CylinderMesh.new()
	beam_cyl.top_radius = 0.45
	beam_cyl.bottom_radius = 0.65
	beam_cyl.height = 85.0
	beam_cyl.radial_segments = 10
	beam.mesh = beam_cyl
	beam.position = Vector3(0, 46.0, 0)
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.emission_enabled = true
	_beam_mat.emission_energy_multiplier = 1.3
	beam.material_override = _beam_mat
	add_child(beam)

	# Ground 14m buildable perimeter ring
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = GameConfig.NODE_PERIMETER_RADIUS - 0.18
	torus.outer_radius = GameConfig.NODE_PERIMETER_RADIUS + 0.18
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	ring.position = Vector3(0, 0.08, 0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = _ring_mat
	add_child(ring)

	_beacon_light = OmniLight3D.new()
	_beacon_light.position = Vector3(0, 4.8, 0)
	_beacon_light.omni_range = 14.0
	_beacon_light.light_energy = 1.4
	add_child(_beacon_light)

	_label = Label3D.new()
	_label.position = Vector3(0, 5.9, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 44
	_label.outline_size = 8
	add_child(_label)

	_refresh_visuals()


func _process(delta: float) -> void:
	if _crystal_mesh:
		_crystal_mesh.rotate_y(delta * 1.4)
		_crystal_mesh.position.y = 4.05 + sin(Time.get_ticks_msec() * 0.003) * 0.14


func get_claim_cost_for_team(team: int) -> int:
	if team == GameConfig.TEAM_NONE:
		return 0
	if owner_team == team:
		return 0
	if owner_team == GameConfig.TEAM_NONE:
		return base_cost
	# Always-vulnerable rule: enemy-owned nodes cost 2x to steal directly
	return base_cost * 2


func can_team_claim(team: int, inventory: Dictionary) -> Dictionary:
	if team != GameConfig.TEAM_RED and team != GameConfig.TEAM_BLUE:
		return {"ok": false, "cost": 0, "reason": "Invalid team."}
	if owner_team == team:
		return {"ok": false, "cost": 0, "reason": "Already owned by your team."}
	var cost := get_claim_cost_for_team(team)
	var have := int(inventory.get(required_resource, 0))
	if have < cost:
		var res_label: String = GameConfig.RESOURCE_LABELS.get(required_resource, required_resource)
		var verb := "STEAL" if owner_team != GameConfig.TEAM_NONE else "Claim"
		return {
			"ok": false,
			"cost": cost,
			"reason": "Need %d %s to %s (have %d)." % [cost, res_label, verb, have],
		}
	return {"ok": true, "cost": cost, "reason": ""}


func try_claim(team: int, inventory: Dictionary) -> Dictionary:
	var check := can_team_claim(team, inventory)
	if not check["ok"]:
		return check
	var cost: int = int(check["cost"])
	inventory[required_resource] = int(inventory.get(required_resource, 0)) - cost
	var prev_team := owner_team
	set_owner_team(team)
	return {"ok": true, "cost": cost, "prev_team": prev_team, "new_team": team}


func set_owner_team(team: int) -> void:
	var prev := owner_team
	owner_team = team
	_refresh_visuals()
	if prev != team:
		ownership_changed.emit(node_id, team, prev)


func is_point_in_build_perimeter(world_pos: Vector3) -> bool:
	var dx := world_pos.x - global_position.x
	var dz := world_pos.z - global_position.z
	var dist := sqrt(dx * dx + dz * dz)
	return dist >= GameConfig.NODE_CORE_EXCLUSION_RADIUS and dist <= GameConfig.NODE_PERIMETER_RADIUS


func _refresh_visuals() -> void:
	var col := GameConfig.get_team_color(owner_team)
	if _crystal_mat:
		_crystal_mat.albedo_color = col
		_crystal_mat.emission = col
	if _beam_mat:
		_beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.22)
		_beam_mat.emission = col
	if _ring_mat:
		_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.68)
	if _beacon_light:
		_beacon_light.light_color = col
	if _label:
		var owner_str := GameConfig.get_team_name(owner_team)
		var res_label: String = GameConfig.RESOURCE_LABELS.get(required_resource, required_resource)
		if owner_team == GameConfig.TEAM_NONE:
			_label.text = "%s\n[Neutral] Claim: %d %s" % [node_name, base_cost, res_label]
		else:
			_label.text = "%s\n[%s] Steal Cost: %d %s" % [node_name, owner_str, base_cost * 2, res_label]
		_label.modulate = col.lightened(0.25)
