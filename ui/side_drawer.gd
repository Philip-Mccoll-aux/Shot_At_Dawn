class_name SideDrawer
extends Control
## Cajón lateral: una columna de pestañas en el borde derecho (siempre visibles pero pequeñas) y,
## a su izquierda, el contenido de la pestaña abierta. Solo hay una abierta a la vez y se cierra
## tocando la misma pestaña, de modo que la pantalla queda libre cuando no se usa.

signal changed(active: String)

const TAB_W := 150.0
const TAB_H := 56.0
const PANEL_W := 470.0

var _tabs: Dictionary = {}      # id -> Button
var _contents: Dictionary = {}  # id -> Control
var _order: Array[String] = []
var _active: String = ""
var _column := VBoxContainer.new()
var _panel := PanelContainer.new()
var _holder := Control.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(row)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.88)
	sb.set_content_margin_all(8)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(PANEL_W, 0)
	_panel.visible = false
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_holder)
	row.add_child(_panel)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.anchor_left = 1.0
	close_btn.anchor_right = 1.0
	close_btn.offset_left = -48.0
	close_btn.offset_right = -4.0
	close_btn.offset_top = 4.0
	close_btn.offset_bottom = 48.0
	close_btn.z_index = 2
	close_btn.pressed.connect(close)
	_holder.add_child(close_btn)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", 6)
	_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_column)


## Las pestañas de la derecha se pueden esconder (la interfaz mínima las abre desde el menú radial).
func set_tabs_visible(on: bool) -> void:
	_column.visible = on


func tabs_visible() -> bool:
	return _column.visible


func add_tab(id: String, text: String, content: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(TAB_W, TAB_H)
	b.pressed.connect(func() -> void: toggle(id))
	_column.add_child(b)
	_tabs[id] = b
	_contents[id] = content
	_order.append(id)
	content.visible = false
	_holder.add_child(content)
	return b


func set_tab_text(id: String, text: String) -> void:
	if _tabs.has(id):
		(_tabs[id] as Button).text = text


func tab_ids() -> Array[String]:
	return _order


func active() -> String:
	return _active


func is_open() -> bool:
	return _active != ""


func toggle(id: String) -> void:
	if _active == id:
		close()
	else:
		open(id)


func open(id: String) -> void:
	if not _contents.has(id):
		return
	_active = id
	for k in _contents:
		(_contents[k] as Control).visible = (k == id)
		(_tabs[k] as Button).set_pressed_no_signal(k == id)
	var c: Control = _contents[id]
	_holder.custom_minimum_size = Vector2(PANEL_W - 16.0, maxf(c.get_combined_minimum_size().y, 10.0))
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.visible = true
	changed.emit(_active)


func close() -> void:
	if _active == "":
		return
	_active = ""
	_panel.visible = false
	for k in _tabs:
		(_tabs[k] as Button).set_pressed_no_signal(false)
		(_contents[k] as Control).visible = false
	changed.emit("")
