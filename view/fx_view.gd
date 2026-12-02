class_name FxView
extends Node3D
## Humo, polvo y fogonazos de la artillería. Una sola llamada de dibujo: un MultiMesh de cuadrados que
## miran a la cámara, usado como buffer circular; el shader anima cada bocanada (ver fx_puff.gdshader).
## Es solo cosmético: no afecta a la simulación y usa su propio azar.

const SHADER := preload("res://view/fx_puff.gdshader")

enum Kind { FLASH = 0, SMOKE = 1, DIRT = 2, CHALK = 3, SCREEN = 4 }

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
	var i := _free_slot()
	var spawn := now + delay
	_mm.set_instance_custom_data(i, Color(spawn, life, size, float(kind)))
	_mm.set_instance_transform(i, Transform3D(Basis(Vector3(rise, 0, 0), Vector3(drift.x, 0, 0), Vector3(drift.y, 0, 0)), pos))
	_log[i] = {"spawn": spawn, "life": life, "kind": kind}
	spawned_total += 1


## Ranura para una bocanada nueva: la siguiente que ya terminó; si están todas vivas, la que antes
## iba a acabar. Así el humo largo (la mina, una cortina) no lo pisan los fogonazos de la barrera.
func _free_slot() -> int:
	var best := _next
	var best_end := INF
	for k in _capacity:
		var i := (_next + k) % _capacity
		var e: Dictionary = _log[i]
		var end: float = e["spawn"] + e["life"]
		if end < now and e["spawn"] < now:
			best = i
			break
		if end < best_end:
			best_end = end
			best = i
	_next = (best + 1) % _capacity
	return best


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


## La explosión de una mina: un fogonazo enorme, una columna de tierra de más de cien metros y una nube
## que tarda un minuto largo en irse. Pocas bocanadas pero muy grandes (cabe en el presupuesto de Low).
func mine_blast(pos: Vector3) -> void:
	puff(Kind.FLASH, pos + Vector3(0, 10, 0), 160.0, 1.0)
	for k in 16:  # la columna de tiza: sube más de 200 m y cae
		puff(Kind.CHALK, pos + Vector3(_rng.randf_range(-14, 14), 2.0, _rng.randf_range(-14, 14)), _rng.randf_range(50.0, 90.0),
			_rng.randf_range(5.0, 9.0), k * 0.06, _rng.randf_range(120.0, 240.0), Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-10, 10)))
	for k in 8:  # el anillo de tierra que se abre a ras de suelo
		var dir := Vector2.from_angle(TAU * k / 8.0)
		puff(Kind.DIRT, pos + Vector3(dir.x * 10.0, 1.0, dir.y * 10.0), _rng.randf_range(40.0, 60.0), _rng.randf_range(6.0, 10.0),
			0.1, _rng.randf_range(10.0, 25.0), dir * _rng.randf_range(60.0, 90.0))
	for k in 12:
		puff(Kind.SMOKE, pos + Vector3(_rng.randf_range(-15, 15), 8.0, _rng.randf_range(-15, 15)), _rng.randf_range(80.0, 130.0),
			_rng.randf_range(60.0, 90.0), 0.4 + k * 0.5, _rng.randf_range(30.0, 70.0), Vector2(6.0, 2.0) + Vector2(_rng.randf_range(-2, 2), _rng.randf_range(-2, 2)))


## Una bocanada de la cortina de humo: blanca, baja, ancha y que deriva con el viento.
func smoke_screen(pos: Vector3, size: float) -> void:
	puff(Kind.SCREEN, pos, size, _rng.randf_range(22.0, 30.0), 0.0, _rng.randf_range(6.0, 14.0), Vector2(_rng.randf_range(30.0, 50.0), _rng.randf_range(5.0, 15.0)))


## Bengala: un punto de luz que sube, cuelga y cae despacio, con su rastro de humo.
func flare(pos: Vector3) -> void:
	puff(Kind.FLASH, pos + Vector3(0, 4, 0), 7.0, 7.0, 0.0, 90.0, Vector2(6.0, 2.0))
	puff(Kind.FLASH, pos + Vector3(0, 4, 0), 16.0, 7.0, 0.0, 90.0, Vector2(6.0, 2.0))
	for k in 5:
		puff(Kind.SMOKE, pos + Vector3(0, 4 + k * 16, 0), 5.0, 14.0, 0.3 + k * 0.4, 12.0, Vector2(8.0, 3.0))


## Fogonazo diminuto de una ametralladora o un fusil (se ve parpadear la trinchera enemiga).
func mg_flash(pos: Vector3) -> void:
	puff(Kind.FLASH, pos, 1.8, 0.09)
