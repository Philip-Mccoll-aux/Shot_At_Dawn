class_name BattleFire
extends Node
## Lo que se ve de la artillería y las ametralladoras, guiado por el estado de la batalla:
##  - mientras cae la barrera (o una misión de fuego) sobre un sector, impactos en la trinchera alemana y
##    disparos de las baterías de detrás del puesto de mando;
##  - con la contrabatería alemana activa, impactos en tierra de nadie y en la trinchera británica
##    (intensos la primera media hora, luego espaciados);
##  - cuando las ametralladoras alemanas disparan, fogonazos diminutos a lo largo de su trinchera.
## Las posiciones exactas son cosméticas (azar propio); qué ocurre y cuándo lo decide la simulación.
## No se generan efectos en pausa, en el nivel de mapa ni lejos de la cámara.

const GATE := 1800.0

var battle: Battle
var fx: FxView
var height: TerrainHeight
var camera: RtsCamera
var guns: Array[Dictionary] = []  # {pos, yaw, heavy}
var active := true
var rate: float = 1.0
var fired: int = 0
var scorch: ScorchView
var impacts: int = 0
var counter_impacts: int = 0
var mg_flashes: int = 0
## Opcional: lo que se ve también suena (azar aparte: con o sin sonido, lo que se ve es lo mismo).
var audio: BattleAudio

var _rng := RandomNumberGenerator.new()
var _timers: Dictionary = {}
var _counter_timer: float = 0.5
var _mg_timer: float = 0.2
var _mg_sound: Dictionary = {}  # sector -> segundos hasta la próxima ráfaga audible
var _snd_rng := RandomNumberGenerator.new()
var _rifle_timer: float = 0.3
var rifles: int = 0
var _smoke_timers: Dictionary = {}
var smoke_puffs: int = 0


func _init() -> void:
	_rng.seed = 1916


func _process(delta: float) -> void:
	step(delta)


func _near_camera(p: Vector2) -> bool:
	return camera == null or p.distance_to(Vector2(camera.focus.x, camera.focus.z)) <= GATE


func _ground(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, (height.height_at(p.x, p.y) if height != null else 0.0) + lift, p.y)


func step(delta: float) -> void:
	if not active or fx == null or battle == null or battle.ended:
		return
	for sid in battle.sectors:
		var s: Dictionary = battle.sectors[sid]
		if battle.barrage_active(sid):
			_timers[sid] = float(_timers.get(sid, 0.0)) - delta
			if _timers[sid] <= 0.0:
				_timers[sid] = _rng.randf_range(0.5, 1.3) / maxf(rate, 0.05)
				var p := Vector2(float(s["german_x"]) + _rng.randf_range(-35.0, 15.0), _rng.randf_range(float(s["z0"]), float(s["z1"])))
				if _near_camera(p):
					fx.shell_burst(_ground(p))
					if scorch != null:
						scorch.add_mark(p, 5.0)
					impacts += 1
					if audio != null:
						audio.impact(_ground(p))
				if not guns.is_empty() and _rng.randf() < 0.6:
					var g: Dictionary = guns[_rng.randi_range(0, guns.size() - 1)]
					if _near_camera(g["pos"]):
						var fwd := Basis(Vector3.UP, g["yaw"]) * Vector3(0, 0, -1)
						var heavy: bool = g.get("heavy", false)
						fx.muzzle_blast(_ground(g["pos"]) + fwd * (1.8 if heavy else 2.3) + Vector3(0, 1.7 if heavy else 1.4, 0), fwd, heavy)
						fired += 1
						if audio != null:
							audio.gun(_ground(g["pos"]), heavy)
	# Cortina de humo: nubes blancas que cruzan tierra de nadie con el viento
	for sid in battle.sectors:
		if not battle.smoke_active(sid):
			continue
		_smoke_timers[sid] = float(_smoke_timers.get(sid, 0.0)) - delta
		if _smoke_timers[sid] > 0.0:
			continue
		_smoke_timers[sid] = _rng.randf_range(0.3, 0.6) / maxf(rate, 0.05)
		var sc: Dictionary = battle.sectors[sid]
		var sp := Vector2(_rng.randf_range(float(sc["brit_x"]) + 20.0, float(sc["german_x"]) - 30.0), _rng.randf_range(float(sc["z0"]), float(sc["z1"])))
		if _near_camera(sp):
			fx.smoke_screen(_ground(sp, 2.0), _rng.randf_range(80.0, 120.0))
			smoke_puffs += 1
	if battle.counter_barrage_active():
		_counter_timer -= delta
		if _counter_timer <= 0.0:
			var strong := battle.sim.now < Battle.ZERO_HOUR + Battle.COUNTER_STRONG
			_counter_timer = _rng.randf_range(0.8, 2.0) * (1.0 if strong else 4.0) / maxf(rate, 0.05)
			var keys := battle.sectors.keys()
			var s: Dictionary = battle.sectors[keys[_rng.randi_range(0, keys.size() - 1)]]
			var p := Vector2(_rng.randf_range(float(s["brit_x"]) - 30.0, float(s["german_x"]) - 110.0), _rng.randf_range(float(s["z0"]), float(s["z1"])))
			if _near_camera(p):
				fx.shell_burst(_ground(p))
				if scorch != null:
					scorch.add_mark(p, 5.0)
				counter_impacts += 1
				if audio != null:
					audio.impact(_ground(p))
	if audio != null and battle.started:
		for sid in battle.sectors:
			_mg_sound[sid] = float(_mg_sound.get(sid, 0.0)) - delta
			if _mg_sound[sid] <= 0.0 and battle.german_firing(sid):
				_mg_sound[sid] = _snd_rng.randf_range(0.9, 1.8)
				var gp: Vector2 = battle.comms.position_of(battle.sectors[sid]["german"], battle.sim.now)
				var sp := gp + Vector2(0.0, _snd_rng.randf_range(-80.0, 80.0))
				if _near_camera(sp):
					audio.mg(_ground(sp, 1.3))
	# Fusilería: mientras se combate en un sector, disparos sueltos de los dos lados.
	if audio != null and battle.started:
		_rifle_timer -= delta
		if _rifle_timer <= 0.0:
			_rifle_timer = _snd_rng.randf_range(0.08, 0.35)
			var spots: Array[Vector2] = []
			for sid in battle.sectors:
				var sc: Dictionary = battle.sectors[sid]
				if battle.german_firing(sid):
					spots.append(Vector2(float(sc["german_x"]), _snd_rng.randf_range(float(sc["z0"]), float(sc["z1"]))))
				for id in battle.comms.units:
					var u: Dictionary = battle.comms.units[id]
					if battle.comms.is_friendly(id) and int(u["strength"]) > 0 and u.get("sector", &"") == sid \
							and (u["status"] == &"advancing" or u["status"] == &"pinned" or sc["captured"]):
						spots.append(battle.comms.position_of(id, battle.sim.now) + Vector2(_snd_rng.randf_range(-20, 20), _snd_rng.randf_range(-60, 60)))
			if not spots.is_empty():
				var sp: Vector2 = spots[_snd_rng.randi_range(0, spots.size() - 1)]
				if _near_camera(sp):
					audio.rifle(_ground(sp, 1.5))
					rifles += 1
	_mg_timer -= delta
	if _mg_timer <= 0.0:
		_mg_timer = _rng.randf_range(0.08, 0.2)
		for sid in battle.sectors:
			if battle.started and battle.german_firing(sid):
				var gp: Vector2 = battle.comms.position_of(battle.sectors[sid]["german"], battle.sim.now)
				var p := gp + Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-90.0, 90.0))
				if _near_camera(p):
					fx.mg_flash(_ground(p, 1.3))
					mg_flashes += 1
					# Trazadora: un punto de luz que cruza tierra de nadie hacia los que avanzan
					if _rng.randf() < 0.4:
						for id in battle.comms.units:
							var bu: Dictionary = battle.comms.units[id]
							if battle.comms.is_friendly(id) and bu["status"] == &"advancing" and bu.get("sector", &"") == sid:
								var tp: Vector2 = battle.comms.position_of(id, battle.sim.now) + Vector2(_rng.randf_range(-15.0, 15.0), _rng.randf_range(-50.0, 50.0))
								var dv := tp - p
								if dv.length() < 700.0:
									var dd := dv.normalized() * minf(dv.length(), 180.0)
									fx.puff(FxView.Kind.FLASH, _ground(p, 1.3), 1.4, 0.35, 0.0, 0.0, dd)
								break
