extends Control
## PC Master 2 shell: title screen, HUD, bottom dock, panels, overlays (dialogs, minigames), toasts, the
## "what next" card, routing of 3D flows and repairs, and the --shot / --test developer harness.
##
## API used by other modules (world, flow, panels, minigames): world, overlay, current_panel, current_id, hud, dock,
## run_minigame(), push_overlay(), pop_overlay(), toast(), dialog(), open_panel(), close_panel(), back(),
## start_flow(), repair(), do_repair(), deliver_order(), go_map(), refresh_world(), shot(), wait().
## Developer options (after `--`): --lang=xx  --shot=<id> --out=<dir>  --test=res://tests/x.gd

const Kit := preload("res://scripts/screens/screen_kit.gd")
const Tutorial := preload("res://scripts/tutorial.gd")

const LANGS := ["ru", "en", "uk", "es", "pt_BR", "de", "fr", "tr", "pl", "zh_CN", "ja", "ko"]
const LANG_NAMES := {"ru": "Русский", "en": "English", "uk": "Українська", "es": "Español", "pt_BR": "Português",
	"de": "Deutsch", "fr": "Français", "tr": "Türkçe", "pl": "Polski", "zh_CN": "中文", "ja": "日本語", "ko": "한국어"}
const PANELS := {"bench": "res://scripts/panels/bench.gd", "map": "res://scripts/panels/map.gd", "inventory": "res://scripts/panels/inventory.gd",
	"workshop": "res://scripts/panels/workshop.gd", "settings": "res://scripts/panels/settings.gd", "tasks": "res://scripts/panels/tasks.gd",
	"phone": "res://scripts/phone.gd"}
const METHOD_SCRIPTS := {"gpu_service": "gpusvc", "psu_service": "psusvc", "chip": "chipswap", "smd": "solder",
	"caps": "solder", "conn": "solder", "bga": "solder", "fan": "service", "contacts": "service", "pins": "service",
	"cmos": "service", "battery": "service", "flash": "service"}
const DOCK := [["map", "map", "SH_DOCK_MAP"], ["bench", "wrench", "SH_DOCK_BENCH"], ["phone", "smartphone", "SH_DOCK_PHONE"],
	["inventory", "warehouse", "SH_DOCK_STORE"], ["workshop", "trending-up", "SH_DOCK_UPGRADE"]]
const SHELL_CFG := "user://shell.cfg"

var world: Node3D
var hud: Control
var dock: Control
## The 3D flows (flow.gd): start() is static, every job is a new instance in the overlay.
var flow: Script
var overlay: Control
var toasts: VBoxContainer
var current_panel: BasePanel
var current_id := ""
var tooling := false
var out_dir := "user://shots"
## Shell-only memory: messages already read, computers already powered on, haggling attempts.
var shell := {"seen": {}, "powered": {}, "haggle": {}}

var _shot_n := 0
var _backdrop: Control
var _hud_layer: Control
var _dock_layer: Control
var _panel_layer: Control
var _title_layer: Control
var _tutorial: Control
var _next_card: Control
var _goal_card: Control
var _queue: Array = []
var _money_label: Label
var _lv_medal: Control
var _lv_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _day_label: Label
var _time_label: Label
var _badges := {}
var _dock_cards := {}
var _dirty := false
var _autosave := 0.0
var _has_save := false
var _msg_counts := {}
var _quiet := {}      # clients whose news is already on screen (a delivery)
var _toast: Control
var _toast_text := ""
var _toast_kind := ""
var _toast_at := 0
var _toast_tween: Tween
var _view_key := ""   # what the 3D camera was last framed for


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().quit_on_go_back = false
	theme = UI.make_theme()
	var cli_lang := ""
	var shot_id := ""
	var test_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			cli_lang = a.substr(7)
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		if a.begins_with("--shot="):
			shot_id = a.substr(7)
		if a.begins_with("--test="):
			test_path = a.substr(7)
	tooling = shot_id != "" or test_path != ""
	_has_save = Game.load_game()
	if not _has_save:
		Game.settings.lang = _default_lang()
	if cli_lang != "":
		Game.settings.lang = cli_lang
	TranslationServer.set_locale(str(Game.settings.lang))
	_load_shell()
	_build()
	_connect_game()
	_count_messages()
	show_title()
	if shot_id != "":
		await _run_shot(shot_id)
	elif test_path != "":
		await _run_test(test_path)


func _default_lang() -> String:
	var loc := OS.get_locale()
	for l in LANGS:
		if loc == l or loc.begins_with(l + "_"):
			return l
	for l in LANGS:
		if str(l).substr(0, 2) == loc.substr(0, 2):
			return l
	return "en"


# ---------------------------------------------------------------- layout

func _layer() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _build() -> void:
	_make_world()
	if world == null:
		_backdrop = Backdrop.new()
		add_child(_backdrop)
	_hud_layer = _layer()
	_panel_layer = _layer()
	_dock_layer = _layer()
	hud = _hud_layer
	dock = _dock_layer
	_title_layer = _layer()
	overlay = _layer()
	_tutorial = Tutorial.new()
	_tutorial.set("main", self)
	add_child(_tutorial)
	toasts = UI.vbox(8)
	toasts.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toasts.offset_left = 20
	toasts.offset_right = -20
	toasts.offset_top = 124
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toasts)
	_build_chrome()


func _make_world() -> void:
	if ResourceLoader.exists("res://scripts/world.gd"):
		var w_script: Script = load("res://scripts/world.gd")
		if w_script != null and w_script.can_instantiate():
			var w: Variant = w_script.new()
			if w is Node3D:
				world = w
				if "main" in world:
					world.set("main", self)
				add_child(world)
				if world.has_signal("part_tapped"):
					world.connect("part_tapped", _on_part_tapped)
	if world != null and ResourceLoader.exists("res://scripts/flow.gd"):
		var f_script: Script = load("res://scripts/flow.gd")
		if f_script != null and f_script.can_instantiate():
			flow = f_script


func _on_part_tapped(cat: String) -> void:
	if current_id == "bench" and not overlay_busy() and not Kit.sheet_open(current_panel.sheet):
		current_panel.call("open_slot", cat)


## Room under the header that the tutorial card needs (0 when there is no card).
func tip_height() -> float:
	return float(_tutorial.call("slot_height")) if _tutorial != null else 0.0


## Frame the case again (after a zoom, or when a 3D job handed the camera back).
func reframe() -> void:
	_view_key = ""


## The bench sheet covers the lower part of the screen: keep the case in the part that is left.
func _frame_world() -> void:
	if world == null or current_panel == null or not current_panel.is_sheet() or overlay_busy():
		return
	var target: Variant = world.get("_target")
	if not (target is Dictionary) or size.x <= 0.0:
		return
	var top := BasePanel.HEAD_H + tip_height()
	var covered: float = current_panel.sheet_height()
	var open := Kit.sheet_open(current_panel.sheet)
	if open:
		var panel: Control = current_panel.sheet.panel
		covered = maxf(panel.size.y, panel.get_combined_minimum_size().y)
	var room := size.y - covered - top
	var key := "%s/%s/%d" % [current_id, open, int(room)]
	if key != _view_key:
		_view_key = key
		if not open:
			(target as Dictionary).dist = clampf(1.1 * 600.0 / maxf(120.0, room), 1.1, 1.45)
	var shift := size.y * 0.5 - (top + size.y - covered) * 0.5
	(target as Dictionary).v_off = float(target.dist) * (0.02 - shift * 0.5735 / size.x)


func _build_chrome() -> void:
	UI.clear(_hud_layer)
	UI.clear(_dock_layer)
	_badges.clear()
	_dock_cards.clear()
	_hud_layer.add_child(_build_hud())
	_next_card = BasePanel.tap_card(func(): _run_next(), UI.CARD, 14, 24)
	_next_card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_next_card.offset_left = 14
	_next_card.offset_right = -14
	_next_card.offset_bottom = -(BasePanel.DOCK_H + 4.0)
	_next_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_next_card.add_to_group("tut:next")
	_hud_layer.add_child(_next_card)
	_goal_card = BasePanel.tap_card(func(): open_panel("tasks"), UI.CARD, 10, 22)
	_goal_card.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_goal_card.offset_left = 14
	_goal_card.offset_right = -14
	_goal_card.offset_top = 112
	_goal_card.add_to_group("tut:goal")
	_hud_layer.add_child(_goal_card)
	_dock_layer.add_child(_build_dock())
	_refresh()
	_apply_view()


func _build_hud() -> Control:
	var h := UI.hbox(10)
	h.set_anchors_preset(Control.PRESET_TOP_WIDE)
	h.offset_left = 14
	h.offset_right = -14
	h.offset_top = 14
	var level := PanelContainer.new()
	level.add_theme_stylebox_override("panel", UI.box(UI.CARD, 22, 8))
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(level)
	var lh := UI.hbox(10)
	level.add_child(lh)
	_lv_medal = Control.new()
	_lv_medal.custom_minimum_size = Vector2(64, 64)
	_lv_medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lv_medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lv_medal.draw.connect(_draw_medal)
	lh.add_child(_lv_medal)
	var xv := UI.vbox(3)
	xv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xv.alignment = BoxContainer.ALIGNMENT_CENTER
	lh.add_child(xv)
	_lv_label = UI.label("", 18, UI.TEXT, false, UI.font_bold)
	_lv_label.clip_text = true
	xv.add_child(_lv_label)
	_xp_bar = UI.bar(0.0, UI.ACCENT, 10)
	xv.add_child(_xp_bar)
	_xp_label = UI.label("", 17, UI.MUTED)
	_xp_label.clip_text = true
	xv.add_child(_xp_label)
	var money := BasePanel.money_pill(Game.money, 24)
	money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_money_label = money.get_meta("label")
	h.add_child(money)
	var day_btn := BasePanel.tap_card(func(): _ask_end_day(), UI.CARD, 8, 22)
	day_btn.custom_minimum_size = Vector2(100, 80)
	day_btn.add_to_group("tut:day")
	var dv := UI.vbox(0)
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	day_btn.add_child(dv)
	_day_label = UI.label("", 17, UI.MUTED, false, UI.font_bold)
	_day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_day_label)
	_time_label = UI.label("", 24, UI.TEXT, false, UI.font_bold)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_time_label)
	h.add_child(day_btn)
	var gear := UI.icon_button("settings", func(): open_panel("settings"), UI.CARD, 80, UI.TEXT)
	h.add_child(gear)
	return h


func _draw_medal() -> void:
	var mid := _lv_medal.size * 0.5
	_lv_medal.draw_circle(mid, 30.0, UI.CARD2)
	_lv_medal.draw_arc(mid, 28.0, 0.0, TAU, 40, Color(UI.ACCENT, 0.55), 3.0, true)
	var s := str(Game.level)
	var w := UI.font_title.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	_lv_medal.draw_string(UI.font_title, mid + Vector2(-w * 0.5, 11.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UI.TEXT)


## Dark bar, plain icons; the open screen is lime.
func _build_dock() -> Control:
	var bar := PanelContainer.new()
	var sb := UI.box(UI.PANEL, 28, 0)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	bar.add_theme_stylebox_override("panel", sb)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -BasePanel.DOCK_H
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var h := UI.hbox(2)
	bar.add_child(h)
	for d in DOCK:
		var id: String = d[0]
		var t := Kit.TapCard.new()
		t.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		t.custom_minimum_size = Vector2(0, 108)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(8)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(v)
		var ic := UI.icon(str(d[1]), UI.MUTED, 40)
		v.add_child(ic)
		var l := UI.label(tr(str(d[2])), 17, UI.MUTED, false, UI.font_bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = 0
		v.add_child(l)
		var badge := Control.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.draw.connect(_draw_badge.bind(badge))
		t.add_child(badge)
		t.set_meta("icon", ic)
		t.set_meta("label", l)
		t.add_to_group("tut:dock_" + id)
		t.tapped.connect(func(): dock_pressed(id))
		h.add_child(t)
		_dock_cards[id] = t
		_badges[id] = badge
	return bar


func _draw_badge(badge: Control) -> void:
	var n: int = badge.get_meta("n", 0)
	if n == 0:
		return
	var p := Vector2(badge.size.x * 0.5 + 22.0, 20.0)
	badge.draw_circle(p, 16.0, UI.PANEL)
	badge.draw_circle(p, 13.0, UI.ACCENT)
	var s := "!" if n < 0 else str(mini(n, 9))
	var w := UI.font_title.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	badge.draw_string(UI.font_title, p + Vector2(-w * 0.5, 6.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.ink(UI.ACCENT))


# ---------------------------------------------------------------- refresh

func _mark(_a: Variant = null, _b: Variant = null) -> void:
	_dirty = true


func _refresh() -> void:
	_dirty = false
	if _money_label == null:
		return
	_money_label.text = UI.money(Game.money)
	_lv_label.text = tr("SH_LEVEL").format({"n": Game.level})
	var need := _xp_need()
	_xp_bar.value = clampf(float(Game.xp) / maxf(1.0, need), 0.0, 1.0)
	_xp_label.text = "%d/%d XP" % [Game.xp, need]
	_lv_medal.queue_redraw()
	_day_label.text = tr("SH_DAY_N").format({"n": Game.day})
	_time_label.text = BasePanel.clock(Game.minute)
	_update_badges()
	_update_next()
	_update_goal()
	if _backdrop:
		_backdrop.queue_redraw()
	for id in _dock_cards:
		var tint: Color = UI.GREEN if id == current_id else UI.MUTED
		var card: Control = _dock_cards[id]
		(card.get_meta("icon") as CanvasItem).modulate = tint
		(card.get_meta("label") as Label).add_theme_color_override("font_color", tint)


func _xp_need() -> int:
	return Game.xp_need()


func _update_badges() -> void:
	var phone := {}
	for o in Game.orders:
		if str(o.get("stage", "")) == "offer":
			phone[o.client] = true
	for c in Game.unread:
		if int(Game.unread[c]) > 0:
			phone[c] = true
	var bench := 0
	var b := Game.bench()
	if not b.is_empty() and int(b.get("order", -1)) >= 0:
		var o: Dictionary = Game.find_order(int(b.order))
		if not o.is_empty() and Game.can_deliver(o, b):
			bench = -1
	for id in _badges:
		var n := 0
		if id == "phone":
			n = phone.size()
		elif id == "bench":
			n = bench
		var ctl: Control = _badges[id]
		ctl.set_meta("n", n)
		ctl.queue_redraw()


func unread(client: String) -> int:
	return int(Game.unread.get(client, 0))


func mark_read(client: String) -> void:
	Game.mark_read(client)


## The computer's state as the advisor compares it (see Tutorial.pc_sig).
func tutorial_sig(pc: Dictionary) -> String:
	return Tutorial.pc_sig(pc)


## The goal of the moment and what can be collected, under the header of the room.
func _update_goal() -> void:
	if _goal_card == null:
		return
	UI.clear(_goal_card)
	_goal_card.visible = not _tutorial.call("active")
	if not _goal_card.visible:
		return
	var q := Game.quest()
	var ready := 1 if Game.gift_ready() > 0 else 0
	for b in Game.boxes:
		ready += int(Game.boxes[b])
	for t in Game.daily_tasks():
		ready += 1 if t.done and not t.claimed else 0
	var h := UI.hbox(12)
	_goal_card.add_child(h)
	h.add_child(BasePanel.disc("target", UI.ACCENT, 60))
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var l := UI.label(tr(str(q.title)) if not q.is_empty() else tr("PT_TASKS"), 20, UI.TEXT, false, UI.font_bold)
	l.clip_text = true
	v.add_child(l)
	if not q.is_empty():
		v.add_child(UI.bar(1.0 if q.done else clampf(float(q.value) / maxf(1.0, float(q.goal)), 0.0, 1.0), UI.GREEN, 10))
		ready += 1 if q.done else 0
	if ready > 0:
		var g := UI.badge(str(ready), UI.GREEN, 20, "gift")
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(g)
	else:
		h.add_child(UI.icon("chevron-right", UI.MUTED, 32))


func _update_next() -> void:
	if _next_card == null:
		return
	var a: Dictionary = Tutorial.advice(self)
	UI.clear(_next_card)
	_next_card.set_meta("act", a.get("act", Callable()))
	if a.is_empty():
		_next_card.visible = false
		return
	# the tutorial bubble says the same thing, so the card stays out of its way
	_next_card.visible = current_panel == null and not _tutorial.call("active")
	var h := UI.hbox(14)
	_next_card.add_child(h)
	h.add_child(BasePanel.disc(str(a.icon), UI.TEXT, 76))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var t := UI.title(tr(str(a.title)), 23)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(t)
	v.add_child(UI.label(str(a.text), 18, UI.MUTED, true))
	var go := BasePanel.disc("chevron-right", UI.ink(UI.GREEN), 68)
	go.add_theme_stylebox_override("panel", UI.box(UI.GREEN, 22, 0))
	h.add_child(go)


func _run_next() -> void:
	var act: Callable = _next_card.get_meta("act", Callable())
	if act.is_valid():
		act.call()


func _process(d: float) -> void:
	if _dirty:
		_refresh()
	# a sheet opened inside a full panel must cover the dock, not slide under it
	if current_panel != null and is_instance_valid(current_panel) and not overlay_busy():
		_dock_layer.visible = current_panel.with_dock() and not Kit.sheet_open(current_panel.sheet)
		_frame_world()
	toasts.offset_top = _toast_top()
	if not _queue.is_empty() and not overlay_busy() and not title_visible():
		var f: Callable = _queue.pop_front()
		f.call()
	_autosave += d
	if _autosave > 20.0:
		_autosave = 0.0
		_save()


# ---------------------------------------------------------------- panels

func dock_pressed(id: String) -> void:
	if current_id == id:
		close_panel()
	elif id == "map":
		go_map()
	else:
		open_panel(id)


func open_panel(id: String, arg: Variant = null) -> void:
	var p: BasePanel = null
	if PANELS.has(id) and ResourceLoader.exists(PANELS[id]):
		p = load(PANELS[id]).new()
	if p == null:
		toast(tr("SH_SOON"), "info")
		return
	_drop_panel()
	p.main = self
	p.arg = arg
	current_panel = p
	current_id = id
	_panel_layer.add_child(p)
	_apply_view()
	_mark()
	Sfx.play("open")


## Walk to the bench with a part from the storage in the hand.
func bring_to_bench(inst: Dictionary) -> void:
	if Game.bench().is_empty():
		Game.start_build()
		refresh_world()
	open_panel("bench")
	for i in 8:
		await get_tree().process_frame
	if current_id == "bench" and current_panel.get("hands") != null:
		current_panel.hands.bring(inst)


func _drop_panel() -> void:
	if current_panel != null and is_instance_valid(current_panel):
		current_panel.queue_free()
	current_panel = null
	current_id = ""


func close_panel() -> void:
	if current_panel == null:
		return
	_drop_panel()
	_apply_view()
	_refresh()
	_save()


func _apply_view() -> void:
	var sheet := current_panel != null and current_panel.is_sheet()
	if world:
		world.visible = current_panel == null or sheet
		if world.has_method("set_focus"):
			world.call("set_focus", sheet)
		if world.has_method("enable_picking"):
			world.call("enable_picking", sheet)
	if _backdrop:
		_backdrop.set("focus", sheet)
		_backdrop.visible = current_panel == null or sheet
		_backdrop.queue_redraw()
	_hud_layer.visible = current_panel == null
	_dock_layer.visible = current_panel == null or current_panel.with_dock()
	reframe()


func refresh_world() -> void:
	if world and world.has_method("refresh_pc"):
		world.call("refresh_pc")
	if _backdrop:
		_backdrop.queue_redraw()
	_mark()


func go_map() -> void:
	if ResourceLoader.exists("res://scripts/city.gd"):
		var s: Script = load("res://scripts/city.gd")
		var o: Variant = s.new() if s != null and s.can_instantiate() else null
		if o is BasePanel:
			_drop_panel()
			(o as BasePanel).main = self
			current_panel = o
			current_id = "map"
			_panel_layer.add_child(o)
			_apply_view()
			return
		if o is Control:
			push_overlay(o, false, true)
			if "main" in o:
				(o as Control).set("main", self)
			return
	open_panel("map")


func back() -> void:
	if overlay_busy():
		var root: Control = overlay.get_child(overlay.get_child_count() - 1)
		if root.get_meta("closable", false):
			pop_overlay(root)
		else:
			for c in root.get_children():
				if c.has_method("cancel"):
					c.call("cancel")
					break
		return
	if title_visible():
		get_tree().quit()
		return
	if current_panel != null:
		if not current_panel.handle_back():
			close_panel()
		return
	dialog(tr("SH_QUIT_Q"), "", [[tr("SH_QUIT"), func():
		_save()
		get_tree().quit(), UI.DANGER], [tr("SH_STAY"), func(): pass, UI.CARD2]], true, "house")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()
	elif what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		if is_node_ready():
			_save()


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		back()


func _save() -> void:
	if Game.started:
		Game.save_game()
		_save_shell()


func _load_shell() -> void:
	var c := ConfigFile.new()
	if c.load(SHELL_CFG) == OK:
		var s: Variant = c.get_value("s", "state", {})
		if s is Dictionary:
			for k in s:
				shell[k] = s[k]


func _save_shell() -> void:
	var c := ConfigFile.new()
	c.set_value("s", "state", shell)
	c.save(SHELL_CFG)


func _reset_shell() -> void:
	shell = {"seen": {}, "powered": {}, "haggle": {}}
	_save_shell()


# ---------------------------------------------------------------- title and new game

func title_visible() -> bool:
	for c in _title_layer.get_children():
		if not c.is_queued_for_deletion():
			return true
	return false


func show_title() -> void:
	close_panel()
	UI.clear(_title_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var col := UI.vbox(16)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 32
	col.offset_right = -32
	col.offset_top = 56
	col.offset_bottom = -36
	root.add_child(col)
	var t := UI.title("PC Master 2", 64, UI.TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var sub := UI.label(tr("SH_TAGLINE"), 23, UI.MUTED, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var pc_view := PartView.new(_showcase_paths(), 0.22)
	pc_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pc_view.custom_minimum_size.y = 420
	col.add_child(pc_view)
	if _has_save:
		var cont := UI.button(tr("SH_CONTINUE"), func(): enter_game(false), UI.GREEN, 100, 30, "play")
		cont.add_to_group("tut:continue")
		col.add_child(cont)
	var ng := UI.button(tr("SH_NEW_GAME"), func(): _ask_new_game(), UI.CARD2 if _has_save else UI.GREEN, 100 if not _has_save else 88, 28, "sparkles")
	ng.add_to_group("tut:newgame")
	col.add_child(ng)
	var lang := UI.button(str(LANG_NAMES.get(Game.settings.lang, Game.settings.lang)), func(): choose_language(), UI.CARD, 80, 24, "globe")
	col.add_child(lang)
	for c in [t, sub]:
		UI.pop_in(c, 0.05)


## The finest part of every kind: the computer on the title screen.
func _showcase_paths() -> Array:
	var out: Array = []
	for cat in Data.CATS:
		var best := ""
		var score := -1
		for id in Data.shop_ids(cat):
			var p: Dictionary = Data.parts[id]
			var value := int(p.get("price", 0)) + (100000 if p.get("rgb", false) else 0)
			if value > score and PartModels.path(str(id)) != "":
				best = str(id)
				score = value
		if best != "":
			out.append(PartModels.path(best))
	return out


func _ask_new_game() -> void:
	if _has_save:
		dialog(tr("SH_NEW_Q"), tr("SH_NEW_D"), [[tr("SH_NEW_YES"), func(): new_game(), UI.DANGER],
			[tr("CANCEL"), func(): pass, UI.CARD2]], true, "triangle-alert")
	else:
		new_game()


func new_game(with_story := true) -> void:
	var keep: Dictionary = Game.settings.duplicate()
	Game.new_game()
	for k in keep:
		Game.settings[k] = keep[k]
	Game.save_game()
	_has_save = true
	_reset_shell()
	_count_messages()
	enter_game(with_story)


func enter_game(story := false) -> void:
	UI.clear(_title_layer)
	close_panel()
	refresh_world()
	_refresh()
	_apply_view()
	if story:
		_tutorial.call("play_story")


func choose_language() -> void:
	var card := UI.card(UI.PANEL, 18, 28)
	var v := UI.vbox(12)
	card.add_child(v)
	var h := Kit.section(tr("SH_LANGUAGE"), 30)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	var ref := [null]
	for l in LANGS:
		var lang: String = l
		var pick := func():
			pop_overlay(ref[0])
			set_language(lang)
		var b := UI.button(LANG_NAMES[lang], pick, UI.ACCENT if lang == Game.settings.lang else UI.CARD2, 80, 22)
		b.custom_minimum_size.x = 296
		g.add_child(b)
	v.add_child(UI.button(tr("CANCEL"), func(): pop_overlay(ref[0]), UI.CARD2, 80, 22))
	ref[0] = push_overlay(card)
	(ref[0] as Control).set_meta("closable", true)


func set_language(lang: String) -> void:
	Game.settings.lang = lang
	TranslationServer.set_locale(lang)
	_build_chrome()
	if title_visible():
		show_title()
	elif current_panel != null:
		var id := current_id
		var a: Variant = current_panel.arg
		_drop_panel()
		open_panel(id, a)
	_save()


# ---------------------------------------------------------------- game events

func _connect_game() -> void:
	Game.notify.connect(func(t: String, tone := "info"):
		if not Game.sandbox:
			toast(t, tone))
	for s in [Game.changed, Game.inventory_changed, Game.pcs_changed, Game.orders_changed, Game.market_changed, Game.place_changed,
			Game.clock_changed]:
		s.connect(_mark)
	Game.messages_changed.connect(_on_messages)
	Game.day_ended.connect(_on_day_ended)
	Game.level_up.connect(_on_level_up)
	Game.earned.connect(_on_earned)
	Game.xp_gained.connect(_on_xp)


## Remembers how long every chat is.
func _count_messages() -> void:
	_msg_counts.clear()
	for c in Game.threads:
		_msg_counts[c] = (Game.threads[c] as Array).size()


func _on_messages() -> void:
	_mark()
	var news: Array = []
	for c in Game.threads:
		var list: Array = Game.threads[c]
		if list.size() > int(_msg_counts.get(c, 0)) and str(list[-1].get("from", "")) != "me":
			news.append(str(c))
	_count_messages()
	if not Game.started or title_visible():
		return
	# no toast: the phone badge says it; a sound is enough
	for who in news:
		if _quiet.has(who) or (current_panel != null and current_panel.chat != null and current_panel.chat.client == who):
			continue
		Sfx.play("msg")
		break


func _on_day_ended(summary: Variant) -> void:
	var d: Dictionary = summary if summary is Dictionary else {}
	var lines: Array = [tr("SH_DAY_INCOME").format({"v": UI.money(int(d.get("income", 0)))}),
		tr("SH_DAY_SPENT").format({"v": UI.money(int(d.get("spent", 0)))})]
	if int(d.get("rent", 0)) > 0:
		lines.append(tr("SH_DAY_RENT").format({"v": UI.money(int(d.rent))}))
	var arrived: Array = d.get("arrived", [])
	if not arrived.is_empty():
		lines.append(tr("SH_DAY_ARRIVED").format({"n": arrived.size()}))
	var failed: Array = d.get("failed", [])
	if not failed.is_empty():
		lines.append(tr("SH_DAY_FAILED").format({"names": ", ".join(failed.map(func(c): return BasePanel.who(str(c))))}))
	var sold: Array = d.get("sold", [])
	if not sold.is_empty():
		lines.append(tr("PT_SOLD").format({"list": ", ".join(sold.map(func(i): return Data.short_name(str(i))))}))
	for w in d.get("workers", []):
		lines.append(tr(str(w.text_key)).format(w.args))
	if int(d.get("offers", 0)) > 0:
		lines.append(tr("SH_DAY_OFFERS").format({"n": int(d.offers)}))
	var event := str(d.get("event", ""))
	if event != "":
		var key := "SH_EVENT_" + event.to_upper()
		if String(TranslationServer.translate(key)) != key:
			lines.append(tr(key))
	_queue.append(func(): dialog(tr("SH_DAY_DONE").format({"n": Game.day - 1}), "\n".join(lines),
		[[tr("SH_WAKE"), func(): pass, UI.GREEN]], true, "sun"))
	_mark()


func _on_level_up(level: Variant) -> void:
	_queue.append(func():
		var text := tr("SH_LEVEL_UP_D")
		var places: Array = []
		for id in Data.PLACES:
			if int(Data.PLACES[id].get("lvl", 1)) == int(level):
				places.append(BasePanel.place_name(str(id)))
		if not places.is_empty():
			text += "\n" + tr("SH_UNLOCKED").format({"list": ", ".join(places)})
		dialog(tr("SH_LEVEL_UP").format({"n": level}), text, [[tr("SH_GREAT"), func(): pass, UI.GREEN]], true, "trophy")
		Sfx.play("win"))


func _on_earned(amount: Variant) -> void:
	_mark()
	if current_panel == null and not title_visible() and not overlay_busy() and _money_label:
		var p: Control = _money_label.get_parent().get_parent()
		_float_text(p.global_position + Vector2(p.size.x * 0.5, p.size.y + 60), "+" + UI.money(int(amount)), UI.MONEY, 34)


func _on_xp(amount: Variant) -> void:
	_mark()
	if current_panel == null and not title_visible() and not overlay_busy() and _xp_bar:
		_float_text(_xp_bar.global_position + Vector2(_xp_bar.size.x * 0.5, 90), "+%d XP" % int(amount), UI.ACCENT, 28)


## Text that rises over the HUD and fades.
func _float_text(at: Vector2, text: String, color: Color, sz := 34) -> void:
	var l := UI.label(text, sz, color, false, UI.font_title)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", UI.DARK)
	_hud_layer.add_child(l)
	l.position = at - Vector2(UI.font_title.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * 0.5, 0)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", at.y - 96.0, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.55)
	tw.chain().tween_callback(l.queue_free)


func _ask_end_day() -> void:
	dialog(tr("SH_SLEEP_Q"), tr("SH_SLEEP_D"), [[tr("SH_SLEEP"), func(): Game.end_day(), UI.GREEN],
		[tr("CANCEL"), func(): pass, UI.CARD2]], true, "bed")


# ---------------------------------------------------------------- orders

func deliver_order(order: Dictionary, pc: Dictionary) -> void:
	var n: int = Game.reviews.size()
	var who := str(order.get("client", ""))
	var pc_uid: int = int(pc.get("uid", -1))
	_quiet[who] = true
	var pay: int = Game.deliver(order, pc)
	_quiet.erase(who)
	var stars := 0
	if Game.reviews.size() > n:
		stars = int(Game.reviews[-1].get("stars", 0))
	(shell.powered as Dictionary).erase(pc_uid)
	close_panel()
	refresh_world()
	_save()
	Sfx.play("coin")
	Sfx.vibrate(60)
	_celebrate(who, pay, stars)


func _celebrate(who: String, pay: int, stars: int) -> void:
	var card := UI.card(UI.PANEL, 24, 30)
	card.custom_minimum_size.x = 600
	var v := UI.vbox(14)
	card.add_child(v)
	v.add_child(UI.hero_icon("party-popper" if Icons.has("party-popper") else "gift", UI.GOLD, 130))
	var t := Kit.section(tr("SH_DONE_T"), 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var money := UI.title("+" + UI.money(pay), 52, UI.MONEY)
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(money)
	if stars > 0:
		var sr := BasePanel.stars_row(stars, 44)
		sr.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(sr)
	var l := UI.label(tr("SH_DONE_D").format({"name": BasePanel.who(who)}), 21, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var ref := [null]
	var ok := UI.button(tr("SH_GREAT"), func():
		pop_overlay(ref[0])
		_tutorial.call("on_delivered"), UI.GREEN, 92, 28)
	ok.add_to_group("tut:great")
	v.add_child(ok)
	ref[0] = push_overlay(card)
	Kit.confetti(ref[0], Vector2(360, 900), 130, 1.1)
	Sfx.play("win")


# ---------------------------------------------------------------- repairs and 3D flows

func repair(inst: Dictionary) -> void:
	var scope: Script = load("res://scripts/minigames/scope.gd")
	var setup := func(g: Control): g.set("inst", inst)
	run_minigame(scope, setup, func(r: Variant):
		var m := ""
		if r is Dictionary:
			m = str(r.get("method", ""))
		if m != "":
			do_repair(inst, m)
		refresh_world())


func do_repair(inst: Dictionary, method: String) -> void:
	# the first time a short video is offered; the two hardest jobs need the lesson
	var les := Lessons.for_method(method)
	if not les.is_empty() and (Lessons.must(les) or (int(Game.stats.get("delivered", 0)) > 0 and not Lessons.seen(str(les.id)) and Lessons.stars(str(les.id)) == 0 and not shell.seen.has("ls_" + method))):
		var must := Lessons.must(les)
		shell.seen["ls_" + method] = true
		var opts := [[tr("LS_WATCH"), func(): open_panel("phone", {"app": "video", "video": les.id}), UI.GREEN]]
		opts.append([tr("CANCEL"), func(): pass, UI.CARD2] if must else [tr("LS_MYSELF"), func(): do_repair(inst, method), UI.CARD2])
		dialog(tr("LS_OFFER_T"), tr("LS_MUST_D" if must else "LS_OFFER_D").format({"t": Lessons.title(les)}), opts, true, "play")
		return
	var tool: String = Data.FIX_TOOL.get(method, "")
	if tool != "" and not Game.tools.has(tool):
		dialog(tr("SH_NEED_TOOL_T"), tr("SH_NEED_TOOL").format({"t": tr("TOOL_" + tool.to_upper())}),
			[[tr("SH_BUY_TOOL"), func(): open_panel("workshop"), UI.GREEN], [tr("CANCEL"), func(): pass, UI.CARD2]], true, "wrench")
		return
	var path := "res://scripts/minigames/%s.gd" % str(METHOD_SCRIPTS.get(method, "service"))
	var done := func(ok: Variant): _finish_repair(inst, method, bool(ok))
	if ResourceLoader.exists(path):
		var setup := func(g: Control):
			g.set("inst", inst)
			g.set("mode", method)
		run_minigame(load(path), setup, done)
	else:
		var sim := func(g: Control):
			g.set("inst", inst)
			g.set("method", method)
		run_minigame(RubTask, sim, done)


func _finish_repair(inst: Dictionary, method: String, ok: bool) -> void:
	var res: String = Game.apply_repair(inst, method, ok)
	var msg: Array = {"fixed": ["SH_R_FIXED", "good"], "failed": ["SH_R_FAILED", "bad"], "no_help": ["SH_R_NOHELP", "warn"],
		"serviced": ["SH_R_SERVICED", "good"], "nothing": ["SH_R_NOTHING", "info"], "dud": ["SH_R_DUD", "bad"]}.get(res, ["SH_R_NOTHING", "info"])
	if res != "fixed":      # the game announces a successful repair itself
		toast(tr(str(msg[0])), str(msg[1]))
	Sfx.play("win" if res in ["fixed", "serviced"] else ("bad" if res in ["failed", "dud"] else "pop"))
	refresh_world()


## kind: "install" | "remove" | "clean" | "cables" | "repaste" | "os". The 3D flows live in flow.gd; without
## it a short 2D version keeps the game playable. on_done(ok) is called when the work is over.
func start_flow(kind: String, pc: Dictionary, inst: Dictionary = {}, cat: String = "", on_done := Callable()) -> void:
	if flow != null:
		var f: Variant = flow.call("start", self, kind, pc, inst, cat)
		if f is Control and (f as Control).has_signal("done"):
			(f as Control).connect("done", func(ok: Variant = true):
				refresh_world()
				if on_done.is_valid():
					on_done.call(bool(ok)), CONNECT_ONE_SHOT)
		return     # "os": flow opens the desktop, or calls back here with flow = null
	var finish := func(ok: bool):
		refresh_world()
		if on_done.is_valid():
			on_done.call(ok)
	match kind:
		"install":
			var ok := Game.install(pc, inst, BasePanel.done_flags(cat))
			if ok:
				Sfx.play("snap")
				Sfx.vibrate(30)
				toast(tr("SH_INSTALLED").format({"item": Data.short_name(str(inst.id))}), "good")
			finish.call(ok)
		"remove":
			var ok := Game.uninstall(pc, cat)
			if ok:
				Sfx.play("flip")
				toast(tr("SH_REMOVED"), "info")
			finish.call(ok)
		"clean":
			var setup := func(g: Control): g.set("method", "clean")
			run_minigame(RubTask, setup, func(ok: Variant):
				if ok:
					Game.finish_clean(pc)
					toast(tr("SH_CLEANED"), "good")
				finish.call(bool(ok)))
		"repaste":
			Game.set_paste(pc, 0.85)
			toast(tr("SH_PASTED"), "good")
			finish.call(true)
		"cables":
			if Game.cables_missing(pc).is_empty():
				toast(tr("SH_CABLES_OK"), "info")
			else:
				Game.connect_cables(pc, 0.8)
				Sfx.play("snap")
				toast(tr("SH_CABLED"), "good")
			finish.call(true)
		"os":
			_os_dialog(pc, finish)


func _os_dialog(pc: Dictionary, finish: Callable) -> void:
	if not (pc.parts as Dictionary).has("sto"):
		toast(tr("ERR_EMPTY"), "warn")
		return
	var sys: Dictionary = pc.flags.sys
	var buttons: Array = []
	if not sys.get("os", false):
		buttons.append([tr("SH_OS_INSTALL"), func():
			Game.set_sys(pc, "os", true)
			toast(tr("SH_OS_INSTALLED"), "good")
			finish.call(true)])
	if not sys.get("drv", false):
		buttons.append([tr("SH_OS_DRV"), func():
			Game.set_sys(pc, "drv", true)
			toast(tr("SH_OS_DRV_OK"), "good")
			finish.call(true)])
	if int(sys.get("virus", 0)) > 0:
		buttons.append([tr("SH_OS_AV"), func():
			Game.set_sys(pc, "virus", 0)
			toast(tr("SH_OS_AV_OK"), "good")
			finish.call(true)])
	for i in buttons.size():
		buttons[i].append(UI.GREEN if i == 0 else UI.CARD2)
	var text := tr("SH_OS_D") if not buttons.is_empty() else tr("SH_OS_ALL_OK")
	buttons.append([tr("CLOSE"), func(): pass, UI.CARD2])
	dialog(tr("SH_OS_T"), text, buttons, true, "monitor")


# ---------------------------------------------------------------- overlays

func overlay_busy() -> bool:
	for c in overlay.get_children():
		if not c.is_queued_for_deletion():
			return true
	return false


func run_minigame(script: Script, setup: Callable, on_done: Callable) -> Control:
	var g: Control = script.new()
	if "main" in g:
		g.set("main", self)
	setup.call(g)
	Game.paused += 1
	var root := push_overlay(g, false, true)
	g.connect("done", func(result: Variant = null):
		Game.paused = maxi(0, Game.paused - 1)
		pop_overlay(root)
		on_done.call(result), CONNECT_ONE_SHOT)
	return root


func push_overlay(content: Control, dim := true, full := false) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(UI.DARK, 0.72) if dim else (UI.BG if full else Color(0, 0, 0, 0))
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


func dialog(title: String, text: String, buttons: Array, closable := true, icon_name := "") -> Control:
	var card := UI.card(UI.PANEL, 22, 30)
	var v := UI.vbox(14)
	card.add_child(v)
	if icon_name != "":
		v.add_child(UI.hero_icon(icon_name, UI.ACCENT, 112))
	var t := Kit.section(title, 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if text != "":
		var l := UI.label(text, 21, UI.TEXT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var ref := [null]
	var i := 0
	for b in buttons:
		var cb: Callable = b[1]
		var press := func():
			pop_overlay(ref[0])
			if cb.is_valid():
				cb.call()
		var btn := UI.button(str(b[0]), press, b[2] if b.size() > 2 else UI.CARD2, 88, 24)
		btn.add_to_group("tut:dlg%d" % i)
		v.add_child(btn)
		i += 1
	var root := push_overlay(card)
	ref[0] = root
	root.set_meta("closable", closable)
	if closable:
		root.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not card.get_global_rect().has_point(e.global_position):
				pop_overlay(root))
	return root


func toast(text: String, kind := "info") -> void:
	var now := Time.get_ticks_msec()
	if _toast != null and is_instance_valid(_toast) and not _toast.is_queued_for_deletion():
		if text == _toast_text:
			_toast.modulate.a = 1.0
			_toast_timer(_toast)
			UI.bump(_toast, 0.04)
			return
		if _toast_kind in ["bad", "warn"] and kind == "info" and now - _toast_at < 1200:
			return
		toasts.remove_child(_toast)
		_toast.queue_free()
	var col: Color = {"good": UI.GREEN, "bad": UI.DANGER, "warn": UI.WARN}.get(kind, UI.ACCENT)
	var ic: String = {"good": "circle-check", "bad": "triangle-alert", "warn": "triangle-alert"}.get(kind, "info")
	var p := UI.card(UI.CARD2, 14, 22)
	var h := UI.hbox(12)
	p.add_child(h)
	h.add_child(UI.icon(ic, col, 34))
	var l := UI.label(text, 19, UI.TEXT, true, UI.font_bold)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	_no_mouse(p)
	toasts.add_child(p)
	_toast = p
	_toast_text = text
	_toast_kind = kind
	_toast_at = now
	UI.pop_in(p)
	_toast_timer(p)


func _toast_timer(p: Control) -> void:
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = p.create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(p, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(p.queue_free)


## Under the header (under the callout on the bench), above the buttons of a 3D job.
func _toast_top() -> float:
	if overlay_busy():
		return size.y - 250.0
	if current_panel == null:
		return 212.0 if _goal_card != null and _goal_card.visible else 118.0
	return BasePanel.HEAD_H + tip_height() + (74.0 if current_panel.is_sheet() else 4.0)


func _no_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_no_mouse(c)


# ---------------------------------------------------------------- developer harness

func _run_shot(id: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	await wait(0.3)
	if id != "title":
		if not _has_save:
			new_game(false)
		else:
			enter_game(false)
		match id:
			"hub", "home":
				pass
			"shop", "market", "bank", "chats":
				open_panel("phone", {"app": id})
			"story":
				_tutorial.call("play_story")
			"scope", "gpusvc", "psusvc", "chipswap":
				_demo_minigame(id)
			_:
				dock_pressed(id) if id == "map" else open_panel(id)
	await wait(1.2)
	await shot(id)
	get_tree().quit()


func _demo_minigame(id: String) -> void:
	var pid := "Seasonic Focus GX-750" if id == "psusvc" else "NVIDIA GeForce RTX 3070"
	var inst := Game.make_inst(pid, 70, 0.4)
	Game.set_fault(inst, str({"scope": "gpu_vram", "gpusvc": "gpu_paste", "psusvc": "psu_fan", "chipswap": "gpu_dead"}[id]))
	run_minigame(load("res://scripts/minigames/%s.gd" % id), func(g: Control): g.set("inst", inst), func(_r: Variant): pass)


func _run_test(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var t: Variant = load(path).new()
	await t.run(self)
	get_tree().quit()


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot_n += 1
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("%02d_%s.png" % [_shot_n, name]))
	# undrawn frames are quick: tests draw only for screenshots (needs --fixed-fps 60)
	RenderingServer.render_loop_enabled = not tooling


func wait(sec: float) -> void:
	if tooling:
		RenderingServer.render_loop_enabled = false
	await get_tree().create_timer(sec).timeout


# ---------------------------------------------------------------- inner classes

## A short finger task for repairs without their own minigame: the part on a mat, rub the grime off.
## Oxidised contacts are shown up close: the edge of the module with its gold fingers.
class RubTask extends Control:
	signal done(result)
	const MAT := Rect2(30, 250, 660, 780)
	const FINGER := 56.0
	var inst: Dictionary = {}
	var method := "contacts"
	var progress := 0.0
	var _down := false
	var _last := Vector2.ZERO
	var _at := Vector2(-200, -200)
	var _bar: ProgressBar
	var _hint: Label
	var _paint: Control
	var _spots: Array = []     # {p, r, a (how much grime is left)}
	var _sparks: Array = []
	var _done := false

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var bg := ColorRect.new()
		bg.color = UI.BG
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(bg)
		var mat := Panel.new()
		mat.add_theme_stylebox_override("panel", UI.box(UI.CARD, 36, 0))
		mat.position = MAT.position
		mat.size = MAT.size
		mat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mat)
		var id := str(inst.get("id", ""))
		if Data.parts.has(id):
			var view := PartView.new([PartModels.path(id)])
			view.position = MAT.position + Vector2(20, 20)
			view.size = Vector2(MAT.size.x - 40, 280 if method == "contacts" else MAT.size.y - 40)
			add_child(view)
		_paint = Control.new()
		_paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_paint.draw.connect(_draw_paint)
		add_child(_paint)
		var top := UI.mg_header(self)
		var h := UI.hbox(12)
		h.add_child(UI.icon(str(Data.METHOD_ICONS.get(method, "wind")), UI.ACCENT, 40))
		var key := "SH_TASK_" + method.to_upper()
		var title := str(TranslationServer.translate(key))
		if title == key:
			title = str(TranslationServer.translate("SH_TASK_OTHER"))
		var tl := UI.title(title, 26)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tl)
		top.add_child(h)
		_hint = UI.label(tr("SH_RUB_HINT"), 19, UI.MUTED, true)
		top.add_child(_hint)
		_bar = UI.bar(0.0, UI.GREEN, 18)
		top.add_child(_bar)
		var close := UI.button(tr("CANCEL"), func(): _finish(false), UI.CARD2, 84, 24, "x")
		close.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		close.offset_left = 150
		close.offset_right = -150
		close.offset_bottom = -30
		close.grow_vertical = Control.GROW_DIRECTION_BEGIN
		add_child(close)
		_scatter()

	func _scatter() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(inst.get("u", 0)) + method)
		var area := Rect2(100, 752, 520, 110) if method == "contacts" else Rect2(170, 470, 380, 360)
		for i in 44:
			var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			_spots.append({"p": p, "r": rng.randf_range(9.0, 22.0), "a": 1.0})

	func _draw_paint() -> void:
		if method == "contacts":
			_draw_edge()
		for s in _spots:
			var a := float(s.a)
			if a <= 0.02:
				continue
			var p: Vector2 = s.p
			var r := float(s.r)
			_paint.draw_circle(p, r, Color(0.31, 0.33, 0.19, 0.82 * a))
			_paint.draw_circle(p + Vector2(r * 0.45, -r * 0.25), r * 0.6, Color(0.19, 0.22, 0.14, 0.75 * a))
			_paint.draw_circle(p + Vector2(-r * 0.4, r * 0.35), r * 0.35, Color(0.45, 0.36, 0.18, 0.6 * a))
		for s in _sparks:
			var t := float(s.t)
			var p: Vector2 = s.p
			_paint.draw_line(p - Vector2(9, 0) * t, p + Vector2(9, 0) * t, Color(1, 1, 1, t), 3.0)
			_paint.draw_line(p - Vector2(0, 9) * t, p + Vector2(0, 9) * t, Color(1, 1, 1, t), 3.0)
		if _down and not _done:
			_paint.draw_circle(_at, FINGER, Color(1, 1, 1, 0.07))
			_paint.draw_arc(_at, FINGER, 0.0, TAU, 40, Color(UI.ACCENT, 0.55), 3.0, true)

	## The bottom edge of the module: board, chips, the gold fingers and the key notch.
	func _draw_edge() -> void:
		_paint.draw_style_box(UI.box(Color("1f5a42"), 14, 0), Rect2(70, 560, 580, 310))
		for i in 4:
			var chip := Rect2(96 + i * 138, 590, 114, 112)
			_paint.draw_style_box(UI.box(Color("181b1f"), 8, 0), chip)
			_paint.draw_circle(chip.position + Vector2(14, 14), 4.0, Color(1, 1, 1, 0.25))
		for i in 36:
			if i == 17 or i == 18:
				continue
			var x := 92.0 + i * 15.0
			_paint.draw_rect(Rect2(x, 752, 10, 110), Color("e2b64c"))
			_paint.draw_rect(Rect2(x + 2, 756, 2.5, 102), Color(1, 0.95, 0.76, 0.75))
		_paint.draw_rect(Rect2(92 + 17 * 15.0 - 2, 808, 34, 64), UI.CARD)

	func _gui_input(e: InputEvent) -> void:
		if _done:
			return
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_down = e.pressed
			_last = e.position
			_at = e.position
			_paint.queue_redraw()
		elif e is InputEventMouseMotion and _down:
			_wipe(_last, e.position)
			_last = e.position
			_at = e.position
			_paint.queue_redraw()

	func _wipe(a: Vector2, b: Vector2) -> void:
		var d := a.distance_to(b)
		var steps := int(d / 18.0) + 1
		var hit := false
		for k in steps:
			var p := a.lerp(b, float(k + 1) / steps)
			for s in _spots:
				if float(s.a) > 0.0 and p.distance_to(s.p) < FINGER + float(s.r) * 0.5:
					s.a = maxf(0.0, float(s.a) - maxf(d / steps, 6.0) / 70.0)
					hit = true
					if float(s.a) == 0.0 and randf() < 0.35:
						_sparks.append({"p": s.p, "t": 1.0})
		var left := 0.0
		for s in _spots:
			left += float(s.a)
		progress = 1.0 - left / maxf(1.0, _spots.size())
		_bar.value = progress
		if hit and randf() < 0.08:
			Sfx.vibrate(10)
		if progress >= 0.9:
			_win()

	func _process(d: float) -> void:
		if _sparks.is_empty():
			return
		for s in _sparks:
			s.t = float(s.t) - d * 2.2
		_sparks = _sparks.filter(func(s): return float(s.t) > 0.0)
		_paint.queue_redraw()

	func _win() -> void:
		if _done:
			return
		_done = true
		_down = false
		for s in _spots:
			if float(s.a) > 0.0:
				_sparks.append({"p": s.p, "t": 1.0})
			s.a = 0.0
		_bar.value = 1.0
		_hint.text = tr("SH_RUB_DONE")
		_paint.queue_redraw()
		Sfx.play("win")
		Sfx.vibrate(40)
		UI.bump(_bar)
		get_tree().create_timer(0.7).timeout.connect(func(): _finish(true))

	func _finish(ok: bool) -> void:
		done.emit(ok)


## Real 3D models in a little scene of their own (the title screen, repair close-ups). Parts are modelled in
## case coordinates, so several of them make a whole computer; the side panel stays off.
class PartView extends Control:
	var paths: Array = []
	var sway := 0.0
	var _cam: Camera3D
	var _pivot: Node3D
	var _half := Vector2.ZERO
	var _t := 0.0

	func _init(model_paths: Array = [], sway_angle := 0.0) -> void:
		paths = model_paths
		sway = sway_angle
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		var box := SubViewportContainer.new()
		box.stretch = true
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(box)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		box.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("aeb8b6")
		env.ambient_light_energy = 0.55
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		for l in [[Vector3(-40, 30, 0), Color("fff4e2"), 0.85], [Vector3(-15, -60, 0), Color("bcd2ff"), 0.3], [Vector3(-25, 150, 0), Color("d9ff7a"), 0.35]]:
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = l[0]
			sun.light_color = l[1]
			sun.light_energy = l[2]
			vp.add_child(sun)
		_pivot = Node3D.new()
		vp.add_child(_pivot)
		var holder := Node3D.new()
		_pivot.add_child(holder)
		var bounds := AABB()
		var empty := true
		for p in paths:
			if str(p) == "" or not ResourceLoader.exists(str(p)):
				continue
			var n: Node3D = (load(str(p)) as PackedScene).instantiate()
			holder.add_child(n)
			for side in n.find_children("PANEL*", "Node3D", true, false):
				(side as Node3D).visible = false
			for m in n.find_children("*", "MeshInstance3D", true, false):
				var mi := m as MeshInstance3D
				if not mi.is_visible_in_tree():
					continue
				var box3 := mi.global_transform * mi.get_aabb()
				bounds = box3 if empty else bounds.merge(box3)
				empty = false
		if empty:
			return
		holder.position = -bounds.get_center()
		_cam = Camera3D.new()
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.near = 0.05
		_cam.far = 20.0
		vp.add_child(_cam)
		_cam.look_at_from_position(Vector3(0.62, 0.42, 1.0).normalized() * 4.0, Vector3.ZERO)
		var inv := _cam.global_transform.basis.inverse()
		for i in 8:
			var c := inv * (bounds.get_endpoint(i) - bounds.get_center())
			_half = Vector2(maxf(_half.x, absf(c.x)), maxf(_half.y, absf(c.y)))
		resized.connect(_fit)
		_fit()
		set_process(sway > 0.0)

	func _fit() -> void:
		if _cam == null or size.y < 2.0:
			return
		var aspect := maxf(0.2, size.x / size.y)
		_cam.size = maxf(_half.y, _half.x / aspect) * 2.0 * (1.08 if sway == 0.0 else 1.16)

	func _process(d: float) -> void:
		if _pivot and sway > 0.0 and is_visible_in_tree():
			_t += d
			_pivot.rotation.y = sin(_t * 0.55) * sway


## Shown behind the home screen and the bench when the 3D world module is not available: a plain dark bench.
class Backdrop extends Control:
	var focus := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var floor_y := 560.0 if focus else size.y * 0.66
		draw_rect(Rect2(Vector2.ZERO, size), UI.BG)
		draw_rect(Rect2(0, floor_y, size.x, size.y - floor_y), UI.PANEL)
		draw_rect(Rect2(0, floor_y, size.x, 8), UI.CARD2)
		if Game.bench().is_empty():
			return
		var case_part: Dictionary = (Game.bench().parts as Dictionary).get("case", {})
		var path: String = PartModels.thumb(str(case_part.get("id", ""))) if not case_part.is_empty() else ""
		if path != "":
			draw_texture_rect(load(path), Rect2(size.x * 0.5 - 180, floor_y - 350, 360, 360), false)
