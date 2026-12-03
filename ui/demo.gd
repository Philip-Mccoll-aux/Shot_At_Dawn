extends Node
## Demo de la Iteración 2 (refinada): mundo 3D con tres niveles de zoom, interfaz que no ocupa la
## pantalla (HUD mínimo + cajones laterales), menú radial con pulsación larga y selección tocando.
## Lo que se dibuja de cada batallón es la VERDAD solo si está a la vista del puesto de observación;
## si no, un estandarte en su última posición conocida y su antigüedad.

const SPEEDS := [0, 1, 10, 60, 600]  # el último es «Saltar»: corre hasta la próxima novedad

var comms: Comms
var battle: Battle
var world := WorldView.new()
var hud := PerfHud.new()
var joystick := VirtualJoystick.new()
var tray := ReportTray.new()
var props := PropsView.new()
var bodies := BodiesView.new()
var scorch := ScorchView.new()
var dying := DyingView.new()
var crows := CrowsView.new()
var fx := FxView.new()
var fire := BattleFire.new()
var audio := BattleAudio.new()
var messengers := MessengersView.new()
var music := MusicPlayer.new()
var end_screen := EndScreen.new()
var radial := RadialMenu.new()
var board := WarBoard.new()
var drawer := SideDrawer.new()

var _clock: float = 0.0
var _speed: int = 1
var _selected: StringName = &"bn5"
var _channel: StringName = &"wire"
var _view: Dictionary = {}  # unit_id -> {form, marker, flag_mat, label}
var _front_labels: Dictionary = {}  # front id -> Label3D
var _wire_mesh := MeshInstance3D.new()
var _wire_mat := StandardMaterial3D.new()
var _break_markers: Dictionary = {}
var _select_ring := MeshInstance3D.new()
var _wire_timer: float = 0.0

var _root := Control.new()
var route_editor := RouteEditor.new()
var _route_mesh := MeshInstance3D.new()
var _route_bucket: int = -1
var _front_lines := MeshInstance3D.new()
var _clock_label := Label.new()
var _card_label := Label.new()
var _unit_chip: Button
var _chan_chip: Button
var _level_label := Label.new()
var _debug_cut: Button
var _tr: Array = []  # [Control, clave] para retraducir al cambiar de idioma
var _unit_buttons: Dictionary = {}
var _channel_buttons: Dictionary = {}
var _tier_buttons: Array[Button] = []
var _shot_path: String = ""
var _frames: int = 0
var _ready_done := false
var _press_point: Variant = null  # punto del mapa de la última pulsación larga («avanzar aquí»)
var _toast := Label.new()
var _toast_left: float = 0.0
var _briefing: Control
var _plan_box := VBoxContainer.new()
var _plan_widgets: Array[Control] = []
var _plan_info := Label.new()
var _plan_locked := Label.new()
var _end_shown := false
var _was_started := false
var _speed_buttons: Array[Button] = []
var _bar_buttons: Dictionary = {}
var _bar_scroll: ScrollContainer
var _bar_panel: Control
var _row_panel: Control
var _zoom_box: Control
var _board_btn: Button
var _menu_btn: Button
var _warmed := false
var minimal_hud := true  # --fullhud=1 las deja todas a la vista (pruebas y capturas)
var _mine_shown := false
var _shake: float = 0.0  # temblor de cámara (segundos que quedan)  # id -> botón de la barra de batallones (arriba)
var _inbox_seen: int = 0  # informes ya avisados
var _end_phase: String = ""  # solo para capturas: fase de la pantalla final que se muestra
var slow_on_news := true  # bajar de 60x a 10x cuando llega una noticia grave
## Informes que se avisan en pantalla; los de SLOW_KINDS además frenan el tiempo.
const NEWS_KINDS := [&"lying_out", &"pinned", &"routed", &"captured", &"assault_failed", &"friendly_fire",
	&"counter_repulsed", &"crawled_back", &"casualties", &"line_check", &"rallied"]
const SLOW_KINDS := [&"pinned", &"routed", &"captured", &"assault_failed", &"friendly_fire", &"counter_repulsed"]
var _stats := false
var _no_props := false  # solo para medir
var _no_fx := false  # solo para medir
## Soldados por segundo (tiempo real) con que caen los de una unidad que sufre bajas.
var death_rate: float = 30.0
var _shown_alive: Dictionary = {}  # id -> soldados dibujados (fraccionario: caen de a poco)
var _ragged: Dictionary = {}  # id -> 0..1, cuánto se desordenó la ola al avanzar
var _smoke_t: float = 0.0
var _last_hit: Dictionary = {}  # id -> reloj de la última baja vista
var _crouch_cur: Dictionary = {}  # id -> agachado suavizado
var _move_dir: Dictionary = {}  # id -> última dirección de avance
## Alcance de dibujo de los objetos del campo según la calidad (Baja, Media, Alta).
const PROP_RANGE_SCALE := [0.55, 0.8, 1.0]
const WAVE_COLUMNS := 50  # hombres por ola (cada soldado dibujado son 4)
const WAVE_SPACING := 3.2  # metros entre soldados de una ola
const WAVE_GAP := 25.0  # metros entre olas
var _body_rng := RandomNumberGenerator.new()  # cosmético: no es el azar de la simulación
var _perf_seconds: float = 0.0
var _perf_start_ms: int = 0
var _perf_samples: Array[float] = []


func _ready() -> void:
	battle = DemoScenario.build_somme(1916)
	comms = battle.comms
	world.tier = WorldView.auto_tier()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tier="):
			world.tier = int(arg.substr(7))
	world.terrain.front_fn = func(z: float) -> float: return SommeMap.front_x(z)
	add_child(world)
	world.build(1916)
	_build_world_objects()
	_build_front_lines()
	var layout := MapLayout.build(1916, comms, world.rect, SommeMap.layout())
	battle.craters = layout["crater"]
	props.build(layout, world.height, world.height_tex, world.rect)
	props.set_range_scale(PROP_RANGE_SCALE[clampi(world.tier, 0, 2)])
	add_child(props)
	bodies.setup(world.height, world.height_tex, world.rect)
	bodies.visible_filter = func(p: Vector2) -> bool: return comms.point_visible(p)
	add_child(bodies)
	scorch.setup(world.height_tex, world.rect)
	add_child(scorch)
	fire.scorch = scorch
	dying.setup(world.height)
	dying.on_settled = func(side: StringName, p: Vector2, yaw: float) -> void: bodies.add_body(side, p, yaw)
	add_child(dying)
	crows.battle = battle
	crows.height = world.height
	crows.camera = world.camera
	add_child(crows)
	messengers.comms = comms
	messengers.bodies = bodies
	messengers.visible_filter = func(p: Vector2) -> bool: return comms.point_visible(p)
	messengers.setup(world.height_tex, world.rect, AssetRegistry.get_mesh("british_infantry", 1))
	add_child(messengers)
	_body_rng.seed = 1916
	_build_fx(layout)
	hud.corner = PerfHud.HudCorner.BOTTOM_CENTER
	add_child(hud)
	hud.visible = false
	hud.tier_requested.connect(func(t: int) -> void: world.set_quality(t))
	_build_ui()
	world.camera.tapped.connect(handle_tap)
	world.camera.long_pressed.connect(_on_long_press)
	world.camera.level_changed.connect(func(_l: int) -> void: _refresh_level())
	go_front("s5", 0.0)
	_speed = 0  # la partida empieza en pausa, con la orden de operaciones
	_refresh_all()
	_parse_test_args()
	_ready_done = true
	await world.warm_up()  # compila los shaders de cada nivel de detalle antes de que se vean
	_warmed = true
	_apply_hud()


# ------------------------------------------------------------------ acciones (también las usan las pruebas)

func select_unit(id: StringName) -> void:
	if not comms.units.has(id):
		return
	_selected = id
	for k in _unit_buttons:
		(_unit_buttons[k] as Button).set_pressed_no_signal(k == id)
	radial.title = comms.units[id]["name"]
	_refresh_card()
	_refresh_unit_bar()


func set_channel(ch: StringName) -> void:
	_channel = ch
	for k in _channel_buttons:
		(_channel_buttons[k] as Button).set_pressed_no_signal(k == ch)
	_refresh_card()


## Ejecuta un elemento del menú sobre la unidad seleccionada. Las órdenes de artillería se refieren al
## sector del punto pulsado (o, si no lo hay, al de la unidad seleccionada).
func perform_item(item: Dictionary) -> bool:
	if item.has("ui"):
		return _ui_action(item)
	var ctx := {"point": _press_point}
	var sector := _sector_at(_press_point) if _press_point != null else StringName(comms.units[_selected].get("sector", &""))
	if sector != &"":
		ctx["sector"] = sector
	var cmd: String = item.get("action", {}).get("command", "")
	var u: Dictionary = comms.units[_selected]
	var uname: String = u["name"]
	var sector_name := Strings.t("sector_" + String(sector)) if sector != &"" else ""
	match cmd:  # recursos limitados: se avisa en vez de mandar una orden que no puede cumplirse
		"fire_mission":
			if sector != &"" and int(battle.sectors[sector]["shells"]) <= 0:
				show_toast(Strings.t("no_shells") % sector_name, 3.0)
				return false
		"reinforce":
			if battle.reserve_left <= 0:
				show_toast(Strings.t("no_reserve"), 3.0)
				return false
		"pigeon":
			if int(u.get("pigeons", 0)) <= 0:
				show_toast(Strings.t("no_pigeons") % uname, 3.0)
				return false
		"flare":
			if int(u.get("flares", 0)) <= 0:
				show_toast(Strings.t("no_flares") % uname, 3.0)
				return false
	var ok := OrderMenu.perform(item, _selected, _channel, comms, ctx)
	if ok:
		match cmd:
			"lift_barrage": show_toast(Strings.t("sent_lift") % sector_name, 3.0)
			"fire_mission": show_toast(Strings.t("sent_mission") % [sector_name, int(battle.sectors[sector]["shells"])], 3.5)
			"reinforce": show_toast(Strings.t("sent_reserve") % [uname, battle.reserve_left], 3.0)
			"pigeon": show_toast(Strings.t("sent_pigeon") % [uname, int(u["pigeons"])], 3.0)
			"flare":
				show_toast(Strings.t("sent_flare") % [uname, int(u["flares"])], 3.0)
				var fp := comms.position_of(_selected, comms.sim.now)
				for o: Dictionary in comms.observers:
					if fp.distance_to(o["pos"]) <= Battle.FLARE_SEEN:
						fx.flare(_ground(fp))
						break
		_refresh_card()
	return ok


func go_front(id: String, duration: float = 0.9) -> void:
	var f := Fronts.get_front(id)
	if f.is_empty():
		return
	world.camera.fly_to(Fronts.center_of(f), f["distance"], f["pitch"], duration)


func go_overview(duration: float = 1.1) -> void:
	var o := Fronts.overview()
	var c: Array = o["center"]
	world.camera.fly_to(Vector2(c[0], c[1]), o["distance"], o["pitch"], duration)


## Un toque en el mapa: en el nivel de mapa salta al frente; si no, selecciona la unidad cercana.
func handle_tap(screen: Vector2) -> void:
	var hit: Variant = _ground_hit(screen)
	if hit == null:
		return
	var p: Vector2 = hit
	if drawer.is_open():
		drawer.close()
		return
	if world.camera.level == 0:
		var f := Fronts.nearest(p)
		if not f.is_empty() and Fronts.center_of(f).distance_to(p) < 650.0:
			go_front(f["id"])
			return
	var near := _unit_near(p)
	if near != &"":
		select_unit(near)


## Sector al que pertenece un punto (por su posición respecto de las líneas), o vacío.
func _sector_at(p: Vector2) -> StringName:
	var best: StringName = &""
	var best_d := INF
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		var cz := (float(s["z0"]) + float(s["z1"])) * 0.5
		var cx := (float(s["brit_x"]) + float(s["german_x"])) * 0.5
		var d := Vector2(cx, cz).distance_to(p)
		if d < best_d:
			best_d = d
			best = sid
	return best


func _unit_near(p: Vector2) -> StringName:
	var best: StringName = &""
	var best_d := clampf(world.camera.distance * 0.06, 40.0, 250.0)
	for id in comms.units:
		if not comms.is_friendly(id):
			continue  # al enemigo no se le dan órdenes
		var d := _display_pos(id).distance_to(p)
		if d < best_d:
			best_d = d
			best = id
	return best


## Pulsación larga: se selecciona la unidad bajo el dedo (si hay una) y se abre el menú radial.
func _on_long_press(pos: Vector2, finger: int) -> void:
	if end_screen.visible or (_briefing != null and _briefing.visible):
		return
	var hit: Variant = _ground_hit(pos)
	_press_point = hit
	if hit != null:
		var near := _unit_near(hit)
		if near != &"":
			select_unit(near)
			_press_point = null  # pulsar sobre la unidad es elegirla, no un destino
	radial.tree = _main_tree(_press_point != null)
	radial.title = _radial_title()
	drawer.close()
	radial.open_finger(pos, finger)


func open_orders_menu() -> void:
	_press_point = null
	radial.tree = _main_tree(false)
	radial.title = _radial_title()
	drawer.close()
	radial.open_tap(get_viewport().get_visible_rect().size * 0.5)


## Qué se ve en el centro del menú radial: el sector al que apunta el dedo, o la unidad elegida.
func _radial_title() -> String:
	if _press_point != null:
		return Strings.t("sector_" + String(_sector_at(_press_point)))
	return String(comms.units[_selected]["name"])


## Árbol del menú radial en batalla: las órdenes (data/menu.json), las unidades y lo demás de la interfaz.
func _main_tree(has_point: bool) -> Array:
	var tree: Array = []
	for e: Dictionary in RadialMenu.build_tree(has_point):
		var kids: Array = (e["children"] as Array).filter(func(k: Dictionary) -> bool: return not (k["item"] as Dictionary).has("soon"))
		if not kids.is_empty():  # lo que aún no existe no se muestra
			e["children"] = kids
			if kids[0]["item"].get("action", {}).get("kind", "") == "advance":  # la infantería traza rutas a dedo
				kids.append({"label": Strings.t("route_battle"), "enabled": true, "note": "", "item": {"ui": "route"}})
			tree.append(e)
	var units: Array = []
	for id in comms.units:
		if comms.is_friendly(id):
			units.append({"label": String(comms.units[id]["name"]), "enabled": true, "note": "", "item": {"ui": "unit", "id": id}})
	tree.append({"label": Strings.t("wb_menu_units"), "enabled": true, "children": units})
	var view: Array = [
		{"label": Strings.t("tray"), "enabled": true, "note": "", "item": {"ui": "drawer", "tab": "reports"}},
		{"label": Strings.t("tab_unit"), "enabled": true, "note": "", "item": {"ui": "drawer", "tab": "unit"}},
		{"label": Strings.t("tab_fronts"), "enabled": true, "note": "", "item": {"ui": "drawer", "tab": "fronts"}},
		{"label": Strings.t("tab_settings"), "enabled": true, "note": "", "item": {"ui": "drawer", "tab": "settings"}},
		{"label": Strings.t("chan_chip") % Strings.t(String(&"runner" if _channel == &"wire" else &"wire")), "enabled": true, "note": "", "item": {"ui": "channel"}},
		{"label": Strings.t("overview"), "enabled": true, "note": "", "item": {"ui": "overview"}},
	]
	if not battle.started:
		view.append({"label": Strings.t("wb_menu_board"), "enabled": true, "note": "", "item": {"ui": "board"}})
	tree.append({"label": Strings.t("wb_menu_view"), "enabled": true, "children": view})
	return tree


## Menú del tablero de guerra (pulsación larga o ☰ sobre el tablero).
func _open_board_menu(at: Vector2) -> void:
	var time_items: Array = []
	for i in 4:
		time_items.append({"label": Strings.t(["pause", "speed1", "speed10", "speed60"][i]), "enabled": true, "note": "", "item": {"ui": "speed", "i": i}})
	radial.tree = [
		{"label": Strings.t("wb_menu_start"), "enabled": true, "note": "", "item": {"ui": "start"}},
		{"label": Strings.t("wb_menu_time"), "enabled": true, "children": time_items},
		{"label": Strings.t("wb_menu_clear_routes"), "enabled": true, "note": "", "item": {"ui": "clear_routes"}},
		{"label": Strings.t("wb_menu_view3d"), "enabled": true, "note": "", "item": {"ui": "view3d"}},
		{"label": Strings.t("wb_menu_settings"), "enabled": true, "note": "", "item": {"ui": "drawer", "tab": "settings"}},
	]
	radial.title = Strings.t("wb_title").get_slice(" · ", 0)
	radial.open_tap(at)


## Acciones de la interfaz que se eligen desde el menú radial (no son órdenes de la simulación).
func _ui_action(item: Dictionary) -> bool:
	match String(item["ui"]):
		"start":
			set_speed(3)
		"speed":
			set_speed(int(item["i"]))
		"clear_routes":
			route_editor.clear_all()
			board.queue_redraw()
		"view3d":
			close_board()
		"board":
			open_board()
		"route":
			open_route_editor()
		"drawer":
			drawer.visible = true
			drawer.open(String(item["tab"]))
		"unit":
			focus_unit(StringName(item["id"]))
			close_board()
		"channel":
			set_channel(&"runner" if _channel == &"wire" else &"wire")
		"overview":
			go_overview()
	return true


# ------------------------------------------------------------------ tablero de guerra e interfaz mínima

func open_board() -> void:
	if battle.started or battle.ended:
		return
	drawer.close()
	radial.close()
	board.open()
	_apply_hud()


func close_board() -> void:
	board.close()
	_apply_hud()


## Lo único siempre a la vista es el reloj y el botón del menú: el resto sale del menú radial.
func _apply_hud() -> void:
	var on_board := board.visible
	var full := not minimal_hud
	_bar_panel.visible = full and not on_board
	_row_panel.visible = full and not on_board
	_zoom_box.visible = full and not on_board
	joystick.visible = full and not on_board
	_menu_btn.visible = not on_board
	_board_btn.visible = not battle.started
	drawer.set_tabs_visible(full and not on_board)
	drawer.visible = full or drawer.is_open()
	world.camera.set_process_unhandled_input(not on_board)
	get_viewport().disable_3d = on_board and _warmed and _shot_path == ""


## Lo que el jugador sabe del estado de una unidad: la verdad si la ve; si no, el último informe.
## Los que huyen se distinguen de los que se retiran por orden.
func status_of(id: StringName) -> StringName:
	var u: Dictionary = comms.units[id]
	if comms.is_visible(id):
		if int(u["strength"]) <= 0:
			return &"destroyed"
		if u.get("routed", false):
			return &"routed_status"
		return u["status"]
	return comms.belief[id]["status"]


static func status_color(st: StringName) -> Color:
	match st:
		&"advancing": return Color(1.0, 0.92, 0.55)
		&"pinned": return Color(1.0, 0.6, 0.2)
		&"retreating": return Color(0.95, 0.75, 0.5)
		&"routed_status": return Color(1.0, 0.38, 0.32)
		&"destroyed": return Color(0.6, 0.6, 0.6)
	return Color(0.65, 0.92, 0.6)  # en posición


## Selecciona un batallón y lleva la cámara hasta él (a donde está si se le ve; si no, a donde se le vio).
func focus_unit(id: StringName, duration: float = 0.8) -> void:
	if not comms.units.has(id):
		return
	select_unit(id)
	var lvl := maxi(world.camera.level, 1)
	var z: Dictionary = world.camera.zoom_levels[lvl]
	world.camera.fly_to(_display_pos(id), z["distance"], z["pitch"], duration)
	drawer.close()


func _refresh_unit_bar() -> void:
	for id in _bar_buttons:
		var b: Button = _bar_buttons[id]
		var st := status_of(id)
		var known := comms.is_visible(id)
		b.text = "%s\n%s%s" % [comms.units[id]["name"], Strings.t(String(st)), "" if known else " ?"]
		var col := status_color(st)
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_pressed_color", col)
		b.add_theme_color_override("font_hover_color", col)
		b.set_pressed_no_signal(id == _selected)
		if id == _selected and _bar_scroll != null:
			_bar_scroll.ensure_control_visible.call_deferred(b)


## Dónde se dibuja la unidad: su posición real si está a la vista; si no, la última conocida.
func _display_pos(id: StringName) -> Vector2:
	if comms.is_visible(id):
		return comms.position_of(id, _clock)
	return comms.belief[id]["pos"]


func _ground_hit(screen: Vector2) -> Variant:
	var cam := world.camera.camera
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var t := 0.0
	var step := maxf(4.0, o.y * 0.02)
	var prev_t := 0.0
	while t < 9000.0:
		var p := o + d * t
		if p.y <= world.ground_y(p.x, p.z):
			var lo := prev_t
			var hi := t
			for k in 12:  # bisección para afinar el punto de contacto
				var mid := (lo + hi) * 0.5
				var q := o + d * mid
				if q.y <= world.ground_y(q.x, q.z):
					hi = mid
				else:
					lo = mid
			var hp := o + d * hi
			return Vector2(hp.x, hp.z)
		prev_t = t
		t += step
		step = minf(step * 1.02, 60.0)
	return null


# ------------------------------------------------------------------ mundo

func _build_world_objects() -> void:
	var hq := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(16, 7, 11)
	hq.mesh = box
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.25, 0.22, 0.17)
	hq.material_override = hm
	hq.position = _ground(comms.hq_pos, 3.5)
	add_child(hq)
	var ring := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.9, 0.9, 0.8, 0.35)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for o: Dictionary in comms.observers:  # un anillo por puesto de observación: lo que el jugador ve
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, rm)
		for k in 129:
			var a := TAU * k / 128.0
			im.surface_add_vertex(_ground(o["pos"] + Vector2(cos(a), sin(a)) * float(o["radius"]), 1.5))
		im.surface_end()
	ring.mesh = im
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wire_mat.albedo_color = Color(0.08, 0.08, 0.08)
	_wire_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wire_mesh)
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		var form: Node3D
		if comms.is_friendly(id):
			# Olas largas, no bloques: cada compañía una línea, una detrás de otra.
			form = world.crowd.add_formation(int(u["start_strength"]) / world.crowd.men_per_soldier, WAVE_SPACING, WAVE_COLUMNS,
				Color.WHITE, false, "british_infantry", -PI * 0.5, WAVE_GAP)
		else:
			# Los alemanes: una línea larga a lo largo de su trinchera, mirando al oeste
			form = world.crowd.add_formation(int(u["start_strength"]) / world.crowd.men_per_soldier, 3.0, 60, Color.WHITE, false,
				"german_infantry", PI * 0.5)
		_shown_alive[id] = float(int(u["start_strength"]) / world.crowd.men_per_soldier)
		var marker := _make_marker()
		if not comms.is_friendly(id):
			(marker["flag_mat"] as StandardMaterial3D).albedo_color = Color(0.45, 0.47, 0.42)  # gris feldgrau
		add_child(marker["root"])
		var spark := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 3.0
		sm.height = 6.0
		sm.radial_segments = 8
		sm.rings = 4
		spark.mesh = sm
		var spm := StandardMaterial3D.new()
		spm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spm.albedo_color = Color(1.0, 0.55, 0.15)
		spark.material_override = spm
		spark.visible = false
		add_child(spark)
		_break_markers[id] = spark
		# Estandarte flotante sobre la formación cuando se la ve: nombre y estado, con su color.
		var tag := Label3D.new()
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.fixed_size = true
		tag.pixel_size = 0.0008
		tag.font_size = 30
		tag.outline_size = 10
		tag.no_depth_test = true
		tag.visible = false
		add_child(tag)
		_view[id] = {"form": form, "marker": marker["root"], "flag_mat": marker["flag_mat"], "label": marker["label"], "tag": tag}
	# Anillo de selección (se redimensiona con el zoom)
	var sim := ImmediateMesh.new()
	var srm := StandardMaterial3D.new()
	srm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	srm.albedo_color = Color(1.0, 0.85, 0.3, 0.95)
	srm.no_depth_test = true
	sim.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, srm)
	for k in 49:
		var a2 := TAU * k / 48.0
		sim.surface_add_vertex(Vector3(cos(a2), 0, sin(a2)))
	sim.surface_end()
	_select_ring.mesh = sim
	_select_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_select_ring)
	# Etiquetas del nivel de mapa, una por frente
	for f in Fronts.all():
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.fixed_size = true
		l.pixel_size = 0.0009
		l.font_size = 30
		l.outline_size = 12
		l.no_depth_test = true
		l.visible = false
		l.position = _ground(Fronts.center_of(f), 120.0)
		add_child(l)
		_front_labels[f["id"]] = l


func _make_marker() -> Dictionary:
	var root := Node3D.new()
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.4
	cyl.height = 40.0
	cyl.radial_segments = 6
	pole.mesh = cyl
	pole.position.y = 20.0
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.15, 0.13, 0.1)
	pole.material_override = pm
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(18, 10, 0.5)
	flag.mesh = fb
	flag.position = Vector3(9, 35, 0)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(0.75, 0.62, 0.25, 1.0)
	flag.material_override = fm
	root.add_child(flag)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0007
	label.font_size = 32
	label.outline_size = 12
	label.no_depth_test = true
	label.position.y = 52.0
	root.add_child(label)
	return {"root": root, "flag_mat": fm, "label": label}


## Humo y fogonazos: las baterías de detrás del puesto de mando disparan sobre las líneas alemanas.
## Humo y fogonazos guiados por la batalla: barrera, contrabatería y ametralladoras.
func _build_fx(layout: Dictionary) -> void:
	add_child(fx)
	fire.battle = battle
	fire.fx = fx
	fire.height = world.height
	fire.camera = world.camera
	for e: Dictionary in layout["field_gun"]:
		fire.guns.append({"pos": e["pos"], "yaw": e["yaw"], "heavy": false})
	for e: Dictionary in layout["howitzer"]:
		fire.guns.append({"pos": e["pos"], "yaw": e["yaw"], "heavy": true})
	add_child(fire)
	add_child(audio)
	fire.audio = audio
	add_child(music)
	music.set_moment("plan")
	world.quality_changed.connect(_apply_fx_quality)
	world.quality_changed.connect(func(t: int) -> void: props.set_range_scale(PROP_RANGE_SCALE[clampi(t, 0, 2)]))
	_apply_fx_quality(world.tier)


func _apply_fx_quality(_tier: int) -> void:
	var q := world.quality()
	fx.set_capacity(int(q["fx_capacity"]))
	fx.density = float(q["fx_density"])
	fire.rate = 0.6 + 0.4 * float(q["fx_density"])


func _ground(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, world.ground_y(p.x, p.y) + lift, p.y)


func _redraw_wires() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _wire_mat)
	for id in comms.lines:
		var ln: Dictionary = comms.lines[id]
		var a := comms.hq_pos
		var b: Vector2 = comms.units[id]["home"]
		var length := a.distance_to(b)
		var bf: float = ln["break_fraction"]
		var cut_seen := false
		if not ln["intact"]:
			# Solo se ve el corte si el punto de rotura cae dentro del alcance de la vista.
			cut_seen = comms.point_visible(a.lerp(b, bf))
		var steps := maxi(int(length / 40.0), 2)
		for s in steps:
			var f0 := float(s) / steps
			var f1 := float(s + 1) / steps
			if cut_seen and absf((f0 + f1) * 0.5 - bf) < 20.0 / length:
				continue
			im.surface_add_vertex(_ground(a.lerp(b, f0), 1.0))
			im.surface_add_vertex(_ground(a.lerp(b, f1), 1.0))
		(_break_markers[id] as MeshInstance3D).visible = cut_seen
		_sync_poles(id, bf, cut_seen)
		if cut_seen:
			(_break_markers[id] as MeshInstance3D).position = _ground(a.lerp(b, bf), 3.0)
	im.surface_end()
	_wire_mesh.mesh = im


var _fallen_pole: Dictionary = {}  # línea -> índice del poste caído


## El poste de la rotura se ve caído (solo si el jugador puede ver ese punto); si se repara, se levanta.
func _sync_poles(id: StringName, break_fraction: float, cut_seen: bool) -> void:
	var want := props.pole_near(id, break_fraction) if cut_seen else -1
	var have: int = _fallen_pole.get(id, -1)
	if want == have:
		return
	if have >= 0:
		props.set_pole_fallen(id, have, false)
	if want >= 0:
		props.set_pole_fallen(id, want, true)
	_fallen_pole[id] = want


func _process(delta: float) -> void:
	if not _ready_done:
		return
	_frames += 1
	if _perf_seconds > 0.0:
		_perf_step(delta)
	if _stats and _frames == 30:
		print("STATS cuerpos=%d dibujados=%d  humo: creadas=%d vivas=%d" % [bodies.body_count(), bodies.drawn_count(), fx.spawned_total, fx.active_count()])
		print("STATS nivel=%d draw_calls=%d primitivas=%d" % [world.camera.level,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
		get_tree().quit()
	if _shot_path != "" and _frames == 20:
		get_viewport().get_texture().get_image().save_png(_shot_path)
		get_tree().quit()
	if _speed > 0:
		_clock += delta * SPEEDS[_speed]
		var target := int(_clock)
		if target > comms.sim.now:
			comms.sim.run_until(target)
	world.camera.external_pan = joystick.value
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		var amp := _shake * 0.6
		world.camera.camera.h_offset = randf_range(-amp, amp)
		world.camera.camera.v_offset = randf_range(-amp, amp)
		if _shake == 0.0:
			world.camera.camera.h_offset = 0.0
			world.camera.camera.v_offset = 0.0
	fire.active = _speed > 0 and world.camera.level > 0 and not _no_fx  # el fuego se ve en batalla y escaramuza
	_check_milestones()
	_check_news()
	_update_drumfire()
	_sync_world(delta)
	messengers.sync(_clock)
	bodies.flush()
	_wire_timer -= delta
	if _wire_timer <= 0.0:
		_wire_timer = 0.5
		_redraw_wires()
		_refresh_card()
		_refresh_unit_bar()
		_update_map_labels()
		_update_tab_badges()
	tray.refresh()
	_clock_label.text = clock_text()
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
		_toast.visible = _toast_left > 0.0


## Reloj con la cuenta atrás hasta la hora cero (o el tiempo transcurrido desde entonces).
func clock_text() -> String:
	var t := comms.sim.now
	var base: String = Strings.t("clock") % [1 + int((DemoScenario.START_CLOCK + t) / 86400), Strings.clock(t)]
	if battle.ended:
		return base + "  ·  " + Strings.t("day_over")
	if t < Battle.ZERO_HOUR:
		return base + "  ·  " + Strings.t("zero_in") % Strings.duration(Battle.ZERO_HOUR - t)
	return base + "  ·  " + Strings.t("zero_after") % Strings.duration(t - Battle.ZERO_HOUR)


func show_toast(text: String, secs: float = 4.0) -> void:
	_toast.text = text
	_toast_left = secs
	_toast.visible = true


## Hitos: la hora cero (avisa y baja a 1x para verla) y el fin del día (pantalla final).
func _check_milestones() -> void:
	if battle.started and not _was_started:
		_was_started = true
		if board.visible:
			close_board()
		_apply_hud()
		show_toast(Strings.t("zero_toast"))
		audio.whistles(_whistle_points())
		music.set_moment("batalla")
		if _speed > 1:
			set_speed(1)
		_refresh_plan()
	if battle.mine_done and not _mine_shown:
		_mine_shown = true
		_show_mine()
	if battle.ended and not _end_shown:
		_end_shown = true
		set_speed(0)
		var names: Array = []
		for id in comms.units:
			if comms.is_friendly(id):
				names.append(comms.units[id]["name"])
		radial.close()
		drawer.close()
		_toast_left = 0.0
		_toast.visible = false
		var unit_names := {}
		for id in comms.units:
			unit_names[id] = comms.units[id]["name"]
		music.set_moment("final")
		end_screen.show_result(battle.result, names, 1916, AfterAction.timeline(battle), AfterAction.losses_summary(comms), unit_names)
		if _end_phase != "":
			end_screen._show_phase(_end_phase)


## La mina: una columna de tierra enorme, un estampido que se siente y un cráter que queda.
func _show_mine() -> void:
	if board.visible:
		close_board()  # la mina se ve en 3D
	var c := battle.mine_pos
	var rng := RandomNumberGenerator.new()
	rng.seed = 1720
	fx.mine_blast(_ground(c))
	for k in 3:
		fx.shell_burst(_ground(c + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))))
	audio.mine(_ground(c))
	show_toast(Strings.t("mine_toast"), 5.0)
	if _speed > 2:
		set_speed(2)
	var focus := Vector2(world.camera.focus.x, world.camera.focus.z)
	_shake = clampf(1.6 - focus.distance_to(c) / 2000.0, 0.3, 1.4)
	var crater := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 34.0
	cyl.bottom_radius = 26.0
	cyl.height = 1.2
	cyl.radial_segments = 14
	crater.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.84, 0.76)  # tiza blanca removida, como en Hawthorn Ridge
	m.roughness = 1.0
	crater.material_override = m
	var inner := MeshInstance3D.new()
	var ic := CylinderMesh.new()
	ic.top_radius = 22.0
	ic.bottom_radius = 14.0
	ic.height = 1.3
	ic.radial_segments = 12
	inner.mesh = ic
	var im := StandardMaterial3D.new()
	im.albedo_color = Color(0.22, 0.19, 0.15)
	inner.material_override = im
	crater.add_child(inner)
	crater.position = _ground(c, 0.1)
	crater.name = "MineCrater"
	add_child(crater)


## Silbatos a lo largo de las trincheras británicas que el jugador tiene cerca.
func _whistle_points() -> Array:
	var out: Array = []
	var focus := Vector2(world.camera.focus.x, world.camera.focus.z)
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		for k in 4:
			var p := Vector2(float(s["brit_x"]), lerpf(float(s["z0"]), float(s["z1"]), (k + 0.5) / 4.0))
			if p.distance_to(focus) < 2500.0:
				out.append(_ground(p, 1.5))
	return out


## El retumbar de fondo: el bombardeo de una semana, la contrabatería, y la batalla a lo lejos.
func _update_drumfire() -> void:
	var d := 0.08
	if _speed == 0 or battle.ended:
		d = 0.0
	else:
		for sid in battle.sectors:
			if battle.barrage_active(sid):
				d = 1.0
		if d < 1.0 and battle.counter_barrage_active():
			d = 0.5 if comms.sim.now < Battle.ZERO_HOUR + Battle.COUNTER_STRONG else 0.25
	audio.drumfire = d * (0.5 if world.camera.level == 0 else 1.0)


## Avisa de los informes importantes que acaban de llegar y, si son graves, frena el tiempo para reaccionar.
func _check_news() -> void:
	while _inbox_seen < comms.inbox.size():
		var r: Dictionary = comms.inbox[_inbox_seen]
		_inbox_seen += 1
		if not r["kind"] in NEWS_KINDS:
			continue
		var name: String = comms.units[r["unit"]]["name"]
		var body := ReportTray.report_text(comms, r).split("\n")[0]
		show_toast(body if name in body else "%s — %s" % [name, body], 5.0)
		if _speed == 4:
			set_speed(2)  # «Saltar» se detiene en la primera novedad
		elif slow_on_news and _speed == 3 and battle.started and r["kind"] in SLOW_KINDS:
			set_speed(2)


func set_speed(i: int) -> void:
	_speed = clampi(i, 0, SPEEDS.size() - 1)
	for k in _speed_buttons.size():
		_speed_buttons[k].set_pressed_no_signal(k == _speed)


## Medición de la demo completa (terreno, soldados, objetos, interfaz) con la cámara quieta en el
## nivel y el punto elegidos. Reloj real, sin vsync; los 2 primeros segundos se descartan.
func _perf_step(delta: float) -> void:
	var wall := (Time.get_ticks_msec() - _perf_start_ms) / 1000.0
	if wall > 2.0:
		_perf_samples.append(delta)
	if wall < _perf_seconds:
		return
	_perf_samples.sort()
	var total := 0.0
	for x in _perf_samples:
		total += x
	var avg := total / maxf(_perf_samples.size(), 1)
	var p95 := _perf_samples[int(_perf_samples.size() * 0.95)] if not _perf_samples.is_empty() else 0.0
	var report := {
		"adapter": RenderingServer.get_video_adapter_name(), "tier": WorldView.TIERS[world.tier]["name"],
		"level": world.camera.level, "avg_fps": snappedf(1.0 / maxf(avg, 0.0001), 0.1),
		"p95_frame_ms": snappedf(p95 * 1000.0, 0.1),
		"worst_frame_ms": snappedf((_perf_samples.back() if not _perf_samples.is_empty() else 0.0) * 1000.0, 0.1),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
	}
	print("PERF ", JSON.stringify(report))
	get_tree().quit()


## Vida de fondo, barata: columnas de humo de los pueblos en ruinas del lado alemán (nada de polvo: era barro). Solo cerca de la cámara y con la capacidad de humo disponible.
func _ambient(delta: float) -> void:
	if world.camera.level == 0 or fx.active_count() > fx.capacity() * 0.7:
		return
	var focus := Vector2(world.camera.focus.x, world.camera.focus.z)
	_smoke_t -= delta
	if _smoke_t <= 0.0:
		_smoke_t = 1.6 if not battle.started else (0.9 if battle.sim.now < Battle.ZERO_HOUR + 3600 else 1.2)  # más humo en lo más duro
		for v: Dictionary in SommeMap.VILLAGES:
			if bool(v["trees"]):
				continue  # solo los pueblos arrasados del lado alemán
			var c: Vector2 = v["center"]
			if c.distance_to(focus) < 1300.0:
				fx.puff(FxView.Kind.SMOKE, _ground(c + Vector2(_body_rng.randf_range(-12.0, 12.0), _body_rng.randf_range(-12.0, 12.0)), 3.0),
					_body_rng.randf_range(10.0, 16.0) * (1.4 if battle.started else 1.0), _body_rng.randf_range(14.0, 20.0), 0.0, _body_rng.randf_range(35.0, 55.0), Vector2(14.0, 3.0))


func _sync_world(delta: float) -> void:
	_ambient(delta)
	dying.tick(delta)
	var cam_scale := clampf(world.camera.distance / 450.0, 0.6, 6.0)
	var map_mode := world.camera.level == 0
	for id in _view:
		var v: Dictionary = _view[id]
		var u: Dictionary = comms.units[id]
		var friendly := comms.is_friendly(id)
		var seen := comms.is_visible(id)
		var form: Node3D = v["form"]
		# Los alemanes en los refugios (bajo la barrera) no se ven: la trinchera parece vacía.
		var in_dugouts: bool = not friendly and battle.sectors.has(u.get("sector", &"")) and battle.german_suppressed(u["sector"]) and not u.get("routed", false)
		form.visible = seen and not map_mode and not in_dugouts and int(u["strength"]) > 0
		# Los soldados caen de a poco y cada uno deja un cuerpo donde estaba (se calcula con la verdad de la
		# sim, vea o no el jugador a la unidad; lo que se dibuja lo decide el filtro de visibilidad).
		var target := int(u["strength"]) / world.crowd.men_per_soldier
		var old: float = _shown_alive[id]
		var now_shown := CrowdView.step_alive(old, target, death_rate, delta)
		if int(ceil(now_shown)) < int(ceil(old)):
			_last_hit[id] = _clock
			var at: Vector2 = comms.position_of(id, _clock)
			for i in range(int(ceil(now_shown)), int(ceil(old))):
				var off := CrowdView.lag_offset(form, i, world.height.height_at)
				var side: StringName = u.get("side", &"british")
				var fell_at := at + off
				if world.camera.level > 0 and comms.point_visible(fell_at) and fell_at.distance_to(Vector2(world.camera.focus.x, world.camera.focus.z)) < 700.0:
					dying.spawn(side, fell_at, Vector2.LEFT if side == &"british" else Vector2.RIGHT)  # agonizan, y luego quedan
					if _body_rng.randf() < 0.45:
						audio.cry(_ground(fell_at, 1.0))
				else:
					bodies.add_body(side, fell_at, _body_rng.randf_range(0.0, TAU))
		_shown_alive[id] = now_shown
		if seen:
			var p := comms.position_of(id, _clock)
			form.position = Vector3(p.x, 0, p.y)
			CrowdView.set_alive(form, int(ceil(now_shown)))
			var walking: bool = u["status"] == &"advancing" or u["status"] == &"retreating"
			CrowdView.set_walking(form, walking)
			CrowdView.set_gait(form, 1.0 if (u["status"] == &"advancing" and friendly and not u.get("rushes", false)) else 0.0)
			if friendly:
				_update_ragged(id, form, p, walking, delta)
			var down := 0.0
			if u["status"] == &"pinned" or u.get("crawling", false):
				down = 1.0  # pegados al suelo
			elif friendly and u["status"] == &"advancing" and _clock - float(_last_hit.get(id, -999.0)) < 14.0:
				down = 0.8  # bajo fuego: la sección se tira a tierra por iniciativa y luego sigue
			elif not friendly and not u.get("routed", false):
				down = 0.55  # asomando del parapeto
			var cur_c: float = _crouch_cur.get(id, 0.0)
			cur_c = move_toward(cur_c, down, delta * 1.6)
			_crouch_cur[id] = cur_c
			CrowdView.set_crouch(form, cur_c)
		var tag: Label3D = v["tag"]
		tag.visible = seen and not map_mode and int(u["strength"]) > 0
		if tag.visible:
			var tp := comms.position_of(id, _clock)
			tag.position = _ground(tp, 14.0 if world.camera.level < 3 else 6.0)
			if friendly:
				tag.text = "%s · %s" % [u["name"], Strings.t(String(status_of(id)))]
				tag.modulate = status_color(status_of(id))
			else:
				tag.text = "%s %s" % [u["name"], Strings.t("enemy_est")]
				tag.modulate = Color(0.72, 0.75, 0.7)
		var marker: Node3D = v["marker"]
		# En el nivel de mapa todas las unidades son símbolos; si no, solo las que no están a la vista.
		marker.visible = map_mode or not seen
		var lbl: Label3D = v["label"]
		if marker.visible:
			var b: Dictionary = comms.belief[id]
			var at: Vector2 = _display_pos(id)
			marker.position = _ground(at, 0.0)
			marker.scale = Vector3.ONE * cam_scale
			var age := comms.belief_age(id)
			# Opaco hasta 5 min; se desvanece hasta 30 % a la hora.
			var alpha := lerpf(1.0, 0.3, clampf((age - 300.0) / 3300.0, 0.0, 1.0)) if not seen else 1.0
			(v["flag_mat"] as StandardMaterial3D).albedo_color.a = alpha
			if friendly:
				lbl.text = "%s · %d\n%s" % [u["name"], b["strength"] if not seen else u["strength"], Strings.duration(age) if not seen else Strings.t("card_visible")]
			else:
				lbl.text = "%s\n%s" % [u["name"], Strings.t("enemy_est")]  # del enemigo solo hay estimaciones
			lbl.modulate.a = clampf(alpha + 0.2, 0.0, 1.0)
			lbl.scale = Vector3.ONE / cam_scale  # el texto no crece con el estandarte
			lbl.visible = not map_mode
	# Anillo de selección
	var sp := _display_pos(_selected)
	var r := clampf(world.camera.distance * 0.03, 14.0, 130.0)
	_select_ring.position = _ground(sp, 2.0)
	_select_ring.scale = Vector3(r, 1.0, r)


## Al avanzar, la ola se desordena poco a poco (cada soldado a su paso y según el terreno); si se clavan
## en el suelo se quedan donde estaban; parados en la trinchera vuelven a cerrar la línea.
func _update_ragged(id: StringName, form: Node3D, p: Vector2, walking: bool, delta: float) -> void:
	var u: Dictionary = comms.units[id]
	var ahead: Vector2 = comms.position_of(id, _clock + 20.0) - p
	if ahead.length() > 1.0:
		_move_dir[id] = ahead.normalized()
	var stuck: bool = u["status"] == &"pinned" or u.get("crawling", false)
	var cur: float = _ragged.get(id, 0.0)
	var target: float = 1.0 if walking else (cur if stuck else 0.0)
	cur = move_toward(cur, target, delta * (0.35 if target > cur else 0.12))
	_ragged[id] = cur
	CrowdView.set_ragged(form, cur, _move_dir.get(id, Vector2.RIGHT))


## Abre el editor de rutas sobre el mapa (solo antes de la hora cero).
func open_route_editor() -> void:
	var ids: Array = []
	for id in comms.units:
		if comms.is_friendly(id) and int(comms.units[id]["strength"]) > 0:
			ids.append(id)
	drawer.close()
	set_speed(0)
	go_overview(0.6)
	route_editor.unit = _selected if ids.has(_selected) else &""
	route_editor.open(ids)
	_redraw_routes()


## Rutas trazadas en el plan, sobre el terreno (la del batallón elegido en el editor, más gruesa).
func _redraw_routes() -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for id in battle.plan["routes"]:
		var pts: Array = battle.plan["routes"][id]
		if pts.is_empty():
			continue
		var col := Color.from_hsv(fposmod(float(String(id).hash() % 1000) / 1000.0, 1.0), 0.65, 1.0)
		var chosen: bool = route_editor.visible and id == route_editor.unit
		var path: Array[Vector2] = [comms.units[id]["home"]]
		for p in pts:
			path.append(p)
		var w := clampf(world.camera.distance * 0.004, 3.0, 20.0) * (1.6 if chosen else 1.0)
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
		for i in path.size() - 1:
			var a0: Vector2 = path[i]
			var a1: Vector2 = path[i + 1]
			var n := (a1 - a0).normalized().orthogonal() * w * 0.5
			var q := [a0 - n, a0 + n, a1 + n, a1 - n]
			for k in [0, 1, 2, 0, 2, 3]:
				im.surface_set_color(col)
				im.surface_add_vertex(_ground(q[k], 3.0))
		# Marca del punto final: un rombo
		var e: Vector2 = pts.back()
		var r := w * 1.2
		var dia := [e + Vector2(r, 0), e + Vector2(0, r), e + Vector2(-r, 0), e + Vector2(0, -r)]
		for k in [0, 1, 2, 0, 2, 3]:
			im.surface_set_color(col)
			im.surface_add_vertex(_ground(dia[k], 3.0))
		im.surface_end()
	_route_mesh.mesh = im
	_route_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _route_mesh.get_parent() == null:
		add_child(_route_mesh)
	if drawer != null:
		_refresh_plan()


## Las líneas de fuego y los huecos de la alambrada, para leer el mapa desde lejos (y para planear).
func _build_front_lines() -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	var sids: Array = battle.sectors.keys()
	for side in ["brit_x", "german_x"]:
		var col := Color(0.55, 0.78, 1.0) if side == "brit_x" else Color(0.85, 0.45, 0.4)
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, mat)
		for sid in sids:
			var sc: Dictionary = battle.sectors[sid]
			for z in [float(sc["z0"]), float(sc["z1"])]:
				im.surface_set_color(col)
				im.surface_add_vertex(_ground(Vector2(float(sc[side]), z), 6.0))
		im.surface_end()
	for sid in sids:
		var sc: Dictionary = battle.sectors[sid]
		var gx: float = sc["german_x"]
		for g in sc.get("gaps", []):
			im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
			im.surface_set_color(Color(1.0, 0.95, 0.5))
			im.surface_add_vertex(_ground(Vector2(gx - 108.0, float(g)), 6.0))
			im.surface_set_color(Color(1.0, 0.95, 0.5))
			im.surface_add_vertex(_ground(Vector2(gx - 52.0, float(g)), 6.0))
			im.surface_end()
	_front_lines.mesh = im
	_front_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_front_lines.visible = false
	add_child(_front_lines)


func _update_map_labels() -> void:
	var show := world.camera.level == 0 or world.camera.distance > 1400.0
	_front_lines.visible = world.camera.distance > 900.0
	var bucket := int(log(maxf(world.camera.distance, 1.0)) / log(1.3))
	if bucket != _route_bucket:
		_route_bucket = bucket
		_redraw_routes()  # el grosor de las rutas sigue al zoom
	_route_mesh.visible = world.camera.distance > 250.0
	for fid in _front_labels:
		var l: Label3D = _front_labels[fid]
		l.visible = show
		if not show:
			continue
		var lines: PackedStringArray = [Fronts.front_name(Fronts.get_front(fid))]
		for id in comms.units:
			if world.camera.level > 0 and comms.units[id].get("front", &"") == fid:
				lines.append("%s — %s" % [comms.units[id]["name"], Strings.t("strat_contact") % Strings.duration(comms.last_contact(id))])
		l.text = "\n".join(lines)


# ------------------------------------------------------------------ interfaz

func _btn(text: String, on_press: Callable, toggle: bool = false, group: ButtonGroup = null, w: float = 120.0, h: float = 56.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.toggle_mode = toggle
	if group != null:
		b.button_group = group
	b.pressed.connect(on_press)
	return b


func _tr_btn(key: String, on_press: Callable, toggle: bool = false, group: ButtonGroup = null, w: float = 120.0, h: float = 56.0) -> Button:
	var b := _btn(Strings.t(key), on_press, toggle, group, w, h)
	_tr.append([b, key])
	return b


func _panel(child: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.82)
	sb.set_content_margin_all(6)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(child)
	return p


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var theme := Theme.new()
	theme.default_font_size = 20
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_root)

	# Reloj y velocidad: lo único siempre visible arriba
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 2)
	_clock_label.add_theme_font_size_override("font_size", 22)
	top.add_child(_clock_label)
	var speeds := HBoxContainer.new()
	var sg := ButtonGroup.new()
	for i in SPEEDS.size():
		var key: String = ["pause", "speed1", "speed10", "speed60", "speed_skip"][i]
		var b := _tr_btn(key, func() -> void: set_speed(i), true, sg, 72.0, 48.0)
		b.button_pressed = (i == _speed)
		_speed_buttons.append(b)
		speeds.add_child(b)
	top.add_child(speeds)
	var top_panel := _panel(top)
	top_panel.position = Vector2(10, 10)
	_root.add_child(top_panel)

	# Barra de batallones: un toque selecciona y lleva la cámara hasta él. El color dice su estado.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	var bg := ButtonGroup.new()
	for id in comms.units:
		if not comms.is_friendly(id):
			continue
		var uid: StringName = id
		var b := _btn(comms.units[id]["name"], func() -> void: focus_unit(uid), true, bg, 140.0, 62.0)
		b.add_theme_font_size_override("font_size", 17)
		_bar_buttons[uid] = b
		bar.add_child(b)
	_bar_scroll = ScrollContainer.new()
	_bar_scroll.custom_minimum_size = Vector2(612, 78)
	_bar_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bar_scroll.add_child(bar)
	var bar_panel := _panel(_bar_scroll)
	bar_panel.position = Vector2(492, 10)
	_bar_panel = bar_panel
	_root.add_child(bar_panel)

	# Editor de rutas (se abre desde el plan)
	route_editor.demo = self
	route_editor.changed.connect(_redraw_routes)
	route_editor.closed.connect(func() -> void:
		_redraw_routes()
		drawer.open("unit" if battle.started else "plan"))
	_root.add_child(route_editor)

	# Cajones laterales
	_build_drawer_contents()
	drawer.anchor_left = 1.0
	drawer.anchor_right = 1.0
	drawer.offset_left = -(SideDrawer.PANEL_W + SideDrawer.TAB_W + 18.0)
	drawer.offset_right = -10.0
	drawer.offset_top = 10.0
	drawer.offset_bottom = -200.0
	_root.add_child(drawer)
	drawer.changed.connect(func(a: String) -> void:
		if a == "reports":
			tray.mark_seen()
			_update_tab_badges()
		_apply_hud())

	# Joystick pequeño y translúcido, abajo a la izquierda
	joystick.custom_minimum_size = Vector2(130, 130)
	joystick.radius = 52.0
	joystick.modulate.a = 0.55
	joystick.anchor_top = 1.0
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 20.0
	joystick.offset_right = 150.0
	joystick.offset_top = -216.0
	joystick.offset_bottom = -86.0
	_root.add_child(joystick)

	# Fila inferior: órdenes, canal y unidad seleccionada (compacta)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var orders := _tr_btn("orders", func() -> void: open_orders_menu(), false, null, 120.0, 56.0)
	row.add_child(orders)
	_chan_chip = _btn("", func() -> void: set_channel(&"runner" if _channel == &"wire" else &"wire"), false, null, 190.0, 56.0)
	row.add_child(_chan_chip)
	_unit_chip = _btn("", func() -> void: drawer.toggle("unit"), false, null, 300.0, 56.0)
	_unit_chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(_unit_chip)
	_board_btn = _tr_btn("wb_menu_board", func() -> void: open_board(), false, null, 130.0, 56.0)
	row.add_child(_board_btn)
	var row_panel := _panel(row)
	row_panel.anchor_top = 1.0
	row_panel.anchor_bottom = 1.0
	row_panel.offset_left = 10.0
	row_panel.offset_top = -78.0
	row_panel.offset_bottom = -10.0
	_row_panel = row_panel
	_root.add_child(row_panel)

	# Zoom: tres niveles (botones + y −, y el nombre del nivel)
	var zoom := VBoxContainer.new()
	zoom.add_theme_constant_override("separation", 4)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_level_label.add_theme_constant_override("outline_size", 6)
	zoom.add_child(_level_label)
	zoom.add_child(_btn("+", func() -> void: world.camera.step_level(1), false, null, 140.0, 52.0))
	zoom.add_child(_btn("−", func() -> void: world.camera.step_level(-1), false, null, 140.0, 52.0))
	zoom.anchor_left = 1.0
	zoom.anchor_right = 1.0
	zoom.anchor_top = 1.0
	zoom.anchor_bottom = 1.0
	zoom.offset_left = -160.0
	zoom.offset_right = -20.0
	zoom.offset_top = -190.0
	zoom.offset_bottom = -20.0
	_zoom_box = zoom
	_root.add_child(zoom)

	# Aviso breve arriba al centro (hora cero, etc.)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 30)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.offset_top = 120.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_root.add_child(_toast)

	# Tablero de guerra (la fase de plan, a pantalla completa por debajo de todo lo demás)
	board.setup(self)
	board.changed.connect(func() -> void:
		_refresh_plan()
		_redraw_routes())
	board.menu_requested.connect(func(at: Vector2) -> void: _open_board_menu(at))
	_root.add_child(board)
	_root.move_child(board, 0)

	# Botón del menú: lo único que queda a la vista abajo a la izquierda (lleva el aviso de informes)
	_menu_btn = Button.new()
	_menu_btn.text = "☰"
	_menu_btn.custom_minimum_size = Vector2(60, 60)
	_menu_btn.add_theme_font_size_override("font_size", 28)
	_menu_btn.modulate.a = 0.75
	_menu_btn.anchor_top = 1.0
	_menu_btn.anchor_bottom = 1.0
	_menu_btn.offset_left = 14.0
	_menu_btn.offset_right = 74.0
	_menu_btn.offset_top = -74.0
	_menu_btn.offset_bottom = -14.0
	_menu_btn.pressed.connect(func() -> void: open_orders_menu())
	_root.add_child(_menu_btn)

	# Menú radial (encima de todo)
	radial.tree = RadialMenu.build_tree()
	radial.title = comms.units[_selected]["name"]
	radial.item_chosen.connect(func(item: Dictionary) -> void: perform_item(item))
	_root.add_child(radial)

	# Fin del día y consejos de guerra
	end_screen.restart_requested.connect(func() -> void: get_tree().reload_current_scene())
	_root.add_child(end_screen)

	# Orden de operaciones al empezar
	_briefing = _build_briefing()
	_root.add_child(_briefing)


func _build_briefing() -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.025, 0.02, 0.8)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 30)
	_tr.append([title, "brief_title"])
	box.add_child(title)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(760, 0)
	_tr.append([body, "brief_body"])
	box.add_child(body)
	box.add_child(_tr_btn("brief_go", close_briefing, false, null, 300.0, 64.0))
	var panel := _panel(box)
	(panel.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(24)
	center.add_child(panel)
	return shade


## Cierra la orden de operaciones y abre la pestaña del plan.
func close_briefing() -> void:
	if _briefing != null:
		_briefing.visible = false
	if battle.started:
		drawer.open("plan")
	else:
		open_board()


func _build_drawer_contents() -> void:
	# Plan de ataque (solo antes de la hora cero; luego queda como consulta)
	_build_plan_tab()
	# El plan ya no cabe en 720 px: se desplaza con el dedo
	var plan_scroll := ScrollContainer.new()
	plan_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	plan_scroll.custom_minimum_size = Vector2(454, 660)
	plan_scroll.scroll_deadzone = 12
	_plan_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plan_scroll.add_child(_plan_box)
	drawer.add_tab("plan", Strings.t("tab_plan"), plan_scroll)

	# Reportes
	tray.comms = comms
	tray.report_tapped.connect(func(p: Vector2) -> void:
		world.camera.fly_to(p, world.camera.zoom_levels[1]["distance"], world.camera.zoom_levels[1]["pitch"])
		drawer.close())
	drawer.add_tab("reports", Strings.t("tray"), tray)

	# Unidad: ficha, selección y canal
	var unit_box := VBoxContainer.new()
	_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_label.custom_minimum_size = Vector2(430, 0)
	unit_box.add_child(_card_label)
	var ug := ButtonGroup.new()
	var urow := HFlowContainer.new()
	urow.custom_minimum_size = Vector2(440, 0)
	for id in comms.units:
		var uid: StringName = id
		if not comms.is_friendly(id):
			continue
		var ub := _btn(comms.units[id]["name"], func() -> void: select_unit(uid), true, ug, 130.0)
		ub.button_pressed = (uid == _selected)
		_unit_buttons[uid] = ub
		urow.add_child(ub)
	unit_box.add_child(urow)
	var crow := HBoxContainer.new()
	var chl := Label.new()
	_tr.append([chl, "channel"])
	crow.add_child(chl)
	var cgh := ButtonGroup.new()
	for ch in ["wire", "runner"]:
		var chn: StringName = StringName(ch)
		var chb := _tr_btn("btn_" + ch, func() -> void: set_channel(chn), true, cgh, 120.0)
		chb.button_pressed = (chn == _channel)
		_channel_buttons[chn] = chb
		crow.add_child(chb)
	unit_box.add_child(crow)
	var rbtn := _tr_btn("route_battle", func() -> void:
		open_route_editor(), false, null, 300.0, 52.0)
	unit_box.add_child(rbtn)
	var unit_scroll := ScrollContainer.new()
	unit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	unit_scroll.custom_minimum_size = Vector2(454, 660)
	unit_scroll.scroll_deadzone = 12
	unit_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unit_scroll.add_child(unit_box)
	drawer.add_tab("unit", Strings.t("tab_unit"), unit_scroll)

	# Frentes
	var fbox := VBoxContainer.new()
	fbox.add_child(_tr_btn("overview", func() -> void: go_overview(); drawer.close(), false, null, 300.0))
	for f: Dictionary in Fronts.all():
		var fid: String = f["id"]
		var fb := _btn(Fronts.front_name(f), func() -> void: go_front(fid); drawer.close(), false, null, 300.0)
		fb.set_meta("front", f)
		fbox.add_child(fb)
	drawer.add_tab("fronts", Strings.t("tab_fronts"), fbox)

	# Ajustes
	var sbox := VBoxContainer.new()
	var lrow := HBoxContainer.new()
	var ll := Label.new()
	_tr.append([ll, "set_lang"])
	lrow.add_child(ll)
	var lang := _btn(Strings.t("lang"), _toggle_lang, false, null, 80.0)
	_tr.append([lang, "lang"])
	lrow.add_child(lang)
	sbox.add_child(lrow)
	var jrow := HBoxContainer.new()
	var jl := Label.new()
	_tr.append([jl, "set_joystick"])
	jrow.add_child(jl)
	var jb := _btn(Strings.t("on"), func() -> void: pass, true, null, 80.0)
	jb.button_pressed = true
	jb.toggled.connect(func(on: bool) -> void:
		joystick.visible = on
		jb.text = Strings.t("on") if on else Strings.t("off"))
	jrow.add_child(jb)
	sbox.add_child(jrow)
	for pair in [["set_sound", func(on: bool) -> void: audio.set_enabled(on)], ["set_music", func(on: bool) -> void: music.set_enabled(on)], ["set_slow", func(on: bool) -> void: slow_on_news = on]]:
		var row := HBoxContainer.new()
		var lab := Label.new()
		_tr.append([lab, pair[0]])
		row.add_child(lab)
		var tb := _btn(Strings.t("on"), func() -> void: pass, true, null, 80.0)
		tb.button_pressed = true
		var cb: Callable = pair[1]
		tb.toggled.connect(func(on: bool) -> void:
			cb.call(on)
			tb.text = Strings.t("on") if on else Strings.t("off"))
		row.add_child(tb)
		sbox.add_child(row)
	var qrow := HBoxContainer.new()
	var ql := Label.new()
	_tr.append([ql, "set_quality"])
	qrow.add_child(ql)
	var qg := ButtonGroup.new()
	for i in WorldView.TIERS.size():
		var qb := _btn(WorldView.TIERS[i]["name"], func() -> void: world.set_quality(i), true, qg, 96.0)
		qb.button_pressed = (i == world.tier)
		_tier_buttons.append(qb)
		qrow.add_child(qb)
	sbox.add_child(qrow)
	var drow := HBoxContainer.new()
	var dl := Label.new()
	_tr.append([dl, "set_debug"])
	drow.add_child(dl)
	var db := _btn(Strings.t("off"), func() -> void: pass, true, null, 80.0)
	db.toggled.connect(func(on: bool) -> void:
		hud.visible = on
		_debug_cut.visible = on
		db.text = Strings.t("on") if on else Strings.t("off"))
	drow.add_child(db)
	sbox.add_child(drow)
	_debug_cut = _tr_btn("btn_debug_cut", func() -> void: comms.sim.schedule(0, &"line_cut", {"unit": &"bn2"}), false, null, 300.0)
	_debug_cut.visible = false
	sbox.add_child(_debug_cut)
	drawer.add_tab("settings", Strings.t("tab_settings"), sbox)


func _build_plan_tab() -> void:
	_plan_box.add_theme_constant_override("separation", 6)
	var pt := Theme.new()
	pt.default_font_size = 18  # el plan tiene muchas filas: letra algo menor para que quepa en 720 px
	_plan_box.theme = pt
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 22)
	_tr.append([title, "plan_title"])
	_plan_box.add_child(title)
	var rb := _tr_btn("route_edit", open_route_editor, false, null, 300.0, 52.0)
	rb.set_meta("route_btn", true)
	_plan_widgets.append(rb)
	_plan_box.add_child(rb)
	var rinfo := Label.new()
	rinfo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rinfo.custom_minimum_size = Vector2(430, 0)
	rinfo.add_theme_font_size_override("font_size", 15)
	_tr.append([rinfo, "plan_routes"])
	_plan_box.add_child(rinfo)
	for sid in battle.sectors:
		var sector: StringName = sid
		var l := Label.new()
		l.set_meta("plan_sector", sector)
		_plan_box.add_child(l)
		var row := HBoxContainer.new()
		var g := ButtonGroup.new()
		for t in Battle.LIFT_CHOICES:
			var tt: int = t
			var b := _btn(Strings.clock(tt).substr(0, 5) if tt % 60 == 0 else Strings.clock(tt), func() -> void:
				comms.command(&"plan_lift", {"sector": sector, "t": tt})
				_refresh_plan(), true, g, 84.0, 46.0)
			b.set_meta("lift", [sector, tt])
			_plan_widgets.append(b)
			row.add_child(b)
		_plan_box.add_child(row)
	var al := Label.new()
	_tr.append([al, "plan_assault"])
	_plan_box.add_child(al)
	var arow := HFlowContainer.new()
	arow.custom_minimum_size = Vector2(440, 0)
	for id in comms.units:
		if not comms.is_friendly(id):
			continue
		var uid: StringName = id
		var b := _btn(comms.units[id]["name"], func() -> void: pass, true, null, 130.0, 46.0)
		b.toggled.connect(func(on: bool) -> void:
			comms.command(&"plan_assault", {"unit": uid, "on": on})
			_refresh_plan())
		b.set_meta("assault", uid)
		_plan_widgets.append(b)
		arow.add_child(b)
	_plan_box.add_child(arow)
	var ml := Label.new()
	_tr.append([ml, "plan_mine"])
	_plan_box.add_child(ml)
	var mrow := HBoxContainer.new()
	var mg := ButtonGroup.new()
	for t in Battle.MINE_CHOICES:
		var mt: int = t
		var mb := _btn(Strings.clock(mt) if mt > 0 else Strings.t("mine_no"), func() -> void:
			comms.command(&"plan_mine", {"t": mt})
			_refresh_plan(), true, mg, 140.0 if mt > 0 else 150.0, 46.0)
		mb.set_meta("mine", mt)
		if mt == 0:
			_tr.append([mb, "mine_no"])
		_plan_widgets.append(mb)
		mrow.add_child(mb)
	_plan_box.add_child(mrow)
	var ll := Label.new()
	ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ll.custom_minimum_size = Vector2(430, 0)
	_tr.append([ll, "plan_lie_out"])
	_plan_box.add_child(ll)
	var lrow := HBoxContainer.new()
	for id in comms.units:
		if not comms.is_friendly(id):
			continue
		var uid: StringName = id
		var b := _btn(comms.units[id]["name"], func() -> void: pass, true, null, 130.0, 46.0)
		b.toggled.connect(func(on: bool) -> void:
			comms.command(&"plan_lie_out", {"unit": uid, "on": on})
			_refresh_plan())
		b.set_meta("lie_out", uid)
		_plan_widgets.append(b)
		lrow.add_child(b)
	_plan_box.add_child(lrow)
	var rl := Label.new()
	_tr.append([rl, "plan_rushes"])
	_plan_box.add_child(rl)
	var rrow := HBoxContainer.new()
	for id in comms.units:
		if not comms.is_friendly(id):
			continue
		var uid: StringName = id
		var b := _btn(comms.units[id]["name"], func() -> void: pass, true, null, 130.0, 46.0)
		b.toggled.connect(func(on: bool) -> void:
			comms.command(&"plan_rushes", {"unit": uid, "on": on})
			_refresh_plan())
		b.set_meta("rushes", uid)
		_plan_widgets.append(b)
		rrow.add_child(b)
	_plan_box.add_child(rrow)
	var sl := Label.new()
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.custom_minimum_size = Vector2(430, 0)
	_tr.append([sl, "plan_support"])
	_plan_box.add_child(sl)
	var srow := HBoxContainer.new()
	for sid in battle.sectors:
		var sector: StringName = sid
		for kind in ["smoke", "wire_fire"]:
			var k: String = kind
			var b := _btn("", func() -> void: pass, true, null, 104.0, 46.0)
			b.toggled.connect(func(on: bool) -> void:
				comms.command(StringName("plan_" + k), {"sector": sector, "on": on})
				_refresh_plan())
			b.set_meta(k, sector)
			b.add_theme_font_size_override("font_size", 15)
			_plan_widgets.append(b)
			srow.add_child(b)
	_plan_box.add_child(srow)
	_plan_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plan_info.custom_minimum_size = Vector2(430, 0)
	_plan_box.add_child(_plan_info)
	_plan_locked.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plan_locked.custom_minimum_size = Vector2(430, 0)
	_tr.append([_plan_locked, "plan_locked"])
	_plan_box.add_child(_plan_locked)
	_plan_info.add_theme_font_size_override("font_size", 16)
	var brow := HBoxContainer.new()
	var start := _tr_btn("plan_start", func() -> void:
		set_speed(3)
		drawer.close(), false, null, 250.0, 52.0)
	start.set_meta("plan_start", true)
	start.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plan_widgets.append(start)
	brow.add_child(start)
	var stop := _tr_btn("plan_end_day", func() -> void:
		comms.command(&"end_day", {}), false, null, 196.0, 52.0)
	stop.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brow.add_child(stop)
	_plan_box.add_child(brow)


## Pone los botones del plan como está el plan en la sim (y los bloquea pasada la hora cero).
func _refresh_plan() -> void:
	var locked := battle.started
	for w in _plan_widgets:
		var b := w as Button
		b.disabled = locked
		if b.has_meta("lift"):
			var m: Array = b.get_meta("lift")
			b.set_pressed_no_signal(int(battle.sectors[m[0]]["lift_at"]) == int(m[1]))
		elif b.has_meta("mine"):
			b.disabled = locked or battle.mine_done
			b.set_pressed_no_signal(int(battle.plan["mine"]) == int(b.get_meta("mine")))
		elif b.has_meta("lie_out"):
			var lid: StringName = b.get_meta("lie_out")
			b.disabled = locked or comms.sim.now >= Battle.LIE_OUT_AT
			b.set_pressed_no_signal(bool(battle.plan["lie_out"].get(lid, false)))
		elif b.has_meta("rushes"):
			b.set_pressed_no_signal(bool(battle.plan["rushes"].get(b.get_meta("rushes"), false)))
		elif b.has_meta("smoke"):
			var ss: StringName = b.get_meta("smoke")
			b.text = Strings.t("smoke_s") % ("S" + Strings.t("sector_" + String(ss)).get_slice(" ", 1))
			b.set_pressed_no_signal(bool(battle.plan["smoke"].get(ss, false)))
		elif b.has_meta("wire_fire"):
			var ws: StringName = b.get_meta("wire_fire")
			b.text = Strings.t("wire_s") % ("S" + Strings.t("sector_" + String(ws)).get_slice(" ", 1))
			b.set_pressed_no_signal(bool(battle.plan["wire_fire"].get(ws, false)))
		elif b.has_meta("assault"):
			var uid: StringName = b.get_meta("assault")
			b.set_pressed_no_signal(bool(battle.plan["assault"].get(uid, comms.units[uid].get("assault", false))))
	for c in _plan_box.get_children():
		if c.has_meta("plan_sector"):
			(c as Label).text = Strings.t("plan_lift") % Strings.t("sector_" + String(c.get_meta("plan_sector")))
	var info: PackedStringArray = []
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		var wire_pct := int(round(float(s["wire"]) * 100.0))
		var wire_txt := "%d %%" % wire_pct
		var shells := int(s["shells"])
		if not battle.started and battle.plan["wire_fire"].get(sid, false) and shells > 0:
			wire_txt = Strings.t("plan_wire_more") % [wire_pct, int(round(maxf(0.05, float(s["wire"]) - Battle.WIRE_FIRE_CUT) * 100.0))]
			shells -= 1
		info.append("%s — %s" % [Strings.t("sector_" + String(sid)), Strings.t("plan_info") % [shells, wire_txt]])
	_plan_info.text = "\n".join(info)
	_plan_locked.visible = locked


func _update_tab_badges() -> void:
	var n := tray.unread()
	drawer.set_tab_text("reports", Strings.t("tray") + (" (%d)" % n if n > 0 else ""))
	if _menu_btn != null:
		_menu_btn.text = "☰" + ("  %d" % n if n > 0 else "")
		_menu_btn.custom_minimum_size.x = 60.0 if n == 0 else 96.0
		_menu_btn.offset_right = _menu_btn.offset_left + _menu_btn.custom_minimum_size.x


func _toggle_lang() -> void:
	Strings.lang = "en" if Strings.lang == "es" else "es"
	_refresh_all()


func _refresh_all() -> void:
	for pair in _tr:
		(pair[0] as Control).set(&"text", Strings.t(pair[1]))
	drawer.set_tab_text("plan", Strings.t("tab_plan"))
	drawer.set_tab_text("unit", Strings.t("tab_unit"))
	drawer.set_tab_text("fronts", Strings.t("tab_fronts"))
	drawer.set_tab_text("settings", Strings.t("tab_settings"))
	for node in _root.find_children("*", "Button", true, false):
		if node.has_meta("front"):
			(node as Button).text = Fronts.front_name(node.get_meta("front"))
	radial.tree = RadialMenu.build_tree()
	_update_tab_badges()
	_refresh_plan()
	_refresh_level()
	tray.refresh(true)
	_refresh_card()


func _refresh_level() -> void:
	_level_label.text = Strings.t("lvl_%d" % world.camera.level)
	props.visible = world.camera.level > 0 and not _no_props  # en el mapa solo hay símbolos
	scorch.visible = world.camera.level > 0 and not _no_props
	bodies.visible = world.camera.level > 0 and not _no_props
	dying.visible = bodies.visible
	fx.visible = world.camera.level > 0 and not _no_fx
	messengers.visible = world.camera.level > 0


func _refresh_card() -> void:
	var id := _selected
	var u: Dictionary = comms.units[id]
	var b: Dictionary = comms.belief[id]
	var lines: PackedStringArray = [u["name"]]
	var short: String
	if comms.is_visible(id):
		lines.append(Strings.t("card_visible"))
		short = Strings.t("card_visible")
	else:
		lines.append(Strings.t("card_known") % [Strings.t(String(b["status"])), b["strength"]])
		lines.append(Strings.t("card_age") % Strings.duration(comms.belief_age(id)))
		short = Strings.t("strat_contact") % Strings.duration(comms.last_contact(id))
	lines.append(Strings.t("card_contact") % Strings.duration(comms.last_contact(id)))
	# La línea NO se muestra: el jugador solo ve silencio.
	var last_order := {}
	for o: Dictionary in comms.sent_orders:
		if o["unit"] == id:
			last_order = o
	if last_order.is_empty():
		lines.append(Strings.t("card_no_order"))
	else:
		var acked := false
		for r: Dictionary in comms.inbox:
			if r["kind"] == &"ack" and r["extra"].get("order_id", -1) == last_order["order_id"]:
				acked = true
		var args := [Strings.t("o_" + String(last_order["kind"])), Strings.clock(last_order["sent_at"]), Strings.t(String(last_order["channel"]))]
		if acked:
			lines.append(Strings.t("card_order_acked") % args)
		else:
			args.append(Strings.duration(comms.sim.now - int(last_order["sent_at"])))
			lines.append(Strings.t("card_order_pending") % args)
			short = Strings.t("pending_chip")
	_card_label.text = "\n".join(lines)
	if _unit_chip != null:
		_unit_chip.text = Strings.t("unit_chip") % [u["name"], short]
		_chan_chip.text = Strings.t("chan_chip") % Strings.t(String(_channel))


# ------------------------------------------------------------------ opciones para pruebas automáticas

## Después de `--`:  --script="t,order,unit,kind,channel;t,patrol_line,unit"  --simto=SEG
## --shot=ruta  --lang=en  --select=bn2  --front=s2  --overview=1  --level=0|1|2
## --nobriefing=1 --briefing=1 --speed=0..3 --drawer=plan|reports|unit|fronts|settings  --radial=tap|comm|art|inf|log|disc  --debug=1
## --focus=x,z,dist  --pitch=grados  --yaw=grados  --deathrate=soldados_por_segundo  --nofx=1  --fxwarm=SEGUNDOS  --burst=x,z --burstage=seg  --stats=1 (imprime draw calls y primitivas y sale)  --perf-run=SEGUNDOS (mide fps de la demo completa)
func _parse_test_args() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--") and "=" in s:
			var kv := s.substr(2).split("=", true, 1)
			a[kv[0]] = kv[1]
	if a.has("lang"):
		Strings.lang = a["lang"]
	if a.has("fullhud"):
		minimal_hud = false
	if a.has("nobriefing") or a.has("shot") or a.has("perf-run") or a.has("stats"):
		_briefing.visible = false
	if a.has("script"):
		for step: String in String(a["script"]).split(";"):
			var f := step.split(",")
			comms.sim.run_until(int(f[0]))
			if f[1] == "order":
				comms.command(&"order", {"unit": StringName(f[2]), "kind": StringName(f[3]), "channel": StringName(f[4])})
			elif f[1] == "patrol_line":
				comms.command(&"patrol_line", {"unit": StringName(f[2])})
	if a.has("simto"):
		comms.sim.run_until(int(a["simto"]))
		_clock = float(comms.sim.now)
	if a.has("front"):
		go_front(a["front"], 0.0)
	if a.has("overview"):
		go_overview(0.0)
	if a.has("level"):
		world.camera.set_level(int(a["level"]), 0.0)
	if a.has("focus"):
		var p: PackedStringArray = String(a["focus"]).split(",")
		world.camera.focus_on(Vector2(float(p[0]), float(p[1])), float(p[2]))
	if a.has("pitch"):
		world.camera.pitch = deg_to_rad(float(a["pitch"]))
		world.camera.focus_on(Vector2(world.camera.focus.x, world.camera.focus.z))
	if a.has("yaw"):
		world.camera.yaw = deg_to_rad(float(a["yaw"]))
		world.camera.focus_on(Vector2(world.camera.focus.x, world.camera.focus.z))
	if a.has("select"):
		select_unit(StringName(a["select"]))
	if a.has("drawer"):
		drawer.open(a["drawer"])
	if a.has("radial"):
		open_orders_menu()
		if a["radial"] != "tap":
			var ids: Array = OrderMenu.categories().map(func(c: Dictionary) -> String: return c["id"])
			radial.enter(ids.find(a["radial"]))
	if a.has("debug"):
		hud.visible = true
		_debug_cut.visible = true
	if a.has("burst"):  # impacto en un punto (x,z), adelantado N segundos con --burstage (para capturas)
		var xy: PackedStringArray = String(a["burst"]).split(",")
		fx.shell_burst(_ground(Vector2(float(xy[0]), float(xy[1]))))
		fx.now += float(a.get("burstage", "6"))
	if a.has("fxwarm"):  # adelanta el bombardeo N segundos (para capturas)
		var t := 0.0
		fire.active = true
		while t < float(a["fxwarm"]):
			fire.step(0.05)
			fx.now += 0.05
			t += 0.05
	if a.has("fog"):  # multiplica la niebla (para comparar capturas)
		world.fog_mult = float(a["fog"])
		world._update_fog()
	if a.has("nosound"):
		audio.set_enabled(false)
		music.set_enabled(false)
	if a.has("nofx"):
		_no_fx = true  # para medir cuánto cuestan el humo y los fogonazos
		fx.visible = false
	if a.has("deathrate"):
		death_rate = float(a["deathrate"])
	if a.has("noprops"):
		_no_props = true  # para medir cuánto cuestan los objetos del campo
		props.visible = false
	if a.has("stats"):
		_stats = true
	if a.has("perf-run"):
		_perf_seconds = float(a["perf-run"])
		_perf_start_ms = Time.get_ticks_msec()
		if _speed == 0:
			set_speed(1)  # la medición incluye la sim y el fuego en marcha
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if a.has("endphase"):
		_end_phase = a["endphase"]
	if a.has("briefing"):
		_briefing.visible = true  # para capturar la orden de operaciones
	if a.has("speed"):
		set_speed(int(a["speed"]))
	if a.has("board"):
		open_board()
	if a.has("shot"):
		set_speed(0)
		_shot_path = a["shot"]
	_refresh_all()
	_apply_hud()
