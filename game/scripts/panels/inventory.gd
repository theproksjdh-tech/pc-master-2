extends BasePanel
## Storage: the parts you own (filter by category), what each one is like and what it sells for, parcels on
## the way and the chips in stock. Tapping a part opens its sheet (inspect, repair, test, install, sell).

const FILTERS := ["", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu", "case"]

const Room := preload("res://scripts/panels/store_room.gd")

var cat := ""
## false: the 3D room, true: the plain list
var as_list := false
var room: Control


func handle_back() -> bool:
	if super():
		return true
	if room != null and room.visible and room.holding():
		room.drop_held()
		return true
	return false


func _ready() -> void:
	super()
	var b := UI.icon_button("list", func():
		as_list = not as_list
		scroller.scroll_vertical = 0
		mark_dirty(), UI.CARD, 80, UI.TEXT)
	b.add_to_group("tut:store_list")
	_head.right.add_child(b)
	_head.right.move_child(b, 0)


## The room stays the same node while the panel is open; it only learns what changed.
func _build_room() -> void:
	var row := UI.hbox(8)
	for how in ["type", "price", "state", "name"]:
		var id := str(how)
		var b := UI.button(tr("ST_BY_" + id.to_upper()), func(): room.sort_by(id), UI.CARD, 60, 18)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_to_group("tut:sort_" + id)
		row.add_child(b)
	top.add_child(row)
	if not Game.deliveries.is_empty():
		top.add_child(state_line({"text": tr("ST_COMING").format({"n": Game.deliveries.size()}), "color": UI.WARN, "icon": "truck"}, 18))
	if room == null:
		room = Room.new()
		room.set("main", main)
		scroller.get_parent().add_child(room)
		room.details.connect(func(inst): show_part(inst))
		room.pc_picked.connect(func(pc): sell_pc_sheet(pc))
		room.pc_to_bench.connect(func(pc):
			Game.put_on_bench(pc)
			main.refresh_world()
			main.open_panel("bench"))
		room.to_bench.connect(main.bring_to_bench)
	else:
		if room.holding():
			room.drop_held()
		room.fill()


func title() -> String:
	return "SH_DOCK_STORE"


func subtitle() -> String:
	return tr("SH_PARTS_N").format({"n": Game.inventory.size()})


func watch() -> Array:
	return [Game.inventory_changed, Game.pcs_changed, Game.changed, Game.market_changed]


func build() -> void:
	scroller.visible = as_list
	if not as_list:
		_build_room()
		room.visible = true
		return
	if room != null:
		room.visible = false
	var mine: Array = Game.pcs.filter(func(p): return str(p.get("owner", "")) == "me" and not (p.parts as Dictionary).is_empty())
	if not mine.is_empty() and cat == "":
		body.add_child(section(tr("PH_PCS")))
		for p in mine:
			body.add_child(_pc_row(p))
	if not Game.selling.is_empty() and cat == "":
		body.add_child(section(tr("PT_ON_SALE")))
		for e in Game.selling:
			var ad: Dictionary = e
			var h := UI.hbox(8)
			h.add_child(UI.label(UI.money(int(ad.price)), 22, UI.MONEY, false, UI.font_bold))
			h.add_child(UI.button(tr("PT_BACK"), func():
				Game.unlist(ad)
				mark_dirty(), UI.CARD2, 64, 18))
			body.add_child(part_row(ad.inst, h, func(): pass))
	if Game.inventory.is_empty() and Game.deliveries.is_empty():
		if not mine.is_empty():
			return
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


## One of your computers: tap to sell it, the button puts it on the bench.
func _pc_row(pc: Dictionary) -> Control:
	var t := tap_card(func(): sell_pc_sheet(pc), UI.CARD, 12, 22)
	t.add_to_group("tut:my_pc")
	var h := UI.hbox(14)
	t.add_child(h)
	h.add_child(pc_picture(pc, 116))
	var v := UI.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(Kit.clamp_lines(wrap_label(tr(str(pc.get("name", "PC"))), 22, UI.TEXT, true), 1))
	var specs: Array = []
	for c in ["cpu", "gpu"]:
		if pc.parts.has(c):
			specs.append(Data.short_name(str(pc.parts[c].id)))
	v.add_child(Kit.clamp_lines(wrap_label(" · ".join(specs), 18, UI.MUTED), 2))
	if pc.has("ask"):
		v.add_child(state_line({"text": tr("PH_AD_ON").format({"p": UI.money(int(pc.ask))}), "color": UI.GREEN, "icon": "tag"}, 18))
	if int(pc.uid) == Game.bench_pc:
		h.add_child(UI.badge(tr("PH_ON_TABLE"), UI.MUTED, 18))
	else:
		h.add_child(UI.icon_button("wrench", func():
			Game.put_on_bench(pc)
			main.refresh_world()
			main.open_panel("bench"), UI.CARD2, 80))
	return t
