extends SceneTree
## Prueba de humo de la demo completa, sin pantalla: arma el mundo y maneja la interfaz como lo
## haría un dedo (menú, selección por toque, vuelo entre frentes, vista general).
##   godot --headless --path . --script res://tests/ui_smoke.gd

var _failed := 0
var _done := false


func _initialize() -> void:
	_run()


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		_failed += 1


func _run() -> void:
	var demo: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	var cam: RtsCamera = demo.world.camera
	check(demo.comms.units.size() == 2 and cam != null, "la demo arma el mundo y las unidades")

	# Menú: abrir categoría, ejecutar una orden, el menú se cierra
	demo.open_category("inf")
	check(demo._menu_panel.visible, "tocar «Infantería» abre su panel")
	var advance := {}
	for c: Dictionary in OrderMenu.categories():
		for it: Dictionary in c["items"]:
			if it["id"] == "advance":
				advance = it
	demo.select_unit(&"bn1")
	check(demo.perform_item(advance) and demo.comms.sent_orders.size() == 1, "«Avanzar» desde el menú emite la orden")
	check(not demo._menu_panel.visible, "tras dar la orden el menú se cierra")
	demo.open_category("art")
	var barrage := {}
	for c: Dictionary in OrderMenu.categories():
		for it: Dictionary in c["items"]:
			if it["id"] == "barrage":
				barrage = it
	check(not demo.perform_item(barrage) and demo._menu_panel.visible, "un elemento «próximamente» no cierra el menú ni ordena")
	demo.open_category("")

	# Frentes y vista general (sin animación)
	demo.go_front("s2", 0.0)
	check(cam.focus.distance_to(Vector3(1850, cam.focus.y, -520)) < 1.0 and absf(cam.distance - 700.0) < 1.0, "«Sector 2» lleva la cámara a su frente")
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
	check(absf(cam.distance - 700.0) < 30.0, "el vuelo termina cerca de la distancia del frente (%.0f m)" % cam.distance)

	# Idioma
	demo._toggle_lang()
	check(Strings.lang == "en" and (demo._cat_buttons["inf"] as Button).text == "Infantry", "cambiar de idioma retraduce menú y botones")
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
	demo.comms.sim.run_until(700)
	demo._clock = 700.0
	await process_frame
	demo.tray.refresh(true)
	await process_frame
	var rows := ReportTray.group(demo.comms.inbox)
	var routine_rows := rows.filter(func(r: Dictionary) -> bool: return r["type"] == "routine")
	var singles := rows.size() - routine_rows.size()
	check(routine_rows.size() == 2 and rows.size() < demo.comms.inbox.size(),
		"tras 700 s los rutinarios de las dos unidades se agrupan en 2 filas (%d reportes -> %d filas, %d importantes)" % [demo.comms.inbox.size(), rows.size(), singles])

	print("\n%s" % ("TODO OK" if _failed == 0 else "FALLARON %d" % _failed))
	_done = true
	quit(1 if _failed > 0 else 0)
