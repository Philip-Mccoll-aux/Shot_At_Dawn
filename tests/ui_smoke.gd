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
	check(demo.comms.units.size() == 2 and cam != null, "la demo arma el mundo y las unidades")

	# Menú radial (modo toque): Infantería -> Avanzar
	demo.select_unit(&"bn1")
	demo.open_orders_menu()
	check(demo.radial.is_open() and demo.radial.level() == 0, "«Órdenes» abre el menú radial con las categorías")
	var rc: Vector2 = demo.radial.center()
	demo.radial._input(_touch(0, true, rc + Vector2.from_angle(RadialMenu.angle_of(2, 5)) * 110.0))
	check(demo.radial.level() == 1, "tocar «Infantería» entra en su submenú")
	demo.radial._input(_touch(0, true, demo.radial.center() + Vector2.from_angle(RadialMenu.angle_of(0, 3)) * 110.0))
	check(demo.comms.sent_orders.size() == 1 and demo.comms.sent_orders[0]["kind"] == &"advance" and not demo.radial.is_open(),
		"tocar «Avanzar» emite la orden a la unidad seleccionada y cierra el menú")
	# Una opción «próximamente» no ordena
	demo.open_orders_menu()
	demo.radial.enter(1)
	demo.radial._input(_touch(0, true, demo.radial.center() + Vector2(0, -110)))
	check(demo.comms.sent_orders.size() == 1 and demo.radial.is_open(), "una opción «próximamente» no ordena ni cierra el menú")
	demo.radial.close()

	# Pulsación larga sobre el mapa con el dedo en marcha: se abre el radial y se elige «Mantener» arrastrando
	cam.long_press_seconds = 0.1
	cam._unhandled_input(_touch(5, true, Vector2(640, 360)))
	await create_timer(0.35).timeout
	check(demo.radial.is_open(), "mantener un punto del mapa abre el menú radial bajo el dedo")
	var c0: Vector2 = demo.radial.center()
	demo.radial._input(_drag(5, c0 + Vector2.from_angle(RadialMenu.angle_of(2, 5)) * 140.0))
	var c1: Vector2 = demo.radial.center()
	var hold_pos := c1 + Vector2.from_angle(RadialMenu.angle_of(1, 3)) * 140.0
	demo.radial._input(_drag(5, hold_pos))
	demo.radial._input(_touch(5, false, hold_pos))
	check(demo.comms.sent_orders.size() == 2 and demo.comms.sent_orders[1]["kind"] == &"hold" and not demo.radial.is_open(),
		"arrastrar hacia Infantería y luego hacia «Mantener» y soltar emite la orden")

	# Objetos del campo de batalla: visibles salvo en el nivel de mapa, y la línea cortada se ve en los postes
	check(demo.props.instance_count > 600, "la demo coloca trincheras, alambradas, cráteres, baterías y postes (%d objetos)" % demo.props.instance_count)
	demo.comms.sim.run_until(maxi(demo.comms.sim.now, 1000))  # el corte de bn2 es a los 900 s
	demo._clock = float(demo.comms.sim.now)
	demo._redraw_wires()
	var ln: Dictionary = demo.comms.lines[&"bn2"]
	var seen: bool = not ln["intact"] and demo.comms.hq_pos.distance_to(demo.comms.hq_pos.lerp(demo.comms.units[&"bn2"]["home"], ln["break_fraction"])) <= Comms.VISION_RADIUS
	check(not ln["intact"] and (demo._fallen_pole.get(&"bn2", -1) >= 0) == seen,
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

	# Los soldados caen de a poco y dejan cuerpos; solo se dibujan los que el jugador puede ver
	demo.death_rate = 2000.0
	var t_hits := maxi(demo.comms.sim.now, 3100)  # bn2 pierde 200 hombres a los 2400 s y bn1 60 a los 3000 s
	demo.comms.sim.run_until(t_hits)
	demo._clock = float(t_hits)
	for k in 12:
		await process_frame
	var expected_bodies: int = (200 + 60) / demo.world.crowd.men_per_soldier
	check(demo.bodies.body_count() == expected_bodies, "las bajas de la sim dejan un cuerpo por soldado caído (%d de %d)" % [demo.bodies.body_count(), expected_bodies])
	var in_view := 0
	for b: Dictionary in demo.bodies._order:
		if demo.comms.hq_pos.distance_to(b["pos"]) <= Comms.VISION_RADIUS:
			in_view += 1
	check(demo.bodies.drawn_count() == in_view and in_view < expected_bodies,
		"solo se dibujan los cuerpos a la vista (%d de %d): la unidad que el jugador no ve no delata su suerte" % [demo.bodies.drawn_count(), expected_bodies])
	check(demo.bodies.drawn_count() <= 60 / demo.world.crowd.men_per_soldier, "ningún cuerpo de la unidad que cayó fuera de la vista se dibuja")

	# Bombardeo de ambiente: solo corre en batalla y escaramuza y con el tiempo en marcha
	cam.set_level(1, 0.0)
	demo._speed = 1
	var fired0: int = demo.ambient.fired
	await create_timer(3.0).timeout
	check(demo.ambient.active and demo.ambient.fired > fired0 and demo.fx.spawned_total > 0 and demo.fx.visible,
		"en batalla las baterías disparan y dejan humo (%d disparos, %d bocanadas)" % [demo.ambient.fired, demo.fx.spawned_total])
	demo._speed = 0
	await process_frame
	await process_frame
	var f1: int = demo.ambient.fired
	await create_timer(0.8).timeout
	check(not demo.ambient.active and demo.ambient.fired == f1, "en pausa el bombardeo se detiene")
	cam.set_level(0, 0.0)
	demo._speed = 1
	await process_frame
	await process_frame
	check(not demo.ambient.active and not demo.fx.visible, "en el nivel de mapa no hay humo ni fogonazos")
	cam.set_level(1, 0.0)
	demo._speed = 1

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

	# Frentes y vista general (sin animación)
	demo.go_front("s2", 0.0)
	check(cam.focus.distance_to(Vector3(1850, cam.focus.y, -520)) < 1.0 and absf(cam.distance - 600.0) < 1.0, "«Sector 2» lleva la cámara a su frente")
	demo.go_overview(0.0)
	check(absf(cam.distance - 3300.0) < 1.0, "«Vista general» aleja la cámara hasta ver todo el mapa")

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
	demo._speed = 3
	var t0: int = demo.comms.sim.now
	demo._clock = float(t0)
	await create_timer(1.0).timeout
	var advanced: int = demo.comms.sim.now - t0
	check(advanced >= 30 and advanced <= 90, "a 60x el tiempo avanza ~60 s por segundo real (%d s)" % advanced)
	# La bandeja recibe y agrupa los informes rutinarios (el primero sale a los 300 s)
	demo._speed = 0
	var t700 := maxi(demo.comms.sim.now, 700)
	demo.comms.sim.run_until(t700)
	demo._clock = float(t700)
	await process_frame
	demo.tray.refresh(true)
	await process_frame
	var rows := ReportTray.group(demo.comms.inbox)
	var routine_rows := rows.filter(func(r: Dictionary) -> bool: return r["type"] == "routine")
	var singles := rows.size() - routine_rows.size()
	check(routine_rows.size() == 2 and rows.size() < demo.comms.inbox.size(),
		"con el tiempo pasado los rutinarios de las dos unidades se agrupan en 2 filas (%d reportes -> %d filas, %d importantes)" % [demo.comms.inbox.size(), rows.size(), singles])

	print("\n%s" % ("TODO OK" if _failed == 0 else "FALLARON %d" % _failed))
	_done = true
	quit(1 if _failed > 0 else 0)
