extends RefCounted
## City map: layouts and routes of all cities, traffic without collisions, pin -> card -> Drive -> page with real
## touches, skip, back home, train trip.  godot --path . --fixed-fps 60 -- --test=res://tests/city_test.gd --lang=ru --out=DIR

const Layout := preload("res://scripts/city/city_layout.gd")
const Traffic := preload("res://scripts/city/city_traffic.gd")
var m: Control
var fails := 0
var arrivals := 0


func check(ok: bool, what: String) -> void:
	print("ok: " if ok else "FAIL: ", what)
	if not ok:
		fails += 1


func run(main: Control) -> void:
	m = main
	for id in Layout.PLANS:
		_logic(str(id))
	await m.wait(0.5)
	m.new_game(false)
	Game.level = 8
	Game.money = 3000
	Game.minute = 660
	Game.clock_speed = 0.0
	var seen := 0
	for pid in Data.PLACES:
		for id in Layout.PLANS:
			seen += 1 if (Layout.PLANS[id].places as Dictionary).has(pid) and str(Data.PLACES[pid].city) == str(id) else 0
	check(seen == Data.PLACES.size(), "every place is on the map of its city")
	Game.place_changed.connect(func(): arrivals += 1)
	m.open_panel("map")
	await m.wait(0.8)
	var view: Control = m.current_panel.city
	await m.shot("city_day")
	Game.minute = 1290
	for id in ["c1", "c2", "c3"]:
		view.show_city(id)
		await m.wait(0.6)
		await m.shot("city_night_" + id)
	Game.minute = 660
	view.show_city("c1")
	await m.wait(0.4)
	# drag moves the camera and opens nothing
	view.zoom = 1.0
	await m.wait(0.1)
	var before: Vector2 = view.cam
	await drag(Vector2(500, 700), Vector2(300, 600))
	check(view.cam.distance_to(before) > 60.0 and view.card == null, "drag moves the map")
	view.show_city("c2")
	view.show_city("c1")
	await m.wait(0.3)
	await tap("go_radio")
	await m.wait(1.0)
	check(view.card != null, "the pin opens a card")
	await m.shot("city_card")
	await tap("go_radio")
	await m.wait(1.4)
	check(view.driving() and Game.place == "home", "the van is on its way")
	await m.shot("city_drive")
	await m.wait(4.5)
	check(Game.place == "radio" and arrivals == 1 and not view.visible, "arrived once, the page is open")
	await m.shot("city_page")
	m.back()
	await m.wait(0.5)
	check(Game.place == "home" and view.visible, "back home on the map")
	view.drive("port_market")
	for k in 40:
		await m.wait(0.1)
		if view._scene != null:
			break
	await m.wait(0.9)
	check(view._scene != null, "the train scene plays")
	await m.shot("city_train")
	arrivals = 0
	await click(view.get_global_rect().get_center())
	await m.wait(0.4)
	check(Game.place == "port_market" and arrivals == 1, "a tap skips the trip")
	m.back()
	await m.wait(0.4)
	await tap("map_list")
	await m.wait(0.4)
	check(m.current_panel.scroller.visible, "list of places")
	await m.shot("city_list")
	m.close_panel()
	print("CITY TEST: ", "PASS" if fails == 0 else "%d FAILURES" % fails)


func _logic(id: String) -> void:
	var l := Layout.new(id)
	for a in l.places:
		for b in l.places:
			if a != b:
				var r := l.route(str(a), str(b))
				var jump := 0.0
				for i in range(1, r.size()):
					var d := r[i] - r[i - 1]
					jump = maxf(jump, minf(absf(d.x), absf(d.y)))
				if r[0] != l.places[a].door or r[r.size() - 1] != l.places[b].door or jump > 90.0:
					check(false, "%s: route %s - %s" % [id, a, b])
	var t := Traffic.new()
	t.setup(l)
	var start := {}
	for c in t.cars:
		start[c] = [c.lane, 0]
	var hits := 0
	for k in 60 * 90:
		t.step(1.0 / 60.0)
		if k % 10 == 0:
			for i in t.cars.size():
				if t.cars[i].lane != start[t.cars[i]][0]:
					start[t.cars[i]] = [t.cars[i].lane, start[t.cars[i]][1] + 1]
				for j in i:
					if t.cars[i].pos.distance_to(t.cars[j].pos) < 13.0:
						hits += 1
	var stuck := 0
	for c in start:
		stuck += 1 if start[c][1] < 2 else 0
	check(hits == 0, "%s: cars do not overlap (%d)" % [id, hits])
	check(stuck == 0, "%s: traffic flows (%d stuck)" % [id, stuck])
	for n in [t.lamps, t.beams]:
		n.free()
	t.free()


func tap(group: String) -> void:
	for n in m.get_tree().get_nodes_in_group("tut:" + group):
		var c := n as Control
		if c != null and c.is_visible_in_tree() and not c.is_queued_for_deletion():
			await click(c.get_global_rect().get_center())
			return
	check(false, "no tap target " + group)


func button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	m.get_viewport().push_input(e)
	await m.get_tree().process_frame


func click(pos: Vector2) -> void:
	await button(pos, true)
	await button(pos, false)


func drag(from: Vector2, to: Vector2) -> void:
	await button(from, true)
	for k in 10:
		var e := InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.position = from.lerp(to, (k + 1) / 10.0)
		e.global_position = e.position
		e.relative = (to - from) / 10.0
		m.get_viewport().push_input(e)
		await m.get_tree().process_frame
	await button(to, false)
