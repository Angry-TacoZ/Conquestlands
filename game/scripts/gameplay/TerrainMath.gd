extends RefCounted
class_name TerrainMath

## Deterministic, strictly point-symmetric (eval(x, z) == eval(-x, -z)) 1 km x 1 km valley heightmap,
## meandering forest river (forking cleanly around Central Citadel Island), dirt trails, and plateaus.

const WATER_LEVEL: float = 0.0
const RIVER_HALF_WIDTH: float = 11.5
const RIVER_BANK_WIDTH: float = 18.0
const TRAIL_HALF_WIDTH: float = 4.6

const PLATEAUS := [
	# [x, z, target_height, flat_radius, blend_radius]
	[0.0, 0.0, 3.6, 18.0, 28.0],        # Central Citadel River Island
	[-400.0, 0.0, 10.5, 22.0, 44.0],    # Crimson Base Camp
	[400.0, 0.0, 10.5, 22.0, 44.0],     # Cobalt Base Camp
	[-230.0, -25.0, 11.5, 18.0, 38.0],  # West Outpost
	[230.0, 25.0, 11.5, 18.0, 38.0],    # East Outpost
	[-25.0, -245.0, 14.5, 18.0, 38.0],  # Timber Ridge
	[25.0, 245.0, 14.5, 18.0, 38.0],    # Quarry Basin
]

const TRAIL_SEGMENTS := [
	[Vector2(-400.0, 0.0), Vector2(-230.0, -25.0)],
	[Vector2(-230.0, -25.0), Vector2(-58.0, 0.0)],
	[Vector2(-58.0, 0.0), Vector2(0.0, 0.0)],
	[Vector2(0.0, 0.0), Vector2(58.0, 0.0)],
	[Vector2(58.0, 0.0), Vector2(230.0, 25.0)],
	[Vector2(230.0, 25.0), Vector2(400.0, 0.0)],
	[Vector2(0.0, 0.0), Vector2(-25.0, -245.0)],
	[Vector2(0.0, 0.0), Vector2(25.0, 245.0)],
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
	# Odd function -> cx(-z) == -cx(z), guaranteeing exact point symmetry of the meandering valley river
	return 155.0 * sin(z * 0.0072) + 46.0 * sin(z * 0.0185)


static func get_river_signed_distance(x: float, z: float) -> float:
	var cx: float = get_river_center_x(z)
	var main_d: float = absf(x - cx)

	# Smoothly fork symmetrically around Central Citadel Island (|z| < 96m -> passes through (+-44, 0))
	var az: float = absf(z)
	if az < 96.0:
		var fork_env: float = 1.0 - _smoothstep(24.0, 92.0, az)
		var island_offset: float = 44.0 * fork_env
		var d_west: float = absf(x - (cx - island_offset))
		var d_east: float = absf(x - (cx + island_offset))
		var fork_d: float = minf(d_west, d_east)
		# Keep the island fork channels active near z=0 and smoothly merge back into main_d
		var blend: float = _smoothstep(0.0, 28.0, 96.0 - az)
		return lerpf(main_d, fork_d, blend)
	return main_d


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

	# Smooth Citadel Island mask so there is zero vertical seam around (0, 0)
	var citadel_r: float = sqrt(x * x + z * z)
	var island_w: float = 1.0 - _smoothstep(18.0, 32.0, citadel_r)

	# Two-stage gentle grassy river valley + smooth channel carve
	var river_d: float = get_river_signed_distance(x, z)
	var trail_d: float = get_trail_distance(x, z)
	# Stage A: wide gentle grassy valley sloping down from rolling hills over 18..95m
	var valley_w: float = (1.0 - _smoothstep(18.0, 95.0, river_d)) * (1.0 - island_w)
	h = lerpf(h, minf(h, 2.8 + 0.025 * river_d), valley_w * 0.85)
	# Stage B: smooth river channel carving down from grassy bank to riverbed (-2.2m, or -0.55m at fords)
	var channel_w: float = (1.0 - _smoothstep(6.0, 18.0, river_d)) * (1.0 - island_w)
	var bed_h: float = -0.55 if (trail_d < 8.5 and absf(z) > 22.0) else -2.2
	h = lerpf(h, bed_h, channel_w)

	# Smoothly blend elevated Central Citadel Island back in over the island mask
	h = lerpf(h, 3.6, island_w)

	# Ensure non-river dry meadow stays >= +1.8m so Water plane at y=0.0 never pokes through meadows
	if river_d >= 18.0 and citadel_r >= 32.0:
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
