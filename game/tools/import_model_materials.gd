@tool
extends EditorScenePostImport

# Opt imported surfaces into the viewport's Texture Quality setting once at import.
func _post_import(scene: Node) -> Object:
	for instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if not instance.mesh:
			continue
		for index in instance.mesh.get_surface_count():
			var material := instance.get_active_material(index) as BaseMaterial3D
			if material and material.albedo_texture:
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return scene
