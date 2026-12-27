extends BasePanel
## The smartphone: messenger with the clients' orders, the parts shop (delivery tomorrow or today for a fee),
## the second-hand market with haggling, and the bank with the debt and the reviews.
## arg: {"app": "chats"|"shop"|"market"|"bank", "thread": client, "cat": part category}.

const APPS := ["chats", "shop", "market", "bank"]
const APP_TABS := [["SH_APP_CHATS", "message-circle"], ["SH_APP_SHOP", "shopping-cart"], ["SH_APP_MARKET", "tag"], ["SH_APP_BANK", "landmark"]]

var app := "chats"
var thread := ""
var shop_cat := ""


func _ready() -> void:
	if arg is Dictionary:
		app = str(arg.get("app", "chats"))
		thread = str(arg.get("thread", ""))
		shop_cat = str(arg.get("cat", ""))
	super()


func title() -> String:
	return who(thread) if thread != "" else "SH_PHONE"


func subtitle() -> String:
	if thread != "":
		return tr("SH_APP_CHATS")
	return tr(str(APP_TABS[maxi(0, APPS.find(app))][0]))


func accent() -> Color:
	return Color("22b45e") if app == "chats" else (UI.ACCENT if app == "shop" else (UI.WARN if app == "market" else UI.ACCENT_B))


func watch() -> Array:
	return [Game.messages_changed, Game.orders_changed, Game.market_changed, Game.inventory_changed, Game.changed]


func handle_back() -> bool:
	if super():
		return true
	if thread != "":
		thread = ""
		_refresh_head()
		rebuild()
		return true
	if app == "shop" and shop_cat != "":
		shop_cat = ""
		rebuild()
		return true
	return false


func _refresh_head() -> void:
	var c := accent()
	(_head.card as PanelContainer).add_theme_stylebox_override("panel", UI.grad_box(c.lightened(0.08), Kit.deep(c, 0.46), 26, 14))


func build() -> void:
	_refresh_head()
	if thread != "":
		_build_thread()
		return
	var row := tabs(APP_TABS, APPS.find(app), func(i):
		app = APPS[i]
		shop_cat = ""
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
	if names.is_empty():
		empty_note("SH_NO_CHATS", "message-circle", "SH_NO_CHATS_D")
		body.add_child(UI.button(tr("SH_WAIT_HOUR"), func():
			Game.add_time(60)
			Sfx.play("pop"), UI.ACCENT, 88, 24, "clock"))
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
		h.add_child(UI.avatar(shown, name_color(id), 76))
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
		if str(o.get("stage", "")) == "offer":
			h.add_child(UI.badge(tr("SH_NEW_ORDER"), UI.GREEN, 18, "sparkles"))
		elif main.unread(id) > 0:
			h.add_child(UI.badge(str(main.unread(id)), UI.DANGER, 20, "message-circle"))
		else:
			h.add_child(UI.icon("chevron-right", UI.MUTED, 34))
		body.add_child(t)


func _open_thread(who: String) -> void:
	thread = who
	scroller.scroll_vertical = 0
	_head_text()
	rebuild()


func _build_thread() -> void:
	main.mark_read(thread)
	var o := _order_for(thread)
	var color := name_color(thread)
	for m in Game.threads.get(thread, []):
		body.add_child(_bubble(m, color))
	if not o.is_empty():
		body.add_child(_order_card(o))
	_scroll_end.call_deferred()


func _scroll_end() -> void:
	await get_tree().process_frame
	if is_instance_valid(scroller):
		scroller.scroll_vertical = int(scroller.get_v_scroll_bar().max_value)


func _bubble(m: Dictionary, color: Color) -> Control:
	var mine: bool = str(m.get("from", "")) == "me"
	var text := msg_text(m)
	var row := UI.hbox(10)
	var p := PanelContainer.new()
	var sb := UI.shadow_box(UI.ACCENT if mine else UI.CARD, 22, 14, 2)
	if mine:
		sb.corner_radius_bottom_right = 6
	else:
		sb.corner_radius_bottom_left = 6
	p.add_theme_stylebox_override("panel", sb)
	var l := UI.label(text, 20, Color.WHITE if mine else UI.TEXT, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var w := UI.font_body.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, 470, 20).x
	l.custom_minimum_size.x = minf(470.0, w + 6.0)
	p.add_child(l)
	if mine:
		row.add_child(UI.spacer())
		row.add_child(p)
	else:
		var av := UI.avatar(who(thread), color, 52)
		av.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(av)
		row.add_child(p)
		row.add_child(UI.spacer())
	return row


func _order_card(o: Dictionary) -> Control:
	var card := UI.card(UI.CARD, 16, 24)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(14)
	v.add_child(h)
	var type := str(o.get("type", "repair"))
	h.add_child(disc(order_icon(type), UI.ACCENT, 72))
	var tv := UI.vbox(1)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(wrap_label(order_name(type), 22, UI.TEXT, true))
	tv.add_child(wrap_label(Game.order_symptom(o), 18, UI.MUTED))
	var req: String = Game.order_requirement(o)
	if req != "":
		tv.add_child(wrap_label(req, 18, UI.WARN.darkened(0.2), true))
	var row := UI.hbox(8)
	row.add_child(Kit.pill(UI.money(int(o.get("pay", 0))), "coins", Color("e3f6e9"), UI.MONEY, 22))
	if int(o.get("budget", 0)) > 0:
		row.add_child(UI.badge(tr("SH_BUDGET").format({"v": UI.money(int(o.budget))}), UI.ACCENT, 18, "coins"))
	row.add_child(UI.badge(tr("SH_DEADLINE").format({"d": int(o.get("deadline", Game.day))}), UI.MUTED, 18, "calendar"))
	v.add_child(row)
	var stage := str(o.get("stage", ""))
	if stage == "offer":
		if not o.get("haggled", false):
			var more := UI.button(tr("SH_ASK_MORE"), func(): _ask_more(o), UI.CARD, 80, 22, "handshake")
			v.add_child(more)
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
			var d := UI.button(tr("SH_DELIVER") + " +" + UI.money(int(o.get("pay", 0))), func(): main.deliver_order(o, pc), UI.GREEN, 96, 26, "hand-coins")
			d.add_to_group("tut:deliver")
			v.add_child(d)
		else:
			if not pc.is_empty():
				var issues: Array = Game.deliver_issues(o, pc)
				if not issues.is_empty():
					v.add_child(state_line({"text": tr("SH_LEFT").format({"t": tr(str(issues[0]))}), "color": UI.WARN, "icon": "clipboard-list"}, 18))
			var b := UI.button(tr("SH_TO_BENCH"), func(): _to_bench(o), UI.ACCENT, 92, 24, "wrench")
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


func _ask_more(o: Dictionary) -> void:
	var pay := int(o.get("pay", 0))
	var buttons: Array = []
	for k in [1.1, 1.25, 1.5]:
		var ask := int(round(pay * float(k)))
		buttons.append([tr("SH_ASK").format({"p": UI.money(ask)}), func():
			var r: Dictionary = Game.haggle_order(o, ask)
			Sfx.play("coin" if str(r.get("result", "")) != "refuse" else "bad")
			mark_dirty(), UI.CARD2])
	buttons.append([tr("CANCEL"), func(): pass, UI.CARD2])
	main.dialog(tr("SH_ASK_MORE"), tr("SH_ASK_D").format({"p": UI.money(pay)}), buttons, true, "handshake")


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


func _build_shop() -> void:
	if not Game.deliveries.is_empty():
		body.add_child(_deliveries_card())
	if shop_cat == "":
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 10)
		g.add_theme_constant_override("v_separation", 10)
		for c in Data.CATS:
			var cat := str(c)
			var t := tap_card(func():
				shop_cat = cat
				scroller.scroll_vertical = 0
				mark_dirty(), UI.CARD, 14, 22)
			t.custom_minimum_size = Vector2(0, 150)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.add_to_group("tut:shopcat:" + cat)
			var v := UI.vbox(6)
			v.alignment = BoxContainer.ALIGNMENT_CENTER
			t.add_child(v)
			v.add_child(disc(str(UI.CAT_ICONS[cat]), UI.CAT_COLORS[cat], 84))
			var l := wrap_label(UI.cat_name(cat), 20, UI.TEXT, true)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
			g.add_child(t)
		body.add_child(g)
		return
	var back := UI.button(tr("SH_ALL_CATS"), func():
		shop_cat = ""
		mark_dirty(), UI.CARD, 80, 22, "arrow-left")
	body.add_child(back)
	body.add_child(section(UI.cat_name(shop_cat)))
	var ids: Array = Data.shop_ids(shop_cat)
	ids.sort_custom(func(a, b): return _price(str(a)) < _price(str(b)))
	var first := true
	for i in ids:
		var id := str(i)
		var t := tap_card(func(): _product(id), UI.CARD, 10, 20)
		var h := UI.hbox(12)
		t.add_child(h)
		h.add_child(UI.thumb(id, 84))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(Kit.clamp_lines(wrap_label(Data.short_name(id), 20, UI.TEXT, true), 2))
		var sp := UI.label(Data.spec(id), 17, UI.MUTED)
		sp.clip_text = true
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(sp)
		if _fit_on_bench(id) != "":
			v.add_child(state_line({"text": tr("SH_NOT_FIT"), "color": UI.DANGER, "icon": "ban"}, 17))
		elif first and main.current_panel == self and not Game.bench().is_empty():
			v.add_child(state_line({"text": tr("SH_FITS"), "color": UI.GREEN, "icon": "check"}, 17))
		h.add_child(Kit.pill(UI.money(_price(id)), "coins", Color("e3f6e9"), UI.MONEY, 21))
		if first and _fit_on_bench(id) == "":
			t.add_to_group("tut:product")
			first = false
		body.add_child(t)


func _deliveries_card() -> Control:
	var card := UI.card(Color("fff6dd"), 14, 22)
	var v := UI.vbox(8)
	card.add_child(v)
	var h := UI.hbox(10)
	h.add_child(UI.icon("truck", UI.WARN, 34))
	h.add_child(wrap_label(tr("SH_ON_WAY"), 21, UI.TEXT, true))
	v.add_child(h)
	for d in Game.deliveries:
		var id := str(d.get("id", ""))
		var when := int(d.get("day", Game.day + 1))
		v.add_child(wrap_label("%s · %s" % [Data.short_name(id), tr("SH_DAY_N").format({"n": when})], 18, UI.MUTED))
	var sleep := UI.button(tr("SH_SLEEP"), func(): main._ask_end_day(), UI.ACCENT_B, 80, 22, "bed")
	v.add_child(sleep)
	return card


func _product(id: String) -> void:
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	var h := UI.hbox(14)
	h.add_child(UI.thumb(id, 132))
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.section(Data.short_name(id), 26))
	tv.add_child(wrap_label(Data.spec(id), 19, UI.MUTED))
	v.add_child(h)
	var err := _fit_on_bench(id)
	if not Game.bench().is_empty():
		v.add_child(state_line({"text": tr(err) if err != "" else tr("SH_FITS"), "color": UI.DANGER if err != "" else UI.GREEN,
			"icon": "ban" if err != "" else "circle-check"}, 20))
	var price := _price(id)
	var ex := _express_price(id)
	var today := UI.button(tr("SH_BUY_TODAY") + " · " + UI.money(ex), func(): _buy(id, true), UI.GREEN, 100, 26, "zap")
	today.add_to_group("tut:buy_today")
	v.add_child(today)
	var tomorrow := UI.button(tr("SH_BUY_TOMORROW") + " · " + UI.money(price), func(): _buy(id, false), UI.ACCENT, 96, 24, "truck")
	v.add_child(tomorrow)
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD2, 80, 22))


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
	if Game.used.is_empty():
		empty_note("SH_MARKET_EMPTY", "tag", "SH_MARKET_EMPTY_D")
		return
	body.add_child(wrap_label(tr("SH_MARKET_HINT"), 18, UI.MUTED))
	for x in Game.used:
		body.add_child(listing_card(x, true))


# ---------------------------------------------------------------- bank and reviews

func _build_bank() -> void:
	var card := UI.card(UI.CARD, 18, 24)
	var v := UI.vbox(10)
	card.add_child(v)
	var m := UI.hbox(10)
	m.add_child(disc("coins", UI.MONEY, 68))
	var mv := UI.vbox(0)
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.add_child(UI.label(tr("SH_CASH"), 18, UI.MUTED, false, UI.font_bold))
	mv.add_child(UI.title(UI.money(Game.money), 34, UI.MONEY))
	m.add_child(mv)
	v.add_child(m)
	v.add_child(UI.label(tr("SH_DEBT").format({"v": UI.money(Game.debt)}), 22, UI.DANGER if Game.debt > 0 else UI.GREEN, false, UI.font_bold))
	v.add_child(UI.bar(clampf(1.0 - float(Game.debt) / Game.START_DEBT, 0.0, 1.0), UI.GREEN, 18))
	if Game.debt > 0:
		var h := UI.hbox(10)
		for amount in [100, Game.debt]:
			var n: int = mini(amount, Game.debt)
			var b := UI.button(tr("SH_PAY").format({"v": UI.money(n)}) if amount == 100 else tr("SH_PAY_ALL"), func(): _pay_debt(n), UI.GREEN, 92, 22)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = Game.money < n
			h.add_child(b)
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
	avg.add_child(UI.title("%.1f" % (sum / Game.reviews.size()), 44, UI.WARN))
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
		h.add_child(UI.avatar(who(client), name_color(client), 60))
		var tv := UI.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tv)
		tv.add_child(UI.label(who(client), 21, UI.TEXT, false, UI.font_bold))
		var key := str(r.get("text_key", r.get("text", "")))
		if key != "":
			tv.add_child(wrap_label(tr(key), 18, UI.MUTED))
		h.add_child(stars_row(int(r.get("stars", 0)), 22))
		body.add_child(c)


func _pay_debt(n: int) -> void:
	if Game.pay_debt(n) <= 0:
		return
	Sfx.play("coin")
	main.toast(tr("SH_PAID"), "good")
	mark_dirty()
