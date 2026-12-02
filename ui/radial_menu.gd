class_name RadialMenu
extends Control
## Menú radial para el dedo. Mantener pulsado un punto del mapa hace aparecer las categorías
## alrededor del dedo; moverlo hacia una de ellas y llegar al borde del anillo entra en su submenú,
## que se recentra bajo el dedo, y así hasta las opciones finales. Soltar sobre una opción la ejecuta;
## soltar sobre una categoría deja el menú abierto para tocar sus opciones; soltar en el centro cancela.
##
## Dos modos: "dedo" (el gesto sigue en marcha) y "toque" (el menú queda abierto y se toca cada
## opción; el centro vuelve atrás). Es modal: mientras está abierto, consume los eventos táctiles.

signal item_chosen(item: Dictionary)
signal closed

const DEAD_R := 36.0      # zona central: volver atrás / cancelar
const COMMIT_R := 118.0   # más allá de esto, el dedo "entra" en el sector
const INNER_R := 50.0
const OUTER_R := 170.0
const START_ANGLE := -PI / 2.0  # la primera entrada va arriba y el resto sigue en sentido horario

## Entradas de primer nivel: [{"label", "enabled", "children": [...]}] o con "item" si es una hoja.
var tree: Array = []
var title: String = ""

var _open := false
var _finger: int = -1  # -1 = modo toque
var _center := Vector2.ZERO
var _pos := Vector2.ZERO
var _stack: Array = []  # entradas de los niveles superiores (para volver atrás)
var _entries: Array = []
var _hover: int = -1
var _breadcrumb: Array[String] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Árbol desde los datos del menú de órdenes (data/menu.json).
## `has_point`: el menú se abrió manteniendo el mapa (hay un punto para «avanzar aquí»).
static func build_tree(has_point: bool = false) -> Array:
	var out: Array = []
	for cat: Dictionary in OrderMenu.categories():
		var kids: Array = []
		for it: Dictionary in cat["items"]:
			var on: bool = it.get("enabled", false)
			var note := OrderMenu.soon_text(it)
			if on and OrderMenu.needs_point(it) and not has_point:
				on = false
				note = Strings.t("needs_point")
			kids.append({"label": OrderMenu.label(it), "enabled": on, "item": it, "note": note})
		out.append({"label": OrderMenu.label(cat), "enabled": true, "children": kids})
	return out


## Índice de la entrada hacia la que apunta `offset` (respecto del centro), o -1 si está en la zona
## muerta. La entrada 0 está arriba; las siguientes siguen en sentido horario.
static func sector_for(offset: Vector2, n: int, dead_r: float = DEAD_R) -> int:
	if n <= 0 or offset.length() < dead_r:
		return -1
	var step := TAU / float(n)
	var rel := fposmod(offset.angle() - START_ANGLE + step * 0.5, TAU)
	return int(rel / step) % n


## Ángulo (hacia el que apunta) de la entrada i de n.
static func angle_of(i: int, n: int) -> float:
	return START_ANGLE + TAU * float(i) / float(n)


func is_open() -> bool:
	return _open


func center() -> Vector2:
	return _center


func entries() -> Array:
	return _entries


func level() -> int:
	return _stack.size()


## Abre con el gesto en marcha: `finger` es el índice del dedo que mantiene pulsado.
func open_finger(at: Vector2, finger: int) -> void:
	_start(at, finger)


## Abre en modo toque (por ejemplo desde un botón): las opciones se tocan.
func open_tap(at: Vector2) -> void:
	_start(at, -1)


## Entra en el submenú de la entrada `idx` sin mover el centro (modo toque).
func enter(idx: int) -> void:
	if _open and idx >= 0 and idx < _entries.size() and _entries[idx].has("children"):
		_finger = -1
		_descend(idx, _center)
		queue_redraw()


func close() -> void:
	if not _open:
		return
	_open = false
	_finger = -1
	_stack.clear()
	_breadcrumb.clear()
	queue_redraw()
	closed.emit()


func _start(at: Vector2, finger: int) -> void:
	_open = true
	_finger = finger
	_stack.clear()
	_breadcrumb.clear()
	_entries = tree
	_center = _clamp_center(at)
	_pos = at
	_hover = -1
	queue_redraw()


func _clamp_center(c: Vector2) -> Vector2:
	var vs := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	var m := OUTER_R + 10.0
	return Vector2(clampf(c.x, m, maxf(m, vs.x - m)), clampf(c.y, m, maxf(m, vs.y - m)))


func _consume() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close()
		_consume()
		return
	if _finger != -1:
		if event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _finger:
			_pos = (event as InputEventScreenDrag).position
			_update_finger()
			_consume()
		elif event is InputEventScreenTouch and (event as InputEventScreenTouch).index == _finger \
				and not (event as InputEventScreenTouch).pressed:
			_pos = (event as InputEventScreenTouch).position
			_release()
			_consume()
		return
	# Modo toque: modal.
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_tap(t.position)
		_consume()
	elif event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion:
		_consume()


func _update_finger() -> void:
	var offset := _pos - _center
	var idx := sector_for(offset, _entries.size())
	_hover = idx
	if idx >= 0 and offset.length() > COMMIT_R and _entries[idx].has("children"):
		_descend(idx, _pos)  # el submenú se recentra bajo el dedo: el gesto sigue
	queue_redraw()


func _release() -> void:
	var offset := _pos - _center
	var idx := sector_for(offset, _entries.size())
	if idx < 0:
		close()  # soltar en el centro cancela
		return
	var e: Dictionary = _entries[idx]
	if e.has("children"):
		_finger = -1  # queda abierto: se tocan las opciones
		_descend(idx, _center)
		queue_redraw()
	elif e.get("enabled", false):
		item_chosen.emit(e["item"])
		close()
	else:
		_finger = -1  # una opción «próximamente»: se queda abierto para verla
		queue_redraw()


func _tap(pos: Vector2) -> void:
	var offset := pos - _center
	if offset.length() < DEAD_R:
		_back()
		return
	if offset.length() > OUTER_R + 30.0:
		close()
		return
	var idx := sector_for(offset, _entries.size())
	if idx < 0:
		return
	var e: Dictionary = _entries[idx]
	if e.has("children"):
		_descend(idx, _center)
	elif e.get("enabled", false):
		item_chosen.emit(e["item"])
		close()
	queue_redraw()


func _descend(idx: int, new_center: Vector2) -> void:
	var e: Dictionary = _entries[idx]
	_stack.append(_entries)
	_breadcrumb.append(e["label"])
	_entries = e["children"]
	_center = _clamp_center(new_center)
	_hover = -1


func _back() -> void:
	if _stack.is_empty():
		close()
		return
	_entries = _stack.pop_back()
	_breadcrumb.pop_back()
	_hover = -1
	queue_redraw()


# ------------------------------------------------------------------ dibujo

func _draw() -> void:
	if not _open:
		return
	var n := _entries.size()
	draw_circle(_center, OUTER_R + 16.0, Color(0.03, 0.03, 0.02, 0.38))
	var font := ThemeDB.fallback_font
	var step := TAU / float(maxi(n, 1))
	for i in n:
		var e: Dictionary = _entries[i]
		var a0 := angle_of(i, n) - step * 0.5 + 0.03
		var a1 := angle_of(i, n) + step * 0.5 - 0.03
		var on: bool = e.get("enabled", false)
		var col := Color(0.10, 0.09, 0.08, 0.88)
		if i == _hover and on:
			col = Color(0.72, 0.58, 0.20, 0.95)
		elif not on:
			col = Color(0.12, 0.12, 0.12, 0.7)
		draw_polygon(_ring_sector(a0, a1), PackedColorArray([col]))
		var mid := _center + Vector2.from_angle(angle_of(i, n)) * (INNER_R + (OUTER_R - INNER_R) * 0.55)
		var text: String = e["label"]
		var tcol := Color(0.93, 0.9, 0.8) if on else Color(0.55, 0.55, 0.52)
		if e.has("children"):
			text += " ›"
		var w := 112.0
		draw_multiline_string(font, mid + Vector2(-w * 0.5, 6.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, 16, 2, tcol)
		if not on and e.get("note", "") != "":
			draw_string(font, mid + Vector2(-w * 0.5, 40.0), e["note"], HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color(0.6, 0.6, 0.55))
	# Centro: título o «atrás»
	draw_circle(_center, INNER_R - 6.0, Color(0.06, 0.055, 0.05, 0.95))
	var hub := _breadcrumb[_breadcrumb.size() - 1] if not _breadcrumb.is_empty() else title
	draw_multiline_string(font, _center + Vector2(-INNER_R + 8.0, 4.0), ("‹ " if not _breadcrumb.is_empty() else "") + hub,
		HORIZONTAL_ALIGNMENT_CENTER, (INNER_R - 8.0) * 2.0, 13, 2, Color(0.85, 0.82, 0.7))
	if _finger != -1:
		draw_line(_center, _pos, Color(0.9, 0.8, 0.4, 0.7), 3.0)
		draw_circle(_pos, 9.0, Color(0.95, 0.85, 0.45, 0.9))


func _ring_sector(a0: float, a1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := 10
	for k in steps + 1:
		pts.append(_center + Vector2.from_angle(lerpf(a0, a1, float(k) / steps)) * OUTER_R)
	for k in range(steps, -1, -1):
		pts.append(_center + Vector2.from_angle(lerpf(a0, a1, float(k) / steps)) * INNER_R)
	return pts
