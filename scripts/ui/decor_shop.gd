extends "res://scripts/ui/popup_base.gd"

## Магазин мебели (scenes/ui/decor_shop.tscn): 2-колоночный каталог с фильтрами
## по категориям, прогрессом коллекции, бейджами XP и бонусов.

signal buy_requested(decor_id: String)

const DATA := preload("res://scripts/data/meta.gd")
const COIN_ICON := preload("res://assets/ui/theme/icon_coin_main.png")
const PLACEHOLDER_SIZE := 48

const CATEGORIES := [
	["all", "Все"],
	["seating", "Места"],
	["bar", "Бар"],
	["cozy", "Уют"],
]
const SEATING_IDS := ["sofa", "armchair", "chair", "wicker_chair", "bench", "round_table", "terrace_table"]
const BAR_IDS := ["counter", "espresso_machine", "display_case", "fridge", "prep_table", "oven", "shelf"]

@onready var _list: VBoxContainer = %List
@onready var _filters_row: HBoxContainer = %Filters
var _placeholder_icons: Dictionary = {}
var _grid: GridContainer
var _category := "all"
var _filter_buttons: Dictionary = {}


func _ready() -> void:
	super()
	(%Close as Button).pressed.connect(close)
	Wallet.coins_changed.connect(_on_coins_changed)
	_build_filters()


func _build_filters() -> void:
	for child in _filters_row.get_children():
		child.queue_free()
	_filter_buttons.clear()
	for spec: Array in CATEGORIES:
		var key := String(spec[0])
		var btn := Button.new()
		btn.theme_type_variation = &"FilterChip"
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(0, 42)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.text = tr(String(spec[1]))
		btn.pressed.connect(_select_category.bind(key))
		_filters_row.add_child(btn)
		_filter_buttons[key] = btn


func _select_category(cat: String) -> void:
	_category = cat
	refresh()
	request_relayout()


func open() -> void:
	_category = "all"
	refresh()
	super()


func refresh() -> void:
	var coins := Wallet.coins()
	(%Coins as Label).text = str(coins)
	var owned_count := 0
	for item: Dictionary in DATA.DECOR:
		if Meta.owns_decor(String(item.get("id", ""))):
			owned_count += 1
	(%OwnedLabel as Label).text = tr("Куплено: %d / %d") % [owned_count, DATA.DECOR.size()]
	for key: String in _filter_buttons:
		var btn := _filter_buttons[key] as Button
		btn.set_pressed_no_signal(key == _category)

	_grid = null
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var items: Array = []
	for item: Dictionary in DATA.DECOR:
		var id := String(item.get("id", ""))
		if not Meta.owns_decor(id) and _matches_category(id):
			items.append(item)
	items.sort_custom(_cheaper_first)

	if items.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.theme_type_variation = &"SoftCardSage"
		_list.add_child(empty_card)
		var all_done := Label.new()
		all_done.theme_type_variation = &"HeaderLabel"
		all_done.text = tr("Вся мебель куплена") if owned_count >= DATA.DECOR.size() else tr("В этой категории всё куплено")
		all_done.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		all_done.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_card.add_child(all_done)
	else:
		var grid := GridContainer.new()
		_grid = grid
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 12)
		_list.add_child(grid)
		for item: Dictionary in items:
			grid.add_child(_decor_card(item, coins))
	if visible:
		_relayout.call_deferred()


func _matches_category(decor_id: String) -> bool:
	match _category:
		"seating":
			return decor_id in SEATING_IDS
		"bar":
			return decor_id in BAR_IDS
		"cozy":
			return decor_id not in SEATING_IDS and decor_id not in BAR_IDS
	return true


func _relayout() -> void:
	if is_instance_valid(_grid):
		var ins := SAFE.insets()
		var width := clampf(get_viewport().get_visible_rect().size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0, 240.0, 660.0)
		_grid.columns = 1 if width < 430.0 else 2
	super()


func _cheaper_first(a: Dictionary, b: Dictionary) -> bool:
	var ca := int(a.get("cost", 0))
	var cb := int(b.get("cost", 0))
	if ca != cb:
		return ca < cb
	return String(a.get("name", "")) < String(b.get("name", ""))


func _on_coins_changed(_value: int) -> void:
	if visible:
		refresh()


func _decor_card(item: Dictionary, coins: int) -> Control:
	var decor_id := String(item.get("id", ""))
	var cost := int(item.get("cost", 0))
	var affordable := coins >= cost

	var card := PanelContainer.new()
	card.theme_type_variation = &"SoftCard" if affordable else &"SoftCardMuted"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	# Верхние бейджи: размер на полу и награда XP.
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 6)
	col.add_child(meta_row)

	var size_chip := PanelContainer.new()
	size_chip.theme_type_variation = &"CreamChip"
	meta_row.add_child(size_chip)
	var size_lbl := Label.new()
	size_lbl.theme_type_variation = &"HintLabel"
	size_lbl.add_theme_font_size_override("font_size", 13)
	size_lbl.text = "%d×%d" % [int(item.get("w", 1)), int(item.get("h", 1))]
	size_chip.add_child(size_lbl)

	var msp := Control.new()
	msp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.add_child(msp)

	var xp_chip := PanelContainer.new()
	xp_chip.theme_type_variation = &"HoneyChip"
	meta_row.add_child(xp_chip)
	var xp_lbl := Label.new()
	xp_lbl.theme_type_variation = &"HintLabel"
	xp_lbl.add_theme_font_size_override("font_size", 13)
	xp_lbl.add_theme_color_override("font_color", Color("3E2414"))
	xp_lbl.text = "+%d XP" % int(item.get("xp", 0))
	xp_chip.add_child(xp_lbl)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(104, 104)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.theme_type_variation = &"LightWell"
	col.add_child(slot)

	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.texture = _decor_texture(decor_id)
	slot.add_child(icon)

	var title := Label.new()
	title.theme_type_variation = &"HeaderLabel"
	title.add_theme_font_size_override("font_size", 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = tr(String(item.get("name", decor_id)))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)

	var bonus_note := _bonus_note(decor_id)
	if not bonus_note.is_empty():
		var bonus_pill := PanelContainer.new()
		bonus_pill.theme_type_variation = &"SageChip"
		col.add_child(bonus_pill)
		var bonus_lbl := Label.new()
		bonus_lbl.theme_type_variation = &"HintLabel"
		bonus_lbl.add_theme_font_size_override("font_size", 13)
		bonus_lbl.add_theme_color_override("font_color", Color("34541C"))
		bonus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bonus_lbl.text = "★ " + bonus_note
		bonus_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bonus_pill.add_child(bonus_lbl)

	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(push)

	var buy := Button.new()
	buy.theme_type_variation = &"CompactPrimary"
	buy.custom_minimum_size.y = 50
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.disabled = not affordable
	buy.pressed.connect(_on_buy_pressed.bind(decor_id))
	col.add_child(buy)

	# Центрируем иконку монеты вплотную к цене внутри кнопки.
	var buy_center := CenterContainer.new()
	buy_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	buy_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy.add_child(buy_center)

	var buy_row := HBoxContainer.new()
	buy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_theme_constant_override("separation", 6)
	buy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	buy_center.add_child(buy_row)

	var coin_pic := TextureRect.new()
	coin_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_pic.texture = COIN_ICON
	coin_pic.custom_minimum_size = Vector2(24, 24)
	coin_pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_pic.modulate = Color.WHITE if affordable else Color(1, 1, 1, 0.72)
	buy_row.add_child(coin_pic)

	var price_lbl := Label.new()
	price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_lbl.theme_type_variation = &"HeaderLabel"
	price_lbl.add_theme_font_size_override("font_size", 20)
	price_lbl.add_theme_color_override("font_color", Color("3E2414") if affordable else Color("3E2414B8"))
	price_lbl.text = str(cost)
	buy_row.add_child(price_lbl)
	return card


func _bonus_note(decor_id: String) -> String:
	if decor_id == "counter":
		return tr("Открывает бонусы кофемашины и мест")
	if decor_id == "espresso_machine":
		return tr("Улучшает заказы кофе")
	if DATA.assigned_zone(decor_id) == DATA.SEATING_ZONE:
		return tr("+5 с терпения гостей")
	return ""


func _on_buy_pressed(decor_id: String) -> void:
	Haptics.selection()
	buy_requested.emit(decor_id)


func _decor_texture(decor_id: String) -> Texture2D:
	var path: String = DATA.decor_sprite(decor_id)
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			return tex
	return _placeholder_icon(decor_id)


func _placeholder_icon(decor_id: String) -> Texture2D:
	if _placeholder_icons.has(decor_id):
		return _placeholder_icons[decor_id]
	var size := PLACEHOLDER_SIZE
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var hue := float(abs(decor_id.hash()) % 360) / 360.0
	var color := Color.from_hsv(hue, 0.28, 0.92)
	var edge := color.darkened(0.25)
	for y in size:
		for x in size:
			var d := absf(x - size * 0.5) / (size * 0.5) + absf(y - size * 0.5) / (size * 0.27)
			if d <= 1.0:
				img.set_pixel(x, y, edge if d > 0.86 else color)
	var tex := ImageTexture.create_from_image(img)
	_placeholder_icons[decor_id] = tex
	return tex
