extends BasePanel
## The workbench: the open computer fills the upper part of the screen (a callout names what is wrong), below
## it four actions, the eight part slots with their real pictures and status dots, and one main button that
## hands the order over (or sells an own build). Parts can also be tapped on the 3D model (open_slot).

const CATS_GRID := ["case", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu"]
const SHEET_H := 548.0
## camera spot in world.gd for each slot
const SPOTS := {"case": "case", "mb": "case", "cpu": "socket", "cool": "socket", "ram": "ram", "gpu": "pcie", "sto": "sto", "psu": "psu"}
const OS_ISSUES := ["ISSUE_VIRUS", "ISSUE_DRIVERS", "POST_NO_OS"]

var _zoomed := false
var _opened := {}
var _callout: Control
var _os_btn: Button


func is_sheet() -> bool:
	return true


func with_dock() -> bool:
	return false


func sheet_height() -> float:
	return SHEET_H


## The operating system button lives in the header: it needs a drive.
func head_right_w() -> float:
	return 232.0 if _has_drive() else 140.0


func _has_drive() -> bool:
	var pc := Game.bench()
	return not pc.is_empty() and (pc.parts as Dictionary).has("sto")


func title() -> String:
	var pc := Game.bench()
	if pc.is_empty():
		return "SH_BENCH"
	var order := _order_of(pc)
	return who(str(order.client)) if not order.is_empty() else tr(str(pc.get("name", "PC")))


func subtitle() -> String:
	var pc := Game.bench()
	if pc.is_empty():
		return ""
	var order := _order_of(pc)
	return Game.order_symptom(order) if not order.is_empty() else tr("SH_OWN_BUILD")


func watch() -> Array:
	return [Game.pcs_changed, Game.inventory_changed, Game.orders_changed, Game.changed]


func _order_of(pc: Dictionary) -> Dictionary:
	var u := int(pc.get("order", -1))
	return Game.find_order(u) if u >= 0 else {}


func _powered(pc: Dictionary) -> bool:
	return str((main.shell.powered as Dictionary).get(int(pc.uid), "")) == main.tutorial_sig(pc)


func build() -> void:
	if _callout != null and is_instance_valid(_callout):
		_callout.queue_free()
	_callout = null
	var pc := Game.bench()
	if pc.is_empty():
		_os_button("")
		_build_empty()
		return
	_open_case(pc)
	var order := _order_of(pc)
	var issues: Array = Game.deliver_issues(order, pc) if not order.is_empty() else []
	var ready: bool = not order.is_empty() and Game.can_deliver(order, pc)
	var next := _next_action(pc, issues, ready)
	_os_button(next)
	body.add_child(_actions(pc, next))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	for cat in CATS_GRID:
		g.add_child(_slot(pc, cat))
	body.add_child(g)
	body.add_child(_main_button(pc, order, issues, ready))
	_make_callout(pc, order, issues, ready)


func _process(d: float) -> void:
	super(d)
	# the camera flew to a part for its sheet; fly back once the sheet is gone
	if _zoomed and not Kit.sheet_open(sheet):
		_zoomed = false
		if main.world and main.world.has_method("set_focus"):
			main.world.call("set_focus", true)
			main.reframe()
	if _callout != null and is_instance_valid(_callout):
		_callout.position = Vector2(M, HEAD_H + float(main.tip_height()) + 10.0)


## A computer arrives closed: take the side panel off once, so the parts can be seen and tapped.
func _open_case(pc: Dictionary) -> void:
	var u := int(pc.get("uid", -1))
	if _opened.has(u) or not (pc.parts as Dictionary).has("case"):
		return
	_opened[u] = true
	if (pc.flags as Dictionary).get("case", {}).get("panel", false):
		Game.set_flag(pc, "case", "panel", false)
		Sfx.play("screw")


func _os_button(next: String) -> void:
	if _os_btn != null and is_instance_valid(_os_btn):
		_os_btn.queue_free()
	_os_btn = null
	if _head.is_empty() or not _has_drive():
		return
	var on := next == "os"
	_os_btn = UI.icon_button("monitor", func():
		var pc := Game.bench()
		if not pc.is_empty():
			main.start_flow("os", pc), UI.GREEN if on else UI.CARD, 80, UI.ink(UI.GREEN) if on else UI.TEXT)
	_os_btn.add_to_group("tut:os")
	var box: HBoxContainer = _head.right
	box.add_child(_os_btn)
	box.move_child(_os_btn, 0)


# ---------------------------------------------------------------- callout over the 3D view

func _make_callout(pc: Dictionary, order: Dictionary, issues: Array, ready: bool) -> void:
	var text := ""
	var fill := UI.DANGER
	var icon_name := "triangle-alert"
	var os_step := false
	var bad_cat := ""
	for cat in CATS_GRID:
		var inst: Dictionary = (pc.parts as Dictionary).get(cat, {})
		if not inst.is_empty() and inst.get("k", false) and inst.get("b", false):
			text = "%s: %s" % [UI.cat_name(cat), fault_name(str(inst.get("f", "")))]
			bad_cat = str(cat)
			break
	if text == "" and ready:
		text = tr("SH_READY")
		fill = UI.CARD
		icon_name = "circle-check"
	elif text == "" and not issues.is_empty():
		var key := str(issues[0])
		text = tr(key)
		if issues.size() > 1:
			text += " (+%d)" % (issues.size() - 1)
		os_step = key in OS_ISSUES
		fill = UI.CARD2 if key == "ISSUE_FIND_FAULT" else UI.DANGER
		icon_name = "monitor" if os_step else ("search" if key == "ISSUE_FIND_FAULT" else "triangle-alert")
	if text == "":
		return
	var t := tap_card(func():
		if os_step:
			main.start_flow("os", pc)
		elif bad_cat != "":
			open_slot(bad_cat)
		elif not issues.is_empty():
			_todo_list(issues), fill, 0, 22)
	t.mouse_filter = Control.MOUSE_FILTER_STOP
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	t.add_child(m)
	var h := UI.hbox(10)
	m.add_child(h)
	var ink: Color = UI.TEXT if fill == UI.CARD else UI.ink(fill)
	var ic := UI.icon(icon_name, UI.GREEN if icon_name == "circle-check" else ink, 28)
	h.add_child(ic)
	var l := UI.label(text, 19, ink, false, UI.font_bold)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var w := UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	if w > 590.0:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 590
	h.add_child(l)
	t.custom_minimum_size.y = 56
	_callout = t
	add_child(t)
	move_child(t, 0)
	t.position = Vector2(M, HEAD_H + float(main.tip_height()) + 10.0)


func _todo_list(issues: Array) -> void:
	var lines: Array = []
	for k in issues:
		lines.append("• " + tr(str(k)))
	main.dialog(tr("SH_TODO_T"), "\n".join(lines), [[tr("OK"), func(): pass, UI.GREEN]], true, "clipboard-list")


# ---------------------------------------------------------------- actions, slots, main button

## The one action that moves the job forward ("" when it is a part or the hand-over).
func _next_action(pc: Dictionary, issues: Array, ready: bool) -> String:
	if ready:
		return ""
	if "ISSUE_CABLES" in issues:
		return "cables"
	if "ISSUE_DIRTY" in issues:
		return "clean"
	for cat in pc.parts:
		var inst: Dictionary = pc.parts[cat]
		if inst.get("k", false) and inst.get("b", false):
			return ""
	if _powered(pc) or not (pc.parts as Dictionary).has("mb"):
		for k in OS_ISSUES:
			if k in issues:
				return "os"
		return ""
	return "power"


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


func _slot(pc: Dictionary, cat: String) -> Control:
	var has: bool = (pc.parts as Dictionary).has(cat)
	var inst: Dictionary = pc.parts[cat] if has else {}
	var st: Dictionary = part_state(inst) if has else {}
	var broken: bool = has and st.mark == "bad"
	var t := tap_card(func(): open_slot(cat), UI.PLATE if has else UI.CARD, 4, 18)
	if broken:
		t.add_theme_stylebox_override("panel", UI.box(UI.PLATE, 18, 4, UI.DANGER, 3))
	t.custom_minimum_size = Vector2(0, 150)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_to_group("tut:slot:" + cat)
	var v := UI.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(v)
	v.add_child(part_picture(str(inst.id), cat, 104) if has else _plus(104))
	var n := UI.label(UI.cat_name(cat), 17, UI.TEXT if has else UI.MUTED, false, UI.font_bold)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.custom_minimum_size.x = 0
	v.add_child(n)
	if has:
		t.add_child(_dot(str(st.mark)))
	return t


func _plus(sz: int) -> Control:
	var c := CenterContainer.new()
	c.custom_minimum_size = Vector2(0, sz)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(UI.icon("plus", UI.MUTED, 44))
	return c


## Status dot in the corner: the shape says it too (tick, exclamation, question), not only the colour.
func _dot(mark: String) -> Control:
	var d := Control.new()
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill: Color = {"bad": UI.DANGER, "ok": UI.GREEN, "warn": UI.WARN, "dirty": UI.WARN, "new": UI.ACCENT}.get(mark, UI.MUTED)
	var tex: Texture2D = null
	var name: String = {"bad": "", "ok": "check", "warn": "", "dirty": "wind", "new": "sparkles"}.get(mark, "")
	if name != "":
		tex = Icons.tex(name, 36)
	var glyph: String = {"bad": "!", "warn": "?"}.get(mark, "")
	var r := 12.0 if mark != "" else 7.0
	d.draw.connect(func():
		var p := Vector2(d.size.x - 13.0, 13.0)
		d.draw_circle(p, r, fill)
		if tex:
			d.draw_texture_rect(tex, Rect2(p - Vector2(9, 9), Vector2(18, 18)), false, UI.ink(fill))
		elif glyph != "":
			var w := UI.font_bold.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			d.draw_string(UI.font_bold, p + Vector2(-w * 0.5, 6.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.ink(fill)))
	return d


func _main_button(pc: Dictionary, order: Dictionary, issues: Array, ready: bool) -> Button:
	if not order.is_empty():
		var text := "%s   %s" % [tr("SH_DELIVER"), UI.money(int(order.get("pay", 0)))]
		if ready:
			var b := UI.button(text, func(): main.deliver_order(order, pc), UI.GREEN, 88, 28)
			b.add_to_group("tut:deliver")
			return b
		return UI.button(text, func(): _todo_list(issues), UI.CARD2, 88, 26, "lock")
	var works: bool = Game.post_check(pc).get("ok", false)
	var price: int = Game.pc_value(pc)
	if works:
		return UI.button(tr("SH_SELL_PC").format({"p": UI.money(price)}), func(): _ask_sell_pc(pc), UI.GREEN, 88, 28, "hand-coins")
	return UI.button(tr("SH_SELL_PC").format({"p": UI.money(price)}),
		func(): main.toast(tr("SH_SELL_PC_NEEDS"), "warn"), UI.CARD2, 88, 26, "lock")


func _ask_sell_pc(pc: Dictionary) -> void:
	var price: int = Game.pc_value(pc)
	main.dialog(tr("SH_SELL_PC_Q"), "%s\n%s" % [tr(str(pc.get("name", "PC"))), UI.money(price)],
		[[tr("SH_SELL_YES"), func():
			Game.sell_pc(pc)
			Sfx.play("coin")
			main.refresh_world()
			mark_dirty(), UI.GREEN], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "hand-coins")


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


# ---------------------------------------------------------------- power and test

func _reason(r: Dictionary) -> String:
	var key := str(r.get("reason", ""))
	if key == "" or key == "POST_OK":
		return tr("SH_POST_OK_D")
	return tr(key)


func _power(pc: Dictionary) -> void:
	var surge: String = Game.power_surge(pc)
	var r: Dictionary = Game.post_check(pc)
	(main.shell.powered as Dictionary)[int(pc.uid)] = main.tutorial_sig(pc)
	var ok: bool = r.get("ok", false)
	if main.world and main.world.has_method("set_power"):
		main.world.call("set_power", ok)
	Sfx.play("power" if ok else "bad")
	Sfx.vibrate(30 if ok else 80)
	var text := _reason(r)
	if surge != "":
		text = tr("SH_SURGE_D").format({"c": UI.cat_name(surge)}) + "\n" + text
		if main.world and main.world.has_method("surge_fx"):
			main.world.call("surge_fx")
	var fine: bool = ok and str(r.get("reason", "")) in ["POST_OK", ""]
	_result_sheet("zap" if ok else "zap-off", UI.GREEN if fine else (UI.WARN if ok else UI.DANGER),
		tr("SH_POST_OK") if ok else tr("SH_POST_NO"), text, ok)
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
