extends "res://scripts/flow.gd"
## Cleaning the PC on the bench: pull the power cord, open the side panel, blow the dust out with air and
## brush what is left (hold a fan with a finger before blowing at it), then close up and plug back in.
## Dust lives in the world's 3D grid (wipe_dust / dust_at), so every cleaned spot stays clean on screen.
## Progress is measured on surface points of the dusty parts that can be seen from the open side.

const GOAL := 0.9
const NOZZLE := Vector2(0, -92)
const DIRS := [Vector3(0, 0, 1), Vector3(0.5, 0.45, 0.74), Vector3(-0.6, 0.35, 0.72)]

var _samples := {}          # cat -> PackedVector3Array (global)
var _base := {}             # cat -> dust on those points at the start
var _clean := 0.0
var _tool := "air"
var _compressor := false
var _spraying := false
var _heat := 0.0
var _frozen := false
var _held := {}             # fan rotor -> true (a finger on the hub)
var _spin_time := 0.0
var _tap_fan: Node3D = null
var _tap_t := 0.0
var _move := 0.0
var _sample_wait := 3
var _calc_t := 0.0
var _puff_t := 0.0
var _sound_t := 0.0
var _dirty_cat := ""
var _spot := Vector3.ZERO
var _has_spot := false
var _fan_marks: Array = []  # [{rotor, at (screen)}]
var _mark_t := 0.0
var _btn_air: Button
var _btn_brush: Button
var _was_closed := false


func _blocked() -> String:
	var parts: Dictionary = pc.get("parts", {})
	if parts.is_empty():
		return tr("FL_EMPTY_SLOT")
	var worst := 0.0
	for c in parts:
		worst = maxf(worst, float(parts[c].get("d", 0.0)))
	return "" if worst > 0.05 else tr("FL_CL_CLEAN")


func _make_steps() -> Array:
	var parts: Dictionary = pc.get("parts", {})
	_compressor = bool((Game.get("tools") as Dictionary).get("compressor", false)) if Game.get("tools") != null else false
	var steps: Array = []
	if parts.has("psu"):
		steps.append(_cord_step(true))
	var closed := parts.has("case") and _flag("case", "panel")
	_was_closed = closed
	if closed:
		steps.append(_case_thumbs(true))
		steps.append(_panel_slide(true))
		steps.append({"type": "do", "fn": func():
			_set_flag("case", "panel", false)
			_clear_temps()
			_sync_world()})
	steps.append(_dust_step())
	steps.append({"type": "do", "fn": _commit})
	if closed:
		steps.append(_panel_slide(false))
		steps.append(_case_thumbs(false))
		steps.append({"type": "do", "fn": func():
			_set_flag("case", "panel", true)
			_clear_temps()
			_sync_world()})
	if parts.has("psu"):
		steps.append(_cord_step(false))
	return steps


## Ends with the case closed again when it was closed at the start (also when a test finishes the job).
func _finish() -> void:
	if _was_closed and not _finished:
		_set_flag("case", "panel", true)
	super()


## The mains cord at the back of the power supply.
func _cord_step(out: bool) -> Dictionary:
	var cord := {"n": null}
	var at := Vector3(Geo.PSU_MAX.x + 0.012, (Geo.PSU_MIN.y + Geo.PSU_MAX.y) * 0.5 - 0.012, 0.028)
	var pull := Vector3(0.075, 0.0, 0.0)
	var anim := func(v: float):
		if cord.n:
			(cord.n as Node3D).position = pull * (v if out else 1.0 - v)
	var s := _swipe_step(at if out else at + pull, at + pull if out else at, _cam(at + Vector3(0.02, 0, 0), 0.45, 1.25, 0.22),
		"FL_CL_UNPLUG" if out else "FL_CL_PLUG", anim, {"len": 130.0})
	s["enter"] = func():
		var holder := _empty()
		cord.n = Geo.power_cord(holder)
		anim.call(0.0)
	return s


func _dust_step() -> Dictionary:
	var s := {"type": "dust", "text": "FL_CL_BLOW", "cam": _cam(Vector3(-0.01, 0.245, -0.02), 1.0, 0.32, 0.22)}
	s["enter"] = func():
		var air := "FL_CL_COMPRESSOR" if _compressor else "FL_CL_CAN"
		_btn_air = _button(tr(air), func(): _set_tool("air"), UI.GREEN, "wind")
		_btn_brush = _button(tr("FL_CL_BRUSH"), func(): _set_tool("brush"), UI.CARD2, "brush")
		_sample_wait = 3
		_set_tool(_tool)
	s["leave"] = func():
		_spraying = false
		_fan_marks.clear()
	return s


func _set_tool(t: String) -> void:
	_tool = t
	if _btn_air:
		UI.color_button(_btn_air, UI.GREEN if t == "air" else UI.CARD2)
		UI.color_button(_btn_brush, UI.GREEN if t == "brush" else UI.CARD2)
	if not _s.is_empty() and _s.type == "dust":
		_s["text"] = "FL_CL_BLOW" if t == "air" else "FL_CL_SWEEP"
		_set_hint(_step_text())


func _step_text() -> String:
	var t := super()
	if not _s.is_empty() and _s.type == "dust" and _dirty_cat != "":
		t += " " + tr("FL_CL_LEFT").format({"c": UI.cat_name(_dirty_cat)})
	return t


# ---------------------------------------------------------------- input

func _press(p: Vector2) -> bool:
	if _s.is_empty() or _s.type != "dust":
		return super(p)
	if _wait >= 0.0:
		return false
	_move = 0.0
	var fan := _fan_at(p)
	if fan != null:
		_tap_fan = fan
		_tap_t = 0.0
		_spraying = false
		return true
	if world.pick(p + NOZZLE).is_empty() and world.pick(p).is_empty():
		return false        # empty space: turn the view
	_spraying = true
	_grab = 0
	return true


func _drag(prev: Vector2, p: Vector2) -> void:
	if _s.is_empty() or _s.type != "dust":
		super(prev, p)
		return
	_move += prev.distance_to(p)
	if _tap_fan != null and p.distance_to(_press_pos) > 26.0:
		_tap_fan = null
		_spraying = true
		_grab = 0


func _release(p: Vector2) -> void:
	if _s.is_empty() or _s.type != "dust":
		super(p)
		return
	if _tap_fan != null and _tap_t < 0.4:
		if _held.has(_tap_fan):
			_held.erase(_tap_fan)
			Sfx.play_pitch("flip", 0.8)
		else:
			_held[_tap_fan] = true
			Sfx.play("click")
			Sfx.vibrate(20)
			_set_hint(tr("FL_CL_HELD"), UI.GREEN)
			_warn_t = 2.0
	_tap_fan = null
	_spraying = false
	_grab = -1


func _fan_at(p: Vector2) -> Node3D:
	for m in _fan_marks:
		if p.distance_to(m.at) < 44.0:
			return m.rotor
	return null


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	super(delta)
	if _finished or _s.is_empty() or _s.type != "dust":
		return
	if _sample_wait > 0:
		_sample_wait -= 1
		if _sample_wait == 0:
			_collect_samples()
			_update_progress()
		return
	if _tap_fan != null and _down:
		_tap_t += delta
		if _tap_t >= 0.4:
			_tap_fan = null
			_spraying = true
			_grab = 0
	var blowing := false
	if _down and _spraying and not _orbiting and _wait < 0.0:
		blowing = _use_tool(delta)
	_puff_t -= delta
	_sound_t -= delta
	if not blowing:
		_spin_time = maxf(0.0, _spin_time - delta) if _spin_time > 0.0 else minf(0.0, _spin_time + delta)
		_heat = maxf(0.0, _heat - delta * 0.7)
		if _frozen and _heat < 0.4:
			_frozen = false
	_mark_t -= delta
	if _mark_t <= 0.0:
		_mark_t = 0.2
		_update_fan_marks()
	_calc_t -= delta
	if _calc_t <= 0.0:
		_calc_t = 0.2
		_update_progress()


## Returns true while air is coming out.
func _use_tool(delta: float) -> bool:
	var aim := _pos + NOZZLE
	var hit: Dictionary = world.pick(aim)
	var removed := 0.0
	if _tool == "brush":
		if _move > 3.0 and not hit.is_empty():
			removed = world.wipe_dust(hit.pos, 0.034, minf(_move * 0.02, 0.9))
			_move = 0.0
			if _sound_t <= 0.0:
				_sound_t = 0.14
				Sfx.play_pitch("flip", randf_range(1.1, 1.4))
		_puff(hit, removed)
		return false
	if _frozen:
		return false
	if _sound_t <= 0.0:
		_sound_t = 0.16
		Sfx.play_pitch("hiss", 1.25 if _compressor else 1.0)
	if not _compressor:
		_heat += delta * 0.3
		if _heat >= 1.0:
			_frozen = true
			_warn("FL_CL_COLD", false)
	if not hit.is_empty():
		var dir: Vector3 = world.cam.project_ray_normal(aim)
		var r := 0.062 if _compressor else 0.048
		var k := (3.2 if _compressor else 2.2) * delta
		removed = world.wipe_dust(hit.pos, r, k)
		# the jet goes on between fins and behind the first surface
		removed += world.wipe_dust((hit.pos as Vector3) + dir * 0.045, r * 0.85, k * 0.8)
		_blow_fans(hit, delta)
	_puff(hit, removed)
	return true


func _puff(hit: Dictionary, removed: float) -> void:
	if removed > 0.2 and _puff_t <= 0.0 and not hit.is_empty():
		_puff_t = 0.11
		world.dust_puff(world.pc_root.to_local(hit.pos), clampi(int(removed * 5.0), 8, 30))


## Air spins any free fan it hits: bad for the bearing, and the motor pushes voltage back into the board.
func _blow_fans(hit: Dictionary, delta: float) -> void:
	var fan: Node3D = hit.get("fan")
	if fan == null:
		for cat in world.part_nodes:
			for f in world.fans_of(cat):
				if (f.center as Vector3).distance_to(hit.pos) < float(f.radius):
					fan = f.rotor
	if fan == null or _held.has(fan):
		_spin_time = maxf(0.0, _spin_time - delta) if _spin_time > 0.0 else _spin_time
		return
	world.blow_fan(fan, 48.0)
	_spin_time += delta
	if int(_spin_time * 5.0) != int((_spin_time - delta) * 5.0) and _spin_time > 0.0:
		Sfx.play_pitch("whoosh", 1.0 + _spin_time)
	if _spin_time > 0.8:
		_spin_time = -1.5
		_warn("FL_CL_SPIN")


func _update_fan_marks() -> void:
	_fan_marks.clear()
	for cat in world.part_nodes:
		for f in world.fans_of(cat):
			var at: Vector2 = world.cam.unproject_position(f.center)
			if at.y < 200.0 or at.y > size.y - 140.0 or at.x < 0.0 or at.x > size.x:
				continue
			var hit: Dictionary = world.pick(at)
			if _held.has(f.rotor) or (not hit.is_empty() and ((hit.get("fan") == f.rotor) or (hit.pos as Vector3).distance_to(f.center) < 0.02)):
				_fan_marks.append({"rotor": f.rotor, "at": at})


# ---------------------------------------------------------------- what is left

func _collect_samples() -> void:
	_samples.clear()
	_base.clear()
	for cat in world.part_nodes:
		if float((pc.parts.get(cat, {}) as Dictionary).get("d", 0.0)) <= 0.03:
			continue
		var tris: Array = []
		var area := 0.0
		for mi in world.meshes_of(world.part_nodes[cat]):
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var faces: PackedVector3Array = mi.mesh.get_faces()
			var xf: Transform3D = mi.global_transform
			for i in range(0, faces.size(), 3):
				var a := xf * faces[i]
				var b := xf * faces[i + 1]
				var c := xf * faces[i + 2]
				var cr := (c - a).cross(b - a)
				var s := cr.length() * 0.5
				if s < 0.000002:
					continue
				area += s
				tris.append([area, a, b, c, cr.normalized()])
		var pts := PackedVector3Array()
		var want := clampi(int(area / 0.0007), 24, 160)
		for k in want:
			var r := _rng.randf() * area
			var lo := 0
			var hi := tris.size() - 1
			while lo < hi:
				var mid := (lo + hi) / 2
				if float(tris[mid][0]) < r:
					lo = mid + 1
				else:
					hi = mid
			var t: Array = tris[lo]
			var u := sqrt(_rng.randf())
			var v := _rng.randf()
			var p: Vector3 = (t[1] as Vector3) * (1.0 - u) + (t[2] as Vector3) * (u * (1.0 - v)) + (t[3] as Vector3) * (u * v)
			if _reachable(p, t[4]):
				pts.append(p)
		if pts.size() >= 5:
			var d := 0.0
			for p in pts:
				d += world.dust_at(p)
			_samples[cat] = pts
			_base[cat] = d


## Can a jet or the brush get to this point from the open side?
func _reachable(p: Vector3, n: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for d in DIRS:
		var dir: Vector3 = (d as Vector3).normalized()
		if n.dot(dir) < 0.15:
			continue
		var ex: Array[RID] = []
		var blocked := false
		for i in 6:
			var q := PhysicsRayQueryParameters3D.create(p + dir * 0.003, p + dir * 0.5, world.PICK_LAYER, ex)
			var h := space.intersect_ray(q)
			if h.is_empty():
				break
			if (h.collider as Node3D).is_visible_in_tree():
				blocked = true
				break
			ex.append(h.rid)
		if not blocked:
			return true
	return false


func _update_progress() -> void:
	var left := 0.0
	var all := 0.0
	var worst := 0.0
	_dirty_cat = ""
	for cat in _samples:
		var d := 0.0
		for p in _samples[cat]:
			d += world.dust_at(p)
		left += d
		all += float(_base[cat])
		var frac: float = d / maxf(1.0, (_samples[cat] as PackedVector3Array).size())
		if frac > worst:
			worst = frac
			_dirty_cat = cat
	_clean = 1.0 if all < 1.0 else clampf(1.0 - left / all, 0.0, 1.0)
	_bar.value = clampf(_clean / GOAL, 0.0, 1.0)
	_counter.text = "%d%%" % int(clampf(_clean / GOAL, 0.0, 1.0) * 100.0)
	_pick_spot()
	if _warn_t <= 0.0 and _wait < 0.0:
		_set_hint(_step_text())
	if _clean >= GOAL and _wait < 0.0:
		_dirty_cat = ""
		_has_spot = false
		_set_hint(tr("FL_CL_SPARKLE"), UI.GREEN)
		Sfx.play("coin")
		Sfx.vibrate(40)
		_spraying = false
		_advance_after(1.0)


## A dirty point near the middle of the dirtiest patch, to aim at.
func _pick_spot() -> void:
	_has_spot = false
	if _dirty_cat == "":
		return
	var dirty: Array = []
	var mid := Vector3.ZERO
	for p in _samples[_dirty_cat]:
		if world.dust_at(p) > 0.4:
			dirty.append(p)
			mid += p
	if dirty.is_empty():
		return
	mid /= dirty.size()
	var best := 1e9
	for p in dirty:
		var d := mid.distance_to(p)
		if d < best:
			best = d
			_spot = p
			_has_spot = true


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if _s.is_empty() or _s.type != "dust" or _finished:
		super()
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.5)
	for m in _fan_marks:
		var at: Vector2 = m.at
		if _held.has(m.rotor):
			draw_circle(at, 28, Color(UI.GREEN, 0.95))
			draw_texture_rect(Icons.tex("hand", 64), Rect2(at - Vector2(18, 18), Vector2(36, 36)), false, UI.ink(UI.GREEN))
		else:
			draw_circle(at, 26, Color(UI.DARK, 0.65))
			for k in 8:
				draw_arc(at, 31, k * TAU / 8.0 + _t, k * TAU / 8.0 + _t + 0.45, 6, UI.GREEN, 4)
			draw_texture_rect(Icons.tex("hand", 64), Rect2(at - Vector2(14, 14), Vector2(28, 28)), false, UI.TEXT)
	if _has_spot and not _down:
		_ring(world.cam.unproject_position(_spot), 36.0 + pulse * 10.0)
	var at2 := _pos + NOZZLE if _down and _spraying else Vector2(size.x - 120, size.y * 0.55)
	if _tool == "air":
		_draw_air(at2, _down and _spraying and not _frozen)
	else:
		_draw_brush(at2)
	if not _compressor and _tool == "air":
		var g := Rect2(size.x - 42, size.y * 0.3, 18, 230)
		draw_rect(g.grow(4), Color(UI.DARK, 0.85))
		var h := g.size.y * clampf(_heat, 0.0, 1.0)
		draw_rect(Rect2(g.position.x, g.end.y - h, g.size.x, h), UI.DANGER if _frozen else Color("8fd3ff"))
		draw_texture_rect(Icons.tex("thermometer", 48), Rect2(g.position + Vector2(-5, -36), Vector2(28, 28)), false, UI.TEXT)


## The air can (or the compressor gun) above the finger with its thin red straw at the aim point.
func _draw_air(tip: Vector2, spraying: bool) -> void:
	if spraying:
		for k in 7:
			var a := -PI * 0.5 + (k - 3) * 0.2 + sin(_t * 40.0 + k) * 0.06
			var dir := Vector2(cos(a), sin(a))
			draw_line(tip + dir * 8, tip + dir * (42 + 16 * absf(sin(_t * 23.0 + k * 2.0))), Color(1, 1, 1, 0.7), 4)
	draw_line(tip, tip + Vector2(30, 46), Color("e0342b"), 6)
	var body := tip + Vector2(30, 46)
	if _compressor:
		draw_rect(Rect2(body + Vector2(-10, -4), Vector2(44, 26)), Color("3b414c"))
		draw_rect(Rect2(body + Vector2(10, 20), Vector2(20, 44)), Color("2b303a"))
		draw_line(body + Vector2(20, 62), body + Vector2(60, 110), Color("f0b400"), 7)
	else:
		draw_rect(Rect2(body + Vector2(-6, -8), Vector2(30, 14)), Color("e0342b"))
		draw_rect(Rect2(body + Vector2(-14, 6), Vector2(46, 92)), Color("dfe4ec"))
		draw_rect(Rect2(body + Vector2(-14, 30), Vector2(46, 34)), UI.ACCENT)
		draw_texture_rect(Icons.tex("wind", 48), Rect2(body + Vector2(-5, 33), Vector2(28, 28)), false, UI.ink(UI.ACCENT))


func _draw_brush(tip: Vector2) -> void:
	var dir := Vector2(0.55, 1.0).normalized()
	var side := Vector2(-dir.y, dir.x)
	for k in 13:
		var off := side * (k - 6) * 3.4
		draw_line(tip + off * 1.25 + Vector2(0, -6), tip + dir * 30 + off, Color("3a2f28"), 2.5)
	draw_colored_polygon(PackedVector2Array([tip + dir * 28 + side * 24, tip + dir * 48 + side * 22, tip + dir * 48 - side * 22, tip + dir * 28 - side * 24]), Color("b9bec8"))
	draw_line(tip + dir * 48, tip + dir * 140, Color("2f8cff"), 18)
