extends RefCounted
## Buys a computer by free text, sells one to a buyer, talks to a client. --test=res://tests/chat_test.gd
var m
var fails := 0
func ck(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FAIL: ") + what)
	fails += 0 if ok else 1
func say(t: String) -> void:
	# drawing is off while waiting (needs --fixed-fps)
	RenderingServer.render_loop_enabled = false
	m.current_panel.chat.send(t)
	await m.wait(5.0)
	RenderingServer.render_loop_enabled = true
	await m.wait(0.1)
func run(main) -> void:
	m = main
	m.new_game(false)
	Game.clock_speed = 0
	Game.level = 5
	Game.money = 3000
	await m.wait(0.3)
	m.open_panel("phone", {"app": "chats"})
	await m.wait(0.3)
	await m.shot("chats")
	m.current_panel._open_thread("NM_GALYA")
	await m.wait(0.4)
	await m.shot("client")
	await say("привет, а что с ним?")
	await say("сделаю за 55 долларов")
	await m.shot("client_talk")
	var c = m.current_panel.chat
	c._toggle_stickers()
	await m.wait(0.3)
	await m.shot("stickers")
	c.send_sticker("1f525")
	await m.wait(4.0)
	ck(c._msgs().any(func(x): return str(x.from) == "client" and str(x.get("kind", "")) == "sticker"), "a sticker is answered")
	c._add_line({"vo": "Знаете, я в молодости сама паяла радиоприёмники. Вот это было время!"})
	c.refresh()
	await m.wait(0.4)
	c._listen(c._msgs()[-1])
	await m.wait(1.5)
	await m.shot("voice")
	c._profile()
	await m.wait(0.5)
	await m.shot("profile")
	m.back()
	await m.wait(0.4)
	ck(m.current_panel.chat != null and c._page == null, "back closes the profile only")
	m.back()
	await m.wait(0.5)
	ck(m.current_panel.chat == null and m.current_panel.scroller.is_visible_in_tree(), "back to the list")
	await m.shot("list2")
	Game.used.append(Game._pc_listing("used", "jackpot"))
	Game.used.append(Game._pc_listing("used", "working"))
	m.open_panel("phone", {"app": "market"})
	await m.wait(0.3)
	await m.shot("market")
	var l: Dictionary = Game.used[-2]
	m.current_panel.open_deal(l)
	await m.wait(0.3)
	m.current_panel.chat.send("в каком состоянии?")
	await m.wait(0.3)
	await m.shot("typing")
	await m.wait(4.0)
	await say("давай за %d" % int(l.price * 0.8))
	await say("ну может %d и по рукам" % int(l.price * 0.93))
	await m.shot("seller")
	var pcs: int = Game.pcs.size()
	await say("беру!")
	ck(Game.pcs.size() == pcs + 1, "computer bought by text")
	await m.shot("bought")
	var pc: Dictionary = l.pc
	m.open_panel("phone", {"app": "chats"})
	await m.wait(0.3)
	await m.shot("list3")
	m.open_panel("inventory")
	await m.wait(0.3)
	m.current_panel.sell_pc_sheet(pc)
	await m.wait(0.5)
	await m.shot("sell_sheet")
	Game.list_pc(pc, int(Game.pc_value(pc) * 1.2))
	var s: Dictionary = Game.sales[-1]
	m.open_panel("phone", {"app": "chats", "thread": s.name})
	await m.wait(0.4)
	await say("добрый день, рабочий, могу дать гарантию")
	await say("давай %d" % int(s.max * 0.98))
	await m.shot("buyer")
	var money: int = Game.money
	if s in Game.sales:
		await say("по рукам")
	ck(Game.money > money or not s in Game.sales, "computer sold")
	await m.shot("sold")
	Game.stalls["scrap"] = [Game._pc_listing("scrap", "broken"), Game._pc_listing("scrap", "jackpot")]
	m.open_panel("map", {"place": "scrap"})
	await m.wait(0.5)
	await m.shot("scrap")
	m.current_panel.open_deal(Game.stalls.scrap[1])
	await m.wait(0.3)
	for h in ["look", "power_on", "open_side"]:
		m.current_panel.chat._try(h)
	await m.wait(0.3)
	await m.shot("scrap_look")
	m.back()
	await m.wait(0.3)
	ck(m.current_panel.chat == null, "back to the stalls")
	print("CHAT TEST: ", "PASS" if fails == 0 else "FAIL")
