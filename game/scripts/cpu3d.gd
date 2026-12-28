extends Control
## Re-pasting the CPU on the 3D bench, the way a technician does it:
## unplug the fan → loosen the screws crosswise → twist the cooler to break the paste seal → lift it off →
## wipe the old paste off the CPU lid and the cooler base (dry towel, then alcohol) → apply fresh paste
## in a pattern → put the cooler back and check the spread → tighten crosswise → plug the fan back in.
## mode "paste" (cooler install) runs only the paste step on a bare CPU.
## mode "remove" (cooler removal) stops after wiping the lid; if the CPU came out with the cooler it ends at once.

signal done(result)

var world: Node3D
var pc: Dictionary
var mode := "service"

const MS := 96
const SCREWS := [Vector3(-0.037, 0.037, 0.03), Vector3(0.037, -0.037, 0.03), Vector3(0.037, 0.037, 0.03), Vector3(-0.037, -0.037, 0.03)]
const CROSS := [[0, 1], [2, 3]]

var _steps: Array = []
var _si := 0
var _t := 0.0
var _down := false
var _pos := Vector2.ZERO
var _prev := Vector2.ZERO
var _press := Vector2.ZERO
var _title: Label
var _hint: Label
var _bar: ProgressBar
var _tools: HBoxContainer
var _toolbar: PanelContainer
var _ghost_vis := true
var _dock: Control = null
var _btns := {}
var _tool := "towel"
var _pattern := "pea"
var _finished := false

var _cpu: Node3D
var _cool: Node3D
var _cool_xf := Transform3D.IDENTITY
var _cpu_top := 0.0
var _cpu_c := Vector3.ZERO
var _cpu_mask: Image
var _cpu_tex: ImageTexture
var _base_mask: Image
var _base_tex: ImageTexture
var _mat_cpu: ShaderMaterial
var _mat_base: ShaderMaterial
var _saved := {}
var _want := {}
var _dirty := false

var _screw_hold: Array = [0.0, 0.0, 0.0, 0.0]
var _screw_done: Array = [false, false, false, false]
var _screw_order: Array = []
var _hold_i := -1
var _twist := 0.0
var _twist_a := 0.0
var _ang_prev := 0.0
var _lift := 0.0
var _pins_bent := false
var _amount := 0.0
var _q := 0.6
var _verdict: Control = null
var _crumbs: CPUParticles3D

var _old_yaw := 0.0
var _old_pitch := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cpu = world.part_nodes.get("cpu")
	_cool = world.part_nodes.get("cool")
	_old_yaw = world.yaw
	_old_pitch = world.pitch
	if mode == "paste" or _cool == null:
		_steps = ["paste"]
	else:
		_steps = ["unplug", "screws", "lift", "wipe_cpu"] if mode == "remove" else ["unplug", "screws", "lift", "wipe_cpu", "wipe_base", "paste", "mount", "screws_in", "plug"]
		_cool_xf = _cool.transform
	_setup_masks()
	var gh: Node3D = world.extras.get("ghost")
	if gh:
		_ghost_vis = gh.visible
		gh.visible = false
	var m := get_tree().current_scene
	if m and "dock" in m and m.dock:
		_dock = m.dock
		_dock.visible = false
	world.enable_picking(true)
	# header with the instruction and progress
	var top := UI.mg_header(self)
	var th := UI.hbox(10)
	top.add_child(th)
	_title = UI.title(tr("CPU_TITLE") if mode != "remove" else tr("FL_T_REMOVE") + " · " + UI.cat_name("cool"), 26)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(_title)
	_bar = UI.bar(0.0, UI.GREEN, 12)
	top.add_child(_bar)
	_hint = UI.label("", 19, UI.TEXT, true, UI.font_bold)
	top.add_child(_hint)
	# tool bar at the bottom (changes per step)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 26, 12, 4))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_bottom = -14
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	_toolbar = bar
	_tools = UI.hbox(8)
	bar.add_child(_tools)
	_crumbs = CPUParticles3D.new()
	_crumbs.emitting = false
	_crumbs.amount = 24
	_crumbs.lifetime = 0.7
	_crumbs.spread = 60
	_crumbs.initial_velocity_min = 0.02
	_crumbs.initial_velocity_max = 0.06
	_crumbs.gravity = Vector3(0, -0.3, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.0006
	sm.height = 0.0012
	sm.radial_segments = 4
	sm.rings = 2
	_crumbs.mesh = sm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.55, 0.56, 0.6)
	_crumbs.material_override = cm
	world.add_child(_crumbs)
	_enter()


func _exit_tree() -> void:
	if is_instance_valid(_crumbs):
		_crumbs.queue_free()
	world.enable_picking(false)
	_restore_overlays()
	if _cool and is_instance_valid(_cool) and mode != "paste":
		_cool.transform = _cool_xf
		_cool.visible = true
		for mi in _cool.find_children("*", "MeshInstance3D", true, false):
			mi.visible = true
	var gh: Node3D = world.extras.get("ghost")
	if gh and is_instance_valid(gh):
		gh.visible = _ghost_vis
	world.yaw = _old_yaw
	world.pitch = _old_pitch
	if _dock and is_instance_valid(_dock):
		_dock.visible = true


# ---------------------------------------------------------------- paste masks

func _setup_masks() -> void:
	var fn := FastNoiseLite.new()
	fn.frequency = 0.06
	fn.seed = int(pc.get("uid", 1))
	var nt := NoiseTexture2D.new()
	nt.noise = fn
	nt.seamless = true
	nt.width = 128
	nt.height = 128
	_cpu_mask = Image.create(MS, MS, false, Image.FORMAT_RGBA8)
	_base_mask = Image.create(MS, MS, false, Image.FORMAT_RGBA8)
	var old: bool = mode != "paste"
	var dry := 1.0 - clampf(float(pc.get("paste", 0.3)), 0.0, 1.0)
	for y in MS:
		for x in MS:
			var d := Vector2(x - MS / 2.0, y - MS / 2.0).length() / (MS * 0.5)
			var v := fn.get_noise_2d(x * 1.6, y * 1.6) * 0.5 + 0.5
			var thick := clampf(1.15 - d * 1.05 + (v - 0.5) * 0.6, 0.0, 1.0) if old else 0.0
			var film := clampf(1.35 - d * 0.9, 0.0, 1.0) * 0.7 if old else 0.0
			_cpu_mask.set_pixel(x, y, Color(thick * (0.6 + 0.4 * dry), film, 0.0, 1.0))
			_base_mask.set_pixel(x, y, Color(thick * (0.6 + 0.4 * dry), film, 0.0, 1.0))
	_cpu_tex = ImageTexture.create_from_image(_cpu_mask)
	_base_tex = ImageTexture.create_from_image(_base_mask)
	if _cpu:
		var box := _aabb(_cpu)
		_cpu_top = box.end.z
		_cpu_c = Vector3(world.SOCKET.x, world.SOCKET.y, _cpu_top)
		_mat_cpu = _paste_mat(_cpu_tex, nt, _cpu_c, 0.017, _cpu_top, 1.0)
		_mat_cpu.set_shader_parameter("ref_inv", Projection(world.pc_root.global_transform.affine_inverse()))
		_apply_overlay(_cpu, _mat_cpu)
	if _cool:
		var zc: float = world.SOCKET.z + 0.012
		_mat_base = _paste_mat(_base_tex, nt, Vector3(world.SOCKET.x, world.SOCKET.y, zc), 0.022, zc, -1.0)


func _paste_mat(tex: Texture2D, noise: Texture2D, c: Vector3, half: float, fz: float, dir: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/paste.gdshader")
	m.set_shader_parameter("mask", tex)
	m.set_shader_parameter("noise_tex", noise)
	m.set_shader_parameter("center", c)
	m.set_shader_parameter("half_size", half)
	m.set_shader_parameter("face_z", fz)
	m.set_shader_parameter("face_dir", dir)
	return m


func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (world.pc_root.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


func _apply_overlay(n: Node3D, m: Material) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if not _saved.has(mi):
			_saved[mi] = mi.material_overlay
		mi.material_overlay = m
		_want[mi] = m


func _restore_node(n: Node3D) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if _saved.has(mi):
			mi.material_overlay = _saved[mi]
			_saved.erase(mi)
			_want.erase(mi)


func _restore_overlays() -> void:
	for mi in _saved:
		if is_instance_valid(mi):
			mi.material_overlay = _saved[mi]
	_saved.clear()
	_want.clear()


## Paints into a mask around uv: the towel lifts thick paste (leaving a smear), alcohol dissolves the film.
func _wipe(img: Image, uv: Vector2, tool: String) -> float:
	var r := (0.22 if tool == "towel" else 0.26) * MS
	var cx := uv.x * MS
	var cy := uv.y * MS
	var removed := 0.0
	for y in range(maxi(0, int(cy - r)), mini(MS, int(cy + r) + 1)):
		for x in range(maxi(0, int(cx - r)), mini(MS, int(cx + r) + 1)):
			var d := Vector2(x - cx, y - cy).length() / r
			if d > 1.0:
				continue
			var k := 1.0 - d * d
			var c := img.get_pixel(x, y)
			if tool == "towel":
				var take := minf(c.r, 0.32 * k)
				c.r -= take
				c.g = minf(1.0, c.g + take * 0.5)
				c.b = maxf(0.0, c.b - 0.1 * k)
				removed += take
			else:
				var t2 := minf(c.g, 0.26 * k)
				c.g -= t2
				c.r = maxf(0.0, c.r - 0.1 * k)
				c.b = maxf(0.0, c.b - 0.1 * k)
				removed += t2
			img.set_pixel(x, y, c)
	_dirty = true
	return removed


func _dirt_left(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(4, MS - 4, 3):
		for x in range(4, MS - 4, 3):
			var c := img.get_pixel(x, y)
			s += c.r * 1.5 + c.g
			n += 1
	return s / float(n)


# ---------------------------------------------------------------- steps

func _stage() -> String:
	return _steps[_si] if _si < _steps.size() else "done"


func _enter() -> void:
	UI.clear(_tools)
	_btns.clear()
	var st := _stage()
	_hint.remove_theme_color_override("font_color")
	_hint.text = tr("CPU_" + st.to_upper())
	world._last_input = world.t
	match st:
		"unplug", "plug":
			world.yaw = -0.35
			world.pitch = 0.45
			world.focus_spot("fan_hdr", 0.3)
		"screws", "screws_in":
			world.yaw = 0.15
			world.pitch = 0.35
			world.focus_spot("socket", 0.32)
			_screw_done = [false, false, false, false]
			_screw_hold = [0.0, 0.0, 0.0, 0.0]
			_screw_order = []
		"lift":
			_twist = 0.0
			world.yaw = 0.15
			world.pitch = 0.35
			world.focus_spot("socket", 0.34)
		"wipe_cpu":
			world.yaw = 0.0
			world.pitch = 0.22
			world.focus_point(world.pc_root.to_global(_cpu_c), 0.075)
			_tool_buttons()
		"wipe_base":
			_show_base()
			_tool_buttons()
		"paste":
			if _cool and mode != "paste":
				_cool.visible = false
			world.yaw = 0.0
			world.pitch = 0.22
			world.focus_point(world.pc_root.to_global(_cpu_c), 0.075)
			_pattern_buttons()
		"mount":
			world.yaw = 0.15
			world.pitch = 0.35
			world.focus_spot("socket", 0.34)
			_restore_node(_cool)
			for mi in _cool.find_children("*", "MeshInstance3D", true, false):
				mi.visible = true
			_lift = 1.0
			_pose_cooler()
			world.enable_picking(true)
		"done":
			_finish()
			return
	_toolbar.visible = _tools.get_child_count() > 0
	_update_bar()


func _advance() -> void:
	_si += 1
	if mode == "remove" and _pins_bent:
		_si = _steps.size()
	Sfx.play("snap")
	_enter()


func _tool_buttons() -> void:
	for t in [["towel", "hand", "CPU_TOWEL"], ["ipa", "droplet", "CPU_IPA"]]:
		var id: String = t[0]
		var b := UI.button(tr(t[2]), func():
			_tool = id
			_paint_tools(), UI.CARD2, 64, 19, t[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tools.add_child(b)
		_btns[id] = b
	_tool = "towel"
	_paint_tools()


func _paint_tools() -> void:
	for id in _btns:
		UI.color_button(_btns[id], UI.GREEN if id == _tool or id == _pattern else UI.CARD2)


func _pattern_buttons() -> void:
	var v := UI.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tools.add_child(v)
	var row := UI.hbox(8)
	v.add_child(row)
	for p in [["pea", "PASTE_PEA"], ["line", "PASTE_LINE"], ["x", "PASTE_X"], ["spread", "PASTE_SPREAD"]]:
		var id: String = p[0]
		var b := UI.button(tr(p[1]), func():
			_pattern = id
			_amount = 0.0
			_draw_fresh()
			_paint_tools(), UI.CARD2, 56, 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		_btns[id] = b
	var row2 := UI.hbox(8)
	v.add_child(row2)
	var wipe := UI.button(tr("CPU_WIPE_AGAIN"), func():
		_amount = 0.0
		_draw_fresh(), UI.CARD2, 56, 17, "eraser")
	wipe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(wipe)
	var ok := UI.primary(tr("DONE"), func():
		if _amount > 0.05:
			_paste_done(), 56, "check")
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(ok)
	_paint_tools()


## The cooler is flipped over and held up to the camera to clean its base.
func _show_base() -> void:
	var zc: float = world.SOCKET.z + 0.012
	var base_local := Vector3(world.SOCKET.x, world.SOCKET.y, zc)
	var at := Vector3(world.SOCKET.x, world.SOCKET.y, zc + 0.16)
	var b := Basis(Vector3.UP, PI)
	var xf := Transform3D(b, at - b * base_local)
	var aio: bool = Data.parts[pc.parts.cool.id].kind == "aio"
	if aio:
		# only the pump block comes along; the radiator stays hidden out of view
		for mi in _cool.find_children("*", "MeshInstance3D", true, false):
			var c: Vector3 = (mi.transform * mi.get_aabb()).get_center()
			mi.visible = c.distance_to(base_local) < 0.06
	_cool.visible = true
	_cool.transform = xf
	_apply_overlay(_cool, _mat_base)
	# the face is modelled at the cooler's mounted pose; follow it to the new place
	var ref: Transform3D = world.pc_root.global_transform * xf * _cool_xf.affine_inverse()
	_mat_base.set_shader_parameter("ref_inv", Projection(ref.affine_inverse()))
	world.enable_picking(true)
	world.yaw = 0.0
	world.pitch = 0.1
	world.focus_point(world.pc_root.to_global(at), 0.09)


# ---------------------------------------------------------------- input

func _gui_input(e: InputEvent) -> void:
	if _finished or _verdict != null:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_down = e.pressed
		_pos = e.position
		_prev = e.position
		if _down:
			_press = e.position
			_on_press(e.position)
		else:
			_on_release()
	elif e is InputEventMouseMotion and _down:
		_prev = _pos
		_pos = e.position
		_on_drag()


func _sp(local: Vector3) -> Vector2:
	return world.cam.unproject_position(world.pc_root.to_global(local))


## First surface of a part under the finger (the ray passes through anything else, e.g. the lifted cooler).
func _pick_cat(p: Vector2, cat: String) -> Dictionary:
	for h in world.pick_all(p, 6):
		if h.cat == cat:
			return h
	return {}


func _on_press(p: Vector2) -> void:
	match _stage():
		"unplug", "plug":
			if p.distance_to(_sp(world.SPOTS.fan_hdr)) < 90:
				Sfx.play("snap")
				Sfx.vibrate(20)
				_advance()
		"screws", "screws_in":
			_hold_i = -1
			for k in 4:
				if not _screw_done[k] and p.distance_to(_sp(world.SOCKET + SCREWS[k])) < 70:
					_hold_i = k
		"lift":
			_ang_prev = (p - _sp(world.SOCKET)).angle()
		"mount":
			pass


func _on_drag() -> void:
	match _stage():
		"lift":
			var c := _sp(world.SOCKET)
			var a := (_pos - c).angle()
			var da := wrapf(a - _ang_prev, -PI, PI)
			_ang_prev = a
			var dy := _pos.y - _press.y
			# grabbing the middle of the cooler pulls it up; swiping around the ring twists it
			var grab := _press.distance_to(c) < 95.0
			if grab and dy < -40.0:
				_lift = clampf((-dy - 40.0) / 220.0, 0.0, 1.0)
			elif not grab:
				# small back-and-forth turns break the dried paste's grip
				_twist += absf(da)
				_twist_a = clampf(_twist_a + da * 0.3, -0.12, 0.12)
				if int(_twist * 3.0) != int((_twist - absf(da)) * 3.0):
					Sfx.play_pitch("flip", randf_range(0.7, 0.9))
			_pose_cooler()
			_update_bar()
		"mount":
			var dy2 := _pos.y - _press.y
			_lift = clampf(1.0 - dy2 / 260.0, 0.0, 1.0)
			_pose_cooler()
		"wipe_cpu", "wipe_base":
			var want := "cpu" if _stage() == "wipe_cpu" else "cool"
			var hit := _pick_cat(_pos, want)
			if hit.is_empty():
				return
			var lp: Vector3 = world.pc_root.to_local(hit.pos)
			if want == "cool":
				lp = _cool_xf * (_cool.transform.affine_inverse() * lp)
			var half := 0.017 if want == "cpu" else 0.022
			var uv := Vector2((lp.x - world.SOCKET.x) / (2.0 * half) + 0.5, (lp.y - world.SOCKET.y) / (2.0 * half) + 0.5)
			var removed := _wipe(_cpu_mask if want == "cpu" else _base_mask, uv, _tool)
			if removed > 0.01:
				_crumbs.global_position = hit.pos
				_crumbs.emitting = _tool == "towel"
				if int(_t * 7.0) != int((_t - 0.016) * 7.0):
					Sfx.play_pitch("flip", randf_range(1.0, 1.3))


func _on_release() -> void:
	_crumbs.emitting = false
	_hold_i = -1
	match _stage():
		"lift":
			if _lift >= 0.95:
				# AM4-style CPUs come out stuck to an untwisted cooler, pins first
				var pga: bool = Data.parts[pc.parts.cpu.id].socket in Data.PGA_SOCKETS
				if _twist < 2.5 and pga and randf() < 0.6:
					_pins_bent = true
					_hint.text = tr("CPU_PULLED_OUT")
					_hint.add_theme_color_override("font_color", UI.DANGER)
					Sfx.play("bad")
					Sfx.vibrate(200)
				_lift = 1.0
				_pose_cooler()
				_cool.visible = false
				get_tree().create_timer(0.9 if _pins_bent else 0.2).timeout.connect(_advance)
			else:
				_lift = 0.0
				_pose_cooler()
		"mount":
			if _lift <= 0.05:
				_lift = 0.0
				_pose_cooler()
				_show_verdict()
			else:
				_lift = 1.0
				_pose_cooler()
		"paste":
			pass


## Cooler placement during lift / mount: twisted a bit, raised along the socket axis, then away.
func _pose_cooler() -> void:
	if _cool == null:
		return
	var s: Vector3 = world.SOCKET
	var rot := Transform3D(Basis(Vector3.BACK, _twist_a if _stage() == "lift" else 0.0), Vector3.ZERO)
	var piv := Transform3D(Basis(), s)
	var up := Transform3D(Basis(), Vector3(0, _lift * 0.04, _lift * 0.14))
	_cool.transform = up * piv * rot * piv.affine_inverse() * _cool_xf
	_cool.visible = true


# ---------------------------------------------------------------- paste

func _draw_fresh() -> void:
	for y in MS:
		for x in MS:
			var c := _cpu_mask.get_pixel(x, y)
			c.b = _pattern_val(Vector2(x, y) / MS - Vector2(0.5, 0.5), _amount)
			_cpu_mask.set_pixel(x, y, c)
	_dirty = true


## How much fresh paste sits at p (-0.5..0.5 across the lid) for a pattern and amount.
func _pattern_val(p: Vector2, a: float) -> float:
	if a <= 0.0:
		return 0.0
	match _pattern:
		"pea":
			# a rounded dome, slightly lumpy like a real squeeze
			var r := 0.05 + 0.15 * sqrt(a)
			var q := p.length() / (r * (1.0 + 0.06 * sin(p.angle() * 3.0)))
			return _dome(q) * (0.55 + 0.45 * minf(a, 1.0))
		"line":
			var w := 0.022 + 0.045 * a
			var l := 0.1 + 0.3 * a
			var q2 := Vector2(maxf(0.0, absf(p.x) - (l - w)) / w, p.y / w).length()
			return _dome(q2) * 0.8
		"x":
			var w2 := 0.018 + 0.035 * a
			var l2 := 0.13 + 0.3 * a
			var u := Vector2(p.x - p.y, p.x + p.y) / 1.414
			var q3 := Vector2(maxf(0.0, absf(u.x) - (l2 - w2)) / w2, u.y / w2).length()
			var q4 := Vector2(u.x / w2, maxf(0.0, absf(u.y) - (l2 - w2)) / w2).length()
			return _dome(minf(q3, q4)) * 0.75
		_:
			# spread thin with a card: flat layer with drag marks
			var ext := 0.16 + 0.32 * minf(a, 1.0)
			var box := maxf(absf(p.x), absf(p.y))
			var ridge := 0.08 * sin(p.y * 90.0 + sin(p.x * 20.0) * 2.0)
			return clampf((ext - box) / 0.025, 0.0, 1.0) * (0.32 + ridge)
	return 0.0


func _dome(q: float) -> float:
	return sqrt(maxf(0.0, 1.0 - q * q)) if q < 1.0 else 0.0


## Squish test: how the paste spreads under the cooler, from pattern and amount.
func _coverage() -> Dictionary:
	var a := _amount
	var cover := 0.0
	match _pattern:
		"pea":
			cover = clampf(a / 0.6, 0.0, 1.0) * 0.95
		"line":
			cover = clampf(a / 0.6, 0.0, 1.0) * 0.88
		"x":
			cover = clampf(a / 0.55, 0.0, 1.0) * 1.0
		_:
			cover = clampf(a / 0.45, 0.0, 1.0) * 0.86
	var over := maxf(0.0, a - 0.8) * 2.5
	return {"cover": cover, "over": over, "q": clampf(cover - over * 0.5, 0.05, 1.0)}


func _paste_done() -> void:
	_q = float(_coverage().q)
	if mode == "paste":
		_show_verdict()
		return
	_advance()


## The cooler goes down and comes back up for a peek: the spread shows how good the job was.
func _show_verdict() -> void:
	var cv := _coverage()
	_q = float(cv.q)
	var card := UI.card(UI.CARD, 22, 24)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size.x = 560
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(card)
	_verdict = card
	var v := UI.vbox(12)
	card.add_child(v)
	v.add_child(UI.title(tr("CPU_SPREAD"), 26))
	var pic := SpreadPic.new()
	pic.cover = float(cv.cover)
	pic.over = float(cv.over)
	pic.pattern = _pattern
	pic.custom_minimum_size = Vector2(0, 230)
	v.add_child(pic)
	var key := "CPU_SPREAD_OK"
	if float(cv.over) > 0.2:
		key = "CPU_SPREAD_MUCH"
	elif float(cv.cover) < 0.75:
		key = "CPU_SPREAD_LITTLE"
	var l := UI.label(tr(key), 19, UI.GREEN if key == "CPU_SPREAD_OK" else UI.WARN, true, UI.font_bold)
	v.add_child(l)
	var row := UI.hbox(10)
	v.add_child(row)
	if key != "CPU_SPREAD_OK":
		var redo := UI.button(tr("CPU_REDO"), func():
			card.queue_free()
			_verdict = null
			_amount = 0.0
			_draw_fresh()
			if mode != "paste":
				# lift the cooler again and wipe the bad layer
				_si = _steps.find("paste")
				_cool.visible = false
			_enter(), UI.CARD2, 60, 19, "rotate-ccw")
		redo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(redo)
	var go := UI.primary(tr("CPU_KEEP"), func():
		card.queue_free()
		_verdict = null
		if mode == "paste":
			_finish()
		else:
			_advance(), 60, "check")
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	UI.pop_in(card)
	Sfx.play("win" if key == "CPU_SPREAD_OK" else "flip")


func _finish() -> void:
	if _finished:
		return
	_finished = true
	done.emit({"q": _q, "pins": _pins_bent})


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_t += delta
	world._last_input = world.t
	var st := _stage()
	if st in ["screws", "screws_in"] and _down and _hold_i >= 0:
		_screw_hold[_hold_i] += delta * 1.8
		if int(_screw_hold[_hold_i] * 6.0) != int((_screw_hold[_hold_i] - delta * 1.8) * 6.0):
			Sfx.play_pitch("screw", randf_range(0.9, 1.1))
		if _screw_hold[_hold_i] >= 1.0:
			_screw_done[_hold_i] = true
			_screw_order.append(_hold_i)
			Sfx.vibrate(15)
			if _screw_order.size() == 2:
				var a: int = _screw_order[0]
				var b: int = _screw_order[1]
				var cross: bool = (mini(a, b) == 0 and maxi(a, b) == 1) or (mini(a, b) == 2 and maxi(a, b) == 3)
				if not cross:
					if st == "screws_in":
						_q = maxf(0.05, _q - 0.08)
					_hint.text = tr("CPU_CROSS_WRONG")
					_hint.add_theme_color_override("font_color", UI.WARN)
			_hold_i = -1
			if _screw_done.all(func(x): return x):
				_advance()
				return
	if st == "paste" and _down:
		if not _pick_cat(_pos, "cpu").is_empty():
			_amount = minf(1.2, _amount + delta * 0.42)
			_draw_fresh()
			if int(_t * 5.0) != int((_t - delta) * 5.0):
				Sfx.play_pitch("hiss", 1.6)
	if st in ["wipe_cpu", "wipe_base"]:
		var left := _dirt_left(_cpu_mask if st == "wipe_cpu" else _base_mask) if int(_t * 6.0) != int((_t - delta) * 6.0) else -1.0
		if left >= 0.0:
			_bar.value = clampf(1.0 - (left - 0.14) / 0.76, 0.0, 1.0)
			if left < 0.14:      # nearly clean is clean: the last specks go by themselves
				(_cpu_mask if st == "wipe_cpu" else _base_mask).fill(Color(0, 0, 0, 0))
				_dirty = true
				_advance()
	if int(_t * 4.0) != int((_t - delta) * 4.0):
		# the world may refresh part materials (dust) behind our back: keep the paste on top
		for mi in _want:
			if is_instance_valid(mi) and mi.material_overlay != _want[mi]:
				_saved[mi] = mi.material_overlay
				mi.material_overlay = _want[mi]
	if _dirty:
		_dirty = false
		_cpu_tex.update(_cpu_mask)
		_base_tex.update(_base_mask)
	queue_redraw()


func _update_bar() -> void:
	match _stage():
		"lift":
			_bar.value = clampf(_twist / 2.5, 0.0, 1.0)
		_:
			_bar.value = float(_si) / float(maxi(1, _steps.size()))


func _draw() -> void:
	var st := _stage()
	var pulse := 0.5 + 0.5 * sin(_t * 6.0)
	match st:
		"unplug", "plug":
			var p := _sp(world.SPOTS.fan_hdr)
			draw_circle(p, 34 + pulse * 8, Color(UI.GREEN, 0.18))
			draw_arc(p, 34 + pulse * 8, 0, TAU, 32, Color(UI.DARK, 0.7), 8)
			draw_arc(p, 34 + pulse * 8, 0, TAU, 32, UI.GREEN, 4)
			draw_string(UI.font_bold, p + Vector2(-44, -50), "CPU_FAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		"screws", "screws_in":
			for k in 4:
				var p := _sp(world.SOCKET + SCREWS[k])
				if _screw_done[k]:
					draw_circle(p, 14, Color(UI.GREEN, 0.9))
					continue
				draw_circle(p, 28, Color(UI.GREEN, 0.14))
				draw_arc(p, 28, 0, TAU, 28, Color(UI.DARK, 0.7), 7)
				draw_arc(p, 28, 0, TAU, 28, UI.GREEN, 3)
				if _screw_hold[k] > 0.0:
					draw_arc(p, 34, -PI / 2, -PI / 2 + TAU * _screw_hold[k], 28, UI.WARN, 6)
				draw_string(UI.font_title, p + Vector2(22, -22), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.GREEN)
		"lift":
			var c := _sp(world.SOCKET)
			# circular arrows for the twist, an up arrow for the lift
			var done_t := clampf(_twist / 2.5, 0.0, 1.0)
			draw_arc(c, 120, -PI * 0.8, -PI * 0.8 + TAU * 0.75, 40, Color(UI.TEXT, 0.25), 8)
			draw_arc(c, 120, -PI * 0.8, -PI * 0.8 + TAU * 0.75 * done_t, 40, UI.GREEN, 8)
			if done_t >= 1.0:
				draw_circle(c, 44 + pulse * 6, Color(UI.GREEN, 0.25))
				draw_arc(c, 44 + pulse * 6, 0, TAU, 32, UI.GREEN, 4)
				var up := c + Vector2(0, -170 - pulse * 14)
				draw_line(c + Vector2(0, -90), up, UI.GREEN, 8)
				draw_colored_polygon(PackedVector2Array([up + Vector2(-18, 10), up + Vector2(18, 10), up + Vector2(0, -16)]), UI.GREEN)
		"mount":
			var c2 := _sp(world.SOCKET)
			var dn := c2 + Vector2(0, 130 + pulse * 14)
			draw_line(c2 + Vector2(0, 50), dn, UI.GREEN, 8)
			draw_colored_polygon(PackedVector2Array([dn + Vector2(-18, -10), dn + Vector2(18, -10), dn + Vector2(0, 16)]), UI.GREEN)
		"paste":
			# amount gauge with the sweet spot
			var g := Rect2(40, size.y - 330, size.x - 80, 18)
			draw_rect(g, Color(0, 0, 0, 0.35))
			draw_rect(Rect2(g.position.x + g.size.x * 0.45 / 1.2, g.position.y, g.size.x * 0.35 / 1.2, g.size.y), Color(UI.GREEN, 0.6))
			draw_rect(Rect2(g.position.x, g.position.y, g.size.x * minf(_amount, 1.2) / 1.2, g.size.y), Color(1, 1, 1, 0.85))
			draw_string(UI.font_bold, g.position + Vector2(0, -10), tr("CPU_AMOUNT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
			_draw_syringe(_pos if _down else Vector2(size.x * 0.72, size.y * 0.42), _down)
		"wipe_cpu", "wipe_base":
			if _down:
				if _tool == "towel":
					draw_rect(Rect2(_pos - Vector2(46, 34), Vector2(92, 68)), Color(0.97, 0.97, 0.95, 0.85))
					for k in 4:
						draw_line(_pos + Vector2(-40, -26 + k * 16), _pos + Vector2(40, -26 + k * 16), Color(0.85, 0.85, 0.82), 2)
				else:
					draw_circle(_pos, 42, Color(0.85, 0.93, 1.0, 0.6))
					draw_circle(_pos - Vector2(12, 12), 10, Color(1, 1, 1, 0.8))


## Paste syringe held at an angle above the finger: nozzle, translucent barrel with grey paste, plunger.
func _draw_syringe(at: Vector2, pressing: bool) -> void:
	var tip := at + Vector2(0, -48)
	var dir := Vector2(0.38, -1.0).normalized()
	var side := Vector2(-dir.y, dir.x)
	var push := 10.0 if pressing else 0.0
	var poly := func(pts: Array, c: Color) -> void:
		draw_colored_polygon(PackedVector2Array(pts), c)
	# nozzle
	var n0 := tip
	var n1 := tip + dir * 46
	poly.call([n0 + side * 3, n1 + side * 9, n1 - side * 9, n0 - side * 3], Color(0.82, 0.83, 0.86))
	# barrel
	var b0 := n1
	var b1 := n1 + dir * 190
	poly.call([b0 + side * 22, b1 + side * 22, b1 - side * 22, b0 - side * 22], Color(0.95, 0.96, 0.98, 0.55))
	var fill := clampf(1.0 - _amount / 1.4, 0.1, 1.0)
	var f1 := b0 + dir * 190 * fill
	poly.call([b0 + side * 18, f1 + side * 18, f1 - side * 18, b0 - side * 18], Color(0.56, 0.58, 0.62))
	draw_line(b0 + side * 22, b1 + side * 22, Color(1, 1, 1, 0.9), 3)
	draw_line(b0 - side * 22, b1 - side * 22, Color(0.6, 0.62, 0.68, 0.9), 3)
	for k in 5:
		var mk := b0 + dir * (30 + k * 32)
		draw_line(mk + side * 22, mk + side * 10, Color(0.3, 0.32, 0.4, 0.8), 2)
	# flange and plunger
	poly.call([b1 + side * 34, b1 + side * 34 + dir * 8, b1 - side * 34 + dir * 8, b1 - side * 34], Color(0.85, 0.86, 0.9))
	var p0 := b1 - dir * push
	poly.call([p0 + side * 7, p0 + dir * 70 + side * 7, p0 + dir * 70 - side * 7, p0 - side * 7], Color(0.85, 0.86, 0.9))
	poly.call([p0 + dir * 70 + side * 26, p0 + dir * 78 + side * 26, p0 + dir * 78 - side * 26, p0 + dir * 70 - side * 26], Color(0.9, 0.91, 0.94))
	if pressing:
		draw_circle(tip + Vector2(0, 6), 5, Color(0.6, 0.62, 0.66))


## Spread check picture: the CPU lid seen after lifting the cooler, with the squished paste.
class SpreadPic extends Control:
	var cover := 0.8
	var over := 0.0
	var pattern := "pea"

	func _draw() -> void:
		var s := minf(size.x, size.y) * 0.92
		var r := Rect2(size * 0.5 - Vector2(s, s) * 0.5, Vector2(s, s))
		var c := r.get_center()
		# substrate and lid
		draw_rect(r.grow(14), Color("1d5c34"))
		for k in 10:
			draw_circle(r.position + Vector2(-7, 16 + k * s / 10.0), 2.5, Color("d4a73a"))
			draw_circle(r.position + Vector2(s + 7, 16 + k * s / 10.0), 2.5, Color("d4a73a"))
		var lid := r.grow(-6)
		for k in 12:
			var t := k / 12.0
			draw_rect(Rect2(lid.position.x, lid.position.y + lid.size.y * t, lid.size.x, lid.size.y / 12.0 + 1), Color(0.78, 0.8, 0.84).lerp(Color(0.62, 0.64, 0.69), t))
		# the squished paste: the shape follows the pattern, grows with the amount
		var half := s * 0.5
		var squ := 0.25 if pattern == "pea" else (0.75 if pattern in ["x", "spread"] else 0.45)
		var reach := half * lerpf(0.35, 1.0, cover) + over * half * 0.35
		var pts := PackedVector2Array()
		for k in 72:
			var a := k * TAU / 72.0
			var dirv := Vector2(cos(a), sin(a))
			# blend between circle and square outline
			var sq := 1.0 / maxf(absf(dirv.x), absf(dirv.y))
			var rr := reach * lerpf(1.0, sq, squ)
			if pattern == "line":
				rr *= lerpf(1.0, 0.82, absf(dirv.y))
			rr *= 1.0 + 0.05 * sin(a * 7.0 + 0.5) + 0.03 * sin(a * 13.0)
			pts.append(c + dirv * rr)
		var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([lid.position, Vector2(lid.end.x, lid.position.y), lid.end, Vector2(lid.position.x, lid.end.y)]))
		var spill := Geometry2D.clip_polygons(pts, PackedVector2Array([lid.position, Vector2(lid.end.x, lid.position.y), lid.end, Vector2(lid.position.x, lid.end.y)]))
		for poly in spill:
			draw_colored_polygon(poly, Color(0.5, 0.52, 0.56))
		for poly in clipped:
			draw_colored_polygon(poly, Color(0.52, 0.54, 0.58))
		# the thick middle is slightly lighter, as on a real lifted cooler
		for k in 3:
			draw_circle(c, minf(reach, half) * (0.55 - k * 0.15), Color(0.58, 0.6, 0.64, 0.35))
		if cover < 0.75:
			# dry corners highlighted
			for cc in [lid.position, Vector2(lid.end.x, lid.position.y), lid.end, Vector2(lid.position.x, lid.end.y)]:
				draw_arc(cc, s * 0.16, 0, TAU, 24, Color(1.0, 0.6, 0.1, 0.9), 4)
		if over > 0.2:
			draw_rect(r.grow(14), Color(1.0, 0.35, 0.3, 0.9), false, 4)
