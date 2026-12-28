extends BasePanel
## Storage: the parts you own (filter by category), what each one is like and what it sells for, parcels on
## the way and the chips in stock. Tapping a part opens its sheet (inspect, repair, test, install, sell).

const FILTERS := ["", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu", "case"]

var cat := ""


func title() -> String:
	return "SH_DOCK_STORE"


func subtitle() -> String:
	return tr("SH_PARTS_N").format({"n": Game.inventory.size()})


func watch() -> Array:
	return [Game.inventory_changed, Game.pcs_changed, Game.changed, Game.market_changed]


func build() -> void:
	if Game.inventory.is_empty() and Game.deliveries.is_empty():
		empty_note("SH_STORE_EMPTY", "package-open", "SH_STORE_EMPTY_D")
		var go := UI.button(tr("SH_APP_SHOP"), func(): main.open_panel("phone", {"app": "shop"}), UI.GREEN, 92, 24, "shopping-cart")
		body.add_child(go)
		return
	var items: Array = []
	for c in FILTERS:
		items.append([str(c), tr("SH_ALL") if str(c) == "" else UI.cat_name(str(c))])
	top.add_child(chips(items, cat, func(id: String):
		cat = id
		scroller.scroll_vertical = 0
		mark_dirty()))
	if not Game.deliveries.is_empty():
		body.add_child(_on_way())
	if not Game.chips.is_empty():
		var owned: Array = []
		for id in Game.chips:
			owned.append("%s ×%d" % [Data.short_name(str(id)), (Game.chips[id] as Array).size()])
		body.add_child(state_line({"text": tr("CHIPS_OWNED") + " " + ", ".join(owned), "color": UI.ACCENT, "icon": "cpu"}, 18))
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
			right = UI.badge(tr("SH_CLIENT"), UI.ACCENT, 17, "handshake")
		else:
			right = UI.label(UI.money(sell_price(inst)), 22, UI.MONEY, false, UI.font_bold)
		body.add_child(part_row(inst, right, func(): show_part(inst)))


func _on_way() -> Control:
	var card := UI.card(UI.CARD, 12, 22)
	var v := UI.vbox(8)
	card.add_child(v)
	var h := UI.hbox(10)
	h.add_child(UI.icon("truck", UI.WARN, 32))
	h.add_child(wrap_label(tr("SH_ON_WAY"), 20, UI.TEXT, true))
	v.add_child(h)
	for d in Game.deliveries:
		var id := str(d.get("id", ""))
		var row := UI.hbox(10)
		row.add_child(UI.thumb(id, 64))
		var line := wrap_label("%s · %s" % [Data.short_name(id), tr("SH_DAY_N").format({"n": int(d.get("day", Game.day + 1))})], 17, UI.MUTED)
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(line)
		v.add_child(row)
	return card
