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
var _clip: Control        # the microscope picture, cut to _area
var _bg: TextureRect
var _pic: Control
var _vig: ColorRect
var _smoke: ColorRect
var _fume := 0.0
var _hang := 1.0          # the tool rising from the board after the finger leaves
var _hang_at := Vector2.ZERO
var _hang_tool := ""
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
	_board.visible = false
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_bg = TextureRect.new()
	_bg.texture = SolderLook.tex("bg_core")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_bg)
	_pic = Control.new()
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.draw.connect(_draw_pic)
	_clip.add_child(_pic)
	_vig = ColorRect.new()
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = load("res://shaders/vignette.gdshader")
	_vig.material = vm
	_clip.add_child(_vig)
	_smoke = SolderLook.smoke_node(_clip)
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
	_step = UI.label("", 21, UI.TEXT, true, UI.font_bold)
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
	_clip.position = _area.position
	_clip.size = _area.size
	_pic.position = -_area.position
	_pic.size = size
	_vig.size = _area.size
	(_vig.material as ShaderMaterial).set_shader_parameter("ratio", _area.size.y / _area.size.x)
	# one baked unit is 12 units of the board, the footprint is in the middle of the picture
	_bg.size = Vector2(44, 60) * 12.0 * s
	_bg.position = _sp(FOOT) - _area.position - _bg.size * 0.5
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
	_fx(delta)
	_over.queue_redraw()
	_pic.queue_redraw()


func _fx(d: float) -> void:
	var st := _stage()
	var id := ""
	if _down and not _finished:
		if _heating():
			id = "t_air"
		elif st == "clean":
			id = "t_braid"
		elif st == "reball":
			id = "t_pen"
	if id != "":
		_hang = maxf(0.0, _hang - d * 9.0)
		_hang_at = _pos
		_hang_tool = id
	else:
		_hang = minf(1.0, _hang + d * 3.2)
	var want := clampf((_temp - 170.0) / 60.0, 0.0, 0.9) if _heating() else (0.6 if id == "t_braid" else 0.0)
	_fume = move_toward(_fume, want, d * (1.4 if want > _fume else 0.6))
	_smoke.visible = _fume > 0.01
	_smoke.size = Vector2(460, 470) * size.x / 720.0
	var at := _pos if st == "clean" else _area.get_center()
	_smoke.position = at - _area.position - Vector2(_smoke.size.x * 0.5, _smoke.size.y - 10)
	var m: ShaderMaterial = _smoke.material
	m.set_shader_parameter("amount", _fume)
	m.set_shader_parameter("clock", _t)
	m.set_shader_parameter("wide", 0.05 if st == "clean" else 0.2)
	(_vig.material as ShaderMaterial).set_shader_parameter("warm", clampf((_base - 40.0) / 110.0, 0.0, 1.0))


func _check() -> void:
	if _finished:
		return
	_finished = true
	_check_t = 0.0
	Sfx.play("power")


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.BG)
	if _area.size == Vector2.ZERO:
		return
	draw_rect(_area.grow(6), Color("1f2a2e"))


func _reball_rect() -> Rect2:
	var s := minf(_area.size.x, _area.size.y) * 0.8
	return Rect2(_area.get_center() - Vector2(s, s) * 0.5, Vector2(s, s))


## The picture under the microscope: solder left on the pads, the chip, the stencil, the tool.
func _draw_pic() -> void:
	if _area.size == Vector2.ZERO:
		return
	var o := _pic
	var st := _stage()
	var sc := _sc()
	var fr := Rect2(_sp(FOOT - Vector2(88, 88)), Vector2(176, 176) * sc)
	if st in ["reball", "melt_balls"]:
		_draw_reball(o)
	else:
		for i in _blobs.size():
			var d: Dictionary = _blobs[i]
			if d.a > 0.0:
				var z := Vector2(15.0 + (i % 4) * 3.0, 13.0 + (i % 3) * 3.0) * sc * (0.35 + 0.65 * float(d.a))
				o.draw_circle(_sp(d.bp) + Vector2(2, 4), z.x * 0.52, Color(0, 0, 0, 0.35))
				o.draw_texture_rect(SolderLook.tex("m_dull" if i % 3 else "m_shiny"), Rect2(_sp(d.bp) - z * 0.5, z), false)
		if _bubbles > 0.0 or _notes.has("CS_NOTE_HOT"):
			for k in 6:
				o.draw_circle(fr.get_center() + Vector2(fr.size.x * 0.56, 0) + Vector2.from_angle(k * 1.9) * (6.0 + k * 5.0), 26 - k * 2, Color(0.16, 0.08, 0.02, 0.2))
		if _chip_on:
			_draw_chip(o, _sp(_chip_pos) + Vector2(0, -_lift * 260.0), sc * (1.0 + _lift * 0.15), _chip_rot, _lift > 0.0 or _drag_chip or _chip_pos != FOOT)
	if st == "place":
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		o.draw_rect(fr.grow(6 + pulse * 4), Color(UI.GOLD, 0.8), false, 3)
		o.draw_arc(fr.position + Vector2(fr.size.x + 10 * sc, -10 * sc), 20 * sc + pulse * 6, 0, TAU, 32, UI.GOLD, 3, true)
	var k := size.x / 720.0
	if _drag_chip or st == "lift" and _lift > 0.0:
		var at := _sp(_chip_pos) + Vector2(0, -_lift * 260.0)
		o.draw_set_transform(at, 0.0, Vector2(k, k))
		SolderLook.tool(o, "t_vac", Vector2.ZERO, 0.6)
	elif _hang < 1.0:
		o.draw_set_transform(_hang_at, 0.0, Vector2(k, k))
		var p := Vector2(70, -90) * _hang * _hang
		if _hang_tool == "t_air" and _down:
			for q in 3:
				var f := fmod(_t * 1.8 + q * 0.333, 1.0)
				o.draw_arc(p, 18 + f * 110, 0, TAU, 36, Color(1.0, 0.62, 0.35, 0.32 * (1.0 - f)), 6.0 * (1.0 - f) + 1.0, true)
		SolderLook.tool(o, _hang_tool, p, (0.8 if _hang_tool == "t_air" else 0.0) + _hang, 1.0 - _hang)
	o.draw_set_transform(Vector2.ZERO)


func _draw_over() -> void:
	if _area.size == Vector2.ZERO:
		return
	var o := _over
	_draw_gauge(o)
	if _check_t >= 0.0:
		var ok := _mistakes < 3
		var r := Rect2(size * 0.5 - Vector2(250, 80), Vector2(500, 160))
		o.draw_rect(r, Color(0, 0, 0, 0.8))
		o.draw_string(UI.font_title, r.position + Vector2(20, 48), tr("SV_RESULT_OK") if ok else tr("SV_RESULT_BAD"), HORIZONTAL_ALIGNMENT_LEFT, 460, 21, UI.GREEN if ok else UI.DANGER)
		var y := 86.0
		for n in _notes:
			o.draw_string(UI.font_bold, r.position + Vector2(20, y), tr(n), HORIZONTAL_ALIGNMENT_LEFT, 460, 17, UI.WARN)
			y += 26.0


func _draw_chip(o: Control, c: Vector2, sc: float, rot: int, up: bool) -> void:
	var half := 96.0 * sc          # the picture is 16 baked units wide
	var r := Rect2(-half, -half, half * 2.0, half * 2.0)
	var t := SolderLook.tex("p_core" if _chip_new else "p_core_dead")
	var a := rot * PI * 0.5
	for q in ([[16.0, 0.13], [24.0, 0.12], [32.0, 0.10], [40.0, 0.08]] if up else [[4.0, 0.4], [8.0, 0.15]]):
		o.draw_set_transform(c + Vector2(0.55, 1.0) * float(q[0]), a)
		o.draw_texture_rect(t, r, false, Color(0, 0, 0, q[1]))
	o.draw_set_transform(c, a)
	var glow := clampf((_temp - 150.0) / 120.0, 0.0, 1.0) if not _chip_new or _stage() != "place" else 0.0
	o.draw_texture_rect(t, r, false, Color.WHITE.lerp(Color(1.0, 0.76, 0.6), glow * 0.7))
	o.draw_set_transform(Vector2.ZERO)
	if _stage() == "place":
		# green ring when the key sits in the right corner, red when the chip still needs turning
		var kc: Vector2 = c + Vector2(78, -78).rotated(a) * sc
		o.draw_arc(kc, 13 * sc + 4.0 * sin(_t * 6.0), 0, TAU, 32, UI.GREEN if rot % 4 == 0 else UI.DANGER, 4, true)


func _draw_reball(o: Control) -> void:
	var r := _reball_rect()
	o.draw_rect(_area, Color(0, 0, 0, 0.6))
	var z := r.size * 20.0 / 14.4       # the plate is wider than its field of holes
	o.draw_texture_rect(SolderLook.tex("p_stencil"), Rect2(r.get_center() - z * 0.5, z), false)
	var rad: float = r.size.x / 14.4 * 0.36
	for bl in _balls:
		if not bl.on:
			continue
		var b := Rect2(r.position + bl.p * r.size - Vector2(rad, rad), Vector2(rad, rad) * 2.0)
		o.draw_texture_rect(SolderLook.tex("m_dull"), b, false, Color(1, 1, 1, 1.0 - _shiny))
		o.draw_texture_rect(SolderLook.tex("m_shiny"), b, false, Color(1, 1, 1, _shiny))
	var s := tr("CS_STENCIL")
	o.draw_string(UI.font_bold, Vector2(_area.position.x + 20, _area.position.y + 40), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.8))


func _draw_gauge(o: Control) -> void:
	var g := Rect2(size.x - 66, _area.position.y + 10, 40, _area.size.y - 20)
	var ty := func(t: float) -> float: return g.end.y - g.size.y * clampf(t / 300.0, 0.0, 1.0)
	o.draw_rect(g, Color(0, 0, 0, 0.5))
	o.draw_rect(Rect2(g.position.x, ty.call(HOT), g.size.x, ty.call(MELT) - ty.call(HOT)), Color(UI.GREEN, 0.7))
	o.draw_rect(Rect2(g.position.x, g.position.y, g.size.x, ty.call(BURN) - g.position.y), Color(UI.DANGER, 0.6))
	var fill := Rect2(g.position.x + 8, ty.call(_temp), g.size.x - 16, g.end.y - ty.call(_temp))
	o.draw_rect(fill, Color(1.0, 0.55, 0.2))
	o.draw_line(Vector2(g.position.x - 6, ty.call(_base)), Vector2(g.end.x + 6, ty.call(_base)), UI.TEXT, 3)
	o.draw_string(UI.font_title, Vector2(g.position.x - 30, g.position.y - 8), "%d°" % int(_temp), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
