extends RefCounted
## Quick smoke test of the core API (development only).

func run(main) -> void:
	Game.autosave = false
	Game.clock_speed = 0.0
	Game.new_game()
	print("orders ", Game.orders.size(), " money ", Game.money, " used ", Game.used.size(), " chips ", Game.chip_stall.size())
	for i in Game.RIGS.size():
		var rig: Dictionary = Game.RIGS[i]
		for k in 6:
			var pc: Dictionary = Game._build_client_pc(rig)
			var trial: Dictionary = Game._new_pc_data("me")
			for cat in Data.CATS:
				if not pc.parts.has(cat):
					continue
				var err: String = Game.fit_error(trial, pc.parts[cat])
				if err != "":
					print("RIG ", i, " fit error ", err, " ", pc.parts[cat].id)
				trial.parts[cat] = pc.parts[cat]
			var post: Dictionary = Game.post_check(pc)
			var b: Dictionary = Game.bench_calc(pc)
			if not post.ok or post.fan_error or b.reboot or b.throttle:
				print("RIG ", i, " bad: ", post.reason, " ", b.reboot, " ", b.throttle, " ", b.temp, " ", b.gpu_temp, " ", pc.parts.cpu.id)
	var o: Dictionary = Game.orders[0]
	print("first ", o.type, " ", o.client, " ", o.fault, " pay ", o.pay)
	Game.accept(o)
	var pc1: Dictionary = Game.pickup(o)
	print("post before ", Game.post_check(pc1).reason, " issues ", Game.deliver_issues(o, pc1))
	Game.inspect(pc1.parts.ram)
	print("apply ", Game.apply_repair(pc1.parts.ram, "contacts", true), " stage ", o.stage)
	print("post after ", Game.post_check(pc1).reason, " issues ", Game.deliver_issues(o, pc1))
	print("got ", Game.deliver(o, pc1), " money ", Game.money, " xp ", Game.xp)
	for lv in [1, 2, 3, 4, 6, 9]:
		Game.level = lv
		for i in 40:
			var g: Dictionary = Game.gen_order()
			if g.type != "build":
				assert(not g.pcdata.is_empty())
		Game.orders = []
	print("generated ok")
	var s: Dictionary = Game.end_day()
	print("day ", Game.day, " summary ", s)
	Game.save_game()
	print("load ", Game.load_game(), " money ", Game.money, " day ", Game.day, " orders ", Game.orders.size())
	await main.get_tree().process_frame
