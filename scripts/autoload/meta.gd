extends Node
## Мета-прогрессия (GDD §8): ежедневная награда, коты-помощники, декор кофейни.
## Автолоад: Meta.
##
## Уровень кофейни — это уровень игрока (`Progress.level`), отдельного счётчика
## нет: декор даёт XP, а коты гейтятся уровнем и числом выполненных заказов.
##
## Ключи сохранения: `cats` (массив id), `decor` (массив id),
## `daily_streak` (день стрика 0..7), `daily_last_day` (unix-день последней выдачи),
## `decor_layout` (словарь decor_id → {tx, ty, rot} — свободная расстановка
## мебели по тайлам; старые `decor_placed`/`decor_rot` со слотами переносятся
## в него при загрузке).
## События аналитики (shop_open / daily_reward_claim / cat_unlocked /
## decor_purchased / decor_placed) пишет game.gd — здесь только состояние.

signal daily_changed(streak: int)
signal cat_unlocked(cat: Dictionary)
signal decor_changed(item: Dictionary)
## Предмет поставлен, сдвинут, повёрнут или убран в инвентарь.
signal placement_changed(decor_id: String)

const DATA := preload("res://scripts/data/meta.gd")

var unlocked_cats: Array[String] = []
var owned_decor: Array[String] = []
var daily_streak := 0
var daily_last_day := -1
## Расстановка: decor_id → {"tx", "ty", "rot"} — левый верхний тайл занятой
## области и поворот 0..3 (у невращаемых всегда 0).
var placed: Dictionary = {}


func _ready() -> void:
	SaveManager.ensure_loaded()
	SaveManager.reset_done.connect(_restore)
	_restore()


# --- Ежедневная награда (GDD §8.3) -------------------------------------------

## Доступна ли награда сегодня.
func can_claim() -> bool:
	return _today() > daily_last_day


## Какой день стрика будет выдан следующим (1..DAILY_DAYS).
func next_day() -> int:
	return daily_streak % DATA.DAILY_DAYS + 1 if _today() - daily_last_day <= 1 else 1


## Забрать награду. Возвращает {"ok", "day", "reward", "cat", "gems"}.
## Пропуск дня сбрасывает стрик на 1 (жёсткий режим, GDD §8.3).
func claim() -> Dictionary:
	var today := _today()
	if today <= daily_last_day:
		return {"ok": false, "reason": "Награда уже получена"}
	var day := next_day()
	var reward := DATA.daily_reward(day)
	var changes := Energy.grant_changes(int(reward.get("energy", 0)))
	changes["coins"] = Wallet.coins() + int(reward.get("coins", 0))
	changes["gems"] = Wallet.gems() + int(reward.get("gems", 0))
	changes["case_keys"] = case_keys() + int(reward.get("keys", 0))
	changes["daily_streak"] = day
	changes["daily_last_day"] = today
	if not SaveManager.commit(changes):
		return {"ok": false, "reason": "Не удалось сохранить награду"}
	daily_streak = day
	daily_last_day = today
	if changes.has("energy"):
		Energy.sync_grant()
	Wallet.sync_grant()
	daily_changed.emit(day)
	return {"ok": true, "day": day, "reward": reward}

func case_keys() -> int:
	return int(SaveManager.get_value("case_keys", 0))

func open_case() -> Dictionary:
	if case_keys() < 1:
		return {}
	var id := DATA.case_cat(randi_range(0, 99))
	var duplicate := is_cat_unlocked(id)
	var gems := DATA.CASE_DUPLICATE_GEMS if duplicate else 0
	var result := {"id": id, "gems": gems}
	var changes := {"case_keys": case_keys() - 1, "case_result": result}
	if duplicate:
		changes["gems"] = Wallet.gems() + gems
	else:
		var cats := unlocked_cats.duplicate()
		cats.append(id)
		changes["cats"] = cats
	if not SaveManager.commit(changes):
		return {}
	if duplicate:
		Wallet.sync_grant()
	else:
		sync_granted_cat(id)
	return result

func pass_coins(level: int) -> int:
	# ponytail: free linear track, no season state; tune after economy playtests.
	return 25 * level

func claim_pass(level: int) -> bool:
	if level < 1 or level > Progress.level or level != int(SaveManager.get_value("pass_claimed_through", 0)) + 1:
		return false
	if not SaveManager.commit({"pass_claimed_through": level, "coins": Wallet.coins() + pass_coins(level)}):
		return false
	Wallet.sync_grant()
	return true

# --- Коты (GDD §8.2) ----------------------------------------------------------

func is_cat_unlocked(cat_id: String) -> bool:
	return unlocked_cats.has(cat_id)


func cat_count() -> int:
	return unlocked_cats.size()


## Пассивный бонус котов: +5% монет за заказ за каждого (множитель, ≥1.0).
func cat_bonus(exclude_cat: String = "") -> float:
	var count := unlocked_cats.size() - int(unlocked_cats.has("saffron"))
	# Кот за стойкой (бариста) не работает в зале: его вклад исключаем,
	# иначе перк и пассивка считались бы дважды.
	if not exclude_cat.is_empty() and exclude_cat != "saffron" and unlocked_cats.has(exclude_cat):
		count -= 1
	return 1.0 + float(count) * float(_cfg("cat_bonus_per_cat", 0.05))


## Бонус в процентах — для текста в интерфейсе.
func cat_bonus_percent(exclude_cat: String = "") -> int:
	return int(round((cat_bonus(exclude_cat) - 1.0) * 100.0))


## Проверить условия открытия котов (уровень + число заказов).
## Возвращает список только что открытых котов.
func check_cat_unlocks(orders_done: int) -> Array:
	var opened := []
	for item in DATA.CATS:
		if bool(item.get("chest", false)):
			continue
		var cat_id := String(item.get("id", ""))
		if unlocked_cats.has(cat_id):
			continue
		if Progress.level < int(item.get("level", 1)):
			continue
		if orders_done < int(item.get("orders", 0)):
			continue
		var unlocked: Dictionary = _unlock(cat_id)
		if not unlocked.is_empty():
			opened.append(unlocked)
	return opened


## Текст условия для карточки альбома.
func cat_status(item: Dictionary) -> String:
	if unlocked_cats.has(String(item.get("id", ""))):
		return "В кафе"
	return DATA.cat_requirement(item)


# --- Декор (GDD §8.1) --------------------------------------------------------

func owns_decor(decor_id: String) -> bool:
	return owned_decor.has(decor_id)


func decor_count() -> int:
	return owned_decor.size()


## Купить декор за монеты: списывает монеты и начисляет XP (→ уровень кофейни).
## Возвращает {"ok", "decor", "xp"} либо {"ok": false, "reason"}.
func buy_decor(decor_id: String) -> Dictionary:
	if owns_decor(decor_id):
		return {"ok": false, "reason": "Уже куплено"}
	var item: Dictionary = DATA.decor(decor_id)
	if item.is_empty():
		return {"ok": false, "reason": "Нет такого декора"}
	var cost := int(item.get("cost", 0))
	if Wallet.coins() < cost:
		return {"ok": false, "reason": TranslationServer.translate("Не хватает монет: нужно %d 🪙") % cost}
	var next := owned_decor.duplicate()
	next.append(decor_id)
	var xp := int(item.get("xp", 0))
	var changes := Progress.xp_grant_changes(xp)
	changes["coins"] = Wallet.coins() - cost
	changes["decor"] = next
	if not SaveManager.commit(changes):
		return {"ok": false, "reason": "Не удалось сохранить мебель"}
	owned_decor = next
	Wallet.sync_grant()
	Progress.sync_grant()
	decor_changed.emit(item)
	return {"ok": true, "decor": item, "xp": xp}


# --- Расстановка мебели (GDD §8.1) -------------------------------------------
#
# Свободная расстановка: предмет встаёт на любые тайлы, если его область
# (с учётом поворота) целиком лежит в одной комнате и не пересекается с другой
# мебелью. Состояние — `placed` в сейве под ключом `decor_layout`.

## Стоит ли предмет в кофейне.
func is_placed(decor_id: String) -> bool:
	return placed.has(decor_id)


## Где стоит предмет: {"tx", "ty", "rot"} или пустой словарь.
func placement(decor_id: String) -> Dictionary:
	return placed.get(decor_id, {})


func decor_area(decor_id: String) -> Rect2i:
	var spot := placement(decor_id)
	if spot.is_empty():
		return Rect2i()
	return Rect2i(Vector2i(int(spot["tx"]), int(spot["ty"])), DATA.footprint(DATA.decor(decor_id)))

## Какой предмет занимает тайл ("" — свободно).
func decor_at(tile: Vector2i) -> String:
	for decor_id in placed:
		if decor_area(String(decor_id)).has_point(tile):
			return String(decor_id)
	return ""


## Сколько предметов расставлено.
func placed_count() -> int:
	return placed.size()


## Купленный, но ещё не поставленный декор — для инвентаря кофейни.
func unplaced_decor() -> Array:
	var out := []
	for decor_id in owned_decor:
		if not placed.has(decor_id):
			out.append(DATA.decor(decor_id))
	return out


func can_place(decor_id: String, tile: Vector2i) -> Dictionary:
	var item: Dictionary = DATA.decor(decor_id)
	if item.is_empty():
		return {"ok": false, "reason": "Нет такого предмета"}
	var size := DATA.footprint(item)
	var area := Rect2i(tile, size)
	if DATA.area_room(tile, size).is_empty():
		return {"ok": false, "reason": "Здесь нет места"}
	if DATA.AISLE.intersects(area) or (decor_id != "counter" and DATA.REGISTER_ZONE.intersects(area)):
		return {"ok": false, "reason": "Оставьте проход к кассе"}
	for other in placed:
		if other != decor_id and decor_area(other).intersects(area):
			return {"ok": false, "reason": "Место занято"}
	var zone := DATA.assigned_zone(decor_id)
	var active := zone.has_area() and zone.encloses(area)
	if decor_id == "counter":
		active = active and area.has_point(Vector2i(DATA.AISLE.position.x, DATA.REGISTER_ZONE.position.y))
	elif zone.has_area():
		active = active and service_open()
	return {"ok": true, "active": active, "zone": zone}

func place_decor(decor_id: String, tile: Vector2i) -> Dictionary:
	if not owns_decor(decor_id):
		return {"ok": false, "reason": "Предмет не куплен"}
	var check := can_place(decor_id, tile)
	if not check.ok:
		return check
	var next := placed.duplicate(true)
	next[decor_id] = {"tx": tile.x, "ty": tile.y}
	if not _commit_layout(next):
		return {"ok": false, "reason": "Не удалось сохранить мебель"}
	placement_changed.emit(decor_id)
	return check

func service_open() -> bool:
	var area := decor_area("counter")
	return area.has_area() and DATA.REGISTER_ZONE.encloses(area) and area.has_point(Vector2i(DATA.AISLE.position.x, DATA.REGISTER_ZONE.position.y))

func coffee_order_bonus() -> int:
	var area := decor_area("espresso_machine")
	return int(service_open() and area.has_area() and DATA.COFFEE_ZONE.encloses(area))

func guest_patience_bonus() -> int:
	if not service_open():
		return 0
	var seats := 0
	for id in placed:
		if DATA.assigned_zone(id) == DATA.SEATING_ZONE and DATA.SEATING_ZONE.encloses(decor_area(id)):
			seats += 1
	return mini(seats * 5, 20)

## Убрать предмет в инвентарь (остаётся купленным).
func remove_decor(decor_id: String) -> Dictionary:
	if not placed.has(decor_id):
		return {"ok": false, "reason": "Предмет не стоит в кофейне"}
	var next := placed.duplicate(true)
	next.erase(decor_id)
	if not _commit_layout(next):
		return {"ok": false, "reason": "Не удалось сохранить мебель"}
	placement_changed.emit(decor_id)
	return {"ok": true}

func _commit_layout(next: Dictionary) -> bool:
	if not SaveManager.commit({"cafe_layout_version": 2, "decor_layout": next}):
		return false
	placed = next
	return true

# --- Внутреннее --------------------------------------------------------------

func _restore() -> void:
	unlocked_cats.clear()
	var saved_cats: Array = SaveManager.get_value("cats", [])
	if saved_cats.is_empty():
		saved_cats = ["mocha"]
		SaveManager.set_value("cats", saved_cats)
	for value in saved_cats:
		unlocked_cats.append(String(value))
	owned_decor.clear()
	daily_streak = clampi(int(SaveManager.get_value("daily_streak", 0)), 0, DATA.DAILY_DAYS)
	daily_last_day = maxi(-1, int(SaveManager.get_value("daily_last_day", -1)))
	placed.clear()
	if not migrate_cafe():
		return
	for id: String in SaveManager.get_value("decor", []):
		if not DATA.decor(id).is_empty() and not owned_decor.has(id):
			owned_decor.append(id)
	var layout: Dictionary = SaveManager.get_value("decor_layout", {})
	for id: String in layout:
		var spot = layout[id]
		if not spot is Dictionary or not owns_decor(id) or not spot.get("tx") is float and not spot.get("tx") is int \
				or not spot.get("ty") is float and not spot.get("ty") is int:
			continue
		var tile := Vector2i(int(spot.get("tx", -1)), int(spot.get("ty", -1)))
		if can_place(id, tile).ok:
			placed[id] = {"tx": tile.x, "ty": tile.y}

func migrate_cafe() -> bool:
	if SaveManager.get_value("cafe_layout_version", 0) >= 2:
		return true
	var old: Array = SaveManager.get_value("decor", [])
	if old.is_empty() and not SaveManager.data.has("decor_layout") and not SaveManager.data.has("decor_placed"):
		return true
	var remaining := []
	var refund := 0
	for id in old:
		if remaining.has(id):
			continue
		remaining.append(id)
		refund += int(DATA.WALL_REFUNDS.get(id, 0))
	for id in DATA.WALL_REFUNDS:
		remaining.erase(id)
	return SaveManager.commit({"cafe_layout_version": 2, "decor": remaining, "decor_layout": {},
		"decor_placed": {}, "decor_rot": {}, "coins": int(SaveManager.get_value("coins", 0)) + refund})

## Номер текущего дня по МЕСТНОМУ времени игрока: «новый день» наступает
## в его полночь, а не в полночь UTC (в Москве это было бы 03:00).
## Им же считается дневной лимит rewarded-рекламы (game.gd).
func local_day() -> int:
	var bias_min := int(Time.get_time_zone_from_system().get("bias", 0))
	return int(floor((Time.get_unix_time_from_system() + bias_min * 60.0) / 86400.0))


func seconds_until_daily_reset() -> int:
	var now := int(Time.get_unix_time_from_system())
	var local := now + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return 86400 - posmod(local, 86400)

func _today() -> int:
	return local_day()


func _unlock(cat_id: String) -> Dictionary:
	if cat_id == "" or unlocked_cats.has(cat_id):
		return {}
	var item: Dictionary = DATA.cat(cat_id)
	if item.is_empty():
		return {}
	unlocked_cats.append(cat_id)
	SaveManager.set_value("cats", unlocked_cats)
	cat_unlocked.emit(item)
	return item


func sync_granted_cat(cat_id: String) -> void:
	unlocked_cats.append(cat_id)
	cat_unlocked.emit(DATA.cat(cat_id))

## Публичное открытие кота за покупку/награду. true — кот был открыт сейчас.
func grant_cat(cat_id: String) -> bool:
	return not _unlock(cat_id).is_empty()


func _cfg(key: String, fallback: Variant) -> Variant:
	var value = Config.get_value(key)
	return fallback if value == null else value
