extends "res://scripts/ui/popup_base.gd"

## Настройки: аккуратные карточки параметров — язык, компактный тумблер вибрации,
## повтор обучения, сводка кофейни и кнопка разработчика (только в dev-режиме).

signal dev_tools_requested
signal tour_requested

const DATA := preload("res://scripts/data/meta.gd")

const LOCALES := [
	["ru", "Русский"],
	["en", "English"],
	["zh", "中文"],
	["hi", "हिन्दी"],
	["es", "Español"],
	["ar", "العربية"],
]


func _ready() -> void:
	super()
	var language := %Language as OptionButton
	language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	language.get_popup().auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	language.clear()
	for entry: Array in LOCALES:
		language.add_item(String(entry[1]))
	language.select(_current_locale_index())
	language.item_selected.connect(_on_locale_selected)

	# В игре пока нет аудиоассетов: скрываем тумблер, чтобы тишина не казалась багом.
	(%Sound as Button).visible = false

	var vibration := %Vibration as Button
	vibration.button_pressed = Haptics.enabled
	vibration.toggled.connect(func(pressed: bool) -> void:
		Haptics.set_enabled(pressed)
		if pressed:
			Haptics.selection()
		_refresh_labels())

	%Tour.pressed.connect(tour_requested.emit)
	var dev_btn := %DevTools as Button
	dev_btn.pressed.connect(func() -> void:
		if Config.is_dev_mode():
			dev_tools_requested.emit())
	(%Close as Button).pressed.connect(close)
	_sync_dev_button()
	_refresh_labels()


func open() -> void:
	if is_node_ready():
		_sync_dev_button()
		_refresh_labels()
	super()


func _sync_dev_button() -> void:
	var dev := Config.is_dev_mode()
	(%DevTools as Button).visible = dev
	(%Spacer as Control).visible = not dev


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_labels()


func _on_locale_selected(idx: int) -> void:
	if idx < 0 or idx >= LOCALES.size():
		return
	var code: String = LOCALES[idx][0]
	SaveManager.set_value("locale", code)
	TranslationServer.set_locale(code)
	_refresh_labels()


func _current_locale_index() -> int:
	var active := TranslationServer.get_locale().split("_")[0]
	for i in LOCALES.size():
		if LOCALES[i][0] == active:
			return i
	return 0


func _refresh_labels() -> void:
	(%Language as OptionButton).select(_current_locale_index())
	var sound := %Sound as Button
	sound.text = _toggle_text("Звук", sound.button_pressed)
	var vib := %Vibration as Button
	vib.set_pressed_no_signal(Haptics.enabled)
	vib.text = tr("Вкл") if Haptics.enabled else tr("Выкл")
	vib.theme_type_variation = &"CompactSuccess" if Haptics.enabled else &"CompactSecondary"
	(%Summary as Label).text = "%s · %s · %s" % [
		tr("Ур. %d") % Progress.level,
		tr("Коты: %d / %d") % [Meta.cat_count(), DATA.CATS.size()],
		tr("Мебель: %d / %d") % [Meta.owned_decor.size(), DATA.DECOR.size()],
	]


func _toggle_text(label_text: String, value: bool) -> String:
	return "%s: %s" % [tr(label_text), tr("Вкл") if value else tr("Выкл")]
