extends SceneTree
## Exporta los modelos procedurales a GLB para abrirlos en Blender o sustituirlos por arte real.
##   godot --headless --path . --script res://tools/export_models.gd
func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/models")
	var keys: Array = ["british_infantry", "german_infantry"]
	keys.append_array(PropModels.keys())
	for key in keys:
		var lods := 2
		for lod in lods:
			var root := Node3D.new()
			root.name = "%s_lod%d" % [key, lod]
			var mi := MeshInstance3D.new()
			mi.name = "mesh"
			mi.mesh = AssetRegistry.get_mesh(key, lod)
			root.add_child(mi)
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err := doc.append_from_scene(root, state)
			var path := "res://assets/models/%s_lod%d.glb" % [key, lod]
			if err == OK:
				err = doc.write_to_filesystem(state, path)
			print("%s -> %s" % [path, "ok" if err == OK else "error %d" % err])
			root.free()
	quit()
