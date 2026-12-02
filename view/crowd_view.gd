class_name CrowdView
extends Node3D
## Soldados visibles. La sim sigue batallones; aquí cada batallón es una formación: un nodo
## con dos MultiMesh (LOD cerca y lejos, una llamada de dibujo cada uno). El nodo se mueve en
## CPU y las instancias se posan en el terreno en la GPU. El número de soldados vivos es
## `visible_instance_count`.

const SHADER := preload("res://view/crowd.gdshader")
const LOD_SWITCH := 160.0  # metros a los que se cambia al modelo simple

var _height_tex: Texture2D
var _rect: Rect2
## Un soldado dibujado representa `men_per_soldier` hombres de la sim.
var men_per_soldier: int = 4


func setup(height_tex: Texture2D, rect: Rect2) -> void:
	_height_tex = height_tex
	_rect = rect


func triangles_per_soldier(asset_key: String = "british_infantry") -> int:
	return AssetRegistry.triangles(AssetRegistry.get_mesh(asset_key, 0))


## Crea una formación de `count` soldados mirando hacia +X (hacia el enemigo).
## Devuelve el nodo que se mueve (posición xz).
func add_formation(count: int, spacing: float, columns: int, tint: Color, walking: bool,
		asset_key: String = "british_infantry") -> Node3D:
	var form := Node3D.new()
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
	var transforms: Array[Transform3D] = []
	for k in count:
		var s := slots[k]
		var file := s % columns  # a lo ancho (eje Z)
		var rank := s / columns  # en profundidad, hacia atrás (-X)
		var z := (file - columns * 0.5) * spacing + rng.randf_range(-0.5, 0.5) * spacing * 0.4
		var x := -rank * spacing * 1.4 + rng.randf_range(-0.5, 0.5) * spacing * 0.4
		var yaw := -PI * 0.5 + rng.randf_range(-0.15, 0.15)
		transforms.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z)))
	for lod in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = AssetRegistry.get_mesh(asset_key, lod)
		mm.instance_count = count
		for k in count:
			mm.set_instance_transform(k, transforms[k])
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("height_tex", _height_tex)
		mat.set_shader_parameter("terrain_origin", _rect.position)
		mat.set_shader_parameter("terrain_size", _rect.size)
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("walk", 1.0 if walking else 0.0)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 80.0  # el shader sube las instancias sobre el suelo
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if lod == 0:
			mmi.visibility_range_end = LOD_SWITCH
		else:
			mmi.visibility_range_begin = LOD_SWITCH
		form.add_child(mmi)
	add_child(form)
	return form


static func set_alive(form: Node3D, alive: int) -> void:
	for c in form.get_children():
		var mmi := c as MultiMeshInstance3D
		mmi.multimesh.visible_instance_count = clampi(alive, 0, mmi.multimesh.instance_count)


static func set_walking(form: Node3D, walking: bool) -> void:
	for c in form.get_children():
		((c as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("walk", 1.0 if walking else 0.0)
