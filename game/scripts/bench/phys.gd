extends RefCounted
## The physical state of the computer on the bench: what is screwed in, latched, clicked and plugged, and what
## a person sees and hears when the power button is pressed.
##
## Everything lives in pc.flags next to the flags the core already knows. A missing key means "assembled
## properly", so computers from old saves and from clients need no conversion. Extra keys (all optional):
##   case  thumbs, bth (2 bits: thumb screws of the side / back panel), back (back panel on),
##         st (8 bits: standoffs, row * 2 + column), cov (2 bits: rear covers taken out)
##   mb    scr (6 bits), lever, plate, pl (latches open), rl (8 bits: memory latches open), sink (M.2 cover on)
##   cpu   goo (old paste on the lid), paste (fresh amount 0..1.2)
##   cool  scr (4 bits), fsys (its plug sits on SYS_FAN)
##   ram   slots [0..3], press (2 bits per stick), seat     gpu  seat
##   sto   d, p (data and power plug), scr (M.2 screw)       psu  scr (4 bits), sw (switch), cord
##   sys   half {plug id: true} (in, but not clicked), rt (3 bits), tie (4 bits)

const Geo := preload("res://scripts/world_geo.gd")


static func has(pc: Dictionary, cat: String) -> bool:
	return (pc.get("parts", {}) as Dictionary).has(cat)


static func part(pc: Dictionary, cat: String) -> Dictionary:
	if not has(pc, cat):
		return {}
	return Data.parts.get(str(pc.parts[cat].id), {})


static func flag(pc: Dictionary, cat: String, key: String, def: Variant) -> Variant:
	return ((pc.get("flags", {}) as Dictionary).get(cat, {}) as Dictionary).get(key, def)


static func on(pc: Dictionary, cat: String, key: String, def := false) -> bool:
	return bool(flag(pc, cat, key, def))


static func bits(pc: Dictionary, cat: String, key: String, def: int) -> int:
	return int(flag(pc, cat, key, def))


## Writes a flag without telling anybody (call commit() once at the end of a gesture).
static func put(pc: Dictionary, cat: String, key: String, v: Variant) -> void:
	var flags: Dictionary = pc.get("flags", {})
	if not flags.has(cat):
		return
	flags[cat][key] = v


## Announces the changes: the core refreshes the order, the panels and the 3D view redraw.
static func commit(pc: Dictionary) -> void:
	pc["tested"] = false
	for cat in ["mb", "case", "psu", "gpu", "ram", "cool", "sto", "cpu"]:
		if has(pc, cat):
			for key in (pc.flags.get(cat, {}) as Dictionary):
				Game.set_flag(pc, cat, key, pc.flags[cat][key])
				return
	Game.pcs_changed.emit()


static func guide() -> bool:
	if Game.has_method("guide"):
		return bool(Game.call("guide"))
	return Game.started and int(Game.stats.get("delivered", 0)) == 0


static func skill(id: String) -> bool:
	return bool(Game.call("has_skill", id)) if Game.has_method("has_skill") else true


## Called when a computer lands on the bench: fixes the mains cord (a client brings it without one, only the
## guided first order finds it plugged in).
static func arrive(pc: Dictionary) -> void:
	if has(pc, "psu") and not (pc.flags.psu as Dictionary).has("cord"):
		pc.flags.psu["cord"] = guide()


static func is_nvme(pc: Dictionary) -> bool:
	return str(part(pc, "sto").get("kind", "")) == "nvme"


static func is_pga(p: Dictionary) -> bool:
	return str(p.get("socket", "")) in Data.PGA_SOCKETS


static func matx(pc: Dictionary) -> bool:
	return str(part(pc, "mb").get("form", "ATX")) == "mATX"


## Standoff bits a board needs: rows 0, 1, 3 for ATX and 0, 1, 2 for mATX, both columns.
static func standoffs_for(is_matx: bool) -> int:
	var out := 0
	for row in ([0, 1, 2] if is_matx else [0, 1, 3]):
		out |= 3 << (int(row) * 2)
	return out


static func standoffs(pc: Dictionary) -> int:
	return bits(pc, "case", "st", standoffs_for(matx(pc)) if has(pc, "mb") else 0)


static func panel_on(pc: Dictionary) -> bool:
	return has(pc, "case") and on(pc, "case", "panel")


static func thumbs(pc: Dictionary) -> int:
	return bits(pc, "case", "thumbs", 3 if panel_on(pc) else 0)


static func covers(pc: Dictionary) -> int:
	return bits(pc, "case", "cov", 3 if has(pc, "gpu") else 0)


static func ram_slots(pc: Dictionary) -> Array:
	var got: Array = flag(pc, "ram", "slots", [])
	if not got.is_empty():
		return got.map(func(x): return int(x))
	if int(part(pc, "ram").get("sticks", 2)) < 2:
		return [1]
	return [1, 3] if on(pc, "ram", "dual", true) else [0, 1]


static func ram_press(pc: Dictionary) -> int:
	return bits(pc, "ram", "press", (1 << (ram_slots(pc).size() * 2)) - 1)


static func ram_seated(pc: Dictionary) -> bool:
	return ram_press(pc) == (1 << (ram_slots(pc).size() * 2)) - 1


static func needs_power(pc: Dictionary) -> bool:
	return has(pc, "gpu") and Geo.needs_power(part(pc, "gpu"))


static func half(pc: Dictionary) -> Dictionary:
	return flag(pc, "sys", "half", {})


## Is the plug clicked in? ids: atx, eps, gpu, sata_d, sata_p, fan, front.
static func plugged(pc: Dictionary, id: String) -> bool:
	match id:
		"atx", "eps":
			return has(pc, "psu") and has(pc, "mb") and on(pc, "psu", id)
		"gpu":
			return has(pc, "psu") and needs_power(pc) and on(pc, "gpu", "power")
		"sata_d":
			return has(pc, "sto") and on(pc, "sto", "d", on(pc, "sto", "cable"))
		"sata_p":
			return has(pc, "sto") and has(pc, "psu") and on(pc, "sto", "p", on(pc, "sto", "cable"))
		"fan":
			return has(pc, "cool") and has(pc, "mb") and on(pc, "cool", "fan")
		"front":
			return has(pc, "mb") and has(pc, "case") and on(pc, "sys", "front")
	return false


static func set_plug(pc: Dictionary, id: String, v: bool) -> void:
	var h: Dictionary = half(pc).duplicate()
	h.erase(id)
	put(pc, "sys", "half", h)
	match id:
		"atx", "eps":
			put(pc, "psu", id, v)
		"gpu":
			put(pc, "gpu", "power", v)
		"sata_d", "sata_p":
			var d := plugged(pc, "sata_d")
			var p := plugged(pc, "sata_p")
			if id == "sata_d":
				d = v
			else:
				p = v
			put(pc, "sto", "d", d)
			put(pc, "sto", "p", p)
			put(pc, "sto", "cable", d and p)
		"fan":
			put(pc, "cool", "fan", v)
			put(pc, "cool", "fsys", false)
		"front":
			put(pc, "sys", "front", v)


## Any cable of the power supply still plugged into something.
static func psu_cabled(pc: Dictionary) -> bool:
	return plugged(pc, "atx") or plugged(pc, "eps") or plugged(pc, "gpu") or (has(pc, "sto") and not is_nvme(pc) and plugged(pc, "sata_p"))


## Can the part be lifted out right now? "" or what holds it (an id for the wobble, never shown to the player).
static func held_by(pc: Dictionary, cat: String) -> String:
	match cat:
		"case":
			if (pc.parts as Dictionary).size() > 1:
				return "parts"
		"mb":
			for c in ["cpu", "cool", "ram", "gpu"]:
				if has(pc, c):
					return "parts"
			if has(pc, "sto") and is_nvme(pc):
				return "parts"
			if bits(pc, "mb", "scr", 63) != 0:
				return "screws"
			if plugged(pc, "atx") or plugged(pc, "eps") or plugged(pc, "front"):
				return "cable"
		"cpu":
			if has(pc, "cool"):
				return "cooler"
			if not on(pc, "mb", "lever"):
				return "lever"
			if not is_pga(part(pc, "cpu")) and not on(pc, "mb", "plate"):
				return "lever"
		"cool":
			if bits(pc, "cool", "scr", 15) != 0:
				return "screws"
			if plugged(pc, "fan") or on(pc, "cool", "fsys"):
				return "cable"
		"ram":
			var open := bits(pc, "mb", "rl", 0)
			for s in ram_slots(pc):
				if (open >> (int(s) * 2)) & 3 != 3:
					return "latch"
		"gpu":
			if on(pc, "gpu", "screw", true):
				return "screws"
			if plugged(pc, "gpu"):
				return "cable"
			if on(pc, "gpu", "seat", true) and not on(pc, "mb", "pl"):
				return "latch"
		"sto":
			if is_nvme(pc):
				if on(pc, "mb", "sink", true) and bool(part(pc, "mb").get("m2", false)):
					return "cover"
				if on(pc, "sto", "scr", true):
					return "screws"
			elif plugged(pc, "sata_d") or plugged(pc, "sata_p"):
				return "cable"
		"psu":
			if bits(pc, "psu", "scr", 15) != 0:
				return "screws"
			if psu_cabled(pc) or on(pc, "psu", "cord", true):
				return "cable"
	return ""


## Flags of a part that has just been set down in its place and is held by nothing yet.
static func loose_flags(pc: Dictionary, inst: Dictionary) -> Dictionary:
	var p: Dictionary = Data.parts.get(str(inst.id), {})
	match str(p.get("cat", "")):
		"case":
			return {"panel": true, "thumbs": 3, "back": true, "bth": 3, "st": 0, "cov": 0}
		"mb":
			return {"screws": false, "scr": 0, "lever": false, "plate": false, "pl": false, "rl": 0, "sink": true}
		"cpu":
			return {"ok": false, "goo": false, "paste": 0.0}
		"cool":
			return {"fan": false, "scr": 0, "order": true, "paste": true, "film": film_on(inst), "fsys": false}
		"ram":
			return {"press": 0, "dual": int(p.get("sticks", 2)) >= 2}
		"gpu":
			return {"seat": false, "screw": false, "power": not Geo.needs_power(p)}
		"sto":
			if str(p.get("kind", "")) == "nvme":
				return {"cable": true, "scr": false}
			return {"cable": false, "d": false, "p": false}
		"psu":
			return {"atx": false, "eps": false, "fan_down": true, "scr": 0, "sw": guide(), "cord": false}
	return {}


## New aftermarket coolers come with a film on the base. The player peels it off while holding the cooler.
static func film_on(inst: Dictionary) -> bool:
	if str(Data.parts[inst.id].get("kind", "")) == "stock" or guide():
		return false
	return int(inst.get("c", 100)) >= 99 and not bool(inst.get("peeled", false))


## How good the contact will be with this much paste (0..1.2) on a clean or dirty lid.
static func paste_quality(amount: float, goo: bool) -> float:
	var q := 0.95
	if amount < 0.35:
		q = amount / 0.35 * 0.95
	elif amount > 0.85:
		q = 0.7
	return q * (0.6 if goo else 1.0)


## The computer as electricity sees it: parts without contact are not there.
static func contact_view(pc: Dictionary) -> Dictionary:
	var s := pc.duplicate()
	s["parts"] = (pc.parts as Dictionary).duplicate()
	s["flags"] = (pc.flags as Dictionary).duplicate(true)
	if has(pc, "ram") and not ram_seated(pc):
		s.parts.erase("ram")
	if has(pc, "gpu") and not on(pc, "gpu", "seat", true):
		s.parts.erase("gpu")
	if has(pc, "sto") and is_nvme(pc) and not on(pc, "sto", "scr", true):
		s.parts.erase("sto")
	return s


static func _none() -> Dictionary:
	return {"fans": "none", "beeps": "", "led": "", "screen": "none", "smell": "", "smoke": "", "dies_after": 0.0, "ok": false}


## Presses the button. Returns what a person notices:
## {fans "none"|"twitch"|"spin", beeps "short long", led "CPU"|"DRAM"|"VGA"|"BOOT"|"", screen (see monitor.gd),
##  smell, smoke (part category or ""), dies_after seconds (0 = keeps running), ok}
static func power(pc: Dictionary) -> Dictionary:
	if not has(pc, "psu") or not on(pc, "psu", "cord", true) or not on(pc, "psu", "sw", true):
		return _none()
	if has(pc, "mb") and has(pc, "case") and plugged(pc, "atx") and plugged(pc, "front") \
			and standoffs(pc) != standoffs_for(matx(pc)):
		# the back of the board touches the tray: the supply trips at once, and sooner or later something burns
		var r := _none()
		r.fans = "twitch"
		if randf() < 0.2:
			Game.set_fault(pc.parts.mb, "burnt")
			r.smoke = "mb"
			r.smell = "burnt"
		return r
	var view := contact_view(pc)
	var res: Dictionary = {}
	if Game.has_method("power_on"):
		var got: Variant = Game.call("power_on", view)
		if got is Dictionary:
			res = _normal(got)
	if res.is_empty():
		res = _derive(pc, view)
	if str(res.fans) == "spin" and has(pc, "cpu") and float(res.dies_after) <= 0.0:
		if not has(pc, "cool") or bits(pc, "cool", "scr", 15) == 0:
			res.dies_after = 5.0        # no pressure on the lid: the processor overheats and shuts down
	return res


## The core may answer with booleans, numbers or words: bring them to the form described above.
static func _normal(r: Dictionary) -> Dictionary:
	var o := _none()
	var fans: Variant = r.get("fans", "none")
	var word := str(fans).to_lower()
	if fans is bool or fans is int or fans is float:
		o.fans = "spin" if float(fans) > 0.0 else "none"
	elif word.contains("twitch") or word.contains("jerk"):
		o.fans = "twitch"
	elif not word in ["", "none", "off", "no", "still"]:
		o.fans = "spin"
	var beeps: Variant = r.get("beeps", "")
	if beeps is Array:
		o.beeps = " ".join((beeps as Array).map(func(x): return str(x)))
	elif beeps is int or beeps is float:
		o.beeps = " ".join(range(int(beeps)).map(func(_x): return "long"))
	else:
		o.beeps = str(beeps)
	o.led = str(r.get("led", ""))
	var s := str(r.get("screen", "none")).to_lower()
	o.screen = "none"
	for pair in [["no_boot", "no_disk"], ["pcie", "pcie"], ["popup", "desktop"], ["desk", "desktop"], ["artifact", "artifacts"], ["blue", "blue"], ["bsod", "blue"], ["cmos", "cmos"], ["fan", "fan_error"],
			["disk", "no_disk"], ["no_os", "no_disk"], ["nosignal", "none"], ["no_signal", "none"], ["slow", "slow"], ["boot", "desktop"],
			["bios", "bios"], ["post", "bios"], ["loop", "bios"], ["login", "desktop"], ["os", "desktop"], ["ok", "desktop"]]:
		if s.contains(pair[0]):
			o.screen = pair[1]
			break
	var smell: Variant = r.get("smell", "")
	o.smell = ("burnt" if smell else "") if smell is bool else str(smell)
	var smoke: Variant = r.get("smoke", "")
	o.smoke = ("psu" if smoke else "") if smoke is bool else str(smoke)
	if o.smell in ["none", "false"]:
		o.smell = ""
	if o.smoke in ["none", "false"]:
		o.smoke = ""
	elif o.smoke != "" and not o.smoke in Data.CATS:
		o.smoke = "psu"
	var dies: Variant = r.get("dies_after", 0.0)
	o.dies_after = maxf(0.0, float(dies)) if dies is int or dies is float else 0.0
	o["sound"] = str(r.get("sound", ""))
	o.ok = o.screen in ["desktop", "slow", "artifacts"]
	return o


static func _derive(pc: Dictionary, view: Dictionary) -> Dictionary:
	var o := _none()
	var surge: String = Game.power_surge(pc)
	if surge != "":
		o.smoke = surge
		o.smell = "burnt"
	var r: Dictionary = Game.post_check(view)
	o.led = str(r.get("led", ""))
	var reason := str(r.get("reason", ""))
	match str(r.get("boot", "")):
		"nopower":
			o.led = ""
			if reason == "POST_PSU_DEAD" and str(pc.parts.psu.get("f", "")) == "psu_short":
				o.fans = "twitch"
			return o
		"nopost":
			o.fans = "spin"
			return o
		"beeps":
			o.fans = "spin"
			o.beeps = "long long long"
			return o
		"noimage":
			o.fans = "spin"
			o.beeps = "long short short"
			return o
	o.fans = "spin"
	o.beeps = "short"
	o.screen = "desktop"
	if r.get("cmos_err", false):
		o.screen = "cmos"
	elif r.get("fan_error", false):
		o.screen = "fan_error"
	elif r.get("no_boot", false):
		o.screen = "no_disk"
	elif r.get("slow", false):
		o.screen = "slow"
	var calc: Dictionary = Game.bench_calc(view)
	if calc.get("artifacts", false):
		o.screen = "artifacts"
	if calc.get("reboot", false):
		o.dies_after = 11.0
	o.ok = o.screen in ["desktop", "slow", "artifacts"]
	return o


## What the multimeter shows at a spot: a number of volts (it may jump around by `noise`).
static func measure(pc: Dictionary, spot: String, running: bool) -> Dictionary:
	if spot == "battery":
		var old: bool = str((pc.get("parts", {}) as Dictionary).get("mb", {}).get("f", "")) == "mb_battery"
		return {"v": 1.42 if old else 3.06, "noise": 0.01}
	var alive := has(pc, "psu") and on(pc, "psu", "cord", true) and on(pc, "psu", "sw", true)
	if not alive:
		return {"v": 0.0, "noise": 0.0}
	var f := str(pc.parts.psu.get("f", ""))
	var dead: bool = f in ["psu_fuse", "psu_short", "psu_dead", "burnt"]
	if dead:
		return {"v": 0.0, "noise": 0.02}
	if not running:
		return {"v": 5.07 if spot == "atx" else 0.0, "noise": 0.01}   # standby voltage only
	if f == "psu_caps":
		return {"v": 11.1, "noise": 0.7}
	return {"v": 12.08, "noise": 0.03}
