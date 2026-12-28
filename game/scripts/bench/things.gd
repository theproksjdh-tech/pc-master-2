extends RefCounted
## Everything a hand can touch on the computer: screws, latches, levers, panels, plugs, switches. list(pc)
## tells where they are and which tool turns them; build(pc) makes the small meshes that show their state
## (screws in or out, standoffs, dangling cables, the mains cord, the panels put aside, debug LEDs).
## Positions are case coordinates (world_geo.gd).
##
## A thing: {id, p, n (outward normal), r (touch radius, px), tools [ids], act "hold"|"flip"|"pull"|"tap",
## time (s, hold), cat (its part), through [parts that never hide it], on (state), todo (not finished yet),
## hint (i18n key of the guide text), i (index)}

const Geo := preload("res://scripts/world_geo.gd")
const Phys := preload("res://scripts/bench/phys.gd")

const Z := Geo.MB_Z
const S := Geo.SOCKET
const BACK_Z := -0.13
const PANE_AT := Vector3(-0.44, 0.235, 0.16)
const BPANE_AT := Vector3(-0.5, 0.235, 0.13)
const BUTTON := Vector3(-0.193, 0.4855, 0.04)
const SWITCH := Vector3(0.2165, 0.078, 0.026)
const CORD_IN := Vector3(0.226, 0.045, 0.028)
const CORD_OUT := Vector3(0.36, 0.0, 0.12)
const BATTERY := Vector3(0.102, 0.212, Z + 0.004)
const HAND := ["hand"]
const DRIVER := ["driver"]
const ANY := ["hand", "driver"]
const ROUTES := [Vector3(-0.09, 0.25, 0.05), Vector3(0.03, 0.29, 0.03), Vector3(-0.05, 0.12, 0.07)]
const TIES := [Vector3(-0.06, 0.38, -0.121), Vector3(-0.06, 0.24, -0.121), Vector3(0.05, 0.42, -0.121), Vector3(0.0, 0.1, -0.121)]
const LEDS := [["CPU", "ff5a48"], ["DRAM", "ffb43d"], ["VGA", "f4f7f2"], ["BOOT", "8be04a"]]
## where the loose end of each cable hangs
const HANG := {"atx": Vector3(-0.1, 0.15, 0.07), "eps": Vector3(0.0, 0.17, 0.1), "gpu": Vector3(-0.045, 0.115, 0.11), "sata_p": Vector3(-0.1, 0.08, 0.1),
	"sata_d": Vector3(-0.06, 0.1, 0.05), "fan": Vector3(0.04, 0.42, 0.055), "front": Vector3(-0.1, 0.1, -0.03)}


static func mb_holes(is_matx: bool) -> Array:
	var out: Array = []
	for row in ([0, 1, 2] if is_matx else [0, 1, 3]):
		for hx in [Geo.HOLES_X[0], Geo.HOLES_X[2]]:
			out.append(Vector3(hx, Geo.HOLES_Y[row], Z + 0.003))
	return out


static func cooler_screws() -> Array:
	return [S + Vector3(-0.037, 0.037, 0.03), S + Vector3(0.037, -0.037, 0.03), S + Vector3(0.037, 0.037, 0.03), S + Vector3(-0.037, -0.037, 0.03)]


static func psu_screws() -> Array:
	return [Vector3(0.2155, 0.022, -0.063), Vector3(0.2155, 0.092, 0.062), Vector3(0.2155, 0.022, 0.062), Vector3(0.2155, 0.092, -0.063)]


static func thumbs() -> Array:
	return [Vector3(0.2295, 0.13, 0.1105), Vector3(0.2295, 0.35, 0.1105)]


static func back_thumbs() -> Array:
	return [Vector3(0.2295, 0.13, -0.121), Vector3(0.2295, 0.35, -0.121)]


static func standoff_at(i: int) -> Vector3:
	return Vector3(Geo.HOLES_X[0 if i % 2 == 0 else 2], Geo.HOLES_Y[i / 2], -0.09)


static func press_points(pc: Dictionary) -> Array:
	var out: Array = []
	for s in Phys.ram_slots(pc):
		out.append(Vector3(Geo.RAM_X[s], Geo.RAM_Y1 - 0.016, Z + 0.042))
		out.append(Vector3(Geo.RAM_X[s], Geo.RAM_Y0 + 0.016, Z + 0.042))
	return out


static func gpu_push(pc: Dictionary) -> Vector3:
	return Vector3(0.208 - Geo.gpu_length(Phys.part(pc, "gpu")) * 0.5, 0.25, 0.03)


static func _t(id: String, p: Vector3, n: Vector3, r: float, tools: Array, act: String, cat: String, extra := {}) -> Dictionary:
	var d := {"id": id, "p": p, "n": n.normalized(), "r": r, "tools": tools, "act": act, "cat": cat, "through": [cat], "time": 0.5,
		"on": false, "todo": false, "hint": "", "i": 0}
	d.merge(extra, true)
	return d


static func list(pc: Dictionary) -> Array:
	var out: Array = []
	if pc.is_empty():
		return out
	if Phys.has(pc, "case"):
		out.append(_t("button", BUTTON, Vector3.UP, 44, HAND, "tap", "case", {"n": Vector3(-0.1, 0.8, 0.55).normalized()}))
		_panels(pc, out)
	if Phys.has(pc, "psu"):
		_rear(pc, out)
	if Phys.panel_on(pc):
		return out
	if Phys.has(pc, "case") and not Phys.has(pc, "mb"):
		var st := Phys.standoffs(pc)
		for i in 8:
			out.append(_t("st%d" % i, standoff_at(i), Vector3.BACK, 30, ANY, "tap", "case", {"on": (st >> i) & 1 == 1, "i": i}))
	if Phys.has(pc, "case") and not Phys.has(pc, "gpu"):
		var cov := Phys.covers(pc)
		for i in 2:
			out.append(_t("cov%d" % i, Vector3(0.208, Geo.COVER_Y[i], 0.022), Vector3(-0.75, 0.1, 0.65), 34, DRIVER, "hold", "case",
				{"on": (cov >> i) & 1 == 0, "i": i, "through": ["case", "mb"]}))
	if Phys.has(pc, "mb"):
		_board(pc, out)
	if Phys.has(pc, "cool"):
		var cs := Phys.bits(pc, "cool", "scr", 15)
		var stock: bool = str(Phys.part(pc, "cool").get("kind", "")) == "stock"
		var at := cooler_screws()
		for i in 4:
			var is_in := (cs >> i) & 1 == 1
			out.append(_t("cs%d" % i, at[i], Vector3(0, 0.15, 1), 34, ANY if stock else DRIVER, "hold", "cool", {"on": is_in, "todo": not is_in, "i": i,
				"through": ["cool", "mb"], "hint": "FL_COOL_PINS" if stock else "FL_COOL_SCREWS", "time": 0.55}))
	if Phys.has(pc, "ram") and not Phys.ram_seated(pc):
		var pts := press_points(pc)
		var pr := Phys.ram_press(pc)
		for i in pts.size():
			if (pr >> i) & 1 == 0:
				out.append(_t("ramp%d" % i, pts[i], Vector3(0, 0, 1), 36, HAND, "hold", "ram", {"todo": true, "i": i, "hint": "FL_RAM_PRESS", "time": 0.5}))
	if Phys.has(pc, "gpu"):
		if not Phys.on(pc, "gpu", "seat", true):
			out.append(_t("gpup", gpu_push(pc), Vector3(0, 0.4, 1), 70, HAND, "hold", "gpu", {"todo": true, "hint": "FL_GPU_PRESS", "time": 0.6}))
		else:
			var scr := Phys.on(pc, "gpu", "screw", true)
			out.append(_t("gpus", Vector3(0.205, 0.2705, 0.012), Vector3(-0.3, 1, 0.5), 38, DRIVER, "hold", "gpu", {"on": scr, "todo": not scr,
				"hint": "FL_GPU_SCREW", "through": ["gpu", "case"], "time": 0.7}))
	_plug_things(pc, out)
	if Phys.plugged(pc, "atx") and Phys.plugged(pc, "eps"):
		var rt := Phys.bits(pc, "sys", "rt", 7 if float(Phys.flag(pc, "sys", "cables", 0.0)) >= 0.55 else 0)
		for i in 3:
			if (rt >> i) & 1 == 0:
				out.append(_t("rt%d" % i, ROUTES[i], Vector3.BACK, 46, HAND, "pull", "case", {"i": i, "through": Data.CATS}))
	return out


static func _panels(pc: Dictionary, out: Array) -> void:
	var th := Phys.thumbs(pc)
	if Phys.panel_on(pc):
		for i in 2:
			out.append(_t("thumb%d" % i, thumbs()[i], Vector3(1, 0, 0.75), 46, ANY, "hold", "case", {"on": (th >> i) & 1 == 1, "todo": (th >> i) & 1 == 0,
				"i": i, "through": ["case", "psu", "mb"], "hint": "FL_CASE_THUMBS_IN"}))
		if th == 0:
			out.append(_t("panel", Vector3(0, 0.24, 0.115), Vector3.BACK, 190, HAND, "pull", "case", {"through": Data.CATS}))
	else:
		out.append(_t("pane", PANE_AT, Vector3(0.5, 0.2, 1), 90, HAND, "tap", "case", {"through": Data.CATS}))
	var bt := Phys.bits(pc, "case", "bth", 3)
	if Phys.on(pc, "case", "back", true):
		for i in 2:
			out.append(_t("bthumb%d" % i, back_thumbs()[i], Vector3(1, 0, -0.75), 46, ANY, "hold", "case", {"on": (bt >> i) & 1 == 1, "i": i,
				"through": ["case", "psu", "mb"]}))
		if bt == 0:
			out.append(_t("bpanel", Vector3(0, 0.24, BACK_Z), Vector3.FORWARD, 190, HAND, "pull", "case", {"through": Data.CATS}))
	else:
		out.append(_t("bpane", BPANE_AT, Vector3(0.3, 0.2, -1), 90, HAND, "tap", "case", {"through": Data.CATS}))
		if Phys.has(pc, "psu") and Phys.has(pc, "mb"):
			var ties := Phys.bits(pc, "sys", "tie", 0)
			for i in 4:
				out.append(_t("tie%d" % i, TIES[i], Vector3.FORWARD, 48, ["ties"], "tap", "case", {"on": (ties >> i) & 1 == 1, "i": i}))


static func _rear(pc: Dictionary, out: Array) -> void:
	out.append(_t("switch", SWITCH, Vector3.RIGHT, 32, ANY, "tap", "psu", {"on": Phys.on(pc, "psu", "sw", true), "through": ["psu", "case"]}))
	var cord := Phys.on(pc, "psu", "cord", true)
	out.append(_t("cord", CORD_IN if cord else CORD_OUT, Vector3(1, 0.3, 0) if cord else Vector3.UP, 40 if cord else 70, HAND, "tap", "psu", {"on": cord,
		"through": ["psu", "case"]}))
	var scr := Phys.bits(pc, "psu", "scr", 15)
	var at := psu_screws()
	for i in 4:
		var is_in := (scr >> i) & 1 == 1
		out.append(_t("ps%d" % i, at[i], Vector3.RIGHT, 32, DRIVER, "hold", "psu", {"on": is_in, "todo": not is_in, "i": i, "through": ["psu", "case"],
			"hint": "FL_PSU_SCREWS"}))


static func _board(pc: Dictionary, out: Array) -> void:
	var mb := Phys.part(pc, "mb")
	var over := ["mb", "case"]
	var scr := Phys.bits(pc, "mb", "scr", 63)
	var holes := mb_holes(Phys.matx(pc))
	for i in 6:
		var is_in := (scr >> i) & 1 == 1
		out.append(_t("mbs%d" % i, holes[i], Vector3.BACK, 30, DRIVER, "hold", "mb", {"on": is_in, "todo": not is_in, "i": i, "through": over,
			"hint": "FL_MB_SCREWS", "time": 0.6}))
	if not Phys.has(pc, "cool"):
		var open := Phys.on(pc, "mb", "lever")
		var tip := Geo.LEVER_PIVOT + (Vector3(0.006, -0.016, 0.048) if open else Vector3(0.006, 0.046, 0.004))
		var waits: bool = Phys.has(pc, "cpu") and open
		out.append(_t("lever", tip, Vector3.BACK, 40, HAND, "flip", "mb", {"on": open, "todo": waits, "through": over, "hint": "FL_CPU_LOCK"}))
		if not Phys.is_pga(mb) and open:
			var up := Phys.on(pc, "mb", "plate")
			out.append(_t("plate", Geo.PLATE_PIVOT + (Vector3(0, 0.0, 0.05) if up else Vector3(0, -0.056, 0.006)), Vector3.BACK, 40, HAND, "flip", "mb",
				{"on": up, "todo": waits and up, "through": over, "hint": "FL_CPU_CLOSE"}))
	if Phys.has(pc, "cpu") and not Phys.has(pc, "cool"):
		out.append(_t("lid", Vector3(S.x, S.y, Geo.cpu_z0(Phys.part(pc, "cpu")) + 0.004), Vector3.BACK, 62, ["paste", "wipes"], "rub", "cpu"))
	var rl := Phys.bits(pc, "mb", "rl", 0)
	var used: Array = Phys.ram_slots(pc) if Phys.has(pc, "ram") else []
	for i in 4:
		for e in 2:
			var bit := i * 2 + e
			if i in used and (Phys.ram_press(pc) >> (used.find(i) * 2 + e)) & 1 == 0:
				continue        # the end of a loose stick is there: press it, the latch follows
			var y: float = Geo.RAM_Y1 + 0.006 if e == 0 else Geo.RAM_Y0 - 0.006
			out.append(_t("latch%d" % bit, Vector3(Geo.RAM_X[i], y, Z + 0.012), Vector3.BACK, 24, HAND, "flip", "mb", {"on": (rl >> bit) & 1 == 1, "i": bit,
				"through": ["mb", "case", "ram"]}))
	out.append(_t("pl", Geo.PCIE_LATCH + Vector3(-0.004, -0.006, 0.008), Vector3(-0.2, -0.1, 1), 34, HAND, "flip", "mb", {"on": Phys.on(pc, "mb", "pl"),
		"through": ["mb", "gpu", "case"]}))
	if bool(mb.get("m2", false)):
		var sink := Phys.on(pc, "mb", "sink", true)
		out.append(_t("sink", Geo.M2 + Vector3(-0.036, 0, 0.011), Vector3.BACK, 34, DRIVER, "hold", "mb", {"on": sink, "todo": not sink and Phys.has(pc, "sto"),
			"through": over, "hint": "FL_M2_SINK_SCREW"}))
		if Phys.has(pc, "sto") and Phys.is_nvme(pc) and not sink:
			var ms := Phys.on(pc, "sto", "scr", true)
			out.append(_t("m2s", Geo.M2 + Vector3(-0.039, 0.004, 0.004), Vector3.BACK, 34, DRIVER, "hold", "sto", {"on": ms, "todo": not ms, "through": ["mb", "case", "sto"],
				"hint": "FL_M2_SCREW"}))


# ---------------------------------------------------------------- plugs

static func sata_at(pc: Dictionary) -> Vector3:
	return Vector3(Geo.DRIVE.x + (0.075 if str(Phys.part(pc, "sto").get("kind", "")) == "hdd" else 0.052), 0.032, 0.0)


static func front_at(pc: Dictionary) -> Vector3:
	return Vector3(Geo.FRONT.x, 0.212 if Phys.matx(pc) else Geo.FRONT.y, Z + 0.008)


## Where a plug can go: [{id, type, p, n}].
static func sockets(pc: Dictionary) -> Array:
	var out: Array = []
	if Phys.has(pc, "mb"):
		out.append({"id": "atx", "type": "atx", "p": Geo.ATX + Vector3(0, 0, 0.012), "n": Vector3.BACK})
		out.append({"id": "eps", "type": "eps", "p": Geo.EPS + Vector3(0, 0, 0.012), "n": Vector3.BACK})
		out.append({"id": "fan", "type": "fan", "p": Geo.FAN_CPU + Vector3(0, 0, 0.004), "n": Vector3(0, 0.3, 1).normalized()})
		out.append({"id": "fsys", "type": "fan", "p": Geo.FAN_SYS + Vector3(0, 0, 0.004), "n": Vector3(0, 0.3, 1).normalized()})
		out.append({"id": "front", "type": "front", "p": front_at(pc), "n": Vector3.BACK})
	if Phys.needs_power(pc):
		out.append({"id": "gpu", "type": gpu_plug(pc), "p": Geo.gpu_power_at(Phys.part(pc, "gpu")) + Vector3(0, 0.008, 0), "n": Vector3(0, 0.8, 0.6)})
	if Phys.has(pc, "sto") and not Phys.is_nvme(pc):
		var at := sata_at(pc)
		out.append({"id": "sata_d", "type": "sata_d", "p": at + Vector3(0.004, 0, 0.014), "n": Vector3(0.6, 0.3, 0.74)})
		out.append({"id": "sata_p", "type": "sata_p", "p": at + Vector3(0.004, 0, -0.016), "n": Vector3(0.6, 0.5, 0.62)})
	return out


static func gpu_plug(pc: Dictionary) -> String:
	return "12v" if Phys.has(pc, "gpu") and Geo.is_12v(str(pc.parts.gpu.id), Phys.part(pc, "gpu")) else "pcie"


## Cables whose end hangs loose: [{id, type, p}]. A plug that is in but not clicked sits near its socket.
static func loose(pc: Dictionary) -> Array:
	var out: Array = []
	var add := func(id: String, type: String) -> void:
		if not Phys.plugged(pc, id) and not Phys.half(pc).has(id):
			out.append({"id": id, "type": type, "p": HANG[id]})
	if Phys.has(pc, "psu"):
		add.call("atx", "atx")
		add.call("eps", "eps")
		if not Phys.plugged(pc, "gpu"):
			add.call("gpu", gpu_plug(pc))
		if not (Phys.has(pc, "sto") and Phys.plugged(pc, "sata_p") and not Phys.is_nvme(pc)):
			out.append({"id": "sata_p", "type": "sata_p", "p": HANG.sata_p})
			if Phys.half(pc).has("sata_p"):
				out.pop_back()
	if Phys.has(pc, "mb") and Phys.has(pc, "sto") and not Phys.is_nvme(pc):
		add.call("sata_d", "sata_d")
	if Phys.has(pc, "cool") and Phys.has(pc, "mb") and not Phys.on(pc, "cool", "fsys"):
		add.call("fan", "fan")
	if Phys.has(pc, "case") and Phys.has(pc, "mb"):
		add.call("front", "front")
	return out


static func socket(pc: Dictionary, id: String) -> Dictionary:
	for s in sockets(pc):
		if s.id == id:
			return s
	return {}


static func _plug_things(pc: Dictionary, out: Array) -> void:
	for s in sockets(pc):
		var id := str(s.id)
		var thru := ["mb", "gpu", "sto", "case", "psu"] if id in ["gpu", "sata_d", "sata_p"] else ["mb", "case", "cool"]
		if id == "fsys":
			if Phys.on(pc, "cool", "fsys"):
				out.append(_t("un_fsys", s.p, s.n, 30, HAND, "pull", "cool", {"through": thru, "plug": "fsys"}))
		elif Phys.half(pc).has(id):
			out.append(_t("in_" + id, s.p, s.n, 48, HAND, "hold", "mb", {"todo": true, "through": thru, "plug": id, "time": 0.45, "hint": "FL_PUSH_12V" if s.type == "12v" else "FL_PUSH"}))
		elif Phys.plugged(pc, id):
			out.append(_t("un_" + id, s.p, s.n, 34, HAND, "pull", "mb", {"through": thru, "plug": id}))


## Where the wires of a cable come from.
static func source(pc: Dictionary, id: String) -> Vector3:
	match id:
		"atx":
			return Vector3(0.056, 0.055, -0.03)
		"eps":
			return Vector3(0.056, 0.075, -0.01)
		"gpu":
			return Vector3(0.056, 0.085, 0.035)
		"sata_p":
			return Vector3(0.056, 0.035, 0.02)
		"sata_d":
			return Geo.SATA + Vector3(0.002, 0, 0.006)
		"front":
			return Vector3(-0.208, 0.4, -0.05)
	match str(Phys.part(pc, "cool").get("kind", "")):
		"stock":
			return Vector3(0.085, 0.405, -0.022)
		"aio":
			return Vector3(0.08, 0.402, -0.045)
	return Vector3(0.062, 0.42, -0.012)


## One cable from its source to `end`, with its plug (used for hanging ends, half-seated plugs and dragging).
static func draw_cable(parent: Node3D, pc: Dictionary, id: String, type: String, end: Vector3, front := Vector3.BACK) -> void:
	var a := source(pc, id)
	var thick: float = {"atx": 0.0075, "eps": 0.0052, "gpu": 0.0055, "sata_p": 0.0042, "sata_d": 0.0032, "fan": 0.0017, "front": 0.0026}.get(id, 0.004)
	var col := Color("c2372f") if id == "sata_d" else Color("1c1e23")
	var back := end + front * 0.02
	var mid := (a + back) * 0.5 + Vector3(0, -minf(0.03, a.distance_to(end) * 0.2), 0.03)
	Geo.tube(parent, [a, mid, back, end], thick, Geo.mat(col, 0.65), 6, 7)
	var h := Node3D.new()
	h.position = end
	h.basis = Basis.looking_at(-front, Vector3.UP if absf(front.y) < 0.9 else Vector3.RIGHT)
	parent.add_child(h)
	plug_mesh(h, type)


## A plug at the origin, its wires leaving along +Z, its contacts toward -Z.
static func plug_mesh(h: Node3D, type: String) -> void:
	var body := Geo.mat(Color("15171b"), 0.5)
	var tab := Geo.mat(Color("343941"), 0.5)
	var dark := Geo.mat(Color("050607"), 0.9)
	var size: Vector3 = {"atx": Vector3(0.013, 0.055, 0.013), "eps": Vector3(0.024, 0.012, 0.013), "pcie": Vector3(0.023, 0.012, 0.013),
		"12v": Vector3(0.021, 0.009, 0.014), "sata_p": Vector3(0.007, 0.01, 0.026), "sata_d": Vector3(0.007, 0.009, 0.014),
		"fan": Vector3(0.011, 0.005, 0.009), "front": Vector3(0.016, 0.008, 0.012)}.get(type, Vector3(0.012, 0.012, 0.012))
	if type == "sata_d":
		body = Geo.mat(Color("a5302a"), 0.5)
	Geo.box(h, size, Vector3.ZERO, body)
	match type:
		"atx":
			Geo.box(h, Vector3(0.0025, 0.014, 0.012), Vector3(0.0078, 0, 0.001), tab)
			for i in 12:
				for j in 2:
					Geo.box(h, Vector3(0.0034, 0.003, 0.0006), Vector3(-0.0028 + j * 0.0056, -0.0242 + i * 0.0044, -0.0066), dark)
		"eps", "pcie":
			Geo.box(h, Vector3(0.008, 0.0025, 0.012), Vector3(0, 0.0072, 0.001), tab)
			var gap := 0.0008 if type == "eps" else 0.0024
			var split := 0.0 if type == "eps" else -0.0056
			Geo.box(h, Vector3(gap, 0.0122, 0.0132), Vector3(split, 0, 0), dark)
			for i in 4:
				for j in 2:
					Geo.box(h, Vector3(0.0036, 0.0036, 0.0006), Vector3(-0.0084 + i * 0.0056, -0.0028 + j * 0.0056, -0.0066), dark)
			Geo.text3d(h, "CPU" if type == "eps" else "PCIe", Vector3(0.0, -0.0062, 0.0), 0.006, Color(0.9, 0.92, 0.95), Vector3(PI / 2, 0, 0))
		"12v":
			Geo.box(h, Vector3(0.006, 0.002, 0.012), Vector3(0, 0.0055, 0.001), tab)
			for i in 4:
				Geo.box(h, Vector3(0.0012, 0.0014, 0.005), Vector3(-0.0045 + i * 0.003, -0.0052, -0.004), tab)
		"front":
			for i in 4:
				Geo.box(h, Vector3(0.0034, 0.0084, 0.004), Vector3(-0.006 + i * 0.004, 0, 0.004), Geo.mat([Color("e9edf5"), Color("f0b429"), Color("22b45e"), Color("c2372f")][i], 0.5))
		"sata_p":
			Geo.box(h, Vector3(0.0015, 0.006, 0.02), Vector3(-0.0036, 0, 0), dark)


# ---------------------------------------------------------------- meshes

static func _screw(root: Node3D, id: String, p: Vector3, axis: Vector3, r: float, is_in: bool, color := Color("c9cfd8")) -> void:
	var h := Node3D.new()
	h.name = "s_" + id
	h.position = p
	root.add_child(h)
	if is_in:
		Geo.screw(h, Vector3.ZERO, axis, r, color)
	else:
		var d := Geo.cyl(h, r * 0.95, 0.0012, axis * 0.0014, "z", Geo.mat(Color("08090b"), 0.95), 12)
		d.basis = Basis.looking_at(-axis, Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT) * Basis(Vector3.RIGHT, PI / 2)


static func _thumb(root: Node3D, id: String, p: Vector3, is_in: bool) -> void:
	var h := Node3D.new()
	h.name = "s_" + id
	h.position = p
	root.add_child(h)
	if is_in:
		Geo.cyl(h, 0.0105, 0.009, Vector3(0.002, 0, 0), "x", Geo.mat(Color("cfd4dc"), 0.3, 0.85), 16)
		Geo.box(h, Vector3(0.0014, 0.0042, 0.016), Vector3(0.0068, 0, 0), Geo.mat(Color("454b55"), 0.4, 0.6))
	else:
		Geo.cyl(h, 0.0108, 0.0034, Vector3(-0.0006, 0, 0), "x", Geo.mat(Color("08090b"), 0.95), 16)


static func build(pc: Dictionary, world: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = "details"
	if pc.is_empty():
		return n
	if Phys.has(pc, "case"):
		_build_case(pc, n, world)
	var open := not Phys.panel_on(pc) or bool(Phys.part(pc, "case").get("glass", true))
	if Phys.has(pc, "mb") and open:
		var scr := Phys.bits(pc, "mb", "scr", 63)
		var holes := mb_holes(Phys.matx(pc))
		for i in 6:
			_screw(n, "mbs%d" % i, holes[i] + Vector3(0, 0, -0.001), Vector3.BACK, 0.0046, (scr >> i) & 1 == 1)
		if int(Phys.part(pc, "mb").get("year", 2020)) >= 2017:
			for i in 4:
				var at := Vector3(-0.0405, 0.402 - i * 0.0085, Z + 0.0016)
				var led := Geo.box(n, Vector3(0.0032, 0.0022, 0.0014), at, Geo.mat(Color(str(LEDS[i][1])).darkened(0.72), 0.3))
				led.name = "led_" + str(LEDS[i][0])
				led.set_meta("dbg", Color(str(LEDS[i][1])))
				Geo.text3d(n, str(LEDS[i][0]), at + Vector3(0.0092, 0, 0.0), 0.0056, Color(1, 1, 1, 0.8))
		if Phys.has(pc, "sto") and Phys.is_nvme(pc) and not Phys.on(pc, "mb", "sink", true):
			_screw(n, "m2s", Geo.M2 + Vector3(-0.039, 0, 0.0036), Vector3.BACK, 0.0032, Phys.on(pc, "sto", "scr", true))
	if Phys.has(pc, "cool") and open:
		var cs := Phys.bits(pc, "cool", "scr", 15)
		var at := cooler_screws()
		for i in 4:
			_screw(n, "cs%d" % i, at[i], Vector3.BACK, 0.0054, (cs >> i) & 1 == 1)
	if Phys.has(pc, "gpu") and open:
		_screw(n, "gpus", Vector3(0.205, 0.2705, 0.012), Vector3.UP, 0.0046, Phys.on(pc, "gpu", "screw", true))
	if Phys.has(pc, "psu"):
		var ps := Phys.bits(pc, "psu", "scr", 15)
		var at := psu_screws()
		for i in 4:
			_screw(n, "ps%d" % i, at[i], Vector3.RIGHT, 0.0044, (ps >> i) & 1 == 1)
		var sw := Node3D.new()
		sw.name = "switch"
		sw.position = SWITCH + Vector3(0.001, 0, 0)
		n.add_child(sw)
		Geo.box(sw, Vector3(0.003, 0.019, 0.013), Vector3.ZERO, Geo.mat(Color("101215"), 0.6))
		var rock := Geo.box(sw, Vector3(0.004, 0.0155, 0.0098), Vector3(0.0012, 0, 0), Geo.mat(Color("d2483c"), 0.35))
		rock.rotation.z = -0.2 if Phys.on(pc, "psu", "sw", true) else 0.2
		Geo.text3d(sw, "I", Vector3(0.0042, 0.0045, 0), 0.005, Color.WHITE, Vector3(0, PI / 2, 0))
		Geo.text3d(sw, "O", Vector3(0.0042, -0.0045, 0), 0.005, Color.WHITE, Vector3(0, PI / 2, 0))
		_cord(n, Phys.on(pc, "psu", "cord", true))
	if open:
		for c in loose(pc):
			draw_cable(n, pc, c.id, c.type, c.p, Vector3(-0.35, 0.3, -0.88).normalized() if c.id != "front" else Vector3.BACK)
		for id in Phys.half(pc):
			var s := socket(pc, str(id))
			if not s.is_empty():
				draw_cable(n, pc, str(id), str(s.type), (s.p as Vector3) + (s.n as Vector3) * 0.007, s.n)
		if Phys.has(pc, "cool") and Phys.on(pc, "cool", "fsys"):
			draw_cable(n, pc, "fan", "fan", Geo.FAN_SYS + Vector3(0, 0, 0.004))
	return n


static func _cord(n: Node3D, is_in: bool) -> void:
	var black := Geo.mat(Color("15161a"), 0.6)
	if is_in:
		Geo.box(n, Vector3(0.022, 0.021, 0.028), CORD_IN + Vector3(0.002, 0, 0), black)
		Geo.tube(n, [CORD_IN, CORD_IN + Vector3(0.05, -0.006, 0), Vector3(0.33, 0.0, 0.0), Vector3(0.42, -0.003, -0.12), Vector3(0.5, -0.003, -0.32)], 0.0055, black, 7)
	else:
		var e := CORD_OUT + Vector3(0, 0.004, 0)
		Geo.box(n, Vector3(0.028, 0.021, 0.022), e, black)
		for i in 3:
			Geo.box(n, Vector3(0.0006, 0.006, 0.0028), e + Vector3(-0.0142, 0, -0.006 + i * 0.006), Geo.mat(Color("6c727c"), 0.4, 0.8))
		Geo.tube(n, [e, e + Vector3(0.05, -0.005, 0.01), Vector3(0.47, -0.003, 0.02), Vector3(0.5, -0.003, -0.32)], 0.0055, black, 7)


static func _build_case(pc: Dictionary, n: Node3D, world: Node3D) -> void:
	var col := Geo._color_of(Phys.part(pc, "case"), Color("262a33"))
	if not Phys.has(pc, "mb"):
		var st := Phys.standoffs(pc)
		var brass := Geo.mat(Color("d9a441"), 0.3, 0.9)
		for i in 8:
			var at := standoff_at(i)
			if (st >> i) & 1 == 1:
				Geo.cyl(n, 0.0055, 0.016, at, "z", brass, 6)
				Geo.ring(n, 0.0022, 0.0042, at + Vector3(0, 0, 0.0082), "z", Geo.mat(Color("3a3f49"), 0.4, 0.6))
			else:
				Geo.cyl(n, 0.0034, 0.0014, at + Vector3(0, 0, -0.007), "z", Geo.mat(Color("07080a"), 0.95), 10)
				Geo.ring(n, 0.0034, 0.0052, at + Vector3(0, 0, -0.0072), "z", Geo.mat(Color("8c939f"), 0.4, 0.7))
	var th := Phys.thumbs(pc)
	if Phys.panel_on(pc):
		for i in 2:
			_thumb(n, "thumb%d" % i, thumbs()[i], (th >> i) & 1 == 1)
	else:
		var pane: Node3D = world.panel_pane(str(pc.parts.case.id))
		pane.name = "pane"
		var turn := Basis(Vector3.UP, 1.25) * Basis(Vector3.RIGHT, -0.1)
		pane.transform = Transform3D(turn, PANE_AT - turn * Vector3(0, 0.24, 0.113))
		n.add_child(pane)
	# the right side: a steel panel over the back of the board tray, where the cables run
	var steel := Geo.mat(col, 0.42, 0.35)
	var holder := Node3D.new()
	holder.name = "back_panel"
	n.add_child(holder)
	Geo.span(holder, Vector3(-0.2195, 0.006, -0.0015), Vector3(0.2195, 0.474, 0.0015), steel)
	Geo.span(holder, Vector3(-0.2195, 0.462, 0.0), Vector3(0.2195, 0.474, 0.012), steel)
	Geo.span(holder, Vector3(-0.2195, 0.006, 0.0), Vector3(0.2195, 0.018, 0.012), steel)
	for k in 6:
		Geo.span(holder, Vector3(-0.1 + k * 0.04, 0.2, -0.0019), Vector3(-0.085 + k * 0.04, 0.28, -0.0013), Geo.mat(col.darkened(0.35), 0.6, 0.2))
	if Phys.on(pc, "case", "back", true):
		holder.position = Vector3(0, 0, -0.1245)
		var bt := Phys.bits(pc, "case", "bth", 3)
		for i in 2:
			_thumb(n, "bthumb%d" % i, back_thumbs()[i], (bt >> i) & 1 == 1)
	else:
		var turn2 := Basis(Vector3.UP, 1.32) * Basis(Vector3.RIGHT, -0.08)
		holder.transform = Transform3D(turn2, BPANE_AT - turn2 * Vector3(0, 0.24, 0))
		_back_cables(pc, n)


## The cable channel behind the board tray.
static func _back_cables(pc: Dictionary, n: Node3D) -> void:
	var dark := Geo.mat(Color("1c1e23"), 0.65)
	for g in [Vector3(-0.062, 0.33, -0.1108), Vector3(-0.062, 0.18, -0.1108)]:
		Geo.box(n, Vector3(0.016, 0.07, 0.0014), g, Geo.mat(Color("08090b"), 0.95))
	if not Phys.has(pc, "psu") or not Phys.has(pc, "mb"):
		return
	var ties := Phys.bits(pc, "sys", "tie", 0)
	var neat := func(i: int) -> float: return 0.35 if (ties >> i) & 1 == 1 else 1.0
	if Phys.plugged(pc, "atx"):
		for k in 4:
			var o := (k - 1.5) * 0.008
			Geo.tube(n, [Vector3(0.05, 0.05, -0.114), Vector3(0.0 + o, 0.1, -0.118), Vector3(-0.06 + o * float(neat.call(1)), 0.24, -0.118), Vector3(-0.06, 0.33, -0.112)], 0.0032, dark, 5, 6)
	if Phys.plugged(pc, "eps"):
		for k in 3:
			var o := (k - 1.0) * 0.009
			Geo.tube(n, [Vector3(0.05, 0.06, -0.114), Vector3(0.0 + o * float(neat.call(3)), 0.1, -0.119), Vector3(-0.06 + o * float(neat.call(0)), 0.38, -0.119),
				Vector3(0.05, 0.42 + o * float(neat.call(2)), -0.119), Vector3(0.155, 0.455, -0.112)], 0.0028, dark, 5, 6)
	for i in 4:
		var at: Vector3 = TIES[i]
		if (ties >> i) & 1 == 1:
			Geo.box(n, Vector3(0.026, 0.0045, 0.013) if i != 2 else Vector3(0.0045, 0.026, 0.013), at + Vector3(0, 0, 0.003), Geo.mat(Color("0b0c0e"), 0.5))
			Geo.box(n, Vector3(0.006, 0.006, 0.004), at + Vector3(0.008, 0, -0.005) if i != 2 else at + Vector3(0, 0.008, -0.005), Geo.mat(Color("2a2e35"), 0.5))
		else:
			Geo.box(n, Vector3(0.03, 0.006, 0.002) if i != 2 else Vector3(0.006, 0.03, 0.002), at + Vector3(0, 0, 0.0095), Geo.mat(Color("6d757f"), 0.5, 0.6))
