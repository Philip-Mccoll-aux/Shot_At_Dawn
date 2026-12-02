class_name AmbientFire
extends Node
## Bombardeo de ambiente (solo cosmético) hasta que haya combate de verdad (Iteración 4): las baterías
## detrás del puesto de mando disparan de vez en cuando y los proyectiles caen sobre las líneas alemanas;
## de tanto en tanto, el fuego de contrabatería enemigo cae sobre las británicas. Cuando existan las órdenes
## de artillería, `FxView.muzzle_blast` y `shell_burst` se llamarán desde los eventos de la simulación.
##
## No se generan efectos lejos de la cámara (no se ven y ocupan el buffer).

const GATE := 1800.0  # metros: más lejos de la cámara no se generan efectos
const FLIGHT_MIN := 1.4
const FLIGHT_MAX := 2.8

var fx: FxView
var height: TerrainHeight
var camera: RtsCamera
var guns: Array[Dictionary] = []  # {pos: Vector2, yaw: float, heavy: bool}
var targets: Array[Vector2] = []  # zonas alemanas
var counter_targets: Array[Vector2] = []  # zonas británicas (contrabatería enemiga)
var active := true
## Multiplica la cadencia (la calidad baja dispara menos).
var rate: float = 1.0
var fired: int = 0
var impacts: int = 0
var counter_impacts: int = 0

var _rng := RandomNumberGenerator.new()
var _timer: float = 1.0
var _clock: float = 0.0
var _pending: Array[Dictionary] = []  # {t, pos}


func _init() -> void:
	_rng.seed = 1916


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not active or fx == null:
		return
	_clock += delta
	var still: Array[Dictionary] = []
	for p: Dictionary in _pending:
		if p["t"] <= _clock:
			_impact(p["pos"])
		else:
			still.append(p)
	_pending = still
	_timer -= delta
	if _timer <= 0.0 and not guns.is_empty():
		_timer = _rng.randf_range(1.2, 4.5) / maxf(rate, 0.05)
		_fire()


func _near_camera(p: Vector2) -> bool:
	if camera == null:
		return true
	return p.distance_to(Vector2(camera.focus.x, camera.focus.z)) <= GATE


func _ground(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, (height.height_at(p.x, p.y) if height != null else 0.0) + lift, p.y)


func _fire() -> void:
	var g: Dictionary = guns[_rng.randi_range(0, guns.size() - 1)]
	var gp: Vector2 = g["pos"]
	var counter := _rng.randf() < 0.12 and not counter_targets.is_empty()
	var tgt: Vector2 = targets[_rng.randi_range(0, targets.size() - 1)] if not targets.is_empty() else gp
	tgt += Vector2(_rng.randf_range(-25.0, 25.0), _rng.randf_range(-25.0, 25.0))
	if _near_camera(gp):
		var fwd := Basis(Vector3.UP, g["yaw"]) * Vector3(0, 0, -1)
		var heavy: bool = g.get("heavy", false)
		var muzzle := _ground(gp) + fwd * (1.8 if heavy else 2.3) + Vector3(0, 1.7 if heavy else 1.4, 0)
		fx.muzzle_blast(muzzle, fwd, heavy)
		fired += 1
		_pending.append({"t": _clock + _rng.randf_range(FLIGHT_MIN, FLIGHT_MAX), "pos": tgt, "counter": false})
	if counter:
		var ct: Vector2 = counter_targets[_rng.randi_range(0, counter_targets.size() - 1)]
		ct += Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-20.0, 20.0))
		_pending.append({"t": _clock + _rng.randf_range(0.8, 2.2), "pos": ct, "counter": true})


func _impact(p: Vector2) -> void:
	if not _near_camera(p):
		return
	fx.shell_burst(_ground(p))
	impacts += 1
