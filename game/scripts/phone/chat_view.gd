extends Control
## One conversation: free text field, quick replies, typing dots, portraits. Used by the phone (clients, buyers,
## online sellers) and by the place pages of the map (sellers face to face, with looking / powering on).
## setup(host, {"client": key}) or setup(host, {"deal": listing, "live": bool}). host is the BasePanel around it.
## The deals themselves are made by Talk.reply(); this file only shows them.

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
var _asked := ""        # text waiting for an answer
var _lines: Array = []  # answer lines still to be "typed"
var _wait := 0.0
var _key := ""
var _bought := false
var _late: Array = []
var _story := {}
# the line being spoken right now
var _voice: Voice
var _said := {}
var _said_l: Label
var _said_i := 0
var _hold := 0.0
var _said_v: Tg.VoiceBubble
var _face: Control
var _status: Label
var _money: Label
var _tip: Control
var _quick_box: MarginContainer
var _stickers: Control
var _page: Control
var _col: Control
var _in_place := false
var _replay := {}            # the voice message being listened to
var _new_from := 0          # messages from here on pop in


func setup(h: BasePanel, what: Dictionary) -> void:
	host = h
	client = str(what.get("client", ""))
	deal = what.get("deal", {})
	live = what.get("live", false)


func _ready() -> void:
	_bought = (deal.get("mem", {}) as Dictionary).get("bought", false)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_voice = Voice.new()
	add_child(_voice)
	add_child(Tg.wallpaper())
	var col := UI.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(col)
	col.add_child(_header())
	_col = col
	_tip = Control.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tip)
	_pin = MarginContainer.new()
	col.add_child(_pin)
	_scroll = UI.scroll()
	_scroll.scroll_deadzone = 24
	col.add_child(_scroll)
	var m := _margin(10, 14)
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_right", 22)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(m)
	_list = UI.vbox(5)
	# a short talk sits at the bottom, above the keyboard
	_list.alignment = BoxContainer.ALIGNMENT_END
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(_list)
	# a tap on the talk shows the whole line at once
	_scroll.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_finish_line())
	_scroll.get_v_scroll_bar().changed.connect(_to_end)
	_quick_box = _margin(0, 10)
	_quick_box.add_theme_constant_override("margin_left", 10)
	_quick_box.add_theme_constant_override("margin_right", 10)
	col.add_child(_quick_box)
	var qv := UI.vbox(8)
	_quick_box.add_child(qv)
	_tools = UI.hbox(8)
	qv.add_child(_tools)
	var qs := UI.hscroll()
	qs.custom_minimum_size.y = 62
	qv.add_child(qs)
	_quick = UI.hbox(8)
	qs.add_child(_quick)
	var bar := PanelContainer.new()
	var sb := UI.box(Tg.BAR, 0, 0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 10
	bar.add_theme_stylebox_override("panel", sb)
	col.add_child(bar)
	var bv := UI.vbox(0)
	bar.add_child(bv)
	var row := UI.hbox(4)
	bv.add_child(row)
	var smile := UI.icon_button("sticker", _toggle_stickers, Tg.BAR, 84, Tg.MUTED)
	smile.add_to_group("tut:chat_stickers")
	row.add_child(smile)
	field = LineEdit.new()
	field.placeholder_text = tr("TG_MESSAGE")
	field.max_length = 160
	field.custom_minimum_size.y = 84
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.caret_blink = true
	field.context_menu_enabled = false
	field.add_theme_font_size_override("font_size", 25)
	field.add_theme_color_override("font_color", Tg.TEXT)
	field.add_theme_color_override("caret_color", Tg.LINK)
	field.add_theme_color_override("font_placeholder_color", Tg.MUTED)
	for k in ["normal", "focus", "read_only"]:
		var fb := UI.box(Color(0, 0, 0, 0), 0, 0)
		fb.content_margin_left = 6
		field.add_theme_stylebox_override(k, fb)
	field.text_submitted.connect(func(_t): send(field.text))
	field.focus_entered.connect(func(): _stickers.visible = false)
	field.add_to_group("tut:chat_field")
	row.add_child(field)
	var go := UI.icon_button("send", func(): send(field.text), Tg.BAR, 84, Tg.LINK)
	go.add_to_group("tut:chat_send")
	row.add_child(go)
	_stickers = _sticker_panel()
	_stickers.visible = false
	bv.add_child(_stickers)
	_kb = Control.new()
	bv.add_child(_kb)
	var edge := Control.new()          # pull from the left edge to go back
	edge.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	edge.offset_top = BasePanel.HEAD_H
	edge.offset_right = 22
	edge.offset_bottom = -120
	edge.gui_input.connect(_edge)
	add_child(edge)
	if not deal.is_empty() and _msgs().is_empty():
		_add("client", str(deal.get("note", "TK_S_PRICE")) if deal.has("pc") else tr("TK_S_LOOK" if live else "TK_HI_KIND"))
	if (not deal.is_empty() and _msgs().size() == 1) or (client != "" and main_unread()):
		_speak(_msgs()[-1])
	refresh()
	# slides in from the right over the list
	position.x = host.size.x
	var t := create_tween()
	t.tween_property(self, "position:x", 0.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_in_place = true
		_under(false))


## What is under the talk need not be drawn.
func _under(on: bool) -> void:
	if host != null and is_instance_valid(host) and host.scroller != null:
		(host.scroller.get_parent() as Control).visible = on


func covers() -> bool:
	return _in_place


## Slides out and goes away.
func leave() -> void:
	_under(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.release_focus()
	var t := create_tween()
	t.tween_property(self, "position:x", host.size.x, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)


func _edge(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_under(true)
		position.x = maxf(0.0, position.x + e.relative.x)
	elif e is InputEventMouseButton and not e.pressed:
		if position.x > size.x * 0.28:
			host.close_chat()
		elif position.x > 0.0:
			var t := create_tween()
			t.tween_property(self, "position:x", 0.0, 0.15)
			t.tween_callback(_under.bind(false))


func _header() -> Control:
	var p := PanelContainer.new()
	var sb := UI.box(Tg.BAR, 0, 0)
	sb.content_margin_left = 6
	sb.content_margin_right = 14
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size.y = BasePanel.HEAD_H
	var h := UI.hbox(12)
	p.add_child(h)
	var back := UI.icon_button("arrow-left", func(): host.close_chat(), Tg.BAR, 80, Tg.TEXT)
	back.add_to_group("tut:back")
	h.add_child(back)
	var tap := BasePanel.tap_card(_profile, Tg.BAR, 0, 0)
	tap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tap.add_to_group("tut:profile")
	h.add_child(tap)
	var th := UI.hbox(14)
	tap.add_child(th)
	_face = Tg.avatar(_portrait_name(), 78)
	_face.pivot_offset = Vector2(39, 74)
	th.add_child(_face)
	var v := UI.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(v)
	var n := UI.label(BasePanel.who(_portrait_name()), 26, Tg.TEXT, false, UI.font_bold)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(n)
	_status = UI.label("", 19, Tg.MUTED)
	v.add_child(_status)
	if not deal.is_empty() or Data.BUYERS.has(client):
		_money = UI.label("", 24, UI.MONEY, false, UI.font_bold)
		h.add_child(_money)
	return p


## Big photo and a few words about the person.
func _profile() -> void:
	field.release_focus()
	var id := _portrait_name()
	var page := ColorRect.new()
	page.color = Tg.BG
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(page)
	_page = page
	var col := UI.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(col)
	var pic := Control.new()
	pic.custom_minimum_size.y = 660
	pic.clip_contents = true
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tex: Texture2D = load("res://art/people/%s.png" % str(BasePanel.FACES.get(id, "galya")))
	var bg := BasePanel.name_color(id).lerp(Color("22303f"), 0.35)
	pic.draw.connect(func():
		pic.draw_rect(Rect2(Vector2.ZERO, pic.size), bg)
		pic.draw_circle(Vector2(pic.size.x * 0.5, 330), 300, bg.lightened(0.10))
		pic.draw_texture_rect(tex, Rect2((pic.size.x - 640) * 0.5, 20, 640, 640), false)
		pic.draw_rect(Rect2(0, 520, pic.size.x, 140), Color(0, 0, 0, 0.42))
		pic.draw_string(UI.font_title, Vector2(28, 590), BasePanel.who(id), HORIZONTAL_ALIGNMENT_LEFT, pic.size.x - 50, 40, Color.WHITE)
		pic.draw_string(UI.font_body, Vector2(28, 630), Tg.status(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.8)))
	col.add_child(pic)
	var back := UI.icon_button("arrow-left", _close_profile, Color(0.05, 0.09, 0.13, 0.6), 80, Color.WHITE)
	back.position = Vector2(14, 14)
	back.add_to_group("tut:profile_back")
	page.add_child(back)
	var facts: Array = []
	var bio := str((Data.CLIENTS.get(id, {}) as Dictionary).get("who", ""))
	if bio != "":
		facts.append([tr(bio), "TG_ABOUT"])
	facts.append([tr("TG_P_" + Talk._pers(_ctx()).to_upper()), "TG_CHARACTER"])
	if Data.CLIENTS.has(id):
		facts.append([str(Game.reviews.filter(func(r): return str(r.get("client", "")) == id).size()), "TG_DONE"])
	for f in facts:
		var m := _margin(16, 14)
		m.add_theme_constant_override("margin_left", 28)
		m.add_theme_constant_override("margin_right", 28)
		var v := UI.vbox(2)
		m.add_child(v)
		v.add_child(BasePanel.wrap_label(str(f[0]), 25, Tg.TEXT))
		v.add_child(UI.label(tr(str(f[1])), 19, Tg.MUTED))
		var pc := PanelContainer.new()
		var sb := UI.box(Tg.BAR, 0, 0)
		sb.border_color = Tg.LINE
		sb.border_width_bottom = 2
		pc.add_theme_stylebox_override("panel", sb)
		pc.add_child(m)
		col.add_child(pc)
	# room for the hint card of the tutorial
	if host.main.tip_height() > 0:
		col.offset_top = BasePanel.HEAD_H + host.main.tip_height()
	page.position.x = size.x
	var t := create_tween()
	t.tween_property(page, "position:x", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): _col.visible = _page == null)


func _close_profile() -> void:
	if _page == null:
		return
	var p := _page
	_page = null
	_col.visible = true
	var t := create_tween()
	t.tween_property(p, "position:x", size.x, 0.2)
	t.tween_callback(p.queue_free)


## Android back: the profile first, then the stickers.
func back() -> bool:
	if _page != null:
		_close_profile()
		return true
	if _stickers.visible:
		_stickers.visible = false
		return true
	return false


# ---------------------------------------------------------------- stickers

func _toggle_stickers() -> void:
	field.release_focus()
	_stickers.visible = not _stickers.visible


func _sticker_panel() -> Control:
	var g := GridContainer.new()
	g.columns = 8
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	for e in Tg.EMOJI:
		var id := str(e)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.icon = Tg.emoji(id)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(84, 84)
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, UI.box(Tg.FIELD if k == "pressed" else Color(0, 0, 0, 0), 18, 10))
		b.pressed.connect(send_sticker.bind(id))
		b.add_to_group("tut:st_" + id)
		g.add_child(b)
	return g


func send_sticker(id: String) -> void:
	if _asked != "" or not _lines.is_empty():
		return
	_finish_line()
	_stickers.visible = false
	Sfx.play("pop")
	_add("me", "", {"kind": "sticker", "st": id})
	_asked = "sticker:" + id
	_wait = randf_range(1.0, 1.6)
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
	if _said_v != null and is_instance_valid(_said_v):
		_said_v.progress = 1.0
		_said_v.queue_redraw()
	_said_v = null
	_wait = 0.35


func _talk_on(delta: float) -> void:
	if _said_l == null or not is_instance_valid(_said_l):
		return
	_hold -= delta
	var text := _said_l.text
	while _hold <= 0.0:
		if _said_i >= text.length():
			_finish_line()
			return
		var ch := text[_said_i]
		_said_i += 1
		_said_l.visible_characters = _said_i
		if _said_v != null and is_instance_valid(_said_v):
			_said_v.progress = minf(0.99, float(_said_i) / text.length())
			_said_v.queue_redraw()
		_hold += 1.0 / Voice.pace(_portrait_name()) + Voice.pause(ch)
		if _voice.letter(_portrait_name(), ch, text, _said_i):
			_face.scale = Vector2(1.03, 1.10)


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


func _add(from: String, text: String, more := {}) -> void:
	if deal.is_empty():
		Game.post_chat(client, from, text)
		if from != "me":
			Game.mark_read(client)
	else:
		if not deal.has("mem"):
			deal["mem"] = {}
		if not deal.mem.has("chat"):
			deal.mem["chat"] = []
		deal.mem.chat.append({"from": from, "text_key": text, "args": {}, "day": Game.day, "minute": Game.minute})
	if not more.is_empty():
		(_msgs()[-1] as Dictionary).merge(more, true)


## A line of the answer: words, {"st": sticker} or {"vo": words said with the voice}.
func _add_line(l: Variant) -> void:
	if l is Dictionary and l.has("st"):
		_add("client", "", {"kind": "sticker", "st": str(l.st)})
	elif l is Dictionary:
		_add("client", str(l.vo), {"kind": "voice"})
	else:
		_add("client", str(l))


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
	_wait = randf_range(1.0, 1.7)
	refresh()


func _answer() -> void:
	var text := _asked
	_asked = ""
	if text.begins_with("sticker:"):
		var e := text.trim_prefix("sticker:")
		if e in ["1f4a9", "1f44e", "1f621", "1f925"]:
			_lines = [{"st": ["1f62d", "1f631", "1f621"].pick_random()}]
		elif e in ["2764", "1f60d", "1f64f"]:
			_lines = [tr("TK_NICE"), {"st": "2764"}]
		else:
			_lines = [{"st": [e, "1f600", "1f602", "1f44d", "1f60e"].pick_random()}]
		return
	if _bought:
		_lines = [tr("TK_THANKS"), {"st": "1f91d"}]
		return
	var before: Variant = _msgs()[-1] if not _msgs().is_empty() else null
	var r: Dictionary = Talk.reply(_ctx(), text)
	_lines = r.lines
	# what the game itself wrote in the meantime is said after the answer, one by one
	var msgs := _msgs()
	while not msgs.is_empty() and before != null and not is_same(msgs[-1], before):
		var x: Dictionary = msgs.pop_back()
		if str(x.from) == "client":
			_late.push_front(BasePanel.msg_text(x))
	_lines.append_array(_late)
	_late = []
	var mood := int(r.get("mood", 0))
	if r.get("voice", false) and _lines.size() == 1 and randf() < 0.7:
		_lines = [{"vo": str(_lines[0])}]
	elif mood >= 1 and randf() < 0.3:
		_lines.append({"st": ["1f600", "1f60e", "1f44d", "1f525"].pick_random()})
	elif mood <= -1 and randf() < 0.4:
		_lines.append({"st": ["1f621", "1f92f", "1f631"].pick_random()})
	if mood >= 1 or str(r.action) == "accept":
		# they put a reaction on what you wrote
		for i in range(_msgs().size() - 1, -1, -1):
			if str(_msgs()[i].get("from", "")) == "me":
				_msgs()[i]["re"] = ["2764", "1f44d", "1f525"].pick_random() if str(r.action) != "accept" else "1f91d"
				break
	match str(r.action):
		"accept":
			Sfx.play("coin")
			Sfx.vibrate(30)
			if not deal.is_empty():
				_bought = true
				if not deal.has("mem"):
					deal["mem"] = {}
				deal.mem["bought"] = true
				if not live:
					Game.bought_talks.append(deal)
					if Game.bought_talks.size() > 8:
						Game.bought_talks.pop_front()
			host.main.refresh_world()
		"decline":
			Sfx.play("bad")
		"price", "counter":
			Sfx.play("coin")


func _process(delta: float) -> void:
	_keyboard(delta)
	_tip.custom_minimum_size.y = host.main.tip_height()
	_face.scale = _face.scale.lerp(Vector2.ONE, minf(1.0, delta * 14.0))
	_show_status()
	if _money:
		_money.text = UI.money(Game.money)
	if not _said.is_empty():
		_talk_on(delta)
		return
	if _asked == "" and _lines.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		if _asked != "":
			refresh()          # the second check mark comes when it is read
		return
	if _asked != "":
		_answer()
	if not _lines.is_empty():
		var l: Variant = _lines.pop_front()
		_add_line(l)
		if l is String:
			_speak(_msgs()[-1])
		else:
			Sfx.play("msg")
		_wait = 1.0
	refresh()


func _busy() -> bool:
	return _asked != "" or not _lines.is_empty()


func _read() -> bool:
	return _asked == "" or _wait < 0.9


func _show_status() -> void:
	if (_busy() and _read()) or not _said.is_empty():
		var rec: bool = not _lines.is_empty() and _lines[0] is Dictionary and _lines[0].has("vo")
		_status.text = Tg.t("TG_RECORDS" if rec else "TG_TYPING") + ".".repeat(1 + int(Time.get_ticks_msec() / 350.0) % 3)
		_status.add_theme_color_override("font_color", Tg.LINK)
	else:
		var on := live or Tg.online(_portrait_name())
		_status.text = tr(host.title()) if live else Tg.status(_portrait_name())
		_status.add_theme_color_override("font_color", Tg.LINK if on else Tg.MUTED)


## Leaving in the middle of an answer must not lose it (the deal may already be made).
func _exit_tree() -> void:
	if _asked != "":
		_answer()
	for l in _lines:
		_add_line(l)
	_lines = []
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func _keyboard(delta: float) -> void:
	var h := 0.0
	if field.has_focus():
		var win := float(DisplayServer.window_get_size().y)
		if win > 0.0:
			h = maxf(0.0, DisplayServer.virtual_keyboard_get_height() * get_viewport_rect().size.y / win)
	var cur := _kb.custom_minimum_size.y
	if absf(cur - h) > 0.5:
		_kb.custom_minimum_size.y = move_toward(cur, h, delta * 2600.0)
	_kb.visible = _kb.custom_minimum_size.y > 1.0


# ---------------------------------------------------------------- picture

func refresh() -> void:
	if _list == null:
		return
	var o := order() if deal.is_empty() else {}
	var s := sale() if deal.is_empty() else {}
	var msgs := _msgs()
	var pc_ok := not o.is_empty() and int(o.get("pc", -1)) >= 0 and Game.can_deliver(o, Game.find_pc(int(o.pc)))
	var last: Dictionary = msgs[-1] if not msgs.is_empty() else {}
	var key := str([msgs.size(), last.get("text_key", ""), last.get("minute", 0), last.get("heard", false), _busy(), _read(), o.get("stage", ""), o.get("pay", 0),
		o.get("deadline", 0), pc_ok, s.get("offer", 0), s.get("uid", 0), deal.get("price", 0), _bought, Game.money, _replay])
	if key == _key:
		return
	_key = key
	if client != "":
		Game.mark_read(client)
	UI.clear(_list)
	_said_l = null
	_said_v = null
	var day := -1
	if not deal.is_empty() and deal.has("pc"):
		_list.add_child(Tg.pill(Tg.day_name(int(deal.get("day", Game.day)))))
		day = int(deal.get("day", Game.day))
		_list.add_child(_photo(deal.pc, deal.get("visible", []), BasePanel.deal_title(deal), UI.money(int(deal.price))))
	for i in msgs.size():
		var m: Dictionary = msgs[i]
		if int(m.get("day", 0)) != day:
			day = int(m.get("day", 0))
			_list.add_child(Tg.pill(Tg.day_name(day)))
		var from := str(m.get("from", ""))
		var first := i == 0 or str(msgs[i - 1].get("from", "")) != from
		var end := i == msgs.size() - 1 or str(msgs[i + 1].get("from", "")) != from
		var b := _bubble(m, first, end, i == msgs.size() - 1)
		_list.add_child(b)
		if _new_from > 0 and i >= _new_from:
			b.modulate.a = 0.0
			b.pivot_offset = Vector2(0 if from != "me" else 676, 60)
			b.scale = Vector2(0.86, 0.86)
			var t := b.create_tween().set_parallel()
			t.tween_property(b, "modulate:a", 1.0, 0.14)
			t.tween_property(b, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_new_from = msgs.size()
	if not o.is_empty() and not _busy():
		_list.add_child(_order_msg(o))
	UI.clear(_pin)
	if not deal.is_empty():
		_pin.add_child(_deal_bar())
	elif not s.is_empty():
		_pin.add_child(_sale_bar(s))
	UI.clear(_quick)
	_quick.get_parent().visible = not _bought
	if not _bought:
		for t in Talk.suggest(_ctx()):
			var text := str(t)
			var b := UI.button(text, func(): send(text), Color(0.11, 0.18, 0.26, 0.94), 60, 21)
			b.disabled = _busy()
			b.add_to_group("tut:quick")
			_quick.add_child(b)
	_build_tools(_busy())


func _portrait_name() -> String:
	return str(deal.get("seller", "")) if not deal.is_empty() else client


func _bubble(m: Dictionary, first: bool, end: bool, newest: bool) -> Control:
	var from := str(m.get("from", ""))
	var text := BasePanel.msg_text(m)
	if from == "note":
		return Tg.pill(text, "eye")
	var mine := from == "me"
	var state := "" if not mine else ("sent" if newest and not _read() else "read")
	var row := UI.hbox(0)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var b: Control
	match str(m.get("kind", "")):
		"sticker":
			b = Tg.StickerView.new()
			b.setup(str(m.get("st", "1f600")), m, state)
		"voice":
			b = Tg.VoiceBubble.new()
			b.setup(text, m, first, end, m.get("heard", false))
			if is_same(m, _said):
				b.label.visible_characters = _said_i
				_said_l = b.label
				_said_v = b
				b.progress = 0.01
			b.play.connect(_listen.bind(m))
		_:
			b = Tg.Bubble.new()
			b.setup(text, m, first, end, state)
			if is_same(m, _said):
				b.label.visible_characters = _said_i
				_said_l = b.label
	if mine:
		row.add_child(UI.spacer())
	row.add_child(b)
	if not mine:
		row.add_child(UI.spacer())
	if first:
		var gap := MarginContainer.new()
		gap.add_theme_constant_override("margin_top", 8)
		gap.mouse_filter = Control.MOUSE_FILTER_PASS
		gap.add_child(row)
		return gap
	return row


## Play a voice message: the person mumbles it and the words appear under the waves.
func _listen(m: Dictionary) -> void:
	_finish_line()
	m["heard"] = true
	_speak(m)
	_key = ""
	refresh()


## A photo of a computer with a caption.
func _photo(pc: Dictionary, seen: Array, caption: String, price: String) -> Control:
	var row := UI.hbox(0)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Tg.IN, 26, 6))
	p.custom_minimum_size.x = 520
	row.add_child(p)
	var v := UI.vbox(8)
	p.add_child(v)
	v.add_child(_shot(pc, seen))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_bottom", 8)
	v.add_child(m)
	var tv := UI.vbox(2)
	m.add_child(tv)
	tv.add_child(BasePanel.wrap_label(caption, 23, Tg.TEXT))
	if price != "":
		tv.add_child(UI.label(price, 28, Tg.LINK, false, UI.font_bold))
	row.add_child(UI.spacer())
	return row


## The picture itself: the computer on somebody's floor.
func _shot(pc: Dictionary, seen: Array) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(508, 300)
	c.clip_contents = true
	var tint := Color.from_hsv(fposmod(float(pc.get("uid", 1)) * 0.137, 1.0), 0.22, 0.52)
	var clip := StyleBoxFlat.new()
	clip.bg_color = tint
	clip.set_corner_radius_all(20)
	c.draw.connect(func():
		c.draw_style_box(clip, Rect2(Vector2.ZERO, c.size))
		clip.bg_color = tint
		for i in 5:
			c.draw_rect(Rect2(0, 206 + i * 20, c.size.x, 18), Color("6b4a33").lerp(Color("4a3324"), i * 0.2))
		c.draw_circle(Vector2(c.size.x * 0.5, 246), 120, Color(0, 0, 0, 0.12)))
	var pic := BasePanel.pc_picture(pc, 280, seen)
	pic.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0), 0, 0))
	pic.position = Vector2(114, 8)
	c.add_child(pic)
	return c


## The order as a post with buttons under it.
func _order_msg(o: Dictionary) -> Control:
	var gap := _margin(10, 0)
	gap.add_theme_constant_override("margin_left", 0)
	gap.add_theme_constant_override("margin_right", 40)
	var out := UI.vbox(6)
	gap.add_child(out)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(Tg.IN, 26, 16))
	out.add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	var type := str(o.get("type", "repair"))
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(UI.icon(BasePanel.order_icon(type), Tg.LINK, 44))
	var tv := UI.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(BasePanel.wrap_label(BasePanel.order_name(type), 24, Tg.LINK, true))
	tv.add_child(BasePanel.wrap_label(Game.order_symptom(o), 21, Tg.TEXT))
	var req: String = Game.order_requirement(o)
	if req != "":
		v.add_child(BasePanel.wrap_label(req, 20, UI.WARN, true))
	var facts := UI.hbox(20)
	v.add_child(facts)
	facts.add_child(UI.label(UI.money(int(o.get("pay", 0))), 30, UI.MONEY, false, UI.font_bold))
	if int(o.get("budget", 0)) > 0:
		facts.add_child(UI.label(tr("SH_BUDGET").format({"v": UI.money(int(o.budget))}), 20, Tg.MUTED))
	var deadline := int(o.get("deadline", Game.day))
	facts.add_child(UI.label(tr("SH_DEADLINE").format({"d": deadline}), 20, UI.DANGER if Game.day > deadline else Tg.MUTED))
	var stage := str(o.get("stage", ""))
	var row := UI.hbox(6)
	if stage == "offer":
		out.add_child(row)
		row.add_child(Tg.button(tr("SH_DECLINE"), func(): host._decline(o), Color(0.16, 0.25, 0.34, 0.95), 84))
		var yes := Tg.button(tr("SH_ACCEPT"), func(): host._accept(o), Tg.GOOD, 84)
		yes.add_to_group("tut:accept")
		row.add_child(yes)
	elif stage == "pickup":
		var go := Tg.button(tr("SH_PICKUP"), func(): host._pickup(o), Tg.GOOD, 88, "car")
		go.add_to_group("tut:pickup")
		out.add_child(go)
	else:
		var pc: Dictionary = Game.find_pc(int(o.get("pc", -1)))
		if not pc.is_empty() and Game.can_deliver(o, pc):
			var d := Tg.button("%s   %s" % [tr("SH_DELIVER"), UI.money(int(o.get("pay", 0)))], func(): host.main.deliver_order(o, pc), Tg.GOOD, 88)
			d.add_to_group("tut:deliver")
			out.add_child(d)
		else:
			if not pc.is_empty():
				var issues: Array = Game.deliver_issues(o, pc)
				if not issues.is_empty():
					v.add_child(BasePanel.state_line({"text": tr("SH_LEFT").format({"t": tr(str(issues[0]))}), "color": UI.WARN, "icon": "clipboard-list"}, 19))
			var b := Tg.button(tr("SH_TO_BENCH"), func(): host._to_bench(o), Tg.ACC, 88, "wrench")
			b.add_to_group("tut:tobench")
			out.add_child(b)
	return gap


## Bar under the header, like a pinned message: a picture, two lines and the button.
func _bar(pic: Control, title: String, sub: String, btn: Button) -> Control:
	var p := PanelContainer.new()
	var sb := UI.box(Tg.BAR, 0, 0)
	sb.border_color = Tg.LINE
	sb.border_width_top = 2
	sb.content_margin_left = 14
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	var h := UI.hbox(12)
	p.add_child(h)
	var mark := ColorRect.new()
	mark.color = Tg.LINK
	mark.custom_minimum_size.x = 4
	h.add_child(mark)
	h.add_child(pic)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(BasePanel.Kit.clamp_lines(BasePanel.wrap_label(title, 20, Tg.LINK, true), 1))
	v.add_child(BasePanel.Kit.clamp_lines(BasePanel.wrap_label(sub, 19, Tg.MUTED), 1))
	if btn != null:
		btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		btn.clip_text = false
		h.add_child(btn)
	return p


## Computer or part for sale: picture, price and "take it".
func _deal_bar() -> Control:
	var is_pc := deal.has("pc")
	var pic: Control = BasePanel.pc_picture(deal.pc, 78, [] if _bought else deal.get("visible", [])) if is_pc else UI.thumb(str(deal.id), 78)
	if _bought:
		var go: Button = null
		var own: Dictionary = Game.find_pc(int(deal.pc.uid)) if is_pc else {}
		if not own.is_empty():
			go = Tg.button(tr("SH_TO_BENCH"), func():
				Game.put_on_bench(own)
				host.main.refresh_world()
				host.main.open_panel("bench"), Tg.GOOD, 76)
			go.add_to_group("tut:deal_bench")
		return _bar(pic, tr("PH_BOUGHT"), BasePanel.deal_title(deal), go)
	var buy := Tg.button(tr("PH_TAKE").format({"p": UI.money(int(deal.price))}), func(): send(tr("TK_SUG_TAKE")), Tg.GOOD, 76)
	buy.add_to_group("tut:take")
	return _bar(pic, UI.money(int(deal.price)), BasePanel.deal_title(deal), buy)


func _sale_bar(s: Dictionary) -> Control:
	var pc: Dictionary = Game.find_pc(int(s.pc))
	var b := Tg.button(tr("PH_SELL_NOW").format({"p": UI.money(int(s.offer))}), func(): send(tr("TK_SUG_DEAL")), Tg.GOOD, 76)
	b.add_to_group("tut:sell_now")
	return _bar(BasePanel.pc_picture(pc, 78), tr(str(pc.get("name", ""))), tr("PH_AD_ON").format({"p": UI.money(int(pc.get("ask", 0)))}), b)


## Face to face: what you may do with the computer before paying.
func _build_tools(typing: bool) -> void:
	UI.clear(_tools)
	_tools.visible = live and deal.has("pc") and not _bought
	if not _tools.visible:
		return
	for t in [["look", "eye", "PH_LOOK"], ["power_on", "power", "PH_POWER"], ["open_side", "pc-case", "PH_OPEN"]]:
		var how := str(t[0])
		var b := UI.button(tr(str(t[2])), func(): _try(how), Color(0.11, 0.18, 0.26, 0.94), 72, 19, str(t[1]))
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
