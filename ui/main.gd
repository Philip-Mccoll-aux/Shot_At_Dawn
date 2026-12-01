extends Control
## Pantalla de arranque de la Iteración 0: confirma que el núcleo de simulación carga.

func _ready() -> void:
	var sim := Simulation.new(1916)
	sim.schedule(30, &"hello", {})
	sim.run_until(60)
	$Label.text = "Shot at Dawn — sim OK (t=%d, hash=%d)" % [sim.now, sim.log_hash]
