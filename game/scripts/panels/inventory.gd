extends BasePanel
## Storage: the parts you own (filter by category), what each one is like and what it sells for, parcels on
## the way and the chips in stock. Tapping a part opens its sheet (inspect, repair, test, install, sell).

const FILTERS := ["", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu", "case"]

var cat := ""


func title() -> String:
	return "SH_DOCK_STORE"


func subtitle() -> String:
	return tr("SH_PARTS_N").format({"n": Game.inventory.size()})


func accent() -> Color:
	return UI.PURPLE


func watch() -> Array:
	return [Game.inventory_changed, Game.pcs_changed, Game.changed, Game.market_changed]


func build() -> void:
	if Game.inventory.is_empty() and Game.deliveries.is_empty():
		empty_note("SH_STORE_EMPTY", "package-open", "SH_STORE_EMPTY_D")
		var go := UI.button(tr("SH_APP_SHOP"), func(): main.open_panel("phone", {"app": "shop"}), UI.ACCENT, 92, 24, "shopping-cart")
		body.add_child(go)
		return
	top.add_child(_filter_row())
	if not Game.deliveries.is_empty():
		body.add_child(_on_way())
	if not Game.chips.is_empty():
		var chips: Array = []
		for id in Game.chips:
			chips.append("%s ×%d" % [Data.short_name(str(id)), (Game.chips[id] as Array).size()])
		body.add_child(state_line({"text": tr("CHIPS_OWNED") + " " + ", ".join(chips), "color": UI.PURPLE, "icon": "cpu"}, 18))
	var list: Array = []
	for i in Game.inventory:
		if cat == "" or str(Game.part(i).get("cat", "")) == cat:
			list.append(i)
	if list.is_empty():
		empty_note("SH_STORE_EMPTY", "package-open")
		return
	list.sort_custom(func(a, b): return Data.CATS.find(str(Game.part(a).get("cat", ""))) < Data.CATS.find(str(Game.part(b).get("cat", ""))))
	for i in list:
		var inst: Dictionary = i
		var right: Control
		if is_clients(inst):
			right = UI.badge(tr("SH_CLIENT"), UI.ACCENT_B, 17, "handshake")
		else:
			right = Kit.pill(UI.money(sell_price(inst)), "coins", Color("e3f6e9"), UI.MONEY, 20)
		body.add_child(part_row(inst, right, func(): show_part(inst)))


func _filter_row() -> Control:
	var sc := UI.hscroll()
	sc.custom_minimum_size.y = 84
	var row := UI.hbox(8)
	sc.add_child(row)
	for c in FILTERS:
		var key := str(c)
		var on := key == cat
		var t := tap_card(func():
			cat = key
			scroller.scroll_vertical = 0
			mark_dirty(), accent() if on else UI.CARD, 8, 18)
		t.custom_minimum_size = Vector2(88, 80)
		var v := UI.vbox(0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		v.add_child(UI.icon("warehouse" if key == "" else str(UI.CAT_ICONS[key]), UI.ON_DARK if on else UI.CAT_COLORS.get(key, UI.PURPLE), 36))
		var l := UI.label(tr("SH_ALL") if key == "" else UI.cat_name(key), 17, UI.ON_DARK if on else UI.MUTED, false, UI.font_bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		row.add_child(t)
	return sc


func _on_way() -> Control:
	var card := UI.card(Color("fff6dd"), 12, 22)
	var v := UI.vbox(6)
	card.add_child(v)
	var h := UI.hbox(10)
	h.add_child(UI.icon("truck", UI.WARN, 32))
	h.add_child(wrap_label(tr("SH_ON_WAY"), 20, UI.TEXT, true))
	v.add_child(h)
	for d in Game.deliveries:
		v.add_child(wrap_label("%s · %s" % [Data.short_name(str(d.get("id", ""))), tr("SH_DAY_N").format({"n": int(d.get("day", Game.day + 1))})], 17, UI.MUTED))
	return card
