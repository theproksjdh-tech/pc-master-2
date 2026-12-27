extends BasePanel
## The workbench: the order strip (with what is still left to do), the five actions (power, test, clean,
## cables, OS) and the eight part slots of the computer on the bench. The sheet is kept low so the 3D case
## stays visible above it; parts can also be tapped right on the 3D model (open_slot).

const CATS_GRID := ["case", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu"]
const SHEET_H := 540.0
## camera spot in world.gd for each slot
const SPOTS := {"case": "case", "mb": "case", "cpu": "socket", "cool": "socket", "ram": "ram", "gpu": "pcie", "sto": "sto", "psu": "psu"}

var _zoomed := false
var _opened := {}


func title() -> String:
	return "SH_BENCH"


func is_sheet() -> bool:
	return true


func with_dock() -> bool:
	return false


func sheet_height() -> float:
	return SHEET_H


func watch() -> Array:
	return [Game.pcs_changed, Game.inventory_changed, Game.orders_changed, Game.changed]


func _order_of(pc: Dictionary) -> Dictionary:
	var u := int(pc.get("order", -1))
	return Game.find_order(u) if u >= 0 else {}


func build() -> void:
	var pc := Game.bench()
	if pc.is_empty():
		_build_empty()
		return
	_open_case(pc)
	var order := _order_of(pc)
	var issues: Array = Game.deliver_issues(order, pc) if not order.is_empty() else []
	body.add_child(_strip(pc, order, issues))
	body.add_child(_actions(pc, issues))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for cat in CATS_GRID:
		g.add_child(_slot(pc, cat))
	body.add_child(g)


func _process(d: float) -> void:
	super(d)
	# the camera flew to a part for its sheet; fly back once the sheet is gone
	if _zoomed and not Kit.sheet_open(sheet):
		_zoomed = false
		if main.world and main.world.has_method("set_focus"):
			main.world.call("set_focus", true)


## A computer arrives closed: take the side panel off once, so the parts can be seen and tapped.
func _open_case(pc: Dictionary) -> void:
	var u := int(pc.get("uid", -1))
	if _opened.has(u) or not (pc.parts as Dictionary).has("case"):
		return
	_opened[u] = true
	if (pc.flags as Dictionary).get("case", {}).get("panel", false):
		Game.set_flag(pc, "case", "panel", false)
		Sfx.play("screw")


func _strip(pc: Dictionary, order: Dictionary, issues: Array) -> Control:
	var card := UI.card(UI.CARD, 12, 22)
	var col := UI.vbox(8)
	card.add_child(col)
	var h := UI.hbox(12)
	col.add_child(h)
	if order.is_empty():
		h.add_child(disc("pc-case", UI.ACCENT_B, 60))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(wrap_label(tr(str(pc.get("name", "PC"))), 21, UI.TEXT, true))
		v.add_child(wrap_label(tr("SH_OWN_BUILD"), 17, UI.MUTED))
		return card
	var client := str(order.get("client", ""))
	h.add_child(UI.avatar(who(client), name_color(client), 60))
	var v := UI.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label("%s · %s" % [who(client), order_name(str(order.get("type", "repair")))], 20, UI.TEXT, true))
	v.add_child(Kit.clamp_lines(wrap_label(Game.order_symptom(order), 17, UI.MUTED), 2))
	var right := UI.vbox(4)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(right)
	var pay := UI.money(int(order.get("pay", 0)))
	if Game.can_deliver(order, pc):
		var b := UI.button(tr("SH_DELIVER") + "\n+" + pay, func(): main.deliver_order(order, pc), UI.GREEN, 90, 22)
		b.custom_minimum_size = Vector2(170, 90)
		b.add_to_group("tut:deliver")
		right.add_child(b)
	else:
		right.add_child(Kit.pill(pay, "coins", Color("e3f6e9"), UI.MONEY, 22))
		var late := Game.day > int(order.get("deadline", Game.day))
		var due := UI.label(tr("SH_DEADLINE").format({"d": int(order.get("deadline", Game.day))}), 17, UI.DANGER if late else UI.MUTED)
		due.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		right.add_child(due)
	if not issues.is_empty():
		col.add_child(_todo(issues))
	return card


## "Left to do: ..." under the order; tapping lists everything.
func _todo(issues: Array) -> Control:
	var t := tap_card(func(): _todo_list(issues), Color("fff4dc"), 8, 16)
	t.custom_minimum_size.y = 52
	var h := UI.hbox(8)
	t.add_child(h)
	h.add_child(UI.icon("clipboard-list", UI.WARN.darkened(0.15), 28))
	var text := tr("SH_LEFT").format({"t": tr(str(issues[0]))})
	if issues.size() > 1:
		text += " (+%d)" % (issues.size() - 1)
	var l := UI.label(text, 18, UI.TEXT, true, UI.font_bold)
	h.add_child(l)
	h.add_child(UI.icon("chevron-right", UI.MUTED, 28))
	return t


func _todo_list(issues: Array) -> void:
	var lines: Array = []
	for k in issues:
		lines.append("• " + tr(str(k)))
	main.dialog(tr("SH_TODO_T"), "\n".join(lines), [[tr("OK"), func(): pass, UI.ACCENT]], true, "clipboard-list")


func _actions(pc: Dictionary, issues: Array) -> Control:
	var row := UI.hbox(8)
	var needed := {"cables": "ISSUE_CABLES" in issues, "clean": "ISSUE_DIRTY" in issues,
		"os": "ISSUE_VIRUS" in issues or "ISSUE_DRIVERS" in issues}
	var list := [["power", "zap", "SH_A_POWER", UI.GOLD, func(): _power(pc)],
		["test", "activity", "SH_A_TEST", UI.ACCENT, func(): _test(pc)],
		["clean", "wind", "SH_A_CLEAN", UI.ACCENT2, func(): main.start_flow("clean", pc)],
		["cables", "cable", "SH_A_CABLES", UI.PURPLE, func(): main.start_flow("cables", pc)],
		["os", "monitor", "SH_A_OS", UI.GREEN, func(): main.start_flow("os", pc)]]
	for a in list:
		var t := tap_card(a[4], UI.CARD, 4, 20)
		t.custom_minimum_size = Vector2(0, 92)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(3)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		v.add_child(UI.icon(str(a[1]), (a[3] as Color).darkened(0.1), 38))
		var l := UI.label(tr(str(a[2])), 17, UI.TEXT, false, UI.font_bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = 0
		v.add_child(l)
		if needed.get(a[0], false):
			var dot := Control.new()
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.draw.connect(func():
				var p := Vector2(dot.size.x - 16.0, 16.0)
				dot.draw_circle(p, 13.0, Color.WHITE)
				dot.draw_circle(p, 11.0, UI.DANGER)
				dot.draw_string(UI.font_title, p + Vector2(-3.5, 6.5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE))
			t.add_child(dot)
		t.add_to_group("tut:" + str(a[0]))
		row.add_child(t)
	return row


func _slot(pc: Dictionary, cat: String) -> Control:
	var has: bool = (pc.parts as Dictionary).has(cat)
	var t := tap_card(func(): open_slot(cat), UI.CARD if has else Color("e4ebf7"), 6, 18)
	t.custom_minimum_size = Vector2(0, 124)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_to_group("tut:slot:" + cat)
	var v := UI.vbox(2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(v)
	var pic: Control
	if has:
		var inst: Dictionary = pc.parts[cat]
		pic = UI.thumb(str(inst.id), 66)
		var st := part_state(inst)
		var badge := Control.new()
		badge.visible = st.text != tr("SH_UNCHECKED")
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tex: Texture2D = Icons.tex(str(st.icon), 22)
		badge.draw.connect(func():
			var p := Vector2(badge.size.x - 13.0, 13.0)
			badge.draw_circle(p, 15.0, st.color)
			if tex:
				badge.draw_texture_rect(tex, Rect2(p - Vector2(10, 10), Vector2(20, 20)), false, Color.WHITE))
		t.add_child(badge)
	else:
		pic = disc("plus", UI.MUTED, 66)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var n := UI.label(UI.cat_name(cat), 17, UI.TEXT if has else UI.MUTED, true, UI.font_bold)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(Kit.clamp_lines(n, 2))
	return t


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
	body.add_child(Kit.empty_state("wrench", UI.WARN, tr("SH_BENCH_EMPTY"), tr("SH_BENCH_EMPTY_D")))
	for p in Game.pcs:
		var pc: Dictionary = p
		var order := _order_of(pc)
		var t := tap_card(func():
			Game.put_on_bench(pc)
			Sfx.play("snap")
			main.refresh_world(), UI.CARD, 12, 22)
		t.add_to_group("tut:tobench")
		var h := UI.hbox(12)
		t.add_child(h)
		h.add_child(disc("pc-case", UI.ACCENT_B, 68))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		var name := who(str(order.client)) if not order.is_empty() else tr(str(pc.get("name", "PC")))
		v.add_child(wrap_label(name, 21, UI.TEXT, true))
		v.add_child(wrap_label(Game.order_symptom(order) if not order.is_empty() else tr("SH_OWN_BUILD"), 17, UI.MUTED))
		h.add_child(UI.badge(tr("SH_TO_BENCH"), UI.GREEN, 18, "arrow-right"))
		body.add_child(t)
	var build_btn := UI.button(tr("SH_NEW_BUILD"), func():
		Game.start_build()
		main.refresh_world()
		mark_dirty(), UI.ACCENT, 88, 24, "hammer")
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
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	v.add_child(UI.hero_icon(icon_name, color, 110))
	var t := Kit.section(head, 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := UI.label(text, 21, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var pc := Game.bench()
	var order := _order_of(pc)
	var ready := not order.is_empty() and Game.can_deliver(order, pc)
	if ready:
		var d := UI.button(tr("SH_DELIVER") + " +" + UI.money(int(order.get("pay", 0))), func():
			Kit.close_sheet(sheet)
			main.deliver_order(order, pc), UI.GREEN, 96, 26, "hand-coins")
		d.add_to_group("tut:deliver")
		v.add_child(d)
	if offer_test:
		var tb := UI.button(tr("SH_RUN_TEST"), func():
			Kit.close_sheet(sheet)
			var now := Game.bench()
			if not now.is_empty():
				_test(now), UI.ACCENT, 88, 24, "activity")
		tb.add_to_group("tut:test")
		v.add_child(tb)
	var okb := UI.button(tr("OK"), func(): Kit.close_sheet(sheet), UI.CARD2 if offer_test or ready else UI.GREEN, 88, 24)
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
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	var ok: bool = r.get("ok", true) and not r.get("throttle", false)
	v.add_child(UI.hero_icon("gauge", UI.GREEN if ok else UI.DANGER, 96))
	var head := Kit.section(tr("SH_TEST_T"), 28)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var score := UI.title(str(int(r.get("score", 0))), 52, UI.ACCENT_B)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(score)
	var card := UI.card(UI.CARD, 14, 22)
	var cv := UI.vbox(8)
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
			var bar := UI.bar(val, UI.DANGER if val >= 0.9 else (UI.WARN if val > 0.75 else UI.GREEN), 14)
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
