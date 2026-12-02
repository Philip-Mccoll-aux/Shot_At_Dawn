class_name QualityTests
extends RefCounted
## Selección automática de calidad según la GPU y coherencia de los niveles.

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	check(WorldView.tier_for_gpu("V3D 4.2.14.0") == 0, "Raspberry Pi 4B (V3D) -> Low")
	check(WorldView.tier_for_gpu("llvmpipe (LLVM 20.1.2, 256 bits)") == 0, "render por software -> Low")
	check(WorldView.tier_for_gpu("NVIDIA GeForce RTX 3060") == 2, "GPU dedicada NVIDIA -> High")
	check(WorldView.tier_for_gpu("Intel(R) UHD Graphics 620") == 1, "Intel integrada -> Medium")
	check(WorldView.tier_for_gpu("algo desconocido") == 1, "GPU desconocida -> Medium")
	var ok := true
	for i in WorldView.TIERS.size() - 1:
		var a: Dictionary = WorldView.TIERS[i]
		var b: Dictionary = WorldView.TIERS[i + 1]
		if a["scale"] > b["scale"] or a["lod0"] > b["lod0"]:
			ok = false
	check(ok, "los niveles suben de calidad de forma monótona")
	check(not WorldView.TIERS[0]["shadows"], "Low no usa sombras reales (cuestan ~28 fps en la Pi)")
	completed = true
	return failed
