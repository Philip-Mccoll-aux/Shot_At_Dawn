class_name PerfHud
extends CanvasLayer
## Panel de rendimiento: fps, tiempo de frame, llamadas de dibujo y selector de calidad.
## Botones de al menos 56 px para uso táctil.

signal tier_requested(tier: int)

var _label := Label.new()
var _accum: float = 0.0
var _frames: int = 0
var _worst: float = 0.0
enum HudCorner { TOP_LEFT, BOTTOM_RIGHT, BOTTOM_CENTER }
var corner: HudCorner = HudCorner.TOP_LEFT
var extra_info: Callable = func() -> String: return ""


func _ready() -> void:
	layer = 50
	var box := VBoxContainer.new()
	box.position = Vector2(12, 12)
	var vs := get_viewport().get_visible_rect().size
	if corner == HudCorner.BOTTOM_RIGHT:
		box.position = Vector2(vs.x - 470, vs.y - 150)
	elif corner == HudCorner.BOTTOM_CENTER:
		box.position = Vector2(vs.x * 0.5 - 150.0, vs.y - 150)
	add_child(box)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	box.add_child(_label)
	var row := HBoxContainer.new()
	box.add_child(row)
	for i in WorldView.TIERS.size():
		var b := Button.new()
		b.text = WorldView.TIERS[i]["name"]
		b.custom_minimum_size = Vector2(110, 56)
		b.pressed.connect(func() -> void: tier_requested.emit(i))
		row.add_child(b)


func _process(delta: float) -> void:
	_accum += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _accum >= 0.5:
		var fps := _frames / _accum
		_label.text = "%d fps  (%.1f ms medio, %.1f ms peor)\ndraw calls %d · tris %dk\n%s" % [
			roundi(fps), 1000.0 / maxf(fps, 0.001), _worst * 1000.0,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)) / 1000,
			extra_info.call()]
		_accum = 0.0
		_frames = 0
		_worst = 0.0
