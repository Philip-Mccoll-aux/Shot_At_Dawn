extends SceneTree
## Prueba de humo de la demo completa, sin pantalla: arma el mundo y maneja la interfaz como lo
## haría un dedo (menú, selección por toque, vuelo entre frentes, vista general).
##   godot --headless --path . --script res://tests/ui_smoke.gd

var _failed := 0
var _done := false


const TIME_LIMIT := 90.0  # segundos


func _initialize() -> void:
	# Vigilante: un error de script a mitad de la prueba aborta la corrutina sin llegar a `quit()`;
	# sin esto el proceso se quedaría colgado en vez de fallar.
	create_timer(TIME_LIMIT).timeout.connect(func() -> void:
		if not _done:
			print("  FAIL la prueba de humo no terminó en %d s (¿error de script?)" % int(TIME_LIMIT))
			print("FALLARON 1")
			quit(1))
	_run()


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		_failed += 1


func _touch(index: int, pressed: bool, pos: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = pos
	return e


func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	return e


func _run() -> void:
	var demo: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	var cam: RtsCamera = demo.world.camera
	check(demo.comms.units.size() == 17 and cam != null, "la demo arma el mundo, los doce batallones y los cinco regimientos alemanes")
	check(not demo._unit_buttons.has(&"g1") and demo._unit_buttons.size() == 12, "solo se pueden elegir unidades propias")
	check(demo.comms.is_visible(&"bn2") and demo.comms.is_visible(&"bn1"), "los dos puestos de observación ven los dos batallones de primera línea")
	check(demo._bar_buttons.size() == 12, "la barra de arriba tiene un botón por batallón")

	# Orden de operaciones y plan
	check(demo._briefing.visible and demo._speed == 0, "la partida empieza en pausa con la orden de operaciones")
	demo.close_briefing()
	check(not demo._briefing.visible and demo.board.visible and demo.drawer.active() == "", "«Preparar el plan» cierra la orden y abre el tablero de guerra")
	check(not demo._bar_panel.visible and not demo._row_panel.visible and not demo._zoom_box.visible and not demo.drawer.tabs_visible(),
		"el tablero deja la pantalla libre: sin barra, sin cajones, sin botones de zoom")
	var bd: WarBoard = demo.board
	var bn5p: Vector2 = bd.piece_pos(&"bn5")
	check(bd.board_rect().has_point(bn5p) and bd.hit_test(bn5p)[0] == &"unit" and bd.hit_test(bn5p)[1] == &"bn5", "cada batallón es una pieza sobre el tablero (%s en %s, golpea %s)" % [str(bn5p), str(bd.board_rect()), str(bd.hit_test(bn5p))])
	check(bd.to_world(bd.to_screen(Vector2(1300.0, -500.0))).distance_to(Vector2(1300.0, -500.0)) < 0.01, "el tablero convierte píxeles y metros en los dos sentidos")
	check(bd.piece_pos(&"bn1").x < bd.piece_pos(&"bn5").x and bd.piece_pos(&"bn11").y > bd.piece_pos(&"bn1").y, "el norte queda a la izquierda y la retaguardia abajo")
	bd.tap(bn5p)
	check(bd.selected_kind == &"unit" and bd.selected_id == &"bn5" and bd._panel.visible, "tocar una pieza la elige y abre su panel")
	bd.tap(Vector2(560.0, 480.0))
	check(bd.selected_kind == &"" or bd.selected_kind == &"unit", "tocar en vacío suelta la selección")
	bd.deselect()
	bd.select(&"unit", &"bn1")
	var pills: Array = bd._panel.find_children("*", "Button", true, false)
	var assault_pill: Button = pills[0]
	assault_pill.button_pressed = false
	check(demo.battle.plan["assault"][&"bn1"] == false, "el panel de la pieza programa si sale al ataque")
	bd.select(&"unit", &"bn1")
	(bd._panel.find_children("*", "Button", true, false)[0] as Button).button_pressed = true
	check(demo.battle.plan["assault"][&"bn1"] == true, "y se vuelve a activar")
	bd.select(&"unit", &"bn5")
	bd.set_drawing(true)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = bn5p
	bd._gui_input(ev)
	for i in range(1, 10):
		var mv := InputEventMouseMotion.new()
		mv.position = bn5p + Vector2(i * 5.0, -i * 12.0)
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		bd._gui_input(mv)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = bn5p + Vector2(45.0, -108.0)
	bd._gui_input(up)
	var route: Array = demo.battle.plan["routes"].get(&"bn5", [])
	check(route.size() >= 2 and route.size() <= 8 and (route.back() as Vector2).x > 1105.0, "dibujar con el dedo sobre el tablero traza la ruta del batallón (%d puntos)" % route.size())
	demo.comms.command(&"plan_route", {"unit": &"bn5", "points": []})
	bd.deselect()
	bd.select(&"art", &"s3")
	var chips: Array = bd._panel.find_children("*", "Button", true, false)
	check(chips.size() >= 7, "la artillería de un sector ofrece hora de la barrera, humo y alambrada (%d botones)" % chips.size())
	(chips[3] as Button).pressed.emit()
	check(int(demo.battle.sectors[&"s3"]["lift_at"]) == Battle.LIFT_CHOICES[3], "elegir una hora en la pieza de artillería cambia la barrera del sector")
	demo.comms.command(&"plan_lift", {"sector": &"s3", "t": 5400})
	bd.deselect()
	bd.menu_requested.emit(Vector2(640, 360))
	check(demo.radial.is_open() and demo.radial.tree.size() == 5, "el menú del tablero sale por el menú radial")
	demo.radial.close()
	check(demo.perform_item({"ui": "start"}) and demo._speed == 3, "«Empezar» del menú radial pone en marcha el reloj")
	demo.set_speed(0)
	var lift_btn: Button = null
	var bn3_btn: Button = null
	for w: Button in demo._plan_widgets:
		if w.has_meta("lift") and w.get_meta("lift") == [&"s1", 5700]:
			lift_btn = w
		if w.has_meta("assault") and w.get_meta("assault") == &"bn6":
			bn3_btn = w
	check(lift_btn != null and bn3_btn != null and not bn3_btn.button_pressed, "el plan ofrece horas de levantamiento por sector y quién sale con el silbato")
	lift_btn.pressed.emit()
	bn3_btn.button_pressed = true
	check(int(demo.battle.sectors[&"s1"]["lift_at"]) == 5700 and lift_btn.button_pressed, "elegir 07:35 en el sector 1 cambia el plan de la barrera")
	check(demo.battle.plan["assault"][&"bn3"] == true, "marcar el 3rd Bn lo hace salir con el silbato")
	var lie_btn: Button = null
	for w: Button in demo._plan_widgets:
		if w.has_meta("lie_out") and w.get_meta("lie_out") == &"bn1":
			lie_btn = w
	lie_btn.button_pressed = true
	check(demo.battle.plan["lie_out"].get(&"bn1", false), "el plan permite salir antes y tumbarse en tierra de nadie")
	var smoke_btn: Button = null
	var wire_btn: Button = null
	var rush_btn: Button = null
	for w: Button in demo._plan_widgets:
		if w.has_meta("smoke") and w.get_meta("smoke") == &"s2":
			smoke_btn = w
		if w.has_meta("wire_fire") and w.get_meta("wire_fire") == &"s2":
			wire_btn = w
		if w.has_meta("rushes") and w.get_meta("rushes") == &"bn2":
			rush_btn = w
	check(smoke_btn != null and wire_btn != null and rush_btn != null and smoke_btn.text.contains("S2"), "el plan ofrece humo y más fuego a la alambrada por sector, y avanzar a saltos (%s)" % (smoke_btn.text if smoke_btn else "-"))
	smoke_btn.button_pressed = true
	wire_btn.button_pressed = true
	rush_btn.button_pressed = true
	check(demo.battle.plan["smoke"].get(&"s2", false) and demo.battle.plan["wire_fire"].get(&"s2", false) and demo.battle.plan["rushes"].get(&"bn2", false),
		"marcar humo, alambrada y a saltos cambia el plan")
	check(demo._plan_info.text.contains("→"), "el plan anticipa cómo quedará la alambrada con más fuego")
	var radial_ids: Array = []
	for cat: Dictionary in RadialMenu.build_tree():
		for kid: Dictionary in cat["children"]:
			if kid["enabled"]:
				radial_ids.append(kid["item"]["id"])
	check(["pigeon", "flare", "rushes", "consolidate", "bombers", "reinforce"].all(func(i: String) -> bool: return i in radial_ids),
		"el menú radial ofrece paloma, bengala, a saltos, consolidar, bombarderos y refuerzos")
	demo.drawer.close()

	# Menú radial (modo toque): Infantería -> Avanzar
	demo.select_unit(&"bn1")
	demo.open_orders_menu()
	check(demo.radial.is_open() and demo.radial.level() == 0, "«Órdenes» abre el menú radial con las categorías")
	var rc: Vector2 = demo.radial.center()
	demo.radial._input(_touch(0, true, rc + Vector2.from_angle(RadialMenu.angle_of(2, demo.radial.tree.size())) * 110.0))
	check(demo.radial.level() == 1, "tocar «Infantería» entra en su submenú")
	demo.radial._input(_touch(0, true, demo.radial.center() + Vector2.from_angle(RadialMenu.angle_of(0, 4)) * 110.0))
	check(demo.comms.sent_orders.size() == 1 and demo.comms.sent_orders[0]["kind"] == &"advance" and not demo.radial.is_open(),
		"tocar «Avanzar» emite la orden a la unidad seleccionada y cierra el menú")
	# Lo que aún no existe no aparece en el menú, y el menú trae las unidades y lo demás de la interfaz
	demo.open_orders_menu()
	var labels: Array = demo.radial.tree.map(func(e: Dictionary) -> String: return e["label"])
	var art_kids: Array = (demo.radial.tree[1]["children"] as Array).map(func(k: Dictionary) -> String: return k["label"])
	check(art_kids.size() == 2 and not art_kids.any(func(l: String) -> bool: return l.contains("Contrabater")), "el menú no muestra opciones «próximamente» (%s)" % str(art_kids))
	check(labels.has(Strings.t("wb_menu_units")) and labels.has(Strings.t("wb_menu_view")), "el menú radial incluye las unidades y la vista (%s)" % str(labels))
	demo.radial.close()

	# Pulsación larga sobre el mapa con el dedo en marcha: se abre el radial y se elige «Mantener» arrastrando
	cam.long_press_seconds = 0.1
	cam._unhandled_input(_touch(5, true, Vector2(640, 360)))
	await create_timer(0.35).timeout
	check(demo.radial.is_open(), "mantener un punto del mapa abre el menú radial bajo el dedo")
	var c0: Vector2 = demo.radial.center()
	demo.radial._input(_drag(5, c0 + Vector2.from_angle(RadialMenu.angle_of(2, demo.radial.tree.size())) * 140.0))
	var c1: Vector2 = demo.radial.center()
	var hold_pos := c1 + Vector2.from_angle(RadialMenu.angle_of(2, 7)) * 140.0
	demo.radial._input(_drag(5, hold_pos))
	demo.radial._input(_touch(5, false, hold_pos))
	check(demo.comms.sent_orders.size() == 2 and demo.comms.sent_orders[1]["kind"] == &"hold" and not demo.radial.is_open(),
		"arrastrar hacia Infantería y luego hacia «Mantener» y soltar emite la orden")

	# Objetos del campo de batalla: visibles salvo en el nivel de mapa, y la línea cortada se ve en los postes
	check(demo.props.instance_count > 600, "la demo coloca trincheras, alambradas, cráteres, baterías y postes (%d objetos)" % demo.props.instance_count)
	demo.comms.sim.run_until(maxi(demo.comms.sim.now, 1000))  # el corte de bn4 es a los 900 s
	demo._clock = float(demo.comms.sim.now)
	demo._redraw_wires()
	var ln: Dictionary = demo.comms.lines[&"bn4"]
	var seen: bool = not ln["intact"] and demo.comms.point_visible(demo.comms.hq_pos.lerp(demo.comms.units[&"bn4"]["home"], ln["break_fraction"]))
	check(not ln["intact"] and (demo._fallen_pole.get(&"bn4", -1) >= 0) == seen,
		"el poste de la rotura se ve caído solo si el corte está a la vista (corte visible: %s)" % str(seen))
	check(demo._fallen_pole.get(&"bn1", -1) < 0, "la línea intacta mantiene todos sus postes en pie")

	# Cielo: material de cielo y nubes que se pueden apagar
	check(demo.world._env.background_mode == Environment.BG_SKY and demo.world._env.sky != null, "el fondo es un cielo")
	check(is_equal_approx(float(demo.world._sky_mat.get_shader_parameter("coverage")), 0.6), "las nubes están encendidas por defecto")
	demo.world.overrides["clouds"] = false
	demo.world.set_quality(demo.world.tier)
	check(float(demo.world._sky_mat.get_shader_parameter("coverage")) == 0.0, "apagar las nubes deja el degradado liso (más barato)")
	demo.world.overrides.erase("clouds")
	demo.world.set_quality(demo.world.tier)
	check(demo.world.has_node("Border"), "hay una línea que marca el límite de la zona de operaciones")

	# El fuego que se ve sale del estado de la batalla: antes de la hora cero cae la barrera
	cam.set_level(1, 0.0)
	demo.go_front("s1", 0.0)
	demo.set_speed(1)
	var imp0: int = demo.fire.impacts
	await create_timer(3.0).timeout
	check(demo.fire.active and demo.fire.impacts > imp0 and demo.fx.spawned_total > 0 and demo.fx.visible,
		"en batalla la barrera cae sobre la trinchera alemana y deja humo (%d impactos, %d bocanadas)" % [demo.fire.impacts, demo.fx.spawned_total])
	demo.set_speed(0)
	await process_frame
	await process_frame
	var f1: int = demo.fire.impacts
	await create_timer(0.8).timeout
	check(not demo.fire.active and demo.fire.impacts == f1, "en pausa el bombardeo se detiene")
	cam.set_level(0, 0.0)
	demo.set_speed(1)
	await process_frame
	await process_frame
	check(not demo.fire.active and not demo.fx.visible, "en el nivel de mapa no hay humo ni fogonazos")
	demo.set_speed(0)
	cam.set_level(1, 0.0)

	# Barra de batallones: un toque lleva la cámara al batallón
	cam.set_level(1, 0.0)
	(demo._bar_buttons[&"bn2"] as Button).pressed.emit()
	await create_timer(1.0).timeout
	var p2: Vector2 = demo._display_pos(&"bn2")
	check(demo._selected == &"bn2" and Vector2(cam.focus.x, cam.focus.z).distance_to(p2) < 5.0,
		"tocar un batallón en la barra lo selecciona y lleva la cámara hasta él")
	await process_frame
	check(demo._view[&"bn2"]["tag"].visible and demo._view[&"bn2"]["tag"].text.contains("12th E.Yorks"), "sobre el batallón visible flota su estandarte con nombre y estado")
	check(demo._bar_buttons[&"bn2"].text.contains(Strings.t("holding")), "la barra dice el estado de cada batallón (%s)" % demo._bar_buttons[&"bn2"].text.replace("\n", " "))
	cam.set_level(3, 0.0)
	await process_frame
	check(cam.level == 3 and demo.world.crowd.visible and absf(cam.distance - 45.0) < 1.0, "el cuarto zoom baja a ras de suelo, entre los soldados")
	cam.set_level(1, 0.0)
	demo.go_front("s1", 0.0)

	# Cajones laterales
	demo.drawer.open("reports")
	check(demo.drawer.active() == "reports", "tocar «Reportes» abre su cajón")
	demo.drawer.open("unit")
	check(demo.drawer.active() == "unit" and not demo.tray.visible, "solo hay un cajón abierto a la vez")
	demo.drawer.close()

	# Niveles de zoom y presupuesto de dibujo
	cam.set_level(0, 0.0)
	await process_frame
	check(not demo.world.crowd.visible and not demo.props.visible and demo.world.terrain.is_overview(),
		"en el nivel de mapa no se dibujan soldados ni objetos y el terreno es una sola malla")
	cam.set_level(2, 0.0)
	await process_frame
	check(demo.world.crowd.visible and demo.props.visible and not demo.world.terrain.is_overview() and demo.world.terrain.lod0_range <= 180.0, "en escaramuza se dibujan soldados y el terreno detallado se acota (%.0f m)" % demo.world.terrain.lod0_range)
	cam.set_level(1, 0.0)

	# Editor de rutas: se abre desde el plan, el trazo entra en el plan y se dibuja
	demo.open_route_editor()
	await process_frame
	check(demo.route_editor.visible and demo.route_editor.unit != &"", "«Trazar rutas» abre el editor con un batallón elegido")
	var pts: Array[Vector2] = [Vector2(1200, 300), Vector2(1250, 320)]
	demo.comms.command(&"plan_route", {"unit": &"bn5", "points": pts})
	demo.route_editor.changed.emit()
	await process_frame
	check(demo.battle.plan["routes"].has(&"bn5") and demo._route_mesh.mesh != null and demo._route_mesh.mesh.get_surface_count() > 0, "la ruta trazada entra en el plan y se dibuja en el mapa")
	demo.route_editor.close()
	check(not demo.route_editor.visible and demo.drawer._active == "plan", "«Listo» cierra el editor y vuelve al plan")
	demo.drawer.close()
	demo.comms.command(&"plan_route", {"unit": &"bn5", "points": []})
	cam.set_level(1, 0.0)
	await process_frame

	# Frentes y vista general (sin animación)
	demo.go_front("s2", 0.0)
	check(cam.focus.distance_to(Vector3(1745, cam.focus.y, -1625)) < 1.0 and absf(cam.distance - 600.0) < 1.0, "«Sector 2» lleva la cámara a su frente")
	demo.go_overview(0.0)
	check(absf(cam.distance - 4300.0) < 1.0, "«Vista general» aleja la cámara hasta ver todo el mapa")

	# Selección por toque en el mapa: se proyecta la posición de la unidad a pantalla y se toca ahí
	demo.go_front("s1", 0.0)
	await process_frame
	demo.select_unit(&"bn2")
	var p1: Vector2 = demo._display_pos(&"bn1")
	var screen := cam.camera.unproject_position(Vector3(p1.x, demo.world.ground_y(p1.x, p1.y), p1.y))
	demo.handle_tap(screen)
	check(demo._selected == &"bn1", "tocar el mapa sobre una unidad la selecciona (%s)" % str(screen))
	demo.select_unit(&"bn2")
	var far_p := Vector2(200, 700)
	var far_screen := cam.camera.unproject_position(Vector3(far_p.x, demo.world.ground_y(far_p.x, far_p.y), far_p.y))
	demo.handle_tap(far_screen)
	check(demo._selected == &"bn2", "tocar terreno vacío no cambia la selección")

	# Capa estratégica: un toque cerca de un frente vuela hacia él
	demo.go_overview(0.0)
	await process_frame
	var s2c := Fronts.center_of(Fronts.get_front("s2"))
	var s2_screen := cam.camera.unproject_position(Vector3(s2c.x, demo.world.ground_y(s2c.x, s2c.y), s2c.y))
	demo.handle_tap(s2_screen)
	check(cam.is_flying(), "en la vista general, tocar un frente inicia el vuelo hacia él")
	await create_timer(1.3).timeout
	check(absf(cam.distance - 600.0) < 30.0, "el vuelo termina cerca de la distancia del frente (%.0f m)" % cam.distance)

	# Idioma
	demo._toggle_lang()
	check(Strings.lang == "en" and demo.radial.tree[2]["label"] == "Infantry", "cambiar de idioma retraduce el menú radial")
	demo._toggle_lang()

	# El tiempo corre al ritmo elegido (60x: ~60 s de juego por segundo real)
	demo.set_speed(3)
	var t0: int = demo.comms.sim.now
	demo._clock = float(t0)
	await create_timer(1.0).timeout
	var advanced: int = demo.comms.sim.now - t0
	check(advanced >= 30 and advanced <= 90, "a 60x el tiempo avanza ~60 s por segundo real (%d s)" % advanced)
	# La bandeja recibe y agrupa los informes rutinarios (el primero sale a los 300 s)
	demo.set_speed(0)
	var t700 := maxi(demo.comms.sim.now, 700)
	demo.comms.sim.run_until(t700)
	demo._clock = float(t700)
	await process_frame
	demo.tray.refresh(true)
	await process_frame
	var rows := ReportTray.group(demo.comms.inbox)
	var routine_rows := rows.filter(func(r: Dictionary) -> bool: return r["type"] == "routine")
	var singles := rows.size() - routine_rows.size()
	check(routine_rows.size() == 12 and rows.size() < demo.comms.inbox.size(),
		"con el tiempo pasado los rutinarios de los doce batallones se agrupan en 12 filas (%d reportes -> %d filas, %d importantes)" % [demo.comms.inbox.size(), rows.size(), singles])
	var texts_ok := true
	for r: Dictionary in demo.comms.inbox:
		if ReportTray.report_text(demo.comms, r).contains(String(r["kind"]) + "\n"):
			texts_ok = false
	check(texts_ok, "todos los reportes tienen texto")

	# «Saltar» corre hasta la primera novedad (aquí, el 1st Bn que sale antes a las 07:15)
	var mine_btn: Button = null
	for w: Button in demo._plan_widgets:
		if w.has_meta("mine") and int(w.get_meta("mine")) == Battle.MINE_CHOICES[1]:
			mine_btn = w
	mine_btn.pressed.emit()
	check(int(demo.battle.plan["mine"]) == Battle.MINE_CHOICES[1], "el plan permite elegir la hora de la mina (07:28)")
	demo.set_speed(4)
	var waited := 0.0
	while demo._speed == 4 and waited < 20.0:
		await process_frame
		waited += 0.016
	check(demo._speed == 2 and demo.comms.sim.now >= Battle.LIE_OUT_AT, "«Saltar» corre hasta la primera novedad y baja a 10x (%s)" % Strings.clock(demo.comms.sim.now))
	demo.set_speed(0)

	# La hora cero: aviso, plan bloqueado, y la batalla deja cuerpos (solo se dibujan los que se ven)
	demo.death_rate = 4000.0
	var alive0: Dictionary = demo._shown_alive.duplicate()
	var bodies0: int = demo.bodies.body_count() - demo.messengers.bodies_added + demo.dying.active_count()  # los de la barrera de antes (los que aún caían se cuentan en alive0)
	demo.comms.sim.run_until(Battle.ZERO_HOUR + 1800)
	demo._clock = float(demo.comms.sim.now)
	for k in 12:
		await process_frame
	check(demo.battle.started and demo._was_started and demo._toast.visible, "a la hora cero suenan los silbatos y se avisa")
	check(demo.battle.mine_done and demo.has_node("MineCrater"), "la mina estalla y deja su cráter de tiza")
	check(lift_btn.disabled and lie_btn.disabled and demo._plan_locked.visible, "pasada la hora cero el plan queda bloqueado")
	check(demo._inbox_seen == demo.comms.inbox.size(), "cada informe nuevo se revisa por si hay que avisar")
	demo.set_speed(3)
	demo.comms.inbox.append({"kind": &"pinned", "unit": &"bn1", "received_at": demo.comms.sim.now, "observed_at": demo.comms.sim.now,
		"channel": &"wire", "status": &"pinned", "strength": 500, "extra": {}, "pos": Vector2(1000, 200), "report_id": 99999, "updates_belief": false})
	await process_frame
	check(demo._speed == 2 and demo._toast.visible and demo._toast.text.contains(Strings.t("r_pinned")),
		"una noticia grave a 60x se avisa en pantalla y frena el tiempo a 10x")
	demo.set_speed(0)
	check(demo.audio.played > 0, "la batalla suena (%d sonidos)" % demo.audio.played)
	var shown_ok := true
	var expected_bodies := 0
	for id in demo._shown_alive:
		var want: int = int(demo.comms.units[id]["strength"]) / demo.world.crowd.men_per_soldier
		if absf(float(demo._shown_alive[id]) - want) > 0.01:
			shown_ok = false
		expected_bodies += int(ceil(alive0[id])) - int(ceil(demo._shown_alive[id]))
	check(shown_ok and expected_bodies > 0, "los soldados dibujados siguen las bajas de la sim (%d caídos)" % expected_bodies)
	var from_battle: int = demo.bodies.body_count() - demo.messengers.bodies_added - bodies0
	check(from_battle + demo.dying.active_count() == expected_bodies, "cada soldado caído deja un cuerpo, o agoniza todavía (%d + %d de %d; más %d corredores caídos)" % [from_battle, demo.dying.active_count(), expected_bodies, demo.messengers.bodies_added])
	var in_view := 0
	for b: Dictionary in demo.bodies._order:
		if demo.comms.point_visible(b["pos"]):
			in_view += 1
	check(demo.bodies.drawn_count() == in_view, "solo se dibujan los cuerpos a la vista (%d de %d)" % [demo.bodies.drawn_count(), demo.bodies.body_count()])
	var far_body := Vector2(2700, 900)  # lejos de los dos puestos de observación
	demo.bodies.add_body(&"british", far_body, 0.0)
	demo.bodies.flush()
	check(not demo.comms.point_visible(far_body) and demo.bodies.drawn_count() == in_view, "un cuerpo fuera de la vista de los observadores no se dibuja")
	check(String(demo._view[&"g1"]["label"].text).contains(Strings.t("enemy_est")), "del enemigo solo se muestra una estimación")

	# Fin del día: resultado, consejos de guerra y estado del cuerpo
	demo.comms.sim.run_until(Battle.DAY_END + 10)
	demo._clock = float(demo.comms.sim.now)
	await process_frame
	await process_frame
	var es: EndScreen = demo.end_screen
	check(demo.battle.ended and es.visible and es.phase == "result" and demo._speed == 0, "al terminar el día se pausa y sale el resultado (%s)" % str(demo.battle.result.get("rating")))
	es._show_phase("truth")
	var truth := "\n".join(es.truth_lines())
	check(es.phase == "truth" and truth.contains("06:15") and (truth.contains(Strings.t("aa_never")) or truth.contains(Strings.t("aa_seen"))),
		"«Lo que de verdad pasó» muestra la línea cortada a las 06:15 y si se supo")
	if not es.cases.is_empty():
		es._show_phase("case")
		for k in es.cases.size():
			es.verdict(Discipline.VERDICTS[k % 3])
	else:
		es._show_phase("final")
	check(es.phase == "final" and int(es.state["executed"]) + int(es.state["punished"]) + int(es.state["absolved"]) == es.cases.size(),
		"cada acusado recibe su veredicto y se ve cómo queda el cuerpo (%d casos)" % es.cases.size())

	print("\n%s" % ("TODO OK" if _failed == 0 else "FALLARON %d" % _failed))
	_done = true
	quit(1 if _failed > 0 else 0)
