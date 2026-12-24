shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.14, 0.56, 0.56);
uniform vec3 mid_color : source_color = vec3(0.06, 0.34, 0.48);
uniform vec3 deep_color : source_color = vec3(0.03, 0.15, 0.27);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.99);
uniform vec3 sky_horizon_col : source_color = vec3(0.68, 0.81, 0.94);
uniform vec3 sky_zenith_col : source_color = vec3(0.18, 0.44, 0.80);
uniform vec3 cloud_refl_col : source_color = vec3(0.98, 0.96, 0.93);
uniform vec3 sun_dir = vec3(-0.498, 0.588, -0.637);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.76);
uniform float flow_speed = 0.038;
uniform float wave_scale = 0.018;
uniform float depth_fade = 0.72;
uniform float foam_width = 0.62;
uniform float normal_strength = 0.34;
uniform int quality_level = 2; // 0 = Low, 1 = Medium, 2 = High
uniform vec3 player_pos = vec3(-9999.0, -9999.0, -9999.0); // local swimmer, for ripple rings

uniform sampler2D wave_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

varying vec3 v_world_pos;

float water_height(vec2 xz, float t) {
	vec2 flow_a = vec2(0.04, -1.0) * t * flow_speed;
	if (quality_level <= 0) {
		return texture(wave_noise, xz * wave_scale + flow_a).r;
	}
	// Seamless flowing southward (+Z) dual-layer current ripples with gentle domain warp
	vec2 flow_b = vec2(-0.22, -1.0) * t * (flow_speed * 0.72);
	vec2 warp = texture(wave_noise, xz * (wave_scale * 0.42) + flow_b * 0.6).rg - 0.5;
	float h1 = texture(wave_noise, xz * wave_scale + flow_a + warp * 0.08).r;
	float h2 = texture(detail_noise, xz * (wave_scale * 1.95) + flow_b - warp * 0.05).r;
	return h1 * 0.60 + h2 * 0.40;
}

float flow_sample_world(vec2 p) {
	return texture(wave_noise, p * 0.060).r * 0.60
		+ texture(detail_noise, p * 0.165 + vec2(3.7, 1.9)).r * 0.40;
}

float flow_height_advected(vec2 xz, vec2 adv_vel, float t) {
	float cycle = 6.0;
	float p0 = fract(t / cycle);
	float p1 = fract(t / cycle + 0.5);
	float blend_w = abs(2.0 * p0 - 1.0);
	float s0 = flow_sample_world(xz - adv_vel * (p0 * cycle));
	float s1 = flow_sample_world(xz - adv_vel * (p1 * cycle));
	return mix(s0, s1, blend_w);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Subtle animated southward surface swell
	float swell = (texture(wave_noise, v_world_pos.xz * 0.012 + vec2(0.0, -TIME * flow_speed * 0.75)).r - 0.5) * 0.12;
	VERTEX.y += swell;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float t = TIME;

	// Underwater view of the surface (Snell-window approximation): bright
	// sky cone overhead, deep teal elsewhere. Runs before any depth maths,
	// whose reconstructed depth is meaningless for back faces.
	if (!FRONT_FACING) {
		vec3 vd = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		// VIEW points from fragment toward the underwater camera, so looking up
		// at the surface gives negative vd.y.
		float up_look = clamp(-vd.y, 0.0, 1.0);
		ALBEDO = mix(deep_color * 1.3, sky_horizon_col * 1.15, pow(up_look, 1.6));
		METALLIC = 0.0;
		ROUGHNESS = 0.12;
		SPECULAR = 0.55;
		ALPHA = mix(0.95, 0.65, pow(up_look, 2.0));
	} else {

	// Analytical-style finite-difference normal from smooth seamless noise textures
	float eps = 0.45;
	float h_c = water_height(xz, t);
	float h_x = water_height(xz + vec2(eps, 0.0), t);
	float h_z = water_height(xz + vec2(0.0, eps), t);
	vec3 world_n = normalize(vec3((h_c - h_x) * normal_strength * 6.5 / eps, 1.0, (h_c - h_z) * normal_strength * 6.5 / eps));
	// Flow-space layer: COLOR packs (dir, speed/1.2, half_width/16) baked
	// from the river polylines; UV.x is baked across-distance for the
	// lateral profile. Use bounded two-phase periodic flow advection in
	// world space so UVs never shear over long matches or stretch on bends.
	vec2 flow_dir = normalize(COLOR.rg * 2.0 - 1.0 + vec2(0.00001, 0.0));
	float flow_speed_mps = COLOR.b * 1.2;
	float flow_half_w = max(COLOR.a * 16.0, 1.0);
	float lat_profile = clamp(1.0 - pow(clamp(UV.x / flow_half_w, -1.0, 1.0), 2.0), 0.15, 1.0);
	vec2 adv_vel = flow_dir * (flow_speed_mps * lat_profile);
	float cycle = 6.0;
	float f_p0 = fract(t / cycle);
	float f_p1 = fract(t / cycle + 0.5);
	float f_blend = abs(2.0 * f_p0 - 1.0);
	vec2 f_xz0 = xz - adv_vel * (f_p0 * cycle);
	vec2 f_xz1 = xz - adv_vel * (f_p1 * cycle);
	float fh_c = flow_height_advected(xz, adv_vel, t);
	float fh_x = flow_height_advected(xz + vec2(0.45, 0.0), adv_vel, t);
	float fh_z = flow_height_advected(xz + vec2(0.0, 0.45), adv_vel, t);
	vec2 flow_grad_world = vec2(fh_x - fh_c, fh_z - fh_c);
	// Fade flow detail at grazing angles, where elongated sampling smears.
	float graze_fade = clamp(dot(world_n, normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz)) * 2.5, 0.35, 1.0);
	world_n = normalize(world_n + vec3(-flow_grad_world.x, 0.0, -flow_grad_world.y) * 0.32 * graze_fade);
	vec3 view_n = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = view_n;

	// Reconstruct linearized water depth (Forward+ depth buffer)
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	view_scene.xyz /= max(view_scene.w, 0.0001);
	float signed_water_depth = -view_scene.z + VERTEX.z;
	float water_depth = max(0.0, signed_water_depth);
	float near_vm_fade = smoothstep(0.55, 1.15, -VERTEX.z) * step(0.001, signed_water_depth);

	// Beer-Lambert shallow emerald -> cerulean -> deep slate-blue absorption
	float beer = 1.0 - exp(-water_depth * depth_fade);
	vec3 absorb_col = mix(shallow_color, mid_color, clamp(beer * 1.35, 0.0, 1.0));
	absorb_col = mix(absorb_col, deep_color, clamp((beer - 0.35) / 0.65, 0.0, 1.0));

	vec3 transmitted;
	if (quality_level <= 0) {
		// Low: skip screen refraction read & caustics for fast fill-rate
		transmitted = absorb_col;
	} else {
		float refr_str = 0.018 * clamp(water_depth / 1.1, 0.0, 1.0);
		vec2 refr_uv = clamp(SCREEN_UV + world_n.xz * refr_str, vec2(0.002), vec2(0.998));
		float refr_raw_depth = texture(depth_tex, refr_uv).r;
		vec4 view_refr = INV_PROJECTION_MATRIX * vec4(refr_uv * 2.0 - 1.0, refr_raw_depth, 1.0);
		view_refr.xyz /= max(view_refr.w, 0.0001);
		if ((-view_refr.z + VERTEX.z) <= 0.0) {
			refr_uv = SCREEN_UV;
		}
		vec3 bg_col = texture(screen_tex, refr_uv).rgb;

		if (quality_level >= 2) {
			// High: dual-layer animated underwater riverbed caustics (periodic flow advection)
			float c1_0 = texture(detail_noise, f_xz0 * 0.055 + world_n.xz * 0.05).r;
			float c1_1 = texture(detail_noise, f_xz1 * 0.055 + world_n.xz * 0.05).r;
			float c2_0 = texture(wave_noise, f_xz0 * 0.072 + vec2(0.31, 0.67) - world_n.xz * 0.04).r;
			float c2_1 = texture(wave_noise, f_xz1 * 0.072 + vec2(0.31, 0.67) - world_n.xz * 0.04).r;
			float c1 = abs(mix(c1_0, c1_1, f_blend) - 0.5);
			float c2 = abs(mix(c2_0, c2_1, f_blend) - 0.5);
			float caustics = pow(clamp(1.0 - (c1 + c2) * 2.1, 0.0, 1.0), 3.0);
			float caustic_mask = (1.0 - smoothstep(0.05, 2.5, water_depth)) * smoothstep(0.02, 0.25, water_depth);
			bg_col += sun_color * caustics * caustic_mask * 0.42;
		}
		transmitted = mix(bg_col * mix(vec3(1.0), shallow_color * 1.35, 0.22), absorb_col, clamp(0.24 + beer * 0.72, 0.0, 0.94));
	}

	// Reflections come from the engine (sky radiance / reflection probes /
	// SSR) through ROUGHNESS/SPECULAR below. ALBEDO carries only the
	// transmitted water body; the old hand-mixed fake sky gradient is gone
	// (it duplicated and flattened the engine reflection). A small
	// procedural cloud glint remains on High as an additive sparkle.
	vec3 world_view_dir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float ndv = clamp(dot(world_n, world_view_dir), 0.0, 1.0);
	float fresnel = 0.05 + 0.90 * pow(1.0 - ndv, 4.0);
	vec3 refl_dir = reflect(-world_view_dir, world_n);
	vec3 col = transmitted;
	if (quality_level >= 2) {
		float refl_cloud = smoothstep(0.47, 0.72, texture(wave_noise, refl_dir.xz / (max(refl_dir.y, 0.08) + 0.16) * 0.16 - vec2(0.85, 0.52) * t * 0.009).r);
		col += cloud_refl_col * refl_cloud * 0.10 * smoothstep(0.02, 0.25, refl_dir.y) * fresnel;
	}

	// Directional sun specular sparkle / glints
	vec3 l_dir = normalize(-sun_dir);
	vec3 half_v = normalize(l_dir + world_view_dir);
	float spec_broad = pow(max(dot(world_n, half_v), 0.0), 48.0) * 0.38;
	float spec_tight = (quality_level >= 1) ? pow(max(dot(world_n, half_v), 0.0), 260.0) * 2.4 : 0.0;
	col += sun_color * (spec_broad + spec_tight);

	// Shoreline foam + flowing whitewater current streaks (High)
	float foam_mask = 0.0;
	if (quality_level <= 0) {
		foam_mask = (1.0 - smoothstep(0.0, foam_width * 0.85, water_depth)) * 0.65 * near_vm_fade;
	} else {
		float shore_noise = mix(texture(detail_noise, f_xz0 * 0.065).r, texture(detail_noise, f_xz1 * 0.065).r, f_blend);
		float foam_edge = 1.0 - smoothstep(0.0, foam_width + shore_noise * 0.38, water_depth);
		float shore_foam = smoothstep(0.32, 0.72, foam_edge * (0.58 + 0.65 * shore_noise)) * near_vm_fade;
		float current_foam = 0.0;
		if (quality_level >= 2) {
			float streak_noise = mix(texture(detail_noise, f_xz0 * 0.14).r, texture(detail_noise, f_xz1 * 0.14).r, f_blend);
			current_foam = smoothstep(0.62, 0.86, h_c) * smoothstep(0.48, 0.82, streak_noise) * 0.22 * smoothstep(0.25, 1.2, water_depth);
		}
		foam_mask = clamp(shore_foam * 0.90 + current_foam, 0.0, 0.95);
	}
	// Expanding ripple rings around the local swimmer.
	if (player_pos.y > -5000.0) {
		float pdist = distance(xz, player_pos.xz);
		float ripple = max(0.0, sin(pdist * 5.5 - t * 4.8)) * exp(-pdist * 0.55) * smoothstep(0.30, 0.85, pdist);
		foam_mask = clamp(foam_mask + ripple * 0.22 * step(0.3, water_depth), 0.0, 1.0);
	}
	col = mix(col, foam_color, foam_mask);

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.24, 0.58, foam_mask);
	SPECULAR = 0.42;
	ALPHA = clamp(0.55 + beer * 0.40 + foam_mask * 0.30, 0.0, 0.99);
	}
}
