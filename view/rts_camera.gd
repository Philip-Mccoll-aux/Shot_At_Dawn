class_name RtsCamera
extends Node3D
## Cámara con tres niveles de zoom predefinidos: mapa de varios frentes (0), batalla (1) y
## escaramuza (2). Pellizcar acerca o aleja con la mano y, al soltar, se ajusta al nivel más
## cercano con una animación corta; así el coste de dibujo de cada nivel es predecible (ver
## `WorldView.LEVEL_BUDGET`). Un dedo arrastra, dos dedos giran e inclinan un poco. Un toque corto
## emite `tapped` y una pulsación larga emite `long_pressed` (abre el menú radial). En escritorio el
## ratón emula un dedo; la rueda cambia de nivel; WASD y QE son atajos de desarrollo.

signal moved
signal tapped(screen_pos: Vector2)
signal long_pressed(screen_pos: Vector2, finger: int)
signal level_changed(level: int)

const TAP_MAX_SECONDS := 0.35
const TAP_MAX_MOVE_PX := 14.0
const MIN_PITCH := 20.0  # grados: a ras de suelo se ve algo de horizonte (hay cielo)
const MAX_PITCH := 75.0
const WHEEL_COOLDOWN_MS := 160

## Niveles de zoom: del más lejano al más cercano.
var zoom_levels: Array[Dictionary] = [
	{"distance": 3300.0, "pitch": 62.0},  # 0: mapa de varios frentes
	{"distance": 600.0, "pitch": 45.0},   # 1: batalla
	{"distance": 140.0, "pitch": 34.0},   # 2: escaramuza (cerca, sin que se note el low-poly)
	{"distance": 45.0, "pitch": 22.0},    # 3: a ras de suelo, entre los hombres
]
var level: int = 1
var long_press_seconds: float = 0.45

var focus := Vector3(0, 60, 0)
var yaw: float = 0.0
var pitch: float = deg_to_rad(45.0)
var distance: float = 600.0
var bounds := Rect2(-500, -1000, 2750, 2000)
var height_fn: Callable = func(_x: float, _z: float) -> float: return 0.0
## Horizonte mínimo; con zoom lejano crece solo.
var base_far: float = 800.0
## Entrada del joystick (convención de pantalla: y negativa = adelante), de -1 a 1.
var external_pan := Vector2.ZERO

var camera := Camera3D.new()
var _touches: Dictionary = {}
var _press_time: Dictionary = {}
var _press_moved: Dictionary = {}
var _ignored: Dictionary = {}  # dedos cuyo gesto ya no es de la cámara (pulsación larga)
var _tap_ok := false
var _pinched := false
var _tween: Tween
var _last_wheel_ms: int = 0


func _ready() -> void:
	camera.near = 0.4
	camera.far = base_far
	camera.fov = 55.0
	add_child(camera)
	camera.make_current()
	distance = zoom_levels[level]["distance"]
	pitch = deg_to_rad(zoom_levels[level]["pitch"])
	_apply()


# ------------------------------------------------------------------ niveles de zoom

func min_distance() -> float:
	return float(zoom_levels[zoom_levels.size() - 1]["distance"]) * 0.7


func max_distance() -> float:
	return float(zoom_levels[0]["distance"]) * 1.1


## Nivel cuya distancia es la más cercana a la actual (en escala logarítmica).
func nearest_level() -> int:
	var best := 0
	var best_d := INF
	for i in zoom_levels.size():
		var d := absf(log(distance) - log(float(zoom_levels[i]["distance"])))
		if d < best_d:
			best_d = d
			best = i
	return best


## Va a un nivel de zoom, conservando el punto de enfoque (o yendo a `at`).
func set_level(i: int, duration: float = 0.55, at: Variant = null) -> void:
	i = clampi(i, 0, zoom_levels.size() - 1)
	var target := Vector2(focus.x, focus.z) if at == null else (at as Vector2)
	var changed := i != level
	level = i
	fly_to(target, zoom_levels[i]["distance"], zoom_levels[i]["pitch"], duration)
	if changed:
		level_changed.emit(level)


## dir > 0 acerca (hacia la escaramuza), dir < 0 aleja (hacia el mapa).
func step_level(dir: int, duration: float = 0.55) -> void:
	set_level(level + (1 if dir > 0 else -1), duration)


func zoom_by(factor: float) -> void:
	step_level(1 if factor < 1.0 else -1)


# ------------------------------------------------------------------ vuelo

## Salta de golpe (sin animación). Si se da `dist`, adopta el nivel más cercano.
func focus_on(world_xz: Vector2, dist: float = -1.0) -> void:
	_cancel_fly()
	focus.x = world_xz.x
	focus.z = world_xz.y
	if dist > 0.0:
		distance = clampf(dist, min_distance(), max_distance())
		_sync_level()
	_apply()


## Vuela suavemente hasta un punto. `new_pitch` en grados (<0 = conservar). Con duración 0 salta.
func fly_to(world_xz: Vector2, dist: float, new_pitch: float = -1.0, duration: float = 0.9) -> void:
	_cancel_fly()
	var f0 := Vector2(focus.x, focus.z)
	var d0 := distance
	var p0 := pitch
	var d1 := clampf(dist, min_distance(), max_distance())
	var p1 := p0 if new_pitch < 0.0 else clampf(deg_to_rad(new_pitch), deg_to_rad(MIN_PITCH), deg_to_rad(MAX_PITCH))
	var target := Vector2(clampf(world_xz.x, bounds.position.x, bounds.end.x), clampf(world_xz.y, bounds.position.y, bounds.end.y))
	var new_level := _level_of(d1)
	if new_level != level:
		level = new_level
		level_changed.emit(level)
	if duration <= 0.0 or not is_inside_tree():
		focus.x = target.x
		focus.z = target.y
		distance = d1
		pitch = p1
		_apply()
		return
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(func(t: float) -> void:
		var p := f0.lerp(target, t)
		focus.x = p.x
		focus.z = p.y
		distance = exp(lerpf(log(d0), log(d1), t))  # el zoom se interpola en escala logarítmica
		pitch = lerpf(p0, p1, t)
		_apply(), 0.0, 1.0, duration)


func _level_of(d: float) -> int:
	var best := 0
	var best_d := INF
	for i in zoom_levels.size():
		var e := absf(log(d) - log(float(zoom_levels[i]["distance"])))
		if e < best_d:
			best_d = e
			best = i
	return best


func _sync_level() -> void:
	var n := nearest_level()
	if n != level:
		level = n
		level_changed.emit(level)


func is_flying() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


func _cancel_fly() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


# ------------------------------------------------------------------ entrada

func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): move.y -= 1
	if Input.is_key_pressed(KEY_S): move.y += 1
	if Input.is_key_pressed(KEY_A): move.x -= 1
	if Input.is_key_pressed(KEY_D): move.x += 1
	move += external_pan
	var turning := Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E)
	if Input.is_key_pressed(KEY_Q): yaw -= delta
	if Input.is_key_pressed(KEY_E): yaw += delta
	if move != Vector2.ZERO or turning:
		if move != Vector2.ZERO:
			_cancel_fly()
		_pan(move * distance * 1.2 * delta)
		_apply()
	_check_long_press(Time.get_ticks_msec())


## Una pulsación sostenida sin moverse, con un solo dedo, abre el menú radial.
func _check_long_press(now_ms: int) -> void:
	if _touches.size() != 1 or not _tap_ok:
		return
	var idx: int = _touches.keys()[0]
	if _press_moved.get(idx, 0.0) >= TAP_MAX_MOVE_PX:
		return
	if (now_ms - int(_press_time.get(idx, now_ms))) / 1000.0 < long_press_seconds:
		return
	var pos: Vector2 = _touches[idx]
	_touches.erase(idx)
	_press_time.erase(idx)
	_press_moved.erase(idx)
	_ignored[idx] = true
	_tap_ok = false
	long_pressed.emit(pos, idx)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_cancel_fly()
			_ignored.erase(t.index)
			_tap_ok = _touches.is_empty()  # solo cuenta como toque si es el único dedo
			_touches[t.index] = t.position
			_press_time[t.index] = Time.get_ticks_msec()
			_press_moved[t.index] = 0.0
			if _touches.size() == 1:
				_pinched = false
		else:
			if _ignored.has(t.index):
				_ignored.erase(t.index)
				return
			var started: int = _press_time.get(t.index, 0)
			var moved: float = _press_moved.get(t.index, 0.0)
			var was_single := _touches.size() == 1
			if _tap_ok and was_single and moved < TAP_MAX_MOVE_PX \
					and (Time.get_ticks_msec() - started) / 1000.0 < TAP_MAX_SECONDS:
				tapped.emit(t.position)
			_touches.erase(t.index)
			_press_time.erase(t.index)
			_press_moved.erase(t.index)
			if _touches.is_empty():
				_tap_ok = false
				if _pinched:  # al terminar el pellizco, se ajusta al nivel más cercano
					_pinched = false
					set_level(nearest_level(), 0.4)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _ignored.has(d.index):
			return
		var prev: Vector2 = _touches.get(d.index, d.position)
		_touches[d.index] = d.position
		_press_moved[d.index] = _press_moved.get(d.index, 0.0) + d.relative.length()
		if _touches.size() == 1:
			_pan(-d.relative * distance * 0.0016)
		elif _touches.size() == 2:
			_tap_ok = false
			_pinched = true
			var other := Vector2.ZERO
			for k in _touches:
				if k != d.index:
					other = _touches[k]
			var old_len := prev.distance_to(other)
			var new_len := d.position.distance_to(other)
			if old_len > 1.0 and new_len > 1.0:
				distance = clampf(distance * old_len / new_len, min_distance(), max_distance())
				yaw -= (d.position - other).angle() - (prev - other).angle()
			pitch = clampf(pitch + d.relative.y * 0.002, deg_to_rad(MIN_PITCH), deg_to_rad(MAX_PITCH))
		_apply()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.pressed and (m.button_index == MOUSE_BUTTON_WHEEL_UP or m.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var now := Time.get_ticks_msec()
			if now - _last_wheel_ms >= WHEEL_COOLDOWN_MS:  # una vuelta de rueda = un nivel
				_last_wheel_ms = now
				step_level(1 if m.button_index == MOUSE_BUTTON_WHEEL_UP else -1)


## `rel` sigue la convención de pantalla: x a la derecha, y hacia abajo (y negativa = adelante).
func _pan(rel: Vector2) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	focus += right * rel.x - fwd * rel.y
	focus.x = clampf(focus.x, bounds.position.x, bounds.end.x)
	focus.z = clampf(focus.z, bounds.position.y, bounds.end.y)


func _apply() -> void:
	focus.y = height_fn.call(focus.x, focus.z)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	var pos := focus + basis * Vector3(0, 0, distance)
	var ground: float = height_fn.call(pos.x, pos.z) + 4.0
	if pos.y < ground:
		pos.y = ground
	camera.far = maxf(base_far, distance * 1.7 + 800.0)  # con zoom lejano hay que ver más lejos
	global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	camera.global_transform = Transform3D(basis, pos).looking_at(focus, Vector3.UP)
	moved.emit()
