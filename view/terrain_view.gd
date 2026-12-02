class_name TerrainView
extends Node3D
## Terreno por chunks con dos niveles de detalle. Cada chunk tiene dos mallas y Godot
## alterna entre ellas con el rango de visibilidad (sin código por frame).
## Las faldas verticales ocultan las grietas entre chunks de distinto LOD.

const CHUNK := 250.0
const LOD0_SEGMENTS := 30  # por lado de chunk (antes 40: 44 % menos triángulos cerca)
const LOD1_SEGMENTS := 8  # por lado de chunk
const SKIRT := 6.0

var lod0_range: float = 700.0
var chunk_count: int = 0
var triangles_lod0: int = 0
var triangles_lod1: int = 0

var _lod0: Array[MeshInstance3D] = []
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


func set_lod0_range(r: float) -> void:
	lod0_range = r
	for mi in _lod0:
		mi.visibility_range_end = r
	for c in get_children():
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
	add_child(mi)
	return mi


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
			var dx := h.height_at(wx + e, wz) - h.height_at(wx - e, wz)
			var dz := h.height_at(wx, wz + e) - h.height_at(wx, wz - e)
			normals.append(Vector3(-dx / (2.0 * e), 1.0, -dz / (2.0 * e)).normalized())
			colors.append(_color_at(wx, wz, y))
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


func _color_at(x: float, z: float, y: float) -> Color:
	var mud := Color(0.30, 0.25, 0.18)
	var chalk := Color(0.52, 0.49, 0.40)
	var grass := Color(0.30, 0.31, 0.17)
	var t := clampf((y - 50.0) / 40.0, 0.0, 1.0)
	var v := _tint.get_noise_2d(x, z) * 0.5 + 0.5
	var c := mud.lerp(chalk, t * 0.8)
	return c.lerp(grass, clampf(v - 0.35, 0.0, 0.6))
