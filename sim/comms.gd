class_name Comms
extends RefCounted
## Comunicaciones del puesto de mando con sus unidades (Iteración 1).
##
## Pilares que implementa:
##  - Las órdenes y los reportes son mensajes con canal, retardo y posibilidad de perderse.
##  - Línea de telégrafo/teléfono: casi instantánea, pero si está cortada el mensaje se pierde
##    en silencio. El jugador NO recibe aviso de corte.
##  - Corredor: lento, puede perderse.
##  - El jugador solo conoce `belief` (último reporte recibido), nunca la verdad.
##
## Todo el azar sale de `sim.rng`. Todo efecto con retardo es un evento de la cola.

const WIRE_DELAY := 4  # s
const RUNNER_SPEED := 1.5  # m/s
const RUNNER_MIN_DELAY := 60  # s
const RUNNER_LOSS_BASE := 0.10
const RUNNER_LOSS_PER_KM := 0.05
const RUNNER_LOSS_MAX := 0.60
const UNIT_SPEED := 0.9  # m/s avanzando
const SITREP_INTERVAL := 300  # s
const PATROL_SPEED := 1.0  # m/s
const REPAIR_WORK := 600  # s de trabajo en el sitio
const PATROL_LOSS := 0.10
const CASUALTY_REPORT_MIN := 50  # bajas por golpe que obligan a reportar
const VISION_RADIUS := 1000.0  # m desde el puesto de mando (puesto de observación)

var sim: Simulation
var hq_pos := Vector2.ZERO
var units: Dictionary = {}  # id -> Dictionary (verdad)
var lines: Dictionary = {}  # unit_id -> {intact, length, repairing, break_fraction}
var belief: Dictionary = {}  # unit_id -> {pos, strength, status, observed_at, received_at}
var inbox: Array = []  # reportes recibidos por el mando, en orden de llegada
var commands: Array = []  # registro de comandos del jugador: {t, name, args}
var sent_orders: Array = []  # lo que el jugador sabe que envió: {order_id, unit, kind, channel, sent_at}

var _next_id: int = 1


func _init(sim_: Simulation) -> void:
	sim = sim_
	sim.on(&"order_arrive", _on_order_arrive)
	sim.on(&"report_arrive", _on_report_arrive)
	sim.on(&"unit_arrived", _on_unit_arrived)
	sim.on(&"sitrep_due", _on_sitrep_due)
	sim.on(&"line_cut", _on_line_cut)
	sim.on(&"patrol_arrive", _on_patrol_arrive)
	sim.on(&"line_repaired", _on_line_repaired)
	sim.on(&"line_checked", _on_line_checked)
	sim.on(&"unit_hit", _on_unit_hit)


# ------------------------------------------------------------------ construcción

func add_unit(id: StringName, display_name: String, pos: Vector2, strength: int, objective: Vector2) -> void:
	units[id] = {
		"id": id,
		"name": display_name,
		"home": pos,
		"objective": objective,
		"from": pos,
		"to": pos,
		"depart": 0,
		"arrive": 0,
		"status": &"holding",
		"strength": strength,
		"start_strength": strength,
		"serial": 0,
	}
	belief[id] = {
		"pos": pos,
		"strength": strength,
		"status": &"holding",
		"observed_at": 0,
		"received_at": 0,
	}


## Tiende una línea de campo entre el puesto de mando y la unidad.
func add_line(unit_id: StringName) -> void:
	var u: Dictionary = units[unit_id]
	lines[unit_id] = {
		"intact": true,
		"length": hq_pos.distance_to(u["home"]),
		"repairing": false,
		"break_fraction": -1.0,
	}


## Programa los informes rutinarios. Llamar una vez al iniciar.
func start() -> void:
	for id in units:
		sim.schedule(SITREP_INTERVAL, &"sitrep_due", {"unit": id})


# ------------------------------------------------------------------ consultas

## `t` puede ser fraccionario para que la vista se mueva con fluidez.
func position_of(unit_id: StringName, t: float) -> Vector2:
	var u: Dictionary = units[unit_id]
	if t >= u["arrive"] or u["arrive"] <= u["depart"]:
		return u["to"]
	var f := (t - float(u["depart"])) / float(u["arrive"] - u["depart"])
	return (u["from"] as Vector2).lerp(u["to"], f)


func is_visible(unit_id: StringName) -> bool:
	return hq_pos.distance_to(position_of(unit_id, sim.now)) <= VISION_RADIUS


func line_intact(unit_id: StringName) -> bool:
	return lines.has(unit_id) and lines[unit_id]["intact"]


## Segundos desde que se OBSERVÓ el dato que el jugador conoce.
func belief_age(unit_id: StringName) -> int:
	return sim.now - int(belief[unit_id]["observed_at"])


## Segundos desde el último mensaje recibido de esa unidad.
func last_contact(unit_id: StringName) -> int:
	return sim.now - int(belief[unit_id]["received_at"])


## Resumen del estado para guardar/comparar en tests.
func state_digest() -> int:
	return hash([var_to_str(units), var_to_str(lines), var_to_str(belief), var_to_str(inbox), var_to_str(sent_orders)])


# ------------------------------------------------------------------ comandos del jugador

## Ejecuta un comando del jugador y lo registra para guardado/replay.
func command(name: StringName, args: Dictionary = {}) -> void:
	commands.append({"t": sim.now, "name": name, "args": args})
	_execute(name, args)


## Reproduce una lista de comandos grabada en una sim recién creada.
func replay(recorded: Array, end_time: int) -> void:
	for c: Dictionary in recorded:
		sim.run_until(c["t"])
		_execute(c["name"], c["args"])
	sim.run_until(end_time)


func _execute(name: StringName, args: Dictionary) -> void:
	match name:
		&"order":
			_issue_order(args["unit"], args["kind"], args.get("channel", &"wire"))
		&"patrol_line":
			_dispatch_patrol(args["unit"])
		_:
			push_error("comando desconocido: %s" % name)


func _issue_order(unit_id: StringName, kind: StringName, channel: StringName) -> void:
	var u: Dictionary = units[unit_id]
	var target: Vector2
	match kind:
		&"advance": target = u["objective"]
		&"retreat": target = u["home"]
		_: target = position_of(unit_id, sim.now)  # hold: se queda donde esté al recibirla
	var payload := {
		"order_id": _take_id(),
		"unit": unit_id,
		"kind": kind,
		"target": target,
		"issued_at": sim.now,
		"channel": channel,
	}
	sent_orders.append({
		"order_id": payload["order_id"], "unit": unit_id, "kind": kind,
		"channel": channel, "sent_at": sim.now,
	})
	if channel == &"wire":
		if line_intact(unit_id):
			sim.schedule(WIRE_DELAY, &"order_arrive", payload)
		else:
			sim.schedule(0, &"msg_lost", {"what": &"order", "reason": &"line_cut", "unit": unit_id})
	else:
		_send_by_runner(&"order_arrive", payload, hq_pos.distance_to(position_of(unit_id, sim.now)))


func _dispatch_patrol(unit_id: StringName) -> void:
	var ln: Dictionary = lines[unit_id]
	if ln["repairing"]:
		return
	ln["repairing"] = true
	var travel := int(ceil(float(ln["length"]) / PATROL_SPEED))
	# Una sola tirada, siempre: el orden del RNG no depende del estado de la línea.
	if sim.rng.chance(PATROL_LOSS):
		sim.schedule(travel, &"patrol_lost", {"unit": unit_id})
		ln["repairing"] = false
	else:
		sim.schedule(travel, &"patrol_arrive", {"unit": unit_id})


# ------------------------------------------------------------------ transporte

func _take_id() -> int:
	var i := _next_id
	_next_id += 1
	return i


func _send_by_runner(arrive_event: StringName, payload: Dictionary, distance: float) -> void:
	var delay: int = maxi(RUNNER_MIN_DELAY, int(ceil(distance / RUNNER_SPEED)))
	var p_loss := minf(RUNNER_LOSS_BASE + RUNNER_LOSS_PER_KM * distance / 1000.0, RUNNER_LOSS_MAX)
	var p := payload.duplicate()
	p["channel"] = &"runner"
	if sim.rng.chance(p_loss):
		sim.schedule(delay, &"msg_lost", {"what": arrive_event, "reason": &"runner_lost", "unit": p.get("unit", &"")})
	else:
		sim.schedule(delay, arrive_event, p)


## Un informe del frente al mando.
## `routine`: si la línea está cortada, los informes rutinarios no se envían (nadie gasta
## un corredor en "sin novedad"); los importantes salen por corredor.
func _send_report(unit_id: StringName, kind: StringName, extra: Dictionary, routine: bool) -> void:
	var u: Dictionary = units[unit_id]
	var pos := position_of(unit_id, sim.now)
	var payload := {
		"report_id": _take_id(),
		"unit": unit_id,
		"kind": kind,
		"observed_at": sim.now,
		"pos": pos,
		"strength": u["strength"],
		"status": u["status"],
		"extra": extra,
		"updates_belief": true,
	}
	if line_intact(unit_id):
		payload["channel"] = &"wire"
		sim.schedule(WIRE_DELAY, &"report_arrive", payload)
	elif routine:
		pass  # silencio
	else:
		_send_by_runner(&"report_arrive", payload, hq_pos.distance_to(pos))


# ------------------------------------------------------------------ manejadores

func _on_order_arrive(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	if d["channel"] == &"wire" and not line_intact(id):
		sim.schedule(0, &"msg_lost", {"what": &"order", "reason": &"line_cut", "unit": id})
		return
	var u: Dictionary = units[id]
	if u["strength"] <= 0:
		return
	var p := position_of(id, sim.now)
	u["serial"] += 1
	u["from"] = p
	u["depart"] = sim.now
	var kind: StringName = d["kind"]
	if kind == &"hold":
		u["to"] = p
		u["arrive"] = sim.now
		u["status"] = &"holding"
	else:
		var target: Vector2 = d["target"]
		var dur := int(ceil(p.distance_to(target) / UNIT_SPEED))
		u["to"] = target
		u["arrive"] = sim.now + dur
		u["status"] = &"advancing" if kind == &"advance" else &"retreating"
		sim.schedule(dur, &"unit_arrived", {"unit": id, "serial": u["serial"]})
	_send_report(id, &"ack", {"order_id": d["order_id"], "order": kind}, false)


func _on_unit_arrived(_s: Simulation, d: Dictionary) -> void:
	var u: Dictionary = units[d["unit"]]
	if u["serial"] != d["serial"]:
		return  # recibió otra orden mientras tanto
	u["status"] = &"holding"
	_send_report(d["unit"], &"arrived", {}, false)


func _on_sitrep_due(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	if units[id]["strength"] <= 0:
		return
	_send_report(id, &"sitrep", {}, true)
	sim.schedule(SITREP_INTERVAL, &"sitrep_due", d)


func _on_report_arrive(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	if d["channel"] == &"wire" and not line_intact(id):
		sim.schedule(0, &"msg_lost", {"what": &"report", "reason": &"line_cut", "unit": id})
		return
	if d["updates_belief"]:
		var b: Dictionary = belief[id]
		# Un corredor lento puede llegar después de un telegrama más reciente.
		if d["observed_at"] >= b["observed_at"]:
			b["pos"] = d["pos"]
			b["strength"] = d["strength"]
			b["status"] = d["status"]
			b["observed_at"] = d["observed_at"]
		b["received_at"] = sim.now
	var entry := d.duplicate()
	entry["received_at"] = sim.now
	inbox.append(entry)


func _on_line_cut(_s: Simulation, d: Dictionary) -> void:
	var ln: Dictionary = lines[d["unit"]]
	ln["intact"] = false
	ln["break_fraction"] = float(sim.rng.range_int(20, 80)) / 100.0


func _on_patrol_arrive(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	if lines[id]["intact"]:
		sim.schedule(0, &"line_checked", {"unit": id, "was_cut": false})
	else:
		sim.schedule(REPAIR_WORK, &"line_repaired", {"unit": id})


func _on_line_repaired(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	var ln: Dictionary = lines[id]
	ln["intact"] = true
	ln["repairing"] = false
	ln["break_fraction"] = -1.0
	_send_line_report(id, true)
	_send_report(id, &"sitrep", {}, true)


func _on_line_checked(_s: Simulation, d: Dictionary) -> void:
	lines[d["unit"]]["repairing"] = false
	_send_line_report(d["unit"], false)


func _send_line_report(unit_id: StringName, was_cut: bool) -> void:
	sim.schedule(WIRE_DELAY, &"report_arrive", {
		"report_id": _take_id(),
		"unit": unit_id,
		"kind": &"line_check",
		"observed_at": sim.now,
		"pos": hq_pos,
		"strength": 0,
		"status": &"",
		"extra": {"was_cut": was_cut},
		"updates_belief": false,
		"channel": &"wire",
	})


func _on_unit_hit(_s: Simulation, d: Dictionary) -> void:
	var u: Dictionary = units[d["unit"]]
	var losses: int = mini(d["losses"], u["strength"])
	u["strength"] -= losses
	if losses >= CASUALTY_REPORT_MIN:
		_send_report(d["unit"], &"casualties", {"losses": losses}, false)
