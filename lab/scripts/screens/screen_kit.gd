extends RefCounted
## Shared parts of the full-screen menus (handbook, clients, achievements, team): header with a back
## button, tappable cards that survive scrolling, view transitions, a bottom sheet, confetti and the
## Android back gesture. Preload it (`const Kit := preload(".../screen_kit.gd")`); it has no class_name on
## purpose, so merging these screens into the game cannot clash with another global name.

const M := 14

# ---------------------------------------------------------------- content

## Text of the current language from a {"ru": .., "en": .., ...} map, falling back to English.
static func pick(map: Variant) -> String:
	if map is Dictionary:
		var loc := TranslationServer.get_locale()
		for k in [loc, loc.substr(0, 2), "en", "ru"]:
			var v: Variant = map.get(k)
			if v is String and v != "":
				return v
		return ""
	return "" if map == null else str(map)


static func pick_list(map: Variant) -> Array:
	if map is Dictionary:
		var loc := TranslationServer.get_locale()
		for k in [loc, loc.substr(0, 2), "en", "ru"]:
			var v: Variant = map.get(k)
			if v is Array and not v.is_empty():
				return v
	return []


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


static func color_of(hex: Variant, fallback: Color) -> Color:
	var s := str(hex)
	return Color.html(s) if s != "" and Color.html_is_valid(s) else fallback


static func icon_or(name: Variant, fallback: String) -> String:
	var s := str(name)
	return s if Icons.has(s) else fallback


## The colour darkened until white text on it reads well. Orange and yellow also drift towards red while
## darkening, so they stay warm instead of turning brown.
static func deep(c: Color, max_lum := 0.5) -> Color:
	var out := c
	var warm := c.h > 0.04 and c.h < 0.2
	var n := 0
	while out.get_luminance() > max_lum and n < 14:
		var hue := maxf(0.02, out.h - 0.008) if warm else out.h
		out = Color.from_hsv(hue, minf(1.0, out.s + 0.04), out.v * 0.95, out.a)
		n += 1
	return out


# ---------------------------------------------------------------- screen frame

static func setup(screen: Control) -> void:
	UI.load_fonts()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bg)


## While the screen is open the Android back gesture is ours (not "quit the app"). Restored on exit.
static func hold_back(screen: Control) -> void:
	var tree := screen.get_tree()
	var before := tree.quit_on_go_back
	tree.quit_on_go_back = false
	screen.tree_exiting.connect(func(): tree.quit_on_go_back = before, CONNECT_ONE_SHOT)


## False when something else (a dialog, a minigame) was opened over this screen.
static func is_top(screen: Control, main: Variant) -> bool:
	if not (main is Object) or not is_instance_valid(main) or not ("overlay" in main):
		return true
	var layer: Variant = main.get("overlay")
	var root := screen.get_parent()
	if not (layer is Node) or root == null or root.get_parent() != layer:
		return true
	for i in range(root.get_index() + 1, layer.get_child_count()):
		if not layer.get_child(i).is_queued_for_deletion():
			return false
	return true


## Shrinks a one-line title until it fits `width` (then lets it wrap).
static func fit(l: Label, font: Font, sz: int, min_sz: int, width: float) -> void:
	var s := sz
	while s > min_sz and font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > width:
		s -= 1
	l.add_theme_font_size_override("font_size", s)


## Header card: [back] title / subtitle ... [right box]. Returns a dictionary with the nodes.
static func header(c1: Color, c2: Color, on_back: Callable) -> Dictionary:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", M)
	m.add_theme_constant_override("margin_right", M)
	m.add_theme_constant_override("margin_top", M)
	var card := UI.glow_card(c1, c2, 14, 26)
	m.add_child(card)
	var h := UI.hbox(14)
	card.add_child(h)
	var back := UI.icon_button("arrow-left", on_back, UI.CARD, 80, UI.TEXT)
	h.add_child(back)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var t := UI.title("", 30, UI.ON_DARK)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var s := UI.label("", 18, Color(1, 1, 1, 0.92), true)
	v.add_child(s)
	var right := UI.vbox(4)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(right)
	return {"node": m, "card": card, "title": t, "sub": s, "right": right, "back": back}


static func set_header(hd: Dictionary, title: String, sub: String, right_w := 0.0) -> void:
	var t: Label = hd.title
	t.text = title
	# 720 wide screen - margins - card padding - back button - gaps - right box
	var room := 720.0 - M * 2 - 28.0 - 80.0 - 14.0 - (right_w + 14.0 if right_w > 0.0 else 0.0) - 4.0
	fit(t, UI.font_title, 30, 22, room)
	var s: Label = hd.sub
	s.text = sub
	s.visible = sub != ""


static func paint_header(hd: Dictionary, c1: Color, c2: Color) -> void:
	var card: PanelContainer = hd.card
	card.add_theme_stylebox_override("panel", UI.grad_box(c1, c2, 26, 14))


## A scrolling page: returns [ScrollContainer, VBoxContainer]. Side margins are inside the scroll, so card
## shadows are not clipped, and a small deadzone keeps finger jitter from cancelling taps.
static func page(bottom := 28, sep := 14) -> Array:
	var sc := UI.scroll()
	sc.scroll_deadzone = 24
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", M)
	m.add_theme_constant_override("margin_right", M)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", bottom)
	sc.add_child(m)
	var v := UI.vbox(sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(v)
	return [sc, v]


## Replaces the view inside `holder` with a short slide (dir 1 forward, -1 back, 0 instant).
## The slide moves offset_left/right only: tweening `position` would freeze a not-yet-laid-out height.
static func swap(holder: Control, view: Control, dir: int) -> void:
	var old := holder.get_children()
	holder.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for o in old:
		if o.is_queued_for_deletion():
			continue
		o.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if dir == 0:
			o.queue_free()
		else:
			var out: Tween = o.create_tween().set_parallel(true)
			out.tween_property(o, "modulate:a", 0.0, 0.12)
			out.tween_property(o, "offset_left", o.offset_left - dir * 60.0, 0.14)
			out.tween_property(o, "offset_right", o.offset_right - dir * 60.0, 0.14)
			out.chain().tween_callback(o.queue_free)
	if dir != 0:
		view.modulate.a = 0.0
		view.offset_left = dir * 90.0
		view.offset_right = dir * 90.0
		var tw := view.create_tween().set_parallel(true)
		tw.tween_property(view, "modulate:a", 1.0, 0.16)
		tw.tween_property(view, "offset_left", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(view, "offset_right", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- small widgets

## Icon on a tinted rounded square.
static func disc(icon_name: String, color: Color, sz := 76, strength := 0.16) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Color(color, strength), int(sz * 0.28), 0))
	p.custom_minimum_size = Vector2(sz, sz)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(UI.icon(icon_name, color.darkened(0.12), int(sz * 0.55)))
	return p


## A row of `of` stars, the first `n` lit.
static func stars(n: int, sz := 26, of := 3, off := Color(0.11, 0.16, 0.3, 0.17)) -> HBoxContainer:
	var h := UI.hbox(maxi(2, sz / 9))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in of:
		h.add_child(UI.icon("star-fill", UI.GOLD if i < n else off, sz))
	return h


static func set_stars(row: HBoxContainer, n: int, off := Color(0.11, 0.16, 0.3, 0.17)) -> void:
	for i in row.get_child_count():
		(row.get_child(i) as CanvasItem).modulate = UI.GOLD if i < n else off


## Solid pill with an icon; used on coloured headers and result screens.
static func pill(text: String, icon_name: String, bg: Color, fg: Color, sz := 20) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UI.box(bg, 40, 0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var h := UI.hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	if icon_name != "":
		h.add_child(UI.icon(icon_name, fg, sz + 2))
	var l := UI.label(text, sz, fg, false, UI.font_bold)
	h.add_child(l)
	p.set_meta("label", l)
	return p


## Wrapped text limited to `lines` lines with an ellipsis. (A trimming autowrap Label reports a minimum
## height of 1 px, so the height has to be set from the real line count once the width is known.)
static func clamp_lines(l: Label, lines: int) -> Label:
	l.max_lines_visible = lines
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.resized.connect(func():
		var n := mini(l.get_line_count(), lines)
		if n > 0:
			var h := n * l.get_line_height() + (n - 1) * l.get_theme_constant("line_spacing")
			if absf(l.custom_minimum_size.y - h) > 0.5:
				l.custom_minimum_size.y = h)
	l.custom_minimum_size.y = l.get_theme_font_size("font_size") * 1.35
	return l


static func section(text: String, sz := 24) -> Label:
	var l := UI.title(text, sz, UI.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func empty_state(icon_name: String, color: Color, title_text: String, text: String) -> Control:
	var c := UI.card(UI.CARD, 26, 26)
	var v := UI.vbox(12)
	c.add_child(v)
	v.add_child(UI.hero_icon(icon_name, color, 130))
	var t := UI.title(title_text, 28)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if text != "":
		var l := UI.label(text, 20, UI.MUTED, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	return c


## Text that rises and fades: "+1", "+5 min".
static func float_text(parent: Control, pos: Vector2, text: String, color: Color, sz := 34) -> void:
	var l := UI.label(text, sz, color, false, UI.font_title)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.z_index = 5
	parent.add_child(l)
	var half := UI.font_title.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * 0.5
	l.position = pos - Vector2(half, 0)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", pos.y - 96.0, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.55)
	tw.chain().tween_callback(l.queue_free)


static func confetti(parent: Control, origin: Vector2, count := 110, power := 1.0) -> void:
	var c := Confetti.new()
	parent.add_child(c)
	c.burst(origin, count, power)


# ---------------------------------------------------------------- bottom sheet

## A sheet sliding up from the bottom over a dimmed screen. Returns {"root", "box", "closable", "open"}.
static func sheet(screen: Control, closable := true) -> Dictionary:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.09, 0.18, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var slider := Control.new()
	slider.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(slider)
	var panel := PanelContainer.new()
	var sb := UI.box(UI.PANEL, 34, 22)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	slider.add_child(panel)
	var v := UI.vbox(12)
	panel.add_child(v)
	var s := {"root": root, "box": v, "panel": panel, "dim": dim, "slider": slider, "closable": closable, "open": true}
	dim.gui_input.connect(func(e: InputEvent):
		if s.closable and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			close_sheet(s))
	dim.modulate.a = 0.0
	slider.position.y = 520.0
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(dim, "modulate:a", 1.0, 0.2)
	tw.tween_property(slider, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Sfx.play("open")
	return s


static func close_sheet(s: Dictionary) -> void:
	if s.is_empty() or not s.open or not is_instance_valid(s.root):
		return
	s.open = false
	var root: Control = s.root
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(s.dim as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	(s.panel as Control).process_mode = Node.PROCESS_MODE_DISABLED
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(s.dim, "modulate:a", 0.0, 0.18)
	tw.tween_property(s.slider, "position:y", 620.0, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)


static func sheet_open(s: Dictionary) -> bool:
	return not s.is_empty() and s.open and is_instance_valid(s.root)


# ---------------------------------------------------------------- nodes

## A card that behaves like a button: press squashes it, release inside taps; dragging (a list scroll)
## cancels. MOUSE_FILTER_PASS so a ScrollContainer above still gets the drag.
class TapCard extends PanelContainer:
	signal tapped
	const SLOP := 24.0
	var sound := "click"
	var disabled := false
	var _press := false
	var _at := Vector2.ZERO
	var _tw: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(e: InputEvent) -> void:
		if disabled:
			return
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press = true
				_at = e.global_position
				_squash(0.975, 0.07)
			elif _press:
				_press = false
				_squash(1.0, 0.25)
				if Rect2(Vector2.ZERO, size).has_point(e.position) and e.global_position.distance_to(_at) < SLOP:
					if sound != "":
						Sfx.play(sound)
					tapped.emit()
		elif e is InputEventMouseMotion and _press and e.global_position.distance_to(_at) >= SLOP:
			_press = false
			_squash(1.0, 0.15)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SCROLL_BEGIN and _press:
			_press = false
			_squash(1.0, 0.15)

	func _squash(s: float, t: float) -> void:
		if not is_inside_tree():
			return
		pivot_offset = size * 0.5
		if _tw:
			_tw.kill()
		_tw = create_tween()
		_tw.tween_property(self, "scale", Vector2(s, s), t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


class Confetti extends Control:
	var _bits: Array = []
	var _rng := RandomNumberGenerator.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		z_index = 10
		_rng.randomize()

	func burst(origin: Vector2, count := 110, power := 1.0) -> void:
		var cols := [UI.ACCENT, UI.GREEN, UI.GOLD, UI.DANGER, UI.PURPLE, UI.ACCENT2]
		for i in count:
			var a := _rng.randf_range(-PI * 0.96, -PI * 0.04)
			var sp := _rng.randf_range(300.0, 1050.0) * power
			_bits.append({"p": origin, "v": Vector2(cos(a), sin(a)) * sp, "r": _rng.randf() * TAU,
				"w": _rng.randf_range(-9.0, 9.0), "c": cols[_rng.randi() % cols.size()],
				"s": Vector2(_rng.randf_range(11.0, 19.0), _rng.randf_range(7.0, 11.0)), "t": 0.0,
				"life": _rng.randf_range(1.3, 2.3), "f": _rng.randf() * TAU})
		queue_redraw()

	func _process(d: float) -> void:
		if _bits.is_empty():
			return
		var drag := pow(0.3, d)
		var alive: Array = []
		for bit in _bits:
			var vel: Vector2 = bit.v
			vel = vel * drag + Vector2(0, 950.0 * d)
			var pos: Vector2 = bit.p
			pos += vel * d + Vector2(sin(float(bit.t) * 6.0 + float(bit.f)) * 40.0 * d, 0)
			bit.v = vel
			bit.p = pos
			bit.r = float(bit.r) + float(bit.w) * d
			bit.t = float(bit.t) + d
			if float(bit.t) < float(bit.life) and pos.y < size.y + 40.0:
				alive.append(bit)
		_bits = alive
		queue_redraw()
		if _bits.is_empty():
			queue_free()

	func _draw() -> void:
		for bit in _bits:
			var a := clampf((float(bit.life) - float(bit.t)) / 0.4, 0.0, 1.0)
			var flip := maxf(absf(cos(float(bit.t) * 8.0 + float(bit.f))), 0.15)
			var sz: Vector2 = bit.s
			var col: Color = bit.c
			draw_set_transform(bit.p, bit.r, Vector2(1.0, flip))
			draw_rect(Rect2(-sz * 0.5, sz), Color(col, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
