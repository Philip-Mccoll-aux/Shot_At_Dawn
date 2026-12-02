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
const MOVE_TICK := 10  # s: las unidades avanzan por tramos y la velocidad se recalcula en cada uno

var sim: Simulation
var hq_pos := Vector2.ZERO
var units: Dictionary = {}  # id -> Dictionary (verdad)
var lines: Dictionary = {}  # unit_id -> {intact, length, repairing, break_fraction}
var belief: Dictionary = {}  # unit_id -> {pos, strength, status, observed_at, received_at}
var inbox: Array = []  # reportes recibidos por el mando, en orden de llegada
var commands: Array = []  # registro de comandos del jugador: {t, name, args}
var sent_orders: Array = []  # lo que el jugador sabe que envió: {order_id, unit, kind, channel, sent_at}
## Desde dónde ve el jugador: [{pos, radius}]. Por defecto, el puesto de mando.
var observers: Array = []
## Multiplicador de velocidad de una unidad en una posición (alambradas, unidad clavada...). Lo fija la batalla.
var speed_factor: Callable = func(_id: StringName, _pos: Vector2) -> float: return 1.0
## Comandos que añaden otros módulos (la batalla): nombre -> Callable(args).
var command_handlers: Dictionary = {}
## Órdenes especiales que define la batalla (a saltos, consolidar, bombarderos...): tipo -> Callable(id) -> bool.
## Viajan como cualquier orden (línea o corredor) y se aplican al llegar.
var order_handlers: Dictionary = {}
## Puntos de paso (la batalla los define para que una unidad rodee un hueco de alambrada...): recibe
## (id, posición, destino) y devuelve a dónde apuntar ahora. Por defecto, al destino.
var target_adjust: Callable = func(_id: StringName, _pos: Vector2, target: Vector2) -> Vector2: return target
## Quién va a pie por el campo con un mensaje o a revisar una línea (solo para dibujarlo; la sim ya decidió
## si llega). {kind: runner|patrol, unit, from, to, depart, arrive, lost, stop_at (-1 o hasta cuándo se queda)}
var transit: Array = []
## Lo que pasó con las comunicaciones, lo supiera o no el jugador (para el balance final):
## {t, kind: line_cut|line_repaired|msg_lost|patrol_lost, unit, ...}
var history: Array = []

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
	sim.on(&"move_step", _on_move_step)
	sim.on(&"msg_lost", func(_s: Simulation, d: Dictionary) -> void:
		history.append({"t": sim.now, "kind": &"msg_lost", "unit": d.get("unit", &""), "what": d["what"], "reason": d["reason"]}))
	sim.on(&"patrol_lost", func(_s: Simulation, d: Dictionary) -> void:
		lines[d["unit"]]["repairing"] = false
		history.append({"t": sim.now, "kind": &"patrol_lost", "unit": d["unit"]}))
	observers = [{"pos": hq_pos, "radius": VISION_RADIUS}]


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
		"target": pos,
		"side": &"british",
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
		if is_friendly(id):
			sim.schedule(SITREP_INTERVAL, &"sitrep_due", {"unit": id})


# ------------------------------------------------------------------ consultas

## Dónde va (o dónde quedó) alguien de `transit` en el instante `t`. Un corredor perdido cae a mitad de
## camino (dónde exactamente es cosmético, sale de un hash: no gasta azar de la sim).
static func transit_pos(m: Dictionary, t: float) -> Vector2:
	var span := maxf(float(m["arrive"]) - float(m["depart"]), 1.0)
	var f := clampf((t - float(m["depart"])) / span, 0.0, 1.0)
	if m["lost"]:
		f = minf(f, transit_fall_fraction(m))
	return (m["from"] as Vector2).lerp(m["to"], f)


static func transit_fall_fraction(m: Dictionary) -> float:
	return 0.25 + 0.6 * fposmod(float(m["depart"]) * 0.618034 + (m["from"] as Vector2).x * 0.0137, 1.0)


## Instante en que cae (si se pierde) o en que termina su recorrido.
static func transit_end(m: Dictionary) -> float:
	if m["lost"]:
		return float(m["depart"]) + (float(m["arrive"]) - float(m["depart"])) * transit_fall_fraction(m)
	return maxf(float(m["arrive"]), float(m["stop_at"]))


## `t` puede ser fraccionario para que la vista se mueva con fluidez.
func position_of(unit_id: StringName, t: float) -> Vector2:
	var u: Dictionary = units[unit_id]
	if t >= u["arrive"] or u["arrive"] <= u["depart"]:
		return u["to"]
	var f := (t - float(u["depart"])) / float(u["arrive"] - u["depart"])
	return (u["from"] as Vector2).lerp(u["to"], f)


func is_visible(unit_id: StringName) -> bool:
	return point_visible(position_of(unit_id, sim.now))


## ¿Ve el jugador este punto desde algún puesto de observación?
func point_visible(p: Vector2) -> bool:
	for o: Dictionary in observers:
		if (o["pos"] as Vector2).distance_to(p) <= float(o["radius"]):
			return true
	return false


func is_friendly(unit_id: StringName) -> bool:
	return units[unit_id].get("side", &"british") == &"british"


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
			_issue_order(args["unit"], args["kind"], args.get("channel", &"wire"), args.get("target", null))
		&"patrol_line":
			_dispatch_patrol(args["unit"])
		_:
			if command_handlers.has(name):
				(command_handlers[name] as Callable).call(args)
			else:
				push_error("comando desconocido: %s" % name)


func _issue_order(unit_id: StringName, kind: StringName, channel: StringName, at: Variant = null) -> void:
	var u: Dictionary = units[unit_id]
	var target: Vector2
	match kind:
		&"advance": target = u["objective"]
		&"advance_to": target = at if at != null else u["objective"]  # «avanzar aquí»
		&"retreat": target = u["home"]
		&"route": target = (at as Array)[0]  # un recorrido trazado a dedo: el primer punto ahora, el resto al llegar
		_: target = position_of(unit_id, sim.now)  # hold: se queda donde esté al recibirla
	var payload := {
		"order_id": _take_id(),
		"unit": unit_id,
		"kind": kind,
		"target": target,
		"issued_at": sim.now,
		"channel": channel,
	}
	if kind == &"route":
		payload["route"] = (at as Array).slice(1)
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
		_send_by_runner(&"order_arrive", payload, hq_pos, position_of(unit_id, sim.now))


func _dispatch_patrol(unit_id: StringName) -> void:
	var ln: Dictionary = lines[unit_id]
	if ln["repairing"]:
		return
	ln["repairing"] = true
	var travel := int(ceil(float(ln["length"]) / PATROL_SPEED))
	# Una sola tirada, siempre: el orden del RNG no depende del estado de la línea.
	var lost := sim.rng.chance(PATROL_LOSS)
	var home: Vector2 = units[unit_id]["home"]
	var bf: float = ln["break_fraction"]
	# La patrulla recorre la línea; si está cortada, se queda reparando en la rotura.
	var dest := hq_pos.lerp(home, bf) if not ln["intact"] and bf >= 0.0 else home
	transit.append({"kind": &"patrol", "unit": unit_id, "from": hq_pos, "to": dest, "depart": sim.now,
		"arrive": sim.now + travel, "lost": lost, "stop_at": sim.now + travel + (REPAIR_WORK if not ln["intact"] else 0)})
	if lost:
		sim.schedule(travel, &"patrol_lost", {"unit": unit_id})
	else:
		sim.schedule(travel, &"patrol_arrive", {"unit": unit_id})


# ------------------------------------------------------------------ transporte

func _take_id() -> int:
	var i := _next_id
	_next_id += 1
	return i


func _send_by_runner(arrive_event: StringName, payload: Dictionary, from: Vector2, to: Vector2) -> void:
	var distance := from.distance_to(to)
	var delay: int = maxi(RUNNER_MIN_DELAY, int(ceil(distance / RUNNER_SPEED)))
	var p_loss := minf(RUNNER_LOSS_BASE + RUNNER_LOSS_PER_KM * distance / 1000.0, RUNNER_LOSS_MAX)
	var p := payload.duplicate()
	p["channel"] = &"runner"
	var lost := sim.rng.chance(p_loss)
	transit.append({"kind": &"runner", "unit": p.get("unit", &""), "from": from, "to": to, "depart": sim.now,
		"arrive": sim.now + delay, "lost": lost, "stop_at": -1})
	if lost:
		sim.schedule(delay, &"msg_lost", {"what": arrive_event, "reason": &"runner_lost", "unit": p.get("unit", &"")})
	else:
		sim.schedule(delay, arrive_event, p)


## Un informe del frente al mando.
## `routine`: si la línea está cortada, los informes rutinarios no se envían (nadie gasta
## un corredor en "sin novedad"); los importantes salen por corredor.
func _send_report(unit_id: StringName, kind: StringName, extra: Dictionary, routine: bool) -> void:
	if not is_friendly(unit_id):
		return  # el enemigo no informa al jugador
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
		_send_by_runner(&"report_arrive", payload, pos, hq_pos)


# ------------------------------------------------------------------ manejadores

func _on_order_arrive(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	if d["channel"] == &"wire" and not line_intact(id):
		sim.schedule(0, &"msg_lost", {"what": &"order", "reason": &"line_cut", "unit": id})
		return
	if _apply_order(id, d["kind"], d["target"], d.get("route", [])):
		_send_report(id, &"ack", {"order_id": d["order_id"], "order": d["kind"]}, false)


## Aplica una orden que ya llegó a la unidad. Devuelve false si la unidad ya no existe.
func _apply_order(id: StringName, kind: StringName, target: Vector2, route: Array = []) -> bool:
	if units[id]["strength"] <= 0:
		return false
	units[id]["route"] = []  # una orden nueva anula el recorrido trazado
	if kind == &"route":
		move_unit(id, target, &"advancing")
		units[id]["route"] = route
		return true
	if order_handlers.has(kind):
		return (order_handlers[kind] as Callable).call(id)
	if kind == &"hold":
		halt(id, &"holding")
	else:
		move_unit(id, target, &"retreating" if kind == &"retreat" else &"advancing")
	return true


## Orden sin mensaje: el silbato de la hora cero, acordada de antemano. Informa de que se cumplió.
func order_direct(id: StringName, kind: StringName, target: Variant = null) -> void:
	var t: Vector2 = target if target != null else units[id]["objective"]
	if _apply_order(id, kind, t):
		_send_report(id, &"zero_hour", {}, false)


## Informe importante de una unidad (lo usa la batalla: clavados, en retirada, trinchera tomada...).
func report(id: StringName, kind: StringName, extra: Dictionary = {}) -> void:
	_send_report(id, kind, extra, false)


## Un informe que no va por la línea ni por corredor (paloma, bengala): llega tras `delay` s si no se pierde.
## Sin `with_strength` no dice cuántos quedan (una bengala solo dice dónde y qué).
func report_via(id: StringName, kind: StringName, channel: StringName, delay: int, lost: bool, with_strength: bool) -> void:
	var u: Dictionary = units[id]
	var payload := {
		"report_id": _take_id(), "unit": id, "kind": kind, "observed_at": sim.now,
		"pos": position_of(id, sim.now), "strength": u["strength"] if with_strength else belief[id]["strength"],
		"status": u["status"], "extra": {}, "updates_belief": true, "channel": channel,
	}
	if lost:
		sim.schedule(delay, &"msg_lost", {"what": &"report", "reason": StringName(String(channel) + "_lost"), "unit": id})
	else:
		sim.schedule(delay, &"report_arrive", payload)


## Pone una unidad en marcha hacia `target` (por tramos; ver `_step`).
func move_unit(id: StringName, target: Vector2, status: StringName) -> void:
	var u: Dictionary = units[id]
	var p := position_of(id, sim.now)
	u["serial"] += 1
	u["from"] = p
	u["to"] = p
	u["depart"] = sim.now
	u["arrive"] = sim.now
	u["target"] = target
	u["status"] = status
	_step(id)


## Detiene una unidad donde esté.
func halt(id: StringName, status: StringName = &"holding") -> void:
	var u: Dictionary = units[id]
	var p := position_of(id, sim.now)
	u["serial"] += 1
	u["from"] = p
	u["to"] = p
	u["depart"] = sim.now
	u["arrive"] = sim.now
	u["target"] = p
	u["status"] = status


func _on_move_step(_s: Simulation, d: Dictionary) -> void:
	if units[d["unit"]]["serial"] == d["serial"]:
		_step(d["unit"])


## Un tramo de marcha: la velocidad sale de `speed_factor` (alambradas, clavados, huida).
func _step(id: StringName) -> void:
	var u: Dictionary = units[id]
	var p := position_of(id, sim.now)
	var real_target: Vector2 = u["target"]
	var target: Vector2 = target_adjust.call(id, p, real_target)
	var remaining := p.distance_to(target)
	if target != real_target and remaining < 0.5:
		target = real_target
		remaining = p.distance_to(target)
	u["from"] = p
	u["depart"] = sim.now
	if remaining < 0.5:
		u["to"] = target
		u["arrive"] = sim.now
		sim.schedule(0, &"unit_arrived", {"unit": id, "serial": u["serial"]})
		return
	var speed := UNIT_SPEED * float(speed_factor.call(id, p))
	if speed <= 0.001:
		u["to"] = p
		u["arrive"] = sim.now
		sim.schedule(MOVE_TICK, &"move_step", {"unit": id, "serial": u["serial"]})
		return
	if speed * MOVE_TICK >= remaining:
		var dur := maxi(1, int(ceil(remaining / speed)))
		u["to"] = target
		u["arrive"] = sim.now + dur
		sim.schedule(dur, &"unit_arrived", {"unit": id, "serial": u["serial"]})
	else:
		u["to"] = p + (target - p).normalized() * speed * MOVE_TICK
		u["arrive"] = sim.now + MOVE_TICK
		sim.schedule(MOVE_TICK, &"move_step", {"unit": id, "serial": u["serial"]})


func _on_unit_arrived(_s: Simulation, d: Dictionary) -> void:
	var u: Dictionary = units[d["unit"]]
	if u["serial"] != d["serial"]:
		return  # recibió otra orden mientras tanto
	var route: Array = u.get("route", [])
	if not route.is_empty() and u["status"] == &"advancing":
		var nxt: Vector2 = route.pop_front()  # el siguiente punto del recorrido trazado
		u["route"] = route
		move_unit(d["unit"], nxt, &"advancing")
		return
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
	if not ln["intact"]:
		return  # ya estaba cortada: sigue la primera rotura
	ln["intact"] = false
	ln["break_fraction"] = float(sim.rng.range_int(20, 80)) / 100.0
	history.append({"t": sim.now, "kind": &"line_cut", "unit": d["unit"],
		"pos": hq_pos.lerp(units[d["unit"]]["home"], ln["break_fraction"])})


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
	history.append({"t": sim.now, "kind": &"line_repaired", "unit": id})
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
