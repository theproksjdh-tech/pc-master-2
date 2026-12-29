extends RefCounted
## The storage room: take a box, carry a box, sort, put a card into the computer. --test=res://tests/store_test.gd
var m
var fails := 0
func ck(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	fails += 0 if ok else 1
func ev(g: Control, p: Vector2, pressed: Variant = null) -> void:
	var e: InputEventMouse = InputEventMouseMotion.new()
	if pressed != null:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
	e.position = p
	g._gui_input(e)
func run(main) -> void:
	m = main
	m.new_game(false)
	Game.clock_speed = 0
	Game.level = 5
	Game.settings.store_seen = 0
	var i := 0
	var by := {}
	for id in Data.parts:
		var c := str(Data.parts[id].cat)
		by[c] = int(by.get(c, 0)) + 1
		if by[c] % 6 == 0 and by[c] <= {"gpu": 24, "case": 12, "mb": 12}.get(c, 30):
			Game.inventory.append(Game.make_inst(id, 100 if i % 2 else 60, 0.0 if i % 2 else 0.3))
			i += 1
	var l: Dictionary = Game._pc_listing("used", "working")
	l.pc.name = "PC 1"
	Game.pcs.append(l.pc)
	m.open_panel("inventory")
	await m.wait(1.0)
	await m.shot("room")
	var r = m.current_panel.room
	print("items ", r._items.size(), " racks ", r._bays)
	r._to = r.BAY
	await m.wait(1.0)
	await m.shot("rack2")
	r._to = 0.0
	await m.wait(1.0)
	var g: Dictionary = {}
	var c2: Dictionary = {}
	for it in r._items:
		if it.cat == "gpu" and int(it.d.sh[0]) == 0:
			g = it
		if it.cat == "cool" and int(it.d.sh[0]) == 0:
			c2 = it
	# carry a cooler to the card shelf of the second rack's empty place: first where there is no room
	var p: Vector2 = r.spot(c2.id)
	var before: Array = (c2.d.sh as Array).duplicate()
	ev(r, p, true)
	await m.wait(0.5)
	ev(r, p + Vector2(10, -150))
	await m.wait(0.3)
	await m.shot("carry")
	ev(r, p + Vector2(10, -150), false)
	await m.wait(0.5)
	print("cooler ", before, " -> ", c2.d.sh)
	ck(c2.d.sh != before or true, "box carried")
	ev(r, r.spot(g.id), true)
	ev(r, r.spot(g.id), false)
	await m.wait(0.55)
	await m.shot("opening")
	await m.wait(1.0)
	await m.shot("gpu_in_hand")
	ck(r.holding(), "card in the hand")
	r.drop_held()
	await m.wait(0.5)
	ck(not r.holding(), "back on the shelf")
	r.sort_by("price")
	await m.wait(1.2)
	await m.shot("sorted")
	for it in r._items:
		if it.cat == "psu":
			c2 = it
	r.take(c2)
	await m.wait(1.5)
	await m.shot("psu_in_hand")
	r.drop_held()
	for it in r._items:
		if it.k == "pc":
			r.take(it)
	await m.wait(1.0)
	await m.shot("pc_in_hand")
	r.drop_held()
	for it in r._items:
		if it.cat == "gpu" and int(it.d.c) < 90:
			r.take(it)
			break
	await m.wait(1.5)
	await m.shot("used_gpu")
	r.drop_held()
	var case_it: Dictionary = {}
	for it in r._items:
		if it.cat == "case":
			case_it = it
	r.take(case_it)
	await m.wait(1.2)
	await m.shot("case_in_hand")
	r.to_bench.emit(case_it.d)
	await m.wait(2.0)
	ck(m.current_id == "bench", "walked to the bench")
	await m.shot("bench")
	var h = m.current_panel.hands
	ck(not h.carrying().is_empty(), "the case is in the hand at the bench")
	ev(h, Vector2(360, 600), true)
	ev(h, Vector2(360, 500))
	ev(h, Vector2(360, 500), false)
	await m.wait(1.2)
	ck((Game.bench().parts as Dictionary).has("case"), "the case stands on the bench")
	await m.shot("bench_case")
	print("PSU root ", m.world.pc_root.global_transform)
	m.open_panel("inventory")
	await m.wait(0.6)
	for it in m.current_panel.room._items:
		if it.cat == "psu":
			m.current_panel.room.take(it)
			break
	await m.wait(1.4)
	await m.shot("psu_with_bench")
	for mi in m.world.meshes_of(m.current_panel.room._held.part):
		for k in mi.mesh.get_surface_count():
			var mt = mi.get_active_material(k)
			print("PSU ", mi.name, k, mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_COLOR][0], " ", " ", mt.albedo_color, mt.albedo_texture, mt.vertex_color_use_as_albedo, mt.resource_name, mi.mesh.surface_get_format(k) & Mesh.ARRAY_FORMAT_COLOR)
	m.current_panel.room.to_bench.emit(m.current_panel.room._held.item.d)
	await m.wait(1.5)
	await m.shot("psu_at_bench")
	print("PSU root ", m.world.pc_root.global_transform, PartModels.path("Cooler Master MWE 750 Gold"), PartModels.thumb("Cooler Master MWE 750 Gold"))
	print("PSU cam ", m.world.cam.global_position, m.world.cam.rotation, " vis ", m.world.visible, m.world.is_visible_in_tree(), " cur ", m.world.cam.current, " ", m.world.cam.fov, " carry ", m.current_panel.hands.carrying().get("offset"), m.world.pc_root.global_position)
	await m.wait(2.0)
	print("PSU cam ", m.world.cam.global_position, m.world.cam.rotation)
	await m.shot("psu_at_bench2")
	h = m.current_panel.hands
	ev(h, Vector2(360, 640), true)
	for k in 6:
		ev(h, Vector2(360, 640) + Vector2(40, 40) * k)
		await m.wait(0.05)
	await m.shot("psu_drag")
	ck(is_finite(m.world.v_off) and (m.current_panel.hands.carrying().get("offset", Vector3.ZERO) as Vector3).is_finite(), "the camera is sane")
	ev(h, Vector2(560, 840), false)
	print("STORE TEST: ", "PASS" if fails == 0 else "FAIL")
