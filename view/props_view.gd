class_name PropsView
extends Node3D
## Convierte la disposición del campo de batalla (MapLayout) en instancias: un MultiMesh por tipo de
## objeto y nivel de detalle (una llamada de dibujo cada uno). Los objetos no se mueven, así que se
## posan sobre el terreno una sola vez, en CPU, al construir. Los cráteres son manchas en el suelo.

const PROP_SHADER := preload("res://view/prop.gdshader")
const DECAL_SHADER := preload("res://view/ground_decal.gdshader")
const LOD_SWITCH := 170.0  # metros a los que los modelos con dos niveles pasan al simple
## Godot mide el rango de visibilidad por objeto entero, no por instancia: cada tipo se parte en celdas
## espaciales (como los chunks del terreno) para que la distancia se mida a cada celda y no al conjunto.
const CELL := 250.0
const CELL_MARGIN := 180.0  # la distancia se mide al centro de la celda: se suma media diagonal

## Distancia máxima a la que se dibuja cada tipo (lo pequeño desaparece antes).
const RANGES := {
	"trench": 700.0, "barbed_wire": 520.0, "sandbags": 450.0, "dead_tree": 900.0,
	"telegraph_pole": 1100.0, "field_gun": 1400.0, "howitzer": 1400.0, "machine_gun": 380.0,
	"lorry": 1200.0, "crates": 420.0, "tank_mk1": 1400.0, "crater": 650.0,
}

var instance_count: int = 0
var cell_count: int = 0
## Triángulos si TODO se dibujara a máximo detalle (peor caso teórico; el rango de visibilidad lo reduce).
var triangle_estimate: int = 0
## Para los postes de telégrafo: línea -> [{"mm": MultiMesh, "slot": int, "t": float, "xform": Transform3D}]
var poles_by_line: Dictionary = {}

var _crater_mesh: ArrayMesh
var _prop_mat: ShaderMaterial


func build(layout: Dictionary, height: TerrainHeight, height_tex: Texture2D, rect: Rect2) -> void:
	_prop_mat = ShaderMaterial.new()
	_prop_mat.shader = PROP_SHADER
	for key: String in layout:
		var entries: Array = layout[key]
		if entries.is_empty():
			continue
		if key == "crater":
			_build_craters(entries, height_tex, rect)
		else:
			_build_props(key, entries, height)


static func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func _build_props(key: String, entries: Array, height: TerrainHeight) -> void:
	var lod0 := AssetRegistry.get_mesh(key, 0)
	var lod1 := AssetRegistry.get_mesh(key, 1)
	var two_lods := lod1 != lod0 and AssetRegistry.triangles(lod1) < AssetRegistry.triangles(lod0)
	var xforms: Array[Transform3D] = []
	var cells: Dictionary = {}  # Vector2i -> Array[int] (índices de entradas)
	for i in entries.size():
		var e: Dictionary = entries[i]
		var p: Vector2 = e["pos"]
		var s: float = e.get("scale", 1.0)
		var basis := Basis(Vector3.UP, e["yaw"]) * Basis.from_scale(Vector3(s, s, s))
		xforms.append(Transform3D(basis, Vector3(p.x, height.height_at(p.x, p.y), p.y)))
		var c := _cell_of(p)
		if not cells.has(c):
			cells[c] = []
		cells[c].append(i)
	var far: float = RANGES.get(key, 800.0) + CELL_MARGIN
	var pole_slots: Dictionary = {}  # índice de entrada -> [mm, slot]
	for cell: Vector2i in cells:
		var idxs: Array = cells[cell]
		for lod in (2 if two_lods else 1):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = lod0 if lod == 0 else lod1
			mm.instance_count = idxs.size()
			for k in idxs.size():
				mm.set_instance_transform(k, xforms[idxs[k]])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_lod%d_%d_%d" % [key, lod, cell.x, cell.y]
			mmi.multimesh = mm
			mmi.material_override = _prop_mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if two_lods:
				if lod == 0:
					mmi.visibility_range_end = LOD_SWITCH + CELL_MARGIN * 0.5
				else:
					mmi.visibility_range_begin = maxf(LOD_SWITCH - CELL_MARGIN * 0.5, 1.0)
					mmi.visibility_range_end = far
			else:
				mmi.visibility_range_end = far
			add_child(mmi)
			cell_count += 1
			triangle_estimate += idxs.size() * AssetRegistry.triangles(mm.mesh)
			if key == "telegraph_pole" and lod == 0:
				for k in idxs.size():
					pole_slots[idxs[k]] = [mm, k]
	instance_count += entries.size()
	if key == "telegraph_pole":
		for i in entries.size():
			var line: StringName = entries[i]["line"]
			if not poles_by_line.has(line):
				poles_by_line[line] = []
			poles_by_line[line].append({"mm": pole_slots[i][0], "slot": pole_slots[i][1], "t": entries[i]["t"], "xform": xforms[i]})


func _build_craters(entries: Array, height_tex: Texture2D, rect: Rect2) -> void:
	if _crater_mesh == null:
		_crater_mesh = _make_crater_mesh()
	var tris := (_crater_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var cells: Dictionary = {}
	for i in entries.size():
		var c := _cell_of(entries[i]["pos"])
		if not cells.has(c):
			cells[c] = []
		cells[c].append(i)
	var mat := ShaderMaterial.new()
	mat.shader = DECAL_SHADER
	mat.set_shader_parameter("height_tex", height_tex)
	mat.set_shader_parameter("terrain_origin", rect.position)
	mat.set_shader_parameter("terrain_size", rect.size)
	for cell: Vector2i in cells:
		var idxs: Array = cells[cell]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _crater_mesh
		mm.instance_count = idxs.size()
		for k in idxs.size():
			var i: int = idxs[k]
			var e: Dictionary = entries[i]
			var p: Vector2 = e["pos"]
			var r: float = e["scale"]
			var b := Basis(Vector3.UP, i * 0.9).scaled(Vector3(r, 1.0, r * (0.85 + 0.3 * float(i % 3) / 2.0)))
			mm.set_instance_transform(k, Transform3D(b, Vector3(p.x, 0, p.y)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "crater_%d_%d" % [cell.x, cell.y]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 80.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = RANGES["crater"] + CELL_MARGIN
		add_child(mmi)
		cell_count += 1
		triangle_estimate += idxs.size() * tris
	instance_count += entries.size()


## Disco de 3 anillos: centro de barro oscuro, pared húmeda y labio claro de tierra removida.
func _make_crater_mesh() -> ArrayMesh:
	var sides := 8
	var rings := [
		[0.0, Color(0.12, 0.10, 0.08, 0.72)],
		[0.45, Color(0.16, 0.13, 0.10, 0.66)],
		[0.78, Color(0.27, 0.22, 0.16, 0.5)],
		[0.93, Color(0.56, 0.50, 0.40, 0.45)],
		[1.0, Color(0.56, 0.50, 0.40, 0.0)],
	]
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	cols.append(rings[0][1])
	for r in range(1, rings.size()):
		for k in sides:
			var a := TAU * k / sides
			verts.append(Vector3(cos(a), 0, sin(a)) * rings[r][0])
			cols.append(rings[r][1])
	for k in sides:  # abanico central
		idx.append_array([0, 1 + (k + 1) % sides, 1 + k])
	for r in range(1, rings.size() - 1):
		var a0 := 1 + (r - 1) * sides
		var a1 := 1 + r * sides
		for k in sides:
			var k2 := (k + 1) % sides
			idx.append_array([a0 + k, a0 + k2, a1 + k2, a0 + k, a1 + k2, a1 + k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Un poste caído (la línea cortada se ve en el campo) o de pie.
func set_pole_fallen(line: StringName, pole_index_in_line: int, fallen: bool) -> void:
	if not poles_by_line.has(line):
		return
	var info: Dictionary = poles_by_line[line][pole_index_in_line]
	var x: Transform3D = fallen_transform(info["xform"]) if fallen else info["xform"]
	(info["mm"] as MultiMesh).set_instance_transform(info["slot"], x)


## Transformación de un poste tumbado a partir de la del poste de pie.
static func fallen_transform(upright: Transform3D) -> Transform3D:
	return Transform3D(upright.basis * Basis(Vector3.BACK, deg_to_rad(78.0)), upright.origin + Vector3(0, 0.3, 0))


## Índice (dentro de su línea) del poste más cercano a la fracción `t` de la línea.
func pole_near(line: StringName, t: float) -> int:
	if not poles_by_line.has(line):
		return -1
	var best := 0
	var best_d := INF
	var arr: Array = poles_by_line[line]
	for i in arr.size():
		var d := absf(float(arr[i]["t"]) - t)
		if d < best_d:
			best_d = d
			best = i
	return best
