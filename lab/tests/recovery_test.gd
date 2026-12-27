extends RefCounted
## Plays the data recovery minigame with real InputEventMouseButton/Motion pushed into the viewport (they
## arrive in the minigame's _gui_input and on its buttons exactly like a finger), asserts every step advances,
## walks the mistake paths, checks done(ok)/stars and photographs the steps.
##
##   godot --path . --resolution 720x1280 --fixed-fps 60 -- --test=res://tests/recovery_test.gd --lang=ru --out=DIR
## Optional after `--`: --only=pcb,heads,stick,bad,deleted   --runs=clean,mistakes,quit,random   --shots=no

const SCRIPT := "res://scripts/minigames/data_recovery.gd"
const FAULTS := ["pcb", "heads", "stick", "bad", "deleted"]

var m
var mg
var results: Array = []
var checks := 0
var fails: Array = []
var shots := true
var label := ""


func run(main) -> void:
	m = main
	var only: Array = FAULTS
	var runs: Array = ["clean", "mistakes", "quit", "random"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
		if a.begins_with("--runs="):
			runs = Array(a.substr(7).split(","))
		if a == "--shots=no":
			shots = false
	if "clean" in runs:
		for f in only:
			await _clean(f)
	if "mistakes" in runs:
		for f in only:
			await _mistakes_run(f)
	if "quit" in runs:
		await _quit_run()
	if "random" in runs:
		await _random_runs()
	print("CHECKS: %d, FAILED: %d" % [checks, fails.size()])
	for f in fails:
		print("  FAIL ", f)
	print("RECOVERY_TEST_" + ("OK" if fails.is_empty() else "FAILED"))


# ---------------------------------------------------------------- helpers

func _check(cond: bool, msg: String) -> bool:
	checks += 1
	if not cond:
		fails.append("[%s] %s" % [label, msg])
		print("FAIL: [%s] %s" % [label, msg])
	return cond


func _open(fault: String, seed_v: int) -> void:
	var script: Script = load(SCRIPT)
	var cap: Array = []
	var res: Array = []
	results = res
	var progress_before := Progress.value("data_recovery_done")
	m.run_minigame(script, func(g):
		g.fault = fault
		g.seed_value = seed_v
		cap.append(g), func(ok): res.append(ok))
	mg = cap[0]
	mg.set_meta("progress_before", progress_before)
	await m.wait(0.5)


func _close_overlays() -> void:
	for c in m.overlay.get_children():
		c.queue_free()
	await m.wait(0.3)


func _shot(name: String) -> void:
	if shots:
		await m.shot("%s_%s" % [label, name])


func _screen(v: Vector2) -> Vector2:
	return mg._to_screen(v)


func _push(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	m.get_viewport().push_input(e)


func _motion(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	m.get_viewport().push_input(e)


## Finger down at a virtual point of the play area.
func down(v: Vector2) -> void:
	_push(_screen(v), true)
	await m.wait(0.03)


func up(v: Vector2) -> void:
	_push(_screen(v), false)
	await m.wait(0.06)


func move(a: Vector2, b: Vector2, steps := 12, dt := 0.03) -> void:
	var prev := _screen(a)
	for i in range(1, steps + 1):
		var p := _screen(a.lerp(b, i / float(steps)))
		_motion(p, p - prev)
		prev = p
		await m.wait(dt)


func tap(v: Vector2) -> void:
	await down(v)
	await up(v)


func drag(a: Vector2, b: Vector2, steps := 12) -> void:
	await down(a)
	await move(a, b, steps)
	await up(b)


## Presses a real Button by touching its middle.
func press(name: String) -> bool:
	var n: Node = mg.find_child(name, true, false)
	if not _check(n != null, "button %s not found (stage %s)" % [name, mg._stage]):
		return false
	var c := n as Control
	var p := c.get_global_rect().get_center()
	_check(Rect2(Vector2.ZERO, m.get_viewport().get_visible_rect().size).has_point(p), "button %s is off screen %s" % [name, p])
	_push(p, true)
	await m.wait(0.05)
	_push(p, false)
	await m.wait(0.12)
	return true


func wait_stage(name: String, timeout := 9.0) -> bool:
	var t := 0.0
	while is_instance_valid(mg) and mg._stage != name and t < timeout:
		await m.wait(0.1)
		t += 0.1
	return _check(is_instance_valid(mg) and mg._stage == name, "expected stage '%s', got '%s'" % [name, mg._stage if is_instance_valid(mg) else "freed"])


func layout_check() -> void:
	# the play area must be big enough and free of the header and bottom bar
	var a: Rect2 = mg._area_rect()
	_check(a.size.y >= 640.0, "play area too small in %s: %s (bar %s, head %s)" % [mg._stage, a.size, mg._bar.size, mg._head.size])
	_check(mg._bar.position.y + mg._bar.size.y <= mg.size.y + 1.0 or not mg._bar.visible, "bottom bar leaves the screen in %s" % mg._stage)


# ---------------------------------------------------------------- per stage drivers

func do_story(fault: String) -> void:
	await wait_stage("story")
	await m.wait(0.3)
	layout_check()
	await _shot("01_story")
	await press("take")
	await wait_stage("diag")


func do_diag(fault: String, do_shots := true) -> void:
	await wait_stage("diag")
	await m.wait(0.3)
	layout_check()
	if do_shots:
		await _shot("02_diag_start")
	# listening: hold a finger on the drive
	var at: Vector2 = mg.DRIVE_DIAG.get_center()
	await down(at)
	await m.wait(1.6)
	_check(mg._listening, "holding the drive must start listening")
	if do_shots:
		await _shot("02_diag_listening")
	await m.wait(1.9)
	await up(at)
	_check(mg._tools_done.has("listen"), "listening long enough must give the sound clue")
	_check(not mg._listening, "releasing stops listening")
	await press("tool_look")
	_check(mg._tool == "look", "look tool selected")
	var parts: Array = mg.PARTS
	for i in parts.size():
		var pos: Vector2 = mg._part_pos(parts[i]) + Vector2(0, 140)
		await down(pos)
		await m.wait(0.75)
		if i == 0 and do_shots:
			await _shot("02_diag_loupe")
		await up(pos)
	_check(mg._look.size() == 3, "all three board parts inspected, got %d" % mg._look.size())
	_check(mg._tools_done.has("look"), "board inspection gives a clue")
	await press("tool_smart")
	await m.wait(3.0)
	_check(mg._tools_done.has("smart"), "SMART report gives a clue")
	if do_shots:
		await _shot("02_diag_smart")
	await press("decide")
	await wait_stage("method")


func do_method(fault: String) -> void:
	await wait_stage("method")
	await m.wait(0.6)
	layout_check()
	await _shot("03_method")
	var right: String = mg.RIGHT[fault]
	await press("method_" + right)
	await m.wait(0.4)
	await _shot("03_method_right")
	_check(mg._mistakes == 0 or label.ends_with("x"), "no mistake for the right method")


func do_donor() -> void:
	await wait_stage("donor")
	await m.wait(0.4)
	layout_check()
	await _shot("04_donor")
	for k in mg._donors.size():
		if mg._donors[k].ok:
			await tap(mg._donor_rect(k).get_center())
			break
	_check(mg._busy > 0.0, "right donor accepted")


func do_screws() -> void:
	await wait_stage("screws")
	await m.wait(0.4)
	layout_check()
	await _shot("05_screws")
	var n: int = mg._screws.size()
	for i in n:
		await tap(mg._screws[i].p)
		await m.wait(0.15)
	await m.wait(0.6)
	_check(mg._screws_left() == 0, "all board screws out")
	await _shot("05_screws_out")
	await drag(Vector2(350, 420), Vector2(350, 150))
	await wait_stage("rom")


func _wait_temp(target: float, timeout := 6.0) -> void:
	var t := 0.0
	while mg._temp < target and t < timeout:
		await m.wait(0.05)
		t += 0.05


func do_rom() -> void:
	await wait_stage("rom")
	await m.wait(0.4)
	layout_check()
	var home: Vector2 = mg._rom_home()
	var foot: Vector2 = mg._rom_foot()
	await down(home)
	await _wait_temp(232.0)
	await _shot("06_rom_heating")
	var spot := Vector2(350, 560)
	await move(home, spot, 10)
	_check(mg._rom_phase == "move", "hot chip follows the finger (phase %s)" % mg._rom_phase)
	await up(spot)
	await m.wait(0.2)
	_check(mg._rom_phase == "move", "chip stays loose after release")
	var guard := 0
	while mg._chip_rot != 0 and guard < 5:
		await press("rotate")
		guard += 1
	_check(mg._chip_rot == 0, "rotate button orients the chip")
	await _shot("06_rom_move")
	var from: Vector2 = mg._chip
	await drag(from, foot + Vector2(0, 40), 12)
	_check(mg._rom_phase == "solder", "chip placed on the donor footprint (phase %s, chip %s)" % [mg._rom_phase, mg._chip])
	await m.wait(0.2)
	await down(foot)
	await _wait_temp(232.0)
	await _shot("06_rom_solder")
	await up(foot)
	_check(mg._busy > 0.0, "chip soldered (temp %d)" % int(mg._temp))
	await _shot("06_rom_done")


func do_mount() -> void:
	await wait_stage("mount")
	await m.wait(0.4)
	layout_check()
	await _shot("07_mount")
	await drag(mg.MOUNT_TRAY.get_center(), mg.MOUNT_DRIVE.get_center())
	_check(mg._busy > 0.0, "board mounted")
	await m.wait(0.3)
	await _shot("07_mounted")


func do_prep() -> void:
	await wait_stage("prep")
	await m.wait(0.4)
	layout_check()
	await _shot("04_prep")
	for k in 2:
		await drag(mg.GLOVE_HOME[k], mg.HANDS[k] + Vector2(0, 30))
	_check(mg._gloves[0] and mg._gloves[1], "both gloves on")
	await tap(mg.SWITCH)
	_check(mg._filter, "filter on")
	await m.wait(1.2)
	await _shot("04_prep_filtering")
	await m.wait(2.6)
	_check(mg._dust <= 0.0, "air is clean after waiting")
	await _shot("04_prep_clean")
	await tap(mg.BOX_DRIVE.get_center())
	_check(mg._busy > 0.0, "drive accepted after clean air")


func do_lid() -> void:
	await wait_stage("lid")
	await m.wait(0.4)
	layout_check()
	await _shot("05_lid")
	for k in 6:
		await tap(mg._lid_screw_pos(k))
		await m.wait(0.1)
	await m.wait(0.5)
	_check(mg._screws_left() == 0, "lid screws out")
	await _shot("05_lid_screws_out")
	await drag(Vector2(350, 300), Vector2(620, 300))
	_check(mg._busy > 0.0, "lid slid away")


func do_comb() -> void:
	await wait_stage("comb")
	await m.wait(0.4)
	layout_check()
	await _shot("06_comb")
	await drag(mg.TRAY_COMB, mg._tip(mg.PARK_A) + Vector2(0, 36))
	_check(mg._comb_on, "comb on the heads")
	await _shot("06_comb_on")
	await drag(mg.PIVOT, mg.PIVOT + Vector2(0, 230), 14)
	_check(not mg._stack_in, "old stack removed")
	await _shot("06_comb_out")


func do_heads() -> void:
	await wait_stage("heads")
	await m.wait(0.4)
	layout_check()
	await _shot("07_heads_insert")
	await drag(mg.NEW_STACK_HOME, mg.PIVOT, 14)
	_check(mg._heads_phase == "comb", "donor stack seated (phase %s)" % mg._heads_phase)
	await _shot("07_heads_comb")
	var cp: Vector2 = mg._comb_pos
	await drag(cp, cp + Vector2(0, 250), 12)
	_check(mg._heads_phase == "lid", "comb removed (phase %s)" % mg._heads_phase)
	await _shot("07_heads_lid")
	await drag(mg.LID_THUMB, mg.LID.get_center(), 16)
	_check(mg._heads_phase == "done", "lid back on (phase %s)" % mg._heads_phase)
	await m.wait(0.4)
	await _shot("07_heads_closed")


## Turns the platters by the hub: `turns` full circles of finger travel around the spindle.
func _spin_hub(turns: float) -> void:
	var rad := 70.0
	var c: Vector2 = mg.PC_C
	var a := -PI / 2
	await down(c + Vector2(cos(a), sin(a)) * rad)
	var prev := c + Vector2(cos(a), sin(a)) * rad
	var steps := int(turns * 24.0)
	for i in range(1, steps + 1):
		var na := a + TAU * turns * i / steps
		var p := c + Vector2(cos(na), sin(na)) * rad
		_motion(_screen(p), _screen(p) - _screen(prev))
		prev = p
		await m.wait(0.02)
	await up(prev)


func do_unstick() -> void:
	await wait_stage("unstick")
	await m.wait(0.4)
	layout_check()
	await _shot("06_unstick")
	await _spin_hub(1.35)
	_check(mg._spin >= TAU, "platters turned a full circle (%.1f)" % mg._spin)
	await _shot("06_unstick_free")
	var start: Vector2 = mg._tip(mg.STUCK_A)
	await down(start)
	var prev := start
	for i in range(1, 15):
		var deg := lerpf(mg.STUCK_A, mg.PARK_A, i / 14.0)
		var p: Vector2 = mg.PIVOT + Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * mg.ARM
		_motion(_screen(p), _screen(p) - _screen(prev))
		prev = p
		await m.wait(0.03)
	await up(prev)
	_check(mg._arm == mg.PARK_A, "heads parked on the ramp (%.1f)" % mg._arm)
	await _shot("06_unstick_parked")


func do_close() -> void:
	await wait_stage("close")
	await m.wait(0.4)
	layout_check()
	await _shot("07_close")
	await drag(mg.LID_THUMB, mg.LID.get_center(), 16)
	_check(mg._busy > 0.0, "lid closed")


func do_link() -> void:
	await wait_stage("link")
	await m.wait(0.4)
	layout_check()
	await _shot("08_link")
	var a: Vector2 = mg.BOX_PAT.get_center()
	var b: Vector2 = mg.BOX_SPARE.get_center()
	await down(a)
	await move(a, b, 8)
	await _shot("08_link_drag")
	await up(b)
	_check(mg._link_done > 0.0, "read the patient, write the spare")
	await m.wait(0.4)
	await _shot("08_link_ok")


## Watches the copy, taps Skip whenever the read head hangs. `dawdle` = seconds of hesitation.
func _run_copy(stage: String, dawdle := 0.25) -> void:
	var t := 0.0
	var shot_done := false
	while mg._stage == stage and t < 40.0:
		if mg._stuck >= 0 and not mg._dead:
			if not shot_done:
				await _shot("09_%s_stuck" % stage)
				shot_done = true
			await m.wait(dawdle)
			if mg._stuck >= 0:
				await press("skip")
		else:
			await m.wait(0.1)
		t += 0.1


func do_copy() -> void:
	await wait_stage("copy")
	await m.wait(0.8)
	layout_check()
	await _shot("09_copy")
	await _run_copy("copy")


func do_order(table := true) -> void:
	await wait_stage("order")
	await m.wait(0.4)
	layout_check()
	await _shot("09_order")
	await press("order_table" if table else "order_all")
	await m.wait(0.5)
	await _shot("09_order_chosen")


func do_pass1() -> void:
	await wait_stage("pass1")
	await m.wait(0.8)
	layout_check()
	await _run_copy("pass1")


func do_pass2(retry := true) -> void:
	await wait_stage("pass2")
	await m.wait(0.5)
	layout_check()
	await _shot("10_pass2")
	if retry:
		await press("reverse")
		_check(mg._reverse, "reverse reading toggled")
		var first := true
		for ph in mg._photos:
			var z: int = ph.zone
			var guard := 0
			while mg._zones[z] == 3 and guard < 4 and mg._stage == "pass2":
				await tap(mg._cell(z).get_center())
				await m.wait(0.65)
				guard += 1
				if first:
					await _shot("10_pass2_retry")
					first = false
		_check(mg._sick_photos_left() == 0, "all photo zones recovered (%d left)" % mg._sick_photos_left())
		await _shot("10_pass2_done")
	await press("finish")


func do_block() -> void:
	await wait_stage("block")
	await m.wait(0.4)
	layout_check()
	await _shot("04_block")
	await drag(mg.BLK_HOME, mg.BLK_GAP + Vector2(0, 30))
	_check(mg._blk_on, "write blocker in the cable")
	await m.wait(0.3)
	await _shot("04_blocked")


func do_scan() -> void:
	await wait_stage("scan")
	await m.wait(0.4)
	layout_check()
	await _shot("06_scan")
	var a := Vector2(350, mg.SCAN.position.y + 4)
	var b := Vector2(350, mg.SCAN.end.y + 20)
	await down(a)
	await move(a, a.lerp(b, 0.5), 10)
	await _shot("06_scan_half")
	await move(a.lerp(b, 0.5), b, 10)
	await up(b)
	_check(mg._scan_progress() >= 0.99, "scan reached the bottom (%.2f)" % mg._scan_progress())
	await _shot("06_scan_done")


func do_restore() -> void:
	await wait_stage("restore")
	await m.wait(0.4)
	layout_check()
	await _shot("07_restore")
	await press("restore_other")
	await m.wait(0.7)
	_check(mg._restore_anim > 0.0, "restoring to another disk")
	await _shot("07_restoring")


func do_puzzle(solve := true) -> void:
	await wait_stage("puzzle", 12.0)
	await m.wait(0.5)
	layout_check()
	await _shot("11_puzzle")
	if not solve:
		await press("leave")
		return
	var guard := 0
	while not mg._solved and guard < 14:
		guard += 1
		for i in mg._tiles.size():
			var t: Dictionary = mg._tiles[i]
			if t.slot != t.home:
				var from: Vector2 = mg._slot_rect(t.slot).get_center()
				var to: Vector2 = mg._slot_rect(t.home).get_center()
				await drag(from, to, 6)
				break
		if guard == 2:
			await _shot("11_puzzle_mid")
	_check(mg._solved, "puzzle solved by swapping tiles")
	await m.wait(0.6)
	await _shot("11_puzzle_done")


func do_give(pick_wanted := true) -> void:
	await wait_stage("give")
	await m.wait(0.6)
	layout_check()
	await _shot("12_give")
	var n := 0
	for i in mg._photos.size():
		var ph: Dictionary = mg._photos[i]
		var wanted: bool = ph.cat in mg._wanted
		if n < 4 and not ph.lost and wanted == pick_wanted:
			await tap(mg._thumb_rect(i).get_center())
			n += 1
	_check(mg._picked.size() == n, "tapped photos are selected (%d of %d)" % [mg._picked.size(), n])
	await _shot("12_give_picked")
	await press("give")
	await wait_stage("result")


func do_result(expect_ok: bool, expect_stars: int) -> void:
	await m.wait(1.8)
	layout_check()
	await _shot("13_result")
	_check((mg.stars > 0) == expect_ok, "stars %d, expected ok=%s" % [mg.stars, expect_ok])
	if expect_stars >= 0:
		_check(mg.stars == expect_stars, "expected %d stars, got %d (percent %d, mistakes %d)" % [expect_stars, mg.stars, mg.percent, mg.mistakes])
	var before: int = mg.get_meta("progress_before")
	_check(Progress.value("data_recovery_done") == before + (1 if expect_ok else 0), "progress counter updated only on success")
	var res := results
	await press("done")
	await m.wait(0.3)
	_check(res.size() == 1, "done emitted exactly once (got %d)" % res.size())
	if res.size() == 1:
		_check(res[0] == expect_ok, "done(%s), expected %s" % [res[0], expect_ok])


# ---------------------------------------------------------------- runs

func _clean(fault: String) -> void:
	label = fault
	print("--- clean run: ", fault)
	await _open(fault, 1234 + FAULTS.find(fault) * 101)
	await do_story(fault)
	await do_diag(fault)
	await do_method(fault)
	match fault:
		"pcb":
			await do_donor()
			await do_screws()
			await do_rom()
			await do_mount()
			await do_link()
			await do_copy()
		"heads":
			await do_donor()
			await do_prep()
			await do_lid()
			await do_comb()
			await do_heads()
			await do_link()
			await do_copy()
		"stick":
			await do_prep()
			await do_lid()
			await do_unstick()
			await do_close()
			await do_link()
			await do_copy()
		"bad":
			await do_link()
			await do_order(true)
			await do_pass1()
			await do_pass2()
		"deleted":
			await do_block()
			await do_link()
			await do_scan()
			await do_restore()
	await do_puzzle()
	await do_give()
	_check(mg._mistakes == 0, "clean run has no mistakes (%d): %s" % [mg._mistakes, mg._lessons])
	_check(mg.percent == 100, "clean run recovers everything (%d%%)" % mg.percent)
	await do_result(true, 3)
	await _close_overlays()


func _expect_mistake(before: int, what: String) -> void:
	_check(mg._mistakes == before + 1, "%s must count one mistake (%d -> %d)" % [what, before, mg._mistakes])


## Every run makes plenty of wrong moves, then finishes: never a dead end, done(false) at the end.
func _mistakes_run(fault: String) -> void:
	label = fault + "_x"
	print("--- mistake run: ", fault)
	await _open(fault, 4321 + FAULTS.find(fault) * 77)
	await do_story(fault)
	# the decide button stays locked until two tools have been used
	await wait_stage("diag")
	var decide: Button = mg.find_child("decide", true, false)
	_check(decide.disabled, "cannot decide without diagnosing")
	await press("decide")
	_check(mg._stage == "diag", "locked decide does nothing")
	# release early: not enough listening
	var at: Vector2 = mg.DRIVE_DIAG.get_center()
	await down(at)
	await m.wait(0.5)
	await up(at)
	_check(not mg._tools_done.has("listen"), "a short listen gives no clue")
	await do_diag(fault, false)
	await wait_stage("method")
	await m.wait(0.6)
	var right: String = mg.RIGHT[fault]
	var trap := ""
	for x in mg._methods:
		if x in ["freezer", "chkdsk", "tap"]:
			trap = x
	var before: int = mg._mistakes
	await press("method_" + trap)
	_expect_mistake(before, "trap method")
	_check(mg._data < 100.0, "a trap costs data")
	await _shot("03_wrong_trap")
	var wrong := "scan" if right != "scan" else "heads"
	before = mg._mistakes
	await press("method_" + wrong)
	_expect_mistake(before, "wrong method " + wrong)
	await _shot("03_wrong_method")
	await m.wait(4.2)
	await press("method_" + right)
	await m.wait(2.2)
	match fault:
		"pcb":
			await _x_donor()
			await do_screws()
			await _x_rom()
			await do_mount()
			await _x_link()
			await do_copy()
		"heads":
			await _x_donor()
			await _x_prep()
			await do_lid()
			await _x_comb()
			await do_heads()
			await _x_link()
			await do_copy()
		"stick":
			await _x_prep()
			await do_lid()
			await _x_unstick()
			await do_close()
			await _x_link()
			await do_copy()
		"bad":
			await _x_link()
			await do_order(false)
			await _x_pass1()
			await do_pass2(false)
		"deleted":
			await _x_block()
			await _x_link()
			await do_scan()
			await _x_restore()
	await do_puzzle(false)
	await do_give(false)
	_check(mg._mistakes >= 3, "the mistake run collected at least three mistakes (%d)" % mg._mistakes)
	await do_result(false, 0)
	await _close_overlays()


func _x_donor() -> void:
	await wait_stage("donor")
	await m.wait(0.3)
	for k in mg._donors.size():
		if not mg._donors[k].ok:
			var before: int = mg._mistakes
			await tap(mg._donor_rect(k).get_center())
			_expect_mistake(before, "wrong donor")
			await _shot("04_wrong_donor")
			break
	await do_donor()


func _x_rom() -> void:
	await wait_stage("rom")
	await m.wait(0.3)
	var home: Vector2 = mg._rom_home()
	var foot: Vector2 = mg._rom_foot()
	# pulling a cold chip tears the pads off
	var before: int = mg._mistakes
	await down(home)
	await m.wait(0.3)
	await move(home, home + Vector2(0, 120), 6)
	await up(home + Vector2(0, 120))
	_expect_mistake(before, "pulling a cold chip")
	_check(mg._rom_phase == "move", "torn chip can still be moved")
	await _shot("06_wrong_cold_pull")
	# wrong key orientation on the footprint
	var guard := 0
	while mg._chip_rot == 0 and guard < 5:
		await press("rotate")
		guard += 1
	before = mg._mistakes
	await drag(mg._chip, foot + Vector2(0, 40), 10)
	_expect_mistake(before, "wrong chip orientation")
	await _shot("06_wrong_key")
	# tap on the chip also turns it
	var rot: int = mg._chip_rot
	await tap(mg._chip)
	_check(mg._chip_rot == (rot + 1) % 4, "tapping the chip turns it (%d -> %d)" % [rot, mg._chip_rot])
	guard = 0
	while mg._chip_rot != 0 and guard < 5:
		await tap(mg._chip)
		guard += 1
	await drag(mg._chip, foot + Vector2(0, 40), 10)
	_check(mg._rom_phase == "solder", "placed after turning (%s)" % mg._rom_phase)
	# too short: cold joint, no mistake
	before = mg._mistakes
	await down(foot)
	await m.wait(0.7)
	await up(foot)
	_check(mg._mistakes == before and mg._rom_phase == "solder" and mg._busy <= 0.0, "a cold joint just asks to try again")
	# too long: overheating costs data and cools the chip down
	await m.wait(3.0)
	before = mg._mistakes
	await down(foot)
	var t := 0.0
	while mg._mistakes == before and t < 8.0:
		await m.wait(0.1)
		t += 0.1
	await up(foot)
	_expect_mistake(before, "overheating the ROM")
	await _shot("06_wrong_overheat")
	await m.wait(2.5)
	await down(foot)
	await _wait_temp(230.0)
	await up(foot)
	_check(mg._busy > 0.0, "soldered in the end")


func _x_prep() -> void:
	await wait_stage("prep")
	await m.wait(0.3)
	var before: int = mg._mistakes
	await tap(mg.BOX_DRIVE.get_center())
	_expect_mistake(before, "opening without gloves")
	await _shot("04_wrong_gloves")
	for k in 2:
		await drag(mg.GLOVE_HOME[k], mg.HANDS[k] + Vector2(0, 30))
	before = mg._mistakes
	await tap(mg.BOX_DRIVE.get_center())
	_expect_mistake(before, "opening in dusty air")
	await _shot("04_wrong_dust")
	await tap(mg.SWITCH)
	await m.wait(5.5)
	await tap(mg.BOX_DRIVE.get_center())
	_check(mg._busy > 0.0, "opened after the air cleared")


func _x_comb() -> void:
	await wait_stage("comb")
	await m.wait(0.3)
	var before: int = mg._mistakes
	await drag(mg.PIVOT, mg.PIVOT + Vector2(0, 200), 8)
	_expect_mistake(before, "pulling the heads without the comb")
	await _shot("06_wrong_nocomb")
	before = mg._mistakes
	await tap(mg.PC_C + Vector2(-140, -40))
	_expect_mistake(before, "touching the platter")
	await _shot("06_wrong_touch")
	await do_comb()


func _x_unstick() -> void:
	await wait_stage("unstick")
	await m.wait(0.3)
	var before: int = mg._mistakes
	var tip: Vector2 = mg._tip(mg.STUCK_A)
	await drag(tip, tip + Vector2(60, -60), 6)
	_expect_mistake(before, "dragging stuck heads")
	await _shot("06_wrong_scratch")
	before = mg._mistakes
	await tap(mg.PC_C + Vector2(-150, 0))
	_expect_mistake(before, "fingerprint on the platter")
	await do_unstick()


func _x_link() -> void:
	await wait_stage("link")
	await m.wait(0.3)
	var before: int = mg._mistakes
	await drag(mg.BOX_SPARE.get_center(), mg.BOX_PAT.get_center())
	_expect_mistake(before, "writing onto the patient")
	await _shot("08_wrong_write")
	await m.wait(0.4)
	await do_link()


func _x_pass1() -> void:
	# hesitating on bad areas burns drive health until it dies; imaging then ends early
	await wait_stage("pass1")
	await m.wait(0.5)
	var t := 0.0
	while mg._stage == "pass1" and t < 40.0:
		await m.wait(0.25)
		t += 0.25
		if mg._stuck >= 0 and mg._health < 20.0:
			break
	await _shot("09_wrong_dying")
	while mg._stage == "pass1" and t < 60.0:
		await m.wait(0.25)
		t += 0.25
	_check(mg._dead, "waiting on a bad area kills the drive")


func _x_block() -> void:
	await wait_stage("block")
	await m.wait(0.3)
	var before: int = mg._mistakes
	await press("direct")
	_expect_mistake(before, "plugging the drive in directly")
	await _shot("04_wrong_direct")
	await m.wait(0.5)
	await do_block()


func _x_restore() -> void:
	await wait_stage("restore")
	await m.wait(0.3)
	var before: int = mg._mistakes
	await press("restore_same")
	_expect_mistake(before, "saving to the same disk")
	await _shot("07_wrong_same")
	await do_restore()


## Leaving through the X button must answer done(false) once, record nothing and never crash.
func _quit_run() -> void:
	label = "quit"
	print("--- quit run")
	for stage_count in [0, 1, 3]:
		await _open("pcb", 99)
		if stage_count >= 1:
			await press("take")
			await wait_stage("diag")
		if stage_count >= 3:
			await down(mg.DRIVE_DIAG.get_center())
			await m.wait(0.4)
		var before: int = mg.get_meta("progress_before")
		var res := results
		await press("close")
		await m.wait(0.5)
		_check(res.size() == 1 and res[0] == false, "close emits done(false) exactly once (%s)" % [res])
		_check(Progress.value("data_recovery_done") == before, "closing records nothing")
		await _close_overlays()


## Opened with no setup at all, the case is random; several seeds must all start and reach diagnosis.
func _random_runs() -> void:
	label = "random"
	print("--- random runs")
	var seen := {}
	for i in 12:
		await _open("", i * 7 + 1)
		seen[mg.fault] = true
		_check(mg.FLOW.has(mg.fault), "a fault was chosen")
		_check(mg._wanted.size() == 2 and mg._photos.size() == 12, "case data built")
		await press("take")
		await wait_stage("diag")
		await _close_overlays()
	_check(seen.size() >= 3, "seeds give different faults: %s" % [seen.keys()])
	await _open("", 0)
	_check(mg.FLOW.has(mg.fault), "unseeded open works")
	await _close_overlays()
