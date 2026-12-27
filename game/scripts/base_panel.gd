class_name BasePanel
extends Control
## Base of every menu panel (bench, storage, upgrades, phone, settings, map).
## A panel overrides title() (i18n key), accent(), watch() (Game signals) and build(). build() fills `body`
## (scrolling) and may put fixed tabs into `top`; the frame is made once, the content is rebuilt when a
## watched signal fires. Also home of the widgets all panels share (money pill, part rows, part sheet...).
## Public: main, arg, body, scroller, top, sheet, mark_dirty(), rebuild(), tabs(), empty_note(),
## handle_back(), show_part(inst, pc), show_picker(pc, cat).

const Kit := preload("res://scripts/screens/screen_kit.gd")
const M := 14
const DOCK_H := 136.0

var main: Control
var arg: Variant = null
var body: VBoxContainer
var scroller: ScrollContainer
var top: VBoxContainer
var sheet: Dictionary = {}
var _head: Dictionary = {}
var _title_label: Label
var _money_label: Label
var _money_seen := -999999999
var _dirty := false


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
	return true


## True: only the lower part of the screen is covered, the 3D view stays visible above.
func is_sheet() -> bool:
	return false


func sheet_height() -> float:
	return 700.0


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
	var c := accent()
	_head = Kit.header(c.lightened(0.08), Kit.deep(c, 0.46), func(): _back())
	(_head.back as Control).add_to_group("tut:back")
	col.add_child(_head.node)
	var pill := money_pill(Game.money)
	_money_label = pill.get_meta("label")
	_money_seen = Game.money
	(_head.right as VBoxContainer).add_child(pill)
	_title_label = _head.title
	_head_text()
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", M)
	tm.add_theme_constant_override("margin_right", M)
	tm.add_theme_constant_override("margin_top", 10)
	col.add_child(tm)
	top = UI.vbox(8)
	tm.add_child(top)
	var pg := Kit.page(24, 12)
	scroller = pg[0]
	body = pg[1]
	col.add_child(scroller)


func _frame_sheet() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := UI.hbox(12)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = M
	bar.offset_right = -M
	bar.offset_top = M
	add_child(bar)
	var back := UI.icon_button("arrow-left", func(): _back(), UI.CARD, 80, UI.TEXT)
	back.add_to_group("tut:back")
	bar.add_child(back)
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 30, 14, 3))
	tp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label = UI.title(tr(title()), 26)
	tp.add_child(_title_label)
	bar.add_child(tp)
	var sp := UI.spacer()
	bar.add_child(sp)
	var pill := money_pill(Game.money)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_money_label = pill.get_meta("label")
	_money_seen = Game.money
	bar.add_child(pill)
	var panel := PanelContainer.new()
	var sb := UI.box(UI.PANEL, 34, 0)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 12
	sb.content_margin_bottom = 0
	sb.shadow_color = Color(0.06, 0.1, 0.22, 0.22)
	sb.shadow_size = 14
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
	var pg := Kit.page(16, 10)
	scroller = pg[0]
	body = pg[1]
	col.add_child(scroller)


func _head_text() -> void:
	if not _head.is_empty():
		Kit.set_header(_head, tr(title()), subtitle(), 150.0)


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


# ---------------------------------------------------------------- tabs and empty states

## names: Array of [i18n key, icon]. The selected tab is filled with the accent colour.
func tabs(names: Array, current: int, cb: Callable) -> HBoxContainer:
	var row := UI.hbox(8)
	for i in names.size():
		var on := i == current
		var t := tap_card(Callable(), accent() if on else UI.CARD, 6, 18)
		t.custom_minimum_size = Vector2(0, 84)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(2)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		var col := UI.ON_DARK if on else UI.MUTED
		v.add_child(UI.icon(str(names[i][1]), col, 34))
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


func empty_note(key: String, icon_name := "package-open", sub_key := "") -> Control:
	var c := Kit.empty_state(icon_name, accent(), tr(key), tr(sub_key) if sub_key != "" else "")
	body.add_child(c)
	return c


# ---------------------------------------------------------------- shared widgets

static func money_pill(n: int, sz := 22) -> PanelContainer:
	return Kit.pill(UI.money(n), "coins", UI.CARD, UI.MONEY, sz)


static func tap_card(cb: Callable, color := UI.CARD, pad := 12, radius := 22) -> Kit.TapCard:
	var c := Kit.TapCard.new()
	c.add_theme_stylebox_override("panel", UI.shadow_box(color, radius, pad, 3))
	if cb.is_valid():
		c.tapped.connect(cb)
	return c


static func wrap_label(text: String, sz := 19, color := UI.TEXT, bold := false) -> Label:
	var l := UI.label(text, sz, color, true, UI.font_bold if bold else null)
	return l


## A thin, bold section header.
static func section(text: String) -> Label:
	var l := Kit.section(text, 24)
	return l


static func disc(icon_name: String, color: Color, sz := 72) -> PanelContainer:
	return Kit.disc(icon_name, color, sz)


static func client_color(o: Dictionary) -> Color:
	return Color.from_hsv(fposmod(float(o.get("hue", 0.58)), 1.0), 0.6, 0.78)


static func name_color(client: String) -> Color:
	var hue := float(hash(client)) * 0.000137
	if Data.CLIENTS.has(client):
		hue = float(Data.CLIENTS[client].hue)
	return Color.from_hsv(fposmod(hue, 1.0), 0.6, 0.78)


## Clients are ids that double as translation keys (NM_GALYA).
static func who(client: String) -> String:
	return String(TranslationServer.translate(client))


## The name of a fault the player has found: what it looks like under the microscope.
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
	return Kit.stars(n, sz, of)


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


## What the player knows about a part: {text, color, icon}. An unchecked broken part looks like any other.
static func part_state(inst: Dictionary) -> Dictionary:
	var known: bool = inst.get("k", false)
	var broken: bool = inst.get("b", false)
	var f: String = inst.get("f", "")
	if known and broken:
		return {"text": fault_name(f), "color": UI.DANGER, "icon": "triangle-alert"}
	if known:
		return {"text": String(TranslationServer.translate("TESTED_OK")), "color": UI.GREEN, "icon": "circle-check"}
	if inst.get("sus", false):
		return {"text": String(TranslationServer.translate("SUSPECT")), "color": UI.WARN, "icon": "circle-help"}
	if float(inst.get("d", 0.0)) > 0.3:
		return {"text": String(TranslationServer.translate("DIRTY")), "color": UI.WARN, "icon": "wind"}
	if int(inst.get("c", 100)) >= 99:
		return {"text": String(TranslationServer.translate("SH_NEW")), "color": UI.ACCENT, "icon": "sparkles"}
	return {"text": String(TranslationServer.translate("SH_UNCHECKED")), "color": UI.MUTED, "icon": "circle-help"}


## Small icon + word, for one status line.
static func state_line(st: Dictionary, sz := 17) -> HBoxContainer:
	var h := UI.hbox(6)
	h.add_child(UI.icon(str(st.icon), st.color, sz + 3))
	var l := UI.label(str(st.text), sz, (st.color as Color).darkened(0.2), false, UI.font_bold)
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 0
	h.add_child(l)
	return h


static func cond_row(c: int, sz := 18) -> HBoxContainer:
	var h := UI.hbox(10)
	var bar := UI.bar(c / 100.0, UI.cond_color(c), 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	h.add_child(UI.label("%d%%" % c, sz, UI.cond_color(c).darkened(0.2), false, UI.font_bold))
	return h


## One part in a list: picture, name, state; `right` is an optional trailing control. Tapping calls `cb`.
static func part_row(inst: Dictionary, right: Control, cb: Callable) -> Control:
	var t := tap_card(cb, UI.CARD, 10, 20)
	var h := UI.hbox(12)
	t.add_child(h)
	h.add_child(UI.thumb(str(inst.id), 84))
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
		"cool": {"film": true, "fan": true, "order": true, "paste": true}, "ram": {"dual": true},
		"gpu": {"screw": true, "power": true}, "sto": {"cable": true},
		"psu": {"atx": true, "eps": true, "fan_down": true},
	}.get(cat, {})


# ---------------------------------------------------------------- part sheet and part picker

## Details of one part with its actions. `pc` non-empty means the part is installed in that computer.
func show_part(inst: Dictionary, pc: Dictionary = {}) -> void:
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	var cat: String = Game.part(inst).get("cat", "case")
	var head := UI.hbox(14)
	head.add_child(UI.thumb(str(inst.id), 120))
	var hv := UI.vbox(2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	hv.add_child(UI.label(UI.cat_name(cat), 18, UI.MUTED, false, UI.font_bold))
	var n := Kit.section(Data.short_name(str(inst.id)), 26)
	hv.add_child(n)
	var sp: String = Data.spec(str(inst.id))
	if sp != "":
		hv.add_child(wrap_label(sp, 18, UI.MUTED))
	v.add_child(head)
	var card := UI.card(UI.CARD, 14, 20)
	var cv := UI.vbox(8)
	card.add_child(cv)
	var top_row := UI.hbox(8)
	top_row.add_child(UI.label(tr("COND"), 18, UI.MUTED, false, UI.font_bold))
	cv.add_child(top_row)
	cv.add_child(cond_row(int(inst.get("c", 100))))
	var st := part_state(inst)
	var line := state_line(st, 19)
	cv.add_child(line)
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
	add.call(UI.button(tr("SH_INSPECT"), func(): _inspect(inst, pc), UI.ACCENT, 88, 22, "eye"), "inspect")
	if not (Data.REPAIR_METHODS.get(cat, []) as Array).is_empty():
		add.call(UI.button(tr("SH_REPAIR"), func(): _repair(inst), UI.PURPLE, 88, 22, "microscope"), "repair")
	add.call(UI.button(tr("SH_TEST_PART"), func(): _test_part(inst, pc), UI.CARD, 88, 22, "activity"), "testpart")
	if not pc.is_empty():
		add.call(UI.button(tr("SH_REMOVE"), func(): _remove(pc, cat), UI.CARD, 88, 22, "package-open"), "remove")
		add.call(UI.button(tr("SH_REPLACE"), func(): _replace(pc, cat), UI.CARD, 88, 22, "refresh-cw"), "replace")
	else:
		var bench := Game.bench()
		if not bench.is_empty() and not (bench.parts as Dictionary).has(cat) and Game.fit_error(bench, inst) == "":
			add.call(UI.button(tr("SH_INSTALL"), func(): _install(bench, inst, cat), UI.GREEN, 88, 22, "check"), "install")
		if is_clients(inst):
			v.add_child(state_line({"text": tr("SH_CLIENT_PART"), "color": UI.ACCENT_B, "icon": "handshake"}, 18))
		else:
			if cat == "gpu" and Game.tools.has("hotair"):
				add.call(UI.button(tr("SH_SALVAGE"), func(): _ask_salvage(inst), UI.CARD, 88, 20, "cpu"), "")
			var price := sell_price(inst)
			add.call(UI.button(tr("SH_SELL").format({"p": UI.money(price)}), func(): _ask_sell(inst), UI.CARD, 88, 20, "hand-coins"), "")
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD2, 80, 22))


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
		main.dialog(Data.short_name(str(inst.id)), text, [[tr("OK"), func(): show_part(inst, pc), UI.ACCENT]],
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
	var price := sell_price(inst)
	main.dialog(tr("SH_SELL_Q"), "%s\n%s" % [Data.short_name(str(inst.id)), UI.money(price)],
		[[tr("SH_SELL_YES"), func():
			Kit.close_sheet(sheet)
			Game.quick_sell(inst)
			Sfx.play("coin")
			mark_dirty(), UI.GREEN], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "hand-coins")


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
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	v.add_child(Kit.section(tr("SH_PICK").format({"c": UI.cat_name(cat)}), 26))
	var list: Array = []
	for i in Game.inventory:
		if str(Game.part(i).get("cat", "")) == cat:
			list.append(i)
	list.sort_custom(func(a, b): return _pick_rank(a, pc) > _pick_rank(b, pc))
	if list.is_empty():
		v.add_child(Kit.empty_state(UI.CAT_ICONS[cat], UI.CAT_COLORS[cat], tr("SH_PICK_EMPTY"), tr("SH_PICK_EMPTY_D")))
	else:
		var sc := UI.scroll()
		sc.scroll_deadzone = 24
		sc.custom_minimum_size.y = minf(560.0, list.size() * 122.0 + 8.0)
		sc.size_flags_vertical = Control.SIZE_FILL
		var lv := UI.vbox(10)
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(lv)
		v.add_child(sc)
		for i in list:
			var inst: Dictionary = i
			var err: String = Game.fit_error(pc, inst)
			var right: Control
			var known_dud: bool = inst.get("k", false) and inst.get("b", false)
			if err == "":
				right = UI.button(tr("SH_INSTALL"), func(): _install(pc, inst, cat), UI.CARD2 if known_dud else UI.GREEN, 80, 20)
				right.custom_minimum_size = Vector2(150, 80)
				if lv.get_child_count() == 0 and not inst.get("b", false):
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
				note.add_child(UI.label(tr("SH_FROM_THIS_PC"), 17, UI.WARN.darkened(0.25), false, UI.font_bold))
				(row.get_child(0).get_child(1) as VBoxContainer).add_child(note)
			lv.add_child(row)
	var shop := UI.button(tr("SH_BUY_IN_SHOP"), func():
		Kit.close_sheet(sheet)
		if main:
			main.open_panel("phone", {"app": "shop", "cat": cat}), UI.ACCENT, 88, 22, "shopping-cart")
	shop.add_to_group("tut:toshop")
	v.add_child(shop)
	v.add_child(UI.button(tr("CLOSE"), func(): Kit.close_sheet(sheet), UI.CARD2, 80, 22))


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
	var card := UI.card(UI.CARD, 12, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(12)
	v.add_child(h)
	h.add_child(UI.thumb(str(l.id), 92))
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
	var buy := UI.button(tr("SH_BUY_FOR").format({"p": UI.money(int(l.price))}), func(): _buy_used(l), UI.GREEN, 84, 24, "shopping-cart")
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(buy)
	var hg := UI.button(tr("SH_HAGGLE"), func(): _haggle(l), UI.CARD2, 84, 22, "handshake")
	hg.custom_minimum_size.x = 200
	hg.disabled = int(l.get("patience", 0)) <= 0
	bh.add_child(hg)
	if not online and not l.get("checked", false):
		v.add_child(UI.button(tr("SH_CHECK_LISTING"), func():
			Game.check_listing(l)
			Sfx.play("pop")
			mark_dirty(), UI.ACCENT, 80, 22, "scan-search"))
	return card


func _buy_used(l: Dictionary) -> void:
	if Game.buy_listing(l):
		Sfx.play("coin")
		mark_dirty()
	else:
		Sfx.play("bad")


func _haggle(l: Dictionary) -> void:
	var price := int(l.price)
	var buttons: Array = []
	for k in [0.9, 0.8, 0.7]:
		var offer := int(floor(price * float(k)))
		buttons.append([tr("SH_OFFER").format({"p": UI.money(offer)}), func(): _offer(l, offer), UI.CARD2])
	buttons.append([tr("CANCEL"), func(): pass, UI.CARD2])
	main.dialog(tr("SH_HAGGLE_T"), tr("SH_HAGGLE_D").format({"p": UI.money(price)}), buttons, true, "handshake")


func _offer(l: Dictionary, offer: int) -> void:
	var r: Dictionary = Game.haggle(l, offer)
	var price := UI.money(int(r.get("price", 0)))
	match str(r.get("result", "")):
		"accept":
			main.toast(tr("SH_HAGGLE_OK").format({"p": price}), "good")
			Sfx.play("coin")
		"counter":
			main.toast(tr("SH_HAGGLE_COUNTER").format({"p": price}), "info")
			Sfx.play("pop")
		"gone":
			main.toast(tr("SH_GONE"), "warn")
		_:
			main.toast(tr("SH_HAGGLE_NO"), "warn")
			Sfx.play("bad")
	mark_dirty()
