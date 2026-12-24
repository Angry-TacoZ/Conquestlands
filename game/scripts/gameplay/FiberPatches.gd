extends RefCounted
## Shared, seeded harvest patches. Never derive gameplay IDs from streamed camera chunks.

static func _mesh(reed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 819 if reed else 902
	for i in range(54):
		var a := i * 2.39996
		var axis := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-axis.z, 0, axis.x)
		var root := axis * rng.randf_range(0.02, 0.51) - Vector3.UP * 0.12
		var stalk := reed and i % 9 == 0
		var height := rng.randf_range(1.3, 1.67) if stalk else rng.randf_range(0.62, 1.28 if reed else 0.92)
		var lean := axis * (0.09 if stalk else rng.randf_range(0.14, 0.39))
		var w := side * (0.012 if stalk else rng.randf_range(0.018, 0.039))
		var mid := root + Vector3.UP * height * 0.64 + lean * 0.28
		var tip := root + Vector3.UP * height + lean
		var blade := [root-w, root+w, mid-w, mid+w, tip]
		if not reed:
			st.set_uv2(Vector2(root.x, root.z))
		st.set_color(Color(1.0, rng.randf_range(0.82, 1.0), 0.8))
		for j in [0,1,3,0,3,2,2,3,4]:
			st.set_uv(Vector2(0.5 if j == 4 else float(j % 2), 1.0 - float(j / 2) * 0.5))
			st.add_vertex(blade[j])
		if stalk:
			# Two crossed russet seed heads catch the light from either bank.
			st.set_color(Color(0.78, 0.22, 0.16))
			for d: Vector3 in [side, axis]:
				var base := tip - Vector3.UP * 0.14
				var cap := tip + Vector3.UP * 0.08
				var corners := [base-d*0.026,base+d*0.026,cap+d*0.021,cap-d*0.021]
				var uvs := [Vector2.DOWN, Vector2.ONE, Vector2.RIGHT, Vector2.ZERO]
				for j in [0,1,2,0,2,3]:
					st.set_uv(uvs[j])
					st.add_vertex(corners[j])
	st.generate_normals()
	st.generate_tangents()
	st.index()
	return st.commit()


static func _banks(world: World, rng: RandomNumberGenerator) -> PackedVector3Array:
	var points := PackedVector3Array()
	var ring: Array[Vector2] = []
	for i in range(49):
		ring.append(TerrainMath.ISLAND_CENTER + Vector2.from_angle(TAU*i/48.0)*TerrainMath.ISLAND_RING_RADIUS)
	for line in [TerrainMath.MAIN_RIVER_NORTH, TerrainMath.MAIN_RIVER_SOUTH, ring, TerrainMath.NW_TRIB_PTS, TerrainMath.EAST_TRIB_PTS]:
		for i in range(1, line.size()):
			var start: Vector2 = line[i-1]
			var step: Vector2 = line[i] - start
			var normal := step.normalized().orthogonal()
			for bank: int in [-1, 1]:
				var t := rng.randf_range(0.0, 1.5)
				while t < step.length():
					var p := start + step.normalized()*t
					t += rng.randf_range(0.52, 1.06) if rng.randf() < 0.91 else rng.randf_range(3.0, 7.0)
					if maxf(absf(p.x), absf(p.y)) > 483.0:
						continue
					# Find the wet margin against actual terrain, including sloped tributaries.
					var lo := 3.0
					var hi := 18.5
					var height := rng.randf_range(-0.18, 0.28)
					for k in range(6):
						var r := (lo + hi) * 0.5
						var q := p + normal * bank * r
						if world.get_terrain_height(q.x,q.y) < TerrainMath.get_water_level(q.x,q.y) + height:
							lo = r
						else:
							hi = r
					var pos := p + normal * bank * hi
					var y := world.get_terrain_height(pos.x,pos.y)
					if absf(y - TerrainMath.get_water_level(pos.x,pos.y)) > 0.56 or TerrainMath.get_river_signed_distance(pos.x,pos.y) > 19.0:
						continue
					if TerrainMath.get_trail_distance(pos.x,pos.y) < 6.0:
						continue
					if not world._near_bridge(pos):
						points.append(Vector3(pos.x, y, pos.y))
	return points


static func _edges(world: World, rng: RandomNumberGenerator) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in range(6200):
		var x := rng.randf_range(-495,495)
		var z := rng.randf_range(-495,495)
		var canopy := world.forest_ecosystem.sample_canopy(x,z)
		if canopy < 0.10 or canopy > 0.46:
			continue
		for j in range(3):
			var p := Vector2(x,z) + Vector2.from_angle(j*TAU/3.0)*rng.randf_range(0.85,1.55)
			var v := Vector3(p.x,world.get_terrain_height(p.x,p.y),p.y)
			if not world._is_clutter_excluded(v,false,v.y):
				points.append(v)
	return points


static func populate(world: World, parent: Node3D, materials: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed ^ 71033
	var occupied := {}
	for pickup: GroundPickup in world.ground_pickups.values():
		var p := Vector2(pickup.position.x,pickup.position.z)
		for x in range(-1,2):
			for z in range(-1,2):
				occupied[Vector2i(p.floor()) + Vector2i(x,z)] = true
	for kind: String in ["reed", "tall_grass"]:
		var reed := kind == "reed"
		var points := _banks(world,rng) if reed else _edges(world,rng)
		var mesh := _mesh(reed)
		mesh.surface_set_material(0,materials[kind])
		var cells := {}
		for pos in points:
			var key := Vector2i(Vector2(pos.x,pos.z).floor())
			if occupied.has(key):
				continue
			occupied[key] = true
			var cell := Vector2i((Vector2(key)/48.0).floor())
			if not cells.has(cell):
				cells[cell] = []
			cells[cell].append(pos)
		for cell in cells:
			var batch := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cells[cell].size()
			batch.multimesh = mm
			batch.visibility_range_end = 190.0
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(batch)
			for i in range(mm.instance_count):
				var pos: Vector3 = cells[cell][i]
				var yaw := rng.randf_range(0,TAU)
				var scale_y := rng.randf_range(0.8,1.18)
				var xf := Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3(1,scale_y,1)),pos)
				mm.set_instance_transform(i,xf)
				if world.preview_mode:
					continue
				var uid := "%s_%d_%d" % [kind, floori(pos.x), floori(pos.z)]
				var plant := ResourceNode.new()
				plant.setup_multimesh_fiber(uid,kind,pos,yaw,[[mm,i,xf]],0.5,(1.28 if reed else 0.73)*scale_y)
				parent.add_child(plant)
				world.resource_nodes[uid] = plant
