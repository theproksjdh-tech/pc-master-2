extends Control
## Living city map. Static city meshes (city_build.gd), traffic (city_traffic.gd), pins, bottom card, van drive.
## Public: setup(main), show_city(id), select(place id), drive(place id), skip(), cancel(), driving(), refresh(),
## focus_van(). Signals: arrived(place, minutes) after Game.travel() was called once; home_pressed, shop_pressed,
## chat_pressed(client), city_shown(id).
## Tap targets: a pin is in group "tut:go_<place>"; while its card is open the Drive button is in that group instead.

signal arrived(place: String, minutes: int)
signal home_pressed
signal shop_pressed
signal chat_pressed(client: String)
signal city_shown(id: String)

const Build := preload("res://scripts/city/city_build.gd")
const Layout := preload("res://scripts/city/city_layout.gd")
const Traffic := preload("res://scripts/city/city_traffic.gd")
const CityMesh := preload("res://scripts/city/city_mesh.gd")
const Pin := preload("res://scripts/city/city_pin.gd")
const Train := preload("res://scripts/city/city_train.gd")
const STATIONS := {"c1": "station", "c2": "port_station", "c3": "tech_station"}
const TAP_SLOP := 16.0

var main: Control
var city := ""
var layout: Layout
var cam := Vector2.ZERO
var zoom := 0.5
var selected: Pin
var card: PanelContainer
var pins: Array[Pin] = []
var trips := 0                   ## finished trips, for tests

var _world := Node2D.new()
var _tinted := Node2D.new()
var _base := MeshInstance2D.new()
var _boats := Node2D.new()
var _ground := MeshInstance2D.new()
var _over := MeshInstance2D.new()
var _train_mi := MeshInstance2D.new()
var _lit := MeshInstance2D.new()
var _glow := MeshInstance2D.new()
var _traffic: Traffic
var _line := Line2D.new()
var _van := MeshInstance2D.new()
var _van_beam := MeshInstance2D.new()
var _pin_layer := Control.new()
var _hint: PanelContainer
var _hint_label: Label
var _me: Button
var _scene: Train
var _glide: Variant = null       ## camera target or null
var _glide_zoom := 0.0
var _vel := Vector2.ZERO
var _down := false
var _moved := 0.0
var _touch := {}
var _pinch := 0.0
var _pad := 0.0
var _legs: Array = []
var _leg_t := 0.0
var _route := PackedVector2Array()
var _dist := PackedFloat32Array()
var _dest := ""
var _clock := 0.0
var _ready_view := false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.load_fonts()
	_traffic = Traffic.new()
	add_child(_world)
	_world.add_child(_tinted)
	for n in [_base, _boats, _ground, _traffic, _over, _train_mi]:
		_tinted.add_child(n)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for n in [_lit, _glow, _traffic.beams, _traffic.lamps, _line, _van_beam, _van]:
		_world.add_child(n)
	for n in [_glow, _traffic.beams, _van_beam]:
		(n as CanvasItem).material = add
	_line.width = 7.0
	_line.default_color = Color(UI.GREEN, 0.75)
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_van.mesh = _van_mesh()
	var beam := CityMesh.new()
	beam.glow(Vector2(44, 0), Vector2(42, 20), Color(1.0, 0.93, 0.7, 0.6), 18)
	beam.glow(Vector2(0, 0), Vector2(36, 30), Color(UI.GREEN, 0.4), 18)
	_van_beam.mesh = beam.mesh()
	var tr_mesh := CityMesh.new()
	for k in 4:
		tr_mesh.round_rect(Rect2(k * -78.0, -9, 74, 18), 7.0, Color("e3e8e4"))
		tr_mesh.rect(k * -78.0 + 5, -4, 64, 8, Color("ffd98a"))
	_train_mi.mesh = tr_mesh.mesh()
	_pin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pin_layer)


func setup(m: Control) -> void:
	main = m


func _ready() -> void:
	_me = UI.icon_button("crosshair", func(): focus_van(), UI.PANEL, 80, UI.TEXT)
	_me.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_me.position = Vector2(-94, 14)
	_me.anchor_left = 1.0
	_me.anchor_right = 1.0
	_me.offset_left = -94
	_me.offset_right = -14
	_me.offset_top = 14
	_me.offset_bottom = 94
	add_child(_me)
	_hint = PanelContainer.new()
	_hint.add_theme_stylebox_override("panel", UI.box(Color(UI.DARK, 0.86), 20, 14))
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_bottom = -22
	_hint.offset_top = -22
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_label = UI.label("", 20, UI.TEXT, false, UI.font_bold)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_child(_hint_label)
	_hint.visible = false
	add_child(_hint)
	Game.orders_changed.connect(refresh)
	show_city(str(Game.city))


func _van_mesh() -> ArrayMesh:
	var b := CityMesh.new()
	b.round_rect(Rect2(-16, -6, 38, 19), 5.0, Color(0, 0, 0, 0.35))
	b.round_rect(Rect2(-19, -9.5, 38, 19), 5.0, Color("f4f7f2"))
	b.rect(8, -7, 5, 14, Color("1c262c"))
	b.rect(-17, -2.5, 23, 5, UI.GREEN)
	b.rect(16, -8, 2.5, 4, Color("fff4cc"))
	b.rect(16, 4, 2.5, 4, Color("fff4cc"))
	return b.mesh()


# ---------------------------------------------------------------- city, pins

func show_city(id: String) -> void:
	if not Layout.PLANS.has(id):
		return
	_close_card()
	if id != city:
		city = id
		var d: Dictionary = Build.city(id)
		layout = d.layout
		_base.mesh = d.base
		_ground.mesh = d.main
		_over.mesh = d.over
		_lit.mesh = d.lit
		_glow.mesh = d.glow
		_traffic.setup(layout)
		_make_boats()
		_ready_view = false
		cam = layout.world * 0.5
	_line.clear_points()
	refresh()
	_park_van()
	city_shown.emit(id)


func _make_boats() -> void:
	UI.clear(_boats)
	if float(layout.plan.sea) <= 0.0:
		return
	for k in 3:
		var b := CityMesh.new()
		var big := 1.0 + k * 0.45
		b.ellipse(Vector2(-10, 3) * big, Vector2(74, 15) * big, Color(0.8, 0.95, 1.0, 0.14), 18)
		b.poly(PackedVector2Array([Vector2(-48, -10) * big, Vector2(34, -10) * big, Vector2(56, 0) * big, Vector2(34, 10) * big, Vector2(-48, 10) * big]),
			[Color("a94e42"), Color("3f6f8f"), Color("5a666b")][k])
		b.round_rect(Rect2(Vector2(-42, -7) * big, Vector2(18, 14) * big), 3.0, Color("e8e6da"))
		for q in 3:
			b.rect((-16 + q * 15) * big, -7 * big, 12 * big, 14 * big, [Color("c99a3a"), Color("5b8f5d"), Color("c2573f")][(q + k) % 3])
		var mi := MeshInstance2D.new()
		mi.mesh = b.mesh()
		_boats.add_child(mi)


func refresh() -> void:
	if layout == null:
		return
	var sel_id := selected.id if selected != null else ""
	var sel_uid := int(selected.order.get("uid", -1)) if selected != null else -1
	selected = null
	UI.clear(_pin_layer)
	pins.clear()
	for pid in layout.places:
		var info: Dictionary = Data.PLACES[pid]
		var p := Pin.new()
		p.id = str(pid)
		p.world_pos = layout.places[pid].pin
		var short := "SH_PLACE_" + p.id.to_upper()
		p.text = tr(short) if tr(short) != short else tr("PLACE_" + p.id.to_upper())
		p.icon_name = str(info.icon)
		if Game.level < int(info.lvl):
			p.icon_name = "lock"
			p.ink = UI.MUTED
			p.note = tr("CT_LVL").format({"n": int(info.lvl)})
		elif not Game.is_open(p.id):
			p.note = tr("CT_CLOSED")
			p.note_icon = "clock"
			p.ink = UI.MUTED
		if Game.place == p.id:
			p.ring = UI.GREEN
		p.add_to_group("tut:go_" + p.id)
		_add_pin(p, sel_id == p.id)
	if city == "c1" and not layout.houses.is_empty():
		for o in Game.active_orders():
			var n := int(o.get("house", 0))
			var p := Pin.new()
			p.order = o
			p.world_pos = layout.houses[(n * layout.houses.size() / 12) % layout.houses.size()]
			p.letter = BasePanel.who(str(o.client)).substr(0, 1)
			p.fill = BasePanel.client_color(o)
			p.ink = Color.WHITE
			p.ring = UI.TEXT
			p.scale = Vector2(0.8, 0.8)
			_add_pin(p, sel_id == "" and int(o.uid) == sel_uid)
	if selected == null and card != null:
		_close_card()
	elif selected != null:
		selected.remove_from_group("tut:go_" + selected.id)
	_place_pins()


func _add_pin(p: Pin, on: bool) -> void:
	if on:
		selected = p
		p.ring = UI.TEXT
	_pin_layer.add_child(p)
	pins.append(p)


func _place_pins() -> void:
	for p in pins:
		p.position = _world.position + p.world_pos * zoom - p.size * 0.5


func _park_van() -> void:
	var here: bool = Game.city == city and layout.places.has(Game.place)
	_van.visible = here
	_van_beam.visible = here
	if here:
		var d: Vector2 = layout.places[Game.place].door
		_van.position = d + Vector2(22, -4)
		_van.rotation = 0.0
		_van_beam.position = _van.position
		_van_beam.rotation = 0.0


# ---------------------------------------------------------------- card

func select(id: String) -> void:
	for p in pins:
		if p.id == id and id != "":
			_select(p)


func _select(p: Pin) -> void:
	_close_card()
	selected = p
	p.queue_redraw()
	Sfx.play("pop")
	if p.id != "":
		p.remove_from_group("tut:go_" + p.id)
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 28, 18))
	card.anchor_right = 1.0
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = 10
	card.offset_right = -10
	card.offset_top = -10
	card.offset_bottom = -10
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(card)
	var v := UI.vbox(12)
	card.add_child(v)
	if p.id == "":
		_client_card(v, p.order)
	else:
		_place_card(v, p.id)
	UI.pop_in(card)
	_glide = p.world_pos
	_glide_zoom = maxf(zoom, 0.78)
	var way := PackedVector2Array()
	if p.id != "" and Game.city == city and p.id != Game.place and layout.places.has(Game.place):
		way = layout.route(Game.place, p.id)
	_line.points = way


func _head(v: VBoxContainer, left: Control, title: String, sub: String) -> void:
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(left)
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(BasePanel.wrap_label(title, 25, UI.TEXT, true))
	tv.add_child(BasePanel.wrap_label(sub, 18, UI.MUTED))
	h.add_child(UI.icon_button("x", func(): _close_card(), UI.CARD, 68, UI.MUTED))


func _place_card(v: VBoxContainer, id: String) -> void:
	var info: Dictionary = Data.PLACES[id]
	var locked: bool = Game.level < int(info.lvl)
	_head(v, BasePanel.disc("lock" if locked else str(info.icon), UI.MUTED if locked else UI.TEXT, 76), BasePanel.place_name(id),
		tr("CT_SOLD_STATION") if id.ends_with("station") else tr("CT_SOLD_" + id.to_upper()))
	var facts := UI.hbox(8)
	v.add_child(facts)
	if int(info.close) - int(info.open) < 24:
		facts.add_child(UI.badge("%02d:00 - %02d:00" % [int(info.open), int(info.close)], UI.TEXT, 18, "clock"))
	if id != "shop" and id != Game.place and not locked:
		facts.add_child(UI.badge(tr("CT_MIN").format({"m": Game.travel_minutes(id)}), UI.TEXT, 18, "car"))
	if id == Game.place:
		facts.add_child(UI.badge(tr("CT_HERE"), UI.GREEN, 18, "map-pin"))
	facts.visible = facts.get_child_count() > 0
	var thumbs := UI.hbox(8)
	var seen := {}
	if not locked:
		for it in Game.market(id):
			var pid := str(it.id)
			if not seen.has(pid) and seen.size() < 5:
				seen[pid] = true
				thumbs.add_child(UI.thumb(pid, 92))
	v.add_child(thumbs)
	thumbs.visible = not seen.is_empty()
	var b: Button
	if locked:
		b = UI.button(tr("CT_NEED_LVL").format({"n": int(info.lvl)}), Callable(), UI.CARD2, 88, 23, "lock")
		b.disabled = true
	elif id == "home":
		b = UI.primary(tr("CT_WORKSHOP"), func(): home_pressed.emit(), 88, "wrench")
		if Game.place != "home":
			b = UI.primary(tr("CT_DRIVE"), func(): drive(id), 88, "car")
	elif id == "shop":
		b = UI.primary(tr("CT_SHOP"), func(): shop_pressed.emit(), 88, "shopping-cart")
	elif id == Game.place:
		b = UI.button(tr("CT_HERE"), Callable(), UI.CARD2, 88, 23, "map-pin")
		b.disabled = true
	elif not Game.is_open(id):
		b = UI.button(tr("CT_OPENS").format({"h": "%02d:00" % int(info.open)}), Callable(), UI.CARD2, 88, 23, "clock")
		b.disabled = true
	else:
		b = UI.primary(tr("CT_DRIVE"), func(): drive(id), 88, "car")
	b.add_to_group("tut:go_" + id)
	v.add_child(b)


func _client_card(v: VBoxContainer, o: Dictionary) -> void:
	var who := BasePanel.who(str(o.client))
	_head(v, UI.avatar(who, BasePanel.client_color(o), 76), who, tr("CT_CLIENT"))
	v.add_child(UI.primary(tr("CT_CHAT"), func(): chat_pressed.emit(str(o.client)), 88, "message-circle"))


func _close_card() -> void:
	if card != null:
		card.queue_free()
		card = null
	_line.clear_points()
	if selected != null:
		var id := selected.id
		selected.ring = UI.GREEN if id != "" and Game.place == id else (Color(0, 0, 0, 0) if id != "" else UI.TEXT)
		if id != "":
			selected.add_to_group("tut:go_" + id)
		selected.queue_redraw()
	selected = null
	_glide = null


## Back button: true when a card or a drive was closed.
func handle_back() -> bool:
	if driving():
		cancel()
		return true
	if card != null:
		_close_card()
		return true
	return false


# ---------------------------------------------------------------- drive

func driving() -> bool:
	return _dest != ""


## Drive to a place, by road or by road + train + road. Game.travel() is called once, on arrival.
func drive(id: String) -> void:
	if driving() or not Data.PLACES.has(id) or id == Game.place:
		return
	if not Game.unlocked(id) or not Game.is_open(id):
		Sfx.play("bad")
		return
	_dest = id
	_legs.clear()
	var from := str(Game.place)
	var c1 := str(Data.PLACES[from].city)
	var c2 := str(Data.PLACES[id].city)
	if c1 == c2:
		_legs.append({"road": [from, id], "city": c1})
	else:
		if from != str(STATIONS[c1]):
			_legs.append({"road": [from, STATIONS[c1]], "city": c1})
		_legs.append({"train": [c1, c2]})
		if id != str(STATIONS[c2]):
			_legs.append({"road": [STATIONS[c2], id], "city": c2})
	_close_card()
	_hint_label.text = "%s\n%s" % [tr("CT_WAY").format({"p": BasePanel.place_name(id)}), tr("CT_SKIP")]
	_hint.visible = true
	_me.visible = false
	Sfx.play("power")
	Sfx.vibrate(20)
	_next_leg()


func _next_leg() -> void:
	_leg_t = 0.0
	if _legs.is_empty():
		_finish()
		return
	var g: Dictionary = _legs[0]
	if g.has("train"):
		_scene = Train.new()
		_scene.caption = "%s  >  %s" % [tr("CITY_" + str(g.train[0]).to_upper()), tr("CITY_" + str(g.train[1]).to_upper())]
		add_child(_scene)
		move_child(_scene, _hint.get_index())
		Sfx.play("whoosh")
		return
	if city != str(g.city):
		show_city(str(g.city))
	_route = layout.route(str(g.road[0]), str(g.road[1]))
	_dist.clear()
	var sum := 0.0
	for i in _route.size():
		if i > 0:
			sum += _route[i].distance_to(_route[i - 1])
		_dist.append(sum)
	_line.points = _route
	_line.default_color = Color(UI.GREEN, 0.45)
	_traffic.van_on = true
	_van.visible = true
	_van_beam.visible = true
	_pin_layer.modulate.a = 0.55
	_glide = null


func _leg_time(g: Dictionary) -> float:
	if g.has("train"):
		return 2.4
	return clampf(_dist[_dist.size() - 1] / 460.0, 2.0 if _legs_two() else 3.0, 3.0 if _legs_two() else 5.0)


func _legs_two() -> bool:
	return str(Data.PLACES[_dest].city) != str(Game.city)


func _along(s: float) -> Vector2:
	s = clampf(s, 0.0, _dist[_dist.size() - 1])
	var i := clampi(_dist.bsearch(s), 1, _dist.size() - 1)
	var part := _dist[i] - _dist[i - 1]
	return _route[i - 1].lerp(_route[i], (s - _dist[i - 1]) / part if part > 0.01 else 1.0)


func _step_drive(dt: float) -> void:
	var g: Dictionary = _legs[0]
	_leg_t += dt
	var t := clampf(_leg_t / _leg_time(g), 0.0, 1.0)
	if g.has("train"):
		_scene.t = t
	else:
		# soft start and stop, even speed between
		var e := t * t * (3.0 - 2.0 * t)
		var s := _dist[_dist.size() - 1] * lerpf(t, e, 0.65)
		var p := _along(s)
		var d := (_along(s + 16.0) - _along(s - 16.0)).normalized()
		_van.position = p - Layout.right(d) * 7.0 * smoothstep(0.02, 0.12, t) * (1.0 - smoothstep(0.88, 0.98, t))
		if d.length() > 0.5:
			_van.rotation = d.angle()
			_traffic.van_dir = d
		_van_beam.position = _van.position
		_van_beam.rotation = _van.rotation
		_traffic.van_pos = _van.position
		var k := 1.0 - exp(-5.0 * dt)
		cam = cam.lerp(_van.position + d * 60.0, k)
		zoom = lerpf(zoom, 1.25, 1.0 - exp(-2.5 * dt))
	if t >= 1.0:
		_end_leg()


func _end_leg() -> void:
	if _legs.is_empty():
		return
	_legs.pop_front()
	_drop_scene()
	_next_leg()


func _drop_scene() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null


func skip() -> void:
	if driving():
		_finish()


func _stop() -> void:
	_legs.clear()
	_drop_scene()
	_dest = ""
	_traffic.van_on = false
	_line.clear_points()
	_line.default_color = Color(UI.GREEN, 0.75)
	_pin_layer.modulate.a = 1.0
	_hint.visible = false
	_me.visible = true


func cancel() -> void:
	_stop()
	show_city(str(Game.city))


func _finish() -> void:
	var id := _dest
	_stop()
	var mins: int = Game.travel(id)
	trips += 1
	show_city(str(Game.city))
	_glide = layout.places[Game.place].pin if layout.places.has(Game.place) else null
	_glide_zoom = 0.8
	Sfx.vibrate(35)
	if Game.place == id:
		arrived.emit(id, mins)


func focus_van() -> void:
	if driving():
		return
	if city != str(Game.city):
		show_city(str(Game.city))
	if layout.places.has(Game.place):
		_glide = layout.places[Game.place].pin
		_glide_zoom = 0.9


# ---------------------------------------------------------------- frame

## 0 in the daytime, 1 at night.
static func night(minute: int) -> float:
	var h := minute / 60.0
	return maxf(smoothstep(16.0, 20.5, h), 1.0 - smoothstep(5.0, 8.0, h))


func _min_zoom() -> float:
	return maxf(size.x / layout.world.x, size.y / layout.world.y)


func _process(dt: float) -> void:
	if layout == null or size.x < 10.0 or not is_visible_in_tree():
		return
	dt = minf(dt, 0.05)
	_clock += dt
	if not _ready_view:
		_ready_view = true
		zoom = _min_zoom()
		cam = layout.world * 0.5
	_traffic.step(dt)
	if driving():
		_step_drive(dt)
	elif _glide != null:
		var k := 1.0 - exp(-7.0 * dt)
		cam = cam.lerp(_glide, k)
		zoom = lerpf(zoom, _glide_zoom, k)
		if cam.distance_to(_glide) < 2.0 and absf(zoom - _glide_zoom) < 0.01:
			_glide = null
	elif not _down and _vel.length() > 4.0:
		cam -= _vel * dt / zoom
		_vel *= exp(-4.0 * dt)
	_pad = lerpf(_pad, card.size.y + 10.0 if card != null else 0.0, 1.0 - exp(-10.0 * dt))
	_apply_camera()
	var n := night(int(Game.minute))
	var dusk := maxf(0.0, 1.0 - absf(n - 0.5) * 2.0)
	_tinted.modulate = Color.WHITE.lerp(Color(0.52, 0.58, 0.76), n) * Color(1.0, 1.0 - 0.1 * dusk, 1.0 - 0.2 * dusk)
	_lit.modulate.a = lerpf(0.12, 1.0, n)
	_glow.modulate.a = lerpf(0.08, 1.0, n)
	_traffic.beams.modulate.a = lerpf(0.1, 1.0, n)
	_van_beam.modulate.a = lerpf(0.5, 1.0, n)
	# train behind the station (monorail in the tech city), ships in the harbour
	_train_mi.position = Vector2(fposmod(_clock * 210.0, 4200.0) - 200.0, 60.0 if city != "c3" else float(layout.plan.ys[2]) - 1.0)
	for i in _boats.get_child_count():
		var b := _boats.get_child(i) as Node2D
		var span := layout.world.x + 400.0
		var x := fposmod(_clock * (16.0 + i * 5.0) + i * 620.0, span) - 200.0
		b.position = Vector2(x if i != 1 else layout.world.x - x, float(layout.plan.sea) + 330.0 + i * 62.0 + sin(_clock + i) * 2.0)
		b.scale.x = 1.0 if i != 1 else -1.0


func _apply_camera() -> void:
	zoom = clampf(zoom, _min_zoom(), 2.0)
	var view := Vector2(size.x, size.y - _pad)
	var half := view * 0.5 / zoom
	cam.x = clampf(cam.x, half.x, maxf(half.x, layout.world.x - half.x))
	cam.y = clampf(cam.y, half.y, maxf(half.y, layout.world.y - half.y))
	_world.scale = Vector2(zoom, zoom)
	_world.position = view * 0.5 - cam * zoom
	_place_pins()


# ---------------------------------------------------------------- fingers

func _gui_input(e: InputEvent) -> void:
	if layout == null:
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_down = true
				_moved = 0.0
				_vel = Vector2.ZERO
			elif _down:
				_down = false
				if _moved < TAP_SLOP:
					_tap(e.position)
			accept_event()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(1.1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1, e.position)
			accept_event()
	elif e is InputEventMouseMotion and _down:
		_moved += e.relative.length()
		if driving() or _touch.size() > 1 or _moved < TAP_SLOP:
			return
		_glide = null
		cam -= e.relative / zoom
		_vel = _vel.lerp((e.velocity as Vector2).limit_length(2600.0), 0.5)
		accept_event()


## Two fingers: pinch to zoom.
func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag) or not is_visible_in_tree() or layout == null:
		return
	if e is InputEventScreenTouch:
		if e.pressed and get_global_rect().has_point(e.position):
			_touch[e.index] = e.position
		else:
			_touch.erase(e.index)
		_pinch = 0.0
		if _touch.size() > 1:
			_moved = 999.0
			_vel = Vector2.ZERO
	elif _touch.has(e.index):
		_touch[e.index] = e.position
		if _touch.size() == 2 and not driving():
			var p: Array = _touch.values()
			var a: Vector2 = p[0]
			var b: Vector2 = p[1]
			var d := a.distance_to(b)
			if _pinch > 10.0 and d > 10.0:
				_zoom_at(d / _pinch, (a + b) * 0.5 - global_position)
			_pinch = d


func _zoom_at(k: float, at: Vector2) -> void:
	if driving():
		return
	_glide = null
	var under := (at - _world.position) / zoom
	zoom = clampf(zoom * k, _min_zoom(), 2.0)
	cam = under - (at - Vector2(size.x, size.y - _pad) * 0.5) / zoom
	_apply_camera()


func _tap(at: Vector2) -> void:
	if driving():
		skip()
		return
	var best: Pin = null
	var near := 60.0
	for p in pins:
		var d := (p.position + p.size * 0.5).distance_to(at)
		if d < near:
			near = d
			best = p
	if best != null:
		_select(best)
	elif card != null:
		_close_card()
