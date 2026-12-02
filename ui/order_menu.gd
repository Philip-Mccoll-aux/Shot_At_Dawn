class_name OrderMenu
extends RefCounted
## Menú de órdenes por categorías (data/menu.json). Los elementos con `enabled: false` son
## marcadores de iteraciones futuras: se ven, pero no hacen nada.

const PATH := "res://data/menu.json"
const KNOWN_COMMANDS := ["order", "patrol_line"]

static var _data: Dictionary = {}


static func _load() -> void:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed


static func categories() -> Array:
	_load()
	return _data.get("categories", [])


static func label(entry: Dictionary) -> String:
	return entry["label"].get(Strings.lang, entry["label"]["es"])


static func soon_text(item: Dictionary) -> String:
	if not item.has("soon"):
		return ""
	return item["soon"].get(Strings.lang, item["soon"]["es"])


## Ejecuta el elemento sobre una unidad. Devuelve false si no es ejecutable.
static func perform(item: Dictionary, unit: StringName, channel: StringName, comms: Comms) -> bool:
	if not item.get("enabled", false) or not item.has("action"):
		return false
	var action: Dictionary = item["action"]
	match action["command"]:
		"order":
			comms.command(&"order", {"unit": unit, "kind": StringName(action["kind"]), "channel": channel})
		"patrol_line":
			comms.command(&"patrol_line", {"unit": unit})
		_:
			return false
	return true
