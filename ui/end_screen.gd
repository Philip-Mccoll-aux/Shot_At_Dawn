class_name EndScreen
extends Control
## Fin del día: resultado de la batalla, luego los consejos de guerra (uno por acusado: absolver,
## castigo de campaña o fusilamiento al amanecer) y por último cómo queda el cuerpo de ejército.
## Fases: "result" -> "truth" (lo que de verdad pasó, si hay cronología) -> "case" (tantas como casos) -> "final".

signal restart_requested

var phase: String = ""
var cases: Array[Dictionary] = []
var case_index: int = 0
var state: Dictionary = Discipline.new_state()
var result: Dictionary = {}
var timeline: Array = []  # filas de AfterAction.timeline
var comm_losses: Dictionary = {}  # AfterAction.losses_summary
var unit_names: Dictionary = {}  # id -> nombre, para la cronología

var _box := VBoxContainer.new()
var _title := Label.new()
var _body := Label.new()
var _buttons := HBoxContainer.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.025, 0.02, 0.86)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.11, 0.09, 0.97)
	sb.set_content_margin_all(24)
	sb.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	_box.add_theme_constant_override("separation", 14)
	panel.add_child(_box)
	_title.add_theme_font_size_override("font_size", 30)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_title)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(700, 0)
	_box.add_child(_body)
	_buttons.add_theme_constant_override("separation", 10)
	_box.add_child(_buttons)


## Muestra el resultado. `units`: nombres de los batallones (para los casos del consejo de guerra).
func show_result(res: Dictionary, units: Array, seed_value: int = 1916, rows: Array = [], losses: Dictionary = {}, names: Dictionary = {}) -> void:
	result = res
	timeline = rows
	comm_losses = losses
	unit_names = names
	cases = Discipline.cases(int(res.get("detained", 0)), units, seed_value)
	case_index = 0
	state = Discipline.new_state()
	visible = true
	_show_phase("result")


func _clear_buttons() -> void:
	for c in _buttons.get_children():
		_buttons.remove_child(c)
		c.queue_free()


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 64)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(cb)
	_buttons.add_child(b)
	return b


func _show_phase(p: String) -> void:
	phase = p
	_clear_buttons()
	if p == "truth":
		_body.add_theme_font_size_override("font_size", 16)  # la cronología es larga
	else:
		_body.remove_theme_font_size_override("font_size")
	match p:
		"result":
			_title.text = Strings.t("end_" + String(result.get("rating", &"repulsed")))
			var lines: PackedStringArray = []
			lines.append(Strings.t("end_taken") % [int(result["taken"]), int(result["sectors"])])
			lines.append(Strings.t("end_losses") % [int(result["british_losses"]), int(result["british_start"]), int(round(float(result["loss_ratio"]) * 100.0))])
			lines.append(Strings.t("end_german") % int(result["german_losses"]))
			if int(result.get("friendly_fire", 0)) > 0:
				lines.append(Strings.t("end_ff") % int(result["friendly_fire"]))
			lines.append(Strings.t("end_detained") % int(result["detained"]))
			lines.append("")
			if result.get("why", &"") == &"stalemate":
				lines.append(Strings.t("end_stalemate") % Strings.clock(int(result["t"])))
			lines.append(Strings.t("end_history"))
			_body.text = "\n".join(lines)
			if not timeline.is_empty() or not comm_losses.is_empty():
				_button(Strings.t("aa_button"), func() -> void: _show_phase("truth"))
			else:
				_after_truth_button()
		"truth":
			_title.text = Strings.t("aa_title")
			_body.text = "\n".join(truth_lines())
			_after_truth_button()
		"case":
			var c: Dictionary = cases[case_index]
			_title.text = Strings.t("cm_title") % [case_index + 1, cases.size()]
			_body.text = "%s, %s\n%s\n\n%s" % [c["name"], c["unit"], Strings.t("cm_charge_" + String(c["charge"])), Strings.t("cm_ctx_" + String(c["context"]))]
			for v in Discipline.VERDICTS:
				var vv: StringName = v
				_button(Strings.t("cm_" + String(vv)), func() -> void: verdict(vv))
		"final":
			_title.text = Strings.t("dc_title")
			var lines: PackedStringArray = []
			lines.append(Strings.t("dc_counts") % [int(state["executed"]), int(state["punished"]), int(state["absolved"])])
			lines.append(Strings.t("dc_values") % [int(state["morale"]), int(state["pressure"]), int(state["mutiny"]), int(state["desertion"])])
			lines.append("")
			for k in Discipline.outcome_keys(state):
				lines.append(Strings.t(k))
			if int(state["executed"]) > 0:
				lines.append("")
				lines.append(Strings.t("dc_executed_note"))
			_body.text = "\n".join(lines)
			_button(Strings.t("end_restart"), func() -> void: restart_requested.emit())


func _after_truth_button() -> void:
	if cases.is_empty():
		_button(Strings.t("end_continue"), func() -> void: _show_phase("final"))
	else:
		_button(Strings.t("end_court") % cases.size(), func() -> void: _show_phase("case"))


## La cronología: hora real de cada hecho y cuándo (o si) se enteró el mando.
func truth_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for r: Dictionary in timeline:
		var who: String = unit_names.get(r["unit"], "")
		if who == "" and r["sector"] != &"":
			who = Strings.t("sector_" + String(r["sector"]))
		var what := Strings.t("ev_" + String(r["kind"]))
		var known: String
		if r["via"] == &"seen":
			known = Strings.t("aa_seen")
		elif int(r["learned_at"]) >= 0:
			var via: String = Strings.t("aa_patrol") if r["via"] == &"patrol" else Strings.t(String(r["via"]))
			known = Strings.t("aa_learned") % [Strings.clock(int(r["learned_at"])).substr(0, 5), via, Strings.duration(int(r["learned_at"]) - int(r["t"]))]
		else:
			known = Strings.t("aa_never")
		var sep := " " if r["unit"] != &"" else ": "  # «Sector 1: los alemanes recuperan la trinchera»
		out.append("%s  %s%s%s — %s" % [Strings.clock(int(r["t"])), who, sep, what, known])
	if not comm_losses.is_empty():
		out.append("")
		out.append(Strings.t("aa_lost") % [int(comm_losses["runners_lost"]), int(comm_losses["wire_lost"]), int(comm_losses["patrols_lost"])])
	return out


## Veredicto sobre el caso actual (también lo usan las pruebas).
func verdict(v: StringName) -> void:
	if phase != "case":
		return
	state = Discipline.apply(state, cases[case_index], v)
	case_index += 1
	_show_phase("case" if case_index < cases.size() else "final")
