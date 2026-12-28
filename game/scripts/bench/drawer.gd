extends Control
## The drawer with the player's parts: one row of real pictures that slides sideways. Pull a picture up and the
## part is in the hand; a tap looks at it closely. Panels taken off the computer lie here too.
## No condition badges: what a part is worth is seen by looking at it.

signal taken(inst: Dictionary, at: Vector2)
signal moved(at: Vector2)
signal dropped(at: Vector2)
signal opened(inst: Dictionary)
signal panel_picked(id: String)      # "pane" or "bpane"

const Phys := preload("res://scripts/bench/phys.gd")
const CW := 142.0
const TOP := 66.0
const H := 248.0

var _items: Array = []               # inst dictionaries, or {"panel": id}
var _cats: Array = []
var _filter := ""
var _x := 0.0
var _speed := 0.0
var _press := Vector2.INF
var _item := -1
var _mode := ""                      # "", "scroll", "carry"
var _tex := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	custom_minimum_size.y = H
	Game.inventory_changed.connect(fill)
	Game.pcs_changed.connect(fill)
	fill()


func fill() -> void:
	if _mode == "carry":
		return
	_items.clear()
	_cats.clear()
	var pc := Game.bench()
	if _filter == "" and Phys.has(pc, "case"):
		if not Phys.panel_on(pc):
			_items.append({"panel": "pane"})
		if not Phys.on(pc, "case", "back", true):
			_items.append({"panel": "bpane"})
	for cat in Data.CATS:
		var any := false
		for i in Game.inventory:
			if str(Data.parts.get(str(i.id), {}).get("cat", "")) != cat:
				continue
			any = true
			if _filter in ["", cat]:
				_items.append(i)
		if any:
			_cats.append(cat)
	if _filter != "" and not _filter in _cats:
		_filter = ""
		fill()
		return
	_x = clampf(_x, minf(0.0, size.x - 24.0 - _items.size() * CW), 0.0)
	queue_redraw()


func rect_of(i: int) -> Rect2:
	return Rect2(12.0 + _x + i * CW, TOP, CW - 10.0, H - TOP - 14.0)


## Index of a part in the row, for tests.
func index_of(inst: Dictionary) -> int:
	for i in _items.size():
		if not _items[i].has("panel") and int(_items[i].u) == int(inst.u):
			return i
	return -1


func _cat_rect(i: int) -> Rect2:
	return Rect2(12.0 + i * 74.0, 4.0, 66.0, 56.0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = e.position
			_mode = ""
			_speed = 0.0
			_item = -1
			for i in _items.size():
				if rect_of(i).has_point(e.position):
					_item = i
		else:
			var at: Vector2 = e.global_position
			if _mode == "carry":
				_mode = ""
				dropped.emit(at)
				fill()
			elif _mode == "":
				_tap(e.position)
			_mode = ""
			_press = Vector2.INF
		accept_event()
	elif e is InputEventMouseMotion and _press != Vector2.INF:
		var off: Vector2 = e.position - _press
		if _mode == "" and off.length() > 16.0:
			if _item >= 0 and off.y < -absf(off.x) * 0.7:
				var it: Dictionary = _items[_item]
				if it.has("panel"):
					_press = Vector2.INF
					panel_picked.emit(str(it.panel))
				else:
					_mode = "carry"
					taken.emit(it, e.global_position)
			else:
				_mode = "scroll"
		if _mode == "carry":
			moved.emit(e.global_position)
		elif _mode == "scroll":
			_speed = e.relative.x
			_slide(e.relative.x)
		accept_event()


func _slide(dx: float) -> void:
	_x = clampf(_x + dx, minf(0.0, size.x - 24.0 - _items.size() * CW), 0.0)
	queue_redraw()


func _process(_d: float) -> void:
	if _press == Vector2.INF and absf(_speed) > 0.4:
		_speed *= 0.93
		_slide(_speed)


func _tap(p: Vector2) -> void:
	for i in _cats.size():
		if _cat_rect(i).has_point(p):
			_filter = "" if _filter == _cats[i] else str(_cats[i])
			_x = 0.0
			Sfx.play("click")
			fill()
			return
	if _item < 0:
		return
	var it: Dictionary = _items[_item]
	Sfx.play("pop")
	if it.has("panel"):
		panel_picked.emit(str(it.panel))
	else:
		opened.emit(it)


func _picture(id: String) -> Texture2D:
	if not _tex.has(id):
		var path := PartModels.thumb(id)
		_tex[id] = load(path) if path != "" else null
	return _tex[id]


func _draw() -> void:
	draw_style_box(UI.box(Color(UI.PANEL, 0.97), 26, 0), Rect2(0, 0, size.x, H + 30))
	for i in _cats.size():
		var r := _cat_rect(i)
		var sel: bool = _filter == _cats[i]
		draw_style_box(UI.box(UI.ACCENT if sel else UI.CARD, 16, 0), r)
		draw_texture_rect(Icons.tex(str(UI.CAT_ICONS[_cats[i]]), 48), Rect2(r.get_center() - Vector2(16, 16), Vector2(32, 32)), false, UI.ink(UI.ACCENT) if sel else UI.TEXT)
	if _items.is_empty():
		draw_string(UI.font_body, Vector2(20, TOP + 86), tr("HD_DRAWER_EMPTY"), HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 21, UI.MUTED)
		return
	for i in _items.size():
		var r := rect_of(i)
		if r.end.x < 0.0 or r.position.x > size.x:
			continue
		var it: Dictionary = _items[i]
		draw_style_box(UI.box(UI.PLATE, 18, 0), r)
		var pic := Rect2(r.position + Vector2(11, 4), Vector2(r.size.x - 22, r.size.x - 22))
		var name := ""
		if it.has("panel"):
			name = tr("HD_SIDE" if it.panel == "pane" else "HD_BACK")
			draw_texture_rect(Icons.tex("pc-case", 96), pic.grow(-18), false, UI.TEXT)
		else:
			name = Data.short_name(str(it.id))
			var tex := _picture(str(it.id))
			if tex:
				draw_texture_rect(tex, pic, false)
			else:
				draw_texture_rect(Icons.tex(str(UI.CAT_ICONS[str(Data.parts[it.id].cat)]), 96), pic.grow(-18), false, UI.MUTED)
		draw_multiline_string(UI.font_bold, Vector2(r.position.x + 5, r.end.y - 27), name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 10, 15, 2, UI.TEXT)
