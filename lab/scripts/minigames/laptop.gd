extends Control
## Laptop service: a loud, overheating laptop, done the way a bench technician does it.
##
## off: shut the system down, pull the charger, turn it over → screws: hold each bottom screw (three lengths)
## and park it on the magnetic mat, whose template maps the holes (sometimes one hides under a rubber foot)
## → pry: open the seam with a plastic pick and run it round the clips (force breaks them) → battery: unplug
## it before anything else → swap (swollen battery only): plastic tool, screws out, into the fire box, new one
## → cables: flip the ZIF latch, slide the ribbon out, unplug the fan → sink: loosen 4→1 and lift (dried paste
## sticks: wiggle) → clean: pull the dust felt, spin-test the fan (replace a dead one), hold the blades and
## blow → paste: wipe both faces, squeeze the right amount → seat: heatsink back, tighten 1→4 → connect: fan,
## ribbon, latch, battery last → close: cover, clips, screws back into their own holes (a long screw in a short
## hole punches through the board) → boot: power on, temperatures before and after, 1-3 stars.
##
## Setup vars (all optional): inst, fault "dust"/"paste"/"fan"/"battery", layout 0..2, hidden_screw 0/1,
## seed_value. Emits done(ok) once, ok = mistakes < 3. Needs UI, Sfx and Progress only.

signal done(ok: bool)

const FAULT_LIST := ["dust", "paste", "fan", "battery"]
const FLOW := ["off", "screws", "pry", "battery", "swap", "cables", "sink", "clean", "paste", "seat", "connect", "close", "boot"]
const TEMPS := {"dust": [97, 66], "paste": [101, 64], "fan": [99, 67], "battery": [92, 69]}
const NOISE := {"dust": [55, 36], "paste": [50, 34], "fan": [57, 35], "battery": [49, 35]}

const VIEW_TOP := 212.0
const BAR_H := 184.0
const FULL_VIEW := Rect2(-20, -36, 1040, 750)

# laptop base in "world" units, hinge at the top
const COVER := Rect2(0, 0, 1000, 700)
const SEAM := Rect2(18, 18, 964, 664)
const SEAM_R := 32.0
const CLIPS_N := 8
const LEN_PX := [18.0, 32.0, 48.0]
const LEN_NAME := ["M2×3", "M2×5", "M2×8"]
const LAYOUTS := [
	[[48, 48, 2], [500, 46, 2], [952, 48, 2], [48, 388, 1], [952, 388, 1], [60, 652, 0], [940, 652, 0]],
	[[48, 48, 1], [332, 44, 2], [668, 44, 2], [952, 48, 1], [48, 652, 0], [500, 656, 0], [952, 652, 0]],
	[[48, 62, 2], [952, 62, 2], [500, 352, 0], [48, 430, 1], [952, 430, 1], [300, 652, 0], [700, 652, 0]],
]
const FEET := [Vector2(200, 140), Vector2(800, 140), Vector2(200, 560), Vector2(800, 560)]
const HS_SCREWS := [Vector2(328, 118), Vector2(532, 118), Vector2(328, 290), Vector2(532, 290)]
const HS_NUMS := [[1, 3, 4, 2], [3, 1, 2, 4], [2, 4, 3, 1]]
const FAN_C := Vector2(774, 214)
const FAN_R := 104.0
const FINS := Rect2(662, 38, 228, 56)
const CPU_SUB := Rect2(356, 130, 148, 148)
const CPU_DIE := Rect2(394, 172, 72, 66)
const PLATE := Rect2(364, 142, 132, 124)
const BATTERY := Rect2(128, 442, 744, 228)
const BAT_SCREWS := [Vector2(156, 468), Vector2(844, 468), Vector2(500, 646)]
const BAT_HDR := Rect2(512, 390, 96, 24)
const ZIF := Rect2(560, 312, 66, 44)
const RIB_Y := 334.0
const FAN_HDR := Rect2(634, 376, 58, 26)
const DAUGHTER := Rect2(906, 286, 66, 150)
# close-up of the die and the heatsink plate (its own space)
const D_SUB := Rect2(170, 70, 360, 340)
const D_DIE := Rect2(250, 150, 200, 180)
const D_PLATE := Rect2(150, 500, 400, 300)
const D_SPOT := Rect2(250, 560, 200, 180)
const D_GRID := 8
# cooling module on the bench (its own space)
const B_FINS := Rect2(150, 72, 420, 118)
const B_FELT := Rect2(160, 176, 400, 76)
const B_FAN_C := Vector2(372, 500)
const B_FAN_R := 196.0
const B_HUB := 70.0
const B_PLATE := Rect2(18, 628, 126, 126)

var mode := "laptop_service"
var inst: Dictionary = {}
var pc: Dictionary = {}
var points := 6
var fault := ""
var layout := -1
var hidden_screw := -1
var seed_value := 0

var _rng := RandomNumberGenerator.new()
var _flow: Array = []
var _si := 0
var _sub := ""
var _t := 0.0
var _down := false
var _pos := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _held := ""
var _hold_i := -1
var _grab := Vector2.ZERO
var _start := Vector2.ZERO
var _prog := 0.0
var _from_mat := false        # the held screw was picked up from the mat
var _mat_back := Vector2.ZERO
var _spin_t := 0.0
var _warned := false          # one mistake per gesture
var _mistakes := 0
var _notes: Array = []
var _finished := false
var _result := false          # result card is up
var _card_t := 0.0
var _ready_layout := false
var _msg_t := 0.0
var _msg := ""
var _msg_col := Color.WHITE
var _shake := 0.0
var _timers: Array = []
var _parts: Array = []        # particles
var _floats: Array = []

# camera
var _scene := "desk"
var _cam_c := Vector2(500, 350)
var _cam_s := 0.7
var _cam_v := Vector2(360, 480)
var _cam_from: Array = []
var _cam_to: Array = []
var _cam_t := 1.0
var _mat_on := false
var _trans := ""
var _trans_t := 0.0
var _trans_mid := false
var _trans_cb := Callable()
var _squash := 1.0

# cover screws, feet and clips
var _holes: Array = []        # {p, ln, screw, damaged, seal}
var _screws: Array = []       # {ln, st, hole, mat, hidden, home}
var _feet: Array = []         # {p, off, gone}
var _seam := PackedVector2Array()
var _seam_acc := PackedFloat32Array()
var _seam_len := 0.0
var _clips: Array = []        # {s, p, st}
var _lever := 0.0
var _pick_s := 0.0
var _pick_dir := 0
var _travel := 0.0
var _force := 0.0
var _cover_t := -1.0
var _cover_off := Vector2.ZERO

# connectors
var _bat_off := 0.0
var _fplug := 0.0
var _rib := 0.0
var _latch := 0.0
var _latch_open := false
var _bat_on := true

# heatsink
var _hs_num: Array = []
var _hs_out: Array = [false, false, false, false]
var _hs_next := 4
var _mod_off := Vector2.ZERO
var _mod_on := true
var _mod_fly := -1.0
var _stuck := false
var _wig_x := 0.0
var _wig_dir := 0
var _wig_n := 0
var _hs_turn: Array = [0.0, 0.0, 0.0, 0.0]

# battery swap
var _bs_out: Array = [false, false, false]
var _bs_new: Array = [true, true, true]
var _old_off := Vector2.ZERO
var _old_gone := false
var _new_in := false
var _new_off := Vector2.ZERO
var _frame_move := 0.0
var _speed := 0.0

# bench
var _felt_off := Vector2.ZERO
var _felt_gone := false
var _felt_fly := -1.0
var _felt_bits: Array = []
var _fan_ang := 0.0
var _fan_vel := 0.0
var _fan_dead := false
var _fan_new := false
var _fan_new_t := -1.0
var _fan_held := false
var _spin_last := 0.0
var _spin_v := 0.0
var _spin_on := false
var _motes: Array = []        # {fan, r, a, p, gone, sz}
var _motes_left := 0
var _air := Vector2.ZERO

# die
var _res_die := PackedFloat32Array()
var _res_plate := PackedFloat32Array()
var _paste := 0.0

# desk
var _os := "on"
var _plugged := true
var _plug_off := Vector2.ZERO
var _os_t := 0.0
var _boot_t := 0.0

# decoration
var _traces: Array = []
var _smds: Array = []
var _vias: Array = []
var _felt_dots: Array = []

var _desk: Control
var _ws: Node2D          # world, static (Node2D: a zero-sized Control would be culled once zoomed)
var _wd: Node2D          # world, redrawn every frame
var _over: Control
var _head: Control
var _step: Label
var _lbl: Label
var _stars_ui: Control
var _tools: HBoxContainer
var _btn: Button
var _exit_box: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UI.load_fonts()
	_setup_run()
	_desk = _layer(_draw_desk)
	_ws = _world_layer(_draw_ws)
	_wd = _world_layer(_draw_wd)
	_over = _layer(_draw_over)
	_build_header()
	_build_bar()
	resized.connect(func():
		if _ready_layout:
			_refocus(true)
			queue_redraw())


func _layer(cb: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(cb)
	add_child(c)
	return c


func _world_layer(cb: Callable) -> Node2D:
	var n := Node2D.new()
	n.draw.connect(cb)
	add_child(n)
	return n


func _build_header() -> void:
	var top := UI.mg_header(self)
	_head = top.get_parent() as Control
	var th := UI.hbox(10)
	top.add_child(th)
	var tl := UI.title(tr("LT_TITLE"), 25)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	th.add_child(tl)
	_stars_ui = Control.new()
	_stars_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_ui.custom_minimum_size = Vector2(96, 32)
	_stars_ui.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stars_ui.draw.connect(func():
		for k in 3:
			var on: bool = k < 3 - _mistakes
			_star(_stars_ui, Vector2(16 + k * 32, 16), 15.0, UI.GOLD if on else Color("c9d1de")))
	th.add_child(_stars_ui)
	_lbl = UI.label("", 19, UI.MUTED, false, UI.font_bold)
	th.add_child(_lbl)
	var x := UI.icon_button("x", _ask_exit, UI.CARD2, 56)
	th.add_child(x)
	_step = UI.label("", 19, UI.TEXT, true, UI.font_bold)
	_step.custom_minimum_size.y = 80
	_step.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_step.max_lines_visible = 3
	top.add_child(_step)


func _build_bar() -> void:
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
	_tools = UI.hbox(10)
	_tools.visible = false
	bv.add_child(_tools)
	_btn = UI.primary(tr("DONE"), _check, 64, "check")
	_btn.disabled = true
	bv.add_child(_btn)


func _setup_run() -> void:
	if seed_value != 0:
		_rng.seed = seed_value
	elif inst.has("u"):
		_rng.seed = int(inst.get("u", 1)) * 7919 + 101
	else:
		_rng.randomize()
	var f: String = fault
	if not f in FAULT_LIST:
		f = FAULT_LIST[_rng.randi() % FAULT_LIST.size()]
	fault = f
	if layout < 0 or layout >= LAYOUTS.size():
		layout = _rng.randi() % LAYOUTS.size()
	if hidden_screw < 0:
		hidden_screw = 1 if _rng.randf() < 0.45 else 0
	_flow = FLOW.duplicate()
	if fault != "battery":
		_flow.erase("swap")
	_stuck = fault == "paste"
	_fan_dead = fault == "fan"
	_hs_num = HS_NUMS[_rng.randi() % HS_NUMS.size()]
	var sealed: bool = int(inst.get("s", -1)) == 1 if inst.has("s") else _rng.randf() < 0.3
	for e in LAYOUTS[layout]:
		_holes.append({"p": Vector2(e[0], e[1]), "ln": int(e[2]), "screw": _screws.size(), "damaged": false, "seal": false})
		_screws.append({"ln": int(e[2]), "st": "in", "hole": _holes.size() - 1, "mat": Vector2.ZERO, "hidden": false, "home": _holes.size() - 1})
	if sealed:
		_holes[_rng.randi() % _holes.size()].seal = true
	for k in FEET.size():
		_feet.append({"p": FEET[k], "off": Vector2.ZERO, "gone": false})
	if hidden_screw == 1:
		var fi := _rng.randi() % FEET.size()
		var ln := _rng.randi() % 2
		_holes.append({"p": FEET[fi], "ln": ln, "screw": _screws.size(), "damaged": false, "seal": false})
		_screws.append({"ln": ln, "st": "in", "hole": _holes.size() - 1, "mat": Vector2.ZERO, "hidden": true, "home": _holes.size() - 1})
	_build_seam()
	for k in D_GRID * D_GRID:
		_res_die.append(_rng.randf_range(0.75, 1.0))
		_res_plate.append(_rng.randf_range(0.65, 1.0))
	_build_motes()
	_build_decor()


func _build_motes() -> void:
	var n_fan := 70 if fault == "dust" else 48
	var n_fin := 46 if fault == "dust" else 24
	for k in n_fan:
		_motes.append({"fan": true, "r": _rng.randf_range(B_HUB + 14, B_FAN_R - 14), "a": _rng.randf() * TAU,
			"p": Vector2.ZERO, "gone": false, "sz": _rng.randf_range(6.0, 13.0)})
	for k in n_fin:
		var p := Vector2(_rng.randf_range(B_FINS.position.x + 10, B_FINS.end.x - 10), _rng.randf_range(B_FINS.position.y + 10, B_FINS.end.y - 20))
		_motes.append({"fan": false, "r": 0.0, "a": 0.0, "p": p, "gone": false, "sz": _rng.randf_range(7.0, 14.0)})
	_motes_left = _motes.size()
	var thick: float = 1.0 if fault == "dust" else 0.55
	for k in int(360 * thick):
		var p2 := Vector2(_rng.randf(), _rng.randf())
		_felt_dots.append({"p": p2, "r": _rng.randf_range(4.0, 13.0) * (0.7 + thick * 0.4), "c": _rng.randf_range(0.42, 0.7), "a": _rng.randf_range(0.55, 0.95)})


func _build_decor() -> void:
	var keep := [Rect2(40, 56, 236, 190), Rect2(46, 250, 252, 60), Rect2(48, 316, 236, 90), CPU_SUB.grow(70), ZIF.grow(14),
		BAT_HDR.grow(14), FAN_HDR.grow(14)]
	var board := _board_poly()
	for k in 90:
		var p := Vector2(_rng.randf_range(34, 700), _rng.randf_range(40, 412))
		var pts := PackedVector2Array([p])
		var dirs := [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1).normalized(), Vector2(1, -1).normalized()]
		for s in _rng.randi_range(2, 4):
			var d: Vector2 = dirs[_rng.randi() % dirs.size()]
			p += d * _rng.randf_range(16, 60) * (1.0 if _rng.randf() > 0.5 else -1.0)
			p = Vector2(clampf(p.x, 34, 640), clampf(p.y, 40, 412))
			pts.append(p)
		_traces.append(pts)
	var tries := 0
	while _smds.size() < 150 and tries < 1500:
		tries += 1
		var p2 := Vector2(_rng.randf_range(38, 694), _rng.randf_range(44, 406))
		if not Geometry2D.is_point_in_polygon(p2, board):
			continue
		var bad := false
		for r in keep:
			if (r as Rect2).has_point(p2):
				bad = true
				break
		if bad:
			continue
		_smds.append({"p": p2, "v": _rng.randf() < 0.5, "k": _rng.randi() % 3})
	for k in 60:
		var p3 := Vector2(_rng.randf_range(34, 640), _rng.randf_range(40, 410))
		_vias.append(p3)


func _build_seam() -> void:
	var r := SEAM
	var c := SEAM_R
	var pts := PackedVector2Array()
	var line := func(a: Vector2, b: Vector2):
		var n := int(ceil(a.distance_to(b) / 14.0))
		for i in n:
			pts.append(a.lerp(b, float(i) / n))
	var arc := func(o: Vector2, a0: float, a1: float):
		for i in 8:
			var a := lerpf(a0, a1, i / 8.0)
			pts.append(o + Vector2(cos(a), sin(a)) * c)
	# from the middle of the front edge, clockwise as seen on screen
	line.call(Vector2(r.get_center().x, r.end.y), Vector2(r.position.x + c, r.end.y))
	arc.call(Vector2(r.position.x + c, r.end.y - c), PI * 0.5, PI)
	line.call(Vector2(r.position.x, r.end.y - c), Vector2(r.position.x, r.position.y + c))
	arc.call(Vector2(r.position.x + c, r.position.y + c), PI, PI * 1.5)
	line.call(Vector2(r.position.x + c, r.position.y), Vector2(r.end.x - c, r.position.y))
	arc.call(Vector2(r.end.x - c, r.position.y + c), PI * 1.5, TAU)
	line.call(Vector2(r.end.x, r.position.y + c), Vector2(r.end.x, r.end.y - c))
	arc.call(Vector2(r.end.x - c, r.end.y - c), 0.0, PI * 0.5)
	line.call(Vector2(r.end.x - c, r.end.y), Vector2(r.get_center().x, r.end.y))
	pts.append(pts[0])
	_seam = pts
	_seam_acc = PackedFloat32Array()
	var acc := 0.0
	for i in _seam.size():
		if i > 0:
			acc += _seam[i - 1].distance_to(_seam[i])
		_seam_acc.append(acc)
	_seam_len = acc
	for k in CLIPS_N:
		var s := _seam_len * (k + 0.5) / CLIPS_N
		_clips.append({"s": s, "p": _seam_at(s), "st": "closed"})


func _seam_at(s: float) -> Vector2:
	s = fposmod(s, _seam_len)
	for i in range(1, _seam.size()):
		if _seam_acc[i] >= s:
			var seg := _seam_acc[i] - _seam_acc[i - 1]
			return _seam[i - 1].lerp(_seam[i], (s - _seam_acc[i - 1]) / maxf(seg, 0.001))
	return _seam[0]


## Arc length of the seam point nearest to a world position.
func _seam_project(p: Vector2) -> float:
	var best := INF
	var out := 0.0
	for i in range(1, _seam.size()):
		var a := _seam[i - 1]
		var ab := _seam[i] - a
		var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * k)
		if d < best:
			best = d
			out = _seam_acc[i - 1] + ab.length() * k
	return out


## Signed distance from the seam: positive is outside the cover (prying outwards).
func _seam_sdf(p: Vector2) -> float:
	var q := (p - SEAM.get_center()).abs() - (SEAM.size * 0.5 - Vector2(SEAM_R, SEAM_R))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - SEAM_R


func _board_poly() -> PackedVector2Array:
	return PackedVector2Array([Vector2(30, 36), Vector2(646, 36), Vector2(646, 330), Vector2(702, 352), Vector2(702, 416), Vector2(30, 416)])


# ================================================================ layout and camera

func _area() -> Rect2:
	return Rect2(8, VIEW_TOP, size.x - 16, maxf(300.0, size.y - VIEW_TOP - BAR_H))


func _mat_rect() -> Rect2:
	var a := _area()
	var h := clampf(a.size.y * 0.39, 290.0, 370.0)
	return Rect2(a.position.x + 4, a.end.y - h, a.size.x - 8, h)


func _view_rect(with_mat: bool) -> Rect2:
	var a := _area()
	if with_mat:
		a.size.y -= _mat_rect().size.y + 6.0
	return a


func _focus(wr: Rect2, with_mat := false, instant := false) -> void:
	var v := _view_rect(with_mat)
	var s := minf(v.size.x / wr.size.x, v.size.y / wr.size.y)
	_mat_on = with_mat
	_cam_to = [wr.get_center(), s, v.get_center()]
	if instant:
		_cam_c = _cam_to[0]
		_cam_s = _cam_to[1]
		_cam_v = _cam_to[2]
		_cam_t = 1.0
	else:
		_cam_from = [_cam_c, _cam_s, _cam_v]
		_cam_t = 0.0
	_apply_cam()


func _refocus(instant := false) -> void:
	match _scene:
		"bottom":
			_focus(FULL_VIEW, _mat_on, instant)
		"open":
			match _stage():
				"battery":
					_focus(Rect2(400, 250, 340, 260), false, instant)
				"swap":
					_focus(Rect2(100, 420, 800, 270), false, instant)
				"cables", "connect":
					_focus(Rect2(470, 240, 470, 220), false, instant)
				"sink", "seat":
					_focus(Rect2(300, 26, 610, 320), false, instant)
				"close":
					_focus(Rect2(-20, -40, 1040, 1040) if _sub == "put" else FULL_VIEW, _mat_on, instant)
				_:
					_focus(FULL_VIEW, _mat_on, instant)
		"bench":
			_focus(Rect2(0, 0, 700, 800), false, instant)
		"die":
			_focus(Rect2(150, 40, 400, 400) if _sub == "apply" else Rect2(0, 0, 700, 840), false, instant)


func _apply_cam() -> void:
	if _ws == null:
		return
	var sx := _cam_s * maxf(_squash, 0.001)
	var sh := Vector2.ZERO
	if _shake > 0.0:
		sh = Vector2(sin(_t * 90.0), cos(_t * 71.0)) * _shake * 9.0
	for c in [_ws, _wd]:
		var n: Node2D = c
		n.scale = Vector2(sx, _cam_s)
		n.position = _cam_v - Vector2(_cam_c.x * sx, _cam_c.y * _cam_s) + sh


func _w2s(p: Vector2) -> Vector2:
	return _cam_v + (p - _cam_c) * Vector2(_cam_s * maxf(_squash, 0.001), _cam_s)


func _s2w(p: Vector2) -> Vector2:
	return _cam_c + (p - _cam_v) / Vector2(_cam_s * maxf(_squash, 0.001), _cam_s)


func _wr(r: Rect2) -> Rect2:
	var a := _w2s(r.position)
	return Rect2(a, _w2s(r.end) - a)


## Touch test against a world rect, never smaller than min_px on screen (fingers are fat).
func _hit(p: Vector2, r: Rect2, min_px := 88.0) -> bool:
	var s := _wr(r)
	var gx := maxf(0.0, (min_px - s.size.x) * 0.5)
	var gy := maxf(0.0, (min_px - s.size.y) * 0.5)
	return s.grow_individual(gx, gy, gx, gy).has_point(p)


func _dist(p: Vector2, world: Vector2) -> float:
	return p.distance_to(_w2s(world))


func _transition(kind: String, cb: Callable) -> void:
	_trans = kind
	_trans_t = 0.0
	_trans_mid = false
	_trans_cb = cb
	if kind == "flip":
		Sfx.play("whoosh")


func busy() -> bool:
	return _trans != "" or _cam_t < 1.0 or _mod_fly >= 0.0 or _cover_t >= 0.0 or _felt_fly >= 0.0 or _fan_new_t >= 0.0 or not _ready_layout


# ================================================================ flow

func _stage() -> String:
	return _flow[_si] if _si < _flow.size() else "done"


func _advance() -> void:
	_si += 1
	_held = ""
	_hold_i = -1
	Sfx.play("snap")
	_enter()


func _enter() -> void:
	_clear_tools()
	_sub = ""
	_msg_t = 0.0
	var st := _stage()
	_lbl.text = "%d/%d" % [mini(_si + 1, _flow.size()), _flow.size()]
	match st:
		"off":
			_scene = "desk"
			_add_tool(tr("LT_BTN_FLIP"), _try_flip, "rotate-3d", UI.ACCENT)
		"screws":
			_focus(FULL_VIEW, true)
		"pry":
			_sub = "lever"
			_focus(FULL_VIEW, true)
		"battery":
			_refocus()
		"swap":
			_sub = "tool"
			_refocus()
			_add_tool(tr("LT_TOOL_PLASTIC"), _pick_tool.bind("plastic"), "", Color("2f8cff"))
			_add_tool(tr("LT_TOOL_METAL"), _pick_tool.bind("metal"), "wrench", Color("8a93a6"))
		"cables":
			_refocus()
		"sink":
			_sub = "screws"
			_hs_next = 4
			_refocus()
		"clean":
			_sub = "felt"
			_transition("fade", func():
				_scene = "bench"
				_refocus(true))
		"paste":
			_sub = "wipe"
			_transition("fade", func():
				_scene = "die"
				_refocus(true))
		"seat":
			_sub = "seat"
			_hs_next = 1
			_transition("fade", func():
				_scene = "open"
				_mod_on = true
				_mod_off = Vector2(-70, 250)
				_refocus(true))
		"connect":
			_refocus()
		"close":
			_sub = "put"
			_cover_off = Vector2(0, 300)
			_refocus()
		"boot":
			_sub = "plug"
			_os = "off"
			_plugged = false
			_plug_off = Vector2(-20, 90)
			_transition("flip", func():
				_scene = "desk"
				_mat_on = false)
	_ws.queue_redraw()
	_update_hint()


func _clear_tools() -> void:
	UI.clear(_tools)
	_tools.visible = false


func _add_tool(text: String, cb: Callable, icon_name: String, color: Color) -> Button:
	var b := UI.button(text, cb, color, 62, 19, icon_name)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.custom_minimum_size.x = 100
	_tools.add_child(b)
	_tools.visible = true
	return b


func _instr_key() -> String:
	match _stage():
		"off":
			if _os == "on" or _os == "shutting":
				return "LT_OFF_SHUT"
			return "LT_OFF_PLUG" if _plugged else "LT_OFF_FLIP"
		"screws":
			return "LT_SCREWS"
		"pry":
			return "LT_PRY_LEVER" if _sub == "lever" else "LT_PRY_SLIDE"
		"battery":
			return "LT_BATTERY"
		"swap":
			return {"tool": "LT_SWAP_TOOL", "screws": "LT_SWAP_SCREWS", "out": "LT_SWAP_OUT", "in": "LT_SWAP_IN", "newscrews": "LT_SWAP_FIX"}.get(_sub, "LT_SWAP_TOOL")
		"cables":
			return "LT_CABLES"
		"sink":
			return {"screws": "LT_SINK_SCREWS", "wiggle": "LT_SINK_WIGGLE", "lift": "LT_SINK_LIFT"}.get(_sub, "LT_SINK_SCREWS")
		"clean":
			return {"felt": "LT_CLEAN_FELT", "spin": "LT_CLEAN_SPIN", "swap": "LT_CLEAN_SWAP", "hold": "LT_CLEAN_HOLD", "blow": "LT_CLEAN_BLOW"}.get(_sub, "LT_CLEAN_FELT")
		"paste":
			return "LT_WIPE" if _sub == "wipe" else "LT_PASTE"
		"seat":
			return "LT_SEAT" if _sub == "seat" else "LT_SEAT_SCREWS"
		"connect":
			return "LT_CONNECT" if not _ready_for_battery() else "LT_CONNECT_BAT"
		"close":
			return {"put": "LT_COVER_PUT", "snap": "LT_COVER_SNAP", "screws": "LT_SCREWS_BACK"}.get(_sub, "LT_COVER_PUT")
		"boot":
			if _result:
				return "LT_DONE_OK" if _mistakes < 3 else "LT_DONE_BAD"
			return {"plug": "LT_BOOT_PLUG", "power": "LT_BOOT_POWER"}.get(_sub, "LT_BOOT_TEST")
	return "LT_TITLE"


func _update_hint() -> void:
	var text := _msg if _msg_t > 0.0 else tr(_instr_key())
	if _stage() == "sink" and _sub == "screws" and _msg_t <= 0.0:
		text = text.format({"order": "4 → 3 → 2 → 1"})
	if _stage() == "seat" and _sub == "screws" and _msg_t <= 0.0:
		text = text.format({"order": "1 → 2 → 3 → 4"})
	if _step.text != text:
		_step.text = text
	var col := _msg_col if _msg_t > 0.0 else UI.TEXT
	if _step.get_theme_color("font_color") != col:
		_step.add_theme_color_override("font_color", col)


## A temporary message in place of the instruction.
func _say(key: String, col: Color = UI.TEXT, sec := 2.6) -> void:
	_msg = tr(key)
	_msg_col = col
	_msg_t = sec
	_update_hint()


func _mistake(key: String, note: String, weight := 1) -> void:
	_mistakes += weight
	if note != "" and not _notes.has(note):
		_notes.append(note)
	_say(key, UI.DANGER if weight > 1 else UI.WARN, 3.2)
	Sfx.play("bad")
	Sfx.vibrate(80 + weight * 50)
	_shake = 1.0
	_floats.append({"p": Vector2(size.x * 0.5, VIEW_TOP + 40), "t": 0.0, "n": weight})
	_stars_ui.queue_redraw()


func _after(sec: float, cb: Callable) -> void:
	_timers.append({"left": sec, "cb": cb})


# ================================================================ exit

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_ask_exit()


func _ask_exit() -> void:
	if _finished:
		return
	if _result:
		_check()
		return
	if is_instance_valid(_exit_box):
		_close_exit()
		return
	_down = false
	_held = ""
	_exit_box = Control.new()
	_exit_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_exit_box)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.06, 0.12, 0.7)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_box.add_child(shade)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_box.add_child(cc)
	var card := UI.card(UI.PANEL, 24, 24)
	card.custom_minimum_size.x = 540
	cc.add_child(card)
	var v := UI.vbox(14)
	card.add_child(v)
	var l := UI.title(tr("LT_EXIT_Q"), 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	v.add_child(UI.button(tr("LT_EXIT_NO"), _close_exit, UI.GREEN, 76, 24, "wrench"))
	v.add_child(UI.button(tr("LT_EXIT_YES"), func():
		if not _finished:
			_finished = true
			done.emit(false), UI.CARD2, 70, 22, "x"))


func _close_exit() -> void:
	if is_instance_valid(_exit_box):
		_exit_box.queue_free()
	_exit_box = null


func _check() -> void:
	if _finished or not _result:
		return
	_finished = true
	done.emit(_mistakes < 3)


# ================================================================ input

func _gui_input(e: InputEvent) -> void:
	if _finished or not _ready_layout or is_instance_valid(_exit_box):
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if busy() or _result:
				return
			_down = true
			_pos = e.position
			_press_pos = e.position
			_warned = false
			_frame_move = 0.0
			_speed = 0.0
			_on_press(e.position)
		elif _down:
			_down = false
			_pos = e.position
			_on_release(e.position)
			_held = ""
			_hold_i = -1
		_update_hint()
	elif e is InputEventMouseMotion and _down:
		var prev := _pos
		_pos = e.position
		_frame_move += prev.distance_to(_pos)
		if not busy():
			_on_drag(prev, e.position)
		_update_hint()


func _on_press(p: Vector2) -> void:
	match _stage():
		"off":
			_press_off(p)
		"screws":
			_press_screws(p, false)
		"pry":
			_press_pry(p)
		"battery":
			_press_battery(p)
		"swap":
			_press_swap(p)
		"cables", "connect":
			_press_cables(p)
		"sink":
			_press_sink(p)
		"clean":
			_press_clean(p)
		"paste":
			_press_paste(p)
		"seat":
			_press_seat(p)
		"close":
			_press_close(p)
		"boot":
			_press_boot(p)


func _on_drag(prev: Vector2, p: Vector2) -> void:
	match _held:
		"plug":
			_plug_off = _start + (p - _grab)
		"screw":
			pass
		"foot":
			_feet[_hold_i].off = p - _grab
		"unscrew":
			if p.distance_to(_press_pos) > 80.0:
				_held = ""
				_prog = 0.0
		"tighten":
			# pulling it away takes the screw back out of the hole
			if p.distance_to(_press_pos) > 60.0:
				var sc: Dictionary = _screws[_hold_i]
				_holes[sc.hole].screw = -1
				sc.st = "held"
				_from_mat = false
				_held = "screw"
				_prog = 0.0
				Sfx.play("pop")
		"lever":
			_drag_lever(p)
		"pick":
			_drag_pick(p)
		"press_clips":
			_drag_close_clips(p)
		"bat":
			_drag_battery(p)
		"latch":
			_drag_latch(p)
		"ribbon":
			_drag_ribbon(p)
		"fanplug":
			_drag_fanplug(p)
		"oldbat":
			_old_off = p - _grab
		"newbat":
			_new_off = p - _grab
		"wiggle":
			_drag_wiggle(p)
		"mod":
			_drag_module(p)
		"felt":
			_felt_off = p - _grab
		"spin":
			_drag_spin(prev, p)
		"air":
			_blow(prev, p)
		"wipe":
			_drag_wipe(prev, p)
		"cover":
			_cover_off = _start + (p - _grab) / _cam_s


func _on_release(p: Vector2) -> void:
	match _held:
		"plug":
			_release_plug(p)
		"screw":
			_release_screw(p)
		"foot":
			_release_foot()
		"unscrew", "tighten":
			_release_hold()
		"lever":
			_release_lever()
		"pick":
			_force = 0.0
		"bat":
			_release_battery()
		"ribbon":
			_release_ribbon()
		"fanplug":
			_release_fanplug()
		"oldbat":
			_release_oldbat(p)
		"newbat":
			_release_newbat(p)
		"mod":
			_release_module(p)
		"wiggle":
			_mod_off = Vector2.ZERO
		"felt":
			_release_felt()
		"spin":
			_release_spin()
		"paste":
			_release_paste()
		"cover":
			_release_cover()
		"hs", "bscrew":
			_prog = 0.0


# ---------------------------------------------------------------- off: shut down, unplug, flip

## Geometry of the laptop on the desk, in screen coordinates.
func _desk_geo() -> Dictionary:
	var a := _area()
	var k := minf(a.size.x / 700.0, a.size.y / 790.0)
	var cx := a.get_center().x + 18.0 * k
	var top := a.position.y + 26.0 * k + maxf(0.0, a.size.y - 790.0 * k) * 0.4
	var lid := Rect2(cx - 276 * k, top, 552 * k, 390 * k)
	var bt := lid.end.y + 16 * k
	var bb := bt + 262 * k
	var port := Vector2(cx - 276 * k - (290.0 - 276.0) * k * 0.34, bt + 92 * k)
	return {"k": k, "cx": cx, "lid": lid, "screen": lid.grow(-18 * k), "bt": bt, "bb": bb,
		"shut": Rect2(cx - 140 * k, lid.end.y - 118 * k, 280 * k, 78 * k),
		"power": Vector2(cx + 232 * k, bt + 32 * k), "port": port,
		"plug": Rect2(port.x - 66 * k, port.y - 19 * k, 66 * k, 38 * k)}


func _press_off(p: Vector2) -> void:
	var d := _desk_geo()
	var shut: Rect2 = d.shut
	var plug: Rect2 = d.plug
	if _os == "on" and shut.grow(14).has_point(p):
		_os = "shutting"
		_os_t = 0.0
		Sfx.play("click")
		_after(1.0, func():
			_os = "off"
			Sfx.play_pitch("pop", 0.6))
	elif _plugged and Rect2(plug.position + _plug_off, plug.size).grow(34).has_point(p):
		_held = "plug"
		_grab = p
		_start = _plug_off


func _release_plug(p: Vector2) -> void:
	if _stage() == "off":
		if _plug_off.length() > 50.0:
			var d := _desk_geo()
			var pr: Rect2 = d.plug
			_plug_off.x = maxf(_plug_off.x, _area().position.x + 14.0 - pr.position.x)
			_plug_off.y = clampf(_plug_off.y, -60.0, _area().end.y - 40.0 - pr.end.y)
			_plugged = false
			Sfx.play("pop")
			Sfx.vibrate(20)
		else:
			_plug_off = Vector2.ZERO
	elif _stage() == "boot" and _sub == "plug":
		if _plug_off.length() < 46.0:
			_plug_off = Vector2.ZERO
			_plugged = true
			_sub = "power"
			Sfx.play("snap")
			Sfx.vibrate(20)


func _try_flip() -> void:
	if _stage() != "off" or busy():
		return
	if _os != "off":
		_mistake("LT_ERR_ON", "LT_NOTE_POWER")
		return
	if _plugged:
		_mistake("LT_ERR_PLUGGED", "LT_NOTE_POWER")
		return
	_si += 1
	_clear_tools()
	_transition("flip", func():
		_scene = "bottom"
		_enter()
		_refocus(true))


# ---------------------------------------------------------------- cover screws

func _screw_pos(i: int) -> Vector2:
	var sc: Dictionary = _screws[i]
	if sc.st == "mat":
		return sc.mat
	if sc.st == "held":
		return _pos
	return _w2s(_holes[sc.hole].p)


## Where the mat template shows a hole (screen coordinates).
func _slot_pos(h: int) -> Vector2:
	var m := _mat_rect()
	var ts := _mat_scale()
	var hp: Vector2 = _holes[h].p
	return _mat_origin() + hp * ts


func _mat_scale() -> float:
	var m := _mat_rect()
	return minf((m.size.x - 230.0) / 1000.0, (m.size.y - 82.0) / 700.0)


func _mat_origin() -> Vector2:
	var m := _mat_rect()
	return Vector2(m.get_center().x - 500.0 * _mat_scale(), m.position.y + 58.0)


func _slot_visible(h: int) -> bool:
	var sc_i: int = -1
	for i in _screws.size():
		if _screws[i].home == h:
			sc_i = i
	return sc_i < 0 or not _screws[sc_i].hidden


## The template ring nearest to a point that has no other screw on it.
func _slot_at(p: Vector2, skip := -1) -> int:
	var best := -1
	var bd := 46.0
	for h in _holes.size():
		if not _slot_visible(h):
			continue
		var s := _slot_pos(h)
		var taken := false
		for i in _screws.size():
			if i != skip and _screws[i].st == "mat" and (_screws[i].mat as Vector2).distance_to(s) < 4.0:
				taken = true
		if taken:
			continue
		if s.distance_to(p) < bd:
			bd = s.distance_to(p)
			best = h
	return best


func _press_screws(p: Vector2, only_hidden: bool) -> bool:
	# screws first (the closest one), then the rubber feet
	var best := -1
	var bd := 50.0
	for i in _screws.size():
		var sc: Dictionary = _screws[i]
		if sc.hidden:
			continue
		if only_hidden and sc.home < LAYOUTS[layout].size():
			continue
		var d := p.distance_to(_screw_pos(i))
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		var sc2: Dictionary = _screws[best]
		match str(sc2.st):
			"in":
				if _stage() != "close":
					_held = "unscrew"
					_hold_i = best
					_prog = 0.0
					var h: Dictionary = _holes[sc2.hole]
					if h.seal:
						h.seal = false
						_say("SV_SEAL_TORN", UI.WARN, 2.0)
						Sfx.play("flip")
			"loose", "mat":
				_held = "screw"
				_hold_i = best
				_from_mat = sc2.st == "mat"
				_mat_back = sc2.mat
				if sc2.st == "loose":
					_holes[sc2.hole].screw = -1
				sc2.st = "held"
				Sfx.play("pop")
			"seated":
				_held = "tighten"
				_hold_i = best
				_prog = 0.0
		return true
	for k in _feet.size():
		var f: Dictionary = _feet[k]
		if not f.gone and _dist(p, f.p) < 56.0:
			_held = "foot"
			_hold_i = k
			_grab = p
			return true
	return false


func _release_screw(p: Vector2) -> void:
	var sc: Dictionary = _screws[_hold_i]
	var m := _mat_rect()
	if _stage() == "close" and _sub == "screws":
		# into a hole?
		var best := -1
		var bd := 56.0
		for h in _holes.size():
			if _holes[h].screw >= 0:
				continue
			var d := p.distance_to(_w2s(_holes[h].p))
			if d < bd:
				bd = d
				best = h
		if best >= 0:
			sc.st = "seated"
			sc.hole = best
			_holes[best].screw = _hold_i
			Sfx.play("click")
			return
	if m.grow(10).has_point(p):
		var s := _slot_at(p, _hold_i)
		sc.st = "mat"
		if s >= 0:
			sc.mat = _slot_pos(s)
			Sfx.play("snap")
			Sfx.vibrate(12)
		else:
			sc.mat = Vector2(clampf(p.x, m.position.x + 24, m.end.x - 24), clampf(p.y, m.position.y + 46, m.end.y - 30))
			Sfx.play("click")
		_check_screws_done()
	else:
		# dropped anywhere else: back to the mat, or back over its hole (loose)
		var h2: int = sc.hole
		if _from_mat:
			sc.st = "mat"
			sc.mat = _mat_back
		elif h2 < 0 or _holes[h2].screw >= 0:
			sc.st = "mat"
			sc.mat = _slot_pos(sc.home)
		else:
			sc.st = "loose"
			_holes[h2].screw = _hold_i
		Sfx.play("click")


func _check_screws_done() -> void:
	if _stage() != "screws":
		return
	for sc in _screws:
		if not sc.hidden and sc.st != "mat":
			return
	_advance()


func _release_foot() -> void:
	var f: Dictionary = _feet[_hold_i]
	if (f.off as Vector2).length() > 46.0:
		f.gone = true
		Sfx.play("flip")
		var found := false
		for sc in _screws:
			if sc.hidden and (_holes[sc.home].p as Vector2).distance_to(f.p) < 2.0:
				sc.hidden = false
				found = true
				_ws.queue_redraw()
		_say("LT_FOUND_SCREW" if found else "LT_FOOT_EMPTY", UI.GREEN if found else UI.MUTED, 2.4)
		if found:
			Sfx.play("coin")
	f.off = Vector2.ZERO


func _release_hold() -> void:
	if _hold_i < 0:
		return
	var sc: Dictionary = _screws[_hold_i]
	if _held == "tighten" and sc.st == "seated" and _prog > 0.0:
		var h: Dictionary = _holes[sc.hole]
		if _prog > 0.45 and sc.ln != h.ln:
			# the player felt it and let go: back out, no harm
			sc.st = "loose"
			Sfx.play("click")
	_prog = 0.0


## One frame of turning a screw (unscrew or tighten) while the finger holds it.
func _hold_screw(delta: float) -> void:
	var sc: Dictionary = _screws[_hold_i]
	var h: Dictionary = _holes[sc.hole]
	var before := _prog
	if _held == "unscrew":
		_prog += delta / 0.55
		if _prog >= 1.0:
			_prog = 0.0
			sc.st = "held"
			h.screw = -1
			_held = "screw"
			_from_mat = false
			Sfx.play("pop")
			Sfx.vibrate(15)
			return
	else:
		var long: bool = sc.ln > h.ln
		var short: bool = sc.ln < h.ln
		var speed := 1.0 / 0.7
		if long and _prog > 0.55:
			speed *= 0.3
		if short and _prog > 0.6:
			speed = 0.0
			if not _warned:
				_warned = true
				_say("LT_HINT_SHORT", UI.WARN, 2.4)
				Sfx.play_pitch("click", 0.6)
		_prog = minf(1.0, _prog + delta * speed)
		if long and before <= 0.55 and _prog > 0.55:
			_say("LT_ERR_RESIST", UI.DANGER, 2.4)
			Sfx.play_pitch("bad", 1.5)
			Sfx.vibrate(60)
		if long and _prog >= 0.9:
			_punch(sc, h)
			return
		if _prog >= 1.0 and not long and not short:
			_prog = 0.0
			sc.st = "tight"
			_held = ""
			Sfx.play("snap")
			Sfx.vibrate(18)
			_check_close_done()
			return
	if int(_prog * 9.0) != int(before * 9.0):
		Sfx.play_pitch("screw", _rng.randf_range(0.9, 1.15))


## A long screw forced into a short hole goes through the board.
func _punch(sc: Dictionary, h: Dictionary) -> void:
	_prog = 0.0
	_held = ""
	h.damaged = true
	h.screw = -1
	sc.st = "mat"
	sc.mat = _slot_pos(sc.home)
	sc.hole = sc.home
	_mistake("LT_ERR_PUNCH", "LT_NOTE_SCREW", 2)
	_burst(_w2s(h.p), Color(1.0, 0.75, 0.3), 26, 260.0)


func _check_close_done() -> void:
	for h in _holes:
		if h.screw < 0 or _screws[h.screw].st != "tight":
			return
	for f in _feet:
		f.gone = false
		f.off = Vector2.ZERO
	Sfx.play("coin")
	_after(0.5, func():
		if _stage() == "close":
			_advance())


# ---------------------------------------------------------------- pry the cover

func _press_pry(p: Vector2) -> void:
	# a screw hidden under a foot can still be taken care of here
	if _press_screws(p, true):
		return
	if _sub == "lever":
		if _dist(p, _seam_at(0.0)) < 70.0:
			_held = "lever"
			_grab = p
			_lever = 0.0
	elif _sub == "slide":
		if _dist(p, _seam_at(_pick_s)) < 90.0:
			_held = "pick"


func _drag_lever(p: Vector2) -> void:
	_lever = maxf(0.0, p.y - _grab.y)
	if _lever > 108.0:
		var c: Dictionary = _clips[0]
		c.st = "broken"
		_burst(_w2s(c.p), Color(0.15, 0.15, 0.18), 10, 180.0)
		_mistake("LT_ERR_CLIP", "LT_NOTE_CLIP")
		_open_seam()


func _release_lever() -> void:
	if _sub != "lever":
		return
	if _lever >= 34.0:
		Sfx.play("snap")
		Sfx.vibrate(25)
		_open_seam()
	elif _lever > 6.0:
		_say("LT_HINT_HARDER", UI.ACCENT, 1.8)
	_lever = 0.0


func _open_seam() -> void:
	_held = ""
	_lever = 0.0
	_sub = "slide"
	_pick_s = 0.0
	_pick_dir = 0
	_travel = 0.0


func _dist_along(s: float) -> float:
	return fposmod(s if _pick_dir >= 0 else -s, _seam_len)


func _drag_pick(p: Vector2) -> void:
	var w := _s2w(p)
	_force = _seam_sdf(w)
	if _force < -150.0:
		return
	if _force > 120.0:
		# prying hard: the nearest clip gives way
		for c in _clips:
			if c.st == "closed" and w.distance_to(c.p) < 170.0:
				c.st = "broken"
				_burst(_w2s(c.p), Color(0.15, 0.15, 0.18), 10, 180.0)
				_mistake("LT_ERR_CLIP", "LT_NOTE_CLIP")
				_held = ""
				_force = 0.0
				return
		return
	var s := _seam_project(w)
	var d := s - _pick_s
	if d > _seam_len * 0.5:
		d -= _seam_len
	elif d < -_seam_len * 0.5:
		d += _seam_len
	if _pick_dir == 0:
		if absf(d) < 6.0:
			return
		_pick_dir = 1 if d > 0.0 else -1
	var fwd := d * _pick_dir
	if fwd <= 0.0 or fwd > 260.0:
		return
	var to := _travel + fwd
	# a screw that is still in holds the cover
	for sc in _screws:
		if sc.st == "in" or sc.st == "loose":
			var bar := _dist_along(_seam_project(_holes[sc.home].p)) - 30.0
			if bar >= _travel - 1.0 and to > bar:
				to = maxf(_travel, bar)
				if not _warned:
					_warned = true
					_say("LT_HINT_HIDDEN", UI.WARN, 3.4)
					Sfx.play_pitch("bad", 1.4)
	for c in _clips:
		if c.st != "closed":
			continue
		var at := _dist_along(c.s)
		if at > _travel and at <= to:
			if _force > 86.0:
				c.st = "broken"
				_burst(_w2s(c.p), Color(0.15, 0.15, 0.18), 10, 180.0)
				_mistake("LT_ERR_CLIP", "LT_NOTE_CLIP")
			else:
				c.st = "open"
				Sfx.play_pitch("snap", _rng.randf_range(1.1, 1.35))
				Sfx.vibrate(20)
				_burst(_w2s(c.p), UI.GREEN, 6, 90.0)
	_pick_s = fposmod(_pick_s + (to - _travel) * _pick_dir, _seam_len)
	_travel = to
	if _travel >= _seam_len - 24.0:
		_lift_cover()


func _lift_cover() -> void:
	_held = ""
	_down = false
	_force = 0.0
	_sub = "lift"
	for c in _clips:
		if c.st == "closed":
			c.st = "open"
	Sfx.play("open")
	_scene = "open"
	_mat_on = false
	_cover_t = 0.0
	_ws.queue_redraw()


# ---------------------------------------------------------------- battery

func _bat_plug_rect() -> Rect2:
	return Rect2(BAT_HDR.position.x + 6, BAT_HDR.position.y + 4 + _bat_off, 84, 34)


func _press_battery(p: Vector2) -> void:
	if _hit(p, _bat_plug_rect(), 96.0) and p.y > _w2s(Vector2(0, BAT_HDR.position.y - 8)).y:
		_held = "bat"
		_grab = p
		_start = Vector2(0, _bat_off)
		return
	# touching anything else on a live board
	var other := _hit(p, ZIF) or _hit(p, _fan_plug_rect()) or _hit(p, Rect2(640, 300, 260, 50), 40.0)
	for s in HS_SCREWS:
		other = other or _dist(p, s) < 48.0
	other = other or _hit(p, CPU_SUB, 40.0) or _hit(p, Rect2(FAN_C - Vector2(FAN_R, FAN_R), Vector2(FAN_R, FAN_R) * 2), 40.0)
	if other:
		_mistake("LT_ERR_BATFIRST", "LT_NOTE_BATFIRST")
	elif _hit(p, _bat_plug_rect(), 96.0):
		_held = "bat"
		_grab = p
		_start = Vector2(0, _bat_off)


func _yanked(p: Vector2) -> bool:
	var d := p - _grab
	return absf(d.x) > 76.0 and absf(d.x) > absf(d.y) * 1.2


func _drag_battery(p: Vector2) -> void:
	if _stage() == "connect" and not _ready_for_battery():
		if p.distance_to(_grab) > 12.0:
			_mistake("LT_ERR_BATLAST", "LT_NOTE_BATFIRST")
			_held = ""
		return
	if _yanked(p):
		_mistake("LT_ERR_YANK", "LT_NOTE_CONNECTOR")
		_held = ""
		_bat_off = 0.0 if _stage() == "battery" else 46.0
		return
	_bat_off = clampf(_start.y + (p.y - _grab.y) / _cam_s, 0.0, 46.0)


func _release_battery() -> void:
	if _stage() == "battery":
		if _bat_off >= 26.0:
			_bat_off = 46.0
			_bat_on = false
			Sfx.play("pop")
			Sfx.vibrate(20)
			_advance()
		else:
			_bat_off = 0.0
	elif _stage() == "connect":
		if _bat_off <= 14.0:
			_bat_off = 0.0
			_bat_on = true
			Sfx.play("snap")
			Sfx.vibrate(25)
			_check_connect()
		else:
			_bat_off = 46.0


# ---------------------------------------------------------------- battery swap (swollen)

func _pick_tool(kind: String) -> void:
	if _stage() != "swap" or _sub != "tool" or busy():
		return
	if kind == "metal":
		_mistake("LT_ERR_METAL", "LT_NOTE_METAL")
		return
	_clear_tools()
	_sub = "screws"
	Sfx.play("snap")
	_update_hint()


func _box_rect() -> Rect2:
	var a := _area()
	return Rect2(a.get_center().x - 250, a.end.y - 226, 500, 214)


func _old_bat_rect() -> Rect2:
	var r := _wr(BATTERY)
	r.position += _old_off
	return r


func _new_bat_rect() -> Rect2:
	var b := _box_rect()
	var r := Rect2(b.position + Vector2(30, 40), Vector2(440, 135))
	r.position += _new_off
	return r


func _press_swap(p: Vector2) -> void:
	match _sub:
		"screws", "newscrews":
			for k in 3:
				var free: bool = not _bs_out[k] if _sub == "screws" else not _bs_new[k]
				if free and _dist(p, BAT_SCREWS[k]) < 52.0:
					_held = "bscrew"
					_hold_i = k
					_prog = 0.0
		"out":
			if _old_bat_rect().grow(10).has_point(p):
				_held = "oldbat"
				_grab = p - _old_off
		"in":
			if _new_bat_rect().grow(12).has_point(p):
				_held = "newbat"
				_grab = p - _new_off


func _release_oldbat(p: Vector2) -> void:
	if _sub != "out":
		return
	if _box_rect().grow(20).has_point(p):
		_old_gone = true
		_sub = "in"
		Sfx.play("box")
		Sfx.vibrate(25)
	_old_off = Vector2.ZERO


func _release_newbat(p: Vector2) -> void:
	if _sub != "in":
		return
	if _new_bat_rect().get_center().distance_to(_w2s(BATTERY.get_center())) < 110.0:
		_new_in = true
		_sub = "newscrews"
		_bs_new = [false, false, false]
		Sfx.play("snap")
		Sfx.vibrate(25)
	_new_off = Vector2.ZERO


func _hold_bat_screw(delta: float) -> void:
	var before := _prog
	_prog += delta / 0.5
	if int(_prog * 8.0) != int(before * 8.0):
		Sfx.play_pitch("screw", _rng.randf_range(0.9, 1.1))
	if _prog < 1.0:
		return
	_prog = 0.0
	var k := _hold_i
	_held = ""
	Sfx.play("pop")
	Sfx.vibrate(15)
	if _sub == "screws":
		_bs_out[k] = true
		if _bs_out.all(func(x): return x):
			_sub = "out"
	else:
		_bs_new[k] = true
		if _bs_new.all(func(x): return x):
			_after(0.4, func():
				if _stage() == "swap":
					_advance())


# ---------------------------------------------------------------- ribbon and fan plug (out, then back in)

func _fan_plug_rect() -> Rect2:
	return Rect2(FAN_HDR.position.x + 6, FAN_HDR.position.y + 8 + _fplug, 46, 26)


func _latch_rect() -> Rect2:
	return Rect2(ZIF.position.x - 2, ZIF.position.y - 16, ZIF.size.x, 36)


func _tab_rect() -> Rect2:
	return Rect2(ZIF.end.x - 8 + _rib, RIB_Y - 22, 40, 44)


func _ready_for_battery() -> bool:
	return _fplug <= 0.0 and _rib <= 0.0 and not _latch_open


func _press_cables(p: Vector2) -> void:
	var opts: Array = []
	if _stage() == "cables":
		if not _latch_open:
			opts.append(["latch", _latch_rect()])
		if _rib < 56.0:
			opts.append(["ribbon", _tab_rect()])
		if _fplug < 34.0:
			opts.append(["fanplug", _fan_plug_rect()])
	else:
		if _latch_open:
			opts.append(["latch", _latch_rect()])
		if _rib > 0.0:
			opts.append(["ribbon", _tab_rect()])
		if _fplug > 0.0:
			opts.append(["fanplug", _fan_plug_rect()])
		if not _bat_on:
			opts.append(["bat", _bat_plug_rect()])
	var best := ""
	var bd := INF
	for o in opts:
		var r: Rect2 = o[1]
		if _hit(p, r, 92.0):
			var d := p.distance_to(_wr(r).get_center())
			if d < bd:
				bd = d
				best = o[0]
	if best == "":
		return
	_held = best
	_grab = p
	match best:
		"ribbon":
			_start = Vector2(_rib, 0)
		"fanplug":
			_start = Vector2(0, _fplug)
		"bat":
			_start = Vector2(0, _bat_off)


func _drag_latch(p: Vector2) -> void:
	var dy := p.y - _grab.y
	if _stage() == "cables" and not _latch_open and dy < -26.0:
		_latch_open = true
		_held = ""
		Sfx.play("flip")
		Sfx.vibrate(15)
	elif _stage() == "connect" and _latch_open and dy > 26.0:
		_held = ""
		if _rib > 0.0:
			_say("LT_HINT_RIBBON_FIRST", UI.WARN, 2.2)
			Sfx.play_pitch("click", 0.7)
			return
		_latch_open = false
		Sfx.play("flip")
		Sfx.vibrate(15)
		_check_connect()


func _drag_ribbon(p: Vector2) -> void:
	var dx := (p.x - _grab.x) / _cam_s
	if _stage() == "cables":
		if not _latch_open:
			_rib = clampf(dx, 0.0, 7.0)
			if dx > 26.0 and not _warned:
				_warned = true
				_mistake("LT_ERR_ZIF", "LT_NOTE_ZIF")
			return
		_rib = clampf(_start.x + dx, 0.0, 56.0)
	else:
		_rib = clampf(_start.x + dx, 0.0, 56.0)


func _release_ribbon() -> void:
	if _stage() == "cables":
		if _latch_open and _rib >= 28.0:
			_rib = 56.0
			Sfx.play("pop")
			_check_cables()
		else:
			_rib = 0.0
	else:
		if not _latch_open:
			return
		if _rib <= 14.0:
			_rib = 0.0
			Sfx.play("snap")
		else:
			_rib = 56.0


func _drag_fanplug(p: Vector2) -> void:
	if _yanked(p):
		_mistake("LT_ERR_YANK", "LT_NOTE_CONNECTOR")
		_held = ""
		_fplug = 0.0 if _stage() == "cables" else 34.0
		return
	_fplug = clampf(_start.y + (p.y - _grab.y) / _cam_s, 0.0, 34.0)


func _release_fanplug() -> void:
	if _stage() == "cables":
		if _fplug >= 20.0:
			_fplug = 34.0
			Sfx.play("pop")
			_check_cables()
		else:
			_fplug = 0.0
	else:
		if _fplug <= 12.0:
			_fplug = 0.0
			Sfx.play("snap")
			Sfx.vibrate(15)
			_check_connect()
		else:
			_fplug = 34.0


func _check_cables() -> void:
	if _stage() == "cables" and _rib >= 56.0 and _fplug >= 34.0:
		_after(0.35, func():
			if _stage() == "cables":
				_advance())


func _check_connect() -> void:
	if _stage() == "connect" and _ready_for_battery() and _bat_on:
		_after(0.45, func():
			if _stage() == "connect":
				_advance())


# ---------------------------------------------------------------- heatsink

func _module_hit(p: Vector2) -> bool:
	var w := _s2w(p) - _mod_off
	if PLATE.grow(30).has_point(w) or FINS.grow(10).has_point(w) or w.distance_to(FAN_C) < FAN_R + 20:
		return true
	for path in [_pipe_a(), _pipe_b()]:
		var pts: PackedVector2Array = path
		for i in range(1, pts.size()):
			if _seg_dist(w, pts[i - 1], pts[i]) < 34.0:
				return true
	return false


func _press_sink(p: Vector2) -> void:
	if _sub == "screws":
		for k in 4:
			if not _hs_out[k] and _dist(p, HS_SCREWS[k]) < 52.0:
				if _hs_num[k] != _hs_next:
					_mistake("LT_ERR_HSORDER", "LT_NOTE_HSORDER")
					return
				_held = "hs"
				_hold_i = k
				_prog = 0.0
				return
		if _module_hit(p):
			_held = "mod"
			_grab = p
		return
	if not _module_hit(p):
		return
	_grab = p
	if _sub == "wiggle":
		_held = "wiggle"
		_wig_x = p.x
		_wig_dir = 0
	else:
		_held = "mod"


func _drag_wiggle(p: Vector2) -> void:
	var dx := p.x - _wig_x
	_mod_off = Vector2(clampf((p.x - _grab.x) * 0.12, -12.0, 12.0), clampf((p.y - _grab.y) * 0.08, -9.0, 4.0))
	if _wig_dir == 0:
		if absf(dx) > 20.0:
			_wig_dir = 1 if dx > 0 else -1
			_wig_x = p.x
		return
	if dx * _wig_dir > 0.0:
		_wig_x = p.x
	elif absf(dx) > 34.0:
		_wig_dir = -_wig_dir
		_wig_x = p.x
		_wig_n += 1
		Sfx.play_pitch("flip", 0.6 + _wig_n * 0.12)
		Sfx.vibrate(20)
		_burst(_w2s(CPU_DIE.get_center()), Color(0.75, 0.73, 0.68), 5, 120.0)
		if _wig_n >= 5:
			_sub = "lift"
			_held = ""
			_mod_off = Vector2.ZERO
			Sfx.play("pop")
	elif p.y - _grab.y < -90.0 and not _warned:
		_warned = true
		_say("LT_HINT_STUCK", UI.WARN, 2.4)


func _drag_module(p: Vector2) -> void:
	var d := p - _grab
	match _stage():
		"sink":
			if _sub == "screws":
				if d.length() > 40.0 and not _warned:
					_warned = true
					_say("LT_HINT_LOOSEN", UI.WARN, 2.2)
					Sfx.play_pitch("click", 0.7)
				return
			_mod_off = Vector2(d.x * 0.25, minf(0.0, d.y)) / _cam_s
		"seat":
			_mod_off = _start + d / _cam_s


func _release_module(p: Vector2) -> void:
	match _stage():
		"sink":
			if _sub == "lift" and p.y - _grab.y < -120.0:
				_mod_fly = 0.0
				Sfx.play("open")
				Sfx.vibrate(30)
			else:
				_mod_off = Vector2.ZERO
		"seat":
			if _sub == "seat" and _mod_off.length() < 56.0:
				_mod_off = Vector2.ZERO
				_sub = "screws"
				_hs_out = [true, true, true, true]
				Sfx.play("snap")
				Sfx.vibrate(30)


func _press_seat(p: Vector2) -> void:
	if _sub == "seat":
		if _module_hit(p):
			_held = "mod"
			_grab = p
			_start = _mod_off
		return
	for k in 4:
		if _hs_out[k] and _dist(p, HS_SCREWS[k]) < 52.0:
			if _hs_num[k] != _hs_next:
				_mistake("LT_ERR_HSORDER", "LT_NOTE_HSORDER")
				return
			_held = "hs"
			_hold_i = k
			_prog = 0.0
			return


func _hold_hs(delta: float) -> void:
	var before := _prog
	_prog += delta / 0.6
	_hs_turn[_hold_i] += delta * (-9.0 if _stage() == "sink" else 9.0)
	if int(_prog * 9.0) != int(before * 9.0):
		Sfx.play_pitch("screw", _rng.randf_range(0.85, 1.05))
	if _prog < 1.0:
		return
	_prog = 0.0
	var k := _hold_i
	_held = ""
	Sfx.play("pop")
	Sfx.vibrate(18)
	if _stage() == "sink":
		_hs_out[k] = true
		_hs_next -= 1
		if _hs_next == 0:
			_sub = "wiggle" if _stuck else "lift"
			_wig_n = 0
	else:
		_hs_out[k] = false
		_hs_next += 1
		if _hs_next == 5:
			_after(0.35, func():
				if _stage() == "seat":
					_advance())


# ---------------------------------------------------------------- cleaning on the bench

func _press_clean(p: Vector2) -> void:
	var fc := _w2s(B_FAN_C)
	var fr := B_FAN_R * _cam_s
	match _sub:
		"felt":
			if _hit(p, Rect2(B_FELT.position + _felt_off / _cam_s, B_FELT.size), 110.0):
				_held = "felt"
				_grab = p - _felt_off
		"spin":
			if p.distance_to(fc) < fr + 20.0:
				_held = "spin"
				_spin_last = (p - fc).angle()
				_spin_v = 0.0
				_fan_vel = 0.0
		"hold":
			if p.distance_to(fc) < B_HUB * _cam_s + 24.0:
				_hold_fan()
			else:
				_held = "air"
				_air = p
		"blow":
			if not _fan_held and p.distance_to(fc) < B_HUB * _cam_s + 24.0:
				_hold_fan()
			else:
				_held = "air"
				_air = p
				_blow(p, p)


func _hold_fan() -> void:
	_fan_held = true
	_fan_vel = 0.0
	_sub = "blow"
	Sfx.play("snap")
	Sfx.vibrate(15)


func _release_felt() -> void:
	if _sub != "felt":
		return
	if _felt_off.length() > 110.0:
		_felt_fly = 0.0
		Sfx.play("open")
		Sfx.vibrate(20)
		for k in 30:
			var p := _w2s(B_FELT.position + Vector2(_rng.randf() * B_FELT.size.x, _rng.randf() * B_FELT.size.y))
			_parts.append({"p": p, "v": Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-40, 90)), "t": 0.0, "life": _rng.randf_range(0.5, 1.1), "c": Color(0.62, 0.6, 0.58), "r": _rng.randf_range(2.0, 6.0), "g": 120.0})
	else:
		_felt_off = Vector2.ZERO


func _drag_spin(_prev: Vector2, p: Vector2) -> void:
	var fc := _w2s(B_FAN_C)
	if p.distance_to(fc) < 14.0:
		return
	var a := (p - fc).angle()
	var da := wrapf(a - _spin_last, -PI, PI)
	_spin_last = a
	_fan_ang += da * (0.25 if _fan_dead and not _fan_new else 1.0)
	_spin_v = lerpf(_spin_v, da * 60.0, 0.5)


func _release_spin() -> void:
	if _sub != "spin":
		return
	if absf(_spin_v) < 2.5:
		_say("LT_HINT_FLICK", UI.ACCENT, 1.8)
		return
	_fan_vel = clampf(_spin_v, -30.0, 30.0)
	_spin_on = true
	_spin_t = 0.0
	if _fan_dead:
		Sfx.play_pitch("screw", 0.45)
		Sfx.vibrate(120)
	else:
		Sfx.play_pitch("whoosh", 1.2)


func _spin_result() -> void:
	_spin_on = false
	if _fan_dead:
		_sub = "swap"
		_say("LT_FAN_BAD", UI.WARN, 3.0)
		Sfx.play("bad")
		_add_tool(_fan_spec(5, 4), _pick_fan.bind(true), "fan", UI.ACCENT)
		_add_tool(_fan_spec(12, 3), _pick_fan.bind(false), "fan", UI.ACCENT)
		if _rng.randf() < 0.5:
			_tools.move_child(_tools.get_child(1), 0)
	else:
		_sub = "hold"
		_say("LT_FAN_OK", UI.GREEN, 2.4)
		Sfx.play("coin")


func _fan_spec(v: int, pins: int) -> String:
	return tr("LT_FAN_SPEC").format({"v": str(v), "p": str(pins)})


func _pick_fan(right: bool) -> void:
	if _stage() != "clean" or _sub != "swap" or busy():
		return
	if not right:
		_mistake("LT_ERR_FAN", "LT_NOTE_FAN")
		return
	_clear_tools()
	_fan_new = true
	_fan_new_t = 0.0
	_fan_vel = 0.0
	# the new fan is clean: only the fins still hold dust
	for m in _motes:
		if m.fan and not m.gone:
			m.gone = true
			_motes_left -= 1
	Sfx.play("box")


## Compressed air: the jet lands a little above the finger so it stays visible.
func _blow(prev: Vector2, p: Vector2) -> void:
	if _sub != "blow" and _sub != "hold":
		return
	_air = p
	var a := _s2w(prev + Vector2(0, -74))
	var b := _s2w(p + Vector2(0, -74))
	if not _fan_held and (b.distance_to(B_FAN_C) < B_FAN_R or _s2w(p).distance_to(B_FAN_C) < B_FAN_R):
		_fan_vel = minf(46.0, _fan_vel + 9.0)
		if not _warned:
			_warned = true
			Sfx.play_pitch("whoosh", 2.0)
			_mistake("LT_ERR_SPIN", "LT_NOTE_SPIN")
		return
	for m in _motes:
		if m.gone:
			continue
		var mp := _mote_pos(m)
		if _seg_dist(mp, a, b) < 58.0:
			m.gone = true
			_motes_left -= 1
			var sp := _w2s(mp)
			_parts.append({"p": sp, "v": (sp - (p + Vector2(0, -74))).normalized() * _rng.randf_range(90, 220) + Vector2(0, -60), "t": 0.0,
				"life": _rng.randf_range(0.4, 0.8), "c": Color(0.68, 0.66, 0.62), "r": float(m.sz) * _cam_s * 0.55, "g": 60.0})
	if _motes_left <= int(_motes.size() * 0.05):
		for m2 in _motes:
			m2.gone = true
		_motes_left = 0
		_held = ""
		_sub = "done"
		Sfx.play("coin")
		_after(0.6, func():
			if _stage() == "clean":
				_advance())


func _mote_pos(m: Dictionary) -> Vector2:
	if m.fan:
		return B_FAN_C + Vector2.from_angle(float(m.a) + _fan_ang) * float(m.r)
	return m.p


# ---------------------------------------------------------------- paste

func _cell_pos(r: Rect2, k: int) -> Vector2:
	return r.position + Vector2((k % D_GRID + 0.5) * r.size.x / D_GRID, (int(k / float(D_GRID)) + 0.5) * r.size.y / D_GRID)


func _residue_left(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / a.size()


func _press_paste(p: Vector2) -> void:
	if _sub == "wipe":
		_held = "wipe"
		_drag_wipe(p, p)
	elif _sub == "apply":
		if _hit(p, D_DIE.grow(40)):
			_held = "paste"


func _drag_wipe(prev: Vector2, p: Vector2) -> void:
	if _sub != "wipe":
		return
	var a := _s2w(prev)
	var b := _s2w(p)
	var moved := a.distance_to(b) + 3.0
	var hit := false
	for pair in [[_res_die, D_DIE], [_res_plate, D_SPOT]]:
		var arr: PackedFloat32Array = pair[0]
		var rect: Rect2 = pair[1]
		for k in arr.size():
			if arr[k] > 0.0 and _seg_dist(_cell_pos(rect, k), a, b) < 40.0:
				arr[k] = maxf(0.0, arr[k] - moved / 90.0)
				hit = true
		if rect == D_DIE:
			_res_die = arr
		else:
			_res_plate = arr
	if hit and int(_t * 8.0) != int((_t - 0.016) * 8.0):
		Sfx.play_pitch("flip", _rng.randf_range(1.0, 1.4))
	if _residue_left(_res_die) < 0.06 and _residue_left(_res_plate) < 0.06:
		_res_die.fill(0.0)
		_res_plate.fill(0.0)
		_held = ""
		_down = false
		_sub = "apply"
		Sfx.play("coin")
		_refocus()


func _release_paste() -> void:
	if _sub != "apply" or _paste <= 0.0:
		return
	if _paste >= 0.45 and _paste <= 0.74:
		_sub = "good"
		Sfx.play("coin")
		Sfx.vibrate(20)
		_after(0.7, func():
			if _stage() == "paste":
				_advance())
	elif _paste > 0.74:
		_mistake("LT_ERR_MUCH", "LT_NOTE_PASTE")
		_paste = 0.0
	else:
		_say("LT_HINT_MORE", UI.ACCENT, 1.8)


# ---------------------------------------------------------------- cover back on

func _press_close(p: Vector2) -> void:
	match _sub:
		"put":
			if _wr(Rect2(COVER.position + _cover_off, COVER.size)).has_point(p):
				_held = "cover"
				_grab = p
				_start = _cover_off
		"snap":
			if absf(_seam_sdf(_s2w(p))) < 130.0:
				_held = "press_clips"
				_drag_close_clips(p)
		"screws":
			_press_screws(p, false)


func _release_cover() -> void:
	if _sub != "put":
		return
	if _cover_off.length() < 80.0:
		_cover_off = Vector2.ZERO
		_scene = "bottom"
		_sub = "snap"
		for c in _clips:
			if c.st == "open":
				c.st = "off"
		Sfx.play("box")
		Sfx.vibrate(30)
		_focus(FULL_VIEW, false)
		_ws.queue_redraw()


func _drag_close_clips(p: Vector2) -> void:
	if _sub != "snap":
		return
	var w := _s2w(p)
	if absf(_seam_sdf(w)) > 130.0:
		return
	for c in _clips:
		if c.st == "off" and w.distance_to(c.p) < 90.0:
			c.st = "closed"
			Sfx.play_pitch("snap", _rng.randf_range(0.9, 1.1))
			Sfx.vibrate(18)
			_burst(_w2s(c.p), UI.GREEN, 6, 80.0)
	if not _clips.any(func(c): return c.st == "off"):
		_held = ""
		_down = false
		_sub = "screws"
		Sfx.play("coin")
		_focus(FULL_VIEW, true)


# ---------------------------------------------------------------- boot test

func _press_boot(p: Vector2) -> void:
	var d := _desk_geo()
	var plug: Rect2 = d.plug
	if _sub == "plug":
		if Rect2(plug.position + _plug_off, plug.size).grow(34).has_point(p):
			_held = "plug"
			_grab = p
			_start = _plug_off
	elif _sub == "power":
		var pw: Vector2 = d.power
		if p.distance_to(pw) < 56.0:
			_held = "power"
			_prog = 0.0


func _start_boot() -> void:
	_sub = "boot"
	_os = "boot"
	_boot_t = 0.0
	Sfx.play("power")
	Sfx.vibrate(40)
	_after(1.6, func():
		_os = "test"
		_boot_t = 0.0
		Sfx.play_pitch("whoosh", 0.8))
	_after(5.0, _show_result)


func _show_result() -> void:
	if _result:
		return
	_os = "ready"
	_result = true
	_card_t = 0.0
	_btn.disabled = false
	UI.bump(_btn)
	if _mistakes < 3:
		Sfx.play("win")
		Sfx.vibrate(60)
		Progress.add("laptop_done")
		Progress.best("laptop_stars", clampi(3 - _mistakes, 1, 3))
		for k in 40:
			var p := Vector2(_rng.randf() * size.x, VIEW_TOP + _rng.randf() * 80)
			var col: Color = [UI.GOLD, UI.GREEN, UI.ACCENT, UI.PURPLE][k % 4]
			_parts.append({"p": p, "v": Vector2(_rng.randf_range(-60, 60), _rng.randf_range(20, 140)), "t": 0.0, "life": _rng.randf_range(1.2, 2.4), "c": col, "r": _rng.randf_range(3.0, 6.0), "g": 90.0})
	else:
		Sfx.play("bad")
	_update_hint()


# ================================================================ frame

func _process(delta: float) -> void:
	_t += delta
	if not _ready_layout:
		if size.x > 0.0 and size.y > 0.0:
			_ready_layout = true
			_cam_v = _view_rect(false).get_center()
			_enter()
			queue_redraw()
		return
	var i := _timers.size() - 1
	var fire: Array = []
	for t in _timers:
		t.left -= delta
	while i >= 0:
		if _timers[i].left <= 0.0:
			fire.push_front(_timers[i].cb)
			_timers.remove_at(i)
		i -= 1
	for cb in fire:
		(cb as Callable).call()
	if _msg_t > 0.0:
		_msg_t -= delta
		if _msg_t <= 0.0:
			_update_hint()
	_shake = maxf(0.0, _shake - delta * 3.5)
	_step_camera(delta)
	_step_transition(delta)
	_step_holds(delta)
	_step_anims(delta)
	_step_particles(delta)
	_apply_cam()
	_desk.visible = _scene == "desk"
	_ws.visible = _scene != "desk"
	_wd.visible = _scene != "desk"
	_desk.pivot_offset = _area().get_center()
	_desk.scale = Vector2(maxf(_squash, 0.001), 1.0)
	_desk.queue_redraw()
	_wd.queue_redraw()
	_over.queue_redraw()


func _step_camera(delta: float) -> void:
	if _cam_t >= 1.0:
		return
	_cam_t = minf(1.0, _cam_t + delta / 0.45)
	var e := _cam_t * _cam_t * (3.0 - 2.0 * _cam_t)
	_cam_c = (_cam_from[0] as Vector2).lerp(_cam_to[0], e)
	_cam_s = lerpf(_cam_from[1], _cam_to[1], e)
	_cam_v = (_cam_from[2] as Vector2).lerp(_cam_to[2], e)


func _step_transition(delta: float) -> void:
	if _trans == "":
		_squash = 1.0
		return
	_trans_t += delta / 0.6
	if not _trans_mid and _trans_t >= 0.5:
		_trans_mid = true
		var cb := _trans_cb
		_trans_cb = Callable()
		if cb.is_valid():
			cb.call()
		_ws.queue_redraw()
	_squash = absf(cos(clampf(_trans_t, 0.0, 1.0) * PI)) if _trans == "flip" else 1.0
	if _trans_t >= 1.0:
		_trans = ""
		_squash = 1.0


func _step_holds(delta: float) -> void:
	if not _down:
		return
	match _held:
		"unscrew", "tighten":
			_hold_screw(delta)
		"bscrew":
			_hold_bat_screw(delta)
		"hs":
			_hold_hs(delta)
		"paste":
			_paste = minf(1.1, _paste + delta * 0.4)
			if int(_t * 6.0) != int((_t - delta) * 6.0):
				Sfx.play_pitch("hiss", 1.7)
		"power":
			var before := _prog
			_prog += delta / 0.9
			if int(_prog * 6.0) != int(before * 6.0):
				Sfx.play_pitch("click", 0.8 + _prog * 0.4)
			if _prog >= 1.0:
				_prog = 0.0
				_held = ""
				_start_boot()
		"air":
			if int(_t * 5.0) != int((_t - delta) * 5.0):
				Sfx.play_pitch("hiss", 0.9)
			_blow(_pos, _pos)


func _step_anims(delta: float) -> void:
	_os_t += delta
	if _os == "boot" or _os == "test":
		_boot_t += delta
	if _result:
		_card_t += delta
	# pulling a swollen battery: too fast bends it
	if delta > 0.0:
		_speed = lerpf(_speed, _frame_move / delta, 0.25)
	_frame_move = 0.0
	if _down and _held == "oldbat" and _speed > 2200.0 and not _warned:
		_warned = true
		_mistake("LT_ERR_SHAKE", "LT_NOTE_METAL")
		_held = ""
		_old_off = Vector2.ZERO
	_latch = move_toward(_latch, 1.0 if _latch_open else 0.0, delta * 6.0)
	if _mod_fly >= 0.0:
		_mod_fly += delta / 0.55
		_mod_off.y -= delta * 620.0
		if _mod_fly >= 1.0:
			_mod_fly = -1.0
			_mod_on = false
			_mod_off = Vector2.ZERO
			_advance()
	if _cover_t >= 0.0:
		_cover_t += delta / 0.7
		if _cover_t >= 1.0:
			_cover_t = -1.0
			_advance()
	if _felt_fly >= 0.0:
		_felt_fly += delta / 0.45
		_felt_off += Vector2(420.0, 380.0) * delta
		if _felt_fly >= 1.0:
			_felt_fly = -1.0
			_felt_gone = true
			_sub = "spin"
			_update_hint()
	if _fan_new_t >= 0.0:
		_fan_new_t += delta / 0.6
		if _fan_new_t >= 1.0:
			_fan_new_t = -1.0
			_sub = "hold"
			Sfx.play("snap")
			_update_hint()
	if _scene == "bench":
		_fan_ang += _fan_vel * delta
		var tau := 1.2
		if _fan_dead and not _fan_new:
			tau = 0.14
			if absf(_fan_vel) > 1.0:
				_fan_ang += sin(_t * 55.0) * 0.012 * minf(absf(_fan_vel), 10.0)
				if int(_t * 12.0) != int((_t - delta) * 12.0):
					Sfx.play_pitch("screw", 0.45)
		_fan_vel *= exp(-delta / tau)
		_spin_t += delta
		if _spin_on and _spin_t > 0.8 and absf(_fan_vel) < 4.0:
			_spin_result()
			_update_hint()


func _step_particles(delta: float) -> void:
	for p in _parts:
		p.t += delta
		p.v += Vector2(0, float(p.g)) * delta
		p.p += p.v * delta
	_parts = _parts.filter(func(p): return p.t < p.life)
	for f in _floats:
		f.t += delta
	_floats = _floats.filter(func(f): return f.t < 1.2)


func _burst(p: Vector2, col: Color, n: int, speed: float) -> void:
	for k in n:
		var a := _rng.randf() * TAU
		_parts.append({"p": p, "v": Vector2(cos(a), sin(a)) * _rng.randf_range(speed * 0.3, speed), "t": 0.0,
			"life": _rng.randf_range(0.3, 0.7), "c": col, "r": _rng.randf_range(2.0, 4.5), "g": 260.0})


# ================================================================ drawing helpers

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * k)


func _rr_pts(r: Rect2, rad: float) -> PackedVector2Array:
	rad = clampf(rad, 0.5, maxf(0.5, minf(r.size.x, r.size.y) * 0.5 - 0.5))
	var pts := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for i in 4:
		var c: Vector2 = cs[i]
		for k in 7:
			var a := -PI * 0.5 + i * PI * 0.5 + PI * 0.5 * k / 6.0
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
	return pts


func _rr(ci: CanvasItem, r: Rect2, rad: float, col: Color) -> void:
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	ci.draw_colored_polygon(_rr_pts(r, rad), col)


## Vertical gradient inside a rounded rect.
func _rrg(ci: CanvasItem, r: Rect2, rad: float, c0: Color, c1: Color) -> void:
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	var pts := _rr_pts(r, rad)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(c0.lerp(c1, clampf((p.y - r.position.y) / r.size.y, 0.0, 1.0)))
	ci.draw_polygon(pts, cols)


func _rro(ci: CanvasItem, r: Rect2, rad: float, col: Color, w := 1.5) -> void:
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	var pts := _rr_pts(r, rad)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, w, true)


func _shadow(ci: CanvasItem, r: Rect2, rad: float, a := 0.34, off := Vector2(7, 11)) -> void:
	for k in 3:
		_rr(ci, Rect2(r.position + off, r.size).grow(k * 4.0 - 2.0), rad + k * 4.0, Color(0, 0, 0, a / (k + 1.6)))


func _ellipse_pts(c: Vector2, rx: float, ry: float, n := 32) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := i * TAU / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Text inside a world layer, rasterised at double size so zooming keeps it sharp.
func _wtext(ci: CanvasItem, p: Vector2, text: String, sz: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	ci.draw_set_transform(p, 0.0, Vector2(0.5, 0.5))
	ci.draw_string(UI.font_bold, Vector2.ZERO, text, align, width * 2.0 if width > 0 else -1.0, sz * 2, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ctext(ci: CanvasItem, c: Vector2, text: String, sz: int, col: Color, font: Font = null, max_w := -1.0) -> void:
	var f: Font = font if font else UI.font_bold
	var s := sz
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	while max_w > 0.0 and w > max_w and s > 11:
		s -= 1
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	ci.draw_string(f, c + Vector2(-w * 0.5, s * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)


## A label with a dark pill behind it.
func _pill(ci: CanvasItem, c: Vector2, text: String, sz := 18, bg := Color(0.05, 0.08, 0.14, 0.82), fg := Color.WHITE, max_w := 600.0) -> void:
	var w := minf(max_w, UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
	_rr(ci, Rect2(c.x - w * 0.5 - 12, c.y - sz * 0.5 - 8, w + 24, sz + 16), (sz + 16) * 0.5, bg)
	_ctext(ci, c, text, sz, fg, UI.font_bold, max_w)


func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col.darkened(0.25), 1.5, true)


func _arrow(ci: CanvasItem, from: Vector2, to: Vector2, col: Color, w := 8.0) -> void:
	var d := (to - from).normalized()
	var n := Vector2(-d.y, d.x)
	ci.draw_line(from, to - d * w * 1.6, col, w, true)
	ci.draw_colored_polygon(PackedVector2Array([to, to - d * w * 2.6 + n * w * 1.6, to - d * w * 2.6 - n * w * 1.6]), col)


func _pulse_ring(ci: CanvasItem, p: Vector2, r: float, col := UI.GOLD) -> void:
	var k := 0.5 + 0.5 * sin(_t * 6.0)
	ci.draw_arc(p, r + k * 6.0, 0, TAU, 40, Color(col, 0.95), 4.0, true)
	ci.draw_arc(p, r + 12.0 + k * 10.0, 0, TAU, 40, Color(col, 0.35 * (1.0 - k)), 3.0, true)


func _ring_progress(ci: CanvasItem, p: Vector2, r: float, v: float, col: Color) -> void:
	ci.draw_arc(p, r, 0, TAU, 40, Color(0, 0, 0, 0.45), 11.0, true)
	if v > 0.0:
		ci.draw_arc(p, r, -PI / 2, -PI / 2 + TAU * clampf(v, 0.0, 1.0), 40, col, 8.0, true)


## A Phillips screw head seen from above.
func _screw_head(ci: CanvasItem, p: Vector2, r: float, turn: float, tint := Color("c3c9d4")) -> void:
	ci.draw_circle(p + Vector2(r * 0.1, r * 0.18), r, Color(0, 0, 0, 0.45))
	ci.draw_circle(p, r, Color("59606e"), true, -1.0, true)
	ci.draw_circle(p, r * 0.84, tint, true, -1.0, true)
	ci.draw_circle(p - Vector2(r, r) * 0.26, r * 0.3, Color(1, 1, 1, 0.35))
	for k in 2:
		var d := Vector2.from_angle(turn + k * PI * 0.5) * r * 0.55
		ci.draw_line(p - d, p + d, Color("333947"), r * 0.22, true)


## The same screw lying on its side: its length is what matters.
func _screw_side(ci: CanvasItem, c: Vector2, ln: int, sc := 1.0, a := 1.0) -> void:
	var l: float = LEN_PX[ln] * sc
	var hh := 9.0 * sc
	var hw := 28.0 * sc
	var sw := 11.0 * sc
	var top := c.y - (l + hh + 5.0 * sc) * 0.5
	ci.draw_rect(Rect2(c.x - sw * 0.5, top + hh, sw, l), Color(0.66, 0.7, 0.77, a))
	ci.draw_rect(Rect2(c.x - sw * 0.5, top + hh, sw * 0.32, l), Color(0.86, 0.89, 0.94, a))
	var y := top + hh + 3.0 * sc
	while y < top + hh + l - 1.0:
		ci.draw_line(Vector2(c.x - sw * 0.5 - 1.5 * sc, y + 2.0 * sc), Vector2(c.x + sw * 0.5 + 1.5 * sc, y - 1.0 * sc), Color(0.36, 0.4, 0.47, a), 1.6 * sc, true)
		y += 4.6 * sc
	ci.draw_colored_polygon(PackedVector2Array([Vector2(c.x - sw * 0.5, top + hh + l), Vector2(c.x + sw * 0.5, top + hh + l), Vector2(c.x, top + hh + l + 5.0 * sc)]), Color(0.52, 0.56, 0.63, a))
	_rrg(ci, Rect2(c.x - hw * 0.5, top, hw, hh), 3.0 * sc, Color(0.92, 0.94, 0.98, a), Color(0.6, 0.64, 0.72, a))


func _smooth(ctrl: Array, steps := 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	for i in n - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, n - 1)]
		for s in steps:
			var t := float(s) / steps
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(ctrl[n - 1])
	return out


func _pipe_a() -> PackedVector2Array:
	return _smooth([Vector2(404, 178), Vector2(470, 168), Vector2(544, 140), Vector2(592, 88), Vector2(640, 56), Vector2(884, 56)])


func _pipe_b() -> PackedVector2Array:
	return _smooth([Vector2(410, 232), Vector2(496, 226), Vector2(576, 188), Vector2(614, 112), Vector2(656, 80), Vector2(884, 80)])


## A flattened copper heatpipe.
func _pipe(ci: CanvasItem, pts: PackedVector2Array, w: float) -> void:
	var sh := PackedVector2Array()
	var hl := PackedVector2Array()
	for p in pts:
		sh.append(p + Vector2(5, 7))
		hl.append(p + Vector2(-w * 0.1, -w * 0.2))
	ci.draw_polyline(sh, Color(0, 0, 0, 0.32), w + 3.0, true)
	ci.draw_circle(pts[0], w * 0.5, Color("7c3f1d"))
	ci.draw_circle(pts[pts.size() - 1], w * 0.5, Color("7c3f1d"))
	ci.draw_polyline(pts, Color("7c3f1d"), w, true)
	ci.draw_polyline(pts, Color("c8783d"), w * 0.74, true)
	ci.draw_polyline(hl, Color("ffcf9e"), w * 0.2, true)


func _fins_block(ci: CanvasItem, r: Rect2, n: int) -> void:
	_rr(ci, r.grow(4), 5.0, Color("23272f"))
	var step := r.size.x / n
	for k in n:
		var x := r.position.x + k * step
		ci.draw_rect(Rect2(x + step * 0.18, r.position.y, step * 0.62, r.size.y), Color("aeb6c4"))
		ci.draw_rect(Rect2(x + step * 0.18, r.position.y, step * 0.18, r.size.y), Color("e3e8f0"))
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3), Color(1, 1, 1, 0.35))


## Laptop blower: thin curved blades around a hub with a label.
func _blower(ci: CanvasItem, c: Vector2, r: float, ang: float, hub_r: float, vel: float, fresh: bool) -> void:
	ci.draw_circle(c, r + 3.0, Color("0c0d10"), true, -1.0, true)
	var blade := Color("3d4250") if not fresh else Color("2f3b52")
	var n := 31
	var pts := PackedVector2Array()
	for s in 7:
		var t := s / 6.0
		var rr := lerpf(hub_r, r * 0.93, t)
		pts.append(Vector2(cos(t * t * 0.75), sin(t * t * 0.75)) * rr)
	var fast := absf(vel) > 12.0
	for k in n:
		var a := ang + k * TAU / n
		var q := PackedVector2Array()
		for p in pts:
			q.append(c + (p as Vector2).rotated(a))
		ci.draw_polyline(q, blade, r * 0.035, true)
		if not fast:
			var q2 := PackedVector2Array()
			for p2 in pts:
				q2.append(c + (p2 as Vector2).rotated(a + 0.035))
			ci.draw_polyline(q2, Color(1, 1, 1, 0.1), r * 0.012, true)
	ci.draw_arc(c, r * 0.95, 0, TAU, 72, Color("4a5060"), r * 0.028, true)
	if fast:
		ci.draw_circle(c, r * 0.92, Color(0.35, 0.38, 0.46, clampf((absf(vel) - 12.0) / 50.0, 0.0, 0.6)))
	ci.draw_circle(c, hub_r, Color("262a33"), true, -1.0, true)
	ci.draw_circle(c, hub_r * 0.82, Color("d8dbe2") if fresh else Color("8d93a1"), true, -1.0, true)
	var lab := Vector2.from_angle(ang) * hub_r * 0.45
	ci.draw_line(c - lab, c + lab, Color("2f3440"), hub_r * 0.2, true)
	ci.draw_circle(c, hub_r * 0.16, Color("aeb3bf"), true, -1.0, true)


# ================================================================ world: static layers

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0f1622"))
	if not _ready_layout:
		return
	var a := _area()
	_rrg(self, a.grow(4), 24, Color("1b3550"), Color("142338"))
	var x := a.position.x + 20.0
	while x < a.end.x:
		draw_line(Vector2(x, a.position.y), Vector2(x, a.end.y), Color(1, 1, 1, 0.035), 1.0)
		x += 40.0
	var y := a.position.y + 20.0
	while y < a.end.y:
		draw_line(Vector2(a.position.x, y), Vector2(a.end.x, y), Color(1, 1, 1, 0.035), 1.0)
		y += 40.0


func _draw_ws() -> void:
	match _scene:
		"bottom":
			_draw_chassis_rim(_ws)
			_draw_cover(_ws, Vector2.ZERO, 1.0)
		"open":
			_draw_chassis_rim(_ws)
			_draw_tray(_ws)
			_draw_board(_ws)
		"bench":
			_draw_bench_static(_ws)


func _draw_chassis_rim(c: CanvasItem) -> void:
	_shadow(c, COVER.grow(10), 46, 0.5, Vector2(10, 18))
	for r in [Rect2(84, -26, 128, 40), Rect2(788, -26, 128, 40)]:
		_rrg(c, r, 16, Color("646c7c"), Color("2c313c"))
		c.draw_line(Vector2(r.position.x + 10, r.position.y + 9), Vector2(r.end.x - 10, r.position.y + 9), Color(1, 1, 1, 0.3), 3.0)
	_rrg(c, COVER.grow(10), 46, Color("8b93a3"), Color("4a505e"))
	_rro(c, COVER.grow(10), 46, Color(1, 1, 1, 0.3), 2.0)
	# ports on the sides
	for y in [96.0, 150.0, 204.0]:
		c.draw_rect(Rect2(-14, y, 8, 34), Color("161a22"))
		c.draw_rect(Rect2(1006, y + 30, 8, 30), Color("161a22"))


## The removed bottom cover (also drawn in the dynamic layer while it flies off or comes back).
func _draw_cover(c: CanvasItem, off: Vector2, a: float) -> void:
	var r := Rect2(COVER.position + off, COVER.size)
	_rrg(c, r, 40, Color(Color("454c5c"), a), Color(Color("2a2f3a"), a))
	_rro(c, r.grow(-4), 36, Color(1, 1, 1, 0.14 * a), 3.0)
	_rro(c, Rect2(SEAM.position + off, SEAM.size), SEAM_R, Color(0, 0, 0, 0.5 * a), 4.0)
	# intake vents over the CPU and the fan
	for g in [[Vector2(296, 150), 12, 6], [Vector2(668, 138), 10, 7]]:
		var org: Vector2 = (g[0] as Vector2) + off
		for row in int(g[2]):
			for col in int(g[1]):
				var p := org + Vector2(col * 22 + (row % 2) * 11, row * 22)
				_rr(c, Rect2(p, Vector2(15, 7)), 3.5, Color(0.04, 0.05, 0.07, 0.9 * a))
				c.draw_line(p + Vector2(2, 8), p + Vector2(13, 8), Color(1, 1, 1, 0.12 * a), 1.5)
	# speaker grilles
	for sx in [60.0, 900.0]:
		for row in 9:
			for col in 5:
				c.draw_circle(Vector2(sx + col * 12, 520 + row * 12) + off, 3.2, Color(0.04, 0.05, 0.07, 0.9 * a))
	# long rubber strips
	for y in [92.0, 632.0]:
		_rr(c, Rect2(Vector2(300, y) + off, Vector2(400, 16)), 8, Color(0.06, 0.07, 0.09, a))
		c.draw_line(Vector2(308, y + 3) + off, Vector2(692, y + 3) + off, Color(1, 1, 1, 0.12 * a), 2.0)
	# brand and rating label
	_wtext(c, Vector2(380, 376) + off, "KESTREL 15", 40, Color(0.78, 0.82, 0.9, 0.55 * a), 240.0, HORIZONTAL_ALIGNMENT_CENTER)
	var lab := Rect2(Vector2(372, 416) + off, Vector2(256, 104))
	_rr(c, lab, 6, Color(0.86, 0.87, 0.9, 0.9 * a))
	for k in 4:
		c.draw_rect(Rect2(lab.position + Vector2(14, 14 + k * 14), Vector2(150 - k * 18, 5)), Color(0.25, 0.27, 0.32, 0.7 * a))
	var bx := lab.position.x + 14
	var seq := [3, 1, 2, 1, 1, 3, 1, 2, 2, 1, 3, 1, 1, 2, 1, 3, 2, 1, 1, 2, 3, 1]
	for k in seq.size():
		c.draw_rect(Rect2(bx, lab.position.y + 72, float(seq[k]) * 2.2, 22), Color(0.1, 0.1, 0.13, a))
		bx += float(seq[k]) * 2.2 + 2.6
	_wtext(c, lab.position + Vector2(176, 40), "65 W", 20, Color(0.12, 0.13, 0.18, a))
	_wtext(c, lab.position + Vector2(176, 62), "20 V", 20, Color(0.12, 0.13, 0.18, a))
	# holes for the screws
	for h in _holes:
		var p2: Vector2 = h.p + off
		if not _slot_visible(_holes.find(h)):
			continue
		c.draw_circle(p2, 27, Color(0.03, 0.04, 0.06, 0.85 * a), true, -1.0, true)
		c.draw_arc(p2, 27, PI * 0.1, PI * 0.9, 20, Color(1, 1, 1, 0.2 * a), 3.0, true)
		c.draw_circle(p2, 12, Color(0.42, 0.34, 0.18, a))
		c.draw_circle(p2, 7, Color(0.05, 0.04, 0.03, a))


## Inside of the base: walls, ribs, screw posts, speakers, antenna wires.
func _draw_tray(c: CanvasItem) -> void:
	_rrg(c, COVER.grow(-8), 36, Color("2b2f39"), Color("1a1d24"))
	_rro(c, COVER.grow(-8), 36, Color(0, 0, 0, 0.6), 5.0)
	_rro(c, COVER.grow(-16), 30, Color(1, 1, 1, 0.07), 2.0)
	for x in [118.0, 880.0]:
		c.draw_line(Vector2(x, 440), Vector2(x, 684), Color(1, 1, 1, 0.08), 6.0)
	# exhaust slots behind the fins
	for k in 16:
		c.draw_rect(Rect2(664 + k * 14.2, 10, 7, 20), Color(0.02, 0.02, 0.03))
	# screw posts for the cover
	for i in _holes.size():
		var p: Vector2 = _holes[i].p
		if i >= LAYOUTS[layout].size():
			continue
		c.draw_circle(p, 21, Color("3a3f4b"), true, -1.0, true)
		c.draw_circle(p, 12, Color("b8934a"), true, -1.0, true)
		c.draw_circle(p, 6, Color("2a2316"), true, -1.0, true)
	# speakers
	for sr in [Rect2(28, 548, 86, 124), Rect2(886, 548, 86, 124)]:
		_shadow(c, sr, 16, 0.3)
		_rrg(c, sr, 18, Color("24272e"), Color("101217"))
		var mid: Vector2 = sr.get_center()
		c.draw_circle(mid, 32, Color("0b0c0f"), true, -1.0, true)
		c.draw_circle(mid, 24, Color("23262d"), true, -1.0, true)
		c.draw_circle(mid, 9, Color("3b404b"), true, -1.0, true)
		c.draw_polyline(_smooth([Vector2(mid.x, sr.position.y), Vector2(mid.x + (30 if mid.x < 500 else -30), 500), Vector2(mid.x + (60 if mid.x < 500 else -60), 430), Vector2(mid.x + (64 if mid.x < 500 else -64), 416)]), Color("c0392b"), 4.0, true)


func _draw_board(c: CanvasItem) -> void:
	var poly := _board_poly()
	var sh := PackedVector2Array()
	for p in poly:
		sh.append(p + Vector2(6, 9))
	c.draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
	c.draw_colored_polygon(poly, Color("0e3b39"))
	var edge := poly.duplicate()
	edge.append(poly[0])
	c.draw_polyline(edge, Color("2d7a6c"), 3.0, true)
	for t in _traces:
		c.draw_polyline(t, Color(0.35, 0.85, 0.66, 0.16), 2.2, true)
	for v in _vias:
		c.draw_circle(v, 3.4, Color(0.85, 0.66, 0.28, 0.85))
		c.draw_circle(v, 1.4, Color(0.05, 0.1, 0.1))
	for s in _smds:
		var p: Vector2 = s.p
		var dim := Vector2(13, 7) if not s.v else Vector2(7, 13)
		var cols := [Color("16181d"), Color("b58d63"), Color("77808c")]
		var col: Color = cols[s.k]
		c.draw_rect(Rect2(p - dim * 0.5, dim), col)
		if s.v:
			c.draw_rect(Rect2(p - dim * 0.5, Vector2(dim.x, 3)), Color("d8dde6"))
			c.draw_rect(Rect2(p + Vector2(-dim.x * 0.5, dim.y * 0.5 - 3), Vector2(dim.x, 3)), Color("d8dde6"))
		else:
			c.draw_rect(Rect2(p - dim * 0.5, Vector2(3, dim.y)), Color("d8dde6"))
			c.draw_rect(Rect2(p + Vector2(dim.x * 0.5 - 3, -dim.y * 0.5), Vector2(3, dim.y)), Color("d8dde6"))
	# memory sticks in their slots
	for y in [70.0, 158.0]:
		c.draw_rect(Rect2(44, y - 2, 236, 76), Color("0b0d10"))
		c.draw_rect(Rect2(50, y, 222, 70), Color("14503a"))
		for k in 4:
			var cr := Rect2(62 + k * 50, y + 10, 40, 36)
			_rr(c, cr, 3, Color("15171b"))
			c.draw_rect(Rect2(cr.position + Vector2(4, 4), Vector2(18, 3)), Color(1, 1, 1, 0.18))
		for k in 30:
			c.draw_rect(Rect2(56 + k * 7, y + 58, 4, 12), Color("d9a83a"))
		for x in [46.0, 276.0]:
			c.draw_rect(Rect2(x - 4, y + 12, 8, 46), Color("c9ced8"))
	_wtext(c, Vector2(54, 62), "DDR5 SO-DIMM", 16, Color(0.85, 0.95, 0.9, 0.7))
	# M.2 SSD
	_rr(c, Rect2(54, 256, 238, 46), 4, Color("10141c"))
	_rr(c, Rect2(76, 262, 54, 34), 3, Color("24272e"))
	_rr(c, Rect2(142, 260, 120, 38), 3, Color("c9ccd4"))
	_wtext(c, Vector2(150, 285), "NVMe 1 TB", 18, Color("1d2742"))
	c.draw_rect(Rect2(46, 262, 10, 34), Color("d9a83a"))
	_screw_head(c, Vector2(282, 279), 8, 0.6)
	# Wi-Fi card with antenna wires going up to the hinge
	_rr(c, Rect2(56, 322, 96, 76), 4, Color("17311f"))
	_rr(c, Rect2(68, 332, 66, 52), 4, Color("b6bcc6"))
	_wtext(c, Vector2(76, 366), "Wi-Fi", 18, Color("2b3040"))
	for k in 2:
		var w := Vector2(66 + k * 14, 326)
		c.draw_circle(w, 6, Color("d9a83a"))
		var col2 := Color("0b0d10") if k == 0 else Color("e9ecf2")
		c.draw_polyline(_smooth([w, Vector2(24 + k * 9, 300), Vector2(22 + k * 9, 120), Vector2(30 + k * 9, 40), Vector2(96 + k * 12, 16)]), col2, 3.0, true)
	# chipset, VRM chokes, coin cell
	_rr(c, Rect2(194, 322, 80, 78), 6, Color("15181e"))
	c.draw_circle(Vector2(206, 334), 4, Color(1, 1, 1, 0.5))
	_wtext(c, Vector2(206, 372), "PCH", 18, Color(1, 1, 1, 0.45))
	for k in 4:
		var cr2 := Rect2(294, 154 + k * 28, 24, 22)
		_rrg(c, cr2, 4, Color("8a909c"), Color("555b66"))
	for k in 4:
		c.draw_circle(Vector2(324, 162 + k * 28), 6, Color("2b3038"))
		c.draw_circle(Vector2(324, 162 + k * 28), 3, Color("7d8590"))
	c.draw_circle(Vector2(452, 374), 25, Color("9aa1ad"), true, -1.0, true)
	c.draw_circle(Vector2(452, 374), 19, Color("c6ccd6"), true, -1.0, true)
	_wtext(c, Vector2(434, 381), "CR2032", 13, Color("2b3040"))
	# the CPU package; the die itself is drawn in the dynamic layer
	_rr(c, CPU_SUB.grow(8), 6, Color("0a2523"))
	_rr(c, CPU_SUB, 4, Color("1d5a45"))
	for k in 18:
		var x := CPU_SUB.position.x + 8 + k * 7.8
		c.draw_rect(Rect2(x, CPU_SUB.position.y + 3, 4, 8), Color("c29a52"))
		c.draw_rect(Rect2(x, CPU_SUB.end.y - 11, 4, 8), Color("c29a52"))
	# connectors on the board
	_rr(c, BAT_HDR, 4, Color("23262d"))
	for k in 8:
		c.draw_rect(Rect2(BAT_HDR.position.x + 10 + k * 10, BAT_HDR.position.y + 2, 5, 7), Color("d9a83a"))
	_rr(c, FAN_HDR, 4, Color("e8e6dc"))
	for k in 4:
		c.draw_rect(Rect2(FAN_HDR.position.x + 10 + k * 11, FAN_HDR.position.y + 4, 4, 9), Color("8a7a50"))
	_wtext(c, Vector2(BAT_HDR.position.x - 40, BAT_HDR.position.y + 18), "BAT", 15, Color(0.9, 0.95, 0.9, 0.65))
	_wtext(c, Vector2(FAN_HDR.end.x + 6, FAN_HDR.position.y + 18), "FAN", 15, Color(0.9, 0.95, 0.9, 0.65))
	# I/O daughterboard on the right
	_rr(c, DAUGHTER, 6, Color("0e3b39"))
	_rro(c, DAUGHTER, 6, Color("2d7a6c"), 2.0)
	for k in 3:
		_rr(c, Rect2(DAUGHTER.end.x - 12, DAUGHTER.position.y + 12 + k * 44, 20, 30), 3, Color("c3c9d4"))
		c.draw_rect(Rect2(DAUGHTER.end.x - 4, DAUGHTER.position.y + 18 + k * 44, 14, 18), Color("161a22"))
	_rr(c, Rect2(DAUGHTER.position.x + 4, RIB_Y - 22, 16, 44), 3, Color("e5dcc2"))
	# board screws
	for p3 in [Vector2(44, 46), Vector2(44, 408), Vector2(300, 46), Vector2(628, 46), Vector2(682, 406)]:
		c.draw_circle(p3, 11, Color("c29a52"), true, -1.0, true)
		_screw_head(c, p3, 7, 0.8)


func _draw_bench_static(c: CanvasItem) -> void:
	# a silicone work mat
	_shadow(c, Rect2(0, 0, 700, 800), 28, 0.4)
	_rrg(c, Rect2(0, 0, 700, 800), 28, Color("22496b"), Color("17324b"))
	for i in 18:
		for j in 21:
			c.draw_circle(Vector2(20 + i * 39, 20 + j * 38), 2.4, Color(1, 1, 1, 0.07))
	# copper plate of the CPU (turned over, its face up) and the pipes to the fins
	var a := _smooth([B_PLATE.get_center() + Vector2(-12, -40), Vector2(48, 560), Vector2(52, 260), Vector2(92, 130), Vector2(150, 110), Vector2(560, 108)])
	var b := _smooth([B_PLATE.get_center() + Vector2(34, -40), Vector2(104, 560), Vector2(98, 300), Vector2(120, 190), Vector2(170, 152), Vector2(560, 150)])
	_fins_block(c, B_FINS, 44)
	_pipe(c, a, 30.0)
	_pipe(c, b, 30.0)
	_shadow(c, B_PLATE, 14, 0.35)
	_rrg(c, B_PLATE, 14, Color("e09a5c"), Color("9d5426"))
	_rro(c, B_PLATE, 14, Color("ffd2a6"), 3.0)
	c.draw_circle(B_PLATE.get_center(), 30, Color(0.72, 0.7, 0.66, 0.85))
	c.draw_circle(B_PLATE.get_center() + Vector2(14, -10), 16, Color(0.62, 0.6, 0.57, 0.9))
	# fan housing
	var h := Rect2(B_FAN_C - Vector2(222, 222), Vector2(444, 444))
	_shadow(c, h, 70, 0.4)
	_rrg(c, h, 76, Color("2a2e37"), Color("16181e"))
	_rro(c, h, 76, Color(1, 1, 1, 0.14), 3.0)
	# outlet towards the fins
	c.draw_rect(Rect2(B_FAN_C.x - 184, h.position.y - 14, 368, 24), Color("101217"))
	for k in 3:
		var p := Vector2(h.position.x + 40 + k * (h.size.x - 80) / 2.0, h.end.y - 30)
		c.draw_circle(p, 13, Color("3b414d"))
		c.draw_circle(p, 6, Color("0f1116"))


# ================================================================ world: dynamic layer

func _draw_wd() -> void:
	match _scene:
		"bottom":
			_draw_bottom_dyn(_wd)
		"open":
			_draw_open_dyn(_wd)
		"bench":
			_draw_bench_dyn(_wd)
		"die":
			_draw_die(_wd)


func _draw_bottom_dyn(c: CanvasItem) -> void:
	var st := _stage()
	# clips marked on the seam
	for cl in _clips:
		var p: Vector2 = cl.p
		var tangent := (_seam_at(float(cl.s) + 6.0) - _seam_at(float(cl.s) - 6.0)).normalized()
		var n := Vector2(-tangent.y, tangent.x)
		match str(cl.st):
			"closed", "off":
				if st == "pry" or st == "close":
					var col := Color(1, 1, 1, 0.55) if cl.st == "closed" else Color(UI.GOLD, 0.6 + 0.3 * sin(_t * 6.0))
					c.draw_line(p - tangent * 24, p + tangent * 24, col, 9.0, true)
			"open":
				c.draw_line(p - tangent * 24, p + tangent * 24, UI.GREEN, 9.0, true)
			"broken":
				c.draw_line(p - tangent * 22, p - tangent * 4 + n * 10, UI.DANGER, 8.0, true)
				c.draw_line(p + tangent * 4 - n * 8, p + tangent * 22, UI.DANGER, 8.0, true)
	# screws in the holes
	for i in _screws.size():
		var sc: Dictionary = _screws[i]
		if sc.hidden or sc.st == "mat" or sc.st == "held":
			continue
		var hp: Vector2 = _holes[sc.hole].p
		var turn := 0.7
		if (_held == "unscrew" or _held == "tighten") and _hold_i == i:
			turn += _prog * 12.0 * (-1.0 if _held == "unscrew" else 1.0)
		match str(sc.st):
			"in", "tight":
				_screw_head(c, hp, 20, turn)
			"seated":
				_screw_head(c, hp + Vector2(0, -6.0 * (1.0 - _prog if _hold_i == i else 1.0)), 21, turn)
			"loose":
				c.draw_circle(hp + Vector2(5, 9), 18, Color(0, 0, 0, 0.45))
				_screw_head(c, hp + Vector2(0, -10 - 3.0 * sin(_t * 6.0)), 21, turn)
	for i in _holes.size():
		var h: Dictionary = _holes[i]
		if h.seal and _slot_visible(i):
			c.draw_circle(h.p, 30, Color(0.93, 0.93, 0.96, 0.95), true, -1.0, true)
			c.draw_arc(h.p, 30, 0, TAU, 30, Color(0.8, 0.12, 0.12), 3.0, true)
			_wtext(c, h.p + Vector2(-30, 6), "VOID", 17, Color(0.8, 0.12, 0.12), 60.0, HORIZONTAL_ALIGNMENT_CENTER)
		if h.damaged:
			var p2: Vector2 = h.p
			for k in 5:
				var a := k * TAU / 5.0 + 0.4
				c.draw_polyline(PackedVector2Array([p2, p2 + Vector2.from_angle(a) * 20, p2 + Vector2.from_angle(a + 0.5) * 34]), Color(0.02, 0.02, 0.03), 4.0, true)
			c.draw_arc(p2, 38, 0, TAU, 24, Color(UI.DANGER, 0.8), 4.0, true)
	# rubber feet
	for f in _feet:
		if f.gone:
			continue
		var fp: Vector2 = f.p + (f.off as Vector2) / maxf(_cam_s, 0.1)
		var lifted: bool = (f.off as Vector2).length() > 4.0
		if lifted:
			c.draw_circle(f.p, 34, Color(0.02, 0.02, 0.03, 0.9))
		c.draw_circle(fp + Vector2(4, 8 if lifted else 4), 36, Color(0, 0, 0, 0.45))
		c.draw_circle(fp, 36, Color("14161b"), true, -1.0, true)
		c.draw_circle(fp, 28, Color("262a33"), true, -1.0, true)
		c.draw_arc(fp, 24, PI * 1.05, PI * 1.75, 16, Color(1, 1, 1, 0.28), 5.0, true)


func _draw_die_paste(c: CanvasItem, r: Rect2, paste: float, fresh: bool) -> void:
	# bare silicon: dark mirror with a sheen
	_rrg(c, r, 4, Color("9aa6bd"), Color("3f4a63"))
	c.draw_colored_polygon(PackedVector2Array([r.position + Vector2(r.size.x * 0.12, 3), r.position + Vector2(r.size.x * 0.42, 3), r.position + Vector2(r.size.x * 0.16, r.size.y - 3), r.position + Vector2(3, r.size.y - 3)]), Color(1, 1, 1, 0.16))
	_rro(c, r, 4, Color("c8d2e6"), 2.0)
	if fresh and paste > 0.0:
		_draw_paste_blob(c, r.get_center(), paste, r.size.x)


func _draw_paste_blob(c: CanvasItem, mid: Vector2, amount: float, width: float) -> void:
	var rad := width * 0.42 * sqrt(clampf(amount, 0.0, 1.2))
	if rad < 2.0:
		return
	var pts := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		var k := 1.0 + 0.09 * sin(a * 3.0 + 1.3) + 0.05 * sin(a * 7.0)
		pts.append(mid + Vector2(cos(a) * rad * k, sin(a) * rad * k * 0.86))
	var sh := PackedVector2Array()
	for p in pts:
		sh.append(p + Vector2(3, 6))
	c.draw_colored_polygon(sh, Color(0, 0, 0, 0.3))
	c.draw_colored_polygon(pts, Color("b9bec8"))
	pts.append(pts[0])
	c.draw_polyline(pts, Color("8c919c"), 2.0, true)
	c.draw_colored_polygon(_ellipse_pts(mid + Vector2(-rad * 0.22, -rad * 0.24), rad * 0.45, rad * 0.3, 20), Color("d7dbe3"))
	c.draw_colored_polygon(_ellipse_pts(mid + Vector2(-rad * 0.3, -rad * 0.3), rad * 0.18, rad * 0.11, 16), Color(1, 1, 1, 0.75))


func _draw_dried_paste(c: CanvasItem, r: Rect2, res: PackedFloat32Array, cracked: bool) -> void:
	var cw := r.size.x / D_GRID
	var ch := r.size.y / D_GRID
	var left := _residue_left(res)
	for k in res.size():
		var v: float = res[k]
		if v <= 0.02:
			continue
		var p := _cell_pos(r, k)
		var j := Vector2(sin(k * 12.9) * cw * 0.22, cos(k * 4.7) * ch * 0.22)
		var shade := 0.62 + 0.12 * sin(k * 7.3)
		c.draw_circle(p + j, maxf(cw, ch) * 0.74 * (0.55 + v * 0.45), Color(shade, shade * 0.98, shade * 0.92, clampf(v * 1.3, 0.0, 0.96)))
	if cracked and left > 0.3:
		for k in 7:
			var a: Vector2 = r.position + Vector2(fmod(k * 0.618, 1.0), fmod(k * 0.414 + 0.1, 1.0)) * r.size
			var b := a + Vector2(cos(k * 2.3), sin(k * 1.7)) * r.size.x * 0.22
			var m := (a + b) * 0.5 + Vector2(8, -6)
			c.draw_polyline(PackedVector2Array([a, m, b]), Color(0.25, 0.22, 0.2, 0.85 * clampf(left, 0.0, 1.0)), 2.6, true)


func _draw_open_dyn(c: CanvasItem) -> void:
	var st := _stage()
	# CPU die with whatever paste is on it
	var fresh := st in ["seat", "connect", "close", "boot"]
	_draw_die_paste(c, CPU_DIE, _paste, fresh)
	if not fresh and not (st == "paste"):
		var r := CPU_DIE
		c.draw_circle(r.get_center(), 30, Color(0.66, 0.64, 0.58, 0.92))
		c.draw_circle(r.get_center() + Vector2(18, -12), 18, Color(0.6, 0.57, 0.52, 0.92))
		c.draw_circle(r.get_center() + Vector2(-20, 14), 16, Color(0.7, 0.68, 0.62, 0.92))
		if fault == "paste":
			for k in 5:
				var a := k * 1.3
				c.draw_line(r.get_center(), r.get_center() + Vector2.from_angle(a) * 32, Color(0.25, 0.22, 0.2, 0.9), 2.0, true)
	_draw_battery_bay(c)
	var lifted := _mod_off.length() > 1.0
	if _mod_on and not lifted:
		_draw_module(c, Vector2.ZERO, false)
	_draw_cables(c)
	if _mod_on and lifted:
		_draw_module(c, _mod_off, true)
	# the cover flying away or coming back
	if _cover_t >= 0.0:
		var e := _cover_t * _cover_t
		_draw_cover(c, Vector2(40.0 * e, -520.0 * e), 1.0 - e * 0.8)
	elif st == "close" and _sub == "put":
		var near := _cover_off.length() < 80.0
		_rro(c, COVER, 40, Color(UI.GOLD, 0.5 + 0.3 * sin(_t * 6.0)) if not near else Color(UI.GREEN, 0.95), 7.0)
		_shadow(c, Rect2(_cover_off, COVER.size), 40, 0.45, Vector2(20, 34))
		_draw_cover(c, _cover_off, 0.97)


func _draw_battery(c: CanvasItem, r: Rect2, swollen: bool, a := 1.0, fresh := false, base := Transform2D.IDENTITY) -> void:
	c.draw_set_transform_matrix(base)
	_shadow(c, r, 18, 0.35 * a)
	var k := r.size.x / BATTERY.size.x
	_rrg(c, r, 18 * k, Color(Color("333844") if not fresh else Color("2f4763"), a), Color(Color("14161c") if not fresh else Color("16273b"), a))
	_rro(c, r, 18 * k, Color(1, 1, 1, 0.14 * a), 2.0 * k)
	if swollen:
		var mid := r.get_center() + Vector2(10, 4) * k
		for i in 6:
			var f := 1.0 - i * 0.14
			c.draw_colored_polygon(_ellipse_pts(mid + Vector2(-i * 6, -i * 5) * k, r.size.x * 0.34 * f, r.size.y * 0.47 * f), Color(1, 1, 1, 0.035 * a))
		c.draw_colored_polygon(_ellipse_pts(mid + Vector2(-60, -46) * k, 74 * k, 24 * k), Color(1, 1, 1, 0.14 * a))
		var out := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			out.append(Vector2(lerpf(r.position.x + 40 * k, r.end.x - 40 * k, t), r.end.y + sin(t * PI) * 20 * k))
		c.draw_polyline(out, Color(0.55, 0.58, 0.66, a), 5.0 * k, true)
		var out2 := PackedVector2Array()
		for i in 25:
			var t2 := i / 24.0
			out2.append(Vector2(lerpf(r.position.x + 40 * k, r.end.x - 40 * k, t2), r.position.y - sin(t2 * PI) * 12 * k))
		c.draw_polyline(out2, Color(0.55, 0.58, 0.66, a), 4.0 * k, true)
	else:
		for i in 5:
			c.draw_line(Vector2(r.position.x + 24 * k, r.position.y + (38 + i * 38) * k), Vector2(r.end.x - 24 * k, r.position.y + (38 + i * 38) * k), Color(1, 1, 1, 0.035 * a), 2.0)
	var lab := Rect2(r.position + Vector2(236, 56) * k, Vector2(330, 112) * k)
	_rr(c, lab, 6 * k, Color(Color("e8eaf0") if not fresh else Color("f4f8ff"), a))
	c.draw_rect(Rect2(lab.position, Vector2(lab.size.x, 22 * k)), Color(Color("d9534f") if swollen else Color("2f8cff"), a))
	c.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(k, k), 0.0, lab.position))
	c.draw_string(UI.font_title, Vector2(14, 56), "Li-ion  11.4 V", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(0.1, 0.12, 0.18, a))
	c.draw_string(UI.font_bold, Vector2(14, 84), "4550 mAh  52 Wh", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.2, 0.22, 0.3, a))
	if fresh:
		c.draw_string(UI.font_title, Vector2(236, 106), "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.13, 0.7, 0.37, a))
	c.draw_set_transform_matrix(base)
	if swollen:
		var tri := r.position + Vector2(150, 112) * k
		c.draw_colored_polygon(PackedVector2Array([tri + Vector2(0, -34) * k, tri + Vector2(36, 28) * k, tri + Vector2(-36, 28) * k]), Color(1.0, 0.75, 0.12, a))
		c.draw_rect(Rect2(tri + Vector2(-4, -14) * k, Vector2(8, 24) * k), Color(0.1, 0.1, 0.1, a))
		c.draw_circle(tri + Vector2(0, 19) * k, 4.5 * k, Color(0.1, 0.1, 0.1, a))
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


func _bay_battery_visible() -> Dictionary:
	# which battery sits in the bay: the old (swollen) one, the new one or none
	if fault != "battery":
		return {"show": true, "swollen": false, "fresh": false}
	if _stage() in ["off", "screws", "pry", "battery"]:
		return {"show": true, "swollen": true, "fresh": false}
	if _stage() == "swap" and not _old_gone:
		return {"show": true, "swollen": true, "fresh": false}
	if _new_in or _stage() in ["cables", "sink", "clean", "paste", "seat", "connect", "close", "boot"]:
		return {"show": true, "swollen": false, "fresh": true}
	return {"show": false, "swollen": false, "fresh": false}


func _draw_battery_bay(c: CanvasItem) -> void:
	var st := _stage()
	var bat := _bay_battery_visible()
	_rr(c, BATTERY.grow(6), 20, Color(0.04, 0.05, 0.07, 0.8))
	var moving_old: bool = st == "swap" and _sub == "out" and _old_off.length() > 2.0
	if bat.show and not moving_old:
		var sw: bool = bat.swollen
		_draw_battery(c, BATTERY, sw, 1.0, bat.fresh)
	# the screws that hold the battery
	var screws_visible: bool = not (st == "swap" and _sub == "in") and bat.show and not moving_old
	if screws_visible:
		for k in 3:
			var out: bool = false
			if st == "swap":
				out = _bs_out[k] if _sub == "screws" or _sub == "tool" or _sub == "out" else not _bs_new[k]
			var p: Vector2 = BAT_SCREWS[k]
			c.draw_circle(p, 18, Color("474d59"), true, -1.0, true)
			if out:
				c.draw_circle(p, 8, Color("12141a"), true, -1.0, true)
			else:
				_screw_head(c, p, 14, 0.5 + (_prog * 9.0 if _held == "bscrew" and _hold_i == k else 0.0))


func _draw_module(c: CanvasItem, off: Vector2, lifted: bool) -> void:
	var fade := 1.0 - clampf(_mod_fly, 0.0, 1.0) * 0.6 if _mod_fly >= 0.0 else 1.0
	if lifted:
		var sh := Vector2(24, 38)
		for pts in [_pipe_a(), _pipe_b()]:
			var q := PackedVector2Array()
			for p in pts:
				q.append(p + off + sh)
			c.draw_polyline(q, Color(0, 0, 0, 0.3 * fade), 26.0, true)
		c.draw_circle(FAN_C + off + sh, FAN_R + 16, Color(0, 0, 0, 0.3 * fade))
		_rr(c, Rect2(PLATE.position + off + sh, PLATE.size), 14, Color(0, 0, 0, 0.3 * fade))
	c.draw_set_transform(off, 0.0, Vector2.ONE)
	# fan housing (square with a round inlet) and blower
	var h := Rect2(FAN_C - Vector2(120, 118), Vector2(240, 236))
	_rrg(c, h, 48, Color("2b2f39"), Color("15171d"))
	_rro(c, h, 48, Color(1, 1, 1, 0.14), 2.0)
	c.draw_rect(Rect2(FINS.position.x, FINS.end.y, FINS.size.x, h.position.y - FINS.end.y + 6), Color("14161c"))
	_blower(c, FAN_C, FAN_R, _t * 0.0 + _fan_ang, 40.0, 0.0, _fan_new)
	for p in [FAN_C + Vector2(-104, 100), FAN_C + Vector2(104, 100), FAN_C + Vector2(104, -100)]:
		c.draw_circle(p, 9, Color("3b414d"))
		_screw_head(c, p, 6, 0.4)
	_fins_block(c, FINS, 24)
	_pipe(c, _pipe_a(), 21.0)
	_pipe(c, _pipe_b(), 21.0)
	# spring arms holding the plate
	for k in 4:
		var s: Vector2 = HS_SCREWS[k]
		c.draw_line(PLATE.get_center(), s, Color("22252c"), 26.0, true)
		c.draw_line(PLATE.get_center(), s, Color("8f97a6"), 18.0, true)
		c.draw_line(PLATE.get_center() + Vector2(0, -4), s + Vector2(0, -4), Color(1, 1, 1, 0.22), 3.0, true)
		c.draw_circle(s, 27, Color("6d7482"), true, -1.0, true)
	_rrg(c, PLATE, 14, Color("e2a066"), Color("a65b2a"))
	_rro(c, PLATE, 14, Color("ffd7ae"), 3.0)
	_rro(c, PLATE.grow(-18), 8, Color(0.45, 0.22, 0.08, 0.7), 2.0)
	# heatpipes are soldered on top of the plate
	var a_in := _pipe_a()
	var b_in := _pipe_b()
	_pipe(c, PackedVector2Array([Vector2(384, a_in[0].y), a_in[10]]), 21.0)
	_pipe(c, PackedVector2Array([Vector2(384, b_in[0].y), b_in[10]]), 21.0)
	# the order is stamped next to each screw
	for k in 4:
		var s2: Vector2 = HS_SCREWS[k]
		var loose: bool = _hs_out[k]
		var turn: float = 0.4 + _hs_turn[k]
		var lift := Vector2.ZERO
		if loose:
			lift = Vector2(0, -8)
			c.draw_arc(s2, 18, 0, TAU, 24, Color(0.85, 0.88, 0.95), 4.0, true)
			c.draw_circle(s2 + Vector2(3, 7), 15, Color(0, 0, 0, 0.4))
		_screw_head(c, s2 + lift, 18 if loose else 17, turn)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_cables(c: CanvasItem) -> void:
	var st := _stage()
	# fan lead: from the blower to its header
	if _mod_on:
		var lead_end := _fan_plug_rect().get_center() + Vector2(0, -8)
		var base := FAN_C + Vector2(-84, 96) + _mod_off
		var cols := [Color("d23b3b"), Color("1b1d22"), Color("e3b22c"), Color("2f7fd6")]
		for k in 4:
			var o := Vector2((k - 1.5) * 6.0, 0)
			c.draw_polyline(_smooth([base + o, base + Vector2(-20, 34) + o, lead_end + Vector2(30, -26) + o, lead_end + o]), cols[k], 3.4, true)
	var pr := _fan_plug_rect()
	_rr(c, pr, 4, Color("f1efe6"))
	_rro(c, pr, 4, Color("b9b5a2"), 1.5)
	for k in 4:
		c.draw_rect(Rect2(pr.position.x + 6 + k * 10, pr.position.y + 4, 5, 8), Color("9a9684"))
	# ZIF socket, its latch, and the flat ribbon to the I/O board
	_rr(c, ZIF, 4, Color("e9dfc2"))
	c.draw_rect(Rect2(ZIF.position.x + 4, ZIF.end.y - 9, ZIF.size.x - 8, 5), Color("b59b62"))
	var x0 := ZIF.end.x - 14 + _rib
	var x1 := DAUGHTER.position.x + 10
	var rib_pts := PackedVector2Array([Vector2(x0, RIB_Y - 17)])
	for i in 13:
		var t := i / 12.0
		rib_pts.append(Vector2(lerpf(x0, x1, t), RIB_Y - 17 - sin(t * PI) * _rib * 0.5))
	for i in 13:
		var t2 := 1.0 - i / 12.0
		rib_pts.append(Vector2(lerpf(x0, x1, t2), RIB_Y + 17 - sin(t2 * PI) * _rib * 0.5))
	rib_pts.remove_at(0)
	var rsh := PackedVector2Array()
	for p in rib_pts:
		rsh.append(p + Vector2(4, 7))
	c.draw_colored_polygon(rsh, Color(0, 0, 0, 0.3))
	c.draw_colored_polygon(rib_pts, Color("eef0f4"))
	for j in 8:
		var yy := -13.0 + j * 3.7
		var line := PackedVector2Array()
		for i in 13:
			var t3 := i / 12.0
			line.append(Vector2(lerpf(x0, x1, t3), RIB_Y + yy - sin(t3 * PI) * _rib * 0.5))
		c.draw_polyline(line, Color(0.62, 0.66, 0.72, 0.8), 1.3, true)
	# stiffener with a pull tab
	_rr(c, Rect2(x0 - 2, RIB_Y - 19, 18, 38), 3, Color("3a7bd5"))
	_rr(c, Rect2(x0 + 16, RIB_Y - 9, 16, 18), 6, Color("3a7bd5"))
	c.draw_line(Vector2(x0 + 4, RIB_Y - 12), Vector2(x0 + 4, RIB_Y + 12), Color(1, 1, 1, 0.4), 3.0)
	# the latch: down over the contacts, or flipped up
	var up := _latch
	var lr := Rect2(ZIF.position.x - 4, ZIF.position.y - 2 - up * 16.0, ZIF.size.x * 0.56, lerpf(48.0, 20.0, up))
	if up > 0.5:
		_rrg(c, lr, 4, Color("6b4a2b"), Color("43301c"))
	else:
		_rrg(c, lr, 4, Color("4f3823"), Color("2d2014"))
	c.draw_line(lr.position + Vector2(5, 5), lr.position + Vector2(lr.size.x - 5, 5), Color(1, 1, 1, 0.3), 2.5)
	# battery lead: wires from the pack to its white plug (gone while the pack is being carried)
	var carried: bool = st == "swap" and _sub == "out" and _old_off.length() > 2.0
	if _bay_battery_visible().show and not carried:
		var bp := _bat_plug_rect()
		var w_cols := [Color("d23b3b"), Color("d23b3b"), Color("e8e8ee"), Color("e3b22c"), Color("1b1d22"), Color("1b1d22")]
		for k in 6:
			var sx := bp.position.x + 10 + k * 13.0
			c.draw_polyline(_smooth([Vector2(sx, bp.end.y - 4), Vector2(sx + (k - 2.5) * 3.0, bp.end.y + 14), Vector2(500 + k * 14.0, BATTERY.position.y + 26)]), w_cols[k], 4.4, true)
		_rr(c, bp, 5, Color("f1efe6"))
		_rro(c, bp, 5, Color("b9b5a2"), 1.5)
		c.draw_rect(Rect2(bp.position.x + 6, bp.position.y + 6, bp.size.x - 12, 6), Color("cdc9b6"))
		for k in 8:
			c.draw_rect(Rect2(bp.position.x + 10 + k * 9, bp.position.y + 16, 4, 10), Color("9a9684"))


func _draw_bench_dyn(c: CanvasItem) -> void:
	var fr := B_FAN_R
	var fc := B_FAN_C
	if _fan_new_t >= 0.0:
		var k := clampf(_fan_new_t, 0.0, 1.0)
		if k < 0.5:
			_blower(c, fc + Vector2(k * 1400.0, 0), fr, _fan_ang, B_HUB, 0.0, false)
		else:
			_blower(c, fc + Vector2(0, -(1.0 - k) * 1100.0), fr, _fan_ang, B_HUB, 0.0, true)
	else:
		_blower(c, fc, fr, _fan_ang, B_HUB, _fan_vel, _fan_new)
	if _fan_dead and not _fan_new and _sub in ["swap"]:
		for k in 4:
			var a := k * TAU / 4.0 + 0.6
			var p := fc + Vector2.from_angle(a) * 120.0
			c.draw_polyline(PackedVector2Array([p, p + Vector2.from_angle(a + 0.9) * 26, p + Vector2.from_angle(a - 0.2) * 48]), UI.DANGER, 4.0, true)
	# old fan label: what to match
	if not _fan_new and _fan_new_t < 0.0:
		var lab := Rect2(fc + Vector2(-74, 96), Vector2(148, 36))
		_rr(c, lab, 6, Color(0.93, 0.93, 0.9, 0.95))
		_wtext(c, lab.position + Vector2(8, 26), _fan_spec(5, 4), 20, Color(0.1, 0.1, 0.12), 132.0, HORIZONTAL_ALIGNMENT_CENTER)
	# dust on the blades and in the fins
	for m in _motes:
		if m.gone or (_fan_new_t >= 0.0 and m.fan):
			continue
		var mp := _mote_pos(m)
		var sz: float = m.sz
		c.draw_circle(mp, sz, Color(0.58, 0.55, 0.5, 0.75))
		c.draw_circle(mp + Vector2(sz * 0.6, -sz * 0.3), sz * 0.7, Color(0.66, 0.63, 0.58, 0.7))
		c.draw_line(mp + Vector2(-sz, sz * 0.3), mp + Vector2(sz * 1.3, -sz * 0.7), Color(0.75, 0.72, 0.66, 0.6), 1.5, true)
	# the felt mat of dust between the fan and the fins
	if not _felt_gone:
		var off := _felt_off / maxf(_cam_s, 0.1)
		var r := Rect2(B_FELT.position + off, B_FELT.size)
		var al := 1.0 - clampf(_felt_fly, 0.0, 1.0) * 0.6 if _felt_fly >= 0.0 else 1.0
		if off.length() > 2.0:
			_rr(c, Rect2(r.position + Vector2(12, 20), r.size), 30, Color(0, 0, 0, 0.3 * al))
		_rr(c, r.grow(-6), 30, Color(0.5, 0.48, 0.45, 0.93 * al))
		for d in _felt_dots:
			var p2: Vector2 = r.position + (d.p as Vector2) * r.size
			var g: float = d.c
			c.draw_circle(p2, d.r, Color(g, g * 0.97, g * 0.92, float(d.a) * al))
		for k in 46:
			var p3 := r.position + Vector2(fmod(k * 0.618, 1.0) * r.size.x, fmod(k * 0.273, 1.0) * r.size.y)
			var dv := Vector2(cos(k * 2.1), sin(k * 3.3)) * 18.0
			c.draw_line(p3, p3 + dv, Color(0.8, 0.77, 0.7, 0.55 * al), 1.6, true)
	# a toothpick holds the blades still
	if _fan_held:
		var a0 := fc + Vector2(200, -186)
		var a1 := fc + Vector2(44, -40)
		c.draw_line(a0 + Vector2(6, 12), a1 + Vector2(6, 12), Color(0, 0, 0, 0.35), 15.0, true)
		c.draw_line(a0, a1, Color("d9ad6c"), 15.0, true)
		c.draw_line(a0 + Vector2(-4, -3), a1 + Vector2(-4, -3), Color("f3d6a3"), 4.0, true)
		c.draw_colored_polygon(PackedVector2Array([a1 + Vector2(-7, -5), a1 + Vector2(5, 8), a1 + Vector2(-16, 16)]), Color("c99a58"))


func _draw_die(c: CanvasItem) -> void:
	_shadow(c, Rect2(40, 20, 620, 820), 30, 0.35)
	_rrg(c, Rect2(40, 20, 620, 820), 30, Color("233f5e"), Color("162b42"))
	# the package on the board
	_rr(c, D_SUB.grow(26), 16, Color("0e3b39"))
	for k in 30:
		var p := Vector2(D_SUB.position.x - 16 + fmod(k * 47.0, D_SUB.size.x + 30), D_SUB.position.y - 18 if k % 2 == 0 else D_SUB.end.y + 14)
		c.draw_rect(Rect2(p, Vector2(10, 6)), Color("b58d63"))
	_rrg(c, D_SUB, 10, Color("256b4f"), Color("174a37"))
	for k in 11:
		var x := D_SUB.position.x + 18 + k * 30
		c.draw_circle(Vector2(x, D_SUB.position.y + 14), 5, Color("d9a83a"))
		c.draw_circle(Vector2(x, D_SUB.end.y - 14), 5, Color("d9a83a"))
	for k in 6:
		var y := D_SUB.position.y + 60 + k * 44
		c.draw_rect(Rect2(D_SUB.position.x + 16, y, 14, 22), Color("b9a074"))
		c.draw_rect(Rect2(D_SUB.end.x - 30, y, 14, 22), Color("b9a074"))
	_draw_die_paste(c, D_DIE, _paste, _sub in ["apply", "good"])
	if _sub == "wipe":
		_draw_dried_paste(c, D_DIE, _res_die, fault == "paste")
	# the heatsink plate, turned over
	_shadow(c, D_PLATE, 26, 0.35)
	_rrg(c, D_PLATE, 26, Color("e2a066"), Color("955024"))
	_rro(c, D_PLATE, 26, Color("ffd7ae"), 3.0)
	_rrg(c, D_SPOT.grow(12), 8, Color("eaae75"), Color("b86d36"))
	for k in 3:
		c.draw_line(Vector2(D_PLATE.position.x + 30, D_PLATE.position.y + 40 + k * 90), Vector2(D_PLATE.position.x + 74, D_PLATE.position.y + 40 + k * 90), Color(1, 1, 1, 0.2), 4.0, true)
	for p2 in [D_PLATE.position + Vector2(30, 30), Vector2(D_PLATE.end.x - 30, D_PLATE.position.y + 30), Vector2(D_PLATE.position.x + 30, D_PLATE.end.y - 30), D_PLATE.end - Vector2(30, 30)]:
		c.draw_circle(p2, 17, Color("7c3f1d"), true, -1.0, true)
		c.draw_circle(p2, 9, Color("2b1608"), true, -1.0, true)
	if _sub == "wipe":
		_draw_dried_paste(c, D_SPOT, _res_plate, fault == "paste")


# ================================================================ desk (first and last view)

func _draw_desk() -> void:
	if _scene != "desk" or not _ready_layout:
		return
	var c := _desk
	var a := _area()
	var d := _desk_geo()
	var k: float = d.k
	var cx: float = d.cx
	var lid: Rect2 = d.lid
	var scr: Rect2 = d.screen
	var bt: float = d.bt
	var bb: float = d.bb
	# wooden desk
	_rrg(c, a, 22, Color("7a5638"), Color("4d3421"))
	for i in 14:
		var y := a.position.y + 30 + i * (a.size.y - 50) / 14.0
		var w := PackedVector2Array()
		for j in 12:
			var x := a.position.x + 6 + j * (a.size.x - 12) / 11.0
			w.append(Vector2(x, y + sin(j * 0.9 + i * 2.1) * 4.0))
		c.draw_polyline(w, Color(0.16, 0.1, 0.05, 0.22), 2.0, true)
	# shadow and lid with the screen
	_shadow(c, Rect2(cx - 300 * k, bt, 600 * k, bb - bt), 30 * k, 0.45, Vector2(10, 22))
	_shadow(c, lid, 22 * k, 0.35)
	_rrg(c, lid, 22 * k, Color("5d6474"), Color("333844"))
	_rro(c, lid, 22 * k, Color(1, 1, 1, 0.25), 2.0)
	_rr(c, scr, 8 * k, Color("05070c"))
	_draw_screen(c, scr, k)
	c.draw_circle(Vector2(cx, lid.position.y + 9 * k), 4 * k, Color("0b0e14"))
	# hinge and base
	_rrg(c, Rect2(cx - 210 * k, lid.end.y - 3 * k, 420 * k, 22 * k), 10 * k, Color("404654"), Color("23272f"))
	var base := PackedVector2Array([Vector2(cx - 276 * k, bt), Vector2(cx + 276 * k, bt), Vector2(cx + 292 * k, bb - 24 * k), Vector2(cx + 270 * k, bb), Vector2(cx - 270 * k, bb), Vector2(cx - 292 * k, bb - 24 * k)])
	var bcols := PackedColorArray()
	for p in base:
		bcols.append(Color("aab2c1").lerp(Color("7c8496"), clampf((p.y - bt) / (bb - bt), 0.0, 1.0)))
	c.draw_polygon(base, bcols)
	var edge := base.duplicate()
	edge.append(base[0])
	c.draw_polyline(edge, Color(1, 1, 1, 0.45), 2.0, true)
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - 292 * k, bb - 24 * k), Vector2(cx + 292 * k, bb - 24 * k), Vector2(cx + 270 * k, bb), Vector2(cx - 270 * k, bb)]), Color("5d6474"))
	# keyboard
	var kb := Rect2(cx - 238 * k, bt + 62 * k, 476 * k, 108 * k)
	_rr(c, kb.grow(6 * k), 10 * k, Color("3a404d"))
	var rows := [14, 13, 12, 11]
	for r in rows.size():
		var n: int = rows[r]
		var kw := kb.size.x / n
		for i in n:
			var key := Rect2(kb.position.x + i * kw + 2 * k, kb.position.y + r * 27 * k + 2 * k, kw - 4 * k, 22 * k)
			_rrg(c, key, 4 * k, Color("2b303b"), Color("191c23"))
			c.draw_line(key.position + Vector2(4 * k, 3 * k), Vector2(key.end.x - 4 * k, key.position.y + 3 * k), Color(1, 1, 1, 0.12), 1.5)
	# touchpad (a swollen battery pushes it up)
	var tp := Rect2(cx - 92 * k, bt + 182 * k, 184 * k, 66 * k)
	var bulge: bool = fault == "battery" and _stage() == "off"
	if bulge:
		_shadow(c, tp, 10 * k, 0.55, Vector2(5, 11))
	_rrg(c, tp, 10 * k, Color("b9c1cf") if bulge else Color("99a1b2"), Color("7f8799"))
	_rro(c, tp, 10 * k, Color(1, 1, 1, 0.5), 2.0)
	if bulge:
		c.draw_colored_polygon(_ellipse_pts(tp.get_center() + Vector2(-12, -10) * k, 56 * k, 18 * k), Color(1, 1, 1, 0.35))
		c.draw_polyline(PackedVector2Array([Vector2(cx - 270 * k, bb - 2), Vector2(cx - 60 * k, bb + 7 * k), Vector2(cx + 70 * k, bb + 7 * k), Vector2(cx + 270 * k, bb - 2)]), Color("22252c"), 5.0, true)
		if _os == "on":
			_pill(c, tp.get_center() + Vector2(150, 4) * k, "!", 24, UI.DANGER)
	# power button
	var pw: Vector2 = d.power
	c.draw_circle(pw, 25 * k, Color("3a404d"), true, -1.0, true)
	var lit := _os != "off" and _os != "shutting"
	c.draw_arc(pw, 11 * k, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 20, UI.ACCENT if lit else Color("aeb6c6"), 3.5 * k, true)
	c.draw_line(pw + Vector2(0, -14 * k), pw + Vector2(0, -3 * k), UI.ACCENT if lit else Color("aeb6c6"), 3.5 * k, true)
	# charger: port, plug and cable
	var port: Vector2 = d.port
	c.draw_rect(Rect2(port.x - 2, port.y - 12 * k, 8, 24 * k), Color("14171d"))
	var plug: Rect2 = d.plug
	var pr := Rect2(plug.position + _plug_off, plug.size)
	var tail := Vector2(pr.position.x, pr.get_center().y)
	var cable := _smooth([tail, tail + Vector2(-40, 8) * k, Vector2(a.position.x + 22 * k, tail.y + 180 * k), Vector2(a.position.x + 50 * k, bb + 80 * k), Vector2(a.position.x + 180 * k, a.end.y + 10)], 10)
	var csh := PackedVector2Array()
	for p2 in cable:
		csh.append(p2 + Vector2(5, 9))
	c.draw_polyline(csh, Color(0, 0, 0, 0.3), 13 * k, true)
	c.draw_polyline(cable, Color("17191f"), 12 * k, true)
	c.draw_polyline(cable, Color(1, 1, 1, 0.12), 3 * k, true)
	_rrg(c, pr, 8 * k, Color("2c313c"), Color("0f1116"))
	_rr(c, Rect2(pr.end.x - 2, pr.get_center().y - 8 * k, 14 * k, 16 * k), 3, Color("c3c9d4"))
	c.draw_circle(pr.get_center() + Vector2(6, 0) * k, 4 * k, Color("2ecc71") if _plugged else Color("555c6b"))
	# heat and noise while it runs hot
	if _stage() == "off" and _os == "on":
		for i in 4:
			var x0 := cx - 170 * k + i * 112 * k
			var wav := PackedVector2Array()
			for j in 9:
				var ph := fmod(_t * 0.8 + i * 0.23, 1.0)
				wav.append(Vector2(x0 + sin(j * 1.2 + _t * 6.0) * 7.0, bt + 120 * k - j * 8.0 - ph * 40.0))
			c.draw_polyline(wav, Color(1.0, 0.5, 0.25, 0.45 * (1.0 - fmod(_t * 0.8 + i * 0.23, 1.0))), 4.0, true)
		for i in 3:
			var ph2 := fmod(_t * 1.6 + i / 3.0, 1.0)
			c.draw_arc(Vector2(cx + 286 * k, bt + 60 * k), (18 + ph2 * 46) * k, -0.8, 0.8, 16, Color(1, 1, 1, 0.55 * (1.0 - ph2)), 4.0, true)
	if _stage() == "boot" and _os == "test":
		for i in 2:
			var ph3 := fmod(_t * 0.8 + i * 0.5, 1.0)
			c.draw_arc(Vector2(cx + 286 * k, bt + 60 * k), (16 + ph3 * 24) * k, -0.6, 0.6, 12, Color(0.6, 0.85, 1.0, 0.45 * (1.0 - ph3)), 3.0, true)


func _draw_screen(c: CanvasItem, s: Rect2, k: float) -> void:
	var mid := s.get_center()
	var bad: int = TEMPS[fault][0]
	var good: int = TEMPS[fault][1]
	var n0: int = NOISE[fault][0]
	var n1: int = NOISE[fault][1]
	if _mistakes >= 3:
		good = bad - 9
		n1 = n0 - 4
	match _os:
		"on", "shutting":
			_rrg(c, s, 8 * k, Color("34306e"), Color("14284f"))
			var w := Rect2(s.position.x + 26 * k, s.position.y + 20 * k, s.size.x - 52 * k, s.size.y - 40 * k)
			_rr(c, w, 16 * k, Color(0.95, 0.97, 1.0, 0.97))
			_rr(c, Rect2(w.position, Vector2(w.size.x, 40 * k)), 16 * k, Color("2b3654"))
			_ctext(c, w.position + Vector2(w.size.x * 0.5, 20 * k), tr("LT_SCR_MONITOR"), int(19 * k), Color.WHITE, null, w.size.x - 40 * k)
			var lx := w.position.x + w.size.x * 0.28
			var rx := w.position.x + w.size.x * 0.74
			_ctext(c, Vector2(lx, w.position.y + 66 * k), tr("LT_SCR_CPU"), int(17 * k), UI.MUTED, null, w.size.x * 0.42)
			var pulse := 0.5 + 0.5 * sin(_t * 7.0)
			_ctext(c, Vector2(lx, w.position.y + 108 * k), "%d°C" % (bad - int(_t * 2.0) % 2), int(50 * k), UI.DANGER.lerp(Color("ff7a1a"), pulse * 0.5), UI.font_title)
			_rr(c, Rect2(lx - 84 * k, w.position.y + 142 * k, 168 * k, 12 * k), 6 * k, Color(0, 0, 0, 0.1))
			_rr(c, Rect2(lx - 84 * k, w.position.y + 142 * k, 168 * k * clampf(bad / 105.0, 0.0, 1.0), 12 * k), 6 * k, UI.DANGER)
			_ctext(c, Vector2(rx, w.position.y + 66 * k), tr("LT_SCR_NOISE"), int(17 * k), UI.MUTED, null, w.size.x * 0.4)
			_ctext(c, Vector2(rx, w.position.y + 108 * k), tr("LT_UNIT_DB").format({"n": str(n0)}), int(38 * k), Color("ea580c"), UI.font_title, w.size.x * 0.4)
			for i in 9:
				var hh := (8.0 + 22.0 * absf(sin(_t * 11.0 + i * 1.7))) * k
				c.draw_rect(Rect2(rx - 72 * k + i * 16 * k, w.position.y + 156 * k - hh, 10 * k, hh), Color("f08c00"))
			c.draw_multiline_string(UI.font_bold, Vector2(w.position.x + 20 * k, w.position.y + 192 * k), tr("LT_SYM_" + fault.to_upper()), HORIZONTAL_ALIGNMENT_CENTER, w.size.x - 40 * k, int(19 * k), 3, UI.TEXT)
			var d := _desk_geo()
			var shut: Rect2 = d.shut
			_rr(c, Rect2(shut.position + Vector2(0, 5), shut.size), 18 * k, Color("9b1c24"))
			_rr(c, shut, 18 * k, UI.DANGER)
			var ic := Vector2(shut.position.x + 36 * k, shut.get_center().y)
			c.draw_arc(ic, 12 * k, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 20, Color.WHITE, 3.5 * k, true)
			c.draw_line(ic + Vector2(0, -15 * k), ic + Vector2(0, -3 * k), Color.WHITE, 3.5 * k, true)
			_ctext(c, shut.get_center() + Vector2(22 * k, 0), tr("LT_SCR_SHUTDOWN"), int(24 * k), Color.WHITE, null, shut.size.x - 80 * k)
			if _os == "on" and _stage() == "off":
				_rro(c, shut.grow(6 + 4 * sin(_t * 6.0)), 22 * k, UI.GOLD, 4.0)
			if _os == "shutting":
				_rr(c, s, 8 * k, Color(0.03, 0.04, 0.08, clampf(_os_t * 2.0, 0.0, 0.93)))
				c.draw_arc(mid + Vector2(0, -20 * k), 28 * k, _t * 7.0, _t * 7.0 + 4.2, 30, Color.WHITE, 5 * k, true)
				_ctext(c, mid + Vector2(0, 40 * k), tr("LT_SCR_SHUTTING"), int(24 * k), Color.WHITE)
		"off":
			c.draw_colored_polygon(PackedVector2Array([s.position + Vector2(s.size.x * 0.56, 2), s.position + Vector2(s.size.x * 0.78, 2), s.position + Vector2(s.size.x * 0.42, s.size.y - 2), s.position + Vector2(s.size.x * 0.2, s.size.y - 2)]), Color(1, 1, 1, 0.045))
		"boot":
			_ctext(c, mid + Vector2(0, -34 * k), "KESTREL", int(52 * k), Color.WHITE, UI.font_title)
			for i in 6:
				var ang := _t * 5.0 - i * 0.35
				c.draw_circle(mid + Vector2(cos(ang), sin(ang)) * 24 * k + Vector2(0, 62 * k), (6.0 - i * 0.8) * k, Color(1, 1, 1, 1.0 - i * 0.14))
		"test", "ready":
			_rrg(c, s, 8 * k, Color("102746"), Color("0b182c"))
			var p := clampf(_boot_t / 3.0, 0.0, 1.0) if _os == "test" else 1.0
			var e := 1.0 - (1.0 - p) * (1.0 - p)
			var temp := int(round(lerpf(bad, good, e)))
			var db := int(round(lerpf(n0, n1, e)))
			_ctext(c, Vector2(mid.x, s.position.y + 34 * k), tr("LT_SCR_STRESS"), int(24 * k), Color(1, 1, 1, 0.9))
			var col := UI.DANGER.lerp(UI.GREEN, clampf((bad - temp) / float(maxi(bad - good, 1)), 0.0, 1.0))
			if _mistakes >= 3:
				col = UI.WARN
			_ctext(c, Vector2(s.position.x + s.size.x * 0.3, s.position.y + 108 * k), "%d°C" % temp, int(70 * k), col, UI.font_title)
			_ctext(c, Vector2(s.position.x + s.size.x * 0.77, s.position.y + 108 * k), tr("LT_UNIT_DB").format({"n": str(db)}), int(40 * k), Color.WHITE, UI.font_title, s.size.x * 0.4)
			var g := Rect2(s.position.x + 34 * k, s.position.y + 168 * k, s.size.x - 68 * k, s.size.y - 200 * k)
			_rr(c, g, 10 * k, Color(1, 1, 1, 0.05))
			for i in 5:
				c.draw_line(Vector2(g.position.x, g.position.y + i * g.size.y / 4.0), Vector2(g.end.x, g.position.y + i * g.size.y / 4.0), Color(1, 1, 1, 0.08), 1.0)
			var line := PackedVector2Array()
			var shown := int(60 * p) + 1
			for i in shown:
				var u := i / 60.0
				var eu := 1.0 - (1.0 - u) * (1.0 - u)
				var tt := lerpf(bad, good, eu) + sin(i * 1.7) * 1.4
				line.append(Vector2(g.position.x + u * g.size.x, g.end.y - clampf((tt - 40.0) / 70.0, 0.0, 1.0) * g.size.y))
			if line.size() > 1:
				c.draw_polyline(line, col, 5.0 * k, true)
			_ctext(c, Vector2(g.position.x + 44 * k, g.position.y + 18 * k), "110°", int(15 * k), Color(1, 1, 1, 0.4))


# ================================================================ overlay (screen space)

func _draw_over() -> void:
	if not _ready_layout:
		return
	var o := _over
	var st := _stage()
	var moving := _trans != "" or _cam_t < 1.0
	if _mat_on and _scene in ["bottom", "open"] and _trans == "":
		_draw_mat(o)
	if not moving:
		match st:
			"off":
				_over_off(o)
			"screws":
				_over_screws(o)
			"pry":
				_over_pry(o)
			"battery":
				_over_battery(o)
			"swap":
				_over_swap(o)
			"cables", "connect":
				_over_cables(o)
			"sink", "seat":
				_over_sink(o)
			"clean":
				_over_clean(o)
			"paste":
				_over_paste(o)
			"close":
				_over_close(o)
			"boot":
				_over_boot(o)
	_over_finger(o)
	for p in _parts:
		var a := clampf(1.0 - float(p.t) / float(p.life), 0.0, 1.0)
		o.draw_circle(p.p, p.r, Color(p.c, a))
	for f in _floats:
		var k: float = f.t
		var pos: Vector2 = f.p + Vector2(0, -60.0 * k)
		var al := clampf(1.2 - k, 0.0, 1.0)
		for i in int(f.n):
			var sp := pos + Vector2((i - (int(f.n) - 1) * 0.5) * 60.0, 0)
			_star(o, sp, 24.0, Color(0.45, 0.48, 0.56, al))
			o.draw_line(sp + Vector2(-26, 18), sp + Vector2(26, -18), Color(UI.DANGER, al), 7.0, true)
	if _trans == "fade":
		var al2 := 1.0 - absf(clampf(_trans_t, 0.0, 1.0) * 2.0 - 1.0)
		_rr(o, _area().grow(4), 24, Color(0.05, 0.08, 0.14, al2))
	if _result:
		_draw_result(o)


func _draw_mat(o: CanvasItem) -> void:
	var m := _mat_rect()
	_shadow(o, m, 20, 0.45)
	_rrg(o, m, 20, Color("3a3f7a"), Color("262a55"))
	_rro(o, m, 20, Color(1, 1, 1, 0.18), 2.0)
	var x := m.position.x + 26.0
	while x < m.end.x - 8:
		o.draw_line(Vector2(x, m.position.y + 8), Vector2(x, m.end.y - 8), Color(1, 1, 1, 0.05), 1.0)
		x += 30.0
	var y := m.position.y + 36.0
	while y < m.end.y - 8:
		o.draw_line(Vector2(m.position.x + 8, y), Vector2(m.end.x - 8, y), Color(1, 1, 1, 0.05), 1.0)
		y += 30.0
	o.draw_string(UI.font_bold, m.position + Vector2(18, 28), tr("LT_MAT"), HORIZONTAL_ALIGNMENT_LEFT, m.size.x - 36, 17, Color(1, 1, 1, 0.75))
	# template of the bottom cover: every ring is a hole
	var ts := _mat_scale()
	var org := _mat_origin()
	_rro(o, Rect2(org, Vector2(1000, 700) * ts), 40 * ts, Color(1, 1, 1, 0.45), 2.0)
	_rr(o, Rect2(org + Vector2(90, -14) * ts, Vector2(120, 18) * ts), 4, Color(1, 1, 1, 0.3))
	_rr(o, Rect2(org + Vector2(790, -14) * ts, Vector2(120, 18) * ts), 4, Color(1, 1, 1, 0.3))
	_rro(o, Rect2(org + Vector2(372, 416) * ts, Vector2(256, 104) * ts), 3, Color(1, 1, 1, 0.14), 1.5)
	var guide := -1
	if _held == "screw" and _hold_i >= 0 and _is_opening():
		guide = _screws[_hold_i].home
	for h in _holes.size():
		if not _slot_visible(h):
			continue
		var s := _slot_pos(h)
		var ln: int = _holes[h].ln
		o.draw_arc(s, 25, 0, TAU, 32, Color(1, 1, 1, 0.55), 2.0, true)
		var side := -1.0 if _holes[h].p.x < 500.0 else 1.0
		_ctext(o, s + Vector2(side * 52.0, 0), LEN_NAME[ln], 15, Color(1, 1, 1, 0.75))
		if h == guide:
			_pulse_ring(o, s, 26)
	# screws resting on the mat
	for i in _screws.size():
		var sc: Dictionary = _screws[i]
		if sc.st == "mat":
			o.draw_circle((sc.mat as Vector2) + Vector2(4, 6), 18, Color(0, 0, 0, 0.28))
			_screw_side(o, sc.mat, sc.ln, 0.9)


func _is_opening() -> bool:
	return _stage() == "screws" or _stage() == "pry"


func _over_off(o: CanvasItem) -> void:
	var d := _desk_geo()
	var plug: Rect2 = d.plug
	if _os == "off" and _plugged:
		var c := plug.get_center() + _plug_off
		_pulse_ring(o, c, 40)
		_arrow(o, c + Vector2(6, 46), c + Vector2(-18, 128), UI.GOLD, 9)
	if _os == "off" and not _plugged and _tools.get_child_count() > 0:
		var b: Button = _tools.get_child(0)
		var bp := b.global_position - global_position + Vector2(b.size.x * 0.5, -26)
		_arrow(o, bp + Vector2(0, -60 - 8 * sin(_t * 6.0)), bp + Vector2(0, -8 * sin(_t * 6.0)), UI.GOLD, 9)


func _over_screws(o: CanvasItem) -> void:
	if _held == "":
		# point at the next screw to take out
		for i in _screws.size():
			var sc: Dictionary = _screws[i]
			if not sc.hidden and (sc.st == "in" or sc.st == "loose"):
				_pulse_ring(o, _screw_pos(i), 30)
				break
	if _held == "unscrew" and _hold_i >= 0:
		_ring_progress(o, _screw_pos(_hold_i), 52, _prog, UI.GOLD)
		_driver(o, _screw_pos(_hold_i), -_prog * 14.0)


func _over_pry(o: CanvasItem) -> void:
	if _sub == "lever":
		var p := _w2s(_seam_at(0.0))
		if _held != "lever":
			_pulse_ring(o, p, 30)
			_arrow(o, p + Vector2(0, 36), p + Vector2(0, 100 + 6 * sin(_t * 6.0)), UI.GOLD, 9)
		_pick(o, p + Vector2(0, _lever * 0.4 + 6), _lever * 0.004)
		if _held == "lever":
			_force_gauge(o, p + Vector2(120, -40), clampf(_lever / 120.0, 0.0, 1.0), 34.0 / 120.0, 90.0 / 120.0, 108.0 / 120.0)
	elif _sub == "slide":
		var s := _seam_at(_pick_s)
		var p2 := _w2s(s)
		var tangent := (_w2s(_seam_at(_pick_s + 8.0)) - _w2s(_seam_at(_pick_s - 8.0))).normalized()
		var n := Vector2(tangent.y, -tangent.x)
		if n.dot(p2 - _w2s(COVER.get_center())) < 0.0:
			n = -n
		var push := clampf(_force, 0.0, 130.0) * _cam_s * 0.5 if _held == "pick" else 0.0
		_pick(o, p2 + n * (4.0 + push), n.angle() - PI * 0.5)
		if _held != "pick":
			_pulse_ring(o, p2, 32)
		# the way round
		if _travel < 40.0 and _held != "pick":
			for dir in [-1, 1]:
				var q := _w2s(_seam_at(90.0 * dir))
				var q2 := _w2s(_seam_at(190.0 * dir))
				_arrow(o, q + Vector2(0, -26), q2 + Vector2(0, -26), Color(UI.GOLD, 0.85), 6)
		if _held == "pick":
			var gp := p2 - n * 112.0
			_force_gauge(o, gp, clampf(_force / 130.0, 0.0, 1.0), 0.0, 60.0 / 130.0, 86.0 / 130.0)
		# progress round the cover
		var mr := _mat_rect()
		var bar := Rect2(mr.end.x - 250, mr.position.y + 14, 230, 14)
		_rr(o, bar, 7, Color(0, 0, 0, 0.45))
		_rr(o, Rect2(bar.position, Vector2(bar.size.x * clampf(_travel / _seam_len, 0.02, 1.0), bar.size.y)), 7, UI.GREEN)
	if _held == "unscrew" and _hold_i >= 0:
		_ring_progress(o, _screw_pos(_hold_i), 52, _prog, UI.GOLD)


## Guitar-pick shaped opening tool; with ang 0 the tip points up.
func _pick(o: CanvasItem, p: Vector2, ang: float) -> void:
	var pts := [Vector2(0, -16), Vector2(-24, 14), Vector2(-28, 40), Vector2(-14, 58), Vector2(0, 62), Vector2(14, 58), Vector2(28, 40), Vector2(24, 14)]
	var out := PackedVector2Array()
	var sh := PackedVector2Array()
	for v in pts:
		out.append(p + (v as Vector2).rotated(ang))
		sh.append(p + (v as Vector2).rotated(ang) + Vector2(6, 9))
	o.draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
	o.draw_colored_polygon(out, Color("2ec4b6"))
	out.append(out[0])
	o.draw_polyline(out, Color("9ff2e9"), 2.5, true)
	o.draw_line(p + Vector2(-10, 30).rotated(ang), p + Vector2(10, 30).rotated(ang), Color(0, 0, 0, 0.2), 4.0, true)


## Little vertical force gauge: green zone is good, red breaks things.
func _force_gauge(o: CanvasItem, p: Vector2, v: float, lo: float, hi: float, red: float) -> void:
	var r := Rect2(p.x - 16, p.y - 70, 32, 140)
	r.position.x = clampf(r.position.x, 14.0, size.x - 46.0)
	r.position.y = clampf(r.position.y, VIEW_TOP + 6, size.y - BAR_H - 150)
	_rr(o, r.grow(6), 14, Color(0, 0, 0, 0.65))
	var y := func(q: float) -> float: return r.end.y - r.size.y * q
	o.draw_rect(Rect2(r.position.x, y.call(hi), r.size.x, r.size.y * (hi - lo)), Color(UI.GREEN, 0.55))
	o.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, r.size.y * (1.0 - red)), Color(UI.DANGER, 0.6))
	o.draw_rect(Rect2(r.position.x + 6, y.call(v), r.size.x - 12, r.size.y * v), Color.WHITE)
	o.draw_line(Vector2(r.position.x - 6, y.call(v)), Vector2(r.end.x + 6, y.call(v)), UI.GOLD, 4.0)


func _driver(o: CanvasItem, p: Vector2, turn: float) -> void:
	var up := Vector2(0.45, -1.0).normalized()
	var n := Vector2(-up.y, up.x)
	o.draw_line(p + up * 26, p + up * 92, Color(0.75, 0.78, 0.84), 9.0, true)
	o.draw_line(p + up * 26 + n * 2.0, p + up * 92 + n * 2.0, Color(1, 1, 1, 0.6), 2.5, true)
	o.draw_line(p + up * 90, p + up * 190, Color("e5484d"), 34.0, true)
	for k in 4:
		var off := sin(turn + k * PI / 2.0) * 11.0
		o.draw_line(p + up * 96 + n * off, p + up * 184 + n * off, Color(1, 1, 1, 0.22), 4.0, true)
	o.draw_circle(p + up * 192, 17, Color("c23a3f"), true, -1.0, true)


func _over_battery(o: CanvasItem) -> void:
	var r := _wr(_bat_plug_rect())
	if _held != "bat":
		_pulse_ring(o, r.get_center(), r.size.x * 0.56)
	_arrow(o, r.get_center() + Vector2(r.size.x * 0.64, -14), r.get_center() + Vector2(r.size.x * 0.64, 76 + 8 * sin(_t * 6.0)), UI.GOLD, 10)


func _over_swap(o: CanvasItem) -> void:
	var b := _box_rect()
	if _sub in ["out", "in", "newscrews"]:
		_shadow(o, b, 20, 0.4)
		_rrg(o, b, 20, Color("c23b3f"), Color("7d1f25"))
		_rrg(o, b.grow(-14), 14, Color("3a2226"), Color("24161a"))
		_rro(o, b, 20, Color(1, 1, 1, 0.3), 2.0)
		if _old_gone and _sub != "in":
			_draw_battery(o, Rect2(Vector2.ZERO, BATTERY.size), true, 1.0, false, Transform2D(-0.05, Vector2(0.5, 0.5), 0.0, b.position + Vector2(60, 62)))
		if _sub != "in":
			_pill(o, Vector2(b.get_center().x, b.position.y + 22), tr("LT_LBL_BOX"), 17, Color(0.1, 0.05, 0.06, 0.9), Color.WHITE, b.size.x - 40)
	if _sub == "screws" or _sub == "newscrews":
		for k in 3:
			var left: bool = not _bs_out[k] if _sub == "screws" else not _bs_new[k]
			if left:
				var p := _w2s(BAT_SCREWS[k])
				if _held == "bscrew" and _hold_i == k:
					_ring_progress(o, p, 50, _prog, UI.GOLD)
					_driver(o, p, -_prog * 14.0 if _sub == "screws" else _prog * 14.0)
				else:
					_pulse_ring(o, p, 28)
	elif _sub == "out":
		var r := _old_bat_rect()
		if _old_off.length() > 2.0:
			_draw_battery(o, Rect2(Vector2.ZERO, BATTERY.size), true, 1.0, false, Transform2D(0.0, Vector2(_cam_s, _cam_s), 0.0, r.position))
		var c := Vector2(b.get_center().x, b.position.y - 14)
		_arrow(o, c + Vector2(0, -96 + 8 * sin(_t * 6.0)), c + Vector2(0, -20 + 8 * sin(_t * 6.0)), UI.GOLD, 10)
		if _held == "oldbat":
			_rro(o, b.grow(6), 24, UI.GOLD, 5.0)
			var sp := clampf(_speed / 2800.0, 0.0, 1.0)
			_force_gauge(o, _pos + Vector2(-150, -120), sp, 0.0, 1300.0 / 2800.0, 2200.0 / 2800.0)
	elif _sub == "in":
		var target := _wr(BATTERY)
		_rro(o, target, 18, Color(UI.GOLD, 0.6 + 0.35 * sin(_t * 6.0)), 5.0)
		var nr := _new_bat_rect()
		_shadow(o, nr, 14, 0.45)
		var sc := nr.size.x / BATTERY.size.x
		_draw_battery(o, Rect2(Vector2.ZERO, BATTERY.size), false, 1.0, true, Transform2D(0.0, Vector2(sc, sc), 0.0, nr.position))
		_pill(o, Vector2(b.get_center().x, b.position.y + 20), tr("LT_LBL_NEWBAT"), 17, Color(0.05, 0.12, 0.2, 0.92), Color.WHITE, b.size.x - 40)


func _over_cables(o: CanvasItem) -> void:
	var st := _stage()
	var want_latch := (st == "cables" and not _latch_open) or (st == "connect" and _latch_open and _rib <= 0.0)
	var want_rib := (st == "cables" and _latch_open and _rib < 56.0) or (st == "connect" and _rib > 0.0)
	var want_fan := (st == "cables" and _fplug < 34.0) or (st == "connect" and _fplug > 0.0)
	var dirn := 1.0 if st == "cables" else -1.0
	if want_latch and _held != "latch":
		var c := _wr(_latch_rect()).get_center()
		_pulse_ring(o, c, 30)
		var d := Vector2(0, -74) if st == "cables" else Vector2(0, 74)
		_arrow(o, c + Vector2(-48, 0), c + Vector2(-48, 0) + d, UI.GOLD, 8)
	if want_rib and _held != "ribbon":
		var c2 := _wr(_tab_rect()).get_center()
		_pulse_ring(o, c2, 30)
		_arrow(o, c2 + Vector2(-20 * dirn, -54), c2 + Vector2(-20 * dirn + 82 * dirn, -54), UI.GOLD, 8)
	if want_fan and _held != "fanplug":
		var c3 := _wr(_fan_plug_rect()).get_center()
		_pulse_ring(o, c3, 30)
		var y0 := 0.0 if st == "cables" else 80.0
		_arrow(o, c3 + Vector2(50, -10 + y0), c3 + Vector2(50, -10 + y0 + 72 * dirn), UI.GOLD, 8)
	if st == "connect" and not _bat_on:
		var c4 := _wr(_bat_plug_rect()).get_center()
		if _ready_for_battery():
			if _held != "bat":
				_pulse_ring(o, c4, 52)
			_arrow(o, c4 + Vector2(-80, 40), c4 + Vector2(-80, -40), UI.GOLD, 9)


func _over_sink(o: CanvasItem) -> void:
	var st := _stage()
	# stamped numbers, big and readable
	if _mod_on:
		for k in 4:
			var s := _w2s(HS_SCREWS[k] + _mod_off)
			var dx := -46.0 if HS_SCREWS[k].x < 430 else 46.0
			var tag := s + Vector2(dx, -34 if HS_SCREWS[k].y < 200 else 34)
			var n: int = _hs_num[k]
			var next: bool = n == _hs_next and ((st == "sink" and _sub == "screws") or (st == "seat" and _sub == "screws"))
			o.draw_circle(tag, 21, Color(0.07, 0.1, 0.18, 0.92), true, -1.0, true)
			o.draw_arc(tag, 21, 0, TAU, 28, UI.GOLD if next else Color(1, 1, 1, 0.55), 3.0, true)
			_ctext(o, tag, str(n), 24, Color.WHITE, UI.font_title)
	if _sub == "screws":
		for k in 4:
			var want: bool = not _hs_out[k] if st == "sink" else _hs_out[k]
			if want and _hs_num[k] == _hs_next:
				var p := _w2s(HS_SCREWS[k])
				if _held == "hs":
					_ring_progress(o, p, 52, _prog, UI.GOLD)
					_driver(o, p, -_prog * 14.0 if st == "sink" else _prog * 14.0)
				else:
					_pulse_ring(o, p, 34)
	elif _sub == "wiggle":
		var c := _w2s(PLATE.get_center())
		var sh := 10.0 * sin(_t * 9.0)
		_arrow(o, c + Vector2(-20 + sh, -150), c + Vector2(-130 + sh, -150), UI.GOLD, 10)
		_arrow(o, c + Vector2(20 + sh, -150), c + Vector2(130 + sh, -150), UI.GOLD, 10)
		var dots := Rect2(c.x - 70, c.y - 205, 140, 18)
		for i in 5:
			o.draw_circle(dots.position + Vector2(14 + i * 28, 9), 9, UI.GREEN if i < _wig_n else Color(1, 1, 1, 0.3))
	elif _sub == "lift" and _mod_fly < 0.0:
		var c2 := _w2s(PLATE.get_center() + _mod_off)
		var off := 8.0 * sin(_t * 6.0)
		_arrow(o, c2 + Vector2(-110, 20 + off), c2 + Vector2(-110, -130 + off), UI.GOLD, 12)
	elif _sub == "seat":
		var t := _w2s(PLATE.get_center())
		var r := _wr(PLATE)
		var near := _mod_off.length() < 56.0
		_rro(o, r.grow(8), 14, UI.GREEN if near else Color(UI.GOLD, 0.6 + 0.35 * sin(_t * 6.0)), 5.0)
		if _held != "mod":
			var from := _w2s(PLATE.get_center() + _mod_off)
			_arrow(o, from + Vector2(0, -90), t + Vector2(0, 80), UI.GOLD, 10)


func _over_clean(o: CanvasItem) -> void:
	var fc := _w2s(B_FAN_C)
	var fr := B_FAN_R * _cam_s
	match _sub:
		"felt":
			var r := _wr(B_FELT)
			if _held != "felt" and _felt_fly < 0.0:
				_rro(o, r.grow(8 + 4 * sin(_t * 6.0)), 34, UI.GOLD, 4.0)
				_arrow(o, r.get_center() + Vector2(0, 20), r.get_center() + Vector2(0, 150 + 8 * sin(_t * 6.0)), UI.GOLD, 11)
		"spin":
			if _held != "spin" and not _spin_on:
				var a := fmod(_t * 2.2, TAU)
				o.draw_arc(fc, fr * 0.66, a, a + 1.9, 32, Color(UI.GOLD, 0.95), 10.0, true)
				var tip := fc + Vector2.from_angle(a + 1.9) * fr * 0.66
				var dir := Vector2.from_angle(a + 1.9 + PI * 0.5)
				_arrow(o, tip - dir * 8.0, tip + dir * 34.0, UI.GOLD, 10)
		"hold":
			if _held != "air":
				_pulse_ring(o, fc, B_HUB * _cam_s + 6)
		"blow":
			var pct := 1.0 - float(_motes_left) / maxf(_motes.size(), 1.0)
			var bar := Rect2(size.x * 0.5 - 180, _area().end.y - 34, 360, 20)
			_rr(o, bar, 10, Color(0, 0, 0, 0.5))
			_rr(o, Rect2(bar.position, Vector2(bar.size.x * clampf(pct, 0.03, 1.0), bar.size.y)), 10, UI.GREEN)
			_ctext(o, bar.get_center(), "%d%%" % int(pct * 100.0), 15, Color.WHITE)
	if _held == "air" and _down:
		_air_can(o, _air)


## Can of compressed air; the jet hits just above the finger.
func _air_can(o: CanvasItem, p: Vector2) -> void:
	var tip := p + Vector2(0, -74)
	for k in 7:
		var ph := fmod(_t * 4.0 + k / 7.0, 1.0)
		var a := -PI * 0.5 + (k - 3) * 0.16
		var q := tip + Vector2.from_angle(a) * (10.0 + ph * 66.0)
		o.draw_line(q, q + Vector2.from_angle(a) * 16.0, Color(0.85, 0.94, 1.0, 0.8 * (1.0 - ph)), 3.5, true)
	o.draw_line(tip + Vector2(0, 6), p + Vector2(10, 24), Color("e5484d"), 7.0, true)
	var can := Rect2(p + Vector2(4, 24), Vector2(54, 104))
	_shadow(o, can, 16, 0.3)
	_rrg(o, can, 16, Color("e8edf5"), Color("9aa4b5"))
	_rr(o, Rect2(can.position + Vector2(0, 30), Vector2(54, 40)), 4, Color("2f8cff"))
	o.draw_line(can.position + Vector2(10, 8), can.position + Vector2(10, 96), Color(1, 1, 1, 0.6), 4.0)
	_rr(o, Rect2(can.position + Vector2(12, -16), Vector2(30, 20)), 6, Color("2b3040"))


func _over_paste(o: CanvasItem) -> void:
	if _sub == "wipe":
		var die := _wr(D_DIE)
		var spot := _wr(D_SPOT)
		_pill(o, Vector2(die.get_center().x, _wr(D_SUB).position.y - 6), tr("LT_LBL_DIE"), 19)
		_pill(o, Vector2(spot.get_center().x, _wr(D_PLATE).position.y - 6), tr("LT_LBL_PLATE"), 19)
		for pair in [[die, _res_die], [spot, _res_plate]]:
			var r: Rect2 = pair[0]
			var left := _residue_left(pair[1])
			var done_pct := clampi(int((1.0 - left) / 0.94 * 100.0), 0, 100)
			var at := Vector2(_w2s(Vector2(626, 0)).x, r.get_center().y)
			if done_pct >= 100:
				o.draw_circle(at, 26, UI.GREEN, true, -1.0, true)
				o.draw_polyline(PackedVector2Array([at + Vector2(-12, 0), at + Vector2(-3, 10), at + Vector2(13, -10)]), Color.WHITE, 6.0, true)
			else:
				_ring_progress(o, at, 26, done_pct / 100.0, UI.GREEN)
				_ctext(o, at, "%d%%" % done_pct, 15, Color.WHITE)
		if _down and _held == "wipe":
			# the alcohol wipe under the finger
			var p := _pos + Vector2(0, -20)
			_rr(o, Rect2(p + Vector2(-46, -34) + Vector2(6, 10), Vector2(92, 68)), 16, Color(0, 0, 0, 0.3))
			_rr(o, Rect2(p + Vector2(-46, -34), Vector2(92, 68)), 16, Color(0.95, 0.97, 1.0, 0.92))
			for i in 4:
				o.draw_line(p + Vector2(-34, -20 + i * 13), p + Vector2(34, -20 + i * 13), Color(0.75, 0.8, 0.9, 0.8), 2.0, true)
			o.draw_circle(p + Vector2(22, -12), 11, Color(0.6, 0.8, 1.0, 0.7))
		elif _residue_left(_res_die) > 0.9 and _residue_left(_res_plate) > 0.9:
			var c := _wr(D_DIE).get_center()
			var x := 70.0 * sin(_t * 4.0)
			_arrow(o, c + Vector2(x - 20, 0), c + Vector2(x + 50, 0), Color(UI.GOLD, 0.9), 9)
	else:
		var d := _wr(D_DIE)
		if _held != "paste" and _sub == "apply":
			_pulse_ring(o, d.get_center(), 46)
		# amount gauge
		var g := Rect2(size.x * 0.5 - 230, _area().end.y - 62, 460, 30)
		_rr(o, g.grow(8), 16, Color(0, 0, 0, 0.6))
		var k := func(v: float) -> float: return g.position.x + g.size.x * v / 1.1
		o.draw_rect(Rect2(k.call(0.45), g.position.y, k.call(0.74) - k.call(0.45), g.size.y), Color(UI.GREEN, 0.75))
		o.draw_rect(Rect2(k.call(0.74), g.position.y, g.end.x - k.call(0.74), g.size.y), Color(UI.DANGER, 0.5))
		if _paste > 0.0:
			_rr(o, Rect2(g.position + Vector2(0, 8), Vector2(maxf(8.0, k.call(_paste) - g.position.x), g.size.y - 16)), 6, Color.WHITE)
		o.draw_line(Vector2(k.call(_paste), g.position.y - 6), Vector2(k.call(_paste), g.end.y + 6), UI.GOLD, 5.0)
		_pill(o, Vector2(size.x * 0.5, g.position.y - 30), tr("LT_LBL_AMOUNT"), 18)
		if _held == "paste":
			_syringe(o, d.get_center() + Vector2(24, -40))


func _syringe(o: CanvasItem, p: Vector2) -> void:
	var up := Vector2(0.62, -0.78).normalized()
	o.draw_line(p, p + up * 46, Color("c3c9d4"), 8.0, true)
	o.draw_line(p + up * 40 + Vector2(5, 8), p + up * 210 + Vector2(5, 8), Color(0, 0, 0, 0.3), 46.0, true)
	o.draw_line(p + up * 40, p + up * 200, Color(0.93, 0.95, 0.99), 44.0, true)
	o.draw_line(p + up * 60, p + up * (180 - 80 * clampf(_paste, 0.0, 1.0)), Color("9aa1ad"), 28.0, true)
	o.draw_line(p + up * 200, p + up * (246 - 30 * clampf(_paste, 0.0, 1.0)), Color("6b7896"), 16.0, true)
	var n := Vector2(-up.y, up.x)
	var top := p + up * (246 - 30 * clampf(_paste, 0.0, 1.0))
	o.draw_line(top - n * 34, top + n * 34, Color("2f8cff"), 14.0, true)


func _over_close(o: CanvasItem) -> void:
	match _sub:
		"put":
			if _held != "cover":
				var r := _wr(Rect2(_cover_off, COVER.size))
				_arrow(o, Vector2(r.get_center().x, r.position.y + 150), Vector2(r.get_center().x, r.position.y + 20 - 10 * sin(_t * 6.0)), UI.GOLD, 12)
		"snap":
			var left := 0
			for c in _clips:
				if c.st == "off":
					left += 1
			if left == _clips.size() - _clips.filter(func(x): return x.st == "broken").size():
				for dir in [-1, 1]:
					var q := _w2s(_seam_at(30.0 * dir))
					var q2 := _w2s(_seam_at(160.0 * dir))
					_arrow(o, q + Vector2(0, -28), q2 + Vector2(0, -28), Color(UI.GOLD, 0.9), 7)
			if _held == "press_clips" and _down:
				o.draw_circle(_pos, 40, Color(1, 1, 1, 0.14))
		"screws":
			if _held == "screw" and _hold_i >= 0:
				var sc: Dictionary = _screws[_hold_i]
				# the template says where the screw under the finger came from
				var on_slot := -1
				for h in _holes.size():
					if (_screws[_hold_i].mat as Vector2).distance_to(_slot_pos(h)) < 4.0 and _holes[h].screw < 0:
						on_slot = h
				if on_slot >= 0:
					_pulse_ring(o, _w2s(_holes[on_slot].p), 30)
				for h2 in _holes.size():
					if _holes[h2].screw < 0 and _pos.distance_to(_w2s(_holes[h2].p)) < 56.0:
						o.draw_arc(_w2s(_holes[h2].p), 34, 0, TAU, 30, Color.WHITE, 3.0, true)
				_ctext(o, _pos + Vector2(56, -96), LEN_NAME[sc.ln], 20, Color.WHITE)
			for i in _screws.size():
				if _screws[i].st == "seated":
					var p := _screw_pos(i)
					if _held == "tighten" and _hold_i == i:
						var long: bool = _screws[i].ln > _holes[_screws[i].hole].ln
						var col := UI.DANGER if long and _prog > 0.55 else UI.GOLD
						_ring_progress(o, p, 52, _prog, col)
						_driver(o, p + Vector2(sin(_t * 60.0) * 3.0 if long and _prog > 0.55 else 0.0, 0), _prog * 14.0)
					else:
						_pulse_ring(o, p, 30)


func _over_boot(o: CanvasItem) -> void:
	if _result:
		return
	var d := _desk_geo()
	var plug: Rect2 = d.plug
	if _sub == "plug":
		var c := plug.get_center() + _plug_off
		if _held != "plug":
			_pulse_ring(o, c, 40)
			_arrow(o, c + Vector2(30, -34), plug.get_center() + Vector2(10, -20), UI.GOLD, 9)
		_rro(o, plug.grow(6), 10, Color(UI.GOLD, 0.7), 3.0)
	elif _sub == "power":
		var pw: Vector2 = d.power
		if _held == "power":
			_ring_progress(o, pw, 50, _prog, UI.ACCENT)
		else:
			_pulse_ring(o, pw, 34)
			_arrow(o, pw + Vector2(-10, -130), pw + Vector2(-2, -50), UI.GOLD, 9)


func _over_finger(o: CanvasItem) -> void:
	if _down and not _result:
		o.draw_circle(_pos, 30, Color(1, 1, 1, 0.12))
	if _held == "screw" and _hold_i >= 0 and _down:
		var p := _pos + Vector2(0, -74)
		o.draw_line(p + Vector2(0, 30), _pos + Vector2(0, -14), Color(0.8, 0.83, 0.9, 0.8), 6.0, true)
		o.draw_circle(p + Vector2(4, 8), 34, Color(0, 0, 0, 0.3))
		o.draw_circle(p, 34, Color(0.09, 0.12, 0.22, 0.95), true, -1.0, true)
		o.draw_arc(p, 34, 0, TAU, 32, UI.GOLD, 3.0, true)
		_screw_side(o, p, _screws[_hold_i].ln, 1.0)


# ---------------------------------------------------------------- result card

func _draw_result(o: CanvasItem) -> void:
	var ok := _mistakes < 3
	var w := minf(640.0, size.x - 40.0)
	var lines := 1 if _notes.is_empty() else mini(_notes.size(), 4)
	var h := 342.0 + lines * 58.0
	var k := clampf((_card_t - 0.9) / 0.35, 0.0, 1.0)
	if k <= 0.0:
		return
	var e := 1.0 - pow(1.0 - k, 3.0)
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y - BAR_H - h - 6 + (1.0 - e) * 260.0, w, h)
	_shadow(o, r, 28, 0.5)
	_rrg(o, r, 28, Color(1, 1, 1, e), Color(0.91, 0.94, 1.0, e))
	var head := Rect2(r.position, Vector2(r.size.x, 74))
	_rr(o, head, 28, Color(UI.GREEN if ok else UI.DANGER, e))
	o.draw_rect(Rect2(head.position + Vector2(0, 40), Vector2(head.size.x, 34)), Color(UI.GREEN if ok else UI.DANGER, e))
	_ctext(o, head.get_center(), tr("SV_RESULT_OK") if ok else tr("SV_RESULT_BAD"), 30, Color(1, 1, 1, e), UI.font_title, w - 40)
	var stars := clampi(3 - _mistakes, 0, 3) if ok else 0
	for i in 3:
		var at := Vector2(r.get_center().x + (i - 1) * 104.0, r.position.y + 132 - (14.0 if i == 1 else 0.0))
		var pop := clampf((_card_t - 1.3 - i * 0.22) / 0.2, 0.0, 1.0)
		_star(o, at, 40.0, Color(0.8, 0.83, 0.9, e))
		if i < stars and pop > 0.0:
			_star(o, at, 42.0 * (1.0 + 0.35 * sin(pop * PI)), Color(UI.GOLD, pop))
	var y := r.position.y + 204.0
	var bad: int = TEMPS[fault][0]
	var good: int = TEMPS[fault][1] if ok else TEMPS[fault][0] - 9
	var n0: int = NOISE[fault][0]
	var n1: int = NOISE[fault][1] if ok else NOISE[fault][0] - 4
	var rows := [[tr("LT_SCR_CPU"), "%d°C" % bad, "%d°C" % good], [tr("LT_SCR_NOISE"), tr("LT_UNIT_DB").format({"n": str(n0)}), tr("LT_UNIT_DB").format({"n": str(n1)})]]
	for row in rows:
		o.draw_string(UI.font_bold, Vector2(r.position.x + 34, y + 8), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, w * 0.34, 22, Color(UI.MUTED, e))
		_ctext(o, Vector2(r.position.x + w * 0.52, y), str(row[1]), 28, Color(UI.DANGER, e), UI.font_title)
		_arrow(o, Vector2(r.position.x + w * 0.64, y), Vector2(r.position.x + w * 0.71, y), Color(UI.MUTED, e), 5)
		_ctext(o, Vector2(r.position.x + w * 0.84, y), str(row[2]), 28, Color(UI.GREEN if ok else UI.WARN, e), UI.font_title)
		y += 46.0
	y += 8.0
	o.draw_line(Vector2(r.position.x + 24, y - 14), Vector2(r.end.x - 24, y - 14), Color(UI.TEXT, 0.12 * e), 2.0)
	var notes: Array = _notes.slice(0, 4) if not _notes.is_empty() else ["LT_NOTE_PERFECT"]
	for n in notes:
		var good_note: bool = n == "LT_NOTE_PERFECT"
		var mark := Vector2(r.position.x + 40, y + 16)
		o.draw_circle(mark, 11, Color(UI.GREEN if good_note else UI.WARN, e), true, -1.0, true)
		_ctext(o, mark + Vector2(0, -1), "✓" if good_note else "!", 17, Color(1, 1, 1, e))
		o.draw_multiline_string(UI.font_bold, Vector2(r.position.x + 62, y + 14), tr(n), HORIZONTAL_ALIGNMENT_LEFT, w - 86, 19, 2, Color(UI.TEXT, e))
		y += 58.0
