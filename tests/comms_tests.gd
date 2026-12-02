class_name CommsTests
extends RefCounted
## Pruebas de las comunicaciones. Devuelve el número de fallos desde run().

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	test_visibility()
	test_wire_order_and_ack()
	test_unit_movement()
	test_runner_delay_and_loss()
	test_cut_line_is_silent()
	test_cut_line_casualty_by_runner()
	test_patrol_repairs_line()
	test_belief_age()
	test_replay_equals_live()
	test_transit_and_history()
	completed = true
	return failed


func _fresh(seed_value: int = 1) -> Comms:
	return DemoScenario.build(seed_value, false)


func test_visibility() -> void:
	var c := _fresh()
	check(c.is_visible(&"bn1") and not c.is_visible(&"bn2"), "bn1 a la vista, bn2 fuera de la vista")


func test_wire_order_and_ack() -> void:
	var c := _fresh()
	c.command(&"order", {"unit": &"bn1", "kind": &"advance", "channel": &"wire"})
	c.sim.run_until(Comms.WIRE_DELAY - 1)
	check(c.units[&"bn1"]["status"] == &"holding", "orden por línea no llega antes del retardo")
	c.sim.run_until(Comms.WIRE_DELAY)
	check(c.units[&"bn1"]["status"] == &"advancing", "orden por línea llega en %d s" % Comms.WIRE_DELAY)
	c.sim.run_until(2 * Comms.WIRE_DELAY)
	var acks := c.inbox.filter(func(r: Dictionary) -> bool: return r["kind"] == &"ack")
	check(acks.size() == 1 and c.belief[&"bn1"]["status"] == &"advancing",
		"el acuse vuelve por línea y actualiza la creencia")


func test_unit_movement() -> void:
	var c := _fresh()
	c.command(&"order", {"unit": &"bn1", "kind": &"advance", "channel": &"wire"})
	c.sim.run_until(Comms.WIRE_DELAY)
	var u: Dictionary = c.units[&"bn1"]
	var dur: int = u["arrive"] - u["depart"]
	c.sim.run_until(Comms.WIRE_DELAY + dur / 2)
	var mid := c.position_of(&"bn1", c.sim.now)
	var expect := (u["from"] as Vector2).lerp(u["to"], 0.5)
	check(mid.distance_to(expect) < 2.0, "la unidad avanza por interpolación")
	var total := int(ceil((u["from"] as Vector2).distance_to(u["objective"]) / Comms.UNIT_SPEED)) + 2 * Comms.MOVE_TICK
	c.sim.run_until(Comms.WIRE_DELAY + total)
	check(c.position_of(&"bn1", c.sim.now) == c.units[&"bn1"]["objective"], "la unidad llega al objetivo")
	check(c.units[&"bn1"]["status"] == &"holding", "al llegar queda en espera")


func test_runner_delay_and_loss() -> void:
	var delivered := 0
	var lost := 0
	var timing_ok := true
	for s in 200:
		var c := _fresh(s)
		var dist := c.hq_pos.distance_to(c.units[&"bn1"]["home"])
		var delay := maxi(Comms.RUNNER_MIN_DELAY, int(ceil(dist / Comms.RUNNER_SPEED)))
		c.command(&"order", {"unit": &"bn1", "kind": &"advance", "channel": &"runner"})
		c.sim.run_until(delay - 1)
		var early: bool = c.units[&"bn1"]["status"] != &"holding"
		c.sim.run_until(delay)
		var on_time: bool = c.units[&"bn1"]["status"] == &"advancing"
		if early:
			timing_ok = false
		if on_time:
			delivered += 1
		else:
			lost += 1
	check(timing_ok, "el corredor nunca llega antes del retardo")
	check(delivered > 0 and lost > 0, "el corredor a veces se pierde (%d llegan, %d se pierden de 200)" % [delivered, lost])
	check(lost >= 10 and lost <= 60, "tasa de pérdida del corredor plausible")


func test_cut_line_is_silent() -> void:
	var c := _fresh()
	c.sim.schedule(1, &"line_cut", {"unit": &"bn1"})
	c.sim.run_until(2)
	c.command(&"order", {"unit": &"bn1", "kind": &"advance", "channel": &"wire"})
	c.sim.run_until(3 * 3600)
	check(c.units[&"bn1"]["status"] == &"holding", "orden por línea cortada se pierde")
	var from_bn1 := c.inbox.filter(func(r: Dictionary) -> bool: return r["unit"] == &"bn1")
	check(from_bn1.is_empty(), "sin acuse ni informes rutinarios: silencio total")
	check(c.last_contact(&"bn1") == c.sim.now, "el contacto más reciente sigue siendo el inicial")
	# Ambigüedad: desde el punto de vista del jugador, estos dos casos son idénticos.
	var quiet := _fresh()
	quiet.sim.run_until(3 * 3600)
	check(quiet.last_contact(&"bn1") < Comms.SITREP_INTERVAL,
		"control: con la línea intacta sí llegan informes rutinarios")


func test_cut_line_casualty_by_runner() -> void:
	var arrived := 0
	for s in 100:
		var c := _fresh(s)
		c.sim.schedule(0, &"line_cut", {"unit": &"bn2"})
		c.sim.schedule(100, &"unit_hit", {"unit": &"bn2", "losses": 200})
		c.sim.run_until(100 + 3600)
		var b: Dictionary = c.belief[&"bn2"]
		if b["strength"] == 600:
			arrived += 1
			if b["observed_at"] != 100:
				arrived = -9999
	check(arrived > 50 and arrived < 100, "informe de bajas llega por corredor, con retraso y a veces se pierde (%d/100)" % arrived)


func test_patrol_repairs_line() -> void:
	var repaired := 0
	var failed_patrols := 0
	for s in 50:
		var c := _fresh(s)
		c.sim.schedule(0, &"line_cut", {"unit": &"bn2"})
		c.sim.run_until(1)
		c.command(&"patrol_line", {"unit": &"bn2"})
		var travel := int(ceil(float(c.lines[&"bn2"]["length"]) / Comms.PATROL_SPEED))
		c.sim.run_until(1 + travel + Comms.REPAIR_WORK + Comms.WIRE_DELAY + 1)
		if c.line_intact(&"bn2"):
			repaired += 1
			var reports := c.inbox.filter(func(r: Dictionary) -> bool: return r["kind"] == &"line_check")
			if reports.size() != 1 or not reports[0]["extra"]["was_cut"]:
				repaired = -9999
		else:
			failed_patrols += 1
	check(repaired > 30 and failed_patrols > 0,
		"la patrulla repara la línea y avisa; a veces cae (%d reparadas, %d perdidas de 50)" % [repaired, failed_patrols])


func test_belief_age() -> void:
	var c := _fresh()
	c.sim.run_until(1000)
	check(c.belief_age(&"bn1") <= Comms.SITREP_INTERVAL + Comms.WIRE_DELAY,
		"con línea intacta el dato nunca tiene más de un informe de antigüedad")
	var d := _fresh()
	d.sim.schedule(0, &"line_cut", {"unit": &"bn2"})
	d.sim.run_until(1000)
	check(d.belief_age(&"bn2") == 1000, "con línea cortada la antigüedad crece con el reloj")


func test_replay_equals_live() -> void:
	var live := DemoScenario.build(1916, true)
	live.sim.run_until(1000)
	live.command(&"order", {"unit": &"bn1", "kind": &"advance", "channel": &"wire"})
	live.sim.run_until(1500)
	live.command(&"patrol_line", {"unit": &"bn2"})
	live.command(&"order", {"unit": &"bn2", "kind": &"advance", "channel": &"runner"})
	live.sim.run_until(6000)
	var re := DemoScenario.build(1916, true)
	re.replay(live.commands, 6000)
	check(re.sim.log_hash == live.sim.log_hash, "replay reproduce el mismo registro de eventos")
	check(re.state_digest() == live.state_digest(), "replay reproduce el mismo estado final")


func test_transit_and_history() -> void:
	var c := _fresh(3)
	c.sim.run_until(100)
	c.command(&"order", {"unit": &"bn2", "kind": &"hold", "channel": &"runner"})
	check(c.transit.size() == 1 and c.transit[0]["kind"] == &"runner" and c.transit[0]["from"] == c.hq_pos,
		"un corredor con una orden sale del puesto de mando hacia la unidad")
	var m: Dictionary = c.transit[0]
	var mid := Comms.transit_pos(m, (float(m["depart"]) + float(m["arrive"])) * 0.5)
	var expect_mid := (m["from"] as Vector2).lerp(m["to"], 0.5)
	if m["lost"]:
		check(Comms.transit_end(m) < float(m["arrive"]) and Comms.transit_pos(m, m["arrive"]).distance_to(m["to"]) > 1.0,
			"un corredor perdido cae antes de llegar")
	else:
		check(mid.distance_to(expect_mid) < 0.5 and Comms.transit_pos(m, m["arrive"] + 100).distance_to(m["to"]) < 0.5,
			"el corredor avanza a velocidad constante y se queda en su destino")
	# Que se pierda o no lo decide la sim una sola vez: con muchas órdenes, coinciden pérdidas y caídas
	var d := _fresh(11)
	for k in 30:
		d.command(&"order", {"unit": &"bn2", "kind": &"hold", "channel": &"runner"})
	d.sim.run_until(4000)
	var lost_transit := d.transit.filter(func(x: Dictionary) -> bool: return x["kind"] == &"runner" and x["unit"] == &"bn2" and x["lost"] and x["from"] == d.hq_pos).size()
	var lost_hist := d.history.filter(func(h: Dictionary) -> bool: return h["kind"] == &"msg_lost" and h["reason"] == &"runner_lost" and h["what"] == &"order_arrive").size()
	check(lost_transit == lost_hist and lost_hist > 0, "cada corredor que cae es un mensaje perdido en el registro (%d)" % lost_hist)
	# Cortes y reparaciones
	var e := _fresh(5)
	e.sim.schedule(900, &"line_cut", {"unit": &"bn2"})
	e.sim.run_until(950)
	var bf: float = e.lines[&"bn2"]["break_fraction"]
	e.sim.schedule(0, &"line_cut", {"unit": &"bn2"})
	e.sim.run_until(960)
	check(e.lines[&"bn2"]["break_fraction"] == bf, "un segundo corte en una línea ya cortada no mueve la rotura")
	e.command(&"patrol_line", {"unit": &"bn2"})
	var pt: Dictionary = e.transit[-1]
	check(pt["kind"] == &"patrol" and (pt["to"] as Vector2).distance_to(e.hq_pos.lerp(e.units[&"bn2"]["home"], bf)) < 0.5,
		"la patrulla va hacia la rotura y se queda reparando")
	e.sim.run_until(6000)
	var kinds := e.history.map(func(h: Dictionary) -> StringName: return h["kind"])
	check(kinds.count(&"line_cut") == 1 and (kinds.has(&"line_repaired") or kinds.has(&"patrol_lost")),
		"el registro guarda el corte y su reparación (o la patrulla perdida) (%s)" % str(kinds))
