class_name Fronts
extends RefCounted
## Frentes del mapa (data/fronts.json). Cada uno tiene un centro, una distancia y una inclinación
## de cámara para saltar a él con el mismo zoom continuo. Los nombres históricos reales llegarán
## con el mapa de la campaña (Iteración 7); aquí son sectores genéricos.

const PATH := "res://data/fronts.json"

static var _data: Dictionary = {}


static func _load() -> void:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed


static func all() -> Array:
	_load()
	return _data.get("fronts", [])


static func overview() -> Dictionary:
	_load()
	return _data.get("overview", {})


static func get_front(id: String) -> Dictionary:
	for f: Dictionary in all():
		if f["id"] == id:
			return f
	return {}


static func center_of(front: Dictionary) -> Vector2:
	var c: Array = front["center"]
	return Vector2(c[0], c[1])


static func front_name(front: Dictionary) -> String:
	return front["name"].get(Strings.lang, front["name"]["es"])


## Frente cuyo centro está más cerca de `p` (en metros).
static func nearest(p: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for f: Dictionary in all():
		var d := center_of(f).distance_to(p)
		if d < best_d:
			best_d = d
			best = f
	return best
