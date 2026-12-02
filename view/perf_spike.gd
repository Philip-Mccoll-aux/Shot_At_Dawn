extends Node3D
## Spike de rendimiento de la Iteración 1: terreno + multitud instanciada + cámara.
##
## Interactivo:   godot --path . res://scenes/perf_spike.tscn
## Medición:      godot --path . res://scenes/perf_spike.tscn -- --perf-run=30 --tier=0
## (en la Pi usar --tier=0 para calidad Baja). Escribe un informe en user://perf_report.json.

const FORMATIONS := 10
const SOLDIERS_PER_FORMATION := 200  # 10 x 200 = 2000 soldados; con --soldiers mayor se crean más formaciones

var world := WorldView.new()
var hud := PerfHud.new()
var _forms: Array[Dictionary] = []
var _t: float = 0.0
var _start_ms: int = 0
var _perf_seconds: float = 0.0
var _samples: Array[float] = []
var _soldiers: int = 0
var _shot_path: String = ""
var _asset_key: String = "british_infantry"
var _walking := true
var _soldiers_override: int = -1


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	var args := _parse_args()
	world.tier = int(args["tier"]) if args.has("tier") else WorldView.auto_tier()
	# Aislar factores: --shadows=0|1 --scale=0.75 --lod0=600 --far=2000 --fog=0.001 --soldiers=2000
	if args.has("shadows"): world.overrides["shadows"] = args["shadows"] == "1"
	if args.has("scale"): world.overrides["scale"] = float(args["scale"])
	if args.has("lod0"): world.overrides["lod0"] = float(args["lod0"])
	if args.has("far"): world.overrides["far"] = float(args["far"])
	if args.has("fog"): world.overrides["fog"] = float(args["fog"])
	if args.has("asset"): _asset_key = args["asset"]
	if args.has("lod2"): world.overrides["lod2"] = float(args["lod2"])
	if args.has("walk"): _walking = args["walk"] == "1"
	if args.has("flat"): world.crowd.use_height = args["flat"] != "1"
	if args.has("blob"): world.overrides["blob"] = args["blob"] == "1"
	if args.has("grade"): world.overrides["grade"] = args["grade"] == "1"
	if args.has("clouds"): world.overrides["clouds"] = args["clouds"] == "1"
	if args.has("vignette"): world.overrides["vignette"] = args["vignette"] == "1"
	if args.has("soldiers"): _soldiers_override = int(args["soldiers"])
	add_child(world)
	world.build()
	if world.camera == null or world.crowd == null or world.terrain == null:
		_fail("el mundo 3D no se construyó")
		return
	add_child(hud)
	hud.tier_requested.connect(_on_tier)
	hud.extra_info = func() -> String:
		return "%s · %s\nsoldados %d (%d tris c/u) · chunks %d" % [
			RenderingServer.get_video_adapter_name(), ProjectSettings.get_setting("rendering/renderer/rendering_method"),
			_soldiers, world.crowd.triangles_per_soldier(), world.terrain.chunk_count]
	_spawn()
	_apply_density()
	await world.warm_up()  # compila los shaders de cada nivel de detalle antes de medir
	if args.has("perf-run"):
		_perf_seconds = float(args["perf-run"])
		# Sin vsync para no medir en escalones de 16,7 ms ni topar en 60 fps (si el sistema lo permite).
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# El reloj de la medición arranca cuando el mundo ya está construido, no antes.
	_start_ms = Time.get_ticks_msec()
	if args.has("shot"):
		_shot_path = args["shot"]
	if args.has("dist"):
		var fx := Vector2(700, -200)
		if args.has("focus"):
			var xy: PackedStringArray = args["focus"].split(",")
			fx = Vector2(float(xy[0]), float(xy[1]))
		world.camera.focus_on(fx, float(args["dist"]))
		world.camera.pitch = deg_to_rad(float(args.get("pitch", "35")))
		world.camera.focus_on(fx)


## Segundos de reloj real desde el arranque. Se usa en vez de acumular `delta` porque Godot limita
## el delta de los frames muy lentos y la medición duraría mucho más de lo pedido.
func _wall() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
	return out


func _formation_count() -> int:
	if _soldiers_override > 0:
		return maxi(FORMATIONS, int(ceil(_soldiers_override / float(SOLDIERS_PER_FORMATION))))
	return FORMATIONS


func _spawn() -> void:
	for f in _formation_count():
		var mmi := world.crowd.add_formation(SOLDIERS_PER_FORMATION, 2.2, 25, Color.WHITE, _walking, _asset_key)
		_forms.append({
			"node": mmi,
			"start": Vector2(300 + 90 * (f % 10), -400 + 80 * (f % 10) + 40 * (f / 10)),
			"dir": Vector2(1, 0.15).normalized(),
			"phase": f * 37.0,
		})


func _apply_density() -> void:
	var mult: float = WorldView.TIERS[world.tier]["soldier_mult"]
	_soldiers = 0
	for f in _forms:
		var n := int(SOLDIERS_PER_FORMATION * mult)
		if _soldiers_override >= 0:
			n = mini(_soldiers_override / _forms.size(), SOLDIERS_PER_FORMATION)
		CrowdView.set_alive(f["node"], n)
		_soldiers += n


func _on_tier(t: int) -> void:
	world.set_quality(t)
	_apply_density()


## Sale con código 2 y un mensaje claro en vez de quedarse colgado.
func _fail(reason: String) -> void:
	printerr("PERF_ERROR: %s. Suele pasar tras `git pull` si no se reimportó el proyecto; ejecuta:\n  godot --headless --path . --import   (o tools/update.sh)" % reason)
	get_tree().quit(2)


func _process(delta: float) -> void:
	if _perf_seconds > 0.0 and _wall() > _perf_seconds + 15.0:
		_fail("la medición no terminó a tiempo")
		return
	if world.camera == null:
		return
	_t += delta
	for f in _forms:
		var along: float = fposmod(_t * 1.2 + f["phase"], 500.0)
		var p: Vector2 = f["start"] + (f["dir"] as Vector2) * along
		(f["node"] as Node3D).position = Vector3(p.x, 0, p.y)
	if _perf_seconds > 0.0:
		_run_flythrough(delta)
	if _shot_path != "" and _wall() > 3.0:
		get_viewport().get_texture().get_image().save_png(_shot_path)
		get_tree().quit()


## Recorrido de cámara automático para medir: acerca y aleja para cruzar los LOD.
func _run_flythrough(delta: float) -> void:
	var k := _wall() / _perf_seconds
	world.camera.yaw = k * TAU
	world.camera.distance = 60.0 + 540.0 * (0.5 + 0.5 * sin(k * TAU * 2.0))
	world.camera.focus_on(Vector2(700, -200))
	if _wall() > 2.0:  # se descartan los primeros segundos (compilación de shaders)
		_samples.append(delta)
	if _wall() >= _perf_seconds:
		_finish()


func _finish() -> void:
	_samples.sort()
	var total := 0.0
	for s in _samples:
		total += s
	var avg := total / maxf(_samples.size(), 1)
	var p95 := _samples[int(_samples.size() * 0.95)] if _samples.size() > 0 else 0.0
	var report := {
		"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"tier": WorldView.TIERS[world.tier]["name"],
		"overrides": world.overrides,
		"scale_applied": get_viewport().scaling_3d_scale,
		"window": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"soldiers": _soldiers,
		"avg_fps": snappedf(1.0 / maxf(avg, 0.0001), 0.1),
		"p95_frame_ms": snappedf(p95 * 1000.0, 0.1),
		"worst_frame_ms": snappedf((_samples.back() if _samples.size() > 0 else 0.0) * 1000.0, 0.1),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
	}
	print("PERF ", JSON.stringify(report))
	var f := FileAccess.open("user://perf_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	get_tree().quit()
