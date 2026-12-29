extends RefCounted
## The messenger in long languages, a wide phone and a talk with many messages. --test=res://tests/lang_chat_test.gd
func run(m) -> void:
	m.new_game(false)
	Game.clock_speed = 0
	Game.level = 5
	Game.tutorial = 99
	Game.used.append(Game._pc_listing("used", "jackpot"))
	for lang in ["de", "tr", "ja", "zh_CN", "ko", "en"]:
		TranslationServer.set_locale(lang)
		m.open_panel("phone", {"app": "chats"})
		await m.wait(0.5)
		if lang in ["de", "ja"]:
			await m.shot(lang + "_list")
		m.current_panel._open_thread("NM_GALYA")
		await m.wait(0.5)
		m.current_panel.chat.send(m.tr("TK_SUG_WHAT"))
		await m.wait(5)
		await m.shot(lang + "_chat")
	m.open_panel("phone", {"app": "chats", "thread": "NM_GALYA"})
	for i in 40:
		m.current_panel.chat._add("me" if i % 3 == 0 else "client", "Long message number %d with several words to wrap it around" % i)
	await m.wait(0.6)
	var c = m.current_panel.chat
	print("ok: scrolled to the end" if c._scroll.scroll_vertical + c._scroll.size.y >= c._list.size.y - 5 else "FAIL: not at the end")
	await m.shot("long")
	# save and load keep stickers and voices
	c._add_line({"st": "1f525"})
	c._add_line({"vo": "hello there"})
	c._profile()
	await m.wait(0.5)
	await m.shot("profile")
	var back: Dictionary = JSON.parse_string(JSON.stringify(Game.threads))
	print("ok: saved" if str(back.NM_GALYA[-2].st) == "1f525" and str(back.NM_GALYA[-1].kind) == "voice" else "FAIL: lost in the save")
	print("LANG TEST: done")
