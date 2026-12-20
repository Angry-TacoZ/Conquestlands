extends Control
class_name WorldMapView

const MAP_TEX_SIZE: int = 256

var _world: World = null
var _map_image: Image = null
var _map_texture: ImageTexture = null

var grassland_pixel_count: int = 0
var forest_pixel_count: int = 0
var river_pixel_count: int = 0


func _ready() -> void:
	custom_minimum_size = Vector2(490, 490)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func get_map_texture() -> ImageTexture:
	return _map_texture


func world_to_map(wx: float, wz: float) -> Vector2:
	var half: float = GameConfig.ARENA_HALF_EXTENT
	var u: float = clampf((wx + half) / (half * 2.0), 0.0, 1.0)
	var v: float = clampf((wz + half) / (half * 2.0), 0.0, 1.0)
	return Vector2(u * size.x, v * size.y)


func bake_from_world(world: World) -> void:
	_world = world
	grassland_pixel_count = 0
	forest_pixel_count = 0
	river_pixel_count = 0

	var n: int = MAP_TEX_SIZE
	var total: int = n * n
	var canopy := PackedFloat32Array()
	canopy.resize(total)
	var autumn_buf := PackedFloat32Array()
	autumn_buf.resize(total)

	# Stamp actual live harvestable trees from world.resource_nodes
	if world != null:
		for uid in world.resource_nodes:
			var rn: ResourceNode = world.resource_nodes[uid]
			if rn != null and rn.resource_type == "wood":
				var is_autumn: bool = (rn.tree_variant == "autumn")
				_stamp_tree(canopy, autumn_buf, rn.global_position.x, rn.global_position.z, 18.0, 0.95, 0.65 if is_autumn else 0.0)

		# Stamp backdrop woodland trees inside playable valley
		for sp_key: String in ["pine", "oak", "birch", "autumn"]:
			var bg_root: Node = world.find_child("BackdropTrees_" + sp_key, true, false)
			if bg_root == null:
				continue
			var is_autumn_bg: bool = (sp_key == "autumn")
			for child in bg_root.get_children():
				var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
				if mmi == null or mmi.multimesh == null:
					continue
				var mm: MultiMesh = mmi.multimesh
				for i in range(mm.instance_count):
					var xf: Transform3D = mm.get_instance_transform(i)
					var ox: float = xf.origin.x
					var oz: float = xf.origin.z
					if absf(ox) <= 520.0 and absf(oz) <= 520.0:
						_stamp_tree(canopy, autumn_buf, ox, oz, 17.0, 0.85, 0.55 if is_autumn_bg else 0.0)

	_map_image = Image.create(n, n, false, Image.FORMAT_RGB8)
	var half: float = GameConfig.ARENA_HALF_EXTENT
	var sun_dir := Vector3(-0.58, 0.72, -0.38).normalized()

	var col_river_deep := Color(0.12, 0.41, 0.72)
	var col_river_shallow := Color(0.24, 0.57, 0.84)
	var col_bank := Color(0.66, 0.60, 0.45)
	var col_grass_low := Color(0.47, 0.66, 0.30)
	var col_grass_high := Color(0.55, 0.67, 0.35)
	var col_forest := Color(0.12, 0.31, 0.14)
	var col_autumn := Color(0.36, 0.28, 0.12)
	var col_trail := Color(0.75, 0.64, 0.44)

	# Sample each pixel height once, then reuse neighbours for the hillshade slope
	var cell: float = (half * 2.0) / float(n)
	var heights := PackedFloat32Array()
	heights.resize(total)
	for py in range(n):
		var wz_s: float = lerpf(-half, half, (float(py) + 0.5) / float(n))
		for px in range(n):
			var wx_s: float = lerpf(-half, half, (float(px) + 0.5) / float(n))
			heights[py * n + px] = TerrainMath.get_height(wx_s, wz_s)

	for py in range(n):
		var wz: float = lerpf(-half, half, (float(py) + 0.5) / float(n))
		var row_off: int = py * n
		var row_next: int = mini(py + 1, n - 1) * n
		for px in range(n):
			var wx: float = lerpf(-half, half, (float(px) + 0.5) / float(n))
			var h: float = heights[row_off + px]
			var hx: float = heights[row_off + mini(px + 1, n - 1)] - h
			var hz: float = heights[row_next + px] - h
			var nrm := Vector3(-hx, cell, -hz).normalized()
			var shade: float = clampf(0.84 + 0.28 * nrm.dot(sun_dir), 0.72, 1.15)
			var trail_d: float = TerrainMath.get_trail_distance(wx, wz)

			var c: Color
			if h < GameConfig.WATER_LEVEL:
				var depth_t: float = clampf(-h / 1.1, 0.0, 1.0)
				c = col_river_shallow.lerp(col_river_deep, depth_t)
				river_pixel_count += 1
			elif h < GameConfig.WATER_LEVEL + 0.90:
				c = col_bank * shade
				grassland_pixel_count += 1
			else:
				var elev_t: float = clampf((h - 4.0) / 14.0, 0.0, 1.0)
				c = col_grass_low.lerp(col_grass_high, elev_t) * shade
				if absf(fmod(maxf(h, 0.0), 4.0)) < 0.16:
					c = c * 0.94

				var idx: int = row_off + px
				var can_val: float = canopy[idx]
				var f_w: float = 0.0
				if can_val > 0.24:
					f_w = clampf((can_val - 0.24) / 0.52, 0.0, 1.0)
					var aut_val: float = autumn_buf[idx]
					var aut_t: float = clampf(aut_val / maxf(can_val, 0.001), 0.0, 0.75)
					var tree_col: Color = col_forest.lerp(col_autumn, aut_t) * shade
					c = c.lerp(tree_col, f_w)

				if f_w >= 0.45:
					forest_pixel_count += 1
				else:
					grassland_pixel_count += 1

			# Dirt trail overlay (skip inside submerged river unless ford/bridge area)
			if trail_d < 5.2 and h >= GameConfig.WATER_LEVEL - 0.25:
				var t_w: float = clampf(1.0 - (trail_d - 2.4) / 2.8, 0.0, 1.0)
				c = c.lerp(col_trail * shade, t_w * 0.92)

			c.r = clampf(c.r, 0.0, 1.0)
			c.g = clampf(c.g, 0.0, 1.0)
			c.b = clampf(c.b, 0.0, 1.0)
			_map_image.set_pixel(px, py, c)

	_map_texture = ImageTexture.create_from_image(_map_image)
	queue_redraw()


func _stamp_tree(canopy: PackedFloat32Array, autumn_buf: PackedFloat32Array, wx: float, wz: float, world_radius: float, strength: float, autumn_strength: float) -> void:
	var n: int = MAP_TEX_SIZE
	var half: float = GameConfig.ARENA_HALF_EXTENT
	var span: float = half * 2.0
	var fx: float = ((wx + half) / span) * float(n)
	var fz: float = ((wz + half) / span) * float(n)
	var pr: float = (world_radius / span) * float(n)
	var r_ceil: int = int(ceil(pr))
	var r_sq: float = pr * pr

	var x0: int = maxi(0, int(floor(fx)) - r_ceil)
	var x1: int = mini(n - 1, int(ceil(fx)) + r_ceil)
	var y0: int = maxi(0, int(floor(fz)) - r_ceil)
	var y1: int = mini(n - 1, int(ceil(fz)) + r_ceil)

	for py in range(y0, y1 + 1):
		var dy: float = (float(py) + 0.5) - fz
		var dy_sq: float = dy * dy
		var row_off: int = py * n
		for px in range(x0, x1 + 1):
			var dx: float = (float(px) + 0.5) - fx
			var d_sq: float = dx * dx + dy_sq
			if d_sq < r_sq:
				var falloff: float = 1.0 - (d_sq / r_sq)
				var idx: int = row_off + px
				canopy[idx] = minf(canopy[idx] + falloff * strength, 1.6)
				if autumn_strength > 0.0:
					autumn_buf[idx] = minf(autumn_buf[idx] + falloff * autumn_strength, 1.2)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 2.0 or h <= 2.0:
		return

	if _map_texture != null:
		draw_texture_rect(_map_texture, Rect2(Vector2.ZERO, size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.18, 0.24, 0.16), true)

	# Subtle 200m gridlines across 1000m valley (5 segments)
	var grid_col := Color(1.0, 1.0, 1.0, 0.10)
	for i in range(1, 5):
		var frac: float = float(i) / 5.0
		draw_line(Vector2(w * frac, 0.0), Vector2(w * frac, h), grid_col, 1.0)
		draw_line(Vector2(0.0, h * frac), Vector2(w, h * frac), grid_col, 1.0)

	# Two Citadel timber bridges spanning the 360-degree river moat (West & East only)
	for b_span: Array in [[-69.0, -27.0], [27.0, 69.0]]:
		var p0: Vector2 = world_to_map(float(b_span[0]), 0.0)
		var p1: Vector2 = world_to_map(float(b_span[1]), 0.0)
		draw_line(p0, p1, Color(0.16, 0.10, 0.05, 0.95), 7.0)
		draw_line(p0, p1, Color(0.62, 0.42, 0.20, 1.0), 4.0)

	var font: Font = ThemeDB.fallback_font

	# Base Camps (Crimson West, Cobalt East)
	for t: int in [GameConfig.TEAM_RED, GameConfig.TEAM_BLUE]:
		var cx_w: float = -GameConfig.CAMP_X if t == GameConfig.TEAM_RED else GameConfig.CAMP_X
		var cpos: Vector2 = world_to_map(cx_w, 0.0)
		var tcol: Color = GameConfig.get_team_color(t)
		var diamond := PackedVector2Array([
			cpos + Vector2(0.0, -9.0),
			cpos + Vector2(9.0, 0.0),
			cpos + Vector2(0.0, 9.0),
			cpos + Vector2(-9.0, 0.0),
		])
		draw_colored_polygon(diamond, tcol)
		var outline := diamond.duplicate()
		outline.append(diamond[0])
		draw_polyline(outline, Color(0.08, 0.08, 0.10, 0.95), 2.0)

		var tag: String = "CRIMSON" if t == GameConfig.TEAM_RED else "COBALT"
		if font != null:
			var fsz: int = 10
			var ts: Vector2 = font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			var tx: float = clampf(cpos.x - ts.x * 0.5, 6.0, w - ts.x - 6.0)
			var ty: float = cpos.y + 21.0
			draw_rect(Rect2(tx - 3.0, ty - ts.y + 2.0, ts.x + 6.0, ts.y + 1.0), Color(0.05, 0.06, 0.08, 0.78), true)
			draw_string(font, Vector2(tx, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tcol.lightened(0.32))

	# Strategic Territory Nodes (all 5)
	if _world != null:
		for nid in _world.territory_nodes:
			var tn: TerritoryNode = _world.territory_nodes[nid]
			if tn == null:
				continue
			var npos: Vector2 = world_to_map(tn.global_position.x, tn.global_position.z)
			var ncol: Color = GameConfig.get_team_color(tn.owner_team)

			# Perimeter zone halo
			draw_circle(npos, 14.0, Color(ncol.r, ncol.g, ncol.b, 0.22))
			draw_arc(npos, 14.0, 0.0, TAU, 24, Color(ncol.r, ncol.g, ncol.b, 0.65), 1.5)

			# Node medallion
			draw_circle(npos, 10.5, Color(0.08, 0.09, 0.11, 0.95))
			draw_circle(npos, 8.5, ncol)
			draw_circle(npos, 3.2, Color(1.0, 1.0, 1.0, 0.92))

			# Node name pill
			if font != null:
				var fsz: int = 11
				var lbl: String = tn.node_name
				var ts: Vector2 = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
				var tx: float = clampf(npos.x - ts.x * 0.5, 6.0, w - ts.x - 6.0)
				var ty: float = (npos.y + 27.0) if npos.y < h - 42.0 else (npos.y - 16.0)
				draw_rect(Rect2(tx - 4.0, ty - ts.y + 2.0, ts.x + 8.0, ts.y + 2.0), Color(0.05, 0.06, 0.08, 0.84), true)
				draw_string(font, Vector2(tx, ty), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.96, 0.94, 0.88))

	# Allied teammates (same team as local player, never reveal enemies)
	if _world != null and _world.local_player != null:
		var lp: Player = _world.local_player
		for pid in _world.players:
			var other: Player = _world.players[pid]
			if other == null or other.is_dead or other.peer_id == lp.peer_id:
				continue
			if other.team == lp.team:
				var apos: Vector2 = world_to_map(other.global_position.x, other.global_position.z)
				var acol: Color = GameConfig.get_team_color(other.team)
				draw_circle(apos, 6.5, Color(1.0, 1.0, 1.0, 0.95))
				draw_circle(apos, 4.5, acol)

		# Local player directional heading chevron
		var ppos: Vector2 = world_to_map(lp.global_position.x, lp.global_position.z)
		var fwd3: Vector3 = -lp.global_transform.basis.z
		var fwd2 := Vector2(fwd3.x, fwd3.z)
		if fwd2.length_squared() < 0.0001:
			fwd2 = Vector2(0.0, -1.0)
		else:
			fwd2 = fwd2.normalized()
		var right2 := Vector2(-fwd2.y, fwd2.x)

		var tip: Vector2 = ppos + fwd2 * 11.0
		var wing_l: Vector2 = ppos - fwd2 * 7.0 - right2 * 6.5
		var tail: Vector2 = ppos - fwd2 * 3.5
		var wing_r: Vector2 = ppos - fwd2 * 7.0 + right2 * 6.5
		var chevron := PackedVector2Array([tip, wing_l, tail, wing_r])
		draw_colored_polygon(chevron, Color(1.0, 0.88, 0.25, 1.0))
		var ch_outline := chevron.duplicate()
		ch_outline.append(tip)
		draw_polyline(ch_outline, Color(0.08, 0.08, 0.10, 0.98), 2.0)

	# Compass labels (N / S / E / W)
	if font != null:
		var c_fsz: int = 12
		var compass_entries: Array = [
			["N", Vector2(w * 0.5, 15.0)],
			["S", Vector2(w * 0.5, h - 7.0)],
			["W", Vector2(10.0, h * 0.5 + 4.0)],
			["E", Vector2(w - 11.0, h * 0.5 + 4.0)],
		]
		for entry in compass_entries:
			var ch: String = str(entry[0])
			var pt: Vector2 = entry[1]
			var cs: Vector2 = font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, c_fsz)
			draw_rect(Rect2(pt.x - cs.x * 0.5 - 3.0, pt.y - cs.y + 2.0, cs.x + 6.0, cs.y + 2.0), Color(0.05, 0.06, 0.08, 0.72), true)
			draw_string(font, Vector2(pt.x - cs.x * 0.5, pt.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, c_fsz, Color(0.95, 0.84, 0.48))

	# 200m scale bar (bottom-right)
	var bar_len: float = w * 0.20
	var bx1: float = w - 12.0
	var bx0: float = bx1 - bar_len
	var by: float = h - 14.0
	draw_rect(Rect2(bx0 - 4.0, by - 16.0, bar_len + 8.0, 22.0), Color(0.05, 0.06, 0.08, 0.72), true)
	draw_line(Vector2(bx0, by), Vector2(bx1, by), Color(0.95, 0.94, 0.90), 2.5)
	draw_line(Vector2(bx0, by - 4.0), Vector2(bx0, by + 2.0), Color(0.95, 0.94, 0.90), 2.0)
	draw_line(Vector2(bx1, by - 4.0), Vector2(bx1, by + 2.0), Color(0.95, 0.94, 0.90), 2.0)
	if font != null:
		var s_lbl: String = "200 m"
		var ss: Vector2 = font.get_string_size(s_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		draw_string(font, Vector2((bx0 + bx1) * 0.5 - ss.x * 0.5, by - 4.0), s_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.94, 0.90))

	# Crisp outer border frame
	draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), Color(0.75, 0.58, 0.28, 0.95), false, 2.0)
