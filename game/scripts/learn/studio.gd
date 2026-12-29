extends SubViewport
## The film set: a small second world (only for jobs on the 3D bench) and the place where the job is played.
## It answers to what flow.gd wants from the shell.

var crop := 184.0          # the job's own header is above the picture

var world: Node3D
var overlay: Control
var game: Control
var stage: Control


func setup(l: Dictionary, w: float, h: float) -> void:
	if str(l.get("mg", "")) in ["service", "solder"]:
		crop = 200.0
	size = Vector2i(int(w), int(h + crop))
	own_world_3d = true
	handle_input_locally = false
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	overlay = Control.new()
	overlay.theme = UI.make_theme()
	overlay.size = Vector2(size)
	add_child(overlay)
	if l.has("flow"):
		msaa_3d = Viewport.MSAA_2X
		world = load("res://scripts/world.gd").new()
		add_child(world)
		move_child(world, 0)
		game = Lessons.start(self, l)
	else:
		game = Lessons.make_game(l)
		game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.add_child(game)


func toast(_t := "", _tone := "") -> void:
	pass


func refresh_world() -> void:
	pass
