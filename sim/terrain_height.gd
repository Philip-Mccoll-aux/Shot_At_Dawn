class_name TerrainHeight
extends RefCounted
## Altura del terreno en metros. Es dato del mundo (la línea de visión lo usará más adelante),
## por eso vive en sim/ y solo depende de la semilla.
## Colinas suaves de creta, como el Somme.

var base_height: float = 60.0
var _broad := FastNoiseLite.new()
var _fine := FastNoiseLite.new()


func _init(seed_value: int = 1916) -> void:
	_broad.seed = seed_value
	_broad.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_broad.frequency = 0.0012
	_broad.fractal_octaves = 3
	_fine.seed = seed_value + 1
	_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_fine.frequency = 0.025
	_fine.fractal_octaves = 2


func height_at(x: float, z: float) -> float:
	return base_height + _broad.get_noise_2d(x, z) * 42.0 + _fine.get_noise_2d(x, z) * 2.2
