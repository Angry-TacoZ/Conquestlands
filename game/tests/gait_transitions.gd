extends Node
## Body-relative pivot and mesh measurements, in metres. Tests also run standalone.
const CASES := ["walk", "flee", "idle_walk", "idle_flee", "walk_flee", "flee_walk", "walk_idle", "flee_idle", "rapid", "remote"]
const EXPECTED_CHECKS := 120
var results := {}

func _ready() -> void:
	if get_tree().current_scene == self:
		call_deferred("_standalone")

func _standalone() -> void:
	run()
	get_tree().quit(0 if results.size() == EXPECTED_CHECKS and not results.values().has(false) else 1)

func run() -> void:
	for species in ["deer", "rabbit"]:
		var animal := Animal.new()
		add_child(animal)
		animal.setup("sample", species, Vector3.ZERO, 0.0, null)
		animal.set_physics_process(false)
		var vertices: Array[PackedVector3Array] = []
		for leg in animal._legs:
			var mesh := (leg.foot as MeshInstance3D).mesh
			var unique := {}
			for v in mesh.get_faces():
				unique[v] = true
			vertices.append(PackedVector3Array(unique.keys()))
		for fps in [30, 60, 120]:
			for scenario in CASES:
				_measure(animal, vertices, fps, scenario)
		animal.free()

func _measure(a: Animal, vertices: Array[PackedVector3Array], fps: int, scenario: String) -> void:
	var dt := 1.0 / fps
	var peak := 0.0
	var surface := 0.0
	var depth := 0.0
	var rest_error := 0.0
	var stop := scenario.ends_with("_idle")
	var samples := 200 if stop and fps == 60 else 16
	var remote := scenario == "remote"
	if remote:
		# Use the production client path without replacing the world's multiplayer API.
		var api := SceneMultiplayer.new()
		var client := ENetMultiplayerPeer.new()
		if client.create_client("127.0.0.1", 27891) != OK:
			results["client setup"] = false
			return
		api.multiplayer_peer = client
		get_tree().set_multiplayer(api, a.get_path())
	for sample in samples:
		a.position = Vector3.ZERO
		a._remote_speed = 0.0
		var source_run := scenario.begins_with("flee")
		var phase := float(sample) / samples * (TAU if a.species == "deer" else 1.0)
		a.set_animation_pose(phase, source_run)
		if scenario.begins_with("idle") or remote:
			for tick in fps:
				a.update_procedural_animation(dt, 0.0, false)
		var previous: Array[Transform3D] = []
		for leg in a._legs:
			previous.append(leg.foot.global_transform)
		var target := Vector3.ZERO
		var frames := int(fps * (1.6 if remote else (0.6 if stop or scenario == "rapid" else 0.32)))
		for tick in frames:
			var running := scenario.ends_with("flee")
			var speed := 0.0 if stop else (a.run_speed if running else a.walk_speed)
			if scenario == "rapid":
				speed = [a.run_speed, 0.0, a.walk_speed, a.run_speed, a.walk_speed, 0.0][int(tick * dt * 20) % 6]
				running = speed == a.run_speed
			if remote:
				if tick % int(fps / 10.0) == 0:
					var t := tick * dt
					target.z -= 0.1 * (a.walk_speed if t < 0.4 else (a.run_speed if t < 1.0 else 0.0))
					a.set_synced_transform(target, 0.0)
				a._physics_process(dt)
			else:
				a.update_procedural_animation(dt, speed, running)
			var inverse := a.global_transform.affine_inverse()
			for i in 4:
				var current := inverse * a._legs[i].foot.global_transform
				peak = maxf(peak, current.origin.distance_to(previous[i].origin))
				var low := INF
				for v in vertices[i]:
					var point := current * v
					low = minf(low, point.y)
					surface = maxf(surface, point.distance_to(previous[i] * v))
				depth = maxf(depth, -low)
				if stop and tick == frames - 1:
					rest_error = maxf(rest_error, absf(low))
				previous[i] = current
	if remote:
		results["client interpolation " + a.species + str(fps)] = a.position.z < -4.0
		_check_client_slope(a, vertices, fps)
		get_tree().set_multiplayer(null, a.get_path())
		# The host respawns locally before its call_local state RPC.
		a.set_animation_pose(0.45, true)
		a._align_to_floor(dt, Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(8.0)))
		a.apply_damage(a.max_hp, 0)
		a.respawn_animal()
		results["host respawn " + a.species + str(fps)] = (
			a._mesh_holder.transform.is_equal_approx(Transform3D.IDENTITY)
			and _max_error(_sole_range(a, vertices, Vector3.UP)) < 0.001
		)
	print("GAIT,%s,%d,%s,%d,%.6f,%.6f,%.6f,%.6f" % [a.species, fps, scenario, samples, peak, surface, depth, rest_error])

	# Fastest measured continuous pivot speed is 8.2 m/s. Allow 15% for
	# convergence, 22% at rotating toe tips and 1 mm of sole contact error.
	var label := "%s %s at %d Hz" % [a.species, scenario, fps]
	results[label] = peak <= 8.2 * 1.15 * dt and surface <= 8.2 * 1.22 * dt and depth < 0.001 and rest_error < 0.001


func _max_error(bounds: Vector2) -> float:
	return maxf(absf(bounds.x), absf(bounds.y))


func _check_client_slope(a: Animal, vertices: Array[PackedVector3Array], fps: int) -> void:
	var slope := deg_to_rad(8.0 if a.species == "deer" else -8.0)
	# Reuse the same live client and rig across both grades and a moving death.
	for angle in [slope, -slope]:
		_check_respawn(a, vertices, fps, angle, angle == slope)
	a.set_synced_transform(Vector3(0.0, 0.1, -0.7), 0.0)
	a._physics_process(1.0 / fps)
	var moving := a._remote_speed > 0.0 and a._remaining > 0.0
	a.set_synced_state(false, 0, a.position, 0.0)
	a.set_synced_state(true, a.max_hp, Vector3.ZERO, 0.0)
	results["repeated moving respawn " + a.species + str(fps)] = (
		moving and a._remote_speed == 0.0 and a._remaining == 0.0
		and a._gait == Animal.Gait.IDLE and a._anim_phase == 0.0
		and _max_error(_sole_range(a, vertices, Vector3.UP)) < 0.001
	)


func _check_respawn(a: Animal, vertices: Array[PackedVector3Array], fps: int, slope: float, original: bool) -> void:
	var normal := Vector3(0, cos(slope), sin(slope))
	var radius := (a._collider.shape as CapsuleShape3D).radius
	var pos := Vector3.UP * radius * (1.0 / normal.y - 1.0)
	a.set_synced_state(true, a.max_hp, pos, 0.0)
	for frame in 2 * fps:
		if frame < fps and frame % int(fps / 10.0) == 0:
			pos += Vector3(0, tan(slope), -1) * a.walk_speed * 0.1
			a.set_synced_transform(pos, 0.0)
		a._physics_process(1.0 / fps)
	var error := _max_error(_sole_range(a, vertices, normal))
	if original:
		print("GRADE,", a.species, ",", fps, ",", error)
		results["client slope " + a.species + str(fps)] = error < 0.001
	var label := "%s %d Hz %+.0f deg" % [a.species, fps, rad_to_deg(slope)]
	var aligned := a._mesh_holder.transform
	a.set_synced_transform(a.position, 0.0)
	for tick in fps:
		a._physics_process(1.0 / fps)
	results[label + " stationary snapshot"] = error < 0.001 and a._mesh_holder.transform.is_equal_approx(aligned)
	a.set_synced_state(true, a.max_hp - 1, a.position, 0.0)
	a._physics_process(1.0 / fps)
	results[label + " nonlethal damage"] = a._mesh_holder.transform.is_equal_approx(aligned)
	a.set_synced_state(false, 0, a.position, 0.0)
	a.set_synced_state(true, a.max_hp, Vector3.ZERO, 0.0)
	var clean := a._mesh_holder.transform.is_equal_approx(Transform3D.IDENTITY)
	for tick in 2 * fps:
		a._physics_process(1.0 / fps)
	var heights := _sole_range(a, vertices, Vector3.UP)
	print("RESPAWN,", a.species, ",", fps, ",", rad_to_deg(slope), ",", rad_to_deg(a._mesh_holder.quaternion.get_angle()), ",", heights.x, ",", heights.y)
	results[label + " flat respawn"] = clean and _max_error(heights) < 0.001


# Signed distances of the lowest and highest soles from the plane through the origin.
func _sole_range(a: Animal, vertices: Array[PackedVector3Array], normal: Vector3) -> Vector2:
	var bounds := Vector2(INF, -INF)
	for i in 4:
		var low := INF
		for vertex in vertices[i]:
			low = minf(low, normal.dot(a._legs[i].foot.global_transform * vertex))
		bounds.x = minf(bounds.x, low)
		bounds.y = maxf(bounds.y, low)
	return bounds
