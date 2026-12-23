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
uniform vec3 player_pos = vec3(0.0, -9999.0, 0.0); // local swimmer, for ripple rings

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

float flow_height(vec2 fuv) {
	return texture(wave_noise, vec2(fuv.x * 0.10, fuv.y * 0.030)).r * 0.6
		+ texture(detail_noise, vec2(fuv.x * 0.28 + 7.3, fuv.y * 0.075)).r * 0.4;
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
		float up_look = clamp(vd.y, 0.0, 1.0);
		ALBEDO = mix(deep_color * 1.3, sky_horizon_col * 1.15, pow(up_look, 1.6));
		METALLIC = 0.0;
		ROUGHNESS = 0.12;
		SPECULAR = 0.55;
		ALPHA = 0.94;
	} else {

	// Analytical-style finite-difference normal from smooth seamless noise textures
	float eps = 0.45;
	float h_c = water_height(xz, t);
	float h_x = water_height(xz + vec2(eps, 0.0), t);
	float h_z = water_height(xz + vec2(0.0, eps), t);
	vec3 world_n = normalize(vec3((h_c - h_x) * normal_strength * 6.5 / eps, 1.0, (h_c - h_z) * normal_strength * 6.5 / eps));
	// Flow-space layer: COLOR packs (dir, speed/1.2, half_width/16) baked
	// from the river polylines; UV.x is baked across-distance for the
	// lateral profile. Sampling coordinates are built by rotating world
	// XZ into the local flow frame per fragment — NOT from baked along
	// distance, which is discontinuous where the nearest reach switches
	// and smeared into diverging chevron streaks across those seams.
	vec2 flow_dir = normalize(COLOR.rg * 2.0 - 1.0 + vec2(0.00001, 0.0));
	float flow_speed_mps = COLOR.b * 1.2;
	float flow_half_w = max(COLOR.a * 16.0, 1.0);
	float lat_profile = clamp(1.0 - pow(clamp(UV.x / flow_half_w, -1.0, 1.0), 2.0), 0.15, 1.0);
	vec2 flow_perp = vec2(-flow_dir.y, flow_dir.x);
	vec2 flow_local = vec2(dot(xz, flow_perp), dot(xz, flow_dir));
	float along_scroll = flow_local.y - t * flow_speed_mps * lat_profile;
	vec2 flow_uv = vec2(flow_local.x, along_scroll);
	float fh_c = flow_height(flow_uv);
	float fh_a = flow_height(flow_uv + vec2(0.45, 0.0));
	float fh_l = flow_height(flow_uv + vec2(0.0, 1.2));
	vec2 flow_grad_world = flow_perp * (fh_a - fh_c) + flow_dir * (fh_l - fh_c);
	// Fade flow detail at grazing angles, where elongated sampling smears.
	float graze_fade = clamp(dot(world_n, normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz)) * 2.5, 0.35, 1.0);
	world_n = normalize(world_n + vec3(-flow_grad_world.x, 0.0, -flow_grad_world.y) * 0.28 * graze_fade);
	vec3 view_n = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = view_n;

	// Reconstruct linearized water depth (Forward+ depth buffer)
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	view_scene.xyz /= max(view_scene.w, 0.0001);
	float water_depth = max(0.0, -view_scene.z + VERTEX.z);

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
		vec3 bg_col = texture(screen_tex, refr_uv).rgb;

		if (quality_level >= 2) {
			// High: dual-layer animated underwater riverbed caustics
			vec2 c_uv1 = vec2(flow_uv.x * 0.055, flow_uv.y * 0.055) + world_n.xz * 0.05;
			vec2 c_uv2 = vec2(flow_uv.x * 0.072 + 3.1, flow_uv.y * 0.072) - world_n.xz * 0.04;
			float c1 = abs(texture(detail_noise, c_uv1).r - 0.5);
			float c2 = abs(texture(wave_noise, c_uv2 + vec2(0.31, 0.67)).r - 0.5);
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
		foam_mask = (1.0 - smoothstep(0.0, foam_width * 0.85, water_depth)) * 0.65;
	} else {
		float shore_noise = texture(detail_noise, vec2(flow_uv.x * 0.065, flow_uv.y * 0.065)).r;
		float foam_edge = 1.0 - smoothstep(0.0, foam_width + shore_noise * 0.38, water_depth);
		float shore_foam = smoothstep(0.32, 0.72, foam_edge * (0.58 + 0.65 * shore_noise));
		float current_foam = 0.0;
		if (quality_level >= 2) {
			float streak_noise = texture(detail_noise, vec2(flow_uv.x * 0.30, flow_uv.y * 0.050)).r;
			current_foam = smoothstep(0.62, 0.86, h_c) * smoothstep(0.48, 0.82, streak_noise) * 0.22 * smoothstep(0.25, 1.2, water_depth);
		}
		foam_mask = clamp(shore_foam * 0.90 + current_foam, 0.0, 0.95);
	}
	// Expanding ripple rings around the local swimmer.
	float pdist = distance(xz, player_pos.xz);
	float ripple = sin(pdist * 6.0 - t * 5.0) * exp(-pdist * 0.45);
	foam_mask = clamp(foam_mask + ripple * 0.30 * step(0.3, water_depth), 0.0, 1.0);
	col = mix(col, foam_color, foam_mask);

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.24, 0.58, foam_mask);
	SPECULAR = 0.42;
	ALPHA = clamp(0.55 + beer * 0.40 + foam_mask * 0.30, 0.0, 0.99);
	}
}
