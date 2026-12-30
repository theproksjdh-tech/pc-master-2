class_name SolderLook extends Control
## The microscope picture of a soldering job: a baked board, baked parts, and solder, flux and smoke that live in
## shaders. solder.gd feeds it with its state; the result card builds two small copies ("before" and "after").
## Everything is in bench units: 1 baked blender unit = 20 of them.

const DIR := "res://art/solder/"
const O := Vector2(0, -70)
const EXT := 1.9
## name: [width, height, centre of the picture relative to the tip or to the part] (y down)
const SPR := {
	"p_cap": [340, 220, Vector2.ZERO], "p_cap_old": [340, 220, Vector2.ZERO], "p_cap_bad": [340, 220, Vector2.ZERO],
	"p_fuse": [280, 100, Vector2.ZERO], "p_fuse_bad": [280, 100, Vector2.ZERO],
	"p_fet": [160, 240, Vector2.ZERO], "p_fet_bad": [160, 240, Vector2.ZERO],
	"p_conn": [360, 240, Vector2(0, -20)], "p_conn_bad": [360, 240, Vector2(0, -20)], "p_chip": [240, 200, Vector2.ZERO],
	"t_iron": [600, 760, Vector2(260, -340)], "t_air": [600, 800, Vector2(260, -360)], "t_braid": [480, 560, Vector2(200, -240)],
	"t_arm_l": [640, 760, Vector2(280, -340)], "t_arm_r": [640, 760, Vector2(280, -340)], "t_pen": [600, 760, Vector2(260, -340)],
	"t_pump": [520, 640, Vector2(220, -280)], "t_vac": [600, 760, Vector2(260, -340)], "t_wire": [440, 360, Vector2(-200, -160)]}

static var _tex := {}

var bg := "bg_caps"
var joints: Array = []       # the job's own dictionaries, or copies
var shape := "cap"
var part := {}               # {name, label, at, rot, z, tilt, up}; empty = the place is bare
var bridges: Array = []      # {p, s, flux}
var melted_part := false     # the joints under a chip are out of sight
var warm := 0.0
var clock := 0.0
var unit := 1.0
var mid := Vector2.ZERO
var _low: Control            # shadows and joints under the part
var _pl: Control
var _up: Control
var _nodes: Array = []
var _br: Array = []
var _pud: ColorRect
var _vig: ColorRect
var _bg: TextureRect


static func tex(id: String) -> Texture2D:
	if not _tex.has(id):
		_tex[id] = load(DIR + id + ".webp")
	return _tex[id]


static func _joint_node(host: Control) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/solder.gdshader")
	m.set_shader_parameter("shiny", tex("m_shiny"))
	m.set_shader_parameter("dullm", tex("m_dull"))
	r.material = m
	host.add_child(r)
	return r


static func smoke_node(host: Control) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/smoke.gdshader")
	r.material = m
	r.visible = false
	host.add_child(r)
	return r


func _layer() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = TextureRect.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_bg)
	_low = _layer()
	_pud = _joint_node(_low)
	_pl = _layer()
	_pl.draw.connect(_draw_part)
	_up = _layer()
	_vig = ColorRect.new()
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vignette.gdshader")
	_vig.material = m
	add_child(_vig)


## Bench point m of the picture sits at the pixel "centre"; k pixels per unit.
func place(centre: Vector2, k: float, frame: Rect2) -> void:
	mid = centre
	unit = k
	_bg.texture = tex(bg)
	_bg.position = centre + Vector2(-440, -600) * k
	_bg.size = Vector2(880, 1200) * k
	_vig.position = frame.position
	_vig.size = frame.size
	(_vig.material as ShaderMaterial).set_shader_parameter("ratio", frame.size.y / maxf(1.0, frame.size.x))
	sync()


func _put(n: ColorRect, p: Vector2, r: float, asp: Vector2) -> void:
	var h := asp * r * EXT * unit
	n.position = mid + p * unit - h
	n.size = h * 2.0


## How the joint sits on its pad: [shift, proportions, squareness, where the lead goes].
func _fit(i: int, p: Vector2, on: bool) -> Array:
	match shape:
		"cap":
			var s := signf(p.x)
			return [Vector2(s * 4, 0), Vector2(0.98, 0.82), 0.75, Vector2(-s, 0) if on else Vector2.ZERO]
		"fuse":
			var s := signf(p.x)
			return [Vector2(s * 24, 0), Vector2(0.62, 1.08), 0.8, Vector2.ZERO] if on else [Vector2.ZERO, Vector2(1.16, 1.1), 0.85, Vector2.ZERO]
		"fet":
			if i == 0:
				return [Vector2(0, -24), Vector2(1.75, 0.62), 0.85, Vector2.ZERO] if on else [Vector2.ZERO, Vector2(1.9, 1.28), 0.85, Vector2.ZERO]
			return [Vector2(0, 14), Vector2(0.66, 0.86), 0.8, Vector2(0, -1)] if on else [Vector2.ZERO, Vector2(0.65, 1.05), 0.8, Vector2.ZERO]
	return [Vector2.ZERO, Vector2.ONE, 0.0, Vector2.ZERO]


func sync() -> void:
	while _nodes.size() < joints.size():
		_nodes.append(_joint_node(_low))
	var on: bool = not part.is_empty() and (part.at as Vector2).length() < 40.0
	var over := on and shape in ["cap", "fuse", "fet"]
	var under := on and shape in ["chip", "conn"]
	var home: Control = _up if over else _low
	for i in _nodes.size():
		var n: ColorRect = _nodes[i]
		if n.get_parent() != home:
			n.reparent(home, false)
		n.visible = i < joints.size() and not under
		if not n.visible:
			continue
		var j: Dictionary = joints[i]
		var f := _fit(i, j.p, over)
		_put(n, j.p + f[0], j.r, f[1])
		var a: float = maxf(j.get("old", 0.0), j.get("amt", 0.0))
		var hot := clampf((float(j.get("heat", 25.0)) - 120.0) / 260.0, 0.0, 1.0)
		var mt := clampf(float(j.get("soft", 0.0)) * 1.5, 0.0, 1.0)
		var old: bool = float(j.get("old", 0.0)) > float(j.get("amt", 0.0))
		var m: ShaderMaterial = n.material
		for q in [["amt", a], ["melt", mt], ["dull", 1.0 if j.get("dull", false) else (0.85 if old else 0.12)], ["hot", hot],
				["flux", 1.0 if j.get("flux", false) else 0.0], ["burn", clampf(float(j.get("char", 0.0)) + float(j.get("burn", 0.0)) * 0.5, 0.0, 1.0)],
				["tin", 1.0 if j.get("tin", true) else 0.0], ["sq", f[2]], ["ball", 1.0 if shape == "chip" else 0.0],
				["asp", f[1]], ["lead", f[3]], ["seed", i * 3.7 + 1.0], ["clock", clock]]:
			m.set_shader_parameter(q[0], q[1])
	# flux creeping out from under a chip
	_pud.visible = under and not joints.is_empty() and joints[0].get("flux", false)
	if _pud.visible:
		_put(_pud, O, 100.0, Vector2(1.32, 0.60) if shape == "conn" else Vector2(0.86, 0.72))
		var m: ShaderMaterial = _pud.material
		for q in [["flux", 1.0], ["sq", 1.0], ["hot", clampf(float(part.get("glow", 0.0)), 0.0, 1.0)], ["clock", clock]]:
			m.set_shader_parameter(q[0], q[1])
	while _br.size() < bridges.size():
		_br.append(_joint_node(_low))
	for i in _br.size():
		_br[i].visible = i < bridges.size()
		if _br[i].visible:
			var b: Dictionary = bridges[i]
			_put(_br[i], b.p, 40.0, Vector2(1.0, 0.62 * float(b.s) + 0.05))
			var m: ShaderMaterial = _br[i].material
			for q in [["amt", 0.95], ["melt", 0.0], ["dull", 0.35], ["sq", 0.4], ["seed", 40.0 + i], ["clock", clock]]:
				m.set_shader_parameter(q[0], q[1])
	(_vig.material as ShaderMaterial).set_shader_parameter("warm", warm)
	_pl.queue_redraw()


func _draw_part() -> void:
	if not part.is_empty():
		draw_part(_pl, part, mid, unit)
		_pl.draw_set_transform_matrix(Transform2D())


## Draws a part on any canvas. The canvas keeps the part's transform; the caller resets it.
static func draw_part(o: CanvasItem, d: Dictionary, c: Vector2, k: float) -> void:
	var s: Array = SPR[d.name]
	var z: float = k * float(d.get("z", 1.0))
	var up: float = d.get("up", 0.0)
	var ang: float = float(d.get("rot", 0)) * PI * 0.5 + float(d.get("tilt", 0.0))
	var sz := Vector2(s[0], s[1])
	var r := Rect2(-sz * 0.5 + s[2], sz)
	var at: Vector2 = c + (d.at as Vector2) * k
	if bool(d.get("home", true)):
		at += O * k
	# a hard small shadow on the board, a wide soft one in the air
	for q in ([[5.0, 0.42], [9.0, 0.16]] if up <= 0.0 else [[18.0, 0.13], [26.0, 0.12], [34.0, 0.10], [42.0, 0.08]]):
		o.draw_set_transform_matrix(Transform2D(ang, Vector2(z, z), 0.0, at + Vector2(0.55, 1.0) * float(q[0]) * k))
		o.draw_texture_rect(tex(d.name), r, false, Color(0, 0, 0, q[1]))
	o.draw_set_transform_matrix(Transform2D(ang, Vector2(z, z), 0.0, at))
	var g: float = d.get("glow", 0.0)
	o.draw_texture_rect(tex(d.name), r, false, Color.WHITE.lerp(Color(1.0, 0.78, 0.62), g))
	var label: String = d.get("label", "")
	if label == "":
		return
	match str(d.name):
		"p_cap", "p_cap_old":
			var w := label.split(" ")
			_text(o, Vector2(-14, -16), " ".join(w.slice(0, 2)), 23, Color(0.10, 0.11, 0.14))
			_text(o, Vector2(-14, 20), " ".join(w.slice(2)), 23, Color(0.10, 0.11, 0.14))
		"p_fuse": _text(o, Vector2.ZERO, label, 30, Color(0.14, 0.13, 0.12))
		"p_fet": _text(o, Vector2(0, 2), label, 26, Color(0.66, 0.68, 0.70))
		"p_chip":
			_text(o, Vector2(0, -12), label, 32, Color(0.62, 0.64, 0.66))
			_text(o, Vector2(0, 28), "GDDR6", 21, Color(0.5, 0.52, 0.54))


static func _text(o: CanvasItem, p: Vector2, s: String, sz: int, col: Color) -> void:
	var w := UI.font_bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	o.draw_string(UI.font_bold, p + Vector2(-w * 0.5, sz * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## A tool with its tip at p; up 0..1 is how far it hangs above the board (the shadow runs away from it).
static func tool(o: CanvasItem, id: String, p: Vector2, up := 0.0, a := 1.0, col := Color.WHITE) -> void:
	var s: Array = SPR[id]
	var sz := Vector2(s[0], s[1])
	var r := Rect2(p - sz * 0.5 + s[2], sz)
	var t := tex(id)
	for k in 3:
		o.draw_texture_rect(t, Rect2(r.position + Vector2(9 + k * 9, 14 + k * 12) * (1.0 + up * 2.0), sz), false, Color(0, 0, 0, 0.17 * a))
	o.draw_texture_rect(t, r, false, Color(col, col.a * a))


## Both arms of the tweezers, tips "gap" to each side of p.
static func tweezers(o: CanvasItem, p: Vector2, gap: float, up := 0.0, a := 1.0) -> void:
	tool(o, "t_arm_l", p + Vector2(-gap, 0), up, a)
	tool(o, "t_arm_r", p + Vector2(gap, 0), up, a)
