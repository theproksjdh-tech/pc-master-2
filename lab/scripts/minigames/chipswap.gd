extends Control
## Replacing a dead GPU core with a donor chip, the BGA rework way:
## bottom preheater to 150 °C → hot air on the chip until the solder melts (217–245 °C, never past 260) →
## lift it with the vacuum pen while the solder is still liquid → wick the old solder off the pads →
## reball the donor chip through a stencil → melt the new balls → place it on the footprint with the
## pin-1 key matching → reflow it down until it settles.

signal done(ok: bool)

const Board := preload("res://scripts/pcb.gd")
const STEPS := ["preheat", "desolder", "lift", "clean", "reball", "melt_balls", "place", "solder"]
const MELT := 217.0
const HOT := 245.0
const BURN := 265.0
const FOOT := Vector2(270, 300)
const START := Vector2(55, 150)

var mode := "chip"
var inst: Dictionary = {}
var points := 5

var _si := 0
var _t := 0.0
var _down := false
var _pos := Vector2.ZERO
var _prev := Vector2.ZERO
var _mistakes := 0
var _notes: Array = []
var _finished := false
var _check_t := -1.0
var _area := Rect2()
var _board: Control
var _over: Control
var _step: Label
var _lbl: Label
var _tools: HBoxContainer
var _btn: Button
var _rng := RandomNumberGenerator.new()

var _base := 25.0         # board temperature from the bottom heater
var _temp := 25.0         # temperature at the chip
var _melt := 0.0          # how long the solder has been liquid
var _burn_cd := 0.0
var _chip_pos := FOOT     # chip centre in board space
var _chip_rot := 0        # quarter turns; 0 = key in the right corner
var _chip_on := true      # chip drawn on the board
var _chip_new := false    # it is the donor chip
var _lift := 0.0
var _blobs: Array = []    # leftover solder on the pads {bp, a}
var _balls: Array = []    # stencil holes {p (0..1), on}
var _shiny := 0.0
var _drag_chip := false
var _sink := 0.0
var _bubbles := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.seed = int(inst.get("u", 9)) * 13 + 7
	_board = Board.new()
	_board.show_fan = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_board)
	_board.setup("gpu", "", int(inst.get("u", 9)) * 7919 + 13, "", "", false)
	_board.defects = []
	for e in _board.els:
		if e.t == "die":
			e["hide"] = true
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	var top := UI.mg_header(self)
	var th := UI.hbox(10)
	top.add_child(th)
	var tl := UI.title(tr("CS_TITLE"), 26)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(tl)
	_lbl = UI.label("", 19, UI.MUTED, false, UI.font_bold)
	th.add_child(_lbl)
	_step = UI.label("", 19, UI.TEXT, true, UI.font_bold)
	top.add_child(_step)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 26, 12, 4))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_bottom = -14
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	var bv := UI.vbox(8)
	bar.add_child(bv)
	_tools = UI.hbox(6)
	bv.add_child(_tools)
	_btn = UI.primary(tr("DONE"), _check, 64, "check")
	_btn.disabled = true
	bv.add_child(_btn)
	for y in 12:
		for x in 12:
			_balls.append({"p": Vector2((x + 0.5) / 12.0, (y + 0.5) / 12.0), "on": false})


func _layout() -> void:
	_area = Rect2(10, 205, size.x - 90, size.y - 205 - 200)
	var s := minf(_area.size.x / 380.0, _area.size.y / 460.0)
	_board.xf = Transform2D(0.0, Vector2(s, s), 0.0, _area.get_center() - FOOT * s)
	_board.queue_redraw()
	_enter()


func _sc() -> float:
	return _board.xf.get_scale().x


func _sp(bp: Vector2) -> Vector2:
	return _board.xf * bp


func _bp(sp: Vector2) -> Vector2:
	return _board.xf.affine_inverse() * sp


func _stage() -> String:
	return STEPS[_si] if _si < STEPS.size() else "done"


func _enter() -> void:
	UI.clear(_tools)
	_step.remove_theme_color_override("font_color")
	var st := _stage()
	_step.text = tr("CS_" + st.to_upper())
	_lbl.text = "%d / %d" % [mini(_si + 1, STEPS.size()), STEPS.size()]
	_melt = 0.0
	match st:
		"clean":
			for k in 26:
				_blobs.append({"bp": FOOT + Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-70, 70)), "a": 1.0})
		"place":
			_chip_on = true
			_chip_new = true
			_lift = 0.0
			_chip_pos = FOOT + START
			_chip_rot = 1 + _rng.randi() % 3
			var rb := UI.button(tr("CS_ROTATE"), func():
				_chip_rot = (_chip_rot + 1) % 4
				Sfx.play("click"), UI.CARD2, 56, 18, "rotate-ccw")
			rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_tools.add_child(rb)
		"done":
			_btn.disabled = false
			Sfx.play("win")
			UI.bump(_btn)
	_tools.visible = _tools.get_child_count() > 0


func _advance() -> void:
	_si += 1
	Sfx.play("snap")
	_enter()


func _warn(key: String, n := 1) -> void:
	_step.text = tr(key)
	_step.add_theme_color_override("font_color", UI.DANGER if n > 1 else UI.WARN)
	_mistakes += n
	Sfx.play("bad")
	Sfx.vibrate(90)


func _heating() -> bool:
	return _stage() in ["desolder", "lift", "melt_balls", "solder"] and _down and not _drag_chip


# ---------------------------------------------------------------- input

func _gui_input(e: InputEvent) -> void:
	if _finished or _area.size == Vector2.ZERO:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_down = e.pressed
		_pos = e.position
		_prev = e.position
		if _down:
			_press(e.position)
		else:
			_release()
	elif e is InputEventMouseMotion and _down:
		_prev = _pos
		_pos = e.position
		_drag()


func _press(p: Vector2) -> void:
	match _stage():
		"lift":
			if _sp(_chip_pos).distance_to(p) < 88.0 * _sc():
				if _temp >= MELT:
					Sfx.play("pop")
				else:
					# the solder had already set: the chip tears the pads off with it
					_warn("CS_PADS_TORN", 2)
					_notes.append("CS_NOTE_PADS")
				_lift = 0.01
				_drag_chip = true
		"place":
			if _sp(_chip_pos).distance_to(p) < 90.0 * _sc():
				_drag_chip = true


func _drag() -> void:
	match _stage():
		"lift":
			if _drag_chip:
				_lift = clampf(_lift + (_prev.y - _pos.y) / 240.0, 0.01, 1.0)
		"place":
			if _drag_chip:
				_chip_pos += (_pos - _prev) / _sc()
		"clean":
			var a := _bp(_prev)
			var b := _bp(_pos)
			var hit := false
			for d in _blobs:
				if d.a > 0.0 and _seg_dist(d.bp, a, b) < 14.0:
					d.a = maxf(0.0, d.a - 0.2)
					hit = true
			if hit and int(_t * 7.0) != int((_t - 0.016) * 7.0):
				Sfx.play_pitch("hiss", 1.8)
			if _blobs.all(func(d): return d.a <= 0.0):
				_advance()
		"reball":
			var r := _reball_rect()
			var hit2 := false
			for bl in _balls:
				if bl.on:
					continue
				var bp: Vector2 = r.position + bl.p * r.size
				if _seg_dist(bp, _prev, _pos) < 34.0:
					bl.on = true
					hit2 = true
			if hit2 and int(_t * 10.0) != int((_t - 0.016) * 10.0):
				Sfx.play_pitch("click", randf_range(1.3, 1.7))
			if _balls.all(func(x): return x.on):
				_advance()


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _release() -> void:
	match _stage():
		"lift":
			if _drag_chip:
				_drag_chip = false
				if _lift >= 0.6:
					_chip_on = false
					_lift = 0.0
					_advance()
				else:
					_lift = 0.0
		"place":
			if _drag_chip:
				_drag_chip = false
				if _chip_pos.distance_to(FOOT) < 34.0:
					if _chip_rot == 0:
						_chip_pos = FOOT
						Sfx.play("snap")
						_advance()
					else:
						# the pin-1 key doesn't match the mark on the board
						_warn("CS_KEY_WRONG")
						_chip_pos = FOOT + START


func _rot_ok() -> bool:
	return _chip_rot == 0


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_t += delta
	if _area.size == Vector2.ZERO and size.x > 0:
		_layout()
	var st := _stage()
	_burn_cd = maxf(0.0, _burn_cd - delta)
	_bubbles = maxf(0.0, _bubbles - delta * 0.3)
	if st == "preheat":
		if _down:
			_base = minf(155.0, _base + delta * 45.0)
			if int(_t * 3.0) != int((_t - delta) * 3.0):
				Sfx.play_pitch("hiss", 0.6)
		if _base >= 150.0:
			_base = 150.0
			_advance()
		_temp = _base
	elif _heating():
		var near := _sp(_chip_pos if _chip_on else FOOT).distance_to(_pos) < 120.0 * _sc() or st == "melt_balls"
		_temp = minf(320.0, _temp + delta * (38.0 if near else 14.0))
		if int(_t * 4.0) != int((_t - delta) * 4.0):
			Sfx.play_pitch("whoosh", 0.7)
	else:
		_temp = maxf(_base, _temp - delta * 9.0)
	if _temp > BURN and _burn_cd <= 0.0 and st != "preheat":
		# too hot: the board bubbles and darkens under the chip
		_burn_cd = 1.4
		_bubbles = 1.0
		_warn("CS_OVERHEAT")
		if not _notes.has("CS_NOTE_HOT"):
			_notes.append("CS_NOTE_HOT")
	if st in ["desolder", "melt_balls", "solder"] and _temp >= MELT:
		_melt += delta
		var need := 1.6 if st != "melt_balls" else 1.1
		if st == "melt_balls":
			_shiny = clampf(_melt / need, 0.0, 1.0)
		if st == "solder":
			_sink = clampf(_melt / need, 0.0, 1.0)
		if _melt >= need:
			if st == "desolder":
				_step.text = tr("CS_MOLTEN")
				_si += 1
				_lbl.text = "%d / %d" % [_si + 1, STEPS.size()]
				Sfx.play("coin")
			else:
				_advance()
	if _check_t >= 0.0:
		_check_t += delta
		if _check_t > 1.6:
			_check_t = -1.0
			done.emit(_mistakes < 3)
	_over.queue_redraw()


func _check() -> void:
	if _finished:
		return
	_finished = true
	_check_t = 0.0
	Sfx.play("power")


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0f1622"))
	if _area.size == Vector2.ZERO:
		return
	draw_rect(_area.grow(6), Color("173a58"))


func _reball_rect() -> Rect2:
	var s := minf(_area.size.x, _area.size.y) * 0.8
	return Rect2(_area.get_center() - Vector2(s, s) * 0.5, Vector2(s, s))


func _draw_over() -> void:
	if _area.size == Vector2.ZERO:
		return
	var o := _over
	var st := _stage()
	var sc := _sc()
	# the bottom heater glows under the board
	if _base > 30.0:
		o.draw_rect(_area, Color(1.0, 0.35, 0.1, clampf((_base - 30.0) / 400.0, 0.0, 0.3)))
	# footprint: pads, silkscreen corners, pin-1 triangle
	var fr := Rect2(_sp(FOOT - Vector2(88, 88)), Vector2(176, 176) * sc)
	if not _chip_on or st in ["place", "lift", "clean", "reball", "melt_balls"]:
		o.draw_rect(fr, Color(0.1, 0.1, 0.11))
		for y in 14:
			for x in 14:
				var p := fr.position + Vector2((x + 0.5) / 14.0, (y + 0.5) / 14.0) * fr.size
				o.draw_circle(p, 4.2 * sc, Color(0.85, 0.62, 0.3))
		for d in _blobs:
			if d.a > 0.0:
				o.draw_circle(_sp(d.bp), 9.0 * sc * d.a + 2, Color(0.78, 0.78, 0.8, 0.95))
				o.draw_circle(_sp(d.bp) - Vector2(2, 2), 3.0 * sc * d.a, Color(1, 1, 1, 0.8))
	for c in [fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)]:
		var dx: float = 1.0 if c.x < fr.get_center().x else -1.0
		var dy: float = 1.0 if c.y < fr.get_center().y else -1.0
		var cc: Vector2 = c + Vector2(-dx, -dy) * 8
		o.draw_line(cc, cc + Vector2(dx * 30, 0), Color(1, 1, 1, 0.8), 3)
		o.draw_line(cc, cc + Vector2(0, dy * 30), Color(1, 1, 1, 0.8), 3)
	if _bubbles > 0.0 or _notes.has("CS_NOTE_HOT"):
		o.draw_circle(fr.get_center() + Vector2(fr.size.x * 0.6, 0), 30, Color(0.35, 0.22, 0.08, 0.35))
	# the chip
	if st == "reball" or st == "melt_balls":
		_draw_reball(o)
	elif _chip_on:
		var cp := _sp(_chip_pos) + Vector2(0, -_lift * 260.0 - _sink * -2.0)
		_draw_chip(o, cp, sc * (1.0 + _lift * 0.15), _chip_rot)
		if st == "lift" or _lift > 0.0:
			o.draw_line(cp + Vector2(0, -10), cp + Vector2(0, -260), Color(0.2, 0.2, 0.22), 14)
			o.draw_circle(cp, 16, Color(0.9, 0.3, 0.2))
	# hot air nozzle
	if _heating() or st == "preheat" and _down:
		var p := _pos
		if st != "preheat":
			o.draw_colored_polygon(PackedVector2Array([p + Vector2(-22, -120), p + Vector2(22, -120), p + Vector2(10, -40), p + Vector2(-10, -40)]), Color(0.7, 0.72, 0.75))
			o.draw_rect(Rect2(p + Vector2(-28, -210), Vector2(56, 92)), Color(0.15, 0.15, 0.17))
			for k in 4:
				var ph := fmod(_t * 3.0 + k * 0.25, 1.0)
				o.draw_arc(p + Vector2(0, -40 + ph * 50), 12 + ph * 40, 0.3, PI - 0.3, 12, Color(1.0, 0.6, 0.3, 0.5 * (1.0 - ph)), 3)
	if st == "clean" and _down:
		o.draw_rect(Rect2(_pos - Vector2(26, 10), Vector2(52, 20)), Color(0.85, 0.55, 0.25))
		for k in 6:
			o.draw_line(_pos + Vector2(-24 + k * 9, -10), _pos + Vector2(-20 + k * 9, 10), Color(0.6, 0.35, 0.15), 2)
		o.draw_line(_pos + Vector2(0, -10), _pos + Vector2(40, -120), Color(0.25, 0.25, 0.27), 12)
	# pin-1 mark on the board: a white triangle in the top-right corner of the footprint
	var key := fr.position + Vector2(fr.size.x, 0) + Vector2(14, -14)
	o.draw_colored_polygon(PackedVector2Array([key, key + Vector2(-34, 0), key + Vector2(0, 34)]), Color.WHITE)
	o.draw_string(UI.font_title, key + Vector2(-10, -6), "1", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	if st == "place":
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		o.draw_rect(fr.grow(6 + pulse * 4), Color(UI.GOLD, 0.8), false, 3)
		o.draw_arc(key + Vector2(-11, 11), 26 + pulse * 6, 0, TAU, 24, UI.GOLD, 3)
	_draw_gauge(o)
	if _check_t >= 0.0:
		var ok := _mistakes < 3
		var r := Rect2(size * 0.5 - Vector2(250, 80), Vector2(500, 160))
		o.draw_rect(r, Color(0, 0, 0, 0.8))
		o.draw_string(UI.font_title, r.position + Vector2(20, 48), tr("SV_RESULT_OK") if ok else tr("SV_RESULT_BAD"), HORIZONTAL_ALIGNMENT_LEFT, 460, 21, UI.GREEN if ok else UI.DANGER)
		var y := 86.0
		for n in _notes:
			o.draw_string(UI.font_bold, r.position + Vector2(20, y), tr(n), HORIZONTAL_ALIGNMENT_LEFT, 460, 17, Color(1, 0.85, 0.5))
			y += 26.0


func _draw_chip(o: Control, c: Vector2, sc: float, rot: int) -> void:
	var half := 88.0 * sc
	o.draw_rect(Rect2(c - Vector2(half, half) + Vector2(6, 8), Vector2(half, half) * 2), Color(0, 0, 0, 0.4))
	o.draw_rect(Rect2(c - Vector2(half, half), Vector2(half, half) * 2), Color(0.16, 0.28, 0.18))
	for k in 24:
		var a := float(k) / 24.0
		var p: Vector2
		match k % 4:
			0: p = c + Vector2(-half + 2 * half * a, -half + 10 * sc)
			1: p = c + Vector2(half - 10 * sc, -half + 2 * half * a)
			2: p = c + Vector2(-half + 2 * half * a, half - 10 * sc)
			_: p = c + Vector2(-half + 10 * sc, -half + 2 * half * a)
		o.draw_rect(Rect2(p - Vector2(4, 2) * sc, Vector2(8, 4) * sc), Color(0.62, 0.5, 0.36))
	var d := 55.0 * sc
	var glow := clampf((_temp - 150.0) / 120.0, 0.0, 1.0) if _chip_on else 0.0
	o.draw_rect(Rect2(c - Vector2(d, d), Vector2(d, d) * 2), Color(0.5, 0.52, 0.58).lerp(Color(0.9, 0.55, 0.3), glow * 0.5))
	o.draw_line(c + Vector2(-d + 6, -d + 6), c + Vector2(d * 0.3, -d + 6), Color(1, 1, 1, 0.35), 3)
	if not _chip_new:
		# the dead core: a dark burn spot
		o.draw_circle(c + Vector2(d * 0.3, d * 0.2), 12 * sc, Color(0.12, 0.1, 0.08, 0.85))
	# pin-1 key in one corner of the substrate
	var corners := [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
	var kc: Vector2 = c + corners[rot % 4] * (half - 14 * sc)
	o.draw_circle(kc, 9 * sc, Color(1, 1, 1, 0.95))
	if _stage() == "place":
		# green ring when the key sits in the right corner, red when the chip still needs turning
		o.draw_arc(kc, 15 * sc + 4.0 * sin(_t * 6.0), 0, TAU, 24, UI.GREEN if rot % 4 == 0 else UI.DANGER, 4)


func _draw_reball(o: Control) -> void:
	var r := _reball_rect()
	o.draw_rect(r.grow(16), Color(0.16, 0.28, 0.18))
	o.draw_rect(r.grow(30), Color(0.7, 0.72, 0.76, 0.35), false, 20)
	var rad: float = r.size.x / 12.0 * 0.32
	for bl in _balls:
		var p: Vector2 = r.position + bl.p * r.size
		o.draw_circle(p, rad + 2, Color(0.55, 0.57, 0.6))
		o.draw_circle(p, rad, Color(0.08, 0.08, 0.09))
		if bl.on:
			var col := Color(0.62, 0.63, 0.66).lerp(Color(0.92, 0.93, 0.96), _shiny)
			o.draw_circle(p, rad * 0.95, col)
			o.draw_circle(p - Vector2(rad * 0.3, rad * 0.3), rad * 0.3, Color(1, 1, 1, 0.4 + 0.5 * _shiny))
	o.draw_string(UI.font_bold, r.position + Vector2(0, -36), tr("CS_STENCIL"), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.75))


func _draw_gauge(o: Control) -> void:
	var g := Rect2(size.x - 66, _area.position.y + 10, 40, _area.size.y - 20)
	var ty := func(t: float) -> float: return g.end.y - g.size.y * clampf(t / 300.0, 0.0, 1.0)
	o.draw_rect(g, Color(0, 0, 0, 0.5))
	o.draw_rect(Rect2(g.position.x, ty.call(HOT), g.size.x, ty.call(MELT) - ty.call(HOT)), Color(UI.GREEN, 0.7))
	o.draw_rect(Rect2(g.position.x, g.position.y, g.size.x, ty.call(BURN) - g.position.y), Color(UI.DANGER, 0.6))
	var fill := Rect2(g.position.x + 8, ty.call(_temp), g.size.x - 16, g.end.y - ty.call(_temp))
	o.draw_rect(fill, Color(1.0, 0.55, 0.2))
	o.draw_line(Vector2(g.position.x - 6, ty.call(_base)), Vector2(g.end.x + 6, ty.call(_base)), Color(0.4, 0.7, 1.0), 3)
	o.draw_string(UI.font_title, Vector2(g.position.x - 30, g.position.y - 8), "%d°" % int(_temp), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
