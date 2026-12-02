class_name ReportTray
extends PanelContainer
## Bandeja de reportes. Los informes rutinarios ("sin novedad") se agrupan por unidad en una sola
## fila con su contador; los importantes (acuses, bajas, llegadas, patrullas) salen uno a uno.
## Tocar una fila lleva la cámara a la zona del reporte. Se puede plegar.

signal report_tapped(world_xz: Vector2)

const MAX_ROWS := 12

var comms: Comms

var _header := Button.new()
var _scroll := ScrollContainer.new()
var _box := VBoxContainer.new()
var _seen_important: int = 0
var _last_size: int = -1


## Agrupa los reportes (de más reciente a más antiguo). Cada fila:
##   {"type": "single", "report": r}
##   {"type": "routine", "unit": id, "count": n, "latest": r}
static func group(inbox: Array) -> Array:
	var rows: Array = []
	var routine_row_of: Dictionary = {}  # unit -> fila de rutinarios
	for k in range(inbox.size() - 1, -1, -1):
		var r: Dictionary = inbox[k]
		if r["kind"] == &"sitrep":
			var u: StringName = r["unit"]
			if routine_row_of.has(u):
				routine_row_of[u]["count"] += 1
			else:
				var row := {"type": "routine", "unit": u, "count": 1, "latest": r}
				routine_row_of[u] = row
				rows.append(row)
		else:
			rows.append({"type": "single", "report": r})
	return rows


static func important_count(inbox: Array) -> int:
	var n := 0
	for r: Dictionary in inbox:
		if r["kind"] != &"sitrep":
			n += 1
	return n


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.82)
	sb.set_content_margin_all(8)
	sb.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	add_child(v)
	_header.visible = false  # la pestaña del cajón lateral hace de cabecera
	v.add_child(_header)
	_scroll.custom_minimum_size = Vector2(440, 330)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_box)
	v.add_child(_scroll)
	refresh(true)


## El jugador abrió la bandeja: lo que había queda como visto.
func mark_seen() -> void:
	if comms != null:
		_seen_important = important_count(comms.inbox)


func unread() -> int:
	return maxi(0, important_count(comms.inbox) - _seen_important)


## Reconstruye si hay reportes nuevos (o si se fuerza, p. ej. al cambiar de idioma).
func refresh(force: bool = false) -> void:
	if comms == null:
		return
	if not force and comms.inbox.size() == _last_size:
		return
	_last_size = comms.inbox.size()
	for c in _box.get_children():
		c.queue_free()
	var rows := group(comms.inbox)
	if rows.is_empty():
		var l := Label.new()
		l.text = Strings.t("tray_empty")
		_box.add_child(l)
		return
	for i in mini(rows.size(), MAX_ROWS):
		_box.add_child(_make_row(rows[i]))


func _make_row(row: Dictionary) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 64)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pos: Vector2
	if row["type"] == "routine":
		var r: Dictionary = row["latest"]
		var name: String = comms.units[row["unit"]]["name"]
		b.text = "%s  %s — %s\n%s" % [
			Strings.clock(r["received_at"]), name,
			Strings.t("routine_group") % row["count"],
			Strings.t("routine_latest") % [Strings.t(String(r["status"])), r["strength"]]]
		pos = r["pos"]
	else:
		var r: Dictionary = row["report"]
		b.text = report_text(comms, r)
		pos = r["pos"]
	b.pressed.connect(func() -> void: report_tapped.emit(pos))
	return b


static func report_text(comms: Comms, r: Dictionary) -> String:
	var name: String = comms.units[r["unit"]]["name"]
	var body := ""
	match r["kind"]:
		&"ack": body = Strings.t("r_ack") % Strings.t("o_" + String(r["extra"]["order"]))
		&"arrived": body = Strings.t("r_arrived")
		&"sitrep": body = Strings.t("r_sitrep") % [Strings.t(String(r["status"])), r["strength"]]
		&"casualties": body = Strings.t("r_casualties") % [r["extra"]["losses"], r["strength"]]
		&"line_check": body = Strings.t("r_line_cut") if r["extra"]["was_cut"] else Strings.t("r_line_ok")
		&"pigeon": body = Strings.t("r_pigeon") % [Strings.t(String(r["status"])), r["strength"]]
		&"stretchers": body = Strings.t("r_stretchers") % r["extra"]["n"]
		&"flare": body = Strings.t("r_flare") % Strings.t(String(r["status"]))
		&"zero_hour", &"lying_out", &"pinned", &"routed", &"rallied", &"captured", &"assault_failed", &"friendly_fire", &"counter_repulsed", &"crawled_back", &"reinforced", &"bombers_failed", &"stretchers_failed", &"support_up":
			body = Strings.t("r_" + String(r["kind"]))
		_: body = String(r["kind"])
	return "%s  %s — %s\n%s" % [
		Strings.clock(r["received_at"]), name, body,
		Strings.t("report_meta") % [Strings.clock(r["observed_at"]), Strings.t(String(r["channel"]))]]
