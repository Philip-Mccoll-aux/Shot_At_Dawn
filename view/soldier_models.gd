class_name SoldierModels
extends RefCounted
## Modelos procedurales de infantería (low-poly limpio). Sirven hasta que lleguen modelos
## reales: el registro (`AssetRegistry`) puede sustituirlos por archivos GLB sin tocar el juego.
## Presupuesto: LOD0 <= 160 triángulos (cerca), LOD1 <= 48 (lejos).

const LOD0_BUDGET := 160
const LOD1_BUDGET := 48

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


static func british(lod: int) -> ArrayMesh:
	return _british_lod0() if lod == 0 else _british_lod1()


static func _british_lod0() -> ArrayMesh:
	var m := LowPoly.new()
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
	# Fusil Lee-Enfield cruzado al pecho, con la boca hacia arriba y delante.
	var rifle := Basis(Vector3.RIGHT, deg_to_rad(38.0)) * Basis(Vector3.UP, deg_to_rad(-12.0))
	m.add_box(Vector3(0.10, 1.22, -0.26), Vector3(0.05, 0.07, 0.62), WOOD, rifle)
	m.add_box(Vector3(0.10, 1.22, -0.26) + rifle * Vector3(0, 0.01, -0.55), Vector3(0.03, 0.03, 0.50), STEEL, rifle)
	return m.build()


static func _british_lod1() -> ArrayMesh:
	var m := LowPoly.new()
	m.add_box(Vector3(0, 0.42, 0), Vector3(0.30, 0.84, 0.17), KHAKI_DARK, Basis.IDENTITY, 1.15)  # piernas
	m.add_box(Vector3(0, 1.14, 0.03), Vector3(0.42, 0.62, 0.30), KHAKI, Basis.IDENTITY, 1.1)  # tronco con mochila
	m.add_frustum(Vector3(0, 1.48, 0.0), 0.17, 0.09, 0.27, 6, HELMET)  # cabeza y casco juntos
	return m.build()
