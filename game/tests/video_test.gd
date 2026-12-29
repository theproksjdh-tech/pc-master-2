extends RefCounted
## The video app by hand: shelf, film, pause, end, practice, the Book, offer before a repair. --test=res://tests/video_test.gd
var m
var fails := 0
func ck(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	fails += 0 if ok else 1
func run(main) -> void:
	m = main
	m.new_game(false)
	Game.clock_speed = 0
	Game.level = 5
	Game.stats["delivered"] = 1
	m.shell["tut_done"] = true
	var inv: int = Game.inventory.size()
	m.open_panel("phone", {"app": "video"})
	await m.wait(0.4)
	await m.shot("shelf")
	m.current_panel.shelf = "care"
	m.current_panel.mark_dirty()
	await m.wait(0.3)
	await m.shot("care")
	m.current_panel.open_video(Lessons.find("contacts"))
	await m.wait(2.0)
	await m.shot("intro")
	var v = m.current_panel.chat
	for i in 200:
		await m.wait(0.1)
		if v._started and v._ghost.progress() > 0.3:
			break
	await m.shot("film")
	v._toggle()
	var k: float = v._ghost.progress()
	await m.wait(1.0)
	ck(is_equal_approx(k, v._ghost.progress()) and Game.sandbox, "pause")
	await m.shot("paused")
	v._toggle()
	for i in 400:
		await m.wait(0.1)
		if v._over:
			break
	ck(v._over and Lessons.seen("contacts"), "watched to the end")
	await m.wait(0.5)
	await m.shot("end")
	v.practice()
	await m.wait(1.0)
	await m.shot("practice")
	# play it like a player
	var g: Control = m.overlay.get_child(m.overlay.get_child_count() - 1).get_child(1)
	ck(Game.sandbox and g.has_method("_check") or "steps" in g, "practice runs")
	var gh = load("res://scripts/learn/ghost.gd").new()
	gh.size = Vector2(720, 1280)
	gh.g = g
	m.add_child(gh)
	await gh.play(Lessons.find("contacts"))
	await m.wait(0.4)
	await m.shot("practice_done")
	g._btn.pressed.emit()
	await m.wait(0.6)
	await m.shot("result")
	ck(Lessons.stars("contacts") > 0 and not Game.sandbox, "stars given: %d" % Lessons.stars("contacts"))
	m.back()
	await m.wait(0.4)
	await m.shot("page_after")
	# a 3D lesson
	m.current_panel.open_video(Lessons.find("ram"))
	v = m.current_panel.chat
	for i in 300:
		await m.wait(0.1)
		if v._started and v._ghost.progress() > 0.35:
			break
	await m.shot("film_ram")
	v.practice()
	await m.wait(1.5)
	await m.shot("practice_ram")
	var f: Control = load("res://scripts/flow.gd").active(m)
	ck(f != null, "3D practice runs")
	gh.g = f
	gh._over = false
	await gh.play(Lessons.find("ram"))
	await m.wait(1.5)
	await m.shot("result_ram")
	ck(Game.skills.has("ram") and Game.inventory.size() == inv and not Game.sandbox, "skill learned, storage untouched")
	m.back()
	await m.wait(0.3)
	m.back()
	await m.wait(0.5)
	ck(m.current_panel.chat == null and Engine.time_scale == 1.0, "back to the shelf")
	await m.shot("shelf_after")
	load("res://scripts/phone/video_view.gd").open_book(m)
	await m.wait(0.6)
	await m.shot("book")
	m.overlay.get_child(m.overlay.get_child_count() - 1).get_child(1).open_article("ram")
	await m.wait(0.6)
	await m.shot("article")
	m.overlay.get_child(m.overlay.get_child_count() - 1).get_child(1).back()
	m.overlay.get_child(m.overlay.get_child_count() - 1).get_child(1).back()
	await m.wait(0.4)
	var bad: Dictionary = Game.make_inst("NVIDIA GeForce RTX 3070", 60)
	Game.set_fault(bad, "gpu_vram")
	m.do_repair(bad, "bga")
	await m.wait(0.4)
	await m.shot("offer")
	m.back()
	for lang in ["de", "ja"]:
		TranslationServer.set_locale(lang)
		m.open_panel("phone", {"app": "video"})
		await m.wait(0.5)
		await m.shot("shelf_" + lang)
		m.current_panel.open_video(Lessons.find("gpu_service"))
		await m.wait(9.0)
		await m.shot("page_" + lang)
	print("VIDEO TEST: ", "PASS" if fails == 0 else "FAIL")
