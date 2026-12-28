extends RefCounted
## Code-built geometry for world.gd: the workshop room, the fallback model of every part category (used while
## res://scripts/part_models.gd has no GLB for an id), the animated bits of the board and the cables.
## Case coordinates: metres, Y up, open side +Z, rear +X, the case stands on y = 0.

const MB_Z := -0.08
const SOCKET := Vector3(0.1, 0.37, MB_Z)
const RAM_X := [0.05, 0.04, 0.03, 0.02]   # slots A1 A2 B1 B2, counted from the CPU
const RAM_Y0 := 0.302
const RAM_Y1 := 0.438
const PCIE := Vector3(0.075, 0.246, MB_Z + 0.006)
const PCIE_LATCH := Vector3(0.022, 0.246, MB_Z + 0.008)
const M2 := Vector3(0.09, 0.305, MB_Z + 0.004)
const ATX := Vector3(-0.037, 0.33, MB_Z + 0.008)
const EPS := Vector3(0.16, 0.44, MB_Z + 0.008)
const FRONT := Vector3(-0.012, 0.155, MB_Z + 0.006)
const FAN_CPU := Vector3(0.06, 0.442, MB_Z + 0.006)
const FAN_SYS := Vector3(0.015, 0.442, MB_Z + 0.006)
const SATA := Vector3(-0.034, 0.19, MB_Z + 0.008)
const IO_CUT := Vector3(0.218, 0.388, -0.05)
const COVER_Y := [0.226, 0.206]
const PSU_MIN := Vector3(0.058, 0.014, -0.075)
const PSU_MAX := Vector3(0.212, 0.1, 0.07)
const DRIVE := Vector3(-0.13, 0.036, 0.0)
const HOLES_X := [-0.034, 0.082, 0.186]
const HOLES_Y := [0.436, 0.292, 0.212, 0.152]   # ATX uses rows 0,1,3; mATX rows 0,1,2
const LEVER_PIVOT := Vector3(0.129, 0.344, MB_Z + 0.006)
const PLATE_PIVOT := Vector3(0.1, 0.398, MB_Z + 0.008)
const FEET_Y := -0.0085   # the models' case feet reach this far down; the bench mat is exactly there

## Every colour of the room and its lights (change the workshop mood here). An evening workshop to match
## the dark UI: graphite green-grey walls, dark wood, dark mat, a warm lamp and a cool rim light, so the
## computer is the brightest, most contrasting thing in the view.
const ROOM := {
	"background": Color("15191c"),
	"ambient": Color("aab7c2"), "ambient_energy": 0.38, "exposure": 0.92,
	"key": Color("fff1df"), "key_energy": 0.5,
	"fill": Color("a9c2e6"), "fill_energy": 0.14,
	"rim": Color("b4d4ff"), "rim_energy": 0.6,
	"case_light": Color("eef4ff"), "case_light_energy": 0.12,
	"lamp_light": Color("ffc98a"), "lamp_energy": 0.24,
	"bench_a": Color("52392a"), "bench_b": Color("37261c"), "bench_edge": Color("2a1d15"), "legs": Color("1f2427"),
	"floor_a": Color("2c2620"), "floor_b": Color("201b17"),
	"mat": Color("1b2224"), "mat_inner": Color("222c2e"), "mat_ring": Color("8c7a46"),
	"wall": Color("344246"), "wall_side": Color("2d393c"), "skirting": Color("1d2325"),
	"board": Color("273133"), "board_hole": Color("161c1e"), "shelf": Color("3b2c21"),
	"box_a": Color("5b4a39"), "box_b": Color("2f4358"), "box_c": Color("4d3b30"), "box_d": Color("5a302c"),
	"box_e": Color("5f5341"), "box_label": Color("8d897e"),
	"window_frame": Color("56605f"), "window_sky": Color("22324d"), "window_hills": Color("17241f"),
	"poster": Color("161c22"), "poster_text": Color("c5f04a"), "clock_face": Color("9aa3a0"),
	"tool_red": Color("8e3d35"), "tool_blue": Color("35587d"), "tool_green": Color("5c7d2f"),
	"tool_amber": Color("8f6526"), "tool_violet": Color("52487a"), "steel": Color("7d858f"),
	"lamp_body": Color("8a6a1c"), "stool": Color("332c40"), "crate": Color("4a382a"),
}

static var _mats := {}


static func mat(color: Color, rough := 0.6, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var key := "%s/%.2f/%.2f/%.2f" % [color.to_html(), rough, metal, emit]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if emit > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = emit
		_mats[key] = m
	return _mats[key]


static func node(parent: Node3D, name := "", pos := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	if name != "":
		n.name = name
	n.position = pos
	if parent:
		parent.add_child(n)
	return n


static func mesh(parent: Node3D, m: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.material_override = material
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh(parent, b, pos, material)


## Box given by its two corners.
static func span(parent: Node3D, a: Vector3, b: Vector3, material: Material) -> MeshInstance3D:
	return box(parent, (b - a).abs(), (a + b) * 0.5, material)


static func cyl(parent: Node3D, r: float, h: float, pos: Vector3, axis: String, material: Material, sides := 20) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	var mi := mesh(parent, c, pos, material)
	if axis == "x":
		mi.rotation.z = PI / 2
	elif axis == "z":
		mi.rotation.x = PI / 2
	return mi


static func ring(parent: Node3D, r0: float, r1: float, pos: Vector3, axis: String, material: Material) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r0
	t.outer_radius = r1
	t.rings = 24
	t.ring_segments = 6
	var mi := mesh(parent, t, pos, material)
	if axis == "x":
		mi.rotation.z = PI / 2
	elif axis == "z":
		mi.rotation.x = PI / 2
	return mi


static func text3d(parent: Node3D, text: String, pos: Vector3, h: float, color: Color, rot := Vector3.ZERO) -> Label3D:
	var l := Label3D.new()
	l.text = text
	UI.load_fonts()
	l.font = UI.font_title
	l.font_size = 48
	l.pixel_size = h / 48.0
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.rotation = rot
	l.shaded = false
	parent.add_child(l)
	return l


## A fan whose rotor spins around the local Z of the returned node (set by `axis`). The rotor is named "Fan".
static func fan(parent: Node3D, center: Vector3, r: float, thick: float, axis: Vector3, color: Color, frame := true, rgb := Color(0, 0, 0, 0)) -> Node3D:
	var f := node(parent, "", center)
	if axis.abs() == Vector3.RIGHT:
		f.rotation.y = PI / 2
	elif axis.abs() == Vector3.UP:
		f.rotation.x = -PI / 2
	if frame:
		var fm := mat(color.darkened(0.35), 0.5)
		var s := r * 2.0 + 0.006
		for side in [[0.0, s / 2 - 0.004, s, 0.008], [0.0, -s / 2 + 0.004, s, 0.008], [s / 2 - 0.004, 0.0, 0.008, s], [-s / 2 + 0.004, 0.0, 0.008, s]]:
			box(f, Vector3(side[2], side[3], thick), Vector3(side[0], side[1], 0), fm)
		ring(f, r * 0.98, r * 1.06, Vector3(0, 0, thick * 0.45), "z", fm)
		for k in 3:
			var st := box(f, Vector3(r * 2.0, 0.004, 0.003), Vector3(0, 0, -thick * 0.45), fm)
			st.rotation.z = k * PI / 3
	if rgb.a > 0.0:
		var led := ring(f, r * 0.9, r * 0.98, Vector3(0, 0, thick * 0.5), "z", mat(rgb, 0.3, 0.0, 0.0))
		led.set_meta("led", rgb)
	var rotor := node(f, "Fan")
	rotor.set_meta("fan", r)
	var bm := mat(color, 0.35, 0.1)
	cyl(rotor, r * 0.3, thick * 0.7, Vector3.ZERO, "z", bm, 16)
	cyl(rotor, r * 0.18, thick * 0.75, Vector3.ZERO, "z", mat(color.lightened(0.45), 0.3, 0.3), 16)
	for k in 7:
		var a := k * TAU / 7.0
		var hold := node(rotor)
		hold.rotation.z = a
		var blade := box(hold, Vector3(r * 0.66, r * 0.42, 0.0025), Vector3(r * 0.6, 0, 0), bm)
		blade.rotation = Vector3(0.45, 0, 0.3)
	return f


## Tube through the points (Catmull-Rom), used for cables and pipes.
static func tube(parent: Node3D, pts: Array, r: float, material: Material, sides := 6, steps := 10) -> MeshInstance3D:
	var path: Array = []
	for i in pts.size() - 1:
		var p0: Vector3 = pts[maxi(0, i - 1)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(pts.size() - 1, i + 2)]
		for s in steps:
			var t := float(s) / steps
			path.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	path.append(pts[-1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i in path.size():
		var dir: Vector3 = (path[mini(path.size() - 1, i + 1)] - path[maxi(0, i - 1)]).normalized()
		var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := dir.cross(u)
		var ringv: Array = []
		for k in sides:
			var a := k * TAU / sides
			ringv.append(u * cos(a) + v * sin(a))
		rings.append(ringv)
	for i in path.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			for idx in [[i, k], [i + 1, k], [i + 1, k2], [i, k], [i + 1, k2], [i, k2]]:
				var n: Vector3 = rings[idx[0]][idx[1]]
				st.set_normal(n)
				st.add_vertex(path[idx[0]] + n * r)
	st.index()
	return mesh(parent, st.commit(), Vector3.ZERO, material)


## Screw head with a cross slot, axis along its local Z (pointing out of the surface).
static func screw(parent: Node3D, pos: Vector3, axis: Vector3, r := 0.0045, color := Color("b9c0ca")) -> Node3D:
	var s := node(parent, "", pos)
	s.basis = Basis.looking_at(-axis, Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT)
	var m := mat(color, 0.3, 0.85)
	cyl(s, r, r * 0.6, Vector3.ZERO, "z", m, 12)
	var dark := mat(Color("3a404a"), 0.5, 0.4)
	box(s, Vector3(r * 1.3, r * 0.28, r * 0.2), Vector3(0, 0, r * 0.3), dark)
	box(s, Vector3(r * 0.28, r * 1.3, r * 0.2), Vector3(0, 0, r * 0.3), dark)
	cyl(s, r * 0.45, r * 1.6, Vector3(0, 0, -r * 1.0), "z", m, 8)
	return s


# ---------------------------------------------------------------- parts

static func part(cat: String, id: String, p: Dictionary, pc: Dictionary) -> Node3D:
	var flags: Dictionary = (pc.get("flags", {}) as Dictionary).get(cat, {})
	var root := Node3D.new()
	root.name = cat
	match cat:
		"case":
			_case(root, p, flags)
		"mb":
			_mb(root, p)
		"cpu":
			_cpu(root, p)
		"cool":
			_cooler(root, p)
		"ram":
			_ram(root, p, flags)
		"gpu":
			_gpu(root, id, p)
		"sto":
			_sto(root, id, p)
		"psu":
			_psu(root, id, p, flags)
	return root


static func _color_of(p: Dictionary, fallback: Color) -> Color:
	var c = p.get("color", null)
	if c is Color:
		return c
	if c is String and c != "":
		return Color.from_string(c, fallback)
	return fallback


static func _case(n: Node3D, p: Dictionary, flags: Dictionary) -> void:
	var col := _color_of(p, Color("262a33"))
	var light := col.get_luminance() > 0.5
	var steel := mat(col, 0.4, 0.35)
	var inner := mat(col.lerp(Color("8a919e"), 0.12 if light else 0.18), 0.62, 0.25)
	var dark := mat(col.darkened(0.45), 0.5, 0.2)
	var rgb: bool = bool(p.get("rgb", false))
	var led := Color("35b7ff") if rgb else Color(0, 0, 0, 0)
	# motherboard tray with rubber grommets for the cables
	span(n, Vector3(-0.22, 0.0, -0.106), Vector3(0.22, 0.48, -0.098), inner)
	for g in [Vector3(-0.062, 0.33, -0.097), Vector3(-0.062, 0.18, -0.097), Vector3(0.155, 0.459, -0.097)]:
		var horiz: bool = g.y > 0.4
		box(n, Vector3(0.04 if horiz else 0.014, 0.014 if horiz else 0.07, 0.004), g, mat(Color("101216"), 0.9))
	# floor, ceiling (hidden in close-ups), feet
	span(n, Vector3(-0.22, 0.0, -0.106), Vector3(0.22, 0.012, 0.11), steel)
	var top := node(n, "wall_top")
	span(top, Vector3(-0.22, 0.468, -0.106), Vector3(0.22, 0.48, 0.11), steel)
	for x in [-0.18, 0.18]:
		for z in [-0.07, 0.075]:
			cyl(n, 0.017, 0.012, Vector3(x, -0.004, z), "y", dark, 12)
	for k in 7:
		span(top, Vector3(-0.19 + k * 0.022, 0.479, -0.06), Vector3(-0.175 + k * 0.022, 0.4815, 0.07), dark)
	# rear wall, cut out for the I/O ports and the expansion slots
	for r in [[0.012, 0.19, -0.106, 0.11], [0.19, 0.3, 0.035, 0.11], [0.19, 0.3, -0.106, -0.096], [0.3, 0.33, -0.106, 0.11], [0.33, 0.45, -0.025, 0.11], [0.45, 0.468, -0.106, 0.11]]:
		span(n, Vector3(0.214, r[0], r[2]), Vector3(0.222, r[1], r[3]), steel)
	for y in [0.284, 0.265, 0.246]:
		span(n, Vector3(0.214, y - 0.0082, -0.09), Vector3(0.217, y + 0.0082, 0.03), inner)
	for i in 2:
		var cover := node(n, "cover%d" % i, Vector3(0.213, COVER_Y[i], -0.028))
		box(cover, Vector3(0.004, 0.0164, 0.118), Vector3.ZERO, mat(Color("9aa3b0"), 0.35, 0.8))
		for h in 5:
			box(cover, Vector3(0.0045, 0.006, 0.008), Vector3(0, 0, -0.038 + h * 0.019), dark)
		screw(cover, Vector3(-0.004, 0.0, 0.05), Vector3.LEFT)
	span(n, Vector3(0.214, 0.19, -0.096), Vector3(0.217, 0.198, 0.035), inner)
	# front: wall, plastic front panel, intake fans
	var front := node(n, "wall_front")
	span(front, Vector3(-0.222, 0.012, -0.106), Vector3(-0.214, 0.468, 0.11), steel)
	span(front, Vector3(-0.238, 0.016, -0.096), Vector3(-0.222, 0.466, 0.108), dark)
	if rgb:
		var strip := span(front, Vector3(-0.2395, 0.05, 0.088), Vector3(-0.237, 0.43, 0.094), mat(led, 0.3))
		strip.set_meta("led", led)
	for y in [0.335, 0.2]:
		fan(n, Vector3(-0.198, y, 0.0), 0.058, 0.024, Vector3.RIGHT, Color("2f3440"), true, led)
	fan(n, Vector3(0.198, 0.392, 0.038), 0.052, 0.024, Vector3.RIGHT, Color("2f3440"), true, led)
	# power button with a LED and two USB ports on top
	cyl(top, 0.012, 0.006, Vector3(-0.19, 0.482, 0.07), "y", mat(Color("c6ccd6"), 0.3, 0.8))
	var pled := cyl(top, 0.004, 0.007, Vector3(-0.165, 0.482, 0.07), "y", mat(Color("5fd4ff"), 0.3))
	pled.set_meta("led", Color("5fd4ff"))
	for x in [-0.14, -0.12]:
		box(top, Vector3(0.012, 0.004, 0.006), Vector3(x, 0.481, 0.07), mat(Color("1b6fd1"), 0.5))
	# drive cage at the bottom front: a tall back rail, a low front lip and a tray
	span(n, Vector3(-0.214, 0.012, -0.065), Vector3(-0.055, 0.062, -0.059), inner)
	span(n, Vector3(-0.214, 0.012, 0.056), Vector3(-0.055, 0.02, 0.062), inner)
	for x in [-0.21, -0.059]:
		span(n, Vector3(x - 0.003, 0.012, 0.052), Vector3(x + 0.003, 0.038, 0.062), inner)
	for k in 4:
		cyl(n, 0.004, 0.008, Vector3(-0.19 + k * 0.035, 0.04, -0.06), "z", dark, 8)
	span(n, Vector3(-0.214, 0.012, -0.059), Vector3(-0.058, 0.018, 0.056), inner)
	# PSU rails and the bottom dust filter
	span(n, Vector3(0.05, 0.012, -0.08), Vector3(0.214, 0.014, 0.075), dark)
	var filt := node(n, "filter", Vector3(0.13, -0.002, 0.0))
	box(filt, Vector3(0.15, 0.003, 0.13), Vector3.ZERO, mat(Color("15171c"), 0.8))
	for k in 9:
		box(filt, Vector3(0.002, 0.004, 0.13), Vector3(-0.064 + k * 0.016, 0, 0), dark)
	# glass side panel (closed only when flags.panel)
	var panel := node(n, "PANEL", Vector3(0, 0, 0.113))
	side_panel(panel, col, bool(p.get("glass", true)))
	panel.visible = bool(flags.get("panel", false))


static func side_panel(parent: Node3D, col: Color, glass: bool) -> void:
	var frame := mat(col, 0.4, 0.35)
	var pane := mat(Color(0.55, 0.68, 0.8, 0.16), 0.08, 0.5) if glass else mat(col.lightened(0.04), 0.45, 0.4)
	span(parent, Vector3(-0.214, 0.02, -0.002), Vector3(0.214, 0.46, 0.0), pane)
	for r in [[Vector3(-0.22, 0.006, -0.003), Vector3(0.222, 0.022, 0.003)], [Vector3(-0.22, 0.458, -0.003), Vector3(0.222, 0.474, 0.003)],
			[Vector3(-0.22, 0.006, -0.003), Vector3(-0.206, 0.474, 0.003)], [Vector3(0.206, 0.006, -0.003), Vector3(0.222, 0.474, 0.003)]]:
		span(parent, r[0], r[1], frame)
	for y in [0.13, 0.35]:
		var t := node(parent, "thumb%d" % (1 if y > 0.2 else 0), Vector3(0.227, y, -0.004))
		cyl(t, 0.011, 0.012, Vector3.ZERO, "x", mat(Color("cfd4dc"), 0.3, 0.85), 14)
		box(t, Vector3(0.013, 0.004, 0.018), Vector3.ZERO, mat(Color("59606c"), 0.4, 0.6))


static func _board_colors(p: Dictionary) -> Array:
	var brand: String = str(p.get("brand", ""))
	if brand == "ASUS":
		return [Color("161b26"), Color("2b66c9")]
	if brand == "MSI":
		return [Color("191919"), Color("c23a34")]
	if brand == "Gigabyte":
		return [Color("17222b"), Color("e0902c")]
	if brand == "ASRock":
		return [Color("10271d"), Color("7ea5b8")]
	return [Color("123524"), Color("3c7ac4")]


static func _mb(n: Node3D, p: Dictionary) -> void:
	var cols := _board_colors(p)
	var matx: bool = str(p.get("form", "ATX")) == "mATX"
	var y0 := 0.196 if matx else 0.142
	var pga: bool = str(p.get("socket", "")) in Data.PGA_SOCKETS
	var pcb := mat(cols[0], 0.55, 0.15)
	var trace := mat((cols[0] as Color).lightened(0.14), 0.45, 0.35)
	var black := mat(Color("15161a"), 0.55)
	var gold := mat(Color("d9b25a"), 0.3, 0.9)
	var alu := mat(Color("8c939f"), 0.32, 0.85)
	var accent := mat(cols[1], 0.35, 0.55)
	span(n, Vector3(-0.047, y0, MB_Z - 0.0022), Vector3(0.2, 0.45, MB_Z), pcb)
	for k in 9:
		span(n, Vector3(0.005 + k * 0.004, y0 + 0.012, MB_Z), Vector3(0.0062 + k * 0.004, 0.228, MB_Z + 0.0003), trace)
		span(n, Vector3(0.13, 0.258 + k * 0.004, MB_Z), Vector3(0.19, 0.259 + k * 0.004, MB_Z + 0.0003), trace)
	for hx in HOLES_X:
		for row in ([0, 1, 2] if matx else [0, 1, 3]):
			var hy: float = HOLES_Y[row]
			ring(n, 0.0028, 0.0048, Vector3(hx, hy, MB_Z + 0.0002), "z", gold)
			cyl(n, 0.0028, 0.001, Vector3(hx, hy, MB_Z), "z", black, 10)
	# CPU socket: base plate, contact field, lever and (LGA) load plate
	box(n, Vector3(0.052, 0.052, 0.004), SOCKET + Vector3(0, 0, 0.002), mat(Color("c9c2a8") if pga else Color("3b3f47"), 0.5, 0.2))
	box(n, Vector3(0.039, 0.039, 0.0012), SOCKET + Vector3(0, 0, 0.0045), mat(Color("e8e1c6") if pga else Color("20232a"), 0.6))
	for i in 9:
		for j in 9:
			if absi(i - 4) < 2 and absi(j - 4) < 2:
				continue
			box(n, Vector3(0.0016, 0.0016, 0.0005), SOCKET + Vector3((i - 4) * 0.0038, (j - 4) * 0.0038, 0.0052), black if pga else gold)
	# corner triangle: the key the CPU has to match
	for k in 3:
		box(n, Vector3(0.0046 - k * 0.0012, 0.0013, 0.0006), SOCKET + Vector3(-0.0215 + k * 0.0006, -0.0222 + k * 0.0013, 0.0046), mat(Color("ffd23f"), 0.4, 0.5))
	var lever := node(n, "lever", LEVER_PIVOT)
	socket_lever(lever)
	if not pga:
		var plate := node(n, "plate", PLATE_PIVOT)
		load_plate(plate)
	# power stage: chokes and heatsinks around the socket
	for k in 6:
		box(n, Vector3(0.0095, 0.0095, 0.007), Vector3(0.138, 0.342 + k * 0.014, MB_Z + 0.0035), mat(Color("23262d"), 0.5, 0.5))
	span(n, Vector3(0.146, 0.33, MB_Z), Vector3(0.162, 0.428, MB_Z + 0.02), alu)
	for k in 7:
		span(n, Vector3(0.146, 0.334 + k * 0.014, MB_Z + 0.02), Vector3(0.162, 0.34 + k * 0.014, MB_Z + 0.026), alu)
	span(n, Vector3(0.074, 0.408, MB_Z), Vector3(0.13, 0.428, MB_Z + 0.022), alu)
	span(n, Vector3(0.078, 0.428, MB_Z), Vector3(0.126, 0.431, MB_Z + 0.018), accent)
	# rear I/O: shroud on top of the port stack
	span(n, Vector3(0.166, 0.326, MB_Z), Vector3(0.198, 0.44, MB_Z + 0.03), black)
	span(n, Vector3(0.168, 0.34, MB_Z + 0.03), Vector3(0.188, 0.43, MB_Z + 0.032), accent)
	for k in 6:
		var y := 0.332 + k * 0.018
		var pc := Color("1b6fd1") if k < 2 else (Color("c2372f") if k == 2 else Color("9aa3b0"))
		span(n, Vector3(0.196, y, MB_Z + 0.004), Vector3(0.212, y + 0.012, MB_Z + 0.022), mat(pc, 0.4, 0.6))
	# memory slots with their latches
	for i in 4:
		var x: float = RAM_X[i]
		span(n, Vector3(x - 0.0034, RAM_Y0 + 0.004, MB_Z), Vector3(x + 0.0034, RAM_Y1 - 0.004, MB_Z + 0.007), mat(Color("2a2d35") if i % 2 == 0 else Color("4a4f5b"), 0.5))
		span(n, Vector3(x - 0.0006, RAM_Y0 + 0.008, MB_Z + 0.007), Vector3(x + 0.0006, RAM_Y1 - 0.008, MB_Z + 0.0072), black)
		for top in [true, false]:
			var lt := node(n, "latch_%s%d" % ["t" if top else "b", i], Vector3(x, RAM_Y1 if top else RAM_Y0, MB_Z + 0.006))
			ram_latch(lt, top)
	text3d(n, "A1 A2 B1 B2", Vector3(0.035, 0.29, MB_Z + 0.001), 0.0062, Color(1, 1, 1, 0.75))
	# PCIe x16 slot with its latch, a short slot below
	span(n, Vector3(0.028, PCIE.y - 0.004, MB_Z), Vector3(0.122, PCIE.y + 0.004, MB_Z + 0.011), black)
	span(n, Vector3(0.028, PCIE.y - 0.0048, MB_Z), Vector3(0.122, PCIE.y - 0.004, MB_Z + 0.009), alu)
	var latch := node(n, "pcie_latch", PCIE_LATCH)
	pcie_latch(latch)
	span(n, Vector3(0.09, 0.19, MB_Z), Vector3(0.122, 0.197, MB_Z + 0.01), black)
	# M.2 socket and its heatsink
	span(n, Vector3(0.128, M2.y - 0.012, MB_Z), Vector3(0.136, M2.y + 0.012, MB_Z + 0.006), black)
	var sink := node(n, "m2sink", M2 + Vector3(0, 0, 0.006))
	m2_sink(sink, cols[1])
	# chipset heatsink
	span(n, Vector3(0.012, 0.19, MB_Z), Vector3(0.07, 0.228 if matx else 0.222, MB_Z + 0.012), alu)
	span(n, Vector3(0.018, 0.198, MB_Z + 0.012), Vector3(0.064, 0.214, MB_Z + 0.0135), accent)
	text3d(n, str(p.get("brand", "PC")), Vector3(0.041, 0.206, MB_Z + 0.014), 0.011, Color.WHITE)
	# capacitors
	for c in [Vector2(0.07, 0.336), Vector2(0.07, 0.35), Vector2(0.07, 0.364), Vector2(0.092, 0.326), Vector2(0.106, 0.326), Vector2(0.12, 0.326), Vector2(0.135, 0.428), Vector2(0.15, 0.215), Vector2(0.165, 0.215), Vector2(0.18, 0.215), Vector2(0.15, 0.231)]:
		cyl(n, 0.0042, 0.011, Vector3(c.x, c.y, MB_Z + 0.0055), "z", mat(Color("2b2f37"), 0.35, 0.5), 10)
		cyl(n, 0.0034, 0.001, Vector3(c.x, c.y, MB_Z + 0.0113), "z", alu, 10)
	# connectors: 24-pin, CPU power, fan headers, front panel, SATA, battery
	span(n, ATX + Vector3(-0.008, -0.028, -0.008), ATX + Vector3(0.006, 0.028, 0.006), mat(Color("e9e4d4"), 0.55))
	for i in 12:
		for j in 2:
			box(n, Vector3(0.0026, 0.0028, 0.001), ATX + Vector3(-0.0045 + j * 0.0052, -0.0242 + i * 0.0044, 0.0062), black)
	span(n, EPS + Vector3(-0.012, -0.006, -0.008), EPS + Vector3(0.012, 0.006, 0.006), black)
	for i in 4:
		for j in 2:
			box(n, Vector3(0.0034, 0.0034, 0.001), EPS + Vector3(-0.0078 + i * 0.0052, -0.0027 + j * 0.0054, 0.0062), gold)
	for h in [FAN_CPU, FAN_SYS]:
		box(n, Vector3(0.012, 0.0045, 0.004), h + Vector3(0, 0, -0.004), mat(Color("f2f2ee"), 0.6))
		for i in 4:
			box(n, Vector3(0.0009, 0.0009, 0.007), h + Vector3(-0.0042 + i * 0.0028, 0, -0.001), gold)
	text3d(n, "CPU_FAN", FAN_CPU + Vector3(0, -0.0075, -0.005), 0.0052, Color(1, 1, 1, 0.9))
	text3d(n, "SYS_FAN", FAN_SYS + Vector3(0, -0.0075, -0.005), 0.0052, Color(1, 1, 1, 0.9))
	var fy: float = 0.212 if matx else FRONT.y
	for i in 5:
		for j in 2:
			box(n, Vector3(0.0012, 0.0012, 0.007), Vector3(FRONT.x - 0.0064 + i * 0.0032, fy - 0.0018 + j * 0.0036, MB_Z + 0.0035), gold)
	box(n, Vector3(0.019, 0.01, 0.002), Vector3(FRONT.x, fy, MB_Z + 0.001), black)
	for k in 3:
		span(n, SATA + Vector3(-0.01, -0.016 + k * 0.012, -0.008), SATA + Vector3(0.004, -0.007 + k * 0.012, 0.002), black)
	cyl(n, 0.01, 0.0035, Vector3(0.102, 0.212, MB_Z + 0.0018), "z", mat(Color("d5d9e0"), 0.25, 0.9), 18)


static func socket_lever(parent: Node3D) -> void:
	var steel := mat(Color("cfd5de"), 0.25, 0.95)
	box(parent, Vector3(0.0032, 0.05, 0.003), Vector3(0, 0.025, 0.002), steel)
	box(parent, Vector3(0.012, 0.0032, 0.0032), Vector3(0.004, 0.05, 0.002), steel)
	cyl(parent, 0.0028, 0.008, Vector3(-0.002, 0.0, 0.0), "x", steel, 8)


static func load_plate(parent: Node3D) -> void:
	var steel := mat(Color("a9b0bb"), 0.3, 0.9)
	for r in [[0.0, -0.002, 0.05, 0.006], [0.0, -0.052, 0.05, 0.006], [-0.023, -0.027, 0.0055, 0.05], [0.023, -0.027, 0.0055, 0.05]]:
		box(parent, Vector3(r[2], r[3], 0.002), Vector3(r[0], r[1], 0.0075), steel)
	box(parent, Vector3(0.012, 0.006, 0.0022), Vector3(0, -0.056, 0.0065), steel)


static func ram_latch(parent: Node3D, top: bool) -> void:
	var m := mat(Color("e8ebf0"), 0.5)
	var d := 1.0 if top else -1.0
	box(parent, Vector3(0.008, 0.006, 0.012), Vector3(0, d * 0.002, 0.004), m)
	box(parent, Vector3(0.008, 0.01, 0.005), Vector3(0, d * 0.006, 0.01), m)


static func pcie_latch(parent: Node3D) -> void:
	var m := mat(Color("e8ebf0"), 0.5)
	box(parent, Vector3(0.01, 0.008, 0.006), Vector3(0, 0, 0.002), m)
	box(parent, Vector3(0.006, 0.012, 0.004), Vector3(-0.004, -0.006, 0.005), m)


static func m2_sink(parent: Node3D, accent: Color) -> void:
	box(parent, Vector3(0.082, 0.024, 0.004), Vector3.ZERO, mat(Color("737a86"), 0.3, 0.85))
	for k in 4:
		box(parent, Vector3(0.072, 0.0022, 0.0025), Vector3(-0.002, -0.0078 + k * 0.0052, 0.003), mat(Color("5d636e"), 0.3, 0.85))
	box(parent, Vector3(0.02, 0.004, 0.001), Vector3(-0.022, 0, 0.0048), mat(accent, 0.35, 0.5))
	screw(parent, Vector3(-0.036, 0, 0.0028), Vector3.BACK, 0.0032)


static func cpu_z0(p: Dictionary) -> float:
	return MB_Z + (0.0087 if str(p.get("socket", "")) in Data.PGA_SOCKETS else 0.005)


static func _cpu(n: Node3D, p: Dictionary) -> void:
	var z0 := cpu_z0(p)
	var c := Vector3(SOCKET.x, SOCKET.y, z0)
	var intel: bool = str(p.get("brand", "")) == "Intel"
	box(n, Vector3(0.0375, 0.0375, 0.0012), c + Vector3(0, 0, -0.0006), mat(Color("1f6b3a") if intel else Color("2a5f46"), 0.5, 0.2))
	var alu := mat(Color("c6cbd3"), 0.28, 0.92)
	box(n, Vector3(0.033, 0.03, 0.0016), c + Vector3(0, 0, 0.0008), alu)
	box(n, Vector3(0.028, 0.028, 0.0018), c + Vector3(0, 0, 0.0025), alu)
	text3d(n, "Core" if intel else "RYZEN", c + Vector3(0, 0.0035, 0.0035), 0.005, Color("3d434d"))
	text3d(n, str(p.get("socket", "")), c + Vector3(0, -0.0045, 0.0035), 0.0038, Color("3d434d"))
	var gold := mat(Color("ffd23f"), 0.35, 0.6)
	for k in 3:
		box(n, Vector3(0.004 - k * 0.0011, 0.0011, 0.0004), c + Vector3(-0.0163 + k * 0.00055, -0.017 + k * 0.0011, 0.0001), gold)
	if str(p.get("socket", "")) in Data.PGA_SOCKETS:
		for i in 7:
			for j in 7:
				box(n, Vector3(0.001, 0.001, 0.0026), c + Vector3((i - 3) * 0.0048, (j - 3) * 0.0048, -0.0025), gold)
	else:
		for i in 6:
			box(n, Vector3(0.0025, 0.0015, 0.001), c + Vector3(-0.012 + i * 0.0048, 0.0168, 0.0001), gold)


static func _cooler(n: Node3D, p: Dictionary) -> void:
	var kind: String = str(p.get("kind", "tower"))
	var col := _color_of(p, Color("2f3440"))
	var base_z := SOCKET.z + 0.012
	var s := Vector3(SOCKET.x, SOCKET.y, 0.0)
	var copper := mat(Color("c97f49"), 0.3, 0.9)
	var alu := mat(Color("b9c0ca"), 0.32, 0.9)
	var black := mat(Color("1b1d22"), 0.5)
	# mounting bracket with four screws where cpu3d.gd expects them
	for y in [-0.037, 0.037]:
		span(n, Vector3(s.x - 0.043, s.y + y - 0.004, MB_Z + 0.02), Vector3(s.x + 0.043, s.y + y + 0.004, MB_Z + 0.024), black)
	for x in [-0.037, 0.037]:
		for y in [-0.037, 0.037]:
			screw(n, Vector3(s.x + x, s.y + y, MB_Z + 0.027), Vector3.BACK, 0.0052)
	match kind:
		"stock":
			cyl(n, 0.018, 0.006, Vector3(s.x, s.y, base_z + 0.003), "z", copper if str(p.get("brand", "")) == "AMD" else alu)
			cyl(n, 0.012, 0.024, Vector3(s.x, s.y, base_z + 0.016), "z", alu, 12)
			for k in 20:
				var h := node(n, "", Vector3(s.x, s.y, base_z + 0.018))
				h.rotation.z = k * TAU / 20.0
				box(h, Vector3(0.03, 0.0022, 0.026), Vector3(0.026, 0, 0), alu)
			fan(n, Vector3(s.x, s.y, base_z + 0.044), 0.038, 0.018, Vector3.BACK, Color("23262d"), true)
		"aio":
			cyl(n, 0.034, 0.03, Vector3(s.x, s.y, base_z + 0.015), "z", mat(col, 0.35, 0.4), 28)
			cyl(n, 0.018, 0.004, Vector3(s.x, s.y, base_z + 0.001), "z", copper)
			var led := ring(n, 0.022, 0.029, Vector3(s.x, s.y, base_z + 0.031), "z", mat(Color("35b7ff"), 0.3))
			led.set_meta("led", Color("35b7ff"))
			text3d(n, str(p.get("brand", "AIO")), Vector3(s.x, s.y, base_z + 0.0312), 0.007, Color.WHITE)
			# radiator under the roof with fans below, two hoses from the pump
			var size := 360 if str(p.get("id", "")).contains("360") else 240
			var x1 := 0.165
			var x0 := x1 - size / 1000.0
			span(n, Vector3(x0, 0.446, -0.058), Vector3(x1, 0.466, 0.06), mat(col.darkened(0.2), 0.4, 0.5))
			var count := 3 if size > 300 else 2
			for i in count:
				var fx := x0 + (x1 - x0) * (i + 0.5) / count
				fan(n, Vector3(fx, 0.434, 0.001), minf(0.056, (x1 - x0) / count * 0.46), 0.022, Vector3.UP, Color("2b2f38"), true, Color("35b7ff"))
			for side in [-1.0, 1.0]:
				tube(n, [Vector3(s.x - 0.026, s.y + side * 0.014, base_z + 0.02), Vector3(s.x - 0.07, s.y + side * 0.012, base_z + 0.05),
					Vector3(x0 + 0.02, 0.41, 0.02 + side * 0.02), Vector3(x0 + 0.012, 0.448, 0.02 + side * 0.02)], 0.0075, black, 8)
		_:
			var dual := kind == "dual"
			box(n, Vector3(0.04, 0.04, 0.006), Vector3(s.x, s.y, base_z + 0.003), copper)
			box(n, Vector3(0.03, 0.03, 0.01), Vector3(s.x, s.y, base_z + 0.011), alu)
			var stacks: Array = [Vector2(-0.047, -0.02), Vector2(0.008, 0.046)] if dual else [Vector2(-0.018, 0.03)]
			for st_x in stacks:
				for k in 17:
					var z := -0.047 + k * 0.0062
					span(n, Vector3(s.x + st_x.x, s.y - 0.06, z), Vector3(s.x + st_x.y, s.y + 0.06, z + 0.0016), alu)
				span(n, Vector3(s.x + st_x.x - 0.001, s.y - 0.062, 0.058), Vector3(s.x + st_x.y + 0.001, s.y + 0.062, 0.064), mat(col, 0.35, 0.5))
				for y in [-0.036, -0.012, 0.012, 0.036]:
					cyl(n, 0.0033, 0.13, Vector3(s.x + (st_x.x + st_x.y) * 0.5, s.y + y, 0.0), "z", copper, 8)
			text3d(n, str(p.get("brand", "")), Vector3(s.x + (0.0 if dual else 0.006), s.y, 0.0645), 0.01, Color.WHITE, Vector3(0, 0, PI / 2))
			var fx := s.x - 0.006 if dual else s.x - 0.031
			fan(n, Vector3(fx, s.y, 0.006), 0.056, 0.025, Vector3.RIGHT, col.lightened(0.12), true)


static func ram_stick(parent: Node3D, p: Dictionary, x: float) -> Node3D:
	var st := node(parent, "", Vector3(x, (RAM_Y0 + RAM_Y1) * 0.5, MB_Z))
	var h := (RAM_Y1 - RAM_Y0) * 0.5 - 0.002
	var rgb: bool = bool(p.get("rgb", false))
	var spread := mat(Color("23262e") if rgb or int(p.get("gb", 8)) >= 16 else Color("12633a"), 0.35, 0.55)
	span(st, Vector3(-0.0006, -h, 0.0042), Vector3(0.0006, h, 0.031), mat(Color("12452c"), 0.6))
	for i in 22:
		var y := -h + 0.004 + i * (h * 2.0 - 0.008) / 21.0
		if i != 9:
			span(st, Vector3(-0.001, y - 0.002, 0.0043), Vector3(0.001, y + 0.0018, 0.008), mat(Color("d9b25a"), 0.3, 0.9))
	span(st, Vector3(-0.0026, -h + 0.002, 0.01), Vector3(0.0026, h - 0.002, 0.033), spread)
	for i in 4:
		span(st, Vector3(-0.0028, -h + 0.012 + i * 0.033, 0.014), Vector3(0.0028, -h + 0.026 + i * 0.033, 0.028), mat(Color("3a3f49"), 0.4, 0.5))
	if rgb:
		var bar := span(st, Vector3(-0.0027, -h + 0.004, 0.033), Vector3(0.0027, h - 0.004, 0.0375), mat(Color("ff4fa0"), 0.4))
		bar.set_meta("led", Color("ff4fa0"))
	text3d(st, "%dGB" % (int(p.get("gb", 8)) / 2), Vector3(0.0031, 0.012, 0.021), 0.009, Color.WHITE, Vector3(0, PI / 2, PI / 2))
	return st


static func _ram(n: Node3D, p: Dictionary, flags: Dictionary) -> void:
	var count: int = int(p.get("sticks", 2))
	var slots: Array = [1, 3] if bool(flags.get("dual", count > 1)) else [0, 1]
	if count == 1:
		slots = [1]
	for i in slots.size():
		ram_stick(n, p, RAM_X[slots[i]]).name = "stick%d" % i


static func gpu_length(p: Dictionary) -> float:
	var l := float(p.get("length", 270))
	if l > 100.0:
		l /= 1000.0
	elif l > 1.0:
		l /= 100.0
	return clampf(l, 0.17, 0.34)


## The card's power socket, placed as the models put it (their length follows the number of fans).
static func gpu_power_at(p: Dictionary) -> Vector3:
	var fans := int(p.get("fans", 0))
	if fans <= 0:
		var tdp := int(p.get("tdp", 120))
		fans = 1 if tdp < 90 else (2 if tdp < 230 else 3)
	var model_length: float = [0.178, 0.240, 0.310][clampi(fans, 1, 3) - 1]
	return Vector3(maxf(0.0, 0.242 - model_length), 0.254, 0.024)


static func _gpu(n: Node3D, id: String, p: Dictionary) -> void:
	var len := gpu_length(p)
	var x1 := 0.206
	var x0 := x1 - len
	var nv := id.begins_with("NVIDIA")
	var shroud := mat(Color("262a33") if nv else Color("2a2326"), 0.35, 0.45)
	var accent := Color("76b900") if nv else (Color("e0342b") if id.begins_with("AMD") else Color("2f8cff"))
	var alu := mat(Color("aeb5bf"), 0.32, 0.9)
	var gold := mat(Color("d9b25a"), 0.3, 0.9)
	# board with the edge connector, backplate on top
	span(n, Vector3(x0 + 0.004, 0.2465, MB_Z + 0.012), Vector3(x1, 0.2485, 0.026), mat(Color("14201a"), 0.5, 0.2))
	span(n, Vector3(0.03, 0.2462, MB_Z + 0.004), Vector3(0.118, 0.2488, MB_Z + 0.012), gold)
	span(n, Vector3(x0, 0.2492, MB_Z + 0.014), Vector3(x1 - 0.008, 0.253, 0.028), mat(Color("31353f"), 0.3, 0.7))
	span(n, Vector3(x0 + 0.03, 0.253, -0.03), Vector3(x0 + 0.1, 0.2535, -0.012), mat(accent, 0.4, 0.3))
	text3d(n, Data.short_name(id), Vector3((x0 + x1) * 0.5, 0.2538, -0.001), 0.014, Color(1, 1, 1, 0.85), Vector3(-PI / 2, 0, 0))
	# heatsink: a fin pack you can see from the side
	var fins := int(len / 0.0075)
	for k in fins:
		var x := x0 + 0.006 + k * (len - 0.014) / maxf(1.0, fins - 1.0)
		span(n, Vector3(x, 0.217, MB_Z + 0.016), Vector3(x + 0.0022, 0.2463, 0.019), alu)
	for y in [0.226, 0.238]:
		cyl(n, 0.0035, len - 0.02, Vector3((x0 + x1) * 0.5, y, 0.0205), "x", mat(Color("c97f49"), 0.3, 0.9), 8)
	# shroud: rim around the bottom face and the side, fans looking down
	for r in [[x0, x0 + 0.012, MB_Z + 0.014, 0.03], [x1 - 0.012, x1, MB_Z + 0.014, 0.03], [x0, x1, MB_Z + 0.014, MB_Z + 0.022], [x0, x1, 0.02, 0.03]]:
		span(n, Vector3(r[0], 0.204, r[2]), Vector3(r[1], 0.218, r[3]), shroud)
	span(n, Vector3(x0, 0.235, 0.024), Vector3(x1, 0.2462, 0.03), shroud)
	var strip := span(n, Vector3(x0 + 0.05, 0.2385, 0.0305), Vector3(x0 + 0.13, 0.2425, 0.031), mat(accent, 0.3))
	strip.set_meta("led", accent)
	text3d(n, "GeForce RTX" if nv else "RADEON", Vector3(x1 - 0.07, 0.2405, 0.0308), 0.009, Color.WHITE)
	var fans := clampi(int(p.get("fans", 2)), 1, 3)
	var r := minf(0.044, (len - 0.02) / fans * 0.47)
	for i in fans:
		var fx := x0 + 0.01 + (len - 0.02) * (i + 0.5) / fans
		fan(n, Vector3(fx, 0.208, -0.023), r, 0.014, Vector3.UP, Color("31353f"), false)
		ring(n, r * 1.02, r * 1.1, Vector3(fx, 0.205, -0.023), "y", shroud)
	# bracket at the rear and the power socket on the top edge
	span(n, Vector3(x1 + 0.002, 0.198, MB_Z + 0.012), Vector3(x1 + 0.0045, 0.268, 0.032), alu)
	span(n, Vector3(x1 - 0.004, 0.2635, 0.0), Vector3(x1 + 0.0045, 0.268, 0.022), alu)
	screw(n, Vector3(x1 - 0.001, 0.2695, 0.012), Vector3.UP, 0.004)
	if needs_power(p):
		var at := gpu_power_at(p)
		span(n, at + Vector3(-0.012, -0.006, -0.006), at + Vector3(0.012, 0.004, 0.006), mat(Color("0e0f12"), 0.6))


static func needs_power(p: Dictionary) -> bool:
	return float(p.get("tdp", 150)) > 75.0


## 16-pin 12V-2x6 plug instead of the PCIe 6+2.
static func is_12v(id: String, p: Dictionary) -> bool:
	return id.contains("RTX 40") and float(p.get("tdp", 0)) >= 200.0 or id.contains("RTX 50")


static func _sto(n: Node3D, id: String, p: Dictionary) -> void:
	var kind: String = str(p.get("kind", "ssd"))
	var gb := int(p.get("gb", 500))
	var size := "%d TB" % (gb / 1000) if gb >= 1000 else "%d GB" % gb
	if kind == "nvme":
		var c := M2 + Vector3(0, 0, 0.001)
		box(n, Vector3(0.08, 0.022, 0.0012), c, mat(Color("14201a"), 0.5, 0.2))
		for i in 6:
			box(n, Vector3(0.0022, 0.0028, 0.0006), c + Vector3(0.0395, -0.009 + i * 0.0036, 0.0008), mat(Color("d9b25a"), 0.3, 0.9))
		for x in [-0.024, 0.004]:
			box(n, Vector3(0.022, 0.016, 0.0016), c + Vector3(x, 0, 0.0014), mat(Color("17181c"), 0.4))
		box(n, Vector3(0.012, 0.012, 0.0016), c + Vector3(0.025, 0, 0.0014), mat(Color("2a2d35"), 0.35, 0.4))
		box(n, Vector3(0.042, 0.014, 0.0002), c + Vector3(-0.01, 0, 0.0024), mat(Color("e9edf5"), 0.5))
		text3d(n, size, c + Vector3(-0.01, 0, 0.0027), 0.008, Color("1d2742"))
		screw(n, c + Vector3(-0.039, 0, 0.0016), Vector3.BACK, 0.003)
		return
	var hdd := kind == "hdd"
	var h := 0.026 if hdd else 0.008
	var w := 0.146 if hdd else 0.1
	var d := 0.101 if hdd else 0.07
	var c2 := Vector3(DRIVE.x, 0.019 + h * 0.5, 0.0)
	box(n, Vector3(w, h, d), c2, mat(Color("aab1bc") if hdd else Color("23262e"), 0.35, 0.8 if hdd else 0.45))
	if hdd:
		cyl(n, 0.042, 0.002, c2 + Vector3(-0.022, h * 0.5 + 0.001, 0), "y", mat(Color("8f97a4"), 0.25, 0.9), 28)
		cyl(n, 0.012, 0.004, c2 + Vector3(-0.022, h * 0.5 + 0.001, 0), "y", mat(Color("5d636e"), 0.3, 0.9), 16)
	box(n, Vector3(w * 0.55, 0.0006, d * 0.55), c2 + Vector3(w * 0.12, h * 0.5 + 0.0022, 0), mat(Color("e9edf5") if hdd else Color("2f8cff"), 0.5))
	text3d(n, size, c2 + Vector3(w * 0.12, h * 0.5 + 0.003, 0), 0.016, Color("1d2742") if hdd else Color.WHITE, Vector3(-PI / 2, 0, 0))
	text3d(n, Data.short_name(id), c2 + Vector3(0, 0, d * 0.5 + 0.0006), minf(0.011, h * 0.7), Color.WHITE if not hdd else Color("1d2742"))
	box(n, Vector3(0.006, h * 0.4, d * 0.45), c2 + Vector3(w * 0.5 + 0.002, 0, 0), mat(Color("14161a"), 0.6))


static func _psu(n: Node3D, id: String, p: Dictionary, flags: Dictionary) -> void:
	var a := PSU_MIN
	var b := PSU_MAX
	var c := (a + b) * 0.5
	var shell := mat(Color("23252b"), 0.42, 0.55)
	span(n, a, b, shell)
	var down: bool = bool(flags.get("fan_down", true))
	var fy := a.y - 0.001 if down else b.y + 0.001
	fan(n, Vector3(c.x, fy, c.z), 0.055, 0.006, Vector3.UP, Color("15171b"), false)
	for r in [0.02, 0.034, 0.048, 0.062]:
		ring(n, r - 0.0012, r, Vector3(c.x, fy + (-0.004 if down else 0.004), c.z), "y", mat(Color("8a919e"), 0.3, 0.9))
	# label on the open side
	span(n, Vector3(a.x + 0.014, a.y + 0.012, b.z), Vector3(b.x - 0.014, b.y - 0.012, b.z + 0.001), mat(Color("f0b429"), 0.45, 0.2))
	text3d(n, "%d W" % int(p.get("watt", 500)), Vector3(c.x, c.y + 0.008, b.z + 0.0016), 0.026, Color("1d1f24"))
	text3d(n, str(p.get("brand", id.split(" ")[0])), Vector3(c.x, c.y - 0.02, b.z + 0.0016), 0.014, Color("1d1f24"))
	for i in 3:
		for j in 2:
			box(n, Vector3(0.003, 0.012, 0.022), Vector3(a.x - 0.001, c.y - 0.018 + j * 0.03, c.z - 0.042 + i * 0.038), mat(Color("0d0e11"), 0.7))
	box(n, Vector3(0.003, 0.02, 0.028), Vector3(b.x + 0.001, c.y - 0.012, c.z + 0.03), mat(Color("0d0e11"), 0.7))
	box(n, Vector3(0.004, 0.012, 0.012), Vector3(b.x + 0.002, c.y + 0.022, c.z + 0.035), mat(Color("c2372f"), 0.4))
	for y in [a.y + 0.008, b.y - 0.008]:
		for z in [a.z + 0.01, b.z - 0.01]:
			screw(n, Vector3(b.x + 0.002, y, z), Vector3.RIGHT, 0.004)


## AC cord plugged into the back of the PSU (cleaning starts by pulling it).
static func power_cord(parent: Node3D) -> Node3D:
	var n := node(parent, "cord")
	var black := mat(Color("15161a"), 0.6)
	var at := Vector3(PSU_MAX.x + 0.012, (PSU_MIN.y + PSU_MAX.y) * 0.5 - 0.012, 0.028)
	box(n, Vector3(0.024, 0.022, 0.03), at, black)
	tube(n, [at, at + Vector3(0.05, -0.004, 0), at + Vector3(0.11, -0.04, 0.02), at + Vector3(0.14, -0.06, 0.12)], 0.006, black, 8)
	return n


# ---------------------------------------------------------------- cables

static func _bundle(parent: Node3D, pts: Array, color: Color, strands: int, width: float, along: Vector3) -> void:
	for i in strands:
		var off := along * ((i - (strands - 1) * 0.5) * width)
		var moved: Array = []
		for k in pts.size():
			var q: Vector3 = pts[k]
			moved.append(q + off)
		tube(parent, moved, width * 0.46, mat(color if i % 2 == 0 else color.lightened(0.08), 0.65), 5, 8)


static func _plug(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	box(parent, size, pos, mat(Color("101114"), 0.55))


## All cables that are connected according to the flags. tidy 0 = loose loops in front, 1 = behind the tray.
static func cables(pc: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.name = "cables"
	var parts: Dictionary = pc.get("parts", {})
	var flags: Dictionary = pc.get("flags", {})
	var sys: Dictionary = pc.get("sys", flags.get("sys", {}))
	var tidy: float = float(sys.get("cables", 0.0))
	var neat := tidy >= 0.55
	var sleeve := Color("1c1e23")
	var has := func(cat: String, key: String) -> bool:
		return parts.has(cat) and bool((flags.get(cat, {}) as Dictionary).get(key, false))
	var out := Vector3(PSU_MIN.x - 0.004, 0.055, 0.0)
	if parts.has("psu"):
		if has.call("psu", "atx") and parts.has("mb"):
			var pts: Array = [out + Vector3(0, 0, -0.03), Vector3(0.01, 0.03, -0.06), Vector3(-0.062, 0.11, -0.092), Vector3(-0.064, 0.3, -0.094), ATX + Vector3(-0.022, 0, 0.012), ATX + Vector3(0, 0, 0.012)]
			if not neat:
				pts = [out, Vector3(-0.01, 0.11, 0.05), Vector3(-0.1, 0.19, 0.06), Vector3(-0.11, 0.33, 0.03), ATX + Vector3(-0.022, 0, 0.03), ATX + Vector3(0, 0, 0.012)]
			_bundle(n, pts, sleeve, 5, 0.0062, Vector3(0, 0.95, 0.3))
			_plug(n, ATX + Vector3(0, 0, 0.012), Vector3(0.014, 0.056, 0.012))
		if has.call("psu", "eps") and parts.has("mb"):
			var pts2: Array = [out + Vector3(0, 0.02, -0.04), Vector3(0.02, 0.06, -0.092), Vector3(-0.02, 0.3, -0.096), Vector3(0.09, 0.462, -0.093), Vector3(0.155, 0.462, -0.082), EPS + Vector3(0, 0, 0.012)]
			if not neat:
				pts2 = [out + Vector3(0, 0.02, -0.02), Vector3(0.0, 0.15, -0.01), Vector3(0.03, 0.29, 0.02), Vector3(0.14, 0.33, 0.06), Vector3(0.175, 0.42, 0.01), EPS + Vector3(0, 0, 0.012)]
			_bundle(n, pts2, sleeve, 3, 0.0055, Vector3(0.9, 0, 0.3))
			_plug(n, EPS + Vector3(0, 0, 0.011), Vector3(0.024, 0.012, 0.012))
	if has.call("gpu", "power") and parts.has("psu"):
		var gp: Dictionary = Data.parts.get(parts.gpu.id, {})
		var at := gpu_power_at(gp)
		var pts3: Array = [out + Vector3(0, 0.03, 0.035), Vector3(0.0, 0.12, 0.06), Vector3(at.x - 0.03, 0.2, 0.07), Vector3(at.x - 0.012, 0.272, 0.05), at + Vector3(0, 0.012, 0)]
		if not neat:
			pts3 = [out + Vector3(0, 0.03, 0.035), Vector3(-0.07, 0.11, 0.09), Vector3(at.x - 0.08, 0.24, 0.1), Vector3(at.x - 0.03, 0.31, 0.07), at + Vector3(0, 0.012, 0)]
		_bundle(n, pts3, sleeve, 4 if not is_12v(parts.gpu.id, gp) else 6, 0.0048, Vector3(1, 0, 0))
		_plug(n, at + Vector3(0, 0.008, 0), Vector3(0.022, 0.012, 0.012))
	if has.call("sto", "cable"):
		var sp: Dictionary = Data.parts.get(parts.sto.id, {})
		if str(sp.get("kind", "ssd")) != "nvme":
			var drv := Vector3(DRIVE.x + (0.075 if sp.get("kind") == "hdd" else 0.052), 0.032, 0.012)
			if parts.has("mb"):
				tube(n, [drv, drv + Vector3(0.022, 0.0, 0.01), Vector3(-0.05, 0.07, 0.035) if not neat else Vector3(-0.058, 0.05, -0.05), Vector3(-0.058, 0.16, -0.06), SATA + Vector3(0.002, 0, 0.008)], 0.0032, mat(Color("c2372f"), 0.55), 6)
				_plug(n, SATA + Vector3(0.001, 0, 0.006), Vector3(0.012, 0.01, 0.008))
			if parts.has("psu"):
				_bundle(n, [out + Vector3(0, -0.02, 0.02), Vector3(0.01, 0.022, 0.03 if not neat else -0.04), drv + Vector3(0.02, -0.002, -0.024), drv + Vector3(0, 0, -0.022)], sleeve, 3, 0.0042, Vector3(0, 0, 1))
			_plug(n, drv + Vector3(0.002, 0, -0.012), Vector3(0.008, 0.01, 0.046))
	if bool(sys.get("front", false)) and parts.has("mb"):
		var fy: float = 0.212 if str((Data.parts.get(parts.mb.id, {}) as Dictionary).get("form", "ATX")) == "mATX" else FRONT.y
		var cols := [Color("e9edf5"), Color("f0b429"), Color("22b45e"), Color("c2372f")]
		for i in 4:
			var e := Vector3(FRONT.x - 0.0048 + i * 0.0032, fy, MB_Z + 0.012)
			tube(n, [Vector3(-0.212, 0.44, -0.04 + i * 0.004), Vector3(-0.07, 0.4, -0.094), Vector3(-0.064, 0.16, -0.094), Vector3(-0.04, fy - 0.012, -0.072), e], 0.0014, mat(cols[i], 0.6), 4)
	if has.call("cool", "fan") and parts.has("mb"):
		var from := Vector3(0.062, 0.42, -0.012)
		var cp: Dictionary = Data.parts.get(parts.cool.id, {})
		if str(cp.get("kind", "")) == "stock":
			from = Vector3(0.085, 0.405, -0.022)
		elif str(cp.get("kind", "")) == "aio":
			from = Vector3(0.08, 0.402, -0.045)
		tube(n, [from, Vector3(0.05, 0.435, from.z - 0.01), FAN_CPU + Vector3(0, 0.004, 0.02), FAN_CPU + Vector3(0, 0, 0.004)], 0.0022, mat(Color("15161a"), 0.6), 5)
		box(n, Vector3(0.012, 0.006, 0.007), FAN_CPU + Vector3(0, 0, 0.004), mat(Color("2b2e35"), 0.5))
	return n


# ---------------------------------------------------------------- room

static func _wood(a: Color, b: Color, planks: int, sd: int) -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var nz := FastNoiseLite.new()
	nz.seed = sd
	nz.frequency = 0.03
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var tint: Array = []
	for i in planks:
		tint.append(rng.randf_range(-0.5, 0.5))
	for y in 256:
		var pl := int(y * planks / 256.0)
		var edge := fmod(y * planks / 256.0, 1.0) < 0.04
		for x in 256:
			var g := nz.get_noise_2d(x * 0.35 + pl * 97.0, y * 3.0) * 0.5 + 0.5
			var c := a.lerp(b, clampf(g + tint[pl] * 0.35, 0.0, 1.0))
			if edge:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _textured(tex: Texture2D, rough: float, scale: Vector3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_scale = scale
	return m


static var _shadow_tex: ImageTexture


## A flat soft dark blob under an object (a cheap stand-in for ambient occlusion).
static func contact_shadow(parent: Node3D, pos: Vector3, size: Vector2, strength := 0.6) -> MeshInstance3D:
	if _shadow_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var d := Vector2((x - 31.5) / 31.5, (y - 31.5) / 31.5)
				# rounded-rectangle falloff, dense under the object and fading out at the rim
				var k := pow(pow(absf(d.x), 3.0) + pow(absf(d.y), 3.0), 1.0 / 3.0)
				img.set_pixel(x, y, Color(0, 0, 0, clampf(1.0 - smoothstep(0.45, 1.0, k), 0.0, 1.0)))
		img.generate_mipmaps()
		_shadow_tex = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _shadow_tex
	m.albedo_color = Color(1, 1, 1, strength)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.render_priority = -1
	var q := QuadMesh.new()
	q.size = size
	var mi := mesh(parent, q, pos, m)
	mi.rotation.x = -PI / 2
	mi.name = "contact_shadow"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The room around the bench: returns {root, screen (monitor glass), lamp (OmniLight3D)}.
static func room() -> Dictionary:
	var r := Node3D.new()
	r.name = "room"
	var bench_wood := _textured(_wood(ROOM.bench_a, ROOM.bench_b, 5, 3), 0.62, Vector3(1.6, 1.6, 1.6))
	var floor_wood := _textured(_wood(ROOM.floor_a, ROOM.floor_b, 7, 9), 0.75, Vector3(0.7, 0.7, 0.7))
	var metal := mat(ROOM.legs, 0.45, 0.6)
	span(r, Vector3(-0.78, -0.05, -0.34), Vector3(0.78, -0.012, 0.42), bench_wood)
	span(r, Vector3(-0.78, -0.062, -0.34), Vector3(0.78, -0.05, 0.42), mat(ROOM.bench_edge, 0.6))
	for x in [-0.73, 0.73]:
		for z in [-0.29, 0.37]:
			span(r, Vector3(x - 0.025, -0.86, z - 0.025), Vector3(x + 0.025, -0.06, z + 0.025), metal)
	span(r, Vector3(-0.73, -0.55, -0.3), Vector3(0.73, -0.52, -0.27), metal)
	# anti-static mat
	span(r, Vector3(-0.36, -0.012, -0.2), Vector3(0.42, FEET_Y - 0.0003, 0.3), mat(ROOM.mat, 0.92))
	span(r, Vector3(-0.34, -0.0089, -0.18), Vector3(0.4, FEET_Y - 0.0001, 0.28), mat(ROOM.mat_inner, 0.92))
	cyl(r, 0.008, 0.004, Vector3(0.38, -0.008, 0.26), "y", mat(ROOM.mat_ring, 0.4, 0.8), 12)
	# floor and walls
	span(r, Vector3(-2.2, -0.9, -0.6), Vector3(2.2, -0.86, 1.8), floor_wood)
	span(r, Vector3(-2.2, -0.9, -0.52), Vector3(2.2, 1.6, -0.47), mat(ROOM.wall, 0.96))
	span(r, Vector3(-2.2, -0.86, -0.47), Vector3(2.2, -0.76, -0.45), mat(ROOM.skirting, 0.7))
	span(r, Vector3(-1.62, -0.9, -0.5), Vector3(-1.57, 1.6, 1.8), mat(ROOM.wall_side, 0.96))
	# pegboard with tools
	var pegx := -0.02
	span(r, Vector3(pegx - 0.5, 0.2, -0.47), Vector3(pegx + 0.5, 0.82, -0.452), mat(ROOM.board, 0.95))
	for i in 17:
		for j in 10:
			box(r, Vector3(0.009, 0.009, 0.002), Vector3(pegx - 0.46 + i * 0.0575, 0.24 + j * 0.06, -0.4515), mat(ROOM.board_hole, 0.95))
	var grips := [ROOM.tool_red, ROOM.tool_blue, ROOM.tool_green, ROOM.tool_amber, ROOM.tool_violet]
	for i in 5:
		var x := pegx - 0.42 + i * 0.07
		cyl(r, 0.014, 0.085, Vector3(x, 0.72, -0.43), "y", mat(grips[i], 0.45), 10)
		cyl(r, 0.0045, 0.13 - i * 0.012, Vector3(x, 0.615 + i * 0.006, -0.43), "y", mat(ROOM.steel, 0.35, 0.8), 8)
	for i in 2:
		var x2 := pegx + 0.08 + i * 0.11
		for side in [-1.0, 1.0]:
			var h := box(r, Vector3(0.018, 0.14, 0.016), Vector3(x2 + side * 0.018, 0.62, -0.435), mat(grips[i * 2 + 1], 0.5))
			h.rotation.z = side * 0.14
			var j2 := box(r, Vector3(0.012, 0.085, 0.01), Vector3(x2 - side * 0.009, 0.73, -0.437), mat(ROOM.steel, 0.35, 0.8))
			j2.rotation.z = -side * 0.12
	ring(r, 0.045, 0.062, Vector3(pegx + 0.37, 0.68, -0.43), "z", mat(ROOM.legs, 0.5))
	ring(r, 0.03, 0.04, Vector3(pegx + 0.4, 0.645, -0.425), "z", mat(ROOM.tool_blue, 0.6))
	# shelf with boxes and spare parts
	span(r, Vector3(-0.56, 0.92, -0.47), Vector3(0.56, 0.945, -0.3), mat(ROOM.shelf, 0.8))
	var boxes := [[-0.46, 0.16, 0.13, ROOM.box_a], [-0.27, 0.12, 0.17, ROOM.box_b], [-0.1, 0.19, 0.11, ROOM.box_c], [0.16, 0.11, 0.2, ROOM.box_d], [0.36, 0.17, 0.12, ROOM.box_e]]
	for b in boxes:
		span(r, Vector3(b[0] - b[1] * 0.5, 0.945, -0.45), Vector3(b[0] + b[1] * 0.5, 0.945 + b[2], -0.33), mat(b[3], 0.9))
		span(r, Vector3(b[0] - b[1] * 0.3, 0.97, -0.3302), Vector3(b[0] + b[1] * 0.3, 0.945 + b[2] * 0.7, -0.329), mat(ROOM.box_label, 0.85))
	# window with an evening sky
	span(r, Vector3(-1.32, 0.18, -0.475), Vector3(-0.68, 0.98, -0.455), mat(ROOM.window_frame, 0.7))
	var sky := mat(ROOM.window_sky, 0.2, 0.0, 0.35)
	span(r, Vector3(-1.28, 0.22, -0.456), Vector3(-0.72, 0.94, -0.452), sky)
	span(r, Vector3(-1.28, 0.22, -0.453), Vector3(-0.72, 0.4, -0.451), mat(ROOM.window_hills, 0.8, 0.0, 0.12))
	for x in [-1.0, -0.99]:
		span(r, Vector3(x, 0.2, -0.452), Vector3(x + 0.012, 0.96, -0.447), mat(ROOM.window_frame, 0.7))
	span(r, Vector3(-1.3, 0.57, -0.452), Vector3(-0.7, 0.582, -0.447), mat(ROOM.window_frame, 0.7))
	# poster and clock
	span(r, Vector3(0.66, 0.42, -0.47), Vector3(0.98, 0.84, -0.462), mat(ROOM.poster, 0.8))
	text3d(r, "PC MASTER 2", Vector3(0.82, 0.77, -0.46), 0.042, ROOM.poster_text)
	for k in 4:
		span(r, Vector3(0.7, 0.66 - k * 0.055, -0.461), Vector3(0.7 + [0.22, 0.17, 0.25, 0.13][k], 0.685 - k * 0.055, -0.46), mat(grips[k], 0.6))
	cyl(r, 0.085, 0.02, Vector3(1.22, 0.72, -0.455), "z", mat(ROOM.clock_face, 0.6), 32)
	ring(r, 0.082, 0.095, Vector3(1.22, 0.72, -0.444), "z", mat(Color("2b2f36"), 0.4, 0.4))
	box(r, Vector3(0.008, 0.055, 0.004), Vector3(1.22, 0.745, -0.442), mat(Color("1d2742"), 0.5))
	box(r, Vector3(0.042, 0.007, 0.004), Vector3(1.238, 0.72, -0.442), mat(Color("1d2742"), 0.5))
	# monitor at the back left of the bench
	var dark := mat(Color("1d2027"), 0.4, 0.4)
	cyl(r, 0.085, 0.012, Vector3(-0.53, -0.004, -0.2), "y", dark, 24)
	span(r, Vector3(-0.545, -0.005, -0.215), Vector3(-0.515, 0.14, -0.195), dark)
	var mon := node(r, "monitor", Vector3(-0.53, 0.23, -0.19))
	mon.rotation.y = 0.32
	span(mon, Vector3(-0.21, -0.13, -0.014), Vector3(0.21, 0.13, 0.008), dark)
	var screen := span(mon, Vector3(-0.198, -0.116, 0.0081), Vector3(0.198, 0.118, 0.009), mat(Color("0c1220"), 0.15, 0.3))
	# keyboard in front of it
	span(r, Vector3(-0.72, -0.012, 0.08), Vector3(-0.42, 0.006, 0.19), dark)
	for i in 11:
		for j in 4:
			span(r, Vector3(-0.71 + i * 0.026, 0.006, 0.09 + j * 0.024), Vector3(-0.69 + i * 0.026, 0.01, 0.108 + j * 0.024), mat(Color("3a3f4a"), 0.6))
	# desk lamp at the back right
	cyl(r, 0.07, 0.018, Vector3(0.62, -0.003, -0.22), "y", mat(ROOM.lamp_body, 0.45, 0.4), 20)
	tube(r, [Vector3(0.62, 0.0, -0.22), Vector3(0.66, 0.22, -0.24), Vector3(0.56, 0.44, -0.18), Vector3(0.45, 0.47, -0.1)], 0.008, mat(ROOM.steel, 0.35, 0.8), 8)
	var head := node(r, "lamphead", Vector3(0.44, 0.455, -0.085))
	head.rotation = Vector3(0.55, 0.0, -0.55)
	var shade := CylinderMesh.new()
	shade.top_radius = 0.028
	shade.bottom_radius = 0.075
	shade.height = 0.085
	shade.cap_bottom = false
	var sh := mesh(head, shade, Vector3.ZERO, mat(ROOM.lamp_body, 0.4, 0.4))
	sh.material_override = sh.material_override.duplicate()
	(sh.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	cyl(head, 0.03, 0.01, Vector3(0, -0.03, 0), "y", mat(ROOM.lamp_light, 0.4, 0.0, 1.6), 16)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.38, 0.4, -0.02)
	lamp.light_color = ROOM.lamp_light
	lamp.light_energy = ROOM.lamp_energy
	lamp.omni_range = 1.3
	lamp.omni_attenuation = 1.0
	r.add_child(lamp)
	# props on the bench: compressed air, screwdriver, screw tray, paste
	cyl(r, 0.033, 0.19, Vector3(0.6, 0.084, 0.02), "y", mat(ROOM.steel, 0.3, 0.7), 20)
	cyl(r, 0.0335, 0.09, Vector3(0.6, 0.075, 0.02), "y", mat(ROOM.tool_blue, 0.45), 20)
	cyl(r, 0.012, 0.022, Vector3(0.6, 0.19, 0.02), "y", mat(ROOM.tool_red, 0.45), 10)
	cyl(r, 0.012, 0.09, Vector3(0.5, 0.0, 0.25), "x", mat(ROOM.tool_red, 0.45), 10)
	cyl(r, 0.004, 0.1, Vector3(0.405, 0.0, 0.25), "x", mat(ROOM.steel, 0.3, 0.9), 8)
	span(r, Vector3(0.48, -0.012, 0.1), Vector3(0.63, -0.002, 0.19), mat(Color("3b414c"), 0.5, 0.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 22:
		cyl(r, 0.0035, 0.004, Vector3(rng.randf_range(0.5, 0.61), 0.001, rng.randf_range(0.115, 0.175)), "y", mat(Color("b9c0ca"), 0.3, 0.9), 8)
	cyl(r, 0.012, 0.11, Vector3(-0.44, 0.0, 0.29), "x", mat(Color("9aa3b0"), 0.35, 0.8), 12)
	cyl(r, 0.009, 0.02, Vector3(-0.375, 0.0, 0.29), "x", mat(Color("1d2027"), 0.5), 10)
	# a stool and a box under the bench
	cyl(r, 0.16, 0.05, Vector3(-0.95, -0.4, 0.35), "y", mat(ROOM.stool, 0.7), 24)
	cyl(r, 0.025, 0.46, Vector3(-0.95, -0.63, 0.35), "y", metal, 10)
	span(r, Vector3(0.2, -0.86, -0.3), Vector3(0.62, -0.62, 0.02), mat(ROOM.crate, 0.9))
	# soft contact shadows ground the things that stand on the bench
	contact_shadow(r, Vector3(0.0, FEET_Y + 0.0002, 0.0), Vector2(0.62, 0.36), 0.75).name = "case_shadow"
	contact_shadow(r, Vector3(0.6, -0.0118, 0.02), Vector2(0.12, 0.12), 0.6)
	contact_shadow(r, Vector3(0.62, -0.0118, -0.22), Vector2(0.2, 0.2), 0.55)
	contact_shadow(r, Vector3(-0.53, -0.0118, -0.2), Vector2(0.26, 0.24), 0.55)
	contact_shadow(r, Vector3(-0.57, -0.0118, 0.135), Vector2(0.36, 0.16), 0.45)
	return {"root": r, "screen": screen, "lamp": lamp}


## Merges the static meshes under `root` into one mesh per material (fewer draw calls). Named nodes (lever,
## panel, fans...) keep their own meshes, so they can still move.
static func merge(root: Node3D) -> void:
	var by_mat := {}
	var doomed: Array = []
	_collect(root, Transform3D.IDENTITY, by_mat, doomed, true)
	for m in by_mat:
		var st := SurfaceTool.new()
		for e in by_mat[m]:
			st.append_from(e[0], 0, e[1])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		root.add_child(mi)
	for d in doomed:
		d.get_parent().remove_child(d)
		d.free()


static func _collect(n: Node3D, xf: Transform3D, by_mat: Dictionary, doomed: Array, is_root: bool) -> void:
	for c in n.get_children():
		if not c is Node3D or c is Label3D or c is Light3D:
			continue
		var n3: Node3D = c
		var named: bool = not str(n3.name).begins_with("@")
		if named:
			merge(n3)
			continue
		var local := xf * n3.transform
		if n3 is MeshInstance3D and not n3.has_meta("led") and n3.get_child_count() == 0:
			var mi: MeshInstance3D = n3
			var key: Material = mi.material_override
			if not by_mat.has(key):
				by_mat[key] = []
			by_mat[key].append([mi.mesh, local])
			doomed.append(mi)
		else:
			_collect(n3, local, by_mat, doomed, false)
