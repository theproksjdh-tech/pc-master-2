extends RefCounted
## Screenshots of the 3D gallery and of the viewer on several models, plus touch checks.
## Run: godot --path lab --resolution 720x1280 --fixed-fps 60 -- --test=res://tests/models_test.gd \
##      --lang=ru --out=/tmp/x      (optional: --models=id,id  to choose the models to photograph)

const PICK := ["microscope", "hotair", "radiator", "laptop", "hdd_open"]


func run(m) -> void:
	var pick: Array = PICK
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--models="):
			pick = Array(a.substr(9).split(",", false))
	var holder := [null]
	m.open_feature("models")
	await m.wait(0.8)
	var screen: Control = m.overlay.get_child(0).get_child(1)
	holder[0] = screen
	_check(screen.get_script().resource_path == "res://scripts/screens/models.gd", "screen opened")
	await m.shot("gallery")
	var items: Array = screen._items
	_check(not items.is_empty(), "items loaded (%d)" % items.size())
	for it in items:
		_check(ResourceLoader.exists(str(it.glb)), "glb " + str(it.id))
		_check(ResourceLoader.exists(str(it.thumb)), "thumb " + str(it.id))

	# scroll to the end of the grid
	screen._scroll.scroll_vertical = 100000
	await m.wait(0.5)
	await m.shot("gallery_bottom")
	screen._scroll.scroll_vertical = 0

	# a tap on the first card opens the viewer (that is how a finger arrives)
	var first: Control = screen._grid.get_child(0)
	var at := first.get_global_rect().get_center()
	_tap(screen, at)
	await m.wait(0.5)
	_check(screen._view != null, "tap opens the viewer")
	if screen._view:
		await m.shot("viewer_first")
		screen.close_viewer()
		await m.wait(0.2)

	var ids: Array = []
	for it in items:
		ids.append(str(it.id))
	for id in pick:
		var i := ids.find(str(id))
		if i < 0:
			continue
		screen.open_viewer(i)
		await m.wait(1.0)
		await m.shot("view_" + str(id))
		screen.close_viewer()
		await m.wait(0.2)

	# drag to rotate, buttons to zoom, step to the next one
	screen.open_viewer(0)
	await m.wait(0.3)
	var yaw0: float = screen._yaw
	_drag(screen, screen._stage, Vector2(360, 640), Vector2(160, 30))
	await m.wait(0.1)
	_check(absf(screen._yaw - yaw0) > 0.5, "drag rotates")
	screen.zoom_by(0.7)
	await m.wait(0.4)
	await m.shot("viewer_dragged_zoomed")
	var z: float = screen._zoom
	_check(z < 0.8, "zoom in works")
	screen.reset_view()
	_check(is_equal_approx(screen._zoom, 1.0), "reset view")
	_pinch(screen, screen._stage)
	_check(screen._zoom < 0.99, "pinch zooms in (%.2f)" % screen._zoom)
	screen.step(1)
	await m.wait(0.4)
	await m.shot("viewer_next")
	screen.close_viewer()
	await m.wait(0.2)

	# category chips
	screen.set_category("cooling")
	await m.wait(0.4)
	await m.shot("gallery_cooling")
	screen.set_category("all")
	await m.wait(0.2)

	# the back button closes the screen
	var closed := [false]
	screen.done.connect(func(_r): closed[0] = true)
	screen._close()
	await m.wait(0.3)
	_check(closed[0], "back closes the screen")
	print("MODELS_TEST_DONE")


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)


func _tap(screen: Control, at: Vector2) -> void:
	_mouse(at, true)
	_mouse(at, false)


func _mouse(at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _drag(screen: Control, stage: Control, from: Vector2, delta: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from
	stage.gui_input.emit(down)
	for i in 8:
		var mv := InputEventMouseMotion.new()
		mv.position = from + delta * (i + 1) / 8.0
		mv.relative = delta / 8.0
		stage.gui_input.emit(mv)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = from + delta
	stage.gui_input.emit(up)


func _pinch(screen: Control, stage: Control) -> void:
	for i in 2:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = true
		t.position = Vector2(260 + i * 200, 640)
		stage.gui_input.emit(t)
	var d := InputEventScreenDrag.new()
	d.index = 1
	d.position = Vector2(560, 640)
	stage.gui_input.emit(d)
	for i in 2:
		var t := InputEventScreenTouch.new()
		t.index = i
		t.pressed = false
		t.position = Vector2(260 + i * 300, 640)
		stage.gui_input.emit(t)
