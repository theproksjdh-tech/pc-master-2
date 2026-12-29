extends Node3D
## The 3D workshop: room, bench, the open case of the bench PC with its parts, an orbit camera (drag, pinch,
## wheel), picking, focus helpers and effects. Units are metres in case coordinates (Y up, open side +Z,
## rear +X), the case stands on the bench top at y = 0; pc_root sits at the origin, so local == global.
## Part models come from res://scripts/part_models.gd (PartModels.path(id)); world_geo.gd builds fallbacks.
##
## The shell sets `main`; the camera then keeps the PC inside the screen band no panel covers.
## Rooms: models/rooms/room<Game.home>.glb with its light baked in, dimmed to an evening mood (EVENING);
## without the file the code-built room of world_geo.gd stands in.
## The fine state of the computer (screws, latches, loose plugs, panels put aside) comes from bench/things.gd.
## Public API: refresh_pc(pc = bench), make_part(id, cat, pc), style_part(...), panel_pane(case_id),
## ram_stick(id, x), rebuild(), free_window(), show_ghost(id, cat, pc), hide_ghost(),
## remove_part(cat), screen_point(local), set_focus(on), focus_spot(spot, d), focus_point(global, d),
## look_from(yaw, pitch), settle(), orbit_input(event), orbit(rel), zoom(f), enable_picking(on),
## pick(screen), pick_all(screen, max), spawn(path), set_power(on), set_part_dust(cat, d), wipe_dust(...),
## dust_at(p), reset_dust_mask(), fans_of(cat), blow_fan(rotor, speed), show_paste(q), surge_fx(),
## dust_puff(local, n). Signal part_tapped(cat) on a short tap while picking is enabled.
## While a flow owns the parts it sets `hold = true` and refresh_pc() does nothing.

signal part_tapped(cat: String)

const Geo := preload("res://scripts/world_geo.gd")
const Phys := preload("res://scripts/bench/phys.gd")
const Things := preload("res://scripts/bench/things.gd")
const Marks := preload("res://scripts/bench/marks.gd")
const DUST_SHADER := preload("res://shaders/dust.gdshader")

const MB_Z := -0.08
const SOCKET := Vector3(0.1, 0.37, MB_Z)
const SPOTS := {
	"case": Vector3(0, 0.24, 0), "socket": Vector3(0.1, 0.37, MB_Z + 0.01), "ram": Vector3(0.035, 0.37, MB_Z + 0.03),
	"pcie": Vector3(0.12, 0.24, -0.04), "gpu_power": Vector3(0, 0.25, 0.03), "psu": Vector3(0.14, 0.06, 0.07),
	"sto": Vector3(-0.13, 0.04, 0), "m2": Vector3(0.09, 0.305, MB_Z + 0.01), "front": Vector3(-0.01, 0.155, MB_Z + 0.01),
	"atx": Vector3(-0.04, 0.33, MB_Z + 0.015), "eps": Vector3(0.16, 0.44, MB_Z + 0.015),
	"fan_hdr": Vector3(0.06, 0.44, MB_Z + 0.01), "top": Vector3(0.05, 0.42, 0),
	# the panels focus on parts by category
	"mb": Vector3(0.076, 0.29, MB_Z), "cpu": Vector3(0.1, 0.37, MB_Z + 0.01), "cool": Vector3(0.1, 0.37, MB_Z + 0.05),
	"gpu": Vector3(0.07, 0.24, -0.02),
}
const PICK_LAYER := 1 << 9
# dust grid: 32 x 32 x 16 voxels over the case, packed as 4 x 4 slices into a 128 px mask
const GRID_N := Vector3i(32, 32, 16)
const GRID_MIN := Vector3(-0.24, -0.02, -0.12)
const GRID_SIZE := Vector3(0.48, 0.52, 0.26)

var cam: Camera3D
var pc_root: Node3D
var room: Node3D
var part_nodes := {}
var part_uids := {}
var extras := {}
var yaw := 0.35
var pitch := 0.2
var dist := 1.05
var pivot := Vector3(0, 0.24, 0)
var v_off := 0.0
var _target := {"pivot": Vector3(0, 0.24, 0), "dist": 1.05, "v_off": 0.0}
var _last_input := 0.0
var t := 0.0
var orbit_enabled := true
var hold := false
var pc: Dictionary = {}
var power := false
var main: Node = null          # the shell (set by main.gd); used to find the free part of the screen

var _fit := {}                  # {"box", "yaw", "pitch", "fill"}: keeps the box inside the free band
var _zoom := 1.0

var _picking := false
var _sigs := {}
var _dust_mats := {}
var _mask_bytes := PackedByteArray()
var _mask: Image
var _mask_tex: ImageTexture
var _mask_dirty := false
var _noise_tex: Texture2D
var _puff_mat: StandardMaterial3D
var _part_models: Object
var _fans := {}            # rotor -> {cat, base, center, axis, radius, angle, speed}
var _shake := 0.0
var _ang_to := Vector2.ZERO
var _ang_on := false
var _ang_last := Vector2.ZERO
var _down := false
var _down_pos := Vector2.ZERO
var _down_time := 0.0
var _moved := 0.0
var _last_pos := Vector2.ZERO
var _touches := {}
var _pinch := 0.0
var _screen: MeshInstance3D
var _rim: DirectionalLight3D
var _home := -1
var _occluders: Array = []   # [node, centre, radius]: props that step aside when they stand before the camera
var _glow_mats: Array = []
var _scenes := {}
var _shapes := {}            # mesh -> collision shape (parts are rebuilt often, their meshes are shared)
var _det_sig := ""
var _stuck_fans := {}        # category -> true: this fan does not turn with the power on
var _led := ""               # lit debug LED of the board ("CPU", "DRAM", "VGA", "BOOT")

const ROOM_Y := -0.9117      # floor of the baked rooms: their bench top with the mat carries the case feet
const EVENING := Color(0.62, 0.66, 0.78)
const LINEAR := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	_build_light()
	_build_room()
	pc_root = Node3D.new()
	pc_root.name = "pc_root"
	add_child(pc_root)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 32.0
	cam.near = 0.008
	cam.far = 20.0
	add_child(cam)
	cam.current = true
	_mask_bytes.resize(128 * 128)
	_mask_bytes.fill(255)
	_mask = Image.create_from_data(128, 128, false, Image.FORMAT_L8, _mask_bytes)
	_mask_tex = ImageTexture.create_from_image(_mask)
	var nz := FastNoiseLite.new()
	nz.seed = 7
	nz.frequency = 0.04
	nz.fractal_octaves = 4
	var ni := nz.get_seamless_image(256, 256)
	ni.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(ni)
	_puff_mat = _make_puff_mat()
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_place_camera()
	if Game.has_signal("pcs_changed"):
		Game.pcs_changed.connect(refresh_pc)
	Game.changed.connect(func():
		if Game.home != _home:
			_build_room()
			refresh_pc())
	if Game.has_signal("decor_changed"):
		Game.connect("decor_changed", _build_decor)
	refresh_pc()


func _build_light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Geo.ROOM.background
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Geo.ROOM.ambient
	env.ambient_light_energy = Geo.ROOM.ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = Geo.ROOM.exposure
	env.tonemap_white = 1.7          # highlight roll-off, so white cases and boards keep their shading
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Geo.ROOM.key
	sun.light_energy = Geo.ROOM.key_energy
	sun.rotation = Vector3(deg_to_rad(-46), deg_to_rad(24), 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 3.0
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 1.0
	sun.shadow_opacity = 0.8
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_color = Geo.ROOM.fill
	fill.light_energy = Geo.ROOM.fill_energy
	fill.rotation = Vector3(deg_to_rad(-12), deg_to_rad(-50), 0)
	add_child(fill)
	# cool rim light from behind (it follows the camera, see _place_camera): picks out top edges so dark
	# parts stand off the dark case without washing out the white faces the player sees
	_rim = DirectionalLight3D.new()
	_rim.light_color = Geo.ROOM.rim
	_rim.light_energy = Geo.ROOM.rim_energy
	add_child(_rim)
	# a soft lamp in front of the open side, so the inside of the case reads
	var inner := OmniLight3D.new()
	inner.position = Vector3(-0.02, 0.42, 0.36)
	inner.light_color = Geo.ROOM.case_light
	inner.light_energy = Geo.ROOM.case_light_energy
	inner.omni_range = 0.85
	inner.omni_attenuation = 0.6
	add_child(inner)


# ---------------------------------------------------------------- the room

func _build_room() -> void:
	_home = Game.home
	_occluders.clear()
	_glow_mats.clear()
	_screen = null
	if room != null:
		remove_child(room)
		room.queue_free()
	var path := "res://models/rooms/room%d.glb" % clampi(_home, 0, 4)
	if not ResourceLoader.exists(path):
		var r: Dictionary = Geo.room()
		room = r.root
		_screen = r.screen
		Geo.merge(room)
		add_child(room)
		return
	room = Node3D.new()
	room.name = "room"
	add_child(room)
	var base := Node3D.new()
	base.position.y = ROOM_Y
	base.name = "base"
	room.add_child(base)
	base.add_child(_spawn_prop(path))
	_prop(base, "workbench", Vector3.ZERO)
	_prop(base, "esd_mat", Vector3(0.02, 0.9, 0.04))
	var mon := _prop(base, "monitor", Vector3(-0.63, 0.9, -0.2), 0.42)
	_occluders.append([mon, Vector3(-0.63, 0.25, -0.2), 0.36])
	_prop(base, "keyboard", Vector3(-0.6, 0.9, 0.17), 0.12)
	_prop(base, "mouse", Vector3(-0.32, 0.9, 0.31))
	var lamp := _prop(base, "lamp", Vector3(0.66, 0.9, -0.27), PI + 0.42)
	_occluders.append([lamp, Vector3(0.6, 0.25, -0.25), 0.26])
	_prop(base, "toolbox", Vector3(-0.3, 0.19, 0.0))
	_prop(base, "chair", Vector3(1.05, 0, 0.75), PI + 0.9)
	_prop(base, "ipa", Vector3(0.7, 0.9, 0.3))
	if Game.tools.has("multimeter"):
		_prop(base, "multimeter", Vector3(0.56, 0.9, 0.25), 0.4)
	if Game.tools.has("solder"):
		_prop(base, "soldering", Vector3(0.72, 0.9, 0.08), -0.4)
	_prop(base, "air_can", Vector3(0.68, 0.9, 0.2))
	Geo.contact_shadow(room, Vector3(0, ROOM_Y + 0.004, 0.05), Vector2(1.9, 1.1), 0.6)
	Geo.contact_shadow(room, Vector3(0.0, Geo.FEET_Y + 0.0002, 0.0), Vector2(0.62, 0.36), 0.75).name = "case_shadow"
	Geo.contact_shadow(room, Vector3(-0.63, ROOM_Y + 0.9008, -0.2), Vector2(0.44, 0.3), 0.5)
	# a warm pool of light under the desk lamp, the window side stays cool
	var bulb := OmniLight3D.new()
	bulb.position = Vector3(0.34, 0.62, 0.02)
	bulb.light_color = Geo.ROOM.lamp_light
	bulb.light_energy = 0.55
	bulb.omni_range = 1.7
	bulb.omni_attenuation = 1.1
	room.add_child(bulb)
	_build_decor()


func _prop(base: Node3D, id: String, at: Vector3, turn := 0.0) -> Node3D:
	var n := _spawn_prop("res://models/props/%s.glb" % id)
	n.position = at
	n.rotation.y = turn
	base.add_child(n)
	return n


## A room or prop model with its special materials: BAKED is unlit and dimmed, *_glow shines, screen shows the PC.
func _spawn_prop(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _scenes[path]
	var n: Node3D = ps.instantiate() as Node3D if ps != null else null
	if n == null:
		return Node3D.new()
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m == null:
				continue
			var nm := m.resource_name
			if nm == "BAKED":
				var b := m.duplicate() as BaseMaterial3D
				b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				b.albedo_color = EVENING
				b.texture_filter = LINEAR
				mi.set_surface_override_material(s, b)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm.ends_with("_glow") or nm == "bulb":
				var g := StandardMaterial3D.new()
				g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				g.albedo_color = m.albedo_color.lerp(Color("ffdca8"), 0.35)
				mi.set_surface_override_material(s, g)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm.begins_with("rgb"):
				var g := StandardMaterial3D.new()
				g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				g.albedo_color = Color("b9e34a")
				_glow_mats.append(g)
				mi.set_surface_override_material(s, g)
			elif nm == "glass":
				mi.set_surface_override_material(s, Geo.mat(Color(0.75, 0.85, 0.95, 0.1), 0.05, 0.3))
			elif nm == "screen":
				_screen = mi
	return n


## Bought decor, when the game has the list (Data.DECOR with "model", "pos" or a DECOR_LAYOUT floor spot).
func _build_decor() -> void:
	if room == null or not "decor" in Game:
		return
	var base := room.get_node_or_null("base") as Node3D
	if base == null:
		return
	var old := base.get_node_or_null("decor")
	if old:
		base.remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = "decor"
	base.add_child(holder)
	var consts: Dictionary = (Data.get_script() as Script).get_script_constant_map()
	var layout: Dictionary = (consts.get("DECOR_LAYOUT", {}) as Dictionary).get(Game.home, {})
	var owned: Dictionary = Game.get("decor")
	for e in consts.get("DECOR", []):
		var d: Dictionary = e
		var id := str(d.get("id", ""))
		var path := "res://models/decor/%s.glb" % str(d.get("model", id))
		if not owned.has(id) or not ResourceLoader.exists(path):
			continue
		var at := Vector3.ZERO
		var turn := float(d.get("rot", 0.0))
		if layout.has(id):
			var l: Array = layout[id]
			at = Vector3(float(l[0]), 0.0, float(l[1]))
			turn = float(l[2])
		elif d.get("pos") is Vector3:
			at = d.pos
		else:
			continue
		var n := _spawn_prop(path)
		n.position = at
		n.rotation.y = turn
		n.scale = Vector3.ONE * float(d.get("scale", 1.0))
		holder.add_child(n)


# ---------------------------------------------------------------- the PC

## Shows `which` (or the PC on the bench); only changed parts are rebuilt.
func refresh_pc(which: Dictionary = {}) -> void:
	if hold or pc_root == null:
		return
	var p: Dictionary = which
	if p.is_empty() and Game.has_method("bench"):
		p = Game.call("bench")
	if int(p.get("uid", -1)) != int(pc.get("uid", -1)):
		reset_dust_mask()
	pc = p
	var parts: Dictionary = p.get("parts", {})
	var shade := room.find_child("case_shadow", true, false) as Node3D
	if shade:
		shade.visible = parts.has("case")
	for cat in Data.CATS:
		var inst: Dictionary = parts.get(cat, {})
		if inst.is_empty():
			remove_part(cat)
			continue
		var fl: Dictionary = (p.get("flags", {}) as Dictionary).get(cat, {})
		var sig := "%d/%s/%d/%s/%d/%s/%s" % [int(inst.get("u", 0)), inst.id, int(inst.get("s", -1)), str(inst.get("f", "")),
			int(inst.get("rep", 0)), str(fl.get("fan_down", "")), str(Phys.ram_slots(p)) if cat == "ram" else ""]
		if not part_nodes.has(cat) or _sigs.get(cat, "") != sig:
			remove_part(cat)
			var n := make_part(inst.id, cat, p)
			style_part(n, cat, inst.id, inst, fl)
			attach(cat, n)
			part_uids[cat] = int(inst.get("u", 0))
			_sigs[cat] = sig
		set_part_dust(cat, float(inst.get("d", 0.0)))
	_pose_parts()
	refresh_extras()


## Moves what is only held loosely (not clicked in yet), opens latches, shows the closed panel: all without
## building a model again.
func _pose_parts() -> void:
	if part_nodes.has("case"):
		var panel := (part_nodes["case"] as Node3D).find_child("PANEL", true, false) as Node3D
		if panel:
			panel.visible = Phys.panel_on(pc)
	if part_nodes.has("gpu"):
		(part_nodes["gpu"] as Node3D).position = Vector3.ZERO if Phys.on(pc, "gpu", "seat", true) else Vector3(0, 0, 0.006)
	if part_nodes.has("cool"):
		(part_nodes["cool"] as Node3D).position = Vector3(0, 0, 0.0016) if Phys.bits(pc, "cool", "scr", 15) == 0 else Vector3.ZERO
	if part_nodes.has("ram"):
		var ram: Node3D = part_nodes["ram"]
		var press := Phys.ram_press(pc)
		var slots := Phys.ram_slots(pc)
		for i in slots.size():
			for nm in ["STICK_%d" % (i + 1), "stick%d" % i]:
				var st := ram.find_child(nm, true, false) as Node3D
				if st == null:
					continue
				if not st.has_meta("home"):
					st.set_meta("home", st.position)
				var two := (press >> (i * 2)) & 3
				st.position = (st.get_meta("home") as Vector3) + Vector3(0, 0, [0.0055, 0.003, 0.003, 0.0][two])
	var mb: Node3D = part_nodes.get("mb")
	if mb == null:
		return
	_swing(mb, "lever", Vector3(1.9 if Phys.on(pc, "mb", "lever") else 0.0, 0, 0))
	_swing(mb, "plate", Vector3(-1.75 if Phys.on(pc, "mb", "plate") else 0.0, 0, 0))
	_swing(mb, "pcie_latch", Vector3(0, 0, 0.7 if Phys.on(pc, "mb", "pl") else 0.0))
	var rl := Phys.bits(pc, "mb", "rl", 0)
	for i in 8:
		_swing(mb, "latch_%s%d" % ["t" if i % 2 == 0 else "b", i / 2], Vector3((-0.6 if i % 2 == 0 else 0.6) if (rl >> i) & 1 == 1 else 0.0, 0, 0))
	var sink := mb.get_node_or_null("m2sink") as Node3D
	if sink:
		sink.visible = Phys.on(pc, "mb", "sink", true)


func _swing(mb: Node3D, part_name: String, rot: Vector3) -> void:
	var n := mb.get_node_or_null(part_name) as Node3D
	if n == null or n.rotation.is_equal_approx(rot):
		return
	if is_inside_tree() and part_uids.get("mb", -1) == mb.get_meta("posed", -2):
		n.create_tween().tween_property(n, "rotation", rot, 0.14)
	else:
		n.rotation = rot
		mb.set_meta.call_deferred("posed", part_uids.get("mb", -1))


## Builds every part again (after a flow moved latches, covers and the like).
func rebuild(which: Dictionary = {}) -> void:
	_sigs.clear()
	refresh_pc(which)


## Per-item looks of a model: a broken warranty seal, a one-stick kit, sticks put in the wrong slots, traces of faults.
func style_part(n: Node3D, cat: String, id: String, inst: Dictionary = {}, flags: Dictionary = {}) -> void:
	Marks.add(n, cat, inst)
	if cat == "gpu" or cat == "psu":
		var seal := n.find_child("SEAL", true, false) as Node3D
		if seal:
			seal.visible = int(inst.get("s", -1)) != 0
		if cat == "psu" and not bool(flags.get("fan_down", true)) and n.scene_file_path != "":
			# the fallback model builds its own orientation; a model is turned over around its middle
			var mid := (Geo.PSU_MIN + Geo.PSU_MAX) * 0.5
			var flip := Transform3D(Basis(Vector3.RIGHT, PI), mid - Basis(Vector3.RIGHT, PI) * mid)
			for c in n.get_children():
				if c is Node3D:
					(c as Node3D).transform = flip * (c as Node3D).transform
	elif cat == "ram":
		var slots: Array = flags.get("slots", [])
		var first := n.find_child("STICK_1", true, false) as Node3D
		if first and slots.size() > 0:
			first.position.x += Geo.RAM_X[int(slots[0])] - Geo.RAM_X[1]
		var second := n.find_child("STICK_2", true, false) as Node3D
		if second == null:
			return
		if slots.size() > 1:
			second.position.x += Geo.RAM_X[int(slots[1])] - Geo.RAM_X[3]
		if int((Data.parts.get(id, {}) as Dictionary).get("sticks", 2)) < 2:
			second.visible = false
		elif not bool(flags.get("dual", true)) and (flags.get("slots", []) as Array).is_empty():
			second.position.x += Geo.RAM_X[0] - Geo.RAM_X[3]   # both on one channel (A1 + A2)


## The transform of `node` relative to `root`.
func _xf_in(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while node != null and node != root:
		if node is Node3D:
			xf = (node as Node3D).transform * xf
		node = node.get_parent()
	return xf


## Takes a named piece out of a part model, keeping its place in case coordinates; null when absent.
func _extract(n: Node3D, name_of: String) -> Node3D:
	var piece := n.find_child(name_of, true, false) as Node3D
	if piece == null:
		return null
	var xf := _xf_in(piece, n)
	for c in piece.find_children("*", "", true, false) + [piece]:
		c.owner = null
	piece.get_parent().remove_child(piece)
	piece.transform = xf
	var holder := Node3D.new()
	holder.add_child(piece)
	return holder


## The side panel of a case on its own (for sliding it off and on), placed as on the closed case.
func panel_pane(id: String) -> Node3D:
	var n := make_part(id, "case")
	var out := _extract(n, "PANEL")
	n.free()
	if out == null:
		var p: Dictionary = Data.parts.get(id, {})
		out = Node3D.new()
		var pane := Node3D.new()
		pane.position = Vector3(0, 0, 0.113)
		out.add_child(pane)
		Geo.side_panel(pane, Geo._color_of(p, Color("262a33")), bool(p.get("glass", true)))
	return out


## One RAM module of the kit, standing in the slot at case x = `x`.
func ram_stick(id: String, x: float) -> Node3D:
	var n := make_part(id, "ram")
	var out := _extract(n, "STICK_1")
	n.free()
	if out == null:
		out = Node3D.new()
		Geo.ram_stick(out, Data.parts[id], x)
		return out
	var piece: Node3D = out.get_child(0)
	var box := AABB()
	var first := true
	for mi in meshes_of(piece):
		var bb: AABB = _xf_in(mi, out) * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	if not first:
		piece.position.x += x - box.get_center().x
	return out


## Rebuilds the cables and the small state visuals (screws, loose plugs, rear covers) from the current flags.
func refresh_extras() -> void:
	var ids := {}
	for c in pc.get("parts", {}):
		ids[c] = str(pc.parts[c].id)
	var sig := str(ids) + str(pc.get("flags", {}))
	if sig != _det_sig or not extras.has("cables"):
		_det_sig = sig
		drop_extra("cables")
		drop_extra("details")
		if not pc.is_empty():
			var c: Node3D = Geo.cables(pc)
			Geo.merge(c)
			pc_root.add_child(c)
			extras["cables"] = c
			var d := Things.build(pc, self)
			Geo.merge(d)
			pc_root.add_child(d)
			extras["details"] = d
	if part_nodes.has("case"):
		var cov := Phys.covers(pc)
		for i in 2:
			var cover: Node = part_nodes["case"].find_child("cover%d" % i, true, false)
			if cover:
				cover.visible = (cov >> i) & 1 == 0
	_find_stuck_fans()
	_apply_power()


## Fans that will not turn although the power is on: no plug, or a dead motor.
func _find_stuck_fans() -> void:
	_stuck_fans.clear()
	var parts: Dictionary = pc.get("parts", {})
	for pair in [["cool", "cool_fan"], ["gpu", "gpu_fan"], ["psu", "psu_fan"]]:
		if parts.has(pair[0]) and str(parts[pair[0]].get("f", "")) in [pair[1], "burnt"]:
			_stuck_fans[pair[0]] = true
	if parts.has("cool") and not (Phys.on(pc, "cool", "fan") or Phys.on(pc, "cool", "fsys")):
		_stuck_fans["cool"] = true
	if parts.has("gpu") and not (Phys.on(pc, "gpu", "seat", true) and Phys.on(pc, "gpu", "power", true)):
		_stuck_fans["gpu"] = true


func drop_extra(key: String) -> void:
	var n: Node = extras.get(key)
	if n != null and is_instance_valid(n):
		n.get_parent().remove_child(n)
		n.queue_free()
	extras.erase(key)


## Puts a part node into the case and prepares it for picking.
func attach(cat: String, n: Node3D) -> void:
	pc_root.add_child(n)
	part_nodes[cat] = n
	_register(n, cat)


func remove_part(cat: String) -> void:
	var n: Node3D = part_nodes.get(cat)
	if n != null and is_instance_valid(n):
		n.get_parent().remove_child(n)
		n.queue_free()
	part_nodes.erase(cat)
	part_uids.erase(cat)
	_sigs.erase(cat)
	for f in _fans.keys():
		if not is_instance_valid(f) or _fans[f].cat == cat:
			_fans.erase(f)


func model_path(id: String) -> String:
	if _part_models == null and ResourceLoader.exists("res://scripts/part_models.gd"):
		_part_models = load("res://scripts/part_models.gd")
	var path := ""
	if _part_models != null:
		path = str(_part_models.call("path", id))
	elif Data.has_method("model_path"):
		path = str(Data.call("model_path", id))
	return path if path != "" and ResourceLoader.exists(path) else ""


## A fresh node for a part: the GLB when there is one, otherwise the built fallback (in case coordinates).
func make_part(id: String, cat: String, p: Dictionary = {}) -> Node3D:
	var path := model_path(id)
	var n: Node3D = spawn(path) if path != "" else null
	if n == null:
		n = Geo.part(cat, id, Data.parts.get(id, {}), p)
		Geo.merge(n)
	n.set_meta("cat", cat)
	return n


func spawn(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path)        # kept, so all copies share their meshes and collision shapes
	var res: Resource = _scenes[path]
	if res is PackedScene:
		var n: Node = (res as PackedScene).instantiate()
		if n is Node3D:
			return n
		n.free()
	return null


## Translucent golden preview of where a part goes (extras.ghost).
func show_ghost(id: String, cat: String, p: Dictionary = {}) -> Node3D:
	hide_ghost()
	var n := make_part(id, cat, p)
	style_part(n, cat, id, {}, (p.get("flags", {}) as Dictionary).get(cat, {}))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.82, 0.25, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for mi in meshes_of(n):
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l in n.find_children("*", "Label3D", true, false):
		l.visible = false
	pc_root.add_child(n)
	extras["ghost"] = n
	return n


func hide_ghost() -> void:
	drop_extra("ghost")


func meshes_of(n: Node) -> Array:
	var out: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		out.append(n)
	return out


# ---------------------------------------------------------------- picking

func _register(n: Node3D, cat: String) -> void:
	var rotors: Array = []
	for c in n.find_children("*", "Node3D", true, false):
		var nm := str(c.name).to_lower()
		if c.has_meta("fan") or ((nm.contains("fan") or nm.contains("rotor")) and not c is Label3D):
			if rotors.any(func(r): return r.is_ancestor_of(c)):
				continue
			rotors.append(c)
			_add_fan(c, cat)
	for mi in meshes_of(n):
		if mi.mesh == null or rotors.any(func(r): return r == mi or r.is_ancestor_of(mi)) or _is_glass(mi, n):
			continue
		var shape: ConcavePolygonShape3D = _shapes.get(mi.mesh)
		if shape == null:
			shape = mi.mesh.create_trimesh_shape()
			if shape == null:
				continue
			shape.backface_collision = true
			if mi.mesh.resource_path != "":
				_shapes[mi.mesh] = shape
		_body(mi, shape, cat, null)


func _is_glass(node: Node, root: Node) -> bool:
	while node != null and node != root:
		if str(node.name).begins_with("GLASS"):
			return true
		node = node.get_parent()
	return false


func _body(parent: Node3D, shape: Shape3D, cat: String, rotor: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PICK_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("cat", cat)
	if rotor:
		body.set_meta("fan", rotor)
	parent.add_child(body)
	return body


## Fans spin around the thinnest side of their box; a disc collider makes them easy to hit.
func _add_fan(rotor: Node3D, cat: String) -> void:
	var box := AABB()
	var first := true
	for mi in meshes_of(rotor):
		var xf: Transform3D = Transform3D.IDENTITY
		var up: Node = mi
		while up != rotor:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		var bb: AABB = xf * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	if first:
		return
	var s := box.size
	var axis := Vector3.BACK
	if str(rotor.name).begins_with("FAN_") or (s.y <= s.x and s.y <= s.z):
		axis = Vector3.UP            # model rotors (FAN_*) spin about their local +Y
	elif s.x <= s.y and s.x <= s.z:
		axis = Vector3.RIGHT
	var radius: float = float(rotor.get_meta("fan")) if rotor.has_meta("fan") else maxf(s.x, maxf(s.y, s.z)) * 0.5
	_fans[rotor] = {"cat": cat, "base": rotor.transform, "center": box.get_center(), "axis": axis, "radius": radius, "angle": 0.0, "speed": 0.0}
	var disc := CylinderShape3D.new()
	disc.radius = radius
	disc.height = 0.006
	var body := _body(rotor, disc, cat, rotor)
	body.position = box.get_center()
	if axis == Vector3.BACK:
		body.rotation.x = PI / 2
	elif axis == Vector3.RIGHT:
		body.rotation.z = PI / 2


## [{rotor, center (global), radius}] of the fans of a part.
func fans_of(cat: String) -> Array:
	var out: Array = []
	for f in _fans:
		if is_instance_valid(f) and _fans[f].cat == cat:
			out.append({"rotor": f, "center": (f as Node3D).to_global(_fans[f].center), "radius": _fans[f].radius})
	return out


## Sets a free spin on a fan (rad/s), e.g. from compressed air.
func blow_fan(rotor: Node3D, speed: float) -> void:
	if _fans.has(rotor):
		_fans[rotor].speed = maxf(float(_fans[rotor].speed), speed)


func _spin_fans(delta: float) -> void:
	for f in _fans:
		var d: Dictionary = _fans[f]
		var want := 26.0 if power and not _stuck_fans.has(d.cat) else 0.0
		d.speed = move_toward(float(d.speed), want, delta * 14.0)
		if float(d.speed) <= 0.05 or not is_instance_valid(f):
			continue
		d.angle = fmod(float(d.angle) + float(d.speed) * delta, TAU)
		var c: Vector3 = d.center
		(f as Node3D).transform = d.base * Transform3D(Basis(), c) * Transform3D(Basis(d.axis, d.angle), Vector3.ZERO) * Transform3D(Basis(), -c)


func enable_picking(on: bool) -> void:
	_picking = on


## Every part surface under a screen point, nearest first: {cat, pos, normal (global), fan (rotor or null)}.
func pick_all(screen: Vector2, max_hits := 6) -> Array:
	var out: Array = []
	if cam == null or not is_inside_tree():
		return out
	var from := cam.project_ray_origin(screen)
	var to := from + cam.project_ray_normal(screen) * 8.0
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for i in 40:
		if out.size() >= max_hits:
			break
		var q := PhysicsRayQueryParameters3D.create(from, to, PICK_LAYER, exclude)
		var h := space.intersect_ray(q)
		if h.is_empty():
			break
		exclude.append(h.rid)
		var body: Node3D = h.collider
		if body == null or not body.is_visible_in_tree():
			continue
		out.append({"cat": body.get_meta("cat"), "pos": h.position, "normal": h.normal,
			"fan": body.get_meta("fan") if body.has_meta("fan") else null})
	return out


func pick(screen: Vector2) -> Dictionary:
	var h := pick_all(screen, 1)
	return h[0] if not h.is_empty() else {}


# ---------------------------------------------------------------- camera

func screen_point(local: Vector3) -> Vector2:
	return cam.unproject_position(pc_root.to_global(local))


func set_focus(on: bool) -> void:
	var box := part_box("case")
	if on and box.size == Vector3.ZERO:   # empty bench: step back and show the mat
		_frame_box(AABB(pc_root.to_global(SPOTS.case) - Vector3(0.222, 0.235, 0.11), Vector3(0.444, 0.47, 0.22)), -0.34, 0.26, 0.72)
	elif on:
		_frame_box(box, -0.34, 0.14, 0.95)
	elif part_nodes.has("case"):
		_frame_box(box, -0.42, 0.24, 0.68)   # the hub: the PC large, the workshop around it
	else:
		focus_point(Vector3(0.0, 0.16, -0.1), 2.3)
		look_from(0.4, 0.3)


## World-space bounds of a part's visible meshes (empty when the part is not there).
func part_box(cat: String) -> AABB:
	var box := AABB()
	var first := true
	if part_nodes.has(cat):
		for mi in meshes_of(part_nodes[cat]):
			if not mi.is_visible_in_tree():
				continue
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box


## Keeps the world-space box, seen from (y, p), inside the free band of the screen; `fill` is the share
## of the band it may take.
func _frame_box(box: AABB, y: float, p: float, fill: float) -> void:
	focus_point(box.get_center(), 1.2)
	_fit = {"box": box, "yaw": y, "pitch": p, "fill": fill}
	_track_window()
	look_from(y, p)


## Distance, target and vertical offset that show the framed box inside `band`.
func _solve_fit(band: Vector2, vp: Vector2) -> Dictionary:
	var box: AABB = _fit.box
	var fill: float = _fit.fill
	var b := Basis.from_euler(Vector3(-float(_fit.pitch), float(_fit.yaw), 0.0), EULER_ORDER_YXZ)
	var f := vp.x / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))   # pixels per metre at 1 m
	var at := box.get_center()
	var d := 1.2
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	for it in 6:
		lo = Vector2(INF, INF)
		hi = Vector2(-INF, -INF)
		for i in 8:
			var rel: Vector3 = box.get_endpoint(i) - at
			var q := Vector2(rel.dot(b.x), -rel.dot(b.y)) * f / maxf(0.05, d - rel.dot(b.z))
			lo = lo.min(q)
			hi = hi.max(q)
		d *= maxf((hi.x - lo.x) / (vp.x * fill), (hi.y - lo.y) / ((band.y - band.x) * fill))
	var mid := (lo + hi) * 0.5     # perspective pushes the near side outwards: re-centre
	return {"at": at + b.x * (mid.x * d / f), "dist": d,
		"v_off": ((band.x + band.y) * 0.5 - vp.y * 0.5 - mid.y) * d / f}


## The vertical screen band (top, bottom) in viewport pixels that the shell's UI leaves uncovered.
func free_window() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var band := Vector2(0.0, vp.y)
	if hold or main == null or not is_instance_valid(main):
		return band
	var panel: Variant = main.get("current_panel")
	if panel is Control and is_instance_valid(panel) and panel.has_method("is_sheet") and panel.is_sheet():
		band = Vector2(56.0, vp.y - float(panel.sheet_height()))   # the back bar only covers corners
	var rects: Array = []
	for key in ["_hud_layer", "_dock_layer"]:
		var layer: Variant = main.get(key)
		if layer is Control and (layer as Control).is_visible_in_tree():
			for c in (layer as Control).get_children():
				if c is Control and c.visible and c.size.y > 1.0 and c.size.y < vp.y * 0.5:
					rects.append((c as Control).get_global_rect())
	var tutorial: Variant = main.get("_tutorial")     # its hint bubble must not hide the bottom of the PC
	if tutorial is Node:
		var bubble: Variant = (tutorial as Node).get("_bubble")
		if bubble is Control and (bubble as Control).is_visible_in_tree():
			var r2: Rect2 = (bubble as Control).get_global_rect()
			if r2.position.y > vp.y * 0.42:
				rects.append(r2)
	for r in rects:
		if (r as Rect2).get_center().y > vp.y * 0.5:
			band.y = minf(band.y, r.position.y)
		else:
			band.x = maxf(band.x, r.end.y)
	band.y = maxf(band.y, band.x + vp.y * 0.22)
	return band


## Centres the view in the free band (and re-fits a framed subject when the band changes).
func _track_window() -> void:
	if hold or main == null or cam == null or not is_inside_tree():
		return
	var vp := get_viewport().get_visible_rect().size
	var band := free_window()
	var k := 2.0 * tan(deg_to_rad(cam.fov) * 0.5)   # visible width per metre of distance
	if _fit.has("box"):
		var fit := _solve_fit(band, vp)
		# while screens change there may be no free window yet: keep the last good view
		if not is_finite(float(fit.v_off)) or not is_finite(float(fit.dist)) or not (fit.at as Vector3).is_finite() or float(fit.dist) <= 0.0:
			return
		_target.pivot = fit.at
		_target.dist = clampf(float(fit.dist) * _zoom, 0.3, 2.4)
		_target.v_off = float(fit.v_off) * float(_target.dist) / float(fit.dist)
		return
	_target.v_off = ((band.x + band.y) * 0.5 - vp.y * 0.5) * k * float(_target.dist) / vp.x


func focus_spot(spot: String, d: float) -> void:
	focus_point(pc_root.to_global(SPOTS.get(spot, SPOTS.case)), d)


func focus_point(global_point: Vector3, d: float) -> void:
	_fit = {}
	_zoom = 1.0
	_target.pivot = global_point
	_target.dist = d
	_target.v_off = 0.02 * d
	_track_window()


## Smoothly turns the camera (setting yaw / pitch directly cancels it).
func look_from(y: float, p: float) -> void:
	yaw = y + wrapf(yaw - y, -PI, PI)        # the short way round
	_ang_to = Vector2(y, p)
	_ang_on = true
	_ang_last = Vector2(yaw, pitch)


## Jumps to the camera targets at once (screenshots, tests).
func settle() -> void:
	_track_window()
	pivot = _target.pivot
	dist = _target.dist
	v_off = _target.v_off
	if _ang_on:
		yaw = _ang_to.x
		pitch = _ang_to.y
		_ang_on = false
	_place_camera()


func orbit(rel: Vector2) -> void:
	_ang_on = false
	yaw = wrapf(yaw - rel.x * 0.0065, -PI, PI)          # all the way around the computer
	pitch = clampf(pitch + rel.y * 0.005, -0.12, 1.3)
	_last_input = t


func zoom(factor: float) -> void:
	if _fit.has("box"):
		_zoom = clampf(_zoom * factor, 0.45, 1.6)
	else:
		_target.dist = clampf(float(_target.dist) * factor, 0.2, 2.4)
	_last_input = t


func orbit_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_pinch = 0.0
	elif e is InputEventScreenDrag:
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var d: float = (pts[0] as Vector2).distance_to(pts[1])
			if _pinch > 0.0 and d > 10.0:
				zoom(_pinch / d)
			_pinch = d
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_down = e.pressed
			if e.pressed:
				_down_pos = e.position
				_last_pos = e.position
				_down_time = t
				_moved = 0.0
			elif _moved < 16.0 and t - _down_time < 0.5 and _picking:
				var h := pick(e.position)
				if not h.is_empty():
					part_tapped.emit(h.cat)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.1)
	elif e is InputEventMouseMotion and _down and _touches.size() < 2:
		var rel: Vector2 = e.position - _last_pos
		_last_pos = e.position
		_moved += rel.length()
		if _moved >= 16.0:
			orbit(rel)


func _unhandled_input(e: InputEvent) -> void:
	if orbit_enabled and visible:
		orbit_input(e)


func _place_camera() -> void:
	var tilt := pitch
	if dist < 0.8 and cos(yaw) > 0.4 and pitch < 0.75 and pivot.y > 0.29 and pivot.z < 0.09 and part_nodes.has("case"):
		# close-ups near the top stay under the case roof: look in through the open side
		var reach := (0.11 - pivot.z) / maxf(0.3, cos(yaw))
		tilt = minf(pitch, atan(maxf(0.0, 0.466 - pivot.y) / reach))
	var b := Basis.from_euler(Vector3(-tilt, yaw, 0.0), EULER_ORDER_YXZ)
	var pos := pivot + b * Vector3(0, 0, dist)
	# stay inside the room
	var k := 1.0
	if pos.z < -1.02:
		k = minf(k, (-1.02 - pivot.z) / (pos.z - pivot.z))
	if pos.x < -1.8:
		k = minf(k, (-1.8 - pivot.x) / (pos.x - pivot.x))
	if pos.y < 0.012:
		k = minf(k, (0.012 - pivot.y) / minf(-0.001, pos.y - pivot.y)) if pivot.y > 0.012 else k
	pos = pivot + (pos - pivot) * k
	if _shake > 0.0:
		pos += b * Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.008
	cam.transform = Transform3D(b, pos)
	cam.v_offset = v_off
	if _rim:
		_rim.basis = Basis.looking_at(Basis(Vector3.UP, yaw) * Vector3(-0.62, -0.55, 0.56).normalized())


func _process(delta: float) -> void:
	t += delta
	_track_window()
	var k := 1.0 - exp(-delta * 7.0)
	pivot = pivot.lerp(_target.pivot, k)
	dist = lerpf(dist, _target.dist, k)
	if not is_finite(float(_target.v_off)):
		_target.v_off = 0.0
	if not is_finite(v_off):
		v_off = 0.0
	v_off = lerpf(v_off, _target.v_off, k)
	if _ang_on:
		if not Vector2(yaw, pitch).is_equal_approx(_ang_last):
			_ang_on = false
		else:
			yaw = lerp_angle(yaw, _ang_to.x, k)
			pitch = lerpf(pitch, _ang_to.y, k)
			_ang_last = Vector2(yaw, pitch)
			if _ang_last.distance_to(_ang_to) < 0.002:
				yaw = _ang_to.x
				pitch = _ang_to.y
				_ang_on = false
	_shake = maxf(0.0, _shake - delta * 2.0)
	_place_camera()
	_hide_walls()
	_spin_fans(delta)
	if _mask_dirty:
		_mask_dirty = false
		_mask.set_data(128, 128, false, Image.FORMAT_L8, _mask_bytes)
		_mask_tex.update(_mask)


## Close-ups look into the case: the roof or front wall between the camera and the parts is hidden. Props that
## come between the camera and the computer step aside too.
func _hide_walls() -> void:
	var eye := Vector2(cam.position.x, cam.position.z)
	var aim := Vector2(pivot.x, pivot.z)
	for o in _occluders:
		var at := Vector2(o[1].x, o[1].z)
		(o[0] as Node3D).visible = at.distance_to(Geometry2D.get_closest_point_to_segment(at, eye, aim)) > float(o[2]) or eye.distance_to(aim) < 0.3
	var c: Node3D = part_nodes.get("case")
	if c == null or not is_instance_valid(c):
		return
	var close := dist < 0.75 and not Phys.panel_on(pc)
	var top: Node3D = c.get_node_or_null("wall_top")
	if top:
		top.visible = not (close and cam.position.y > 0.47)
	var front: Node3D = c.get_node_or_null("wall_front")
	if front:
		front.visible = not (close and cam.position.x < -0.23)


# ---------------------------------------------------------------- dust

## Dust film on a part (0..1), drawn by dust.gdshader where the dust grid is still dirty.
func set_part_dust(cat: String, d: float) -> void:
	var n: Node3D = part_nodes.get(cat)
	if n == null or not is_instance_valid(n):
		return
	var m: ShaderMaterial = null
	if d > 0.03:
		m = _dust_mats.get(cat)
		if m == null:
			m = ShaderMaterial.new()
			m.shader = DUST_SHADER
			m.set_shader_parameter("mask", _mask_tex)
			m.set_shader_parameter("noise_tex", _noise_tex)
			m.set_shader_parameter("grid_min", GRID_MIN)
			m.set_shader_parameter("grid_size", GRID_SIZE)
			_dust_mats[cat] = m
		m.set_shader_parameter("amount", clampf(d, 0.0, 1.0))
	for mi in meshes_of(n):
		mi.material_overlay = m


func reset_dust_mask() -> void:
	_mask_bytes.fill(255)
	_mask_dirty = true


func _midx(x: int, y: int, z: int) -> int:
	return ((z / 4) * 32 + y) * 128 + (z % 4) * 32 + x


## Removes dust inside a sphere (global = case coordinates). Returns how much came off (voxels).
func wipe_dust(center: Vector3, radius: float, strength: float) -> float:
	var vox := GRID_SIZE / Vector3(GRID_N)
	var lo := ((center - Vector3.ONE * radius - GRID_MIN) / vox).floor()
	var hi := ((center + Vector3.ONE * radius - GRID_MIN) / vox).floor()
	var removed := 0.0
	for z in range(maxi(0, int(lo.z)), mini(GRID_N.z - 1, int(hi.z)) + 1):
		for y in range(maxi(0, int(lo.y)), mini(GRID_N.y - 1, int(hi.y)) + 1):
			for x in range(maxi(0, int(lo.x)), mini(GRID_N.x - 1, int(hi.x)) + 1):
				var c := GRID_MIN + (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5)) * vox
				var k := 1.0 - c.distance_to(center) / radius
				if k <= 0.0:
					continue
				var i := _midx(x, y, z)
				var v: int = _mask_bytes[i]
				if v == 0:
					continue
				var nv := maxi(0, v - int(ceil(strength * 255.0 * minf(1.0, k * 1.8))))
				_mask_bytes[i] = nv
				removed += (v - nv) / 255.0
	if removed > 0.0:
		_mask_dirty = true
	return removed


## Dust left at a point, 0..1 (nearest voxels blended like the shader does).
func dust_at(p: Vector3) -> float:
	var vox := GRID_SIZE / Vector3(GRID_N)
	var g := (p - GRID_MIN) / vox - Vector3(0.5, 0.5, 0.5)
	var b := g.floor()
	var f := g - b
	var s := 0.0
	for dz in 2:
		for dy in 2:
			for dx in 2:
				var x := clampi(int(b.x) + dx, 0, GRID_N.x - 1)
				var y := clampi(int(b.y) + dy, 0, GRID_N.y - 1)
				var z := clampi(int(b.z) + dz, 0, GRID_N.z - 1)
				var w := (f.x if dx else 1.0 - f.x) * (f.y if dy else 1.0 - f.y) * (f.z if dz else 1.0 - f.z)
				s += w * _mask_bytes[_midx(x, y, z)] / 255.0
	return s


# ---------------------------------------------------------------- power and effects

func set_power(on: bool) -> void:
	power = on
	_apply_power()


func _apply_power() -> void:
	if pc_root == null:
		return
	for mi in pc_root.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("led"):
			var c: Color = mi.get_meta("led")
			mi.material_override = Geo.mat(c, 0.3, 0.0, 2.2 if power else 0.0)
		elif mi.has_meta("dbg"):
			var c2: Color = mi.get_meta("dbg")
			var lit: bool = power and _led != "" and str(mi.name) == "led_" + _led
			mi.material_override = Geo.mat(c2, 0.3, 0.0, 4.0) if lit else Geo.mat(c2.darkened(0.72), 0.3)
	if not power:
		set_screen("")


## The little lights at the edge of the board ("" = all dark).
func set_led(which: String) -> void:
	_led = which
	_apply_power()


## The monitor on the bench glows in the colour of what it shows: "", "none", "text", "blue", "desktop", "bad".
func set_screen(what: String) -> void:
	if _screen == null or not is_instance_valid(_screen):
		return
	var c: Color = {"none": Color("11161b"), "text": Color("20262c"), "blue": Color("1d5fd0"), "desktop": Color("2f7f9d"), "bad": Color("8a3a7c")}.get(what, Color("07090c"))
	_screen.material_override = Geo.mat(c, 0.2, 0.0, 1.0 if what in ["blue", "desktop", "bad", "text"] else 0.0)


## Smoke rises from a part ("" = the power supply).
func smoke_from(cat: String) -> void:
	var box := part_box(cat if part_nodes.has(cat) else "psu")
	var at := box.get_center() if box.size != Vector3.ZERO else Vector3(0.1, 0.1, 0.0)
	var smoke := _puff_mat.duplicate() as StandardMaterial3D
	smoke.albedo_color = Color(0.45, 0.44, 0.44, 0.5)
	var p := _burst(at + Vector3(0, 0.02, 0.03), 46, smoke, 0.045, 0.07, 3.4, 0.07, Vector3(0, 1, 0.35))
	p.explosiveness = 0.15


## A spark where live metal was touched.
func spark(at: Vector3) -> void:
	var m := _puff_mat.duplicate() as StandardMaterial3D
	m.albedo_color = Color(1.0, 0.88, 0.45, 1.0)
	_burst(at, 24, m, 0.006, 0.6, 0.5, -1.6, Vector3(0, 0.5, 1))
	_shake = 0.7


## A grey blob of paste on the CPU lid (q < 0 removes it).
func show_paste(q: float, old := false) -> void:
	drop_extra("paste")
	var cpu: Dictionary = (pc.get("parts", {}) as Dictionary).get("cpu", {})
	if q < 0.0 or cpu.is_empty() or not part_nodes.has("cpu"):
		return
	var n := Node3D.new()
	pc_root.add_child(n)
	extras["paste"] = n
	var z: float = Geo.cpu_z0(Data.parts.get(cpu.id, {})) + 0.0037
	if old:
		# dried leftovers: a thin uneven crust
		for i in 7:
			var a := i * 2.4
			var o := Vector2(cos(a), sin(a)) * (0.002 + 0.0012 * i)
			Geo.cyl(n, 0.0042 - 0.0002 * i, 0.0005 + 0.0001 * (i % 3), Vector3(SOCKET.x + o.x, SOCKET.y + o.y, z), "z", Geo.mat(Color("6f7074"), 0.95), 9)
	if q > 0.01:
		var h := 0.0008 + 0.0012 * clampf(q, 0.0, 1.0)
		Geo.cyl(n, 0.002 + 0.011 * clampf(q, 0.0, 1.2), h, Vector3(SOCKET.x, SOCKET.y, z + h * 0.5), "z", Geo.mat(Color("a9adb4"), 0.35, 0.3), 18)


func _make_puff_mat() -> StandardMaterial3D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var a := clampf(1.0 - Vector2(x - 15.5, y - 15.5).length() / 15.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0.78, 0.72, 0.62, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	return m


func _burst(local: Vector3, n: int, mat: Material, size: float, speed: float, life: float, gravity: float, dir: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = n
	p.lifetime = life
	p.explosiveness = 0.9
	p.direction = dir
	p.spread = 65
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.mesh = q
	p.position = local
	pc_root.add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.6).timeout.connect(p.queue_free)
	return p


func dust_puff(local: Vector3, n := 40) -> void:
	_burst(local, n, _puff_mat, 0.01, 0.14, 0.9, -0.05, Vector3(0, 0.3, 1))


## A bad PSU fires: flash, sparks, smoke and a camera shake.
func surge_fx() -> void:
	var at := Vector3(0.1, 0.085, 0.08)
	var flash := OmniLight3D.new()
	flash.light_color = Color("cfe6ff")
	flash.light_energy = 6.0
	flash.omni_range = 0.9
	flash.position = at
	pc_root.add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.7)
	tw.tween_callback(flash.queue_free)
	var spark := _puff_mat.duplicate() as StandardMaterial3D
	spark.albedo_color = Color(1.0, 0.85, 0.35, 1.0)
	_burst(at, 36, spark, 0.008, 0.7, 0.6, -1.6, Vector3(0, 0.5, 1))
	var smoke := _puff_mat.duplicate() as StandardMaterial3D
	smoke.albedo_color = Color(0.35, 0.33, 0.32, 0.6)
	_burst(at, 24, smoke, 0.04, 0.08, 1.8, 0.09, Vector3(0, 1, 0.3))
	_shake = 1.0
	Sfx.play("bad")
	Sfx.vibrate(300)
