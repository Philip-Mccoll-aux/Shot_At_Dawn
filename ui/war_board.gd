class_name WarBoard
extends Control
## Tablero de guerra: la fase de plan, vista desde arriba a pantalla completa sobre un mapa esquemático
## del frente. La línea de frente corre en horizontal (el norte a la izquierda, los británicos abajo y
## los alemanes arriba, como se ve al mirar hacia el este). Cada batallón es una pieza; la artillería de
## cada sector y la mina también. Se toca una pieza y aparece, a su lado, un panel pequeño con lo que se
## puede programar. Nada más está a la vista: lo global (empezar, tiempo, ajustes) va en el menú radial.
##
## Las órdenes son las mismas del plan (`plan_assault`, `plan_lift`, `plan_route`...): el tablero solo es
## otra cara de la misma simulación, así que todo sigue siendo determinista y repetible.

signal changed  ## se programó algo (la demo refresca el resto)
signal menu_requested(at: Vector2)  ## pulsación larga o botón ☰: la demo abre el menú radial

# Mundo que se dibuja (m): x crece hacia los alemanes, z hacia el sur.
const X_MIN := 300.0
const X_MAX := 2420.0
const Z_MIN := -2800.0
const Z_MAX := 780.0
const AREA := Rect2(20.0, 112.0, 1240.0, 596.0)
const PIECE := Vector2(60.0, 34.0)
const LONG_PRESS := 0.5
const TAP_MOVE := 14.0
const ART_X := 420.0  # la artillería de cada sector, tras las reservas

const PAPER := Color(0.80, 0.75, 0.62)
const INK_BRIT := Color(0.16, 0.28, 0.52)
const INK_GER := Color(0.60, 0.16, 0.13)
const ROAD := Color(0.93, 0.88, 0.72)
const HIGHLIGHT := Color(1.0, 0.86, 0.15)

var demo: Node  # la demo: da el mando (`comms`), la batalla y los avisos
var comms: Comms
var battle: Battle
var terrain: TerrainHeight

var selected_kind: StringName = &""  # &"unit", &"art", &"mine" o vacío
var selected_id: StringName = &""
var drawing := false  # true = el dedo traza la ruta del batallón elegido

var _k := 1.0
var _origin := Vector2.ZERO  # píxel del punto (X_MIN, Z_MIN)
var _relief: ImageTexture
var _panel: PanelContainer
var _hint := Label.new()
var _menu_btn: Button
var _press_pos := Vector2.ZERO
var _press_t := -1.0  # segundo en que empezó la pulsación (-1 = ninguna)
var _press_moved := false
var _stroke: Array[Vector2] = []  # trazo en píxeles
var _touch_index := -99
var _use_touch := false  # si llegan toques de verdad se ignora el ratón emulado
var _first_use := true


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	visible = false


func setup(d: Node) -> void:
	demo = d
	comms = d.comms
	battle = d.battle
	terrain = d.world.height
	_k = minf(AREA.size.x / (Z_MAX - Z_MIN), AREA.size.y / (X_MAX - X_MIN))
	var used := Vector2((Z_MAX - Z_MIN) * _k, (X_MAX - X_MIN) * _k)
	_origin = Vector2(AREA.position.x + (AREA.size.x - used.x) * 0.5, AREA.end.y - (AREA.size.y - used.y) * 0.5)
	_relief = _make_relief()
	_hint.add_theme_font_size_override("font_size", 17)
	_hint.add_theme_color_override("font_color", Color(0.85, 0.80, 0.62, 0.95))
	_hint.text = Strings.t("wb_hint")
	_hint.position = Vector2(500.0, 52.0)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_menu_btn = Button.new()
	_menu_btn.text = "☰"
	_menu_btn.custom_minimum_size = Vector2(56, 56)
	_menu_btn.add_theme_font_size_override("font_size", 26)
	_menu_btn.position = Vector2(AREA.position.x - 8.0, AREA.end.y - 56.0)
	_menu_btn.pressed.connect(func() -> void: menu_requested.emit(_menu_btn.global_position + Vector2(28, 28)))
	add_child(_menu_btn)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.93)
	sb.border_color = HIGHLIGHT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	add_child(_panel)


func open() -> void:
	visible = true
	deselect()
	queue_redraw()


func close() -> void:
	visible = false
	drawing = false
	_stroke.clear()
	_panel.visible = false


# ------------------------------------------------------------------ geometría

## Píxel de la pantalla de un punto del mundo (x hacia los alemanes, z hacia el sur).
func to_screen(p: Vector2) -> Vector2:
	return Vector2(_origin.x + (p.y - Z_MIN) * _k, _origin.y - (p.x - X_MIN) * _k)


## Punto del mundo bajo un píxel.
func to_world(s: Vector2) -> Vector2:
	return Vector2(X_MIN + (_origin.y - s.y) / _k, Z_MIN + (s.x - _origin.x) / _k)


func board_rect() -> Rect2:
	var a := to_screen(Vector2(X_MAX, Z_MIN))
	var b := to_screen(Vector2(X_MIN, Z_MAX))
	return Rect2(a, b - a)


## Sombreado del relieve (una vez): lomas de creta sobre el papel del mapa.
func _make_relief() -> ImageTexture:
	var w := 120
	var h := 52
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for iy in h:
		for ix in w:
			var x := lerpf(X_MAX, X_MIN, float(iy) / (h - 1))
			var z := lerpf(Z_MIN, Z_MAX, float(ix) / (w - 1))
			var hh := terrain.height_at(x, z)
			var dx := terrain.height_at(x + 40.0, z) - terrain.height_at(x - 40.0, z)
			var dz := terrain.height_at(x, z + 40.0) - terrain.height_at(x, z - 40.0)
			var shade := clampf(0.5 + (-dx * 0.55 - dz * 0.35) * 0.05, 0.0, 1.0)
			var low := clampf((hh - 45.0) / 50.0, 0.0, 1.0)
			var c := PAPER.lerp(Color(0.86, 0.83, 0.72), low * 0.8)
			c = c.darkened((0.5 - shade) * 0.28)
			img.set_pixel(ix, iy, c)
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ datos del plan

func _units(friendly: bool) -> Array:
	var out: Array = []
	for id in comms.units:
		if comms.is_friendly(id) == friendly and int(comms.units[id]["strength"]) > 0:
			out.append(id)
	return out


func piece_pos(id: StringName) -> Vector2:
	return to_screen(comms.position_of(id, comms.sim.now))


func art_world(sid: StringName) -> Vector2:
	var s: Dictionary = battle.sectors[sid]
	return Vector2(ART_X, (float(s["z0"]) + float(s["z1"])) * 0.5 - 170.0)


func art_pos(sid: StringName) -> Vector2:
	return to_screen(art_world(sid))


## Donde se dibuja la mina (un poco al lado del centro del sector, para no tapar al regimiento alemán).
func mine_world() -> Vector2:
	var sid: StringName = battle.mine_sector_id if battle.mine_sector_id != &"" else StringName(battle.sectors.keys()[0])
	var s: Dictionary = battle.sectors[sid]
	return Vector2(float(s["german_x"]) + 30.0, lerpf(float(s["z0"]), float(s["z1"]), 0.2))


func barrage_rect(sid: StringName) -> Rect2:
	var s: Dictionary = battle.sectors[sid]
	var a := to_screen(Vector2(float(s["german_x"]) + 50.0, float(s["z0"])))
	var b := to_screen(Vector2(float(s["german_x"]) - 70.0, float(s["z1"])))
	return Rect2(a, b - a)


func is_assault(id: StringName) -> bool:
	return bool(battle.plan["assault"].get(id, comms.units[id].get("assault", false)))


func role_of(id: StringName) -> StringName:
	return StringName(comms.units[id].get("kind", &"assault"))


## Lo que hay bajo un píxel: [tipo, id] o [&"", &""].
func hit_test(s: Vector2) -> Array:
	for id in _units(true):
		if Rect2(piece_pos(id) - PIECE * 0.5 - Vector2(6, 6), PIECE + Vector2(12, 12)).has_point(s):
			return [&"unit", id]
	for sid in battle.sectors:
		if Rect2(art_pos(sid) - PIECE * 0.5 - Vector2(6, 6), PIECE + Vector2(12, 12)).has_point(s):
			return [&"art", sid]
	if battle.plan.has("mine") and mine_world() != Vector2.ZERO:
		if s.distance_to(to_screen(mine_world())) < 26.0:
			return [&"mine", &"mine"]
	for sid in battle.sectors:
		if barrage_rect(sid).grow(6.0).has_point(s):
			return [&"art", sid]
	return [&"", &""]


# ------------------------------------------------------------------ dibujo

func _draw() -> void:
	if comms == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.09, 0.07))
	var br := board_rect()
	draw_rect(br.grow(5.0), Color(0.05, 0.045, 0.035))
	draw_texture_rect(_relief, br, false)
	_draw_grid(br)
	_draw_roads_villages()
	_draw_sectors()
	_draw_trenches()
	_draw_smoke_and_fire()
	_draw_routes()
	_draw_artillery()
	_draw_mine()
	_draw_pieces()
	_draw_stroke()
	_draw_title()


func _text(pos: Vector2, text: String, size_px: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, width: float = -1.0) -> void:
	var f := ThemeDB.fallback_font
	draw_string_outline(f, pos, text, align, width, size_px, 4, Color(PAPER.r, PAPER.g, PAPER.b, 0.85))
	draw_string(f, pos, text, align, width, size_px, col)


func _draw_grid(br: Rect2) -> void:
	var col := Color(0.35, 0.30, 0.20, 0.22)
	var z := ceilf(Z_MIN / 500.0) * 500.0
	while z <= Z_MAX:
		var a := to_screen(Vector2(X_MAX, z))
		draw_line(a, Vector2(a.x, br.end.y), col, 1.0)
		z += 500.0
	var x := ceilf(X_MIN / 500.0) * 500.0
	while x <= X_MAX:
		var a := to_screen(Vector2(x, Z_MIN))
		draw_line(a, Vector2(br.end.x, a.y), col, 1.0)
		x += 500.0


func _draw_roads_villages() -> void:
	for road: Array in SommeMap.ROADS:
		var pts := PackedVector2Array()
		for p: Vector2 in road:
			pts.append(to_screen(p))
		draw_polyline(pts, Color(0.45, 0.38, 0.24, 0.8), 5.0)
		draw_polyline(pts, ROAD, 3.0)
	var names := {Vector2(610, 120): "Auchonvillers", Vector2(760, -2050): "Colincamps", Vector2(210, 720): "Mailly-Maillet",
		Vector2(1480, 380): "Beaumont-Hamel", Vector2(2340, -2330): "Serre", Vector2(1700, 800): "Beaucourt"}
	for v: Dictionary in SommeMap.VILLAGES:
		var c: Vector2 = v["center"]
		var sp := to_screen(c)
		if not board_rect().grow(8.0).has_point(sp):
			continue
		for k in 6:
			var o := Vector2((k % 3) * 9.0 - 9.0, (k / 3) * 8.0 - 4.0)
			draw_rect(Rect2(sp + o - Vector2(3.5, 3.0), Vector2(7.0, 6.0)), Color(0.30, 0.24, 0.17))
		if c == Vector2(2340, -2330):
			_text(sp + Vector2(0, 24), "Serre", 14, Color(0.22, 0.17, 0.10))
		else:
			_text(sp + Vector2(34, 6), String(names.get(c, "")), 14, Color(0.22, 0.17, 0.10), HORIZONTAL_ALIGNMENT_LEFT)
	var hq := to_screen(comms.hq_pos)
	draw_colored_polygon(PackedVector2Array([hq + Vector2(0, -11), hq + Vector2(11, 0), hq + Vector2(0, 11), hq + Vector2(-11, 0)]), INK_BRIT)
	draw_circle(hq, 4.0, PAPER)
	_text(hq + Vector2(0, 28), Strings.t("wb_hq"), 15, INK_BRIT)


func _draw_sectors() -> void:
	var top := board_rect().position.y
	var first := true
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		var a := to_screen(Vector2(X_MAX, float(s["z0"])))
		var b := to_screen(Vector2(X_MIN, float(s["z0"])))
		_dash(a, b, Color(0.25, 0.2, 0.12, 0.55), 1.5)
		if first:
			first = false
		var cx := (to_screen(Vector2(0, float(s["z0"]))).x + to_screen(Vector2(0, float(s["z1"]))).x) * 0.5
		var nm := Strings.t("sector_" + String(sid))
		nm = "S" + nm.get_slice(" ", 1) + " " + nm.get_slice(" · ", 1)
		_text(Vector2(cx, top + 20.0), nm, 15, Color(0.18, 0.14, 0.08))
	var last: Dictionary = battle.sectors[battle.sectors.keys()[battle.sectors.size() - 1]]
	_dash(to_screen(Vector2(X_MAX, float(last["z1"]))), to_screen(Vector2(X_MIN, float(last["z1"]))), Color(0.25, 0.2, 0.12, 0.55), 1.5)


func _dash(a: Vector2, b: Vector2, col: Color, w: float, dash: float = 9.0) -> void:
	var d := b - a
	var n := int(d.length() / dash)
	for i in range(0, n, 2):
		draw_line(a + d * (float(i) / n), a + d * (float(i + 1) / n), col, w)


func _draw_trenches() -> void:
	var secs := battle.sectors.values()
	var brit := PackedVector2Array()
	var ger := PackedVector2Array()
	for s: Dictionary in secs:
		brit.append(to_screen(Vector2(float(s["brit_x"]), float(s["z0"]))))
		brit.append(to_screen(Vector2(float(s["brit_x"]), float(s["z1"]))))
		ger.append(to_screen(Vector2(float(s["german_x"]), float(s["z0"]))))
		ger.append(to_screen(Vector2(float(s["german_x"]), float(s["z1"]))))
		# segunda línea
		draw_line(to_screen(Vector2(float(s["brit_x"]) - 190.0, float(s["z0"]) + 40.0)), to_screen(Vector2(float(s["brit_x"]) - 190.0, float(s["z1"]) - 40.0)), Color(INK_BRIT, 0.45), 2.0)
		draw_line(to_screen(Vector2(float(s["german_x"]) + 190.0, float(s["z0"]) + 40.0)), to_screen(Vector2(float(s["german_x"]) + 190.0, float(s["z1"]) - 40.0)), Color(INK_GER, 0.45), 2.0)
		# alambrada y sus huecos
		var wx := float(s["german_x"]) - 80.0
		var z: float = s["z0"]
		while z < float(s["z1"]):
			var in_gap := false
			for g in s.get("gaps", []):
				if absf(float(g) - z) < Battle.GAP_HALF + 10.0:
					in_gap = true
			if not in_gap:
				var p := to_screen(Vector2(wx, z))
				draw_line(p + Vector2(-3, -3), p + Vector2(3, 3), Color(0.22, 0.2, 0.18), 1.5)
				draw_line(p + Vector2(-3, 3), p + Vector2(3, -3), Color(0.22, 0.2, 0.18), 1.5)
			z += 22.0
		for g in s.get("gaps", []):
			var gp := to_screen(Vector2(wx, float(g)))
			draw_line(gp + Vector2(0, 7), gp + Vector2(0, -7), Color(0.95, 0.93, 0.8), 3.0)
	draw_polyline(brit, INK_BRIT, 4.0)
	draw_polyline(ger, INK_GER, 4.0)
	var mid: Dictionary = secs[2]
	_text(to_screen(Vector2((float(mid["brit_x"]) + float(mid["german_x"])) * 0.5, float(mid["z0"]) + 330.0)), "TIERRA DE NADIE" if Strings.lang == "es" else "NO MAN'S LAND", 14, Color(0.3, 0.25, 0.15, 0.9))


func _draw_smoke_and_fire() -> void:
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		var r := Rect2(to_screen(Vector2(float(s["german_x"]) - 120.0, float(s["z0"]))), Vector2.ZERO)
		var a := to_screen(Vector2(float(s["german_x"]) - 100.0, float(s["z0"])))
		var b := to_screen(Vector2(float(s["brit_x"]) + 60.0, float(s["z1"])))
		r = Rect2(a, b - a).abs()
		if bool(battle.plan["smoke"].get(sid, false)):
			draw_rect(r, Color(0.96, 0.96, 0.94, 0.45))
			for i in 4:
				draw_circle(r.position + Vector2(r.size.x * (0.15 + i * 0.23), r.size.y * (0.3 + 0.4 * float(i % 2))), 17.0, Color(1, 1, 1, 0.5))
			_text(r.get_center(), "☁", 22, Color(0.4, 0.4, 0.45))
		var br := barrage_rect(sid)
		var sel: bool = selected_kind == &"art" and selected_id == sid
		draw_rect(br, Color(0.85, 0.2, 0.1, 0.30 if not sel else 0.5))
		var y := br.position.y
		while y < br.end.y:
			draw_line(Vector2(br.position.x, y), Vector2(br.end.x, y), Color(0.7, 0.1, 0.05, 0.55), 1.0)
			y += 6.0
		if sel:
			draw_rect(br, HIGHLIGHT, false, 3.0)
		if bool(battle.plan["wire_fire"].get(sid, false)):
			var wr := Rect2(to_screen(Vector2(float(s["german_x"]) - 55.0, float(s["z1"]))), Vector2.ZERO)
			var wa := to_screen(Vector2(float(s["german_x"]) - 55.0, float(s["z1"])))
			var wb := to_screen(Vector2(float(s["german_x"]) - 105.0, float(s["z0"])))
			wr = Rect2(wa, wb - wa).abs()
			draw_rect(wr, Color(0.95, 0.55, 0.1, 0.55))
		var lift: int = int(s["lift_at"])
		_text(Vector2(br.position.x + 22.0, br.position.y + 15.0), Strings.clock(lift), 13, INK_GER)


func _draw_routes() -> void:
	for id in battle.plan["routes"]:
		if not comms.units.has(id):
			continue
		var sel: bool = selected_kind == &"unit" and selected_id == id
		var pts := PackedVector2Array([piece_pos(id)])
		for p: Vector2 in battle.plan["routes"][id]:
			pts.append(to_screen(p))
		draw_polyline(pts, Color(0.1, 0.07, 0.02, 0.9), 7.0 if sel else 5.0)
		draw_polyline(pts, HIGHLIGHT if sel else Color(0.95, 0.62, 0.1), 4.0 if sel else 2.5)
		for i in range(1, pts.size()):
			draw_circle(pts[i], 4.0, Color(0.1, 0.07, 0.02))
		var n := pts.size()
		if n >= 2:
			var dir := (pts[n - 1] - pts[n - 2]).normalized()
			var tip := pts[n - 1] + dir * 6.0
			var perp := dir.orthogonal()
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 15.0 + perp * 8.0, tip - dir * 15.0 - perp * 8.0]), HIGHLIGHT if sel else Color(0.95, 0.62, 0.1))


func _draw_artillery() -> void:
	for sid in battle.sectors:
		var p := art_pos(sid)
		var sel: bool = selected_kind == &"art" and selected_id == sid
		var br := barrage_rect(sid)
		# línea de fuego desde la pieza hasta la trinchera alemana del sector
		_dash(p + Vector2(0, -16), Vector2(br.get_center().x, br.end.y), Color(INK_GER, 0.35 if not sel else 0.9), 2.0 if sel else 1.2, 12.0)
		var r := Rect2(p - PIECE * 0.5, PIECE)
		draw_rect(r, Color(0.93, 0.86, 0.70))
		draw_rect(r, HIGHLIGHT if sel else INK_BRIT, false, 3.0 if sel else 2.0)
		draw_circle(p + Vector2(0, 4), 7.0, INK_BRIT)
		draw_line(p + Vector2(0, 4), p + Vector2(0, -12), INK_BRIT, 3.0)
		_text(p + Vector2(0, 30), Strings.t("wb_menu_orders").substr(0, 0) + "Art. S" + String(sid).substr(1), 14, INK_BRIT)


func _draw_mine() -> void:
	if battle.mine_done:
		return
	var p := to_screen(mine_world())
	var sel: bool = selected_kind == &"mine"
	var d := 15.0
	var poly := PackedVector2Array([p + Vector2(0, -d), p + Vector2(d, 0), p + Vector2(0, d), p + Vector2(-d, 0)])
	draw_colored_polygon(poly, Color(0.12, 0.1, 0.08))
	draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), HIGHLIGHT if sel else Color(0.95, 0.4, 0.1), 3.0)
	var t := int(battle.plan["mine"])
	_text(p + Vector2(0, 32), Strings.clock(t) if t > 0 else "—", 15, Color(0.4, 0.1, 0.05))
	_text(p, "✹", 20, Color(0.95, 0.5, 0.1))


func _draw_pieces() -> void:
	for id in _units(false):  # alemanes (estimados): solo informan
		var p := to_screen(comms.position_of(id, comms.sim.now))
		var r := Rect2(p - PIECE * 0.5, PIECE)
		draw_rect(r, Color(0.86, 0.72, 0.68, 0.85))
		draw_rect(r, INK_GER, false, 2.0)
		draw_line(r.position, r.end, INK_GER, 1.5)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), INK_GER, 1.5)
		_text(p + Vector2(0, -24), Strings.t("wb_german") % String(comms.units[id]["name"]), 12, INK_GER)
	for id in _units(true):
		var p := piece_pos(id)
		var sel: bool = selected_kind == &"unit" and selected_id == id
		var assault := is_assault(id)
		var r := Rect2(p - PIECE * 0.5, PIECE)
		draw_rect(r.grow(3.0), Color(0.05, 0.04, 0.03, 0.55))
		draw_rect(r, Color(0.66, 0.78, 0.92) if assault else Color(0.78, 0.84, 0.90))
		draw_rect(r, HIGHLIGHT if sel else INK_BRIT, false, 4.0 if sel else (3.0 if assault else 1.5))
		draw_line(r.position + Vector2(2, 2), r.end - Vector2(2, 2), INK_BRIT, 1.6)
		draw_line(Vector2(r.end.x - 2, r.position.y + 2), Vector2(r.position.x + 2, r.end.y - 2), INK_BRIT, 1.6)
		_text(p + Vector2(0, -22), "II", 13, INK_BRIT)
		if assault:
			var tip := Vector2(p.x, r.position.y - 4.0)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -10), tip + Vector2(9, 5), tip + Vector2(-9, 5)]), Color(0.1, 0.07, 0.02))
		if bool(battle.plan["rushes"].get(id, false)):
			_text(p + Vector2(22, 4), "»", 20, Color(0.1, 0.07, 0.02))
		if bool(battle.plan["lie_out"].get(id, false)):
			_text(p + Vector2(-22, 6), "▂", 16, Color(0.1, 0.07, 0.02))
		_text(p + Vector2(0, 31), String(comms.units[id]["name"]), 14, Color(0.08, 0.1, 0.2))


func _draw_stroke() -> void:
	if _stroke.size() >= 2:
		draw_polyline(PackedVector2Array(_stroke), Color(0.1, 0.07, 0.02), 7.0)
		draw_polyline(PackedVector2Array(_stroke), HIGHLIGHT, 4.0)


func _draw_title() -> void:
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(500.0, 36.0), Strings.t("wb_title"), HORIZONTAL_ALIGNMENT_LEFT, 700.0, 26, Color(0.95, 0.9, 0.75))
	if drawing and selected_kind == &"unit":
		draw_string(f, Vector2(500.0, 66.0), Strings.t("wb_route_hint"), HORIZONTAL_ALIGNMENT_LEFT, 740.0, 17, Color(1.0, 0.9, 0.4))


# ------------------------------------------------------------------ selección y panel

func deselect() -> void:
	selected_kind = &""
	selected_id = &""
	drawing = false
	_panel.visible = false
	queue_redraw()


func select(kind: StringName, id: StringName) -> void:
	selected_kind = kind
	selected_id = id
	drawing = false
	_first_use = false
	_hint.visible = false
	_rebuild_panel()
	queue_redraw()


func _plan_cmd(cmd: StringName, args: Dictionary) -> void:
	comms.command(cmd, args)
	changed.emit()
	_rebuild_panel()
	queue_redraw()


func _on_style(b: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.55, 0.42, 0.08)
	sb.border_color = HIGHLIGHT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	for n in ["pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(n, sb)


func _pill(text: String, on: bool, cb: Callable, w: float = 330.0) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.custom_minimum_size = Vector2(w, 44)
	b.add_theme_font_size_override("font_size", 18)
	b.toggled.connect(func(v: bool) -> void: cb.call(v))
	_on_style(b)
	return b


func _label(text: String, size_px: int = 18, col: Color = Color(0.95, 0.92, 0.82)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(330, 0)
	return l


func _rebuild_panel() -> void:
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()
	if selected_kind == &"":
		_panel.visible = false
		return
	if drawing and selected_kind == &"unit":
		_build_draw_bar()
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	var anchor := Vector2.ZERO
	match selected_kind:
		&"unit": anchor = _fill_unit(box, selected_id)
		&"art": anchor = _fill_art(box, selected_id)
		&"mine": anchor = _fill_mine(box)
	_panel.visible = true
	_panel.reset_size()
	_place_panel.call_deferred(anchor)


## Mientras se traza una ruta el panel se encoge a dos botones arriba a la derecha: el mapa queda libre.
func _build_draw_bar() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var done := Button.new()
	done.text = "✓ " + Strings.t("wb_route_done")
	done.custom_minimum_size = Vector2(130, 44)
	done.add_theme_font_size_override("font_size", 19)
	done.pressed.connect(func() -> void:
		set_drawing(false)
		_rebuild_panel())
	row.add_child(done)
	var clear := Button.new()
	clear.text = Strings.t("wb_route_clear")
	clear.custom_minimum_size = Vector2(150, 44)
	clear.add_theme_font_size_override("font_size", 19)
	clear.disabled = not battle.plan["routes"].has(selected_id)
	clear.pressed.connect(func() -> void: _plan_cmd(&"plan_route", {"unit": selected_id, "points": []}))
	row.add_child(clear)
	_panel.add_child(row)
	_panel.visible = true
	_panel.reset_size()
	_panel.position = Vector2(size.x - 330.0, 8.0)


func _place_panel(anchor: Vector2) -> void:
	var sz := _panel.get_combined_minimum_size()
	var x := anchor.x + 54.0
	if x + sz.x > size.x - 8.0:
		x = anchor.x - 54.0 - sz.x
	var y := clampf(anchor.y - sz.y * 0.5, 8.0, size.y - sz.y - 8.0)
	_panel.position = Vector2(clampf(x, 8.0, size.x - sz.x - 8.0), y)


func _fill_unit(box: VBoxContainer, id: StringName) -> Vector2:
	var u: Dictionary = comms.units[id]
	box.add_child(_label("%s · %s" % [u["name"], Strings.t("wb_role_" + String(role_of(id)))], 21, HIGHLIGHT))
	box.add_child(_label(Strings.t("wb_strength") % int(u["strength"]), 15, Color(0.75, 0.72, 0.62)))
	var locked := battle.started
	var a := _pill(Strings.t("wb_assault"), is_assault(id), func(v: bool) -> void: _plan_cmd(&"plan_assault", {"unit": id, "on": v}))
	var r := _pill(Strings.t("wb_rushes"), bool(battle.plan["rushes"].get(id, false)), func(v: bool) -> void: _plan_cmd(&"plan_rushes", {"unit": id, "on": v}))
	var l := _pill(Strings.t("wb_lie_out"), bool(battle.plan["lie_out"].get(id, false)), func(v: bool) -> void: _plan_cmd(&"plan_lie_out", {"unit": id, "on": v}))
	for b: Button in [a, r, l]:
		b.disabled = locked
		box.add_child(b)
	var row := HBoxContainer.new()
	var d := _pill(Strings.t("wb_route"), false, func(v: bool) -> void:
		set_drawing(v), 190.0)
	d.disabled = locked
	row.add_child(d)
	var has: bool = battle.plan["routes"].has(id)
	var c := Button.new()
	c.text = Strings.t("wb_route_clear")
	c.custom_minimum_size = Vector2(136, 44)
	c.add_theme_font_size_override("font_size", 18)
	c.disabled = locked or not has
	c.pressed.connect(func() -> void: _plan_cmd(&"plan_route", {"unit": id, "points": []}))
	row.add_child(c)
	box.add_child(row)
	return piece_pos(id)


func _fill_art(box: VBoxContainer, sid: StringName) -> Vector2:
	var s: Dictionary = battle.sectors[sid]
	box.add_child(_label(Strings.t("wb_art_title") % Strings.t("sector_" + String(sid)), 21, HIGHLIGHT))
	box.add_child(_label(Strings.t("wb_lift"), 17))
	var row := HFlowContainer.new()
	row.custom_minimum_size = Vector2(330, 0)
	var g := ButtonGroup.new()
	for t in Battle.LIFT_CHOICES:
		var tt: int = t
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = g
		b.text = Strings.clock(tt) if tt % 60 != 0 else Strings.clock(tt)
		b.button_pressed = int(s["lift_at"]) == tt
		b.custom_minimum_size = Vector2(98, 42)
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = battle.started
		_on_style(b)
		b.pressed.connect(func() -> void: _plan_cmd(&"plan_lift", {"sector": sid, "t": tt}))
		row.add_child(b)
	box.add_child(row)
	var sm := _pill(Strings.t("wb_smoke"), bool(battle.plan["smoke"].get(sid, false)), func(v: bool) -> void: _plan_cmd(&"plan_smoke", {"sector": sid, "on": v}))
	sm.disabled = battle.started
	box.add_child(sm)
	var wf := _pill(Strings.t("wb_wire"), bool(battle.plan["wire_fire"].get(sid, false)), func(v: bool) -> void: _plan_cmd(&"plan_wire_fire", {"sector": sid, "on": v}))
	wf.disabled = battle.started
	box.add_child(wf)
	box.add_child(_label(Strings.t("wb_missions") % [int(s["shells"]), "%d %%" % int(round(float(s["wire"]) * 100.0))], 15, Color(0.75, 0.72, 0.62)))
	return art_pos(sid)


func _fill_mine(box: VBoxContainer) -> Vector2:
	box.add_child(_label(Strings.t("wb_mine_title"), 21, HIGHLIGHT))
	var g := ButtonGroup.new()
	var row := HFlowContainer.new()
	row.custom_minimum_size = Vector2(330, 0)
	for t in Battle.MINE_CHOICES:
		var tt: int = t
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = g
		b.text = Strings.clock(tt) if tt > 0 else Strings.t("mine_no")
		b.button_pressed = int(battle.plan["mine"]) == tt
		b.custom_minimum_size = Vector2(98, 42)
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = battle.started or battle.mine_done
		_on_style(b)
		b.pressed.connect(func() -> void: _plan_cmd(&"plan_mine", {"t": tt}))
		row.add_child(b)
	box.add_child(row)
	return to_screen(mine_world())


func set_drawing(on: bool) -> void:
	drawing = on and selected_kind == &"unit"
	_stroke.clear()
	if drawing:
		_rebuild_panel.call_deferred()
	queue_redraw()


# ------------------------------------------------------------------ entrada (dedo y ratón)

func _gui_input(event: InputEvent) -> void:
	if drawing and selected_kind == &"unit":
		_draw_input(event)
		return
	var press := false
	var release := false
	var move := false
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch:
		_use_touch = true
		var t := event as InputEventScreenTouch
		pos = t.position
		press = t.pressed
		release = not t.pressed
		accept_event()
	elif event is InputEventScreenDrag:
		pos = (event as InputEventScreenDrag).position
		move = true
		accept_event()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _use_touch and (event as InputEventMouseButton).device == InputEvent.DEVICE_ID_EMULATION:
			accept_event()
			return
		var mb := event as InputEventMouseButton
		pos = mb.position
		press = mb.pressed
		release = not mb.pressed
		accept_event()
	elif event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if _use_touch and (event as InputEventMouseMotion).device == InputEvent.DEVICE_ID_EMULATION:
			accept_event()
			return
		pos = (event as InputEventMouseMotion).position
		move = true
		accept_event()
	else:
		return
	if press:
		_press_pos = pos
		_press_t = Time.get_ticks_msec() / 1000.0
		_press_moved = false
	elif move:
		if pos.distance_to(_press_pos) > TAP_MOVE:
			_press_moved = true
	elif release and _press_t >= 0.0:
		var held := Time.get_ticks_msec() / 1000.0 - _press_t
		_press_t = -1.0
		if not _press_moved:
			if held >= LONG_PRESS:
				menu_requested.emit(pos)
			else:
				tap(pos)


## Un toque sobre el tablero: elige la pieza que haya debajo, o suelta la selección.
func tap(pos: Vector2) -> void:
	var h := hit_test(pos)
	if h[0] == &"":
		deselect()
	else:
		select(h[0], h[1])


func _process(_delta: float) -> void:
	if visible and _press_t >= 0.0 and not _press_moved and not drawing:
		if Time.get_ticks_msec() / 1000.0 - _press_t >= LONG_PRESS:
			var at := _press_pos
			_press_t = -1.0
			_press_moved = true  # ya se atendió: al soltar no cuenta como toque
			menu_requested.emit(at)


func _draw_input(event: InputEvent) -> void:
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
	elif event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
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
		_stroke.append(pos)
	elif move and not _stroke.is_empty():
		if pos.distance_to(_stroke.back()) >= 6.0:
			_stroke.append(pos)
			queue_redraw()
	elif release and not _stroke.is_empty():
		_finish_stroke()


## Pasa el trazo a metros, lo reduce a pocos puntos y lo manda como `plan_route`.
func _finish_stroke() -> void:
	var world: Array[Vector2] = []
	for s in _stroke:
		world.append(to_world(s))
	_stroke.clear()
	var pts: Array[Vector2] = []
	if world.size() >= 2:
		pts = RouteEditor.simplify(world, RouteEditor.MAX_POINTS)
	elif world.size() == 1:
		pts = [world[0]]
	if not pts.is_empty():
		comms.command(&"plan_route", {"unit": selected_id, "points": pts})
		changed.emit()
	_rebuild_panel()
	queue_redraw()
