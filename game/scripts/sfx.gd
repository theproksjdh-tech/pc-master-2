extends Node
## Tiny synthesized sound effects with the same names and API as the main game.

var _streams := {}
var _players: Array = []
var _next := 0


func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_streams.click = _tone([[1400, 0.025]], 0.25, 0.0)
	_streams.pop = _tone([[520, 0.04], [760, 0.05]], 0.3, 0.0)
	_streams.coin = _tone([[988, 0.07], [1319, 0.16]], 0.3, 0.0)
	_streams.bad = _tone([[220, 0.12], [180, 0.18]], 0.3, 0.3)
	_streams.win = _tone([[523, 0.09], [659, 0.09], [784, 0.09], [1047, 0.25]], 0.3, 0.0)
	_streams.msg = _tone([[880, 0.06], [1175, 0.09]], 0.22, 0.0)
	_streams.power = _tone([[110, 0.15], [220, 0.15], [440, 0.3]], 0.25, 0.5)
	_streams.snap = _noise(0.05, 0.6, 3000.0)
	_streams.flip = _noise(0.09, 0.35, 1800.0)
	_streams.box = _noise(0.18, 0.5, 400.0)
	_streams.open = _noise(0.2, 0.3, 1200.0)
	_streams.whoosh = _noise(0.3, 0.25, 900.0)
	_streams.hiss = _noise(0.25, 0.2, 6000.0)
	_streams.screw = _tone([[320, 0.02], [260, 0.02], [320, 0.02]], 0.2, 0.8)
	_streams.water = _noise(0.35, 0.18, 700.0)


func play(name: String) -> void:
	play_pitch(name, 1.0)


func play_pitch(name: String, pitch: float) -> void:
	if not Game.settings.get("sound", true) or not _streams.has(name):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.pitch_scale = pitch
	p.play()


func vibrate(ms := 25) -> void:
	if Game.settings.get("vibro", true):
		Input.vibrate_handheld(ms)


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = bytes
	return w


func _tone(notes: Array, vol: float, square: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	for n in notes:
		var cnt := int(22050 * float(n[1]))
		for i in cnt:
			var ph := fmod(i * float(n[0]) / 22050.0, 1.0)
			var s := sin(ph * TAU)
			var q := 1.0 if ph < 0.5 else -1.0
			var env := minf(1.0, i / 120.0) * minf(1.0, (cnt - i) / 400.0)
			out.append(lerpf(s, q * 0.6, square) * vol * env)
	return _wav(out)


func _noise(sec: float, vol: float, cutoff: float) -> AudioStreamWAV:
	var cnt := int(22050 * sec)
	var out := PackedFloat32Array()
	var lp := 0.0
	var a := clampf(cutoff / (cutoff + 3500.0), 0.02, 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cutoff)
	for i in cnt:
		lp += a * (rng.randf_range(-1.0, 1.0) - lp)
		var env := minf(1.0, i / 200.0) * (1.0 - float(i) / cnt)
		out.append(lp * vol * 2.0 * env)
	return _wav(out)
