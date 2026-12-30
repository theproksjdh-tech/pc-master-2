class_name Lessons
extends RefCounted
## Video lessons. Every video is the real job played by a ghost finger (learn/ghost.gd) on a training part, and the
## practice is the same job for the player. Nothing of it touches the real game: Game.sandbox is on meanwhile.
## State: Game.lessons = {id: {"seen": bool, "stars": 0..3}}. A practised lesson gives its skill (Data.SKILLS).

const Flow := preload("res://scripts/flow.gd")
const RIG := {"case": "NZXT H5 Flow", "mb": "MSI PRO B760-P WIFI DDR4", "cpu": "Intel Core i5-12400F", "cool": "DeepCool GAMMAXX 400",
	"ram": "Kingston FURY Beast 16GB DDR4-3200", "gpu": "NVIDIA GeForce RTX 3070", "psu": "Corsair RM850x", "sto": "Samsung 990 PRO 2TB"}
const COLORS := {"build": Color("3d6fb4"), "care": Color("2f8f6b"), "fix": Color("8a5cc2"), "solder": Color("c2662f")}

## flow: a job on the 3D bench (what is already in the computer: have). mg: a minigame. pic: part on the preview.
const LIST := [
	{"id": "ram", "g": "build", "host": "WK_VITYA", "len": 50, "skill": "ram", "flow": "install", "cat": "ram", "have": ["case", "mb", "cpu", "cool"], "book": "ram"},
	{"id": "contacts", "g": "fix", "host": "WK_SONYA", "len": 25, "mg": "service", "mode": "contacts", "pic": "ram", "book": "ram"},
	{"id": "dust", "g": "care", "host": "WK_NIKA", "len": 60, "skill": "dust", "flow": "clean", "have": ["case", "mb", "cpu", "cool", "ram", "gpu", "psu"], "pic": "case", "book": "cleaning"},
	{"id": "paste", "g": "care", "host": "WK_GLEB", "len": 80, "skill": "paste", "flow": "repaste", "have": ["case", "mb", "cpu", "cool", "ram"], "pic": "cool", "book": "thermal_paste"},
	{"id": "battery", "g": "fix", "host": "WK_VITYA", "len": 25, "mg": "service", "mode": "battery", "pic": "mb", "book": "bios"},
	{"id": "cmos", "g": "fix", "host": "WK_VITYA", "len": 25, "mg": "service", "mode": "cmos", "pic": "mb", "book": "bios"},
	{"id": "fan", "g": "fix", "host": "WK_ARSEN", "len": 30, "mg": "service", "mode": "fan", "pic": "cool", "book": "cooler"},
	{"id": "cpu", "g": "build", "host": "WK_GLEB", "len": 35, "flow": "install", "cat": "cpu", "have": ["case", "mb"], "book": "cpu"},
	{"id": "mb", "g": "build", "host": "WK_ARSEN", "len": 60, "flow": "install", "cat": "mb", "have": ["case"], "book": "motherboard"},
	{"id": "cooler", "g": "build", "host": "WK_GLEB", "len": 60, "skill": "cooler", "flow": "install", "cat": "cool", "have": ["case", "mb", "cpu"], "book": "cooler"},
	{"id": "gpu", "g": "build", "host": "WK_VITYA", "len": 45, "skill": "gpu", "flow": "install", "cat": "gpu", "have": ["case", "mb", "cpu", "cool", "ram", "psu"], "book": "gpu"},
	{"id": "psu", "g": "build", "host": "WK_ARSEN", "len": 60, "skill": "psu_cables", "flow": "install", "cat": "psu", "have": ["case", "mb", "cpu", "cool", "ram", "gpu"], "book": "psu"},
	{"id": "front", "g": "build", "host": "WK_NIKA", "len": 25, "skill": "front_panel", "flow": "front", "have": ["case", "mb", "cpu", "cool", "ram", "psu"], "pic": "mb", "book": "cables"},
	{"id": "pins", "g": "fix", "host": "WK_SONYA", "len": 40, "mg": "service", "mode": "pins", "pic": "cpu", "lvl": 2, "book": "cpu"},
	{"id": "gpu_service", "g": "care", "host": "WK_GLEB", "len": 100, "mg": "gpusvc", "mode": "gpu_service", "part": "gpu", "fault": "gpu_paste", "pic": "gpu", "lvl": 2, "book": "thermal_paste"},
	{"id": "psu_service", "g": "care", "host": "WK_ARSEN", "len": 80, "mg": "psusvc", "mode": "psu_service", "part": "psu", "fault": "psu_fan", "pic": "psu", "lvl": 2, "book": "high_voltage"},
	{"id": "cables", "g": "build", "host": "WK_NIKA", "len": 90, "skill": "cable_mgmt", "flow": "cables", "have": ["case", "mb", "cpu", "cool", "ram", "gpu", "psu", "sto"], "pic": "psu", "lvl": 3, "book": "airflow"},
	{"id": "caps", "g": "solder", "host": "WK_SONYA", "len": 70, "skill": "solder", "mg": "solder", "mode": "caps", "pic": "mb", "lvl": 3, "book": "soldering"},
	{"id": "smd", "g": "solder", "host": "WK_ARSEN", "len": 70, "skill": "solder", "mg": "solder", "mode": "smd", "part": "psu", "fault": "psu_fuse", "pic": "psu", "lvl": 4, "book": "soldering"},
	{"id": "conn", "g": "solder", "host": "WK_ARSEN", "len": 80, "skill": "solder", "mg": "solder", "mode": "conn", "part": "gpu", "fault": "gpu_conn", "pic": "gpu", "lvl": 5, "book": "soldering"},
	{"id": "flash", "g": "fix", "host": "WK_NIKA", "len": 30, "mg": "service", "mode": "flash", "pic": "mb", "lvl": 3, "book": "bios"},
	{"id": "bga", "g": "solder", "host": "WK_SONYA", "len": 80, "skill": "bga", "mg": "solder", "mode": "bga", "pic": "gpu", "lvl": 5, "book": "soldering"},
	{"id": "chip", "g": "solder", "host": "WK_SONYA", "len": 90, "skill": "chip_swap", "mg": "chipswap", "mode": "chip", "part": "gpu", "fault": "gpu_dead", "pic": "gpu", "lvl": 6, "book": "soldering"},
]


static func find(id: String) -> Dictionary:
	for l in LIST:
		if l.id == id:
			return l
	return {}


static func title(l: Dictionary) -> String:
	return String(TranslationServer.translate("LS_%s_T" % str(l.id).to_upper()))


static func hello(l: Dictionary) -> String:
	return String(TranslationServer.translate("LS_%s_H" % str(l.id).to_upper()))


static func stars(id: String) -> int:
	return int((Game.lessons.get(id, {}) as Dictionary).get("stars", 0))


static func seen(id: String) -> bool:
	return bool((Game.lessons.get(id, {}) as Dictionary).get("seen", false))


static func level(l: Dictionary) -> int:
	return int(l.get("lvl", 1))


static func open(l: Dictionary) -> bool:
	return Game.level >= level(l)


## The lesson about a repair method ({} when there is none).
static func for_method(m: String) -> Dictionary:
	for l in LIST:
		if str(l.get("mode", "")) == m:
			return l
	return {}


static func must(l: Dictionary) -> bool:
	return str(l.get("skill", "")) in ["bga", "chip_swap"] and not Game.has_skill(str(l.skill))


static func part_id(l: Dictionary) -> String:
	return RIG[str(l.get("pic", l.get("cat", "case")))]


static func mark(id: String, key: String, v: Variant) -> void:
	if not Game.lessons.has(id):
		Game.lessons[id] = {"seen": false, "stars": 0}
	Game.lessons[id][key] = v


# ---------------------------------------------------------------- the training set

## Turns the real game off and remembers what a job could change.
static func sandbox(on: bool) -> void:
	if on == Game.sandbox:
		return
	if on:
		Game.set_meta("kept_inventory", Game.inventory.duplicate())
		Game.sandbox = true
		Game.paused += 1
	else:
		Game.inventory = Game.get_meta("kept_inventory")
		Game.sandbox = false
		Game.paused = maxi(0, Game.paused - 1)
		Game.inventory_changed.emit()
		Game.changed.emit()


static func rig(l: Dictionary) -> Dictionary:
	var pc: Dictionary = Game._new_pc_data("me")
	pc.name = "PC"
	for c in l.get("have", []):
		var inst := Game.make_inst(RIG[c], 90, 0.0)
		inst["s"] = -1
		Game.install(pc, inst, BasePanel.done_flags(c))
	match str(l.flow):
		"clean":
			for c in pc.parts:
				pc.parts[c].d = 0.7
			pc.flags.case.panel = true
		"repaste":
			pc.paste = 0.2
			pc.flags.case.panel = false
		_:
			if pc.flags.has("case"):
				pc.flags.case.panel = false
	return pc


## Starts the job on `stage` (main, or a learn/studio.gd): returns the running Control. Needs the sandbox.
static func start(stage: Node, l: Dictionary) -> Control:
	var pc := rig(l)
	var inst := {}
	if l.flow == "install":
		inst = Game.make_inst(RIG[l.cat], 100, 0.0)
	return Flow.start(stage, str(l.flow), pc, inst, str(l.get("cat", "")))


static func make_game(l: Dictionary) -> Control:
	var g: Control = load("res://scripts/minigames/%s.gd" % str(l.mg)).new()
	var inst := {}
	if l.has("part"):
		inst = Game.make_inst(RIG[l.part], 70, 0.6)
		inst["s"] = 0
		Game.set_fault(inst, str(l.fault))
	g.set("inst", inst)
	g.set("mode", str(l.mode))
	return g


## The player's turn. on_done is called with the number of stars (0: it did not work out, -1: left).
static func practice(main: Node, l: Dictionary, on_done: Callable) -> void:
	sandbox(true)
	if l.has("flow"):
		main.world.visible = true
		var f := start(main, l)
		if f == null:
			sandbox(false)
			on_done.call(-1)
			return
		f.done.connect(func(ok: bool):
			var st := _stars(int(f._mistakes)) if ok else (0 if int(f._mistakes) >= 3 else -1)
			main.get_tree().process_frame.connect(func(): _end(main, l, st, on_done), CONNECT_ONE_SHOT))
	else:
		var got := {}
		var g := make_game(l)
		var root: Control = main.push_overlay(g, false, true)
		g.connect("done", func(ok: Variant = null):
			var m := int(g.get("_mistakes"))
			got["st"] = (int(g.stars) if "stars" in g else _stars(m)) if ok else (0 if m >= 3 else -1)
			main.pop_overlay(root)
			_end(main, l, got.st, on_done), CONNECT_ONE_SHOT)


static func _stars(mistakes: int) -> int:
	return 3 if mistakes == 0 else (2 if mistakes <= 1 else 1)


static func _end(main: Node, l: Dictionary, st: int, on_done: Callable) -> void:
	sandbox(false)
	main.refresh_world()
	if st > 0:
		var first := stars(str(l.id)) == 0
		mark(str(l.id), "seen", true)
		mark(str(l.id), "stars", maxi(st, stars(str(l.id))))
		if l.has("skill") and not Game.has_skill(str(l.skill)):
			Game.learn(str(l.skill))
		elif first:
			Game.add_time(15)
			Game.add_xp(8)
	on_done.call(st)
