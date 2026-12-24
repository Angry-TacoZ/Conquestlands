extends RefCounted
## High terrain shading uses the existing packed textures and baked control map.

static func apply(material: Terrain3DMaterial, high: bool) -> void:
	# Project textures onto steep faces instead of stretching them across the slope.
	material.projection_enabled = high

	# Keep the packed normal and height detail visible at grazing angles.
	material.set_shader_param("mipmap_bias", 0.78 if high else 1.0)
	# Let adjacent layers meet across more of the existing painted blend.
	material.set_shader_param("blend_sharpness", 0.28 if high else 0.5)

	if material.macro_variation_enabled:
		# The default white tints leave both built-in macro noise samples inert.
		material.set_shader_param("macro_variation1", Color(0.88, 0.87, 0.76) if high else Color.WHITE)
		material.set_shader_param("macro_variation2", Color(0.89, 0.95, 0.88) if high else Color.WHITE)
