class_name PropsView
extends Node3D
## Convierte la disposición del campo de batalla (MapLayout) en instancias: un MultiMesh por tipo de
## objeto y nivel de detalle (una llamada de dibujo cada uno). Los objetos no se mueven, así que se
## posan sobre el terreno una sola vez, en CPU, al construir. Los cráteres son manchas en el suelo.

const PROP_SHADER := preload("res://view/prop.gdshader")
const DECAL_SHADER := preload("res://view/ground_decal.gdshader")
const DRAPE_SHADER := preload("res://view/ground_drape.gdshader")
const ROAD_COLOR := Color(0.62, 0.57, 0.47)
const LOD_SWITCH := 170.0  # metros a los que los modelos con dos niveles pasan al simple
## Godot mide el rango de visibilidad por objeto entero, no por instancia: cada tipo se parte en celdas
## espaciales (como los chunks del terreno) para que la distancia se mida a cada celda y no al conjunto.
const CELL := 250.0
const CELL_MARGIN := 180.0  # la distancia se mide al centro de la celda: se suma media diagonal

## Distancia máxima a la que se dibuja cada tipo (lo pequeño desaparece antes).
const RANGES := {
	"trench": 520.0, "barbed_wire": 440.0, "sandbags": 400.0, "dead_tree": 800.0,
	"telegraph_pole": 1000.0, "field_gun": 1400.0, "howitzer": 1400.0, "machine_gun": 380.0,
	"lorry": 1200.0, "crates": 420.0, "tank_mk1": 1400.0, "crater": 520.0,
	"tree": 1000.0, "stump": 450.0, "hedge": 600.0, "ruin": 1000.0, "spoil": 600.0, "road": 600.0,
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
		elif key == "road":
			_build_roads(entries, height_tex, rect)
		else:
			_build_props(key, entries, height)


## El paisaje (árboles, setos, ruinas, caminos) se ve de lejos y es barato por instancia: celdas más
## grandes = menos llamadas de dibujo.
const LANDSCAPE := ["tree", "stump", "hedge", "ruin", "spoil", "road"]
const LANDSCAPE_CELL := 560.0


static func _cell_of(p: Vector2, size: float = CELL) -> Vector2i:
	return Vector2i(int(floor(p.x / size)), int(floor(p.y / size)))


## Qué parte del alcance de dibujo se usa (1 = todo). Los niveles de calidad bajos acortan el alcance de los
## objetos del paisaje y de las trincheras: en el frente real hay muchos más y la Pi no los aguanta lejos.
func set_range_scale(f: float) -> void:
	for c in get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.has_meta("base_end"):
			mmi.visibility_range_end = float(mmi.get_meta("base_end")) * f


func _remember_range(mmi: MultiMeshInstance3D) -> void:
	if mmi.visibility_range_end > 0.0:
		mmi.set_meta("base_end", mmi.visibility_range_end)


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
		var c := _cell_of(p, LANDSCAPE_CELL if key in LANDSCAPE else CELL)
		if not cells.has(c):
			cells[c] = []
		cells[c].append(i)
	var margin := 400.0 if key in LANDSCAPE else CELL_MARGIN  # media diagonal de la celda
	var far: float = RANGES.get(key, 800.0) + margin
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
					_remember_range(mmi)
			else:
				mmi.visibility_range_end = far
				_remember_range(mmi)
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
	mat.shader = DRAPE_SHADER  # cada vértice sobre el suelo: en una ladera el cráter no se entierra ni flota
	mat.set_shader_parameter("lift", 0.1)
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
		_remember_range(mmi)
		add_child(mmi)
		cell_count += 1
		triangle_estimate += idxs.size() * tris
	instance_count += entries.size()


## Caminos: tramos de franja pintada (7 m, se solapan con el siguiente) que siguen el suelo vértice a vértice.
func _build_roads(entries: Array, height_tex: Texture2D, rect: Rect2) -> void:
	var mesh := _make_road_mesh()
	var tris := (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var cells: Dictionary = {}
	for i in entries.size():
		var c := _cell_of(entries[i]["pos"], LANDSCAPE_CELL)
		if not cells.has(c):
			cells[c] = []
		cells[c].append(i)
	var mat := ShaderMaterial.new()
	mat.shader = DRAPE_SHADER
	mat.set_shader_parameter("height_tex", height_tex)
	mat.set_shader_parameter("terrain_origin", rect.position)
	mat.set_shader_parameter("terrain_size", rect.size)
	for cell: Vector2i in cells:
		var idxs: Array = cells[cell]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = idxs.size()
		for k in idxs.size():
			var e: Dictionary = entries[idxs[k]]
			var p: Vector2 = e["pos"]
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, e["yaw"]), Vector3(p.x, 0, p.y)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "road_%d_%d" % [cell.x, cell.y]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 80.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = RANGES["road"] + 400.0
		_remember_range(mmi)
		add_child(mmi)
		cell_count += 1
		triangle_estimate += idxs.size() * tris
	instance_count += entries.size()


## Franja de 7 x 5 m a lo largo de X: centro claro y bordes que se funden con el suelo.
func _make_road_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var across := [[-2.6, 0.0], [-1.6, 0.8], [1.6, 0.8], [2.6, 0.0]]
	var segs := 3
	for i in segs + 1:
		var x := -3.6 + 7.2 * float(i) / segs
		for a: Array in across:
			verts.append(Vector3(x, 0, a[0]))
			var c := ROAD_COLOR
			c.a = a[1]
			cols.append(c)
	for i in segs:
		for j in 3:
			var a := i * 4 + j
			idx.append_array([a, a + 4, a + 5, a, a + 5, a + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Disco de 3 anillos: centro de barro oscuro, pared húmeda y labio claro de tierra removida.
func _make_crater_mesh() -> ArrayMesh:
	var sides := 8
	var rings := [
		[0.0, Color(0.20, 0.23, 0.25, 0.80)],
		[0.45, Color(0.22, 0.24, 0.25, 0.74)],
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
