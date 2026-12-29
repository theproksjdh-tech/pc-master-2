class_name Voice
extends Node
## Mumbling voices: a short syllable for every couple of letters, each person has a timbre, a pitch and a pace.

## timbre (m man, f woman, r rough, k child), pitch, letters per second
const PEOPLE := {
	"NM_GALYA": ["f", 0.98, 34], "NM_OLEG": ["r", 0.92, 28], "NM_TIMUR": ["k", 0.88, 42], "NM_MARINA": ["f", 0.86, 30],
	"NM_ANNA": ["f", 1.06, 32], "NM_SASHA": ["m", 1.28, 36], "NM_IGOR": ["m", 0.94, 24], "NM_LIZA": ["f", 1.26, 48],
	"NM_BORIS": ["r", 0.80, 22], "NM_KARINA": ["f", 1.02, 36], "NM_PASHA": ["m", 1.36, 42], "NM_VERA": ["f", 0.76, 27],
	"NM_DENIS": ["m", 1.10, 34], "NM_RUSLAN": ["m", 0.98, 40], "NM_KATYA": ["f", 1.16, 31], "NM_STEPAN": ["r", 0.88, 21],
	"NM_MAX": ["m", 1.45, 44], "NM_ELENA": ["f", 0.92, 38],
	"NM_B1": ["m", 1.05, 32], "NM_B2": ["f", 0.80, 29], "NM_B3": ["m", 1.40, 44], "NM_B4": ["f", 0.72, 24], "NM_B5": ["m", 0.86, 42], "NM_B6": ["r", 0.98, 25],
	"SELLER_1": ["r", 0.84, 25], "SELLER_2": ["r", 1.10, 30], "SELLER_3": ["m", 1.18, 34], "SELLER_4": ["r", 0.74, 27], "SELLER_5": ["k", 0.80, 38], "SELLER_6": ["f", 0.88, 30],
	"WK_VITYA": ["m", 1.25, 36], "WK_ARSEN": ["r", 0.95, 30], "WK_SONYA": ["f", 1.10, 36], "WK_GLEB": ["m", 0.84, 30], "WK_NIKA": ["f", 1.20, 38]}
const VOWELS := "aeiou"

var _players: Array = []
var _next := 0
var _streams := {}
var _gap := 0.0


func _ready() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.volume_db = -5.0
		add_child(p)
		_players.append(p)


static func pace(who: String) -> float:
	return float(PEOPLE.get(who, ["m", 1.0, 32])[2])


## Seconds to hold after this letter.
static func pause(ch: String) -> float:
	if ch in [".", "!", "?", "…", "。", "！", "？"]:
		return 0.24
	return 0.11 if ch in [",", ":", ";", "、", "，"] else 0.0


## One letter was printed. tail: how much of the text is left (questions rise at the end). Returns true when it sounded.
func letter(who: String, ch: String, text: String, i: int) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if ch.strip_edges() == "" or pause(ch) > 0.0 or ch in ["-", "«", "»", "\"", "(", ")", "'"] or now - _gap < 0.062:
		return false
	_gap = now
	if not Game.settings.get("sound", true):
		return true
	var v: Array = PEOPLE.get(who, ["m", 1.0, 32])
	var code := ch.to_lower().unicode_at(0)
	var id := str(v[0]) + VOWELS[code % 5]
	if not _streams.has(id):
		_streams[id] = load("res://art/audio/voice/%s.wav" % id)
	var pitch := float(v[1]) * (1.0 + float((code * 7) % 9 - 4) * 0.018)
	if text.ends_with("?") and text.length() - i < 9:
		pitch *= 1.0 + (9 - (text.length() - i)) * 0.03
	elif text.ends_with("!"):
		pitch *= 1.06
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[id]
	p.pitch_scale = pitch
	p.play()
	return true
