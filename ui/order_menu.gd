class_name OrderMenu
extends RefCounted
## Menú de órdenes por categorías (data/menu.json). Los elementos con `enabled: false` son
## marcadores de iteraciones futuras: se ven, pero no hacen nada.

const PATH := "res://data/menu.json"
const KNOWN_COMMANDS := ["order", "patrol_line", "lift_barrage", "fire_mission", "reinforce", "pigeon", "flare"]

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


## ¿Necesita este elemento un punto del mapa («avanzar aquí»)?
static func needs_point(item: Dictionary) -> bool:
	return item.has("action") and bool(item["action"].get("needs_point", false))


## Ejecuta el elemento sobre una unidad. `ctx` puede traer "point" (punto del mapa pulsado) y
## "sector" (sector al que se refiere una orden de artillería). Devuelve false si no es ejecutable.
static func perform(item: Dictionary, unit: StringName, channel: StringName, comms: Comms, ctx: Dictionary = {}) -> bool:
	if not item.get("enabled", false) or not item.has("action"):
		return false
	var action: Dictionary = item["action"]
	match action["command"]:
		"order":
			var args := {"unit": unit, "kind": StringName(action["kind"]), "channel": channel}
			if needs_point(item):
				if ctx.get("point") == null:
					return false
				args["target"] = ctx["point"]
			comms.command(&"order", args)
		"patrol_line":
			comms.command(&"patrol_line", {"unit": unit})
		"lift_barrage", "fire_mission":
			var sector: StringName = ctx.get("sector", comms.units[unit].get("sector", &"")) if comms.units.has(unit) else ctx.get("sector", &"")
			if sector == &"" or not comms.command_handlers.has(StringName(action["command"])):
				return false
			comms.command(StringName(action["command"]), {"sector": sector})
		"reinforce", "pigeon", "flare":
			if not comms.command_handlers.has(StringName(action["command"])):
				return false
			comms.command(StringName(action["command"]), {"unit": unit})
		_:
			return false
	return true
