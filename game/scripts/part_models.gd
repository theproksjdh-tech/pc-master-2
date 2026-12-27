class_name PartModels
## Picks the 3D model and the thumbnail for a part from its Data.parts attributes.
##
## Models are authored in CASE coordinates: add the GLB at the PC origin and the part is in place.
## Node names inside the GLBs:
##   FAN_*       rotor, origin on the hub, spins about its local +Y: fan.rotate_object_local(Vector3.UP, a)
##   PANEL       case side panel (GLASS_side is its child): hide it while the case is open
##   GLASS_*     transparent, picking should ignore it
##   SEAL        warranty sticker on GPU / PSU: hide it when inst.s == 0
##   STICK_1/2   the two RAM modules (slots A2, B2)
##   PUMP, TUBES, RAD   parts of a water cooler (only PUMP touches the CPU)
## Source scripts: models/parts/*.py (Blender), rebuild with build_parts.py.

const DIR := "res://models/parts/"
const THUMBS := "res://art/thumbs/"
const HEATSINK_SERIES := ["fury", "hyperx", "vengeance", "trident", "ripjaws", "aegis", "dominator", "ballistix",
	"viper", "t-force", "vulcan", "xpg", "spectrix", "lancer", "beast", "savage", "renegade", "flare", "delta"]


## "res://models/parts/<name>.glb" or "" when nothing fits.
static func path(id: String) -> String:
	var n := model_name(id)
	return "" if n == "" else DIR + n + ".glb"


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


static func _colour(v: String, s: String) -> String:
	var c := v.to_lower()
	if c.begins_with("#") and c.length() >= 7:
		var col := Color(c)
		var best := "black"
		var dist := 1e9
		var ref := {"black": Color("2b2f3b"), "white": Color("e9ecf3"), "red": Color("d93a33"),
			"blue": Color("2f66e0")}
		for k in ref:
			var r: Color = ref[k]
			var d := absf(col.r - r.r) + absf(col.g - r.g) + absf(col.b - r.b)
			if d < dist:
				dist = d
				best = k
		return best
	if c == "":
		c = s
	if _has(c, ["white", "snow", "silver", " ice", "arctic white"]):
		return "white"
	if _has(c, ["black", "dark", "carbon"]):
		return "black"
	if _has(c, ["red", "pink", "orange"]):
		return "red"
	if _has(c, ["blue", "cyan", "purple"]):
		return "blue"
	return "black"


static func _case(s: String, p: Dictionary) -> Array:
	var col := _colour(str(p.get("color", "")), s)
	if bool(p.get("rgb", false)):
		return ["case_rgb_" + ("white" if col == "white" else "black"), "case_black_glass"]
	var glass := "_glass" if bool(p.get("glass", false)) else ""
	return ["case_" + col + glass, "case_black" + glass, "case_black_glass"]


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
	var style := "black"
	if _has(s, ["white", " ice", "snow", "-a wifi ii white"]) or str(p.get("color", "")).to_lower() == "white":
		style = "white"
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
	var col := str(p.get("color", "")).to_lower()
	var white := col == "white" or s.contains("white")
	var black := col == "black" or _has(s, ["black", "chromax", "dark rock"])
	match kind:
		"stock":
			var amd := str(p.get("brand", "")).to_upper() == "AMD" or _has(s, ["amd", "wraith"])
			return ["cool_stock_amd" if amd else "cool_stock_intel", "cool_stock_intel"]
		"aio":
			var big := _has(s, ["360", "420"]) or (not _has(s, ["120", "240", "280"]) and int(p.get("cap", 200)) >= 300)
			var size := "360" if big else "240"
			var c := "white" if white else "black"
			return ["cool_aio%s_%s" % [size, c], "cool_aio%s_black" % size, "cool_aio240_black"]
		"dual":
			var brown := col in ["brown", "beige"] or (s.contains("noctua") and not black)
			return ["cool_dual_brown" if brown else "cool_dual_black", "cool_dual_black", "cool_tower_black"]
	var t := "white" if white else ("black" if black else "silver")
	return ["cool_tower_" + t, "cool_tower_silver", "cool_stock_intel"]


static func _ram(s: String, p: Dictionary) -> Array:
	var col := str(p.get("color", "")).to_lower()
	if col == "":
		for c in ["white", "black", "red", "blue"]:
			if s.contains(c):
				col = c
				break
	if bool(p.get("rgb", false)) or s.contains("rgb"):
		return ["ram_rgb_white" if col == "white" or col == "silver" else "ram_rgb_black", "ram_black"]
	if col == "" and not _has(s, HEATSINK_SERIES):
		return ["ram_plain", "ram_black"]
	if col == "":
		if _has(s, ["ripjaws", "aegis", "vulcan", "savage", "viper"]):
			col = "red"
		elif s.contains("hyperx"):
			col = "blue"
		elif _has(s, ["ballistix", "flare"]):
			col = "white"
		else:
			col = "black"
	return ["ram_" + col, "ram_black"]


static func _gpu(s: String, p: Dictionary) -> Array:
	var fans := int(p.get("fans", 0))
	if fans <= 0:
		var tdp := int(p.get("tdp", 120))
		fans = 1 if tdp < 90 else (2 if tdp < 230 else 3)
	fans = clampi(fans, 1, 3)
	var b := "nv"
	if s.contains("white"):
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
	else:
		modular = w >= 750 or _has(s, ["modular", " m 5", " m 6", " m 7", " m 8", " m 10", " 12 m", " 11 m", "rm5", "rm6",
			"rm7", "rm8", "rm10", "hx", "ax", "focus gx", "focus px", "straight power", "dark power", "toughpower",
			"a850gl", "a750gl"])
	var white := s.contains("white") or str(p.get("color", "")).to_lower() == "white"
	if white:
		return ["psu_modular_white_750", "psu_modular_750", "psu_basic_500"]
	var sizes := [550, 650, 750, 850, 1000] if modular else [400, 500, 600]
	var best: int = sizes[0]
	for v in sizes:
		if absi(int(v) - w) < absi(best - w):
			best = v
	if modular:
		return ["psu_modular_%d" % best, "psu_modular_750", "psu_basic_500"]
	return ["psu_basic_%d" % best, "psu_basic_500"]
