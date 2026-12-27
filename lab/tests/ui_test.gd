extends RefCounted
## Menu screens: handbook, clients, achievements, team.
## Drives them with real touch events (InputEventScreenTouch/Drag through Input, as on a phone) and by
## calling their functions, checks progress keys and the Android back gesture, and takes screenshots.
## Run:  xvfb-run -a -s "-screen 0 720x1280x24" godot --path . --resolution 720x1280 --fixed-fps 60 -- \
##          --test=res://tests/ui_test.gd --lang=ru --out=<dir>
## Works with whatever content is in res://content (skips what is missing). Saves and restores
## user://progress.cfg, so it does not wipe a developer's progress.

const Kit := preload("res://scripts/screens/screen_kit.gd")

var m: Node
var passed := 0
var failed := 0
var _done_count := 0
var _backup: PackedByteArray = PackedByteArray()
var _had_progress := false


func run(main: Node) -> void:
	m = main
	_had_progress = FileAccess.file_exists("user://progress.cfg")
	if _had_progress:
		_backup = FileAccess.get_file_as_bytes("user://progress.cfg")
	# lets ScrollContainer treat the synthesized events like a finger on a phone
	Input.set_emulate_touch_from_mouse(true)
	_reset()
	await _test_no_setup()
	await _test_handbook()
	await _test_clients()
	await _test_collection()
	await _test_agents()
	await _test_stress()
	_restore()
	print("UI_TEST: %d passed, %d failed" % [passed, failed])


# ---------------------------------------------------------------- helpers

func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("PASS ", what)
	else:
		failed += 1
		print("FAIL ", what)


func _reset() -> void:
	if FileAccess.file_exists("user://progress.cfg"):
		DirAccess.remove_absolute("user://progress.cfg")


func _restore() -> void:
	_reset()
	if _had_progress:
		var f := FileAccess.open("user://progress.cfg", FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()


func _frames(n := 2) -> void:
	for i in n:
		await m.get_tree().process_frame


func _screen() -> Control:
	var layer: Control = m.overlay
	var root := layer.get_child(layer.get_child_count() - 1)
	return root.get_child(root.get_child_count() - 1)


func _open(id: String) -> Control:
	m.open_feature(id)
	await m.wait(1.0)
	var s := _screen()
	_done_count = 0
	s.done.connect(func(_r): _done_count += 1)
	return s


func _close_all() -> void:
	for c in m.overlay.get_children():
		m.overlay.remove_child(c)
		c.queue_free()
	await m.wait(0.2)


func _screen_point(c: Control) -> Vector2:
	return m.get_viewport().get_final_transform() * c.get_global_rect().get_center()


func _touch(pos: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = pos
	t.pressed = pressed
	Input.parse_input_event(t)


## A finger tap on the middle of a control.
func _tap(c: Control) -> void:
	var p := _screen_point(c)
	_touch(p, true)
	await _frames(2)
	_touch(p, false)
	await _frames(3)


## A finger swipe starting on a control, moving by `delta`.
func _swipe(c: Control, delta: Vector2, steps := 12) -> void:
	var p := _screen_point(c)
	_touch(p, true)
	await _frames(2)
	var prev := p
	for i in steps:
		var q := p + delta * float(i + 1) / float(steps)
		var d := InputEventScreenDrag.new()
		d.index = 0
		d.position = q
		d.relative = q - prev
		Input.parse_input_event(d)
		prev = q
		await _frames(1)
	_touch(prev, false)
	await _frames(3)


func _back_gesture() -> void:
	m.get_window().propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await m.wait(0.45)


func _find(node: Node, predicate: Callable) -> Node:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if predicate.call(c):
			return c
		var f := _find(c, predicate)
		if f:
			return f
	return null


func _find_button(node: Node, text: String) -> Button:
	return _find(node, func(c): return c is Button and c.text == text) as Button


# ---------------------------------------------------------------- tests

## Every screen opens without main or setup, closes with its back button and emits done exactly once.
func _test_no_setup() -> void:
	for path in ["encyclopedia", "clients", "collection", "agents"]:
		var s: Control = load("res://scripts/screens/%s.gd" % path).new()
		var count := [0]
		s.done.connect(func(_r): count[0] += 1)
		var root: Control = m.push_overlay(s, false, true)
		await m.wait(0.7)
		check(s.get_child_count() > 1, "%s opens with no setup" % path)
		check(not m.get_tree().quit_on_go_back, "%s: back gesture handled while open" % path)
		if path == "collection" and is_instance_valid(s._popup):
			s.back()
			await m.wait(0.3)
		s.back()
		s.back()
		check(count[0] == 1, "%s: done emitted exactly once" % path)
		m.pop_overlay(root)
		await m.wait(0.3)
		check(m.get_tree().quit_on_go_back, "%s: quit_on_go_back restored" % path)


func _test_handbook() -> void:
	_reset()
	var s := await _open("encyclopedia")
	if s._arts.is_empty():
		print("SKIP handbook: no content")
		await m.shot("hb_empty")
		await _close_all()
		return
	await m.shot("hb_home")
	# tap the first category tile with a finger
	var tile := _find(s, func(c): return c is Kit.TapCard and c.get_parent() is GridContainer) as Control
	check(tile != null, "handbook: category tiles exist")
	if tile:
		await _tap(tile)
		await m.wait(0.5)
		check(s._stack[-1].v == "cat", "handbook: a tap opens a category")
	var cid: String = str(s._stack[-1].get("id", ""))
	await m.shot("hb_category")
	# tap the first article row
	var row := _find(s._holder, func(c): return c is Kit.TapCard) as Control
	if row:
		await _tap(row)
		await m.wait(0.5)
	check(s._stack[-1].v == "art", "handbook: a tap opens an article")
	var aid: String = str(s._stack[-1].get("id", ""))
	await m.shot("hb_article")
	# a swipe scrolls the article and does not count as a tap on anything
	var sc: ScrollContainer = s._scroll
	var depth: int = s._stack.size()
	await _swipe(sc, Vector2(0, -420))
	await m.wait(0.6)
	check(sc.scroll_vertical > 100, "handbook: swipe scrolls the article (%d)" % sc.scroll_vertical)
	check(s._stack.size() == depth, "handbook: swiping does not open anything")
	sc.scroll_vertical = 100000
	await m.wait(0.5)
	check(Progress.value("read_" + aid) == 1, "handbook: reading to the end marks the article")
	check(Progress.value("articles_read") >= 1, "handbook: articles_read counter")
	await m.shot("hb_article_end")
	# Android back walks up: article -> category -> home
	await _back_gesture()
	check(s._stack[-1].v == "cat", "handbook: back gesture returns to the list")
	await m.shot("hb_category_read")
	await _back_gesture()
	check(s._stack[-1].v == "home" and _done_count == 0, "handbook: back again returns home")
	# search
	s.set_query("BIOS")
	await m.wait(0.3)
	await m.shot("hb_search")
	check(_find(s._home_body, func(c): return c is Kit.TapCard) != null, "handbook: search finds something for BIOS")
	s.set_query("qqqzzz")
	await m.wait(0.3)
	check(_find(s._home_body, func(c): return c is Kit.TapCard) == null, "handbook: nonsense search is empty")
	await m.shot("hb_search_none")
	await _back_gesture()
	check(s._query == "" and _done_count == 0, "handbook: back clears the search first")
	# the big button walks through a category
	s.open_category(cid)
	await m.wait(0.3)
	var list: Array = s._in_cat(cid)
	s.open_article(str(list[0].id))
	await m.wait(0.4)
	for i in list.size():
		if s._stack[-1].v != "art":
			break
		await _tap(s._bottom_btn)
		await m.wait(0.45)
	var all_read := true
	for a in list:
		all_read = all_read and Progress.value("read_" + str(a.id)) == 1
	check(all_read, "handbook: 'got it' button reads the whole category")
	await m.shot("hb_category_done")
	await _back_gesture()
	await _back_gesture()
	check(_done_count == 1, "handbook: back on the home page closes it")
	await _close_all()


func _test_clients() -> void:
	_reset()
	var s := await _open("clients")
	if s._cases.is_empty():
		print("SKIP clients: no content")
		await m.shot("cl_empty")
		await _close_all()
		return
	await m.shot("cl_inbox")
	var c: Dictionary = s._cases[0]
	var id := str(c.id)
	var useful: Array = c.actions.filter(func(a): return bool(a.get("useful", false)))
	var useless: Array = c.actions.filter(func(a): return not bool(a.get("useful", false)))
	var right := ""
	var wrong := ""
	for cause in c.causes:
		if bool(cause.get("correct", false)):
			right = str(cause.id)
		elif wrong == "":
			wrong = str(cause.id)
	var card := _find(s._holder, func(n): return n is Kit.TapCard) as Control
	await _tap(card)
	await m.wait(0.3)
	check(s._view == "case" and str(s._case.id) == id, "clients: a tap on the inbox opens the case")
	await m.shot("cl_typing")
	await m.wait(1.2)
	check(s._chat.get_child_count() >= 2, "clients: the client's story arrives")
	# diagnosing without any check is refused
	await _tap(s._diag_btn)
	await m.wait(0.3)
	check(not Kit.sheet_open(s._sheet), "clients: no guessing before the first check")
	await m.shot("cl_first_check")
	# one useful check with a finger, then a useless one
	var first := str(useful[0].id)
	await _tap(s._act_cards[first])
	await m.wait(1.3)
	check(first in s._run().done, "clients: tapping a check performs it")
	await _tap(s._act_cards[first])
	await m.wait(0.3)
	check(s._run().done.size() == 1, "clients: a check cannot be done twice")
	if not useless.is_empty():
		s.do_action(str(useless[0].id))
		await m.wait(1.3)
	await m.shot("cl_clues")
	# back to the inbox and in again: the investigation is still there
	await _back_gesture()
	check(s._view == "inbox", "clients: back from a case returns to the inbox")
	await m.shot("cl_inbox_in_progress")
	s.open_case(id)
	await m.wait(0.6)
	check(first in s._run().done, "clients: the case keeps its state")
	await _tap(s._diag_btn)
	await m.wait(0.45)
	check(Kit.sheet_open(s._sheet), "clients: the cause sheet opens")
	await m.shot("cl_sheet")
	await _back_gesture()
	check(not Kit.sheet_open(s._sheet) and s._view == "case", "clients: back closes the sheet first")
	await m.wait(0.3)
	await _tap(s._diag_btn)
	await m.wait(0.45)
	await _tap(s._cause_cards[wrong])
	await m.wait(0.3)
	await m.shot("cl_wrong")
	await m.wait(2.2)
	check(wrong in s._run().wrong and not s._run().solved, "clients: a wrong cause is remembered")
	await m.shot("cl_after_wrong")
	# finish all the useful checks
	for a in useful:
		if not str(a.id) in s._run().done:
			s.do_action(str(a.id))
			await m.wait(1.3)
	await _tap(s._diag_btn)
	await m.wait(0.45)
	await _tap(s._cause_cards[right])
	await m.wait(0.3)
	check(s._run().solved, "clients: the right cause solves the case")
	await m.wait(2.6)
	check(s._view == "result", "clients: the result screen appears")
	await m.shot("cl_result_early")
	await m.wait(1.8)
	await m.shot("cl_result")
	var stars: int = s._run().stars
	var used: int = s._run().done.size()
	var base := 3 if used <= useful.size() else (2 if used <= useful.size() + 2 else 1)
	check(stars == maxi(1, base - 1), "clients: stars = checks rule minus one wrong guess (%d)" % stars)
	check(Progress.value("case_" + id) == stars, "clients: best stars saved")
	check(Progress.value("cases_solved") == 1 and Progress.value("cases_stars") == stars, "clients: totals saved")
	check(Progress.value("cases_money") == int(c.get("reward", 0)), "clients: reward counted once")
	var res_scroll := _find(s._result, func(n): return n is ScrollContainer) as ScrollContainer
	res_scroll.scroll_vertical = 100000
	await m.wait(0.3)
	await m.shot("cl_result_bottom")
	await _back_gesture()
	check(s._view == "inbox", "clients: back from the result returns to the inbox")
	await m.shot("cl_inbox_solved")
	# replay the same case perfectly: stars only go up, no second reward
	s.open_case(id)
	await m.wait(1.4)
	for a in useful:
		s.do_action(str(a.id))
		await m.wait(1.3)
	s.open_diagnose()
	await m.wait(0.45)
	s.choose_cause(right)
	await m.wait(4.2)
	check(Progress.value("case_" + id) == 3, "clients: a clean replay gives three stars")
	check(Progress.value("cases_stars") == 3 and Progress.value("cases_solved") == 1, "clients: totals after replay")
	check(Progress.value("cases_money") == int(c.get("reward", 0)), "clients: no second reward")
	await m.shot("cl_replay_result")
	# 'next client' goes to another unsolved case
	if s._cases.size() > 1:
		var next_btn := _find_button(s._result, tr_("CL_NEXT_CLIENT"))
		check(next_btn != null, "clients: there is a next client button")
		if next_btn:
			await _tap(next_btn)
			await m.wait(1.4)
			check(s._view == "case" and str(s._case.id) != id, "clients: next client opens another case")
			await m.shot("cl_next_case")
	await _back_gesture()
	await _back_gesture()
	check(_done_count == 1, "clients: back on the inbox closes the screen")
	await _close_all()


func tr_(key: String) -> String:
	return TranslationServer.translate(key)


func _test_collection() -> void:
	_reset()
	var s := await _open("collection")
	await m.shot("co_jobs_empty")
	check(s._medal_count() == 0 and not is_instance_valid(s._popup), "achievements: nothing earned at the start")
	await _close_all()
	for k in [["cases_solved", 2], ["cases_stars", 5], ["water_loop_done", 3], ["water_loop_stars", 3], ["laptop_done", 1],
			["laptop_stars", 2], ["data_recovery_done", 1], ["data_recovery_stars", 1], ["articles_read", 4]]:
		Progress.best(k[0], k[1])
	s = await _open("collection")
	await m.wait(0.7)
	check(is_instance_valid(s._popup), "achievements: new medals are celebrated")
	await m.shot("co_celebrate")
	await _back_gesture()
	check(not is_instance_valid(s._popup) and _done_count == 0, "achievements: back closes the celebration first")
	await m.wait(0.4)
	check(s._medal_count() > 0, "achievements: medals counted (%d)" % s._medal_count())
	await m.shot("co_jobs")
	await _tap(s._tab_btns["medals"])
	await m.wait(0.6)
	check(s._tab == "medals", "achievements: a tap switches tabs")
	await m.shot("co_medals")
	var cell := _find(s._holder, func(n): return n is Kit.TapCard) as Control
	await _tap(cell)
	await m.wait(0.5)
	check(Kit.sheet_open(s._sheet), "achievements: tapping a medal shows its details")
	await m.shot("co_medal_details")
	await _back_gesture()
	check(not Kit.sheet_open(s._sheet) and _done_count == 0, "achievements: back closes the details")
	await m.wait(0.3)
	var sc: ScrollContainer = _find(s._holder, func(n): return n is ScrollContainer) as ScrollContainer
	await _swipe(sc, Vector2(0, -500))
	await m.wait(0.5)
	check(sc.scroll_vertical > 100 and not Kit.sheet_open(s._sheet), "achievements: swipe scrolls, no accidental tap")
	sc.scroll_vertical = 100000
	await m.wait(0.3)
	await m.shot("co_medals_bottom")
	await _close_all()
	s = await _open("collection")
	await m.wait(0.7)
	check(not is_instance_valid(s._popup), "achievements: a medal is celebrated only once")
	# Play button opens the mode on top; back must not close the achievements underneath
	var play := _find(s._holder, func(n): return n is Button and n.icon != null and n.custom_minimum_size.x == 84) as Control
	if play:
		await _tap(play)
		await m.wait(1.2)
		var opened: int = m.overlay.get_child_count()
		check(opened >= 2, "achievements: Play opens a mode")
		await m.shot("co_play")
		var other := _screen()
		await _back_gesture()
		check(_done_count == 0, "achievements: the back gesture goes to the screen on top")
		await m.wait(0.5)
		if is_instance_valid(other) and other.get_parent() != null and m.overlay.get_child_count() >= 2:
			other.done.emit(null)
		await m.wait(0.6)
		check(m.overlay.get_child_count() == 1, "achievements: returning from a mode")
	await _back_gesture()
	check(_done_count == 1, "achievements: back closes the screen")
	await _close_all()


func _test_agents() -> void:
	var s := await _open("agents")
	await m.shot("ag_team")
	var card: Control = s._cards["pc-expert"].card
	await _tap(card)
	await m.wait(0.5)
	check(s._open == "pc-expert", "team: a tap opens a card")
	await m.shot("ag_open")
	var sc := _find(s, func(n): return n is ScrollContainer) as ScrollContainer
	await _swipe(sc, Vector2(0, -300))
	await m.wait(0.5)
	check(s._open == "pc-expert", "team: swiping does not toggle cards")
	sc.scroll_vertical = 100000
	await m.wait(0.3)
	await m.shot("ag_bottom")
	await _back_gesture()
	check(s._open == "" and _done_count == 0, "team: back closes the open card first")
	await _back_gesture()
	check(_done_count == 1, "team: back closes the screen")
	await _close_all()


## Hammering buttons must neither crash nor leave a screen stuck.
func _test_stress() -> void:
	_reset()
	var s := await _open("clients")
	if not s._cases.is_empty():
		var c: Dictionary = s._cases[0]
		s.open_case(str(c.id))
		s.open_case(str(c.id))
		for a in c.actions:
			s.do_action(str(a.id))
			s.open_diagnose()
		await m.wait(1.0)
		s.back()
		s.open_case(str(c.id))
		s.back()
		s.open_case(str(c.id))
		await m.wait(1.6)
		for a in c.actions:
			s.do_action(str(a.id))
			await m.wait(0.1)
		await m.wait(1.5)
		check(not s._busy and s._view == "case", "stress: leaving mid-animation leaves no stuck state")
	await _close_all()
	var h := await _open("encyclopedia")
	for i in 6:
		if not h._cats.is_empty():
			h.open_category(str(h._cats[i % h._cats.size()].id))
		h.back()
		h.set_query("a")
		h.set_query("")
	await m.wait(0.8)
	check(h._stack.size() >= 1 and _done_count == 0, "stress: fast navigation in the handbook")
	await _close_all()
