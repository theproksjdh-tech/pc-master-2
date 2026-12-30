extends BasePanel
## Goals and today's tasks, gifts and boxes of old hardware, and the ranking of the town's repairers.

const Loot := preload("res://scripts/loot.gd")

## 0 tasks, 1 gifts and boxes, 2 ranking
var tab := 0


func title() -> String:
	return "PT_TASKS"


func watch() -> Array:
	return [Game.changed, Game.quest_changed]


func build() -> void:
	if arg is Dictionary and arg.has("tab"):
		tab = int(arg.tab)
		arg = null
	top.add_child(tabs([["PT_TASKS", "target"], ["PT_BOXES", "gift"], ["PT_RATING", "trophy"]], tab, func(i: int):
		tab = i
		scroller.scroll_vertical = 0
		mark_dirty()))
	match tab:
		0: _build_tasks()
		1: _build_boxes()
		_: _build_rating()


# ---------------------------------------------------------------- tasks

func _build_tasks() -> void:
	body.add_child(section(tr("PT_GOAL")))
	var q := Game.quest()
	if q.is_empty():
		body.add_child(state_line({"text": tr("PT_ALL_DONE"), "color": UI.GREEN, "icon": "trophy"}, 21))
	else:
		body.add_child(_task_card(q, tr(str(q.desc)), true, func(): return Game.claim_quest()))
	body.add_child(section(tr("PT_TODAY")))
	var list := Game.daily_tasks()
	for i in list.size():
		var n: int = i
		body.add_child(_task_card(list[i], "", false, func(): return Game.claim_daily(n)))


func _task_card(t: Dictionary, about: String, big: bool, claim: Callable) -> Control:
	var taken: bool = t.get("claimed", false)
	var card := UI.card(UI.CARD, 16, 22)
	var v := UI.vbox(12)
	card.add_child(v)
	var h := UI.hbox(14)
	v.add_child(h)
	h.add_child(disc("check" if t.done else "target", UI.GREEN if t.done else UI.ACCENT, 84 if big else 68))
	var tv := UI.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(wrap_label(tr(str(t.title)), 25 if big else 21, UI.TEXT, true))
	if about != "":
		tv.add_child(wrap_label(about, 19, UI.MUTED))
	var rew := UI.label("+" + UI.money(int(t.money)), 24, UI.MONEY, false, UI.font_bold)
	rew.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(rew)
	if taken:
		card.modulate.a = 0.55
	elif t.done:
		var b := UI.button(tr("CLAIM"), func():
			if claim.call():
				Sfx.play("coin")
				mark_dirty(), UI.GREEN, 84, 24, "gift")
		b.add_to_group("tut:claim")
		v.add_child(b)
	elif str(t.get("id", "")) != "debt":
		var ph := UI.hbox(12)
		v.add_child(ph)
		var bar := UI.bar(clampf(float(t.value) / maxf(1.0, float(t.goal)), 0.0, 1.0), UI.ACCENT, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ph.add_child(bar)
		ph.add_child(UI.label("%d / %d" % [int(t.value), int(t.goal)], 19, UI.MUTED, false, UI.font_bold))
	return card


# ---------------------------------------------------------------- gifts and boxes

func _build_boxes() -> void:
	body.add_child(section(tr("DAILY_TITLE")))
	var ready: int = Game.gift_ready()
	var today: int = ready if ready > 0 else (int(Game.gifts.row) - 1) % 7 + 1
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for i in 7:
		grid.add_child(_gift_cell(i + 1, today, ready > 0))
	body.add_child(grid)
	if ready > 0:
		var b := UI.button(tr("CLAIM"), func():
			var g := Game.take_gift()
			if g.is_empty():
				return
			Sfx.play("win")
			Kit.confetti(main, main.size * Vector2(0.5, 0.4))
			mark_dirty(), UI.GREEN, 92, 26, "gift")
		b.add_to_group("tut:gift")
		body.add_child(b)
	else:
		body.add_child(state_line({"text": tr("PT_TOMORROW"), "color": UI.MUTED, "icon": "clock"}, 20))
	body.add_child(section(tr("PT_BOXES")))
	body.add_child(wrap_label(tr("BOXES_HINT"), 19, UI.MUTED))
	for kind in Data.BOXES:
		body.add_child(_box_card(str(kind)))


func _gift_cell(n: int, today: int, ready: bool) -> Control:
	var g: Dictionary = Data.GIFTS[n - 1]
	var now := n == today and ready
	var past := n < today or (n == today and not ready)
	var card := UI.card(UI.ACCENT if now else UI.CARD, 8, 18)
	card.custom_minimum_size = Vector2(0, 148)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var ink: Color = UI.ink(UI.ACCENT) if now else UI.MUTED
	var l := UI.label(tr("SH_DAY_N").format({"n": n}), 16, ink, false, UI.font_bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if g.has("box"):
		v.add_child(Loot.picture(str(g.box), 84))
	else:
		v.add_child(UI.icon("coins", ink if now else UI.MONEY, 44))
		var m := UI.label(UI.money(int(g.money)), 21, UI.ink(UI.ACCENT) if now else UI.TEXT, false, UI.font_bold)
		m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(m)
	if past:
		v.modulate.a = 0.35
		var c := UI.icon("check", UI.GREEN, 52)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.add_child(c)
	return card


func _box_card(kind: String) -> Control:
	var info: Dictionary = Data.BOXES[kind]
	var have := int(Game.boxes.get(kind, 0))
	var card := UI.card(UI.CARD, 14, 22)
	var h := UI.hbox(14)
	card.add_child(h)
	h.add_child(Loot.picture(kind, 164))
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(wrap_label(tr("BOX_" + kind.to_upper()), 23, UI.TEXT, true))
	v.add_child(wrap_label(tr("BOX_ITEMS").format({"n": int(info.n)}), 18, UI.MUTED))
	if have > 0:
		v.add_child(state_line({"text": tr("PT_HAVE").format({"n": have}), "color": UI.GREEN, "icon": "package-open"}, 19))
		var o := UI.button(tr("PT_OPEN"), func(): open_box(kind), UI.GREEN, 80, 23, "package-open")
		o.add_to_group("tut:open_box")
		v.add_child(o)
	else:
		var b := UI.button(UI.money(int(info.price)), func():
			if Game.buy_box(kind):
				Sfx.play("coin")
			else:
				Sfx.play("bad")
			mark_dirty(), UI.CARD2, 80, 23, "shopping-cart")
		b.disabled = Game.money < int(info.price)
		b.add_to_group("tut:buy_box_" + kind)
		v.add_child(b)
	return card


func open_box(kind: String) -> void:
	main.run_minigame(Loot, func(g): g.kind = kind, func(_r): mark_dirty())


# ---------------------------------------------------------------- ranking

func _build_rating() -> void:
	var rows := Game.ranking()
	var place := 0
	for i in rows.size():
		if rows[i].me:
			place = i
	var card := UI.card(UI.CARD, 18, 24)
	var v := UI.vbox(6)
	card.add_child(v)
	v.add_child(UI.hero_icon("trophy", UI.GOLD, 110))
	var t := Kit.section(tr("RATING_PLACE").format({"n": place + 1, "total": rows.size()}), 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var next := tr("RATING_TOP")
	if place > 0:
		next = tr("RATING_NEXT").format({"name": rows[place - 1].name, "n": int(rows[place - 1].score) - int(rows[place].score) + 1})
	var l := wrap_label(next, 20, UI.MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	body.add_child(card)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var row := UI.card(UI.ACCENT if r.me else UI.CARD, 12, 18)
		var h := UI.hbox(14)
		row.add_child(h)
		var ink: Color = UI.ink(UI.ACCENT) if r.me else UI.TEXT
		var medal: Color = [UI.GOLD, Color("b9c2c8"), Color("c08552")][i] if i < 3 else UI.MUTED
		var n := UI.label(str(i + 1), 26, ink if r.me else medal, false, UI.font_title)
		n.custom_minimum_size.x = 44
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(n)
		h.add_child(UI.icon("user" if r.me else ("crown" if i == 0 else "wrench"), ink if r.me else medal, 34))
		var nl := UI.label(str(r.name), 22, ink, false, UI.font_bold)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		h.add_child(UI.label(str(int(r.score)), 22, ink, false, UI.font_bold))
		body.add_child(row)
	body.add_child(wrap_label(tr("RATING_HINT"), 19, UI.MUTED))
