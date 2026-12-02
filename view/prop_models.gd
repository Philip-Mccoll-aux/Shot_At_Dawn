class_name PropModels
extends RefCounted
## Modelos procedurales del campo de batalla (low-poly limpio, con oclusión pintada en los vértices).
## Convención: 1 unidad = 1 m, +Y arriba, el modelo mira hacia -Z, base en y = 0 (lo que va bajo el
## suelo, como los taludes de las trincheras, queda en y < 0). Hasta que lleguen modelos reales, el
## registro de assets los sirve; cada uno tiene LOD0 (cerca) y LOD1 (lejos, o el mismo si es muy pequeño).

## Presupuesto de triángulos por modelo: [LOD0, LOD1].
const BUDGET := {
	"field_gun": [260, 80],
	"howitzer": [300, 100],
	"machine_gun": [100, 30],
	"tank_mk1": [160, 70],
	"lorry": [240, 90],
	"telegraph_pole": [70, 70],
	"barbed_wire": [140, 60],
	"sandbags": [150, 150],
	"trench": [130, 30],
	"dead_tree": [80, 80],
	"crates": [50, 50],
	"tree": [80, 24],
	"stump": [40, 40],
	"hedge": [24, 24],
	"ruin": [70, 30],
	"spoil": [12, 12],
}

const WOOD := Color(0.36, 0.28, 0.19)
const WOOD_DARK := Color(0.25, 0.18, 0.11)
const DRAB := Color(0.34, 0.35, 0.25)
const STEEL := Color(0.20, 0.21, 0.21)
const BLACK := Color(0.11, 0.10, 0.09)
const EARTH := Color(0.40, 0.32, 0.23)
const MUD := Color(0.16, 0.12, 0.09)
const SANDBAG := Color(0.47, 0.42, 0.30)
const CANVAS := Color(0.45, 0.43, 0.32)
const TANK_HULL := Color(0.39, 0.40, 0.32)
const TRACK := Color(0.27, 0.24, 0.20)
const LEAF := Color(0.29, 0.35, 0.19)
const LEAF_DARK := Color(0.21, 0.27, 0.14)
const BARK := Color(0.27, 0.22, 0.17)
const CHALK := Color(0.80, 0.77, 0.68)
const BRICK := Color(0.55, 0.37, 0.29)
const STONE := Color(0.68, 0.65, 0.58)

const YAW90 := Basis(Vector3.UP, PI / 2.0)  # lleva el eje Z local a X (ruedas)


static func keys() -> Array:
	return BUDGET.keys()


static func build(key: String, lod: int) -> ArrayMesh:
	var l := clampi(lod, 0, 1)
	match key:
		"field_gun": return _gun(false, l)
		"howitzer": return _gun(true, l)
		"machine_gun": return _machine_gun(l)
		"tank_mk1": return _tank(l)
		"lorry": return _lorry(l)
		"telegraph_pole": return _pole()
		"barbed_wire": return _wire(l)
		"sandbags": return _sandbags()
		"trench": return _trench(l)
		"dead_tree": return _dead_tree()
		"crates": return _crates()
		"tree": return _tree(l)
		"stump": return _stump()
		"hedge": return _hedge()
		"ruin": return _ruin(l)
		"spoil": return _spoil()
	return null


static func _lp(ao_height: float = 0.9) -> LowPoly:
	var m := LowPoly.new()
	m.ao_height = ao_height
	return m


# ------------------------------------------------------------------ artillería

static func _gun(heavy: bool, lod: int) -> ArrayMesh:
	var m := _lp(1.0)
	var wr := 0.78 if heavy else 0.66  # radio de rueda
	var wx := 0.95 if heavy else 0.82
	var ww := 0.26 if heavy else 0.12
	var elev := deg_to_rad(38.0) if heavy else deg_to_rad(8.0)
	var bl := 2.0 if heavy else 2.7  # largo del tubo
	var br := 0.15 if heavy else 0.075
	var ax_y := wr
	var barrel_basis := Basis(Vector3.RIGHT, elev)  # eleva la boca (-Z)
	var bc := Vector3(0, ax_y + 0.4, 0.0) + barrel_basis * Vector3(0, 0, bl * 0.5 - 0.5)
	if lod == 0:
		for side in [-1.0, 1.0]:
			m.add_prism(Vector3(side * wx, wr, 0), YAW90, wr, ww, 8, WOOD)  # rueda
			m.add_prism(Vector3(side * wx, wr, 0), YAW90, 0.13, ww + 0.1, 6, BLACK)  # cubo
		m.add_box(Vector3(0, ax_y, 0), Vector3(wx * 2.0, 0.12, 0.12), STEEL)  # eje
		for side in [-1.0, 1.0]:  # largueros de la cola
			m.add_box(Vector3(side * 0.28, ax_y * 0.75, 1.4), Vector3(0.1, 0.14, 2.4), DRAB, Basis(Vector3.RIGHT, 0.2))
		m.add_box(Vector3(0, ax_y + 0.28, -0.05), Vector3(0.4, 0.28, 1.0), DRAB)  # cuna
		m.add_prism(bc, barrel_basis, br, bl, 8, STEEL)  # tubo
		m.add_prism(Vector3(0, ax_y + 0.12, -0.55), Basis.IDENTITY, 0.06, 1.3, 6, STEEL)  # freno de retroceso
		m.add_box(bc + barrel_basis * Vector3(0, 0, bl * 0.5 + 0.12), Vector3(br * 2.6, br * 2.6, 0.3), STEEL, barrel_basis)  # recámara
		if not heavy:
			m.add_box(Vector3(0, ax_y + 0.55, -0.3), Vector3(1.3, 0.95, 0.04), DRAB)  # escudo
	else:
		for side in [-1.0, 1.0]:
			m.add_box(Vector3(side * wx, wr, 0), Vector3(ww, wr * 2.0, wr * 2.0), WOOD)
		m.add_box(bc, Vector3(br * 2.2, br * 2.2, bl), STEEL, barrel_basis)
		m.add_box(Vector3(0, ax_y * 0.8, 1.2), Vector3(0.5, 0.2, 2.4), DRAB, Basis(Vector3.RIGHT, 0.2))
		if not heavy:
			m.add_box(Vector3(0, ax_y + 0.55, -0.3), Vector3(1.3, 0.95, 0.04), DRAB)
	return m.build()


static func _machine_gun(lod: int) -> ArrayMesh:
	var m := _lp(0.6)
	if lod == 0:
		var legs := [[Vector3(0, 0.34, -0.38), Basis(Vector3.RIGHT, -0.5)],
			[Vector3(-0.3, 0.34, 0.25), Basis(Vector3.FORWARD, 0.5) * Basis(Vector3.RIGHT, 0.3)],
			[Vector3(0.3, 0.34, 0.25), Basis(Vector3.FORWARD, -0.5) * Basis(Vector3.RIGHT, 0.3)]]
		for l in legs:
			m.add_box(l[0], Vector3(0.04, 0.72, 0.04), STEEL, l[1])
		m.add_box(Vector3(0, 0.78, 0.0), Vector3(0.16, 0.2, 0.5), STEEL)  # cuerpo
		m.add_prism(Vector3(0, 0.8, -0.5), Basis.IDENTITY, 0.075, 0.7, 6, DRAB)  # camisa de agua
		m.add_box(Vector3(0.2, 0.74, 0.12), Vector3(0.18, 0.12, 0.26), DRAB)  # caja de munición
		m.add_box(Vector3(0, 0.92, 0.25), Vector3(0.22, 0.04, 0.08), BLACK)  # empuñaduras
	else:
		m.add_box(Vector3(0, 0.4, 0.0), Vector3(0.5, 0.8, 0.5), STEEL, Basis.IDENTITY, 0.4)
		m.add_box(Vector3(0, 0.82, -0.2), Vector3(0.16, 0.18, 1.0), DRAB)
	return m.build()


# ------------------------------------------------------------------ vehículos

static func _tank(lod: int) -> ArrayMesh:
	var m := _lp(1.8)
	# Perfil romboidal de las orugas del Mark I (z, y)
	var profile: Array[Vector2] = [Vector2(-4.4, 0.35), Vector2(-2.3, 2.4), Vector2(2.5, 2.4), Vector2(4.4, 0.3), Vector2(3.6, 0.0), Vector2(-3.8, 0.0)]
	for side in [-1.0, 1.0]:
		m.add_extrusion_x(profile, side * 1.55, 0.65, TRACK)
	m.add_box(Vector3(0, 1.25, 0.0), Vector3(2.7, 1.7, 7.0), TANK_HULL)  # casco entre las orugas
	m.add_box(Vector3(0, 2.55, -1.3), Vector3(1.5, 0.85, 1.7), TANK_HULL)  # puesto de mando
	if lod == 0:
		for side in [-1.0, 1.0]:
			m.add_box(Vector3(side * 2.0, 1.25, -0.8), Vector3(0.8, 1.0, 1.8), TANK_HULL)  # sponson
			m.add_prism(Vector3(side * 2.1, 1.4, -2.3), Basis.IDENTITY, 0.075, 1.7, 6, STEEL)  # cañón de 6 libras
		m.add_box(Vector3(0, 2.7, 1.2), Vector3(0.45, 0.3, 4.2), WOOD_DARK)  # viga de desatasco
	return m.build()


static func _lorry(lod: int) -> ArrayMesh:
	var m := _lp(1.0)
	m.add_box(Vector3(0, 0.85, 0.2), Vector3(1.5, 0.3, 6.4), BLACK)  # chasis
	m.add_box(Vector3(0, 1.95, -2.0), Vector3(1.9, 1.5, 1.6), DRAB)  # cabina
	m.add_box(Vector3(0, 1.45, -3.2), Vector3(1.6, 0.9, 1.1), DRAB)  # capó
	m.add_box(Vector3(0, 2.05, 1.5), Vector3(2.2, 1.7, 3.6), CANVAS, Basis.IDENTITY, 0.85)  # caja con lona
	if lod == 0:
		for z in [-2.5, 1.9]:
			for side in [-1.0, 1.0]:
				m.add_prism(Vector3(side * 1.0, 0.55, z), YAW90, 0.55, 0.32, 8, BLACK)
		m.add_box(Vector3(0, 1.45, 1.5), Vector3(2.3, 0.15, 3.7), WOOD_DARK)  # plataforma
	else:
		for z in [-2.5, 1.9]:
			for side in [-1.0, 1.0]:
				m.add_box(Vector3(side * 1.0, 0.55, z), Vector3(0.32, 1.1, 1.1), BLACK)
	return m.build()


# ------------------------------------------------------------------ campo de batalla

static func _pole() -> ArrayMesh:
	var m := _lp(1.5)
	m.add_prism(Vector3(0, 3.0, 0), Basis(Vector3.RIGHT, -PI / 2.0), 0.10, 6.0, 6, WOOD, 0.07)
	m.add_box(Vector3(0, 5.55, 0), Vector3(1.2, 0.09, 0.09), WOOD_DARK)  # travesaño
	for side in [-1.0, 1.0]:
		m.add_box(Vector3(side * 0.5, 5.68, 0), Vector3(0.07, 0.14, 0.07), Color(0.55, 0.58, 0.55))  # aisladores
	return m.build()


static func _wire(lod: int) -> ArrayMesh:
	var m := _lp(0.6)
	m.ao_min = 0.7
	for x in [-3.0, -1.0, 1.0, 3.0]:
		m.add_box(Vector3(x, 0.65, 0), Vector3(0.06, 1.3, 0.06), WOOD_DARK)
	for y in ([0.4, 0.8, 1.1] if lod == 0 else [0.5, 1.0]):
		m.add_box(Vector3(0, y, 0), Vector3(6.0, 0.03, 0.03), STEEL)
	if lod == 0:
		for x in [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5]:  # alambre en zigzag
			m.add_box(Vector3(x, 0.75, 0), Vector3(0.03, 0.8, 0.03), STEEL, Basis(Vector3.BACK, 0.6 if int(x * 2) % 2 == 0 else -0.6))
	return m.build()


static func _sandbags() -> ArrayMesh:
	var m := _lp(0.8)
	m.ao_min = 0.5
	var rows := [[0.12, 5, 0.0], [0.36, 4, 0.32], [0.6, 5, 0.0]]
	var i := 0
	for r in rows:
		for k in r[1]:
			var x: float = (k - (r[1] - 1) * 0.5) * 0.64
			var c := SANDBAG.lerp(Color(0.36, 0.32, 0.22), float(i % 3) * 0.18)
			m.add_box(Vector3(x, r[0], 0), Vector3(0.62, 0.24, 0.46), c, Basis(Vector3.UP, (i % 5 - 2) * 0.04), 0.9)
			i += 1
	return m.build()


## Módulo de trinchera de 6 m (eje X): pasillo entre dos taludes de tierra. El suelo queda a ras de
## terreno y los taludes lo hacen leer como excavado sin tocar la malla del terreno.
static func _trench(lod: int) -> ArrayMesh:
	var m := _lp(1.4)
	m.ao_min = 0.6
	for side in [-1.0, 1.0]:  # taludes
		m.add_box(Vector3(0, 0.35, side * 1.45), Vector3(6.0, 1.5, 1.4), EARTH, Basis.IDENTITY, 0.6)
	m.add_box(Vector3(0, 0.03, 0), Vector3(6.0, 0.06, 1.5), MUD)  # fondo
	if lod == 0:
		for x in [-2.25, -0.75, 0.75, 2.25]:  # pasarelas de tablas
			m.add_box(Vector3(x, 0.09, 0), Vector3(1.2, 0.05, 1.05), WOOD)
		for x in [-2.0, 0.0, 2.0]:  # parapeto de sacos hacia el enemigo (-Z)
			m.add_box(Vector3(x, 1.0, -1.55), Vector3(1.6, 0.28, 0.5), SANDBAG, Basis.IDENTITY, 0.9)
		m.add_box(Vector3(0, 0.17, 0.62), Vector3(5.6, 0.34, 0.4), EARTH)  # banqueta de tiro
	return m.build()


static func _dead_tree() -> ArrayMesh:
	var m := _lp(1.6)
	m.add_prism(Vector3(0, 2.1, 0), Basis(Vector3.RIGHT, -PI / 2.0), 0.28, 4.2, 6, Color(0.30, 0.26, 0.21), 0.12)
	m.add_box(Vector3(0, 0.2, 0), Vector3(0.75, 0.5, 0.75), Color(0.27, 0.23, 0.19), Basis.IDENTITY, 0.55)
	m.add_box(Vector3(0.15, 4.05, 0), Vector3(0.2, 0.9, 0.16), Color(0.33, 0.28, 0.22), Basis(Vector3.BACK, -0.35))
	m.add_box(Vector3(-0.4, 2.7, 0), Vector3(0.12, 1.3, 0.12), Color(0.28, 0.24, 0.20), Basis(Vector3.BACK, 0.9))
	m.add_box(Vector3(0.38, 3.3, 0.1), Vector3(0.1, 1.0, 0.1), Color(0.28, 0.24, 0.20), Basis(Vector3.BACK, -0.8))
	return m.build()


static func _crates() -> ArrayMesh:
	var m := _lp(0.8)
	m.add_box(Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.7), WOOD)
	m.add_box(Vector3(0.05, 0.875, 0), Vector3(0.8, 0.55, 0.6), WOOD.darkened(0.12), Basis(Vector3.UP, 0.2))
	m.add_box(Vector3(0.95, 0.25, 0.1), Vector3(0.7, 0.5, 0.5), WOOD.lightened(0.05))
	m.add_box(Vector3(0, 0.61, 0), Vector3(0.92, 0.04, 0.72), BLACK)
	return m.build()


# ------------------------------------------------------------------ paisaje

## Árbol vivo de la retaguardia (verano de 1916): tronco y dos copas facetadas, unos 10 m.
static func _tree(lod: int) -> ArrayMesh:
	var m := _lp(5.0)
	if lod == 0:
		m.add_frustum(Vector3.ZERO, 0.35, 0.22, 4.0, 6, BARK)
		m.add_frustum(Vector3(0, 3.2, 0), 2.9, 1.7, 3.4, 7, LEAF_DARK)
		m.add_frustum(Vector3(0.2, 6.6, -0.1), 1.8, 0.25, 3.0, 7, LEAF)
	else:
		m.add_box(Vector3(0, 1.8, 0), Vector3(0.5, 3.6, 0.5), BARK)
		m.add_box(Vector3(0, 6.2, 0), Vector3(4.6, 6.0, 4.6), LEAF_DARK, Basis(Vector3.UP, 0.4), 0.35)
	return m.build()


## Tocón astillado: lo que deja la artillería de un árbol cerca del frente.
static func _stump() -> ArrayMesh:
	var m := _lp(1.2)
	m.add_frustum(Vector3.ZERO, 0.45, 0.32, 1.3, 6, Color(0.30, 0.25, 0.20))
	m.add_box(Vector3(0.12, 1.6, 0.0), Vector3(0.16, 0.8, 0.14), Color(0.42, 0.36, 0.28), Basis(Vector3.BACK, -0.25), 0.3)
	m.add_box(Vector3(-0.15, 1.45, 0.1), Vector3(0.12, 0.5, 0.12), Color(0.40, 0.34, 0.27), Basis(Vector3.BACK, 0.3), 0.3)
	return m.build()


## Tramo de seto de 8 m a lo largo de X.
static func _hedge() -> ArrayMesh:
	var m := _lp(1.4)
	m.add_box(Vector3(0, 0.75, 0), Vector3(8.0, 1.5, 1.5), LEAF_DARK, Basis.IDENTITY, 0.7)
	m.add_box(Vector3(1.2, 1.5, 0.1), Vector3(3.5, 0.6, 1.0), LEAF, Basis(Vector3.UP, 0.08), 0.6)
	return m.build()


## Casa en ruinas: muros rotos a distintas alturas y un montón de escombro.
static func _ruin(lod: int) -> ArrayMesh:
	var m := _lp(3.0)
	if lod == 0:
		m.add_box(Vector3(0, 1.8, -3.0), Vector3(7.0, 3.6, 0.5), STONE)  # fachada
		m.add_box(Vector3(-2.4, 4.3, -3.0), Vector3(2.0, 1.4, 0.5), STONE, Basis.IDENTITY, 0.5)  # hastial roto
		m.add_box(Vector3(-3.3, 1.2, 0.0), Vector3(0.5, 2.4, 5.5), BRICK)  # medianera
		m.add_box(Vector3(3.3, 0.6, -1.0), Vector3(0.5, 1.2, 3.5), BRICK.darkened(0.1))
		m.add_box(Vector3(1.0, 0.45, 0.8), Vector3(4.5, 0.9, 3.6), Color(0.50, 0.45, 0.38), Basis(Vector3.UP, 0.3), 0.45)  # escombro
		m.add_box(Vector3(-1.0, 0.25, 2.0), Vector3(1.0, 0.5, 0.7), WOOD_DARK, Basis(Vector3.UP, 0.8))  # viga caída
	else:
		m.add_box(Vector3(0, 1.8, -3.0), Vector3(7.0, 3.6, 0.5), STONE)
		m.add_box(Vector3(-3.3, 1.2, 0.0), Vector3(0.5, 2.4, 5.5), BRICK)
		m.add_box(Vector3(1.0, 0.45, 0.8), Vector3(4.5, 0.9, 3.6), Color(0.50, 0.45, 0.38), Basis(Vector3.UP, 0.3), 0.45)
	return m.build()


## Tierra de tiza sacada al cavar: el lomo blanco que delata cada trinchera del Somme desde el aire.
static func _spoil() -> ArrayMesh:
	var m := _lp(0.5)
	m.add_box(Vector3(0, 0.3, 0), Vector3(6.4, 0.6, 2.4), CHALK, Basis.IDENTITY, 0.45)
	return m.build()

