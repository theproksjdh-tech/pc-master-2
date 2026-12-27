extends Node3D
## Model check: PartModels mapping + assembled PC screenshots. Args: --out=dir --shots=a,b

var out_dir := "user://shots"
var cam: Camera3D
var pc: Node3D

# realistic ids for the mapping check (attributes as core's Data will give them)
const SAMPLES := [
	["Zalman S2", {"cat": "case", "color": "black"}],
	["DeepCool CC560 White", {"cat": "case", "color": "white", "glass": true}],
	["NZXT H5 Flow", {"cat": "case", "color": "#d02020", "glass": true}],
	["Lian Li O11 Dynamic", {"cat": "case", "color": "black", "glass": true, "rgb": true}],
	["ASUS PRIME B450M-A", {"cat": "mb", "socket": "AM4", "form": "mATX", "ram": "DDR4", "year": 2018}],
	["MSI MAG X870 TOMAHAWK", {"cat": "mb", "socket": "AM5", "form": "ATX", "ram": "DDR5"}],
	["Gigabyte GA-H61M-S1", {"cat": "mb", "socket": "LGA1155", "form": "mATX", "ram": "DDR3", "year": 2012}],
	["ASUS ROG STRIX Z790-A WIFI", {"cat": "mb", "socket": "LGA1700", "form": "ATX", "ram": "DDR5"}],
	["AMD Ryzen 7 9800X3D", {"cat": "cpu", "socket": "AM5"}],
	["AMD Ryzen 5 3600", {"cat": "cpu", "socket": "AM4"}],
	["AMD FX-8350", {"cat": "cpu", "socket": "AM3+"}],
	["Intel Core i5-12400F", {"cat": "cpu", "socket": "LGA1700"}],
	["Intel Core 2 Duo E8400", {"cat": "cpu", "socket": "LGA775"}],
	["Intel Core Ultra 7 265K", {"cat": "cpu", "socket": "LGA1851"}],
	["Intel Stock Cooler", {"cat": "cool", "kind": "stock", "brand": "Intel"}],
	["AMD Wraith Stealth", {"cat": "cool", "kind": "stock", "brand": "AMD"}],
	["DeepCool GAMMAXX 400", {"cat": "cool", "kind": "tower"}],
	["Noctua NH-D15", {"cat": "cool", "kind": "dual"}],
	["Arctic Liquid Freezer III 360", {"cat": "cool", "kind": "aio", "cap": 320}],
	["DeepCool LS520 White", {"cat": "cool", "kind": "aio", "cap": 250, "color": "white"}],
	["Samsung 4GB DDR3-1600", {"cat": "ram"}],
	["Kingston FURY Beast 16GB DDR4-3200", {"cat": "ram"}],
	["G.Skill Trident Z5 RGB 32GB DDR5-6000", {"cat": "ram", "rgb": true}],
	["NVIDIA GeForce GTX 1050 Ti", {"cat": "gpu", "fans": 1, "tdp": 75}],
	["NVIDIA GeForce RTX 4060", {"cat": "gpu", "fans": 2, "tdp": 115}],
	["AMD Radeon RX 7900 XTX", {"cat": "gpu", "fans": 3, "tdp": 355}],
	["Intel Arc B580", {"cat": "gpu", "fans": 2, "tdp": 190}],
	["WD Blue 1TB", {"cat": "sto", "kind": "hdd"}],
	["Seagate BarraCuda 2TB", {"cat": "sto", "kind": "hdd"}],
	["Kingston A400 480GB", {"cat": "sto", "kind": "ssd"}],
	["Samsung 990 PRO 4TB", {"cat": "sto", "kind": "nvme", "gb": 4000}],
	["Chieftec 500W", {"cat": "psu", "watt": 500}],
	["be quiet! Pure Power 12 M 750W", {"cat": "psu", "watt": 750}],
	["Corsair RM1000x", {"cat": "psu", "watt": 1000}],
]

const BUILDS := {
	"gaming": ["case_black_glass", "mb_lga_atx_black", "cpu_intel_i5", "cool_tower_black", "ram_rgb_black",
		"gpu_3_nv", "sto_nvme_sink", "psu_modular_750"],
	"office": ["case_white", "mb_am4_matx_green", "cpu_am4_r3", "cool_stock_amd", "ram_plain", "gpu_1_gtx",
		"sto_hdd_blue", "psu_basic_500"],
	"aio": ["case_rgb_black", "mb_am5_atx_white", "cpu_am5_r7", "cool_aio240_white", "ram_rgb_white", "gpu_2_white",
		"sto_ssd_silver", "psu_modular_white_750"],
}


func _ready() -> void:
	var shots := "gaming,office,aio"
	var check := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		if a.begins_with("--shots="):
			shots = a.substr(8)
		if a == "--nocheck":
			check = false
	DirAccess.make_dir_recursive_absolute(out_dir)
	_stage()
	if check:
		_check_mapping()
	for s in shots.split(",", false):
		await _shot_build(s)
	get_tree().quit()


func _check_mapping() -> void:
	var bad := 0
	var dumped := []
	for row in SAMPLES:
		var id: String = row[0]
		var p: Dictionary = (row[1] as Dictionary).duplicate()
		p["brand"] = p.get("brand", id.split(" ")[0])
		var n := PartModels.name_for(id, p)
		var ok := n != "" and load("res://models/parts/%s.glb" % n) is PackedScene
		var th := ResourceLoader.exists("res://art/thumbs/%s.png" % n)
		if not ok:
			bad += 1
		dumped.append("%s -> %s%s%s" % [id, n, "" if ok else "  LOAD FAILED", "" if th else "  (no thumb)"])
	for line in dumped:
		print("MAP ", line)
	var missing := []
	for id in Data.parts:
		if PartModels.path(id) == "":
			missing.append(id)
	print("MAP samples=%d failed=%d; Data.parts=%d without model=%s" % [SAMPLES.size(), bad, Data.parts.size(), missing])


func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#c9d6ec")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#dfe6ff")
	e.ambient_light_energy = 0.55
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, 28, 0)
	key.light_energy = 1.05
	key.light_color = Color("#fff3e2")
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -55, 0)
	fill.light_energy = 0.35
	fill.light_color = Color("#cfe0ff")
	add_child(fill)
	cam = Camera3D.new()
	cam.fov = 40
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.near = 0.02
	add_child(cam)
	var floor_mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.4, 0.02, 0.8)
	floor_mi.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#8f6b4a")
	floor_mi.material_override = m
	floor_mi.position = Vector3(0, -0.0101, 0)
	add_child(floor_mi)


func look(yaw: float, pitch: float, dist: float, target: Vector3) -> void:
	cam.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(target)


func assemble(names: Array) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	for n in names:
		var ps: PackedScene = load("res://models/parts/%s.glb" % n)
		if ps == null:
			print("MISSING ", n)
			continue
		var node := ps.instantiate()
		node.name = n
		root.add_child(node)
	return root


func save_shot(name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	vp.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("SHOT %s draw_calls=%d primitives=%d" % [name,
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])


func _shot_build(which: String) -> void:
	if pc:
		pc.queue_free()
		await get_tree().process_frame
	var spec := which.split(":")
	pc = assemble(BUILDS.get(spec[0], spec[0].split("+")))
	var view := spec[1] if spec.size() > 1 else "game"
	match view:
		"game":
			look(0.42, 0.30, 0.98, Vector3(0.0, 0.235, 0.0))
		"front":
			look(0.0, 0.05, 0.98, Vector3(0.0, 0.24, 0.0))
		"open":
			for p in pc.find_children("PANEL", "", true, false):
				p.visible = false
			look(0.30, 0.28, 0.86, Vector3(0.0, 0.245, 0.0))
		"cpu":
			for p in pc.find_children("PANEL", "", true, false):
				p.visible = false
			look(0.35, 0.35, 0.36, Vector3(0.09, 0.36, -0.04))
	await save_shot(spec[0].replace("+", "_") + "_" + view)
