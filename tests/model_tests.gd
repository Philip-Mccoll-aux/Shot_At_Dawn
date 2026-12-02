class_name ModelTests
extends RefCounted
## Comprobaciones de geometría de los modelos: presupuesto de triángulos, tamaño real,
## pies en el suelo y orientación consistente de las caras.

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	for key in ["british_infantry", "german_infantry"]:
		_check_asset(key)
	_check_distinct()
	completed = true
	return failed


func _check_asset(key: String) -> void:
	var lod0 := AssetRegistry.get_mesh(key, 0)
	var lod1 := AssetRegistry.get_mesh(key, 1)
	var t0 := AssetRegistry.triangles(lod0)
	var t1 := AssetRegistry.triangles(lod1)
	check(t0 > 0 and t0 <= SoldierModels.LOD0_BUDGET, "%s LOD0 dentro de presupuesto (%d de %d tris)" % [key, t0, SoldierModels.LOD0_BUDGET])
	check(t1 > 0 and t1 <= SoldierModels.LOD1_BUDGET, "%s LOD1 dentro de presupuesto (%d de %d tris)" % [key, t1, SoldierModels.LOD1_BUDGET])
	var far := AssetRegistry.get_mesh(key, 2)
	var t2 := AssetRegistry.triangles(far)
	check(t2 > 0 and t2 <= SoldierModels.LOD2_BUDGET, "%s LOD2 (impostor) dentro de presupuesto (%d de %d tris)" % [key, t2, SoldierModels.LOD2_BUDGET])
	check(far.get_aabb().size.y > 1.6 and far.get_aabb().size.y < 1.82, "%s: el impostor mantiene la altura" % key)
	var box := lod0.get_aabb()
	check(box.size.y > 1.70 and box.size.y < 1.82, "%s: altura real de un hombre (%.2f m)" % [key, box.size.y])
	check(absf(box.position.y) < 0.01, "%s: los pies están en y = 0" % key)
	check(box.size.x < 0.8 and box.size.z < 1.2, "%s: huella razonable (%.2f x %.2f m)" % [key, box.size.x, box.size.z])
	check(lod1.get_aabb().size.y > 1.6 and lod1.get_aabb().size.y < 1.82, "%s: LOD1 mantiene la altura" % key)
	var bad := 0
	for mesh in [lod0, lod1]:
		var arr: Array = (mesh as ArrayMesh).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size(), 3):
			# Cara frontal en Godot = horaria: (b-a)x(c-a) apunta contra la normal exterior.
			var g := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
			if g.dot(n[i]) >= 0.0 or absf(n[i].length() - 1.0) > 0.01:
				bad += 1
	check(bad == 0, "%s: todas las caras tienen orientación y normal coherentes" % key)


## Los dos ejércitos deben distinguirse de lejos: el color medio del LOD1 difiere.
func _check_distinct() -> void:
	var a := _mean_color(AssetRegistry.get_mesh("british_infantry", 1))
	var b := _mean_color(AssetRegistry.get_mesh("german_infantry", 1))
	var diff := absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
	check(diff > 0.12, "británicos y alemanes se distinguen por color a distancia (diferencia %.2f)" % diff)
	# El alemán debe distinguirse por silueta: su casco es más ancho que el británico.
	var wa := _helmet_width(AssetRegistry.get_mesh("british_infantry", 0))
	var wb := _helmet_width(AssetRegistry.get_mesh("german_infantry", 0))
	check(wb > wa, "el casco alemán tiene cubrenucas más ancho que el británico (%.2f vs %.2f m)" % [wb, wa])


func _mean_color(mesh: Mesh) -> Color:
	var cols: PackedColorArray = (mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var r := 0.0
	var g := 0.0
	var b := 0.0
	for c in cols:
		var srgb := c.linear_to_srgb()  # los modelos guardan lineal; se compara como lo ve el ojo
		r += srgb.r
		g += srgb.g
		b += srgb.b
	var n := float(cols.size())
	return Color(r / n, g / n, b / n)


func _helmet_width(mesh: Mesh) -> float:
	var v: PackedVector3Array = (mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo := 1e9
	var hi := -1e9
	for p in v:
		if p.y > 1.60 and p.y < 1.80:
			lo = minf(lo, p.z)
			hi = maxf(hi, p.z)
	return hi - lo
