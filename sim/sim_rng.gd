class_name SimRng
extends RefCounted
## Único origen de azar de la simulación. Nunca usar randf()/randi() globales.

var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	_rng.seed = seed_value


## Entero en [lo, hi] inclusivo.
func range_int(lo: int, hi: int) -> int:
	return _rng.randi_range(lo, hi)


## true con probabilidad p (0..1).
func chance(p: float) -> bool:
	return _rng.randf() < p


func get_state() -> int:
	return _rng.state


func set_state(s: int) -> void:
	_rng.state = s
