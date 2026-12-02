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
	}
	for sec: Dictionary in SECTORS:
		_sector(out, sec, rng)
	_headquarters(out, comms.hq_pos, rng)
	_poles(out, comms)
	_trees(out, rect, rng)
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
	_along(out["trench"], brit, TRENCH_STEP)
	_along(out["trench"], german, TRENCH_STEP)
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
