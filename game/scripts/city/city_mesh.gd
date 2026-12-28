extends RefCounted
## Collects coloured 2D triangles into one ArrayMesh, so a whole city layer is a single draw call.

var v := PackedVector2Array()
var c := PackedColorArray()
var ix := PackedInt32Array()


func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if ix.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = ix
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func quad(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, top: Color, bottom: Color) -> void:
	var n := v.size()
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p3)
	c.append(top)
	c.append(top)
	c.append(bottom)
	c.append(bottom)
	for k in [0, 1, 2, 0, 2, 3]:
		ix.append(n + k)


func rect(x: float, y: float, w: float, h: float, top: Color, bottom := Color(0, 0, 0, 0)) -> void:
	quad(Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h), top, bottom if bottom.a > 0.0 else top)


## Convex polygon with a soft one pixel rim.
func poly(pts: PackedVector2Array, col: Color, rim := 1.4) -> void:
	var n := v.size()
	var cnt := pts.size()
	var mid := Vector2.ZERO
	for p in pts:
		mid += p
	mid /= cnt
	var clear := Color(col, 0.0)
	v.append(mid)
	c.append(col)
	for p in pts:
		v.append(p)
		c.append(col)
		v.append(p + (p - mid).normalized() * rim)
		c.append(clear)
	for k in cnt:
		var a := n + 1 + k * 2
		var b := n + 1 + ((k + 1) % cnt) * 2
		for q in [n, a, b, a, a + 1, b, b, a + 1, b + 1]:
			ix.append(q)


func ellipse(p: Vector2, r: Vector2, col: Color, seg := 12) -> void:
	var pts := PackedVector2Array()
	for k in seg:
		pts.append(p + Vector2.from_angle(TAU * k / seg) * r)
	poly(pts, col)


func circle(p: Vector2, r: float, col: Color, seg := 12) -> void:
	ellipse(p, Vector2(r, r), col, seg)


func round_rect(r: Rect2, rad: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.end.y - rad), Vector2(r.position.x + rad, r.end.y - rad), r.position + Vector2(rad, rad),
		Vector2(r.end.x - rad, r.position.y + rad)]
	for q in 4:
		for k in 5:
			pts.append(cs[q] + Vector2.from_angle((q + k / 4.0) * PI * 0.5) * rad)
	poly(pts, col)


## Light spot: bright centre fading to nothing.
func glow(p: Vector2, r: Vector2, col: Color, seg := 14) -> void:
	var n := v.size()
	v.append(p)
	c.append(col)
	for k in seg:
		v.append(p + Vector2.from_angle(TAU * k / seg) * r)
		c.append(Color(col, 0.0))
		ix.append(n)
		ix.append(n + 1 + k)
		ix.append(n + 1 + (k + 1) % seg)


func line(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var s := (b - a).orthogonal().normalized() * w * 0.5
	quad(a - s, b - s, b + s, a + s, col, col)


## Neon tube: a bright line with a glow on both sides (for the additive layer).
func neon(a: Vector2, b: Vector2, col: Color, spread := 9.0) -> void:
	var s := (b - a).orthogonal().normalized() * spread
	var clear := Color(col, 0.0)
	var soft := Color(col, 0.45)
	quad(a - s, b - s, b, a, clear, soft)
	quad(a, b, b + s, a + s, soft, clear)
	line(a, b, 2.6, col)


func ribbon(pts: PackedVector2Array, w: float, col: Color) -> void:
	var n := v.size()
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).orthogonal().normalized() * w * 0.5
		for q in [[-1.0, col], [1.0, col]]:
			v.append(pts[i] + d * float(q[0]))
			c.append(q[1])
		if i > 0:
			var k := n + i * 2
			for q in [k - 2, k - 1, k, k - 1, k + 1, k]:
				ix.append(q)
