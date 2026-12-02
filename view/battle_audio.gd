class_name BattleAudio
extends Node3D
## Sonido de la batalla, sintetizado al arrancar (no hay archivos de audio): impactos, disparos de las
## baterías, ráfagas de ametralladora, silbatos, el retumbar lejano del bombardeo y el viento.
## Los sonidos con lugar suenan en 3D (se oyen desde la cámara: atenuados y apagados con la distancia,
## y a izquierda o derecha); el retumbar y el viento son de fondo.

const POOL := 22
const RATE_LOW := 11025  # para lo grave (impactos, retumbar, viento)
const RATE_HIGH := 22050  # para lo agudo (silbato, ametralladora)

var enabled := true
## 0..1: cuánto bombardeo se oye de fondo (lo fija la demo según el estado de la batalla).
var drumfire: float = 0.0
var played: int = 0  # cuántos sonidos se lanzaron (para pruebas)

var streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next: int = 0
var _bg: Array[AudioStreamPlayer] = []
var _bg_next: int = 0
var _wind := AudioStreamPlayer.new()
var _drum_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 1916
	streams["impact"] = _make_impact()
	streams["gun"] = _make_gun()
	streams["far"] = _make_far()
	streams["mg"] = _make_mg()
	streams["whistle"] = _make_whistle()
	streams["wind"] = _make_wind()
	streams["rifle"] = _make_rifle()
	streams["cry"] = _make_cry()
	for k in POOL:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 120.0
		p.max_db = 3.0
		p.max_distance = 6000.0
		p.attenuation_filter_cutoff_hz = 5000.0  # a lo lejos solo llega lo grave
		p.attenuation_filter_db = -30.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_pool.append(p)
	for k in 3:
		var b := AudioStreamPlayer.new()
		b.stream = streams["far"]
		add_child(b)
		_bg.append(b)
	_wind.stream = streams["wind"]
	_wind.volume_db = -20.0
	add_child(_wind)


func _ready() -> void:
	set_enabled(enabled)


func set_enabled(on: bool) -> void:
	enabled = on
	if not is_inside_tree():
		return
	if on and not _wind.playing:
		_wind.play()
	elif not on:
		_wind.stop()
		for p in _pool:
			p.stop()
		for b in _bg:
			b.stop()


## Lanza un sonido en un punto del mundo.
func play_at(key: String, pos: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.12) -> void:
	if not enabled or not streams.has(key):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = streams[key]
	p.position = pos  # este nodo está en el origen: local = mundo
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	if p.is_inside_tree():
		p.play()
	played += 1


func impact(pos: Vector3) -> void:
	play_at("impact", pos, 6.0, 0.18)


func gun(pos: Vector3, heavy: bool) -> void:
	play_at("gun", pos, 5.0 if heavy else 2.0, 0.1)
	if heavy:
		_pool[(_next + _pool.size() - 1) % _pool.size()].pitch_scale *= 0.75


## Un herido que grita (agudo, quebrado y con aire).
func cry(pos: Vector3) -> void:
	play_at("cry", pos, -3.0, 0.25)


func rifle(pos: Vector3) -> void:
	play_at("rifle", pos, -4.0, 0.2)


## La mina: varios estampidos graves superpuestos, muy fuertes.
func mine(pos: Vector3) -> void:
	for k in 4:
		play_at("impact", pos + Vector3(k * 6.0, 0, -k * 4.0), 16.0, 0.0)
		_pool[(_next + _pool.size() - 1) % _pool.size()].pitch_scale = 0.38 + 0.07 * k


func mg(pos: Vector3) -> void:
	play_at("mg", pos, 0.0, 0.08)


## Los silbatos de la hora cero, a lo largo de la línea (varios, desfasados).
func whistles(points: Array) -> void:
	for p: Vector3 in points:
		play_at("whistle", p, 0.0, 0.06)


## El bombardeo de fondo: retumbos sin lugar, más seguidos cuanto mayor es `drumfire`.
func step(delta: float) -> void:
	if not enabled or drumfire <= 0.01:
		return
	_drum_timer -= delta
	if _drum_timer > 0.0:
		return
	_drum_timer = _rng.randf_range(0.15, 0.6) / drumfire
	var b := _bg[_bg_next]
	_bg_next = (_bg_next + 1) % _bg.size()
	b.volume_db = lerpf(-22.0, -9.0, drumfire) + _rng.randf_range(-4.0, 2.0)
	b.pitch_scale = _rng.randf_range(0.7, 1.15)
	if b.is_inside_tree():
		b.play()
	played += 1


func _process(delta: float) -> void:
	step(delta)


# ------------------------------------------------------------------ síntesis

static func _to_wav(samples: PackedFloat32Array, rate: int, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


static func _normalize(s: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for x in s:
		m = maxf(m, absf(x))
	for i in s.size():
		s[i] = s[i] / m * peak
	return s


func _make_impact() -> AudioStreamWAV:
	var n := int(RATE_LOW * 1.8)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE_LOW
		var noise := _rng.randf_range(-1.0, 1.0)
		var a := lerpf(0.55, 0.04, minf(t / 0.6, 1.0))  # se va apagando hacia lo grave
		lp += a * (noise - lp)
		lp2 += 0.05 * (lp - lp2)
		var crack := noise * exp(-t * 55.0) * 0.8
		# Golpe grave que baja de 60 a ~30 Hz, con su armónico (los altavoces pequeños no dan 30 Hz;
		# el armónico hace que el oído «oiga» el grave igual).
		var ph := TAU * (60.0 - 28.0 * minf(t, 1.0)) * t
		var thump := (sin(ph) + 0.45 * sin(ph * 2.0)) * exp(-t * 3.0)
		var x := (lp * 1.4 + lp2 * 3.0) * exp(-t * 2.4) + crack * 0.7 + thump * 2.2
		s[i] = tanh(x * 0.9)  # saturación suave: suena más fuerte sin cortar
	return _to_wav(_normalize(s, 0.97), RATE_LOW)


func _make_gun() -> AudioStreamWAV:
	var n := int(RATE_LOW * 1.1)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE_LOW
		var noise := _rng.randf_range(-1.0, 1.0)
		lp += lerpf(0.4, 0.06, minf(t / 0.3, 1.0)) * (noise - lp)
		var ph := TAU * (75.0 - 35.0 * t) * t
		var thump := (sin(ph) + 0.4 * sin(ph * 2.0)) * exp(-t * 7.0)
		s[i] = tanh(lp * 1.8 * exp(-t * 5.5) + thump * 1.8 + noise * exp(-t * 90.0) * 0.6)
	return _to_wav(_normalize(s, 0.9), RATE_LOW)


func _make_far() -> AudioStreamWAV:
	var n := int(RATE_LOW * 2.6)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE_LOW
		lp += 0.06 * (_rng.randf_range(-1.0, 1.0) - lp)
		lp2 += 0.03 * (lp - lp2)
		var env := minf(t / 0.06, 1.0) * exp(-t * 1.6)
		s[i] = (lp2 * 3.0 + sin(TAU * 34.0 * t) * 0.9 + sin(TAU * 68.0 * t) * 0.35) * env
	return _to_wav(_normalize(s, 0.9), RATE_LOW)


## Un disparo de fusil lejano: chasquido seco y una cola corta.
func _make_rifle() -> AudioStreamWAV:
	var n := int(RATE_HIGH * 0.6)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE_HIGH
		var noise := _rng.randf_range(-1.0, 1.0)
		lp += 0.08 * (noise - lp)
		s[i] = noise * exp(-t * 260.0) + lp * 2.5 * exp(-t * 9.0) * minf(t / 0.004, 1.0)
	return _to_wav(_normalize(s, 0.8), RATE_HIGH)


func _make_mg() -> AudioStreamWAV:
	var n := int(RATE_HIGH * 1.05)
	var s := PackedFloat32Array()
	s.resize(n)
	var period := 1.0 / 9.5  # unos 570 disparos por minuto
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE_HIGH
		var k := int(t / period)
		var dt := t - k * period
		var amp := 0.75 + 0.25 * sin(k * 2.3)
		var noise := _rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (noise - lp)
		s[i] = (lp * exp(-dt * 45.0) + noise * exp(-dt * 400.0) * 0.5) * amp * (1.0 if k < 9 else 0.0)
	return _to_wav(_normalize(s, 0.85), RATE_HIGH)


func _make_cry() -> AudioStreamWAV:
	var n := int(RATE_HIGH * 1.6)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE_HIGH
		var f := (230.0 - 70.0 * t / 1.6 + 9.0 * sin(TAU * 5.5 * t)) * (1.0 + 0.04 * sin(TAU * 13.0 * t))
		phase += TAU * f / RATE_HIGH
		var env := minf(t / 0.08, 1.0) * clampf((1.6 - t) / 0.5, 0.0, 1.0)
		# voz: armónicos con la energía en las vocales abiertas (800 y 1200 Hz), más aire
		var v := 0.0
		for h in range(1, 12):
			var fh := f * h
			var formant := exp(-pow((fh - 800.0) / 350.0, 2.0)) + 0.6 * exp(-pow((fh - 1250.0) / 400.0, 2.0))
			v += sin(phase * h) * formant / h
		s[i] = (v * 0.9 + _rng.randf_range(-1.0, 1.0) * 0.12) * env
	return _to_wav(_normalize(s, 0.5), RATE_HIGH)


func _make_whistle() -> AudioStreamWAV:
	var n := int(RATE_HIGH * 1.3)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE_HIGH
		var f := 2750.0 + 70.0 * sin(TAU * 27.0 * t)  # la bolita del silbato hace el trino
		phase += TAU * f / RATE_HIGH
		var env := minf(t / 0.03, 1.0) * clampf((1.3 - t) / 0.15, 0.0, 1.0)
		var trill := 0.65 + 0.35 * sin(TAU * 27.0 * t)
		s[i] = (sin(phase) + 0.25 * sin(phase * 2.0)) * env * trill + _rng.randf_range(-1.0, 1.0) * 0.04 * env
	return _to_wav(_normalize(s, 0.6), RATE_HIGH)


func _make_wind() -> AudioStreamWAV:
	var n := int(RATE_LOW * 4.0)
	var fade := int(RATE_LOW * 0.3)
	var s := PackedFloat32Array()
	s.resize(n + fade)
	var lp := 0.0
	for i in n + fade:
		var t := float(i) / RATE_LOW
		lp += 0.02 * (_rng.randf_range(-1.0, 1.0) - lp)
		s[i] = lp * (0.7 + 0.3 * sin(TAU * t / 4.0))  # una racha por vuelta: el bucle no salta
	# El trozo que sigue al final se funde con el principio: al volver al inicio la onda continúa sin clic.
	for i in fade:
		var w := float(i) / fade
		s[i] = s[i] * w + s[n + i] * (1.0 - w)
	s.resize(n)
	return _to_wav(_normalize(s, 0.5), RATE_LOW, true)
