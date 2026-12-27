extends Control
## The story intro, the first-order tutorial (a hint bubble and a pulsing ring around the thing to tap) and
## the "what next" advice shown on the home screen. Controls that can be pointed at are in the groups
## "tut:<id>" (dock_phone, accept, pickup, tobench, power, test, slot:ram, inspect, repair, replace,
## install, toshop, shopcat:ram, product, buy_today, deliver...).

const Kit := preload("res://scripts/screens/screen_kit.gd")
const STEP := {"accept": 1, "pickup": 2, "tobench": 3, "power": 4, "find": 5, "repair": 6, "buy": 6, "install": 6,
	"sleep": 6, "cables": 6, "clean": 6, "os": 6, "paste": 6, "upgrade": 6, "test": 7, "check": 7, "deliver": 8}
const STEPS := 8

var main: Control
var _bubble: PanelContainer
var _text: Label
var _count: Label
var _target: Control
var _t := 0.0
var _scan := 0.0
var _shown := ""


static func _tx(key: String) -> String:
	return String(TranslationServer.translate(key))


## What the computer looked like when it was last switched on; a change means "check it again".
static func pc_sig(pc: Dictionary) -> String:
	var a: Array = []
	for cat in Data.CATS:
		if (pc.parts as Dictionary).has(cat):
			var i: Dictionary = pc.parts[cat]
			a.append("%s:%s:%s" % [cat, i.get("u", 0), i.get("f", "")])
	var flags: Dictionary = (pc.get("flags", {}) as Dictionary).duplicate(true)
	(flags.get("case", {}) as Dictionary).erase("panel")     # open or closed: it works the same
	a.append(str(flags))
	return "|".join(a)


static func powered_now(m: Control, pc: Dictionary) -> bool:
	return str((m.shell.powered as Dictionary).get(int(pc.uid), "")) == pc_sig(pc)


static func is_guided(m: Control) -> bool:
	return not m.shell.get("tut_done", false) and int(Game.stats.get("delivered", 0)) == 0


## The order being worked on: the one on the bench first, then any accepted one, else an offer.
static func _pick_order() -> Dictionary:
	var offer := {}
	var first := {}
	var bench := Game.bench()
	for o in Game.orders:
		var stage := str(o.get("stage", ""))
		if stage == "offer":
			if offer.is_empty():
				offer = o
		elif stage != "done" and o.get("accepted", false):
			if not bench.is_empty() and int(o.get("pc", -1)) == int(bench.uid):
				return o
			if first.is_empty():
				first = o
	return first if not first.is_empty() else offer


static func _step(id: String, icon: String, color: Color, title_key: String, text: String, tip: String, targets: Array, act: Callable) -> Dictionary:
	return {"id": id, "icon": icon, "color": color, "title": title_key, "text": text, "tip": tip, "targets": targets, "act": act}


## The next useful step for the current game state: {id, icon, color, title (key), text, tip, targets, act}.
## Empty when there is nothing to suggest.
static func advice(m: Control) -> Dictionary:
	var cur := _pick_order()
	if cur.is_empty():
		if not Game.deliveries.is_empty():
			return _step("sleep", "bed", UI.ACCENT_B, "SH_NA_SLEEP", _tx("SH_NA_SLEEP_D"), _tx("SH_NA_SLEEP_D"),
				["day", "next", "back"], func(): m._ask_end_day())
		return {}
	var client := str(cur.get("client", ""))
	var who := BasePanel.who(client)
	var open_chat := func(): m.open_panel("phone", {"app": "chats", "thread": client})
	var stage := str(cur.get("stage", ""))
	if stage == "offer":
		return _step("accept", "message-circle", UI.GREEN, "SH_NA_ORDER", "%s: %s" % [who, _tx(str(cur.get("sym", "")))],
			_tx("SH_TIP_ACCEPT"), ["accept", "chat:" + client, "app:chats", "dock_phone", "next"], open_chat)
	if stage == "pickup":
		return _step("pickup", "car", UI.ACCENT2, "SH_NA_PICKUP", _tx("SH_NA_PICKUP_D").format({"name": who}), _tx("SH_TIP_PICKUP"),
			["pickup", "chat:" + client, "app:chats", "dock_phone", "next"], open_chat)
	var pc: Dictionary = Game.find_pc(int(cur.get("pc", -1)))
	if pc.is_empty():
		return {}
	var open_bench := func():
		if Game.bench().is_empty() or int(Game.bench().uid) != int(pc.uid):
			Game.put_on_bench(pc)
		m.open_panel("bench")
	var b := Game.bench()
	if b.is_empty() or int(b.uid) != int(pc.uid):
		return _step("tobench", "wrench", UI.WARN, "SH_NA_BENCH", _tx("SH_NA_BENCH_D").format({"name": who}), _tx("SH_TIP_BENCH"),
			["tobench", "dock_bench", "next"], open_bench)
	var issues: Array = Game.deliver_issues(cur, pc)
	var type := str(cur.get("type", "repair"))
	var go := func(id: String, icon: String, color: Color, key: String, tip: String, targets: Array, text := "") -> Dictionary:
		return _step(id, icon, color, "SH_NA_" + key, text if text != "" else tip, tip, targets + ["dock_bench", "next"], open_bench)
	if issues.is_empty():
		if type in ["repair", "upgrade", "build", "virus"] and not powered_now(m, pc):
			return go.call("check", "zap", UI.GOLD, "CHECK", _tx("SH_TIP_CHECK"), ["ok", "power"])
		return _step("deliver", "hand-coins", UI.MONEY, "SH_NA_DELIVER",
			_tx("SH_NA_DELIVER_D").format({"name": who, "pay": UI.money(int(cur.get("pay", 0)))}), _tx("SH_TIP_DELIVER"),
			["deliver", "ok", "dock_bench", "next"], open_bench)

	for cat in Data.CATS:
		if pc.parts.has(cat) and pc.parts[cat].get("b", false) and pc.parts[cat].get("k", false):
			return go.call("repair", "triangle-alert", UI.DANGER, "REPAIR", _tx("SH_TIP_REPAIR"), ["ok", "replace", "repair", "slot:" + cat],
				String(BasePanel.part_state(pc.parts[cat]).text))

	var missing := ""
	for cat in ["mb", "cpu", "cool", "ram", "gpu", "sto", "psu", "case"]:
		if "ISSUE_NO_" + cat.to_upper() in issues:
			missing = cat
			break
	if missing != "":
		var guided := is_guided(m)
		var have := false
		for i in Game.inventory:
			var dud: bool = i.get("b", false) and (guided or i.get("k", false))
			if str(Game.part(i).get("cat", "")) == missing and Game.fit_error(pc, i) == "" and not dud:
				have = true
		var name := UI.cat_name(missing)
		if have:
			return go.call("install", str(UI.CAT_ICONS[missing]), UI.CAT_COLORS[missing], "INSTALL",
				_tx("SH_TIP_INSTALL").format({"c": name}), ["install", "slot:" + missing], name)
		for d in Game.deliveries:
			if str(Data.parts.get(str(d.get("id", "")), {}).get("cat", "")) == missing:
				return _step("sleep", "truck", UI.ACCENT_B, "SH_NA_SLEEP", _tx("SH_NA_SLEEP_D"), _tx("SH_TIP_SLEEP"),
					["day", "next", "back"], func(): m._ask_end_day())
		var mcat := missing
		return _step("buy", "shopping-cart", UI.ACCENT, "SH_NA_BUY", name, _tx("SH_TIP_BUY").format({"c": name}),
			["buy_today", "product", "shopcat:" + missing, "app:shop", "toshop", "slot:" + missing, "dock_bench", "next"],
			func(): m.open_panel("phone", {"app": "shop", "cat": mcat}))

	if "ISSUE_CABLES" in issues:
		return go.call("cables", "cable", UI.PURPLE, "CABLES", _tx("SH_TIP_CABLES"), ["ok", "cables"])
	if "ISSUE_DIRTY" in issues:
		return go.call("clean", "wind", UI.ACCENT2, "CLEAN", _tx("SH_TIP_CLEAN"), ["ok", "clean"])
	if "ISSUE_PASTE" in issues:
		return go.call("paste", "pipette", UI.WARN, "PASTE", _tx("SH_TIP_PASTE"), ["repaste", "slot:cool"])
	if "ISSUE_VIRUS" in issues or "ISSUE_DRIVERS" in issues:
		return go.call("os", "monitor", UI.GREEN, "OS", _tx("SH_TIP_OS"), ["ok", "os"])
	for pair in [["ISSUE_WEAKER", str(cur.get("cat", "gpu"))], ["ISSUE_PERF", "gpu"], ["ISSUE_PERF_CPU", "cpu"], ["ISSUE_CORES", "cpu"],
			["ISSUE_RAM_GB", "ram"], ["ISSUE_SSD", "sto"], ["ISSUE_COOLER", "cool"], ["ISSUE_RGB", "ram"], ["ISSUE_QUIET", "cool"]]:
		if pair[0] in issues:
			var cat: String = pair[1]
			return go.call("upgrade", "trending-up", UI.ACCENT, "UPGRADE", _tx("SH_TIP_UPGRADE").format({"c": UI.cat_name(cat)}),
				["replace", "install", "slot:" + cat], _tx(pair[0]))

	if not (m.shell.powered as Dictionary).has(int(pc.uid)):
		return go.call("power", "zap", UI.GOLD, "POWER", _tx("SH_TIP_POWER"), ["power"], _tx("SH_NA_POWER_D"))
	var chk: Dictionary = Game.post_check(pc)
	var fcat := str(cur.get("cat", ""))
	if fcat == "" and Data.FAULTS.has(str(cur.get("fault", ""))):
		fcat = str(Data.FAULTS[str(cur.fault)].cat)
	if not chk.get("ok", false):
		var reason := str(chk.get("reason", ""))
		if reason == "POST_NO_OS":
			return go.call("os", "monitor", UI.GREEN, "OS", _tx("SH_TIP_OS"), ["ok", "os"])
	var tired := "ISSUE_REBOOT" in issues or "ISSUE_HOT" in issues or "ISSUE_ARTIFACTS" in issues
	if chk.get("ok", false) and tired and not pc.get("tested", false):
		return go.call("test", "activity", UI.ACCENT, "TEST", _tx("SH_TIP_TEST"), ["test", "ok"], _tx("SH_NA_TEST_D"))
	var tip := _tx("SH_TIP_FIND").format({"c": UI.cat_name(fcat)}) if fcat != "" else _tx("SH_TIP_LOOK")
	return go.call("find", "scan-search", UI.WARN, "FIND", tip, ["ok", "repair", "inspect", "slot:" + fcat], _tx(str(cur.get("sym", ""))))


# ---------------------------------------------------------------- tutorial overlay

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble = PanelContainer.new()
	var sb := UI.shadow_box(UI.CARD, 26, 14, 6)
	sb.border_color = UI.GOLD
	sb.set_border_width_all(4)
	_bubble.add_theme_stylebox_override("panel", sb)
	_bubble.position = Vector2(16, 200)
	_bubble.custom_minimum_size = Vector2(688, 0)
	add_child(_bubble)
	var h := UI.hbox(12)
	_bubble.add_child(h)
	h.add_child(Kit.disc("lightbulb", UI.GOLD, 64))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	_text = UI.label("", 20, UI.TEXT, true, UI.font_bold)
	v.add_child(_text)
	_count = UI.label("", 17, UI.MUTED)
	v.add_child(_count)
	var skip := UI.icon_button("x", func(): _ask_skip(), UI.CARD2, 80, UI.MUTED)
	h.add_child(skip)
	visible = false


func active() -> bool:
	return Game.started and not main.shell.get("tut_done", false) and int(Game.stats.get("delivered", 0)) == 0


func _ask_skip() -> void:
	main.dialog(tr("SH_SKIP_Q"), tr("SH_SKIP_D"), [[tr("SH_SKIP_YES"), func():
		main.shell["tut_done"] = true
		visible = false, UI.ACCENT], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "graduation-cap")


func on_delivered() -> void:
	if main.shell.get("tut_done", false):
		return
	main.shell["tut_done"] = true
	main.dialog(tr("SH_TUT_DONE_T"), tr("SH_TUT_DONE_D"), [[tr("SH_GREAT"), func(): pass, UI.GREEN]], true, "graduation-cap")


func _process(d: float) -> void:
	_t += d
	_scan -= d
	if main == null or _bubble == null:
		return
	if not active() or main.overlay_busy() or main.title_visible():
		visible = false
		return
	if _scan <= 0.0:
		_scan = 0.12
		_update()
	if visible:
		queue_redraw()


func _update() -> void:
	var a := advice(main)
	if a.is_empty() or str(a.get("tip", "")) == "":
		visible = false
		return
	visible = true
	_target = _find(a.get("targets", []))
	var tip := str(a.tip)
	if tip != _shown:
		_shown = tip
		_text.text = tip
		UI.pop_in(_bubble)
	_count.text = tr("SH_STEP").format({"n": int(STEP.get(a.id, 1)), "m": STEPS})
	_place()


func _find(targets: Array) -> Control:
	var panel = main.current_panel
	var sheet_root: Node = null
	if panel != null and is_instance_valid(panel) and Kit.sheet_open(panel.sheet):
		sheet_root = panel.sheet.root
	var screen := Rect2(Vector2.ZERO, size)
	for id in targets:
		for n in get_tree().get_nodes_in_group("tut:" + str(id)):
			var c := n as Control
			if c == null or c.is_queued_for_deletion() or not c.is_visible_in_tree():
				continue
			if c is BaseButton and (c as BaseButton).disabled:
				continue
			if sheet_root != null and not sheet_root.is_ancestor_of(c):
				continue
			var r := c.get_global_rect()
			if r.size.x < 4 or not screen.intersects(r):
				continue
			return c
	return null


## Top edge of the sheet the player is working in, or -1 when the screen is a plain one.
func _sheet_top() -> float:
	var panel = main.current_panel
	if panel == null or not is_instance_valid(panel):
		return -1.0
	if Kit.sheet_open(panel.sheet):
		return size.y - (panel.sheet.panel as Control).size.y
	if panel.is_sheet():
		return size.y - float(panel.sheet_height())
	return -1.0


func _place() -> void:
	var h := maxf(_bubble.size.y, 110.0)
	var y := 150.0
	var st := _sheet_top()
	if st >= 0.0:
		y = maxf(st - h - 16.0, 10.0)
	elif _target != null and is_instance_valid(_target):
		var r := _target.get_global_rect()
		if r.get_center().y > size.y * 0.5:
			y = r.position.y - h - 52.0
		else:
			y = r.end.y + 52.0
		y = clampf(y, 110.0, size.y - h - 14.0)
	_bubble.size = Vector2(688, 0)
	_bubble.position = Vector2(16, y)


func _draw() -> void:
	if _target == null or not is_instance_valid(_target) or not _target.is_visible_in_tree():
		return
	var r := _target.get_global_rect()
	var pulse := absf(sin(_t * 3.2))
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = UI.GOLD
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(24)
	sb.shadow_color = Color(1.0, 0.75, 0.1, 0.55)
	sb.shadow_size = int(6 + 10 * pulse)
	draw_style_box(sb, r.grow(4.0 + 5.0 * pulse))
	# a bouncing arrow next to the target, on the side of the bubble; inside sheets the ring is enough
	# (an arrow would sit on top of the text)
	if _sheet_top() >= 0.0:
		return
	var br := _bubble.get_global_rect()
	var cx := clampf(r.get_center().x, 40.0, size.x - 40.0)
	var down := br.get_center().y < r.get_center().y
	var tip_y := r.position.y - 14.0 - 8.0 * pulse if down else r.end.y + 14.0 + 8.0 * pulse
	var base_y := tip_y - 34.0 if down else tip_y + 34.0
	if br.has_point(Vector2(cx, tip_y)):
		return
	var pts := PackedVector2Array([Vector2(cx - 24, base_y), Vector2(cx + 24, base_y), Vector2(cx, tip_y)])
	draw_colored_polygon(pts, UI.GOLD)
	pts.append(pts[0])
	draw_polyline(pts, Color.WHITE, 3.0, true)


# ---------------------------------------------------------------- story

func play_story() -> void:
	var s := Story.new()
	var root: Control = main.push_overlay(s, false, true)
	s.done.connect(func(): main.pop_overlay(root))


class Story extends Control:
	signal done
	const PAGES := [["house", "SH_STORY_1T", "SH_STORY_1", "2f8cff"], ["coins", "SH_STORY_2T", "SH_STORY_2", "f08c00"],
		["smartphone", "SH_STORY_3T", "SH_STORY_3", "22b45e"]]
	var page := 0
	var _box: VBoxContainer

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var bg := ColorRect.new()
		bg.color = UI.BG
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
		_box = UI.vbox(18)
		_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_box.offset_left = 36
		_box.offset_right = -36
		_box.offset_top = 90
		_box.offset_bottom = -44
		add_child(_box)
		_show_page()

	func _show_page() -> void:
		UI.clear(_box)
		var p: Array = PAGES[page]
		var col := Color(str(p[3]))
		_box.add_child(UI.spacer())
		var card := UI.card(UI.CARD, 30, 34)
		var v := UI.vbox(18)
		card.add_child(v)
		v.add_child(UI.hero_icon(str(p[0]), col, 220))
		var t := UI.title(tr(str(p[1])), 36)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		var body := UI.label(tr(str(p[2])), 24, UI.TEXT, true)
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(body)
		_box.add_child(card)
		_box.add_child(UI.spacer())
		var dots := UI.hbox(10)
		dots.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in PAGES.size():
			var d := PanelContainer.new()
			d.add_theme_stylebox_override("panel", UI.box(col if i == page else Color(0.11, 0.16, 0.3, 0.2), 9, 0))
			d.custom_minimum_size = Vector2(18 if i != page else 46, 18)
			dots.add_child(d)
		_box.add_child(dots)
		var last := page == PAGES.size() - 1
		var next := UI.button(tr("SH_STORY_GO") if last else tr("SH_STORY_NEXT"), func(): _advance(), UI.GREEN, 100, 28, "play" if last else "arrow-right")
		next.add_to_group("tut:story_next")
		_box.add_child(next)
		if not last:
			var skip := UI.button(tr("SH_STORY_SKIP"), func(): done.emit(), Color(0, 0, 0, 0), 80, 22)
			skip.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			skip.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
			skip.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
			skip.add_theme_color_override("font_color", UI.MUTED)
			_box.add_child(skip)
		UI.pop_in(card)

	func _advance() -> void:
		if page >= PAGES.size() - 1:
			done.emit()
			return
		page += 1
		Sfx.play("flip")
		_show_page()
