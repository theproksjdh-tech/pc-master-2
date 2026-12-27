extends Control
## New clients (Новые клиенты): a diagnosis puzzle played like a chat. The client complains, the player
## runs checks that reveal clues (each takes repair time), then names the cause.
## Content: res://content/clients.json (contract in knowledge/project.md).
## Stars: 3 if no more checks were used than there are useful ones, 2 if one or two extra, else 1; every
## wrong guess costs a star (a solved case always keeps at least one).
## Progress: "case_<id>" (best stars), "cases_solved", "cases_stars", "cases_money".
## Needs from the game when merged: Game.money (the reward is paid once per case).

signal done(result)

const Kit := preload("res://scripts/screens/screen_kit.gd")
const DATA := "res://content/clients.json"
const C1 := Color("5b5cf0")
const C2 := Color("2f8cff")
const DEVICE_ICON := {"pc": "pc-case", "laptop": "laptop", "gpu": "gpu", "drive": "hard-drive"}
const DIFF_COLOR := [Color("22b45e"), Color("f08c00"), Color("ef4a52")]
const RANK_AT := [0.0, 0.15, 0.4, 0.7, 1.0]   # share of all stars needed for each rank
const BUBBLE_W := 520.0

var main
var data_path := DATA

var _cases: Array = []
var _runs := {}               # case id -> {done, wrong, solved, greeted, log, stars, earned}
var _case: Dictionary = {}
var _view := "inbox"          # inbox | case | result
var _header: Dictionary
var _holder: Control
var _inbox_scroll: ScrollContainer
var _inbox_y := 0
var _chat_scroll: ScrollContainer
var _chat: VBoxContainer
var _act_cards := {}
var _cause_cards := {}
var _diag_btn: Button
var _time_pill: PanelContainer
var _star_row: HBoxContainer
var _stars_lit := 3
var _minutes_shown := 0
var _checks_lbl: Label
var _sheet: Dictionary = {}
var _result: Control
var _hint: Control
var _busy := false
var _gen := 0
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
	_show_inbox(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closed and Kit.is_top(self, main):
		back()


# ---------------------------------------------------------------- data

func _load() -> void:
	var d := Kit.load_json(data_path)
	for c in d.get("cases", []):
		if c is Dictionary and c.has("id") and c.get("actions") is Array and c.get("causes") is Array:
			_cases.append(c)


func _case_by_id(id: String) -> Dictionary:
	for c in _cases:
		if str(c.id) == id:
			return c
	return {}


func _action(aid: String) -> Dictionary:
	for a in _case.get("actions", []):
		if str(a.get("id", "")) == aid:
			return a
	return {}


func _cause(cid: String) -> Dictionary:
	for c in _case.get("causes", []):
		if str(c.get("id", "")) == cid:
			return c
	return {}


func _best(id: String) -> int:
	return Progress.value("case_" + id)


func _solved_count() -> int:
	var n := 0
	for c in _cases:
		if _best(str(c.id)) > 0:
			n += 1
	return n


func _star_total() -> int:
	var n := 0
	for c in _cases:
		n += clampi(_best(str(c.id)), 0, 3)
	return n


func _run() -> Dictionary:
	return _runs.get(str(_case.get("id", "")), {})


func _minutes(run: Dictionary) -> int:
	var n := 0
	for aid in run.done:
		n += int(_action(aid).get("minutes", 0))
	return n


func _useful_count() -> int:
	var n := 0
	for a in _case.get("actions", []):
		if bool(a.get("useful", false)):
			n += 1
	return n


func _stars_for(run: Dictionary) -> int:
	var used: int = run.done.size()
	var useful := _useful_count()
	var base := 3 if used <= useful else (2 if used <= useful + 2 else 1)
	return maxi(1, base - int(run.wrong.size()))


func _next_unsolved(after: String) -> String:
	var at := -1
	for i in _cases.size():
		if str(_cases[i].id) == after:
			at = i
	for k in range(1, _cases.size() + 1):
		var id := str(_cases[(at + k) % _cases.size()].id)
		if id != after and _best(id) == 0:
			return id
	return ""


func _save_result(id: String, stars: int) -> int:
	var prev := _best(id)
	var earned := 0
	if prev == 0:
		Progress.add("cases_solved")
		earned = int(_case.get("reward", 0))
		if earned > 0:
			Progress.add("cases_money", earned)
			Game.money += earned
	if stars > prev:
		Progress.add("cases_stars", stars - prev)
	Progress.best("case_" + id, stars)
	return earned


# ---------------------------------------------------------------- navigation

func back() -> void:
	if _closed:
		return
	if Kit.sheet_open(_sheet):
		if not _busy:
			Kit.close_sheet(_sheet)
		return
	if _view != "inbox":
		_show_inbox(-1)
		return
	_closed = true
	done.emit(null)


func _show_inbox(dir: int) -> void:
	_gen += 1
	_busy = false
	_view = "inbox"
	if is_instance_valid(_result):
		_result.queue_free()
	_result = null
	Kit.close_sheet(_sheet)
	_case = {}
	UI.clear(_header.right)
	Kit.paint_header(_header, C1, C2)
	var right_w := 0.0
	if not _cases.is_empty():
		_header.right.add_child(Kit.pill("%d/%d" % [_star_total(), _cases.size() * 3], "star-fill", Color.WHITE, UI.GOLD.darkened(0.3), 22))
		right_w = 130.0
	Kit.set_header(_header, tr("CL_TITLE"), tr("CL_SOLVED").format({"a": _solved_count(), "b": _cases.size()}) if not _cases.is_empty() else "", right_w)
	var view := _inbox_view()
	Kit.swap(_holder, view, dir)
	if _inbox_y > 0 and is_instance_valid(_inbox_scroll):
		var sc := _inbox_scroll
		var y := _inbox_y
		var tw := sc.create_tween()
		tw.tween_interval(0.05)
		tw.tween_callback(func(): sc.scroll_vertical = y)


func open_case(id: String) -> void:
	var c := _case_by_id(id)
	if c.is_empty() or _closed:
		return
	if is_instance_valid(_inbox_scroll) and _view == "inbox":
		_inbox_y = _inbox_scroll.scroll_vertical
	_gen += 1
	_busy = false
	Kit.close_sheet(_sheet)
	if is_instance_valid(_result):
		_result.queue_free()
	_result = null
	_case = c
	_view = "case"
	if not _runs.has(id) or _runs[id].solved:
		_runs[id] = {"done": [], "wrong": [], "solved": false, "greeted": false, "log": [], "stars": 0, "earned": 0}
	var run: Dictionary = _runs[id]
	_setup_case_header(run)
	Kit.swap(_holder, _case_view(run), 1)
	if not run.greeted:
		_intro()
	else:
		_to_bottom(false)


# ---------------------------------------------------------------- inbox

func _inbox_view() -> Control:
	var pg := Kit.page(28, 14)
	_inbox_scroll = pg[0]
	var v: VBoxContainer = pg[1]
	if _cases.is_empty():
		v.add_child(Kit.empty_state("users", C1, tr("CL_EMPTY"), tr("CL_EMPTY_TIP")))
		return pg[0]
	v.add_child(_rank_card())
	if _solved_count() == _cases.size():
		var happy := Kit.pill(tr("CL_ALL_SOLVED"), "sparkles", UI.GREEN, Color.WHITE, 22)
		v.add_child(happy)
	var next_id := _next_unsolved("")
	var i := 0
	for c in _cases:
		var card := _case_card(c, str(c.id) == next_id)
		v.add_child(card)
		if i < 6:
			UI.pop_in(card, 0.04 * i)
		i += 1
	return pg[0]


func _rank_card() -> Control:
	var total := _star_total()
	var all := _cases.size() * 3
	var r := 0
	for i in RANK_AT.size():
		if total >= int(ceil(RANK_AT[i] * all)):
			r = i
	var c := UI.card(UI.CARD, 18, 28)
	var h := UI.hbox(16)
	c.add_child(h)
	h.add_child(Kit.disc("award", UI.GOLD.darkened(0.25), 76))
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var name_l := UI.title(tr("CL_RANK_%d" % r), 26)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(name_l)
	if r < RANK_AT.size() - 1:
		var prev := int(ceil(RANK_AT[r] * all))
		var need := maxi(prev + 1, int(ceil(RANK_AT[r + 1] * all)))
		v.add_child(UI.label(tr("CL_RANK_NEXT").format({"n": need - total, "rank": tr("CL_RANK_%d" % (r + 1))}), 17, UI.MUTED, true))
		v.add_child(UI.bar(float(total) / float(need), UI.GOLD, 14))
	else:
		v.add_child(UI.label(tr("CL_RANK_MAX"), 17, UI.GREEN, true, UI.font_bold))
	return c


func _case_card(c: Dictionary, is_next: bool) -> Control:
	var id := str(c.id)
	var best := _best(id)
	var col := Kit.color_of(c.get("color"), C1)
	var t := Kit.TapCard.new()
	var sb := UI.shadow_box(UI.CARD, 28, 16, 4)
	if is_next:
		sb.border_color = Color(C1, 0.7)
		sb.set_border_width_all(3)
	t.add_theme_stylebox_override("panel", sb)
	var h := UI.hbox(16)
	t.add_child(h)
	var ava := Control.new()
	ava.custom_minimum_size = Vector2(96, 96)
	ava.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ava.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := Face.new(id, col, 96.0, "happy" if best > 0 else "worried")
	face.size = Vector2(96, 96)
	ava.add_child(face)
	if best > 0:
		var tick := PanelContainer.new()
		tick.add_theme_stylebox_override("panel", UI.box(UI.GREEN, 20, 4, Color.WHITE, 3))
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.add_child(UI.icon("check", Color.WHITE, 24))
		tick.position = Vector2(62, 62)
		ava.add_child(tick)
	h.add_child(ava)
	var v := UI.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := UI.hbox(8)
	var name_l := UI.label(Kit.pick(c.get("name")), 23, UI.TEXT, true, UI.font_bold)
	top.add_child(name_l)
	var run: Dictionary = _runs.get(id, {})
	if not run.is_empty() and not run.solved and not run.done.is_empty():
		top.add_child(_tag(tr("CL_ACTIVE"), UI.WARN))
	elif best == 0:
		var tag := _tag(tr("CL_NEW"), C1)
		top.add_child(tag)
		if is_next:
			_pulse(tag)
	v.add_child(top)
	v.add_child(UI.label(Kit.pick(c.get("job")), 19, Kit.deep(col, 0.35), true, UI.font_bold))
	v.add_child(Kit.clamp_lines(UI.label(Kit.pick(c.get("story")), 17, UI.MUTED, true), 2))
	var meta := UI.hbox(10)
	meta.add_child(_difficulty(int(c.get("difficulty", 1))))
	var dev := str(c.get("device", "pc"))
	meta.add_child(UI.icon(DEVICE_ICON.get(dev, "monitor"), UI.MUTED, 22))
	meta.add_child(UI.label(tr("CL_DEV_" + dev.to_upper()), 16, UI.MUTED))
	meta.add_child(UI.spacer())
	meta.add_child(Kit.stars(best, 26))
	v.add_child(meta)
	t.tapped.connect(open_case.bind(id))
	return t


func _tag(text: String, color: Color) -> Control:
	var p := Kit.pill(text, "", color, Color.WHITE, 15)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	return p


func _pulse(c: Control) -> void:
	var tw := c.create_tween().set_loops()
	tw.tween_property(c, "modulate:a", 0.55, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(c, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)


func _difficulty(level: int) -> Control:
	var d := clampi(level, 1, 3)
	var h := UI.hbox(3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		h.add_child(UI.icon("flame-fill" if i < d else "flame", DIFF_COLOR[d - 1] if i < d else Color(UI.MUTED, 0.45), 20))
	var l := UI.label(tr("CL_DIFF_%d" % d), 17, DIFF_COLOR[d - 1].darkened(0.2), false, UI.font_bold)
	h.add_child(l)
	return h


# ---------------------------------------------------------------- case view

func _setup_case_header(run: Dictionary) -> void:
	UI.clear(_header.right)
	var col := Kit.deep(Kit.color_of(_case.get("color"), C1), 0.42)
	Kit.paint_header(_header, col.lightened(0.1), col.darkened(0.12))
	_minutes_shown = _minutes(run)
	_time_pill = Kit.pill(tr("CL_MIN").format({"n": _minutes_shown}), "clock", Color.WHITE, UI.TEXT, 19)
	_header.right.add_child(_time_pill)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0.18), 20, 5))
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_lit = _stars_for(run)
	_star_row = Kit.stars(_stars_lit, 24, 3, Color(1, 1, 1, 0.3))
	box.add_child(_star_row)
	_header.right.add_child(box)
	Kit.set_header(_header, Kit.pick(_case.get("name")), Kit.pick(_case.get("job")), 130.0)


func _case_view(run: Dictionary) -> Control:
	var view := UI.vbox(0)
	var pg := Kit.page(16, 14)
	_chat_scroll = pg[0]
	_chat = pg[1]
	view.add_child(_chat_scroll)
	for e in run.log:
		_chat.add_child(_entry(e))
	view.add_child(_actions_panel(run))
	return view


func _actions_panel(run: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var sb := UI.shadow_box(UI.CARD, 32, 14, 4)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.shadow_offset = Vector2(0, -3)
	panel.add_theme_stylebox_override("panel", sb)
	var v := UI.vbox(10)
	panel.add_child(v)
	var head := UI.hbox(8)
	var t := UI.title(tr("CL_CHECKS"), 22)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_checks_lbl = UI.label("", 17, UI.MUTED, false, UI.font_bold)
	head.add_child(_checks_lbl)
	v.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(grid)
	_act_cards = {}
	for a in _case.get("actions", []):
		var card := _action_card(a, str(a.get("id", "")) in run.done)
		grid.add_child(card)
		_act_cards[str(a.get("id", ""))] = card
	_diag_btn = UI.button(tr("CL_DIAGNOSE"), open_diagnose, UI.GREEN, 86, 26, "target")
	_diag_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(_diag_btn)
	_update_panel(run)
	return panel


func _action_card(a: Dictionary, used: bool) -> Kit.TapCard:
	var t := Kit.TapCard.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.custom_minimum_size.y = 92
	t.sound = ""
	var h := UI.hbox(10)
	t.add_child(h)
	var icon_name := Kit.icon_or(a.get("icon"), "search")
	var disc := Kit.disc(icon_name, UI.ACCENT_B, 52, 0.14)
	h.add_child(disc)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var l := UI.label(Kit.pick(a.get("label")), 18, UI.TEXT, true, UI.font_bold)
	v.add_child(l)
	var time := UI.label("+" + tr("CL_MIN").format({"n": int(a.get("minutes", 0))}), 15, UI.MUTED)
	v.add_child(time)
	t.set_meta("label", l)
	t.set_meta("disc", disc)
	t.set_meta("time", time)
	_style_action(t, used)
	t.tapped.connect(do_action.bind(str(a.get("id", ""))))
	return t


func _style_action(t: Kit.TapCard, used: bool) -> void:
	t.disabled = used
	if used:
		t.add_theme_stylebox_override("panel", UI.box(Color("e6ebf4"), 20, 10))
		(t.get_meta("label") as Label).add_theme_color_override("font_color", UI.MUTED)
		(t.get_meta("time") as Label).add_theme_color_override("font_color", Color(UI.MUTED, 0.8))
		var disc: PanelContainer = t.get_meta("disc")
		UI.clear(disc)
		disc.add_theme_stylebox_override("panel", UI.box(Color(UI.GREEN, 0.18), 15, 0))
		disc.add_child(UI.icon("check", UI.GREEN, 30))
	else:
		t.add_theme_stylebox_override("panel", UI.chunky(UI.CARD2, 20, 10))


func _update_panel(run: Dictionary) -> void:
	_checks_lbl.text = "%d/%d" % [run.done.size(), _case.get("actions", []).size()]
	var ready: bool = not run.done.is_empty()
	UI.color_button(_diag_btn, UI.GREEN if ready else Color("c3cce0"))


# ---------------------------------------------------------------- chat

func _intro() -> void:
	var run := _run()
	_busy = true
	run.log = []
	UI.clear(_chat)
	var dev := str(_case.get("device", "pc"))
	var diff := clampi(int(_case.get("difficulty", 1)), 1, 3)
	_log(run, {"t": "sys", "icon": DEVICE_ICON.get(dev, "monitor"),
		"text": "%s · %s" % [tr("CL_DEV_" + dev.to_upper()), tr("CL_DIFF_%d" % diff)]})
	if _best(str(_case.id)) > 0:
		_log(run, {"t": "sys", "icon": "star-fill", "text": tr("CL_REPLAY")})
	var typing := _typing()
	if not await _pause(0.9):
		return
	typing.queue_free()
	run.greeted = true
	_log(run, {"t": "client", "text": Kit.pick(_case.get("story")), "mood": "worried"})
	Sfx.play("msg")
	_busy = false


func _log(run: Dictionary, e: Dictionary) -> void:
	run.log.append(e)
	_show_entry(e)


func _show_entry(e: Dictionary) -> void:
	if not is_instance_valid(_chat):
		return
	var n := _entry(e)
	_chat.add_child(n)
	UI.pop_in(n)
	_to_bottom(true)


func _entry(e: Dictionary) -> Control:
	match str(e.t):
		"sys":
			var p := Kit.pill(str(e.text), str(e.icon), Color(UI.TEXT, 0.08), UI.MUTED, 17)
			(p.get_meta("label") as Label).add_theme_font_override("font", UI.font_bold)
			return p
		"client":
			return _client_row(str(e.text), str(e.get("mood", "worried")))
		"me":
			return _me_row(str(e.text), str(e.get("icon", "wrench")))
		"clue":
			return _clue_row(str(e.text), str(e.get("icon", "search")), int(e.get("min", 0)))
	return Control.new()


func _bubble_text(text: String, sz: int, color: Color, font: Font, max_w: float) -> Label:
	var l := UI.label(text, sz, color, true, font)
	var w := 0.0
	for line in text.split("\n"):
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
	l.custom_minimum_size.x = minf(ceilf(w) + 2.0, max_w)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


func _bubble(color: Color, flat_corner: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UI.shadow_box(color, 24, 16, 3)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	if flat_corner == "left":
		sb.corner_radius_top_left = 6
	else:
		sb.corner_radius_top_right = 6
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


func _face_node(mood: String, sz: float) -> Control:
	var f := Face.new(str(_case.get("id", "")), Kit.color_of(_case.get("color"), C1), sz, mood)
	f.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return f


func _client_row(text: String, mood: String) -> Control:
	var h := UI.hbox(10)
	h.add_child(_face_node(mood, 68))
	var b := _bubble(UI.CARD, "left")
	b.add_child(_bubble_text(text, 21, UI.TEXT, UI.font_body, BUBBLE_W))
	h.add_child(b)
	return h


func _me_row(text: String, icon_name: String) -> Control:
	var h := UI.hbox(10)
	h.alignment = BoxContainer.ALIGNMENT_END
	var b := _bubble(UI.ACCENT, "right")
	var inner := UI.hbox(10)
	b.add_child(inner)
	var ic := UI.icon(Kit.icon_or(icon_name, "wrench"), Color.WHITE, 28)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inner.add_child(ic)
	inner.add_child(_bubble_text(text, 20, Color.WHITE, UI.font_bold, BUBBLE_W - 60.0))
	h.add_child(b)
	return h


func _clue_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UI.shadow_box(Color("fff7e3"), 22, 16, 3)
	sb.border_color = UI.GOLD
	sb.border_width_left = 7
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


func _clue_row(text: String, icon_name: String, minutes: int) -> Control:
	var h := UI.hbox(10)
	var disc := Kit.disc(Kit.icon_or(icon_name, "search"), UI.WARN, 68, 0.18)
	disc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(disc)
	var box := _clue_box()
	var v := UI.vbox(8)
	box.add_child(v)
	var l := UI.label(text, 21, UI.TEXT, true)
	l.add_theme_constant_override("line_spacing", 3)
	v.add_child(l)
	var time := Kit.pill("+" + tr("CL_MIN").format({"n": minutes}), "clock", Color(UI.WARN, 0.14), UI.WARN.darkened(0.3), 16)
	time.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(time)
	h.add_child(box)
	return h


func _scanning_row(icon_name: String) -> Control:
	var h := UI.hbox(10)
	var disc := Kit.disc(Kit.icon_or(icon_name, "search"), UI.ACCENT, 68, 0.18)
	disc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(disc)
	var box := _clue_box()
	var v := UI.vbox(10)
	box.add_child(v)
	v.add_child(UI.label(tr("CL_CHECKING"), 20, UI.MUTED, false, UI.font_bold))
	var bar := UI.bar(0.0, UI.ACCENT, 14)
	v.add_child(bar)
	h.add_child(box)
	_chat.add_child(h)
	UI.pop_in(h)
	var tw := bar.create_tween()
	tw.tween_property(bar, "value", 1.0, 0.7)
	var ic: Control = disc.get_child(0)
	ic.pivot_offset = Vector2(19, 19)
	var wob := ic.create_tween().set_loops(3)
	wob.tween_property(ic, "rotation", 0.35, 0.12)
	wob.tween_property(ic, "rotation", -0.35, 0.12)
	wob.tween_property(ic, "rotation", 0.0, 0.08)
	_to_bottom(true)
	return h


func _typing() -> Control:
	var h := UI.hbox(10)
	h.add_child(_face_node("worried", 68))
	var b := _bubble(UI.CARD, "left")
	b.add_child(Dots.new())
	h.add_child(b)
	_chat.add_child(h)
	UI.pop_in(h)
	_to_bottom(true)
	return h


func _to_bottom(smooth: bool) -> void:
	var sc := _chat_scroll
	if not is_instance_valid(sc):
		return
	var tw := sc.create_tween()
	tw.tween_interval(0.06)
	tw.tween_callback(func():
		var target := int(sc.get_v_scroll_bar().max_value - sc.size.y)
		if smooth:
			sc.create_tween().tween_property(sc, "scroll_vertical", maxi(0, target), 0.25).set_trans(Tween.TRANS_CUBIC)
		else:
			sc.scroll_vertical = maxi(0, target))


## Waits `t` seconds; false if the player has left the screen or the case meanwhile.
func _pause(t: float) -> bool:
	var gen := _gen
	var tm := Timer.new()
	tm.one_shot = true
	add_child(tm)
	tm.start(t)
	await tm.timeout
	tm.queue_free()
	return gen == _gen and not _closed


# ---------------------------------------------------------------- actions

func do_action(aid: String) -> void:
	if _busy or _view != "case" or _closed or Kit.sheet_open(_sheet):
		return
	var run := _run()
	var a := _action(aid)
	if run.is_empty() or run.solved or a.is_empty() or aid in run.done:
		return
	_busy = true
	if is_instance_valid(_hint):
		_hint.queue_free()
	run.done.append(aid)
	var icon_name := str(a.get("icon", "search"))
	var me := {"t": "me", "icon": icon_name, "text": Kit.pick(a.get("label"))}
	var clue := {"t": "clue", "icon": icon_name, "text": Kit.pick(a.get("result")), "min": int(a.get("minutes", 0))}
	var card: Kit.TapCard = _act_cards.get(aid)
	if card:
		_style_action(card, true)
		Kit.float_text(self, card.global_position - global_position + Vector2(card.size.x * 0.5, 0),
			"+" + tr("CL_MIN").format({"n": int(a.get("minutes", 0))}), UI.WARN, 30)
	_update_panel(run)
	Sfx.play("flip")
	Sfx.vibrate(15)
	_log(run, me)
	run.log.append(clue)   # already known even if the player leaves while we are still "checking"
	var scan := _scanning_row(icon_name)
	_animate_time(_minutes(run))
	if not await _pause(0.8):
		return
	scan.queue_free()
	_show_entry(clue)
	Sfx.play("pop")
	_update_stars(run)
	_busy = false


func _animate_time(to: int) -> void:
	var l: Label = _time_pill.get_meta("label")
	var from := _minutes_shown
	_minutes_shown = to
	var tw := l.create_tween()
	tw.tween_method(func(v: float): l.text = tr("CL_MIN").format({"n": int(round(v))}), float(from), float(to), 0.6)
	UI.bump(_time_pill, 0.12)


func _update_stars(run: Dictionary) -> void:
	var now := _stars_for(run)
	if now >= _stars_lit:
		return
	for k in range(now, _stars_lit):
		var s: Control = _star_row.get_child(k)
		var ghost := UI.icon("star-fill", UI.GOLD, 28)
		ghost.size = Vector2(28, 28)
		ghost.position = s.global_position - global_position
		ghost.pivot_offset = Vector2(14, 14)
		add_child(ghost)
		var tw := ghost.create_tween().set_parallel(true)
		tw.tween_property(ghost, "position:y", ghost.position.y + 130.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(ghost, "rotation", 2.2, 0.7)
		tw.tween_property(ghost, "modulate:a", 0.0, 0.3).set_delay(0.45)
		tw.chain().tween_callback(ghost.queue_free)
	_stars_lit = now
	Kit.set_stars(_star_row, now, Color(1, 1, 1, 0.3))
	UI.bump(_star_row.get_parent(), 0.2)
	Sfx.play_pitch("pop", 0.6)


# ---------------------------------------------------------------- diagnosis

func open_diagnose() -> void:
	if _busy or _view != "case" or Kit.sheet_open(_sheet):
		return
	var run := _run()
	if run.is_empty() or run.solved:
		return
	if run.done.is_empty():
		Sfx.play("bad")
		Sfx.vibrate(60)
		_toast_hint(tr("CL_FIRST_CHECK"))
		for id in _act_cards:
			UI.bump(_act_cards[id], 0.06)
		return
	_sheet = Kit.sheet(self)
	var v: VBoxContainer = _sheet.box
	var t := Kit.section(tr("CL_CAUSE_Q"), 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var hint := UI.label(tr("CL_CAUSE_HINT"), 17, UI.MUTED, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	_cause_cards = {}
	for cause in _shuffled_causes():
		var card := _cause_card(cause, str(cause.get("id", "")) in run.wrong)
		v.add_child(card)
		_cause_cards[str(cause.get("id", ""))] = card
	var later := UI.button(tr("CL_THINK"), func():
		if not _busy:
			Kit.close_sheet(_sheet), UI.CARD2, 74, 22, "scan-search")
	v.add_child(later)


func _shuffled_causes() -> Array:
	var list: Array = _case.get("causes", []).duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(_case.get("id", "")) + "/causes")
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
	return list


func _cause_card(cause: Dictionary, wrong: bool) -> Kit.TapCard:
	var t := Kit.TapCard.new()
	t.custom_minimum_size.y = 90
	t.sound = ""
	var h := UI.hbox(14)
	t.add_child(h)
	var disc := Kit.disc("circle-help", UI.ACCENT_B, 52, 0.14)
	h.add_child(disc)
	var l := UI.label(Kit.pick(cause.get("label")), 21, UI.TEXT, true, UI.font_bold)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	t.set_meta("disc", disc)
	t.set_meta("label", l)
	t.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 24, 14, 4))
	if wrong:
		_mark_cause(t, false)
	else:
		t.tapped.connect(choose_cause.bind(str(cause.get("id", ""))))
	return t


func _mark_cause(t: Kit.TapCard, ok: bool) -> void:
	t.disabled = true
	var col := UI.GREEN if ok else UI.DANGER
	t.add_theme_stylebox_override("panel", UI.box(col.lerp(Color.WHITE, 0.82), 24, 14, col, 3))
	var disc: PanelContainer = t.get_meta("disc")
	UI.clear(disc)
	disc.add_theme_stylebox_override("panel", UI.box(col, 26, 0))
	disc.add_child(UI.icon("check" if ok else "x", Color.WHITE, 32))
	if not ok:
		(t.get_meta("label") as Label).add_theme_color_override("font_color", UI.DANGER.darkened(0.25))


func choose_cause(cid: String) -> void:
	if _busy or not Kit.sheet_open(_sheet) or _view != "case":
		return
	var run := _run()
	var cause := _cause(cid)
	if run.is_empty() or cause.is_empty() or cid in run.wrong:
		return
	_busy = true
	var card: Kit.TapCard = _cause_cards.get(cid)
	var say := {"t": "me", "icon": "target", "text": tr("CL_MY_CAUSE").format({"cause": Kit.pick(cause.get("label"))})}
	var id := str(_case.id)
	if bool(cause.get("correct", false)):
		run.solved = true
		run.stars = _stars_for(run)
		run.earned = _save_result(id, run.stars)
		if card:
			_mark_cause(card, true)
			UI.bump(card, 0.05)
		Sfx.play("coin")
		Sfx.vibrate(40)
		if not await _pause(0.6):
			return
		Kit.close_sheet(_sheet)
		_log(run, say)
		var typing := _typing()
		if not await _pause(0.9):
			return
		typing.queue_free()
		_log(run, {"t": "client", "text": tr("CL_THANKS_%d" % (1 + absi(hash(id)) % 3)), "mood": "happy"})
		Sfx.play("msg")
		if not await _pause(1.1):
			return
		_show_result(run)
		_busy = false
		return
	run.wrong.append(cid)
	if card:
		_mark_cause(card, false)
		_shake(card)
	Sfx.play("bad")
	Sfx.vibrate(120)
	if not await _pause(0.85):
		return
	Kit.close_sheet(_sheet)
	_log(run, say)
	var waiting := _typing()
	if not await _pause(0.8):
		return
	waiting.queue_free()
	_log(run, {"t": "client", "text": tr("CL_WRONG_%d" % (1 + (run.wrong.size() - 1) % 3)), "mood": "sad"})
	Sfx.play("msg")
	_update_stars(run)
	_busy = false


func _shake(c: Control) -> void:
	var x := c.position.x
	var tw := c.create_tween()
	for d in [-16.0, 14.0, -10.0, 7.0, -3.0, 0.0]:
		tw.tween_property(c, "position:x", x + d, 0.045)


func _toast_hint(text: String) -> void:
	if is_instance_valid(_hint):
		_hint.queue_free()
	var p := Kit.pill(text, "info", UI.WARN, Color.WHITE, 21)
	_hint = p
	p.z_index = 6
	add_child(p)
	p.reset_size()
	p.position = Vector2((size.x - p.size.x) * 0.5, size.y * 0.5)
	UI.pop_in(p)
	var tw := p.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(p, "modulate:a", 0.0, 0.3)
	tw.tween_callback(p.queue_free)


# ---------------------------------------------------------------- result

func _show_result(run: Dictionary) -> void:
	_view = "result"
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_result = root
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var col := UI.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(col)
	var pg := Kit.page(16, 14)
	col.add_child(pg[0])
	var v: VBoxContainer = pg[1]
	var hero := _result_hero(run)
	v.add_child(hero)
	v.add_child(_info_card("wrench", UI.ACCENT, tr("CL_FIX"), Kit.pick(_case.get("fix"))))
	v.add_child(_info_card("lightbulb", UI.GOLD.darkened(0.2), tr("CL_TIP"), Kit.pick(_case.get("tip"))))
	v.add_child(_recap_card(run))
	col.add_child(_result_bar())
	root.modulate.a = 0.0
	var tw := root.create_tween()
	tw.tween_property(root, "modulate:a", 1.0, 0.25)
	Sfx.play("win")
	Sfx.vibrate(80)
	Kit.confetti(root, Vector2(size.x * 0.5, 320), 160)


func _result_hero(run: Dictionary) -> Control:
	var card := UI.glow_card(Color("2bc46a"), Color("119048"), 22, 32)
	var v := UI.vbox(10)
	card.add_child(v)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(190, 170)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rays := UI.sunburst(250, Color(1, 1, 1, 0.14))
	rays.size = Vector2(250, 250)
	rays.position = Vector2(-30, -40)
	rays.pivot_offset = Vector2(125, 125)
	holder.add_child(rays)
	var spin := rays.create_tween().set_loops()
	spin.tween_property(rays, "rotation", TAU, 14.0).from(0.0)
	var face := Face.new(str(_case.id), Kit.color_of(_case.get("color"), C1), 160.0, "happy")
	face.size = Vector2(160, 160)
	face.position = Vector2(15, 5)
	holder.add_child(face)
	cc.add_child(holder)
	v.add_child(cc)
	var t := UI.label(tr("CL_RIGHT"), 36, Color.WHITE, true, UI.font_title)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var stars := UI.hbox(14)
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(stars)
	for i in 3:
		var s := UI.icon("star-fill", Color(1, 1, 1, 0.3), 76)
		stars.add_child(s)
		if i < int(run.stars):
			var tw := s.create_tween()
			tw.tween_interval(0.35 + 0.3 * i)
			tw.tween_callback(func():
				s.modulate = UI.GOLD
				s.pivot_offset = s.size * 0.5
				s.scale = Vector2(1.9, 1.9)
				s.create_tween().tween_property(s, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				Sfx.play_pitch("coin", 0.9 + 0.18 * i)
				Sfx.vibrate(20))
	var reason: String
	if run.wrong.size() > 0:
		reason = tr("CL_WRONG_TRIES").format({"n": run.wrong.size()})
	elif int(run.stars) == 3:
		reason = tr("CL_CLEAN")
	else:
		reason = tr("CL_EXTRA").format({"n": maxi(0, run.done.size() - _useful_count())})
	var r := UI.label(reason, 19, Color(1, 1, 1, 0.95), true, UI.font_bold)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(r)
	if int(run.earned) > 0:
		var reward := Kit.pill(UI.money(0), "coins", Color.WHITE, UI.MONEY, 28)
		v.add_child(reward)
		var l: Label = reward.get_meta("label")
		var total := int(run.earned)
		var count := l.create_tween()
		count.tween_interval(1.1)
		count.tween_method(func(x: float):
			l.text = "+" + UI.money(int(round(x)))
			if int(x) % 7 == 0:
				Sfx.play_pitch("click", 1.6), 0.0, float(total), 0.7)
		count.tween_callback(func(): UI.bump(reward, 0.15))
	else:
		v.add_child(Kit.pill(tr("CL_PAID"), "check", Color(1, 1, 1, 0.22), Color.WHITE, 18))
	return card


func _info_card(icon_name: String, color: Color, title_text: String, text: String) -> Control:
	var c := UI.card(UI.CARD, 18, 26)
	var v := UI.vbox(10)
	c.add_child(v)
	var head := UI.hbox(12)
	head.add_child(Kit.disc(icon_name, color, 52))
	var t := Kit.section(title_text, 23)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(t)
	v.add_child(head)
	var l := UI.label(text, 21, UI.TEXT, true)
	l.add_theme_constant_override("line_spacing", 4)
	v.add_child(l)
	return c


func _recap_card(run: Dictionary) -> Control:
	var c := UI.card(UI.CARD, 18, 26)
	var v := UI.vbox(12)
	c.add_child(v)
	var head := UI.hbox(12)
	head.add_child(Kit.disc("list-checks", UI.PURPLE, 52))
	var t := Kit.section(tr("CL_RECAP"), 23)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(t)
	v.add_child(head)
	for aid in run.done:
		var a := _action(aid)
		var useful := bool(a.get("useful", false))
		var row := UI.hbox(10)
		row.add_child(UI.icon("circle-check" if useful else "x", UI.GREEN if useful else Color(UI.MUTED, 0.8), 30))
		var name_l := UI.label(Kit.pick(a.get("label")), 19, UI.TEXT, true, UI.font_bold)
		row.add_child(name_l)
		var mark := UI.label(tr("CL_USEFUL") if useful else tr("CL_WASTED"), 16,
			UI.GREEN.darkened(0.2) if useful else UI.MUTED, false, UI.font_bold)
		row.add_child(mark)
		var mins := UI.label(tr("CL_MIN").format({"n": int(a.get("minutes", 0))}), 16, UI.MUTED)
		row.add_child(mins)
		v.add_child(row)
	var total := UI.label(tr("CL_TOTAL").format({"n": _minutes(run)}), 18, UI.TEXT, true, UI.font_bold)
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(total)
	return c


func _result_bar() -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", Kit.M)
	m.add_theme_constant_override("margin_right", Kit.M)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", Kit.M)
	var v := UI.vbox(10)
	m.add_child(v)
	var next_id := _next_unsolved(str(_case.id))
	if next_id != "":
		var go := UI.button(tr("CL_NEXT_CLIENT"), open_case.bind(next_id), UI.GREEN, 90, 26, "arrow-right")
		go.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.add_child(go)
	v.add_child(UI.button(tr("CL_TO_LIST"), _show_inbox.bind(-1), UI.CARD2 if next_id != "" else UI.ACCENT, 76, 23, "list"))
	return m


# ---------------------------------------------------------------- drawn things

## A small original cartoon face, built from the case id (skin, hair, glasses) with a mood.
class Face extends Control:
	const SKIN := [Color("f8d5b4"), Color("eebc90"), Color("dca073"), Color("bb7d50"), Color("8f5c3d")]
	const HAIR := [Color("2e2019"), Color("5b3a25"), Color("a9622f"), Color("e2b24c"), Color("9298a4"), Color("b5452a")]
	const INK := Color("2b2140")
	const STYLES := ["short", "bob", "bun", "curls", "cap"]   # no beards: names are only known at run time

	var _look: Array = [0, 0, 0, false]   # skin, hair colour, style, glasses
	var mood := "worried"
	var ring := Color.WHITE
	var _t := 0.0
	var _blink := false

	func _init(id: String, col: Color, sz: float, m := "worried") -> void:
		ring = col
		mood = m
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("face:" + id)
		_look = [rng.randi() % SKIN.size(), rng.randi() % HAIR.size(), rng.randi() % STYLES.size(), rng.randf() < 0.3]
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = rng.randf() * 3.6   # blink phase

	func _process(d: float) -> void:
		_t += d
		var b := fmod(_t, 3.6) < 0.14
		if b != _blink:
			_blink = b
			queue_redraw()

	func _disc(p: Vector2, r: float, c: Color) -> void:
		draw_circle(p, r, c, true, -1.0, true)

	func _cap(hc: Vector2, hr: float, hair: Color) -> void:
		# hair on top with a wavy fringe
		var pts := PackedVector2Array()
		for i in 17:
			var a := PI + PI * i / 16.0
			pts.append(hc + Vector2(cos(a), sin(a)) * hr * 1.08)
		for i in 9:
			var x := lerpf(hr * 0.96, -hr * 0.96, i / 8.0)
			var y := -hr * (0.42 if i % 2 == 0 else 0.3)
			pts.append(hc + Vector2(x, y))
		draw_colored_polygon(pts, hair)

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := size * 0.5
		var r := s * 0.5
		var skin: Color = SKIN[int(_look[0])]
		var hair: Color = HAIR[int(_look[1])]
		var style: String = STYLES[int(_look[2])]
		var glasses: bool = _look[3]
		_disc(c, r, ring.lerp(Color.WHITE, 0.68))
		var hc := c + Vector2(0, -r * 0.08)
		var hr := r * 0.52
		if style == "bob":
			_disc(hc + Vector2(0, -r * 0.01), hr * 1.22, hair)
			draw_rect(Rect2(hc.x - hr * 1.22, hc.y, hr * 2.44, hr * 0.92), hair)
		if style == "bun":
			_disc(hc + Vector2(0, -hr * 1.12), hr * 0.36, hair)
		var pts := PackedVector2Array()
		var a0 := asin(0.56)
		for i in 17:
			var a := lerpf(a0, PI - a0, i / 16.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r * 0.985)
		draw_colored_polygon(pts, ring.darkened(0.06))
		draw_rect(Rect2(hc.x - hr * 0.28, hc.y + hr * 0.6, hr * 0.56, hr * 0.62), skin.darkened(0.07))
		_disc(hc + Vector2(-hr * 0.97, hr * 0.1), hr * 0.19, skin)
		_disc(hc + Vector2(hr * 0.97, hr * 0.1), hr * 0.19, skin)
		_disc(hc, hr, skin)
		if style == "curls":
			for i in 9:
				var a := PI * 1.04 + PI * 0.92 * i / 8.0
				_disc(hc + Vector2(cos(a), sin(a)) * hr * 0.97, hr * 0.3, hair)
		elif style == "cap":
			var cap_col := ring.darkened(0.2)
			var dome := PackedVector2Array()
			for i in 17:
				var a := PI + PI * i / 16.0
				dome.append(hc + Vector2(cos(a) * hr * 1.06, sin(a) * hr * 1.06 - hr * 0.22))
			draw_colored_polygon(dome, cap_col)
			draw_rect(Rect2(hc.x - hr * 1.06, hc.y - hr * 0.46, hr * 2.12, hr * 0.26), cap_col.darkened(0.12))
			_disc(hc + Vector2(0, -hr * 1.28), hr * 0.1, cap_col.darkened(0.12))
		else:
			_cap(hc, hr, hair)
		# eyes and brows
		var ex := hr * 0.38
		var ey := hr * 0.06
		var line := maxf(2.0, hr * 0.075)
		for side in [-1.0, 1.0]:
			var p := hc + Vector2(side * ex, ey)
			if _blink or mood == "happy":
				draw_arc(p + Vector2(0, hr * 0.05), hr * 0.12, PI * 1.1, PI * 1.9, 8, INK, line, true)
			else:
				_disc(p, hr * 0.1, INK)
				_disc(p + Vector2(hr * 0.03, -hr * 0.035), hr * 0.035, Color.WHITE)
			var inner := p + Vector2(-side * hr * 0.14, -hr * 0.25)
			var outer := p + Vector2(side * hr * 0.16, -hr * 0.2)
			if mood == "worried" or mood == "sad":
				inner.y -= hr * 0.1
				outer.y += hr * 0.02
			draw_line(inner, outer, INK.lerp(hair, 0.35), line, true)
		if glasses:
			var g := maxf(1.5, hr * 0.055)
			for side in [-1.0, 1.0]:
				draw_arc(hc + Vector2(side * ex, ey), hr * 0.23, 0, TAU, 24, Color(INK, 0.85), g, true)
			draw_line(hc + Vector2(-ex + hr * 0.23, ey), hc + Vector2(ex - hr * 0.23, ey), Color(INK, 0.85), g, true)
		draw_line(hc + Vector2(0, hr * 0.16), hc + Vector2(hr * 0.06, hr * 0.28), skin.darkened(0.28), maxf(1.5, hr * 0.06), true)
		# mouth
		var m := hc + Vector2(0, hr * 0.53)
		match mood:
			"happy":
				var mouth := PackedVector2Array()
				for i in 13:
					var a := PI * i / 12.0
					mouth.append(m + Vector2(cos(a) * hr * 0.34, sin(a) * hr * 0.28 - hr * 0.07))
				draw_colored_polygon(mouth, Color("7a2b3a"))
				draw_rect(Rect2(m.x - hr * 0.22, m.y - hr * 0.07, hr * 0.44, hr * 0.08), Color.WHITE)
				_disc(hc + Vector2(-hr * 0.63, hr * 0.38), hr * 0.15, Color(1.0, 0.35, 0.4, 0.3))
				_disc(hc + Vector2(hr * 0.63, hr * 0.38), hr * 0.15, Color(1.0, 0.35, 0.4, 0.3))
			"sad":
				draw_arc(m + Vector2(0, hr * 0.18), hr * 0.24, PI * 1.2, PI * 1.8, 12, INK, line, true)
			_:
				_disc(m + Vector2(0, hr * 0.03), hr * 0.11, Color("7a2b3a"))


## Three bouncing dots: the client is typing.
class Dots extends Control:
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(66, 28)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(d: float) -> void:
		_t += d
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var y := 17.0 - 8.0 * maxf(0.0, sin(_t * 7.0 - i * 0.9))
			draw_circle(Vector2(11 + i * 22, y), 6.5, Color(UI.MUTED, 0.85), true, -1.0, true)
