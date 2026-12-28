extends RefCounted
## Street plan of one city as plain data: grid nodes, right-hand lanes, blocks, places, and the van's route.
## Roads run between grid nodes; `skip` removes edges ("h1,2": from node 1,2 to the right, "v": down).
## `blocks` gives the character of the block whose top left cell is "col,row"; `exits` lead out of the map.

const SIDE := 12.0
const PLANS := {
	"c1": {"w": 1500.0, "h": 1900.0, "hw": 30.0, "lane": 14.0, "cars": 24,
		"xs": [110.0, 430.0, 750.0, 1070.0, 1390.0], "ys": [240.0, 540.0, 840.0, 1140.0, 1440.0, 1740.0],
		"skip": ["v2,4"], "exits": ["l1", "l4", "r2", "r3", "b1", "b3"],
		"places": {"station": [0, -1], "auction": [2, 0], "radio": [3, 1], "shop": [1, 1], "home": [2, 2], "pawn": [0, 3],
			"club": [2, 3], "scrap": [3, 4]},
		"blocks": {"0,0": "flats", "1,0": "houses", "3,0": "houses", "0,1": "houses", "0,2": "park", "1,2": "park", "3,2": "flats",
			"1,3": "park", "3,3": "houses", "0,4": "houses", "1,4": "park"},
		"river": [[-80, 1010], [110, 1000], [300, 960], [430, 985], [560, 1030], [620, 1140], [585, 1300], [600, 1440],
			[645, 1600], [610, 1740], [620, 1980]], "river_w": 104.0, "sea": 0.0},
	"c2": {"w": 1500.0, "h": 1900.0, "hw": 30.0, "lane": 14.0, "cars": 20,
		"xs": [110.0, 430.0, 750.0, 1070.0, 1390.0], "ys": [240.0, 540.0, 840.0, 1140.0],
		"skip": ["h2,1"], "exits": ["l1", "l3", "r2", "r3"],
		"places": {"port_station": [3, -1], "port_market": [1, 1]},
		"blocks": {"0,0": "flats", "1,0": "shops", "2,0": "park", "3,0": "warehouse", "0,1": "houses", "3,1": "yard",
			"0,2": "warehouse", "1,2": "yard", "2,2": "park", "3,2": "shops"},
		"river": [[900, -60], [905, 400], [915, 700], [905, 1000], [910, 1420]], "river_w": 96.0, "sea": 1360.0},
	"c3": {"w": 1500.0, "h": 1900.0, "hw": 40.0, "lane": 19.0, "cars": 26,
		"xs": [120.0, 480.0, 1020.0, 1380.0], "ys": [240.0, 600.0, 960.0, 1320.0, 1690.0],
		"skip": ["v1,3"], "exits": ["l1", "l3", "r1", "r2", "b2"],
		"places": {"tech_station": [0, -1], "tech_surplus": [1, 2]},
		"blocks": {"0,0": "towers", "1,0": "towers", "2,0": "towers", "0,1": "towers", "1,1": "plaza", "2,1": "towers",
			"0,2": "park", "2,2": "towers", "0,3": "plaza", "2,3": "towers"},
		"river": [], "river_w": 0.0, "sea": 0.0},
}

var id := ""
var plan: Dictionary
var world := Vector2.ZERO
var hw := 30.0
var off := 14.0
var box := 44.0                         ## half size of a crossing: lanes end this far from the node
var nodes: Array[Vector2] = []
var near: Array[PackedInt32Array] = []  ## neighbours of every node
var exits := {}                         ## node index -> true
var lanes: Array[Dictionary] = []       ## {a, b, p0, p1, dir, len, next: PackedInt32Array}
var lane_at := {}                       ## Vector2i(a, b) -> lane index
var blocks: Array[Dictionary] = []      ## {rect (inner), kind}
var places := {}                        ## id -> {pos (on the road), a, b, door, pin, rect}
var houses: Array[Vector2] = []         ## doors of private houses, filled by the builder
var river := PackedVector2Array()


func _init(city: String) -> void:
	id = city
	plan = PLANS[city]
	world = Vector2(plan.w, plan.h)
	hw = plan.hw
	off = plan.lane
	box = hw + 14.0
	var ctl := PackedVector2Array()
	for p in plan.river:
		ctl.append(Vector2(p[0], p[1]))
	for i in ctl.size() - 1:
		for k in 8:
			river.append(ctl[i].cubic_interpolate(ctl[i + 1], ctl[maxi(i - 1, 0)], ctl[mini(i + 2, ctl.size() - 1)], k / 8.0))
	if not ctl.is_empty():
		river.append(ctl[ctl.size() - 1])
	_graph()
	_blocks()
	_places()


func skipped(k: String) -> bool:
	return k in (plan.skip as Array)


func _graph() -> void:
	var xs: Array = plan.xs
	var ys: Array = plan.ys
	for j in ys.size():
		for i in xs.size():
			nodes.append(Vector2(xs[i], ys[j]))
			near.append(PackedInt32Array())
	var nx := xs.size()
	for j in ys.size():
		for i in nx:
			if i < nx - 1 and not skipped("h%d,%d" % [i, j]):
				_join(j * nx + i, j * nx + i + 1)
			if j < ys.size() - 1 and not skipped("v%d,%d" % [i, j]):
				_join(j * nx + i, (j + 1) * nx + i)
	for e in plan.exits:
		var s := str(e)
		var k := int(s.substr(1))
		var from := 0
		var at := Vector2.ZERO
		match s[0]:
			"l":
				from = k * nx
				at = Vector2(-70, ys[k])
			"r":
				from = k * nx + nx - 1
				at = Vector2(world.x + 70, ys[k])
			"b":
				from = (ys.size() - 1) * nx + k
				at = Vector2(xs[k], world.y + 70)
		nodes.append(at)
		near.append(PackedInt32Array())
		exits[nodes.size() - 1] = true
		_join(from, nodes.size() - 1)
	for a in nodes.size():
		for b in near[a]:
			var d := (nodes[b] - nodes[a]).normalized()
			var r := right(d) * off
			var p0 := nodes[a] + d * (0.0 if exits.has(a) else box) + r
			var p1 := nodes[b] - d * (0.0 if exits.has(b) else box) + r
			lane_at[Vector2i(a, b)] = lanes.size()
			lanes.append({"a": a, "b": b, "p0": p0, "p1": p1, "dir": d, "len": p0.distance_to(p1), "next": PackedInt32Array()})
	for l in lanes:
		var nxt := PackedInt32Array()
		for c in near[int(l.b)]:
			if c != int(l.a):
				nxt.append(int(lane_at[Vector2i(int(l.b), c)]))
		l.next = nxt


func _join(a: int, b: int) -> void:
	near[a].append(b)
	near[b].append(a)


static func right(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


func _blocks() -> void:
	var xs: Array = plan.xs
	var ys: Array = plan.ys
	var seen := {}
	for j in ys.size() - 1:
		for i in xs.size() - 1:
			if seen.has(Vector2i(i, j)):
				continue
			var i2 := i
			var j2 := j
			while i2 < xs.size() - 2 and skipped("v%d,%d" % [i2 + 1, j]):
				i2 += 1
			while j2 < ys.size() - 2 and skipped("h%d,%d" % [i, j2 + 1]):
				j2 += 1
			for a in range(i, i2 + 1):
				for b in range(j, j2 + 1):
					seen[Vector2i(a, b)] = true
			var p := Vector2(xs[i], ys[j])
			var r := Rect2(p, Vector2(xs[i2 + 1], ys[j2 + 1]) - p).grow(-(hw + SIDE))
			blocks.append({"rect": r, "kind": str((plan.blocks as Dictionary).get("%d,%d" % [i, j], ""))})


func _places() -> void:
	var xs: Array = plan.xs
	var ys: Array = plan.ys
	var nx := xs.size()
	for pid in plan.places:
		var c := int(plan.places[pid][0])
		var r := int(plan.places[pid][1])
		var m := hw + SIDE
		var top := 104.0 if r < 0 else float(ys[r]) + m
		var road := float(ys[r + 1])
		var rect := Rect2(float(xs[c]) + m, top, float(xs[c + 1]) - float(xs[c]) - m * 2.0, road - m - top)
		var x := rect.get_center().x
		places[pid] = {"pos": Vector2(x, road), "a": (r + 1) * nx + c, "b": (r + 1) * nx + c + 1, "rect": rect,
			"door": Vector2(x, road - hw - 2.0), "pin": Vector2(x, rect.end.y - 60.0)}


func dry(p: Vector2, margin := 10.0) -> bool:
	if float(plan.sea) > 0.0 and p.y > float(plan.sea) - margin:
		return false
	var lim := pow(float(plan.river_w) * 0.5 + margin, 2.0)
	for q in river:
		if q.distance_squared_to(p) < lim:
			return false
	return true


## Turn between two lanes: a point of the curve, t 0..1.
func turn(l1: int, l2: int, t: float) -> Vector2:
	var p0: Vector2 = lanes[l1].p1
	var p1: Vector2 = lanes[l2].p0
	return curve(p0, p1, lanes[l1].dir, lanes[l2].dir, t)


static func curve(p0: Vector2, p1: Vector2, d1: Vector2, d2: Vector2, t: float) -> Vector2:
	if absf(d1.dot(d2)) > 0.7:
		return p0.lerp(p1, t)
	var c := Vector2(p1.x, p0.y) if absf(d1.x) > absf(d1.y) else Vector2(p0.x, p1.y)
	return p0.lerp(c, t).lerp(c.lerp(p1, t), t)


## Crossings the van passes on the shortest way between two places (Dijkstra).
func path(from: String, to: String) -> PackedInt32Array:
	var f: Dictionary = places[from]
	var g: Dictionary = places[to]
	var out := PackedInt32Array()
	if int(f.a) == int(g.a) and int(f.b) == int(g.b):
		return out
	var dist := PackedFloat32Array()
	dist.resize(nodes.size())
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(nodes.size())
	prev.fill(-1)
	for k in [int(f.a), int(f.b)]:
		dist[k] = nodes[k].distance_to(f.pos)
	var open := {}
	for k in nodes.size():
		open[k] = true
	while not open.is_empty():
		var best := -1
		for k in open:
			if best < 0 or dist[k] < dist[best]:
				best = k
		open.erase(best)
		for n in near[best]:
			var d := dist[best] + nodes[best].distance_to(nodes[n])
			if d < dist[n]:
				dist[n] = d
				prev[n] = best
	var last := int(g.a)
	if dist[int(g.b)] + nodes[int(g.b)].distance_to(g.pos) < dist[last] + nodes[last].distance_to(g.pos):
		last = int(g.b)
	while last >= 0:
		out.insert(0, last)
		last = prev[last]
	return out


## The van's line from door to door along the right-hand lanes.
func route(from: String, to: String) -> PackedVector2Array:
	var f: Dictionary = places[from]
	var g: Dictionary = places[to]
	var way := path(from, to)
	var out := PackedVector2Array([f.door])
	var p: Vector2 = f.pos
	var d: Vector2 = ((nodes[way[0]] if not way.is_empty() else Vector2(g.pos)) - p).normalized()
	out.append(p + d * 40.0 + right(d) * off)
	for i in way.size():
		var n := nodes[way[i]]
		var after: Vector2 = nodes[way[i + 1]] if i + 1 < way.size() else Vector2(g.pos)
		var d2 := (after - n).normalized()
		var a := n - d * box + right(d) * off
		var b := n + d2 * box + right(d2) * off
		out.append(a)
		if absf(d.dot(d2)) < 0.7:
			for k in range(1, 8):
				out.append(curve(a, b, d, d2, k / 8.0))
		out.append(b)
		d = d2
	out.append(Vector2(g.pos) - d * 40.0 + right(d) * off)
	out.append(g.door)
	return out
