class_name Progress
extends RefCounted
## Persistent counters for the lab's achievements: minigames write them, the collection screen reads them.
## Keys used: "<feature>_done", "<feature>_stars" (best 1..3), "cases_solved", "cases_stars".

const PATH := "user://progress.cfg"


static func value(key: String) -> int:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return 0
	return int(c.get_value("p", key, 0))


static func add(key: String, n := 1) -> int:
	var v := value(key) + n
	_put(key, v)
	return v


## Keeps the larger value (best score, most stars).
static func best(key: String, v: int) -> void:
	if v > value(key):
		_put(key, v)


static func _put(key: String, v: int) -> void:
	var c := ConfigFile.new()
	c.load(PATH)
	c.set_value("p", key, v)
	c.save(PATH)
