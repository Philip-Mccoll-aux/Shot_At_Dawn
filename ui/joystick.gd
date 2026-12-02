class_name VirtualJoystick
extends Control
## Joystick virtual para mover la cámara con el pulgar. Solo atiende eventos táctiles
## (en escritorio, Godot emula toque desde el ratón). `value` va de -1 a 1 en cada eje,
## con la convención de pantalla: y negativa = arriba = adelante.

const DEADZONE := 0.12

var value := Vector2.ZERO
var radius: float = 70.0

var _finger: int = -1
var _knob := Vector2.ZERO


func _init() -> void:
	custom_minimum_size = Vector2(170, 170)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _finger == -1:
			_finger = t.index
			_update(t.position)
			accept_event()
		elif not t.pressed and t.index == _finger:
			_release()
			accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _finger:
			_update(d.position)
			accept_event()


func _update(local_pos: Vector2) -> void:
	var offset := local_pos - size * 0.5
	if offset.length() > radius:
		offset = offset.normalized() * radius
	_knob = offset
	var v := offset / radius
	value = Vector2.ZERO if v.length() < DEADZONE else v
	queue_redraw()


func _release() -> void:
	_finger = -1
	_knob = Vector2.ZERO
	value = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	draw_circle(c, radius + 8.0, Color(0.05, 0.05, 0.04, 0.45))
	draw_arc(c, radius + 8.0, 0.0, TAU, 48, Color(0.85, 0.82, 0.7, 0.55), 3.0)
	draw_circle(c + _knob, 30.0, Color(0.85, 0.82, 0.7, 0.75 if _finger != -1 else 0.5))
