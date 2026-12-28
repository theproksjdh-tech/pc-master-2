extends RefCounted
## Draws one city from its layout into five static meshes: base (ground, water), main (roads, buildings, trees),
## over (monorail, cranes), lit (windows that glow after dusk) and glow (additive lamps and neon).
## View from above and slightly from the south: a building shows its roof and its south front.

const Layout := preload("res://scripts/city/city_layout.gd")
const CityMesh := preload("res://scripts/city/city_mesh.gd")

const ROAD := Color("3a444b")
const WALK := Color("59656b")
const MARK := Color("a9b4b2")
const GROUND := Color("3b474a")
const GRASS := Color("3d5a48")
const WATER := Color("28566b")
const WARM := Color("ffd98a")
const COOL := Color("bfe6ff")
const ROOFS := ["6b777d", "7a6f69", "5f7078", "77736a", "66707f"]
const TILES := ["9a5a48", "85604c", "5d6f86", "6d7a5c", "8a4f55"]
const PASTEL := ["c9b79c", "b7c0b8", "bba79a", "a9b7c4", "c2b2a8"]
const BOXES := ["c2573f", "3f7fa8", "c99a3a", "5b8f5d", "8b8f94"]

static var _cache := {}

var l: Layout
var base := CityMesh.new()
var m := CityMesh.new()
var over := CityMesh.new()
var lit := CityMesh.new()
var glow := CityMesh.new()
var rng := RandomNumberGenerator.new()


## {layout, base, main, over, lit, glow}; built once per run.
static func city(id: String) -> Dictionary:
	if not _cache.has(id):
		var b := new()
		_cache[id] = b.build(id)
	return _cache[id]


func build(id: String) -> Dictionary:
	l = Layout.new(id)
	rng.seed = hash("pcm" + id)
	_ground()
	_roads()
	_rails()
	for b in l.blocks:
		if str(b.kind) != "":
			_block(b.rect, str(b.kind))
	for pid in l.places:
		_place(str(pid), l.places[pid].rect)
	_outskirts()
	if id == "c2":
		_harbour()
	elif id == "c3":
		_monorail()
	return {"layout": l, "base": base.mesh(), "main": m.mesh(), "over": over.mesh(), "lit": lit.mesh(), "glow": glow.mesh()}


func pick(a: Array) -> Color:
	return Color(str(a[rng.randi() % a.size()]))


# ---------------------------------------------------------------- ground and streets

func _ground() -> void:
	base.rect(-100, -100, l.world.x + 200, l.world.y + 200, GRASS.darkened(0.12), GROUND)
	var sea: float = l.plan.sea
	if not l.river.is_empty():
		base.ribbon(l.river, float(l.plan.river_w) + 18.0, Color("6d776f"))
		base.ribbon(l.river, float(l.plan.river_w), WATER)
		base.ribbon(l.river, float(l.plan.river_w) * 0.5, WATER.lightened(0.05))
	if sea > 0.0:
		base.rect(-100, sea, l.world.x + 200, l.world.y - sea + 100, WATER.lightened(0.04), WATER.darkened(0.3))


func _roads() -> void:
	var hw := l.hw
	# pavement, asphalt, then lines; every road is drawn once (a < b)
	for pass_i in 3:
		for lane in l.lanes:
			if int(lane.a) > int(lane.b):
				continue
			var a := l.nodes[int(lane.a)]
			var b := l.nodes[int(lane.b)]
			var d: Vector2 = lane.dir
			if pass_i < 2:
				var w := hw + (Layout.SIDE if pass_i == 0 else 0.0)
				var r := Rect2(a, Vector2.ZERO).expand(b).grow(w)
				m.rect(r.position.x, r.position.y, r.size.x, r.size.y, WALK if pass_i == 0 else ROAD)
			else:
				_markings(a, b, d, hw)
	for n in l.nodes.size():
		if l.near[n].size() < 3:
			continue
		for q in l.near[n]:
			var d := (l.nodes[q] - l.nodes[n]).normalized()
			for k in range(-3, 4):
				var at := l.nodes[n] + d * (hw + 7.0) + d.orthogonal() * k * hw * 0.27
				m.line(at - d * 5.0, at + d * 5.0, hw * 0.13, Color(MARK, 0.75))


func _markings(a: Vector2, b: Vector2, d: Vector2, hw: float) -> void:
	var len := a.distance_to(b)
	var s := l.box + 8.0
	var side := d.orthogonal()
	while s < len - l.box - 10.0:
		m.line(a + d * s, a + d * (s + 12.0), 2.0, Color(MARK, 0.7))
		s += 26.0
	# street lamps on both sides, railings where the road crosses water
	s = l.box + 24.0
	var k := 0
	while s < len - l.box:
		var sd := side * (1.0 if k % 2 == 0 else -1.0)
		var p := a + d * s + sd * (hw + 4.0)
		m.line(p, p - sd * 9.0, 2.0, Color("8d9a9f"))
		m.circle(p, 2.4, Color("8d9a9f"), 6)
		lit.circle(p - sd * 10.0, 3.0, Color("fff0c4"), 8)
		glow.glow(p - sd * 14.0, Vector2(62, 62), Color(1.0, 0.78, 0.45, 0.3))
		s += 74.0
		k += 1
	if l.river.is_empty():
		return
	s = l.box
	while s < len - l.box:
		if not l.dry(a + d * s, 4.0):
			for q in [-1.0, 1.0]:
				var e: Vector2 = a + d * s + side * (hw + Layout.SIDE - 2.0) * q
				m.line(e, e + d * 10.0, 4.0, Color("b3bcb9"))
		s += 10.0


func _rails() -> void:
	m.rect(-100, 40, l.world.x + 200, 40, Color("4a4d4c"))
	var x := -96.0
	while x < l.world.x + 100:
		m.rect(x, 44, 4, 32, Color("6a5f55"))
		x += 14.0
	m.rect(-100, 51, l.world.x + 200, 2.5, Color("b9c2c4"))
	m.rect(-100, 67, l.world.x + 200, 2.5, Color("b9c2c4"))


# ---------------------------------------------------------------- pieces

func tree(p: Vector2, r := 13.0) -> void:
	if not l.dry(p, 6.0):
		return
	var g := Color("4f7f55").lerp(Color("6f8a4c"), rng.randf())
	m.ellipse(p + Vector2(5, 5), Vector2(r, r * 0.8), Color(0, 0, 0, 0.22), 9)
	m.circle(p - Vector2(0, 2), r, g.darkened(0.25), 10)
	m.circle(p - Vector2(2, 5), r * 0.78, g, 9)
	m.circle(p - Vector2(4, 8), r * 0.4, g.lightened(0.14), 7)


func trees(r: Rect2, n: int) -> void:
	for k in n:
		tree(Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y)), rng.randf_range(9.0, 15.0))


## Box building: x centre, y of the front wall's foot, width, roof depth, height.
func house_box(x: float, y: float, w: float, d: float, h: float, wall: Color, roof: Color) -> void:
	var sh := minf(h * 0.4, 34.0)
	m.quad(Vector2(x + w * 0.5, y - d), Vector2(x + w * 0.5 + sh, y - d + sh * 0.5), Vector2(x + w * 0.5 + sh, y + 5), Vector2(x + w * 0.5, y + 5),
		Color(0, 0, 0, 0.26), Color(0, 0, 0, 0.12))
	m.rect(x - w * 0.5, y - h, w, h, wall, wall.darkened(0.24))
	m.rect(x - w * 0.5, y - h - d, w, d, roof.lightened(0.05), roof.darkened(0.06))
	m.rect(x - w * 0.5, y - h - 2.5, w, 2.5, roof.lightened(0.2))
	m.rect(x - w * 0.5, y - h - d, 2.5, d, roof.lightened(0.14))


func windows(x: float, y: float, w: float, h: float, share := 0.5, cw := 13.0, ch := 16.0, tint := WARM, big := 0.56) -> void:
	var nx := int((w - 8.0) / cw)
	var ny := int((h - 10.0) / ch)
	var x0 := x - nx * cw * 0.5
	for j in ny:
		for i in nx:
			var px := x0 + (i + (1.0 - big) * 0.5) * cw
			var py := y - h + 6.0 + j * ch
			m.rect(px, py, cw * big, ch * 0.6, Color("26343c"), Color("35464f"))
			if rng.randf() < share:
				lit.rect(px, py, cw * big, ch * 0.6, (tint if rng.randf() < 0.8 else COOL) * Color(1, 1, 1, rng.randf_range(0.65, 1.0)))


func roof_stuff(x: float, y: float, w: float, d: float, h: float) -> void:
	for k in 1 + int(w / 50.0):
		var p := Vector2(x + rng.randf_range(-0.36, 0.3) * w, y - h - d * rng.randf_range(0.45, 0.8))
		m.rect(p.x, p.y, 13, 7, Color("98a4a6"))
		m.rect(p.x, p.y + 7, 13, 5, Color("6a7679"))


func cottage(x: float, y: float) -> void:
	var w := rng.randf_range(50, 58)
	var wall := pick(PASTEL).darkened(0.12)
	var roof := pick(TILES)
	var h := 22.0
	house_box(x, y, w, 30, h, wall, roof)
	var o := 4.0
	var top := y - h - 30.0
	m.quad(Vector2(x - w * 0.5 + 12, top + 13), Vector2(x + w * 0.5 - 12, top + 13), Vector2(x + w * 0.5 + o, y - h + 4), Vector2(x - w * 0.5 - o, y - h + 4),
		roof.lightened(0.1), roof)
	m.quad(Vector2(x - w * 0.5 - o, top - 3), Vector2(x + w * 0.5 + o, top - 3), Vector2(x + w * 0.5 - 12, top + 13), Vector2(x - w * 0.5 + 12, top + 13),
		roof.darkened(0.25), roof.darkened(0.15))
	m.rect(x + w * 0.18, top - 4, 8, 13, Color("7d6a60"), Color("5a4d47"))
	m.rect(x - 4, y - 14, 9, 14, Color("4c3a32"))
	for q in [-17.0, 11.0]:
		m.rect(x + q, y - 14, 9, 8, Color("2d3b43"))
		if rng.randf() < 0.75:
			lit.rect(x + q, y - 14, 9, 8, WARM)
			glow.glow(Vector2(x + q + 4, y - 4), Vector2(24, 16), Color(1, 0.75, 0.4, 0.16), 10)
	m.rect(x - 3, y, 7, 14, Color("7b827d"))


func parked(x: float, y: float) -> void:
	var col := pick(["8f9aa0", "a35347", "4a6f92", "c7cbc6", "4b5257"])
	m.round_rect(Rect2(x - 7.5, y - 14, 15, 29), 4.0, col)
	m.rect(x - 5.5, y - 6, 11, 6, Color("222c32"))
	m.rect(x - 5.5, y + 7, 11, 4, Color("222c32"))


func sign_box(x: float, y: float, w: float, h: float, col: Color) -> void:
	m.rect(x - w * 0.5, y, w, h, col.darkened(0.35))
	lit.rect(x - w * 0.5 + 2, y + 2, w - 4, h - 4, col)
	glow.glow(Vector2(x, y + h * 0.5), Vector2(w * 0.9, h * 2.4), Color(col, 0.35))


func outline(r: Rect2, col: Color) -> void:
	var p := r.position
	var q := r.end
	glow.neon(p, Vector2(q.x, p.y), col)
	glow.neon(Vector2(q.x, p.y), q, col)
	glow.neon(Vector2(p.x, q.y), p, col)


func awning(x: float, y: float, w: float, a: Color, b: Color) -> void:
	var n := maxi(3, int(w / 9.0))
	for k in n:
		m.rect(x - w * 0.5 + k * w / n, y, w / n, 11, a if k % 2 == 0 else b, (a if k % 2 == 0 else b).darkened(0.2))


# ---------------------------------------------------------------- blocks

func _block(r: Rect2, kind: String) -> void:
	var c := r.get_center()
	var soft := kind in ["houses", "park"]
	if l.river.is_empty() or kind != "park":
		m.round_rect(r, 10.0, GRASS if soft else GROUND)
	match kind:
		"houses":
			for row in [r.position.y + 78.0, r.end.y - 18.0]:
				for k in 3:
					var x := r.position.x + r.size.x * (k + 0.5) / 3.0
					cottage(x, row)
					l.houses.append(Vector2(x, row - 20.0))
					tree(Vector2(x + 36, row - 4), 9.0)
			trees(Rect2(r.position.x + 8, c.y - 12, r.size.x - 16, 26), 7)
		"flats":
			for q in [[r.position.y + 84.0, 40.0, 0.86], [r.end.y - 10.0, 84.0, 0.0]]:
				if float(q[2]) > 0.0:
					_slab(c.x, q[0], r.size.x * float(q[2]), 30, q[1])
				else:
					for s in [-0.26, 0.26]:
						_slab(c.x + r.size.x * float(s), q[0], r.size.x * 0.42, 34, float(q[1]) - 8.0 + rng.randf() * 10.0)
			trees(Rect2(r.position.x + 6, r.position.y + 92, r.size.x - 12, 4), 6)
		"shops":
			var x := r.position.x
			for k in 3:
				var w := r.size.x / 3.0 - 8.0
				var h := rng.randf_range(46, 70)
				var y := r.end.y - 8.0
				var col := pick(BOXES).lightened(0.1)
				house_box(x + w * 0.5 + 4, y, w, 40, h, pick(PASTEL).darkened(0.2), pick(ROOFS))
				windows(x + w * 0.5 + 4, y - 24, w, h - 22, 0.6)
				m.rect(x + 9, y - 16, w - 10, 16, Color("2d3b43"))
				lit.rect(x + 9, y - 14, w - 10, 13, WARM)
				awning(x + w * 0.5 + 4, y - 26, w, col, Color("dfe0d8"))
				glow.glow(Vector2(x + w * 0.5 + 4, y + 6), Vector2(48, 22), Color(1, 0.8, 0.5, 0.3))
				x += w + 8.0
			_parking(Rect2(r.position + Vector2(14, 16), Vector2(r.size.x - 28, 62)))
		"warehouse":
			_hall(c.x, r.end.y - 14.0, r.size.x - 24.0, 92, 40, pick(["6f8794", "8a7a66"]))
			_boxes(Rect2(r.position + Vector2(12, 12), Vector2(r.size.x - 24, 44)))
		"yard":
			_boxes(r.grow(-14))
		"park":
			_park(r)
		"plaza":
			_plaza(r)
		"towers":
			_towers(r)


func _slab(x: float, y: float, w: float, d: float, h: float) -> void:
	house_box(x, y, w, d, h, pick(PASTEL).darkened(0.25), pick(ROOFS))
	windows(x, y, w, h)
	roof_stuff(x, y, w, d, h)
	m.rect(x - 6, y - 13, 12, 13, Color("333f45"))
	glow.glow(Vector2(x, y), Vector2(26, 14), Color(1, 0.8, 0.5, 0.3))


func _parking(r: Rect2) -> void:
	m.round_rect(r, 5.0, ROAD.lightened(0.04))
	var x := r.position.x + 14.0
	while x < r.end.x - 10.0:
		m.rect(x + 11, r.position.y + 10, 1.5, 36, Color(MARK, 0.5))
		if rng.randf() < 0.65:
			parked(x, r.position.y + 28.0)
		x += 23.0


func _boxes(r: Rect2) -> void:
	m.rect(r.position.x, r.position.y, r.size.x, r.size.y, GROUND.lightened(0.05))
	var y := r.position.y + 28.0
	while y <= r.end.y:
		var x := r.position.x + 26.0
		while x <= r.end.x - 24.0:
			if rng.randf() < 0.8 and l.dry(Vector2(x, y), 30.0):
				var n := rng.randi_range(1, 2)
				for k in n:
					var col := pick(BOXES)
					var yy := y - k * 13.0
					m.rect(x - 23, yy - 13, 46, 13, col.darkened(0.12), col.darkened(0.3))
					m.rect(x - 23, yy - 27, 46, 14, col)
					for s in 5:
						m.rect(x - 18 + s * 9, yy - 12, 1.5, 11, col.darkened(0.4))
			x += 50.0
		y += 44.0


func _hall(x: float, y: float, w: float, d: float, h: float, roof: Color) -> void:
	house_box(x, y, w, d, h, roof.darkened(0.3), roof)
	var k := x - w * 0.5 + 10.0
	while k < x + w * 0.5 - 4.0:
		m.rect(k, y - h - d + 3, 1.5, d - 6, roof.darkened(0.16))
		k += 12.0
	m.rect(x - w * 0.5, y - h - d * 0.5, w, 4, roof.lightened(0.2))
	var n := maxi(2, int(w / 58.0))
	for q in n:
		var px := x - w * 0.5 + w * (q + 0.5) / n
		m.rect(px - 15, y - 25, 30, 25, Color("4e5a60"), Color("39444a"))
		lit.rect(px - 13, y - 34, 26, 4, WARM)
		glow.glow(Vector2(px, y - 4), Vector2(34, 20), Color(1, 0.78, 0.45, 0.25))


func _park(r: Rect2) -> void:
	var c := r.get_center()
	if l.river.is_empty():
		m.ellipse(c, Vector2(r.size.x * 0.24, r.size.y * 0.2), Color("748078"), 22)
		m.ellipse(c, Vector2(r.size.x * 0.22, r.size.y * 0.18), WATER.lightened(0.08), 22)
	for k in int(r.get_area() / 2600.0):
		var p := Vector2(rng.randf_range(r.position.x + 12, r.end.x - 12), rng.randf_range(r.position.y + 14, r.end.y - 10))
		if l.river.is_empty() and ((p - c) / Vector2(r.size.x * 0.27, r.size.y * 0.24)).length() < 1.0:
			continue
		if k % 9 == 0 and l.dry(p, 14.0):
			m.rect(p.x - 10, p.y, 20, 5, Color("9a7a58"))
			lit.circle(p + Vector2(16, -8), 3.0, Color("fff0c4"), 8)
			glow.glow(p + Vector2(14, 0), Vector2(46, 40), Color(1.0, 0.82, 0.5, 0.28))
		else:
			tree(p, rng.randf_range(10.0, 16.0))


func _plaza(r: Rect2) -> void:
	var c := r.get_center()
	m.round_rect(r, 12.0, Color("515f66"))
	for k in 16:
		var d := Vector2.from_angle(TAU * k / 16.0)
		m.line(c + d * 74.0, c + d * Vector2(r.size.x, r.size.y) * 0.46, 2.0, Color(MARK, 0.25))
	m.circle(c, 72, Color("7f8f94"), 28)
	m.circle(c, 64, WATER.lightened(0.12), 28)
	for k in 28:
		var a := Vector2.from_angle(TAU * k / 28.0) * 72.0
		var b := Vector2.from_angle(TAU * (k + 1) / 28.0) * 72.0
		glow.neon(c + a, c + b, Color("4fe0e8"), 12.0)
	glow.glow(c, Vector2(60, 60), Color(0.6, 0.95, 1.0, 0.5), 20)
	for s in [-1.0, 1.0]:
		for k in 5:
			tree(Vector2(c.x + s * r.size.x * 0.4, r.position.y + r.size.y * (k + 0.5) / 5.0), 14.0)
			tree(Vector2(c.x + s * (110.0 + k * 22.0), r.position.y + 18.0), 10.0)


func _towers(r: Rect2) -> void:
	var n := maxi(2, int(r.size.x / 120.0))
	var hues := [Color("45d6ef"), Color("b7a8ff"), Color("ff7fb0"), Color("6fe6b0")]
	_parking(Rect2(r.position + Vector2(12, 8), Vector2(r.size.x - 24, 50)))
	for k in n:
		var w := r.size.x / n - 18.0
		var x := r.position.x + r.size.x * (k + 0.5) / n
		var y := r.end.y - 12.0
		var h := rng.randf_range(80, minf(160.0, r.size.y - 60.0))
		var wall := Color("4f6573").lerp(Color("6a7f94"), rng.randf())
		house_box(x, y, w, 40, h, wall, wall.lightened(0.12))
		windows(x, y - 14, w, h - 14, 0.55, 10, 12, COOL if rng.randf() < 0.5 else WARM, 0.76)
		m.rect(x - w * 0.3, y - 14, w * 0.6, 14, Color("22313a"))
		lit.rect(x - w * 0.3, y - 13, w * 0.6, 11, COOL)
		var col: Color = hues[rng.randi() % hues.size()]
		outline(Rect2(x - w * 0.5, y - h - 40, w, 40 + h * 0.6), col)
		if k % 2 == 0:
			m.circle(Vector2(x, y - h - 20), 14, wall.darkened(0.25), 16)
			m.circle(Vector2(x, y - h - 20), 9, wall.lightened(0.25), 16)
		else:
			roof_stuff(x, y, w, 40, h)
		glow.glow(Vector2(x, y + 2), Vector2(w * 0.7, 22), Color(col, 0.3))


# ---------------------------------------------------------------- the places

func _place(id: String, r: Rect2) -> void:
	var c := r.get_center()
	var y := r.end.y - 16.0
	if r.position.y > 200.0:
		m.round_rect(r, 10.0, GROUND.lightened(0.04))
	m.rect(c.x - 13, y, 26, 30, ROAD.lightened(0.07))
	match id:
		"home":
			m.round_rect(r, 10.0, GRASS)
			m.rect(c.x - 13, y, 26, 30, ROAD.lightened(0.07))
			trees(Rect2(r.position + Vector2(10, 14), Vector2(r.size.x - 20, 50)), 9)
			house_box(c.x, y, 150, 52, 56, Color("a7a08f"), Color("4a5b5d"))
			m.rect(c.x - 20, y - 32, 40, 32, Color("55646a"), Color("3f4c52"))
			for k in 4:
				m.rect(c.x - 20, y - 28 + k * 8, 40, 1.5, Color("2f3a3f"))
			for s in [-52.0, 52.0]:
				m.rect(c.x + s - 14, y - 30, 28, 18, Color("2d3b43"))
				lit.rect(c.x + s - 13, y - 29, 26, 16, WARM)
				glow.glow(Vector2(c.x + s, y - 6), Vector2(40, 26), Color(1, 0.78, 0.45, 0.3))
			sign_box(c.x, y - 50, 84, 13, UI.GREEN)
			outline(Rect2(c.x - 75, y - 108, 150, 60), UI.GREEN)
			for s in [-94.0, 94.0]:
				tree(Vector2(c.x + s, y - 8), 14)
		"shop":
			house_box(c.x, y, 176, 60, 62, Color("8fa1ac"), Color("5d6d78"))
			roof_stuff(c.x, y, 176, 60, 62)
			m.rect(c.x - 82, y - 36, 164, 36, Color("2d3b43"))
			for k in 6:
				lit.rect(c.x - 80 + k * 27, y - 34, 24, 32, Color("dff3ff"))
			sign_box(c.x, y - 57, 120, 16, Color("6fd6f2"))
			glow.glow(Vector2(c.x, y + 4), Vector2(130, 36), Color(0.7, 0.9, 1.0, 0.4))
			_parking(Rect2(r.position + Vector2(12, 10), Vector2(r.size.x - 24, 54)))
		"radio", "port_market":
			for row in 3:
				for k in 4:
					var x := r.position.x + r.size.x * (k + 0.5) / 4.0
					var yy := r.position.y + 62.0 + row * 56.0
					if row == 2 and (k == 1 or k == 2):
						continue
					var col := pick(BOXES)
					m.rect(x - 21, yy - 12, 42, 14, Color("6b5a4c"), Color("4e433b"))
					m.rect(x - 24, yy - 34, 48, 14, col.darkened(0.25))
					awning(x, yy - 21, 48, col, Color("e4e2d6"))
					lit.circle(Vector2(x, yy - 6), 3.0, WARM, 8)
					glow.glow(Vector2(x, yy), Vector2(38, 26), Color(1, 0.76, 0.42, 0.35))
			if id == "radio":
				var t := Vector2(c.x, r.position.y - 6.0)
				for s in [-1.0, 1.0]:
					over.line(Vector2(c.x + s * 18, y - 60), t, 3.0, Color("c9614c"))
				for k in 6:
					var f := k / 6.0
					over.line(Vector2(c.x - 18 * (1 - f), lerpf(y - 60, t.y, f)), Vector2(c.x + 18 * (1 - f), lerpf(y - 60, t.y, f)), 2.0, Color("d8d8d0"))
				lit.circle(t, 5, UI.DANGER)
				glow.glow(t, Vector2(40, 40), Color(1, 0.3, 0.2, 0.6))
			else:
				over.rect(c.x - 3, y - 84, 6, 60, Color("d8d8d0"))
				over.poly(PackedVector2Array([Vector2(c.x + 3, y - 84), Vector2(c.x + 34, y - 74), Vector2(c.x + 3, y - 64)]), Color("3f7fa8"))
		"pawn":
			for s in [-68.0, 68.0]:
				_slab(c.x + s, y, 62, 34, 66)
			house_box(c.x, y, 72, 40, 92, Color("8c6d58"), Color("6b4f49"))
			windows(c.x, y - 40, 72, 50, 0.6)
			m.rect(c.x - 30, y - 24, 60, 24, Color("2d3b43"))
			lit.rect(c.x - 28, y - 22, 56, 20, WARM)
			sign_box(c.x, y - 40, 62, 13, UI.GOLD)
			for q in [Vector2(-9, -106), Vector2(9, -106), Vector2(0, -92)]:
				m.circle(Vector2(c.x, y) + q, 8, UI.GOLD, 14)
				m.circle(Vector2(c.x - 2, y - 3) + q, 3, Color("fff3c0"), 8)
			glow.glow(Vector2(c.x, y - 100), Vector2(44, 40), Color(1, 0.8, 0.3, 0.4))
		"scrap":
			m.round_rect(r, 8.0, Color("6a5d4e"))
			for k in 34:
				var p := Vector2(rng.randf_range(r.position.x + 24, r.end.x - 24), rng.randf_range(r.position.y + 40, r.end.y - 60))
				m.rect(p.x - 13, p.y - 7, 26, 13, pick(["7d8a8f", "96604a", "5a666b", "a08a5a", "4a6f92"]), Color("3f3a36"))
			var px := r.position.x
			while px < r.end.x - 4:
				if absf(px - c.x) > 24:
					m.rect(px, r.end.y - 14, 9, 14, Color("8a8f86"), Color("5d625c"))
				px += 11.0
			house_box(r.position.x + 40, y - 6, 54, 24, 26, Color("b98b3d"), Color("7a6f69"))
			lit.rect(r.position.x + 22, y - 24, 14, 10, WARM)
			over.line(Vector2(c.x + 50, y - 40), Vector2(c.x + 50, r.position.y + 10), 6, Color("d9a13c"))
			over.line(Vector2(c.x + 50, r.position.y + 14), Vector2(c.x - 30, r.position.y + 34), 5, Color("d9a13c"))
			over.line(Vector2(c.x - 30, r.position.y + 34), Vector2(c.x - 30, r.position.y + 74), 1.5, Color("d8d8d0"))
			over.circle(Vector2(c.x - 30, r.position.y + 80), 10, Color("58666c"), 14)
			glow.glow(Vector2(c.x + 50, y - 40), Vector2(80, 60), Color(1, 0.75, 0.4, 0.35))
		"club":
			house_box(c.x, y, 160, 54, 66, Color("4a4568"), Color("39364f"))
			m.rect(c.x - 16, y - 30, 32, 30, Color("1f1d2c"))
			lit.rect(c.x - 13, y - 28, 26, 27, Color("d6a8ff"))
			for s in [-52.0, 52.0]:
				m.rect(c.x + s - 20, y - 40, 40, 26, Color("26243a"))
				lit.rect(c.x + s - 18, y - 38, 36, 22, Color("6f8cff"))
			sign_box(c.x, y - 60, 96, 15, Color("ff7fd0"))
			outline(Rect2(c.x - 80, y - 120, 160, 116), Color("b06bff"))
			glow.glow(Vector2(c.x, y), Vector2(130, 44), Color(0.75, 0.4, 1, 0.5))
			_parking(Rect2(r.position + Vector2(12, 8), Vector2(r.size.x - 24, 54)))
		"auction":
			house_box(c.x, y - 8, 170, 60, 62, Color("b7ad98"), Color("7c8488"))
			m.poly(PackedVector2Array([Vector2(c.x - 92, y - 60), Vector2(c.x, y - 96), Vector2(c.x + 92, y - 60)]), Color("cfc6b2"))
			for k in 7:
				var x := c.x - 72.0 + k * 24.0
				m.rect(x - 4, y - 58, 8, 50, Color("e0d8c4"), Color("a79f8c"))
			for k in 5:
				lit.rect(c.x - 58 + k * 24 + 6, y - 50, 8, 34, WARM)
			m.rect(c.x - 92, y - 8, 184, 5, Color("c9c1ae"))
			m.rect(c.x - 98, y - 3, 196, 5, Color("b0a896"))
			glow.glow(Vector2(c.x, y - 20), Vector2(130, 50), Color(1, 0.82, 0.5, 0.45))
			trees(Rect2(r.position + Vector2(8, 10), Vector2(r.size.x - 16, 34)), 8)
		"tech_surplus":
			_hall(c.x, y, minf(r.size.x - 60, 330), 108, 56, Color("60788a"))
			sign_box(c.x, y - 54, 130, 15, Color("ffb43d"))
			for k in 9:
				m.rect(c.x - 162 + k * 38, y + 4, 20, 5, UI.WARN if k % 2 == 0 else Color("2b3236"))
			_boxes(Rect2(r.position + Vector2(14, 10), Vector2(r.size.x - 28, 34)))
		_:
			_station(id, r, y)


func _station(id: String, r: Rect2, y: float) -> void:
	var c := r.get_center()
	var tech := id == "tech_station"
	var wall := Color("6f8796") if tech else (Color("7f98a3") if id == "port_station" else Color("b08a6c"))
	m.rect(r.position.x - 10, 82, r.size.x + 20, 12, Color("8b9698"))
	house_box(c.x, y + 8, r.size.x, 34, 44, wall, wall.darkened(0.3))
	for k in 7:
		var x := r.position.x + r.size.x * (k + 0.5) / 7.0
		m.rect(x - 8, y - 26, 16, 24, Color("2d3b43"))
		m.circle(Vector2(x, y - 26), 8, Color("2d3b43"), 12)
		lit.rect(x - 7, y - 26, 14, 23, COOL if tech else WARM)
	m.rect(c.x - 17, y - 76, 34, 84, wall.lightened(0.1), wall.darkened(0.1))
	m.circle(Vector2(c.x, y - 56), 12, Color("f1efe2"), 18)
	lit.circle(Vector2(c.x, y - 56), 11, Color("fff6d8"), 18)
	over.line(Vector2(c.x, y - 56), Vector2(c.x, y - 64), 2, Color("2b3236"))
	over.line(Vector2(c.x, y - 56), Vector2(c.x + 6, y - 53), 2, Color("2b3236"))
	glow.glow(Vector2(c.x, y - 56), Vector2(40, 40), Color(1, 0.9, 0.6, 0.45))
	if tech:
		outline(Rect2(r.position.x, y - 70, r.size.x, 74), Color("45d6ef"))


# ---------------------------------------------------------------- city extras

func _outskirts() -> void:
	var xs: Array = l.plan.xs
	var ys: Array = l.plan.ys
	var edge := l.hw + 26.0
	for k in 150:
		var p := Vector2(rng.randf_range(0, l.world.x), rng.randf_range(100, l.world.y))
		var out: bool = p.x < float(xs[0]) - edge or p.x > float(xs[-1]) + edge or p.y > float(ys[-1]) + edge \
			or p.y < float(ys[0]) - edge
		for e in l.exits:
			var n: Vector2 = l.nodes[e]
			if absf(p.y - n.y) < edge and (n.x < 0) == (p.x < 400) and n.y < l.world.y or n.y > l.world.y and absf(p.x - n.x) < edge:
				out = false
		for q in l.places:
			if (l.places[q].rect as Rect2).grow(24).has_point(p):
				out = false
		if float(l.plan.sea) > 0.0 and p.y > float(ys[-1]):
			out = false
		if out:
			tree(p, rng.randf_range(10, 17))


func _harbour() -> void:
	var sea: float = l.plan.sea
	m.rect(-100, sea - 14, 948, 14, Color("9aa4a3"), Color("5c676a"))
	m.rect(972, sea - 14, 700, 14, Color("9aa4a3"), Color("5c676a"))
	_boxes(Rect2(40, 1206, 780, 82))
	_boxes(Rect2(1000, 1206, 450, 82))
	for x in [250.0, 620.0, 1240.0]:
		var col := Color("d98a3c")
		for s in [-34.0, 34.0]:
			over.line(Vector2(x + s, sea - 8), Vector2(x + s, sea - 120), 6, col.darkened(0.12))
		over.rect(x - 40, sea - 128, 80, 12, col, col.darkened(0.25))
		over.line(Vector2(x, sea - 122), Vector2(x, sea + 96), 9, col)
		over.line(Vector2(x, sea - 160), Vector2(x, sea + 80), 2, Color("d8d8d0"))
		over.rect(x - 11, sea + 30, 22, 14, Color("e8e4d8"), Color("8f9490"))
		lit.circle(Vector2(x, sea + 96), 4, UI.DANGER, 8)
		glow.glow(Vector2(x, sea + 96), Vector2(30, 30), Color(1, 0.3, 0.2, 0.5))
		glow.glow(Vector2(x, sea - 40), Vector2(110, 70), Color(1, 0.78, 0.45, 0.35))
	m.rect(1090, sea, 44, 230, Color("8c857a"), Color("6b665e"))
	var y := sea + 8.0
	while y < sea + 230:
		m.rect(1090, y, 44, 2, Color("5a554e"))
		y += 12.0
	m.ellipse(Vector2(1112, sea + 262), Vector2(66, 44), Color("7b8078"), 18)
	for k in 4:
		m.rect(1112 - 15 + k, sea + 262 - (k + 1) * 26, 30 - k * 2, 26, Color("d8d5cb") if k % 2 == 0 else Color("c0503f"))
	m.rect(1102, sea + 144, 20, 14, Color("37444a"))
	lit.circle(Vector2(1112, sea + 151), 8, Color("fff0b0"))
	glow.glow(Vector2(1112, sea + 151), Vector2(150, 110), Color(1, 0.9, 0.55, 0.6), 20)


func _monorail() -> void:
	var y := float(l.plan.ys[2])
	for x in range(-40, int(l.world.x) + 80, 150):
		over.circle(Vector2(x, y), 6, Color("8f9ca2"), 10)
	over.rect(-100, y + 4, l.world.x + 200, 5, Color(0, 0, 0, 0.2))
	over.rect(-100, y - 5, l.world.x + 200, 8, Color("a9b7bd"), Color("7f8d93"))
	glow.neon(Vector2(-100, y - 1), Vector2(l.world.x + 100, y - 1), Color(0.3, 0.84, 0.94, 0.5), 7.0)
