extends Control
## Step-card flows on the 3D bench. Every step is a gesture on the 3D model: tap, hold (screws, with a torque
## zone), swipe (levers, latches, plate, film), twist (thumbscrews), drag (parts, to their seat or to the
## storage box), plug (pick the right connector, push until it clicks) and the front panel header.
##
## main.start_flow calls the static start(main, kind, pc, inst, cat); every job is a new instance.
##   "install" with inst  installs that part; "install"/"remove" with cat and no inst removes it
##   "cables"             connects what is missing, the front panel, tidies, closes the side panel
##   "front"              only the front panel pins, magnified (the free bench opens it, see bench/hands.gd)
##   "clean"              clean3d.gd     "repaste"  cpu3d.gd service     "os"  minigames/desktop.gd
## Tests: active(main) gives the running job, test_complete() (or _finish()) completes it.
## A part is committed (Game.install / uninstall) when its mounting steps are done; cables that follow set
## the flags live, so cancelling after that keeps the part with cables unplugged. Flags meaning "done right":
## case.panel = closed, mb.screws, cpu.ok, cool.{film (true = still on, bad), fan, order, paste}, ram.dual,
## gpu.{screw, power}, sto.cable, psu.{atx, eps, fan_down}; sys.front, sys.cables 0..1.

signal done(ok: bool)

const Geo := preload("res://scripts/world_geo.gd")
const CPU3D := preload("res://scripts/cpu3d.gd")
const MB_Z := Geo.MB_Z
const SOCKET := Geo.SOCKET

var main: Node
var world: Node3D
var pc: Dictionary = {}
var kind := ""
var inst: Dictionary = {}
var cat := ""

var _steps: Array = []
var _si := 0
var _s: Dictionary = {}
var _t := 0.0
var _down := false
var _pos := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _grab := -1
var _orbiting := false
var _mistakes := 0
var _warn_t := 0.0
var _flags := {}
var _temps: Array = []
var _hidden: Array = []
var _finished := false
var _committed := false
var _wait := -1.0
var _sub: Control = null
var _rng := RandomNumberGenerator.new()
var _title: Label
var _counter: Label
var _hint: Label
var _bar: ProgressBar
var _pips: Label
var _header: Control
var _bottom: PanelContainer
var _buttons: HBoxContainer


## Entry point, called by main.start_flow: runs the job in main.overlay and returns it. It emits done(ok)
## once and frees itself. While a job runs, a second start returns that job. "os" returns null without a
## desktop minigame, so the shell shows its own dialog.
static func start(main_node: Node, flow_kind: String, target: Dictionary, part := {}, part_cat := "") -> Control:
	if main_node == null or main_node.get("world") == null or target.is_empty():
		return null
	var running := active(main_node)
	if running != null:
		return running
	var k := flow_kind
	var c := part_cat
	var p: Dictionary = part
	if not p.is_empty():
		c = str(Data.parts[p.id].cat)
	elif k == "install" and c != "":
		k = "remove"
	if k == "os":
		return _open_os(main_node, target)
	var f: Control = load("res://scripts/clean3d.gd").new() if k == "clean" else load("res://scripts/flow.gd").new()
	f.set("main", main_node)
	f.set("world", main_node.get("world"))
	f.set("pc", target)
	f.set("kind", k)
	f.set("inst", p)
	f.set("cat", c)
	# wrapped like main.push_overlay wraps its overlays, so the same helpers find the job
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_meta("flow", true)
	var host: Node = main_node.get("overlay")
	(host if host != null else main_node).add_child(root)
	f.done.connect(func(_ok): root.queue_free(), CONNECT_DEFERRED)
	root.add_child(f)
	return f


## The running job, or null (for the shell and its tests).
static func active(main_node: Node) -> Control:
	var host: Node = main_node.get("overlay") if main_node != null else null
	if host == null:
		return null
	for child in host.get_children():
		if child.has_meta("flow") and not child.is_queued_for_deletion() and child.get_child_count() > 0:
			return child.get_child(0) as Control
	return null


## Test hook: finishes the running job the way a flawless player would (result committed, done(true) about a
## second later). Not used by the game.
func test_complete() -> void:
	if _finished:
		return
	if kind == "install":
		_flags = BasePanel.done_flags(cat)
		if cat == "cool":
			_flags["film"] = false
	elif kind == "front":
		Game.set_sys(pc, "front", true)
	elif kind == "front":
		Game.set_sys(pc, "front", true)
	elif kind == "cables":
		Game.connect_cables(pc, 1.0)
		Game.set_sys(pc, "front", true)
		_set_flag("case", "panel", true)
	elif kind == "repaste":
		Game.set_paste(pc, 0.9)
	_finish()
	if kind == "install" and cat == "psu":
		_set_flag("gpu", "power", true)
		_set_flag("sto", "cable", true)


## The operating system desktop when the game has one (a minigame with done), else null.
static func _open_os(main_node: Node, target: Dictionary) -> Control:
	var path := "res://scripts/minigames/desktop.gd"
	if not ResourceLoader.exists(path) or not main_node.has_method("run_minigame"):
		return null
	var got := {"g": null}
	main_node.call("run_minigame", load(path), func(g):
		got["g"] = g
		if "pc" in g:
			g.set("pc", target), func(_r): pass)
	return got["g"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.seed = hash([int(inst.get("u", 0)), int(pc.get("uid", 0)), Time.get_ticks_msec()])
	_hide_ui()
	if "paused" in Game:
		Game.paused += 1
	world.visible = true
	world.enable_picking(false)
	world.hold = false
	world.refresh_pc(pc)
	world.hold = true
	world.hide_ghost()
	world.set_power(false)
	_build_ui()
	var err := _blocked()
	if err != "":
		_abort.call_deferred(err)
		return
	if kind == "repaste":
		_run_cpu3d("service")
		return
	_steps = _make_steps()
	if _steps.is_empty():
		_abort.call_deferred(tr("FL_NOTHING"), "info")
		return
	_enter(0)


func _exit_tree() -> void:
	_clear_temps()
	if "paused" in Game:
		Game.paused = maxi(0, Game.paused - 1)
	if world and is_instance_valid(world):
		world.hide_ghost()
		world.hold = false
		world.rebuild(pc)
	for c in _hidden:
		if is_instance_valid(c):
			c.visible = true
	if main and is_instance_valid(main) and main.has_method("_apply_view"):
		main.call("_apply_view")
	elif world and is_instance_valid(world):
		world.set_focus(true)
	if main and is_instance_valid(main) and main.has_method("refresh_world"):
		main.call("refresh_world")


## The shell's panels, dock and HUD step aside while the bench is in use.
func _hide_ui() -> void:
	if main == null:
		return
	for n in ["_hud_layer", "_panel_layer", "_dock_layer", "_tutorial", "dock"]:
		var c = main.get(n)
		if c is CanvasItem and c.visible:
			c.visible = false
			_hidden.append(c)


## Why the flow cannot start ("" if it can).
func _blocked() -> String:
	var parts: Dictionary = pc.get("parts", {})
	if kind == "install":
		if Game.has_method("fit_error"):
			var e: String = Game.call("fit_error", pc, inst)
			if e != "":
				return tr(e)
		var need := {"mb": "case", "cpu": "mb", "cool": "cpu", "ram": "mb", "gpu": "mb", "sto": "case", "psu": "case"}
		if cat == "sto" and str(Data.parts[inst.id].get("kind", "")) == "nvme":
			need.sto = "mb"
		if need.has(cat) and not parts.has(need[cat]):
			return tr("FL_NEED").format({"c": UI.cat_name(need[cat])})
		if parts.has(cat):
			return tr("FL_OCCUPIED")
	elif kind == "remove":
		if not parts.has(cat):
			return tr("FL_EMPTY_SLOT")
		var first: Array = []
		if cat == "case":
			first = Data.CATS.filter(func(c): return c != "case")
		elif cat == "mb":
			first = ["gpu", "cool", "ram", "cpu"]
			if parts.has("sto") and str(Data.parts[parts.sto.id].get("kind", "")) == "nvme":
				first.append("sto")
		elif cat == "cpu":
			first = ["cool"]
		var in_way: Array = first.filter(func(c): return parts.has(c)).map(func(c): return UI.cat_name(c))
		if not in_way.is_empty():
			return tr("FL_BLOCKED").format({"c": ", ".join(in_way)})
	elif kind == "repaste":
		if not parts.has("cpu") or not parts.has("cool"):
			return tr("FL_NEED").format({"c": UI.cat_name("cool" if parts.has("cpu") else "cpu")})
	return ""


func _abort(msg: String, tone := "bad") -> void:
	if main and main.has_method("toast"):
		main.toast(msg, tone)
	Sfx.play("bad" if tone == "bad" else "pop")
	_finished = true
	done.emit(false)


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	var top := UI.mg_header(self)
	_header = top.get_parent()
	var row := UI.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(row)
	var title_text := tr("FL_T_" + ("CABLES" if kind == "front" else kind.to_upper()))
	if cat != "":
		title_text += " · " + UI.cat_name(cat)
	_title = UI.title(title_text, 24)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	row.add_child(_title)
	_counter = UI.label("", 20, UI.MUTED, false, UI.font_bold)
	row.add_child(_counter)
	_bar = UI.bar(0.0, UI.GREEN, 10)
	top.add_child(_bar)
	_hint = UI.label("", 20, UI.TEXT, true, UI.font_bold)
	_hint.custom_minimum_size.y = 56
	top.add_child(_hint)
	_pips = UI.label("", 16, UI.DANGER, false, UI.font_bold)
	_pips.visible = false
	top.add_child(_pips)
	_bottom = PanelContainer.new()
	_bottom.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 26, 12, 4))
	_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.offset_left = 12
	_bottom.offset_right = -12
	_bottom.offset_bottom = -14
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bottom)
	var bh := UI.hbox(8)
	_bottom.add_child(bh)
	var x := UI.button(tr("FL_CANCEL"), cancel, UI.CARD2, 80, 20, "x")
	x.name = "Cancel"
	bh.add_child(x)
	_buttons = UI.hbox(8)
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(_buttons)


func cancel() -> void:
	if _finished:
		return
	_finished = true
	done.emit(false)


func _button(text: String, cb: Callable, color := UI.CARD2, icon := "") -> Button:
	var b := UI.button(text, cb, color, 80, 21, icon)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	_buttons.add_child(b)
	return b


func _set_hint(text: String, color := UI.TEXT) -> void:
	_hint.text = text
	_hint.add_theme_color_override("font_color", color)


## Explains a mistake. Hard mistakes count: three end the job.
func _warn(key: String, hard := true) -> void:
	_set_hint(tr(key), UI.DANGER if hard else UI.WARN)
	_warn_t = 3.5
	Sfx.play("bad")
	Sfx.vibrate(90 if hard else 40)
	if hard:
		_mistakes += 1
		_pips.visible = true
		_pips.text = tr("FL_MISTAKES").format({"n": _mistakes})
		if _mistakes >= 3:
			_fail()


func _fail() -> void:
	_finished = true
	if not inst.is_empty():
		inst["c"] = maxi(10, int(inst.get("c", 100)) - 10)
	_banner(tr("FL_FAIL"), UI.DANGER)
	get_tree().create_timer(1.6).timeout.connect(func(): done.emit(false))


func _banner(text: String, color: Color) -> void:
	var card := UI.card(UI.CARD, 22, 24)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size.x = 520
	var l := UI.title(text, 30, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(l)
	add_child(card)
	UI.pop_in(card)


# ---------------------------------------------------------------- step engine

func _enter(i: int) -> void:
	while i < _steps.size() and _steps[i].type == "do":
		(_steps[i].fn as Callable).call()
		i += 1
	if i >= _steps.size():
		_finish()
		return
	_si = i
	_s = _steps[i]
	_grab = -1
	_wait = -1.0
	_warn_t = 0.0
	var total := 0
	var at := 0
	for k in _steps.size():
		if _steps[k].type != "do":
			total += 1
			if k <= i:
				at = total
	_counter.text = "%d / %d" % [at, total]
	_bar.value = float(at - 1) / maxf(1.0, total)
	_set_hint(_step_text())
	UI.clear(_buttons)
	if _s.has("cam"):
		var c: Array = _s.cam
		world.focus_point(world.pc_root.to_global(c[0]), c[1])
		world.look_from(c[2], c[3])
	if _s.has("enter"):
		(_s.enter as Callable).call()
	if _s.type == "choose":
		var opts: Array = _s.options
		for k in opts.size():
			var idx: int = k
			_button(tr(opts[k].text), func(): _choose(idx), UI.CARD2, opts[k].get("icon", ""))
	if _s.has("rot"):
		_button(tr("FL_ROTATE"), _rotate, UI.ACCENT, "rotate-ccw")
	if _s.has("skip"):
		var sk: Dictionary = _s.skip
		_button(tr(sk.text), sk.cb, UI.CARD2)
	if _s.type == "paste":
		_run_cpu3d("paste")


func _step_text() -> String:
	var s: String = tr(_s.text)
	if _s.has("args"):
		s = s.format(_s.args)
	return s


func _next() -> void:
	if _finished:
		return
	Sfx.play("snap")
	Sfx.vibrate(20)
	if _s.has("leave"):
		(_s.leave as Callable).call()
	_s = {}
	_enter(_si + 1)


func _advance_after(sec := 0.25) -> void:
	_wait = sec


func _choose(i: int) -> void:
	if _finished or _wait >= 0.0:
		return
	var o: Dictionary = _s.options[i]
	if not o.ok:
		if not o.get("warned", false):
			o["warned"] = true
			_warn(o.wrong, o.get("hard", true))
			if o.get("hard", true):
				return
			return   # soft: a second press on the same choice accepts it
	if _s.has("on_choose"):
		(_s.on_choose as Callable).call(i)
	_advance_after(0.2)


func _rotate() -> void:
	if _s.is_empty() or not _s.has("rot"):
		return
	_s.rot = (int(_s.rot) + 1) % int(_s.get("turns_in_circle", 4))
	Sfx.play("flip")
	_place_obj(_s.get("offset", Vector3.ZERO))


# ---------------------------------------------------------------- input

func _gui_input(e: InputEvent) -> void:
	if _finished or _sub != null:
		return
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		world.orbit_input(e)      # pinch zoom
		accept_event()
		return
	if e is InputEventMouseButton:
		if e.button_index != MOUSE_BUTTON_LEFT:
			world.orbit_input(e)
			return
		_down = e.pressed
		_pos = e.position
		if e.pressed:
			_press_pos = e.position
			_orbiting = not _press(e.position)
			if _orbiting:
				world.orbit_input(e)
		else:
			if _orbiting:
				world.orbit_input(e)
			else:
				_release(e.position)
			_orbiting = false
		accept_event()
	elif e is InputEventMouseMotion and _down:
		var prev := _pos
		_pos = e.position
		if _orbiting:
			world.orbit_input(e)
		else:
			_drag(prev, e.position)
		accept_event()


func _sp(v: Vector3) -> Vector2:
	return world.screen_point(v)


func _nearest(p: Vector2, r: float) -> int:
	var best := -1
	var bd := r
	var tg: Array = _s.get("targets", [])
	for k in tg.size():
		if tg[k].get("done", false):
			continue
		var d := p.distance_to(_sp(tg[k].p))
		if d < bd:
			bd = d
			best = k
	return best


func _press(p: Vector2) -> bool:
	if _s.is_empty() or _wait >= 0.0:
		return false
	match str(_s.type):
		"tap":
			var i := _nearest(p, 62.0)
			if i < 0:
				return false
			_tap(i)
			return true
		"hold":
			_grab = _nearest(p, 78.0)
			return _grab >= 0
		"twist":
			_grab = _nearest(p, 130.0)
			if _grab >= 0:
				_s.ang = (p - _sp(_s.targets[_grab].p)).angle()
			return _grab >= 0
		"swipe":
			if p.distance_to(_reach(_sp(_s.p))) < 110.0:
				_grab = 0
				return true
		"drag":
			if p.distance_to(_obj_screen()) < 130.0 or p.distance_to(_obj_screen() + Vector2(0, 60)) < 90.0:
				_grab = 0
				Sfx.play("pop")
				return true
		"plug":
			if _s.phase == "push":
				if p.distance_to(_sp(_s.p)) < 100.0:
					_grab = 0
					return true
				return false
			for k in _s.tray.size():
				if _tray_rect(k).has_point(p):
					_grab = k
					Sfx.play("pop")
					return true
		"front":
			for k in _s.plugs.size():
				var pl: Dictionary = _s.plugs[k]
				if not pl.done and _front_plug_rect(k).grow(12).has_point(p):
					_grab = k
					return true
			return true   # the board overlay is modal: no orbiting under it
	return false


func _drag(prev: Vector2, p: Vector2) -> void:
	if _grab < 0 or _wait >= 0.0:
		return
	match str(_s.type):
		"swipe":
			var a := _sp(_s.p)
			var dir := (_sp(_s.to) - a).normalized()
			if dir == Vector2.ZERO:
				dir = Vector2.UP
			var v := clampf((p - _press_pos).dot(dir) / float(_s.get("len", 130.0)), 0.0, 1.0)
			if int(v * 4.0) != int(float(_s.v) * 4.0):
				Sfx.play_pitch("flip", 0.8 + v * 0.5)
			_s.v = v
			(_s.anim as Callable).call(v)
		"twist":
			var tg: Dictionary = _s.targets[_grab]
			var c := _sp(tg.p)
			var a2 := (p - c).angle()
			var da := wrapf(a2 - float(_s.ang), -PI, PI)
			_s.ang = a2
			if p.distance_to(c) < 18.0:
				return
			var before: float = tg.get("v", 0.0)
			tg["v"] = minf(1.0, before + absf(da) / (TAU * float(_s.get("turns", 1.0))))
			if int(tg.v * 8.0) != int(before * 8.0):
				Sfx.play_pitch("screw", randf_range(0.9, 1.15))
			if _s.has("anim"):
				(_s.anim as Callable).call(_grab, tg.v)
			if tg.v >= 1.0:
				_target_done(_grab)
		"drag":
			_follow(p)
		"front":
			pass


func _release(p: Vector2) -> void:
	if _s.is_empty() or _wait >= 0.0:
		_grab = -1
		return
	var g := _grab
	_grab = -1
	if g < 0:
		return
	match str(_s.type):
		"hold":
			if _s.get("torque", false):
				var tg: Dictionary = _s.targets[g]
				var v: float = tg.get("v", 0.0)
				if v >= 0.7 and v < 1.0:
					_target_done(g)
		"swipe":
			if float(_s.v) >= 0.85:
				_s.v = 1.0
				(_s.anim as Callable).call(1.0)
				_advance_after(0.3)
			else:
				_s.v = 0.0
				(_s.anim as Callable).call(0.0)
		"drag":
			_drop(p)
		"plug":
			if _s.phase == "push":
				if float(_s.push) < 1.0 and _s.kind == "12v" and float(_s.push) > 0.35:
					_warn("FL_12V_GAP")
				_s.push = 0.0
				return
			if p.distance_to(_sp(_s.p)) < 120.0:
				if _s.tray[g] == _s.kind:
					_s.phase = "push"
					Sfx.play("flip")
					_set_hint(tr("FL_PUSH_12V" if _s.kind == "12v" else "FL_PUSH"))
				else:
					var pair := [_s.kind, _s.tray[g]]
					_warn("FL_PLUG_CPU_PCIE" if pair.has("eps") and pair.has("pcie") else "FL_PLUG_WRONG")
		"front":
			_front_drop(g, p)


func _tap(i: int) -> void:
	var tg: Dictionary = _s.targets[i]
	if not tg.get("ok", true):
		_warn(tg.get("wrong", _s.get("wrong", "FL_WRONG_SPOT")), tg.get("hard", true))
		return
	Sfx.play("click")
	_target_done(i)


func _target_done(i: int) -> void:
	var tg: Dictionary = _s.targets[i]
	if tg.get("done", false):
		return
	tg["done"] = true
	_grab = -1
	Sfx.play("snap")
	Sfx.vibrate(20)
	if _s.has("on_hit"):
		(_s.on_hit as Callable).call(i)
	if _s.get("cross", false):
		var order: Array = _s.get("order", [])
		order.append(i)
		_s["order"] = order
		if order.size() == 2 and not (mini(order[0], order[1]) == 0 and maxi(order[0], order[1]) == 1) \
				and not (mini(order[0], order[1]) == 2 and maxi(order[0], order[1]) == 3):
			_flags["order"] = false
			_warn("FL_CROSS", false)
	var need: int = _s.get("need", _s.targets.filter(func(x): return x.get("ok", true)).size())
	if _s.targets.filter(func(x): return x.get("done", false)).size() >= need:
		_advance_after(0.3)


# ---------------------------------------------------------------- drag objects

## Positions the carried object at `offset` from its seat, turned by the chosen rotation.
func _place_obj(offset: Vector3) -> void:
	_s["offset"] = offset
	var obj: Node3D = _s.get("obj")
	if obj == null:
		return
	var anchor: Vector3 = _s.anchor
	var turn := Basis(_s.get("axis", Vector3.BACK), int(_s.get("rot", 0)) * TAU / int(_s.get("turns_in_circle", 4)))
	obj.transform = Transform3D(Basis(), anchor + offset) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(), -anchor)


func _obj_screen() -> Vector2:
	return _reach(_sp((_s.anchor as Vector3) + (_s.get("offset", Vector3.ZERO) as Vector3)))


## Keeps a grab point inside the screen and above the bottom bar, so no step can be a dead end.
func _reach(p: Vector2) -> Vector2:
	if size.x < 200.0 or size.y < 400.0:
		return p
	return p.clamp(Vector2(60, 200), size - Vector2(60, 170))


func _drop_screen() -> Vector2:
	return Vector2(size.x * 0.5, size.y - 190) if _s.get("to_box", false) else _sp(_s.anchor)


## The object follows the finger (a bit above it), sinking to the seat depth as it gets close.
func _follow(p: Vector2) -> void:
	var at := p + Vector2(0, -55)
	var from_cam: Vector3 = world.cam.global_position
	var fwd: Vector3 = -world.cam.global_transform.basis.z
	var seat: Vector3 = world.pc_root.to_global(_s.anchor)
	var start: Vector3 = world.pc_root.to_global((_s.anchor as Vector3) + (_s.start as Vector3))
	var closeness := clampf(1.0 - at.distance_to(_drop_screen()) / 260.0, 0.0, 1.0)
	var depth := (start - from_cam).dot(fwd)
	if not _s.get("to_box", false):
		depth = lerpf(depth, (seat - from_cam).dot(fwd), closeness)
	var dir: Vector3 = world.cam.project_ray_normal(at)
	var origin: Vector3 = world.cam.project_ray_origin(at)
	var hit := origin + dir * (depth / maxf(0.2, dir.dot(fwd)))
	_place_obj(world.pc_root.to_local(hit) - (_s.anchor as Vector3))


func _drop(p: Vector2) -> void:
	var at := p + Vector2(0, -55)
	var goal := _drop_screen()
	var r := 140.0 if _s.get("to_box", false) else 95.0
	if at.distance_to(goal) < r or _obj_screen().distance_to(goal) < r:
		if _s.has("rot") and int(_s.rot) != 0:
			_warn(_s.rot_key)
			if not _s.is_empty() and _s.has("on_bad_rot"):
				(_s.on_bad_rot as Callable).call()
			if not _s.is_empty():
				_place_obj(_s.start)
			return
		Sfx.play("box" if _s.get("to_box", false) else "snap")
		if _s.get("to_box", false):
			(_s.obj as Node3D).visible = false
		else:
			_place_obj(Vector3.ZERO)
		if _s.has("on_drop"):
			(_s.on_drop as Callable).call()
		_advance_after(0.3)
	else:
		_place_obj(_s.start)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_t += delta
	if _finished:
		return
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_next()
		queue_redraw()
		return
	if _warn_t > 0.0:
		_warn_t -= delta
		if _warn_t <= 0.0 and not _s.is_empty():
			_set_hint(_step_text())
	if not _s.is_empty() and _down and _grab >= 0 and not _orbiting:
		if _s.type == "hold":
			var tg: Dictionary = _s.targets[_grab]
			var before: float = tg.get("v", 0.0)
			tg["v"] = before + delta * float(_s.get("rate", 1.3))
			if int(tg.v * 7.0) != int(before * 7.0):
				Sfx.play_pitch(_s.get("sound", "screw"), randf_range(0.9, 1.1))
			if _s.has("anim"):
				(_s.anim as Callable).call(_grab, minf(1.0, tg.v))
			if tg.v >= 1.0:
				if _s.get("torque", false):
					tg["v"] = 0.35
					_grab = -1
					_warn("FL_OVERTIGHT")
				else:
					tg["v"] = 1.0
					_target_done(_grab)
		elif _s.type == "plug" and _s.phase == "push":
			var was: float = _s.push
			_s.push = was + delta * 1.1
			if int(_s.push * 5.0) != int(was * 5.0):
				Sfx.play_pitch("click", 0.6 + float(_s.push))
			if _s.has("anim"):
				(_s.anim as Callable).call(0, minf(1.0, _s.push))
			if _s.push >= 1.0:
				_s.push = 1.0
				_grab = -1
				Sfx.vibrate(30)
				(_s.on_done as Callable).call()
				_advance_after(0.35)
	queue_redraw()


# ---------------------------------------------------------------- finishing

func _sync_world() -> void:
	world.hold = false
	world.refresh_pc(pc)
	world.hold = true


func _commit() -> void:
	if _committed:
		return
	_committed = true
	if kind == "install":
		# the guided job does the small things by itself: forget what the free bench noted about them
		var loose_key: Array = {"mb": ["case", "st"], "gpu": ["case", "cov"], "sto": ["mb", "sink"], "ram": ["mb", "rl"], "cpu": ["mb", "lever"]}.get(cat, [])
		if not loose_key.is_empty() and (pc.flags as Dictionary).has(loose_key[0]):
			(pc.flags[loose_key[0]] as Dictionary).erase(loose_key[1])
		if cat == "cpu" and (pc.flags as Dictionary).has("mb"):
			(pc.flags.mb as Dictionary).erase("plate")
		Game.install(pc, inst, _flags.duplicate())
		if cat == "cool":
			var q: float = _flags.get("q", 0.8)
			pc.flags.get("cool", {}).erase("q")
			if Game.has_method("set_paste"):
				Game.call("set_paste", pc, q)
		if _flags.get("pins_bent", false):
			_bend_pins()
	elif kind == "remove":
		Game.uninstall(pc, cat)
	elif kind == "clean":
		Game.finish_clean(pc)
	_clear_temps()
	_sync_world()


## A forced or stuck CPU: bent pins on the CPU (PGA) or in the board socket (LGA).
func _bend_pins() -> void:
	var cpu: Dictionary = pc.parts.get("cpu", inst)
	if str(Data.parts[cpu.id].socket) in Data.PGA_SOCKETS:
		Game.set_fault(cpu, "cpu_pins")
	elif pc.parts.has("mb"):
		Game.set_fault(pc.parts.mb, "mb_pins")


func _finish() -> void:
	if _finished:
		return
	_commit()
	_finished = true
	UI.clear(_buttons)
	_bar.value = 1.0
	Sfx.play("win")
	Sfx.vibrate(40)
	_banner(tr("FL_DONE"), UI.GREEN)
	get_tree().create_timer(0.9).timeout.connect(func(): done.emit(true))


func _set_flag(c: String, key: String, value) -> void:
	if not pc.parts.has(c):
		return
	if not pc.flags.has(c):
		pc.flags[c] = {}
	if Game.has_method("set_flag"):
		Game.call("set_flag", pc, c, key, value)
	else:
		pc.flags[c][key] = value
		Game.pcs_changed.emit()


func _flag(c: String, key: String) -> bool:
	return bool((pc.get("flags", {}).get(c, {}) as Dictionary).get(key, false))


func _sys(key: String, def):
	var s: Dictionary = pc.get("sys", (pc.get("flags", {}) as Dictionary).get("sys", {}))
	return s.get(key, def)


# ---------------------------------------------------------------- temporary nodes

func _temp(n: Node3D) -> Node3D:
	if n.get_parent() == null:
		world.pc_root.add_child(n)
	_temps.append(n)
	return n


func _empty(at := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = at
	return _temp(n)


func _clear_temps() -> void:
	for n in _temps:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	_temps.clear()
	if world and is_instance_valid(world):
		var mb: Node3D = world.part_nodes.get("mb")
		if mb:
			for c in mb.get_children():
				if c.has_meta("hidden_by_flow"):
					c.visible = true
					c.remove_meta("hidden_by_flow")


## The board's own animated bit (lever, plate, latch) or a temporary one when the model has none.
func _bit(name: String, at: Vector3, build: Callable) -> Node3D:
	var mb: Node3D = world.part_nodes.get("mb")
	if mb:
		var n: Node = mb.get_node_or_null(name)
		if n:
			return n
	var t := _empty(at)
	build.call(t)
	return t


func _part(id: String, c: String) -> Node3D:
	var n := _temp(world.make_part(id, c, pc))
	var it: Dictionary = inst if not inst.is_empty() else (pc.get("parts", {}) as Dictionary).get(c, {})
	world.style_part(n, c, id, it)
	return n


func _hide_part(c: String) -> void:
	var n: Node3D = world.part_nodes.get(c)
	if n:
		n.visible = false


func _cam(p: Vector3, d: float, yaw: float, pitch: float) -> Array:
	return [p, d, yaw, pitch]


func _screw_node(p: Vector3, axis: Vector3, r := 0.0055) -> Node3D:
	var holder := _empty()
	Geo.screw(holder, p, axis, r, Color("e6e9ef"))
	return holder.get_child(0)


## Turning and sinking (or backing out) a screw during a hold / twist.
func _turn_screw(n: Node3D, v: float, out: bool) -> void:
	if not n.has_meta("base"):
		n.set_meta("base", n.transform)
	var b: Transform3D = n.get_meta("base")
	var axis := b.basis.z.normalized()
	var depth := v if out else 1.0 - v
	n.transform = Transform3D(Basis(axis, v * TAU * 2.0 * (1.0 if out else -1.0)) * b.basis, b.origin + axis * (depth * 0.008))


func _screws_step(points: Array, axis: Vector3, out: bool, cam: Array, text: String, extra := {}) -> Dictionary:
	var nodes: Array = []
	var targets: Array = []
	for p in points:
		targets.append({"p": p})
	var s := {"type": "hold", "text": text, "cam": cam, "targets": targets, "nodes": nodes}
	s["enter"] = func():
		for p in points:
			var n := _screw_node(p, axis)
			_turn_screw(n, 0.0, out)
			nodes.append(n)
	s["anim"] = func(i: int, v: float): _turn_screw(nodes[i], v, out)
	s["on_hit"] = func(i: int):
		if out:
			nodes[i].visible = false
	s.merge(extra)
	return s


# ---------------------------------------------------------------- steps per part

func _make_steps() -> Array:
	match kind:
		"install":
			match cat:
				"case": return _install_case()
				"mb": return _install_mb()
				"cpu": return _install_cpu()
				"cool": return _install_cool()
				"ram": return _install_ram()
				"gpu": return _install_gpu()
				"sto": return _install_sto()
				"psu": return _install_psu()
		"remove":
			match cat:
				"case": return _remove_case()
				"mb": return _remove_mb()
				"cpu": return _remove_cpu()
				"cool": return _remove_cool()
				"ram": return _remove_ram()
				"gpu": return _remove_gpu()
				"sto": return _remove_sto()
				"psu": return _remove_psu()
		"cables":
			return _cable_steps()
		"front":
			return [_front_step()]
	return []


func _drag_step(obj: Callable, anchor: Vector3, start: Vector3, cam: Array, text: String, extra := {}) -> Dictionary:
	var s := {"type": "drag", "text": text, "cam": cam, "anchor": anchor, "start": start}
	s["enter"] = func():
		s["obj"] = obj.call()
		_place_obj(s.start)
	s.merge(extra)
	return s


func _swipe_step(p: Vector3, to: Vector3, cam: Array, text: String, anim: Callable, extra := {}) -> Dictionary:
	var s := {"type": "swipe", "text": text, "cam": cam, "p": p, "to": to, "v": 0.0, "anim": anim}
	s.merge(extra)
	return s


func _plug_step(plug_kind: String, at: Vector3, cam: Array, text: String, on_done: Callable) -> Dictionary:
	var tray: Array = {"atx": ["atx", "eps", "pcie"], "eps": ["eps", "pcie", "sata_p"], "pcie": ["pcie", "eps", "sata_p"],
		"12v": ["12v", "pcie", "eps"], "sata_p": ["sata_p", "sata_d", "fan"], "sata_d": ["sata_d", "sata_p", "fan"]}[plug_kind]
	tray = tray.duplicate()
	for i in range(tray.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp = tray[i]
		tray[i] = tray[j]
		tray[j] = tmp
	var s := {"type": "plug", "kind": plug_kind, "p": at, "cam": cam, "text": text, "tray": tray, "phase": "pick", "push": 0.0}
	s["on_done"] = func():
		Sfx.play("snap")
		on_done.call()
		world.refresh_extras()
	return s


func _atx_step() -> Dictionary:
	return _plug_step("atx", Geo.ATX + Vector3(0, 0, 0.012), _cam(Geo.ATX, 0.24, 0.3, 0.2), "FL_PLUG_ATX", func(): _set_flag("psu", "atx", true))


func _eps_step() -> Dictionary:
	return _plug_step("eps", Geo.EPS + Vector3(0, 0, 0.012), _cam(Geo.EPS, 0.24, 0.1, 0.3), "FL_PLUG_EPS", func(): _set_flag("psu", "eps", true))


func _gpu_plug_step(gid: String) -> Dictionary:
	var p: Dictionary = Data.parts[gid]
	var at: Vector3 = Geo.gpu_power_at(p) + Vector3(0, 0.008, 0)
	var k := "12v" if Geo.is_12v(gid, p) else "pcie"
	return _plug_step(k, at, _cam(at, 0.27, 0.25, 0.5), "FL_PLUG_GPU", func(): _set_flag("gpu", "power", true))


func _sata_at(part_id: String) -> Vector3:
	return Vector3(Geo.DRIVE.x + (0.075 if str(Data.parts[part_id].get("kind", "")) == "hdd" else 0.052), 0.032, 0.0)


func _sata_steps(part_id: String, has_mb: bool, has_psu: bool) -> Array:
	var out: Array = []
	var got := {"d": false, "p": false}
	var drive := _sata_at(part_id)
	var mark := func(key: String):
		got[key] = true
		if (got.d or not has_mb) and (got.p or not has_psu) and has_mb and has_psu:
			_set_flag("sto", "cable", true)
	if has_mb:
		out.append(_plug_step("sata_d", drive + Vector3(0, 0, 0.014), _cam(drive, 0.3, 0.75, 0.55), "FL_PLUG_SATA_D", func(): mark.call("d")))
	if has_psu:
		out.append(_plug_step("sata_p", drive + Vector3(0, 0, -0.016), _cam(drive, 0.3, 0.75, 0.55), "FL_PLUG_SATA_P", func(): mark.call("p")))
	return out


func _unplug_step(at: Vector3, pull: Vector3, cam: Array, text: String, off: Callable) -> Dictionary:
	var held := {"n": null}
	return _swipe_step(at, at + pull, cam, text, func(v: float):
		if held.n == null:
			var n := _empty()
			Geo.box(n, Vector3(0.016, 0.022, 0.012), at, Geo.mat(Color("2c2f36"), 0.5))
			held.n = n
			off.call()
			world.refresh_extras()
		(held.n as Node3D).position = pull * v * 0.8
		(held.n as Node3D).visible = v > 0.0, {"len": 120.0})


# --- case

## The two thumb screws at the rear corners of the side panel.
func _case_thumbs(out: bool) -> Dictionary:
	var pts := [Vector3(0.2015, 0.047, 0.113), Vector3(0.2015, 0.44, 0.113)]
	var nodes: Array = []
	var s := {"type": "twist", "text": "FL_CASE_THUMBS" if out else "FL_CASE_THUMBS_IN", "turns": 1.0,
		"cam": _cam(Vector3(0.15, 0.245, 0.11), 0.86, 0.2, 0.08), "targets": [{"p": pts[0]}, {"p": pts[1]}], "ang": 0.0}
	s["enter"] = func():
		var c: Node3D = world.part_nodes.get("case")
		if c:
			var panel: Node3D = c.find_child("PANEL", true, false)
			if panel:
				panel.visible = out
		for p in pts:
			var n := _screw_node(p, Vector3.BACK, 0.009)
			_turn_screw(n, 0.0, out)
			nodes.append(n)
	s["anim"] = func(i: int, v: float): _turn_screw(nodes[i], v, out)
	s["on_hit"] = func(i: int):
		if out:
			nodes[i].visible = false
	return s


## The side panel as a separate temporary pane that slides off (out) or back on.
func _panel_slide(out: bool) -> Dictionary:
	var holder := {"n": null}
	var make := func():
		var id: String = inst.id if kind == "install" and cat == "case" else pc.parts.case.id
		var n := _empty(Vector3(0, 0, 0.11))     # hinge of the slide-off animation
		var pane: Node3D = world.panel_pane(id)
		pane.position = Vector3(0, 0, -0.11)
		n.add_child(pane)
		holder.n = n
		var c: Node3D = world.part_nodes.get("case")
		var own: Node3D = c.find_child("PANEL", true, false) if c else null
		if own:
			own.visible = false
	var anim := func(v: float):
		if holder.n == null:
			return
		var k := v if out else 1.0 - v
		(holder.n as Node3D).position = Vector3(k * 0.3, 0, 0.11 + k * 0.03)
		(holder.n as Node3D).rotation.y = -k * 0.25
	var s := _swipe_step(Vector3(0.0 if out else 0.16, 0.24, 0.12), Vector3(0.2 if out else -0.04, 0.24, 0.12),
		_cam(Vector3(0.05, 0.24, 0.0), 1.2, 0.3, 0.16), "FL_CASE_PANEL" if out else "FL_CASE_CLOSE", anim, {"len": 190.0})
	s["enter"] = func():
		make.call()
		anim.call(0.0)
	s["leave"] = func():
		if out and holder.n:
			(holder.n as Node3D).visible = false
	return s


func _install_case() -> Array:
	_flags = {"panel": false}
	var id: String = inst.id
	var obj := func() -> Node3D:
		var n := _part(id, "case")
		var panel: Node3D = n.find_child("PANEL", true, false)
		if panel:
			panel.visible = true
		return n
	return [
		_drag_step(obj, Vector3(0, 0.24, 0), Vector3(0.05, 0.2, 0.28), _cam(Vector3(0, 0.26, 0), 1.45, 0.3, 0.28), "FL_CASE_PLACE",
			{"on_drop": func(): world.show_ghost(id, "case", pc)}),
		{"type": "do", "fn": func(): _commit(); _set_flag("case", "panel", true); _sync_world()},
		_case_thumbs(true),
		_panel_slide(true),
		{"type": "do", "fn": func(): _set_flag("case", "panel", false); _sync_world()},
	]


func _remove_case() -> Array:
	var box := _drag_step(func() -> Node3D:
		_hide_part("case")
		return _part(pc.parts.case.id, "case"), Vector3(0, 0.24, 0), Vector3.ZERO, _cam(Vector3(0, 0.22, 0), 1.6, 0.35, 0.25), "FL_TO_BOX", {"to_box": true})
	return [box]


# --- motherboard

func _holes(matx: bool) -> Array:
	var out: Array = []
	for row in ([0, 1, 2] if matx else [0, 1, 3]):
		for hx in [Geo.HOLES_X[0], Geo.HOLES_X[2]]:
			out.append(Vector3(hx, Geo.HOLES_Y[row], MB_Z + 0.003))
	return out


func _install_mb() -> Array:
	_flags = {"screws": true}
	var id: String = inst.id
	var p: Dictionary = Data.parts[id]
	var matx: bool = str(p.get("form", "ATX")) == "mATX"
	var steps: Array = []
	# standoffs only where this board has holes
	var want: Array = _holes(matx)
	var targets: Array = []
	for row in 4:
		for hx in [Geo.HOLES_X[0], Geo.HOLES_X[2]]:
			var at := Vector3(hx, Geo.HOLES_Y[row], -0.09)
			var ok: bool = want.any(func(w): return absf(w.y - at.y) < 0.001 and absf(w.x - at.x) < 0.001)
			targets.append({"p": at, "ok": ok, "wrong": "FL_STANDOFF_SHORT"})
	var brass := Geo.mat(Color("d9a441"), 0.3, 0.9)
	steps.append({"type": "tap", "text": "FL_STANDOFFS", "args": {"form": "mATX" if matx else "ATX"}, "targets": targets, "board": matx,
		"cam": _cam(Vector3(0.076, 0.3, -0.09), 0.62, 0.12, 0.08),
		"on_hit": func(i: int):
			var n := _empty()
			var at: Vector3 = targets[i].p
			Geo.cyl(n, 0.0055, 0.016, Vector3(at.x, at.y, -0.09), "z", brass, 6)
			Geo.ring(n, 0.0022, 0.0042, Vector3(at.x, at.y, -0.0818), "z", Geo.mat(Color("3a3f49"), 0.4, 0.6))})
	# I/O shield (boards with a pre-mounted one skip it)
	if int(p.get("price", 0)) < 200:
		var shield_at := Vector3(0.212, 0.384, -0.058)
		var make_shield := func() -> Node3D:
			var n := _empty()
			Geo.box(n, Vector3(0.0016, 0.118, 0.044), shield_at, Geo.mat(Color("cfd4dc"), 0.25, 0.95))
			for k in 6:
				Geo.box(n, Vector3(0.0018, 0.012, 0.018), shield_at + Vector3(0, -0.045 + k * 0.018, -0.004), Geo.mat(Color("23262e"), 0.5))
			return n
		steps.append(_drag_step(make_shield, shield_at, Vector3(-0.12, -0.02, 0.05), _cam(Vector3(0.18, 0.37, -0.05), 0.36, -0.82, 0.12), "FL_IO"))
		var corners: Array = []
		for cy in [0.33, 0.438]:
			for cz in [-0.077, -0.04]:
				corners.append({"p": Vector3(0.21, cy, cz)})
		steps.append({"type": "tap", "text": "FL_IO_PRESS", "cam": _cam(Vector3(0.2, 0.384, -0.058), 0.27, -0.82, 0.12), "targets": corners,
			"on_hit": func(_i): Sfx.play_pitch("snap", 1.3)})
	# board into the case, then screws with a torque limit
	var centre := Vector3(0.076, 0.29, MB_Z)
	var board := func() -> Node3D:
		world.show_ghost(id, "mb", pc)
		return _part(id, "mb")
	steps.append(_drag_step(board, centre, Vector3(-0.04, -0.03, 0.2), _cam(Vector3(0.076, 0.29, -0.04), 0.8, 0.2, 0.12), "FL_MB_PLACE",
		{"on_drop": func(): world.hide_ghost()}))
	steps.append(_screws_step(_holes(matx), Vector3.BACK, false, _cam(Vector3(0.076, 0.3, -0.07), 0.6, 0.15, 0.12), "FL_MB_SCREWS", {"torque": true, "rate": 0.85}))
	steps.append({"type": "do", "fn": _commit})
	if pc.parts.has("psu"):
		steps.append(_atx_step())
		steps.append(_eps_step())
	return steps


func _remove_mb() -> Array:
	var steps: Array = []
	if _flag("psu", "atx"):
		steps.append(_unplug_step(Geo.ATX + Vector3(0, 0, 0.012), Vector3(-0.03, 0.02, 0.05), _cam(Geo.ATX, 0.26, 0.3, 0.2), "FL_UNPLUG", func(): _set_flag("psu", "atx", false)))
	if _flag("psu", "eps"):
		steps.append(_unplug_step(Geo.EPS + Vector3(0, 0, 0.012), Vector3(0, 0.02, 0.06), _cam(Geo.EPS, 0.26, 0.1, 0.3), "FL_UNPLUG", func(): _set_flag("psu", "eps", false)))
	var matx: bool = str(Data.parts[pc.parts.mb.id].get("form", "ATX")) == "mATX"
	steps.append(_screws_step(_holes(matx), Vector3.BACK, true, _cam(Vector3(0.076, 0.3, -0.07), 0.6, 0.15, 0.12), "FL_MB_UNSCREW", {"rate": 1.4}))
	steps.append(_drag_step(func() -> Node3D:
		_hide_part("mb")
		return _part(pc.parts.mb.id, "mb"), Vector3(0.076, 0.29, MB_Z), Vector3.ZERO, _cam(Vector3(0.076, 0.27, -0.03), 0.9, 0.3, 0.2), "FL_TO_BOX", {"to_box": true}))
	return steps


# --- processor

func _lever_step(open: bool, text: String) -> Dictionary:
	var lever := {"n": null}
	var tip := Geo.LEVER_PIVOT + Vector3(0.006, 0.048, 0.004)
	var opened := Geo.LEVER_PIVOT + Vector3(0.006, -0.016, 0.048)
	var s := _swipe_step(tip if open else opened, opened if open else tip, _cam(SOCKET + Vector3(0.01, -0.02, 0), 0.19, 0.35, 0.32), text,
		func(v: float):
			if lever.n:
				(lever.n as Node3D).rotation.x = (v if open else 1.0 - v) * 1.9)
	s["enter"] = func(): lever.n = _bit("lever", Geo.LEVER_PIVOT, Geo.socket_lever)
	return s


func _plate_step(open: bool, text: String) -> Dictionary:
	var plate := {"n": null}
	var low := Geo.PLATE_PIVOT + Vector3(0, -0.056, 0.006)
	var high := Geo.PLATE_PIVOT + Vector3(0, 0.0, 0.052)
	var s := _swipe_step(low if open else high, high if open else low, _cam(SOCKET + Vector3(0, 0.01, 0), 0.2, 0.3, 0.3), text,
		func(v: float):
			if plate.n:
				(plate.n as Node3D).rotation.x = -(v if open else 1.0 - v) * 1.75)
	s["enter"] = func(): plate.n = _bit("plate", Geo.PLATE_PIVOT, Geo.load_plate)
	return s


func _install_cpu() -> Array:
	_flags = {"ok": true}
	var id: String = inst.id
	var p: Dictionary = Data.parts[id]
	var pga: bool = str(p.socket) in Data.PGA_SOCKETS
	var steps: Array = [_lever_step(true, "FL_CPU_LEVER")]
	if not pga:
		steps.append(_plate_step(true, "FL_CPU_PLATE"))
	var anchor := Vector3(SOCKET.x, SOCKET.y, Geo.cpu_z0(p))
	var tries := {"n": 0}
	var cpu := func() -> Node3D:
		world.show_ghost(id, "cpu", pc)
		return _part(id, "cpu")
	var place := _drag_step(cpu, anchor, Vector3(-0.012, 0.03, 0.055), _cam(SOCKET + Vector3(0, 0.008, 0.02), 0.2, 0.16, 0.22),
		"FL_CPU_PGA" if pga else "FL_CPU_LGA", {"rot": 1 + _rng.randi() % 3, "rot_key": "FL_CPU_KEY", "axis": Vector3.BACK,
		"on_drop": func(): world.hide_ghost()})
	place["on_bad_rot"] = func():
		tries.n += 1
		if tries.n >= 2:
			_flags["ok"] = false
			_flags["pins_bent"] = true
			_set_hint(tr("FL_CPU_BENT"), UI.DANGER)
			Sfx.play("bad")
	steps.append(place)
	if not pga:
		steps.append(_plate_step(false, "FL_CPU_CLOSE"))
	steps.append(_lever_step(false, "FL_CPU_LOCK"))
	return steps


func _remove_cpu() -> Array:
	var p: Dictionary = Data.parts[pc.parts.cpu.id]
	var pga: bool = str(p.socket) in Data.PGA_SOCKETS
	var steps: Array = [_lever_step(true, "FL_CPU_LEVER")]
	if not pga:
		steps.append(_plate_step(true, "FL_CPU_PLATE"))
	steps.append(_drag_step(func() -> Node3D:
		_hide_part("cpu")
		return _part(pc.parts.cpu.id, "cpu"), Vector3(SOCKET.x, SOCKET.y, Geo.cpu_z0(p)), Vector3.ZERO,
		_cam(SOCKET + Vector3(0, -0.01, 0.02), 0.26, 0.25, 0.25), "FL_CPU_OUT", {"to_box": true}))
	if not pga:
		steps.append(_plate_step(false, "FL_CPU_CLOSE"))
	steps.append(_lever_step(false, "FL_CPU_LOCK"))
	return steps


# --- cooler

func _cooler_screws() -> Array:
	var out: Array = []
	for o in [Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1)]:
		out.append(Vector3(SOCKET.x + o.x * 0.037, SOCKET.y + o.y * 0.037, MB_Z + 0.03))
	return out


func _install_cool() -> Array:
	var id: String = inst.id
	var p: Dictionary = Data.parts[id]
	var k: String = str(p.get("kind", "tower"))
	_flags = {"film": false, "fan": false, "order": true, "paste": true, "q": 0.85 if k == "stock" else 0.9}
	var steps: Array = []
	var base := Vector3(SOCKET.x, SOCKET.y, SOCKET.z + 0.012)
	if k != "stock":
		steps.append(_film_step(id))
	if k == "tower" or k == "dual":
		steps.append({"type": "paste", "text": "FL_COOL_PASTE"})
	var cool := func() -> Node3D:
		world.show_ghost(id, "cool", pc)
		return _part(id, "cool")
	var place := _drag_step(cool, base + Vector3(0, 0, 0.05), Vector3(0.0, -0.05, 0.2),
		_cam(SOCKET + Vector3(-0.01, 0, 0.03), 0.48, 0.3, 0.22), "FL_COOL_STOCK" if k == "stock" else "FL_COOL_PLACE",
		{"on_drop": func(): world.hide_ghost()})
	if k == "tower" or k == "dual":
		place.merge({"rot": _rng.randi() % 2, "turns_in_circle": 2, "axis": Vector3.BACK, "rot_key": "FL_COOL_AIR"})
	steps.append(place)
	var screws := _screws_step(_cooler_screws(), Vector3.BACK, false, _cam(SOCKET + Vector3(0, 0, 0.0), 0.34, 0.12, 0.2),
		"FL_COOL_PINS" if k == "stock" else "FL_COOL_SCREWS", {"cross": true, "rate": 1.3, "sound": "click" if k == "stock" else "screw"})
	steps.append(screws)
	steps.append({"type": "tap", "text": "FL_COOL_FAN", "cam": _cam(Geo.FAN_CPU + Vector3(-0.02, -0.01, 0), 0.24, 0.1, 0.42),
		"targets": [{"p": Geo.FAN_CPU + Vector3(0, 0, 0.004), "ok": true, "label": "CPU_FAN"}, {"p": Geo.FAN_SYS + Vector3(0, 0, 0.004), "ok": false, "label": "SYS_FAN", "wrong": "FL_FAN_SYS"}],
		"need": 1, "on_hit": func(_i): _flags["fan"] = true})
	return steps


## The cooler is turned over in front of the camera: peel the protective film off its base.
func _film_step(id: String) -> Dictionary:
	var at := Vector3(SOCKET.x - 0.02, SOCKET.y - 0.06, 0.12)
	var film := {"n": null}
	var anim := func(v: float):
		if film.n:
			var f: Node3D = film.n
			f.position = at + Vector3(-v * 0.04, v * 0.03, 0.004 + v * 0.03)
			f.rotation.y = -v * 1.3
			f.visible = v < 1.0
	var s := _swipe_step(at + Vector3(0.018, -0.018, 0.004), at + Vector3(-0.05, 0.04, 0.004), _cam(at, 0.17, 0.0, 0.05), "FL_FILM", anim, {"len": 170.0})
	s["enter"] = func():
		_hide_part("cool")
		var n := _part(id, "cool")
		var base := Vector3(SOCKET.x, SOCKET.y, SOCKET.z + 0.012)
		n.transform = Transform3D(Basis(Vector3.UP, PI), at - Basis(Vector3.UP, PI) * base)
		var f := _empty(at + Vector3(0, 0, 0.004))
		Geo.box(f, Vector3(0.042, 0.042, 0.0006), Vector3.ZERO, Geo.mat(Color(0.35, 0.65, 1.0, 0.55), 0.1, 0.3))
		Geo.box(f, Vector3(0.012, 0.009, 0.0007), Vector3(0.024, -0.022, 0), Geo.mat(Color("2f8cff"), 0.3))
		Geo.text3d(f, "PEEL", Vector3(0, 0, 0.0008), 0.008, Color.WHITE)
		film.n = f
		s["cooler"] = n
	s["skip"] = {"text": "FL_FILM_SKIP", "cb": func():
		if not s.get("warned", false):
			s["warned"] = true
			_warn("FL_FILM_WARN", false)
			return
		_flags["film"] = true
		_advance_after(0.1)}
	s["leave"] = func():
		if s.get("cooler"):
			(s.cooler as Node3D).visible = false
		if film.n:
			(film.n as Node3D).visible = false
	return s


func _remove_cool() -> Array:
	return [{"type": "cpu3d", "text": "FL_COOL_OFF", "enter": func(): _run_cpu3d("remove")}]


# --- memory

func _stick(id: String, x: float) -> Node3D:
	var n := _temp(world.ram_stick(id, x))
	for l in n.find_children("*", "Label3D", true, false):
		l.visible = false
	return n


func _latch(i: int, top: bool) -> Node3D:
	return _bit("latch_%s%d" % ["t" if top else "b", i], Vector3(Geo.RAM_X[i], Geo.RAM_Y1 if top else Geo.RAM_Y0, MB_Z + 0.006),
		func(n): Geo.ram_latch(n, top))


func _open_latch(i: int, top: bool, v: float) -> void:
	_latch(i, top).rotation.x = (-0.6 if top else 0.6) * v


static func _stick_count(p: Dictionary) -> int:
	return int(p.get("sticks", 1 if int(p.get("gb", 16)) <= 8 else 2))


func _install_ram() -> Array:
	var id: String = inst.id
	var sticks := _stick_count(Data.parts[id])
	var one := sticks == 1
	_flags = {"dual": not one}
	var chosen: Array = []
	var names := ["A1", "A2", "B1", "B2"]
	var steps: Array = []
	var slot_targets: Array = []
	for i in 4:
		slot_targets.append({"p": Vector3(Geo.RAM_X[i], Geo.RAM_Y1 - 0.012 - (i % 2) * 0.03, MB_Z + 0.008), "label": names[i]})
	var pick := {"type": "tap", "text": "FL_RAM_SLOT1" if one else "FL_RAM_SLOTS", "cam": _cam(Vector3(0.035, 0.37, MB_Z), 0.3, 0.05, 0.12),
		"targets": slot_targets, "need": sticks}
	pick["on_hit"] = func(i: int):
		chosen.append(i)
		if chosen.size() < sticks:
			return
		chosen.sort()
		if one:
			if not chosen[0] in [1, 3]:
				_warn("FL_RAM_A2", false)
		elif (chosen[0] < 2) == (chosen[1] < 2):
			# both sticks on one channel
			if not pick.get("warned", false):
				pick["warned"] = true
				_warn("FL_RAM_ONE_CHANNEL")
				for tg in slot_targets:
					tg["done"] = false
				chosen.clear()
				return
			_flags["dual"] = false
		elif chosen != [1, 3]:
			_warn("FL_RAM_A2", false)
	steps.append(pick)
	var open := {"type": "tap", "text": "FL_RAM_LATCH", "cam": _cam(Vector3(0.035, 0.37, MB_Z), 0.3, 0.3, 0.2), "targets": [], "need": 0}
	open["enter"] = func():
		var tg: Array = []
		for i in chosen:
			for top in [true, false]:
				tg.append({"p": Vector3(Geo.RAM_X[i], Geo.RAM_Y1 + 0.004 if top else Geo.RAM_Y0 - 0.004, MB_Z + 0.014), "slot": i, "top": top})
		open["targets"] = tg
		open["need"] = tg.size()
	open["on_hit"] = func(k: int):
		var tg: Dictionary = open.targets[k]
		_open_latch(tg.slot, tg.top, 1.0)
		Sfx.play("flip")
	steps.append(open)
	var carried: Array = []
	for k in sticks:
		var slot_index: int = k
		var s := _drag_step(func() -> Node3D: return null, Vector3.ZERO, Vector3(-0.055 - k * 0.012, 0.012, 0.075),
			_cam(Vector3(0.02, 0.37, MB_Z + 0.03), 0.42, 0.45, 0.2), "FL_RAM_PUT",
			{"rot": _rng.randi() % 2, "turns_in_circle": 2, "axis": Vector3.BACK, "rot_key": "FL_RAM_NOTCH"})
		s["enter"] = func():
			var x: float = Geo.RAM_X[chosen[slot_index]]
			s["anchor"] = Vector3(x, (Geo.RAM_Y0 + Geo.RAM_Y1) * 0.5, MB_Z + 0.022)
			var n := _stick(id, x)
			s["obj"] = n
			carried.append(n)
			_place_obj(s.start)
		s["on_drop"] = func(): (carried[-1] as Node3D).position.z += 0.006
		steps.append(s)
	var press := {"type": "hold", "text": "FL_RAM_PRESS", "cam": _cam(Vector3(0.035, 0.37, MB_Z), 0.33, 0.2, 0.2), "targets": [], "rate": 1.6, "sound": "click"}
	press["enter"] = func():
		var tg: Array = []
		for k in chosen.size():
			var x: float = Geo.RAM_X[chosen[k]]
			tg.append({"p": Vector3(x, Geo.RAM_Y1 - 0.014 - k * 0.012, MB_Z + 0.042), "stick": k, "top": true})
			tg.append({"p": Vector3(x, Geo.RAM_Y0 + 0.014 + k * 0.012, MB_Z + 0.042), "stick": k, "top": false})
		press["targets"] = tg
	press["on_hit"] = func(i: int):
		var tg: Dictionary = press.targets[i]
		_open_latch(chosen[tg.stick], tg.top, 0.0)
		var n: Node3D = carried[tg.stick]
		n.position.z = maxf(0.0, n.position.z - 0.003)
		Sfx.play_pitch("snap", 1.2)
		Sfx.vibrate(35)
	steps.append(press)
	return steps


func _remove_ram() -> Array:
	var id: String = pc.parts.ram.id
	var chosen: Array = [1, 3] if _flag("ram", "dual") else [0, 1]
	if _stick_count(Data.parts[id]) == 1:
		chosen = [1]
	var sticks: Array = []
	var tg: Array = []
	for i in chosen:
		for top in [true, false]:
			tg.append({"p": Vector3(Geo.RAM_X[i], Geo.RAM_Y1 + 0.004 if top else Geo.RAM_Y0 - 0.004, MB_Z + 0.014), "slot": i, "top": top})
	var open := {"type": "tap", "text": "FL_RAM_LATCH_OUT", "cam": _cam(Vector3(0.035, 0.37, MB_Z), 0.3, 0.3, 0.2), "targets": tg}
	open["enter"] = func():
		_hide_part("ram")
		for i in chosen:
			sticks.append(_stick(id, Geo.RAM_X[i]))
	open["on_hit"] = func(k: int):
		_open_latch(tg[k].slot, tg[k].top, 1.0)
		var j: int = chosen.find(tg[k].slot)
		(sticks[j] as Node3D).position.z += 0.0028
	var steps: Array = [open]
	for k in chosen.size():
		var idx: int = k
		var s := _drag_step(func() -> Node3D: return sticks[idx], Vector3(Geo.RAM_X[chosen[k]], 0.37, MB_Z + 0.022), Vector3(0, 0, 0.006),
			_cam(Vector3(0.02, 0.36, MB_Z + 0.03), 0.42, 0.45, 0.2), "FL_RAM_OUT", {"to_box": true})
		steps.append(s)
	return steps


# --- video card

func _cover_pts() -> Array:
	return [Vector3(0.208, Geo.COVER_Y[0], 0.022), Vector3(0.208, Geo.COVER_Y[1], 0.022)]


func _latch_step(open: bool, text: String) -> Dictionary:
	var latch := {"n": null}
	var a := Geo.PCIE_LATCH + Vector3(-0.002, 0.004, 0.006)
	var b := Geo.PCIE_LATCH + Vector3(-0.022, -0.022, 0.006)
	var s := _swipe_step(a if open else b, b if open else a, _cam(Geo.PCIE_LATCH + Vector3(0.02, 0, 0), 0.22, 0.3, 0.45), text,
		func(v: float):
			if latch.n:
				(latch.n as Node3D).rotation.z = (v if open else 1.0 - v) * 0.7, {"len": 110.0})
	s["enter"] = func(): latch.n = _bit("pcie_latch", Geo.PCIE_LATCH, Geo.pcie_latch)
	return s


func _gpu_centre(p: Dictionary) -> Vector3:
	return Vector3(0.208 - Geo.gpu_length(p) * 0.5, 0.232, -0.022)


func _install_gpu() -> Array:
	var id: String = inst.id
	var p: Dictionary = Data.parts[id]
	_flags = {"screw": true, "power": not Geo.needs_power(p)}
	var steps: Array = []
	# take the two rear slot covers out
	var cov := _screws_step(_cover_pts(), Vector3.LEFT, true, _cam(Vector3(0.2, 0.218, 0.0), 0.3, -0.85, 0.22), "FL_GPU_COVERS", {"rate": 1.4})
	var cov_hit: Callable = cov.on_hit
	cov["on_hit"] = func(i: int):
		cov_hit.call(i)
		var c: Node3D = world.part_nodes.get("case")
		if c:
			var cover: Node3D = c.find_child("cover%d" % i, true, false)
			if cover:
				cover.visible = false
	steps.append(cov)
	steps.append(_latch_step(true, "FL_GPU_LATCH"))
	var card := func() -> Node3D:
		world.show_ghost(id, "gpu", pc)
		return _part(id, "gpu")
	steps.append(_drag_step(card, _gpu_centre(p), Vector3(-0.03, 0.035, 0.17), _cam(Vector3(0.07, 0.25, 0.0), 0.72, 0.22, 0.38), "FL_GPU_PUT",
		{"on_drop": func():
			world.hide_ghost()
			for n in _temps:
				if is_instance_valid(n) and n.get_meta("cat", "") == "gpu":
					n.position.z = 0.006}))
	steps.append({"type": "hold", "text": "FL_GPU_PRESS", "cam": _cam(Vector3(0.05, 0.25, -0.02), 0.5, 0.2, 0.42),
		"targets": [{"p": _gpu_centre(p) + Vector3(0, 0.022, 0.0)}], "rate": 1.2, "sound": "click",
		"on_hit": func(_i):
			for n in _temps:
				if is_instance_valid(n) and n.get_meta("cat", "") == "gpu":
					n.position.z = 0.0
			(_bit("pcie_latch", Geo.PCIE_LATCH, Geo.pcie_latch)).rotation.z = 0.0
			Sfx.play("snap")})
	steps.append(_screws_step([Vector3(0.205, 0.2705, 0.012)], Vector3.UP, false, _cam(Vector3(0.19, 0.26, 0.0), 0.26, -0.55, 0.55), "FL_GPU_SCREW", {"torque": true, "rate": 0.85}))
	steps.append({"type": "do", "fn": _commit})
	if Geo.needs_power(p) and pc.parts.has("psu"):
		steps.append(_gpu_plug_step(id))
	return steps


func _remove_gpu() -> Array:
	var id: String = pc.parts.gpu.id
	var p: Dictionary = Data.parts[id]
	var steps: Array = []
	if _flag("gpu", "power") and Geo.needs_power(p):
		var at: Vector3 = Geo.gpu_power_at(p) + Vector3(0, 0.01, 0)
		steps.append(_unplug_step(at, Vector3(-0.01, 0.05, 0.03), _cam(at, 0.28, 0.25, 0.5), "FL_UNPLUG", func(): _set_flag("gpu", "power", false)))
	steps.append(_screws_step([Vector3(0.205, 0.2705, 0.012)], Vector3.UP, true, _cam(Vector3(0.19, 0.26, 0.0), 0.26, -0.55, 0.55), "FL_GPU_UNSCREW", {"rate": 1.4}))
	steps.append(_latch_step(true, "FL_GPU_LATCH"))
	steps.append(_drag_step(func() -> Node3D:
		_hide_part("gpu")
		return _part(id, "gpu"), _gpu_centre(p), Vector3(0, 0, 0.004), _cam(Vector3(0.07, 0.25, 0.0), 0.72, 0.25, 0.35), "FL_GPU_OUT", {"to_box": true}))
	return steps


# --- storage

func _m2_sink_step(on: bool) -> Array:
	var holder := {"n": null}
	var sink_at := Geo.M2 + Vector3(0, 0, 0.006)
	var screw_at := Geo.M2 + Vector3(-0.036, 0, 0.011)
	var cam := _cam(Geo.M2, 0.2, 0.15, 0.3)
	var bit := func() -> Node3D:
		holder.n = _bit("m2sink", sink_at, func(n): Geo.m2_sink(n, Color("c23a34")))
		return holder.n
	if on:
		var put := _drag_step(func() -> Node3D:
			var n: Node3D = bit.call()
			n.visible = true
			var carry := _empty()
			Geo.m2_sink(Geo.node(carry, "", sink_at), Color("c23a34"))
			n.visible = false
			return carry, sink_at, Vector3(0, -0.045, 0.02), cam, "FL_M2_SINK_ON")
		put["on_drop"] = func():
			if holder.n:
				(holder.n as Node3D).visible = true
			(put.obj as Node3D).visible = false
		var tighten := _screws_step([screw_at], Vector3.BACK, false, cam, "FL_M2_SINK_SCREW", {"rate": 1.2})
		return [put, tighten]
	var unscrew := _screws_step([screw_at], Vector3.BACK, true, cam, "FL_M2_SINK_OFF", {"rate": 1.4})
	var lift := _swipe_step(sink_at, sink_at + Vector3(0, -0.03, 0.04), cam, "FL_M2_SINK_LIFT", func(v: float):
		if holder.n == null:
			bit.call()
		(holder.n as Node3D).position = sink_at + Vector3(0, -v * 0.03, v * 0.04)
		(holder.n as Node3D).visible = v < 1.0)
	return [unscrew, lift]


func _install_sto() -> Array:
	var id: String = inst.id
	var p: Dictionary = Data.parts[id]
	var k: String = str(p.get("kind", "ssd"))
	var steps: Array = []
	var cam := _cam(Geo.M2, 0.2, 0.15, 0.32)
	if k == "nvme":
		_flags = {"cable": true}
		steps.append_array(_m2_sink_step(false))
		var drive := {"n": null}
		var tilt := func(angle: float, lift: float):
			var n: Node3D = drive.n
			var hinge := Geo.M2 + Vector3(0.042, 0, 0)
			n.transform = Transform3D(Basis(), hinge + Vector3(0, 0, lift)) * Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO) * Transform3D(Basis(), -hinge)
		var insert := _drag_step(func() -> Node3D:
			world.show_ghost(id, "sto", pc)
			drive.n = _part(id, "sto")
			return drive.n, Geo.M2, Vector3(-0.036, 0.012, 0.025), _cam(Geo.M2 + Vector3(0.01, 0, 0), 0.22, -0.2, 0.3), "FL_M2_INSERT")
		insert["on_drop"] = func():
			world.hide_ghost()
			tilt.call(0.42, 0.0)
		steps.append(insert)
		steps.append(_swipe_step(Geo.M2 + Vector3(-0.034, 0, 0.034), Geo.M2 + Vector3(-0.034, -0.03, 0.0), cam, "FL_M2_PRESS",
			func(v: float): tilt.call(0.42 * (1.0 - v), 0.0), {"len": 100.0}))
		steps.append(_screws_step([Geo.M2 + Vector3(-0.039, 0, 0.004)], Vector3.BACK, false, cam, "FL_M2_SCREW", {"torque": true, "rate": 0.8}))
		steps.append_array(_m2_sink_step(true))
		return steps
	_flags = {"cable": false}
	var seat := Vector3(Geo.DRIVE.x, 0.033, 0.0)
	var tray := {"n": null}
	var make_tray := func():
		var n := _empty()
		var m := Geo.mat(Color("3b414c"), 0.4, 0.6)
		for z in [-0.056, 0.056]:
			Geo.span(n, Vector3(-0.21, 0.018, z - 0.003), Vector3(-0.06, 0.028, z + 0.003), m)
		Geo.span(n, Vector3(-0.21, 0.018, -0.056), Vector3(-0.2, 0.026, 0.056), m)
		tray.n = n
	var pull := func(v: float):
		if tray.n:
			(tray.n as Node3D).position.z = v * 0.13
	var out_step := _swipe_step(Vector3(-0.13, 0.024, 0.058), Vector3(-0.13, 0.024, 0.19), _cam(Vector3(-0.13, 0.03, 0.05), 0.44, 0.35, 0.62), "FL_TRAY_OUT", pull)
	out_step["enter"] = make_tray
	steps.append(out_step)
	var drv := {"n": null}
	var put := _drag_step(func() -> Node3D:
		drv.n = _part(id, "sto")
		return drv.n, seat + Vector3(0, 0, 0.13), Vector3(0.11, 0.07, 0.02), _cam(Vector3(-0.1, 0.04, 0.12), 0.46, 0.3, 0.62), "FL_DRIVE_PUT",
		{"rot": 1, "turns_in_circle": 2, "axis": Vector3.UP, "rot_key": "FL_DRIVE_FACE"})
	# the model sits in the cage: move it onto the pulled-out tray
	var put_enter: Callable = put.enter
	put["enter"] = func():
		put_enter.call()
		for c in (drv.n as Node3D).get_children():
			if c is Node3D:
				(c as Node3D).position.z += 0.13
		_place_obj(put.start)
	steps.append(put)
	var w := 0.062 if k == "hdd" else 0.042
	var corners: Array = []
	for o in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)]:
		corners.append(Vector3(Geo.DRIVE.x + o.x * w, 0.047 if k == "hdd" else 0.029, 0.13 + o.y * (0.04 if k == "hdd" else 0.026)))
	steps.append(_screws_step(corners, Vector3.UP, false, _cam(Vector3(-0.13, 0.03, 0.13), 0.3, 0.2, 0.75), "FL_DRIVE_SCREWS", {"rate": 1.6}))
	var back := _swipe_step(Vector3(-0.13, 0.04, 0.18), Vector3(-0.13, 0.04, 0.05), _cam(Vector3(-0.13, 0.03, 0.05), 0.44, 0.35, 0.62), "FL_TRAY_IN",
		func(v: float):
			pull.call(1.0 - v)
			if drv.n:
				(drv.n as Node3D).position = Vector3(0, 0, -0.13 * v)
			for n in _temps:
				if is_instance_valid(n) and n.get_child_count() > 0 and n.get_child(0).has_meta("base"):
					n.position.z = -0.13 * v)
	steps.append(back)
	steps.append({"type": "do", "fn": _commit})
	steps.append_array(_sata_steps(id, pc.parts.has("mb"), pc.parts.has("psu")))
	return steps


func _remove_sto() -> Array:
	var id: String = pc.parts.sto.id
	var k: String = str(Data.parts[id].get("kind", "ssd"))
	var steps: Array = []
	if k == "nvme":
		steps.append_array(_m2_sink_step(false))
		steps.append(_screws_step([Geo.M2 + Vector3(-0.039, 0, 0.004)], Vector3.BACK, true, _cam(Geo.M2, 0.2, 0.15, 0.32), "FL_M2_UNSCREW", {"rate": 1.4}))
		steps.append(_drag_step(func() -> Node3D:
			_hide_part("sto")
			return _part(id, "sto"), Geo.M2, Vector3.ZERO, _cam(Geo.M2, 0.28, 0.15, 0.3), "FL_TO_BOX", {"to_box": true}))
		return steps
	if _flag("sto", "cable"):
		var at := _sata_at(id)
		steps.append(_unplug_step(at, Vector3(0.05, 0.02, 0.02), _cam(at, 0.3, 0.75, 0.55), "FL_UNPLUG", func(): _set_flag("sto", "cable", false)))
	steps.append(_drag_step(func() -> Node3D:
		_hide_part("sto")
		return _part(id, "sto"), Vector3(Geo.DRIVE.x, 0.033, 0.0), Vector3(0, 0, 0.01), _cam(Vector3(-0.1, 0.05, 0.05), 0.5, 0.35, 0.6), "FL_DRIVE_OUT", {"to_box": true}))
	return steps


# --- power supply

## A temporary power supply with its fan down (right) or up.
func _psu_model(id: String, down: bool) -> Node3D:
	var n := _temp(world.make_part(id, "psu", {"flags": {"psu": {"fan_down": down}}}))
	world.style_part(n, "psu", id, inst, {"fan_down": down})
	return n


func _psu_screws() -> Array:
	var out: Array = []
	for o in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)]:
		out.append(Vector3(0.2245, 0.057 + o.x * 0.035, o.y * 0.062))
	return out


func _install_psu() -> Array:
	var id: String = inst.id
	_flags = {"atx": false, "eps": false, "fan_down": true}
	var centre := (Geo.PSU_MIN + Geo.PSU_MAX) * 0.5
	var view := {"n": null}
	var show := func(down: bool):
		if view.n and is_instance_valid(view.n):
			(view.n as Node3D).queue_free()
		var n: Node3D = _psu_model(id, down)
		n.position = Vector3(-0.1, 0.12, 0.16)
		view.n = n
	var orient := {"type": "choose", "text": "FL_PSU_FAN", "cam": _cam(centre + Vector3(-0.1, 0.12, 0.16), 0.48, 0.3, -0.15),
		"options": [{"text": "FL_PSU_DOWN", "ok": true, "icon": "chevron-down"}, {"text": "FL_PSU_UP", "ok": false, "hard": false, "wrong": "FL_PSU_AIR", "icon": "chevron-up"}]}
	orient["enter"] = func(): show.call(true)
	orient["on_choose"] = func(i: int):
		_flags["fan_down"] = i == 0
		show.call(i == 0)
	var steps: Array = [orient]
	var carry := func() -> Node3D:
		if view.n and is_instance_valid(view.n):
			(view.n as Node3D).visible = false
		world.show_ghost(id, "psu", {"flags": {"psu": {"fan_down": _flags.fan_down}}})
		return _psu_model(id, _flags.fan_down)
	steps.append(_drag_step(carry, centre, Vector3(-0.1, 0.12, 0.16), _cam(Vector3(0.05, 0.11, 0.02), 0.7, 0.35, 0.32), "FL_PSU_PUT",
		{"on_drop": func(): world.hide_ghost()}))
	steps.append(_screws_step(_psu_screws(), Vector3.RIGHT, false, _cam(Vector3(0.22, 0.057, 0.0), 0.36, 1.3, 0.1), "FL_PSU_SCREWS", {"rate": 1.4}))
	steps.append({"type": "do", "fn": _commit})
	if pc.parts.has("mb"):
		steps.append(_atx_step())
		steps.append(_eps_step())
	if pc.parts.has("gpu") and Geo.needs_power(Data.parts[pc.parts.gpu.id]):
		steps.append(_gpu_plug_step(pc.parts.gpu.id))
	if pc.parts.has("sto") and str(Data.parts[pc.parts.sto.id].get("kind", "")) != "nvme" and not _flag("sto", "cable"):
		steps.append_array(_sata_steps(pc.parts.sto.id, false, true))
		steps.append({"type": "do", "fn": func():
			if pc.parts.has("mb"):
				_set_flag("sto", "cable", true)})
	return steps


func _remove_psu() -> Array:
	var steps: Array = []
	if _flag("psu", "atx") and pc.parts.has("mb"):
		steps.append(_unplug_step(Geo.ATX + Vector3(0, 0, 0.012), Vector3(-0.03, 0.02, 0.05), _cam(Geo.ATX, 0.26, 0.3, 0.2), "FL_UNPLUG", func(): _set_flag("psu", "atx", false)))
	if _flag("psu", "eps") and pc.parts.has("mb"):
		steps.append(_unplug_step(Geo.EPS + Vector3(0, 0, 0.012), Vector3(0, 0.02, 0.06), _cam(Geo.EPS, 0.26, 0.1, 0.3), "FL_UNPLUG", func(): _set_flag("psu", "eps", false)))
	if _flag("gpu", "power") and pc.parts.has("gpu") and Geo.needs_power(Data.parts[pc.parts.gpu.id]):
		var at: Vector3 = Geo.gpu_power_at(Data.parts[pc.parts.gpu.id]) + Vector3(0, 0.01, 0)
		steps.append(_unplug_step(at, Vector3(-0.01, 0.05, 0.03), _cam(at, 0.28, 0.25, 0.5), "FL_UNPLUG", func(): _set_flag("gpu", "power", false)))
	if _flag("sto", "cable") and pc.parts.has("sto") and str(Data.parts[pc.parts.sto.id].get("kind", "")) != "nvme":
		var at2 := _sata_at(pc.parts.sto.id)
		steps.append(_unplug_step(at2, Vector3(0.05, 0.02, 0.02), _cam(at2, 0.3, 0.75, 0.55), "FL_UNPLUG", func(): _set_flag("sto", "cable", false)))
	steps.append(_screws_step(_psu_screws(), Vector3.RIGHT, true, _cam(Vector3(0.22, 0.057, 0.0), 0.36, 1.3, 0.1), "FL_PSU_UNSCREW", {"rate": 1.5}))
	var centre := (Geo.PSU_MIN + Geo.PSU_MAX) * 0.5
	steps.append(_drag_step(func() -> Node3D:
		_hide_part("psu")
		return _part(pc.parts.psu.id, "psu"), centre, Vector3(0, 0, 0.005), _cam(Vector3(0.1, 0.1, 0.02), 0.7, 0.35, 0.3), "FL_PSU_OUT", {"to_box": true}))
	return steps


# --- cables

func _cable_steps() -> Array:
	var parts: Dictionary = pc.get("parts", {})
	var steps: Array = []
	var mb := parts.has("mb")
	var psu := parts.has("psu")
	if psu and mb and not _flag("psu", "atx"):
		steps.append(_atx_step())
	if psu and mb and not _flag("psu", "eps"):
		steps.append(_eps_step())
	if psu and parts.has("gpu") and Geo.needs_power(Data.parts[parts.gpu.id]) and not _flag("gpu", "power"):
		steps.append(_gpu_plug_step(parts.gpu.id))
	if parts.has("sto") and str(Data.parts[parts.sto.id].get("kind", "")) != "nvme" and not _flag("sto", "cable"):
		steps.append_array(_sata_steps(parts.sto.id, mb, psu))
	if mb and parts.has("case") and not bool(_sys("front", false)):
		steps.append(_front_step())
	if (psu or mb) and parts.has("case") and float(_sys("cables", 0.0)) < 0.55:
		steps.append_array(_tidy_steps())
	if parts.has("case") and not _flag("case", "panel"):
		steps.append(_panel_slide(false))
		steps.append(_case_thumbs(false))
		steps.append({"type": "do", "fn": func(): _set_flag("case", "panel", true)})
	return steps


func _tidy_steps() -> Array:
	var swipes: Array = []
	var routes := [
		[Vector3(-0.095, 0.25, 0.05), Vector3(-0.055, 0.25, -0.085)],
		[Vector3(0.05, 0.3, 0.04), Vector3(0.02, 0.4, -0.085)],
		[Vector3(-0.03, 0.12, 0.07), Vector3(-0.065, 0.09, -0.07)],
	]
	var routed := {"n": 0}
	for r in routes:
		var from: Vector3 = r[0]
		var to: Vector3 = r[1]
		var lump := {"n": null}
		var s := _swipe_step(from, to, _cam(Vector3(-0.02, 0.24, 0.0), 0.74, 0.25, 0.16), "FL_TIDY", func(v: float):
			if lump.n:
				(lump.n as Node3D).position = (to - from) * v
				(lump.n as Node3D).visible = v < 1.0, {"len": 150.0})
		s["enter"] = func():
			var n := _empty()
			for k in 4:
				Geo.tube(n, [from + Vector3(0.012 * k - 0.02, -0.035, 0), from + Vector3(0.006 * k - 0.012, 0, 0.012), from + Vector3(0.012 * k - 0.02, 0.035, 0)], 0.0035, Geo.mat(Color("1c1e23"), 0.65))
			lump.n = n
		s["leave"] = func():
			routed.n += 1
			if routed.n == 3:
				if Game.has_method("set_sys"):
					Game.call("set_sys", pc, "cables", 0.6)
				world.refresh_extras()
		swipes.append(s)
	var has_ties: bool = bool((Game.get("tools") as Dictionary).get("ties", false))
	var ties: Array = []
	for p in [Vector3(-0.06, 0.29, -0.078), Vector3(-0.06, 0.15, -0.078), Vector3(0.02, 0.45, -0.078), Vector3(0.0, 0.06, -0.06)]:
		ties.append({"p": p})
	var tie := {"type": "tap", "text": "FL_TIES" if has_ties else "FL_NO_TIES", "cam": _cam(Vector3(-0.02, 0.25, -0.05), 0.74, 0.12, 0.1), "targets": ties}
	tie["on_hit"] = func(i: int):
		var n := _empty()
		var at: Vector3 = ties[i].p
		Geo.ring(n, 0.006, 0.009, at, "x", Geo.mat(UI.GREEN if has_ties else UI.TEXT, 0.5, 0.0, 0.6))
		Sfx.play_pitch("click", 1.6)
	tie["leave"] = func():
		if Game.has_method("set_sys"):
			Game.call("set_sys", pc, "cables", 1.0 if has_ties else 0.7)
		if main and main.has_method("toast") and not has_ties:
			main.toast(tr("FL_BUY_TIES"), "info")
		world.refresh_extras()
	return swipes + [tie]


# --- front panel header: a magnified diagram

const FRONT_PINS := {"pled": [Vector2i(0, 0), Vector2i(1, 0)], "pwr": [Vector2i(2, 0), Vector2i(3, 0)],
	"hled": [Vector2i(0, 1), Vector2i(1, 1)], "rst": [Vector2i(2, 1), Vector2i(3, 1)]}
const FRONT_NAMES := {"pled": "POWER LED", "pwr": "POWER SW", "hled": "HDD LED", "rst": "RESET SW"}
const FRONT_COLORS := {"pled": Color("22b45e"), "pwr": Color("e9edf5"), "hled": Color("f08c00"), "rst": Color("2f8cff")}


func _front_step() -> Dictionary:
	var order := ["rst", "pled", "pwr", "hled"]
	var plugs: Array = []
	for id in order:
		plugs.append({"id": id, "done": false})
	return {"type": "front", "text": "FL_FRONT", "plugs": plugs, "cam": _cam(Geo.FRONT, 0.24, 0.1, 0.25)}


func _front_origin() -> Vector2:
	return Vector2(size.x * 0.5 - 176, size.y * 0.42)


func _pin_pos(c: Vector2i) -> Vector2:
	return _front_origin() + Vector2(44 + c.x * 80, 44 + c.y * 80)


func _front_plug_rect(k: int) -> Rect2:
	var base := Vector2(size.x * 0.5 - 340 + k * 172, size.y * 0.66)
	if not _s.is_empty() and _grab == k and _down:
		base = _pos - Vector2(82, 100)
	return Rect2(base, Vector2(164, 66))


func _front_drop(k: int, p: Vector2) -> void:
	var pl: Dictionary = _s.plugs[k]
	var drop := p - Vector2(0, 67)
	for id in FRONT_PINS:
		var a := _pin_pos(FRONT_PINS[id][0])
		var b := _pin_pos(FRONT_PINS[id][1])
		if drop.distance_to((a + b) * 0.5) < 70.0 or p.distance_to((a + b) * 0.5) < 50.0:
			if id == pl.id:
				pl["done"] = true
				Sfx.play("snap")
				Sfx.vibrate(20)
				if _s.plugs.all(func(x): return x.done):
					if Game.has_method("set_sys"):
						Game.call("set_sys", pc, "front", true)
					world.refresh_extras()
					_advance_after(0.5)
			else:
				_warn("FL_FRONT_WRONG", false)
			return


# ---------------------------------------------------------------- cpu3d (paste, cooler removal, repaste)

func _run_cpu3d(mode: String) -> void:
	_header.visible = false
	_bottom.visible = false
	if mode == "paste":
		for n in _temps:
			if is_instance_valid(n) and n.get_meta("cat", "") == "cool":
				n.visible = false
		world.hide_ghost()
	var c: Control = CPU3D.new()
	c.world = world
	c.pc = pc
	c.mode = mode
	_sub = c
	add_child(c)
	c.done.connect(func(r):
		_sub = null
		c.queue_free()
		_header.visible = true
		_bottom.visible = true
		_cpu3d_done(mode, r), CONNECT_DEFERRED)
	queue_redraw()


func _cpu3d_done(mode: String, r: Dictionary) -> void:
	match mode:
		"paste":
			_flags["q"] = float(r.get("q", 0.8))
			_next()
		"remove":
			if r.get("pins", false):
				# the CPU came out stuck to the cooler
				_commit()
				var cpu: Dictionary = pc.parts.get("cpu", {})
				if not cpu.is_empty():
					Game.set_fault(cpu, "cpu_pins")
					Game.uninstall(pc, "cpu")
					_sync_world()
				if main and main.has_method("toast"):
					main.toast(tr("FL_PINS_PULLED"), "bad")
			_finish()
		"service":
			if Game.has_method("set_paste"):
				Game.call("set_paste", pc, float(r.get("q", 0.8)))
			if r.get("pins", false):
				_bend_pins()
			for k in ["paste", "fan", "order"]:
				_set_flag("cool", k, true)
			_finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _sub == null:
		cancel()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if _s.is_empty() or _finished or _sub != null:
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.5)
	match str(_s.type):
		"tap":
			if _s.has("board"):
				_draw_board_map(bool(_s.board))
			for k in _s.targets.size():
				var tg: Dictionary = _s.targets[k]
				var p := _sp(tg.p)
				if tg.get("done", false):
					draw_circle(p, 13, Color(UI.GREEN, 0.95))
					draw_polyline(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(-2, 6), p + Vector2(8, -6)]), UI.ink(UI.GREEN), 3)
					continue
				if _s.has("board") or tg.has("label") and _s.text != "FL_COOL_FAN":
					draw_circle(p, 20, Color(UI.GREEN, 0.14))
					draw_arc(p, 20, 0, TAU, 28, Color(UI.DARK, 0.75), 7)
					draw_arc(p, 20, 0, TAU, 28, UI.GREEN, 3)
				else:
					_ring(p, 34.0 + pulse * 6.0)
				if tg.has("label"):
					_text(p + Vector2(0, -36), tg.label, 20)
		"hold":
			for k in _s.targets.size():
				var tg: Dictionary = _s.targets[k]
				var p := _sp(tg.p)
				if tg.get("done", false):
					draw_circle(p, 13, Color(UI.GREEN, 0.95))
					draw_polyline(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(-2, 6), p + Vector2(8, -6)]), UI.ink(UI.GREEN), 3)
					continue
				_ring(p, 36.0 + (pulse * 5.0 if _grab != k else 0.0))
				var v: float = tg.get("v", 0.0)
				if v > 0.0:
					draw_arc(p, 46, -PI / 2, -PI / 2 + TAU * minf(1.0, v), 40, UI.WARN, 7)
				if _s.get("cross", false):
					_text(p + Vector2(38, -30), str(k + 1), 24, UI.GREEN)
				if _s.get("torque", false) and (_grab == k or v > 0.0):
					_draw_torque(p, v)
		"twist":
			for k in _s.targets.size():
				var tg: Dictionary = _s.targets[k]
				var p := _sp(tg.p)
				if tg.get("done", false):
					draw_circle(p, 13, Color(UI.GREEN, 0.95))
					continue
				var v: float = tg.get("v", 0.0)
				draw_arc(p, 58, -PI * 0.5 + _t * 2.0, PI * 1.0 + _t * 2.0, 40, Color(UI.DARK, 0.7), 10)
				draw_arc(p, 58, -PI * 0.5 + _t * 2.0, PI * 1.0 + _t * 2.0, 40, UI.GREEN, 6)
				var e := p + Vector2(cos(PI + _t * 2.0), sin(PI + _t * 2.0)) * 58
				_head(e, Vector2(-sin(PI + _t * 2.0), cos(PI + _t * 2.0)), UI.GREEN)
				draw_arc(p, 72, -PI / 2, -PI / 2 + TAU * v, 40, UI.GREEN, 7)
		"swipe":
			var a := _sp(_s.p)
			var b := _sp(_s.to)
			var dir := (b - a).normalized()
			var end := a + dir * float(_s.get("len", 130.0))
			var v: float = _s.v
			_ring(a + dir * float(_s.get("len", 130.0)) * v, 34.0 + pulse * 6.0)
			_arrow(a + dir * 44, end + dir * (8 + pulse * 10), UI.GREEN)
			if v > 0.0:
				draw_line(a, a + dir * float(_s.get("len", 130.0)) * v, UI.GREEN, 9)
		"drag":
			var goal := _drop_screen()
			var at := _obj_screen()
			if _s.get("to_box", false):
				_draw_box(goal, at.distance_to(goal) < 140.0)
			else:
				if at.distance_to(goal) < 95.0:
					draw_circle(goal, 70.0, Color(UI.GREEN, 0.28))
					_ring(goal, 70.0)
				else:
					_ring(goal, 62.0 + pulse * 8.0)
			if at.distance_to(goal) > 120.0:
				var d := (goal - at).normalized()
				_arrow(at + d * 62, at + d * minf(150.0, at.distance_to(goal) - 70.0), UI.GREEN)
			if not _down:
				draw_arc(at, 50 + pulse * 6, 0, TAU, 40, Color(UI.TEXT, 0.85), 4)
			if _s.has("rot"):
				_draw_orientation(at)
		"plug":
			_draw_plug_step(pulse)
		"front":
			_draw_front()


## The pulsing target ring (lime, with a dark under-stroke so it also reads on white parts).
func _ring(p: Vector2, r: float, col := UI.GREEN) -> void:
	draw_circle(p, r, Color(col, 0.14))
	draw_arc(p, r, 0, TAU, 40, Color(UI.DARK, 0.7), 9)
	draw_arc(p, r, 0, TAU, 40, col, 5)


func _head(tip: Vector2, dir: Vector2, col: Color) -> void:
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([tip + dir * 18, tip - dir * 4 + side * 13, tip - dir * 4 - side * 13]), col)


func _arrow(a: Vector2, b: Vector2, col: Color) -> void:
	if a.distance_to(b) < 8.0:
		return
	var dir := (b - a).normalized()
	draw_line(a, b, Color(UI.DARK, 0.55 * col.a), 13)
	draw_line(a, b, col, 7)
	_head(b, dir, col)


func _text(at: Vector2, text: String, sz: int, col := UI.TEXT) -> void:
	var w := UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var p := at + Vector2(-w * 0.5, sz * 0.35)
	p.x = clampf(p.x, 12.0, maxf(12.0, size.x - w - 12.0))
	draw_rect(Rect2(p + Vector2(-8, -sz), Vector2(w + 16, sz + 10)), Color(UI.DARK, 0.82))
	draw_string(UI.font_bold, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _draw_torque(p: Vector2, v: float) -> void:
	var side := -1.0 if p.x > size.x * 0.5 else 1.0
	var r := Rect2(p + Vector2(side * 78 - 14, -170), Vector2(28, 180))
	r.position.y = clampf(r.position.y, 270.0, maxf(270.0, size.y - 430.0))   # clear of header and buttons
	draw_rect(r.grow(4), Color(UI.DARK, 0.85))
	draw_rect(Rect2(r.position.x, r.end.y - r.size.y * 1.0, r.size.x, r.size.y * 0.08), UI.DANGER)
	draw_rect(Rect2(r.position.x, r.end.y - r.size.y * 0.92, r.size.x, r.size.y * 0.22), Color(UI.GREEN, 0.7))
	var h := r.size.y * clampf(v, 0.0, 1.0)
	draw_rect(Rect2(r.position.x + 6, r.end.y - h, r.size.x - 12, h), UI.TEXT if v < 0.7 else (UI.GREEN if v < 0.92 else UI.DANGER))


## Where the storage box is: parts taken out go there.
func _draw_box(at: Vector2, over: bool) -> void:
	var r := Rect2(at - Vector2(110, 50), Vector2(220, 100))
	draw_rect(r, Color(UI.GREEN, 0.3) if over else Color(UI.CARD, 0.9))
	draw_rect(r, UI.GREEN, false, 6 if over else 4)
	draw_texture_rect(Icons.tex("package-open", 96), Rect2(at - Vector2(28, 38), Vector2(56, 56)), false, UI.TEXT)
	_text(at + Vector2(0, 34), tr("FL_BOX"), 18)


func _draw_orientation(at: Vector2) -> void:
	var ok := int(_s.rot) == 0
	_text(at + Vector2(0, -92), tr("FL_KEY_OK" if ok else "FL_KEY_NO"), 19, UI.GREEN if ok else UI.WARN)


## Little board diagram: where this motherboard has its holes.
func _draw_board_map(matx: bool) -> void:
	var r := Rect2(Vector2(size.x - 172, 262), Vector2(150, 118 if matx else 180))
	draw_rect(r.grow(8), Color(UI.DARK, 0.9))
	draw_rect(r, Color("14402c"))
	for fx in [0.1, 0.9]:
		for fy in [0.08, 0.5, 0.92]:
			draw_circle(r.position + Vector2(fx, fy) * r.size, 8, Color("ffd23f"))
			draw_circle(r.position + Vector2(fx, fy) * r.size, 4, Color("14402c"))
	_text(r.get_center(), "mATX" if matx else "ATX", 22)


func _tray_rect(k: int) -> Rect2:
	var w := (size.x - 36.0) / 3.0
	return Rect2(Vector2(18 + k * w, size.y - 268), Vector2(w - 8, 118))


func _draw_plug_step(pulse: float) -> void:
	var at := _sp(_s.p)
	if _s.phase == "push":
		_ring(at, 46.0 + pulse * 6.0)
		draw_arc(at, 60, -PI / 2, -PI / 2 + TAU * float(_s.push), 40, UI.GREEN, 9)
		_draw_connector(at, _s.kind, 0.62)
		if _s.kind == "12v":
			var g := Rect2(at + Vector2(-90, 80), Vector2(180, 16))
			draw_rect(g.grow(3), Color(UI.DARK, 0.85))
			draw_rect(Rect2(g.position + Vector2(g.size.x * 0.92, 0), Vector2(g.size.x * 0.08, g.size.y)), Color(UI.GREEN, 0.8))
			draw_rect(Rect2(g.position, Vector2(g.size.x * float(_s.push), g.size.y)), UI.TEXT)
		return
	_ring(at, 44.0 + pulse * 8.0)
	_text(at + Vector2(0, -70), _plug_name(_s.kind), 20, UI.GREEN)
	for k in _s.tray.size():
		var r := _tray_rect(k)
		draw_style_box(UI.box(UI.ACCENT, 18, 0, UI.GREEN, 4 if _grab == k and _down else 0), r)
		if _grab == k and _down:
			continue
		_draw_connector(r.get_center() + Vector2(0, -12), _s.tray[k], 1.0)
		var name := _plug_name(_s.tray[k])
		var w := UI.font_bold.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		draw_string(UI.font_bold, Vector2(r.get_center().x - w * 0.5, r.end.y - 12), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UI.ink(UI.ACCENT))
	if _grab >= 0 and _down:
		_draw_connector(_pos + Vector2(0, -70), _s.tray[_grab], 1.15)
		_arrow(_pos + Vector2(0, -110), _pos.lerp(at, 0.7), Color(UI.GREEN, 0.7))


static func _plug_name(k: String) -> String:
	return {"atx": "24-pin ATX", "eps": "CPU 4+4", "pcie": "PCIe 6+2", "12v": "12V-2x6", "sata_p": "SATA power", "sata_d": "SATA data", "fan": "4-pin FAN"}[k]


## A connector drawn face on: the pin count and keys tell the plugs apart.
func _draw_connector(c: Vector2, k: String, sc: float) -> void:
	var cols := 0
	var rows := 2
	var body := Color("23262e")
	match k:
		"atx": cols = 12
		"eps": cols = 4
		"pcie": cols = 4
		"12v": cols = 6
		"fan":
			cols = 4
			rows = 1
			body = Color("e9edf5")
		"sata_p", "sata_d":
			var w := (112.0 if k == "sata_p" else 68.0) * sc
			var col := body if k == "sata_p" else Color("c2372f")
			draw_rect(Rect2(c + Vector2(-w * 0.5, -16 * sc), Vector2(w, 32 * sc)).grow(2.0), Color(UI.TEXT, 0.8))
			draw_rect(Rect2(c + Vector2(-w * 0.5, -16 * sc), Vector2(w, 32 * sc)), col)
			draw_rect(Rect2(c + Vector2(-w * 0.5 + 8 * sc, -5 * sc), Vector2(w - 16 * sc, 8 * sc)), Color("0b0c0f"))
			draw_rect(Rect2(c + Vector2(w * 0.5 - 16 * sc, -5 * sc), Vector2(8 * sc, 14 * sc)), Color("0b0c0f"))
			for i in (15 if k == "sata_p" else 7):
				draw_line(c + Vector2(-w * 0.5 + (12 + i * (6.0 if k == "sata_p" else 6.5)) * sc, -3 * sc), c + Vector2(-w * 0.5 + (12 + i * (6.0 if k == "sata_p" else 6.5)) * sc, 1 * sc), Color("d9b25a"), 2.0)
			return
	var step := 12.5 * sc
	var gap := 7.0 * sc if k == "pcie" else 0.0
	var w2 := cols * step + 10 * sc + gap
	var h := rows * step + 10 * sc
	var r := Rect2(c - Vector2(w2, h) * 0.5, Vector2(w2, h))
	draw_rect(r.grow(2.0), Color(UI.TEXT, 0.8))
	draw_rect(r, body)
	draw_rect(Rect2(c.x - 14 * sc, r.position.y - 9 * sc, 28 * sc, 9 * sc), body.lightened(0.15))
	for i in cols:
		for j in rows:
			var p := r.position + Vector2(5 * sc + i * step + (gap if k == "pcie" and i == 3 else 0.0), 5 * sc + j * step)
			draw_rect(Rect2(p + Vector2(1, 1) * sc, Vector2(step - 3 * sc, step - 3 * sc)), Color("0b0c0f") if body.get_luminance() < 0.5 else Color("5d636e"))
			draw_circle(p + Vector2(step, step) * 0.45, 2.2 * sc, Color("d9b25a"))
	if k == "pcie":
		draw_line(Vector2(r.position.x + 5 * sc + 3 * step + gap * 0.4, r.position.y), Vector2(r.position.x + 5 * sc + 3 * step + gap * 0.4, r.end.y), Color(1, 1, 1, 0.5), 2)
	if k == "12v":
		for i in 4:
			draw_rect(Rect2(Vector2(c.x - 22 * sc + i * 11 * sc, r.end.y), Vector2(7, 8) * sc), body.lightened(0.25))


func _draw_front() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.12, 0.62))
	var o := _front_origin()
	draw_rect(Rect2(o + Vector2(-30, -74), Vector2(412, 268)), Color("123524"))
	draw_string(UI.font_title, o + Vector2(-14, -40), "F_PANEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	for id in FRONT_PINS:
		var a := _pin_pos(FRONT_PINS[id][0])
		var b := _pin_pos(FRONT_PINS[id][1])
		var box := Rect2(a - Vector2(32, 32), b - a + Vector2(64, 64))
		var filled: bool = _s.plugs.any(func(x): return x.id == id and x.done)
		draw_rect(box, Color(FRONT_COLORS[id], 0.9) if filled else Color(1, 1, 1, 0.06))
		draw_rect(box, Color(FRONT_COLORS[id], 0.8), false, 3)
		for c in FRONT_PINS[id]:
			draw_circle(_pin_pos(c), 10, Color("d9b25a"))
		var name: String = FRONT_NAMES[id]
		var w := UI.font_bold.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var row_y: float = a.y - 42 if FRONT_PINS[id][0].y == 0 else a.y + 54
		draw_string(UI.font_bold, Vector2((a.x + b.x) * 0.5 - w * 0.5, row_y), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	# the missing 9th pin keys the header
	draw_circle(_front_origin() + Vector2(44 + 4 * 80 - 30, 44 + 80), 5, Color(1, 1, 1, 0.3))
	for k in _s.plugs.size():
		var pl: Dictionary = _s.plugs[k]
		if pl.done:
			continue
		var r := _front_plug_rect(k)
		draw_rect(r, FRONT_COLORS[pl.id].darkened(0.1))
		draw_rect(r, Color.WHITE, false, 3)
		var name2: String = FRONT_NAMES[pl.id]
		var w2 := UI.font_bold.get_string_size(name2, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(UI.font_bold, r.position + Vector2((r.size.x - w2) * 0.5, 40), name2, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			UI.TEXT if UI.is_light(FRONT_COLORS[pl.id]) else Color.WHITE)
