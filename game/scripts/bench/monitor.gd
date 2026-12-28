extends Control
## The monitor connected to the computer on the bench, drawn small in the corner of the bench view. It shows only
## what a real screen would: nothing, BIOS text, a blue screen, a desktop. A tap on a running desktop opens it.

signal opened

const W := 232.0
const H := 158.0

var state := "off"        # off, none, bios, cmos, fan_error, no_disk, blue, boot, slow, desktop, artifacts
var brand := "BIOS"
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(W, H + 20)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func show_state(s: String) -> void:
	if s == state:
		return
	state = s
	_t = 0.0
	var on := s != "off"
	if on and not visible:
		visible = true
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	elif not on:
		visible = false
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		accept_event()
		if state in ["desktop", "slow", "artifacts", "no_disk"]:
			opened.emit()


func _process(d: float) -> void:
	if visible:
		var was := int(_t * 8.0)
		_t += d
		if int(_t * 8.0) != was:
			queue_redraw()


func _line(y: float, text: String, col := Color("c9d2cf"), sz := 11) -> void:
	draw_string(UI.font_body, Vector2(16, y), text, HORIZONTAL_ALIGNMENT_LEFT, W - 30, sz, col)


func _draw() -> void:
	draw_style_box(UI.box(Color("0b0d0f"), 12, 0, Color(1, 1, 1, 0.14), 2), Rect2(0, 0, W, H))
	draw_rect(Rect2(W * 0.5 - 14, H, 28, 12), Color("0b0d0f"))
	draw_style_box(UI.box(Color("0b0d0f"), 5, 0), Rect2(W * 0.5 - 42, H + 11, 84, 8))
	var r := Rect2(8, 8, W - 16, H - 18)
	var blink := fmod(_t, 1.0) < 0.5
	draw_circle(Vector2(W - 14, H - 5), 2.4, Color("ffb43d") if state in ["off", "none"] else Color("8be04a"))
	match state:
		"none":
			draw_rect(r, Color("050607"))
			if _t > 1.2 and _t < 6.0:
				_line(82, "NO SIGNAL", Color("5f6a6c"), 13)
		"bios":
			draw_rect(r, Color("06080a"))
			draw_string(UI.font_title, Vector2(16, 76), brand, HORIZONTAL_ALIGNMENT_CENTER, W - 32, 24, Color("d9dfda"))
			_line(136, "DEL: setup" + (" _" if blink else ""), Color("6d7776"))
		"cmos":
			draw_rect(r, Color("06080a"))
			_line(32, brand + " BIOS")
			_line(56, "CMOS checksum error", Color("ffb43d"))
			_line(74, "Date/time not set: 01/01/2009")
			_line(104, "Press F1 to continue" + (" _" if blink else ""))
		"fan_error":
			draw_rect(r, Color("06080a"))
			_line(32, brand + " BIOS")
			_line(56, "CPU Fan Error!", Color("ff6a4d"))
			_line(74, "CPU_FAN: 0 RPM")
			_line(104, "Press F1 to continue" + (" _" if blink else ""))
		"no_disk":
			draw_rect(r, Color("06080a"))
			_line(40, "Reboot and select proper boot")
			_line(56, "device, or insert boot media")
			_line(72, "and press a key" + (" _" if blink else ""))
		"pcie":
			draw_rect(r, Color("06080a"))
			_line(40, "PLEASE POWER DOWN AND")
			_line(56, "CONNECT THE PCIe POWER")
			_line(72, "CABLE FOR THIS CARD")
		"blue":
			draw_rect(r, Color("1458b8"))
			draw_string(UI.font_title, Vector2(20, 54), ":(", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
			_line(82, "0x0000007B", Color.WHITE, 12)
			_line(100, "%d%%" % mini(100, int(_t * 14.0)), Color.WHITE, 12)
		"boot", "slow":
			draw_rect(r, Color("06080a"))
			for i in 4:
				draw_rect(Rect2(W * 0.5 - 15 + (i % 2) * 16, 42 + int(i / 2.0) * 16, 14, 14), Color("56b4d8"))
			for i in 5:
				var a := _t * (3.0 if state == "boot" else 0.8) - i * 0.35
				draw_circle(Vector2(W * 0.5, 104) + Vector2(cos(a), sin(a)) * 11.0, 1.8, Color(1, 1, 1, 0.9 - i * 0.15))
		"desktop", "artifacts":
			draw_rect(r, Color("174b5f"))
			draw_colored_polygon(PackedVector2Array([Vector2(8, 118), Vector2(80, 70), Vector2(150, 108), Vector2(W - 8, 62), Vector2(W - 8, 148), Vector2(8, 148)]), Color("1f6a73"))
			draw_rect(Rect2(8, H - 24, W - 16, 14), Color("0f1b20"))
			for i in 4:
				draw_rect(Rect2(W * 0.5 - 30 + i * 16, H - 21, 9, 8), [Color("56b4d8"), Color("e6c15a"), Color("7fc77a"), Color("d58a6a")][i])
			for i in 3:
				draw_rect(Rect2(16, 18 + i * 24, 12, 12), Color(1, 1, 1, 0.55))
			if state == "artifacts":
				var rng := RandomNumberGenerator.new()
				rng.seed = int(_t * 4.0)
				for i in 26:
					draw_rect(Rect2(rng.randf_range(8, W - 30), 8 + rng.randi_range(0, 16) * 8, rng.randf_range(6, 26), 6),
						Color.from_hsv(rng.randf(), 0.9, 1.0, 0.85))
