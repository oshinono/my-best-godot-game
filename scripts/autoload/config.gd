extends Node
## Глобальный конфиг и числа баланса.
## Значения по умолчанию лежат локально, при старте могут быть
## перезаписаны удалённым конфигом (server-driven economy, plan §5).

signal config_loaded
signal config_failed(reason: String)

## Пусто = только локальный конфиг. Заполним, когда появится бэкенд.
const REMOTE_CONFIG_URL := ""

## Баланс по умолчанию. Все числа игры держим здесь, не разбрасываем по коду.
var values := {
	# Сетка 7×6.
	"board_width": 7,
	"board_height": 6,
	"board_start_cells": 21,
	"board_cells_per_level": 3,
	"energy_max": 100,
	"energy_regen_seconds": 60,
	"energy_regen_amount": 1,
	"energy_cost_spawn": 1,

	# --- Экономика (docs/GDD.md §25) ---
	"item_value_base": 5,
	"item_value_growth": 2.05,
	"sell_value_mult": 0.6,
	"order_reward_mult": 2.0,
	"order_xp_mult": 0.5,
	"order_speed_bonus": 1.5,
	"order_speed_window_sec": 30,
	"order_reroll_cost_gems": 5,
	"gem_chance_order": 0.1,
	"xp_per_level_base": 50,
	"cafe_level_max": 20,
	"order_slots_start": 2,
	"order_slots_level3": 6,
	"order_slots_level4": 12,
	"generator_unlock_pastry": 4,
	"generator_unlock_flowers": 8,
	"rewarded_energy_amount": 15,
	"rewarded_energy_daily_cap": 5,

	# --- Генераторы на поле (уровни 1..3, сливаются как предметы) ---
	# По уровню генератора: заряды до отдыха, отдых (сек), шанс выдать L2.
	"gen_charges": [6, 9, 12],
	"gen_recharge_sec": [15, 10, 6],
	"gen_bonus_chance": [0.0, 0.15, 0.3],
	# Копия генератора в подарок каждые N уровней кофейни (её можно слить).
	"gen_gift_every_levels": 2,

	# --- «Пузырь»: копия предмета после слияния, забрать за гемы ---
	"bubble_min_level": 4,
	"bubble_chance": 0.12,
	"bubble_seconds": 60,
	"bubble_gems_per_level": 2,

	# --- Подсказка: через N секунд без действий покачать пару для слияния ---
	"idle_hint_seconds": 6,

	# Стартовые гемы для тестов (dev). Перед софт-лончем выставить 0.
	"start_gems": 60,

	# --- Аналитика: PostHog (docs/analytics.md) ---
	# Вставить проектный ключ `phc_...` из настроек проекта PostHog.
	# Пусто = аналитика выключена, пока ключ не задан явно.
	"posthog_api_key": "",
	"posthog_host": "https://eu.i.posthog.com",
	"analytics_enabled": true,
	# false = события не уходят, пока игрок не дал согласие (требование GDPR).
	"analytics_consent_default": false,
	# Как часто отправлять изменяемое состояние игрока ($set) — секунды.
	"analytics_person_interval": 60.0,
	# Профиль устройства и платформы ($set_once): модель, GPU, локаль, экран.
	"analytics_collect_device": true,

	# --- Реклама (docs/platform.md, часть 1) ---
	# true + аддон addons/admob → реальный AdMob, иначе заглушка.
	"ads_use_real": false,
	"ads_interstitial_min_interval_sec": 180,
	# Пусто = берём тестовый unit id Google (см. Ads.TEST_UNITS).
	"admob_rewarded_unit_ios": "",
	"admob_rewarded_unit_android": "",
	"admob_interstitial_unit_ios": "",
	"admob_interstitial_unit_android": "",

	# --- IAP ---
	"iap_use_real": false,
	# Строка через запятую: "gems_small,gems_medium,no_ads" (создать в App Store
	# Connect / Play Console; для техспайка — тестовые товары).
	"iap_products": "gems_small,coins_small",
	"iap_test_sku": "gems_small",
	"iap_first_bonus_gems": 25,
	# Что выдавать за покупку. once=true — только при первой покупке SKU.
	# Гранты применяются в scripts/monetization.gd::_on_purchase_succeeded.
	"iap_grants": {
		"gems_small": {"gems": 100},
		"coins_small": {"coins": 1000},
	},

	# --- Вибрация (GDD §15, docs/platform.md, часть 3) ---
	# Громкостей нет: звука в прототипе не осталось. Силы импульсов и запасной
	# вариант для Android — в scripts/autoload/haptics.gd, состояние — ключ сейва
	# haptics_enabled (он же).

	# --- Мета: коты, ежедневная награда (GDD §8, scripts/data/meta.gd) ---
	# Пассивный бонус за каждого открытого кота: +5% монет за выполненный заказ.
	"cat_bonus_per_cat": 0.05,

	# --- Очередь заказов и перки бариста (docs/GDD.md §26) ---
	"queue_refill_sec": 0.35,
	"queue_patience_sec": 120.0,
	"queue_perk_reward_mult": 1.3,
	"queue_perk_energy_free_chance": 0.2,

	# --- Живая кофейня / Jev System One ---
	"jev_max_cafe_cats": 5,
	"jev_decision_interval_sec": 4.2,
	"jev_attention_threshold": 0.52,
	"jev_vibe_cooldown_sec": 8.0,
	"jev_bubble_duration_sec": 4.2,
	"jev_pet_cooldown_sec": 1.2,
	"jev_rest_min_sec": 7.5,
	"jev_rest_max_sec": 13.0,
	"jev_nap_rest_mult": 1.6,
	"jev_pet_rest_sec": 5.5,
	"jev_idle_wait_min_sec": 2.0,
	"jev_idle_wait_max_sec": 4.2,
	"jev_dialogue_turn_sec": 3.4,
	"jev_dialogue_gap_sec": 0.35,
	"jev_dialogue_cooldown_sec": 14.0,
}

func _ready() -> void:
	_load()


func _load() -> void:
	config_loaded.emit()

	if not REMOTE_CONFIG_URL.is_empty():
		_fetch_remote()


## Явный opt-in при локальном запуске проекта (CLI `-- --dev-tools` или
## `application/config/dev_mode` в `project.godot`); в экспортах всегда false.
static func is_dev_mode() -> bool:
	return OS.has_feature("editor") and (
		OS.get_cmdline_user_args().has("--dev-tools")
		or bool(ProjectSettings.get_setting("application/config/dev_mode", false))
	)


func get_value(key: String) -> Variant:
	return values.get(key)


func _fetch_remote() -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_remote_completed.bind(http))
	var err := http.request(REMOTE_CONFIG_URL)
	if err != OK:
		config_failed.emit("request error %d" % err)
		http.queue_free()


func _on_remote_completed(
	result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, http: HTTPRequest
) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary:
			values.merge(parsed, true)
			config_loaded.emit()
		else:
			config_failed.emit("bad json")
	else:
		config_failed.emit("http %d result %d" % [code, result])
	http.queue_free()
