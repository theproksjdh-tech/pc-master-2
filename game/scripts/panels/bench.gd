extends BasePanel
## The workbench. The computer on the table is the interface: hands.gd (over the 3D view) does the work, this panel
## holds what lies around it: a slim tray of tools, a drawer with the player's parts, the small monitor, and a
## header with the client's words and the hand-over. It shows no states and names no faults.
##
## During the guided first order (Phys.guide()) the old helpers stay: a row with power / test / clean / cables,
## a tap on a part opens its sheet, and the guided step jobs run from there.

const Phys := preload("res://scripts/bench/phys.gd")
const Hands := preload("res://scripts/bench/hands.gd")
const Drawer := preload("res://scripts/bench/drawer.gd")
const Monitor := preload("res://scripts/bench/monitor.gd")
const Power := preload("res://scripts/bench/power.gd")
const Held := preload("res://scripts/bench/held.gd")

const TRAY_H := 112.0
const GUIDE_H := 108.0
const EMPTY_H := 548.0
const TOOLS := [["hand", "hand", ""], ["driver", "wrench", ""], ["air", "wind", ""], ["brush", "brush", ""], ["paste", "pipette", ""],
	["wipes", "eraser", ""], ["meter", "gauge", "multimeter"], ["ties", "cable", "ties"]]
## camera spot in world.gd for each slot
const SPOTS := {"case": "case", "mb": "case", "cpu": "socket", "cool": "socket", "ram": "ram", "gpu": "pcie", "sto": "sto", "psu": "psu"}
## what anybody sees by looking at the computer; everything else is only "it does not work right"
const PLAIN_ISSUES := ["ISSUE_DIRTY", "ISSUE_FIND_FAULT", "ISSUE_WEAKER", "ISSUE_PERF", "ISSUE_PERF_CPU", "ISSUE_CORES", "ISSUE_RAM_GB",
	"ISSUE_SSD", "ISSUE_COOLER", "ISSUE_RGB", "ISSUE_QUIET", "ISSUE_NO_PC"]

var hands: Control
var drawer: Control
var power: Node
var monitor: Control
var _zoomed := false
var _opened := {}
var _os_btn: Button
var _info_btn: Button
var _give_btn: Button
var _drawer_btn: Button
var _tool_btns := {}
var _tool := "hand"
var _line: Label                  # one short line over the tray: what just happened, or the guide's hint
var _line_box: PanelContainer
var _line_t := 0.0
var _fit_bar: HBoxContainer
var _proxies := {}
var _pc_uid := -2
var _tools_sig := ""


func is_sheet() -> bool:
	return true


func with_dock() -> bool:
	return false


func sheet_height() -> float:
	if Game.bench().is_empty():
		return EMPTY_H
	return TRAY_H + (GUIDE_H if Phys.guide() else 0.0)


func head_right_w() -> float:
	if Game.bench().is_empty():
		return 140.0
	return 270.0 if _os_btn != null else 180.0


func title() -> String:
	var pc := Game.bench()
	if pc.is_empty():
		return "SH_BENCH"
	var order := _order_of(pc)
	return who(str(order.client)) if not order.is_empty() else tr(str(pc.get("name", "PC")))


## The client's own words.
func subtitle() -> String:
	var pc := Game.bench()
	if pc.is_empty():
		return ""
	var order := _order_of(pc)
	return Game.order_symptom(order) if not order.is_empty() else tr("SH_OWN_BUILD")


func watch() -> Array:
	return [Game.pcs_changed, Game.orders_changed, Game.changed]


func _order_of(pc: Dictionary) -> Dictionary:
	var u := int(pc.get("order", -1))
	return Game.find_order(u) if u >= 0 else {}


func _powered(pc: Dictionary) -> bool:
	return str((main.shell.powered as Dictionary).get(int(pc.uid), "")) == main.tutorial_sig(pc)


# ---------------------------------------------------------------- frame

func _ready() -> void:
	power = Power.new()
	power.world = main.world
	monitor = Monitor.new()
	power.monitor = monitor
	add_child(power)
	super()
	hands = Hands.new()
	hands.main = main
	hands.world = main.world
	hands.power = power
	add_child(hands)
	move_child(hands, 0)
	add_child(monitor)
	drawer = Drawer.new()
	drawer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	drawer.visible = false
	add_child(drawer)
	_build_line()
	_build_fit_bar()
	_drawer_btn = UI.icon_button("package-open", toggle_drawer, UI.CARD, 84, UI.TEXT)
	_drawer_btn.add_to_group("tut:drawer")
	add_child(_drawer_btn)
	hands.say.connect(func(key): say(tr(key)))
	hands.held.connect(func(inst): hold.call_deferred(inst))
	hands.part_tapped.connect(_on_part)
	hands.carry_changed.connect(_on_carry)
	hands.worked.connect(mark_dirty)
	power.noticed.connect(func(key): say(tr(key)))
	monitor.opened.connect(func():
		var pc := Game.bench()
		if not pc.is_empty() and (pc.parts as Dictionary).has("sto"):
			main.start_flow("os", pc))
	drawer.taken.connect(func(inst, at):
		drawer.modulate.a = 0.0
		_drawer_btn.visible = false
		hands.take(inst, at))
	drawer.moved.connect(hands.carry_to)
	drawer.dropped.connect(func(at):
		drawer.modulate.a = 1.0
		_drawer_btn.visible = true
		hands.carry_drop(at)
		drawer.visible = hands.carrying().is_empty())
	drawer.opened.connect(hold)
	drawer.panel_picked.connect(func(id):
		var t: Dictionary = hands.thing(id)
		if not t.is_empty():
			hands.call("_do", t))
	if Phys.guide():
		for cat in Data.CATS:
			var c := Control.new()
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.size = Vector2(110, 110)
			c.add_to_group("tut:slot:" + str(cat))
			add_child(c)
			_proxies[cat] = c
	_arrange()


func _build_line() -> void:
	_line_box = PanelContainer.new()
	_line_box.add_theme_stylebox_override("panel", UI.box(Color(UI.DARK, 0.88), 18, 12))
	_line_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line = UI.label("", 20, UI.TEXT, true, UI.font_bold)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line_box.add_child(_line)
	_line_box.visible = false
	add_child(_line_box)


## Shown while a part is held over its place: turn it, or put it back into the drawer.
func _build_fit_bar() -> void:
	_fit_bar = UI.hbox(10)
	_fit_bar.visible = false
	add_child(_fit_bar)
	var t := UI.button(tr("HD_TURN"), func(): hands.turn(), UI.ACCENT, 80, 22, "rotate-ccw")
	t.custom_minimum_size.x = 250
	t.name = "Turn"
	_fit_bar.add_child(t)
	var p := UI.button(tr("HD_PUT_AWAY"), func(): hands.put_away(), UI.CARD2, 80, 22, "package-open")
	p.custom_minimum_size.x = 250
	_fit_bar.add_child(p)


func _on_carry() -> void:
	var c: Dictionary = hands.carrying()
	var waits: bool = not c.is_empty() and c.from != "pc" and (c.stage == "fit" or not (c.placed as Array).is_empty())
	_fit_bar.visible = waits
	(_fit_bar.get_node("Turn") as Control).visible = waits and c.stage == "fit"
	_drawer_btn.visible = c.is_empty()
	if not c.is_empty():
		drawer.modulate.a = 0.0 if c.from != "pc" else 1.0
		if c.from == "pc" or waits:
			drawer.visible = false
			drawer.modulate.a = 1.0


func _arrange() -> void:
	var h := sheet_height()
	var sheet_box := scroller.get_parent().get_parent() as Control
	sheet_box.offset_top = -h
	hands.set("tray_h", h)
	var y := size.y - h
	drawer.position = Vector2(0, y - Drawer.H)
	drawer.size = Vector2(size.x, Drawer.H)
	var base := y - Drawer.H if drawer.visible and drawer.modulate.a > 0.5 else y
	_drawer_btn.position = Vector2(size.x - 98, base - 98)
	_fit_bar.position = Vector2((size.x - _fit_bar.get_combined_minimum_size().x) * 0.5, y - 100)
	_line_box.size = Vector2(minf(560.0, size.x - 160.0), 0)
	_line_box.position = Vector2(24, base - _line_box.size.y - 16 - (100.0 if _fit_bar.visible else 0.0))
	monitor.position = Vector2(M, HEAD_H + float(main.tip_height()) + 10.0)


func _process(d: float) -> void:
	super(d)
	if not is_visible_in_tree():
		return
	# the camera flew to a part for its sheet; fly back once the sheet is gone
	if _zoomed and not Kit.sheet_open(sheet):
		_zoomed = false
		if main.world and main.world.has_method("set_focus"):
			main.world.call("set_focus", true)
			main.reframe()
	_line_t -= d
	var hint := ""
	if Phys.guide() and _line_t <= 0.0 and not Game.bench().is_empty():
		hint = str(hands.get_meta("hint", ""))
		if hint != "":
			_line.text = tr(hint)
	_line_box.visible = _line_t > 0.0 or hint != ""
	_arrange()
	for cat in _proxies:
		var c: Control = _proxies[cat]
		var box: AABB = main.world.part_box(cat)
		c.visible = box.size != Vector3.ZERO and Phys.guide()
		if c.visible:
			c.position = main.world.cam.unproject_position(box.get_center()) - c.size * 0.5


## One line over the tray for a few seconds.
func say(text: String) -> void:
	_line.text = text
	_line_t = 3.0
	_line_box.reset_size()


# ---------------------------------------------------------------- content

func build() -> void:
	var pc := Game.bench()
	var u := int(pc.get("uid", -1))
	if u != _pc_uid:
		if _pc_uid != -2 and power.on:
			power.stop("cut")
		_pc_uid = u
		_tools_sig = ""
	_head_buttons(pc)
	var empty := pc.is_empty()
	if hands != null:
		hands.visible = true
		_drawer_btn.visible = not empty and hands.carrying().is_empty()
		if empty:
			drawer.visible = false
	if empty:
		_build_empty()
		return
	if Phys.guide():
		_open_case(pc)
		body.add_child(_actions(pc, _next_action(pc)))
	body.add_child(_tray())


## Only the guided first order opens the case by itself.
func _open_case(pc: Dictionary) -> void:
	var u := int(pc.get("uid", -1))
	if _opened.has(u) or not (pc.parts as Dictionary).has("case"):
		return
	_opened[u] = true
	if Phys.panel_on(pc):
		Phys.put(pc, "case", "thumbs", 0)
		Game.set_flag.call_deferred(pc, "case", "panel", false)
		Sfx.play("screw")


func _tray() -> Control:
	var row := UI.hbox(8)
	_tool_btns.clear()
	for t in TOOLS:
		var id := str(t[0])
		if str(t[2]) != "" and not Game.tools.has(t[2]):
			continue
		var b := UI.icon_button(str(t[1]), func(): pick_tool(id), UI.CARD2, 78, UI.TEXT)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = tr("HD_T_" + id.to_upper())
		b.add_to_group("tut:tool:" + id)
		row.add_child(b)
		_tool_btns[id] = b
	if not _tool_btns.has(_tool):
		_tool = "hand"
	_paint_tools()
	return row


func pick_tool(id: String) -> void:
	_tool = id
	hands.use(id)
	_paint_tools()
	say(tr("HD_T_" + id.to_upper()))
	_line_t = 1.4


func _paint_tools() -> void:
	for id in _tool_btns:
		var b: Button = _tool_btns[id]
		var fill: Color = UI.ACCENT if id == _tool else UI.CARD2
		UI.color_button(b, fill)
		for c in b.find_children("*", "TextureRect", true, false):
			(c as TextureRect).modulate = UI.ink(fill)


func toggle_drawer() -> void:
	drawer.visible = not drawer.visible
	drawer.modulate.a = 1.0
	Sfx.play("open")


func _head_buttons(pc: Dictionary) -> void:
	for b in [_os_btn, _info_btn, _give_btn]:
		if b != null and is_instance_valid(b):
			b.queue_free()
	_os_btn = null
	_info_btn = null
	_give_btn = null
	if _head.is_empty():
		return
	var pill := _money_label.get_parent().get_parent() as Control
	pill.visible = pc.is_empty()
	if pc.is_empty():
		return
	var box: HBoxContainer = _head.right
	var order := _order_of(pc)
	if Phys.guide() and (pc.parts as Dictionary).has("sto"):
		_os_btn = UI.icon_button("monitor", func(): main.start_flow("os", pc), UI.CARD, 80, UI.TEXT)
		_os_btn.add_to_group("tut:os")
		box.add_child(_os_btn)
	_info_btn = UI.icon_button("clipboard-list", func(): _order_card(pc, order), UI.CARD, 80, UI.TEXT)
	box.add_child(_info_btn)
	var ready: bool = Phys.guide() and not order.is_empty() and Game.can_deliver(order, pc)
	_give_btn = UI.icon_button("handshake" if not order.is_empty() else "hand-coins", func(): _hand_over(pc, order),
		UI.GREEN if ready else UI.CARD, 80, UI.ink(UI.GREEN) if ready else UI.TEXT)
	_give_btn.add_to_group("tut:deliver")
	box.add_child(_give_btn)
	_head_text()


## What the client said and what was agreed, nothing about what is wrong.
func _order_card(pc: Dictionary, order: Dictionary) -> void:
	var lines: Array = []
	if order.is_empty():
		lines.append(tr("SH_OWN_BUILD"))
	else:
		lines.append(Game.order_symptom(order))
		var req: String = Game.order_requirement(order)
		if req != "":
			lines.append(req)
		lines.append(UI.money(int(order.get("pay", 0))))
	var names: Array = []
	for cat in Data.CATS:
		if (pc.parts as Dictionary).has(cat) and (not Phys.panel_on(pc) or cat == "case"):
			names.append(Data.short_name(str(pc.parts[cat].id)))
	lines.append("\n".join(names))
	main.dialog(title() if order.is_empty() else who(str(order.client)), "\n\n".join(lines), [[tr("OK"), func(): pass, UI.CARD2]], true, "clipboard-list")


func _hand_over(pc: Dictionary, order: Dictionary) -> void:
	if order.is_empty():
		if Game.post_check(Phys.contact_view(pc)).get("ok", false):
			_ask_sell_pc(pc)
		else:
			main.toast(tr("SH_SELL_PC_NEEDS"), "warn")
		return
	var issues: Array = Game.deliver_issues(order, pc)
	if Phys.guide():
		if issues.is_empty():
			_deliver(order, pc)
		else:
			_todo_list(issues)
		return
	var seen: Array = []
	var vague: bool = (Phys.contact_view(pc).parts as Dictionary).size() < (pc.parts as Dictionary).size()
	for k in issues:
		var key := str(k)
		if key == "ISSUE_CABLES":
			seen.append(tr("HD_O_CABLES"))
		elif key in PLAIN_ISSUES or key.begins_with("ISSUE_NO_"):
			seen.append(tr(key))
		else:
			vague = true
	if vague:
		seen.append(tr("HD_O_TRY"))
	if not seen.is_empty():
		main.dialog(tr("HD_O_NOT"), "\n".join(seen), [[tr("OK"), func(): pass, UI.CARD2]], true, "handshake")
		return
	if Phys.has(pc, "case") and (not Phys.panel_on(pc) or not Phys.on(pc, "case", "back", true)):
		main.dialog(tr("HD_O_OPEN"), "", [[tr("HD_O_ANYWAY"), func(): _deliver(order, pc), UI.CARD2], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "pc-case")
		return
	_deliver(order, pc)


func _deliver(order: Dictionary, pc: Dictionary) -> void:
	power.stop("button")
	main.deliver_order(order, pc)


func _todo_list(issues: Array) -> void:
	var lines: Array = []
	for k in issues:
		lines.append("• " + tr(str(k)))
	main.dialog(tr("SH_TODO_T"), "\n".join(lines), [[tr("OK"), func(): pass, UI.GREEN]], true, "clipboard-list")


func _ask_sell_pc(pc: Dictionary) -> void:
	var price: int = Game.pc_value(pc)
	main.dialog(tr("SH_SELL_PC_Q"), "%s\n%s" % [tr(str(pc.get("name", "PC"))), UI.money(price)],
		[[tr("SH_SELL_YES"), func():
			Game.sell_pc(pc)
			Sfx.play("coin")
			main.refresh_world()
			mark_dirty(), UI.GREEN], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "hand-coins")


# ---------------------------------------------------------------- parts

## A tap on an installed part: its printed name; during the guided order its sheet.
func _on_part(cat: String) -> void:
	var pc := Game.bench()
	if not (pc.parts as Dictionary).has(cat):
		return
	if Phys.guide():
		open_slot(cat)
		return
	say(Data.short_name(str(pc.parts[cat].id)))


## The part is held up close (from the computer or from the drawer).
func hold(inst: Dictionary) -> void:
	drawer.visible = false
	var pc := Game.bench()
	var cat := str(Data.parts[inst.id].cat)
	main.run_minigame(Held, func(g: Control):
		g.set("world", main.world)
		g.set("inst", inst)
		g.set("can_fit", not pc.is_empty() and not (pc.parts as Dictionary).has(cat)), _held_done.bind(inst))


func _held_done(what: Variant, inst: Dictionary) -> void:
	match str(what):
		"fit":
			hands.call_deferred("offer", inst)
		"repair":
			main.repair(inst)
		_:
			Sfx.play("box")
			main.world.call("set_focus", true)


## Opens the sheet of an installed part or the picker of an empty slot (also used by taps on the 3D model).
func open_slot(cat: String) -> void:
	var pc := Game.bench()
	if pc.is_empty():
		return
	if (pc.parts as Dictionary).has(cat):
		if main.world and main.world.has_method("focus_spot"):
			main.world.call("focus_spot", str(SPOTS.get(cat, "case")), 0.6)
			_zoomed = true
		show_part(pc.parts[cat], pc)
	else:
		show_picker(pc, cat)


# ---------------------------------------------------------------- empty bench

func _build_empty() -> void:
	var head := UI.hbox(12)
	head.add_child(disc("wrench", UI.TEXT, 64))
	var hv := UI.vbox(2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_child(wrap_label(tr("SH_BENCH_EMPTY"), 24, UI.TEXT, true))
	hv.add_child(wrap_label(tr("SH_BENCH_EMPTY_D"), 18, UI.MUTED))
	head.add_child(hv)
	body.add_child(head)
	var first := true
	for p in Game.pcs:
		var pc: Dictionary = p
		var order := _order_of(pc)
		var t := tap_card(func():
			Game.put_on_bench(pc)
			Sfx.play("snap")
			main.refresh_world(), UI.CARD, 10, 22)
		var h := UI.hbox(12)
		t.add_child(h)
		var case_part: Dictionary = (pc.parts as Dictionary).get("case", {})
		var pic := part_picture(str(case_part.get("id", "")), "case", 96) if not case_part.is_empty() else _plus(96)
		pic.custom_minimum_size.x = 96
		h.add_child(pic)
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		var name := who(str(order.client)) if not order.is_empty() else tr(str(pc.get("name", "PC")))
		v.add_child(wrap_label(name, 21, UI.TEXT, true))
		v.add_child(Kit.clamp_lines(wrap_label(Game.order_symptom(order) if not order.is_empty() else tr("SH_OWN_BUILD"), 17, UI.MUTED), 2))
		var go := disc("arrow-right", UI.ink(UI.GREEN) if first else UI.TEXT, 64)
		if first:
			go.add_theme_stylebox_override("panel", UI.box(UI.GREEN, 20, 0))
			t.add_to_group("tut:tobench")
		h.add_child(go)
		body.add_child(t)
		first = false
	var build_btn := UI.button(tr("SH_NEW_BUILD"), func():
		Game.start_build()
		main.refresh_world()
		mark_dirty(), UI.GREEN if Game.pcs.is_empty() else UI.CARD2, 88, 24, "hammer")
	build_btn.add_to_group("tut:newbuild")
	body.add_child(build_btn)


# ---------------------------------------------------------------- the guided first order

## The one action that moves the guided job forward ("" when it is a part or the hand-over).
func _next_action(pc: Dictionary) -> String:
	var order := _order_of(pc)
	if order.is_empty() or Game.can_deliver(order, pc):
		return ""
	var issues: Array = Game.deliver_issues(order, pc)
	if "ISSUE_CABLES" in issues:
		return "cables"
	if "ISSUE_DIRTY" in issues:
		return "clean"
	for cat in pc.parts:
		if pc.parts[cat].get("k", false) and pc.parts[cat].get("b", false):
			return ""
	return "" if _powered(pc) else "power"


func _actions(pc: Dictionary, next: String) -> Control:
	var row := UI.hbox(10)
	var list := [["power", "zap", "SH_A_POWER", func(): _power(pc)],
		["test", "activity", "SH_A_TEST", func(): _test(pc)],
		["clean", "wind", "SH_A_CLEAN", func(): main.start_flow("clean", pc)],
		["cables", "cable", "SH_A_CABLES", func(): main.start_flow("cables", pc)]]
	for a in list:
		var on := str(a[0]) == next
		var fill: Color = UI.GREEN if on else UI.CARD2
		var t := tap_card(a[3], fill, 4, 20)
		t.custom_minimum_size = Vector2(0, 92)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(3)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		v.add_child(UI.icon(str(a[1]), UI.ink(fill), 36))
		var l := UI.label(tr(str(a[2])), 18, UI.ink(fill), false, UI.font_bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = 0
		v.add_child(l)
		t.add_to_group("tut:" + str(a[0]))
		row.add_child(t)
	return row


func _plus(sz: int) -> Control:
	var c := CenterContainer.new()
	c.custom_minimum_size = Vector2(0, sz)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(UI.icon("plus", UI.MUTED, 44))
	return c


func _reason(r: Dictionary) -> String:
	var key := str(r.get("reason", ""))
	if key == "" or key == "POST_OK":
		return tr("SH_POST_OK_D")
	return tr(key)


## Power with the verdict sheet of the guided order. Without the guide the button on the case is pressed instead.
func _power(pc: Dictionary) -> void:
	if not power.on:
		power.press(pc)
	(main.shell.powered as Dictionary)[int(pc.uid)] = main.tutorial_sig(pc)
	if not Phys.guide():
		return
	await get_tree().create_timer(0.4).timeout
	if not is_inside_tree():
		return
	var r: Dictionary = Game.post_check(pc)
	var ok: bool = r.get("ok", false)
	var fine: bool = ok and str(r.get("reason", "")) in ["POST_OK", ""]
	_result_sheet("zap" if ok else "zap-off", UI.GREEN if fine else (UI.WARN if ok else UI.DANGER),
		tr("SH_POST_OK") if ok else tr("SH_POST_NO"), _reason(r), ok)
	mark_dirty()


func _result_sheet(icon_name: String, color: Color, head: String, text: String, offer_test: bool) -> void:
	var v := new_sheet()
	v.add_child(UI.hero_icon(icon_name, color, 110))
	var t := Kit.section(head, 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := UI.label(text, 21, UI.MUTED, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var pc := Game.bench()
	var order := _order_of(pc)
	var ready := not order.is_empty() and Game.can_deliver(order, pc)
	if ready:
		var d := UI.button("%s   %s" % [tr("SH_DELIVER"), UI.money(int(order.get("pay", 0)))], func():
			Kit.close_sheet(sheet)
			main.deliver_order(order, pc), UI.GREEN, 96, 28)
		d.add_to_group("tut:deliver")
		v.add_child(d)
	if offer_test:
		var tb := UI.button(tr("SH_RUN_TEST"), func():
			Kit.close_sheet(sheet)
			var now := Game.bench()
			if not now.is_empty():
				_test(now), UI.CARD2, 88, 24, "activity")
		tb.add_to_group("tut:test")
		v.add_child(tb)
	var okb := UI.button(tr("OK"), func(): Kit.close_sheet(sheet), UI.CARD2 if ready else UI.GREEN, 88, 24)
	okb.add_to_group("tut:ok")
	v.add_child(okb)


func _test(pc: Dictionary) -> void:
	var chk: Dictionary = Game.post_check(pc)
	if not chk.get("ok", false):
		main.toast(tr("SH_TEST_NEEDS_BOOT"), "warn")
		Sfx.play("bad")
		return
	var r: Dictionary = Game.run_bench(pc)
	(main.shell.powered as Dictionary)[int(pc.uid)] = main.tutorial_sig(pc)
	var v := new_sheet()
	var head := Kit.section(tr("SH_TEST_T"), 28)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var score := UI.title(str(int(r.get("score", 0))), 60, UI.TEXT)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(score)
	var card := UI.card(UI.CARD, 14, 22)
	var cv := UI.vbox(10)
	card.add_child(cv)
	for row in [["SH_T_FPS", "%d" % int(r.get("fps", 0)), -1.0],
			["SH_T_CPU", "%d °C" % int(r.get("temp", 0)), float(r.get("temp", 0)) / 100.0],
			["SH_T_GPU", "%d °C" % int(r.get("gpu_temp", 0)), float(r.get("gpu_temp", 0)) / 100.0]]:
		var h := UI.hbox(10)
		var nm := UI.label(tr(str(row[0])), 19, UI.MUTED, false, UI.font_bold)
		nm.custom_minimum_size.x = 180
		h.add_child(nm)
		var val: float = row[2]
		if val > 0.0:
			var bar := UI.bar(val, UI.DANGER if val >= 0.9 else (UI.WARN if val > 0.75 else UI.ACCENT), 14)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(bar)
		else:
			h.add_child(UI.spacer())
		h.add_child(UI.label(str(row[1]), 20, UI.TEXT, false, UI.font_bold))
		cv.add_child(h)
	v.add_child(card)
	var bad: Array = []
	for f in [["throttle", "SH_T_THROTTLE"], ["reboot", "SH_T_REBOOT"], ["artifacts", "SH_T_ARTIFACTS"], ["virus", "SH_T_VIRUS"]]:
		if r.get(f[0], false):
			bad.append(tr(str(f[1])))
	if not r.get("has_driver", true):
		bad.append(tr("SH_T_NODRV"))
	var verdict := UI.label(", ".join(bad) if not bad.is_empty() else tr("SH_T_GOOD"), 21, UI.DANGER if not bad.is_empty() else UI.GREEN, true, UI.font_bold)
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(verdict)
	var okb := UI.button(tr("OK"), func(): Kit.close_sheet(sheet), UI.GREEN, 88, 24)
	okb.add_to_group("tut:ok")
	v.add_child(okb)
	Sfx.play("pop")
	mark_dirty()
