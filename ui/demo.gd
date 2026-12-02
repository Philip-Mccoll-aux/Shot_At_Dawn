extends Node
## Demo de la Iteración 1: un puesto de mando, dos batallones, órdenes por línea o corredor,
## una línea que se corta sin avisar y la bandeja de reportes.
## Lo que se dibuja de cada batallón es la VERDAD solo si está a la vista del puesto de
## observación; si no, un estandarte en su última posición conocida y su antigüedad.

const SPEEDS := [0, 1, 10, 60]

var comms: Comms
var world := WorldView.new()
var hud := PerfHud.new()

var _clock: float = 0.0
var _speed: int = 1
var _selected: StringName = &"bn1"
var _channel: StringName = &"wire"
var _view: Dictionary = {}  # unit_id -> {form, marker, flag_mat, label}
var _wire_mesh := MeshInstance3D.new()
var _wire_mat := StandardMaterial3D.new()
var _break_markers: Dictionary = {}
var _wire_timer: float = 0.0

var _root := Control.new()
var _clock_label := Label.new()
var _card_label := Label.new()
var _tray_box := VBoxContainer.new()
var _hint := Label.new()
var _last_inbox: int = -1
var _buttons: Dictionary = {}
var _shot_path: String = ""
var _frames: int = 0


func _ready() -> void:
	comms = DemoScenario.build(1916, true)
	world.tier = WorldView.auto_tier()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tier="):
			world.tier = int(arg.substr(7))
	add_child(world)
	world.build(1916)
	_build_world_objects()
	hud.top_right = true
	add_child(hud)
	hud.tier_requested.connect(func(t: int) -> void: world.set_quality(t))
	_build_ui()
	world.camera.focus_on(Vector2(900, -100), 1100.0)
	world.camera.pitch = deg_to_rad(42.0)
	world.camera.focus_on(Vector2(900, -100))
	_refresh_texts()
	_parse_test_args()


## Opciones para pruebas automáticas (después de `--`):
##   --script="t,order,unit,kind,channel;t,patrol_line,unit"  comandos del jugador a la hora t
##   --simto=SEG   simula hasta ese instante antes de mostrar
##   --shot=ruta   guarda una captura y sale   --lang=en   --select=bn2   --focus=x,z,dist
func _parse_test_args() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--") and "=" in s:
			var kv := s.substr(2).split("=", true, 1)
			a[kv[0]] = kv[1]
	if a.has("lang"):
		Strings.lang = a["lang"]
		_refresh_texts()
	if a.has("select"):
		_selected = StringName(a["select"])
	if a.has("script"):
		for step: String in String(a["script"]).split(";"):
			var f := step.split(",")
			comms.sim.run_until(int(f[0]))
			if f[1] == "order":
				comms.command(&"order", {"unit": StringName(f[2]), "kind": StringName(f[3]), "channel": StringName(f[4])})
			elif f[1] == "patrol_line":
				comms.command(&"patrol_line", {"unit": StringName(f[2])})
	if a.has("simto"):
		comms.sim.run_until(int(a["simto"]))
		_clock = float(comms.sim.now)
	if a.has("focus"):
		var p: PackedStringArray = String(a["focus"]).split(",")
		world.camera.focus_on(Vector2(float(p[0]), float(p[1])), float(p[2]))
	if a.has("pitch"):
		world.camera.pitch = deg_to_rad(float(a["pitch"]))
		world.camera.focus_on(Vector2(world.camera.focus.x, world.camera.focus.z))
	_speed = 0 if a.has("shot") else _speed
	if a.has("shot"):
		_shot_path = a["shot"]
	_last_inbox = -1
	_refresh_card()


# ------------------------------------------------------------------ mundo

func _build_world_objects() -> void:
	# Puesto de mando
	var hq := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(16, 7, 11)
	hq.mesh = box
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.25, 0.22, 0.17)
	hq.material_override = hm
	hq.position = _ground(comms.hq_pos, 3.5)
	add_child(hq)
	# Anillo de visión del puesto de observación
	var ring := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.9, 0.9, 0.8, 0.35)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, rm)
	for k in 129:
		var a := TAU * k / 128.0
		im.surface_add_vertex(_ground(comms.hq_pos + Vector2(cos(a), sin(a)) * Comms.VISION_RADIUS, 1.5))
	im.surface_end()
	ring.mesh = im
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	# Líneas de campo
	_wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wire_mat.albedo_color = Color(0.08, 0.08, 0.08)
	_wire_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wire_mesh)
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		var form := world.crowd.add_formation(
			int(u["start_strength"]) / world.crowd.men_per_soldier, 2.2, 25, Color(0.36, 0.33, 0.20), false)
		var marker := _make_marker()
		add_child(marker["root"])
		var spark := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 3.0
		sm.height = 6.0
		sm.radial_segments = 8
		sm.rings = 4
		spark.mesh = sm
		var spm := StandardMaterial3D.new()
		spm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spm.albedo_color = Color(1.0, 0.55, 0.15)
		spark.material_override = spm
		spark.visible = false
		add_child(spark)
		_break_markers[id] = spark
		_view[id] = {"form": form, "marker": marker["root"], "flag_mat": marker["flag_mat"], "label": marker["label"]}


func _make_marker() -> Dictionary:
	var root := Node3D.new()
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.4
	cyl.height = 40.0
	cyl.radial_segments = 6
	pole.mesh = cyl
	pole.position.y = 20.0
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.15, 0.13, 0.1)
	pole.material_override = pm
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(18, 10, 0.5)
	flag.mesh = fb
	flag.position = Vector3(9, 35, 0)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(0.75, 0.62, 0.25, 1.0)
	flag.material_override = fm
	root.add_child(flag)
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0007
	label.font_size = 32
	label.outline_size = 12
	label.no_depth_test = true
	label.position.y = 52.0
	root.add_child(label)
	return {"root": root, "flag_mat": fm, "label": label}


func _ground(p: Vector2, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, world.ground_y(p.x, p.y) + lift, p.y)


func _redraw_wires() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _wire_mat)
	for id in comms.lines:
		var ln: Dictionary = comms.lines[id]
		var a := comms.hq_pos
		var b: Vector2 = comms.units[id]["home"]
		var length := a.distance_to(b)
		var bf: float = ln["break_fraction"]
		var cut_seen := false
		if not ln["intact"]:
			# Solo se ve el corte si el punto de rotura cae dentro del alcance de la vista.
			cut_seen = comms.hq_pos.distance_to(a.lerp(b, bf)) <= Comms.VISION_RADIUS
		var steps := maxi(int(length / 40.0), 2)
		for s in steps:
			var f0 := float(s) / steps
			var f1 := float(s + 1) / steps
			if cut_seen and absf((f0 + f1) * 0.5 - bf) < 20.0 / length:
				continue
			im.surface_add_vertex(_ground(a.lerp(b, f0), 1.0))
			im.surface_add_vertex(_ground(a.lerp(b, f1), 1.0))
		(_break_markers[id] as MeshInstance3D).visible = cut_seen
		if cut_seen:
			(_break_markers[id] as MeshInstance3D).position = _ground(a.lerp(b, bf), 3.0)
	im.surface_end()
	_wire_mesh.mesh = im


func _process(delta: float) -> void:
	_frames += 1
	if _shot_path != "" and _frames == 20:
		get_viewport().get_texture().get_image().save_png(_shot_path)
		get_tree().quit()
	if _speed > 0:
		_clock += delta * SPEEDS[_speed]
		var target := int(_clock)
		if target > comms.sim.now:
			comms.sim.run_until(target)
	_sync_world()
	_wire_timer -= delta
	if _wire_timer <= 0.0:
		_wire_timer = 0.5
		_redraw_wires()
		_refresh_card()
	if comms.inbox.size() != _last_inbox:
		_rebuild_tray()
	_clock_label.text = Strings.t("clock") % [1 + int((DemoScenario.START_CLOCK + comms.sim.now) / 86400), Strings.clock(comms.sim.now)]


func _sync_world() -> void:
	var cam_scale := clampf(world.camera.distance / 450.0, 0.6, 5.0)
	for id in _view:
		var v: Dictionary = _view[id]
		var u: Dictionary = comms.units[id]
		var seen := comms.is_visible(id)
		var form: MultiMeshInstance3D = v["form"]
		form.visible = seen
		if seen:
			var p := comms.position_of(id, _clock)
			form.position = Vector3(p.x - 27.0, 0, p.y)
			CrowdView.set_alive(form, int(u["strength"]) / world.crowd.men_per_soldier)
			CrowdView.set_walking(form, u["status"] == &"advancing" or u["status"] == &"retreating")
		var marker: Node3D = v["marker"]
		marker.visible = not seen
		if not seen:
			var b: Dictionary = comms.belief[id]
			marker.position = _ground(b["pos"], 0.0)
			marker.scale = Vector3.ONE * cam_scale
			var age := comms.belief_age(id)
			# Opaco hasta 5 min; se desvanece hasta 30 % a la hora.
			var alpha := lerpf(1.0, 0.3, clampf((age - 300.0) / 3300.0, 0.0, 1.0))
			(v["flag_mat"] as StandardMaterial3D).albedo_color.a = alpha
			(v["label"] as Label3D).text = "%s · %d\n%s" % [u["name"], b["strength"], Strings.duration(age)]
			(v["label"] as Label3D).modulate.a = clampf(alpha + 0.2, 0.0, 1.0)


# ------------------------------------------------------------------ interfaz

func _btn(text: String, on_press: Callable, toggle: bool = false, group: ButtonGroup = null, w: float = 120.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 56)
	b.toggle_mode = toggle
	if group != null:
		b.button_group = group
	b.pressed.connect(on_press)
	return b


func _panel(child: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.82)
	sb.set_content_margin_all(8)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(child)
	return p


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var theme := Theme.new()
	theme.default_font_size = 20
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_root)

	# Reloj y velocidad (arriba a la izquierda)
	var top := VBoxContainer.new()
	_clock_label.add_theme_font_size_override("font_size", 26)
	top.add_child(_clock_label)
	var speeds := HBoxContainer.new()
	var sg := ButtonGroup.new()
	for i in SPEEDS.size():
		var key: String = ["pause", "speed1", "speed10", "speed60"][i]
		var b := _btn(Strings.t(key), func() -> void: _speed = i, true, sg, 84.0)
		b.set_meta("tr", key)
		b.button_pressed = (i == _speed)
		_buttons[key] = b
		speeds.add_child(b)
	var lang := _btn(Strings.t("lang"), _toggle_lang, false, null, 64.0)
	_buttons["lang"] = lang
	speeds.add_child(lang)
	top.add_child(speeds)
	var top_panel := _panel(top)
	top_panel.position = Vector2(12, 12)
	_root.add_child(top_panel)

	# Bandeja de reportes (izquierda)
	var tray_wrap := VBoxContainer.new()
	var tray_title := Label.new()
	tray_title.set_meta("tr", "tray")
	tray_wrap.add_child(tray_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(430, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tray_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_tray_box)
	tray_wrap.add_child(scroll)
	var tray_panel := _panel(tray_wrap)
	tray_panel.position = Vector2(12, 150)
	_root.add_child(tray_panel)
	_buttons["tray_title"] = tray_title

	# Ficha de la unidad seleccionada (derecha, bajo el panel de rendimiento)
	_card_label.custom_minimum_size = Vector2(440, 0)
	_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var card_panel := _panel(_card_label)
	card_panel.anchor_left = 1.0
	card_panel.anchor_right = 1.0
	card_panel.offset_left = -470.0
	card_panel.offset_right = -12.0
	card_panel.offset_top = 215.0
	_root.add_child(card_panel)

	# Barra de órdenes (abajo)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	var ug := ButtonGroup.new()
	for id in comms.units:
		var uid: StringName = id
		var ub := _btn(comms.units[id]["name"], func() -> void: _selected = uid; _refresh_card(), true, ug, 100.0)
		ub.button_pressed = (uid == _selected)
		bar.add_child(ub)
	bar.add_child(VSeparator.new())
	for k in ["advance", "hold", "retreat"]:
		var kind: StringName = StringName(k)
		var ob := _btn(Strings.t("btn_" + k), func() -> void: _send_order(kind), false, null, 110.0)
		ob.set_meta("tr", "btn_" + k)
		_buttons["btn_" + k] = ob
		bar.add_child(ob)
	bar.add_child(VSeparator.new())
	var cg := ButtonGroup.new()
	for ch in ["wire", "runner"]:
		var chn: StringName = StringName(ch)
		var cb := _btn(Strings.t("btn_" + ch), func() -> void: _channel = chn, true, cg, 100.0)
		cb.set_meta("tr", "btn_" + ch)
		cb.button_pressed = (chn == _channel)
		_buttons["btn_" + ch] = cb
		bar.add_child(cb)
	bar.add_child(VSeparator.new())
	var pb := _btn(Strings.t("btn_patrol"), func() -> void: comms.command(&"patrol_line", {"unit": _selected}), false, null, 170.0)
	pb.set_meta("tr", "btn_patrol")
	_buttons["btn_patrol"] = pb
	bar.add_child(pb)
	var db := _btn(Strings.t("btn_debug_cut"), func() -> void: comms.sim.schedule(0, &"line_cut", {"unit": &"bn2"}), false, null, 170.0)
	db.set_meta("tr", "btn_debug_cut")
	_buttons["btn_debug_cut"] = db
	bar.add_child(db)
	var bar_panel := _panel(bar)
	bar_panel.anchor_top = 1.0
	bar_panel.anchor_bottom = 1.0
	bar_panel.anchor_left = 0.0
	bar_panel.anchor_right = 1.0
	bar_panel.offset_left = 12.0
	bar_panel.offset_right = -12.0
	bar_panel.offset_top = -134.0
	bar_panel.offset_bottom = -12.0
	_root.add_child(bar_panel)

	_hint.set_meta("tr", "hint")
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 16.0
	_hint.offset_top = -168.0
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 6)
	_root.add_child(_hint)


func _send_order(kind: StringName) -> void:
	comms.command(&"order", {"unit": _selected, "kind": kind, "channel": _channel})
	_refresh_card()


func _toggle_lang() -> void:
	Strings.lang = "en" if Strings.lang == "es" else "es"
	_refresh_texts()
	_last_inbox = -1
	_refresh_card()


func _refresh_texts() -> void:
	for k in _buttons:
		var n: Control = _buttons[k]
		if n.has_meta("tr"):
			n.set(&"text", Strings.t(n.get_meta("tr")))
	(_buttons["lang"] as Button).text = Strings.t("lang")
	(_buttons["tray_title"] as Label).text = Strings.t("tray")
	_hint.text = Strings.t("hint")


func _refresh_card() -> void:
	var id := _selected
	var u: Dictionary = comms.units[id]
	var b: Dictionary = comms.belief[id]
	var lines: PackedStringArray = [u["name"]]
	if comms.is_visible(id):
		lines.append(Strings.t("card_visible"))
	else:
		lines.append(Strings.t("card_known") % [Strings.t(String(b["status"])), b["strength"]])
		lines.append(Strings.t("card_age") % Strings.duration(comms.belief_age(id)))
	lines.append(Strings.t("card_contact") % Strings.duration(comms.last_contact(id)))
	# La línea NO se muestra: el jugador solo ve silencio.
	var last_order := {}
	for o: Dictionary in comms.sent_orders:
		if o["unit"] == id:
			last_order = o
	if last_order.is_empty():
		lines.append(Strings.t("card_no_order"))
	else:
		var acked := false
		for r: Dictionary in comms.inbox:
			if r["kind"] == &"ack" and r["extra"].get("order_id", -1) == last_order["order_id"]:
				acked = true
		var args := [Strings.t("o_" + String(last_order["kind"])), Strings.clock(last_order["sent_at"]), Strings.t(String(last_order["channel"]))]
		if acked:
			lines.append(Strings.t("card_order_acked") % args)
		else:
			args.append(Strings.duration(comms.sim.now - int(last_order["sent_at"])))
			lines.append(Strings.t("card_order_pending") % args)
	_card_label.text = "\n".join(lines)


func _rebuild_tray() -> void:
	_last_inbox = comms.inbox.size()
	for c in _tray_box.get_children():
		c.queue_free()
	if comms.inbox.is_empty():
		var l := Label.new()
		l.text = Strings.t("tray_empty")
		_tray_box.add_child(l)
		return
	var shown := 0
	for k in range(comms.inbox.size() - 1, -1, -1):
		var r: Dictionary = comms.inbox[k]
		var b := Button.new()
		b.text = _report_text(r)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 64)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pos: Vector2 = r["pos"]
		b.pressed.connect(func() -> void: world.camera.focus_on(pos, 350.0))
		_tray_box.add_child(b)
		shown += 1
		if shown >= 14:
			break


func _report_text(r: Dictionary) -> String:
	var name: String = comms.units[r["unit"]]["name"]
	var body := ""
	match r["kind"]:
		&"ack": body = Strings.t("r_ack") % Strings.t("o_" + String(r["extra"]["order"]))
		&"arrived": body = Strings.t("r_arrived")
		&"sitrep": body = Strings.t("r_sitrep") % [Strings.t(String(r["status"])), r["strength"]]
		&"casualties": body = Strings.t("r_casualties") % [r["extra"]["losses"], r["strength"]]
		&"line_check": body = Strings.t("r_line_cut") if r["extra"]["was_cut"] else Strings.t("r_line_ok")
	return "%s  %s — %s\n%s" % [
		Strings.clock(r["received_at"]), name, body,
		Strings.t("report_meta") % [Strings.clock(r["observed_at"]), Strings.t(String(r["channel"]))]]
