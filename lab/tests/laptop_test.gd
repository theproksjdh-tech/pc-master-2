extends RefCounted
## Plays the laptop service minigame from start to finish with synthesized touches.
## Events go through the viewport, so they reach _gui_input the same way a finger does.
## Four runs: flawless (3 stars), swollen battery with a hidden screw (1 star), dead fan (2 stars)
## and a clumsy technician who fails. Plus the close button. Prints LAPTOP_DONE fails=N at the end.

const PATH := "res://scripts/minigames/laptop.gd"

var m
var g
var fails := 0
var checks := 0
var results: Array = []
var tag := ""
var shots := true


func run(main) -> void:
	m = main
	var only := ""
	var run_exit := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
			run_exit = only == "exit"
	if only == "" or only == "clean":
		await _play_clean()
	if only == "" or only == "battery":
		await _play_battery()
	if only == "" or only == "fan":
		await _play_fan()
	if only == "" or only == "fail":
		await _play_fail()
	if run_exit:
		await _play_exit()
	print("LAPTOP_DONE checks=%d fails=%d" % [checks, fails])


# ---------------------------------------------------------------- runs

func _play_clean() -> void:
	var before_done := Progress.value("laptop_done")
	await _open({"fault": "dust", "layout": 0, "hidden_screw": 0, "seed_value": 11}, "a")
	await _shot("01_desk")
	await _off()
	await _screws(true)
	await _pry(true)
	await _battery()
	await _cables(true)
	await _sink(true)
	await _clean(true)
	await _paste(true)
	await _seat(true)
	await _connect(true)
	await _close(true)
	await _boot(true)
	_expect(g._mistakes == 0, "clean run has no mistakes (got %d: %s)" % [g._mistakes, str(g._notes)])
	await _finish(true)
	_expect(Progress.value("laptop_done") == before_done + 1, "laptop_done counted")
	_expect(Progress.value("laptop_stars") == 3, "3 stars recorded, got %d" % Progress.value("laptop_stars"))


func _play_battery() -> void:
	await _open({"fault": "battery", "layout": 1, "hidden_screw": 1, "seed_value": 23}, "b")
	await _shot("01_desk")
	await _off()
	await _screws(false)
	await _pry(true)
	await _shot("03_open")
	await _battery()
	_expect(g._stage() == "swap", "swollen battery: swap step")
	await _shot("04_swap_tool")
	await _click_tool("Стальная", "LT_TOOL_METAL")
	_expect(g._mistakes == 1, "metal tool is a mistake")
	await _shot("04_swap_metal_warning")
	await _swap(true)
	await _cables(false)
	await _sink(false)
	await _clean(false)
	await _paste(false)
	await _seat(false)
	await _connect(false)
	await _close(false)
	await _boot(false)
	_expect(g._mistakes == 2, "battery run ends with 2 mistakes, got %d" % g._mistakes)
	await _shot("13_result")
	await _finish(true)


func _play_fan() -> void:
	await _open({"fault": "fan", "layout": 2, "hidden_screw": 0, "seed_value": 37}, "c")
	await _off()
	await _screws(false)
	await _pry(false)
	await _battery()
	await _cables(false)
	await _sink(false)
	await _clean(true)
	await _paste(false)
	await _seat(false)
	await _connect(false)
	await _close(false)
	await _boot(false)
	_expect(g._mistakes == 1, "fan run has exactly the wrong-fan mistake, got %d %s" % [g._mistakes, str(g._notes)])
	await _shot("13_result")
	await _finish(true)


func _play_fail() -> void:
	await _open({"fault": "paste", "layout": 0, "hidden_screw": 0, "seed_value": 41, "inst": {"u": 5, "s": 1}}, "d")
	# flip while running
	await _click_tool("Перевернуть", "LT_BTN_FLIP")
	_expect(g._mistakes == 1 and g._stage() == "off", "flipping a running laptop is a mistake")
	await _shot("01_mistake_powered")
	await _off()
	# unscrew only part of the way: the screw stays
	var i0 := 0
	var p0: Vector2 = g._screw_pos(i0)
	_down(p0)
	await _wait(0.2)
	_up(p0)
	await _frames(3)
	_expect(g._screws[i0].st == "in", "short press leaves the screw in")
	await _screws(false)
	# pry hard: a clip breaks
	var lever: Vector2 = g._w2s(g._seam_at(0.0))
	_down(lever)
	await _move_to(lever + Vector2(0, 150), 12)
	_up(lever + Vector2(0, 150))
	await _frames(3)
	_expect(g._mistakes == 2, "levering too hard breaks a clip, got %d" % g._mistakes)
	_expect(g._sub == "slide", "seam open after the clip broke")
	await _shot("02_clip_broken")
	await _slide_pick(false)
	await _wait_stage("battery")
	# touching the board before the battery is off
	await _idle()
	var fan: Vector2 = g._wr(g._fan_plug_rect()).get_center()
	_down(fan)
	_up(fan)
	await _frames(3)
	_expect(g._mistakes == 3, "touching a live board is a mistake, got %d" % g._mistakes)
	await _shot("03_battery_first")
	# yank the battery plug sideways
	var bp: Vector2 = g._wr(g._bat_plug_rect()).get_center()
	_down(bp)
	await _move_to(bp + Vector2(150, 6), 10)
	_up(bp + Vector2(150, 6))
	await _frames(3)
	_expect(g._mistakes == 4 and g._bat_off == 0.0, "yanking the wires is a mistake")
	await _battery()
	# ribbon with the latch closed
	var tab: Vector2 = g._wr(g._tab_rect()).get_center()
	_down(tab)
	await _move_to(tab + Vector2(90, 0), 8)
	_up(tab + Vector2(90, 0))
	await _frames(3)
	_expect(g._mistakes == 5 and g._rib == 0.0, "pulling a locked ribbon is a mistake")
	await _shot("04_zif_warning")
	await _cables(false)
	# heatsink screws out of order
	await _idle()
	var k1: int = g._hs_num.find(1)
	_down(g._w2s(g.HS_SCREWS[k1]))
	await _frames(2)
	_up(g._w2s(g.HS_SCREWS[k1]))
	_expect(g._mistakes == 6 and not g._hs_out[k1], "wrong heatsink screw is a mistake")
	await _shot("05_order_warning")
	await _sink(false)
	await _clean(false)
	await _paste(false, true)
	await _seat(false)
	# battery before the other connectors
	await _idle()
	var bp2: Vector2 = g._wr(g._bat_plug_rect()).get_center()
	_down(bp2)
	await _move_to(bp2 + Vector2(0, -90), 8)
	_up(bp2 + Vector2(0, -90))
	await _frames(3)
	_expect(g._mistakes == 8 and not g._bat_on, "battery first on reassembly is a mistake, got %d" % g._mistakes)
	await _connect(false)
	await _close(false, true)
	await _boot(false)
	_expect(g._mistakes >= 3, "clumsy run fails")
	await _shot("13_result_failed")
	await _finish(false)


func _play_exit() -> void:
	await _open({"fault": "dust", "seed_value": 3}, "e")
	await _idle()
	var x := _find_button(g._head, "x")
	_expect(x != null, "close button exists")
	await _click(x.get_global_rect().get_center())
	await _frames(4)
	_expect(is_instance_valid(g._exit_box), "close button asks before leaving")
	await _shot("exit_dialog")
	await _click_tool_in(g._exit_box, "Продолжить", "LT_EXIT_NO")
	await _frames(4)
	_expect(not is_instance_valid(g._exit_box) and results.is_empty(), "stay keeps the game open")
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_expect(is_instance_valid(g._exit_box), "Android back asks too")
	await _click_tool_in(g._exit_box, "Выйти", "LT_EXIT_YES")
	await _frames(4)
	_expect(results == [false], "leaving emits done(false) once, got %s" % str(results))
	await _wait(0.3)


# ---------------------------------------------------------------- steps

func _off() -> void:
	await _idle()
	_expect(g._stage() == "off", "starts at power off")
	var d: Dictionary = g._desk_geo()
	await _tap((d.shut as Rect2).get_center())
	await _wait(1.3)
	_expect(g._os == "off", "shutdown button turns the system off")
	await _shot("01_off")
	var plug: Vector2 = (d.plug as Rect2).get_center()
	_down(plug)
	await _move_to(plug + Vector2(-70, 60), 8)
	_up(plug + Vector2(-70, 60))
	await _frames(3)
	_expect(not g._plugged, "charger unplugged")
	await _shot("01_unplugged")
	await _click_tool("Перевернуть", "LT_BTN_FLIP")
	await _frames(12)
	await _shot("02_flipping")
	await _wait_stage("screws")


func _screws(deep: bool) -> void:
	await _idle()
	_expect(g._stage() == "screws", "screw step")
	await _shot("02_screws")
	var first := true
	for i in g._screws.size():
		var sc: Dictionary = g._screws[i]
		if sc.hidden:
			continue
		if first and deep:
			# drop one outside the mat: it lies loose over its hole, then goes to the mat
			await _unscrew(i)
			var far := Vector2(g.size.x * 0.5, 190.0)
			await _move_to(far, 8)
			_up(far)
			await _frames(3)
			_expect(sc.st == "loose", "screw dropped off the mat stays loose, got %s" % sc.st)
			var hp: Vector2 = g._screw_pos(i)
			_down(hp)
			await _move_to(g._slot_pos(sc.home), 10)
			await _shot("02_screw_to_mat")
			_up(g._slot_pos(sc.home))
			await _frames(3)
			first = false
		else:
			await _unscrew(i)
			await _move_to(g._slot_pos(sc.home), 6)
			_up(g._slot_pos(sc.home))
			await _frames(3)
		_expect(sc.st == "mat", "screw %d parked on the mat (%s)" % [i, sc.st])
	await _wait_stage("pry")


func _unscrew(i: int) -> void:
	var p: Vector2 = g._screw_pos(i)
	_down(p)
	await _wait(0.75)
	_expect(g._screws[i].st == "held", "screw %d comes out after holding (%s)" % [i, g._screws[i].st])


func _pry(deep: bool) -> void:
	await _idle()
	_expect(g._stage() == "pry", "pry step")
	var lever: Vector2 = g._w2s(g._seam_at(0.0))
	_down(lever)
	await _move_to(lever + Vector2(0, 14), 3)
	_up(lever + Vector2(0, 14))
	await _frames(2)
	_expect(g._sub == "lever", "a weak pull does not open the seam")
	_down(lever)
	await _move_to(lever + Vector2(0, 62), 8)
	if deep:
		await _shot("02_pry_lever")
	_up(lever + Vector2(0, 62))
	await _frames(3)
	_expect(g._sub == "slide", "seam opens in the green zone")
	await _slide_pick(deep)
	await _wait_stage("battery")


func _slide_pick(deep: bool) -> void:
	var p: Vector2 = g._w2s(g._seam_at(g._pick_s))
	_down(p)
	var s := 0.0
	var mid_shot := false
	var guard := 0
	while g._sub == "slide" and guard < 400:
		guard += 1
		s += 28.0
		var q: Vector2 = g._w2s(g._seam_at(s))
		_move(q)
		await _frames(1)
		if deep and not mid_shot and g._travel > g._seam_len * 0.4:
			mid_shot = true
			await _shot("02_pry_slide")
		if g._sub == "slide" and s - g._travel > 220.0:
			# stuck: the hidden screw
			_up(q)
			await _frames(3)
			await _shot("02_hidden_hint")
			await _hidden_screw()
			p = g._w2s(g._seam_at(g._pick_s))
			_down(p)
			s = g._travel
	_up(g._pos)
	await _frames(2)
	_expect(g._sub != "slide", "the pick went all round, travel %d of %d" % [int(g._travel), int(g._seam_len)])
	if deep:
		await _frames(14)
		await _shot("03_cover_lifting")


func _hidden_screw() -> void:
	var hi := -1
	for i in g._screws.size():
		if g._screws[i].hidden:
			hi = i
	_expect(hi >= 0, "a hidden screw blocks the pick")
	if hi < 0:
		return
	var hp: Vector2 = g._holes[g._screws[hi].home].p
	var fp: Vector2 = g._w2s(hp)
	_down(fp)
	await _move_to(fp + Vector2(90, 40), 8)
	_up(fp + Vector2(90, 40))
	await _frames(3)
	_expect(not g._screws[hi].hidden, "peeling the foot reveals the screw")
	await _shot("02_found_screw")
	await _unscrew(hi)
	await _move_to(g._slot_pos(g._screws[hi].home), 8)
	_up(g._slot_pos(g._screws[hi].home))
	await _frames(3)
	_expect(g._screws[hi].st == "mat", "hidden screw parked too")


func _battery() -> void:
	await _idle()
	_expect(g._stage() == "battery", "battery step")
	var bp: Vector2 = g._wr(g._bat_plug_rect()).get_center()
	if g._bat_off == 0.0 and g._mistakes == 0:
		await _shot("03_battery")
	_down(bp)
	await _move_to(bp + Vector2(0, 100), 10)
	_up(bp + Vector2(0, 100))
	await _frames(3)
	_expect(g._stage() != "battery" and not g._bat_on, "battery disconnected")


func _swap(deep: bool) -> void:
	await _click_tool("Пластик", "LT_TOOL_PLASTIC")
	_expect(g._sub == "screws", "plastic spudger accepted")
	await _idle()
	await _shot("04_swap_screws")
	for k in 3:
		var p: Vector2 = g._w2s(g.BAT_SCREWS[k])
		_down(p)
		await _wait(0.7)
		_up(p)
		await _frames(2)
	_expect(g._sub == "out", "battery screws out (%s)" % g._sub)
	var from: Vector2 = g._old_bat_rect().get_center()
	var box: Vector2 = g._box_rect().get_center()
	if deep:
		# yanking it out bends the swollen cell
		_down(from)
		_move(from + Vector2(20, 330))
		await _frames(4)
		_up(from + Vector2(20, 330))
		await _frames(3)
		_expect(g._mistakes == 2 and not g._old_gone, "rough pull is a mistake, got %d" % g._mistakes)
		await _wait(0.4)
	_down(from)
	await _move_to(from.lerp(box, 0.6), 22)
	await _shot("04_swap_carry")
	await _move_to(box, 16)
	_up(box)
	await _frames(3)
	_expect(g._old_gone and g._sub == "in", "old battery in the fire box (%s)" % g._sub)
	await _shot("04_swap_new")
	var nb: Vector2 = g._new_bat_rect().get_center()
	var bay: Vector2 = g._w2s(g.BATTERY.get_center())
	_down(nb)
	await _move_to(bay, 14)
	_up(bay)
	await _frames(3)
	_expect(g._new_in and g._sub == "newscrews", "new battery in place")
	for k in 3:
		var p2: Vector2 = g._w2s(g.BAT_SCREWS[k])
		_down(p2)
		await _wait(0.7)
		_up(p2)
		await _frames(2)
	await _wait_stage("cables")


func _cables(shoot: bool) -> void:
	await _idle()
	_expect(g._stage() == "cables", "cables step")
	if shoot:
		await _shot("04_cables")
	var latch: Vector2 = g._wr(g._latch_rect()).get_center()
	_down(latch)
	await _move_to(latch + Vector2(0, -60), 6)
	_up(latch + Vector2(0, -60))
	await _frames(12)
	_expect(g._latch_open, "latch flipped open")
	if shoot:
		await _shot("04_latch_open")
	var tab: Vector2 = g._wr(g._tab_rect()).get_center()
	_down(tab)
	await _move_to(tab + Vector2(100, 0), 8)
	_up(tab + Vector2(100, 0))
	await _frames(3)
	_expect(g._rib >= 56.0, "ribbon out")
	var fan: Vector2 = g._wr(g._fan_plug_rect()).get_center()
	_down(fan)
	await _move_to(fan + Vector2(0, 70), 8)
	_up(fan + Vector2(0, 70))
	await _frames(3)
	_expect(g._fplug >= 34.0, "fan unplugged")
	if shoot:
		await _shot("04_cables_out")
	await _wait_stage("sink")


func _sink(shoot: bool) -> void:
	await _idle()
	_expect(g._stage() == "sink", "heatsink step")
	if shoot:
		await _shot("05_heatsink")
	for n in [4, 3, 2, 1]:
		var k: int = g._hs_num.find(n)
		var p: Vector2 = g._w2s(g.HS_SCREWS[k])
		_down(p)
		if n == 3 and shoot:
			await _wait(0.3)
			await _shot("05_heatsink_turning")
			await _wait(0.45)
		else:
			await _wait(0.75)
		_up(p)
		await _frames(2)
		_expect(g._hs_out[k], "heatsink screw %d loose" % n)
	if g.fault == "paste":
		_expect(g._sub == "wiggle", "dried paste glues the heatsink")
		var c: Vector2 = g._w2s(g.PLATE.get_center())
		_down(c)
		await _move_to(c + Vector2(0, -160), 8)
		_up(c + Vector2(0, -160))
		await _frames(3)
		_expect(g._sub == "wiggle" and g._mod_on, "cannot just pull a stuck heatsink")
		await _shot("05_stuck")
		_down(c)
		for r in 4:
			await _move_to(c + Vector2(90, 0), 4)
			await _move_to(c + Vector2(-90, 0), 6)
		_up(c)
		await _frames(3)
	_expect(g._sub == "lift", "heatsink ready to lift (%s)" % g._sub)
	if shoot:
		await _shot("05_heatsink_lift")
	var c2: Vector2 = g._w2s(g.PLATE.get_center())
	_down(c2)
	await _move_to(c2 + Vector2(10, -220), 12)
	if shoot:
		await _shot("05_heatsink_up")
	_up(c2 + Vector2(10, -220))
	await _wait_stage("clean")


func _clean(shoot: bool) -> void:
	await _idle()
	_expect(g._stage() == "clean", "cleaning step")
	if shoot:
		await _shot("06_bench")
	var felt: Vector2 = g._wr(g.B_FELT).get_center()
	_down(felt)
	await _move_to(felt + Vector2(40, 90), 8)
	if shoot:
		await _shot("06_felt_pull")
	await _move_to(felt + Vector2(90, 230), 8)
	_up(felt + Vector2(90, 230))
	await _idle()
	_expect(g._felt_gone and g._sub == "spin", "dust felt pulled off (%s)" % g._sub)
	var fc: Vector2 = g._w2s(g.B_FAN_C)
	var fr: float = g.B_FAN_R * g._cam_s * 0.66
	_down(fc + Vector2(fr, 0))
	for k in 14:
		_move(fc + Vector2.from_angle((k + 1) * 0.42) * fr)
		await _frames(1)
	_up(g._pos)
	await _wait(0.35)
	if shoot:
		await _shot("06_fan_spinning")
	await _wait(2.2)
	if g.fault == "fan":
		_expect(g._sub == "swap", "dead fan found (%s)" % g._sub)
		await _shot("06_fan_dead")
		await _click_tool("12 В", "wrong fan")
		_expect(g._mistakes >= 1 and g._sub == "swap", "wrong fan is a mistake")
		await _click_tool("5 В", "right fan")
		await _wait(0.3)
		await _shot("06_fan_new_in")
		await _idle()
		await _frames(2)
	_expect(g._sub == "hold", "fan checked, blades not held yet (%s)" % g._sub)
	if g._notes.has("LT_NOTE_POWER"):
		# the clumsy one blows without holding the blades
		var bad := fc + Vector2(fr, 74.0)
		var before: int = g._mistakes
		_down(bad)
		await _move_to(bad + Vector2(-40, 10), 4)
		_up(bad + Vector2(-40, 10))
		await _frames(3)
		_expect(g._mistakes == before + 1, "blowing a free fan is a mistake")
		await _wait(1.0)
	await _tap(fc)
	_expect(g._fan_held and g._sub == "blow", "blades held")
	await _blow_all(shoot)
	await _wait_stage("paste")


func _blow_all(shoot: bool) -> void:
	var off := Vector2(0, 74)
	var top: float = g._w2s(Vector2(0, 90)).y
	var bot: float = g._w2s(Vector2(0, 690)).y
	var x0: float = g._w2s(Vector2(165, 0)).x
	var x1: float = g._w2s(Vector2(575, 0)).x
	var y := top
	var dir := 1
	_down(Vector2(x0, y) + off)
	var shot_done := false
	while y <= bot + 20.0 and g._sub == "blow":
		var a := Vector2(x0 if dir > 0 else x1, y) + off
		var b := Vector2(x1 if dir > 0 else x0, y) + off
		_move(a)
		await _frames(1)
		await _move_to(b, 10)
		if shoot and not shot_done and y > (top + bot) * 0.45:
			shot_done = true
			await _shot("06_blowing")
		y += 46.0
		dir = -dir
	_up(g._pos)
	await _frames(2)
	_expect(g._motes_left == 0, "all dust blown out, %d left" % g._motes_left)


func _paste(shoot: bool, too_much := false) -> void:
	await _idle()
	_expect(g._stage() == "paste" and g._sub == "wipe", "wipe step")
	if shoot:
		await _shot("07_paste_old")
	for rect in [g.D_DIE, g.D_SPOT]:
		var r: Rect2 = rect
		var a: Vector2 = g._w2s(r.position)
		var b: Vector2 = g._w2s(r.end)
		var y := a.y + 8.0
		var dir := 1
		_down(Vector2(a.x, y))
		while y <= b.y and g._sub == "wipe":
			await _move_to(Vector2(b.x if dir > 0 else a.x, y), 6)
			y += 30.0
			dir = -dir
			if shoot and rect == g.D_DIE and y > (a.y + b.y) * 0.5 and y < (a.y + b.y) * 0.5 + 31.0:
				await _shot("07_wiping")
		_up(g._pos)
		await _frames(2)
		if g._sub != "wipe":
			break
	_expect(g._sub == "apply", "both faces clean (%s) die %.2f plate %.2f" % [g._sub, g._residue_left(g._res_die), g._residue_left(g._res_plate)])
	await _idle()
	if shoot:
		await _shot("07_clean_die")
	var die: Vector2 = g._wr(g.D_DIE).get_center()
	if too_much:
		var before: int = g._mistakes
		_down(die)
		await _wait(2.4)
		await _shot("07_too_much")
		_up(die)
		await _frames(3)
		_expect(g._mistakes == before + 1 and g._paste == 0.0, "too much paste is a mistake")
	_down(die)
	await _wait(0.5)
	_up(die)
	await _frames(2)
	_expect(g._sub == "apply" and g._paste > 0.0, "a little paste is not enough yet")
	_down(die)
	await _wait(1.0)
	if shoot:
		await _shot("07_squeezing")
	_up(die)
	await _frames(2)
	_expect(g._sub == "good", "right amount accepted (%.2f, %s)" % [g._paste, g._sub])
	if shoot:
		await _shot("07_paste_good")
	await _wait_stage("seat")


func _seat(shoot: bool) -> void:
	await _idle()
	_expect(g._stage() == "seat" and g._sub == "seat", "seat step")
	if shoot:
		await _shot("08_seat")
	var from: Vector2 = g._w2s(g.PLATE.get_center() + g._mod_off)
	var to: Vector2 = from - g._mod_off * g._cam_s
	_down(from)
	await _move_to(to + Vector2(6, -4), 12)
	_up(to + Vector2(6, -4))
	await _frames(3)
	_expect(g._sub == "screws", "heatsink snaps onto the CPU (%s)" % g._sub)
	for n in [1, 2, 3, 4]:
		var k: int = g._hs_num.find(n)
		var p: Vector2 = g._w2s(g.HS_SCREWS[k])
		_down(p)
		await _wait(0.75)
		if n == 2 and shoot:
			await _shot("08_tighten")
		_up(p)
		await _frames(2)
		_expect(not g._hs_out[k], "heatsink screw %d tight" % n)
	await _wait_stage("connect")


func _connect(shoot: bool) -> void:
	await _idle()
	_expect(g._stage() == "connect", "connect step")
	if shoot:
		await _shot("09_connect")
	var fan: Vector2 = g._wr(g._fan_plug_rect()).get_center()
	_down(fan)
	await _move_to(fan + Vector2(0, -70), 8)
	_up(fan + Vector2(0, -70))
	await _frames(3)
	_expect(g._fplug == 0.0, "fan plugged back")
	var tab: Vector2 = g._wr(g._tab_rect()).get_center()
	_down(tab)
	await _move_to(tab + Vector2(-110, 0), 8)
	_up(tab + Vector2(-110, 0))
	await _frames(3)
	_expect(g._rib == 0.0, "ribbon back in")
	var latch: Vector2 = g._wr(g._latch_rect()).get_center()
	_down(latch)
	await _move_to(latch + Vector2(0, 60), 6)
	_up(latch + Vector2(0, 60))
	await _frames(12)
	_expect(not g._latch_open, "latch closed")
	if shoot:
		await _shot("09_connect_battery")
	var bp: Vector2 = g._wr(g._bat_plug_rect()).get_center()
	_down(bp)
	await _move_to(bp + Vector2(0, -90), 8)
	_up(bp + Vector2(0, -90))
	await _frames(3)
	_expect(g._bat_on, "battery connected last")
	await _wait_stage("close")


func _close(shoot: bool, punch := false) -> void:
	await _idle()
	_expect(g._stage() == "close" and g._sub == "put", "cover step")
	if shoot:
		await _shot("10_cover")
	var from: Vector2 = g._w2s(g.COVER.get_center() + g._cover_off)
	var to: Vector2 = from - g._cover_off * g._cam_s
	_down(from)
	await _move_to(to.lerp(from, 0.35), 8)
	if shoot:
		await _shot("10_cover_drag")
	await _move_to(to + Vector2(5, 3), 6)
	_up(to + Vector2(5, 3))
	await _idle()
	_expect(g._sub == "snap", "cover in place (%s)" % g._sub)
	if shoot:
		await _shot("10_snap")
	_down(g._w2s(g._seam_at(10.0)))
	var s := 10.0
	var mid := false
	while g._sub == "snap" and s < g._seam_len + 200.0:
		s += 40.0
		_move(g._w2s(g._seam_at(s)))
		await _frames(1)
		if shoot and not mid and s > g._seam_len * 0.5:
			mid = true
			await _shot("10_snapping")
	_up(g._pos)
	await _idle()
	_expect(g._sub == "screws", "all clips snapped (%s)" % g._sub)
	if shoot:
		await _shot("11_screws_back")
	var order: Array = range(g._screws.size())
	if punch:
		await _punch_path()
	var shown := false
	for i in order:
		var sc: Dictionary = g._screws[i]
		if sc.st == "tight":
			continue
		var home: int = sc.home
		var from_m: Vector2 = sc.mat
		var hp: Vector2 = g._w2s(g._holes[home].p)
		_down(from_m)
		await _move_to(from_m.lerp(hp, 0.6), 6)
		if shoot and not shown:
			await _shot("11_screw_carry")
		await _move_to(hp, 5)
		_up(hp)
		await _frames(2)
		_expect(sc.st == "seated" and sc.hole == home, "screw %d back in its hole (%s)" % [i, sc.st])
		_down(hp)
		await _wait(0.4)
		if shoot and not shown:
			await _shot("11_screw_tighten")
			shown = true
		await _wait(0.45)
		_up(hp)
		await _frames(2)
		_expect(sc.st == "tight", "screw %d tight (%s %.2f)" % [i, sc.st, g._prog])
	if shoot:
		await _shot("11_closed")
	await _wait_stage("boot")


## A long screw into a short hole: stopping in time is free, forcing it breaks the board.
func _punch_path() -> void:
	var long_i := -1
	var short_h := -1
	var long_h := -1
	var short_i := -1
	for i in g._screws.size():
		if g._screws[i].ln == 2 and long_i < 0:
			long_i = i
		if g._screws[i].ln == 0 and short_i < 0:
			short_i = i
	for h in g._holes.size():
		if g._holes[h].ln == 0 and short_h < 0:
			short_h = h
		if g._holes[h].ln == 2 and long_h < 0:
			long_h = h
	var sc: Dictionary = g._screws[long_i]
	var hp: Vector2 = g._w2s(g._holes[short_h].p)
	_down(sc.mat)
	await _move_to(hp, 10)
	_up(hp)
	await _frames(2)
	var before: int = g._mistakes
	_down(hp)
	await _wait(0.6)
	_expect(g._prog > 0.5, "the long screw meets resistance (%.2f)" % g._prog)
	await _shot("11_resists")
	_up(hp)
	await _frames(2)
	_expect(sc.st == "loose" and g._mistakes == before, "letting go in time is free (%s)" % sc.st)
	_down(hp)
	await _move_to(g._slot_pos(sc.home), 8)
	_up(g._slot_pos(sc.home))
	await _frames(2)
	_expect(sc.st == "mat", "long screw back on the mat")
	# a short screw in a long hole just spins
	var sc2: Dictionary = g._screws[short_i]
	var lp: Vector2 = g._w2s(g._holes[long_h].p)
	_down(sc2.mat)
	await _move_to(lp, 10)
	_up(lp)
	await _frames(2)
	_down(lp)
	await _wait(1.1)
	await _shot("11_short_screw")
	_up(lp)
	await _frames(2)
	_expect(sc2.st == "loose" and g._mistakes == before, "short screw spins, no penalty (%s)" % sc2.st)
	_down(lp)
	await _move_to(g._slot_pos(sc2.home), 8)
	_up(g._slot_pos(sc2.home))
	await _frames(2)
	# now force the long one
	_down(sc.mat)
	await _move_to(hp, 10)
	_up(hp)
	await _frames(2)
	_down(hp)
	await _wait(2.0)
	_up(hp)
	await _frames(3)
	_expect(g._mistakes == before + 2 and g._holes[short_h].damaged, "forcing it punches through (mistakes %d)" % g._mistakes)
	await _shot("11_punched")


func _boot(shoot: bool) -> void:
	await _idle()
	_expect(g._stage() == "boot" and g._sub == "plug", "boot step")
	if shoot:
		await _shot("12_boot_plug")
	var d: Dictionary = g._desk_geo()
	var plug: Rect2 = d.plug
	var from: Vector2 = plug.get_center() + g._plug_off
	_down(from)
	await _move_to(plug.get_center(), 8)
	_up(plug.get_center())
	await _frames(3)
	_expect(g._plugged and g._sub == "power", "charger back in")
	if shoot:
		await _shot("12_boot_power")
	var pw: Vector2 = d.power
	_down(pw)
	await _wait(0.5)
	if shoot:
		await _shot("12_power_hold")
	await _wait(0.6)
	_up(pw)
	_expect(g._sub == "boot", "holding the button boots it")
	await _wait(0.8)
	if shoot:
		await _shot("12_logo")
	await _wait(2.2)
	if shoot:
		await _shot("12_stress")
	await _wait(2.4)
	_expect(g._result, "result card shown")
	await _wait(2.2)
	if shoot:
		await _shot("13_result")


func _finish(ok: bool) -> void:
	_expect(results.is_empty(), "done not emitted before the button")
	_expect(not g._btn.disabled, "DONE enabled")
	await _click(g._btn.get_global_rect().get_center())
	await _frames(6)
	_expect(results == [ok], "done(%s) exactly once, got %s" % [ok, str(results)])
	await _wait(0.3)


# ---------------------------------------------------------------- plumbing

func _open(setup: Dictionary, t: String) -> void:
	tag = t
	results = []
	var script: Script = load(PATH)
	var holder: Array = []
	m.run_minigame(script, func(x):
		holder.append(x)
		for k in setup:
			x.set(k, setup[k]), func(r): results.append(r))
	g = holder[0]
	await _wait(0.6)


func _expect(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL [%s] %s | stage=%s sub=%s mistakes=%s" % [tag, what, g._stage() if is_instance_valid(g) else "?",
			g._sub if is_instance_valid(g) else "?", str(g._mistakes) if is_instance_valid(g) else "?"])


func _shot(name: String) -> void:
	if not shots:
		return
	await m.shot(tag + "_" + name)


func _wait(sec: float) -> void:
	await m.wait(sec)


func _frames(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await m.get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _idle() -> void:
	RenderingServer.render_loop_enabled = false
	var guard := 0
	await m.get_tree().process_frame
	while is_instance_valid(g) and g.busy() and guard < 600:
		guard += 1
		await m.get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _wait_stage(st: String) -> void:
	RenderingServer.render_loop_enabled = false
	var guard := 0
	while is_instance_valid(g) and g._stage() != st and guard < 900:
		guard += 1
		await m.get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	_expect(g._stage() == st, "reaches step %s" % st)
	await _idle()


func _down(p: Vector2) -> void:
	_button(true, p)


func _up(p: Vector2) -> void:
	_button(false, p)


func _button(pressed: bool, p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.position = p
	e.global_position = p
	m.get_viewport().push_input(e, true)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	m.get_viewport().push_input(e, true)


## Moves the finger from where it is to p over several frames.
func _move_to(p: Vector2, steps: int) -> void:
	var from: Vector2 = g._pos
	for i in steps:
		_move(from.lerp(p, float(i + 1) / steps))
		await _frames(1)


func _tap(p: Vector2) -> void:
	_down(p)
	await _frames(3)
	_up(p)
	await _frames(3)


func _click(p: Vector2) -> void:
	_down(p)
	await _frames(2)
	_up(p)
	await _frames(3)


func _find_button(root: Node, icon_or_text: String) -> Button:
	for c in root.find_children("*", "Button", true, false):
		var b := c as Button
		if icon_or_text == "x":
			if b.text == "" and b.icon != null:
				return b
		elif b.text.contains(icon_or_text) and b.is_visible_in_tree():
			return b
	return null


func _click_tool(text: String, key: String) -> void:
	await _click_tool_in(g._tools, text, key)


func _click_tool_in(root: Node, text: String, key: String) -> void:
	await _idle()
	var b := _find_button(root, text)
	if b == null:
		b = _find_button(root, tr_key(key))
	_expect(b != null, "button %s is there" % key)
	if b != null:
		await _click(b.get_global_rect().get_center())


func tr_key(key: String) -> String:
	return TranslationServer.translate(key)
