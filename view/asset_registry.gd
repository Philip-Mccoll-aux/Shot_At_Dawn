class_name AssetRegistry
extends RefCounted
## Registro de modelos por datos (`data/assets.json`). Cada entrada tiene un origen por LOD:
##   "procedural:british"   -> se construye por código (SoldierModels)
##   "res://ruta/modelo.glb" -> se carga el primer MeshInstance3D del archivo
## Si un GLB falta o no tiene malla, se usa el procedural de respaldo: el juego nunca se queda
## sin modelo, y cambiar un modelo es cambiar una línea del JSON.

const PATH := "res://data/assets.json"

static var _data: Dictionary = {}
static var _loaded := false
static var _cache: Dictionary = {}


static func get_mesh(key: String, lod: int) -> Mesh:
	var ck := "%s/%d" % [key, lod]
	if _cache.has(ck):
		return _cache[ck]
	_load()
	var entry: Dictionary = _data.get(key, {})
	var sources: Array = entry.get("lods", [])
	var src: String = sources[mini(lod, sources.size() - 1)] if not sources.is_empty() else ""
	var mesh: Mesh = null
	if lod >= 2 and sources.size() < 3:
		src = "procedural:" + String(entry.get("fallback", key))  # sin impostor propio: se genera
	if src.begins_with("res://"):
		mesh = _mesh_from_glb(src)
	elif src.begins_with("procedural:"):
		mesh = _procedural(src.substr(len("procedural:")), lod)
	if mesh == null:
		mesh = _procedural(String(entry.get("fallback", "british")), lod)  # respaldo si falta el GLB
	_cache[ck] = mesh
	return mesh


static func triangles(mesh: Mesh) -> int:
	return mesh.get_faces().size() / 3


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed


static func _procedural(name: String, lod: int) -> Mesh:
	if name == "british_fallen" or name == "german_fallen":
		return SoldierModels.fallen(name.replace("_fallen", ""), mini(lod, 1))
	var is_soldier := name == "british" or name == "german"
	if lod >= 2:
		if is_soldier:
			return SoldierModels.far("german" if name == "german" else "british")
		return PropModels.build(name, 1)
	if is_soldier:
		return SoldierModels.german(lod) if name == "german" else SoldierModels.british(lod)
	var prop := PropModels.build(name, lod)
	return prop if prop != null else SoldierModels.british(lod)


static func _mesh_from_glb(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found == null:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found = (n as MeshInstance3D).mesh
		stack.append_array(n.get_children())
	root.free()
	return found
