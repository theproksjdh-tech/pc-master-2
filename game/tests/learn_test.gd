extends RefCounted
## Every video lesson is filmed to its end without a mistake. --test=res://tests/learn_test.gd [--only=ram,caps]
var fails := 0
func run(m) -> void:
	m.new_game(false)
	Game.clock_speed = 0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	RenderingServer.render_loop_enabled = false
	for l in Lessons.LIST:
		if only != "" and not str(l.id) in only.split(","):
			continue
		var inv: int = Game.inventory.size()
		Lessons.sandbox(true)
		var st = load("res://scripts/learn/studio.gd").new()
		m.add_child(st)
		st.setup(l, 720, 860)
		if st.game == null:
			fails += 1
			print("FAIL %s does not start" % l.id)
			continue
		var gh = load("res://scripts/learn/ghost.gd").new()
		gh.size = Vector2(st.size)
		gh.g = st.game
		st.overlay.add_child(gh)
		var over := [false]
		gh.finished.connect(func(): over[0] = true)
		gh.play(l)
		var t := 0.0
		var lines := []
		var mist := 0
		var shot := false
		var good := [null]
		st.game.done.connect(func(ok = null): good[0] = ok)
		while not over[0] and t < 170.0:
			await m.get_tree().process_frame
			t += m.get_process_delta_time()
			var li: String = gh.line()
			if is_instance_valid(st.game):
				mist = maxi(mist, int(st.game._mistakes))
			if li != "" and (lines.is_empty() or lines[-1] != li):
				lines.append(li)
			if t > (3.5 if l.has("mode") and str(l.mg) == "service" else 9.0) and not shot:
				shot = true
				RenderingServer.render_loop_enabled = true
				for i in 5:
					await m.get_tree().process_frame
				await RenderingServer.frame_post_draw
				st.get_texture().get_image().save_png(m.out_dir.path_join(str(l.id) + ".png"))
				RenderingServer.render_loop_enabled = false
		var w := 0.0
		while is_instance_valid(st.game) and good[0] == null and w < 3.0:
			await m.get_tree().process_frame
			w += m.get_process_delta_time()
		var fin: bool = over[0] and (not is_instance_valid(st.game) or st.game._finished)
		if not fin or mist > 0 or good[0] == false:
			fails += 1
		print("%s %s: %.0f s, mistakes %d, done %s, over %s" % ["ok:" if fin and mist == 0 and good[0] != false else "FAIL", l.id, t, mist, good[0], over[0]])
		if not fin:
			print("   last lines: ", lines.slice(-4), " p=", gh.progress())
		if "--lines" in OS.get_cmdline_user_args():
			print("   ", lines)
		st.queue_free()
		await m.get_tree().process_frame
		await m.get_tree().process_frame
		Lessons.sandbox(false)
		if Game.inventory.size() != inv:
			fails += 1
			print("FAIL %s: the storage changed" % l.id)
	print("LEARN TEST: ", "PASS" if fails == 0 else "%d FAILURES" % fails)
