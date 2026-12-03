class_name RouteEditor
extends Control
## Editor de recorridos del plan: en la etapa inicial se ve el mapa y se traza a dedo cómo avanza cada
## batallón y dónde se posiciona. Un trazo con el dedo (o el ratón) se simplifica a pocos puntos y entra
## en el plan como la orden `plan_route`. Con «Mover mapa» el dedo vuelve a mover la cámara.
##
## El dibujo de las rutas sobre el terreno lo hace la demo (`_redraw_routes`); aquí solo se captura el trazo.

signal changed  ## se trazó o borró un recorrido
signal closed

const MIN_STEP := 28.0  # m entre puntos del trazo en bruto
const MAX_POINTS := 8  # como Battle.ROUTE_MAX

var demo: Node  # la demo (ui/demo.gd): da el suelo bajo el dedo, el mando y el plan
var unit: StringName = &""
var drawing := true  # true = el dedo dibuja; false = mueve el mapa

var _stroke: Array[Vector2] = []
var _line := Line2D.new()
var _bar: PanelContainer
var _unit_box := HBoxContainer.new()
var _hint := Label.new()
var _mode_btn: Button
var _buttons: Dictionary = {}
var _group := ButtonGroup.new()
var _use_touch := false  # si llegan toques de verdad se ignora el ratón emulado


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 10
	mouse_filter = Control.MOUSE_FILTER_STOP
	_line.width = 5.0
	_line.default_color = Color(1.0, 0.92, 0.45, 0.95)
	add_child(_line)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(620, 0)
	v.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 64)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_unit_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_unit_box)
	v.add_child(scroll)
	var row := HBoxContainer.new()
	_mode_btn = _mk_btn("", func() -> void: set_drawing(not drawing), true)
	row.add_child(_mode_btn)
	row.add_child(_mk_btn(Strings.t("route_clear"), func() -> void: clear_unit(unit)))
	row.add_child(_mk_btn(Strings.t("route_clear_all"), func() -> void: clear_all()))
	row.add_child(_mk_btn(Strings.t("route_done"), func() -> void: close()))
	v.add_child(row)
	_bar = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.88)
	sb.set_content_margin_all(8)
	sb.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("panel", sb)
	_bar.add_child(v)
	_bar.position = Vector2(150, 6)
	add_child(_bar)
	visible = false


func _mk_btn(text: String, cb: Callable, toggle: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.custom_minimum_size = Vector2(150, 50)
	b.pressed.connect(cb)
	return b


## Abre el editor con los batallones que se pueden mandar.
func open(units: Array) -> void:
	for c in _unit_box.get_children():
		c.queue_free()
	_buttons.clear()
	for id: StringName in units:
		var uid := id
		var b := Button.new()
		b.text = String(demo.comms.units[id]["name"])
		b.toggle_mode = true
		b.button_group = _group
		b.custom_minimum_size = Vector2(130, 48)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func() -> void: select(uid))
		_unit_box.add_child(b)
		_buttons[id] = b
	visible = true
	_place_bar.call_deferred()
	if not units.is_empty():
		select(units[0] if unit == &"" or not units.has(unit) else unit)
	set_drawing(true)


func _place_bar() -> void:
	_bar.position = Vector2(165.0, maxf(get_viewport_rect().size.y - _bar.get_combined_minimum_size().y - 8.0, 110.0))


func close() -> void:
	visible = false
	demo.world.camera.set_process_unhandled_input(true)
	_stroke.clear()
	_line.clear_points()
	closed.emit()


func select(id: StringName) -> void:
	unit = id
	if _buttons.has(id):
		(_buttons[id] as Button).set_pressed_no_signal(true)
	_refresh_hint()
	demo.call("_redraw_routes")


func set_drawing(on: bool) -> void:
	drawing = on
	demo.world.camera.set_process_unhandled_input(not (on and visible))
	mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	_mode_btn.set_pressed_no_signal(not on)
	_mode_btn.text = Strings.t("route_draw") if not on else Strings.t("route_move")
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_hint()


func _refresh_hint() -> void:
	var name: String = demo.comms.units[unit]["name"] if unit != &"" and demo.comms.units.has(unit) else "-"
	var has: bool = demo.battle.plan["routes"].has(unit)
	_hint.text = Strings.t("route_hint_draw") % name if drawing else Strings.t("route_hint_move")
	if has and drawing:
		_hint.text += "  " + Strings.t("route_has")


func clear_unit(id: StringName) -> void:
	if id == &"":
		return
	demo.comms.command(&"plan_route", {"unit": id, "points": []})
	_refresh_hint()
	changed.emit()


func clear_all() -> void:
	for id in demo.battle.plan["routes"].keys():
		demo.comms.command(&"plan_route", {"unit": id, "points": []})
	_refresh_hint()
	changed.emit()


func _gui_input(event: InputEvent) -> void:
	if not drawing or unit == &"":
		return
	# Toques de verdad (pantalla táctil) o ratón; el ratón que Godot emula a partir del toque se ignora
	var pos := Vector2.ZERO
	var press := false
	var release := false
	var move := false
	if event is InputEventScreenTouch:
		_use_touch = true
		pos = (event as InputEventScreenTouch).position
		press = (event as InputEventScreenTouch).pressed
		release = not press
	elif event is InputEventScreenDrag:
		pos = (event as InputEventScreenDrag).position
		move = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _use_touch and (event as InputEventMouseButton).device == InputEvent.DEVICE_ID_EMULATION:
			accept_event()
			return
		pos = (event as InputEventMouseButton).position
		press = (event as InputEventMouseButton).pressed
		release = not press
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
		if _use_touch and (event as InputEventMouseMotion).device == InputEvent.DEVICE_ID_EMULATION:
			accept_event()
			return
		pos = (event as InputEventMouseMotion).position
		move = true
	else:
		return
	accept_event()
	if press:
		_stroke.clear()
		_line.clear_points()
		_add_point(pos, true)
	elif move:
		_add_point(pos, false)
	elif release:
		_finish()


func _add_point(screen: Vector2, first: bool) -> void:
	var hit: Variant = demo.call("_ground_hit", screen)
	if hit == null:
		return
	var p: Vector2 = hit
	if first or _stroke.is_empty() or p.distance_to(_stroke.back()) >= MIN_STEP * clampf(demo.world.camera.distance / 1500.0, 0.25, 3.0):
		_stroke.append(p)
		_line.add_point(screen)
	elif not _line.points.is_empty():
		_line.set_point_position(_line.get_point_count() - 1, screen)


func _finish() -> void:
	_line.clear_points()
	var pts: Array[Vector2] = []
	if _stroke.size() >= 2:
		pts = simplify(_stroke, MAX_POINTS)
	elif _stroke.size() == 1:
		pts = [_stroke[0]]  # un toque: el batallón va derecho a ese punto y se queda ahí
	if not pts.is_empty():
		if demo.battle.started:
			# En plena batalla es una orden: viaja por el canal elegido y puede perderse
			demo.comms.command(&"order", {"unit": unit, "kind": &"route", "channel": demo._channel, "target": pts})
			demo.show_toast(Strings.t("route_sent") % demo.comms.units[unit]["name"], 3.0)
		else:
			demo.comms.command(&"plan_route", {"unit": unit, "points": pts})
		changed.emit()
	_stroke.clear()
	_refresh_hint()


## Reduce el trazo a como mucho `max_points` puntos (Douglas-Peucker, subiendo la tolerancia hasta que quepa).
## Conserva siempre el primer y el último punto: el último es donde se posiciona el batallón.
## El primer punto del trazo (donde se puso el dedo) se descarta si está a menos de 40 m del batallón: la ruta
## empieza donde él está.
static func simplify(points: Array[Vector2], max_points: int) -> Array[Vector2]:
	if points.size() <= max_points:
		return points.duplicate()
	var eps := 4.0
	var out: Array[Vector2] = points.duplicate()
	while out.size() > max_points and eps < 4000.0:
		var keep := PackedByteArray()
		keep.resize(points.size())
		keep[0] = 1
		keep[points.size() - 1] = 1
		_dp(points, 0, points.size() - 1, eps, keep)
		out = []
		for i in points.size():
			if keep[i] == 1:
				out.append(points[i])
		eps *= 1.5
	return out


static func _dp(pts: Array[Vector2], a: int, b: int, eps: float, keep: PackedByteArray) -> void:
	if b <= a + 1:
		return
	var worst := -1.0
	var idx := -1
	for i in range(a + 1, b):
		var d := _dist_to_segment(pts[i], pts[a], pts[b])
		if d > worst:
			worst = d
			idx = i
	if worst > eps:
		keep[idx] = 1
		_dp(pts, a, idx, eps, keep)
		_dp(pts, idx, b, eps, keep)


static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
