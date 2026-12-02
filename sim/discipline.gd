class_name Discipline
extends RefCounted
## Consejos de guerra tras la batalla. Los hombres detenidos al huir son juzgados por deserción o
## cobardía y el jugador decide: absolver, castigo de campaña o fusilamiento al amanecer.
## Cada veredicto mueve cuatro valores del cuerpo de ejército:
##   moral, presión del alto mando, riesgo de motín y riesgo de deserción.
## Fusilar contenta al alto mando y frena las deserciones, pero hunde la moral y alimenta el motín,
## sobre todo si el acusado sufría neurosis de guerra (shell shock). No fusilar hace lo contrario.
## Los nombres son ficticios.

const NAMES := ["Pte. A. Hale", "Pte. J. Brennan", "Pte. W. Ashworth", "L/Cpl. T. Riley",
	"Pte. H. Doyle", "Pte. G. Pickard", "Pte. E. Morley", "Pte. F. Nolan", "Pte. S. Whitlock", "Pte. R. Penn"]
const CHARGES := [&"desertion", &"cowardice", &"quitting_post"]
const CONTEXTS := [&"shell_shock", &"first_offence", &"repeat", &"young", &"exemplary"]
const VERDICTS := [&"absolve", &"punish", &"execute"]

## Efecto base de cada veredicto: [moral, presión, motín, deserción].
const EFFECTS := {
	&"absolve": [4, 12, -2, 6],
	&"punish": [-3, -4, 3, -2],
	&"execute": [-6, -15, 8, -6],
}


static func new_state() -> Dictionary:
	return {"morale": 60, "pressure": 50, "mutiny": 10, "desertion": 10, "executed": 0, "absolved": 0, "punished": 0}


## Casos a juzgar: uno por cada ~6 detenidos (al menos uno si hubo detenidos, como mucho cuatro).
static func cases(detained: int, units: Array, seed_value: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if detained <= 0:
		return out
	var n := clampi(int(ceil(detained / 6.0)), 1, 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + detained
	var names := NAMES.duplicate()
	for i in n:
		var name: String = names.pop_at(rng.randi_range(0, names.size() - 1))
		out.append({
			"name": name,
			"unit": units[rng.randi_range(0, units.size() - 1)] if not units.is_empty() else "",
			"charge": CHARGES[rng.randi_range(0, CHARGES.size() - 1)],
			"context": CONTEXTS[rng.randi_range(0, CONTEXTS.size() - 1)],
		})
	return out


## Devuelve el estado tras el veredicto (no modifica el original).
static func apply(state: Dictionary, case: Dictionary, verdict: StringName) -> Dictionary:
	var e: Array = EFFECTS[verdict]
	var morale: int = e[0]
	var pressure: int = e[1]
	var mutiny: int = e[2]
	var desertion: int = e[3]
	var ctx: StringName = case["context"]
	if verdict == &"execute":
		if ctx == &"shell_shock":
			morale -= 6  # los hombres saben que estaba enfermo
			mutiny += 6
		elif ctx == &"young" or ctx == &"exemplary":
			morale -= 3
			mutiny += 3
		elif ctx == &"repeat":
			morale += 2  # la tropa lo ve menos injusto
	elif verdict == &"absolve":
		if ctx == &"shell_shock":
			morale += 3
		elif ctx == &"repeat":
			pressure += 6
			desertion += 3
	var s := state.duplicate()
	s["morale"] = clampi(int(s["morale"]) + morale, 0, 100)
	s["pressure"] = clampi(int(s["pressure"]) + pressure, 0, 100)
	s["mutiny"] = clampi(int(s["mutiny"]) + mutiny, 0, 100)
	s["desertion"] = clampi(int(s["desertion"]) + desertion, 0, 100)
	var key: String = {&"execute": "executed", &"absolve": "absolved", &"punish": "punished"}[verdict]
	s[key] = int(s[key]) + 1
	return s


## Claves de texto (ver Strings) que describen cómo queda el cuerpo.
static func outcome_keys(state: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if int(state["mutiny"]) >= 35:
		out.append("dc_mutiny")
	if int(state["pressure"]) >= 75:
		out.append("dc_pressure")
	if int(state["desertion"]) >= 30:
		out.append("dc_desertion")
	if int(state["morale"]) <= 40:
		out.append("dc_low_morale")
	if out.is_empty():
		out.append("dc_quiet")
	return out
