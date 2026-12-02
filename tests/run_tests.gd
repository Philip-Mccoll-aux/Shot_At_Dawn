extends SceneTree
## Pruebas headless del núcleo. Ejecutar:
##   godot --headless --path . --script res://tests/run_tests.gd

var _failed := 0


func _init() -> void:
	test_queue_order()
	test_same_time_fifo()
	test_delayed_order_delivery()
	test_determinism()
	test_different_seed_diverges()
	print("\nComunicaciones")
	_failed += _suite("Comunicaciones", CommsTests.new())
	print("\nModelos")
	_failed += _suite("Modelos", ModelTests.new())
	print("\nInterfaz")
	_failed += _suite("Interfaz", UiTests.new(), true)
	print("\nCampo de batalla")
	_failed += _suite("Campo de batalla", PropTests.new())
	print("\nHumo y fogonazos")
	_failed += _suite("Humo y fogonazos", FxTests.new())
	print("\nBatalla y consejo de guerra")
	_failed += _suite("Batalla y consejo de guerra", BattleTests.new())
	print("\nCalidad")
	_failed += _suite("Calidad", QualityTests.new())
	print("\n%s" % ("TODO OK" if _failed == 0 else "FALLARON %d" % _failed))
	quit(1 if _failed > 0 else 0)


## Ejecuta una suite y la da por fallida si no llegó al final (por ejemplo, por un error de script
## a mitad de camino, que de otro modo pasaría desapercibido).
func _suite(name: String, suite: Object, needs_tree: bool = false) -> int:
	var failed: int = suite.run(self) if needs_tree else suite.run()
	if not suite.completed:
		print("  FAIL la suite «%s» no terminó (¿error de script?)" % name)
		failed += 1
	return failed


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		_failed += 1


func test_queue_order() -> void:
	var q := EventQueue.new()
	for t in [50, 10, 30, 20, 40, 5]:
		q.push(t, &"x")
	var out := []
	while not q.is_empty():
		out.append(q.pop()[0])
	check(out == [5, 10, 20, 30, 40, 50], "cola ordena por tiempo")


func test_same_time_fifo() -> void:
	var q := EventQueue.new()
	q.push(10, &"a")
	q.push(10, &"b")
	q.push(10, &"c")
	var out := []
	while not q.is_empty():
		out.append(String(q.pop()[2]))
	check(out == ["a", "b", "c"], "mismo tiempo => orden de inserción")


## Mini versión del pilar 1: una orden despachada llega con retardo o se pierde.
func _run_order_scenario(seed_value: int) -> Simulation:
	var sim := Simulation.new(seed_value)
	sim.on(&"order_dispatched", func(s: Simulation, d: Dictionary) -> void:
		if s.rng.chance(0.2):
			s.schedule(0, &"order_lost", d)
		else:
			s.schedule(s.rng.range_int(600, 1800), &"order_arrived", d))
	sim.on(&"order_arrived", func(_s: Simulation, d: Dictionary) -> void:
		d["arrived"] = true)
	for i in 20:
		sim.schedule(i * 60, &"order_dispatched", {"id": i})
	sim.run_until(7200)
	return sim


func test_delayed_order_delivery() -> void:
	var sim := Simulation.new(1)
	var arrived_at := [-1]
	sim.on(&"order_arrived", func(s: Simulation, _d: Dictionary) -> void:
		arrived_at[0] = s.now)
	sim.schedule(0, &"order_arrived", {})  # control: evento inmediato
	sim.run_until(10)
	check(arrived_at[0] == 0, "evento inmediato se procesa en t=0")
	var s2 := Simulation.new(1)
	var t2 := [-1]
	s2.on(&"order_arrived", func(s: Simulation, _d: Dictionary) -> void:
		t2[0] = s.now)
	s2.schedule(900, &"order_arrived", {})
	s2.run_until(899)
	check(t2[0] == -1, "orden con retardo 900s no llega antes")
	s2.run_until(900)
	check(t2[0] == 900 and s2.now == 900, "orden llega exactamente en t=900")


func test_determinism() -> void:
	var a := _run_order_scenario(1916)
	var b := _run_order_scenario(1916)
	check(a.log_hash == b.log_hash and a.events_processed == b.events_processed,
		"misma semilla => mismo hash de registro")


func test_different_seed_diverges() -> void:
	var a := _run_order_scenario(1916)
	var b := _run_order_scenario(1917)
	check(a.log_hash != b.log_hash, "semilla distinta => registro distinto")
