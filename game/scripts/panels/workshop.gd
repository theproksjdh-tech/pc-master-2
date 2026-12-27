extends BasePanel
## Upgrades: the workshop itself (a bigger room takes more orders) and the tools on sale. Each card says what
## the thing gives and what it costs; a locked room says which level opens it.


func title() -> String:
	return "SH_DOCK_UPGRADE"


func accent() -> Color:
	return UI.ACCENT_B


func watch() -> Array:
	return [Game.changed]


func build() -> void:
	body.add_child(section(tr("SH_WORKSHOP")))
	body.add_child(_room_card(Game.home, true))
	if Game.home + 1 < Data.ROOMS.size():
		body.add_child(_room_card(Game.home + 1, false))
	body.add_child(section(tr("SH_TOOLS")))
	var tools := Data.TOOLS.duplicate()
	# what can be bought comes first, what is already owned goes to the end
	tools.sort_custom(func(a, b):
		var oa: bool = Game.tools.has(a.id)
		var ob: bool = Game.tools.has(b.id)
		return int(a.price) < int(b.price) if oa == ob else ob)
	for t in tools:
		body.add_child(_tool_card(t))


func _room_card(level: int, current: bool) -> Control:
	var room: Dictionary = Data.ROOMS[level]
	var card := UI.card(UI.CARD if current else Color("eef0ff"), 14, 22)
	var v := UI.vbox(10)
	card.add_child(v)
	var h := UI.hbox(12)
	v.add_child(h)
	h.add_child(disc(str(room.get("icon", "house")), UI.ACCENT_B, 72))
	var tv := UI.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(wrap_label(tr(str(room.name)), 22, UI.TEXT, true))
	tv.add_child(wrap_label(tr(str(room.desc)), 17, UI.MUTED))
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 8)
	facts.add_theme_constant_override("v_separation", 6)
	facts.add_child(UI.badge(tr("SH_ORDERS_N").format({"n": int(room.orders)}), UI.ACCENT, 17, "clipboard-list"))
	if int(room.rent) > 0:
		facts.add_child(UI.badge(tr("SH_RENT_N").format({"v": UI.money(int(room.rent))}), UI.WARN, 17, "calendar"))
	v.add_child(facts)
	if current:
		return card
	if Game.level < int(room.lvl):
		v.add_child(state_line({"text": tr("SH_NEEDS_LEVEL").format({"n": int(room.lvl)}), "color": UI.MUTED, "icon": "lock"}, 19))
		return card
	var b := UI.button(tr("SH_EXPAND") + " · " + UI.money(int(room.price)), func():
		if Game.upgrade_room():
			Sfx.play("win")
			Sfx.vibrate(40)
			main.toast(tr("SH_EXPANDED"), "good")
			mark_dirty()
		else:
			Sfx.play("bad"), UI.GREEN, 92, 24, "trending-up")
	b.disabled = Game.money < int(room.price)
	v.add_child(b)
	return card


func _tool_card(info: Dictionary) -> Control:
	var id := str(info.id)
	var owned: bool = Game.tools.has(id)
	var card := UI.card(UI.CARD, 12, 22)
	var h := UI.hbox(12)
	card.add_child(h)
	h.add_child(disc(str(info.icon), UI.GREEN if owned else UI.ACCENT_B, 68))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(tr("TOOL_" + id.to_upper()), 20, UI.TEXT, true))
	v.add_child(wrap_label(tr("TOOL_" + id.to_upper() + "_D"), 17, UI.MUTED))
	if owned:
		var have := UI.badge(tr("SH_OWNED"), UI.GREEN, 17, "circle-check")
		have.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(have)
	else:
		var b := UI.button(UI.money(int(info.price)), func():
			if Game.buy_tool(id):
				Sfx.play("coin")
				Sfx.vibrate(30)
				mark_dirty()
			else:
				Sfx.play("bad"), UI.GREEN, 80, 22, "coins")
		b.custom_minimum_size = Vector2(140, 80)
		b.disabled = Game.money < int(info.price)
		b.add_to_group("tut:buy_" + id)
		h.add_child(b)
	return card
