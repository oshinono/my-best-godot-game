extends SceneTree

# Run with a fresh user profile; use -- --dev-tools for the editor opt-in case.
func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var config = root.get_node("Config")
	var ads = root.get_node("Ads")
	var iap = root.get_node("Iap")
	var wallet = root.get_node("Wallet")
	var dev := OS.has_feature("editor") and OS.get_cmdline_user_args().has("--dev-tools")
	if ads.is_real() or iap.use_real_iap:
		push_error("Use default SDK settings for this check.")
		quit(1)
		return
	var events: Array[String] = []
	ads.rewarded_earned.connect(func(_p, _r): events.append("rewarded"))
	ads.rewarded_failed.connect(func(_p, reason): events.append(reason))
	iap.purchase_succeeded.connect(func(_sku, _r): events.append("purchased"))
	iap.purchase_failed.connect(func(_sku, reason): events.append(reason))
	ads.show_rewarded("check")
	# Verify the stub gate without touching a real profile or granting any funds.
	iap.grant_purchase = func(_sku, _token): return true
	iap.purchase("gems_small")
	var expected := ["rewarded", "purchased"] if dev else ["sdk_unavailable", "store_unavailable"]
	var gems := int(config.get_value("start_gems")) if dev else 0
	var packed := OS.get_cmdline_user_args().has("--check-pack")
	if config.is_dev_mode() != dev or events != expected or wallet.gems() != gems \
			or (packed and (ProjectSettings.has_setting("autoload/_mcp_game_helper") \
			or ResourceLoader.exists("res://addons/godot_ai/runtime/game_helper.gd"))):
		push_error("Dev gates failed: %s; gems=%s" % [events, wallet.gems()])
		quit(1)
		return
	var popup = load("res://scenes/ui/developer_popup.tscn").instantiate()
	root.add_child(popup)
	var actions: Array[String] = []
	popup.sell_all_requested.connect(func(): actions.append("sell"))
	popup.reset_requested.connect(func(): actions.append("reset"))
	popup.open()
	popup.get_node("%SellAll").pressed.emit()
	popup.get_node("%Reset").pressed.emit()
	if popup.visible != dev or not actions.is_empty():
		push_error("Developer popup opened or confirmed unexpectedly")
		quit(1)
		return
	popup.get_node("%Reset").pressed.emit()
	popup.get_node("%SellAll").pressed.emit()
	popup.get_node("%SellAll").pressed.emit()
	if actions != (["reset", "sell"] if dev else []):
		push_error("Developer confirmation gate failed")
		quit(1)
		return
	print("Dev gates OK (opt-in=%s, pack=%s)" % [dev, packed])
	quit()
