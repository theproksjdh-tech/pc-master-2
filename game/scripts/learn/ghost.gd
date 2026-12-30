extends Control
## The finger in the videos. It plays a job the way a good technician would, through the same touch input as the
## player's finger. Coordinates are those of the job (the studio's picture).

signal finished

var g: Control                 # the job: flow, minigame
var paused := false
var talking: Callable          # is the host still saying the line of this step?
var part := 0.0                # own progress for jobs without steps
var _p := Vector2(360, 1500)
var _down := false
var _shown := false
var _press_a := 0.0
var _tex: Texture2D
var _over := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex = Tg.emoji("1f446")


func _process(d: float) -> void:
	_press_a = move_toward(_press_a, 1.0 if _down else 0.0, d * 7.0)
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	if _press_a > 0.0:
		draw_circle(_p, 46.0 * _press_a, Color(1, 1, 1, 0.20 * _press_a), true, -1, true)
		draw_arc(_p, 46.0 * _press_a, 0, TAU, 40, Color(1, 1, 1, 0.75 * _press_a), 4.0, true)
	var s := lerpf(120.0, 106.0, _press_a)
	var at := _p - Vector2(s * 0.42, s * 0.05)
	draw_texture_rect(_tex, Rect2(at + Vector2(5, 8), Vector2(s, s)), false, Color(0, 0, 0, 0.38))
	draw_texture_rect(_tex, Rect2(at, Vector2(s, s)), false, Color.WHITE)


# ---------------------------------------------------------------- the hand

func f() -> void:
	await get_tree().process_frame
	while paused:
		await get_tree().process_frame


func sec(t: float) -> void:
	while t > 0.0:
		await f()
		t -= get_process_delta_time()


## Waits until the host has explained the step.
func listen() -> void:
	await sec(0.15)
	var n := 0.0
	while talking.is_valid() and talking.call() and n < 9.0:
		await f()
		n += get_process_delta_time()
	await sec(0.2)


func ok() -> bool:
	return is_instance_valid(g) and not g._finished


func _touch(c: Control, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = _p
	_down = pressed
	c._gui_input(e)


func glide(p: Vector2, c: Control = null, t := -1.0) -> void:
	if not p.is_finite():
		return
	if not _shown:
		_p = Vector2(size.x * 0.8, size.y + 60)
		_shown = true
	var a := _p
	var total := t if t >= 0.0 else clampf(a.distance_to(p) / 1000.0, 0.10, 0.65)
	var k := 0.0
	while k < 1.0:
		await f()
		k = minf(1.0, k + get_process_delta_time() / maxf(0.02, total))
		var was := _p
		_p = a.lerp(p, k * k * (3.0 - 2.0 * k) if t < 0.0 else k)
		if c != null and is_instance_valid(c):
			var e := InputEventMouseMotion.new()
			e.position = _p
			e.relative = _p - was
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
			c._gui_input(e)


func down(c: Variant) -> void:
	if is_instance_valid(c):
		_touch(c, true)


func up(c: Variant) -> void:
	if is_instance_valid(c):
		_touch(c, false)
	_down = false


func tap(c: Control, p: Vector2) -> void:
	await glide(p)
	down(c)
	await sec(0.09)
	up(c)
	await sec(0.12)


func drag(c: Control, a: Vector2, b: Vector2, t := 0.8, stay := 0.0) -> void:
	await glide(a)
	down(c)
	await sec(0.08)
	await glide(b, c, t)
	await sec(stay)
	up(c)
	await sec(0.12)


## Holds a finger until `until` says so.
func hold(c: Control, p: Vector2, until: Callable, limit := 6.0) -> void:
	await glide(p)
	down(c)
	while limit > 0.0 and is_instance_valid(c) and not until.call():
		await f()
		limit -= get_process_delta_time()
	up(c)
	await sec(0.12)


## Circles over a place while the finger is down.
func stir(c: Control, o: Vector2, r: float, until: Callable, limit := 14.0, w := 5.0) -> void:
	await glide(o + Vector2(r, 0))
	down(c)
	var t := 0.0
	while t < limit and is_instance_valid(c) and not until.call():
		t += get_process_delta_time()
		await glide(o + Vector2.from_angle(t * w) * r, c, 0.0)
	up(c)
	await sec(0.12)


## Rubs a rectangle in rows.
func rub(c: Control, r: Rect2, until: Callable, rows := 6, passes := 4, upright := false) -> void:
	await glide(r.position)
	down(c)
	for n in passes:
		for i in rows:
			var k := float(i) / maxf(1.0, rows - 1)
			var a := r.position + (Vector2(r.size.x * k, 0) if upright else Vector2(0, r.size.y * k))
			var b := a + (Vector2(0, r.size.y) if upright else Vector2(r.size.x, 0))
			if i % 2 == 1:
				var s := a
				a = b
				b = s
			await glide(a, c, 0.05)
			await glide(b, c, a.distance_to(b) / 1100.0)
			if not is_instance_valid(c) or until.call():
				up(c)
				return
	up(c)


func click(b: Button) -> void:
	if b == null or not is_instance_valid(b):
		return
	await glide(b.get_global_rect().get_center())
	_down = true
	await sec(0.12)
	_down = false
	if is_instance_valid(b) and not b.disabled:
		b.pressed.emit()
	await sec(0.2)


func button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and not b.is_queued_for_deletion():
			return b
	return null


# ---------------------------------------------------------------- the jobs

func play(l: Dictionary) -> void:
	while is_instance_valid(g) and (g.get("_area") is Rect2 and (g._area as Rect2).size == Vector2.ZERO):
		await f()
	await sec(0.3)
	if l.has("flow"):
		await _flow()
	else:
		if "_skilled" in g:
			g._skilled = true
		match str(l.mg):
			"service": await _service()
			"solder":
				match str(l.mode):
					"caps": await _caps()
					"smd": await _smd()
					"conn": await _conn()
					_: await _bga()
			"gpusvc": await _gpu()
			"psusvc": await _psu()
			"chipswap": await _chip()
	_shown = false
	if not _over:
		_over = true
		finished.emit()


func progress() -> float:
	if not is_instance_valid(g):
		return 1.0
	if g._finished:
		return 1.0
	if "steps" in g:
		return part if g.steps.size() == 1 else float(g._si) / g.steps.size()
	if "_steps" in g:
		var sub: Variant = g.get("_sub")
		if g._steps.is_empty():
			return float(sub._si) / maxf(1.0, sub._steps.size()) if sub is Control and is_instance_valid(sub) else part
		if str((g._s as Dictionary).get("type", "")) == "dust":
			return (g._si + clampf(float(g._clean), 0.0, 1.0)) / g._steps.size()
		return float(g._si) / g._steps.size()
	return float(g._si) / g.STEPS.size()


## The line the job shows for the current step.
func line() -> String:
	if not is_instance_valid(g):
		return ""
	if g.get("_text") is String:
		return str(g._text)
	if g.get("_step") is Label:
		return str(g._step.text)
	var sub: Variant = g.get("_sub")
	if sub is Control and is_instance_valid(sub):
		return str(sub._hint.text)
	return str(g._hint.text) if g.get("_hint") is Label else ""


func _b(p: Vector2) -> Vector2:
	return g._c + p * g._k


func _service() -> void:
	var guard := 0
	while ok() and g.step() != "done" and guard < 60:
		guard += 1
		var s: String = g.step()
		await listen()
		if not ok():
			return
		var path: Array = g._path(s)
		if s in ["seat", "pick"]:
			g._flip = false
		if s == "fclip":
			g._rot = 0
		var same := func(): return not ok() or g.step() != s
		if not path.is_empty():
			await drag(g, _b(path[0]), _b(path[1]), 0.8)
		else:
			match s:
				"volt":
					for b in g._tools.find_children("*", "Button", true, false):
						if ok() and g.step() == "volt" and str(b.text).contains(str(g._need)):
							await click(b)
					if ok() and g.step() == "volt":
						g._volt(g._need)
				"erase":
					await rub(g, Rect2(_b(Vector2(-280, -110)), Vector2(560, 190) * g._k), same, 14, 4, true)
				"brush":
					await stir(g, _b(g.FC), 62.0 * g._k, same, 12.0, 6.0)
				"wipe", "card":
					await drag(g, _b(Vector2(-270, -20)), _b(Vector2(285, -20)), 1.3)
				"bend":
					for x in g._items:
						if ok() and not x.ok:
							var at: Vector2 = g._pin_at(x.c)
							var o: Vector2 = x.o
							await drag(g, _b(at + o), _b(at + o - o / 0.75), 0.6)
				"pick":
					for x in g._items:
						if x.err == "":
							await drag(g, _b(x.home), _b(g.SOCK + Vector2(0, 40)), 0.8)
				"oil":
					await hold(g, _b(g.FC), func(): return not ok() or g._v >= 0.6)
				"spin":
					await stir(g, _b(g.FC), 170.0 * g._k, func(): return not ok() or g._spin > 20.0, 3.0, 9.0)
					var w := 0.0
					while ok() and g.step() == "spin" and w < 2.0:
						await f()
						w += get_process_delta_time()
				_:
					await hold(g, _b(g._hold_at(s)), same)


# --- soldering

func _tool(id: String) -> void:
	for b in g._tools.find_children("*", "Button", true, false):
		if str(b.get_meta("tool", "")) == id:
			await click(b)
			return


func _heat(goal: int) -> void:
	var box: Node = g._temp_l.get_parent()
	var up_b: Button = box.get_child(g._temp_l.get_index() + 1)
	var key := "air" if g._tool == "air" else "iron"
	await glide(up_b.get_global_rect().get_center())
	for i in 14:
		if int(g._deg[key]) >= goal:
			break
		_down = true
		await sec(0.07)
		up_b.pressed.emit()
		_down = false
		await sec(0.09)


func _wick(rows: Array, half: float) -> void:
	await _tool("wick")
	for n in 7:
		for r in rows:
			if g._j.all(func(x): return x.old < 0.1):
				return
			await drag(g, _b(r - Vector2(half, 0)), _b(r + Vector2(half, 0)), 0.7)


func _new_part() -> void:
	await _tool("tweezers")
	await listen()
	for x in g._tray:
		if x.err == "":
			for i in 3:
				if int(x.rot) == 0:
					break
				await tap(g, _b(x.home))
				await sec(0.25)
			await drag(g, _b(x.home), _b(g.O + Vector2(0, 50)), 0.9)
			return


func _power() -> void:
	await listen()
	var box: Node = g._temp_l.get_parent()
	await click(box.get_child(box.get_child_count() - 1))


func _caps() -> void:
	await listen()
	await _tool("iron")
	await _heat(360)
	for x in g._j:
		await hold(g, _b(x.p), func(): return x.soft > 5.0, 3.0)
	part = 0.2
	await _tool("tweezers")
	await drag(g, _b(g.O), _b(g.O + Vector2(-190, 200)), 0.6)
	part = 0.3
	await listen()
	await _tool("flux")
	for x in g._j:
		await tap(g, _b(x.p))
	await _wick(g._j.map(func(x): return x.p), 44.0)
	part = 0.55
	await _new_part()
	part = 0.7
	await listen()
	await _tool("wire")
	for x in g._j:
		await hold(g, _b(x.p), func(): return x.amt > 0.75, 5.0)
	part = 0.9
	await _power()


## Flux, hot air, tweezers, wick: the old part is off and the pads are clean.
func _air_off(rows: Array, half: float) -> void:
	g._deg.iron = 360
	await listen()
	await _tool("flux")
	for x in g._j:
		if not x.flux:
			await tap(g, _b(x.p))
	part = 0.12
	await _tool("air")
	await _heat(360)
	await listen()
	await stir(g, _b(g.O), 55.0 * g._k, func(): return not ok() or g._free(), 16.0, 7.0)
	part = 0.3
	await _tool("tweezers")
	await drag(g, _b(g.O), _b(g.O + Vector2(-190, 200)), 0.5)
	await listen()
	await _wick(rows, half)
	part = 0.5


func _smd() -> void:
	await _air_off(g._j.map(func(x): return x.p), 44.0)
	await _tool("wire")
	await listen()
	for x in g._j:
		await hold(g, _b(x.p), func(): return not ok() or x.amt > 0.55, 4.0)
	part = 0.65
	await _new_part()
	part = 0.75
	await _tool("air")
	await listen()
	await stir(g, _b(g.O), 55.0 * g._k, func(): return not ok() or g._joined(), 16.0, 7.0)
	part = 0.9
	while ok() and g._temp > 125.0:
		await f()
	await _power()


func _conn() -> void:
	await _air_off([g.O + Vector2(0, -36), g.O + Vector2(0, 36)], 150.0)
	await _new_part()
	part = 0.65
	await _tool("flip")
	await _tool("flux")
	for x in g._pins:
		if not x.flux:
			await tap(g, _b(x.p))
	part = 0.75
	await _tool("wire")
	await listen()
	for r in 2:
		await drag(g, _b(g._pins[r * 4].p - Vector2(55, 0)), _b(g._pins[r * 4 + 3].p + Vector2(55, 0)), 1.8)
	for x in g._pins:
		if ok() and x.a < 0.5:
			await hold(g, _b(x.p), func(): return not ok() or x.a > 0.6, 2.0)
	part = 0.9
	while ok() and g._temp > 125.0:
		await f()
	await _power()


func _bga() -> void:
	g._deg.iron = 360
	await listen()
	await _tool("flux")
	for x in g._j:
		if not x.flux:
			await tap(g, _b(x.p))
	part = 0.1
	await _tool("heater")
	await listen()
	while ok() and g._base < 126.0:
		await f()
	await _tool("air")
	await _heat(360)
	part = 0.2
	await listen()
	await stir(g, _b(g.O), 50.0 * g._k, func(): return not ok() or g._free(), 16.0, 7.0)
	part = 0.4
	await _tool("tweezers")
	await drag(g, _b(g.O), _b(g.O + Vector2(-190, 200)), 0.5)
	await listen()
	await _wick([g.O + Vector2(0, -52), g.O, g.O + Vector2(0, 52)], 95.0)
	part = 0.6
	await _new_part()
	part = 0.7
	await _tool("air")
	await listen()
	await stir(g, _b(g.O), 50.0 * g._k, func(): return not ok() or g._joined(), 16.0, 7.0)
	part = 0.9
	await _tool("heater")
	while ok() and g._temp > 125.0:
		await f()
	await _power()


# --- full service

func _until_stage(st: String) -> Callable:
	return func(): return not is_instance_valid(g) or g._stage() != st


func _screw_all(order: Array, st: String) -> void:
	for sc in order:
		if not is_instance_valid(g) or g._stage() != st:
			return
		var want: bool = not sc.out
		await hold(g, g._sp(sc.bp), func(): return not is_instance_valid(g) or sc.out == want, 2.5)


func _gpu() -> void:
	var last := ""
	var tries := 0
	while is_instance_valid(g) and g._stage() != "done" and tries < 90:
		tries += 1
		var st: String = g._stage()
		if st != last:
			last = st
			await listen()
		var mid: Vector2 = g._area.get_center()
		var vram: Array = g._board.els.filter(func(e): return e.t == "vram")
		var strip: Vector2 = g._sp(g._vrm_rect().get_center())
		match st:
			"back":
				await _screw_all(g._screws, st)
			"tighten":
				var o: Array = g._screws.duplicate()
				o.sort_custom(func(a, b): return (int(a.n) if a.x else 9) < (int(b.n) if b.x else 9))
				await _screw_all(o, st)
			"unplug":
				var a: Vector2 = g._plug_sp()
				await drag(g, a, a - Vector2(132, 0), 0.6)
			"plug":
				var a: Vector2 = g._plug_sp()
				await drag(g, a, a + Vector2(132, 0), 0.6)
			"lift":
				await drag(g, mid + Vector2(0, 150), mid - Vector2(0, 200), 0.9)
			"close":
				await drag(g, mid - Vector2(0, 200), mid + Vector2(0, 150), 0.9)
			"measure":
				await tap(g, g._sp(vram[0].pos))
				await sec(0.8)
				await tap(g, strip)
				await sec(1.0)
			"peel":
				for e in vram:
					await tap(g, g._sp(e.pos))
				await tap(g, strip)
			"clean":
				var c: Vector2 = g._sp(Vector2(270, 300))
				var z: float = g._board.xf.get_scale().x
				await rub(g, Rect2(c - Vector2(60, 60) * z, Vector2(120, 120) * z), func(): return not is_instance_valid(g) or g._stage() != st or g._board.gpu.old_paste <= 0.0, 6, 3)
				for q in g._board.gpu.residue:
					if g._stage() != st:
						break
					if q.a > 0.0:
						await stir(g, g._sp(q.pos), 9.0, func(): return q.a <= 0.0, 1.0, 12.0)
			"pads":
				for t in [["vram", g._t_vram], ["vrm", g._t_vrm]]:
					for b in g._tools.get_children():
						if b.has_meta("t") and is_equal_approx(float(b.get_meta("t")), float(t[1])):
							await click(b)
					for e in (vram.map(func(e): return g._sp(e.pos)) if t[0] == "vram" else [strip]):
						await tap(g, e)
						await tap(g, e)
				for b in g._tools.get_children():
					if b.has_meta("next"):
						await click(b)
			"paste":
				await hold(g, g._sp(Vector2(270, 300)), func(): return g._paste >= 0.66, 4.0)
			_:
				await sec(0.2)
	await listen()
	if is_instance_valid(g):
		await click(g._btn)


func _psu() -> void:
	var last := ""
	var tries := 0
	while is_instance_valid(g) and g._stage() != "done" and tries < 60:
		tries += 1
		var st: String = g._stage()
		if st != last:
			last = st
			await listen()
		var mid: Vector2 = g._area.get_center()
		match st:
			"screws", "screws_in":
				await _screw_all(g._screws, st)
			"lid":
				await drag(g, mid - Vector2(140, 0), mid + Vector2(140, 0), 0.8)
			"close":
				await drag(g, mid + Vector2(140, 0), mid - Vector2(140, 0), 0.8)
			"unplug":
				var a: Vector2 = g._hdr_sp()
				await drag(g, a, a - Vector2(0, 98), 0.5)
			"plug":
				var a: Vector2 = g._hdr_sp() - Vector2(0, 60)
				await drag(g, a, a + Vector2(0, 98), 0.5)
			"discharge":
				await hold(g, g._cap_sp(), _until_stage(st), 8.0)
			"dust":
				for q in g._dust:
					if g._stage() != st:
						break
					if q.a > 0.0:
						await stir(g, g._sp(q.bp), 12.0, func(): return q.a <= 0.0, 1.0, 14.0)
			"fan":
				var c: Vector2 = g._fan_c()
				if g._hair > 0.0:
					await stir(g, c, 24.0, func(): return g._hair <= 0.0, 3.0, 9.0)
				elif not g._fan_dirt.all(func(d): return d.a <= 0.0):
					await stir(g, c, 128.0, func(): return g._fan_dirt.all(func(d): return d.a <= 0.0), 8.0, 3.0)
					await listen()
				else:
					await tap(g, c)
					await sec(0.5)
			_:
				await sec(0.2)
	await listen()
	if is_instance_valid(g):
		await click(g._btn)


func _chip() -> void:
	var last := ""
	var tries := 0
	while is_instance_valid(g) and g._stage() != "done" and tries < 60:
		tries += 1
		var st: String = g._stage()
		if st != last:
			last = st
			if st != "lift":
				await listen()
		var chip: Vector2 = g._sp(g._chip_pos)
		var z: float = g._sc()
		match st:
			"preheat":
				await hold(g, g._area.get_center(), _until_stage(st), 6.0)
			"desolder", "melt_balls", "solder":
				# heat up, let go before it gets too hot; the solder stays liquid for a while
				await hold(g, chip if st != "melt_balls" else g._area.get_center(), func(): return g._stage() != st or g._temp > 242.0, 9.0)
				while is_instance_valid(g) and g._stage() == st and g._temp > 220.0:
					await f()
			"lift":
				await drag(g, chip, chip - Vector2(0, 240), 0.5)
			"clean":
				await rub(g, Rect2(g._sp(g.FOOT - Vector2(74, 74)), Vector2(148, 148) * z), _until_stage(st), 9, 5)
			"reball":
				var r: Rect2 = g._reball_rect()
				await rub(g, r.grow(-10), _until_stage(st), 9, 3)
			"place":
				for i in 4:
					if g._chip_rot == 0:
						break
					await click(g._tools.get_child(0))
				await drag(g, chip, g._sp(g.FOOT), 0.9)
			_:
				await sec(0.2)
	await listen()
	if is_instance_valid(g):
		await click(g._btn)


# ---------------------------------------------------------------- the 3D bench

func _flow() -> void:
	var guard := 0
	var last: Variant = null
	while is_instance_valid(g) and not g._finished and guard < 260:
		guard += 1
		if g._sub != null and is_instance_valid(g._sub):
			await _cpu3d(g._sub)
			last = null
			continue
		if g._wait >= 0.0 or g._s.is_empty():
			await sec(0.1)
			continue
		var s: Dictionary = g._s
		if not is_same(s, last):
			last = s
			await sec(0.7)          # the camera flies to the place
			await listen()
			if not is_instance_valid(g) or not is_same(g._s, s):
				continue
		match str(s.type):
			"tap": await _f_tap(s)
			"hold": await _f_hold(s)
			"twist": await _f_twist(s)
			"swipe":
				var a: Vector2 = g._sp(s.p)
				var dir: Vector2 = (g._sp(s.to) - a).normalized()
				await drag(g, a, a + dir * (float(s.get("len", 130.0)) + 6.0), 0.6)
			"drag": await _f_drag(s)
			"plug": await _f_plug(s)
			"choose": await click(button(g, tr(s.options[0].text)))
			"front": await _f_front(s)
			"dust": await _f_dust(s)
			_: await sec(0.2)
		await sec(0.1)


func _f_tap(s: Dictionary) -> void:
	var tg: Array = s.targets
	if str(s.text) == "FL_RAM_SLOTS":
		for k in [1, 3]:
			await tap(g, g._sp(tg[k].p))
			await sec(0.3)
		return
	if str(s.text) == "FL_RAM_SLOT1":
		await tap(g, g._sp(tg[1].p))
		return
	for t in tg:
		if not is_same(g._s, s):
			return
		if not t.get("done", false) and t.get("ok", true):
			await tap(g, g._sp(t.p))


func _f_hold(s: Dictionary) -> void:
	for t in s.targets:
		if not is_instance_valid(g) or not is_same(g._s, s):
			return
		if not t.get("done", false):
			await hold(g, g._sp(t.p), func(): return not is_same(g._s, s) or t.get("done", false) or (s.get("torque", false) and float(t.get("v", 0.0)) >= 0.78), 5.0)


func _f_twist(s: Dictionary) -> void:
	for t in s.targets:
		if not is_same(g._s, s):
			return
		if not t.get("done", false):
			await stir(g, g._sp(t.p), 60.0, func(): return not is_same(g._s, s) or t.get("done", false), 6.0, 8.0)


func _f_drag(s: Dictionary) -> void:
	for i in 4:
		if int(s.get("rot", 0)) == 0:
			break
		await click(button(g, tr("FL_ROTATE")))
	await drag(g, g._obj_screen(), g._drop_screen() + Vector2(0, 55), 1.1, 0.1)


func _f_plug(s: Dictionary) -> void:
	var at: Vector2 = g._sp(s.p)
	if s.phase == "pick":
		await drag(g, g._tray_rect((s.tray as Array).find(s.kind)).get_center(), at, 0.8)
	else:
		await hold(g, at, func(): return not is_same(g._s, s) or float(s.push) >= 1.0, 5.0)


func _f_front(s: Dictionary) -> void:
	for k in s.plugs.size():
		if s.plugs[k].done:
			continue
		var id: String = s.plugs[k].id
		var to: Vector2 = (g._pin_pos(g.FRONT_PINS[id][0]) + g._pin_pos(g.FRONT_PINS[id][1])) * 0.5 + Vector2(0, 67)
		await drag(g, g._front_plug_rect(k).get_center(), to, 0.9)
		return
	await sec(0.2)


func _f_dust(s: Dictionary) -> void:
	var views := [Vector2(0.32, 0.22), Vector2(-0.55, 0.45), Vector2(0.85, 0.35), Vector2(0.0, 0.75)]
	var t0 := 0.0
	for turn in 5:
		if not is_same(g._s, s) or g._wait >= 0.0:
			return
		var v: Vector2 = views[turn % 4]
		g.world.look_from(v.x, v.y)
		await sec(0.9)
		for m in g._fan_marks.duplicate():
			if is_same(g._s, s) and not g._held.has(m.rotor):
				await tap(g, m.at)
		await click(g._btn_brush if turn % 3 == 2 else g._btn_air)
		await glide(size * 0.5)
		down(g)
		var t := 0.0
		while t < 4.0 and is_same(g._s, s) and g._wait < 0.0:
			if g._heat > 0.8 and not g._compressor:
				up(g)
				await sec(0.9)
				down(g)
			var aim: Vector3 = _dirty()
			if not aim.is_finite():
				break
			var p: Vector2 = g.world.cam.unproject_position(aim) - g.NOZZLE
			p = p.clamp(Vector2(20, 190), Vector2(size.x - 20, size.y - 130))
			await glide(p + Vector2(randf_range(-16, 16), randf_range(-16, 16)), g, 0.09)
			t += 0.09
		up(g)
		t0 += t
	if is_same(g._s, s) and g._wait < 0.0:
		g._next()                  # what the finger did not reach


func _dirty() -> Vector3:
	if g._has_spot and randf() < 0.6:
		return g._spot
	var keys: Array = g._samples.keys()
	for n in 40:
		if keys.is_empty():
			break
		var pts: PackedVector3Array = g._samples[keys.pick_random()]
		if pts.is_empty():
			continue
		var p: Vector3 = pts[randi() % pts.size()]
		if g.world.dust_at(p) > 0.25:
			return p
	return g._spot if g._has_spot else Vector3.INF


func _cpu3d(c: Control) -> void:
	var w: Node3D = c.world
	var st: String = c._stage()
	var same := func(): return not is_instance_valid(c) or c._finished or c._stage() != st
	await sec(0.8)
	await listen()
	if same.call():
		return
	var sock: Vector2 = c._sp(w.SOCKET)
	match st:
		"unplug", "plug":
			await tap(c, c._sp(w.SPOTS.fan_hdr))
		"screws", "screws_in":
			for v in [Vector3(-0.037, 0.037, 0.03), Vector3(0.037, -0.037, 0.03), Vector3(0.037, 0.037, 0.03), Vector3(-0.037, -0.037, 0.03)]:
				if same.call():
					return
				var n: int = c._screw_done.count(true)
				await hold(c, c._sp(w.SOCKET + v), func(): return same.call() or c._screw_done.count(true) > n, 3.0)
		"lift":
			await stir(c, sock, 130.0, func(): return same.call() or c._twist > 2.7, 5.0, 5.0)
			await drag(c, sock, sock + Vector2(0, -320), 0.8)
			await sec(0.5)
		"wipe_cpu", "wipe_base":
			var o: Vector2 = c._sp(c._cpu_c) if st == "wipe_cpu" else c._sp(Vector3(w.SOCKET.x, w.SOCKET.y, w.SOCKET.z + 0.172))
			for t in ["towel", "ipa", "towel", "ipa", "ipa"]:
				if same.call():
					return
				await click(c._btns.get(t))
				await rub(c, Rect2(o - Vector2(140, 140), Vector2(280, 280)), same, 11, 1)
			if not same.call():
				c._advance()
		"paste":
			await hold(c, c._sp(c._cpu_c), func(): return same.call() or c._amount >= 0.62, 6.0)
			await sec(0.4)
			await click(button(c, tr("DONE")))
			await _verdict(c)
		"mount":
			await drag(c, sock, sock + Vector2(0, 300), 0.9)
			await _verdict(c)
		_:
			await sec(0.3)


func _verdict(c: Variant) -> void:
	await sec(0.4)
	if is_instance_valid(c) and c._verdict != null:
		await sec(1.2)
		if is_instance_valid(c) and c._verdict != null:
			await click(button(c._verdict, tr("CPU_KEEP")))
