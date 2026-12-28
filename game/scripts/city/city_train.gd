extends Control
## Short scene between two cities: a lit train runs through the evening. `t` 0..1 is set by the city view.

var t := 0.0
var caption := ""
var _hills := PackedFloat32Array()


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 40:
		_hills.append(0.5 + 0.5 * sin(k * 1.9) * cos(k * 0.7))


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var g := h * 0.62
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, g), Vector2(0, g)]),
		PackedColorArray([Color("141c2b"), Color("141c2b"), Color("a06a5c"), Color("a06a5c")]))
	for k in 24:
		draw_circle(Vector2(fmod(k * 97.0, w), fmod(k * 53.0, g * 0.5)), 1.5, Color(1, 1, 1, 0.6))
	draw_circle(Vector2(w * 0.78, h * 0.16), 34, Color("f4ecd0"))
	for layer in 2:
		var step := 90.0 if layer == 0 else 150.0
		var move := t * (260.0 if layer == 0 else 900.0)
		var first := int(move / step)
		var pts := PackedVector2Array([Vector2(w + step, g + 40), Vector2(-step, g + 40)])
		for k in range(-1, int(w / step) + 3):
			pts.append(Vector2(k * step - fmod(move, step), g - 20.0 - _hills[(first + k + 41 * (layer + 1)) % 40] * (150.0 if layer == 0 else 70.0)))
		draw_colored_polygon(pts, Color("3a4152") if layer == 0 else Color("26343a"))
	draw_rect(Rect2(0, g, w, h - g), Color("1d2a2a"))
	draw_rect(Rect2(0, g + 92, w, 8), Color("6d7a7e"))
	for k in int(w / 40.0) + 2:
		draw_rect(Rect2(k * 40.0 - fmod(t * 5200.0, 40.0), g + 100, 18, 8), Color("4c4038"))
	var x := lerpf(-w * 1.1, w * 0.35, smoothstep(0.0, 0.45, t)) + w * 1.6 * smoothstep(0.6, 1.0, t)
	for car in 4:
		var cx := x + (3 - car) * -196.0 + 300.0
		var col := UI.ACCENT if car > 0 else UI.GREEN
		draw_style_box(UI.box(Color("56666c"), 14, 0), Rect2(cx, g - 4, 188, 92))
		draw_rect(Rect2(cx, g + 52, 188, 8), col)
		for q in 4:
			draw_rect(Rect2(cx + 14 + q * 43, g + 14, 32, 28), Color("ffd98a"))
		for q in [30.0, 156.0]:
			draw_circle(Vector2(cx + q, g + 88), 11, Color("20282c"))
	var fs := 28
	var tw := minf(UI.font_bold.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, w - 40.0)
	draw_string(UI.font_bold, Vector2((w - tw) * 0.5, g + 200), caption, HORIZONTAL_ALIGNMENT_LEFT, w - 40.0, fs, UI.TEXT)
