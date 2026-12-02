class_name MusicPlayer
extends Node
## Música de fondo desde la carpeta `music/` del proyecto. La carpeta NO se sube a GitHub (ver
## music/LEEME.md): cada uno pone ahí su música. Si está vacía o no existe, no suena nada.
##
## El nombre del archivo dice cuándo suena (.mp3 u .ogg):
##   plan*     antes de la hora cero (orden de operaciones y plan)
##   batalla*  desde la hora cero hasta el final del ataque
##   final*    en la pantalla final y los consejos de guerra
## Puede haber varias por momento (batalla1.mp3, batalla2.mp3...): se tocan una tras otra, en bucle.
## Al cambiar de momento, la anterior se desvanece y entra la nueva.

const DIR := "res://music"
const MOMENTS := ["plan", "batalla", "final"]
const EXTENSIONS := ["mp3", "ogg"]
const FADE := 2.5  # segundos

var enabled := true
var volume_db: float = -8.0  # por debajo de los efectos: la música acompaña
var moment: String = ""
var tracks: Dictionary = {}  # momento -> [rutas]

var _players: Array[AudioStreamPlayer] = []
var _active: int = 0
var _index: Dictionary = {}  # momento -> pista que toca ahora
var _fading: float = 0.0


func _init() -> void:
	for k in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		p.finished.connect(_on_finished.bind(k))
		add_child(p)
		_players.append(p)


func _ready() -> void:
	scan(DIR)


## Clasifica los archivos de música de una carpeta por momento (también lo usan las pruebas).
static func classify(files: PackedStringArray) -> Dictionary:
	var out := {}
	for m in MOMENTS:
		out[m] = []
	var sorted := Array(files)
	sorted.sort()
	for f: String in sorted:
		var low := f.to_lower()
		if not low.get_extension() in EXTENSIONS:
			continue
		for m: String in MOMENTS:
			if low.begins_with(m):
				out[m].append(f)
				break
	return out


func scan(dir_path: String) -> void:
	tracks = {}
	for m in MOMENTS:
		tracks[m] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	var found := classify(d.get_files())
	for m: String in found:
		for f: String in found[m]:
			tracks[m].append(dir_path.path_join(f))


func track_count() -> int:
	var n := 0
	for m in tracks:
		n += tracks[m].size()
	return n


## Carga un archivo de música en tiempo de ejecución (sin importarlo en Godot).
static func load_track(path: String) -> AudioStream:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	match path.get_extension().to_lower():
		"mp3":
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			return mp3 if mp3.get_length() > 0.0 else null
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(bytes)
	return null


## Cambia al momento indicado ("plan", "batalla", "final"). Si no hay música para él, se apaga la que suene.
func set_moment(m: String) -> void:
	if m == moment:
		return
	moment = m
	_start_current()


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		for p in _players:
			p.stop()
	else:
		_start_current(true)


func _start_current(restart: bool = false) -> void:
	if not enabled or not is_inside_tree():
		return
	var list: Array = tracks.get(moment, [])
	if list.is_empty():
		_fading = FADE  # se desvanece lo que hubiera
		_active = 1 - _active
		return
	var i: int = _index.get(moment, 0) % list.size()
	var stream := load_track(list[i])
	if stream == null:
		push_warning("No se pudo leer la música: %s" % list[i])
		return
	_active = 1 - _active if not restart else _active
	var p := _players[_active]
	p.stream = stream
	p.volume_db = -40.0
	p.play()
	_fading = FADE


func _on_finished(k: int) -> void:
	if k != _active or not enabled:
		return
	var list: Array = tracks.get(moment, [])
	if list.is_empty():
		return
	_index[moment] = (int(_index.get(moment, 0)) + 1) % list.size()
	var stream := load_track(list[_index[moment]])
	if stream != null:
		_players[k].stream = stream
		_players[k].play()


func _process(delta: float) -> void:
	if _fading <= 0.0:
		return
	_fading = maxf(0.0, _fading - delta)
	var w := 1.0 - _fading / FADE
	for k in _players.size():
		var p := _players[k]
		if k == _active and p.playing:
			p.volume_db = lerpf(-40.0, volume_db, w)
		elif p.playing:
			p.volume_db = lerpf(volume_db, -60.0, w)
			if _fading <= 0.0:
				p.stop()
