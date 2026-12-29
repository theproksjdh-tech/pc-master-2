extends BasePanel
## The smartphone: messenger with the clients' orders, the parts shop "Byte" (delivery tomorrow or today for a
## fee), the second-hand market with haggling, and the bank with the debt and the reviews.
## arg: {"app": "chats"|"shop"|"market"|"bank", "thread": client, "cat": part category}.

const APPS := ["chats", "shop", "market", "bank"]
const APP_TABS := [["SH_APP_CHATS", "message-circle"], ["SH_APP_SHOP", "shopping-cart"], ["SH_APP_MARKET", "tag"], ["SH_APP_BANK", "landmark"]]

var app := "chats"
var thread := ""
var shop_cat := ""
## filter chip of a shop category: "" all, "used" second-hand, else a brand
var brand := ""
## market filter: "" all, "pc" whole computers, "part" parts
var ads := ""
## the listing we are talking about, and the open conversation
var deal: Dictionary = {}
var chat: Control

const ChatView := preload("res://scripts/phone/chat_view.gd")


func _ready() -> void:
	if arg is Dictionary:
		app = str(arg.get("app", "chats"))
		thread = str(arg.get("thread", ""))
		shop_cat = str(arg.get("cat", ""))
		deal = arg.get("deal", {})
	super()


func title() -> String:
	if not deal.is_empty():
		return tr(str(deal.get("seller", "")))
	if thread != "":
		return who(thread)
	if app == "shop":
		return "SH_SHOPCAT_" + shop_cat.to_upper() if shop_cat != "" else "SH_SHOP_NAME"
	return "SH_PHONE"


func subtitle() -> String:
	if not deal.is_empty():
		return tr("SH_APP_MARKET")
	if thread != "":
		var key := str((Data.CLIENTS.get(thread, {}) as Dictionary).get("who", ""))
		return tr(key) if key != "" else tr("SH_APP_CHATS")
	if app == "shop":
		return tr("SH_SHOP_NAME") if shop_cat != "" else tr("SH_SHOP_PICK")
	return tr(str(APP_TABS[maxi(0, APPS.find(app))][0]))


func watch() -> Array:
	return [Game.messages_changed, Game.orders_changed, Game.market_changed, Game.inventory_changed, Game.changed]


func handle_back() -> bool:
	if super():
		return true
	if thread != "" or not deal.is_empty():
		thread = ""
		deal = {}
		scroller.scroll_vertical = 0
		mark_dirty()
		return true
	if app == "shop" and shop_cat != "":
		_open_cat("")
		return true
	return false


func open_deal(l: Dictionary) -> void:
	deal = l
	mark_dirty()


## The conversation stays the same node while it is open, so the text field keeps its focus.
func _talk() -> bool:
	var want := thread != "" or not deal.is_empty()
	if chat != null and (not want or chat.client != thread or not is_same(chat.deal, deal)):
		chat.queue_free()
		chat = null
	scroller.visible = not want
	if not want:
		return false
	if chat == null:
		chat = ChatView.new()
		chat.setup(self, {"client": thread, "deal": deal})
		scroller.get_parent().add_child(chat)
	else:
		chat.refresh()
	return true


func build() -> void:
	if _talk():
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


func _build_chats() -> void:
	var names: Array = Game.threads.keys()
	names.sort_custom(func(a, b):
		var ma: Dictionary = (Game.threads[a] as Array)[-1]
		var mb: Dictionary = (Game.threads[b] as Array)[-1]
		return int(ma.get("day", 0)) * 1440 + int(ma.get("minute", 0)) > int(mb.get("day", 0)) * 1440 + int(mb.get("minute", 0)))
	var deals: Array = Game.used.filter(func(l): return _wrote(l))
	for l in deals:
		body.add_child(_deal_row(l))
	if names.is_empty() and deals.is_empty():
		empty_note("SH_NO_CHATS", "message-circle", "SH_NO_CHATS_D")
		body.add_child(UI.button(tr("SH_WAIT_HOUR"), func():
			Game.add_time(60)
			Sfx.play("pop"), UI.GREEN, 88, 24, "clock"))
		return
	for n in names:
		var id := str(n)
		var shown := who(id)
		var msgs: Array = Game.threads[n]
		var o := _order_for(id)
		var t := tap_card(func(): _open_thread(id), UI.CARD, 12, 22)
		t.add_to_group("tut:chat:" + id)
		var h := UI.hbox(14)
		t.add_child(h)
		h.add_child(face(id, 76))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(UI.label(shown, 23, UI.TEXT, false, UI.font_bold))
		var last := UI.label(msg_text(msgs[-1]) if not msgs.is_empty() else "", 18, UI.MUTED)
		last.clip_text = true
		last.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		last.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(last)
		var mark: Control
		if str(o.get("stage", "")) == "offer":
			mark = UI.badge(tr("SH_NEW_ORDER"), UI.ACCENT, 18, "sparkles")
		elif main.unread(id) > 0:
			mark = UI.badge(str(main.unread(id)), UI.ACCENT, 20, "message-circle")
		else:
			mark = UI.icon("chevron-right", UI.MUTED, 34)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(mark)
		body.add_child(t)


func _wrote(l: Dictionary) -> bool:
	return ((l.get("mem", {}) as Dictionary).get("chat", []) as Array).any(func(m): return str(m.from) == "me")


func _deal_row(l: Dictionary) -> Control:
	var t := tap_card(func(): open_deal(l), UI.CARD, 12, 22)
	var h := UI.hbox(14)
	t.add_child(h)
	h.add_child(face(str(l.get("seller", "")), 76))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(UI.label(tr(str(l.get("seller", ""))), 23, UI.TEXT, false, UI.font_bold))
	v.add_child(Kit.clamp_lines(wrap_label(deal_title(l), 18, UI.MUTED), 1))
	h.add_child(Kit.pill(UI.money(int(l.price)), "tag", UI.CARD2, UI.MONEY, 20))
	return t


func _open_thread(client: String) -> void:
	thread = client
	scroller.scroll_vertical = 0
	mark_dirty()


func _order_card(o: Dictionary) -> Control:
	var card := UI.card(UI.CARD, 16, 24)
	var v := UI.vbox(12)
	card.add_child(v)
	var h := UI.hbox(14)
	v.add_child(h)
	var type := str(o.get("type", "repair"))
	h.add_child(disc(order_icon(type), UI.TEXT, 72))
	var tv := UI.vbox(1)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(wrap_label(order_name(type), 22, UI.TEXT, true))
	tv.add_child(wrap_label(Game.order_symptom(o), 18, UI.MUTED))
	var req: String = Game.order_requirement(o)
	if req != "":
		tv.add_child(wrap_label(req, 18, UI.WARN, true))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	row.add_child(Kit.pill(UI.money(int(o.get("pay", 0))), "coins", UI.CARD2, UI.MONEY, 22))
	if int(o.get("budget", 0)) > 0:
		row.add_child(UI.badge(tr("SH_BUDGET").format({"v": UI.money(int(o.budget))}), UI.ACCENT, 18, "coins"))
	var deadline := int(o.get("deadline", Game.day))
	row.add_child(UI.badge(tr("SH_DEADLINE").format({"d": deadline}), UI.DANGER if Game.day > deadline else UI.MUTED, 18, "calendar"))
	v.add_child(row)
	var stage := str(o.get("stage", ""))
	if stage == "offer":
		var bh := UI.hbox(10)
		v.add_child(bh)
		var no := UI.button(tr("SH_DECLINE"), func(): _decline(o), UI.CARD2, 92, 24, "x")
		no.custom_minimum_size.x = 220
		bh.add_child(no)
		var yes := UI.button(tr("SH_ACCEPT"), func(): _accept(o), UI.GREEN, 92, 28, "check")
		yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		yes.add_to_group("tut:accept")
		bh.add_child(yes)
	elif stage == "pickup":
		var go := UI.button(tr("SH_PICKUP"), func(): _pickup(o), UI.GREEN, 96, 26, "car")
		go.add_to_group("tut:pickup")
		v.add_child(go)
	else:
		var pc: Dictionary = Game.find_pc(int(o.get("pc", -1)))
		if not pc.is_empty() and Game.can_deliver(o, pc):
			var d := UI.button("%s   %s" % [tr("SH_DELIVER"), UI.money(int(o.get("pay", 0)))], func(): main.deliver_order(o, pc), UI.GREEN, 96, 28)
			d.add_to_group("tut:deliver")
			v.add_child(d)
		else:
			if not pc.is_empty():
				var issues: Array = Game.deliver_issues(o, pc)
				if not issues.is_empty():
					v.add_child(state_line({"text": tr("SH_LEFT").format({"t": tr(str(issues[0]))}), "color": UI.WARN, "icon": "clipboard-list"}, 18))
			var b := UI.button(tr("SH_TO_BENCH"), func(): _to_bench(o), UI.GREEN, 92, 26, "wrench")
			b.add_to_group("tut:tobench")
			v.add_child(b)
	return card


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
		thread = ""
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
