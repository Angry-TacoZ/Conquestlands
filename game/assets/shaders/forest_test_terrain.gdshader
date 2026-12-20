shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D meadow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy_tex : filter_linear, repeat_disable;

uniform vec2 bounds_min = vec2(-75.0, -75.0);
uniform vec2 bounds_size = vec2(150.0, 150.0);

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 can_uv = clamp((v_world_pos.xz - bounds_min) / bounds_size, vec2(0.0), vec2(1.0));
	vec4 eco = texture(canopy_tex, can_uv);
	float canopy = eco.r;
	float moisture = eco.g;
	float litter_w = eco.b;

	vec2 uv_m = v_world_pos.xz * 0.16;
	vec2 uv_f = v_world_pos.xz * 0.24;
	vec2 uv_f2 = v_world_pos.xz * 0.065 + vec2(0.31, 0.17);
	vec2 uv_r = v_world_pos.xz * 0.18;

	vec3 m_alb = texture(meadow_albedo, uv_m).rgb;
	vec3 f_alb = mix(texture(forest_albedo, uv_f).rgb, texture(forest_albedo, uv_f2).rgb, 0.35);
	vec3 r_alb = texture(rock_albedo, uv_r).rgb * vec3(0.72, 0.72, 0.68);

	// Blend damp dark soil/moss patches inside low drainage depressions
	float damp_w = smoothstep(0.55, 0.88, moisture) * smoothstep(0.30, 0.75, canopy);
	f_alb = mix(f_alb, f_alb * vec3(0.68, 0.76, 0.56), damp_w * 0.55);

	float slope = 1.0 - clamp(v_world_nrm.y, 0.0, 1.0);
	float rock_w = smoothstep(0.16, 0.36, slope);

	vec3 alb = mix(m_alb, f_alb, litter_w);
	alb = mix(alb, r_alb, rock_w);

	// Physical shade contrast between sunlit open meadow and closed forest floor
	float shade = mix(1.0, 0.66, smoothstep(0.22, 0.90, canopy));
	alb *= shade;

	vec3 m_nrm = texture(meadow_normal, uv_m).rgb;
	vec3 f_nrm = texture(forest_normal, uv_f).rgb;
	vec3 r_nrm = texture(rock_normal, uv_r).rgb;
	vec3 nrm_map = mix(m_nrm, f_nrm, litter_w);
	nrm_map = mix(nrm_map, r_nrm, rock_w);

	ALBEDO = alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = 1.05;
	ROUGHNESS = mix(0.88, 0.95, litter_w) - damp_w * 0.10;
	SPECULAR = 0.22;
}
