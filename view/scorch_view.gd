class_name ScorchView
extends Node3D
## Marcas oscuras de los impactos de obús: persisten en el suelo y van cubriendo de ennegrecido y barro
## removido el terreno bombardeado. Un solo MultiMesh en anillo (los más viejos se sobrescriben).

const DECAL_SHADER := preload("res://view/ground_decal.gdshader")
const MAX_MARKS := 260

var _mm := MultiMesh.new()
var _node := MultiMeshInstance3D.new()
var _next := 0
var _count := 0
var _rng := RandomNumberGenerator.new()


func setup(height_tex: Texture2D, rect: Rect2) -> void:
	_rng.seed = 77
	var mat := ShaderMaterial.new()
	mat.shader = DECAL_SHADER
	mat.set_shader_parameter("lift", 0.12)
	mat.set_shader_parameter("height_tex", height_tex)
	mat.set_shader_parameter("terrain_origin", rect.position)
	mat.set_shader_parameter("terrain_size", rect.size)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = _disc()
	_mm.instance_count = MAX_MARKS
	_mm.visible_instance_count = 0
	_node.multimesh = _mm
	_node.material_override = mat
	_node.custom_aabb = AABB(rect.position.x * Vector3.RIGHT + Vector3(0, -50, rect.position.y), Vector3(rect.size.x, 200, rect.size.y))
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_node)


func mark_count() -> int:
	return _count


## Añade una marca en el suelo (pos en x,z del mundo); el tamaño y el giro varían un poco.
func add_mark(pos: Vector2, size: float = 5.0) -> void:
	var s := size * _rng.randf_range(0.7, 1.3)
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, 1.0, s * _rng.randf_range(0.75, 1.0)))
	_mm.set_instance_transform(_next, Transform3D(b, Vector3(pos.x, 0.0, pos.y)))
	_next = (_next + 1) % MAX_MARKS
	_count = mini(_count + 1, MAX_MARKS)
	_mm.visible_instance_count = _count


func _disc() -> ArrayMesh:
	var verts := PackedVector3Array([Vector3.ZERO])
	var cols := PackedColorArray([Color(0.05, 0.04, 0.035, 0.8)])
	var idx := PackedInt32Array()
	var n := 8
	for k in n:
		var a := TAU * k / n
		verts.append(Vector3(cos(a), 0, sin(a)))
		cols.append(Color(0.08, 0.06, 0.05, 0.0))
	for k in n:
		idx.append_array([0, 1 + (k + 1) % n, 1 + k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
