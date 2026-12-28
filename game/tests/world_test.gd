extends RefCounted
## Plays the 3D workshop flows with synthesized touch input (through _gui_input) on the real Data/Game:
## two full builds, cables, cleaning, removal, a repaste, the mistake paths and a failed job.
## godot --path . --resolution 720x1280 --fixed-fps 60 -- --test=res://tests/world_test.gd --out=DIR
## [--only=a,b]  runs only those sections (buildA, clean, remove, buildB, fail, repaste, hook).

const Flow := preload("res://scripts/flow.gd")

const SCREWS := [Vector3(-0.037, 0.037, 0.03), Vector3(0.037, -0.037, 0.03), Vector3(0.037, 0.037, 0.03), Vector3(-0.037, -0.037, 0.03)]

var main
var world
var fails: Array = []
var _name := ""
var _shot_keys := {}
var _made := {}          # deliberate mistakes done in the current flow, by step type
var _quiet := false      # no deliberate mistakes


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails.append(_name + ": " + msg)
		print("FAIL ", _name, ": ", msg)


func frames(n := 1) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await main.get_tree().process_frame


func shot(key: String) -> void:
	if _shot_keys.has(key):
		return
	_shot_keys[key] = true
	await main.shot(key)
	RenderingServer.render_loop_enabled = false


func _ev(pressed: bool, p: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = p
	return e


func press(c: Control, p: Vector2) -> void:
	c._gui_input(_ev(true, p))


func release(c: Control, p: Vector2) -> void:
	c._gui_input(_ev(false, p))


func move(c: Control, p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	c._gui_input(e)


func tap(c: Control, p: Vector2) -> void:
	press(c, p)
	await frames(2)
	release(c, p)
	await frames(2)


func drag(c: Control, a: Vector2, b: Vector2, n := 14) -> void:
	press(c, a)
	for i in n:
		move(c, a.lerp(b, (i + 1) / float(n)))
		await frames(1)
	release(c, b)
	await frames(2)


func on_screen(c: Control, p: Vector2, what: String) -> void:
	check(p.x > 12 and p.x < c.size.x - 12 and p.y > 170 and p.y < c.size.y - 112, "%s off screen at %s" % [what, str(p.round())])


func button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text and not b.is_queued_for_deletion():
			return b
	return null


func settle() -> void:
	world.settle()
	await frames(2)
	world.settle()


# ---------------------------------------------------------------- the player

## Starts a job the way the shell does and returns it.
func start(kind: String, pc: Dictionary, inst := {}, cat := "") -> Control:
	main.start_flow(kind, pc, inst, cat)
	return Flow.active(main)

## Plays one flow to its end; returns what done() said.
func play(kind: String, pc: Dictionary, inst := {}, cat := "") -> Variant:
	_made.clear()
	var label := kind + ("_" + cat if cat != "" else "")
	if not inst.is_empty():
		label = kind + "_" + str(Data.parts[inst.id].cat)
	_name = label
	print("== ", label, " ", inst.get("id", ""))
	var flow: Control = start(kind, pc, inst, cat)
	check(flow != null, "flow started")
	if flow == null:
		return null
	var result := [null]
	flow.done.connect(func(ok): result[0] = ok)
	await frames(4)
	var guard := 0
	var last_key := ""
	var same := 0
	while result[0] == null and is_instance_valid(flow) and guard < 400:
		guard += 1
		if flow._finished:
			await frames(10)
			continue
		if flow._sub != null:
			await drive_cpu3d(flow, flow._sub, label)
			continue
		if flow._wait >= 0.0 or flow._s.is_empty():
			await frames(6)
			continue
		await settle()
		var s: Dictionary = flow._s
		var key := "%s_%02d_%s" % [label, flow._si, s.type]
		same = same + 1 if key == last_key else 0
		last_key = key
		if same > 30:
			check(false, "stuck on step " + key + " (" + str(s.get("text", "")) + ")")
			await shot(key + "_stuck")
			flow.cancel()
			break
		if same == 0:
			await shot(key)
		match str(s.type):
			"tap": await drive_tap(flow, s)
			"hold": await drive_hold(flow, s)
			"twist": await drive_twist(flow, s)
			"swipe": await drive_swipe(flow, s)
			"drag": await drive_drag(flow, s)
			"plug": await drive_plug(flow, s)
			"choose": await drive_choose(flow, s)
			"front": await drive_front(flow, s)
			"dust": await drive_dust(flow, s)
			_: await frames(6)
	await frames(6)
	return result[0]


func _mistake_due(type: String) -> bool:
	if _quiet or _made.has(type) or _made.size() >= 2:
		return false
	_made[type] = true
	return true


func drive_tap(flow: Control, s: Dictionary) -> void:
	var tg: Array = s.targets
	if str(s.text) == "FL_RAM_SLOTS":
		if _mistake_due("ram"):
			var before: int = flow._mistakes
			await tap(flow, flow._sp(tg[0].p))
			await tap(flow, flow._sp(tg[1].p))
			check(flow._mistakes == before + 1, "one-channel choice should be a mistake")
			return
		for k in [1, 3]:
			on_screen(flow, flow._sp(tg[k].p), "ram slot")
			await tap(flow, flow._sp(tg[k].p))
		return
	if str(s.text) == "FL_RAM_SLOT1":
		await tap(flow, flow._sp(tg[1].p))
		return
	for k in tg.size():
		if not tg[k].get("ok", true) and _mistake_due("tap"):
			var before: int = flow._mistakes
			await tap(flow, flow._sp(tg[k].p))
			check(flow._mistakes == before + 1, "wrong tap should count")
			return
	for k in tg.size():
		if flow._s != s:
			return
		if tg[k].get("done", false) or not tg[k].get("ok", true):
			continue
		var p: Vector2 = flow._sp(tg[k].p)
		on_screen(flow, p, "tap target")
		await tap(flow, p)
		check(tg[k].get("done", false), "tap target %d done" % k)


func drive_hold(flow: Control, s: Dictionary) -> void:
	var tg: Array = s.targets
	var order := range(tg.size())
	for k in order:
		if tg[k].get("done", false):
			continue
		var p: Vector2 = flow._sp(tg[k].p)
		on_screen(flow, p, "screw")
		if s.get("torque", false) and _mistake_due("torque"):
			var before: int = flow._mistakes
			press(flow, p)
			for i in 200:
				await frames(1)
				if flow._mistakes > before:
					break
			release(flow, p)
			check(flow._mistakes == before + 1, "overtightening should count")
			check(not tg[k].get("done", false), "overtightened screw not done")
			return
		press(flow, p)
		for i in 300:
			await frames(1)
			if s.get("torque", false) and float(tg[k].get("v", 0.0)) >= 0.78:
				break
			if i == 20:
				await shot(_name + "_hold_mid")
			if tg[k].get("done", false) or flow._s != s:
				break
		release(flow, p)
		await frames(2)
		check(tg[k].get("done", false), "screw %d done (v=%.2f)" % [k, float(tg[k].get("v", 0.0))])
		return


func drive_twist(flow: Control, s: Dictionary) -> void:
	var tg: Array = s.targets
	for k in tg.size():
		if tg[k].get("done", false):
			continue
		var c: Vector2 = flow._sp(tg[k].p)
		on_screen(flow, c, "thumbscrew")
		press(flow, c + Vector2(60, 0))
		for i in 90:
			move(flow, c + Vector2(cos(i * 0.25), sin(i * 0.25)) * 60.0)
			await frames(1)
			if i == 8:
				await shot(_name + "_twist_mid")
			if tg[k].get("done", false):
				break
		release(flow, c)
		await frames(2)
		check(tg[k].get("done", false), "thumbscrew %d" % k)
		return


func drive_swipe(flow: Control, s: Dictionary) -> void:
	var a: Vector2 = flow._sp(s.p)
	var b: Vector2 = flow._sp(s.to)
	var dir := (b - a).normalized()
	var ln: float = s.get("len", 130.0)
	on_screen(flow, a, "swipe start " + str(s.text))
	press(flow, a)
	for i in 10:
		move(flow, a + dir * ln * (i + 1) / 10.0)
		await frames(1)
	release(flow, a + dir * ln)
	await frames(4)
	check(float(s.v) >= 1.0 or flow._s != s, "swipe " + str(s.text) + " completed (v=%.2f)" % float(s.v))


func drive_drag(flow: Control, s: Dictionary) -> void:
	if s.has("rot") and int(s.rot) != 0:
		if _mistake_due("rot"):
			var before: int = flow._mistakes
			await _drag_to_goal(flow, s)
			check(flow._mistakes == before + 1, "wrong orientation should count")
			check((s.offset as Vector3).distance_to(s.start) < 0.001 or flow._s != s, "part goes back after a wrong drop")
			return
		var b := button(flow, main.tr("FL_ROTATE"))
		check(b != null, "rotate button")
		var n := 0
		while int(s.rot) != 0 and n < 4:
			b.pressed.emit()
			n += 1
			await frames(1)
		await shot(_name + "_turned_" + str(flow._si))
	await _drag_to_goal(flow, s)
	check(flow._s != s or flow._wait >= 0.0, "drop accepted " + str(s.text))


func _drag_to_goal(flow: Control, s: Dictionary) -> void:
	var from: Vector2 = flow._obj_screen()
	var goal: Vector2 = flow._drop_screen()
	on_screen(flow, from, "drag object " + str(s.text))
	press(flow, from)
	for i in 14:
		move(flow, from.lerp(goal + Vector2(0, 55), (i + 1) / 14.0))
		await frames(1)
		if i == 8:
			await shot(_name + "_drag_mid_" + str(flow._si))
	release(flow, goal + Vector2(0, 55))
	await frames(3)


func drive_plug(flow: Control, s: Dictionary) -> void:
	var at: Vector2 = flow._sp(s.p)
	on_screen(flow, at, "socket for " + str(s.kind))
	if s.phase == "pick":
		if _mistake_due("plug"):
			var before: int = flow._mistakes
			for k in s.tray.size():
				if s.tray[k] != s.kind:
					await drag(flow, flow._tray_rect(k).get_center(), at)
					break
			check(flow._mistakes == before + 1, "wrong connector should count")
			return
		var k: int = (s.tray as Array).find(s.kind)
		await drag(flow, flow._tray_rect(k).get_center(), at)
		check(s.phase == "push", "connector seated on " + str(s.kind))
		return
	if s.kind == "12v" and _mistake_due("12v"):
		var before2: int = flow._mistakes
		press(flow, at)
		await frames(30)
		release(flow, at)
		check(flow._mistakes == before2 + 1, "half-seated 12V-2x6 should count")
		return
	press(flow, at)
	for i in 200:
		await frames(1)
		if i == 20:
			await shot(_name + "_push_" + str(flow._si))
		if float(s.push) >= 1.0:
			break
	release(flow, at)
	await frames(2)
	check(float(s.push) >= 1.0, "plug pushed home " + str(s.kind))


func drive_choose(flow: Control, s: Dictionary) -> void:
	var opts: Array = s.options
	if _mistake_due("choose"):
		var b := button(flow, main.tr(opts[1].text))
		b.pressed.emit()
		await frames(2)
		check(flow._s == s, "soft warning keeps the step")
		return
	var good := button(flow, main.tr(opts[0].text))
	check(good != null, "choose button")
	good.pressed.emit()
	await frames(2)


func drive_front(flow: Control, s: Dictionary) -> void:
	var plugs: Array = s.plugs
	for k in plugs.size():
		if plugs[k].done:
			continue
		var id: String = plugs[k].id
		var other := "pwr" if id != "pwr" else "rst"
		var target_id := other if _mistake_due("front") else id
		var from: Vector2 = flow._front_plug_rect(k).get_center()
		var to: Vector2 = (flow._pin_pos(flow.FRONT_PINS[target_id][0]) + flow._pin_pos(flow.FRONT_PINS[target_id][1])) * 0.5 + Vector2(0, 67)
		await drag(flow, from, to)
		await shot(_name + "_front_mid")
		if target_id == id:
			check(plugs[k].done, "front plug " + id)
		else:
			check(not plugs[k].done, "wrong pins rejected")
		return
	await frames(6)


## Holds the fans, then sweeps the jet (and the brush) over whatever is still dusty, turning the view.
func drive_dust(flow: Control, s: Dictionary) -> void:
	await frames(12)
	await settle()
	await frames(14)
	check(not flow._samples.is_empty(), "dust samples found")
	print("   samples: ", flow._samples.keys().map(func(c): return "%s=%d" % [c, flow._samples[c].size()]))
	await shot(_name + "_dust_start")
	if not flow._fan_marks.is_empty() and _mistake_due("spin"):
		var before: int = flow._mistakes
		var at: Vector2 = flow._fan_marks[0].at - flow.NOZZLE
		press(flow, at)
		for i in 75:
			await frames(1)
			if i == 40:
				await shot(_name + "_spinning")
		release(flow, at)
		check(flow._mistakes == before + 1, "spinning a free fan should count (%d)" % flow._mistakes)
		await frames(10)
	var views := [Vector2(0.32, 0.22), Vector2(-0.55, 0.45), Vector2(0.85, 0.35), Vector2(0.0, 0.75)]
	var turn := 0
	var shots_left := 1
	var it := 0
	while flow._s == s and flow._wait < 0.0 and it < 500:
		if it % 45 == 0:
			var v: Vector2 = views[turn % views.size()]
			turn += 1
			world.look_from(v.x, v.y)
			await settle()
			await frames(14)
			for m in flow._fan_marks.duplicate():
				if not flow._held.has(m.rotor):
					await tap(flow, m.at)
					check(flow._held.has(m.rotor), "fan held")
			if turn == 2:
				await shot(_name + "_held")
			flow._set_tool("air" if turn % 3 != 0 else "brush")
		it += 1
		var target := Vector3.ZERO
		var found := false
		var keys: Array = flow._samples.keys()
		if flow._has_spot and it % 3 == 0:
			target = flow._spot
			found = true
		else:
			var start := randi() % maxi(1, keys.size())
			for j in keys.size():
				var pts: PackedVector3Array = flow._samples[keys[(start + j) % keys.size()]]
				var o := randi() % pts.size()
				for q in pts.size():
					var p: Vector3 = pts[(o + q) % pts.size()]
					if world.dust_at(p) > 0.25:
						target = p
						found = true
						break
				if found:
					break
		if not found:
			await frames(10)
			continue
		var sp: Vector2 = world.cam.unproject_position(target)
		var finger: Vector2 = sp - flow.NOZZLE
		if finger.y > flow.size.y - 115 or finger.x < 10 or finger.x > flow.size.x - 10 or sp.y < 180:
			continue
		if flow._fan_at(finger) != null:
			continue
		press(flow, finger)
		for i in 8:
			move(flow, finger + Vector2(cos(i), sin(i)) * (18.0 if flow._tool == "brush" else 8.0))
			await frames(1)
		if shots_left > 0 and it > 12:
			shots_left -= 1
			await shot(_name + "_spraying")
		release(flow, finger)
		await frames(1)
		if not flow._compressor and flow._heat > 0.75:
			await frames(60)
	print("   cleaned %.0f%% after %d passes, view %d" % [flow._clean * 100.0, it, turn])
	check(flow._s != s or flow._wait >= 0.0, "dust cleared (%.0f%%)" % (flow._clean * 100.0))


# ---------------------------------------------------------------- cpu3d (paste, removal, repaste)

func drive_cpu3d(flow: Control, c: Control, label: String) -> void:
	await frames(4)
	await settle()
	await frames(4)
	if flow._sub != c:
		return
	var st: String = c._stage()
	await shot("%s_cpu3d_%s" % [label, st])
	var sock: Vector2 = c._sp(world.SOCKET)
	match st:
		"unplug", "plug":
			await tap(c, c._sp(world.SPOTS.fan_hdr))
		"screws", "screws_in":
			for k in 4:
				var p: Vector2 = c._sp(world.SOCKET + SCREWS[k])
				on_screen(c, p, "cooler screw")
				press(c, p)
				for i in 120:
					await frames(1)
					if c._screw_done[k] or c._stage() != st:
						break
				release(c, p)
				if c._stage() != st:
					return
		"lift":
			press(c, sock + Vector2(130, 0))
			for i in 120:
				move(c, sock + Vector2(cos(i * 0.3), sin(i * 0.3)) * 130.0)
				await frames(1)
				if c._twist > 2.7:
					break
			release(c, sock)
			await frames(2)
			await drag(c, sock, sock + Vector2(0, -320))
			await frames(30)
		"wipe_cpu", "wipe_base":
			var centre: Vector2
			if st == "wipe_cpu":
				centre = c._sp(c._cpu_c)
			else:
				centre = c._sp(Vector3(world.SOCKET.x, world.SOCKET.y, world.SOCKET.z + 0.012 + 0.16))
			for tool in ["towel", "ipa", "towel", "ipa", "ipa"]:
				if c._stage() != st:
					break
				c._tool = tool
				press(c, centre)
				for row in 14:
					var y := -140.0 + row * 21.0
					for i in 8:
						move(c, centre + Vector2(-140.0 + (i if row % 2 == 0 else 7 - i) * 40.0, y))
						await frames(1)
					if c._stage() != st:
						break
				release(c, centre)
				await frames(12)
			if c._stage() == st:
				print("STUCK ", st, " dirt=", c._dirt_left(c._cpu_mask), " pick=", world.pick_all(centre, 9), " centre=", centre)
				await shot("stuck_" + st)
				c._advance()
			check(c._stage() != st, "wiped " + st)
		"paste":
			var lid: Vector2 = c._sp(c._cpu_c)
			on_screen(c, lid, "cpu lid")
			press(c, lid)
			for i in 200:
				await frames(1)
				if i == 30:
					await shot(label + "_cpu3d_pasting")
				if c._amount >= 0.62:
					break
			release(c, lid)
			var ok := button(c, main.tr("DONE"))
			check(ok != null, "paste done button")
			if ok:
				ok.pressed.emit()
			await frames(4)
			if c._verdict != null:
				await shot(label + "_cpu3d_verdict")
				var keep := button(c._verdict, main.tr("CPU_KEEP"))
				if keep:
					keep.pressed.emit()
			else:
				await frames(4)
		"mount":
			await drag(c, sock, sock + Vector2(0, 300))
			await frames(4)
			if c._verdict != null:
				var keep2 := button(c._verdict, main.tr("CPU_KEEP"))
				if keep2:
					keep2.pressed.emit()
		_:
			await frames(20)
	await frames(8)


# ---------------------------------------------------------------- scenarios

func inst(id: String, dirt := 0.0) -> Dictionary:
	var i: Dictionary = Game.make_inst(id, 90, dirt)
	Game.inventory.append(i)
	return i


func new_pc() -> Dictionary:
	var pc: Dictionary = Game.new_pc("test")
	Game.put_on_bench(pc)
	main.refresh_world()
	return pc


func install(pc: Dictionary, id: String, dirt := 0.0) -> void:
	var i := inst(id, dirt)
	var r = await play("install", pc, i)
	check(r == true, "done(true), got " + str(r))
	var cat: String = Data.parts[id].cat
	check(pc.parts.has(cat) and pc.parts[cat].u == i.u, "installed " + cat)
	await shot(_name + "_after")


func remove(pc: Dictionary, cat: String) -> void:
	var before: int = Game.inventory.size()
	var r = await play("remove", pc, {}, cat)
	check(r == true, "done(true), got " + str(r))
	check(not pc.parts.has(cat), "removed " + cat)
	check(Game.inventory.size() == before + 1, "part went to storage")


func section_buildA(pc: Dictionary) -> void:
	await install(pc, "NZXT H5 Flow")
	check(pc.flags.case.panel == false, "panel left open for the build")
	await install(pc, "MSI PRO B760-P WIFI DDR4")
	check(pc.flags.mb.screws == true, "board screwed")
	await install(pc, "Intel Core i5-12400F")
	await install(pc, "DeepCool GAMMAXX 400")
	check(pc.flags.cool.film == true, "film removed")
	check(pc.flags.cool.fan == true, "fan on CPU_FAN")
	check(pc.paste > 0.5, "paste applied: %.2f" % pc.paste)
	await install(pc, "Kingston FURY Beast 16GB DDR4-3200")
	check(pc.flags.ram.dual == true, "dual channel")
	await install(pc, "NVIDIA GeForce RTX 3070")
	check(pc.flags.gpu.screw == true, "card screwed")
	await install(pc, "Corsair RM850x")
	check(pc.flags.psu.atx and pc.flags.psu.eps, "board powered")
	check(pc.flags.gpu.power, "card powered")
	await install(pc, "Samsung 990 PRO 2TB")
	check(pc.flags.sto.cable, "nvme needs no cable")
	_name = "cables"
	var r = await play("cables", pc)
	check(r == true, "cables done, got " + str(r))
	check(pc.flags.sys.front == true, "front panel connected")
	check(float(pc.flags.sys.cables) >= 0.7, "cables tidy %.2f" % float(pc.flags.sys.cables))
	check(pc.flags.case.panel == true, "side panel closed")
	world.set_focus(true)
	await settle()
	await shot("buildA_closed")


func section_clean(pc: Dictionary) -> void:
	_name = "clean"
	for c in pc.parts:
		pc.parts[c].d = 0.75
	main.refresh_world()
	world.reset_dust_mask()
	world.set_focus(true)
	await settle()
	await shot("clean_before")
	var r = await play("clean", pc)
	check(r == true, "clean done, got " + str(r))
	for c in pc.parts:
		check(float(pc.parts[c].d) <= 0.061, "dust removed from " + c)
	check(pc.flags.case.panel == true, "panel closed again")
	world.set_focus(true)
	await settle()
	await shot("clean_after")


func section_remove(pc: Dictionary) -> void:
	_quiet = true
	await remove(pc, "gpu")
	await remove(pc, "sto")
	await remove(pc, "ram")
	await remove(pc, "cool")
	await remove(pc, "cpu")
	await remove(pc, "psu")
	await remove(pc, "mb")
	await remove(pc, "case")
	check(pc.parts.is_empty(), "bench empty")
	_quiet = false


func section_buildB(pc: Dictionary) -> void:
	await install(pc, "Cooler Master MasterBox Q300L")
	await install(pc, "ASUS PRIME B450M-A")
	await install(pc, "AMD Ryzen 5 5600")
	await install(pc, "AMD Wraith Stealth")
	check(pc.paste > 0.5, "stock paste")
	await install(pc, "Crucial 8GB DDR4-2400")
	await install(pc, "WD Blue 1TB")
	await install(pc, "Seasonic Focus GX-850")
	check(pc.flags.sto.cable, "sata connected")
	await install(pc, "NVIDIA GeForce RTX 4070 SUPER")
	check(pc.flags.gpu.power, "12v connected")
	_quiet = true
	await remove(pc, "sto")
	_quiet = false


func section_fail() -> void:
	_name = "fail"
	var pc := new_pc()
	_quiet = true
	await install(pc, "NZXT H5 Flow")
	_quiet = false
	var i := inst("MSI PRO B760-P WIFI DDR4")
	var cond: int = i.c
	var flow: Control = start("install", pc, i)
	var result := [null]
	flow.done.connect(func(ok): result[0] = ok)
	await frames(6)
	await settle()
	var wrong: Array = flow._s.targets.filter(func(t): return not t.get("ok", true))
	for k in 3:
		await tap(flow, flow._sp(wrong[0].p))
	await frames(6)
	await shot("fail_banner")
	await frames(120)
	check(result[0] == false, "three mistakes end with done(false): " + str(result[0]))
	check(not pc.parts.has("mb"), "failed part not installed")
	check(i.c < cond, "failed part damaged")
	# refusing a part that does not fit
	var j := inst("AMD Ryzen 5 5600")
	var r = await play("install", pc, j)
	check(r == false or r == null, "no board: the job does not start")


func section_repaste() -> void:
	_name = "repaste"
	var pc := new_pc()
	_quiet = true
	await install(pc, "NZXT H5 Flow")
	await install(pc, "MSI PRO B760-P WIFI DDR4")
	await install(pc, "Intel Core i5-12400F")
	await install(pc, "DeepCool GAMMAXX 400")
	pc.paste = 0.2
	var r = await play("repaste", pc)
	check(r == true, "repaste done, got " + str(r))
	check(pc.paste > 0.5, "fresh paste %.2f" % pc.paste)
	_quiet = false


## Finishes the running job through the overlay, like shell_test.finish_overlay does.
func finish_like_shell(kind: String, pc: Dictionary, inst := {}, cat := "") -> bool:
	main.start_flow(kind, pc, inst, cat)
	await frames(8)
	var o: Control = null
	for root in main.overlay.get_children():
		if root.is_queued_for_deletion():
			continue
		for c in root.get_children():
			if c is Control and not (c is ColorRect):
				o = c
	check(o != null and o.has_method("_finish"), "overlay child is the job")
	if o == null:
		return false
	var result := [null]
	o.done.connect(func(ok): result[0] = ok)
	o.call("_finish")
	await frames(100)
	check(Flow.active(main) == null, "job closed")
	return result[0] == true


func section_hook() -> void:
	_name = "hook"
	var pc := new_pc()
	var c := inst("NZXT H5 Flow")
	check(await finish_like_shell("install", pc, c), "install done")
	check(pc.parts.has("case"), "case installed")
	for id in ["MSI PRO B760-P WIFI DDR4", "NVIDIA GeForce RTX 3070"]:
		var i := inst(id, 0.7)
		Game.install(pc, i, {})
	pc.flags.case.panel = true
	pc.parts.case.d = 0.7
	main.refresh_world()
	check(await finish_like_shell("clean", pc), "clean done")
	check(Game.pc_dirt(pc) <= 0.12, "dust removed %.2f" % Game.pc_dirt(pc))
	check(pc.flags.case.panel == true, "panel closed again")
	check(await finish_like_shell("remove", pc, {}, "gpu"), "remove done")
	check(not pc.parts.has("gpu"), "gpu removed")


func run(m) -> void:
	main = m
	await main.get_tree().process_frame
	if main.has_method("new_game"):
		main.new_game(false)
	await frames(10)
	world = main.world
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var want := func(n: String) -> bool: return only == "" or n in only.split(",")
	var pc := {}
	if want.call("buildA"):
		pc = new_pc()
		await section_buildA(pc)
	if want.call("clean"):
		if pc.is_empty():
			pc = new_pc()
			_quiet = true
			for id in ["NZXT H5 Flow", "MSI PRO B760-P WIFI DDR4", "Intel Core i5-12400F", "DeepCool GAMMAXX 400", "NVIDIA GeForce RTX 3070", "Corsair RM850x"]:
				var i := inst(id)
				Game.install(pc, i, {"panel": true} if id == "NZXT H5 Flow" else {})
			_quiet = false
			main.refresh_world()
		await section_clean(pc)
	if want.call("remove"):
		if pc.is_empty():
			pc = new_pc()
			_quiet = true
			for id in ["NZXT H5 Flow", "MSI PRO B760-P WIFI DDR4", "Intel Core i5-12400F", "DeepCool GAMMAXX 400", "Kingston FURY Beast 16GB DDR4-3200", "NVIDIA GeForce RTX 3070", "Corsair RM850x"]:
				Game.install(pc, inst(id), BasePanel.done_flags(str(Data.parts[inst(id).id].cat)))
			_quiet = false
			main.refresh_world()
		await section_remove(pc)
	if want.call("buildB"):
		await section_buildB(new_pc())
	if want.call("fail"):
		await section_fail()
	if want.call("hook"):
		await section_hook()
	if want.call("repaste"):
		await section_repaste()
	print("RESULT: %d failures" % fails.size())
	for f in fails:
		print("  ", f)
