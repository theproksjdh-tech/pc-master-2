extends Control
## The agent team (Команда агентов): who the specialist agents are, what they know and what they do in
## this build. The numbers come from the files that are really in the app (articles, cases, 3D models,
## minigames), so nothing is claimed that is not there. Needs nothing from Game/Data.

signal done(result)

const Kit := preload("res://scripts/screens/screen_kit.gd")
const C1 := Color("5a6b8c")
const C2 := Color("2b3652")
const AGENTS := [
	{"id": "pc-expert", "key": "PC", "color": "#10a36f", "icon": "wrench", "knows": 4, "does": 3},
	{"id": "model-artist", "key": "ART", "color": "#8b5cf6", "icon": "paintbrush", "knows": 3, "does": 2},
	{"id": "ui-designer", "key": "UI", "color": "#2f8cff", "icon": "palette", "knows": 4, "does": 1},
	{"id": "gameplay-dev", "key": "DEV", "color": "#f08c00", "icon": "gamepad-2", "knows": 3, "does": 2},
	{"id": "qa-tester", "key": "QA", "color": "#ef4a52", "icon": "bug", "knows": 3, "does": 1},
]
const MINIGAMES := ["water_loop", "laptop", "data_recovery"]

var main
var content_dir := "res://content/"

var _header: Dictionary
var _cards := {}
var _open := ""
var _closed := false
var _counts := {}


func _ready() -> void:
	Kit.setup(self)
	Kit.hold_back(self)
	_count_content()
	var root := UI.vbox(6)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_header = Kit.header(C1, C2, back)
	root.add_child(_header.node)
	_header.right.add_child(Kit.pill(str(AGENTS.size()), "bot", Color.WHITE, C2, 22))
	Kit.set_header(_header, tr("AG_TITLE"), tr("AG_SUB"), 100.0)
	var pg := Kit.page(28, 14)
	root.add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(_intro_card())
	var i := 0
	for a in AGENTS:
		var card := _agent_card(a)
		v.add_child(card)
		UI.pop_in(card, 0.05 * i)
		i += 1
	var outro := UI.label(tr("AG_OUTRO"), 17, UI.MUTED, true)
	outro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(outro)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closed and Kit.is_top(self, main):
		back()


func back() -> void:
	if _closed:
		return
	if _open != "":
		toggle(_open)
		return
	_closed = true
	done.emit(null)


func _count_content() -> void:
	_counts.articles = Kit.load_json(content_dir + "encyclopedia.json").get("articles", []).size()
	_counts.cases = Kit.load_json(content_dir + "clients.json").get("cases", []).size()
	_counts.models = Kit.load_json(content_dir + "models.json").get("models", []).size()
	var games := 0
	for g in MINIGAMES:
		if ResourceLoader.exists("res://scripts/minigames/%s.gd" % g):
			games += 1
	_counts.games = games


func _intro_card() -> Control:
	var c := UI.glow_card(Color("5b5cf0"), Color("2f8cff"), 18, 30)
	var v := UI.vbox(12)
	c.add_child(v)
	var row := UI.hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for a in AGENTS:
		var bot := Bot.new(Color(str(a.color)), "", 104.0)
		row.add_child(bot)
	v.add_child(row)
	var t := UI.label(tr("AG_INTRO"), 19, Color.WHITE, true, UI.font_bold)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	return c


func _agent_card(a: Dictionary) -> Control:
	var col := Color(str(a.color))
	var key: String = a.key
	var t := Kit.TapCard.new()
	t.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 28, 16, 4))
	t.sound = "pop"
	var v := UI.vbox(12)
	t.add_child(v)
	var h := UI.hbox(16)
	v.add_child(h)
	h.add_child(Bot.new(col, str(a.icon), 104.0))
	var info := UI.vbox(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(info)
	var name_l := UI.title(tr("AG_%s_NAME" % key), 23)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_l)
	info.add_child(UI.badge(str(a.id), col, 14))
	info.add_child(UI.label(tr("AG_%s_QUOTE" % key), 17, UI.MUTED, true))
	var arrow := UI.icon("chevron-down", UI.MUTED, 34)
	h.add_child(arrow)
	var more := UI.vbox(10)
	more.visible = false
	v.add_child(more)
	more.add_child(_block_title(tr("AG_KNOWS"), col, "brain"))
	for i in int(a.knows):
		more.add_child(_bullet(tr("AG_%s_K%d" % [key, i + 1]), col, "check"))
	more.add_child(_block_title(tr("AG_DOES"), col, "hammer"))
	for i in int(a.does):
		var line := _does_line(key, i + 1)
		if line != "":
			more.add_child(_bullet(line, col, "sparkles"))
	_cards[a.id] = {"card": t, "more": more, "arrow": arrow}
	t.tapped.connect(toggle.bind(str(a.id)))
	return t


## What the agent does; lines with a number are left out if that thing is not in the build.
func _does_line(key: String, n: int) -> String:
	var id := "AG_%s_D%d" % [key, n]
	var count := -1
	match id:
		"AG_PC_D1":
			count = _counts.articles
		"AG_PC_D2":
			count = _counts.cases
		"AG_ART_D1":
			count = _counts.models
		"AG_DEV_D1":
			count = _counts.games
	if count == 0:
		return ""
	return tr(id).format({"n": count}) if count > 0 else tr(id)


func _block_title(text: String, col: Color, icon_name: String) -> Control:
	var h := UI.hbox(8)
	h.add_child(UI.icon(icon_name, col.darkened(0.1), 26))
	h.add_child(UI.title(text, 19, col.darkened(0.25)))
	return h


func _bullet(text: String, col: Color, icon_name: String) -> Control:
	var h := UI.hbox(10)
	var dot := Kit.disc(icon_name, col, 32)
	dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(dot)
	h.add_child(UI.label(text, 19, UI.TEXT, true))
	return h


func toggle(id: String) -> void:
	if not _cards.has(id):
		return
	var opening := _open != id
	if _open != "" and _cards.has(_open):
		_set_open(_open, false)
	if opening:
		_set_open(id, true)
	_open = id if opening else ""


func _set_open(id: String, on: bool) -> void:
	var c: Dictionary = _cards[id]
	var more: Control = c.more
	more.visible = on
	(c.arrow as TextureRect).texture = Icons.tex("chevron-up" if on else "chevron-down", 68)
	if on:
		more.modulate.a = 0.0
		more.create_tween().tween_property(more, "modulate:a", 1.0, 0.25)


## A friendly little robot: rounded head with a screen face, blinking eyes and a badge with the trade.
class Bot extends Control:
	var _col := Color.WHITE
	var _badge := ""
	var _t := 0.0
	var _blink := false
	var _head := StyleBoxFlat.new()
	var _screen := StyleBoxFlat.new()
	var _ear := StyleBoxFlat.new()

	func _init(col: Color, badge: String, sz: float) -> void:
		_col = col
		_badge = badge
		custom_minimum_size = Vector2(sz, sz)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = randf() * 3.0
		_head.bg_color = col
		_screen.bg_color = Color("232a4d")
		_ear.bg_color = col.darkened(0.22)

	func _process(d: float) -> void:
		_t += d
		var b := fmod(_t, 3.4) < 0.15
		if b != _blink:
			_blink = b
			queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		var c := size * 0.5
		draw_circle(c, r, _col.lerp(Color.WHITE, 0.82), true, -1.0, true)
		draw_line(c + Vector2(0, -r * 0.4), c + Vector2(0, -r * 0.7), _col.darkened(0.25), r * 0.07, true)
		draw_circle(c + Vector2(0, -r * 0.73), r * 0.1, _col, true, -1.0, true)
		_ear.set_corner_radius_all(int(r * 0.07))
		draw_style_box(_ear, Rect2(c + Vector2(-r * 0.73, -r * 0.1), Vector2(r * 0.16, r * 0.34)))
		draw_style_box(_ear, Rect2(c + Vector2(r * 0.57, -r * 0.1), Vector2(r * 0.16, r * 0.34)))
		_head.set_corner_radius_all(int(r * 0.3))
		var head := Rect2(c + Vector2(-r * 0.6, -r * 0.45), Vector2(r * 1.2, r * 0.95))
		draw_style_box(_head, head)
		_screen.set_corner_radius_all(int(r * 0.2))
		draw_style_box(_screen, head.grow(-r * 0.12))
		var glow := Color("9ff3ff")
		for side in [-1.0, 1.0]:
			var p := c + Vector2(side * r * 0.23, -r * 0.08)
			if _blink:
				draw_line(p - Vector2(r * 0.1, 0), p + Vector2(r * 0.1, 0), glow, r * 0.06, true)
			else:
				draw_circle(p, r * 0.11, glow, true, -1.0, true)
				draw_circle(p + Vector2(r * 0.03, -r * 0.03), r * 0.035, Color.WHITE, true, -1.0, true)
		draw_arc(c + Vector2(0, r * 0.07), r * 0.17, PI * 0.18, PI * 0.82, 12, glow, r * 0.06, true)
		if _badge != "":
			var bc := c + Vector2(r * 0.57, r * 0.57)
			draw_circle(bc, r * 0.34, Color.WHITE, true, -1.0, true)
			draw_circle(bc, r * 0.28, _col.darkened(0.12), true, -1.0, true)
			var tex := Icons.tex(_badge, maxi(32, int(r * 0.7)))
			draw_texture_rect(tex, Rect2(bc - Vector2(r, r) * 0.17, Vector2(r, r) * 0.34), false, Color.WHITE)
