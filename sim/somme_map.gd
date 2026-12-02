class_name SommeMap
extends RefCounted
## El frente del VIII Cuerpo el 1 de julio de 1916, de Serre a Beaumont-Hamel (unos 3,3 km), de norte
## (z negativa) a sur. Las trincheras de cada sector son rectas y el frente baja escalonado hacia el
## suroeste, como el real. Nombres y orden de batalla simplificados: las divisiones y brigadas son las
## reales; qué batallón cae en qué sector se ajustó para jugar.
##
## Es dato: lo leen `DemoScenario` (unidades), `MapLayout` (props) y `TerrainView` (campos de la retaguardia).

const HQ := Vector2(640.0, -900.0)  # puesto de mando del cuerpo, detrás de la línea de Auchonvillers a Colincamps

## `brit_x`/`german_x`: líneas de fuego (m); `z0`..`z1`: extensión; `wire`: parte de la alambrada intacta
## (0..1); `mgs`: ametralladoras alemanas; `mine`: hay una mina bajo la trinchera alemana.
const SECTORS := [
	{"id": "s1", "brit_x": 1700.0, "german_x": 2190.0, "z0": -2650.0, "z1": -1950.0, "wire": 0.80, "mgs": 4, "mine": false,
		"name": "Serre", "div": "31st Div"},
	{"id": "s2", "brit_x": 1590.0, "german_x": 2020.0, "z0": -1950.0, "z1": -1300.0, "wire": 0.70, "mgs": 4, "mine": false,
		"name": "Pendant Copse", "div": "31st Div"},
	{"id": "s3", "brit_x": 1450.0, "german_x": 1840.0, "z0": -1300.0, "z1": -650.0, "wire": 0.65, "mgs": 5, "mine": false,
		"name": "Redan Ridge", "div": "4th Div"},
	{"id": "s4", "brit_x": 1290.0, "german_x": 1540.0, "z0": -650.0, "z1": 0.0, "wire": 0.60, "mgs": 4, "mine": false,
		"name": "Y Ravine", "div": "29th Div"},
	{"id": "s5", "brit_x": 1130.0, "german_x": 1300.0, "z0": 0.0, "z1": 650.0, "wire": 0.50, "mgs": 5, "mine": true,
		"name": "Hawthorn Ridge", "div": "29th Div"},
]

## Batallones británicos: id, nombre, sector, ataca (true) o apoya, y dónde empiezan respecto del sector.
## `kind`: "assault" (en la trinchera), "support" (a 380 m atrás) o "reserve" (junto al puesto de mando).
const BRITISH := [
	{"id": "bn1", "name": "11th E.Lancs", "sector": "s1", "kind": "assault"},
	{"id": "bn2", "name": "12th E.Yorks", "sector": "s2", "kind": "assault"},
	{"id": "bn3", "name": "1st Somerset", "sector": "s3", "kind": "assault"},
	{"id": "bn4", "name": "1st KOSB", "sector": "s4", "kind": "assault"},
	{"id": "bn5", "name": "2nd R.Fusiliers", "sector": "s5", "kind": "assault"},
	{"id": "bn6", "name": "12th York&Lanc", "sector": "s1", "kind": "support"},
	{"id": "bn7", "name": "10th E.Yorks", "sector": "s2", "kind": "support"},
	{"id": "bn8", "name": "1st Hampshire", "sector": "s3", "kind": "support"},
	{"id": "bn9", "name": "1st Border", "sector": "s4", "kind": "support"},
	{"id": "bn10", "name": "16th Middlesex", "sector": "s5", "kind": "support"},
	{"id": "bn11", "name": "1st Newfoundland", "sector": "s4", "kind": "reserve", "at": Vector2(560.0, -380.0)},
	{"id": "bn12", "name": "1st R.Warwicks", "sector": "s2", "kind": "reserve", "at": Vector2(600.0, -1250.0)},
]

const GERMAN := [
	{"id": "g1", "name": "I.R. 169", "sector": "s1", "strength": 520},
	{"id": "g2", "name": "R.I.R. 99", "sector": "s2", "strength": 480},
	{"id": "g3", "name": "R.I.R. 55", "sector": "s3", "strength": 480},
	{"id": "g4", "name": "R.I.R. 121", "sector": "s4", "strength": 460},
	{"id": "g5", "name": "R.I.R. 119", "sector": "s5", "strength": 500},
]

const VILLAGES := [
	{"center": Vector2(610.0, 120.0), "dir": Vector2(0.97, -0.25), "houses": 14, "trees": true},  # Auchonvillers
	{"center": Vector2(760.0, -2050.0), "dir": Vector2(0.2, 1.0), "houses": 14, "trees": true},  # Colincamps
	{"center": Vector2(210.0, 720.0), "dir": Vector2(0.94, 0.34), "houses": 12, "trees": true},  # Mailly-Maillet
	{"center": Vector2(1480.0, 380.0), "dir": Vector2(0.2, 1.0), "houses": 16, "trees": false},  # Beaumont-Hamel
	{"center": Vector2(2340.0, -2330.0), "dir": Vector2(1.0, -0.15), "houses": 12, "trees": false},  # Serre
	{"center": Vector2(1700.0, 800.0), "dir": Vector2(1.0, 0.1), "houses": 10, "trees": false},  # Beaucourt
]

const ROADS := [
	[Vector2(-480.0, 1060.0), Vector2(210.0, 720.0), Vector2(430.0, 420.0), Vector2(610.0, 120.0), Vector2(900.0, -40.0), Vector2(1120.0, 20.0)],
	[Vector2(610.0, 120.0), Vector2(640.0, -300.0), Vector2(HQ.x, HQ.y), Vector2(700.0, -1300.0), Vector2(760.0, -2050.0), Vector2(780.0, -2800.0)],
	[Vector2(760.0, -2050.0), Vector2(1250.0, -2300.0), Vector2(1690.0, -2300.0)],
	[Vector2(HQ.x, HQ.y), Vector2(1000.0, -950.0), Vector2(1440.0, -980.0)],
	[Vector2(640.0, -300.0), Vector2(1000.0, -330.0), Vector2(1280.0, -320.0)],
	[Vector2(1480.0, 380.0), Vector2(1560.0, -300.0), Vector2(1760.0, -1000.0), Vector2(2060.0, -1700.0), Vector2(2340.0, -2330.0)],
	[Vector2(1480.0, 380.0), Vector2(1700.0, 800.0), Vector2(1900.0, 1000.0)],
]


## Copia de la línea de frente británica en cada z (para saber qué es retaguardia): el x de la
## trinchera británica del sector más cercano.
static func front_x(z: float, sectors: Array = SECTORS) -> float:
	var best := INF
	var bx := 0.0
	for s: Dictionary in sectors:
		var d := 0.0
		if z < float(s["z0"]):
			d = float(s["z0"]) - z
		elif z > float(s["z1"]):
			d = z - float(s["z1"])
		if d < best:
			best = d
			bx = float(s["brit_x"])
	return bx


## Los huecos de la alambrada de un sector (z, m): la preparación artillera abrió tres, siempre los mismos
## (salen del nombre del sector). El mapa los dibuja y los batallones los buscan.
static func gaps(sec: Dictionary) -> Array:
	var out: Array = []
	var h := hash(String(sec["id"]))
	for k in 3:
		var f := float(posmod(h >> (k * 7), 100)) / 100.0 - 0.5
		out.append(lerpf(float(sec["z0"]), float(sec["z1"]), (k + 0.5) / 3.0) + f * 110.0)
	return out


## Los sectores con sus huecos de alambrada.
static func sectors_with_gaps() -> Array:
	var out: Array = []
	for s: Dictionary in SECTORS:
		var d := s.duplicate()
		d["gaps"] = gaps(s)
		out.append(d)
	return out


## El escenario completo para `MapLayout.build`.
static func layout() -> Dictionary:
	return {"sectors": sectors_with_gaps(), "villages": VILLAGES, "roads": ROADS, "hq_road_hedges_x": 1000.0, "blast_x": -1.0,
		"copses": 34, "hedge_fields": 26}
