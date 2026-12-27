extends BasePanel
## Settings: language, sound, vibration, hints and a fresh start.


func title() -> String:
	return "SH_SETTINGS"


func accent() -> Color:
	return Color("5d6b8c")


func watch() -> Array:
	return []


func build() -> void:
	body.add_child(_row("globe", tr("SH_LANGUAGE"), str(main.LANG_NAMES.get(Game.settings.lang, Game.settings.lang)),
		func(): main.choose_language()))
	body.add_child(_toggle("volume-2" if Game.settings.get("sound", true) else "volume-x", tr("SH_SOUND"), "sound"))
	body.add_child(_toggle("smartphone", tr("SH_VIBRO"), "vibro"))
	if not main.shell.get("tut_done", false):
		body.add_child(_row("graduation-cap", tr("SH_HINTS_OFF"), "", func():
			main.shell["tut_done"] = true
			Sfx.play("pop")
			mark_dirty()))
	var reset := UI.button(tr("SH_NEW_GAME"), func(): main._ask_new_game(), UI.CARD, 88, 24, "triangle-alert")
	body.add_child(reset)


func _row(icon_name: String, label: String, value: String, cb: Callable) -> Control:
	var t := tap_card(cb, UI.CARD, 14, 22)
	t.custom_minimum_size.y = 96
	var h := UI.hbox(14)
	t.add_child(h)
	h.add_child(disc(icon_name, UI.ACCENT, 64))
	var l := wrap_label(label, 22, UI.TEXT, true)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	if value != "":
		var val := UI.label(value, 20, UI.MUTED, false, UI.font_bold)
		val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(val)
	h.add_child(UI.icon("chevron-right", UI.MUTED, 32))
	return t


func _toggle(icon_name: String, label: String, key: String) -> Control:
	var on: bool = Game.settings.get(key, true)
	var t := tap_card(func():
		Game.settings[key] = not on
		Game.save_game()
		Sfx.play("pop")
		Sfx.vibrate(30)
		mark_dirty(), UI.CARD, 14, 22)
	t.custom_minimum_size.y = 96
	var h := UI.hbox(14)
	t.add_child(h)
	h.add_child(disc(icon_name, UI.GREEN if on else UI.MUTED, 64))
	var l := wrap_label(label, 22, UI.TEXT, true)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	var state := UI.badge(tr("SH_ON") if on else tr("SH_OFF"), UI.GREEN if on else UI.MUTED, 20, "circle-check" if on else "ban")
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(state)
	return t
