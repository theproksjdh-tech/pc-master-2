extends Node2D
## Cars of the city: they follow the lanes of the layout, keep their distance, stop at the lights, give way in
## the crossing and turn along curves. One MultiMesh per layer; no allocations per frame.
## The player's van is not simulated here: set van_on / van_pos / van_dir and the traffic makes room for it.

const Layout := preload("res://scripts/city/city_layout.gd")
const CityMesh := preload("res://scripts/city/city_mesh.gd")
const CYCLE := 11.0
const COLORS := ["d9dcd6", "8d989d", "c4574a", "4d7fae", "e0b23f", "5f8f73", "565f66", "b98a5a"]


class Car:
	var lane := 0
	var nxt := -1
	var s := 0.0
	var v := 0.0
	var top := 90.0
	var turning := false
	var tlen := 1.0
	var size := 30.0
	var side := 0.0
	var pos := Vector2.ZERO
	var dir := Vector2.RIGHT


var l: Layout
var cars: Array[Car] = []
var time := 0.0
var van_on := false
var van_pos := Vector2.ZERO
var van_dir := Vector2.RIGHT
var lamps := MultiMeshInstance2D.new()
var beams := MultiMeshInstance2D.new()
var _body := MultiMeshInstance2D.new()
var _lamp_lane := PackedInt32Array()
var _lamp_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	add_child(_body)


func setup(layout: Layout) -> void:
	l = layout
	_rng.seed = 7
	cars.clear()
	var used := {}
	for k in int(l.plan.cars):
		var lane := _rng.randi() % l.lanes.size()
		while used.has(lane) or l.exits.has(int(l.lanes[lane].b)):
			lane = _rng.randi() % l.lanes.size()
		used[lane] = true
		var c := Car.new()
		c.lane = lane
		c.s = _rng.randf_range(20.0, float(l.lanes[lane].len) - 30.0)
		c.top = _rng.randf_range(70.0, 105.0)
		c.size = 44.0 if k % 6 == 5 else 30.0
		c.v = c.top
		_choose(c)
		cars.append(c)
	_fill(_body, _car_mesh(), cars.size())
	_fill(beams, _beam_mesh(), cars.size())
	for i in cars.size():
		_body.multimesh.set_instance_color(i, Color(str(COLORS[i % COLORS.size()])))
		beams.multimesh.set_instance_color(i, Color.WHITE)
	_lamp_lane.clear()
	for i in l.lanes.size():
		if l.near[int(l.lanes[i].b)].size() >= 3:
			_lamp_lane.append(i)
	var dot := CityMesh.new()
	dot.circle(Vector2.ZERO, 6.0, Color("1a2024"), 10)
	dot.circle(Vector2.ZERO, 4.0, Color.WHITE, 10)
	_fill(lamps, dot.mesh(), _lamp_lane.size())
	for i in _lamp_lane.size():
		var ln: Dictionary = l.lanes[_lamp_lane[i]]
		lamps.multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2(ln.p1) + Layout.right(ln.dir) * (l.hw - l.off + 5.0)))
	_lamp_t = 0.0
	step(0.0)


func _fill(node: MultiMeshInstance2D, mesh: Mesh, n: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.custom_aabb = AABB(Vector3(-200, -200, -1), Vector3(l.world.x + 400, l.world.y + 400, 2))
	node.multimesh = mm


func _car_mesh() -> ArrayMesh:
	var b := CityMesh.new()
	b.round_rect(Rect2(-13, -5, 31, 15), 4.0, Color(0, 0, 0, 0.28))
	b.round_rect(Rect2(-15, -7.5, 30, 15), 5.0, Color.WHITE)
	b.rect(3, -5.5, 5, 11, Color("1c262c"))
	b.rect(-12, -5, 4, 10, Color("1c262c"))
	b.rect(-7, -5.5, 9, 11, Color(0.86, 0.86, 0.86))
	b.rect(13, -6, 2.5, 3.5, Color("fff4cc"))
	b.rect(13, 2.5, 2.5, 3.5, Color("fff4cc"))
	return b.mesh()


func _beam_mesh() -> ArrayMesh:
	var b := CityMesh.new()
	b.glow(Vector2(34, 0), Vector2(30, 13), Color(1.0, 0.9, 0.62, 0.5))
	b.glow(Vector2(-16, 0), Vector2(9, 10), Color(1.0, 0.16, 0.1, 0.8), 10)
	return b.mesh()


func _choose(c: Car) -> void:
	var n: PackedInt32Array = l.lanes[c.lane].next
	c.nxt = n[_rng.randi() % n.size()] if not n.is_empty() else -1
	if c.nxt >= 0:
		var a: Vector2 = l.lanes[c.lane].p1
		var b: Vector2 = l.lanes[c.nxt].p0
		c.tlen = a.distance_to(b) * (1.0 if absf(Vector2(l.lanes[c.lane].dir).dot(l.lanes[c.nxt].dir)) > 0.7 else 1.15)


## 0 green, 1 yellow, 2 red for a lane that ends at a crossing.
func light(lane: int) -> int:
	var n := int(l.lanes[lane].b)
	if l.near[n].size() < 3:
		return 0
	var d: Vector2 = l.lanes[lane].dir
	var across := absf(d.x) > 0.5
	if van_on and l.nodes[n].distance_to(van_pos) < 340.0:
		return 0 if across == (absf(van_dir.x) > 0.5) else 2
	var t := fposmod(time + n * 2.7 + (0.0 if across else CYCLE * 0.5), CYCLE)
	return 0 if t < 4.1 else (1 if t < 4.9 else 2)


## May this car drive into the crossing now?
func _enter(c: Car) -> bool:
	if light(c.lane) != 0:
		return false
	var node := int(l.lanes[c.lane].b)
	var d1: Vector2 = l.lanes[c.lane].dir
	var left := d1.cross(l.lanes[c.nxt].dir) < -0.5
	for o in cars:
		if o == c:
			continue
		if o.turning:
			if o.lane != c.lane and int(l.lanes[o.lane].b) == node:
				var d2: Vector2 = l.lanes[o.lane].dir
				var facing := d1.dot(d2) < -0.7
				if not facing or left or d2.cross(l.lanes[o.nxt].dir) < -0.5:
					return false
			elif o.lane == c.lane and o.nxt == c.nxt and o.s < o.size + 8.0:
				return false
		elif o.lane == c.nxt and o.s < (o.size + c.size) * 0.5 + 12.0:
			return false
	return true


func step(dt: float) -> void:
	time += dt
	for i in cars.size():
		var c := cars[i]
		var lane: Dictionary = l.lanes[c.lane]
		var total: float = c.tlen if c.turning else float(lane.len)
		var left := total - c.s
		var gap := 9999.0
		for o in cars:
			if o == c:
				continue
			var half := (o.size + c.size) * 0.5
			if o.turning == c.turning and o.lane == c.lane and (not c.turning or o.nxt == c.nxt):
				if o.s > c.s:
					gap = minf(gap, o.s - c.s - half)
			elif c.turning:
				if not o.turning and o.lane == c.nxt:
					gap = minf(gap, left + o.s - half)
			elif o.turning and o.lane == c.lane:
				gap = minf(gap, left + o.s - half)
		var want := c.top
		if c.turning:
			if absf(Vector2(lane.dir).dot(l.lanes[c.nxt].dir)) < 0.7:
				want = 52.0
		elif c.nxt >= 0 and left < 110.0 + c.size * 0.5:
			if absf(Vector2(lane.dir).dot(l.lanes[c.nxt].dir)) < 0.7:
				want = minf(want, 52.0 + left * 0.7)
			if not _enter(c):
				gap = minf(gap, left - c.size * 0.5 + 6.0)
		want = clampf((gap - 8.0) * 1.7, 0.0, want)
		c.v = move_toward(c.v, want, (320.0 if want < c.v else 80.0) * dt)
		c.s += c.v * dt
		if c.s >= total:
			if c.turning:
				c.turning = false
				c.lane = c.nxt
				c.s -= total
				_choose(c)
			elif c.nxt < 0:
				_leave(c)
			elif _enter(c):
				c.turning = true
				c.s -= total
			else:
				c.s = total
				c.v = 0.0
		_put(c, dt)
		var tf := Transform2D(c.dir.angle(), c.pos)
		if c.size > 40.0:
			tf = Transform2D(c.dir.angle(), Vector2(c.size / 30.0, 1.08), 0.0, c.pos)
		_body.multimesh.set_instance_transform_2d(i, tf)
		beams.multimesh.set_instance_transform_2d(i, tf)
	_lamp_t -= dt
	if _lamp_t <= 0.0:
		_lamp_t = 0.2
		for i in _lamp_lane.size():
			var st := light(_lamp_lane[i])
			lamps.multimesh.set_instance_color(i, UI.GREEN if st == 0 else (UI.WARN if st == 1 else UI.DANGER))


func _put(c: Car, dt: float) -> void:
	var lane: Dictionary = l.lanes[c.lane]
	var room := 0.0
	if van_on and van_dir.dot(c.dir) > 0.7:
		var rel := c.pos - van_pos
		var ahead := rel.dot(van_dir)
		if ahead > -60.0 and ahead < 260.0 and absf(rel.cross(van_dir)) < 34.0:
			room = 8.0
	c.side = move_toward(c.side, room, 45.0 * dt)
	if c.turning:
		var t := clampf(c.s / c.tlen, 0.0, 1.0)
		c.pos = l.turn(c.lane, c.nxt, t)
		c.dir = (l.turn(c.lane, c.nxt, minf(t + 0.06, 1.0)) - l.turn(c.lane, c.nxt, maxf(t - 0.06, 0.0))).normalized()
	else:
		c.dir = lane.dir
		c.pos = Vector2(lane.p0) + c.dir * c.s
	c.pos += Layout.right(c.dir) * c.side


## Out of the map: come back in by another road as soon as there is room.
func _leave(c: Car) -> void:
	var keys := l.exits.keys()
	var n := int(keys[_rng.randi() % keys.size()])
	var lane := int(l.lane_at[Vector2i(n, l.near[n][0])])
	for o in cars:
		if o != c and o.lane == lane and not o.turning and o.s < 70.0:
			c.s = float(l.lanes[c.lane].len)
			c.v = 0.0
			return
	c.lane = lane
	c.s = 0.0
	_choose(c)
