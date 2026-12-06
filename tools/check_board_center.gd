extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var hud = load("res://scenes/ui/game_hud.tscn").instantiate()
	root.add_child(hud)
	await process_frame
	var initial: Rect2 = hud.board_rect()
	for count in [1, 4, 0, 2]:
		hud.ensure_order_cards(count, func(_index): pass, func(_index): pass)
		await process_frame
		var vp_center_x := root.get_visible_rect().get_center().x
		if hud.board_rect() != initial or not is_equal_approx(initial.get_center().x, vp_center_x):
			push_error("Order count changed board geometry or board is horizontally off-center")
			quit(1)
			return
	print("[board_center] OK")
	quit()
