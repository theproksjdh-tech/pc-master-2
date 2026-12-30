extends RefCounted
## Ported from the first game: goals, today's tasks, gifts, boxes, ranking, team, selling at your own price.
var m
var fails := 0


func ck(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	fails += 0 if ok else 1


func press(group: String) -> bool:
	for n in m.get_tree().get_nodes_in_group(group):
		if n is Button and not n.is_queued_for_deletion() and n.is_visible_in_tree() and not n.disabled:
			n.pressed.emit()
			await m.wait(0.3)
			return true
	ck(false, "no button " + group)
	return false


func tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		m.get_viewport().push_input(e, true)
		await m.wait(0.06)


func run(main) -> void:
	m = main
	m.new_game(false)
	Game.clock_speed = 0
	await m.wait(0.5)
	ck(not m._goal_card.visible, "no goal card during the first order")
	Game.stats["delivered"] = 1
	m.shell["tut_done"] = true
	m._refresh()
	await m.wait(0.4)
	await m.shot("room")
	await tap(m._goal_card.get_global_rect().get_center())
	await m.wait(0.5)
	ck(m.current_id == "tasks", "goal card opens tasks")
	await m.shot("tasks")
	var q: int = Game.quest_i
	var cash: int = Game.money
	await press("tut:claim")
	ck(Game.quest_i == q + 1 and Game.money > cash, "goal claimed")
	ck(Game.daily_tasks().size() == 3, "three tasks today")
	Game.daily[0].start = -50
	Game.quest_changed.emit()
	await m.wait(0.3)
	cash = Game.money
	await press("tut:claim")
	ck(Game.daily[0].claimed and Game.money > cash, "daily claimed")
	m.current_panel.tab = 1
	m.current_panel.mark_dirty()
	await m.wait(0.4)
	await m.shot("gifts")
	await press("tut:gift")
	ck(Game.gift_ready() == 0 and int(Game.gifts.row) == 1, "gift taken once")
	ck(Game.take_gift().is_empty(), "no second gift today")
	await m.shot("gift_taken")
	for i in 6:
		Game.gifts.last = int(Game.gifts.last) - 1
		Game.take_gift()
	ck(int(Game.gifts.row) == 7 and int(Game.boxes.get("epic", 0)) == 1 and int(Game.boxes.get("rare", 0)) == 1, "week of gifts gives boxes")
	Game.gifts.last = int(Game.gifts.last) - 5
	ck(Game.gift_ready() == 1, "a missed day starts again")
	Game.money = 5000
	Game.changed.emit()
	await m.wait(0.3)
	Game.boxes.common = 0
	Game.changed.emit()
	await m.wait(0.3)
	await press("tut:buy_box_common")
	ck(int(Game.boxes.common) == 1 and Game.money == 4955, "box bought")
	for kind in ["common", "epic"]:
		var inv: int = Game.inventory.size()
		m.current_panel.open_box(kind)
		await m.wait(0.5)
		await m.shot("box_" + kind)
		for i in 3:
			await tap(Vector2(360, 600))
			await m.wait(0.2)
		await m.shot("burst_" + kind)
		await m.wait(5.5)
		await m.shot("loot_" + kind)
		ck(Game.inventory.size() == inv + int(Data.BOXES[kind].n), kind + " gives parts")
		await press("tut:take_all")
		ck(not m.overlay_busy() and Game.paused == 0, "box closed")
	m.current_panel.tab = 2
	m.current_panel.mark_dirty()
	await m.wait(0.4)
	await m.shot("rating")
	cash = Game.money
	Game.bump("delivered", 5)
	await m.wait(0.1)
	ck(Game.passed.has("TechnoBro") and Game.money > cash, "bonus for overtaking")
	var after: int = Game.money
	Game.bump("cleans")
	await m.wait(0.1)
	ck(Game.money == after, "bonus only once")
	# sell at your own price
	m.open_panel("inventory")
	await m.wait(0.3)
	var inst: Dictionary = Game.inventory[0]
	m.current_panel._ask_sell(inst)
	await m.wait(0.6)
	await m.shot("sell")
	ck(Game.list_for_sale(inst, 1), "listed")
	m.Kit.close_sheet(m.current_panel.sheet)
	if "as_list" in m.current_panel:
		m.current_panel.as_list = true
	m.current_panel.mark_dirty()
	await m.wait(0.6)
	await m.shot("on_sale")
	# team
	Game.level = 5
	m.open_panel("workshop", {"tab": "team"})
	await m.wait(0.4)
	await m.shot("team_locked")
	Game.home = 2
	Game.money = 5000
	Game.changed.emit()
	await m.wait(0.3)
	await press("tut:hire_vitya")
	ck(Game.workers.size() == 1, "hired")
	await m.wait(0.3)
	await m.shot("team")
	Game.save_game()
	var boxes: Dictionary = Game.boxes.duplicate()
	Game.load_game()
	ck(Game.boxes == boxes and int(Game.gifts.row) == 7 and Game.workers.size() == 1 and Game.passed.has("TechnoBro"), "saved and loaded")
	m.close_panel()
	for i in 8:       # the odds are capped at 90% a night
		if not Game.selling.is_empty():
			Game.end_day()
	await m.wait(1.0)
	ck(Game.selling.is_empty(), "cheap part sold overnight")
	await m.shot("morning")
	print("RESULT " + ("PASS" if fails == 0 else "%d FAILS" % fails))
