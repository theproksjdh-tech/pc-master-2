class_name PartModels
## Picks the 3D model and the thumbnail for a part from its Data.parts attributes.
##
## Models are authored in CASE coordinates (the layout of world_geo.gd): add one at the PC origin and the
## part is in place. After instancing, call apply_state(node, cat, id, flags) so it shows the bench state
## (side panel open/closed, RAM channel, PSU fan up/down); a GLB cannot carry that.
## Node names (direct children; world_geo.gd uses the same names):
##   case  wall_top, wall_front, cover0, cover1, filter, panel (GLASS_side inside), FAN_f1, FAN_f2, FAN_r
##   mb    lever, plate (not AM4), latch_t0..3, latch_b0..3, pcie_latch, m2sink (not on old green boards)
##   ram   STICK_1, STICK_2 (only STICK_1 for one-stick kits)    cool  FAN_1.., PUMP, TUBES, RAD
##   gpu   FAN_1..3, SEAL                                        psu   FAN_1, SEAL
## FAN_* are rotors with the origin on the hub, spinning about their local +Y. GLASS_* is transparent.
## SEAL is the warranty sticker. Source: models/parts/*.py (Blender), rebuild with build_parts.py.

const DIR := "res://models/parts/"
const THUMBS := "res://art/thumbs/"
const HEATSINK_SERIES := ["fury", "hyperx", "vengeance", "trident", "ripjaws", "aegis", "dominator", "ballistix",
	"viper", "t-force", "vulcan", "xpg", "spectrix", "lancer", "beast", "savage", "renegade", "flare", "delta"]
const PSU_CENTRE := Vector3(0.135, 0.057, -0.0025)


## A scene ("res://models/parts/<name>.tscn" or .glb) for this part, or "" when nothing fits.
static func path(id: String) -> String:
	var n := model_name(id)
	if n == "":
		return ""
	var scene := DIR + n + ".tscn"
	return scene if ResourceLoader.exists(scene) else DIR + n + ".glb"


## "res://art/thumbs/<name>.png" or "".
static func thumb(id: String) -> String:
	var n := model_name(id)
	if n == "":
		return ""
	var p := THUMBS + n + ".png"
	return p if ResourceLoader.exists(p) else ""


static func model_name(id: String) -> String:
	var p: Dictionary = Data.parts.get(id, {})
	return name_for(id, p)


## Puts the bench flags of this part onto a freshly made node: flags.panel (case side panel closed),
## flags.dual (RAM in A2+B2, else A1+A2), flags.fan_down (PSU fan down). Safe to call again.
static func apply_state(node: Node3D, cat: String, _id: String, flags: Dictionary) -> void:
	if node == null:
		return
	match cat:
		"case":
			var panel := node.get_node_or_null("panel") as Node3D
			if panel:
				panel.visible = bool(flags.get("panel", false))
		"ram":
			var two := node.get_node_or_null("STICK_2") as Node3D
			if two:
				var dual := bool(flags.get("dual", true))
				(node.get_node("STICK_1") as Node3D).position.x = 0.0 if dual else 0.01
				two.position.x = 0.0 if dual else 0.02
		"psu":
			var up := not bool(flags.get("fan_down", true))
			if up != bool(node.get_meta("fan_up", false)):
				var turn := Transform3D(Basis(), PSU_CENTRE) * Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO) \
					* Transform3D(Basis(), -PSU_CENTRE)
				for c in node.get_children():
					if c is Node3D:
						(c as Node3D).transform = turn * (c as Node3D).transform
				node.set_meta("fan_up", up)


## Same choice from a plain part dictionary (cat, brand, socket, kind, ...).
static func name_for(id: String, p: Dictionary) -> String:
	var s := id.to_lower()
	match str(p.get("cat", "")):
		"case":
			return _first(_case(s, p))
		"mb":
			return _first(_mb(s, p))
		"cpu":
			return _first(_cpu(s, p))
		"cool":
			return _first(_cool(s, p))
		"ram":
			return _first(_ram(s, p))
		"gpu":
			return _first(_gpu(s, p))
		"sto":
			return _first(_sto(s, p))
		"psu":
			return _first(_psu(s, p))
	return ""


static func _first(names: Array) -> String:
	for n in names:
		if ResourceLoader.exists(DIR + str(n) + ".glb"):
			return str(n)
	return ""


static func _has(s: String, words: Array) -> bool:
	for w in words:
		if s.contains(str(w)):
			return true
	return false


## A colour word for "#rrggbb" (or a word as is): black, white, silver, red, orange, brown, green, blue, ...
static func _hue(v: String) -> String:
	var c := v.strip_edges().to_lower()
	if not c.begins_with("#"):
		return c
	var col := Color.from_string(c, Color(0, 0, 0))
	var h := col.h * 360.0
	if col.s < 0.22 or col.v < 0.2:
		if col.v >= 0.84:
			return "white"
		return "silver" if col.v > 0.45 else "black"
	if h >= 70.0 and h < 170.0:
		return "green"
	if h >= 170.0 and h < 270.0:
		return "blue"
	if h >= 15.0 and h < 70.0:
		return "brown" if col.v < 0.8 else "beige"
	return "red"


static func _case(s: String, p: Dictionary) -> Array:
	var raw := str(p.get("color", "")).to_lower()
	var col := "black"
	if raw.begins_with("#"):
		var c := Color.from_string(raw, Color(0, 0, 0))
		var best := 1e9
		var ref := {"black": "#2b2f3b", "white": "#e9ecf3", "red": "#d93a33", "blue": "#2f66e0", "beige": "#d9cfae"}
		for k in ref:
			var r := Color(str(ref[k]))
			var d := absf(c.r - r.r) + absf(c.g - r.g) + absf(c.b - r.b)
			if d < best:
				best = d
				col = k
	else:
		for k in ["white", "beige", "red", "blue"]:
			if raw == k or s.contains(k):
				col = k
				break
	if bool(p.get("rgb", false)):
		return ["case_rgb_" + ("white" if col == "white" else "black"), "case_black_glass"]
	var glass := "_glass" if bool(p.get("glass", false)) else ""
	return ["case_" + col + glass, "case_" + col, "case_black" + glass, "case_black_glass"]


static func _family(socket: String) -> String:
	var k := socket.to_upper()
	if k == "AM5":
		return "am5"
	if k.begins_with("AM") or k.begins_with("FM"):
		return "am4"
	return "lga"


static func _mb(s: String, p: Dictionary) -> Array:
	var fam := _family(str(p.get("socket", "")))
	var form := str(p.get("form", "ATX")).to_lower()
	var small := form.contains("m") or form.contains("itx") or form.contains("micro")
	var f := "matx" if small else "atx"
	var hue := _hue(str(p.get("color", "")))
	var style := "black"
	if _has(s, ["white", " ice", "snow"]) or hue == "white":
		style = "white"
	elif hue == "blue":
		style = "blue"
	elif str(p.get("ram", "")) == "DDR3" or int(p.get("year", 2020)) <= 2014:
		style = "green"
	elif _has(s, ["asus prime", "asrock", "intel "]):
		style = "blue"
	return ["mb_%s_%s_%s" % [fam, f, style], "mb_%s_%s_black" % [fam, f], "mb_%s_atx_black" % fam,
		"mb_lga_atx_black"]


static func _cpu(s: String, p: Dictionary) -> Array:
	var socket := str(p.get("socket", "")).to_upper()
	var amd := str(p.get("brand", "")).to_upper() == "AMD" or s.begins_with("amd") or socket.begins_with("AM")
	if amd:
		var tier := ""
		for t in ["9", "7", "5", "3"]:
			if s.contains("ryzen " + t):
				tier = "r" + t
				break
		if socket == "AM5":
			return ["cpu_am5_" + (tier if tier != "" else "r5"), "cpu_am5_r5", "cpu_am5_r7"]
		if socket == "AM3+" or socket == "AM3":
			return ["cpu_amd_fx", "cpu_am4_athlon"]
		if tier == "":
			return ["cpu_am4_athlon", "cpu_am4_r5"]
		return ["cpu_am4_" + tier, "cpu_am4_r5"]
	var n := "i5"
	if s.contains("xeon"):
		n = "xeon"
	elif s.contains("ultra"):
		n = "ultra"
	elif s.contains("celeron"):
		n = "celeron"
	elif s.contains("pentium"):
		n = "pentium"
	elif _has(s, ["core 2", "core2"]):
		n = "core2"
	else:
		for t in ["i3", "i5", "i7", "i9"]:
			if _has(s, [" " + t + "-", " " + t + " ", "core " + t]):
				n = t
				break
	return ["cpu_intel_" + n, "cpu_intel_i5"]


static func _cool(s: String, p: Dictionary) -> Array:
	var kind := str(p.get("kind", "tower"))
	var hue := _hue(str(p.get("color", "")))
	var white := hue == "white" or s.contains("white")
	var black := hue == "black" or _has(s, ["black", "chromax", "dark rock"])
	match kind:
		"stock":
			var amd := str(p.get("brand", "")).to_upper() == "AMD" or _has(s, ["amd", "wraith"])
			return ["cool_stock_amd" if amd else "cool_stock_intel", "cool_stock_intel"]
		"aio":
			var rad := int(p.get("rad", 0))
			var big := rad >= 360 or _has(s, ["360", "420"]) or (rad == 0 and not _has(s, ["120", "240", "280"])
				and int(p.get("cap", 200)) >= 300)
			var size := "360" if big else "240"
			var c := "white" if white else "black"
			return ["cool_aio%s_%s" % [size, c], "cool_aio%s_black" % size, "cool_aio240_black"]
		"dual":
			if not black and (hue == "brown" or hue == "beige" or s.contains("noctua")):
				return ["cool_dual_brown", "cool_dual_black"]
			return ["cool_dual_silver" if (hue == "silver" or white) else "cool_dual_black", "cool_dual_black",
				"cool_tower_black"]
	var t := "silver"
	if black:
		t = "black"
	elif white:
		t = "white"
	elif hue == "blue":
		t = "blue"
	return ["cool_tower_" + t, "cool_tower_silver", "cool_stock_intel"]


static func _ram(s: String, p: Dictionary) -> Array:
	var col := _hue(str(p.get("color", "")))
	if col == "":
		for c in ["white", "black", "red", "blue"]:
			if s.contains(c):
				col = c
				break
	var one := "_x1" if int(p.get("sticks", 2)) == 1 else ""
	var base := ""
	if bool(p.get("rgb", false)) or s.contains("rgb"):
		base = "ram_rgb_white" if col == "white" or col == "silver" else "ram_rgb_black"
	elif col == "green" or (col == "" and not _has(s, HEATSINK_SERIES)):
		base = "ram_plain"
	else:
		if col == "":
			if _has(s, ["ripjaws", "aegis", "vulcan", "savage", "viper"]):
				col = "red"
			elif s.contains("hyperx"):
				col = "blue"
			elif _has(s, ["ballistix", "flare"]):
				col = "white"
		if col == "silver":
			col = "white"
		base = "ram_" + (col if col in ["black", "red", "blue", "white"] else "black")
	return [base + one, "ram_black" + one, base, "ram_black"]


static func _gpu(s: String, p: Dictionary) -> Array:
	var fans := int(p.get("fans", 0))
	if fans <= 0:
		var tdp := int(p.get("tdp", 120))
		fans = 1 if tdp < 90 else (2 if tdp < 230 else 3)
	fans = clampi(fans, 1, 3)
	var b := "nv"
	if s.contains("white") or _hue(str(p.get("color", ""))) == "white":
		b = "white"
	elif _has(s, [" arc ", "intel"]):
		b = "intel"
	elif _has(s, ["radeon", " rx ", " r9 ", " r7 ", " hd "]) or str(p.get("brand", "")).to_upper() == "AMD":
		b = "amd"
	elif _has(s, ["gtx", " gt "]):
		b = "gtx"
	return ["gpu_%d_%s" % [fans, b], "gpu_2_%s" % b, "gpu_%d_nv" % fans, "gpu_2_nv"]


static func _sto(s: String, p: Dictionary) -> Array:
	match str(p.get("kind", "ssd")):
		"hdd":
			var c := "blue"
			if _has(s, ["seagate", "barracuda", "ironwolf"]):
				c = "green"
			elif _has(s, ["red", "nas"]):
				c = "red"
			elif _has(s, ["black", "toshiba", "hitachi"]):
				c = "black"
			return ["sto_hdd_" + c, "sto_hdd_blue"]
		"nvme":
			var n := "basic"
			if _has(s, [" pro", "heatsink", "990", "980 pro", "sn850", "t700", "t500"]) or int(p.get("gb", 0)) >= 2000:
				n = "sink"
			elif _has(s, ["samsung", "black", "kc3000"]):
				n = "black"
			return ["sto_nvme_" + n, "sto_nvme_basic", "sto_ssd_black"]
	var c := "black"
	if _has(s, ["kingston", "a400", "goodram"]):
		c = "red"
	elif _has(s, ["crucial", "apacer", "transcend", "silicon power"]):
		c = "silver"
	elif _has(s, ["wd ", "western", "sandisk", "adata"]):
		c = "blue"
	return ["sto_ssd_" + c, "sto_ssd_black"]


static func _psu(s: String, p: Dictionary) -> Array:
	var w := int(p.get("watt", 500))
	var modular := false
	if p.has("modular"):
		modular = bool(p.modular)
	elif p.has("grade"):
		modular = int(p.grade) >= 3
	else:
		modular = w >= 750 or _has(s, ["modular", "rm5", "rm6", "rm7", "rm8", "rm10", "focus gx", "focus px",
			" 12 m", " 11 m"])
	if s.contains("white") or str(p.get("color", "")).to_lower() == "white":
		return ["psu_modular_white_750", "psu_modular_750", "psu_basic_500"]
	var sizes := [550, 650, 750, 850, 1000] if modular else [400, 450, 500, 550, 600, 650]
	var best: int = sizes[0]
	for v in sizes:
		if absi(int(v) - w) < absi(best - w):
			best = v
	if modular:
		return ["psu_modular_%d" % best, "psu_modular_750", "psu_basic_500"]
	return ["psu_basic_%d" % best, "psu_basic_500"]
