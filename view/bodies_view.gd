class_name BodiesView
extends Node3D
## Cuerpos de los soldados caídos. Persisten en el campo; solo se DIBUJAN los que están dentro del
## alcance de la vista del jugador (`visible_filter`), para no revelar dónde ha sido masacrada una
## unidad que no ve. Se agrupan en celdas de 250 m (un MultiMesh por celda, bando y nivel de detalle) por
## la misma razón que los objetos del campo: Godot mide el rango de visibilidad por objeto entero.

const PROP_SHADER := preload("res://view/prop.gdshader")
const DECAL_SHADER := preload("res://view/ground_decal.gdshader")
const CELL := 250.0
const CELL_MARGIN := 180.0
const MAX_BODIES := 1500  # al pasar de aquí se olvidan los más antiguos
const NEAR := 110.0  # hasta aquí, el modelo detallado
const FAR := 420.0  # más lejos no se dibujan

var height: TerrainHeight
## ¿Se ve este punto? (por defecto sí). La demo lo limita al alcance del puesto de observación.
var visible_filter: Callable = func(_p: Vector2) -> bool: return true

var _order: Array[Dictionary] = []  # de más antiguo a más reciente
var _by_cell: Dictionary = {}  # Vector2i -> Array[Dictionary]
var _nodes: Dictionary = {}  # Vector2i -> Array[MultiMeshInstance3D]
var _dirty: Dictionary = {}  # Vector2i -> true
var _drawn: Dictionary = {}  # Vector2i -> cuerpos dibujados en esa celda
var _mat := ShaderMaterial.new()
var _stain_mat := ShaderMaterial.new()
var _stain_mesh: ArrayMesh


func _init() -> void:
	_mat.shader = PROP_SHADER
	_stain_mat.shader = DECAL_SHADER
	_stain_mat.set_shader_parameter("lift", 0.18)


## La textura de alturas posa las manchas sobre el suelo (la misma que usan los cráteres y los soldados).
func setup(terrain: TerrainHeight, height_tex: Texture2D, rect: Rect2) -> void:
	height = terrain
	_stain_mat.set_shader_parameter("height_tex", height_tex)
	_stain_mat.set_shader_parameter("terrain_origin", rect.position)
	_stain_mat.set_shader_parameter("terrain_size", rect.size)


## Mancha oscura y difusa bajo cada cuerpo: hace que se lean de lejos como tierra marcada.
func _make_stain_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([Vector3.ZERO])
	var cols := PackedColorArray([Color(0.13, 0.06, 0.04, 0.62)])
	var idx := PackedInt32Array()
	for k in 6:
		var a := TAU * k / 6.0
		verts.append(Vector3(cos(a), 0, sin(a)) * 0.95)
		cols.append(Color(0.13, 0.06, 0.04, 0.0))
	for k in 6:
		idx.append_array([0, 1 + (k + 1) % 6, 1 + k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func add_body(side: StringName, pos: Vector2, yaw: float) -> void:
	var b := {"side": side, "pos": pos, "yaw": yaw}
	_order.append(b)
	var c := _cell_of(pos)
	if not _by_cell.has(c):
		_by_cell[c] = []
	_by_cell[c].append(b)
	_dirty[c] = true
	if _order.size() > MAX_BODIES:
		var old: Dictionary = _order.pop_front()
		var oc := _cell_of(old["pos"])
		(_by_cell[oc] as Array).erase(old)
		_dirty[oc] = true


func body_count() -> int:
	return _order.size()


## Cuántos se dibujan (los que pasan el filtro de visibilidad).
func drawn_count() -> int:
	var n := 0
	for c in _drawn:
		n += _drawn[c]
	return n


func dirty_cells() -> int:
	return _dirty.size()


## Reconstruye las celdas con cambios (como mucho `max_cells` por llamada, para no dar tirones).
func flush(max_cells: int = 6) -> void:
	var done := 0
	for c: Vector2i in _dirty.keys():
		if done >= max_cells:
			break
		_rebuild(c)
		_dirty.erase(c)
		done += 1


func _rebuild(cell: Vector2i) -> void:
	for n: Node in _nodes.get(cell, []):
		remove_child(n)  # se quita ya (no al final del frame) para que los nombres no choquen al reconstruir
		n.queue_free()
	_nodes[cell] = []
	_drawn[cell] = 0
	var by_side: Dictionary = {}
	for b: Dictionary in _by_cell.get(cell, []):
		if not visible_filter.call(b["pos"]):
			continue
		if not by_side.has(b["side"]):
			by_side[b["side"]] = []
		by_side[b["side"]].append(b)
	var all_visible: Array = []
	for side: StringName in by_side:
		all_visible.append_array(by_side[side])
	_drawn[cell] = all_visible.size()
	if not all_visible.is_empty() and _stain_mat.get_shader_parameter("height_tex") != null:
		if _stain_mesh == null:
			_stain_mesh = _make_stain_mesh()
		var smm := MultiMesh.new()
		smm.transform_format = MultiMesh.TRANSFORM_3D
		smm.mesh = _stain_mesh
		smm.instance_count = all_visible.size()
		for i in all_visible.size():
			var sp: Vector2 = all_visible[i]["pos"]
			smm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.0).scaled(Vector3(1.0, 1.0, 1.0)), Vector3(sp.x, 0, sp.y)))
		var smmi := MultiMeshInstance3D.new()
		smmi.name = "stains_%d_%d" % [cell.x, cell.y]
		smmi.multimesh = smm
		smmi.material_override = _stain_mat
		smmi.extra_cull_margin = 80.0
		smmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smmi.visibility_range_end = FAR + CELL_MARGIN
		add_child(smmi)
		_nodes[cell].append(smmi)
	for side: StringName in by_side:
		var list: Array = by_side[side]
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = AssetRegistry.get_mesh("%s_fallen" % side, lod)
			mm.instance_count = list.size()
			for i in list.size():
				var p: Vector2 = list[i]["pos"]
				var y := height.height_at(p.x, p.y) if height != null else 0.0
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, list[i]["yaw"]), Vector3(p.x, y + 0.02, p.y)))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "bodies_%s_lod%d_%d_%d" % [side, lod, cell.x, cell.y]
			mmi.multimesh = mm
			mmi.material_override = _mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod == 0:
				mmi.visibility_range_end = NEAR + CELL_MARGIN * 0.5
			else:
				mmi.visibility_range_begin = maxf(NEAR - CELL_MARGIN * 0.5, 1.0)
				mmi.visibility_range_end = FAR + CELL_MARGIN
			add_child(mmi)
			_nodes[cell].append(mmi)
