class_name WorldView
extends Node3D
## Mundo 3D: terreno, luz, niebla, multitudes y cámara. Solo lee el estado de la sim.

## Niveles de calidad (hipótesis para la Raspberry Pi 4B; se ajustan con el spike).
const TIERS := [
	# Medido en Raspberry Pi 4B (spike, calidad Baja): sombras reales -28 fps, escala 1.0 vs 0.75 -10 fps,
	# lod0 900 m vs 350 m -8 fps, 2000 vs 800 soldados -4 fps. Los soldados son lo más barato de gastar.
	{"name": "Low", "lod0": 350.0, "far": 2500.0, "fog": 0.0009, "shadows": false, "scale": 0.75, "soldier_mult": 1.0, "blob": true},
	{"name": "Medium", "lod0": 500.0, "far": 3000.0, "fog": 0.0006, "shadows": false, "scale": 0.9, "soldier_mult": 1.0, "blob": true},
	{"name": "High", "lod0": 900.0, "far": 3500.0, "fog": 0.0004, "shadows": true, "scale": 1.0, "soldier_mult": 1.0, "blob": true},
]

signal quality_changed(tier: int)

var rect := DemoScenario.WORLD_RECT
var height := TerrainHeight.new()
var terrain := TerrainView.new()
var crowd := CrowdView.new()
var camera := RtsCamera.new()
var tier: int = 1
## Ajustes sueltos que pisan el nivel de calidad (para aislar factores al medir):
## claves "lod0", "far", "fog", "shadows", "scale".
var overrides: Dictionary = {}

var _env := Environment.new()
var _fog_base: float = 0.0009
var _light := DirectionalLight3D.new()


func build(seed_value: int = 1916) -> void:
	height = TerrainHeight.new(seed_value)
	terrain.build(height, rect)
	add_child(terrain)
	crowd.setup(TerrainView.make_height_texture(height, rect), rect)
	add_child(crowd)

	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.45, 0.46, 0.46)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.55, 0.56, 0.60)
	_env.ambient_light_energy = 0.45
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.50, 0.50, 0.49)
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_light.rotation_degrees = Vector3(-38, 35, 0)
	_light.light_color = Color(1.0, 0.92, 0.80)
	_light.light_energy = 1.7
	_light.directional_shadow_max_distance = 500.0
	add_child(_light)

	camera.bounds = rect
	camera.height_fn = height.height_at
	add_child(camera)
	camera.moved.connect(_update_fog)
	camera.focus_on(Vector2(600, 0), 450.0)
	set_quality(tier)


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


func set_quality(t: int) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	var q: Dictionary = (TIERS[tier] as Dictionary).duplicate()
	q.merge(overrides, true)
	terrain.set_lod0_range(q["lod0"])
	camera.base_far = q["far"]
	camera._apply()
	_fog_base = q["fog"]
	_update_fog()
	_light.shadow_enabled = q["shadows"]
	crowd.set_blob_shadows(q.get("blob", true))
	if is_inside_tree():
		get_viewport().scaling_3d_scale = q["scale"]
	quality_changed.emit(tier)


## La niebla da atmósfera a ras de suelo, pero con zoom estratégico taparía todo el mapa: se reduce
## con la distancia de la cámara.
func _update_fog() -> void:
	var f := clampf(500.0 / maxf(camera.distance, 1.0), 0.04, 1.0)
	_env.fog_density = _fog_base * f * f


func ground_y(x: float, z: float) -> float:
	return height.height_at(x, z)
