extends Node
## Game state and rules of PC Master 2. Only this script changes money, parts, orders and time;
## the shell UI and the 3D world call these methods. Public API: knowledge/core_api.md.

signal changed
signal inventory_changed
signal pcs_changed
signal orders_changed
signal market_changed
signal messages_changed
signal place_changed
signal city_changed
signal day_ended(summary: Dictionary)
signal level_up(level: int)
signal notify(text: String, kind: String)
signal quest_changed
signal reviewed(review: Dictionary)
signal earned(amount: int)
signal xp_gained(amount: int)
signal clock_changed(minute: int)
signal skills_changed
signal workers_changed

const SAVE_PATH := "user://savegame.json"
const DAY_START := 480
const LATE_MINUTE := 1320
const START_MONEY := 120
const START_DEBT := 1500
const CLOCK_SPEED := 0.6   # game minutes per real second
const METHOD_COST := {"caps": 8, "smd": 5, "conn": 12, "fan": 12, "battery": 3, "gpu_service": 9, "psu_service": 2, "bga": 10}
## JSON numbers come back as floats: these keys stay float, whole numbers elsewhere become int.
const FLOAT_KEYS := ["d", "paste", "cables", "hue"]
const SAVE_KEYS := ["money", "debt", "rep", "xp", "level", "day", "minute", "home", "place", "city", "tools", "inventory", "pcs",
	"bench_pc", "orders", "threads", "unread", "deliveries", "used", "flea", "stalls", "selling", "chips", "chip_stall", "reviews",
	"stats", "today", "event", "quest_i", "daily", "settings", "started", "tutorial", "week_paid", "skills", "sales", "workers",
	"home_city", "streak", "_uid", "bought_talks", "lessons", "boxes", "gifts", "passed"]

## Typical computers clients bring. tier follows the player level.
const RIGS := [
	{"tier": 1, "mb": "Gigabyte GA-B75M-D3H", "cpu": ["Intel Core i3-2120", "Intel Core i5-3470"], "ram": ["Kingston ValueRAM 4GB DDR3-1600", "Kingston HyperX Fury 8GB DDR3-1600"],
		"gpu": ["", "", "NVIDIA GeForce GT 710"], "cool": ["Intel Stock Cooler"], "sto": ["WD Blue 500GB", "WD Blue 1TB"], "psu": ["AeroCool VX Plus 450W", "Chieftec 500W"], "case": ["OEM Office Tower"]},
	{"tier": 1, "mb": "ASUS H81M-K", "cpu": ["Intel Core i5-4460", "Intel Core i7-4790K"], "ram": ["Kingston HyperX Fury 8GB DDR3-1600"],
		"gpu": ["", "NVIDIA GeForce GTX 1050 Ti"], "cool": ["Intel Stock Cooler"], "sto": ["WD Blue 1TB", "Kingston A400 240GB"], "psu": ["Chieftec 500W"], "case": ["DeepCool MATREXX 30"]},
	{"tier": 1, "mb": "Gigabyte GA-78LMT-USB3", "cpu": ["AMD FX-6300"], "ram": ["Kingston HyperX Fury 8GB DDR3-1600", "Corsair Vengeance 16GB DDR3-1866"],
		"gpu": ["NVIDIA GeForce GT 710", "NVIDIA GeForce GTX 1050 Ti"], "cool": ["AMD FX Stock Cooler"], "sto": ["WD Blue 1TB"], "psu": ["AeroCool VX Plus 450W"], "case": ["OEM Office Tower"]},
	{"tier": 1, "mb": "ASUS PRIME B450M-A", "cpu": ["AMD Ryzen 5 1600"], "ram": ["Crucial 8GB DDR4-2400"],
		"gpu": ["NVIDIA GeForce GT 710", "NVIDIA GeForce GTX 1050 Ti"], "cool": ["AMD Wraith Stealth"], "sto": ["WD Blue 1TB", "Kingston A400 240GB"], "psu": ["AeroCool VX Plus 450W"], "case": ["DeepCool MATREXX 30"]},
	{"tier": 2, "mb": "ASUS H110M-K", "cpu": ["Intel Core i5-7500"], "ram": ["Crucial 8GB DDR4-2400"],
		"gpu": ["", "NVIDIA GeForce GTX 1050 Ti"], "cool": ["Intel Stock Cooler"], "sto": ["WD Blue 1TB"], "psu": ["Cooler Master MWE 550 Bronze V2", "Chieftec 500W"], "case": ["DeepCool MATREXX 30"]},
	{"tier": 2, "mb": "ASUS PRIME H310M-E", "cpu": ["Intel Core i5-9400F"], "ram": ["Kingston FURY Beast 16GB DDR4-3200"],
		"gpu": ["NVIDIA GeForce GTX 1060 6GB", "NVIDIA GeForce GTX 1650"], "cool": ["Intel Stock Cooler", "DeepCool GAMMAXX 400"], "sto": ["Kingston A400 240GB", "Samsung 870 EVO 500GB"], "psu": ["Cooler Master MWE 550 Bronze V2"], "case": ["Cooler Master MasterBox Q300L"]},
	{"tier": 2, "mb": "ASRock H410M-HDV", "cpu": ["Intel Core i3-10100F", "Intel Core i5-10400F"], "ram": ["Kingston FURY Beast 16GB DDR4-3200"],
		"gpu": ["NVIDIA GeForce GTX 1650", "NVIDIA GeForce GTX 1060 6GB"], "cool": ["Intel Stock Cooler"], "sto": ["Samsung 870 EVO 500GB", "Kingston NV2 500GB"], "psu": ["Corsair CX650"], "case": ["DeepCool MATREXX 30"]},
	{"tier": 2, "mb": "ASUS PRIME B450M-A", "cpu": ["AMD Ryzen 5 3600"], "ram": ["Kingston FURY Beast 16GB DDR4-3200"],
		"gpu": ["NVIDIA GeForce GTX 1060 6GB", "NVIDIA GeForce RTX 2060", "AMD Radeon RX 580 8GB"], "cool": ["AMD Wraith Stealth", "DeepCool AK400"], "sto": ["Samsung 870 EVO 500GB"], "psu": ["Corsair CX650"], "case": ["Cooler Master MasterBox Q300L"]},
	{"tier": 2, "mb": "Gigabyte B550 AORUS ELITE", "cpu": ["AMD Ryzen 5 5600"], "ram": ["Kingston FURY Beast 16GB DDR4-3200", "G.Skill Ripjaws V 32GB DDR4-3600"],
		"gpu": ["NVIDIA GeForce RTX 2060", "NVIDIA GeForce RTX 3060"], "cool": ["Cooler Master Hyper 212 EVO", "DeepCool GAMMAXX 400"], "sto": ["Kingston NV2 500GB"], "psu": ["Corsair CX650"], "case": ["Corsair 4000D Airflow"]},
	{"tier": 3, "mb": "ASUS PRIME H610M-K D4", "cpu": ["Intel Core i5-12400F"], "ram": ["Kingston FURY Beast 16GB DDR4-3200"],
		"gpu": ["NVIDIA GeForce RTX 3060", "NVIDIA GeForce RTX 4060", "AMD Radeon RX 6600"], "cool": ["DeepCool AK400"], "sto": ["WD Black SN770 1TB"], "psu": ["Corsair CX650"], "case": ["NZXT H5 Flow"]},
	{"tier": 3, "mb": "MSI PRO B760M-A WIFI", "cpu": ["Intel Core i5-13600K"], "ram": ["Kingston FURY Beast 32GB DDR5-5600"],
		"gpu": ["NVIDIA GeForce RTX 4070 SUPER", "AMD Radeon RX 7800 XT"], "cool": ["Thermalright Peerless Assassin 120 SE"], "sto": ["Samsung 990 PRO 2TB"], "psu": ["Corsair RM850x"], "case": ["Corsair 4000D Airflow"]},
	{"tier": 3, "mb": "Gigabyte A620M GAMING X", "cpu": ["AMD Ryzen 5 7600"], "ram": ["Crucial 16GB DDR5-4800", "Kingston FURY Beast 32GB DDR5-5600"],
		"gpu": ["NVIDIA GeForce RTX 4060", "NVIDIA GeForce RTX 5060", "Intel Arc B580"], "cool": ["DeepCool AK400"], "sto": ["WD Black SN770 1TB"], "psu": ["Cooler Master MWE 550 Bronze V2"], "case": ["Cooler Master MasterBox Q300L"]},
	{"tier": 3, "mb": "ASUS TUF GAMING B650-PLUS WIFI", "cpu": ["AMD Ryzen 7 7800X3D"], "ram": ["G.Skill Trident Z5 RGB 32GB DDR5-6000"],
		"gpu": ["NVIDIA GeForce RTX 4070 SUPER", "AMD Radeon RX 9070 XT"], "cool": ["Thermalright Peerless Assassin 120 SE", "Arctic Liquid Freezer III 240"], "sto": ["Samsung 990 PRO 2TB"], "psu": ["Seasonic Focus GX-850"], "case": ["be quiet! Pure Base 500DX"]},
	{"tier": 3, "mb": "MSI MAG B860 TOMAHAWK WIFI", "cpu": ["Intel Core Ultra 5 245K"], "ram": ["Kingston FURY Beast 32GB DDR5-5600"],
		"gpu": ["NVIDIA GeForce RTX 5060", "NVIDIA GeForce RTX 4060"], "cool": ["Thermalright Peerless Assassin 120 SE"], "sto": ["WD Black SN770 1TB"], "psu": ["Seasonic Focus GX-650"], "case": ["NZXT H5 Flow"]},
	{"tier": 0, "mb": "ASUS P8H61-M LX", "cpu": ["Intel Celeron G530", "Intel Pentium G2030"], "ram": ["Samsung 2GB DDR3-1333", "Kingston 4GB DDR3-1333"],
		"gpu": ["", "", "NVIDIA GeForce GTX 660"], "cool": ["Intel Stock Cooler"], "sto": ["Hitachi 160GB", "Seagate Barracuda 500GB"], "psu": ["Noname 400W"], "case": ["Office ATX Case", "OEM Office Tower"]},
	{"tier": 0, "mb": "MSI H81M-P33", "cpu": ["Intel Celeron G1840", "Intel Pentium G3258"], "ram": ["Kingston 4GB DDR3-1333"],
		"gpu": ["", "NVIDIA GeForce GT 710"], "cool": ["Intel Stock Cooler"], "sto": ["Seagate Barracuda 500GB", "WD Blue 500GB"], "psu": ["Noname 400W", "Chieftec 500W"], "case": ["OEM Office Tower"]},
	{"tier": 0, "mb": "Gigabyte H110M-S2H", "cpu": ["Intel Celeron G3930", "Intel Pentium G4560"], "ram": ["Crucial 8GB DDR4-2666"],
		"gpu": ["", "NVIDIA GeForce GTX 750 Ti"], "cool": ["Intel Stock Cooler"], "sto": ["WD Blue 500GB"], "psu": ["Noname 400W"], "case": ["OEM Office Tower"]},
	{"tier": 0, "mb": "Gigabyte GA-970A-DS3P", "cpu": ["AMD Athlon II X4 640"], "ram": ["Kingston 4GB DDR3-1333"],
		"gpu": ["NVIDIA GeForce GT 710", "NVIDIA GeForce GTX 660"], "cool": ["AMD FX Stock Cooler"], "sto": ["Hitachi 160GB"], "psu": ["Noname 400W"], "case": ["Office ATX Case"]},
	{"tier": 4, "mb": "ASUS ROG CROSSHAIR X870E HERO", "cpu": ["AMD Ryzen 9 9950X3D"], "ram": ["Corsair Dominator Titanium 64GB DDR5-6600"],
		"gpu": ["NVIDIA GeForce RTX 5090"], "cool": ["Lian Li Galahad II 360", "Arctic Liquid Freezer III 360"], "sto": ["Samsung 990 PRO 4TB"], "psu": ["ASUS ROG Thor 1600W", "Corsair HX1200i"], "case": ["Lian Li O11 Dynamic EVO", "NZXT H9 Flow"]},
	{"tier": 4, "mb": "Gigabyte Z790 AORUS ELITE AX", "cpu": ["Intel Core i9-14900K"], "ram": ["G.Skill Trident Z5 RGB 32GB DDR5-6000"],
		"gpu": ["NVIDIA GeForce RTX 4090"], "cool": ["NZXT Kraken Elite 360"], "sto": ["Samsung 990 PRO 2TB"], "psu": ["be quiet! Dark Power 13 1000W"], "case": ["be quiet! Dark Base 701"]},
	{"tier": 4, "mb": "MSI MAG X870 TOMAHAWK", "cpu": ["AMD Ryzen 7 9800X3D"], "ram": ["Corsair Vengeance 32GB DDR5-6000"],
		"gpu": ["NVIDIA GeForce RTX 5080"], "cool": ["Thermalright Peerless Assassin 120 SE"], "sto": ["WD Black SN850X 2TB"], "psu": ["Seasonic Focus GX-850"], "case": ["Fractal Design North"]},
]
const SELLERS := ["SELLER_1", "SELLER_2", "SELLER_3", "SELLER_4", "SELLER_5", "SELLER_6"]

var money := START_MONEY
var debt := START_DEBT
var rep := 0
var xp := 0
var level := 1
var day := 1
var minute := DAY_START
var home := 0
var place := "home"
var city := "c1"
var tools := {}
var inventory: Array = []
var pcs: Array = []
var bench_pc := -1
var orders: Array = []
var threads := {}
var unread := {}
var deliveries: Array = []
var used: Array = []
## listings already bought: their talks stay in the messenger
var bought_talks: Array = []
var flea: Array = []
var stalls := {}          # "pawn", "scrap", "auction", "club", "port_market", "tech_surplus" -> listings
var selling: Array = []
var chips := {}
var chip_stall: Array = []
var reviews: Array = []
var stats := {}
var today := {}
var event := {"id": "", "left": 0}
var quest_i := 0
var daily: Array = []
var boxes := {}           # unopened boxes: kind -> number
var gifts := {"last": 0, "row": 0}   # real day of the last gift, gifts in a row
var passed := {}          # masters already overtaken
var settings := {"lang": "ru", "sound": true, "vibro": true, "hints": false}
var started := false
var tutorial := 0
var week_paid := 0
var skills := {}
## video lessons: {id: {"seen", "stars"}} (scripts/learn/lessons.gd)
var lessons := {}
## a lesson is running: time, experience, counters and saving stand still
var sandbox := false
var sales: Array = []      # buyers of your computers: {uid, pc, name, persona, offer, max, day, works, mem}
var workers: Array = []    # {id, role, name, level, wage, busy}
var home_city := "c1"
var streak := 0            # perfect orders in a row (pay bonus up to +25%)
var hints: bool:
	get:
		return bool(settings.get("hints", false))
	set(v):
		settings["hints"] = v
var paused := 0
var autosave := true
var clock_speed := CLOCK_SPEED
var rng := RandomNumberGenerator.new()
var _uid := 100
var _clock := 0.0


func _ready() -> void:
	rng.randomize()
	_reset()


func _process(delta: float) -> void:
	if not started or paused > 0 or clock_speed <= 0.0:
		return
	_clock += delta * clock_speed
	if _clock >= 5.0:
		var n := int(_clock)
		_clock -= n
		add_time(n)


func uid() -> int:
	_uid += 1
	return _uid


# ---------------------------------------------------------------- new game, save, load

func _reset() -> void:
	money = START_MONEY
	debt = START_DEBT
	rep = 0
	xp = 0
	level = 1
	day = 1
	minute = DAY_START
	home = 0
	place = "home"
	city = "c1"
	tools = {}
	inventory = []
	pcs = []
	bench_pc = -1
	orders = []
	threads = {}
	unread = {}
	deliveries = []
	used = []
	bought_talks = []
	flea = []
	stalls = {}
	selling = []
	chips = {}
	chip_stall = []
	reviews = []
	stats = {}
	today = _new_today()
	event = {"id": "", "left": 0}
	quest_i = 0
	daily = []
	boxes = {}
	gifts = {"last": 0, "row": 0}
	passed = {}
	started = false
	tutorial = 0
	week_paid = 0
	skills = {}
	lessons = {}
	sales = []
	workers = []
	home_city = "c1"
	streak = 0
	_clock = 0.0


func _new_today() -> Dictionary:
	return {"spent": 0, "income": 0, "orders": 0}


func new_game() -> void:
	_reset()
	started = true
	_story_orders()
	_refresh_markets()
	_new_daily()
	_emit_all()
	_autosave()


func _emit_all() -> void:
	changed.emit()
	inventory_changed.emit()
	pcs_changed.emit()
	orders_changed.emit()
	market_changed.emit()
	messages_changed.emit()
	quest_changed.emit()
	place_changed.emit()
	city_changed.emit()
	clock_changed.emit(minute)


func _autosave() -> void:
	if autosave and started:
		save_game()


func save_game() -> void:
	if sandbox:
		return
	var data := {"v": 2}
	for k in SAVE_KEYS:
		data[k] = get(k)
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(SAVE_PATH + ".tmp", SAVE_PATH)


## False when there is no usable save (the caller then calls new_game()).
func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or not data.has("day"):
		return false
	_reset()
	data = _fix_numbers(data, "")
	var had_skills: bool = data.has("skills")
	for k in SAVE_KEYS:
		if not data.has(k):
			continue
		var cur = get(k)
		if typeof(cur) != typeof(data[k]):
			continue
		if k == "settings":
			settings.merge(data[k], true)
		else:
			set(k, data[k])
	_repair_save()
	if not had_skills and day > 1:
		for id in Data.SKILLS:          # an experienced repairer of an older save knows the basics
			if not Data.SKILLS[id].advanced:
				skills[id] = true
		if tools.has("hotair"):
			skills["bga"] = true
			skills["chip_swap"] = true
		if int(stats.get("cables", 0)) > 0 or level >= 5:
			skills["cable_mgmt"] = true
	started = true
	_emit_all()
	return true


func _fix_numbers(v, key: String):
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = _fix_numbers(v[k], str(k))
			return out
		TYPE_ARRAY:
			var arr := []
			for x in v:
				arr.append(_fix_numbers(x, key))
			return arr
		TYPE_FLOAT:
			if key in FLOAT_KEYS:
				return v
			return int(v) if v == floorf(v) else v
	return v


## Drops parts that no longer exist in the catalog and fills fields an older save did not have.
func _repair_save() -> void:
	inventory = inventory.filter(func(i): return Data.parts.has(i.get("id", "")))
	selling = selling.filter(func(s): return Data.parts.has(s.get("inst", {}).get("id", "")))
	var keep := func(l): return l.has("pc") or Data.parts.has(l.get("id", ""))
	used = used.filter(keep)
	flea = flea.filter(keep)
	bought_talks = bought_talks.filter(keep)
	for k in stalls:
		stalls[k] = stalls[k].filter(keep)
	for m in [used, flea, bought_talks] + stalls.values():
		for l in m:
			if l.has("pc"):
				_repair_pc(l.pc)
	workers = workers.filter(func(w): return Data.WORKERS.any(func(i): return i.id == w.get("id", "")))
	pcs = pcs.filter(func(pc): return pc.has("uid"))
	for pc in pcs:
		_repair_pc(pc)
	orders = orders.filter(func(o): return o.has("uid") and o.has("type") and Data.CLIENTS.has(o.get("client", "")))
	for o in orders:
		var info: Dictionary = Data.CLIENTS[o.client]
		o.merge({"who": info.who, "pers": info.pers, "hue": float(info.hue), "sym": "SYM_NOPOST", "fault": "", "pay": 0,
			"labor": 0, "budget": 0, "deposit": 0, "req": "", "need": {}, "cat": "", "fault_u": -1, "orig": "", "repl": "",
			"deadline": day + 2, "accepted": false, "stage": "offer", "house": 0, "pc": -1, "pcdata": {}, "made": day,
			"haggled": false, "paste": false, "job": false, "fails": 0, "mem": {}})
		var d: Dictionary = o.get("pcdata", {})
		if not d.is_empty():
			_repair_pc(d)
	if not event.has("id"):
		event = {"id": "", "left": 0}
	for k in ["spent", "income", "orders"]:
		if not today.has(k):
			today[k] = 0


func _repair_pc(pc: Dictionary) -> void:
	if not pc.has("parts"):
		pc["parts"] = {}
	for cat in pc.parts.keys():
		if not Data.parts.has(pc.parts[cat].get("id", "")):
			pc.parts.erase(cat)
	if not pc.has("flags"):
		pc["flags"] = {}
	var sys: Dictionary = _new_sys()
	sys.merge(pc.flags.get("sys", {}), true)
	pc.flags["sys"] = sys
	for cat in pc.parts:
		var fl: Dictionary = _default_flags(pc.parts[cat])
		fl.merge(pc.flags.get(cat, {}), true)
		pc.flags[cat] = fl
	for k in [["paste", 0.6], ["order", -1], ["tested", false], ["score", 0], ["temp", 0], ["name", ""], ["owner", "me"]]:
		if not pc.has(k[0]):
			pc[k[0]] = k[1]


# ---------------------------------------------------------------- parts, PCs, assembly

func make_inst(id: String, cond := 100, dirt := 0.0, broken := false) -> Dictionary:
	var inst := {"u": uid(), "id": id, "c": int(cond), "d": float(dirt), "b": false, "k": false, "f": ""}
	var cat := str(Data.get_part(id).get("cat", ""))
	if cat == "gpu" or cat == "psu":
		inst["s"] = 1
	if broken and not Data.get_part(id).is_empty():
		set_fault(inst, pick_fault(id))
	return inst


func part(inst: Dictionary) -> Dictionary:
	return Data.get_part(str(inst.get("id", "")))


func _new_sys() -> Dictionary:
	return {"front": false, "os": false, "xmp": false, "cables": 0.5, "drv": false, "virus": 0}


func _new_pc_data(pc_owner: String) -> Dictionary:
	return {"uid": uid(), "owner": pc_owner, "name": "", "parts": {}, "flags": {"sys": _new_sys()}, "paste": 0.0,
		"order": -1, "tested": false, "score": 0, "temp": 0}


func new_pc(pc_owner: String) -> Dictionary:
	var pc := _new_pc_data(pc_owner)
	pcs.append(pc)
	pcs_changed.emit()
	return pc


func find_pc(pc_uid: int) -> Dictionary:
	for pc in pcs:
		if int(pc.uid) == pc_uid:
			return pc
	return {}


func bench() -> Dictionary:
	return find_pc(bench_pc)


func put_on_bench(pc: Dictionary) -> void:
	bench_pc = int(pc.get("uid", -1))
	pcs_changed.emit()


## A new empty computer of your own on the bench (to sell later).
func start_build() -> Dictionary:
	var pc := new_pc("me")
	stats["builds_started"] = int(stats.get("builds_started", 0)) + 1
	pc.name = tr("PC_MINE").format({"n": stats["builds_started"]})
	put_on_bench(pc)
	return pc


func _needs_power(p: Dictionary) -> bool:
	return int(p.get("tdp", 0)) > 75


func _default_flags(inst: Dictionary) -> Dictionary:
	var p := part(inst)
	match str(p.get("cat", "")):
		"case":
			return {"panel": false}
		"mb":
			return {"screws": true}
		"cpu":
			return {"ok": true}
		"cool":
			return {"film": false, "fan": false, "order": true, "paste": true}
		"ram":
			return {"dual": int(p.sticks) >= 2}
		"gpu":
			return {"screw": true, "power": not _needs_power(p)}
		"sto":
			return {"cable": str(p.kind) == "nvme"}
		"psu":
			return {"atx": false, "eps": false, "fan_down": true}
	return {}


## "" when the part can go into this PC, otherwise an ERR_* text key.
func fit_error(pc: Dictionary, inst: Dictionary) -> String:
	var p := part(inst)
	if p.is_empty() or pc.is_empty():
		return "ERR_UNKNOWN"
	var cat: String = p.cat
	var ps: Dictionary = pc.parts
	if ps.has(cat):
		return "ERR_SLOT"
	var need := {"mb": "case", "cpu": "mb", "cool": "cpu", "ram": "mb", "gpu": "mb", "psu": "case"}
	if need.has(cat) and not ps.has(need[cat]):
		return "ERR_NEED_" + str(need[cat]).to_upper()
	var mb: Dictionary = part(ps.mb) if ps.has("mb") else {}
	var box: Dictionary = part(ps.case) if ps.has("case") else {}
	match cat:
		"mb":
			if str(p.form) == "ATX" and str(box.form) == "mATX":
				return "ERR_FORM"
		"cpu":
			if str(p.socket) != str(mb.socket):
				if str(p.socket).begins_with("LGA1151") and str(mb.socket).begins_with("LGA1151"):
					return "ERR_CHIPSET"
				return "ERR_SOCKET"
		"cool":
			if not str(mb.socket) in p.sockets:
				return "ERR_COOL_SOCKET"
			if str(p.kind) == "aio":
				if int(p.rad) > int(box.rad):
					return "ERR_RADIATOR"
			elif int(p.height) > int(box.max_cool):
				return "ERR_HEIGHT"
		"ram":
			if str(p.type) != str(mb.ram):
				return "ERR_RAM_TYPE"
		"gpu":
			if int(p.length) > int(box.get("max_gpu", 999)):
				return "ERR_GPU_LEN"
		"sto":
			if str(p.kind) == "nvme":
				if not ps.has("mb"):
					return "ERR_NEED_MB"
				if not mb.m2:
					return "ERR_M2"
			elif not ps.has("case"):
				return "ERR_NEED_CASE"
	return ""


func _inv_index(inst: Dictionary) -> int:
	for i in inventory.size():
		if int(inventory[i].u) == int(inst.get("u", -1)):
			return i
	return -1


## Moves a part from the inventory into the PC. flags override the defaults
## (screws, seating and film are done by default; cables are never connected yet).
func install(pc: Dictionary, inst: Dictionary, flags := {}) -> bool:
	var err := fit_error(pc, inst)
	if err == "" and _is_clients(inst) and int(inst.cl) != int(pc.uid):
		err = "NOTE_CLIENT_PART"
	if err != "":
		notify.emit(tr(err), "bad")
		return false
	var p := part(inst)
	var cat: String = p.cat
	var i := _inv_index(inst)
	if i >= 0:
		inventory.remove_at(i)
	pc.parts[cat] = inst
	var fl: Dictionary = _default_flags(inst)
	fl.merge(flags, true)
	pc.flags[cat] = fl
	if int(inst.get("cl", -1)) == int(pc.uid):
		inst.erase("cl")                # the client's own part goes back into their PC
	else:
		inst.erase("cl")
		inst["own"] = true
	match cat:
		"cool":
			pc.paste = 0.75 if fl.paste else 0.0
		"sto":
			pc.flags.sys.os = bool(inst.get("os", false))
			pc.flags.sys.drv = bool(inst.get("drv", false))
			pc.flags.sys.virus = int(inst.get("virus", 0))
		"mb":
			pc.flags.sys.xmp = false
	# static electricity: without a wrist strap sensitive parts can get hurt
	if not sandbox and not tools.has("strap") and level >= 2 and cat in ["mb", "cpu", "ram", "gpu"] and rng.randf() < 0.04:
		inst.c = maxi(5, int(inst.c) - rng.randi_range(8, 15))
		notify.emit(tr("NOTE_ESD"), "warn")
	pc.tested = false
	add_time(5)
	bump("installs")
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(pc)
	return true


func uninstall_error(pc: Dictionary, cat: String) -> String:
	var ps: Dictionary = pc.get("parts", {})
	if not ps.has(cat):
		return "ERR_EMPTY"
	match cat:
		"case":
			if ps.size() > 1:
				return "ERR_REMOVE_ALL"
		"mb":
			for k in ["cpu", "cool", "ram", "gpu"]:
				if ps.has(k):
					return "ERR_REMOVE_FIRST"
			if ps.has("sto") and str(part(ps.sto).kind) == "nvme":
				return "ERR_REMOVE_FIRST"
		"cpu":
			if ps.has("cool"):
				return "ERR_REMOVE_COOL"
	return ""


## Takes a part out of the PC into the inventory (marked "cl" when it belongs to the client).
func uninstall(pc: Dictionary, cat: String) -> bool:
	var err := uninstall_error(pc, cat)
	if err != "":
		notify.emit(tr(err), "warn")
		return false
	var inst: Dictionary = pc.parts[cat]
	var sys: Dictionary = pc.flags.sys
	pc.parts.erase(cat)
	pc.flags.erase(cat)
	match cat:
		"sto":
			inst["os"] = sys.os
			inst["drv"] = sys.drv
			inst["virus"] = sys.virus
			sys.os = false
			sys.drv = false
			sys.virus = 0
		"cool":
			pc.paste = 0.0
		"mb":
			sys.front = false
			sys.xmp = false
			if pc.flags.has("psu"):
				pc.flags.psu.atx = false
				pc.flags.psu.eps = false
		"psu":
			if pc.flags.has("gpu"):
				pc.flags.gpu.power = not _needs_power(part(pc.parts.gpu))
			if pc.flags.has("sto") and str(part(pc.parts.sto).kind) != "nvme":
				pc.flags.sto.cable = false
		"case":
			sys.front = false
	if str(pc.owner) == "client" and not inst.get("own", false):
		inst["cl"] = int(pc.uid)
	inst.erase("own")
	if fault_of(inst) == "burnt":
		pc.erase("smoked")
	inventory.append(inst)
	pc.tested = false
	add_time(3)
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(pc)
	return true


## Sets one assembly flag, e.g. set_flag(pc, "gpu", "power", true).
func set_flag(pc: Dictionary, cat: String, key: String, v) -> void:
	if not pc.flags.has(cat):
		return
	pc.flags[cat][key] = v
	pc.tested = false
	pcs_changed.emit()
	_refresh(pc)


## Cables still unplugged: [{cat, key, spot}] ready for set_flag() and the 3D spots.
func cables_missing(pc: Dictionary) -> Array:
	var out := []
	if pc.is_empty():
		return out
	var ps: Dictionary = pc.parts
	var fl: Dictionary = pc.flags
	if ps.has("psu") and ps.has("mb"):
		if not fl.psu.atx:
			out.append({"cat": "psu", "key": "atx", "spot": "atx"})
		if not fl.psu.eps:
			out.append({"cat": "psu", "key": "eps", "spot": "eps"})
	if ps.has("cool") and not fl.cool.fan:
		out.append({"cat": "cool", "key": "fan", "spot": "fan_hdr"})
	if ps.has("gpu") and ps.has("psu") and not fl.gpu.power:
		out.append({"cat": "gpu", "key": "power", "spot": "gpu_power"})
	if ps.has("sto") and ps.has("psu") and not fl.sto.cable:
		out.append({"cat": "sto", "key": "cable", "spot": "sto"})
	if ps.has("mb") and ps.has("case") and not fl.sys.front:
		out.append({"cat": "sys", "key": "front", "spot": "front"})
	return out


## Plugs every missing cable. quality 0..1 is how neatly they were routed.
func connect_cables(pc: Dictionary, quality := 0.75) -> void:
	for c in cables_missing(pc):
		pc.flags[c.cat][c.key] = true
	if not has_skill("cable_mgmt"):
		quality = minf(quality, 0.55)          # tidy cable routing needs the video first
	pc.flags.sys.cables = clampf(quality + (0.2 if tools.has("ties") else 0.0), 0.0, 1.0)
	add_time(6)
	pcs_changed.emit()
	_refresh(pc)


func pc_dirt(pc: Dictionary) -> float:
	var w := {"case": 2.0, "cool": 2.0, "gpu": 1.5, "psu": 1.5, "mb": 1.0, "ram": 0.4, "cpu": 0.0, "sto": 0.4}
	var tot := 0.0
	var sum := 0.0
	for cat in pc.get("parts", {}):
		var k: float = w.get(cat, 1.0)
		tot += k
		sum += k * float(pc.parts[cat].get("d", 0.0))
	return 0.0 if tot <= 0.0 else sum / tot


func set_dust(pc: Dictionary, cat: String, d: float) -> void:
	if pc.parts.has(cat):
		pc.parts[cat].d = clampf(d, 0.0, 1.0)
		_refresh(pc)


func finish_clean(pc: Dictionary) -> void:
	for cat in pc.parts:
		pc.parts[cat].d = 0.0 if tools.has("compressor") else minf(float(pc.parts[cat].d), 0.06)
	add_time(20 if tools.has("compressor") else 40)
	bump("cleans")
	add_xp(6)
	pcs_changed.emit()
	_refresh(pc)


func set_paste(pc: Dictionary, q: float) -> void:
	pc.paste = clampf(q * (1.1 if tools.has("paste_pro") else 1.0) * (1.0 if has_skill("paste") else 0.85), 0.0, 1.0)
	if pc.flags.has("cool"):
		pc.flags.cool.paste = true
	pc.tested = false
	add_time(10)
	bump("repaste")
	pcs_changed.emit()
	_refresh(pc)


## The operating system "Okna 11": key is "front", "os", "xmp", "cables", "drv" or "virus".
func set_sys(pc: Dictionary, key: String, v) -> void:
	var sys: Dictionary = pc.flags.sys
	var was = sys.get(key)
	sys[key] = v
	if key in ["os", "drv", "virus"] and pc.parts.has("sto"):
		pc.parts.sto[key] = v
	if was != v:
		add_time({"os": 25, "drv": 10, "virus": 15, "xmp": 3}.get(key, 0))
		if key == "os" and v:
			bump("os_installs")
		if key == "virus" and int(v) == 0:
			bump("virus_removed")
	pcs_changed.emit()
	_refresh(pc)


# ---------------------------------------------------------------- POST and benchmark

# The hands-on bench keeps loose states in pc.flags; a missing key means "assembled properly".
var _phys_script = null


func _phys():
	if _phys_script == null:
		_phys_script = load("res://scripts/bench/phys.gd")        # loaded late: it uses Game itself
	return _phys_script


## Something is not fixed down or not seated: screws, standoffs, latches, memory, card, M.2 drive.
func is_loose(pc: Dictionary) -> bool:
	if pc.is_empty():
		return false
	var ph = _phys()
	var ps: Dictionary = pc.parts
	for pair in [["mb", 63], ["cool", 15], ["psu", 15]]:
		if ps.has(pair[0]) and int(ph.bits(pc, pair[0], "scr", pair[1])) != int(pair[1]):
			return true
	if ps.has("gpu") and not ph.on(pc, "gpu", "screw", true):
		return true
	return _bad_standoffs(pc) or (ph.contact_view(pc).parts as Dictionary).size() < ps.size()


func _bad_standoffs(pc: Dictionary) -> bool:
	var ph = _phys()
	return pc.parts.has("mb") and pc.parts.has("case") and int(ph.standoffs(pc)) != int(ph.standoffs_for(ph.matx(pc)))


## What happens when the power button is pressed. reason is a text key.
func post_check(pc: Dictionary) -> Dictionary:
	var r := {"ok": false, "fan_error": false, "no_boot": false, "cmos_err": false, "slow": false,
		"reason": "POST_OK", "boot": "", "led": "", "beeps": 0}
	if pc.is_empty():
		return _post_fail(r, "nopower", "POST_NO_PSU", "")
	var shorted := _bad_standoffs(pc)
	pc = _phys().contact_view(pc)          # loose memory, card or M.2 drive: no contact
	var ps: Dictionary = pc.parts
	var fl: Dictionary = pc.flags
	var f := {}
	for cat in ps:
		f[cat] = fault_of(ps[cat])
	var boot := func(cat: String) -> String:
		var id: String = f.get(cat, "")
		if id == "":
			return ""
		if id == "burnt":
			return str(Data.BURNT_BOOT.get(cat, "nopost"))
		return str(Data.FAULTS[id].boot)
	if not ps.has("psu"):
		return _post_fail(r, "nopower", "POST_NO_PSU", "")
	if not ps.has("mb"):
		return _post_fail(r, "nopower", "POST_NO_MB", "")
	if boot.call("psu") == "nopower":
		return _post_fail(r, "nopower", "POST_PSU_DEAD", "")
	if shorted:
		return _post_fail(r, "nopower", "POST_SHORT", "")     # the board touches the case
	if not fl.sys.front:
		return _post_fail(r, "nopower", "POST_NO_FRONT", "")
	if not fl.psu.atx:
		return _post_fail(r, "nopower", "POST_NO_ATX", "")
	if boot.call("mb") == "nopost":
		return _post_fail(r, "nopost", "POST_MB", "")
	if not ps.has("cpu"):
		return _post_fail(r, "nopost", "POST_NO_CPU", "CPU")
	if boot.call("cpu") == "nopost" or not fl.cpu.ok:
		return _post_fail(r, "nopost", "POST_CPU", "CPU")
	if not fl.psu.eps:
		return _post_fail(r, "nopost", "POST_NO_EPS", "CPU")
	if not ps.has("ram"):
		r.beeps = 3
		return _post_fail(r, "beeps", "POST_NO_RAM", "DRAM")
	if boot.call("ram") == "beeps":
		r.beeps = 3
		return _post_fail(r, "beeps", "POST_RAM", "DRAM")
	if boot.call("gpu") == "noimage":
		return _post_fail(r, "noimage", "POST_GPU", "VGA")
	if not ps.has("gpu") and not part(ps.cpu).igpu:
		return _post_fail(r, "noimage", "POST_NO_GPU", "VGA")
	if ps.has("gpu") and not fl.gpu.power:
		return _post_fail(r, "noimage", "POST_GPU_POWER", "VGA")
	# the machine passes POST; now the things that show up after it
	if not ps.has("cool") or not fl.cool.fan or f.get("cool", "") in ["cool_fan", "burnt"]:
		r.fan_error = true
		r.reason = "POST_FAN"
	if boot.call("mb") == "cmos_err":
		r.cmos_err = true
		r.reason = "POST_CMOS"
	if not ps.has("sto") or boot.call("sto") == "noboot" or not fl.sto.cable:
		r.no_boot = true
		r.led = "BOOT"
		r.boot = "noboot"
		r.reason = "POST_NO_DISK"
	elif not fl.sys.os:
		r.no_boot = true
		r.boot = "noboot"
		r.reason = "POST_NO_OS"
	elif boot.call("sto") == "slow":
		r.slow = true
		r.reason = "POST_SLOW"
	r.ok = not r.no_boot
	return r


func _post_fail(r: Dictionary, boot: String, reason: String, led: String) -> Dictionary:
	r.boot = boot
	r.reason = reason
	r.led = led
	return r


func _event_info() -> Dictionary:
	return Data.EVENTS.get(str(event.get("id", "")), {})


## Numbers of a benchmark run: performance, temperatures, stability.
func bench_calc(pc: Dictionary) -> Dictionary:
	var r := {"ok": false, "perf": 0, "score": 0, "fps": 0, "temp": 0, "gpu_temp": 0, "idle_temp": 0, "throttle": false,
		"reboot": false, "artifacts": false, "virus": 0, "has_driver": false, "single_channel": false, "load_w": 0, "psu_w": 0, "reason": ""}
	var post := post_check(pc)
	if not post.ok:
		r.reason = post.reason
		return r
	var ps: Dictionary = _phys().contact_view(pc).parts
	var fl: Dictionary = pc.flags
	var cpu := part(ps.cpu)
	var gpu: Dictionary = part(ps.gpu) if ps.has("gpu") else {}
	var psu := part(ps.psu)
	var ambient := 22.0 + float(_event_info().get("heat", 0))
	var case_d := float(ps.case.d) if ps.has("case") else 0.0
	var cap := 15.0
	var temp := ambient
	if ps.has("cool"):
		cap = float(part(ps.cool).cap)
		var cf := fault_of(ps.cool)
		temp += float(ps.cool.d) * 18.0
		temp += (40.0 if fl.cool.film else 0.0) + (30.0 if not fl.cool.fan else 0.0) + (8.0 if not fl.cool.order else 0.0)
	temp += 38.0 * float(cpu.tdp) / cap + (1.0 - float(pc.paste)) * 28.0 + case_d * 8.0
	if ps.has("cool") and fault_of(ps.cool) in ["cool_fan", "cool_pump", "burnt"]:
		temp = maxf(temp + 30.0, 97.0 if fault_of(ps.cool) == "cool_fan" else 100.0)
	var cooler_screws := int(_phys().bits(pc, "cool", "scr", 15))
	if ps.has("cool") and cooler_screws != 15:
		temp = temp + 12.0 if cooler_screws != 0 else maxf(temp, 100.0)
	var cpu_hot := temp >= 95.0
	temp = minf(temp, 100.0)
	var gtemp := 0.0
	if not gpu.is_empty():
		var gf := fault_of(ps.gpu)
		gtemp = ambient + 40.0 + float(ps.gpu.d) * 22.0 + case_d * 8.0 + (32.0 if gf == "gpu_paste" else 0.0) + (28.0 if gf == "gpu_fan" else 0.0)
	var gpu_hot := gtemp >= 90.0
	gtemp = minf(gtemp, 105.0)
	var load_w := float(cpu.tdp) * (1.25 if int(cpu.tdp) >= 105 else 1.0) + float(gpu.get("tdp", 0)) + 60.0
	var psu_w := float(psu.watt) * (0.85 if int(psu.grade) <= 1 else 1.0)
	var pf := fault_of(ps.psu)
	var reboot := load_w > psu_w or (pf != "" and pf != "burnt" and str(Data.FAULTS[pf].boot) == "reboot") or (ps.has("cool") and cooler_screws == 0)
	var ram := part(ps.ram)
	var single: bool = not fl.ram.dual
	var jedec: int = {"DDR3": 1600, "DDR4": 2400, "DDR5": 4800}.get(ram.type, 1600)
	var virus := int(fl.sys.virus)
	var cpu_perf := float(cpu.perf)
	if single:
		cpu_perf *= 0.88
	if not fl.sys.xmp and int(ram.mhz) > jedec:
		cpu_perf *= 0.94
	if cpu_hot:
		cpu_perf *= 0.72
	cpu_perf *= 1.0 - 0.12 * virus
	var gpu_perf := float(gpu.get("perf", 12 if cpu.igpu else 0))
	if not fl.sys.drv:
		gpu_perf *= 0.3
	if gpu_hot:
		gpu_perf *= 0.75
	var score := cpu_perf * 35.0 + gpu_perf * 65.0
	if ps.has("sto") and str(part(ps.sto).kind) == "hdd":
		score *= 0.95
	r.ok = not reboot
	r.perf = int(cpu_perf * 0.35 + gpu_perf * 0.65)
	r.score = int(score)
	r.fps = int(minf(gpu_perf * 1.25, cpu_perf * 2.2))
	r.temp = int(temp)
	r.gpu_temp = int(gtemp)
	r.idle_temp = int(ambient + 6.0 + (temp - ambient) * 0.25)
	r.throttle = cpu_hot or gpu_hot
	r.reboot = reboot
	r.artifacts = ps.has("gpu") and fault_of(ps.gpu) == "gpu_vram"
	r.virus = virus
	r.has_driver = fl.sys.drv
	r.single_channel = single
	r.load_w = int(load_w)
	r.psu_w = int(psu.watt)
	return r


func run_bench(pc: Dictionary) -> Dictionary:
	var res := bench_calc(pc)
	if res.reason == "":
		pc.tested = true
		pc.score = res.score
		pc.temp = res.temp
		add_time(10)
		bump("benchmarks")
		if res.reboot:
			notify.emit(tr("NOTE_REBOOT"), "bad")
		pcs_changed.emit()
		_refresh(pc)
	return res


# ---------------------------------------------------------------- faults and repair

func fault_of(inst: Dictionary) -> String:
	return str(inst.get("f", ""))


func set_fault(inst: Dictionary, f: String) -> void:
	inst["f"] = f
	inst["b"] = f != ""


func pick_fault(id: String, only_dead := false) -> String:
	var p := Data.get_part(id)
	var pool := []
	var tot := 0.0
	for f in Data.FAULTS:
		var fd: Dictionary = Data.FAULTS[f]
		if fd.cat != p.get("cat", "") or int(fd.w) <= 0:
			continue
		if only_dead and fd.fix != "replace":
			continue
		if not _fault_possible(str(f), p):
			continue
		pool.append([f, float(fd.w)])
		tot += float(fd.w)
	if pool.is_empty():
		return "burnt"
	var r := rng.randf() * tot
	for e in pool:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return pool[-1][0]


func _fault_possible(f: String, p: Dictionary) -> bool:
	if f == "cpu_pins":
		return str(p.socket) in Data.PGA_SOCKETS
	if f == "mb_pins":
		return not str(p.socket) in Data.PGA_SOCKETS
	if f == "cool_pump":
		return str(p.kind) == "aio"
	if f == "gpu_conn":
		return _needs_power(p)
	return true


func fault_fix(inst: Dictionary) -> String:
	var f := fault_of(inst)
	return "" if f == "" else str(Data.FAULTS[f].fix)


func can_repair(inst: Dictionary) -> bool:
	var fx := fault_fix(inst)
	return fx != "" and fx != "replace"


## A look with your own eyes: only obvious damage shows up.
func inspect(inst: Dictionary) -> Dictionary:
	inst["seen"] = true
	var f := fault_of(inst)
	if f in Data.EYE_VISIBLE:
		inst["k"] = true
	add_time(3)
	inventory_changed.emit()
	_refresh(_pc_of(inst))
	return {"fault": f if inst.k else "", "seal": int(inst.get("s", -1))}


func reveal(inst: Dictionary) -> void:
	inst["k"] = true
	inst["seen"] = true
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(_pc_of(inst))


## Test on the bench rig. Power supplies need a tester or a multimeter, boards a POST card or a multimeter.
func test_part(inst: Dictionary) -> Dictionary:
	var cat := str(part(inst).get("cat", ""))
	var need := ""
	if cat == "psu" and not (tools.has("psu_tester") or tools.has("multimeter")):
		need = "psu_tester"
	elif cat == "mb" and not (tools.has("postcard") or tools.has("multimeter")):
		need = "postcard"
	if need != "":
		notify.emit(tr("NEED") + ": " + tr("TOOL_" + need.to_upper()), "warn")
		return {"done": false, "need": need, "broken": false, "fault": ""}
	add_time(15)
	inst["seen"] = true
	var f := fault_of(inst)
	if f != "":
		inst["k"] = true
	notify.emit(tr("NOTE_TEST_BAD" if f != "" else "NOTE_TEST_OK").format({"item": Data.short_name(inst.id)}), "bad" if f != "" else "good")
	bump("tests")
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(_pc_of(inst))
	return {"done": true, "need": "", "broken": f != "", "fault": f}


func repair_part(inst: Dictionary, ok: bool, opened := true) -> void:
	var f := fault_of(inst)
	if f == "":
		return
	var fd: Dictionary = Data.FAULTS[f]
	if ok:
		set_fault(inst, "")
		inst["k"] = true
		inst["rep"] = int(inst.get("rep", 0)) + 1
		inst["c"] = maxi(35, int(inst.c) - rng.randi_range(2, 8))
		if opened and int(inst.get("s", -1)) == 1:
			inst["s"] = 0
		money = maxi(0, money - int(fd.get("cost", 0)))
		add_xp(10 + int(float(fd.labor) / 5.0))
		bump("repairs")
		if str(fd.fix) in ["caps", "smd", "conn", "bga", "chip"]:
			bump("solder_repairs")
		notify.emit(tr("REPAIRED").format({"item": Data.short_name(inst.id)}), "good")
	else:
		inst["c"] = int(inst.c) - 20
		if int(inst.c) <= 5:
			inst["c"] = 5
			set_fault(inst, "burnt")
			_stock_if_old(inst.id)
	add_time(25)
	changed.emit()
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(_pc_of(inst))


func method_fixes(inst: Dictionary, m: String) -> bool:
	var f := fault_of(inst)
	return f != "" and (str(Data.FAULTS[f].fix) == m or m in Data.FIX_ALT.get(f, []))


## One repair job (after its minigame): "fixed", "failed", "no_help", "serviced", "nothing" or "dud".
func apply_repair(inst: Dictionary, m: String, ok: bool) -> String:
	var need: String = Data.FIX_TOOL.get(m, "")
	if need != "" and not tools.has(need):
		notify.emit(tr("NEED") + ": " + tr("TOOL_" + need.to_upper()), "warn")
		return "nothing"
	var lesson: String = {"bga": "bga", "chip": "chip_swap"}.get(m, "")
	if lesson != "" and not has_skill(lesson):
		notify.emit(tr("NEED_SKILL").format({"item": tr("SKILL_" + lesson.to_upper())}), "warn")
		return "nothing"
	if m == "chip" and chip_count(inst.id) == 0:
		notify.emit(tr("CHIP_NEED").format({"item": Data.short_name(inst.id)}), "warn")
		return "nothing"
	var f := fault_of(inst)
	var service: bool = m in ["gpu_service", "psu_service"]
	var dud := take_chip(inst.id) if m == "chip" else false
	if m == "chip" and dud and ok and method_fixes(inst, m):
		add_time(40)
		return "dud"
	if service and ok:
		inst["d"] = 0.0
		inst["fresh"] = true
		if int(inst.get("s", -1)) == 1:
			inst["s"] = 0
	if method_fixes(inst, m):
		repair_part(inst, ok)
		return "fixed" if ok else "failed"
	money = maxi(0, money - int(METHOD_COST.get(m, 0)))
	add_time(25)
	changed.emit()
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(_pc_of(inst))
	if f != "":
		return "no_help"
	return "serviced" if service else "nothing"


func scope_found(inst: Dictionary, signs: Array) -> void:
	inst["seen"] = true
	for sg in signs:
		if sg == "prev_solder":
			inst["rep_seen"] = true
		elif sg != "dust" and fault_of(inst) != "" and Data.FAULT_SIGN.get(fault_of(inst), "") == sg:
			inst["k"] = true
	add_time(10)
	bump("scopes")
	inventory_changed.emit()
	pcs_changed.emit()
	_refresh(_pc_of(inst))


## Switching on a PC with a faulty power supply can burn other parts. Returns the burnt category or "".
func power_surge(pc: Dictionary) -> String:
	if pc.is_empty() or not pc.parts.has("psu"):
		return ""
	var psu: Dictionary = pc.parts.psu
	var f := fault_of(psu)
	if f == "":
		return ""
	var danger := float(Data.FAULTS[f].get("danger", 0.0))
	if danger <= 0.0 or rng.randf() >= danger * 0.5:
		return ""
	var targets := []
	for cat in ["mb", "gpu", "ram", "sto", "cpu"]:
		if pc.parts.has(cat) and fault_of(pc.parts[cat]) != "burnt":
			targets.append(cat)
	if targets.is_empty():
		return ""
	var victim: String = targets[rng.randi() % targets.size()]
	set_fault(pc.parts[victim], "burnt")
	pc["smoked"] = true
	pc.parts[victim]["c"] = mini(int(pc.parts[victim].c), 30)
	_stock_if_old(pc.parts[victim].id)
	notify.emit(tr("NOTE_SURGE").format({"item": Data.short_name(pc.parts[victim].id)}), "bad")
	bump("surges")
	pcs_changed.emit()
	_refresh(pc)
	return victim


func _pc_of(inst: Dictionary) -> Dictionary:
	for pc in pcs:
		for cat in pc.parts:
			if int(pc.parts[cat].u) == int(inst.get("u", -1)):
				return pc
	return {}


# ---------------------------------------------------------------- donor GPU chips

func chip_count(id: String) -> int:
	return (chips.get(id, []) as Array).size()


## Removes one chip from stock and returns true if it was a dead one.
func take_chip(id: String) -> bool:
	var a: Array = chips.get(id, [])
	if a.is_empty():
		return false
	var dud: bool = a.pop_front()
	if a.is_empty():
		chips.erase(id)
	return dud


func _add_chip(id: String, dud: bool) -> void:
	if not chips.has(id):
		chips[id] = []
	chips[id].append(dud)


func buy_chip(entry: Dictionary) -> bool:
	if not entry in chip_stall or not _pay(int(entry.price)):
		return false
	chip_stall.erase(entry)
	_add_chip(entry.id, bool(entry.dud))
	notify.emit(tr("CHIP_BOUGHT").format({"item": Data.short_name(entry.id)}), "good")
	market_changed.emit()
	return true


## Lifts the chip off a dead card with hot air; the card itself is scrapped.
func salvage_chip(inst: Dictionary) -> bool:
	if str(part(inst).get("cat", "")) != "gpu" or _inv_index(inst) < 0 or _is_clients(inst):
		return false
	if not tools.has("hotair"):
		notify.emit(tr("NEED") + ": " + tr("TOOL_HOTAIR"), "warn")
		return false
	var f := fault_of(inst)
	if f == "gpu_dead":
		notify.emit(tr("NOTE_CHIP_DEAD"), "warn")
		return false
	inventory.remove_at(_inv_index(inst))
	_add_chip(inst.id, f == "burnt" and rng.randf() < 0.5)
	add_time(40)
	bump("salvaged")
	add_xp(10)
	inventory_changed.emit()
	return true


# ---------------------------------------------------------------- money and shops

func _pay(amount: int) -> bool:
	if money < amount:
		notify.emit(tr("NOTE_NO_MONEY"), "bad")
		return false
	money -= amount
	today.spent = int(today.get("spent", 0)) + amount
	changed.emit()
	_ensure_free_work()
	return true


func _earn(amount: int) -> void:
	if amount <= 0:
		return
	money += amount
	today.income = int(today.get("income", 0)) + amount
	bump("earned", amount)
	earned.emit(amount)
	changed.emit()


func price_factor(cat: String) -> float:
	return float((_event_info().get("prices", {}) as Dictionary).get(cat, 1.0))


func new_price(id: String) -> int:
	var p := Data.get_part(id)
	if p.is_empty():
		return 0
	return maxi(1, int(round(float(p.price) * price_factor(str(p.cat)))))


func express_fee(id: String) -> int:
	return 0 if tools.has("courier") else int(ceil(new_price(id) * 0.12)) + 3


## Price of a used working part in this condition (broken parts are worth a fraction).
func value(inst: Dictionary) -> int:
	var p := part(inst)
	if p.is_empty():
		return 0
	var v := float(p.price) * 0.6 * (0.35 + 0.65 * float(inst.get("c", 100)) / 100.0)
	if inst.get("b", false):
		v *= 0.2
	if int(inst.get("s", -1)) == 1:
		v *= 1.08
	v *= 1.0 - 0.12 * clampf(float(inst.get("d", 0.0)), 0.0, 1.0)
	return maxi(1, int(v))


## New from the computer shop: tomorrow, or with a courier fee right away (takes an hour).
func buy_new(id: String, express := false) -> bool:
	var p := Data.get_part(id)
	if p.is_empty():
		return false
	if p.old:
		notify.emit(tr("NOTE_USED_ONLY"), "warn")
		return false
	var price := new_price(id) + (express_fee(id) if express else 0)
	if not _pay(price):
		return false
	bump("bought_new")
	if express:
		add_time(30 if tools.has("courier") else 60)
		inventory.append(make_inst(id))
		notify.emit(tr("NOTE_ARRIVED").format({"item": Data.short_name(id)}), "good")
		inventory_changed.emit()
	else:
		deliveries.append({"id": id, "day": day + 1, "price": price})
		notify.emit(tr("NOTE_ORDERED").format({"item": Data.short_name(id)}), "info")
	market_changed.emit()
	return true


func _is_clients(inst: Dictionary) -> bool:
	var owner_uid := int(inst.get("cl", -1))
	return owner_uid >= 0 and not find_pc(owner_uid).is_empty()


func _sell_now(inst: Dictionary, price: int) -> int:
	var i := _inv_index(inst)
	if i < 0:
		return 0
	if _is_clients(inst):
		notify.emit(tr("NOTE_CLIENT_PART"), "warn")
		return 0
	inventory.remove_at(i)
	_earn(price)
	bump("sold")
	inventory_changed.emit()
	return price


func quick_sell_price(inst: Dictionary) -> int:
	return maxi(1, int(value(inst) * 0.75))


func quick_sell(inst: Dictionary) -> int:
	return _sell_now(inst, quick_sell_price(inst))


## Sell at an agreed price (haggled with a buyer); capped at 135% of value.
func sell_part(inst: Dictionary, price: int) -> int:
	return _sell_now(inst, clampi(price, 0, int(value(inst) * 1.35)))


## Put a part up for sale; it sells overnight, more likely if the price is fair.
func list_for_sale(inst: Dictionary, price: int) -> bool:
	var i := _inv_index(inst)
	if i < 0 or _is_clients(inst):
		return false
	inventory.remove_at(i)
	selling.append({"inst": inst, "price": maxi(1, price), "day": day})
	inventory_changed.emit()
	market_changed.emit()
	return true


func unlist(entry: Dictionary) -> void:
	if entry in selling:
		selling.erase(entry)
		inventory.append(entry.inst)
		inventory_changed.emit()
		market_changed.emit()


func pc_value(pc: Dictionary) -> int:
	var sum := 0
	for cat in pc.get("parts", {}):
		sum += value(pc.parts[cat])
	var good: bool = post_check(pc).ok and not _any_fault(pc)
	return int(sum * (1.25 if good else 0.8))


## Sells a computer of your own.
func sell_pc(pc: Dictionary) -> int:
	if str(pc.get("owner", "")) != "me" or not pc in pcs:
		return 0
	var price := pc_value(pc)        # quick sale; patient haggling with buyers gets more
	sales = sales.filter(func(x): return int(x.pc) != int(pc.uid))
	pcs.erase(pc)
	if bench_pc == int(pc.uid):
		bench_pc = -1
	_earn(price)
	bump("sold_pcs")
	add_xp(int(price / 20.0))
	pcs_changed.emit()
	return price


## Price of having it today (new_price plus the courier fee).
func express_price(id: String) -> int:
	return new_price(id) + express_fee(id)


## What quick_sell() pays.
func quick_price(inst: Dictionary) -> int:
	return quick_sell_price(inst)


func buy_room() -> bool:
	return upgrade_room()


func buy_tool(id: String) -> bool:
	var info := Data.tool_info(id)
	if info.is_empty() or tools.has(id) or not _pay(int(info.price)):
		return false
	tools[id] = true
	bump("tools_bought")
	notify.emit(tr("NOTE_TOOL").format({"item": tr("TOOL_" + id.to_upper())}), "good")
	changed.emit()
	return true


func max_orders() -> int:
	return int(Data.ROOMS[home].orders)


func upgrade_room() -> bool:
	if home + 1 >= Data.ROOMS.size():
		return false
	var room: Dictionary = Data.ROOMS[home + 1]
	if level < int(room.lvl):
		notify.emit(tr("NOTE_NEED_LEVEL").format({"n": room.lvl}), "warn")
		return false
	if not _pay(int(room.price)):
		return false
	home += 1
	bump("rooms")
	changed.emit()
	return true


func pay_debt(amount: int) -> int:
	var paid := mini(mini(amount, money), debt)
	if paid <= 0:
		return 0
	money -= paid
	debt -= paid
	week_paid += paid
	bump("debt_paid", paid)
	if debt == 0:
		notify.emit(tr("NOTE_DEBT_FREE"), "good")
	changed.emit()
	_ensure_free_work()
	return paid


# ---------------------------------------------------------------- used markets

func market(market_id: String) -> Array:
	match market_id:
		"used":
			return used
		"radio":
			return flea
	return stalls.get(market_id, [])


func _market_of(listing: Dictionary) -> Array:
	for m in [used, flea] + stalls.values():
		if listing in m:
			return m
	return []


## Offer a price. Returns {result: "accept"|"counter"|"refuse"|"gone", price}.
func haggle(listing: Dictionary, offer: int) -> Dictionary:
	if _market_of(listing).is_empty():
		return {"result": "gone", "price": 0}
	var price := int(listing.price)
	if offer >= price:
		return {"result": "accept", "price": price}
	if int(listing.get("patience", 0)) <= 0:
		return {"result": "refuse", "price": price}
	var low := int(listing.min)
	if offer >= low:
		listing.price = offer
		listing.patience = 0
		market_changed.emit()
		return {"result": "accept", "price": offer}
	listing.patience = int(listing.patience) - (2 if offer < low * 0.7 else 1)
	if int(listing.patience) <= 0:
		market_changed.emit()
		return {"result": "refuse", "price": price}
	listing.price = maxi(low, int(round((price + maxi(offer, low)) / 2.0)))
	market_changed.emit()
	return {"result": "counter", "price": int(listing.price)}


## A closer look in person (not for online listings). Returns {checked, broken, fault}.
func check_listing(listing: Dictionary) -> Dictionary:
	if listing.has("pc"):
		look_listing(listing, "open_side")
		return {"checked": true, "broken": bool(listing.known), "fault": ""}
	if str(listing.get("market", "")) == "used":
		return {"checked": false, "broken": false, "fault": ""}
	if not listing.get("checked", false):
		add_time(10)
		listing["checked"] = true
		var f := str(listing.get("f", ""))
		if f != "" and (f in Data.EYE_VISIBLE or tools.has("multimeter") and rng.randf() < 0.75 or rng.randf() < 0.25):
			listing["known"] = true
		market_changed.emit()
	var known: bool = listing.get("known", false)
	return {"checked": true, "broken": known, "fault": str(listing.f) if known else ""}


func buy_listing(listing: Dictionary) -> bool:
	var from := _market_of(listing)
	if from.is_empty() or str(listing.get("market", "")) == "auction" or not _pay(int(listing.price)):
		return false
	from.erase(listing)
	if listing.has("pc"):
		var pc: Dictionary = listing.pc
		pc.owner = "me"
		bump("bought_pcs")
		pc.name = tr("PC_MINE").format({"n": stats["bought_pcs"] + int(stats.get("builds_started", 0))})
		pcs.append(pc)
		add_time(20 if str(listing.market) == "used" else 10)
		notify.emit(tr("NOTE_BOUGHT_PC"), "good")
		pcs_changed.emit()
		market_changed.emit()
		return true
	_listing_to_inventory(listing)
	add_time(20 if str(listing.market) == "used" else 5)
	return true


func _listing_to_inventory(listing: Dictionary) -> void:
	var inst := make_inst(str(listing.id), int(listing.c), float(listing.d))
	if str(listing.get("f", "")) != "":
		set_fault(inst, listing.f)
		inst.k = listing.get("known", false)
	if inst.has("s"):
		inst.s = int(listing.get("s", 1))
	inventory.append(inst)
	bump("bought_used")
	notify.emit(tr("NOTE_BOUGHT").format({"item": Data.short_name(inst.id)}), "good")
	inventory_changed.emit()
	market_changed.emit()


## Auction bid: {result: "won"|"outbid"|"low"|"gone", price}.
func bid(lot: Dictionary, amount: int) -> Dictionary:
	var lots: Array = stalls.get("auction", [])
	if not lot in lots:
		return {"result": "gone", "price": 0}
	var step := maxi(2, int(int(lot.price) * 0.08))
	if amount < int(lot.price) + step:
		return {"result": "low", "price": int(lot.price) + step}
	if money < amount:
		notify.emit(tr("NOTE_NO_MONEY"), "bad")
		return {"result": "low", "price": int(lot.price) + step}
	if int(lot.rival) >= amount:
		lot.price = mini(int(lot.rival), amount + step)
		add_time(5)
		market_changed.emit()
		return {"result": "outbid", "price": int(lot.price)}
	_pay(amount)
	lots.erase(lot)
	_listing_to_inventory(lot)
	add_time(10)
	bump("auctions")
	return {"result": "won", "price": amount}


func _part_pool(max_price: int, cat := "") -> Array:
	return Data.parts.keys().filter(func(i): return int(Data.parts[i].price) <= max_price and (cat == "" or Data.parts[i].cat == cat))


func _listing(id: String, market_id: String, broken_p: float, price_k: float, cmin: int, cmax: int) -> Dictionary:
	var inst := make_inst(id, rng.randi_range(cmin, cmax), rng.randf_range(0.0, 0.6))
	var good_value := value(inst)
	var f := ""
	if rng.randf() < broken_p and str(Data.get_part(id).cat) != "case":
		f = pick_fault(id)
	var known := f != "" and (market_id == "scrap" or rng.randf() < 0.35)
	var price := maxi(2, int(good_value * price_k * rng.randf_range(0.92, 1.12) * (0.35 if known else 1.0)))
	var note := "LOT_NOTE_%d" % rng.randi_range(1, 6)
	if known:
		note = "LOT_BROKEN"
	return {"uid": uid(), "market": market_id, "id": id, "c": inst.c, "d": inst.d, "f": f, "s": inst.get("s", -1), "price": price,
		"min": maxi(1, int(price * rng.randf_range(0.75, 0.9))), "seller": SELLERS[rng.randi() % SELLERS.size()], "note": note,
		"patience": 3, "known": known, "checked": false, "day": day}


func _random_listings(market_id: String, n: int, pool: Array, broken_p: float, price_k: float, cmin: int, cmax: int) -> Array:
	var out := []
	for i in n:
		if pool.is_empty():
			break
		out.append(_listing(pool[rng.randi() % pool.size()], market_id, broken_p, price_k, cmin, cmax))
	return out


func _level_price_cap() -> int:
	return 130 if level <= 2 else (400 if level <= 4 else 5000)


func _refresh_markets() -> void:
	var cap := _level_price_cap()
	var pool := _part_pool(cap)
	used = used.filter(func(l): return day - int(l.day) < 2)
	used.append_array(_random_listings("used", maxi(0, 7 - used.size()), pool, 0.08, 1.15, 55, 96))
	for o in orders:
		if str(o.get("repl", "")) != "" and o.stage != "done":
			_guarantee_used(str(o.repl))
		var client_pc := order_pc(o)
		for cat in client_pc.get("parts", {}):
			if fault_of(client_pc.parts[cat]) != "":
				_stock_if_old(client_pc.parts[cat].id)
	flea = _random_listings("radio", 6, pool, 0.14, 1.0, 45, 95)
	stalls = {
		"pawn": _random_listings("pawn", 4, pool, 0.05, 1.25, 60, 92),
		"scrap": _random_listings("scrap", 5, pool, 0.75, 0.6, 15, 60),
		"club": _random_listings("club", 3, _part_pool(cap, "gpu"), 0.1, 1.05, 50, 85),
		"port_market": _random_listings("port_market", 6, _part_pool(5000, "gpu") + _part_pool(cap, "sto"), 0.15, 0.85, 45, 92),
		"tech_surplus": _random_listings("tech_surplus", 6, _part_pool(5000, "cpu") + _part_pool(5000, "mb") + _part_pool(5000, "ram"), 0.06, 0.8, 60, 95),
	}
	var lots := _random_listings("auction", 3, _part_pool(maxi(cap, 300)), 0.15, 0.55, 50, 100)
	for l in lots:
		l["rival"] = int(l.price * rng.randf_range(1.0, 1.9))
	stalls["auction"] = lots
	_refresh_chips()
	_add_pc_listings()
	market_changed.emit()


func _refresh_chips() -> void:
	chip_stall = []
	var gpus: Array = Data.ids("gpu").filter(func(i): return int(Data.parts[i].tdp) >= 75)
	var picks := []
	for o in orders:
		if str(o.get("fault", "")) == "gpu_dead":
			picks.append(str(o.get("orig", "")))
	for i in 3:
		picks.append(gpus[rng.randi() % gpus.size()])
	for id in picks:
		if not Data.parts.has(id):
			continue
		_add_stall_chip(id, rng.randf() < 0.5)


## Price of a donor GPU core on the radio market: tested ones cost more, untested ones are a lottery.
func chip_price(id: String, tested: bool) -> int:
	return int(float(Data.get_part(id).get("price", 0)) * (0.35 if tested else 0.18)) + 10


func _add_stall_chip(id: String, tested: bool) -> void:
	chip_stall.append({"uid": uid(), "id": id, "price": chip_price(id, tested), "tested": tested, "dud": not tested and rng.randf() < 0.35})


func _guarantee_chip(id: String) -> void:
	if not chip_stall.any(func(c): return c.id == id):
		_add_stall_chip(id, true)


## Older parts are not sold new: put a working one up second hand.
func _stock_if_old(id: String) -> void:
	if Data.get_part(id).get("old", false):
		_guarantee_used(id)
		market_changed.emit()


## Makes sure a part a client order needs can be found on the used market.
func _guarantee_used(id: String) -> void:
	if used.any(func(l): return l.id == id and l.f == ""):
		return
	var l := _listing(id, "used", 0.0, 1.05, 65, 90)
	l.note = "LOT_NOTE_%d" % rng.randi_range(1, 6)
	used.append(l)


# ---------------------------------------------------------------- client computers

func _pick(a: Array):
	return a[rng.randi() % a.size()]


func _tier() -> int:
	if level <= 1:
		return 0 if rng.randf() < 0.8 else 1
	if level == 2:
		return 0 if rng.randf() < 0.45 else 1
	if level <= 4:
		return 1 if rng.randf() < 0.35 else 2
	return 2 if rng.randf() < 0.35 else 3


func _random_rig(tier: int) -> Dictionary:
	var list := RIGS.filter(func(r): return int(r.tier) == tier)
	return _pick(list)


## A complete, assembled, working computer (not yet in pcs).
func _build_client_pc(rig: Dictionary) -> Dictionary:
	var pc := _new_pc_data("client")
	var ids := {"case": _pick(rig.case), "mb": rig.mb, "cpu": _pick(rig.cpu), "cool": _pick(rig.cool), "ram": _pick(rig.ram),
		"gpu": _pick(rig.gpu), "sto": _pick(rig.sto), "psu": _pick(rig.psu)}
	for cat in Data.CATS:
		if str(ids[cat]) == "":
			continue
		var inst := make_inst(ids[cat], rng.randi_range(62, 94), rng.randf_range(0.15, 0.5))
		pc.parts[cat] = inst
		var fl: Dictionary = _default_flags(inst)
		for k in ["panel", "power", "cable", "atx", "eps", "fan"]:
			if fl.has(k):
				fl[k] = true
		pc.flags[cat] = fl
	pc.flags.sys = {"front": true, "os": true, "xmp": rng.randf() < 0.4, "cables": rng.randf_range(0.35, 0.85), "drv": true, "virus": 0}
	pc.parts.sto["os"] = true
	pc.parts.sto["drv"] = true
	pc.parts.sto["virus"] = 0
	pc.paste = rng.randf_range(0.55, 0.85)
	return pc


func _good_enough(cat: String, new_id: String, old_id: String) -> bool:
	var a := Data.get_part(new_id)
	var b := Data.get_part(old_id)
	if a.is_empty() or b.is_empty():
		return true
	match cat:
		"gpu", "cpu":
			return float(a.perf) >= float(b.perf) * 0.8
		"ram":
			return int(a.gb) >= int(b.gb)
		"sto":
			return int(a.gb) >= int(b.gb) * 0.8 and (str(a.kind) != "hdd" or str(b.kind) == "hdd")
		"psu":
			return int(a.watt) >= int(b.watt) * 0.85 and int(a.grade) >= mini(2, int(b.grade))
		"cool":
			return float(a.cap) >= float(b.cap) * 0.8
	return true


func _fits_instead(pc: Dictionary, cat: String, id: String) -> bool:
	var ps: Dictionary = pc.parts.duplicate()
	ps.erase(cat)
	var trial := {"uid": pc.uid, "parts": ps, "flags": pc.flags}
	if fit_error(trial, {"id": id}) != "":
		return false
	if cat == "mb":
		var p := Data.get_part(id)
		if ps.has("cpu") and str(part(ps.cpu).socket) != str(p.socket):
			return false
		if ps.has("ram") and str(part(ps.ram).type) != str(p.ram):
			return false
		if ps.has("sto") and str(part(ps.sto).kind) == "nvme" and not p.m2:
			return false
	return true


## The cheapest new part that fits and is not weaker; {id, cost, shop}. Old generations: the used market.
func _replacement(pc: Dictionary, cat: String) -> Dictionary:
	var cur: String = pc.parts[cat].id
	var best := ""
	for id in Data.shop_ids(cat):
		if _good_enough(cat, id, cur) and _fits_instead(pc, cat, id):
			if best == "" or new_price(id) < new_price(best):
				best = id
	if best != "":
		return {"id": best, "cost": new_price(best), "shop": true}
	return {"id": cur, "cost": int(Data.parts[cur].price * 0.8), "shop": false}


# ---------------------------------------------------------------- orders

func find_order(order_uid: int) -> Dictionary:
	for o in orders:
		if int(o.uid) == order_uid:
			return o
	return {}


func active_orders() -> Array:
	return orders.filter(func(o): return o.accepted and o.stage != "done")


func order_pc(order: Dictionary) -> Dictionary:
	return find_pc(int(order.get("pc", -1)))


func _free_client() -> String:
	var busy := {}
	for o in orders:
		busy[o.client] = true
	var free := Data.CLIENTS.keys().filter(func(k): return not busy.has(k))
	return str(_pick(free if not free.is_empty() else Data.CLIENTS.keys()))


func _blank_order(type: String, client: String) -> Dictionary:
	var info: Dictionary = Data.CLIENTS[client]
	var pers: Dictionary = Data.PERSONAS[info.pers]
	var days: int = {"repair": 2, "clean": 2, "virus": 2, "diagnose": 2, "upgrade": 3, "build": 4, "laptop": 3, "recovery": 3, "water": 4}.get(type, 2)
	return {"uid": uid(), "type": type, "client": client, "who": info.who, "pers": info.pers, "sym": "", "fault": "",
		"pay": 0, "labor": 0, "budget": 0, "deposit": 0, "req": "", "need": {}, "cat": "", "fault_u": -1, "orig": "", "repl": "",
		"deadline": day + maxi(1, days + int(pers.days)), "accepted": false, "stage": "offer", "house": rng.randi_range(0, 11),
		"pc": -1, "pcdata": {}, "hue": float(info.hue), "made": day, "haggled": false, "paste": false, "job": false, "fails": 0, "mem": {}}


func _labor(o: Dictionary, base: float) -> int:
	var k: float = float(Data.PERSONAS[o.pers].pay) * float(_event_info().get("pay", 1.0)) * (1.0 + rep / 400.0) * float(Data.CITIES[home_city].pay)
	return maxi(8, int(round(base * k)))


func _variant(key: String, n: int) -> String:
	var i := rng.randi_range(1, n)
	return key if i == 1 else "%s_%d" % [key, i]


const MISLEADING := {"psu_caps": "SYM_MIS_GPU", "mb_battery": "SYM_MIS_VIRUS", "sto_bad": "SYM_MIS_VIRUS2", "gpu_paste": "SYM_MIS_PSU",
	"ram_contacts": "SYM_MIS_CPU", "cool_fan": "SYM_MIS_UPDATE", "psu_dead": "SYM_MIS_BUTTON", "mb_bios": "SYM_MIS_LIGHT"}
const PLAIN_ISSUES := ["ISSUE_DIRTY", "ISSUE_FIND_FAULT", "ISSUE_WEAKER", "ISSUE_PERF", "ISSUE_PERF_CPU", "ISSUE_CORES",
	"ISSUE_RAM_GB", "ISSUE_SSD", "ISSUE_COOLER", "ISSUE_RGB", "ISSUE_QUIET", "ISSUE_NO_PC", "ISSUE_JOB"]
const JOBS := {"laptop": {"lvl": 2, "labor": 55.0}, "recovery": {"lvl": 3, "labor": 70.0}, "water": {"lvl": 4, "labor": 110.0}}


## Job orders (laptop, recovery, water) only appear when the game can start their minigames (main.start_job).
func jobs_ready() -> bool:
	var scene: Node = get_tree().current_scene if is_inside_tree() else null
	return scene != null and scene.has_method("start_job")


## Faults that can appear in an order now (by player level).
func _fault_pool(for_repair: bool) -> Array:
	var out := []
	for f in Data.FAULTS:
		var lv: int = Data.FAULT_LEVEL.get(f, 99)
		if lv > level:
			continue
		var fd: Dictionary = Data.FAULTS[f]
		var w := int(fd.w)
		if str(event.get("id", "")) == "storm" and f in _event_info().faults:
			w *= 4
		if for_repair:
			var need: String = Data.FIX_TOOL.get(fd.fix, "")
			# without the tool the only way is a new part: keep such jobs rare and cheap
			if need != "" and not tools.has(need):
				if str(fd.cat) != "psu":
					continue
				w = 1
		for i in w:
			out.append(f)
	return out


## Builds a client PC carrying the fault; {} if no rig of this tier can have it.
func _faulty_pc(f: String) -> Dictionary:
	var cat: String = Data.FAULTS[f].cat
	for attempt in 12:
		var tier := _tier() if attempt < 8 else maxi(0, _tier() - 1)
		var pc := _build_client_pc(_random_rig(tier))
		if not pc.parts.has(cat):
			continue
		if not _fault_possible(f, part(pc.parts[cat])):
			continue
		set_fault(pc.parts[cat], f)
		return pc
	return {}


func _set_fault_order(o: Dictionary, for_repair: bool) -> bool:
	var pool := _fault_pool(for_repair)
	pool.shuffle()
	for f in pool:
		var pc := _faulty_pc(str(f))
		if pc.is_empty():
			continue
		var cat: String = Data.FAULTS[f].cat
		o.fault = f
		o.cat = cat
		o.fault_u = pc.parts[cat].u
		o.orig = pc.parts[cat].id
		o.sym = _variant("SYM_F_" + str(f).to_upper(), 2)          # the client's own words
		if MISLEADING.has(f) and rng.randf() < 0.18:
			o.sym = MISLEADING[f]                                     # and sometimes a wrong guess
		o.pcdata = pc
		return true
	return false


func _make_repair(o: Dictionary) -> bool:
	if not _set_fault_order(o, true):
		return false
	var fd: Dictionary = Data.FAULTS[o.fault]
	o.labor = _labor(o, float(fd.labor) + 5.0)
	var need: String = Data.FIX_TOOL.get(fd.fix, "")
	if str(fd.fix) == "replace" or (need != "" and not tools.has(need)):
		var rep_part := _replacement(o.pcdata, o.cat)
		o.budget = int(ceil(rep_part.cost * 1.15))
		if not rep_part.shop:
			o.repl = rep_part.id
			_guarantee_used(rep_part.id)
		o.deposit = o.budget            # the client pays for the new part up front
	elif str(fd.fix) == "chip":
		o.budget = chip_price(o.orig, true)
		o.deposit = o.budget            # the client pays for the donor chip up front
		_guarantee_chip(o.orig)
	else:
		o.budget = int(fd.cost)
	o.pay = o.labor + o.budget + (10 if level == 1 else 0)
	return true


func _make_clean(o: Dictionary) -> void:
	var pc := _build_client_pc(_random_rig(_tier()))
	for cat in pc.parts:
		pc.parts[cat].d = rng.randf_range(0.6, 0.95)
	o.paste = rng.randf() < 0.45
	pc.paste = rng.randf_range(0.15, 0.4) if o.paste else rng.randf_range(0.6, 0.8)
	o.pcdata = pc
	o.sym = "SYM_CLEAN_HOT" if o.paste else _variant("SYM_CLEAN", 2)
	o.req = "REQ_PASTE" if o.paste else ""
	o.labor = _labor(o, 45.0 if o.paste else 32.0)
	o.pay = o.labor


func _make_virus(o: Dictionary) -> void:
	var pc := _build_client_pc(_random_rig(_tier()))
	var v := rng.randi_range(1, 3)
	pc.flags.sys.virus = v
	pc.parts.sto["virus"] = v
	o.pcdata = pc
	o.sym = _variant("SYM_VIRUS", 3)
	o.labor = _labor(o, 26.0 + 8.0 * v)
	o.pay = o.labor


func _make_diagnose(o: Dictionary) -> bool:
	if not _set_fault_order(o, false):
		return false
	o.req = "REQ_DIAG"
	o.labor = _labor(o, 20.0 + float(Data.FAULTS[o.fault].labor) * 0.35)
	o.pay = o.labor
	return true


func _make_upgrade(o: Dictionary) -> bool:
	var kinds := ["ssd", "ram", "gpu", "cpu", "cool"]
	kinds.shuffle()
	for attempt in 3:
		var pc := _build_client_pc(_random_rig(_tier()))
		for kind in kinds:
			var target := ""
			var need := {}
			var cat: String = "sto" if kind == "ssd" else kind
			match kind:
				"ssd":
					if str(part(pc.parts.sto).kind) != "hdd":
						continue
					need = {"ssd": true}
					target = _cheapest(pc, "sto", func(p): return str(p.kind) == "ssd" and int(p.gb) >= 240)
				"ram":
					var gb := int(part(pc.parts.ram).gb) * 2
					need = {"ram": gb}
					target = _cheapest(pc, "ram", func(p): return int(p.gb) >= gb)
				"gpu":
					var cur := int(part(pc.parts.gpu).perf) if pc.parts.has("gpu") else 10
					var want := maxi(36, int(cur * 1.35))
					need = {"gpu": want}
					target = _cheapest(pc, "gpu", func(p): return int(p.perf) >= want and _psu_can(pc, p))
				"cpu":
					var want2 := int(int(part(pc.parts.cpu).perf) * 1.25)
					need = {"cpu": want2}
					var cool_cap := int(part(pc.parts.cool).cap)
					target = _cheapest(pc, "cpu", func(p): return int(p.perf) >= want2 and int(p.tdp) * 1.2 <= cool_cap)
				"cool":
					if str(part(pc.parts.cool).kind) != "stock":
						continue
					need = {"cool": 150}
					target = _cheapest(pc, "cool", func(p): return int(p.cap) >= 150)
			if target == "":
				continue
			o.pcdata = pc
			o.cat = cat
			o.orig = pc.parts[cat].id if pc.parts.has(cat) else ""
			o.need = need
			o.sym = "SYM_UPG_" + kind.to_upper()
			o.req = "REQ_UPG_" + kind.to_upper()
			o.budget = int(ceil(new_price(target) * 1.25 / 5.0)) * 5
			o.labor = _labor(o, 35.0)
			o.pay = o.budget + o.labor
			o.deposit = mini(o.budget, new_price(target))     # the client pays for the part up front
			return true
	return false


func _cheapest(pc: Dictionary, cat: String, ok: Callable) -> String:
	var best := ""
	for id in Data.shop_ids(cat):
		if ok.call(Data.parts[id]) and _fits_instead(pc, cat, id):
			if best == "" or new_price(id) < new_price(best):
				best = id
	return best


func _psu_can(pc: Dictionary, gpu: Dictionary) -> bool:
	if not pc.parts.has("psu"):
		return false
	var cpu := part(pc.parts.cpu)
	var psu := part(pc.parts.psu)
	var load_w := float(cpu.tdp) * (1.25 if int(cpu.tdp) >= 105 else 1.0) + float(gpu.tdp) + 60.0
	return load_w <= float(psu.watt) * (0.85 if int(psu.grade) <= 1 else 1.0)


func _make_build(o: Dictionary) -> void:
	var kinds := Data.BUILDS.keys().filter(func(k): return int(Data.BUILDS[k].lvl) <= level)
	var kind: String = _pick(kinds) if not kinds.is_empty() else "office"
	var b: Dictionary = Data.BUILDS[kind]
	o.sym = "SYM_BUILD_" + kind.to_upper()
	o.req = "REQ_" + kind.to_upper()
	o.need = b.need.duplicate()
	var cost := _min_build(o.need)
	o.budget = int(round((cost * rng.randf_range(1.15, 1.3) if cost > 0 else float(b.budget)) / 10.0)) * 10
	o.labor = _labor(o, float(b.labor))
	o.pay = o.budget + o.labor
	o.deposit = int(o.budget * 0.65)
	o.deadline = day + int(b.days) + int(Data.PERSONAS[o.pers].days)


## The cheapest new parts that meet a build requirement (0 if none do).
func _min_build(need: Dictionary) -> int:
	var by_price := func(a, c): return new_price(a) < new_price(c)
	var pick := func(cat: String, ok: Callable) -> String:
		var list: Array = Data.shop_ids(cat).filter(func(i): return ok.call(Data.parts[i]))
		list.sort_custom(by_price)
		return "" if list.is_empty() else str(list[0])
	var best := 0
	for cid in Data.shop_ids("cpu"):
		var c: Dictionary = Data.parts[cid]
		if int(c.cores) < int(need.get("cores", 0)) or int(c.perf) < int(need.get("cpu", 0)):
			continue
		var mb: String = pick.call("mb", func(x): return x.socket == c.socket)
		if mb == "":
			continue
		var b: Dictionary = Data.parts[mb]
		var ram: String = pick.call("ram", func(x): return x.type == b.ram and int(x.gb) >= int(need.get("ram", 8)) and (x.rgb or not need.has("rgb")))
		var cool: String = pick.call("cool", func(x): return c.socket in x.sockets and float(x.cap) >= c.tdp * 1.15 and (x.kind != "stock" or not need.has("quiet")) and int(x.cap) >= int(need.get("cool", 0)))
		var gpu := ""
		if need.has("gpu") or not c.igpu:
			gpu = pick.call("gpu", func(x): return int(x.perf) >= int(need.get("gpu", 0)))
			if gpu == "":
				continue
		var sto: String = pick.call("sto", func(x): return x.kind != "hdd" or not need.has("ssd"))
		var tdp := float(c.tdp) * (1.25 if int(c.tdp) >= 105 else 1.0) + (float(Data.parts[gpu].tdp) if gpu != "" else 0.0) + 60.0
		var psu: String = pick.call("psu", func(x): return float(x.watt) * (0.85 if int(x.grade) <= 1 else 1.0) >= tdp)
		if ram == "" or cool == "" or psu == "":
			continue
		var k: Dictionary = Data.parts[cool]
		var fits := func(x):
			if (b.form == "ATX" and x.form != "ATX") or (need.has("rgb") and not x.glass):
				return false
			if gpu != "" and int(x.max_gpu) < int(Data.parts[gpu].length):
				return false
			return int(x.rad) >= int(k.rad) if k.kind == "aio" else int(x.max_cool) >= int(k.height)
		var box: String = pick.call("case", fits)
		if box == "" or sto == "":
			continue
		var total := 0
		for id in [cid, mb, ram, cool, gpu, sto, psu, box]:
			if id != "":
				total += new_price(id)
		if best == 0 or total < best:
			best = total
	return best


func _make_job(o: Dictionary) -> void:
	o.job = true
	o.sym = _variant("SYM_" + str(o.type).to_upper(), 3)
	o.labor = _labor(o, float(JOBS[o.type].labor))
	o.pay = o.labor


func _type_weights() -> Dictionary:
	var w := {}
	if level <= 1:
		w = {"repair": 50, "clean": 35, "virus": 15}
	elif level == 2:
		w = {"repair": 40, "clean": 25, "virus": 10, "diagnose": 15, "upgrade": 10}
	elif level == 3:
		w = {"repair": 35, "clean": 15, "virus": 10, "diagnose": 10, "upgrade": 20, "build": 10}
	else:
		w = {"repair": 30, "clean": 12, "virus": 8, "diagnose": 10, "upgrade": 20, "build": 20}
	if jobs_ready():
		for t in JOBS:
			if level >= int(JOBS[t].lvl):
				w[t] = 6
	var boost: Dictionary = _event_info().get("types", {})
	for k in boost:
		if w.has(k):
			w[k] *= int(boost[k])
	if money < 60:
		# someone with an empty pocket must still be able to earn
		for k in ["clean", "virus"]:
			w[k] = int(w.get(k, 10)) * 3
	return w


func _pick_weighted(w: Dictionary) -> String:
	var tot := 0
	for k in w:
		tot += int(w[k])
	var r := rng.randi_range(1, maxi(1, tot))
	for k in w:
		r -= int(w[k])
		if r <= 0:
			return str(k)
	return str(w.keys()[-1])


func gen_order(type := "") -> Dictionary:
	var t := type if type != "" else _pick_weighted(_type_weights())
	var o := _blank_order(t, _free_client())
	var made := true
	match t:
		"repair":
			made = _make_repair(o)
		"clean":
			_make_clean(o)
		"virus":
			_make_virus(o)
		"diagnose":
			made = _make_diagnose(o)
		"upgrade":
			made = _make_upgrade(o)
		"build":
			_make_build(o)
		"laptop", "recovery", "water":
			_make_job(o)
	if not made:
		o.type = "clean"
		_make_clean(o)
	_add_offer(o)
	return o


## Nobody is left without money and without work: cleaning a PC costs nothing.
func _ensure_free_work() -> bool:
	if money >= 100 or orders.any(func(o): return o.type in ["clean", "virus", "laptop", "recovery", "water"] and str(o.stage) != "done"):
		return false
	gen_order("clean")
	return true


func _add_offer(o: Dictionary) -> void:
	orders.append(o)
	_post(o.client, "client", o.sym)
	if o.type == "diagnose":
		_post(o.client, "client", "MSG_DIAG_ONLY")
	_post(o.client, "client", "MSG_PAY", {"pay": o.pay})
	orders_changed.emit()


## Day one: a gentle repair and a dusty PC, both doable with empty pockets.
func _story_orders() -> void:
	var o := _blank_order("repair", "NM_GALYA")
	var pc := _build_client_pc(RIGS.filter(func(r): return int(r.tier) == 0)[0])
	pc.parts.ram.id = "Kingston ValueRAM 4GB DDR3-1600"    # cheap to replace for a beginner
	set_fault(pc.parts.ram, "ram_contacts")
	for cat in pc.parts:
		pc.parts[cat].d = 0.1
	o.pcdata = pc
	o.fault = "ram_contacts"
	o.cat = "ram"
	o.fault_u = pc.parts.ram.u
	o.orig = pc.parts.ram.id
	o.sym = "SYM_RAM"
	o.labor = 30
	o.pay = 40
	o.deadline = 4
	_add_offer(o)
	var c := _blank_order("clean", "NM_OLEG")
	var pc2 := _build_client_pc(RIGS.filter(func(r): return int(r.tier) == 0)[2])
	for cat in pc2.parts:
		pc2.parts[cat].d = 0.8
	c.pcdata = pc2
	c.sym = "SYM_CLEAN"
	c.labor = 30
	c.pay = 30
	c.deadline = 4
	_add_offer(c)


func accept(order: Dictionary) -> bool:
	if not order in orders or str(order.stage) != "offer":
		return false
	if active_orders().size() >= max_orders():
		notify.emit(tr("NOTE_ORDERS_FULL"), "warn")
		return false
	order.accepted = true
	order.stage = "on_bench" if order.get("job", false) else "pickup"
	_post(order.client, "me", "MSG_ACCEPT")
	if int(order.deposit) > 0:
		_earn(int(order.deposit))
		_post(order.client, "client", "MSG_DEPOSIT", {"sum": order.deposit})
	_post(order.client, "client", "MSG_BUILD_WAIT" if order.type == "build" else ("MSG_JOB_BRING" if order.get("job", false) else "MSG_BRING"))
	orders_changed.emit()
	changed.emit()
	return true


func decline(order: Dictionary) -> void:
	if order in orders and str(order.stage) == "offer":
		orders.erase(order)
		_post(order.client, "me", "MSG_DECLINE")
		orders_changed.emit()


## Ask for more money: {result: "accept"|"counter"|"refuse", pay}. Once per order.
func haggle_order(order: Dictionary, ask: int) -> Dictionary:
	if not order in orders or str(order.stage) != "offer" or order.get("haggled", false):
		return {"result": "refuse", "pay": int(order.get("pay", 0))}
	order.haggled = true
	var pay := int(order.pay)
	var top := int(pay * (1.15 + rep / 500.0))
	_post(order.client, "me", "MSG_MY_PRICE", {"pay": ask})
	var res := "refuse"
	if ask <= top:
		order.pay = maxi(pay, ask)
		res = "accept"
	elif ask <= pay * 1.5:
		order.pay = top
		res = "counter"
	_post(order.client, "client", "MSG_HAG_" + res.to_upper(), {"pay": order.pay})
	if res == "refuse" and order.pers in ["picky", "stingy"] and rng.randf() < 0.5:
		orders.erase(order)
	orders_changed.emit()
	return {"result": res, "pay": int(order.pay)}


## Fetch the client's computer (or start the build) and put it on the bench.
func pickup(order: Dictionary) -> Dictionary:
	if not order in orders or str(order.stage) != "pickup":
		return {}
	var pc: Dictionary
	if order.type == "build":
		pc = _new_pc_data("client")
	else:
		pc = order.pcdata
		add_time(5 if tools.has("courier") else 30)
	pc.owner = "client"
	pc.order = order.uid
	pc.name = str(order.client)          # a name key: labels translate it
	pcs.append(pc)
	order.pcdata = {}
	order.pc = pc.uid
	order.stage = "on_bench"
	put_on_bench(pc)
	_post(order.client, "me", "MSG_PICKED")
	orders_changed.emit()
	_refresh(pc)
	return pc


func order_symptom(order: Dictionary) -> String:
	return tr(str(order.get("sym", "")))


## Readable requirement of an order ("" when there is none).
func order_requirement(order: Dictionary) -> String:
	var key := str(order.get("req", ""))
	if key == "":
		return ""
	var n: Dictionary = order.get("need", {})
	return tr(key).format({"gpu": n.get("gpu", 0), "cpu": n.get("cpu", 0), "gb": n.get("ram", 0), "cores": n.get("cores", 0)})


func _any_fault(pc: Dictionary) -> bool:
	for cat in pc.get("parts", {}):
		if fault_of(pc.parts[cat]) != "":
			return true
	return false


func _fault_found(order: Dictionary, pc: Dictionary) -> bool:
	var u := int(order.fault_u)
	var all := inventory.duplicate()
	for cat in pc.parts:
		all.append(pc.parts[cat])
	for inst in all:
		if int(inst.u) == u:
			return inst.get("k", false) or fault_of(inst) == ""
	return false


## What still has to be done before the order can be delivered (text keys; empty = ready).
func deliver_issues(order: Dictionary, pc: Dictionary) -> Array:
	var out := []
	if order.get("job", false):
		return ["ISSUE_JOB"]
	if order.is_empty() or pc.is_empty() or int(order.get("pc", -1)) != int(pc.uid):
		return ["ISSUE_NO_PC"]
	var ps: Dictionary = pc.parts
	var need: Dictionary = order.get("need", {})
	for cat in ["case", "mb", "cpu", "cool", "ram", "sto", "psu"]:
		if not ps.has(cat):
			out.append("ISSUE_NO_" + cat.to_upper())
	if not ps.has("gpu") and ps.has("cpu") and (not part(ps.cpu).igpu or need.has("gpu")):
		out.append("ISSUE_NO_GPU")
	if not out.is_empty():
		if order.get("type", "") == "diagnose" and not _fault_found(order, pc):
			out.append("ISSUE_FIND_FAULT")
		return out
	if not cables_missing(pc).is_empty():
		out.append("ISSUE_CABLES")
	if is_loose(pc):
		out.append("ISSUE_LOOSE")
	if order.get("type", "") == "diagnose":
		if not _fault_found(order, pc):
			out.append("ISSUE_FIND_FAULT")
		return _as_seen(out, pc)
	var post := post_check(pc)
	if not out.has("ISSUE_CABLES") and (_phys().contact_view(pc).parts as Dictionary).size() == ps.size():
		if not post.ok or post.fan_error or post.cmos_err:
			out.append(post.reason)
	if _any_fault(pc):
		out.append("ISSUE_FAULT")
	var bench := bench_calc(pc)
	if order.get("type", "") in ["repair", "upgrade", "build"] and post.ok:
		if bench.reboot:
			out.append("ISSUE_REBOOT")
		if bench.throttle:
			out.append("ISSUE_HOT")
		if bench.artifacts:
			out.append("ISSUE_ARTIFACTS")
	match str(order.get("type", "")):
		"repair":
			if order.orig != "" and ps.has(order.cat) and not _good_enough(order.cat, ps[order.cat].id, order.orig):
				out.append("ISSUE_WEAKER")
		"clean":
			if pc_dirt(pc) > 0.12:
				out.append("ISSUE_DIRTY")
			if order.paste and float(pc.paste) < 0.55:
				out.append("ISSUE_PASTE")
		"virus":
			if int(pc.flags.sys.virus) > 0:
				out.append("ISSUE_VIRUS")
		"build":
			if not pc.flags.sys.drv:
				out.append("ISSUE_DRIVERS")
			if int(pc.flags.sys.virus) > 0:
				out.append("ISSUE_VIRUS")
	if need.has("gpu") and ps.has("gpu") and int(part(ps.gpu).perf) < int(need.gpu):
		out.append("ISSUE_PERF")
	if need.has("cpu") and int(part(ps.cpu).perf) < int(need.cpu):
		out.append("ISSUE_PERF_CPU")
	if need.has("cores") and int(part(ps.cpu).cores) < int(need.cores):
		out.append("ISSUE_CORES")
	if need.has("ram") and int(part(ps.ram).gb) < int(need.ram):
		out.append("ISSUE_RAM_GB")
	if need.has("ssd") and str(part(ps.sto).kind) == "hdd":
		out.append("ISSUE_SSD")
	if need.has("cool") and int(part(ps.cool).cap) < int(need.cool):
		out.append("ISSUE_COOLER")
	if need.has("rgb") and not (part(ps.ram).rgb and part(ps.case).glass):
		out.append("ISSUE_RGB")
	if need.has("quiet") and (str(part(ps.cool).kind) == "stock" or bench.temp > 75):
		out.append("ISSUE_QUIET")
	return _as_seen(out, pc)


## Without guidance the first entry is what a client would notice, never a diagnosis.
func _as_seen(out: Array, pc: Dictionary) -> Array:
	if out.is_empty() or guide():
		return out
	var plain := out.filter(func(k): return k in PLAIN_ISSUES)
	var rest := out.filter(func(k): return not k in PLAIN_ISSUES)
	if plain.is_empty():
		plain = ["NOTE_NOT_READY" if post_check(pc).ok else "ISSUE_SEE_NO_START"]
	return plain + rest


func can_deliver(order: Dictionary, pc: Dictionary) -> bool:
	return order in orders and str(order.stage) in ["on_bench", "ready"] and deliver_issues(order, pc).is_empty()


## The computer of an order when it is ready to hand over, else {}.
func ready_pc(order: Dictionary) -> Dictionary:
	var pc := order_pc(order)
	return pc if can_deliver(order, pc) else {}


## Keeps order.stage in step with the work done ("on_bench" <-> "ready").
func _refresh(pc: Dictionary) -> void:
	if pc.is_empty() or int(pc.get("order", -1)) < 0:
		return
	var o := find_order(int(pc.order))
	if o.is_empty() or not str(o.stage) in ["on_bench", "ready"]:
		return
	var stage := "ready" if deliver_issues(o, pc).is_empty() else "on_bench"
	if stage != o.stage:
		o.stage = stage
		if stage == "ready" and guide():
			notify.emit(tr("NOTE_READY"), "good")
		orders_changed.emit()


func _stars(order: Dictionary, pc: Dictionary) -> int:
	var stars := 5
	stars -= mini(3, maxi(0, day - int(order.deadline)))
	var dust := pc_dirt(pc)
	if order.type != "diagnose" and dust > 0.3:
		stars -= 1
	var worn := false
	for cat in pc.parts:
		var inst: Dictionary = pc.parts[cat]
		if inst.get("own", false) and int(inst.c) < 55:
			worn = true
	if worn:
		stars -= 1
	var cables := float(pc.flags.sys.cables)
	if order.type in ["build", "upgrade"] and cables < 0.5:
		stars -= 1
	if int(Data.PERSONAS[order.pers].strict) > 0 and (worn or dust > 0.12 or cables < 0.7):
		stars -= 1
	return clampi(stars, 1, 5)


## Hands the PC over. Returns the money received now (0 if it is not ready).
func deliver(order: Dictionary, pc: Dictionary) -> int:
	if not can_deliver(order, pc):
		var issues := deliver_issues(order, pc)
		if not issues.is_empty():
			notify.emit(tr(issues[0]), "warn")
		return 0
	var stars := _stars(order, pc)
	_hand_back(pc)
	pcs.erase(pc)
	if bench_pc == int(pc.uid):
		bench_pc = -1
	var got := _payout(order, stars)
	pcs_changed.emit()
	inventory_changed.emit()
	return got


## Closes a finished order: pay (rest after the deposit, late cut, tip, streak bonus), review, XP.
func _payout(order: Dictionary, stars: int) -> int:
	var pay := int(order.pay) - int(order.deposit)
	var late := maxi(0, day - int(order.deadline))
	if late > 0:
		pay = int(pay * (1.0 - 0.1 * mini(late, 3)))
	var tip := 0
	if stars == 5 and (order.pers == "kind" or rng.randf() < 0.25):
		tip = maxi(3, int(order.labor * 0.2))
	var bonus := int(order.labor * 0.05 * mini(streak, 5)) if stars == 5 else 0
	streak = streak + 1 if stars == 5 else 0
	var got := maxi(0, pay) + tip + bonus
	order.stage = "done"
	orders.erase(order)
	rep = clampi(rep + (stars - 3) * 2 + 1, 0, 100)
	var review := {"day": day, "client": order.client, "stars": stars, "text_key": "REV_%d_%d" % [stars, rng.randi_range(1, 2)], "args": {}, "pay": got, "type": order.type}
	reviews.append(review)
	if reviews.size() > 60:
		reviews.pop_front()
	_post(order.client, "client", "MSG_THX_%d" % stars)
	if tip > 0:
		_post(order.client, "client", "MSG_TIP", {"sum": tip})
	today.orders = int(today.get("orders", 0)) + 1
	_earn(got)
	if bonus > 0:
		notify.emit(tr("NOTE_STREAK").format({"n": streak, "sum": bonus}), "good")
	bump("delivered")
	bump("done_" + str(order.type))
	if stars == 5:
		bump("stars5")
	add_xp(25 + int(order.labor / 2.0) + stars * 4)
	reviewed.emit(review)
	orders_changed.emit()
	return got


## Good parts taken out of a client's PC go back to them; dead ones stay with the workshop.
func _hand_back(pc: Dictionary) -> void:
	for i in range(inventory.size() - 1, -1, -1):
		var inst: Dictionary = inventory[i]
		if int(inst.get("cl", -1)) == int(pc.uid):
			if inst.get("b", false):
				inst.erase("cl")
			else:
				inventory.remove_at(i)


func _fail_order(o: Dictionary) -> void:
	var refund := int(o.deposit)
	var back := mini(money, refund)
	money -= back
	debt += refund - back
	var pc := find_pc(int(o.pc))
	if not pc.is_empty():
		for cat in pc.parts:
			var inst: Dictionary = pc.parts[cat]
			if inst.get("own", false):
				inst.erase("own")
				inventory.append(inst)
		for i in range(inventory.size() - 1, -1, -1):
			if int(inventory[i].get("cl", -1)) == int(pc.uid):
				inventory.remove_at(i)
		pcs.erase(pc)
		if bench_pc == int(pc.uid):
			bench_pc = -1
	o.stage = "done"
	orders.erase(o)
	rep = maxi(0, rep - 6)
	streak = 0
	var review := {"day": day, "client": o.client, "stars": 1, "text_key": "REV_FAIL", "args": {}, "pay": 0, "type": o.type}
	reviews.append(review)
	_post(o.client, "client", "MSG_FAIL")
	reviewed.emit(review)


# ---------------------------------------------------------------- phone

func _post(client: String, from: String, text_key: String, args := {}) -> void:
	if not threads.has(client):
		threads[client] = []
	threads[client].append({"from": from, "text_key": text_key, "args": args, "day": day, "minute": minute})
	while threads[client].size() > 30:
		threads[client].pop_front()
	if from == "client":
		unread[client] = int(unread.get(client, 0)) + 1
	messages_changed.emit()


func mark_read(client: String) -> void:
	if int(unread.get(client, 0)) > 0:
		unread[client] = 0
		messages_changed.emit()


func unread_total() -> int:
	var n := 0
	for k in unread:
		n += int(unread[k])
	return n


# ---------------------------------------------------------------- time, levels, days

func add_time(minutes: float) -> void:
	if sandbox:
		return
	var before := minute
	minute = mini(1439, minute + int(round(minutes)))
	if minute != before:
		clock_changed.emit(minute)
	if before < LATE_MINUTE and minute >= LATE_MINUTE:
		notify.emit(tr("NOTE_LATE"), "warn")


func is_late() -> bool:
	return minute >= LATE_MINUTE


func xp_need(lv := -1) -> int:
	var l := level if lv < 0 else lv
	var n: int = Data.XP_STEPS.size()
	if l - 1 < n:
		return int(Data.XP_STEPS[maxi(0, l - 1)])
	return int(Data.XP_STEPS[n - 1]) + 300 * (l - n)


func xp_next() -> int:
	return xp_need()


func add_xp(n: int) -> void:
	if n <= 0 or sandbox:
		return
	xp += n
	xp_gained.emit(n)
	while xp >= xp_need():
		xp -= xp_need()
		level += 1
		level_up.emit(level)
		notify.emit(tr("NOTE_LEVEL_UP").format({"n": level}), "good")
		quest_changed.emit()
	changed.emit()


func bump(stat: String, n := 1) -> void:
	if sandbox:
		return
	stats[stat] = int(stats.get(stat, 0)) + n
	_check_ranks.call_deferred()      # after the deal itself, so the bonus never mixes with its money
	quest_changed.emit()


## Sleep: parcels arrive, orders age, the markets change and new clients write.
func end_day() -> Dictionary:
	var summary := {"day": day, "income": int(today.get("income", 0)), "spent": int(today.get("spent", 0)),
		"orders": int(today.get("orders", 0)), "arrived": [], "failed": [], "sold": [], "rent": 0, "fee": 0, "event": "", "offers": 0, "workers": []}
	day += 1
	minute = DAY_START
	for d in deliveries.duplicate():
		if int(d.day) <= day:
			deliveries.erase(d)
			inventory.append(make_inst(str(d.id)))
			summary.arrived.append(d.id)
	for o in orders.duplicate():
		if str(o.stage) == "offer":
			if day - int(o.made) >= 2:
				orders.erase(o)
				_post(o.client, "client", "MSG_GONE")
		elif o.accepted:
			if day > int(o.deadline) + 2:
				summary.failed.append(o.client)
				_fail_order(o)
			elif day == int(o.deadline) + 1:
				_post(o.client, "client", "MSG_LATE")
	for s in selling.duplicate():
		var chance := clampf(1.7 - float(s.price) / maxf(1.0, value(s.inst)), 0.05, 0.9)
		if rng.randf() < chance:
			selling.erase(s)
			_earn(int(s.price))
			summary.sold.append(s.inst.id)
	var rent := int(Data.ROOMS[home].rent)
	if rent > 0:
		var paid := mini(money, rent)
		money -= paid
		debt += rent - paid
		summary.rent = rent
	if day % 7 == 1:
		if debt > 0 and week_paid <= 0:
			summary.fee = mini(30, int(ceil(debt * 0.02)))
			debt += summary.fee
		week_paid = 0
	if str(event.id) != "":
		event.left = int(event.left) - 1
		if int(event.left) <= 0:
			event = {"id": "", "left": 0}
	if str(event.id) == "" and day >= 3 and rng.randf() < 0.3:
		var id: String = _pick(Data.EVENTS.keys())
		event = {"id": id, "left": int(Data.EVENTS[id].days)}
		summary.event = id
	_refresh_markets()
	var offers := orders.filter(func(o): return o.stage == "offer").size()
	var n := 1 + (1 if rep >= 20 else 0) + (1 if rng.randf() < 0.45 else 0)
	var cap := int(Data.ROOMS[home].offers)
	while n > 0 and offers < cap:
		gen_order()
		offers += 1
		n -= 1
		summary.offers += 1
	if _ensure_free_work():
		summary.offers += 1
	_buyers_day()
	today = _new_today()
	_run_workers(summary.workers)
	_new_daily()
	day_ended.emit(summary)
	_emit_all()
	_autosave()
	return summary


# ---------------------------------------------------------------- places

func unlocked(what: String) -> bool:
	if Data.PLACES.has(what):
		return level >= int(Data.PLACES[what].lvl)
	if Data.CITIES.has(what):
		return level >= int(Data.CITIES[what].lvl)
	return true


func travel_minutes(place_id: String) -> int:
	if place_id == place or not Data.PLACES.has(place_id):
		return 0
	var a: Array = Data.PLACES[place].pos
	var b: Array = Data.PLACES[place_id].pos
	var m := 10.0 + Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])) * 35.0
	if _city_of(place_id) != city:
		m += 120.0
	return int(m)


func travel_time(place_id: String) -> int:
	return travel_minutes(place_id)


## Drive to a place. Returns the minutes spent (0 if locked or already there).
func travel(place_id: String) -> int:
	if not Data.PLACES.has(place_id):
		return 0
	if not unlocked(place_id):
		notify.emit(tr("NOTE_NEED_LEVEL").format({"n": Data.PLACES[place_id].lvl}), "warn")
		return 0
	var m := travel_minutes(place_id)
	if m == 0:
		return 0
	add_time(m)
	var info: Dictionary = Data.PLACES[place_id]
	place = place_id
	place_changed.emit()
	var to := _city_of(place_id)
	if to != city:
		city = to
		city_changed.emit()
	if place_id == "radio":
		bump("visit_radio")
	if str(info.city) == "c2":
		bump("visit_c2")
	bump("travels")
	return m


func is_open(place_id: String) -> bool:
	if not Data.PLACES.has(place_id):
		return false
	var h := minute / 60.0
	return h >= float(Data.PLACES[place_id].open) and h < float(Data.PLACES[place_id].close)


# ---------------------------------------------------------------- quests and daily tasks

func _stat(id: String) -> int:
	match id:
		"level":
			return level
		"home":
			return home
		"debt":
			return debt
		"tools":
			return tools.size()
	return int(stats.get(id, 0))


## The current story goal: {id, title, desc, goal, value, done, money, xp}; {} when all are finished.
func quest() -> Dictionary:
	if quest_i >= Data.QUESTS.size():
		return {}
	var q: Dictionary = Data.QUESTS[quest_i]
	var v := _stat(q.stat)
	var done: bool = v <= int(q.goal) if q.stat == "debt" else v >= int(q.goal)
	return {"id": q.id, "title": "Q_" + str(q.id).to_upper(), "desc": "Q_" + str(q.id).to_upper() + "_D", "goal": q.goal,
		"value": v, "done": done, "money": q.money, "xp": q.xp}


func claim_quest() -> bool:
	var q := quest()
	if q.is_empty() or not q.done:
		return false
	quest_i += 1
	_earn(int(q.money))
	add_xp(int(q.xp))
	quest_changed.emit()
	return true


func _new_daily() -> void:
	var pool := Data.DAILY.filter(func(d): return int(d.lvl) <= level)
	pool.shuffle()
	daily = []
	for d in pool.slice(0, 3):
		daily.append({"id": d.id, "stat": d.stat, "goal": d.goal, "start": _stat(d.stat), "money": d.money, "claimed": false})
	quest_changed.emit()


## Today's tasks: [{id, title, goal, value, done, claimed, money}].
func daily_tasks() -> Array:
	var out := []
	for d in daily:
		var v := mini(_stat(d.stat) - int(d.start), int(d.goal))
		out.append({"id": d.id, "title": "DAILY_" + str(d.id).to_upper(), "goal": d.goal, "value": maxi(0, v),
			"done": v >= int(d.goal), "claimed": d.claimed, "money": d.money})
	return out


func claim_daily(i: int) -> bool:
	if i < 0 or i >= daily.size():
		return false
	var t: Dictionary = daily_tasks()[i]
	if not t.done or t.claimed:
		return false
	daily[i].claimed = true
	_earn(int(t.money))
	add_xp(10)
	quest_changed.emit()
	return true


# ---------------------------------------------------------------- gifts, boxes, ranking

func _real_day() -> int:
	return int((Time.get_unix_time_from_system() + Time.get_time_zone_from_system().bias * 60.0) / 86400.0)


## Number (1..7) of the gift that can be taken now, 0 when today's is already taken.
func gift_ready() -> int:
	if int(gifts.last) == _real_day():
		return 0
	return (int(gifts.row) if int(gifts.last) == _real_day() - 1 else 0) % 7 + 1


func take_gift() -> Dictionary:
	var n := gift_ready()
	if n == 0:
		return {}
	gifts.row = int(gifts.row) + 1 if int(gifts.last) == _real_day() - 1 else 1
	gifts.last = _real_day()
	var g: Dictionary = Data.GIFTS[n - 1]
	if g.has("money"):
		_earn(int(g.money))
	else:
		boxes[g.box] = int(boxes.get(g.box, 0)) + 1
	quest_changed.emit()
	_autosave()
	return g


static func rarity(id: String) -> int:
	var p := int(Data.parts[id].price)
	for i in Data.RARITY_CUTS.size():
		if p < Data.RARITY_CUTS[i]:
			return i
	return Data.RARITY_CUTS.size()


func buy_box(kind: String) -> bool:
	if not _pay(int(Data.BOXES[kind].price)):
		return false
	boxes[kind] = int(boxes.get(kind, 0)) + 1
	changed.emit()
	return true


## The parts go straight to the storage; returns them. Some are broken, like in life.
func open_box(kind: String) -> Array:
	if int(boxes.get(kind, 0)) <= 0:
		return []
	boxes[kind] = int(boxes[kind]) - 1
	var by := [[], [], [], [], []]
	for id in Data.parts:
		if Data.parts[id].cat != "case":
			by[rarity(id)].append(id)
	var out := []
	for k in int(Data.BOXES[kind].n):
		var w: Array = Data.BOXES[kind].w
		var tot := 0.0
		for x in w:
			tot += float(x)
		var roll := rng.randf() * tot
		var r := 0
		while r < 4 and roll > float(w[r]):
			roll -= float(w[r])
			r += 1
		# the very first box always hides something good
		if int(stats.get("boxes", 0)) == 0 and k == int(Data.BOXES[kind].n) - 1:
			r = maxi(r, 1)
		var inst := make_inst(str(_pick(by[r])), rng.randi_range(35, 92), rng.randf_range(0.2, 0.9), rng.randf() < 0.22)
		inventory.append(inst)
		out.append(inst)
	bump("boxes")
	add_xp(5)
	inventory_changed.emit()
	_autosave()
	return out


func fame() -> int:
	return int(stats.get("delivered", 0)) * 6 + int(stats.get("stars5", 0)) * 4 + int(stats.get("repairs", 0)) * 2 \
		+ int(stats.get("sold_pcs", 0)) * 8 + (level - 1) * 5


func _master_score(m: Dictionary) -> int:
	return int(m.base) + int(m.grow) * (day - 1)


## [{name, score, me}], the best first.
func ranking() -> Array:
	var rows := [{"name": tr("RATING_YOU"), "score": fame(), "me": true}]
	for m in Data.MASTERS:
		rows.append({"name": m.name, "score": _master_score(m), "me": false})
	rows.sort_custom(func(a, b): return int(a.score) > int(b.score))
	return rows


## A bonus for every master left behind, once each.
func _check_ranks() -> void:
	if not started or sandbox or int(stats.get("delivered", 0)) < 2:
		return
	for m in Data.MASTERS:
		if not passed.has(m.name) and fame() > _master_score(m):
			passed[m.name] = true
			var bonus := 20 + int(m.base)
			_earn(bonus)
			notify.emit(tr("RATING_PASSED").format({"name": m.name, "price": UI.money(bonus)}), "good")


# ---------------------------------------------------------------- skills, hints

## Guide marks: during the first order, or when Settings > Hints is on.
func guide() -> bool:
	return sandbox or hints or int(stats.get("delivered", 0)) == 0


func has_skill(id: String) -> bool:
	return sandbox or skills.has(id)


## The player finished a video lesson.
func learn(id: String) -> bool:
	if not Data.SKILLS.has(id) or skills.has(id):
		return false
	var lv := int(Data.SKILLS[id].lvl)
	if level < lv:
		notify.emit(tr("NOTE_NEED_LEVEL").format({"n": lv}), "warn")
		return false
	skills[id] = true
	add_time(15)
	add_xp(8)
	bump("skills")
	skills_changed.emit()
	changed.emit()
	notify.emit(tr("NOTE_SKILL").format({"item": tr("SKILL_" + id.to_upper())}), "good")
	return true


# ---------------------------------------------------------------- what a human sees

## What happens when you press power, as a person observes it (never the diagnosis):
## {fans, beeps, led "CPU"|"DRAM"|"VGA"|"BOOT"|"", screen, sound, smell, smoke, dies_after seconds}.
## screen: black, pcie_power, cmos_error, fan_error, no_boot, artifacts, slow_boot, popups, desktop.
func power_on(pc: Dictionary) -> Dictionary:
	var r := {"fans": false, "beeps": "", "led": "", "screen": "black", "sound": "", "smell": "", "smoke": false, "dies_after": 0.0}
	if pc.is_empty() or not _phys().on(pc, "psu", "cord", true) or not _phys().on(pc, "psu", "sw", true):
		return r
	var post := post_check(pc)
	var ps: Dictionary = pc.parts
	var fl: Dictionary = pc.flags
	if pc.get("smoked", false):
		r.smell = "burnt"
		r.smoke = true
	var psu_f: String = fault_of(ps.psu) if ps.has("psu") else ""
	if post.boot == "nopower":
		if psu_f in ["psu_short", "burnt"]:
			r.smell = "burnt"
		return r
	r.fans = true
	var gpu_f: String = fault_of(ps.gpu) if ps.has("gpu") else ""
	var cool_f: String = fault_of(ps.cool) if ps.has("cool") else ""
	if pc_dirt(pc) > 0.55:
		r.sound = "loud"
	if gpu_f == "gpu_fan" or cool_f == "cool_fan" or psu_f == "psu_fan":
		r.sound = "rattle"
	if ps.has("sto") and str(part(ps.sto).kind) == "hdd" and fault_of(ps.sto) == "sto_dead":
		r.sound = "click"
	var debug_leds := ps.has("mb") and int(part(ps.mb).year) >= 2018
	match str(post.boot):
		"nopost":
			r.led = "CPU"
		"beeps":
			r.beeps = "long long long"
			r.led = "DRAM"
		"noimage":
			if ps.has("gpu") and not fl.gpu.power:
				r.screen = "pcie_power"
			else:
				r.beeps = "long short short"
				r.led = "VGA"
			if gpu_f == "gpu_conn":
				r.smell = "burnt"
		_:
			r.beeps = "short"
			if post.cmos_err:
				r.screen = "cmos_error"
			elif post.fan_error:
				r.screen = "fan_error"
			elif post.no_boot:
				r.screen = "no_boot"
				r.led = "BOOT"
			elif gpu_f == "gpu_vram":
				r.screen = "artifacts"
			elif post.slow:
				r.screen = "slow_boot"
			elif int(fl.sys.virus) > 0:
				r.screen = "popups"
			else:
				r.screen = "desktop"
	if not debug_leds:
		r.led = ""
	if psu_f in ["psu_caps", "psu_fan"]:
		r.dies_after = 40.0
		if psu_f == "psu_caps":
			r.sound = "whine"
	elif post.ok and bench_calc(pc).temp >= 97:
		r.dies_after = 60.0
	if ps.has("cool") and int(_phys().bits(pc, "cool", "scr", 15)) == 0:
		r.dies_after = 5.0        # no pressure on the lid
	return r


## The observations of power_on() in plain words.
func describe_power(o: Dictionary) -> String:
	var out: Array = []
	if not o.fans:
		out.append(tr("PWR_DEAD"))
	else:
		out.append(tr("PWR_FANS"))
		if o.beeps != "":
			out.append(tr("PWR_BEEP_" + str(o.beeps).replace(" ", "_").to_upper()))
		if o.led != "":
			out.append(tr("PWR_LED").format({"led": o.led}))
		out.append(tr("PWR_SCR_" + str(o.screen).to_upper()))
	if o.sound != "":
		out.append(tr("PWR_SOUND_" + str(o.sound).to_upper()))
	if o.smoke:
		out.append(tr("PWR_SMOKE"))
	elif o.smell != "":
		out.append(tr("PWR_SMELL"))
	if float(o.dies_after) > 0.0:
		out.append(tr("PWR_DIES").format({"n": int(o.dies_after)}))
	return " ".join(out)


# ---------------------------------------------------------------- whole computers for sale

const SELLER_PERS := {"SELLER_1": "honest", "SELLER_2": "shady", "SELLER_3": "greedy", "SELLER_4": "hurry", "SELLER_5": "honest", "SELLER_6": "shady"}
const PC_CLAIMS := {"working": ["CLAIM_WORKS", "CLAIM_UPGRADE", "CLAIM_MOVING", "CLAIM_OFFICE"],
	"broken": ["CLAIM_NOT_BOOT", "CLAIM_SUDDEN", "CLAIM_STORM", "CLAIM_AS_IS"],
	"jackpot": ["CLAIM_UNKNOWN", "CLAIM_SMOKE", "CLAIM_ESTATE", "CLAIM_GIFT"],
	"trap": ["CLAIM_GAMING", "CLAIM_BARELY_USED", "CLAIM_WORKS", "CLAIM_AS_IS"]}
const BROKEN_CHANCE := {"scrap": 0.9, "radio": 0.6, "pawn": 0.3, "used": 0.45}


func _value_if_ok(inst: Dictionary) -> int:
	var copy := inst.duplicate()
	copy["b"] = false
	return value(copy)


## A whole computer offered on a market. kind: working, broken, jackpot (dead but rich), trap.
func _pc_listing(market_id: String, kind: String) -> Dictionary:
	var tier := 4 if kind == "jackpot" else (0 if level <= 1 else _tier())
	var pc := _build_client_pc(_random_rig(tier))
	pc.owner = "me"
	for cat in pc.parts:
		pc.parts[cat].c = rng.randi_range(40, 90)
		pc.parts[cat].d = rng.randf_range(0.15, 0.85)
	var faults: Array = []
	if kind == "broken" or kind == "jackpot":
		var cats: Array = ["psu", "psu", "mb", "ram", "ram", "cool", "sto", "gpu", "cpu"].filter(func(c): return pc.parts.has(c))
		for i in 1 + (1 if rng.randf() < 0.25 else 0):
			var cat: String = _pick(cats)
			if kind == "jackpot" and cat in ["gpu", "cpu"] and rng.randf() < 0.7:
				cat = "psu"
			var f := pick_fault(pc.parts[cat].id)
			set_fault(pc.parts[cat], f)
			faults.append(f)
	var fake := false
	if kind == "trap":
		if pc.parts.has("gpu") and rng.randf() < 0.55:
			# "a gaming monster" that hides an office card
			pc.parts.gpu = make_inst("NVIDIA GeForce GT 710", rng.randi_range(40, 80), 0.5)
			pc.flags.gpu = _default_flags(pc.parts.gpu)
			fake = true
		else:
			var cat2: String = "gpu" if pc.parts.has("gpu") else "mb"
			var f2 := pick_fault(pc.parts[cat2].id)
			set_fault(pc.parts[cat2], f2)
			faults.append(f2)
	if kind != "jackpot" and rng.randf() < 0.15:
		pc.parts.erase("sto")
		pc.flags.erase("sto")
	var full := 0
	var avg_c := 0
	var avg_d := 0.0
	for cat in pc.parts:
		full += _value_if_ok(pc.parts[cat])
		avg_c += int(pc.parts[cat].c)
		avg_d += float(pc.parts[cat].d)
	var n := maxi(1, pc.parts.size())
	var k: float = {"working": 1.05, "broken": 0.45, "jackpot": 0.13, "trap": 0.85}[kind]
	var price := maxi(5, int(round(full * k * rng.randf_range(0.9, 1.1) / 5.0)) * 5)
	var seller: String = SELLERS[rng.randi() % SELLERS.size()]
	var claim: String = _pick(PC_CLAIMS[kind])
	var visible: Array = ["case"]
	if pc.parts.has("case") and part(pc.parts.case).glass:
		for cat in ["gpu", "cool", "ram"]:
			if pc.parts.has(cat):
				visible.append(cat)
	# "id" is the case: code that only knows single parts still shows something sensible
	return {"uid": uid(), "market": market_id, "kind": "pc", "id": str(pc.parts.case.id), "pc": pc, "c": int(avg_c / float(n)), "d": avg_d / n,
		"f": "", "s": -1, "claims": [claim], "visible": visible, "truth": {"kind": kind, "faults": faults, "fake": fake},
		"price": price, "min": maxi(3, int(price * rng.randf_range(0.72, 0.9))), "patience": rng.randi_range(3, 5),
		"seller": seller, "persona": SELLER_PERS.get(seller, "honest"), "note": claim, "known": false, "checked": false,
		"day": day, "looked": {}, "mem": {},
		"allow": {"power_on": rng.randf() < {"radio": 0.55, "scrap": 0.45}.get(market_id, 1.0),
			"open": rng.randf() < {"pawn": 0.5, "used": 0.7}.get(market_id, 0.9)}}


## Puts whole computers into the markets (called from _refresh_markets).
func _add_pc_listings() -> void:
	used = used.filter(func(l): return not l.has("pc") or day - int(l.day) < 2)
	var count := {"used": 1 if rng.randf() < 0.7 else 0, "radio": 2, "pawn": 1, "scrap": 1 + rng.randi_range(0, 1)}
	for m in count:
		for i in int(count[m]):
			var roll := rng.randf()
			var kind := "working"
			if roll < float(BROKEN_CHANCE[m]):
				kind = "broken"
			elif level >= 2 and roll > 0.9:
				kind = "trap"
			_market_array(m).append(_pc_listing(m, kind))
	if level >= 3 and rng.randf() < 0.18:
		var where: String = _pick(["radio", "scrap", "pawn", "used"])
		_market_array(where).append(_pc_listing(where, "jackpot"))


func _market_array(m: String) -> Array:
	match m:
		"used":
			return used
		"radio":
			return flea
	if not stalls.has(m):
		stalls[m] = []
	return stalls[m]


## Look at a whole computer on the spot. how: "look"|"power_on"|"open_side"|"ask". Returns {ok, text}.
func look_listing(l: Dictionary, how: String) -> Dictionary:
	if not l.has("pc") or _market_of(l).is_empty():
		return {"ok": false, "text": ""}
	var pc: Dictionary = l.pc
	var lines: Array = []
	var ok := true
	match how:
		"look":
			lines.append(tr("LOOK_DUSTY" if pc_dirt(pc) > 0.45 else "LOOK_CLEAN"))
			if "gpu" in l.visible and pc.parts.has("gpu"):
				lines.append(tr("LOOK_GLASS").format({"item": Data.short_name(pc.parts.gpu.id)}))
			if pc.parts.values().any(func(i): return fault_of(i) in ["psu_short", "burnt", "gpu_conn"]):
				lines.append(tr("PWR_SMELL"))
			add_time(5)
		"power_on":
			if not l.allow.power_on:
				ok = false
				lines.append(tr("CLAIM_NO_SOCKET"))
			else:
				lines.append(describe_power(power_on(pc)))
				add_time(5)
		"open_side":
			if not l.allow.open:
				ok = false
				lines.append(tr("CLAIM_NO_OPEN"))
			else:
				var names: Array = []
				for cat in Data.CATS:
					if not pc.parts.has(cat) or cat == "cpu":
						continue
					if not cat in l.visible:
						l.visible.append(cat)
					names.append(Data.short_name(pc.parts[cat].id))
					if fault_of(pc.parts[cat]) in Data.EYE_VISIBLE:
						pc.parts[cat]["k"] = true
						l.known = true
						lines.append(tr("LOOK_DAMAGE").format({"item": Data.short_name(pc.parts[cat].id)}))
				lines.push_front(tr("LOOK_INSIDE").format({"parts": ", ".join(names)}))
				if not pc.parts.has("sto"):
					lines.append(tr("LOOK_NO_DISK"))
				add_time(10)
		"ask":
			lines.append(tr(str(_pick(l.claims))))
			if str(l.persona) == "honest" and not (l.truth.faults as Array).is_empty():
				lines.append(tr("CLAIM_HONEST_FAULT"))
			add_time(3)
	var text := " ".join(lines)
	l.looked[how] = text
	l.checked = true
	market_changed.emit()
	return {"ok": ok, "text": text}


# ---------------------------------------------------------------- selling your computers to people

func pc_works(pc: Dictionary) -> bool:
	for cat in ["case", "mb", "cpu", "cool", "ram", "sto", "psu"]:
		if not pc.parts.has(cat):
			return false
	var p := post_check(pc)
	return p.ok and not p.fan_error and not _any_fault(pc) and not is_loose(pc)


## Put your own computer up for sale; buyers write and haggle (Talk, kind "buyer").
func list_pc(pc: Dictionary, price: int) -> bool:
	if str(pc.get("owner", "")) != "me" or not pc in pcs:
		return false
	pc["ask"] = maxi(1, price)
	sales = sales.filter(func(s): return int(s.pc) != int(pc.uid))
	_add_buyer(pc)
	market_changed.emit()
	return true


func unlist_pc(pc: Dictionary) -> void:
	pc.erase("ask")
	sales = sales.filter(func(s): return int(s.pc) != int(pc.get("uid", -1)))
	market_changed.emit()


func buyers_for(pc: Dictionary) -> Array:
	return sales.filter(func(s): return int(s.pc) == int(pc.get("uid", -1)))


func _add_buyer(pc: Dictionary) -> void:
	var taken := {}
	for s in sales:
		taken[s.name] = true
	var names: Array = Data.BUYERS.keys().filter(func(n): return not taken.has(n))
	if names.is_empty():
		return
	var who: String = _pick(names)
	var pers: String = Data.BUYERS[who]
	var works := pc_works(pc)
	var k: float = {"kind": 1.2, "stingy": 1.05, "gamer": 1.3, "picky": 1.15, "hurry": 1.35}.get(pers, 1.15)
	var mx := maxi(3, int(pc_value(pc) * k * rng.randf_range(0.92, 1.12) * (1.0 if works else 0.8)))
	var offer := maxi(2, int(round(mini(int(pc.get("ask", mx)), mx) * rng.randf_range(0.72, 0.88) / 5.0)) * 5)
	sales.append({"uid": uid(), "pc": pc.uid, "name": who, "persona": pers, "offer": offer, "max": mx, "day": day,
		"works": works, "mem": {}})
	_post(who, "client", "MSG_BUYER", {"price": offer})


## Sell to a buyer at price (-1: their offer). Returns the money.
func sell_to(sale: Dictionary, price := -1) -> int:
	if not sale in sales:
		return 0
	var pc := find_pc(int(sale.pc))
	if pc.is_empty():
		sales.erase(sale)
		return 0
	var p := int(sale.offer) if price < 0 else mini(price, int(sale.max))
	var works := pc_works(pc)
	pcs.erase(pc)
	if bench_pc == int(pc.uid):
		bench_pc = -1
	sales = sales.filter(func(s): return int(s.pc) != int(pc.uid))
	_earn(p)
	bump("sold_pcs")
	add_xp(clampi(int(p / 20.0), 5, 80))
	if works:
		rep = mini(100, rep + 1)
	elif (sale.mem as Dictionary).get("said_works", false):
		rep = maxi(0, rep - 4)        # sold a broken one as working
	_post(str(sale.name), "client", "MSG_BUYER_THANKS")
	pcs_changed.emit()
	market_changed.emit()
	return p


func decline_buyer(sale: Dictionary) -> void:
	sales.erase(sale)
	market_changed.emit()


func _buyers_day() -> void:
	sales = sales.filter(func(s): return day - int(s.day) < 2 and not find_pc(int(s.pc)).is_empty())
	for pc in pcs:
		if str(pc.owner) != "me" or not pc.has("ask"):
			continue
		var fair := float(pc_value(pc)) / maxf(1.0, float(pc.ask))
		if buyers_for(pc).size() < 3 and rng.randf() < clampf(0.75 * fair, 0.15, 0.95):
			_add_buyer(pc)


# ---------------------------------------------------------------- staff

func worker_candidates() -> Array:
	var hired := workers.map(func(w): return w.id)
	return Data.WORKERS.filter(func(w): return int(w.lvl) <= level and not w.id in hired)


func hire(id: String) -> bool:
	if home < 2:
		notify.emit(tr("NOTE_NEED_KIOSK"), "warn")
		return false
	for info in worker_candidates():
		if info.id == id:
			if not _pay(int(info.price)):
				return false
			workers.append({"id": id, "role": info.role, "name": info.name, "level": int(info.skill), "wage": int(info.wage), "busy": false})
			notify.emit(tr("NOTE_HIRED").format({"name": tr(str(info.name))}), "good")
			workers_changed.emit()
			changed.emit()
			return true
	return false


func fire(id: String) -> void:
	workers = workers.filter(func(w): return w.id != id)
	workers_changed.emit()
	changed.emit()


## Staff work once a day; each leaves a line {id, text_key, args} for the day summary.
func _run_workers(out: Array) -> void:
	for w in workers.duplicate():
		var who := tr(str(w.name))
		if money < int(w.wage):
			workers.erase(w)
			out.append({"id": w.id, "text_key": "WK_LEFT", "args": {"name": who}})
			workers_changed.emit()
			continue
		money -= int(w.wage)
		var skill := int(w.level)
		match str(w.role):
			"scout":
				if rng.randf() < 0.4 + 0.2 * skill:
					var l := _pc_listing("used", "broken" if rng.randf() < 0.7 else "working")
					l.price = maxi(5, int(l.price * 0.75))
					l.min = maxi(3, int(l.price * 0.9))
					used.append(l)
					out.append({"id": w.id, "text_key": "WK_FOUND", "args": {"name": who, "price": l.price}})
			"repairer":
				var done := _staff_repair(skill)
				if done != "":
					out.append({"id": w.id, "text_key": "WK_FIXED", "args": {"name": who, "item": done}})
			"seller":
				var got := _staff_sell(skill)
				if got > 0:
					out.append({"id": w.id, "text_key": "WK_SOLD", "args": {"name": who, "price": got}})


func _staff_repair(skill: int) -> String:
	if rng.randf() > 0.55 + 0.2 * skill:
		return ""
	for o in active_orders():
		var cpc := order_pc(o)
		if cpc.is_empty() or not o.type in ["virus", "clean"] or str(o.stage) == "ready":
			continue
		# done directly: staff work must not move the player's clock
		if o.type == "virus":
			cpc.flags.sys.virus = 0
			if cpc.parts.has("sto"):
				cpc.parts.sto["virus"] = 0
		else:
			for cat in cpc.parts:
				cpc.parts[cat].d = minf(float(cpc.parts[cat].d), 0.06)
			if o.get("paste", false):
				cpc.paste = 0.75
		_refresh(cpc)
		pcs_changed.emit()
		return tr(str(o.client))
	var parts_list := inventory.duplicate()
	for pc in pcs:
		if str(pc.owner) == "me":
			parts_list.append_array(pc.parts.values())
	for inst in parts_list:
		var fx := fault_fix(inst)
		if fx in ["", "replace", "chip"] or (fx == "bga" and skill < 2):
			continue
		var cost := int(Data.FAULTS[fault_of(inst)].cost)
		if cost > money:
			continue
		money -= cost
		set_fault(inst, "")
		inst["k"] = true
		inventory_changed.emit()
		pcs_changed.emit()
		return Data.short_name(inst.id)
	return ""


func _staff_sell(skill: int) -> int:
	for pc in pcs.duplicate():
		if str(pc.owner) == "me" and pc.has("ask") and pc_works(pc) and int(pc.ask) <= int(pc_value(pc) * (1.05 + 0.1 * skill)) \
				and rng.randf() < 0.35 + 0.15 * skill:
			var p := int(pc.ask)
			unlist_pc(pc)
			pcs.erase(pc)
			_earn(p)
			bump("sold_pcs")
			return p
	return 0


# ---------------------------------------------------------------- jobs without a PC (laptop, recovery, water)

## ok: the minigame result. Fail: try again, small penalty. Returns the money received.
func finish_job(order: Dictionary, ok: bool) -> int:
	if not order in orders or not order.get("job", false) or str(order.stage) != "on_bench":
		return 0
	add_time(45)
	if not ok:
		order["fails"] = int(order.get("fails", 0)) + 1
		rep = maxi(0, rep - 1)
		notify.emit(tr("NOTE_JOB_FAIL"), "warn")
		_post(order.client, "client", "MSG_JOB_RETRY")
		orders_changed.emit()
		return 0
	var stars := clampi(5 - mini(3, maxi(0, day - int(order.deadline))) - mini(2, int(order.get("fails", 0))), 1, 5)
	return _payout(order, stars)


# ---------------------------------------------------------------- cities

func _city_of(place_id: String) -> String:
	return home_city if place_id == "home" else str(Data.PLACES[place_id].city)


## Move the whole workshop to another city: clients pay more there.
func move_home(c: String) -> bool:
	if not Data.CITIES.has(c) or c == home_city:
		return false
	var info: Dictionary = Data.CITIES[c]
	if level < int(info.lvl):
		notify.emit(tr("NOTE_NEED_LEVEL").format({"n": info.lvl}), "warn")
		return false
	if home < 2:
		notify.emit(tr("NOTE_NEED_KIOSK"), "warn")
		return false
	if not _pay(int(info.move)):
		return false
	home_city = c
	city = c
	place = "home"
	add_time(240)
	notify.emit(tr("NOTE_MOVED").format({"item": tr(str(info.name))}), "good")
	city_changed.emit()
	place_changed.emit()
	return true


## Keeps chat history (free text is stored as is).
func post_chat(key: String, from: String, text: String, args := {}) -> void:
	_post(key, from, text, args)
