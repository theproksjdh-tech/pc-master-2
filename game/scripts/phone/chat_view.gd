extends Control
## One conversation: free text field, quick replies, typing dots, portraits. Used by the phone (clients, buyers,
## online sellers) and by the place pages of the map (sellers face to face, with looking / powering on).
## setup(host, {"client": key}) or setup(host, {"deal": listing, "live": bool}). host is the BasePanel around it.
## The deals themselves are made by Talk.reply(); this file only shows them.

const DOTS := 0.32

var host: BasePanel
var client := ""
var deal: Dictionary = {}
var live := false
var field: LineEdit

var _pin: MarginContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _quick: HBoxContainer
var _tools: HBoxContainer
var _kb: Control
var _dots: Control
var _asked := ""        # text waiting for an answer
var _lines: Array = []  # answer lines still to be "typed"
var _wait := 0.0
var _key := ""
var _bought := false
var _story := {}
# the line being spoken right now
var _voice: Voice
var _said := {}
var _said_l: Label
var _said_face: Control
var _said_i := 0
var _hold := 0.0


func setup(h: BasePanel, what: Dictionary) -> void:
	host = h
	client = str(what.get("client", ""))
	deal = what.get("deal", {})
	live = what.get("live", false)


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_voice = Voice.new()
	add_child(_voice)
	var col := UI.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(col)
	_pin = _margin(4, 8)
	col.add_child(_pin)
	_scroll = UI.scroll()
	_scroll.scroll_deadzone = 24
	col.add_child(_scroll)
	var m := _margin(6, 14)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(m)
	_list = UI.vbox(10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(_list)
	# a tap on the talk shows the whole line at once
	_scroll.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_finish_line())
	_scroll.get_v_scroll_bar().changed.connect(_to_end)
	var bar := PanelContainer.new()
	var sb := UI.box(UI.PANEL, 0, 0)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	bar.add_theme_stylebox_override("panel", sb)
	col.add_child(bar)
	var bm := _margin(0, 0)
	bar.add_child(bm)
	var bv := UI.vbox(10)
	bm.add_child(bv)
	_tools = UI.hbox(8)
	bv.add_child(_tools)
	var qs := UI.hscroll()
	qs.custom_minimum_size.y = 64
	bv.add_child(qs)
	_quick = UI.hbox(8)
	qs.add_child(_quick)
	var row := UI.hbox(10)
	bv.add_child(row)
	field = LineEdit.new()
	field.placeholder_text = tr("PH_WRITE")
	field.max_length = 160
	field.custom_minimum_size.y = 80
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.caret_blink = true
	field.context_menu_enabled = false
	field.add_theme_font_size_override("font_size", 23)
	field.add_theme_color_override("font_color", UI.TEXT)
	field.add_theme_color_override("caret_color", UI.GREEN)
	field.add_theme_color_override("font_placeholder_color", UI.MUTED)
	for k in ["normal", "focus", "read_only"]:
		var fb := UI.box(UI.CARD, 26, 0, UI.GREEN if k == "focus" else Color(0, 0, 0, 0), 2 if k == "focus" else 0)
		fb.content_margin_left = 24
		fb.content_margin_right = 24
		field.add_theme_stylebox_override(k, fb)
	field.text_submitted.connect(func(_t): send(field.text))
	field.add_to_group("tut:chat_field")
	row.add_child(field)
	var go := UI.icon_button("send", func(): send(field.text), UI.GREEN, 80)
	go.add_to_group("tut:chat_send")
	row.add_child(go)
	_kb = Control.new()
	bv.add_child(_kb)
	if not deal.is_empty() and _msgs().is_empty():
		_add("client", str(deal.get("note", "TK_S_PRICE")) if deal.has("pc") else tr("TK_S_LOOK" if live else "TK_HI_KIND"))
	if (not deal.is_empty() and _msgs().size() == 1) or (client != "" and main_unread()):
		_speak(_msgs()[-1])
	refresh()


func main_unread() -> bool:
	return int(Game.unread.get(client, 0)) > 0 and not _msgs().is_empty() and str(_msgs()[-1].get("from", "")) == "client"


## Print a line letter by letter with the voice of its owner.
func _speak(m: Dictionary) -> void:
	_said = m
	_said_i = 0
	_hold = 0.15


func _finish_line() -> void:
	if _said.is_empty():
		return
	_said = {}
	if _said_l != null and is_instance_valid(_said_l):
		_said_l.visible_characters = -1
	_wait = 0.35


func _talk_on(delta: float) -> void:
	if _said_l == null or not is_instance_valid(_said_l):
		return
	if _said_face != null and is_instance_valid(_said_face):
		_said_face.scale = _said_face.scale.lerp(Vector2.ONE, minf(1.0, delta * 14.0))
	_hold -= delta
	var text := _said_l.text
	while _hold <= 0.0:
		if _said_i >= text.length():
			_finish_line()
			return
		var ch := text[_said_i]
		_said_i += 1
		_said_l.visible_characters = _said_i
		_hold += 1.0 / Voice.pace(_portrait_name()) + Voice.pause(ch)
		if _voice.letter(_portrait_name(), ch, text, _said_i) and _said_face != null and is_instance_valid(_said_face):
			_said_face.scale = Vector2(1.03, 1.09)


func _margin(t: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", BasePanel.M)
	m.add_theme_constant_override("margin_right", BasePanel.M)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_bottom", b)
	return m


func _to_end() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


# ---------------------------------------------------------------- who we talk to

func _msgs() -> Array:
	if deal.is_empty():
		return Game.threads.get(client, [])
	return (deal.get("mem", {}) as Dictionary).get("chat", [])


func _add(from: String, text: String) -> void:
	if deal.is_empty():
		Game.post_chat(client, from, text)
		if from != "me":
			Game.mark_read(client)
		return
	if not deal.has("mem"):
		deal["mem"] = {}
	if not deal.mem.has("chat"):
		deal.mem["chat"] = []
	deal.mem.chat.append({"from": from, "text_key": text, "args": {}, "day": Game.day, "minute": Game.minute})


func order() -> Dictionary:
	for o in Game.orders:
		if str(o.get("client", "")) == client and str(o.get("stage", "")) != "done":
			return o
	return {}


func sale() -> Dictionary:
	for s in Game.sales:
		if str(s.name) == client:
			return s
	return {}


func _ctx() -> Dictionary:
	if not deal.is_empty():
		return {"kind": "seller", "listing": deal}
	var s := sale()
	if not s.is_empty():
		return {"kind": "buyer", "sale": s}
	var o := order()
	return {"kind": "order", "order": o} if not o.is_empty() else {"kind": "story", "client": client, "mem": _story}


# ---------------------------------------------------------------- talking

func send(text: String) -> void:
	text = text.strip_edges()
	if text == "" or _asked != "" or not _lines.is_empty():
		return
	_finish_line()
	field.clear()
	Sfx.play("pop")
	_add("me", text)
	_asked = text
	_wait = randf_range(0.7, 1.3)
	refresh()


func _answer() -> void:
	var text := _asked
	_asked = ""
	if _bought:
		_lines = [tr("TK_THANKS")]
		return
	var r: Dictionary = Talk.reply(_ctx(), text)
	_lines = r.lines
	match str(r.action):
		"accept":
			Sfx.play("coin")
			Sfx.vibrate(30)
			if not deal.is_empty():
				_bought = true
			host.main.refresh_world()
		"decline":
			Sfx.play("bad")
		"price", "counter":
			Sfx.play("coin")


func _process(delta: float) -> void:
	_keyboard(delta)
	if _dots and is_instance_valid(_dots):
		_dots.queue_redraw()
	if not _said.is_empty():
		_talk_on(delta)
		return
	if _asked == "" and _lines.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _asked != "":
		_answer()
	if not _lines.is_empty():
		_add("client", str(_lines.pop_front()))
		_speak(_msgs()[-1])
		_wait = 0.9
	refresh()


## Leaving in the middle of an answer must not lose it (the deal may already be made).
func _exit_tree() -> void:
	if _asked != "":
		_answer()
	for l in _lines:
		_add("client", str(l))
	_lines = []
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func _keyboard(delta: float) -> void:
	var h := 0.0
	if field.has_focus():
		var win := float(DisplayServer.window_get_size().y)
		if win > 0.0:
			h = maxf(0.0, DisplayServer.virtual_keyboard_get_height() * get_viewport_rect().size.y / win - BasePanel.DOCK_H)
	var cur := _kb.custom_minimum_size.y
	if absf(cur - h) > 0.5:
		_kb.custom_minimum_size.y = move_toward(cur, h, delta * 2600.0)
	_kb.visible = _kb.custom_minimum_size.y > 1.0


# ---------------------------------------------------------------- picture

func refresh() -> void:
	if not is_node_ready() and _list == null:
		return
	var o := order() if deal.is_empty() else {}
	var s := sale() if deal.is_empty() else {}
	var typing := _asked != "" or (not _lines.is_empty() and _said.is_empty())
	var pc_ok := not o.is_empty() and int(o.get("pc", -1)) >= 0 and Game.can_deliver(o, Game.find_pc(int(o.pc)))
	var last: Dictionary = _msgs()[-1] if not _msgs().is_empty() else {}
	var key := str([_msgs().size(), last.get("text_key", ""), last.get("minute", 0), typing, o.get("stage", ""), o.get("pay", 0), o.get("deadline", 0), pc_ok,
		s.get("offer", 0), s.get("uid", 0), deal.get("price", 0), _bought, Game.money])
	if key == _key:
		return
	_key = key
	if client != "":
		Game.mark_read(client)
	UI.clear(_list)
	_said_l = null
	_said_face = null
	var prev := ""
	var day := -1
	for m in _msgs():
		if int(m.get("day", 0)) != day:
			day = int(m.get("day", 0))
			var d := UI.label(tr("SH_DAY_N").format({"n": day}), 16, UI.MUTED)
			d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_list.add_child(d)
			prev = ""
		_list.add_child(_bubble(m, str(m.get("from", "")) != prev))
		prev = str(m.get("from", ""))
	if typing:
		_list.add_child(_typing())
	elif not o.is_empty():
		_list.add_child(host.call("_order_card", o))
	UI.clear(_pin)
	if not deal.is_empty():
		_pin.add_child(_deal_card())
	elif not s.is_empty():
		_pin.add_child(_sale_card(s))
	UI.clear(_quick)
	if not _bought:
		for t in Talk.suggest(_ctx()):
			var text := str(t)
			var b := UI.button(text, func(): send(text), UI.CARD2, 60, 19)
			b.disabled = typing
			b.add_to_group("tut:quick")
			_quick.add_child(b)
	_build_tools(typing)


func _portrait_name() -> String:
	return str(deal.get("seller", "")) if not deal.is_empty() else client


func _bubble(m: Dictionary, first: bool) -> Control:
	var from := str(m.get("from", ""))
	var text := BasePanel.msg_text(m)
	if from == "note":
		var c := UI.card(UI.PANEL, 14, 18)
		var nh := UI.hbox(12)
		c.add_child(nh)
		nh.add_child(UI.icon("eye", UI.MUTED, 28))
		nh.add_child(BasePanel.wrap_label(text, 20, UI.TEXT))
		return c
	var mine := from == "me"
	var row := UI.hbox(10)
	var p := PanelContainer.new()
	var fill := UI.ACCENT_B if mine else UI.CARD
	var sb := UI.box(fill, 22, 0)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 11
	sb.content_margin_bottom = 9
	if mine:
		sb.corner_radius_bottom_right = 6
	else:
		sb.corner_radius_bottom_left = 6
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := UI.vbox(0)
	p.add_child(v)
	var l := UI.label(text, 24, UI.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = clampf(UI.font_body.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, 476, 24).x + 6.0, 56.0, 482.0)
	v.add_child(l)
	if is_same(m, _said):
		l.visible_characters = _said_i
		_said_l = l
	var t := UI.label(BasePanel.clock(int(m.get("minute", 0))), 14, UI.MUTED)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(t)
	if mine:
		row.add_child(UI.spacer())
		row.add_child(p)
		return row
	if first:
		var f := BasePanel.face(_portrait_name(), 92)
		f.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		f.pivot_offset = Vector2(46, 92)
		row.add_child(f)
		if is_same(m, _said):
			_said_face = f
	else:
		var gap := Control.new()
		gap.custom_minimum_size.x = 92
		row.add_child(gap)
	row.add_child(p)
	row.add_child(UI.spacer())
	return row


func _typing() -> Control:
	var row := UI.hbox(10)
	row.add_child(BasePanel.face(_portrait_name(), 92))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.CARD, 22, 12))
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(66, 28)
	_dots.draw.connect(func():
		var t := Time.get_ticks_msec() / 1000.0
		for i in 3:
			var up := maxf(0.0, sin((t - i * DOTS * 0.5) * 6.0))
			_dots.draw_circle(Vector2(13 + i * 20, 17 - up * 7.0), 5.5, Color(UI.TEXT, 0.35 + up * 0.5)))
	p.add_child(_dots)
	row.add_child(p)
	return row


## Computer or part for sale: picture, price and "take it".
func _deal_card() -> Control:
	var card := UI.card(UI.CARD, 12, 24)
	var h := UI.hbox(14)
	card.add_child(h)
	var is_pc := deal.has("pc")
	h.add_child(BasePanel.pc_picture(deal.pc, 132, [] if _bought else deal.get("visible", [])) if is_pc else UI.thumb(str(deal.id), 112))
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(BasePanel.Kit.clamp_lines(BasePanel.wrap_label(BasePanel.deal_title(deal), 21, UI.TEXT, true), 2))
	if _bought:
		v.add_child(BasePanel.state_line({"text": tr("PH_BOUGHT"), "color": UI.GREEN, "icon": "circle-check"}, 19))
		if is_pc:
			var b := UI.button(tr("SH_TO_BENCH"), func():
				Game.put_on_bench(deal.pc)
				host.main.refresh_world()
				host.main.open_panel("bench"), UI.GREEN, 80, 23, "wrench")
			b.add_to_group("tut:deal_bench")
			v.add_child(b)
		return card
	var buy := UI.button(tr("PH_TAKE").format({"p": UI.money(int(deal.price))}), func(): send(tr("TK_SUG_TAKE")), UI.GREEN, 80, 24)
	buy.add_to_group("tut:take")
	v.add_child(buy)
	return card


func _sale_card(s: Dictionary) -> Control:
	var pc: Dictionary = Game.find_pc(int(s.pc))
	var card := UI.card(UI.CARD, 12, 24)
	var h := UI.hbox(14)
	card.add_child(h)
	h.add_child(BasePanel.pc_picture(pc, 112))
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(BasePanel.wrap_label("%s · %s" % [tr(str(pc.get("name", ""))), tr("PH_AD_ON").format({"p": UI.money(int(pc.get("ask", 0)))})], 19, UI.TEXT, true))
	var b := UI.button(tr("PH_SELL_NOW").format({"p": UI.money(int(s.offer))}), func(): send(tr("TK_SUG_DEAL")), UI.GREEN, 80, 24)
	b.add_to_group("tut:sell_now")
	v.add_child(b)
	return card


## Face to face: what you may do with the computer before paying.
func _build_tools(typing: bool) -> void:
	UI.clear(_tools)
	_tools.visible = live and deal.has("pc") and not _bought
	if not _tools.visible:
		return
	for t in [["look", "eye", "PH_LOOK"], ["power_on", "power", "PH_POWER"], ["open_side", "pc-case", "PH_OPEN"]]:
		var how := str(t[0])
		var b := UI.button(tr(str(t[2])), func(): _try(how), UI.CARD2, 72, 19, str(t[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.disabled = typing
		b.add_to_group("tut:try_" + how)
		_tools.add_child(b)


func _try(how: String) -> void:
	var r: Dictionary = Game.look_listing(deal, how)
	if str(r.get("text", "")) == "":
		return
	Sfx.play("power" if how == "power_on" and r.ok else "box")
	# a refusal is said by the seller, everything else is what you notice yourself
	_finish_line()
	_add("note" if r.ok else "client", str(r.text))
	if not r.ok:
		_speak(_msgs()[-1])
	refresh()
