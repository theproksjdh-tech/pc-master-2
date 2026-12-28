extends Node
## Presses the power button and plays what happens, as the player would see and hear it: fans twitch or spin, the
## speaker beeps, a debug LED stays lit, the monitor shows something or nothing, smoke rises. No verdicts.

signal noticed(key: String)      # things a phone cannot show, told in one short line (a smell)
signal went_off(why: String)     # "button", "died", "cut"

const Phys := preload("res://scripts/bench/phys.gd")

var world: Node3D
var monitor: Control
var on := false
var last := {}
var _run := 0                    # a new number for every press: stale timers of the last one do nothing
var _beep: AudioStreamPlayer
var _hum: AudioStreamPlayer


func _ready() -> void:
	_beep = AudioStreamPlayer.new()
	add_child(_beep)
	_hum = AudioStreamPlayer.new()
	_hum.volume_db = -80.0
	_hum.stream = _hum_wave()
	add_child(_hum)


func _exit_tree() -> void:
	if on and world and is_instance_valid(world):
		world.set_led("")
		world.set_power(false)


func press(pc: Dictionary) -> Dictionary:
	Sfx.play("click")
	Sfx.vibrate(25)
	if on:
		stop("button")
		return last
	_run += 1
	var r := Phys.power(pc)
	last = r
	if str(r.fans) == "none":
		if str(r.smoke) != "":
			_smoke(r)
		return r
	monitor.brand = str(Phys.part(pc, "mb").get("brand", "BIOS"))
	if str(r.fans) == "twitch":
		_twitch(r)
	else:
		_spin(r)
	return r


func stop(why := "button") -> void:
	if not on:
		return
	_run += 1
	on = false
	_beep.stop()
	_hum_to(-80.0)
	world.set_led("")
	world.set_power(false)
	monitor.show_state("off")
	if why != "button":
		Sfx.play_pitch("power", 0.5)
	went_off.emit(why)


func _alive(run: int) -> bool:
	return run == _run and is_inside_tree()


func _later(sec: float, f: Callable) -> void:
	var run := _run
	get_tree().create_timer(sec).timeout.connect(func():
		if _alive(run):
			f.call())


func _twitch(r: Dictionary) -> void:
	for i in 3:
		_later(i * 1.1, func():
			world.set_power(true)
			Sfx.play_pitch("snap", 0.7)
			Sfx.vibrate(20))
		_later(i * 1.1 + 0.28, func(): world.set_power(false))
	if str(r.smoke) != "":
		_later(0.4, func(): _smoke(r))


func _spin(r: Dictionary) -> void:
	on = true
	world.set_led("CPU")          # the lights run through while the board checks itself
	world.set_power(true)
	_hum_to(-14.0 if str(r.get("sound", "")) == "loud" else -22.0)
	_hum.pitch_scale = 1.35 if str(r.get("sound", "")) in ["loud", "whine"] else 1.0
	if str(r.get("sound", "")) in ["click", "rattle"]:
		_noise(str(r.sound))
	Sfx.play_pitch("whoosh", 0.7)
	monitor.show_state("none")
	world.set_screen("none")
	_later(0.35, func(): world.set_led("DRAM"))
	_later(0.7, func(): world.set_led("VGA"))
	_later(1.0, func(): world.set_led(str(r.led)))
	_later(1.1, func(): beep(str(r.beeps)))
	if str(r.smoke) != "":
		_later(0.6, func(): _smoke(r))
	var s := str(r.screen)
	if s != "none":
		_later(1.6, func(): _screen("bios"))
		match s:
			"bios":
				# never gets past the logo: starts over and over
				_later(4.5, func(): _screen("none"))
				_later(5.5, func(): _screen("bios"))
			"desktop", "artifacts":
				_later(3.4, func(): _screen("boot"))
				_later(6.0, func(): _screen(s))
			"slow":
				_later(3.4, func(): _screen("slow"))
				_later(16.0, func(): _screen("desktop"))
			"blue":
				_later(3.4, func(): _screen("boot"))
				_later(5.0, func(): _screen("blue"))
			_:
				_later(3.2, func(): _screen(s))
	if float(r.dies_after) > 0.0:
		_later(float(r.dies_after), func(): stop("died"))


## A drive that clicks or a fan that scrapes, for as long as the machine runs.
func _noise(kind: String) -> void:
	_later(0.9 if kind == "click" else 0.22, func():
		Sfx.play_pitch("click" if kind == "click" else "flip", randf_range(0.45, 0.55) if kind == "click" else randf_range(1.6, 1.8))
		_noise(kind))


func _screen(s: String) -> void:
	monitor.show_state(s)
	world.set_screen({"none": "none", "blue": "blue", "desktop": "desktop", "artifacts": "bad"}.get(s, "text"))


func _smoke(r: Dictionary) -> void:
	world.smoke_from(str(r.smoke))
	Sfx.play("hiss")
	Sfx.vibrate(160)
	noticed.emit("HD_SMELL")


## "short long long": the speaker on the board.
func beep(pattern: String) -> void:
	if pattern == "" or not Game.settings.get("sound", true):
		return
	var data := PackedByteArray()
	for w in pattern.replace(",", " ").split(" ", false):
		var long := w.to_lower().begins_with("l")
		data = _tone(data, 0.5 if long else 0.13, true)
		data = _tone(data, 0.18, false)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.data = data
	_beep.stream = wav
	_beep.volume_db = -9.0
	_beep.play()


func _tone(data: PackedByteArray, sec: float, sound: bool) -> PackedByteArray:
	var n := int(sec * 22050.0)
	var from := data.size()
	data.resize(from + n * 2)
	for i in n:
		var v := (0.45 if fmod(i * 980.0 / 22050.0, 1.0) < 0.5 else -0.45) if sound else 0.0
		data.encode_s16(from + i * 2, int(v * 32767.0 * minf(1.0, minf(i, n - i) / 60.0)))
	return data


func _hum_to(db: float) -> void:
	if not Game.settings.get("sound", true):
		return
	if db > -60.0 and not _hum.playing:
		_hum.play()
	var tw := create_tween()
	tw.tween_property(_hum, "volume_db", db, 0.8)
	if db < -60.0:
		tw.tween_callback(_hum.stop)


## A second of soft fan noise that loops without a click.
func _hum_wave() -> AudioStreamWAV:
	var n := 22050
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var lp := 0.0
	for i in n:
		lp += 0.07 * (rng.randf_range(-1.0, 1.0) - lp)
		var edge := minf(1.0, minf(i, n - i) / 800.0)
		data.encode_s16(i * 2, int(clampf((lp * 1.8 * edge + sin(i * TAU * 110.0 / n) * 0.12), -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w
