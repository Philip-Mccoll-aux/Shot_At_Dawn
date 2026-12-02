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
	test_report_grouping()
	test_joystick()
	test_camera(tree)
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
			if it["id"] == "barrage":
				disabled = it
	check(OrderMenu.perform(item, &"bn1", &"wire", comms) and comms.sent_orders.size() == 1,
		"«Avanzar» del menú emite una orden")
	check(comms.sent_orders[0]["kind"] == &"advance" and comms.sent_orders[0]["channel"] == &"wire",
		"la orden lleva la acción y el canal elegidos")
	check(not OrderMenu.perform(disabled, &"bn1", &"wire", comms) and comms.sent_orders.size() == 1,
		"un elemento «próximamente» no hace nada")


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
	check(Fronts.nearest(Vector2(1800, -500))["id"] == "s2" and Fronts.nearest(Vector2(0, 20))["id"] == "hq",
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
	cam.tapped.connect(func(p: Vector2) -> void: taps.append(p))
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
	# Vuelo y límites
	cam.fly_to(Vector2(1850, -520), 700.0, 42.0, 0.0)
	check(cam.focus.distance_to(Vector3(1850, 60, -520)) < 0.01 and absf(cam.distance - 700.0) < 0.01 and absf(rad_to_deg(cam.pitch) - 42.0) < 0.01,
		"fly_to sin animación llega exacto")
	cam.fly_to(Vector2(99999, 99999), 999999.0, 5.0, 0.0)
	check(cam.distance == cam.max_distance and absf(rad_to_deg(cam.pitch) - RtsCamera.MIN_PITCH) < 0.01 and cam.focus.x <= cam.bounds.end.x,
		"el vuelo respeta distancia máxima, inclinación mínima y los bordes del mapa")
	cam.focus_on(Vector2(800, 0), 400.0)
	cam._apply()
	var far_close := cam.camera.far
	cam.focus_on(Vector2(800, 0), 3300.0)
	check(cam.camera.far > far_close and cam.camera.far >= 3300.0 * 1.7, "el horizonte crece con el zoom lejano")
	cam.zoom_by(0.0001)
	check(cam.distance == cam.min_distance, "el zoom no baja del mínimo")
	# El joystick hacia arriba (y negativa) avanza en la dirección de la cámara (yaw 0: -Z).
	cam.focus_on(Vector2(800, 0), 400.0)
	cam._pan(Vector2(0, -100))
	check(absf(cam.focus.z + 100.0) < 0.01 and absf(cam.focus.x - 800.0) < 0.01, "empujar adelante mueve la cámara 100 m hacia delante")
	cam.queue_free()
