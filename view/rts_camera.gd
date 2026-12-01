class_name RtsCamera
extends Node3D
## Cámara libre con zoom continuo. Táctil: un dedo arrastra, dos dedos pellizcan (zoom),
## giran (rotación) y suben/bajan (inclinación). En escritorio: el ratón emula un dedo y la
## rueda hace zoom; WASD y QE son atajos de desarrollo.

signal moved

var focus := Vector3(0, 60, 0)
var yaw: float = 0.0
var pitch: float = deg_to_rad(48.0)
var distance: float = 450.0
var min_distance: float = 12.0
var max_distance: float = 2200.0
var bounds := Rect2(-500, -1000, 2750, 2000)
var height_fn: Callable = func(_x: float, _z: float) -> float: return 0.0

var camera := Camera3D.new()
var _touches: Dictionary = {}


func _ready() -> void:
	camera.near = 0.4
	camera.far = 3500.0
	camera.fov = 55.0
	add_child(camera)
	camera.make_current()
	_apply()


func focus_on(world_xz: Vector2, dist: float = -1.0) -> void:
	focus.x = world_xz.x
	focus.z = world_xz.y
	if dist > 0.0:
		distance = clampf(dist, min_distance, max_distance)
	_apply()


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): move.y -= 1
	if Input.is_key_pressed(KEY_S): move.y += 1
	if Input.is_key_pressed(KEY_A): move.x -= 1
	if Input.is_key_pressed(KEY_D): move.x += 1
	if Input.is_key_pressed(KEY_Q): yaw -= delta
	if Input.is_key_pressed(KEY_E): yaw += delta
	if move != Vector2.ZERO or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E):
		_pan(move * distance * 1.2 * delta)
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		var prev: Vector2 = _touches.get(d.index, d.position)
		_touches[d.index] = d.position
		if _touches.size() == 1:
			_pan(-d.relative * distance * 0.0016)
		elif _touches.size() == 2:
			var other: Vector2 = Vector2.ZERO
			for k in _touches:
				if k != d.index:
					other = _touches[k]
			var old_len := prev.distance_to(other)
			var new_len := d.position.distance_to(other)
			if old_len > 1.0 and new_len > 1.0:
				distance = clampf(distance * old_len / new_len, min_distance, max_distance)
				yaw -= (d.position - other).angle() - (prev - other).angle()
			pitch = clampf(pitch + d.relative.y * 0.004 * 0.5, deg_to_rad(12.0), deg_to_rad(85.0))
		_apply()
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.pressed and m.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance * 0.88, min_distance, max_distance)
			_apply()
		elif m.pressed and m.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance / 0.88, min_distance, max_distance)
			_apply()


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
	global_transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	camera.global_transform = Transform3D(basis, pos).looking_at(focus, Vector3.UP)
	moved.emit()
