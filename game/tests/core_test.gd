extends RefCounted
## Headless checks of the core rules (data.gd + game.gd). A simple bot plays several weeks:
## run: godot --headless --path . -- --test=res://tests/core_test.gd --lang=ru

var fails: Array = []
var done_by_type := {}
var stuck := {}
var notes: Array = []


func check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("FAIL: ", what)


## A new game for a repairer who knows every lesson, with the hints on (issue keys are diagnostic then).
func fresh() -> void:
	Game.new_game()
	for id in Data.SKILLS:
		Game.skills[id] = true


func run(main) -> void:
	Game.hints = true
	Game.autosave = false
	Game.clock_speed = 0.0
	Game.rng.seed = 12345
	Game.notify.connect(func(t, k): notes.append([k, t]))
	test_catalog()
	test_rigs()
	test_i18n()
	test_first_order_repair()
	test_first_order_replace()
	test_faults()
	test_first_days()
	test_bot(45, 777)
	test_bot(30, 4242)
	test_v2()
	test_late_and_broke()
	test_misc()
	test_save_load()
	print("completed by type: ", done_by_type)
	print("orders the bot could not finish: ", stuck)
	print("CORE TEST: ", "PASS" if fails.is_empty() else "%d FAILURES" % fails.size())
	await main.get_tree().process_frame


# ---------------------------------------------------------------- data

func test_catalog() -> void:
	var n: int = Data.parts.size()
	check(n >= 70 and n <= 130, "catalog size %d" % n)
	var need := {"cpu": ["socket", "perf", "tdp", "cores"], "gpu": ["perf", "tdp", "vram", "length", "fans"],
		"mb": ["socket", "ram", "form"], "ram": ["type", "gb", "mhz", "rgb"], "psu": ["watt"],
		"cool": ["cap", "kind", "color"], "sto": ["kind", "gb"], "case": ["color", "glass", "rgb"]}
	var years := {}
	for id in Data.parts:
		var p: Dictionary = Data.parts[id]
		check(p.id == id and p.cat in Data.CATS and p.brand != "" and int(p.price) > 0, "part basics " + id)
		for k in need[p.cat]:
			check(p.has(k), "%s lacks %s" % [id, k])
		check(Data.short_name(id) != "" and Data.spec(id) != "" and Data.slug(id) != "", "names " + id)
		years[int(p.year)] = true
	var ram_types := {}
	for id in Data.ids("ram"):
		ram_types[Data.parts[id].type] = true
	check(ram_types.size() == 3, "DDR3, DDR4 and DDR5 in the catalog")
	var no_model := []
	for id in Data.parts:
		if not ResourceLoader.exists(Data.model_path(id)) or not ResourceLoader.exists(Data.thumb_path(id)):
			no_model.append(id)
	print("parts in catalog: %d, without a model or thumbnail (other module): %d %s" % [n, no_model.size(), no_model.slice(0, 6)])
	check(Data.CLIENT_NAMES.size() == Data.CLIENTS.size(), "client names list")
	for k in Data.CLIENT_NAMES:
		check(Data.CLIENTS.has(k), "client " + k)


func test_rigs() -> void:
	for i in Game.RIGS.size():
		var rig: Dictionary = Game.RIGS[i]
		for key in ["case", "cpu", "cool", "ram", "gpu", "sto", "psu"]:
			for id in rig[key]:
				check(id == "" or Data.parts.has(id), "rig %d unknown %s" % [i, id])
		check(Data.parts.has(rig.mb), "rig %d unknown board" % i)
		for attempt in 12:
			var pc: Dictionary = Game._build_client_pc(rig)
			var probe: Dictionary = Game._new_pc_data("me")
			for cat in Data.CATS:
				if pc.parts.has(cat):
					var err: String = Game.fit_error(probe, pc.parts[cat])
					check(err == "", "rig %d %s: %s %s" % [i, cat, pc.parts[cat].id, err])
					probe.parts[cat] = pc.parts[cat]
			var post: Dictionary = Game.post_check(pc)
			var b: Dictionary = Game.bench_calc(pc)
			check(post.ok and not post.fan_error, "rig %d POST %s" % [i, post.reason])
			check(not b.reboot and not b.throttle, "rig %d unstable: %s reboot %s temp %s/%s" % [i, pc.parts.cpu.id, b.reboot, b.temp, b.gpu_temp])


func test_i18n() -> void:
	var keys := []
	for f in Data.FAULTS:
		keys.append("FAULT_" + str(f).to_upper())
	for c in Data.CLIENTS:
		keys.append(c)
		keys.append(Data.CLIENTS[c].who)
	for p in Data.PLACES:
		keys.append("PLACE_" + str(p).to_upper())
	for t in Data.TOOLS:
		keys.append("TOOL_" + str(t.id).to_upper())
	for r in Data.ROOMS:
		keys.append(r.name)
		keys.append(r.desc)
	for q in Data.QUESTS:
		keys.append("Q_" + str(q.id).to_upper())
		keys.append("Q_" + str(q.id).to_upper() + "_D")
	for d in Data.DAILY:
		keys.append("DAILY_" + str(d.id).to_upper())
	for e in Data.EVENTS:
		keys.append("EV_" + str(e).to_upper())
		keys.append("EV_" + str(e).to_upper() + "_D")
	var old := TranslationServer.get_locale()
	for lang in ["ru", "en", "uk", "es", "pt_BR", "de", "fr", "tr", "pl", "zh_CN", "ja", "ko"]:
		TranslationServer.set_locale(lang)
		var missing := []
		for k in keys:
			if str(TranslationServer.translate(k)) == k:
				missing.append(k)
		check(missing.is_empty(), "%s missing %s" % [lang, missing.slice(0, 5)])
	TranslationServer.set_locale(old)


func check_order_texts(o: Dictionary) -> void:
	check(str(TranslationServer.translate(o.sym)) != str(o.sym), "symptom text " + str(o.sym))
	if str(o.req) != "":
		check(str(TranslationServer.translate(o.req)) != str(o.req), "requirement text " + str(o.req))
		check(not "{" in Game.order_requirement(o), "unformatted requirement " + Game.order_requirement(o))


# ---------------------------------------------------------------- the first order, both ways

func story(client: String) -> Dictionary:
	for o in Game.orders:
		if o.client == client:
			return o
	return {}


func test_first_order_repair() -> void:
	fresh()
	check(Game.money == 120 and Game.debt == 1500 and Game.day == 1 and Game.level == 1, "starting state")
	var o := story("NM_GALYA")
	check(not o.is_empty() and o.type == "repair", "story repair offered")
	check(Game.accept(o), "accept")
	var pc := Game.pickup(o)
	check(o.stage == "on_bench" and Game.bench().uid == pc.uid, "picked up to the bench")
	check(Game.post_check(pc).reason == "POST_RAM", "beeps with dirty contacts")
	check(not Game.can_deliver(o, pc), "not deliverable yet")
	Game.inspect(pc.parts.ram)
	var r := Game.apply_repair(pc.parts.ram, "contacts", true)
	check(r == "fixed" and Game.post_check(pc).ok, "contacts cleaned, boots")
	check(o.stage == "ready", "order marked ready (%s %s)" % [o.stage, Game.deliver_issues(o, pc)])
	var money := Game.money
	var got := Game.deliver(o, pc)
	check(got >= o.pay and Game.money == money + got, "paid %d for pay %d" % [got, o.pay])
	check(Game.reviews.size() == 1 and Game.reviews[0].stars == 5, "five stars")
	check(Game.find_pc(int(pc.uid)).is_empty() and not o in Game.orders, "order closed")
	# the dusty PC: nothing to buy at all
	var c := story("NM_OLEG")
	check(not c.is_empty() and c.type == "clean", "story cleaning offered")
	Game.accept(c)
	var pc2 := Game.pickup(c)
	check(Game.deliver_issues(c, pc2) == ["ISSUE_DIRTY"], "only dust: %s" % [Game.deliver_issues(c, pc2)])
	Game.finish_clean(pc2)
	check(Game.deliver(c, pc2) > 0, "cleaning paid")
	var q: Dictionary = Game.quest()
	check(q.done and Game.claim_quest(), "first quest")
	check(Game.money > 120, "money grew")


func test_first_order_replace() -> void:
	fresh()
	var o := story("NM_GALYA")
	Game.accept(o)
	var pc := Game.pickup(o)
	check(Game.uninstall(pc, "ram"), "take the stick out")
	var bad: Dictionary = Game.inventory[-1]
	check(int(bad.get("cl", -1)) == int(pc.uid), "client part is marked")
	check(Game.quick_sell(bad) == 0, "client parts cannot be sold")
	var cheap := ""
	for id in Data.shop_ids("ram"):
		if Game.fit_error(pc, {"id": id}) == "" and (cheap == "" or Game.new_price(id) < Game.new_price(cheap)):
			cheap = id
	check(cheap != "" and Game.express_price(cheap) <= Game.money, "beginner can buy RAM today: %s" % cheap)
	check(Game.buy_new(cheap, true), "express purchase")
	check(Game.install(pc, Game.inventory[-1]), "install")
	check(Game.deliver_issues(o, pc).is_empty(), "replaced: %s" % [Game.deliver_issues(o, pc)])
	var money := Game.money
	check(Game.deliver(o, pc) > 0 and Game.money > money, "paid after replacing")
	check(Game.money > 120, "profit even when replacing (%d)" % Game.money)
	check(Game.inventory.any(func(i): return i.u == bad.u and not i.has("cl")), "broken old stick stays as salvage")


# ---------------------------------------------------------------- a bot that plays

func parts_of(cat: String) -> Array:
	return Data.shop_ids(cat)


## Compatible with everything that stays in the PC (a new board must match the CPU and RAM).
func probe_fits(pc: Dictionary, cat: String, id: String) -> bool:
	return Game._fits_instead(pc, cat, id)


func inv_new(id: String) -> Dictionary:
	if not Game.buy_new(id, true):
		return {}
	return Game.inventory[-1]


## A working part of this kind: from stock, new from the shop, or second hand.
func obtain(pc: Dictionary, cat: String, ok: Callable) -> Dictionary:
	for i in Game.inventory:
		if str(Data.parts[i.id].cat) == cat and not i.b and not i.has("cl") and ok.call(Data.parts[i.id]) and probe_fits(pc, cat, i.id):
			return i
	var best := ""
	for id in parts_of(cat):
		if ok.call(Data.parts[id]) and probe_fits(pc, cat, id) and (best == "" or Game.new_price(id) < Game.new_price(best)):
			best = id
	if best != "" and Game.money >= Game.express_price(best):
		return inv_new(best)
	var pick := {}
	for l in Game.used + Game.flea:
		if not l.has("pc") and str(l.f) == "" and str(Data.parts[l.id].cat) == cat and ok.call(Data.parts[l.id]) and probe_fits(pc, cat, l.id) and Game.money >= int(l.price):
			if pick.is_empty() or int(l.price) < int(pick.price):
				pick = l
	if not pick.is_empty() and Game.buy_listing(pick):
		return Game.inventory[-1]
	return {}


## Takes the old part out (and whatever sits on it), puts the new one in, plugs everything back.
func swap(pc: Dictionary, cat: String, new_inst: Dictionary) -> bool:
	var order_out := {"cpu": ["cool", "cpu"], "mb": ["gpu", "cool", "ram", "cpu", "sto", "mb"]}
	var out: Array = order_out.get(cat, [cat])
	var kept := {}
	for c in out:
		if pc.parts.has(c):
			var inst: Dictionary = pc.parts[c]
			if not Game.uninstall(pc, c):
				return false
			if c != cat:
				kept[c] = inst
	var ok := Game.install(pc, new_inst)
	for c in ["cpu", "cool", "ram", "sto", "gpu"]:
		if kept.has(c):
			ok = Game.install(pc, kept[c]) and ok
	Game.connect_cables(pc, 0.8)
	return ok


func not_weaker(cat: String, old_id: String) -> Callable:
	return func(p: Dictionary) -> bool: return Game._good_enough(cat, p.id, old_id)


func find_fault(pc: Dictionary, o: Dictionary) -> void:
	for cat in pc.parts:
		var inst: Dictionary = pc.parts[cat]
		Game.inspect(inst)
		if Game.fault_of(inst) != "" and not inst.k:
			if Game.fault_of(inst) != "" and Data.FAULT_SIGN.has(inst.f):
				Game.scope_found(inst, [Data.FAULT_SIGN[inst.f]])
			if not inst.k:
				Game.test_part(inst)
			if not inst.k and Game.tools.has("multimeter"):
				Game.reveal(inst)


func solve(o: Dictionary, pc: Dictionary) -> void:
	Game.connect_cables(pc, 0.8)
	match str(o.type):
		"clean":
			Game.finish_clean(pc)
			if o.paste:
				Game.set_paste(pc, 0.9)
		"virus":
			Game.set_sys(pc, "virus", 0)
		"diagnose":
			find_fault(pc, o)
			var found := false
			for cat in pc.parts:
				found = found or (int(pc.parts[cat].u) == int(o.fault_u) and pc.parts[cat].k)
			if not found:
				Game.tools["multimeter"] = true    # the bot borrows one for the check
				find_fault(pc, o)
		"repair":
			Game.finish_clean(pc)
			var cat := str(o.cat)
			if not pc.parts.has(cat):
				var repl := obtain(pc, cat, not_weaker(cat, o.orig))
				if not repl.is_empty():
					Game.install(pc, repl)
				Game.connect_cables(pc, 0.8)
				return
			var inst: Dictionary = pc.parts[cat]
			if Game.fault_of(inst) == "":
				return
			Game.inspect(inst)
			var fix := str(Data.FAULTS[inst.f].fix)
			if fix == "chip" and Game.tools.has("hotair"):
				for attempt in 3:
					if Game.chip_count(inst.id) == 0:
						for c in Game.chip_stall:
							if c.id == inst.id and Game.money >= int(c.price):
								Game.buy_chip(c)
								break
					if Game.apply_repair(inst, "chip", true) != "dud":
						break
				if Game.fault_of(inst) == "":
					return
			var tool_needed: String = Data.FIX_TOOL.get(fix, "")
			if fix != "replace" and (tool_needed == "" or Game.tools.has(tool_needed)) and not (fix == "chip"):
				Game.apply_repair(inst, fix, true)
			else:
				var repl := obtain(pc, cat, not_weaker(cat, o.orig))
				if not repl.is_empty():
					swap(pc, cat, repl)
		"upgrade":
			var cat := str(o.cat)
			var need: Dictionary = o.need
			var ok := func(p: Dictionary) -> bool:
				match cat:
					"sto":
						return str(p.kind) != "hdd" and int(p.gb) >= 240
					"ram":
						return int(p.gb) >= int(need.ram)
					"gpu":
						return int(p.perf) >= int(need.gpu) and Game._psu_can(pc, p)
					"cpu":
						return int(p.perf) >= int(need.cpu)
					"cool":
						return int(p.cap) >= int(need.cool)
				return false
			if pc.parts.has(cat) and ok.call(Data.parts[pc.parts[cat].id]):
				pass
			else:
				var repl := obtain(pc, cat, ok)
				if not repl.is_empty():
					swap(pc, cat, repl)
			if pc.parts.has("sto"):
				Game.set_sys(pc, "os", true)
				Game.set_sys(pc, "drv", true)
		"build":
			build(o, pc)
	if pc.parts.has("sto") and str(o.type) != "diagnose":
		if not pc.flags.sys.os:
			Game.set_sys(pc, "os", true)
			Game.set_sys(pc, "drv", true)
	Game.connect_cables(pc, 0.8)


## The cheapest list of new parts that satisfies a build order, or {} when there is none.
static func plan_build(need: Dictionary) -> Dictionary:
	var best := {}
	var best_cost := 1000000
	for mb in Data.shop_ids("mb"):
		var m: Dictionary = Data.parts[mb]
		var plan := {"mb": mb}
		var cpu := _cheapest_where("cpu", func(p): return p.socket == m.socket and int(p.cores) >= int(need.get("cores", 0)))
		if cpu == "":
			continue
		plan.cpu = cpu
		var c: Dictionary = Data.parts[cpu]
		var case_id := _cheapest_where("case", func(p): return (not need.has("rgb") or p.glass) and (p.form != "mATX" or m.form != "ATX"))
		var box: Dictionary = Data.parts[case_id]
		plan.case = case_id
		plan.cool = _cheapest_where("cool", func(p): return m.socket in p.sockets and int(p.cap) >= int(c.tdp) * 1.2 and (p.kind == "aio" and int(p.rad) <= int(box.rad) or p.kind != "aio" and int(p.height) <= int(box.max_cool)) and (not need.has("quiet") or p.kind != "stock"))
		plan.ram = _cheapest_where("ram", func(p): return p.type == m.ram and (not need.has("rgb") or p.rgb))
		if need.has("gpu") or not c.igpu:
			plan.gpu = _cheapest_where("gpu", func(p): return int(p.perf) >= int(need.get("gpu", 0)) and int(p.length) <= int(box.get("max_gpu", 999)))
		plan.sto = _cheapest_where("sto", func(p): return (not need.has("ssd") or p.kind != "hdd") and (p.kind != "nvme" or m.m2))
		var load_w := int(c.tdp) * 1.25 + (int(Data.parts[plan.gpu].tdp) if plan.has("gpu") and plan.gpu != "" else 0) + 60.0
		plan.psu = _cheapest_where("psu", func(p): return float(p.watt) * (0.85 if int(p.grade) <= 1 else 1.0) >= load_w)
		if plan.values().has(""):
			continue
		var cost := 0
		for k in plan:
			cost += Game.new_price(plan[k])
		if cost < best_cost:
			best_cost = cost
			best = plan
	if not best.is_empty():
		best["_cost"] = best_cost
	return best


static func _cheapest_where(cat: String, ok: Callable) -> String:
	var best := ""
	for id in Data.shop_ids(cat):
		if ok.call(Data.parts[id]) and (best == "" or Game.new_price(id) < Game.new_price(best)):
			best = id
	return best


func build(o: Dictionary, pc: Dictionary) -> void:
	var plan := plan_build(o.need)
	if plan.is_empty():
		return
	for cat in Data.CATS:
		if not plan.has(cat) or pc.parts.has(cat):
			continue
		var have := {}
		for i in Game.inventory:
			if i.id == plan[cat] and not i.b and not i.has("cl"):
				have = i
		if have.is_empty():
			if Game.money < Game.express_price(plan[cat]):
				return
			have = inv_new(plan[cat])
		if have.is_empty() or not Game.install(pc, have):
			return
	Game.connect_cables(pc, 0.9)
	Game.set_paste(pc, 0.85)
	Game.set_sys(pc, "os", true)
	Game.set_sys(pc, "drv", true)
	Game.set_sys(pc, "xmp", true)


func test_build_budgets() -> void:
	for kind in Data.BUILDS:
		var b: Dictionary = Data.BUILDS[kind]
		var plan := plan_build(b.need)
		check(not plan.is_empty(), "build %s impossible" % kind)
		if not plan.is_empty():
			print("build %s: cheapest new parts $%d, client budget $%d" % [kind, plan._cost, b.budget])
			check(plan._cost <= int(b.budget) * 0.97, "build %s budget too small: %d > %d" % [kind, plan._cost, b.budget])


## One morning-to-evening of the bot; frugal = how much money it keeps before buying tools.
func bot_day(frugal: int) -> void:
	for o in Game.orders.duplicate():
		if o.stage == "offer" and Game.active_orders().size() < Game.max_orders():
			if o.type == "build" and Game.money + int(o.deposit) < int(o.budget):
				Game.decline(o)
				continue
			check_order_texts(o)
			Game.accept(o)
		if o.stage == "pickup":
			Game.pickup(o)
	for o in Game.active_orders():
		if o.stage in ["on_bench", "ready"]:
			var pc := Game.order_pc(o)
			check(not pc.is_empty(), "order without PC")
			if pc.is_empty():
				continue
			Game.put_on_bench(pc)
			solve(o, pc)
			if Game.can_deliver(o, pc):
				if Game.deliver(o, pc) >= 0:
					done_by_type[o.type] = int(done_by_type.get(o.type, 0)) + 1
			elif Game.day >= int(o.deadline):
				var why: String = "%s %s %s need %s money %d budget %d" % [o.type, o.fault, Game.deliver_issues(o, pc), o.need, Game.money, o.budget]
				stuck[why] = int(stuck.get(why, 0)) + 1
	# spare money goes into tools, the workshop and the debt
	for t in ["strap", "solder", "multimeter", "psu_tester", "postcard", "programmer", "paste_pro", "hotair", "microscope", "compressor"]:
		var price := int(Data.tool_info(t).price)
		if not Game.tools.has(t) and Game.money > price + frugal:
			Game.buy_tool(t)
			break
	if Game.home + 1 < Data.ROOMS.size() and Game.money > int(Data.ROOMS[Game.home + 1].price) + 400:
		Game.upgrade_room()
	if Game.money > 500:
		Game.pay_debt(Game.money - 450)
	for i in Game.inventory.duplicate():
		if not i.has("cl") and Game.inventory.size() > 6:
			Game.quick_sell(i)
	for i in Game.daily_tasks().size():
		Game.claim_daily(i)
	if Game.quest().get("done", false):
		Game.claim_quest()
	check(Game.money >= 0 and Game.debt >= 0 and Game.rep >= 0 and Game.rep <= 100, "balances")


func test_bot(days: int, run_seed: int) -> void:
	seed(run_seed)                # shuffle() uses the global generator
	Game.rng.seed = run_seed
	fresh()
	test_build_budgets()
	var start_level := Game.level
	var peak := 0
	var delivered_before := int(Game.stats.get("delivered", 0))
	for d in days:
		bot_day(250)
		peak = maxi(peak, Game.money)
		var s := Game.end_day()
		check(Game.day == d + 2 and s.day == d + 1, "day counter")
		if Game.orders.filter(func(o): return o.stage == "offer" or o.accepted).is_empty():
			check(false, "day %d: no orders at all" % Game.day)
	print("bot seed %d: %d days, level %d, money %d (peak %d), debt %d, rep %d, tools %d, room %d, quest %d, reviews %d" % [
		run_seed, days, Game.level, Game.money, peak, Game.debt, Game.rep, Game.tools.size(), Game.home, Game.quest_i, Game.reviews.size()])
	check(Game.level > start_level + 2, "levels progress")
	check(int(Game.stats.get("delivered", 0)) - delivered_before > days / 2, "orders get delivered")


## The first days of a beginner, with two bad days when all the money is wasted.
func test_first_days() -> void:
	for run_seed in [3, 14, 159, 2653]:
		seed(run_seed)
		Game.rng.seed = run_seed
		fresh()
		var line := []
		var broke_day := -1
		for d in 10:
			var wasted := d == 2 or d == 5
			if wasted:
				for i in Game.inventory.duplicate():
					Game.quick_sell(i)
				Game._pay(Game.money)
				broke_day = d
			check(not Game.orders.filter(func(o): return o.stage == "offer" or o.accepted).is_empty(), "seed %d day %d: no work" % [run_seed, d + 1])
			if Game.money < 100:
				var free := Game.orders.any(func(o): return o.type in ["clean", "virus"] and o.stage != "done")
				var busy := Game.active_orders().size() >= Game.max_orders()
				check(free or busy, "seed %d day %d: broke and no free job" % [run_seed, d + 1])
			var before := int(Game.stats.get("delivered", 0))
			bot_day(150)
			line.append("d%d $%d/%d" % [d + 1, Game.money, int(Game.stats.get("delivered", 0)) - before])
			if broke_day >= 0 and d >= broke_day + 2:
				check(Game.money > 0 or int(Game.stats.get("delivered", 0)) > before, "seed %d: no recovery after going broke" % run_seed)
				broke_day = -1
			Game.end_day()
		print("first days, seed %d (money/orders done): %s | level %d, debt %d, rep %d" % [run_seed, ", ".join(line), Game.level, Game.debt, Game.rep])


# ---------------------------------------------------------------- every fault

func symptom_shows(pc: Dictionary, f: String) -> bool:
	var post := Game.post_check(pc)
	var b := Game.bench_calc(pc)
	match str(Data.FAULTS[f].boot):
		"nopower", "nopost", "beeps", "noimage":
			return not post.ok and post.boot == Data.FAULTS[f].boot
		"noboot":
			return post.no_boot
		"cmos_err":
			return post.cmos_err
		"slow":
			return post.slow
		"reboot":
			return b.reboot
		"hot_gpu":
			return b.throttle and b.gpu_temp >= 90
		"hot_cpu":
			return b.throttle
		"artifacts":
			return b.artifacts
	return false


func test_faults() -> void:
	seed(11)
	Game.rng.seed = 11
	fresh()
	Game.level = 9
	Game.money = 100000
	for t in Data.TOOLS:
		Game.tools[t.id] = true
	var tested := 0
	for f in Data.FAULTS:
		if f == "burnt":
			continue
		var pc := {}
		for attempt in 30:
			pc = Game._faulty_pc(f)
			if not pc.is_empty():
				break
		check(not pc.is_empty(), "fault %s never appears" % f)
		if pc.is_empty():
			continue
		tested += 1
		Game.pcs.append(pc)
		var cat: String = Data.FAULTS[f].cat
		var inst: Dictionary = pc.parts[cat]
		check(symptom_shows(pc, f), "fault %s has no symptom (%s)" % [f, Game.post_check(pc).reason])
		Game.inspect(inst)
		if not inst.k:
			Game.test_part(inst)
		if not inst.k and str(Data.FAULT_SIGN.get(f, "")) != "":
			Game.scope_found(inst, [Data.FAULT_SIGN[f]])
		check(inst.k, "fault %s cannot be found" % f)
		var fix := str(Data.FAULTS[f].fix)
		if fix == "replace":
			var rep := Game._replacement(pc, cat)
			check(Data.parts.has(rep.id) and rep.cost > 0, "no replacement for %s" % f)
			var spare := Game.make_inst(rep.id)
			Game.inventory.append(spare)
			check(swap(pc, cat, spare), "replacement for %s does not fit" % f)
			if cat == "sto":
				check(Game.post_check(pc).no_boot, "a new drive has no system yet")
				Game.set_sys(pc, "os", true)
		else:
			check(cat in Data.REPAIR_METHODS and fix in Data.REPAIR_METHODS[cat], "method %s not offered for %s" % [fix, f])
			if fix == "chip":
				Game._add_chip(inst.id, false)
			check(Game.apply_repair(inst, fix, true) == "fixed", "repair of %s" % f)
		Game.connect_cables(pc, 0.8)
		var post := Game.post_check(pc)
		var b := Game.bench_calc(pc)
		check(post.ok and not post.fan_error and not post.cmos_err and not post.slow and not b.reboot and not b.throttle and not b.artifacts,
			"still broken after fixing %s: %s %s %s" % [f, post.reason, b.temp, b.gpu_temp])
		Game.pcs.erase(pc)
	# a burnt part shows up and only a new one helps
	for cat in ["psu", "mb", "cpu", "ram", "gpu", "sto", "cool"]:
		var pc := Game._build_client_pc(Game.RIGS[9])
		Game.set_fault(pc.parts[cat], "burnt")
		var post := Game.post_check(pc)
		var b := Game.bench_calc(pc)
		check(not post.ok or post.fan_error or b.throttle, "burnt %s has no symptom" % cat)
		check(not Game.can_repair(pc.parts[cat]), "burnt %s must not be repairable" % cat)
	print("faults checked: %d of %d" % [tested + 1, Data.FAULTS.size()])


# ---------------------------------------------------------------- missed deadlines and empty pockets

func test_late_and_broke() -> void:
	Game.rng.seed = 21
	fresh()
	Game.rep = 50
	Game.level = 4
	var o := story("NM_GALYA")
	Game.accept(o)
	var pc := Game.pickup(o)
	var build := Game.gen_order("build")
	Game.accept(build)
	var empty := Game.pickup(build)
	check(not empty.is_empty() and empty.parts.is_empty(), "a build starts from an empty PC")
	var own_case := Game.make_inst("DeepCool MATREXX 30")
	Game.inventory.append(own_case)
	check(Game.install(empty, own_case), "own case into the client PC")
	var money := Game.money
	var debt := Game.debt
	for i in 14:
		Game.end_day()
	check(not o in Game.orders and not build in Game.orders, "overdue orders are cancelled")
	check(Game.find_pc(int(pc.uid)).is_empty() and Game.find_pc(int(empty.uid)).is_empty(), "client PCs go home")
	check(Game.inventory.any(func(i): return i.u == own_case.u), "own part comes back")
	check(Game.rep < 50 and Game.reviews.any(func(r): return r.stars == 1), "bad review")
	check(Game.money - money <= 0 and Game.money >= 0 and Game.debt >= debt, "deposit returned (money or debt)")
	# no money at all and only expensive jobs on the phone
	Game.money = 0
	Game.level = 5
	Game.inventory.clear()
	Game.orders.clear()
	for i in 3:
		Game.gen_order("build")
	Game.end_day()
	var free := {}
	for x in Game.orders:
		if x.stage == "offer" and x.type in ["clean", "virus"]:
			free = x
	check(not free.is_empty(), "a free job is offered to a broke player")
	if free.is_empty():
		return
	Game.accept(free)
	var fpc := Game.pickup(free)
	solve(free, fpc)
	check(Game.deliver(free, fpc) > 0 and Game.money > 0, "earned from nothing: %s" % [Game.deliver_issues(free, fpc)])


# ---------------------------------------------------------------- markets, repair extras, places

func test_misc() -> void:
	Game.rng.seed = 99
	fresh()
	Game.money = 3000
	Game.level = 5
	Game.end_day()
	check(Game.used.size() >= 5 and Game.flea.size() >= 5 and Game.chip_stall.size() > 0, "markets stocked")
	for k in ["pawn", "scrap", "auction", "club", "port_market", "tech_surplus"]:
		check(Game.stalls.has(k) and not Game.stalls[k].is_empty(), "stall " + k)
	var l: Dictionary = Game.used.filter(func(x): return not x.has("pc"))[0]
	var h: Dictionary = Game.haggle(l, int(l.price * 0.85))
	check(h.result in ["accept", "counter", "refuse"], "haggle answer " + str(h))
	check(Game.haggle(l, int(l.price)).result == "accept", "full price accepted")
	var before := Game.inventory.size()
	check(Game.buy_listing(l) and Game.inventory.size() == before + 1 and not l in Game.used, "bought a listing")
	var fl: Dictionary = Game.flea[0]
	Game.check_listing(fl)
	check(fl.checked, "looked at it in person")
	var lot: Dictionary = Game.stalls.auction[0]
	var res := Game.bid(lot, int(lot.price) * 3)
	check(res.result in ["won", "outbid"], "auction " + str(res))
	var chip: Dictionary = Game.chip_stall[0]
	check(Game.buy_chip(chip) and Game.chip_count(chip.id) >= 1, "donor chip bought")
	# chip swap on a card with a dead GPU
	var card := Game.make_inst(chip.id)
	Game.set_fault(card, "gpu_dead")
	Game.inventory.append(card)
	check(Game.apply_repair(card, "chip", true) == "nothing", "needs hot air")
	Game.tools["hotair"] = true
	var out := Game.apply_repair(card, "chip", true)
	check(out in ["fixed", "dud"], "chip swap " + out)
	var donor := Game.make_inst("NVIDIA GeForce RTX 3060")
	Game.inventory.append(donor)
	var chips_before := Game.chip_count(donor.id)
	check(Game.salvage_chip(donor) and Game.chip_count(donor.id) == chips_before + 1, "salvaged a chip")
	# wrong method, paid consumables, service job
	var psu := Game.make_inst("Chieftec 500W")
	Game.set_fault(psu, "psu_fuse")
	Game.inventory.append(psu)
	check(Game.apply_repair(psu, "psu_service", true) == "no_help", "service does not fix a fuse")
	Game.tools["solder"] = true
	check(Game.apply_repair(psu, "smd", true) == "fixed" and Game.fault_of(psu) == "", "fuse replaced")
	check(Game.apply_repair(psu, "psu_service", true) == "serviced", "service on a good unit")
	# a bad PSU can take parts with it
	var pc := Game._build_client_pc(Game.RIGS[9])
	Game.set_fault(pc.parts.psu, "psu_short")
	var burnt := ""
	for i in 40:
		burnt = Game.power_surge(pc)
		if burnt != "":
			break
	check(burnt != "" and Game.fault_of(pc.parts[burnt]) == "burnt", "surge burns something")
	check(Game.post_check(pc).reason == "POST_PSU_DEAD" or Game.post_check(pc).reason == "POST_MB" or not Game.post_check(pc).ok, "surged PC is not fine")
	# own build and selling it
	var mine := Game.start_build()
	var plan := plan_build({})
	for cat in Data.CATS:
		if plan.has(cat):
			check(Game.install(mine, inv_new(plan[cat])), "own build " + cat)
	Game.connect_cables(mine, 1.0)
	Game.set_paste(mine, 0.9)
	Game.set_sys(mine, "os", true)
	Game.set_sys(mine, "drv", true)
	var bench: Dictionary = Game.run_bench(mine)
	check(bench.ok and bench.score > 0 and mine.tested, "own build benchmarks %s" % bench.reason)
	var money := Game.money
	check(Game.sell_pc(mine) > 0 and Game.money > money, "sold own PC")
	# selling parts
	var part := Game.make_inst("AMD Ryzen 5 5600", 80)
	Game.inventory.append(part)
	check(Game.list_for_sale(part, Game.value(part)) and Game.selling.size() == 1, "listed for sale")
	for i in 30:
		if Game.selling.is_empty():
			break
		Game.end_day()
	check(Game.selling.is_empty(), "a fair price sells")
	check(Game.pay_debt(100) == 100, "debt paid")
	# places
	Game.level = 5
	Game.minute = 600
	check(Game.travel("radio") > 0 and Game.place == "radio" and Game.city == "c1", "drive to the radio market")
	check(Game.travel("port_market") > 100 and Game.city == "c2", "another city takes longer")
	check(not Game.is_open("tech_surplus") or Game.minute < 1020, "opening hours")
	check(Game.travel("tech_surplus") == 0, "locked by level")
	Game.travel("home")
	Game.money = 6000
	check(Game.upgrade_room() and Game.home == 1, "room upgrade")


func test_v2() -> void:
	fresh()
	Game.skills = {}
	check(not Game.has_skill("bga") and Game.learn("ram") and Game.has_skill("ram"), "learning a skill")
	check(not Game.learn("bga"), "bga needs a higher level")
	var o := story("NM_GALYA")
	var r := Talk.reply({"kind": "order", "order": o}, "Сделаю за %d" % int(o.pay * 1.1))
	check(r.action in ["price", "counter"] and r.lines.size() > 0, "haggle in chat " + str(r))
	var pay := int(o.pay)
	r = Talk.reply({"kind": "order", "order": o}, "Берусь!")
	check(r.action == "accept" and o.accepted and int(o.pay) == pay, "accept in chat " + str(r))
	check(Talk.reply({"kind": "order", "order": o}, "asdfgh").lines.size() >= 2, "unknown text gets a hint")
	for c in Talk.suggest({"kind": "order", "order": o}):
		check(str(c) != "", "quick reply")
	# a whole computer: look, buy, sell to a buyer
	Game.level = 3
	Game.money = 100000
	Game._refresh_markets()
	var lots: Array = (Game.used + Game.flea + Game.stalls.pawn + Game.stalls.scrap).filter(func(x): return x.has("pc"))
	check(not lots.is_empty(), "whole computers on sale")
	var l: Dictionary = lots[0]
	for how in ["look", "open_side", "power_on", "ask"]:
		check(Game.look_listing(l, how).text != "", "look " + how)
	var n := Game.pcs.size()
	check(Game.buy_listing(l) and Game.pcs.size() == n + 1, "bought a computer")
	var mine: Dictionary = Game.pcs[-1]
	check(Game.list_pc(mine, Game.pc_value(mine)) and Game.buyers_for(mine).size() == 1, "listed for sale")
	var sale: Dictionary = Game.buyers_for(mine)[0]
	var money := Game.money
	Talk.reply({"kind": "buyer", "sale": sale}, "по рукам")
	check(Game.money == money + int(sale.offer) and not mine in Game.pcs, "sold to a buyer")
	# staff
	Game.home = 2
	Game.level = 5
	check(Game.hire("arsen"), "hired a seller")
	Game.end_day()
	check(Game.workers.size() == 1, "a paid worker stays")


func test_save_load() -> void:
	Game.rng.seed = 5
	fresh()
	var o := story("NM_GALYA")
	Game.accept(o)
	var pc := Game.pickup(o)
	Game.uninstall(pc, "ram")
	Game.tools["strap"] = true
	Game.money = 333
	Game.save_game()
	var inv_u: int = Game.inventory[-1].u
	var order_count := Game.orders.size()
	Game.money = 0
	Game.inventory.clear()
	check(Game.load_game(), "load")
	check(Game.money == 333 and Game.tools.has("strap") and Game.orders.size() == order_count, "state restored")
	check(Game.inventory.size() == 1 and Game.inventory[0].u == inv_u and typeof(Game.inventory[0].c) == TYPE_INT, "inventory restored with int fields")
	var o2 := story("NM_GALYA")
	var pc2 := Game.order_pc(o2)
	check(not pc2.is_empty() and Game.bench().uid == pc2.uid and typeof(pc2.paste) == TYPE_FLOAT, "PC restored")
	check(Game.install(pc2, Game.inventory[0]), "can continue after loading")
	# an old or damaged save must still load
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"day": 3, "money": 50, "inventory": [{"u": 9, "id": "No Such Part"}], "settings": {"lang": "en"}}))
	f.close()
	check(Game.load_game(), "load a minimal save")
	check(Game.day == 3 and Game.money == 50 and Game.inventory.is_empty() and Game.settings.lang == "en" and Game.settings.has("sound"), "defaults filled")
	Game.end_day()
	check(Game.day == 4, "plays on after a minimal save")
	f = FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"day": 2, "orders": [{"uid": 5, "type": "clean", "client": "NM_ANNA", "stage": "on_bench",
		"accepted": true, "pc": 7}, {"uid": 6}], "pcs": [{"uid": 7, "owner": "client", "order": 5}]}))
	f.close()
	check(Game.load_game() and Game.orders.size() == 1, "load a save with half-filled orders")
	var half: Dictionary = Game.order_pc(Game.orders[0])
	check(not Game.deliver_issues(Game.orders[0], half).is_empty(), "half-filled order is checked without errors")
	Game.end_day()
	check(Game.day == 3, "plays on after half-filled orders")
	DirAccess.remove_absolute(Game.SAVE_PATH)
	check(not Game.load_game(), "no save")
	Game.settings.lang = "ru"
