class_name Battle
extends RefCounted
## La batalla del 1 de julio en el sector del VIII Cuerpo (porción jugable).
##
## Lo que modela, en pasos de TICK segundos y con el azar de la simulación (determinista):
##  - Barrera de artillería sobre la trinchera alemana hasta la hora de levantarla. Mientras cae, los
##    alemanes están en los refugios (no disparan) y la alambrada se corta... poco. Al levantarse tardan
##    RECOVER segundos en montar las ametralladoras: la «carrera hacia el parapeto».
##  - Fuego alemán (ametralladoras y fusiles) sobre los británicos a su alcance, según exposición:
##    en campo abierto, en la alambrada (amontonados en los huecos), clavados en el suelo o en trinchera.
##  - Moral: baja con las bajas y bajo el fuego. Por debajo de PIN_MORALE una unidad que avanza se tira
##    al suelo (clavada); por debajo de ROUT_MORALE huye hacia su trinchera y hay hombres detenidos.
##  - Asalto al llegar a la trinchera: lo decide la fuerza efectiva de ambos (moral, refugios, trinchera).
##    Una trinchera tomada recibe un contraataque alemán una hora después: hay que reforzarla.
##  - Fuego propio si se llama artillería con hombres cerca de la trinchera alemana.
##  - Contrabatería alemana tras la hora cero sobre tierra de nadie y la trinchera británica, que además
##    corta líneas de telégrafo.
##  - Plan previo (hora de levantar la barrera, quién asalta con el silbato) y órdenes de artillería
##    durante la batalla (levantar la barrera, misiones de fuego con munición limitada).
## Los informes al jugador salen por `Comms` (con su retardo, o perdidos con la línea cortada).

const TICK := 10
const ZERO_HOUR := 5400  # 07:30 (la sim empieza a las 06:00)
const DAY_END := 19800  # 11:30
const RECOVER_MIN := 60  # s que tardan los alemanes en salir de los refugios tras la barrera:
const RECOVER_MAX := 200  # al azar por sector, y el jugador no lo sabe
const FLANK_MGS := 1.0  # ametralladoras de flanqueo que la barrera sobre la trinchera no cubre
const PINNED_CRAWL_BACK := 2400  # s clavados tras los cuales vuelven arrastrándose a su trinchera
const COUNTER_STRONG := 2400  # s de contrabatería intensa tras la hora cero; luego amaina
const MG_RANGE := 900.0
const RIFLE_RANGE := 450.0
const ASSAULT_RANGE := 70.0
const MG_RATE := 2.2  # bajas por ametralladora y paso, a corta distancia, contra hombres al descubierto
const RIFLE_RATE := 0.35  # bajas por cada 100 fusiles y paso
const BRIT_FIRE := 0.6  # bajas alemanas por cada 100 fusiles británicos y paso (antes de la exposición)
const FRIENDLY_RANGE := 110.0  # a menos de esto de la trinchera bombardeada, el fuego propio alcanza
const WIRE_CUT_PER_TICK := 0.0004
const COUNTER_START := ZERO_HOUR + 90
const PIN_MORALE := 35.0
const ROUT_MORALE := 15.0
const RALLY_MORALE := 40.0
const LIFT_DELAY := 60  # s desde la orden hasta que las baterías levantan
const MISSION_PREP := 120
const MISSION_LENGTH := 600
const COUNTERATTACK_AFTER := 3600
const SUPPORT_DELAY := 900  # el relevo tarda en cruzar la tierra de nadie
const HOLD_STRENGTH := 300  # hombres necesarios para rechazar el contraataque
const CASUALTY_REPORT_EVERY := 80
const TRENCH_TOL := 40.0  # a menos de esto de la línea de su trinchera, una unidad está «en su trinchera»
const LIFT_CHOICES := [5100, 5400, 5550, 5700, 5850]  # 07:25, 07:30, 07:32:30, 07:35, 07:37:30
## La mina bajo la trinchera alemana del sector 1 (como la de Hawthorn Ridge, que estalló a las 07:20,
## diez minutos antes de la hora cero, y puso en guardia a los alemanes). 0 = no se vuela.
const MINE_CHOICES := [5400 - 600, 5400 - 120, 0]  # 07:20, 07:28, no
const MINE_KILL := 0.12  # parte de la guarnición del sector que muere en la explosión
const QUIET_FROM := ZERO_HOUR + 3600  # desde aquí, si no pasa nada durante QUIET_END, el ataque termina
const QUIET_END := 900
const LIE_OUT_AT := ZERO_HOUR - 900  # 07:15: los que salen antes se tumban en tierra de nadie
const LIE_OUT_FRACTION := 0.45  # qué parte de tierra de nadie cruzan antes de tumbarse
# Plan y órdenes del bloque D
const SMOKE_FROM := ZERO_HOUR - 180  # la cortina de humo se lanza 3 min antes de la hora cero
const SMOKE_TO := ZERO_HOUR + 900  # y dura un cuarto de hora
const SMOKE_FIRE := 0.45  # fuego alemán a más de 150 m a través del humo
const SMOKE_FLANK := 0.3  # las ametralladoras de flanqueo apenas ven
const SMOKE_ALERT := 0.75  # pero el humo anuncia el ataque: salen antes de los refugios
const RUSH_SPEED := 0.7  # a saltos: de cráter en cráter, más lento...
const RUSH_EXPOSURE := 0.6  # ...pero mucho menos expuestos
const WIRE_FIRE_CUT := 0.3  # una hora más de fuego sobre la alambrada (gasta una misión)
const CONSOLIDATE_TIME := 900  # s cavando y montando sacos en la trinchera tomada
const DUG_IN_HOLD := 0.6  # con la trinchera consolidada basta con esta parte de HOLD_STRENGTH
const BOMBERS_RANGE := 170.0  # a menos de esto de la trinchera alemana pueden ir los bombarderos
const BOMBERS_MEN := 30  # hombres que se juegan en el asalto con granadas
const BOMBERS_BONUS := 0.55  # la defensa cuenta menos ante un ataque por los ramales con granadas
const BOMBERS_COOLDOWN := 600
const RESERVE_COMPANIES := 2  # compañías de la reserva de brigada que se pueden mandar
const COMPANY_MEN := 150
const COMPANY_SPEED := 0.9  # m/s cargando material por las trincheras de comunicación
const PIGEONS := 2  # palomas que lleva cada batallón
const PIGEON_DELAY := 480  # s hasta el palomar del cuartel
const PIGEON_LOSS := 10  # %
const FLARES := 3  # bengalas por batallón
const FLARE_SEEN := 1500.0  # a menos de esto de un observador la bengala se ve
const FLARE_DELAY := 20
const GAP_HALF := 14.0  # m a cada lado del centro de un hueco en la alambrada
const GAP_WIRE := 0.3  # por un hueco, la alambrada frena un 30 % de lo normal
const GAP_SEEK_FROM := 330.0  # a esta distancia de la trinchera alemana empiezan a buscar un hueco
const ROUTE_MAX := 8
const WOUNDED_SHARE := 0.55  # parte de las bajas que son heridos que se pueden evacuar
const STRETCHER_MIN := 25  # menos heridos que esto no merece la pena sacar camilleros
const STRETCHER_MORALE := 0.3  # moral que se gana por herido evacuado (máx. STRETCHER_CAP)
const STRETCHER_CAP := 25.0
const STRETCHER_COOLDOWN := 900
const STRETCHER_LOSS := 0.02  # los camilleros también caen: parte de los evacuados

var comms: Comms
var sim: Simulation
var sectors: Dictionary = {}
var plan: Dictionary = {"lift": {}, "assault": {}, "lie_out": {}, "mine": MINE_CHOICES[0], "smoke": {}, "rushes": {}, "wire_fire": {}, "routes": {}}
var reserve_left: int = RESERVE_COMPANIES
var craters: Array = []  # {pos: Vector2, scale} del mapa: los hombres los aprovechan al avanzar
const CRATER_COVER := 0.8
var mine_sector_id: StringName = &""  # sector con mina (vacío = el primero)
var mine_done := false
var mine_pos := Vector2.ZERO
var _quiet_since: int = -1
var started := false  # ¿pasó la hora cero?
var ended := false
var result: Dictionary = {}
var detained: int = 0  # hombres detenidos por huir: los casos del consejo de guerra
var events: Array = []  # hechos notables para el resumen final: {t, kind, unit, sector}
var friendly_fire_losses: int = 0


func _init(comms_: Comms) -> void:
	comms = comms_
	sim = comms.sim
	sim.on(&"battle_tick", _on_tick)
	sim.on(&"zero_hour", _on_zero_hour)
	sim.on(&"battle_end", func(_s: Simulation, _d: Dictionary) -> void: end_battle(&"day_end"))
	sim.on(&"counterattack", _on_counterattack)
	sim.on(&"support_up", func(_s: Simulation, d: Dictionary) -> void:
		if not ended and sectors[d["sector"]]["captured"]:
			_support_follows(d["sector"], d["taker"]))
	sim.on(&"lie_out", _on_lie_out)
	comms.speed_factor = speed_factor
	comms.target_adjust = _adjust_target
	comms.command_handlers[&"plan_lift"] = _cmd_plan_lift
	comms.command_handlers[&"plan_assault"] = _cmd_plan_assault
	comms.command_handlers[&"plan_lie_out"] = _cmd_plan_lie_out
	comms.command_handlers[&"plan_mine"] = _cmd_plan_mine
	comms.command_handlers[&"lift_barrage"] = _cmd_lift
	comms.command_handlers[&"fire_mission"] = _cmd_fire_mission
	comms.command_handlers[&"end_day"] = func(_a: Dictionary) -> void: end_battle(&"called_off")
	comms.command_handlers[&"plan_smoke"] = _cmd_plan_smoke
	comms.command_handlers[&"plan_rushes"] = _cmd_plan_rushes
	comms.command_handlers[&"plan_wire_fire"] = _cmd_plan_wire_fire
	comms.command_handlers[&"plan_route"] = _cmd_plan_route
	comms.command_handlers[&"reinforce"] = _cmd_reinforce
	comms.command_handlers[&"pigeon"] = _cmd_pigeon
	comms.command_handlers[&"flare"] = _cmd_flare
	comms.order_handlers[&"rushes"] = _order_rushes
	comms.order_handlers[&"consolidate"] = _order_consolidate
	comms.order_handlers[&"bombers"] = _order_bombers
	comms.order_handlers[&"stretchers"] = _order_stretchers
	sim.on(&"reinforce_arrive", _on_reinforce_arrive)


# ------------------------------------------------------------------ construcción

## `geom`: {"id", "brit_x", "german_x", "z0", "z1"} (de MapLayout.SECTORS); `german`: unidad alemana.
func add_sector(geom: Dictionary, german: StringName, wire: float, shells: int = 3) -> void:
	var id: StringName = StringName(geom["id"])
	sectors[id] = {
		"id": id, "german": german,
		"brit_x": float(geom["brit_x"]), "german_x": float(geom["german_x"]),
		"z0": float(geom["z0"]), "z1": float(geom["z1"]),
		"wire": wire, "gaps": geom.get("gaps", []), "lift_at": ZERO_HOUR, "mission_from": -1, "mission_to": -1,
		"shells": shells, "captured": false, "captured_at": -1, "german_pos": comms.units[german]["home"],
		"recover": sim.rng.range_int(RECOVER_MIN, RECOVER_MAX),
	}
	plan["lift"][id] = ZERO_HOUR


func start() -> void:
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		u["morale"] = 100.0
		u["routed"] = false
		u["loss_acc"] = 0
		u["assaulted_at"] = -100000
		u["ff_reported_at"] = -100000
		u["pinned_at"] = -1
		u["crawling"] = false
		u["rushes"] = false
		u["consolidating_at"] = -1
		u["bombers_at"] = -100000
		u["wounded"] = 0
		u["stretchers_at"] = -100000
		u["pigeons"] = PIGEONS
		u["flares"] = FLARES
		if comms.is_friendly(id) and not plan["assault"].has(id):
			plan["assault"][id] = u.get("assault", false)
	sim.schedule(TICK, &"battle_tick", {})
	sim.schedule(LIE_OUT_AT, &"lie_out", {})
	sim.schedule(ZERO_HOUR, &"zero_hour", {})
	sim.schedule(DAY_END, &"battle_end", {})


# ------------------------------------------------------------------ consultas

func sector_of(id: StringName) -> Dictionary:
	var u: Dictionary = comms.units[id]
	return sectors.get(u.get("sector", u.get("front", &"")), {})


func barrage_active(sector: StringName) -> bool:
	var s: Dictionary = sectors[sector]
	var t := sim.now
	return t < int(s["lift_at"]) or (t >= int(s["mission_from"]) and t < int(s["mission_to"]))


## Los alemanes siguen en los refugios: bajo la barrera o sin haber tenido tiempo de montar las ametralladoras.
func german_suppressed(sector: StringName) -> bool:
	if barrage_active(sector):
		return true
	var s: Dictionary = sectors[sector]
	var last_end := -1000000
	if sim.now >= int(s["lift_at"]):
		last_end = int(s["lift_at"])
	if int(s["mission_to"]) > 0 and sim.now >= int(s["mission_to"]):
		last_end = maxi(last_end, int(s["mission_to"]))
	return sim.now < last_end + int(s["recover"])


## ¿Están disparando las ametralladoras alemanas de este sector? (para la vista)
func german_firing(sector: StringName) -> bool:
	var g: Dictionary = comms.units[sectors[sector]["german"]]
	return not german_suppressed(sector) and not g["routed"] and g["strength"] > 0


func counter_barrage_active() -> bool:
	return sim.now >= COUNTER_START and not ended


func in_wire(sector: Dictionary, p: Vector2) -> bool:
	var gx: float = sector["german_x"]
	return p.x >= gx - 105.0 and p.x <= gx - 55.0


func in_sector_band(sector: Dictionary, p: Vector2) -> bool:
	return p.y >= float(sector["z0"]) - 200.0 and p.y <= float(sector["z1"]) + 200.0 \
		and p.x >= float(sector["brit_x"]) - 160.0 and p.x <= float(sector["german_x"]) + 60.0


## Velocidad relativa de una unidad: la alambrada frena, clavados no avanzan, en huida corren.
func speed_factor(id: StringName, p: Vector2) -> float:
	var u: Dictionary = comms.units[id]
	if u.get("routed", false):
		return 1.3
	if u.get("crawling", false):
		return 0.4
	if u["status"] == &"pinned":
		return 0.0
	var s := sector_of(id)
	if not s.is_empty() and comms.is_friendly(id) and in_wire(s, p):
		var w := float(s["wire"])
		if _near_gap(s, p.y) < GAP_HALF:
			w *= GAP_WIRE  # por un hueco, la alambrada apenas frena
		return maxf(0.15, 1.0 - 0.8 * w)
	if u.get("rushes", false) and u["status"] == &"advancing":
		return RUSH_SPEED
	return 1.0


## Qué parte del fuego recibe una unidad según dónde y cómo está.
func exposure(id: StringName, p: Vector2) -> float:
	var u: Dictionary = comms.units[id]
	var s := sector_of(id)
	if u["status"] == &"pinned":
		return 0.05  # pegados al suelo en los cráteres
	if u.get("crawling", false):
		return 0.15  # volviendo a rastras de cráter en cráter
	if not s.is_empty():
		if absf(p.x - float(s["brit_x"])) < TRENCH_TOL and u["status"] == &"holding":
			return 0.1  # en la trinchera propia (también los que llegaron huyendo)
		if s["captured"] and absf(p.x - float(s["german_x"])) < 35.0:
			return 0.07 if dug_in(id) else 0.15  # consolidada: parapeto vuelto hacia el enemigo y sacos
	if u.get("routed", false):
		return 0.7  # huyendo, de espaldas, al descubierto
	if not s.is_empty() and in_wire(s, p):
		return 1.3  # amontonados en los huecos de la alambrada
	if u["status"] == &"holding":
		return 0.4  # quietos en campo abierto, aprovechando los cráteres
	if u.get("rushes", false):
		return RUSH_EXPOSURE
	if u["status"] == &"advancing" and _in_crater(p):
		return CRATER_COVER  # a saltos: la mayor parte del tiempo, pegados al suelo
	return 1.0


func _in_crater(p: Vector2) -> bool:
	for c in craters:
		var r: float = float(c["scale"]) + 3.0
		if p.distance_squared_to(c["pos"]) < r * r:
			return true
	return false


## ¿Cubre el humo este sector ahora?
func smoke_active(sector: StringName) -> bool:
	return bool(plan["smoke"].get(sector, false)) and sim.now >= SMOKE_FROM and sim.now < SMOKE_TO


## ¿Tiene esta unidad la trinchera consolidada (cavó y montó sacos el tiempo suficiente)?
func dug_in(id: StringName) -> bool:
	var u: Dictionary = comms.units[id]
	return int(u.get("consolidating_at", -1)) >= 0 and u["status"] == &"holding" \
		and sim.now - int(u["consolidating_at"]) >= CONSOLIDATE_TIME


## Distancia (m) en z desde `z` al centro del hueco de alambrada más cercano (INF si no hay).
func _near_gap(s: Dictionary, z: float) -> float:
	var best := INF
	for g in s.get("gaps", []):
		best = minf(best, absf(float(g) - z))
	return best


## La iniciativa de los hombres sobre el terreno: una unidad al ataque que se acerca a la alambrada
## se desvía hacia el hueco más cercano (si el sector los tiene) antes de entrar en ella.
func _adjust_target(id: StringName, p: Vector2, target: Vector2) -> Vector2:
	var u: Dictionary = comms.units[id]
	if u["status"] != &"advancing" or u.get("routed", false) or not comms.is_friendly(id):
		return target
	var s := sector_of(id)
	if s.is_empty() or (s.get("gaps", []) as Array).is_empty():
		return target
	var gx: float = s["german_x"]
	if p.x > gx - GAP_SEEK_FROM and p.x < gx - 109.0 and target.x > gx - 105.0 and _near_gap(s, p.y) > 10.0:
		var best_z := 0.0
		var best_d := INF
		for g in s["gaps"]:
			var d := absf(float(g) - p.y)
			if d < best_d:
				best_d = d
				best_z = float(g)
		return Vector2(gx - 112.0, best_z)
	return target


func british_strength() -> int:
	var n := 0
	for id in comms.units:
		if comms.is_friendly(id):
			n += int(comms.units[id]["strength"])
	return n


func british_start() -> int:
	var n := 0
	for id in comms.units:
		if comms.is_friendly(id):
			n += int(comms.units[id]["start_strength"])
	return n


func captured_count() -> int:
	var n := 0
	for s in sectors:
		if sectors[s]["captured"]:
			n += 1
	return n


func state_digest() -> int:
	return hash([comms.state_digest(), var_to_str(sectors), var_to_str(plan), var_to_str(result), detained, started, ended, reserve_left])


# ------------------------------------------------------------------ comandos

func _cmd_plan_lift(a: Dictionary) -> void:
	var sid: StringName = StringName(a["sector"])
	if started or not sectors.has(sid):
		return
	var t := clampi(int(a["t"]), ZERO_HOUR - 900, ZERO_HOUR + 900)
	sectors[sid]["lift_at"] = t
	plan["lift"][sid] = t


func _cmd_plan_assault(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if started or not comms.units.has(id) or not comms.is_friendly(id):
		return
	plan["assault"][id] = bool(a["on"])


## Salir antes de la hora cero y tumbarse en tierra de nadie (lo hizo alguna división el 1 de julio).
## Solo antes de las 07:15.
func _cmd_plan_lie_out(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if sim.now >= LIE_OUT_AT or not comms.units.has(id) or not comms.is_friendly(id):
		return
	plan["lie_out"][id] = bool(a["on"])


## Hora de volar la mina (una de MINE_CHOICES). Solo antes de que estalle y antes de la hora cero.
func _cmd_plan_mine(a: Dictionary) -> void:
	var t := int(a["t"])
	if started or mine_done or not t in MINE_CHOICES or (t > 0 and t <= sim.now):
		return
	plan["mine"] = t


## Cortina de humo sobre tierra de nadie en un sector (como en Gommecourt).
## Recorrido trazado a dedo para un batallón (hasta ROUTE_MAX puntos; el último es dónde se posiciona).
## Vacío = sin recorrido (va en línea recta al objetivo).
func _cmd_plan_route(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if started or not comms.units.has(id) or not comms.is_friendly(id):
		return
	var pts: Array[Vector2] = []
	for p in a.get("points", []):
		if pts.size() < ROUTE_MAX:
			pts.append(p)
	if pts.is_empty():
		plan["routes"].erase(id)
	else:
		plan["routes"][id] = pts


func _cmd_plan_smoke(a: Dictionary) -> void:
	var sid: StringName = StringName(a["sector"])
	if started or not sectors.has(sid):
		return
	plan["smoke"][sid] = bool(a["on"])


## Avanzar a saltos desde la hora cero, en vez de al paso en línea.
func _cmd_plan_rushes(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if started or not comms.units.has(id) or not comms.is_friendly(id):
		return
	plan["rushes"][id] = bool(a["on"])


## Una hora más de fuego contra la alambrada antes del ataque. Gasta una misión de fuego del sector.
func _cmd_plan_wire_fire(a: Dictionary) -> void:
	var sid: StringName = StringName(a["sector"])
	if started or not sectors.has(sid):
		return
	plan["wire_fire"][sid] = bool(a["on"])


## Una compañía de la reserva de brigada sale del puesto de mando hacia donde está la unidad.
func _cmd_reinforce(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if ended or reserve_left <= 0 or not comms.units.has(id) or not comms.is_friendly(id) or comms.units[id]["strength"] <= 0:
		return
	reserve_left -= 1
	var to := comms.position_of(id, sim.now)
	var travel := maxi(60, int(ceil(comms.hq_pos.distance_to(to) / COMPANY_SPEED)))
	comms.transit.append({"kind": &"reinforce", "unit": id, "from": comms.hq_pos, "to": to, "depart": sim.now,
		"arrive": sim.now + travel, "lost": false, "stop_at": -1})
	sim.schedule(travel, &"reinforce_arrive", {"unit": id})


func _on_reinforce_arrive(_s: Simulation, d: Dictionary) -> void:
	var id: StringName = d["unit"]
	var u: Dictionary = comms.units[id]
	if ended or int(u["strength"]) <= 0:
		return
	u["strength"] = int(u["strength"]) + COMPANY_MEN
	u["morale"] = minf(100.0, float(u["morale"]) + 20.0)
	if u["routed"]:
		u["routed"] = false
	comms.report(id, &"reinforced", {"men": COMPANY_MEN})
	events.append({"t": sim.now, "kind": &"reinforced", "unit": id, "pos": comms.position_of(id, sim.now)})


## El batallón suelta una paloma con su informe: llega aunque la línea esté cortada.
func _cmd_pigeon(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if not comms.units.has(id) or not comms.is_friendly(id) or int(comms.units[id].get("pigeons", 0)) <= 0 or comms.units[id]["strength"] <= 0:
		return
	comms.units[id]["pigeons"] = int(comms.units[id]["pigeons"]) - 1
	var lost := sim.rng.range_int(0, 99) < PIGEON_LOSS
	comms.report_via(id, &"pigeon", &"pigeon", PIGEON_DELAY, lost, true)


## Bengala: si la ve un observador, se sabe al momento dónde está y qué hace (no cuántos quedan).
func _cmd_flare(a: Dictionary) -> void:
	var id: StringName = StringName(a["unit"])
	if not comms.units.has(id) or not comms.is_friendly(id) or int(comms.units[id].get("flares", 0)) <= 0 or comms.units[id]["strength"] <= 0:
		return
	comms.units[id]["flares"] = int(comms.units[id]["flares"]) - 1
	var p := comms.position_of(id, sim.now)
	var seen := false
	for o: Dictionary in comms.observers:
		if p.distance_to(o["pos"]) <= FLARE_SEEN:
			seen = true
	events.append({"t": sim.now, "kind": &"flare", "unit": id, "pos": p})
	if seen:
		comms.report_via(id, &"flare", &"flare", FLARE_DELAY, false, false)


# Órdenes que viajan a la unidad (por línea o corredor) y se aplican al llegar

## A saltos <-> al paso.
func _order_rushes(id: StringName) -> bool:
	var u: Dictionary = comms.units[id]
	u["rushes"] = not bool(u.get("rushes", false))
	return true


## Parar y fortificar donde están (sobre todo en una trinchera tomada, antes del contraataque).
func _order_consolidate(id: StringName) -> bool:
	comms.halt(id, &"holding")
	comms.units[id]["consolidating_at"] = sim.now
	return true


## Bombarderos: un grupo con granadas ataca la trinchera alemana por los ramales.
func _order_bombers(id: StringName) -> bool:
	var u: Dictionary = comms.units[id]
	var s := sector_of(id)
	if s.is_empty() or s["captured"]:
		return true
	var g: Dictionary = comms.units[s["german"]]
	var p := comms.position_of(id, sim.now)
	if p.distance_to(s["german_pos"]) > BOMBERS_RANGE or int(u["strength"]) <= BOMBERS_MEN * 2 \
			or g["routed"] or int(g["strength"]) <= 0 or sim.now - int(u["bombers_at"]) < BOMBERS_COOLDOWN:
		comms.report(id, &"bombers_failed")
		return true
	u["bombers_at"] = sim.now
	u["strength"] = int(u["strength"]) - BOMBERS_MEN
	events.append({"t": sim.now, "kind": &"bombers", "unit": id, "pos": p, "sector": s["id"]})
	_assault(s["id"], id, BOMBERS_BONUS)
	return true


## Camilleros: sacan a los heridos del campo. Suben la moral (ver a los heridos gritar desgasta), pero solo si
## el batallón está quieto o clavado y hay bastantes que evacuar; ellos también tienen bajas.
func _order_stretchers(id: StringName) -> bool:
	var u: Dictionary = comms.units[id]
	var w := int(u.get("wounded", 0))
	if w < STRETCHER_MIN or u["status"] == &"advancing" or u.get("routed", false) \
			or sim.now - int(u.get("stretchers_at", -100000)) < STRETCHER_COOLDOWN:
		comms.report(id, &"stretchers_failed")
		return true
	u["stretchers_at"] = sim.now
	u["morale"] = minf(100.0, float(u["morale"]) + minf(STRETCHER_CAP, float(w) * STRETCHER_MORALE))
	u["strength"] = maxi(0, int(u["strength"]) - int(ceil(float(w) * STRETCHER_LOSS)))
	u["wounded"] = 0
	comms.report(id, &"stretchers", {"n": w})
	return true


func mine_sector() -> StringName:
	if mine_sector_id != &"" and sectors.has(mine_sector_id):
		return mine_sector_id
	return sectors.keys()[0] if not sectors.is_empty() else &""


## La mina estalla: mata a parte de la guarnición, aturde al resto, y avisa de que el ataque es inminente
## (si estalla mucho antes de la hora cero, al levantarse la barrera salen enseguida a los parapetos).
func _detonate_mine() -> void:
	mine_done = true
	var sid := mine_sector()
	if sid == &"":
		return
	var s: Dictionary = sectors[sid]
	var g: Dictionary = comms.units[s["german"]]
	g["strength"] = int(g["strength"]) - int(round(float(g["strength"]) * MINE_KILL))
	g["morale"] = maxf(0.0, float(g.get("morale", 100.0)) - 15.0)
	var early := sim.now <= ZERO_HOUR - 300
	s["recover"] = int(round(float(s["recover"]) * (0.4 if early else 0.85)))
	mine_pos = Vector2(float(s["german_x"]), lerpf(float(s["z0"]), float(s["z1"]), 0.5))
	events.append({"t": sim.now, "kind": &"mine", "sector": sid, "pos": mine_pos, "unit": &""})


## ¿Está la batalla parada? Nadie se mueve ni está clavado, no hay contraataque pendiente ni misiones,
## ni mensajes en camino ni órdenes recientes.
func is_quiet() -> bool:
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		if not comms.is_friendly(id) or int(u["strength"]) <= 0:
			continue
		if u["status"] != &"holding" or u.get("routed", false) or u.get("crawling", false):
			return false
	for sid in sectors:
		var sc: Dictionary = sectors[sid]
		if sc["captured"] and sim.now < int(sc["captured_at"]) + COUNTERATTACK_AFTER + TICK:
			return false
		if sim.now < int(sc["mission_to"]):
			return false
	for m: Dictionary in comms.transit:
		if int(m["arrive"]) > sim.now:
			return false
	if not comms.sent_orders.is_empty() and sim.now - int(comms.sent_orders[-1]["sent_at"]) < QUIET_END:
		return false
	return true


## Dónde se tumba una unidad que sale antes: casi a mitad de tierra de nadie, frente a su objetivo.
func lie_out_point(id: StringName) -> Vector2:
	var u: Dictionary = comms.units[id]
	var s := sector_of(id)
	if s.is_empty():
		return u["home"]
	return Vector2(lerpf(float(s["brit_x"]), float(s["german_x"]), LIE_OUT_FRACTION), (u["objective"] as Vector2).y)


## Levantar la barrera ya (la orden va por teléfono a las baterías, junto al puesto de mando).
func _cmd_lift(a: Dictionary) -> void:
	var sid: StringName = StringName(a["sector"])
	if not sectors.has(sid) or not barrage_active(sid):
		return
	var s: Dictionary = sectors[sid]
	var at := sim.now + LIFT_DELAY
	if int(s["lift_at"]) > sim.now:
		s["lift_at"] = mini(int(s["lift_at"]), at)
	if int(s["mission_to"]) > sim.now:
		s["mission_to"] = maxi(mini(int(s["mission_to"]), at), int(s["mission_from"]))


## Diez minutos más de bombardeo sobre la trinchera alemana. Gasta una de las pocas misiones disponibles.
func _cmd_fire_mission(a: Dictionary) -> void:
	var sid: StringName = StringName(a["sector"])
	if not sectors.has(sid) or ended:
		return
	var s: Dictionary = sectors[sid]
	if int(s["shells"]) <= 0 or sim.now < int(s["mission_to"]):
		return
	s["shells"] = int(s["shells"]) - 1
	s["mission_from"] = sim.now + MISSION_PREP
	s["mission_to"] = sim.now + MISSION_PREP + MISSION_LENGTH


# ------------------------------------------------------------------ eventos

func _on_lie_out(_s: Simulation, _d: Dictionary) -> void:
	for id in plan["lie_out"]:
		if plan["lie_out"][id] and comms.units[id]["strength"] > 0:
			comms.move_unit(id, lie_out_point(id), &"advancing")
			comms.report(id, &"lying_out")
			events.append({"t": sim.now, "kind": &"lying_out", "unit": id, "pos": comms.position_of(id, sim.now)})


func _on_zero_hour(_s: Simulation, _d: Dictionary) -> void:
	started = true
	for sid in sectors:
		var sc: Dictionary = sectors[sid]
		if plan["wire_fire"].get(sid, false) and int(sc["shells"]) > 0:
			sc["shells"] = int(sc["shells"]) - 1
			sc["wire"] = maxf(0.05, float(sc["wire"]) - WIRE_FIRE_CUT)
		if plan["smoke"].get(sid, false):
			sc["recover"] = int(round(float(sc["recover"]) * SMOKE_ALERT))
	for id in plan["rushes"]:
		comms.units[id]["rushes"] = bool(plan["rushes"][id])
	for id in plan["assault"]:
		if plan["assault"][id] and comms.units[id]["strength"] > 0:
			var route: Array = plan["routes"].get(id, [])
			if route.is_empty():
				comms.order_direct(id, &"advance")  # el silbato: acordado de antemano, sin mensajes
			else:
				comms.order_direct(id, &"advance", route[0])
				comms.units[id]["route"] = route.slice(1)
			events.append({"t": sim.now, "kind": &"zero_hour", "unit": id, "pos": comms.position_of(id, sim.now)})


func _rand_round(x: float) -> int:
	# Redondeo con azar: 2,3 bajas son 2 o 3 (determinista con la semilla de la sim).
	var base := int(floor(x))
	if float(sim.rng.range_int(0, 999)) / 1000.0 < x - base:
		base += 1
	return base


func _on_tick(_s: Simulation, _d: Dictionary) -> void:
	if ended:
		return
	var losses: Dictionary = {}
	var under_fire: Dictionary = {}
	for sid in sectors:
		_sector_tick(sid, losses, under_fire)
	if counter_barrage_active():
		_counter_barrage(losses, under_fire)
	_apply(losses, under_fire)
	if not mine_done and int(plan["mine"]) > 0 and sim.now >= int(plan["mine"]):
		_detonate_mine()
	if not ended and sim.now >= QUIET_FROM:
		if is_quiet():
			if _quiet_since < 0:
				_quiet_since = sim.now
			elif sim.now - _quiet_since >= QUIET_END:
				end_battle(&"stalemate")
		else:
			_quiet_since = -1
	if not ended and sectors.size() > 0 and captured_count() == sectors.size() and _all_captures_held():
		end_battle(&"all_taken")
	if not ended:
		sim.schedule(TICK, &"battle_tick", {})


func _all_captures_held() -> bool:
	# Todas tomadas y con al menos una hora de margen sobre el contraataque más reciente.
	for sid in sectors:
		if sim.now < int(sectors[sid]["captured_at"]) + COUNTERATTACK_AFTER + TICK:
			return false
	return true


func _add(d: Dictionary, id: StringName, n: float) -> void:
	d[id] = float(d.get(id, 0.0)) + n


func _sector_tick(sid: StringName, losses: Dictionary, under_fire: Dictionary) -> void:
	var s: Dictionary = sectors[sid]
	var gid: StringName = s["german"]
	var g: Dictionary = comms.units[gid]
	var gpos := comms.position_of(gid, sim.now)
	var brits: Array[StringName] = []
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		if comms.is_friendly(id) and u["strength"] > 0 and in_sector_band(s, comms.position_of(id, sim.now)):
			brits.append(id)
	# Barrera propia
	if barrage_active(sid):
		s["wire"] = maxf(0.05, float(s["wire"]) - WIRE_CUT_PER_TICK)
		if not g["routed"]:
			_add(losses, gid, float(g["strength"]) * 0.0006)
		for id in brits:
			var p := comms.position_of(id, sim.now)
			if absf(p.x - float(s["german_x"])) <= FRIENDLY_RANGE:
				var n := float(comms.units[id]["strength"]) * 0.008
				_add(losses, id, n)
				friendly_fire_losses += int(n)
				under_fire[id] = true
				var u: Dictionary = comms.units[id]
				if sim.now - int(u["ff_reported_at"]) >= 300:
					u["ff_reported_at"] = sim.now
					comms.report(id, &"friendly_fire")
					events.append({"t": sim.now, "kind": &"friendly_fire", "unit": id, "pos": comms.position_of(id, sim.now)})
	# Fuego alemán: la trinchera (si no está en los refugios) y las ametralladoras de flanqueo (tras la hora cero)
	var front_mgs := 0.0
	if not german_suppressed(sid) and not g["routed"] and g["strength"] > 0:
		front_mgs = float(g.get("mgs", 4)) * float(g["strength"]) / float(g["start_strength"])
	var smoke := smoke_active(sid)
	var flank := (FLANK_MGS * (SMOKE_FLANK if smoke else 1.0)) if started else 0.0
	if front_mgs + flank > 0.0:
		var targets: Array[StringName] = []
		for id in brits:
			var tp := comms.position_of(id, sim.now)
			var sheltered: bool = absf(tp.x - float(s["brit_x"])) < TRENCH_TOL and comms.units[id]["status"] == &"holding"
			if tp.distance_to(gpos) <= MG_RANGE and not sheltered:
				targets.append(id)  # se dispara a quien está al descubierto, no a una trinchera
		var share := 1.0 / sqrt(maxf(1.0, float(targets.size())))
		var mgs := front_mgs + flank
		for id in targets:
			var p := comms.position_of(id, sim.now)
			var d := p.distance_to(gpos)
			var range_f := clampf(1.0 - (d - 200.0) / (MG_RANGE - 200.0) * 0.75, 0.25, 1.0)
			if smoke and d > 150.0:
				range_f *= SMOKE_FIRE  # disparan a ciegas a través del humo
			var ex := exposure(id, p)
			var fire := mgs * MG_RATE * range_f * ex
			if d <= RIFLE_RANGE and front_mgs > 0.0:
				fire += float(g["strength"]) / 100.0 * RIFLE_RATE * ex
			var noise := float(sim.rng.range_int(70, 130)) / 100.0
			_add(losses, id, fire * share * noise)
			if fire * share >= 1.0:
				under_fire[id] = true  # con fuego escaso (clavados en los cráteres) no cuenta como estar bajo fuego
	# Fuego británico y asalto
	for id in brits:
		var u: Dictionary = comms.units[id]
		var p := comms.position_of(id, sim.now)
		var d := p.distance_to(gpos)
		if g["routed"] or g["strength"] <= 0:
			if d <= ASSAULT_RANGE and not s["captured"]:
				_capture(sid, id)
			continue
		var in_own_trench := absf(p.x - float(s["brit_x"])) < TRENCH_TOL
		if started and d <= RIFLE_RANGE and u["status"] != &"pinned" and not u["routed"] and not in_own_trench:
			var gex := 0.1 if german_suppressed(sid) else 0.25
			_add(losses, gid, float(u["strength"]) / 100.0 * BRIT_FIRE * gex)
			under_fire[gid] = true
		if d <= ASSAULT_RANGE and not u["routed"] and sim.now - int(u["assaulted_at"]) >= 300:
			_assault(sid, id)


func _assault(sid: StringName, id: StringName, defense_mult: float = 1.0) -> void:
	var s: Dictionary = sectors[sid]
	var u: Dictionary = comms.units[id]
	var gid: StringName = s["german"]
	var g: Dictionary = comms.units[gid]
	u["assaulted_at"] = sim.now
	var att := float(u["strength"]) * float(u["morale"]) / 100.0
	var defn := float(g["strength"]) * float(g["morale"]) / 100.0 * 2.2 * defense_mult
	if german_suppressed(sid):
		defn *= 0.35  # todavía en los refugios: se les sorprende
	if att > defn:
		g["strength"] = int(g["strength"]) - int(round(float(g["strength"]) * 0.7))
		u["strength"] = maxi(0, int(u["strength"]) - int(round(float(u["strength"]) * 0.08 + defn * 0.05)))
		_capture(sid, id)
	else:
		u["strength"] = maxi(0, int(u["strength"]) - int(round(float(u["strength"]) * 0.2)))
		g["strength"] = maxi(0, int(g["strength"]) - int(round(att * 0.05)))
		u["morale"] = maxf(0.0, float(u["morale"]) - 30.0)
		comms.halt(id, &"pinned")
		comms.report(id, &"assault_failed")
		events.append({"t": sim.now, "kind": &"assault_failed", "unit": id, "pos": comms.position_of(id, sim.now), "sector": sid})


func _capture(sid: StringName, id: StringName) -> void:
	var s: Dictionary = sectors[sid]
	var gid: StringName = s["german"]
	var g: Dictionary = comms.units[gid]
	if not g["routed"]:
		g["routed"] = true
		comms.move_unit(gid, comms.position_of(gid, sim.now) + Vector2(450, 0), &"retreating")
	s["captured"] = true
	s["captured_at"] = sim.now
	comms.halt(id, &"holding")
	comms.report(id, &"captured")
	events.append({"t": sim.now, "kind": &"captured", "unit": id, "pos": comms.position_of(id, sim.now), "sector": sid})
	sim.schedule(COUNTERATTACK_AFTER, &"counterattack", {"sector": sid, "captured_at": sim.now})
	sim.schedule(SUPPORT_DELAY, &"support_up", {"sector": sid, "taker": id})


## Relevo: el batallón de apoyo del sector, si está quieto y entero, sale por su cuenta hacia la trinchera
## tomada (sin esperar órdenes: el mando no lo sabría hasta mucho después). Solo en el frente real
## (las unidades con `kind` support).
func _support_follows(sid: StringName, taker: StringName) -> void:
	for oid in comms.units:
		var o: Dictionary = comms.units[oid]
		if oid == taker or o.get("kind", &"") != &"support" or o.get("sector", &"") != sid:
			continue
		if o["status"] != &"holding" or o.get("routed", false) or int(o["strength"]) <= 0:
			continue
		comms.move_unit(oid, o["objective"], &"advancing")
		comms.report(oid, &"support_up")
		events.append({"t": sim.now, "kind": &"support_up", "unit": oid, "pos": comms.position_of(oid, sim.now), "sector": sid})


## Una hora después de perder la trinchera, los alemanes contraatacan. Solo resiste una guarnición fuerte.
func _on_counterattack(_s: Simulation, d: Dictionary) -> void:
	var sid: StringName = d["sector"]
	var s: Dictionary = sectors[sid]
	if ended or not s["captured"] or int(s["captured_at"]) != int(d["captured_at"]):
		return
	var holders: Array[StringName] = []
	var total := 0
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		if comms.is_friendly(id) and u["strength"] > 0 and not u["routed"] \
				and comms.position_of(id, sim.now).distance_to(s["german_pos"]) <= 160.0:
			holders.append(id)
			total += int(u["strength"])
	var fortified := false
	for id in holders:
		fortified = fortified or dug_in(id)
	var need := float(HOLD_STRENGTH) * (DUG_IN_HOLD if fortified else 1.0)
	if total >= need:
		for id in holders:
			var u: Dictionary = comms.units[id]
			u["strength"] = int(u["strength"]) - int(round(float(u["strength"]) * (0.05 if fortified else 0.1)))
			comms.report(id, &"counter_repulsed")
		events.append({"t": sim.now, "kind": &"counter_repulsed", "sector": sid, "pos": s["german_pos"], "unit": holders[0] if not holders.is_empty() else &""})
		return
	s["captured"] = false
	s["captured_at"] = -1
	var g: Dictionary = comms.units[s["german"]]
	g["routed"] = false
	g["morale"] = 70.0
	g["strength"] = maxi(int(g["strength"]), 250)  # llegan refuerzos
	comms.move_unit(s["german"], s["german_pos"], &"advancing")
	for id in holders:
		var u: Dictionary = comms.units[id]
		u["strength"] = int(u["strength"]) - int(round(float(u["strength"]) * 0.35))
		u["morale"] = 10.0
		_rout(id, &"counterattacked")
	events.append({"t": sim.now, "kind": &"trench_lost", "sector": sid, "pos": s["german_pos"]})


## La artillería alemana sobre tierra de nadie y la trinchera británica; también corta las líneas.
func _counter_barrage(losses: Dictionary, under_fire: Dictionary) -> void:
	for id in comms.units:
		if not comms.is_friendly(id) or comms.units[id]["strength"] <= 0:
			continue
		var s := sector_of(id)
		if s.is_empty():
			continue
		var p := comms.position_of(id, sim.now)
		if p.x >= float(s["brit_x"]) - 40.0 and p.x <= float(s["german_x"]) - 105.0 and in_sector_band(s, p):
			var noise := float(sim.rng.range_int(50, 150)) / 100.0
			var intensity := 1.0 if sim.now < ZERO_HOUR + COUNTER_STRONG else 0.2
			if absf(p.x - float(s["brit_x"])) < TRENCH_TOL:
				intensity *= 0.3  # en la trinchera propia hay refugios
			_add(losses, id, float(comms.units[id]["strength"]) * 0.004 * noise * intensity)
			if intensity >= 0.5:
				under_fire[id] = true
	for id in comms.lines:
		if comms.lines[id]["intact"]:
			var home: Vector2 = comms.units[id]["home"]
			var near_front := not sector_of(id).is_empty() and home.x > 600.0
			var chance := 4 if near_front else 1  # por mil y paso
			if sim.rng.range_int(0, 999) < chance:
				sim.schedule(0, &"line_cut", {"unit": id})


func _rout(id: StringName, why: StringName) -> void:
	var u: Dictionary = comms.units[id]
	u["routed"] = true
	comms.move_unit(id, u["home"], &"retreating")
	var n := maxi(1, int(float(u["strength"]) * 0.02))
	detained += n
	comms.report(id, &"routed", {"why": why})
	events.append({"t": sim.now, "kind": &"routed", "unit": id, "pos": comms.position_of(id, sim.now), "detained": n})


func _apply(losses: Dictionary, under_fire: Dictionary) -> void:
	for id in losses:
		var u: Dictionary = comms.units[id]
		var before := int(u["strength"])
		if before <= 0:
			continue
		var n := mini(_rand_round(float(losses[id])), before)
		u["strength"] = before - n
		u["loss_acc"] = int(u["loss_acc"]) + n
		u["wounded"] = int(u.get("wounded", 0)) + int(round(float(n) * WOUNDED_SHARE))
		u["morale"] = maxf(0.0, float(u["morale"]) - float(n) / float(before) * 180.0)
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		if u["strength"] <= 0:
			if u["status"] != &"destroyed":
				comms.halt(id, &"destroyed")
			continue
		if under_fire.has(id):
			# Estar bajo fuego desgasta, pero por sí solo no lleva a un veterano en su trinchera a huir:
			# eso lo hacen las bajas. Los británicos al descubierto sí se desmoronan.
			var floor_m := 0.0 if comms.is_friendly(id) else 45.0
			u["morale"] = maxf(minf(float(u["morale"]), floor_m), float(u["morale"]) - 0.8)
		else:
			var rest := 0.6
			var sp := comms.position_of(id, sim.now)
			var ss := sector_of(id)
			if not ss.is_empty() and absf(sp.x - float(ss["brit_x"])) < TRENCH_TOL and u["status"] == &"holding":
				rest = 1.2  # a cubierto en la trinchera propia la moral se recupera antes
			u["morale"] = minf(100.0, float(u["morale"]) + rest)
		if not comms.is_friendly(id):
			if not u["routed"] and (u["morale"] < ROUT_MORALE or u["strength"] < int(u["start_strength"]) / 4):
				u["routed"] = true
			continue
		if int(u["loss_acc"]) >= CASUALTY_REPORT_EVERY:
			comms.report(id, &"casualties", {"losses": u["loss_acc"]})
			u["loss_acc"] = 0
		var p := comms.position_of(id, sim.now)
		var s := sector_of(id)
		var in_own_trench := not s.is_empty() and absf(p.x - float(s["brit_x"])) < TRENCH_TOL
		if u["crawling"] and u["status"] == &"holding":
			u["crawling"] = false
		if u["status"] != &"holding":
			u["consolidating_at"] = -1  # si se mueven, lo cavado se queda atrás
		if u["status"] == &"pinned":
			if int(u["pinned_at"]) < 0:
				u["pinned_at"] = sim.now
			elif sim.now - int(u["pinned_at"]) >= PINNED_CRAWL_BACK:
				u["pinned_at"] = -1
				u["crawling"] = true
				comms.move_unit(id, u["home"], &"retreating")
				comms.report(id, &"crawled_back")
				continue
		else:
			u["pinned_at"] = -1
		if u["routed"]:
			if u["status"] == &"holding" and u["morale"] >= RALLY_MORALE:
				u["routed"] = false
				comms.report(id, &"rallied")
		elif u["morale"] < ROUT_MORALE and not in_own_trench:
			_rout(id, &"panic")
		elif u["morale"] < PIN_MORALE and u["status"] == &"advancing":
			comms.halt(id, &"pinned")
			comms.report(id, &"pinned")
			events.append({"t": sim.now, "kind": &"pinned", "unit": id, "pos": comms.position_of(id, sim.now)})


## Fin del día (o el jugador suspende el ataque, o todo está tomado y asegurado). Calcula el resultado.
func end_battle(why: StringName) -> void:
	if ended:
		return
	ended = true
	var start := british_start()
	var now := british_strength()
	var g_start := 0
	var g_now := 0
	for id in comms.units:
		if not comms.is_friendly(id):
			g_start += int(comms.units[id]["start_strength"])
			g_now += int(comms.units[id]["strength"])
	var loss_ratio := 1.0 - float(now) / float(maxi(start, 1))
	var taken := captured_count()
	var rating: StringName
	if sectors.size() > 0 and taken == sectors.size():
		rating = &"victory" if loss_ratio < 0.45 else &"pyrrhic"
	elif taken > 0:
		rating = &"partial"
	elif loss_ratio > 0.35:
		rating = &"disaster"
	else:
		rating = &"repulsed"
	result = {
		"why": why, "t": sim.now, "rating": rating, "taken": taken, "sectors": sectors.size(),
		"british_start": start, "british_losses": start - now, "loss_ratio": loss_ratio,
		"german_losses": g_start - g_now, "detained": detained, "friendly_fire": friendly_fire_losses,
	}
