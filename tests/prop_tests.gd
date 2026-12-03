class_name PropTests
extends RefCounted
## Modelos del campo de batalla, su disposición en el mapa y su vista (celdas, postes caídos),
## más los trucos de arte del terreno.

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	test_models()
	test_registry()
	test_layout()
	test_props_view()
	test_terrain_tricks()
	test_surround_and_sky()
	test_bodies()
	test_scorch()
	completed = true
	return failed


func _luminance(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b


func test_scorch() -> void:
	var sv := ScorchView.new()
	var tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RF))
	sv.setup(tex, Rect2(0, 0, 100, 100))
	for k in ScorchView.MAX_MARKS + 40:
		sv.add_mark(Vector2(k % 90, k % 70))
	check(sv.mark_count() == ScorchView.MAX_MARKS, "las marcas de impacto se quedan en el tope y reciclan las más viejas")
	sv.free()


func test_models() -> void:
	var sizes := {
		"field_gun": [1.2, 2.4, 2.5, 5.0], "howitzer": [1.2, 2.8, 2.0, 5.0], "machine_gun": [0.6, 1.3, 0.6, 1.4],
		"tank_mk1": [2.0, 3.2, 7.0, 11.0], "lorry": [2.5, 3.5, 5.5, 8.0], "telegraph_pole": [5.5, 6.5, 0.0, 0.6],
		"barbed_wire": [1.0, 1.5, 0.0, 0.6], "sandbags": [0.6, 1.0, 0.0, 0.7], "trench": [1.0, 1.6, 0.0, 4.0],
		"dead_tree": [3.5, 5.5, 0.0, 1.5], "crates": [0.5, 1.5, 0.0, 1.2],
		"tree": [8.0, 12.0, 3.0, 7.0], "stump": [1.2, 2.5, 0.0, 1.2], "hedge": [1.2, 2.4, 6.0, 9.0],
		"ruin": [3.5, 6.0, 5.0, 8.5], "spoil": [0.4, 0.8, 5.0, 7.0],
	}
	var over: Array[String] = []
	var winding_bad := 0
	var shape_bad: Array[String] = []
	for key: String in PropModels.keys():
		var b: Array = PropModels.BUDGET[key]
		var m0 := PropModels.build(key, 0)
		var m1 := PropModels.build(key, 1)
		var t0 := AssetRegistry.triangles(m0)
		var t1 := AssetRegistry.triangles(m1)
		if t0 <= 0 or t0 > b[0] or t1 <= 0 or t1 > b[1] or t1 > t0:
			over.append("%s %d/%d (%d/%d)" % [key, t0, t1, b[0], b[1]])
		for mesh in [m0, m1]:
			var arr: Array = (mesh as ArrayMesh).surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				var g := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
				if g.dot(n[i]) >= 0.0 or absf(n[i].length() - 1.0) > 0.01:
					winding_bad += 1
		var bb := m0.get_aabb()
		var sz: Array = sizes[key]
		var depth := maxf(bb.size.x, bb.size.z)
		if bb.size.y < sz[0] or bb.size.y > sz[1] or depth < sz[2] or depth > maxf(sz[3], 0.1) + 12.0:
			shape_bad.append("%s alto %.2f largo %.2f" % [key, bb.size.y, depth])
	check(over.is_empty(), "todos los modelos dentro de su presupuesto de triángulos %s" % (str(over) if not over.is_empty() else "(%d modelos)" % PropModels.keys().size()))
	check(winding_bad == 0, "todas las caras de todos los modelos tienen orientación y normal coherentes")
	check(shape_bad.is_empty(), "tamaños reales plausibles (cañón, tanque Mark I de unos 10 m, camión, poste de 6 m...) %s" % (str(shape_bad) if not shape_bad.is_empty() else ""))
	var tank := PropModels.build("tank_mk1", 0).get_aabb()
	check(tank.size.z > 8.0 and tank.size.z < 10.5 and tank.size.x > 3.5 and tank.size.x < 5.0, "el Mark I mide ~9 m de largo y ~4 m de ancho con los sponsons (%.1f x %.1f)" % [tank.size.z, tank.size.x])
	# Oclusión pintada: la base de cada modelo es más oscura que su parte alta
	var ao_ok := true
	for key in ["field_gun", "tank_mk1", "lorry", "trench", "sandbags", "dead_tree"]:
		var arr: Array = PropModels.build(key, 0).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var lo := 0.0
		var hi := 0.0
		var nlo := 0
		var nhi := 0
		var top := 0.0
		for p in v:
			top = maxf(top, p.y)
		for i in v.size():
			if v[i].y < top * 0.15:
				lo += _luminance(c[i])
				nlo += 1
			elif v[i].y > top * 0.7:
				hi += _luminance(c[i])
				nhi += 1
		if nlo > 0 and nhi > 0 and lo / nlo >= hi / nhi:
			ao_ok = false
	check(ao_ok, "oclusión pintada: la base de cada modelo es más oscura que su parte alta")
	var soldier := AssetRegistry.get_mesh("british_infantry", 0).surface_get_arrays(0)
	var sv: PackedVector3Array = soldier[Mesh.ARRAY_VERTEX]
	var sc: PackedColorArray = soldier[Mesh.ARRAY_COLOR]
	var slo := 0.0
	var shi := 0.0
	var snl := 0
	var snh := 0
	for i in sv.size():
		if sv[i].y < 0.25:
			slo += _luminance(sc[i])
			snl += 1
		elif sv[i].y > 1.3 and sv[i].y < 1.5:
			shi += _luminance(sc[i])
			snh += 1
	check(slo / snl < shi / snh, "los soldados también llevan oclusión pintada (botas más oscuras que el pecho)")


func test_registry() -> void:
	var missing: Array[String] = []
	for key: String in PropModels.keys():
		var m := AssetRegistry.get_mesh(key, 0)
		var m1 := AssetRegistry.get_mesh(key, 1)
		var m2 := AssetRegistry.get_mesh(key, 2)
		if m == null or m1 == null or m2 == null or AssetRegistry.triangles(m) <= 0:
			missing.append(key)
	check(missing.is_empty(), "el registro de assets sirve todos los modelos del campo de batalla %s" % (str(missing) if not missing.is_empty() else ""))
	var f := FileAccess.get_file_as_string("res://data/assets.json")
	var d: Dictionary = JSON.parse_string(f)
	var listed := true
	for key: String in PropModels.keys():
		if not d.has(key):
			listed = false
	check(listed, "data/assets.json lista todos los modelos")


func _digest(layout: Dictionary) -> int:
	return hash(var_to_str(layout))


func test_layout() -> void:
	var comms := DemoScenario.build(1916, false)
	var rect := DemoScenario.WORLD_RECT
	var a := MapLayout.build(1916, comms, rect)
	var b := MapLayout.build(1916, comms, rect)
	var c := MapLayout.build(1917, comms, rect)
	check(_digest(a) == _digest(b), "la disposición del campo es determinista (misma semilla, mismo resultado)")
	check(_digest(a) != _digest(c), "otra semilla da otra disposición")
	var outside := 0
	var total := 0
	for k: String in a:
		for e: Dictionary in a[k]:
			total += 1
			if not rect.has_point(e["pos"]):
				outside += 1
	check(outside == 0, "ningún objeto cae fuera del mapa (%d objetos)" % total)
	check(a["trench"].size() >= 250 and a["barbed_wire"].size() >= 150 and a["crater"].size() >= 100, "hay trincheras, alambradas y cráteres de sobra (%d, %d, %d)" % [a["trench"].size(), a["barbed_wire"].size(), a["crater"].size()])
	check(a["field_gun"].size() >= 4 and a["howitzer"].size() >= 2 and a["machine_gun"].size() >= 4 and a["lorry"].size() >= 1, "hay baterías, ametralladoras y un camión")
	var r_ok := true
	for e: Dictionary in a["crater"]:
		if e["scale"] < 3.0 or e["scale"] > 9.0:
			r_ok = false
	check(r_ok, "los cráteres miden entre 3 y 9 m de radio")
	# Orientación de las trincheras: la británica da la cara al este y la alemana al oeste
	var east := 0.0
	var east_n := 0
	var west := 0.0
	var west_n := 0
	for e: Dictionary in a["trench"]:
		var p: Vector2 = e["pos"]
		var front: Vector3 = Basis(Vector3.UP, e["yaw"]) * Vector3(0, 0, -1)
		if absf(p.x - 930.0) < 12.0 and p.y > -60.0 and p.y < 440.0:
			east += front.x
			east_n += 1
		elif absf(p.x - 1260.0) < 12.0 and p.y > -60.0 and p.y < 440.0:
			west += front.x
			west_n += 1
	check(east_n > 30 and east / east_n > 0.3 and west_n > 30 and west / west_n < -0.3, "la trinchera británica mira al este y la alemana al oeste (%.2f / %.2f)" % [east / maxf(east_n, 1), west / maxf(west_n, 1)])
	var wire_ok := true
	for e: Dictionary in a["barbed_wire"]:
		var p: Vector2 = e["pos"]
		var in_a_belt := false
		for sec: Dictionary in MapLayout.SECTORS:
			if p.y >= sec["z0"] - 5.0 and p.y <= sec["z1"] + 5.0 and p.x >= sec["german_x"] - 105.0 and p.x <= sec["german_x"] - 55.0:
				in_a_belt = true
		if not in_a_belt:
			wire_ok = false
	check(wire_ok, "toda la alambrada está en una franja delante de la trinchera alemana (55 a 105 m)")
	# Postes de telégrafo: cubren toda la línea con separación razonable
	var poles_ok := true
	var line_ids: Array = []
	for id in comms.lines:
		line_ids.append(id)
		var mine: Array = a["telegraph_pole"].filter(func(e: Dictionary) -> bool: return e["line"] == id)
		var last_t := -1.0
		for e: Dictionary in mine:
			if e["t"] < last_t:
				poles_ok = false
			last_t = e["t"]
		var length := comms.hq_pos.distance_to(comms.units[id]["home"])
		var spacing := length / float(maxi(mine.size() - 1, 1))
		if mine.size() < 3 or spacing > 80.0 or spacing < 55.0 or (mine[0]["pos"] as Vector2).distance_to(comms.hq_pos) > 0.1 \
				or (mine[mine.size() - 1]["pos"] as Vector2).distance_to(comms.units[id]["home"]) > 0.1:
			poles_ok = false
	# Paisaje: bosquecillos, setos, pueblos en ruinas, caminos y tiza junto a las trincheras
	check(a["tree"].size() >= 200 and a["hedge"].size() >= 60 and a["ruin"].size() >= 30 and a["road"].size() >= 200 and a["spoil"].size() >= 200,
		"hay árboles, setos, ruinas, caminos y lomos de tiza (%d, %d, %d, %d, %d)" % [a["tree"].size(), a["hedge"].size(), a["ruin"].size(), a["road"].size(), a["spoil"].size()])
	var alive_in_battle := 0
	for k in ["tree", "hedge", "ruin", "road"]:
		for e: Dictionary in a[k]:
			if MapLayout.in_battle_zone(e["pos"], -20.0 if k == "road" else 0.0):
				alive_in_battle += 1
	check(alive_in_battle == 0, "en las trincheras y la tierra de nadie no hay árboles vivos, setos, casas ni caminos")
	var live_near_front := 0
	for e: Dictionary in a["tree"]:
		if MapLayout.in_battle_zone(e["pos"], 200.0):
			live_near_front += 1
	check(live_near_front == 0 and a["stump"].size() > 50, "cerca del frente los árboles son troncos pelados y tocones (%d tocones)" % a["stump"].size())
	check(poles_ok and line_ids.size() == 2, "los postes de telégrafo cubren cada línea de punta a punta, ~70 m entre postes")


func test_props_view() -> void:
	var comms := DemoScenario.build(1916, false)
	var rect := DemoScenario.WORLD_RECT
	var h := TerrainHeight.new(1916)
	var tex := ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RH))
	var layout := MapLayout.build(1916, comms, rect)
	var pv := PropsView.new()
	pv.build(layout, h, tex, rect)
	var total := 0
	for k: String in layout:
		total += layout[k].size()
	check(pv.instance_count == total, "la vista instancia todos los objetos de la disposición (%d)" % total)
	var unlimited := 0
	var biggest := 0
	for c in pv.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi.visibility_range_end <= 0.0:
			unlimited += 1
		biggest = maxi(biggest, mmi.multimesh.instance_count)
	# Si un tipo entero fuera un solo objeto, Godot mediría la distancia a su centro y lo ocultaría todo.
	check(unlimited == 0, "todo objeto tiene alcance de visibilidad (no se dibuja hasta el infinito)")
	check(pv.cell_count > 40 and biggest <= PropsView.CELL * 1.2, "cada tipo se parte en celdas pequeñas para que la distancia se mida bien (%d celdas, la mayor con %d instancias)" % [pv.cell_count, biggest])
	check(pv.triangle_estimate > 0, "estimación del peor caso teórico: %dk triángulos" % (pv.triangle_estimate / 1000))
	# Postes caídos
	var line: StringName = &"bn1"
	var idx := pv.pole_near(line, 0.5)
	var arr: Array = pv.poles_by_line[line]
	check(idx >= 0 and absf(float(arr[idx]["t"]) - 0.5) <= 0.5 / float(arr.size() - 1) + 0.01, "el poste más cercano a la mitad de la línea está a media línea")
	var upright: Transform3D = arr[idx]["xform"]
	var down := PropsView.fallen_transform(upright)
	check(upright.basis.y.dot(Vector3.UP) > 0.99 and down.basis.y.dot(Vector3.UP) < 0.4 and down.origin.distance_to(upright.origin) < 0.5,
		"un poste caído se tumba sobre su base (de %.2f a %.2f de verticalidad)" % [upright.basis.y.dot(Vector3.UP), down.basis.y.dot(Vector3.UP)])
	pv.set_pole_fallen(line, idx, true)  # no debe fallar
	pv.set_pole_fallen(line, idx, false)
	pv.free()


func test_terrain_tricks() -> void:
	var tv := TerrainView.new()
	var flat := tv._color_at(10.0, 10.0, 60.0, 0.0, 0.99)
	var hollow := tv._color_at(10.0, 10.0, 60.0, -6.0, 0.99)
	var crest := tv._color_at(10.0, 10.0, 60.0, 6.0, 0.99)
	check(_luminance(hollow) < _luminance(flat) and _luminance(flat) < _luminance(crest), "oclusión falsa del terreno: hondonadas más oscuras que lo llano y las crestas más claras")
	var steep := tv._color_at(10.0, 10.0, 60.0, 0.0, 0.8)
	check(_luminance(steep) > _luminance(flat), "las pendientes dejan ver la creta (más claras que lo llano)")
	var sat := func(c: Color) -> float: return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
	check(sat.call(flat) < 0.14, "la paleta del terreno es apagada (saturación %.2f)" % sat.call(flat))
	# Malla del mapa entero y alternancia con los trozos
	var h := TerrainHeight.new(1916)
	var small := Rect2(0, 0, 500, 500)
	tv.build(h, small)
	check(not tv.is_overview(), "al construir se usan los trozos de terreno")
	tv.set_overview(true)
	check(tv.is_overview() and not tv._chunk_root.visible, "en el nivel de mapa se dibuja una sola malla y se ocultan los trozos")
	var ov := tv._overview.mesh as ArrayMesh
	var nx := int(ceil(500.0 / 55.0))
	check(AssetRegistry.triangles(ov) == nx * nx * 2, "la malla única del mapa tiene %d triángulos" % (nx * nx * 2))
	tv.set_overview(false)
	check(not tv.is_overview() and tv._chunk_root.visible, "al acercarse vuelven los trozos")
	tv.free()


func test_surround_and_sky() -> void:
	check(WorldView.SKY_SHADER.get_mode() == Shader.MODE_SKY, "el cielo es un shader de cielo (solo se ejecuta en los píxeles sin geometría)")
	var tiers_ok := true
	for t: Dictionary in WorldView.TIERS:
		if not t.has("clouds"):
			tiers_ok = false
	check(tiers_ok, "todos los niveles de calidad dicen si llevan nubes")
	# Eje de la rejilla del terreno de alrededor
	var ax := TerrainView._axis(-500.0, 2250.0, 3000.0, 125.0)
	var mono := true
	for i in ax.size() - 1:
		if ax[i + 1] <= ax[i]:
			mono = false
	check(mono and absf(ax[0] - (-500.0 - 3000.0)) < 0.01 and absf(ax[ax.size() - 1] - (2250.0 + 3000.0)) < 0.01, "el eje de la rejilla crece sin saltos hasta el límite de 3 km")
	check(ax.has(-500.0) and ax.has(2250.0), "los bordes del mapa jugable son líneas de la rejilla (no se pisa con los trozos)")
	var steps_ok := true
	for i in ax.size() - 1:
		if ax[i + 1] - ax[i] > 760.0:
			steps_ok = false
	check(steps_ok, "ninguna celda del paisaje supera ~750 m (evita estiramientos)")
	# Malla del paisaje
	var tv := TerrainView.new()
	var h := TerrainHeight.new(1916)
	var rect := DemoScenario.WORLD_RECT
	var m := tv.make_surround(h, rect)
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var tris := idx.size() / 3
	check(tris > 800 and tris < 4000, "el paisaje tiene ~%d triángulos" % tris)
	var inside := 0
	for i in range(0, idx.size(), 3):
		var c := (v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0
		if rect.has_point(Vector2(c.x, c.z)):
			inside += 1
	check(inside == 0, "ningún triángulo del paisaje cae dentro del mapa jugable")
	var on_edge := 0
	var exact := true
	for p in v:
		if absf(p.x - rect.position.x) < 0.01 and p.z >= rect.position.y and p.z <= rect.end.y:
			on_edge += 1
			if absf(p.y - h.height_at(p.x, p.z)) > 0.01:
				exact = false
	check(on_edge >= 15 and exact, "a lo largo del borde hay un vértice cada ~125 m con la altura real (%d)" % on_edge)
	check(_digest({"m": v}) == _digest({"m": tv.make_surround(h, rect).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]}), "el paisaje es determinista")
	tv.free()


func test_bodies() -> void:
	# Modelos
	var ok := true
	var info: Array[String] = []
	for side in ["british", "german"]:
		var m0 := AssetRegistry.get_mesh("%s_fallen" % side, 0)
		var m1 := AssetRegistry.get_mesh("%s_fallen" % side, 1)
		var t0 := AssetRegistry.triangles(m0)
		var t1 := AssetRegistry.triangles(m1)
		var bb := m0.get_aabb()
		if t0 > 140 or t1 > 40 or t1 >= t0 or bb.size.z < 1.6 or bb.size.z > 2.3 or bb.size.y > 0.45 or bb.size.x > 1.4:
			ok = false
			info.append("%s %d/%d %s" % [side, t0, t1, str(bb.size)])
		var arr: Array = (m0 as ArrayMesh).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size(), 3):
			if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(n[i]) >= 0.0:
				ok = false
	check(ok, "los caídos: tumbados (~1,9 m de largo, <45 cm de alto), dentro de presupuesto y con caras coherentes %s" % (str(info) if not info.is_empty() else ""))
	var cb := AssetRegistry.get_mesh("british_fallen", 0).surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray
	var cg := AssetRegistry.get_mesh("german_fallen", 0).surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray
	var mean := func(cols: PackedColorArray) -> Color:
		var r := 0.0
		var g := 0.0
		var b := 0.0
		for c in cols:
			var q := c.linear_to_srgb()
			r += q.r
			g += q.g
			b += q.b
		return Color(r / cols.size(), g / cols.size(), b / cols.size())
	var mb: Color = mean.call(cb)
	var mg: Color = mean.call(cg)
	check(absf(mb.r - mg.r) + absf(mb.g - mg.g) + absf(mb.b - mg.b) > 0.08, "los caídos de cada bando se distinguen por color")

	# Puestos de la formación y caída gradual
	var crowd := CrowdView.new()
	crowd.setup(ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RH)), Rect2(0, 0, 100, 100))
	var form := crowd.add_formation(24, 2.0, 6, Color.WHITE, false)
	var slots := form.get_meta("slots") as PackedVector3Array
	var uniq := {}
	var inside := true
	for sl in slots:
		uniq[Vector2(snappedf(sl.x, 0.001), snappedf(sl.z, 0.001))] = true
		if absf(sl.z) > 6.0 * 2.0 or sl.x > 1.5 or sl.x < -24.0 / 6.0 * 2.0 * 1.4 - 2.0:
			inside = false
	check(slots.size() == 24 and uniq.size() == 24 and inside, "cada soldado tiene su puesto propio dentro de la huella de la formación (%d puestos)" % slots.size())
	check(CrowdView.slot_offset(form, 5) == slots[5], "`slot_offset` devuelve el puesto pedido")
	var shown := 200.0
	shown = CrowdView.step_alive(shown, 150, 30.0, 0.5)
	check(is_equal_approx(shown, 185.0), "caída gradual: 30 soldados por segundo (en 0,5 s, de 200 a %.0f)" % shown)
	check(CrowdView.step_alive(152.0, 150, 30.0, 1.0) == 150.0, "la caída no se pasa del objetivo")
	check(CrowdView.step_alive(100.0, 150, 30.0, 1.0) == 130.0 and CrowdView.step_alive(140.0, 150, 30.0, 1.0) == 150.0, "los refuerzos también llegan de a poco y sin pasarse")
	# Olas: 200 soldados en 4 olas de 50, 25 m entre olas (anchas y poco profundas, no un bloque)
	var wave := crowd.add_formation(200, 3.2, 50, Color.WHITE, true, "british_infantry", -PI * 0.5, 25.0)
	var wslots := wave.get_meta("slots") as PackedVector3Array
	var zmin := INF
	var zmax := -INF
	var xs := {}
	for sl in wslots:
		zmin = minf(zmin, sl.z)
		zmax = maxf(zmax, sl.z)
		xs[int(round(-sl.x / 25.0))] = true
	check(zmax - zmin > 150.0 and xs.size() == 4, "un batallón avanza en 4 olas de unos 160 m de ancho (%.0f m, %d olas)" % [zmax - zmin, xs.size()])
	# Avance desigual: sin desorden, cada uno en su puesto; con desorden, atrás según su paso y el terreno
	var flat := func(_x: float, _z: float) -> float: return 50.0
	var hill := func(x: float, _z: float) -> float: return x * 0.3
	check(CrowdView.lag_offset(wave, 7, flat) == Vector2(wslots[7].x, wslots[7].z), "en formación cerrada, cada soldado está en su puesto")
	CrowdView.set_ragged(wave, 1.0, Vector2.RIGHT)
	var behind_flat := 0.0
	var behind_hill := 0.0
	var differ := {}
	for i in 50:
		var base := Vector2(wslots[i].x, wslots[i].z)
		behind_flat += base.x - CrowdView.lag_offset(wave, i, flat).x
		behind_hill += base.x - CrowdView.lag_offset(wave, i, hill).x
		differ[snappedf(base.x - CrowdView.lag_offset(wave, i, flat).x, 0.1)] = true
	check(behind_flat > 0.0 and differ.size() > 20, "al avanzar, cada soldado se atrasa a su propio paso (media %.1f m)" % (behind_flat / 50.0))
	check(behind_hill > behind_flat + 50.0 * 3.0, "cuesta arriba se atrasan más (%.1f m frente a %.1f m de media)" % [behind_hill / 50.0, behind_flat / 50.0])
	wave.free()
	form.free()
	crowd.free()

	# Vista de cuerpos
	var bv := BodiesView.new()
	bv.setup(TerrainHeight.new(1916), ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RH)), DemoScenario.WORLD_RECT)
	for i in 6:
		bv.add_body(&"british", Vector2(100 + i * 3, 50), float(i))
	for i in 4:
		bv.add_body(&"german", Vector2(700 + i * 3, 60), float(i))
	check(bv.body_count() == 10 and bv.dirty_cells() == 2, "10 cuerpos en dos celdas pendientes de dibujar (%d celdas)" % bv.dirty_cells())
	bv.flush(1)
	check(bv.dirty_cells() == 1, "la reconstrucción se reparte: una celda por llamada si así se pide")
	bv.flush()
	check(bv.dirty_cells() == 0 and bv.drawn_count() == 10, "tras reconstruir se dibujan los 10")
	var unlimited := 0
	for c in bv.get_children():
		if (c as MultiMeshInstance3D).visibility_range_end <= 0.0:
			unlimited += 1
	check(unlimited == 0, "ningún cuerpo ni mancha se dibuja hasta el infinito")
	# Niebla de guerra: solo se dibujan los que están a la vista
	bv.visible_filter = func(p: Vector2) -> bool: return p.x < 400.0
	for c: Vector2i in bv._by_cell.keys():
		bv._dirty[c] = true
	bv.flush(10)
	check(bv.body_count() == 10 and bv.drawn_count() == 6, "con un filtro de visibilidad existen 10 cuerpos pero solo se dibujan los 6 visibles")
	# Límite
	var cap := BodiesView.new()
	for i in BodiesView.MAX_BODIES + 40:
		cap.add_body(&"british", Vector2(10.0 + float(i % 50), float(i / 50)), 0.0)
	var first_gone := true
	for b: Dictionary in cap._order:
		if (b["pos"] as Vector2) == Vector2(10.0, 0.0):
			first_gone = false
	check(cap.body_count() == BodiesView.MAX_BODIES and first_gone, "al pasar del límite se olvidan los cuerpos más antiguos (%d)" % cap.body_count())
	cap.free()
	bv.free()
