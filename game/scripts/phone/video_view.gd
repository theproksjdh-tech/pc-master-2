extends Control
## One video lesson: the picture (learn/studio.gd played by learn/ghost.gd), the host who explains every step in a
## mumble, and under it the practice, the Book and the comments. Lives in BasePanel.chat like a conversation.

const Studio := preload("res://scripts/learn/studio.gd")
const Ghost := preload("res://scripts/learn/ghost.gd")
const Voice := preload("res://scripts/voice.gd")
const RED := Color("ff4d4d")
const SPEEDS := [1.0, 1.5, 2.0, 3.0]

var host: BasePanel
var client := ""
var deal: Dictionary = {}
var lesson: Dictionary = {}

var _studio: SubViewport
var _ghost: Control
var _film: Control            # clips the picture
var _pic: TextureRect
var _intro: Control
var _end: Control
var _cover: Control           # tap to pause
var _face: Control
var _say: Label
var _voice: Node
var _queue := ""              # line being said
var _i := 0
var _hold := 0.0
var _heard := ""
var _k := 0.0
var _bar: Control
var _pause := false
var _sp := 0
var _speed_b: Button
var _in_place := false
var _started := false
var _over := false
var _away := false
var _page: VBoxContainer
var _h := 800.0


func setup(h: BasePanel, l: Dictionary) -> void:
	host = h
	lesson = l


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_voice = Voice.new()
	add_child(_voice)
	var bg := ColorRect.new()
	bg.color = Color("0f0f12")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_h = clampf(host.size.y - 520.0, 700.0, 960.0)
	_film = Control.new()
	_film.clip_contents = true
	_film.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_film.offset_bottom = _h
	_film.mouse_filter = Control.MOUSE_FILTER_STOP
	_film.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not _over:
			_toggle())
	_film.add_to_group("tut:video")
	add_child(_film)
	_pic = TextureRect.new()
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film.add_child(_pic)
	_cover = Control.new()
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.visible = false
	_cover.draw.connect(func():
		_cover.draw_rect(Rect2(Vector2.ZERO, _cover.size), Color(0, 0, 0, 0.45))
		var c := _cover.size * 0.5
		_cover.draw_circle(c, 66, Color(0, 0, 0, 0.55), true, -1, true)
		_cover.draw_colored_polygon(PackedVector2Array([c + Vector2(-20, -32), c + Vector2(36, 0), c + Vector2(-20, 32)]), Color.WHITE))
	_film.add_child(_cover)
	_bar = Control.new()
	_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar.offset_top = _h - 8
	_bar.offset_bottom = _h + 8
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(func():
		var w := _bar.size.x
		_bar.draw_rect(Rect2(0, 4, w, 6), Color(1, 1, 1, 0.22))
		_bar.draw_rect(Rect2(0, 4, w * _k, 6), RED)
		_bar.draw_circle(Vector2(w * _k, 7), 10, RED, true, -1, true))
	add_child(_bar)
	var back_b := UI.icon_button("chevron-down", func(): host.close_chat(), Color(0, 0, 0, 0.5), 76, Color.WHITE)
	back_b.position = Vector2(14, 14)
	back_b.add_to_group("tut:back")
	add_child(back_b)
	_speed_b = UI.button("1x", func():
		_sp = (_sp + 1) % SPEEDS.size()
		_speed_b.text = "%sx" % str(SPEEDS[_sp]).trim_suffix(".0"), Color(0, 0, 0, 0.5), 76, 24)
	_speed_b.custom_minimum_size.x = 92
	_speed_b.position = Vector2(host.size.x - 106, 14)
	add_child(_speed_b)
	var sc := UI.scroll()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.offset_top = _h + 8
	add_child(sc)
	_page = UI.vbox(14)
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 18)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(m)
	m.add_child(_page)
	_build()
	position.x = 0
	position.y = host.size.y
	var t := create_tween()
	t.tween_property(self, "position:y", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_in_place = true
		(host.scroller.get_parent() as Control).visible = false
		if not _away:
			_film_it())


func _exit_tree() -> void:
	_stop()


func covers() -> bool:
	return _in_place


func refresh() -> void:
	pass


func back() -> bool:
	return false


func leave() -> void:
	_away = true
	_stop()
	(host.scroller.get_parent() as Control).visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween()
	t.tween_property(self, "position:y", host.size.y, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)


# ---------------------------------------------------------------- the page

func _build() -> void:
	UI.clear(_page)
	var id := str(lesson.id)
	# the host and what they are saying
	var row := UI.hbox(16)
	row.custom_minimum_size.y = 104
	_page.add_child(row)
	_face = Tg.avatar(str(lesson.host), 96)
	_face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_face.pivot_offset = Vector2(48, 92)
	row.add_child(_face)
	_say = BasePanel.wrap_label("", 24, Color("f3f5f7"))
	_say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_say.custom_minimum_size.y = 104
	_say.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_say)
	_page.add_child(BasePanel.wrap_label(Lessons.title(lesson), 27, Color.WHITE, true))
	_page.add_child(BasePanel.wrap_label("%s  ·  %s" % [BasePanel.who(str(lesson.host)), views(lesson)], 19, Color("9aa0a6")))
	var st := Lessons.stars(id)
	if st > 0:
		var h := UI.hbox(10)
		h.add_child(UI.badge(tr("LS_LEARNED"), Tg.GOOD, 18, "check"))
		h.add_child(BasePanel.Kit.stars(st, 28, 3, Color(1, 1, 1, 0.15)))
		_page.add_child(h)
	if Lessons.open(lesson):
		var go := UI.button(tr("LS_AGAIN" if st > 0 else "LS_PRACTICE"), practice, UI.GREEN, 92, 26, "hand")
		go.add_to_group("tut:practice")
		_page.add_child(go)
	else:
		_page.add_child(BasePanel.state_line({"text": tr("LS_LOCKED").format({"n": Lessons.level(lesson)}), "color": UI.WARN, "icon": "lock"}, 20))
	_page.add_child(UI.button(tr("LS_READ"), func(): open_book(host.main, str(lesson.book)), UI.CARD2, 76, 22, "book-open"))
	_page.add_child(BasePanel.section(tr("LS_COMMENTS")))
	var r := RandomNumberGenerator.new()
	r.seed = hash(id)
	var texts := [1, 2, 3, 4, 5, 6]
	var folk: Array = Data.CLIENTS.keys()
	for i in 3:
		var n: int = texts.pop_at(r.randi() % texts.size())
		var who: String = folk.pop_at(r.randi() % folk.size())
		_page.add_child(_comment(who, tr("LS_C%d" % n), r.randi_range(3, 900)))


func _comment(who: String, text: String, likes: int) -> Control:
	var h := UI.hbox(14)
	var a := Tg.avatar(who, 60)
	a.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(a)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UI.label(BasePanel.who(who), 18, Color("9aa0a6"), false, UI.font_bold))
	v.add_child(BasePanel.wrap_label(text, 21, Color("e8eaed")))
	var l := UI.hbox(8)
	l.add_child(UI.icon("heart", Color("9aa0a6"), 22))
	l.add_child(UI.label(str(likes), 17, Color("9aa0a6")))
	v.add_child(l)
	return h


static func views(l: Dictionary) -> String:
	var n := 1200 + absi(hash(str(l.id) + "v")) % 90000 + Game.day * (17 + absi(hash(str(l.id))) % 90)
	return Tg.t("LS_VIEWS").format({"n": UI.money(n).trim_prefix("$")})


## The Book over everything, at one article or at its front page.
static func open_book(main: Node, article := "") -> void:
	var got := {}
	main.run_minigame(load("res://scripts/screens/encyclopedia.gd"), func(g: Control): got["g"] = g, func(_r: Variant): pass)
	if article != "":
		got.g.open_article(article)


# ---------------------------------------------------------------- the film

func _film_it() -> void:
	_stop()
	_over = false
	_started = false
	_pause = false
	_cover.visible = false
	_k = 0.0
	_heard = ""
	if _end != null:
		_end.queue_free()
		_end = null
	_say.text = ""
	_make_intro()
	await get_tree().process_frame
	await get_tree().process_frame
	if _away or not is_inside_tree():
		return
	Lessons.sandbox(true)
	_studio = Studio.new()
	add_child(_studio)
	_studio.setup(lesson, host.size.x, _h)
	_pic.texture = _studio.get_texture()
	_pic.position = Vector2(0, -_studio.crop)
	_pic.size = Vector2(_studio.size)
	if _studio.game == null:
		return
	_ghost = Ghost.new()
	_ghost.g = _studio.game
	_ghost.size = Vector2(_studio.size)
	_ghost.position = _pic.position
	_ghost.talking = func(): return _queue != ""
	_film.add_child(_ghost)
	_film.move_child(_ghost, 1)
	_ghost.finished.connect(_finished)
	_talk(Lessons.hello(lesson))


func _stop() -> void:
	_queue = ""
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.free()
	_ghost = null
	if _studio != null and is_instance_valid(_studio):
		_pic.texture = null
		if is_instance_valid(_studio.game):
			_studio.game.free()
		_studio.free()
		Lessons.sandbox(false)
	_studio = null
	Engine.time_scale = 1.0


## The host's hello over a bright backdrop while the set is being built.
func _make_intro() -> void:
	if _intro != null:
		_intro.queue_free()
	_intro = Thumb.new()
	_intro.lesson = lesson
	_intro.intro = true
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_film.add_child(_intro)


func _finished() -> void:
	if _over:
		return
	_over = true
	_k = 1.0
	Lessons.mark(str(lesson.id), "seen", true)
	_talk(tr("LS_NOW_YOU"))
	_end = Control.new()
	_end.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_film.add_child(_end)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.05, 0.95)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end.add_child(shade)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end.add_child(cc)
	var v := UI.vbox(16)
	v.custom_minimum_size.x = 560
	cc.add_child(v)
	var t := UI.title(tr("LS_NOW_YOU"), 40, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if Lessons.open(lesson):
		v.add_child(UI.button(tr("LS_PRACTICE"), practice, UI.GREEN, 92, 26, "hand"))
	v.add_child(UI.button(tr("LS_AGAIN"), _film_it, UI.CARD2, 76, 22, "rotate-ccw"))
	var nx := _next_lesson()
	if not nx.is_empty():
		v.add_child(UI.button(Lessons.title(nx), func(): host.open_video(nx), UI.CARD2, 76, 20, "play"))
		(v.get_child(v.get_child_count() - 1) as Button).clip_text = true
	_end.modulate.a = 0.0
	create_tween().tween_property(_end, "modulate:a", 1.0, 0.3)


func _next_lesson() -> Dictionary:
	var at := Lessons.LIST.find(lesson)
	for i in range(1, Lessons.LIST.size()):
		var l: Dictionary = Lessons.LIST[(at + i) % Lessons.LIST.size()]
		if not Lessons.seen(str(l.id)):
			return l
	return {}


func practice() -> void:
	_stop()
	_away = true
	Lessons.practice(host.main, lesson, func(st: int):
		if not is_instance_valid(self):
			return
		_away = false
		_build()
		if st < 0:
			_film_over()
			return
		_film_over()
		var card: Control = host.main.dialog(tr("LS_OK_T" if st > 0 else "LS_BAD_T"), tr("LS_OK_D" if st > 0 else "LS_BAD_D"), [[tr("DONE"), func(): pass, UI.GREEN], [tr("LS_AGAIN"), practice, UI.CARD2]], true, "award" if st > 0 else "rotate-ccw")
		if st > 0:
			BasePanel.Kit.confetti(card, Vector2(360, 700), 110, 1.0)
			Sfx.play("win"))


## Nothing plays: the preview with a play button.
func _film_over() -> void:
	_make_intro()
	_over = false
	_started = false
	_say.text = Lessons.hello(lesson)
	_say.visible_characters = -1
	_cover.visible = true
	_film.move_child(_cover, -1)
	if _end != null:
		_end.queue_free()
		_end = null


func _toggle() -> void:
	Sfx.play("click")
	if _studio == null:
		_film_it()
		return
	_pause = not _pause
	_cover.visible = _pause
	if _pause:
		_film.move_child(_cover, -1)
	_studio.process_mode = Node.PROCESS_MODE_DISABLED if _pause else Node.PROCESS_MODE_INHERIT
	_ghost.paused = _pause


# ---------------------------------------------------------------- the host talks

func _talk(text: String) -> void:
	_queue = text
	_i = 0
	_hold = 0.0
	_say.text = text
	_say.visible_characters = 0


func _process(d: float) -> void:
	_face.scale = _face.scale.lerp(Vector2.ONE, minf(1.0, d * 14.0))
	if _studio != null:
		Engine.time_scale = 1.0 if _pause or _over else SPEEDS[_sp]
	if _pause:
		return
	if _queue != "":
		_hold -= d
		while _hold <= 0.0 and _queue != "":
			if _i >= _queue.length():
				_queue = ""
				_hold = 0.0
				break
			var ch := _queue[_i]
			_i += 1
			_say.visible_characters = _i
			_hold += 0.8 / Voice.pace(str(lesson.host)) + Voice.pause(ch)
			if _voice.letter(str(lesson.host), ch, _queue, _i):
				_face.scale = Vector2(1.03, 1.10)
				if _intro != null and is_instance_valid(_intro):
					_intro.bounce = 1.0
	elif _studio != null and _ghost != null and not _over:
		if not _started:
			_started = true
			var it := _intro
			_intro = null
			var t := create_tween()
			t.tween_property(it, "position:x", -host.size.x, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			t.tween_callback(it.queue_free)
			_ghost.play(lesson)
	if _started and not _over and _ghost != null:
		var line: String = _ghost.line()
		if line != "" and line != _heard:
			_heard = line
			_talk(line)
		_k = lerpf(_k, _ghost.progress(), minf(1.0, d * 3.0))
	_bar.queue_redraw()


# ---------------------------------------------------------------- the preview picture

## Drawn preview: colour, rays, the part and the host. intro: the big version at the start of the film.
class Thumb extends Control:
	var lesson: Dictionary = {}
	var intro := false
	var bounce := 0.0
	var _part: Texture2D
	var _man: Texture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		var p := PartModels.thumb(Lessons.part_id(lesson))
		if p == "":          # this very model has no picture: a relative will do
			var cat := str(Data.parts[Lessons.part_id(lesson)].cat)
			for id in Data.parts:
				if str(Data.parts[id].cat) == cat and PartModels.thumb(id) != "" and str(Data.parts[id].get("kind", "")) == str(Data.parts[Lessons.part_id(lesson)].get("kind", "")):
					p = PartModels.thumb(id)
					break
		if p != "":
			_part = load(p)
		_man = load("res://art/people/%s.png" % str(BasePanel.FACES[lesson.host]))

	func _process(d: float) -> void:
		if bounce > 0.0:
			bounce = maxf(0.0, bounce - d * 8.0)
			queue_redraw()

	func _draw() -> void:
		var col: Color = Lessons.COLORS[lesson.g]
		draw_rect(Rect2(Vector2.ZERO, size), col)
		var o := Vector2(size.x * 0.36, size.y * (0.40 if intro else 0.52))
		var r := size.length()
		for i in 16:
			var a := TAU * i / 16.0 + 0.1
			draw_colored_polygon(PackedVector2Array([o, o + Vector2.from_angle(a) * r, o + Vector2.from_angle(a + TAU / 32.0) * r]), Color(1, 1, 1, 0.07))
		var u := size.y / 300.0 if not intro else size.x / 520.0
		draw_circle(o, 128 * u, Color(1, 1, 1, 0.16), true, -1, true)
		if _part:
			var s := _part.get_size()
			var k := 236.0 * u / maxf(s.x, s.y)
			draw_texture_rect(_part, Rect2(o - s * k * 0.5 + Vector2(6, 10) * u, s * k), false, Color(0, 0, 0, 0.35))
			draw_texture_rect(_part, Rect2(o - s * k * 0.5, s * k), false)
		var w := (300.0 if not intro else 330.0) * u
		var hh := w * (1.0 + 0.03 * bounce)
		draw_set_transform(Vector2.ZERO)
		var at := Vector2(size.x - w * 0.98, size.y - hh * 0.98)
		RenderingServer.canvas_item_set_default_texture_filter(get_canvas_item(), RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
		for q in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(-0.7, -0.7), Vector2(0.7, -0.7)]:
			draw_texture_rect(_man, Rect2(at + q * 6 * u, Vector2(w, hh)), false, Color(8, 8, 8, 1))
		draw_texture_rect(_man, Rect2(at, Vector2(w, hh)), false)
