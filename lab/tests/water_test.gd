extends RefCounted
## Plays the custom water-loop minigame with mouse events pushed through the viewport (so hit-testing and
## _gui_input are exercised like with a real finger), checks every step, the mistake paths and `done`.
## Run: godot --path . --fixed-fps 60 -- --test=res://tests/water_test.gd --lang=ru --out=/tmp/water
## Options: WL_SEED (env) seeds the main run, WL_ONLY=perfect runs only the first scenario.

var m                       # the lab's main node
var g: Control              # the minigame under test
var results: Array = []
var fails := 0
var checks := 0
var shots := true


func run(main) -> void:
	m = main
	var seed_u := int(OS.get_environment("WL_SEED")) if OS.get_environment("WL_SEED") != "" else 3
	await _scenario_perfect(seed_u)
	if OS.get_environment("WL_ONLY") != "perfect":
		await _scenario_mistakes(5)
		await _scenario_fail(8)
		await _scenario_single_mistakes()
		await _scenario_exit()
	print("WATER_TEST_DONE checks=", checks, " fails=", fails)


# ---------------------------------------------------------------- helpers

func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what, "   [stage=", g._stage(), " sub=", g._sub, " mistakes=", g._mistakes, "]")


func _open(seed_u: int) -> void:
	results = []
	var ref: Array = []
	var res := results
	m.run_minigame(load("res://scripts/minigames/water_loop.gd"), func(x):
		x.inst = {"u": seed_u}
		ref.append(x), func(r): res.append(r))
	g = ref[0]
	await m.wait(0.7)


func _close() -> void:
	for c in m.overlay.get_children():
		c.queue_free()
	await m.wait(0.3)


func _frame(n := 1) -> void:
	for i in n:
		RenderingServer.render_loop_enabled = false
		await m.get_tree().process_frame


func _send(ev: InputEvent) -> void:
	m.get_viewport().push_input(ev, true)


func _button(screen: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.position = screen
	ev.global_position = screen
	_send(ev)


func _press(p: Vector2) -> void:
	_button(g._d2s(p), true)


func _move(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = g._d2s(p)
	ev.global_position = ev.position
	_send(ev)


func _release(p: Vector2) -> void:
	_button(g._d2s(p), false)


func _tap(p: Vector2) -> void:
	_press(p)
	await _frame(3)
	_release(p)
	await _frame(2)


func _drag(a: Vector2, b: Vector2, steps := 10) -> void:
	_press(a)
	await _frame()
	await _path(a, b, steps)
	_release(b)
	await _frame(2)


func _path(a: Vector2, b: Vector2, steps: int) -> void:
	for i in steps:
		_move(a.lerp(b, float(i + 1) / steps))
		await _frame()


## circles around `c` clockwise until `stop` returns true or `turns` are made
func _circle(c: Vector2, r: float, turns: float, stop: Callable, mid_shot := "") -> void:
	var p := c + Vector2(r, 0)
	_press(p)
	await _frame()
	var steps := int(turns * 30.0)
	for i in steps:
		var a := (i + 1) * TAU / 30.0
		p = c + Vector2(cos(a), sin(a)) * r
		_move(p)
		await _frame()
		if mid_shot != "" and i == 12:
			await _shot(mid_shot)
		if stop.call():
			break
	_release(p)
	await _frame(2)


func _shot(name: String) -> void:
	if shots:
		await m.shot(name)


func _click_node(n: Control) -> void:
	var c := n.get_global_rect().get_center()
	_button(c, true)
	await _frame(3)
	_button(c, false)
	await _frame(3)


func _jump(step_name: String) -> void:
	g._links = g.SOL_A.duplicate(true)
	g._si = g.STEPS.find(step_name)
	g._lock = 0.0
	g._enter_step()
	await m.wait(0.6)


# ---------------------------------------------------------------- the steps

func _parts(wrong_rad := false, wrong_col := false) -> void:
	var cu := 0 if g._rad_is_cu(0) else 1
	await _shot("parts")
	if wrong_rad:
		var was: int = g._mistakes
		await _tap(g._rad_rect(1 - cu).get_center())
		check(g._mistakes == was + 1 and g._rad_dead, "aluminium radiator counts as a mistake")
		await _tap(g._rad_rect(1 - cu).get_center())
		check(g._mistakes == was + 1, "a dead choice cannot be punished twice")
		await _shot("parts_alu_mistake")
	if wrong_col:
		var was2: int = g._mistakes
		for i in g._bottles.size():
			if g._bottles[i] != g._color_id:
				await _tap(g._bottle_rect(i).get_center())
				break
		check(g._mistakes == was2 + 1, "wrong coolant colour counts as a mistake")
	await _tap(g._rad_rect(cu).get_center())
	check(g._pick_rad, "copper radiator picked")
	var ci: int = g._bottles.find(g._color_id)
	await _tap(g._bottle_rect(ci).get_center())
	check(g._pick_col, "client's colour picked")
	await _shot("parts_done")
	await m.wait(1.8)
	check(g._stage() == "plan", "parts -> plan")


func _plan(variant := "A", wrong := false) -> void:
	var sol: Array = g.SOL_A if variant == "A" else g.SOL_B
	await m.wait(0.5)
	await _shot("plan")
	if wrong:
		var was: int = g._mistakes
		await _drag(g._port["res_out"], g._port["cpu_in"])
		check(g._mistakes == was + 1 and g._links.is_empty(), "pump not fed from the reservoir is a mistake")
		await m.wait(0.4)
		await _shot("plan_mistake")
	# a flow hint costs nothing
	var m0: int = g._mistakes
	await _drag(g._port["res_out"], g._port["pump_out"])
	check(g._links.is_empty() and g._mistakes == m0, "OUT to OUT is only a hint")
	for i in sol.size():
		var l: Array = sol[i]
		# every other tube is drawn backwards: direction of the drag must not matter
		var a: Vector2 = g._port[l[0]] if i % 2 == 0 else g._port[l[1]]
		var b: Vector2 = g._port[l[1]] if i % 2 == 0 else g._port[l[0]]
		if i == 1:
			_press(a)
			await _frame()
			await _path(a, a.lerp(b, 0.6), 8)
			await _shot("plan_dragging")
			await _path(a.lerp(b, 0.6), b, 6)
			_release(b)
			await _frame(2)
		else:
			await _drag(a, b)
		check(g._links.size() == i + 1, "tube %d placed" % i)
	await m.wait(0.7)
	await _shot("plan_done")
	await m.wait(1.8)
	check(g._stage() == "cut", "plan -> cut")


func _cut_at(mm: float, mid_shot := "") -> void:
	var x := 50.0 + mm * 2.0
	var from := Vector2(x - 90.0, 610)
	_press(from)
	await _frame()
	await _path(from, Vector2(x, 610), 8)
	if mid_shot != "":
		await _shot(mid_shot)
	_release(Vector2(x, 610))
	await _frame(2)


func _cut(long_first := false, short_first := false) -> void:
	await m.wait(0.5)
	for k in 2:
		var mm: int = g._cuts[g._cut_i]
		check(g._sub == 0, "cutting stage")
		if short_first and k == 0:
			var was: int = g._mistakes
			await _cut_at(mm - 30)
			check(g._mistakes == was + 1, "too short tube is a mistake")
			await _shot("cut_short")
			await m.wait(1.6)
			check(g._stock == 300.0 and g._sub == 0, "a new tube is given")
		if long_first and k == 0:
			var was2: int = g._mistakes
			await _cut_at(mm + 24)
			check(g._mistakes == was2 and absf(g._stock - (mm + 24)) < 1.0, "a long cut only asks to trim")
			await m.wait(0.3)
			await _shot("cut_long")
		await _cut_at(mm, "cut_%d" % (k + 1))
		check(absf(g._stock - mm) < 1.0, "cut to length %d" % mm)
		await _shot("cut_%d_done" % (k + 1))
		await m.wait(1.4)
		check(g._sub == 1, "deburring stage")
		await _shot("deburr_%d" % (k + 1))
		await _circle(g._burr_c(), 180.0, 3.0, func(): return g._burr.all(func(v): return v <= 0), "deburr_%d_mid" % (k + 1) if k == 0 else "")
		check(g._burr.all(func(v): return v <= 0), "burr removed")
		await m.wait(1.5)
	check(g._stage() == "bend", "cut -> bend")


func _heat(mid_shot := "") -> void:
	var zl: float = g._zone_len()
	var mid := Vector2(300.0 + zl * 0.5, 660.0)
	_press(mid)
	await _frame()
	for i in 700:
		_move(Vector2(mid.x + sin(i * 0.21) * zl * 0.55, mid.y))
		await _frame()
		if i == 75 and mid_shot != "":
			await _shot(mid_shot)
		if g._soft() >= 118.0:
			break
	_release(mid)
	await _frame(2)


func _bend(kink_first := false) -> void:
	await m.wait(0.5)
	for k in 2:
		await _shot("bend_%d" % (k + 1))
		if kink_first and k == 0:
			var was: int = g._mistakes
			await _heat()
			var bad_end: PackedVector2Array = g._bend_shape(deg_to_rad(g._target()))
			await _drag(g._bend_end(), bad_end[bad_end.size() - 1], 16)
			check(g._mistakes == was + 1, "bending without the cord kinks the tube")
			await _shot("bend_kink")
			await m.wait(2.0)
			check(g._kink <= 0.0 and g._angle == 0.0 and not g._cord_in, "a new tube after a kink")
		await _drag(g._cord_home(), Vector2(150, 540))
		await m.wait(0.2)
		if k == 0:
			await _shot("bend_cord_in_progress")
		await m.wait(0.8)
		check(g._cord_in, "silicone cord inserted")
		await _heat("bend_%d_heating" % (k + 1))
		check(g._soft() >= 100.0 and g._burnt <= 0.0, "bend zone soft, not burnt (soft=%d hot=%d)" % [int(g._soft()), int(g._hottest())])
		await _shot("bend_%d_soft" % (k + 1))
		var shape: PackedVector2Array = g._bend_shape(deg_to_rad(g._target()))
		var goal: Vector2 = shape[shape.size() - 1]
		var start: Vector2 = g._bend_end()
		_press(start)
		await _frame()
		await _path(start, start.lerp(goal, 0.55), 8)
		await _shot("bend_%d_bending" % (k + 1))
		await _path(start.lerp(goal, 0.55), goal, 8)
		_release(goal)
		await _frame(2)
		check(g._bent_ok, "bent to the template (%d of %d)" % [int(rad_to_deg(g._angle)), int(g._target())])
		await _shot("bend_%d_done" % (k + 1))
		await m.wait(2.0)
	check(g._stage() == "fit", "bend -> fit")


func _fit(under_first := false) -> void:
	await m.wait(0.5)
	for k in 4:
		check(g._sub == 0, "pushing stage")
		await _shot("fit_%d_push" % (k + 1))
		var x0: float = g._push_x() + 90.0
		_press(Vector2(x0, 500))
		await _frame()
		await _path(Vector2(x0, 500), Vector2(x0 - 100, 500), 6)
		if k == 0:
			await _shot("fit_pushing")
		await _path(Vector2(x0 - 100, 500), Vector2(x0 - 220, 500), 6)
		_release(Vector2(x0 - 220, 500))
		await _frame(2)
		check(g._push >= 1.0, "tube seated")
		await m.wait(1.1)
		check(g._sub == 1, "twisting stage")
		await _shot("fit_%d_twist" % (k + 1))
		if under_first and k == 0:
			await _circle(g._twist_c(), 220.0, 3.0, func(): return g._torque(g._turn) >= 0.4)
			check(g._fit_i == 0 and g._sub == 1, "a loose collar does not pass")
			await _shot("fit_loose")
		await _circle(g._twist_c(), 220.0, 4.0, func(): return g._torque(g._turn) >= 0.8, "fit_twisting" if k == 1 else "")
		if k == 1:
			await _shot("fit_tight")
		await m.wait(1.6)
	check(g._stage() == "power", "fit -> power")


func _jumper(a: int, b: int, mid_shot := "") -> void:
	var t0: Vector2 = g._tips[0].pos
	await _drag(t0, g._pin_pos(a) + Vector2(0, 66))
	var t1: Vector2 = g._tips[1].pos
	var goal: Vector2 = g._pin_pos(b) + Vector2(0, 66)
	_press(t1)
	await _frame()
	await _path(t1, goal, 10)
	if mid_shot != "":
		await _shot(mid_shot)
	_release(goal)
	await _frame(2)


func _power(nothing_first := false, short_first := false) -> void:
	await m.wait(0.5)
	await _shot("power_unplug")
	var p24: Vector2 = g._p24_rect().get_center()
	_press(p24)
	await _frame()
	await _path(p24, p24 + Vector2(70, 0), 5)
	await _shot("power_unplugging")
	await _path(p24 + Vector2(70, 0), p24 + Vector2(180, 0), 5)
	_release(p24 + Vector2(180, 0))
	await _frame(2)
	check(g._p24 >= 1.0, "24-pin unplugged")
	var p8: Vector2 = g._p8_rect().get_center()
	await _drag(p8, p8 + Vector2(0, -160))
	check(g._p8 >= 1.0, "GPU power unplugged")
	await m.wait(1.5)
	check(g._sub == 1, "jumper stage")
	await _shot("power_jumper")
	if nothing_first:
		var was: int = g._mistakes
		await _jumper(2, 4)
		await m.wait(1.8)
		check(g._mistakes == was and not g._jumped and g._tips[0].pin == -1, "two grounds: nothing happens, hint only")
	if short_first:
		var was2: int = g._mistakes
		await _jumper(9, 2)
		await m.wait(0.7)
		await _shot("power_short")
		await m.wait(1.4)
		check(g._mistakes == was2 + 1 and g._tips[0].pin == -1, "+12V to ground is a short")
	var ps: int = g.PINS.find("PS_ON")
	await _jumper(ps, 14, "power_magnifier")
	await m.wait(1.0)
	check(g._jumped, "PS_ON bridged to ground")
	await _shot("power_jumped")
	await m.wait(2.6)
	check(g._stage() == "fill", "power -> fill")


func _pour(mid_shot := "") -> void:
	var home: Vector2 = g._bottle_home()
	var start := home + Vector2(0, 40)
	_press(start)
	await _frame()
	await _path(start, g._pour_zone() + Vector2(0, 40), 10)
	var shot_done := mid_shot == ""
	for i in 400:
		await _frame()
		if not shot_done and g._level > 62.0:
			shot_done = true
			await _shot(mid_shot)
		if g._level >= 86.0:
			break
	check(g._pouring or g._level >= 86.0, "the bottle pours near the filler cap")
	_release(g._pour_zone() + Vector2(0, 40))
	await _frame(2)


func _pump_run(mid_shot := "") -> void:
	var sw: Vector2 = g._switch_rect().get_center()
	_press(sw)
	await _frame()
	var shot_done := mid_shot == ""
	for i in 600:
		await _frame()
		if not shot_done and g._loop_fill > 0.25:
			shot_done = true
			await _shot(mid_shot)
		if g._level <= 16.0 or g._loop_fill >= 1.0:
			break
	_release(sw)
	await _frame(2)


func _fill() -> void:
	await m.wait(0.5)
	await _shot("fill_towels")
	for i in 4:
		var st: Vector2 = g._towel_stack()
		var goal: Vector2 = g._towel_spot(i) + Vector2(0, 36)
		_press(st)
		await _frame()
		await _path(st, goal, 8)
		if i == 0:
			await _shot("fill_towel_drag")
		_release(goal)
		await _frame(2)
		check(g._towels[i], "towel %d placed" % i)
	check(g._sub == 1, "filling stage")
	await _shot("fill_start")
	var cycles := 0
	while g._stage() == "fill" and cycles < 8:
		cycles += 1
		if g._level < 80.0:
			await _pour("fill_pouring" if cycles == 1 else "")
		if g._loop_fill < 1.0:
			await _pump_run("fill_pumping" if cycles == 1 else "")
		if cycles == 2:
			await _shot("fill_half")
		await m.wait(0.2)
	check(g._loop_fill >= 1.0, "loop filled in %d cycles" % cycles)
	await _shot("fill_done")
	await m.wait(1.8)
	check(g._stage() == "leak", "fill -> leak")


func _leak() -> void:
	await m.wait(0.5)
	check(g._sub == 0, "watching")
	await _shot("leak_watch")
	await m.wait(3.0)
	check(g._sub == 1 and g._stain > 0.0, "a drip appears and stains a towel")
	await _shot("leak_drip")
	var sw: Vector2 = g._switch_rect().get_center()
	await _tap(sw)
	check(g._sub == 2 and not g._pump, "pump switched off")
	await m.wait(0.3)
	var wrong := (g._leak_i + 1) % 4
	await _tap(g._port[g._fits[wrong]])
	check(g._sub == 2, "a dry fitting cannot be fixed")
	await _shot("leak_find")
	await _tap(g._port[g._fits[g._leak_i]])
	check(g._sub == 3, "leaking fitting opened")
	await m.wait(0.8)
	await _shot("leak_tighten")
	await _circle(g._twist_c(), 220.0, 3.0, func(): return g._torque(g._turn) >= 0.8)
	check(g._leak_fixed, "leak snugged")
	await m.wait(1.6)
	check(g._sub == 4, "ready to restart the pump")
	await _shot("leak_restart")
	await _tap(sw)
	check(g._sub == 5 and g._pump, "pump on again")
	await m.wait(5.0)
	check(g._stage() == "bleed", "leak -> bleed")


func _bleed() -> void:
	await m.wait(0.8)
	await _shot("bleed")
	var tilted_shot := false
	for idx in g._air.size():
		var a: Dictionary = g._air[idx]
		if a.out:
			continue
		match a.kind:
			"tap":
				await _tap(a.pos)
				check(a.out, "tapping knocks the bubbles loose")
				await m.wait(0.15)
				await _shot("bleed_tapped")
			_:
				var to := Vector2(190, 320) if a.kind == "left" else Vector2(510, 320)
				_press(Vector2(350, 320))
				await _frame()
				await _path(Vector2(350, 320), to, 8)
				await m.wait(0.5)
				if not tilted_shot:
					tilted_shot = true
					await _shot("bleed_tilted")
				_release(to)
				await _frame(2)
				check(a.out, "tilting %s frees the bubbles" % a.kind)
		await m.wait(0.4)
	await _shot("bleed_travel")
	await m.wait(10.0)
	check(g._stage() == "test", "bleed -> test")


func _test(expected_stars: int) -> void:
	await m.wait(0.6)
	await _shot("test")
	check(g._sub == 0, "ready to power on")
	await _tap(g._power_c())
	check(g._sub == 1, "load test running")
	await m.wait(2.5)
	await _shot("test_running")
	await m.wait(4.5)
	check(g._finished, "result shown")
	check(g.stars == expected_stars, "stars %d, expected %d" % [g.stars, expected_stars])
	check(g._btn.visible, "Done button visible")
	await _shot("result_%d" % expected_stars)
	check(results.is_empty(), "done not emitted before the button")
	var ok := expected_stars > 0
	await _click_node(g._btn)
	check(results.size() == 1 and results[0] == ok, "done(%s) emitted once, got %s" % [ok, results])


func _play_all(opt: Dictionary) -> void:
	await _parts(opt.get("rad", false), opt.get("col", false))
	await _plan(opt.get("variant", "A"), opt.get("plan", false))
	await _cut(opt.get("long", false), opt.get("short", false))
	await _bend(opt.get("kink", false))
	await _fit(opt.get("under", false))
	await _power(opt.get("nothing", false), opt.get("zap", false))
	await _fill()
	await _leak()
	await _bleed()
	await _test(opt.stars)


# ---------------------------------------------------------------- scenarios

## no mistakes at all, plus every harmless hint: three stars, and a screenshot of every step
func _scenario_perfect(seed_u: int) -> void:
	print("--- perfect run (seed %d)" % seed_u)
	var done_before := Progress.value("water_loop_done")
	await _open(seed_u)
	await _play_all({"stars": 3, "long": true, "under": true, "nothing": true})
	check(Progress.value("water_loop_done") == done_before + 1, "progress counter recorded")
	check(Progress.value("water_loop_stars") == 3, "best stars recorded")
	await _close()


## two mistakes: still a success, one star
func _scenario_mistakes(seed_u: int) -> void:
	print("--- run with two mistakes (seed %d)" % seed_u)
	await _open(seed_u)
	shots = false
	await _parts(false, false)
	await _plan("B", false)
	shots = true
	await _cut(false, true)
	await _bend(true)
	shots = false
	await _fit()
	await _power()
	await _fill()
	await _leak()
	await _bleed()
	shots = true
	await _test(1)
	await _close()


## three mistakes: the game goes on to the end (no dead end) and reports failure
func _scenario_fail(seed_u: int) -> void:
	print("--- failing run (seed %d)" % seed_u)
	var done_before := Progress.value("water_loop_done")
	await _open(seed_u)
	shots = false
	await _parts(true, true)
	await _plan("A", true)
	check(g._mistakes == 3, "three mistakes so far")
	shots = true
	await _shot("fail_stars")
	shots = false
	await _cut()
	await _bend()
	await _fit()
	await _power()
	await _fill()
	await _leak()
	await _bleed()
	shots = true
	await _test(0)
	check(Progress.value("water_loop_done") == done_before, "a failed job is not recorded")
	await _close()


## every mistake path on its own, jumping straight to its step
func _scenario_single_mistakes() -> void:
	print("--- single mistake paths")
	await _open(11)
	await _jump("plan")
	g._links = []
	var was: int = g._mistakes
	await _drag(g._port["pump_out"], g._port["cpu_out"])
	check(g._mistakes == was + 1 and g._links.is_empty(), "feeding the block through OUT is a mistake")
	await _shot("m_reverse")
	await _drag(g._port["pump_out"], g._port["cpu_in"])
	await _drag(g._port["cpu_out"], g._port["res_in"])
	check(g._mistakes == was + 2 and g._links.size() == 1, "leaving the radiator out is a mistake")
	await _close()

	await _open(12)
	await _jump("bend")
	await _drag(g._cord_home(), Vector2(150, 540))
	await m.wait(1.0)
	var zl: float = g._zone_len()
	_press(Vector2(300.0 + zl * 0.5, 660))
	var waited := 0
	while g._burnt <= 0.0 and waited < 600:
		waited += 1
		await _frame()
	check(g._mistakes == 1 and g._burnt > 0.0, "holding the gun still burns the tube")
	await _shot("m_burn")
	_release(Vector2(300.0 + zl * 0.5, 660))
	await m.wait(2.2)
	check(g._burnt <= 0.0 and g._soft() < 30.0 and not g._cord_in, "a fresh tube after burning")
	await _close()

	await _open(13)
	await _jump("fit")
	var x0: float = g._push_x() + 90.0
	await _drag(Vector2(x0, 500), Vector2(x0 - 240, 500))
	await m.wait(1.2)
	await _circle(g._twist_c(), 220.0, 6.0, func(): return g._mistakes > 0)
	check(g._mistakes == 1 and g._turn == 0.0 and g._fit_i == 0, "over-tightening tears the O-ring and resets")
	await m.wait(0.3)
	await _shot("m_overtighten")
	await m.wait(1.2)
	await _circle(g._twist_c(), 220.0, 4.0, func(): return g._torque(g._turn) >= 0.8)
	await m.wait(1.6)
	check(g._fit_i == 1, "can continue after over-tightening")
	await _close()

	await _open(14)
	await _jump("fill")
	g._towels = [true, true, true, true]
	g._sub = 1
	g._instr("WL_S_FILL")
	var sw: Vector2 = g._switch_rect().get_center()
	_press(sw)
	var n := 0
	while g._mistakes == 0 and n < 900:
		n += 1
		await _frame()
		if g._dry_t > 0.3 and n % 20 == 0:
			await _shot("m_dry_warning")
			n += 1000
	while g._mistakes == 0 and n < 2000:
		n += 1
		await _frame()
	check(g._mistakes == 1 and not g._pump, "running the pump dry is a mistake and stops it")
	_release(sw)
	await m.wait(0.3)
	var home: Vector2 = g._bottle_home()
	var start := home + Vector2(0, 40)
	_press(start)
	await _frame()
	await _path(start, g._pour_zone() + Vector2(0, 40), 10)
	var t := 0
	while g._mistakes < 2 and t < 900:
		t += 1
		await _frame()
	check(g._mistakes == 2 and g._level <= 100.0, "overflowing the reservoir is a mistake")
	await _frame(6)
	await _shot("m_overflow")
	_release(g._pour_zone() + Vector2(0, 40))
	await _close()


func _scenario_exit() -> void:
	print("--- leaving the job")
	await _open(2)
	var x: Control = g.find_child("ExitButton", true, false)
	await _click_node(x)
	check(g._exit_box != null, "exit asks for confirmation")
	await _shot("exit_dialog")
	await _click_node(g.find_child("StayButton", true, false))
	check(g._exit_box == null and results.is_empty(), "stay keeps the job")
	await _click_node(x)
	await _click_node(g.find_child("LeaveButton", true, false))
	check(results.size() == 1 and results[0] == false, "leaving emits done(false) once")
	await _close()
