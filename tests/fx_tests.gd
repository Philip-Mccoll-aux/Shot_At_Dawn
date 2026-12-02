class_name FxTests
extends RefCounted
## Humo, polvo y fogonazos (FxView) y el bombardeo de ambiente (AmbientFire).

var failed := 0
var completed := false


func check(cond: bool, name: String) -> void:
	if cond:
		print("  ok   ", name)
	else:
		print("  FAIL ", name)
		failed += 1


func run() -> int:
	test_fx_view()
	test_ambient()
	test_quality_scaling()
	completed = true
	return failed


func test_fx_view() -> void:
	check(FxView.SHADER.get_mode() == Shader.MODE_SPATIAL, "el shader de humo es un shader de objetos 3D")
	var fx := FxView.new()
	check(fx.capacity() == 160 and fx.active_count() == 0, "al empezar no hay humo (capacidad %d)" % fx.capacity())
	# Una bocanada con retardo: empieza, vive y termina
	fx.puff(FxView.Kind.SMOKE, Vector3.ZERO, 5.0, 2.0, 1.0)
	fx.now = 0.5
	check(fx.active_count() == 0, "una bocanada con retardo todavía no ha nacido")
	fx.now = 1.5
	check(fx.active_count() == 1, "a mitad de su vida está activa")
	fx.now = 3.6
	check(fx.active_count() == 0, "al acabar su vida deja de contar")
	# Buffer circular
	var ring := FxView.new()
	ring.set_capacity(20)
	for i in 25:
		ring.puff(FxView.Kind.DIRT, Vector3.ZERO, 3.0, 10.0)
	check(ring.spawned_total == 25 and ring._log.size() == 20 and ring.active_count() == 20, "el buffer circular se llena y reutiliza las ranuras más viejas (20 vivas de 25 creadas)")
	check(ring.capacity() == 20, "el buffer no crece")
	# Efectos compuestos
	var a := FxView.new()
	a.muzzle_blast(Vector3(0, 2, 0), Vector3(1, 0, 0), false)
	var flashes := 0
	var smokes := 0
	for e: Dictionary in a._log:
		if e["spawn"] > -999.0:
			if e["kind"] == FxView.Kind.FLASH:
				flashes += 1
			elif e["kind"] == FxView.Kind.SMOKE:
				smokes += 1
	check(flashes == 1 and smokes == 5, "un disparo: 1 fogonazo y 5 bocanadas de humo (%d y %d)" % [flashes, smokes])
	var flash_life := 99.0
	for e: Dictionary in a._log:
		if e["spawn"] > -999.0 and e["kind"] == FxView.Kind.FLASH:
			flash_life = e["life"]
	check(flash_life < 0.4, "el fogonazo dura una fracción de segundo (%.2f s)" % flash_life)
	var b := FxView.new()
	b.shell_burst(Vector3(100, 60, 100))
	var cols := {0: 0, 1: 0, 2: 0}
	var smoke_life_min := 999.0
	var dirt_life_max := 0.0
	for e: Dictionary in b._log:
		if e["spawn"] > -999.0:
			cols[e["kind"]] += 1
			if e["kind"] == FxView.Kind.SMOKE:
				smoke_life_min = minf(smoke_life_min, e["life"])
			if e["kind"] == FxView.Kind.DIRT:
				dirt_life_max = maxf(dirt_life_max, e["life"])
	check(cols[0] == 1 and cols[2] == 6 and cols[1] == 8 and b.spawned_total == 15, "un impacto: fogonazo, 6 de tierra y 8 de humo (%s)" % str(cols))
	check(smoke_life_min >= 18.0 and dirt_life_max <= 4.0, "la columna de humo tarda en disiparse (≥ %.0f s) y la tierra cae pronto (≤ %.1f s)" % [smoke_life_min, dirt_life_max])
	# Capacidad: cambiar la capacidad borra lo anterior
	b.set_capacity(60)
	check(b.capacity() == 60 and b.active_count() == 0, "cambiar la capacidad limpia los efectos en curso")
	for f in [fx, ring, a, b]:
		f.free()


func test_quality_scaling() -> void:
	var counts: Array[int] = []
	for d in [1.0, 0.85, 0.6]:
		var f := FxView.new()
		f.density = d
		f.shell_burst(Vector3.ZERO)
		counts.append(f.spawned_total)
		f.free()
	check(counts[0] > counts[1] and counts[1] > counts[2] and counts[2] >= 3, "menos densidad = menos bocanadas por impacto (%s): la calidad Baja dibuja menos humo" % str(counts))
	var tiers_ok := true
	var prev := 0
	for t: Dictionary in WorldView.TIERS:
		if not (t.has("fx_capacity") and t.has("fx_density")) or t["fx_capacity"] < prev:
			tiers_ok = false
		prev = t["fx_capacity"]
	check(tiers_ok and WorldView.TIERS[0]["fx_capacity"] < WorldView.TIERS[2]["fx_capacity"], "los niveles de calidad fijan cuánto humo cabe a la vez, de menos a más")


func _make_ambient(fx: FxView, camera_far: bool = false) -> AmbientFire:
	var amb := AmbientFire.new()
	amb.fx = fx
	amb.height = TerrainHeight.new(1916)
	for k in 3:
		amb.guns.append({"pos": Vector2(150.0 + k * 12.0, -150.0), "yaw": -PI / 2.0, "heavy": k == 2})
	for k in 6:
		amb.targets.append(Vector2(1250.0, 20.0 + k * 60.0))
	amb.counter_targets.append(Vector2(930.0, 100.0))
	if camera_far:
		var cam := RtsCamera.new()
		cam.focus = Vector3(-20000, 0, -20000)
		amb.camera = cam
	return amb


func test_ambient() -> void:
	var fx1 := FxView.new()
	var a1 := _make_ambient(fx1)
	var fx2 := FxView.new()
	var a2 := _make_ambient(fx2)
	for i in 2400:  # 120 s a 20 pasos por segundo
		a1.step(0.05)
		fx1.now += 0.05
		a2.step(0.05)
		fx2.now += 0.05
	check(a1.fired > 20 and a1.fired < 120, "en 2 minutos las baterías disparan una cadencia razonable (%d disparos)" % a1.fired)
	check(a1.impacts > 0 and a1.impacts <= a1.fired + 40, "los proyectiles caen después de volar (%d impactos)" % a1.impacts)
	check(a1.fired == a2.fired and a1.impacts == a2.impacts and fx1.spawned_total == fx2.spawned_total, "el bombardeo es determinista (misma semilla, mismo fuego)")
	# Los impactos caen en las zonas previstas
	check(fx1.spawned_total > a1.fired * 6, "cada disparo y cada impacto dejan su humo")
	# Pausa
	var fx3 := FxView.new()
	var a3 := _make_ambient(fx3)
	a3.active = false
	for i in 400:
		a3.step(0.05)
	check(a3.fired == 0 and fx3.spawned_total == 0, "en pausa o en el nivel de mapa no se genera nada")
	# Lejos de la cámara no se generan efectos (ocuparían el buffer sin verse)
	var fx4 := FxView.new()
	var a4 := _make_ambient(fx4, true)
	for i in 800:
		a4.step(0.05)
	check(a4.fired == 0 and a4.impacts == 0 and fx4.spawned_total == 0, "lejos de la cámara no se generan disparos ni impactos")
	a4.camera.free()
	# Cadencia: la calidad baja dispara menos
	var fxs := FxView.new()
	var slow := _make_ambient(fxs)
	slow.rate = 0.6
	for i in 2400:
		slow.step(0.05)
		fxs.now += 0.05
	check(slow.fired < a1.fired, "con menos cadencia se dispara menos (%d contra %d)" % [slow.fired, a1.fired])
	for o in [fx1, fx2, fx3, fx4, fxs]:
		o.free()
