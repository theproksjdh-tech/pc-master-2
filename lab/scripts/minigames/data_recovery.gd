extends Control
## Data recovery: a client's family photos are on a drive that stopped working.
## Diagnose it (listen, look at the board, read SMART), choose the right method, do it with your fingers,
## image the drive and give the client what they asked for. Five faults are drawn at random:
##   pcb     - burnt controller board: donor board + move the ROM chip (heat, lift, turn, solder)
##   heads   - dead heads, clicking: clean box, head comb, donor head stack
##   stick   - heads stuck to the platter, beeping: clean box, turn the platters by the hub, park the heads
##   bad     - bad sectors: copy sector by sector, skip bad areas, retry the ones that hold photos
##   deleted - deleted folder: write blocker, image, scan, restore to another drive
## The rules it teaches: never write to the patient drive, image first and work on the copy.
##
## Merging into the game (nothing is needed from Game/Data to play):
##  - `inst` (a storage part) is optional and only seeds the random case.
##  - signal done(ok): ok is false after three or more serious mistakes or when nothing was rescued.
##    It is emitted once, both after the result screen and when the player leaves early.
##  - for rewards read the public vars `stars` (1..3, 0 = failed), `percent` and `mistakes` after done.
##  - Progress keys data_recovery_done / data_recovery_stars.
##  - translations: i18n/src/i18n_lab_recovery.py (prefix DR_), add it to tools/gen_i18n.py.

signal done(ok: bool)

const V := Vector2(700.0, 860.0)        ## virtual canvas all stage geometry is written in
const FAULTS := ["pcb", "heads", "stick", "bad", "deleted"]
const FLOW := {
	"pcb": ["story", "diag", "method", "donor", "screws", "rom", "mount", "link", "copy", "puzzle", "give"],
	"heads": ["story", "diag", "method", "donor", "prep", "lid", "comb", "heads", "link", "copy", "puzzle", "give"],
	"stick": ["story", "diag", "method", "prep", "lid", "unstick", "close", "link", "copy", "puzzle", "give"],
	"bad": ["story", "diag", "method", "link", "order", "pass1", "pass2", "puzzle", "give"],
	"deleted": ["story", "diag", "method", "block", "link", "scan", "restore", "puzzle", "give"],
}
const RIGHT := {"pcb": "pcb", "heads": "heads", "stick": "stick", "bad": "image", "deleted": "scan"}
const METHOD_ORDER := ["pcb", "heads", "stick", "image", "scan"]
const METHOD_ICONS := {"pcb": "circuit-board", "heads": "wrench", "stick": "magnet", "image": "layout-grid",
	"scan": "file-search", "freezer": "snowflake", "chkdsk": "terminal", "tap": "hammer"}
const METHOD_COLORS := {"pcb": Color("2f8cff"), "heads": Color("8b5cf6"), "stick": Color("10a5e8"),
	"image": Color("22b45e"), "scan": Color("f08c00"), "freezer": Color("6b7896"), "chkdsk": Color("6b7896"), "tap": Color("6b7896")}
const TRAPS := ["freezer", "chkdsk", "tap"]
const CATS := ["wedding", "baby", "dog", "sea", "bday", "ny"]
const CAPACITY := 4                     ## photos the client wants on the flash drive
const COLS := 8
const ROWS := 10
const ROM_MELT := 217.0
const ROM_GOOD := 270.0
const ROM_BURN := 290.0
const PC_C := Vector2(350, 290)         ## platter centre (open drive)
const PC_R := 200.0
const PIVOT := Vector2(505, 550)
const ARM := 195.0
const PARK_A := -80.0                   ## degrees: heads on the parking ramp
const STUCK_A := -126.0                 ## degrees: heads resting on the platter
const DRIVE := Rect2(110, 30, 480, 630)
const PARTS := ["driver", "tvs", "rom"]

var mode := "recovery"
var inst: Dictionary = {}
var pc: Dictionary = {}
var points := 6
var main: Control = null

## set before _ready to force a case (tests); empty / 0 = random
var fault := ""
var seed_value := 0

## results for the caller
var stars := 0
var percent := 0
var mistakes := 0

var _rng := RandomNumberGenerator.new()
var _flow: Array = []
var _si := 0
var _stage := ""
var _t := 0.0
var _st := 0.0
var _down := false
var _pos := Vector2.ZERO
var _grab := Vector2.ZERO
var _data := 100.0
var _mistakes := 0
var _lessons: Array = []
var _busy := 0.0
var _sent := false
var _ready_done := false

var _origin := Vector2.ZERO
var _sc := 1.0
var _boxes := {}

var _canvas: Control
var _holder: Control
var _fx: Control
var _head: Control
var _bar: PanelContainer
var _bar_box: VBoxContainer
var _num: Label
var _hint: Label
var _data_lbl: Label
var _data_bar: ProgressBar
var _player: AudioStreamPlayer

var _base_key := ""
var _base_args := {}
var _restore_t := 0.0
var _flash := 0.0
var _shake := 0.0
var _floats: Array = []
var _sparks: Array = []

# case
var _client := 1
var _wanted: Array = []
var _photos: Array = []
var _methods: Array = []
var _zones: Array = []
var _bad := {}
var _table_first := false
var _donors: Array = []
var _burnt := "driver"
var _code := ""

# diag
var _tool := "listen"
var _tools_done := {}
var _listen_t := 0.0
var _listening := false
var _sound := {}
var _look := {}
var _lc := Vector2(350, 200)
var _dwell := 0.0
var _dwell_on := ""
var _smart_t := 0.0
var _decide_btn: Button
var _method_btns := {}

# screws / mount
var _screws: Array = []
var _board_off := Vector2.ZERO
var _board_drag := false

# rom
var _rom_phase := "off"
var _temp := 25.0
var _heat := false
var _chip := Vector2.ZERO
var _chip_rot := 0
var _chip_drag := false
var _chip_moved := false
var _torn := false
var _hot_cd := 0.0

# clean box
var _gloves := [false, false]
var _glove_pos := [Vector2.ZERO, Vector2.ZERO]
var _glove_drag := -1
var _filter := false
var _dust := 3520.0
var _lid_off := Vector2.ZERO
var _lid_drag := false
var _comb_on := false
var _comb_pos := Vector2.ZERO
var _comb_drag := false
var _stack := Vector2.ZERO
var _stack_drag := false
var _stack_in := false
var _lid_back := Vector2.ZERO
var _heads_phase := "insert"
var _spin := 0.0
var _plat := 0.0
var _arm := STUCK_A
var _arm_drag := false
var _spinning := false
var _touched := false

# imaging
var _link_from := ""
var _link_done := 0.0
var _cur := 0
var _acc := 0.0
var _stuck := -1
var _health := 100.0
var _dead := false
var _copy_over := false
var _reverse := false
var _retry_i := -1
var _retry_t := 0.0
var _tries := {}
var _skip_btn: Button
var _reverse_btn: Button

# software branches
var _blk := Vector2.ZERO
var _blk_drag := false
var _blk_on := false
var _scan_y := 0.0
var _restore_anim := 0.0

# photos
var _tiles: Array = []
var _drag_tile := -1
var _tile_off := Vector2.ZERO
var _picked: Array = []
var _solved := false
var _thumbs: Array = []
var _give_btn: Button


## A client's snapshot drawn with shapes in a 100×75 frame. `region` shows only a part of it (puzzle tiles).
class PhotoView extends Control:
	var cat := "sea"
	var variant := 0
	var region := Rect2(0, 0, 100, 75)
	var damage := 0   # 0 fine, 1 glitched, 2 lost

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := Vector2(size.x / region.size.x, size.y / region.size.y)
		draw_set_transform(-region.position * s, 0.0, s)
		if damage == 2:
			_lost()
		else:
			_scene()
			if damage == 1:
				_glitch()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _r(x: float, y: float, w: float, h: float, col: Color) -> void:
		draw_rect(Rect2(x, y, w, h), col)

	func _c(x: float, y: float, rad: float, col: Color) -> void:
		draw_circle(Vector2(x, y), rad, col)

	func _p(pts: Array, col: Color) -> void:
		var a := PackedVector2Array()
		for q in pts:
			a.append(q)
		draw_colored_polygon(a, col)

	func _l(x1: float, y1: float, x2: float, y2: float, col: Color, w := 1.0) -> void:
		draw_line(Vector2(x1, y1), Vector2(x2, y2), col, w)

	func _oval(x: float, y: float, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for k in 24:
			var a := TAU * k / 24.0
			pts.append(Vector2(x + cos(a) * rx, y + sin(a) * ry))
		draw_colored_polygon(pts, col)

	func _bands(top: Color, bottom: Color, y0: float, y1: float) -> void:
		var n := 8
		for k in n:
			_r(0, y0 + (y1 - y0) * k / float(n), 100, (y1 - y0) / n + 0.4, top.lerp(bottom, k / float(n - 1)))

	func _scene() -> void:
		match cat:
			"wedding":
				if variant == 0:
					_wedding_arch()
				else:
					_wedding_rings()
			"baby":
				if variant == 0:
					_baby_crib()
				else:
					_baby_steps()
			"dog":
				if variant == 0:
					_dog_face()
				else:
					_dog_run()
			"sea":
				if variant == 0:
					_beach()
				else:
					_sailboat()
			"bday":
				if variant == 0:
					_cake()
				else:
					_balloons()
			"ny":
				if variant == 0:
					_tree()
				else:
					_snowman()

	func _wedding_arch() -> void:
		_bands(Color("aee2ff"), Color("ffe3ee"), 0, 52)
		_r(0, 52, 100, 23, Color("6cc24a"))
		_r(0, 62, 100, 13, Color("58ab3a"))
		draw_arc(Vector2(50, 40), 27, PI, TAU, 24, Color("8a6a4a"), 3.0)
		_r(22, 40, 3, 22, Color("8a6a4a"))
		_r(75, 40, 3, 22, Color("8a6a4a"))
		for k in 11:
			var a := PI + PI * k / 10.0
			_c(50 + cos(a) * 27, 40 + sin(a) * 27, 3.2, Color("ff6b9a") if k % 2 == 0 else Color("ffd166"))
		# bride
		_p([Vector2(38, 34), Vector2(29, 66), Vector2(49, 66)], Color("ffffff"))
		_c(39, 29, 5.5, Color("f2c29b"))
		_oval(37, 30, 7.5, 9, Color(1, 1, 1, 0.55))
		_c(39, 29, 5, Color("f2c29b"))
		_r(34, 23.5, 10, 3, Color("7a4a2a"))
		_c(46, 45, 4, Color("ff6b9a"))
		_c(43, 47, 2.6, Color("ffd166"))
		# groom
		_r(55, 36, 13, 24, Color("2b3550"))
		_r(56, 58, 5, 10, Color("1b2338"))
		_r(62, 58, 5, 10, Color("1b2338"))
		_p([Vector2(59.5, 36), Vector2(63.5, 36), Vector2(61.5, 46)], Color("ffffff"))
		_l(61.5, 37, 61.5, 46, Color("c0392b"), 1.6)
		_c(61.5, 30, 5.5, Color("f2c29b"))
		_p([Vector2(56, 29), Vector2(58, 23.5), Vector2(66, 24), Vector2(67, 29), Vector2(63, 26)], Color("3b2a1a"))

	func _wedding_rings() -> void:
		_bands(Color("5b2a5e"), Color("b85c8a"), 0, 75)
		_oval(52, 52, 38, 17, Color("e58ba8"))
		_oval(52, 48, 36, 15, Color("ffb3c6"))
		draw_arc(Vector2(40, 40), 14, 0, TAU, 32, Color("e8a900"), 5.0)
		draw_arc(Vector2(40, 40), 14, PI * 1.1, PI * 1.5, 12, Color("fff3b0"), 2.0)
		draw_arc(Vector2(60, 43), 14, 0, TAU, 32, Color("ffc93c"), 5.0)
		draw_arc(Vector2(60, 43), 14, PI * 1.1, PI * 1.5, 12, Color("fffbe0"), 2.0)
		_p([Vector2(60, 24), Vector2(64, 29), Vector2(60, 34), Vector2(56, 29)], Color("cdf6ff"))
		for q in [Vector2(14, 14), Vector2(84, 18), Vector2(20, 62), Vector2(88, 58), Vector2(70, 9), Vector2(33, 8), Vector2(9, 40), Vector2(94, 36)]:
			_c(q.x, q.y, 1.7, Color("fff0a0") if int(q.x) % 2 == 0 else Color("9ee8ff"))

	func _baby_crib() -> void:
		_bands(Color("cfe8ff"), Color("e8f3ff"), 0, 75)
		for k in 9:
			_r(8 + k * 10.5, 6, 2.4, 44, Color("b88a58"))
		_r(4, 4, 92, 4, Color("9c7042"))
		_r(4, 48, 92, 27, Color("fbf7ef"))
		_oval(50, 38, 21, 19, Color("ffd7b8"))
		_p([Vector2(46, 20), Vector2(50, 10), Vector2(53, 17), Vector2(58, 12), Vector2(56, 22)], Color("c78a4e"))
		draw_arc(Vector2(42, 36), 4, 0.25, PI - 0.25, 8, Color("5b3a22"), 1.4)
		draw_arc(Vector2(58, 36), 4, 0.25, PI - 0.25, 8, Color("5b3a22"), 1.4)
		_c(36, 44, 3.4, Color(1, 0.45, 0.45, 0.45))
		_c(64, 44, 3.4, Color(1, 0.45, 0.45, 0.45))
		_oval(50, 49, 7, 4.5, Color("5aa7ff"))
		_c(50, 49, 2.6, Color("ffd23f"))
		_p([Vector2(14, 58), Vector2(86, 58), Vector2(92, 75), Vector2(8, 75)], Color("7fd1b9"))
		for k in 6:
			_c(18 + k * 13, 66, 2.6, Color("ffffff"))

	func _baby_steps() -> void:
		_bands(Color("ffe7b8"), Color("fff5df"), 0, 45)
		_r(0, 45, 100, 30, Color("c08a58"))
		_oval(50, 62, 42, 11, Color("e05a5a"))
		_oval(50, 62, 32, 8, Color("f6d365"))
		_oval(50, 62, 19, 5, Color("5ab8e0"))
		# toddler
		_l(45, 46, 39, 62, Color("f2c29b"), 5.0)
		_l(52, 46, 60, 61, Color("f2c29b"), 5.0)
		_oval(48, 39, 10, 12, Color("5b8def"))
		_l(41, 36, 30, 30, Color("f2c29b"), 4.0)
		_l(55, 36, 67, 32, Color("f2c29b"), 4.0)
		_c(48, 21, 9.5, Color("ffd7b8"))
		_p([Vector2(42, 14), Vector2(48, 9), Vector2(55, 14), Vector2(50, 15)], Color("c78a4e"))
		_c(44.5, 21, 1.3, Color("3b2a1a"))
		_c(52, 21, 1.3, Color("3b2a1a"))
		draw_arc(Vector2(48, 24), 3.5, 0.3, PI - 0.3, 8, Color("a0522d"), 1.2)
		# blocks
		for b in [[10, 52, Color("ff6b6b")], [76, 50, Color("6bcB77")], [83, 60, Color("ffd93d")]]:
			_r(b[0], b[1], 11, 11, b[2])
			_r(float(b[0]) + 2, float(b[1]) + 2, 7, 7, Color(1, 1, 1, 0.35))

	func _dog_face() -> void:
		_bands(Color("9fe07b"), Color("4f9a3a"), 0, 75)
		for k in 14:
			_l(4 + k * 7, 75, 2 + k * 7 + (k % 3), 63, Color("3d7f2d"), 1.6)
		_oval(29, 30, 9, 19, Color("6b3f22"))
		_oval(71, 30, 9, 19, Color("6b3f22"))
		_oval(50, 36, 23, 24, Color("b9783f"))
		_oval(50, 47, 15, 12, Color("f1d9b5"))
		_c(41, 31, 3.6, Color("1d1410"))
		_c(59, 31, 3.6, Color("1d1410"))
		_c(42.2, 29.8, 1.1, Color.WHITE)
		_c(60.2, 29.8, 1.1, Color.WHITE)
		_oval(50, 42, 6, 4.4, Color("26160e"))
		_l(50, 46, 50, 51, Color("26160e"), 1.2)
		draw_arc(Vector2(45.5, 50), 4.5, 0.15, PI - 0.6, 8, Color("26160e"), 1.2)
		draw_arc(Vector2(54.5, 50), 4.5, 0.6, PI - 0.15, 8, Color("26160e"), 1.2)
		_oval(52, 58, 5, 7, Color("ff6f91"))
		_l(52, 53, 52, 62, Color("d1466a"), 1.0)
		_r(34, 58, 32, 4, Color("e0463c"))
		_c(50, 63, 3, Color("ffd23f"))

	func _dog_run() -> void:
		_bands(Color("bfe6ff"), Color("dff4ff"), 0, 42)
		_r(0, 42, 100, 33, Color("7cc45a"))
		_oval(20, 40, 24, 12, Color("66a949"))
		_oval(78, 42, 30, 14, Color("66a949"))
		_l(27, 40, 17, 28, Color("8a552d"), 4.5)
		_oval(45, 46, 21, 11, Color("b9783f"))
		_oval(64, 34, 10.5, 10, Color("b9783f"))
		_oval(59, 30, 4, 9, Color("6b3f22"))
		_oval(73, 37, 6, 4.5, Color("f1d9b5"))
		_c(77, 36, 2, Color("26160e"))
		_c(66, 31, 1.6, Color("26160e"))
		for leg in [[34, 52, 25, 66], [42, 54, 47, 68], [55, 53, 50, 68], [62, 50, 74, 63]]:
			_l(leg[0], leg[1], leg[2], leg[3], Color("8a552d"), 4.0)
		_c(87, 50, 7, Color("e0463c"))
		draw_arc(Vector2(87, 50), 4.5, -2.6, -1.2, 8, Color("ffb3ad"), 1.6)
		for k in 3:
			_l(6 + k * 3, 46 + k * 7, 18 + k * 3, 46 + k * 7, Color(1, 1, 1, 0.8), 1.2)

	func _beach() -> void:
		_bands(Color("6ec6ff"), Color("cdefff"), 0, 34)
		_c(82, 13, 9, Color("ffd93d"))
		for k in 8:
			var a := TAU * k / 8.0
			_l(82 + cos(a) * 12, 13 + sin(a) * 12, 82 + cos(a) * 17, 13 + sin(a) * 17, Color("ffd93d"), 1.6)
		_bands(Color("1d8fc4"), Color("56c5d0"), 34, 52)
		for k in 5:
			draw_arc(Vector2(10 + k * 21, 43), 6, PI, TAU, 8, Color(1, 1, 1, 0.7), 1.2)
		_bands(Color("ffe8a3"), Color("f3c969"), 52, 75)
		_l(32, 30, 40, 70, Color("8a5a3c"), 2.2)
		_p([Vector2(10, 34), Vector2(19, 23), Vector2(32, 19), Vector2(45, 22), Vector2(54, 31)], Color("ff5d5d"))
		_p([Vector2(19, 23), Vector2(32, 19), Vector2(27, 33)], Color("fff6e8"))
		_p([Vector2(45, 22), Vector2(54, 31), Vector2(40, 32)], Color("fff6e8"))
		_p([Vector2(68, 58), Vector2(72, 66), Vector2(80, 68), Vector2(72, 70), Vector2(70, 75), Vector2(66, 69), Vector2(59, 68), Vector2(66, 65)], Color("ff8c42"))

	func _sailboat() -> void:
		_bands(Color("ff7e5f"), Color("feb47b"), 0, 42)
		_c(30, 42, 17, Color("ffe08a"))
		_bands(Color("2c4a7c"), Color("14223f"), 42, 75)
		for k in 6:
			_l(18 - k, 46 + k * 4, 42 + k, 46 + k * 4, Color(1, 0.85, 0.5, 0.55), 1.4)
		_p([Vector2(58, 52), Vector2(92, 52), Vector2(85, 61), Vector2(65, 61)], Color("5a3625"))
		_l(74, 52, 74, 14, Color("3a2218"), 1.6)
		_p([Vector2(72.5, 16), Vector2(72.5, 49), Vector2(55, 49)], Color("fff5e1"))
		_p([Vector2(76, 22), Vector2(76, 49), Vector2(90, 49)], Color("ff5d5d"))
		for q in [Vector2(52, 12), Vector2(62, 18), Vector2(42, 20)]:
			draw_arc(q + Vector2(-3, 0), 3, PI * 1.15, PI * 1.9, 6, Color("3a2218"), 1.2)
			draw_arc(q + Vector2(3, 0), 3, PI * 1.1, PI * 1.85, 6, Color("3a2218"), 1.2)

	func _cake() -> void:
		_bands(Color("5f4b8b"), Color("9d7ac4"), 0, 75)
		_oval(50, 66, 38, 7, Color("e8e2f0"))
		_r(22, 46, 56, 20, Color("f6a5c0"))
		_r(30, 32, 40, 15, Color("fff0b8"))
		for k in 8:
			_c(26 + k * 7, 46, 3.4, Color("ffffff"))
		for k in 5:
			_c(35 + k * 7.5, 32, 3, Color("ff7aa8"))
		for k in 4:
			var x := 38.0 + k * 8
			_r(x - 1.2, 18, 2.4, 14, Color("5aa7ff") if k % 2 == 0 else Color("6bcb77"))
			_oval(x, 13, 2.4, 4.6, Color("ffb703"))
			_oval(x, 14, 1.2, 2.4, Color("fff5c0"))
		for k in 12:
			_r(4 + (k * 37) % 92, 4 + (k * 23) % 30, 2.2, 4, [Color("ffd93d"), Color("6bcb77"), Color("5aa7ff"), Color("ff6b6b")][k % 4])

	func _balloons() -> void:
		_bands(Color("a9def9"), Color("e4f9ff"), 0, 75)
		var cols := [Color("ff595e"), Color("ffca3a"), Color("8ac926"), Color("1982c4"), Color("b15cff")]
		var at := [Vector2(20, 26), Vector2(36, 15), Vector2(52, 25), Vector2(68, 13), Vector2(82, 28)]
		for k in 5:
			_l(at[k].x, at[k].y + 11, 50, 62, Color(0.3, 0.3, 0.35, 0.7), 0.8)
		for k in 5:
			_oval(at[k].x, at[k].y, 9, 11.5, cols[k])
			_oval(at[k].x - 3, at[k].y - 4, 2, 3, Color(1, 1, 1, 0.6))
		_r(18, 56, 30, 17, Color("ff6b9a"))
		_r(31, 56, 4, 17, Color("ffffff"))
		_r(16, 52, 34, 6, Color("e8447a"))
		_r(58, 60, 24, 13, Color("5aa7ff"))
		_r(68, 60, 4, 13, Color("ffd23f"))
		_r(56, 57, 28, 5, Color("2f7fd8"))

	func _tree() -> void:
		_bands(Color("14214a"), Color("2b3f73"), 0, 58)
		_r(0, 58, 100, 17, Color("e9f1fb"))
		_r(46, 58, 8, 10, Color("7a4a2a"))
		_p([Vector2(50, 10), Vector2(33, 30), Vector2(67, 30)], Color("1f8a4c"))
		_p([Vector2(50, 20), Vector2(27, 45), Vector2(73, 45)], Color("23985a"))
		_p([Vector2(50, 32), Vector2(20, 60), Vector2(80, 60)], Color("2aa866"))
		_p([Vector2(50, 3), Vector2(52, 9), Vector2(58, 9), Vector2(53, 13), Vector2(55, 19), Vector2(50, 15), Vector2(45, 19), Vector2(47, 13), Vector2(42, 9), Vector2(48, 9)], Color("ffd23f"))
		for q in [Vector2(45, 26), Vector2(56, 24), Vector2(38, 40), Vector2(52, 37), Vector2(64, 41), Vector2(30, 55), Vector2(45, 52), Vector2(61, 55), Vector2(71, 56)]:
			_c(q.x, q.y, 2.6, [Color("ff595e"), Color("ffca3a"), Color("5ad1ff")][int(q.x) % 3])
		_r(16, 62, 12, 9, Color("e0463c"))
		_r(21, 62, 2.4, 9, Color("ffd23f"))
		_r(72, 63, 14, 8, Color("5aa7ff"))
		_r(78, 63, 2.4, 8, Color("ffffff"))
		for k in 14:
			_c((k * 29) % 100, (k * 17) % 52, 0.9, Color(1, 1, 1, 0.9))

	func _snowman() -> void:
		_bands(Color("7fb4e8"), Color("cfe6fb"), 0, 55)
		_r(0, 55, 100, 20, Color("f4f8ff"))
		_oval(18, 58, 26, 8, Color("e4eefb"))
		_c(50, 57, 16, Color("ffffff"))
		_c(50, 36, 11.5, Color("ffffff"))
		_c(50, 20, 8.5, Color("ffffff"))
		_r(40, 12, 20, 3, Color("23314f"))
		_r(43, 3, 14, 10, Color("23314f"))
		_r(43, 9, 14, 2.6, Color("e0463c"))
		_c(46.5, 18, 1.4, Color("1d1d22"))
		_c(53.5, 18, 1.4, Color("1d1d22"))
		_p([Vector2(50, 21), Vector2(62, 24), Vector2(50, 24)], Color("ff8c1a"))
		_r(39, 27, 22, 5, Color("e0463c"))
		_r(57, 27, 6, 16, Color("e0463c"))
		for k in 3:
			_c(50, 36 + k * 6, 1.6, Color("23314f"))
		_l(39, 34, 25, 26, Color("7a4a2a"), 1.8)
		_l(29, 28, 27, 21, Color("7a4a2a"), 1.4)
		_l(61, 34, 75, 26, Color("7a4a2a"), 1.8)
		_l(71, 28, 73, 21, Color("7a4a2a"), 1.4)
		for k in 16:
			_c((k * 31) % 100, (k * 19) % 62, 1.1, Color.WHITE)

	func _lost() -> void:
		_r(0, 0, 100, 75, Color("59617a"))
		_r(0, 40, 100, 35, Color("4a5268"))
		_p([Vector2(36, 16), Vector2(56, 16), Vector2(66, 26), Vector2(66, 58), Vector2(36, 58)], Color("c8cfdd"))
		_p([Vector2(56, 16), Vector2(56, 26), Vector2(66, 26)], Color("8d96ad"))
		_l(36, 40, 45, 34, Color("59617a"), 2.0)
		_l(45, 34, 53, 45, Color("59617a"), 2.0)
		_l(53, 45, 66, 36, Color("59617a"), 2.0)
		_l(30, 12, 70, 63, Color("ef4a52"), 3.0)

	func _glitch() -> void:
		var r := RandomNumberGenerator.new()
		r.seed = hash(cat) + variant * 977
		var cut := 44.0 + r.randf() * 10.0
		_r(0, cut, 100, 75 - cut, Color(0.45, 0.47, 0.52, 0.93))
		for k in 7:
			var y := cut - 14 + k * 4.2
			var x := r.randf_range(-30, 30)
			_r(x, y, r.randf_range(30, 70), r.randf_range(1.0, 3.6), Color(r.randf(), r.randf(), r.randf(), 0.75))
		for k in 30:
			_r(r.randf() * 100, cut + r.randf() * (75 - cut), 3.0, 3.0, Color(r.randf(), r.randf(), r.randf(), 0.6))


# ================================================================ setup

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sv := seed_value
	if sv == 0:
		sv = int(Time.get_ticks_usec()) + int(inst.get("u", 0)) * 7919
	_rng.seed = sv
	if not FLOW.has(fault):
		fault = FAULTS[_rng.randi() % FAULTS.size()]
	_flow = FLOW[fault]
	_make_case()
	_build_ui()
	_ready_done = true
	_enter()


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


func _make_case() -> void:
	_client = _rng.randi_range(1, 4)
	var cats: Array = CATS.duplicate()
	_shuffle(cats)
	_wanted = [cats[0], cats[1]]
	for c in CATS:
		for v in 2:
			_photos.append({"cat": c, "v": v, "zone": -1, "lost": false, "hurt": false})
	_methods = METHOD_ORDER.duplicate()
	_methods.append(TRAPS[_rng.randi() % TRAPS.size()])
	_burnt = "driver" if _rng.randf() < 0.6 else "tvs"
	var head_no := _rng.randi_range(1000, 8999)
	var rev: String = ["A", "B", "C"][_rng.randi() % 3]
	_code = "%d-%d %s" % [810, head_no, rev]
	_make_map()
	_make_donors(head_no, rev)


func _make_map() -> void:
	var total := COLS * ROWS
	_zones.clear()
	_bad.clear()
	for i in total:
		_zones.append(0)
	var areas := 5 if fault == "bad" else 2
	var placed := 0
	var guard := 0
	while placed < areas and guard < 800:
		guard += 1
		var ln := _rng.randi_range(2, 3)
		var s := _rng.randi_range(5, total - 6)
		var free := true
		for k in range(-2, ln + 2):
			if _bad.has(s + k):
				free = false
		if not free:
			continue
		for k in ln:
			_bad[s + k] = {"area": placed, "need": 1 + _rng.randi() % 2}
		placed += 1
	# photo files live in certain zones; with bad sectors several of them sit in damaged areas
	var good: Array = []
	for i in total:
		if not _bad.has(i):
			good.append(i)
	var sick: Array = _bad.keys()
	_shuffle(good)
	_shuffle(sick)
	var order: Array = []
	var wanted_i: Array = []
	var other_i: Array = []
	for i in _photos.size():
		var p: Dictionary = _photos[i]
		if p.cat in _wanted:
			wanted_i.append(i)
		else:
			other_i.append(i)
	_shuffle(wanted_i)
	_shuffle(other_i)
	order = [wanted_i[0], wanted_i[1], other_i[0], other_i[1], other_i[2], wanted_i[2], wanted_i[3]]
	for i in range(3, other_i.size()):
		order.append(other_i[i])
	var in_bad := 5 if fault == "bad" else 0
	for n in order.size():
		var p2: Dictionary = _photos[order[n]]
		if n < in_bad and n < sick.size():
			p2.zone = sick[n]
		else:
			p2.zone = good.pop_back()


func _make_donors(head_no: int, rev: String) -> void:
	_donors.clear()
	if fault == "heads":
		var week := _rng.randi_range(12, 40)
		var yr := 2023
		_code = "HT-2000 · %d-%02d" % [yr, week]
		_donors = [
			{"t": "HT-2000", "s": "2 TB", "d": "%d-%02d" % [yr, week + 3], "ok": true},
			{"t": "HT-1000", "s": "1 TB", "d": "%d-%02d" % [yr, week], "ok": false},
			{"t": "HT-2000X", "s": "2 TB", "d": "2019-%02d" % _rng.randi_range(2, 20), "ok": false}]
	else:
		var rev2: String = {"A": "B", "B": "C", "C": "A"}[rev]
		_donors = [
			{"t": "%d-%d" % [810, head_no], "s": "REV " + rev, "d": "", "ok": true},
			{"t": "%d-%d" % [810, head_no], "s": "REV " + rev2, "d": "", "ok": false},
			{"t": "%d-%d" % [810, head_no + 6], "s": "REV " + rev, "d": "", "ok": false}]
	_shuffle(_donors)


func _layer(cb: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(cb)
	add_child(c)
	return c


func _build_ui() -> void:
	_canvas = _layer(_draw_canvas)
	_holder = Control.new()
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	var top := UI.mg_header(self)
	_head = top.get_parent()
	var r := UI.hbox(10)
	top.add_child(r)
	var tl := UI.title(tr("DR_TITLE"), 24)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r.add_child(tl)
	_num = UI.label("", 20, UI.MUTED, false, UI.font_bold)
	r.add_child(_num)
	var close := UI.icon_button("x", _quit, UI.CARD2, 76)
	close.name = "close"
	r.add_child(close)
	_hint = UI.label("", 20, UI.TEXT, true, UI.font_bold)
	_hint.custom_minimum_size.y = 56
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_hint)
	var d := UI.hbox(8)
	top.add_child(d)
	d.add_child(UI.icon("shield-check", UI.GREEN, 24))
	_data_lbl = UI.label("", 17, UI.MUTED, false, UI.font_bold)
	d.add_child(_data_lbl)
	_data_bar = UI.bar(1.0, UI.GREEN, 12)
	_data_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_data_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.add_child(_data_bar)
	_bar = PanelContainer.new()
	_bar.add_theme_stylebox_override("panel", UI.shadow_box(UI.CARD, 26, 12, 4))
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_left = 12
	_bar.offset_right = -12
	_bar.offset_bottom = -14
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bar)
	_bar_box = UI.vbox(8)
	_bar.add_child(_bar_box)
	_fx = _layer(_draw_fx)
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_update_data()


func _update_data() -> void:
	_data_lbl.text = tr("DR_DATA").format({"p": int(round(_data))})
	_data_bar.value = _data / 100.0
	var col := UI.GREEN if _data >= 80.0 else (UI.WARN if _data >= 50.0 else UI.DANGER)
	_data_bar.add_theme_stylebox_override("fill", UI.box(col, 6, 0))
	mistakes = _mistakes


# ================================================================ messages & effects

func _say(key: String, kind := "", secs := 0.0, args := {}) -> void:
	_hint.text = tr(key).format(args)
	var col := UI.TEXT
	match kind:
		"warn":
			col = UI.WARN.darkened(0.15)
		"bad":
			col = UI.DANGER
		"good":
			col = UI.GREEN.darkened(0.25)
	_hint.add_theme_color_override("font_color", col)
	if secs > 0.0:
		_restore_t = secs
	else:
		_base_key = key
		_base_args = args
		_restore_t = 0.0


func _mistake(key: String, loss: float) -> void:
	_mistakes += 1
	_data = maxf(0.0, _data - loss)
	_say(key, "bad", 4.0)
	_flash = 1.0
	_shake = 0.35
	if loss > 0.0:
		_float(Vector2(350, 300), "-%d%%" % int(round(loss)), UI.DANGER, 40)
	Sfx.play("bad")
	Sfx.vibrate(140)
	_lessons.append(key)
	_update_data()


func _float(p: Vector2, s: String, col: Color, sz := 30) -> void:
	_floats.append({"p": p, "s": s, "c": col, "z": sz, "t": 0.0})


func _burst(p: Vector2, col: Color, n := 16) -> void:
	for i in n:
		var a := _rng.randf() * TAU
		var sp := _rng.randf_range(80.0, 260.0)
		_sparks.append({"p": p, "v": Vector2(cos(a), sin(a)) * sp, "t": 0.0, "c": col.lerp(Color.WHITE, _rng.randf() * 0.5)})


func _good(p := Vector2(350, 420)) -> void:
	Sfx.play("coin")
	Sfx.vibrate(30)
	_burst(p, UI.GOLD, 20)


# ================================================================ flow

func _area_rect() -> Rect2:
	var top := _head.position.y + _head.size.y + 10.0
	var bottom := size.y - 14.0
	if _bar.visible:
		bottom = _bar.position.y - 8.0
	return Rect2(10, top, size.x - 20, maxf(200.0, bottom - top))


func _update_xf() -> void:
	var a := _area_rect()
	_sc = minf(a.size.x / V.x, a.size.y / V.y)
	_origin = a.get_center() - V * _sc * 0.5


func _to_screen(p: Vector2) -> Vector2:
	return _origin + p * _sc


func _to_virtual(p: Vector2) -> Vector2:
	return (p - _origin) / maxf(_sc, 0.01)


## Places a child node so that it covers a virtual rectangle (updated every frame).
func _pin(c: Control, vr: Rect2) -> Control:
	c.set_meta("vr", vr)
	_holder.add_child(c)
	_apply_pin(c)
	return c


func _apply_pin(c: Control) -> void:
	var vr: Rect2 = c.get_meta("vr")
	c.position = _to_screen(vr.position)
	c.size = vr.size * _sc


func _advance() -> void:
	_si += 1
	Sfx.play("snap")
	Sfx.vibrate(20)
	_enter()


func _next_in(sec: float) -> void:
	_busy = sec


func _enter() -> void:
	_stage = _flow[_si] if _si < _flow.size() else "result"
	_st = 0.0
	_busy = 0.0
	_down = false
	_heat = false
	_listening = false
	_player.stop()
	UI.clear(_holder)
	UI.clear(_bar_box)
	_tiles.clear()
	_thumbs.clear()
	_num.text = "%d / %d" % [mini(_si + 1, _flow.size()), _flow.size()]
	_num.visible = _stage != "result"
	match _stage:
		"story":
			_enter_story()
		"diag":
			_enter_diag()
		"method":
			_enter_method()
		"donor":
			_say("DR_S_DONOR_HEADS" if fault == "heads" else "DR_S_DONOR_PCB")
		"screws":
			_enter_screws()
		"rom":
			_enter_rom()
		"mount":
			_enter_mount()
		"prep":
			_enter_prep()
		"lid":
			_enter_lid()
		"comb":
			_enter_comb()
		"heads":
			_enter_heads()
		"unstick":
			_enter_unstick()
		"close":
			_enter_close()
		"link":
			_enter_link()
		"order":
			_enter_order()
		"copy", "pass1":
			_enter_copy()
		"pass2":
			_enter_pass2()
		"block":
			_enter_block()
		"scan":
			_say("DR_S_SCAN")
			_scan_y = 0.0
		"restore":
			_enter_restore()
		"puzzle":
			_enter_puzzle()
		"give":
			_enter_give()
		"result":
			_enter_result()
	_bar.visible = _bar_box.get_child_count() > 0
	_canvas.queue_redraw()


func _quit() -> void:
	if _sent:
		return
	_sent = true
	_player.stop()
	done.emit(false)


func _finish() -> void:
	if _sent:
		return
	_sent = true
	_player.stop()
	done.emit(stars > 0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _ready_done:
		if _stage == "result":
			_finish()
		else:
			_quit()


# ================================================================ story

func _client_name() -> String:
	return tr("DR_NAME_%d" % _client)


func _enter_story() -> void:
	_say("DR_S_STORY")
	var v := UI.vbox(12)
	_pin(v, Rect2(0, 4, 700, 580))
	var card := UI.card(UI.CARD, 16, 22)
	v.add_child(card)
	var h := UI.hbox(14)
	card.add_child(h)
	var av := UI.avatar(_client_name(), Color("8b5cf6"), 82)
	av.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(av)
	var tv := UI.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(UI.label(_client_name(), 24, UI.TEXT, false, UI.font_title))
	tv.add_child(UI.label(tr("DR_ST_" + fault.to_upper()), 22, UI.TEXT, true))
	var want := UI.card(UI.CARD2, 14, 22)
	v.add_child(want)
	var wv := UI.vbox(8)
	want.add_child(wv)
	wv.add_child(UI.label(tr("DR_WANTED").format({"a": tr("DR_CAT_" + str(_wanted[0]).to_upper()), "b": tr("DR_CAT_" + str(_wanted[1]).to_upper())}), 21, UI.TEXT, true, UI.font_bold))
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.add_child(row)
	for c in _wanted:
		var ph := PhotoView.new()
		ph.cat = c
		ph.custom_minimum_size = Vector2(264, 198)
		row.add_child(ph)
	var go := UI.primary(tr("DR_TAKE"), func():
		if _stage == "story":
			_advance(), 84, "clipboard-check")
	go.name = "take"
	_bar_box.add_child(go)


# ================================================================ diagnosis

func _enter_diag() -> void:
	_tool = "listen"
	_tools_done = {}
	_listen_t = 0.0
	_smart_t = 0.0
	_look = {}
	_lc = Vector2(350, 260)
	_sound = _synth(_sound_kind())
	_say("DR_S_DIAG")
	_build_diag_bar()


func _sound_kind() -> String:
	return {"pcb": "silent", "heads": "click", "stick": "buzz", "bad": "scrape", "deleted": "ok"}[fault]


func _build_diag_bar() -> void:
	UI.clear(_bar_box)
	var row := UI.hbox(8)
	_bar_box.add_child(row)
	var defs := [["listen", "DR_LISTEN", "ear"], ["look", "DR_LOOK", "scan-eye"], ["smart", "DR_SMART", "chart-bar"]]
	for d in defs:
		var id: String = d[0]
		var ic: String = "check" if _tools_done.has(id) else str(d[2])
		var col := UI.ACCENT if _tool == id else (Color("c4eccf") if _tools_done.has(id) else UI.CARD2)
		var b := UI.button(tr(d[1]), func(): _set_tool(id), col, 82, 19, ic)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.name = "tool_" + id
		row.add_child(b)
	_decide_btn = UI.primary(tr("DR_DECIDE"), func():
		if _stage == "diag" and _tools_done.size() >= 2:
			_advance(), 76, "wrench")
	_decide_btn.disabled = _tools_done.size() < 2
	_decide_btn.name = "decide"
	_bar_box.add_child(_decide_btn)


func _set_tool(id: String) -> void:
	if _stage != "diag":
		return
	_tool = id
	_listening = false
	_player.stop()
	_down = false
	match id:
		"listen":
			_say("DR_S_LISTEN")
		"look":
			_say("DR_S_LOOK")
		"smart":
			_say("DR_S_SMART")
			if not _tools_done.has("smart"):
				_smart_t = 0.0
	_build_diag_bar()
	_bar.visible = true


func _tool_finished(id: String) -> void:
	if _tools_done.has(id):
		return
	_tools_done[id] = true
	_good(Vector2(350, 700))
	_build_diag_bar()
	if _tools_done.size() == 2:
		_say("DR_S_DIAG2", "good", 3.0)
		UI.bump(_decide_btn)


func _clue_key(id: String) -> String:
	match id:
		"listen":
			return {"pcb": "DR_C_SILENT", "heads": "DR_C_CLICK", "stick": "DR_C_BUZZ", "bad": "DR_C_SCRAPE", "deleted": "DR_C_QUIET"}[fault]
		"look":
			return "DR_C_BURNT" if fault == "pcb" else "DR_C_BOARD_OK"
		"smart":
			return {"pcb": "DR_C_NODEV", "heads": "DR_C_SA", "stick": "DR_C_NOTREADY", "bad": "DR_C_BAD", "deleted": "DR_C_DEL"}[fault]
	return ""


func _clue_bad(id: String) -> bool:
	if id == "look":
		return fault == "pcb"
	return fault != "deleted" or id == "smart"


const DRIVE_DIAG := Rect2(200, 16, 300, 420)
const PCB_DIAG := Rect2(100, 16, 500, 450)
const PART_AT := {"driver": Vector2(0.27, 0.72), "tvs": Vector2(0.79, 0.16), "rom": Vector2(0.74, 0.55)}


func _part_pos(id: String) -> Vector2:
	return PCB_DIAG.position + (PART_AT[id] as Vector2) * PCB_DIAG.size


# ---------------------------------------------------------------- synthesized drive sounds

func _synth(kind: String) -> Dictionary:
	var rate := 22050
	var dur := 4.2
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var marks: Array = []
	var lp := 0.0
	# motor hum of a healthy drive
	if kind in ["ok", "click", "scrape"]:
		for i in n:
			var tt := float(i) / rate
			lp += 0.18 * (rng.randf_range(-1.0, 1.0) - lp)
			out[i] = 0.09 * sin(TAU * 120.0 * tt) + 0.045 * sin(TAU * 240.0 * tt) + 0.02 * sin(TAU * 362.0 * tt) + lp * 0.05
	else:
		for i in n:
			out[i] = rng.randf_range(-1.0, 1.0) * 0.004
	match kind:
		"ok":
			for at in [0.6, 1.75, 2.1, 3.4]:
				_burst_into(out, rate, at, 0.02, 0.18, 0.5, rng)
			marks = [[0.3, "DR_ONO_HUM"], [2.3, "DR_ONO_HUM"]]
		"click":
			for k in 6:
				var at2 := 0.35 + k * 0.68
				_chirp_into(out, rate, at2 - 0.11, 0.07, 1700.0, 500.0, 0.14)
				_burst_into(out, rate, at2, 0.012, 0.9, 1.0, rng)
				_tone_into(out, rate, at2, 0.05, 78.0, 0.55)
				marks.append([at2, "DR_ONO_CLICK"])
		"buzz":
			for k in 4:
				var at3 := 0.25 + k * 1.0
				for i in int(0.5 * rate):
					var j := int(at3 * rate) + i
					if j >= n:
						break
					var tt2 := float(i) / rate
					var env := minf(1.0, tt2 * 40.0) * minf(1.0, (0.5 - tt2) * 30.0)
					var sq := 1.0 if fmod(tt2 * 165.0, 1.0) < 0.5 else -1.0
					out[j] += (sq * 0.16 + sin(TAU * 660.0 * tt2) * 0.07) * env * (0.7 + 0.3 * sin(TAU * 26.0 * tt2))
				marks.append([at3 + 0.1, "DR_ONO_BEEP"])
		"scrape":
			for at4 in [0.7, 0.86, 1.02, 2.35, 2.5, 3.3, 3.46, 3.62]:
				_burst_into(out, rate, at4, 0.07, 0.34, 0.14, rng)
			marks = [[0.72, "DR_ONO_SCRAPE"], [2.37, "DR_ONO_SCRAPE"], [3.32, "DR_ONO_SCRAPE"]]
		"silent":
			_burst_into(out, rate, 0.25, 0.008, 0.2, 0.6, rng)
			marks = [[0.6, "DR_ONO_SILENT"], [2.6, "DR_ONO_SILENT"]]
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(out[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	# peak envelope at 100 Hz, for the waveform drawn on screen (works with the sound muted)
	var step := int(rate / 100.0)
	var env_a := PackedFloat32Array()
	var i2 := 0
	while i2 < n:
		var peak := 0.0
		for j2 in range(i2, mini(n, i2 + step)):
			peak = maxf(peak, absf(out[j2]))
		env_a.append(peak)
		i2 += step
	return {"stream": w, "env": env_a, "marks": marks, "dur": dur}


func _burst_into(out: PackedFloat32Array, rate: int, at: float, length: float, vol: float, cut: float, rng: RandomNumberGenerator) -> void:
	var lp := 0.0
	var cnt := int(length * rate)
	var start := int(at * rate)
	for i in cnt:
		var j := start + i
		if j < 0 or j >= out.size():
			continue
		lp += cut * (rng.randf_range(-1.0, 1.0) - lp)
		out[j] += lp * vol * (1.0 - float(i) / cnt)


func _tone_into(out: PackedFloat32Array, rate: int, at: float, length: float, freq: float, vol: float) -> void:
	var cnt := int(length * rate)
	var start := int(at * rate)
	for i in cnt:
		var j := start + i
		if j < 0 or j >= out.size():
			continue
		out[j] += sin(TAU * freq * i / rate) * vol * (1.0 - float(i) / cnt)


func _chirp_into(out: PackedFloat32Array, rate: int, at: float, length: float, f0: float, f1: float, vol: float) -> void:
	var cnt := int(length * rate)
	var start := int(at * rate)
	var ph := 0.0
	for i in cnt:
		var j := start + i
		var k := float(i) / cnt
		ph += lerpf(f0, f1, k) / rate
		if j < 0 or j >= out.size():
			continue
		out[j] += sin(TAU * ph) * vol * sin(PI * k)


func _listen_start() -> void:
	if _tool != "listen":
		return
	_listening = true
	if Game.settings.get("sound", true):
		_player.stream = _sound.stream
		_player.play(fmod(_listen_t, float(_sound.dur)))
	Sfx.vibrate(15)


func _listen_stop() -> void:
	_listening = false
	_player.stop()


# ================================================================ method

func _enter_method() -> void:
	_say("DR_S_METHOD")
	_method_btns = {}
	var v := UI.vbox(10)
	_pin(v, Rect2(0, 0, 700, 856))
	var clues := HFlowContainer.new()
	clues.add_theme_constant_override("h_separation", 8)
	clues.add_theme_constant_override("v_separation", 6)
	clues.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(clues)
	for id in ["listen", "look", "smart"]:
		if _tools_done.has(id):
			clues.add_child(UI.badge(tr(_clue_key(id)), UI.DANGER if _clue_bad(id) else UI.GREEN, 17, {"listen": "ear", "look": "scan-eye", "smart": "chart-bar"}[id]))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	for m in _methods:
		var mid: String = m
		var b := _choice(METHOD_ICONS[mid], tr("DR_M_" + mid.to_upper()), tr("DR_M_" + mid.to_upper() + "_D"), METHOD_COLORS[mid], func(): _choose(mid), 232)
		b.name = "method_" + mid
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		_method_btns[mid] = b


## A tall button with a big icon, a title and a line of explanation.
func _choice(icon_name: String, title: String, sub: String, col: Color, cb: Callable, h := 170) -> Button:
	var b := UI.button("", cb, UI.CARD, h, 20)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for k in ["margin_left", "margin_right"]:
		m.add_theme_constant_override(k, 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 14)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var v := UI.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", UI.box(Color(col, 0.16), 40, 10))
	disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(UI.icon(icon_name, col.darkened(0.1), 46))
	v.add_child(disc)
	var tl := UI.label(title, 21, UI.TEXT, true, UI.font_bold)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	if sub != "":
		var sl := UI.label(sub, 16, UI.MUTED, true)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sl)
	return b


func _choose(m: String) -> void:
	if _stage != "method" or _busy > 0.0:
		return
	var b: Button = _method_btns[m]
	if m == RIGHT[fault]:
		UI.color_button(b, Color("b9f0ca"))
		for k in _method_btns:
			if k != m:
				(_method_btns[k] as Button).disabled = true
		_say("DR_OK_" + fault.to_upper(), "good")
		_good(Vector2(350, 420))
		_next_in(1.9)
		return
	UI.color_button(b, Color("ffd5d8"))
	b.disabled = true
	match m:
		"freezer":
			_mistake("DR_E_FREEZER", 20.0)
		"chkdsk":
			_mistake("DR_E_CHKDSK", 25.0)
		"tap":
			_mistake("DR_E_TAP", 20.0)
		"pcb":
			_mistake("DR_E_PCB", 8.0)
		"heads", "stick":
			_mistake("DR_E_OPEN", 15.0)
		"image":
			match fault:
				"pcb":
					_mistake("DR_E_IMG_PCB", 8.0)
				"heads":
					_mistake("DR_E_IMG_CLICK", 30.0)
				"stick":
					_mistake("DR_E_IMG_STICK", 30.0)
				"deleted":
					# harmless but not enough: an image alone does not bring deleted files back
					_say("DR_E_IMG_DEL", "warn", 4.0)
					Sfx.play("msg")
		"scan":
			match fault:
				"pcb":
					_mistake("DR_E_IMG_PCB", 8.0)
				"heads":
					_mistake("DR_E_IMG_CLICK", 30.0)
				"stick":
					_mistake("DR_E_IMG_STICK", 30.0)
				_:
					_mistake("DR_E_SCAN_SICK", 20.0)


# ================================================================ donor / boards

const PATIENT_R := Rect2(210, 20, 280, 300)


func _donor_rect(k: int) -> Rect2:
	return Rect2(12 + k * 230, 400, 216, 400)


func _press_donor(p: Vector2) -> void:
	for k in _donors.size():
		var d: Dictionary = _donors[k]
		if _donor_rect(k).has_point(p) and not d.get("tried", false) and _busy <= 0.0:
			d["tried"] = true
			if d.ok:
				d["chosen"] = true
				_good(_donor_rect(k).get_center())
				_say("DR_DONOR_OK", "good")
				_next_in(1.0)
			else:
				_mistake("DR_E_DONOR_HEADS" if fault == "heads" else "DR_E_DONOR_PCB", 6.0)


# ================================================================ screws (PCB)

const BOARD_BIG := Rect2(130, 30, 440, 660)


func _enter_screws() -> void:
	_say("DR_S_SCREWS")
	_screws.clear()
	for q in [Vector2(0.09, 0.07), Vector2(0.91, 0.07), Vector2(0.91, 0.5), Vector2(0.09, 0.93), Vector2(0.91, 0.93)]:
		_screws.append({"p": BOARD_BIG.position + q * BOARD_BIG.size, "out": false, "turn": 0.0})
	_board_off = Vector2.ZERO
	_board_drag = false


func _screws_left() -> int:
	var n := 0
	for s in _screws:
		if not s.out:
			n += 1
	return n


func _press_screws(p: Vector2) -> void:
	for s in _screws:
		if not s.out and s.turn == 0.0 and (s.p as Vector2).distance_to(p) < 46.0:
			s.turn = 0.01
			Sfx.play("screw")
			Sfx.vibrate(25)
			return
	if _screws_left() == 0 and BOARD_BIG.grow(30).has_point(p):
		_board_drag = true


# ================================================================ ROM transfer

const ROM_P := Rect2(14, 30, 326, 480)
const ROM_D := Rect2(360, 30, 326, 480)
const ROM_AT := Vector2(0.6, 0.5)
const GAUGE := Rect2(50, 610, 600, 44)


func _rom_home() -> Vector2:
	return ROM_P.position + ROM_AT * ROM_P.size


func _rom_foot() -> Vector2:
	return ROM_D.position + ROM_AT * ROM_D.size


func _enter_rom() -> void:
	_rom_phase = "off"
	_temp = 25.0
	_chip = _rom_home()
	_chip_rot = 0
	_chip_drag = false
	_torn = false
	_say("DR_S_ROM_HEAT")


func _rom_bar() -> void:
	UI.clear(_bar_box)
	if _rom_phase == "move":
		var rb := UI.button(tr("DR_ROTATE"), _rotate_chip, UI.ACCENT, 82, 24, "rotate-ccw")
		rb.name = "rotate"
		_bar_box.add_child(rb)
	_bar.visible = _bar_box.get_child_count() > 0


func _rotate_chip() -> void:
	if _rom_phase != "move":
		return
	_chip_rot = (_chip_rot + 1) % 4
	Sfx.play("click")


func _press_rom(p: Vector2) -> void:
	match _rom_phase:
		"off":
			if p.distance_to(_chip) < 70.0:
				_heat = true
				_chip_drag = false
				_grab = p
		"move":
			if p.distance_to(_chip) < 80.0:
				_chip_drag = true
				_chip_moved = false
		"solder":
			if p.distance_to(_chip) < 90.0:
				_heat = true


func _lift_chip(p: Vector2) -> void:
	_heat = false
	_chip_drag = true
	_chip_moved = true
	_rom_phase = "move"
	_chip = p + Vector2(0, -40)
	_chip_rot = 1 + _rng.randi() % 3
	Sfx.play("pop")
	_say("DR_S_ROM_MOVE")
	_rom_bar()


func _drag_rom(p: Vector2) -> void:
	match _rom_phase:
		"off":
			if _heat and p.distance_to(_grab) > 44.0:
				# pulling the chip away: it only comes off cleanly while the solder is liquid
				if _temp >= ROM_MELT:
					_lift_chip(p)
				elif not _torn:
					_torn = true
					_mistake("DR_E_BOARD", 12.0)
					_lift_chip(p)
		"move":
			if _chip_drag:
				_chip = (p + Vector2(0, -40)).clamp(Vector2(40, 40), V - Vector2(40, 40))
				_chip_moved = true


func _release_rom(p: Vector2) -> void:
	match _rom_phase:
		"off":
			_heat = false
			if _temp >= ROM_MELT:
				_say("DR_S_ROM_PULL", "good")
		"move":
			if _chip_drag:
				_chip_drag = false
				if not _chip_moved or p.distance_to(_grab) < 12.0:
					_rotate_chip()
					return
				if _chip.distance_to(_rom_foot()) < 56.0:
					if _chip_rot == 0:
						_chip = _rom_foot()
						_rom_phase = "solder"
						_temp = 25.0
						Sfx.play("snap")
						_say("DR_S_ROM_SOLDER")
						_rom_bar()
					else:
						_mistake("DR_E_KEY", 4.0)
						_chip = _rom_foot() + Vector2(0, 90)
		"solder":
			if _heat:
				_heat = false
				if _temp >= ROM_MELT and _temp <= ROM_BURN:
					_good(_rom_foot())
					_say("DR_ROM_DONE", "good")
					_next_in(1.0)
				elif _temp > 80.0:
					_say("DR_E_COLD", "warn", 3.0)
					Sfx.play("msg")


# ================================================================ mount board

const MOUNT_DRIVE := Rect2(150, 24, 400, 540)
const MOUNT_TRAY := Rect2(175, 612, 350, 232)


func _enter_mount() -> void:
	_say("DR_S_MOUNT")
	_board_off = Vector2.ZERO
	_board_drag = false


# ================================================================ clean box

const BOX_DRIVE := Rect2(225, 190, 250, 320)
const HANDS := [Vector2(215, 640), Vector2(485, 640)]
const GLOVE_HOME := [Vector2(150, 782), Vector2(550, 782)]
const SWITCH := Vector2(612, 96)


func _enter_prep() -> void:
	_say("DR_S_PREP")
	_gloves = [false, false]
	_glove_pos = [GLOVE_HOME[0], GLOVE_HOME[1]]
	_glove_drag = -1
	_filter = false
	_dust = 3520.0


func _press_prep(p: Vector2) -> void:
	for k in 2:
		if not _gloves[k] and (_glove_pos[k] as Vector2).distance_to(p) < 80.0:
			_glove_drag = k
			Sfx.play("flip")
			return
	if p.distance_to(SWITCH) < 56.0:
		if not _filter:
			_filter = true
			Sfx.play("power")
			Sfx.vibrate(40)
		return
	if BOX_DRIVE.has_point(p) and _busy <= 0.0:
		if not (_gloves[0] and _gloves[1]):
			_mistake("DR_E_GLOVES", 8.0)
		elif _dust > 0.0:
			_mistake("DR_E_DUST", 14.0)
			_dust = minf(3520.0, _dust + 900.0)
		else:
			_good(BOX_DRIVE.get_center())
			_next_in(0.5)


func _release_prep(_p: Vector2) -> void:
	if _glove_drag >= 0:
		var k := _glove_drag
		_glove_drag = -1
		for h in 2:
			var taken: bool = _gloves[h]
			if not taken and (_glove_pos[k] as Vector2).distance_to(HANDS[h]) < 100.0:
				_gloves[h] = true
				_glove_pos[k] = HANDS[h]
				Sfx.play("snap")
				_prep_check()
				return
		_glove_pos[k] = GLOVE_HOME[k]


func _prep_check() -> void:
	if _gloves[0] and _gloves[1] and _filter and _dust <= 0.0:
		_say("DR_S_PREP_GO", "good")
		Sfx.play("coin")


# ================================================================ lid

const LID := Rect2(110, 36, 480, 620)


func _lid_screw_pos(k: int) -> Vector2:
	var q: Vector2 = [Vector2(0.08, 0.06), Vector2(0.92, 0.06), Vector2(0.08, 0.5), Vector2(0.92, 0.5), Vector2(0.08, 0.94), Vector2(0.92, 0.94)][k]
	return LID.position + q * LID.size


func _enter_lid() -> void:
	_say("DR_S_LID")
	_screws.clear()
	for k in 6:
		_screws.append({"p": _lid_screw_pos(k), "out": false, "turn": 0.0})
	_lid_off = Vector2.ZERO
	_lid_drag = false
	_arm = PARK_A if fault == "heads" else STUCK_A
	_plat = 0.0


func _press_lid(p: Vector2) -> void:
	for s in _screws:
		if not s.out and s.turn == 0.0 and (s.p as Vector2).distance_to(p) < 46.0:
			s.turn = 0.01
			Sfx.play("screw")
			Sfx.vibrate(25)
			return
	if LID.has_point(p):
		if _screws_left() > 0:
			_say("DR_E_SCREWS", "warn", 2.0)
		else:
			_lid_drag = true


# ================================================================ head stack (clicking drive)

const TRAY_COMB := Vector2(150, 776)
const NEW_STACK_HOME := Vector2(380, 770)
const LID_THUMB := Vector2(600, 772)


func _tip(deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return PIVOT + Vector2(cos(a), sin(a)) * ARM


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * k)


func _on_arm(p: Vector2, deg: float, off := Vector2.ZERO) -> bool:
	return _seg_dist(p, PIVOT + off, _tip(deg) + off) < 44.0 or p.distance_to(PIVOT + off) < 56.0 or p.distance_to(_tip(deg) + off) < 56.0


func _on_platter(p: Vector2) -> bool:
	var d := p.distance_to(PC_C)
	return d < PC_R - 10.0 and d > 96.0


func _fingerprint() -> void:
	if not _touched:
		_touched = true
		_mistake("DR_E_TOUCH", 12.0)


func _enter_comb() -> void:
	_say("DR_S_COMB")
	_comb_on = false
	_comb_pos = TRAY_COMB
	_comb_drag = false
	_stack = Vector2.ZERO
	_stack_drag = false
	_stack_in = true
	_arm = PARK_A
	_touched = false


func _press_comb(p: Vector2) -> void:
	_touched = false
	if not _comb_on and p.distance_to(_comb_pos) < 78.0:
		_comb_drag = true
		Sfx.play("flip")
		return
	if _on_arm(p, _arm):
		_stack_drag = true
		return
	if _on_platter(p):
		_fingerprint()


func _drag_comb(prev: Vector2, p: Vector2) -> void:
	if _comb_drag:
		_comb_pos = p + Vector2(0, -36)
	elif _stack_drag:
		if not _comb_on:
			if p.distance_to(_grab) > 46.0:
				_stack_drag = false
				_mistake("DR_E_NOCOMB", 14.0)
		else:
			_stack += p - prev
	elif _on_platter(p):
		_fingerprint()


func _release_comb(_p: Vector2) -> void:
	if _comb_drag:
		_comb_drag = false
		if _comb_pos.distance_to(_tip(_arm)) < 70.0:
			_comb_on = true
			_comb_pos = _tip(_arm)
			Sfx.play("snap")
			_good(_tip(_arm))
			_say("DR_S_COMB_OUT", "good")
		else:
			_comb_pos = TRAY_COMB
	if _stack_drag:
		_stack_drag = false
		if _stack.y > 170.0 or _stack.length() > 260.0:
			_stack_in = false
			Sfx.play("box")
			_good(Vector2(350, 700))
			_next_in(0.7)
		else:
			_stack = Vector2.ZERO


# ---------------------------------------------------------------- donor heads in

func _enter_heads() -> void:
	_say("DR_S_HEADS_IN")
	_heads_phase = "insert"
	_stack = NEW_STACK_HOME - PIVOT
	_stack_drag = false
	_stack_in = false
	_comb_on = true
	_comb_pos = _tip(_arm) + _stack
	_comb_drag = false
	_lid_back = LID_THUMB
	_lid_drag = false
	_arm = PARK_A
	_touched = false


func _press_heads(p: Vector2) -> void:
	_touched = false
	match _heads_phase:
		"insert":
			if _on_arm(p, _arm, _stack):
				_stack_drag = true
				Sfx.play("flip")
				return
		"comb":
			if p.distance_to(_comb_pos) < 70.0:
				_comb_drag = true
				Sfx.play("flip")
				return
		"lid":
			if p.distance_to(_lid_back) < 90.0:
				_lid_drag = true
				Sfx.play("flip")
				return
	if _on_platter(p):
		_fingerprint()


func _drag_heads(prev: Vector2, p: Vector2) -> void:
	if _stack_drag:
		_stack += p - prev
		_comb_pos = _tip(_arm) + _stack
	elif _comb_drag:
		_comb_pos = p + Vector2(0, -36)
	elif _lid_drag:
		_lid_back += p - prev
	elif _on_platter(p):
		_fingerprint()


func _release_heads(_p: Vector2) -> void:
	if _stack_drag:
		_stack_drag = false
		if _stack.length() < 90.0:
			_stack = Vector2.ZERO
			_stack_in = true
			_comb_pos = _tip(_arm)
			_heads_phase = "comb"
			Sfx.play("snap")
			_good(PIVOT)
			_say("DR_S_HEADS_COMB")
		else:
			_stack = NEW_STACK_HOME - PIVOT
		if not _stack_in:
			_comb_pos = _tip(_arm) + _stack
	elif _comb_drag:
		_comb_drag = false
		if _comb_pos.distance_to(_tip(_arm)) > 130.0:
			_comb_on = false
			_heads_phase = "lid"
			Sfx.play("pop")
			_say("DR_S_HEADS_LID")
		else:
			_comb_pos = _tip(_arm)
	elif _lid_drag:
		_lid_drag = false
		if _lid_back.distance_to(LID.get_center()) < 190.0:
			_lid_back = LID.get_center()
			_heads_phase = "done"
			Sfx.play("snap")
			_good(LID.get_center())
			_say("DR_HEADS_NOTE", "good")
			_next_in(1.6)
		else:
			_lid_back = LID_THUMB


# ================================================================ stuck heads

func _enter_unstick() -> void:
	_say("DR_S_SPIN")
	_spin = 0.0
	_plat = 0.0
	_arm = STUCK_A
	_arm_drag = false
	_spinning = false
	_touched = false


func _press_unstick(p: Vector2) -> void:
	_touched = false
	if p.distance_to(PC_C) < 96.0:
		_spinning = true
		return
	if p.distance_to(_tip(_arm)) < 60.0 or _on_arm(p, _arm):
		if _spin < TAU:
			_mistake("DR_E_SCRATCH", 18.0)
		else:
			_arm_drag = true
		return
	if _on_platter(p):
		_fingerprint()


func _drag_unstick(prev: Vector2, p: Vector2) -> void:
	if _spinning:
		var a0 := (prev - PC_C).angle()
		var a1 := (p - PC_C).angle()
		var da := wrapf(a1 - a0, -PI, PI)
		if p.distance_to(PC_C) > 130.0 and _on_platter(p):
			_spinning = false
			_fingerprint()
			return
		_plat += da
		var before := _spin
		_spin += absf(da)
		if int(before / 0.7) != int(_spin / 0.7) and _spin < TAU:
			Sfx.play_pitch("screw", 0.6)
		if before < TAU and _spin >= TAU:
			Sfx.play("coin")
			Sfx.vibrate(50)
			_say("DR_S_PARK", "good")
			_burst(PC_C, UI.GOLD, 14)
	elif _arm_drag:
		var ang := rad_to_deg((p - PIVOT).angle())
		_arm = clampf(ang, STUCK_A, PARK_A)
		if _arm >= PARK_A - 3.0:
			_arm = PARK_A
			_arm_drag = false
			Sfx.play("snap")
			_good(_tip(_arm))
			_say("DR_PARKED", "good")
			_next_in(1.0)
	elif _on_platter(p):
		_fingerprint()


func _enter_close() -> void:
	_say("DR_S_CLOSE")
	_lid_back = LID_THUMB
	_lid_drag = false


# ================================================================ link source → destination

const BOX_PAT := Rect2(28, 110, 300, 330)
const BOX_SPARE := Rect2(372, 110, 300, 330)
const BOX_PC := Rect2(190, 570, 320, 210)


func _enter_link() -> void:
	_say("DR_S_LINK")
	_link_from = ""
	_link_done = 0.0


func _box_at(p: Vector2) -> String:
	if BOX_PAT.has_point(p):
		return "patient"
	if BOX_SPARE.has_point(p):
		return "spare"
	return ""


func _release_link(p: Vector2) -> void:
	if _link_from == "" or _link_done > 0.0 or _busy > 0.0:
		_link_from = ""
		return
	var to := _box_at(p)
	if to == "" or to == _link_from:
		_link_from = ""
		return
	if _link_from == "patient":
		_link_done = 0.001
		_say("DR_RULE", "good")
		_good(BOX_SPARE.get_center())
		_next_in(1.7)
	else:
		_link_from = ""
		_mistake("DR_E_WRITE", 35.0)


# ================================================================ imaging

const MAP := Rect2(30, 134, 640, 640)


func _cell(i: int) -> Rect2:
	var cw := MAP.size.x / COLS
	var ch := MAP.size.y / ROWS
	var col := i % COLS
	var row := int(floor(i / float(COLS)))
	return Rect2(MAP.position.x + col * cw + 2, MAP.position.y + row * ch + 2, cw - 4, ch - 4)


func _cell_at(p: Vector2) -> int:
	for i in COLS * ROWS:
		if _cell(i).grow(2).has_point(p):
			return i
	return -1


func _enter_order() -> void:
	_say("DR_S_ORDER")
	_table_first = false
	var v := UI.vbox(14)
	_pin(v, Rect2(30, 500, 640, 340))
	var a := _choice("list-checks", tr("DR_ORDER_TABLE"), tr("DR_ORDER_TABLE_D"), UI.GREEN, func(): _order(true), 160)
	a.name = "order_table"
	v.add_child(a)
	var b := _choice("layout-grid", tr("DR_ORDER_ALL"), tr("DR_ORDER_ALL_D"), UI.MUTED, func(): _order(false), 160)
	b.name = "order_all"
	v.add_child(b)


func _order(table: bool) -> void:
	if _stage != "order" or _busy > 0.0:
		return
	_table_first = table
	if table:
		_say("DR_ORDER_OK", "good")
		_good(MAP.get_center())
		_next_in(1.6)
	else:
		_say("DR_ORDER_NO", "warn")
		Sfx.play("msg")
		_next_in(1.2)


func _enter_copy() -> void:
	_cur = 0
	_acc = 0.0
	_stuck = -1
	_dead = false
	_copy_over = false
	_health = {"pcb": 100.0, "heads": 80.0, "stick": 85.0, "bad": 100.0}.get(fault, 100.0)
	_say("DR_S_COPY")
	_skip_btn = UI.button(tr("DR_SKIP"), _skip, UI.WARN, 92, 28, "arrow-right")
	_skip_btn.disabled = true
	_skip_btn.name = "skip"
	_bar_box.add_child(_skip_btn)


func _skip() -> void:
	if _stuck < 0 or _dead:
		return
	var area: int = _bad[_stuck].area
	for i in _bad:
		if int(_bad[i].area) == area and _zones[i] == 0:
			_zones[i] = 3
	_stuck = -1
	_skip_btn.disabled = true
	Sfx.play("whoosh")


func _copy_tick(delta: float) -> void:
	if _copy_over or _busy > 0.0:
		return
	var drain: float = {"pcb": 0.0, "heads": 1.4, "stick": 0.7, "bad": 0.0}.get(fault, 0.0)
	_health -= drain * delta
	if _stuck >= 0:
		_health -= 9.0 * delta
		if int(_st * 5.0) != int((_st - delta) * 5.0):
			Sfx.play_pitch("screw", 0.75)
	else:
		_acc += delta * 14.0
		while _acc >= 1.0 and _cur < COLS * ROWS:
			_acc -= 1.0
			if _zones[_cur] == 0:
				if _bad.has(_cur):
					_stuck = _cur
					_skip_btn.disabled = false
					UI.bump(_skip_btn)
					Sfx.play("bad")
					Sfx.vibrate(60)
					break
				_zones[_cur] = 2
				if _cur % 5 == 0:
					Sfx.play_pitch("click", 1.9)
			_cur += 1
	if _health <= 0.0:
		_health = 0.0
		_die()
	elif _cur >= COLS * ROWS and _stuck < 0:
		_copy_over = true
		_skip_btn.disabled = true
		Sfx.play("coin")
		_say("DR_PASS_DONE", "good")
		_next_in(1.4)


func _die() -> void:
	_dead = true
	_copy_over = true
	_stuck = -1
	if is_instance_valid(_skip_btn):
		_skip_btn.disabled = true
	_say("DR_E_DIED", "bad")
	_flash = 0.8
	_shake = 0.3
	Sfx.play("power")
	Sfx.vibrate(250)
	_next_in(2.4)


func _enter_pass2() -> void:
	_copy_over = false
	_reverse = false
	_retry_i = -1
	_tries = {}
	_say("DR_S_PASS2")
	var row := UI.hbox(8)
	_bar_box.add_child(row)
	_reverse_btn = UI.button(tr("DR_REVERSE"), _toggle_reverse, UI.CARD2, 84, 20, "rotate-ccw")
	_reverse_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reverse_btn.name = "reverse"
	row.add_child(_reverse_btn)
	var fin := UI.primary(tr("DR_FINISH"), _finish_pass, 84, "check")
	fin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fin.name = "finish"
	row.add_child(fin)
	if _dead:
		_next_in(0.2)


func _toggle_reverse() -> void:
	_reverse = not _reverse
	UI.color_button(_reverse_btn, UI.ACCENT if _reverse else UI.CARD2)
	_reverse_btn.icon = Icons.tex("check" if _reverse else "rotate-ccw", 52)
	_say("DR_REVERSE_HINT" if _reverse else "DR_S_PASS2")


func _finish_pass() -> void:
	if _stage != "pass2" or _busy > 0.0 or _copy_over:
		return
	_copy_over = true
	Sfx.play("coin")
	_next_in(0.6)


func _press_pass2(p: Vector2) -> void:
	if _retry_i >= 0 or _dead or _copy_over:
		return
	var i := _cell_at(p)
	if i < 0 or _zones[i] != 3:
		return
	_retry_i = i
	_retry_t = 0.5
	Sfx.play_pitch("screw", 0.8)


func _pass2_tick(delta: float) -> void:
	if _retry_i < 0:
		return
	_retry_t -= delta
	if _retry_t > 0.0:
		return
	var i := _retry_i
	_retry_i = -1
	_health -= 5.0 if _reverse else 6.0
	_tries[i] = int(_tries.get(i, 0)) + 1
	var need := int(_bad[i].need) - (1 if _reverse else 0)
	need = maxi(1, need)
	if int(_tries[i]) >= need:
		_zones[i] = 4
		Sfx.play("coin")
		var found := false
		for ph in _photos:
			if int(ph.zone) == i:
				found = true
		if found:
			_float(_cell(i).get_center(), tr("DR_PHOTO_SAVED"), UI.GREEN, 24)
			_burst(_cell(i).get_center(), UI.GREEN, 14)
		if _table_first and _sick_photos_left() == 0:
			_say("DR_ALL_PHOTOS", "good")
	else:
		Sfx.play_pitch("bad", 1.3)
		_float(_cell(i).get_center(), tr("DR_AGAIN"), UI.WARN, 22)
	if _health <= 0.0:
		_health = 0.0
		_die()


func _sick_photos_left() -> int:
	var n := 0
	for ph in _photos:
		if _zones[int(ph.zone)] == 3:
			n += 1
	return n


func _copied_share() -> float:
	var n := 0
	for z in _zones:
		if z == 2 or z == 4:
			n += 1
	return n / float(COLS * ROWS)


# ================================================================ deleted files: blocker, scan, restore

const PAT_SOFT := Rect2(50, 520, 260, 300)
const PC_SOFT := Rect2(170, 14, 360, 250)
const BLK_HOME := Vector2(520, 700)
const BLK_GAP := Vector2(180, 400)
const SCAN := Rect2(30, 90, 640, 720)


func _enter_block() -> void:
	_say("DR_S_BLOCK")
	_blk = BLK_HOME
	_blk_drag = false
	_blk_on = false
	var b := UI.button(tr("DR_DIRECT"), _direct, UI.CARD2, 80, 20, "plug")
	b.name = "direct"
	_bar_box.add_child(b)


func _direct() -> void:
	if _stage != "block" or _blk_on or _busy > 0.0:
		return
	_mistake("DR_E_DIRECT", 20.0)
	for c in _bar_box.get_children():
		(c as Button).disabled = true


func _scan_files() -> Array:
	var out: Array = []
	for r in 6:
		for c in 4:
			var k := r * 4 + c
			var cw := SCAN.size.x / 4.0
			var ch := SCAN.size.y / 6.0
			out.append({"rect": Rect2(SCAN.position.x + c * cw + 6, SCAN.position.y + r * ch + 6, cw - 12, ch - 12), "k": k})
	return out


func _scan_progress() -> float:
	return clampf((_scan_y - SCAN.position.y) / SCAN.size.y, 0.0, 1.0)


func _scan_to(y: float) -> void:
	var lim := SCAN.end.y
	var before := _scan_progress()
	_scan_y = clampf(maxf(_scan_y, y), SCAN.position.y, lim)
	var now := _scan_progress()
	if int(before * 12.0) != int(now * 12.0):
		Sfx.play_pitch("click", 1.6)
	if now >= 0.985 and before < 0.985:
		_scan_y = lim
		_say("DR_SCAN_DONE", "good")
		_good(SCAN.get_center())
		_next_in(1.5)


func _enter_restore() -> void:
	_say("DR_S_RESTORE")
	_restore_anim = 0.0
	var v := UI.vbox(18)
	_pin(v, Rect2(30, 250, 640, 580))
	var same := _choice("hard-drive", tr("DR_SAME"), tr("DR_SAME_D"), UI.DANGER, func(): _restore(true), 230)
	same.name = "restore_same"
	var other := _choice("hard-drive-download", tr("DR_OTHER"), tr("DR_OTHER_D"), UI.GREEN, func(): _restore(false), 230)
	other.name = "restore_other"
	var first := [same, other]
	_shuffle(first)
	for b in first:
		v.add_child(b)


func _restore(same: bool) -> void:
	if _stage != "restore" or _busy > 0.0 or _restore_anim > 0.0:
		return
	if same:
		_mistake("DR_E_SAME", 30.0)
		var b: Button = _holder.find_child("restore_same", true, false)
		if b:
			b.disabled = true
		return
	_restore_anim = 0.001
	UI.clear(_holder)
	_say("DR_RESTORING", "good")
	_good(Vector2(350, 420))
	_next_in(2.0)


# ================================================================ photos: rebuild and hand back

const PIC := Rect2(50, 190, 600, 450)
const THUMB := Rect2(270, 12, 160, 120)


## Decides which photos made it: unread zones are lost, mistakes take more, the rest survives.
func _settle_photos() -> void:
	if fault in ["pcb", "heads", "stick", "bad"]:
		for ph in _photos:
			var z: int = _zones[int(ph.zone)]
			if z != 2 and z != 4:
				ph.lost = true
	var alive: Array = []
	for i in _photos.size():
		if not _photos[i].lost:
			alive.append(i)
	var final_n := clampi(int(round(alive.size() * _data / 100.0)), 0, alive.size())
	_shuffle(alive)
	# mistakes eat unrequested photos first, so a careless run still leaves something to hand over
	alive.sort_custom(func(a, b): return int(_photos[a].cat in _wanted) < int(_photos[b].cat in _wanted))
	for n in range(alive.size() - final_n):
		_photos[alive[n]].lost = true
	percent = clampi(int(round(_data * (12 - _lost_count_before_data()) / 12.0)), 0, 100)
	var hurt := int(round((100.0 - _data) / 18.0))
	var rest: Array = []
	for i in _photos.size():
		if not _photos[i].lost:
			rest.append(i)
	_shuffle(rest)
	for n in mini(hurt, rest.size()):
		_photos[rest[n]].hurt = true


func _lost_count_before_data() -> int:
	# photos lost only because their zone was never copied
	if fault == "deleted":
		return 0
	var n := 0
	for ph in _photos:
		var z: int = _zones[int(ph.zone)]
		if z != 2 and z != 4:
			n += 1
	return n


func _alive_count() -> int:
	var n := 0
	for ph in _photos:
		if not ph.lost:
			n += 1
	return n


func _hero() -> Dictionary:
	for ph in _photos:
		if not ph.lost and ph.cat == _wanted[0]:
			return ph
	for ph in _photos:
		if not ph.lost and ph.cat in _wanted:
			return ph
	for ph in _photos:
		if not ph.lost:
			return ph
	return _photos[0]


func _enter_puzzle() -> void:
	_settle_photos()
	_solved = false
	_drag_tile = -1
	_say("DR_S_PUZZLE")
	var hero := _hero()
	var thumb := PhotoView.new()
	thumb.cat = hero.cat
	thumb.variant = hero.v
	thumb.damage = 2 if hero.lost else 0
	_pin(thumb, THUMB)
	var slots := [0, 1, 2, 3, 4, 5]
	for guard in 50:
		_shuffle(slots)
		var moved := 0
		for i in 6:
			if slots[i] != i:
				moved += 1
		if moved >= 4:
			break
	_tiles.clear()
	for i in 6:
		var pv := PhotoView.new()
		pv.cat = hero.cat
		pv.variant = hero.v
		pv.damage = 1 if hero.hurt and i % 3 == 0 else (2 if hero.lost else 0)
		pv.region = Rect2((i % 3) * 100.0 / 3.0, floorf(i / 3.0) * 37.5, 100.0 / 3.0, 37.5)
		_holder.add_child(pv)
		_tiles.append({"node": pv, "home": i, "slot": slots[i]})
	var leave := UI.button(tr("DR_LEAVE"), _leave_puzzle, UI.CARD2, 80, 22, "arrow-right")
	leave.name = "leave"
	_bar_box.add_child(leave)


func _slot_rect(i: int) -> Rect2:
	var w := PIC.size.x / 3.0
	var h := PIC.size.y / 2.0
	return Rect2(PIC.position + Vector2((i % 3) * w, floorf(i / 3.0) * h), Vector2(w, h))


func _place_tiles() -> void:
	for i in _tiles.size():
		var t: Dictionary = _tiles[i]
		var node: Control = t.node
		var r := _slot_rect(int(t.slot))
		if i == _drag_tile:
			r.position = _pos - _tile_off
		var gap := 0.0 if _solved else 3.0
		node.position = _to_screen(r.position + Vector2(gap, gap) * 0.5)
		node.size = (r.size - Vector2(gap, gap)) * _sc


func _press_puzzle(p: Vector2) -> void:
	if _solved:
		return
	for i in _tiles.size():
		var r := _slot_rect(int(_tiles[i].slot))
		if r.has_point(p):
			_drag_tile = i
			_tile_off = p - r.position
			var node: Control = _tiles[i].node
			_holder.move_child(node, -1)
			Sfx.play("flip")
			return


func _release_puzzle(p: Vector2) -> void:
	if _drag_tile < 0:
		return
	var i := _drag_tile
	_drag_tile = -1
	var from_slot: int = _tiles[i].slot
	for j in _tiles.size():
		if j != i and _slot_rect(int(_tiles[j].slot)).has_point(p):
			var to_slot: int = _tiles[j].slot
			_tiles[i].slot = to_slot
			_tiles[j].slot = from_slot
			Sfx.play("snap")
			break
	_check_puzzle()


func _check_puzzle() -> void:
	for t in _tiles:
		if t.slot != t.home:
			return
	_solved = true
	_say("DR_PUZZLE_OK", "good")
	Sfx.play("win")
	_burst(PIC.get_center(), UI.GOLD, 40)
	_next_in(1.6)


func _leave_puzzle() -> void:
	if _stage != "puzzle" or _solved or _busy > 0.0:
		return
	_data = maxf(0.0, _data - 5.0)
	_update_data()
	percent = clampi(percent - 5, 0, 100)
	_say("DR_LEFT_IT", "warn")
	_next_in(0.9)


func _thumb_rect(i: int) -> Rect2:
	var col := i % 3
	var row := int(floor(i / 3.0))
	return Rect2(14 + col * 228, 72 + row * 174, 216, 162)


func _enter_give() -> void:
	_picked = []
	_thumbs.clear()
	_say("DR_S_GIVE")
	for i in _photos.size():
		var ph: Dictionary = _photos[i]
		var pv := PhotoView.new()
		pv.cat = ph.cat
		pv.variant = ph.v
		pv.damage = 2 if ph.lost else (1 if ph.hurt else 0)
		_pin(pv, _thumb_rect(i))
		_thumbs.append(pv)
	_give_btn = UI.primary("", _give, 84, "usb")
	_give_btn.name = "give"
	_bar_box.add_child(_give_btn)
	_update_give()


func _update_give() -> void:
	_give_btn.text = tr("DR_GIVE").format({"n": _picked.size(), "max": CAPACITY})
	_give_btn.disabled = _picked.is_empty() and _alive_count() > 0


func _press_give(p: Vector2) -> void:
	for i in _photos.size():
		if _thumb_rect(i).has_point(p):
			if _photos[i].lost:
				_say("DR_LOST_ONE", "warn", 2.0)
				Sfx.play("bad")
				return
			if i in _picked:
				_picked.erase(i)
				Sfx.play("flip")
			elif _picked.size() < CAPACITY:
				_picked.append(i)
				Sfx.play("pop")
				Sfx.vibrate(15)
			else:
				_say("DR_FULL", "warn", 2.0)
				Sfx.play("bad")
			_update_give()
			return


func _give() -> void:
	if _stage != "give" or _busy > 0.0:
		return
	_compute_result()
	_advance()


func _wanted_picked() -> int:
	var n := 0
	for i in _picked:
		if _photos[i].cat in _wanted:
			n += 1
	return n


func _compute_result() -> void:
	var k := _wanted_picked()
	mistakes = _mistakes
	if _mistakes >= 3 or percent < 30:
		stars = 0
	elif percent >= 90 and k >= CAPACITY and _mistakes == 0:
		stars = 3
	elif percent >= 65 and k >= CAPACITY - 1:
		stars = 2
	else:
		stars = 1
	if stars > 0:
		Progress.add("data_recovery_done")
		Progress.best("data_recovery_stars", stars)


# ================================================================ result

func _enter_result() -> void:
	_say("DR_S_RESULT", "good")
	var good := stars > 0
	var v := UI.vbox(12)
	_pin(v, Rect2(0, 190, 700, 670))
	var quote := UI.card(UI.CARD, 16, 22)
	v.add_child(quote)
	var h := UI.hbox(14)
	quote.add_child(h)
	var av := UI.avatar(_client_name(), Color("8b5cf6"), 76)
	h.add_child(av)
	var ql := UI.label(tr("DR_R_GREAT" if stars == 3 else ("DR_R_OK" if stars > 0 else "DR_R_BAD")), 22, UI.TEXT, true, UI.font_bold)
	h.add_child(ql)
	var facts := UI.card(UI.CARD, 16, 22)
	v.add_child(facts)
	var fv := UI.vbox(6)
	facts.add_child(fv)
	fv.add_child(_fact("image", tr("DR_RES_PHOTOS").format({"n": _alive_count()}), UI.ACCENT))
	fv.add_child(_fact("usb", tr("DR_RES_WANTED").format({"n": _wanted_picked()}), UI.GREEN if _wanted_picked() >= CAPACITY else UI.WARN))
	fv.add_child(_fact("triangle-alert", tr("DR_RES_MISTAKES").format({"n": _mistakes}), UI.GREEN if _mistakes == 0 else UI.DANGER))
	var tip := UI.card(Color("fff3d6"), 16, 22)
	v.add_child(tip)
	var tv := UI.vbox(6)
	tip.add_child(tv)
	var th := UI.hbox(10)
	tv.add_child(th)
	th.add_child(UI.icon("lightbulb", UI.WARN, 30))
	th.add_child(UI.label(tr("DR_TIP_HEAD"), 20, UI.TEXT, false, UI.font_bold))
	tv.add_child(UI.label(tr("DR_TIP_" + fault.to_upper()), 19, UI.TEXT, true))
	tv.add_child(UI.label(tr("DR_TIP_BACKUP"), 19, UI.MUTED, true))
	var btn := UI.primary(tr("DONE"), _finish, 88, "check")
	btn.name = "done"
	_bar_box.add_child(btn)
	if good:
		Sfx.play("win")
		Sfx.vibrate(120)
		for k in 3:
			_burst(Vector2(150 + k * 200, 100), UI.GOLD, 22)
	else:
		Sfx.play("bad")


func _fact(icon_name: String, text: String, col: Color) -> Control:
	var h := UI.hbox(10)
	h.add_child(UI.icon(icon_name, col, 28))
	var l := UI.label(text, 20, UI.TEXT, true, UI.font_bold)
	h.add_child(l)
	return h


# ================================================================ input

func _gui_input(e: InputEvent) -> void:
	if _sent or not _ready_done:
		return
	if e is InputEventMouseButton:
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		var p := _to_virtual(e.position)
		_down = e.pressed
		_pos = p
		if _down:
			_grab = p
			if _busy <= 0.0:
				_press(p)
		else:
			_release(p)
	elif e is InputEventMouseMotion and _down:
		var prev := _pos
		var q := _to_virtual(e.position)
		_pos = q
		if _busy <= 0.0:
			_drag(prev, q)


func _press(p: Vector2) -> void:
	match _stage:
		"diag":
			if _tool == "listen" and DRIVE_DIAG.grow(20).has_point(p):
				_listen_start()
			elif _tool == "look":
				_lc = p + Vector2(0, -140)
		"donor":
			_press_donor(p)
		"screws":
			_press_screws(p)
		"rom":
			_press_rom(p)
		"mount":
			if MOUNT_TRAY.has_point(p):
				_board_drag = true
				Sfx.play("flip")
		"prep":
			_press_prep(p)
		"lid":
			_press_lid(p)
		"comb":
			_press_comb(p)
		"heads":
			_press_heads(p)
		"unstick":
			_press_unstick(p)
		"close":
			if p.distance_to(_lid_back) < 100.0:
				_lid_drag = true
				Sfx.play("flip")
			elif _on_platter(p):
				_touched = false
				_fingerprint()
		"link":
			_link_from = _box_at(p)
		"pass1", "copy":
			if _stuck >= 0 and _cell(_stuck).grow(16).has_point(p):
				_skip()
		"pass2":
			_press_pass2(p)
		"block":
			if not _blk_on and p.distance_to(_blk) < 100.0:
				_blk_drag = true
				Sfx.play("flip")
		"scan":
			if SCAN.grow(20).has_point(p):
				_scan_to(p.y)
		"puzzle":
			_press_puzzle(p)
		"give":
			_press_give(p)


func _drag(prev: Vector2, p: Vector2) -> void:
	match _stage:
		"diag":
			if _tool == "look":
				_lc = p + Vector2(0, -140)
		"screws":
			if _board_drag:
				_board_off += p - prev
		"rom":
			_drag_rom(p)
		"mount":
			if _board_drag:
				_board_off += p - prev
		"prep":
			if _glove_drag >= 0:
				_glove_pos[_glove_drag] = p + Vector2(0, -30)
		"lid":
			if _lid_drag:
				_lid_off += p - prev
		"comb":
			_drag_comb(prev, p)
		"heads":
			_drag_heads(prev, p)
		"unstick":
			_drag_unstick(prev, p)
		"close":
			if _lid_drag:
				_lid_back += p - prev
		"block":
			if _blk_drag:
				_blk = p + Vector2(0, -30)
		"scan":
			if _down:
				_scan_to(p.y)


func _release(p: Vector2) -> void:
	match _stage:
		"diag":
			if _listening:
				_listen_stop()
		"screws":
			if _board_drag:
				_board_drag = false
				if _board_off.length() > 150.0:
					Sfx.play("box")
					_good(BOARD_BIG.get_center())
					_next_in(0.6)
				else:
					_board_off = Vector2.ZERO
		"rom":
			_release_rom(p)
		"mount":
			if _board_drag:
				_board_drag = false
				if (MOUNT_TRAY.get_center() + _board_off).distance_to(MOUNT_DRIVE.get_center()) < 120.0:
					_board_off = MOUNT_DRIVE.get_center() - MOUNT_TRAY.get_center()
					Sfx.play("screw")
					Sfx.vibrate(40)
					_good(MOUNT_DRIVE.get_center())
					_say("DR_MOUNTED", "good")
					_next_in(1.1)
				else:
					_board_off = Vector2.ZERO
		"prep":
			_release_prep(p)
		"lid":
			if _lid_drag:
				_lid_drag = false
				if _lid_off.length() > 180.0:
					Sfx.play("open")
					_good(PC_C)
					_next_in(0.6)
				else:
					_lid_off = Vector2.ZERO
		"comb":
			_release_comb(p)
		"heads":
			_release_heads(p)
		"unstick":
			_arm_drag = false
			_spinning = false
		"close":
			if _lid_drag:
				_lid_drag = false
				if _lid_back.distance_to(LID.get_center()) < 190.0:
					_lid_back = LID.get_center()
					Sfx.play("snap")
					_good(LID.get_center())
					_next_in(0.8)
				else:
					_lid_back = LID_THUMB
		"link":
			_release_link(p)
		"block":
			if _blk_drag:
				_blk_drag = false
				if _blk.distance_to(BLK_GAP) < 100.0:
					_blk = BLK_GAP
					_blk_on = true
					Sfx.play("snap")
					_good(BLK_GAP)
					_say("DR_BLOCKED", "good")
					_next_in(1.4)
				else:
					_blk = BLK_HOME
		"puzzle":
			_release_puzzle(p)


# ================================================================ frame

func _process(delta: float) -> void:
	if not _ready_done:
		return
	_t += delta
	_st += delta
	_update_xf()
	for c in _holder.get_children():
		if c.has_meta("vr"):
			_apply_pin(c)
	if _restore_t > 0.0:
		_restore_t -= delta
		if _restore_t <= 0.0 and _base_key != "":
			_say(_base_key, "", 0.0, _base_args)
	_flash = maxf(0.0, _flash - delta * 1.8)
	_shake = maxf(0.0, _shake - delta)
	_hot_cd = maxf(0.0, _hot_cd - delta)
	match _stage:
		"diag":
			_diag_tick(delta)
		"screws", "lid":
			_screw_tick(delta)
		"rom":
			_rom_tick(delta)
		"prep":
			_prep_tick(delta)
		"copy", "pass1":
			_copy_tick(delta)
		"pass2":
			_pass2_tick(delta)
		"link":
			if _link_done > 0.0:
				_link_done += delta
		"restore":
			if _restore_anim > 0.0:
				_restore_anim += delta
		"puzzle":
			_place_tiles()
	for f in _floats:
		f.t += delta
	_floats = _floats.filter(func(f): return f.t < 1.5)
	for s in _sparks:
		s.t += delta
		s.p += s.v * delta
		s.v.y += 420.0 * delta
	_sparks = _sparks.filter(func(s): return s.t < 0.8)
	if _busy > 0.0:
		_busy -= delta
		if _busy <= 0.0:
			_advance()
	_canvas.queue_redraw()
	_fx.queue_redraw()


func _diag_tick(delta: float) -> void:
	if _tool == "listen":
		if _listening:
			_listen_t += delta
			if _listen_t >= 3.2 and not _tools_done.has("listen"):
				_tool_finished("listen")
	elif _tool == "look":
		var near := ""
		for id in PARTS:
			if _lc.distance_to(_part_pos(id)) < 56.0 and not _look.has(id):
				near = id
		if near != _dwell_on:
			_dwell_on = near
			_dwell = 0.0
		elif near != "" and _down:
			_dwell += delta
			if _dwell >= 0.55:
				_look[near] = true
				_dwell = 0.0
				_dwell_on = ""
				var burnt := fault == "pcb" and near == _burnt
				Sfx.play("coin" if burnt else "pop")
				Sfx.vibrate(40 if burnt else 15)
				if _look.size() == PARTS.size():
					_tool_finished("look")
	elif _tool == "smart":
		if not _tools_done.has("smart") or _smart_t < 99.0:
			_smart_t += delta
			if _smart_t >= 2.6 and not _tools_done.has("smart"):
				_tool_finished("smart")


func _screw_tick(delta: float) -> void:
	for s in _screws:
		if not s.out and s.turn > 0.0:
			s.turn += delta / 0.4
			if s.turn >= 1.0:
				s.out = true
				Sfx.play("pop")
				if _stage == "screws" and _screws_left() == 0:
					_say("DR_S_LIFT", "good")
				if _stage == "lid" and _screws_left() == 0:
					_say("DR_S_SLIDE", "good")


func _rom_tick(delta: float) -> void:
	var heating := _heat and _rom_phase != "move"
	if heating:
		var rate := 100.0 if _temp < 200.0 else 45.0
		_temp = minf(320.0, _temp + rate * delta)
		if int(_st * 5.0) != int((_st - delta) * 5.0):
			Sfx.play_pitch("hiss", 0.9)
		if _temp > ROM_BURN and _hot_cd <= 0.0:
			_hot_cd = 1.6
			_temp = 235.0
			_mistake("DR_E_HOT", 16.0)
	else:
		_temp = maxf(25.0, _temp - delta * (30.0 if _temp > 180.0 else 60.0))


func _prep_tick(delta: float) -> void:
	if _filter and _dust > 0.0:
		var was := _dust
		_dust = maxf(0.0, _dust - delta * 1100.0)
		if int(was / 500.0) != int(_dust / 500.0):
			Sfx.play_pitch("hiss", 0.5)
		if _dust <= 0.0:
			_prep_check()


# ================================================================ drawing

func _sb(c: CanvasItem, r: Rect2, col: Color, rad := 14, border := Color(0, 0, 0, 0), bw := 0) -> void:
	var k := "%s/%d/%s/%d" % [col.to_html(), rad, border.to_html(), bw]
	var sb: StyleBoxFlat = _boxes.get(k)
	if sb == null:
		sb = UI.box(col, rad, 0, border, bw)
		_boxes[k] = sb
	c.draw_style_box(sb, r)


## Text with its baseline at p; align 0 left, 1 centre, 2 right; shrinks to fit `width`.
func _txt(c: CanvasItem, p: Vector2, text: String, sz: int, col: Color, align := 1, width := -1.0, font: Font = null) -> void:
	var f: Font = font if font != null else UI.font_bold
	var s := sz
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	while width > 0.0 and w > width and s > 11:
		s -= 1
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var x := p.x
	if align == 1:
		x -= w * 0.5
	elif align == 2:
		x -= w
	c.draw_string(f, Vector2(x, p.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)


func _pill(c: CanvasItem, center: Vector2, text: String, bg: Color, fg: Color, sz := 20, max_w := 600.0) -> void:
	var w := minf(max_w, UI.font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 28.0)
	_sb(c, Rect2(center - Vector2(w * 0.5, sz * 0.85), Vector2(w, sz * 1.7)), bg, int(sz * 0.85))
	_txt(c, center + Vector2(0, sz * 0.36), text, sz, fg, 1, w - 20.0)


func _ring(c: CanvasItem, p: Vector2, r: float, k: float, col: Color, w := 7.0) -> void:
	c.draw_arc(p, r, 0, TAU, 48, Color(0, 0, 0, 0.35), w)
	if k > 0.0:
		c.draw_arc(p, r, -PI / 2, -PI / 2 + TAU * clampf(k, 0.0, 1.0), 48, col, w)


func _pulse_ring(c: CanvasItem, p: Vector2, r: float) -> void:
	var k := 0.5 + 0.5 * sin(_t * 5.0)
	c.draw_arc(p, r + k * 8.0, 0, TAU, 40, Color(UI.GOLD, 0.95 - k * 0.45), 4.0)


func _arrow(c: CanvasItem, a: Vector2, b: Vector2, col: Color, w := 10.0) -> void:
	if a.distance_to(b) < 10.0:
		return
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	c.draw_line(a, b - d * w * 1.6, col, w)
	c.draw_colored_polygon(PackedVector2Array([b, b - d * w * 3.0 + n * w * 1.8, b - d * w * 3.0 - n * w * 1.8]), col)


func _screw(c: CanvasItem, p: Vector2, turn: float, r := 17.0) -> void:
	var lift := turn * 10.0
	c.draw_circle(p + Vector2(2, 3 + lift), r, Color(0, 0, 0, 0.35))
	var at := p - Vector2(0, lift)
	c.draw_circle(at, r, Color("d7dbe3"))
	c.draw_circle(at, r * 0.72, Color("a7aebd"))
	var a := turn * TAU * 2.0
	for k in 6:
		var an := a + k * TAU / 6.0
		c.draw_line(at, at + Vector2(cos(an), sin(an)) * r * 0.6, Color("4a5266"), 3.0)
	c.draw_circle(at, r * 0.22, Color("4a5266"))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("101826"))


func _draw_canvas() -> void:
	if not _ready_done:
		return
	var c := _canvas
	var sh := Vector2(sin(_t * 93.0), cos(_t * 71.0)) * _shake * 16.0
	c.draw_set_transform(_origin + sh, 0.0, Vector2(_sc, _sc))
	# anti-static mat
	_sb(c, Rect2(Vector2.ZERO, V), Color("17263d"), 28)
	for k in 17:
		c.draw_line(Vector2(k * 44 + 20, 6), Vector2(k * 44 + 20, V.y - 6), Color(1, 1, 1, 0.03), 1.0)
	for k in 20:
		c.draw_line(Vector2(6, k * 44 + 12), Vector2(V.x - 6, k * 44 + 12), Color(1, 1, 1, 0.03), 1.0)
	match _stage:
		"story":
			_draw_story(c)
		"diag":
			_draw_diag(c)
		"donor":
			_draw_donor(c)
		"screws":
			_draw_screws(c)
		"rom":
			_draw_rom(c)
		"mount":
			_draw_mount(c)
		"prep":
			_draw_prep(c)
		"lid":
			_draw_lid(c)
		"comb":
			_draw_comb_stage(c)
		"heads":
			_draw_heads_stage(c)
		"unstick":
			_draw_unstick(c)
		"close":
			_draw_close(c)
		"link":
			_draw_link(c)
		"order", "copy", "pass1", "pass2":
			_draw_map(c)
		"block":
			_draw_block(c)
		"scan":
			_draw_scan(c)
		"restore":
			_draw_restore(c)
		"puzzle":
			_draw_puzzle_frame(c)
		"give":
			_draw_give(c)
		"result":
			_draw_result(c)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fx() -> void:
	if not _ready_done:
		return
	var o := _fx
	if _flash > 0.0:
		var a := _area_rect()
		o.draw_rect(a, Color(1.0, 0.2, 0.25, _flash * 0.28))
	o.draw_set_transform(_origin, 0.0, Vector2(_sc, _sc))
	if _stage == "give":
		for i in _picked:
			var r := _thumb_rect(i)
			_sb(o, r.grow(5), Color(0, 0, 0, 0), 10, UI.GOLD, 6)
			o.draw_circle(r.position + Vector2(r.size.x - 20, 20), 19, UI.GOLD)
			_txt(o, r.position + Vector2(r.size.x - 20, 28), str(_picked.find(i) + 1), 22, UI.DARK)
	for s in _sparks:
		var al := 1.0 - float(s.t) / 0.8
		o.draw_circle(s.p, 5.0 * al + 1.0, Color(s.c, al))
	for f in _floats:
		var al2 := clampf(1.5 - float(f.t), 0.0, 1.0)
		var at: Vector2 = f.p + Vector2(0, -float(f.t) * 60.0)
		_txt(o, at + Vector2(2, 2), f.s, int(f.z), Color(0, 0, 0, al2 * 0.7), 1, 620.0, UI.font_title)
		_txt(o, at, f.s, int(f.z), Color(f.c, al2), 1, 620.0, UI.font_title)
	o.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- drive art

func _drive_front(c: CanvasItem, r: Rect2, buzz := 0.0) -> void:
	var off := Vector2(sin(_t * 80.0), cos(_t * 67.0)) * buzz * 4.0
	r.position += off
	_sb(c, r.grow(8), Color(0, 0, 0, 0.35), 30)
	_sb(c, r, Color("aab1be"), 26)
	_sb(c, r.grow(-8), Color("c7ccd6"), 20)
	var lab := Rect2(r.position + Vector2(r.size.x * 0.1, r.size.y * 0.08), Vector2(r.size.x * 0.8, r.size.y * 0.42))
	_sb(c, lab, Color("f4f6fa"), 10)
	_txt(c, Vector2(lab.get_center().x, lab.position.y + lab.size.y * 0.3), "HDD 3.5\"", int(r.size.x * 0.1), Color("2b3550"), 1, lab.size.x - 16, UI.font_title)
	_txt(c, Vector2(lab.get_center().x, lab.position.y + lab.size.y * 0.53), "2 TB · 7200 rpm", int(r.size.x * 0.065), Color("56607a"), 1, lab.size.x - 16)
	var x := lab.position.x + 14.0
	var k := 0
	while x < lab.end.x - 14.0:
		var w := 2.0 + float((k * 7) % 4)
		c.draw_rect(Rect2(x, lab.position.y + lab.size.y * 0.66, w, lab.size.y * 0.22), Color("23293a"))
		x += w + 2.0 + float((k * 3) % 3)
		k += 1
	var mid := Vector2(r.get_center().x, r.position.y + r.size.y * 0.72)
	c.draw_arc(mid, r.size.x * 0.25, 0, TAU, 48, Color(1, 1, 1, 0.5), 3.0)
	c.draw_arc(mid, r.size.x * 0.25 - 4, 0, TAU, 48, Color(0, 0, 0, 0.15), 3.0)
	c.draw_circle(mid, r.size.x * 0.07, Color("9aa2b1"))
	c.draw_circle(mid, r.size.x * 0.03, Color("c7ccd6"))
	for q in [Vector2(0.08, 0.05), Vector2(0.92, 0.05), Vector2(0.08, 0.58), Vector2(0.92, 0.58), Vector2(0.08, 0.94), Vector2(0.92, 0.94)]:
		var sp: Vector2 = r.position + q * r.size
		c.draw_circle(sp, r.size.x * 0.028, Color("78808f"))
		c.draw_circle(sp, r.size.x * 0.014, Color("3f4656"))


func _pcb_art(c: CanvasItem, r: Rect2, burnt := "", code := "", rom_on := true, lit := false) -> void:
	_sb(c, r.grow(5), Color(0, 0, 0, 0.35), 18)
	_sb(c, r, Color("14523a"), 16)
	_sb(c, r.grow(-6), Color("1c6b4a"), 12)
	var g := RandomNumberGenerator.new()
	g.seed = 5
	for k in 22:
		var a := r.position + Vector2(g.randf_range(0.08, 0.92), g.randf_range(0.08, 0.92)) * r.size
		var mid := a + Vector2(g.randf_range(-60, 60), 0)
		var b := mid + Vector2(g.randf_range(-20, 20), g.randf_range(-60, 60))
		mid = mid.clamp(r.position + Vector2(14, 14), r.end - Vector2(14, 14))
		b = b.clamp(r.position + Vector2(14, 14), r.end - Vector2(14, 14))
		c.draw_line(a, mid, Color("2f8c63"), 2.0)
		c.draw_line(mid, b, Color("2f8c63"), 2.0)
		c.draw_circle(b, 3.0, Color("c9a54a"))
	for k in 26:
		var sp := r.position + Vector2(g.randf_range(0.08, 0.92), g.randf_range(0.08, 0.92)) * r.size
		c.draw_rect(Rect2(sp, Vector2(9, 5)), Color("c2b59a"))
		c.draw_rect(Rect2(sp + Vector2(2.5, 0), Vector2(4, 5)), Color("8a6a4a"))
	for q in [Vector2(0.07, 0.05), Vector2(0.93, 0.05), Vector2(0.07, 0.95), Vector2(0.93, 0.95)]:
		c.draw_circle(r.position + q * r.size, r.size.x * 0.032, Color("c9a54a"))
		c.draw_circle(r.position + q * r.size, r.size.x * 0.016, Color("14523a"))
	# main controller
	var mcu := Rect2(r.position + Vector2(0.3, 0.3) * r.size, Vector2(0.24, 0.18) * r.size)
	_chip_art(c, mcu, "MCU 88i", 2, false)
	_chip_art(c, Rect2(r.position + Vector2(0.17, 0.65) * r.size, Vector2(0.2, 0.15) * r.size), "DRV 8", 3, burnt == "driver")
	_chip_art(c, Rect2(r.position + Vector2(0.73, 0.12) * r.size, Vector2(0.12, 0.08) * r.size), "TVS", 0, burnt == "tvs")
	if rom_on:
		_chip_art(c, Rect2(r.position + Vector2(0.67, 0.5) * r.size, Vector2(0.14, 0.1) * r.size), "ROM", 1, false)
	# contacts to the head preamp and the motor
	for k in 9:
		c.draw_rect(Rect2(r.position + Vector2(0.56, 0.76) * r.size + Vector2(k * r.size.x * 0.032, 0), Vector2(r.size.x * 0.02, r.size.y * 0.06)), Color("e0b64f"))
	# SATA connector
	var sata := Rect2(r.position.x + r.size.x * 0.2, r.end.y - r.size.y * 0.045, r.size.x * 0.6, r.size.y * 0.07)
	c.draw_rect(sata, Color("1a1c22"))
	for k in 18:
		c.draw_rect(Rect2(sata.position.x + 8 + k * (sata.size.x - 16) / 18.0, sata.position.y + 6, (sata.size.x - 16) / 34.0, sata.size.y - 10), Color("e0b64f"))
	if code != "":
		_txt(c, r.position + Vector2(r.size.x * 0.5, r.size.y * 0.24), code, int(r.size.x * 0.07), Color(1, 1, 1, 0.92), 1, r.size.x * 0.7)
	if lit:
		c.draw_arc(r.position + Vector2(r.size.x * 0.92, r.size.y * 0.3), 7, 0, TAU, 16, Color("5affa0"), 4.0)


func _chip_art(c: CanvasItem, r: Rect2, mark: String, legs: int, burnt: bool) -> void:
	var n := 0 if legs == 0 else (4 if legs == 1 else (8 if legs == 2 else 5))
	for k in n:
		var y := r.position.y + (k + 0.5) * r.size.y / n - 2.0
		c.draw_rect(Rect2(r.position.x - 9, y, 11, 4), Color("cfd3da"))
		c.draw_rect(Rect2(r.end.x - 2, y, 11, 4), Color("cfd3da"))
	_sb(c, r, Color("17191f"), 5)
	c.draw_circle(r.position + Vector2(9, 9), 3.0, Color(1, 1, 1, 0.55))
	if mark != "":
		_txt(c, r.get_center() + Vector2(0, 5), mark, int(minf(r.size.y * 0.36, 18.0)), Color(1, 1, 1, 0.65), 1, r.size.x - 8)
	if burnt:
		var mid := r.get_center()
		c.draw_circle(mid, r.size.x * 0.42, Color(0.28, 0.14, 0.05, 0.75))
		c.draw_circle(mid, r.size.x * 0.27, Color(0.07, 0.04, 0.02, 0.95))
		c.draw_circle(mid + Vector2(-r.size.x * 0.06, -r.size.y * 0.08), r.size.x * 0.08, Color(0.9, 0.45, 0.1, 0.9))
		for k in 7:
			var a := k * TAU / 7.0 + 0.4
			c.draw_line(mid, mid + Vector2(cos(a), sin(a)) * r.size.x * (0.5 + (k % 3) * 0.08), Color(0.1, 0.05, 0.02, 0.9), 2.5)


# ---------------------------------------------------------------- stage drawings

func _draw_story(c: CanvasItem) -> void:
	_drive_front(c, Rect2(230, 604, 240, 238))
	_pill(c, Vector2(350, 590), tr("DR_PATIENT"), Color("ef4a52"), Color.WHITE, 19)


func _draw_diag(c: CanvasItem) -> void:
	if _tool == "listen":
		var buzz := 0.0
		var amp := 0.0
		if _listening:
			var env: PackedFloat32Array = _sound.env
			amp = env[int(fmod(_listen_t, float(_sound.dur)) * 100.0) % env.size()]
			buzz = clampf(amp * 2.2 if fault != "pcb" else 0.0, 0.0, 1.0)
		_drive_front(c, DRIVE_DIAG, buzz)
		var mid := DRIVE_DIAG.get_center()
		if not _tools_done.has("listen"):
			_ring(c, mid + Vector2(0, 80), 78, _listen_t / 3.2, UI.GOLD, 10)
			if not _listening:
				_pulse_ring(c, mid + Vector2(0, 80), 84)
		_sb(c, Rect2(mid + Vector2(-96, 52), Vector2(192, 56)), Color(0.06, 0.08, 0.14, 0.82), 20)
		_txt(c, mid + Vector2(0, 88), tr("DR_HOLD"), 22, Color.WHITE, 1, 176)
		_draw_wave(c, Rect2(20, 462, 660, 176))
	elif _tool == "look":
		_pcb_art(c, PCB_DIAG, _burnt if fault == "pcb" else "", "")
		for id in PARTS:
			var p := _part_pos(id)
			if not _look.has(id):
				_pulse_ring(c, p, 40)
			else:
				var bad: bool = fault == "pcb" and id == _burnt
				c.draw_circle(p + Vector2(34, -34), 17, UI.DANGER if bad else UI.GREEN)
				_txt(c, p + Vector2(34, -26), "!" if bad else "✓", 24, Color.WHITE)
		# what each part said
		for i in PARTS.size():
			var id2: String = PARTS[i]
			var r := Rect2(20 + i * 222, 486, 216, 120)
			var seen := _look.has(id2)
			var bad2 := seen and fault == "pcb" and id2 == _burnt
			_sb(c, r, Color("fff0f0") if bad2 else (Color("eefff2") if seen else Color(1, 1, 1, 0.08)), 16)
			_txt(c, r.position + Vector2(r.size.x * 0.5, 36), tr("DR_P_" + id2.to_upper()), 19, Color("1d2742") if seen else Color(1, 1, 1, 0.75), 1, r.size.x - 14)
			_txt(c, r.position + Vector2(r.size.x * 0.5, 88), tr("DR_BURNT" if bad2 else "DR_WHOLE") if seen else "?", 30 if not seen else 25, UI.DANGER if bad2 else (UI.GREEN.darkened(0.2) if seen else Color(1, 1, 1, 0.5)), 1, r.size.x - 14, UI.font_title)
		_draw_loupe(c)
	else:
		_draw_smart(c)
	_draw_clues(c)


func _draw_wave(c: CanvasItem, r: Rect2) -> void:
	_sb(c, r, Color("0a111d"), 18, Color("2d4a73"), 2)
	var mid := r.position.y + r.size.y * 0.56
	c.draw_line(Vector2(r.position.x + 10, mid), Vector2(r.end.x - 10, mid), Color(1, 1, 1, 0.12), 1.0)
	var env: PackedFloat32Array = _sound.env
	var dur: float = _sound.dur
	var window := 2.4
	var bars := int((r.size.x - 20) / 5.0)
	for i in bars:
		var k := float(i) / (bars - 1)
		var tt := _listen_t - window * (1.0 - k)
		if tt < 0.0:
			continue
		var a: float = env[int(fmod(tt, dur) * 100.0) % env.size()]
		var h := clampf(a * 120.0 * 0.9, 1.5, r.size.y * 0.42)
		var x := r.position.x + 10 + i * 5.0
		var col := Color("4fd1ff")
		if a > 0.45:
			col = Color("ff8a5c")
		c.draw_line(Vector2(x, mid - h), Vector2(x, mid + h * (0.8 + 0.2 * sin(tt * 90.0))), col, 3.0)
	# captions that describe the sound, so the clue works with the sound off
	var marks: Array = _sound.marks
	var loop := int(_listen_t / dur)
	for l in range(maxi(0, loop - 1), loop + 1):
		for m in marks:
			var at: float = l * dur + float(m[0])
			var age := _listen_t - at
			if age >= 0.0 and age < window * 0.9 and _listen_t > 0.0:
				var x2 := r.end.x - 10 - (age / window) * (r.size.x - 20)
				_txt(c, Vector2(clampf(x2, r.position.x + 60, r.end.x - 60), r.position.y + 30), tr(m[1]), 21, Color("ffd23f", clampf(1.4 - age, 0.0, 1.0)), 1, 160.0, UI.font_title)
	if _listen_t == 0.0:
		_txt(c, r.get_center() + Vector2(0, 8), tr("DR_WAVE_EMPTY"), 19, Color(1, 1, 1, 0.45), 1, r.size.x - 30)


func _draw_loupe(c: CanvasItem) -> void:
	var rad := 92.0
	var p := _lc
	var near := ""
	for id in PARTS:
		if p.distance_to(_part_pos(id)) < 56.0:
			near = id
	c.draw_circle(p, rad + 9, Color(0.07, 0.08, 0.1))
	c.draw_circle(p, rad, Color("0f2e22"))
	if near != "":
		var bad := fault == "pcb" and near == _burnt
		var sz := Vector2(116, 74) if near != "tvs" else Vector2(96, 60)
		_chip_art(c, Rect2(p - sz * 0.5, sz), {"driver": "DRV 8", "tvs": "TVS", "rom": "ROM"}[near], {"driver": 3, "tvs": 0, "rom": 1}[near], bad)
		if near == "tvs":
			c.draw_rect(Rect2(p.x - 62, p.y - 14, 16, 28), Color("cfd3da"))
			c.draw_rect(Rect2(p.x + 46, p.y - 14, 16, 28), Color("cfd3da"))
		_ring(c, p, rad - 8, _dwell / 0.55 if _dwell_on == near else (1.0 if _look.has(near) else 0.0), UI.GOLD, 6)
	else:
		for k in 5:
			c.draw_line(p + Vector2(-rad * 0.7, -50 + k * 25), p + Vector2(rad * 0.7, -40 + k * 25), Color("2f8c63"), 3.0)
	c.draw_arc(p, rad + 4, 0, TAU, 48, Color("c9ced8"), 5.0)
	c.draw_arc(p, rad - 14, 3.5, 4.4, 12, Color(1, 1, 1, 0.25), 6.0)
	c.draw_line(p + Vector2(rad * 0.7, rad * 0.7), p + Vector2(rad * 1.15, rad * 1.15), Color("2b3040"), 20.0)


func _draw_smart(c: CanvasItem) -> void:
	var r := Rect2(20, 14, 660, 620)
	_sb(c, r, Color("070d17"), 18, Color("2d4a73"), 2)
	_sb(c, Rect2(r.position, Vector2(r.size.x, 52)), Color("12233d"), 18)
	_txt(c, r.position + Vector2(22, 34), "smartctl  /dev/sdb", 20, Color("9fd2ff"), 0, 380.0)
	var lines: Array = []   # [label, value, kind 0 neutral 1 good 2 bad]
	match fault:
		"pcb":
			lines = [["DR_A_STATE", "DR_V_NODEV", 2], ["DR_A_MODEL", "—", 2], ["DR_A_SPIN", "DR_V_NOSPIN", 2], ["DR_A_REALLOC", "—", 0], ["DR_A_TEMP", "—", 0]]
		"heads":
			lines = [["DR_A_STATE", "DR_V_FOUND", 1], ["DR_A_MODEL", "HT-2000 2 TB", 0], ["DR_A_SPIN", "DR_V_SPINS", 1], ["DR_A_FIRM", "DR_V_SA", 2], ["DR_A_REALLOC", "—", 2], ["DR_A_PENDING", "—", 2]]
		"stick":
			lines = [["DR_A_STATE", "DR_V_NOTREADY", 2], ["DR_A_MODEL", "HT-2000 2 TB", 0], ["DR_A_SPIN", "DR_V_NOSPIN", 2], ["DR_A_REALLOC", "—", 0], ["DR_A_TEMP", "22 °C", 0]]
		"bad":
			lines = [["DR_A_STATE", "DR_V_FOUND", 1], ["DR_A_MODEL", "HT-2000 2 TB", 0], ["DR_A_REALLOC", "1204", 2], ["DR_A_PENDING", "386", 2], ["DR_A_UNC", "97", 2], ["DR_A_HOURS", "31 560", 0], ["DR_A_TEMP", "41 °C", 0]]
		"deleted":
			lines = [["DR_A_STATE", "DR_V_FOUND", 1], ["DR_A_MODEL", "HT-2000 2 TB", 0], ["DR_A_REALLOC", "0", 1], ["DR_A_PENDING", "0", 1], ["DR_A_UNC", "0", 1], ["DR_A_HOURS", "4 210", 0], ["DR_A_LOG", "DR_V_DELETED", 2]]
	var shown := int(_smart_t / 0.3) + 1
	var y := r.position.y + 90.0
	for i in mini(shown, lines.size()):
		var line: Array = lines[i]
		var col := Color("d6e4ff")
		if line[2] == 1:
			col = Color("5affa0")
		elif line[2] == 2:
			col = Color("ff6b73")
		_txt(c, Vector2(r.position.x + 22, y), tr(line[0]), 21, Color(1, 1, 1, 0.65), 0, 330.0)
		var val: String = line[1]
		if val.begins_with("DR_"):
			val = tr(val).format({"n": "2 418"})
		_txt(c, Vector2(r.end.x - 22, y), val, 22, col, 2, 280.0, UI.font_bold)
		c.draw_line(Vector2(r.position.x + 18, y + 18), Vector2(r.end.x - 18, y + 18), Color(1, 1, 1, 0.07), 1.0)
		y += 66.0
	if shown <= lines.size() and int(_t * 3.0) % 2 == 0:
		c.draw_rect(Rect2(r.position.x + 22, y - 18, 14, 22), Color("5affa0"))


func _draw_clues(c: CanvasItem) -> void:
	var order := ["listen", "look", "smart"]
	var y := 656.0
	for i in 3:
		var id: String = order[i]
		var r := Rect2(20, y + i * 66, 660, 58)
		if _tools_done.has(id):
			var bad := _clue_bad(id)
			_sb(c, r, Color("fff0f0") if bad else Color("eefff2"), 16)
			c.draw_circle(r.position + Vector2(32, 29), 17, UI.DANGER if bad else UI.GREEN)
			_txt(c, r.position + Vector2(32, 38), "!" if bad else "✓", 24, Color.WHITE)
			_txt(c, r.position + Vector2(62, 37), tr(_clue_key(id)), 22, Color("1d2742"), 0, 580.0)
		else:
			_sb(c, r, Color(1, 1, 1, 0.06), 16)
			_txt(c, r.position + Vector2(32, 37), "?", 24, Color(1, 1, 1, 0.4))
			_txt(c, r.position + Vector2(62, 37), tr({"listen": "DR_LISTEN", "look": "DR_LOOK", "smart": "DR_SMART"}[id]), 21, Color(1, 1, 1, 0.45), 0, 580.0)


func _draw_donor(c: CanvasItem) -> void:
	_pill(c, Vector2(350, 14), tr("DR_PATIENT"), UI.DANGER, Color.WHITE, 20)
	if fault == "heads":
		_drive_front(c, Rect2(PATIENT_R.position.x + 40, 50, 200, 250))
		_sb(c, Rect2(120, 310, 460, 56), Color("fff3d6"), 14)
		_txt(c, Vector2(350, 348), _code, 26, Color("1d2742"), 1, 440.0, UI.font_title)
	else:
		_pcb_art(c, Rect2(230, 40, 240, 320), _burnt, "")
		_sb(c, Rect2(160, 368, 380, 30), Color("fff3d6"), 10)
		_txt(c, Vector2(350, 391), "%s" % _code_rev(), 24, Color("1d2742"), 1, 360.0, UI.font_title)
	for k in _donors.size():
		var d: Dictionary = _donors[k]
		var r := _donor_rect(k)
		r.position.y += 6
		var chosen: bool = d.get("chosen", false)
		var tried: bool = d.get("tried", false)
		_sb(c, r, Color("2a3b5a") if not tried else (Color("254d38") if chosen else Color("52262c")), 20, UI.GOLD if chosen else Color(1, 1, 1, 0.25), 4 if chosen else 2)
		_txt(c, r.position + Vector2(r.size.x * 0.5, 34), tr("DR_DONOR"), 20, Color(1, 1, 1, 0.8), 1, r.size.x - 16)
		if fault == "heads":
			_drive_front(c, Rect2(r.position + Vector2(48, 52), Vector2(120, 176)))
			_txt(c, r.position + Vector2(r.size.x * 0.5, 264), d.t, 25, Color.WHITE, 1, r.size.x - 16, UI.font_title)
			_txt(c, r.position + Vector2(r.size.x * 0.5, 300), d.s, 21, Color("9fd2ff"), 1, r.size.x - 16)
			_txt(c, r.position + Vector2(r.size.x * 0.5, 336), d.d, 23, Color("ffd23f"), 1, r.size.x - 16, UI.font_title)
		else:
			_pcb_art(c, Rect2(r.position + Vector2(33, 54), Vector2(150, 200)), "", "")
			_txt(c, r.position + Vector2(r.size.x * 0.5, 300), d.t, 27, Color.WHITE, 1, r.size.x - 16, UI.font_title)
			_txt(c, r.position + Vector2(r.size.x * 0.5, 340), d.s, 24, Color("ffd23f"), 1, r.size.x - 16, UI.font_title)
		if not tried:
			_pulse_ring(c, r.position + Vector2(r.size.x * 0.5, r.size.y - 34), 20)


func _code_rev() -> String:
	for d in _donors:
		if d.ok:
			return "%s · %s" % [d.t, d.s]
	return _code


func _draw_screws(c: CanvasItem) -> void:
	var r := BOARD_BIG
	# the drive underside below the board
	_sb(c, r.grow(26), Color("8b93a3"), 28)
	_sb(c, r.grow(12), Color("aab1be"), 22)
	c.draw_circle(r.position + Vector2(r.size.x * 0.5, r.size.y * 0.55), 108, Color("99a1b0"))
	c.draw_arc(r.position + Vector2(r.size.x * 0.5, r.size.y * 0.55), 86, 0, TAU, 48, Color("7b8393"), 4.0)
	var br := Rect2(r.position + _board_off, r.size)
	_pcb_art(c, br, _burnt, "")
	for s in _screws:
		if not s.out:
			_screw(c, s.p + _board_off, s.turn)
			if s.turn == 0.0:
				_pulse_ring(c, s.p, 26)
		else:
			c.draw_circle(s.p + _board_off, 9, Color(0, 0, 0, 0.5))
	# the screws pile up in a tray
	_sb(c, Rect2(40, 752, 620, 80), Color(1, 1, 1, 0.09), 20)
	var idx := 0
	for s in _screws:
		if s.out:
			_screw(c, Vector2(90 + idx * 52, 792), 0.0, 15)
			idx += 1
	_txt(c, Vector2(640, 801), "%d / %d" % [idx, _screws.size()], 26, Color.WHITE, 2, -1.0, UI.font_title)
	if _screws_left() == 0 and not _board_drag and _busy <= 0.0:
		var yy := 340.0 + sin(_t * 5.0) * 10.0
		_arrow(c, Vector2(350, yy + 90), Vector2(350, yy - 60), UI.GOLD, 14)


func _rom_chip_art(c: CanvasItem, p: Vector2, rot: int, scale_ := 1.0, hot := 0.0) -> void:
	var horiz := rot % 2 == 0
	var sz := (Vector2(78, 62) if horiz else Vector2(62, 78)) * scale_
	var r := Rect2(p - sz * 0.5, sz)
	for k in 4:
		if horiz:
			var y := r.position.y + (k + 0.5) * sz.y / 4.0 - 3.0
			c.draw_rect(Rect2(r.position.x - 12, y, 13, 6), Color("d9dde4"))
			c.draw_rect(Rect2(r.end.x - 1, y, 13, 6), Color("d9dde4"))
		else:
			var x := r.position.x + (k + 0.5) * sz.x / 4.0 - 3.0
			c.draw_rect(Rect2(x, r.position.y - 12, 6, 13), Color("d9dde4"))
			c.draw_rect(Rect2(x, r.end.y - 1, 6, 13), Color("d9dde4"))
	_sb(c, r, Color("17191f").lerp(Color("7a3a18"), hot), 6)
	_txt(c, p + Vector2(0, 6), "25Q", int(18 * scale_), Color(1, 1, 1, 0.7))
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	c.draw_circle(p + corners[rot % 4] * (sz * 0.5 - Vector2(12, 12) * scale_), 6.5 * scale_, Color.WHITE)


func _draw_rom(c: CanvasItem) -> void:
	_pill(c, Vector2(ROM_P.get_center().x, 16), tr("DR_PATIENT"), UI.DANGER, Color.WHITE, 19, 320)
	_pill(c, Vector2(ROM_D.get_center().x, 16), tr("DR_DONOR"), UI.GREEN, Color.WHITE, 19, 320)
	_pcb_art(c, ROM_P, _burnt, "", false)
	_pcb_art(c, ROM_D, "", "", false)
	# footprints: eight pads and a key dot
	for center in [_rom_home(), _rom_foot()]:
		c.draw_rect(Rect2(center - Vector2(52, 40), Vector2(104, 80)), Color(1, 1, 1, 0.55), false, 2.0)
		for k in 4:
			var y: float = center.y - 30 + k * 20.0
			c.draw_rect(Rect2(center.x - 54, y - 4, 20, 9), Color("e0b64f"))
			c.draw_rect(Rect2(center.x + 34, y - 4, 20, 9), Color("e0b64f"))
		c.draw_circle(center + Vector2(-64, -46), 8.0, Color.WHITE)
	var glow := clampf((_temp - 150.0) / 100.0, 0.0, 1.0)
	if _rom_phase == "off":
		if glow > 0.0:
			c.draw_circle(_rom_home(), 62, Color(1.0, 0.5, 0.2, glow * 0.4))
		_rom_chip_art(c, _chip, _chip_rot, 1.0, glow * 0.5)
		if not _heat:
			_pulse_ring(c, _rom_home(), 58)
	elif _rom_phase == "move":
		c.draw_circle(_rom_home(), 6, Color(1, 1, 1, 0.3))
		_pulse_ring(c, _rom_foot(), 58)
		# tweezers
		c.draw_line(_chip + Vector2(-22, 0), _chip + Vector2(70, -130), Color("c9ced8"), 8.0)
		c.draw_line(_chip + Vector2(22, 0), _chip + Vector2(90, -116), Color("c9ced8"), 8.0)
		_rom_chip_art(c, _chip, _chip_rot, 1.12)
	else:
		if glow > 0.0:
			c.draw_circle(_rom_foot(), 62, Color(1.0, 0.5, 0.2, glow * 0.45))
		_rom_chip_art(c, _rom_foot(), 0, 1.0, glow * 0.4)
		if not _heat:
			_pulse_ring(c, _rom_foot(), 58)
	if _temp >= ROM_MELT and _rom_phase != "move":
		var at := _rom_home() if _rom_phase == "off" else _rom_foot()
		for k in 6:
			var a := k * TAU / 6.0 + _t
			c.draw_circle(at + Vector2(cos(a) * 50, sin(a) * 40), 5.0, Color(0.93, 0.95, 1.0, 0.9))
	if _heat:
		_nozzle(c, _pos)
	_temp_gauge(c)


func _nozzle(c: CanvasItem, p: Vector2) -> void:
	var tip := p + Vector2(34, -74)
	for k in 4:
		var ph := fmod(_t * 3.0 + k * 0.25, 1.0)
		var at := tip.lerp(p, ph)
		c.draw_arc(at, 8 + ph * 26, 0.9, 2.9, 10, Color(1.0, 0.65, 0.3, 0.7 * (1.0 - ph)), 4.0)
	c.draw_colored_polygon(PackedVector2Array([tip + Vector2(-14, 4), tip + Vector2(8, -18), tip + Vector2(46, -56), tip + Vector2(20, -74)]), Color("b9bec9"))
	c.draw_line(tip + Vector2(34, -64), tip + Vector2(130, -160), Color("22252e"), 46.0)
	c.draw_line(tip + Vector2(52, -84), tip + Vector2(130, -160), Color("34394a"), 38.0)


func _temp_gauge(c: CanvasItem) -> void:
	var g := GAUGE
	_sb(c, g.grow(8), Color(0, 0, 0, 0.45), 18)
	var x_of := func(t: float) -> float: return g.position.x + g.size.x * clampf((t - 25.0) / 295.0, 0.0, 1.0)
	var a: float = x_of.call(ROM_MELT)
	var b: float = x_of.call(ROM_GOOD)
	var d: float = x_of.call(ROM_BURN)
	c.draw_rect(Rect2(a, g.position.y, b - a, g.size.y), Color(UI.GREEN, 0.75))
	c.draw_rect(Rect2(b, g.position.y, d - b, g.size.y), Color(UI.WARN, 0.7))
	c.draw_rect(Rect2(d, g.position.y, g.end.x - d, g.size.y), Color(UI.DANGER, 0.75))
	var fx: float = x_of.call(_temp)
	c.draw_rect(Rect2(g.position.x, g.position.y + 10, fx - g.position.x, g.size.y - 20), Color(1.0, 0.6, 0.25))
	c.draw_line(Vector2(fx, g.position.y - 8), Vector2(fx, g.end.y + 8), Color.WHITE, 5.0)
	_txt(c, Vector2(350, g.position.y - 22), "%d °C" % int(_temp), 34, Color.WHITE, 1, -1.0, UI.font_title)
	_txt(c, Vector2((a + b) * 0.5, g.end.y + 34), tr("DR_MELT"), 18, Color("7dffa6"), 1, 180.0)
	_txt(c, Vector2(g.end.x - 6, g.end.y + 34), tr("DR_BURNZONE"), 18, Color("ff8b90"), 2, 140.0)


func _draw_mount(c: CanvasItem) -> void:
	var r := MOUNT_DRIVE
	_sb(c, r.grow(8), Color(0, 0, 0, 0.35), 30)
	_sb(c, r, Color("9aa2b1"), 26)
	_sb(c, r.grow(-14), Color("aab1be"), 20)
	c.draw_circle(r.position + Vector2(r.size.x * 0.5, r.size.y * 0.55), 96, Color("99a1b0"))
	for k in 9:
		c.draw_rect(Rect2(r.position + Vector2(230 + k * 12, 408), Vector2(8, 28)), Color("e0b64f"))
	var br := Rect2(MOUNT_TRAY.position + _board_off, MOUNT_TRAY.size)
	if _board_off == Vector2.ZERO:
		_sb(c, MOUNT_TRAY.grow(12), Color(1, 1, 1, 0.08), 20)
	if _board_off == MOUNT_DRIVE.get_center() - MOUNT_TRAY.get_center():
		br = Rect2(MOUNT_DRIVE.position + Vector2(24, 26), MOUNT_DRIVE.size - Vector2(48, 52))
		_pcb_art(c, br, "", "", true, true)
		for q in [Vector2(0.09, 0.07), Vector2(0.91, 0.07), Vector2(0.91, 0.5), Vector2(0.09, 0.93), Vector2(0.91, 0.93)]:
			_screw(c, br.position + q * br.size, 0.0, 14)
	else:
		_pcb_art(c, br, "", "", true)
		if not _board_drag:
			_pulse_ring(c, br.get_center(), 30)
			var yy := sin(_t * 4.0) * 10.0
			_arrow(c, Vector2(620, 700 + yy), Vector2(620, 520 + yy), UI.GOLD, 12)
			_sb(c, Rect2(MOUNT_DRIVE.grow(-20)), Color(0, 0, 0, 0), 24, Color(UI.GOLD, 0.5 + 0.3 * sin(_t * 5.0)), 4)


func _hand(c: CanvasItem, p: Vector2, gloved: bool, mirrored: bool, dashed := false) -> void:
	var col := Color("4a8fe0") if gloved else Color("d8a07a")
	var s := -1.0 if mirrored else 1.0
	if dashed:
		col = Color(1, 1, 1, 0.16)
	_sb(c, Rect2(p + Vector2(-48, -20), Vector2(96, 92)), col, 36)
	for k in 4:
		var x := -40.0 + k * 27.0
		var h: float = [64.0, 84.0, 88.0, 72.0][k if s > 0.0 else 3 - k]
		_sb(c, Rect2(p + Vector2(x - 11, -h), Vector2(22, h + 6)), col, 11)
	c.draw_line(p + Vector2(46 * s, 34), p + Vector2(76 * s, -10), col, 27.0)
	c.draw_circle(p + Vector2(76 * s, -10), 13.5, col)
	_sb(c, Rect2(p + Vector2(-38, 56), Vector2(76, 40)), col.darkened(0.12) if not dashed else col, 8)


func _draw_prep(c: CanvasItem) -> void:
	# the clean box: frame, glass glare, filter unit
	_sb(c, Rect2(8, 8, 684, 844), Color("20344f"), 26, Color("7d93b5"), 6)
	_sb(c, Rect2(24, 24, 330, 120), Color("0a111d"), 16, Color("2d4a73"), 2)
	_txt(c, Vector2(189, 62), tr("DR_DUST"), 20, Color(1, 1, 1, 0.7), 1, 300)
	_txt(c, Vector2(189, 120), "%d" % int(_dust) if _dust > 0.0 else tr("DR_CLEAN"), 44, Color("5affa0") if _dust <= 0.0 else Color("ffd23f"), 1, 300, UI.font_title)
	_sb(c, Rect2(372, 24, 304, 120), Color("2a3d5e"), 16)
	var fan := Vector2(444, 84)
	c.draw_circle(fan, 46, Color("1a2740"))
	var a0 := _t * (14.0 if _filter else 0.0)
	for k in 4:
		var an := a0 + k * TAU / 4.0
		c.draw_colored_polygon(PackedVector2Array([fan, fan + Vector2(cos(an), sin(an)) * 42, fan + Vector2(cos(an + 0.6), sin(an + 0.6)) * 36]), Color("9fb4d8"))
	c.draw_circle(fan, 10, Color("e8edf7"))
	_txt(c, Vector2(530, 60), "HEPA", 20, Color(1, 1, 1, 0.75), 1, 90)
	c.draw_circle(SWITCH, 40, Color("22b45e") if _filter else Color("d0d6e2"))
	c.draw_arc(SWITCH, 20, -PI / 2 + 0.6, 3.0 * PI / 2 - 0.6, 24, Color.WHITE if _filter else Color("2b3550"), 6.0)
	c.draw_line(SWITCH + Vector2(0, -26), SWITCH + Vector2(0, -6), Color.WHITE if _filter else Color("2b3550"), 6.0)
	if not _filter:
		_pulse_ring(c, SWITCH, 48)
	# dust motes drifting until the filter has cleared them
	var motes := int(_dust / 3520.0 * 60.0)
	for k in motes:
		var x := fmod(k * 137.0 + _t * (9.0 + k % 5), 660.0) + 20.0
		var y := fmod(k * 79.0 + _t * (5.0 + k % 7), 690.0) + 150.0
		c.draw_circle(Vector2(x, y), 2.0 + (k % 3), Color(0.95, 0.87, 0.7, 0.55))
	_drive_front(c, BOX_DRIVE)
	if _gloves[0] and _gloves[1] and _dust <= 0.0:
		_pulse_ring(c, BOX_DRIVE.get_center(), 90)
	for k in 2:
		if not _gloves[k]:
			_hand(c, HANDS[k], false, k == 1)
			_sb(c, Rect2(HANDS[k] + Vector2(-72, -112), Vector2(144, 214)), Color(0, 0, 0, 0), 30, Color(1, 1, 1, 0.3), 2)
	for k in 2:
		var gp: Vector2 = _glove_pos[k]
		var on: bool = gp == HANDS[0] or gp == HANDS[1]
		var mirrored := (gp == HANDS[1]) if on else k == 1
		_hand(c, gp, true, mirrored)
		if not on and _glove_drag != k:
			_pulse_ring(c, gp + Vector2(0, -6), 66)
	_txt(c, Vector2(350, 846), tr("DR_GLOVES"), 19, Color(1, 1, 1, 0.6), 1, 200)
	# gloved hands through the box walls
	for side in [0, 1]:
		var cx := 26.0 if side == 0 else 674.0
		c.draw_arc(Vector2(cx, 500), 56, 0, TAU, 32, Color("10182a"), 26.0)


func _lid_art(c: CanvasItem, r: Rect2) -> void:
	_sb(c, r.grow(6), Color(0, 0, 0, 0.35), 34)
	_sb(c, r, Color("b3bac8"), 30)
	_sb(c, r.grow(-12), Color("c6ccd8"), 24)
	var mid := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.42)
	c.draw_arc(mid, r.size.x * 0.34, 0, TAU, 64, Color(1, 1, 1, 0.5), 5.0)
	c.draw_arc(mid, r.size.x * 0.34 - 8, 0, TAU, 64, Color(0, 0, 0, 0.14), 4.0)
	c.draw_circle(mid, r.size.x * 0.06, Color("8d95a5"))
	_sb(c, Rect2(r.position + Vector2(r.size.x * 0.18, r.size.y * 0.68), Vector2(r.size.x * 0.64, r.size.y * 0.16)), Color("f4f6fa"), 8)
	_txt(c, r.position + Vector2(r.size.x * 0.5, r.size.y * 0.78), "HDD 2 TB", int(r.size.x * 0.07), Color("2b3550"), 1, r.size.x * 0.6, UI.font_title)


func _open_drive(c: CanvasItem, plat: float, arm: float, stack_off := Vector2.ZERO, show_stack := true) -> void:
	var r := DRIVE
	_sb(c, r.grow(8), Color(0, 0, 0, 0.35), 40)
	_sb(c, r, Color("8d95a5"), 36)
	_sb(c, r.grow(-16), Color("5f6779"), 28)
	# platter
	c.draw_circle(PC_C + Vector2(4, 6), PC_R + 6, Color(0, 0, 0, 0.3))
	c.draw_circle(PC_C, PC_R, Color("c9d2e2"))
	c.draw_circle(PC_C, PC_R - 6, Color("9fb0ca"))
	for k in 8:
		c.draw_arc(PC_C, PC_R - 18 - k * 17, 0, TAU, 80, Color(1, 1, 1, 0.09), 2.0)
	for k in 3:
		var a := plat + k * TAU / 3.0
		c.draw_colored_polygon(PackedVector2Array([PC_C, PC_C + Vector2(cos(a), sin(a)) * (PC_R - 8), PC_C + Vector2(cos(a + 0.35), sin(a + 0.35)) * (PC_R - 8)]), Color(1, 1, 1, 0.13))
	c.draw_circle(PC_C, 74, Color("828da5"))
	c.draw_circle(PC_C, 62, Color("d6dbe6"))
	c.draw_circle(PC_C, 30, Color("8d95a5"))
	for k in 6:
		var a2 := plat + k * TAU / 6.0
		var sp := PC_C + Vector2(cos(a2), sin(a2)) * 46.0
		c.draw_circle(sp, 9, Color("8a92a3"))
		c.draw_line(sp - Vector2(5, 0).rotated(a2), sp + Vector2(5, 0).rotated(a2), Color("3f4656"), 3.0)
	# ramp at the platter edge
	var ramp := _tip(PARK_A)
	c.draw_colored_polygon(PackedVector2Array([ramp + Vector2(-6, -34), ramp + Vector2(34, -26), ramp + Vector2(34, 30), ramp + Vector2(-6, 34), ramp + Vector2(12, 0)]), Color("1a1d26"))
	# voice coil magnet
	c.draw_arc(PIVOT, 100, 0.25, 1.9, 24, Color("3d4356"), 46.0)
	c.draw_arc(PIVOT, 100, 0.3, 1.85, 24, Color("c9ced8"), 8.0)
	if show_stack:
		_head_stack(c, PIVOT + stack_off, _tip(arm) + stack_off)


func _head_stack(c: CanvasItem, pivot: Vector2, tip: Vector2) -> void:
	var d := (tip - pivot).normalized()
	var n := Vector2(-d.y, d.x)
	# coil behind the pivot
	c.draw_colored_polygon(PackedVector2Array([pivot + n * 22, pivot - d * 84 + n * 54, pivot - d * 84 - n * 54, pivot - n * 22]), Color("b07a3c"))
	c.draw_colored_polygon(PackedVector2Array([pivot + n * 8, pivot - d * 66 + n * 30, pivot - d * 66 - n * 30, pivot - n * 8]), Color("5f6779"))
	c.draw_colored_polygon(PackedVector2Array([pivot + n * 32, tip + n * 9, tip - n * 9, pivot - n * 32]), Color("2c3242"))
	c.draw_colored_polygon(PackedVector2Array([pivot + n * 22, tip + n * 5, tip - n * 5, pivot - n * 22]), Color("e3e7ef"))
	c.draw_circle(pivot, 40, Color("aab1be"))
	c.draw_circle(pivot, 24, Color("7b8393"))
	c.draw_circle(pivot, 8, Color("2c3242"))
	# slider with the head at the very end
	c.draw_line(tip - d * 4, tip + d * 20, Color("cfd3da"), 8.0)
	c.draw_circle(tip + d * 20, 9, Color("1a1d26"))
	c.draw_circle(tip + d * 20, 3.5, Color("ffd23f"))


func _comb_art(c: CanvasItem, p: Vector2, active := false) -> void:
	var col := Color("7ee8c4") if active else Color("58c8a6")
	_sb(c, Rect2(p + Vector2(-38, -10), Vector2(76, 22)), col, 8)
	for k in 5:
		_sb(c, Rect2(p + Vector2(-36 + k * 17, -34), Vector2(8, 30)), col, 3)
	_sb(c, Rect2(p + Vector2(-38, 8), Vector2(76, 10)), col.darkened(0.2), 4)


func _draw_lid(c: CanvasItem) -> void:
	_open_drive(c, _plat, _arm)
	var r := Rect2(LID.position + _lid_off, LID.size)
	_lid_art(c, r)
	for s in _screws:
		if not s.out:
			_screw(c, s.p + _lid_off, s.turn)
			if s.turn == 0.0:
				_pulse_ring(c, s.p, 26)
		else:
			c.draw_circle(s.p + _lid_off, 8, Color(0, 0, 0, 0.35))
	_sb(c, Rect2(40, 752, 620, 80), Color(1, 1, 1, 0.09), 20)
	var idx := 0
	for s in _screws:
		if s.out:
			_screw(c, Vector2(90 + idx * 52, 792), 0.0, 15)
			idx += 1
	_txt(c, Vector2(640, 801), "%d / %d" % [idx, _screws.size()], 26, Color.WHITE, 2, -1.0, UI.font_title)
	if _screws_left() == 0 and not _lid_drag and _busy <= 0.0:
		var xx := sin(_t * 5.0) * 12.0
		_arrow(c, Vector2(280 + xx, 300), Vector2(520 + xx, 300), UI.GOLD, 14)


func _draw_comb_stage(c: CanvasItem) -> void:
	_open_drive(c, _plat, _arm, _stack, _stack_in)
	_sb(c, Rect2(40, 708, 620, 140), Color(1, 1, 1, 0.09), 24)
	_txt(c, Vector2(TRAY_COMB.x, 832), tr("DR_COMB"), 18, Color(1, 1, 1, 0.7), 1, 180)
	_txt(c, Vector2(470, 790), tr("DR_TRAY_OLD"), 18, Color(1, 1, 1, 0.45), 1, 260)
	if not _comb_on:
		_pulse_ring(c, _tip(_arm), 40)
		_comb_art(c, _comb_pos, _comb_drag)
		if not _comb_drag:
			_pulse_ring(c, TRAY_COMB, 52)
	else:
		_comb_art(c, _tip(_arm) + _stack, true)
		if not _stack_drag and _stack_in and _busy <= 0.0:
			_pulse_ring(c, PIVOT + _stack, 56)
			var yy := sin(_t * 5.0) * 10.0
			_arrow(c, Vector2(410, 560 + yy), Vector2(410, 690 + yy), UI.GOLD, 12)
	if not _stack_in:
		_head_stack(c, Vector2(480, 790), Vector2(285, 790))


func _draw_heads_stage(c: CanvasItem) -> void:
	_open_drive(c, _plat, _arm, _stack, _stack_in)
	_sb(c, Rect2(20, 700, 660, 150), Color(1, 1, 1, 0.09), 24)
	_txt(c, Vector2(150, 726), tr("DR_DONOR_HEADS"), 18, Color(1, 1, 1, 0.7), 1, 260)
	# lid waiting on the side
	if _heads_phase != "done":
		var lr := Rect2(_lid_back - Vector2(48, 62), Vector2(96, 124))
		if _heads_phase == "lid" and _lid_drag:
			lr = Rect2(_lid_back - LID.size * 0.3, LID.size * 0.6)
		_lid_art(c, lr)
		if _heads_phase == "lid":
			_pulse_ring(c, _lid_back, 70)
			_sb(c, DRIVE.grow(-10), Color(0, 0, 0, 0), 30, Color(UI.GOLD, 0.5 + 0.3 * sin(_t * 5.0)), 4)
	else:
		_lid_art(c, LID)
		for k in 6:
			_screw(c, _lid_screw_pos(k), 0.0, 14)
		return
	if not _stack_in:
		_head_stack(c, PIVOT + _stack, _tip(_arm) + _stack)
		_pulse_ring(c, PIVOT, 46)
		if not _stack_drag:
			_pulse_ring(c, NEW_STACK_HOME, 54)
	if _comb_on:
		_comb_art(c, _comb_pos, _comb_drag)
		if _heads_phase == "comb" and not _comb_drag:
			_pulse_ring(c, _comb_pos, 44)
			var yy := sin(_t * 5.0) * 8.0
			_arrow(c, _comb_pos + Vector2(40, 60 + yy), _comb_pos + Vector2(40, 190 + yy), UI.GOLD, 10)


func _draw_unstick(c: CanvasItem) -> void:
	_open_drive(c, _plat, _arm)
	if _spin < TAU:
		_ring(c, PC_C, 108, _spin / TAU, UI.GOLD, 12)
		var a := _t * 2.6
		var p0 := PC_C + Vector2(cos(a), sin(a)) * 108.0
		var p1 := PC_C + Vector2(cos(a + 0.45), sin(a + 0.45)) * 108.0
		_arrow(c, p0, p1, Color.WHITE, 7)
	else:
		_pulse_ring(c, _tip(_arm), 40)
		if not _arm_drag and _arm < PARK_A - 3.0:
			c.draw_arc(PIVOT, ARM, deg_to_rad(_arm + 4), deg_to_rad(PARK_A - 4), 24, Color(UI.GOLD, 0.8), 8.0)
			var e := _tip(PARK_A - 4)
			_arrow(c, _tip(PARK_A - 12), e, UI.GOLD, 9)
	_sb(c, Rect2(40, 752, 620, 80), Color(1, 1, 1, 0.09), 20)
	_txt(c, Vector2(350, 800), tr("DR_HINT_HUB") if _spin < TAU else tr("DR_HINT_ARM"), 21, Color(1, 1, 1, 0.85), 1, 590)


func _draw_close(c: CanvasItem) -> void:
	_open_drive(c, _plat, PARK_A)
	var lr := Rect2(_lid_back - Vector2(60, 78), Vector2(120, 156))
	if _lid_drag:
		lr = Rect2(_lid_back - LID.size * 0.3, LID.size * 0.6)
	if _lid_back == LID.get_center():
		lr = LID
	_sb(c, Rect2(20, 700, 660, 150), Color(1, 1, 1, 0.09), 24)
	_lid_art(c, lr)
	if _lid_back == LID.get_center():
		for k in 6:
			_screw(c, _lid_screw_pos(k), 0.0, 14)
	elif not _lid_drag:
		_pulse_ring(c, _lid_back, 80)
		_sb(c, DRIVE.grow(-10), Color(0, 0, 0, 0), 30, Color(UI.GOLD, 0.5 + 0.3 * sin(_t * 5.0)), 4)


func _draw_link(c: CanvasItem) -> void:
	for side in ["patient", "spare"]:
		var r := BOX_PAT if side == "patient" else BOX_SPARE
		var hot: bool = _link_from == side
		_sb(c, r, Color("2a3b5a"), 26, UI.GOLD if hot else Color(1, 1, 1, 0.2), 5 if hot else 2)
		_drive_front(c, Rect2(r.position + Vector2(85, 26), Vector2(130, 196)))
		_txt(c, r.position + Vector2(r.size.x * 0.5, 262), tr("DR_PATIENT" if side == "patient" else "DR_SPARE"), 23, Color.WHITE, 1, r.size.x - 20, UI.font_title)
		_txt(c, r.position + Vector2(r.size.x * 0.5, 302), tr("DR_PATIENT_D" if side == "patient" else "DR_SPARE_D"), 18, Color("ffd23f") if side == "patient" else Color("7dffa6"), 1, r.size.x - 20)
	# the imaging machine below
	c.draw_line(Vector2(178, 440), Vector2(260, 570), Color("4a5a78"), 10.0)
	c.draw_line(Vector2(522, 440), Vector2(440, 570), Color("4a5a78"), 10.0)
	_sb(c, BOX_PC, Color("3a4156"), 22, Color("8d97b0"), 3)
	_sb(c, Rect2(BOX_PC.position + Vector2(26, 24), Vector2(268, 90)), Color("0a111d"), 10)
	_txt(c, Vector2(350, 648), tr("DR_COPIER"), 30, Color("5affa0"), 1, 250, UI.font_title)
	for k in 6:
		c.draw_circle(BOX_PC.position + Vector2(60 + k * 40, 160), 9, Color("5affa0") if (int(_t * 4.0) + k) % 3 == 0 else Color("2c6a4a"))
	if _down and _link_from != "":
		var start := (BOX_PAT if _link_from == "patient" else BOX_SPARE).get_center() + Vector2(0, -20)
		_arrow(c, start, _pos, UI.GOLD, 14)
	elif _link_done == 0.0:
		var yy := sin(_t * 3.0) * 6.0
		_txt(c, Vector2(350, 498 + yy), "?", 54, Color(1, 1, 1, 0.35), 1, -1.0, UI.font_title)
	if _link_done > 0.0:
		_arrow(c, Vector2(250, 250), Vector2(450, 250), UI.GREEN, 14)
		for k in 7:
			var ph := fmod(_link_done * 1.6 + k / 7.0, 1.0)
			c.draw_circle(Vector2(250, 250).lerp(Vector2(440, 250), ph), 8.0, Color("ffffff", 0.9))


func _camera(c: CanvasItem, p: Vector2, s: float, col: Color) -> void:
	_sb(c, Rect2(p + Vector2(-14, -8) * s, Vector2(28, 19) * s), col, int(4 * s))
	c.draw_rect(Rect2(p + Vector2(-7, -13) * s, Vector2(14, 6) * s), col)
	c.draw_circle(p + Vector2(0, 2) * s, 6.0 * s, Color("1d2742"))
	c.draw_circle(p + Vector2(0, 2) * s, 3.0 * s, col)


func _draw_map(c: CanvasItem) -> void:
	# health of the dying drive, amount copied, and the map of sectors
	var hr := Rect2(30, 28, 640, 34)
	_txt(c, Vector2(30, 20), tr("DR_HEALTH"), 19, Color(1, 1, 1, 0.8), 0, 400)
	_sb(c, hr, Color(0, 0, 0, 0.45), 17)
	var hp := clampf(_health / 100.0, 0.0, 1.0)
	if hp > 0.0:
		var hc := UI.GREEN if hp > 0.55 else (UI.WARN if hp > 0.25 else UI.DANGER)
		_sb(c, Rect2(hr.position, Vector2(maxf(34.0, hr.size.x * hp), hr.size.y)), hc, 17)
	_txt(c, Vector2(hr.end.x - 14, hr.position.y + 25), "%d%%" % int(ceil(_health)), 20, Color.WHITE, 2, -1.0, UI.font_title)
	_txt(c, Vector2(30, 100), tr("DR_COPIED").format({"p": int(round(_copied_share() * 100.0))}), 26, Color.WHITE, 0, 420, UI.font_title)
	if _stuck >= 0:
		_txt(c, Vector2(670, 100), tr("DR_STUCK"), 24, Color("ff6b73"), 2, 250, UI.font_title)
	elif _table_first and _stage != "pass1":
		_camera(c, Vector2(520, 92), 0.9, Color("ffd23f"))
		_txt(c, Vector2(670, 99), tr("DR_LEGEND_PHOTO"), 18, Color("ffd23f"), 2, 130)
	for i in COLS * ROWS:
		var r := _cell(i)
		var z: int = _zones[i]
		var col := Color("35425e")
		if z == 2 or z == 4:
			col = Color("22b45e") if z == 2 else Color("1fc4a9")
		elif z == 3:
			col = Color("ef4a52")
		_sb(c, r, col, 9)
		if i == _stuck:
			_sb(c, r, Color("ef4a52", 0.5 + 0.5 * sin(_t * 14.0)), 9, Color.WHITE, 3)
		if i == _retry_i:
			_sb(c, r, Color("ffd23f", 0.55 + 0.45 * sin(_t * 30.0)), 9, Color.WHITE, 3)
		if i == _cur and _stuck < 0 and not _copy_over and _stage in ["copy", "pass1"]:
			_sb(c, r, Color(1, 1, 1, 0.85), 9)
		if _stage == "pass2" and z == 3:
			_sb(c, r.grow(-3), Color(0, 0, 0, 0), 7, Color(1, 1, 1, 0.7), 2)
	if _table_first:
		for ph in _photos:
			var i2: int = ph.zone
			_camera(c, _cell(i2).get_center(), 1.0, Color("ffd23f") if _zones[i2] != 2 and _zones[i2] != 4 else Color(1, 1, 1, 0.9))
	# legend
	var ly := 826.0
	var items := [[Color("22b45e"), "DR_LEGEND_GOOD"], [Color("ef4a52"), "DR_LEGEND_BAD"], [Color("35425e"), "DR_LEGEND_UNREAD"]]
	var x := 40.0
	for it in items:
		_sb(c, Rect2(x, ly - 18, 24, 24), it[0], 6)
		_txt(c, Vector2(x + 34, ly + 2), tr(it[1]), 18, Color(1, 1, 1, 0.75), 0, 160)
		x += 215.0


func _draw_block(c: CanvasItem) -> void:
	# the workstation
	var r := PC_SOFT
	_sb(c, Rect2(r.position, Vector2(r.size.x, r.size.y - 40)), Color("20283a"), 18, Color("8d97b0"), 4)
	_sb(c, Rect2(r.position + Vector2(14, 14), Vector2(r.size.x - 28, r.size.y - 68)), Color("0a3b66"), 8)
	_txt(c, r.position + Vector2(r.size.x * 0.5, 90), tr("DR_PC"), 28, Color.WHITE, 1, r.size.x - 40, UI.font_title)
	_txt(c, r.position + Vector2(r.size.x * 0.5, 140), tr("DR_READONLY" if _blk_on else "DR_WAITING"), 20, Color("7dffa6") if _blk_on else Color(1, 1, 1, 0.6), 1, r.size.x - 50)
	c.draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 16, r.end.y - 40, 32, 30), Color("8d97b0"))
	_sb(c, Rect2(r.position.x + r.size.x * 0.5 - 80, r.end.y - 14, 160, 16), Color("8d97b0"), 8)
	# cable from the drive to the computer, with a gap where the blocker goes
	var top := Vector2(BLK_GAP.x, 250)
	c.draw_line(Vector2(PC_SOFT.position.x + 40, 244), Vector2(BLK_GAP.x, 244), Color("2b3040"), 18.0)
	c.draw_line(top, Vector2(BLK_GAP.x, BLK_GAP.y - 56), Color("2b3040"), 18.0)
	c.draw_line(Vector2(BLK_GAP.x, BLK_GAP.y + 56), Vector2(BLK_GAP.x, PAT_SOFT.position.y + 10), Color("2b3040"), 18.0)
	for yy in [BLK_GAP.y - 56, BLK_GAP.y + 56]:
		_sb(c, Rect2(BLK_GAP.x - 22, yy - 12, 44, 24), Color("c9ced8"), 5)
	_drive_front(c, Rect2(PAT_SOFT.position + Vector2(56, 10), Vector2(160, 240)))
	_pill(c, Vector2(PAT_SOFT.position.x + 136, PAT_SOFT.end.y - 6), tr("DR_PATIENT"), UI.DANGER, Color.WHITE, 19, 260)
	if not _blk_on:
		_sb(c, Rect2(BLK_GAP - Vector2(66, 50), Vector2(132, 100)), Color(0, 0, 0, 0), 14, Color(UI.GOLD, 0.5 + 0.4 * sin(_t * 5.0)), 4)
		_sb(c, Rect2(400, 610, 270, 220), Color(1, 1, 1, 0.07), 22)
	_blocker(c, _blk)
	if not _blk_on and not _blk_drag:
		_pulse_ring(c, _blk, 84)


func _blocker(c: CanvasItem, p: Vector2) -> void:
	_sb(c, Rect2(p - Vector2(64, 46) + Vector2(4, 6), Vector2(128, 92)), Color(0, 0, 0, 0.35), 14)
	_sb(c, Rect2(p - Vector2(64, 46), Vector2(128, 92)), Color("f0b429"), 14)
	_sb(c, Rect2(p - Vector2(52, 34), Vector2(104, 44)), Color("1b2035"), 8)
	_txt(c, p + Vector2(0, -6), "WRITE ✕", 18, Color("ffd23f"), 1, 96, UI.font_title)
	c.draw_circle(p + Vector2(-36, 28), 7, Color("22b45e") if _blk_on else Color("6b7896"))
	_txt(c, p + Vector2(10, 34), tr("DR_BLOCKER_S"), 15, Color("1d2742"), 1, 90)


func _file_icon(c: CanvasItem, r: Rect2, k: int, shown: bool) -> void:
	var is_photo := k < 12
	var order := [0, 13, 1, 14, 2, 15, 3, 16, 4, 17, 5, 18, 6, 19, 7, 20, 8, 21, 9, 22, 10, 23, 11, 12]
	var idx: int = order[k]
	is_photo = idx < 12
	var w := r.size.x
	if not shown:
		_sb(c, r, Color(1, 1, 1, 0.06), 14)
		_txt(c, r.get_center() + Vector2(0, 10), "?", 34, Color(1, 1, 1, 0.25), 1, -1.0, UI.font_title)
		return
	_sb(c, r, Color("2a3b5a"), 14, Color("5affa0") if is_photo else Color(1, 1, 1, 0.18), 3 if is_photo else 2)
	var pr := Rect2(r.position + Vector2((w - 84) * 0.5, 14), Vector2(84, 63))
	if is_photo:
		var ph: Dictionary = _photos[idx]
		c.draw_rect(pr, Color("6ec6ff"))
		c.draw_rect(Rect2(pr.position + Vector2(0, 40), Vector2(84, 23)), Color("58ab3a"))
		c.draw_circle(pr.position + Vector2(64, 16), 9, Color("ffd93d"))
		c.draw_circle(pr.position + Vector2(30, 42), 13, {"wedding": Color("ffffff"), "baby": Color("ffd7b8"), "dog": Color("b9783f"), "sea": Color("1d8fc4"), "bday": Color("ff6b9a"), "ny": Color("2aa866")}[ph.cat])
		_txt(c, r.position + Vector2(w * 0.5, r.size.y - 12), "IMG_%04d.jpg" % (1200 + idx * 7), 14, Color("d6e4ff"), 1, w - 10)
	else:
		_sb(c, Rect2(pr.position + Vector2(18, 0), Vector2(48, 63)), Color("c8cfdd"), 4)
		for q in 4:
			c.draw_line(pr.position + Vector2(26, 14 + q * 11), pr.position + Vector2(58, 14 + q * 11), Color("6b7896"), 3.0)
		_txt(c, r.position + Vector2(w * 0.5, r.size.y - 12), ["sys.dll", "doc.txt", "old.tmp", "list.xls", "cfg.ini"][idx % 5], 14, Color(1, 1, 1, 0.55), 1, w - 10)


func _draw_scan(c: CanvasItem) -> void:
	_txt(c, Vector2(30, 46), tr("DR_IMAGE_COPY"), 24, Color.WHITE, 0, 420, UI.font_title)
	_txt(c, Vector2(670, 46), "%d%%" % int(round(_scan_progress() * 100.0)), 26, Color("5affa0"), 2, -1.0, UI.font_title)
	var files := _scan_files()
	for f in files:
		var r: Rect2 = f.rect
		_file_icon(c, r, int(f.k), _scan_progress() > 0.0 and r.get_center().y <= _scan_y)
	var y := maxf(_scan_y, SCAN.position.y)
	c.draw_rect(Rect2(SCAN.position.x - 6, y - 40, SCAN.size.x + 12, 40), Color(0.35, 1.0, 0.65, 0.12))
	c.draw_line(Vector2(SCAN.position.x - 10, y), Vector2(SCAN.end.x + 10, y), Color("5affa0"), 6.0)
	if _scan_progress() < 0.04:
		var yy := 140.0 + fmod(_t * 160.0, 300.0)
		c.draw_circle(Vector2(350, yy), 26, Color(1, 1, 1, 0.6))
		_arrow(c, Vector2(350, 170), Vector2(350, 420), Color(UI.GOLD, 0.8), 12)
	_txt(c, Vector2(350, 848), tr("DR_FOUND_N").format({"n": int(round(_scan_progress() * 2418.0))}), 21, Color(1, 1, 1, 0.85), 1, 600)


func _draw_restore(c: CanvasItem) -> void:
	_txt(c, Vector2(350, 90), tr("DR_FOUND_N").format({"n": 2418}), 30, Color.WHITE, 1, 640, UI.font_title)
	_txt(c, Vector2(350, 140), tr("DR_RESTORE_HINT"), 19, Color(1, 1, 1, 0.65), 1, 640)
	if _restore_anim > 0.0:
		_drive_front(c, Rect2(60, 300, 180, 270))
		_drive_front(c, Rect2(460, 300, 180, 270))
		_pill(c, Vector2(150, 610), tr("DR_IMAGE_COPY"), Color("2a3b5a"), Color.WHITE, 19, 260)
		_pill(c, Vector2(550, 610), tr("DR_SPARE"), UI.GREEN, Color.WHITE, 19, 260)
		_arrow(c, Vector2(262, 435), Vector2(440, 435), UI.GREEN, 14)
		for k in 5:
			var ph := fmod(_restore_anim * 1.5 + k / 5.0, 1.0)
			_camera(c, Vector2(255, 435).lerp(Vector2(425, 435), ph) + Vector2(0, -34), 1.0, Color("ffd23f"))
		_ring(c, Vector2(350, 720), 60, _restore_anim / 1.9, UI.GREEN, 12)


func _draw_puzzle_frame(c: CanvasItem) -> void:
	_sb(c, THUMB.grow(6), Color.WHITE, 8)
	_pill(c, Vector2(THUMB.get_center().x, THUMB.end.y + 24), tr("DR_THUMB"), Color("2a3b5a"), Color("ffd23f"), 17, 420)
	_sb(c, PIC.grow(10), Color("0a111d"), 14, UI.GREEN if _solved else Color("2d4a73"), 5 if _solved else 3)
	for i in 6:
		var r := _slot_rect(i)
		_sb(c, r.grow(-3), Color(1, 1, 1, 0.05), 6)
	if _drag_tile >= 0:
		var t: Dictionary = _tiles[_drag_tile]
		_sb(c, _slot_rect(int(t.slot)).grow(-3), Color(0, 0, 0, 0), 6, UI.GOLD, 3)
	var line := tr("DR_PUZZLE_TIP")
	_txt(c, Vector2(350, 690), line, 19, Color(1, 1, 1, 0.6), 1, 660)


func _draw_give(c: CanvasItem) -> void:
	_txt(c, Vector2(350, 30), tr("DR_WANTED").format({"a": tr("DR_CAT_" + str(_wanted[0]).to_upper()), "b": tr("DR_CAT_" + str(_wanted[1]).to_upper())}), 22, Color("ffd23f"), 1, 680)
	_txt(c, Vector2(350, 58), tr("DR_CAPACITY").format({"max": CAPACITY}), 18, Color(1, 1, 1, 0.65), 1, 660)
	for i in _photos.size():
		var r := _thumb_rect(i)
		_sb(c, r.grow(4), Color("e8edf7") if not _photos[i].lost else Color("59617a"), 8)
	_txt(c, Vector2(350, 796), tr("DR_RES_PHOTOS").format({"n": _alive_count()}), 21, Color.WHITE, 1, 660, UI.font_title)


func _draw_result(c: CanvasItem) -> void:
	_txt(c, Vector2(350, 56), tr("DR_RES_WIN" if stars > 0 else "DR_RES_FAIL"), 38, Color("ffd23f") if stars > 0 else Color("ff6b73"), 1, 660, UI.font_title)
	for k in 3:
		var p := Vector2(250 + k * 100, 120 + (-14 if k == 1 else 0))
		var appear := clampf((_st - 0.25 - k * 0.3) * 4.0, 0.0, 1.0)
		var on := k < stars and appear > 0.0
		_star(c, p, 44.0 * (1.0 + 0.25 * sin(minf(appear, 1.0) * PI) if on else 1.0), Color("ffbf1f") if on else Color(1, 1, 1, 0.14))
	_txt(c, Vector2(350, 178), tr("DR_RES_PCT").format({"p": int(round(percent * clampf(_st / 1.2, 0.0, 1.0)))}), 27, Color.WHITE, 1, 660, UI.font_title)


func _star(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2 + k * PI / 5.0
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(p + Vector2(cos(a), sin(a)) * rr)
	c.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, Color(1, 1, 1, 0.3), 2.0)
