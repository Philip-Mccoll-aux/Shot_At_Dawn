class_name LowPoly
extends RefCounted
## Constructor de mallas low-poly con sombreado plano y color por vértice.
## Cada cara tiene sus propios vértices (aspecto facetado) y el color se guarda en
## ARRAY_COLOR, así un modelo entero usa un solo material y una sola llamada de dibujo.
## Los colores se dan en sRGB y se guardan en lineal (como exige glTF y evita un `pow` por vértice).
## Convención de modelos del juego: 1 unidad = 1 m, +Y arriba, mira hacia -Z, pies en y = 0.

## Oclusión ambiental "pintada" en los vértices: la base del modelo se oscurece (hasta `ao_min`) y
## se aclara hacia arriba (hasta `ao_height` metros); las caras que miran al cielo reciben `top_boost`.
## Es gratis en ejecución y hace que los volúmenes se lean como si hubiera sombras de contacto.
var ao_min: float = 0.55
var ao_height: float = 0.7
var top_boost: float = 1.12

var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _cols := PackedColorArray()


func triangle_count() -> int:
	return _verts.size() / 3


## Triángulo con la normal hacia `outward`. El orden de vértices se corrige solo para que
## la cara quede hacia fuera (en Godot la cara frontal es la horaria).
func add_tri(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward) > 0.0:
		# (a,b,c) es antihorario visto desde fuera: se invierte para que sea horario.
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized() * -1.0  # tras el posible intercambio, la normal exterior es la opuesta
	var lin := color.srgb_to_linear()
	var lit := top_boost if n.y > 0.7 else 1.0
	_verts.append_array([a, b, c])
	_norms.append_array([n, n, n])
	for v: Vector3 in [a, b, c]:
		var f := lerpf(ao_min, 1.0, clampf(v.y / ao_height, 0.0, 1.0)) * lit
		_cols.append(Color(lin.r * f, lin.g * f, lin.b * f, 1.0))


func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, center: Vector3) -> void:
	var hint := (a + b + c + d) * 0.25 - center
	add_tri(a, b, c, color, hint)
	add_tri(a, c, d, color, hint)


## Caja (opcionalmente estrechada hacia arriba con `taper` y girada con `basis`) sin la cara inferior.
func add_box(center: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY, taper: float = 1.0) -> void:
	var h := size * 0.5
	var corners: Array[Vector3] = []
	for k in 8:
		var sx := -1.0 if (k & 1) == 0 else 1.0
		var sy := -1.0 if (k & 2) == 0 else 1.0
		var sz := -1.0 if (k & 4) == 0 else 1.0
		var scale := taper if sy > 0.0 else 1.0
		corners.append(center + basis * Vector3(sx * h.x * scale, sy * h.y, sz * h.z * scale))
	# índices: bit0 = x+, bit1 = y+, bit2 = z+
	var faces := [[0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6], [0, 4, 6, 2], [1, 5, 7, 3]]
	# cada fila: [0,1,3,2]=cara z-, [4,5,7,6]=cara z+, [0,4,6,2]=cara x-, [1,5,7,3]=cara x+;
	# las dos primeras son abajo (y-) y arriba (y+); la de abajo no se emite.
	for i in range(1, faces.size()):
		var f: Array = faces[i]
		add_quad(corners[f[0]], corners[f[1]], corners[f[2]], corners[f[3]], color, center)


## Tronco de cono vertical con `sides` lados y tapa superior. Base en `base` (y de los pies).
func add_frustum(base: Vector3, r_bottom: float, r_top: float, height: float, sides: int, color: Color) -> void:
	var center := base + Vector3(0, height * 0.5, 0)
	var top_center := base + Vector3(0, height, 0)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var b0 := base + Vector3(cos(a0), 0, sin(a0)) * r_bottom
		var b1 := base + Vector3(cos(a1), 0, sin(a1)) * r_bottom
		var t0 := top_center + Vector3(cos(a0), 0, sin(a0)) * r_top
		var t1 := top_center + Vector3(cos(a1), 0, sin(a1)) * r_top
		add_quad(b0, b1, t1, t0, color, center)
		add_tri(top_center, t0, t1, color, Vector3.UP)


## Prisma de `sides` lados con el eje a lo largo de la Z local de `basis` (ruedas, cañones, postes).
## `r_end` < 0 = igual que `radius`; con otro valor se estrecha hacia el extremo +Z.
func add_prism(center: Vector3, basis: Basis, radius: float, length: float, sides: int, color: Color, r_end: float = -1.0) -> void:
	var r1 := radius if r_end < 0.0 else r_end
	var h := length * 0.5
	var axis := (basis * Vector3(0, 0, 1)).normalized()
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p00 := center + basis * Vector3(cos(a0) * radius, sin(a0) * radius, -h)
		var p01 := center + basis * Vector3(cos(a1) * radius, sin(a1) * radius, -h)
		var p10 := center + basis * Vector3(cos(a0) * r1, sin(a0) * r1, h)
		var p11 := center + basis * Vector3(cos(a1) * r1, sin(a1) * r1, h)
		add_quad(p00, p01, p11, p10, color, center)
		add_tri(center - axis * h, p01, p00, color, -axis)
		add_tri(center + axis * h, p10, p11, color, axis)


## Polígono convexo de perfil (z, y) extruido a lo ancho (eje X): orugas, perfiles de casco.
func add_extrusion_x(profile: Array[Vector2], x_center: float, width: float, color: Color) -> void:
	var n := profile.size()
	var c2 := Vector2.ZERO
	for p in profile:
		c2 += p
	c2 /= float(n)
	var hx := width * 0.5
	var mid := Vector3(x_center, c2.y, c2.x)
	for i in n:
		var p0 := profile[i]
		var p1 := profile[(i + 1) % n]
		var a := Vector3(x_center - hx, p0.y, p0.x)
		var b := Vector3(x_center + hx, p0.y, p0.x)
		var c := Vector3(x_center + hx, p1.y, p1.x)
		var d := Vector3(x_center - hx, p1.y, p1.x)
		add_quad(a, b, c, d, color, mid)
		add_tri(Vector3(x_center - hx, c2.y, c2.x), Vector3(x_center - hx, p1.y, p1.x), Vector3(x_center - hx, p0.y, p0.x), color, Vector3(-1, 0, 0))
		add_tri(Vector3(x_center + hx, c2.y, c2.x), Vector3(x_center + hx, p0.y, p0.x), Vector3(x_center + hx, p1.y, p1.x), color, Vector3(1, 0, 0))


func build() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_COLOR] = _cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
