extends Control
## PC Master Lab: a hub for new features before they are merged into the game.
## Mirrors the parts of the game's Main that features rely on: run_minigame, push_overlay, pop_overlay,
## toast, dialog. Features are listed in res://features/index.json; each one is a Control with signal done.
## Developer options (after `--`): --lang=xx  --shot=<feature id> --out=<dir>  --test=res://tests/x.gd

const LANGS := ["ru", "en", "uk", "es", "pt_BR", "de", "fr", "tr", "pl", "zh_CN", "ja", "ko"]
const LANG_NAMES := {"ru": "Русский", "en": "English", "uk": "Українська", "es": "Español", "pt_BR": "Português",
	"de": "Deutsch", "fr": "Français", "tr": "Türkçe", "pl": "Polski", "zh_CN": "中文", "ja": "日本語", "ko": "한국어"}

var overlay: Control
var toasts: VBoxContainer
var features: Array = []
var _list: VBoxContainer
var _scroll: ScrollContainer
var _lang_btn: Button
var _sub: Label
var out_dir := "user://shots"
var _shot_n := 0
## True when driven by --shot/--test: frames are only drawn around screenshots to save CPU.
var tooling := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make_theme()
	var args := OS.get_cmdline_user_args()
	var shot_id := ""
	var test_path := ""
	Game.settings.lang = _default_lang()
	for a in args:
		if a.begins_with("--lang="):
			Game.settings.lang = a.substr(7)
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		if a.begins_with("--shot="):
			shot_id = a.substr(7)
		if a.begins_with("--test="):
			test_path = a.substr(7)
	TranslationServer.set_locale(Game.settings.lang)
	tooling = shot_id != "" or test_path != ""
	features = _load_features()
	_build()
	if shot_id != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
		await wait(0.3)
		if shot_id != "hub":
			open_feature(shot_id)
		await wait(1.2)
		await shot(shot_id)
		get_tree().quit()
	elif test_path != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
		var t = load(test_path).new()
		await t.run(self)
		get_tree().quit()


func _default_lang() -> String:
	var cfg := ConfigFile.new()
	if cfg.load("user://lab.cfg") == OK:
		return str(cfg.get_value("lab", "lang", "ru"))
	var loc := OS.get_locale()
	for l in LANGS:
		if loc.begins_with(l) or loc.begins_with(l.substr(0, 2)):
			return l
	return "en"


func _load_features() -> Array:
	var f := FileAccess.open("res://features/index.json", FileAccess.READ)
	if not f:
		return []
	var d = JSON.parse_string(f.get_as_text())
	return d if typeof(d) == TYPE_ARRAY else []


# ---------------------------------------------------------------- hub

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UI.vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 14
	root.offset_right = -14
	root.offset_top = 14
	root.offset_bottom = -10
	add_child(root)
	var head := UI.glow_card(Color("5b5cf0"), Color("2f8cff"), 18, 26)
	root.add_child(head)
	var hh := UI.hbox(14)
	head.add_child(hh)
	hh.add_child(UI.icon("flask-conical", UI.ON_DARK, 56))
	var hv := UI.vbox(2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(hv)
	hv.add_child(UI.title("PC Master Lab", 34, UI.ON_DARK))
	_sub = UI.label("", 18, Color(1, 1, 1, 0.85), true)
	hv.add_child(_sub)
	_lang_btn = UI.button("", _next_lang, UI.CARD, 56, 20, "globe")
	_lang_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(_lang_btn)
	_scroll = UI.scroll()
	root.add_child(_scroll)
	_list = UI.vbox(12)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	toasts = UI.vbox(6)
	toasts.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	toasts.offset_left = 20
	toasts.offset_right = -20
	toasts.offset_bottom = -20
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toasts)
	Game.notify.connect(toast)
	_fill()


func _next_lang() -> void:
	var i := (LANGS.find(Game.settings.lang) + 1) % LANGS.size()
	Game.settings.lang = LANGS[i]
	TranslationServer.set_locale(LANGS[i])
	var cfg := ConfigFile.new()
	cfg.set_value("lab", "lang", LANGS[i])
	cfg.save("user://lab.cfg")
	_fill()


func _fill() -> void:
	_sub.text = tr("LAB_SUB")
	_lang_btn.text = LANG_NAMES.get(Game.settings.lang, Game.settings.lang)
	UI.clear(_list)
	for f in features:
		if f.get("hidden", false):
			continue
		_list.add_child(_feature_card(f))
	var foot := UI.label(tr("LAB_FOOT"), 16, UI.MUTED, true)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(foot)


func _feature_card(f: Dictionary) -> Control:
	var ready: bool = ResourceLoader.exists(f.script)
	var color := Color(str(f.get("color", "#2f8cff")))
	var c := UI.card(UI.CARD, 14, 22)
	var h := UI.hbox(14)
	c.add_child(h)
	var disc := PanelContainer.new()
	disc.add_theme_stylebox_override("panel", UI.box(Color(color, 0.16), 20, 10))
	disc.custom_minimum_size = Vector2(76, 76)
	disc.add_child(UI.icon(str(f.get("icon", "wrench")), color.darkened(0.1), 46))
	h.add_child(disc)
	var v := UI.vbox(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var key := "LAB_F_" + str(f.id).to_upper()
	v.add_child(UI.label(tr(key), 23, UI.TEXT, true, UI.font_bold))
	v.add_child(UI.label(tr(key + "_D"), 17, UI.MUTED, true))
	var id: String = f.id
	var b := UI.icon_button("play", func(): open_feature(id), color, 72)
	b.disabled = not ready
	h.add_child(b)
	return c


## Opens a feature full screen with demo data where a minigame needs some.
func open_feature(id: String) -> void:
	for f in features:
		if f.id != id:
			continue
		if not ResourceLoader.exists(f.script):
			toast(tr("LAB_SOON"), "info")
			return
		var script: Script = load(f.script)
		run_minigame(script, func(g): _demo_setup(id, g), func(_r): pass)
		return
	push_warning("unknown feature " + id)


func _demo_setup(id: String, g) -> void:
	if "main" in g:
		g.set("main", self)
	match id:
		"scope", "gpusvc", "psusvc", "chipswap":
			var pid := "Seasonic Focus GX-850" if id == "psusvc" else "NVIDIA GeForce RTX 3070"
			var inst := Game.make_inst(pid, 70, 0.4)
			Game.set_fault(inst, {"scope": "gpu_vram", "gpusvc": "gpu_paste", "psusvc": "psu_fan", "chipswap": "gpu_dead"}[id])
			g.set("inst", inst)
			if id == "chipswap":
				Game.chips[pid] = [false]


# ---------------------------------------------------------------- overlays (same contract as the game)

func run_minigame(script: Script, setup: Callable, on_done: Callable) -> Control:
	var g = script.new()
	setup.call(g)
	Game.paused += 1
	var root := push_overlay(g, false, true)
	g.done.connect(func(result):
		Game.paused = maxi(0, Game.paused - 1)
		pop_overlay(root)
		on_done.call(result))
	return root


func push_overlay(content: Control, dim := true, full := false) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.06, 0.09, 0.18, 0.55) if dim else (UI.BG if full else Color(0, 0, 0, 0))
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	if full:
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(content)
	else:
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(cc)
		content.custom_minimum_size.x = maxf(content.custom_minimum_size.x, 640)
		cc.add_child(content)
		UI.pop_in(content)
	return root


func pop_overlay(root: Control) -> void:
	if is_instance_valid(root):
		root.queue_free()


func dialog(title: String, text: String, buttons: Array, _closable := true, icon_name := "") -> Control:
	var card := UI.card(UI.PANEL, 22, 24)
	var v := UI.vbox(12)
	card.add_child(v)
	if icon_name != "":
		v.add_child(UI.hero_icon(icon_name, UI.ACCENT, 110))
	var t := UI.title(title, 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := UI.label(text, 21, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var ref := [null]
	for b in buttons:
		var cb: Callable = b[1]
		var btn := UI.button(str(b[0]), func():
			pop_overlay(ref[0])
			if cb.is_valid():
				cb.call(), b[2] if b.size() > 2 else UI.CARD2, 64, 22)
		v.add_child(btn)
	ref[0] = push_overlay(card)
	return ref[0]


func toast(text: String, kind := "info") -> void:
	var col: Color = {"good": UI.GREEN, "bad": UI.DANGER, "warn": UI.WARN}.get(kind, UI.ACCENT)
	var p := UI.card(UI.CARD, 14, 18)
	var h := UI.hbox(10)
	p.add_child(h)
	h.add_child(UI.icon("info", col, 30))
	var l := UI.label(text, 19, UI.TEXT, true, UI.font_bold)
	h.add_child(l)
	toasts.add_child(p)
	UI.pop_in(p)
	get_tree().create_timer(2.6).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- screenshots for tests

func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot_n += 1
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("%02d_%s.png" % [_shot_n, name]))


func wait(sec: float) -> void:
	if tooling:
		RenderingServer.render_loop_enabled = false
	await get_tree().create_timer(sec).timeout
	RenderingServer.render_loop_enabled = true
