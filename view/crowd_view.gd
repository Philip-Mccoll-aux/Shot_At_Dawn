class_name CrowdView
extends Node3D
## Soldados visibles. La sim sigue batallones; aquí cada batallón es una formación: un nodo
## con dos MultiMesh (LOD cerca y lejos, una llamada de dibujo cada uno). El nodo se mueve en
## CPU y las instancias se posan en el terreno en la GPU. El número de soldados vivos es
## `visible_instance_count`.

const SHADER := preload("res://view/crowd.gdshader")
const FAR_SHADER := preload("res://view/crowd_far.gdshader")
const SHADOW := preload("res://view/crowd_shadow.gdshader")
const LOD_SWITCH := 160.0  # metros por defecto a los que se cambia al modelo simple
const SHADOW_RANGE := 200.0  # metros hasta los que se dibuja la sombra falsa

var _height_tex: Texture2D
var _rect: Rect2
## Un soldado dibujado representa `men_per_soldier` hombres de la sim.
var men_per_soldier: int = 4
## Sombras falsas bajo cada soldado (barato). Las reales no caben en la Pi.
var blob_shadows := true
## Distancia de cambio al modelo simple; se puede ajustar antes de crear formaciones.
var lod_switch: float = LOD_SWITCH
## Solo para medir: false desactiva la lectura de altura en el shader.
var use_height := true
## Distancia a partir de la cual cada soldado es un impostor de 8 triángulos. 0 = desactivado.
var lod2_switch: float = 0.0

var _forms: Array[Node3D] = []
var _shadow_mesh: ArrayMesh


func setup(height_tex: Texture2D, rect: Rect2) -> void:
	_height_tex = height_tex
	_rect = rect


func triangles_per_soldier(asset_key: String = "british_infantry") -> int:
	return AssetRegistry.triangles(AssetRegistry.get_mesh(asset_key, 0))


## Crea una formación de `count` soldados mirando hacia +X (hacia el enemigo).
## Devuelve el nodo que se mueve (posición xz).
## `facing`: hacia dónde mira la formación (por defecto -PI/2 = hacia +X, hacia el enemigo; los alemanes,
## PI/2, hacia el oeste).
## `wave_gap` > 0: en vez de un bloque, olas (cada fila es una ola larga, separada de la siguiente
## `wave_gap` metros y desplazada medio puesto), como se avanzaba en 1916.
func add_formation(count: int, spacing: float, columns: int, tint: Color, walking: bool,
		asset_key: String = "british_infantry", facing: float = -PI * 0.5, wave_gap: float = 0.0) -> Node3D:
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
		if wave_gap > 0.0:
			z += (rank % 2) * spacing * 0.5
			x = -rank * wave_gap + rng.randf_range(-1.0, 1.0) * 1.2
		var turn := facing + PI * 0.5
		var yaw := facing + rng.randf_range(-0.15, 0.15)
		transforms.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z).rotated(Vector3.UP, turn)))
	for lod in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = AssetRegistry.get_mesh(asset_key, lod)
		mm.instance_count = count
		for k in count:
			mm.set_instance_transform(k, transforms[k])
		var mat := ShaderMaterial.new()
		mat.shader = FAR_SHADER if lod == 2 else SHADER
		mat.set_shader_parameter("height_tex", _height_tex)
		mat.set_shader_parameter("terrain_origin", _rect.position)
		mat.set_shader_parameter("terrain_size", _rect.size)
		if lod < 2:
			mat.set_shader_parameter("tint", tint)
			mat.set_shader_parameter("walk", 1.0 if walking else 0.0)
			mat.set_shader_parameter("use_height", 1.0 if use_height else 0.0)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 80.0  # el shader sube las instancias sobre el suelo
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.name = "lod%d" % lod
		form.add_child(mmi)
	var slot_pos := PackedVector3Array()
	for t in transforms:
		slot_pos.append(t.origin)
	form.set_meta("slots", slot_pos)  # dónde está cada soldado respecto de la formación (para los caídos)
	form.set_meta("alive", count)
	form.add_child(_make_shadow(transforms, count))
	_apply_ranges(form)
	add_child(form)
	_forms.append(form)
	return form


func _make_shadow(transforms: Array[Transform3D], count: int) -> MultiMeshInstance3D:
	if _shadow_mesh == null:
		# Hexágono plano: centro opaco, borde transparente.
		var verts := PackedVector3Array([Vector3.ZERO])
		var cols := PackedColorArray([Color(0, 0, 0, 1)])
		var idx := PackedInt32Array()
		for k in 6:
			var a := TAU * k / 6.0
			verts.append(Vector3(cos(a), 0, sin(a)) * 0.6)
			cols.append(Color(0, 0, 0, 0))
		for k in 6:
			idx.append_array([0, 1 + (k + 1) % 6, 1 + k])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		_shadow_mesh = ArrayMesh.new()
		_shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _shadow_mesh
	mm.instance_count = count
	for k in count:
		mm.set_instance_transform(k, transforms[k])
	var mat := ShaderMaterial.new()
	mat.shader = SHADOW
	mat.set_shader_parameter("height_tex", _height_tex)
	mat.set_shader_parameter("terrain_origin", _rect.position)
	mat.set_shader_parameter("terrain_size", _rect.size)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "shadow"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.extra_cull_margin = 80.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = SHADOW_RANGE
	mmi.visible = blob_shadows
	return mmi


## Cambia a qué distancias se usa cada nivel de detalle (en todas las formaciones, existentes o nuevas).
## `l2 <= 0` desactiva el impostor.
func set_lod_distances(l1: float, l2: float) -> void:
	lod_switch = l1
	lod2_switch = l2
	for f in _forms:
		_apply_ranges(f)


func _apply_ranges(form: Node3D) -> void:
	var m0 := form.get_node_or_null("lod0") as MultiMeshInstance3D
	var m1 := form.get_node_or_null("lod1") as MultiMeshInstance3D
	var m2 := form.get_node_or_null("lod2") as MultiMeshInstance3D
	if m0 == null or m1 == null or m2 == null:
		return
	m0.visibility_range_end = lod_switch
	m1.visibility_range_begin = lod_switch
	m1.visibility_range_end = maxf(lod2_switch, 0.0)  # 0 = sin límite
	m2.visible = lod2_switch > 0.0
	m2.visibility_range_begin = lod2_switch


## Dibuja una vez cada nivel de detalle y sombra para que sus shaders se compilen ahora y no
## como un tirón la primera vez que aparecen. Hay que esperar dos frames y llamar a `end_warm_up`.
func begin_warm_up(at: Vector3) -> Node3D:
	var form := add_formation(2, 2.0, 2, Color.WHITE, true)
	for c in form.get_children():
		var mmi := c as MultiMeshInstance3D
		mmi.visibility_range_begin = 0.0
		mmi.visibility_range_end = 0.0
		mmi.visible = true
		mmi.multimesh.visible_instance_count = 2
	form.position = Vector3(at.x, 0, at.z)
	return form


func end_warm_up(form: Node3D) -> void:
	_forms.erase(form)
	form.queue_free()


func set_blob_shadows(on: bool) -> void:
	blob_shadows = on
	for f in _forms:
		var sh := f.get_node_or_null("shadow")
		if sh != null:
			(sh as Node3D).visible = on


## Posición local (respecto del nodo de la formación) del soldado `i`.
static func slot_offset(form: Node3D, i: int) -> Vector3:
	return (form.get_meta("slots") as PackedVector3Array)[i]


## Acerca `shown` a `target` a `rate` soldados por segundo. Los soldados caen de a poco, no de golpe.
static func step_alive(shown: float, target: int, rate: float, delta: float) -> float:
	var t := float(target)
	if shown > t:
		return maxf(t, shown - rate * delta)
	return minf(t, shown + rate * delta)


static func set_alive(form: Node3D, alive: int) -> void:
	form.set_meta("alive", alive)
	for c in form.get_children():
		var mmi := c as MultiMeshInstance3D
		mmi.multimesh.visible_instance_count = clampi(alive, 0, mmi.multimesh.instance_count)


## 0 = de pie, 1 = pegados al suelo (clavados en los cráteres o asomando del parapeto).
static func set_crouch(form: Node3D, amount: float) -> void:
	for c in form.get_children():
		if c.name == "lod0" or c.name == "lod1" or c.name == "lod2":
			((c as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("crouch", amount)


## Cuánto se desordena la formación al avanzar (0..1) y hacia dónde avanza (ver crowd_lag.gdshaderinc).
static func set_ragged(form: Node3D, amount: float, dir: Vector2) -> void:
	form.set_meta("ragged", amount)
	form.set_meta("move_dir", dir)
	for c in form.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null:
			var m := mmi.material_override as ShaderMaterial
			m.set_shader_parameter("ragged", amount)
			m.set_shader_parameter("move_dir", dir)


## Lo mismo que hace el shader, en CPU: dónde se ve de verdad al soldado `i` (respecto de la formación),
## para dejar su cuerpo justo ahí. `height_fn(x, z)` da la altura del suelo.
static func lag_offset(form: Node3D, i: int, height_fn: Callable) -> Vector2:
	var amount: float = form.get_meta("ragged", 0.0)
	var off := slot_offset(form, i)
	var slot := Vector2(off.x, off.z)
	if amount <= 0.001 or not height_fn.is_valid():
		return slot
	var dir: Vector2 = form.get_meta("move_dir", Vector2.RIGHT)
	var p := Vector2(form.position.x, form.position.z) + slot
	var hx: float = height_fn.call(p.x + 6.0, p.y) - height_fn.call(p.x - 6.0, p.y)
	var hz: float = height_fn.call(p.x, p.y + 6.0) - height_fn.call(p.x, p.y - 6.0)
	var slow := clampf(Vector2(hx, hz).length() / 12.0 * 5.0, 0.0, 1.0)
	var id := float(i)
	var lag := amount * (fposmod(id * 0.7548777 + 0.31, 1.0) * 3.5 + slow * 7.0)
	var sway := amount * (fposmod((id + 17.0) * 0.7548777 + 0.31, 1.0) - 0.5) * 2.0
	return slot - dir * lag + Vector2(-dir.y, dir.x) * sway


## Cómo andan: `lean` 0 = al paso, 1 = cargando (inclinados, más rápido).
static func set_gait(form: Node3D, lean: float) -> void:
	for c in form.get_children():
		if c.name == "lod0" or c.name == "lod1":
			((c as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("lean", lean)


static func set_walking(form: Node3D, walking: bool) -> void:
	for c in form.get_children():
		if c.name == "lod0" or c.name == "lod1":
			((c as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("walk", 1.0 if walking else 0.0)
