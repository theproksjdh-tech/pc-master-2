extends Control
## A custom water-cooling loop, built the way it is really done:
## pick the parts (copper radiator for a copper block, the client's coolant) → plan the loop by dragging
## tubes between ports (the reservoir feeds the pump, the block's IN/OUT matter) → cut two tubes against the
## ruler and chamfer the ends → silicone cord, heat gun, bend to the template → push into the fittings and
## hand-tighten → unplug the board and the GPU, bridge PS_ON to ground with the PSU off → paper towels,
## fill the reservoir and prime the pump without running it dry → leak test: stop the pump, snug the dripping
## fitting → bleed the air by tilting and tapping → power on, load test, 1..3 stars.
##
## Contract: `done(ok)` is emitted exactly once; ok = fewer than 3 mistakes. `stars` (3..1, 0 on failure) is
## set before `done`. Records Progress "water_loop_done" and best "water_loop_stars" on success.
## Needs nothing from Game or Data. To hook into the full game: add an order type that opens this scene and,
## on done(true), pays the reward (scaled by `stars`); `inst.u` (optional) seeds the random layout.
## Translation keys: prefix WL_ (i18n/src/i18n_lab_water.py).

signal done(ok: bool)

const STEPS := ["parts", "plan", "cut", "bend", "fit", "power", "fill", "leak", "bleed", "test"]
const STEP_ICONS := ["package", "cable", "scissors", "flame", "wrench", "plug-zap", "droplet", "search", "wind", "gauge"]
const DW := 700.0
const DH := 940.0
const MAX_MISTAKES := 3

const COOLANT := {"blue": Color("1fa2ff"), "red": Color("ff4257"), "green": Color("2fd873"),
	"purple": Color("a561ff"), "orange": Color("ff9320")}
const BRASS := Color("d9ae5c")

# port positions of the case view (mirrored at random), where the tube leaves each port
const PORT_POS := {"res_out": Vector2(608, 556), "res_in": Vector2(608, 208), "pump_in": Vector2(608, 634),
	"pump_out": Vector2(540, 694), "cpu_in": Vector2(158, 316), "cpu_out": Vector2(248, 316),
	"rad_in": Vector2(532, 70), "rad_out": Vector2(532, 148)}
const PORT_DIR := {"res_out": Vector2(0, 1), "res_in": Vector2(0, -1), "pump_in": Vector2(0, -1),
	"pump_out": Vector2(-1, 0), "cpu_in": Vector2(0, -1), "cpu_out": Vector2(0, -1),
	"rad_in": Vector2(1, 0), "rad_out": Vector2(1, 0)}
const SOL_A := [["res_out", "pump_in"], ["pump_out", "cpu_in"], ["cpu_out", "rad_in"], ["rad_out", "res_in"]]
const SOL_B := [["res_out", "pump_in"], ["pump_out", "rad_in"], ["rad_out", "cpu_in"], ["cpu_out", "res_in"]]
# hand-tuned control points of the finished tubes (unmirrored)
const ROUTES := {
	"res_out>pump_in": [Vector2(608, 586), Vector2(608, 606)],
	"pump_out>cpu_in": [Vector2(300, 726), Vector2(96, 130)],
	"cpu_out>rad_in": [Vector2(248, 196), Vector2(640, 76)],
	"rad_out>res_in": [Vector2(590, 150), Vector2(608, 150)],
	"pump_out>rad_in": [Vector2(380, 694), Vector2(686, 90)],
	"rad_out>cpu_in": [Vector2(640, 190), Vector2(150, 140)],
	"cpu_out>res_in": [Vector2(262, 180), Vector2(560, 120)]}

# case view rects (unmirrored)
const R_MB := Rect2(36, 200, 446, 530)
const R_RAD := Rect2(44, 40, 452, 136)
const R_TANK := Rect2(496, 40, 64, 136)
const R_CPU := Rect2(114, 270, 176, 180)
const R_GPU := Rect2(52, 586, 420, 92)
const R_RES := Rect2(560, 222, 96, 318)
const R_PUMP := Rect2(538, 640, 132, 106)
const R_PSU := Rect2(28, 784, 644, 128)

# bend jig
const BP0 := Vector2(300, 540)
const BEND_R := 90.0
const BEND_FREE := 320.0
const BEND_X0 := 70.0
const ZONES := 5

# ruler: 0..300 mm
const RUL_X := 50.0
const PX_MM := 2.0

# 24-pin ATX: index 0..11 = pins 1..12 (bottom row), 12..23 = pins 13..24 (top row)
const PINS := ["3.3", "3.3", "GND", "5", "GND", "5", "GND", "PG", "5VSB", "12", "12", "3.3",
	"3.3", "-12", "GND", "PS_ON", "GND", "GND", "GND", "NC", "5", "5", "5", "GND"]
const PIN_COL := {"3.3": Color("ff8c1a"), "5": Color("e53935"), "GND": Color("20242c"), "PG": Color("9aa3b2"),
	"5VSB": Color("8e44d6"), "12": Color("ffd21f"), "-12": Color("2f6fe0"), "PS_ON": Color("19c35a"), "NC": Color("eef1f6")}

var mode := "water_loop"
var inst: Dictionary = {}
var points := 8
var stars := 0

var _rng := RandomNumberGenerator.new()
var _si := 0
var _sub := 0
var _t := 0.0
var _st := 0.0
var _down := false
var _pos := Vector2.ZERO
var _prev := Vector2.ZERO
var _start := Vector2.ZERO
var _moved := 0.0
var _press_t := 0.0
var _lock := 0.0
var _pend := Callable()
var _pend_t := 0.0
var _mistakes := 0
var _notes: Array = []
var _finished := false
var _emitted := false
var _area := Rect2()
var _xf := Transform2D.IDENTITY
var _art: Control
var _head: Control
var _bar: Control
var _lbl: Label
var _lbl_n: Label
var _star_box: HBoxContainer
var _tracker: Control
var _btn: Button
var _exit_box: Control
var _banner := ""
var _banner_col := Color.WHITE
var _banner_t := 0.0
var _fade := 0.0
var _shake := 0.0
var _fx: Array = []            # particles {p, v, g, life, max, col, r}
var _sb_cache := {}
var _glow_tex: Texture2D
var _snd_t := 0.0

# randomised layout
var _mirror := false
var _port := {}
var _pdir := {}
var _color_id := "blue"
var _coolant := Color("1fa2ff")
var _cu_left := true
var _bottles: Array = []
var _cuts: Array = []
var _bends: Array = []
var _fits: Array = []
var _leak_i := 0
var _leak_delay := 2.0
var _air_kinds: Array = []
var _traces: Array = []
var _temp_jit := 0.0

# parts
var _pick_rad := false
var _pick_col := false
var _rad_dead := false
var _dead_bottles: Array = []

# plan
var _links: Array = []
var _drag_port := ""
var _flow_t := -1.0

# cut
var _cut_i := 0
var _stock := 300.0
var _cut_x := 560.0
var _cutting := false
var _snip := 0.0
var _offcut: Dictionary = {}
var _burr: Array = []
var _reaming := false
var _ang_prev := 0.0
var _last_sec := -1

# bend
var _bend_i := 0
var _temps: Array = []
var _angle := 0.0
var _cord := 0.0
var _cord_in := false
var _cord_drag := false
var _gun := false
var _bending := false
var _burnt := 0.0
var _kink := 0.0
var _bent_ok := false
var _cold_told := false
var _end_angles: PackedFloat32Array = []

# fit
var _fit_i := 0
var _push := 0.0
var _pushing := false
var _grab := Vector2.ZERO
var _turn := 0.0
var _turning := false
var _crack := 0.0
var _was_green := false
var _turn_tick := 0.0
var _fit_in := 0.0

# power
var _p24 := 0.0
var _p8 := 0.0
var _plug_drag := ""
var _tips: Array = []          # {pos, pin}
var _tip_drag := -1
var _spark := 0.0
var _jumped := false

# fill / leak / bleed
var _towels: Array = [false, false, false, false]
var _towel_drag := false
var _level := 34.0
var _loop_fill := 0.0
var _loop_cap := 170.0
var _bottle_drag := false
var _bottle_off := Vector2.ZERO
var _pouring := false
var _pump := false
var _dry_t := 0.0
var _dry_counted := false
var _spill := 0.0
var _spill_counted := false
var _drip := 0.0
var _stain := 0.0
var _leak_fixed := false
var _tilt := 0.0
var _tilt_target := 0.0
var _air: Array = []           # {pos, kind, out}
var _travel: Array = []        # bubbles heading for the reservoir {d, speed, off, r}
var _loop_pts := PackedVector2Array()
var _loop_len := 0.0
var _rings: Array = []         # tap shockwaves {p, t}

# test
var _run_t := 0.0
var _hist: Array = []
var _cpu_t := 27.0
var _water_t := 23.0
var _final_cpu := 58.0
var _final_water := 31.0


func _ready() -> void:
	UI.load_fonts()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if inst.has("u"):
		_rng.seed = int(inst.u) * 4099 + 17
	else:
		_rng.randomize()
	_roll()
	_make_textures()
	_art = Control.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.draw.connect(_draw_art)
	add_child(_art)
	_build_header()
	_build_bar()
	_enter_step()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_ask_exit()


# ---------------------------------------------------------------- setup

func _shuffled(a: Array) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = b[i]
		b[i] = b[j]
		b[j] = tmp
	return b


func _roll() -> void:
	_mirror = _rng.randi() % 2 == 0
	for id in PORT_POS:
		_port[id] = _m(PORT_POS[id])
		var d: Vector2 = PORT_DIR[id]
		_pdir[id] = Vector2(-d.x, d.y) if _mirror else d
	var cols := _shuffled(COOLANT.keys())
	_color_id = cols[0]
	_coolant = COOLANT[_color_id]
	_bottles = _shuffled(cols.slice(0, 4))
	_cu_left = _rng.randi() % 2 == 0
	var a := _rng.randi_range(112, 156)
	var b := _rng.randi_range(184, 236)
	_cuts = _shuffled([a, b])
	_bends = _shuffled([45, 60, 90]).slice(0, 2)
	_fits = _shuffled(["res_out", "pump_out", "cpu_in", "rad_out"])
	_leak_i = _rng.randi() % 4
	_leak_delay = _rng.randf_range(1.3, 2.3)
	_loop_cap = _rng.randf_range(160.0, 195.0)
	_air_kinds = _shuffled(["tap", "left", "right"])
	_temp_jit = _rng.randf_range(0.0, 4.0)
	for i in 26:
		var x := _rng.randf_range(R_MB.position.x + 20, R_MB.end.x - 120)
		var y := _rng.randf_range(R_MB.position.y + 20, R_MB.end.y - 20)
		var l := _rng.randf_range(30, 110)
		_traces.append(PackedVector2Array([Vector2(x, y), Vector2(x + l, y), Vector2(x + l + 24, y + (24 if i % 2 == 0 else -24))]))
	# table: angle of the free end of the bent tube, for every degree of bend
	for deg in 136:
		var pts := _bend_shape(deg_to_rad(deg))
		var end: Vector2 = pts[pts.size() - 1]
		_end_angles.append(atan2(BP0.y - end.y, end.x - BP0.x))
	for i in ZONES:
		_temps.append(25.0)
	_tips = [{"pos": Vector2(240, 770), "pin": -1}, {"pos": Vector2(460, 770), "pin": -1}]


func _make_textures() -> void:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_glow_tex = ImageTexture.create_from_image(img)


func _build_header() -> void:
	var top := UI.mg_header(self)
	_head = top.get_parent()
	var row := UI.hbox(8)
	top.add_child(row)
	var tl := UI.title(tr("WL_TITLE"), 23)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(tl)
	_star_box = UI.hbox(1)
	for i in 3:
		_star_box.add_child(UI.icon("star-fill", UI.GOLD, 26))
	row.add_child(_star_box)
	_lbl_n = UI.label("", 19, UI.MUTED, false, UI.font_bold)
	row.add_child(_lbl_n)
	var x := UI.icon_button("x", _ask_exit, UI.CARD2, 56)
	x.name = "ExitButton"
	row.add_child(x)
	_lbl = UI.label("", 19, UI.TEXT, true, UI.font_bold)
	_lbl.custom_minimum_size.y = 80
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_lbl)


func _build_bar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 24, 8, 4))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_bottom = -12
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	_bar = bar
	var bv := UI.vbox(8)
	bar.add_child(bv)
	_tracker = Control.new()
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.custom_minimum_size.y = 46
	_tracker.draw.connect(_draw_tracker)
	bv.add_child(_tracker)
	_btn = UI.primary(tr("DONE"), _finish, 68, "check")
	_btn.visible = false
	bv.add_child(_btn)


func _ask_exit() -> void:
	if _finished:
		_finish()
		return
	if _exit_box:
		return
	_cancel_gesture()
	_exit_box = Control.new()
	_exit_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_exit_box)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.06, 0.1, 0.7)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_box.add_child(shade)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_box.add_child(cc)
	var card := UI.card(UI.PANEL, 24, 24)
	card.custom_minimum_size.x = 560
	cc.add_child(card)
	var v := UI.vbox(14)
	card.add_child(v)
	var q := UI.title(tr("WL_EXIT_Q"), 26)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(q)
	var stay := UI.button(tr("WL_STAY"), func():
		_exit_box.queue_free()
		_exit_box = null, UI.GREEN, 76, 24)
	stay.name = "StayButton"
	v.add_child(stay)
	var leave := UI.button(tr("WL_EXIT"), _leave, UI.CARD2, 70, 22)
	leave.name = "LeaveButton"
	v.add_child(leave)


func _leave() -> void:
	if _emitted:
		return
	_emitted = true
	done.emit(false)


func _finish() -> void:
	if _emitted or not _finished:
		return
	_emitted = true
	done.emit(_mistakes < MAX_MISTAKES)


# ---------------------------------------------------------------- flow of steps

func _stage() -> String:
	return STEPS[_si] if _si < STEPS.size() else "done"


func _enter_step() -> void:
	_sub = 0
	_st = 0.0
	_lbl_n.text = "%d / %d" % [mini(_si + 1, STEPS.size()), STEPS.size()]
	_update_stars()
	if _tracker:
		_tracker.queue_redraw()
	match _stage():
		"parts":
			_instr("WL_S_PARTS")
		"plan":
			_instr("WL_S_PLAN")
		"cut":
			_cut_i = 0
			_new_stock()
		"bend":
			_bend_i = 0
			_new_bend()
		"fit":
			_fit_i = 0
			_new_fit()
		"power":
			_instr("WL_S_UNPLUG")
		"fill":
			_instr("WL_S_TOWELS")
		"leak":
			_pump = true
			_instr("WL_S_LEAK_WATCH")
		"bleed":
			_pump = true
			_setup_air()
			_instr("WL_S_BLEED")
		"test":
			_pump = false
			_instr("WL_S_TEST")


func _advance() -> void:
	_cancel_gesture()
	_si += 1
	_fade = 1.0
	_lock = 0.45
	_banner_t = minf(_banner_t, 1.2)
	Sfx.play("coin")
	Sfx.vibrate(25)
	_enter_step()


func _later(sec: float, cb: Callable) -> void:
	_pend = cb
	_pend_t = sec
	_lock = maxf(_lock, sec + 0.3)
	_cancel_gesture()


func _cancel_gesture() -> void:
	_down = false
	_drag_port = ""
	_cutting = false
	_reaming = false
	_cord_drag = false
	_gun = false
	_bending = false
	_pushing = false
	_turning = false
	_plug_drag = ""
	_tip_drag = -1
	_towel_drag = false
	_bottle_drag = false
	_pouring = false


func _instr(key: String, args := {}) -> void:
	_lbl.text = tr(key).format(args)


func _update_stars() -> void:
	if not _star_box:
		return
	var left := MAX_MISTAKES - _mistakes
	for i in 3:
		var ic: Control = _star_box.get_child(i)
		ic.modulate = UI.GOLD if i < left else Color(0.55, 0.6, 0.7, 0.4)


func _say(text: String, col: Color) -> void:
	_banner = text
	_banner_col = col
	_banner_t = 3.2 if col == UI.DANGER else 2.4


func _mistake(msg: String, note: String, args := {}) -> void:
	_mistakes += 1
	if not _notes.has(note):
		_notes.append(note)
	_say(tr(msg).format(args), UI.DANGER)
	Sfx.play("bad")
	Sfx.vibrate(120)
	_shake = 0.35
	_update_stars()
	if _star_box.get_child_count() > 0:
		UI.bump(_star_box, 0.25)


func _hint(msg: String, args := {}) -> void:
	_say(tr(msg).format(args), UI.WARN)
	Sfx.play("flip")


func _good(msg: String, args := {}) -> void:
	_say(tr(msg).format(args), UI.GREEN)


# ---------------------------------------------------------------- coordinates

func _relayout() -> void:
	if size.x <= 0 or _head.size.y <= 0:
		return
	var top := _head.position.y + _head.size.y + 6.0
	var bottom := _bar.position.y - 6.0
	_area = Rect2(4, top, size.x - 8, maxf(100.0, bottom - top))
	var s := minf(_area.size.x / DW, _area.size.y / DH)
	_xf = Transform2D(0.0, Vector2(s, s), 0.0, _area.get_center() - Vector2(DW, DH) * 0.5 * s)


func _d2s(p: Vector2) -> Vector2:
	return _xf * p


func _s2d(p: Vector2) -> Vector2:
	return _xf.affine_inverse() * p


func _m(p: Vector2) -> Vector2:
	return Vector2(DW - p.x, p.y) if _mirror else p


func _mr(r: Rect2) -> Rect2:
	return Rect2(DW - r.end.x, r.position.y, r.size.x, r.size.y) if _mirror else r


# ---------------------------------------------------------------- input

func _gui_input(e: InputEvent) -> void:
	if _area.size == Vector2.ZERO or _finished:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if _lock > 0.0 or _exit_box:
				return
			_down = true
			_pos = _s2d(e.position)
			_prev = _pos
			_start = _pos
			_moved = 0.0
			_press_t = 0.0
			_press(_pos)
		elif _down:
			_down = false
			_pos = _s2d(e.position)
			_release(_pos)
	elif e is InputEventMouseMotion and _down:
		_prev = _pos
		_pos = _s2d(e.position)
		_moved += _prev.distance_to(_pos)
		_drag(_pos, _prev)


func _press(p: Vector2) -> void:
	match _stage():
		"parts": _press_parts(p)
		"plan": _press_plan(p)
		"cut": _press_cut(p)
		"bend": _press_bend(p)
		"fit": _press_fit(p)
		"power": _press_power(p)
		"fill": _press_fill(p)
		"leak": _press_leak(p)
		"test": _press_test(p)


func _drag(p: Vector2, prev: Vector2) -> void:
	match _stage():
		"cut": _drag_cut(p, prev)
		"bend": _drag_bend(p)
		"fit": _drag_fit(p, prev)
		"power": _drag_power(p)
		"leak":
			if _sub == 3:
				_twist(p)
		"bleed":
			if _moved > 24.0:
				_tilt_target = clampf((p.x - _start.x) / 8.0, -18.0, 18.0)


func _release(p: Vector2) -> void:
	match _stage():
		"plan": _release_plan(p)
		"cut": _release_cut(p)
		"bend": _release_bend(p)
		"fit": _release_fit()
		"power": _release_power()
		"fill": _release_fill(p)
		"leak":
			if _sub == 3 and _turning:
				_turning = false
				_release_leak_twist()
		"bleed": _release_bleed(p)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_t += delta
	_st += delta
	_relayout()
	if _area.size == Vector2.ZERO:
		return
	_lock = maxf(0.0, _lock - delta)
	_fade = maxf(0.0, _fade - delta * 2.6)
	_shake = maxf(0.0, _shake - delta)
	_banner_t = maxf(0.0, _banner_t - delta)
	_snip = maxf(0.0, _snip - delta)
	_spark = maxf(0.0, _spark - delta)
	_crack = maxf(0.0, _crack - delta)
	_spill = maxf(0.0, _spill - delta)
	_snd_t = maxf(0.0, _snd_t - delta)
	_fit_in = maxf(0.0, _fit_in - delta * 2.5)
	if _down:
		_press_t += delta
	if _pend_t > 0.0:
		_pend_t -= delta
		if _pend_t <= 0.0:
			var cb := _pend
			_pend = Callable()
			if cb.is_valid():
				cb.call()
	_tick_fx(delta)
	for rg in _rings:
		rg.t += delta
	_rings = _rings.filter(func(r): return r.t < 0.5)
	if _flow_t >= 0.0:
		_flow_t += delta
	if not _offcut.is_empty():
		_offcut.vy += 1400.0 * delta
		_offcut.y += _offcut.vy * delta
		_offcut.rot += delta * 1.6
		_offcut.a -= delta * 1.1
		if _offcut.a <= 0.0:
			_offcut = {}
	match _stage():
		"bend": _tick_bend(delta)
		"fill": _tick_fill(delta)
		"leak": _tick_leak(delta)
		"bleed": _tick_bleed(delta)
		"test": _tick_test(delta)
	_art.queue_redraw()
	if _tracker and _stage() != "done":
		_tracker.queue_redraw()


# ---------------------------------------------------------------- particles

func _burst(p: Vector2, col: Color, n := 14, speed := 160.0, grav := 420.0, r := 3.0) -> void:
	for i in n:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * randf_range(speed * 0.35, speed)
		var life := randf_range(0.35, 0.8)
		_fx.append({"p": p, "v": v, "g": grav, "life": life, "max": life, "col": col, "r": randf_range(r * 0.6, r * 1.4)})


func _tick_fx(delta: float) -> void:
	for f in _fx:
		f.life -= delta
		f.v.y += f.g * delta
		f.p += f.v * delta
	_fx = _fx.filter(func(f): return f.life > 0.0)


# ---------------------------------------------------------------- step 1: parts

func _rad_rect(i: int) -> Rect2:
	return Rect2(28 + i * 332, 300, 312, 316)


func _bottle_rect(i: int) -> Rect2:
	return Rect2(40 + i * 162, 650, 134, 270)


func _rad_is_cu(i: int) -> bool:
	return (i == 0) == _cu_left


func _press_parts(p: Vector2) -> void:
	for i in 2:
		if _rad_rect(i).has_point(p):
			if _pick_rad:
				return
			if _rad_is_cu(i):
				_pick_rad = true
				Sfx.play("snap")
				_burst(_rad_rect(i).get_center(), UI.GREEN, 18, 200.0)
			elif not _rad_dead:
				_rad_dead = true
				_mistake("WL_M_ALU", "WL_N_ALU")
			_check_parts()
			return
	for i in _bottles.size():
		if _bottle_rect(i).has_point(p):
			if _pick_col:
				return
			if _bottles[i] == _color_id:
				_pick_col = true
				Sfx.play("water")
				_burst(_bottle_rect(i).get_center(), _coolant, 18, 200.0)
			elif not _dead_bottles.has(i):
				_dead_bottles.append(i)
				_mistake("WL_M_COLOR", "WL_N_COLOR", {"color": tr("WL_C_" + _color_id.to_upper())})
			_check_parts()
			return


func _check_parts() -> void:
	if _pick_rad and _pick_col:
		_good("WL_M_PARTS_OK")
		_later(0.9, _advance)


# ---------------------------------------------------------------- step 2: plan the loop

func _linked(id: String) -> bool:
	for l in _links:
		if l[0] == id or l[1] == id:
			return true
	return false


func _port_at(p: Vector2, r: float) -> String:
	var best := ""
	var bd := r
	for id in _port:
		var d: float = _port[id].distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best


func _press_plan(p: Vector2) -> void:
	var id := _port_at(p, 58.0)
	if id == "":
		return
	if _linked(id):
		_hint("WL_M_BUSY")
		return
	_drag_port = id
	Sfx.play("click")


## where the loose end of a dragged tube is drawn: just above the finger
func _loose_end(p: Vector2) -> Vector2:
	return p + Vector2(0, -44)


func _snap_port(p: Vector2, skip: String) -> String:
	var best := ""
	var bd := 62.0
	for id in _port:
		if id == skip:
			continue
		var d: float = minf(_port[id].distance_to(_loose_end(p)), _port[id].distance_to(p))
		if d < bd:
			bd = d
			best = id
	return best


func _release_plan(p: Vector2) -> void:
	if _drag_port == "":
		return
	var a := _drag_port
	_drag_port = ""
	var b := _snap_port(p, a)
	if b == "" or _moved < 20.0:
		Sfx.play("flip")
		return
	_try_link(a, b)


func _subset(links: Array, sol: Array) -> bool:
	for l in links:
		var found := false
		for s in sol:
			if s[0] == l[0] and s[1] == l[1]:
				found = true
		if not found:
			return false
	return true


func _try_link(a: String, b: String) -> void:
	if a.get_slice("_", 0) == b.get_slice("_", 0):
		_hint("WL_M_SELF")
		return
	if _linked(b):
		_hint("WL_M_BUSY")
		return
	var a_out := a.ends_with("_out")
	var b_out := b.ends_with("_out")
	if a_out == b_out:
		if a_out and (a == "cpu_out" or b == "cpu_out"):
			# feeding the block through its outlet: the jet plate works backwards
			_mistake("WL_M_REVERSE", "WL_N_REVERSE")
		else:
			_hint("WL_M_FLOW")
		return
	var o := a if a_out else b
	var i := b if a_out else a
	var cand := _links.duplicate()
	cand.append([o, i])
	if not (_subset(cand, SOL_A) or _subset(cand, SOL_B)):
		if o == "res_out" or i == "pump_in":
			_mistake("WL_M_PUMP", "WL_N_ORDER")
		else:
			_mistake("WL_M_SKIP", "WL_N_ORDER")
		return
	_links.append([o, i])
	Sfx.play("snap")
	Sfx.vibrate(20)
	_burst(_port[a], _coolant, 8, 120.0, 0.0, 2.5)
	_burst(_port[b], _coolant, 8, 120.0, 0.0, 2.5)
	if _links.size() == 4:
		_flow_t = 0.0
		_good("WL_M_PLAN_OK")
		_later(1.7, _advance)


# ---------------------------------------------------------------- step 3: cut and chamfer

func _new_stock() -> void:
	_sub = 0
	_stock = 300.0
	_cut_x = RUL_X + 280.0 * PX_MM
	_instr("WL_S_CUT", {"mm": _cuts[_cut_i]})


func _cut_len() -> float:
	return (_cut_x - RUL_X) / PX_MM


func _press_cut(p: Vector2) -> void:
	if _sub == 0:
		if p.y > 260.0:
			_cutting = true
			_cut_x = clampf(p.x, RUL_X + 40.0, RUL_X + _stock * PX_MM - 4.0)
	else:
		_reaming = true
		_ang_prev = (p - _burr_c()).angle()
		_last_sec = -1


func _drag_cut(p: Vector2, _prev_p: Vector2) -> void:
	if _sub == 0 and _cutting:
		var old := int(_cut_len() / 10.0)
		_cut_x = clampf(p.x, RUL_X + 40.0, RUL_X + _stock * PX_MM - 4.0)
		if int(_cut_len() / 10.0) != old:
			Sfx.play_pitch("click", 1.6)
	elif _sub == 1 and _reaming:
		_ream(p)


func _release_cut(_p: Vector2) -> void:
	_reaming = false
	if _sub != 0 or not _cutting:
		return
	_cutting = false
	if _moved < 14.0 and _press_t < 0.35:
		_hint("WL_M_DRAGCUT")
		return
	_do_cut()


func _do_cut() -> void:
	var len_mm := _cut_len()
	var need: float = float(_cuts[_cut_i])
	var diff := len_mm - need
	_snip = 0.4
	Sfx.play("snap")
	Sfx.vibrate(30)
	_offcut = {"x0": _cut_x, "x1": RUL_X + _stock * PX_MM, "y": 0.0, "vy": -60.0, "rot": 0.0, "a": 1.0}
	_burst(Vector2(_cut_x, 450), Color(0.85, 0.92, 1.0), 10, 130.0)
	if diff < -5.5:
		_stock = len_mm
		_mistake("WL_M_SHORT", "WL_N_SHORT", {"mm": int(round(-diff))})
		_later(1.3, _new_stock)
	elif diff > 5.5:
		_stock = len_mm
		_cut_x = RUL_X + _stock * PX_MM - 14.0
		_hint("WL_M_LONG", {"mm": int(round(diff))})
	else:
		_stock = len_mm
		if absf(diff) <= 2.0:
			_good("WL_M_PERFECT", {"mm": int(round(len_mm))})
		else:
			_good("WL_M_FITS", {"mm": int(round(len_mm))})
		_later(1.0, _start_deburr)


func _start_deburr() -> void:
	_sub = 1
	_fade = 0.7
	_offcut = {}
	_burr = []
	for i in 24:
		_burr.append(2)
	_instr("WL_S_DEBURR")


func _burr_c() -> Vector2:
	return Vector2(350, 500)


func _ream(p: Vector2) -> void:
	var v := p - _burr_c()
	var r := v.length()
	if r < 60.0 or r > 340.0:
		return
	var a := v.angle()
	var d := wrapf(a - _ang_prev, -PI, PI)
	_ang_prev = a
	var n := maxi(1, int(absf(d) / 0.1))
	var hit := false
	for k in n:
		var aa := a - d * (1.0 - float(k + 1) / n)
		var sec := int(fposmod(aa, TAU) / TAU * 24.0) % 24
		if sec != _last_sec:
			_last_sec = sec
			if _burr[sec] > 0:
				_burr[sec] -= 1
				hit = true
	if hit:
		var rim := _burr_c() + Vector2(cos(a), sin(a)) * 178.0
		_burst(rim, Color(0.9, 0.95, 1.0, 0.95), 3, 110.0, 500.0, 2.6)
		if _snd_t <= 0.0:
			_snd_t = 0.09
			Sfx.play_pitch("flip", randf_range(1.1, 1.5))
	if _burr.all(func(x): return x <= 0):
		_reaming = false
		_good("WL_M_SMOOTH")
		Sfx.play("coin")
		_burst(_burr_c(), UI.GOLD, 26, 260.0, 200.0, 4.0)
		_later(0.9, _next_cut)


func _next_cut() -> void:
	_cut_i += 1
	if _cut_i >= _cuts.size():
		_advance()
	else:
		_fade = 0.7
		_new_stock()


# ---------------------------------------------------------------- step 4: heat and bend

func _new_bend() -> void:
	for i in ZONES:
		_temps[i] = 25.0
	_angle = 0.0
	_cord = 0.0
	_cord_in = false
	_burnt = 0.0
	_kink = 0.0
	_bent_ok = false
	_cold_told = false
	_instr("WL_S_CORD")


func _target() -> float:
	return float(_bends[_bend_i])


## points of the tube bent by `th` radians around the jig (arc length is taken from the free end)
func _bend_shape(th: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var x := BEND_X0
	while x < BP0.x:
		pts.append(Vector2(x, BP0.y))
		x += 16.0
	pts.append(BP0)
	var c := BP0 + Vector2(0, -BEND_R)
	var n := maxi(1, int(rad_to_deg(th) / 5.0))
	if th > 0.001:
		for i in range(1, n + 1):
			var a := th * i / n
			pts.append(c + Vector2(sin(a), cos(a)) * BEND_R)
	var last: Vector2 = pts[pts.size() - 1]
	var dir := Vector2(cos(th), -sin(th))
	var rest := maxf(40.0, BEND_FREE - BEND_R * th)
	var steps := int(rest / 16.0) + 1
	for i in range(1, steps + 1):
		pts.append(last + dir * rest * i / steps)
	return pts


func _zone_len() -> float:
	return BEND_R * deg_to_rad(_target())


func _cord_home() -> Vector2:
	return Vector2(124, 330)


func _bend_end() -> Vector2:
	var pts := _bend_shape(_angle)
	return pts[pts.size() - 1]


func _soft() -> float:
	var m: float = _temps[0]
	for v in _temps:
		m = minf(m, v)
	return m


func _hottest() -> float:
	var m: float = _temps[0]
	for v in _temps:
		m = maxf(m, v)
	return m


func _press_bend(p: Vector2) -> void:
	if _burnt > 0.0 or _kink > 0.0 or _bent_ok:
		return
	if not _cord_in and _cord == 0.0 and p.distance_to(_cord_home()) < 90.0:
		_cord_drag = true
		Sfx.play("click")
		return
	if p.distance_to(_bend_end()) < 84.0:
		_bending = true
		_cold_told = false
		return
	_gun = true


func _drag_bend(p: Vector2) -> void:
	if not _bending or _bent_ok:
		return
	if _soft() < 92.0:
		if not _cold_told:
			_cold_told = true
			_hint("WL_M_COLD")
		return
	var want := atan2(BP0.y - p.y, p.x - BP0.x)
	var best := 0
	var bd := 100.0
	for d in _end_angles.size():
		var diff := absf(_end_angles[d] - want)
		if diff < bd:
			bd = diff
			best = d
	var old := int(rad_to_deg(_angle) / 5.0)
	_angle = deg_to_rad(best)
	if int(rad_to_deg(_angle) / 5.0) != old:
		Sfx.play_pitch("click", 0.7)
	if not _cord_in and best > 16:
		# no silicone insert: the wall folds in on itself
		_kink = 1.6
		_bending = false
		_mistake("WL_M_KINK", "WL_N_KINK")
		_later(1.6, _new_bend)


func _release_bend(p: Vector2) -> void:
	if _cord_drag:
		_cord_drag = false
		var drop := p + Vector2(0, -30)
		if (drop.x < BP0.x + 20.0 and absf(drop.y - BP0.y) < 110.0) or (p.x < BP0.x + 20.0 and absf(p.y - BP0.y) < 110.0):
			_cord = 0.01
			Sfx.play("whoosh")
		else:
			Sfx.play("flip")
		return
	_gun = false
	if _bending:
		_bending = false
		var deg := rad_to_deg(_angle)
		if absf(deg - _target()) <= 7.0:
			_angle = deg_to_rad(_target())
			_bent_ok = true
			Sfx.play("snap")
			Sfx.vibrate(30)
			_good("WL_M_BENT")
			_burst(_bend_end(), UI.GOLD, 20, 220.0, 200.0, 4.0)
			_later(1.4, _next_bend)
		elif deg > 4.0:
			_hint("WL_M_ANGLE", {"a": int(round(deg)), "t": int(_target())})


func _next_bend() -> void:
	_bend_i += 1
	if _bend_i >= _bends.size():
		_advance()
	else:
		_fade = 0.7
		_new_bend()


func _tick_bend(delta: float) -> void:
	_kink = maxf(0.0, _kink - delta)
	_burnt = maxf(0.0, _burnt - delta)
	if _cord > 0.0 and _cord < 1.0:
		_cord = minf(1.0, _cord + delta * 1.8)
		if _cord >= 1.0:
			_cord_in = true
			Sfx.play("snap")
	if _bent_ok:
		return
	if _gun and _down and _burnt <= 0.0 and _kink <= 0.0:
		var hot := _pos + Vector2(0, -120)
		var dy := absf(hot.y - BP0.y)
		var zl := _zone_len()
		if dy < 120.0:
			var reach := clampf(1.0 - (dy - 40.0) / 80.0, 0.0, 1.0)
			for i in ZONES:
				var cx := BP0.x + (i + 0.5) * zl / ZONES
				var w := exp(-pow((hot.x - cx) / 46.0, 2.0)) * reach
				_temps[i] += delta * 88.0 * w
		if _snd_t <= 0.0:
			_snd_t = 0.22
			Sfx.play_pitch("whoosh", 0.75)
	for i in ZONES:
		if _temps[i] > 25.0:
			_temps[i] = maxf(25.0, _temps[i] - delta * (4.0 if _temps[i] < 90.0 else 6.5))
	if _hottest() >= 170.0 and _burnt <= 0.0:
		# PETG bubbles and clouds: the piece is scrap
		_burnt = 1.6
		_gun = false
		_mistake("WL_M_BURN", "WL_N_BURN")
		_burst(Vector2(BP0.x + _zone_len() * 0.5, BP0.y), Color(0.85, 0.85, 0.9, 0.8), 20, 90.0, -60.0, 5.0)
		_later(1.6, _new_bend)
	if _burnt <= 0.0 and _kink <= 0.0:
		if not _cord_in:
			_instr("WL_S_CORD")
		elif _soft() < 100.0:
			_instr("WL_S_HEAT")
		else:
			_instr("WL_S_BEND")


# ---------------------------------------------------------------- step 5: fittings

func _new_fit() -> void:
	_sub = 0
	_push = 0.0
	_turn = 0.0
	_crack = 0.0
	_was_green = false
	_instr("WL_S_PUSH")


## torque for the number of turns; the collar bites after about a third of a turn
func _torque(turn: float) -> float:
	return clampf((turn / TAU - 0.35) / 1.2, 0.0, 1.4)


func _push_x() -> float:
	# x of the tube end in the side view: 520 when out, 286 when fully seated
	return lerpf(520.0, 286.0, _push)


func _press_fit(p: Vector2) -> void:
	if _sub == 0:
		if p.x > _push_x() - 60.0 and absf(p.y - 500.0) < 200.0:
			_pushing = true
			_grab = p
	else:
		if p.distance_to(_twist_c()) < 330.0:
			_turning = true
			_ang_prev = (p - _twist_c()).angle()


func _drag_fit(p: Vector2, prev: Vector2) -> void:
	if _sub == 0 and _pushing:
		_push = clampf(_push + (prev.x - p.x) / 190.0, 0.0, 1.0)
		if _push >= 1.0:
			_pushing = false
			Sfx.play("snap")
			Sfx.vibrate(40)
			_burst(Vector2(300, 500), Color.WHITE, 10, 120.0, 0.0, 2.5)
			_later(0.6, _start_twist)
	elif _sub == 1:
		_twist(p)


func _start_twist() -> void:
	_sub = 1
	_turn = 0.0
	_fit_in = 1.0
	_was_green = false
	_instr("WL_S_TWIST")


func _twist_c() -> Vector2:
	return Vector2(350, 470)


func _twist(p: Vector2) -> void:
	if not _turning:
		return
	var v := p - _twist_c()
	if v.length() < 36.0:
		_ang_prev = v.angle()
		return
	var a := v.angle()
	var d := wrapf(a - _ang_prev, -PI, PI)
	_ang_prev = a
	if absf(d) > 1.4:
		return
	_turn = maxf(0.0, _turn + d)
	_turn_tick += absf(d)
	if _turn_tick > 0.45:
		_turn_tick = 0.0
		Sfx.play_pitch("screw", 0.8 + _torque(_turn) * 0.6)
		Sfx.vibrate(8)
	var tq := _torque(_turn)
	var green := tq >= 0.65 and tq <= 0.95
	if green and not _was_green:
		Sfx.play("pop")
		Sfx.vibrate(35)
	_was_green = green
	if tq >= 1.05:
		_turning = false
		_down = false
		_crack = 1.1
		_turn = 0.0 if _stage() == "fit" else _turns_for(0.4)
		_was_green = false
		_mistake("WL_M_OVERTIGHT", "WL_N_OVERTIGHT")
		_lock = 1.0


func _turns_for(tq: float) -> float:
	return (tq * 1.2 + 0.35) * TAU


func _release_fit() -> void:
	if _sub == 0:
		_pushing = false
		return
	if not _turning:
		return
	_turning = false
	var tq := _torque(_turn)
	if tq >= 0.65:
		_good("WL_M_TIGHT")
		Sfx.play("coin")
		_burst(_twist_c(), UI.GOLD, 24, 280.0, 100.0, 4.0)
		_later(0.9, _next_fit)
	elif _turn > 0.6:
		_hint("WL_M_MORE")


func _next_fit() -> void:
	_fit_i += 1
	if _fit_i >= _fits.size():
		_advance()
	else:
		_fade = 0.7
		_new_fit()


# ---------------------------------------------------------------- step 6: power for the pump only

func _p24_rect() -> Rect2:
	return Rect2(380 + _p24 * 150.0, 280, 74, 300)


func _p8_rect() -> Rect2:
	return Rect2(176, 640 - _p8 * 130.0, 150, 86)


func _pin_pos(i: int) -> Vector2:
	var row := 0 if i >= 12 else 1
	return Vector2(64 + (i % 12) * 52, 440 if row == 0 else 524)


func _press_power(p: Vector2) -> void:
	if _sub == 0:
		if _p24 < 1.0 and _p24_rect().grow(30).has_point(p):
			_plug_drag = "p24"
			_grab = p
		elif _p8 < 1.0 and _p8_rect().grow(30).has_point(p):
			_plug_drag = "p8"
			_grab = p
		return
	if _jumped or _spark > 0.0:
		return
	var best := -1
	var bd := 80.0
	for k in 2:
		var d: float = _tips[k].pos.distance_to(p)
		if d < bd:
			bd = d
			best = k
	if best >= 0:
		_tip_drag = best
		_tips[best].pin = -1
		_tips[best].pos = p + Vector2(0, -66)
		Sfx.play("click")


func _drag_power(p: Vector2) -> void:
	if _sub == 0:
		if _plug_drag == "p24":
			_p24 = clampf((p.x - _grab.x) / 150.0, 0.0, 1.0)
		elif _plug_drag == "p8":
			_p8 = clampf((_grab.y - p.y) / 130.0, 0.0, 1.0)
	elif _tip_drag >= 0:
		_tips[_tip_drag].pos = p + Vector2(0, -66)


func _pin_near(p: Vector2, skip_tip: int) -> int:
	var best := -1
	var bd := 34.0
	var taken: int = _tips[1 - skip_tip].pin
	for i in PINS.size():
		if i == taken:
			continue
		var d := _pin_pos(i).distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _release_power() -> void:
	if _sub == 0:
		if _plug_drag == "p24":
			if _p24 >= 0.8:
				_p24 = 1.0
				Sfx.play("pop")
			else:
				_p24 = 0.0
		elif _plug_drag == "p8":
			if _p8 >= 0.8:
				_p8 = 1.0
				Sfx.play("pop")
			else:
				_p8 = 0.0
		_plug_drag = ""
		if _p24 >= 1.0 and _p8 >= 1.0:
			_good("WL_M_UNPLUGGED")
			_later(1.0, _start_jumper)
		return
	if _tip_drag < 0:
		return
	var k := _tip_drag
	_tip_drag = -1
	var pin := _pin_near(_tips[k].pos, k)
	if pin < 0:
		_tips[k].pos = Vector2(240 if k == 0 else 460, 770)
		Sfx.play("flip")
		return
	_tips[k].pin = pin
	_tips[k].pos = _pin_pos(pin)
	Sfx.play("snap")
	Sfx.vibrate(20)
	if _tips[0].pin >= 0 and _tips[1].pin >= 0:
		_lock = 0.7
		_later(0.55, _check_jumper)


func _start_jumper() -> void:
	_sub = 1
	_fade = 0.8
	_instr("WL_S_JUMPER")


func _is_rail(n: String) -> bool:
	return n in ["3.3", "5", "12", "-12", "5VSB"]


func _check_jumper() -> void:
	var a: String = PINS[_tips[0].pin]
	var b: String = PINS[_tips[1].pin]
	if (a == "PS_ON" and b == "GND") or (b == "PS_ON" and a == "GND"):
		_jumped = true
		Sfx.play("power")
		Sfx.vibrate(60)
		_good("WL_M_JUMPED")
		_burst(_tips[0].pos, UI.GREEN, 14, 160.0, 0.0, 3.0)
		_burst(_tips[1].pos, UI.GREEN, 14, 160.0, 0.0, 3.0)
		_later(1.8, _advance)
		return
	var short := (_is_rail(a) and b == "GND") or (_is_rail(b) and a == "GND") or (_is_rail(a) and _is_rail(b) and a != b)
	if short:
		_spark = 1.0
		for t in _tips:
			_burst(t.pos, Color(1.0, 0.85, 0.3), 24, 340.0, 300.0, 4.0)
		Sfx.play("power")
		_mistake("WL_M_RAIL", "WL_N_RAIL")
		_later(1.1, _reset_tips)
	else:
		_hint("WL_M_NOTHING")
		_later(0.9, _reset_tips)


func _reset_tips() -> void:
	_tips = [{"pos": Vector2(240, 770), "pin": -1}, {"pos": Vector2(460, 770), "pin": -1}]


# ---------------------------------------------------------------- step 7: towels, filling, priming

func _towel_spot(i: int) -> Vector2:
	var id: String = _fits[i]
	var off := {"res_out": Vector2(0, 46), "pump_out": Vector2(-44, 52), "cpu_in": Vector2(14, 174), "rad_out": Vector2(-14, 62)}
	var o: Vector2 = off[id]
	return _port[id] + Vector2(-o.x if _mirror else o.x, o.y)


func _towel_stack() -> Vector2:
	return _m(Vector2(440, 848))


func _switch_rect() -> Rect2:
	return _mr(Rect2(66, 808, 150, 90))


func _bottle_home() -> Vector2:
	return _m(Vector2(440, 330))


func _bottle_at() -> Vector2:
	if _bottle_drag:
		return _pos + _bottle_off
	return _bottle_home()


## the bottle pours when it is held anywhere around this spot, beside and above the filler cap
func _pour_zone() -> Vector2:
	var side := 1.0 if _fill_port().x > _bottle_home().x else -1.0
	return _fill_port() + Vector2(-side * 62.0, -40.0)


## the neck of the bottle: it tips towards the filler cap while pouring
func _bottle_mouth() -> Vector2:
	return _bottle_at() + Vector2(0, -88).rotated(_bottle_tilt())


func _bottle_tilt() -> float:
	if not _bottle_drag:
		return 0.0
	var side := 1.0 if _fill_port().x > _bottle_home().x else -1.0
	var near := clampf((150.0 - _bottle_at().distance_to(_pour_zone())) / 70.0, 0.0, 1.0)
	return side * 1.85 * near


func _fill_port() -> Vector2:
	var r := _mr(R_RES)
	return Vector2(r.get_center().x, r.position.y - 26)


func _press_fill(p: Vector2) -> void:
	if _sub == 0:
		if p.distance_to(_towel_stack()) < 90.0:
			_towel_drag = true
			Sfx.play("flip")
		return
	if _switch_rect().grow(16).has_point(p):
		_pump = true
		_dry_counted = false
		Sfx.play("click")
		Sfx.vibrate(20)
	elif Rect2(_bottle_at() - Vector2(56, 100), Vector2(112, 190)).has_point(p):
		_bottle_drag = true
		_spill_counted = false
		_bottle_off = _bottle_at() - p
		# lift the bottle above the finger so the neck stays visible
		if _bottle_off.y > -40.0:
			_bottle_off.y = -40.0
		Sfx.play("click")


func _release_fill(p: Vector2) -> void:
	if _towel_drag:
		_towel_drag = false
		for i in 4:
			if not _towels[i] and _towel_spot(i).distance_to(p + Vector2(0, -36)) < 90.0:
				_towels[i] = true
				Sfx.play("snap")
				break
		if _towels.all(func(x): return x):
			_sub = 1
			_instr("WL_S_FILL")
		return
	if _sub == 1:
		_pump = false
		_bottle_drag = false
		_pouring = false


func _tick_fill(delta: float) -> void:
	if _sub != 1:
		return
	if _pend_t > 0.0:
		return
	_pouring = _bottle_drag and _bottle_at().distance_to(_pour_zone()) < 92.0
	if _pouring:
		_level += 40.0 * delta
		if _snd_t <= 0.0:
			_snd_t = 0.2
			Sfx.play_pitch("water", randf_range(0.9, 1.15))
		if _level > 100.0:
			_level = 100.0
			_spill = 1.2
			_burst(_fill_port(), _coolant, 30, 220.0, 700.0, 4.0)
			if not _spill_counted:
				_spill_counted = true
				_mistake("WL_M_OVERFLOW", "WL_N_OVERFLOW")
	if _pump:
		if _loop_fill < 1.0:
			var move := minf(30.0 * delta, maxf(0.0, _level - 4.0))
			_level -= move
			_loop_fill = minf(1.0, _loop_fill + move / _loop_cap)
		if _snd_t <= 0.0:
			_snd_t = 0.25
			Sfx.play_pitch("water", 0.55 if _level > 8.0 or _loop_fill >= 1.0 else 1.8)
		if _level <= 8.0 and _loop_fill < 1.0:
			_dry_t += delta
			if _dry_t > 1.0 and not _dry_counted:
				_dry_counted = true
				_pump = false
				_down = false
				_dry_t = 0.0
				_mistake("WL_M_DRY", "WL_N_DRY")
		else:
			_dry_t = 0.0
	else:
		_dry_t = 0.0
	if _loop_fill >= 1.0:
		if _level < 50.0:
			_instr("WL_S_TOPUP")
		elif not _pouring:
			_pump = false
			_bottle_drag = false
			_good("WL_M_FILLED")
			Sfx.play("coin")
			_later(1.3, _advance)


# ---------------------------------------------------------------- step 8: leak test

func _leak_port() -> String:
	return _fits[_leak_i]


func _leaking() -> bool:
	return _stage() == "leak" and _pump and not _leak_fixed and _st > _leak_delay


func _press_leak(p: Vector2) -> void:
	match _sub:
		0, 1:
			if _switch_rect().grow(16).has_point(p):
				if _sub == 0:
					_hint("WL_M_WAIT")
					return
				_pump = false
				_sub = 2
				Sfx.play("click")
				Sfx.vibrate(30)
				_instr("WL_S_LEAK_FIND")
			else:
				for i in 4:
					if _port[_fits[i]].distance_to(p) < 56.0:
						_hint("WL_M_STOPFIRST")
		2:
			for i in 4:
				if _port[_fits[i]].distance_to(p) < 60.0:
					if i == _leak_i:
						_sub = 3
						_turn = _turns_for(0.42)
						_fit_in = 1.0
						_was_green = false
						_lock = 0.35
						_down = false
						Sfx.play("open")
						_instr("WL_S_LEAK_TIGHTEN")
					else:
						_hint("WL_M_DRYSPOT")
					return
			if _switch_rect().grow(16).has_point(p):
				_hint("WL_M_FIXFIRST")
		3:
			if p.distance_to(_twist_c()) < 330.0:
				_turning = true
				_ang_prev = (p - _twist_c()).angle()
		4:
			if _switch_rect().grow(16).has_point(p):
				_pump = true
				_sub = 5
				_st = 0.0
				Sfx.play("click")
				Sfx.vibrate(30)
				_instr("WL_S_LEAK_CHECK")


func _release_leak_twist() -> void:
	var tq := _torque(_turn)
	if tq >= 0.65:
		_leak_fixed = true
		_good("WL_M_TIGHT")
		Sfx.play("coin")
		_burst(_twist_c(), UI.GOLD, 24, 280.0, 100.0, 4.0)
		_later(0.9, _leak_back)
	else:
		_hint("WL_M_MORE")


func _leak_back() -> void:
	_sub = 4
	_fade = 0.8
	_drip = 0.0
	_instr("WL_S_LEAK_ON")


func _tick_leak(delta: float) -> void:
	if _leaking():
		_drip = fmod(_drip + delta * 1.3, 1.0)
		if _sub == 0:
			_sub = 1
			Sfx.play_pitch("pop", 0.6)
			_instr("WL_S_LEAK_OFF")
		if _drip < delta * 1.3:
			_stain = minf(1.0, _stain + 0.34)
			Sfx.play_pitch("pop", 0.55)
			_burst(_towel_spot(_leak_i) + Vector2(0, -6), _coolant, 5, 70.0, 300.0, 2.5)
	if _pump and _snd_t <= 0.0:
		_snd_t = 0.6
		Sfx.play_pitch("water", 0.5)
	if _sub == 5 and _pump and _st > 2.6 and _pend_t <= 0.0:
		_good("WL_M_DRY_OK")
		Sfx.play("win")
		_later(1.2, _advance)


# ---------------------------------------------------------------- step 9: bleeding the air

func _setup_air() -> void:
	_build_loop_path()
	_air = []
	_travel = []
	var spots := [_m(Vector2(250, 110)), _mr(R_CPU).get_center() + Vector2(0, 38), _tube_mid()]
	for i in 3:
		_air.append({"pos": spots[i], "kind": _air_kinds[i], "out": false})


func _tube_mid() -> Vector2:
	# the middle of the longest tube
	var best := PackedVector2Array()
	var bl := 0.0
	for l in _links:
		var pts := _route(l[0], l[1])
		var ln := _path_len(pts)
		if ln > bl:
			bl = ln
			best = pts
	if best.is_empty():
		return Vector2(350, 600)
	return _path_at(best, bl * 0.42)


func _build_loop_path() -> void:
	var pts := PackedVector2Array()
	var at := "res_out"
	for k in 5:
		var to := ""
		for l in _links:
			if l[0] == at:
				to = l[1]
		if to == "":
			break
		pts.append_array(_route(at, to))
		if to == "res_in":
			break
		at = to.get_slice("_", 0) + "_out"
	if pts.is_empty():
		pts = PackedVector2Array([_port.res_out, _port.res_in])
	_loop_pts = pts
	_loop_len = _path_len(pts)


func _nearest_d(p: Vector2) -> float:
	var best := 0.0
	var bd := 1e9
	var d := 0.0
	for i in range(1, _loop_pts.size()):
		var a := _loop_pts[i - 1]
		var b := _loop_pts[i]
		var mid := (a + b) * 0.5
		var dist := mid.distance_to(p)
		var seg := a.distance_to(b)
		if dist < bd:
			bd = dist
			best = d + seg * 0.5
		d += seg
	return best


func _release_air(a: Dictionary) -> void:
	a.out = true
	Sfx.play_pitch("water", 1.5)
	Sfx.vibrate(30)
	var d0 := _nearest_d(a.pos)
	for i in 14:
		_travel.append({"d": d0 - i * 7.0, "speed": randf_range(250.0, 330.0), "from": a.pos,
			"mix": 0.0, "r": randf_range(3.5, 8.0), "off": randf_range(-6.0, 6.0), "pop": 0.0})


func _release_bleed(p: Vector2) -> void:
	_tilt_target = 0.0
	if _moved > 24.0 or _press_t > 0.6:
		return
	# a tap on the case: knock the bubbles loose
	_rings.append({"p": p, "t": 0.0})
	Sfx.play("box")
	Sfx.vibrate(25)
	_shake = 0.18
	var hit := false
	for a in _air:
		if not a.out and a.kind == "tap" and a.pos.distance_to(p) < 110.0:
			_release_air(a)
			hit = true
	if not hit:
		for a in _air:
			if not a.out and a.kind != "tap" and a.pos.distance_to(p) < 110.0:
				_hint("WL_M_TILT_L" if a.kind == "left" else "WL_M_TILT_R")


func _tick_bleed(delta: float) -> void:
	_tilt = lerpf(_tilt, _tilt_target if _down else 0.0, clampf(delta * 9.0, 0.0, 1.0))
	for a in _air:
		if a.out:
			continue
		if (a.kind == "left" and _tilt < -11.0) or (a.kind == "right" and _tilt > 11.0):
			_release_air(a)
	var alive: Array = []
	for b in _travel:
		b.mix = minf(1.0, b.mix + delta * 4.0)
		if b.pop > 0.0:
			b.pop -= delta
			if b.pop > 0.0:
				alive.append(b)
			continue
		b.d += b.speed * delta
		if b.d >= _loop_len:
			b.pop = 0.6
			if randf() < 0.35:
				Sfx.play_pitch("pop", randf_range(1.5, 2.2))
		alive.append(b)
	_travel = alive
	if _snd_t <= 0.0:
		_snd_t = 0.6
		Sfx.play_pitch("water", 0.5)
	if _pend_t <= 0.0 and _travel.is_empty() and not _air.is_empty() and _air.all(func(a): return a.out):
		_good("WL_M_NOAIR")
		Sfx.play("coin")
		_later(1.4, _advance)


# ---------------------------------------------------------------- step 10: load test and result

func _power_c() -> Vector2:
	return Vector2(350, 848)


func _press_test(p: Vector2) -> void:
	if _sub == 0 and p.distance_to(_power_c()) < 80.0:
		_sub = 1
		_run_t = 0.0
		_hist = []
		_pump = true
		Sfx.play("power")
		Sfx.vibrate(60)
		_burst(_power_c(), UI.ACCENT2, 20, 240.0, 0.0, 3.0)
		_final_cpu = 55.0 + _temp_jit + _mistakes * 8.0
		_final_water = 30.0 + _temp_jit * 0.6 + _mistakes * 2.5
		if _mistakes >= MAX_MISTAKES:
			_final_cpu = 93.0 + _temp_jit
			_final_water = 44.0
		_instr("WL_S_RUN")


func _tick_test(delta: float) -> void:
	if _sub < 1:
		return
	_run_t += delta
	var k := 1.0 - exp(-_run_t * 1.05)
	_cpu_t = lerpf(27.0, _final_cpu, k)
	_water_t = lerpf(23.0, _final_water, 1.0 - exp(-_run_t * 0.75))
	if _hist.size() * 0.08 < _run_t and _hist.size() < 70:
		_hist.append([_cpu_t, _water_t])
	if _snd_t <= 0.0:
		_snd_t = 0.55
		Sfx.play_pitch("whoosh", 0.5)
	if _sub == 1 and _run_t > 5.0:
		_sub = 2
		_cpu_t = _final_cpu
		_water_t = _final_water
		_result()


func _result() -> void:
	stars = clampi(MAX_MISTAKES - _mistakes, 0, 3)
	_finished = true
	_cancel_gesture()
	var ok := _mistakes < MAX_MISTAKES
	_instr("WL_S_RESULT" if ok else "WL_S_FAIL")
	if ok:
		Progress.add("water_loop_done")
		Progress.best("water_loop_stars", stars)
		Sfx.play("win")
		Sfx.vibrate(80)
		for i in stars:
			_burst(Vector2(230 + i * 120, 410), UI.GOLD, 18, 260.0, 260.0, 4.0)
	else:
		Sfx.play("bad")
	_btn.visible = true
	_fade = 0.0
	UI.pop_in(_btn)


# ================================================================ drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d1420"))
	if _area.size == Vector2.ZERO:
		return
	draw_rect(_area, Color("121b2c"))


func _draw_art() -> void:
	if _area.size == Vector2.ZERO:
		return
	var o := _art
	var shake := Vector2.ZERO
	if _shake > 0.0:
		shake = Vector2(sin(_t * 71.0), cos(_t * 53.0)) * 7.0 * _shake / 0.35
	var base := _xf
	base.origin += shake
	o.draw_set_transform_matrix(base)
	match _stage():
		"parts": _draw_parts(o)
		"plan": _draw_plan(o)
		"cut":
			if _sub == 0:
				_draw_cut(o)
			else:
				_draw_deburr(o)
		"bend": _draw_bend(o)
		"fit": _draw_fit(o, base)
		"power":
			if _sub == 0:
				_draw_unplug(o)
			else:
				_draw_jumper(o)
		"fill": _draw_fill(o, base)
		"leak":
			if _sub == 3:
				_draw_leak_twist(o, base)
			else:
				_draw_leak(o, base)
		"bleed": _draw_bleed(o, base)
		_: _draw_test(o, base)
	o.draw_set_transform_matrix(base)
	for f in _fx:
		var a: float = clampf(f.life / f.max * 1.4, 0.0, 1.0)
		o.draw_circle(f.p, f.r, Color(f.col, f.col.a * a))
	_draw_banner(o)
	o.draw_set_transform_matrix(Transform2D.IDENTITY)
	if _fade > 0.0:
		o.draw_rect(_area, Color(0.07, 0.1, 0.17, _fade))


func _draw_tracker() -> void:
	var o := _tracker
	var n := STEPS.size()
	var w := o.size.x
	var step := w / n
	var r := minf(20.0, step * 0.42)
	var cy := o.size.y * 0.5
	o.draw_line(Vector2(step * 0.5, cy), Vector2(w - step * 0.5, cy), Color(0.6, 0.66, 0.78, 0.4), 4)
	o.draw_line(Vector2(step * 0.5, cy), Vector2(step * (mini(_si, n - 1) + 0.5), cy), UI.GREEN, 4)
	for i in n:
		var c := Vector2(step * (i + 0.5), cy)
		var col := UI.CARD2
		var ic := Color(0.45, 0.5, 0.62)
		if i < _si or (_finished and _mistakes < MAX_MISTAKES):
			col = UI.GREEN
			ic = Color.WHITE
		elif i == _si:
			col = UI.ACCENT
			ic = Color.WHITE
			o.draw_circle(c, r + 4.0 + sin(_t * 5.0) * 1.5, Color(UI.ACCENT, 0.3), true, -1.0, true)
		o.draw_circle(c, r, col, true, -1.0, true)
		var tex := Icons.tex(STEP_ICONS[i], 48)
		o.draw_texture_rect(tex, Rect2(c - Vector2(12, 12), Vector2(24, 24)), false, ic)


# ---------------------------------------------------------------- primitives

func _box(o: CanvasItem, r: Rect2, col: Color, radius := 12, border := Color(0, 0, 0, 0), bw := 0, shadow := 0) -> void:
	var key := "%s|%d|%s|%d|%d" % [col.to_html(), radius, border.to_html(), bw, shadow]
	var sb: StyleBoxFlat = _sb_cache.get(key)
	if not sb:
		sb = StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(radius)
		sb.anti_aliasing = true
		if bw > 0:
			sb.border_color = border
			sb.set_border_width_all(bw)
		if shadow > 0:
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = shadow
			sb.shadow_offset = Vector2(0, shadow * 0.45)
		_sb_cache[key] = sb
	o.draw_style_box(sb, r)


func _vgrad(o: CanvasItem, r: Rect2, c1: Color, c2: Color) -> void:
	o.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c1, c1, c2, c2]))


func _hgrad(o: CanvasItem, r: Rect2, c1: Color, c2: Color) -> void:
	o.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c1, c2, c2, c1]))


## a shiny cylinder seen from the side (vertical axis)
func _cyl(o: CanvasItem, r: Rect2, base: Color) -> void:
	var a := base.darkened(0.45)
	var b := base.lightened(0.3)
	var m := r.position.x + r.size.x * 0.36
	_hgrad(o, Rect2(r.position, Vector2(m - r.position.x, r.size.y)), a, b)
	_hgrad(o, Rect2(Vector2(m, r.position.y), Vector2(r.end.x - m, r.size.y)), b, a)


func _glow(o: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	o.draw_texture_rect(_glow_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


func _txt(o: CanvasItem, p: Vector2, text: String, sz: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, max_w := -1.0, font: Font = null) -> void:
	var f: Font = font if font else UI.font_bold
	var s := sz
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	while max_w > 0.0 and w > max_w and s > 11:
		s -= 1
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var x := p.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	o.draw_string(f, Vector2(x, p.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)


## rounded label centred on `c`
func _pill(o: CanvasItem, c: Vector2, text: String, sz: int, bg: Color, fg: Color, max_w := 260.0) -> void:
	var f := UI.font_bold
	var s := sz
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	while w > max_w and s > 11:
		s -= 1
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var h := s * 1.5
	var r := Rect2(c - Vector2(w * 0.5 + 12, h * 0.5), Vector2(w + 24, h))
	r.position.x = clampf(r.position.x, 6.0, DW - 6.0 - r.size.x)
	_box(o, r, bg, int(h * 0.5))
	o.draw_string(f, Vector2(r.position.x + 12, r.position.y + h * 0.5 + s * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, fg)


func _arrow(o: CanvasItem, a: Vector2, b: Vector2, col: Color, w := 7.0) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	o.draw_line(a, b - d * w * 2.0, col, w, true)
	o.draw_colored_polygon(PackedVector2Array([b, b - d * w * 2.6 + n * w * 1.6, b - d * w * 2.6 - n * w * 1.6]), col)


func _dashed(o: CanvasItem, pts: PackedVector2Array, col: Color, w: float, dash := 14.0, gap := 10.0, phase := 0.0) -> void:
	var total := _path_len(pts)
	var d := fmod(phase, dash + gap) - (dash + gap)
	while d < total:
		var a := maxf(0.0, d)
		var b := minf(total, d + dash)
		if b > a:
			var seg := PackedVector2Array([_path_at(pts, a)])
			var mid := (a + b) * 0.5
			seg.append(_path_at(pts, mid))
			seg.append(_path_at(pts, b))
			o.draw_polyline(seg, col, w, true)
		d += dash + gap


func _bezier(a: Vector2, c1: Vector2, c2: Vector2, b: Vector2, n := 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		var u := 1.0 - t
		pts.append(a * u * u * u + c1 * 3.0 * u * u * t + c2 * 3.0 * u * t * t + b * t * t * t)
	return pts


func _path_len(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l


func _path_at(pts: PackedVector2Array, d: float) -> Vector2:
	if d <= 0.0:
		return pts[0]
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if d <= seg:
			return pts[i - 1].lerp(pts[i], d / maxf(seg, 0.001))
		d -= seg
	return pts[pts.size() - 1]


func _path_part(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if d <= 0.0:
		return out
	out.append(pts[0])
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if d <= seg:
			out.append(pts[i - 1].lerp(pts[i], d / maxf(seg, 0.001)))
			break
		out.append(pts[i])
		d -= seg
	return out


func _offset_path(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var a := pts[maxi(0, i - 1)]
		var b := pts[mini(pts.size() - 1, i + 1)]
		var d := (b - a).normalized()
		out.append(pts[i] + Vector2(-d.y, d.x) * off)
	return out


## the finished (or planned) route of one tube
func _route(a: String, b: String) -> PackedVector2Array:
	var key := a + ">" + b
	var pa: Vector2 = _port[a]
	var pb: Vector2 = _port[b]
	if ROUTES.has(key):
		var c: Array = ROUTES[key]
		return _bezier(pa, _m(c[0]), _m(c[1]), pb)
	var h := clampf(pa.distance_to(pb) * 0.45, 40.0, 200.0)
	return _bezier(pa, pa + _pdir[a] * h, pb + _pdir[b] * h, pb)


## a clear rigid tube with coolant inside; `fill` is the filled share of its length from the start
func _tube(o: CanvasItem, pts: PackedVector2Array, w: float, col: Color, fill := 1.0, flow := false, alpha := 1.0) -> void:
	if pts.size() < 2:
		return
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(5, 7))
	o.draw_polyline(shadow, Color(0, 0, 0, 0.32 * alpha), w + 2.0, true)
	o.draw_polyline(pts, Color(0.62, 0.74, 0.92, 0.3 * alpha), w, true)
	var total := _path_len(pts)
	if fill > 0.0:
		var part := pts if fill >= 1.0 else _path_part(pts, total * fill)
		if part.size() >= 2:
			o.draw_polyline(part, Color(col, 0.95 * alpha), w * 0.68, true)
			o.draw_polyline(part, Color(col.lightened(0.45), 0.55 * alpha), w * 0.2, true)
			if flow:
				var d := fmod(_t * 90.0, 34.0)
				var lim := _path_len(part)
				while d < lim:
					o.draw_circle(_path_at(part, d), w * 0.13, Color(1, 1, 1, 0.75 * alpha))
					d += 34.0
	o.draw_polyline(_offset_path(pts, -w * 0.27), Color(1, 1, 1, 0.45 * alpha), w * 0.13, true)
	o.draw_polyline(_offset_path(pts, w * 0.46), Color(0.8, 0.88, 1.0, 0.35 * alpha), 1.6, true)
	o.draw_polyline(_offset_path(pts, -w * 0.46), Color(0.8, 0.88, 1.0, 0.35 * alpha), 1.6, true)


# ---------------------------------------------------------------- hardware

func _fan(o: CanvasItem, c: Vector2, r: float, ang: float, lit: float) -> void:
	_box(o, Rect2(c - Vector2(r + 6, r + 6), Vector2(r + 6, r + 6) * 2.0), Color("161c29"), 14, Color("2a3348"), 2)
	o.draw_circle(c, r, Color("070a10"), true, -1.0, true)
	if lit > 0.0:
		_glow(o, c, r * 1.5, Color(_coolant, 0.28 * lit))
	for k in 9:
		var a := ang + k * TAU / 9.0
		var pts := PackedVector2Array()
		for s in 5:
			var t := s / 4.0
			var rr := lerpf(r * 0.3, r * 0.92, t)
			pts.append(c + Vector2(cos(a + t * 0.55), sin(a + t * 0.55)) * rr)
		for s in 5:
			var t2 := 1.0 - s / 4.0
			var rr2 := lerpf(r * 0.3, r * 0.92, t2)
			pts.append(c + Vector2(cos(a + t2 * 0.45 + 0.4), sin(a + t2 * 0.45 + 0.4)) * rr2)
		o.draw_colored_polygon(pts, Color(0.55, 0.65, 0.82, 0.34) if lit <= 0.0 else Color(0.75, 0.85, 1.0, 0.3))
	o.draw_arc(c, r, 0, TAU, 40, Color(_coolant, 0.25 + 0.65 * lit), 4.0, true)
	o.draw_circle(c, r * 0.3, Color("39435a"), true, -1.0, true)
	o.draw_circle(c, r * 0.22, Color("aab6cc"), true, -1.0, true)
	o.draw_circle(c, r * 0.1, Color("39435a"), true, -1.0, true)


func _draw_case_shell(o: CanvasItem) -> void:
	_box(o, Rect2(4, 4, 692, 932), Color("232d42"), 30, Color("414f6d"), 3, 14)
	_box(o, Rect2(18, 18, 664, 904), Color("101725"), 22)
	_vgrad(o, Rect2(24, 34, 652, 872), Color(0.16, 0.22, 0.34, 0.55), Color(0.02, 0.04, 0.08, 0.35))
	for x in range(64, 650, 16):
		o.draw_circle(Vector2(x, 11), 2.4, Color(0, 0, 0, 0.5))
	o.draw_colored_polygon(PackedVector2Array([Vector2(40, 36), Vector2(150, 36), Vector2(40, 330)]), Color(1, 1, 1, 0.022))


func _draw_board(o: CanvasItem, lit: float) -> void:
	var r := _mr(R_MB)
	_box(o, r, Color("182633"), 12, Color("2a4256"), 2, 8)
	for tr_pts in _traces:
		var pts := PackedVector2Array()
		for p in tr_pts:
			pts.append(_m(p))
		o.draw_polyline(pts, Color(0.35, 0.75, 0.7, 0.14), 2.0)
		o.draw_circle(pts[pts.size() - 1], 3.0, Color(0.85, 0.68, 0.3, 0.3))
	for c in [Vector2(52, 214), Vector2(466, 214), Vector2(52, 716), Vector2(466, 716)]:
		o.draw_circle(_m(c), 8, Color("c9a552"), true, -1.0, true)
		o.draw_circle(_m(c), 4, Color("101725"))
	# VRM heatsinks around the socket
	for q in [Rect2(62, 226, 32, 260), Rect2(116, 224, 190, 32)]:
		var rr := _mr(q)
		_box(o, rr, Color("3a455a"), 6, Color("5d6a85"), 1, 4)
		for k in int(maxf(rr.size.x, rr.size.y) / 14):
			if rr.size.x > rr.size.y:
				o.draw_line(rr.position + Vector2(8 + k * 14, 4), rr.position + Vector2(8 + k * 14, rr.size.y - 4), Color(0, 0, 0, 0.35), 4)
			else:
				o.draw_line(rr.position + Vector2(4, 8 + k * 14), rr.position + Vector2(rr.size.x - 4, 8 + k * 14), Color(0, 0, 0, 0.35), 4)
	# RAM
	for k in 4:
		var slot := _mr(Rect2(332 + k * 34, 232, 16, 300))
		_box(o, slot, Color("0b1119"), 4)
		if k % 2 == 1:
			var stick := _mr(Rect2(329 + k * 34, 236, 22, 292))
			_box(o, stick, Color("262d3d"), 6, Color("3f495f"), 1, 4)
			var bar := Rect2(stick.position + Vector2(3, 6), Vector2(stick.size.x - 6, stick.size.y - 12))
			_box(o, bar, Color(_coolant, 0.22 + 0.6 * lit), 5)
			if lit > 0.0:
				_glow(o, bar.get_center(), 60.0, Color(_coolant, 0.35 * lit))
	# M.2 and chipset
	var m2 := _mr(Rect2(70, 530, 200, 30))
	_box(o, m2, Color("3a455a"), 6, Color("5d6a85"), 1)
	_txt(o, m2.get_center() + Vector2(0, 6), "NVMe", 15, Color(1, 1, 1, 0.35))
	var chip := _mr(Rect2(362, 626, 96, 80))
	_box(o, chip, Color("333e52"), 10, Color("56637d"), 1, 6)
	o.draw_circle(chip.get_center(), 18, Color(_coolant, 0.18 + 0.4 * lit), true, -1.0, true)
	# 24-pin socket
	var atx := _mr(Rect2(450, 330, 26, 150))
	_box(o, atx, Color("e8e2d2"), 4)
	for k in 10:
		o.draw_rect(Rect2(atx.position + Vector2(5, 6 + k * 14), Vector2(16, 9)), Color("3b4154"))


func _draw_gpu(o: CanvasItem, lit: float) -> void:
	var r := _mr(R_GPU)
	_box(o, r, Color("222a3a"), 14, Color("45526c"), 2, 10)
	var stripe := Rect2(r.position + Vector2(12, 12), Vector2(r.size.x - 24, 14))
	_box(o, stripe, Color(_coolant, 0.2 + 0.55 * lit), 7)
	for k in 14:
		var x := r.position.x + 24 + k * (r.size.x - 48) / 13.0
		o.draw_line(Vector2(x, r.position.y + 42), Vector2(x + 14, r.end.y - 14), Color(0, 0, 0, 0.4), 7)
	_box(o, _mr(Rect2(60, 660, 90, 12)), Color("0b1119"), 3)


func _draw_psu(o: CanvasItem, switch_on: bool, show_switch: bool, fan_on: bool) -> void:
	var r := _mr(R_PSU)
	_box(o, r, Color("1b2232"), 16, Color("39455f"), 2, 10)
	var fc := _mr(Rect2(560, 790, 100, 116)).get_center()
	_fan(o, fc, 44, _t * 9.0 if fan_on else 0.4, 0.4 if fan_on else 0.0)
	for k in 9:
		var x := _m(Vector2(250 + k * 22, 0)).x
		o.draw_line(Vector2(x, r.position.y + 26), Vector2(x, r.end.y - 26), Color(0, 0, 0, 0.45), 8)
	if show_switch:
		_draw_switch(o, _switch_rect(), switch_on)


func _draw_switch(o: CanvasItem, r: Rect2, on: bool) -> void:
	_box(o, r.grow(8), Color("0c111b"), 16, Color("4a5874"), 2, 6)
	_box(o, r, Color("20293b"), 12)
	var half := Vector2(r.size.x * 0.5, r.size.y)
	var on_r := Rect2(r.position + Vector2(half.x, 0), half).grow(-5)
	var off_r := Rect2(r.position, half).grow(-5)
	_box(o, on_r, Color("2ecc71") if on else Color("3a465e"), 10, Color(1, 1, 1, 0.25), 1, 5 if not on else 0)
	_box(o, off_r, Color("3a465e") if on else Color("c0495a"), 10, Color(1, 1, 1, 0.25), 1, 0 if not on else 5)
	_txt(o, on_r.get_center() + Vector2(0, 12), "I", 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1.0, UI.font_title)
	_txt(o, off_r.get_center() + Vector2(0, 12), "O", 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1.0, UI.font_title)
	if on:
		_glow(o, on_r.get_center(), 60.0, Color(0.3, 1.0, 0.5, 0.35))


func _draw_radiator(o: CanvasItem, spin: float, lit: float, fill: float) -> void:
	var r := _mr(R_RAD)
	_box(o, r, Color("0b0f17"), 14, Color("333e53"), 2, 10)
	for x in range(int(r.position.x) + 10, int(r.end.x) - 8, 8):
		o.draw_line(Vector2(x, r.position.y + 6), Vector2(x, r.end.y - 6), Color(0.75, 0.82, 0.95, 0.09), 3)
	for k in 3:
		_fan(o, _m(Vector2(122 + k * 146, 108)), 56, spin + k * 0.7, lit)
	var tank := _mr(R_TANK)
	_box(o, tank, Color("1c2436"), 12, Color("45536f"), 2, 8)
	if fill > 0.0:
		_box(o, Rect2(tank.position.x + 8, tank.end.y - 8 - (tank.size.y - 16) * fill, 10, (tank.size.y - 16) * fill), Color(_coolant, 0.85), 5)


func _draw_reservoir(o: CanvasItem, level: float, lit: float, bubbles: bool) -> void:
	var r := _mr(R_RES)
	if lit > 0.0:
		_glow(o, r.get_center(), r.size.y * 0.75, Color(_coolant, 0.22 * lit))
	_box(o, r.grow(4), Color(0.7, 0.8, 1.0, 0.1), 22, Color(0.85, 0.92, 1.0, 0.35), 2)
	if level > 0.0:
		var inner := r.grow(-6)
		var top_y := inner.end.y - inner.size.y * clampf(level, 0.0, 1.0)
		var amp := 3.0 if bubbles else 1.5
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var n := 12
		for i in n + 1:
			var x := inner.position.x + inner.size.x * i / n
			pts.append(Vector2(x, clampf(top_y + sin(x * 0.11 + _t * (6.0 if bubbles else 2.0)) * amp, inner.position.y, inner.end.y)))
			cols.append(Color(_coolant.lightened(0.18), 0.92))
		pts.append(inner.end)
		cols.append(Color(_coolant.darkened(0.35), 0.96))
		pts.append(Vector2(inner.position.x, inner.end.y))
		cols.append(Color(_coolant.darkened(0.35), 0.96))
		if inner.end.y - top_y > 5.0:
			o.draw_polygon(pts, cols)
			o.draw_polyline(pts.slice(0, n + 1), Color(1, 1, 1, 0.75), 2.5, true)
		if bubbles and inner.end.y - top_y > 30.0:
			for i in 8:
				var ph := fmod(_t * (0.35 + i * 0.05) + i * 0.37, 1.0)
				var bx := inner.position.x + 10 + fmod(i * 31.0, inner.size.x - 20)
				var by := inner.end.y - 6 - ph * (inner.end.y - top_y - 10)
				o.draw_circle(Vector2(bx, by), 2.0 + (i % 3), Color(1, 1, 1, 0.55 * (1.0 - ph * 0.4)))
	# glass highlights
	_box(o, Rect2(r.position + Vector2(12, 8), Vector2(10, r.size.y - 16)), Color(1, 1, 1, 0.16), 5)
	_box(o, Rect2(Vector2(r.end.x - 20, r.position.y + 8), Vector2(4, r.size.y - 16)), Color(1, 1, 1, 0.1), 2)
	# MIN / MAX scale
	var inner2 := r.grow(-6)
	for mark in [[0.9, "MAX"], [0.2, "MIN"]]:
		var y: float = inner2.end.y - inner2.size.y * float(mark[0])
		o.draw_line(Vector2(r.position.x - 2, y), Vector2(r.position.x + 20, y), Color(1, 1, 1, 0.75), 2.5)
		_txt(o, Vector2(r.position.x + 24, y + 5), str(mark[1]), 13, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	# caps
	for cap_y in [r.position.y - 22, r.end.y - 6]:
		var cr := Rect2(r.position.x - 8, cap_y, r.size.x + 16, 30)
		_box(o, cr, Color("2c3448"), 10, Color("6b7a9a"), 2, 6)
		_hgrad(o, Rect2(cr.position + Vector2(6, 5), Vector2(cr.size.x - 12, 6)), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.3))


func _draw_pump(o: CanvasItem, on: bool, fill: float) -> void:
	var r := _mr(R_PUMP)
	_box(o, r, Color("2b3348"), 18, Color("63718f"), 2, 10)
	var c := r.get_center() + Vector2(0, 2)
	o.draw_circle(c, 37, Color("10141f"), true, -1.0, true)
	if fill > 0.0:
		o.draw_circle(c, 33, Color(_coolant, 0.85 * fill), true, -1.0, true)
	var spin := _t * (14.0 if on else 0.0)
	for k in 6:
		var a := spin + k * TAU / 6.0
		o.draw_line(c + Vector2(cos(a), sin(a)) * 7, c + Vector2(cos(a + 0.7), sin(a + 0.7)) * 29, Color(1, 1, 1, 0.75), 4.0, true)
	o.draw_circle(c, 9, Color("c8d2e6"), true, -1.0, true)
	o.draw_arc(c, 37, 0, TAU, 32, Color("8d9bb8"), 3.0, true)
	o.draw_arc(c, 30, -2.4, -1.4, 10, Color(1, 1, 1, 0.45), 4.0, true)


func _draw_block(o: CanvasItem, lit: float, fill: float) -> void:
	var r := _mr(R_CPU)
	_box(o, r.grow(5), Color("b57a48"), 30, Color("e0b184"), 2, 10)
	_box(o, r, Color("2b3449"), 26, Color("8d9ab6"), 3)
	var w := Rect2(r.position + Vector2(20, 84), Vector2(r.size.x - 40, 76))
	_box(o, w, Color("0d121d"), 16, Color("7d8aa8"), 2)
	if fill > 0.0:
		_box(o, w.grow(-5), Color(_coolant, 0.9 * fill), 12)
	# copper microfins under the acrylic
	for k in 11:
		var x := w.position.x + 12 + k * (w.size.x - 24) / 10.0
		o.draw_line(Vector2(x, w.position.y + 10), Vector2(x, w.end.y - 10), Color(0.98, 0.72, 0.45, 0.3 if fill > 0.0 else 0.65), 3)
	_box(o, Rect2(w.position + Vector2(8, 7), Vector2(w.size.x - 16, 10)), Color(1, 1, 1, 0.14), 5)
	if lit > 0.0:
		_glow(o, w.get_center(), 110.0, Color(_coolant, 0.35 * lit))
	for c in [r.position + Vector2(16, 16), Vector2(r.end.x - 16, r.position.y + 16), r.end - Vector2(16, 16), Vector2(r.position.x + 16, r.end.y - 16)]:
		o.draw_circle(c, 9, Color("c9d2e4"), true, -1.0, true)
		o.draw_line(c - Vector2(5, 0), c + Vector2(5, 0), Color("434d66"), 3)


## component name tags on the case view
func _draw_names(o: CanvasItem) -> void:
	var tags := [["WL_PART_RAD", Vector2(270, 196)], ["WL_PART_BLOCK", Vector2(202, 470)], ["WL_PART_RES", Vector2(596, 380)],
		["WL_PART_PUMP", Vector2(604, 768)]]
	for tg in tags:
		_pill(o, _m(tg[1]), tr(tg[0]), 17, Color(0.05, 0.08, 0.14, 0.82), Color(0.93, 0.96, 1.0), 150.0)


func _draw_port(o: CanvasItem, id: String, pulse: bool, labels: bool) -> void:
	var p: Vector2 = _port[id]
	o.draw_circle(p + Vector2(3, 4), 22, Color(0, 0, 0, 0.4), true, -1.0, true)
	o.draw_circle(p, 22, BRASS, true, -1.0, true)
	o.draw_circle(p, 17, Color("f3d491"), true, -1.0, true)
	o.draw_circle(p, 13, Color("8a6a2c"), true, -1.0, true)
	o.draw_circle(p, 9, Color("0c0f17"), true, -1.0, true)
	if pulse:
		var k := 0.5 + 0.5 * sin(_t * 5.0 + p.x * 0.05)
		o.draw_arc(p, 28 + k * 6.0, 0, TAU, 28, Color(UI.GOLD, 0.45 + 0.4 * (1.0 - k)), 4.0, true)
	if labels:
		var out := id.ends_with("_out")
		var d: Vector2 = _pdir[id]
		var at := p + Vector2(0, -34)
		if id == "res_out":
			at = p + Vector2(46 if not _mirror else -46, 6)
		elif id == "pump_in":
			at = p + Vector2(46 if not _mirror else -46, -2)
		elif id == "pump_out":
			at = p + Vector2(4 if not _mirror else -4, -36)
		elif id.begins_with("rad"):
			at = p + Vector2(d.x * 50.0, 6)
		_pill(o, at, "OUT" if out else "IN", 15, Color("ff8a3d") if out else Color("2f8cff"), Color.WHITE, 60.0)


func _draw_fitting(o: CanvasItem, id: String) -> void:
	var p: Vector2 = _port[id]
	var d: Vector2 = _pdir[id]
	var n := Vector2(-d.y, d.x)
	var base := PackedVector2Array([p - d * 8 + n * 21, p + d * 20 + n * 21, p + d * 20 - n * 21, p - d * 8 - n * 21])
	o.draw_colored_polygon(base, Color("aeb8cc"))
	for k in 5:
		var off := -14.0 + k * 7.0
		o.draw_line(p - d * 6 + n * off, p + d * 18 + n * off, Color(0.25, 0.3, 0.42, 0.8), 2.5)
	o.draw_line(p + d * 20 + n * 21, p + d * 20 - n * 21, Color("eef2fb"), 4.0, true)
	o.draw_line(p - d * 8 + n * 23, p - d * 8 - n * 23, Color("6a7590"), 6.0, true)


func _draw_towel(o: CanvasItem, c: Vector2, stain: float) -> void:
	var r := Rect2(c - Vector2(42, 26), Vector2(84, 52))
	_box(o, r, Color("eef2f8"), 9, Color("c4ccdb"), 1, 7)
	o.draw_line(r.position + Vector2(6, 17), Vector2(r.end.x - 6, r.position.y + 15), Color(0.6, 0.66, 0.78, 0.55), 2)
	o.draw_line(r.position + Vector2(8, 35), Vector2(r.end.x - 8, r.position.y + 37), Color(0.6, 0.66, 0.78, 0.4), 2)
	for k in 9:
		o.draw_circle(r.position + Vector2(8 + k * 8.5, 4), 1.3, Color(0.55, 0.6, 0.72, 0.6))
	if stain > 0.0:
		var col := Color(_coolant.darkened(0.05), 0.82)
		o.draw_circle(c + Vector2(-3, 2), 9.0 + 15.0 * stain, col, true, -1.0, true)
		o.draw_circle(c + Vector2(13, -5) * stain, 4.0 + 9.0 * stain, col, true, -1.0, true)
		o.draw_circle(c + Vector2(-19, 8) * stain, 3.0 + 6.0 * stain, col, true, -1.0, true)
		o.draw_circle(c + Vector2(-8, -3), 3.0, Color(1, 1, 1, 0.55))


## everything inside the case; `opts`: tubes ("none" | "plan" | "real"), fill 0..1, lit 0..1, spin, pump, switch,
## level, ports, names, flow
func _draw_case(o: CanvasItem, opts: Dictionary) -> void:
	var lit: float = opts.get("lit", 0.0)
	var fill: float = opts.get("fill", 0.0)
	var spin: float = opts.get("spin", 0.0)
	var pump: bool = opts.get("pump", false)
	var level: float = opts.get("level", 0.0)
	var flow: bool = opts.get("flow", false)
	var tubes: String = opts.get("tubes", "none")
	var seg := _fill_segments(fill)
	_draw_case_shell(o)
	_draw_board(o, lit)
	_draw_gpu(o, lit)
	_draw_psu(o, opts.get("switch_on", false), opts.get("switch", false), pump)
	_draw_radiator(o, spin, lit, float(seg.rad))
	_draw_reservoir(o, level, lit, pump)
	_draw_pump(o, pump, float(seg.pump))
	_draw_block(o, lit, float(seg.cpu))
	if tubes == "real":
		var order: Array = seg.tubes
		for i in _links.size():
			var l: Array = _links[i]
			var pts := _route(l[0], l[1])
			var f: float = order[i]
			_tube(o, pts, 30.0, _coolant, f, flow)
			if lit > 0.0 and f > 0.0:
				o.draw_polyline(pts, Color(_coolant, 0.22 * lit), 46.0, true)
		for l2 in _links:
			_draw_fitting(o, l2[0])
			_draw_fitting(o, l2[1])
	elif tubes == "plan":
		for l3 in _links:
			var pts2 := _route(l3[0], l3[1])
			o.draw_polyline(pts2, Color(_coolant, 0.28), 24.0, true)
			_dashed(o, pts2, Color(_coolant.lightened(0.25), 0.95), 6.0, 16.0, 10.0, _t * 30.0)


## how full every part of the loop is for an overall share `f` (order: tubes and parts along the flow)
func _fill_segments(f: float) -> Dictionary:
	var tubes := [0.0, 0.0, 0.0, 0.0]
	var out := {"tubes": tubes, "pump": 0.0, "cpu": 0.0, "rad": 0.0}
	if f <= 0.0:
		return out
	var chain: Array = []
	var at := "res_out"
	for k in 4:
		for i in _links.size():
			if _links[i][0] == at:
				chain.append(["tube", i])
				var to: String = _links[i][1]
				if to != "res_in":
					chain.append([to.get_slice("_", 0), -1])
				at = to.get_slice("_", 0) + "_out"
				break
	var total := 0.0
	var weights: Array = []
	for c in chain:
		var w := 1.0
		if c[0] == "tube":
			var l: Array = _links[c[1]]
			w = maxf(0.3, _path_len(_route(l[0], l[1])) / 300.0)
		elif c[0] == "rad":
			w = 1.6
		weights.append(w)
		total += w
	var used := 0.0
	for k in chain.size():
		var share := clampf((f * total - used) / weights[k], 0.0, 1.0)
		used += weights[k]
		if chain[k][0] == "tube":
			tubes[chain[k][1]] = share
		else:
			out[chain[k][0]] = share
	return out


# ---------------------------------------------------------------- scene: parts

func _bench_bg(o: CanvasItem, c1 := Color("1c2740"), c2 := Color("0e1524")) -> void:
	_box(o, Rect2(4, 4, 692, 932), c1, 30)
	_vgrad(o, Rect2(24, 24, 652, 892), Color(c1, 0.0), c2)
	_glow(o, Vector2(350, 360), 520.0, Color(0.5, 0.65, 1.0, 0.09))


func _draw_parts(o: CanvasItem) -> void:
	_bench_bg(o)
	# the order
	_box(o, Rect2(24, 24, 652, 236), Color("f4f6fc"), 24, Color("c3ccdf"), 2, 12)
	o.draw_circle(Vector2(92, 96), 44, Color("8b5cf6"), true, -1.0, true)
	o.draw_circle(Vector2(92, 84), 17, Color(1, 1, 1, 0.9), true, -1.0, true)
	o.draw_colored_polygon(PackedVector2Array([Vector2(64, 126), Vector2(70, 112), Vector2(80, 105), Vector2(104, 105), Vector2(114, 112), Vector2(120, 126)]), Color(1, 1, 1, 0.9))
	_txt(o, Vector2(154, 66), tr("WL_ORDER"), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT, 440.0)
	var q := tr("WL_ORDER_TEXT").format({"color": tr("WL_C_" + _color_id.to_upper())})
	o.draw_multiline_string(UI.font_bold, Vector2(154, 98), q, HORIZONTAL_ALIGNMENT_LEFT, 500, 23, 4, UI.TEXT)
	o.draw_circle(Vector2(632, 58), 18, _coolant, true, -1.0, true)
	o.draw_circle(Vector2(626, 52), 5, Color(1, 1, 1, 0.6))
	_pill(o, Vector2(350, 238), tr("WL_BLOCK_CU"), 18, Color("b57a48"), Color.WHITE, 560.0)
	for i in 2:
		var cu := _rad_is_cu(i)
		var r := _rad_rect(i)
		var chosen := cu and _pick_rad
		var dead := (not cu) and _rad_dead
		_box(o, r, Color("26324c"), 22, UI.GREEN if chosen else (UI.DANGER if dead else Color("46577c")), 5 if chosen or dead else 2, 12)
		_draw_mini_radiator(o, r.position + Vector2(156, 135), Color("e2945a") if cu else Color("cfd6df"), dead)
		_pill(o, Vector2(r.get_center().x, r.end.y - 34), tr("WL_RAD_CU" if cu else "WL_RAD_AL"), 21, Color(0, 0, 0, 0.45), Color.WHITE, r.size.x - 40)
		if chosen:
			_check_mark(o, r.position + Vector2(r.size.x - 40, 40), UI.GREEN)
		if dead:
			_cross_mark(o, r.position + Vector2(r.size.x - 40, 40))
		if not _pick_rad and not dead:
			var k := 0.5 + 0.5 * sin(_t * 4.0 + i * 1.4)
			o.draw_arc(r.position + Vector2(r.size.x - 40, 40), 14 + k * 5, 0, TAU, 24, Color(UI.GOLD, 0.8), 4.0, true)
	for i in _bottles.size():
		var br := _bottle_rect(i)
		var id: String = _bottles[i]
		var sel := _pick_col and id == _color_id
		var dead2 := _dead_bottles.has(i)
		_box(o, br, Color(0.09, 0.13, 0.22, 0.85), 20, UI.GREEN if sel else (UI.DANGER if dead2 else Color("34425f")), 5 if sel or dead2 else 2)
		_draw_bottle(o, br.get_center() + Vector2(0, -10), COOLANT[id], 0.0, 1.0, _xf)
		if dead2:
			_cross_mark(o, br.position + Vector2(br.size.x - 30, 30))
		if sel:
			_check_mark(o, br.position + Vector2(br.size.x - 30, 30), UI.GREEN)
		_pill(o, Vector2(br.get_center().x, br.end.y - 22), tr("WL_B_" + id.to_upper()), 17, Color(0, 0, 0, 0.45), Color.WHITE, br.size.x - 12)
	_txt(o, Vector2(350, 634), tr("WL_PICK_COOLANT"), 20, Color(0.85, 0.9, 1.0, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 640.0)


func _check_mark(o: CanvasItem, c: Vector2, col: Color) -> void:
	o.draw_circle(c, 24, col, true, -1.0, true)
	o.draw_polyline(PackedVector2Array([c + Vector2(-12, 1), c + Vector2(-3, 10), c + Vector2(13, -9)]), Color.WHITE, 6.0, true)


func _cross_mark(o: CanvasItem, c: Vector2) -> void:
	o.draw_circle(c, 24, UI.DANGER, true, -1.0, true)
	o.draw_line(c + Vector2(-10, -10), c + Vector2(10, 10), Color.WHITE, 6.0, true)
	o.draw_line(c + Vector2(10, -10), c + Vector2(-10, 10), Color.WHITE, 6.0, true)


func _draw_mini_radiator(o: CanvasItem, c: Vector2, metal: Color, corroded: bool) -> void:
	var r := Rect2(c - Vector2(128, 82), Vector2(256, 164))
	_box(o, r, metal.darkened(0.55), 10, metal.lightened(0.2), 3, 8)
	for k in 27:
		var x := r.position.x + 14 + k * 9.0
		o.draw_line(Vector2(x, r.position.y + 16), Vector2(x, r.end.y - 16), metal, 4.0)
		o.draw_line(Vector2(x - 1, r.position.y + 16), Vector2(x - 1, r.end.y - 16), Color(1, 1, 1, 0.35), 1.5)
	for y in [r.position.y + 8, r.end.y - 14]:
		_hgrad(o, Rect2(r.position.x + 4, y, r.size.x - 8, 8), metal.lightened(0.35), metal.darkened(0.25))
	for px in [r.position.x + 30, r.end.x - 30]:
		o.draw_circle(Vector2(px, r.position.y - 6), 10, BRASS, true, -1.0, true)
		o.draw_circle(Vector2(px, r.position.y - 6), 5, Color("10141f"))
	if corroded:
		for k in 16:
			var p := r.position + Vector2(fmod(k * 71.0, r.size.x - 30) + 15, fmod(k * 43.0, r.size.y - 30) + 15)
			o.draw_circle(p, 7.0 + (k % 3) * 3.0, Color(0.85, 0.87, 0.78, 0.75), true, -1.0, true)
			o.draw_circle(p + Vector2(3, 2), 3.0, Color(0.45, 0.62, 0.4, 0.8))


## a coolant bottle of height ~170 centred on `c`, tilted by `tilt`
func _draw_bottle(o: CanvasItem, c: Vector2, col: Color, tilt: float, sc: float, base: Transform2D) -> void:
	o.draw_set_transform_matrix(base * Transform2D(tilt, Vector2(sc, sc), 0.0, c))
	_box(o, Rect2(-20, -92, 40, 30), Color("e9edf5"), 8, Color("aeb7ca"), 1)
	_box(o, Rect2(-14, -66, 28, 18), Color(0.85, 0.9, 1.0, 0.55), 4)
	_box(o, Rect2(-46, -52, 92, 138), Color(0.85, 0.9, 1.0, 0.28), 20, Color(1, 1, 1, 0.55), 2, 6)
	_box(o, Rect2(-40, -30, 80, 110), col, 16)
	_box(o, Rect2(-40, -36, 80, 12), col.lightened(0.35), 6)
	_box(o, Rect2(-46, 4, 92, 40), Color("f4f6fc"), 6)
	o.draw_circle(Vector2(0, 24), 12, col, true, -1.0, true)
	o.draw_colored_polygon(PackedVector2Array([Vector2(-10, 19), Vector2(0, 3), Vector2(10, 19)]), col)
	_box(o, Rect2(-34, -40, 11, 112), Color(1, 1, 1, 0.3), 5)
	o.draw_set_transform_matrix(base)


# ---------------------------------------------------------------- scene: plan

func _draw_plan(o: CanvasItem) -> void:
	_draw_case(o, {"tubes": "plan", "level": 0.0})
	_draw_names(o)
	# finished plan: coolant runs through the drawing for a moment
	if _flow_t >= 0.0:
		for l in _links:
			var pts := _route(l[0], l[1])
			var part := _path_part(pts, _path_len(pts) * clampf(_flow_t / 1.2, 0.0, 1.0))
			if part.size() > 1:
				o.draw_polyline(part, Color(_coolant, 0.9), 16.0, true)
				o.draw_polyline(part, Color(1, 1, 1, 0.55), 5.0, true)
	for id in _port:
		var free := not _linked(id)
		_draw_port(o, id, free and _drag_port != id and _flow_t < 0.0, true)
		if not free:
			o.draw_circle(_port[id], 9, _coolant, true, -1.0, true)
	if _drag_port != "" and _down:
		var a: Vector2 = _port[_drag_port]
		var b := _loose_end(_pos)
		var h := clampf(a.distance_to(b) * 0.4, 20.0, 160.0)
		var pts2 := _bezier(a, a + _pdir[_drag_port] * h, b + Vector2(0, 40), b)
		_tube(o, pts2, 26.0, _coolant, 1.0, true)
		o.draw_circle(b, 17, BRASS, true, -1.0, true)
		o.draw_circle(b, 8, Color("0c0f17"), true, -1.0, true)
		var s := _snap_port(_pos, _drag_port)
		if s != "":
			o.draw_arc(_port[s], 40 + sin(_t * 10.0) * 3.0, 0, TAU, 32, UI.GOLD, 6.0, true)


# ---------------------------------------------------------------- scene: cut

func _mat(o: CanvasItem) -> void:
	_box(o, Rect2(4, 4, 692, 932), Color("12443d"), 30, Color("2b7a6a"), 3, 12)
	_glow(o, Vector2(350, 420), 560.0, Color(0.7, 1.0, 0.9, 0.08))
	for x in range(40, 681, 40):
		o.draw_line(Vector2(x, 24), Vector2(x, 912), Color(1, 1, 1, 0.07), 1.0)
	for y in range(40, 901, 40):
		o.draw_line(Vector2(24, y), Vector2(676, y), Color(1, 1, 1, 0.07), 1.0)
	for x in range(40, 681, 80):
		_txt(o, Vector2(x, 906), str(x / 8), 12, Color(1, 1, 1, 0.25))


## small map of the loop, with the tube being worked on lit up
func _draw_minimap(o: CanvasItem, box: Rect2, hi_index: int) -> void:
	_box(o, box, Color(0.04, 0.07, 0.12, 0.78), 16, Color(1, 1, 1, 0.14), 2)
	var sc := minf((box.size.x - 16) / DW, (box.size.y - 16) / DH)
	var off := box.position + (box.size - Vector2(DW, DH) * sc) * 0.5
	for i in _links.size():
		var l: Array = _links[i]
		var pts := PackedVector2Array()
		for p in _route(l[0], l[1]):
			pts.append(off + p * sc)
		o.draw_polyline(pts, _coolant if i == hi_index else Color(1, 1, 1, 0.28), 7.0 if i == hi_index else 4.0, true)
	for part in [_mr(R_CPU), _mr(R_RES), _mr(R_PUMP), _mr(R_RAD)]:
		var rr := Rect2(off + part.position * sc, part.size * sc)
		o.draw_rect(rr, Color(0.75, 0.82, 0.95, 0.22))
		o.draw_rect(rr, Color(0.85, 0.9, 1.0, 0.55), false, 1.5)


func _tube_link_index(n: int) -> int:
	# the two long runs are cut: the ones that do not feed the pump
	var long: Array = []
	for i in _links.size():
		if _links[i][0] != "res_out":
			long.append(i)
	if long.is_empty():
		return 0
	return long[n % long.size()]


func _draw_cut(o: CanvasItem) -> void:
	_mat(o)
	_draw_minimap(o, Rect2(24, 24, 190, 220), _tube_link_index(_cut_i))
	_box(o, Rect2(232, 24, 444, 132), Color("f4f6fc"), 20, Color("c3ccdf"), 2, 10)
	_txt(o, Vector2(454, 60), tr("WL_TUBE_N").format({"n": _cut_i + 1, "total": _cuts.size()}), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 420.0)
	_txt(o, Vector2(454, 112), tr("WL_CUT_NEED").format({"mm": _cuts[_cut_i]}), 40, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 420.0, UI.font_title)
	_txt(o, Vector2(454, 143), tr("WL_CUT_TOL"), 16, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 420.0)
	# steel ruler
	var rr := Rect2(RUL_X - 14, 318, 300 * PX_MM + 28, 78)
	_box(o, rr, Color("b9c3d3"), 8, Color("eef2f9"), 2, 8)
	_vgrad(o, Rect2(rr.position + Vector2(2, 2), Vector2(rr.size.x - 4, 34)), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0))
	for mm in range(0, 301, 5):
		var x := RUL_X + mm * PX_MM
		var h := 26.0 if mm % 50 == 0 else (18.0 if mm % 10 == 0 else 10.0)
		o.draw_line(Vector2(x, rr.end.y - 2), Vector2(x, rr.end.y - 2 - h), Color("27324a"), 2.0 if mm % 10 == 0 else 1.0)
		if mm % 50 == 0:
			_txt(o, Vector2(x, rr.position.y + 32), str(mm), 19, Color("27324a"))
	# the raw tube
	var end_x := RUL_X + _stock * PX_MM
	if _snip > 0.0 or _cutting:
		end_x = RUL_X + _stock * PX_MM
	_draw_stock(o, RUL_X, end_x, 450.0, 1.0)
	if not _offcut.is_empty():
		var mid := Vector2((_offcut.x0 + _offcut.x1) * 0.5, 450.0 + _offcut.y)
		o.draw_set_transform_matrix(_xf * Transform2D(_offcut.rot, mid))
		var half: float = (_offcut.x1 - _offcut.x0) * 0.5
		_draw_stock(o, -half, half, 0.0, clampf(_offcut.a, 0.0, 1.0))
		o.draw_set_transform_matrix(_xf)
	# zero mark
	o.draw_line(Vector2(RUL_X, 396), Vector2(RUL_X, 478), Color(UI.GOLD, 0.95), 4.0)
	# drag hint
	if not _cutting and _snip <= 0.0:
		var w := 26.0 * sin(_t * 3.0)
		_arrow(o, Vector2(350 + w - 30, 700), Vector2(350 + w - 150, 700), Color(1, 1, 1, 0.55), 8.0)
		_arrow(o, Vector2(350 + w + 30, 700), Vector2(350 + w + 150, 700), Color(1, 1, 1, 0.55), 8.0)
		_txt(o, Vector2(350, 760), tr("WL_CUT_HINT"), 20, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 620.0)
	_draw_cutter(o, _cut_x, _snip)
	# readout above the ruler
	var bx := clampf(_cut_x, 100.0, 600.0)
	o.draw_line(Vector2(_cut_x, 270), Vector2(_cut_x, 318), Color(1, 1, 1, 0.7), 3.0)
	var diff := _cut_len() - float(_cuts[_cut_i])
	var good := absf(diff) <= 5.5
	_box(o, Rect2(bx - 80, 200, 160, 72), UI.GREEN if good else Color("162038"), 18, Color.WHITE, 3, 10)
	_txt(o, Vector2(bx, 250), tr("WL_MM").format({"mm": int(round(_cut_len()))}), 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 146.0, UI.font_title)


func _draw_stock(o: CanvasItem, x0: float, x1: float, y: float, a: float) -> void:
	if x1 - x0 < 8.0:
		return
	var w := 42.0
	_box(o, Rect2(x0, y - w * 0.5 + 8, x1 - x0, w), Color(0, 0, 0, 0.28 * a), 10)
	_box(o, Rect2(x0, y - w * 0.5, x1 - x0, w), Color(0.78, 0.9, 1.0, 0.34 * a), 8, Color(0.9, 0.96, 1.0, 0.8 * a), 2)
	_box(o, Rect2(x0 + 2, y - w * 0.5 + 6, x1 - x0 - 4, 8), Color(1, 1, 1, 0.55 * a), 4)
	_box(o, Rect2(x0 + 2, y + 9, x1 - x0 - 4, 4), Color(1, 1, 1, 0.22 * a), 2)
	for k in int((x1 - x0) / 120.0):
		_txt(o, Vector2(x0 + 70 + k * 120, y + 5), "PETG 16/12", 13, Color(1, 1, 1, 0.35 * a))


func _draw_cutter(o: CanvasItem, x: float, snip: float) -> void:
	var drop := 22.0 if snip > 0.2 else (22.0 * snip / 0.2)
	var frame := Color("e5484f")
	_box(o, Rect2(x - 30, 396 + drop * 0.4, 60, 24), frame, 8, Color(1, 1, 1, 0.3), 1, 6)
	o.draw_colored_polygon(PackedVector2Array([Vector2(x - 13, 420 + drop * 0.4), Vector2(x + 13, 420 + drop * 0.4), Vector2(x, 430 + drop)]), Color("dfe5ef"))
	_box(o, Rect2(x - 30, 396 + drop * 0.4, 14, 140 - drop * 0.4), frame.darkened(0.12), 6)
	_box(o, Rect2(x + 16, 396 + drop * 0.4, 14, 140 - drop * 0.4), frame.darkened(0.12), 6)
	_box(o, Rect2(x - 36, 486, 72, 22), Color("39435a"), 8, Color(1, 1, 1, 0.2), 1)
	for k in [-14, 14]:
		o.draw_circle(Vector2(x + k, 481), 8, Color("aab5ca"), true, -1.0, true)
	_box(o, Rect2(x - 9, 508, 18, 46), Color("aab5ca"), 7)
	_box(o, Rect2(x - 34, 548, 68, 56), Color("2a3247"), 18, Color("66759a"), 2, 8)
	for k2 in 5:
		o.draw_line(Vector2(x - 20 + k2 * 10, 560), Vector2(x - 20 + k2 * 10, 592), Color(1, 1, 1, 0.18), 3)


func _draw_deburr(o: CanvasItem) -> void:
	_mat(o)
	_draw_minimap(o, Rect2(24, 24, 190, 220), _tube_link_index(_cut_i))
	_box(o, Rect2(232, 24, 444, 96), Color("f4f6fc"), 20, Color("c3ccdf"), 2, 10)
	_txt(o, Vector2(454, 84), tr("WL_DEBURR_T"), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 420.0, UI.font_title)
	var c := _burr_c()
	var left := 0
	for v in _burr:
		left += int(v)
	var prog := 1.0 - float(left) / 48.0
	o.draw_arc(c, 232, -PI / 2, -PI / 2 + TAU, 80, Color(1, 1, 1, 0.14), 14.0, true)
	if prog > 0.0:
		o.draw_arc(c, 232, -PI / 2, -PI / 2 + TAU * prog, 80, UI.GREEN, 14.0, true)
	# the tube end seen from the front
	o.draw_circle(c + Vector2(10, 14), 182, Color(0, 0, 0, 0.3), true, -1.0, true)
	o.draw_circle(c, 180, Color(0.7, 0.83, 0.96, 0.55), true, -1.0, true)
	o.draw_circle(c, 128, Color("0c2b27"), true, -1.0, true)
	o.draw_arc(c, 180, 0, TAU, 80, Color(0.93, 0.98, 1.0, 0.9), 3.0, true)
	o.draw_arc(c, 128, 0, TAU, 64, Color(0.93, 0.98, 1.0, 0.8), 3.0, true)
	o.draw_arc(c, 154, -2.6, -1.0, 24, Color(1, 1, 1, 0.45), 16.0, true)
	o.draw_arc(c, 154, 0.5, 1.2, 14, Color(1, 1, 1, 0.22), 10.0, true)
	# the burr: jagged plastic on both rims of every sector not yet cleaned
	for s in _burr.size():
		var n: int = _burr[s]
		if n <= 0:
			o.draw_arc(c, 178, TAU * s / 24.0, TAU * (s + 1) / 24.0, 6, Color(1, 1, 1, 0.85), 8.0, true)
			continue
		for rim in [[180.0, 1.0], [128.0, -1.0]]:
			var r: float = rim[0]
			var dir: float = rim[1]
			var pts := PackedVector2Array()
			for k in 7:
				var a := TAU * (s + k / 6.0) / 24.0
				var bump := 0.0 if k % 6 == 0 else (8.0 + fmod(s * 7.0 + k * 13.0, 11.0)) * (0.45 + 0.28 * n)
				pts.append(c + Vector2(cos(a), sin(a)) * (r + bump * dir))
			for k2 in 7:
				var a2 := TAU * (s + (6 - k2) / 6.0) / 24.0
				pts.append(c + Vector2(cos(a2), sin(a2)) * (r - 3.0 * dir))
			o.draw_colored_polygon(pts, Color(0.93, 0.95, 0.99, 0.95) if n > 1 else Color(0.82, 0.9, 1.0, 0.8))
	# the reamer under the finger, or a ghost circle showing what to do
	if _reaming and _down:
		var v := _pos - c
		var a3 := v.angle()
		var tip := c + Vector2(cos(a3), sin(a3)) * clampf(v.length(), 130.0, 190.0)
		var back := tip + Vector2(cos(a3), sin(a3)) * 70.0
		var nn := Vector2(-sin(a3), cos(a3))
		o.draw_colored_polygon(PackedVector2Array([tip - Vector2(cos(a3), sin(a3)) * 18, back + nn * 26, back - nn * 26]), Color("c9d2e3"))
		o.draw_line(back, back + Vector2(cos(a3), sin(a3)) * 80.0, Color("e5484f"), 40.0, true)
		o.draw_line(tip, back, Color(1, 1, 1, 0.6), 3.0, true)
	else:
		var ga := _t * 2.4
		var gp := c + Vector2(cos(ga), sin(ga)) * 270.0
		o.draw_arc(c, 270, ga - 1.3, ga, 20, Color(1, 1, 1, 0.45), 10.0, true)
		o.draw_circle(gp, 24, Color(1, 1, 1, 0.55), true, -1.0, true)
	_txt(o, Vector2(350, 860), tr("WL_DEBURR_HINT"), 20, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 640.0)


# ---------------------------------------------------------------- scene: bend

func _temp_color(t: float) -> Color:
	var k := clampf((t - 40.0) / 130.0, 0.0, 1.0)
	if k < 0.5:
		return Color(1.0, 0.85, 0.35).lerp(Color(1.0, 0.45, 0.1), k * 2.0)
	return Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.1, 0.1), (k - 0.5) * 2.0)


func _draw_bend(o: CanvasItem) -> void:
	_box(o, Rect2(4, 4, 692, 932), Color("3a2a1f"), 30, Color("7a5a3f"), 3, 12)
	_vgrad(o, Rect2(20, 20, 660, 900), Color(0.45, 0.31, 0.2, 0.7), Color(0.2, 0.13, 0.08, 0.7))
	for k in 30:
		var y := 40.0 + k * 30.0
		o.draw_polyline(PackedVector2Array([Vector2(24, y), Vector2(220, y + sin(k * 3.1) * 5.0), Vector2(470, y + cos(k * 1.7) * 5.0), Vector2(676, y)]), Color(0, 0, 0, 0.12), 2.0)
	_glow(o, Vector2(330, 500), 430.0, Color(1.0, 0.9, 0.75, 0.09))
	_box(o, Rect2(24, 24, 652, 84), Color("f4f6fc"), 20, Color("c3ccdf"), 2, 10)
	_txt(o, Vector2(350, 62), tr("WL_BEND_N").format({"n": _bend_i + 1, "total": _bends.size()}), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 600.0)
	_txt(o, Vector2(350, 96), tr("WL_ANGLE").format({"a": int(round(rad_to_deg(_angle))), "t": int(_target())}), 26, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 600.0, UI.font_title)
	# protractor on the jig
	var c := BP0 + Vector2(0, -BEND_R)
	o.draw_arc(BP0, 190, -PI * 0.8, 0.05, 48, Color(1, 1, 1, 0.16), 3.0, true)
	for deg in range(0, 136, 15):
		var a := deg_to_rad(deg)
		var d := Vector2(cos(a), -sin(a))
		var big := deg % 45 == 0
		o.draw_line(BP0 + d * (178 if big else 184), BP0 + d * 200, Color(1, 1, 1, 0.45), 3.0 if big else 2.0)
		if big:
			_txt(o, BP0 + d * 222 + Vector2(0, 6), "%d°" % deg, 17, Color(1, 1, 1, 0.55))
	o.draw_circle(c, 6, Color(1, 1, 1, 0.3))
	# template
	var ghost := _bend_shape(deg_to_rad(_target()))
	o.draw_polyline(ghost, Color(UI.GOLD, 0.16), 46.0, true)
	_dashed(o, ghost, Color(UI.GOLD, 0.9), 4.0, 14.0, 10.0)
	var gend: Vector2 = ghost[ghost.size() - 1]
	_pill(o, gend + Vector2(0, -34), "%d°" % int(_target()), 22, UI.GOLD, UI.TEXT, 90.0)
	# tube
	var burnt := _burnt > 0.0
	var pts := _bend_shape(_angle)
	_tube(o, pts, 44.0, _coolant, 0.0)
	# silicone cord inside
	if _cord > 0.0:
		var part := _path_part(pts, _path_len(pts) * _cord)
		if part.size() > 1:
			o.draw_polyline(part, Color(1.0, 0.45, 0.15, 0.85), 16.0, true)
			o.draw_polyline(part, Color(1.0, 0.75, 0.5, 0.6), 5.0, true)
	# heat along the bend zone
	var zl := _zone_len()
	var soft := _soft()
	if not _bent_ok:
		for i in ZONES:
			var d0 := (BP0.x - BEND_X0) + zl * i / ZONES
			var d1 := (BP0.x - BEND_X0) + zl * (i + 1) / ZONES
			var seg := PackedVector2Array()
			for k3 in 5:
				seg.append(_path_at(pts, lerpf(d0, d1, k3 / 4.0)))
			var tv: float = _temps[i]
			if tv > 40.0:
				o.draw_polyline(seg, Color(_temp_color(tv), clampf((tv - 40.0) / 110.0, 0.0, 0.85)), 34.0, true)
	if soft >= 100.0 and not _bent_ok and not burnt:
		for k4 in 3:
			var ph := fmod(_t * 1.6 + k4 / 3.0, 1.0)
			o.draw_arc(BP0 + Vector2(zl * 0.5, 0), 40 + ph * 40, -PI * 0.85, -PI * 0.15, 20, Color(1, 0.8, 0.4, 0.55 * (1.0 - ph)), 4.0, true)
	if burnt:
		for k5 in 14:
			var p := _path_at(pts, (BP0.x - BEND_X0) + fmod(k5 * 37.0, zl))
			o.draw_circle(p + Vector2(fmod(k5 * 17.0, 24.0) - 12, fmod(k5 * 29.0, 26.0) - 13), 6.0 + (k5 % 3) * 3.0, Color(1, 1, 1, 0.8), true, -1.0, true)
			o.draw_arc(p + Vector2(fmod(k5 * 17.0, 24.0) - 12, fmod(k5 * 29.0, 26.0) - 13), 6.0 + (k5 % 3) * 3.0, 0, TAU, 14, Color(0.6, 0.6, 0.65, 0.9), 2.0)
	if _kink > 0.0:
		var kp := _path_at(pts, (BP0.x - BEND_X0) + zl * 0.4)
		o.draw_colored_polygon(PackedVector2Array([kp + Vector2(-30, 24), kp + Vector2(0, -6), kp + Vector2(30, 24), kp + Vector2(0, 6)]), Color("3a2a1f"))
		o.draw_polyline(PackedVector2Array([kp + Vector2(-28, 20), kp + Vector2(0, -8), kp + Vector2(28, 20)]), UI.DANGER, 7.0, true)
		_cross_mark(o, kp + Vector2(0, -80))
	# clamp
	_box(o, Rect2(100, BP0.y - 60, 130, 38), Color("9aa6be"), 8, Color("d8dfee"), 2, 8)
	_box(o, Rect2(100, BP0.y + 24, 130, 38), Color("9aa6be"), 8, Color("d8dfee"), 2, 8)
	for bx in [124, 206]:
		for by in [BP0.y - 41, BP0.y + 43]:
			o.draw_circle(Vector2(bx, by), 9, Color("cfd6e6"), true, -1.0, true)
			o.draw_line(Vector2(bx - 5, by), Vector2(bx + 5, by), Color("39435a"), 3.0)
	_box(o, Rect2(150, BP0.y - 22, 30, 46), Color("4a556e"), 6)
	# gold handle at the free end
	if soft >= 92.0 and not _bent_ok and _burnt <= 0.0 and _kink <= 0.0:
		var e: Vector2 = pts[pts.size() - 1]
		var k6 := 0.5 + 0.5 * sin(_t * 6.0)
		o.draw_circle(e, 34, Color(UI.GOLD, 0.22), true, -1.0, true)
		o.draw_arc(e, 36 + k6 * 7, 0, TAU, 32, UI.GOLD, 5.0, true)
		if _angle < deg_to_rad(_target()) - 0.15 and not _bending:
			_arrow(o, e + Vector2(14, -44), e + Vector2(-34, -100), UI.GOLD, 8.0)
	# silicone cord on the board
	if not _cord_in and _cord == 0.0:
		var home := _cord_home()
		var at := home if not _cord_drag else _pos + Vector2(0, -30)
		for k7 in 3:
			o.draw_arc(home, 34 + k7 * 10.0, 0, TAU, 36, Color(1.0, 0.45, 0.15, 0.9), 7.0, true)
		o.draw_line(home + Vector2(54, 0), at + Vector2(0, 0), Color(1.0, 0.45, 0.15, 0.9), 9.0, true)
		o.draw_circle(at, 17, Color("ffb37a"), true, -1.0, true)
		o.draw_circle(at, 9, Color(1.0, 0.45, 0.15), true, -1.0, true)
		if not _cord_drag:
			var k8 := 0.5 + 0.5 * sin(_t * 5.0)
			o.draw_arc(home, 68 + k8 * 8, 0, TAU, 40, Color(UI.GOLD, 0.8), 5.0, true)
			_arrow(o, home + Vector2(14, 80), Vector2(84, BP0.y - 66), Color(UI.GOLD, 0.9), 9.0)
		_pill(o, home + Vector2(0, -96), tr("WL_CORD"), 18, Color(0, 0, 0, 0.55), Color.WHITE, 220.0)
	# temperature gauge
	var g := Rect2(644, 160, 30, 330)
	_box(o, g.grow(6), Color(0, 0, 0, 0.55), 14)
	var ty := func(v: float) -> float: return g.end.y - g.size.y * clampf((v - 20.0) / 180.0, 0.0, 1.0)
	o.draw_rect(Rect2(g.position.x, ty.call(150.0), g.size.x, ty.call(100.0) - ty.call(150.0)), Color(UI.GREEN, 0.6))
	o.draw_rect(Rect2(g.position.x, ty.call(200.0), g.size.x, ty.call(168.0) - ty.call(200.0)), Color(UI.DANGER, 0.75))
	var hot := _hottest()
	o.draw_rect(Rect2(g.position.x + 8, ty.call(hot), g.size.x - 16, g.end.y - ty.call(hot)), _temp_color(maxf(hot, 60.0)))
	o.draw_line(Vector2(g.position.x - 6, ty.call(soft)), Vector2(g.end.x + 6, ty.call(soft)), Color.WHITE, 3.0)
	_txt(o, Vector2(g.get_center().x, g.position.y - 14), "%d°" % int(hot), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1.0, UI.font_title)
	var state := "WL_COLD"
	var scol := Color(0.55, 0.75, 1.0)
	if hot >= 150.0:
		state = "WL_HOT"
		scol = UI.DANGER
	elif soft >= 100.0:
		state = "WL_SOFT"
		scol = UI.GREEN
	_pill(o, Vector2(636, g.end.y + 26), tr(state), 17, scol, Color.WHITE, 100.0)
	# heat gun
	if _gun and _down:
		var tip := _pos + Vector2(0, -120)
		var hand := _pos + Vector2(10, 26)
		for k9 in 5:
			var ph2 := fmod(_t * 2.4 + k9 * 0.2, 1.0)
			o.draw_arc(tip + Vector2(0, -ph2 * 60), 16 + ph2 * 32, -PI * 0.82, -PI * 0.18, 14, Color(1.0, 0.65, 0.3, 0.65 * (1.0 - ph2)), 5.0, true)
		_glow(o, tip + Vector2(0, -26), 66.0, Color(1.0, 0.5, 0.2, 0.55))
		o.draw_colored_polygon(PackedVector2Array([tip + Vector2(-16, 0), tip + Vector2(16, 0), tip + Vector2(24, 44), tip + Vector2(-24, 44)]), Color("b9c2d4"))
		_box(o, Rect2(tip + Vector2(-32, 42), Vector2(64, 68)), Color("e5484f"), 16, Color(1, 1, 1, 0.35), 2, 8)
		o.draw_line(tip + Vector2(-20, 58), tip + Vector2(20, 58), Color(0, 0, 0, 0.3), 5.0)
		o.draw_line(tip + Vector2(-20, 74), tip + Vector2(20, 74), Color(0, 0, 0, 0.3), 5.0)
		o.draw_line(tip + Vector2(0, 104), hand, Color("2a3247"), 34.0, true)
		o.draw_line(hand, hand + Vector2(16, 90), Color("2a3247"), 30.0, true)


# ---------------------------------------------------------------- scene: fittings

func _closeup_bg(o: CanvasItem) -> void:
	_bench_bg(o, Color("202b46"), Color("0c1322"))


func _fit_header(o: CanvasItem, id: String, n_text: String) -> void:
	_box(o, Rect2(232, 24, 444, 128), Color("f4f6fc"), 20, Color("c3ccdf"), 2, 10)
	_txt(o, Vector2(454, 70), n_text, 24, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 420.0, UI.font_title)
	_txt(o, Vector2(454, 116), "%s · %s" % [tr("WL_PART_" + _part_key(id)), "OUT" if id.ends_with("_out") else "IN"], 24, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 420.0)
	_draw_minimap(o, Rect2(24, 24, 190, 220), -1)
	var sc := minf((190.0 - 16) / DW, (220.0 - 16) / DH)
	var off := Vector2(24, 24) + (Vector2(190, 220) - Vector2(DW, DH) * sc) * 0.5
	var p: Vector2 = off + _port[id] * sc
	o.draw_arc(p, 11 + sin(_t * 6.0) * 3.0, 0, TAU, 20, UI.GOLD, 4.0, true)


func _part_key(id: String) -> String:
	match id.get_slice("_", 0):
		"res":
			return "RES"
		"pump":
			return "PUMP"
		"cpu":
			return "BLOCK"
		_:
			return "RAD"


func _draw_fit(o: CanvasItem, base: Transform2D) -> void:
	var id: String = _fits[mini(_fit_i, _fits.size() - 1)]
	_closeup_bg(o)
	_fit_header(o, id, tr("WL_FIT_N").format({"n": _fit_i + 1, "total": _fits.size()}))
	if _sub == 0:
		_draw_fit_side(o)
	else:
		_draw_fit_front(o, base)


func _draw_fit_side(o: CanvasItem) -> void:
	var cy := 500.0
	# the part with the threaded port
	_box(o, Rect2(36, cy - 170, 144, 340), Color("313c55"), 24, Color("5d6a87"), 3, 14)
	_hgrad(o, Rect2(48, cy - 156, 120, 312), Color(1, 1, 1, 0.09), Color(0, 0, 0, 0.2))
	for y in [cy - 140.0, cy + 140.0]:
		o.draw_circle(Vector2(108, y), 12, Color("c9d2e4"), true, -1.0, true)
		o.draw_line(Vector2(100, y), Vector2(116, y), Color("434d66"), 4.0)
	# hex base of the fitting and its stub with the O-ring groove
	_box(o, Rect2(178, cy - 90, 74, 180), Color("aab4c8"), 12, Color("e8edf8"), 2, 8)
	_vgrad(o, Rect2(182, cy - 86, 66, 172), Color(1, 1, 1, 0.45), Color(0, 0, 0, 0.3))
	for y2 in [cy - 30.0, cy + 30.0]:
		o.draw_line(Vector2(180, y2), Vector2(250, y2), Color(0.3, 0.36, 0.5, 0.7), 3.0)
	_box(o, Rect2(250, cy - 64, 70, 128), Color("c5cede"), 6, Color("e8edf8"), 1)
	for k in 8:
		o.draw_line(Vector2(256 + k * 8, cy - 62), Vector2(260 + k * 8, cy + 62), Color(0.35, 0.4, 0.55, 0.55), 3.0)
	# the tube sliding in
	var x := _push_x()
	var tw := 92.0
	_box(o, Rect2(x + 6, cy - tw * 0.5 + 10, 720 - x, tw), Color(0, 0, 0, 0.28), 16)
	_box(o, Rect2(x, cy - tw * 0.5, 690 - x, tw), Color(0.74, 0.86, 1.0, 0.42), 14, Color(0.93, 0.97, 1.0, 0.85), 3)
	_box(o, Rect2(x + 4, cy - tw * 0.5 + 12, 686 - x - 4, 14), Color(1, 1, 1, 0.5), 7)
	_box(o, Rect2(x + 4, cy + 18, 686 - x - 4, 8), Color(1, 1, 1, 0.2), 4)
	o.draw_line(Vector2(x, cy - tw * 0.5 + 4), Vector2(x, cy + tw * 0.5 - 4), Color(1, 1, 1, 0.9), 5.0, true)
	# O-ring in front of the stub
	_box(o, Rect2(300, cy - 70, 14, 140), Color("14171f"), 7, Color("3c4353"), 1)
	# compression collar riding on the tube
	var cx := clampf(x + 70.0, 370.0, 600.0)
	var collar := Rect2(cx - 34, cy - 74, 68, 148)
	_box(o, collar, Color("b9c3d6"), 16, Color("f0f4fc"), 2, 10)
	for k2 in 12:
		o.draw_line(Vector2(collar.position.x + 8, collar.position.y + 10 + k2 * 11.4), Vector2(collar.end.x - 8, collar.position.y + 10 + k2 * 11.4), Color(0.3, 0.36, 0.5, 0.8), 4.0)
	_hgrad(o, Rect2(collar.position + Vector2(3, 3), Vector2(30, 142)), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0))
	if _push < 1.0:
		var w := 16.0 * sin(_t * 5.0)
		_arrow(o, Vector2(600 + w, cy - 130), Vector2(440 + w, cy - 130), UI.GOLD, 11.0)
		o.draw_arc(Vector2(318, cy), 92 + 5 * sin(_t * 6.0), PI * 0.65, PI * 1.35, 24, Color(UI.GOLD, 0.9), 5.0, true)
	else:
		_check_mark(o, Vector2(340, cy - 130), UI.GREEN)
	_box(o, Rect2(120, 720, 460, 26), Color(0, 0, 0, 0.45), 13)
	_box(o, Rect2(124, 724, 452.0 * _push, 18), UI.GREEN if _push >= 1.0 else UI.ACCENT, 9)
	_txt(o, Vector2(350, 800), tr("WL_PUSH_HINT"), 21, Color(0.85, 0.9, 1.0, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 640.0)


func _draw_fit_front(o: CanvasItem, base: Transform2D) -> void:
	var c := _twist_c()
	var zoom := 1.0 - 0.25 * _fit_in
	o.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(zoom, zoom), 0.0, c - c * zoom))
	var tq := _torque(_turn)
	# the hex base behind the collar
	var hex := PackedVector2Array()
	for k in 6:
		var a := TAU * k / 6.0 + PI / 6.0
		hex.append(c + Vector2(cos(a), sin(a)) * 224.0)
	var sh := PackedVector2Array()
	for p in hex:
		sh.append(p + Vector2(10, 14))
	o.draw_colored_polygon(sh, Color(0, 0, 0, 0.3))
	o.draw_polygon(hex, PackedColorArray([Color("8d99b2"), Color("c9d2e4"), Color("e6ebf6"), Color("aab4ca"), Color("7884a0"), Color("6c7894")]))
	# knurled collar, turning with the finger
	o.draw_circle(c, 184, Color("5b6682"), true, -1.0, true)
	var knurl := 36
	for k2 in knurl:
		var a0 := TAU * k2 / knurl + _turn
		var a1 := a0 + TAU / knurl * 0.55
		o.draw_colored_polygon(PackedVector2Array([c + Vector2(cos(a0), sin(a0)) * 140.0, c + Vector2(cos(a0), sin(a0)) * 196.0,
			c + Vector2(cos(a1), sin(a1)) * 196.0, c + Vector2(cos(a1), sin(a1)) * 140.0]), Color("b9c4da"))
	o.draw_circle(c, 156, Color("aeb9d0"), true, -1.0, true)
	o.draw_circle(c, 146, Color("d5dcec"), true, -1.0, true)
	o.draw_circle(c, 128, Color("8b97b0"), true, -1.0, true)
	# mark that shows the rotation
	var mk := c + Vector2(cos(_turn - PI / 2), sin(_turn - PI / 2)) * 137.0
	o.draw_circle(mk, 13, UI.DANGER, true, -1.0, true)
	o.draw_circle(mk, 5, Color.WHITE)
	# tube end with O-ring
	o.draw_circle(c, 114, Color("161a24"), true, -1.0, true)
	o.draw_circle(c, 98, Color(0.74, 0.86, 1.0, 0.75), true, -1.0, true)
	o.draw_circle(c, 70, Color("0c1322"), true, -1.0, true)
	o.draw_arc(c, 84, -2.5, -1.1, 16, Color(1, 1, 1, 0.7), 12.0, true)
	if _crack > 0.0:
		var ca := clampf(_crack, 0.0, 1.0)
		o.draw_polyline(PackedVector2Array([c + Vector2(-60, -200), c + Vector2(-30, -140), c + Vector2(-70, -90), c + Vector2(-40, -40)]), Color(UI.DANGER, ca), 9.0, true)
		o.draw_polyline(PackedVector2Array([c + Vector2(80, 180), c + Vector2(50, 120), c + Vector2(100, 90)]), Color(UI.DANGER, ca), 9.0, true)
		o.draw_circle(c, 114, Color(1.0, 0.2, 0.2, 0.35 * ca), true, -1.0, true)
	o.draw_set_transform_matrix(base)
	# direction arrow
	if tq < 0.65 and _crack <= 0.0:
		var a2 := fmod(_t * 1.8, TAU)
		o.draw_arc(c, 258, a2, a2 + 1.5, 24, Color(UI.GOLD, 0.95), 10.0, true)
		var tip := a2 + 1.5
		var e := c + Vector2(cos(tip), sin(tip)) * 258.0
		var d := Vector2(-sin(tip), cos(tip))
		var n := Vector2(cos(tip), sin(tip))
		o.draw_colored_polygon(PackedVector2Array([e + d * 30, e + n * 18, e - n * 18]), UI.GOLD)
	_draw_torque(o, tq)


func _draw_torque(o: CanvasItem, tq: float) -> void:
	var g := Rect2(80, 790, 540, 34)
	_box(o, g.grow(6), Color(0, 0, 0, 0.55), 18)
	var tx := func(v: float) -> float: return g.position.x + g.size.x * clampf(v / 1.2, 0.0, 1.0)
	o.draw_rect(Rect2(tx.call(0.65), g.position.y, tx.call(0.95) - tx.call(0.65), g.size.y), Color(UI.GREEN, 0.75))
	o.draw_rect(Rect2(tx.call(1.05), g.position.y, g.end.x - tx.call(1.05), g.size.y), Color(UI.DANGER, 0.8))
	var col := UI.GREEN if tq >= 0.65 and tq <= 0.95 else (UI.DANGER if tq > 0.95 else Color.WHITE)
	o.draw_rect(Rect2(g.position.x, g.position.y + 9, tx.call(tq) - g.position.x, g.size.y - 18), Color(col, 0.95))
	o.draw_line(Vector2(tx.call(tq), g.position.y - 10), Vector2(tx.call(tq), g.end.y + 10), Color.WHITE, 6.0)
	_txt(o, Vector2(350, 762), tr("WL_TORQUE"), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 540.0)
	_txt(o, Vector2(350, 866), tr("WL_HAND"), 19, Color(0.85, 0.9, 1.0, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 600.0)


# ---------------------------------------------------------------- scene: unplugging and the jumper

func _cable(o: CanvasItem, pts: PackedVector2Array, cols: Array, w: float) -> void:
	o.draw_polyline(_offset_path(pts, 0.0), Color(0, 0, 0, 0.35), w * cols.size() + 8.0, true)
	for i in cols.size():
		var off := (i - (cols.size() - 1) * 0.5) * w
		o.draw_polyline(_offset_path(pts, off), cols[i], w - 1.5, true)


func _draw_unplug(o: CanvasItem) -> void:
	_closeup_bg(o)
	# motherboard edge
	_box(o, Rect2(30, 190, 420, 580), Color("182a38"), 18, Color("2c495f"), 3, 10)
	for tr_pts in _traces:
		var pts := PackedVector2Array()
		for p in tr_pts:
			pts.append(p)
		o.draw_polyline(pts, Color(0.35, 0.75, 0.7, 0.1), 2.0)
	_box(o, Rect2(60, 230, 230, 300), Color("2d3a50"), 14, Color("4d5c78"), 2, 8)
	o.draw_circle(Vector2(175, 380), 70, Color("1d2739"), true, -1.0, true)
	_txt(o, Vector2(175, 388), "CPU", 28, Color(1, 1, 1, 0.35))
	# 24-pin socket
	var sock := Rect2(372, 270, 80, 320)
	_box(o, sock, Color("e6dfcd"), 8, Color("fffaf0"), 2, 8)
	for k in 12:
		for j in 2:
			o.draw_rect(Rect2(sock.position + Vector2(14 + j * 30, 14 + k * 25), Vector2(20, 14)), Color("2c3245"))
	# GPU power socket
	_box(o, Rect2(130, 690, 260, 130), Color("20293b"), 16, Color("46556f"), 2, 10)
	_txt(o, Vector2(260, 790), "GPU", 30, Color(1, 1, 1, 0.3))
	_box(o, Rect2(170, 686, 162, 40), Color("e6dfcd"), 6, Color("fffaf0"), 1)
	# the plugs with their bundles
	var yellow := Color("ffd21f")
	var red := Color("e53935")
	var orange := Color("ff8c1a")
	var black := Color("161a22")
	var pr := _p24_rect()
	var pc := pr.get_center()
	_cable(o, _bezier(Vector2(pr.end.x - 6, pc.y), Vector2(pr.end.x + 90, pc.y), Vector2(640, 660), Vector2(720, 700), 24),
		[orange, black, red, black, yellow, black, orange, black], 12.0)
	_draw_plug(o, pr, 2, 12)
	var gr := _p8_rect()
	var gc := gr.get_center()
	_cable(o, _bezier(Vector2(gc.x, gr.position.y + 6), Vector2(gc.x, gr.position.y - 90), Vector2(520, gr.position.y - 140), Vector2(720, gr.position.y - 60), 24),
		[yellow, yellow, black, black, yellow, black], 11.0)
	_draw_plug(o, gr, 4, 2)
	# hints
	var blink := 0.5 + 0.5 * sin(_t * 6.0)
	if _p24 < 1.0:
		_arrow(o, Vector2(470 + _p24 * 150, 230 + blink * 6), Vector2(590 + _p24 * 150, 230 + blink * 6), UI.GOLD, 10.0)
		o.draw_rect(pr.grow(8), Color(UI.GOLD, 0.45 + 0.4 * blink), false, 5.0)
	else:
		_check_mark(o, Vector2(pr.get_center().x, pr.position.y - 30), UI.GREEN)
	if _p8 < 1.0:
		_arrow(o, Vector2(400, 690 - _p8 * 100), Vector2(400, 590 - _p8 * 100), UI.GOLD, 10.0)
		o.draw_rect(gr.grow(8), Color(UI.GOLD, 0.45 + 0.4 * blink), false, 5.0)
	else:
		_check_mark(o, Vector2(gr.position.x - 34, gr.get_center().y), UI.GREEN)
	_pill(o, Vector2(350, 110), tr("WL_PUMP_ONLY"), 24, Color("f4f6fc"), UI.TEXT, 620.0)
	_txt(o, Vector2(350, 880), tr("WL_PUMP_ONLY_D"), 19, Color(0.85, 0.9, 1.0, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 650.0)


func _draw_plug(o: CanvasItem, r: Rect2, cols: int, rows: int) -> void:
	_box(o, r, Color("1c2230"), 10, Color("596783"), 3, 10)
	var cw := (r.size.x - 16.0) / cols
	var rh := (r.size.y - 16.0) / rows
	for i in cols:
		for j in rows:
			var cell := Rect2(r.position + Vector2(8 + i * cw, 8 + j * rh), Vector2(cw - 4, rh - 4))
			_box(o, cell, Color("0c0f17"), 3)
			o.draw_rect(cell.grow(-4), Color("b78d3f"))


func _draw_jumper(o: CanvasItem) -> void:
	_closeup_bg(o)
	# power supply, switched off
	_box(o, Rect2(40, 40, 620, 220), Color("1b2232"), 22, Color("46557a"), 3, 12)
	_fan(o, Vector2(150, 150), 76, _t * 9.0 if _jumped else 0.0, 0.35 if _jumped else 0.0)
	_txt(o, Vector2(440, 96), tr("WL_PSU_OFF" if not _jumped else "WL_PSU_READY"), 26, Color.WHITE if not _jumped else UI.GREEN, HORIZONTAL_ALIGNMENT_CENTER, 400.0, UI.font_title)
	_draw_switch(o, Rect2(365, 132, 150, 80), false)
	_cable(o, _bezier(Vector2(565, 190), Vector2(660, 220), Vector2(650, 340), Vector2(600, 398), 24),
		[Color("ff8c1a"), Color("161a22"), Color("e53935"), Color("19c35a"), Color("ffd21f"), Color("161a22")], 8.0)
	# the connector with all 24 pins
	var body := Rect2(30, 372, 640, 220)
	_box(o, body, Color("12161f"), 18, Color("5b6884"), 3, 14)
	_box(o, Rect2(290, 340, 120, 36), Color("12161f"), 8, Color("5b6884"), 3)
	for i in PINS.size():
		var p := _pin_pos(i)
		var cell := Rect2(p - Vector2(23, 30), Vector2(46, 60))
		var n: String = PINS[i]
		_box(o, cell, Color("262d3d"), 8, Color("4a5570"), 1)
		var strip := Rect2(cell.position + Vector2(5, 4 if i >= 12 else 48), Vector2(36, 8))
		_box(o, strip, PIN_COL[n] if n != "GND" else Color("05070b"), 4, Color(1, 1, 1, 0.5), 1)
		o.draw_rect(Rect2(p - Vector2(11, 11), Vector2(22, 22)), Color("05070b"))
		o.draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 14)), Color("c9a552"))
		_txt(o, Vector2(p.x, p.y - 40 if i >= 12 else p.y + 54), str(i + 1), 17, Color(0.85, 0.9, 1.0))
	# labels for the two that matter are not given: the colours and the legend are
	var legend := [["PS_ON", PIN_COL["PS_ON"]], ["GND", Color("05070b")], ["+12V", PIN_COL["12"]], ["+5V", PIN_COL["5"]], ["+3.3V", PIN_COL["3.3"]]]
	for k in legend.size():
		var x := 92.0 + k * 128.0
		_box(o, Rect2(x - 46, 638, 22, 22), legend[k][1], 5, Color(1, 1, 1, 0.6), 2)
		_txt(o, Vector2(x + 14, 656), str(legend[k][0]), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 74.0)
	# the jumper wire
	var a: Vector2 = _tips[0].pos
	var b: Vector2 = _tips[1].pos
	var sag := 90.0 if _tips[0].pin < 0 or _tips[1].pin < 0 else 110.0
	var wire := _bezier(a + Vector2(0, 26), a + Vector2(0, sag), b + Vector2(0, sag), b + Vector2(0, 26), 30)
	o.draw_polyline(wire, Color(0, 0, 0, 0.35), 18.0, true)
	o.draw_polyline(wire, Color("19c35a") if _jumped else Color("e8edf8"), 12.0, true)
	for k2 in 2:
		var tip: Vector2 = _tips[k2].pos
		_box(o, Rect2(tip.x - 8, tip.y - 4, 16, 34), Color("c9d2e4"), 6, Color("eef2fb"), 1, 4)
		_box(o, Rect2(tip.x - 14, tip.y + 18, 28, 22), Color("e5484f"), 8, Color(1, 1, 1, 0.3), 1)
		if _tips[k2].pin < 0 and _tip_drag != k2:
			o.draw_arc(tip, 30 + 5 * sin(_t * 6.0 + k2), 0, TAU, 28, Color(UI.GOLD, 0.9), 4.0, true)
	if _spark > 0.0:
		_glow(o, a, 110.0 * _spark, Color(1.0, 0.8, 0.3, 0.8 * _spark))
		_glow(o, b, 110.0 * _spark, Color(1.0, 0.8, 0.3, 0.8 * _spark))
		for k3 in 6:
			var q := a.lerp(b, k3 / 5.0) + Vector2(sin(k3 * 9.0 + _t * 60.0), cos(k3 * 7.0 + _t * 55.0)) * 22.0
			o.draw_line(q, q + Vector2(14, -18), Color(1.0, 0.9, 0.5, _spark), 4.0, true)
	# magnifier above the finger
	if _tip_drag >= 0:
		var tp: Vector2 = _tips[_tip_drag].pos
		var near := _pin_near(tp, _tip_drag)
		var mc := tp + Vector2(0, -128)
		mc.x = clampf(mc.x, 90.0, 610.0)
		o.draw_circle(mc, 66, Color(0.05, 0.08, 0.14, 0.95), true, -1.0, true)
		o.draw_arc(mc, 66, 0, TAU, 40, Color.WHITE, 5.0, true)
		if near >= 0:
			var nm: String = PINS[near]
			_box(o, Rect2(mc - Vector2(34, 42), Vector2(68, 28)), PIN_COL[nm] if nm != "GND" else Color("05070b"), 8, Color.WHITE, 2)
			_txt(o, mc + Vector2(0, 14), "%d" % (near + 1), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1.0, UI.font_title)
			_txt(o, mc + Vector2(0, 44), nm, 20, Color(0.85, 0.95, 1.0))
		else:
			_txt(o, mc + Vector2(0, 8), "…", 34, Color.WHITE)


# ---------------------------------------------------------------- scenes: fill, leak, bleed, test

func _fill_view(o: CanvasItem, base: Transform2D, extra := {}) -> void:
	var opts := {"tubes": "real", "fill": _loop_fill, "level": _level / 100.0, "pump": _pump, "switch": true,
		"switch_on": _pump, "flow": _pump and _loop_fill >= 1.0, "lit": 0.0}
	opts.merge(extra, true)
	_draw_case(o, opts)
	for i in 4:
		if _towels[i]:
			_draw_towel(o, _towel_spot(i), _stain if i == _leak_i else 0.0)


func _draw_fill(o: CanvasItem, base: Transform2D) -> void:
	_fill_view(o, base)
	if _sub == 0:
		for i in 4:
			if not _towels[i]:
				var s := _towel_spot(i)
				var k := 0.5 + 0.5 * sin(_t * 5.0 + i)
				o.draw_rect(Rect2(s - Vector2(46, 30), Vector2(92, 60)).grow(k * 4.0), Color(UI.GOLD, 0.9), false, 4.0)
		var st := _towel_stack()
		for k2 in 4:
			_box(o, Rect2(st + Vector2(-46, -22 - k2 * 5.0), Vector2(92, 52)), Color("eef2f8"), 9, Color("c4ccdb"), 1, 4)
		_pill(o, st + Vector2(0, 54), tr("WL_TOWELS"), 17, Color(0, 0, 0, 0.65), Color.WHITE, 180.0)
		if _towel_drag:
			_draw_towel(o, _pos + Vector2(0, -36), 0.0)
		return
	# loop progress
	_box(o, Rect2(150, 743, 370, 30), Color(0, 0, 0, 0.65), 15)
	_box(o, Rect2(154, 747, maxf(14.0, 362.0 * _loop_fill), 22), _coolant, 11)
	_txt(o, Vector2(335, 766), "%s %d%%" % [tr("WL_LOOP"), int(_loop_fill * 100.0)], 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 340.0)
	_pill(o, _switch_rect().get_center() + Vector2(0, -68), tr("WL_PUMP_HOLD"), 18, Color(0, 0, 0, 0.7), Color.WHITE, 210.0)
	if _dry_t > 0.0 and int(_t * 8.0) % 2 == 0:
		_box(o, _mr(R_PUMP).grow(12), Color(0, 0, 0, 0), 20, UI.DANGER, 8)
		_pill(o, _mr(R_PUMP).get_center() + Vector2(-70 if not _mirror else 70, -86), tr("WL_DRY"), 22, UI.DANGER, Color.WHITE, 240.0)
	# bottle
	var at := _bottle_at()
	var tilt := _bottle_tilt()
	if _pouring:
		var mouth := _bottle_mouth()
		var fp := _fill_port()
		var mid := (mouth + fp) * 0.5 + Vector2(0, -12)
		var stream := _bezier(mouth, mid, mid, fp, 14)
		o.draw_polyline(stream, Color(_coolant, 0.95), 13.0, true)
		o.draw_polyline(stream, Color(1, 1, 1, 0.55), 4.0, true)
	_draw_bottle(o, at, _coolant, tilt, 1.0, base)
	if not _bottle_drag:
		_pill(o, at + Vector2(0, 110), tr("WL_POUR"), 18, Color(0, 0, 0, 0.7), Color.WHITE, 220.0)
		var k3 := 0.5 + 0.5 * sin(_t * 4.0)
		_arrow(o, at + Vector2(46 if not _mirror else -46, -84), _fill_port() + Vector2(-44 if not _mirror else 44, 18 + k3 * 6.0), Color(UI.GOLD, 0.85), 7.0)
	if _spill > 0.0:
		var r := _mr(R_RES)
		for k4 in 5:
			var dx := r.position.x + 6 + k4 * 21.0
			var dh := 60.0 * (1.2 - _spill) + 10.0
			o.draw_line(Vector2(dx, r.position.y - 16), Vector2(dx, r.position.y - 16 + dh * (1.0 + 0.3 * (k4 % 3))), Color(_coolant, 0.9), 6.0, true)
	# warning line when the level is above MAX
	if _level > 90.0:
		_pill(o, _fill_port() + Vector2(-96 if not _mirror else 96, -8), tr("WL_ENOUGH"), 20, UI.WARN, Color.WHITE, 170.0)


func _draw_leak(o: CanvasItem, base: Transform2D) -> void:
	_fill_view(o, base)
	var port: Vector2 = _port[_leak_port()]
	var spot := _towel_spot(_leak_i)
	if _leaking():
		var p := port.lerp(spot, pow(_drip, 2.0))
		var sz := 4.0 + 8.0 * clampf(_drip * 2.0, 0.0, 1.0)
		o.draw_circle(p, sz, _coolant, true, -1.0, true)
		o.draw_colored_polygon(PackedVector2Array([p + Vector2(-sz * 0.8, -sz * 0.3), p + Vector2(0, -sz * 2.1), p + Vector2(sz * 0.8, -sz * 0.3)]), _coolant)
		o.draw_circle(p + Vector2(-sz * 0.3, -sz * 0.3), sz * 0.3, Color(1, 1, 1, 0.8))
		o.draw_circle(port, 7, Color(_coolant, 0.9))
	# once the pump is off, the fittings can be touched
	if _sub == 2:
		for i in 4:
			var q: Vector2 = _port[_fits[i]]
			o.draw_arc(q, 34 + 4 * sin(_t * 5.0 + i * 1.7), 0, TAU, 28, Color(UI.GOLD, 0.9), 5.0, true)
	if _sub == 1 or _sub == 4:
		var sw := _switch_rect()
		o.draw_rect(sw.grow(16 + 4 * sin(_t * 6.0)), UI.GOLD, false, 6.0)
		_pill(o, sw.get_center() + Vector2(0, -84), tr("WL_PUMP_OFF" if _sub == 1 else "WL_PUMP_ON"), 22, UI.GOLD, UI.TEXT, 230.0)
	_box(o, Rect2(150, 743, 370, 30), Color(0, 0, 0, 0.65), 15)
	_txt(o, Vector2(335, 766), tr("WL_PUMP_RUN" if _pump else "WL_PUMP_STOP"), 18, UI.GREEN if _pump else Color(1, 0.75, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 340.0)


func _draw_leak_twist(o: CanvasItem, base: Transform2D) -> void:
	_closeup_bg(o)
	_fit_header(o, _leak_port(), tr("WL_LEAK_FIT"))
	_draw_fit_front(o, base)
	_draw_towel(o, Vector2(92, 700), _stain)


func _draw_bleed(o: CanvasItem, base: Transform2D) -> void:
	var c := Vector2(350, 470)
	var tilted := base * Transform2D(deg_to_rad(_tilt), c) * Transform2D(0.0, -c)
	o.draw_set_transform_matrix(tilted)
	_fill_view(o, tilted, {"level": clampf((_level - 8.0) / 100.0, 0.3, 0.9), "switch": false, "flow": true})
	# trapped air
	for a in _air:
		if a.out:
			continue
		var p: Vector2 = a.pos
		var wob := Vector2(sin(_t * 7.0 + p.x), cos(_t * 5.0 + p.y)) * 2.0
		_glow(o, p, 56.0, Color(1, 1, 1, 0.22 + 0.1 * sin(_t * 5.0)))
		for k in 7:
			var off := Vector2(cos(k * 2.4), sin(k * 1.9)) * (6.0 + k * 3.2)
			var br := 11.0 - k
			o.draw_circle(p + off + wob, br, Color(0.95, 0.98, 1.0, 0.75), true, -1.0, true)
			o.draw_arc(p + off + wob, br, 0, TAU, 14, Color(1, 1, 1, 0.95), 1.6, true)
			o.draw_circle(p + off + wob + Vector2(-br * 0.3, -br * 0.3), br * 0.25, Color.WHITE)
		match a.kind:
			"tap":
				var k2 := fmod(_t * 1.4, 1.0)
				o.draw_arc(p, 30 + k2 * 34.0, 0, TAU, 32, Color(UI.GOLD, 1.0 - k2), 5.0, true)
				_pill(o, p + Vector2(0, -62), tr("WL_TAP"), 20, UI.GOLD, UI.TEXT, 150.0)
			"left":
				var w := 7.0 * sin(_t * 5.0)
				_arrow(o, p + Vector2(50 + w, -44), p + Vector2(-50 + w, -44), UI.GOLD, 9.0)
			"right":
				var w2 := 7.0 * sin(_t * 5.0)
				_arrow(o, p + Vector2(-50 + w2, -44), p + Vector2(50 + w2, -44), UI.GOLD, 9.0)
	# bubbles on their way to the reservoir
	for b in _travel:
		var r := _mr(R_RES)
		var lvl := clampf((_level - 8.0) / 100.0, 0.3, 0.9)
		var surf := Vector2(r.get_center().x + b.off * 5.0, r.end.y - 6 - (r.size.y - 12) * lvl)
		var p2: Vector2
		if b.pop > 0.0:
			p2 = _port.res_in.lerp(surf, clampf(1.0 - b.pop / 0.6, 0.0, 1.0))
		else:
			var d := clampf(b.d, 0.0, _loop_len)
			p2 = _path_at(_loop_pts, d) + Vector2(b.off, b.off * 0.5)
			p2 = b.from.lerp(p2, b.mix)
		o.draw_circle(p2, b.r, Color(0.96, 0.99, 1.0, 0.85), true, -1.0, true)
		o.draw_circle(p2 - Vector2(b.r, b.r) * 0.3, b.r * 0.3, Color.WHITE)
	o.draw_set_transform_matrix(base)
	for rg in _rings:
		var k3: float = rg.t / 0.5
		o.draw_arc(rg.p, 16 + k3 * 90.0, 0, TAU, 36, Color(1, 1, 1, 1.0 - k3), 8.0 * (1.0 - k3) + 1.0, true)
	var left := 0
	for a2 in _air:
		if not a2.out:
			left += 1
	var air := clampf((left * 14.0 + _travel.size()) / 42.0, 0.0, 1.0)
	_box(o, Rect2(150, 743, 370, 30), Color(0, 0, 0, 0.65), 15)
	_box(o, Rect2(154, 747, maxf(14.0, 362.0 * air), 22), Color(0.82, 0.92, 1.0, 0.95), 11)
	_txt(o, Vector2(335, 766), "%s %d%%" % [tr("WL_AIR"), int(round(air * 100.0))], 18, Color("16213a") if air > 0.5 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 340.0)
	var ay := 852.0
	var w3 := 14.0 * sin(_t * 3.0)
	_arrow(o, Vector2(300 + w3, ay), Vector2(190 + w3, ay), Color(1, 1, 1, 0.6), 8.0)
	_arrow(o, Vector2(400 + w3, ay), Vector2(510 + w3, ay), Color(1, 1, 1, 0.6), 8.0)
	_txt(o, Vector2(350, 906), tr("WL_TILT_HINT"), 19, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 640.0)


func _draw_test(o: CanvasItem, base: Transform2D) -> void:
	var running := _sub >= 1
	var lit := clampf(_run_t / 0.8, 0.0, 1.0) if running else 0.0
	var level := clampf((_level - 8.0) / 100.0, 0.3, 0.9)
	_draw_case(o, {"tubes": "real", "fill": 1.0, "level": level, "pump": running, "flow": running, "lit": lit, "switch": false,
		"spin": _t * 16.0 if running else 0.4})
	if _sub == 0:
		var pc := _power_c()
		var k := 0.5 + 0.5 * sin(_t * 5.0)
		_glow(o, pc, 120.0, Color(UI.ACCENT2, 0.5))
		o.draw_circle(pc, 58, Color("2a3550"), true, -1.0, true)
		o.draw_circle(pc, 50, Color("1b2232"), true, -1.0, true)
		o.draw_arc(pc, 24, -PI * 0.32, PI * 1.32, 28, Color(1, 1, 1, 0.95), 8.0, true)
		o.draw_line(pc + Vector2(0, -32), pc + Vector2(0, -6), Color(1, 1, 1, 0.95), 8.0, true)
		o.draw_arc(pc, 66 + k * 8.0, 0, TAU, 40, Color(UI.GOLD, 0.9), 5.0, true)
		return
	_draw_monitor(o)
	if _sub == 2:
		_draw_result(o)


func _draw_monitor(o: CanvasItem) -> void:
	var r := Rect2(40, 476, 620, 290)
	_box(o, r, Color(0.04, 0.07, 0.13, 0.95), 24, Color("4a5a80"), 3, 16)
	var cpu_col := UI.GREEN if _cpu_t < 70.0 else (UI.WARN if _cpu_t < 85.0 else UI.DANGER)
	_txt(o, Vector2(r.position.x + 150, r.position.y + 34), tr("WL_CPU"), 18, Color(0.8, 0.86, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 270.0)
	_txt(o, Vector2(r.position.x + 150, r.position.y + 86), "%d°C" % int(round(_cpu_t)), 48, cpu_col, HORIZONTAL_ALIGNMENT_CENTER, 270.0, UI.font_title)
	_txt(o, Vector2(r.end.x - 150, r.position.y + 34), tr("WL_WATER"), 18, Color(0.8, 0.86, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 270.0)
	_txt(o, Vector2(r.end.x - 150, r.position.y + 86), "%d°C" % int(round(_water_t)), 48, _coolant.lightened(0.25), HORIZONTAL_ALIGNMENT_CENTER, 270.0, UI.font_title)
	var g := Rect2(r.position + Vector2(20, 108), Vector2(r.size.x - 40, 162))
	_box(o, g, Color(1, 1, 1, 0.05), 12)
	for k in 4:
		var y := g.end.y - g.size.y * k / 4.0
		o.draw_line(Vector2(g.position.x, y), Vector2(g.end.x, y), Color(1, 1, 1, 0.08), 1.0)
		_txt(o, Vector2(g.position.x + 6, y - 4), "%d°" % (20 + k * 22), 12, Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_LEFT)
	var n := 62.0
	for series in [[0, cpu_col], [1, _coolant.lightened(0.25)]]:
		var idx: int = series[0]
		var pts := PackedVector2Array()
		for i in _hist.size():
			var v: float = _hist[i][idx]
			pts.append(Vector2(g.position.x + g.size.x * minf(i, n) / n, g.end.y - g.size.y * clampf((v - 20.0) / 88.0, 0.0, 1.0)))
		if pts.size() > 1:
			o.draw_polyline(pts, series[1], 5.0, true)


func _draw_result(o: CanvasItem) -> void:
	var r := Rect2(50, 180, 600, 560)
	o.draw_rect(Rect2(4, 4, 692, 932), Color(0.02, 0.03, 0.06, 0.55))
	_box(o, r, Color("f5f7fd"), 30, Color("b8c3dc"), 3, 24)
	var ok := _mistakes < MAX_MISTAKES
	var title: String = ["WL_R0", "WL_R1", "WL_R2", "WL_R3"][stars]
	_txt(o, Vector2(350, r.position.y + 58), tr(title), 30, UI.GREEN.darkened(0.1) if ok else UI.DANGER, HORIZONTAL_ALIGNMENT_CENTER, 560.0, UI.font_title)
	var tex := Icons.tex("star-fill", 180)
	for i in 3:
		var c := Vector2(230 + i * 120, r.position.y + 138)
		var appear := clampf((_run_t - 5.0 - i * 0.22) * 3.0, 0.0, 1.0)
		var filled := i < stars
		var sz := 96.0 * (1.0 if i != 1 else 1.18)
		o.draw_texture_rect(tex, Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(0.75, 0.79, 0.88, 0.7))
		if filled and appear > 0.0:
			var s2 := sz * (0.6 + 0.4 * appear + 0.12 * sin(appear * PI))
			o.draw_texture_rect(tex, Rect2(c - Vector2(s2, s2) * 0.5, Vector2(s2, s2)), false, UI.GOLD)
	_txt(o, Vector2(350, r.position.y + 232), tr("WL_R_CPU").format({"t": int(round(_final_cpu))}), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 560.0)
	_txt(o, Vector2(350, r.position.y + 268), tr("WL_R_WATER").format({"t": int(round(_final_water))}), 22, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 560.0)
	o.draw_line(Vector2(r.position.x + 40, r.position.y + 290), Vector2(r.end.x - 40, r.position.y + 290), Color(0.1, 0.15, 0.3, 0.12), 3.0)
	if _notes.is_empty():
		o.draw_multiline_string(UI.font_bold, Vector2(r.position.x + 40, r.position.y + 340), tr("WL_R_CLEAN"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 80, 21, 4, UI.TEXT)
	else:
		_txt(o, Vector2(350, r.position.y + 324), tr("WL_R_NOTES"), 19, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 540.0)
		var y := r.position.y + 362.0
		var shown := mini(_notes.size(), 4)
		for i2 in shown:
			o.draw_circle(Vector2(r.position.x + 46, y - 7), 7, UI.WARN, true, -1.0, true)
			var text := tr(_notes[i2])
			o.draw_multiline_string(UI.font_bold, Vector2(r.position.x + 66, y), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 100, 19, 2, UI.TEXT)
			y += UI.font_bold.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 100, 19, 2).y + 14.0
		if _notes.size() > shown:
			_txt(o, Vector2(350, y + 4), "+%d" % (_notes.size() - shown), 19, UI.MUTED)


# ---------------------------------------------------------------- banner

func _draw_banner(o: CanvasItem) -> void:
	if _banner_t <= 0.0 or _banner == "":
		return
	var a := clampf(_banner_t / 0.35, 0.0, 1.0)
	var w := 640.0
	var sz := 22
	var th := UI.font_bold.get_multiline_string_size(_banner, HORIZONTAL_ALIGNMENT_CENTER, w - 40, sz, 4).y
	var h := th + 28.0
	var y := 18.0
	var stage := _stage()
	# keep it clear of the things being worked on
	if stage == "parts":
		y = 262.0 - h * 0.5
	elif stage == "cut":
		y = 830.0 - h * 0.5
	elif stage == "bend":
		y = 700.0
	elif stage == "fit" or (stage == "leak" and _sub == 3):
		y = 170.0
	var r := Rect2(30, y, w, h)
	_box(o, r, Color(0.05, 0.07, 0.12, 0.92 * a), 22, Color(_banner_col, a), 4)
	o.draw_multiline_string(UI.font_bold, Vector2(r.position.x + 20, r.position.y + 14 + sz * 0.95), _banner, HORIZONTAL_ALIGNMENT_CENTER, w - 40, sz, 4, Color(1, 1, 1, a))
