extends Node
## Demo de la Iteración 2: mundo 3D con zoom continuo del frente completo a un batallón, interfaz
## táctil (frentes, joystick, menú por categorías, bandeja de reportes) y selección tocando el mapa.
## Lo que se dibuja de cada batallón es la VERDAD solo si está a la vista del puesto de observación;
## si no, un estandarte en su última posición conocida y su antigüedad.

const SPEEDS := [0, 1, 10, 60]
const STRATEGIC_DISTANCE := 1400.0  # por encima de esta distancia se ve la capa estratégica

var comms: Comms
var world := WorldView.new()
var hud := PerfHud.new()
var joystick := VirtualJoystick.new()
var tray := ReportTray.new()

var _clock: float = 0.0
var _speed: int = 1
var _selected: StringName = &"bn1"
var _channel: StringName = &"wire"
var _open_cat: String = ""
var _view: Dictionary = {}  # unit_id -> {form, marker, flag_mat, label}
var _front_labels: Dictionary = {}  # front id -> Label3D
var _wire_mesh := MeshInstance3D.new()
var _wire_mat := StandardMaterial3D.new()
var _break_markers: Dictionary = {}
var _select_ring := MeshInstance3D.new()
var _wire_timer: float = 0.0

var _root := Control.new()
var _clock_label := Label.new()
var _card_label := Label.new()
var _menu_panel: PanelContainer
var _menu_box := VBoxContainer.new()
var _debug_panel: PanelContainer
var _tr: Array = []  # [Control, clave] para retraducir al cambiar de idioma
var _cat_buttons: Dictionary = {}
var _unit_buttons: Dictionary = {}
var _channel_buttons: Dictionary = {}
var _speed_buttons: Array[Button] = []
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
	hud.corner = PerfHud.HudCorner.BOTTOM_RIGHT
	add_child(hud)
	hud.visible = false
	hud.tier_requested.connect(func(t: int) -> void: world.set_quality(t))
	_build_ui()
	world.camera.tapped.connect(handle_tap)
	go_front("s1", 0.0)
	_refresh_all()
	_parse_test_args()


# ------------------------------------------------------------------ acciones (también las usan las pruebas)

func select_unit(id: StringName) -> void:
	if not comms.units.has(id):
		return
	_selected = id
	for k in _unit_buttons:
		(_unit_buttons[k] as Button).set_pressed_no_signal(k == id)
	_rebuild_menu()
	_refresh_card()


func set_channel(ch: StringName) -> void:
	_channel = ch
	for k in _channel_buttons:
		(_channel_buttons[k] as Button).set_pressed_no_signal(k == ch)


func open_category(cat_id: String) -> void:
	_open_cat = cat_id
	for k in _cat_buttons:
		(_cat_buttons[k] as Button).set_pressed_no_signal(k == cat_id)
	_rebuild_menu()


## Ejecuta un elemento del menú sobre la unidad seleccionada. Cierra el menú si se ejecutó.
func perform_item(item: Dictionary) -> bool:
	var ok := OrderMenu.perform(item, _selected, _channel, comms)
	if ok:
		open_category("")
		_refresh_card()
	return ok


func go_front(id: String, duration: float = 0.9) -> void:
	var f := Fronts.get_front(id)
	if f.is_empty():
		return
	world.camera.fly_to(Fronts.center_of(f), f["distance"], f["pitch"], duration)


func go_overview(duration: float = 1.1) -> void:
	var o := Fronts.overview()
	var c: Array = o["center"]
	world.camera.fly_to(Vector2(c[0], c[1]), o["distance"], o["pitch"], duration)


## Un toque en el mapa: en la capa estratégica salta al frente; si no, selecciona la unidad cercana.
func handle_tap(screen: Vector2) -> void:
	var hit: Variant = _ground_hit(screen)
	if hit == null:
		return
	var p: Vector2 = hit
	if world.camera.distance > STRATEGIC_DISTANCE:
		var f := Fronts.nearest(p)
		if not f.is_empty() and Fronts.center_of(f).distance_to(p) < 650.0:
			go_front(f["id"])
			return
	var best: StringName = &""
	var best_d := clampf(world.camera.distance * 0.06, 40.0, 250.0)
	for id in comms.units:
		var d := _display_pos(id).distance_to(p)
		if d < best_d:
			best_d = d
			best = id
	if best != &"":
		select_unit(best)


## Dónde se dibuja la unidad: su posición real si está a la vista; si no, la última conocida.
func _display_pos(id: StringName) -> Vector2:
	if comms.is_visible(id):
		return comms.position_of(id, _clock)
	return comms.belief[id]["pos"]


func _ground_hit(screen: Vector2) -> Variant:
	var cam := world.camera.camera
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var t := 0.0
	var step := maxf(4.0, o.y * 0.02)
	var prev_t := 0.0
	while t < 9000.0:
		var p := o + d * t
		if p.y <= world.ground_y(p.x, p.z):
			var lo := prev_t
			var hi := t
			for k in 12:  # bisección para afinar el punto de contacto
				var mid := (lo + hi) * 0.5
				var q := o + d * mid
				if q.y <= world.ground_y(q.x, q.z):
					hi = mid
				else:
					lo = mid
			var hp := o + d * hi
			return Vector2(hp.x, hp.z)
		prev_t = t
		t += step
		step = minf(step * 1.02, 60.0)
	return null


# ------------------------------------------------------------------ mundo

func _build_world_objects() -> void:
	var hq := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(16, 7, 11)
	hq.mesh = box
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.25, 0.22, 0.17)
	hq.material_override = hm
	hq.position = _ground(comms.hq_pos, 3.5)
	add_child(hq)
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
	_wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wire_mat.albedo_color = Color(0.08, 0.08, 0.08)
	_wire_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wire_mesh)
	for id in comms.units:
		var u: Dictionary = comms.units[id]
		var form := world.crowd.add_formation(
			int(u["start_strength"]) / world.crowd.men_per_soldier, 2.2, 25, Color.WHITE, false)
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
	# Anillo de selección (se redimensiona con el zoom)
	var sim := ImmediateMesh.new()
	var srm := StandardMaterial3D.new()
	srm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	srm.albedo_color = Color(1.0, 0.85, 0.3, 0.95)
	srm.no_depth_test = true
	sim.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, srm)
	for k in 49:
		var a2 := TAU * k / 48.0
		sim.surface_add_vertex(Vector3(cos(a2), 0, sin(a2)))
	sim.surface_end()
	_select_ring.mesh = sim
	_select_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_select_ring)
	# Etiquetas de la capa estratégica, una por frente
	for f in Fronts.all():
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.fixed_size = true
		l.pixel_size = 0.0009
		l.font_size = 30
		l.outline_size = 12
		l.no_depth_test = true
		l.visible = false
		var c := Fronts.center_of(f)
		l.position = _ground(c, 120.0)
		add_child(l)
		_front_labels[f["id"]] = l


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
	world.camera.external_pan = joystick.value
	_sync_world()
	_wire_timer -= delta
	if _wire_timer <= 0.0:
		_wire_timer = 0.5
		_redraw_wires()
		_refresh_card()
		_update_strategic_labels()
	tray.refresh()
	_clock_label.text = Strings.t("clock") % [1 + int((DemoScenario.START_CLOCK + comms.sim.now) / 86400), Strings.clock(comms.sim.now)]


func _sync_world() -> void:
	var cam_scale := clampf(world.camera.distance / 450.0, 0.6, 6.0)
	for id in _view:
		var v: Dictionary = _view[id]
		var u: Dictionary = comms.units[id]
		var seen := comms.is_visible(id)
		var form: Node3D = v["form"]
		form.visible = seen
		if seen:
			var p := comms.position_of(id, _clock)
			form.position = Vector3(p.x, 0, p.y)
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
			var lbl: Label3D = v["label"]
			lbl.text = "%s · %d\n%s" % [u["name"], b["strength"], Strings.duration(age)]
			lbl.modulate.a = clampf(alpha + 0.2, 0.0, 1.0)
			lbl.scale = Vector3.ONE / cam_scale  # el texto no crece con el estandarte
			lbl.visible = world.camera.distance <= STRATEGIC_DISTANCE
	# Anillo de selección
	var sp := _display_pos(_selected)
	var r := clampf(world.camera.distance * 0.03, 14.0, 130.0)
	_select_ring.position = _ground(sp, 2.0)
	_select_ring.scale = Vector3(r, 1.0, r)


func _update_strategic_labels() -> void:
	var show := world.camera.distance > STRATEGIC_DISTANCE * 0.85
	for fid in _front_labels:
		var l: Label3D = _front_labels[fid]
		l.visible = show
		if not show:
			continue
		var lines: PackedStringArray = [Fronts.front_name(Fronts.get_front(fid))]
		for id in comms.units:
			if comms.units[id].get("front", &"") == fid:
				lines.append("%s — %s" % [comms.units[id]["name"], Strings.t("strat_contact") % Strings.duration(comms.last_contact(id))])
		l.text = "\n".join(lines)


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


func _tr_btn(key: String, on_press: Callable, toggle: bool = false, group: ButtonGroup = null, w: float = 120.0) -> Button:
	var b := _btn(Strings.t(key), on_press, toggle, group, w)
	_tr.append([b, key])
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
		var b := _tr_btn(key, func() -> void: _speed = i, true, sg, 84.0)
		b.button_pressed = (i == _speed)
		_speed_buttons.append(b)
		speeds.add_child(b)
	var lang := _btn(Strings.t("lang"), _toggle_lang, false, null, 64.0)
	_tr.append([lang, "lang"])
	speeds.add_child(lang)
	top.add_child(speeds)
	var top_panel := _panel(top)
	top_panel.position = Vector2(12, 12)
	_root.add_child(top_panel)

	# Selector de frentes (arriba, centro)
	var fronts := HBoxContainer.new()
	fronts.add_theme_constant_override("separation", 6)
	var ov := _tr_btn("overview", func() -> void: go_overview(), false, null, 150.0)
	fronts.add_child(ov)
	for f: Dictionary in Fronts.all():
		var fid: String = f["id"]
		var fb := _btn(Fronts.front_name(f), func() -> void: go_front(fid), false, null, 130.0)
		fb.set_meta("front", f)
		fronts.add_child(fb)
	var fronts_panel := _panel(fronts)
	fronts_panel.position = Vector2(460, 12)
	_root.add_child(fronts_panel)

	# Categorías (izquierda) y panel expandible
	var cats := VBoxContainer.new()
	var cg := ButtonGroup.new()
	cg.allow_unpress = true
	for c: Dictionary in OrderMenu.categories():
		var cid: String = c["id"]
		var cb := _btn(OrderMenu.label(c), func() -> void:
			var btn: Button = _cat_buttons[cid]
			open_category(cid if btn.button_pressed else ""), true, cg, 190.0)
		cb.set_meta("cat", c)
		_cat_buttons[cid] = cb
		cats.add_child(cb)
	var cats_panel := _panel(cats)
	cats_panel.position = Vector2(12, 136)
	_root.add_child(cats_panel)
	_menu_panel = _panel(_menu_box)
	_menu_panel.position = Vector2(226, 136)
	_menu_panel.custom_minimum_size = Vector2(300, 0)
	_menu_panel.visible = false
	_root.add_child(_menu_panel)

	# Joystick (abajo a la izquierda)
	joystick.anchor_top = 1.0
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 28.0
	joystick.offset_right = 198.0
	joystick.offset_top = -300.0
	joystick.offset_bottom = -130.0
	_root.add_child(joystick)

	# Ficha de la unidad y bandeja de reportes (derecha)
	_card_label.custom_minimum_size = Vector2(430, 0)
	_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var card_panel := _panel(_card_label)
	card_panel.anchor_left = 1.0
	card_panel.anchor_right = 1.0
	card_panel.offset_left = -466.0
	card_panel.offset_right = -12.0
	card_panel.offset_top = 80.0
	_root.add_child(card_panel)
	tray.comms = comms
	tray.anchor_left = 1.0
	tray.anchor_right = 1.0
	tray.offset_left = -466.0
	tray.offset_right = -12.0
	tray.offset_top = 270.0
	tray.report_tapped.connect(func(p: Vector2) -> void: world.camera.fly_to(p, 350.0))
	_root.add_child(tray)

	# Zoom con botones (derecha, sobre la barra inferior)
	var zoom := VBoxContainer.new()
	zoom.add_child(_btn("+", func() -> void: world.camera.zoom_by(0.7), false, null, 64.0))
	zoom.add_child(_btn("−", func() -> void: world.camera.zoom_by(1.0 / 0.7), false, null, 64.0))
	zoom.anchor_left = 1.0
	zoom.anchor_right = 1.0
	zoom.anchor_top = 1.0
	zoom.anchor_bottom = 1.0
	zoom.offset_left = -548.0  # a la izquierda de la bandeja de reportes
	zoom.offset_right = -484.0
	zoom.offset_top = -250.0
	zoom.offset_bottom = -130.0
	_root.add_child(zoom)

	# Barra inferior: unidad seleccionada y canal
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	var ug := ButtonGroup.new()
	for id in comms.units:
		var uid: StringName = id
		var ub := _btn(comms.units[id]["name"], func() -> void: select_unit(uid), true, ug, 110.0)
		ub.button_pressed = (uid == _selected)
		_unit_buttons[uid] = ub
		bar.add_child(ub)
	bar.add_child(VSeparator.new())
	var chl := Label.new()
	_tr.append([chl, "channel"])
	bar.add_child(chl)
	var cgh := ButtonGroup.new()
	for ch in ["wire", "runner"]:
		var chn: StringName = StringName(ch)
		var chb := _tr_btn("btn_" + ch, func() -> void: _channel = chn, true, cgh, 110.0)
		chb.button_pressed = (chn == _channel)
		_channel_buttons[chn] = chb
		bar.add_child(chb)
	bar.add_child(VSeparator.new())
	var dbg := _tr_btn("debug", func() -> void: _toggle_debug(), true, null, 100.0)
	bar.add_child(dbg)
	var bar_panel := _panel(bar)
	bar_panel.anchor_top = 1.0
	bar_panel.anchor_bottom = 1.0
	bar_panel.offset_left = 12.0
	bar_panel.offset_top = -104.0
	bar_panel.offset_bottom = -12.0
	_root.add_child(bar_panel)

	# Panel de depuración
	var dv := VBoxContainer.new()
	var cut := _tr_btn("btn_debug_cut", func() -> void: comms.sim.schedule(0, &"line_cut", {"unit": &"bn2"}), false, null, 220.0)
	dv.add_child(cut)
	_debug_panel = _panel(dv)
	_debug_panel.position = Vector2(230, 536)
	_debug_panel.visible = false
	_root.add_child(_debug_panel)


func _toggle_debug() -> void:
	hud.visible = not hud.visible
	_debug_panel.visible = hud.visible


func _rebuild_menu() -> void:
	for c in _menu_box.get_children():
		c.queue_free()
	if _open_cat == "":
		_menu_panel.visible = false
		return
	_menu_panel.visible = true
	var title := Label.new()
	title.text = Strings.t("menu_for") % comms.units[_selected]["name"]
	_menu_box.add_child(title)
	for cat: Dictionary in OrderMenu.categories():
		if cat["id"] != _open_cat:
			continue
		for item: Dictionary in cat["items"]:
			var it := item
			var text := OrderMenu.label(it)
			if not it.get("enabled", false):
				text += "\n(%s · %s)" % [Strings.t("soon"), OrderMenu.soon_text(it)]
			var b := _btn(text, func() -> void: perform_item(it), false, null, 280.0)
			b.disabled = not it.get("enabled", false)
			_menu_box.add_child(b)


func _toggle_lang() -> void:
	Strings.lang = "en" if Strings.lang == "es" else "es"
	_refresh_all()


func _refresh_all() -> void:
	for pair in _tr:
		(pair[0] as Control).set(&"text", Strings.t(pair[1]))
	for k in _cat_buttons:
		var cb: Button = _cat_buttons[k]
		cb.text = OrderMenu.label(cb.get_meta("cat"))
	_relabel_fronts()
	_rebuild_menu()
	tray.refresh(true)
	_refresh_card()


func _relabel_fronts() -> void:
	for node in _root.find_children("*", "Button", true, false):
		if node.has_meta("front"):
			(node as Button).text = Fronts.front_name(node.get_meta("front"))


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


# ------------------------------------------------------------------ opciones para pruebas automáticas

## Después de `--`:  --script="t,order,unit,kind,channel;t,patrol_line,unit"  --simto=SEG
## --shot=ruta  --lang=en  --select=bn2  --front=s2  --overview=1  --open=inf  --debug=1
## --focus=x,z,dist  --pitch=grados
func _parse_test_args() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--") and "=" in s:
			var kv := s.substr(2).split("=", true, 1)
			a[kv[0]] = kv[1]
	if a.has("lang"):
		Strings.lang = a["lang"]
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
	if a.has("front"):
		go_front(a["front"], 0.0)
	if a.has("overview"):
		go_overview(0.0)
	if a.has("focus"):
		var p: PackedStringArray = String(a["focus"]).split(",")
		world.camera.focus_on(Vector2(float(p[0]), float(p[1])), float(p[2]))
	if a.has("pitch"):
		world.camera.pitch = deg_to_rad(float(a["pitch"]))
		world.camera.focus_on(Vector2(world.camera.focus.x, world.camera.focus.z))
	if a.has("select"):
		select_unit(StringName(a["select"]))
	if a.has("open"):
		open_category(a["open"])
	if a.has("debug"):
		_toggle_debug()
	if a.has("shot"):
		_speed = 0
		_shot_path = a["shot"]
	_refresh_all()
