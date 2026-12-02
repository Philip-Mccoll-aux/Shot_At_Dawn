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
	ground.name = "Ground"
	add_child(ground)
	# Mismo tratamiento de color que el juego: el color del vértice ya está en lineal y se multiplica
	# por la misma ganancia (así el visor enseña lo que se verá en la escena).
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode diffuse_lambert, specular_disabled, cull_disabled;\nvoid fragment() { ALBEDO = COLOR.rgb * 1.7; ROUGHNESS = 1.0; }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	# Una fila por asset: LOD0 desde cuatro ángulos y los demás LOD de frente. El modelo mira hacia -Z.
	# Los modelos se separan según su tamaño real (un tanque no cabe en el hueco de un soldado).
	var row_z := 0.0
	var max_w := 0.0
	var max_h := 0.0
	for row in _assets.size():
		var key := _assets[row]
		var lod_count := 3 if (key == "british_infantry" or key == "german_infantry") else 2
		var views: Array = [[0, PI], [0, PI * 0.75], [0, PI * 0.5], [0, 0.0]]
		for l in range(1, lod_count):
			views.append([l, PI])
		var x := 0.0
		var row_depth := 0.0
		var placed: Array = []
		for v in views:
			var mesh := AssetRegistry.get_mesh(key, v[0])
			var bb := mesh.get_aabb()
			var foot := maxf(bb.size.x, bb.size.z) + 0.5
			placed.append([v, mesh, x + foot * 0.5, bb])
			x += foot
			row_depth = maxf(row_depth, bb.size.z)
			max_h = maxf(max_h, bb.size.y)
		max_w = maxf(max_w, x)
		for pl in placed:
			var mi := MeshInstance3D.new()
			mi.mesh = pl[1]
			mi.material_override = mat
			mi.position = Vector3(pl[2] - x * 0.5, 0, row_z)
			mi.rotation.y = pl[0][1]
			add_child(mi)
			if pl[0][1] == PI:
				var l := Label3D.new()
				l.text = "%s LOD%d · %d tris" % [key.replace("_infantry", ""), pl[0][0], AssetRegistry.triangles(pl[1])]
				l.position = Vector3(pl[2] - x * 0.5, (pl[3] as AABB).size.y + 0.35, row_z)
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.pixel_size = 0.004 * maxf(1.0, max_h / 2.2)
				l.font_size = 30
				l.outline_size = 8
				add_child(l)
		row_z -= row_depth + 4.0
	var frame := maxf(max_w * 0.55, max_h * 1.6)
	var ground_m := get_node("Ground") as MeshInstance3D if has_node("Ground") else null
	if ground_m != null:
		(ground_m.mesh as PlaneMesh).size = Vector2(max_w + 12.0, absf(row_z) + 14.0)
	var cam := Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.position = Vector3(0.0, frame * 0.5 + 1.2, frame * 1.15 + 2.0 + 0.4 * _assets.size())
	cam.look_at(Vector3(0.0, max_h * 0.4, row_z * 0.5 + 1.0))


func _process(_d: float) -> void:
	_frames += 1
	if _shot != "" and _frames == 10:
		get_viewport().get_texture().get_image().save_png(_shot)
		get_tree().quit()
