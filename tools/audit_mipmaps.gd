extends SceneTree
## Run with the GPU renderer and --path game. Writes the audit outside the game export.

var rows := {}
var scenes := {}
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _fail(message: String) -> void:
	push_error(message)
	failures += 1


func _record(kind: String, path: String, image: Image, exemption := "") -> void:
	if not image or image.is_empty():
		_fail("No image for " + path)
		return
	var size := image.get_size()
	var expected := 0
	var edge := maxi(size.x, size.y)
	while edge > 1:
		edge >>= 1
		expected += 1
	var actual := image.get_mipmap_count()
	var status := "Complete" if actual == expected else exemption
	if status.is_empty():
		status = "Missing"
		_fail("Incomplete mip chain for " + path)
	rows[path + "|" + kind] = [kind, path, size.x, size.y, actual, expected, status]


func _reference(texture: Texture2D, scene: String) -> void:
	var path := texture.resource_path
	if path.contains("::"):
		_record("EMBED", path, texture.get_image())
	if not scenes.has(path):
		scenes[path] = {}
	scenes[path][scene] = true


func _inspect_meshes(node: Node, path: String) -> void:
	if node is MeshInstance3D and node.mesh:
		for surface in node.mesh.get_surface_count():
			var mat: Material = node.get_active_material(surface)
			if mat is BaseMaterial3D:
				for slot in BaseMaterial3D.TEXTURE_MAX:
					var texture: Texture2D = mat.get_texture(slot)
					if texture:
						_reference(texture, path)
						if mat.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
							_fail("Non-anisotropic material in " + path)
			elif mat is ShaderMaterial and mat.shader:
				for uniform in mat.shader.get_shader_uniform_list():
					var value = mat.get_shader_parameter(uniform.name)
					if value is Texture2D:
						_reference(value, path)
	for child in node.get_children():
		_inspect_meshes(child, path)


func _scan(folder: String) -> void:
	for subdir in DirAccess.get_directories_at(folder):
		_scan(folder.path_join(subdir))
	for file in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		match file.get_extension():
			"png", "svg":
				var texture := load(path) as Texture2D
				var icon := path.contains("/icons/") or path == "res://addons/cosmo_tree_gen/tree.svg"
				_record("IMG", path, texture.get_image() if texture else null, "UI or editor" if icon else "")
			"glb", "scn":
				var packed := load(path) as PackedScene
				if not packed:
					_fail("Cannot load " + path)
					continue
				var root_node := packed.instantiate()
				_inspect_meshes(root_node, path)
				root_node.free()
			"res":
				var region := load(path) as Terrain3DRegion
				if region:
					_record("color_map", path, region.color_map)
					_record("height_map", path, region.height_map, "Data map")
					_record("control_map", path, region.control_map, "Data map")


func _run() -> void:
	_scan("res://assets")
	_scan("res://addons")
	var output := ProjectSettings.globalize_path("res://../build")
	DirAccess.make_dir_recursive_absolute(output)
	var csv := FileAccess.open(output.path_join("mipmap-audit.csv"), FileAccess.WRITE)
	if not csv or rows.is_empty():
		quit(1)
		return
	csv.store_csv_line(["Type", "Resource", "Width", "Height", "Mip levels after base", "Full chain after base", "Assessment", "Scene references (unique scenes)"])
	var keys := rows.keys()
	keys.sort()
	for key in keys:
		var row: Array = rows[key]
		row.append(scenes.get(row[1], {}).size())
		csv.store_csv_line(PackedStringArray(row))
	csv.close()
	print("Audited %d textures and maps, %d failures" % [rows.size(), failures])
	quit(0 if failures == 0 else 1)
