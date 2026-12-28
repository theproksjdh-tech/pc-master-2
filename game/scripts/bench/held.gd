extends Control
## A part in the hand, held up to the light: drag to turn it, pinch or wheel to bring it closer. What is wrong
## with it can be seen (dust, swollen caps, soot, bent pins, the seal), nothing is spelled out. Below: put it
## away, try it in the computer, test, repair, clean.
## done(what): "store", "fit", "repair".

signal done(what: String)

const Phys := preload("res://scripts/bench/phys.gd")
const Marks := preload("res://scripts/bench/marks.gd")
const Geo := preload("res://scripts/world_geo.gd")
const DUST := preload("res://shaders/dust.gdshader")

var main: Node
var world: Node3D
var inst: Dictionary = {}
var can_fit := false

var _cat := ""
var _view: SubViewport
var _pic: TextureRect
var _cam: Camera3D
var _node: Node3D
var _film: Node3D
var _dust: ShaderMaterial
var _centre := Vector3.ZERO
var _reach := 0.2
var _yaw := 0.5
var _pitch := 0.35
var _zoom := 1.0
var _down := false
var _moved := 0.0
var _touches := {}
var _pinch := 0.0
var _cleaning := false
var _clean_btn: Button
var _looked := 0.0
var _noticed := false
var _finished := false
var _sound := 0.0
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cat = str(Data.parts[inst.id].cat)
	var bg := ColorRect.new()
	bg.color = Color(UI.DARK, 0.86)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_build_view()
	var head := UI.vbox(2)
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 24
	head.offset_right = -24
	head.offset_top = 26
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)
	head.add_child(UI.label(UI.cat_name(_cat), 19, UI.MUTED, false, UI.font_bold))
	var t := UI.title(Data.short_name(str(inst.id)), 32)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(t)
	_hint = UI.label("", 19, UI.TEXT, true)
	head.add_child(_hint)
	if Phys.guide():
		_hint.text = tr("HD_HELD_HINT")
	_build_actions()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)


func _build_view() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.size = Vector2i(720, 860)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_pic = TextureRect.new()
	_pic.texture = _view.get_texture()
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pic.offset_top = 150
	_pic.offset_bottom = -270
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pic)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b9c6d0")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	for l in [[Vector3(-0.8, 0.6, 0), Color("fff0dc"), 1.0], [Vector3(-0.2, -2.2, 0), Color("a9c6ff"), 0.6], [Vector3(0.7, 2.6, 0), Color("cfe0ff"), 0.35]]:
		var d := DirectionalLight3D.new()
		d.rotation = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		_view.add_child(d)
	_cam = Camera3D.new()
	_cam.fov = 30
	_cam.near = 0.005
	_view.add_child(_cam)
	_cam.current = true
	_node = world.make_part(str(inst.id), _cat)
	world.style_part(_node, _cat, str(inst.id), inst)
	_view.add_child(_node)
	var panel := _node.find_child("PANEL", true, false) as Node3D
	if panel:
		panel.visible = true
	if _cat == "cool" and Phys.film_on(inst):
		_film = Node3D.new()
		_film.position = Vector3(Geo.SOCKET.x, Geo.SOCKET.y, Geo.SOCKET.z + 0.0085)
		_node.add_child(_film)
		Geo.box(_film, Vector3(0.042, 0.042, 0.0007), Vector3.ZERO, Geo.mat(Color(0.35, 0.65, 1.0, 0.55), 0.1, 0.3))
		Geo.box(_film, Vector3(0.012, 0.009, 0.0008), Vector3(-0.024, -0.022, 0), Geo.mat(Color("2f8cff"), 0.3))
		Geo.text3d(_film, "PEEL OFF", Vector3(0, 0, -0.0009), 0.006, Color.WHITE, Vector3(0, PI, 0))
	_set_dust()
	var box := AABB()
	var first := true
	for mi in world.meshes_of(_node):
		var b: AABB = _rel(mi) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_centre = box.get_center()
	_reach = maxf(0.03, box.size.length() * 0.5)
	_place()


func _rel(n: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != null and n != _view:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


func _set_dust() -> void:
	var d := float(inst.get("d", 0.0))
	if d <= 0.03:
		_dust = null
	else:
		if _dust == null:
			var img := Image.create(4, 4, false, Image.FORMAT_L8)
			img.fill(Color.WHITE)
			_dust = ShaderMaterial.new()
			_dust.shader = DUST
			_dust.set_shader_parameter("mask", ImageTexture.create_from_image(img))
			_dust.set_shader_parameter("noise_tex", world.get("_noise_tex"))
		_dust.set_shader_parameter("amount", clampf(d, 0.0, 1.0))
	for mi in world.meshes_of(_node):
		mi.material_overlay = _dust


func _build_actions() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	g.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	g.offset_left = 14
	g.offset_right = -14
	g.offset_bottom = -18
	g.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(g)
	var add := func(key: String, icon: String, cb: Callable, group: String, color := UI.CARD2) -> Button:
		var b := UI.button(tr(key), cb, color, 78, 21, icon)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 320
		b.clip_text = true
		b.add_to_group("tut:" + group)
		g.add_child(b)
		return b
	if can_fit:
		add.call("HD_TO_PC", "pc-case", func(): _end("fit"), "fit", UI.ACCENT)
	add.call("HD_STORE", "package-open", func(): _end("store"), "store")
	add.call("SH_TEST_PART", "activity", _test, "testpart")
	if not (Data.REPAIR_METHODS.get(_cat, []) as Array).is_empty():
		add.call("SH_REPAIR", "microscope", func(): _end("repair"), "repair")
	if float(inst.get("d", 0.0)) > 0.05:
		_clean_btn = add.call("HD_BRUSH_OFF", "brush", _toggle_clean, "brush")


func _test() -> void:
	Game.test_part(inst)           # the game says what the tester shows, or which tool is missing
	Sfx.play("pop")


func _toggle_clean() -> void:
	_cleaning = not _cleaning
	UI.color_button(_clean_btn, UI.ACCENT if _cleaning else UI.CARD2)


func _end(what: String) -> void:
	if _finished:
		return
	_finished = true
	done.emit(what)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_end("store")


func _place() -> void:
	var b := Basis.from_euler(Vector3(-_pitch, _yaw, 0.0), EULER_ORDER_YXZ)
	_cam.transform = Transform3D(b, _centre + b * Vector3(0, 0, _reach * 4.3 * _zoom))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_pinch = 0.0
	elif e is InputEventScreenDrag:
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var d: float = (pts[0] as Vector2).distance_to(pts[1])
			if _pinch > 0.0 and d > 10.0:
				_zoom = clampf(_zoom * _pinch / d, 0.28, 1.4)
			_pinch = d
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom = clampf(_zoom * 0.9, 0.28, 1.4)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom = clampf(_zoom * 1.1, 0.28, 1.4)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_down = e.pressed
			if e.pressed:
				_moved = 0.0
			elif _moved < 18.0:
				_tap(e.position)
			if not e.pressed and _cleaning:
				Game.inventory_changed.emit()
	elif e is InputEventMouseMotion and _down and _touches.size() < 2:
		_moved += e.relative.length()
		if _cleaning:
			_brush(e.relative.length())
		else:
			_yaw = wrapf(_yaw - e.relative.x * 0.009, -PI, PI)
			_pitch = clampf(_pitch + e.relative.y * 0.008, -1.45, 1.45)
	_place()
	accept_event()


func _brush(way: float) -> void:
	var d := float(inst.get("d", 0.0))
	if d <= 0.0:
		return
	d = maxf(0.0, d - way / (900.0 if Game.tools.has("compressor") else 1800.0))
	inst["d"] = d if d > 0.08 else 0.0
	_set_dust()
	if _sound <= 0.0:
		_sound = 0.14
		Sfx.play_pitch("flip", randf_range(1.1, 1.4))
	if d <= 0.08:
		_cleaning = false
		Sfx.play("snap")
		_clean_btn.visible = false


## Screen position of a point of the part.
func screen_of(p: Vector3) -> Vector2:
	var q := _cam.unproject_position(p)
	var k := minf(_pic.size.x / _view.size.x, _pic.size.y / _view.size.y)
	return _pic.position + (_pic.size - Vector2(_view.size) * k) * 0.5 + q * k


func _tap(p: Vector2) -> void:
	if _film == null or not is_instance_valid(_film):
		return
	var to_cam := (_cam.position - _film.position).normalized()
	if to_cam.dot(Vector3.FORWARD) > 0.2 and p.distance_to(screen_of(_film.position)) < 110.0:
		peel()


func peel() -> void:
	inst["peeled"] = true
	Sfx.play("whoosh")
	Sfx.vibrate(20)
	var f := _film
	_film = null
	var tw := f.create_tween().set_parallel()
	tw.tween_property(f, "position", f.position + Vector3(0.05, 0.04, -0.06), 0.45)
	tw.tween_property(f, "rotation", Vector3(0.6, 1.4, 0.3), 0.45)
	tw.chain().tween_callback(f.queue_free)


func _process(d: float) -> void:
	_sound -= d
	if _noticed or _node == null:
		return
	var at := Marks.spot(_node)
	if at == Vector3.INF:
		return
	# the player has the mark in front of the eyes: from now on they know (nothing is announced)
	var dir := (_cam.position - at).normalized()
	_looked = _looked + d if dir.dot(Marks.normal(_node)) > 0.35 and _zoom < 1.05 else 0.0
	if _looked > 0.8:
		_noticed = true
		Game.inspect(inst)
