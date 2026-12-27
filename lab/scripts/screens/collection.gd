extends Control
## Achievements and jobs (Достижения) for the new modes.
## Jobs tab: one card per mode with the next goal and a Play button. Medals tab: seven tracks with bronze,
## silver and gold medals; a new medal is celebrated once.
## Reads Progress: water_loop_done/_stars, laptop_done/_stars, data_recovery_done/_stars, cases_solved,
## cases_stars, cases_money, articles_read. Writes "medal_<id>" = 1 once a new medal has been shown.
## Needs from the hub/game: `main.open_feature(id)` and `main.overlay` for the Play buttons (optional).

signal done(result)

const Kit := preload("res://scripts/screens/screen_kit.gd")
const C1 := Color("eea800")
const C2 := Color("ef7d00")
const TIERS := ["CO_BRONZE", "CO_SILVER", "CO_GOLD"]
const RANK_AT := [0, 3, 8, 14, 21]     # medals needed for each rank
const KEYS := ["water_loop_done", "water_loop_stars", "laptop_done", "laptop_stars", "data_recovery_done",
	"data_recovery_stars", "cases_solved", "cases_stars", "cases_money", "articles_read"]
const MODES := [
	{"id": "clients", "track": "diag", "name": "CO_MODE_CASES", "icon": "users", "color": "#5b5cf0", "script": "res://scripts/screens/clients.gd"},
	{"id": "water_loop", "track": "water", "name": "CO_MODE_WATER", "icon": "droplets", "color": "#10a5e8", "script": "res://scripts/minigames/water_loop.gd"},
	{"id": "laptop", "track": "laptop", "name": "CO_MODE_LAPTOP", "icon": "laptop", "color": "#8b5cf6", "script": "res://scripts/minigames/laptop.gd"},
	{"id": "data_recovery", "track": "data", "name": "CO_MODE_DATA", "icon": "hard-drive", "color": "#22b45e", "script": "res://scripts/minigames/data_recovery.gd"},
	{"id": "encyclopedia", "track": "books", "name": "CO_MODE_BOOKS", "icon": "book-open", "color": "#e8590c", "script": "res://scripts/screens/encyclopedia.gd"},
]

var main
var clients_path := "res://content/clients.json"
var handbook_path := "res://content/encyclopedia.json"

var _stats := {}
var _case_total := 10
var _article_total := 20
var _tab := "jobs"
var _header: Dictionary
var _rank_slot: MarginContainer
var _tab_btns := {}
var _holder: Control
var _sheet: Dictionary = {}
var _popup: Control
var _closed := false


func _ready() -> void:
	Kit.setup(self)
	Kit.hold_back(self)
	_load_totals()
	_read_progress()
	var root := UI.vbox(8)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_header = Kit.header(C1, C2, back)
	root.add_child(_header.node)
	_rank_slot = _margin()
	root.add_child(_rank_slot)
	root.add_child(_tabs())
	_holder = Control.new()
	_holder.clip_contents = true
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_holder)
	_refresh_top()
	_render(0)
	var tw := create_tween()
	tw.tween_interval(0.45)
	tw.tween_callback(_celebrate_new)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closed and Kit.is_top(self, main):
		back()


func back() -> void:
	if _closed:
		return
	if is_instance_valid(_popup):
		_close_popup()
		return
	if Kit.sheet_open(_sheet):
		Kit.close_sheet(_sheet)
		return
	_closed = true
	done.emit(null)


# ---------------------------------------------------------------- data

func _load_totals() -> void:
	var cases: Array = Kit.load_json(clients_path).get("cases", [])
	var articles: Array = Kit.load_json(handbook_path).get("articles", [])
	if not cases.is_empty():
		_case_total = cases.size()
	if not articles.is_empty():
		_article_total = articles.size()


func _read_progress() -> void:
	for k in KEYS:
		_stats[k] = Progress.value(k)


## Three strictly increasing goals.
func _goals(a: int, b: int, c: int) -> Array:
	var x := maxi(1, a)
	var y := maxi(x + 1, b)
	return [x, y, maxi(y + 1, c)]


func _tracks() -> Array:
	var n := _case_total
	var b := _article_total
	var craft: int = _stats.water_loop_stars + _stats.laptop_stars + _stats.data_recovery_stars
	return [
		{"id": "diag", "icon": "scan-search", "color": Color("5b5cf0"), "name": "CO_M_DIAG", "desc": "CO_M_DIAG_D",
			"value": int(_stats.cases_solved), "goals": _goals(1, int(ceil(n / 2.0)), n)},
		{"id": "stars", "icon": "star-fill", "color": Color("d99400"), "name": "CO_M_STARS", "desc": "CO_M_STARS_D",
			"value": int(_stats.cases_stars), "goals": _goals(3, int(ceil(n * 1.8)), n * 3)},
		{"id": "water", "icon": "droplets", "color": Color("10a5e8"), "name": "CO_M_WATER", "desc": "CO_M_WATER_D",
			"value": int(_stats.water_loop_done), "goals": [1, 3, 10]},
		{"id": "laptop", "icon": "laptop", "color": Color("8b5cf6"), "name": "CO_M_LAPTOP", "desc": "CO_M_LAPTOP_D",
			"value": int(_stats.laptop_done), "goals": [1, 3, 10]},
		{"id": "data", "icon": "hard-drive", "color": Color("22b45e"), "name": "CO_M_DATA", "desc": "CO_M_DATA_D",
			"value": int(_stats.data_recovery_done), "goals": [1, 3, 10]},
		{"id": "craft", "icon": "hammer", "color": Color("ef4a52"), "name": "CO_M_CRAFT", "desc": "CO_M_CRAFT_D",
			"value": craft, "goals": [3, 6, 9]},
		{"id": "books", "icon": "book-open", "color": Color("e8590c"), "name": "CO_M_BOOKS", "desc": "CO_M_BOOKS_D",
			"value": int(_stats.articles_read), "goals": _goals(3, int(ceil(b / 2.0)), b)},
	]


func _track(id: String) -> Dictionary:
	for t in _tracks():
		if t.id == id:
			return t
	return {}


## Number of medals earned in a track (0..3).
func _level(t: Dictionary) -> int:
	var n := 0
	for g in t.goals:
		if int(t.value) >= int(g):
			n += 1
	return n


func _medal_count() -> int:
	var n := 0
	for t in _tracks():
		n += _level(t)
	return n


func _total_medals() -> int:
	return _tracks().size() * 3


# ---------------------------------------------------------------- frame

func _margin() -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", Kit.M)
	m.add_theme_constant_override("margin_right", Kit.M)
	return m


func _refresh_top() -> void:
	var got := _medal_count()
	UI.clear(_header.right)
	_header.right.add_child(Kit.pill("%d/%d" % [got, _total_medals()], "medal", Color.WHITE, Color("a66a00"), 22))
	Kit.set_header(_header, tr("CO_TITLE"), tr("CO_SUB"), 130.0)
	UI.clear(_rank_slot)
	_rank_slot.add_child(_rank_card(got))


func _rank_card(got: int) -> Control:
	var r := 0
	for i in RANK_AT.size():
		if got >= int(RANK_AT[i]):
			r = i
	var c := UI.card(UI.CARD, 16, 28)
	var h := UI.hbox(16)
	c.add_child(h)
	h.add_child(Kit.disc("trophy", Color("d99400"), 84))
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var name_l := UI.title(tr("CO_RANK_%d" % r), 26)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(name_l)
	if r < RANK_AT.size() - 1:
		var need: int = RANK_AT[r + 1]
		v.add_child(UI.label(tr("CO_RANK_NEXT").format({"n": need - got, "rank": tr("CO_RANK_%d" % (r + 1))}), 17, UI.MUTED, true))
		v.add_child(UI.bar(float(got) / float(need), Color("eea800"), 14))
	else:
		v.add_child(UI.label(tr("CO_RANK_MAX"), 17, UI.GREEN.darkened(0.2), true, UI.font_bold))
	return c


func _tabs() -> Control:
	var m := _margin()
	var h := UI.hbox(10)
	m.add_child(h)
	_tab_btns = {}
	for spec in [["jobs", "CO_TAB_JOBS", "list-checks"], ["medals", "CO_TAB_MEDALS", "medal"]]:
		var id: String = spec[0]
		var b := UI.button(tr(spec[1]), func(): open_tab(id), UI.CARD, 80, 23, spec[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
		_tab_btns[id] = b
	_paint_tabs()
	return m


func _paint_tabs() -> void:
	for id in _tab_btns:
		UI.color_button(_tab_btns[id], UI.ACCENT if id == _tab else UI.CARD)


func open_tab(id: String) -> void:
	if _tab == id:
		return
	var dir := 1 if id == "medals" else -1
	_tab = id
	_paint_tabs()
	_render(dir)


func _render(dir: int) -> void:
	var view := _jobs_view() if _tab == "jobs" else _medals_view()
	Kit.swap(_holder, view, dir)


# ---------------------------------------------------------------- jobs

func _jobs_view() -> Control:
	var pg := Kit.page(28, 14)
	var v: VBoxContainer = pg[1]
	var i := 0
	for mode in MODES:
		var card := _job_card(mode)
		v.add_child(card)
		UI.pop_in(card, 0.04 * i)
		i += 1
	return pg[0]


func _job_card(mode: Dictionary) -> Control:
	var id: String = mode.id
	var col := Color(str(mode.color))
	var track := _track(mode.track)
	var c := UI.card(UI.CARD, 16, 28)
	var v := UI.vbox(12)
	c.add_child(v)
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(Kit.disc(mode.icon, col, 84))
	var info := UI.vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(info)
	var name_l := UI.title(tr(mode.name), 22)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_l)
	var stat := ""
	var best := 0
	match id:
		"clients":
			stat = tr("CO_STAT_CASES").format({"a": mini(_stats.cases_solved, _case_total), "b": _case_total, "s": _stats.cases_stars})
		"encyclopedia":
			stat = tr("CO_STAT_BOOKS").format({"a": mini(_stats.articles_read, _article_total), "b": _article_total})
		_:
			var done_n: int = _stats[id + "_done"]
			best = _stats[id + "_stars"]
			stat = tr("CO_STAT_DONE").format({"n": done_n})
	info.add_child(UI.label(stat, 17, UI.MUTED, true))
	if id in ["water_loop", "laptop", "data_recovery"]:
		var line := UI.hbox(8)
		line.add_child(UI.label(tr("CO_BEST"), 16, UI.MUTED))
		line.add_child(Kit.stars(best, 22))
		info.add_child(line)
	if ResourceLoader.exists(str(mode.script)) and main is Object and main.has_method("open_feature"):
		var play := UI.icon_button("play", _play.bind(id), col, 84)
		play.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(play)
	elif not ResourceLoader.exists(str(mode.script)):
		var soon := Kit.pill(tr("CO_SOON"), "clock", Color(UI.MUTED, 0.14), UI.MUTED, 17)
		soon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(soon)
	v.add_child(_goal_box(track, col))
	return c


## "Next medal: <what to do>  2/5" with a bar, or "all medals earned".
func _goal_box(t: Dictionary, col: Color) -> Control:
	var level := _level(t)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(col.lerp(Color.WHITE, 0.9), 20, 12))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := UI.hbox(12)
	p.add_child(h)
	var tier := mini(level, 2)
	var medal := Medal.new(tier, str(t.icon), t.color, level >= 3, 62.0)
	h.add_child(medal)
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	if level >= 3:
		v.add_child(UI.label(tr("CO_ALL_TIERS"), 19, UI.GREEN.darkened(0.2), true, UI.font_bold))
	else:
		var goal: int = t.goals[level]
		var head := UI.hbox(8)
		var what := UI.label(tr(t.desc).format({"n": goal}), 18, UI.TEXT, true, UI.font_bold)
		head.add_child(what)
		head.add_child(UI.label("%d/%d" % [mini(int(t.value), goal), goal], 18, col.darkened(0.25), false, UI.font_bold))
		v.add_child(head)
		v.add_child(UI.bar(float(mini(int(t.value), goal)) / float(goal), col, 12))
	return p


func _play(feature: String) -> void:
	if _closed or not (main is Object) or not main.has_method("open_feature"):
		return
	main.call("open_feature", feature)
	var layer: Variant = main.get("overlay")
	if layer is Node and layer.get_child_count() > 0:
		var top: Node = layer.get_child(layer.get_child_count() - 1)
		if top != get_parent():
			top.tree_exited.connect(_on_return, CONNECT_ONE_SHOT)


func _on_return() -> void:
	if _closed or not is_inside_tree():
		return
	var tw := create_tween()
	tw.tween_interval(0.15)
	tw.tween_callback(refresh)


## Re-reads the progress (after a mode was played) and celebrates anything new.
func refresh() -> void:
	_read_progress()
	_refresh_top()
	_render(0)
	_celebrate_new()


# ---------------------------------------------------------------- medals

func _medals_view() -> Control:
	var pg := Kit.page(28, 14)
	var v: VBoxContainer = pg[1]
	var i := 0
	for t in _tracks():
		var card := _track_card(t)
		v.add_child(card)
		if i < 4:
			UI.pop_in(card, 0.04 * i)
		i += 1
	return pg[0]


func _track_card(t: Dictionary) -> Control:
	var level := _level(t)
	var col: Color = t.color
	var c := UI.card(UI.CARD, 16, 28)
	var v := UI.vbox(10)
	c.add_child(v)
	var head := UI.hbox(12)
	v.add_child(head)
	head.add_child(Kit.disc(t.icon, col, 56))
	var name_l := UI.title(tr(t.name), 22)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(name_l)
	var goal: int = t.goals[mini(level, 2)]
	var counter := Kit.pill("%d/%d" % [mini(int(t.value), goal), goal], "check" if level >= 3 else "", col.lerp(Color.WHITE, 0.86), col.darkened(0.3), 18)
	counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(counter)
	var row := UI.hbox(8)
	v.add_child(row)
	for tier in 3:
		var cell := Kit.TapCard.new()
		var got := level > tier
		cell.add_theme_stylebox_override("panel", UI.box(col.lerp(Color.WHITE, 0.9) if got else Color("eef1f7"), 22, 8))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := UI.vbox(2)
		cell.add_child(cv)
		var medal := Medal.new(tier, str(t.icon), col, got, 128.0)
		medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(medal)
		var tl := UI.label(tr(TIERS[tier]), 17, UI.TEXT if got else UI.MUTED, true, UI.font_bold)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(tl)
		cell.tapped.connect(show_medal.bind(str(t.id), tier))
		row.add_child(cell)
	if level < 3:
		v.add_child(UI.bar(float(mini(int(t.value), goal)) / float(goal), col, 12))
	return c


func show_medal(track_id: String, tier: int) -> void:
	var t := _track(track_id)
	if t.is_empty() or Kit.sheet_open(_sheet) or is_instance_valid(_popup):
		return
	var level := _level(t)
	var got := level > tier
	var goal: int = t.goals[tier]
	_sheet = Kit.sheet(self)
	var v: VBoxContainer = _sheet.box
	var medal := Medal.new(tier, str(t.icon), t.color, got, 220.0)
	medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(medal)
	UI.pop_in(medal)
	var title := Kit.section("%s · %s" % [tr(t.name), tr(TIERS[tier])], 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var desc := UI.label(tr(t.desc).format({"n": goal}), 21, UI.TEXT, true)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(desc)
	v.add_child(UI.bar(float(mini(int(t.value), goal)) / float(goal), t.color, 16))
	var status: PanelContainer
	if got:
		status = Kit.pill(tr("CO_GOT"), "circle-check", UI.GREEN, Color.WHITE, 22)
	else:
		status = Kit.pill(tr("CO_LEFT").format({"n": goal - int(t.value)}), "lock", Color(UI.MUTED, 0.14), UI.MUTED.darkened(0.1), 22)
	v.add_child(status)
	v.add_child(UI.button(tr("CO_CLOSE"), func(): Kit.close_sheet(_sheet), UI.CARD2, 76, 23))


# ---------------------------------------------------------------- new medal celebration

func _new_medals() -> Array:
	var out: Array = []
	for t in _tracks():
		for tier in _level(t):
			if Progress.value("medal_%s_%d" % [t.id, tier]) == 0:
				out.append([t, tier])
	return out


func _celebrate_new() -> void:
	if _closed or is_instance_valid(_popup):
		return
	var fresh := _new_medals()
	if fresh.is_empty():
		return
	for m in fresh:
		Progress.best("medal_%s_%d" % [m[0].id, m[1]], 1)
	Kit.close_sheet(_sheet)
	_popup = Control.new()
	_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_popup)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.09, 0.18, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(cc)
	var card := UI.card(UI.PANEL, 24, 34)
	card.custom_minimum_size.x = 600
	cc.add_child(card)
	var v := UI.vbox(14)
	card.add_child(v)
	var title := Kit.section(tr("CO_NEW_MEDAL") if fresh.size() == 1 else tr("CO_NEW_MEDALS").format({"n": fresh.size()}), 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 1 if fresh.size() == 1 else mini(3, fresh.size())
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(grid)
	var shown := mini(fresh.size(), 6)
	for k in shown:
		var t: Dictionary = fresh[k][0]
		var tier: int = fresh[k][1]
		var box := UI.vbox(2)
		box.custom_minimum_size.x = 168
		var sz := 240.0 if fresh.size() == 1 else 150.0
		var medal := Medal.new(tier, str(t.icon), t.color, true, sz)
		medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(medal)
		var name_l := UI.label(tr(t.name), 19, UI.TEXT, true, UI.font_bold)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name_l)
		var tier_l := UI.label(tr(TIERS[tier]), 16, UI.MUTED, true)
		tier_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(tier_l)
		grid.add_child(box)
		medal.pivot_offset = Vector2(sz, sz * 1.1) * 0.5
		medal.scale = Vector2.ZERO
		var tw := medal.create_tween()
		tw.tween_interval(0.15 + 0.18 * k)
		tw.tween_callback(func():
			Sfx.play_pitch("coin", 0.9 + 0.08 * k)
			Sfx.vibrate(20))
		tw.tween_property(medal, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if fresh.size() > shown:
		var more := UI.label("+%d" % (fresh.size() - shown), 26, UI.MUTED, false, UI.font_title)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(more)
	var take := UI.button(tr("CO_TAKE"), _close_popup, UI.GREEN, 90, 28, "check")
	take.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(take)
	UI.pop_in(card)
	Sfx.play("win")
	Sfx.vibrate(70)
	Kit.confetti(_popup, Vector2(size.x * 0.5, size.y * 0.4), 140)


func _close_popup() -> void:
	if not is_instance_valid(_popup):
		return
	var p := _popup
	_popup = null
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in p.get_children():
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 0.0, 0.2)
	tw.tween_callback(p.queue_free)
	_refresh_top()
	_render(0)


# ---------------------------------------------------------------- drawn medal

class Medal extends Control:
	const METAL := [
		[Color("8f5520"), Color("cd7f32"), Color("eeaa66")],
		[Color("6f7b92"), Color("aab6ca"), Color("e3e9f4")],
		[Color("a87400"), Color("f4b400"), Color("ffe27a")]]
	const LOCKED := [Color("9aa4b8"), Color("c3cbdb"), Color("dfe4ee")]

	var _tier := 0
	var _icon := "star-fill"
	var _col := Color.WHITE
	var _got := false

	func _init(tier: int, icon_name: String, col: Color, got: bool, sz: float) -> void:
		_tier = tier
		_icon = icon_name
		_col = col
		_got = got
		custom_minimum_size = Vector2(sz, sz * 1.06)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var r := minf(w * 0.4, h * 0.34)
		var c := Vector2(w * 0.5, h - r - 4.0)
		var rib := _col if _got else Color("b9c2d4")
		var top := c.y - r * 1.72
		draw_colored_polygon(PackedVector2Array([Vector2(c.x - r * 0.96, top), Vector2(c.x - r * 0.34, top),
			Vector2(c.x + r * 0.22, c.y - r * 0.55), Vector2(c.x - r * 0.4, c.y - r * 0.4)]), rib.darkened(0.1))
		draw_colored_polygon(PackedVector2Array([Vector2(c.x + r * 0.34, top), Vector2(c.x + r * 0.96, top),
			Vector2(c.x + r * 0.4, c.y - r * 0.4), Vector2(c.x - r * 0.22, c.y - r * 0.55)]), rib)
		draw_circle(c + Vector2(0, r * 0.07), r, Color(0.07, 0.1, 0.2, 0.18), true, -1.0, true)
		var m: Array = METAL[_tier] if _got else LOCKED
		draw_circle(c, r, m[0], true, -1.0, true)
		draw_circle(c, r * 0.9, m[1], true, -1.0, true)
		draw_circle(c, r * 0.7, m[2], true, -1.0, true)
		draw_arc(c, r * 0.8, PI * 1.08, PI * 1.56, 20, Color(1, 1, 1, 0.75), r * 0.09, true)
		var ic: Color = (m[0] as Color).darkened(0.18) if _got else Color("8b95a9")
		var tex := Icons.tex(_icon, maxi(32, int(r * 2.0)))
		draw_texture_rect(tex, Rect2(c - Vector2(r, r) * 0.46, Vector2(r, r) * 0.92), false, ic)
		if not _got:
			var lc := c + Vector2(r * 0.74, r * 0.62)
			draw_circle(lc, r * 0.36, Color.WHITE, true, -1.0, true)
			var lt := Icons.tex("lock", maxi(24, int(r * 0.8)))
			draw_texture_rect(lt, Rect2(lc - Vector2(r, r) * 0.21, Vector2(r, r) * 0.42), false, Color("6b7896"))
