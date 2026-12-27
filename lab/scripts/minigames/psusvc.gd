extends Control
## Power supply service: lid screws (one under the warranty sticker) → lift the lid → unplug the lid fan →
## DISCHARGE the big primary capacitor with a resistor before touching anything (it holds ~325 V) →
## blow the dust off → clean the fan, free the hub and oil the bearing → plug the fan → lid → screws.

signal done(ok: bool)

const Board := preload("res://scripts/pcb.gd")
const STEPS := ["screws", "lid", "unplug", "discharge", "dust", "fan", "plug", "close", "screws_in"]

var mode := "psu_service"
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
var _btn: Button
var _rng := RandomNumberGenerator.new()

var _screws: Array = []
var _hold_i := -1
var _lid := 0.0           # 0 closed .. 1 off to the side
var _plug := 0.0
var _volts := 325.0
var _probing := false
var _zap := 0.0
var _dust: Array = []     # {bp, a}
var _hair := 1.0          # hair/fluff on the fan hub
var _sticker := 0         # 0 on, 1 peeled, 2 oiled, 3 back on
var _fan_dirt: Array = []
var _sparks: CPUParticles2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.seed = int(inst.get("u", 3)) * 17 + 1
	_board = Board.new()
	_board.show_fan = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_board)
	var f := Game.fault_of(inst)
	_board.setup("psu", "", int(inst.get("u", 3)) * 7919 + 13, Data.FAULT_SIGN.get(f, "") if f in ["psu_caps", "psu_short"] else "", f, false)
	_board.defects = []
	_hair = 1.0 if f == "psu_fan" else 0.0
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	var top := UI.mg_header(self)
	var th := UI.hbox(10)
	top.add_child(th)
	var tl := UI.title(tr("PS_TITLE"), 26)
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
	_btn = UI.primary(tr("DONE"), _check, 64, "check")
	_btn.disabled = true
	bar.add_child(_btn)
	_sparks = CPUParticles2D.new()
	_sparks.emitting = false
	_sparks.amount = 30
	_sparks.lifetime = 0.7
	_sparks.spread = 180
	_sparks.initial_velocity_min = 60
	_sparks.initial_velocity_max = 160
	_sparks.gravity = Vector2(0, 120)
	_sparks.scale_amount_min = 3
	_sparks.scale_amount_max = 7
	_sparks.color = Color(0.72, 0.68, 0.6, 0.8)
	add_child(_sparks)


func _layout() -> void:
	_area = Rect2(10, 205, size.x - 20, size.y - 205 - 130)
	var s := minf(_area.size.x / 600.0, _area.size.y / 700.0)
	var off := _area.get_center() - Vector2(300, 330) * s
	_board.xf = Transform2D(0.0, Vector2(s, s), 0.0, off)
	var seal: bool = int(inst.get("s", -1)) == 1
	for k in 4:
		var bp := Vector2(50 if k % 2 == 0 else 550, 40 if k < 2 else 600)
		_screws.append({"bp": bp, "out": false, "hold": 0.0, "seal": seal and k == 1})
	var d := clampf(float(inst.get("d", 0.5)), 0.3, 1.0)
	for k in int(10 + 14 * d):
		var pool: Array = _board.els.filter(func(x): return x.t != "wires" and x.t != "pcb" and x.pos.y < 600)
		var e: Dictionary = pool[_rng.randi() % pool.size()]
		_dust.append({"bp": e.pos + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-30, 30)), "a": 1.0})
	for k in 9:
		_fan_dirt.append({"a": 1.0, "k": k})
	_enter()


func _sp(bp: Vector2) -> Vector2:
	return _board.xf * bp


func _bp(sp: Vector2) -> Vector2:
	return _board.xf.affine_inverse() * sp


func _stage() -> String:
	return STEPS[_si] if _si < STEPS.size() else "done"


func _enter() -> void:
	_step.remove_theme_color_override("font_color")
	var st := _stage()
	_step.text = tr("PS_" + st.to_upper()) if st != "done" else tr("PS_DONE")
	_lbl.text = "%d / %d" % [mini(_si + 1, STEPS.size()), STEPS.size()]
	if st == "screws_in":
		for sc in _screws:
			sc.hold = 0.0
	if st == "done":
		_btn.disabled = false
		Sfx.play("win")
		UI.bump(_btn)


func _advance() -> void:
	_si += 1
	_hold_i = -1
	Sfx.play("snap")
	_enter()


func _warn(key: String, n := 1) -> void:
	_step.text = tr(key)
	_step.add_theme_color_override("font_color", UI.DANGER if n > 1 else UI.WARN)
	_mistakes += n
	Sfx.play("bad")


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
			_release()
	elif e is InputEventMouseMotion and _down:
		var prev := _pos
		_pos = e.position
		_drag(prev, e.position)


func _cap_sp() -> Vector2:
	return _sp(Vector2(230, 300))


func _fan_c() -> Vector2:
	# the fan sits in the lid, which lies to the side once taken off
	return _area.get_center() if _lid >= 1.0 else _sp(Vector2(300, 330))


func _hdr_sp() -> Vector2:
	return _sp(Vector2(470, 600))


func _press(p: Vector2) -> void:
	match _stage():
		"screws", "screws_in":
			for i in _screws.size():
				var sc: Dictionary = _screws[i]
				if _sp(sc.bp).distance_to(p) < 46 and sc.out == (_stage() == "screws_in"):
					if sc.seal:
						sc.seal = false
						_step.text = tr("SV_SEAL_TORN")
						Sfx.play("flip")
					_hold_i = i
					return
		"unplug", "plug":
			if p.distance_to(_hdr_sp() + Vector2(0, -_plug * 60)) < 60:
				_hold_i = 0
		"discharge":
			if p.distance_to(_cap_sp()) < 90:
				_probing = true
			elif _area.has_point(p):
				# fingers on the primary side while the cap still holds its charge
				_shock()
		"dust":
			# touching the board before the cap is discharged would bite: that is checked in "discharge"
			pass
		"fan":
			var c := _fan_c()
			if p.distance_to(c) < 40:
				if _hair > 0.0 or not _fan_dirt.all(func(fd): return fd.a <= 0.0):
					return
				_sticker += 1
				Sfx.play("snap" if _sticker != 2 else "hiss")
				if _sticker >= 3:
					_advance()


func _drag(prev: Vector2, p: Vector2) -> void:
	match _stage():
		"lid":
			_lid = clampf((p.x - _grab.x) / 260.0, 0.0, 1.0) * 0.5
		"close":
			_lid = clampf(0.5 - (_grab.x - p.x) / 520.0, 0.0, 0.5)
		"unplug":
			if _hold_i == 0:
				_plug = clampf((_grab.y - p.y) / 90.0, 0.0, 1.0)
		"plug":
			if _hold_i == 0:
				_plug = clampf(1.0 - (p.y - _grab.y) / 90.0, 0.0, 1.0)
		"dust":
			var bprev := _bp(prev)
			var bp := _bp(p)
			var hit := false
			for d in _dust:
				if d.a > 0.0 and _seg_dist(d.bp, bprev, bp) < 40.0:
					d.a = maxf(0.0, d.a - 0.1)
					hit = true
			if hit:
				_sparks.position = p
				_sparks.emitting = true
				if int(_t * 6.0) != int((_t - 0.016) * 6.0):
					Sfx.play_pitch("whoosh", randf_range(1.2, 1.6))
			if _dust.all(func(d): return d.a <= 0.0):
				_sparks.emitting = false
				_advance()
		"fan":
			var c := _fan_c()
			var d2 := p.distance_to(c)
			if _hair > 0.0 and d2 < 60:
				_hair = maxf(0.0, _hair - 0.03)
				if _hair <= 0.0:
					Sfx.play("coin")
					_step.text = tr("PS_FAN_FREE")
			elif d2 < 150:
				for fd in _fan_dirt:
					var a := float(fd.k) * TAU / 9.0
					if p.distance_to(c + Vector2(cos(a), sin(a)) * 133.0) < 60 and fd.a > 0.0:
						fd.a = maxf(0.0, fd.a - 0.08)
						_sparks.position = p
						_sparks.emitting = true


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _shock() -> void:
	if _zap > 0.0:
		return
	_zap = 1.0
	_warn("PS_ZAP", 2)
	_notes.append("PS_NOTE_ZAP")
	Sfx.play("power")
	Sfx.vibrate(400)


func _release() -> void:
	_sparks.emitting = false
	var was := _hold_i
	_hold_i = -1
	_probing = false
	match _stage():
		"lid":
			if _lid >= 0.48:
				_lid = 0.5
				Sfx.play("pop")
				_advance()
			else:
				_lid = 0.0
		"unplug":
			if was == 0 and _plug >= 0.95:
				_plug = 1.0
				_lid = 1.0
				Sfx.play("pop")
				_advance()
			elif _plug < 0.95:
				_plug = 0.0
		"plug":
			if was == 0 and _plug <= 0.05:
				_plug = 0.0
				_lid = 0.5
				Sfx.play("snap")
				_advance()
			elif _plug > 0.05:
				_plug = 1.0
		"close":
			if _lid <= 0.05:
				_lid = 0.0
				Sfx.play("snap")
				_advance()
			else:
				_lid = 0.5


func _process(delta: float) -> void:
	_t += delta
	if _area.size == Vector2.ZERO and size.x > 0:
		_layout()
	_zap = maxf(0.0, _zap - delta * 1.5)
	var st := _stage()
	if st in ["screws", "screws_in"] and _down and _hold_i >= 0:
		var sc: Dictionary = _screws[_hold_i]
		sc.hold += delta * 2.4
		if int(sc.hold * 5.0) != int((sc.hold - delta * 2.4) * 5.0):
			Sfx.play_pitch("screw", randf_range(0.9, 1.1))
		if sc.hold >= 1.0:
			sc.hold = 0.0
			sc.out = st == "screws"
			_hold_i = -1
			Sfx.vibrate(15)
			var want: bool = st == "screws"
			if _screws.all(func(s): return s.out == want):
				_advance()
	if st == "discharge" and _probing and _down:
		# RC discharge through the bleeder resistor
		_volts = maxf(0.0, _volts * exp(-delta * 1.4) - delta * 2.0)
		if int(_t * 4.0) != int((_t - delta) * 4.0):
			Sfx.play_pitch("hiss", 0.8)
		if _volts < 5.0:
			_volts = 0.0
			_probing = false
			Sfx.play("coin")
			_advance()
	if st == "fan" and _fan_dirt.all(func(fd): return fd.a <= 0.0) and _hair <= 0.0 and _sticker == 0:
		_step.text = tr("PS_FAN_OIL")
	if _check_t >= 0.0:
		_check_t += delta
		if _check_t > 1.6:
			_check_t = -1.0
			done.emit(_mistakes < 3)
	_board.queue_redraw()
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


func _draw_over() -> void:
	if _area.size == Vector2.ZERO:
		return
	var o := _over
	var st := _stage()
	var sc: float = _board.xf.get_scale().x
	# metal case walls around the board
	var case_r := Rect2(_sp(Vector2(10, 10)), Vector2(580, 640) * sc)
	o.draw_rect(case_r, Color(0.2, 0.21, 0.23), false, 10)
	# dust on the board
	for d in _dust:
		if d.a > 0.0:
			var p := _sp(d.bp)
			for k in 4:
				o.draw_circle(p + Vector2(cos(k * 1.7), sin(k * 2.1)) * 9.0, 11 - k * 1.5, Color(0.62, 0.58, 0.5, 0.75 * d.a))
	# fan cable from the board header up to the lid
	var hdr := _hdr_sp()
	var plug := hdr + Vector2(0, -_plug * 60)
	if _lid < 1.0 or st in ["plug"]:
		o.draw_rect(Rect2(hdr - Vector2(18, 8), Vector2(36, 16)), Color(0.93, 0.93, 0.9))
	o.draw_rect(Rect2(plug - Vector2(14, 12), Vector2(28, 22)), Color(0.95, 0.95, 0.92))
	var lid_side := st == "fan"
	o.draw_line(plug + Vector2(0, -12), plug + Vector2(220, -60) if _lid >= 1.0 and not lid_side else plug + Vector2(0, -80), Color(0.08, 0.08, 0.08), 5)
	if st in ["unplug", "plug"]:
		o.draw_arc(plug, 30 + 6 * sin(_t * 6.0), 0, TAU, 24, UI.GOLD, 3)
	# the lid: perforated steel with the fan, slid aside / lying next to the board
	if _lid < 1.0:
		var off := Vector2(_lid * case_r.size.x * 1.1, 0)
		var lr := Rect2(case_r.position + off, case_r.size)
		o.draw_rect(Rect2(lr.position + Vector2(8, 10), lr.size), Color(0, 0, 0, 0.35))
		o.draw_rect(lr, Color(0.17, 0.18, 0.2))
		for y in range(int(lr.position.y) + 20, int(lr.end.y) - 10, 22):
			for x in range(int(lr.position.x) + 20, int(lr.end.x) - 10, 22):
				if Vector2(x, y).distance_to(lr.get_center()) > 190:
					o.draw_circle(Vector2(x, y), 6, Color(0.06, 0.06, 0.07))
		_draw_fan(o, lr.get_center(), 175, true)
		o.draw_string(UI.font_title, lr.position + Vector2(24, lr.size.y - 24), "%dW" % [450, 550, 650, 750][_rng.seed % 4], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, 0.3))
	elif lid_side:
		# the lid is turned over in hand: its fan up close
		o.draw_rect(_area, Color(0.05, 0.07, 0.1, 0.85))
		o.draw_circle(_fan_c(), 230, Color(0.17, 0.18, 0.2))
		_draw_fan(o, _fan_c(), 190, false)
	if st in ["screws", "screws_in"] or st == "done":
		for s in _screws:
			_screw(o, _sp(s.bp), s.out, s.hold, s.seal)
	# discharge: bleeder resistor on the capacitor legs and a voltmeter
	if st == "discharge" or (st == "dust" and _zap > 0.0):
		var c := _cap_sp()
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		o.draw_arc(c, 80 + pulse * 6, 0, TAU, 32, UI.DANGER, 4)
		if _probing:
			o.draw_line(c + Vector2(-40, 70), c + Vector2(-90, 160), Color(0.85, 0.1, 0.1), 5)
			o.draw_line(c + Vector2(40, 70), c + Vector2(90, 160), Color(0.08, 0.08, 0.08), 5)
			o.draw_rect(Rect2(c + Vector2(-30, 60), Vector2(60, 18)), Color(0.85, 0.75, 0.55))
			for k in 4:
				o.draw_line(c + Vector2(-20 + k * 12, 60), c + Vector2(-20 + k * 12, 78), [Color(0.6, 0.35, 0.1), Color.BLACK, Color(0.9, 0.5, 0.1), Color(0.85, 0.7, 0.2)][k], 3)
		var m := Rect2(Vector2(size.x - 220, _area.position.y + 20), Vector2(190, 110))
		o.draw_rect(m, Color(0.95, 0.75, 0.1))
		o.draw_rect(m.grow(-12), Color(0.12, 0.14, 0.1))
		o.draw_string(UI.font_title, m.position + Vector2(22, 72), "%3d V" % int(_volts), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.55, 1.0, 0.45) if _volts < 50 else Color(1, 0.45, 0.35))
	if _zap > 0.0:
		o.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, _zap * 0.5))
		var p0 := _cap_sp()
		var pts := PackedVector2Array([p0])
		for k in 6:
			pts.append(p0 + Vector2(randf_range(-60, 60), -k * 50))
		o.draw_polyline(pts, Color(0.7, 0.85, 1.0, _zap), 4)
	if st == "dust" and _down:
		o.draw_circle(_pos, 30, Color(0.85, 0.9, 1.0, 0.25))
	if _check_t >= 0.0:
		var ok := _mistakes < 3
		var r := Rect2(size * 0.5 - Vector2(250, 80), Vector2(500, 160))
		o.draw_rect(r, Color(0, 0, 0, 0.8))
		o.draw_string(UI.font_title, r.position + Vector2(20, 48), tr("SV_RESULT_OK") if ok else tr("SV_RESULT_BAD"), HORIZONTAL_ALIGNMENT_LEFT, 460, 26, UI.GREEN if ok else UI.DANGER)
		var y := 86.0
		for n in _notes:
			o.draw_string(UI.font_bold, r.position + Vector2(20, y), tr(n), HORIZONTAL_ALIGNMENT_LEFT, 460, 17, Color(1, 0.85, 0.5))
			y += 26.0


func _draw_fan(o: Control, c: Vector2, rad: float, in_lid: bool) -> void:
	o.draw_circle(c, rad + 8, Color(0.05, 0.05, 0.06))
	for k in 7:
		var a := k * TAU / 7.0 + 0.2
		var pts := PackedVector2Array()
		for s in 6:
			var t := s / 5.0
			pts.append(c + Vector2(cos(a + t * 0.6), sin(a + t * 0.6)) * lerpf(rad * 0.3, rad, t))
		for s in 6:
			var t2 := 1.0 - s / 5.0
			pts.append(c + Vector2(cos(a + t2 * 0.6 + 0.45), sin(a + t2 * 0.6 + 0.45)) * lerpf(rad * 0.3, rad, t2))
		o.draw_colored_polygon(pts, Color(0.16, 0.16, 0.18))
	if not in_lid:
		for fd in _fan_dirt:
			if fd.a > 0.0:
				var a2 := float(fd.k) * TAU / 9.0
				o.draw_circle(c + Vector2(cos(a2), sin(a2)) * rad * 0.7, 16, Color(0.6, 0.56, 0.48, 0.8 * fd.a))
	o.draw_circle(c, rad * 0.3, Color(0.1, 0.1, 0.11))
	# hub sticker: peel it, a drop of oil into the bearing, stick it back
	var stc := Color(0.85, 0.85, 0.82)
	if _sticker == 1 or _sticker == 2:
		o.draw_circle(c, rad * 0.22, Color(0.3, 0.3, 0.32))
		o.draw_circle(c, rad * 0.07, Color(0.7, 0.6, 0.3) if _sticker == 2 else Color(0.1, 0.1, 0.1))
		o.draw_circle(c + Vector2(rad * 0.5, -rad * 0.3), rad * 0.2, stc)
	else:
		o.draw_circle(c, rad * 0.22, stc)
	if _hair > 0.0:
		for k in 5:
			o.draw_arc(c, rad * (0.3 + k * 0.02), k * 0.9, k * 0.9 + 4.5 * _hair, 24, Color(0.25, 0.18, 0.12, 0.9), 2.5)
	if _stage() == "fan" and not in_lid:
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		o.draw_arc(c, rad * 0.3 + 10 + pulse * 6, 0, TAU, 24, UI.GOLD, 3)


func _screw(o: Control, p: Vector2, out: bool, hold: float, sealed: bool) -> void:
	if out:
		o.draw_circle(p, 11, Color(0.05, 0.05, 0.06))
	else:
		o.draw_circle(p + Vector2(2, 3), 17, Color(0, 0, 0, 0.4))
		o.draw_circle(p, 17, Color("b8bec7"))
		var r := hold * TAU * 2.0
		o.draw_line(p + Vector2(cos(r), sin(r)) * 10, p - Vector2(cos(r), sin(r)) * 10, Color("4b5563"), 4)
		o.draw_line(p + Vector2(-sin(r), cos(r)) * 10, p - Vector2(-sin(r), cos(r)) * 10, Color("4b5563"), 4)
		if hold > 0.0:
			o.draw_arc(p, 26, -PI / 2, -PI / 2 + TAU * hold, 24, UI.WARN, 5)
	if sealed:
		o.draw_rect(Rect2(p - Vector2(34, 16), Vector2(68, 32)), Color(0.93, 0.93, 0.95))
		o.draw_rect(Rect2(p - Vector2(34, 16), Vector2(68, 32)), Color(0.8, 0.1, 0.1), false, 2)
		o.draw_string(UI.font_bold, p + Vector2(-28, 6), "VOID", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.8, 0.1, 0.1))
