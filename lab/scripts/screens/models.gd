extends Control
## 3D gallery of workshop props: a grid of thumbnails and a turntable viewer on a pedestal.
## Data: res://content/models.json (written by models/build.py); meshes and thumbnails in res://models/.
## Needs nothing from Game / Data and opens with no setup. Emits done(null) once when the player leaves.

signal done(result)

var main  # the hub passes itself in if the script declares this var (not needed here)

const CONTENT := "res://content/models.json"
const CATS := [["all", "MODELS_CAT_ALL"], ["tools", "MODELS_CAT_TOOLS"], ["diag", "MODELS_CAT_DIAG"],
	["cooling", "MODELS_CAT_COOL"], ["other", "MODELS_CAT_OTHER"]]
const CAT_COLOR := {"tools": Color("2f8cff"), "diag": Color("8b5cf6"), "cooling": Color("10a5e8"),
	"other": Color("f08c00")}
const FOV := 26.0
const PITCH_MIN := -0.05
const PITCH_MAX := 1.3
const ZOOM_MIN := 0.55
const ZOOM_MAX := 1.55
const SPIN := 0.45

var _items: Array = []
var _list: Array = []      # items of the chosen category
var _cat := "all"
var _closed := false
var _gallery: Control
var _grid: GridContainer
var _scroll: ScrollContainer
var _chips: HFlowContainer
var _view: Control         # the viewer; null while the grid is shown
var _index := 0

# viewer state
var _vp: SubViewport
var _stage: TextureRect
var _turn: Node3D          # turns the model and the pedestal shadow
var _holder: Node3D        # the model, scaled to radius 1
var _pedestal: MeshInstance3D
var _plinth: MeshInstance3D
var _blob: MeshInstance3D
var _blob_mat: StandardMaterial3D
var _cam: Camera3D
var _spinners: Array = []
var _name: Label
var _desc: Label
var _count: Label
var _tag: Label
var _missing: Control
var _yaw := 0.0
var _pitch := 0.45
var _zoom := 1.0
var _home := Vector2(-0.6, 0.45)
var _target := Vector3.ZERO
var _foot := 1.0
var _height := 1.0
var _yaw_vel := 0.0
var _idle := 0.0
var _dragging := false
var _moved := 0.0
var _last_tap := -10.0
var _clock := 0.0
var _touches := {}
var _pinch_from := 0.0
var _pinch_zoom := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_items = _load_items()
	_build_gallery()
	_fill_grid()


func _load_items() -> Array:
	var f := FileAccess.open(CONTENT, FileAccess.READ)
	if not f:
		return []
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return []
	var list: Array = d.get("models", [])
	return list


## Text of a language map for the current locale, falling back to English.
static func _text(map: Dictionary) -> String:
	var loc := TranslationServer.get_locale()
	if map.has(loc):
		return str(map[loc])
	for k in map:
		if str(k).substr(0, 2) == loc.substr(0, 2):
			return str(map[k])
	return str(map.get("en", ""))


func _close() -> void:
	if _closed:
		return
	_closed = true
	done.emit(null)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _view:
			close_viewer()
		else:
			_close()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _view:
			close_viewer()
		else:
			_close()


# ---------------------------------------------------------------- gallery

func _build_gallery() -> void:
	_gallery = Control.new()
	_gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gallery.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_gallery)
	var root := UI.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 14
	root.offset_right = -14
	root.offset_top = 14
	root.offset_bottom = -10
	_gallery.add_child(root)

	var head := UI.glow_card(Color("2f8cff"), Color("5b5cf0"), 14, 26)
	root.add_child(head)
	var hh := UI.hbox(12)
	head.add_child(hh)
	var back := UI.icon_button("arrow-left", _close, UI.CARD, 80)
	hh.add_child(back)
	var hv := UI.vbox(0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(hv)
	var title := UI.title(tr("MODELS_TITLE"), 30, UI.ON_DARK)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(title)
	hv.add_child(UI.label(tr("MODELS_SUB").format({"n": _items.size()}), 17, Color(1, 1, 1, 0.85), true))
	hh.add_child(UI.icon("rotate-3d", UI.ON_DARK, 46))

	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 8)
	_chips.add_theme_constant_override("v_separation", 8)
	_chips.alignment = FlowContainer.ALIGNMENT_CENTER
	root.add_child(_chips)
	_fill_chips()

	_scroll = UI.scroll()
	root.add_child(_scroll)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_bottom", 12)
	_scroll.add_child(m)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_child(_grid)


func _fill_chips() -> void:
	UI.clear(_chips)
	for c in CATS:
		var id: String = c[0]
		var sel := id == _cat
		var col: Color = CAT_COLOR.get(id, UI.ACCENT) if sel else UI.CARD
		var b := UI.button(tr(c[1]), func(): set_category(id), col, 62, 19)
		b.custom_minimum_size.x = 96
		_chips.add_child(b)


## Shows one category ("all", "tools", "diag", "cooling", "other").
func set_category(id: String) -> void:
	_cat = id
	_fill_chips()
	_fill_grid()
	_scroll.scroll_vertical = 0


func _fill_grid() -> void:
	UI.clear(_grid)
	_list = []
	for it in _items:
		if _cat == "all" or str(it.get("cat", "")) == _cat:
			_list.append(it)
	if _list.is_empty():
		var l := UI.label(tr("MODELS_EMPTY"), 22, UI.MUTED, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_grid.columns = 1
		_grid.add_child(l)
		return
	_grid.columns = 3 if size.x >= 620.0 or size.x == 0.0 else 2
	for i in _list.size():
		_grid.add_child(_card(i))


func _card(i: int) -> Control:
	var it: Dictionary = _list[i]
	var col: Color = CAT_COLOR.get(str(it.get("cat", "")), UI.ACCENT)
	var card := UI.card(UI.CARD, 8, 22)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := UI.vbox(4)
	card.add_child(v)
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", UI.box(Color(col, 0.11), 18, 2))
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(disc)
	var tex := TextureRect.new()
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.custom_minimum_size = Vector2(100, 190)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tp := str(it.get("thumb", ""))
	if tp != "" and ResourceLoader.exists(tp):
		tex.texture = load(tp)
	else:
		tex.texture = Icons.tex("box", 192)
		tex.modulate = col
	disc.add_child(tex)
	var name_map: Dictionary = it.get("name", {})
	var l := UI.label(_text(name_map), 17, UI.TEXT, true, UI.font_bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = 46
	l.max_lines_visible = 2
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_constant_override("line_spacing", -2)
	v.add_child(l)
	# a tap opens the model; a drag is left to the scroll container
	var press := [Vector2.ZERO, false]
	card.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				press[0] = e.global_position
				press[1] = true
				card.pivot_offset = card.size * 0.5
				card.create_tween().tween_property(card, "scale", Vector2(0.97, 0.97), 0.06)
			else:
				card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.15)
				if press[1] and e.global_position.distance_to(press[0]) < 24.0:
					open_viewer(i)
				press[1] = false
		elif e is InputEventMouseMotion and press[1] and e.global_position.distance_to(press[0]) >= 24.0:
			press[1] = false
			card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.15))
	return card


# ---------------------------------------------------------------- viewer

## Opens the 3D viewer on the i-th model of the current category.
func open_viewer(i: int) -> void:
	if _view or _list.is_empty():
		return
	Sfx.play("open")
	Sfx.vibrate(15)
	_gallery.visible = false
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_add_backdrop()

	var root := UI.vbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 14
	root.offset_right = -14
	root.offset_top = 14
	root.offset_bottom = -14
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(root)

	var head := UI.card(UI.CARD, 12, 26)
	root.add_child(head)
	var hh := UI.hbox(12)
	head.add_child(hh)
	hh.add_child(UI.icon_button("arrow-left", close_viewer, UI.CARD2, 80))
	var hv := UI.vbox(0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(hv)
	_name = UI.label("", 26, UI.TEXT, true, UI.font_title)
	_name.max_lines_visible = 2
	hv.add_child(_name)
	_tag = UI.label("", 17, UI.ACCENT, false, UI.font_bold)
	hv.add_child(_tag)
	_count = UI.label("", 19, UI.MUTED, false, UI.font_bold)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(_count)

	_stage = TextureRect.new()
	_stage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stage.stretch_mode = TextureRect.STRETCH_SCALE
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.gui_input.connect(_stage_input)
	root.add_child(_stage)

	_missing = Control.new()
	_missing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_missing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_missing.visible = false
	_stage.add_child(_missing)
	var mc := CenterContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_missing.add_child(mc)
	mc.add_child(UI.hero_icon("box", UI.MUTED, 200))

	var bottom := UI.card(UI.CARD, 16, 26)
	root.add_child(bottom)
	var bv := UI.vbox(10)
	bottom.add_child(bv)
	_desc = UI.label("", 20, UI.TEXT, true)
	_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc.custom_minimum_size.y = 84
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bv.add_child(_desc)
	var hint := UI.label(tr("MODELS_HINT"), 16, UI.MUTED, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(hint)
	var row := UI.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_child(row)
	row.add_child(UI.icon_button("chevron-left", func(): step(-1), UI.CARD2, 88))
	row.add_child(_zoom_button("-", func(): zoom_by(1.2)))
	row.add_child(UI.icon_button("rotate-ccw", reset_view, UI.CARD2, 88))
	row.add_child(_zoom_button("+", func(): zoom_by(1.0 / 1.2)))
	row.add_child(UI.icon_button("chevron-right", func(): step(1), UI.CARD2, 88))

	_build_stage()
	_stage.resized.connect(_resize_stage)
	_index = clampi(i, 0, _list.size() - 1)
	_show(_index, true)


func _zoom_button(sign_text: String, cb: Callable) -> Button:
	var b := UI.button(sign_text, cb, UI.CARD2, 88, 40)
	b.custom_minimum_size = Vector2(88, 88)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", UI.font_title)
	return b


func close_viewer() -> void:
	if not _view:
		return
	Sfx.play("flip")
	_view.queue_free()
	_view = null
	_vp = null
	_spinners = []
	_touches.clear()
	_dragging = false
	_gallery.visible = true


## Soft studio gradient with a light spot behind the model.
func _add_backdrop() -> void:
	var back := Gradient.new()
	back.set_color(0, Color("eef4fe"))
	back.set_color(1, Color("b3c2e3"))
	var base := GradientTexture2D.new()
	base.gradient = back
	base.fill_from = Vector2(0.5, 0.0)
	base.fill_to = Vector2(0.5, 1.0)
	base.width = 4
	base.height = 256
	var spot := Gradient.new()
	spot.set_color(0, Color(1, 1, 1, 0.95))
	spot.add_point(0.55, Color(1, 1, 1, 0.45))
	spot.set_color(spot.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var glow := GradientTexture2D.new()
	glow.gradient = spot
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(0.5, 1.0)
	glow.width = 256
	glow.height = 256
	for pair in [[base, Rect2(0, 0, 1, 1)], [glow, Rect2(-0.2, 0.12, 1.4, 0.66)]]:
		var r := TextureRect.new()
		r.texture = pair[0]
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var area: Rect2 = pair[1]
		r.anchor_left = area.position.x
		r.anchor_top = area.position.y
		r.anchor_right = area.end.x
		r.anchor_bottom = area.end.y
		_view.add_child(r)


func _build_stage() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(720, 720)
	_view.add_child(_vp)
	_stage.texture = _vp.get_texture()

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.93, 0.95, 1.0)
	sm.sky_horizon_color = Color(0.72, 0.77, 0.9)
	sm.ground_horizon_color = Color(0.6, 0.64, 0.76)
	sm.ground_bottom_color = Color(0.22, 0.25, 0.33)
	sm.sky_curve = 0.25
	sm.ground_curve = 0.1
	sm.sun_angle_max = 0.0
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	# in gl_compatibility the sky's ambient ignores ambient_light_energy, so the ambient is a colour
	# (the sky is only used for the reflections on metal)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 0.96)
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	_add_light(Vector3(-0.55, 0.95, 0.75), Color(1.0, 0.95, 0.88), 0.85)
	_add_light(Vector3(0.95, 0.3, 0.45), Color(0.87, 0.91, 1.0), 0.32)
	_add_light(Vector3(0.35, 0.55, -0.85), Color(0.82, 0.88, 1.0), 0.55)

	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.05
	_cam.far = 60.0
	_vp.add_child(_cam)

	_turn = Node3D.new()
	_vp.add_child(_turn)
	_holder = Node3D.new()
	_turn.add_child(_holder)

	_pedestal = MeshInstance3D.new()
	_pedestal.mesh = _disc(1.0, 1.0, 1.0, Color("d5ddf0"), 0.8)
	_turn.add_child(_pedestal)
	_plinth = MeshInstance3D.new()
	_plinth.mesh = _disc(1.0, 1.035, 1.0, Color("7a8cc4"), 0.5)
	_turn.add_child(_plinth)

	_blob = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	_blob.mesh = quad
	_blob_mat = StandardMaterial3D.new()
	_blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blob_mat.albedo_color = Color(0.09, 0.13, 0.27)
	_blob.material_override = _blob_mat
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turn.add_child(_blob)


static func _round_shadow() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.34))
	g.add_point(0.5, Color(1, 1, 1, 0.18))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 128
	gt.height = 128
	return gt


static func _disc(top: float, bottom: float, h: float, color: Color, rough: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 72
	c.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	c.material = m
	return c


## No shadow maps: in gl_compatibility a shadow casting light is added in sRGB space (an extra pass) and
## blows the colours out, and it is costly on phones. The contact shadow is a baked texture instead.
func _add_light(from: Vector3, color: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_vp.add_child(l)
	l.look_at_from_position(from, Vector3.ZERO, Vector3.UP)


func _resize_stage() -> void:
	if not _vp:
		return
	# render at the screen's pixel size (the canvas is 720 wide), capped to keep phones cool
	var scale_px := clampf(get_viewport().get_screen_transform().get_scale().x, 1.0, 1.5)
	var s := (_stage.size * scale_px).floor()
	if s.x >= 16 and s.y >= 16:
		_vp.size = Vector2i(int(s.x), int(s.y))
		_apply_camera()


func _show(i: int, instant := false) -> void:
	_index = posmod(i, _list.size())
	var it: Dictionary = _list[_index]
	var name_map: Dictionary = it.get("name", {})
	var desc_map: Dictionary = it.get("desc", {})
	_name.text = _text(name_map)
	_desc.text = _text(desc_map)
	_count.text = "%d / %d" % [_index + 1, _list.size()]
	var cat := str(it.get("cat", "other"))
	var key := "MODELS_CAT_COOL" if cat == "cooling" else "MODELS_CAT_" + cat.to_upper()
	_tag.text = tr(key)
	_tag.add_theme_color_override("font_color", CAT_COLOR.get(cat, UI.ACCENT))
	var view: Array = it.get("view", [35.0, 28.0])
	_home = Vector2(-deg_to_rad(float(view[0])), clampf(deg_to_rad(float(view[1])), PITCH_MIN, PITCH_MAX))
	_load_model(str(it.get("glb", "")), str(it.get("shadow", "")))
	_yaw = _home.x
	_pitch = _home.y
	_zoom = 1.0
	_yaw_vel = 0.0
	_idle = -0.8
	_apply_camera()
	if not instant:
		_holder.scale = _holder.scale * 0.75
		var full: Vector3 = _holder.get_meta("full_scale", _holder.scale)
		_holder.create_tween().tween_property(_holder, "scale", full, 0.3).set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT)


## Loads a GLB, scales it to radius 1 and puts it on the pedestal.
func _load_model(path: String, shadow_path: String) -> void:
	for c in _holder.get_children():
		c.queue_free()
		_holder.remove_child(c)
	_spinners = []
	_holder.scale = Vector3.ONE
	_holder.position = Vector3.ZERO
	var ps: PackedScene = null
	if path != "" and ResourceLoader.exists(path):
		ps = load(path) as PackedScene
	_missing.visible = ps == null
	_pedestal.visible = ps != null
	_blob.visible = ps != null
	if ps == null:
		return
	var node := ps.instantiate() as Node3D
	_holder.add_child(node)
	_mark_colors(node)
	var box := _bounds(node, Transform3D.IDENTITY)
	var radius := maxf(box.size.length() * 0.5, 0.001)
	var k := 1.0 / radius
	var c := box.get_center()
	node.position = -Vector3(c.x, box.position.y, c.z)
	_holder.scale = Vector3.ONE * k
	_holder.set_meta("full_scale", _holder.scale)
	# the model turns, so frame the cylinder it sweeps, not its box
	var foot := maxf(_swept_radius(node, Transform3D.IDENTITY) * k, 0.2)
	_height = box.size.y * k
	_foot = foot
	var pr := foot * 1.06 + 0.04
	_target = Vector3(0, _height * 0.46, 0)
	_pedestal.scale = Vector3(pr, 0.05, pr)
	_pedestal.position = Vector3(0, -0.026, 0)
	_plinth.scale = Vector3(pr * 1.05, 0.055, pr * 1.05)
	_plinth.position = Vector3(0, -0.079, 0)
	# the baked texture covers a square of side 2 * 1.25 * swept radius (see models/render.py)
	var side := foot * 2.5
	if shadow_path != "" and ResourceLoader.exists(shadow_path):
		_blob_mat.albedo_texture = load(shadow_path)
	else:
		_blob_mat.albedo_texture = _round_shadow()
		side = foot * 2.3
	_blob.scale = Vector3(side, 1.0, side)
	_blob.position = Vector3(0, 0.003, 0)
	_find_spinners(node)


## Largest distance of a vertex from the vertical axis (the model is centred on it).
func _swept_radius(n: Node, xf: Transform3D) -> float:
	var best := 0.0
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := xf * v
				best = maxf(best, p.x * p.x + p.z * p.z)
		best = sqrt(best)
	for ch in n.get_children():
		best = maxf(best, _swept_radius(ch, xf))
	return best


## The GLBs store sRGB vertex colours. Compatibility uses them as they are; this flag keeps them right in
## a Forward+ project too.
func _mark_colors(n: Node) -> void:
	if n is MeshInstance3D:
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i) as BaseMaterial3D
			if m and m.vertex_color_use_as_albedo:
				m.vertex_color_is_srgb = true
	for c in n.get_children():
		_mark_colors(c)


func _find_spinners(n: Node) -> void:
	if n is Node3D and str(n.name).begins_with("spin_"):
		var axis := str(n.name).substr(5, 1)
		var v := Vector3.UP
		if axis == "x":
			v = Vector3.RIGHT
		elif axis == "y":
			v = Vector3.BACK
		_spinners.append([n, v])
	for c in n.get_children():
		_find_spinners(c)


func _bounds(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var empty := true
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		out = xf * (n as MeshInstance3D).get_aabb()
		empty = false
	for c in n.get_children():
		var a := _bounds(c, xf)
		if a.size != Vector3.ZERO:
			out = a if empty else out.merge(a)
			empty = false
	return out


## Camera distance that keeps a cylinder (radius, height) inside the frame at this elevation.
func _fit_distance(radius: float, height: float, pitch: float, fill: float) -> float:
	var aspect := float(_vp.size.x) / maxf(1.0, float(_vp.size.y))
	var tv := tan(deg_to_rad(FOV) * 0.5)
	var th := tv * aspect
	var to_cam := Vector3(0, sin(pitch), cos(pitch))
	var right := Vector3.RIGHT
	var up := to_cam.cross(right).normalized()
	var best := 0.5
	for i in 24:
		var a := TAU * i / 24.0
		for y in [0.0, height]:
			var q: Vector3 = Vector3(cos(a) * radius, y, sin(a) * radius) - _target
			var near := q.dot(to_cam)
			best = maxf(best, absf(q.dot(right)) / (th * fill) + near)
			best = maxf(best, absf(q.dot(up)) / (tv * fill) + near)
	return best


func _apply_camera() -> void:
	if not _cam or not _vp:
		return
	var dist := maxf(_fit_distance(_foot, _height, _home.y, 0.9),
		_fit_distance(_foot * 1.06 + 0.04, 0.0, _home.y, 1.0)) * _zoom
	_cam.position = _target + Vector3(0, sin(_pitch), cos(_pitch)) * dist
	_cam.look_at(_target, Vector3.UP)
	_turn.rotation.y = _yaw


## Zoom: factor < 1 comes closer.
func zoom_by(f: float) -> void:
	_zoom = clampf(_zoom * f, ZOOM_MIN, ZOOM_MAX)
	_idle = 0.0
	_apply_camera()


func reset_view() -> void:
	_yaw = _home.x
	_pitch = _home.y
	_zoom = 1.0
	_yaw_vel = 0.0
	_idle = 0.0
	_apply_camera()


## Previous / next model.
func step(d: int) -> void:
	Sfx.play("flip")
	_show(_index + d)


func _stage_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() == 2:
			var p: Array = _touches.values()
			_pinch_from = maxf(1.0, (p[0] as Vector2).distance_to(p[1]))
			_pinch_zoom = _zoom
			_dragging = false
		_idle = 0.0
	elif event is InputEventScreenDrag:
		if _touches.has(event.index):
			_touches[event.index] = event.position
		if _touches.size() == 2:
			var p: Array = _touches.values()
			var d := maxf(1.0, (p[0] as Vector2).distance_to(p[1]))
			_zoom = clampf(_pinch_zoom * _pinch_from / d, ZOOM_MIN, ZOOM_MAX)
			_idle = 0.0
			_apply_camera()
	elif event is InputEventMagnifyGesture:
		zoom_by(1.0 / maxf(0.1, event.factor))
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_by(1.0 / 1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_by(1.12)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = _touches.size() < 2
				_moved = 0.0
				_yaw_vel = 0.0
			else:
				if _moved < 14.0:
					if _clock - _last_tap < 0.35:
						reset_view()
					_last_tap = _clock
				_dragging = false
			_idle = 0.0
	elif event is InputEventMouseMotion and _dragging and _touches.size() < 2:
		_moved += event.relative.length()
		var dyaw: float = event.relative.x * 0.0095
		_yaw += dyaw
		_yaw_vel = dyaw * 30.0
		_pitch = clampf(_pitch + event.relative.y * 0.006, PITCH_MIN, PITCH_MAX)
		_idle = 0.0
		_apply_camera()


func _process(delta: float) -> void:
	_clock += delta
	if not _view or not _cam:
		return
	_idle += delta
	if not _dragging:
		if absf(_yaw_vel) > 0.02:
			_yaw += _yaw_vel * delta
			_yaw_vel = lerpf(_yaw_vel, 0.0, minf(1.0, delta * 3.5))
		if _idle > 2.2:
			_yaw += SPIN * delta * clampf((_idle - 2.2) / 1.2, 0.0, 1.0)
		_turn.rotation.y = _yaw
	for s in _spinners:
		(s[0] as Node3D).rotate_object_local(s[1], delta * 7.0)
