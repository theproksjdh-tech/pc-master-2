extends Control
## Microscope bench: slide the lens over the board, zoom, and pin a mark on whatever looks wrong. The game never says
## what a mark means and which repair is right: the player looks, compares and decides. Only with Game.guide()
## (first order, hints on) signs are named and the fitting repair is marked.

signal done(result)

const Board := preload("res://scripts/pcb.gd")

var inst: Dictionary = {}

var _cat := "gpu"
var _board: Control
var _lb: Control
var _vp: SubViewport
var _lens: TextureRect
var _over: Control
var _area := Rect2()
var _base := 1.0
var _zoom := 2.4
var _lr := 130.0
var _lc := Vector2.ZERO
var _down := false
var _target := -1
var _dwell := 0.0
var _guide := false
var _marks: Array = []       # board positions pinned by the player
var _ss := 1.6               # the lens picture is rendered larger than shown, for a sharp macro look
var _found: Array = []
var _hint: Label
var _count: Label
var _chips: HBoxContainer
var _t := 0.0
var _pick: Control = null
var _flash := 0.0
var _flash_text := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_guide = bool(Game.call("guide")) if Game.has_method("guide") else true
	var p: Dictionary = Data.parts[inst.id]
	_cat = p.cat
	var has_scope: bool = Game.tools.has("microscope")
	_zoom = 4.0 if has_scope else 2.4
	_lr = 190.0 if has_scope else 150.0
	var kind := str(p.get("kind", ""))
	if _cat in ["cpu", "mb"]:
		kind = "pga" if str(p.get("socket", "")) in Data.PGA_SOCKETS else "lga"
	var f := Game.fault_of(inst)
	var sign: String = Data.FAULT_SIGN.get(f, "") if f != "" else ""
	_board = Board.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_board)
	_board.setup(_cat, kind, int(inst.u) * 7919 + 13, sign, f, int(inst.get("rep", 0)) > 0)
	# the magnified view renders the same board into a small viewport
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(_lr * 2 * _ss), int(_lr * 2 * _ss))
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.size = Vector2(_vp.size)
	_vp.add_child(bg)
	_lb = Board.new()
	_lb.size = Vector2(_vp.size)
	_lb.copy_from(_board)
	_lb.zoom = _zoom
	_vp.add_child(_lb)
	_lens = TextureRect.new()
	_lens.texture = _vp.get_texture()
	_lens.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_lens.size = Vector2(_lr, _lr) * 2.0
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/lens.gdshader")
	_lens.material = sm
	add_child(_lens)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	# header
	var top := UI.mg_header(self)
	var th := UI.hbox(10)
	top.add_child(th)
	var tl := UI.title(tr("SCOPE_TITLE") if has_scope else tr("LOUPE_TITLE"), 26)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(tl)
	_count = UI.label("", 20, UI.MUTED, false, UI.font_bold)
	th.add_child(_count)
	top.add_child(UI.label(Data.short_name(inst.id), 19, UI.ACCENT, false, UI.font_bold))
	_hint = UI.label(tr("RP_SC_HINT"), 20, UI.TEXT, true)
	top.add_child(_hint)
	# bottom: what was noted + done
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 26, 12, 4))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_bottom = -14
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)
	var bv := UI.vbox(8)
	bar.add_child(bv)
	var hs := UI.hscroll()
	hs.custom_minimum_size.y = 44
	bv.add_child(hs)
	_chips = UI.hbox(6)
	hs.add_child(_chips)
	_chips.add_child(UI.label(tr("SCOPE_NOTHING_YET"), 18, UI.MUTED))
	var zr := UI.hbox(12)
	bv.add_child(zr)
	zr.add_child(UI.icon("search", UI.MUTED, 30))
	var zs := HSlider.new()
	zs.min_value = 1.5
	zs.max_value = 6.0 if has_scope else 2.6
	zs.step = 0.1
	zs.value = _zoom
	zs.custom_minimum_size.y = 64
	zs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zs.value_changed.connect(func(v: float):
		_zoom = v
		_lb.zoom = v
		_place_lens())
	zr.add_child(zs)
	zr.add_child(UI.button(tr("RP_SC_MARK"), _mark, UI.CARD2, 68, 20, "map-pin"))
	var row := UI.hbox(8)
	bv.add_child(row)
	var close := UI.button(tr("CLOSE"), func(): _finish(""), UI.CARD2, 62, 19, "x")
	row.add_child(close)
	var go := UI.primary(tr("SCOPE_DECIDE"), _decide, 62, "wrench")
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	_update_count()


func _layout() -> void:
	_area = Rect2(10, 200, size.x - 20, size.y - 200 - 256)
	_base = minf(_area.size.x / Board.W, _area.size.y / Board.H)
	var off := _area.get_center() - Vector2(Board.W, Board.H) * 0.5 * _base
	_board.xf = Transform2D(0.0, Vector2(_base, _base), 0.0, off)
	_board.queue_redraw()
	_lc = _area.get_center()
	_place_lens()


func _bp(screen: Vector2) -> Vector2:
	return _board.xf.affine_inverse() * screen


func _place_lens() -> void:
	var s := _base * _zoom
	var bp := _bp(_lc)
	_lb.xf = Transform2D(0.0, Vector2(s, s) * _ss, 0.0, (Vector2(_lr, _lr) - bp * s) * _ss)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_lb.queue_redraw()
	_lens.position = _lc - Vector2(_lr, _lr)


func _gui_input(e: InputEvent) -> void:
	if _pick != null:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_down = e.pressed
		if _down:
			_move(e.position)
	elif e is InputEventMouseMotion and _down:
		_move(e.position)


## The lens floats above the finger so the finger never hides what is being looked at.
func _move(p: Vector2) -> void:
	_lc = (p + Vector2(0, -_lr - 40)).clamp(_area.position, _area.end)
	_place_lens()


func _process(delta: float) -> void:
	_t += delta
	if _area.size == Vector2.ZERO and size.x > 0:
		_layout()
	if not _guide:
		_over.queue_redraw()
		return
	_flash = maxf(0.0, _flash - delta)
	# what sits under the crosshair?
	var bp := _bp(_lc)
	var best := -1
	var bd := 1e9
	for i in _board.defects.size():
		var d: Dictionary = _board.defects[i]
		if d.found or _zoom < float(d.zmin):
			continue
		var dist: float = bp.distance_to(d.pos)
		if dist < float(d.r) * 0.8 + 10.0 and dist < bd:
			bd = dist
			best = i
	if best != _target:
		_target = best
		_dwell = 0.0
	elif best >= 0:
		_dwell += delta
		if _dwell >= 0.55:
			_note(best)
	_over.queue_redraw()


func _note(i: int) -> void:
	var d: Dictionary = _board.defects[i]
	d.found = true
	_target = -1
	_dwell = 0.0
	_found.append(d)
	_flash = 1.6
	_flash_text = tr("SIGN_" + str(d.sign).to_upper())
	if _found.size() == 1:
		UI.clear(_chips)
	var bad: bool = d.sign != "dust"
	_chips.add_child(UI.badge("%d. %s" % [_found.size(), _flash_text], UI.DANGER if bad and d.sign != "prev_solder" else (UI.WARN if bad else UI.MUTED), 15, "scan-eye"))
	Sfx.play("coin" if bad else "click")
	Sfx.vibrate(25)
	_update_count()


func _update_count() -> void:
	_count.text = tr("SCOPE_FOUND_N").format({"n": _found.size()}) if _guide else ""


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.BG)
	# anti-static work mat
	var mat := Color("1f2a2e")
	draw_rect(_area.grow(6), mat)
	for k in int(_area.size.x / 40) + 1:
		draw_line(Vector2(_area.position.x + k * 40, _area.position.y - 6), Vector2(_area.position.x + k * 40, _area.end.y + 6), Color(1, 1, 1, 0.04), 1)
	for k in int(_area.size.y / 40) + 1:
		draw_line(Vector2(_area.position.x - 6, _area.position.y + k * 40), Vector2(_area.end.x + 6, _area.position.y + k * 40), Color(1, 1, 1, 0.04), 1)


func _draw_over() -> void:
	var o := _over
	# numbered pins on what has been noted
	for k in _found.size():
		var d: Dictionary = _found[k]
		var sp: Vector2 = _board.xf * d.pos
		var col := UI.DANGER if d.sign != "dust" and d.sign != "prev_solder" else (UI.WARN if d.sign == "prev_solder" else UI.MUTED)
		o.draw_circle(sp, 15, Color(col, 0.9))
		o.draw_arc(sp, 15, 0, TAU, 20, Color.WHITE, 2)
		o.draw_string(UI.font_bold, sp + Vector2(-5, 6), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	for k in _marks.size():
		var mp: Vector2 = _board.xf * _marks[k]
		o.draw_circle(mp, 17, UI.GOLD)
		o.draw_string(UI.font_bold, mp + Vector2(-6, 7), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.INK)
	# lens rim, light ring and crosshair
	var c := _lc
	o.draw_arc(c, _lr + 6, 0, TAU, 64, Color(0.05, 0.05, 0.06), 14)
	o.draw_arc(c, _lr + 13, 0, TAU, 64, Color(0.75, 0.77, 0.8), 3)
	for k in 12:
		var a := k * TAU / 12.0
		o.draw_circle(c + Vector2(cos(a), sin(a)) * (_lr + 6), 2.5, Color(1, 1, 0.9, 0.9))
	var aim := Color(1, 1, 1, 0.55)
	if _target >= 0:
		aim = UI.GOLD
		o.draw_arc(c, 34, -PI / 2, -PI / 2 + TAU * clampf(_dwell / 0.55, 0.0, 1.0), 32, UI.GOLD, 5)
	o.draw_arc(c, 26, 0, TAU, 32, aim, 2)
	for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		o.draw_line(c + v * 12, c + v * 40, aim, 2)
	o.draw_string(UI.font_bold, c + Vector2(_lr * 0.45, _lr - 12), "×%.1f" % _zoom, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.7))
	if _flash > 0.0:
		var a2 := clampf(_flash, 0.0, 1.0)
		var w := UI.font_bold.get_string_size(_flash_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var r := Rect2(c + Vector2(-w * 0.5 - 14, _lr + 22), Vector2(w + 28, 36))
		if r.end.y > size.y - 190:
			r.position.y = c.y - _lr - 60
		o.draw_rect(r, Color(0, 0, 0, 0.7 * a2))
		o.draw_string(UI.font_bold, r.position + Vector2(14, 25), _flash_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(UI.GOLD, a2))


# ---------------------------------------------------------------- decision

## Pins the spot under the crosshair; on an existing mark it takes the mark away.
func _mark() -> void:
	if _pick != null:
		return
	var bp := _bp(_lc)
	for k in _marks.size():
		if bp.distance_to(_marks[k]) < 18.0:
			_marks.remove_at(k)
			Sfx.play_pitch("click", 0.8)
			_over.queue_redraw()
			return
	if _marks.size() < 9:
		_marks.append(bp)
		Sfx.play("pop")
		Sfx.vibrate(15)
		_over.queue_redraw()


## What the game writes down. Without hints a named fault would give the answer away, so only traces of an old
## repair that the player really marked count.
func _signs() -> Array:
	if _guide:
		return _found.map(func(d): return d.sign)
	var out := []
	for d in _board.defects:
		if d.sign == "prev_solder" and _zoom >= float(d.zmin) and _marks.any(func(m): return m.distance_to(d.pos) < float(d.r) + 15.0):
			out.append(d.sign)
	return out


func _fitting() -> Array:
	var out := []
	for f in Data.FAULTS:
		var fd: Dictionary = Data.FAULTS[f]
		if fd.cat == _cat and _found.any(func(d): return d.sign == Data.FAULT_SIGN.get(f, "")):
			out.append(fd.fix)
	return out


func _decide() -> void:
	if _pick != null:
		return
	Game.scope_found(inst, _signs())
	var card := UI.card(UI.PANEL, 20, 24)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(640, 0)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(card)
	_pick = card
	var v := UI.vbox(10)
	card.add_child(v)
	v.add_child(UI.title(tr("SCOPE_RESULT"), 26))
	var any_fault := false
	for d in _found:
		var h := UI.hbox(10)
		var sg: String = d.sign
		var col := UI.MUTED if sg == "dust" else (UI.WARN if sg == "prev_solder" else UI.DANGER)
		h.add_child(UI.icon("scan-eye", col, 26))
		var tv := UI.vbox(0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(UI.label(tr("SIGN_" + sg.to_upper()), 19, UI.TEXT, true, UI.font_bold))
		tv.add_child(UI.label(tr("SIGN_" + sg.to_upper() + "_D"), 16, UI.MUTED, true))
		h.add_child(tv)
		v.add_child(h)
		if sg != "dust" and sg != "prev_solder":
			any_fault = true
	if not _guide:
		v.add_child(UI.label(tr("RP_SC_MARKS").format({"n": _marks.size()}), 20, UI.MUTED, true))
	elif not any_fault:
		v.add_child(UI.label(tr("SCOPE_CLEAN"), 18, UI.MUTED, true))
	var methods: Array = Data.REPAIR_METHODS.get(_cat, [])
	var good := _fitting() if _guide else []
	if methods.is_empty():
		v.add_child(UI.label(tr("SCOPE_REPLACE_ONLY"), 18, UI.WARN, true, UI.font_bold))
	else:
		v.add_child(UI.label(tr("SCOPE_HOW"), 19, UI.ACCENT, false, UI.font_bold))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		v.add_child(grid)
		for m in methods:
			var need: String = Data.FIX_TOOL.get(m, "")
			var locked: bool = need != "" and not Game.tools.has(need)
			var label: String = tr("FIX_M_" + str(m).to_upper())
			if m == "chip":
				label += "\n" + tr("CHIPS_HAVE").format({"n": Game.chip_count(inst.id)})
			if locked:
				label += "\n" + tr("NEED") + ": " + tr("TOOL_" + need.to_upper())
			var mid: String = m
			var b := UI.button(label, func(): _finish(mid), UI.CARD2, 80, 19, Data.METHOD_ICONS.get(m, "wrench"))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = locked
			if m in good and not locked:
				UI.color_button(b, UI.GREEN)
			grid.add_child(b)
	v.add_child(UI.button(tr("SCOPE_NOT_NOW"), func(): _finish(""), UI.CARD2, 60, 19))
	UI.pop_in(card)


func _finish(m: String) -> void:
	if (not _found.is_empty() or not _marks.is_empty()) and _pick == null:
		Game.scope_found(inst, _signs())
	done.emit({"method": m, "found": _found.map(func(d): return d.sign)})
