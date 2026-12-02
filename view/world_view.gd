class_name WorldView
extends Node3D
## Mundo 3D: terreno, luz, niebla, multitudes y cámara. Solo lee el estado de la sim.
## La calidad es la combinación de un nivel de calidad (por GPU) y un presupuesto por nivel de
## zoom (qué hace falta dibujar a cada altura de cámara).

## Niveles de calidad. Medido en Raspberry Pi 4B (calidad Baja): sombras reales −20..28 fps, escala
## 1.0 contra 0.75 −5..10 fps, terreno cercano 900 m contra 350 m −3 fps; los soldados lejanos como
## impostor ganan +10 fps. `grade`: corrección de color (pasada de pantalla completa); `vignette`:
## viñeta (un cuadrado translúcido).
const SKY_SHADER := preload("res://view/sky.gdshader")

const TIERS := [
	{"name": "Low", "lod0": 350.0, "far": 2500.0, "fog": 0.0009, "shadows": false, "scale": 0.75, "soldier_mult": 1.0, "blob": true, "lod2": 120.0, "grade": false, "vignette": false, "clouds": true, "fx_capacity": 130, "fx_density": 0.6},
	{"name": "Medium", "lod0": 500.0, "far": 3000.0, "fog": 0.0006, "shadows": false, "scale": 0.9, "soldier_mult": 1.0, "blob": true, "lod2": 150.0, "grade": true, "vignette": true, "clouds": true, "fx_capacity": 200, "fx_density": 0.85},
	{"name": "High", "lod0": 900.0, "far": 3500.0, "fog": 0.0004, "shadows": true, "scale": 1.0, "soldier_mult": 1.0, "blob": true, "lod2": 200.0, "grade": true, "vignette": true, "clouds": true, "fx_capacity": 300, "fx_density": 1.0},
]

## Qué hace falta dibujar a cada nivel de zoom de la cámara (0 mapa, 1 batalla, 2 escaramuza).
## `lod0`: alcance del terreno detallado; `fog`: multiplicador de niebla; `crowds`: si se dibujan
## soldados (en el mapa son símbolos); `lod_switch`/`lod2`: distancias a las que los soldados pasan
## al modelo simple y al impostor.
const LEVEL_BUDGET := [
	{"lod0": 1.0, "fog": 0.05, "crowds": false, "lod_switch": 60.0, "lod2": 120.0},
	{"lod0": 260.0, "fog": 0.25, "crowds": true, "lod_switch": 70.0, "lod2": 160.0},
	{"lod0": 180.0, "fog": 0.4, "crowds": true, "lod_switch": 110.0, "lod2": 280.0},
	{"lod0": 120.0, "fog": 0.6, "crowds": true, "lod_switch": 150.0, "lod2": 320.0},
]

signal quality_changed(tier: int)

var rect := DemoScenario.WORLD_RECT
var height_tex: Texture2D
var height := TerrainHeight.new()
var terrain := TerrainView.new()
var crowd := CrowdView.new()
var camera := RtsCamera.new()
var tier: int = 1
## Ajustes sueltos que pisan el nivel de calidad (para aislar factores al medir):
## claves "lod0", "far", "fog", "shadows", "scale", "blob", "lod2", "grade", "vignette", "clouds",
## "fx_capacity" (bocanadas de humo a la vez) y "fx_density" (bocanadas por efecto).
var overrides: Dictionary = {}

var _env := Environment.new()
var _light := DirectionalLight3D.new()
var _fog_base: float = 0.0009
var fog_mult: float = 1.0  # solo para capturas comparativas (--fog)
var _vignette := CanvasLayer.new()
var _sky_mat := ShaderMaterial.new()
var _t: float = 0.0


func build(seed_value: int = 1916) -> void:
	height = TerrainHeight.new(seed_value)
	terrain.build(height, rect)
	add_child(terrain)
	height_tex = TerrainView.make_height_texture(height, rect)
	crowd.setup(height_tex, rect)
	add_child(crowd)

	# Ambiente: sol bajo y cálido contra un ambiente frío y gris. El contraste de temperatura de
	# color hace que el relieve y los volúmenes se lean mejor con modelos sencillos.
	_sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED  # el ambiente sale de un color, no del cielo
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.50, 0.53, 0.60)
	_env.ambient_light_energy = 0.55
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.56, 0.53, 0.47)  # calima ligeramente cálida y sucia
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_light.rotation_degrees = Vector3(-30, 35, 0)  # sol bajo: sombras de relieve largas
	_light.light_color = Color(1.0, 0.88, 0.70)
	_light.light_energy = 1.6
	_light.directional_shadow_max_distance = 500.0
	add_child(_light)

	_make_vignette()
	_add_border()
	camera.bounds = rect
	camera.height_fn = height.height_at
	add_child(camera)
	camera.moved.connect(_update_fog)
	camera.level_changed.connect(func(_l: int) -> void: apply_budget())
	camera.focus_on(Vector2(600, 0), camera.zoom_levels[1]["distance"])
	set_quality(tier)


## Línea fina que marca el límite de la zona de operaciones (el terreno de fuera es solo paisaje).
func _add_border() -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.78, 0.55, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, mat)
	var pts: Array[Vector2] = []
	var step := 40.0
	var x := rect.position.x
	while x < rect.end.x:
		pts.append(Vector2(x, rect.position.y))
		x += step
	var z := rect.position.y
	while z < rect.end.y:
		pts.append(Vector2(rect.end.x, z))
		z += step
	x = rect.end.x
	while x > rect.position.x:
		pts.append(Vector2(x, rect.end.y))
		x -= step
	z = rect.end.y
	while z > rect.position.y:
		pts.append(Vector2(rect.position.x, z))
		z -= step
	pts.append(pts[0])
	for p in pts:
		im.surface_add_vertex(Vector3(p.x, height.height_at(p.x, p.y) + 2.0, p.y))
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.name = "Border"
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _process(delta: float) -> void:
	_t += delta
	_sky_mat.set_shader_parameter("now", _t)  # las nubes se desplazan despacio


func _make_vignette() -> void:
	_vignette.layer = 1  # por debajo de la interfaz (capa 10)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.02, 0.015, 0.01, 0.5)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var rectn := TextureRect.new()
	rectn.texture = tex
	rectn.set_anchors_preset(Control.PRESET_FULL_RECT)
	rectn.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rectn.stretch_mode = TextureRect.STRETCH_SCALE
	rectn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.add_child(rectn)
	add_child(_vignette)


## Elige un nivel según la GPU detectada. Heurística conservadora: ante la duda, el medio.
static func auto_tier() -> int:
	return tier_for_gpu(RenderingServer.get_video_adapter_name())


static func tier_for_gpu(adapter_name: String) -> int:
	var gpu := adapter_name.to_lower()
	for weak in ["v3d", "vc4", "videocore", "llvmpipe", "softpipe", "swrast", "mali", "panfrost", "adreno", "powervr"]:
		if weak in gpu:
			return 0
	for strong in ["nvidia", "geforce", "rtx", "gtx", "radeon rx"]:
		if strong in gpu:
			return 2
	return 1


func quality() -> Dictionary:
	var q: Dictionary = (TIERS[tier] as Dictionary).duplicate()
	q.merge(overrides, true)
	return q


func set_quality(t: int) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	var q := quality()
	_fog_base = q["fog"]
	_light.shadow_enabled = q["shadows"]
	crowd.set_blob_shadows(q.get("blob", true))
	_env.adjustment_enabled = q.get("grade", false)
	if _env.adjustment_enabled:
		_env.adjustment_contrast = 1.07
		_env.adjustment_saturation = 0.84  # paleta apagada: es una guerra de barro, no un cuadro de colores
	_vignette.visible = q.get("vignette", false)
	_sky_mat.set_shader_parameter("coverage", 0.6 if q.get("clouds", true) else 0.0)
	if is_inside_tree():
		get_viewport().scaling_3d_scale = q["scale"]
	apply_budget()
	quality_changed.emit(tier)


## Aplica el presupuesto de dibujo del nivel de zoom actual combinado con el nivel de calidad.
func apply_budget() -> void:
	var q := quality()
	var lb: Dictionary = LEVEL_BUDGET[clampi(camera.level, 0, LEVEL_BUDGET.size() - 1)]
	terrain.set_lod0_range(minf(q["lod0"], lb["lod0"]))
	crowd.visible = lb["crowds"]
	terrain.set_overview(camera.level == 0)
	var l2: float = lb["lod2"] if q["lod2"] > 0.0 else 0.0
	crowd.set_lod_distances(lb["lod_switch"], l2)
	camera.base_far = q["far"] * 0.3
	camera._apply()
	_update_fog()


## La niebla da atmósfera a ras de suelo, pero con zoom estratégico taparía todo el mapa: se reduce
## con la distancia de la cámara y con el nivel de zoom.
func _update_fog() -> void:
	var lb: Dictionary = LEVEL_BUDGET[clampi(camera.level, 0, LEVEL_BUDGET.size() - 1)]
	var f := clampf(500.0 / maxf(camera.distance, 1.0), 0.04, 1.0)
	_env.fog_density = _fog_base * lb["fog"] * f * f * fog_mult


## Dibuja una vez cada nivel de detalle para compilar sus shaders ahora y no como un tirón la
## primera vez que aparecen (en la Pi se medían frames de ~120 ms al cruzar al impostor).
func warm_up() -> void:
	var form := crowd.begin_warm_up(camera.focus)
	await get_tree().process_frame
	await get_tree().process_frame
	crowd.end_warm_up(form)


func ground_y(x: float, z: float) -> float:
	return height.height_at(x, z)
