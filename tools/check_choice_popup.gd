extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var shop = load("res://scenes/ui/currency_shop.tscn").instantiate()
	root.add_child(shop)
	for kind in ["all", "coins", "gems"]:
		shop.open_shop(kind)
		var offers := shop.get_node("%List") as VBoxContainer
		assert(offers.get_child_count() > 0)
		var first := offers.find_children("*", "Button", true, false)[0] as Button
		assert(first.disabled)
		var banner := offers.find_child("FirstPurchaseBanner", true, false)
		assert((banner != null) == (kind != "coins"))
	shop.close()
	assert(not shop.visible)
	await process_frame
	print("[choice_popup] OK")
	quit()
