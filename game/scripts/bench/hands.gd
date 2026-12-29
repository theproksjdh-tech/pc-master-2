extends Control
## Hands on the computer: this transparent layer over the 3D view turns touches into work. A quick drag turns
## the view (all the way around), a tool from the tray plus a touch on a real thing does the real action:
##   hold      screws and thumb screws turn, a plug or a memory stick clicks in
##   tap       levers, latches, switches, standoffs, the power button
##   hold+drag lifts a part or pulls a plug (a part that is still held by something only wobbles)
##   rub       air, brush, wipes, paste
## Parts come from the drawer (panels/bench.gd calls take / carry_to / carry_drop). Nothing marks what to do
## next; rings and hints appear only while Phys.guide() is true. State: bench/phys.gd, places: bench/things.gd.
##
## For tests: sp(id) = screen point of a thing, plug_at(id), socket_at(id), look(id), use(tool), idle().

signal part_tapped(cat: String)
signal held(inst: Dictionary)          # a part was taken out into the hand
signal say(key: String)                # one short line about what just happened
signal carry_changed
signal worked                          # something on the computer changed

const Geo := preload("res://scripts/world_geo.gd")
const Phys := preload("res://scripts/bench/phys.gd")
const Things := preload("res://scripts/bench/things.gd")

const STILL := 0.2                     # seconds without moving that turn a touch into a grip
const NOFIT := {"ERR_SOCKET": "HD_NF_SOCKET", "ERR_CHIPSET": "HD_NF_SOCKET", "ERR_COOL_SOCKET": "HD_NF_HOLES", "ERR_RADIATOR": "HD_NF_TALL",
	"ERR_HEIGHT": "HD_NF_TALL", "ERR_RAM_TYPE": "HD_NF_NOTCH", "ERR_GPU_LEN": "HD_NF_LONG", "ERR_FORM": "HD_NF_BIG", "ERR_M2": "HD_NF_M2",
	"ERR_SLOT": "HD_NF_TAKEN"}
const TOOL_ICON := {"driver": "wrench", "air": "wind", "brush": "brush", "paste": "pipette", "wipes": "eraser", "meter": "gauge", "ties": "cable"}
const VIEW := {"case": [1.5, -0.34, 0.2], "mb": [0.95, 0.05, 0.12], "cpu": [0.36, 0.05, 0.2], "cool": [0.55, 0.05, 0.2], "ram": [0.38, 0.15, 0.16],
	"gpu": [0.8, 0.0, 0.3], "sto": [0.6, 0.2, 0.45], "psu": [0.8, 0.0, 0.2]}

var main: Node
var world: Node3D
var power: Node
var tool := "hand"
var tray_h := 140.0                    # height of the panel at the bottom: a part dropped there goes to storage
var pc: Dictionary = {}

var _things: Array = []
var _loose: Array = []
var _g: Dictionary = {}                # the running gesture
var _carry: Dictionary = {}
var _down := false
var _pos := Vector2.ZERO
var _touches := {}
var _pinching := false
var _t := 0.0
var _tap_t := -9.0
var _tap_p := Vector2.ZERO
var _dirty := true
var _sound := 0.0
var _puff := 0.0
var _dirt0 := 0.0
var _dusted := {}
var _screwed: Array = []               # order in which the cooler screws went in
var _lcd := {}                         # {p, spot, t}
var _marks: Array = []                 # guide rings: [{p, r}]
var _mark_t := 0.0
var _paste_sig := ""
var _cable: Node3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()
	Game.pcs_changed.connect(func(): _dirty = true)
	refresh()


func _exit_tree() -> void:
	_drop_cable()
	_free_carry()
	if world and is_instance_valid(world):
		world.show_paste(-1.0)


func refresh() -> void:
	_dirty = false
	var now := Game.bench()
	if int(now.get("uid", -1)) != int(pc.get("uid", -1)):
		_dirt0 = 0.0
		_screwed.clear()
		if not now.is_empty():
			Phys.arrive(now)
	pc = now
	_things = Things.list(pc)
	_loose = Things.loose(pc) if not pc.is_empty() and not Phys.panel_on(pc) else []
	var bare := Phys.has(pc, "cpu") and not Phys.has(pc, "cool")
	var sig := "%s/%s/%s" % [bare, Phys.flag(pc, "cpu", "paste", 0.0), Phys.flag(pc, "cpu", "goo", false)] if bare else ""
	if sig != _paste_sig or bare:
		_paste_sig = sig
		world.show_paste(float(Phys.flag(pc, "cpu", "paste", 0.0)) if bare else -1.0, bare and Phys.on(pc, "cpu", "goo"))
	queue_redraw()


func use(id: String) -> void:
	tool = id
	_g = {}
	queue_redraw()


func idle() -> bool:
	return _g.is_empty() and not _dirty


func thing(id: String) -> Dictionary:
	for t in _things:
		if t.id == id:
			return t
	return {}


func sp(id: String) -> Vector2:
	var t := thing(id)
	return _sp(t.p) if not t.is_empty() else Vector2.INF


func plug_at(id: String) -> Vector2:
	for c in _loose:
		if c.id == id:
			return _sp(c.p)
	return Vector2.INF


func socket_at(id: String) -> Vector2:
	var s := Things.socket(pc, id)
	return _sp(s.p) if not s.is_empty() else Vector2.INF


## Turns the camera to a thing, facing it.
func look(id: String, d := 0.5) -> void:
	var t := thing(id)
	if t.is_empty():
		t = Things.socket(pc, id)
	if t.is_empty():
		return
	var n: Vector3 = t.n
	world.focus_point(world.pc_root.to_global(t.p), d)
	world.look_from(atan2(n.x, n.z), clampf(asin(clampf(n.y, -1.0, 1.0)) * 0.7 + 0.08, 0.0, 1.1))


func _sp(v: Vector3) -> Vector2:
	return world.screen_point(v)


# ---------------------------------------------------------------- touch

func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		if e is InputEventScreenTouch:
			if e.pressed:
				_touches[e.index] = true
			else:
				_touches.erase(e.index)
			if _touches.size() >= 2:
				_pinching = true
				_cancel_gesture()
			elif _touches.is_empty():
				_pinching = false
		world.orbit_input(e)
		accept_event()
		return
	if e is InputEventMouseButton:
		if e.button_index != MOUSE_BUTTON_LEFT:
			world.orbit_input(e)
			return
		_pos = e.position
		_down = e.pressed
		if e.pressed:
			_begin(e.position)
		else:
			_end(e.position)
		accept_event()
	elif e is InputEventMouseMotion and _down:
		var rel: Vector2 = e.position - _pos
		_pos = e.position
		if not _pinching:
			_move(e.position, rel)
		accept_event()


func _cancel_gesture() -> void:
	if _g.get("k", "") == "plug":
		_drop_cable()
		_dirty = true
	elif _g.get("k", "") == "carry" and _carry.get("from", "") == "pc":
		_put_back()
	_g = {}


## Can the finger get there: the spot faces the camera and nothing but its own parts is in front.
func _sees(p: Vector3, n: Vector3, through: Array) -> bool:
	var g: Vector3 = world.pc_root.to_global(p)
	var eye: Vector3 = world.cam.global_position
	var way := eye - g
	if n.dot(way.normalized()) < 0.06 or world.cam.is_position_behind(g):
		return false
	var d := way.length()
	for h in world.pick_all(_sp(p), 5):
		if h.cat in through:
			continue
		if eye.distance_to(h.pos) < d - 0.022:
			return false
	return true


func _find(p: Vector2, any_tool := false) -> Dictionary:
	var best := {}
	var bd := 1.0
	for t in _things:
		if not any_tool and not tool in t.tools:
			continue
		var r: float = t.r
		var d := p.distance_to(_sp(t.p)) / r
		if d < bd and _sees(t.p, t.n, t.through):
			bd = d
			best = t
	return best


func _begin(p: Vector2) -> void:
	_g = {}
	if pc.is_empty():
		_g = {"k": "orbit", "from": p}
		return
	if not _carry.is_empty():
		var at := _sp((_carry.anchor as Vector3) + (_carry.offset as Vector3))
		if p.distance_to(at) < (230.0 if _carry.get("brought", false) and _carry.stage != "fit" else 130.0):
			_g = {"k": "push", "v": 0.0} if _carry.stage == "fit" else {"k": "carry"}
			return
		_g = {"k": "orbit", "from": p}
		return
	if tool == "hand" and not Phys.panel_on(pc):
		var near := {}
		var bd := 52.0
		for c in _loose:
			var d := p.distance_to(_sp(c.p))
			if d < bd:
				bd = d
				near = c
		if not near.is_empty():
			_g = {"k": "plug", "id": near.id, "type": near.type}
			Sfx.play("pop")
			return
	var t := _find(p)
	if not t.is_empty():
		_g = {"k": str(t.act), "t": t, "from": p, "v": 0.0, "t0": _t, "way": 0.0}
		return
	var hit: Dictionary = world.pick(p)
	if tool in ["air", "brush"] and not hit.is_empty():
		_g = {"k": "stroke", "way": 0.0}
		_dirt0 = maxf(_dirt0, Game.pc_dirt(pc))
		return
	if tool == "meter":
		_g = {"k": "meter", "from": p, "way": 0.0}
		return
	_g = {"k": "part" if tool == "hand" and not hit.is_empty() else "orbit", "cat": hit.get("cat", ""), "from": p, "t0": _t, "way": 0.0}


func _move(p: Vector2, rel: Vector2) -> void:
	if _g.is_empty():
		return
	_g["way"] = float(_g.get("way", 0.0)) + rel.length()
	var off := p.distance_to(_g.get("from", p))
	match str(_g.k):
		"orbit":
			if float(_g.way) > 10.0:
				world.orbit(rel)
		"part":
			if off > 14.0 and _t - float(_g.t0) < STILL:
				_g["k"] = "orbit"
				world.orbit(rel)
		"hold":
			if off > 46.0:
				_g = {"k": "orbit", "from": p}
		"tap", "meter":
			if off > 30.0:
				_g = {"k": "orbit", "from": p}
		"pull":
			_pull(p, off, rel)
		"tug":
			_tug(off)
		"plug":
			_drag_plug(p)
		"carry":
			_wiggle(rel, off)
			if _carry.get("cat", "") == "cool" and _carry.from == "pc" and not _g.has("free"):
				_place(Vector3(sin(float(_g.way) * 0.05) * 0.0015, 0, 0.0015))      # the paste still holds it
			else:
				_follow(p)


func _end(p: Vector2) -> void:
	var g := _g
	_g = {}
	if g.is_empty():
		return
	var quick: bool = float(g.get("way", 0.0)) < 18.0
	match str(g.k):
		"tap":
			_do(g.t)
		"flip":
			if float(g.way) < 150.0:
				_do(g.t)
		"plug":
			_drop_plug(g, p)
		"carry":
			carry_drop(p)
		"push":
			if not _carry.is_empty():
				_place(_carry.lift)
		"stroke":
			_stroke_end()
		"rub":
			_dirty = true
		"meter":
			if quick:
				_probe(p)
		"part", "orbit", "hold", "pull":
			if quick:
				_tapped(p, g)
	queue_redraw()


func _tapped(p: Vector2, g: Dictionary) -> void:
	if _t - _tap_t < 0.34 and p.distance_to(_tap_p) < 60.0:
		_tap_t = -9.0
		_double(p)
		return
	_tap_t = _t
	_tap_p = p
	if g.k in ["hold", "pull"]:
		return
	var other := _find(p, true)
	if not other.is_empty() and other.act == "hold" and other.tools == Things.DRIVER and p.distance_to(_sp(other.p)) < float(other.r) * 0.6:
		Sfx.play_pitch("click", 0.7)
		say.emit("HD_BY_HAND")
		return
	if str(g.get("cat", "")) != "":
		part_tapped.emit(str(g.cat))


func _double(p: Vector2) -> void:
	var hit: Dictionary = world.pick(p)
	if hit.is_empty() or world.dist < 0.62:
		world.set_focus(true)
	else:
		world.focus_point(hit.pos, 0.42)


# ---------------------------------------------------------------- frame

func _process(d: float) -> void:
	if not is_visible_in_tree():
		return
	_t += d
	_sound -= d
	_puff -= d
	if _dirty and _g.is_empty():
		refresh()
	if _down and not _g.is_empty() and not _pinching:
		match str(_g.k):
			"hold":
				_turn(d)
			"part":
				if _t - float(_g.t0) >= STILL and _pos.distance_to(_g.from) <= 14.0:
					_grip(str(_g.cat))
			"pull":
				var t: Dictionary = _g.t
				if t.has("plug") and not _g.has("grip") and _t - float(_g.t0) >= STILL and _pos.distance_to(_g.from) <= 14.0:
					_g["grip"] = true
					Sfx.vibrate(15)
					Sfx.play_pitch("click", 0.8)
			"rub":
				_rub(d)
			"stroke":
				_stroke(d)
			"push":
				_push(d)
	if Phys.guide():
		_mark_t -= d
		if _mark_t <= 0.0:
			_mark_t = 0.25
			_find_marks()
	elif not _marks.is_empty():
		_marks.clear()
	if not _lcd.is_empty() and _t - float(_lcd.t) > 4.0:
		_lcd = {}
	queue_redraw()


func _skill_time(id: String) -> float:
	return 1.0 if Phys.skill(id) else 1.5


## A screw, a plug, a memory stick: held until it is done.
func _turn(d: float) -> void:
	var t: Dictionary = _g.t
	var id := str(t.id)
	var slow := 1.0
	if id.begins_with("ramp"):
		slow = _skill_time("ram")
	elif id.begins_with("cs"):
		slow = _skill_time("cooler")
	elif id.begins_with("gpu"):
		slow = _skill_time("gpu")
	elif id.begins_with("in_"):
		slow = _skill_time("psu_cables")
	var was: float = _g.v
	_g["v"] = was + d / (float(t.time) * slow)
	var screw: bool = not (id.begins_with("ramp") or id == "gpup" or id.begins_with("in_"))
	if int(float(_g.v) * 6.0) != int(was * 6.0):
		Sfx.play_pitch("screw" if screw else "click", randf_range(0.9, 1.1) if screw else 0.6 + float(_g.v) * 0.5)
	if screw:
		var n := _screw_node(id)
		if n:
			if not n.has_meta("base"):
				n.set_meta("base", n.transform)
			var b: Transform3D = n.get_meta("base")
			var axis: Vector3 = _axis(id)
			var v := minf(1.0, _g.v)
			var goes_out: bool = t.on
			n.transform = Transform3D(Basis(axis, v * TAU * (1.5 if goes_out else -1.5)) * b.basis, b.origin + axis * (v * 0.007 if goes_out else 0.0))
	if float(_g.v) >= 1.0:
		_g = {}
		_do(t)


func _screw_node(id: String) -> Node3D:
	var det: Node3D = world.extras.get("details")
	return det.get_node_or_null("s_" + {"sink": "m2sink"}.get(id, id)) as Node3D if det else null


static func _axis(id: String) -> Vector3:
	if id.begins_with("ps") or id.begins_with("thumb") or id.begins_with("bthumb"):
		return Vector3.RIGHT
	return Vector3.UP if id == "gpus" else Vector3.BACK


# ---------------------------------------------------------------- actions

## Something under power was touched: a spark, the machine dies, the part may not survive.
func _live(cat: String) -> void:
	if power == null or not power.on:
		return
	power.stop("cut")
	Sfx.play("bad")
	Sfx.vibrate(180)
	if Phys.has(pc, cat):
		world.spark(world.part_box(cat).get_center())
		var inst: Dictionary = pc.parts[cat]
		inst["c"] = maxi(5, int(inst.c) - 12)
		if _rng.randf() < 0.35 and cat != "case":
			Game.set_fault(inst, "burnt")
			say.emit("HD_SMELL")


func _commit() -> void:
	Phys.commit(pc)
	_dirty = true
	worked.emit()


func _flip_bit(cat: String, key: String, now: int, i: int) -> int:
	var v := now ^ (1 << i)
	Phys.put(pc, cat, key, v)
	return v


func _do(t: Dictionary) -> void:
	var id := str(t.id)
	var i: int = t.i
	if id == "button":
		_press_button()
		return
	if id.begins_with("in_"):
		_live(_plug_cat(str(t.plug)))
		Phys.set_plug(pc, str(t.plug), true)
		_click()
		_commit()
		return
	match id.rstrip("0123456789"):
		"switch":
			Phys.put(pc, "psu", "sw", not bool(t.on))
			Sfx.play_pitch("click", 0.8)
			if t.on and power.on:
				power.stop("cut")
		"cord":
			Phys.put(pc, "psu", "cord", not bool(t.on))
			Sfx.play("snap")
			if t.on and power.on:
				power.stop("cut")
		"thumb":
			_flip_bit("case", "thumbs", Phys.thumbs(pc), i)
			_tick()
		"bthumb":
			_flip_bit("case", "bth", Phys.bits(pc, "case", "bth", 3), i)
			_tick()
		"pane":
			Phys.put(pc, "case", "thumbs", 0)
			Phys.put(pc, "case", "panel", true)
			Sfx.play("box")
		"bpane":
			Phys.put(pc, "case", "bth", 0)
			Phys.put(pc, "case", "back", true)
			Sfx.play("box")
		"tie":
			if not Phys.skill("cable_mgmt"):
				Sfx.play("pop")
				say.emit("HD_LEARN")
				return
			_flip_bit("sys", "tie", Phys.bits(pc, "sys", "tie", 0), i)
			_tidy()
			Sfx.play_pitch("click", 1.6)
		"st":
			_flip_bit("case", "st", Phys.standoffs(pc), i)
			_tick()
		"cov":
			_flip_bit("case", "cov", Phys.covers(pc), i)
			_tick()
		"mbs":
			_live("mb")
			var v := _flip_bit("mb", "scr", Phys.bits(pc, "mb", "scr", 63), i)
			Phys.put(pc, "mb", "screws", v == 63)
			_tick()
		"cs":
			_cooler_screw(i, bool(t.on))
		"ps":
			_flip_bit("psu", "scr", Phys.bits(pc, "psu", "scr", 15), i)
			_tick()
		"gpus":
			Phys.put(pc, "gpu", "screw", not bool(t.on))
			_tick()
		"gpup":
			_live("gpu")
			Phys.put(pc, "gpu", "seat", true)
			Phys.put(pc, "mb", "pl", false)
			_click()
		"ramp":
			_live("ram")
			var slots := Phys.ram_slots(pc)
			var press := Phys.ram_press(pc) | (1 << i)
			Phys.put(pc, "ram", "press", press)
			Phys.put(pc, "ram", "seat", Phys.ram_seated(pc))
			Phys.put(pc, "mb", "rl", Phys.bits(pc, "mb", "rl", 0) & ~(1 << (int(slots[i / 2]) * 2 + i % 2)))
			_click()
		"latch":
			_ram_latch(i, bool(t.on))
		"pl":
			Phys.put(pc, "mb", "pl", not bool(t.on))
			Sfx.play("flip")
		"lever":
			_lever(bool(t.on))
		"plate":
			Phys.put(pc, "mb", "plate", not bool(t.on))
			Sfx.play("flip")
		"sink":
			Phys.put(pc, "mb", "sink", not bool(t.on))
			_tick()
		"m2s":
			Phys.put(pc, "sto", "scr", not bool(t.on))
			_tick()
	_commit()


func _tick() -> void:
	Sfx.play("snap")
	Sfx.vibrate(18)


func _click() -> void:
	Sfx.play_pitch("snap", 1.25)
	Sfx.vibrate(35)


func _press_button() -> void:
	var r: Dictionary = power.press(pc)
	if main and "shell" in main and main.has_method("tutorial_sig"):
		(main.shell.powered as Dictionary)[int(pc.uid)] = main.tutorial_sig(pc)
	if str(r.get("smoke", "")) != "":
		Game.pcs_changed.emit()
	worked.emit()


func _cooler_screw(i: int, was_in: bool) -> void:
	var now := _flip_bit("cool", "scr", Phys.bits(pc, "cool", "scr", 15), i)
	_tick()
	if was_in:
		_screwed.clear()
		return
	_screwed.append(i)
	if now == 15:
		# tightened side by side instead of crosswise: the base sits at an angle
		var a: int = _screwed[0] if _screwed.size() > 1 else 0
		var b: int = _screwed[1] if _screwed.size() > 1 else 1
		var cross: bool = mini(a, b) / 2 == maxi(a, b) / 2
		Phys.put(pc, "cool", "order", cross and not Phys.on(pc, "cool", "turned"))
		_screwed.clear()


func _ram_latch(bit: int, open: bool) -> void:
	var rl := _flip_bit("mb", "rl", Phys.bits(pc, "mb", "rl", 0), bit)
	Sfx.play("flip")
	if open or not Phys.has(pc, "ram"):
		return
	var k := Phys.ram_slots(pc).find(bit / 2)
	if k >= 0 and (rl >> bit) & 1 == 1:
		_live("ram")
		Phys.put(pc, "ram", "press", Phys.ram_press(pc) & ~(1 << (k * 2 + bit % 2)))    # that end pops up
		Phys.put(pc, "ram", "seat", false)
		_click()


func _lever(open: bool) -> void:
	if open and not Phys.is_pga(Phys.part(pc, "mb")) and Phys.on(pc, "mb", "plate"):
		_refuse("HD_STUCK")
		return
	_live("cpu")
	Phys.put(pc, "mb", "lever", not open)
	if Phys.has(pc, "cpu"):
		Phys.put(pc, "cpu", "ok", open)
	Sfx.play("flip")
	Sfx.vibrate(20)


func _tidy() -> void:
	var v := 0.3
	var rt := Phys.bits(pc, "sys", "rt", 7 if float(Phys.flag(pc, "sys", "cables", 0.0)) >= 0.55 else 0)
	var ties := Phys.bits(pc, "sys", "tie", 0)
	for i in 4:
		v += 0.1 * ((rt >> i) & 1) + 0.1 * ((ties >> i) & 1)
	Phys.put(pc, "sys", "cables", clampf(maxf(v, float(Phys.flag(pc, "sys", "cables", 0.0))), 0.0, 1.0))


func _refuse(key: String) -> void:
	Sfx.play("bad")
	Sfx.vibrate(50)
	say.emit(key)


## Panels slide off, a loop of cable is pushed behind the tray, a plug comes out of its socket.
func _pull(p: Vector2, off: float, rel: Vector2) -> void:
	var t: Dictionary = _g.t
	var id := str(t.id)
	if t.has("plug"):
		if not _g.has("grip"):
			if off > 14.0:
				_g = {"k": "orbit", "from": p}
				world.orbit(rel)
			return
		if off > 40.0:
			_unplug(str(t.plug))
			_drag_plug(p)
		return
	if off < 80.0:
		return
	_g = {}
	if id == "panel":
		Phys.put(pc, "case", "panel", false)
		Phys.put(pc, "case", "thumbs", 0)
		Sfx.play("whoosh")
	elif id == "bpanel":
		Phys.put(pc, "case", "back", false)
		Sfx.play("whoosh")
	elif id.begins_with("rt"):
		_flip_bit("sys", "rt", Phys.bits(pc, "sys", "rt", 0), t.i)
		_tidy()
		Sfx.play("flip")
	_commit()


# ---------------------------------------------------------------- plugs

func _plug_cat(id: String) -> String:
	return {"atx": "mb", "eps": "mb", "gpu": "gpu", "sata_d": "sto", "sata_p": "sto", "fan": "cool", "fsys": "cool", "front": "mb"}.get(id, "mb")


func _unplug(id: String) -> void:
	_live(_plug_cat(id))
	if id == "fsys":
		Phys.put(pc, "cool", "fsys", false)
		id = "fan"
	else:
		Phys.set_plug(pc, id, false)
	Sfx.play("snap")
	Sfx.vibrate(20)
	Phys.commit(pc)
	_things = Things.list(pc)
	_loose = Things.loose(pc)
	var type := id
	for c in _loose:
		if c.id == id:
			type = str(c.type)
	_g = {"k": "plug", "id": id, "type": type}


## The plug hangs on the finger (a bit above it), its cable follows.
func _drag_plug(p: Vector2) -> void:
	if _t - float(_g.get("drawn", -1.0)) < 0.03:
		return
	_g["drawn"] = _t
	var near := _socket_near(p + Vector2(0, -60), 260.0)
	var aim: Vector3 = near.p if not near.is_empty() else Vector3(-0.03, 0.2, 0.06)
	var at := _on_plane(p + Vector2(0, -60), aim + Vector3(0, 0, 0.02))
	_drop_cable()
	if not _g.has("hid"):
		_g["hid"] = true
		_hide_loose(str(_g.id))
	_cable = Node3D.new()
	world.pc_root.add_child(_cable)
	Things.draw_cable(_cable, pc, str(_g.id), str(_g.type), at, near.n if not near.is_empty() else Vector3.BACK)


## The hanging copy of the cable goes away while the plug is in the hand (its flag is lent to the drawing only).
func _hide_loose(id: String) -> void:
	world.drop_extra("details")
	var d := Things.build(_without(id), world)
	Geo.merge(d)
	world.pc_root.add_child(d)
	world.extras["details"] = d
	world.set("_det_sig", "")


func _without(id: String) -> Dictionary:
	var v := pc.duplicate()
	v["flags"] = (pc.flags as Dictionary).duplicate(true)
	var pair: Array = {"atx": ["psu", "atx"], "eps": ["psu", "eps"], "gpu": ["gpu", "power"], "fan": ["cool", "fan"], "front": ["sys", "front"],
		"sata_d": ["sto", "d"], "sata_p": ["sto", "p"]}.get(id, ["sys", "x"])
	if (v.flags as Dictionary).has(pair[0]):
		v.flags[pair[0]][pair[1]] = true
	return v


func _drop_cable() -> void:
	if _cable != null and is_instance_valid(_cable):
		_cable.get_parent().remove_child(_cable)
		_cable.queue_free()
	_cable = null


func _on_plane(p: Vector2, through: Vector3) -> Vector3:
	var cam: Camera3D = world.cam
	var fwd := -cam.global_transform.basis.z
	var dir := cam.project_ray_normal(p)
	var depth: float = ((world.pc_root as Node3D).to_global(through) - cam.global_position).dot(fwd)
	return world.pc_root.to_local(cam.project_ray_origin(p) + dir * (depth / maxf(0.2, dir.dot(fwd))))


func _socket_near(p: Vector2, r: float) -> Dictionary:
	var best := {}
	for s in Things.sockets(pc):
		var d := p.distance_to(_sp(s.p))
		if d < r:
			r = d
			best = s
	return best


func _drop_plug(g: Dictionary, p: Vector2) -> void:
	_drop_cable()
	world.set("_det_sig", "")
	var id := str(g.id)
	var s := _socket_near(p + Vector2(0, -60), 78.0)
	var under := _socket_near(p, 60.0)
	if s.is_empty() or (s.type != g.type and not under.is_empty() and under.type == g.type):
		s = under
	if s.is_empty() or not _sees(s.p, s.n, ["mb", "case", "cool", "gpu", "sto", "psu"]):
		Phys.commit(pc)
		_dirty = true
		return
	if s.type != g.type or Phys.plugged(pc, str(s.id)):
		_refuse("HD_NF_PLUG")
		Phys.commit(pc)
		_dirty = true
		return
	_live(_plug_cat(id))
	if s.type == "front":
		Phys.commit(pc)
		_dirty = true
		main.start_flow("front", pc)
		return
	Sfx.play("flip")
	if str(s.id) == "fsys":
		Phys.put(pc, "cool", "fsys", true)
		_click()
	else:
		var h: Dictionary = Phys.half(pc).duplicate()
		h[str(s.id)] = true
		Phys.put(pc, "sys", "half", h)
	_commit()


# ---------------------------------------------------------------- parts in the hand

func _anchor(cat: String, p: Dictionary) -> Vector3:
	match cat:
		"case":
			return Vector3(0, 0.24, 0)
		"mb":
			return Vector3(0.076, 0.29, Geo.MB_Z)
		"cpu":
			return Vector3(Geo.SOCKET.x, Geo.SOCKET.y, Geo.cpu_z0(p))
		"cool":
			return Geo.SOCKET + Vector3(0, 0, 0.062)
		"ram":
			return Vector3(Geo.RAM_X[1], (Geo.RAM_Y0 + Geo.RAM_Y1) * 0.5, Geo.MB_Z + 0.022)
		"gpu":
			return Vector3(0.208 - Geo.gpu_length(p) * 0.5, 0.232, -0.022)
		"psu":
			return (Geo.PSU_MIN + Geo.PSU_MAX) * 0.5
	return Geo.M2 if str(p.get("kind", "")) == "nvme" else Vector3(Geo.DRIVE.x, 0.033, 0.0)


func carrying() -> Dictionary:
	return _carry


## A finger rests on an installed part: it lifts when nothing holds it, else it only gives a little.
func _grip(cat: String) -> void:
	if not Phys.has(pc, cat) or (Phys.panel_on(pc) and cat != "case"):
		_g = {"k": "orbit", "from": _pos}
		return
	if Phys.held_by(pc, cat) != "":
		_g = {"k": "tug", "cat": cat, "from": _pos}
		_wobble(cat)
		return
	_live(cat)
	var inst: Dictionary = pc.parts[cat]
	var n: Node3D = world.part_nodes.get(cat)
	if n:
		n.visible = false
	_make_carry(inst, cat, "pc")
	_carry["grab"] = _pos - _sp(_carry.anchor)
	Sfx.play("pop")
	Sfx.vibrate(25)
	_g = {"k": "carry", "from": _pos, "way": 0.0, "wiggle": 0.0}


func _wobble(cat: String) -> void:
	var n: Node3D = world.part_nodes.get(cat)
	Sfx.play_pitch("flip", 0.6)
	Sfx.vibrate(30)
	say.emit("HD_STUCK")
	if n == null:
		return
	var home := n.position
	var tw := n.create_tween()
	for k in [0.0022, -0.0014, 0.0]:
		tw.tween_property(n, "position", home + Vector3(k * 0.4, 0, k), 0.07)


## Pulling a card hard against its closed latch breaks something, but it does come out.
func _tug(off: float) -> void:
	if off < 230.0 or _g.cat != "gpu" or Phys.held_by(pc, "gpu") != "latch":
		return
	_live("gpu")
	pc.parts.gpu["c"] = maxi(5, int(pc.parts.gpu.c) - 12)
	pc.parts.mb["c"] = maxi(5, int(pc.parts.mb.c) - 10)
	Phys.put(pc, "mb", "pl", true)
	Sfx.play("bad")
	Sfx.vibrate(150)
	say.emit("HD_CRACK")
	var from := _pos
	_grip("gpu")
	_g["from"] = from


func _make_carry(inst: Dictionary, cat: String, from: String) -> void:
	_free_carry()
	var p: Dictionary = Data.parts[inst.id]
	var turns := 1
	if from != "pc":
		turns = {"cpu": 4, "ram": 2, "psu": 2}.get(cat, 1)
		if cat == "cool" and str(p.get("kind", "")) in ["tower", "dual"]:
			turns = 2
	_carry = {"inst": inst, "cat": cat, "from": from, "anchor": _anchor(cat, p), "offset": Vector3.ZERO, "rot": _rng.randi() % turns, "turns": turns,
		"grab": Vector2(0, 60), "stage": "drag", "lift": Vector3(0, 0.012, 0.05), "placed": [], "temps": [], "node": null}
	if cat == "ram" and from != "pc" and Phys.guide():
		_carry["rot"] = 0
	var n: Node3D
	if cat == "ram" and from != "pc":
		n = world.ram_stick(str(inst.id), Geo.RAM_X[1])
	else:
		n = world.make_part(str(inst.id), cat, {"flags": {cat: pc.get("flags", {}).get(cat, {}) if from == "pc" else {}}})
		world.style_part(n, cat, str(inst.id), inst, (pc.get("flags", {}) as Dictionary).get(cat, {}) if from == "pc" else {})
	world.pc_root.add_child(n)
	_carry["node"] = n
	carry_changed.emit()


func _free_carry() -> void:
	if _carry.is_empty():
		return
	var all: Array = [_carry.node]
	all.append_array(_carry.temps)
	for n in all:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_carry = {}
	carry_changed.emit()


## A part comes out of the drawer onto the finger.
func take(inst: Dictionary, p: Vector2) -> void:
	if pc.is_empty():
		return
	var cat := str(Data.parts[inst.id].cat)
	_make_carry(inst, cat, "drawer")
	_g = {"k": "carry", "from": p, "way": 0.0, "wiggle": 999.0}
	var v: Array = VIEW[cat]
	if cat == "sto" and str(Data.parts[inst.id].kind) == "nvme":
		v = VIEW.cpu
	world.focus_point(world.pc_root.to_global(_carry.anchor), v[0])
	world.look_from(v[1], v[2])
	Sfx.play("pop")
	_follow(p)


func carry_to(p: Vector2) -> void:
	_pos = p
	if not _carry.is_empty():
		_follow(p)


## Offers the part to the computer without dragging (the button in the hand view).
func offer(inst: Dictionary) -> void:
	take(inst, size * 0.5)
	_g = {}
	if _carry.cat == "ram" or _carry.cat == "case":
		_place(Vector3(-0.05, 0.02, 0.07))
		return
	_arrive()


## A part comes from the storage in the hand: it floats over the bench and waits for a finger.
func bring(inst: Dictionary) -> void:
	refresh()
	take(inst, size * 0.5)
	if _carry.is_empty():
		return
	_carry["brought"] = true
	_g = {}
	await get_tree().create_timer(0.45).timeout          # the camera is still flying
	if not _carry.is_empty() and _carry.get("brought", false):
		_follow(Vector2(size.x * 0.5, (size.y - tray_h) * 0.6) + (_carry.grab as Vector2))
		var low: Vector3 = _carry.offset                   # never sunk into the desk
		low.y = maxf(low.y, 0.07 - (_carry.anchor as Vector3).y)
		_place(low)
		carry_changed.emit()


func _place(offset: Vector3) -> void:
	if _carry.is_empty():
		return
	_carry["offset"] = offset
	var n: Node3D = _carry.node
	if n == null or not is_instance_valid(n):
		return
	var a: Vector3 = _carry.anchor
	var axis := Vector3.RIGHT if _carry.cat == "psu" else Vector3.BACK
	var turn := Basis(axis, int(_carry.rot) * TAU / int(_carry.turns))
	var shift := Vector3.ZERO
	if _carry.cat == "ram" and _carry.from != "pc":
		shift = Vector3(a.x - Geo.RAM_X[1], 0, 0)       # the stick model stands in slot A2
		n.transform = Transform3D(Basis(), a + offset) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(), -(a - shift))
		return
	n.transform = Transform3D(Basis(), a + offset) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(), -a)


func _follow(p: Vector2) -> void:
	if _carry.is_empty():
		return
	var at: Vector2 = p - (_carry.grab as Vector2)
	if _carry.cat == "ram" and _carry.from != "pc":
		_carry["slot"] = _slot_near(at)
		_carry["anchor"] = Vector3(Geo.RAM_X[int(_carry.slot)], (Geo.RAM_Y0 + Geo.RAM_Y1) * 0.5, Geo.MB_Z + 0.022)
	var a: Vector3 = _carry.anchor
	var near := clampf(1.0 - at.distance_to(_sp(a)) / 260.0, 0.0, 1.0)
	var low := 0.012 if _carry.from == "pc" else 0.035
	_place(_on_plane(at, a + Vector3(0, 0, lerpf(0.13, low, near))) - a)


func _slot_near(p: Vector2) -> int:
	var best := 1
	var bd := INF
	for i in 4:
		if i in _carry.placed:
			continue
		var d := absf(p.x - _sp(Vector3(Geo.RAM_X[i], 0.37, Geo.MB_Z + 0.022)).x)
		if d < bd:
			bd = d
			best = i
	return best


## Turning the cooler a little on its paste before lifting frees the processor under it.
func _wiggle(rel: Vector2, off: float) -> void:
	if _carry.is_empty() or _carry.from != "pc" or _carry.cat != "cool" or _g.has("free"):
		return
	_g["wiggle"] = float(_g.get("wiggle", 0.0)) + rel.length()
	if off < 90.0:
		return
	_g["free"] = true
	if float(_g.wiggle) < 240.0 and Phys.has(pc, "cpu") and Phys.is_pga(Phys.part(pc, "cpu")) and float(pc.paste) > 0.2 and _rng.randf() < 0.6:
		_g["torn"] = true
		Sfx.play("bad")
		Sfx.vibrate(200)


func carry_drop(p: Vector2) -> void:
	var g := _g
	_g = {}
	if _carry.is_empty():
		return
	var at: Vector2 = p - (_carry.grab as Vector2)
	var seat := _sp(_carry.anchor)
	if _carry.from == "pc":
		if (at.distance_to(seat) < 60.0 or (_carry.cat == "cool" and not g.has("free"))) and not g.has("torn"):
			_put_back()
			return
		_take_out(p.y > size.y - tray_h - 30.0, g.has("torn"))
		return
	if p.y > size.y - tray_h - 30.0:
		put_away()
		return
	if _carry.cat == "case" or minf(at.distance_to(seat), p.distance_to(seat)) < 115.0:
		_arrive()
	elif _carry.stage != "fit":
		if _carry.get("brought", false):
			_follow(p)
		elif (_carry.placed as Array).is_empty():
			put_away()
		else:
			_place(Vector3(-0.06, 0.02, 0.08))


func put_away() -> void:
	if not _carry.is_empty():
		Sfx.play("box")
	_free_carry()
	world.set_focus(true)


func _put_back() -> void:
	var n: Node3D = world.part_nodes.get(_carry.get("cat", ""))
	if n:
		n.visible = true
	_free_carry()


func _take_out(to_box: bool, torn := false) -> void:
	var cat := str(_carry.cat)
	var inst: Dictionary = _carry.inst
	_free_carry()
	_before_out(cat)
	if not Game.uninstall(pc, cat):
		var n: Node3D = world.part_nodes.get(cat)
		if n:
			n.visible = true
		return
	if torn and Phys.has(pc, "cpu"):
		Game.set_fault(pc.parts.cpu, "cpu_pins")
		Phys.put(pc, "mb", "lever", false)
		Game.uninstall(pc, "cpu")
		say.emit("HD_CPU_CAME")
	_dirty = true
	worked.emit()
	Sfx.play("box" if to_box else "pop")
	if not to_box:
		held.emit(inst)


## Notes that belong to a part and would be wrong for the next one in its place.
func _before_out(cat: String) -> void:
	var h: Dictionary = Phys.half(pc).duplicate()
	for id in {"mb": ["atx", "eps", "sata_d", "fan"], "psu": ["atx", "eps", "gpu", "sata_p"], "gpu": ["gpu"], "sto": ["sata_d", "sata_p"], "cool": ["fan"]}.get(cat, []):
		h.erase(id)
	Phys.put(pc, "sys", "half", h)
	match cat:
		"cool":
			if float(pc.paste) > 0.05:
				Phys.put(pc, "cpu", "goo", true)
			Phys.put(pc, "cpu", "paste", 0.0)
			pc.parts.cool["used"] = true
		"mb":
			Phys.put(pc, "case", "st", Phys.standoffs(pc))
			Phys.put(pc, "sys", "tie", 0)
			Phys.put(pc, "sys", "rt", 0)
			if Phys.has(pc, "sto") and not Phys.is_nvme(pc):
				Phys.put(pc, "sto", "p", Phys.plugged(pc, "sata_p"))
				Phys.put(pc, "sto", "d", false)
				Phys.put(pc, "sto", "cable", false)
		"psu":
			Phys.put(pc, "sys", "tie", 0)
			Phys.put(pc, "sys", "rt", 0)
			if Phys.has(pc, "sto") and not Phys.is_nvme(pc):
				Phys.put(pc, "sto", "d", Phys.plugged(pc, "sata_d"))
				Phys.put(pc, "sto", "p", false)
		"gpu":
			Phys.put(pc, "case", "cov", Phys.covers(pc))


## The part has reached its place: does it go in at all? "" or the line that tells what is felt.
func _wont_fit() -> String:
	var inst: Dictionary = _carry.inst
	var cat := str(_carry.cat)
	if cat != "case" and Phys.panel_on(pc):
		return "HD_NF_CLOSED"
	var err: String = Game.fit_error(pc, inst)
	if err != "":
		return NOFIT.get(err, "HD_NF_NOWHERE")
	match cat:
		"cpu":
			if not Phys.on(pc, "mb", "lever") or (not Phys.is_pga(Phys.part(pc, "mb")) and not Phys.on(pc, "mb", "plate")):
				return "HD_NF_LEVER"
		"ram":
			if (Phys.bits(pc, "mb", "rl", 0) >> (int(_carry.get("slot", 1)) * 2)) & 3 != 3:
				return "HD_NF_LATCH"
		"gpu":
			if Phys.covers(pc) != 3:
				return "HD_NF_COVERS"
		"sto":
			if str(Data.parts[inst.id].kind) == "nvme" and Phys.on(pc, "mb", "sink", true):
				return "HD_NF_SINK"
	return ""


func _arrive() -> void:
	var why := _wont_fit()
	if why != "":
		_refuse(why)
		if _carry.cat == "ram" and not (_carry.placed as Array).is_empty():
			_place(Vector3(-0.06, 0.02, 0.08))
		else:
			_free_carry()
		return
	if int(_carry.turns) > 1:
		_carry["stage"] = "fit"
		_place(_carry.lift)
		Sfx.play("flip")
		carry_changed.emit()
		return
	_seat()


func turn() -> void:
	if _carry.is_empty() or int(_carry.turns) < 2:
		return
	_carry["rot"] = (int(_carry.rot) + 1) % int(_carry.turns)
	Sfx.play("flip")
	_place(_carry.offset)


## Pressing a part into its place. A part that is turned wrong stops halfway; forcing it breaks the pins.
func _push(d: float) -> void:
	if _carry.is_empty():
		_g = {}
		return
	var wrong: bool = int(_carry.rot) != 0 and _carry.cat in ["cpu", "ram"]
	var was: float = _g.v
	_g["v"] = was + d / 0.5
	var k := minf(float(_g.v), 0.35 if wrong else 1.0)
	_place((_carry.lift as Vector3) * (1.0 - k))
	if not wrong:
		if float(_g.v) >= 1.0:
			_g = {}
			_seat()
		return
	if was < 0.35 and float(_g.v) >= 0.35:
		Sfx.play_pitch("snap", 0.6)
		Sfx.vibrate(40)
	if float(_g.v) >= 3.2:
		_g = {}
		var inst: Dictionary = _carry.inst
		inst["c"] = maxi(5, int(inst.c) - 10)
		if _carry.cat == "cpu":
			if Phys.is_pga(Data.parts[inst.id]):
				Game.set_fault(inst, "cpu_pins")
			else:
				Game.set_fault(pc.parts.mb, "mb_pins")
		say.emit("HD_CRACK")
		Sfx.play("bad")
		Sfx.vibrate(200)
		_place(_carry.lift)


func _seat() -> void:
	var inst: Dictionary = _carry.inst
	var cat := str(_carry.cat)
	var flags := Phys.loose_flags(pc, inst)
	var q := -1.0
	match cat:
		"ram":
			var placed: Array = _carry.placed
			placed.append(int(_carry.get("slot", 1)))
			if placed.size() < clampi(int(Data.parts[inst.id].get("sticks", 2)), 1, 2):
				# the first stick stays in its slot, the second one is in the hand
				_place(Vector3(0, 0, 0.0055))
				(_carry.temps as Array).append(_carry.node)
				var n: Node3D = world.ram_stick(str(inst.id), Geo.RAM_X[1])
				world.pc_root.add_child(n)
				_carry["node"] = n
				_carry["rot"] = 0 if Phys.guide() else _rng.randi() % 2
				_carry["stage"] = "drag"
				_carry["slot"] = _slot_near(_sp(_carry.anchor) + Vector2(-60, 0))
				_place(Vector3(-0.06, 0.02, 0.08))
				_tick()
				carry_changed.emit()
				return
			placed.sort()
			flags["slots"] = placed.duplicate()
			flags["dual"] = placed.size() > 1 and (int(placed[0]) < 2) != (int(placed[1]) < 2)
		"psu":
			flags["fan_down"] = int(_carry.rot) == 0
		"cool":
			flags["turned"] = int(_carry.rot) != 0       # the fan blows against the case fans
			var amount := float(Phys.flag(pc, "cpu", "paste", 0.0))
			var goo := Phys.on(pc, "cpu", "goo")
			if amount < 0.05 and str(Data.parts[inst.id].get("kind", "")) == "stock" and not inst.get("used", false):
				amount = 0.6                             # stock coolers carry a printed pad of paste
			q = Phys.paste_quality(amount, goo) if amount >= 0.05 else (0.15 if goo else 0.0)
	_live("mb")
	_free_carry()
	if not Game.install(pc, inst, flags):
		_dirty = true
		return
	if q >= 0.0:
		_screwed.clear()
		inst["used"] = true
		if q >= 0.2:
			Game.set_paste(pc, q)
		else:
			pc["paste"] = q
	if cat == "mb":
		Phys.put(pc, "sys", "half", {})
	_tick()
	_dirty = true
	worked.emit()


# ---------------------------------------------------------------- air, brush, paste, wipes, meter

func _rub(d: float) -> void:
	var at := _sp((_g.t as Dictionary).p)
	if _pos.distance_to(at) > 110.0:
		return
	if tool == "paste":
		var a := minf(1.2, float(Phys.flag(pc, "cpu", "paste", 0.0)) + d * 0.42)
		Phys.put(pc, "cpu", "paste", a)
		world.show_paste(a, Phys.on(pc, "cpu", "goo"))
		if _sound <= 0.0:
			_sound = 0.2
			Sfx.play_pitch("hiss", 1.6)
	elif float(_g.way) > 0.0 and (Phys.on(pc, "cpu", "goo") or float(Phys.flag(pc, "cpu", "paste", 0.0)) > 0.0):
		if _sound <= 0.0:
			_sound = 0.15
			Sfx.play_pitch("flip", randf_range(1.0, 1.3))
		if float(_g.way) > 620.0:
			Phys.put(pc, "cpu", "goo", false)
			Phys.put(pc, "cpu", "paste", 0.0)
			world.show_paste(0.0)
			_g = {}
			_tick()
			_commit()


func _stroke(d: float) -> void:
	var hit: Dictionary = world.pick(_pos + Vector2(0, -70))
	if hit.is_empty():
		hit = world.pick(_pos)
	var strong := Game.tools.has("compressor")
	var rate := 0.0
	if tool == "air":
		rate = 1.1 if strong else 0.55
		if _sound <= 0.0:
			_sound = 0.16
			Sfx.play_pitch("hiss", 1.25 if strong else 1.0)
	elif float(_g.way) > 4.0:
		rate = 0.8
		_g["way"] = 0.0
		if _sound <= 0.0:
			_sound = 0.14
			Sfx.play_pitch("flip", randf_range(1.1, 1.4))
	if hit.is_empty() or rate <= 0.0:
		return
	var off: float = world.wipe_dust(hit.pos, 0.06 if strong else 0.048, rate * 4.0 * d)
	if tool == "air" and hit.fan != null:
		world.blow_fan(hit.fan, 42.0)
	var cat := str(hit.cat)
	if not Phys.has(pc, cat):
		return
	var inst: Dictionary = pc.parts[cat]
	var was := float(inst.get("d", 0.0))
	if was <= 0.0:
		return
	var v := maxf(0.0, was - rate * d)
	inst["d"] = v if v > 0.07 else 0.0
	_dusted[cat] = inst["d"]
	world.set_part_dust(cat, inst["d"])
	if _puff <= 0.0 and off > 0.1:
		_puff = 0.12
		world.dust_puff(world.pc_root.to_local(hit.pos), 14)


func _stroke_end() -> void:
	for cat in _dusted:
		Game.set_dust(pc, cat, _dusted[cat])
	_dusted.clear()
	if _dirt0 > 0.15 and Game.pc_dirt(pc) < 0.08:
		_dirt0 = 0.0
		Game.finish_clean(pc)
		world.reset_dust_mask()
		Sfx.play("snap")
		Sfx.vibrate(40)
		worked.emit()


func _probe(p: Vector2) -> void:
	var best := ""
	var at := Vector3.ZERO
	var bd := 70.0
	var spots: Array = []
	if Phys.has(pc, "mb") and not Phys.panel_on(pc):
		spots.append(["battery", Things.BATTERY])
		for id in ["atx", "eps", "gpu"]:
			var s := Things.socket(pc, id)
			if not s.is_empty() and Phys.plugged(pc, id):
				spots.append([id, s.p])
	if not Phys.panel_on(pc):
		for c in _loose:
			if c.id in ["atx", "eps", "gpu", "sata_p"]:
				spots.append([c.id, c.p])
	for s in spots:
		var d := p.distance_to(_sp(s[1]))
		if d < bd:
			bd = d
			best = s[0]
			at = s[1]
	Sfx.play("click")
	_lcd = {"p": p, "at": at, "t": _t, "r": Phys.measure(pc, best, power != null and power.on) if best != "" else {"v": 0.0, "noise": 0.0}}


# ---------------------------------------------------------------- guide and drawing

func _find_marks() -> void:
	_marks.clear()
	if pc.is_empty() or not _g.is_empty():
		return
	if not _carry.is_empty():
		_marks.append({"at": _carry.anchor, "r": 60.0})
		return
	var hint := ""
	for t in _things:
		if t.todo and _sees(t.p, t.n, t.through):
			_marks.append({"at": t.p, "r": clampf(float(t.r), 28.0, 44.0)})
			hint = str(t.hint) if hint == "" else hint
	if _marks.is_empty():
		for c in _loose:
			for s in Things.sockets(pc):
				if s.id == c.id and c.id in ["atx", "eps", "gpu", "sata_d", "sata_p", "fan", "front"]:
					_marks.append({"at": c.p, "r": 40.0, "to": s.p})
					hint = {"atx": "FL_PLUG_ATX", "eps": "FL_PLUG_EPS", "gpu": "FL_PLUG_GPU", "sata_d": "FL_PLUG_SATA_D", "sata_p": "FL_PLUG_SATA_P",
						"fan": "FL_COOL_FAN", "front": "FL_FRONT"}[c.id]
					break
			if not _marks.is_empty():
				break
	set_meta("hint", hint)


func _draw() -> void:
	if world == null:
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.5)
	for m in _marks:
		var p := _sp(m.at)
		if m.has("to") and _g.is_empty():
			var b := _sp(m.to)
			draw_line(p, b, Color(UI.GREEN, 0.35 + 0.25 * pulse), 4)
			draw_arc(b, 26.0, 0, TAU, 32, UI.GREEN, 4)
		draw_arc(p, float(m.r) + pulse * 6.0, 0, TAU, 40, Color(UI.DARK, 0.7), 8)
		draw_arc(p, float(m.r) + pulse * 6.0, 0, TAU, 40, UI.GREEN, 4)
	if _down and tool != "hand" and _g.get("k", "") in ["hold", "stroke", "rub", "meter"]:
		draw_texture_rect(Icons.tex(TOOL_ICON[tool], 72), Rect2(_pos + Vector2(-36, -128), Vector2(72, 72)), false, UI.TEXT)
	match str(_g.get("k", "")):
		"hold":
			_arc(_sp((_g.t as Dictionary).p), minf(1.0, _g.v))
		"push":
			if not _carry.is_empty():
				_arc(_sp(_carry.anchor), minf(1.0, _g.v))
		"rub":
			_arc(_sp((_g.t as Dictionary).p), minf(1.0, float(Phys.flag(pc, "cpu", "paste", 0.0)) / 1.2) if tool == "paste" else minf(1.0, float(_g.way) / 620.0))
	if not _carry.is_empty() and _carry.cat == "ram" and _carry.from != "pc" and _g.get("k", "") == "carry":
		var s: int = _carry.get("slot", 1)
		_label(_sp(Vector3(Geo.RAM_X[s], Geo.RAM_Y1 + 0.016, Geo.MB_Z)), ["A1", "A2", "B1", "B2"][s])
	if not _lcd.is_empty():
		_draw_lcd()


## Quiet feedback of how far a screw is, no colour of right or wrong.
func _arc(p: Vector2, v: float) -> void:
	draw_arc(p, 40, 0, TAU, 40, Color(UI.DARK, 0.55), 7)
	draw_arc(p, 40, -PI / 2, -PI / 2 + TAU * v, 40, UI.TEXT, 5)


func _label(p: Vector2, text: String) -> void:
	var w := UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_style_box(UI.box(Color(UI.DARK, 0.85), 8, 0), Rect2(p + Vector2(-w * 0.5 - 8, -22), Vector2(w + 16, 28)))
	draw_string(UI.font_bold, p + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.TEXT)


func _draw_lcd() -> void:
	var r := Rect2(Vector2(clampf(_lcd.p.x - 90, 16, size.x - 196), clampf(_lcd.p.y - 190, 200, size.y - 300)), Vector2(180, 84))
	draw_style_box(UI.box(Color("2c3338"), 16, 0, Color("ffb43d"), 3), r)
	draw_style_box(UI.box(Color("a9b8a0"), 8, 0), r.grow(-12))
	var m: Dictionary = _lcd.r
	var wave := sin(float(int(_t * 5.0)) * 12.9)
	var text := "%.2f V" % maxf(0.0, float(m.v) + wave * float(m.noise))
	var w := UI.font_title.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	draw_string(UI.font_title, Vector2(r.get_center().x - w * 0.5, r.get_center().y + 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("1a211a"))
	draw_line(Vector2(r.get_center().x, r.end.y), _lcd.p, Color("c2372f"), 4)
