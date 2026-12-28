extends Control
## Map pin: a disc with an icon (or the first letter of a client) and a short name under it. Only drawn; the
## city view does the hit test, so a drag may start on a pin. The control's rect is the disc (tap target).

const R := 36.0
var id := ""            ## place id, "" for a client
var order: Dictionary = {}
var world_pos := Vector2.ZERO
var icon_name := "map-pin"
var text := ""
var note := ""
var note_icon := ""
var fill := UI.PANEL
var ink := UI.TEXT
var ring := Color(0, 0, 0, 0)
var letter := ""


func _init() -> void:
	size = Vector2(R, R) * 2.0
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	draw_circle(c + Vector2(0, 4), R - 1.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	draw_circle(c, R - 2.0, fill, true, -1.0, true)
	if ring.a > 0.0:
		draw_arc(c, R - 2.0, 0.0, TAU, 40, ring, 4.0, true)
	if letter != "":
		var w := UI.font_bold.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		draw_string(UI.font_bold, c + Vector2(-w * 0.5, 11), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ink)
	else:
		draw_texture_rect(Icons.tex(icon_name, 72), Rect2(c - Vector2(18, 18), Vector2(36, 36)), false, ink)
	var y := size.y + 2.0
	_tag(text, 17, UI.TEXT, y, "")
	if note != "":
		_tag(note, 15, UI.WARN if note_icon == "clock" else UI.MUTED, y + 27.0, note_icon)


func _tag(t: String, fs: int, col: Color, y: float, ic: String) -> void:
	if t == "":
		return
	var w := minf(UI.font_bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 150.0)
	var extra := 20.0 if ic != "" else 0.0
	var x := size.x * 0.5 - (w + extra) * 0.5
	draw_style_box(UI.box(Color(UI.DARK, 0.78), 9, 0), Rect2(x - 8, y, w + extra + 16, 25))
	if ic != "":
		draw_texture_rect(Icons.tex(ic, 32), Rect2(x, y + 5, 15, 15), false, col)
	draw_string(UI.font_bold, Vector2(x + extra, y + 18), t, HORIZONTAL_ALIGNMENT_LEFT, w + 1.0, fs, col, TextServer.JUSTIFICATION_NONE)
