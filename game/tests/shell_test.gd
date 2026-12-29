extends RefCounted
## Plays the first two orders end to end with synthesized touches (the real GUI pipeline, so a covered or
## off-screen button fails) and screenshots the screens. Run:
##   xvfb-run ... godot --path . --fixed-fps 60 -- --test=res://tests/shell_test.gd --lang=ru --out=DIR

var m: Control
var fails: Array = []
var quick := false


func run(main: Control) -> void:
	m = main
	await m.wait(0.6)
	await m.shot("title")
	await tap("newgame")
	if find("dlg0") != null:
		await tap("dlg0")
	await m.wait(0.8)
	await m.shot("story")
	await tap("story_next")
	await tap("story_next")
	await tap("story_next")
	await m.wait(0.8)
	check(not m.title_visible() and not m.overlay_busy(), "home after the story")
	await m.shot("home_start")
	# --only=orders or --only=screens plays one half (they run side by side)
	var half := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			half = a.substr(7)
	if half != "screens":
		await repair_order()
		await clean_order()
	else:
		m.call("_skip_tutorial") if m.has_method("_skip_tutorial") else null
	if half != "orders":
		await own_build()
		await other_screens()
	for f in fails:
		print("FAIL: ", f)
	print("SHELL TEST: ", "PASS" if fails.is_empty() else "%d FAILURES" % fails.size(), "  (money %d, level %d, day %d)" % [Game.money, Game.level, Game.day])


func offer_of(client: String) -> Dictionary:
	for o in Game.orders:
		if o.client == client:
			return o
	return {}


## Galya: the memory contacts are oxidised. Power on, look, repair, check, deliver.
func repair_order() -> void:
	var order := offer_of("NM_GALYA")
	check(not order.is_empty(), "Galya's offer exists")
	if order.is_empty():
		return
	await tap("dock_phone")
	check(m.current_id == "phone", "phone opens from the dock")
	await m.shot("phone_chats")
	await tap("chat:NM_GALYA")
	await m.wait(0.4)
	await m.shot("thread_offer")
	await tap("accept")
	await m.wait(0.4)
	check(order.accepted, "order accepted")
	await tap("pickup")
	await m.wait(0.5)
	check(order.stage == "on_bench", "PC picked up")
	await m.shot("thread_picked_up")
	await tap("dock_bench")
	await m.wait(1.0)
	check(m.current_id == "bench", "bench opens")
	await m.shot("bench")
	await tap("power")
	await m.wait(0.6)
	await m.shot("post_fail")
	await tap("ok")
	await tap("slot:ram")
	await m.wait(0.9)
	await m.shot("part_sheet")
	await tap("inspect")
	await m.wait(0.6)
	await m.shot("inspect_result")
	await tap("dlg0")
	await m.wait(0.5)
	await tap("repair")
	await m.wait(1.2)
	var scope := top_job()
	check(scope != null and scope.has_method("_decide"), "scope opens")
	await m.shot("scope")
	if scope != null and scope.has_method("_decide"):
		scope.call("_decide")
		await m.wait(0.6)
		await m.shot("scope_pick")
		var b := button_with(scope, m.tr("FIX_M_CONTACTS"))
		check(b != null, "contact cleaning offered")
		if b != null:
			await tap_node(b)
	await m.wait(0.8)
	await m.shot("rub_task")
	await finish_job()
	check(not m.overlay_busy(), "repair task closes")
	await m.shot("repaired")
	await tap("power")
	await m.wait(0.6)
	await m.shot("post_ok")
	var money: int = Game.money
	await tap("deliver")
	await m.wait(1.2)
	check(Game.money > money and order.stage == "done", "delivered and paid")
	await m.shot("celebrate")
	await tap("great")
	await m.wait(0.5)
	await m.shot("tutorial_done")
	await close_popups()
	await m.shot("home_after_first")


## Oleg: a dusty PC, cleaned from the bench.
func clean_order() -> void:
	var order := offer_of("NM_OLEG")
	check(not order.is_empty(), "Oleg's offer exists")
	if order.is_empty():
		return
	await tap("next")
	await m.wait(0.6)
	check(m.current_id == "phone", "next card opens the phone")
	await tap("accept")
	await m.wait(0.4)
	await tap("pickup")
	await m.wait(0.5)
	await tap("tobench")
	await m.wait(1.0)
	check(m.current_id == "bench", "to the bench from the chat")
	await m.shot("bench_clean")
	await tap("clean")
	await m.wait(1.2)
	if m.overlay_busy():
		await m.shot("clean_task")
		await finish_job()
	check(Game.pc_dirt(Game.bench()) <= 0.12, "dust removed")
	await m.shot("cleaned")
	var money: int = Game.money
	await tap("deliver")
	await m.wait(1.0)
	check(Game.money > money and order.stage == "done", "cleaning delivered")
	await tap("great")
	await close_popups()


## Own build: buy a case for today, fit it, take it out again.
func own_build() -> void:
	await tap("dock_bench")
	await m.wait(0.6)
	await tap("newbuild")
	await m.wait(0.6)
	check(not Game.bench().is_empty(), "new build on the bench")
	await m.shot("new_build")
	await tap("slot:case")
	await m.wait(0.5)
	await m.shot("picker_empty")
	await tap("toshop")
	await m.wait(0.6)
	check(m.current_id == "phone" and str(m.current_panel.get("shop_cat")) == "case", "shop opens on cases from the picker")
	await m.shot("shop_cases")
	var money: int = Game.money
	await tap("product")
	await m.wait(0.5)
	await m.shot("product_sheet")
	await tap("buy_today")
	await m.wait(0.6)
	check(Game.money < money and not Game.inventory.is_empty(), "case bought for today")
	await m.shot("bought")
	await tap("dock_bench")
	await m.wait(0.8)
	await tap("slot:case")
	await m.wait(0.6)
	await m.shot("picker_case")
	await tap("install")
	await m.wait(1.0)
	if m.overlay_busy():
		await m.shot("install_flow")
		await finish_job()
	check((Game.bench().parts as Dictionary).has("case"), "case installed")
	await m.shot("installed")
	await tap("slot:case")
	await m.wait(0.9)
	await tap("remove")
	await m.wait(1.0)
	if m.overlay_busy():
		await finish_job()
	check(not (Game.bench().parts as Dictionary).has("case"), "case removed again")
	await tap("back")
	await m.wait(0.5)


func other_screens() -> void:
	await tap("dock_inventory")
	await m.wait(0.6)
	await m.shot("storage")
	await tap("dock_workshop")
	await m.wait(0.6)
	await m.shot("upgrades")
	await tap("dock_map")
	await m.wait(0.6)
	await m.shot("map")
	await tap("dock_map")
	await m.wait(0.4)
	await tap("dock_phone")
	await m.wait(0.5)
	await tap("app:bank")
	await m.wait(0.5)
	await m.shot("bank")
	await tap("app:market")
	await m.wait(0.5)
	await m.shot("market")
	await tap("app:shop")
	await m.wait(0.5)
	await m.shot("shop_grid")
	await tap("shopcat:gpu")
	await m.wait(0.5)
	await m.shot("shop_gpu")
	await tap("chip:used")
	await m.wait(0.5)
	await m.shot("shop_gpu_used")
	await tap("back")
	await m.wait(0.5)
	check(str(m.current_panel.get("shop_cat")) == "", "back from a category to the shop")
	await tap("dock_phone")
	await m.wait(0.5)
	await tap("day")
	await m.wait(0.5)
	await m.shot("sleep_dialog")
	await tap("dlg0")
	await m.wait(0.8)
	check(Game.day == 2, "a new day")
	await m.shot("day_summary")
	await close_popups()
	m.open_panel("settings")
	await m.wait(0.6)
	await m.shot("settings")
	m.close_panel()
	await m.wait(0.3)
	await m.shot("home_day2")
	# places open up later: check one of the second-hand places and the radio market
	Game.level = 3
	Game.money = 900
	Game.minute = 600
	m.open_panel("map")
	await m.wait(0.6)
	await m.shot("map_level3")
	await tap("go_radio")
	await m.wait(1.0)
	await tap("go_radio")
	await m.wait(6.0)
	check(m.current_id == "map" and Game.place == "radio", "drove to the radio market")
	await m.shot("radio_market")
	m.back()
	await m.wait(0.5)
	check(Game.place == "home", "back home")
	m.close_panel()


## A 3D flow or a short task: drive it to the end.
func finish_job() -> void:
	var o := top_job()
	if o == null:
		return
	if o.has_method("_wipe"):
		await rub(o)
		await m.wait(1.6)
	elif o.has_meta("flow"):
		# gestures on the 3D model: finish like a flawless player
		o.get_child(0).call("test_complete")
		await m.wait(1.8)
	elif "steps" in o and "stars" in o:
		# service and solder close-ups have their own test (repair_test)
		o.set("stars", 3)
		o.emit_signal("done", true)
		await m.wait(0.6)
	elif o.has_method("_finish"):
		o.call("_finish")
		await m.wait(1.6)
	await m.wait(0.4)


# ---------------------------------------------------------------- helpers

func check(ok: bool, what: String) -> void:
	if ok:
		print("ok: ", what)
	else:
		fails.append(what)
		print("NOT OK: ", what)


func find(group: String) -> Control:
	var sheet_root: Node = null
	var p = m.current_panel
	if p != null and is_instance_valid(p) and not p.sheet.is_empty() and p.sheet.open and is_instance_valid(p.sheet.root):
		sheet_root = p.sheet.root
	var list: Array = m.get_tree().get_nodes_in_group("tut:" + group)
	if sheet_root != null:
		# what is inside the open sheet is on top
		list.sort_custom(func(a, b): return sheet_root.is_ancestor_of(a) and not sheet_root.is_ancestor_of(b))
	for n in list:
		var c := n as Control
		if c == null or c.is_queued_for_deletion() or not c.is_visible_in_tree():
			continue
		if c is BaseButton and (c as BaseButton).disabled:
			continue
		var r := c.get_global_rect()
		if r.size.x < 4 or not Rect2(Vector2.ZERO, m.size).has_point(r.get_center()):
			continue
		return c
	return null


func tap(group: String) -> void:
	var c := find(group)
	if c == null:
		# a list may need scrolling
		c = await scroll_to(group)
	if c == null:
		fails.append("no tap target " + group)
		print("NOT OK: no tap target ", group)
		return
	await tap_node(c)


func scroll_to(group: String) -> Control:
	for n in m.get_tree().get_nodes_in_group("tut:" + group):
		var c := n as Control
		if c == null or not c.is_visible_in_tree():
			continue
		var p := c.get_parent()
		while p != null and not (p is ScrollContainer):
			p = p.get_parent()
		if p != null:
			(p as ScrollContainer).ensure_control_visible(c)
			await m.wait(0.3)
			return find(group)
	return null


func tap_node(c: Control) -> void:
	var pos := c.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	m.get_viewport().push_input(move)
	await m.get_tree().process_frame
	var hover := m.get_viewport().gui_get_hovered_control()
	if hover != null and hover.is_visible_in_tree() and hover != c and not c.is_ancestor_of(hover):
		fails.append("tap on %s is covered by %s" % [c.name, hover.name])
		print("NOT OK: covered tap at ", pos, " by ", hover.get_path())
	await click(pos)
	await m.wait(0.25)


func click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.position = pos
		e.global_position = pos
		m.get_viewport().push_input(e)
		await m.get_tree().process_frame


## Rubs over every grime spot of the shell's own close-up task.
func rub(task: Control) -> void:
	var pts: Array = []
	for spot in task.get("_spots"):
		pts.append(spot.p)
	pts.sort_custom(func(a, b): return int(a.y / 40) < int(b.y / 40) if int(a.y / 40) != int(b.y / 40) else a.x < b.x)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pts[0]
	down.global_position = pts[0]
	m.get_viewport().push_input(down)
	var shot_done := false
	for n in 4:
		for i in pts.size():
			if not is_instance_valid(task) or task.get("_done"):
				break
			var p: Vector2 = pts[i] if n % 2 == 0 else pts[pts.size() - 1 - i]
			var e := InputEventMouseMotion.new()
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
			e.position = p
			e.global_position = p
			m.get_viewport().push_input(e)
			if i % 4 == 0:
				await m.get_tree().process_frame
			if not shot_done and float(task.get("progress")) > 0.35:
				shot_done = true
				await m.shot("rub_half")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pts[0]
	up.global_position = pts[0]
	m.get_viewport().push_input(up)


## The task or 3D flow on top.
func top_job() -> Control:
	var o: Control = m.overlay
	for i in range(o.get_child_count() - 1, -1, -1):
		var root := o.get_child(i) as Control
		if root == null or root.is_queued_for_deletion():
			continue
		if root.has_meta("flow"):
			return root
		for c in root.get_children():
			if c is Control and not (c is ColorRect):
				return c
	return null


func button_with(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text.begins_with(text) and (root as Button).is_visible_in_tree():
		return root
	for c in root.get_children():
		var b := button_with(c, text)
		if b != null:
			return b
	return null


func close_popups() -> void:
	for i in 4:
		await m.wait(0.5)
		if find("dlg0") == null:
			return
		await m.shot("popup")
		await tap("dlg0")
