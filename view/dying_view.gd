class_name DyingView
extends Node3D
## Soldados que acaban de caer y agonizan en el campo: se desploman, algunos se retuercen y otros se
## arrastran hacia su trinchera, y al cabo de unos segundos se quedan quietos, ya como cuerpos fijos
## (los deja `BodiesView`). Un MultiMesh por bando con un número fijo de ranuras; toda la animación va en
## el shader (`dying.gdshader`), sin coste de CPU por soldado.

const SHADER := preload("res://view/dying.gdshader")
const SLOTS := 90  # agonizantes a la vez por bando (si no caben, el más antiguo se queda quieto ya)
const CRAWL_SPEED := 0.25  # m/s (igual que en el shader)

## Se llama con (side, pos, yaw) cuando uno deja de moverse: la demo pone ahí un cuerpo fijo.
var on_settled: Callable = Callable()
var spawned_total: int = 0

var _clock: float = 0.0
var _side: Dictionary = {}  # bando -> {"mm": MultiMesh, "mat": ShaderMaterial, "next": int, "slots": Array}
var _rng := RandomNumberGenerator.new()  # cosmético: no es el azar de la sim
var _height: TerrainHeight


func setup(terrain: TerrainHeight) -> void:
	_height = terrain
	_rng.seed = 1916
	for side in [&"british", &"german"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true  # sin colores por instancia, el modo compatibilidad pierde el color de los vértices
		mm.use_custom_data = true
		mm.mesh = AssetRegistry.get_mesh("%s_fallen" % side, 0)
		mm.instance_count = SLOTS
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("crawl_speed", CRAWL_SPEED)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "dying_%s" % side
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.custom_aabb = AABB(Vector3(-600, -300, -3000), Vector3(3200, 1000, 4200))  # las instancias se reponen sin parar
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		var slots: Array = []
		for i in SLOTS:
			slots.append({})
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(-100.0, 0.0, 0.0, 0.0))  # fuera de rango: no se dibuja
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -1000, 0)))
		_side[side] = {"mm": mm, "mat": mat, "next": 0, "slots": slots}


## Un soldado cae en `pos` (metros, x-z) mirando hacia `yaw` (como las instancias de soldado).
## `heading`: hacia dónde se arrastraría (la cabeza del modelo caído apunta a -Z; se gira para que lo haga
## hacia su trinchera).
func spawn(side: StringName, pos: Vector2, heading: Vector2) -> void:
	if not _side.has(side):
		return
	var d: Dictionary = _side[side]
	var i: int = d["next"]
	d["next"] = (i + 1) % SLOTS
	var old: Dictionary = (d["slots"] as Array)[i]
	if not old.is_empty():
		_settle(side, old)  # la ranura más antigua se queda quieta ya
	var kind := _rng.randf()
	var life := _rng.randf_range(14.0, 40.0)
	if kind < 0.2:
		life = _rng.randf_range(4.0, 8.0)
	var yaw := atan2(-heading.x, -heading.y)  # la cabeza (-Z) mira hacia `heading`
	yaw += _rng.randf_range(-0.5, 0.5)
	var y := _height.height_at(pos.x, pos.y) if _height != null else 0.0
	var mm: MultiMesh = d["mm"]
	mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, y + 0.02, pos.y)))
	mm.set_instance_custom_data(i, Color(_clock, life, kind, _rng.randf()))
	(d["slots"] as Array)[i] = {"pos": pos, "yaw": yaw, "kind": kind, "life": life, "born": _clock}
	spawned_total += 1


## Hace avanzar el reloj (s reales) y deja quietos a los que ya acabaron.
func tick(delta: float) -> void:
	_clock += delta
	for side in _side:
		var d: Dictionary = _side[side]
		(d["mat"] as ShaderMaterial).set_shader_parameter("now", _clock)
		var slots: Array = d["slots"]
		for i in SLOTS:
			var s: Dictionary = slots[i]
			if not s.is_empty() and _clock - float(s["born"]) > float(s["life"]):
				_settle(side, s)
				slots[i] = {}


func active_count() -> int:
	var n := 0
	for side in _side:
		for s: Dictionary in _side[side]["slots"]:
			if not s.is_empty():
				n += 1
	return n


## Dónde queda el cuerpo de uno que cae (con lo que se arrastró).
static func final_pos(s: Dictionary) -> Vector2:
	if float(s["kind"]) < 0.65:
		return s["pos"]
	var dist := minf(maxf(float(s["life"]) - 0.75, 0.0), float(s["life"]) * 0.7) * CRAWL_SPEED
	var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, float(s["yaw"]))
	return (s["pos"] as Vector2) + Vector2(fwd.x, fwd.z) * dist


func _settle(side: StringName, s: Dictionary) -> void:
	if s.is_empty():
		return
	if on_settled.is_valid():
		on_settled.call(side, final_pos(s), float(s["yaw"]))
	# El hueco del MultiMesh se apaga cuando se reutilice; mientras tanto el shader lo oculta por su duración.
