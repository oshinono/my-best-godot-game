extends RefCounted
## Таблицы мета-прогрессии (GDD §8): ежедневная награда, коты, декор.
## Здесь только данные и хелперы, без состояния — состояние живёт
## в автолоаде scripts/autoload/meta.gd (ключи сейва cats / decor / daily_*).

## Длина стрика ежедневной награды (GDD §8.3).
const DAILY_DAYS := 7

## 7-дневный стрик: монеты / гемы / энергия, 7-й день — ключ от кейса.
const DAILY_REWARDS: Array = [
	{"day": 1, "coins": 150},
	{"day": 2, "energy": 10},
	{"day": 3, "coins": 300},
	{"day": 4, "gems": 5},
	{"day": 5, "coins": 600},
	{"day": 6, "energy": 20},
	{"day": 7, "keys": 1},
]

# Weights are percentage points. Fixed odds, including already unlocked cats.
const CASE_WEIGHTS := {"caramel": 45, "mochi": 35, "star": 15, "saffron": 5}
const CASE_DUPLICATE_GEMS := 15

static func case_cat(roll: int) -> String:
	for id: String in CASE_WEIGHTS:
		roll -= int(CASE_WEIGHTS[id])
		if roll < 0:
			return id
	return ""

## Перки слота бариста (УТП «Живая кофейня», GDD §26). Пустое поле
## `barista_perk` у кота = обычный кот без перка.
const PERK_TEXT := {
	"patience_plus_30": "Гости ждут на 30% дольше",
	"slot_free_20": "20% шанс бесплатного тапа генератора",
	"queue_plus_1": "+1 место в очереди",
	"next_order_x1_3": "+30% монет за выполненный заказ",
	"save_once_per_min": "Раз в минуту гость не уходит",
}

const RARITY_NAMES := {
	"common": "Обычный",
	"rare": "Редкий",
	"epic": "Эпический",
}

const RARITY_ICONS := {
	"common": "⭐",
	"rare": "⭐⭐",
	"epic": "⭐⭐⭐",
}

## Коты (GDD §8.2). `level` — нужный уровень кофейни, `orders` — сколько
## заказов надо выполнить, `chest` — выпадает только из котового сундука.
const CATS: Array = [
	{
		"id": "mocha", "name": "Мокко", "role": "Бариста", "rarity": "common",
		"level": 1, "orders": 0, "barista_perk": "patience_plus_30",
		"story": "Первый кот в кафе. Умеет взбивать молоко так, что пенка стоит горкой.",
	},
	{
		"id": "latte", "name": "Латте", "role": "Официант", "rarity": "common",
		"level": 1, "orders": 3, "barista_perk": "slot_free_20",
		"story": "Носит поднос на хвосте и никогда не проливает ни капли.",
	},
	{
		"id": "bublik", "name": "Бублик", "role": "Пекарь", "rarity": "common",
		"level": 2, "orders": 8, "barista_perk": "queue_plus_1",
		"story": "Просыпается в пять утра, чтобы тесто успело отдохнуть.",
	},
	{
		"id": "tiramisu", "name": "Тирамису", "role": "Гость", "rarity": "common",
		"level": 3, "orders": 15, "barista_perk": "next_order_x1_3",
		"story": "Приходит каждый день в одно и то же время и заказывает одно и то же.",
	},
	{
		"id": "espresso", "name": "Эспрессо", "role": "Старший бариста", "rarity": "rare",
		"level": 5, "orders": 25, "barista_perk": "save_once_per_min",
		"story": "Считает, что хороший день начинается с правильной проливки.",
	},
	{
		"id": "choco", "name": "Шоко", "role": "Кондитер", "rarity": "rare",
		"level": 7, "orders": 35, "barista_perk": "patience_plus_30",
		"story": "Знает тридцать два способа украсить эклер и никому их не рассказывает.",
	},
	{
		"id": "mimi", "name": "Мими", "role": "Гость-критик", "rarity": "rare",
		"level": 9, "orders": 50, "story": "Пишет обзоры кафе в лапку и ставит звёзды без жалости.",
	},
	{
		"id": "flora", "name": "Флора", "role": "Садовник", "rarity": "rare",
		"level": 12, "orders": 70, "story": "Выращивает цветы для букетов на столах и никогда не срезает последний.",
	},
	{
		"id": "caramel", "name": "Карамель", "role": "Шеф-пекарь", "rarity": "epic",
		"level": 14, "orders": 0, "chest": true, "story": "Появилась из котового сундука вместе с запахом карамели.",
	},
	{
		"id": "mochi", "name": "Моти", "role": "Дегустатор", "rarity": "epic",
		"level": 16, "orders": 0, "chest": true, "story": "Мягкая, как рисовое пирожное, и невероятно придирчивая.",
	},
	{
		"id": "velvet", "name": "Бархат", "role": "Инспектор уюта", "rarity": "epic",
		"level": 18, "orders": 100, "story": "Проверяет, удобно ли гостям сидеть, и одобряет только лучшие диваны.",
	},
	{
		"id": "star", "name": "Звёздочка", "role": "Легенда кафе", "rarity": "epic",
		"level": 20, "orders": 0, "chest": true, "story": "О ней пишут в путеводителях. Приходит, когда кафе уже знаменито.",
	},
	{
		"id": "saffron", "name": "Шафран", "role": "Коллекционный кот", "rarity": "rare",
		"chest": true, "cosmetic": true, "story": "Коллекционный кот",
	},
]

## Декор кофейни (GDD §8.1). Покупка за монеты даёт XP; уровни кофейни гейтят котов.
## Каталог напольной мебели. Габариты прежние; используется фасад S.
const DECOR: Array = [
	{"id": "sofa", "name": "Диван у окна", "short": "Диван", "cost": 120, "xp": 40, "w": 2, "h": 1},
	{"id": "armchair", "name": "Кресло", "short": "Кресло", "cost": 180, "xp": 50, "w": 1, "h": 1},
	{"id": "round_table", "name": "Круглый столик", "short": "Столик", "cost": 300, "xp": 70, "w": 1, "h": 1},
	{"id": "chair", "name": "Стул", "short": "Стул", "cost": 200, "xp": 55, "w": 1, "h": 1},
	{"id": "rug", "name": "Пушистый ковёр", "short": "Ковёр", "cost": 250, "xp": 60, "w": 3, "h": 2},
	{"id": "bookshelf", "name": "Полка с книгами", "short": "Полка", "cost": 700, "xp": 130, "w": 1, "h": 1},
	{"id": "counter", "name": "Стойка бара", "short": "Стойка", "cost": 1100, "xp": 160, "w": 3, "h": 1},
	{"id": "fireplace", "name": "Камин", "short": "Камин", "cost": 1600, "xp": 220, "w": 2, "h": 1},
	{"id": "floor_lamp", "name": "Торшер", "short": "Торшер", "cost": 350, "xp": 80, "w": 1, "h": 1},
	{"id": "plant", "name": "Растение в кадке", "short": "Растение", "cost": 260, "xp": 65, "w": 1, "h": 1},
	{"id": "espresso_machine", "name": "Эспрессо-машина", "short": "Кофемашина", "cost": 400, "xp": 90, "w": 1, "h": 1},
	{"id": "display_case", "name": "Витрина с десертами", "short": "Витрина", "cost": 650, "xp": 120, "w": 2, "h": 1},
	{"id": "fridge", "name": "Холодильник", "short": "Холодильник", "cost": 800, "xp": 140, "w": 1, "h": 1},
	{"id": "prep_table", "name": "Стол для готовки", "short": "Стол", "cost": 950, "xp": 150, "w": 2, "h": 1},
	{"id": "oven", "name": "Печь", "short": "Печь", "cost": 900, "xp": 145, "w": 1, "h": 1},
	{"id": "shelf", "name": "Стеллаж", "short": "Стеллаж", "cost": 550, "xp": 110, "w": 1, "h": 1},
	{"id": "terrace_table", "name": "Столик на террасе", "short": "Столик", "cost": 900, "xp": 150, "w": 1, "h": 1},
	{"id": "umbrella", "name": "Полосатый зонт", "short": "Зонт", "cost": 1200, "xp": 180, "w": 1, "h": 1},
	{"id": "wicker_chair", "name": "Плетёное кресло", "short": "Кресло", "cost": 1000, "xp": 155, "w": 1, "h": 1},
	{"id": "planter", "name": "Кашпо с цветами", "short": "Кашпо", "cost": 800, "xp": 140, "w": 1, "h": 1},
	{"id": "flower_bed", "name": "Клумба с ромашками", "short": "Клумба", "cost": 1800, "xp": 240, "w": 2, "h": 1},
	{"id": "bench", "name": "Садовая скамья", "short": "Скамья", "cost": 1700, "xp": 230, "w": 2, "h": 1},
	{"id": "fountain", "name": "Фонтан с карпами", "short": "Фонтан", "cost": 2400, "xp": 300, "w": 2, "h": 2},
	{"id": "tree", "name": "Дерево", "short": "Дерево", "cost": 2600, "xp": 320, "w": 1, "h": 1},
	{"id": "bush", "name": "Куст", "short": "Куст", "cost": 2200, "xp": 280, "w": 1, "h": 1},
]

const WALL_REFUNDS := {"painting": 500, "garland": 1500}
const ROOMS := [{"id": "cafe", "name": "Кофейня", "floor": "E8D6BE", "tx": 0, "ty": 0, "w": 12, "h": 10}]
const ENTRANCE := Vector2i(6, 9)
const AISLE := Rect2i(6, 4, 1, 6)
const REGISTER_ZONE := Rect2i(4, 3, 5, 1)
const COFFEE_ZONE := Rect2i(8, 0, 4, 3)
const SEATING_ZONE := Rect2i(0, 5, 5, 5)

static func assigned_zone(id: String) -> Rect2i:
	match id:
		"counter": return REGISTER_ZONE
		"espresso_machine": return COFFEE_ZONE
		"sofa", "armchair", "chair", "wicker_chair", "bench": return SEATING_ZONE
	return Rect2i()

## Индексы id → запись: кофейня ищет декор и слоты в циклах на каждое касание.
## Строятся при первом обращении (таблицы — константы, не меняются).
static var _index := {}


static func _by_id(table_name: String, table: Array, id: String) -> Dictionary:
	if not _index.has(table_name):
		var map := {}
		for item in table:
			map[String(item.get("id", ""))] = item
		_index[table_name] = map
	return (_index[table_name] as Dictionary).get(id, {})


## Кот по id. Пустой словарь, если такого нет.
static func cat(cat_id: String) -> Dictionary:
	return _by_id("cats", CATS, cat_id)


## Предмет декора по id. Пустой словарь, если такого нет.
static func decor(decor_id: String) -> Dictionary:
	return _by_id("decor", DECOR, decor_id)


## Награда за день стрика (1..DAILY_DAYS); вне диапазона — ближайшая.
static func daily_reward(day: int) -> Dictionary:
	var index := clampi(day - 1, 0, DAILY_REWARDS.size() - 1)
	return DAILY_REWARDS[index]


## Коты, которые выпадают только из сундука (эпики).
static func chest_cats() -> Array:
	var out := []
	for item in CATS:
		if bool(item.get("chest", false)):
			out.append(item)
	return out


static func rarity_name(rarity: String) -> String:
	return String(RARITY_NAMES.get(rarity, rarity))


static func rarity_icon(rarity: String) -> String:
	return String(RARITY_ICONS.get(rarity, "⭐"))


## Число звёзд редкости (1..3) — для иконки/подписи.
static func rarity_stars(rarity: String) -> int:
	return rarity_icon(rarity).length()


## Запись кота по id. Пустой словарь — такого кота нет.
static func cat_by_id(cat_id: String) -> Dictionary:
	return cat(cat_id)

## Перк кота в слоте бариста. Пустая строка — перка нет.
static func barista_perk(cat_id: String) -> String:
	return String(cat_by_id(cat_id).get("barista_perk", ""))

## Описание перка для попапа смены бариста.
static func perk_text(perk: String) -> String:
	return String(PERK_TEXT.get(perk, "Без особого таланта"))

## Условие открытия кота словарем — для карточек альбома.
static func cat_requirement(item: Dictionary) -> String:
	if bool(item.get("chest", false)):
		return "Из котового сундука"
	var level := int(item.get("level", 1))
	var orders := int(item.get("orders", 0))
	if orders > 0:
		return TranslationServer.translate("Уровень %d и %d заказов") % [level, orders]
	return TranslationServer.translate("Уровень кофейни %d") % level


## Короткая подпись предмета для слота расстановки.
static func decor_short(item: Dictionary) -> String:
	var short_name := String(item.get("short", ""))
	if short_name != "":
		return short_name
	return String(item.get("name", ""))


static func footprint(item: Dictionary) -> Vector2i:
	return Vector2i(int(item.get("w", 1)), int(item.get("h", 1)))

## Комната, которой принадлежит тайл. Пустой словарь — тайл вне плана.
static func room_at(tile: Vector2i) -> Dictionary:
	for item in ROOMS:
		var tx := int(item["tx"])
		var ty := int(item["ty"])
		if tile.x >= tx and tile.x < tx + int(item["w"]) \
				and tile.y >= ty and tile.y < ty + int(item["h"]):
			return item
	return {}


## Комната, в которую целиком помещается область (tx, ty, size). Пустой
## словарь — область вылезает за пол или лежит на стыке двух комнат
## (между комнатами стоят стены, мебель через них не ставим).
static func area_room(tile: Vector2i, size: Vector2i) -> Dictionary:
	var found := room_at(tile)
	if found.is_empty():
		return {}
	var far := tile + size - Vector2i.ONE
	if room_at(far) != found:
		return {}
	return found


static func decor_sprite(decor_id: String) -> String:
	var flat := "res://assets/decor/%s_S.png" % decor_id
	return flat if ResourceLoader.exists(flat) else "res://assets/decor/%s/%s_S.png" % [decor_id, decor_id]
