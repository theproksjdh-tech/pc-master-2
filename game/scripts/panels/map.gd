extends BasePanel
## The living city map (scripts/city/city_view.gd) with a switch to a plain list of places. Pressing "go" drives there; a place
## with second-hand goods opens its own page (look at them in person, check, haggle, buy; chips at the radio
## market, bids at the auction). Leaving drives back home.
## arg: null (the list) or {"place": id}.

const WITH_PAGE := ["radio", "pawn", "scrap", "club", "auction", "port_market", "tech_surplus"]
const CityView := preload("res://scripts/city/city_view.gd")

var city: CityView
var as_list := false


func _place() -> String:
	return str(arg.get("place", "")) if arg is Dictionary else ""


const ChatView := preload("res://scripts/phone/chat_view.gd")
## the seller we are talking to face to face
var deal: Dictionary = {}
var chat: Control


func open_deal(l: Dictionary) -> void:
	deal = l
	mark_dirty()


func _talk() -> bool:
	if chat != null and not is_same(chat.deal, deal):
		chat.queue_free()
		chat = null
	if deal.is_empty():
		return false
	scroller.visible = false
	if chat == null:
		chat = ChatView.new()
		chat.setup(self, {"deal": deal, "live": true})
		scroller.get_parent().add_child(chat)
	else:
		chat.refresh()
	return true


func title() -> String:
	if not deal.is_empty():
		return tr(str(deal.get("seller", "")))
	var p := _place()
	return "PLACE_" + p.to_upper() if p != "" else "SH_MAP"


func subtitle() -> String:
	var p := _place()
	if p == "":
		return tr("SH_HERE").format({"p": place_name(Game.place)})
	return "%02d:00 - %02d:00" % [int(Data.PLACES[p].open), int(Data.PLACES[p].close)]


func watch() -> Array:
	return [Game.changed, Game.place_changed, Game.market_changed, Game.inventory_changed]


func handle_back() -> bool:
	if super():
		return true
	if not deal.is_empty():
		deal = {}
		mark_dirty()
		return true
	if city != null and city.visible and city.handle_back():
		return true
	if _place() != "":
		arg = null
		_go_home()
		city.show_city(str(Game.city))
		scroller.scroll_vertical = 0
		mark_dirty()
		return true
	return false


func _exit_tree() -> void:
	_go_home()


func _go_home() -> void:
	if Game.place != "home":
		Game.travel("home")


func _city_view() -> CityView:
	if city == null:
		city = CityView.new()
		city.setup(main)
		city.arrived.connect(_arrived)
		city.home_pressed.connect(func(): main.close_panel())
		city.shop_pressed.connect(func(): _go("shop"))
		city.chat_pressed.connect(func(client: String): main.open_panel("phone", {"app": "chats", "thread": client}))
		city.city_shown.connect(func(_id: String): mark_dirty())
		scroller.get_parent().add_child(city)
	return city


## Cities (locked ones show the level) and the switch between map and list.
func _build_top() -> void:
	var row := UI.hbox(8)
	top.add_child(row)
	if as_list:
		row.add_child(UI.spacer())
	else:
		var items: Array = []
		for id in Data.CITIES:
			var lvl := int(Data.CITIES[id].lvl)
			var n := tr("CITY_" + str(id).to_upper())
			if Game.level < lvl:
				n += " · " + tr("SH_LVL").format({"n": lvl})
			items.append([str(id), n])
		row.add_child(chips(items, city.city, func(id: String):
			if not city.driving():
				city.show_city(id)))
	var b := UI.button(tr("CT_MAP") if as_list else tr("CT_LIST"), func():
		if city.driving():
			return
		as_list = not as_list
		scroller.scroll_vertical = 0
		mark_dirty(), UI.CARD, 80, 20, "map" if as_list else "list")
	b.add_to_group("tut:map_list")
	row.add_child(b)


func build() -> void:
	var view := _city_view()
	view.visible = _place() == "" and not as_list
	scroller.visible = not view.visible
	if _place() != "":
		if not _talk():
			_build_place(_place())
		return
	_build_top()
	if not as_list:
		if not view.driving():
			view.refresh()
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
	var card := UI.card(UI.PANEL if locked else UI.CARD, 12, 22)
	var h := UI.hbox(12)
	card.add_child(h)
	h.add_child(disc("lock" if locked else str(pl.get("icon", "map-pin")), UI.MUTED if locked else UI.TEXT, 72))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(place_name(pid), 21, UI.MUTED if locked else UI.TEXT, true))
	var info := "%02d:00 - %02d:00" % [int(pl.get("open", 9)), int(pl.get("close", 21))]
	if not locked and pid != "shop":
		info = tr("SH_TRAVEL").format({"m": Game.travel_minutes(pid)}) + " · " + info
	v.add_child(wrap_label(info, 17, UI.MUTED))
	if locked:
		h.add_child(UI.badge(tr("SH_LVL").format({"n": int(pl.get("lvl", 1))}), UI.MUTED, 18, "lock"))
	elif not open and pid != "shop":
		h.add_child(UI.badge(tr("SH_CLOSED"), UI.WARN, 18, "clock"))
	else:
		var go := UI.button(tr("SH_GO"), func(): _go(pid), UI.CARD2, 80, 22, "car")
		go.custom_minimum_size = Vector2(140, 80)
		go.add_to_group("tut:go_" + pid)
		h.add_child(go)
	return card


func _go(id: String) -> void:
	if id == "shop":
		main.open_panel("phone", {"app": "shop"})
		return
	as_list = false
	var view := _city_view()
	view.visible = true
	scroller.visible = false
	view.drive(id)
	mark_dirty()


## The van has arrived (Game.travel was called by the city view).
func _arrived(id: String, mins: int) -> void:
	Sfx.play("whoosh")
	main.toast(tr("SH_ARRIVED").format({"p": place_name(id), "m": mins}), "info")
	if id in WITH_PAGE:
		arg = {"place": id}
		scroller.scroll_vertical = 0
	mark_dirty()


func _build_place(id: String) -> void:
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
	h.add_child(UI.thumb(str(e.id), 100))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(Data.short_name(str(e.id)), 20, UI.TEXT, true))
	var tested: bool = e.get("tested", false)
	v.add_child(state_line({"text": tr("SH_CHIP_TESTED" if tested else "SH_CHIP_UNTESTED"), "color": UI.GREEN if tested else UI.WARN,
		"icon": "circle-check" if tested else "circle-help"}, 17))
	h.add_child(price_button(int(e.price), func():
		if Game.buy_chip(e):
			Sfx.play("coin")
			mark_dirty()
		else:
			Sfx.play("bad")))
	return card


func _lot_card(l: Dictionary) -> Control:
	var card := UI.card(UI.CARD, 12, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(12)
	v.add_child(h)
	h.add_child(UI.thumb(str(l.id), 100))
	var tv := UI.vbox(3)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(Kit.clamp_lines(wrap_label(Data.short_name(str(l.id)), 21, UI.TEXT, true), 2))
	tv.add_child(cond_row(int(l.get("c", 100))))
	v.add_child(state_line({"text": tr("SH_BID_NOW").format({"p": UI.money(int(l.price))}), "color": UI.TEXT, "icon": "gavel"}, 18))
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
