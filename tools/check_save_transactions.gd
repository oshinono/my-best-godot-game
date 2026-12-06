extends SceneTree

# Run only with a fresh HOME / XDG_DATA_HOME and -- --dev-tools.
func _initialize() -> void:
	call_deferred("_check")

class BillingProbe extends RefCounted:
	signal connected
	signal disconnected
	signal connect_error(code: int, message: String)
	signal query_product_details_response(response: Dictionary)
	signal query_purchases_response(response: Dictionary)
	signal on_purchase_updated(response: Dictionary)
	var consumed := PackedStringArray()
	var launches := 0
	func initPlugin() -> void:
		pass
	func startConnection() -> void:
		connected.emit()
	func queryProductDetails(ids: PackedStringArray, type: String) -> void:
		assert("gems_small" in ids and type == "inapp")
	func queryPurchases(type: String, suspended: bool) -> void:
		assert(type == "inapp" and not suspended)
	func purchase(sku: String, option: String, offer: String, personalized: bool) -> Dictionary:
		assert(sku == "gems_small" and option == "base" and offer.is_empty() and not personalized)
		launches += 1
		return {"response_code": 0}
	func consumePurchase(token: String) -> void:
		consumed.append(token)

func _check() -> void:
	var save = root.get_node("SaveManager")
	assert(root.get_node("Config").is_dev_mode() and not FileAccess.file_exists("user://save.json"))
	var dir := DirAccess.open("user://")
	var money = root.get_node("Wallet")
	var energy = root.get_node("Energy")
	var ads = root.get_node("Ads")
	var iap = root.get_node("Iap")
	var billing := BillingProbe.new()
	iap._setup_android(billing)
	var delivery := {"product_ids": PackedStringArray(["gems_small"]), "purchase_state": 1, "quantity": 1, "purchase_token": "token"}
	var update := {"response_code": 0, "purchases": [delivery]}
	var monetization = load("res://scripts/monetization.gd").new()
	root.add_child(monetization)
	_put("save.bak", '{"coins":37,"energy":40}')
	for bad in ['{"version":', '{"version":1,"coins":[]}']:
		_put("save.json", bad)
		assert(save.load_game().coins == 37)
		assert(save.commit({"coins": 38}))
		assert(FileAccess.get_file_as_string("user://save.bak") == '{"coins":37,"energy":40}')
	var future := '{"version":99,"coins":99}'
	_put("save.json", future)
	save.load_game()
	assert(not save.commit({"coins": 999}) and not save.reset())
	assert(FileAccess.get_file_as_string("user://save.json") == future)
	assert(dir.remove("save.json") == OK)
	save.load_game()
	assert(not monetization.grant_purchase("gems_small", "recovery"))
	assert(save.commit({"iap_recovery_blocked": false}))  # Fixture starts a new purchase journal.
	var popup = load("res://scenes/ui/currency_shop.tscn").instantiate()
	root.add_child(popup)
	popup.open_shop("gems")
	var offers: VBoxContainer = popup.get_node("%List")
	var buy_button := func() -> Button: return offers.find_child("Buy_gems_small", true, false) as Button
	assert(offers.find_child("FirstPurchaseBanner", true, false) != null and buy_button.call().disabled)
	var option := {"purchase_option_id": "base", "offer_id": null, "formatted_price": "€1,99"}
	var product := {"product_id": "gems_small", "one_time_purchase_offer_details_list": [option, option]}
	billing.query_product_details_response.emit({"response_code": 0, "product_details": [product]})
	assert(iap.price_for("gems_small").is_empty())
	product.one_time_purchase_offer_details_list = [option]
	billing.query_product_details_response.emit({"response_code": 0, "product_details": [product]})
	assert("€1,99" in buy_button.call().text and not buy_button.call().disabled)
	popup._buy("gems_small")
	popup._buy("gems_small")
	assert(billing.launches == 1 and iap.active_sku == "gems_small")
	var pending := delivery.duplicate()
	pending.purchase_state = 2
	billing.on_purchase_updated.emit({"response_code": 0, "purchases": [pending]})
	assert(not popup.get_node("%Hint").text.is_empty() and billing.consumed.is_empty())
	billing.on_purchase_updated.emit({"response_code": 1})
	assert(iap.active_sku.is_empty() and popup._pending.is_empty())
	assert(popup.get_node("%Hint").text == popup.tr("Покупка отменена."))
	popup._buy("gems_small")
	assert(billing.launches == 2 and dir.make_dir("save.tmp") == OK)
	var before: Dictionary = save.snapshot()
	var balance: int = money.gems()
	billing.on_purchase_updated.emit(update)
	assert(billing.consumed.is_empty() and not iap.can_purchase("gems_small"))
	assert(not save.reset() and save.snapshot() == before and money.gems() == balance)
	var meta = root.get_node("Meta")
	assert(not meta.claim().ok and not meta.claim_pass(1) and meta.can_claim() and save.snapshot() == before)
	var old_energy: int = energy.current()
	monetization.request_rewarded_energy()
	assert(energy.current() == old_energy and monetization.rewarded_energy_today() == 0)
	assert(dir.remove("save.tmp") == OK)
	assert(not monetization.grant_purchase("gems_small", " "))
	billing.query_purchases_response.emit(update)
	assert(money.gems() == balance + 125 and billing.consumed == PackedStringArray(["token"]))
	save.load_game()
	popup.open_shop("gems")
	assert(offers.find_child("FirstPurchaseBanner", true, false) == null and "25" not in buy_button.call().text)
	popup.close()
	billing.query_purchases_response.emit(update)
	assert(billing.consumed == PackedStringArray(["token", "token"]))
	assert(not monetization.grant_purchase("coins_small", "token") and money.gems() == balance + 125)
	assert(monetization.grant_purchase("gems_small", "token2") and money.gems() == balance + 225)
	energy.spend(50)
	old_energy = energy.current()
	var attempts := [0]
	ads.rewarded_earned.connect(func(_placement, _reward):
		attempts[0] += 1)
	monetization.reward_state_changed.connect(func():
		if not monetization.energy_reward_state().available:
			monetization.request_rewarded_energy())
	monetization.request_rewarded_energy()
	assert(attempts[0] == 1 and energy.current() == old_energy + 15)
	ads.rewarded_earned.emit("energy", {"request": 2, "energy": 15})
	assert(energy.current() == old_energy + 15 and monetization.rewarded_energy_today() == 1)
	save.load_game()
	assert(save.get_value("energy") == old_energy + 15 and monetization.rewarded_energy_today() == 1)
	assert(save.commit({"rewarded_energy_count": 5}))
	assert(not monetization.energy_reward_state().available)
	# Drop the reentrant observer before checking the limit's state-change signal.
	for connection in monetization.reward_state_changed.get_connections():
		monetization.reward_state_changed.disconnect(connection.callable)
	monetization.request_rewarded_energy()
	assert(attempts[0] == 2 and monetization.rewarded_energy_today() == 5)
	assert(save.reset() and save.get_value("iap_transactions").has("token"))
	var coins: int = money.coins()
	assert(not meta.claim_pass(2) and meta.claim_pass(1) and not meta.claim_pass(1))
	assert(money.coins() == coins + meta.pass_coins(1))
	save.load_game()
	assert(not meta.claim_pass(1))
	coins = money.coins()
	var daily: Dictionary = meta.claim()
	assert(daily.ok and daily.day == 1 and not meta.claim().ok)
	assert(money.coins() == coins + int(daily.reward.get("coins", 0)))
	save.load_game()
	assert(save.get_value("daily_streak") == 1 and save.get_value("daily_last_day") == meta.local_day())
	var table = load("res://scripts/data/meta.gd")
	var outcomes := {}
	for roll in 100:
		var id: String = table.case_cat(roll)
		outcomes[id] = outcomes.get(id, 0) + 1
	assert(outcomes == table.CASE_WEIGHTS)
	assert(save.commit({"case_keys": 1}))
	assert(dir.make_dir("save.tmp") == OK)
	assert(meta.open_case().is_empty() and meta.case_keys() == 1)
	assert(dir.remove("save.tmp") == OK)
	var result: Dictionary = meta.open_case()
	assert(not result.is_empty() and meta.case_keys() == 0 and meta.is_cat_unlocked(result.id))
	save.load_game()
	var stored: Dictionary = save.get_value("case_result")
	assert(stored.id == result.id and int(stored.gems) == result.gems and meta.open_case().is_empty())
	for id in outcomes:
		if not meta.is_cat_unlocked(id):
			meta.grant_cat(id)
	assert(save.commit({"case_keys": 1}))
	var gems: int = money.gems()
	assert(meta.open_case().gems == table.CASE_DUPLICATE_GEMS and money.gems() == gems + table.CASE_DUPLICATE_GEMS)
	var old_coins: int = money.coins()
	assert(save.commit({"decor": ["sofa", "painting", "garland", "counter", "espresso_machine"],
		"decor_layout": {"sofa": {"tx": 1, "ty": 9, "rot": 1}}, "cafe_layout_version": 0}))
	assert(dir.make_dir("save.tmp") == OK)
	assert(not meta.migrate_cafe() and money.coins() == old_coins)
	assert(dir.remove("save.tmp") == OK)
	assert(meta.migrate_cafe() and money.coins() == old_coins + 2000)
	save.load_game()
	assert(meta.migrate_cafe() and money.coins() == old_coins + 2000)
	assert(save.get_value("decor") == ["sofa", "counter", "espresso_machine"])
	assert(save.get_value("decor_layout").is_empty())
	meta._restore()
	assert(not meta.place_decor("sofa", Vector2i(6, 8)).ok)
	assert(meta.place_decor("espresso_machine", Vector2i(8, 1)).ok and meta.coffee_order_bonus() == 0)
	assert(meta.place_decor("counter", Vector2i(4, 3)).ok and meta.service_open() and meta.coffee_order_bonus() == 1)
	assert(meta.place_decor("sofa", Vector2i(0, 6)).active and meta.guest_patience_bonus() == 5)
	assert(meta.place_decor("sofa", Vector2i(0, 0)).ok and meta.guest_patience_bonus() == 0)
	assert(meta.remove_decor("counter").ok and meta.coffee_order_bonus() == 0)
	var before_purchase: int = money.coins()
	assert(dir.make_dir("save.tmp") == OK)
	assert(not meta.buy_decor("chair").ok and money.coins() == before_purchase and not meta.owns_decor("chair"))
	assert(dir.remove("save.tmp") == OK)
	assert(meta.buy_decor("chair").ok and money.coins() == before_purchase - 200)
	save.load_game()
	meta._restore()
	assert(meta.owns_decor("chair") and meta.is_placed("sofa") and not meta.is_placed("counter"))
	print("Save transactions OK")
	quit()

func _put(name: String, content: String) -> void:
	var file := FileAccess.open("user://" + name, FileAccess.WRITE)
	assert(file != null and file.store_string(content))
	file.close()
