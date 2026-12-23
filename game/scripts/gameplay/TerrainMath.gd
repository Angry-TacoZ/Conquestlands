extends RefCounted
class_name TerrainMath

## Deterministic 1 km x 1 km watershed matching James's reference map:
## Mountains in the far north -> rolling hills & valleys in the center -> near-coastal plain in the south.
## Sloped river + NW & East tributaries flow south around the 360-degree Central Citadel Island at (0, 60).

const ISLAND_CENTER := Vector2(0.0, 60.0)
const ISLAND_RING_RADIUS: float = 48.0
const ISLAND_WATER_LEVEL: float = 9.0
const WATER_LEVEL: float = 9.0
const RIVER_HALF_WIDTH: float = 11.5
const RIVER_BANK_WIDTH: float = 18.0
const TRAIL_HALF_WIDTH: float = 4.6

const MAIN_RIVER_NORTH: Array[Vector2] = [
	Vector2(-35.0, -620.0),
	Vector2(-42.0, -500.0),
	Vector2(-72.0, -390.0),
	Vector2(-98.0, -280.0),
	Vector2(-82.0, -165.0),
	Vector2(-48.0, -65.0),
	Vector2(-18.0, -10.0),
	Vector2(0.0, 12.0),
]

const MAIN_RIVER_SOUTH: Array[Vector2] = [
	Vector2(0.0, 108.0),
	Vector2(28.0, 165.0),
	Vector2(72.0, 225.0),
	Vector2(78.0, 310.0),
	Vector2(60.0, 410.0),
	Vector2(38.0, 515.0),
	Vector2(28.0, 630.0),
]

const NW_TRIB_PTS: Array[Vector2] = [
	Vector2(-425.0, -580.0),
	Vector2(-395.0, -490.0),
	Vector2(-345.0, -390.0),
	Vector2(-310.0, -295.0),
	Vector2(-260.0, -225.0),
	Vector2(-195.0, -175.0),
	Vector2(-125.0, -135.0),
	Vector2(-68.0, -95.0),
	Vector2(-48.0, -65.0),
]

const EAST_TRIB_PTS: Array[Vector2] = [
	Vector2(455.0, -580.0),
	Vector2(425.0, -485.0),
	Vector2(355.0, -365.0),
	Vector2(375.0, -245.0),
	Vector2(350.0, -135.0),
	Vector2(285.0, -35.0),
	Vector2(215.0, 58.0),
	Vector2(165.0, 130.0),
	Vector2(126.0, 178.0),
	Vector2(72.0, 225.0),
]

const PLATEAUS := [
	# [x, z, target_height, flat_radius, blend_radius]
	[0.0, 60.0, 12.6, 36.0, 50.0],       # Central Citadel Island (flat past inner bank -> zero crater rim)
	[-71.0, 60.0, 12.2, 8.0, 18.0],      # West Citadel Bridge Landing Pad
	[71.0, 60.0, 12.2, 8.0, 18.0],       # East Citadel Bridge Landing Pad
	[197.0, 59.0, 11.5, 6.0, 14.0],      # East Trib Main Bridge (West Pad)
	[233.0, 59.0, 11.5, 6.0, 14.0],      # East Trib Main Bridge (East Pad)
	[114.0, 155.0, 10.8, 6.0, 14.0],     # East Trib South Bridge (North Pad)
	[140.0, 200.0, 10.2, 6.0, 14.0],     # East Trib South Bridge (South Pad)
	[-425.0, 50.0, 15.0, 22.0, 44.0],    # Crimson Base Camp
	[425.0, 50.0, 15.0, 22.0, 44.0],     # Cobalt Base Camp
	[-335.0, -285.0, 22.5, 18.0, 38.0],  # Highland Creek (NW Node)
	[185.0, -240.0, 23.0, 18.0, 38.0],   # Timber Ridge (NE Node)
	[-275.0, 335.0, 8.2, 18.0, 38.0],    # Southwood Glade (SW Node)
	[230.0, 310.0, 8.8, 18.0, 38.0],     # Coastal Crossing (SE Node)
]

const TRAIL_SEGMENTS := [
	# West Main -> Island -> East Main (broken over bridge water spans)
	[Vector2(-425.0, 50.0), Vector2(-71.0, 60.0)],
	[Vector2(-27.0, 60.0), Vector2(27.0, 60.0)],
	[Vector2(71.0, 60.0), Vector2(197.0, 59.0)],
	[Vector2(233.0, 59.0), Vector2(425.0, 50.0)],
	# NW Branch (West hub -> Highland Creek)
	[Vector2(-71.0, 60.0), Vector2(-150.0, -35.0)],
	[Vector2(-150.0, -35.0), Vector2(-255.0, -145.0)],
	[Vector2(-255.0, -145.0), Vector2(-308.0, -235.0)],
	[Vector2(-308.0, -235.0), Vector2(-335.0, -285.0)],
	# SW Branch (West hub -> Southwood Glade)
	[Vector2(-71.0, 60.0), Vector2(-118.0, 132.0)],
	[Vector2(-118.0, 132.0), Vector2(-202.0, 232.0)],
	[Vector2(-202.0, 232.0), Vector2(-275.0, 335.0)],
	# NE Branch (East hub -> Timber Ridge)
	[Vector2(74.0, 60.0), Vector2(112.0, -45.0)],
	[Vector2(112.0, -45.0), Vector2(145.0, -155.0)],
	[Vector2(145.0, -155.0), Vector2(185.0, -240.0)],
	# SE Branch (East hub -> EastTribBridge_South -> Coastal Crossing)
	[Vector2(74.0, 60.0), Vector2(114.0, 155.0)],
	[Vector2(140.0, 200.0), Vector2(182.0, 268.0)],
	[Vector2(182.0, 268.0), Vector2(230.0, 310.0)],
]

# Dark-green dense mixed forest metaball lobes: [cx, cz, rx, rz, weight]
const FOREST_PATCHES := [
	# Giant NE Forest (around Timber Ridge)
	[155.0, -225.0, 165.0, 165.0, 1.05],
	[240.0, -185.0, 115.0, 125.0, 0.98],
	[70.0, -255.0, 115.0, 120.0, 0.96],
	# Large NW Mountain Forest (between NW tributary & Main River)
	[-200.0, -345.0, 115.0, 135.0, 1.02],
	[-130.0, -210.0, 75.0, 95.0, 0.96],
	# Large SW Forest (south of West road, east of SW node)
	[-130.0, 295.0, 135.0, 150.0, 1.04],
	[-185.0, 225.0, 90.0, 85.0, 0.95],
	# Mid-West Copse (north of Crimson Base)
	[-340.0, -70.0, 72.0, 95.0, 0.95],
	# West & SW Rim Woods
	[-460.0, 260.0, 70.0, 190.0, 0.98],
	[-385.0, 455.0, 135.0, 75.0, 0.98],
	# East / Cobalt Woods
	[375.0, 195.0, 115.0, 155.0, 1.02],
	[425.0, 75.0, 75.0, 75.0, 0.94],
	# South-Central Groves (east of lower main river)
	[78.0, 130.0, 38.0, 38.0, 0.95],
	[138.0, 365.0, 58.0, 95.0, 0.98],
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


static func _dist_to_polyline(p: Vector2, pts: Array[Vector2]) -> float:
	var best: float = 99999.0
	for i in range(pts.size() - 1):
		var d: float = _dist_to_segment(p, pts[i], pts[i + 1])
		if d < best:
			best = d
	return best


static func get_water_level(_x: float, z: float) -> float:
	# Flat 9.0m across the Citadel Island ring (z in [6, 114]), rising north toward mountains and dropping south toward coastal plain
	var dz_n: float = maxf(0.0, 6.0 - z)
	var north_rise: float = (dz_n * dz_n) / (dz_n + 45.0) * 0.025
	var dz_s: float = maxf(0.0, z - 114.0)
	var south_drop: float = (dz_s * dz_s) / (dz_s + 45.0) * 0.017
	return ISLAND_WATER_LEVEL + north_rise - south_drop


static func get_main_river_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var ring_d: float = absf(p.distance_to(ISLAND_CENTER) - ISLAND_RING_RADIUS)
	var north_d: float = _dist_to_polyline(p, MAIN_RIVER_NORTH)
	var south_d: float = _dist_to_polyline(p, MAIN_RIVER_SOUTH)
	return minf(ring_d, minf(north_d, south_d))


static func get_tributary_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var nw_d: float = _dist_to_polyline(p, NW_TRIB_PTS)
	var e_d: float = _dist_to_polyline(p, EAST_TRIB_PTS)
	return minf(nw_d, e_d)


static func get_river_signed_distance(x: float, z: float) -> float:
	return minf(get_main_river_distance(x, z), get_tributary_distance(x, z) * 1.55)


static func _closest_on_polyline(p: Vector2, pts: Array[Vector2]) -> Dictionary:
	var best_d: float = 99999.0
	var best: Dictionary = {"dist": best_d, "point": p, "dir": Vector2(0.0, 1.0), "across": 0.0, "along": 0.0}
	var cum: float = 0.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab: Vector2 = b - a
		var seg_len: float = ab.length()
		if seg_len < 0.0001:
			continue
		var dir: Vector2 = ab / seg_len
		var t: float = clampf((p - a).dot(ab) / (seg_len * seg_len), 0.0, 1.0)
		var cp: Vector2 = a + ab * t
		var d: float = p.distance_to(cp)
		if d < best_d:
			best_d = d
			var perp := Vector2(-dir.y, dir.x)
			best = {"dist": d, "point": cp, "dir": dir, "across": (p - a).dot(perp), "along": cum + t * seg_len}
		cum += seg_len
	return best


static func get_flow_at(x: float, z: float) -> Dictionary:
	# Downstream flow field for the water shader: nearest river reach wins.
	# Reach polylines are listed upstream -> downstream. The island ring is
	# analytic: flow splits at the north point and runs south on both
	# sides, rejoining at the south point (along is continuous there).
	var p := Vector2(x, z)
	var best: Dictionary = _closest_on_polyline(p, MAIN_RIVER_NORTH)
	var best_speed: float = 0.9
	var best_half: float = 11.5
	for cand: Array in [[MAIN_RIVER_SOUTH, 0.9, 11.5], [NW_TRIB_PTS, 0.6, 7.0], [EAST_TRIB_PTS, 0.6, 7.0]]:
		var c: Dictionary = _closest_on_polyline(p, cand[0])
		if float(c["dist"]) < float(best["dist"]):
			best = c
			best_speed = float(cand[1])
			best_half = float(cand[2])
	var rel: Vector2 = p - ISLAND_CENTER
	var rlen: float = rel.length()
	var rdir: Vector2 = rel / rlen if rlen > 0.001 else Vector2(0.0, -1.0)
	var ring_d: float = absf(rlen - ISLAND_RING_RADIUS)
	if ring_d < float(best["dist"]):
		var tangent := Vector2(-rdir.y, rdir.x)
		if tangent.y < 0.0 or (tangent.y == 0.0 and tangent.x < 0.0):
			tangent = -tangent
		var phi: float = fmod(atan2(rel.y, rel.x) + PI * 0.5, TAU)
		if phi < 0.0:
			phi += TAU
		var ring_along: float = (phi if phi <= PI else TAU - phi) * ISLAND_RING_RADIUS
		best = {"dist": ring_d, "point": ISLAND_CENTER + rdir * ISLAND_RING_RADIUS, "dir": tangent, "across": rlen - ISLAND_RING_RADIUS, "along": ring_along}
		best_speed = 0.4
		best_half = 11.5
	return {"dir": best["dir"], "across": float(best["across"]), "along": float(best["along"]), "speed": best_speed, "half_width": best_half}


static func get_trail_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best: float = 99999.0
	for seg in TRAIL_SEGMENTS:
		var d: float = _dist_to_segment(p, seg[0], seg[1])
		if d < best:
			best = d
	return best


static func get_forest_density(x: float, z: float) -> float:
	var best: float = 0.0
	for patch in FOREST_PATCHES:
		# Bounding reject: outside this box the normalized distance
		# squared exceeds the 1.35 cutoff below, so the result is unchanged.
		if absf(x - float(patch[0])) > absf(float(patch[2])) * 1.162:
			continue
		if absf(z - float(patch[1])) > absf(float(patch[3])) * 1.162:
			continue
		var dx: float = (x - float(patch[0])) / float(patch[2])
		var dz: float = (z - float(patch[1])) / float(patch[3])
		var d_sq: float = dx * dx + dz * dz
		if d_sq < 1.35:
			var falloff: float = (1.0 - _smoothstep(0.42, 1.15, sqrt(d_sq))) * float(patch[4])
			if falloff > best:
				best = falloff
	var edge_noise: float = 0.12 * sin(x * 0.023) * cos(z * 0.021) + 0.06 * cos(x * 0.041 + z * 0.037)
	return clampf(best + (edge_noise if best > 0.05 else 0.0), 0.0, 1.0)


static func get_height(x: float, z: float) -> float:
	var water_y: float = get_water_level(x, z)
	var t_north: float = clampf((500.0 - z) / 1000.0, 0.0, 1.0)

	# Macro north-to-south slope: northern highlands -> central rolling valley -> southern coastal plain
	var h: float = water_y + 3.4 + 4.8 * t_north

	# Multi-octave rolling hills scaled by latitude (rugged north, gentle center, calm coastal plain south)
	var hill_amp: float = 0.28 + 1.05 * t_north
	var hills: float = 0.0
	hills += 4.0 * cos(x * 0.0075 + z * 0.0052)
	hills += 2.8 * cos(x * 0.0118 - z * 0.0094)
	hills += 1.7 * cos(x * 0.0210 + z * 0.0175)
	hills += 0.9 * cos(x * 0.0390 - z * 0.0340)
	hills += 0.4 * cos(x * 0.0720 + z * 0.0680)
	h += hills * hill_amp

	# Compute waterway distances early for mountain gorge passes & carving
	var main_d: float = get_main_river_distance(x, z)
	var trib_d: float = get_tributary_distance(x, z)
	var pass_mask: float = _smoothstep(22.0, 75.0, minf(main_d, trib_d))

	# Dramatic far-north mountain range (ramping z < -310, alpine peaks near z = -460..-620)
	if z < -310.0:
		var m_t: float = _smoothstep(-310.0, -560.0, z)
		var peak_noise: float = 0.72 + 0.30 * cos(x * 0.014 + z * 0.011) + 0.22 * cos(x * 0.029 - z * 0.024)
		h += m_t * m_t * 52.0 * peak_noise * pass_mask

	# Side rim ridges high in the north, tapering gently to open coastal plain in the south
	var side_edge: float = absf(x)
	if side_edge > 475.0:
		var s_t: float = _smoothstep(475.0, 625.0, side_edge)
		var s_noise: float = 0.72 + 0.28 * cos(x * 0.017 - z * 0.019) + 0.16 * cos(x * 0.036 + z * 0.031)
		h += s_t * s_t * 36.0 * s_noise * (0.18 + 0.82 * t_north) * pass_mask

	# Flatten buildable plateaus smoothly for Base Camps, Bridge Pads, and all 5 Territory Nodes
	for pl in PLATEAUS:
		var dx: float = x - float(pl[0])
		var dz: float = z - float(pl[1])
		var flat_r: float = float(pl[3])
		var blend_r: float = float(pl[4])
		# Bounding reject: beyond blend_r the weight below is zero.
		if absf(dx) > blend_r or absf(dz) > blend_r:
			continue
		var d: float = sqrt(dx * dx + dz * dz)
		if d < blend_r:
			var w: float = 1.0 - _smoothstep(flat_r, blend_r, d)
			h = lerpf(h, float(pl[2]), w)

	# Carve main river & 360-degree island moat relative to local water_y
	var main_valley_w: float = 1.0 - _smoothstep(17.5, 90.0, main_d)
	h = lerpf(h, minf(h, water_y + 2.8 + 0.025 * main_d), main_valley_w * 0.85)
	var main_channel_w: float = 1.0 - _smoothstep(9.0, 18.5, main_d)
	h = lerpf(h, water_y - 2.4, main_channel_w)

	# Carve narrower NW & East tributaries relative to local water_y
	var trib_valley_w: float = 1.0 - _smoothstep(10.5, 48.0, trib_d)
	h = lerpf(h, minf(h, water_y + 2.2 + 0.03 * trib_d), trib_valley_w * 0.82)
	var trib_channel_w: float = 1.0 - _smoothstep(4.2, 10.5, trib_d)
	h = lerpf(h, water_y - 1.5, trib_channel_w)

	# Lock the flat inner Central Citadel Island cap cleanly at 12.6m (shoreline descends smoothly outside r=26m)
	var citadel_r: float = Vector2(x, z).distance_to(ISLAND_CENTER)
	var cap_w: float = 1.0 - _smoothstep(26.0, 30.0, citadel_r)
	h = lerpf(h, ISLAND_WATER_LEVEL + 3.6, cap_w)

	# Subtle Appalachian forest micro-relief (shallow depressions, small ridges, drainage swales)
	var relief_mask: float = _smoothstep(20.0, 42.0, minf(main_d, trib_d))
	relief_mask *= _smoothstep(6.0, 14.0, get_trail_distance(x, z))
	for pl in PLATEAUS:
		var pdx: float = x - float(pl[0])
		var pdz: float = z - float(pl[1])
		var p_blend: float = float(pl[4])
		# Bounding reject: beyond blend+12 the factor below is 1.0.
		if absf(pdx) > p_blend + 12.0 or absf(pdz) > p_blend + 12.0:
			continue
		var pd: float = sqrt(pdx * pdx + pdz * pdz)
		if pd < p_blend + 12.0:
			relief_mask *= _smoothstep(float(pl[3]) + 2.0, p_blend + 12.0, pd)
	if relief_mask > 0.001:
		var micro: float = 0.55 * sin(x * 0.095 + z * 0.068) + 0.35 * cos(x * 0.165 - z * 0.145)
		var ridge: float = 0.28 * sin(x * 0.23 - z * 0.19)
		var swale: float = maxf(0.0, sin(x * 0.048 + z * 0.036 + 0.8 * cos(z * 0.025)) - 0.58)
		h += (micro + ridge - swale * 1.45) * relief_mask

	# Ensure dry meadow stays >= local water_y + 1.8m so sloped water plane never pokes through land
	if main_d >= 18.5 and trib_d >= 10.5 and citadel_r >= 30.0:
		h = maxf(h, water_y + 1.8)

	return h


static func get_moisture(x: float, z: float) -> float:
	var river_d: float = minf(get_main_river_distance(x, z), get_tributary_distance(x, z))
	var near_water: float = clampf(1.0 - river_d / 55.0, 0.0, 1.0)
	var swale: float = maxf(0.0, sin(x * 0.048 + z * 0.036 + 0.8 * cos(z * 0.025)) - 0.45) * 1.4
	var local_m: float = 0.36 + 0.26 * cos(x * 0.028 - z * 0.031)
	return clampf(maxf(near_water * 0.92, local_m + swale * 0.55), 0.0, 1.0)


static func is_in_river(x: float, z: float, margin: float = 0.0) -> bool:
	return get_height(x, z) < get_water_level(x, z) + margin
