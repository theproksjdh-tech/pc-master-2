extends BasePanel
## The places of the town with travel times (until a city module exists). Pressing "go" drives there; a place
## with second-hand goods opens its own page (look at them in person, check, haggle, buy; chips at the radio
## market, bids at the auction). Leaving drives back home.
## arg: null (the list) or {"place": id}.

const WITH_PAGE := ["radio", "pawn", "scrap", "club", "auction", "port_market", "tech_surplus"]


func _place() -> String:
	return str(arg.get("place", "")) if arg is Dictionary else ""


func title() -> String:
	var p := _place()
	return "PLACE_" + p.to_upper() if p != "" else "SH_MAP"


func subtitle() -> String:
	var p := _place()
	if p == "":
		return tr("SH_HERE").format({"p": place_name(Game.place)})
	return "%02d:00 - %02d:00" % [int(Data.PLACES[p].open), int(Data.PLACES[p].close)]


func accent() -> Color:
	return UI.ACCENT2


func watch() -> Array:
	return [Game.changed, Game.place_changed, Game.market_changed, Game.inventory_changed]


func handle_back() -> bool:
	if super():
		return true
	if _place() != "":
		arg = null
		_go_home()
		_refresh_head()
		rebuild()
		return true
	return false


func _exit_tree() -> void:
	_go_home()


func _go_home() -> void:
	if Game.place != "home":
		Game.travel("home")


func _refresh_head() -> void:
	if not _head.is_empty():
		var c := accent()
		(_head.card as PanelContainer).add_theme_stylebox_override("panel", UI.grad_box(c.lightened(0.08), Kit.deep(c, 0.46), 26, 14))


func build() -> void:
	if _place() != "":
		_build_place(_place())
		return
	var shown_city := ""
	for id in Data.PLACES:
		var pid := str(id)
		var pl: Dictionary = Data.PLACES[id]
		if pid == "home" or pid.ends_with("station"):
			continue
		var city := str(pl.get("city", "c1"))
		if city != shown_city and city != "c1":
			body.add_child(section(tr("CITY_" + city.to_upper())))
		shown_city = city
		body.add_child(_place_row(pid, pl))


func _place_row(pid: String, pl: Dictionary) -> Control:
	var locked: bool = Game.level < int(pl.get("lvl", 1))
	var open: bool = Game.is_open(pid)
	var card := UI.card(UI.CARD if not locked else Color("e6ecf7"), 12, 22)
	var h := UI.hbox(12)
	card.add_child(h)
	h.add_child(disc(str(pl.get("icon", "map-pin")), UI.MUTED if locked else UI.ACCENT2, 72))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(place_name(pid), 21, UI.TEXT, true))
	var info := "%02d:00 - %02d:00" % [int(pl.get("open", 9)), int(pl.get("close", 21))]
	if not locked and pid != "shop":
		info = tr("SH_TRAVEL").format({"m": Game.travel_minutes(pid)}) + " · " + info
	v.add_child(wrap_label(info, 17, UI.MUTED))
	if locked:
		h.add_child(UI.badge(tr("SH_LVL").format({"n": int(pl.get("lvl", 1))}), UI.MUTED, 18, "lock"))
	elif not open and pid != "shop":
		h.add_child(UI.badge(tr("SH_CLOSED"), UI.WARN, 18, "clock"))
	else:
		var go := UI.button(tr("SH_GO"), func(): _go(pid), UI.ACCENT2, 80, 22, "car")
		go.custom_minimum_size = Vector2(140, 80)
		go.add_to_group("tut:go_" + pid)
		h.add_child(go)
	return card


func _go(id: String) -> void:
	if id == "shop":
		main.open_panel("phone", {"app": "shop"})
		return
	var mins: int = Game.travel(id)
	if Game.place != id:
		Sfx.play("bad")
		return
	Sfx.play("whoosh")
	main.toast(tr("SH_ARRIVED").format({"p": place_name(id), "m": mins}), "info")
	if id in WITH_PAGE:
		arg = {"place": id}
		scroller.scroll_vertical = 0
		_refresh_head()
		rebuild()
	else:
		mark_dirty()


func _build_place(id: String) -> void:
	_refresh_head()
	if id == "radio" and not Game.chip_stall.is_empty():
		body.add_child(section(tr("SH_CHIPS")))
		for e in Game.chip_stall:
			body.add_child(_chip_card(e))
		body.add_child(section(tr("SH_LOTS")))
	var list: Array = Game.market(id)
	if list.is_empty():
		empty_note("SH_MARKET_EMPTY", "tag", "SH_MARKET_EMPTY_D")
	for l in list:
		body.add_child(_lot_card(l) if id == "auction" else listing_card(l, false))


func _chip_card(e: Dictionary) -> Control:
	var card := UI.card(UI.CARD, 12, 22)
	var h := UI.hbox(12)
	card.add_child(h)
	h.add_child(disc("cpu", UI.PURPLE, 68))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(Data.short_name(str(e.id)), 20, UI.TEXT, true))
	var tested: bool = e.get("tested", false)
	v.add_child(state_line({"text": tr("SH_CHIP_TESTED" if tested else "SH_CHIP_UNTESTED"), "color": UI.GREEN if tested else UI.WARN,
		"icon": "circle-check" if tested else "circle-help"}, 17))
	var buy := UI.button(UI.money(int(e.price)), func():
		if Game.buy_chip(e):
			Sfx.play("coin")
			mark_dirty()
		else:
			Sfx.play("bad"), UI.GREEN, 80, 22, "coins")
	buy.custom_minimum_size = Vector2(140, 80)
	h.add_child(buy)
	return card


func _lot_card(l: Dictionary) -> Control:
	var card := UI.card(UI.CARD, 12, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(12)
	v.add_child(h)
	h.add_child(UI.thumb(str(l.id), 88))
	var tv := UI.vbox(3)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.clamp_lines(wrap_label(Data.short_name(str(l.id)), 21, UI.TEXT, true), 2))
	tv.add_child(cond_row(int(l.get("c", 100))))
	v.add_child(state_line({"text": tr("SH_BID_NOW").format({"p": UI.money(int(l.price))}), "color": UI.ACCENT_B, "icon": "gavel"}, 18))
	var bh := UI.hbox(10)
	v.add_child(bh)
	var step := maxi(2, int(int(l.price) * 0.08))
	for k in [1, 3]:
		var amount := int(l.price) + step * int(k)
		var b := UI.button(tr("SH_BID").format({"p": UI.money(amount)}), func(): _bid(l, amount), UI.GREEN if k > 1 else UI.CARD2, 84, 22, "gavel")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(b)
	return card


func _bid(l: Dictionary, amount: int) -> void:
	var r: Dictionary = Game.bid(l, amount)
	match str(r.get("result", "")):
		"won":
			main.toast(tr("SH_BID_WON"), "good")
			Sfx.play("win")
		"outbid":
			main.toast(tr("SH_BID_OUT").format({"p": UI.money(int(r.get("price", 0)))}), "warn")
		"gone":
			main.toast(tr("SH_GONE"), "warn")
		_:
			main.toast(tr("SH_BID_LOW"), "warn")
			Sfx.play("bad")
	mark_dirty()
