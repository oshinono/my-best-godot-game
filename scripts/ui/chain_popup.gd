extends "res://scripts/ui/popup_base.gd"

## Цепочка предмета (scenes/ui/chain_popup.tscn): витрина всех уровней
## с пронумерованными медальонами; текущий выделен золотой рамкой,
## ещё не открытые показаны силуэтом и «???».

const ART := preload("res://scripts/data/art.gd")
const TILE := Vector2(124, 148)

@onready var _list: VBoxContainer = %List
var _grid: GridContainer


func _ready() -> void:
	super()
	(%Close as Button).pressed.connect(close)


func show_chain(chain: StringName, current: int, discovered: int) -> void:
	(%Title as Label).text = Chains.title(chain)
	_grid = null
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var grid := GridContainer.new()
	_grid = grid
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_list.add_child(grid)
	for level in range(1, Chains.max_level(chain) + 1):
		grid.add_child(_tile(chain, level, level == current, level <= discovered))
	open()


func _relayout() -> void:
	if is_instance_valid(_grid):
		var ins := SAFE.insets()
		var width := clampf(get_viewport().get_visible_rect().size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0, 240.0, 640.0)
		_grid.columns = clampi(floori((width - 80.0) / (TILE.x + 10.0)), 2, 4)
	super()


func _tile(chain: StringName, level: int, is_current: bool, known: bool) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = TILE
	card.theme_type_variation = &"CafeCardGold" if is_current else (&"CafeCard" if known else &"CafeCardMuted")

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(col)

	var badge := PanelContainer.new()
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.theme_type_variation = &"HoneyPill" if is_current else (&"LevelPill" if known else &"CreamPill")
	col.add_child(badge)

	var num := Label.new()
	num.theme_type_variation = &"HintLabel" if (is_current or not known) else &"WoodLabel"
	num.add_theme_font_size_override("font_size", 14)
	num.text = str(level)
	badge.add_child(num)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(72, 72)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.theme_type_variation = &"PortraitSlotGold" if is_current else &"ItemSlot"
	col.add_child(slot)

	var icon := TextureRect.new()
	var tex: Texture2D = ART.item_texture(chain, level)
	icon.texture = tex if tex != null else Placeholders.item_texture(chain, level)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not known:
		icon.modulate = Color(0.24, 0.16, 0.10, 0.45)
	slot.add_child(icon)

	var name_label := Label.new()
	name_label.theme_type_variation = &"HintLabel"
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.text = Chains.item_name(chain, level) if known else "???"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size = Vector2(TILE.x - 24.0, 0)
	col.add_child(name_label)
	return card
