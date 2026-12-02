class_name FxView
extends Node3D
## Humo, polvo y fogonazos de la artillería. Una sola llamada de dibujo: un MultiMesh de cuadrados que
## miran a la cámara, usado como buffer circular; el shader anima cada bocanada (ver fx_puff.gdshader).
## Es solo cosmético: no afecta a la simulación y usa su propio azar.

const SHADER := preload("res://view/fx_puff.gdshader")

enum Kind { FLASH = 0, SMOKE = 1, DIRT = 2 }

## Multiplica cuántas bocanadas lleva cada efecto (los niveles de calidad bajos dibujan menos).
var density: float = 1.0
var spawned_total: int = 0
var now: float = 0.0

var _capacity: int = 160
var _mm := MultiMesh.new()
var _mmi := MultiMeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _next: int = 0
var _log: Array[Dictionary] = []  # copia en CPU de {spawn, life, kind} por ranura (contar activos y probar)
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 1914
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mat.shader = SHADER
	_mmi.multimesh = _mm
	_mmi.material_override = _mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-6000, -200, -6000), Vector3(12000, 3000, 12000))  # el shader mueve los vértices
	add_child(_mmi)
	set_capacity(_capacity)


func capacity() -> int:
	return _capacity


## Cambia el tamaño del buffer circular (borra los efectos en curso).
func set_capacity(n: int) -> void:
	_capacity = maxi(n, 8)
	_mm.instance_count = 0
	_mm.instance_count = _capacity
	_log.clear()
	for i in _capacity:
		_mm.set_instance_custom_data(i, Color(-1000.0, 1.0, 1.0, 1.0))
		_log.append({"spawn": -1000.0, "life": 1.0, "kind": 1})
	_next = 0


func _process(delta: float) -> void:
	now += delta
	_mat.set_shader_parameter("now", now)


## Una bocanada. `rise`: metros que sube en toda su vida; `drift`: deriva horizontal total (m).
func puff(kind: int, pos: Vector3, size: float, life: float, delay: float = 0.0, rise: float = 0.0, drift: Vector2 = Vector2.ZERO) -> void:
	var i := _next
	_next = (_next + 1) % _capacity
	var spawn := now + delay
	_mm.set_instance_custom_data(i, Color(spawn, life, size, float(kind)))
	_mm.set_instance_transform(i, Transform3D(Basis(Vector3(rise, 0, 0), Vector3(drift.x, 0, 0), Vector3(drift.y, 0, 0)), pos))
	_log[i] = {"spawn": spawn, "life": life, "kind": kind}
	spawned_total += 1


## Bocanadas que están vivas ahora mismo (empezadas y sin terminar).
func active_count() -> int:
	var n := 0
	for e: Dictionary in _log:
		if now >= e["spawn"] and now <= e["spawn"] + e["life"]:
			n += 1
	return n


func _n(base: int) -> int:
	return maxi(1, int(round(base * density)))


## Disparo: fogonazo corto y humo de la boca del cañón que sube y deriva con el viento.
func muzzle_blast(pos: Vector3, dir: Vector3, heavy: bool) -> void:
	var s := 1.6 if heavy else 1.0
	puff(Kind.FLASH, pos, 8.0 * s, 0.16 * s)
	var wind := Vector2(3.0, 1.0)
	for k in _n(5):
		puff(Kind.SMOKE, pos + dir * (1.0 + k * 0.4), _rng.randf_range(4.5, 8.0) * s, _rng.randf_range(4.0, 8.0),
			0.04 + k * 0.07, _rng.randf_range(4.0, 7.0), Vector2(dir.x, dir.z) * 3.0 + wind)


## Impacto de un proyectil: fogonazo, surtidor de tierra y una columna de humo que tarda en disiparse.
func shell_burst(pos: Vector3) -> void:
	puff(Kind.FLASH, pos + Vector3(0, 2, 0), 22.0, 0.32)
	for k in _n(6):
		puff(Kind.DIRT, pos + Vector3(_rng.randf_range(-2, 2), 0.5, _rng.randf_range(-2, 2)), _rng.randf_range(8.0, 14.0),
			_rng.randf_range(1.8, 3.2), k * 0.04, _rng.randf_range(10.0, 20.0), Vector2(_rng.randf_range(-4, 4), _rng.randf_range(-4, 4)))
	for k in _n(8):
		puff(Kind.SMOKE, pos + Vector3(0, 3, 0), _rng.randf_range(16.0, 28.0), _rng.randf_range(20.0, 32.0),
			0.25 + k * 1.1, _rng.randf_range(25.0, 55.0), Vector2(8.0, 3.0) + Vector2(_rng.randf_range(-2, 2), _rng.randf_range(-2, 2)))


## Fogonazo diminuto de una ametralladora o un fusil (se ve parpadear la trinchera enemiga).
func mg_flash(pos: Vector3) -> void:
	puff(Kind.FLASH, pos, 1.8, 0.09)
