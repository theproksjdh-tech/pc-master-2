extends RefCounted
## What a fault looks like on the part itself: swollen caps, soot, bent pins, a melted socket, hair in a fan,
## green contacts. The marks are plain 3D shapes on the model, nothing points at them.
## Faults that cannot be seen from outside (a dead chip, a BIOS) get no mark.

const Geo := preload("res://scripts/world_geo.gd")

static var _soot: ImageTexture


static func add(n: Node3D, cat: String, inst: Dictionary) -> void:
	if inst.is_empty():
		return
	var f := str(inst.get("f", ""))
	var p: Dictionary = Data.parts.get(str(inst.get("id", "")), {})
	var h := Node3D.new()
	h.name = "marks"
	n.add_child(h)
	match f:
		"mb_caps":
			for c in [Vector2(0.07, 0.336), Vector2(0.07, 0.35), Vector2(0.092, 0.326)]:
				var at := Vector3(c.x, c.y, Geo.MB_Z)
				Geo.cyl(h, 0.0046, 0.0125, at + Vector3(0, 0, 0.0062), "z", Geo.mat(Color("2b2f37"), 0.4, 0.4), 12)
				_dome(h, at + Vector3(0, 0, 0.0124), 0.0044, Color("8d6a45"))
		"mb_dead":
			_scorch(h, Vector3(0.112, 0.312, Geo.MB_Z + 0.003), Vector3.BACK, 0.022)
		"mb_battery":
			_dome(h, Vector3(0.102, 0.212, Geo.MB_Z + 0.0036), 0.006, Color("9fae9a"))
		"mb_pins":
			_pins(h, Geo.SOCKET + Vector3(0.004, -0.006, 0.006), Vector3.BACK)
		"cpu_pins":
			_pins(h, Vector3(Geo.SOCKET.x - 0.008, Geo.SOCKET.y + 0.006, Geo.cpu_z0(p) - 0.0016), Vector3.FORWARD)
		"cpu_dead":
			_scorch(h, Vector3(Geo.SOCKET.x + 0.005, Geo.SOCKET.y - 0.004, Geo.cpu_z0(p) - 0.0016), Vector3.FORWARD, 0.009)
		"ram_contacts":
			for i in [1, 3]:
				if i == 1 or int(p.get("sticks", 2)) > 1:
					var x: float = Geo.RAM_X[i]
					Geo.span(h, Vector3(x - 0.0014, 0.312, Geo.MB_Z + 0.0036), Vector3(x + 0.0014, 0.362, Geo.MB_Z + 0.0076), Geo.mat(Color("5d8f73"), 0.95))
					Geo.span(h, Vector3(x - 0.00142, 0.38, Geo.MB_Z + 0.0036), Vector3(x + 0.00142, 0.424, Geo.MB_Z + 0.007), Geo.mat(Color("6b5a3c"), 0.95))
		"ram_dead":
			_scorch(h, Vector3(Geo.RAM_X[1] + 0.0044, 0.352, Geo.MB_Z + 0.02), Vector3.RIGHT, 0.006)
		"gpu_conn":
			var at := Geo.gpu_power_at(p)
			_blob(h, at + Vector3(0.004, 0.0035, 0.002), Vector3(0.009, 0.003, 0.006), Color("6b4a2c"))
			_scorch(h, at + Vector3(0.0, 0.0056, 0.0), Vector3.UP, 0.014)
		"gpu_fan":
			_hair(h, Vector3(0.126, 0.209, -0.015), Vector3.UP, 0.016)
		"cool_fan":
			var stock: bool = str(p.get("kind", "")) == "stock"
			_hair(h, Vector3(0.1, 0.37, -0.03) if stock else Vector3(0.066, 0.37, 0.014), Vector3.BACK if stock else Vector3.RIGHT, 0.016)
		"psu_fan":
			_hair(h, Vector3(0.135, 0.0125, -0.002), Vector3.UP, 0.018)
		"psu_short", "psu_caps":
			_scorch(h, Vector3(0.2155, 0.052, -0.04), Vector3.RIGHT, 0.016)
		"burnt":
			_scorch(h, _face(cat, p), Vector3.RIGHT if cat == "psu" else (Vector3.UP if cat in ["gpu", "sto"] else Vector3.BACK), 0.03 if cat in ["mb", "psu", "gpu"] else 0.012)
	if int(inst.get("rep", 0)) > 0 and cat in ["mb", "gpu"]:
		# shiny flux left by an earlier repair
		_blob(h, Vector3(0.13, 0.318, Geo.MB_Z + 0.0015) if cat == "mb" else Vector3(0.1, 0.2545, 0.0), Vector3(0.008, 0.005, 0.001) if cat == "mb" else Vector3(0.008, 0.0006, 0.005), Color(0.62, 0.45, 0.18, 0.55))
	h.set_meta("n", {"cpu_pins": Vector3.FORWARD, "cpu_dead": Vector3.FORWARD, "ram_contacts": Vector3.RIGHT, "ram_dead": Vector3.RIGHT, "gpu_conn": Vector3.UP,
		"gpu_fan": Vector3.DOWN, "cool_fan": Vector3.BACK if str(p.get("kind", "")) == "stock" else Vector3.LEFT, "psu_fan": Vector3.DOWN, "psu_short": Vector3.RIGHT,
		"psu_caps": Vector3.RIGHT, "burnt": Vector3.RIGHT if cat == "psu" else (Vector3.UP if cat in ["gpu", "sto"] else Vector3.BACK)}.get(f, Vector3.BACK))
	if h.get_child_count() == 0:
		n.remove_child(h)
		h.free()


## Where the mark of an installed or held part is (for "the player has looked at it"); INF when none is visible.
static func spot(n: Node3D) -> Vector3:
	var h := n.get_node_or_null("marks") as Node3D
	if h == null or h.get_child_count() == 0:
		return Vector3.INF
	var mi := h.get_child(0) as MeshInstance3D
	return mi.transform * mi.get_aabb().get_center()


## The side the mark is on.
static func normal(n: Node3D) -> Vector3:
	var h := n.get_node_or_null("marks")
	return h.get_meta("n", Vector3.BACK) if h != null else Vector3.BACK


static func _face(cat: String, p: Dictionary) -> Vector3:
	match cat:
		"mb":
			return Vector3(0.112, 0.312, Geo.MB_Z + 0.004)
		"cpu":
			return Vector3(Geo.SOCKET.x, Geo.SOCKET.y, Geo.cpu_z0(p) + 0.0038)
		"gpu":
			return Vector3(0.12, 0.2546, -0.02)
		"ram":
			return Vector3(Geo.RAM_X[1], 0.37, Geo.MB_Z + 0.0385)
		"sto":
			return Geo.M2 + Vector3(0, 0, 0.004) if str(p.get("kind", "")) == "nvme" else Geo.DRIVE + Vector3(0, 0.013, 0)
		"psu":
			return Vector3(0.2155, 0.052, -0.03)
	return Vector3(0.1, 0.3, 0.0)


static func _dome(h: Node3D, at: Vector3, r: float, c: Color) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 1.3
	s.radial_segments = 12
	s.rings = 6
	Geo.mesh(h, s, at, Geo.mat(c, 0.55, 0.3))


static func _blob(h: Node3D, at: Vector3, size: Vector3, c: Color) -> void:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 10
	s.rings = 5
	var mi := Geo.mesh(h, s, at, Geo.mat(c, 0.3))
	mi.scale = size * 2.0


static func _scorch(h: Node3D, at: Vector3, normal: Vector3, r: float) -> void:
	if _soot == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var nz := FastNoiseLite.new()
		nz.seed = 11
		nz.frequency = 0.09
		for y in 64:
			for x in 64:
				var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
				var k := clampf(1.15 - d + nz.get_noise_2d(x, y) * 0.55, 0.0, 1.0)
				img.set_pixel(x, y, Color(0.05 + 0.12 * d, 0.035 + 0.06 * d, 0.03, k * k * 0.96 if d < 1.0 else 0.0))
		img.generate_mipmaps()
		_soot = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _soot
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(r, r) * 2.0
	var mi := Geo.mesh(h, q, at + normal * 0.0004, m)
	mi.basis = Basis.looking_at(-normal, Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _pins(h: Node3D, at: Vector3, normal: Vector3) -> void:
	var gold := Geo.mat(Color("e8bd55"), 0.3, 0.8)
	for i in 5:
		var pin := Geo.box(h, Vector3(0.0009, 0.0009, 0.0036), at + Vector3((i % 3) * 0.0022, floorf(i / 3.0) * 0.0024, 0) + normal * 0.0008, gold)
		pin.rotation = Vector3(0.9 - i * 0.35, 0.8 * (1 if i % 2 == 0 else -1), 0)


static func _hair(h: Node3D, at: Vector3, axis: Vector3, r: float) -> void:
	var dark := Geo.mat(Color("5a524a"), 1.0)
	for i in 5:
		var pts: Array = []
		for k in 9:
			var a := k * 0.9 + i * 1.3
			var q := Vector3(cos(a), sin(a), 0) * r * (0.75 + 0.3 * sin(k * 1.7 + i))
			if axis == Vector3.UP:
				q = Vector3(q.x, 0.0, q.y)
			elif axis == Vector3.RIGHT:
				q = Vector3(0.0, q.x, q.y)
			pts.append(at + q - axis * (0.001 * i))
		Geo.tube(h, pts, 0.0006, dark, 4, 3)
