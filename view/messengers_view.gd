class_name MessengersView
extends Node3D
## Los mensajes que van a pie: corredores con órdenes o informes y patrullas que revisan una línea.
## Se dibujan solo donde el jugador puede ver (el resto de su camino es tan invisible como la batalla del
## sector 2). Un corredor que cae deja su cuerpo en el sitio, se vea o no. La sim decide qué pasa; aquí
## solo se interpola (`Comms.transit_pos`).

const CAPACITY := 32
const PAIR := Vector2(1.6, 1.1)  # separación del segundo hombre de una patrulla

var comms: Comms
var bodies: BodiesView
var visible_filter: Callable = func(_p: Vector2) -> bool: return true
var shown: int = 0  # figuras dibujadas en el último paso (para pruebas)
var fallen: int = 0  # corredores y patrullas caídos ya convertidos en cuerpos
var bodies_added: int = 0

var _walk := MultiMeshInstance3D.new()
var _still := MultiMeshInstance3D.new()
var _done: Dictionary = {}  # índice en transit -> ya terminó (y dejó cuerpo si cayó)
var _first_live: int = 0


func setup(height_tex: Texture2D, rect: Rect2, mesh: Mesh) -> void:
	for pair in [[_walk, 1.0, 0.0], [_still, 0.0, 0.6]]:
		var mmi: MultiMeshInstance3D = pair[0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = CAPACITY
		mm.visible_instance_count = 0
		var mat := ShaderMaterial.new()
		mat.shader = CrowdView.SHADER
		mat.set_shader_parameter("height_tex", height_tex)
		mat.set_shader_parameter("terrain_origin", rect.position)
		mat.set_shader_parameter("terrain_size", rect.size)
		mat.set_shader_parameter("walk", pair[1])
		mat.set_shader_parameter("crouch", pair[2])
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 80.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


## Pone cada figura donde toca en el instante `t` (segundos de sim, fraccionario).
func sync(t: float) -> void:
	if comms == null:
		return
	var walk_n := 0
	var still_n := 0
	var walk_mm := _walk.multimesh
	var still_mm := _still.multimesh
	var i := _first_live
	while i < comms.transit.size():
		var m: Dictionary = comms.transit[i]
		var idx := i
		i += 1
		if _done.has(idx) or t < float(m["depart"]):
			continue
		var end := Comms.transit_end(m)
		if t >= end:
			_done[idx] = true
			if m["lost"] and bodies != null:
				var at := Comms.transit_pos(m, end)
				bodies.add_body(&"british", at, fposmod(float(m["depart"]) * 1.3, TAU))
				bodies_added += 1
				if m["kind"] == &"patrol":
					bodies.add_body(&"british", at + PAIR, fposmod(float(m["depart"]) * 2.1, TAU))
					bodies_added += 1
				fallen += 1
			continue
		var p := Comms.transit_pos(m, t)
		if not visible_filter.call(p):
			continue
		var dir: Vector2 = (m["to"] as Vector2) - (m["from"] as Vector2)
		var yaw := atan2(-dir.x, -dir.y) if dir.length() > 0.1 else 0.0
		var working: bool = m["kind"] == &"patrol" and t >= float(m["arrive"])
		var figures := [p] if m["kind"] == &"runner" else [p, p + PAIR]
		for f: Vector2 in figures:
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(f.x, 0.0, f.y))
			if working:
				if still_n < CAPACITY:
					still_mm.set_instance_transform(still_n, xf)
					still_n += 1
			elif walk_n < CAPACITY:
				walk_mm.set_instance_transform(walk_n, xf)
				walk_n += 1
	while _done.has(_first_live):
		_first_live += 1
	walk_mm.visible_instance_count = walk_n
	still_mm.visible_instance_count = still_n
	shown = walk_n + still_n
