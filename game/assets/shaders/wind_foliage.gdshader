shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.11, 0.27, 0.08);
uniform vec3 tip_color : source_color = vec3(0.38, 0.60, 0.18);
uniform vec3 gust_highlight_color : source_color = vec3(0.70, 0.84, 0.34);
uniform float blade_height = 0.50;
uniform vec2 wind_direction = vec2(0.85, 0.52);
uniform float wind_strength = 0.26;
uniform float wind_speed = 1.35;
uniform float gust_scale = 0.075;
uniform float flutter_strength = 0.055;
uniform float flutter_speed = 3.8;
uniform float gust_color_strength = 0.40;
uniform bool use_instance_color = true;
uniform float roughness_val = 0.74;

varying float v_height;
varying float v_gust;
varying vec3 v_inst_tint;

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
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / max(blade_height, 0.05), 0.0, 1.0);
	float bend = h * h;

	vec2 w_dir = normalize(wind_direction);
	vec2 w_perp = vec2(-w_dir.y, w_dir.x);

	// Project world XZ onto wind-aligned coords so gusts form sweeping bands moving along w_dir
	vec2 aligned = vec2(dot(world_pos.xz, w_dir), dot(world_pos.xz, w_perp) * 0.42);
	vec2 gust_uv = aligned * gust_scale - vec2(TIME * wind_speed, TIME * wind_speed * 0.14);
	float n1 = value_noise(gust_uv);
	float n2 = value_noise(gust_uv * 2.15 + vec2(19.7, 7.3));
	float gust = smoothstep(0.24, 0.86, n1 * 0.72 + n2 * 0.28);

	// Ambient lean + moving gust push + faster tip flutter + arc droop
	float flutter_n = (value_noise(world_pos.xz * 1.65 + vec2(TIME * flutter_speed, -TIME * flutter_speed * 0.63)) - 0.5) * 2.0;
	float push = (0.18 + gust * 0.95) * wind_strength * bend;
	float flutter = flutter_n * flutter_strength * (h * h * h) * (0.45 + 0.55 * gust);
	vec2 disp_xz = w_dir * (push + flutter * 0.5) + w_perp * flutter;
	float droop = -length(disp_xz) * 0.28 * bend;

	// Transform unified world-space wind displacement back into rotated/scaled instance space
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(disp_xz.x, droop, disp_xz.y);

	v_height = h;
	v_gust = gust;
	v_inst_tint = use_instance_color ? COLOR.rgb : vec3(1.0);
}

void fragment() {
	// Set skyward normal in fragment() (after Godot's cull_disabled back-face flip) so both sides shade evenly
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 col = mix(base_color, tip_color, smoothstep(0.04, 0.96, v_height)) * v_inst_tint;
	col *= mix(0.74, 1.0, smoothstep(0.0, 0.28, v_height));
	float tint_lum = dot(v_inst_tint, vec3(0.299, 0.587, 0.114));
	float gust_lit = v_gust * smoothstep(0.18, 1.0, v_height) * gust_color_strength * clamp(tint_lum, 0.0, 1.0);
	col = mix(col, max(col * 1.14, gust_highlight_color * clamp(tint_lum, 0.15, 1.0)), gust_lit);
	ALBEDO = col;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
}
