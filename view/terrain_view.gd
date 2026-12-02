class_name TerrainView
extends Node3D
## Terreno por chunks con dos niveles de detalle. Cada chunk tiene dos mallas y Godot
## alterna entre ellas con el rango de visibilidad (sin código por frame).
## Las faldas verticales ocultan las grietas entre chunks de distinto LOD.

const CHUNK := 250.0
const LOD0_SEGMENTS := 30  # por lado de chunk (antes 40: 44 % menos triángulos cerca)
const LOD1_SEGMENTS := 12  # por lado de chunk (con 8 la malla lejana enterraba a los soldados hasta 2,8 m)
const SKIRT := 6.0

var lod0_range: float = 700.0
## x de la trinchera británica en cada z (para saber dónde acaba la retaguardia de campos); vacío = 930.
var front_fn: Callable = Callable()
var chunk_count: int = 0
var triangles_lod0: int = 0
var triangles_lod1: int = 0

var _lod0: Array[MeshInstance3D] = []
var _chunk_root := Node3D.new()  # todos los trozos cuelgan de aquí para poder ocultarlos juntos
var _overview: MeshInstance3D  # el terreno entero en una sola malla, para el nivel de mapa
var _surround: MeshInstance3D  # el terreno de alrededor, grueso, hasta el horizonte
var _tint := FastNoiseLite.new()
var _mat := StandardMaterial3D.new()


func _init() -> void:
	_tint.seed = 7
	_tint.frequency = 0.01
	_tint.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 1.0
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX


func build(h: TerrainHeight, rect: Rect2) -> void:
	add_child(_chunk_root)
	var nx := int(ceil(rect.size.x / CHUNK))
	var nz := int(ceil(rect.size.y / CHUNK))
	var lod1_instances: Array[MeshInstance3D] = []
	for j in nz:
		for i in nx:
			var cx := rect.position.x + (i + 0.5) * CHUNK
			var cz := rect.position.y + (j + 0.5) * CHUNK
			var m0 := _make_mesh(h, cx, cz, CHUNK / LOD0_SEGMENTS)
			var m1 := _make_mesh(h, cx, cz, CHUNK / LOD1_SEGMENTS)
			triangles_lod0 = _tris(m0)
			triangles_lod1 = _tris(m1)
			var a := _instance(m0, cx, cz, h)
			var b := _instance(m1, cx, cz, h)
			_lod0.append(a)
			lod1_instances.append(b)
			chunk_count += 1
	for k in lod1_instances.size():
		lod1_instances[k].visibility_range_begin = lod0_range
	set_lod0_range(lod0_range)
	_overview = MeshInstance3D.new()
	_overview.mesh = _make_overview(h, rect, 55.0)
	_overview.material_override = _mat
	_overview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overview.visible = false
	add_child(_overview)
	_surround = MeshInstance3D.new()
	_surround.mesh = make_surround(h, rect)
	_surround.material_override = _mat
	_surround.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_surround)


func set_lod0_range(r: float) -> void:
	lod0_range = r
	for mi in _lod0:
		mi.visibility_range_end = r
	for c in _chunk_root.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.visibility_range_end == 0.0:
			mi.visibility_range_begin = r


## Textura de alturas (half float) para que la multitud se pose sobre el suelo en la GPU.
static func make_height_texture(h: TerrainHeight, rect: Rect2, texel: float = 4.0) -> ImageTexture:
	var w := int(ceil(rect.size.x / texel))
	var hh := int(ceil(rect.size.y / texel))
	var img := Image.create(w, hh, false, Image.FORMAT_RH)
	for y in hh:
		for x in w:
			var wx := rect.position.x + (x + 0.5) * rect.size.x / w
			var wz := rect.position.y + (y + 0.5) * rect.size.y / hh
			img.set_pixel(x, y, Color(h.height_at(wx, wz), 0, 0))
	return ImageTexture.create_from_image(img)


func _instance(mesh: ArrayMesh, cx: float, cz: float, h: TerrainHeight) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.position = Vector3(cx, h.height_at(cx, cz), cz)
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chunk_root.add_child(mi)
	return mi


## En el nivel de mapa se dibuja el terreno entero como una sola malla (una llamada de dibujo en vez
## de decenas) y se ocultan los trozos.
func set_overview(on: bool) -> void:
	_overview.visible = on
	_chunk_root.visible = not on


func is_overview() -> bool:
	return _overview != null and _overview.visible


## Malla única de todo el mapa con paso grueso, con los mismos colores que los trozos.
func _make_overview(h: TerrainHeight, rect: Rect2, step: float) -> ArrayMesh:
	var nx := int(ceil(rect.size.x / step))
	var nz := int(ceil(rect.size.y / step))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var e := step * 0.5
	for j in nz + 1:
		for i in nx + 1:
			var wx := rect.position.x + i * rect.size.x / nx
			var wz := rect.position.y + j * rect.size.y / nz
			var y := h.height_at(wx, wz)
			var hxp := h.height_at(wx + e, wz)
			var hxm := h.height_at(wx - e, wz)
			var hzp := h.height_at(wx, wz + e)
			var hzm := h.height_at(wx, wz - e)
			var nrm := Vector3(-(hxp - hxm) / (2.0 * e), 1.0, -(hzp - hzm) / (2.0 * e)).normalized()
			verts.append(Vector3(wx, y, wz))
			normals.append(nrm)
			colors.append(_color_at(wx, wz, y, (hxp + hxm + hzp + hzm) * 0.25 - y, nrm.y))
	var idx := PackedInt32Array()
	var w := nx + 1
	for j in nz:
		for i in nx:
			var a := j * w + i
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Terreno que rodea el mapa jugable, hasta `extent` metros, con celdas que crecen con la distancia.
## Sin él el mapa flotaría en un vacío. La rejilla es irregular: los bordes del rectángulo jugable son
## líneas de la rejilla (así no se pisa con los trozos) y a lo largo del borde hay un vértice cada ~125 m
## para seguir el relieve. Las celdas dentro del rectángulo no existen. Unos 2 mil triángulos.
func make_surround(h: TerrainHeight, rect: Rect2, extent: float = 3000.0) -> ArrayMesh:
	var xs := _axis(rect.position.x, rect.end.x, extent, 125.0)
	var zs := _axis(rect.position.y, rect.end.y, extent, 125.0)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var e := 30.0
	var center := rect.get_center()
	for z in zs:
		for x in xs:
			var y := h.height_at(x, z)
			var hxp := h.height_at(x + e, z)
			var hxm := h.height_at(x - e, z)
			var hzp := h.height_at(x, z + e)
			var hzm := h.height_at(x, z - e)
			var nrm := Vector3(-(hxp - hxm) / (2.0 * e), 1.0, -(hzp - hzm) / (2.0 * e)).normalized()
			var c := _surround_color(x, z, y)
			# Lo lejano se funde hacia el tono de la calima (la niebla hace el resto)
			var far_t := clampf((Vector2(x, z).distance_to(center) - 1000.0) / 2500.0, 0.0, 0.6)
			colors.append(c.lerp(Color(0.46, 0.43, 0.37), far_t))
			verts.append(Vector3(x, y, z))
			normals.append(nrm)
	var idx := PackedInt32Array()
	var w := xs.size()
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var inside: bool = xs[i] >= rect.position.x - 0.01 and xs[i + 1] <= rect.end.x + 0.01 \
				and zs[j] >= rect.position.y - 0.01 and zs[j + 1] <= rect.end.y + 0.01
			if inside:
				continue
			var a := j * w + i
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Color del paisaje lejano: solo variaciones de gran escala. Con celdas de cientos de metros, el
## ruido fino del terreno cercano se vería como vetas aleatorias (aliasing).
func _surround_color(x: float, z: float, y: float) -> Color:
	var mud := Color(0.31, 0.26, 0.20)
	var chalk := Color(0.50, 0.46, 0.38)
	var v := _tint.get_noise_2d(x * 0.12, z * 0.12) * 0.5 + 0.5
	var c := mud.lerp(chalk, clampf((y - 55.0) / 50.0, 0.0, 0.7) * 0.8)
	c = c.lerp(Color(0.29, 0.30, 0.20), clampf(v - 0.55, 0.0, 0.4))
	return c


## Coordenadas de un eje de la rejilla del terreno circundante: geométricas hacia fuera de `lo` y `hi`
## y uniformes (cada `inner_step`) entre ambos.
static func _axis(lo: float, hi: float, extent_from_center: float, inner_step: float) -> Array[float]:
	var mid := (lo + hi) * 0.5
	var out: Array[float] = []
	var rings := [60.0, 150.0, 300.0, 500.0, 800.0, 1200.0, 1700.0, 2300.0, extent_from_center]
	for k in range(rings.size() - 1, -1, -1):
		out.append(lo - rings[k])
	var n := maxi(int(ceil((hi - lo) / inner_step)), 1)
	for k in n + 1:
		out.append(lerpf(lo, hi, float(k) / n))
	for k in rings.size():
		out.append(hi + rings[k])
	return out


func surround_mesh() -> ArrayMesh:
	return _surround.mesh as ArrayMesh


func _tris(m: ArrayMesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func _make_mesh(h: TerrainHeight, cx: float, cz: float, step: float) -> ArrayMesh:
	var n := int(round(CHUNK / step))
	var half := CHUNK * 0.5
	var base_y := h.height_at(cx, cz)  # los vértices son locales al centro del chunk
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var e := maxf(step * 0.5, 1.0)
	for j in n + 1:
		for i in n + 1:
			var wx := cx - half + i * step
			var wz := cz - half + j * step
			var y := h.height_at(wx, wz)
			verts.append(Vector3(wx - cx, y - base_y, wz - cz))
			var hxp := h.height_at(wx + e, wz)
			var hxm := h.height_at(wx - e, wz)
			var hzp := h.height_at(wx, wz + e)
			var hzm := h.height_at(wx, wz - e)
			var nrm := Vector3(-(hxp - hxm) / (2.0 * e), 1.0, -(hzp - hzm) / (2.0 * e)).normalized()
			normals.append(nrm)
			# Concavidad: cuánto más bajo que sus vecinos está el punto (hondonadas = oscuro, crestas = claro)
			var concavity := (hxp + hxm + hzp + hzm) * 0.25 - y
			colors.append(_color_at(wx, wz, y, concavity, nrm.y))
	var idx := PackedInt32Array()
	var w := n + 1
	for j in n:
		for i in n:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	# Faldas
	var borders: Array[PackedInt32Array] = []
	var row0 := PackedInt32Array()
	var row1 := PackedInt32Array()
	var col0 := PackedInt32Array()
	var col1 := PackedInt32Array()
	for k in w:
		row0.append(k)
		row1.append(n * w + k)
		col0.append(k * w)
		col1.append(k * w + n)
	borders.append_array([row0, row1, col0, col1])
	for border in borders:
		for k in border.size() - 1:
			var p := border[k]
			var q := border[k + 1]
			var s := verts.size()
			verts.append_array([verts[p], verts[q], verts[p] - Vector3(0, SKIRT, 0), verts[q] - Vector3(0, SKIRT, 0)])
			normals.append_array([normals[p], normals[q], normals[p], normals[q]])
			colors.append_array([colors[p], colors[q], colors[p] * 0.7, colors[q] * 0.7])
			idx.append_array([s, s + 1, s + 2, s + 1, s + 3, s + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Color del terreno con trucos baratos (todo en vértices, nada en la GPU):
##  - oclusión falsa: las hondonadas se oscurecen y las crestas se aclaran;
##  - pendientes pronunciadas dejan ver la creta; lo plano y bajo es barro con algo de hierba;
##  - manchas oscuras de tierra quemada a gran escala;
##  - paleta apagada y poco saturada.
func _color_at(x: float, z: float, y: float, concavity: float, up: float) -> Color:
	var mud := Color(0.30, 0.25, 0.19)
	var chalk := Color(0.55, 0.51, 0.42)
	var grass := Color(0.30, 0.31, 0.19)
	var burnt := Color(0.15, 0.13, 0.11)
	var v := _tint.get_noise_2d(x, z) * 0.5 + 0.5
	var w := _tint.get_noise_2d(x * 0.31 + 91.0, z * 0.31 - 47.0) * 0.5 + 0.5
	var steep := clampf((0.93 - up) * 9.0, 0.0, 1.0)  # 0 = llano, 1 = pendiente
	var c := mud.lerp(chalk, clampf(steep * 0.9 + clampf((y - 62.0) / 40.0, 0.0, 1.0) * 0.35, 0.0, 0.85))
	c = c.lerp(grass, clampf(v - 0.45, 0.0, 0.55) * (1.0 - steep))
	# Retaguardia británica: campos de labor en verano (trigo, pasto, barbecho) en parcelas, lejos de
	# lo peor del bombardeo. Se apagan hacia el frente.
	var rear_edge := (float(front_fn.call(z)) - 130.0) if front_fn.is_valid() else 800.0
	var rear := clampf((rear_edge - x) / 260.0, 0.0, 1.0)
	if rear > 0.0:
		var fx := x * 0.94 + z * 0.34
		var fz := -x * 0.34 + z * 0.94
		var cell := Vector2i(int(floor(fx / 140.0)), int(floor(fz / 95.0)))
		var pick := posmod(cell.x * 73856093 ^ cell.y * 19349663, 5)
		var field: Color = [Color(0.36, 0.38, 0.20), Color(0.52, 0.47, 0.28), Color(0.31, 0.34, 0.18), Color(0.42, 0.36, 0.25), Color(0.47, 0.45, 0.26)][pick]
		c = c.lerp(field, rear * 0.75 * (1.0 - steep * 0.6))
	c = c.lerp(burnt, clampf((w - 0.62) * 3.0, 0.0, 0.7) * (1.0 - rear * 0.7))
	# Barro de la zona de combate: de las trincheras británicas a las alemanas todo es fango removido por una
	# semana de bombardeo; en las hondonadas se encharca (gris azulado, como agua turbia).
	var fx0 := (float(front_fn.call(z)) if front_fn.is_valid() else 930.0)
	var mudw := clampf((x - (fx0 - 130.0)) / 90.0, 0.0, 1.0) * clampf(((fx0 + 560.0) - x) / 160.0, 0.0, 1.0)
	if mudw > 0.0:
		var wet := Color(0.21, 0.17, 0.12).lerp(Color(0.27, 0.22, 0.16), v)
		c = c.lerp(wet, mudw * (0.7 - steep * 0.3))
		var pool := clampf(concavity * 0.9 - 0.12, 0.0, 1.0) * mudw
		c = c.lerp(Color(0.26, 0.28, 0.29), pool * 0.7)
	var ao := clampf(1.0 + concavity * 0.12, 0.62, 1.12)
	var lum := (c.r + c.g + c.b) / 3.0
	c = Color(lerpf(lum, c.r, 0.85), lerpf(lum, c.g, 0.85), lerpf(lum, c.b, 0.85))  # un poco menos saturado
	return Color(c.r * ao, c.g * ao, c.b * ao)
