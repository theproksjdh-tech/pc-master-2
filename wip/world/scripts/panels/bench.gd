extends BasePanel
## The workbench: the order strip, the five actions (power, test, clean, cables, OS) and the eight part
## slots of the computer on the bench. The 3D view (or the placeholder) stays visible above.

const CATS_GRID := ["case", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu"]


func title() -> String:
	return "SH_BENCH"


func is_sheet() -> bool:
	return true


func with_dock() -> bool:
	return false


func sheet_height() -> float:
	return 724.0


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
	var order := _order_of(pc)
	body.add_child(_strip(pc, order))
	body.add_child(_actions(pc))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for cat in CATS_GRID:
		g.add_child(_slot(pc, cat))
	body.add_child(g)


func _strip(pc: Dictionary, order: Dictionary) -> Control:
	var card := UI.card(UI.CARD, 12, 22)
	var h := UI.hbox(12)
	card.add_child(h)
	if order.is_empty():
		h.add_child(disc("pc-case", UI.ACCENT_B, 64))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(wrap_label(str(pc.get("name", "PC")), 21, UI.TEXT, true))
		v.add_child(wrap_label(tr("SH_OWN_BUILD"), 17, UI.MUTED))
		return card
	var who := str(order.get("client", ""))
	h.add_child(UI.avatar(who, client_color(order), 64))
	var v := UI.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label("%s · %s" % [who, order_name(str(order.get("type", "repair")))], 20, UI.TEXT, true))
	var sym := wrap_label(Game.order_symptom(order), 17, UI.MUTED)
	v.add_child(Kit.clamp_lines(sym, 2))
	var sub := wrap_label(tr("SH_DEADLINE").format({"d": int(order.get("deadline", Game.day))}), 17,
		UI.DANGER if Game.day > int(order.get("deadline", Game.day)) else UI.MUTED)
	v.add_child(sub)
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
	return card


func _actions(pc: Dictionary) -> Control:
	var row := UI.hbox(8)
	var list := [["power", "zap", "SH_A_POWER", UI.GOLD, func(): _power(pc)],
		["test", "activity", "SH_A_TEST", UI.ACCENT, func(): _test(pc)],
		["clean", "wind", "SH_A_CLEAN", UI.ACCENT2, func(): main.start_flow("clean", pc)],
		["cables", "cable", "SH_A_CABLES", UI.PURPLE, func(): main.start_flow("cables", pc)],
		["os", "monitor", "SH_A_OS", UI.GREEN, func(): main.start_flow("os", pc)]]
	for a in list:
		var t := tap_card(a[4], UI.CARD, 4, 20)
		t.custom_minimum_size = Vector2(0, 96)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(3)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		v.add_child(UI.icon(str(a[1]), (a[3] as Color).darkened(0.1), 40))
		var l := UI.label(tr(str(a[2])), 17, UI.TEXT, false, UI.font_bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = 0
		v.add_child(l)
		t.add_to_group("tut:" + str(a[0]))
		row.add_child(t)
	return row


func _slot(pc: Dictionary, cat: String) -> Control:
	var has: bool = (pc.parts as Dictionary).has(cat)
	var t := tap_card(func(): _open_slot(cat), UI.CARD if has else Color("e4ebf7"), 8, 20)
	t.custom_minimum_size = Vector2(0, 100)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_to_group("tut:slot:" + cat)
	var h := UI.hbox(10)
	t.add_child(h)
	if has:
		var inst: Dictionary = pc.parts[cat]
		h.add_child(UI.thumb(str(inst.id), 72))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		var n := wrap_label(Data.short_name(str(inst.id)), 18, UI.TEXT, true)
		v.add_child(Kit.clamp_lines(n, 2))
		v.add_child(state_line(part_state(inst)))
	else:
		var d := disc("plus", UI.MUTED, 72)
		h.add_child(d)
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(wrap_label(UI.cat_name(cat), 18, UI.MUTED, true))
		v.add_child(wrap_label(tr("SH_EMPTY_SLOT"), 17, UI.MUTED))
	return t


func _open_slot(cat: String) -> void:
	var pc := Game.bench()
	if pc.is_empty():
		return
	if (pc.parts as Dictionary).has(cat):
		if main.world and main.world.has_method("focus_spot"):
			main.world.call("focus_spot", cat, 0.55)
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
		v.add_child(wrap_label(str(order.get("client", pc.get("name", "PC"))), 21, UI.TEXT, true))
		v.add_child(wrap_label(Game.order_symptom(order) if not order.is_empty() else tr("SH_OWN_BUILD"), 17, UI.MUTED))
		h.add_child(UI.badge(tr("SH_TO_BENCH"), UI.GREEN, 18, "arrow-right"))
		body.add_child(t)
	body.add_child(UI.button(tr("SH_NEW_BUILD"), func():
		Game.start_build()
		main.refresh_world()
		mark_dirty(), UI.ACCENT, 88, 24, "hammer"))


# ---------------------------------------------------------------- power and test

func _reason(r: Dictionary) -> String:
	if r.get("ok", false):
		if r.get("cmos_err", false):
			return tr("SH_POST_CMOS")
		if r.get("fan_error", false):
			return tr("SH_POST_FAN")
		if r.get("slow", false):
			return tr("SH_POST_SLOW")
		return tr("SH_POST_OK_D")
	var key := str(r.get("reason", ""))
	if key != "":
		var t := String(TranslationServer.translate(key))
		if t != key:
			return t
	return tr("SH_POST_NO_D")


func _power(pc: Dictionary) -> void:
	(main.shell.powered as Dictionary)[int(pc.uid)] = true
	var surge: String = Game.power_surge(pc)
	var r: Dictionary = Game.post_check(pc)
	var ok: bool = r.get("ok", false)
	if main.world and main.world.has_method("set_power"):
		main.world.call("set_power", ok)
	Sfx.play("power" if ok else "bad")
	Sfx.vibrate(30 if ok else 80)
	if surge != "" and main.world and main.world.has_method("surge_fx"):
		main.world.call("surge_fx")
	_result_sheet("zap" if ok else "zap-off", UI.GREEN if ok else UI.DANGER, tr("SH_POST_OK") if ok else tr("SH_POST_NO"),
		(String(TranslationServer.translate(surge)) + "\n" if surge != "" else "") + _reason(r), ok)
	mark_dirty()


func _result_sheet(icon_name: String, color: Color, head: String, text: String, offer_test: bool) -> void:
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	v.add_child(UI.hero_icon(icon_name, color, 120))
	var t := Kit.section(head, 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := UI.label(text, 22, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if offer_test:
		var tb := UI.button(tr("SH_RUN_TEST"), func():
			Kit.close_sheet(sheet)
			var pc := Game.bench()
			if not pc.is_empty():
				_test(pc), UI.ACCENT, 92, 26, "activity")
		tb.add_to_group("tut:test")
		v.add_child(tb)
	var okb := UI.button(tr("OK"), func(): Kit.close_sheet(sheet), UI.CARD2 if offer_test else UI.GREEN, 88, 24)
	okb.add_to_group("tut:ok")
	v.add_child(okb)


func _test(pc: Dictionary) -> void:
	var chk: Dictionary = Game.post_check(pc)
	if not chk.get("ok", false):
		main.toast(tr("SH_TEST_NEEDS_BOOT"), "warn")
		Sfx.play("bad")
		return
	var r: Dictionary = Game.run_bench(pc)
	Kit.close_sheet(sheet)
	sheet = Kit.sheet(self)
	var v: VBoxContainer = sheet.box
	var ok: bool = r.get("ok", true)
	v.add_child(UI.hero_icon("gauge", UI.GREEN if ok else UI.DANGER, 100))
	var head := Kit.section(tr("SH_TEST_T"), 28)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var score := UI.title(str(int(r.get("score", 0))), 56, UI.ACCENT_B)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(score)
	var card := UI.card(UI.CARD, 16, 22)
	var cv := UI.vbox(10)
	card.add_child(cv)
	for row in [["SH_T_FPS", "%d" % int(r.get("fps", 0)), -1.0],
			["SH_T_CPU", "%d °C" % int(r.get("temp", 0)), float(r.get("temp", 0)) / 100.0],
			["SH_T_GPU", "%d °C" % int(r.get("gpu_temp", 0)), float(r.get("gpu_temp", 0)) / 100.0]]:
		var h := UI.hbox(10)
		var nm := UI.label(tr(str(row[0])), 19, UI.MUTED, false, UI.font_bold)
		nm.custom_minimum_size.x = 160
		h.add_child(nm)
		var val: float = row[2]
		if val >= 0.0:
			var bar := UI.bar(val, UI.DANGER if val > 0.85 else (UI.WARN if val > 0.7 else UI.GREEN), 14)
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
