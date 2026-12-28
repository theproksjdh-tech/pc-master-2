extends "res://scripts/pcb.gd".Bench
## Small service jobs, each a few tactile steps (20-40 s):
## fan: sticker → rotor out → brush → oil drop → rotor back → flick test
## contacts: eraser → alcohol swab → seat the stick, notch to key
## pins: put every bent pin back into its ring → check with a card
## battery: clip → old cell out → right cell, plus up → press
## cmos: plug out → jumper 2-3 → drain → jumper 1-2 → plug in
## flash: clip on the chip, red wire to pin 1 → voltage → read a backup → write

const PLAN := {
	"fan": ["sticker", "rotor", "brush", "oil", "back", "spin"],
	"contacts": ["erase", "wipe", "seat"],
	"pins": ["bend", "card"],
	"battery": ["clip", "out", "pick", "press"],
	"cmos": ["unplug", "jump", "drain", "jback", "plug"],
	"flash": ["fclip", "volt", "read", "write"]}
const FC := Vector2(0, -40)       # fan hub
const SOCK := Vector2(0, -90)     # battery socket / flash chip
const JP := [Vector2(-90, -40), Vector2(0, -40), Vector2(90, -40)]
const FP := Vector2(0, 170)       # the wrong header next to the jumper
const PLUG_IN := Vector2(-190, -270)

var _held := false
var _off := Vector2.ZERO      # offset of the dragged thing
var _v := 0.0                 # progress of a hold or rub
var _v2 := 0.0
var _items: Array = []        # stains, dirt, bent pins, tray items
var _i := -1
var _ang := 0.0
var _spin := 0.0
var _rot := 0
var _jump := 0                # 0 = pins 1-2, 1 = pins 2-3
var _flip := false
var _need := "3.3"
var _placed := false
var _fx := false


func _setup() -> void:
	if not PLAN.has(mode):
		mode = "contacts"
	steps = PLAN[mode]
	var cat := str((Data.parts.get(str(inst.get("id", "")), {}) as Dictionary).get("cat", ""))
	match mode:
		"fan":
			if not cat in ["psu", "gpu", "cool"]:
				cat = "cool"
			use_board(cat, "fan_hair", "fan", cat + "_fan", 1.0)
			_board.visible = false
			for k in 9:
				_items.append({"p": FC + Vector2.from_angle(k * TAU / 9.0) * _rng.randf_range(20, 95), "a": 1.0})
		"contacts":
			use_board("ram", "contacts_oxid", "fingers", "ram_contacts", 1.0)
			_board.visible = false
			for k in 14:
				_items.append({"p": Vector2(-280 + k * 43 + _rng.randf_range(-8, 8), -40 + _rng.randf_range(-70, 70)), "a": 1.0, "r": _rng.randf_range(16, 27)})
			_flip = _rng.randf() < 0.6
		"pins":
			if not cat in ["mb", "cpu"]:
				cat = "cpu"
			use_board(cat, "pins_bent", "pins", cat + "_pins", 1.0)
			_board.visible = false
			var cells := []
			while cells.size() < 4:
				var c := Vector2i(_rng.randi_range(0, 5), _rng.randi_range(0, 5))
				if not cells.has(c):
					cells.append(c)
			for c in cells:
				_items.append({"c": c, "o": Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(34, 46), "ok": false})
		"battery":
			var bat := use_board("mb", "battery_old", "battery", "mb_battery", 3.6)
			bat["hide"] = true
			for d in [["CR2032", ""], ["CR2025", "RP_E_BATT"], ["LR44", "RP_E_BATT"]]:
				_items.append({"txt": d[0], "err": d[1]})
			_items.shuffle()
			for k in 3:
				_items[k]["home"] = Vector2((k - 1) * 220.0, 290)
				_items[k]["p"] = _items[k].home
			_flip = _rng.randf() < 0.6
		"cmos":
			use_board("mb", "", "battery", "", 2.2)
			_board.modulate = Color(0.45, 0.45, 0.45)
			_eli = -1 if _eli < 0 else _eli
		"flash":
			var el := use_board("gpu", "", "chip", "", 4.0)
			el["hide"] = true
			_need = "1.8" if _rng.randf() < 0.4 else "3.3"
			_rot = 2 if _rng.randf() < 0.6 else 0


func _origin() -> Vector2:
	return SOCK if mode in ["battery", "flash"] else (Vector2(-230, 240) if mode == "cmos" else Vector2(0, -70))


func _enter(s: String) -> void:
	_held = false
	_off = Vector2.ZERO
	_v = 0.0
	_v2 = 0.0
	_i = -1
	match s:
		"brush":
			for d in _items:
				d.a = 1.0
			say(tr("RP_BRUSH"))
		"seat":
			tool_button(tr("CS_ROTATE"), func():
				_flip = not _flip
				Sfx.play_pitch("click", 1.3), "rotate-ccw")
			say(tr("RP_SEAT"))
		"pick":
			tool_button(tr("RP_FLIP"), func():
				_flip = not _flip
				Sfx.play_pitch("click", 1.3), "refresh-cw")
			say(tr("RP_PICK"))
		"fclip":
			tool_button(tr("CS_ROTATE"), func():
				_rot = (_rot + 2) % 4
				Sfx.play_pitch("click", 1.3), "rotate-ccw")
			say(tr("RP_FCLIP"))
		"volt":
			for v in ["1.8", "3.3", "5.0"]:
				var vv: String = v
				tool_button(v + " V", func(): _volt(vv))
			say(tr("RP_VOLT").format({"v": _need}))
		"out":
			say(tr("RP_OUT").format({"v": "2.%d" % _rng.randi_range(0, 4)}))
		_:
			say(tr("RP_" + s.to_upper()))


func _volt(v: String) -> void:
	if step() != "volt":
		return
	if v == _need:
		next(SOCK)
	else:
		warn("RP_E_HIGHV" if float(v) > float(_need) else "RP_E_LOWV")


func _pin_at(c: Vector2i) -> Vector2:
	return Vector2(-225 + c.x * 90, -285 + c.y * 90)


## Things that are simply pulled from one place to another: [from, to, how far is enough].
func _path(s: String) -> Array:
	match s:
		"sticker": return [FC, FC + Vector2(210, 260), 130.0]
		"rotor": return [FC, FC + Vector2(0, -230), 150.0]
		"back": return [FC + Vector2(0, 330), FC, 230.0]
		"out": return [SOCK, SOCK + Vector2(-190, 330), 170.0]
		"unplug": return [PLUG_IN, PLUG_IN + Vector2(230, 0), 130.0]
		"plug": return [PLUG_IN + Vector2(230, 0), PLUG_IN, 150.0]
		"jump": return [(JP[0] + JP[1]) * 0.5, (JP[1] + JP[2]) * 0.5, -1.0]
		"jback": return [(JP[1] + JP[2]) * 0.5, (JP[0] + JP[1]) * 0.5, -1.0]
		"seat": return [Vector2(0, -150), Vector2(0, 60), 150.0]
		"fclip": return [Vector2(0, 260), SOCK, -1.0]
	return []


# ---------------------------------------------------------------- input

func _press(p: Vector2) -> void:
	var s := step()
	var path := _path(s)
	if not path.is_empty():
		_held = p.distance_to(path[0]) < (320.0 if s == "seat" else (210.0 if s in ["rotor", "back"] else 130.0))
		if _held:
			Sfx.play_pitch("click", 0.9)
		return
	match s:
		"bend":
			_i = -1
			var best := 85.0
			for k in _items.size():
				var tip: Vector2 = _pin_at(_items[k].c) + _items[k].o
				if not _items[k].ok and p.distance_to(tip) < best:
					best = p.distance_to(tip)
					_i = k
			if _i >= 0:
				_off = _items[_i].o
		"pick":
			for k in _items.size():
				if p.distance_to(_items[k].p) < 110.0:
					_i = k
		"oil", "clip", "press", "drain", "read", "write":
			_held = p.distance_to(_hold_at(s)) < 150.0


func _hold_at(s: String) -> Vector2:
	match s:
		"oil": return FC
		"clip": return SOCK + Vector2(150, 0)
		"drain": return Vector2(230, 300)
	return SOCK


func _drag(a: Vector2, b: Vector2) -> void:
	var d := a.distance_to(b)
	match step():
		"brush":
			for x in _items:
				if seg_dist(x.p, a, b) < 65.0:
					x.a = maxf(0.0, float(x.a) - d * 0.006)
			_sweep()
		"erase":
			# along the contacts the eraser bites, across them it only smears
			var g := (0.0085 if absf(b.y - a.y) > absf(b.x - a.x) else 0.0035) * d
			for x in _items:
				if seg_dist(x.p, a, b) < 62.0:
					x.a = maxf(0.0, float(x.a) - g)
			_sweep()
		"wipe":
			if absf(b.y + 40.0) < 190.0:
				_v = minf(1.0, _v + absf(b.x - a.x) / 560.0)
				if _v >= 0.95:
					next(Vector2(0, -40))
		"card":
			_v = maxf(_v, clampf((b.x + 270.0) / 540.0, 0.0, 1.0)) if absf(b.x - (_v * 540.0 - 270.0)) < 190.0 else _v
			if _v >= 0.95:
				next(Vector2(0, -60))
		"bend":
			if _i >= 0:
				var o: Vector2 = _off + (b - _q0) * 0.75
				_items[_i].o = o
				if o.length() > 88.0:
					_items[_i].o = o.normalized() * 40.0
					_i = -1
					warn("RP_E_PIN")
		"pick":
			if _i >= 0:
				_items[_i].p = b + Vector2(0, -40)
		"spin":
			var fa := a - FC
			var fb := b - FC
			if fb.length() > 30.0 and fb.length() < 330.0:
				var da := wrapf(fb.angle() - fa.angle(), -PI, PI)
				_ang += da
				_spin = clampf(_spin + da * 2.2, -26.0, 26.0)


func _sweep() -> void:
	if int(_t * 6.0) != int(_v2 * 6.0):
		_v2 = _t
		Sfx.play_pitch("flip", _rng.randf_range(0.9, 1.3))
	# nearly clean is clean
	var left := 0
	for x in _items:
		if x.a > 0.15:
			left += 1
	if left <= 1:
		for x in _items:
			x.a = 0.0
		next(Vector2(0, -40))


func _release(p: Vector2) -> void:
	var s := step()
	var path := _path(s)
	if not path.is_empty():
		if _held:
			_drop(s, path, p)
		_held = false
		return
	match s:
		"bend":
			if _i >= 0:
				var it: Dictionary = _items[_i]
				if it.o.length() < 17.0:
					it.o = Vector2.ZERO
					it.ok = true
					burst(_pin_at(it.c))
					Sfx.play("coin")
					Sfx.vibrate(20)
					if _items.all(func(x): return x.ok):
						next()
			_i = -1
		"pick":
			if _i >= 0:
				var b: Dictionary = _items[_i]
				var near: bool = b.p.distance_to(SOCK) < 130.0
				b.p = b.home
				if near:
					if b.err != "":
						warn(b.err)
					elif _flip:
						warn("RP_E_PLUS")
					else:
						_placed = true
						next(SOCK)
			_i = -1
		"oil":
			if _held and _v > 0.1:
				if _v < 0.4:
					warn("RP_OIL_MORE", false)
				elif _v <= 0.8:
					next(FC)
	_held = false


func _drop(s: String, path: Array, p: Vector2) -> void:
	var from: Vector2 = path[0]
	var to: Vector2 = path[1]
	var need: float = path[2]
	var at := from + (p - _q0)
	if need > 0.0:
		# enough movement in the right direction counts, no exact aiming
		if (p - _q0).dot((to - from).normalized()) < need:
			return
		if s == "seat" and _flip:
			warn("RP_E_NOTCH")
			return
	else:
		if s in ["jump", "jback"] and at.distance_to(FP) < 75.0:
			warn("RP_E_JUMP")
			return
		if at.distance_to(to) > (120.0 if s == "fclip" else 62.0):
			return
		if s == "fclip" and _rot != 0:
			warn("RP_E_WIRE")
			return
	if s == "jump":
		_jump = 1
	elif s == "jback":
		_jump = 0
	next(to)


# ---------------------------------------------------------------- frame

func _tick(d: float) -> void:
	var s := step()
	if _held and _down:
		match s:
			"oil":
				_v += d * 0.45
				if _v > 1.0:
					_v = 0.0
					_held = false
					_loss += 0.3
					warn("RP_E_OIL")
			"clip", "press":
				_v += d * 1.7
			"drain":
				_v += d * 0.5
			"read":
				_v += d * 0.45
			"write":
				_v += d * 0.28
		if s in ["read", "write", "drain"] and int(_t * 8.0) != int((_t - d) * 8.0):
			Sfx.play_pitch("click", 1.6 if s != "drain" else 0.6)
		if _v >= 1.0 and s in ["clip", "press", "drain", "read", "write"]:
			next(_hold_at(s))
	if s == "spin":
		_ang += _spin * d
		if absf(_spin) > 11.0:
			_v += d
			if _v > 0.8:
				next(FC)
		_spin = move_toward(_spin, 0.0, d * 3.0)
	elif s == "done" and mode == "fan":
		_ang += 20.0 * d


func _pull(s: String) -> Vector2:
	return _q - _q0 if _held and step() == s else Vector2.ZERO


# ---------------------------------------------------------------- drawing

func _paint(o: Control) -> void:
	match mode:
		"fan": _paint_fan(o)
		"contacts": _paint_ram(o)
		"pins": _paint_pins(o)
		"battery": _paint_battery(o)
		"cmos": _paint_cmos(o)
		"flash": _paint_flash(o)
	if _held or _finished:
		return
	var s := step()
	var path := _path(s)
	if not path.is_empty():
		show_drag(o, path[0], path[1])
	elif s in ["clip", "press", "drain", "read", "write", "oil"]:
		show_tap(o, _hold_at(s), 62)


func _paint_fan(o: Control) -> void:
	var s := step()
	rr(o, Rect2(FC - Vector2(300, 300), Vector2(600, 600)), Color("2b3136"), 40)
	for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		o.draw_circle(FC + v * 262, 17, Color("121618"))
	o.draw_circle(FC, 282, Color("0e1113"))
	for k in 4:
		o.draw_line(FC, FC + Vector2.from_angle(k * TAU / 4.0 + 0.4) * 284, Color("20262a"), 24)
	# stator with copper coils, seen when the rotor is out
	o.draw_circle(FC, 96, Color("1a1f22"))
	for k in 4:
		var c := FC + Vector2.from_angle(k * TAU / 4.0) * 58
		o.draw_circle(c, 30, Color(0.62, 0.36, 0.16))
		o.draw_circle(c, 20, Color(0.8, 0.5, 0.25))
	o.draw_circle(FC, 24, Color("0b0d0e"))
	o.draw_circle(FC, 14, Color(0.75, 0.55, 0.25) if _si > 3 else Color(0.5, 0.52, 0.55))
	if s == "brush":
		for x in _items:
			if x.a > 0.0:
				for k in 3:
					o.draw_circle(x.p + Vector2.from_angle(k * 2.1) * 13.0, 23 - k * 4, Color(0.62, 0.58, 0.5, 0.8 * float(x.a)))
				o.draw_arc(x.p, 30, k_seed(x.p), k_seed(x.p) + 3.6, 14, Color(0.3, 0.22, 0.14, float(x.a)), 4)
		if _down:
			o.draw_line(_q, _q + Vector2(60, -70), Color(0.9, 0.85, 0.7), 34)
			o.draw_line(_q + Vector2(56, -66), _q + Vector2(170, -200), Color("b8803f"), 26)
		else:
			show_circle(o, FC, 80)
	elif s == "oil":
		if _held:
			t_pen(o, FC + Vector2(0, -46), UI.GOLD)
			o.draw_circle(FC, 12 + _v * 34, Color(0.95, 0.75, 0.2, 0.85))
			o.draw_circle(FC - Vector2(6, 8), 5, Color(1, 1, 1, 0.8))
		gauge(o, Vector2(280, -190), 300, _v, 0.4, 0.8, "")
	if s in ["brush", "oil"]:
		return
	var c2 := FC
	if s == "rotor":
		c2 += Vector2(0, minf(0.0, _pull(s).y))
	elif s == "back":
		c2 += Vector2(0, 330) + _pull(s)
	_blades(o, c2, 262.0 if s != "back" else 215.0)
	if s in ["sticker", "spin", "done"]:
		var st := FC + (_pull(s) if s == "sticker" else Vector2.ZERO)
		o.draw_circle(st, 66, Color(0.92, 0.93, 0.9))
		txt(o, st + Vector2(0, -12), "DC 12V", 24, UI.INK)
		txt(o, st + Vector2(0, 18), "0.25A", 20, Color(0.3, 0.33, 0.35))
	if s == "spin":
		if not _down:
			show_circle(o, FC, 180)
		ring_gauge(o, FC, 100, absf(_spin) / 11.0)
		pill(o, FC + Vector2(0, 335), "%d rpm" % int(absf(_spin) * 62.0), 28)


func k_seed(p: Vector2) -> float:
	return p.x * 0.13 + p.y * 0.07


func _blades(o: Control, c: Vector2, r: float) -> void:
	var blur := clampf(absf(_spin) / 20.0, 0.0, 0.7)
	for k in 9:
		var a := _ang + k * TAU / 9.0
		var pts := PackedVector2Array()
		for i in 5:
			pts.append(c + Vector2.from_angle(a + i * 0.12) * lerpf(76, r, i / 4.0))
		for i in 5:
			pts.append(c + Vector2.from_angle(a + 0.4 + (4 - i) * 0.12) * lerpf(76, r, (4 - i) / 4.0))
		o.draw_colored_polygon(pts, Color(0.3, 0.35, 0.38, 1.0 - blur))
		o.draw_line(pts[0], pts[4], Color(1, 1, 1, 0.12), 3)
	if blur > 0.0:
		o.draw_circle(c, r, Color(0.3, 0.35, 0.38, blur * 0.6))
	o.draw_circle(c, 90, Color("3a4248"))
	o.draw_circle(c, 80, Color("2a3136"))


func _paint_ram(o: Control) -> void:
	var s := step()
	var c := Vector2.ZERO
	if s == "seat":
		c = Vector2(0, -150 + clampf(_pull(s).y, -40.0, 190.0))
		# slot: the key sits right of the middle, as on the stick
		rr(o, Rect2(-330, 170, 660, 96), Color("121517"), 12, Color("3c464c"), 4)
		rr(o, Rect2(-300, 196, 600, 34), Color("050607"), 6)
		rr(o, Rect2(48, 186, 26, 54), Color("3c464c"), 4)
		for x in [-336.0, 312.0]:
			rr(o, Rect2(x, 130, 26, 90), Color(0.9, 0.92, 0.9), 6)
		o.draw_set_transform(_c + c * _k, 0.0, Vector2(-_k if _flip else _k, _k))
	rr(o, Rect2(-320, -330, 640, 440), Color("17402c"), 10)
	for k in 4:
		rr(o, Rect2(-290 + k * 150, -300, 122, 130), Color("1c2023"), 6)
		rr(o, Rect2(-286 + k * 150, -296, 114, 26), Color(1, 1, 1, 0.05), 4)
	for k in 22:
		if k == 12:
			continue
		var x := -309.0 + k * 28.0
		rr(o, Rect2(x, -125, 21, 228), Color(0.86, 0.68, 0.28), 4)
		o.draw_line(Vector2(x + 5, -118), Vector2(x + 5, 96), Color(1, 0.9, 0.58, 0.75 if _si > 0 else 0.3), 4)
	# the notch between the two groups of contacts
	rr(o, Rect2(30, 30, 24, 84), Color("1f2a2e"), 6)
	if s == "seat":
		o.draw_set_transform(_c, 0.0, Vector2(_k, _k))
		var nx := c.x + (-42.0 if _flip else 42.0)
		o.draw_line(Vector2(nx, c.y + 118), Vector2(nx, 180), UI.GOLD if _flip else UI.GREEN, 5)
		return
	if s == "erase":
		for x in _items:
			var a: float = x.a
			if a > 0.0:
				o.draw_circle(x.p, x.r, Color(0.2, 0.25, 0.15, 0.85 * a))
				o.draw_circle(x.p + Vector2(9, 13), float(x.r) * 0.6, Color(0.12, 0.14, 0.09, 0.8 * a))
		if _down:
			o.draw_set_transform(_c + _q * _k, 0.3, Vector2(_k, _k))
			rr(o, Rect2(-34, -52, 68, 104), Color("e8747c"), 14)
			rr(o, Rect2(-34, -120, 68, 80), Color("4a6fb5"), 6)
			o.draw_set_transform(_c, 0.0, Vector2(_k, _k))
		else:
			for x in _items:
				if x.a > 0.15:
					show_drag(o, Vector2(x.p.x, -115), Vector2(x.p.x, 95))
					break
	elif s == "wipe":
		o.draw_rect(Rect2(-320, -125, 640 * _v, 228), Color(0.7, 0.9, 1.0, 0.22))
		for k in 16:
			if k / 16.0 > _v:
				o.draw_line(Vector2(-300 + k * 38, -20 + (k * 37) % 100), Vector2(-290 + k * 38, -14 + (k * 37) % 100), Color("e8747c"), 6)
		if _down:
			o.draw_circle(_q, 42, Color(0.96, 0.97, 0.96))
			o.draw_line(_q + Vector2(20, -24), _q + Vector2(150, -190), Color("4f8fd0"), 16)
		else:
			show_drag(o, Vector2(-280, -20), Vector2(280, -20))


func _paint_pins(o: Control) -> void:
	var s := step()
	o.draw_circle(Vector2(0, -60), 345, Color("0b0e10"))
	o.draw_circle(Vector2(0, -60), 330, Color("1d5138"))
	for y in 6:
		for x in 6:
			var p := _pin_at(Vector2i(x, y))
			o.draw_circle(p + Vector2(5, 7), 19, Color(0, 0, 0, 0.35))
			o.draw_circle(p, 20, Color(0.55, 0.42, 0.18))
			var bent := -1
			for k in _items.size():
				if _items[k].c == Vector2i(x, y):
					bent = k
			if bent < 0 or _items[bent].ok:
				o.draw_circle(p, 15, Color(0.95, 0.78, 0.38))
				o.draw_circle(p - Vector2(5, 5), 5, Color(1, 0.96, 0.8))
	# bent ones last, so no neighbour covers them
	var first := true
	for k in _items.size():
		var it: Dictionary = _items[k]
		if it.ok:
			continue
		var b := _pin_at(it.c)
		var tip: Vector2 = b + it.o
		o.draw_line(b + Vector2(6, 9), tip + Vector2(9, 13), Color(0, 0, 0, 0.4), 24)
		o.draw_line(b, tip, Color(0.88, 0.68, 0.3), 24)
		o.draw_circle(tip, 16, Color(1, 0.88, 0.5))
		o.draw_circle(tip - Vector2(5, 5), 5, Color.WHITE)
		ring(o, b, 30)
		if k == _i:
			t_tweezers(o, tip, 18)
		elif first and _i < 0 and s == "bend":
			show_drag(o, tip, b)
		first = false
	o.draw_arc(Vector2(0, -60), 340, 0, TAU, 80, Color("4a5558"), 16, true)
	if s == "card":
		var x := -270.0 + _v * 540.0
		rr(o, Rect2(x - 14, -390, 28, 660), Color(0.85, 0.9, 1.0, 0.8), 6)
		if not _down:
			show_drag(o, Vector2(x, -60), Vector2(270, -60))


func _coin(o: Control, c: Vector2, r: float, label: String, plus: bool) -> void:
	o.draw_circle(c + Vector2(5, 8), r, Color(0, 0, 0, 0.4))
	o.draw_circle(c, r, Color(0.6, 0.63, 0.67))
	o.draw_circle(c - Vector2(2, 3), r * 0.94, Color(0.83, 0.85, 0.88) if plus else Color(0.72, 0.74, 0.77))
	if plus:
		txt(o, c + Vector2(0, -r * 0.36), "+", int(r * 0.7), UI.INK)
		txt(o, c + Vector2(0, r * 0.12), label, int(r * 0.3), UI.INK)
		txt(o, c + Vector2(0, r * 0.45), "3V" if label != "LR44" else "1.5V", int(r * 0.24), UI.INK)
	else:
		o.draw_arc(c, r * 0.7, 0, TAU, 40, Color(0.5, 0.53, 0.57), 5)
		txt(o, c, "–", int(r * 0.8), UI.INK)


func _paint_battery(o: Control) -> void:
	var s := step()
	rr(o, Rect2(SOCK - Vector2(175, 175), Vector2(350, 350)), Color("101315"), 40, Color("3c464c"), 4)
	o.draw_circle(SOCK, 142, Color("1d2225"))
	rr(o, Rect2(SOCK - Vector2(26, 60), Vector2(52, 120)), Color(0.75, 0.77, 0.8), 8)
	txt(o, SOCK + Vector2(0, -205), "CR2032  3V", 30, Color(0.94, 0.94, 0.9))
	if s == "clip" or s == "out":
		var c := SOCK + _pull("out")
		if s == "out" and not _held:
			c += Vector2(-10, 10)
		_coin(o, c, 134, "CR2032", true)
		if _setup_args[3] != "":
			for k in 9:
				o.draw_circle(c + Vector2.from_angle(k * 0.7) * 122, 12 + k % 4, Color(0.95, 0.96, 0.92, 0.9))
	elif _placed:
		var pushed := _v if s == "press" else 1.0
		_coin(o, SOCK + Vector2(0, -18 * (1.0 - pushed)), 134 + 8 * (1.0 - pushed), "CR2032", true)
	# spring clip
	var cx := 128.0 + (minf(_v, 1.0) * 26.0 if s == "clip" else (26.0 if s in ["out", "pick"] else 0.0))
	rr(o, Rect2(SOCK + Vector2(cx, -34), Vector2(48, 68)), Color(0.82, 0.84, 0.87), 8)
	if s in ["clip", "press"] and _held:
		ring_gauge(o, _hold_at(s), 80, _v)
	if s == "pick":
		rr(o, Rect2(-335, 185, 670, 210), Color(UI.DARK, 0.6), 22)
		ring(o, SOCK, 150)
		for k in _items.size():
			if k != _i:
				_coin(o, _items[k].home + Vector2(0, -16), 46 if _items[k].txt == "LR44" else 76, _items[k].txt, not _flip)
				pill(o, _items[k].home + Vector2(0, 82), _items[k].txt, 21)
		if _i >= 0:
			_coin(o, _items[_i].p, 60 if _items[_i].txt == "LR44" else 130, _items[_i].txt, not _flip)


func _paint_cmos(o: Control) -> void:
	var s := step()
	# power plug and its socket
	rr(o, Rect2(PLUG_IN - Vector2(120, 62), Vector2(130, 124)), Color("15191b"), 14, Color("4a5558"), 4)
	var out := _si > 0 and s != "done"
	var plug := PLUG_IN + (Vector2(230, 0) if out else Vector2.ZERO)
	if s in ["unplug", "plug"]:
		plug.x = clampf(plug.x + _pull(s).x, PLUG_IN.x, PLUG_IN.x + 260)
	o.draw_line(plug + Vector2(90, 0), Vector2(345, plug.y + 60), Color("0c0e0f"), 26)
	for y in [-26.0, 0.0, 26.0]:
		rr(o, Rect2(plug + Vector2(-50, y - 7), Vector2(60, 14)), Color(0.82, 0.84, 0.87), 3)
	rr(o, Rect2(plug + Vector2(0, -50), Vector2(110, 100)), Color("2a3136"), 16)
	# standby light
	var lit := s in ["unplug", "done"]
	o.draw_circle(Vector2(290, -140), 13, UI.GREEN if lit else (Color("41552a") if s != "jump" else Color("2a3424")))
	txt(o, Vector2(290, -104), "+5VSB", 20, Color(0.94, 0.94, 0.9, 0.8))
	# headers
	_header(o, JP, "CLR_CMOS")
	_header(o, [FP + Vector2(-90, 0), FP, FP + Vector2(90, 0)], "F_PANEL")
	for k in 3:
		txt(o, JP[k] + Vector2(0, 52), str(k + 1), 24, UI.GOLD if k == 1 or (k == 2) == (s == "jump") else UI.TEXT)
	var j: Vector2 = (JP[1] + JP[_jump * 2]) * 0.5
	j += _pull(s) if s in ["jump", "jback"] else Vector2.ZERO
	rr(o, Rect2(j - Vector2(72, 34) + Vector2(5, 7), Vector2(144, 68)), Color(0, 0, 0, 0.4), 12)
	rr(o, Rect2(j - Vector2(72, 34), Vector2(144, 68)), Color("3f7fe0"), 12)
	rr(o, Rect2(j - Vector2(62, 27), Vector2(124, 16)), Color(1, 1, 1, 0.2), 8)
	# power button of the case
	var pb := _hold_at("drain")
	o.draw_circle(pb, 60, Color("15191b"))
	o.draw_circle(pb, 48 if not (s == "drain" and _held) else 43, Color("3a444a"))
	o.draw_arc(pb, 20, -PI / 2 + 0.6, PI * 1.5 - 0.6, 24, UI.TEXT, 5)
	o.draw_line(pb + Vector2(0, -26), pb + Vector2(0, -4), UI.TEXT, 5)
	if s == "drain":
		ring_gauge(o, pb, 76, _v)


func _header(o: Control, ps: Array, label: String) -> void:
	rr(o, Rect2(ps[0] - Vector2(50, 40), Vector2(280, 80)), Color("0e1112"), 10, Color(0.94, 0.94, 0.9, 0.7), 3)
	for p in ps:
		rr(o, Rect2(p - Vector2(13, 13), Vector2(26, 26)), COPPER, 4)
	txt(o, ps[1] + Vector2(0, -66), label, 24, Color(0.94, 0.94, 0.9))


func _paint_flash(o: Control) -> void:
	var s := step()
	for sy in [-1.0, 1.0]:
		for k in 4:
			rr(o, Rect2(SOCK.x - 96 + k * 54, SOCK.y + (72 if sy > 0 else -112), 30, 40), Color(0.8, 0.82, 0.85), 4)
	rr(o, Rect2(SOCK - Vector2(125, 80), Vector2(250, 160)), Color("1b1e21"), 8)
	o.draw_circle(SOCK + Vector2(-98, 52), 10, UI.TEXT)
	txt(o, SOCK + Vector2(10, -12), "25Q80" + ("EW" if _need == "1.8" else "DV"), 32, Color(0.8, 0.83, 0.86))
	txt(o, SOCK + Vector2(10, 28), _need + " V", 26, UI.GOLD)
	var on := _si > 0
	var c := SOCK if on else Vector2(0, 260) + _pull(s)
	# the clip: body with eight teeth and the ribbon; the red wire is pin 1 (bottom left)
	var side := 1.0 if _rot == 0 else -1.0
	for k in 8:
		o.draw_line(c + Vector2(-88 + k * 25, 0), Vector2(-88 + k * 25, 420), UI.DANGER if k == (0 if _rot == 0 else 7) else Color("7a8589"), 13)
	rr(o, Rect2(c - Vector2(135, 62), Vector2(270, 124)), Color("2f6fd0") if not on else Color("2f6fd0cc"), 16)
	rr(o, Rect2(c - Vector2(120, 52), Vector2(240, 24)), Color(1, 1, 1, 0.18), 8)
	o.draw_circle(c + Vector2(-98 * side, 38 * side), 13, UI.DANGER)
	if s == "fclip":
		ring(o, SOCK + Vector2(-98, 52), 30)
	if s in ["read", "write"]:
		var r := Rect2(-280, 100, 560, 250)
		rr(o, r.grow(16), Color(UI.DARK, 0.94), 20)
		for k in 64:
			var p := r.position + Vector2((k % 16) * 35, (k / 16) * 44)
			var full: bool = k / 64.0 < _v
			rr(o, Rect2(p, Vector2(30, 38)), (UI.GREEN if s == "write" else Color("8ab8ff")) if full else UI.CARD2, 5)
		txt(o, Vector2(0, 312), "0x%06X   %d%%" % [int(_v * 0x100000), int(minf(_v, 1.0) * 100.0)], 28)
