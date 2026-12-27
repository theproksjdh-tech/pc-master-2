extends Control
## A detailed top-down drawing of a part's board (GPU, PSU, motherboard, RAM, CPU, fan, drive),
## used by the microscope and the service minigames. Everything lives in "board space"
## (600 x 840 units) and is drawn through `xf`; `zoom` says how magnified the view is, so fine
## details (solder joints, cracked balls, flux) only appear under the lens.

const W := 600.0
const H := 840.0

## How magnified a sign must be to be noticed.
const ZMIN := {"cap_swollen": 1.0, "board_burnt": 1.0, "conn_melted": 1.0, "fan_hair": 1.0, "dust": 1.0, "dry_paste": 1.0,
	"mosfet_burnt": 1.6, "die_crack": 2.0, "fuse_blown": 2.0, "pins_bent": 2.0, "contacts_oxid": 2.0, "battery_old": 2.0,
	"substrate_burn": 2.0, "chip_crack": 2.6, "prev_solder": 2.6, "vram_balls": 3.2}

var cat := "gpu"
var kind := ""          # part kind (hdd/ssd/aio/...) or socket style for CPUs ("pga"/"lga")
var xf := Transform2D.IDENTITY
var zoom := 1.0
var els: Array = []     # components: {t, pos, size, ...}
var defects: Array = [] # {sign, pos, r, fault, found}
var traces: Array = []  # PackedVector2Array polylines
var show_fan := true
var gpu := {}           # service state: pads (Array of "old"/"none"/"new"/"film"), paste, old_paste, residue
var pcb_col := Color(0.08, 0.09, 0.11)
var silk := Color(0.92, 0.92, 0.88, 0.75)
var _rng := RandomNumberGenerator.new()


## Lays out the board for a part. sign: the visible trace of its fault (Data.FAULT_SIGN), prev: it was soldered before.
func setup(cat_: String, kind_: String, seed_: int, sign := "", fault := "", prev := false) -> void:
	cat = cat_
	kind = kind_
	_rng.seed = seed_
	els.clear()
	defects.clear()
	traces.clear()
	match cat:
		"gpu": _lay_gpu()
		"psu": _lay_psu()
		"mb": _lay_mb()
		"ram": _lay_ram()
		"cpu": _lay_cpu()
		"cool": _lay_cool()
		_: _lay_sto()
	_make_traces()
	if sign != "":
		_place_sign(sign, fault)
	if prev:
		_place_sign("prev_solder", "")
	# harmless things that also catch the eye
	for k in _rng.randi_range(1, 2):
		var e: Dictionary = els[_rng.randi() % els.size()]
		_add_defect("dust", e.pos + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20)), 26.0, "")


func copy_from(o) -> void:
	cat = o.cat
	kind = o.kind
	els = o.els
	defects = o.defects
	traces = o.traces
	pcb_col = o.pcb_col
	silk = o.silk
	gpu = o.gpu
	show_fan = o.show_fan


func _add(t: String, pos: Vector2, size: Vector2, extra := {}) -> Dictionary:
	var e := {"t": t, "pos": pos, "size": size, "bad": ""}
	e.merge(extra)
	els.append(e)
	return e


func _add_defect(sign: String, pos: Vector2, r: float, fault: String) -> void:
	defects.append({"sign": sign, "pos": pos, "r": r, "fault": fault, "found": false, "zmin": float(ZMIN.get(sign, 2.0))})


func _of(t: String) -> Array:
	return els.filter(func(e): return e.t == t)


func _pick(t: String) -> Dictionary:
	var a := _of(t)
	return a[_rng.randi() % a.size()] if not a.is_empty() else {}


## Marks the component that shows the fault and records where to look.
func _place_sign(sign: String, fault: String) -> void:
	var e := {}
	match sign:
		"cap_swollen":
			e = _pick("cap")
		"mosfet_burnt":
			e = _pick("mosfet")
		"fuse_blown":
			e = _pick("fuse")
		"fan_hair":
			e = _pick("fan")
		"dry_paste", "die_crack":
			e = _pick("die")
		"vram_balls":
			e = _pick("vram")
		"conn_melted":
			e = _pick("power")
		"contacts_oxid":
			e = _pick("fingers")
		"chip_crack":
			e = _pick("chip")
		"pins_bent":
			e = _pick("pins")
		"battery_old":
			e = _pick("battery")
		"substrate_burn":
			e = _pick("pads")
		"board_burnt":
			e = _pick("mosfet")
			if e.is_empty():
				e = _pick("chip")
		"prev_solder":
			var pool := els.filter(func(x): return x.t in ["cap", "mosfet", "chip", "vram", "power", "choke"] and x.bad == "")
			e = pool[_rng.randi() % pool.size()] if not pool.is_empty() else {}
	if e.is_empty():
		e = els[_rng.randi() % els.size()]
	var p: Vector2 = e.pos
	if sign == "pins_bent":
		# a few pins somewhere in the grid
		var g: Dictionary = e
		var bent := []
		var c := Vector2i(_rng.randi_range(3, int(g.n) - 4), _rng.randi_range(3, int(g.n) - 4))
		for k in 4:
			bent.append(c + Vector2i(k % 2, k / 2))
		g["bent"] = bent
		p = _pin_pos(g, c.x, c.y) + Vector2(4, 4)
	if sign == "board_burnt":
		e["burnt"] = true
	elif sign == "prev_solder":
		e["prev"] = true
	else:
		e.bad = sign
	_add_defect(sign, p, maxf(30.0, minf(e.size.x, e.size.y) * 0.6), fault)


# ---------------------------------------------------------------- layouts

func _lay_gpu() -> void:
	pcb_col = Color(0.07, 0.075, 0.09)
	_add("pcb", Vector2(305, 320), Vector2(530, 600))
	_add("fingers", Vector2(32, 330), Vector2(22, 330), {"vertical": true, "n": 40})
	for k in 4:
		_add("port", Vector2(130 + k * 90, 26), Vector2(70, 26), {"hdmi": k == 1})
	_add("power", Vector2(470, 600), Vector2(96, 40), {"pins": 8})
	_add("die", Vector2(270, 300), Vector2(110, 110), {"sub": 176.0, "label": ["GA104", "AD104", "NAVI 22", "TU106"][_rng.randi() % 4]})
	var vram := [Vector2(190, 140), Vector2(350, 140), Vector2(190, 462), Vector2(350, 462), Vector2(110, 250), Vector2(110, 352), Vector2(430, 250), Vector2(430, 352)]
	for k in vram.size():
		var rot: bool = k >= 4
		_add("vram", vram[k], Vector2(52, 64) if rot else Vector2(64, 52), {"label": "D8BZC", "idx": k})
	for k in 7:
		_add("mosfet", Vector2(486, 130 + k * 62), Vector2(26, 30))
		_add("choke", Vector2(530, 130 + k * 62), Vector2(42, 42))
	for k in 5:
		_add("cap", Vector2(486, 560 - k * 0 + 0) + Vector2(-60 - k * 34, 0), Vector2(26, 26), {"solid": true, "col": Color(0.16, 0.14, 0.2)})
	_add("chip", Vector2(130, 560), Vector2(40, 28), {"label": "25Q", "soic": true})
	_add("hdr", Vector2(130, 84), Vector2(34, 18))
	for k in 4:
		_add("hole", Vector2(270, 300) + Vector2(-1 if k % 2 == 0 else 1, -1 if k < 2 else 1) * 128.0, Vector2(22, 22))
	_smd_cloud(Vector2(270, 300), 100, 60)
	_smd_cloud(Vector2(470, 330), 40, 20)
	if show_fan:
		_add("fan", Vector2(300, 738), Vector2(186, 186), {"blades": 9, "col": Color(0.12, 0.12, 0.13)})


func _lay_psu() -> void:
	pcb_col = Color(0.55, 0.45, 0.26)
	silk = Color(0.15, 0.12, 0.08, 0.7)
	_add("pcb", Vector2(300, 320), Vector2(540, 600))
	_add("inlet", Vector2(80, 70), Vector2(80, 56))
	_add("fuse", Vector2(200, 72), Vector2(78, 22))
	_add("xcap", Vector2(300, 74), Vector2(66, 30))
	_add("toroid", Vector2(420, 82), Vector2(70, 70))
	_add("heatsink", Vector2(96, 330), Vector2(30, 300))
	_add("bridge", Vector2(140, 190), Vector2(64, 24))
	for k in 3:
		_add("mosfet", Vector2(132, 260 + k * 80), Vector2(26, 32))
	_add("cap", Vector2(230, 300), Vector2(140, 140), {"col": Color(0.1, 0.1, 0.12), "label": "400V"})
	_add("xfmr", Vector2(375, 300), Vector2(110, 100))
	_add("heatsink", Vector2(500, 330), Vector2(30, 300))
	for k in 3:
		_add("mosfet", Vector2(466, 260 + k * 80), Vector2(26, 32), {"diode": true})
	for k in 6:
		_add("cap", Vector2(330 + (k % 3) * 70, 470 + (k / 3) * 66), Vector2(44, 44), {"col": [Color(0.12, 0.2, 0.5), Color(0.1, 0.1, 0.12)][k % 2]})
	_add("chip", Vector2(250, 470), Vector2(44, 30), {"label": "PFC6800", "soic": true})
	_add("choke", Vector2(250, 560), Vector2(52, 52))
	_add("wires", Vector2(300, 640), Vector2(300, 40))
	_smd_cloud(Vector2(240, 520), 60, 18)
	if show_fan:
		_add("fan", Vector2(300, 760), Vector2(150, 150), {"blades": 7, "col": Color(0.1, 0.1, 0.11)})


func _lay_mb() -> void:
	pcb_col = Color(0.08, 0.08, 0.09)
	_add("pcb", Vector2(300, 420), Vector2(560, 800))
	_add("pins", Vector2(230, 230), Vector2(180, 180), {"n": 18, "pga": kind == "pga"})
	for k in 5:
		_add("choke", Vector2(64, 130 + k * 52), Vector2(40, 40))
		_add("mosfet", Vector2(108, 130 + k * 52), Vector2(24, 28))
	for k in 4:
		_add("choke", Vector2(160 + k * 52, 66), Vector2(40, 40))
	for k in 5:
		_add("cap", Vector2(40 + k * 34, 400), Vector2(24, 24), {"solid": true, "col": Color(0.2, 0.18, 0.26)})
	for k in 4:
		_add("dimm", Vector2(410 + k * 34, 250), Vector2(20, 330))
	_add("atx", Vector2(560, 250), Vector2(28, 110))
	_add("heatsink2", Vector2(440, 620), Vector2(110, 110))
	_add("slot", Vector2(220, 480), Vector2(330, 18))
	_add("slot", Vector2(220, 680), Vector2(330, 18))
	_add("m2", Vector2(220, 570), Vector2(250, 26))
	_add("battery", Vector2(110, 770), Vector2(70, 70))
	_add("chip", Vector2(260, 770), Vector2(40, 30), {"label": "25Q", "soic": true})
	for k in 4:
		_add("sata", Vector2(560, 520 + k * 34), Vector2(26, 24))
	_smd_cloud(Vector2(150, 330), 70, 30)


func _lay_ram() -> void:
	pcb_col = Color(0.06, 0.25, 0.14) if _rng.randf() < 0.5 else Color(0.07, 0.07, 0.08)
	_add("pcb", Vector2(330, 420), Vector2(240, 800))
	_add("fingers", Vector2(222, 420), Vector2(24, 740), {"vertical": true, "n": 60})
	for k in 8:
		_add("chip", Vector2(350, 78 + k * 92), Vector2(64, 78), {"label": "K4A8G", "bga": true})
	_add("chip", Vector2(410, 790), Vector2(26, 20), {"label": "SPD", "soic": true})
	_smd_cloud(Vector2(300, 420), 30, 40, 360)


func _lay_cpu() -> void:
	pcb_col = Color(0.1, 0.32, 0.18)
	_add("pcb", Vector2(300, 380), Vector2(500, 500))
	if kind == "pga":
		_add("pins", Vector2(300, 380), Vector2(440, 440), {"n": 22, "pga": true, "cpu": true})
	else:
		_add("pads", Vector2(300, 380), Vector2(440, 440), {"n": 22})
	_smd_cloud(Vector2(300, 380), 50, 26)


func _lay_cool() -> void:
	pcb_col = Color(0.2, 0.2, 0.22)
	_add("fan", Vector2(300, 300), Vector2(400, 400), {"blades": 7, "col": Color(0.12, 0.12, 0.13), "frame": true})
	if kind == "aio":
		_add("pump", Vector2(300, 680), Vector2(200, 200))


func _lay_sto() -> void:
	pcb_col = Color(0.07, 0.07, 0.08) if kind != "hdd" else Color(0.1, 0.32, 0.18)
	if kind == "hdd":
		_add("pcb", Vector2(300, 420), Vector2(460, 640))
		_add("chip", Vector2(240, 300), Vector2(110, 110), {"label": "88i9441", "bga": true})
		_add("chip", Vector2(380, 470), Vector2(80, 56), {"label": "SMOOTH", "soic": true})
		_add("chip", Vector2(220, 520), Vector2(60, 40), {"label": "W25X", "soic": true})
		_add("power", Vector2(160, 720), Vector2(130, 34), {"pins": 15})
	else:
		_add("pcb", Vector2(300, 420), Vector2(180, 720))
		_add("fingers", Vector2(300, 770), Vector2(150, 24), {"vertical": false, "n": 18})
		_add("chip", Vector2(300, 640), Vector2(90, 90), {"label": "PS5018", "bga": true})
		_add("chip", Vector2(300, 420), Vector2(110, 120), {"label": "NAND", "bga": true})
		_add("chip", Vector2(300, 230), Vector2(110, 120), {"label": "NAND", "bga": true})
		_add("chip", Vector2(300, 520), Vector2(60, 50), {"label": "DRAM", "bga": true})
	_smd_cloud(Vector2(300, 420), 60, 26)


func _smd_cloud(c: Vector2, r: float, n: int, ry := -1.0) -> void:
	for k in n:
		var p := c + Vector2(_rng.randf_range(-r, r), _rng.randf_range(-(ry if ry > 0 else r), ry if ry > 0 else r))
		var free := true
		for e in els:
			if e.t in ["pcb", "smd", "fingers"]:
				continue
			if Rect2(e.pos - e.size * 0.5, e.size).grow(6).has_point(p):
				free = false
				break
		if free:
			_add("smd", p, Vector2(10, 5) if _rng.randf() < 0.5 else Vector2(5, 10), {"res": _rng.randf() < 0.5})


func _make_traces() -> void:
	var pcb: Array = _of("pcb")
	if pcb.is_empty():
		return
	var r := Rect2(pcb[0].pos - pcb[0].size * 0.5, pcb[0].size).grow(-10)
	for k in 70:
		var p := Vector2(_rng.randf_range(r.position.x, r.end.x), _rng.randf_range(r.position.y, r.end.y))
		var line := PackedVector2Array([p])
		for s in _rng.randi_range(2, 4):
			var d: Vector2 = [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1).normalized(), Vector2(-1, 1).normalized()][_rng.randi() % 4]
			if _rng.randf() < 0.5:
				d = -d
			p = p + d * _rng.randf_range(20, 90)
			p = p.clamp(r.position, r.end)
			line.append(p)
		traces.append(line)


func _pin_pos(g: Dictionary, x: int, y: int) -> Vector2:
	var n := int(g.n)
	var r := Rect2(g.pos - g.size * 0.5, g.size).grow(-18)
	return r.position + Vector2(x, y) * (r.size / float(n - 1))


# ---------------------------------------------------------------- drawing

var _sc := 1.0


func _draw() -> void:
	_sc = xf.get_scale().x
	draw_set_transform_matrix(xf)
	for e in els:
		if e.t == "pcb":
			_d_pcb(e)
	for e in els:
		match e.t:
			"pcb":
				pass
			"smd": _d_smd(e)
			"fingers": _d_fingers(e)
			"port": _d_port(e)
			"power": _d_power(e)
			"die":
				if not e.get("hide", false):
					_d_die(e)
			"vram": _d_chip(e, true)
			"chip": _d_chip(e, bool(e.get("bga", false)))
			"mosfet": _d_mosfet(e)
			"choke": _d_choke(e)
			"cap": _d_cap(e)
			"hdr": _d_hdr(e)
			"hole": _d_hole(e)
			"fan": _d_fan(e)
			"pump": _d_pump(e)
			"inlet": _d_box(e, Color(0.12, 0.12, 0.13), "AC")
			"fuse": _d_fuse(e)
			"xcap": _d_box(e, Color(0.86, 0.72, 0.18), "X2")
			"toroid": _d_toroid(e)
			"heatsink": _d_heatsink(e)
			"heatsink2": _d_heatsink2(e)
			"bridge": _d_box(e, Color(0.1, 0.1, 0.11), "GBU")
			"xfmr": _d_xfmr(e)
			"wires": _d_wires(e)
			"pins": _d_pins(e)
			"pads": _d_pads(e)
			"dimm": _d_slot(e, Color(0.16, 0.16, 0.18))
			"slot": _d_slot(e, Color(0.12, 0.12, 0.13))
			"m2": _d_slot(e, Color(0.18, 0.18, 0.2))
			"atx": _d_box(e, Color(0.1, 0.1, 0.11), "")
			"sata": _d_box(e, Color(0.1, 0.1, 0.11), "")
			"battery": _d_battery(e)
		if e.get("prev", false):
			_d_prev(e)
		if e.get("burnt", false):
			_d_soot(e.pos, maxf(e.size.x, e.size.y) * 1.3)
	_d_gpu_state()
	for d in defects:
		if d.sign == "dust" and zoom >= 0.9:
			_d_dust(d.pos)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _txt(p: Vector2, s: String, sz: float, col: Color) -> void:
	var fs := int(sz * _sc)
	if fs < 7 or s == "":
		return
	var sp := xf * p
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var w := UI.font_bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(UI.font_bold, sp + Vector2(-w * 0.5, fs * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform_matrix(xf)


func _rect(e: Dictionary) -> Rect2:
	return Rect2(e.pos - e.size * 0.5, e.size)


func _d_pcb(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(r.grow(3), pcb_col.darkened(0.4))
	draw_rect(r, pcb_col)
	var tc := pcb_col.lightened(0.18)
	tc.a = 0.55
	for t in traces:
		draw_polyline(t, tc, 2.2)
		if zoom > 1.8:
			draw_circle(t[t.size() - 1], 3.0, pcb_col.lightened(0.3))
			draw_circle(t[t.size() - 1], 1.4, Color(0.75, 0.7, 0.55))
	# mounting holes in the corners
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var p: Vector2 = c + (r.get_center() - c).normalized() * 22.0
		draw_circle(p, 9, Color(0.75, 0.68, 0.45))
		draw_circle(p, 5, Color(0.05, 0.05, 0.05))


func _d_smd(e: Dictionary) -> void:
	var r := _rect(e)
	var body := Color(0.12, 0.12, 0.12) if e.res else Color(0.62, 0.5, 0.36)
	draw_rect(r, body)
	var horiz: bool = e.size.x > e.size.y
	var cap := Vector2(2.5, e.size.y) if horiz else Vector2(e.size.x, 2.5)
	draw_rect(Rect2(r.position, cap), Color(0.82, 0.82, 0.8))
	draw_rect(Rect2(r.end - cap, cap), Color(0.82, 0.82, 0.8))


func _d_fingers(e: Dictionary) -> void:
	var r := _rect(e)
	var n := int(e.n)
	var vert: bool = e.vertical
	var bad: bool = e.bad == "contacts_oxid"
	var rr := RandomNumberGenerator.new()
	rr.seed = 77
	for k in n:
		var fr: Rect2
		if vert:
			var h := r.size.y / n
			fr = Rect2(r.position.x, r.position.y + k * h + 1.2, r.size.x, h - 2.4)
		else:
			var w := r.size.x / n
			fr = Rect2(r.position.x + k * w + 1.2, r.position.y, w - 2.4, r.size.y)
		draw_rect(fr, Color(0.86, 0.68, 0.26))
		draw_rect(Rect2(fr.position, Vector2(fr.size.x, fr.size.y * 0.35) if not vert else Vector2(fr.size.x * 0.35, fr.size.y)), Color(1, 0.88, 0.5, 0.6))
		if bad and zoom >= 2.0 and rr.randf() < 0.45:
			draw_circle(fr.get_center() + Vector2(rr.randf_range(-3, 3), rr.randf_range(-3, 3)), rr.randf_range(2.0, 4.5), Color(0.25, 0.3, 0.18, 0.85))
			draw_circle(fr.get_center() + Vector2(rr.randf_range(-3, 3), rr.randf_range(-3, 3)), 1.5, Color(0.1, 0.12, 0.08))


func _d_port(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(r.grow(3), Color(0.55, 0.56, 0.6))
	draw_rect(r, Color(0.08, 0.08, 0.09))
	draw_rect(r.grow(-6), Color(0.3, 0.3, 0.32))


func _d_power(e: Dictionary) -> void:
	var r := _rect(e)
	var melted: bool = e.bad == "conn_melted"
	draw_rect(r.grow(2), Color(0.04, 0.04, 0.04))
	draw_rect(r, Color(0.1, 0.1, 0.11) if not melted else Color(0.18, 0.12, 0.08))
	var n := int(e.pins)
	var cols := n / 2
	for k in n:
		var cw := r.size.x / cols
		var p := r.position + Vector2((k % cols + 0.5) * cw, (k / cols + 0.5) * r.size.y / 2.0)
		var hole := Rect2(p - Vector2(cw * 0.32, r.size.y * 0.18), Vector2(cw * 0.64, r.size.y * 0.36))
		draw_rect(hole, Color(0.02, 0.02, 0.02))
		var pin := Color(0.85, 0.75, 0.4)
		if melted and k % cols >= cols - 2:
			pin = Color(0.25, 0.15, 0.08)
		draw_rect(hole.grow(-2.5), pin)
	if melted:
		# the housing has sagged and browned around the hottest pins
		var c := r.position + Vector2(r.size.x * 0.8, r.size.y * 0.5)
		for k in 5:
			draw_circle(c + Vector2(k * 3 - 6, (k % 2) * 4 - 2), 18 - k * 2, Color(0.3, 0.17, 0.06, 0.45))
		if zoom >= 1.6:
			draw_polyline(PackedVector2Array([c + Vector2(-14, -16), c + Vector2(-6, -6), c + Vector2(-10, 4), c + Vector2(-2, 14)]), Color(0.05, 0.03, 0.02), 1.6)
	_txt(r.position + Vector2(r.size.x * 0.5, -10), "PCIE_PWR", 9, silk)


func _d_die(e: Dictionary) -> void:
	var sub := float(e.sub)
	var sr := Rect2(e.pos - Vector2(sub, sub) * 0.5, Vector2(sub, sub))
	draw_rect(sr, Color(0.14, 0.24, 0.16))
	draw_rect(sr.grow(-3), Color(0.18, 0.3, 0.2))
	# capacitor ring on the substrate
	for k in 28:
		var a := float(k) / 28.0
		var side := k % 4
		var t := fmod(a * 4.0, 1.0) * 0.8 + 0.1
		var p: Vector2
		match side:
			0: p = sr.position + Vector2(sr.size.x * t, 12)
			1: p = sr.position + Vector2(sr.size.x - 12, sr.size.y * t)
			2: p = sr.position + Vector2(sr.size.x * t, sr.size.y - 12)
			_: p = sr.position + Vector2(12, sr.size.y * t)
		draw_rect(Rect2(p - Vector2(4, 2), Vector2(8, 4)), Color(0.62, 0.5, 0.36))
	var r := _rect(e)
	draw_rect(r.grow(2), Color(0.1, 0.1, 0.12))
	for k in 6:
		var t2 := k / 6.0
		draw_rect(Rect2(r.position.x, r.position.y + r.size.y * t2, r.size.x, r.size.y / 6.0 + 0.5), Color(0.5, 0.52, 0.58).lerp(Color(0.3, 0.32, 0.38), t2))
	draw_line(r.position + Vector2(8, 8), r.position + Vector2(r.size.x * 0.6, 8), Color(1, 1, 1, 0.35), 3)
	_txt(r.get_center(), str(e.get("label", "")), 13, Color(0.82, 0.84, 0.9, 0.9))
	var old := float(gpu.get("old_paste", 1.0 if e.bad == "dry_paste" else 0.0))
	if old > 0.0 or e.bad == "dry_paste":
		_d_old_paste(r, maxf(old, 0.0) if not gpu.is_empty() else 1.0)
	if e.bad == "die_crack" and zoom >= 1.6:
		var c := r.get_center()
		draw_polyline(PackedVector2Array([c + Vector2(-48, -30), c + Vector2(-20, -8), c + Vector2(-6, 2), c + Vector2(18, 10), c + Vector2(46, 34)]), Color(0.06, 0.06, 0.07), 2.2)
		draw_polyline(PackedVector2Array([c + Vector2(-6, 2), c + Vector2(4, 24), c + Vector2(0, 46)]), Color(0.06, 0.06, 0.07), 1.6)
		draw_circle(c + Vector2(18, 10), 7, Color(0.15, 0.1, 0.08))


func _d_old_paste(r: Rect2, a: float) -> void:
	if a <= 0.01:
		return
	var rr := RandomNumberGenerator.new()
	rr.seed = 5
	var c := r.get_center()
	for k in 60:
		var p := c + Vector2(rr.randf_range(-1, 1), rr.randf_range(-1, 1)) * r.size * 0.5
		var col := Color(0.42, 0.43, 0.46).lerp(Color(0.6, 0.6, 0.62), rr.randf())
		col.a = a * 0.95
		draw_circle(p, rr.randf_range(6, 14), col)
	if zoom >= 1.6:
		for k in 8:
			var p0 := c + Vector2(rr.randf_range(-1, 1), rr.randf_range(-1, 1)) * r.size * 0.4
			draw_line(p0, p0 + Vector2(rr.randf_range(-14, 14), rr.randf_range(-14, 14)), Color(0.2, 0.2, 0.22, a), 1.2)


func _d_chip(e: Dictionary, bga: bool) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))
	if e.get("soic", false):
		var n := 4
		for k in n:
			var x := r.position.x + (k + 0.5) * r.size.x / n
			draw_rect(Rect2(x - 2.5, r.position.y - 6, 5, 7), Color(0.78, 0.78, 0.76))
			draw_rect(Rect2(x - 2.5, r.end.y - 1, 5, 7), Color(0.78, 0.78, 0.76))
	draw_rect(r, Color(0.09, 0.09, 0.1))
	draw_rect(r.grow(-2), Color(0.14, 0.14, 0.15))
	draw_circle(r.position + Vector2(7, 7), 2.5, Color(0.3, 0.3, 0.32))
	_txt(r.get_center(), str(e.get("label", "")), 9, Color(0.75, 0.75, 0.78, 0.85))
	if bga and zoom >= 2.4:
		# solder balls peeking out from under the edge
		var bad: bool = e.bad == "vram_balls"
		for k in 9:
			var x2 := r.position.x + (k + 0.5) * r.size.x / 9.0
			var cracked: bool = bad and k % 3 == 1
			draw_circle(Vector2(x2, r.end.y + 1.8), 2.2, Color(0.72, 0.72, 0.7) if not cracked else Color(0.45, 0.43, 0.4))
			if cracked:
				draw_line(Vector2(x2 - 2, r.end.y + 0.5), Vector2(x2 + 2, r.end.y + 3), Color(0.08, 0.08, 0.08), 0.9)
	if e.bad == "vram_balls" and zoom >= 1.4:
		# the board under a chip that has been cooking browns slightly
		draw_rect(r.grow(7), Color(0.45, 0.28, 0.1, 0.18), false, 6.0)
	if e.bad == "chip_crack" and zoom >= 2.0:
		var c := r.get_center()
		draw_polyline(PackedVector2Array([r.position + Vector2(4, r.size.y * 0.3), c + Vector2(-4, 2), c + Vector2(8, -6), Vector2(r.end.x - 3, r.position.y + 10)]), Color(0.55, 0.55, 0.58), 1.4)
		draw_colored_polygon(PackedVector2Array([r.end - Vector2(12, 0), r.end, r.end - Vector2(0, 10)]), pcb_col)
	if e.t == "vram" and not gpu.is_empty():
		_d_pad(r, int(e.idx))


func _d_pad(r: Rect2, i: int) -> void:
	var pads: Array = gpu.get("pads", [])
	if i >= pads.size():
		return
	var st: String = pads[i]
	var pr := r.grow(4)
	match st:
		"old":
			draw_rect(pr, Color(0.55, 0.5, 0.42, 0.95))
			var rr := RandomNumberGenerator.new()
			rr.seed = 40 + i
			for k in 8:
				draw_circle(pr.position + Vector2(rr.randf() * pr.size.x, rr.randf() * pr.size.y), rr.randf_range(2, 5), Color(0.38, 0.34, 0.28))
			draw_rect(pr, Color(0.3, 0.27, 0.22), false, 1.5)
		"new", "film":
			draw_rect(pr, Color(0.36, 0.55, 0.78, 0.92))
			draw_rect(Rect2(pr.position, Vector2(pr.size.x, pr.size.y * 0.3)), Color(1, 1, 1, 0.15))
			if st == "film":
				draw_rect(pr.grow(3), Color(0.75, 0.9, 1.0, 0.35))
				draw_line(pr.position + Vector2(pr.size.x - 12, -3), pr.position + Vector2(pr.size.x + 3, 12), Color(1, 1, 1, 0.7), 2)


func _d_mosfet(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(r.position.x + 3, r.position.y - 6, r.size.x - 6, 8), Color(0.7, 0.72, 0.74))
	draw_rect(r, Color(0.07, 0.07, 0.08))
	for k in 3:
		var x := r.position.x + (k + 0.5) * r.size.x / 3.0
		draw_rect(Rect2(x - 2, r.end.y, 4, 7), Color(0.78, 0.78, 0.76))
		if zoom >= 2.0:
			draw_circle(Vector2(x, r.end.y + 7), 3.4, Color(0.8, 0.8, 0.8))
	if e.bad == "mosfet_burnt" or e.get("burnt", false):
		draw_circle(r.get_center(), r.size.x * 0.32, Color(0.18, 0.16, 0.14))
		draw_circle(r.get_center(), r.size.x * 0.2, Color(0.02, 0.02, 0.02))
		_d_soot(r.get_center(), r.size.x * 1.6)


func _d_choke(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, Color(0.42, 0.43, 0.45))
	draw_rect(r.grow(-3), Color(0.52, 0.53, 0.55))
	_txt(r.get_center(), "R22", 9, Color(0.15, 0.15, 0.16))


func _d_cap(e: Dictionary) -> void:
	var c: Vector2 = e.pos
	var rad: float = e.size.x * 0.5
	var col: Color = e.get("col", Color(0.12, 0.2, 0.5))
	var swollen: bool = e.bad == "cap_swollen"
	draw_circle(c + Vector2(2, 3), rad, Color(0, 0, 0, 0.35))
	draw_circle(c, rad, col)
	if e.get("solid", false):
		draw_circle(c, rad * 0.78, Color(0.62, 0.63, 0.66))
		draw_arc(c, rad * 0.9, -0.6, 0.6, 10, Color(0.85, 0.82, 0.3), 2.0)
		return
	# minus-stripe on the sleeve
	draw_arc(c, rad * 0.9, -0.5, 0.5, 10, Color(0.8, 0.8, 0.85, 0.85), rad * 0.18)
	var top := Color(0.66, 0.67, 0.7)
	draw_circle(c, rad * 0.8, top)
	draw_circle(c - Vector2(rad * 0.2, rad * 0.25), rad * 0.4, Color(1, 1, 1, 0.12))
	var vc := Color(0.4, 0.4, 0.44)
	if swollen:
		# the vent has domed up and split; dried electrolyte crusts around it
		draw_circle(c, rad * 0.62, Color(0.76, 0.77, 0.8))
		draw_circle(c - Vector2(rad * 0.15, rad * 0.2), rad * 0.3, Color(1, 1, 1, 0.35))
		var crust := Color(0.5, 0.33, 0.14, 0.9)
		for k in 7:
			var a := k * TAU / 7.0
			draw_circle(c + Vector2(cos(a), sin(a)) * rad * 0.72, rad * 0.14, crust)
		draw_line(c - Vector2(rad * 0.5, 0), c + Vector2(rad * 0.5, 0), Color(0.25, 0.2, 0.12), 2.2)
		draw_line(c - Vector2(0, rad * 0.5), c + Vector2(0, rad * 0.5), Color(0.25, 0.2, 0.12), 2.2)
	else:
		draw_line(c - Vector2(rad * 0.55, 0), c + Vector2(rad * 0.55, 0), vc, 1.5)
		draw_line(c - Vector2(0, rad * 0.55), c + Vector2(0, rad * 0.55), vc, 1.5)
	_txt(c + Vector2(0, rad + 9), str(e.get("label", "")), 8, silk)


func _d_hdr(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(r, Color(0.93, 0.93, 0.9))
	for k in 4:
		draw_rect(Rect2(r.position + Vector2(4 + k * 7.5, 5), Vector2(4, 8)), Color(0.3, 0.3, 0.3))


func _d_hole(e: Dictionary) -> void:
	draw_circle(e.pos, 11, Color(0.78, 0.72, 0.5))
	draw_circle(e.pos, 6, Color(0.03, 0.03, 0.03))


func _d_fan(e: Dictionary) -> void:
	var c: Vector2 = e.pos
	var rad: float = e.size.x * 0.5
	var col: Color = e.get("col", Color(0.12, 0.12, 0.13))
	if e.get("frame", false):
		draw_rect(Rect2(c - Vector2(rad, rad) * 1.08, Vector2(rad, rad) * 2.16), col.darkened(0.2))
		draw_circle(c, rad, Color(0.04, 0.04, 0.05))
	else:
		draw_circle(c, rad + 8, Color(0.04, 0.04, 0.05))
	var n := int(e.blades)
	var hair: bool = e.bad == "fan_hair"
	for k in n:
		var a := k * TAU / n + 0.3
		if hair and k == 2:
			# a chunk of this blade broke off
			pass
		var pts := PackedVector2Array()
		for s in 7:
			var t := s / 6.0
			pts.append(c + Vector2(cos(a + t * 0.55), sin(a + t * 0.55)) * lerpf(rad * 0.3, rad * 0.97, t))
		for s in 7:
			var t := 1.0 - s / 6.0
			pts.append(c + Vector2(cos(a + t * 0.55 + 0.38), sin(a + t * 0.55 + 0.38)) * lerpf(rad * 0.3, rad * (0.97 if not (hair and k == 2) else 0.6), t))
		draw_colored_polygon(pts, col.lightened(0.12))
		draw_polyline(pts, col.lightened(0.25), 1.2)
	draw_circle(c, rad * 0.3, col)
	draw_circle(c, rad * 0.24, Color(0.85, 0.85, 0.82))
	_txt(c, "12V", 10, Color(0.2, 0.2, 0.2))
	if hair:
		# hair and fluff wound around the hub, the bearing is choked
		for k in 6:
			draw_arc(c, rad * (0.31 + k * 0.012), k * 0.7, k * 0.7 + 4.4, 24, Color(0.22, 0.17, 0.12, 0.85), 1.6)
		for k in 5:
			draw_circle(c + Vector2(cos(k * 1.3), sin(k * 1.3)) * rad * 0.33, 6, Color(0.6, 0.57, 0.5, 0.8))


func _d_pump(e: Dictionary) -> void:
	var c: Vector2 = e.pos
	draw_circle(c, e.size.x * 0.5, Color(0.1, 0.1, 0.11))
	draw_circle(c, e.size.x * 0.42, Color(0.2, 0.2, 0.22))
	draw_circle(c, e.size.x * 0.3, Color(0.75, 0.55, 0.35))
	draw_line(c + Vector2(-60, -90), c + Vector2(-60, -190), Color(0.08, 0.08, 0.09), 28)
	draw_line(c + Vector2(60, -90), c + Vector2(60, -190), Color(0.08, 0.08, 0.09), 28)


func _d_box(e: Dictionary, col: Color, label: String) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, col)
	draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.25)), Color(1, 1, 1, 0.1))
	_txt(r.get_center(), label, 10, Color(0.85, 0.85, 0.85) if col.v < 0.5 else Color(0.15, 0.15, 0.15))


func _d_fuse(e: Dictionary) -> void:
	var r := _rect(e)
	var blown: bool = e.bad == "fuse_blown"
	draw_rect(Rect2(r.position, Vector2(12, r.size.y)), Color(0.78, 0.78, 0.8))
	draw_rect(Rect2(r.end.x - 12, r.position.y, 12, r.size.y), Color(0.78, 0.78, 0.8))
	var glass := Rect2(r.position + Vector2(12, 2), Vector2(r.size.x - 24, r.size.y - 4))
	draw_rect(glass, Color(0.85, 0.9, 0.95, 0.5) if not blown else Color(0.35, 0.33, 0.32, 0.8))
	var y := r.get_center().y
	if blown and zoom >= 1.8:
		draw_line(Vector2(glass.position.x, y), Vector2(glass.position.x + glass.size.x * 0.35, y + 2), Color(0.75, 0.7, 0.6), 1.2)
		draw_line(Vector2(glass.end.x, y), Vector2(glass.end.x - glass.size.x * 0.3, y - 2), Color(0.75, 0.7, 0.6), 1.2)
		draw_circle(glass.get_center(), 5, Color(0.12, 0.1, 0.1, 0.8))
	elif not blown:
		draw_line(Vector2(glass.position.x, y), Vector2(glass.end.x, y), Color(0.75, 0.7, 0.6), 1.2)
	_txt(r.position + Vector2(r.size.x * 0.5, -10), "F1 T6.3A", 8, silk)


func _d_toroid(e: Dictionary) -> void:
	var c: Vector2 = e.pos
	var rad: float = e.size.x * 0.5
	draw_circle(c, rad, Color(0.2, 0.2, 0.2))
	for k in 36:
		var a := k * TAU / 36.0
		draw_line(c + Vector2(cos(a), sin(a)) * rad * 0.45, c + Vector2(cos(a), sin(a)) * rad, Color(0.78, 0.45, 0.2), 3)
	draw_circle(c, rad * 0.4, pcb_col)


func _d_heatsink(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.3))
	draw_rect(r, Color(0.68, 0.7, 0.72))
	for k in int(r.size.y / 14):
		draw_line(Vector2(r.position.x, r.position.y + 7 + k * 14), Vector2(r.end.x, r.position.y + 7 + k * 14), Color(0.5, 0.52, 0.55), 2)


func _d_heatsink2(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.3))
	draw_rect(r, Color(0.25, 0.26, 0.3))
	for k in 6:
		draw_line(Vector2(r.position.x + 8, r.position.y + 12 + k * 17), Vector2(r.end.x - 8, r.position.y + 12 + k * 17), Color(0.4, 0.42, 0.48), 4)


func _d_xfmr(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.3))
	draw_rect(r, Color(0.2, 0.2, 0.22))
	draw_rect(r.grow(-14), Color(0.9, 0.78, 0.25))
	for k in 5:
		draw_line(Vector2(r.position.x + 14, r.position.y + 24 + k * 14), Vector2(r.end.x - 14, r.position.y + 24 + k * 14), Color(0.78, 0.66, 0.2), 2)
	_txt(r.get_center(), "T1", 12, Color(0.3, 0.25, 0.1))


func _d_wires(e: Dictionary) -> void:
	var r := _rect(e)
	var cols := [Color(0.9, 0.85, 0.1), Color(0.08, 0.08, 0.08), Color(0.85, 0.1, 0.1), Color(0.08, 0.08, 0.08), Color(0.95, 0.5, 0.1), Color(0.08, 0.08, 0.08), Color(0.9, 0.85, 0.1), Color(0.1, 0.5, 0.15)]
	for k in cols.size():
		var x := r.position.x + (k + 0.5) * r.size.x / cols.size()
		draw_line(Vector2(x, r.position.y), Vector2(x + (k - 3.5) * 4, r.end.y + 40), cols[k], 9)


func _d_pins(e: Dictionary) -> void:
	var r := _rect(e)
	var pga: bool = e.get("pga", false)
	var on_cpu: bool = e.get("cpu", false)
	if on_cpu:
		draw_rect(r.grow(18), Color(0.12, 0.34, 0.2))
	else:
		draw_rect(r.grow(10), Color(0.72, 0.72, 0.7) if not pga else Color(0.92, 0.9, 0.84))
		draw_rect(r, Color(0.32, 0.3, 0.26) if not pga else Color(0.95, 0.93, 0.88))
	var n := int(e.n)
	var bent: Array = e.get("bent", [])
	var step := r.size.x / float(n - 1)
	for y in n:
		for x in n:
			var p := _pin_pos(e, x, y)
			var is_bent := bent.has(Vector2i(x, y))
			if pga and not on_cpu:
				draw_circle(p, step * 0.22, Color(0.1, 0.1, 0.1))
				continue
			if is_bent and zoom >= 1.4:
				var tip := p + Vector2(step * 0.45, step * 0.3)
				draw_line(p, tip, Color(0.95, 0.75, 0.3), step * 0.18)
				draw_circle(tip, step * 0.12, Color(1, 0.85, 0.45))
			else:
				draw_circle(p, step * 0.16, Color(0.9, 0.72, 0.3))
				if zoom >= 2.0:
					draw_circle(p - Vector2(step * 0.05, step * 0.05), step * 0.06, Color(1, 0.92, 0.6))


func _d_pads(e: Dictionary) -> void:
	var r := _rect(e)
	draw_rect(r.grow(18), Color(0.12, 0.34, 0.2))
	var n := int(e.n)
	var step := r.size.x / float(n - 1)
	for y in n:
		for x in n:
			if absf(x - n / 2.0) < 4 and absf(y - n / 2.0) < 4:
				continue
			var p := _pin_pos(e, x, y)
			draw_rect(Rect2(p - Vector2(step, step) * 0.22, Vector2(step, step) * 0.44), Color(0.9, 0.72, 0.3))
	for k in 12:
		var p2 := r.get_center() + Vector2((k % 4 - 1.5) * 18, (k / 4 - 1) * 16)
		draw_rect(Rect2(p2 - Vector2(5, 2.5), Vector2(10, 5)), Color(0.62, 0.5, 0.36))
	if e.bad == "substrate_burn":
		var c := r.position + r.size * Vector2(0.7, 0.3)
		_d_soot(c, 60)
		if zoom >= 2.0:
			draw_circle(c, 9, Color(0.05, 0.04, 0.03))


func _d_slot(e: Dictionary, col: Color) -> void:
	var r := _rect(e)
	draw_rect(r.grow(2), col.darkened(0.3))
	draw_rect(r, col)
	var vert: bool = r.size.y > r.size.x
	var inner := r.grow(-4) if not vert else Rect2(r.position.x + r.size.x * 0.35, r.position.y + 6, r.size.x * 0.3, r.size.y - 12)
	draw_rect(inner, Color(0.03, 0.03, 0.03))


func _d_battery(e: Dictionary) -> void:
	var c: Vector2 = e.pos
	var rad: float = e.size.x * 0.5
	draw_circle(c, rad + 6, Color(0.1, 0.1, 0.11))
	draw_circle(c, rad, Color(0.78, 0.79, 0.82))
	draw_circle(c - Vector2(rad * 0.25, rad * 0.3), rad * 0.4, Color(1, 1, 1, 0.25))
	_txt(c, "CR2032", 9, Color(0.25, 0.25, 0.28))
	if e.bad == "battery_old" and zoom >= 1.6:
		for k in 9:
			var a := k * TAU / 9.0 + 0.3
			draw_circle(c + Vector2(cos(a), sin(a)) * (rad + 3), 4.5, Color(0.93, 0.93, 0.88, 0.9))
		for k in 4:
			draw_circle(c + Vector2(cos(k * 1.7), sin(k * 1.7)) * rad * 0.5, 3, Color(0.4, 0.35, 0.25, 0.8))


func _d_prev(e: Dictionary) -> void:
	if zoom < 2.0:
		return
	var r := _rect(e)
	# a previous repair: amber flux residue and lumpy, shiny hand-made joints
	var c := r.get_center() + Vector2(r.size.x * 0.3, r.size.y * 0.4)
	var m := maxf(r.size.x, r.size.y)
	for k in 5:
		draw_circle(c + Vector2(cos(k * 2.1), sin(k * 1.7)) * m * 0.25, m * (0.32 - k * 0.04), Color(0.78, 0.52, 0.12, 0.2))
	for k in 3:
		var p := Vector2(r.position.x + (k + 0.5) * r.size.x / 3.0, r.end.y + 3)
		draw_circle(p, 3.4 + (k % 2) * 0.8, Color(0.86, 0.87, 0.9))
		draw_circle(p - Vector2(1, 1), 1.2, Color(1, 1, 1))


func _d_soot(c: Vector2, rad: float) -> void:
	for k in 5:
		draw_circle(c + Vector2(k * 2 - 4, -k), rad * (1.0 - k * 0.16), Color(0.05, 0.04, 0.03, 0.18))


func _d_dust(p: Vector2) -> void:
	for k in 6:
		draw_circle(p + Vector2(cos(k * 1.9), sin(k * 2.3)) * 7.0, 7 - k * 0.6, Color(0.72, 0.68, 0.6, 0.55))
	if zoom >= 1.6:
		draw_arc(p, 14, 0.5, 3.4, 12, Color(0.6, 0.56, 0.5, 0.8), 1.0)


## Service state on a GPU: residue spots and fresh paste on the die.
func _d_gpu_state() -> void:
	if gpu.is_empty():
		return
	for d in gpu.get("residue", []):
		if d.a > 0.0:
			draw_circle(d.pos, 9, Color(0.5, 0.46, 0.4, d.a * 0.9))
	var paste := float(gpu.get("paste", 0.0))
	var die := _of("die")
	if paste > 0.0 and not die.is_empty():
		var c: Vector2 = die[0].pos
		var rr := 14.0 + 40.0 * minf(paste, 1.2)
		draw_circle(c + Vector2(2, 3), rr, Color(0, 0, 0, 0.25))
		draw_circle(c, rr, Color(0.55, 0.57, 0.62))
		draw_circle(c - Vector2(rr * 0.3, rr * 0.3), rr * 0.35, Color(0.85, 0.87, 0.9, 0.6))
