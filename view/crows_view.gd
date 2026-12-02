class_name CrowsView
extends Node3D
## Cuervos que dan vueltas sobre tierra de nadie cuando ya hay muertos (pasada media hora del ataque).
## Doce siluetas negras de 4 triángulos que giran en círculos y baten las alas; sin coste de CPU apreciable.

const COUNT := 12
const SHOW_FROM := 1500  # s tras la hora cero

var battle: Battle
var height: TerrainHeight
var camera: RtsCamera

var _birds: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()  # cosmético
var _t: float = 0.0


func _ready() -> void:
	_rng.seed = 7
	var mesh := _make_mesh()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.03, 0.03, 0.03)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in COUNT:
		var b := MeshInstance3D.new()
		b.mesh = mesh
		b.material_override = mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.set_meta("phase", _rng.randf() * TAU)
		b.set_meta("radius", _rng.randf_range(22.0, 55.0))
		b.set_meta("alt", _rng.randf_range(22.0, 42.0))
		b.set_meta("speed", _rng.randf_range(0.18, 0.32) * (1.0 if k % 2 == 0 else -1.0))
		add_child(b)
		_birds.append(b)
	visible = false


func _make_mesh() -> ArrayMesh:
	# Un cuerpo y dos alas en V (el aleteo es una escala en Z)
	var v := PackedVector3Array([
		Vector3(0, 0, -0.5), Vector3(0.12, 0, 0.3), Vector3(-0.12, 0, 0.3),  # cuerpo
		Vector3(0, 0, -0.1), Vector3(1.0, 0.0, 0.1), Vector3(0.1, 0, 0.3),  # ala derecha
		Vector3(0, 0, -0.1), Vector3(-0.1, 0, 0.3), Vector3(-1.0, 0.0, 0.1),  # ala izquierda
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Sectores donde ya cayó gente y los cuervos pueden volar: el centro de su tierra de nadie.
func _spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if battle == null or not battle.started or battle.sim.now < Battle.ZERO_HOUR + SHOW_FROM:
		return out
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		var lost := 0
		for id in battle.comms.units:
			var u: Dictionary = battle.comms.units[id]
			if battle.comms.is_friendly(id) and u.get("sector", &"") == sid:
				lost += int(u["start_strength"]) - int(u["strength"])
		if lost >= 150:
			out.append(Vector2((float(s["brit_x"]) + float(s["german_x"])) * 0.5, (float(s["z0"]) + float(s["z1"])) * 0.5))
	return out


func _process(delta: float) -> void:
	_t += delta
	var spots := _spots()
	var near := false
	if camera != null and not spots.is_empty() and camera.level > 0:
		var f := Vector2(camera.focus.x, camera.focus.z)
		for p in spots:
			if p.distance_to(f) < 700.0:
				near = true
	visible = near
	if not near:
		return
	for i in _birds.size():
		var b := _birds[i]
		var c: Vector2 = spots[i % spots.size()]
		var a: float = float(b.get_meta("phase")) + _t * float(b.get_meta("speed"))
		var r: float = b.get_meta("radius")
		var p := c + Vector2(cos(a), sin(a)) * r
		var y := (height.height_at(p.x, p.y) if height != null else 0.0) + float(b.get_meta("alt")) + sin(_t * 0.7 + i) * 2.0
		b.position = Vector3(p.x, y, p.y)
		var tangent := Vector3(-sin(a), 0, cos(a)) * signf(float(b.get_meta("speed")))
		b.rotation = Vector3(0, atan2(-tangent.x, -tangent.z), sin(_t * 0.9 + i) * 0.35)
		b.scale = Vector3(1.0, 1.0 + 0.0, 1.0) * 1.8
		# aleteo: las alas suben y bajan (se aplasta el modelo en Y no sirve en un plano: se mueve la escala en X)
		b.scale.x = 1.8 * (0.75 + 0.25 * sin(_t * 9.0 + i * 1.7))
