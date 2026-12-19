extends "res://scripts/ui/popup_base.gd"

## Цепочка предмета (scenes/ui/chain_popup.tscn): карточка выбранного предмета
## и прогресса открытий сверху + симметрично отцентрованные ряды уровней
## с визуальными стрелками перехода.

const ART := preload("res://scripts/data/art.gd")
const TILE := Vector2(124, 146)

@onready var _list: VBoxContainer = %List
var _chain: StringName = &""
var _current := 1
var _discovered := 1
var _per_row := 4


func _ready() -> void:
	super()
	(%Close as Button).pressed.connect(close)


func show_chain(chain: StringName, current: int, discovered: int) -> void:
	_chain = chain
	_current = current
	_discovered = discovered
	(%Title as Label).text = Chains.title(chain)
	_per_row = _compute_columns()
	_rebuild_rows()
	open()


func _compute_columns() -> int:
	var ins := SAFE.insets()
	var width := clampf(get_viewport().get_visible_rect().size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0, 240.0, 640.0)
	var inner_w := maxf(0.0, width - 64.0 - float(SCROLL_PAD_LEFT + SCROLL_PAD_RIGHT))
	return clampi(floori((inner_w + 10.0) / (TILE.x + 10.0)), 2, 4)


func _relayout() -> void:
	if not _chain.is_empty():
		var cols := _compute_columns()
		if cols != _per_row:
			_per_row = cols
			_rebuild_rows()
	super()


func _rebuild_rows() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var max_lvl := Chains.max_level(_chain)
	var known_count := clampi(_discovered, 0, max_lvl)

	# Карточка выбранного уровня + прогресс открытий цепочки.
	var hero := PanelContainer.new()
	hero.theme_type_variation = &"SoftCardGold"
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(hero)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 14)
	hero.add_child(hrow)

	var hwell := PanelContainer.new()
	hwell.custom_minimum_size = Vector2(74, 74)
	hwell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hwell.theme_type_variation = &"LightWellGold"
	hrow.add_child(hwell)

	var hicon := TextureRect.new()
	var htex: Texture2D = ART.item_texture(_chain, _current)
	hicon.texture = htex if htex != null else Placeholders.item_texture(_chain, _current)
	hicon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hicon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hicon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hwell.add_child(hicon)

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hcol.add_theme_constant_override("separation", 6)
	hrow.add_child(hcol)

	var htop := HBoxContainer.new()
	htop.add_theme_constant_override("separation", 8)
	hcol.add_child(htop)

	var hname := Label.new()
	hname.theme_type_variation = &"HeaderLabel"
	hname.add_theme_font_size_override("font_size", 20)
	hname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hname.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hname.text = Chains.item_name(_chain, _current)
	htop.add_child(hname)

	var lvl_chip := PanelContainer.new()
	lvl_chip.theme_type_variation = &"WarmBadge"
	lvl_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	htop.add_child(lvl_chip)

	var lvl_lbl := Label.new()
	lvl_lbl.theme_type_variation = &"WoodLabel"
	lvl_lbl.add_theme_font_size_override("font_size", 14)
	lvl_lbl.text = "%d / %d" % [_current, max_lvl]
	lvl_chip.add_child(lvl_lbl)

	var prog_lbl := Label.new()
	prog_lbl.theme_type_variation = &"HintLabel"
	prog_lbl.add_theme_font_size_override("font_size", 14)
	prog_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prog_lbl.text = tr("Открыто: %d / %d") % [known_count, max_lvl]
	hcol.add_child(prog_lbl)

	var track := Panel.new()
	track.custom_minimum_size.y = 10.0
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t_bg := StyleBoxFlat.new()
	t_bg.bg_color = Color("E9D9BF")
	t_bg.set_corner_radius_all(5)
	t_bg.set_content_margin_all(0.0)
	track.add_theme_stylebox_override("panel", t_bg)
	track.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	hcol.add_child(track)

	var fill := ColorRect.new()
	fill.color = Color("6F9E46")
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_right = clampf(float(known_count) / maxf(1.0, float(max_lvl)), 0.0, 1.0)
	fill.anchor_bottom = 1.0
	fill.offset_left = 0.0
	fill.offset_top = 0.0
	fill.offset_right = 0.0
	fill.offset_bottom = 0.0
	track.add_child(fill)

	# Распределяем уровни по сбалансированным центрированным рядам,
	# чтобы не оставалось рваной дыры справа в последнем ряду.
	var row_sizes := _balanced_row_sizes(max_lvl, _per_row)
	var level := 1
	for count: int in row_sizes:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 10)
		_list.add_child(row)
		for i in count:
			row.add_child(_tile(_chain, level, level == _current, level <= _discovered))
			level += 1


static func _balanced_row_sizes(total: int, max_per_row: int) -> Array[int]:
	var result: Array[int] = []
	if total <= 0:
		return result
	var rows := ceili(float(total) / float(maxi(1, max_per_row)))
	var base := total / rows
	var extra := total % rows
	for r in rows:
		result.append(base + (1 if r < extra else 0))
	return result


func _tile(chain: StringName, level: int, is_current: bool, known: bool) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = TILE
	card.theme_type_variation = &"SoftCardGold" if is_current else (&"SoftCard" if known else &"SoftCardMuted")

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(col)

	var badge := PanelContainer.new()
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.theme_type_variation = &"HoneyChip" if is_current else (&"LevelPill" if known else &"CreamChip")
	col.add_child(badge)

	var num := Label.new()
	num.theme_type_variation = &"HintLabel" if (is_current or not known) else &"WoodLabel"
	num.add_theme_font_size_override("font_size", 14)
	if is_current:
		num.add_theme_color_override("font_color", Color("3E2414"))
	num.text = str(level)
	badge.add_child(num)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(68, 68)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.theme_type_variation = &"LightWellGold" if is_current else &"LightWell"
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
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(name_label)
	return card
