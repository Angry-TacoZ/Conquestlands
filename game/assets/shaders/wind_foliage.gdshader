shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.07, 0.19, 0.05);
uniform vec3 tip_color : source_color = vec3(0.25, 0.43, 0.12);
uniform vec3 gust_highlight_color : source_color = vec3(0.40, 0.55, 0.17);
uniform vec3 backlight_color : source_color = vec3(0.32, 0.48, 0.14);
uniform bool ground_blades = false;
uniform sampler2D grass_heights : filter_linear, repeat_disable;
uniform float grid_spacing = 1.25;
uniform float blade_height = 0.50;
uniform vec2 wind_direction = vec2(0.85, 0.52);
uniform float wind_strength = 0.22;
uniform float wind_speed = 1.25;
uniform float gust_scale = 0.075;
uniform float flutter_strength = 0.050;
uniform float flutter_speed = 3.8;
uniform float gust_color_strength = 0.24;
uniform bool use_instance_color = true;
uniform float roughness_val = 0.64;
uniform float bump_strength = 0.42;
uniform int quality_level = 2; // 0 = Low shading, 1 = Medium 3D normals + backlight, 2 = High rib/vein bump + waxy sheen

varying float v_height;
varying float v_gust;
varying vec3 v_inst_tint;
varying vec2 v_uv;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	float h = clamp(VERTEX.y / max(blade_height, 0.05), 0.0, 1.0);
	v_height = h;
	v_uv = UV;
	v_inst_tint = use_instance_color ? COLOR.rgb : vec3(1.0);

	// Anchor first so sway never changes the sampled height. MODEL_MATRIX is yaw + scale.
	if (ground_blades && MODEL_MATRIX[1].y > 0.001) { // Skip hidden, harvested instances.
		vec3 root = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
		vec2 texel = root.xz / grid_spacing + 0.5;
		vec2 uv = 0.5 + texel / vec2(textureSize(grass_heights, 0));
		float ground = textureLod(grass_heights, uv, 0.0).r;
		// The terrain is triangulated. Extend only the foot below the filtered
		// surface so ridges between height samples don't expose flat cut ends.
		float burial = UV.y > 0.99 ? 0.15 : 0.035;
		VERTEX.y += (ground - root.y - burial) / MODEL_MATRIX[1].y;
	}

	// Skip wind math completely when Foliage Wind is set to Low (0.0)
	if (wind_strength <= 0.0001 && flutter_strength <= 0.0001) {
		v_gust = 0.0;
	} else {
		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float bend = h * h;

		vec2 w_dir = normalize(wind_direction);
		vec2 w_perp = vec2(-w_dir.y, w_dir.x);

		// Project world XZ onto wind-aligned coords so gusts sweep along w_dir
		vec2 aligned = vec2(dot(world_pos.xz, w_dir), dot(world_pos.xz, w_perp) * 0.42);
		vec2 gust_uv = aligned * gust_scale - vec2(TIME * wind_speed, TIME * wind_speed * 0.14);
		float n1 = value_noise(gust_uv);
		float n2 = value_noise(gust_uv * 2.15 + vec2(19.7, 7.3));
		float gust = smoothstep(0.24, 0.86, n1 * 0.72 + n2 * 0.28);

		float flutter_n = (value_noise(world_pos.xz * 1.65 + vec2(TIME * flutter_speed, -TIME * flutter_speed * 0.63)) - 0.5) * 2.0;
		float push = (0.18 + gust * 0.95) * wind_strength * bend;
		float flutter = flutter_n * flutter_strength * (h * h * h) * (0.45 + 0.55 * gust);
		vec2 disp_xz = w_dir * (push + flutter * 0.5) + w_perp * flutter;
		if (ground_blades) { disp_xz *= 0.55; }
		float droop = -length(disp_xz) * 0.28 * bend;

		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(disp_xz.x, droop, disp_xz.y);
		v_gust = gust;
	}
}

void fragment() {
	vec3 up_n = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 geo_n = FRONT_FACING ? NORMAL : -NORMAL;
	float u_centered = v_uv.x - 0.5;
	float tint_lum = dot(v_inst_tint, vec3(0.299, 0.587, 0.114));

	// Root-to-tip lush color gradient + ground contact AO
	vec3 col = mix(base_color, tip_color, smoothstep(0.04, 0.96, v_height)) * v_inst_tint;
	col *= mix(0.62, 1.0, smoothstep(0.0, 0.34, v_height));

	if (quality_level <= 0) {
		NORMAL = up_n;
		ROUGHNESS = 0.80;
		SPECULAR = 0.20;
	} else {
		// Longitudinal midrib & fine parallel vein relief from blade UV
		float midrib = exp(-(u_centered * u_centered) / 0.008);
		float veins = sin(v_uv.x * 28.0) * 0.5 + 0.5;
		float vein_shade = mix(0.90, 1.08, midrib * 0.55 + veins * 0.45);
		col *= mix(1.0, vein_shade, 0.55);

		vec3 base_n = normalize(mix(up_n, geo_n, ground_blades ? 0.27 : 0.58));
		if (quality_level >= 2) {
			// High: procedural tangent-space bump across the blade V-crease and parallel veins
			float crease_slope = sin(v_uv.x * 3.14159265) * sign(u_centered);
			float vein_slope = cos(v_uv.x * 28.0) * 0.32;
			float tip_slope = (0.5 - v_height) * 0.18;
			float relief = ground_blades ? bump_strength * 0.25 : bump_strength;
			vec3 t_dir = normalize(TANGENT);
			vec3 b_dir = normalize(BINORMAL);
			NORMAL = normalize(base_n + t_dir * ((crease_slope * 0.72 + vein_slope) * relief) + b_dir * (tip_slope * relief));
			ROUGHNESS = mix(0.86, 0.46, smoothstep(0.08, 0.78, v_height)) * mix(1.08, 0.88, veins);
			SPECULAR = ground_blades ? 0.18 : 0.42;
			BACKLIGHT = backlight_color * (0.72 + 0.28 * v_gust) * smoothstep(0.12, 0.95, v_height) * clamp(tint_lum, 0.25, 1.0);
		} else {
			NORMAL = base_n;
			ROUGHNESS = roughness_val;
			SPECULAR = 0.30;
			BACKLIGHT = backlight_color * 0.45 * smoothstep(0.15, 0.95, v_height) * clamp(tint_lum, 0.25, 1.0);
		}
	}

	float gust_lit = v_gust * smoothstep(0.18, 1.0, v_height) * gust_color_strength * clamp(tint_lum, 0.0, 1.0);
	col = mix(col, max(col * 1.14, gust_highlight_color * clamp(tint_lum, 0.15, 1.0)), gust_lit);
	ALBEDO = col;
	METALLIC = 0.0;
}
