class_name Tg
extends RefCounted
## Looks of the messenger: night colours, round portraits, bubbles with tails, wallpaper, statuses.

const BG := Color("0e1621")
const BAR := Color("17212b")
const IN := Color("1d2b3a")
const OUT := Color("2b5278")
const LINE := Color("0e1721")
const TEXT := Color("f2f6fa")
const MUTED := Color("8a9cb0")
const LINK := Color("6ab8f7")
const ACC := Color("3f87c6")
const OUT_MUTED := Color("a6c4e0")
const FIELD := Color("242f3d")
const ONLINE := Color("4dcd5e")
const GOOD := Color("55b85f")
const FS := 25
const MAX_W := 500.0

const EMOJI := ["1f600", "1f602", "1f60d", "1f60e", "1f973", "1f60f", "1f914", "1f62d", "1f621", "1f631", "1f92f", "1f634",
	"1f44d", "1f44e", "1f44b", "1f64f", "1f4aa", "1f91d", "1f525", "2764", "1f389", "1f4b8", "1f925", "1f4a9"]


static func t(key: String) -> String:
	return String(TranslationServer.translate(key))


static func emoji(id: String) -> Texture2D:
	return load("res://art/emoji/%s.png" % id)


## Round portrait, with the green dot of somebody who is online.
static func avatar(client: String, sz: float, dot := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var path := "res://art/people/%s.png" % str(BasePanel.FACES.get(client, ""))
	var tex: Texture2D = load(path) if BasePanel.FACES.has(client) and ResourceLoader.exists(path) else null
	var bg := BasePanel.name_color(client).lerp(Color("2a3a4a"), 0.35)
	var name := BasePanel.who(client)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 48:
		var d := Vector2.from_angle(TAU * i / 48.0)
		pts.append(Vector2(sz, sz) * 0.5 + d * sz * 0.5)
		uvs.append((Vector2(32, 27) + d * 25.0) / 64.0)
	c.draw.connect(func():
		c.draw_circle(Vector2(sz, sz) * 0.5, sz * 0.5, bg, true, -1.0, true)
		if tex:
			c.draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, tex)
		else:
			c.draw_string(UI.font_bold, Vector2(0, sz * 0.66), name.left(1), HORIZONTAL_ALIGNMENT_CENTER, sz, int(sz * 0.46), Color.WHITE)
		if dot and online(client):
			var p := Vector2(sz * 0.86, sz * 0.86)
			c.draw_circle(p, sz * 0.15, BAR, true, -1.0, true)
			c.draw_circle(p, sz * 0.105, ONLINE, true, -1.0, true))
	return c


static func online(client: String) -> bool:
	return (Game.minute / 25 + absi(hash(client)) % 100) % 5 < 2


static func status(client: String) -> String:
	if online(client):
		return t("TG_ONLINE")
	var h := absi(hash(client))
	if h % 3 == 0:
		return t("TG_SEEN_SOON")
	return t("TG_SEEN").format({"t": BasePanel.clock(maxi(0, int(Game.minute) - 6 - h % 70))})


static func day_name(day: int) -> String:
	if day == Game.day:
		return t("TG_TODAY")
	return t("TG_YESTERDAY") if day == Game.day - 1 else t("TG_DAY").format({"n": day})


## One line for the chat list.
static func preview(m: Dictionary) -> String:
	match str(m.get("kind", "")):
		"sticker":
			return t("TG_STICKER")
		"voice":
			return t("TG_VOICE")
	return BasePanel.msg_text(m)


## The doodled wallpaper: little drawings of computer things.
static func wallpaper() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.clip_contents = true
	var names := ["cpu", "gpu", "fan", "memory-stick", "hard-drive", "wrench", "coffee", "plug", "monitor", "cat", "headphones", "microchip",
		"rocket", "usb", "wifi", "guitar", "package", "heart", "zap", "music", "cable", "gem", "fish", "pc-case", "moon", "star"]
	c.draw.connect(func():
		c.draw_rect(Rect2(Vector2.ZERO, c.size), BG)
		c.draw_circle(Vector2(c.size.x * 0.85, c.size.y * 0.12), c.size.x * 0.75, Color(0.16, 0.34, 0.50, 0.07))
		c.draw_circle(Vector2(c.size.x * 0.1, c.size.y * 0.9), c.size.x * 0.7, Color(0.25, 0.20, 0.50, 0.07))
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var step := 78.0
		var n := 0
		for y in int(c.size.y / step) + 2:
			for x in int(c.size.x / step) + 2:
				var p := Vector2((x + 0.5 * (y % 2)) * step, y * step) + Vector2(rng.randf_range(-9, 9), rng.randf_range(-9, 9))
				var s := rng.randf_range(34, 46)
				c.draw_set_transform(p, rng.randf_range(-0.5, 0.5))
				c.draw_texture_rect(Icons.tex(names[(n * 7 + y * 3) % names.size()], 48), Rect2(-s * 0.5, -s * 0.5, s, s), false, Color(0.55, 0.75, 0.95, 0.075))
				n += 1
		c.draw_set_transform(Vector2.ZERO))
	c.resized.connect(c.queue_redraw)
	return c


## Grey pill in the middle: the date, a remark.
static func pill(text: String, icon_name := "") -> Control:
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	var sb := UI.box(Color(0.09, 0.15, 0.22, 0.88), 20, 0)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 7
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(p)
	var h := UI.hbox(8)
	p.add_child(h)
	if icon_name != "":
		h.add_child(UI.icon(icon_name, LINK, 24))
	var l := UI.label(text, 19, Color("c9d8e6"), false, UI.font_bold)
	if UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x > 540:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 540
	h.add_child(l)
	return cc


static func button(text: String, cb: Callable, fill: Color, h := 78, icon_name := "") -> Button:
	var b := UI.button(text, cb, fill, h, 23, icon_name)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	return b


static func _panel(fill: Color, r: Array) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.corner_radius_top_left = r[0]
	s.corner_radius_top_right = r[1]
	s.corner_radius_bottom_right = r[2]
	s.corner_radius_bottom_left = r[3]
	s.corner_detail = 10
	return s


## Background of a message: round corners, smaller towards the neighbours of a group, and the tail.
static func draw_bubble(c: Control, sz: Vector2, mine: bool, first: bool, last: bool) -> void:
	var fill := OUT if mine else IN
	var top := 26 if first else 10
	var low := 3 if last else 10
	c.draw_style_box(_panel(fill, [26, top, low, 26] if mine else [top, 26, 26, low]), Rect2(Vector2.ZERO, sz))
	if not last:
		return
	var pts := PackedVector2Array()
	var s := 1.0 if mine else -1.0
	var x0 := sz.x if mine else 0.0
	for i in 9:
		var k := i / 8.0
		var a := Vector2(x0, sz.y - 24)
		var b := Vector2(x0 + s * 1.5, sz.y - 5)
		var d := Vector2(x0 + s * 13, sz.y)
		pts.append(a.lerp(b, k).lerp(b.lerp(d, k), k))
	pts.append(Vector2(x0 - s * 6, sz.y))
	pts.append(Vector2(x0 - s * 6, sz.y - 24))
	c.draw_colored_polygon(pts, fill)


## Time and check marks. state: "" none, "sent", "read".
static func draw_time(c: Control, right_bottom: Vector2, minute: int, state: String, col: Color) -> void:
	var tx := BasePanel.clock(minute)
	var w := time_width(state)
	var x := right_bottom.x - w
	c.draw_string(UI.font_body, Vector2(x, right_bottom.y - 3), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
	if state == "":
		return
	var y := right_bottom.y - 9
	x = right_bottom.x - 26
	for i in (2 if state == "read" else 1):
		var o := Vector2(x + i * 8.0, y)
		c.draw_polyline(PackedVector2Array([o + Vector2(0, 0), o + Vector2(5, 5.5), o + Vector2(16, -7)] if i == 0 else [o + Vector2(4, 4), o + Vector2(5.5, 5.5), o + Vector2(16.5, -7)]), Color("7cc4ff"), 2.2, true)


static func time_width(state: String) -> float:
	return 46.0 + (32.0 if state != "" else 0.0)


## A text message.
class Bubble extends Control:
	var label: Label
	var mine := false
	var first := true
	var last := true
	var minute := 0
	var state := ""
	var react := ""
	var _sz := Vector2.ZERO

	func setup(text: String, m: Dictionary, f: bool, l: bool, st: String) -> void:
		mine = str(m.get("from", "")) == "me"
		first = f
		last = l
		state = st
		minute = int(m.get("minute", 0))
		react = str(m.get("re", ""))
		mouse_filter = Control.MOUSE_FILTER_PASS
		var par := TextParagraph.new()
		par.width = MAX_W
		par.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		par.add_string(text, UI.font_body, FS)
		var w := 0.0
		for i in par.get_line_count():
			w = maxf(w, par.get_line_size(i).x)
		var tail: float = par.get_line_size(par.get_line_count() - 1).x if par.get_line_count() > 0 else 0.0
		var tw := Tg.time_width(state) + 12.0
		var extra := 0.0
		if react != "":
			extra = 48.0
			w = maxf(w, 74.0 + tw)
		elif tail + tw <= MAX_W:
			w = maxf(w, tail + tw)
		else:
			extra = 22.0
		label = Label.new()
		label.text = text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_override("font", UI.font_body)
		label.add_theme_font_size_override("font_size", FS)
		label.add_theme_color_override("font_color", Tg.TEXT)
		label.add_theme_constant_override("line_spacing", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.position = Vector2(18, 10)
		label.size = Vector2(ceilf(w) + 4, 0)
		label.custom_minimum_size.x = ceilf(w) + 4
		add_child(label)
		var lh: float = (UI.font_body.get_height(Tg.FS) + 2.0) * maxi(1, par.get_line_count())
		_sz = Vector2(ceilf(w) + 40, ceilf(lh) + 20 + extra)
		custom_minimum_size = _sz
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	func _draw() -> void:
		Tg.draw_bubble(self, _sz, mine, first, last)
		if react != "":
			var r := Rect2(16, _sz.y - 50, 66, 38)
			draw_style_box(Tg._panel(Color(1, 1, 1, 0.16) if mine else Color(0.25, 0.53, 0.78, 0.35), [19, 19, 19, 19]), r)
			draw_texture_rect(Tg.emoji(react), Rect2(r.position + Vector2(20, 5), Vector2(28, 28)), false)
		Tg.draw_time(self, _sz - Vector2(14, 7), minute, state, Tg.OUT_MUTED if mine else Tg.MUTED)


## A voice message: play button, waves, and the words once it was played.
class VoiceBubble extends Control:
	signal play
	var label: Label
	var first := true
	var last := true
	var minute := 0
	var progress := 0.0
	var _sz := Vector2.ZERO
	var _bars: Array = []
	var _len := 0

	func setup(text: String, m: Dictionary, f: bool, l: bool, heard: bool) -> void:
		first = f
		last = l
		minute = int(m.get("minute", 0))
		_len = maxi(2, int(text.length() / 14.0))
		mouse_filter = Control.MOUSE_FILTER_STOP
		var r := RandomNumberGenerator.new()
		r.seed = hash(text)
		for i in 42:
			_bars.append(clampf(0.25 + 0.55 * absf(sin(i * 0.55 + r.randf())) * r.randf_range(0.5, 1.3), 0.12, 1.0))
		_sz = Vector2(470, 104)
		if heard:
			label = Label.new()
			label.text = text
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_override("font", UI.font_body)
			label.add_theme_font_size_override("font_size", 22)
			label.add_theme_color_override("font_color", Tg.TEXT)
			label.position = Vector2(18, 92)
			label.size = Vector2(434, 0)
			label.custom_minimum_size.x = 434
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(label)
			var h := UI.font_body.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, 434, 22).y
			_sz.y = 92 + h * 1.12 + 32
			progress = 1.0
		custom_minimum_size = _sz

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and Rect2(Vector2.ZERO, _sz).has_point(e.position):
			play.emit()
			accept_event()

	func _draw() -> void:
		Tg.draw_bubble(self, _sz, false, first, last)
		draw_circle(Vector2(50, 48), 32, Tg.LINK, true, -1.0, true)
		if progress > 0.0 and progress < 1.0:
			draw_rect(Rect2(39, 35, 8, 26), Color.WHITE)
			draw_rect(Rect2(53, 35, 8, 26), Color.WHITE)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(41, 33), Vector2(65, 48), Vector2(41, 63)]), Color.WHITE)
		for i in _bars.size():
			var h: float = 34.0 * _bars[i]
			draw_rect(Rect2(98 + i * 8.4, 54 - h, 4.6, h), Tg.LINK if float(i) / _bars.size() < progress else Color(Tg.LINK, 0.35))
		draw_string(UI.font_body, Vector2(98, 82), "0:%02d" % _len, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Tg.MUTED)
		Tg.draw_time(self, _sz - Vector2(14, 7), minute, "", Tg.MUTED)


## A big sticker.
class StickerView extends Control:
	var id := ""
	var minute := 0
	var state := ""

	func setup(e: String, m: Dictionary, st: String) -> void:
		id = e
		minute = int(m.get("minute", 0))
		state = st
		custom_minimum_size = Vector2(190, 178)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		draw_texture_rect(Tg.emoji(id), Rect2(14, 0, 160, 160), false)
		var w := Tg.time_width(state) + 18
		draw_style_box(Tg._panel(Color(0.07, 0.13, 0.2, 0.75), [14, 14, 14, 14]), Rect2(190 - w, 148, w, 30))
		Tg.draw_time(self, Vector2(182, 176), minute, state, Color("d5e4f2"))
