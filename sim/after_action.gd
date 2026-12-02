class_name AfterAction
extends RefCounted
## Balance tras la batalla: lo que de verdad pasó, y cuándo (o si) se enteró el mando.
## Cruza los hechos de la batalla y de las comunicaciones con los informes que llegaron.

## Qué informe delata cada hecho.
const REPORT_OF := {
	&"lying_out": &"lying_out", &"zero_hour": &"zero_hour", &"pinned": &"pinned", &"routed": &"routed",
	&"captured": &"captured", &"assault_failed": &"assault_failed", &"friendly_fire": &"friendly_fire",
	&"counter_repulsed": &"counter_repulsed", &"trench_lost": &"routed", &"mine": &"mine",
	&"reinforced": &"reinforced",
}
const MATCH_WINDOW := 120  # s: un informe observado poco después del hecho lo cuenta
const MAX_ROWS := 11


## Filas ordenadas por hora: {t, kind, unit, sector, learned_at (-1 = nunca), via}.
## Lo que pasó a la vista de un puesto de observación se supo en el acto (via "seen").
## Los hechos repetidos (fuego propio cada pocos minutos) se cuentan una vez por unidad.
static func timeline(battle: Battle) -> Array:
	var comms := battle.comms
	var rows: Array = []
	var seen := {}
	for e: Dictionary in battle.events:
		var kind: StringName = e["kind"]
		if not REPORT_OF.has(kind):
			continue
		var key := "%s/%s/%s" % [kind, e.get("unit", &""), e.get("sector", &"")]
		if kind == &"friendly_fire" and seen.has(key):
			continue
		seen[key] = true
		var row := {"t": int(e["t"]), "kind": kind, "unit": e.get("unit", &""), "sector": e.get("sector", &""), "learned_at": -1, "via": &""}
		var want: StringName = REPORT_OF[kind]
		if e.has("pos") and comms.point_visible(e["pos"]):
			row["learned_at"] = row["t"]
			row["via"] = &"seen"
			rows.append(row)
			continue
		for r: Dictionary in comms.inbox:
			if r["kind"] != want or int(r["observed_at"]) < row["t"] or int(r["observed_at"]) > row["t"] + MATCH_WINDOW:
				continue
			if row["unit"] != &"" and r["unit"] != row["unit"]:
				continue
			if row["unit"] == &"" and row["sector"] != &"" and comms.units[r["unit"]].get("sector", &"") != row["sector"]:
				continue
			row["learned_at"] = int(r["received_at"])
			row["via"] = r["channel"]
			break
		rows.append(row)
	for h: Dictionary in comms.history:
		if h["kind"] == &"line_cut":
			var row := {"t": int(h["t"]), "kind": &"line_cut", "unit": h["unit"], "sector": &"", "learned_at": -1, "via": &""}
			if h.has("pos") and comms.point_visible(h["pos"]):
				row["learned_at"] = row["t"]  # el poste caído se vio
				row["via"] = &"seen"
				rows.append(row)
				continue
			# Se sabe con certeza cuando una patrulla informa de que estaba cortada.
			for r: Dictionary in comms.inbox:
				if r["kind"] == &"line_check" and r["unit"] == h["unit"] and r["extra"].get("was_cut", false) and int(r["observed_at"]) >= row["t"]:
					row["learned_at"] = int(r["received_at"])
					row["via"] = &"patrol"
					break
			rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["t"] < b["t"])
	if rows.size() > MAX_ROWS:
		rows = rows.slice(0, MAX_ROWS)
	return rows


## Recuento de lo que se perdió por el camino.
static func losses_summary(comms: Comms) -> Dictionary:
	var out := {"runners_lost": 0, "wire_lost": 0, "patrols_lost": 0, "never_known": 0, "pigeons_lost": 0}
	for h: Dictionary in comms.history:
		match h["kind"]:
			&"msg_lost":
				if h["reason"] == &"runner_lost":
					out["runners_lost"] += 1
				elif h["reason"] == &"pigeon_lost":
					out["pigeons_lost"] += 1
				else:
					out["wire_lost"] += 1
			&"patrol_lost":
				out["patrols_lost"] += 1
	return out
