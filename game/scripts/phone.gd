extends BasePanel
## The smartphone: messenger with the clients' orders, the parts shop "Byte" (delivery tomorrow or today for a
## fee), the second-hand market with haggling, and the bank with the debt and the reviews.
## arg: {"app": "chats"|"shop"|"market"|"bank", "thread": client, "cat": part category}.

const APPS := ["chats", "video", "shop", "market", "bank"]
const APP_TABS := [["SH_APP_CHATS", "message-circle"], ["SH_APP_VIDEO", "play"], ["SH_APP_SHOP", "shopping-cart"], ["SH_APP_MARKET", "tag"], ["SH_APP_BANK", "landmark"]]

const VideoView := preload("res://scripts/phone/video_view.gd")

var app := "chats"
var shop_cat := ""
## filter chip of a shop category: "" all, "used" second-hand, else a brand
var brand := ""
## market filter: "" all, "pc" whole computers, "part" parts
var ads := ""
## messenger folder: "" all, "orders", "buyers", "sellers"
var folder := ""
## video shelf: "" all, "build", "care", "fix", "solder"
var shelf := ""


func _ready() -> void:
	if arg is Dictionary:
		app = str(arg.get("app", "chats"))
		shop_cat = str(arg.get("cat", ""))
	super()
	if arg is Dictionary:
		if str(arg.get("thread", "")) != "":
			open_chat({"client": str(arg.thread)})
		elif arg.has("deal"):
			open_chat({"deal": arg.deal})
		elif arg.has("video"):
			open_video(Lessons.find(str(arg.video)))


func title() -> String:
	if app == "shop":
		return "SH_SHOPCAT_" + shop_cat.to_upper() if shop_cat != "" else "SH_SHOP_NAME"
	return "SH_PHONE"


func subtitle() -> String:
	if app == "shop":
		return tr("SH_SHOP_NAME") if shop_cat != "" else tr("SH_SHOP_PICK")
	return tr(str(APP_TABS[maxi(0, APPS.find(app))][0]))


func watch() -> Array:
	return [Game.messages_changed, Game.orders_changed, Game.market_changed, Game.inventory_changed, Game.changed]


func handle_back() -> bool:
	if super():
		return true
	if chat != null:
		if not chat.back():
			close_chat()
		return true
	if app == "shop" and shop_cat != "":
		_open_cat("")
		return true
	return false


func open_deal(l: Dictionary) -> void:
	open_chat({"deal": l})


func open_video(l: Dictionary) -> void:
	if chat != null:
		chat.queue_free()
	chat = load("res://scripts/phone/video_view.gd").new()
	chat.setup(self, l)
	add_child(chat)


func build() -> void:
	if chat != null:
		chat.refresh()
		if chat.covers():
			return
	if app == "shop" and shop_cat != "":
		_build_category()
		return
	var row := tabs(APP_TABS, APPS.find(app), func(i):
		app = APPS[i]
		scroller.scroll_vertical = 0
		mark_dirty())
	for i in row.get_child_count():
		row.get_child(i).add_to_group("tut:app:" + str(APPS[i]))
	top.add_child(row)
	match app:
		"video":
			_build_videos()
		"chats":
			_build_chats()
		"shop":
			_build_shop()
		"market":
			_build_market()
		"bank":
			_build_bank()


# ---------------------------------------------------------------- messenger

## The open order of this client, if any.
func _order_for(client: String) -> Dictionary:
	for o in Game.orders:
		if str(o.get("client", "")) == client and str(o.get("stage", "")) != "done":
			return o
	return {}


## The video app: the Book, shelves and big previews; what comes next stands first.
func _build_videos() -> void:
	var bk := tap_card(func(): VideoView.open_book(main), UI.CARD, 14, 22)
	bk.add_to_group("tut:book")
	var bh := UI.hbox(16)
	bk.add_child(bh)
	bh.add_child(disc("book-open", UI.ACCENT, 76))
	var bv := UI.vbox(2)
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_child(bv)
	bv.add_child(wrap_label(tr("LS_BOOK"), 24, UI.TEXT, true))
	bv.add_child(wrap_label(tr("LS_BOOK_D"), 18, UI.MUTED))
	bh.add_child(UI.icon("chevron-right", UI.MUTED, 32))
	body.add_child(bk)
	var sc := UI.hscroll()
	sc.custom_minimum_size.y = 72
	var h := UI.hbox(10)
	sc.add_child(h)
	for g in [["", "LS_ALL"], ["build", "LS_G_BUILD"], ["care", "LS_G_CARE"], ["fix", "LS_G_FIX"], ["solder", "LS_G_SOLDER"]]:
		var id := str(g[0])
		h.add_child(UI.button(tr(str(g[1])), func():
			shelf = id
			mark_dirty(), UI.ACCENT if shelf == id else UI.CARD, 64, 21))
	body.add_child(sc)
	var list: Array = Lessons.LIST.filter(func(l): return shelf == "" or l.g == shelf)
	# new and open ones first, then the learned, then those for later levels
	var rank := func(l): return 2 if not Lessons.open(l) else (1 if Lessons.stars(str(l.id)) > 0 else 0)
	for r in 3:
		for l in list:
			if rank.call(l) == r:
				body.add_child(_video_card(l))


func _video_card(l: Dictionary) -> Control:
	var t := tap_card(func(): open_video(l), Color(0, 0, 0, 0), 0, 0)
	t.add_to_group("tut:video:" + str(l.id))
	var v := UI.vbox(10)
	t.add_child(v)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.box(UI.CARD, 24, 0))
	box.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	box.custom_minimum_size.y = 330
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(box)
	var th := VideoView.Thumb.new()
	th.lesson = l
	box.add_child(th)
	var over := Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(over)
	var n := int(l.len)
	var tm := UI.badge("%d:%02d" % [n / 60, n % 60], Color.WHITE, 18)
	tm.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0.78), 8, 6))
	over.add_child(tm)
	over.resized.connect(func(): tm.position = over.size - tm.get_combined_minimum_size() - Vector2(14, 16))
	var st := Lessons.stars(str(l.id))
	if st > 0 or not Lessons.open(l):
		var b: PanelContainer = UI.badge(tr("LS_LEARNED") if st > 0 else tr("LS_LEVEL").format({"n": Lessons.level(l)}), Color.WHITE, 18, "check" if st > 0 else "lock")
		b.add_theme_stylebox_override("panel", UI.box(Color("2f8f46") if st > 0 else Color(0, 0, 0, 0.72), 10, 8))
		b.position = Vector2(12, 12)
		over.add_child(b)
	if Lessons.seen(str(l.id)):
		over.draw.connect(func(): over.draw_rect(Rect2(0, over.size.y - 6, over.size.x, 6), Color("ff4d4d")))
	var h := UI.hbox(14)
	v.add_child(h)
	var a := Tg.avatar(str(l.host), 66)
	a.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(a)
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(wrap_label(Lessons.title(l), 23, UI.TEXT, true))
	tv.add_child(wrap_label("%s  ·  %s" % [who(str(l.host)), VideoView.views(l)], 18, UI.MUTED))
	if st > 0:
		tv.add_child(Kit.stars(st, 24, 3, Color(1, 1, 1, 0.15)))
	return t


## Chat list: search, folders, and a row per person with the last message.
func _build_chats() -> void:
	var rows: Array = []
	for n in Game.threads:
		var id := str(n)
		var msgs: Array = Game.threads[n]
		if msgs.is_empty():
			continue
		var kind := "buyers" if Data.BUYERS.has(id) else "orders"
		rows.append({"who": id, "kind": kind, "m": msgs[-1], "unread": main.unread(id), "offer": str(_order_for(id).get("stage", "")) == "offer",
			"open": func(): _open_thread(id)})
	for l in Game.used + Game.bought_talks:
		var talk: Array = (l.get("mem", {}) as Dictionary).get("chat", [])
		if talk.any(func(m): return str(m.from) == "me"):
			var lot: Dictionary = l
			rows.append({"who": str(l.get("seller", "")), "kind": "sellers", "m": talk[-1], "unread": 0, "offer": false,
				"open": func(): open_deal(lot), "about": deal_title(l)})
	rows.sort_custom(func(a, b): return int(a.m.get("day", 0)) * 1440 + int(a.m.get("minute", 0)) > int(b.m.get("day", 0)) * 1440 + int(b.m.get("minute", 0)))
	if rows.is_empty():
		empty_note("SH_NO_CHATS", "message-circle", "SH_NO_CHATS_D")
		body.add_child(UI.button(tr("SH_WAIT_HOUR"), func():
			Game.add_time(60)
			Sfx.play("pop"), UI.GREEN, 88, 24, "clock"))
		return
	# edge to edge, like a real messenger
	var wide := MarginContainer.new()
	wide.add_theme_constant_override("margin_left", -M)
	wide.add_theme_constant_override("margin_right", -M)
	body.add_child(wide)
	var app_box := PanelContainer.new()
	app_box.add_theme_stylebox_override("panel", UI.box(Tg.BAR, 0, 0))
	wide.add_child(app_box)
	var col := UI.vbox(0)
	app_box.add_child(col)
	var sm := MarginContainer.new()
	for k in ["margin_left", "margin_right"]:
		sm.add_theme_constant_override(k, 16)
	sm.add_theme_constant_override("margin_top", 14)
	sm.add_theme_constant_override("margin_bottom", 6)
	col.add_child(sm)
	var find := LineEdit.new()
	find.placeholder_text = tr("TG_SEARCH")
	find.custom_minimum_size.y = 64
	find.context_menu_enabled = false
	find.right_icon = Icons.tex("search", 28)
	find.add_theme_font_size_override("font_size", 22)
	find.add_theme_color_override("font_color", Tg.TEXT)
	find.add_theme_color_override("font_placeholder_color", Tg.MUTED)
	for k in ["normal", "focus"]:
		var fb := UI.box(Tg.FIELD, 32, 0)
		fb.content_margin_left = 26
		fb.content_margin_right = 22
		find.add_theme_stylebox_override(k, fb)
	sm.add_child(find)
	col.add_child(_folders(rows))
	var none := UI.label(tr("TG_NOTHING"), 21, Tg.MUTED)
	none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	none.custom_minimum_size.y = 120
	none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	none.visible = false
	var shown: Array = []
	for r in rows:
		if folder == "" or r.kind == folder:
			var c := _chat_row(r)
			col.add_child(c)
			shown.append([c, (who(r.who) + " " + Tg.preview(r.m)).to_lower()])
	col.add_child(none)
	none.visible = shown.is_empty()
	find.text_changed.connect(func(q: String):
		var any := false
		for s in shown:
			(s[0] as Control).visible = q.strip_edges() == "" or str(s[1]).contains(q.strip_edges().to_lower())
			any = any or (s[0] as Control).visible
		none.visible = not any)


func _folders(rows: Array) -> Control:
	var sc := UI.hscroll()
	sc.custom_minimum_size.y = 66
	var h := UI.hbox(0)
	sc.add_child(h)
	for f in [["", "SH_ALL"], ["orders", "TG_F_ORDERS"], ["buyers", "TG_F_BUYERS"], ["sellers", "TG_F_SELLERS"]]:
		var id := str(f[0])
		var on := folder == id
		var n := 0
		for r in rows:
			if (id == "" or r.kind == id) and (r.offer or int(r.unread) > 0):
				n += 1
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr(str(f[1])) + ("  %d" % n if n > 0 else "")
		b.add_theme_font_override("font", UI.font_bold)
		b.add_theme_font_size_override("font_size", 21)
		var sb := UI.box(Color(0, 0, 0, 0), 0, 0)
		sb.border_color = Tg.LINK
		sb.border_width_bottom = 5 if on else 0
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		for k in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(k, sb)
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Tg.LINK if on else Tg.MUTED)
		b.custom_minimum_size.y = 64
		b.pressed.connect(func():
			Sfx.play("click")
			folder = id
			mark_dirty())
		b.add_to_group("tut:folder_" + (id if id != "" else "all"))
		h.add_child(b)
	return sc


func _chat_row(r: Dictionary) -> Control:
	var t := tap_card(r.open, Tg.BAR, 0, 0)
	t.add_to_group("tut:chat:" + str(r.who))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 18)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(m)
	var h := UI.hbox(16)
	h.custom_minimum_size.y = 108
	m.add_child(h)
	h.add_child(Tg.avatar(str(r.who), 84, true))
	var v := UI.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var l1 := UI.hbox(8)
	v.add_child(l1)
	var name := UI.label(who(str(r.who)), 24, Tg.TEXT, false, UI.font_bold)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l1.add_child(name)
	var mine := str(r.m.get("from", "")) == "me"
	if mine:
		var ck := Control.new()
		ck.custom_minimum_size = Vector2(28, 20)
		ck.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ck.draw.connect(func():
			ck.draw_polyline(PackedVector2Array([Vector2(1, 10), Vector2(6, 15.5), Vector2(17, 3)]), Tg.LINK, 2.2, true)
			ck.draw_polyline(PackedVector2Array([Vector2(13, 14), Vector2(14.5, 15.5), Vector2(25.5, 3)]), Tg.LINK, 2.2, true))
		l1.add_child(ck)
	var day := int(r.m.get("day", 0))
	l1.add_child(UI.label(clock(int(r.m.get("minute", 0))) if day == Game.day else Tg.day_name(day), 18, Tg.MUTED))
	var l2 := UI.hbox(8)
	v.add_child(l2)
	if mine:
		l2.add_child(UI.label(tr("TG_YOU").strip_edges(), 21, Tg.LINK))
	var st := str(r.m.get("kind", "")) == "sticker"
	if st:
		var e := TextureRect.new()
		e.texture = Tg.emoji(str(r.m.get("st", "1f600")))
		e.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		e.custom_minimum_size = Vector2(26, 26)
		e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l2.add_child(e)
	var last := UI.label(Tg.preview(r.m), 21, Tg.LINK if st or str(r.m.get("kind", "")) == "voice" else Tg.MUTED)
	last.clip_text = true
	last.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	last.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l2.add_child(last)
	if r.offer:
		l2.add_child(UI.badge(tr("SH_NEW_ORDER"), Tg.GOOD, 17))
	if int(r.unread) > 0:
		l2.add_child(UI.badge(str(int(r.unread)), Tg.ACC, 18))
	# thin line between the rows, from the text to the edge
	t.draw.connect(func(): t.draw_rect(Rect2(116, t.size.y - 1.5, t.size.x, 1.5), Tg.LINE))
	return t


func _open_thread(client: String) -> void:
	open_chat({"client": client})


func _accept(o: Dictionary) -> void:
	if not Game.accept(o):
		Sfx.play("bad")
		return
	Sfx.play("win")
	Sfx.vibrate(30)
	mark_dirty()


func _decline(o: Dictionary) -> void:
	main.dialog(tr("SH_DECLINE_Q"), "", [[tr("SH_DECLINE"), func():
		Game.decline(o)
		close_chat()
		mark_dirty(), UI.DANGER], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "x")


func _pickup(o: Dictionary) -> void:
	if Game.pickup(o).is_empty():
		return
	Sfx.play("whoosh")
	main.toast(tr("SH_PICKED_UP"), "good")
	main.refresh_world()
	mark_dirty()


func _to_bench(o: Dictionary) -> void:
	var pc: Dictionary = Game.find_pc(int(o.get("pc", -1)))
	if not pc.is_empty():
		Game.put_on_bench(pc)
		main.refresh_world()
	main.open_panel("bench")


# ---------------------------------------------------------------- shop

func _price(id: String) -> int:
	return Game.new_price(id)


func _express_price(id: String) -> int:
	return Game.new_price(id) + Game.express_fee(id)


func _open_cat(cat: String) -> void:
	shop_cat = cat
	brand = ""
	scroller.scroll_vertical = 0
	mark_dirty()


## A good-looking part of the category, for its tile in the shop.
func _rep_id(cat: String) -> String:
	var ids: Array = Data.shop_ids(cat).filter(func(i): return PartModels.thumb(str(i)) != "")
	if ids.is_empty():
		return ""
	ids.sort_custom(func(a, b): return _price(str(a)) < _price(str(b)))
	return str(ids[int((ids.size() - 1) * 0.7)])


func _build_shop() -> void:
	if not Game.deliveries.is_empty():
		body.add_child(_deliveries_card())
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	for c in Data.CATS:
		var cat := str(c)
		var t := tap_card(func(): _open_cat(cat), UI.CARD, 10, 22)
		t.custom_minimum_size = Vector2(0, 172)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_to_group("tut:shopcat:" + cat)
		var v := UI.vbox(4)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		v.add_child(part_picture(_rep_id(cat), cat, 110))
		var l := wrap_label(tr("SH_SHOPCAT_" + cat.to_upper()), 20, UI.TEXT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		g.add_child(t)
	body.add_child(g)


## True when the computer on the bench misses a part of this kind or has a broken one.
func _bench_needs(cat: String) -> bool:
	var pc := Game.bench()
	if pc.is_empty():
		return false
	if not (pc.parts as Dictionary).has(cat):
		return true
	var inst: Dictionary = pc.parts[cat]
	return inst.get("k", false) and inst.get("b", false)


## The product shown big: the cheapest one that solves the bench's problem, else the newest.
func _featured(list: Array) -> Dictionary:
	if _bench_needs(shop_cat):
		var best := ""
		for i in list:
			if _fit_on_bench(str(i)) == "" and (best == "" or _price(str(i)) < _price(best)):
				best = str(i)
		if best != "":
			return {"id": best, "label": "SH_FEATURED_FITS"}
	var newest := str(list[0])
	for i in list:
		var a := int((Data.parts[i] as Dictionary).get("year", 0))
		var b := int((Data.parts[newest] as Dictionary).get("year", 0))
		if a > b or (a == b and _price(str(i)) > _price(newest)):
			newest = str(i)
	return {"id": newest, "label": "SH_FEATURED_NEW"}


func _build_category() -> void:
	var ids: Array = Data.shop_ids(shop_cat)
	var brands: Array = []
	for i in ids:
		var b := str((Data.parts[i] as Dictionary).get("brand", ""))
		if b != "" and not brands.has(b):
			brands.append(b)
	brands.sort()
	var items: Array = [["", tr("SH_ALL")]]
	for b in brands:
		items.append([b, b])
	items.append(["used", tr("SH_USED")])
	top.add_child(chips(items, brand, func(id: String):
		brand = id
		scroller.scroll_vertical = 0
		mark_dirty()))
	if brand == "used":
		_build_used()
		return
	var list: Array = ids.filter(func(i): return brand == "" or str((Data.parts[i] as Dictionary).get("brand", "")) == brand)
	if list.is_empty():
		empty_note("SH_PICK_EMPTY", "package-open")
		return
	var star := _featured(list)
	body.add_child(_featured_card(str(star.id), str(star.label)))
	list.erase(star.id)
	list.sort_custom(func(a, b):
		var fa := _fit_on_bench(str(a)) == ""
		var fb := _fit_on_bench(str(b)) == ""
		return fa if fa != fb else _price(str(a)) < _price(str(b)))
	var first := _fit_on_bench(str(star.id)) != ""
	for i in list:
		var row := _product_row(str(i))
		if first and _fit_on_bench(str(i)) == "":
			row.add_to_group("tut:product")
			first = false
		body.add_child(row)


func _featured_card(id: String, label_key: String) -> Control:
	var t := tap_card(func(): _product(id), UI.CARD2, 18, 26)
	var h := UI.hbox(6)
	t.add_child(h)
	var v := UI.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(tr(label_key), 18, UI.MUTED, true))
	v.add_child(Kit.clamp_lines(wrap_label(Data.short_name(id), 32, UI.TEXT, true), 3))
	v.add_child(Kit.clamp_lines(wrap_label(Data.spec(id), 18, UI.MUTED), 3))
	if _fit_on_bench(id) != "":
		v.add_child(state_line({"text": tr("SH_NOT_FIT"), "color": UI.DANGER, "icon": "ban"}, 17))
	var price := price_button(_price(id), func(): _product(id), 170)
	price.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(price)
	var pic := part_picture(id, shop_cat, 280)
	pic.custom_minimum_size = Vector2(300, 280)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pic)
	if _fit_on_bench(id) == "":
		t.add_to_group("tut:product")
	return t


func _product_row(id: String) -> Control:
	var t := tap_card(func(): _product(id), UI.CARD, 12, 22)
	var h := UI.hbox(12)
	t.add_child(h)
	var pic := part_picture(id, shop_cat, 104)
	pic.custom_minimum_size = Vector2(120, 104)
	h.add_child(pic)
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(Kit.clamp_lines(wrap_label(Data.short_name(id), 20, UI.TEXT, true), 2))
	v.add_child(Kit.clamp_lines(wrap_label(Data.spec(id), 17, UI.MUTED), 2))
	if _fit_on_bench(id) != "":
		v.add_child(state_line({"text": tr("SH_NOT_FIT"), "color": UI.DANGER, "icon": "ban"}, 17))
	h.add_child(price_button(_price(id), func(): _product(id), 132))
	return t


func _build_used() -> void:
	var list: Array = Game.used.filter(func(l): return str((Data.parts.get(str(l.get("id", "")), {}) as Dictionary).get("cat", "")) == shop_cat)
	if list.is_empty():
		empty_note("SH_MARKET_EMPTY", "tag", "SH_MARKET_EMPTY_D")
		return
	for l in list:
		body.add_child(listing_card(l, true))


func _deliveries_card() -> Control:
	var card := UI.card(UI.CARD, 14, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(10)
	h.add_child(UI.icon("truck", UI.WARN, 34))
	h.add_child(wrap_label(tr("SH_ON_WAY"), 21, UI.TEXT, true))
	v.add_child(h)
	for d in Game.deliveries:
		var id := str(d.get("id", ""))
		var row := UI.hbox(10)
		row.add_child(UI.thumb(id, 64))
		var line := wrap_label("%s · %s" % [Data.short_name(id), tr("SH_DAY_N").format({"n": int(d.get("day", Game.day + 1))})], 18, UI.MUTED)
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(line)
		v.add_child(row)
	v.add_child(UI.button(tr("SH_SLEEP"), func(): main._ask_end_day(), UI.CARD2, 80, 22, "bed"))
	return card


func _product(id: String) -> void:
	var v := new_sheet()
	var h := UI.hbox(14)
	h.add_child(UI.thumb(id, 170))
	var tv := UI.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.section(Data.short_name(id), 28))
	tv.add_child(wrap_label(Data.spec(id), 19, UI.MUTED))
	v.add_child(h)
	var err := _fit_on_bench(id)
	if not Game.bench().is_empty():
		v.add_child(state_line({"text": tr(err) if err != "" else tr("SH_FITS"), "color": UI.DANGER if err != "" else UI.GREEN,
			"icon": "ban" if err != "" else "circle-check"}, 20))
	var today := UI.button(tr("SH_BUY_TODAY") + " · " + UI.money(_express_price(id)), func(): _buy(id, true), UI.GREEN, 100, 26, "zap")
	today.add_to_group("tut:buy_today")
	v.add_child(today)
	v.add_child(UI.button(tr("SH_BUY_TOMORROW") + " · " + UI.money(_price(id)), func(): _buy(id, false), UI.CARD2, 96, 24, "truck"))
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD, 80, 22))


func _buy(id: String, express: bool) -> void:
	if not Game.buy_new(id, express):
		Sfx.play("bad")
		return
	Sfx.play("coin")
	Sfx.vibrate(30)
	Kit.close_sheet(sheet)
	mark_dirty()


# ---------------------------------------------------------------- second-hand market

func _build_market() -> void:
	top.add_child(chips([["", tr("SH_ALL")], ["pc", tr("PH_WHOLE")], ["part", tr("PH_PARTS")]], ads, func(id: String):
		ads = id
		scroller.scroll_vertical = 0
		mark_dirty()))
	var list: Array = Game.used.filter(func(l): return ads == "" or l.has("pc") == (ads == "pc"))
	if list.is_empty():
		empty_note("SH_MARKET_EMPTY", "tag", "SH_MARKET_EMPTY_D")
		return
	# whole computers first
	for pcs in [true, false]:
		for l in list:
			if l.has("pc") == pcs:
				body.add_child(listing_card(l, true))


# ---------------------------------------------------------------- bank and reviews

func _build_bank() -> void:
	var card := UI.card(UI.CARD, 18, 24)
	var v := UI.vbox(10)
	card.add_child(v)
	var m := UI.hbox(14)
	m.add_child(disc("coins", UI.MONEY, 68))
	var mv := UI.vbox(0)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.add_child(UI.label(tr("SH_CASH"), 18, UI.MUTED, false, UI.font_bold))
	mv.add_child(UI.title(UI.money(Game.money), 34, UI.MONEY))
	m.add_child(mv)
	v.add_child(m)
	v.add_child(UI.label(tr("SH_DEBT").format({"v": UI.money(Game.debt)}), 22, UI.TEXT, false, UI.font_bold))
	v.add_child(UI.bar(clampf(1.0 - float(Game.debt) / Game.START_DEBT, 0.0, 1.0), UI.ACCENT, 18))
	if Game.debt > 0:
		var h := UI.hbox(10)
		var some := mini(100, Game.debt)
		var b := UI.button(tr("SH_PAY").format({"v": UI.money(some)}), func(): _pay_debt(some), UI.GREEN, 92, 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = Game.money < some
		h.add_child(b)
		var all := UI.button(tr("SH_PAY_ALL"), func(): _pay_debt(Game.debt), UI.CARD2, 92, 22)
		all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		all.disabled = Game.money < Game.debt
		h.add_child(all)
		v.add_child(h)
	body.add_child(card)
	body.add_child(section(tr("SH_REVIEWS")))
	if Game.reviews.is_empty():
		empty_note("SH_NO_REVIEWS", "star", "SH_NO_REVIEWS_D")
		return
	var sum := 0.0
	for r in Game.reviews:
		sum += float(r.get("stars", 0))
	var avg := UI.hbox(12)
	avg.add_child(UI.title("%.1f" % (sum / Game.reviews.size()), 44, UI.GOLD))
	var sr := stars_row(int(round(sum / Game.reviews.size())), 40)
	sr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avg.add_child(sr)
	body.add_child(avg)
	for i in range(Game.reviews.size() - 1, -1, -1):
		var r: Dictionary = Game.reviews[i]
		var c := UI.card(UI.CARD, 14, 22)
		var h := UI.hbox(12)
		c.add_child(h)
		var client := str(r.get("client", ""))
		h.add_child(face(client, 60))
		var tv := UI.vbox(4)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tv)
		var head := UI.hbox(8)
		var n := UI.label(who(client), 21, UI.TEXT, false, UI.font_bold)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(n)
		head.add_child(stars_row(int(r.get("stars", 0)), 20))
		tv.add_child(head)
		var said := msg_text(r)
		if said != "":
			tv.add_child(wrap_label(said, 18, UI.MUTED))
		body.add_child(c)


func _pay_debt(n: int) -> void:
	if Game.pay_debt(n) <= 0:
		return
	Sfx.play("coin")
	main.toast(tr("SH_PAID"), "good")
	mark_dirty()
