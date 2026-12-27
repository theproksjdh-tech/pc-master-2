extends Control
## Full video card service, the way it is done at a repair bench:
## backplate and X-bracket screws → flip the card → unplug the fan cable from the board → lift the cooler →
## measure the old thermal pads with a caliper → peel them → clean the residue and the dried paste off the die →
## lay new pads of the right thickness (and peel their film!) → paste on the die → cooler back on →
## plug the fan → flip → tighten the X-bracket crosswise and the edge screws.

signal done(ok: bool)

const Board := preload("res://scripts/pcb.gd")
const STEPS := ["back", "flip", "unplug", "lift", "measure", "peel", "clean", "pads", "paste", "close", "plug", "flip2", "tighten"]
const THICK := [0.5, 1.0, 1.5, 2.0, 3.0]

var mode := "gpu_service"
var inst: Dictionary = {}
var points := 5

var _si := 0
var _t := 0.0
var _down := false
var _pos := Vector2.ZERO
var _grab := Vector2.ZERO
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

var _screws: Array = []   # {bp, out, hold, seal, x (X-bracket), n}
var _hold_i := -1
var _next_x := 0
var _flip := 0.0          # 0..1 animation of turning the card over
var _back := true         # looking at the back side
var _plug := 0.0          # 0 = in the header, 1 = out
var _yanked := false
var _slide := 0.0         # cooler lifted 0..1
var _t_vram := 1.5
var _t_vrm := 2.0
var _measured := {}       # "vram"/"vrm" -> true
var _vrm := "old"         # VRM pad strip state
var _vrm_t := 0.0
var _pad_t: Array = []    # thickness put on each VRAM chip
var _sel := 1.5
var _paste := 0.0
var _paste_hold := false
var _caliper := Vector2.ZERO
var _cal_text := ""
var _sparks: CPUParticles2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.seed = int(inst.get("u", 7)) * 31 + 5
	_t_vram = [1.0, 1.5, 2.0][_rng.randi() % 3]
	_t_vrm = [1.5, 2.0, 3.0][_rng.randi() % 3]
	_board = Board.new()
	_board.show_fan = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_board)
	var f := Game.fault_of(inst)
	_board.setup("gpu", "", int(inst.get("u", 7)) * 7919 + 13, "", "", int(inst.get("rep", 0)) > 0)
	# keep only the board itself: dust and old repairs are the microscope's business
	_board.defects = []
	var pads := []
	for k in 8:
		pads.append("old")
		_pad_t.append(0.0)
	_board.gpu = {"pads": pads, "paste": 0.0, "old_paste": 1.0 if f == "gpu_paste" else 0.75, "residue": []}
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	var top := UI.mg_header(self)
	var th := UI.hbox(10)
	top.add_child(th)
	var tl := UI.title(tr("GS_TITLE"), 26)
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
	_sparks = CPUParticles2D.new()
	_sparks.emitting = false
	_sparks.amount = 20
	_sparks.lifetime = 0.5
	_sparks.spread = 180
	_sparks.initial_velocity_min = 50
	_sparks.initial_velocity_max = 120
	_sparks.gravity = Vector2(0, 220)
	_sparks.scale_amount_min = 2
	_sparks.scale_amount_max = 5
	_sparks.color = Color(0.7, 0.66, 0.6, 0.85)
	add_child(_sparks)


func _layout() -> void:
	_area = Rect2(10, 205, size.x - 20, size.y - 205 - 200)
	var s := minf(_area.size.x / 600.0, _area.size.y / 650.0)
	var off := _area.get_center() - Vector2(305, 320) * s
	_board.xf = Transform2D(0.0, Vector2(s, s), 0.0, off)
	var seal: bool = int(inst.get("s", -1)) == 1
	# X-bracket around the die (spring screws), then four edge screws
	var xs := [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)]
	for k in 4:
		_screws.append({"bp": Vector2(270, 300) + xs[k] * 128.0, "out": false, "hold": 0.0, "seal": seal and k == 0, "x": true, "n": k + 1})
	for bp in [Vector2(70, 50), Vector2(540, 50), Vector2(70, 590), Vector2(540, 590)]:
		_screws.append({"bp": bp, "out": false, "hold": 0.0, "seal": false, "x": false, "n": 0})
	_enter()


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
	_step.text = tr("GS_" + st.to_upper()) if st != "done" else tr("GS_DONE")
	_lbl.text = "%d / %d" % [mini(_si + 1, STEPS.size()), STEPS.size()]
	match st:
		"measure":
			_step.text = tr("GS_MEASURE")
		"pads":
			for t in THICK:
				var tv: float = t
				var b := UI.button("%.1f" % t, func():
					_sel = tv
					_paint_tools(), UI.CARD2, 56, 18)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.set_meta("t", t)
				_tools.add_child(b)
			var nx := UI.button(tr("NEXT"), _pads_done, UI.GREEN, 56, 18, "check")
			nx.set_meta("next", true)
			_tools.add_child(nx)
			_sel = 1.5
			_paint_tools()
			_step.text = tr("GS_PADS").format({"vram": "%.1f" % _t_vram, "vrm": "%.1f" % _t_vrm})
		"flip", "flip2":
			_flip = 0.0
		"tighten":
			for sc in _screws:
				sc.out = true
				sc.hold = 0.0
			_next_x = 0
		"done":
			_btn.disabled = false
			Sfx.play("win")
			UI.bump(_btn)
	_tools.get_parent().get_parent().visible = true


func _paint_tools() -> void:
	for b in _tools.get_children():
		if b.has_meta("t"):
			UI.color_button(b, UI.ACCENT if is_equal_approx(float(b.get_meta("t")), _sel) else UI.CARD2)


func _advance() -> void:
	_si += 1
	_hold_i = -1
	Sfx.play("snap")
	_enter()


func _warn(key: String, mistake := true) -> void:
	_step.text = tr(key)
	_step.add_theme_color_override("font_color", UI.WARN)
	if mistake:
		_mistakes += 1
		Sfx.play("bad")
		Sfx.vibrate(80)


# ---------------------------------------------------------------- input

func _gui_input(e: InputEvent) -> void:
	if _finished or _area.size == Vector2.ZERO:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_down = e.pressed
		_pos = e.position
		if _down:
			_grab = e.position
			_press(e.position)
		else:
			_release(e.position)
	elif e is InputEventMouseMotion and _down:
		var prev := _pos
		_pos = e.position
		_drag(prev, e.position)


func _vram_at(p: Vector2) -> int:
	var bp := _bp(p)
	for e in _board.els:
		if e.t == "vram" and Rect2(e.pos - e.size * 0.5, e.size).grow(10).has_point(bp):
			return int(e.idx)
	return -1


func _vrm_rect() -> Rect2:
	return Rect2(470, 108, 32, 420)


func _on_vrm(p: Vector2) -> bool:
	return _vrm_rect().grow(10).has_point(_bp(p))


func _die_rect() -> Rect2:
	return Rect2(270 - 60, 300 - 60, 120, 120)


func _press(p: Vector2) -> void:
	var pads: Array = _board.gpu.pads
	match _stage():
		"back", "tighten":
			for i in _screws.size():
				var sc: Dictionary = _screws[i]
				if _sp(sc.bp).distance_to(p) < 46 and sc.out == (_stage() == "tighten"):
					if _stage() == "tighten" and sc.x and int(sc.n) != _next_x + 1:
						_warn("GS_CROSS_WRONG")
					if sc.seal:
						sc.seal = false
						_warn("SV_SEAL_TORN", false)
						Sfx.play("flip")
					_hold_i = i
					return
		"unplug", "plug":
			if p.distance_to(_plug_sp()) < 60:
				_hold_i = 0
				_yanked = false
		"measure":
			var i := _vram_at(p)
			if i >= 0:
				_measured["vram"] = true
				_caliper = p
				_cal_text = "%.1f mm" % _t_vram
				Sfx.play("click")
			elif _on_vrm(p):
				_measured["vrm"] = true
				_caliper = p
				_cal_text = "%.1f mm" % _t_vrm
				Sfx.play("click")
			if _measured.size() == 2:
				get_tree().create_timer(0.9).timeout.connect(func():
					if _stage() == "measure":
						_advance())
		"peel":
			var i := _vram_at(p)
			if i >= 0 and pads[i] == "old":
				pads[i] = "none"
				_residue(_board.els.filter(func(e): return e.t == "vram" and int(e.idx) == i)[0].pos)
			elif _on_vrm(p) and _vrm == "old":
				_vrm = "none"
				for k in 4:
					_residue(Vector2(486, 150 + k * 100))
			else:
				return
			Sfx.play_pitch("flip", randf_range(0.8, 1.0))
			Sfx.vibrate(15)
			if pads.all(func(x): return x == "none") and _vrm == "none":
				_advance()
		"pads":
			var i := _vram_at(p)
			if i >= 0:
				if pads[i] == "none":
					pads[i] = "film"
					_pad_t[i] = _sel
					Sfx.play("snap")
				elif pads[i] == "film":
					pads[i] = "new"
					Sfx.play_pitch("flip", 1.3)
			elif _on_vrm(p):
				if _vrm == "none":
					_vrm = "film"
					_vrm_t = _sel
					Sfx.play("snap")
				elif _vrm == "film":
					_vrm = "new"
					Sfx.play_pitch("flip", 1.3)
		"paste":
			if _die_rect().grow(20).has_point(_bp(p)):
				_paste_hold = true


func _residue(bp: Vector2) -> void:
	for k in 3:
		_board.gpu.residue.append({"pos": bp + Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-22, 22)), "a": 1.0})


func _drag(prev: Vector2, p: Vector2) -> void:
	match _stage():
		"unplug":
			if _hold_i == 0:
				# pull the plug by its body, straight out along the header
				var dx := _grab.x - p.x
				var dy := absf(p.y - _grab.y)
				if dy > 80.0 and not _yanked:
					_yanked = true
					_warn("GS_YANK")
				_plug = clampf(dx / 120.0, 0.0, 1.0)
		"plug":
			if _hold_i == 0:
				_plug = clampf(1.0 - (p.x - _grab.x) / 120.0, 0.0, 1.0)
		"lift":
			_slide = clampf((_grab.y - p.y) / 320.0, 0.0, 1.0)
		"close":
			_slide = clampf(1.0 - (p.y - _grab.y) / 320.0, 0.0, 1.0)
		"clean":
			var hit := false
			var bprev := _bp(prev)
			var bp := _bp(p)
			for d in _board.gpu.residue:
				if d.a > 0.0 and _seg_dist(d.pos, bprev, bp) < 30.0:
					d.a = maxf(0.0, d.a - 0.12)
					hit = true
			if _die_rect().grow(10).has_point(bp) and float(_board.gpu.old_paste) > 0.0:
				_board.gpu.old_paste = maxf(0.0, float(_board.gpu.old_paste) - 0.025)
				hit = true
			if hit:
				_sparks.position = p
				_sparks.emitting = true
				_board.queue_redraw()
				if int(_t * 8.0) != int((_t - 0.016) * 8.0):
					Sfx.play_pitch("flip", randf_range(0.9, 1.3))
			if float(_board.gpu.old_paste) <= 0.02 and _board.gpu.residue.all(func(d): return d.a <= 0.0):
				_sparks.emitting = false
				_board.gpu.old_paste = 0.0
				_advance()


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _release(_p: Vector2) -> void:
	_sparks.emitting = false
	var was := _hold_i
	_hold_i = -1
	match _stage():
		"unplug":
			if was == 0 and _plug >= 0.95:
				_plug = 1.0
				Sfx.play("pop")
				_advance()
			elif _plug < 0.95:
				_plug = 0.0
		"plug":
			if was == 0 and _plug <= 0.05:
				_plug = 0.0
				Sfx.play("snap")
				_advance()
			elif _plug > 0.05:
				_plug = 1.0
		"lift":
			if _slide >= 0.95:
				_slide = 1.0
				Sfx.play("pop")
				_advance()
			else:
				_slide = 0.0
		"close":
			if _slide <= 0.05:
				_slide = 0.0
				Sfx.play("snap")
				_advance()
			else:
				_slide = 1.0
		"paste":
			if _paste_hold:
				_paste_hold = false
				if _paste >= 0.5 and _paste <= 0.9:
					Sfx.play("coin")
					_advance()
				else:
					if _paste > 0.9:
						_warn("SV_PASTE_LESS")
					else:
						_warn("SV_PASTE_MORE", false)
					_paste = 0.0
					_board.gpu.paste = 0.0
					_board.queue_redraw()


func _pads_done() -> void:
	var pads: Array = _board.gpu.pads
	if pads.has("none") or _vrm == "none":
		_warn("GS_PADS_MISSING", false)
		return
	# a pad with its film left on barely conducts heat; a wrong thickness either leaves a gap or lifts the cooler off the die
	var film := pads.count("film") + (1 if _vrm == "film" else 0)
	if film > 0:
		_mistakes += 1
		_notes.append("GS_NOTE_FILM")
	var thin := false
	var thick := false
	for k in 8:
		if float(_pad_t[k]) < _t_vram - 0.01:
			thin = true
		elif float(_pad_t[k]) > _t_vram + 0.01:
			thick = true
	if _vrm_t < _t_vrm - 0.01:
		thin = true
	elif _vrm_t > _t_vrm + 0.01:
		thick = true
	if thin:
		_mistakes += 1
		_notes.append("GS_NOTE_THIN")
	if thick:
		_mistakes += 2
		_notes.append("GS_NOTE_THICK")
	_advance()


func _plug_sp() -> Vector2:
	return _sp(Vector2(130 - _plug * 70, 84))


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_t += delta
	if _area.size == Vector2.ZERO and size.x > 0:
		_layout()
	var st := _stage()
	if st in ["back", "tighten"] and _down and _hold_i >= 0:
		var sc: Dictionary = _screws[_hold_i]
		sc.hold += delta * 2.4
		if int(sc.hold * 5.0) != int((sc.hold - delta * 2.4) * 5.0):
			Sfx.play_pitch("screw", randf_range(0.9, 1.1))
		if sc.hold >= 1.0:
			sc.hold = 0.0
			sc.out = st == "back"
			if st == "tighten" and sc.x:
				_next_x += 1
			_hold_i = -1
			Sfx.vibrate(15)
			if st == "tighten":
				# the X-bracket goes first, crosswise; edge screws after it
				pass
			var want: bool = st == "back"
			if _screws.all(func(s): return s.out == want):
				_advance()
	if st in ["flip", "flip2"]:
		_flip += delta * 1.6
		if _flip >= 0.5 and _back == (st == "flip"):
			_back = st != "flip"
			Sfx.play("whoosh")
		if _flip >= 1.0:
			_advance()
	if st == "paste" and _paste_hold and _down:
		_paste = minf(1.2, _paste + delta * 0.45)
		_board.gpu.paste = _paste
		_board.queue_redraw()
		if int(_t * 5.0) != int((_t - delta) * 5.0):
			Sfx.play_pitch("hiss", 1.6)
	if st in ["peel", "pads", "measure"]:
		_board.queue_redraw()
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
	for k in int(_area.size.x / 40) + 1:
		draw_line(Vector2(_area.position.x + k * 40, _area.position.y - 6), Vector2(_area.position.x + k * 40, _area.end.y + 6), Color(1, 1, 1, 0.04), 1)


func _draw_over() -> void:
	if _area.size == Vector2.ZERO:
		return
	var o := _over
	var st := _stage()
	# card flip: squash horizontally around the middle
	var squash := absf(cos(_flip * PI)) if st in ["flip", "flip2"] else 1.0
	_board.visible = not _back
	_board.pivot_offset = Vector2(_area.get_center().x, 0)
	_board.scale = Vector2(squash, 1)
	if _back:
		_draw_backplate(o, squash)
	else:
		_draw_front(o)
	if st in ["back", "tighten"] or (st == "flip2" and _back):
		for sc in _screws:
			_screw(o, _sp(sc.bp), sc.out, sc.hold, sc.seal, str(sc.n) if sc.x and st == "tighten" else "")
	if _check_t >= 0.0:
		var ok := _mistakes < 3
		var r := Rect2(size * 0.5 - Vector2(250, 90), Vector2(500, 180))
		o.draw_rect(r, Color(0, 0, 0, 0.8))
		o.draw_string(UI.font_title, r.position + Vector2(20, 48), tr("SV_RESULT_OK") if ok else tr("SV_RESULT_BAD"), HORIZONTAL_ALIGNMENT_LEFT, 460, 26, UI.GREEN if ok else UI.DANGER)
		var y := 86.0
		for n in _notes:
			o.draw_string(UI.font_bold, r.position + Vector2(20, y), tr(n), HORIZONTAL_ALIGNMENT_LEFT, 460, 17, Color(1, 0.85, 0.5))
			y += 26.0


func _draw_backplate(o: Control, squash: float) -> void:
	var r := Rect2(_sp(Vector2(30, 10)), _sp(Vector2(580, 630)) - _sp(Vector2(30, 10)))
	var cx := r.get_center().x
	r.position.x = cx - r.size.x * 0.5 * squash
	r.size.x *= squash
	o.draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.4))
	o.draw_rect(r, Color(0.13, 0.14, 0.16))
	o.draw_rect(r.grow(-8), Color(0.18, 0.19, 0.22))
	if squash < 0.3:
		return
	# vents and a brushed finish
	for k in 14:
		var y := r.position.y + 40 + k * (r.size.y - 80) / 13.0
		o.draw_line(Vector2(r.position.x + r.size.x * 0.62, y), Vector2(r.end.x - 30, y), Color(0.07, 0.07, 0.08), 6)
	for k in 20:
		var y2 := r.position.y + 10 + k * r.size.y / 20.0
		o.draw_line(Vector2(r.position.x + 10, y2), Vector2(r.position.x + r.size.x * 0.55, y2), Color(1, 1, 1, 0.025), 2)
	# X-bracket around the GPU
	var c := _sp(Vector2(270, 300))
	c.x = cx + (c.x - cx) * squash
	var arm: float = 128.0 * _board.xf.get_scale().x
	for v in [Vector2(1, 1), Vector2(1, -1)]:
		o.draw_line(c - v * arm * Vector2(squash, 1), c + v * arm * Vector2(squash, 1), Color(0.6, 0.62, 0.66), 16)
	o.draw_circle(c, 26, Color(0.6, 0.62, 0.66))
	o.draw_string(UI.font_title, Vector2(r.position.x + 30, r.end.y - 30), "GEFORCE" if _rng.seed % 2 == 0 else "RADEON", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.25))


func _draw_front(o: Control) -> void:
	var st := _stage()
	# fan cable from the cooler to the header on the board
	var hdr := _sp(Vector2(130, 84))
	var plug := _plug_sp()
	var lifted := _slide > 0.0 or st in ["measure", "peel", "clean", "pads", "paste"]
	# the cooler: shroud with two fans, lifted away during the service
	if st in ["unplug", "lift", "close", "plug", "flip2", "tighten"] or (st == "flip" and not _back):
		var off := Vector2(0, -_slide * 520)
		var r := Rect2(_sp(Vector2(26, 6)) + off, _sp(Vector2(584, 634)) - _sp(Vector2(26, 6)))
		var a := clampf(1.0 - _slide * 0.6, 0.35, 1.0)
		o.draw_rect(Rect2(r.position + Vector2(8, 10), r.size), Color(0, 0, 0, 0.35 * a))
		o.draw_rect(r, Color(0.16, 0.17, 0.19, a))
		o.draw_rect(r.grow(-10), Color(0.22, 0.23, 0.26, a))
		for fc in [Vector2(305, 180), Vector2(305, 465)]:
			var c := _sp(fc) + off
			var rad: float = 130.0 * _board.xf.get_scale().x
			o.draw_circle(c, rad + 8, Color(0.08, 0.08, 0.09, a))
			for k in 9:
				var ang := k * TAU / 9.0 + _t * (0.0 if st != "close" else 0.0)
				var pts := PackedVector2Array()
				for s in 6:
					var t := s / 5.0
					pts.append(c + Vector2(cos(ang + t * 0.5), sin(ang + t * 0.5)) * lerpf(rad * 0.3, rad, t))
				for s in 6:
					var t2 := 1.0 - s / 5.0
					pts.append(c + Vector2(cos(ang + t2 * 0.5 + 0.35), sin(ang + t2 * 0.5 + 0.35)) * lerpf(rad * 0.3, rad, t2))
				o.draw_colored_polygon(pts, Color(0.2, 0.2, 0.22, a))
			o.draw_circle(c, rad * 0.3, Color(0.12, 0.12, 0.13, a))
			o.draw_circle(c, rad * 0.2, Color(0.75, 0.75, 0.78, a))
		o.draw_rect(Rect2(r.position.x + 12, r.get_center().y - 6, r.size.x - 24, 12), Color(0.2, 0.6, 1.0, 0.6 * a))
		if st == "lift":
			var up := r.get_center() + Vector2(0, -40 - 10 * sin(_t * 5))
			o.draw_line(up + Vector2(0, 60), up - Vector2(0, 40), UI.GOLD, 8)
			o.draw_colored_polygon(PackedVector2Array([up - Vector2(0, 62), up - Vector2(20, 36), up - Vector2(-20, 36)]), UI.GOLD)
		if st == "close":
			var dn := _area.get_center() + Vector2(0, 10 * sin(_t * 5))
			o.draw_line(dn - Vector2(0, 60), dn + Vector2(0, 40), UI.GOLD, 8)
			o.draw_colored_polygon(PackedVector2Array([dn + Vector2(0, 62), dn + Vector2(20, 36), dn + Vector2(-20, 36)]), UI.GOLD)
	if not lifted or st in ["close", "plug"]:
		var anchor := _sp(Vector2(200, 40)) + Vector2(0, -_slide * 400)
		o.draw_line(anchor, plug + Vector2(-14, 0), Color(0.08, 0.08, 0.08), 6)
		o.draw_line(anchor + Vector2(0, 4), plug + Vector2(-14, 4), Color(0.85, 0.2, 0.2), 2)
		o.draw_rect(Rect2(plug - Vector2(16, 10), Vector2(30, 20)), Color(0.95, 0.95, 0.92))
		o.draw_rect(Rect2(plug - Vector2(12, 6), Vector2(4, 12)), Color(0.7, 0.7, 0.7))
		if st in ["unplug", "plug"]:
			var pulse := 0.5 + 0.5 * sin(_t * 6.0)
			o.draw_arc(plug, 30 + pulse * 6, 0, TAU, 24, UI.GOLD, 3)
			var dir := Vector2(-1, 0) if st == "unplug" else Vector2(1, 0)
			o.draw_line(plug + dir * 40, plug + dir * 90, UI.GOLD, 5)
			o.draw_colored_polygon(PackedVector2Array([plug + dir * 100, plug + dir * 86 + Vector2(0, -10), plug + dir * 86 + Vector2(0, 10)]), UI.GOLD)
	# VRM pad strip
	if lifted and st != "close" or st == "close" and _slide > 0.5:
		var vr := Rect2(_sp(_vrm_rect().position), _vrm_rect().size * _board.xf.get_scale().x)
		match _vrm:
			"old":
				o.draw_rect(vr, Color(0.55, 0.5, 0.42, 0.95))
				for k in 10:
					o.draw_circle(vr.position + Vector2(fmod(k * 13.7, vr.size.x), k * vr.size.y / 10.0 + 6), 3, Color(0.38, 0.34, 0.28))
			"new", "film":
				o.draw_rect(vr, Color(0.36, 0.55, 0.78, 0.92))
				if _vrm == "film":
					o.draw_rect(vr.grow(3), Color(0.75, 0.9, 1.0, 0.35))
	# caliper reading
	if st == "measure" or (st == "peel" and _cal_text != "" and _t < 0.0):
		var pulse2 := 0.5 + 0.5 * sin(_t * 6.0)
		if not _measured.has("vram"):
			var e: Dictionary = _board.els.filter(func(x): return x.t == "vram")[0]
			o.draw_arc(_sp(e.pos), 44 + pulse2 * 6, 0, TAU, 24, UI.GOLD, 3)
		if not _measured.has("vrm"):
			o.draw_arc(_sp(Vector2(486, 300)), 44 + pulse2 * 6, 0, TAU, 24, UI.GOLD, 3)
		if _cal_text != "":
			_draw_caliper(o, _caliper)
	if st == "pads" or st == "peel":
		for e in _board.els:
			if e.t == "vram" and _board.gpu.pads[int(e.idx)] == ("none" if st == "pads" else "old"):
				o.draw_arc(_sp(e.pos), 36, 0, TAU, 20, Color(1, 1, 1, 0.35 + 0.3 * sin(_t * 6.0)), 2)
	if st == "pads":
		for e in _board.els:
			if e.t == "vram":
				var i := int(e.idx)
				if _board.gpu.pads[i] != "none":
					o.draw_string(UI.font_bold, _sp(e.pos) + Vector2(-16, 6), "%.1f" % float(_pad_t[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.9))
	if st == "paste":
		var g := Rect2(40, size.y - 300, size.x - 80, 16)
		o.draw_rect(g, Color(0, 0, 0, 0.4))
		o.draw_rect(Rect2(g.position.x + g.size.x * 0.5 / 1.2, g.position.y, g.size.x * 0.4 / 1.2, g.size.y), Color(UI.GREEN, 0.6))
		o.draw_rect(Rect2(g.position, Vector2(g.size.x * _paste / 1.2, g.size.y)), Color(1, 1, 1, 0.85))
		o.draw_string(UI.font_bold, g.position + Vector2(0, -8), tr("CPU_AMOUNT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	if st == "clean" and _down:
		o.draw_rect(Rect2(_pos - Vector2(40, 30), Vector2(80, 60)), Color(0.97, 0.97, 0.95, 0.85))
		o.draw_circle(_pos + Vector2(20, -10), 14, Color(0.8, 0.9, 1.0, 0.5))


func _draw_caliper(o: Control, p: Vector2) -> void:
	var b := p + Vector2(-120, -120)
	o.draw_rect(Rect2(b, Vector2(240, 30)), Color(0.75, 0.77, 0.8))
	o.draw_rect(Rect2(b + Vector2(110, -6), Vector2(14, 120)), Color(0.75, 0.77, 0.8))
	o.draw_rect(Rect2(b + Vector2(140, -6), Vector2(14, 120)), Color(0.7, 0.72, 0.75))
	o.draw_rect(Rect2(b + Vector2(10, 40), Vector2(100, 40)), Color(0.12, 0.13, 0.1))
	o.draw_string(UI.font_title, b + Vector2(18, 70), _cal_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.6, 0.95, 0.5))


func _screw(o: Control, p: Vector2, out: bool, hold: float, sealed: bool, label := "") -> void:
	if out:
		o.draw_circle(p, 12, Color(0.05, 0.05, 0.06))
		o.draw_circle(p, 6, Color(0.55, 0.45, 0.2))
	else:
		o.draw_circle(p + Vector2(2, 3), 17, Color(0, 0, 0, 0.4))
		o.draw_circle(p, 17, Color("b8bec7"))
		o.draw_circle(p, 12, Color("cfd4db"))
		var r := hold * TAU * 2.0
		o.draw_line(p + Vector2(cos(r), sin(r)) * 10, p - Vector2(cos(r), sin(r)) * 10, Color("4b5563"), 4)
		o.draw_line(p + Vector2(-sin(r), cos(r)) * 10, p - Vector2(-sin(r), cos(r)) * 10, Color("4b5563"), 4)
		if hold > 0.0:
			o.draw_arc(p, 26, -PI / 2, -PI / 2 + TAU * hold, 24, UI.WARN, 5)
	if sealed:
		o.draw_circle(p, 22, Color(0.92, 0.92, 0.95, 0.95))
		o.draw_arc(p, 22, 0, TAU, 24, Color(0.8, 0.1, 0.1), 3)
		o.draw_string(UI.font_bold, p + Vector2(-19, 5), "VOID", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.1, 0.1))
	if label != "":
		o.draw_string(UI.font_title, p + Vector2(20, -16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.GOLD)
