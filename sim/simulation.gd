class_name Simulation
extends RefCounted
## Núcleo determinista. Tiempo entero en segundos de juego. Sin Nodes ni reloj real.
## La UI avanza la sim con run_until() y solo lee estado; el estado solo cambia
## dentro de manejadores de eventos.

var now: int = 0
var rng: SimRng
var queue := EventQueue.new()
## Hash encadenado de todos los eventos procesados; sirve para detectar divergencias.
var log_hash: int = 0
var events_processed: int = 0

var _handlers: Dictionary = {}  # StringName -> Array[Callable]


func _init(seed_value: int = 0) -> void:
	rng = SimRng.new(seed_value)


## Registra un manejador. Firma: func(sim: Simulation, data: Dictionary) -> void
func on(type: StringName, handler: Callable) -> void:
	if not _handlers.has(type):
		_handlers[type] = []
	_handlers[type].append(handler)


## Programa un evento dentro de `delay` segundos (>= 0).
func schedule(delay: int, type: StringName, data: Dictionary = {}) -> int:
	assert(delay >= 0, "delay negativo")
	return queue.push(now + delay, type, data)


## Procesa todos los eventos con tiempo <= t y deja now = t.
func run_until(t: int) -> void:
	assert(t >= now, "no se puede retroceder el tiempo")
	while not queue.is_empty() and queue.peek_time() <= t:
		var ev: Array = queue.pop()
		now = ev[0]
		_record(ev)
		for h: Callable in _handlers.get(ev[2], []):
			h.call(self, ev[3])
	now = t


func _record(ev: Array) -> void:
	events_processed += 1
	log_hash = hash([log_hash, ev[0], ev[1], String(ev[2]), var_to_str(ev[3])])
