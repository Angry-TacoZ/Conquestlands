extends RefCounted
class_name TerrainMath

## Deterministic, strictly point-symmetric (eval(x, z) == eval(-x, -z)) 1 km x 1 km valley heightmap,
## meandering forest river forming a full 360-degree moat around Central Citadel Island, dirt trails, and plateaus.

const WATER_LEVEL: float = 0.0
const ISLAND_RING_RADIUS: float = 48.0
const RIVER_HALF_WIDTH: float = 11.5
const RIVER_BANK_WIDTH: float = 18.0
const TRAIL_HALF_WIDTH: float = 4.6

const PLATEAUS := [
	# [x, z, target_height, flat_radius, blend_radius]
	[0.0, 0.0, 3.6, 36.0, 50.0],        # Central Citadel River Island (flat past inner bank -> zero crater rim)
	[-71.0, 0.0, 3.2, 8.0, 18.0],       # West Bridge Landing Pad
	[71.0, 0.0, 3.2, 8.0, 18.0],        # East Bridge Landing Pad
	[-400.0, 0.0, 10.5, 22.0, 44.0],    # Crimson Base Camp
	[400.0, 0.0, 10.5, 22.0, 44.0],     # Cobalt Base Camp
	[-230.0, -25.0, 11.5, 18.0, 38.0],  # West Outpost
	[230.0, 25.0, 11.5, 18.0, 38.0],    # East Outpost
	[-25.0, -245.0, 14.5, 18.0, 38.0],  # Timber Ridge
	[25.0, 245.0, 14.5, 18.0, 38.0],    # Quarry Basin
]

const TRAIL_SEGMENTS := [
	[Vector2(-400.0, 0.0), Vector2(-230.0, -25.0)],
	[Vector2(-230.0, -25.0), Vector2(-69.0, 0.0)],
	[Vector2(-27.0, 0.0), Vector2(27.0, 0.0)],
	[Vector2(69.0, 0.0), Vector2(230.0, 25.0)],
	[Vector2(230.0, 25.0), Vector2(400.0, 0.0)],
	[Vector2(-74.0, 0.0), Vector2(-58.0, 115.0)],
	[Vector2(-58.0, 115.0), Vector2(25.0, 245.0)],
	[Vector2(74.0, 0.0), Vector2(58.0, -115.0)],
	[Vector2(58.0, -115.0), Vector2(-25.0, -245.0)],
]


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func get_river_center_x(z: float) -> float:
	# Odd function -> cx(-z) == -cx(z), straightening cleanly into x=0 around the Central Citadel Island basin
	var meander_env: float = _smoothstep(65.0, 175.0, absf(z))
	return (155.0 * sin(z * 0.0072) + 46.0 * sin(z * 0.0185)) * meander_env


static func get_river_signed_distance(x: float, z: float) -> float:
	# Complete 360-degree circular river moat around Central Citadel Island
	var r: float = sqrt(x * x + z * z)
	var ring_d: float = absf(r - ISLAND_RING_RADIUS)

	# North & South river stems joining the circular moat cleanly at (0, -ISLAND_RING_RADIUS) and (0, +ISLAND_RING_RADIUS)
	var main_stem_d: float
	if absf(z) >= ISLAND_RING_RADIUS:
		main_stem_d = absf(x - get_river_center_x(z))
	else:
		main_stem_d = Vector2(x, ISLAND_RING_RADIUS - absf(z)).length()
	return minf(ring_d, main_stem_d)


static func get_trail_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best: float = 99999.0
	for seg in TRAIL_SEGMENTS:
		var d: float = _dist_to_segment(p, seg[0], seg[1])
		if d < best:
			best = d
	return best


static func get_height(x: float, z: float) -> float:
	# Strictly even/point-symmetric multi-octave rolling forest hills: cos(-u) == cos(u) (no phase shift!)
	var h: float = 10.6
	h += 4.2 * cos(x * 0.0075 + z * 0.0052)
	h += 3.1 * cos(x * 0.0118 - z * 0.0094)
	h += 2.0 * cos(x * 0.0210 + z * 0.0175)
	h += 1.0 * cos(x * 0.0390 - z * 0.0340)
	h += 0.45 * cos(x * 0.0720 + z * 0.0680)
	# Subtle symmetric valley elevation rise away from center
	var radial: float = sqrt(x * x + z * z)
	h += _smoothstep(180.0, 480.0, radial) * 4.5

	# Flatten buildable plateaus smoothly for both Base Camps and all 5 Territory Nodes
	for pl in PLATEAUS:
		var dx: float = x - float(pl[0])
		var dz: float = z - float(pl[1])
		var d: float = sqrt(dx * dx + dz * dz)
		var flat_r: float = float(pl[3])
		var blend_r: float = float(pl[4])
		if d < blend_r:
			var w: float = 1.0 - _smoothstep(flat_r, blend_r, d)
			h = lerpf(h, float(pl[2]), w)

	# Two-stage gentle grassy river valley + deep continuous 360-degree river channel
	var citadel_r: float = sqrt(x * x + z * z)
	var river_d: float = get_river_signed_distance(x, z)
	# Stage A: wide gentle grassy valley sloping down from rolling hills over 17.5..92m
	var valley_w: float = 1.0 - _smoothstep(17.5, 92.0, river_d)
	h = lerpf(h, minf(h, 2.8 + 0.025 * river_d), valley_w * 0.85)
	# Stage B: deep continuous river channel around island & main valley (smooth grassy bank)
	var channel_w: float = 1.0 - _smoothstep(9.0, 18.5, river_d)
	h = lerpf(h, -2.4, channel_w)

	# Lock the flat inner island cap cleanly at 3.6m (shoreline descends smoothly outside r=26m)
	var cap_w: float = 1.0 - _smoothstep(26.0, 30.0, citadel_r)
	h = lerpf(h, 3.6, cap_w)

	# Ensure non-river dry meadow stays >= +1.8m so Water plane at y=0.0 never pokes through meadows
	if river_d >= 18.5 and citadel_r >= 30.0:
		h = maxf(h, 1.8)

	# Frame the 1 km x 1 km arena with scenic surrounding alpine mountain ridges
	var box_edge: float = maxf(absf(x), absf(z))
	if box_edge > 480.0:
		var m_t: float = _smoothstep(480.0, 625.0, box_edge)
		var ridge_noise: float = 0.72 + 0.28 * cos(x * 0.017 - z * 0.019) + 0.16 * cos(x * 0.036 + z * 0.031)
		h += m_t * m_t * 42.0 * ridge_noise

	return h


static func is_in_river(x: float, z: float, margin: float = 0.0) -> bool:
	return get_height(x, z) < WATER_LEVEL + margin
