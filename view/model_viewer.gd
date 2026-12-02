extends Node3D
## Visor de modelos: muestra el soldado desde varios ángulos y sus dos LOD, con su recuento
## de triángulos.   godot --path . res://scenes/model_viewer.tscn [-- --shot=ruta.png]
## Usa el registro de assets, así que enseña lo que usará el juego (procedural o GLB).

var _assets: PackedStringArray = ["british_infantry"]
var _shot := ""
var _frames := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): _shot = a.substr(7)
		if a.begins_with("--assets="): _assets = a.substr(9).split(",")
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
	plane.size = Vector2(16, 12)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.28, 0.24, 0.17)
	ground.material_override = gm
	add_child(ground)
	# Mismo tratamiento de color que el juego: el color del vértice ya está en lineal y se multiplica
	# por la misma ganancia (así el visor enseña lo que se verá en la escena).
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode diffuse_lambert, specular_disabled, cull_disabled;\nvoid fragment() { ALBEDO = COLOR.rgb * 1.7; ROUGHNESS = 1.0; }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	# Una fila por asset: LOD0 desde cuatro ángulos y LOD1 desde dos. El soldado mira hacia -Z.
	var views := [[0, PI, -2.9], [0, PI * 0.75, -1.8], [0, PI * 0.5, -0.7], [0, 0.0, 0.4], [1, PI, 1.5], [1, PI * 0.5, 2.5], [2, PI, 3.5], [2, PI * 0.25, 4.3]]
	for row in _assets.size():
		for v in views:
			var lod: int = v[0]
			var mesh := AssetRegistry.get_mesh(_assets[row], lod)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.position = Vector3(v[2], 0, -row * 2.2)
			mi.rotation.y = v[1]
			add_child(mi)
			if v[1] == PI:
				var l := Label3D.new()
				l.text = "%s LOD%d · %d tris" % [_assets[row].replace("_infantry", ""), lod, AssetRegistry.triangles(mesh)]
				l.position = Vector3(v[2], 2.05, -row * 2.2)
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.pixel_size = 0.004
				l.font_size = 30
				l.outline_size = 8
				add_child(l)
	var cam := Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.position = Vector3(0.4, 1.6 + 0.4 * _assets.size(), 7.4 + 0.6 * _assets.size())
	cam.look_at(Vector3(0.4, 0.95, -1.1 * (_assets.size() - 1)))


func _process(_d: float) -> void:
	_frames += 1
	if _shot != "" and _frames == 10:
		get_viewport().get_texture().get_image().save_png(_shot)
		get_tree().quit()
