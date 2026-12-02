class_name UiTests
extends RefCounted
## Pruebas de la interfaz que no necesitan pantalla: datos del menú y de los frentes, agrupación de
## reportes, joystick, cámara (toque, vuelo, límites) y traducciones completas.

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run(tree: SceneTree) -> int:
	test_strings()
	test_menu_data()
	test_menu_perform()
	test_fronts()
	test_route_editor()
	test_report_grouping()
	test_joystick()
	test_camera(tree)
	test_radial()
	test_drawer()
	test_budgets()
	completed = true
	return failed


func test_strings() -> void:
	var es: Dictionary = Strings.T["es"]
	var en: Dictionary = Strings.T["en"]
	var missing: Array[String] = []
	for k in es:
		if not en.has(k):
			missing.append("en:" + k)
	for k in en:
		if not es.has(k):
			missing.append("es:" + k)
	check(missing.is_empty(), "todas las cadenas existen en español e inglés %s" % (str(missing) if not missing.is_empty() else ""))
	check(Strings.t("o_advance") != "o_advance" and Strings.t("r_ack") != "r_ack", "las cadenas de órdenes y reportes están traducidas")


func test_menu_data() -> void:
	var cats := OrderMenu.categories()
	var ids: Array = cats.map(func(c: Dictionary) -> String: return c["id"])
	check(ids == ["comm", "art", "inf", "log", "disc"], "las cinco categorías del diseño, en orden (%s)" % str(ids))
	var seen := {}
	var bad: Array[String] = []
	for c: Dictionary in cats:
		if not (c["label"].has("es") and c["label"].has("en")):
			bad.append("categoría " + c["id"])
		for it: Dictionary in c["items"]:
			if seen.has(it["id"]):
				bad.append("id repetido " + it["id"])
			seen[it["id"]] = true
			if not (it["label"].has("es") and it["label"].has("en")):
				bad.append("sin traducir " + it["id"])
			if it.get("enabled", false):
				if not it.has("action") or not (it["action"]["command"] in OrderMenu.KNOWN_COMMANDS):
					bad.append("acción inválida " + it["id"])
			elif not (it.has("soon") and it["soon"].has("es") and it["soon"].has("en")):
				bad.append("sin aviso 'próximamente' " + it["id"])
	check(bad.is_empty(), "datos del menú válidos %s" % (str(bad) if not bad.is_empty() else ""))


func test_menu_perform() -> void:
	var comms := DemoScenario.build(1, false)
	var item := {}
	var disabled := {}
	for c: Dictionary in OrderMenu.categories():
		for it: Dictionary in c["items"]:
			if it["id"] == "advance":
				item = it
			if it["id"] == "counter":
				disabled = it
	check(OrderMenu.perform(item, &"bn1", &"wire", comms) and comms.sent_orders.size() == 1,
		"«Avanzar» del menú emite una orden")
	check(comms.sent_orders[0]["kind"] == &"advance" and comms.sent_orders[0]["channel"] == &"wire",
		"la orden lleva la acción y el canal elegidos")
	check(not OrderMenu.perform(disabled, &"bn1", &"wire", comms) and comms.sent_orders.size() == 1,
		"un elemento «próximamente» no hace nada")
	var items := {}
	for c: Dictionary in OrderMenu.categories():
		for it: Dictionary in c["items"]:
			items[it["id"]] = it
	check(OrderMenu.needs_point(items["advance_here"]) and not OrderMenu.perform(items["advance_here"], &"bn1", &"wire", comms)
		and comms.sent_orders.size() == 1, "«Avanzar aquí» sin un punto del mapa no hace nada")
	check(OrderMenu.perform(items["advance_here"], &"bn1", &"runner", comms, {"point": Vector2(1100, 210)})
		and comms.sent_orders[-1]["kind"] == &"advance_to", "«Avanzar aquí» con un punto emite la orden con destino")
	# Artillería: las órdenes llegan a la batalla por sector
	var b := DemoScenario.build_battle(7)
	b.sim.run_until(1000)
	var shells: int = b.sectors[&"s2"]["shells"]
	check(OrderMenu.perform(items["fire_mission"], &"bn1", &"wire", b.comms, {"sector": &"s2"}), "«Misión de fuego» se acepta con un sector")
	b.sim.run_until(1001)
	check(int(b.sectors[&"s2"]["shells"]) == shells - 1, "la misión de fuego gasta una de las del sector pedido")
	check(OrderMenu.perform(items["lift"], &"bn1", &"wire", b.comms, {}), "«Levantar barrera» sin punto usa el sector de la unidad")
	b.sim.run_until(1100)
	check(not b.barrage_active(&"s1") and b.barrage_active(&"s2"), "levantar la barrera solo afecta a su sector")
	var tree := RadialMenu.build_tree(false)
	var here_disabled := false
	for ch: Dictionary in tree[2]["children"]:
		if ch["item"]["id"] == "advance_here":
			here_disabled = not ch.get("enabled", true)
	check(here_disabled, "sin punto del mapa, «Avanzar aquí» aparece desactivado en el menú radial")
	_test_end_screen()


func _test_end_screen() -> void:
	var es := EndScreen.new()
	var res := {"why": &"day_end", "rating": &"partial", "taken": 1, "sectors": 2, "british_start": 2400,
		"british_losses": 1300, "loss_ratio": 0.54, "german_losses": 400, "detained": 13, "friendly_fire": 20}
	es.show_result(res, ["1st Bn", "2nd Bn"], 3)
	var n := Discipline.cases(13, ["1st Bn", "2nd Bn"], 3).size()
	check(es.visible and es.phase == "result" and n >= 2 and es.cases.size() == n, "fin del día: resultado y los casos del consejo de guerra (%d)" % n)
	es._show_phase("case")
	es.verdict(&"execute")
	check(es.phase == "case" and es.case_index == 1 and int(es.state["executed"]) == 1, "consejo de guerra: el veredicto pasa al caso siguiente")
	while es.phase == "case":
		es.verdict(&"absolve")
	check(es.phase == "final" and int(es.state["absolved"]) == n - 1, "consejo de guerra: tras el último caso, el estado del cuerpo")
	es.verdict(&"execute")
	check(int(es.state["executed"]) == 1, "fuera de un caso, un veredicto no hace nada")
	var fired := [false]
	es.restart_requested.connect(func() -> void: fired[0] = true)
	(es._buttons.get_child(es._buttons.get_child_count() - 1) as Button).pressed.emit()
	check(fired[0], "el botón final pide empezar de nuevo")
	es.free()


func test_fronts() -> void:
	var fronts := Fronts.all()
	var ok := fronts.size() >= 3
	for f: Dictionary in fronts:
		var c := Fronts.center_of(f)
		if not DemoScenario.WORLD_RECT.has_point(c) or not (f["name"].has("es") and f["name"].has("en")):
			ok = false
	check(ok, "frentes con nombre en dos idiomas y dentro del mapa (%d)" % fronts.size())
	var o := Fronts.overview()
	check(o["distance"] > 1400.0, "la vista general está por encima del umbral estratégico")
	check(Fronts.nearest(Vector2(1700, -1650))["id"] == "s2" and Fronts.nearest(Vector2(0, 20))["id"] == "hq",
		"el frente más cercano a un punto se elige bien")


func test_report_grouping() -> void:
	var inbox: Array = []
	var mk := func(kind: StringName, unit: StringName) -> Dictionary:
		return {"kind": kind, "unit": unit, "extra": {}}
	inbox.append(mk.call(&"sitrep", &"bn1"))
	inbox.append(mk.call(&"sitrep", &"bn1"))
	inbox.append(mk.call(&"sitrep", &"bn2"))
	inbox.append(mk.call(&"ack", &"bn1"))
	inbox.append(mk.call(&"sitrep", &"bn2"))
	inbox.append(mk.call(&"sitrep", &"bn1"))
	inbox.append(mk.call(&"casualties", &"bn2"))
	var rows := ReportTray.group(inbox)
	check(rows.size() == 4, "7 reportes se muestran en 4 filas (%d)" % rows.size())
	check(rows[0]["type"] == "single" and rows[0]["report"]["kind"] == &"casualties", "el más reciente va primero")
	check(rows[1]["type"] == "routine" and rows[1]["unit"] == &"bn1" and rows[1]["count"] == 3, "rutinarios de bn1 agrupados (×3)")
	check(rows[2]["type"] == "routine" and rows[2]["unit"] == &"bn2" and rows[2]["count"] == 2, "rutinarios de bn2 agrupados (×2)")
	check(rows[3]["type"] == "single" and rows[3]["report"]["kind"] == &"ack", "los importantes nunca se agrupan")
	check(ReportTray.important_count(inbox) == 2, "solo cuentan como nuevos los reportes importantes")


func _touch(index: int, pressed: bool, pos: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = pos
	return e


func _drag(index: int, pos: Vector2, rel: Vector2 = Vector2.ZERO) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	return e


func test_joystick() -> void:
	var j := VirtualJoystick.new()
	j.size = Vector2(170, 170)
	var c := j.size * 0.5
	j._gui_input(_touch(0, true, c + Vector2(70, 0)))
	check(j.value.is_equal_approx(Vector2(1, 0)), "empujar a la derecha da (1, 0)")
	j._gui_input(_drag(0, c + Vector2(0, -35)))
	check(absf(j.value.x) < 0.01 and absf(j.value.y + 0.5) < 0.01, "arriba a mitad de recorrido da (0, -0,5): adelante")
	j._gui_input(_drag(0, c + Vector2(500, 0)))
	check(is_equal_approx(j.value.length(), 1.0), "más allá del borde se limita a 1")
	j._gui_input(_drag(0, c + Vector2(4, 3)))
	check(j.value == Vector2.ZERO, "la zona muerta evita el temblor")
	j._gui_input(_touch(1, true, c + Vector2(60, 0)))
	j._gui_input(_drag(1, c + Vector2(60, 0)))
	check(j.value == Vector2.ZERO, "un segundo dedo no lo mueve")
	j._gui_input(_touch(0, true, c))
	j._gui_input(_drag(0, c + Vector2(60, 0)))
	j._gui_input(_touch(0, false, c + Vector2(60, 0)))
	check(j.value == Vector2.ZERO, "al soltar vuelve a cero")
	j.free()


func test_camera(tree: SceneTree) -> void:
	var cam := RtsCamera.new()
	cam.height_fn = func(_x: float, _z: float) -> float: return 60.0
	tree.root.add_child(cam)
	var taps: Array[Vector2] = []
	var longs: Array = []
	cam.tapped.connect(func(p: Vector2) -> void: taps.append(p))
	cam.long_pressed.connect(func(p: Vector2, f: int) -> void: longs.append([p, f]))
	# --- toque, arrastre, dos dedos
	cam._unhandled_input(_touch(0, true, Vector2(300, 300)))
	cam._unhandled_input(_touch(0, false, Vector2(300, 300)))
	check(taps.size() == 1 and taps[0] == Vector2(300, 300), "un toque corto emite `tapped`")
	cam._unhandled_input(_touch(0, true, Vector2(300, 300)))
	cam._unhandled_input(_drag(0, Vector2(360, 300), Vector2(60, 0)))
	cam._unhandled_input(_touch(0, false, Vector2(360, 300)))
	check(taps.size() == 1, "arrastrar no cuenta como toque")
	cam._unhandled_input(_touch(0, true, Vector2(300, 300)))
	cam._unhandled_input(_touch(1, true, Vector2(500, 300)))
	cam._unhandled_input(_touch(1, false, Vector2(500, 300)))
	cam._unhandled_input(_touch(0, false, Vector2(300, 300)))
	check(taps.size() == 1, "con dos dedos no hay toque")
	# --- pulsación larga
	var t0 := Time.get_ticks_msec()
	cam._unhandled_input(_touch(7, true, Vector2(640, 360)))
	cam._check_long_press(t0 + 100)
	check(longs.is_empty(), "una pulsación de 0,1 s todavía no es larga")
	cam._check_long_press(t0 + 1000)
	check(longs.size() == 1 and longs[0][0] == Vector2(640, 360) and longs[0][1] == 7, "mantener el dedo quieto emite `long_pressed` con su posición e índice")
	cam._check_long_press(t0 + 2000)
	check(longs.size() == 1, "la pulsación larga se emite una sola vez")
	var f0 := cam.focus
	cam._unhandled_input(_drag(7, Vector2(700, 360), Vector2(60, 0)))
	cam._unhandled_input(_touch(7, false, Vector2(700, 360)))
	check(cam.focus == f0 and taps.size() == 1, "tras la pulsación larga el dedo ya no mueve la cámara ni cuenta como toque")
	cam._unhandled_input(_touch(8, true, Vector2(100, 100)))
	cam._unhandled_input(_drag(8, Vector2(160, 100), Vector2(60, 0)))
	cam._check_long_press(Time.get_ticks_msec() + 2000)
	cam._unhandled_input(_touch(8, false, Vector2(160, 100)))
	check(longs.size() == 1, "mover el dedo cancela la pulsación larga")
	# --- niveles de zoom
	cam.set_level(0, 0.0)
	check(cam.level == 0 and absf(cam.distance - 4300.0) < 0.01 and absf(rad_to_deg(cam.pitch) - 62.0) < 0.01, "nivel 0 (mapa): 4300 m, 62°")
	cam.step_level(1, 0.0)
	check(cam.level == 1 and absf(cam.distance - 600.0) < 0.01, "acercar: pasa al nivel de batalla (600 m)")
	cam.step_level(1, 0.0)
	check(cam.level == 2 and absf(cam.distance - 140.0) < 0.01, "acercar otra vez: escaramuza (140 m)")
	cam.step_level(1, 0.0)
	check(cam.level == 3 and absf(cam.distance - 45.0) < 0.01, "acercar otra vez: a ras de suelo (45 m)")
	cam.step_level(1, 0.0)
	check(cam.level == 3, "no se acerca más allá del último nivel")
	cam.set_level(0, 0.0)
	cam.step_level(-1, 0.0)
	check(cam.level == 0, "no se aleja más allá del mapa")
	var changes: Array[int] = []
	cam.level_changed.connect(func(l: int) -> void: changes.append(l))
	cam.set_level(1, 0.0)
	cam.set_level(1, 0.0)
	check(changes == [1], "level_changed se emite solo cuando el nivel cambia")
	# pellizco: al soltar se ajusta al nivel más cercano
	cam.set_level(1, 0.0)
	cam._unhandled_input(_touch(0, true, Vector2(300, 300)))
	cam._unhandled_input(_touch(1, true, Vector2(500, 300)))
	cam._unhandled_input(_drag(0, Vector2(0, 300), Vector2(-300, 0)))
	check(cam.distance < 600.0 and cam.distance > 100.0, "separar los dedos acerca en vivo (%.0f m)" % cam.distance)
	cam._unhandled_input(_touch(0, false, Vector2(0, 300)))
	cam._unhandled_input(_touch(1, false, Vector2(500, 300)))
	check(cam.level == 2, "al soltar el pellizco se ajusta al nivel más cercano (escaramuza)")
	cam.set_level(1, 0.0)
	# rueda: un paso por vuelta
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	cam._unhandled_input(wheel)
	check(cam.level == 2, "una vuelta de rueda hacia arriba acerca un nivel")
	# --- vuelo exacto y límites
	cam.fly_to(Vector2(1850, -520), 700.0, 42.0, 0.0)
	check(cam.focus.distance_to(Vector3(1850, 60, -520)) < 0.01 and absf(cam.distance - 700.0) < 0.01 and absf(rad_to_deg(cam.pitch) - 42.0) < 0.01,
		"fly_to sin animación llega exacto")
	cam.fly_to(Vector2(99999, 99999), 999999.0, 5.0, 0.0)
	check(cam.distance == cam.max_distance() and absf(rad_to_deg(cam.pitch) - RtsCamera.MIN_PITCH) < 0.01 and cam.focus.x <= cam.bounds.end.x,
		"el vuelo respeta distancia máxima, inclinación mínima y los bordes del mapa")
	cam.focus_on(Vector2(800, 0), 140.0)
	var far_close := cam.camera.far
	cam.focus_on(Vector2(800, 0), 4300.0)
	check(cam.camera.far > far_close and cam.camera.far >= 4300.0 * 1.7, "el horizonte crece con el zoom lejano")
	# --- joystick
	cam.set_level(1, 0.0)
	cam.focus_on(Vector2(800, 0), 600.0)
	cam._pan(Vector2(0, -100))
	check(absf(cam.focus.z + 100.0) < 0.01 and absf(cam.focus.x - 800.0) < 0.01, "empujar adelante mueve la cámara 100 m hacia delante")
	cam.queue_free()


func test_radial() -> void:
	check(RadialMenu.sector_for(Vector2(0, -100), 5) == 0, "radial: arriba es la primera entrada")
	check(RadialMenu.sector_for(Vector2.from_angle(RadialMenu.angle_of(1, 5)) * 100.0, 5) == 1 \
		and RadialMenu.sector_for(Vector2.from_angle(RadialMenu.angle_of(2, 5)) * 100.0, 5) == 2 \
		and RadialMenu.sector_for(Vector2.from_angle(RadialMenu.angle_of(4, 5)) * 100.0, 5) == 4, "radial: las entradas siguen en sentido horario")
	check(RadialMenu.sector_for(Vector2(10, 10), 5) == -1, "radial: la zona central no es ninguna entrada")
	var ok := true
	for n in [2, 3, 4, 5, 6]:
		for i in n:
			if RadialMenu.sector_for(Vector2.from_angle(RadialMenu.angle_of(i, n)) * 100.0, n) != i:
				ok = false
	check(ok, "radial: cada entrada se encuentra apuntando a su ángulo (2 a 6 entradas)")

	var tree := RadialMenu.build_tree()
	check(tree.size() == 5 and tree[2]["label"] == OrderMenu.label(OrderMenu.categories()[2]) and tree[2]["children"].size() == 7,
		"radial: el árbol sale de los datos del menú (5 categorías, 7 órdenes de infantería)")

	# Gesto continuo: mantener, arrastrar hacia Infantería (entra), arrastrar hacia Avanzar y soltar
	var r := RadialMenu.new()
	r.tree = tree
	var chosen: Array[String] = []
	var closes: Array[int] = [0]
	r.item_chosen.connect(func(it: Dictionary) -> void: chosen.append(it["id"]))
	r.closed.connect(func() -> void: closes[0] += 1)
	r.open_finger(Vector2(640, 360), 0)
	check(r.is_open() and r.level() == 0, "radial: se abre con las categorías")
	r._input(_drag(0, r.center() + Vector2.from_angle(RadialMenu.angle_of(2, 5)) * 140.0))
	check(r.level() == 1 and r.entries().size() == 7, "radial: llegar al borde hacia «Infantería» entra en su submenú")
	var at_inf := r.center()
	check(at_inf.distance_to(Vector2(640, 360)) > 50.0, "radial: el submenú se recentra bajo el dedo")
	var up := at_inf + Vector2(0, -140.0)
	r._input(_drag(0, up))
	r._input(_touch(0, false, up))
	check(chosen == ["advance"] and not r.is_open() and closes[0] == 1, "radial: soltar sobre «Avanzar» emite la orden y cierra")
	# Cancelar soltando en el centro
	chosen.clear()
	r.open_finger(Vector2(640, 360), 0)
	r._input(_touch(0, false, Vector2(640, 360)))
	check(chosen.is_empty() and not r.is_open(), "radial: soltar en el centro cancela")
	# Soltar sobre una categoría (sin llegar al borde) deja el menú abierto para tocar
	r.open_finger(Vector2(640, 360), 0)
	var hover := Vector2(640, 360) + Vector2.from_angle(RadialMenu.angle_of(2, 5)) * 80.0
	r._input(_drag(0, hover))
	r._input(_touch(0, false, hover))
	check(r.is_open() and r.level() == 1, "radial: soltar sobre una categoría abre su submenú y queda abierto")
	var c1 := r.center()
	r._input(_touch(3, true, c1 + Vector2.from_angle(RadialMenu.angle_of(2, 7)) * 110.0))
	check(chosen == ["hold"] and not r.is_open(), "radial (toque): tocar «Mantener» la elige")
	# Modo toque: atrás y cierre
	r.open_tap(Vector2(640, 360))
	r._input(_touch(0, true, Vector2(640, 360) + Vector2.from_angle(RadialMenu.angle_of(2, 5)) * 110.0))
	check(r.level() == 1, "radial (toque): tocar una categoría entra")
	r._input(_touch(0, true, r.center()))
	check(r.level() == 0 and r.is_open(), "radial (toque): tocar el centro vuelve atrás")
	r._input(_touch(0, true, r.center()))
	check(not r.is_open(), "radial (toque): tocar el centro en el primer nivel cierra")
	r.open_tap(Vector2(640, 360))
	r._input(_touch(0, true, Vector2(640, 360) + Vector2(400, 0)))
	check(not r.is_open(), "radial (toque): tocar lejos del anillo cierra")
	# Una opción «próximamente» no se elige
	chosen.clear()
	r.open_tap(Vector2(640, 360))
	r.enter(1)  # Artillería: la tercera (contrabatería) es «próximamente»
	r._input(_touch(0, true, r.center() + Vector2.from_angle(RadialMenu.angle_of(2, 3)) * 110.0))
	check(chosen.is_empty() and r.is_open(), "radial: una opción «próximamente» no se elige y el menú sigue abierto")
	# No se sale de la pantalla
	r.open_tap(Vector2(5, 5))
	check(r.center().x >= RadialMenu.OUTER_R and r.center().y >= RadialMenu.OUTER_R, "radial: abierto en una esquina se desplaza para caber en pantalla")
	r.free()


func test_drawer() -> void:
	var d := SideDrawer.new()
	var log: Array[String] = []
	d.changed.connect(func(a: String) -> void: log.append(a))
	var a := Control.new()
	var b := Control.new()
	d.add_tab("a", "A", a)
	d.add_tab("b", "B", b)
	check(not d.is_open() and d.tab_ids() == ["a", "b"], "cajón: empieza cerrado")
	d.open("a")
	check(d.active() == "a" and a.visible and not b.visible, "cajón: abrir una pestaña muestra solo su contenido")
	d.open("b")
	check(d.active() == "b" and b.visible and not a.visible, "cajón: solo hay una pestaña abierta a la vez")
	d.toggle("b")
	check(not d.is_open() and not b.visible, "cajón: tocar la pestaña abierta la cierra")
	d.toggle("a")
	d.close()
	check(log == ["a", "b", "", "a", ""], "cajón: avisa de cada cambio (%s)" % str(log))
	d.free()


func test_budgets() -> void:
	var lb := WorldView.LEVEL_BUDGET
	check(lb.size() == 4 and lb.size() == RtsCamera.new().zoom_levels.size(), "un presupuesto de dibujo por nivel de zoom (4)")
	check(lb[3]["crowds"] and lb[3]["lod_switch"] > lb[2]["lod_switch"], "a ras de suelo se ven soldados y el modelo detallado llega más lejos")
	check(not lb[0]["crowds"] and lb[1]["crowds"] and lb[2]["crowds"], "en el mapa no se dibujan soldados (son símbolos)")
	check(lb[0]["lod0"] < lb[2]["lod0"] and lb[2]["lod0"] < lb[1]["lod0"] and lb[2]["lod_switch"] > lb[1]["lod_switch"],
		"más cerca, el modelo detallado se usa a más distancia; el terreno detallado, a menos")
	var tiers_ok := true
	for t: Dictionary in WorldView.TIERS:
		if not (t.has("lod2") and t.has("grade") and t.has("vignette")):
			tiers_ok = false
	check(tiers_ok and WorldView.TIERS[0]["lod2"] > 0.0 and not WorldView.TIERS[0]["grade"], "Low usa impostor y no paga la corrección de color")
	# Rangos de nivel de detalle de la multitud
	var crowd := CrowdView.new()
	crowd.setup(ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RH)), Rect2(0, 0, 100, 100))
	var form := crowd.add_formation(4, 2.0, 2, Color.WHITE, false)
	crowd.set_lod_distances(70.0, 160.0)
	var m0 := form.get_node("lod0") as MultiMeshInstance3D
	var m1 := form.get_node("lod1") as MultiMeshInstance3D
	var m2 := form.get_node("lod2") as MultiMeshInstance3D
	check(m0.visibility_range_end == 70.0 and m1.visibility_range_begin == 70.0 and m1.visibility_range_end == 160.0 and m2.visibility_range_begin == 160.0 and m2.visible,
		"los tres niveles de detalle de los soldados encadenan sus rangos")
	crowd.set_lod_distances(70.0, 0.0)
	check(not m2.visible and m1.visibility_range_end == 0.0, "sin impostor, el modelo simple llega hasta el horizonte")
	form.free()
	crowd.free()


func test_route_editor() -> void:
	# Un trazo en L de 60 puntos se reduce a pocos, con el principio, la esquina y el final
	var raw: Array[Vector2] = []
	for k in 30:
		raw.append(Vector2(k * 10.0, 0.0))
	for k in 30:
		raw.append(Vector2(290.0, (k + 1) * 10.0))
	var out := RouteEditor.simplify(raw, 8)
	check(out.size() <= 8 and out.size() >= 3, "un trazo de 59 puntos se reduce a como mucho 8 (%d)" % out.size())
	check(out[0] == raw[0] and out.back() == raw.back(), "se conservan el primer y el último punto (donde se posiciona)")
	var corner := false
	for p in out:
		if p.distance_to(Vector2(290.0, 0.0)) < 12.0:
			corner = true
	check(corner, "se conserva la esquina del recorrido")
	var few: Array[Vector2] = [Vector2(0, 0), Vector2(5, 5)]
	check(RouteEditor.simplify(few, 8).size() == 2, "un trazo corto queda igual")
	var line: Array[Vector2] = []
	for k in 40:
		line.append(Vector2(k * 7.0, 0.3 * (k % 2)))
	check(RouteEditor.simplify(line, 4).size() <= 4, "una línea recta con ruido cabe en 4 puntos")
