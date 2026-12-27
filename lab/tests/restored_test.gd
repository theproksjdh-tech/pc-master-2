extends RefCounted
## Opens the restored minigames once each and photographs them.

func run(m) -> void:
	for id in ["scope", "gpusvc", "psusvc", "chipswap"]:
		m.open_feature(id)
		await m.wait(1.2)
		await m.shot(id)
		for c in m.overlay.get_children():
			c.queue_free()
		await m.wait(0.3)
	print("RESTORED_DONE")
