shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.09, 0.28, 0.72);
uniform vec3 sky_horizon_color : source_color = vec3(0.50, 0.68, 0.88);
uniform vec3 ground_horizon_color : source_color = vec3(0.46, 0.62, 0.78);
uniform vec3 ground_bottom_color : source_color = vec3(0.14, 0.19, 0.14);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shadow_color : source_color = vec3(0.38, 0.48, 0.64);
uniform vec2 wind_direction = vec2(0.85, 0.52);
uniform float cloud_speed = 0.009;
uniform float cloud_coverage = 0.47;
uniform float cloud_softness = 0.22;
uniform float cirrus_amount = 0.34;
uniform int quality_level = 2; // 0 = Low, 1 = Medium, 2 = High
uniform bool use_explicit_celestial = false;
uniform vec3 sun_dir_to = vec3(-0.498, 0.588, -0.637);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.93, 0.79);
uniform float sun_visibility = 1.0;
uniform vec3 moon_dir_to = vec3(0.0, -0.788, -0.616);
uniform float moon_visibility = 0.0;
uniform float star_intensity = 0.0;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap;

float star_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float sample_cumulus(vec2 uv) {
	float n1 = texture(cloud_noise, uv).r;
	if (quality_level <= 0) {
		return smoothstep(cloud_coverage, cloud_coverage + cloud_softness, n1);
	}
	float n2 = texture(detail_noise, uv * 2.15 + vec2(0.17, -0.31)).r;
	float d = n1 * 0.76 + n2 * 0.24;
	return smoothstep(cloud_coverage, cloud_coverage + cloud_softness, d);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.498, -0.588, 0.637));
	vec3 to_sun = use_explicit_celestial ? normalize(sun_dir_to) : -sun_dir;
	vec3 sun_col = use_explicit_celestial ? sun_tint : (LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0, 0.91, 0.76));
	vec3 to_moon = normalize(moon_dir_to);

	// Rayleigh vertical sky gradient
	vec3 sky_col;
	if (dir.y >= 0.0) {
		float zenith_t = pow(clamp(dir.y, 0.0, 1.0), 0.52);
		sky_col = mix(sky_horizon_color, sky_top_color, zenith_t);
		float horizon_glow = exp(-dir.y * 5.0);
		vec3 glow_tint = mix(sky_horizon_color, sun_col, 0.28 * sun_visibility);
		sky_col = mix(sky_col, glow_tint, horizon_glow * 0.36);
	} else {
		float ground_t = pow(clamp(-dir.y, 0.0, 1.0), 0.55);
		sky_col = mix(ground_horizon_color, ground_bottom_color, ground_t);
	}

	// Crisp subtle twinkling starfield behind clouds at night
	if (star_intensity > 0.01 && dir.y > 0.02 && !AT_CUBEMAP_PASS) {
		vec3 cell = floor(dir * 165.0);
		float h = star_hash(cell);
		if (h > 0.992) {
			vec3 f = fract(dir * 165.0) - 0.5;
			float twinkle = 0.72 + 0.28 * sin(TIME * (1.8 + h * 3.0) + h * 90.0);
			float core = smoothstep(0.42, 0.06, length(f));
			float elev_fade = smoothstep(0.02, 0.22, dir.y);
			float bright = (0.35 + (h - 0.992) * 110.0) * twinkle * elev_fade * star_intensity;
			vec3 st_col = mix(vec3(0.76, 0.85, 1.0), vec3(1.0, 0.94, 0.82), fract(h * 137.0));
			sky_col += st_col * core * bright;
		}
	}

	// Mie golden sun halo & crisp solar disc
	float sun_dot = max(dot(dir, to_sun), 0.0);
	float mie_wide = pow(sun_dot, 8.0) * 0.22;
	float mie_tight = pow(sun_dot, 96.0) * 0.55;
	float sun_disc = smoothstep(0.9991, 0.99965, sun_dot) * 4.5;
	sky_col += sun_col * (mie_wide + mie_tight + sun_disc) * smoothstep(-0.04, 0.05, dir.y) * sun_visibility;

	// Silvery-blue Moon disc & gentle atmospheric halo (drawn behind clouds)
	float moon_dot = max(dot(dir, to_moon), 0.0);
	if (moon_visibility > 0.01 && dir.y > -0.02) {
		vec3 moon_col = vec3(0.76, 0.84, 1.0);
		float m_halo = pow(moon_dot, 32.0) * 0.16 + pow(moon_dot, 220.0) * 0.45;
		float m_disc = smoothstep(0.99935, 0.99972, moon_dot) * 1.85;
		sky_col += moon_col * (m_halo + m_disc) * smoothstep(-0.02, 0.06, dir.y) * moon_visibility;
	}

	// Seamless multi-layer drifting cloud deck (zero procedural hash seams!)
	if (dir.y > 0.005) {
		vec2 w_dir = normalize(wind_direction);
		float horizon_fade = smoothstep(0.015, 0.22, dir.y);
		vec3 active_dir = (sun_visibility > 0.2) ? to_sun : to_moon;
		vec3 active_col = (sun_visibility > 0.2) ? sun_col : vec3(0.70, 0.80, 1.0);
		float active_dot = max(dot(dir, active_dir), 0.0);

		// Layer 2: High wispy cirrus streaks drifting gently (High only)
		if (quality_level >= 2 && !AT_CUBEMAP_PASS && cirrus_amount > 0.01) {
			vec2 c_uv = dir.xz / (dir.y + 0.16) * 0.22 - w_dir * TIME * (cloud_speed * 0.40);
			c_uv *= vec2(1.0, 2.2);
			float cir = texture(detail_noise, c_uv).r * 0.72 + texture(cloud_noise, c_uv * 0.65 + vec2(0.31, 0.19)).r * 0.28;
			float cir_mask = smoothstep(0.55, 0.86, cir) * cirrus_amount * horizon_fade;
			vec3 cir_col = mix(cloud_lit_color * 0.92, active_col * 1.04, pow(active_dot, 4.0) * 0.42);
			sky_col = mix(sky_col, cir_col, cir_mask * 0.58);
		}

		// Layer 1: Fluffy sunlit / moonlit cumulus deck with tiered directional self-shadowing
		vec2 uv = dir.xz / (dir.y + 0.15) * 0.16 - w_dir * TIME * cloud_speed;
		float density = sample_cumulus(uv);
		if (density > 0.001) {
			float self_lit = 0.85;
			if (!AT_CUBEMAP_PASS && quality_level >= 1) {
				vec2 s_step = active_dir.xz * 0.018;
				float occ1 = sample_cumulus(uv + s_step);
				if (quality_level >= 2) {
					float occ2 = sample_cumulus(uv + s_step * 2.4);
					self_lit = clamp(1.0 - (occ1 * 0.50 + occ2 * 0.36), 0.18, 1.0);
				} else {
					self_lit = clamp(1.0 - occ1 * 0.62, 0.28, 1.0);
				}
			}
			float silver_scale = max(sun_visibility, 0.18 * moon_visibility);
			float silver = (quality_level >= 1) ? pow(active_dot, 6.0) * (1.0 - density * 0.55) * 0.42 * silver_scale : 0.0;
			vec3 c_col = mix(cloud_shadow_color, cloud_lit_color, clamp(self_lit * 0.88 + 0.12, 0.0, 1.0));
			c_col += active_col * silver;
			c_col = mix(sky_horizon_color, c_col, smoothstep(0.02, 0.26, dir.y));
			sky_col = mix(sky_col, c_col, density * horizon_fade * 0.95);
		}
	}

	COLOR = sky_col;
}
