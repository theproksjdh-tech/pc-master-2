class_name BasePanel
extends Control
## Base of every menu panel (bench, storage, upgrades, phone, settings, map).
## A panel overrides title() (i18n key or plain text), subtitle(), watch() (Game signals) and build(). build()
## fills `body` (scrolling) and may put fixed tabs into `top`; the frame is made once, the content is rebuilt
## when a watched signal fires. Also home of the widgets all panels share (money pill, part rows, part sheet).
## Public: main, arg, body, scroller, top, sheet, tip_slot, mark_dirty(), rebuild(), tabs(), empty_note(),
## handle_back(), show_part(inst, pc), show_picker(pc, cat).
## Colours and style boxes come from UI only (the theme is owned by ui.gd).

const Kit := preload("res://scripts/screens/screen_kit.gd")
const M := 14
const DOCK_H := 112.0
const HEAD_H := 108.0

var main: Control
var arg: Variant = null
var body: VBoxContainer
var scroller: ScrollContainer
var top: VBoxContainer
var sheet: Dictionary = {}
## Room kept free for the tutorial card, so it never covers anything.
var tip_slot: Control
var _head: Dictionary = {}
var _money_label: Label
var _money_seen := -999999999
var _dirty := false
## the open conversation (scripts/phone/chat_view.gd); it covers the whole panel
var chat: Control


# ---------------------------------------------------------------- overridables

func title() -> String:
	return ""


func subtitle() -> String:
	return ""


func watch() -> Array:
	return []


func accent() -> Color:
	return UI.ACCENT


func build() -> void:
	pass


## Full panels leave room for the bottom dock under them.
func with_dock() -> bool:
	return chat == null


## True: only the lower part of the screen is covered, the 3D view stays visible above.
func is_sheet() -> bool:
	return false


func sheet_height() -> float:
	return 560.0


## Width taken by the header's right side (money, plus buttons a panel adds there).
func head_right_w() -> float:
	return 140.0


## Android back / header back button. Return true when the panel used it itself.
func handle_back() -> bool:
	if Kit.sheet_open(sheet):
		Kit.close_sheet(sheet)
		return true
	return false


# ---------------------------------------------------------------- frame

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_sheet():
		_frame_sheet()
	else:
		_frame_full()
	for s in watch():
		if not s.is_connected(mark_dirty):
			s.connect(mark_dirty)
	build()


## [back] title / subtitle ... money
func _make_header() -> Control:
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, M)
	m.custom_minimum_size.y = HEAD_H
	var h := UI.hbox(14)
	m.add_child(h)
	var back := UI.icon_button("arrow-left", func(): _back(), UI.CARD, 80, UI.TEXT)
	back.add_to_group("tut:back")
	h.add_child(back)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var t := UI.title("", 30)
	t.clip_text = true
	v.add_child(t)
	var s := UI.label("", 18, UI.MUTED, true)
	Kit.clamp_lines(s, 2)
	v.add_child(s)
	var right := UI.hbox(10)
	right.alignment = BoxContainer.ALIGNMENT_END
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(right)
	var pill := money_pill(Game.money)
	_money_label = pill.get_meta("label")
	_money_seen = Game.money
	right.add_child(pill)
	_head = {"title": t, "sub": s, "right": right, "back": back}
	_head_text()
	return m


func _frame_full() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var col := UI.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_bottom = -DOCK_H if with_dock() else 0.0
	add_child(col)
	col.add_child(_make_header())
	tip_slot = Control.new()
	tip_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tip_slot)
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", M)
	tm.add_theme_constant_override("margin_right", M)
	col.add_child(tm)
	top = UI.vbox(8)
	tm.add_child(top)
	var pg := Kit.page(24, 10)
	scroller = pg[0]
	body = pg[1]
	col.add_child(scroller)


func _frame_sheet() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := ColorRect.new()
	bar.color = UI.BG
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = HEAD_H
	add_child(bar)
	var head := _make_header()
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	add_child(head)
	tip_slot = Control.new()
	tip_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_slot.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tip_slot.offset_top = HEAD_H
	tip_slot.offset_bottom = HEAD_H
	add_child(tip_slot)
	var panel := PanelContainer.new()
	var sb := UI.box(UI.PANEL, 30, 0)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_top = 14
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_top = -sheet_height()
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var col := UI.vbox(0)
	panel.add_child(col)
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", M)
	tm.add_theme_constant_override("margin_right", M)
	col.add_child(tm)
	top = UI.vbox(8)
	tm.add_child(top)
	scroller = UI.scroll()
	scroller.scroll_deadzone = 24
	col.add_child(scroller)
	var bm := MarginContainer.new()
	bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bm.add_theme_constant_override("margin_left", M)
	bm.add_theme_constant_override("margin_right", M)
	scroller.add_child(bm)
	body = UI.vbox(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bm.add_child(body)


func _head_text() -> void:
	if not _head.is_empty():
		Kit.set_header(_head, tr(title()), subtitle(), head_right_w())


## A fresh bottom sheet (closes the open one); returns its content box.
func new_sheet() -> VBoxContainer:
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	(sheet.dim as ColorRect).color = Color(UI.DARK, 0.72)
	return sheet.box


func _back() -> void:
	if main and main.has_method("back"):
		main.back()
	elif not handle_back():
		queue_free()


func mark_dirty(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	_dirty = true


func rebuild() -> void:
	_dirty = false
	var sv := scroller.scroll_vertical
	UI.clear(top)
	UI.clear(body)
	_head_text()
	build()
	if sv > 0:
		scroller.set_deferred("scroll_vertical", sv)


func _process(_d: float) -> void:
	if _dirty:
		rebuild()
	if _money_label and Game.money != _money_seen:
		_money_seen = Game.money
		_money_label.text = UI.money(Game.money)
		UI.bump(_money_label.get_parent().get_parent(), 0.12)
	if tip_slot and main and main.has_method("tip_height"):
		var h: float = main.tip_height()
		if is_sheet():
			tip_slot.offset_bottom = HEAD_H + h
		elif absf(tip_slot.custom_minimum_size.y - h) > 0.5:
			tip_slot.custom_minimum_size.y = h


# ---------------------------------------------------------------- tabs and empty states

## names: Array of [i18n key, icon]. The selected tab is filled with the light accent.
func tabs(names: Array, current: int, cb: Callable) -> HBoxContainer:
	var row := UI.hbox(8)
	for i in names.size():
		var on := i == current
		var t := tap_card(Callable(), UI.ACCENT if on else UI.CARD, 6, 20)
		t.custom_minimum_size = Vector2(0, 80)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(2)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		var col: Color = UI.ink(UI.ACCENT) if on else UI.MUTED
		v.add_child(UI.icon(str(names[i][1]), col, 30))
		var l := UI.label(tr(str(names[i][0])), 17, col, false, UI.font_bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = 0
		v.add_child(l)
		t.set_meta("tab", i)
		t.add_to_group("tut:tab%d" % i)
		var idx := i
		t.tapped.connect(func(): cb.call(idx))
		row.add_child(t)
	return row


## A horizontal row of filter chips. items: [[id, text]]; `current` is selected.
func chips(items: Array, current: String, cb: Callable) -> Control:
	var sc := UI.hscroll()
	sc.custom_minimum_size.y = 80
	var row := UI.hbox(10)
	sc.add_child(row)
	for it in items:
		var id := str(it[0])
		var on := id == current
		var t := tap_card(func(): cb.call(id), UI.ACCENT if on else UI.CARD, 0, 22)
		t.custom_minimum_size = Vector2(96, 80)
		t.add_to_group("tut:chip:" + id)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 20)
		m.add_theme_constant_override("margin_right", 20)
		t.add_child(m)
		var l := UI.label(str(it[1]), 20, UI.ink(UI.ACCENT) if on else UI.TEXT, false, UI.font_bold)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m.add_child(l)
		row.add_child(t)
	return sc


func empty_note(key: String, icon_name := "package-open", sub_key := "") -> Control:
	var c := Kit.empty_state(icon_name, UI.MUTED, tr(key), tr(sub_key) if sub_key != "" else "")
	body.add_child(c)
	return c


# ---------------------------------------------------------------- shared widgets

static func money_pill(n: int, sz := 26) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UI.box(UI.CARD, 24, 0)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var h := UI.hbox(0)
	p.add_child(h)
	var l := UI.label(UI.money(n), sz, UI.MONEY, false, UI.font_bold)
	h.add_child(l)
	p.set_meta("label", l)
	return p


static func tap_card(cb: Callable, color := UI.CARD, pad := 12, radius := 22) -> Kit.TapCard:
	var c := Kit.TapCard.new()
	c.add_theme_stylebox_override("panel", UI.box(color, radius, pad))
	if cb.is_valid():
		c.tapped.connect(cb)
	return c


static func wrap_label(text: String, sz := 19, color := UI.TEXT, bold := false) -> Label:
	var l := UI.label(text, sz, color, true, UI.font_bold if bold else null)
	return l


## A thin, bold section header.
static func section(text: String) -> Label:
	return Kit.section(text, 24)


## Icon on a neutral rounded square (actions and navigation only; parts use UI.thumb).
static func disc(icon_name: String, color := UI.TEXT, sz := 72) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.CARD2, int(sz * 0.28), 0))
	p.custom_minimum_size = Vector2(sz, sz)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(UI.icon(icon_name, color, int(sz * 0.52)))
	return p


## The render of a part on its own (no plate), or its category icon when there is none.
static func part_picture(id: String, cat: String, sz: int) -> Control:
	var path: String = PartModels.thumb(id) if id != "" else ""
	if path == "":
		var c := CenterContainer.new()
		c.custom_minimum_size = Vector2(0, sz)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(UI.icon(str(UI.CAT_ICONS.get(cat, "package-open")), UI.CAT_COLORS.get(cat, UI.MUTED), int(sz * 0.55)))
		return c
	var r := TextureRect.new()
	r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(0, sz)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A lime price button (prices are the one thing besides the main action that may be lime).
static func price_button(price: int, cb: Callable, width := 132) -> Button:
	var b := UI.button(UI.money(price), cb, UI.GREEN, 80, 23)
	b.custom_minimum_size = Vector2(width, 80)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


static func client_color(o: Dictionary) -> Color:
	return Color.from_hsv(fposmod(float(o.get("hue", 0.58)), 1.0), 0.55, 0.72)


static func name_color(client: String) -> Color:
	var hue := float(hash(client)) * 0.000137
	if Data.CLIENTS.has(client):
		hue = float(Data.CLIENTS[client].hue)
	return Color.from_hsv(fposmod(hue, 1.0), 0.55, 0.72)


## Clients are ids that double as translation keys (NM_GALYA).
static func who(client: String) -> String:
	return String(TranslationServer.translate(client))


## The name of a fault the player has found: what it looks like under the microscope.
const FACES := {"NM_GALYA": "galya", "NM_OLEG": "oleg", "NM_TIMUR": "timur", "NM_MARINA": "marina", "NM_ANNA": "anna",
	"NM_SASHA": "sasha", "NM_IGOR": "igor", "NM_LIZA": "liza", "NM_BORIS": "boris", "NM_KARINA": "karina",
	"NM_PASHA": "pasha", "NM_VERA": "vera", "NM_DENIS": "denis", "NM_RUSLAN": "ruslan", "NM_KATYA": "katya",
	"NM_STEPAN": "stepan", "NM_MAX": "max", "NM_ELENA": "elena", "NM_B1": "artem", "NM_B2": "zhanna",
	"NM_B3": "danya", "NM_B4": "olga", "NM_B5": "maxim", "NM_B6": "semyon", "SELLER_1": "misha",
	"SELLER_2": "heap", "SELLER_3": "kirill", "SELLER_4": "petrovich", "SELLER_5": "vova", "SELLER_6": "warehouse",
	"WK_VITYA": "vitya", "WK_ARSEN": "arsen", "WK_SONYA": "sonya", "WK_GLEB": "gleb", "WK_NIKA": "nika"}


## Pixel portrait on a coloured tile; a letter when there is no picture.
static func face(client: String, sz := 72) -> Control:
	var path := "res://art/people/%s.png" % str(FACES.get(client, ""))
	if not FACES.has(client) or not ResourceLoader.exists(path):
		return UI.avatar(who(client), name_color(client), sz)
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tex: Texture2D = load(path)
	var bg := StyleBoxFlat.new()
	bg.bg_color = name_color(client).lerp(UI.PLATE, 0.5)
	bg.set_corner_radius_all(maxi(8, int(sz * 0.2)))
	c.draw.connect(func():
		c.draw_style_box(bg, Rect2(0, 0, sz, sz))
		# head and collar out of the 64x64 picture
		c.draw_texture_rect_region(tex, Rect2(sz * 0.04, sz * 0.02, sz * 0.92, sz * 0.92), Rect2(8, 3, 48, 48)))
	return c


## A computer: its case and, in front of it, up to two parts that can be seen (all when `seen` is empty).
static func pc_picture(pc: Dictionary, sz := 120, seen: Array = []) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.box(UI.PLATE, 18, 6))
	box.custom_minimum_size = Vector2(sz, sz)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var area := Control.new()
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(area)
	var parts: Dictionary = pc.get("parts", {})
	var list: Array = []
	for cat in ["case", "gpu", "cool", "cpu"]:
		if parts.has(cat) and (seen.is_empty() or cat in seen) and list.size() < 3:
			list.append(PartModels.thumb(str(parts[cat].id)))
	if list.is_empty() or str(list[0]) == "":
		var ic := UI.icon("pc-case", UI.MUTED, int(sz * 0.6))
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		area.add_child(ic)
	var i := 0
	for path in list:
		if str(path) == "":
			i += 1
			continue
		var t := TextureRect.new()
		t.texture = load(str(path))
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var a: Array = [[0.0, 0.0, 1.0, 1.0], [0.42, 0.5, 1.0, 1.0], [0.0, 0.56, 0.42, 1.0]][i]
		if i == 0 and list.size() > 1:
			a = [0.0, 0.0, 0.86, 0.86]
		t.anchor_left = a[0]
		t.anchor_top = a[1]
		t.anchor_right = a[2]
		t.anchor_bottom = a[3]
		area.add_child(t)
		i += 1
	return box


static func deal_title(l: Dictionary) -> String:
	if not l.has("pc"):
		return Data.short_name(str(l.id))
	var names: Array = []
	for cat in ["gpu", "cpu", "cool"]:
		if cat in l.get("visible", []) and l.pc.parts.has(cat):
			names.append(Data.short_name(str(l.pc.parts[cat].id)))
	return String(TranslationServer.translate("PH_PC")) + ("" if names.is_empty() else ": " + ", ".join(names))


## The conversation slides in over the panel. what: {"client": key} or {"deal": listing, "live": bool}.
func open_chat(what: Dictionary) -> void:
	if chat != null:
		chat.queue_free()
	chat = load("res://scripts/phone/chat_view.gd").new()
	chat.setup(self, what)
	add_child(chat)


func close_chat() -> void:
	if chat == null:
		return
	var c := chat
	chat = null
	c.leave()
	mark_dirty()


## Overridden by the panels that can show a conversation themselves (phone, place page).
func open_deal(l: Dictionary) -> void:
	main.open_panel("phone", {"app": "market", "deal": l})


## A whole computer for sale: the seller's words, never the truth.
func pc_card(l: Dictionary, online: bool) -> Control:
	var t := tap_card(func(): open_deal(l), UI.CARD, 12, 24)
	t.add_to_group("tut:pc_lot")
	var v := UI.vbox(10)
	t.add_child(v)
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(pc_picture(l.pc, 156, l.get("visible", [])))
	var tv := UI.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.clamp_lines(wrap_label(deal_title(l), 22, UI.TEXT, true), 3))
	tv.add_child(Kit.clamp_lines(wrap_label("«%s»" % tr(str(l.get("note", ""))), 18, UI.MUTED), 3))
	tv.add_child(UI.label(UI.money(int(l.price)), 28, UI.MONEY, false, UI.font_bold))
	var sh := UI.hbox(10)
	v.add_child(sh)
	sh.add_child(face(str(l.get("seller", "")), 48))
	var n := UI.label(tr(str(l.get("seller", ""))), 18, UI.MUTED)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(n)
	sh.add_child(UI.button(tr("PH_WRITE_SELLER" if online else "PH_COME_UP"), func(): open_deal(l), UI.CARD2, 72, 20, "message-circle" if online else "eye"))
	return t


## Put your own computer up for sale with your own price, or give it to a reseller at once.
func sell_pc_sheet(pc: Dictionary) -> void:
	var v := new_sheet()
	var worth: int = maxi(5, Game.pc_value(pc))
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(pc_picture(pc, 150))
	var tv := UI.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.section(tr(str(pc.get("name", "PC"))), 28))
	var specs: Array = []
	for cat in ["cpu", "gpu", "ram"]:
		if pc.parts.has(cat):
			specs.append(Data.short_name(str(pc.parts[cat].id)))
	tv.add_child(wrap_label(" · ".join(specs), 19, UI.MUTED))
	if pc.has("ask"):
		v.add_child(state_line({"text": tr("PH_AD_ON").format({"p": UI.money(int(pc.ask))}), "color": UI.GREEN, "icon": "tag"}, 21))
		var n: int = Game.buyers_for(pc).size()
		v.add_child(wrap_label(tr("PH_BUYERS").format({"n": n}) if n > 0 else tr("PH_WAIT_BUYERS"), 19, UI.MUTED))
		if n > 0:
			v.add_child(UI.button(tr("SH_APP_CHATS"), func(): main.open_panel("phone", {"app": "chats"}), UI.GREEN, 92, 25, "message-circle"))
		v.add_child(UI.button(tr("PH_AD_OFF"), func():
			Game.unlist_pc(pc)
			Kit.close_sheet(sheet)
			mark_dirty(), UI.CARD2, 84, 22, "x"))
	else:
		v.add_child(UI.label(tr("PH_PRICE"), 19, UI.MUTED))
		var ask := [int(round(worth * 1.25 / 5.0)) * 5]
		var big := UI.title(UI.money(ask[0]), 46, UI.MONEY)
		big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(big)
		var s := HSlider.new()
		s.min_value = worth * 0.5
		s.max_value = worth * 2.2
		s.step = 5 if worth < 1000 else 10
		s.value = ask[0]
		s.custom_minimum_size.y = 56
		s.value_changed.connect(func(x: float):
			ask[0] = maxi(1, int(x))
			big.text = UI.money(ask[0]))
		v.add_child(s)
		var b := UI.button(tr("PH_AD"), func():
			if Game.list_pc(pc, ask[0]):
				Sfx.play("win")
				main.toast(tr("PH_WAIT_BUYERS"), "good")
			Kit.close_sheet(sheet)
			mark_dirty(), UI.GREEN, 96, 26, "tag")
		b.add_to_group("tut:list_pc")
		v.add_child(b)
		v.add_child(UI.button(tr("PH_RESELLER").format({"p": UI.money(worth)}), func():
			Game.sell_pc(pc)
			Sfx.play("coin")
			main.refresh_world()
			Kit.close_sheet(sheet)
			mark_dirty(), UI.CARD2, 88, 22, "hand-coins"))
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD, 80, 22))


static func fault_name(f: String) -> String:
	var sign: String = Data.FAULT_SIGN.get(f, "")
	if sign != "":
		var key := "SIGN_" + sign.to_upper()
		var t := String(TranslationServer.translate(key))
		if t != key:
			return t
	return String(TranslationServer.translate("BROKEN"))


static func clock(minute: int) -> String:
	var m := posmod(minute, 1440)
	return "%02d:%02d" % [m / 60, m % 60]


static func place_name(id: String) -> String:
	for p in ["PLACE_", "SH_PLACE_"]:
		var k: String = p + id.to_upper()
		var t := TranslationServer.translate(k)
		if String(t) != k:
			return String(t)
	return id.capitalize()


static func order_name(type: String) -> String:
	return String(TranslationServer.translate("SH_ORDER_" + type.to_upper()))


static func order_icon(type: String) -> String:
	return {"build": "hammer", "repair": "wrench", "clean": "wind", "upgrade": "arrow-right", "diagnose": "scan-search", "virus": "bug"}.get(type, "wrench")


static func stars_row(n: int, sz := 26, of := 5) -> HBoxContainer:
	return Kit.stars(n, sz, of, Color(UI.TEXT, 0.16))


## Translated text of a phone message; values of args that are i18n keys are translated too.
static func msg_text(m: Dictionary) -> String:
	var t := String(TranslationServer.translate(str(m.get("text_key", ""))))
	var args: Variant = m.get("args", {})
	if args is Dictionary and not args.is_empty():
		var a := {}
		for k in args:
			var v: Variant = args[k]
			if v is String:
				v = String(TranslationServer.translate(v))
			a[k] = v
		t = t.format(a)
	return t


## What the player knows about a part: {text, color, icon, mark}. An unchecked broken part looks like any other.
static func part_state(inst: Dictionary) -> Dictionary:
	var known: bool = inst.get("k", false)
	var broken: bool = inst.get("b", false)
	var f: String = inst.get("f", "")
	if known and broken:
		return {"text": fault_name(f), "color": UI.DANGER, "icon": "triangle-alert", "mark": "bad"}
	if known:
		return {"text": String(TranslationServer.translate("TESTED_OK")), "color": UI.GREEN, "icon": "circle-check", "mark": "ok"}
	if inst.get("sus", false):
		return {"text": String(TranslationServer.translate("SUSPECT")), "color": UI.WARN, "icon": "circle-help", "mark": "warn"}
	if float(inst.get("d", 0.0)) > 0.3:
		return {"text": String(TranslationServer.translate("DIRTY")), "color": UI.WARN, "icon": "wind", "mark": "dirty"}
	if int(inst.get("c", 100)) >= 99:
		return {"text": String(TranslationServer.translate("SH_NEW")), "color": UI.ACCENT, "icon": "sparkles", "mark": "new"}
	return {"text": String(TranslationServer.translate("SH_UNCHECKED")), "color": UI.MUTED, "icon": "circle-help", "mark": ""}


## Small icon + word, for one status line.
static func state_line(st: Dictionary, sz := 17) -> HBoxContainer:
	var h := UI.hbox(6)
	h.add_child(UI.icon(str(st.icon), st.color, sz + 3))
	var l := UI.label(str(st.text), sz, st.color, false, UI.font_bold)
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 0
	h.add_child(l)
	return h


static func cond_row(c: int, sz := 18) -> HBoxContainer:
	var h := UI.hbox(10)
	var bar := UI.bar(c / 100.0, UI.cond_color(c), 12)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	h.add_child(UI.label("%d%%" % c, sz, UI.cond_color(c), false, UI.font_bold))
	return h


## One part in a list: picture, name, state; `right` is an optional trailing control. Tapping calls `cb`.
static func part_row(inst: Dictionary, right: Control, cb: Callable) -> Control:
	var t := tap_card(cb, UI.CARD, 10, 20)
	var h := UI.hbox(12)
	t.add_child(h)
	h.add_child(UI.thumb(str(inst.id), 100))
	var v := UI.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var n := wrap_label(Data.short_name(str(inst.id)), 19, UI.TEXT, true)
	v.add_child(Kit.clamp_lines(n, 2))
	v.add_child(state_line(part_state(inst)))
	if right:
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(right)
	return t


## Value of an inventory part when sold on the spot (what quick_sell() pays).
static func sell_price(inst: Dictionary) -> int:
	return Game.quick_sell_price(inst)


## True while the part belongs to a client whose computer is still here.
static func is_clients(inst: Dictionary) -> bool:
	var owner_uid := int(inst.get("cl", -1))
	return owner_uid >= 0 and not Game.find_pc(owner_uid).is_empty()


## Flags that mean "everything is screwed in and plugged": used when no 3D install flow is available.
static func done_flags(cat: String) -> Dictionary:
	return {
		"case": {"panel": true}, "mb": {"screws": true}, "cpu": {"ok": true},
		"cool": {"film": false, "fan": true, "order": true, "paste": true}, "ram": {"dual": true},
		"gpu": {"screw": true, "power": true}, "sto": {"cable": true},
		"psu": {"atx": true, "eps": true, "fan_down": true},
	}.get(cat, {})


# ---------------------------------------------------------------- part sheet and part picker

## Details of one part with its actions. `pc` non-empty means the part is installed in that computer.
func show_part(inst: Dictionary, pc: Dictionary = {}) -> void:
	var v := new_sheet()
	var cat: String = Game.part(inst).get("cat", "case")
	var head := UI.hbox(14)
	head.add_child(UI.thumb(str(inst.id), 150))
	var hv := UI.vbox(2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	hv.add_child(UI.label(UI.cat_name(cat), 18, UI.MUTED, false, UI.font_bold))
	hv.add_child(Kit.section(Data.short_name(str(inst.id)), 26))
	var sp: String = Data.spec(str(inst.id))
	if sp != "":
		hv.add_child(wrap_label(sp, 18, UI.MUTED))
	v.add_child(head)
	var card := UI.card(UI.CARD, 14, 20)
	var cv := UI.vbox(8)
	card.add_child(cv)
	cv.add_child(UI.label(tr("COND"), 18, UI.MUTED, false, UI.font_bold))
	cv.add_child(cond_row(int(inst.get("c", 100))))
	cv.add_child(state_line(part_state(inst), 19))
	if (cat == "gpu" or cat == "psu") and (inst.get("seen", false) or inst.get("k", false)) and int(inst.get("s", -1)) >= 0:
		cv.add_child(UI.seal_badge(inst))
	v.add_child(card)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	var add := func(b: Button, group: String) -> void:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(300, 88)
		if group != "":
			b.add_to_group("tut:" + group)
		grid.add_child(b)
	# one lime button: the step that moves this part forward
	var broken_known: bool = inst.get("k", false) and inst.get("b", false)
	var can_repair := not (Data.REPAIR_METHODS.get(cat, []) as Array).is_empty()
	var installable := false
	var bench := Game.bench()
	if pc.is_empty() and not bench.is_empty():
		installable = not (bench.parts as Dictionary).has(cat) and Game.fit_error(bench, inst) == ""
	add.call(UI.button(tr("SH_INSPECT"), func(): _inspect(inst, pc), UI.GREEN if not broken_known and not installable else UI.CARD2, 88, 22, "eye"), "inspect")
	if can_repair:
		add.call(UI.button(tr("SH_REPAIR"), func(): _repair(inst), UI.GREEN if broken_known else UI.CARD2, 88, 22, "microscope"), "repair")
	add.call(UI.button(tr("SH_TEST_PART"), func(): _test_part(inst, pc), UI.CARD2, 88, 22, "activity"), "testpart")
	if not pc.is_empty():
		add.call(UI.button(tr("SH_REMOVE"), func(): _remove(pc, cat), UI.CARD2, 88, 22, "package-open"), "remove")
		add.call(UI.button(tr("SH_REPLACE"), func(): _replace(pc, cat), UI.CARD2, 88, 22, "refresh-cw"), "replace")
		if cat == "sto":
			add.call(UI.button(tr("SH_A_OS"), func():
				Kit.close_sheet(sheet)
				main.start_flow("os", pc), UI.CARD2, 88, 22, "monitor"), "os")
		elif cat == "cool":
			add.call(UI.button(tr("SH_REPASTE"), func():
				Kit.close_sheet(sheet)
				main.start_flow("repaste", pc), UI.CARD2, 88, 22, "pipette"), "repaste")
	else:
		if installable:
			add.call(UI.button(tr("SH_INSTALL"), func(): _install(bench, inst, cat), UI.GREEN, 88, 22, "check"), "install")
		if is_clients(inst):
			v.add_child(state_line({"text": tr("SH_CLIENT_PART"), "color": UI.WARN, "icon": "handshake"}, 18))
		else:
			if cat == "gpu" and Game.tools.has("hotair"):
				add.call(UI.button(tr("SH_SALVAGE"), func(): _ask_salvage(inst), UI.CARD2, 88, 20, "cpu"), "")
			add.call(UI.button(tr("SH_SELL").format({"p": UI.money(sell_price(inst))}), func(): _ask_sell(inst), UI.CARD2, 88, 20, "hand-coins"), "")
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD, 80, 22))


func _inspect(inst: Dictionary, pc: Dictionary) -> void:
	var r: Dictionary = Game.inspect(inst)
	inst["seen"] = true
	var f: String = str(r.get("fault", ""))
	var cat: String = Game.part(inst).get("cat", "case")
	Sfx.play("pop")
	Kit.close_sheet(sheet)
	mark_dirty()
	if main:
		main.refresh_world()
		var text: String = fault_name(f) if f != "" else tr("SH_INSPECT_CLEAN")
		if (cat == "gpu" or cat == "psu") and int(inst.get("s", -1)) >= 0:
			text += "\n" + (tr("SEAL_OK") if int(inst.get("s", -1)) == 1 else tr("SEAL_BROKEN"))
		main.dialog(Data.short_name(str(inst.id)), text, [[tr("OK"), func(): show_part(inst, pc), UI.GREEN]],
			true, "triangle-alert" if f != "" else "scan-eye")


func _repair(inst: Dictionary) -> void:
	Kit.close_sheet(sheet)
	if main:
		main.repair(inst)


func _test_part(inst: Dictionary, pc: Dictionary) -> void:
	var r: Dictionary = Game.test_part(inst)     # the game says what came out of it
	if not r.get("done", false):
		return
	Kit.close_sheet(sheet)
	mark_dirty()
	if main:
		main.refresh_world()
	show_part(inst, pc)


func _was_in(inst: Dictionary, pc: Dictionary) -> bool:
	return int(inst.get("cl", -1)) == int(pc.get("uid", -2))


## Best candidate first: fits, not known to be broken, not the one just taken out, then new.
func _pick_rank(inst: Dictionary, pc: Dictionary) -> int:
	var r := 0
	if Game.fit_error(pc, inst) == "":
		r += 16
	if not (inst.get("k", false) and inst.get("b", false)):
		r += 8
	if not _was_in(inst, pc):
		r += 4
	if int(inst.get("c", 100)) >= 99:
		r += 2
	return r


func _remove(pc: Dictionary, cat: String) -> void:
	Kit.close_sheet(sheet)
	_take_out(pc, cat, false)


func _replace(pc: Dictionary, cat: String) -> void:
	Kit.close_sheet(sheet)
	_take_out(pc, cat, true)


func _take_out(pc: Dictionary, cat: String, then_pick: bool) -> void:
	var err: String = Game.uninstall_error(pc, cat)
	if err != "":
		if main:
			main.toast(tr(err), "warn")
		Sfx.play("bad")
		return
	if main:
		var panel := self
		main.start_flow("remove", pc, {}, cat, func(ok: bool):
			if ok and then_pick and is_instance_valid(panel):
				panel.show_picker(pc, cat))
	mark_dirty()


func _ask_salvage(inst: Dictionary) -> void:
	if not main:
		return
	main.dialog(tr("SH_SALVAGE_Q"), Data.short_name(str(inst.id)), [[tr("SH_SALVAGE"), func():
		Kit.close_sheet(sheet)
		if Game.salvage_chip(inst):
			Sfx.play("snap")
		mark_dirty(), UI.GREEN], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "cpu")


func _ask_sell(inst: Dictionary) -> void:
	if not main:
		return
	var fast := sell_price(inst)
	var worth: int = maxi(2, Game.value(inst))
	var v := new_sheet()
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(UI.thumb(str(inst.id), 130))
	var name_l := wrap_label(Data.short_name(str(inst.id)), 26, UI.TEXT, true)
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(name_l)
	var ask := [worth]
	var big := UI.title(UI.money(worth), 46, UI.MONEY)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(big)
	var hint := wrap_label("", 20, UI.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var show_hint := func():
		var k := 1.7 - float(ask[0]) / worth      # the odds end_day() uses
		hint.text = tr("PT_CHANCE_HI" if k >= 0.75 else ("PT_CHANCE_MID" if k >= 0.35 else "PT_CHANCE_LOW"))
		hint.add_theme_color_override("font_color", UI.GREEN if k >= 0.75 else (UI.WARN if k >= 0.35 else UI.DANGER))
	var s := HSlider.new()
	s.min_value = maxf(1.0, worth * 0.6)
	s.max_value = maxf(3.0, worth * 1.8)
	s.step = 1 if worth < 200 else 5
	s.value = worth
	s.custom_minimum_size.y = 56
	s.value_changed.connect(func(x: float):
		ask[0] = maxi(1, int(x))
		big.text = UI.money(ask[0])
		show_hint.call())
	v.add_child(s)
	v.add_child(hint)
	show_hint.call()
	v.add_child(UI.button(tr("PH_AD"), func():
		if Game.list_for_sale(inst, ask[0]):
			Sfx.play("snap")
		Kit.close_sheet(sheet)
		mark_dirty(), UI.GREEN, 92, 25, "tag"))
	var b := UI.button(tr("PT_FAST_SELL").format({"p": UI.money(fast)}), func():
		Kit.close_sheet(sheet)
		Game.quick_sell(inst)
		Sfx.play("coin")
		mark_dirty(), UI.CARD2, 88, 22, "hand-coins")
	b.add_to_group("tut:sell_fast")
	v.add_child(b)
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD, 80, 22))


func _install(pc: Dictionary, inst: Dictionary, cat: String) -> void:
	Kit.close_sheet(sheet)
	var err: String = Game.fit_error(pc, inst)
	if err != "":
		if main:
			main.toast(tr(err), "bad")
		return
	if main:
		main.start_flow("install", pc, inst, cat)
	mark_dirty()


## Parts from storage that could go into the slot `cat` of `pc`.
func show_picker(pc: Dictionary, cat: String) -> void:
	var v := new_sheet()
	v.add_child(Kit.section(tr("SH_PICK").format({"c": UI.cat_name(cat)}), 26))
	var list: Array = []
	for i in Game.inventory:
		if str(Game.part(i).get("cat", "")) == cat:
			list.append(i)
	list.sort_custom(func(a, b): return _pick_rank(a, pc) > _pick_rank(b, pc))
	if list.is_empty():
		v.add_child(Kit.empty_state(UI.CAT_ICONS[cat], UI.MUTED, tr("SH_PICK_EMPTY"), tr("SH_PICK_EMPTY_D")))
	else:
		var sc := UI.scroll()
		sc.scroll_deadzone = 24
		sc.custom_minimum_size.y = minf(560.0, list.size() * 134.0 + 8.0)
		sc.size_flags_vertical = Control.SIZE_FILL
		var lv := UI.vbox(10)
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(lv)
		v.add_child(sc)
		var recommended := false
		for i in list:
			var inst: Dictionary = i
			var err: String = Game.fit_error(pc, inst)
			var right: Control
			var known_dud: bool = inst.get("k", false) and inst.get("b", false)
			if err == "":
				var best := not recommended and not known_dud
				right = UI.button(tr("SH_INSTALL"), func(): _install(pc, inst, cat), UI.GREEN if best else UI.CARD2, 80, 20)
				right.custom_minimum_size = Vector2(150, 80)
				if best:
					recommended = true
					right.add_to_group("tut:install")
			else:
				var e := wrap_label(tr(err), 17, UI.DANGER, true)
				e.custom_minimum_size.x = 170
				e.size_flags_horizontal = Control.SIZE_SHRINK_END
				right = e
			var row := part_row(inst, right, func(): show_part(inst, {}))
			if _was_in(inst, pc):
				var note := UI.hbox(6)
				note.add_child(UI.icon("package-open", UI.WARN, 20))
				note.add_child(UI.label(tr("SH_FROM_THIS_PC"), 17, UI.WARN, false, UI.font_bold))
				(row.get_child(0).get_child(1) as VBoxContainer).add_child(note)
			lv.add_child(row)
	var shop := UI.button(tr("SH_BUY_IN_SHOP"), func():
		Kit.close_sheet(sheet)
		if main:
			main.open_panel("phone", {"app": "shop", "cat": cat}), UI.GREEN if list.is_empty() else UI.CARD2, 88, 22, "shopping-cart")
	shop.add_to_group("tut:toshop")
	v.add_child(shop)
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD, 80, 22))


# ---------------------------------------------------------------- shops and second-hand offers

## "" when the part fits the computer on the bench (or there is none), else an ERR_* key.
func _fit_on_bench(id: String) -> String:
	var pc := Game.bench()
	var cat := str(Data.parts[id].cat)
	if pc.is_empty() or not (pc.parts as Dictionary).has("mb") and cat != "mb":
		return ""
	var probe := pc.duplicate()
	probe.parts = (pc.parts as Dictionary).duplicate()
	probe.parts.erase(cat)
	return Game.fit_error(probe, {"id": id, "u": -1, "c": 100, "d": 0.0, "b": false, "k": false, "f": ""})


## One second-hand offer: picture, condition, seller, a known fault if any, buy and haggle.
func listing_card(l: Dictionary, online: bool) -> Control:
	if l.has("pc"):
		return pc_card(l, online)
	var card := UI.card(UI.CARD, 12, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(12)
	v.add_child(h)
	h.add_child(UI.thumb(str(l.id), 116))
	var tv := UI.vbox(3)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.clamp_lines(wrap_label(Data.short_name(str(l.id)), 21, UI.TEXT, true), 2))
	tv.add_child(cond_row(int(l.get("c", 100))))
	var who_line := tr(str(l.get("seller", "")))
	if str(l.get("note", "")) != "":
		who_line += ": " + tr(str(l.note))
	tv.add_child(wrap_label(who_line, 17, UI.MUTED))
	if l.get("known", false) and str(l.get("f", "")) != "":
		v.add_child(state_line({"text": fault_name(str(l.f)), "color": UI.DANGER, "icon": "triangle-alert"}, 18))
	if _fit_on_bench(str(l.id)) != "":
		v.add_child(state_line({"text": tr("SH_NOT_FIT"), "color": UI.DANGER, "icon": "ban"}, 17))
	var bh := UI.hbox(10)
	v.add_child(bh)
	var buy := UI.button(tr("SH_BUY_FOR").format({"p": UI.money(int(l.price))}), func(): _buy_used(l), UI.GREEN, 84, 23)
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(buy)
	var hg := UI.button(tr("SH_HAGGLE"), func(): open_deal(l), UI.CARD2, 84, 22, "message-circle")
	hg.custom_minimum_size.x = 200
	hg.add_to_group("tut:haggle")
	bh.add_child(hg)
	if not online and not l.get("checked", false):
		v.add_child(UI.button(tr("SH_CHECK_LISTING"), func():
			Game.check_listing(l)
			Sfx.play("pop")
			mark_dirty(), UI.CARD2, 80, 22, "scan-search"))
	return card


func _buy_used(l: Dictionary) -> void:
	if Game.buy_listing(l):
		Sfx.play("coin")
		mark_dirty()
	else:
		Sfx.play("bad")
