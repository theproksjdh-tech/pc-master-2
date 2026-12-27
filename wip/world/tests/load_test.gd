extends RefCounted
func run(_main):
	for f in ["flow", "cpu3d", "clean3d", "world", "world_geo"]:
		var s = load("res://scripts/%s.gd" % f)
		print(f, " loaded ", s != null and s.can_instantiate())
