extends SceneTree

const SAFE := preload("res://scripts/ui/safe_area.gd")

func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(480, 600)
	root.add_child(view)
	SAFE.debug_insets = Vector4(32, 80, 24, 90)
	var hud = load("res://scenes/ui/game_hud.tscn").instantiate()
	var actions = load("res://scenes/ui/item_actions.tscn").instantiate()
	var cafe = load("res://scripts/ui/cafe_view.gd").new()
	view.add_child(hud)
	view.add_child(actions)
	view.add_child(cafe)
	for dir in [Control.LAYOUT_DIRECTION_LTR, Control.LAYOUT_DIRECTION_RTL]:
		hud.layout_direction = dir
		hud.set_energy(100, 100)
		hud.set_coins(999999999)
		for i in 6:
			actions.open("Предмет", "Длинная подсказка. ".repeat(32), 123, Rect2(400, 350, 20, 20))
			actions.close()
			actions.open_bubble("Пузырь", "", 25, true, Rect2(20, 190, 20, 20))
			view.size.y = 390 if i % 2 == 0 else 600
			await process_frame
			await process_frame
			var bounds := Rect2(48, 96, 408 - 16, float(view.size.y) - 202)
			var card: Control = actions.get_node("%Card")
			assert(bounds.encloses(card.get_global_rect()))
			assert(actions.get_node("%Sell").icon.resource_path.ends_with("icon_gem_main.png"))
			actions.open("Предмет", "Длинная подсказка. ".repeat(32), 123, Rect2(400, 350, 20, 20))
			await process_frame
			await process_frame
			assert(bounds.encloses(card.get_global_rect()))
			actions.close()
		var energy: Control = hud.get_node("%EnergyBar")
		var wallet: Control = hud.get_node("%CoinBar")
		var gems: Control = hud.get_node("%GemBar")
		assert(energy.get_node("%Value").text == "100/100")
		assert(wallet.get_node("%Value").text == "999 999 999")
		assert(Rect2(32, 0, 424, view.size.y).encloses(energy.get_global_rect()))
		assert(Rect2(32, 0, 424, view.size.y).encloses(gems.get_global_rect()))
	var order_cards: Array = hud.ensure_order_cards(2, func(_i): pass, func(_i): pass)
	order_cards[0].show_order({"items": [{"chain": "coffee", "level": 2}, {"chain": "pastry", "level": 2}]}, 250, 60, [true, true])
	await process_frame
	assert(not (order_cards[0].get_node("Card/ItemsRow") as Control).get_global_rect().intersects((order_cards[0].get_node("%Reroll") as Control).get_global_rect()))
	var meta = root.get_node("Meta")
	meta.owned_decor.append("sofa")
	cafe.open()
	await process_frame
	await process_frame
	var chip: Control = cafe._chip_nodes[0]
	var pos := chip.get_global_rect().get_center()
	assert(not cafe._press(0, pos) and cafe._mode == "inventory_pending")
	assert(not cafe._drag(0, pos + Vector2(70, 0)))
	assert(not cafe._release(0, pos + Vector2(70, 0)) and cafe._pick_decor.is_empty())
	assert(not cafe._press(0, pos))
	assert(cafe._drag(0, pos - Vector2(0, 55)) and cafe._drag_decor == "sofa")
	cafe.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not cafe._release(0, pos - Vector2(0, 55)) and cafe._drag_decor.is_empty())
	assert(not cafe._press(0, pos))
	assert(cafe._press(1, pos) and cafe._touches.is_empty())
	cafe.close()
	var meta_popup = load("res://scenes/ui/meta_popup.tscn").instantiate()
	view.add_child(meta_popup)
	var save = root.get_node("SaveManager")
	assert(save.commit({"case_keys": 3, "sound_enabled": false, "haptics_enabled": false}))
	meta_popup.open_cases()
	await process_frame
	assert(meta_popup.visible and not meta_popup.get_node("%Tabs").visible)
	var open_case: Button = meta_popup.get_node("%List").find_child("OpenCase", true, false)
	open_case.pressed.emit()
	assert(meta_popup._reveal != null and meta.case_keys() == 2)
	var result: Dictionary = save.get_value("case_result")
	assert(not result.is_empty())
	open_case.pressed.emit()
	assert(meta.case_keys() == 2)
	var skip: Button = meta_popup.get_node("%List").find_child("SkipReveal", true, false)
	assert(skip.visible)
	skip.pressed.emit()
	assert(meta_popup._reveal == null and save.get_value("case_result") == result)
	assert((meta_popup.get_node("%List").find_child("CaseStatus", true, false) as Label).text == meta_popup.tr("Кот из кейса"))
	open_case = meta_popup.get_node("%List").find_child("OpenCase", true, false)
	open_case.pressed.emit()
	assert(meta_popup._reveal != null and meta.case_keys() == 1)
	meta_popup.close()
	save.load_game()
	assert(meta_popup._reveal == null and meta.case_keys() == 1)
	meta_popup.open_cases()
	assert((meta_popup.get_node("%List").find_child("CaseStatus", true, false) as Label).text == meta_popup.tr("Последний результат"))
	open_case = meta_popup.get_node("%List").find_child("OpenCase", true, false)
	open_case.pressed.emit()
	await meta_popup._reveal.finished
	assert(meta_popup._reveal == null and meta.case_keys() == 0)
	meta_popup.open_tab(0)
	await process_frame
	assert(meta_popup.get_node("%List").find_children("*", "ProgressBar", true, false).size() == 1)
	meta_popup.open_cases()
	await process_frame
	var tiles: Array = meta_popup.get_node("%List").find_children("CaseCat_*", "PanelContainer", true, false)
	assert(tiles.size() == 4, str(tiles.size()))
	assert(tiles.any(func(tile): return "45%" in (tile.find_child("Chance", true, false) as Label).text))
	meta_popup.open_tab(1)
	await process_frame
	assert(meta_popup.get_node("%Tabs").visible and is_instance_valid(meta_popup._clock))
	var shop = load("res://scenes/ui/currency_shop.tscn").instantiate()
	var energy_popup = load("res://scenes/ui/energy_popup.tscn").instantiate()
	var settings_popup = load("res://scenes/ui/settings_popup.tscn").instantiate()
	var decor_shop = load("res://scenes/ui/decor_shop.tscn").instantiate()
	var chain_popup = load("res://scenes/ui/chain_popup.tscn").instantiate()
	for extra_popup in [shop, energy_popup, settings_popup, decor_shop, chain_popup]:
		view.add_child(extra_popup)
	shop.open_shop("all")
	energy_popup.open()
	settings_popup.open()
	decor_shop.open()
	chain_popup.show_chain(&"coffee", 4, 7)
	var all_popups := [meta_popup, shop, energy_popup, settings_popup, decor_shop, chain_popup]
	for dir in [Control.LAYOUT_DIRECTION_LTR, Control.LAYOUT_DIRECTION_RTL]:
		for popup in all_popups:
			popup.get_node("%Safe").layout_direction = dir
			popup._relayout()
		await process_frame
		await process_frame
		for popup in all_popups:
			var bounds := Rect2(48, 96, 392, float(view.size.y) - 202)
			var rect: Rect2 = popup.get_node("%Panel").get_global_rect()
			assert(bounds.grow(1).encloses(rect), "%s: %s outside %s, direction %d" % [popup.name, rect, bounds, dir])
	assert(meta_popup._daily_grid.columns < 4)
	for tab in [0, 2]:
		meta_popup.open_tab(tab)
		await process_frame
		await process_frame
		var bounds := Rect2(48, 96, 392, float(view.size.y) - 202)
		var rect: Rect2 = meta_popup.get_node("%Panel").get_global_rect()
		assert(bounds.grow(1).encloses(rect), "MetaPopup tab %d: %s outside %s" % [tab, rect, bounds])
	for popup in all_popups:
		popup.close()
	SAFE.debug_insets = Vector4.ZERO
	var game = load("res://scenes/game.tscn").instantiate()
	view.add_child(game)
	await process_frame
	assert(is_instance_valid(game._tour))
	var tour: CanvasLayer = game._tour
	var buttons := tour.find_children("*", "Button", true, false)
	assert(buttons.size() == 2)
	buttons[1].pressed.emit()
	await process_frame
	assert(save.get_value("tour_skipped", false) and not is_instance_valid(game._tour))
	save.load_game()
	game._show_tour("cases", "Test")
	assert(not is_instance_valid(game._tour))
	game._restart_tour()
	assert(is_instance_valid(game._tour) and not save.get_value("tour_skipped"))
	print("UI layout and gesture routing OK")
	quit()
