shader_type fog;

uniform sampler2D cloud_noise : repeat_enable, filter_linear;
uniform float density = 0.0012;

void fog() {
	vec2 uv = WORLD_POSITION.xz * 0.007 - TIME * vec2(0.004, 0.002);
	float banks = textureLod(cloud_noise, uv, 0.0).r;
	float lowlands = 1.0 - smoothstep(10.0, 30.0, WORLD_POSITION.y);
	DENSITY = density * lowlands * smoothstep(0.2, 0.75, banks);
	ALBEDO = vec3(0.82, 0.90, 1.0);
}
