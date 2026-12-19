extends Node3D
class_name ArrowProjectile

var shooter_peer_id: int = 0
var shooter_team: int = GameConfig.TEAM_NONE
var velocity: Vector3 = Vector3.ZERO
var damage: int = 24
var lifetime: float = 2.6
var is_authoritative: bool = false

var on_hit_player_cb: Callable
var on_hit_structure_cb: Callable
var on_hit_animal_cb: Callable


func setup(origin: Vector3, dir: Vector3, p_peer_id: int, p_team: int, dmg: int, authoritative: bool) -> void:
	global_position = origin
	velocity = dir.normalized() * 44.0
	shooter_peer_id = p_peer_id
	shooter_team = p_team
	damage = dmg
	is_authoritative = authoritative

	look_at_from_position(origin, origin + dir.normalized(), Vector3.UP)

	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.025
	cyl.height = 0.75
	shaft.mesh = cyl
	shaft.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.72, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.85, 0.6)
	mat.emission_energy_multiplier = 0.5
	shaft.material_override = mat
	add_child(shaft)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	velocity.y -= 7.5 * delta
	var next_pos := global_position + velocity * delta

	if is_authoritative:
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(global_position, next_pos, 31)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var collider = hit["collider"]
			if collider is Player:
				if collider.peer_id != shooter_peer_id and collider.team != shooter_team and not collider.is_dead:
					if on_hit_player_cb.is_valid():
						on_hit_player_cb.call(collider.peer_id, damage, shooter_peer_id)
					queue_free()
					return
			elif collider is Structure:
				if collider.owner_team != shooter_team:
					if on_hit_structure_cb.is_valid():
						on_hit_structure_cb.call(collider.struct_uid, int(round(damage * 0.4)), shooter_peer_id)
					queue_free()
					return
			elif collider is Animal:
				if collider.is_alive:
					if on_hit_animal_cb.is_valid():
						on_hit_animal_cb.call(collider.animal_uid, damage, shooter_peer_id)
					queue_free()
					return
			else:
				queue_free()
				return

	global_position = next_pos
	if velocity.length_squared() > 0.1:
		look_at(global_position + velocity.normalized(), Vector3.UP)
