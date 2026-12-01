class_name CrowdView
extends Node3D
## Soldados visibles. La sim sigue batallones; aquí cada batallón es una formación: un
## MultiMesh (una llamada de dibujo) cuyo nodo se mueve en CPU y cuyas instancias se posan
## en el terreno en la GPU. El número de soldados vivos es `visible_instance_count`.

const SHADER := preload("res://view/crowd.gdshader")

var soldier_mesh: Mesh
var _height_tex: Texture2D
var _rect: Rect2
## Un soldado dibujado representa `men_per_soldier` hombres de la sim.
var men_per_soldier: int = 4


func _init() -> void:
	var cap := CapsuleMesh.new()
	cap.radius = 0.25
	cap.height = 1.7
	cap.radial_segments = 5
	cap.rings = 1
	soldier_mesh = cap


func setup(height_tex: Texture2D, rect: Rect2) -> void:
	_height_tex = height_tex
	_rect = rect


func triangles_per_soldier() -> int:
	return soldier_mesh.get_faces().size() / 3


## Crea una formación de `count` soldados. Devuelve el nodo que se mueve (posición xz).
func add_formation(count: int, spacing: float, columns: int, color: Color, walking: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = soldier_mesh
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()  # visual: no es el RNG de la sim
	rng.seed = count * 31 + columns
	# Se barajan los puestos: los últimos son los que "caen" primero al bajar visible_instance_count.
	var slots: Array[int] = []
	for k in count:
		slots.append(k)
	for k in count:
		var r := rng.randi_range(k, count - 1)
		var t := slots[k]
		slots[k] = slots[r]
		slots[r] = t
	for k in count:
		var s := slots[k]
		var col := s % columns
		var row := s / columns
		var x := (col - columns * 0.5) * spacing + rng.randf_range(-0.5, 0.5) * spacing * 0.5
		var z := row * spacing * 1.4 + rng.randf_range(-0.5, 0.5) * spacing * 0.5
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, 0, z)))
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("height_tex", _height_tex)
	mat.set_shader_parameter("terrain_origin", _rect.position)
	mat.set_shader_parameter("terrain_size", _rect.size)
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("walk", 1.0 if walking else 0.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.extra_cull_margin = 80.0  # el shader sube las instancias sobre el suelo
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


static func set_alive(mmi: MultiMeshInstance3D, alive: int) -> void:
	mmi.multimesh.visible_instance_count = clampi(alive, 0, mmi.multimesh.instance_count)


static func set_walking(mmi: MultiMeshInstance3D, walking: bool) -> void:
	(mmi.material_override as ShaderMaterial).set_shader_parameter("walk", 1.0 if walking else 0.0)
