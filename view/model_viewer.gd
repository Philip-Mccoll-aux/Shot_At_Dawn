extends Node3D
## Visor de modelos: muestra el soldado desde varios ángulos y sus dos LOD, con su recuento
## de triángulos.   godot --path . res://scenes/model_viewer.tscn [-- --shot=ruta.png]
## Usa el registro de assets, así que enseña lo que usará el juego (procedural o GLB).

var _asset := "british_infantry"
var _shot := ""
var _frames := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): _shot = a.substr(7)
		if a.begins_with("--asset="): _asset = a.substr(8)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.38, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.5
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14, 8)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.28, 0.24, 0.17)
	ground.material_override = gm
	add_child(ground)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	# LOD0 desde cuatro ángulos y LOD1 desde dos. El soldado mira hacia -Z.
	var views := [[0, PI, -2.7], [0, PI * 0.75, -1.5], [0, PI * 0.5, -0.3], [0, 0.0, 0.9], [1, PI, 2.3], [1, PI * 0.5, 3.4]]
	for v in views:
		var lod: int = v[0]
		var mesh := AssetRegistry.get_mesh(_asset, lod)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(v[2], 0, 0)
		mi.rotation.y = v[1]
		add_child(mi)
		if v[1] == PI:
			var l := Label3D.new()
			l.text = "LOD%d · %d tris" % [lod, AssetRegistry.triangles(mesh)]
			l.position = Vector3(v[2], 2.05, 0)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.pixel_size = 0.004
			l.font_size = 32
			l.outline_size = 8
			add_child(l)
	var cam := Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.position = Vector3(0.4, 1.15, 7.2)
	cam.look_at(Vector3(0.4, 0.95, 0))


func _process(_d: float) -> void:
	_frames += 1
	if _shot != "" and _frames == 10:
		get_viewport().get_texture().get_image().save_png(_shot)
		get_tree().quit()
