shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.18, 0.50, 0.48);
uniform vec3 deep_color : source_color = vec3(0.05, 0.18, 0.28);
uniform vec3 foam_color : source_color = vec3(0.90, 0.96, 0.98);
uniform float flow_speed = 0.055;
uniform float wave_scale = 0.095;
uniform float depth_fade = 0.65;
uniform float foam_width = 0.48;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Subtle living river surface undulation
	float ripple = (vnoise(v_world_pos.xz * 0.14 + vec2(0.0, -TIME * 0.85)) - 0.5) * 0.09;
	VERTEX.y += ripple;
}

void fragment() {
	vec2 uv1 = v_world_pos.xz * wave_scale + vec2(TIME * flow_speed * 0.45, -TIME * flow_speed * 2.1);
	vec2 uv2 = v_world_pos.xz * (wave_scale * 2.1) + vec2(-TIME * flow_speed * 0.85, -TIME * flow_speed * 1.45);
	float n1 = vnoise(uv1);
	float n2 = vnoise(uv2);
	float wave = (n1 * 0.6 + n2 * 0.4);

	// Dual scrolling ripple normal perturbation
	float eps = 0.25;
	float nx = (vnoise(uv1 + vec2(eps, 0.0)) - n1) * 0.6 + (vnoise(uv2 + vec2(eps, 0.0)) - n2) * 0.4;
	float nz = (vnoise(uv1 + vec2(0.0, eps)) - n1) * 0.6 + (vnoise(uv2 + vec2(0.0, eps)) - n2) * 0.4;
	vec3 world_n = normalize(vec3(-nx * 1.6, 1.0, -nz * 1.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Linearized depth behind water surface (Forward+ depth buffer)
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	view_scene.xyz /= view_scene.w;
	float water_depth = max(0.0, -view_scene.z + VERTEX.z);

	// Beer-Lambert shallow->deep color tint + subtle shoreline screen refraction
	vec2 refract_uv = clamp(SCREEN_UV + vec2(nx, nz) * 0.012 * clamp(water_depth, 0.0, 1.0), vec2(0.002), vec2(0.998));
	vec3 bg_col = texture(screen_tex, refract_uv).rgb;

	float beer = 1.0 - exp(-water_depth * depth_fade);
	vec3 water_tint = mix(shallow_color, deep_color, clamp(beer, 0.0, 1.0));
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 sky_refl = vec3(0.56, 0.72, 0.90);

	// Crisp animated shoreline foam
	float foam_edge = 1.0 - smoothstep(0.0, foam_width + wave * 0.22, water_depth);
	float foam_mask = smoothstep(0.32, 0.72, foam_edge * (0.65 + 0.55 * wave));

	vec3 col = mix(bg_col, water_tint, clamp(0.28 + beer * 0.62, 0.0, 0.92));
	col = mix(col, sky_refl, fresnel * 0.45);
	col = mix(col, foam_color, foam_mask * 0.85);

	ALBEDO = col;
	ROUGHNESS = mix(0.08, 0.55, foam_mask);
	SPECULAR = 0.65;
	ALPHA = clamp(0.68 + beer * 0.28 + foam_mask * 0.25, 0.0, 0.98);
}
