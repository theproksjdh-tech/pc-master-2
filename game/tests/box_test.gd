extends RefCounted
## Boxes must be fun, not a money machine: the average find, sold to a reseller, stays below the price.
func run(m) -> void:
	m.new_game(false)
	var bad := 0
	for kind in Data.BOXES:
		var sum := 0.0
		var win := 0
		Game.stats["boxes"] = 1
		for i in 1500:
			Game.boxes[kind] = 1
			Game.inventory.clear()
			var one := 0
			for it in Game.open_box(kind):
				one += int(BasePanel.sell_price(it))
			sum += one
			win += 1 if one > int(Data.BOXES[kind].price) else 0
		var k: float = sum / 1500.0 / float(Data.BOXES[kind].price)
		print("%s: return %.2f, wins %d%%" % [kind, k, win * 100 / 1500])
		if k > 1.0 or k < 0.55:
			bad += 1
			print("FAIL: " + kind)
	print("RESULT " + ("PASS" if bad == 0 else "%d FAILS" % bad))
