extends Control
## The storage room in 3D: steel racks with a box for every part you own, your computers on the bottom shelf.
## Swipe sideways to walk along the racks, tap a box to take it (it opens and the part is in your hand), hold a
## box to carry it to another shelf. Where a box stands is kept in the part itself: inst.sh = [rack, shelf],
## inst.so = order on the shelf (the same keys in a pc).

signal details(inst: Dictionary)
signal pc_picked(pc: Dictionary)
signal to_bench(inst: Dictionary)
signal pc_to_bench(pc: Dictionary)

const BAY := 1.16          # distance between racks
const INNER := 1.04        # usable width of a shelf
const DEPTH := 0.46
const DECK := 0.035
const ROW_H := [0.56, 0.31, 0.26, 0.25, 0.24]
## box sizes: width, height, depth
const SIZES := {"case": Vector3(0.29, 0.52, 0.44), "pc": Vector3(0.25, 0.5, 0.42), "mb": Vector3(0.27, 0.27, 0.08), "psu": Vector3(0.22, 0.135, 0.18),
	"gpu": Vector3(0.32, 0.195, 0.09), "cool": Vector3(0.155, 0.185, 0.15), "cpu": Vector3(0.115, 0.115, 0.08),
	"ram": Vector3(0.15, 0.073, 0.05), "sto": Vector3(0.125, 0.095, 0.05)}
const ROW_OF := {"pc": 0, "case": 0, "psu": 1, "mb": 1, "gpu": 2, "cool": 3, "cpu": 4, "ram": 4, "sto": 4}
const ORDER := ["pc", "case", "psu", "mb", "gpu", "cool", "cpu", "ram", "sto"]
const BRANDS := {"NVIDIA": "76b900", "AMD": "e2231a", "Intel": "0a78d1", "ASUS": "3c8ddb", "MSI": "d8232a", "Gigabyte": "f07a1c", "Corsair": "f2c230",
	"Samsung": "2f62d8", "Kingston": "d62b3a", "Noctua": "b07a56", "Seasonic": "c9a45c", "be": "f08a24", "DeepCool": "28b8b0", "Arctic": "5cc0ee"}

var main: Node

var _vp: SubViewport
var _cam: Camera3D
var _racks: Node3D
var _items: Array = []         # {k: "part"|"pc", d: inst or pc, cat, size, node, at}
var _bays := 2
var _x := 0.0                  # camera along the racks
var _to := 0.0
var _press := Vector2.INF
var _press_t := 0.0
var _hit := -1
var _mode := ""                # "", "walk", "carry", "turn"
var _speed := 0.0
var _finger := Vector2.ZERO
var _faces := {}               # part id + state -> material
var _pics := {}                # a drawn picture must stay loaded
var _mats := {}
var _held := {}                # what is in the hand: {item, root, box, part, flaps, card}
var _shade: MeshInstance3D
var _dots: Control
var _yaw := 0.0
var _pitch := 0.0
var _hint: Label


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.handle_input_locally = false
	box.add_child(_vp)
	_build_room()
	_dots = Control.new()
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dots.draw.connect(_draw_dots)
	add_child(_dots)
	var pad := StyleBoxFlat.new()
	pad.bg_color = Color(UI.DARK, 0.78)
	pad.set_corner_radius_all(18)
	pad.set_content_margin_all(10)
	_hint = UI.label(tr("ST_HOLD"), 18, UI.TEXT, true)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_left = 40
	_hint.offset_right = -40
	_hint.offset_top = -80
	_hint.offset_bottom = -12
	_hint.add_theme_stylebox_override("normal", pad)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.visible = int(Game.settings.get("store_seen", 0)) < 3
	Game.settings["store_seen"] = int(Game.settings.get("store_seen", 0)) + 1
	add_child(_hint)
	fill()


# ---------------------------------------------------------------- the room

func _mat(tex: String, scale := Vector3.ONE, tint := Color.WHITE, rough := 0.9) -> StandardMaterial3D:
	var key := tex + str(scale) + str(tint)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = tint
		if tex != "":
			m.albedo_texture = load("res://art/store/%s.jpg" % tex)
		m.uv1_scale = scale
		m.roughness = rough
		_mats[key] = m
	return _mats[key]


func _box(parent: Node3D, sz: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


func _build_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0d1113")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aab9c4")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 2.6
	env.tonemap_exposure = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -24, 0)
	sun.light_color = Color("ffeed6")
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 7.0
	sun.shadow_blur = 1.6
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 34
	_cam.near = 0.05
	_vp.add_child(_cam)
	_cam.current = true
	_racks = Node3D.new()
	_vp.add_child(_racks)
	# dims the room behind what is in the hand
	_shade = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(6, 6)
	_shade.mesh = q
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.03, 0.045, 0.05, 0.0)
	_shade.material_override = sm
	_shade.position = Vector3(0, 0, -1.6)
	_shade.visible = false
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cam.add_child(_shade)


static func row_y(row: int) -> float:
	var y := 0.10
	for i in row:
		y += float(ROW_H[i]) + DECK
	return y


func _build_racks() -> void:
	for c in _racks.get_children():
		_racks.remove_child(c)
		c.queue_free()
	var len := _bays * BAY + 3.0
	var mid := (_bays - 1) * BAY * 0.5
	_box(_racks, Vector3(len, 0.02, 3.4), Vector3(mid, -0.01, 0.9), _mat("floor", Vector3(len * 0.9, 3.0, 1)))
	_box(_racks, Vector3(len, 3.0, 0.04), Vector3(mid, 1.5, -0.34), _mat("wall", Vector3(len * 1.2, 3.4, 1)))
	var steel := _mat("post", Vector3(1, 6, 1), Color.WHITE, 0.45)
	var beam := _mat("", Vector3.ONE, Color("b5531c"), 0.6)
	var deck := _mat("chip", Vector3(3, 2, 1))
	var top := row_y(5)
	for i in _bays + 1:
		var px := (i - 0.5) * BAY
		for z in [DEPTH * 0.5, -DEPTH * 0.5]:
			_box(_racks, Vector3(0.05, top + 0.16, 0.035), Vector3(px, (top + 0.16) * 0.5, z), steel)
		for r in 6:
			_box(_racks, Vector3(0.02, 0.02, DEPTH), Vector3(px, row_y(r) - DECK - 0.06, 0), steel)
	for b in _bays:
		for r in 6:
			var y := row_y(r)
			_box(_racks, Vector3(BAY - 0.05, DECK * 0.6, DEPTH - 0.02), Vector3(b * BAY, y - DECK * 0.3, 0), deck)
			_box(_racks, Vector3(BAY - 0.05, 0.055, 0.022), Vector3(b * BAY, y - 0.030, DEPTH * 0.5), beam)
		var sign := Label3D.new()
		sign.text = tr("ST_RACK").format({"n": b + 1})
		sign.font = UI.font_bold
		sign.font_size = 64
		sign.pixel_size = 0.0008
		sign.modulate = Color("20160c")
		sign.outline_size = 0
		sign.position = Vector3(b * BAY, row_y(5) - 0.030, DEPTH * 0.5 + 0.0125)
		_racks.add_child(sign)


# ---------------------------------------------------------------- what stands where

func _size_of(cat: String) -> Vector3:
	return SIZES.get(cat, SIZES.cpu)


## Everything that needs a place. Nodes are kept when the same thing is still here.
func fill() -> void:
	var old := {}
	for it in _items:
		old[it.id] = it
	_items = []
	for pc in Game.pcs:
		if str(pc.get("owner", "")) == "me" and int(pc.uid) != Game.bench_pc and not (pc.parts as Dictionary).is_empty():
			_items.append({"id": "pc%d" % int(pc.uid), "k": "pc", "d": pc, "cat": "pc", "size": SIZES.pc, "node": null})
	for i in Game.inventory:
		var cat := str(Game.part(i).get("cat", "cpu"))
		_items.append({"id": "p%d" % int(i.u), "k": "part", "d": i, "cat": cat, "size": _size_of(cat), "node": null})
	for it in _items:
		if old.has(it.id):
			it.node = old[it.id].node
			old.erase(it.id)
	for id in old:
		if old[id].node != null:
			(old[id].node as Node).queue_free()
	_items.sort_custom(func(a, b): return ORDER.find(a.cat) < ORDER.find(b.cat))
	_place_all()
	if _items.is_empty():
		_hint.text = tr("SH_STORE_EMPTY") + ". " + tr("SH_STORE_EMPTY_D")
		_hint.visible = true
	elif _hint.text != tr("ST_HOLD"):
		_hint.text = tr("ST_HOLD")


func _row(bay: int, row: int, but: Variant = null) -> Array:
	var out: Array = _items.filter(func(it): return it.d.has("sh") and int(it.d.sh[0]) == bay and int(it.d.sh[1]) == row and not is_same(it, but))
	out.sort_custom(func(a, b): return float(a.d.get("so", 0)) < float(b.d.get("so", 0)))
	return out


## Side by side from the left, small boxes of one kind on top of each other. Returns {at: [Vector2], w: width}.
func _pack(list: Array, row: int) -> Dictionary:
	var at: Array = []
	var x := 0.0
	var y := 0.0
	var prev := ""
	var pw := 0.0
	for it in list:
		var s: Vector3 = it.size
		if it.cat == prev and it.cat != "pc" and y + s.y <= float(ROW_H[row]) - 0.02:
			at.append(Vector2(x - pw - 0.012 + s.x * 0.5, y))
			y += s.y
			continue
		at.append(Vector2(x + s.x * 0.5, 0))
		x += s.x + 0.012
		y = s.y
		pw = s.x
		prev = it.cat
	return {"at": at, "w": x - 0.012}


func _fits(it: Dictionary, bay: int, row: int, index := -1) -> bool:
	if it.size.y > float(ROW_H[row]) - 0.015:
		return false
	var list := _row(bay, row, it)
	list.insert(list.size() if index < 0 else index, it)
	return _pack(list, row).w <= INNER


func _find_place(it: Dictionary) -> void:
	var row: int = ROW_OF.get(it.cat, 4)
	var bay := 0
	while not _fits(it, bay, row):
		bay += 1
	var last := _row(bay, row, it)
	it.d["sh"] = [bay, row]
	it.d["so"] = float(last[-1].d.so) + 1.0 if not last.is_empty() else 0.0


func _place_all(fly := false) -> void:
	for it in _items:
		if it.d.has("sh") and (not _fits(it, int(it.d.sh[0]), int(it.d.sh[1]), 0)):
			it.d.erase("sh")
	for it in _items:
		if not it.d.has("sh"):
			_find_place(it)
	var need := 2
	for it in _items:
		need = maxi(need, int(it.d.sh[0]) + 2)
	if need != _bays or _racks.get_child_count() == 0:
		_bays = need
		_build_racks()
	var k := 0
	for b in _bays:
		for r in ROW_H.size():
			var list := _row(b, r)
			var p := _pack(list, r)
			for i in list.size():
				var it: Dictionary = list[i]
				# small turns: nobody puts boxes down perfectly
				var h := float((int(it.d.get("u", it.d.get("uid", 0))) * 37) % 11 - 5)
				var a: Vector2 = p.at[i]
				it["at"] = Vector3(b * BAY - INNER * 0.5 + a.x, row_y(r) + a.y, DEPTH * 0.5 - it.size.z * 0.5 - 0.03 - absf(h) * 0.002)
				if it.node == null:
					it.node = _make(it)
					_vp.add_child(it.node)
					it.node.position = it.at
				elif it.node.position.distance_to(it.at) > 0.001:
					var t := create_tween()
					t.tween_interval(minf(0.5, k * 0.02) if fly else 0.0)
					if fly:
						t.tween_property(it.node, "position", it.at + Vector3(0, 0.03, 0.30), 0.2).set_trans(Tween.TRANS_SINE)
					t.tween_property(it.node, "position", it.at, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
					k += 1
				it.node.rotation.y = deg_to_rad(h * (0.35 if it.cat in ["gpu", "mb"] else 0.6))
	_to = clampf(_to, 0, (_bays - 1) * BAY)
	_dots.queue_redraw()


## Lay everything out again. how: type, price, state, name.
func sort_by(how: String) -> void:
	drop_held()
	var key := func(it: Dictionary) -> Variant:
		if it.k == "pc":
			return 0
		match how:
			"price":
				return -Game.value(it.d)
			"state":
				return -int(it.d.get("c", 100))
			"name":
				return Data.short_name(str(it.d.id))
		return str(it.d.id)
	_items.sort_custom(func(a, b):
		var ca := ORDER.find(a.cat)
		var cb := ORDER.find(b.cat)
		return key.call(a) < key.call(b) if ca == cb else ca < cb)
	for it in _items:
		it.d.erase("sh")
	Sfx.play("whoosh")
	_place_all(true)


# ---------------------------------------------------------------- boxes

func _is_new(inst: Dictionary) -> bool:
	return int(inst.get("c", 100)) >= 98 and float(inst.get("d", 0.0)) < 0.05 and not inst.get("b", false)


static func brand_color(id: String) -> Color:
	var first := id.split(" ")[0]
	if BRANDS.has(first):
		return Color(BRANDS[first])
	return Color.from_hsv(fposmod(float(hash(first)) * 0.000137, 1.0), 0.62, 0.86)


func _make(it: Dictionary) -> Node3D:
	var root := Node3D.new()
	if it.k == "pc":
		var parts: Dictionary = it.d.parts
		if parts.has("case"):
			var c := _part_node(parts.case, "case")
			# the front of the case looks at us
			c.rotation.y = PI * 0.5
			c.scale = Vector3.ONE * 0.95
			var holder := Node3D.new()
			holder.add_child(c)
			holder.position.y = it.size.y * 0.5 - 0.015
			root.add_child(holder)
			var tag := Label3D.new()
			tag.text = str(tr(str(it.d.get("name", "PC"))))
			tag.font = UI.font_bold
			tag.font_size = 40
			tag.pixel_size = 0.0007
			tag.outline_size = 12
			tag.position = Vector3(0, 0.06, it.size.z * 0.5 + 0.05)
			root.add_child(tag)
			return root
	var s: Vector3 = it.size
	var fresh: bool = it.k == "part" and _is_new(it.d)
	var body := _box(root, s, Vector3(0, s.y * 0.5, 0), _side_mat(it, fresh))
	body.name = "body"
	var f := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(s.x, s.y)
	f.mesh = q
	f.position = Vector3(0, s.y * 0.5, s.z * 0.5 + 0.0008)
	f.material_override = _face(it, fresh)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(f)
	return root


func _side_mat(it: Dictionary, fresh: bool) -> StandardMaterial3D:
	if fresh:
		return _mat("", Vector3.ONE, Color("1b2024").lerp(brand_color(str(it.d.id)), 0.10), 0.55)
	return _mat("kraft", Vector3(1.5, 1, 1), Color(0.80, 0.78, 0.76))


## The printed front of a box, drawn once per model and state.
func _face(it: Dictionary, fresh: bool) -> StandardMaterial3D:
	var id := str(it.d.get("id", "PC"))
	var key := id + str(fresh)
	if _faces.has(key):
		return _faces[key]
	var s: Vector3 = it.size
	var px := Vector2i(int(s.x * 1300), int(s.y * 1300))
	if s.x < 0.2:
		px *= 2
	var vp := SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var c := Control.new()
	c.size = Vector2(px)
	c.draw.connect(_print_front.bind(c, it, fresh))
	vp.add_child(c)
	var m := StandardMaterial3D.new()
	m.albedo_texture = vp.get_texture()
	m.roughness = 0.5 if fresh else 0.95
	m.albedo_color = Color(0.94, 0.94, 0.94) if fresh else Color(0.82, 0.80, 0.78)
	_faces[key] = m
	return m


func _print_front(c: Control, it: Dictionary, fresh: bool) -> void:
	var w := c.size.x
	var h := c.size.y
	var u := minf(w, h) / 100.0
	var id := str(it.d.get("id", "PC"))
	var name := Data.short_name(id)
	var path := PartModels.thumb(id)
	var pic: Texture2D = load(path) if path != "" else null
	_pics[path] = pic
	_pics["kraft"] = load("res://art/store/kraft.jpg")
	var f := UI.font_bold
	if fresh:
		var col := brand_color(id)
		c.draw_rect(Rect2(0, 0, w, h), Color("15191c"))
		c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.52, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.30, h)]), col.darkened(0.45))
		c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.47, 0), Vector2(w * 0.52, 0), Vector2(w * 0.30, h), Vector2(w * 0.25, h)]), col)
		if pic:
			var z := minf(w * 0.72, h * 0.86)
			c.draw_texture_rect(pic, Rect2(w - z * 0.98, (h - z) * 0.36, z, z), false)
		c.draw_rect(Rect2(0, h * 0.74, w, h * 0.26), Color(0.05, 0.06, 0.07, 0.86))
		c.draw_rect(Rect2(0, h * 0.74, w, u * 1.6), col)
		var fs := _fit(f, name, w * 0.92, int(h * 0.15))
		c.draw_string(f, Vector2(w * 0.04, h * 0.92), name, HORIZONTAL_ALIGNMENT_LEFT, w * 0.92, fs, Color.WHITE)
		c.draw_string(f, Vector2(w * 0.04, h * 0.17), id.split(" ")[0].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, int(h * 0.11), Color.WHITE)
		return
	# plain cardboard with a label
	c.draw_texture_rect(load("res://art/store/kraft.jpg"), Rect2(0, 0, w, h), true)
	c.draw_rect(Rect2(w * 0.40, 0, w * 0.20, h * 0.20), Color(0.86, 0.78, 0.60, 0.55))      # tape
	c.draw_rect(Rect2(0, 0, w, h), Color(0.25, 0.16, 0.08, 0.35), false, u * 1.5)
	var ink := Color(0.22, 0.14, 0.08, 0.75)
	for i in 2:                                                                           # this side up
		var ax := w * 0.06 + i * u * 9.0
		c.draw_line(Vector2(ax + u * 3, h * 0.10), Vector2(ax + u * 3, h * 0.10 + u * 10), ink, u * 1.6)
		c.draw_colored_polygon(PackedVector2Array([Vector2(ax, h * 0.10 + u * 3), Vector2(ax + u * 3, h * 0.10 - u * 2.5), Vector2(ax + u * 6, h * 0.10 + u * 3)]), ink)
	var lab := Rect2(w * 0.07, h * 0.30, w * 0.86, h * 0.60)
	c.draw_rect(Rect2(lab.position + Vector2(u, u * 1.4), lab.size), Color(0, 0, 0, 0.22))
	c.draw_rect(lab, Color("eeece2"))
	var z2 := minf(lab.size.y * 0.92, lab.size.x * 0.46)
	if pic:
		c.draw_rect(Rect2(lab.position + Vector2(u * 2, (lab.size.y - z2) * 0.5), Vector2(z2, z2)), Color("39434a"))
		c.draw_texture_rect(pic, Rect2(lab.position + Vector2(u * 2, (lab.size.y - z2) * 0.5), Vector2(z2, z2)), false)
	var tx := lab.position.x + z2 + u * 5
	var tw := lab.end.x - tx - u * 2
	var fs2 := int(maxf(u * 9.0, lab.size.y * 0.19))
	c.draw_multiline_string(f, Vector2(tx, lab.position.y + fs2 * 1.05), name, HORIZONTAL_ALIGNMENT_LEFT, tw, _fit(f, name, tw * 1.8, fs2), 2, Color("16191b"))
	var bx := tx
	var rr := hash(id)
	while bx < lab.end.x - u * 4:                                                          # barcode
		var bw := u * (0.7 + float(rr % 3) * 0.6)
		c.draw_rect(Rect2(bx, lab.end.y - lab.size.y * 0.24, bw, lab.size.y * 0.17), Color("16191b"))
		bx += bw + u * (0.8 + float((rr / 3) % 3) * 0.5)
		rr = (rr * 1103515245 + 12345) & 0x7fffffff
	if it.k == "part":
		c.draw_string(f, Vector2(w * 0.5, h * 0.24), tr("ST_USED"), HORIZONTAL_ALIGNMENT_RIGHT, w * 0.43, int(u * 12), ink)


func _fit(f: Font, text: String, width: float, fs: int) -> int:
	while fs > 8 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs


## The real part, centred on the origin.
func _part_node(inst: Dictionary, cat: String) -> Node3D:
	var n: Node3D = main.world.make_part(str(inst.id), cat)
	main.world.style_part(n, cat, str(inst.id), inst)
	var panel := n.find_child("PANEL", true, false) as Node3D
	if panel:
		panel.visible = true
	var hold := Node3D.new()
	hold.add_child(n)
	var bb := AABB()
	var first := true
	for mi in main.world.meshes_of(n):
		var xf: Transform3D = mi.transform
		var p: Node = mi.get_parent()
		while p != hold:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	n.position -= bb.get_center()
	hold.set_meta("reach", maxf(0.03, bb.size.length() * 0.5))
	return hold


# ---------------------------------------------------------------- fingers

func _rect_of(it: Dictionary) -> Rect2:
	var s: Vector3 = it.size
	var a: Vector2 = _cam.unproject_position(it.at + Vector3(-s.x * 0.5, s.y, s.z * 0.5))
	var b: Vector2 = _cam.unproject_position(it.at + Vector3(s.x * 0.5, 0, s.z * 0.5))
	return Rect2(a, b - a).abs()


## Middle of a box on the screen, for tests.
func spot(id: String) -> Vector2:
	for it in _items:
		if it.id == id:
			return _rect_of(it).get_center()
	return Vector2.ZERO


func _item_at(p: Vector2) -> int:
	for i in _items.size():
		if _rect_of(_items[i]).grow(4).has_point(p):
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = e.position
			_finger = e.position
			_press_t = 0.0
			_speed = 0.0
			_mode = ""
			_hit = _item_at(e.position) if _held.is_empty() else -1
		else:
			if _mode == "carry":
				_drop_box(e.position)
			elif _mode == "" and _press != Vector2.INF:
				if not _held.is_empty():
					pass
				elif _hit >= 0:
					take(_items[_hit])
			elif _mode == "walk":
				_to = clampf(roundf((_x - _speed * 0.05) / BAY), 0, _bays - 1) * BAY
			_press = Vector2.INF
			_mode = ""
		accept_event()
	elif e is InputEventMouseMotion and _press != Vector2.INF:
		_finger = e.position
		if not _held.is_empty():
			_mode = "turn"
			_yaw += e.relative.x * 0.009
			_pitch = clampf(_pitch + e.relative.y * 0.007, -1.3, 1.3)
		elif _mode == "" and e.position.distance_to(_press) > 16.0:
			_mode = "walk"
		if _mode == "walk":
			_speed = e.relative.x
			_x = clampf(_x - e.relative.x * 0.0021, -0.25, (_bays - 1) * BAY + 0.25)
			_to = _x
		accept_event()


func _process(d: float) -> void:
	var tall := size.y / maxf(1.0, size.x)
	# the whole rack fits in any screen
	var need_h := row_y(5) + 0.24
	var need_w := BAY + 0.10
	var half := tan(deg_to_rad(_cam.fov * 0.5))
	var dist := maxf(need_h * 0.5 / half, need_w * 0.5 / (half / tall)) + DEPTH * 0.5
	if _press == Vector2.INF or _mode == "carry":
		_x = lerpf(_x, _to, minf(1.0, d * 9.0))
	_cam.position = Vector3(_x, need_h * 0.5 + 0.10, dist)
	_cam.rotation.x = -0.028
	for it in _items:
		if it.node != null and not is_same(_held.get("item"), it):
			it.node.visible = absf(it.at.x - _x) < BAY * 1.25
	if _press != Vector2.INF and _mode == "" and _hit >= 0:
		_press_t += d
		if _press_t > 0.32:
			_mode = "carry"
			Sfx.play("box")
			Sfx.vibrate(20)
	if _mode == "carry":
		if _finger.x > size.x - 60:
			_to = minf((_bays - 1) * BAY, _to + d * 1.6)
		elif _finger.x < 60:
			_to = maxf(0.0, _to - d * 1.6)
		var it2: Dictionary = _items[_hit]
		var p := _on_front(_finger, DEPTH * 0.5 + 0.22)
		it2.node.position = it2.node.position.lerp(p - Vector3(0, it2.size.y * 0.5, 0), minf(1.0, d * 18.0))
	if not _held.is_empty() and _held.has("part"):
		var pt: Node3D = _held.part
		if _press == Vector2.INF:
			_yaw += d * 0.35
		pt.rotation = Vector3(_pitch, _yaw, 0)
	_dots.queue_redraw()


func _on_front(p: Vector2, z: float) -> Vector3:
	var o := _cam.project_ray_origin(p)
	var n := _cam.project_ray_normal(p)
	return o + n * ((z - o.z) / n.z)


## A carried box is put down: the shelf under the finger, between its neighbours.
func _drop_box(p: Vector2) -> void:
	var it: Dictionary = _items[_hit]
	var at := _on_front(p, DEPTH * 0.5)
	var bay := clampi(int(roundf(at.x / BAY)), 0, _bays - 1)
	var row := -1
	for r in ROW_H.size():
		if at.y >= row_y(r) - 0.03 and at.y < row_y(r) + float(ROW_H[r]):
			row = r
	var ok := false
	if row >= 0:
		var list := _row(bay, row, it)
		var pos := _pack(list, row)
		var index := 0
		for i in list.size():
			if at.x > bay * BAY - INNER * 0.5 + pos.at[i].x:
				index = i + 1
		if _fits(it, bay, row, index):
			list.insert(index, it)
			it.d["sh"] = [bay, row]
			for i in list.size():
				list[i].d["so"] = float(i)
			ok = true
	if ok:
		Sfx.play("box")
	else:
		Sfx.play("bad")
		main.toast(tr("ST_NO_ROOM"), "warn")
	_place_all()


# ---------------------------------------------------------------- in the hand

## Take a box off the shelf: it comes close, opens, and the part is in the hand.
func take(it: Dictionary) -> void:
	if not _held.is_empty():
		return
	Sfx.play("box")
	_hint.visible = false
	var root := Node3D.new()
	_cam.add_child(root)
	_held = {"item": it, "root": root}
	it.node.visible = false
	_shade.visible = true
	var sm: StandardMaterial3D = _shade.material_override
	create_tween().tween_property(sm, "albedo_color:a", 0.80, 0.3)
	var from: Vector3 = _cam.global_transform.affine_inverse() * (it.at + Vector3(0, it.size.y * 0.5, 0))
	_yaw = -0.5
	_pitch = 0.25
	if it.k == "pc":
		var pc_node := _make(it)
		var turn := Node3D.new()
		pc_node.position.y = -it.size.y * 0.5
		turn.add_child(pc_node)
		root.add_child(turn)
		root.position = from
		create_tween().tween_property(root, "position", Vector3(0, 0.15, -1.75), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_held["part"] = turn
	else:
		var s: Vector3 = it.size
		var k := 0.23 / maxf(s.x, s.y)
		var fresh := _is_new(it.d)
		var b := _open_box(it, fresh)
		b.scale = Vector3.ONE * k
		root.add_child(b)
		_held["box"] = b
		b.position = from
		b.scale = Vector3.ONE
		var t := create_tween()
		t.set_parallel()
		t.tween_property(b, "position", Vector3(0, 0.05, -1.0), 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(b, "scale", Vector3.ONE * k, 0.38)
		t.tween_property(b, "rotation:x", 0.42, 0.38)
		t.chain().tween_callback(func(): Sfx.play("snap"))
		for i in 2:
			t.tween_property(b.get_node("flap%d" % i), "rotation:x", (-2.3 if i == 0 else 2.3), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.chain().tween_callback(_lift_part.bind(it))
		t.tween_property(b, "position", Vector3(0, -0.075, -1.06), 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_show_card(it)


func _lift_part(it: Dictionary) -> void:
	if _held.is_empty() or not is_same(_held.item, it):
		return
	var turn := Node3D.new()
	var p := _part_node(it.d, it.cat)
	var k := 0.118 / float(p.get_meta("reach"))
	if it.cat == "gpu":
		# the fans look at us
		p.rotation.x = -PI * 0.5
	elif not it.cat in ["case", "psu"]:
		p.rotation.y = PI
	turn.add_child(p)
	(_held.root as Node3D).add_child(turn)
	_held["part"] = turn
	turn.position = Vector3(0, -0.02, -1.0)
	turn.scale = Vector3.ONE * k * 0.55
	var t := create_tween().set_parallel()
	t.tween_property(turn, "position", Vector3(0, 0.135, -0.86), 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(turn, "scale", Vector3.ONE * k, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("pop")


## The same box made of five walls and two flaps, so that it can open.
func _open_box(it: Dictionary, fresh: bool) -> Node3D:
	var root := Node3D.new()
	var s: Vector3 = it.size
	var m := _side_mat(it, fresh)
	var inner := _mat("kraft", Vector3(1.5, 1, 1), Color(0.72, 0.70, 0.68))
	var w := 0.003
	_box(root, Vector3(s.x, w, s.z), Vector3(0, -s.y * 0.5, 0), inner)
	for z in [-1, 1]:
		_box(root, Vector3(s.x, s.y, w), Vector3(0, 0, z * (s.z * 0.5 - w)), m)
		_box(root, Vector3(s.x - w * 3, s.y, w), Vector3(0, 0, z * (s.z * 0.5 - w * 2.2)), inner)
	for x in [-1, 1]:
		_box(root, Vector3(w, s.y, s.z - w * 2), Vector3(x * (s.x * 0.5 - w * 0.5), 0, 0), m)
	var f := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(s.x, s.y)
	f.mesh = q
	f.position.z = s.z * 0.5 + 0.0008
	f.material_override = _face(it, fresh)
	root.add_child(f)
	for i in 2:
		var hinge := Node3D.new()
		hinge.name = "flap%d" % i
		hinge.position = Vector3(0, s.y * 0.5, (-0.5 if i == 0 else 0.5) * s.z)
		root.add_child(hinge)
		_box(hinge, Vector3(s.x, w, s.z * 0.5), Vector3(0, 0, (0.25 if i == 0 else -0.25) * s.z), m)
	return root


func _show_card(it: Dictionary) -> void:
	var card := UI.card(UI.PANEL, 26, 18)
	card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	card.offset_left = 14
	card.offset_right = -14
	card.offset_bottom = -14
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	_held["card"] = card
	var v := UI.vbox(10)
	card.add_child(v)
	var add := func(h: Control, key: String, icon: String, cb: Callable, color: Color, group: String) -> Button:
		var b := UI.button(tr(key), cb, color, 82, 22, icon)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_to_group("tut:" + group)
		h.add_child(b)
		return b
	if it.k == "pc":
		v.add_child(UI.label(tr(str(it.d.get("name", "PC"))), 26, UI.TEXT, false, UI.font_title))
		add.call(v, "SH_TO_BENCH", "wrench", func(): pc_to_bench.emit(it.d), UI.GREEN, "store_bench")
		var h0 := UI.hbox(10)
		v.add_child(h0)
		add.call(h0, "ST_BACK", "package-open", drop_held, UI.CARD2, "store_back")
		add.call(h0, "PH_AD", "tag", func(): pc_picked.emit(it.d), UI.CARD2, "store_sell")
	else:
		v.add_child(BasePanel.wrap_label(Data.short_name(str(it.d.id)), 26, UI.TEXT, true))
		var spec: String = Data.spec(str(it.d.id))
		if spec != "":
			v.add_child(BasePanel.wrap_label(spec, 18, UI.MUTED))
		var pc := Game.bench()
		var bare: bool = pc.is_empty() or not (pc.parts as Dictionary).has("case")
		if bare and it.cat == "case":
			add.call(v, "ST_BUILD", "wrench", func(): to_bench.emit(it.d), UI.GREEN, "store_bench")
		elif bare:
			v.add_child(BasePanel.wrap_label(tr("ST_NEED_CASE"), 18, UI.MUTED))
		elif not (pc.parts as Dictionary).has(it.cat):
			add.call(v, "ST_TO_PC", "pc-case", func(): to_bench.emit(it.d), UI.GREEN, "store_bench")
		else:
			v.add_child(BasePanel.wrap_label(tr("ST_BUSY"), 18, UI.MUTED))
		var h := UI.hbox(10)
		v.add_child(h)
		add.call(h, "ST_BACK", "package-open", drop_held, UI.CARD2, "store_back")
		add.call(h, "ST_MORE", "eye", func(): details.emit(it.d), UI.CARD2, "store_more")
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.25).set_delay(0.3)


func holding() -> bool:
	return not _held.is_empty()


## Close the box and put it back.
func drop_held() -> void:
	if _held.is_empty():
		return
	Sfx.play("box")
	var h := _held
	_held = {}
	if is_instance_valid(h.card):
		(h.card as Control).queue_free()
	(h.root as Node3D).queue_free()
	var n: Node3D = h.item.node
	if n != null and is_instance_valid(n):
		n.visible = true
		n.position = h.item.at + Vector3(0, 0.03, 0.35)
		create_tween().tween_property(n, "position", h.item.at, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var sm: StandardMaterial3D = _shade.material_override
	var t := create_tween()
	t.tween_property(sm, "albedo_color:a", 0.0, 0.22)
	t.tween_callback(func(): _shade.visible = not _held.is_empty())


func _draw_dots() -> void:
	if _bays < 2 or not _held.is_empty():
		return
	var n := int(roundf(_x / BAY))
	var x0 := size.x * 0.5 - (_bays - 1) * 13.0
	for i in _bays:
		_dots.draw_circle(Vector2(x0 + i * 26.0, 18), 6.0, UI.GREEN if i == n else Color(1, 1, 1, 0.28))
