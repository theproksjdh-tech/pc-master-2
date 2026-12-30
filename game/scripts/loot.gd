extends Control
## Opening a box of old hardware: knock on it, it bursts open and the parts fly out as cards of their rarity.

signal done(result)

const NEED := 3

var main: Node
var kind := "common"
var items: Array = []

var _box: TextureRect
var _hint: Label
var _grid: GridContainer
var _total: Label
var _take: Button
var _taps := 0
var _open := false
var _t := 0.0
var _kick := 0.0
var _glow := 0.35
var _bits: Array = []


static func picture(k: String, sz: float, opened := false) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load("res://art/boxes/%s%s.webp" % [k, "_open" if opened else ""])
	r.custom_minimum_size = Vector2(sz, sz)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UI.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 24
	v.offset_right = -24
	v.offset_top = 60
	v.offset_bottom = -36
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var t := UI.label(tr("BOX_" + kind.to_upper()), 34, UI.TEXT, true, UI.font_title)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_box = picture(kind, 600)
	v.add_child(_box)
	_hint = UI.label(tr("TAP_TO_OPEN"), 25, UI.MUTED, true, UI.font_bold)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.visible = false
	v.add_child(_grid)
	_total = UI.label(" ", 25, UI.MONEY, true, UI.font_bold)
	_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_total.visible = false
	v.add_child(_total)
	_take = UI.button(tr("TAKE_ALL"), func(): done.emit(items), UI.GREEN, 96, 26, "package-open")
	_take.add_to_group("tut:take_all")
	_take.visible = false
	v.add_child(_take)


func _process(d: float) -> void:
	_t += d
	_kick = move_toward(_kick, 0.0, d * 2.4)
	_glow = move_toward(_glow, 0.35 if not _open else 0.8, d * 0.8)
	if not _open:
		_box.pivot_offset = _box.size * Vector2(0.5, 0.8)
		_box.rotation = sin(_t * 34.0) * 0.07 * _kick + (sin(_t * 17.0) * 0.02 if fmod(_t, 1.6) < 0.35 else 0.0)
		_box.scale = Vector2(1.0 + 0.07 * _kick, 1.0 - 0.07 * _kick)
	for b in _bits:
		b.v.y += 1100.0 * d
		b.p += b.v * d
		b.a -= d * 1.1
	_bits = _bits.filter(func(b): return b.a > 0.0)
	queue_redraw()


## Soft light of the box's colour behind it, slow rays and flying scraps.
func _draw() -> void:
	var c := _box.global_position - global_position + _box.size * 0.5 if _box.visible else Vector2(size.x * 0.5, size.y * 0.42)
	var col: Color = Data.BOXES[kind].color
	for i in 14:
		draw_circle(c, 420.0 - i * 26.0, Color(col, 0.022 * (0.6 + _glow)))
	for i in 12:
		var a := TAU * i / 12.0 + _t * 0.12
		var w := 0.11
		draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a - w) * 760.0, c + Vector2.from_angle(a + w) * 760.0]), Color(col, 0.07 * _glow))
	for b in _bits:
		draw_set_transform(b.p, b.r + _t * 5.0)
		draw_rect(Rect2(-b.s, -b.s * 0.5, b.s * 2.0, b.s), Color(b.c, clampf(b.a, 0.0, 1.0)))
	draw_set_transform(Vector2.ZERO)


func _gui_input(e: InputEvent) -> void:
	if _open or not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	_taps += 1
	_kick = 1.0
	_glow = 0.35 + 0.25 * _taps
	Sfx.play("snap")
	_burst(6)
	if _taps >= NEED:
		_unpack()


func _burst(n: int) -> void:
	var c := _box.global_position - global_position + _box.size * Vector2(0.5, 0.45)
	var pal: Array = {"common": [Color("c69a6b"), Color("a67a4d")], "rare": [Color("b98a55"), Color("8a6238")]}.get(kind, [Color("b48cff"), Color("e8e8ec")])
	for i in n:
		_bits.append({"p": c + Vector2(randf_range(-130, 130), randf_range(-60, 40)), "v": Vector2(randf_range(-420, 420), randf_range(-760, -260)),
			"r": randf() * TAU, "s": randf_range(5, 13), "c": pal[i % 2], "a": randf_range(0.8, 1.4)})


func _unpack() -> void:
	_open = true
	items = Game.open_box(kind)
	_hint.visible = false
	_box.texture = load("res://art/boxes/%s_open.webp" % kind)
	_box.rotation = 0.0
	_box.scale = Vector2(1.16, 1.16)
	_glow = 2.0
	_burst(34)
	Sfx.play("win")
	var tw := create_tween()
	tw.tween_property(_box, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_box, "custom_minimum_size", Vector2(300, 300), 0.3).set_trans(Tween.TRANS_CUBIC)
	tw.tween_callback(func(): _grid.visible = true)
	var sum := 0
	for it in items:
		var inst: Dictionary = it
		sum += Game.value(inst)
		var r := Game.rarity(str(inst.id))
		var c := _card(inst, r)
		c.modulate.a = 0.0
		_grid.add_child(c)
		tw.tween_callback(func(): _show_card(c, r))
		tw.tween_interval(0.35 if r < 2 else 0.75)
	tw.tween_callback(func():
		_total.text = tr("LOOT_VALUE").format({"price": UI.money(sum)})
		_total.visible = true
		_take.visible = true)


func _show_card(c: Control, r: int) -> void:
	c.pivot_offset = c.size * 0.5
	c.modulate.a = 1.0
	c.scale = Vector2(0.0, 1.15)
	Sfx.play("coin" if r >= 2 else "snap")
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if r >= 3 and main:
		BasePanel.Kit.confetti(main, main.size * Vector2(0.5, 0.4))


func _card(inst: Dictionary, r: int) -> Control:
	var col: Color = Data.RARITY_COLORS[r]
	var c := PanelContainer.new()
	var sb := UI.box(UI.CARD, 20, 10)
	sb.border_color = col
	sb.set_border_width_all(3)
	c.add_theme_stylebox_override("panel", sb)
	c.custom_minimum_size = Vector2(212, 250)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UI.vbox(5)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(v)
	var rl := UI.label(tr("RARITY_%d" % r), 17, col.lightened(0.25), false, UI.font_bold)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(rl)
	var th := UI.thumb(str(inst.id), 116)
	th.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(th)
	var n := UI.label(Data.short_name(str(inst.id)), 17, UI.TEXT, true, UI.font_bold)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n.max_lines_visible = 2
	v.add_child(n)
	var p := UI.label("≈ " + UI.money(Game.value(inst)), 19, UI.MONEY, false, UI.font_bold)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(p)
	return c
