class_name SoldierModels
extends RefCounted
## Modelos procedurales de infantería (low-poly limpio). Sirven hasta que lleguen modelos
## reales: el registro (`AssetRegistry`) puede sustituirlos por archivos GLB sin tocar el juego.
## Presupuesto: LOD0 <= 160 triángulos (cerca), LOD1 <= 48 (lejos).

const LOD0_BUDGET := 230
const LOD1_BUDGET := 48
const LOD2_BUDGET := 12

# Paleta del caqui británico de 1916 (valores sRGB; el shader los pasa a lineal).
const KHAKI := Color(0.46, 0.41, 0.26)
const KHAKI_DARK := Color(0.37, 0.33, 0.21)
const PUTTEE := Color(0.33, 0.30, 0.20)
const BOOT := Color(0.15, 0.10, 0.07)
const SKIN := Color(0.78, 0.60, 0.48)
const HELMET := Color(0.26, 0.28, 0.21)
const WEBBING := Color(0.40, 0.35, 0.22)
const WOOD := Color(0.36, 0.22, 0.12)
const STEEL := Color(0.14, 0.14, 0.15)

# Paleta del feldgrau alemán de 1916.
const FELDGRAU := Color(0.38, 0.41, 0.36)
const FELDGRAU_DARK := Color(0.31, 0.34, 0.30)
const STAHLHELM := Color(0.30, 0.33, 0.31)
const LEATHER := Color(0.30, 0.19, 0.11)
const BLACK_BOOT := Color(0.10, 0.09, 0.09)
const COAT_ROLL := Color(0.33, 0.30, 0.24)


static func british(lod: int) -> ArrayMesh:
	return _british_lod0() if lod == 0 else _british_lod1()


static func _british_lod0() -> ArrayMesh:
	var m := LowPoly.new()
	m.ao_height = 0.9
	for side in [-1.0, 1.0]:
		var x: float = side * 0.085
		m.add_box(Vector3(x, 0.05, -0.03), Vector3(0.12, 0.10, 0.28), BOOT)  # bota
		m.add_box(Vector3(x, 0.30, 0.0), Vector3(0.13, 0.40, 0.14), PUTTEE, Basis.IDENTITY, 1.1)  # polainas
		m.add_box(Vector3(x, 0.66, 0.0), Vector3(0.15, 0.34, 0.17), KHAKI_DARK, Basis.IDENTITY, 1.1)  # muslo
	m.add_box(Vector3(0, 1.12, 0), Vector3(0.38, 0.66, 0.22), KHAKI, Basis.IDENTITY, 1.12)  # tronco
	m.add_box(Vector3(0, 1.10, 0.185), Vector3(0.33, 0.36, 0.15), WEBBING)  # mochila
	for side in [-1.0, 1.0]:
		var arm := Basis(Vector3.RIGHT, deg_to_rad(32.0))
		m.add_box(Vector3(side * 0.26, 1.24, -0.10), Vector3(0.09, 0.46, 0.10), KHAKI, arm)  # brazo
	m.add_box(Vector3(0, 1.57, 0.0), Vector3(0.16, 0.20, 0.18), SKIN)  # cabeza
	m.add_frustum(Vector3(0, 1.64, 0.0), 0.20, 0.10, 0.10, 8, HELMET)  # casco Brodie
	m.add_frustum(Vector3(0, 1.635, 0.0), 0.225, 0.20, 0.02, 8, HELMET)  # ala ancha del Brodie
	m.add_box(Vector3(-0.21, 0.88, 0.07), Vector3(0.07, 0.16, 0.12), WOOD)  # cantimplora forrada
	m.add_box(Vector3(0.17, 0.86, 0.12), Vector3(0.05, 0.22, 0.10), STEEL)  # pala de trinchera
	for side in [-1.0, 1.0]:  # manos
		m.add_box(Vector3(side * 0.25, 1.03, -0.31), Vector3(0.08, 0.08, 0.09), SKIN)
	# Fusil Lee-Enfield cruzado al pecho, con la boca hacia arriba y delante.
	var rifle := Basis(Vector3.RIGHT, deg_to_rad(38.0)) * Basis(Vector3.UP, deg_to_rad(-12.0))
	m.add_box(Vector3(0.10, 1.20, -0.22), Vector3(0.05, 0.075, 0.78), WOOD, rifle)
	m.add_box(Vector3(0.10, 1.22, -0.26) + rifle * Vector3(0, 0.01, -0.55), Vector3(0.03, 0.03, 0.50), STEEL, rifle)
	return m.build()


static func _british_lod1() -> ArrayMesh:
	var m := LowPoly.new()
	m.ao_height = 0.9
	m.add_box(Vector3(0, 0.42, 0), Vector3(0.30, 0.84, 0.17), KHAKI_DARK, Basis.IDENTITY, 1.15)  # piernas
	m.add_box(Vector3(0, 1.14, 0.03), Vector3(0.42, 0.62, 0.30), KHAKI, Basis.IDENTITY, 1.1)  # tronco con mochila
	m.add_frustum(Vector3(0, 1.48, 0.0), 0.17, 0.09, 0.27, 6, HELMET)  # cabeza y casco juntos
	return m.build()


static func german(lod: int) -> ArrayMesh:
	return _german_lod0() if lod == 0 else _german_lod1()


static func _german_lod0() -> ArrayMesh:
	var m := LowPoly.new()
	m.ao_height = 0.9
	for side in [-1.0, 1.0]:
		var x: float = side * 0.085
		m.add_box(Vector3(x, 0.19, -0.02), Vector3(0.13, 0.38, 0.22), BLACK_BOOT, Basis.IDENTITY, 1.05)  # botas altas
		m.add_box(Vector3(x, 0.63, 0.0), Vector3(0.155, 0.50, 0.17), FELDGRAU_DARK, Basis.IDENTITY, 1.1)  # pantalón
	m.add_box(Vector3(0, 1.12, 0), Vector3(0.38, 0.66, 0.22), FELDGRAU, Basis.IDENTITY, 1.12)  # guerrera
	m.add_box(Vector3(0, 0.94, -0.125), Vector3(0.40, 0.16, 0.06), LEATHER)  # cartucheras al frente
	m.add_box(Vector3(0, 1.10, 0.19), Vector3(0.34, 0.38, 0.16), LEATHER)  # Tornister
	m.add_box(Vector3(0, 1.36, 0.19), Vector3(0.40, 0.12, 0.16), COAT_ROLL)  # capote enrollado
	for side in [-1.0, 1.0]:
		var arm := Basis(Vector3.RIGHT, deg_to_rad(32.0))
		m.add_box(Vector3(side * 0.26, 1.24, -0.10), Vector3(0.09, 0.46, 0.10), FELDGRAU, arm)
	m.add_box(Vector3(0, 1.57, 0.0), Vector3(0.16, 0.20, 0.18), SKIN)  # cabeza
	m.add_frustum(Vector3(0, 1.63, 0.0), 0.20, 0.11, 0.11, 8, STAHLHELM)  # calota del Stahlhelm
	m.add_box(Vector3(0, 1.665, -0.11), Vector3(0.28, 0.025, 0.12), STAHLHELM, Basis(Vector3.RIGHT, deg_to_rad(12.0)))  # visera
	m.add_box(Vector3(-0.21, 0.86, 0.08), Vector3(0.08, 0.20, 0.12), COAT_ROLL)  # bolsa de pan y cantimplora
	m.add_box(Vector3(0.20, 0.82, 0.10), Vector3(0.09, 0.26, 0.09), STEEL)  # estuche de la careta antigás
	m.add_box(Vector3(0, 1.63, 0.15), Vector3(0.34, 0.05, 0.16), STAHLHELM, Basis(Vector3.RIGHT, deg_to_rad(-18.0)))  # cubrenucas
	for side in [-1.0, 1.0]:  # manos
		m.add_box(Vector3(side * 0.25, 1.03, -0.31), Vector3(0.08, 0.08, 0.09), SKIN)
	# Gewehr 98 (más largo que el Lee-Enfield), cruzado al pecho.
	var rifle := Basis(Vector3.RIGHT, deg_to_rad(38.0)) * Basis(Vector3.UP, deg_to_rad(-12.0))
	m.add_box(Vector3(0.10, 1.20, -0.22), Vector3(0.05, 0.075, 0.82), WOOD, rifle)
	m.add_box(Vector3(0.10, 1.22, -0.26) + rifle * Vector3(0, 0.01, -0.58), Vector3(0.03, 0.03, 0.54), STEEL, rifle)
	return m.build()


static func _german_lod1() -> ArrayMesh:
	var m := LowPoly.new()
	m.ao_height = 0.9
	m.add_box(Vector3(0, 0.42, 0), Vector3(0.30, 0.84, 0.17), FELDGRAU_DARK, Basis.IDENTITY, 1.15)  # piernas
	m.add_box(Vector3(0, 1.14, 0.03), Vector3(0.42, 0.62, 0.30), FELDGRAU, Basis.IDENTITY, 1.1)  # tronco con Tornister
	m.add_frustum(Vector3(0, 1.48, 0.0), 0.19, 0.10, 0.27, 6, STAHLHELM)  # cabeza y casco juntos (más ancho)
	return m.build()


## Impostor lejano: dos planos cruzados con degradado de color (piernas oscuras, torso claro).
## 8 triángulos y 12 vértices (el LOD1 tiene 114). Las normales apuntan hacia arriba para recibir la misma luz que el suelo.
static func far(side: String) -> ArrayMesh:
	var low: Color = FELDGRAU_DARK if side == "german" else KHAKI_DARK
	var high: Color = FELDGRAU if side == "german" else KHAKI
	var helm: Color = STAHLHELM if side == "german" else HELMET
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for plane in 2:
		var d := Vector3(0.28, 0, 0) if plane == 0 else Vector3(0, 0, 0.28)
		var base := verts.size()
		# abajo (pies), pecho y casco: tres filas de dos vértices -> 4 triángulos
		for row in [[0.0, low], [1.25, high], [1.74, helm]]:
			verts.append(Vector3(0, row[0], 0) - d)
			verts.append(Vector3(0, row[0], 0) + d * (0.8 if row[0] > 1.5 else 1.0))
			var c: Color = (row[1] as Color).srgb_to_linear()
			cols.append(c)
			cols.append(c)
			norms.append(Vector3.UP)
			norms.append(Vector3.UP)
		idx.append_array([base, base + 1, base + 3, base, base + 3, base + 2, base + 2, base + 3, base + 5, base + 2, base + 5, base + 4])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Soldado caído, tumbado boca arriba a lo largo de Z (cabeza hacia -Z). 134 triángulos de cerca, 36 de lejos.
static func fallen(side: String, lod: int) -> ArrayMesh:
	var german := side == "german"
	var body: Color = FELDGRAU if german else KHAKI
	var legs: Color = FELDGRAU_DARK if german else KHAKI_DARK
	var boots: Color = BLACK_BOOT if german else BOOT
	var helmet: Color = STAHLHELM if german else HELMET
	var m := LowPoly.new()
	m.ao_height = 0.25
	m.ao_min = 0.6
	if lod == 0:
		m.add_box(Vector3(0, 0.11, -0.34), Vector3(0.40, 0.22, 0.64), body, Basis.IDENTITY, 0.95)  # tronco
		for sd in [-1.0, 1.0]:
			m.add_box(Vector3(sd * 0.12, 0.07, 0.38), Vector3(0.15, 0.14, 0.80), legs, Basis(Vector3.UP, sd * 0.1))  # piernas
			m.add_box(Vector3(sd * 0.14, 0.06, 0.88), Vector3(0.14, 0.12, 0.26), boots)  # botas
			m.add_box(Vector3(sd * 0.30, 0.06, -0.45), Vector3(0.09, 0.09, 0.50), body, Basis(Vector3.UP, -sd * 0.6))  # brazos abiertos
			m.add_box(Vector3(sd * 0.47, 0.05, -0.68), Vector3(0.08, 0.07, 0.09), SKIN)  # manos
		m.add_box(Vector3(0, 0.09, -0.82), Vector3(0.17, 0.17, 0.20), SKIN)  # cabeza
		m.add_frustum(Vector3(0, 0.15, -0.82), 0.20, 0.10, 0.08, 8, helmet)  # casco
		m.add_box(Vector3(0.52, 0.04, -0.05), Vector3(0.05, 0.06, 1.15), WOOD, Basis(Vector3.UP, 0.1))  # fusil a su lado
	else:
		m.add_box(Vector3(0, 0.1, -0.2), Vector3(0.40, 0.2, 1.1), body)
		m.add_box(Vector3(0, 0.07, 0.62), Vector3(0.30, 0.14, 0.9), legs)
		m.add_frustum(Vector3(0, 0.0, -0.82), 0.17, 0.10, 0.2, 6, helmet)
	return m.build()
