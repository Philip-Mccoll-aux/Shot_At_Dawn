class_name RtsCamera
extends Node3D
## Cámara libre con zoom continuo, del frente completo hasta un batallón.
## Táctil: un dedo arrastra, dos dedos pellizcan (zoom), giran (rotación) y suben/bajan
## (inclinación). Un toque corto emite `tapped`. En escritorio el ratón emula un dedo y la
## rueda hace zoom; WASD y QE son atajos de desarrollo. El joystick virtual alimenta `external_pan`.

signal moved
signal tapped(screen_pos: Vector2)

const TAP_MAX_SECONDS := 0.35
const TAP_MAX_MOVE_PX := 14.0
const MIN_PITCH := 25.0  # grados: nunca se ve el horizonte
const MAX_PITCH := 75.0

var focus := Vector3(0, 60, 0)
var yaw: float = 0.0
var pitch: float = deg_to_rad(48.0)
var distance: float = 450.0
var min_distance: float = 12.0
var max_distance: float = 3600.0
var bounds := Rect2(-500, -1000, 2750, 2000)
var height_fn: Callable = func(_x: float, _z: float) -> float: return 0.0
## Horizonte mínimo del nivel de calidad; con zoom lejano crece solo.
var base_far: float = 2500.0
## Entrada del joystick (convención de pantalla: y negativa = adelante), de -1 a 1.
var external_pan := Vector2.ZERO

var camera := Camera3D.new()
var _touches: Dictionary = {}
var _press_time: Dictionary = {}
var _press_moved: Dictionary = {}
var _tap_ok := false
var _tween: Tween


func _ready() -> void:
	camera.near = 0.4
	camera.far = base_far
	camera.fov = 55.0
	add_child(camera)
	camera.make_current()
	_apply()


## Salta de golpe (sin animación).
func focus_on(world_xz: Vector2, dist: float = -1.0) -> void:
	_cancel_fly()
	focus.x = world_xz.x
	focus.z = world_xz.y
	if dist > 0.0:
		distance = clampf(dist, min_distance, max_distance)
	_apply()


## Vuela suavemente hasta un punto. `new_pitch` en grados (<0 = conservar). Con duración 0 salta.
func fly_to(world_xz: Vector2, dist: float, new_pitch: float = -1.0, duration: float = 0.9) -> void:
	_cancel_fly()
	var f0 := Vector2(focus.x, focus.z)
	var d0 := distance
	var p0 := pitch
	var d1 := clampf(dist, min_distance, max_distance)
	var p1 := p0 if new_pitch < 0.0 else clampf(deg_to_rad(new_pitch), deg_to_rad(MIN_PITCH), deg_to_rad(MAX_PITCH))
	var target := Vector2(clampf(world_xz.x, bounds.position.x, bounds.end.x), clampf(world_xz.y, bounds.position.y, bounds.end.y))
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


func zoom_by(factor: float) -> void:
	_cancel_fly()
	distance = clampf(distance * factor, min_distance, max_distance)
	_apply()


func is_flying() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


func _cancel_fly() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_cancel_fly()
			_tap_ok = _touches.is_empty()  # solo cuenta como toque si es el único dedo
			_touches[t.index] = t.position
			_press_time[t.index] = Time.get_ticks_msec()
			_press_moved[t.index] = 0.0
		else:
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
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		var prev: Vector2 = _touches.get(d.index, d.position)
		_touches[d.index] = d.position
		_press_moved[d.index] = _press_moved.get(d.index, 0.0) + d.relative.length()
		if _touches.size() == 1:
			_pan(-d.relative * distance * 0.0016)
		elif _touches.size() == 2:
			_tap_ok = false
			var other := Vector2.ZERO
			for k in _touches:
				if k != d.index:
					other = _touches[k]
			var old_len := prev.distance_to(other)
			var new_len := d.position.distance_to(other)
			if old_len > 1.0 and new_len > 1.0:
				distance = clampf(distance * old_len / new_len, min_distance, max_distance)
				yaw -= (d.position - other).angle() - (prev - other).angle()
			pitch = clampf(pitch + d.relative.y * 0.002, deg_to_rad(MIN_PITCH), deg_to_rad(MAX_PITCH))
		_apply()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.pressed and m.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(0.88)
		elif m.pressed and m.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 0.88)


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
	camera.far = maxf(base_far, distance * 1.7 + 1500.0)  # con zoom lejano hay que ver más lejos
	global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	camera.global_transform = Transform3D(basis, pos).looking_at(focus, Vector3.UP)
	moved.emit()
