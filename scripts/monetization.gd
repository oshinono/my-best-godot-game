extends Node

## Монетизация: rewarded-энергия, interstitial, консент и покупки (IAP), а также
## кнопки техспайка в настройках (docs/platform.md, часть 1, docs/GDD.md §6, §9).
## Дочерний узел Game: слушает автолоады Ads/Iap, начисляет награды через
## Wallet/Energy/Meta, а с интерфейсом говорит только сигналами.
##
## Ключи сейва: `iap_owned` (купленные sku), `rewarded_energy_day` и
## `rewarded_energy_count` (лимит rewarded-энергии на день).

## Сообщение игроку (тост). kind: "info" | "error" | "success".
signal toast_requested(text: String, kind: String, icon: Texture2D)
## Поменялась доступность «энергии за рекламу» — перерисовать экран энергии.
signal reward_state_changed

## Силы вибрации — константой скрипта, см. комментарий у HAPTICS в game.gd.
const HAPTICS := preload("res://scripts/autoload/haptics.gd")
const ENERGY_ICON := preload("res://assets/ui/theme/icon_energy.png")


const META_DATA := preload("res://scripts/data/meta.gd")

var _reward_in_flight := false
var _reward_request := 0

func _ready() -> void:
	Iap.grant_purchase = grant_purchase
	Ads.rewarded_earned.connect(_on_rewarded_earned)
	Ads.rewarded_failed.connect(_on_rewarded_failed)
	Ads.interstitial_shown.connect(_on_interstitial_shown)
	Ads.interstitial_failed.connect(_on_interstitial_failed)
	Ads.consent_finished.connect(_on_consent_finished)
	Iap.purchase_failed.connect(_on_purchase_failed)
	Iap.purchases_restored.connect(_on_purchases_restored)


# --- Rewarded-энергия (docs/GDD.md §6, §9) -----------------------------------

## Кнопка «энергия за рекламу» на экране энергии.
func request_rewarded_energy() -> void:
	if _reward_in_flight:
		return
	var amount := int(_cfg_num("rewarded_energy_amount", 15.0))
	var cap := int(_cfg_num("rewarded_energy_daily_cap", 5.0))
	if cap > 0 and rewarded_energy_today() >= cap:
		_toast(TranslationServer.translate("Лимит rewarded за сегодня исчерпан (%d)") % cap, "error")
		reward_state_changed.emit()
		return
	Haptics.selection()
	Haptics.mute_for_ads(true)
	Analytics.log_event("rewarded_started", {"placement": "energy"})
	_reward_in_flight = true
	_reward_request += 1
	reward_state_changed.emit()
	Ads.show_rewarded("energy", {"energy": amount, "request": _reward_request})


## Состояние кнопки в попапе энергии: {available, text, hint}.
func energy_reward_state() -> Dictionary:
	var amount := int(_cfg_num("rewarded_energy_amount", 15.0))
	var cap := int(_cfg_num("rewarded_energy_daily_cap", 5.0))
	var left := maxi(0, cap - rewarded_energy_today())
	var available := cap <= 0 or left > 0
	var hint := TranslationServer.translate("Осталось сегодня: %d") % left
	if not available:
		hint = "Лимит на сегодня исчерпан — приходи завтра"
	return {"available": available and not _reward_in_flight, "text": TranslationServer.translate("+%d энергии за рекламу") % amount, "hint": hint}


func rewarded_energy_today() -> int:
	var day := Meta.local_day()
	if int(SaveManager.get_value("rewarded_energy_day", -1)) != day:
		return 0
	return int(SaveManager.get_value("rewarded_energy_count", 0))


func _on_rewarded_earned(placement: String, reward: Dictionary) -> void:
	if placement != "energy":
		Haptics.mute_for_ads(false)
		return
	if not _reward_in_flight or reward.get("request") != _reward_request:
		return
	var amount := int(reward.get("energy", 0))
	var changes := Energy.grant_changes(amount)
	changes["rewarded_energy_day"] = Meta.local_day()
	changes["rewarded_energy_count"] = rewarded_energy_today() + 1
	if amount <= 0 or not SaveManager.commit(changes):
		_on_rewarded_failed(placement, "reward_not_saved")
		return
	Energy.sync_grant()
	Haptics.mute_for_ads(false)
	Haptics.selection(HAPTICS.Strength.MEDIUM)
	_reward_in_flight = false
	Analytics.log_event("rewarded_completed", {"placement": placement, "amount": amount})
	_toast(TranslationServer.translate("Энергия: +%d") % amount, "success", ENERGY_ICON)
	reward_state_changed.emit()

func _on_rewarded_failed(placement: String, reason: String) -> void:
	if placement == "energy":
		_reward_in_flight = false
	Haptics.mute_for_ads(false)
	Haptics.selection(HAPTICS.Strength.MEDIUM)
	Analytics.log_event("rewarded_failed", {"placement": placement, "reason": reason})
	_toast(TranslationServer.translate("Реклама недоступна: %s") % reason, "error")
	reward_state_changed.emit()


# --- Техспайк: реклама, консент, покупки (docs/platform.md, часть 1) ----------------

## Кнопки в настройках прототипа: проверяем рекламу/консент/IAP на устройстве.
## action: "rewarded" | "interstitial" | "consent" | "restore".
func technospike(action: String) -> void:
	if not Config.is_dev_mode():
		_toast("Функция разработчика недоступна", "error")
		return
	Analytics.log_event("technospike_action", {"action": action})
	match action:
		"rewarded":
			if _reward_in_flight:
				return
			_toast("Техспайк: запрашиваем rewarded…", "info")
			Haptics.mute_for_ads(true)
			Ads.show_rewarded("technospike", {})
		"interstitial":
			_toast("Техспайк: запрашиваем interstitial…", "info")
			Haptics.mute_for_ads(true)
			Ads.show_interstitial("technospike")
		"consent":
			_toast("Техспайк: запрашиваем консент…", "info")
			Ads.request_consent()
		"restore":
			_toast("Техспайк: восстановление покупок…", "info")
			Iap.restore()
		_:
			_toast(TranslationServer.translate("Неизвестное действие техспайка: %s") % action, "error")


func _on_interstitial_shown(placement: String) -> void:
	Haptics.mute_for_ads(false)
	Analytics.log_event("interstitial_shown", {"placement": placement})
	_toast(TranslationServer.translate("Interstitial показан (%s)") % placement, "success")


func _on_interstitial_failed(placement: String, reason: String) -> void:
	Haptics.mute_for_ads(false)
	Analytics.log_event("interstitial_failed", {"placement": placement, "reason": reason})
	_toast(TranslationServer.translate("Interstitial недоступен: %s") % reason, "error")


func _on_consent_finished(ok: bool, reason: String) -> void:
	Analytics.log_event("consent_finished", {"ok": ok, "reason": reason})
	if ok:
		Analytics.set_consent(true)
		_toast(TranslationServer.translate("Консент получен (%s)") % reason, "success")
	else:
		# Без согласия аналитика не должна отправлять события.
		Analytics.set_consent(false)
		_toast(TranslationServer.translate("Консент не получен: %s") % reason, "error")


# --- Покупки -------------------------------------------------------------------

func grant_purchase(sku: String, token: String) -> bool:
	if token.strip_edges().is_empty() or not SaveManager.can_write() or SaveManager.get_value("iap_recovery_blocked", false):
		return false
	var grants = Config.get_value("iap_grants")
	var grant = grants.get(sku) if grants is Dictionary else null
	if not grant is Dictionary:
		return false
	var ledger: Dictionary = SaveManager.get_value("iap_transactions", {}).duplicate()
	if ledger.has(token):
		return ledger[token] == sku
	var owned: Array = SaveManager.get_value("iap_owned", []).duplicate()
	var changes := {"iap_transactions": ledger, "iap_owned": owned}
	var cat := ""
	if not grant.get("once", false) or not owned.has(sku):
		changes.merge(Energy.grant_changes(int(grant.get("energy", 0))))
		changes["coins"] = Wallet.coins() + int(grant.get("coins", 0))
		changes["gems"] = Wallet.gems() + int(grant.get("gems", 0))
		var cat_id := String(grant.get("cat", ""))
		if not META_DATA.cat(cat_id).is_empty() and not Meta.is_cat_unlocked(cat_id):
			cat = cat_id
			changes["cats"] = Meta.unlocked_cats.duplicate()
			changes["cats"].append(cat)
	if not owned.has(sku):
		owned.append(sku)
	if sku == "gems_small" and not token.begins_with("dev:") and not bool(SaveManager.get_value("iap_first_bonus", false)):
		changes["gems"] = int(changes.get("gems", Wallet.gems())) + int(Config.get_value("iap_first_bonus_gems"))
		changes["iap_first_bonus"] = true
	ledger[token] = sku
	if not SaveManager.commit(changes):
		return false
	if not cat.is_empty():
		Meta.sync_granted_cat(cat)
	if changes.has("energy"):
		Energy.sync_grant()
	if changes.has("coins") or changes.has("gems"):
		Wallet.sync_grant()
	Haptics.selection(HAPTICS.Strength.HEAVY)
	Analytics.log_event("purchase_succeeded", {"sku": sku})
	_toast(TranslationServer.translate("Покупка ок: %s%s") % [sku, ""], "success")
	return true

func _on_purchase_failed(sku: String, reason: String) -> void:
	Haptics.selection(HAPTICS.Strength.MEDIUM)
	Analytics.log_event("purchase_failed", {"sku": sku, "reason": reason})
	_toast(TranslationServer.translate("Покупка не прошла (%s): %s") % [sku, reason], "error")


func _on_purchases_restored(skus: PackedStringArray) -> void:
	_toast(TranslationServer.translate("Восстановлено покупок: %d") % skus.size(), "success")

func _toast(text: String, kind := "info", icon: Texture2D = null) -> void:
	toast_requested.emit(text, kind, icon)


func _cfg_num(key: String, fallback: float) -> float:
	var value = Config.get_value(key)
	return float(value) if value != null else fallback
