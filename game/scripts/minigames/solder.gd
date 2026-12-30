extends "res://scripts/pcb.gd".Bench
## A real soldering bench on a close-up of the part's own board. No fixed steps: the player takes a tool, sets the
## temperature and works; joints keep their own heat, flux, old solder and new solder. "Check" powers the board and
## shows what happens. Modes: caps, smd, conn, bga (they only differ in the part, its pads and the tools on the tray).
## Physics in short: solder melts at 217°. Iron 300-400° works, hotter lifts pads. Hot air 320-380°, kept moving.
## Flux makes solder flow, wick it off faster and lets the part centre itself. BGA needs the bottom heater first.
## Three mistakes ruin the board. Without the "solder"/"bga" skill the hand shakes and the margins are tighter.

const TOOLS := {
	"caps": ["iron", "wire", "flux", "wick", "pump", "tweezers", "air"],
	"smd": ["iron", "wire", "flux", "wick", "tweezers", "air"],
	"conn": ["iron", "wire", "flux", "wick", "pump", "tweezers", "air", "flip"],
	"bga": ["iron", "wire", "flux", "wick", "tweezers", "air", "heater"]}
const TOOL_ICON := {"iron": "flame", "wire": "cable", "flux": "droplet", "wick": "eraser", "tweezers": "hand", "air": "wind",
	"pump": "wind", "flip": "refresh-cw", "heater": "thermometer-sun"}
const O := Vector2(0, -70)
const TRAY := 310.0
const MELT := 217.0
## Capacitors: what the old one says, then [text, error key] of the three on the tray ("" = suitable).
const CAPS_MB := [
	["1000 µF 6.3 V", [["1000 µF 6.3 V", ""], ["1000 µF 4 V", "RP_E_VOLT"], ["220 µF 6.3 V", "RP_E_CAP"]]],
	["820 µF 6.3 V", [["820 µF 10 V", ""], ["820 µF 2.5 V", "RP_E_VOLT"], ["100 µF 16 V", "RP_E_CAP"]]],
	["470 µF 16 V", [["470 µF 25 V", ""], ["470 µF 6.3 V", "RP_E_VOLT"], ["47 µF 16 V", "RP_E_CAP"]]]]
const CAPS_PSU := [
	["2200 µF 16 V", [["2200 µF 16 V", ""], ["2200 µF 10 V", "RP_E_VOLT"], ["220 µF 16 V", "RP_E_CAP"]]],
	["1000 µF 16 V", [["1000 µF 25 V", ""], ["1000 µF 6.3 V", "RP_E_VOLT"], ["47 µF 16 V", "RP_E_CAP"]]]]
const CAPS_HV := [["330 µF 400 V", [["330 µF 420 V", ""], ["330 µF 200 V", "RP_E_VOLT"], ["33 µF 400 V", "RP_E_CAP"]]]]

var _shape := "cap"          # cap | fuse | fet | conn | chip
var _hsize := Vector2(95, 95) # half size of the part
var _need := ""
var _j: Array = []           # joints {p, r, old, amt, heat, soft, flux, dull, burn}
var _on_board := true        # the old part is still there
var _placed := false         # a new part is there
var _placed_txt := ""
var _placed_err := ""        # why it is wrong; the player finds out when the power goes on
var _part := Vector2.ZERO    # offset of the part held by the tweezers
var _held := false
var _tray: Array = []        # {home, p, txt, err, rot}
var _rot_step := 0
var _drag_i := -1
var _dist := 0.0             # finger travel since the press (short = a tap)
var _skew := 0.0             # 1 = freshly dropped, 0 = centred by the solder
var _tool := "tweezers"
var _deg := {"iron": 260, "air": 260}
var _temp := 25.0            # the part under hot air
var _base := 25.0            # the board on the bottom heater
var _heater := false
var _spot := 0.0             # hot spot under a nozzle that stands still
var _burnt := 0.0
var _moved := 0.0
var _speed := 0.0
var _act := -1               # joint under the iron
var _pins: Array = []        # solder side of the connector {p, a, flux}
var _bridges: Array = []     # {i, s}
var _back := false           # looking at the solder side
var _refl := false           # the part has been through a melt since the last change
var _wob := 0.0
var _pop := 0.0              # flash of a short or a blown capacitor
var _temp_l: Label
var _tool_l: Label
var _hint := ""
var _look: SolderLook        # the microscope picture
var _look_b: SolderLook      # the solder side of the connector
var _smoke: ColorRect
var _fume := 0.0
var _fume_at := Vector2.ZERO
var _hang := 1.0             # the tool in the air: 0 on the board, 1 gone
var _hang_at := Vector2.ZERO
var _hang_tool := ""
var _kick := 0.0             # the sucker's recoil
var _before := {}            # the state for the "before" picture


func _setup() -> void:
	if not TOOLS.has(mode):
		mode = "caps"
	steps = ["work"]
	_bottom = 226.0
	skill("bga" if mode == "bga" else "solder")
	var f := Game.fault_of(inst) if not inst.is_empty() else ""
	var cat := str((Data.parts.get(str(inst.get("id", "")), {}) as Dictionary).get("cat", ""))
	var el := {}
	match mode:
		"caps":
			if cat != "psu":
				cat = "mb"
			el = use_board(cat, "cap_swollen", "cap", "%s_caps" % cat, 1.0)
			_board.set_meta("focus", 95.0 / (float(el.size.x) * 0.5))
			var sets: Array = CAPS_MB if cat == "mb" else (CAPS_HV if float(el.size.x) > 100.0 else CAPS_PSU)
			var s: Array = sets[_rng.randi() % sets.size()]
			_need = s[0]
			_make_tray(s[1], 2)
			_joints([Vector2(-128, 0), Vector2(128, 0)], 40)
		"smd":
			var fet: bool = f == "psu_short"
			_shape = "fet" if fet else "fuse"
			el = use_board("psu", "mosfet_burnt" if fet else "fuse_blown", "mosfet" if fet else "fuse", "psu_short" if fet else "psu_fuse", 4.3 if fet else 3.1)
			_hsize = Vector2(62, 70) if fet else Vector2(122, 36)
			_need = (["20N60", "8N80", "12N65"] if fet else ["T6.3A", "T5A", "T8A"])[_rng.randi() % 3]
			var opts := [[_need, ""], ["7805" if fet else "T2A", "RP_E_PART"], ["2N60" if fet else "T16A", "RP_E_PART"]]
			_make_tray(opts, 0)
			_joints([Vector2(0, -92), Vector2(-42, 92), Vector2(42, 92)] if fet else [Vector2(-120, 0), Vector2(120, 0)], 34 if fet else 38)
		"conn":
			_shape = "conn"
			el = use_board("gpu", "conn_melted", "power", "gpu_conn", 3.4)
			_hsize = Vector2(166, 72)
			_make_tray([["8-PIN", ""]], 2)
			var ps := []
			for k in 8:
				ps.append(Vector2(-126 + (k % 4) * 84, -36 + (k / 4) * 72))
			_joints(ps, 24)
			for k in 8:
				_pins.append({"p": O + Vector2(-165 + (k % 4) * 110, -65 + (k / 4) * 130), "a": 0.0, "flux": false})
		"bga":
			_shape = "chip"
			el = use_board("gpu", "vram_balls", "vram", "gpu_vram", 3.4)
			_hsize = Vector2(108, 90)
			_make_tray([["D8BZC", ""]], 1)
			var ps := []
			for k in 12:
				ps.append(Vector2(-78 + (k % 4) * 52, -52 + (k / 4) * 52))
			_joints(ps, 17)
	el["hide"] = true
	# the part's flat board stays only for its geometry; the player looks through the microscope
	_board.visible = false
	_look = SolderLook.new()
	_look.bg = {"cap": "bg_caps", "fuse": "bg_fuse", "fet": "bg_fet", "conn": "bg_conn", "chip": "bg_bga"}[_shape]
	_clip.add_child(_look)
	if _shape == "conn":
		_look_b = SolderLook.new()
		_look_b.bg = "bg_back"
		_look_b.shape = "pins"
		_clip.add_child(_look_b)
	_smoke = SolderLook.smoke_node(_cv)
	_before = _state()


func _layout() -> void:
	super()
	# tools stay inside the picture
	_cv.position = _area.position
	_cv.size = _area.size
	_cv.clip_contents = true
	for l in [_look, _look_b]:
		if l != null:
			l.place(_c - _area.position, _k, Rect2(Vector2.ZERO, _area.size))
	_sync()


## Everything the picture needs, as a copy.
func _state() -> Dictionary:
	return {"joints": _j.duplicate(true), "part": _part_now(), "shape": _shape, "bg": _look.bg}


func _part_name(fresh: bool) -> String:
	var n: String = {"cap": "p_cap", "fuse": "p_fuse", "fet": "p_fet", "conn": "p_conn", "chip": "p_chip"}[_shape]
	if fresh:
		return n
	if _shape == "chip":
		return n
	# a job from the shelf (practice) has no real fault, the old part looks just old
	return n + "_bad" if _shape != "cap" or str(_setup_args[3]) != "" else n + "_old"


func _part_now() -> Dictionary:
	if not _on_board and not _placed:
		return {}
	var glow := clampf((_temp - 120.0) / 120.0, 0.0, 1.0) * (0.0 if _shape == "cap" else 0.55)
	var sk := _skew if _placed and _shape != "cap" else 0.0
	return {"name": _part_name(_placed), "label": _placed_txt if _placed else (_need if _shape != "chip" else "D8BZC"),
		"at": _part + Vector2(5.0 * sin(_t * 40.0) * _wob, 0) + Vector2(16, -11) * sk, "rot": _placed_rot if _placed else 0,
		"tilt": 0.13 * sk, "z": 1.08 if _part.length() > 40.0 else 1.0, "up": 1.0 if _part.length() > 40.0 else 0.0, "glow": glow}


func _sync() -> void:
	_look.visible = not _back
	if not _back:
		_look.joints = _j
		_look.shape = _shape
		_look.part = _part_now()
		_look.warm = clampf((_base - 40.0) / 130.0, 0.0, 1.0)
		_look.clock = _t
		_look.sync()
	if _look_b != null:
		_look_b.visible = _back
		if _back:
			var a := []
			for x in _pins:
				a.append({"p": x.p, "r": 37.0, "amt": x.a, "flux": x.flux, "dull": not x.flux, "soft": 1.0 if _down and x.p.distance_to(tip()) < 45.0 and _tool in ["iron", "wire"] else 0.0, "tin": x.a > 0.02})
			_look_b.joints = a
			_look_b.bridges = _bridges.map(func(z): return {"p": _bridge_pos(z), "s": z.s})
			_look_b.clock = _t
			_look_b.sync()


func _view(title: String, bad: bool, burnt: bool) -> Control:
	var v := UI.vbox(6)
	var clip := Control.new()
	clip.clip_contents = true
	clip.custom_minimum_size = Vector2(270, 220)
	v.add_child(clip)
	var st: Dictionary = _before if bad else _state()
	var l := SolderLook.new()
	l.bg = st.bg
	l.shape = st.shape
	l.joints = st.joints
	l.part = st.part
	for x in l.joints:
		x.soft = 0.0
		x.heat = 25.0
		if burnt:
			x["char"] = 1.0
	clip.add_child(l)
	var k := 270.0 / 440.0
	l.place(Vector2(135, 110) - SolderLook.O * k, k, Rect2(0, 0, 270, 220))
	var t := UI.label(title, 19, UI.MUTED)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	return v


func _joints(ps: Array, r: float) -> void:
	for p in ps:
		_j.append({"p": O + p, "r": r, "old": 0.8, "amt": 0.0, "heat": 25.0, "soft": 0.0, "flux": false, "dull": false, "burn": 0.0, "char": 0.0})


func _make_tray(opts: Array, rot_step: int) -> void:
	var a := opts.duplicate()
	a.shuffle()
	for i in a.size():
		var home := Vector2((i - (a.size() - 1) * 0.5) * 225.0, TRAY)
		var rot := 0
		if rot_step == 2:
			rot = 2 * (_rng.randi() % 2)
		elif rot_step == 1:
			rot = 1 + _rng.randi() % 3
		_tray.append({"home": home, "p": home, "txt": a[i][0], "err": a[i][1], "rot": rot})
	_rot_step = rot_step


func _enter(_s: String) -> void:
	_bar.visible = true
	var v := UI.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tools.add_child(v)
	var top := UI.hbox(8)
	v.add_child(top)
	_tool_l = UI.label("", 20, UI.TEXT, false, UI.font_bold)
	_tool_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_l.clip_text = true
	top.add_child(_tool_l)
	top.add_child(UI.icon_button("chevron-down", func(): _dial(-20), UI.CARD2, 72))
	_temp_l = UI.label("", 26, UI.WARN, false, UI.font_bold)
	_temp_l.custom_minimum_size.x = 76
	_temp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_temp_l)
	top.add_child(UI.icon_button("chevron-up", func(): _dial(20), UI.CARD2, 72))
	top.add_child(UI.button(tr("RP_CHECK"), _check, UI.GREEN, 72, 22, "zap"))
	var row := UI.hbox(8 if TOOLS[mode].size() < 8 else 4)
	v.add_child(row)
	for t in TOOLS[mode]:
		var id: String = t
		var b := UI.button("", func(): _take(id), UI.CARD2, 84, 26, TOOL_ICON[id])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("tool", id)
		if ResourceLoader.exists("res://art/solder/i_%s.webp" % id):
			b.icon = load("res://art/solder/i_%s.webp" % id)
			b.add_theme_constant_override("icon_max_width", 62 if TOOLS[mode].size() < 8 else 44)
		row.add_child(b)
	_take("tweezers")


func _take(id: String) -> void:
	if _finished:
		return
	if id == "flip":
		_back = not _back
		Sfx.play("whoosh")
	elif id == "heater":
		_heater = not _heater
		Sfx.play_pitch("click", 0.7)
	else:
		_tool = id
	for b in _tools.find_children("*", "Button", true, false):
		if b.has_meta("tool"):
			var m: String = b.get_meta("tool")
			UI.color_button(b, UI.ACCENT if m == _tool or (m == "heater" and _heater) or (m == "flip" and _back) else UI.CARD2)
			if m not in ["heater", "flip"]:
				for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
					b.add_theme_color_override(c, Color.WHITE)
	_dial(0)


func _dial(d: int) -> void:
	var k := "air" if _tool == "air" else "iron"
	_deg[k] = clampi(int(_deg[k]) + d, 200, 460)
	var hot := _tool in ["air", "iron", "wire", "wick"]
	_temp_l.text = "%d°" % int(_deg[k]) if hot else "–"
	_tool_l.text = tr("RP_T_" + _tool.to_upper())


# ---------------------------------------------------------------- input

func _near_joint(p: Vector2, r := 60.0) -> int:
	var best := r
	var at := -1
	for i in _j.size():
		var d: float = p.distance_to(_j[i].p)
		if d < best:
			best = d
			at = i
	return at


func _press(p: Vector2) -> void:
	_dist = 0.0
	_held = false
	_drag_i = -1
	if _tool == "pump":
		_suck(p)
		return
	if _tool != "tweezers" or _back:
		return
	for i in _tray.size():
		if p.distance_to(_tray[i].p) < 105.0:
			_drag_i = i
			Sfx.play_pitch("click", 1.2)
			return
	if (_on_board or _placed) and p.distance_to(O) < 180.0:
		_held = true
		Sfx.play_pitch("click", 0.8)


## The solder sucker takes a molten joint in one pop; it does nothing to a cold one.
func _suck(p: Vector2) -> void:
	_kick = 1.0
	Sfx.play_pitch("pop", 0.7)
	Sfx.vibrate(35)
	if _back:
		for z in _bridges:
			if p.distance_to(_bridge_pos(z)) < 60.0:
				z.s = 0.0
				burst(_bridge_pos(z))
		_bridges = _bridges.filter(func(z): return z.s > 0.1)
		return
	if (_on_board or _placed) and _shape in ["chip", "conn"]:
		return
	var i := _near_joint(p, 62.0)
	if i < 0 or maxf(_j[i].old, _j[i].amt) < 0.05:
		return
	var x: Dictionary = _j[i]
	if x.soft <= 0.0:
		warn("RP_E_PUMP", false)
		return
	x.old = 0.0 if x.old < 0.4 or x.flux else 0.12
	x.amt = 0.0
	x.dull = false
	x.soft = 0.0
	burst(x.p)


func _drag(a: Vector2, b: Vector2) -> void:
	var d := a.distance_to(b)
	_moved += d
	_dist += d
	if _held:
		var want := b - _q0
		if _free():
			_part = want.limit_length(330.0)
		else:
			# the solder holds: the part gives only a little, a hard pull tears the pads
			_part = want * 0.08
			_wob = 0.5
			if want.length() > (260.0 if _skilled else 200.0):
				_held = false
				_part = Vector2.ZERO
				warn("RP_E_TORN")
	elif _drag_i >= 0:
		_tray[_drag_i].p = b + Vector2(0, -50)
	elif _tool == "wick" and not _back:
		_wick(a, b, d * 0.004)
	elif _back and _tool in ["wire", "wick", "flux"]:
		_pin_work(a, b, d)


func _release(_p: Vector2) -> void:
	if _drag_i >= 0:
		var t: Dictionary = _tray[_drag_i]
		if _dist < 24.0 and _rot_step > 0:
			t.rot = (int(t.rot) + _rot_step) % 4
			Sfx.play_pitch("click", 1.4)
			t.p = t.home
		else:
			_drop(t)
	elif _held:
		if _part.length() > 140.0:
			var was_old := _on_board
			_on_board = false
			_placed = false
			_refl = false
			for x in _j:
				# what stays on the pads after lifting
				x.old = clampf(maxf(float(x.old), float(x.amt)), 0.0, 1.0)
				x.amt = 0.0
			for x in _pins:
				x.a = 0.0
			_bridges.clear()
			burst(O)
			Sfx.play("pop" if was_old else "flip")
			Sfx.vibrate(25)
	_part = Vector2.ZERO
	_held = false
	_drag_i = -1


func _free() -> bool:
	if _placed and not _refl and _j.all(func(x): return x.amt < 0.1 or _shape == "fuse" or _shape == "fet") and _pins.all(func(x): return x.a < 0.2):
		return true
	if _placed and _pins.any(func(x): return x.a >= 0.2):
		return _j.all(func(x): return x.soft > 0.0)
	return _j.all(func(x): return x.soft > 0.0 or maxf(x.old, x.amt) < 0.13)


func _drop(d: Dictionary) -> void:
	var near: bool = d.p.distance_to(O) < 130.0
	d.p = d.home
	if not near:
		return
	if _on_board or _placed:
		warn("RP_E_BUSY", false)
		return
	if _shape != "cap" and _j.any(func(x): return x.old > 0.2):
		warn("RP_E_LUMPS", false)
		return
	var err: String = d.err
	if err == "" and int(d.rot) != 0:
		err = {"cap": "RP_E_POL", "conn": "RP_E_LATCH"}.get(_shape, "RP_E_KEY")
	if err != "" and tips():
		# with hints on somebody looks over the shoulder
		warn(err, false)
		return
	_placed = true
	_placed_txt = d.txt
	_placed_err = err
	_placed_rot = int(d.rot)
	_refl = false
	_skew = 1.0
	Sfx.play("snap")
	Sfx.vibrate(20)


var _placed_rot := 0


# ---------------------------------------------------------------- frame

func _tick(d: float) -> void:
	_speed = lerpf(_speed, _moved / maxf(d, 0.001), minf(1.0, d * 6.0))
	_moved = 0.0
	_wob = maxf(0.0, _wob - d * 1.5)
	_pop = maxf(0.0, _pop - d * 1.4)
	_base = clampf(_base + (24.0 if _heater else -10.0) * d, 25.0, 165.0)
	_act = -1
	var p := tip()
	if _down and not _back:
		match _tool:
			"iron", "wire":
				_act = _near_joint(p, 62.0)
				if _act >= 0:
					_iron(_j[_act], d)
			"wick":
				_wick(p, p, d * 0.55)
			"flux":
				for x in _j:
					if not x.flux and p.distance_to(x.p) < maxf(60.0, float(x.r) + 30.0):
						x.flux = true
						Sfx.play_pitch("hiss", 1.6)
						Sfx.vibrate(10)
	elif _down and _back:
		_pin_work(p, p, d * 45.0)
	for i in _j.size():
		var x: Dictionary = _j[i]
		x.soft = maxf(0.0, float(x.soft) - d)
		if i != _act:
			x.heat = maxf(_base, float(x.heat) - d * 90.0)
			x.burn = maxf(0.0, float(x.burn) - d * 0.05)
	_air(p, d)
	_fx(p, d)
	_sync()
	var h := _advice()
	if h != _hint:
		_hint = h
		say(tr(h).format({"v": _need}))


## Smoke, and the tool that is put away when the finger leaves.
func _fx(p: Vector2, d: float) -> void:
	_kick = maxf(0.0, _kick - d * 5.0)
	if _down and _tool != "tweezers":
		_hang = maxf(0.0, _hang - d * 9.0)
		_hang_at = p
		_hang_tool = _tool
	else:
		_hang = minf(1.0, _hang + d * 3.2)
	var want := 0.0
	if _down and _act >= 0:
		var x: Dictionary = _j[_act]
		want = clampf((float(x.heat) - 130.0) / 180.0, 0.0, 1.0) * (1.0 if x.flux or _tool == "wire" else 0.45)
		_fume_at = x.p
	elif _down and _back and _tool in ["wire", "iron", "wick"]:
		want = 0.7
		_fume_at = p
	elif _down and _tool == "wick" and _near_joint(p, 80.0) >= 0:
		want = 0.8
		_fume_at = p
	elif _temp > 150.0 and not _back:
		want = clampf((_temp - 150.0) / 80.0, 0.0, 0.9) * (1.0 if _j.any(func(x): return x.flux) else 0.35)
		_fume_at = O + Vector2(0, -_hsize.y * 0.4)
	_fume = move_toward(_fume, want, d * (1.6 if want > _fume else 0.7))
	_smoke.visible = _fume > 0.01
	var big := 1.5 if _tool == "air" or _temp > 150.0 else 1.0
	var sz := Vector2(300 * big, 430)
	_smoke.position = _c - _cv.position + (_fume_at - Vector2(sz.x * 0.5, sz.y - 8)) * _k
	_smoke.size = sz * _k
	var m: ShaderMaterial = _smoke.material
	m.set_shader_parameter("amount", _fume)
	m.set_shader_parameter("clock", _t)
	m.set_shader_parameter("wide", 0.03 if big == 1.0 else 0.2)


func _buzz(d: float, snd: String, pitch: float) -> void:
	if int(_t * 5.0) != int((_t - d) * 5.0):
		Sfx.play_pitch(snd, pitch)


func _soft_time() -> float:
	return 8.0 if _skilled else 5.0


func _iron(x: Dictionary, d: float) -> void:
	var goal := float(_deg.iron)
	x.heat = minf(goal, float(x.heat) + maxf(0.0, goal + 60.0 - float(x.heat)) * d * 1.5)
	_buzz(d, "hiss", 1.0)
	if goal > (400.0 if _skilled else 380.0) and x.heat > 390.0:
		x.burn += d
	elif x.heat > 320.0:
		x.burn += d * 0.14      # even a good temperature does not like a minute on one pad
	if x.burn > 1.1:
		x.burn = 0.0
		x["char"] = minf(1.0, float(x.char) + 0.55)
		x.heat = 25.0
		_down = false
		warn("RP_E_BURN")
		return
	if x.heat < MELT + 25.0:
		return
	if maxf(x.old, x.amt) > 0.1:
		if x.soft <= 0.0:
			Sfx.play_pitch("coin", 0.8)
			Sfx.vibrate(15)
		x.soft = _soft_time()
	if _tool != "wire" or _shape == "chip":
		return
	x.amt = float(x.amt) + d * (0.42 if x.flux else 0.26)
	if not x.flux or x.heat < 280.0:
		x.dull = true
	if x.amt > 1.35:
		x.amt = 0.0
		x.old = 0.8
		_down = false
		warn("RP_E_BLOB")


func _wick(a: Vector2, b: Vector2, amount: float) -> void:
	if (_on_board or _placed) and _shape in ["chip", "conn"]:
		return
	var hit := false
	for x in _j:
		if seg_dist(x.p, a, b) < maxf(52.0, float(x.r) + 20.0) and maxf(x.old, x.amt) > 0.0:
			hit = true
			if int(_deg.iron) < 300:
				continue
			var k := amount * (1.5 if x.flux else 0.6)
			x.old = maxf(0.0, float(x.old) - k)
			x.amt = maxf(0.0, float(x.amt) - k)
			x.dull = false
			if x.old < 0.1:
				x.old = 0.0
			if int(_deg.iron) > 420:
				x.burn += amount * 1.6
				if x.burn > 1.1:
					x.burn = 0.0
					x["char"] = minf(1.0, float(x.char) + 0.55)
					warn("RP_E_BURN")
	if hit:
		_buzz(0.016, "hiss", 1.4)
		if int(_deg.iron) < 300 and _msg_t <= 0.0:
			warn("RP_E_COLDTIP", false)


func _air(p: Vector2, d: float) -> void:
	var on: bool = _down and _tool == "air" and not _back and p.distance_to(O) < 200.0
	if on:
		var goal := float(_deg.air) * 0.7
		_temp = maxf(_temp, _base)
		_temp += (goal - _temp) * d / (2.4 if _base < 100.0 else 1.7)
		_buzz(d, "whoosh", 0.7)
		_spot = clampf(_spot + (d * (0.45 if _skilled else 0.7) if _speed < 40.0 else -d * 1.5), 0.0, 1.0)
		if _spot >= 1.0:
			_spot = 0.0
			_down = false
			warn("RP_E_SPOT")
			return
	else:
		_temp = maxf(_base, _temp - d * 22.0)
		_spot = maxf(0.0, _spot - d)
	if on and _temp > (272.0 if _skilled else 262.0):
		_burnt += d
		if _burnt > 1.2:
			_burnt = 0.0
			_temp = 150.0
			_down = false
			warn("RP_E_HOT")
			return
	else:
		_burnt = maxf(0.0, _burnt - d)
	if on and mode == "bga" and _temp > 200.0 and _base < 120.0:
		_temp = 120.0
		_down = false
		warn("RP_E_WARP")
		return
	if on and _shape == "cap" and _placed and _temp > 190.0:
		_temp = 60.0
		_blow("RP_E_CAPHOT")
		return
	if _temp >= MELT:
		var newly := false
		for x in _j:
			if x.soft <= 0.0:
				newly = true
			x.soft = _soft_time() * 0.6
		if newly:
			Sfx.play("coin")
			Sfx.vibrate(30)
		if _placed and not _refl and (_shape == "chip" or _shape != "conn" and _j.all(func(x): return x.amt >= 0.3)):
			_refl = true
			if _shape == "chip":
				for x in _j:
					x.amt = 0.8
		elif _on_board and _shape == "chip" and _j.all(func(x): return x.flux):
			_refl = true
		if _refl and _j.all(func(x): return x.flux):
			_skew = maxf(0.0, _skew - d * 5.0)


## Solder side of the connector: iron + wire along the pins, braid for bridges.
func _pin_work(a: Vector2, b: Vector2, d: float) -> void:
	if not _placed:
		return
	if _tool == "flux":
		for x in _pins:
			if not x.flux and seg_dist(x.p, a, b) < 62.0:
				x.flux = true
				Sfx.play_pitch("hiss", 1.6)
	elif _tool == "wire":
		if int(_deg.iron) < 300:
			if _msg_t <= 0.0:
				warn("RP_E_COLDTIP", false)
			return
		for i in _pins.size():
			var x: Dictionary = _pins[i]
			if seg_dist(x.p, a, b) < 42.0:
				x.a = minf(2.0, float(x.a) + d * 0.012)
				_buzz(0.016, "hiss", 1.2)
				# without flux solder drags along and sticks two pins together
				if x.a > (1.75 if x.flux else 1.2) and i % 4 < 3 and not _bridges.any(func(z): return z.i == i):
					_bridges.append({"i": i, "s": 1.0})
					x.a = 0.9
					Sfx.play("bad")
	elif _tool == "wick" and int(_deg.iron) >= 300:
		for z in _bridges:
			if seg_dist(_bridge_pos(z), a, b) < 60.0:
				z.s = maxf(0.0, float(z.s) - d * 0.008)
				_buzz(0.016, "hiss", 1.4)
		_bridges = _bridges.filter(func(z): return z.s > 0.1)


func _bridge_pos(b: Dictionary) -> Vector2:
	return _pins[int(b.i)].p + Vector2(55, 0)


# ---------------------------------------------------------------- power on

## The new part blows and leaves the board; the place has to be cleaned again.
func _blow(key: String) -> void:
	_placed = false
	_refl = false
	_pop = 1.0
	_down = false
	for x in _j:
		x.old = 0.6
		x.amt = 0.0
		x.flux = false
	for x in _pins:
		x.a = 0.0
	_bridges.clear()
	Sfx.play("power")
	warn(key)


func _good(x: Dictionary) -> bool:
	return x.amt >= 0.5


func _check() -> void:
	if _finished or step() != "work":
		return
	_down = false
	if _temp > 130.0:
		warn("RP_E_COOL", false)
	elif not _on_board and not _placed:
		warn("RP_E_EMPTY", false)
	elif _on_board:
		if _refl and mode == "bga":
			_loss += 1.0          # reflowing the old chip helps, but not for long
			_notes.append("RP_N_REFLOW")
			finish(true)
		else:
			warn("RP_E_SAME", false)
	elif not _bridges.is_empty():
		_pop = 1.0
		_loss += 0.3
		warn("RP_E_SHORT")
	elif not _joined():
		_loss += 0.2
		warn("RP_E_LOOSE", false)
	elif _placed_err != "":
		_blow(_placed_err)
	else:
		if _shape in ["cap"]:
			for x in _j:
				_loss += (0.3 if x.dull else 0.0) + (0.2 if x.amt > 1.05 else 0.0)
		if _notes.is_empty() and _loss >= 0.5:
			_notes.append("RP_N_DULL")
		finish(true)


func _joined() -> bool:
	match _shape:
		"cap": return _j.all(_good)
		"conn": return _pins.all(func(x): return x.a >= 0.5)
	# reflowed; without flux the part never centred itself
	return _refl and _skew < 0.4


## The next sensible action, as an i18n key (shown only with hints).
func _advice() -> String:
	if _on_board:
		if _free():
			return "RP_PULL"
		if _shape == "cap":
			return "RP_MELT"
		if _j.any(func(x): return not x.flux):
			return "RP_FLUX"
		if mode == "bga" and _base < 125.0:
			return "RP_PREHEAT"
		return "RP_AIR_OFF"
	if not _placed:
		if _j.any(func(x): return x.old > 0.13):
			return "RP_WICK"
		if _j.any(func(x): return not x.flux):
			return "RP_FLUX"
		if _shape in ["fuse", "fet"] and _j.any(func(x): return x.amt < 0.3):
			return "RP_PASTE"
		return {"cap": "RP_PICK_CAP", "conn": "RP_PICK_CONN", "chip": "RP_PICK_CHIP"}.get(_shape, "RP_PICK_PART")
	if _joined():
		return "RP_DO_CHECK" if _bridges.is_empty() else "RP_BRIDGE"
	match _shape:
		"cap": return "RP_SOLDER"
		"conn": return "RP_ROW" if _back else "RP_TURN"
	return "RP_PREHEAT" if mode == "bga" and _base < 125.0 else "RP_AIR_ON"


# ---------------------------------------------------------------- drawing

func _paint(o: Control) -> void:
	if _back:
		_paint_back(o)
	else:
		_paint_top(o)
	if _pop > 0.0:
		o.draw_circle(O, 260.0 * (1.2 - _pop), Color(1.0, 0.9, 0.6, _pop * 0.8))


func _paint_top(o: Control) -> void:
	var p := tip()
	_paint_tray(o)
	if tips() and not _down:
		_paint_tips(o, _hint)
	if _held:
		var gap := {"cap": 96.0, "fuse": 60.0, "fet": 66.0, "conn": 100.0, "chip": 112.0}
		SolderLook.tweezers(o, O + _part, gap[_shape], 0.8 if _part.length() > 40.0 else 0.0)
	_paint_tool(o)
	if _down and _act >= 0:
		var x: Dictionary = _j[_act]
		gauge(o, Vector2(278, -250), 300, float(x.heat) / 480.0, 300.0 / 480.0, 400.0 / 480.0, "%d°" % int(x.heat), 410.0 / 480.0)
		if _tool == "wire" and _shape != "chip":
			gauge(o, Vector2(-318, -250), 300, float(x.amt) / 1.4, 0.55 / 1.4, 1.0 / 1.4, "%d%%" % int(float(x.amt) * 125.0), 1.25 / 1.4)
	elif _tool == "air" and (_down or _temp > 60.0) or _temp > 60.0 and not (_down and _tool in ["iron", "wire"]):
		gauge(o, Vector2(278, -250), 300, _temp / 300.0, MELT / 300.0, 262.0 / 300.0, "%d°" % int(_temp), 268.0 / 300.0)


## The tool in the hand; when the finger lifts it rises and fades.
func _paint_tool(o: Control) -> void:
	if _hang >= 1.0:
		return
	var a := 1.0 - _hang
	var p := _hang_at + Vector2(70, -90) * _hang * _hang
	match _hang_tool:
		"iron", "wire":
			if _hang_tool == "wire" and _shape != "chip":
				var w := p
				if _act >= 0:
					w = _j[_act].p + Vector2(-14, -8)
				# the wire creeps into the joint
				SolderLook.tool(o, "t_wire", w + Vector2(-0.8, -0.6) * (10.0 * (1.0 - fmod(_t * 1.6, 1.0)) if _down else 60.0 * _hang), _hang, a)
			SolderLook.tool(o, "t_iron", p, _hang, a)
		"flux": SolderLook.tool(o, "t_pen", p, _hang, a)
		"wick": SolderLook.tool(o, "t_braid", p, _hang, a)
		"pump": SolderLook.tool(o, "t_pump", p + Vector2(10, -13) * _kick, _hang, a)
		"air":
			if _down:
				if _spot > 0.05:
					o.draw_circle(p, 70, Color(1.0, 0.12, 0.02, 0.5 * _spot))
				for k in 3:
					var f := fmod(_t * 1.8 + k * 0.333, 1.0)
					o.draw_arc(p, 14 + f * 78, 0, TAU, 32, Color(1.0, 0.62, 0.35, 0.32 * (1.0 - f)), 5.0 * (1.0 - f) + 1.0, true)
			SolderLook.tool(o, "t_air", p, 0.8 + _hang, a)


func _paint_tips(o: Control, hint: String) -> void:
	match hint:
		"RP_PULL": show_drag(o, O, O + Vector2(-190, 230))
		"RP_MELT", "RP_SOLDER":
			for x in _j:
				if (hint == "RP_MELT" and x.soft <= 0.0) or (hint == "RP_SOLDER" and x.amt < 0.5):
					show_tap(o, x.p, 58)
					break
		"RP_FLUX", "RP_PASTE":
			for x in _j:
				if (hint == "RP_FLUX" and not x.flux) or (hint == "RP_PASTE" and x.amt < 0.3):
					show_tap(o, x.p, 42)
					break
		"RP_WICK":
			for x in _j:
				if x.old > 0.13:
					show_drag(o, x.p - Vector2(50, 0), x.p + Vector2(50, 0))
					break
		"RP_AIR_OFF", "RP_AIR_ON": show_circle(o, O, maxf(_hsize.x, _hsize.y) * 0.75)
		"RP_PICK_CAP", "RP_PICK_PART", "RP_PICK_CONN", "RP_PICK_CHIP": ring(o, O, maxf(_hsize.x, _hsize.y) + 24.0)


## New parts wait in an antistatic tray.
func _paint_tray(o: Control) -> void:
	if _placed and _drag_i < 0:
		return
	rr(o, Rect2(-335, TRAY - 105, 670, 210), Color(0.055, 0.065, 0.07, 0.93), 26, Color(0.30, 0.34, 0.36), 2)
	var n := _tray.size()
	var z: float = ({"cap": 0.6, "fet": 0.66}[_shape] if _shape in ["cap", "fet"] else minf(0.8, 92.0 / _hsize.x)) if n > 1 else 0.95
	for i in n:
		var d: Dictionary = _tray[i]
		var w := 210.0 if n > 1 else 420.0
		rr(o, Rect2(d.home.x - w * 0.5, TRAY - 94, w, 188), Color(0.10, 0.118, 0.125), 18, Color(0.02, 0.025, 0.03), 3)
		if i != _drag_i:
			_tray_part(o, d, d.p + Vector2(0, -18), z, 0.0)
			pill(o, d.home + Vector2(0, 74), d.txt, 21)
	if _drag_i >= 0:
		var h: Dictionary = _tray[_drag_i]
		_tray_part(o, h, h.p, 1.05, 1.0)
		SolderLook.tweezers(o, h.p, {"cap": 96.0, "fuse": 60.0, "fet": 66.0, "conn": 100.0, "chip": 112.0}[_shape], 0.8)


func _tray_part(o: Control, d: Dictionary, at: Vector2, z: float, up: float) -> void:
	SolderLook.draw_part(o, {"name": _part_name(true), "label": d.txt, "at": at, "rot": d.rot, "z": z, "up": up, "home": false}, _c - _cv.position, _k)
	o.draw_set_transform(_c - _cv.position, 0.0, Vector2(_k, _k))


## The solder side of the board with the connector's pins.
func _paint_back(o: Control) -> void:
	if _placed:
		for p in _pins:
			if p.a < 1.0:
				rr(o, Rect2(p.p - Vector2(9, 9), Vector2(18, 18)), COPPER.lightened(0.15), 4, Color(0.25, 0.17, 0.06), 2)
	if _hint == "RP_ROW":
		for row in 2:
			if _pins.slice(row * 4, row * 4 + 4).any(func(x): return x.a < 0.5):
				show_drag(o, _pins[row * 4].p - Vector2(50, 0), _pins[row * 4 + 3].p + Vector2(50, 0))
				break
	elif not _bridges.is_empty():
		var at := _bridge_pos(_bridges[0])
		show_drag(o, at + Vector2(0, -60), at + Vector2(0, 60))
	_paint_tool(o)
