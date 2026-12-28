extends "res://scripts/pcb.gd".Bench
## A real soldering bench on a close-up of the part's own board. No fixed steps: the player takes a tool, sets the
## temperature and works; joints keep their own heat, flux, old solder and new solder. "Check" powers the board and
## shows what happens. Modes: caps, smd, conn, bga (they only differ in the part, its pads and the tools on the tray).
## Physics in short: solder melts at 217°. Iron 300-400° works, hotter lifts pads. Hot air 320-380°, kept moving.
## Flux makes solder flow, wick it off faster and lets the part centre itself. BGA needs the bottom heater first.
## Three mistakes ruin the board. Without the "solder"/"bga" skill the hand shakes and the margins are tighter.

const TOOLS := {
	"caps": ["iron", "wire", "flux", "wick", "tweezers", "air"],
	"smd": ["iron", "wire", "flux", "wick", "tweezers", "air"],
	"conn": ["iron", "wire", "flux", "wick", "tweezers", "air", "flip"],
	"bga": ["iron", "wire", "flux", "wick", "tweezers", "air", "heater"]}
const TOOL_ICON := {"iron": "flame", "wire": "cable", "flux": "droplet", "wick": "eraser", "tweezers": "hand", "air": "wind",
	"flip": "refresh-cw", "heater": "thermometer-sun"}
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
	# the part itself is drawn by this minigame, live
	el["hide"] = true


func _joints(ps: Array, r: float) -> void:
	for p in ps:
		_j.append({"p": O + p, "r": r, "old": 0.8, "amt": 0.0, "heat": 25.0, "soft": 0.0, "flux": false, "dull": false, "burn": 0.0})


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
	var row := UI.hbox(8)
	v.add_child(row)
	for t in TOOLS[mode]:
		var id: String = t
		var b := UI.button("", func(): _take(id), UI.CARD2, 84, 26, TOOL_ICON[id])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("tool", id)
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
	var h := _advice()
	if h != _hint:
		_hint = h
		say(tr(h).format({"v": _need}))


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
	_paint_place(o)
	var p := tip()
	var glow := clampf((_temp - 120.0) / 120.0, 0.0, 1.0)
	var here := O + _part + Vector2(5.0 * sin(_t * 40.0) * _wob, 0)
	var lift := 1.08 if _part.length() > 40.0 else 1.0
	if _on_board:
		_paint_part(o, here, lift, 0, false, _need, glow)
	elif _placed:
		_paint_part(o, here + (Vector2(16, -11) * _skew if _shape != "cap" else Vector2.ZERO), lift, _placed_rot, true, _placed_txt, glow, 0.13 * _skew if _shape != "cap" else 0.0)
	if _shape in ["cap", "fuse", "fet"] and (_on_board or _placed) and _part.length() < 40.0:
		for x in _j:
			_paint_joint(o, x)
	_paint_tray(o)
	var hint := _hint
	if tips() and not _down:
		_paint_tips(o, hint)
	if _held:
		t_tweezers(o, here, minf(_hsize.x, 120.0))
	if not _down:
		return
	match _tool:
		"iron", "wire":
			if _act >= 0:
				smoke(o, p)
				var x: Dictionary = _j[_act]
				gauge(o, Vector2(278, -250), 300, float(x.heat) / 480.0, 300.0 / 480.0, 400.0 / 480.0, "%d°" % int(x.heat), 410.0 / 480.0)
				if _tool == "wire" and _shape != "chip":
					o.draw_line(x.p + Vector2(-10, 4), x.p + Vector2(-170, -150), Color(0.8, 0.82, 0.86), 8)
					gauge(o, Vector2(-318, -250), 300, float(x.amt) / 1.4, 0.55 / 1.4, 1.0 / 1.4, "%d%%" % int(float(x.amt) * 125.0), 1.25 / 1.4)
			t_iron(o, p)
		"flux":
			t_pen(o, p, UI.GOLD)
		"wick":
			t_braid(o, p)
		"air":
			if _spot > 0.05:
				o.draw_circle(p, 70, Color(1.0, 0.12, 0.02, 0.5 * _spot))
			t_air(o, p)
			if _temp > 150.0:
				smoke(o, O)
	if _tool == "air" or _temp > 60.0:
		gauge(o, Vector2(278, -250), 300, _temp / 300.0, MELT / 300.0, 262.0 / 300.0, "%d°" % int(_temp), 268.0 / 300.0)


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


## Bare footprint under the part: silkscreen, pads, leftovers of solder.
func _paint_place(o: Control) -> void:
	var green: Color = _board.pcb_col
	var h := _hsize + Vector2(24, 24)
	rr(o, Rect2(O - h - (Vector2(60, 0) if _shape in ["cap", "fuse"] else Vector2.ZERO), h * 2 + (Vector2(120, 0) if _shape in ["cap", "fuse"] else Vector2.ZERO)), green.darkened(0.12), 14)
	var silk: Color = Color(0.94, 0.94, 0.9, 0.85)
	match _shape:
		"cap":
			o.draw_arc(O, _hsize.x + 6, 0, TAU, 48, silk, 4)
			# the filled half marks the minus side
			for k in 7:
				var x := 20.0 + k * 12.0
				var y := sqrt(maxf(0.0, 95.0 * 95.0 - x * x))
				o.draw_line(O + Vector2(x, -y), O + Vector2(x, y), Color(silk, 0.5), 5)
			txt(o, O + Vector2(-128, -72), "+", 50, silk)
			txt(o, O + Vector2(128, -72), "–", 50, silk)
		"chip", "conn":
			o.draw_rect(Rect2(O - _hsize - Vector2(8, 8), _hsize * 2 + Vector2(16, 16)), silk, false, 4)
			if _shape == "chip":
				var c := O - _hsize - Vector2(16, 16)
				o.draw_colored_polygon(PackedVector2Array([c, c + Vector2(34, 0), c + Vector2(0, 34)]), silk)
		_:
			txt(o, O + Vector2(0, -_hsize.y - 78), ("Q3  " if _shape == "fet" else "F1  ") + _need, 28, silk)
	if (_on_board or _placed) and _shape in ["chip", "conn"] and _part.length() < 40.0:
		if _j[0].flux:
			rr(o, Rect2(O - _hsize - Vector2(14, 14), _hsize * 2 + Vector2(28, 28)), Color(0.95, 0.72, 0.25, 0.4), 14)
		return
	for j in _j:
		joint(o, j.p, j.r, j.old, 0.9 if j.soft > 0.0 else 0.2, clampf((float(j.heat) - 60.0) / 300.0, 0.0, 1.0))
		if j.flux:
			o.draw_circle(j.p, float(j.r) * 1.2, Color(0.95, 0.72, 0.25, 0.22))
		if j.amt > 0.0 and not _placed:
			o.draw_circle(j.p, float(j.r) * 0.75, Color(0.6, 0.62, 0.66))
			o.draw_circle(j.p - Vector2(6, 6), float(j.r) * 0.25, Color(0.8, 0.82, 0.85))


func _paint_joint(o: Control, j: Dictionary) -> void:
	var heat := clampf((float(j.heat) - 60.0) / 300.0, 0.0, 1.0)
	var shine := 1.0 if j.soft > 0.0 else (0.12 if j.dull or _on_board else 0.7)
	joint(o, j.p, j.r, maxf(j.old, j.amt), shine, heat)
	if j.flux:
		o.draw_circle(j.p, float(j.r) * 1.25, Color(0.95, 0.72, 0.25, 0.18))
	# the lead of the part runs into the joint
	if _shape == "cap":
		var dir: float = -signf(j.p.x)
		o.draw_line(j.p + Vector2(dir * 40, 0), j.p, Color(0.8, 0.82, 0.86), 13)


func _paint_part(o: Control, c: Vector2, z: float, rot: int, fresh: bool, label: String, glow := 0.0, tilt := 0.0) -> void:
	var tf := Transform2D(rot * PI * 0.5 + tilt, Vector2(_k, _k) * z, 0.0, _c + c * _k)
	o.draw_set_transform_matrix(tf)
	var h := _hsize
	if _shape == "cap":
		o.draw_circle(Vector2(6, 9), h.x, Color(0, 0, 0, 0.4))
	else:
		rr(o, Rect2(-h + Vector2(6, 9), h * 2), Color(0, 0, 0, 0.4), 10)
	match _shape:
		"cap":
			o.draw_circle(Vector2.ZERO, h.x, Color("23262c") if fresh else Color("2b3654"))
			# stripe on the minus side
			o.draw_arc(Vector2.ZERO, h.x * 0.91, -0.5, 0.5, 14, Color(0.9, 0.92, 0.95), h.x * 0.17)
			o.draw_circle(Vector2.ZERO, h.x * 0.8, Color(0.6, 0.62, 0.66))
			o.draw_circle(Vector2(-3, -3), h.x * 0.76, Color(0.74, 0.76, 0.8))
			var cross := Color(0.42, 0.44, 0.48)
			if not fresh:
				o.draw_circle(Vector2(-2, -2), h.x * 0.6, Color(0.83, 0.85, 0.88))
				o.draw_circle(Vector2(-18, -22), h.x * 0.3, Color(1, 1, 1, 0.4))
				if _setup_args[3] != "":
					for k in 9:
						o.draw_circle(Vector2.from_angle(k * 0.7) * (24.0 + (k % 3) * 13.0), 13 - k % 4, Color(0.45, 0.28, 0.1, 0.85))
					cross = Color(0.16, 0.1, 0.05)
			for v in [Vector2(1, 0), Vector2(0, 1)]:
				o.draw_line(-v * h.x * 0.52, v * h.x * 0.52, cross, 5 if fresh else 9)
			if rot != 2:
				txt(o, Vector2(0, 46), label, 17, UI.INK)
		"fuse":
			rr(o, Rect2(-h, h * 2), Color(0.93, 0.92, 0.86) if fresh else Color(0.5, 0.44, 0.38), 8)
			rr(o, Rect2(-h, Vector2(44, h.y * 2)), Color(0.8, 0.82, 0.85), 8)
			rr(o, Rect2(Vector2(h.x - 44, -h.y), Vector2(44, h.y * 2)), Color(0.8, 0.82, 0.85), 8)
			if not fresh:
				o.draw_circle(Vector2(6, 0), 30, Color(0.08, 0.06, 0.05, 0.85))
			else:
				txt(o, Vector2.ZERO, label, 26, UI.INK)
		"fet":
			rr(o, Rect2(-h.x * 0.8, -h.y - 26, h.x * 1.6, 44), Color(0.78, 0.8, 0.83), 6)
			for x in [-42.0, 42.0]:
				rr(o, Rect2(x - 11, h.y - 6, 22, 34), Color(0.78, 0.8, 0.83), 4)
			rr(o, Rect2(-h, h * 2), Color("202428"), 8)
			rr(o, Rect2(-h + Vector2(6, 6), Vector2(h.x * 2 - 12, 18)), Color(1, 1, 1, 0.08), 6)
			if fresh or _setup_args[3] == "":
				txt(o, Vector2.ZERO, label, 25, Color(0.8, 0.83, 0.86))
			else:
				o.draw_circle(Vector2(4, 6), 36, Color(0.3, 0.25, 0.2))
				o.draw_circle(Vector2(4, 6), 22, Color(0.02, 0.02, 0.02))
				o.draw_polyline(PackedVector2Array([Vector2(-50, -40), Vector2(-14, -12), Vector2(4, 6), Vector2(20, 34), Vector2(48, 52)]), Color(0.02, 0.02, 0.02), 6)
		"conn":
			rr(o, Rect2(-34, -h.y - 24, 68, 34), Color("2a2f34"), 6)
			rr(o, Rect2(-h, h * 2), Color("15181b") if fresh else Color("33241a"), 10)
			for k in 8:
				var p := Vector2(-126 + (k % 4) * 84, -34 + (k / 4) * 68)
				var cooked: bool = not fresh and k % 4 >= 2
				rr(o, Rect2(p - Vector2(30, 25), Vector2(60, 50)), Color(0.02, 0.02, 0.02), 8, Color(0.3, 0.32, 0.35), 3)
				rr(o, Rect2(p - Vector2(13, 13), Vector2(26, 26)), Color(0.28, 0.16, 0.08) if cooked else COPPER, 4)
			if not fresh:
				for k in 6:
					o.draw_circle(Vector2(66 + k * 11, 10 + (k % 3) * 16), 40 - k * 3, Color(0.36, 0.18, 0.05, 0.4))
		"chip":
			rr(o, Rect2(-h, h * 2), Color("1b1e21"), 6)
			rr(o, Rect2(-h + Vector2(5, 5), h * 2 - Vector2(10, 10)), Color("272b2f"), 5)
			o.draw_circle(-h + Vector2(22, 22), 9, Color(0.95, 0.95, 0.92))
			txt(o, Vector2(0, -10), label if label != "" else "D8BZC", 30, Color(0.75, 0.78, 0.8))
			txt(o, Vector2(0, 28), "GDDR6", 20, Color(0.6, 0.63, 0.66))
	if glow > 0.0 and _shape != "cap":
		rr(o, Rect2(-h, h * 2), Color(1.0, 0.4, 0.1, 0.3 * glow), 8)
	o.draw_set_transform(_c, 0.0, Vector2(_k, _k))


func _paint_tray(o: Control) -> void:
	rr(o, Rect2(-335, TRAY - 105, 670, 210), Color(UI.DARK, 0.55), 22)
	var z: float = minf(0.72, 90.0 / _hsize.x) if _tray.size() > 1 else 0.85
	for i in _tray.size():
		var d: Dictionary = _tray[i]
		if i != _drag_i:
			_paint_part(o, d.p + Vector2(0, -18), z, d.rot, true, d.txt)
			pill(o, d.home + Vector2(0, 74), d.txt, 21)
	if _drag_i >= 0:
		var h: Dictionary = _tray[_drag_i]
		_paint_part(o, h.p, 1.05, h.rot, true, h.txt)
		t_tweezers(o, h.p, minf(_hsize.x, 120.0))


## The solder side of the board with the connector's pins.
func _paint_back(o: Control) -> void:
	rr(o, Rect2(-320, O.y - 250, 640, 500), Color("16201d"), 24, Color(0.35, 0.45, 0.4), 3)
	for k in 6:
		o.draw_line(Vector2(-300, O.y - 215 + k * 86), Vector2(300, O.y - 215 + k * 86), Color(1, 1, 1, 0.05), 14)
	for br in _bridges:
		if float(br.s) > 0.05:
			var a: Vector2 = _pins[int(br.i)].p
			o.draw_line(a, a + Vector2(110, 0), Color(0.86, 0.88, 0.92), 44.0 * float(br.s))
			o.draw_line(a + Vector2(20, -8), a + Vector2(90, -8), Color(1, 1, 1, 0.6), 6)
	for p in _pins:
		joint(o, p.p, 36, p.a, 0.75 if p.flux else 0.3)
		if p.flux:
			o.draw_circle(p.p, 46, Color(0.95, 0.72, 0.25, 0.18))
		if _placed:
			o.draw_circle(p.p, 9, COPPER.darkened(0.3))
	if _hint == "RP_ROW":
		for row in 2:
			if _pins.slice(row * 4, row * 4 + 4).any(func(x): return x.a < 0.5):
				show_drag(o, _pins[row * 4].p - Vector2(50, 0), _pins[row * 4 + 3].p + Vector2(50, 0))
				break
	elif not _bridges.is_empty():
		var at := _bridge_pos(_bridges[0])
		show_drag(o, at + Vector2(0, -60), at + Vector2(0, 60))
	if not _down:
		return
	var q := tip()
	match _tool:
		"iron", "wire":
			smoke(o, q)
			t_iron(o, q)
		"wick": t_braid(o, q)
		"flux": t_pen(o, q, UI.GOLD)
		"air": t_air(o, q)
