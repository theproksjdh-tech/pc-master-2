extends Control
## The repair handbook (Справочник мастера): categories -> article list -> reader, plus search and an
## "article of the day".
## Content: res://content/encyclopedia.json (contract in knowledge/project.md).
## Progress: "read_<id>" (1 = read) and "articles_read" (count, shown on the achievements screen).
## Needs nothing from Game/Data; `main` is optional (only to see whether something covers this screen).

signal done(result)

const Kit := preload("res://scripts/screens/screen_kit.gd")
const DATA := "res://content/encyclopedia.json"
const C1 := Color("39464b")
const C2 := Color("262d31")

var main
var data_path := DATA

var _cats: Array = []
var _arts: Array = []
var _by_id := {}
var _cat_by_id := {}
var _read := {}
var _stack: Array = []        # [{v: "home"|"cat"|"art", id, scroll}]
var _header: Dictionary
var _holder: Control
var _scroll: ScrollContainer  # the scroll of the current view
var _home_body: VBoxContainer
var _search: LineEdit
var _clear_btn: Button
var _query := ""
var _bottom_btn: Button
var _read_badge: Control
var _hay := {}                # search text per article id (current language)
var _closed := false


func _ready() -> void:
	Kit.setup(self)
	Kit.hold_back(self)
	_load()
	var root := UI.vbox(6)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_header = Kit.header(C1, C2, back)
	root.add_child(_header.node)
	_holder = Control.new()
	_holder.clip_contents = true
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_holder)
	_stack = [{"v": "home"}]
	_render(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closed and Kit.is_top(self, main):
		back()


# ---------------------------------------------------------------- data

func _load() -> void:
	var d := Kit.load_json(data_path)
	for c in d.get("categories", []):
		if c is Dictionary and c.has("id"):
			_cats.append(c)
			_cat_by_id[str(c.id)] = c
	for a in d.get("articles", []):
		if a is Dictionary and a.has("id"):
			_arts.append(a)
			_by_id[str(a.id)] = a
			_read[str(a.id)] = Progress.value("read_" + str(a.id)) > 0
	if not _arts.is_empty():
		Progress.best("articles_read", _read_total())


func _in_cat(cid: String) -> Array:
	return _arts.filter(func(a): return str(a.get("cat", "")) == cid)


func _read_in(list: Array) -> int:
	var n := 0
	for a in list:
		if _read.get(str(a.id), false):
			n += 1
	return n


func _read_total() -> int:
	return _read_in(_arts)


func _cat_color(cid: String) -> Color:
	return Kit.color_of(_cat_by_id.get(cid, {}).get("color"), C1)


func _mark_read(aid: String) -> bool:
	if _read.get(aid, false) or not _by_id.has(aid):
		return false
	_read[aid] = true
	Progress.best("read_" + aid, 1)
	Progress.best("articles_read", _read_total())
	return true


func _next_in_cat(aid: String) -> String:
	var list := _in_cat(str(_by_id.get(aid, {}).get("cat", "")))
	for i in list.size():
		if str(list[i].id) == aid and i + 1 < list.size():
			return str(list[i + 1].id)
	return ""


func _next_unread(aid: String) -> String:
	var list := _in_cat(str(_by_id.get(aid, {}).get("cat", "")))
	var at := 0
	for i in list.size():
		if str(list[i].id) == aid:
			at = i
	for k in range(1, list.size()):
		var id := str(list[(at + k) % list.size()].id)
		if not _read.get(id, false):
			return id
	return ""


# ---------------------------------------------------------------- navigation

func open_category(cid: String) -> void:
	if _cat_by_id.has(cid):
		_push({"v": "cat", "id": cid})


func open_article(aid: String) -> void:
	if _by_id.has(aid):
		_push({"v": "art", "id": aid})


func set_query(t: String) -> void:
	_query = t
	if is_instance_valid(_search) and _search.text != t:
		_search.text = t
	if is_instance_valid(_clear_btn):
		_clear_btn.visible = t != ""
	if _stack[-1].v == "home" and is_instance_valid(_home_body):
		_fill_home()


func back() -> void:
	if _closed:
		return
	if _stack.size() > 1:
		_stack.pop_back()
		_render(-1)
	elif _query != "":
		set_query("")
	else:
		_closed = true
		done.emit(null)


func _push(e: Dictionary) -> void:
	if is_instance_valid(_scroll) and not _stack.is_empty():
		_stack[-1]["scroll"] = _scroll.scroll_vertical
	_stack.append(e)
	_render(1)


func _render(dir: int) -> void:
	var e: Dictionary = _stack[-1]
	_scroll = null
	var view: Control
	match str(e.v):
		"cat":
			view = _cat_view(str(e.id))
		"art":
			view = _art_view(str(e.id))
		_:
			view = _home_view()
	_set_header(e)
	Kit.swap(_holder, view, dir)
	if e.has("scroll") and is_instance_valid(_scroll):
		var sc := _scroll
		var y := int(e.scroll)
		var tw := sc.create_tween()
		tw.tween_interval(0.05)
		tw.tween_callback(func(): sc.scroll_vertical = y)


func _set_header(e: Dictionary) -> void:
	var title := tr("HB_TITLE")
	var sub := tr("HB_PROGRESS").format({"a": _read_total(), "b": _arts.size()})
	var c1 := C1
	var c2 := C2
	if e.v != "home":
		var cid := str(e.id) if e.v == "cat" else str(_by_id.get(str(e.id), {}).get("cat", ""))
		var cat: Dictionary = _cat_by_id.get(cid, {})
		if not cat.is_empty():
			title = Kit.pick(cat.get("name"))
		var col := Kit.deep(_cat_color(cid))
		c1 = col.lightened(0.1)
		c2 = col.darkened(0.12)
		var list := _in_cat(cid)
		if e.v == "cat":
			sub = tr("HB_PROGRESS").format({"a": _read_in(list), "b": list.size()})
		else:
			var at := 0
			for i in list.size():
				if str(list[i].id) == str(e.id):
					at = i + 1
			sub = tr("HB_ARTICLE_N").format({"a": at, "b": list.size()})
	Kit.paint_header(_header, c1, c2)
	Kit.set_header(_header, title, sub)


# ---------------------------------------------------------------- home

func _home_view() -> Control:
	var pg := Kit.page()
	_scroll = pg[0]
	var v: VBoxContainer = pg[1]
	if _arts.is_empty():
		v.add_child(Kit.empty_state("book-open", C1, tr("HB_EMPTY"), tr("HB_EMPTY_TIP")))
		return pg[0]
	v.add_child(_search_card())
	_home_body = UI.vbox(14)
	v.add_child(_home_body)
	_fill_home()
	return pg[0]


func _search_card() -> Control:
	var card := UI.card(UI.CARD, 10, 26)
	var h := UI.hbox(10)
	card.add_child(h)
	var lens := UI.icon("search", UI.MUTED, 34)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(lens)
	h.add_child(pad)
	_search = LineEdit.new()
	_search.placeholder_text = tr("HB_SEARCH")
	_search.text = _query
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 68
	_search.add_theme_font_size_override("font_size", 22)
	_search.add_theme_color_override("font_color", UI.TEXT)
	_search.add_theme_color_override("font_placeholder_color", UI.MUTED)
	_search.add_theme_color_override("caret_color", UI.ACCENT)
	for k in ["normal", "focus", "read_only"]:
		_search.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	_search.text_changed.connect(func(t: String):
		_query = t
		_clear_btn.visible = t != ""
		_fill_home())
	h.add_child(_search)
	_clear_btn = UI.icon_button("x", func(): set_query(""), UI.CARD2, 68)
	_clear_btn.visible = _query != ""
	h.add_child(_clear_btn)
	return card


func _fill_home() -> void:
	UI.clear(_home_body)
	var q := _norm(_query.strip_edges())
	if q != "":
		var found := _arts.filter(func(a): return _haystack(a).contains(q))
		if found.is_empty():
			_home_body.add_child(Kit.empty_state("search", C1, tr("HB_NOTHING"), tr("HB_NOTHING_TIP")))
		else:
			_home_body.add_child(UI.label(tr("HB_FOUND").format({"n": found.size()}), 18, UI.MUTED, false, UI.font_bold))
			for a in found:
				_home_body.add_child(_row(a, true))
		return
	_home_body.add_child(_daily_card())
	_home_body.add_child(Kit.section(tr("HB_SECTIONS")))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_home_body.add_child(grid)
	var i := 0
	for c in _cats:
		var tile := _cat_tile(c)
		grid.add_child(tile)
		UI.pop_in(tile, 0.04 * i)
		i += 1


func _norm(s: String) -> String:
	return s.to_lower().replace("ё", "е")


func _haystack(a: Dictionary) -> String:
	var id := str(a.id)
	if not _hay.has(id):
		var parts := [Kit.pick(a.get("title")), Kit.pick(a.get("summary")), Kit.pick(a.get("body"))]
		parts.append_array(Kit.pick_list(a.get("facts")))
		parts.append(Kit.pick(_cat_by_id.get(str(a.get("cat", "")), {}).get("name")))
		_hay[id] = _norm(" ".join(PackedStringArray(parts)))
	return _hay[id]


func _daily_card() -> Control:
	var pool := _arts.filter(func(a): return not _read.get(str(a.id), false))
	if pool.is_empty():
		pool = _arts
	var d := Time.get_date_dict_from_system()
	var a: Dictionary = pool[(int(d.year) * 401 + int(d.month) * 37 + int(d.day)) % pool.size()]
	var col := _cat_color(str(a.get("cat", "")))
	var t := Kit.TapCard.new()
	var sb := UI.shadow_box(col.lerp(UI.CARD, 0.84), 28, 18, 4)
	sb.border_color = Color(col, 0.45)
	sb.set_border_width_all(2)
	t.add_theme_stylebox_override("panel", sb)
	var h := UI.hbox(16)
	t.add_child(h)
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 24, 0))
	disc.custom_minimum_size = Vector2(88, 88)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.add_child(UI.icon(Kit.icon_or(a.get("icon"), "lightbulb"), col.darkened(0.1), 50))
	h.add_child(disc)
	var v := UI.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var head := UI.hbox(6)
	head.add_child(UI.icon("sparkles", col.lightened(0.35), 20))
	head.add_child(UI.label(tr("HB_DAILY"), 17, col.lightened(0.35), false, UI.font_bold))
	v.add_child(head)
	v.add_child(UI.label(Kit.pick(a.get("title")), 23, UI.TEXT, true, UI.font_bold))
	h.add_child(UI.icon("chevron-right", col.lightened(0.35), 36))
	t.tapped.connect(open_article.bind(str(a.id)))
	return t


func _cat_tile(c: Dictionary) -> Control:
	var cid := str(c.id)
	var col := _cat_color(cid)
	var list := _in_cat(cid)
	var got := _read_in(list)
	var t := Kit.TapCard.new()
	t.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 28, 18, 4))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.custom_minimum_size.y = 204
	var v := UI.vbox(10)
	t.add_child(v)
	var top := UI.hbox(8)
	v.add_child(top)
	top.add_child(Kit.disc(Kit.icon_or(c.get("icon"), "book-open"), col, 84))
	top.add_child(UI.spacer())
	if not list.is_empty() and got >= list.size():
		var ok := UI.icon("circle-check", UI.GREEN, 38)
		ok.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		top.add_child(ok)
	var name_l := UI.label(Kit.pick(c.get("name")), 22, UI.TEXT, true, UI.font_bold)
	name_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	v.add_child(name_l)
	var bottom := UI.hbox(10)
	var bar := UI.bar(float(got) / maxf(1.0, float(list.size())), col, 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(bar)
	bottom.add_child(UI.label("%d/%d" % [got, list.size()], 17, UI.MUTED, false, UI.font_bold))
	v.add_child(bottom)
	t.tapped.connect(open_category.bind(cid))
	return t


# ---------------------------------------------------------------- lists

## A list row: icon, title, two lines of summary, a read mark or an arrow.
func _row(a: Dictionary, show_cat := false) -> Control:
	var aid := str(a.id)
	var cid := str(a.get("cat", ""))
	var col := _cat_color(cid)
	var read: bool = _read.get(aid, false)
	var t := Kit.TapCard.new()
	t.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 26, 16, 4))
	var h := UI.hbox(16)
	t.add_child(h)
	h.add_child(Kit.disc(Kit.icon_or(a.get("icon"), "book-open"), col, 80))
	var v := UI.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(UI.label(Kit.pick(a.get("title")), 22, UI.TEXT, true, UI.font_bold))
	v.add_child(Kit.clamp_lines(UI.label(Kit.pick(a.get("summary")), 17, UI.MUTED, true), 2))
	if show_cat:
		var cat: Dictionary = _cat_by_id.get(cid, {})
		if not cat.is_empty():
			v.add_child(UI.badge(Kit.pick(cat.get("name")), col, 16))
	if read:
		h.add_child(UI.icon("circle-check", UI.GREEN, 40))
	else:
		h.add_child(UI.icon("chevron-right", Color(UI.MUTED, 0.7), 36))
	t.tapped.connect(open_article.bind(aid))
	return t


func _cat_view(cid: String) -> Control:
	var pg := Kit.page()
	_scroll = pg[0]
	var v: VBoxContainer = pg[1]
	var list := _in_cat(cid)
	if list.is_empty():
		v.add_child(Kit.empty_state("book-open", _cat_color(cid), tr("HB_EMPTY"), tr("HB_EMPTY_TIP")))
		return pg[0]
	var i := 0
	for a in list:
		var row := _row(a)
		v.add_child(row)
		if i < 7:
			UI.pop_in(row, 0.035 * i)
		i += 1
	return pg[0]


# ---------------------------------------------------------------- reader

func _art_view(aid: String) -> Control:
	var a: Dictionary = _by_id.get(aid, {})
	var col := _cat_color(str(a.get("cat", "")))
	var view := UI.vbox(0)
	var pg := Kit.page(20, 16)
	_scroll = pg[0]
	view.add_child(_scroll)
	var v: VBoxContainer = pg[1]
	v.add_child(_hero(a, col))
	v.add_child(_summary_card(a, col))
	var facts := Kit.pick_list(a.get("facts"))
	if not facts.is_empty():
		v.add_child(_facts_card(facts))
	v.add_child(_body_card(a))
	for l in Lessons.LIST:
		if main != null and str(l.book) == aid:
			var les: Dictionary = l
			var b := UI.button(Lessons.title(l), func():
				var m: Node = main
				_closed = true
				done.emit(null)
				m.open_panel("phone", {"app": "video", "video": les.id}), UI.CARD2, 80, 21, "play")
			b.clip_text = true
			v.add_child(b)
	var rel := _related_block(a)
	if rel:
		v.add_child(rel)
	view.add_child(_bottom_bar(aid))
	var sb := _scroll.get_v_scroll_bar()
	sb.value_changed.connect(func(val: float):
		if val > 40.0 and val >= sb.max_value - sb.page - 8.0:
			_reached_end(aid))
	return view


func _hero(a: Dictionary, col: Color) -> Control:
	var deep := Kit.deep(col)
	var card := UI.glow_card(deep.lightened(0.12), deep.darkened(0.14), 22, 30)
	var v := UI.vbox(14)
	card.add_child(v)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", UI.box(Color.WHITE, 68, 0))
	disc.custom_minimum_size = Vector2(132, 132)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(UI.icon(Kit.icon_or(a.get("icon"), "book-open"), deep, 76))
	cc.add_child(disc)
	v.add_child(cc)
	var t := UI.label(Kit.pick(a.get("title")), 32, Color.WHITE, true, UI.font_title)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var row := UI.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var cat: Dictionary = _cat_by_id.get(str(a.get("cat", "")), {})
	if not cat.is_empty():
		row.add_child(Kit.pill(Kit.pick(cat.get("name")), Kit.icon_or(cat.get("icon"), "book-open"), Color(1, 1, 1, 0.2), Color.WHITE, 17))
	_read_badge = Kit.pill(tr("HB_DONE_MARK"), "circle-check", Color.WHITE, UI.GREEN.darkened(0.15), 17)
	_read_badge.visible = _read.get(str(a.get("id", "")), false)
	row.add_child(_read_badge)
	v.add_child(row)
	return card


func _summary_card(a: Dictionary, col: Color) -> Control:
	var c := UI.card(col.lerp(UI.CARD, 0.84), 20, 26)
	var h := UI.hbox(14)
	c.add_child(h)
	var mark := UI.icon("sparkles", col.lightened(0.35), 36)
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(mark)
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UI.label(tr("HB_SHORT"), 18, col.lightened(0.35), false, UI.font_bold))
	var l := UI.label(Kit.pick(a.get("summary")), 22, UI.TEXT, true, UI.font_bold)
	l.add_theme_constant_override("line_spacing", 4)
	v.add_child(l)
	return c


func _facts_card(facts: Array) -> Control:
	var c := UI.card(UI.CARD, 20, 26)
	var v := UI.vbox(14)
	c.add_child(v)
	var th := UI.hbox(12)
	th.add_child(Kit.disc("lightbulb", UI.GOLD.darkened(0.2), 52))
	th.add_child(Kit.section(tr("HB_REMEMBER"), 24))
	v.add_child(th)
	for f in facts:
		var row := UI.hbox(12)
		var dot := Kit.disc("check", UI.GREEN, 38)
		dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(dot)
		var l := UI.label(str(f), 20, UI.TEXT, true)
		l.add_theme_constant_override("line_spacing", 3)
		row.add_child(l)
		v.add_child(row)
	return c


func _body_card(a: Dictionary) -> Control:
	var c := UI.card(UI.CARD, 24, 26)
	var v := UI.vbox(20)
	c.add_child(v)
	for para in Kit.pick(a.get("body")).split("\n\n", false):
		var l := UI.label(str(para).strip_edges(), 22, UI.TEXT, true)
		l.add_theme_constant_override("line_spacing", 7)
		v.add_child(l)
	return c


func _related_block(a: Dictionary) -> Control:
	var list: Array = []
	for id in a.get("related", []):
		if _by_id.has(str(id)) and str(id) != str(a.get("id", "")):
			list.append(str(id))
	if list.is_empty():
		return null
	var v := UI.vbox(12)
	v.add_child(Kit.section(tr("HB_RELATED")))
	for id in list:
		var r: Dictionary = _by_id[id]
		var col := _cat_color(str(r.get("cat", "")))
		var t := Kit.TapCard.new()
		t.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 24, 14, 4))
		var h := UI.hbox(14)
		t.add_child(h)
		h.add_child(Kit.disc(Kit.icon_or(r.get("icon"), "book-open"), col, 64))
		var name_l := UI.label(Kit.pick(r.get("title")), 21, UI.TEXT, true, UI.font_bold)
		name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(name_l)
		h.add_child(UI.icon("circle-check" if _read.get(id, false) else "chevron-right",
			UI.GREEN if _read.get(id, false) else Color(UI.MUTED, 0.7), 34))
		t.tapped.connect(open_article.bind(id))
		v.add_child(t)
	return v


func _bottom_bar(aid: String) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", Kit.M)
	m.add_theme_constant_override("margin_right", Kit.M)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", Kit.M)
	_bottom_btn = UI.button(" ", func(): _next_step(aid), UI.GREEN, 90, 26, "check")
	_bottom_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	m.add_child(_bottom_btn)
	_style_bottom(aid)
	return m


func _style_bottom(aid: String) -> void:
	var read: bool = _read.get(aid, false)
	var nxt := _next_in_cat(aid) if read else _next_unread(aid)
	var icon_name := "check"
	if read:
		_bottom_btn.text = tr("HB_NEXT") if nxt != "" else tr("HB_TO_LIST")
		icon_name = "arrow-right" if nxt != "" else "list"
	else:
		_bottom_btn.text = tr("HB_GOT") if nxt != "" else tr("HB_GOT_LAST")
	UI.color_button(_bottom_btn, UI.ACCENT if read else UI.GREEN)
	_bottom_btn.icon = Icons.tex(icon_name, 68)


## The reader was scrolled to the very end: that counts as read.
func _reached_end(aid: String) -> void:
	if _closed or str(_stack[-1].get("id", "")) != aid:
		return
	if _mark_read(aid):
		_read_badge.visible = true
		UI.bump(_read_badge)
		Sfx.play("pop")
		_style_bottom(aid)
		_set_header(_stack[-1])


func _next_step(aid: String) -> void:
	if _closed or str(_stack[-1].get("id", "")) != aid:
		return
	var newly := _mark_read(aid)
	var nxt := _next_unread(aid) if newly else _next_in_cat(aid)
	if newly:
		Sfx.play("coin")
		Sfx.vibrate(25)
		Kit.float_text(self, _bottom_btn.global_position - global_position + Vector2(_bottom_btn.size.x * 0.5, -46), "+1", UI.GREEN)
	if nxt != "":
		_stack[-1] = {"v": "art", "id": nxt}
		_render(1)
		return
	var cid := str(_by_id[aid].get("cat", ""))
	var list := _in_cat(cid)
	var complete := newly and _read_in(list) == list.size()
	_back_to_list(cid)
	if complete:
		_celebrate(_read_total() == _arts.size())


func _back_to_list(cid: String) -> void:
	while _stack.size() > 1 and _stack[-1].v == "art":
		_stack.pop_back()
	if _stack[-1].v != "cat" or str(_stack[-1].get("id", "")) != cid:
		_stack.append({"v": "cat", "id": cid})
	_render(-1)


func _celebrate(all: bool) -> void:
	Sfx.play("win")
	Sfx.vibrate(60)
	Kit.confetti(self, Vector2(size.x * 0.5, size.y * 0.55), 150)
	var p := Kit.pill(tr("HB_ALL_DONE") if all else tr("HB_CAT_DONE"), "trophy", UI.GREEN, Color.WHITE, 26)
	p.z_index = 6
	add_child(p)
	p.reset_size()
	p.position = Vector2((size.x - p.size.x) * 0.5, size.y * 0.42)
	UI.pop_in(p)
	var tw := p.create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.35)
	tw.tween_callback(p.queue_free)
