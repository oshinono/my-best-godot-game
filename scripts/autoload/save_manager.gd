extends Node
## Локальное сохранение (JSON в user://).
## Облако добавим позже через REST/HTTPRequest.
##
## Запись отложенная и единая для всей игры: set_value() и request_save()
## заводят таймер SAVE_DELAY — серия действий (тап-тап-слияние) пишет файл один
## раз. На сворачивании/закрытии пишем сразу (flush, см. _notification).
## Состояние, которое живёт не в `data`, а в узлах сцены (поле, заказы), сцена
## отдаёт через провайдер: register_provider(callable → Dictionary ключ → значение),
## провайдеры опрашиваются перед каждой записью.

signal saved
signal loaded(data: Dictionary)
## Данные сейва заменены целиком (сброс прогресса из настроек или откат после
## самопроверки): автолоады перечитывают своё состояние.
signal reset_done

const SAVE_PATH := "user://save.json"
const TMP_PATH := "user://save.tmp"
const BACKUP_PATH := "user://save.bak"
const SAVE_VERSION := 1
## Задержка отложенной записи, с.
const SAVE_DELAY := 1.5

var data: Dictionary = {}

var _loaded := false
var _write_blocked := false
var _timer: Timer
## Провайдеры состояния сцены: Callable() -> Dictionary.
var _providers: Array[Callable] = []
## > 0 — запись запрещена (самопроверка гоняет настоящие данные).
var _suspended := 0


func _ready() -> void:
	ensure_loaded()
	var saved_locale := String(get_value("locale", ""))
	if not saved_locale.is_empty():
		TranslationServer.set_locale(saved_locale)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SAVE_DELAY
	_timer.timeout.connect(flush)
	add_child(_timer)


func _notification(what: int) -> void:
	# Сворачивание, потеря фокуса и закрытие — пишем немедленно: отложенный
	# таймер может уже не успеть. Уведомления окна доходят до всех узлов дерева.
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, \
				NOTIFICATION_APPLICATION_FOCUS_OUT:
			flush()


## Сейв читается с диска один раз: автолоады и game.gd зовут это в своём
## _ready() — порядок автолоадов не важен, а повторный разбор JSON и затирание
## уже изменённых в памяти данных (оффлайн-реген энергии) исключены.
func ensure_loaded() -> void:
	if not _loaded:
		load_game()


func load_game() -> Dictionary:
	_loaded = true
	var main = _read_json(SAVE_PATH)
	var backup = _read_json(BACKUP_PATH)
	_write_blocked = _future(main) or _future(backup)
	var parsed = main if _valid(main) else backup if _valid(backup) else null
	if parsed == null and (FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(BACKUP_PATH)):
		_write_blocked = true
	if _write_blocked:
		push_warning("SaveManager: несовместимый или нечитаемый сейв; запись отключена")
	# save.tmp — незавершённая транзакция, не источник прогресса.
	data = _migrate(parsed) if parsed is Dictionary else _default_data()
	if parsed != null and parsed == backup and not _valid(main):
		push_warning("SaveManager: загружена резервная копия; покупки отключены")
		# ponytail: backup может не знать последнюю выдачу; восстановление покупок требует серверного журнала.
		data["iap_recovery_blocked"] = true
	loaded.emit(data)
	return data

# --- Отложенная запись ---------------------------------------------------------

## Запросить сохранение: файл запишется через SAVE_DELAY (один раз на серию).
func request_save() -> void:
	if _write_blocked or _suspended > 0 or _timer == null or not _timer.is_inside_tree():
		return
	if _timer.is_stopped():
		_timer.start()


## Записать сейв прямо сейчас (таймер, сворачивание, покупки за деньги):
## опросить провайдеров сцены и сохранить.
func can_write() -> bool:
	return not _write_blocked and _suspended == 0

func flush() -> bool:
	return commit({})

## Транзакция: сначала диск, затем RAM и сигналы.
func commit(changes: Dictionary) -> bool:
	if _write_blocked or _suspended > 0:
		return false
	var next := snapshot()
	for provider in _providers.duplicate():
		if not provider.is_valid():
			_providers.erase(provider)
			continue
		var state = provider.call()
		if state is Dictionary:
			next.merge(state, true)
	next.merge(changes, true)
	if not _write(next):
		return false
	if _timer != null:
		_timer.stop()
	data = next
	saved.emit()
	return true

## Сцена отдаёт своё состояние (поле, заказы) перед каждой записью.
func register_provider(provider: Callable) -> void:
	if not _providers.has(provider):
		_providers.append(provider)


func unregister_provider(provider: Callable) -> void:
	_providers.erase(provider)


## Запретить/разрешить запись (вложенные вызовы считаются). Самопроверка
## и сброс прогресса не должны записать промежуточное состояние.
func suspend(value: bool) -> void:
	_suspended = maxi(0, _suspended + (1 if value else -1))
	if _suspended > 0 and _timer != null:
		_timer.stop()


## Глубокая копия данных (откат после самопроверки).
func snapshot() -> Dictionary:
	return data.duplicate(true)


## Вернуть данные из snapshot(): автолоады перечитают их по reset_done.
## Файл не пишется — на диске и так состояние до самопроверки.
func restore_snapshot(copy: Dictionary) -> void:
	data = copy.duplicate(true)
	reset_done.emit()


func _write(next: Dictionary) -> bool:
	next["version"] = SAVE_VERSION
	next["saved_at"] = Time.get_unix_time_from_system()
	var dir := DirAccess.open("user://")
	var f := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if dir == null or f == null:
		return false
	var stored := f.store_string(JSON.stringify(next, "  "))
	f.flush()
	var error := f.get_error()
	f.close()
	if not stored or error != OK or not _valid(_read_json(TMP_PATH)):
		return false
	# Не затирать рабочий backup повреждённым основным файлом.
	if _valid(_read_json(SAVE_PATH)):
		if dir.copy(SAVE_PATH, "user://save.bak.tmp") != OK or not _valid(_read_json("user://save.bak.tmp")):
			return false
		if dir.rename("save.bak.tmp", "save.bak") != OK:
			return false
	return dir.rename("save.tmp", "save.json") == OK

func get_value(key: String, default_value: Variant = null) -> Variant:
	return data.get(key, default_value)


## Любое изменение данных заводит отложенную запись.
func set_value(key: String, value: Variant) -> void:
	data[key] = value
	request_save()


## Удалить ключ (миграция убранных фич); запись — отложенная, если ключ был.
func erase_value(key: String) -> void:
	if data.erase(key):
		request_save()


## Сброс прогресса: провайдеров сцены не опрашиваем — старое поле не должно
## попасть в свежий сейв (сцена перезагружается следом).
func reset() -> bool:
	if not Config.is_dev_mode() or _write_blocked or _suspended > 0:
		return false
	var next := _default_data()
	# Сброс прогресса не превращает оплаченные транзакции в новые.
	for key in ["iap_transactions", "iap_owned", "iap_recovery_blocked", "iap_first_bonus"]:
		if data.has(key):
			next[key] = data[key]
	if not _write(next):
		return false
	if _timer != null:
		_timer.stop()
	_providers.clear()
	data = next
	reset_done.emit()
	saved.emit()
	return true

func _default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"energy": 100,
		"coins": 0,
		"board": [],
		"orders_done": 0,
	}


func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


func _future(raw: Variant) -> bool:
	return raw is Dictionary and _number(raw.get("version")) and raw["version"] > SAVE_VERSION

func _number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))

func _valid(raw: Variant) -> bool:
	if not raw is Dictionary or _future(raw):
		return false
	var version = raw.get("version", 0)
	if not _number(version) or version < 0 or version != int(version):
		return false
	for key in ["energy", "energy_ts", "energy_next_ts", "saved_at", "coins", "gems", "xp",
			"cafe_level", "pass_claimed_through", "cafe_layout_version", "case_keys", "orders_done", "daily_streak", "daily_last_day", "rewarded_energy_day",
			"rewarded_energy_count", "customers_served_total", "customers_lost_total"]:
		if raw.has(key) and not _number(raw[key]):
			return false
	for key in ["board", "orders", "storage", "cats", "decor", "iap_owned"]:
		if raw.has(key) and not raw[key] is Array:
			return false
	for key in ["decor_layout", "decor_placed", "decor_rot", "discovered", "case_result", "iap_transactions"]:
		if raw.has(key) and not raw[key] is Dictionary:
			return false
	for key in ["haptics_enabled", "sound_enabled", "iap_recovery_blocked", "iap_first_bonus"]:
		if raw.has(key) and not raw[key] is bool:
			return false
	for key in ["board", "storage", "orders"]:
		for entry in raw.get(key, []):
			if not entry is Dictionary:
				return false
			if key != "orders":
				if not _valid_item(entry):
					return false
				continue
			var items = entry.get("items", [])
			if not items is Array:
				return false
			for item in items:
				if not _valid_item(item):
					return false
			for field in ["id", "coins", "xp", "created_at", "elapsed"]:
				if entry.has(field) and not _number(entry[field]):
					return false
	for sku in raw.get("iap_transactions", {}).values():
		if not sku is String or sku.is_empty():
			return false
	return not raw.has("active_barista") or raw["active_barista"] is String

func _valid_item(item: Variant) -> bool:
	if not item is Dictionary or not item.get("chain", "") is String:
		return false
	for key in ["cell", "level", "charges", "recharge_at"]:
		if item.has(key) and not _number(item[key]):
			return false
	return true

func _migrate(raw: Dictionary) -> Dictionary:
	# Всегда добиваем недостающие ключи дефолтами: сейв мог быть записан
	# более старой версией игры, где части полей ещё не существовало.
	var base := _default_data()
	base.merge(raw, true)
	base["version"] = SAVE_VERSION
	return base
