class_name UI
extends RefCounted
## Shared look of the game: palette, fonts and widgets.
## The function names and arguments match the UI class of the main game, so screens and minigames written
## against this file move into the game unchanged. Do not change a signature.

const BG := Color("dde5f0")
const PANEL := Color("edf2fb")
const CARD := Color("ffffff")
const CARD2 := Color("d9e5fb")
const LINE := Color(0.11, 0.16, 0.3, 0.09)
const ACCENT := Color("2f8cff")
const ACCENT_B := Color("5b5cf0")
const ACCENT2 := Color("10a5e8")
const GREEN := Color("22b45e")
const WARN := Color("f08c00")
const GOLD := Color("ffbf1f")
const MONEY := Color("16a34a")
const DANGER := Color("ef4a52")
const PURPLE := Color("8b5cf6")
const TEXT := Color("1d2742")
const MUTED := Color("6b7896")
const DARK := Color("162038")
const ON_DARK := Color("f4f7fc")

const CAT_ICONS := {"case": "pc-case", "mb": "circuit-board", "cpu": "cpu", "cool": "fan", "ram": "memory-stick", "gpu": "gpu", "sto": "hard-drive", "psu": "plug-zap"}
const CAT_COLORS := {"case": Color("64748b"), "mb": Color("22b45e"), "cpu": Color("f08c00"), "cool": Color("10a5e8"), "ram": Color("8b5cf6"), "gpu": Color("ef4a52"), "sto": Color("2f8cff"), "psu": Color("e0a100")}

static var font_body: Font
static var font_bold: Font
static var font_title: Font
static var _chunky_cache := {}
static var _press_tween := {}


static func load_fonts() -> void:
	if font_body:
		return
	var base: FontFile = load("res://art/fonts/Rubik.ttf")
	# variation keys must be the numeric OpenType tag, a "wght" string is ignored
	var wght := TextServerManager.get_primary_interface().name_to_tag("weight")
	var body := FontVariation.new()
	body.base_font = base
	body.variation_opentype = {wght: 450}
	var bold := FontVariation.new()
	bold.base_font = base
	bold.variation_opentype = {wght: 700}
	font_body = body
	font_bold = bold
	font_title = load("res://art/fonts/RussoOne-Regular.ttf")


# ---------------------------------------------------------------- style boxes

static func box(color: Color, radius := 16, pad := 14, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	return s


static func shadow_box(color := CARD, radius := 22, pad := 18, lift := 4) -> StyleBoxFlat:
	var s := box(color, radius, pad)
	s.shadow_color = Color(0.07, 0.12, 0.25, 0.16)
	s.shadow_size = lift * 2
	s.shadow_offset = Vector2(0, lift)
	return s


static func grad_box(c1: Color, c2: Color, radius := 16, pad := 14) -> StyleBoxTexture:
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var t := clampf((x + y * 1.2) / (w + h * 1.2), 0.0, 1.0)
			var c := c1.lerp(c2, t)
			c.a *= _corner_alpha(x, y, w, h, radius)
			img.set_pixel(x, y, c)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(img)
	s.set_texture_margin_all(radius)
	s.set_content_margin_all(pad)
	return s


## A "3D" button face: the colour with a darker rim along the bottom; pressed sinks by a few pixels.
static func chunky(color: Color, radius := 20, pad := 16, pressed := false) -> StyleBoxTexture:
	var key := "%s/%d/%d/%s" % [color.to_html(), radius, pad, pressed]
	if _chunky_cache.has(key):
		return _chunky_cache[key]
	var lift := 6
	var w := radius * 2 + 8
	var h := radius * 2 + 8 + lift
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rim := color.darkened(0.28)
	var top := color.lightened(0.12)
	var face_off := lift - 2 if pressed else 0
	var face_h := h - lift
	for y in h:
		for x in w:
			var c := Color(0, 0, 0, 0)
			var a_rim := _corner_alpha(x, y - face_off, w, h - face_off, radius)
			if y >= face_off and a_rim > 0.0:
				c = Color(rim, rim.a * a_rim)
			var a_face := _corner_alpha(x, y - face_off, w, face_h, radius)
			if a_face > 0.0 and y >= face_off and y < face_off + face_h:
				var fy := float(y - face_off) / face_h
				var f := top.lerp(color, clampf(fy * 1.8, 0.0, 1.0))
				c = _over(c, Color(f, f.a * a_face))
			img.set_pixel(x, y, c)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(img)
	s.texture_margin_left = radius + 2
	s.texture_margin_right = radius + 2
	s.texture_margin_top = radius + 2
	s.texture_margin_bottom = radius + lift + 2
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.5 + face_off
	s.content_margin_bottom = pad * 0.5 + lift - face_off
	_chunky_cache[key] = s
	return s


static func _over(dst: Color, src: Color) -> Color:
	var a := src.a + dst.a * (1.0 - src.a)
	if a <= 0.0:
		return Color(0, 0, 0, 0)
	var c := (src * src.a + dst * dst.a * (1.0 - src.a)) / a
	c.a = a
	return c


static func _corner_alpha(x: int, y: int, w: int, h: int, r: int) -> float:
	if x < 0 or y < 0 or x >= w or y >= h:
		return 0.0
	var px := x + 0.5
	var py := y + 0.5
	var cx := clampf(px, r, w - r)
	var cy := clampf(py, r, h - r)
	return clampf(r - Vector2(px - cx, py - cy).length() + 0.5, 0.0, 1.0)


static func coin_tex() -> Texture2D:
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
			var c := Color(0, 0, 0, 0)
			if d < 0.98:
				c = Color("f5b400") if d > 0.78 else Color("ffd23f")
				c.a = clampf((0.98 - d) * n / 2.0, 0.0, 1.0)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- theme

static func make_theme() -> Theme:
	load_fonts()
	var th := Theme.new()
	th.default_font = font_body
	th.default_font_size = 22
	th.set_color("font_color", "Label", TEXT)
	th.set_stylebox("panel", "PanelContainer", box(PANEL, 18, 12))
	th.set_stylebox("normal", "Button", chunky(CARD2, 18, 14))
	th.set_stylebox("hover", "Button", chunky(CARD2, 18, 14))
	th.set_stylebox("pressed", "Button", chunky(CARD2, 18, 14, true))
	th.set_stylebox("disabled", "Button", chunky(Color("c9d1de"), 18, 14))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", TEXT)
	th.set_color("font_pressed_color", "Button", TEXT)
	th.set_color("font_focus_color", "Button", TEXT)
	th.set_color("font_disabled_color", "Button", Color(TEXT, 0.45))
	th.set_font("font", "Button", font_bold)
	var track := box(Color(0, 0, 0, 0), 4, 0)
	var grab := box(Color(0.11, 0.16, 0.3, 0.18), 4, 0)
	for k in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", k, track)
		th.set_stylebox("grabber", k, grab)
		th.set_stylebox("grabber_highlight", k, grab)
		th.set_stylebox("grabber_pressed", k, grab)
	th.set_stylebox("slider", "HSlider", _slider_box(Color("c6d3ea")))
	th.set_stylebox("grabber_area", "HSlider", _slider_box(ACCENT))
	th.set_stylebox("grabber_area_highlight", "HSlider", _slider_box(ACCENT))
	th.set_icon("grabber", "HSlider", _circle_tex(36, ACCENT))
	th.set_icon("grabber_highlight", "HSlider", _circle_tex(36, ACCENT))
	return th


static func _slider_box(c: Color) -> StyleBoxFlat:
	var s := box(c, 6, 0)
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


static func _circle_tex(sz: int, c: Color) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var d := Vector2(x + 0.5 - sz / 2.0, y + 0.5 - sz / 2.0).length()
			var a := clampf(sz / 2.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- text & icons

static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + "$" + s + out


static func label(text: String, sz := 24, color := TEXT, wrap := false, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func title(text: String, sz := 30, color := TEXT) -> Label:
	load_fonts()
	return label(text, sz, color, false, font_title)


static func icon(name: String, color := TEXT, sz := 32) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Icons.tex(name, int(sz * 2))
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(sz, sz)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ---------------------------------------------------------------- buttons

## Button with optional icon, solid colour and a springy press animation.
static func button(text: String, cb: Callable, color := Color(0, 0, 0, 0), min_h := 64, font := 24, icon_name := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = min_h
	b.add_theme_font_size_override("font_size", font)
	b.focus_mode = Control.FOCUS_NONE
	if color.a > 0.0:
		color_button(b, color)
	if icon_name != "":
		b.icon = Icons.tex(icon_name, int(font * 2.6))
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", int(font * 1.3))
		b.add_theme_constant_override("h_separation", 10)
		var ic := ink(color) if color.a > 0.0 else TEXT
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, ic)
		b.add_theme_color_override("icon_disabled_color", Color(ic, 0.45))
		if text == "":
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if cb.is_valid():
		b.pressed.connect(func():
			Sfx.play("click")
			cb.call())
	_springy(b)
	return b


static func _springy(b: Control) -> void:
	b.button_down.connect(func():
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(0.97, 0.97), 0.06))
	b.button_up.connect(func():
		b.pivot_offset = b.size * 0.5
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT))


static func primary(text: String, cb: Callable, min_h := 76, icon_name := "") -> Button:
	load_fonts()
	var b := button(text, cb, GREEN, min_h, 26, icon_name)
	return b


static func cjk() -> bool:
	return TranslationServer.get_locale().substr(0, 2) in ["zh", "ja", "ko"]


static func is_light(c: Color) -> bool:
	return c.get_luminance() > 0.6


static func color_button(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", chunky(color, 18, 14))
	b.add_theme_stylebox_override("hover", chunky(color, 18, 14))
	b.add_theme_stylebox_override("pressed", chunky(color, 18, 14, true))
	b.add_theme_stylebox_override("disabled", chunky(color.lerp(Color("c9d1de"), 0.65), 18, 14))
	var fc := ink(color)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(fc, 0.55))
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(k, fc)


static func icon_button(icon_name: String, cb: Callable, color := CARD2, sz := 60, icol := Color(0, 0, 0, 0)) -> Button:
	var b := button("", cb, color, sz, 22, icon_name)
	b.custom_minimum_size = Vector2(sz, sz)
	b.add_theme_constant_override("icon_max_width", int(sz * 0.46))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if icol.a > 0.0:
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, icol)
	return b


# ---------------------------------------------------------------- containers

static func card(color := CARD, pad := 18, radius := 22) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", shadow_box(color, radius, pad, 4))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## Card with a coloured title ribbon; returns [card, content vbox].
static func ribbon_card(title_text: String, color: Color, icon_name := "") -> Array:
	var p := card(CARD, 0, 24)
	var outer := vbox(0)
	p.add_child(outer)
	var rib := PanelContainer.new()
	var sb := box(color, 24, 16)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	rib.add_theme_stylebox_override("panel", sb)
	outer.add_child(rib)
	var h := hbox(10)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	rib.add_child(h)
	if icon_name != "":
		h.add_child(icon(icon_name, ON_DARK, 34))
	h.add_child(title(title_text, 30, ON_DARK))
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 20)
	outer.add_child(m)
	var v := vbox(12)
	m.add_child(v)
	return [p, v]


static func sunburst(sz: float, color: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var mid := c.size * 0.5
		for k in 12:
			var a := k * TAU / 12.0
			c.draw_colored_polygon(PackedVector2Array([mid, mid + Vector2(cos(a), sin(a)) * sz * 0.5,
				mid + Vector2(cos(a + 0.26), sin(a + 0.26)) * sz * 0.5]), color))
	return c


static func hero_icon(icon_name: String, color: Color, sz := 150) -> Control:
	var c := CenterContainer.new()
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", box(Color(color, 0.14), sz, 0))
	disc.custom_minimum_size = Vector2(sz, sz)
	disc.add_child(icon(icon_name, color, int(sz * 0.55)))
	c.add_child(disc)
	return c


static func glow_card(c1: Color, c2: Color, pad := 18, radius := 22) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", grad_box(c1, c2, radius, pad))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


static func vbox(sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v


static func hbox(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s


static func hscroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


static func bar(value: float, color := ACCENT, h := 12) -> ProgressBar:
	var p := ProgressBar.new()
	p.min_value = 0.0
	p.max_value = 1.0
	p.step = 0.001
	p.value = value
	p.show_percentage = false
	p.custom_minimum_size.y = h
	p.add_theme_stylebox_override("background", box(Color(0.11, 0.16, 0.3, 0.1), h / 2, 0))
	p.add_theme_stylebox_override("fill", box(color, h / 2, 0))
	return p


## Readable text colour on top of a fill.
static func ink(c: Color) -> Color:
	return TEXT if is_light(c) else Color.WHITE


static func badge(text: String, color: Color, sz := 18, icon_name := "") -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(Color(color, 0.15), 12, 0)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := hbox(6)
	p.add_child(h)
	if icon_name != "":
		h.add_child(icon(icon_name, color.darkened(0.15), sz))
	h.add_child(label(text, sz, color.darkened(0.25), false, font_bold))
	return p


static func avatar(name: String, color: Color, sz := 56) -> Control:
	load_fonts()
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var letter := name.substr(0, 1).to_upper()
	c.draw.connect(func():
		var mid := Vector2(sz, sz) * 0.5
		c.draw_circle(mid, sz * 0.5, color)
		c.draw_circle(mid + Vector2(0, -sz * 0.08), sz * 0.2, Color(1, 1, 1, 0.14))
		var fs := int(sz * 0.46)
		var w := font_title.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(font_title, Vector2((sz - w) * 0.5, sz * 0.5 + fs * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE))
	return c


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func cond_color(c: int) -> Color:
	if c >= 70:
		return GREEN
	return WARN if c >= 40 else DANGER


static func pop_in(c: Control, delay := 0.0) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.85, 0.85)
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	c.resized.connect(func(): c.pivot_offset = c.size * 0.5)


## Header card for full-screen minigames; returns the vbox to fill.
static func mg_header(parent: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	var sb := shadow_box(CARD, 24, 18, 4)
	card.add_theme_stylebox_override("panel", sb)
	card.set_anchors_preset(Control.PRESET_TOP_WIDE)
	card.offset_left = 14
	card.offset_right = -14
	card.offset_top = 14
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(card)
	var v := vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	return v


## A one-shot elastic "boing" used when a value changes or a reward lands.
static func bump(c: Control, amount := 0.15) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * (1.0 + amount), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- parts

static func cat_name(cat: String) -> String:
	return TranslationServer.translate("CAT_" + cat.to_upper())


## Picture of a part: its rendered thumbnail when the model set provides one, otherwise the category icon.
static func thumb(id: String, sz := 96) -> Control:
	var p: Dictionary = Data.parts.get(id, {})
	var cat: String = p.get("cat", "case")
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", box(Color(CAT_COLORS[cat], 0.13), 16, 4))
	disc.custom_minimum_size = Vector2(sz, sz)
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := ""
	if ResourceLoader.exists("res://scripts/part_models.gd"):
		path = str(load("res://scripts/part_models.gd").call("thumb", id))
	if path != "" and ResourceLoader.exists(path):
		var r := TextureRect.new()
		r.texture = load(path)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		disc.add_child(r)
	else:
		disc.add_child(icon(CAT_ICONS[cat], CAT_COLORS[cat], int(sz * 0.55)))
	return disc


## One line about a part's condition: wear, dirt, known fault, repair history.
static func inst_status(inst: Dictionary) -> String:
	var parts := [TranslationServer.translate("COND") + " %d%%" % int(inst.get("c", 100))]
	if float(inst.get("d", 0.0)) > 0.3:
		parts.append(TranslationServer.translate("DIRTY"))
	if inst.get("k", false):
		var f: String = inst.get("f", "")
		if inst.get("b", false) and f != "":
			parts.append(TranslationServer.translate("FAULT_" + f.to_upper()))
		else:
			parts.append(TranslationServer.translate("BROKEN") if inst.get("b", false) else TranslationServer.translate("TESTED_OK"))
	elif inst.get("sus", false):
		parts.append(TranslationServer.translate("SUSPECT"))
	if inst.get("rep_seen", false):
		parts.append(TranslationServer.translate("WAS_REPAIRED"))
	if inst.get("fresh", false):
		parts.append(TranslationServer.translate("SERVICED_TAG"))
	return " · ".join(parts)


## Warranty seal state of a GPU / PSU after a look.
static func seal_badge(inst: Dictionary) -> Control:
	var ok := int(inst.get("s", -1)) == 1
	return badge(TranslationServer.translate("SEAL_OK") if ok else TranslationServer.translate("SEAL_BROKEN"),
		GREEN if ok else WARN, 15, "shield-check" if ok else "shield-off")
