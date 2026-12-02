class_name BattleTests
extends RefCounted
## La batalla jugable (sim/battle.gd) y el consejo de guerra (sim/discipline.gd).
## Incluye «pruebas de equilibrio»: metas de diseño que un ajuste futuro no debe romper sin querer.

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	test_barrage_and_plan()
	test_zero_hour()
	test_artillery_orders()
	test_fire_and_cover()
	test_morale_states()
	test_assault_and_counterattack()
	test_reports_and_replay()
	test_end()
	test_balance()
	test_discipline()
	test_lie_out()
	test_mine_and_stalemate()
	test_after_action()
	test_plan_and_orders_d()
	test_routes_and_gaps()
	test_stretchers()
	test_route_order()
	test_support_follows()
	completed = true
	return failed


func _b(seed_value: int = 1916) -> Battle:
	return DemoScenario.build_battle(seed_value)


## Coloca una unidad en un punto ya (para preparar situaciones de prueba).
func _place(b: Battle, id: StringName, p: Vector2, status: StringName = &"holding") -> void:
	var u: Dictionary = b.comms.units[id]
	u["from"] = p
	u["to"] = p
	u["target"] = p
	u["depart"] = b.sim.now
	u["arrive"] = b.sim.now
	u["serial"] += 1
	u["status"] = status


func test_barrage_and_plan() -> void:
	var b := _b()
	check(b.barrage_active(&"s1") and b.german_suppressed(&"s1"), "antes de la hora cero la barrera cae y los alemanes están en los refugios")
	var w0: float = b.sectors[&"s1"]["wire"]
	b.sim.run_until(3000)
	check(float(b.sectors[&"s1"]["wire"]) < w0 and float(b.sectors[&"s1"]["wire"]) > w0 - 0.2, "la barrera corta la alambrada, pero poco (%.2f -> %.2f)" % [w0, b.sectors[&"s1"]["wire"]])
	b.comms.command(&"plan_mine", {"t": 0})  # sin mina: aquí se mide el tiempo normal hasta el parapeto
	b.comms.command(&"plan_lift", {"sector": &"s1", "t": 5700})
	b.comms.command(&"plan_assault", {"unit": &"bn3", "on": true})
	check(int(b.sectors[&"s1"]["lift_at"]) == 5700 and b.plan["assault"][&"bn3"], "antes de la hora cero el plan se puede cambiar")
	b.comms.command(&"plan_lift", {"sector": &"s2", "t": 99999})
	check(int(b.sectors[&"s2"]["lift_at"]) == Battle.ZERO_HOUR + 900, "la hora de levantar la barrera se limita a ±15 min de la hora cero")
	b.sim.run_until(5701)
	check(not b.barrage_active(&"s1") and b.german_suppressed(&"s1"), "al levantar la barrera, los alemanes tardan en salir de los refugios")
	b.sim.run_until(5700 + Battle.RECOVER_MAX + 10)
	check(not b.german_suppressed(&"s1"), "pasado ese tiempo, las ametralladoras están montadas")
	var r: int = b.sectors[&"s1"]["recover"]
	check(r >= Battle.RECOVER_MIN and r <= Battle.RECOVER_MAX, "el tiempo hasta el parapeto es incierto (%d s)" % r)
	b.comms.command(&"plan_lift", {"sector": &"s1", "t": 5100})
	b.comms.command(&"plan_assault", {"unit": &"bn3", "on": false})
	check(int(b.sectors[&"s1"]["lift_at"]) == 5700 and b.plan["assault"][&"bn3"], "después de la hora cero el plan ya no se puede cambiar")


func test_zero_hour() -> void:
	var b := _b()
	b.sim.run_until(Battle.ZERO_HOUR - 1)
	check(b.comms.units[&"bn1"]["status"] == &"holding" and not b.started, "hasta la hora cero nadie sale")
	b.sim.run_until(Battle.ZERO_HOUR)
	check(b.started and b.comms.units[&"bn1"]["status"] == &"advancing" and b.comms.units[&"bn2"]["status"] == &"advancing",
		"a las 07:30 los batallones del plan salen al silbato, sin mensajes (también el 2.º, con su línea cortada)")
	check(b.comms.units[&"bn3"]["status"] == &"holding", "la reserva no sale si el plan no lo dice")
	b.sim.run_until(Battle.ZERO_HOUR + 10)
	var got := b.comms.inbox.filter(func(r: Dictionary) -> bool: return r["kind"] == &"zero_hour")
	check(got.size() >= 1, "el batallón con línea informa de que salió")


func test_artillery_orders() -> void:
	var b := _b()
	b.comms.command(&"plan_lift", {"sector": &"s1", "t": 5700})
	b.sim.run_until(5420)
	b.comms.command(&"lift_barrage", {"sector": &"s1"})
	check(int(b.sectors[&"s1"]["lift_at"]) == 5420 + Battle.LIFT_DELAY, "«levantar la barrera» surte efecto un minuto después (la orden va a las baterías)")
	b.sim.run_until(5600)
	var shells: int = b.sectors[&"s1"]["shells"]
	b.comms.command(&"fire_mission", {"sector": &"s1"})
	check(int(b.sectors[&"s1"]["shells"]) == shells - 1, "una misión de fuego gasta munición")
	check(not b.barrage_active(&"s1"), "la misión necesita dos minutos de preparación")
	b.sim.run_until(5600 + Battle.MISSION_PREP + 5)
	check(b.barrage_active(&"s1") and b.german_suppressed(&"s1"), "durante la misión los alemanes vuelven a los refugios")
	b.comms.command(&"fire_mission", {"sector": &"s1"})
	check(int(b.sectors[&"s1"]["shells"]) == shells - 1, "no se pide otra misión mientras dura la primera")
	b.sim.run_until(5600 + Battle.MISSION_PREP + Battle.MISSION_LENGTH + 5)
	check(not b.barrage_active(&"s1"), "la misión termina a los diez minutos")
	b.sectors[&"s1"]["shells"] = 0
	b.comms.command(&"fire_mission", {"sector": &"s1"})
	b.sim.run_until(b.sim.now + Battle.MISSION_PREP + 20)
	check(not b.barrage_active(&"s1"), "sin munición no hay misión")


func test_fire_and_cover() -> void:
	# Fuego propio: hombres junto a la trinchera alemana mientras cae la barrera
	var b := _b()
	b.sim.run_until(3000)
	_place(b, &"bn1", Vector2(1200, 205))
	var s0: int = b.comms.units[&"bn1"]["strength"]
	b.sim.run_until(3300)
	check(int(b.comms.units[&"bn1"]["strength"]) < s0 and b.friendly_fire_losses > 0, "la barrera propia mata a los hombres que están junto a la trinchera alemana (%d bajas)" % (s0 - int(b.comms.units[&"bn1"]["strength"])))
	# Al descubierto contra ametralladoras montadas
	var c := _b()
	c.comms.command(&"plan_lift", {"sector": &"s1", "t": 4600})
	c.comms.command(&"plan_assault", {"unit": &"bn1", "on": false})  # que el silbato no lo saque de la trinchera
	c.sim.run_until(4800 + Battle.RECOVER_MAX)
	_place(c, &"bn1", Vector2(1050, 205))
	var a0: int = c.comms.units[&"bn1"]["strength"]
	c.sim.run_until(c.sim.now + 120)
	var lost_open := a0 - int(c.comms.units[&"bn1"]["strength"])
	check(lost_open > 15, "al descubierto ante ametralladoras montadas se cae deprisa (%d en 2 min)" % lost_open)
	_place(c, &"bn1", Vector2(910, 205))
	var t0: int = c.comms.units[&"bn1"]["strength"]
	c.sim.run_until(Battle.COUNTER_START - 10)  # antes de la contrabatería: solo cuentan las ametralladoras
	check(t0 - int(c.comms.units[&"bn1"]["strength"]) <= 2, "en su trinchera nadie les dispara con ametralladora (%d bajas en %d s)" % [t0 - int(c.comms.units[&"bn1"]["strength"]), Battle.COUNTER_START - 10 - 5120])
	var p := Vector2(1050, 205)
	c.comms.units[&"bn1"]["routed"] = false  # medir la alambrada con una unidad que avanza, no que huye
	c.comms.units[&"bn1"]["status"] = &"advancing"
	check(c.exposure(&"bn1", p) == 1.0 and c.exposure(&"bn1", Vector2(1180, 205)) > 1.0, "en la alambrada se está más expuesto que en campo abierto")
	var w: float = c.sectors[&"s1"]["wire"]
	var sf := c.speed_factor(&"bn1", Vector2(1180, 205))
	check(absf(sf - maxf(0.15, 1.0 - 0.8 * w)) < 0.001 and sf < 0.6 and c.speed_factor(&"bn1", Vector2(1050, 205)) == 1.0,
		"la alambrada frena según lo intacta que esté (%.2f con alambrada al %.0f %%)" % [sf, w * 100.0])


func test_morale_states() -> void:
	var b := _b()
	b.comms.command(&"plan_lift", {"sector": &"s1", "t": 4600})
	b.comms.command(&"plan_assault", {"unit": &"bn1", "on": false})
	b.sim.run_until(4800 + Battle.RECOVER_MAX)
	_place(b, &"bn1", Vector2(1000, 205), &"advancing")
	b.comms.units[&"bn1"]["morale"] = 34.0
	b.comms.units[&"bn1"]["target"] = Vector2(1250, 205)
	b.sim.run_until(b.sim.now + Battle.TICK)
	check(b.comms.units[&"bn1"]["status"] == &"pinned", "con la moral baja, una unidad que avanza bajo el fuego se tira al suelo")
	check(b.exposure(&"bn1", b.comms.position_of(&"bn1", b.sim.now)) < 0.1, "clavados en los cráteres casi no reciben fuego")
	var x0 := b.comms.position_of(&"bn1", b.sim.now).x
	b.sim.run_until(b.sim.now + 300)
	check(absf(b.comms.position_of(&"bn1", b.sim.now).x - x0) < 0.5 or b.comms.units[&"bn1"]["routed"], "clavados no avanzan")
	var d0 := b.detained
	b.comms.units[&"bn1"]["morale"] = 10.0
	b.comms.units[&"bn1"]["status"] = &"advancing"
	b.sim.run_until(b.sim.now + Battle.TICK)
	check(b.comms.units[&"bn1"]["routed"] and b.comms.units[&"bn1"]["status"] == &"retreating" and b.detained > d0,
		"con la moral por el suelo huyen hacia su trinchera y hay hombres detenidos (%d)" % (b.detained - d0))
	b.sim.run_until(b.sim.now + 900)
	var u: Dictionary = b.comms.units[&"bn1"]
	check(b.comms.position_of(&"bn1", b.sim.now).distance_to(u["home"]) < 1.0, "los que huyen llegan a su trinchera")
	# Clavados demasiado tiempo: vuelven arrastrándose
	var c := _b()
	c.sim.run_until(Battle.ZERO_HOUR + 60)
	_place(c, &"bn3", Vector2(1100, 260), &"pinned")
	c.sim.run_until(c.sim.now + Battle.PINNED_CRAWL_BACK + 30)
	check(c.comms.units[&"bn3"]["crawling"] or c.comms.position_of(&"bn3", c.sim.now).x < 1100.0, "tras 40 minutos clavados vuelven arrastrándose")


func test_assault_and_counterattack() -> void:
	# Llegar con los alemanes aún en los refugios: se toma la trinchera
	var b := _b()
	b.sim.run_until(5390)
	_place(b, &"bn1", Vector2(1235, 200), &"advancing")
	b.comms.units[&"bn1"]["target"] = Vector2(1250, 205)
	b.sim.run_until(5420)
	check(b.sectors[&"s1"]["captured"] and b.comms.units[&"g1"]["routed"], "un asalto con los alemanes aún en los refugios toma la trinchera")
	# Contraataque contra una guarnición débil
	b.comms.units[&"bn1"]["strength"] = 200
	b.sim.run_until(int(b.sectors[&"s1"]["captured_at"]) + Battle.COUNTERATTACK_AFTER + 20)
	check(not b.sectors[&"s1"]["captured"] and b.comms.units[&"bn1"]["routed"], "una hora después contraatacan: una guarnición débil pierde la trinchera")
	# Con refuerzos se aguanta
	var c := _b(7)
	c.sim.run_until(5390)
	_place(c, &"bn1", Vector2(1235, 200), &"advancing")
	c.comms.units[&"bn1"]["target"] = Vector2(1250, 205)
	c.sim.run_until(5420)
	_place(c, &"bn3", Vector2(1250, 230))
	c.sim.run_until(int(c.sectors[&"s1"]["captured_at"]) + Battle.COUNTERATTACK_AFTER + 20)
	check(c.sectors[&"s1"]["captured"], "con la reserva en la trinchera tomada, el contraataque se rechaza")
	# Asalto contra ametralladoras montadas y una guarnición entera: fracasa
	var d := _b()
	d.comms.command(&"plan_lift", {"sector": &"s1", "t": 4600})
	d.sim.run_until(4800 + Battle.RECOVER_MAX)
	_place(d, &"bn1", Vector2(1235, 200), &"advancing")
	d.comms.units[&"bn1"]["strength"] = 400
	d.comms.units[&"bn1"]["target"] = Vector2(1250, 205)
	d.sim.run_until(d.sim.now + 20)
	check(not d.sectors[&"s1"]["captured"] and d.comms.units[&"bn1"]["status"] == &"pinned", "un asalto débil contra una trinchera guarnecida fracasa y deja a la unidad clavada")


func test_reports_and_replay() -> void:
	var b := _b()
	b.sim.run_until(Battle.DAY_END + 10)
	var enemy_reports := b.comms.inbox.filter(func(r: Dictionary) -> bool: return not b.comms.is_friendly(r["unit"]))
	check(enemy_reports.is_empty(), "los alemanes nunca informan al jugador")
	var kinds := {}
	for r: Dictionary in b.comms.inbox:
		kinds[r["kind"]] = true
	check(kinds.has(&"pinned") or kinds.has(&"routed") or kinds.has(&"casualties"), "la batalla llega al jugador como informes (%s)" % str(kinds.keys()))
	# Replay con órdenes de la batalla
	var live := _b(42)
	live.comms.command(&"plan_lift", {"sector": &"s1", "t": 5700})
	live.sim.run_until(4200)
	live.comms.command(&"order", {"unit": &"bn1", "kind": &"advance_to", "channel": &"wire", "target": Vector2(1080, 205)})
	live.sim.run_until(5500)
	live.comms.command(&"order", {"unit": &"bn3", "kind": &"advance", "channel": &"wire"})
	live.sim.run_until(6000)
	live.comms.command(&"fire_mission", {"sector": &"s2"})
	live.sim.run_until(9000)
	var re := _b(42)
	re.comms.replay(live.comms.commands, 9000)
	check(re.state_digest() == live.state_digest() and re.sim.log_hash == live.sim.log_hash, "la batalla se reproduce idéntica a partir de las órdenes grabadas")


func test_end() -> void:
	var b := _b()
	b.sim.run_until(Battle.DAY_END + 1)
	check(b.ended and b.result["why"] in [&"day_end", &"stalemate"] and b.result.has("rating"), "el ataque termina (a las 11:30 o antes si se estanca) con un resultado (%s)" % b.result["why"])
	var keys := ["rating", "taken", "british_losses", "german_losses", "detained", "loss_ratio", "friendly_fire"]
	var ok := true
	for k in keys:
		if not b.result.has(k):
			ok = false
	check(ok, "el resultado trae lo necesario para la pantalla final")
	var c := _b()
	c.sim.run_until(6000)
	c.comms.command(&"end_day", {})
	check(c.ended and c.result["why"] == &"called_off" and c.result["t"] == 6000, "el jugador puede suspender el ataque")
	var n := c.sim.events_processed
	c.sim.run_until(9000)
	var tick_more := c.sim.events_processed - n
	check(tick_more < 200, "tras el final la batalla deja de correr")
	# Calificación
	check(c.result["rating"] in [&"disaster", &"repulsed", &"partial", &"pyrrhic", &"victory"], "la calificación es una de las previstas (%s)" % c.result["rating"])


func test_balance() -> void:
	var default_caps := 0
	var default_loss := 0.0
	var reserve_holds := 0
	for seed_value in [1916, 7, 42, 99]:
		var a := _b(seed_value)
		a.sim.run_until(Battle.DAY_END + 1)
		default_caps += int(a.result["taken"])
		default_loss += float(a.result["british_losses"]) / 1600.0
		var d := _b(seed_value)
		for sid in [&"s1", &"s2"]:
			d.comms.command(&"plan_lift", {"sector": sid, "t": 5700})
		d.sim.run_until(4200)
		d.comms.command(&"order", {"unit": &"bn1", "kind": &"advance_to", "channel": &"wire", "target": Vector2(1080, 205)})
		d.sim.run_until(5400)
		d.comms.command(&"order", {"unit": &"bn3", "kind": &"advance", "channel": &"wire"})
		d.sim.run_until(Battle.DAY_END + 1)
		if d.sectors[&"s1"]["captured"]:
			reserve_holds += 1
	var avg := default_loss / 4.0
	check(default_caps == 0 and avg > 0.45 and avg < 0.9, "equilibrio: el plan por defecto repite el desastre histórico (0 trincheras, %.0f %% de bajas atacantes)" % (avg * 100.0))
	check(reserve_holds >= 3, "equilibrio: barrera tardía, salir antes y mandar la reserva sostiene el sector 1 (%d de 4)" % reserve_holds)


func test_discipline() -> void:
	check(Discipline.cases(0, ["1st Bn"], 1).is_empty(), "sin detenidos no hay consejos de guerra")
	var cs := Discipline.cases(20, ["1st Bn", "2nd Bn"], 1916)
	check(cs.size() == 4 and Discipline.cases(3, ["1st Bn"], 1).size() == 1, "un caso por cada ~6 detenidos, entre 1 y 4")
	var names := {}
	for c: Dictionary in cs:
		names[c["name"]] = true
	check(names.size() == cs.size(), "cada acusado es una persona distinta")
	check(var_to_str(cs) == var_to_str(Discipline.cases(20, ["1st Bn", "2nd Bn"], 1916)), "los casos son deterministas")
	var s0 := Discipline.new_state()
	var plain := {"name": "x", "unit": "1st Bn", "charge": &"desertion", "context": &"first_offence"}
	var shock := {"name": "y", "unit": "1st Bn", "charge": &"desertion", "context": &"shell_shock"}
	var ex := Discipline.apply(s0, plain, &"execute")
	var ab := Discipline.apply(s0, plain, &"absolve")
	check(ex["pressure"] < s0["pressure"] and ex["morale"] < s0["morale"] and ex["mutiny"] > s0["mutiny"] and ex["executed"] == 1,
		"fusilar contenta al alto mando, pero hunde la moral y alimenta el motín")
	check(ab["pressure"] > s0["pressure"] and ab["desertion"] > s0["desertion"] and ab["absolved"] == 1,
		"absolver enfada al alto mando y anima a desertar")
	var ex_shock := Discipline.apply(s0, shock, &"execute")
	check(ex_shock["morale"] < ex["morale"] and ex_shock["mutiny"] > ex["mutiny"], "fusilar a un hombre con neurosis de guerra cuesta más moral y más riesgo de motín")
	check(s0["executed"] == 0, "aplicar un veredicto no modifica el estado anterior")
	var st := s0
	for i in 6:
		st = Discipline.apply(st, shock, &"execute")
	check("dc_mutiny" in Discipline.outcome_keys(st), "muchos fusilamientos llevan a hablar de motín")
	var st2 := s0
	for i in 4:
		st2 = Discipline.apply(st2, plain, &"absolve")
	check("dc_pressure" in Discipline.outcome_keys(st2), "absolverlo todo pone al alto mando en contra")


func test_lie_out() -> void:
	var b := _b()
	b.comms.command(&"plan_lie_out", {"unit": &"bn1", "on": true})
	b.sim.run_until(Battle.LIE_OUT_AT - 10)
	check(b.comms.position_of(&"bn1", b.sim.now).distance_to(b.comms.units[&"bn1"]["home"]) < 1.0, "antes de las 07:15 los que salen antes siguen en la trinchera")
	b.comms.command(&"plan_lie_out", {"unit": &"bn2", "on": true})
	b.sim.run_until(Battle.LIE_OUT_AT + 1)
	b.comms.command(&"plan_lie_out", {"unit": &"bn3", "on": true})
	check(not b.plan["lie_out"].get(&"bn3", false), "a partir de las 07:15 ya no se puede mandar salir antes")
	b.sim.run_until(Battle.ZERO_HOUR - 1)
	var p := b.comms.position_of(&"bn1", b.sim.now)
	check(p.distance_to(b.lie_out_point(&"bn1")) < 1.0 and b.comms.units[&"bn1"]["status"] == &"holding",
		"a la hora cero el 1st Bn está tumbado en tierra de nadie (%.0f m)" % p.x)
	check(b.comms.units[&"bn1"]["start_strength"] - b.comms.units[&"bn1"]["strength"] < 40, "tumbados bajo la barrera apenas tienen bajas")
	# Solo con el plan (sin órdenes durante la batalla): barrera tardía, salir antes y la reserva al silbato
	var holds := 0
	for seed_value in [1916, 7, 42, 99]:
		var d := _b(seed_value)
		for sid in [&"s1", &"s2"]:
			d.comms.command(&"plan_lift", {"sector": sid, "t": 5700})
		d.comms.command(&"plan_lie_out", {"unit": &"bn1", "on": true})
		d.comms.command(&"plan_assault", {"unit": &"bn3", "on": true})
		d.sim.run_until(Battle.DAY_END + 1)
		if d.sectors[&"s1"]["captured"]:
			holds += 1
	check(holds >= 3, "equilibrio: un buen plan, sin más órdenes, sostiene el sector 1 (%d de 4)" % holds)


func test_after_action() -> void:
	var b := _b()
	b.sim.run_until(Battle.DAY_END + 1)
	var rows := AfterAction.timeline(b)
	var sorted := true
	for k in range(1, rows.size()):
		if rows[k]["t"] < rows[k - 1]["t"]:
			sorted = false
	check(not rows.is_empty() and rows.size() <= AfterAction.MAX_ROWS and sorted, "la cronología sale ordenada por hora (%d filas)" % rows.size())
	var cut := rows.filter(func(r: Dictionary) -> bool: return r["kind"] == &"line_cut" and r["unit"] == &"bn2")
	check(cut.size() == 1 and cut[0]["t"] == 900, "el corte de la línea del 2nd Bn aparece en la cronología")
	var zero := rows.filter(func(r: Dictionary) -> bool: return r["kind"] == &"zero_hour" and r["unit"] == &"bn1")
	check(zero.size() == 1 and zero[0]["learned_at"] == Battle.ZERO_HOUR and zero[0]["via"] == &"seen",
		"lo que pasa a la vista de un puesto de observación se sabe en el acto")
	# Sin observadores, todo depende de los mensajes
	var blind := _b()
	blind.comms.observers = []
	blind.sim.run_until(Battle.DAY_END + 1)
	var brows := AfterAction.timeline(blind)
	var bcut := brows.filter(func(r: Dictionary) -> bool: return r["kind"] == &"line_cut" and r["unit"] == &"bn2")
	check(bcut.size() == 1 and bcut[0]["learned_at"] == -1, "a ciegas, el corte de la línea sin patrulla nunca se supo")
	var bzero := brows.filter(func(r: Dictionary) -> bool: return r["kind"] == &"zero_hour" and r["unit"] == &"bn1")
	check(bzero.size() == 1 and bzero[0]["learned_at"] >= Battle.ZERO_HOUR and bzero[0]["learned_at"] <= Battle.ZERO_HOUR + 10 and bzero[0]["via"] == &"wire",
		"a ciegas, la salida del 1st Bn se supo enseguida por la línea")
	var bz2 := brows.filter(func(r: Dictionary) -> bool: return r["kind"] == &"zero_hour" and r["unit"] == &"bn2")
	check(bz2.size() == 1 and bz2[0]["learned_at"] == -1, "a ciegas y con la línea cortada, la salida del 2nd Bn nunca se supo")
	var known_ok := true
	for r: Dictionary in rows:
		if r["learned_at"] >= 0 and r["learned_at"] < r["t"]:
			known_ok = false
	check(known_ok, "nada se sabe antes de que ocurra")
	var lossum := AfterAction.losses_summary(b.comms)
	check(lossum.has("runners_lost") and lossum["runners_lost"] + lossum["wire_lost"] == b.comms.history.filter(func(h: Dictionary) -> bool: return h["kind"] == &"msg_lost").size(),
		"el recuento de mensajes perdidos cuadra con el registro (%s)" % str(lossum))


func test_mine_and_stalemate() -> void:
	var a := _b()
	var g0: int = a.comms.units[&"g1"]["strength"]
	var r0: int = a.sectors[&"s1"]["recover"]
	check(int(a.plan["mine"]) == Battle.MINE_CHOICES[0], "por defecto la mina estalla a las 07:20, como en la historia")
	a.sim.run_until(Battle.MINE_CHOICES[0] - 10)
	check(not a.mine_done, "la mina no estalla antes de su hora")
	a.sim.run_until(Battle.MINE_CHOICES[0] + 10)
	check(a.mine_done and int(a.comms.units[&"g1"]["strength"]) < g0 and int(a.sectors[&"s1"]["recover"]) < r0,
		"la mina mata a parte de la guarnición, pero los pone en guardia: salen antes a los parapetos (%d -> %d s)" % [r0, a.sectors[&"s1"]["recover"]])
	a.comms.command(&"plan_mine", {"t": Battle.MINE_CHOICES[1]})
	check(int(a.plan["mine"]) == Battle.MINE_CHOICES[0], "una mina que ya estalló no se puede reprogramar")
	var late := _b()
	var lr0: int = late.sectors[&"s1"]["recover"]
	late.comms.command(&"plan_mine", {"t": Battle.MINE_CHOICES[1]})
	late.sim.run_until(Battle.ZERO_HOUR)
	check(late.mine_done and int(late.sectors[&"s1"]["recover"]) > int(round(lr0 * 0.4)), "a las 07:28 la mina sorprende más: alerta menos")
	var none := _b()
	none.comms.command(&"plan_mine", {"t": 0})
	none.sim.run_until(Battle.ZERO_HOUR + 60)
	check(not none.mine_done, "se puede no volar la mina")
	# Si nada se mueve, el ataque termina antes de las 11:30
	var q := _b()
	q.sim.run_until(Battle.DAY_END + 1)
	check(q.ended and (q.result["why"] == &"day_end" or int(q.result["t"]) < Battle.DAY_END), "fin por estancamiento antes de las 11:30 (%s a las %d)" % [q.result["why"], q.result["t"]])
	var busy := _b()
	busy.sim.run_until(Battle.QUIET_FROM + 10)
	busy.comms.command(&"order", {"unit": &"bn3", "kind": &"advance", "channel": &"wire"})
	busy.sim.run_until(Battle.QUIET_FROM + Battle.QUIET_END + 60)
	check(not busy.ended, "mientras hay unidades en marcha el ataque no se da por terminado")


## Bloque D: humo, a saltos, más fuego a la alambrada, refuerzos, paloma, bengala, consolidar y bombarderos.
func test_plan_and_orders_d() -> void:
	# Humo: solo en su ventana, y el fuego que cruza tierra de nadie es menor
	var losses := {}
	for smoke in [false, true]:
		var losses_sum := 0
		for seed_value in [1916, 7, 31]:
			var b := _b(seed_value)
			b.comms.command(&"plan_mine", {"t": 0})
			b.comms.command(&"plan_smoke", {"sector": &"s1", "on": smoke})
			b.comms.command(&"plan_lift", {"sector": &"s1", "t": 5100})  # barrera temprana: las ametralladoras esperan
			b.sim.run_until(Battle.ZERO_HOUR + 420)
			losses_sum += 800 - int(b.comms.units[&"bn1"]["strength"])
		losses[smoke] = losses_sum
	check(losses[true] < losses[false] * 0.85, "con cortina de humo el 1st Bn pierde menos hombres cruzando (%d frente a %d en 3 partidas)" % [losses[true], losses[false]])
	var w := _b()
	w.comms.command(&"plan_smoke", {"sector": &"s2", "on": true})
	check(not w.smoke_active(&"s2"), "el humo no está antes de su hora")
	w.sim.run_until(Battle.SMOKE_FROM + 10)
	check(w.smoke_active(&"s2") and not w.smoke_active(&"s1"), "el humo cubre solo el sector elegido, desde 3 min antes de la hora cero")
	w.sim.run_until(Battle.SMOKE_TO + 10)
	check(not w.smoke_active(&"s2"), "y se disipa a los 15 min")
	w.comms.command(&"plan_smoke", {"sector": &"s1", "on": true})
	check(not w.plan["smoke"].get(&"s1", false), "pasada la hora cero el plan ya no cambia")
	# A saltos: más lentos, menos expuestos
	var r := _b()
	r.comms.command(&"plan_rushes", {"unit": &"bn1", "on": true})
	r.sim.run_until(Battle.ZERO_HOUR + 20)
	var p := Vector2(1050, 200)
	check(r.comms.units[&"bn1"]["rushes"] and is_equal_approx(r.speed_factor(&"bn1", p), Battle.RUSH_SPEED) and is_equal_approx(r.exposure(&"bn1", p), Battle.RUSH_EXPOSURE),
		"a saltos: velocidad %.1f y exposición %.1f en campo abierto" % [r.speed_factor(&"bn1", p), r.exposure(&"bn1", p)])
	check(is_equal_approx(r.exposure(&"bn2", Vector2(1900, -560)), 1.0), "los que van al paso siguen al descubierto")
	r.comms.command(&"order", {"unit": &"bn1", "kind": &"rushes", "channel": &"wire"})
	r.sim.run_until(r.sim.now + 120)
	check(not r.comms.units[&"bn1"]["rushes"], "la orden «a saltos / al paso» llega por la línea y cambia el paso")
	# Más fuego a la alambrada: gasta una misión
	var f := _b()
	var wire0: float = f.sectors[&"s1"]["wire"]
	var shells0: int = f.sectors[&"s1"]["shells"]
	f.comms.command(&"plan_wire_fire", {"sector": &"s1", "on": true})
	f.sim.run_until(Battle.ZERO_HOUR + 1)
	check(float(f.sectors[&"s1"]["wire"]) < wire0 - 0.25 and int(f.sectors[&"s1"]["shells"]) == shells0 - 1,
		"más fuego a la alambrada: la deja en %d %% y gasta una misión (%d -> %d)" % [int(float(f.sectors[&"s1"]["wire"]) * 100.0), shells0, f.sectors[&"s1"]["shells"]])
	# Refuerzos: dos compañías, caminando desde el puesto de mando
	var rf := _b()
	rf.sim.run_until(Battle.ZERO_HOUR + 600)
	var s1: int = rf.comms.units[&"bn1"]["strength"]
	rf.comms.command(&"reinforce", {"unit": &"bn1"})
	rf.comms.command(&"reinforce", {"unit": &"bn1"})
	rf.comms.command(&"reinforce", {"unit": &"bn1"})
	var reinf: Array = rf.comms.transit.filter(func(m: Dictionary) -> bool: return m["kind"] == &"reinforce")
	check(rf.reserve_left == 0 and reinf.size() == 2 and int(reinf[0]["arrive"]) - rf.sim.now > 300, "solo hay dos compañías de reserva y tardan en llegar (%d s)" % (int(reinf[0]["arrive"]) - rf.sim.now))
	var before_arrival: int = rf.comms.units[&"bn1"]["strength"]
	rf.sim.run_until(int(reinf[0]["arrive"]) + 1)
	check(int(rf.comms.units[&"bn1"]["strength"]) > before_arrival - 60 + Battle.COMPANY_MEN, "al llegar, el batallón suma sus hombres (%d -> %d)" % [s1, rf.comms.units[&"bn1"]["strength"]])
	# Paloma: llega con la línea cortada; bengala: dice dónde, no cuántos
	var pg := _b()
	pg.sim.run_until(1000)  # la línea del 2.º ya está cortada
	check(not pg.comms.line_intact(&"bn2"), "(la línea del 2nd Bn está cortada)")
	pg.comms.units[&"bn2"]["strength"] = 555
	pg.comms.command(&"pigeon", {"unit": &"bn2"})
	pg.sim.run_until(1000 + Battle.PIGEON_DELAY + 5)
	var got: Array = pg.comms.inbox.filter(func(rp: Dictionary) -> bool: return rp["kind"] == &"pigeon")
	var lost: Array = pg.comms.history.filter(func(h: Dictionary) -> bool: return h["kind"] == &"msg_lost" and h["reason"] == &"pigeon_lost")
	check(got.size() + lost.size() == 1 and int(pg.comms.units[&"bn2"]["pigeons"]) == Battle.PIGEONS - 1, "la paloma vuela aunque la línea esté cortada (y a veces no llega)")
	if got.size() == 1:
		check(int(got[0]["strength"]) == 555 and got[0]["channel"] == &"pigeon", "la paloma trae cuántos quedan")
	pg.comms.command(&"pigeon", {"unit": &"bn2"})
	pg.comms.command(&"pigeon", {"unit": &"bn2"})
	check(int(pg.comms.units[&"bn2"]["pigeons"]) == 0, "cada batallón lleva solo %d palomas" % Battle.PIGEONS)
	var believed: int = pg.comms.belief[&"bn1"]["strength"]
	pg.comms.units[&"bn1"]["strength"] = 432
	pg.comms.command(&"flare", {"unit": &"bn1"})
	pg.sim.run_until(pg.sim.now + Battle.FLARE_DELAY + 2)
	var fl: Array = pg.comms.inbox.filter(func(rp: Dictionary) -> bool: return rp["kind"] == &"flare")
	check(fl.size() == 1 and int(fl[0]["strength"]) == believed, "la bengala se ve desde el puesto de observación y dice dónde está, no cuántos quedan")
	# Consolidar: con la trinchera fortificada aguanta una guarnición menor
	var c := _b()
	c.sim.run_until(5390)
	_place(c, &"bn1", Vector2(1235, 200), &"advancing")
	c.comms.units[&"bn1"]["target"] = Vector2(1250, 205)
	c.sim.run_until(5420)
	check(c.sectors[&"s1"]["captured"], "(trinchera tomada)")
	c.comms.units[&"bn1"]["strength"] = 290
	c.comms.command(&"order", {"unit": &"bn1", "kind": &"consolidate", "channel": &"runner"})
	c.sim.run_until(int(c.sectors[&"s1"]["captured_at"]) + Battle.COUNTERATTACK_AFTER - 10)
	check(c.dug_in(&"bn1"), "tras un cuarto de hora cavando, la trinchera tomada está consolidada")
	c.sim.run_until(int(c.sectors[&"s1"]["captured_at"]) + Battle.COUNTERATTACK_AFTER + 20)
	check(c.sectors[&"s1"]["captured"], "consolidada, una guarnición de %d rechaza el contraataque (sin consolidar harían falta %d)" % [c.comms.units[&"bn1"]["strength"], Battle.HOLD_STRENGTH])
	var nc := _b()
	nc.sim.run_until(5390)
	_place(nc, &"bn1", Vector2(1235, 200), &"advancing")
	nc.comms.units[&"bn1"]["target"] = Vector2(1250, 205)
	nc.sim.run_until(5420)
	nc.comms.units[&"bn1"]["strength"] = 290
	nc.sim.run_until(int(nc.sectors[&"s1"]["captured_at"]) + Battle.COUNTERATTACK_AFTER + 20)
	check(not nc.sectors[&"s1"]["captured"], "la misma guarnición sin consolidar pierde la trinchera")
	# Bombarderos: lejos, no pueden; cerca, asaltan con ventaja
	var bo := _b()
	bo.sim.run_until(Battle.ZERO_HOUR + 400)
	_place(bo, &"bn1", Vector2(1000, 200), &"pinned")
	bo.comms.command(&"order", {"unit": &"bn1", "kind": &"bombers", "channel": &"wire"})
	bo.sim.run_until(bo.sim.now + 300)
	check(bo.comms.inbox.any(func(rp: Dictionary) -> bool: return rp["kind"] == &"bombers_failed"), "desde lejos los bombarderos no pueden ir")
	_place(bo, &"bn1", Vector2(1130, 200), &"pinned")
	var men: int = bo.comms.units[&"bn1"]["strength"]
	bo.comms.command(&"order", {"unit": &"bn1", "kind": &"bombers", "channel": &"wire"})
	bo.sim.run_until(bo.sim.now + 40)
	check(bo.events.any(func(e: Dictionary) -> bool: return e["kind"] == &"bombers") and int(bo.comms.units[&"bn1"]["strength"]) <= men - Battle.BOMBERS_MEN,
		"cerca de la trinchera, los bombarderos atacan por los ramales")
	# Todo entra en el replay
	var x := _b()
	x.comms.command(&"plan_smoke", {"sector": &"s1", "on": true})
	x.comms.command(&"plan_rushes", {"unit": &"bn2", "on": true})
	x.comms.command(&"plan_wire_fire", {"sector": &"s2", "on": true})
	x.sim.run_until(Battle.ZERO_HOUR + 300)
	x.comms.command(&"reinforce", {"unit": &"bn2"})
	x.comms.command(&"pigeon", {"unit": &"bn1"})
	x.comms.command(&"flare", {"unit": &"bn2"})
	x.comms.command(&"order", {"unit": &"bn1", "kind": &"consolidate", "channel": &"wire"})
	x.sim.run_until(Battle.ZERO_HOUR + 3000)
	var y := _b()
	y.comms.replay(x.comms.commands, Battle.ZERO_HOUR + 3000)
	check(x.state_digest() == y.state_digest(), "las órdenes nuevas se reproducen igual en el replay")


## El frente real: recorridos trazados en el plan y la iniciativa de buscar huecos en la alambrada.
func test_routes_and_gaps() -> void:
	var b := DemoScenario.build_somme(1916)
	var s5: Dictionary = b.sectors[&"s5"]
	check(b.sectors.size() == 5 and (s5["gaps"] as Array).size() == 3, "el frente real tiene cinco sectores y tres huecos de alambrada en cada uno")
	var gx: float = s5["german_x"]
	var unit := &"bn5"
	var pts: Array[Vector2] = [Vector2(gx - 300.0, 200.0), Vector2(gx - 150.0, 260.0), Vector2(gx - 120.0, 300.0)]
	b.comms.command(&"plan_route", {"unit": unit, "points": pts})
	check(b.plan["routes"].has(unit) and b.plan["routes"][unit].size() == 3, "el plan guarda el recorrido trazado")
	var long_pts: Array[Vector2] = []
	for k in 12:
		long_pts.append(Vector2(1000.0 + k, 100.0))
	b.comms.command(&"plan_route", {"unit": &"bn4", "points": long_pts})
	check(b.plan["routes"][&"bn4"].size() == Battle.ROUTE_MAX, "un recorrido tiene como mucho %d puntos" % Battle.ROUTE_MAX)
	b.comms.command(&"plan_route", {"unit": &"g5", "points": pts})
	check(not b.plan["routes"].has(&"g5"), "el enemigo no recibe recorridos")
	b.sim.run_until(Battle.ZERO_HOUR + 1)
	var u: Dictionary = b.comms.units[unit]
	check(u["status"] == &"advancing" and (u["target"] as Vector2).is_equal_approx(pts[0]) and (u["route"] as Array).size() == 2,
		"a la hora cero el batallón va al primer punto del recorrido")
	b.comms._on_unit_arrived(null, {"unit": unit, "serial": u["serial"]})
	check((u["target"] as Vector2).is_equal_approx(pts[1]) and u["status"] == &"advancing", "al llegar a un punto sigue al siguiente")
	b.comms._on_unit_arrived(null, {"unit": unit, "serial": u["serial"]})
	b.comms._on_unit_arrived(null, {"unit": unit, "serial": u["serial"]})
	check(u["status"] == &"holding" and (u["route"] as Array).is_empty(), "en el último punto se posiciona y espera")
	# Plan cerrado: ya no se traza
	b.comms.command(&"plan_route", {"unit": &"bn3", "points": pts})
	check(not b.plan["routes"].has(&"bn3"), "después de la hora cero no se traza más")

	# Huecos: la iniciativa de buscar el hueco más cercano
	var b2 := DemoScenario.build_somme(1916)
	var s: Dictionary = b2.sectors[&"s5"]
	var gap: float = (s["gaps"] as Array)[1]
	var from := Vector2(gx - 220.0, gap + 70.0)
	_place(b2, &"bn5", from, &"advancing")
	var aim: Vector2 = b2._adjust_target(&"bn5", from, b2.comms.units[&"bn5"]["objective"])
	check(absf(aim.y - float((s["gaps"] as Array)[0])) < 0.01 or absf(aim.y - gap) < 0.01 or absf(aim.y - float((s["gaps"] as Array)[2])) < 0.01,
		"al acercarse a la alambrada se desvía hacia uno de los huecos")
	var near: Vector2 = Vector2(gx - 80.0, gap)
	var far: Vector2 = Vector2(gx - 80.0, gap + 60.0)
	check(b2.speed_factor(&"bn5", near) > b2.speed_factor(&"bn5", far), "por un hueco se pasa más deprisa que por la alambrada entera")
	b2.comms.halt(&"bn5", &"holding")
	_place(b2, &"bn5", from, &"holding")
	check(b2._adjust_target(&"bn5", from, b2.comms.units[&"bn5"]["objective"]) == b2.comms.units[&"bn5"]["objective"], "quien no avanza no se desvía")
	var layout := MapLayout.build(1916, b2.comms, DemoScenario.WORLD_RECT, SommeMap.layout())
	var clear := true
	for e: Dictionary in layout["barbed_wire"]:
		var wp: Vector2 = e["pos"]
		if wp.x > gx - 110.0 and wp.x < gx - 40.0 and absf(wp.y - gap) < 11.0:
			clear = false
	check(clear, "en el mapa no hay alambre en el hueco")

	# Determinismo: mismo plan, misma batalla
	var da := _run_with_routes(pts)
	var db := _run_with_routes(pts)
	check(da == db, "con recorridos trazados la batalla se repite igual")


func _run_with_routes(pts: Array[Vector2]) -> int:
	var b := DemoScenario.build_somme(1916)
	b.comms.command(&"plan_route", {"unit": &"bn5", "points": pts})
	b.sim.run_until(Battle.ZERO_HOUR + 2400)
	return b.state_digest()


func test_stretchers() -> void:
	var b := DemoScenario.build_somme(1916)
	var id := &"bn5"
	var u: Dictionary = b.comms.units[id]
	b.comms.command(&"order", {"unit": id, "kind": &"stretchers", "channel": &"wire"})
	b.sim.run_until(60)
	var failed := b.comms.inbox.filter(func(r: Dictionary) -> bool: return r["kind"] == &"stretchers_failed")
	check(failed.size() >= 1, "sin heridos, los camilleros avisan de que no hay nada que hacer")
	u["wounded"] = 120
	u["morale"] = 40.0
	b.comms.command(&"order", {"unit": id, "kind": &"stretchers", "channel": &"wire"})
	b.sim.run_until(180)
	check(int(u["wounded"]) == 0 and float(u["morale"]) > 60.0 and int(u["strength"]) < 800, "los camilleros evacuan a los heridos, suben la moral y tienen alguna baja")
	u["wounded"] = 120
	b.comms.command(&"order", {"unit": id, "kind": &"stretchers", "channel": &"wire"})
	b.sim.run_until(300)
	check(int(u["wounded"]) == 120, "no se repiten antes de un cuarto de hora")


func test_crater_cover() -> void:
	var b := DemoScenario.build_somme(1916)
	var id := &"bn5"
	b.comms.units[id]["status"] = &"advancing"
	var p := Vector2(1200, 100)
	var e0 := b.exposure(id, p)
	b.craters = [{"pos": p, "scale": 5.0}]
	check(b.exposure(id, p) < e0, "avanzando por un cráter se recibe menos fuego")
	check(is_equal_approx(b.exposure(id, p + Vector2(200, 0)), b.exposure(id, p + Vector2(200, 0))) and b.exposure(id, p + Vector2(200, 0)) >= e0 - 0.001, "lejos del cráter, igual que antes")


func test_route_order() -> void:
	var b := DemoScenario.build_somme(1916)
	var id := &"bn5"
	var s5: Dictionary = b.sectors[&"s5"]
	var gx: float = s5["german_x"]
	var pts: Array[Vector2] = [Vector2(gx - 400.0, 200.0), Vector2(gx - 300.0, 260.0)]
	b.sim.run_until(Battle.ZERO_HOUR + 5)
	b.comms.command(&"order", {"unit": id, "kind": &"route", "channel": &"wire", "target": pts})
	b.sim.run_until(Battle.ZERO_HOUR + 20)
	var u: Dictionary = b.comms.units[id]
	check((u["target"] as Vector2).is_equal_approx(pts[0]) and u["status"] == &"advancing" and (u["route"] as Array).size() == 1,
		"una ruta trazada en plena batalla es una orden: llega por el canal y la unidad va al primer punto")
	b.comms.command(&"order", {"unit": id, "kind": &"hold", "channel": &"wire"})
	b.sim.run_until(Battle.ZERO_HOUR + 40)
	check((u["route"] as Array).is_empty() and u["status"] == &"holding", "una orden nueva anula la ruta que quedaba")


func test_support_follows() -> void:
	var b := DemoScenario.build_somme(1916)
	var sup: Dictionary = b.comms.units[&"bn10"]
	check(sup["status"] == &"holding", "el apoyo empieza quieto")
	b._capture(&"s5", &"bn5")
	check(sup["status"] == &"holding", "el relevo no sale al instante")
	b.sim.run_until(b.sim.now + Battle.SUPPORT_DELAY + 5)
	check(sup["status"] == &"advancing" and b.events.any(func(e: Dictionary) -> bool: return e["kind"] == &"support_up"),
		"al tomarse la trinchera el batallón de apoyo del sector sale a relevar")
	var other: Dictionary = b.comms.units[&"bn9"]
	check(other["status"] == &"holding", "los apoyos de otros sectores no se mueven")
