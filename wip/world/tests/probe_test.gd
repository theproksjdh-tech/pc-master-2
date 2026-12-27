extends RefCounted
# private probe: hub, bench sheet and close-ups with a white and a black build

const WHITE := ["NZXT H5 Flow", "MSI PRO B760-P WIFI DDR4", "Intel Core i5-12400F", "DeepCool GAMMAXX 400", "Kingston FURY Beast 16GB DDR4-3200", "NVIDIA GeForce RTX 3070", "Samsung 990 PRO 2TB", "Corsair RM850x"]
const BLACK := ["Corsair 4000D Airflow", "ASUS PRIME B450M-A", "AMD Ryzen 5 5600", "AMD Wraith Stealth", "Crucial 8GB DDR4-2400", "NVIDIA GeForce RTX 4070 Ti", "WD Blue 1TB", "Seasonic Focus GX-850"]

func _pc(ids: Array, dust := 0.0) -> Dictionary:
	var pc = Game.new_pc("me")
	Game.put_on_bench(pc)
	var flags = {"case": {"panel": true}, "mb": {"screws": true}, "cpu": {"ok": true}, "cool": {"fan": true, "film": true, "order": true}, "ram": {"dual": true}, "gpu": {"screw": true, "power": true}, "sto": {"cable": true}, "psu": {"atx": true, "eps": true, "fan_down": true}}
	for id in ids:
		if not Data.parts.has(id):
			print("MISSING id ", id)
			continue
		var inst = Game.make_inst(id, 100, dust)
		Game.inventory.append(inst)
		if not Game.install(pc, inst, flags[Data.parts[id].cat]):
			print("install failed ", id, " ", Game.fit_error(pc, inst) if Game.has_method("fit_error") else "")
	Game.set_sys(pc, "front", true)
	return pc

func _models(world) -> void:
	for c in world.part_nodes:
		var n: Node = world.part_nodes[c]
		print(c, " ", n.scene_file_path.get_file() if n.scene_file_path != "" else "FALLBACK", " kids=", n.get_children().map(func(k): return str(k.name)))

func run(main):
	main.new_game(false)
	await main.wait(0.2)
	var world = main.world
	var pc = _pc(WHITE)
	main.refresh_world()
	world.refresh_pc()
	_models(world)
	world.settle()
	await main.wait(0.4)
	await main.shot("hub_white")
	main.open_panel("bench")
	await main.wait(0.5)
	world.settle()
	await main.shot("bench_white")
	world.focus_spot("socket", 0.34)
	world.look_from(0.25, 0.35)
	world.settle()
	await main.shot("socket")
	world.focus_spot("case", 0.95)
	world.look_from(-0.6, 0.2)
	world.settle()
	await main.shot("angle")
	var pc2 = _pc(BLACK, 0.7)
	main.refresh_world()
	world.refresh_pc()
	_models(world)
	world.set_focus(true)
	world.settle()
	await main.wait(0.4)
	await main.shot("bench_black_dusty")
