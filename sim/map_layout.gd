class_name MapLayout
extends RefCounted
## Disposición del campo de batalla de la demo: trincheras, alambradas, cráteres, postes de telégrafo,
## baterías y árboles muertos. Es dato del mundo (lo que habrá en el terreno), no dibujo: la vista lo
## convierte en instancias. Es determinista: depende solo de la semilla y de las líneas de la sim.
##
## Cada entrada: {"pos": Vector2 (metros), "yaw": float, "scale": float, ...extras}. `yaw` sigue la
## convención de los modelos (0 = mira hacia -Z; -PI/2 = mira hacia +X, hacia el enemigo).

const POLE_SPACING := 70.0
const TRENCH_STEP := 6.0
const WIRE_STEP := 6.0
const FACE_EAST := -PI / 2.0
const FACE_WEST := PI / 2.0

## Sectores: línea británica (x), línea alemana (x) y extensión en z.
const SECTORS := [
	{"id": "s1", "brit_x": 930.0, "german_x": 1260.0, "z0": -60.0, "z1": 440.0},
	{"id": "s2", "brit_x": 1790.0, "german_x": 2140.0, "z0": -820.0, "z1": -300.0},
]


static func build(seed_value: int, comms: Comms, rect: Rect2) -> Dictionary:
	var rng := RandomNumberGenerator.new()  # local y con semilla: no usa el azar de la simulación
	rng.seed = seed_value * 7919 + 13
	var out := {
		"trench": [], "barbed_wire": [], "sandbags": [], "crater": [], "dead_tree": [],
		"telegraph_pole": [], "field_gun": [], "howitzer": [], "machine_gun": [], "lorry": [], "crates": [],
		"tree": [], "stump": [], "hedge": [], "ruin": [], "spoil": [], "road": [],
	}
	for sec: Dictionary in SECTORS:
		_sector(out, sec, rng)
	_headquarters(out, comms.hq_pos, rng)
	_poles(out, comms)
	_trees(out, rect, rng)
	_roads_and_villages(out, comms, rect, rng)
	_woods(out, comms, rect, rng)
	return out


## Ángulo de guiado para que el eje X de un módulo siga la dirección `d`.
static func yaw_along(d: Vector2) -> float:
	return atan2(-d.y, d.x)


static func _sector(out: Dictionary, sec: Dictionary, rng: RandomNumberGenerator) -> void:
	var bx: float = sec["brit_x"]
	var gx: float = sec["german_x"]
	var z0: float = sec["z0"]
	var z1: float = sec["z1"]
	# Trinchera británica (de norte a sur: el frente de tiro queda al este) y alemana (al revés)
	var brit := _zigzag(Vector2(bx, z0), Vector2(bx, z1), 7.0, 36.0)
	var german := _zigzag(Vector2(gx, z1), Vector2(gx, z0), 7.0, 30.0)
	var first: int = out["trench"].size()
	_along(out["trench"], brit, TRENCH_STEP)
	_along(out["trench"], german, TRENCH_STEP)
	# Lomos de tiza: la tierra sacada al cavar, delante (parapeto) y detrás (parados) de cada trinchera
	for i in range(first, out["trench"].size(), 2):
		var e: Dictionary = out["trench"][i]
		var front: Vector3 = Basis(Vector3.UP, e["yaw"]) * Vector3(0, 0, -1)
		var f2 := Vector2(front.x, front.z)
		for side in [3.6, -4.2]:
			out["spoil"].append({"pos": (e["pos"] as Vector2) + f2 * side + f2.orthogonal() * rng.randf_range(-0.8, 0.8),
				"yaw": e["yaw"] + rng.randf_range(-0.12, 0.12), "scale": rng.randf_range(0.8, 1.15)})
	# Alambrada delante de la trinchera alemana: dos filas, con huecos donde el bombardeo la rompió
	for row in 2:
		var wx := gx - 70.0 - row * 22.0
		var pts := _zigzag(Vector2(wx, z1), Vector2(wx, z0), 3.0, 40.0)
		var sections: Array = []
		_along(sections, pts, WIRE_STEP)
		for e: Dictionary in sections:
			if rng.randf() < 0.82:  # el resto estaba destruido
				e["yaw"] = e["yaw"] + rng.randf_range(-0.1, 0.1)
				out["barbed_wire"].append(e)
	# Cráteres en tierra de nadie, más densos hacia la alambrada alemana
	var n_craters := 70
	for k in n_craters:
		var t := rng.randf()
		var x := lerpf(bx + 40.0, gx + 10.0, pow(t, 0.8))
		var z := rng.randf_range(z0, z1)
		out["crater"].append({"pos": Vector2(x, z), "yaw": 0.0, "scale": rng.randf_range(3.0, 9.0)})
	# Nidos de ametralladora y sacos
	for z in [lerpf(z0, z1, 0.3), lerpf(z0, z1, 0.72)]:
		out["machine_gun"].append({"pos": Vector2(gx - 2.0, z), "yaw": FACE_WEST, "scale": 1.0})
		out["sandbags"].append({"pos": Vector2(gx - 7.5, z), "yaw": -PI / 2.0, "scale": 1.0})
	out["machine_gun"].append({"pos": Vector2(bx + 2.0, lerpf(z0, z1, 0.5)), "yaw": FACE_EAST, "scale": 1.0})
	out["sandbags"].append({"pos": Vector2(bx + 7.5, lerpf(z0, z1, 0.5)), "yaw": -PI / 2.0, "scale": 1.0})


static func _headquarters(out: Dictionary, hq: Vector2, rng: RandomNumberGenerator) -> void:
	# Batería de campaña detrás del puesto de mando, con el tiro hacia el este
	for k in 4:
		out["field_gun"].append({"pos": hq + Vector2(140.0 + k * 12.0, -170.0 + k * 22.0), "yaw": FACE_EAST + rng.randf_range(-0.05, 0.05), "scale": 1.0})
	for k in 2:
		out["howitzer"].append({"pos": hq + Vector2(70.0 + k * 20.0, -250.0 + k * 14.0), "yaw": FACE_EAST, "scale": 1.0})
	out["lorry"].append({"pos": hq + Vector2(-48.0, 58.0), "yaw": 0.6, "scale": 1.0})
	out["crates"].append({"pos": hq + Vector2(-22.0, 34.0), "yaw": 0.3, "scale": 1.0})
	out["crates"].append({"pos": hq + Vector2(-26.0, 40.0), "yaw": 1.1, "scale": 1.0})
	out["crates"].append({"pos": hq + Vector2(16.0, 26.0), "yaw": 0.0, "scale": 1.0})
	# Muro de sacos alrededor del puesto
	for k in 8:
		var a := TAU * k / 8.0
		out["sandbags"].append({"pos": hq + Vector2.from_angle(a) * 15.0, "yaw": yaw_along(Vector2(-sin(a), cos(a))), "scale": 1.0})


## Un poste cada POLE_SPACING metros a lo largo de cada línea de telégrafo. Los postes SON la línea.
static func _poles(out: Dictionary, comms: Comms) -> void:
	for id in comms.lines:
		var a := comms.hq_pos
		var b: Vector2 = comms.units[id]["home"]
		var length := a.distance_to(b)
		var n := maxi(int(round(length / POLE_SPACING)), 1)
		var along := (b - a).normalized()
		for k in n + 1:
			var f := float(k) / float(n)
			out["telegraph_pole"].append({
				"pos": a.lerp(b, f), "yaw": yaw_along(along.orthogonal()), "scale": 1.0, "line": id, "t": f})


static func _trees(out: Dictionary, rect: Rect2, rng: RandomNumberGenerator) -> void:
	for k in 34:
		var p := Vector2(rng.randf_range(rect.position.x + 50.0, rect.end.x - 50.0), rng.randf_range(rect.position.y + 50.0, rect.end.y - 50.0))
		if p.length() < 40.0:
			p += Vector2(60.0, 60.0)  # no encima del puesto de mando
		out["dead_tree"].append({"pos": p, "yaw": rng.randf_range(0.0, TAU), "scale": rng.randf_range(0.8, 1.35)})


## Zona de combate: trincheras y tierra de nadie de cada sector, con margen. Ahí no hay árboles vivos,
## ni setos, ni casas en pie.
static func in_battle_zone(p: Vector2, margin: float = 0.0) -> bool:
	for sec: Dictionary in SECTORS:
		if p.x > float(sec["brit_x"]) - 40.0 - margin and p.x < float(sec["german_x"]) + 40.0 + margin \
				and p.y > float(sec["z0"]) - 30.0 - margin and p.y < float(sec["z1"]) + 30.0 + margin:
			return true
	return false


## Caminos blancos de tiza con setos, y pueblos en ruinas: uno detrás de las líneas británicas
## (bombardeado pero en pie a medias) y dos detrás de las alemanas (arrasados por el bombardeo).
const VILLAGES := [
	{"center": Vector2(170.0, 330.0), "dir": Vector2(0.94, 0.34), "houses": 14, "trees": true},
	{"center": Vector2(1520.0, 260.0), "dir": Vector2(0.2, 1.0), "houses": 16, "trees": false},
	{"center": Vector2(2040.0, -80.0), "dir": Vector2(1.0, -0.15), "houses": 10, "trees": false},
]


static func _roads_and_villages(out: Dictionary, comms: Comms, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var inner := rect.grow(-30.0)
	var roads: Array = [
		[Vector2(-480.0, 520.0), Vector2(-120.0, 430.0), Vector2(170.0, 330.0), Vector2(520.0, 250.0), Vector2(840.0, 215.0)],
		[comms.hq_pos + Vector2(20.0, -10.0), Vector2(260.0, -160.0), Vector2(620.0, -380.0), Vector2(1700.0, -560.0)],
		[Vector2(1520.0, -300.0), Vector2(1520.0, 260.0), Vector2(1560.0, 700.0), Vector2(1620.0, 980.0)],
		[Vector2(1520.0, 260.0), Vector2(2040.0, -80.0), Vector2(2240.0, -110.0)],
	]
	for road: Array in roads:
		var pts: Array[Vector2] = []
		for p: Vector2 in road:
			pts.append(Vector2(clampf(p.x, inner.position.x, inner.end.x), clampf(p.y, inner.position.y, inner.end.y)))
		var pieces: Array = []
		_along(pieces, pts, 6.0)
		for e: Dictionary in pieces:
			var p: Vector2 = e["pos"]
			if in_battle_zone(p, -20.0):
				continue  # el camino se pierde en la tierra de nadie
			out["road"].append(e)
			# Setos a los dos lados, solo en la retaguardia británica (los de las líneas alemanas ya no existen)
			if p.x < 760.0 and rng.randf() < 0.18:
				var along := Vector2.from_angle(-float(e["yaw"]))
				for side in [-5.5, 5.5]:
					var hp: Vector2 = p + along.orthogonal() * side
					if rng.randf() < 0.8 and inner.has_point(hp):
						out["hedge"].append({"pos": hp, "yaw": e["yaw"], "scale": rng.randf_range(0.85, 1.2)})
	# Setos de lindes de campos en la retaguardia británica
	for k in 9:
		var a := Vector2(rng.randf_range(-450.0, 650.0), rng.randf_range(-950.0, 950.0))
		var d := Vector2.from_angle(rng.randf_range(0.0, PI)) if k % 2 == 0 else Vector2(0, 1).rotated(rng.randf_range(-0.3, 0.3))
		var n := rng.randi_range(8, 22)
		for j in n:
			var hp := a + d * 8.2 * j
			if rng.randf() < 0.85 and inner.has_point(hp) and not in_battle_zone(hp, 40.0) and hp.distance_to(comms.hq_pos) > 60.0:
				out["hedge"].append({"pos": hp, "yaw": yaw_along(d), "scale": rng.randf_range(0.85, 1.2)})
	# Pueblos: casas a los dos lados de la calle principal
	for v: Dictionary in VILLAGES:
		var c: Vector2 = v["center"]
		var d: Vector2 = (v["dir"] as Vector2).normalized()
		var n: int = v["houses"]
		for k in n:
			var along := (k / 2 - n / 4) * 14.0 + rng.randf_range(-2.0, 2.0)
			var side := 1.0 if k % 2 == 0 else -1.0
			var p := c + d * along + d.orthogonal() * side * rng.randf_range(9.0, 13.0)
			if not inner.has_point(p):
				continue
			# La fachada (-Z del modelo) da a la calle
			out["ruin"].append({"pos": p, "yaw": yaw_along(d) + (PI if side > 0.0 else 0.0) + rng.randf_range(-0.12, 0.12), "scale": rng.randf_range(0.8, 1.15)})
		if v["trees"]:
			for k in 10:
				var tp := c + Vector2(rng.randf_range(-70.0, 70.0), rng.randf_range(-50.0, 50.0))
				out["tree"].append({"pos": tp, "yaw": rng.randf_range(0.0, TAU), "scale": rng.randf_range(0.8, 1.2)})
		else:
			for k in 14:
				var tp := c + Vector2(rng.randf_range(-80.0, 80.0), rng.randf_range(-80.0, 80.0))
				if inner.has_point(tp):
					out["stump"].append({"pos": tp, "yaw": rng.randf_range(0.0, TAU), "scale": rng.randf_range(0.8, 1.3)})


## Bosquecillos. Lejos del frente están vivos; cerca, el bombardeo los dejó en troncos pelados y tocones.
const COPSES := [
	[Vector2(150.0, 560.0), 90.0, 40], [Vector2(-260.0, -320.0), 120.0, 55], [Vector2(480.0, -560.0), 80.0, 30],
	[Vector2(-360.0, 700.0), 100.0, 40], [Vector2(640.0, 700.0), 70.0, 24], [Vector2(-150.0, 120.0), 60.0, 18],
	[Vector2(700.0, 60.0), 55.0, 16], [Vector2(1650.0, 650.0), 90.0, 34], [Vector2(1880.0, 220.0), 100.0, 36],
	[Vector2(2120.0, 560.0), 90.0, 30], [Vector2(1480.0, -560.0), 80.0, 26], [Vector2(1450.0, -880.0), 70.0, 20],
	[Vector2(1100.0, 760.0), 80.0, 26], [Vector2(1080.0, -420.0), 70.0, 22],
]


static func _woods(out: Dictionary, comms: Comms, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var inner := rect.grow(-30.0)
	for c: Array in COPSES:
		var center: Vector2 = c[0]
		var radius: float = c[1]
		for k in int(c[2]) * 2:
			var p := center + Vector2.from_angle(rng.randf_range(0.0, TAU)) * radius * sqrt(rng.randf())
			if not inner.has_point(p) or in_battle_zone(p, 10.0) or p.distance_to(comms.hq_pos) < 50.0:
				continue
			var e := {"pos": p, "yaw": rng.randf_range(0.0, TAU), "scale": rng.randf_range(0.75, 1.3)}
			if in_battle_zone(p, 260.0) or p.x > 1300.0:
				# Cerca del frente o detrás de las líneas alemanas (bajo el bombardeo de una semana)
				out["stump" if rng.randf() < 0.55 else "dead_tree"].append(e)
			else:
				out["tree"].append(e)


## Puntos de una línea quebrada: a lo largo de `a`->`b` con ondulaciones de amplitud `amp` cada `seg` m.
static func _zigzag(a: Vector2, b: Vector2, amp: float, seg: float) -> Array[Vector2]:
	var pts: Array[Vector2] = [a]
	var d := (b - a)
	var n := maxi(int(d.length() / seg), 1)
	var side := d.orthogonal().normalized()
	for k in range(1, n):
		var s := 1.0 if k % 2 == 0 else -1.0
		pts.append(a + d * (float(k) / n) + side * amp * s)
	pts.append(b)
	return pts


## Coloca módulos cada `step` metros a lo largo de la polilínea, orientados según el tramo.
static func _along(dest: Array, pts: Array[Vector2], step: float) -> void:
	for i in pts.size() - 1:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var seg := p1 - p0
		var len := seg.length()
		if len < 0.01:
			continue
		var dir := seg / len
		var steps := maxi(int(len / step), 1)
		for k in steps:
			var mid := p0 + dir * ((float(k) + 0.5) * len / steps)
			dest.append({"pos": mid, "yaw": yaw_along(dir), "scale": 1.0})
