extends "res://scripts/ui/popup_base.gd"

## Магазин внутриигровой валюты (scenes/ui/currency_shop.tscn):
## витрина с балансом, переключатель категорий, карточка бонуса первой покупки
## и аккуратные горизонтальные (для 1 пакета) или двухколоночные (для 2+) предложения.

const ICONS := {
	"gems": preload("res://assets/ui/theme/icon_gem_main.png"),
	"coins": preload("res://assets/ui/theme/icon_coin_main.png"),
}

var _filter := "all"
var _pending := ""
var _grids: Array[GridContainer] = []


func _ready() -> void:
	super()
	(%Close as BaseButton).pressed.connect(close)
	(%TabAll as BaseButton).pressed.connect(_set_filter.bind("all"))
	(%TabGems as BaseButton).pressed.connect(_set_filter.bind("gems"))
	(%TabCoins as BaseButton).pressed.connect(_set_filter.bind("coins"))
	Wallet.coins_changed.connect(func(_v: int) -> void: _update_wallet())
	Wallet.gems_changed.connect(func(_v: int) -> void: _update_wallet())
	Iap.products_changed.connect(func() -> void:
		if visible:
			_rebuild())
	Iap.purchase_succeeded.connect(_purchase_done)
	Iap.purchase_failed.connect(_purchase_error)
	Iap.purchase_pending.connect(func(sku: String) -> void:
		if _pending == sku and visible:
			(%Hint as Label).text = tr("Оплата ещё подтверждается магазином."))


func close() -> void:
	_pending = ""
	super()


func open_shop(section := "all") -> void:
	_filter = section if section in ["all", "gems", "coins"] else "all"
	_update_wallet()
	_rebuild()
	open()


func _set_filter(kind: String) -> void:
	_filter = kind
	_rebuild()
	request_relayout()


func _update_wallet() -> void:
	(%GemsValue as Label).text = "%d" % Wallet.gems()
	(%CoinsValue as Label).text = "%d" % Wallet.coins()


func _rebuild() -> void:
	(%TabAll as BaseButton).set_pressed_no_signal(_filter == "all")
	(%TabGems as BaseButton).set_pressed_no_signal(_filter == "gems")
	(%TabCoins as BaseButton).set_pressed_no_signal(_filter == "coins")
	var available := Iap.store_available()
	var hint := "Цена и оплата — в магазине устройства." if available else "Покупки на этом устройстве недоступны."
	if not _pending.is_empty():
		hint = "Ожидаем подтверждение покупки…"
	elif Iap.products_loading:
		hint = "Загружаем цены…"
	(%Hint as Label).text = tr(hint)
	_grids.clear()
	for child in %List.get_children():
		%List.remove_child(child)
		child.queue_free()

	var products := String(Config.get_value("iap_products")).split(",", false)
	var grants: Dictionary = Config.get_value("iap_grants")
	var gem_skus: Array[String] = []
	var coin_skus: Array[String] = []
	for raw in products:
		var sku := raw.strip_edges()
		var grant: Dictionary = grants.get(sku, {})
		if grant.get("once", false):
			continue
		if int(grant.get("gems", 0)) > 0:
			gem_skus.append(sku)
		elif int(grant.get("coins", 0)) > 0:
			coin_skus.append(sku)

	if _filter in ["all", "gems"] and not bool(SaveManager.get_value("iap_first_bonus", false)):
		_add_starter_banner(int(Config.get_value("iap_first_bonus_gems")),
				int((grants.get("gems_small", {}) as Dictionary).get("gems", 0)))

	if _filter in ["all", "gems"] and not gem_skus.is_empty():
		_add_section("Гемы", "gems", gem_skus, grants)
	if _filter in ["all", "coins"] and not coin_skus.is_empty():
		_add_section("Монеты", "coins", coin_skus, grants)

	if Iap.test_available() and _filter in ["all", "gems"]:
		var sku := String(Config.get_value("iap_test_sku"))
		var button := Button.new()
		button.theme_type_variation = &"SecondaryButton"
		button.custom_minimum_size.y = 56
		button.text = tr("Тестовый SKU")
		button.icon = ICONS["gems"]
		button.disabled = not _pending.is_empty()
		button.pressed.connect(_buy.bind(sku, true))
		%List.add_child(button)

	_relayout()


func _add_starter_banner(bonus_gems: int, base_gems: int) -> void:
	var panel := PanelContainer.new()
	panel.name = "FirstPurchaseBanner"
	panel.theme_type_variation = &"SoftCardGold"
	%List.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	col.add_child(top)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(72, 72)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.theme_type_variation = &"LightWellGold"
	top.add_child(slot)

	var icon := TextureRect.new()
	icon.texture = ICONS["gems"]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slot.add_child(icon)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 4)
	top.add_child(texts)

	var ribbon := PanelContainer.new()
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ribbon.theme_type_variation = &"HoneyChip"
	texts.add_child(ribbon)

	var ribbon_lbl := Label.new()
	ribbon_lbl.theme_type_variation = &"HintLabel"
	ribbon_lbl.add_theme_font_size_override("font_size", 13)
	ribbon_lbl.add_theme_color_override("font_color", Color("3E2414"))
	ribbon_lbl.text = "★ " + tr("Бонус новичка")
	ribbon.add_child(ribbon_lbl)

	var title := Label.new()
	title.theme_type_variation = &"HeaderLabel"
	title.add_theme_font_size_override("font_size", 21)
	title.text = tr("Первая покупка: +%d гемов") % bonus_gems
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(title)

	var terms := Label.new()
	terms.theme_type_variation = &"HintLabel"
	terms.text = tr("Один раз. Только за первую подтверждённую покупку набора гемов.")
	terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(terms)

	if base_gems > 0:
		var cta := Button.new()
		cta.theme_type_variation = &"SuccessButton"
		cta.custom_minimum_size.y = 58
		cta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var price := _price_label("gems_small")
		cta.text = "%s · %s" % [tr("+%d гемов") % (base_gems + bonus_gems), price]
		cta.disabled = not Iap.can_purchase("gems_small") or not _pending.is_empty()
		cta.pressed.connect(_buy.bind("gems_small"))
		col.add_child(cta)


func _add_section(title_key: String, kind: String, skus: Array[String], grants: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	%List.add_child(row)
	for side in 2:
		var line := ColorRect.new()
		line.color = Color("C2855270")
		line.custom_minimum_size = Vector2(20, 2)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(line)
		if side == 0:
			var header := Label.new()
			header.theme_type_variation = &"HeaderLabel"
			header.add_theme_font_size_override("font_size", 19)
			header.text = tr(title_key)
			row.add_child(header)

	# Если в секции один пакет — рисуем компактную горизонтальную карточку-строку,
	# чтобы он не растягивался в пустой гигантский квадрат на всю ширину.
	if skus.size() == 1:
		var sku := skus[0]
		var amount := int((grants.get(sku, {}) as Dictionary).get(kind, 0))
		_add_pack_row(%List, sku, kind, amount)
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	%List.add_child(grid)
	_grids.append(grid)

	for i in skus.size():
		var sku := skus[i]
		var amount := int((grants.get(sku, {}) as Dictionary).get(kind, 0))
		var tag := ""
		if skus.size() >= 3 and i == 1:
			tag = "Хит"
		elif skus.size() >= 2 and i == skus.size() - 1:
			tag = "Выгодно"
		_add_pack_card(grid, sku, kind, amount, tag)


func _add_pack_row(parent: Control, sku: String, kind: String, amount: int) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.theme_type_variation = &"SoftCard"
	parent.add_child(card)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	card.add_child(hbox)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(70, 70)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.theme_type_variation = &"LightWellGold" if kind == "coins" else &"LightWell"
	hbox.add_child(slot)

	var icon := TextureRect.new()
	icon.texture = ICONS[kind]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slot.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 3)
	hbox.add_child(info)

	var qty := Label.new()
	qty.theme_type_variation = &"HeaderLabel"
	qty.add_theme_font_size_override("font_size", 21)
	qty.text = tr("+%d монет" if kind == "coins" else "+%d гемов") % amount
	qty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(qty)

	var sub := Label.new()
	sub.theme_type_variation = &"HintLabel"
	sub.add_theme_font_size_override("font_size", 14)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.text = tr("Для мебели и улучшений кафе" if kind == "coins" else "Для пузырей и обновления заказов")
	info.add_child(sub)

	var buy := Button.new()
	buy.name = "Buy_" + sku
	buy.theme_type_variation = &"CompactPrimary"
	buy.custom_minimum_size = Vector2(136, 52)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	buy.text = _price_label(sku)
	buy.disabled = not Iap.can_purchase(sku) or not _pending.is_empty()
	buy.pressed.connect(_buy.bind(sku))
	hbox.add_child(buy)


func _add_pack_card(parent: Control, sku: String, kind: String, amount: int, tag: String) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.theme_type_variation = &"SoftCard"
	parent.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(col)

	if not tag.is_empty():
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pill.theme_type_variation = &"HoneyChip"
		col.add_child(pill)
		var badge := Label.new()
		badge.theme_type_variation = &"HintLabel"
		badge.add_theme_color_override("font_color", Color("3E2414"))
		badge.text = tr(tag)
		pill.add_child(badge)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(72, 72)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.theme_type_variation = &"LightWell"
	col.add_child(slot)

	var icon := TextureRect.new()
	icon.texture = ICONS[kind]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slot.add_child(icon)

	var qty := Label.new()
	qty.theme_type_variation = &"HeaderLabel"
	qty.add_theme_font_size_override("font_size", 20)
	qty.text = tr("+%d монет" if kind == "coins" else "+%d гемов") % amount
	qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(qty)

	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(push)

	var buy := Button.new()
	buy.name = "Buy_" + sku
	buy.theme_type_variation = &"CompactPrimary"
	buy.custom_minimum_size.y = 50
	buy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	buy.text = _price_label(sku)
	buy.disabled = not Iap.can_purchase(sku) or not _pending.is_empty()
	buy.pressed.connect(_buy.bind(sku))
	col.add_child(buy)


func _price_label(sku: String) -> String:
	var price := Iap.price_for(sku)
	return price if not price.is_empty() else tr("Загружаем цены…" if Iap.products_loading else "Цена недоступна")


func _buy(sku: String, test := false) -> void:
	if not _pending.is_empty() or not Iap.active_sku.is_empty() \
			or not (Iap.test_available() if test else Iap.can_purchase(sku)):
		return
	_pending = sku
	(%Hint as Label).text = tr("Ожидаем подтверждение покупки…")
	for button in %List.find_children("*", "BaseButton", true, false):
		(button as BaseButton).disabled = true
	Iap.purchase(sku)


func _purchase_error(sku: String, reason: String) -> void:
	var was_pending := not _pending.is_empty() and sku in [_pending, ""]
	_purchase_done(sku, reason)
	if was_pending and visible:
		var messages := {
			"cancelled": "Покупка отменена.",
			"pending": "Оплата ещё подтверждается магазином.",
			"grant_not_saved": "Не удалось сохранить покупку. Не оплачивайте её повторно.",
			"store_unavailable": "Цена недоступна",
		}
		(%Hint as Label).text = tr(messages.get(reason, "Покупка не завершена."))


func _purchase_done(sku: String, _detail = null) -> void:
	if not _pending.is_empty() and sku in [_pending, ""]:
		_pending = ""
		if visible:
			_update_wallet()
			_rebuild()


func _relayout() -> void:
	_base_panel_width = 660.0
	var ins := SAFE.insets()
	var width := clampf(get_viewport().get_visible_rect().size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0, 240.0, 660.0)
	_panel.custom_minimum_size.x = width
	for grid in _grids:
		if is_instance_valid(grid):
			grid.columns = 1 if width < 420.0 or grid.get_child_count() <= 1 else 2
	super()
