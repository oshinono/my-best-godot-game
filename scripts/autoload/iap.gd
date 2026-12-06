extends Node

## Обёртка над покупками. См. docs/platform.md, часть 1.
##
## iOS отключён до адаптера с ручным finish по ID транзакции.
## Android: синглтон GodotGooglePlayBilling.
##
## При отсутствии SDK покупка отклоняется. Тестовый успех — только
## при явном --dev-tools в редакторной сборке.
## Серверную валидацию чеков добавим в фазе 3 (plan §3).

signal purchase_succeeded(sku: String, receipt: Dictionary)
signal purchase_failed(sku: String, reason: String)
signal purchase_pending(sku: String)
signal products_changed
signal purchases_restored(skus: PackedStringArray)

## Состояния покупки Google Play: 1 — оплачено, 2 — ожидает оплаты (наличные,
## банковский перевод): это не ошибка, покупка придёт позже через purchase_updated.
const ANDROID_PURCHASED := 1
const ANDROID_PENDING := 2

## Включены ли реальные покупки (ставится из Config.iap_use_real при _ready()).
var use_real_iap := false
## Что уже куплено в этой сессии/на устройстве (дублирует SaveManager в game.gd).
var owned: Dictionary = {}

var _android: Object
var _android_ready := false
var _offers := {}
var products_loading := false
var active_sku := ""
var _unsaved_skus := {}
var grant_purchase: Callable:
	set(value):
		grant_purchase = value
		if _android_ready and value.is_valid():
			restore()


func _ready() -> void:
	use_real_iap = bool(_cfg("iap_use_real", false))
	if not use_real_iap:
		print("[Iap] заглушка: Config.iap_use_real = false")
		return
	var platform := OS.get_name()
	if platform == "Android" and Engine.has_singleton("GodotGooglePlayBilling"):
		_setup_android(Engine.get_singleton("GodotGooglePlayBilling"))
	else:
		print("[Iap] плагин покупок не найден (%s)" % platform)


func store_available() -> bool:
	return _android_ready and SaveManager.can_write() and not SaveManager.get_value("iap_recovery_blocked", false)

func test_available() -> bool:
	return _android == null and Config.is_dev_mode()

func price_for(sku: String) -> String:
	return _offers[sku]["formatted_price"] if _android_ready and _offers.has(sku) else ""

func can_purchase(sku: String) -> bool:
	return store_available() and active_sku.is_empty() and not _unsaved_skus.has(sku) and not price_for(sku).is_empty()

func purchase(sku: String) -> void:
	if _android != null:
		if not active_sku.is_empty():
			return
		if not can_purchase(sku):
			purchase_failed.emit(sku, "store_unavailable")
			return
		active_sku = sku
		var response: Dictionary = _android.purchase(sku, _offers[sku]["purchase_option_id"], "", false)
		if response.get("response_code", -1) != 0:
			_on_android_update(response)
		return
	if not test_available():
		purchase_failed.emit(sku, "store_unavailable")
		return
	print("[Iap] purchase (stub): %s" % sku)
	if not grant_purchase.is_valid() or not grant_purchase.call(sku, "dev:" + Crypto.new().generate_random_bytes(16).hex_encode()):
		purchase_failed.emit(sku, "grant_not_saved")
		return
	owned[sku] = true
	purchase_succeeded.emit(sku, {"stub": true})


func restore() -> void:
	if _android != null:
		if store_available():
			_android.queryPurchases("inapp", false)
		return
	if not Config.is_dev_mode():
		purchases_restored.emit(PackedStringArray())
		return
	purchases_restored.emit(PackedStringArray(owned.keys()))


func is_owned(sku: String) -> bool:
	return owned.get(sku, false)


# --- Android -----------------------------------------------------------------

func _setup_android(billing: Object) -> void:
	# ponytail: Google Play Billing 3.3.0 JNI API only; no legacy plugin adapter.
	_android = billing
	if not billing.has_method("initPlugin") or not billing.has_signal("on_purchase_updated"):
		push_warning("Iap: Google Play Billing 3.3.0 API unavailable")
		return
	products_loading = true
	_android.connected.connect(_on_android_connected)
	_android.disconnected.connect(_on_android_disconnected)
	_android.connect_error.connect(func(_code: int, _message: String) -> void: _on_android_disconnected())
	_android.query_product_details_response.connect(_on_android_products)
	_android.query_purchases_response.connect(_on_android_restore)
	_android.on_purchase_updated.connect(_on_android_update)
	_android.initPlugin()
	_android.startConnection()

func _on_android_connected() -> void:
	_android_ready = true
	products_loading = true
	products_changed.emit()
	_android.queryProductDetails(_product_ids(), "inapp")
	if grant_purchase.is_valid():
		restore()

func _on_android_disconnected() -> void:
	_android_ready = false
	products_loading = false
	_offers.clear()
	products_changed.emit()

func _on_android_products(response: Dictionary) -> void:
	_offers.clear()
	products_loading = false
	if response.get("response_code", -1) == 0:
		var wanted := _product_ids()
		for product in response.get("product_details", []):
			if not product is Dictionary or product.get("product_id", "") not in wanted:
				continue
			var offers = product.get("one_time_purchase_offer_details_list")
			if not offers is Array:
				continue
			# Single base option per SKU. Never quote an ambiguous or promotional price.
			var base: Array = offers.filter(func(offer): return offer is Dictionary and offer.get("offer_id") in [null, ""])
			if base.size() == 1 and base[0].get("purchase_option_id") is String and not base[0]["purchase_option_id"].is_empty() \
					and base[0].get("formatted_price") is String and not base[0]["formatted_price"].strip_edges().is_empty():
				_offers[product["product_id"]] = base[0]
	products_changed.emit()

func _on_android_update(response: Dictionary) -> void:
	var code = response.get("response_code", -1)
	if code != 0:
		if not active_sku.is_empty():
			var sku := active_sku
			active_sku = ""
			purchase_failed.emit(sku, "cancelled" if code == 1 else "billing_error")
		return
	_on_android_restore(response)


func _on_android_purchase(data: Dictionary) -> void:
	var ids = data.get("product_ids")
	if not (ids is Array or ids is PackedStringArray) or ids.size() != 1 or not ids[0] is String:
		return
	var sku: String = ids[0]
	var state = data.get("purchase_state")
	if sku not in _product_ids() or not state is int or data.get("quantity") != 1:
		return
	if state == ANDROID_PENDING:
		if sku == active_sku:
			purchase_pending.emit(sku)
		return
	if state != ANDROID_PURCHASED:
		return
	var token = data.get("purchase_token")
	var ok: bool = token is String and not token.strip_edges().is_empty() and grant_purchase.is_valid() and grant_purchase.call(sku, token)
	if sku == active_sku:
		active_sku = ""
	if not ok:
		_unsaved_skus[sku] = true
		purchase_failed.emit(sku, "grant_not_saved")
		return
	_unsaved_skus.erase(sku)
	owned[sku] = true
	if _is_consumable(sku):
		_android.consumePurchase(token)
	elif not data.get("is_acknowledged", false):
		_android.acknowledgePurchase(token)
	purchase_succeeded.emit(sku, data)

## Расходуемый ли SKU: true, если грант без once (см. Config.iap_grants).
func _is_consumable(sku: String) -> bool:
	var table = Config.get_value("iap_grants")
	if typeof(table) != TYPE_DICTIONARY:
		return false
	var raw = (table as Dictionary).get(sku)
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	return not bool((raw as Dictionary).get("once", false))


func _on_android_restore(response: Dictionary) -> void:
	if response.get("response_code", -1) != 0:
		return
	for entry in response.get("purchases", []):
		if entry is Dictionary:
			_on_android_purchase(entry)

# --- Общее -------------------------------------------------------------------

## Список товаров из Config: "gems_small,gems_medium,no_ads" → PackedStringArray.
func _product_ids() -> PackedStringArray:
	var raw := String(_cfg("iap_products", ""))
	var result := PackedStringArray()
	for part in raw.split(",", false):
		var id := part.strip_edges()
		if not id.is_empty():
			result.append(id)
	if result.is_empty():
		var test := String(_cfg("iap_test_sku", ""))
		if not test.is_empty():
			result.append(test)
	return result


func _cfg(key: String, fallback: Variant) -> Variant:
	var value = Config.get_value(key)
	return fallback if value == null else value
