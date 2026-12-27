extends Node
## Lab stub of the game's Game autoload: just enough state and the part/fault API used by features.

signal inventory_changed
signal pcs_changed
signal market_changed
signal changed
signal notify(text: String, kind: String)

const METHOD_COST := {"caps": 8, "smd": 5, "conn": 12, "fan": 12, "battery": 3, "gpu_service": 9, "psu_service": 2}

var settings := {"lang": "ru", "sound": true, "vibro": true}
var money := 2000
var xp := 0
var level := 6
var tools := {"microscope": true, "solder": true, "hotair": true, "programmer": true, "multimeter": true, "compressor": true}
var inventory: Array = []
var chips := {}
var stats := {}
var today := {"spent": 0, "income": 0}
var paused := 0
var minutes := 0
var rng := RandomNumberGenerator.new()
var _uid := 100


func _ready() -> void:
	rng.randomize()


func uid() -> int:
	_uid += 1
	return _uid


func make_inst(id: String, cond := 100, dirt := 0.0, broken := false) -> Dictionary:
	var inst := {"u": uid(), "id": id, "c": cond, "d": dirt, "b": false, "k": false, "f": ""}
	var cat: String = Data.parts[id].cat
	if cat in ["gpu", "psu"]:
		inst["s"] = 1
	if broken:
		set_fault(inst, pick_fault(id))
	return inst


func pick_fault(id: String, only_dead := false) -> String:
	var p: Dictionary = Data.parts[id]
	var pool := []
	var tot := 0.0
	for f in Data.FAULTS:
		var fd: Dictionary = Data.FAULTS[f]
		if fd.cat != p.cat or int(fd.w) <= 0:
			continue
		if only_dead and fd.fix != "replace":
			continue
		if f == "cpu_pins" and not p.socket in Data.PGA_SOCKETS:
			continue
		if f == "mb_pins" and p.socket in Data.PGA_SOCKETS:
			continue
		if f == "cool_pump" and p.kind != "aio":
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


func set_fault(inst: Dictionary, f: String) -> void:
	inst["f"] = f
	inst.b = f != ""


func fault_of(inst: Dictionary) -> String:
	return inst.get("f", "")


func fault_fix(inst: Dictionary) -> String:
	var f := fault_of(inst)
	return "" if f == "" else str(Data.FAULTS[f].fix)


func can_repair(inst: Dictionary) -> bool:
	var fx := fault_fix(inst)
	return fx != "" and fx != "replace"


func add_time(m: float) -> void:
	minutes += int(m)


func add_xp(n: int) -> void:
	xp += n


func bump(stat: String, n := 1) -> void:
	stats[stat] = int(stats.get(stat, 0)) + n


func repair_part(inst: Dictionary, ok: bool, opened := true) -> void:
	var f := fault_of(inst)
	if f == "":
		return
	var fd: Dictionary = Data.FAULTS[f]
	if ok:
		set_fault(inst, "")
		inst.k = true
		inst.c = maxi(35, int(inst.c) - rng.randi_range(2, 8))
		if opened and int(inst.get("s", -1)) == 1:
			inst.s = 0
		money = maxi(0, money - int(fd.get("cost", 0)))
		add_xp(10 + int(fd.labor) / 10)
		bump("repairs")
		notify.emit(tr("REPAIRED").format({"item": Data.short_name(inst.id)}), "good")
	else:
		inst.c = int(inst.c) - 20
		if int(inst.c) <= 5:
			set_fault(inst, "burnt")
	add_time(25)
	inventory_changed.emit()
	pcs_changed.emit()


func method_fixes(inst: Dictionary, m: String) -> bool:
	var f := fault_of(inst)
	return f != "" and (str(Data.FAULTS[f].fix) == m or m in Data.FIX_ALT.get(f, []))


func apply_repair(inst: Dictionary, m: String, ok: bool) -> String:
	var f := fault_of(inst)
	var service: bool = m in ["gpu_service", "psu_service"]
	var dud := take_chip(inst.id) if m == "chip" else false
	if m == "chip" and dud and ok and method_fixes(inst, m):
		return "dud"
	if service and ok:
		inst.d = 0.0
		inst["fresh"] = true
		if int(inst.get("s", -1)) == 1:
			inst.s = 0
	if method_fixes(inst, m):
		repair_part(inst, ok)
		return "fixed" if ok else "failed"
	money = maxi(0, money - int(METHOD_COST.get(m, 0)))
	add_time(25)
	if f != "":
		return "no_help"
	return "serviced" if service else "nothing"


func scope_found(inst: Dictionary, signs: Array) -> void:
	inst["seen"] = true
	for sg in signs:
		if sg == "prev_solder":
			inst["rep_seen"] = true
		elif sg != "dust" and fault_of(inst) != "" and Data.FAULT_SIGN.get(fault_of(inst), "") == sg:
			inst.k = true
	bump("scopes")


func chip_count(id: String) -> int:
	return (chips.get(id, []) as Array).size()


func take_chip(id: String) -> bool:
	var a: Array = chips.get(id, [])
	if a.is_empty():
		return false
	var dud: bool = a.pop_front()
	if a.is_empty():
		chips.erase(id)
	return dud
