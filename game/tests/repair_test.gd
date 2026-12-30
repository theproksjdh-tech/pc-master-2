extends RefCounted
## Repair minigames: plays every service mode and a capacitor and VRAM swap through synthesized touch input.
## Run: godot --path . -- --test=res://tests/repair_test.gd --lang=ru --out=/tmp/repair  (with a display: also screenshots)

var fails := 0
var m
var result := []


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func open(script: String, mode: String, part: String, fault: String) -> Control:
	var inst: Dictionary = Game.make_inst(part, 70, 0.2) if part != "" else {}
	if fault != "":
		Game.set_fault(inst, fault)
	result.clear()
	var g: Control = load("res://scripts/minigames/%s.gd" % script).new()
	g.set("mode", mode)
	g.set("inst", inst)
	g.connect("done", func(ok): result.append(ok))
	m.add_child(g)
	await m.wait(0.4)
	check(g._area.size != Vector2.ZERO, mode + " laid out")
	if "_skilled" in g:
		g._skilled = true
	return g


func ev(g: Control, p: Vector2, pressed: Variant = null) -> void:
	var e: InputEventMouse = InputEventMouseMotion.new()
	if pressed != null:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
	e.position = g._c + p * g._k
	g._gui_input(e)


## Press at a, travel to b in n steps, hold, let go.
func swipe(g: Control, a: Vector2, b: Vector2, n := 8, hold := 0.0) -> void:
	ev(g, a, true)
	for i in n:
		ev(g, a.lerp(b, (i + 1.0) / n))
		await m.get_tree().process_frame
	if hold > 0.0:
		await m.wait(hold)
	ev(g, b, false)
	await m.get_tree().process_frame


func close(g: Control, name: String, want := true) -> void:
	await m.wait(0.3)
	check(g._finished, name + " finished, stuck at " + g.step())
	await m.shot(name)
	g._emit(g._mistakes < 3)
	g._emit(true)
	check(result == [want], "%s done once: %s" % [name, result])
	g.queue_free()


func until(g: Control, step: String, act: Callable, limit := 40) -> void:
	for i in limit:
		if g._finished or g.step() != step:
			return
		await act.call()
	check(false, "%s: step %s never ends" % [g.mode, step])


func service() -> void:
	for md in ["fan", "contacts", "pins", "battery", "cmos", "flash"]:
		var g: Control = await open("service", md, "", "")
		await m.shot(md)
		for s in g.steps:
			var st: String = s
			await until(g, st, func():
				var path: Array = g._path(st)
				if st in ["seat", "pick"]:
					g._flip = false
				if st == "fclip":
					g._rot = 0
				if not path.is_empty():
					await swipe(g, path[0], path[1])
				elif st == "volt":
					g._volt(g._need)
				elif st in ["erase", "brush"]:
					for x in g._items:
						await swipe(g, x.p - Vector2(0, 60), x.p + Vector2(0, 60), 4)
				elif st in ["wipe", "card"]:
					await swipe(g, Vector2(-270, -20), Vector2(280, -20), 12)
				elif st == "bend":
					for x in g._items:
						var b: Vector2 = g._pin_at(x.c)
						var o: Vector2 = x.o
						await swipe(g, b + o, b + o - o / 0.75)
				elif st == "pick":
					for x in g._items:
						if x.err == "":
							await swipe(g, x.home, g.SOCK + Vector2(0, 40))
				elif st == "oil":
					await swipe(g, g.FC, g.FC, 1, 1.3)
				elif st == "spin":
					for k in 12:
						ev(g, g.FC + Vector2.from_angle(k * 0.5) * 180, true if k == 0 else null)
					ev(g, g.FC, false)
					await m.wait(1.0)
				else:
					await swipe(g, g._hold_at(st), g._hold_at(st), 1, 4.0))
		await close(g, md + "_end")


func at_part(g: Control, tool: String, a: Vector2, b: Vector2, n := 8, hold := 0.0) -> void:
	g._take(tool)
	await swipe(g, a, b, n, hold)


func right_part(g: Control) -> void:
	for x in g._tray:
		if x.err == "":
			x.rot = 0
			await at_part(g, "tweezers", x.home, g.O + Vector2(0, 50))
	check(g._placed, g.mode + ": new part placed")


func caps() -> void:
	var g: Control = await open("solder", "caps", "", "")
	g._deg.iron = 360
	await m.shot("caps")
	for x in g._j:
		g._take("iron")
		ev(g, x.p, true)
		await m.wait(0.9)
		await m.shot("caps_iron%d" % g._j.find(x))
		ev(g, x.p, false)
	for x in g._j:
		await at_part(g, "iron", x.p, x.p, 1, 1.2)
	await at_part(g, "tweezers", g.O, g.O + Vector2(-190, 200))
	check(not g._on_board, "old capacitor lifted")
	await m.shot("caps_bare")
	for x in g._j:
		await at_part(g, "flux", x.p, x.p, 2, 0.1)
	for i in 6:
		for x in g._j:
			await at_part(g, "wick", x.p - Vector2(40, 0), x.p + Vector2(40, 0))
	var t: Dictionary = g._tray[0]
	g._take("tweezers")
	ev(g, t.home, true)
	for i in 6:
		ev(g, t.home.lerp(g.O + Vector2(-20, 30), i / 5.0))
	await m.wait(0.1)
	await m.shot("caps_carry")
	ev(g, t.home, null)
	ev(g, t.home, false)
	await right_part(g)
	for x in g._j:
		g._take("wire")
		ev(g, x.p, true)
		for i in 200:
			if x.amt > 0.75:
				break
			await m.get_tree().process_frame
		ev(g, x.p, false)
	await m.wait(0.2)
	await m.shot("caps_soldered")
	ev(g, g._j[0].p, true)
	await m.wait(0.1)
	await m.shot("caps_wire")
	ev(g, g._j[0].p, false)
	g._check()
	await close(g, "caps_end")


func air(g: Control, goal: Callable) -> void:
	g._take("air")
	ev(g, g.O, true)
	for i in 900:
		if goal.call():
			break
		ev(g, g.O + Vector2.from_angle(i * 0.35) * 50)
		await m.get_tree().process_frame
	ev(g, g.O, false)


func bga() -> void:
	var g: Control = await open("solder", "bga", "", "")
	g._deg.iron = 360
	g._deg.air = 360
	g._take("heater")
	for x in g._j:
		await at_part(g, "flux", x.p, x.p, 1)
	await m.wait(5.0)
	await air(g, func(): return g._free())
	await at_part(g, "tweezers", g.O, g.O + Vector2(-190, 200))
	check(not g._on_board, "old chip lifted")
	await m.shot("bga_bare")
	for i in 5:
		for y in [-52, 0, 52]:
			await at_part(g, "wick", g.O + Vector2(-90, y), g.O + Vector2(90, y))
	await right_part(g)
	await air(g, func(): return g._joined())
	await m.shot("bga_placed")
	g._take("heater")
	await m.wait(6.0)
	g._check()
	await close(g, "bga_end")


## A cold part torn off three times ruins the board.
func fail_path() -> void:
	var g: Control = await open("solder", "smd", "", "")
	g._take("tweezers")
	for i in 3:
		await swipe(g, g.O, g.O + Vector2(0, 300))
	check(g._mistakes == 3, "three torn pads")
	await close(g, "smd_failed", false)


func run(main) -> void:
	m = main
	Game.autosave = false
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			part = a.substr(7)
	if part != "":
		await call(part)
		print("REPAIR ", part, ": ", "PASS" if fails == 0 else "FAIL")
		return
	await service()
	await caps()
	await bga()
	await fail_path()
	await looks()
	await _old()


## Every job opened, half done and burnt: for the eye.
func looks() -> void:
	await looks_a()
	await looks_b()


func looks_a() -> void:
	await _look([["smd", "psu_fuse"], ["smd", "psu_short"]])


func looks_b() -> void:
	await _look([["conn", "gpu_conn"], ["bga", "gpu_vram"]])


func _look(list: Array) -> void:
	for v in list:
		var part := "Seasonic Focus GX-750" if v[1].begins_with("psu") else "NVIDIA GeForce RTX 3070"
		var g: Control = await open("solder", v[0], part, v[1])
		await m.shot(v[1])
		g._on_board = false
		for x in g._j:
			x.old = 0.0
		g._j[1].flux = true
		g._j[1].old = 0.7
		await m.wait(0.1)
		await m.shot(v[1] + "_bare")
		g._placed = true
		g._placed_txt = g._need
		for x in g._j:
			x.amt = 0.8
			x.flux = true
		if v[0] == "conn":
			g._take("flip")
			for i in 8:
				g._pins[i].a = 0.2 * i
				g._pins[i].flux = i % 3 > 0
			g._bridges.append({"i": 5, "s": 1.0})
			g._take("wire")
			ev(g, g._pins[6].p, true)
		else:
			g._take("wick")
			ev(g, g._j[0].p, true)
		await m.wait(0.3)
		await m.shot(v[1] + "_new")
		g.queue_free()


func _old() -> void:
	for md in ["smd", "conn"]:
		var g: Control = await open("solder", md, "", "")
		await m.shot(md)
		g._take("flip")
		await m.shot(md + "_back")
		g.queue_free()
	for id in ["scope", "gpusvc", "psusvc", "chipswap"]:
		var inst: Dictionary = Game.make_inst("Seasonic Focus GX-750" if id == "psusvc" else "NVIDIA GeForce RTX 3070", 70, 0.4)
		Game.set_fault(inst, str({"scope": "gpu_conn", "gpusvc": "gpu_paste", "psusvc": "psu_fan", "chipswap": "gpu_dead"}[id]))
		var g: Control = load("res://scripts/minigames/%s.gd" % id).new()
		g.set("inst", inst)
		m.add_child(g)
		await m.wait(0.5)
		if id == "scope":
			g._mark()
		await m.shot(id)
		if id == "scope":
			g._decide()
			await m.shot("scope_decide")
		g.queue_free()
	print("REPAIR TEST: ", "PASS" if fails == 0 else "%d FAILURES" % fails)


## The GPU core swap, stage by stage.
func core() -> void:
	var g: Control = await open("chipswap", "chip", "NVIDIA GeForce RTX 3070", "gpu_dead")
	g._base = 150.0
	for st in ["desolder", "lift", "clean", "reball", "melt_balls", "place", "solder"]:
		g._si = g.STEPS.find(st)
		g._temp = 205.0
		if st == "clean":
			g._chip_on = false
		g._enter()
		g._pos = g._area.get_center() + Vector2(30, 40)
		g._down = st != "place"
		if st == "lift":
			g._drag_chip = true
			g._lift = 0.35
		if st in ["reball", "melt_balls"]:
			for i in 90:
				g._balls[i].on = true
		await m.wait(0.35)
		await m.shot("core_" + st)
		g._drag_chip = false
		g._lift = 0.0
	g.queue_free()
