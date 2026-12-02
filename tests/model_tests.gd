class_name ModelTests
extends RefCounted
## Comprobaciones de geometría de los modelos: presupuesto de triángulos, tamaño real,
## pies en el suelo y orientación consistente de las caras.

var failed := 0


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	var lod0 := AssetRegistry.get_mesh("british_infantry", 0)
	var lod1 := AssetRegistry.get_mesh("british_infantry", 1)
	var t0 := AssetRegistry.triangles(lod0)
	var t1 := AssetRegistry.triangles(lod1)
	check(t0 > 0 and t0 <= SoldierModels.LOD0_BUDGET, "soldado británico LOD0 dentro de presupuesto (%d de %d tris)" % [t0, SoldierModels.LOD0_BUDGET])
	check(t1 > 0 and t1 <= SoldierModels.LOD1_BUDGET, "soldado británico LOD1 dentro de presupuesto (%d de %d tris)" % [t1, SoldierModels.LOD1_BUDGET])
	var box := lod0.get_aabb()
	check(box.size.y > 1.70 and box.size.y < 1.82, "altura real de un hombre (%.2f m)" % box.size.y)
	check(absf(box.position.y) < 0.01, "los pies están en y = 0")
	check(box.size.x < 0.8 and box.size.z < 1.2, "huella razonable (%.2f x %.2f m)" % [box.size.x, box.size.z])
	check(lod1.get_aabb().size.y > 1.6 and lod1.get_aabb().size.y < 1.82, "LOD1 mantiene la altura")
	var bad := 0
	var arr := lod0.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in range(0, v.size(), 3):
		# Cara frontal en Godot = horaria: (b-a)x(c-a) apunta contra la normal exterior.
		var g := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
		if g.dot(n[i]) >= 0.0 or absf(n[i].length() - 1.0) > 0.01:
			bad += 1
	check(bad == 0, "todas las caras tienen orientación y normal coherentes")
	return failed
