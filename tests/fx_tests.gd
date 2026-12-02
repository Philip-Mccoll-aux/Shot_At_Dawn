class_name FxTests
extends RefCounted
## Humo, polvo y fogonazos (FxView) y el fuego de la batalla (BattleFire).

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
	test_battle_fire()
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


func _make_fire(fx: FxView, b: Battle, camera_far: bool = false) -> BattleFire:
	var f := BattleFire.new()
	f.fx = fx
	f.battle = b
	f.height = TerrainHeight.new(1916)
	for k in 3:
		f.guns.append({"pos": Vector2(900.0 + k * 12.0, 150.0), "yaw": -PI / 2.0, "heavy": k == 2})
	if camera_far:
		var cam := RtsCamera.new()
		cam.focus = Vector3(-20000, 0, -20000)
		f.camera = cam
	return f


## Avanza la sim hasta `t` y el fuego visible `secs` segundos reales.
func _run_fire(f: BattleFire, fx: FxView, t: int, secs: float) -> void:
	f.battle.sim.run_until(t)
	var n := int(secs / 0.05)
	for i in n:
		f.step(0.05)
		fx.now += 0.05


func test_battle_fire() -> void:
	# Antes de la hora cero: la barrera cae sobre la trinchera alemana
	var b1 := DemoScenario.build_battle(1916)
	var fx1 := FxView.new()
	var f1 := _make_fire(fx1, b1)
	_run_fire(f1, fx1, 3000, 60.0)
	check(f1.impacts > 20 and f1.fired > 10, "con la barrera, impactos en la trinchera alemana y disparos de las baterías (%d, %d)" % [f1.impacts, f1.fired])
	check(f1.counter_impacts == 0 and f1.mg_flashes == 0, "antes de la hora cero no hay contrabatería ni ametralladoras")
	# Mismo estado, mismo fuego
	var b2 := DemoScenario.build_battle(1916)
	var fx2 := FxView.new()
	var f2 := _make_fire(fx2, b2)
	_run_fire(f2, fx2, 3000, 60.0)
	check(f1.impacts == f2.impacts and fx1.spawned_total == fx2.spawned_total, "el fuego visible es determinista")
	# Después de levantar la barrera (y antes de la contrabatería): silencio de la artillería británica
	var b3 := DemoScenario.build_battle(1916)
	var fx3 := FxView.new()
	var f3 := _make_fire(fx3, b3)
	_run_fire(f3, fx3, Battle.ZERO_HOUR + 30, 0.0)
	var i0 := f3.impacts
	for i in 600:
		f3.step(0.05)
	var lifted := true
	for sid in b3.sectors:
		lifted = lifted and not b3.barrage_active(sid)
	check(lifted and f3.impacts == i0 and f3.counter_impacts == 0, "levantada la barrera y antes de la contrabatería no cae nada")
	# Contrabatería y ametralladoras
	_run_fire(f3, fx3, Battle.COUNTER_START + 200, 60.0)
	check(f3.counter_impacts > 5, "la contrabatería alemana cae en tierra de nadie (%d impactos)" % f3.counter_impacts)
	var firing := false
	for sid in b3.sectors:
		firing = firing or b3.german_firing(sid)
	check(not firing or f3.mg_flashes > 0, "si las ametralladoras disparan, se ven sus fogonazos (%d)" % f3.mg_flashes)
	# Inactivo (pausa o mapa) no genera nada
	var b4 := DemoScenario.build_battle(1916)
	var fx4 := FxView.new()
	var f4 := _make_fire(fx4, b4)
	f4.active = false
	_run_fire(f4, fx4, 3000, 20.0)
	check(f4.impacts == 0 and fx4.spawned_total == 0, "en pausa o en el nivel de mapa no se genera nada")
	# Lejos de la cámara tampoco
	var b5 := DemoScenario.build_battle(1916)
	var fx5 := FxView.new()
	var f5 := _make_fire(fx5, b5, true)
	_run_fire(f5, fx5, 3000, 20.0)
	check(f5.impacts == 0 and f5.fired == 0 and fx5.spawned_total == 0, "lejos de la cámara no se generan disparos ni impactos")
	f5.camera.free()
	# Menos cadencia, menos disparos
	var b6 := DemoScenario.build_battle(1916)
	var fx6 := FxView.new()
	var f6 := _make_fire(fx6, b6)
	f6.rate = 0.5
	_run_fire(f6, fx6, 3000, 60.0)
	check(f6.impacts < f1.impacts, "con menos cadencia cae menos (%d contra %d)" % [f6.impacts, f1.impacts])
	for o in [fx1, fx2, fx3, fx4, fx5, fx6, f1, f2, f3, f4, f5, f6]:
		o.free()
