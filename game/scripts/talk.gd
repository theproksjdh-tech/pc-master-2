class_name Talk
extends RefCounted
## Offline chat: understands prices, haggling, questions, greetings, thanks, rudeness and delays (Russian and
## English in depth, the other languages for the main intents) and answers in character from real game data.
## ctx {kind: "order"|"seller"|"buyer"|"story", order|listing|sale: Dictionary, mem: Dictionary (optional)}.
## reply() applies the deal itself (price, accept, decline, buy, sell) and returns
## {lines: [String, translated], action: ""|"price"|"accept"|"decline"|"counter"|"deadline"|"info", price: int,
## mood: -2..2}. mem is stored in the order/listing/sale when ctx has none, so it is saved with the game.

## Word starts per intent ("=word": whole word only; CJK and Korean match anywhere).
const WORDS := {
	"greet": ["привет", "здрав", "добрый", "доброго", "салют", "=хай", "=hi", "hello", "=hey", "good morning", "good evening", "вітаю", "добрий", "hola", "buenas", "=olá", "=ola", "=oi", "bom dia", "hallo", "guten", "bonjour", "salut", "merhaba", "selam", "cześć", "dzień", "siema", "你好", "您好", "こんにちは", "안녕"],
	"thanks": ["спасиб", "благодар", "thank", "thx", "дякую", "gracias", "obrigad", "danke", "merci", "teşekkür", "dziękuj", "dzięki", "谢谢", "ありがと", "感謝", "감사", "고마"],
	"yes": ["=да", "=ага", "=ок", "=окей", "хорошо", "договорил", "=беру", "берусь", "согласен", "согласна", "по рукам", "идет", "идёт", "давай так", "ладно", "пойдет", "=yes", "=yep", "=ok", "okay", "=deal", "agreed", "=sure", "take it", "i'll take", "accept", "=так", "згода", "=sí", "=si", "vale", "de acuerdo", "=sim", "fechado", "=ja", "einverstanden", "abgemacht", "=oui", "d'accord", "ça marche", "evet", "tamam", "anlaştık", "=tak", "zgoda", "biorę", "好的", "成交", "可以", "はい", "いいよ", "お願い", "=네", "좋아", "콜"],
	"no": ["=нет", "не буду", "не надо", "не интересно", "откаж", "передумал", "=no", "nope", "not interested", "no thanks", "=ні", "=nein", "=non", "hayır", "=nie", "不要", "不行", "いいえ", "やめ", "아니", "안 해"],
	"cheaper": ["дешевле", "скидк", "скинь", "уступ", "подвинь", "поторг", "торг", "дорого", "дороговато", "cheaper", "discount", "lower", "too expensive", "too much", "дешевш", "знижк", "más barato", "rebaja", "desconto", "mais barato", "rabatt", "günstiger", "moins cher", "remise", "indirim", "ucuz", "pahalı", "taniej", "rabat", "drogo", "便宜", "太贵", "安く", "高い", "깎아", "비싸"],
	"raise": ["дороже", "добавь", "добавьте", "накинь", "накиньте", "маловато", "мало", "=more", "raise", "add a bit", "not enough", "дорожч", "замало", "=más", "poco", "=mais", "mehr", "zu wenig", "plus", "pas assez", "daha fazla", "az oldu", "więcej", "za mało", "加点", "太少", "もう少し", "少な", "더 주", "적어"],
	"condition": ["состояни", "работает", "рабоч", "исправ", "сломан", "дефект", "поломк", "что с ним", "майн", "грее", "грел", "проверял", "проверен", "condition", "work", "broken", "defect", "mined", "mining", "tested", "стан", "працю", "estado", "funciona", "roto", "condição", "quebrad", "zustand", "funktioniert", "kaputt", "defekt", "état", "marche", "panne", "durum", "çalışıyor", "bozuk", "stan", "działa", "zepsut", "状态", "好用", "坏", "状態", "動き", "壊れ", "상태", "작동", "고장"],
	"problem": ["что случил", "что не так", "симптом", "проблем", "что с ним", "что с комп", "подробнее", "расскаж", "what happened", "what's wrong", "what is wrong", "problem", "symptom", "tell me more", "що сталося", "qué pasa", "qué le pasa", "o que houve", "o que aconteceu", "was ist los", "was ist passiert", "quel est le problème", "qu'est-ce qui", "ne oldu", "sorun", "co się stało", "problem", "怎么了", "什么问题", "どうし", "症状", "무슨 일", "문제"],
	"why": ["почему прода", "зачем прода", "чего прода", "why sell", "why are you selling", "reason", "чому прода", "por qué vend", "por que vend", "warum verkauf", "pourquoi vend", "neden sat", "dlaczego sprzed", "为什么卖", "なぜ売", "왜 팔"],
	"warranty": ["гаранти", "warranty", "guarantee", "гарантія", "garantía", "garantia", "garantie", "garanti", "gwarancj", "保修", "保証", "보증"],
	"when": ["когда", "срок", "к какому", "сколько времени", "успеть", "when", "deadline", "how long", "коли", "cuándo", "quando", "wann", "quand", "ne zaman", "kiedy", "什么时候", "いつ", "언제"],
	"delay": ["задерж", "не успе", "перенес", "дольше", "еще день", "ещё день", "подожд", "delay", "more time", "one more day", "wait", "пізніше", "más tiempo", "mais tempo", "mehr zeit", "später", "plus de temps", "daha fazla süre", "bekle", "więcej czasu", "poczek", "晚一天", "宽限", "待って", "延ば", "기다려", "미뤄"],
	"price": ["сколько", "цена", "цену", "почем", "почём", "how much", "price", "cost", "скільки", "ціна", "cuánto", "precio", "quanto", "preço", "wie viel", "preis", "combien", "prix", "kaç", "fiyat", "=ile", "cena", "多少", "价格", "いくら", "値段", "얼마", "가격"],
	"specs": ["характеристик", "что внутри", "какая видюх", "видеокарт", "процессор", "комплектаци", "specs", "inside", "what's in", "gpu", "cpu", "graphics card", "що всередині", "qué trae", "o que tem", "was ist drin", "qu'y a", "içinde ne", "co w środku", "配置", "里面", "中身", "사양"],
	"look": ["посмотр", "открыт", "открой", "вскрыт", "включит", "включи", "показать", "покаж", "can i look", "open it", "turn it on", "power it", "show me", "подивит", "=ver", "mirar", "ligar", "ansehen", "einschalten", "voir", "allumer", "bakabilir", "açabilir", "obejrzeć", "włączyć", "看看", "打开", "見せ", "켜", "열어"],
	"rude": ["дурак", "идиот", "козел", "козёл", "мошенн", "обман", "жулик", "хрен", "тупой", "stupid", "idiot", "fuck", "scam", "cheat", "дурень", "estafa", "idiota", "golpe", "betrug", "arnaque", "dolandır", "oszust", "骗子", "バカ", "詐欺", "사기", "바보"],
	"about": ["о себе", "кто вы", "кто ты", "чем занима", "расскажи о", "about yourself", "who are you", "what do you do", "про себе", "de ti", "de você", "von dir", "de toi", "kendinden", "o sobie", "你自己", "あなたのこと", "자기소개"],
	"joke": ["шутк", "анекдот", "пошути", "рассмеши", "joke", "funny", "жарт", "chiste", "piada", "witz", "blague", "şaka", "żart", "笑话", "冗談", "농담"],
	"history": ["как так", "как это произ", "как это случ", "как сломал", "что ты дела", "что вы дела", "роняли", "how did", "what did you do", "як так", "cómo pasó", "como aconteceu", "wie kam", "comment c'est", "nasıl oldu", "jak to się", "怎么弄", "どうして", "어쩌다"],
	"nice": ["молодец", "классн", "крут", "красив", "приятно", "вы лучш", "ты лучш", "нрав", "nice", "=cool", "awesome", "great", "beautiful", "гарн", "genial", "legal", "super", "çok iyi", "świetn", "真棒", "すごい", "멋"],
	"bye": ["=пока", "до свидан", "до встреч", "до связи", "увидимся", "=bye", "goodbye", "see you", "бувай", "adiós", "tchau", "tschüss", "au revoir", "görüşürüz", "=pa", "再见", "さようなら", "잘 가"],
	"howru": ["как дела", "как жизнь", "как ты", "как вы", "how are you", "how's it going", "як справи", "qué tal", "cómo estás", "tudo bem", "wie geht", "ça va", "nasılsın", "co słychać", "你好吗", "元気", "잘 지내"],
}
const PERS_TOP := {"kind": 1.3, "picky": 1.2, "hurry": 1.45, "stingy": 1.1, "gamer": 1.25}
const SUGGEST := {"TK_SUG_WHAT": "problem", "TK_SUG_YES": "yes", "TK_SUG_WHEN": "when", "TK_SUG_DELAY": "delay",
	"TK_SUG_COND": "condition", "TK_SUG_TAKE": "yes", "TK_SUG_DEAL": "yes", "TK_SUG_WARR": "warranty", "TK_SUG_HOWRU": "howru",
	"TK_SUG_ABOUT": "about", "TK_SUG_JOKE": "joke", "TK_SUG_HIST": "history", "TK_SUG_WHY": "why", "TK_SUG_FOR": "why",
	"TK_SUG_MORE": "", "TK_SUG_OFFER": "", "TK_SUG_ASKMORE": ""}
## Keys with several phrasings (key, key_2, ...).
const VARIANTS := {"TK_HUH": 3, "TK_THANKS": 2, "TK_HOWRU": 2, "TK_C_COUNTER": 2, "TK_C_OK": 2, "TK_S_COUNTER": 3,
	"TK_S_OK": 2, "TK_S_LOWBALL": 2, "TK_B_COUNTER": 2, "TK_B_ASK": 3, "TK_C_BYE": 2, "TK_JOKE": 4}


static func reply(ctx: Dictionary, text: String) -> Dictionary:
	var out := {"lines": [], "action": "", "price": 0, "mood": 0, "pers": _pers(ctx), "who": _who(ctx), "mem": _mem(ctx)}
	var t := _norm(text)
	if t.strip_edges() == "":
		return out
	var kind := str(ctx.get("kind", "story"))
	var mem := _mem(ctx)
	var found := _intents(t)
	var price := _number(t)
	var sug := _suggestion(t)
	if sug != "-":
		found = [sug] if sug != "" else []
	else:
		# a question or a long sentence is never taken as "deal" or "no, thanks"
		var words := t.strip_edges().split(" ", false).size()
		if text.contains("?") or text.contains("？") or words > 6:
			found.erase("yes")
			found.erase("no")
	if price > 0 and price < 8 and ("when" in found or "delay" in found):
		price = 0
	if "rude" in found:
		out.mood = -2
		_say(out, "TK_RUDE")
		mem["rude"] = int(mem.get("rude", 0)) + 1
		return out
	# small talk works with everybody
	if price == 0 and _small_talk(kind, found, out):
		return out
	if "greet" in found and not mem.get("greeted", false) and found.size() == 1 and price == 0:
		mem["greeted"] = true
		var pers := str(_data(ctx).get("pers", _data(ctx).get("persona", "kind")))
		_say(out, "TK_HI_" + (pers if PERS_TOP.has(pers) else "kind").to_upper())
		if kind == "buyer":
			_say(out, "TK_B_ASK")
		return out
	match kind:
		"order":
			_order(ctx.get("order", {}), mem, found, price, out)
		"seller":
			_seller(ctx.get("listing", {}), mem, found, price, out)
		"buyer":
			_buyer(ctx.get("sale", {}), mem, found, price, out)
		_:
			_chat(found, out)
	return out


## The character: kind, picky, hurry, stingy, gamer (clients, buyers) or honest, shady, greedy, hurry (sellers).
static func _pers(ctx: Dictionary) -> String:
	var d := _data(ctx)
	if ctx.has("listing"):
		return str(d.get("persona", Game.SELLER_PERS.get(d.get("seller", ""), "honest")))
	var who := _who(ctx)
	if Data.CLIENTS.has(who):
		return str(Data.CLIENTS[who].pers)
	return str(d.get("pers", d.get("persona", "kind")))


static func _who(ctx: Dictionary) -> String:
	var d := _data(ctx)
	return str(d.get("client", d.get("seller", d.get("name", ctx.get("client", "")))))


## Stories, jokes, compliments and goodbyes. True when it answered.
static func _small_talk(kind: String, found: Array, out: Dictionary) -> bool:
	var pers := str(out.pers)
	if "joke" in found:
		out.mood = 1
		out["voice"] = true
		_say(out, "TK_JOKE")
	elif "about" in found or (kind == "buyer" and "why" in found):
		out.mood = 1
		out["voice"] = true
		var who := str(out.who).trim_prefix("NM_")
		if _has("TK_ME_" + who):
			# the stories take turns
			var n := int(out.mem.get("me", 0))
			out.mem["me"] = n + 1
			_say(out, "TK_ME_" + who + ("_2" if n % 2 == 1 else ""))
		elif kind == "seller":
			_say(out, "TK_ME_" + pers.to_upper())
		else:
			_say(out, "TK_B_FOR_" + pers.to_upper())
	elif kind == "order" and "history" in found:
		out["voice"] = true
		_say(out, "TK_HIST_" + pers.to_upper())
	elif "nice" in found and found.size() == 1:
		out.mood = 2
		_say(out, "TK_NICE")
	elif "bye" in found and found.size() == 1:
		_say(out, "TK_BYE")
	else:
		return false
	return true


static func _has(key: String) -> bool:
	return String(TranslationServer.translate(key)) != key


## Quick replies for the current state of the chat: first the business, then small talk.
static func suggest(ctx: Dictionary) -> Array:
	var kind := str(ctx.get("kind", "story"))
	var d := _data(ctx)
	match kind:
		"order":
			if str(d.get("stage", "")) == "offer":
				return [_tr("TK_SUG_WHAT"), _tr("TK_SUG_MORE", {"price": _round(float(d.get("pay", 0)) * 1.2)}), _tr("TK_SUG_YES"),
					_tr("TK_SUG_HIST"), _tr("TK_SUG_ABOUT"), _tr("TK_SUG_JOKE")]
			return [_tr("TK_SUG_WHAT"), _tr("TK_SUG_WHEN"), _tr("TK_SUG_DELAY"), _tr("TK_SUG_HIST"), _tr("TK_SUG_ABOUT"), _tr("TK_SUG_JOKE")]
		"seller":
			return [_tr("TK_SUG_COND"), _tr("TK_SUG_OFFER", {"price": _round(float(d.get("price", 0)) * 0.8)}), _tr("TK_SUG_TAKE"),
				_tr("TK_SUG_WHY"), _tr("TK_SUG_ABOUT"), _tr("TK_SUG_JOKE")]
		"buyer":
			return [_tr("TK_SUG_DEAL"), _tr("TK_SUG_ASKMORE", {"price": _round(float(d.get("offer", 0)) * 1.15)}), _tr("TK_SUG_WARR"),
				_tr("TK_SUG_FOR"), _tr("TK_SUG_JOKE")]
	return [_tr("TK_SUG_HOWRU"), _tr("TK_SUG_ABOUT"), _tr("TK_SUG_JOKE")]


# ---------------------------------------------------------------- client with an order

static func _order(o: Dictionary, mem: Dictionary, found: Array, price: int, out: Dictionary) -> void:
	if o.is_empty():
		_chat(found, out)
		return
	var offer := str(o.get("stage", "")) == "offer"
	var pay := int(o.get("pay", 0))
	if price > 0 and not ("when" in found or "delay" in found):
		if not offer:
			_say(out, "TK_C_ALREADY", {"price": pay})
			return
		if not mem.has("top"):
			mem["top"] = _round(pay * float(PERS_TOP.get(o.get("pers", "kind"), 1.2)) * (1.0 + Game.rep / 600.0))
		var top := int(mem.top)
		price = maxi(price, int(o.get("deposit", 0)))       # never below what the deposit already covers
		if price <= pay:
			o.pay = price
			mem["counter"] = price
			_deal(out, "price", price)
			_say(out, "TK_C_OK_LOW", {"price": price})
		elif price <= top:
			o.pay = price
			mem["counter"] = price
			_deal(out, "price", price)
			_say(out, "TK_C_OK", {"price": price})
		else:
			var rounds := int(mem.get("rounds", 0)) + 1
			mem["rounds"] = rounds
			if price == int(mem.get("last", 0)):
				_say(out, "TK_SAID")
			if rounds >= 4:
				o.pay = top
				mem["counter"] = top
				_deal(out, "counter", top)
				_say(out, "TK_C_FINAL", {"price": top})
			else:
				var c := _round(pay + (top - pay) * (0.5 if rounds == 1 else (0.75 if rounds == 2 else 0.95)))
				c = clampi(c, pay, top)
				o.pay = c
				mem["counter"] = c
				_deal(out, "counter", c)
				if price > top * 1.5:
					out.mood = -1
					_say(out, "TK_C_TOO_MUCH", {"price": price})
				_say(out, "TK_C_COUNTER", {"price": c})
		mem["last"] = price
		return
	if "raise" in found and offer:
		if not mem.has("top"):
			mem["top"] = _round(pay * float(PERS_TOP.get(o.get("pers", "kind"), 1.2)) * (1.0 + Game.rep / 600.0))
		var c2 := mini(int(mem.top), _round(pay * 1.08))
		if c2 > pay:
			o.pay = c2
			mem["counter"] = c2
			_deal(out, "counter", c2)
			_say(out, "TK_C_COUNTER", {"price": c2})
		else:
			_say(out, "TK_C_FINAL", {"price": pay})
		return
	if "problem" in found or "condition" in found:
		_deal(out, "info", 0)
		_say(out, _detail_key(o))
	elif "when" in found:
		_deal(out, "info", 0)
		_say(out, "TK_C_WHEN", {"day": int(o.get("deadline", 0)), "n": maxi(0, int(o.get("deadline", 0)) - Game.day)})
	elif "delay" in found:
		if offer or (not mem.get("extended", false) and str(o.get("pers", "")) != "hurry"):
			mem["extended"] = true
			o.deadline = int(o.deadline) + 1
			_deal(out, "deadline", 0)
			_say(out, "TK_C_DELAY_OK", {"day": int(o.deadline)})
		else:
			out.mood = -1
			_say(out, "TK_C_DELAY_NO")
	elif "price" in found or "cheaper" in found:
		_say(out, "TK_C_PAY", {"price": pay})
	elif "warranty" in found:
		_say(out, "TK_C_WARRANTY")
	elif "no" in found and offer:
		Game.decline(o)
		_deal(out, "decline", 0)
		_say(out, "TK_C_BYE")
	elif "yes" in found and offer:
		if Game.accept(o):
			_deal(out, "accept", int(o.pay))
			_say(out, "TK_C_DEAL", {"price": int(o.pay)})
		else:
			_say(out, "TK_C_FULL")
	elif "yes" in found:
		_say(out, "TK_C_THANKS_WAIT")
	else:
		_common(found, out, "TK_HINT_ORDER")


static func _detail_key(o: Dictionary) -> String:
	var type := str(o.get("type", ""))
	if type == "clean":
		return "TK_D_CLEAN"
	if type == "virus":
		return "TK_D_VIRUS"
	if type in ["build", "upgrade"]:
		return "TK_D_WISH"
	var f := str(o.get("fault", ""))
	if Data.FAULTS.has(f):
		var boot := str(Data.FAULTS[f].boot)
		if boot != "":
			return "SYM_D_" + boot.to_upper()
	return "TK_D_OTHER"


# ---------------------------------------------------------------- seller of a listing

static func _seller(l: Dictionary, mem: Dictionary, found: Array, price: int, out: Dictionary) -> void:
	if l.is_empty():
		_chat(found, out)
		return
	var ask := int(l.get("price", 0))
	var low := int(l.get("min", ask))
	var pers := str(l.get("persona", Game.SELLER_PERS.get(l.get("seller", ""), "honest")))
	if price > 0:
		if price >= ask:
			mem["agreed"] = ask
			_deal(out, "price", ask)
			_say(out, "TK_S_OK", {"price": ask})
			return
		var rounds := int(mem.get("rounds", 0))
		if price == int(mem.get("last", 0)):
			_say(out, "TK_SAID")
		elif price < int(mem.get("last", 0)):
			out.mood = -1
			_say(out, "TK_BACK", {"price": int(mem.last)})
		mem["last"] = maxi(price, int(mem.get("last", 0)))
		if price >= low and (price >= low + (ask - low) * 0.5 or rounds >= 2 or pers == "hurry"):
			l.price = price
			mem["agreed"] = price
			_deal(out, "price", price)
			_say(out, "TK_S_OK", {"price": price})
		elif rounds >= int(l.get("patience", 3)):
			_say(out, "TK_S_FINAL", {"price": ask})
		else:
			var c := 0
			if price >= low * 0.8:
				c = maxi(low, _round((ask + maxi(price, low)) / 2.0))
				_say(out, "TK_S_COUNTER", {"price": mini(c, ask)})
			else:
				out.mood = -1
				c = _round(ask - (ask - low) * 0.25)
				_say(out, "TK_S_LOWBALL")
				_say(out, "TK_S_COUNTER", {"price": mini(c, ask)})
			l.price = mini(c, ask)
			mem["counter"] = l.price
			_deal(out, "counter", int(l.price))
		mem["rounds"] = rounds + 1
		Game.market_changed.emit()
		return
	if "cheaper" in found:
		var c2 := maxi(low, _round(ask - (ask - low) * 0.35))
		if c2 < ask and int(mem.get("rounds", 0)) < int(l.get("patience", 3)):
			l.price = c2
			mem["rounds"] = int(mem.get("rounds", 0)) + 1
			mem["counter"] = c2
			_deal(out, "counter", c2)
			_say(out, "TK_S_COUNTER", {"price": c2})
			Game.market_changed.emit()
		else:
			_say(out, "TK_S_FINAL", {"price": ask})
	elif "condition" in found or "problem" in found:
		_deal(out, "info", 0)
		_seller_condition(l, pers, out)
	elif "why" in found:
		_deal(out, "info", 0)
		var claims: Array = l.get("claims", [])
		_say(out, str(claims[0]) if not claims.is_empty() else "TK_S_WHY_%d" % (int(l.get("uid", 0)) % 3 + 1))
	elif "warranty" in found:
		_say(out, "TK_S_WARR_PAWN" if str(l.get("market", "")) == "pawn" else "TK_S_WARR_NONE")
	elif "specs" in found:
		_deal(out, "info", 0)
		if l.has("pc"):
			var names: Array = []
			for cat in l.get("visible", []):
				if l.pc.parts.has(cat):
					names.append(Data.short_name(l.pc.parts[cat].id))
			_say(out, "TK_S_SPECS", {"parts": ", ".join(names)})
		else:
			_say(out, "TK_S_SPECS", {"parts": Data.short_name(str(l.id)) + " (" + Data.spec(str(l.id)) + ")"})
	elif "look" in found:
		var allow: Dictionary = l.get("allow", {"power_on": true, "open": true})
		_say(out, "TK_S_LOOK" if allow.get("power_on", true) or allow.get("open", true) else "TK_S_NO_LOOK")
	elif "price" in found:
		_say(out, "TK_S_PRICE", {"price": ask})
	elif "yes" in found:
		if Game.buy_listing(l):
			_deal(out, "accept", int(l.price))
			_say(out, "TK_S_SOLD")
		else:
			_say(out, "TK_S_NO_MONEY")
	elif "no" in found:
		_say(out, "TK_S_BYE")
	else:
		_common(found, out, "TK_HINT_SELLER")


static func _seller_condition(l: Dictionary, pers: String, out: Dictionary) -> void:
	var fault := ""
	if l.has("pc"):
		var faults: Array = l.get("truth", {}).get("faults", [])
		fault = str(faults[0]) if not faults.is_empty() else ""
		if fault == "" and l.get("truth", {}).get("fake", false) and pers == "honest":
			_say(out, "TK_S_FAKE")
			return
	else:
		fault = str(l.get("f", ""))
	if fault != "" and (pers == "honest" or l.get("known", false)):
		_say(out, "TK_S_FAULTY")
		if Data.FAULTS.has(fault) and str(Data.FAULTS[fault].boot) != "":
			_say(out, "SYM_D_" + str(Data.FAULTS[fault].boot).to_upper())
	elif pers == "shady" or (fault == "" and pers == "honest"):
		_say(out, "TK_S_FINE")
	else:
		_say(out, "TK_S_UNKNOWN")


# ---------------------------------------------------------------- buyer of your computer

static func _buyer(s: Dictionary, mem: Dictionary, found: Array, price: int, out: Dictionary) -> void:
	if s.is_empty():
		_chat(found, out)
		return
	var offer := int(s.get("offer", 0))
	var mx := int(s.get("max", offer))
	if price > 0:
		var rounds := int(mem.get("rounds", 0)) + 1
		mem["rounds"] = rounds
		if price <= offer or (price <= mx and (price - offer <= mx * 0.07 or rounds >= 3)):
			_sell(s, price, out)
			return
		if price <= mx:
			var c := _round((offer + price) / 2.0)
			s.offer = maxi(offer, c)
			_deal(out, "counter", int(s.offer))
			_say(out, "TK_B_COUNTER", {"price": s.offer})
		elif rounds >= 4 or (price > mx * 1.7 and str(s.get("persona", "")) == "stingy"):
			out.mood = -1
			if price > mx * 1.7 and str(s.get("persona", "")) == "stingy":
				Game.decline_buyer(s)
				_deal(out, "decline", 0)
				_say(out, "TK_B_BYE")
				return
			_deal(out, "counter", mx)
			s.offer = mx
			_say(out, "TK_B_FINAL", {"price": mx})
		else:
			out.mood = -1
			var c2 := _round(offer + (mx - offer) * 0.6)
			s.offer = clampi(c2, offer, mx)
			_deal(out, "counter", int(s.offer))
			_say(out, "TK_B_EXPENSIVE")
			_say(out, "TK_B_COUNTER", {"price": s.offer})
		return
	if "yes" in found:
		_sell(s, offer, out)
	elif "no" in found:
		Game.decline_buyer(s)
		_deal(out, "decline", 0)
		_say(out, "TK_B_BYE")
	elif "warranty" in found:
		if not mem.get("warranty", false):
			mem["warranty"] = true
			s.max = int(mx * 1.06)
			out.mood = 1
		_say(out, "TK_B_WARR_OK")
	elif "condition" in found:
		var pc := Game.find_pc(int(s.get("pc", -1)))
		if not mem.get("checked", false):
			mem["checked"] = true
			mem["said_works"] = true
			if not pc.is_empty() and Game.pc_works(pc):
				s.max = int(mx * 1.04)
				out.mood = 1
				_say(out, "TK_B_CHECK_OK")
				return
			if int(s.uid) % 2 == 0:
				s.max = int(mx * 0.75)
				s.offer = mini(offer, int(s.max))
				out.mood = -2
				_say(out, "TK_B_CHECK_BAD")
				return
		_say(out, "TK_B_CHECK_OK")
	elif "price" in found or "cheaper" in found or "raise" in found:
		_say(out, "TK_B_OFFER", {"price": offer})
	else:
		_common(found, out, "TK_HINT_BUYER")
		if found.is_empty():
			_say(out, "TK_B_ASK")


static func _sell(s: Dictionary, price: int, out: Dictionary) -> void:
	var got := Game.sell_to(s, price)
	if got > 0:
		_deal(out, "accept", got)
		_say(out, "TK_B_DEAL", {"price": got})
	else:
		_say(out, "TK_B_BYE")


# ---------------------------------------------------------------- shared

static func _chat(found: Array, out: Dictionary) -> void:
	_common(found, out, "TK_HINT_ORDER")


static func _common(found: Array, out: Dictionary, hint: String) -> void:
	if "thanks" in found:
		out.mood = 1
		_say(out, "TK_THANKS")
	elif "howru" in found:
		out.mood = 1
		_say(out, "TK_HOWRU")
	elif "greet" in found:
		_say(out, "TK_HI_KIND")
	else:
		_say(out, "TK_HUH")
		_say(out, hint)


static func _deal(out: Dictionary, action: String, price: int) -> void:
	out.action = action
	out.price = price


static func _data(ctx: Dictionary) -> Dictionary:
	for k in ["order", "listing", "sale"]:
		if ctx.has(k):
			return ctx[k]
	return {}


static func _mem(ctx: Dictionary) -> Dictionary:
	if ctx.has("mem"):
		return ctx.mem
	var d := _data(ctx)
	if not d.has("mem"):
		d["mem"] = {}
	return d.mem


static func _tr(key: String, args := {}) -> String:
	var t := String(TranslationServer.translate(key))
	if args.has("price"):
		args = args.duplicate()
		args.price = "$%d" % int(args.price)
	return t.format(args) if not args.is_empty() else t


static func _say(out: Dictionary, key: String, args := {}) -> void:
	# people answer in their own manner when there is a line for it
	var own := key + "_" + str(out.get("pers", "")).to_upper()
	if _has(own):
		out.lines.append(_tr(own, args))
		return
	var n := int(VARIANTS.get(key, 1))
	if n > 1:
		var i := Game.rng.randi_range(1, n)
		if i > 1:
			key = "%s_%d" % [key, i]
	out.lines.append(_tr(key, args))


static func _round(v: float) -> int:
	var step := 10 if v >= 500 else (5 if v >= 40 else 1)
	return int(round(v / step)) * step


static func _norm(text: String) -> String:
	var s := text.to_lower().replace("ё", "е")
	for ch in [".", ",", "!", "?", ";", ":", "(", ")", "\"", "«", "»", "—", "–", "-", "_", "/", "*", "+", "=", "。", "、", "！", "？", "，"]:
		# keep "1,5" and "1.5" as numbers
		if ch in [".", ","]:
			var parts := s.split(ch)
			var joined: String = parts[0]
			for i in range(1, parts.size()):
				var next: String = parts[i]
				var keep: bool = joined != "" and next != "" and joined.right(1).is_valid_int() and next.left(1).is_valid_int()
				joined += (ch if keep else " ") + next
			s = joined
		else:
			s = s.replace(ch, " ")
	while s.contains("  "):
		s = s.replace("  ", " ")
	return " " + s.strip_edges() + " "


static func _intents(t: String) -> Array:
	var out: Array = []
	for intent in WORDS:
		for w in WORDS[intent]:
			var word := str(w)
			var hit := false
			if word.begins_with("="):
				hit = t.contains(" " + word.substr(1) + " ")
			elif word.unicode_at(0) >= 0x3000:
				hit = t.contains(word)
			else:
				hit = t.contains(" " + word)
			if hit:
				out.append(intent)
				break
	return out


const NUMBER_WORDS := {"пятьдесят": 50, "шестьдесят": 60, "семьдесят": 70, "восемьдесят": 80, "девяносто": 90, "двадцать": 20,
	"тридцать": 30, "сорок": 40, "сто": 100, "сотню": 100, "двести": 200, "триста": 300, "четыреста": 400, "пятьсот": 500,
	"шестьсот": 600, "семьсот": 700, "восемьсот": 800, "девятьсот": 900, "полторы": 1.5, "полтора": 1.5, "две": 2, "два": 2,
	"три": 3, "пять": 5, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
	"ten": 10, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90}


## Words after which a number is a model name, not a price.
const MODEL_WORDS := ["rtx", "gtx", "gt", "rx", "arc", "ryzen", "core", "ddr", "fx", "xeon", "celeron", "pentium", "athlon", "i3", "i5", "i7", "i9"]
## Words after which a number is a time or an amount.
const UNIT_WORDS := ["дн", "день", "day", "час", "hour", "мин", "minut", "mins", "гб", "gb", "tb", "тб", "%", "процент", "percent"]


## The price mentioned in the text (0: none). Understands digits, "1.5к", "2 тыс", "1 500", number words.
static func _number(t: String) -> int:
	var words := t.strip_edges().split(" ", false)
	var found: Array = []
	var acc := 0.0
	var i := 0
	while i < words.size():
		var w: String = words[i]
		var lead := ""
		var digits := ""
		var rest := ""
		for k in w.length():
			var c := w[k]
			if (c >= "0" and c <= "9") or ((c == "." or c == ",") and digits != ""):
				digits += c
			elif digits != "":
				rest = w.substr(k)
				break
			else:
				lead += c
		if digits != "":
			var next: String = words[i + 1] if i + 1 < words.size() else ""
			var prev: String = words[i - 1] if i > 0 else ""
			var model := (lead != "" and lead != "$" and lead != "€") or prev in MODEL_WORDS
			# "1.500" and "1,500" are one and a half thousand, "1.5" is one and a half
			var groups := digits.split(".") if digits.contains(".") else digits.split(",")
			var v := 0.0
			if groups.size() == 2 and groups[1].length() == 3 and groups[0] != "0":
				v = (groups[0] + groups[1]).to_float()
			else:
				v = digits.replace(",", ".").to_float()
			if rest in ["к", "k", "т"] or rest.begins_with("тыс") or next.begins_with("тыс") or next == "к" or next.begins_with("thousand"):
				v *= 1000.0
			elif lead == "" and rest == "" and digits.length() <= 2 and next.length() == 3 and next.is_valid_int():
				v = v * 1000.0 + next.to_float()
				i += 1
				next = words[i + 1] if i + 1 < words.size() else ""
			var unit := UNIT_WORDS.any(func(u): return rest.begins_with(u) or next.begins_with(u))
			if not model and not unit:
				found.append(int(v))
		elif NUMBER_WORDS.has(w):
			acc += float(NUMBER_WORDS[w])
		elif w.begins_with("тысяч") or w == "thousand" or w == "штуку" or w == "косарь" or w == "косаря":
			acc = maxf(1.0, acc) * 1000.0
		elif w in ["hundred", "сотен", "сотни"]:
			acc = maxf(1.0, acc) * 100.0
		elif acc > 0.0:
			if acc >= 8.0:
				found.append(int(acc))
			acc = 0.0
		i += 1
	if acc >= 8.0:
		found.append(int(acc))
	if found.is_empty():
		return 0
	return int(found[0] if (t.contains(" вместо ") or t.contains(" instead ")) else found[-1])


## Quick replies are recognised exactly in every language: their intent, "" (a price) or "-" (not one).
static func _suggestion(t: String) -> String:
	var bare := _strip_digits(t)
	for key in SUGGEST:
		if _strip_digits(_norm(_tr(key, {"price": 0}))) == bare:
			return SUGGEST[key]
	return "-"


static func _strip_digits(t: String) -> String:
	var out := ""
	for c in t:
		if not ((c >= "0" and c <= "9") or c == "$"):
			out += c
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out
