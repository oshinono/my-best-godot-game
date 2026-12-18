extends "res://scripts/ui/popup_base.gd"

## Магазин мебели (scenes/ui/decor_shop.tscn): 2-колоночный иллюстрированный
## каталог не купленного декора (дешёвый сверху) в стиле журнальной витрины.

signal buy_requested(decor_id: String)

const DATA := preload("res://scripts/data/meta.gd")
const COIN_ICON := preload("res://assets/ui/theme/icon_coin_main.png")
const PLACEHOLDER_SIZE := 48

@onready var _list: VBoxContainer = %List
var _placeholder_icons: Dictionary = {}
var _grid: GridContainer


func _ready() -> void:
	super()
	(%Close as Button).pressed.connect(close)
	Wallet.coins_changed.connect(_on_coins_changed)


func open() -> void:
	refresh()
	super()


func refresh() -> void:
	var coins := Wallet.coins()
	(%Coins as Label).text = str(coins)
	_grid = null
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var items: Array = []
	for item: Dictionary in DATA.DECOR:
		if not Meta.owns_decor(String(item.get("id", ""))):
			items.append(item)
	items.sort_custom(_cheaper_first)

	if items.is_empty():
		var all_done := Label.new()
		all_done.theme_type_variation = &"HeaderLabel"
		all_done.text = tr("Вся мебель куплена")
		all_done.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list.add_child(all_done)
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
	card.theme_type_variation = &"CafeCard" if affordable else &"CafeCardMuted"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(108, 108)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.theme_type_variation = &"ItemSlot"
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
	title.add_theme_font_size_override("font_size", 19)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = tr(String(item.get("name", decor_id)))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)

	var meta_lbl := Label.new()
	meta_lbl.theme_type_variation = &"HintLabel"
	meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta_lbl.text = "%d×%d · +%d XP" % [int(item.get("w", 1)), int(item.get("h", 1)), int(item.get("xp", 0))]
	col.add_child(meta_lbl)

	var bonus_note := _bonus_note(decor_id)
	if not bonus_note.is_empty():
		var bonus_pill := PanelContainer.new()
		bonus_pill.theme_type_variation = &"SagePill"
		col.add_child(bonus_pill)
		var bonus_lbl := Label.new()
		bonus_lbl.theme_type_variation = &"HintLabel"
		bonus_lbl.add_theme_font_size_override("font_size", 14)
		bonus_lbl.add_theme_color_override("font_color", Color("34541C"))
		bonus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bonus_lbl.text = bonus_note
		bonus_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bonus_pill.add_child(bonus_lbl)

	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(push)

	var buy := Button.new()
	buy.theme_type_variation = &"BuyButton"
	buy.custom_minimum_size.y = 54
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.text = str(cost)
	buy.icon = COIN_ICON
	buy.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	buy.expand_icon = false
	buy.disabled = not affordable
	buy.pressed.connect(_on_buy_pressed.bind(decor_id))
	col.add_child(buy)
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
