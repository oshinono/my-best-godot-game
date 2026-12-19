extends "res://scripts/ui/popup_base.gd"

## Мета-экраны (scenes/ui/meta_popup.tscn) на иллюстрированном UI-ките:
##   0 — Пропуск (баннер-навес с котом + медальон уровня + горизонтальная дорожка наград)
##   1 — Ежедневные награды (сетка 1..6 + золотая витрина дня 7 с лучами)
##   2 — Альбом котов (карточка активного бариста сверху + список с силуэтами)
##   3 — Кейсы с котами (солнечная сцена с подушкой + прокрутка + 2×2 шансы)

signal daily_claim_requested
signal barista_selected(cat_id: String)

const DATA := preload("res://scripts/data/meta.gd")
const ART := preload("res://scripts/data/art.gd")
const COIN_ICON := preload("res://assets/ui/theme/icon_coin_main.png")
const CASE_ICON := preload("res://assets/ui/theme/icon_case.png")
const KEY_ICON := preload("res://assets/ui/theme/icon_key.png")
const PASS_HEADER_TEX := preload("res://assets/ui/kit/pass_header.png")
const CASE_STAGE_TEX := preload("res://assets/ui/kit/case_stage.png")
const DAY7_BG_TEX := preload("res://assets/ui/kit/daily_day7.png")
const BADGE_LEVEL_TEX := preload("res://assets/ui/kit/badge_level.png")
const DAILY_TILE := preload("res://scenes/ui/daily_tile.tscn")
const CAT_CARD := preload("res://scenes/ui/cat_card.tscn")
const HAPTICS := preload("res://scripts/autoload/haptics.gd")

const RARITY_COLOR := {
	"common": Color("A8754A"),
	"rare": Color("6F9E46"),
	"epic": Color("E8A838"),
	"legendary": Color("D97852"),
}

@onready var _list: VBoxContainer = %List
@onready var _tabs: Array[Button] = [%PassTab, %DayTab]
@onready var _title: Label = %Title
@onready var _tab_row: Control = %Tabs
@onready var _tabs_wrap: Control = %TabsWrap

var _tab := 0
var _clock: Label
var _daily_day := -1
var _daily_grid: GridContainer
var _cat_grids: Array[GridContainer] = []
var _tick_player: AudioStreamPlayer
var _accent_player: AudioStreamPlayer
var _last_tick := -1000
var _reveal: Tween


func _ready() -> void:
	super()
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(_update_clock)
	add_child(timer)
	for index in _tabs.size():
		_tabs[index].pressed.connect(func() -> void: _select_tab(index))
	(%Close as Button).pressed.connect(close)


func open() -> void:
	_rebuild()
	super()


## 0 — пропуск, 1 — ежедневные, 2 — коллекция котов.
func open_tab(index: int) -> void:
	_tab = clampi(index, 0, 2)
	_title.text = tr("Коты" if _tab == 2 else ("Ежедневные" if _tab == 1 else "Пропуск"))
	var show_tabs := _tab != 2
	_tabs_wrap.visible = show_tabs
	_tab_row.visible = show_tabs
	if _tab < _tabs.size():
		_tabs[_tab].button_pressed = true
	open()


func open_cases() -> void:
	_tab = 3
	_title.text = tr("Кейсы")
	_tabs_wrap.hide()
	_tab_row.hide()
	open()


func refresh() -> void:
	if visible and _reveal == null:
		_rebuild()


func close() -> void:
	_stop_reveal()
	super()


func _select_tab(index: int) -> void:
	_tab = index
	_title.text = tr("Ежедневные" if _tab == 1 else "Пропуск")
	_rebuild()
	request_relayout()


func _relayout() -> void:
	panel_height = 0.0 if _tab == 1 else 1060.0
	var ins := SAFE.insets()
	var width := clampf(get_viewport().get_visible_rect().size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0, 0.0, 660.0)
	_panel.custom_minimum_size.x = width
	if is_instance_valid(_daily_grid) and _daily_grid.get_child_count() > 0:
		var inner_w := maxf(0.0, width - 64.0 - float(SCROLL_PAD_LEFT + SCROLL_PAD_RIGHT))
		var tile_min := (_daily_grid.get_child(0) as Control).get_combined_minimum_size().x
		_daily_grid.columns = clampi(floori((inner_w + 12.0) / (tile_min + 12.0)), 1, 3)
	for grid in _cat_grids:
		if is_instance_valid(grid):
			grid.columns = 1 if width < 440.0 else 2
	super()


func _rebuild() -> void:
	_stop_reveal()
	_daily_grid = null
	_cat_grids.clear()
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = 0
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	match _tab:
		0: _build_pass()
		1: _build_daily()
		2: _build_cats()
		3: _build_case()


# --- 0. Пропуск (иллюстрированный баннер + вертикальная лестница уровней) ----

func _build_pass() -> void:
	var claimed := int(SaveManager.get_value("pass_claimed_through", 0))
	var level_max := int(Config.get_value("cafe_level_max"))
	var ready_count := maxi(0, mini(Progress.level, level_max) - claimed)

	# Иллюстрированный баннер с мягкой скруглённой рамкой — кот и кружка внизу
	# остаются видимыми, а прогресс XP вынесен в верхнюю спокойную зону.
	var hero_frame := PanelContainer.new()
	hero_frame.theme_type_variation = &"HeroFrame"
	hero_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(hero_frame)

	var hero_clip := PanelContainer.new()
	hero_clip.custom_minimum_size.y = 176.0
	hero_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hero_mask := StyleBoxFlat.new()
	hero_mask.bg_color = Color.WHITE
	hero_mask.set_corner_radius_all(16)
	hero_mask.set_content_margin_all(0.0)
	hero_clip.add_theme_stylebox_override("panel", hero_mask)
	hero_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	hero_frame.add_child(hero_clip)

	var bg := TextureRect.new()
	bg.texture = PASS_HEADER_TEX
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_clip.add_child(bg)

	var overlay := MarginContainer.new()
	overlay.add_theme_constant_override("margin_left", 16)
	overlay.add_theme_constant_override("margin_right", 16)
	overlay.add_theme_constant_override("margin_top", 20)
	overlay.add_theme_constant_override("margin_bottom", 34)
	hero_clip.add_child(overlay)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay.add_child(top_row)

	var med_wrap := Control.new()
	med_wrap.custom_minimum_size = Vector2(78, 84)
	med_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(med_wrap)

	var med_art := TextureRect.new()
	med_art.texture = BADGE_LEVEL_TEX
	med_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	med_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	med_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	med_wrap.add_child(med_art)

	var med_num := Label.new()
	med_num.theme_type_variation = &"SignTitle"
	med_num.text = str(Progress.level)
	med_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	med_num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	med_num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	med_num.offset_top = 10.0
	med_wrap.add_child(med_num)

	var xp_col := VBoxContainer.new()
	xp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_col.add_theme_constant_override("separation", 6)
	top_row.add_child(xp_col)

	var status := Label.new()
	status.theme_type_variation = &"WoodLabel"
	status.add_theme_font_size_override("font_size", 21)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = tr("Уровень %d — максимальный") % Progress.level if Progress.is_max_level() \
		else tr("Уровень %d · %d / %d XP") % [Progress.level, Progress.xp, Progress.xp_next()]
	xp_col.add_child(status)

	var bar := ProgressBar.new()
	bar.theme_type_variation = &"EventBar"
	bar.max_value = 1.0
	bar.value = Progress.progress_ratio()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 24
	xp_col.add_child(bar)

	# Карточка сводки и быстрая кнопка «Забрать всё».
	var summary_card := PanelContainer.new()
	summary_card.theme_type_variation = &"SoftCardGold" if ready_count > 0 else &"SoftCard"
	summary_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(summary_card)

	var summary_row := HBoxContainer.new()
	summary_row.add_theme_constant_override("separation", 12)
	summary_card.add_child(summary_row)

	var summary_col := VBoxContainer.new()
	summary_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	summary_col.add_theme_constant_override("separation", 2)
	summary_row.add_child(summary_col)

	var summary_title := Label.new()
	summary_title.theme_type_variation = &"HeaderLabel"
	summary_title.add_theme_font_size_override("font_size", 19)
	summary_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if ready_count > 0:
		summary_title.text = tr("Доступно наград: %d") % ready_count
	elif claimed >= level_max:
		summary_title.text = tr("Все награды пропуска получены.")
	else:
		summary_title.text = tr("Следующая награда: %d монет") % Meta.pass_coins(claimed + 1)
	summary_col.add_child(summary_title)

	var milestone_hint := _next_milestone_hint(Progress.level)
	if not milestone_hint.is_empty():
		var sub := Label.new()
		sub.theme_type_variation = &"HintLabel"
		sub.add_theme_font_size_override("font_size", 15)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.text = milestone_hint
		summary_col.add_child(sub)

	var claim_all := Button.new()
	claim_all.theme_type_variation = &"CompactSuccess" if ready_count > 0 else &"CompactSecondary"
	claim_all.custom_minimum_size = Vector2(124, 50)
	claim_all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	claim_all.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	claim_all.text = tr("Забрать всё")
	claim_all.disabled = ready_count == 0
	claim_all.pressed.connect(func() -> void:
		var any := false
		for lvl in range(claimed + 1, mini(Progress.level, level_max) + 1):
			if Meta.claim_pass(lvl):
				any = true
			else:
				break
		if any:
			refresh())
	summary_row.add_child(claim_all)

	_section_heading(tr("Дорожка наград"))

	# Вертикальная дорожка уровней: занимает весь экран без пустого подвала
	# и удобно листается одной рукой.
	var ladder := VBoxContainer.new()
	ladder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ladder.add_theme_constant_override("separation", 0)
	_list.add_child(ladder)

	var target: Control
	for level in range(1, level_max + 1):
		var got := level <= claimed
		var ready := level == claimed + 1 and level <= Progress.level
		var reached := level <= Progress.level

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 10)
		ladder.add_child(row)

		# Левый вертикальный рельс с медальоном уровня.
		var rail_wrap := Control.new()
		rail_wrap.custom_minimum_size = Vector2(46, 84)
		rail_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_child(rail_wrap)

		var rail := ColorRect.new()
		rail.color = Color("6F9E46") if got else (Color("E8A838") if reached else Color("C8AE9288"))
		rail.anchor_left = 0.5
		rail.anchor_right = 0.5
		rail.anchor_top = 0.5 if level == 1 else 0.0
		rail.anchor_bottom = 0.5 if level == level_max else 1.0
		rail.offset_left = -3.0
		rail.offset_right = 3.0
		rail_wrap.add_child(rail)

		var badge_wrap := Control.new()
		badge_wrap.custom_minimum_size = Vector2(46, 50)
		badge_wrap.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		badge_wrap.offset_left = -23.0
		badge_wrap.offset_right = 23.0
		badge_wrap.offset_top = -25.0
		badge_wrap.offset_bottom = 25.0
		rail_wrap.add_child(badge_wrap)

		var badge_tex := TextureRect.new()
		badge_tex.texture = BADGE_LEVEL_TEX
		badge_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		badge_tex.modulate = Color(0.86, 1.08, 0.84) if got else (Color.WHITE if reached else Color(0.76, 0.72, 0.68))
		badge_wrap.add_child(badge_tex)

		var num := Label.new()
		num.theme_type_variation = &"WoodLabel"
		num.add_theme_font_size_override("font_size", 16)
		num.text = str(level)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		num.offset_top = 5.0
		badge_wrap.add_child(num)

		# Правая карточка награды с небольшим вертикальным воздухом.
		var card_pad := MarginContainer.new()
		card_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_pad.add_theme_constant_override("margin_top", 5)
		card_pad.add_theme_constant_override("margin_bottom", 5)
		row.add_child(card_pad)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.theme_type_variation = &"SoftCardGold" if ready else (&"SoftCardSage" if got else (&"SoftCard" if reached else &"SoftCardMuted"))
		card_pad.add_child(card)

		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 12)
		card.add_child(card_row)

		var well := PanelContainer.new()
		well.custom_minimum_size = Vector2(54, 54)
		well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		well.theme_type_variation = &"LightWellGold" if ready else (&"LightWellSage" if got else &"LightWell")
		card_row.add_child(well)

		var coin_pic := TextureRect.new()
		coin_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin_pic.texture = COIN_ICON
		coin_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		coin_pic.modulate = Color(1, 1, 1, 0.72) if got else Color.WHITE
		well.add_child(coin_pic)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_col.add_theme_constant_override("separation", 3)
		card_row.add_child(info_col)

		var amount := Label.new()
		amount.theme_type_variation = &"HeaderLabel"
		amount.add_theme_font_size_override("font_size", 20)
		amount.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		amount.text = tr("+%d монет") % Meta.pass_coins(level)
		if not reached:
			amount.add_theme_color_override("font_color", Color("7A563E"))
		info_col.add_child(amount)

		var bonus_tag := _level_unlock_tag(level)
		if not bonus_tag.is_empty():
			var bchip := PanelContainer.new()
			bchip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bchip.theme_type_variation = &"HoneyChip" if ready else (&"SageChip" if got else &"CreamChip")
			info_col.add_child(bchip)
			var blbl := Label.new()
			blbl.theme_type_variation = &"HintLabel"
			blbl.add_theme_font_size_override("font_size", 13)
			blbl.add_theme_color_override("font_color", Color("3E2414") if reached else Color("7A563E"))
			blbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			blbl.text = bonus_tag
			bchip.add_child(blbl)

		if ready:
			var btn := Button.new()
			btn.theme_type_variation = &"CompactSuccess"
			btn.custom_minimum_size = Vector2(96, 46)
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn.clip_text = true
			btn.text = tr("Забрать")
			btn.pressed.connect(func() -> void:
				if Meta.claim_pass(level):
					refresh())
			card_row.add_child(btn)
		elif got:
			var st_pill := PanelContainer.new()
			st_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			st_pill.theme_type_variation = &"SageChip"
			card_row.add_child(st_pill)
			var st := Label.new()
			st.theme_type_variation = &"HintLabel"
			st.add_theme_font_size_override("font_size", 14)
			st.add_theme_color_override("font_color", Color("34541C"))
			st.text = "✓ " + tr("Получено")
			st_pill.add_child(st)
		else:
			var lock_pill := PanelContainer.new()
			lock_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lock_pill.theme_type_variation = &"CreamChip"
			card_row.add_child(lock_pill)
			var st := Label.new()
			st.theme_type_variation = &"HintLabel"
			st.add_theme_font_size_override("font_size", 14)
			st.text = tr("Доступно") if reached else (tr("Ур. %d") % level)
			lock_pill.add_child(st)

		if level == mini(claimed + 1, level_max):
			target = row

	# Автоскролл к текущей цели только когда уже пройдено несколько уровней,
	# чтобы на старте сразу был виден верхний баннер пропуска.
	if target != null and claimed >= 4 and is_instance_valid(_scroll):
		_scroll.ensure_control_visible.call_deferred(target)


func _level_unlock_tag(level: int) -> String:
	if level == int(Config.get_value("generator_unlock_pastry")):
		return "★ " + tr("Генератор выпечки")
	if level == int(Config.get_value("generator_unlock_flowers")):
		return "★ " + tr("Генератор цветов")
	if level == int(Config.get_value("order_slots_level3")) or level == int(Config.get_value("order_slots_level4")):
		return "★ " + tr("+1 слот заказа")
	var every := int(Config.get_value("gen_gift_every_levels"))
	if every > 0 and level % every == 0:
		return tr("Подарок: генератор")
	return ""


func _next_milestone_hint(cur_level: int) -> String:
	var pastry_lvl := int(Config.get_value("generator_unlock_pastry"))
	if cur_level < pastry_lvl:
		return tr("На %d ур. откроется выпечка") % pastry_lvl
	var slot3_lvl := int(Config.get_value("order_slots_level3"))
	if cur_level < slot3_lvl:
		return tr("На %d ур. откроется слот заказа") % slot3_lvl
	var flowers_lvl := int(Config.get_value("generator_unlock_flowers"))
	if cur_level < flowers_lvl:
		return tr("На %d ур. откроются цветы") % flowers_lvl
	var slot4_lvl := int(Config.get_value("order_slots_level4"))
	if cur_level < slot4_lvl:
		return tr("На %d ур. откроется слот заказа") % slot4_lvl
	return ""


# --- 1. Ежедневная награда (трекер стрика + штамп-карта + золотой день 7) ---

func _build_daily() -> void:
	_daily_day = Meta.local_day()
	var today := Meta.next_day()
	var claimable := Meta.can_claim()

	# Верхняя карточка стрика: счётчик, таймер и 7 штампов прогресса.
	var streak_card := PanelContainer.new()
	streak_card.theme_type_variation = &"SoftCard"
	streak_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(streak_card)

	var sc_col := VBoxContainer.new()
	sc_col.add_theme_constant_override("separation", 10)
	streak_card.add_child(sc_col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	sc_col.add_child(header)

	var streak_badge := PanelContainer.new()
	streak_badge.theme_type_variation = &"WarmBadge"
	streak_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	header.add_child(streak_badge)

	var streak_lbl := Label.new()
	streak_lbl.theme_type_variation = &"WoodLabel"
	streak_lbl.add_theme_font_size_override("font_size", 18)
	streak_lbl.text = TranslationServer.translate("Стрик: %d / %d") % [Meta.daily_streak, DATA.DAILY_DAYS]
	streak_badge.add_child(streak_lbl)

	var clock_pill := PanelContainer.new()
	clock_pill.theme_type_variation = &"CreamChip"
	clock_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(clock_pill)

	_clock = Label.new()
	_clock.theme_type_variation = &"HintLabel"
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clock_pill.add_child(_clock)
	_update_clock()

	# Визуальная шкала из 7 дней стрика.
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 6)
	pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_col.add_child(pips)
	for d in range(1, DATA.DAILY_DAYS + 1):
		var done := d < today or (d == today and not claimable)
		var active := d == today and claimable
		var pip := PanelContainer.new()
		pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pip.custom_minimum_size.y = 12.0
		var pstyle := StyleBoxFlat.new()
		pstyle.bg_color = Color("6F9E46") if done else (Color("E8A838") if active else Color("E6D6BE"))
		pstyle.border_color = Color("4E732F") if done else (Color("B67A19") if active else Color("CBB59B"))
		pstyle.set_border_width_all(2 if active else 1)
		pstyle.set_corner_radius_all(6)
		pstyle.set_content_margin_all(0.0)
		pip.add_theme_stylebox_override("panel", pstyle)
		pips.add_child(pip)

	# Сетка 3×2 на дни 1..6.
	var grid := GridContainer.new()
	_daily_grid = grid
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_list.add_child(grid)
	for index in mini(6, DATA.DAILY_REWARDS.size()):
		var tile := DAILY_TILE.instantiate()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		tile.setup(DATA.DAILY_REWARDS[index], index + 1, today, claimable)

	# День 7 — широкая золотая витрина главного приза.
	if DATA.DAILY_REWARDS.size() >= 7:
		var day7_done := Meta.daily_streak >= 7 and not claimable
		var day7_today := today == 7
		var d7_frame := PanelContainer.new()
		d7_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var d7_border := StyleBoxFlat.new()
		d7_border.bg_color = Color("DF9D2D") if not day7_done else Color("6F9E46")
		d7_border.border_color = Color("7B4826")
		d7_border.set_border_width_all(2)
		d7_border.set_corner_radius_all(20)
		d7_border.set_content_margin_all(3.0)
		d7_frame.add_theme_stylebox_override("panel", d7_border)
		_list.add_child(d7_frame)

		var d7_wrap := PanelContainer.new()
		d7_wrap.custom_minimum_size.y = 122.0
		d7_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var d7_mask := StyleBoxFlat.new()
		d7_mask.bg_color = Color.WHITE
		d7_mask.set_corner_radius_all(17)
		d7_mask.set_content_margin_all(0.0)
		d7_wrap.add_theme_stylebox_override("panel", d7_mask)
		d7_wrap.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		d7_frame.add_child(d7_wrap)

		var d7_bg := TextureRect.new()
		d7_bg.texture = DAY7_BG_TEX
		d7_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d7_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		d7_bg.modulate = Color(0.84, 0.94, 0.82) if day7_done else (Color(1.06, 1.04, 0.98) if day7_today else Color(0.95, 0.91, 0.85))
		d7_wrap.add_child(d7_bg)

		var d7_pad := MarginContainer.new()
		d7_pad.add_theme_constant_override("margin_left", 16)
		d7_pad.add_theme_constant_override("margin_right", 16)
		d7_pad.add_theme_constant_override("margin_top", 12)
		d7_pad.add_theme_constant_override("margin_bottom", 12)
		d7_wrap.add_child(d7_pad)

		var d7_row := HBoxContainer.new()
		d7_row.add_theme_constant_override("separation", 14)
		d7_pad.add_child(d7_row)

		var d7_key := TextureRect.new()
		d7_key.texture = KEY_ICON
		d7_key.custom_minimum_size = Vector2(56, 56)
		d7_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d7_key.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d7_key.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d7_key.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		d7_row.add_child(d7_key)

		var d7_text := VBoxContainer.new()
		d7_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d7_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d7_text.add_theme_constant_override("separation", 4)
		d7_row.add_child(d7_text)

		var d7_tag := PanelContainer.new()
		d7_tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		d7_tag.theme_type_variation = &"SageChip" if day7_done else &"WarmBadge"
		d7_text.add_child(d7_tag)

		var d7_tag_lbl := Label.new()
		d7_tag_lbl.theme_type_variation = &"HintLabel" if day7_done else &"WoodLabel"
		d7_tag_lbl.add_theme_font_size_override("font_size", 14)
		if day7_done:
			d7_tag_lbl.add_theme_color_override("font_color", Color("34541C"))
		d7_tag_lbl.text = ("✓ " + tr("Получено")) if day7_done else (tr("День %d") % 7)
		d7_tag.add_child(d7_tag_lbl)

		var d7_title := Label.new()
		d7_title.theme_type_variation = &"HeaderLabel"
		d7_title.add_theme_font_size_override("font_size", 21)
		d7_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d7_title.text = tr("Седьмой день: ключ от кейса.")
		d7_text.add_child(d7_title)

		var d7_chest := TextureRect.new()
		d7_chest.texture = CASE_ICON
		d7_chest.custom_minimum_size = Vector2(64, 64)
		d7_chest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d7_chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d7_chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d7_chest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		d7_row.add_child(d7_chest)

	var claim := Button.new()
	claim.theme_type_variation = &"SuccessButton" if claimable else &"SecondaryButton"
	claim.text = tr("Забрать") if claimable else tr("Уже получено")
	claim.custom_minimum_size.y = 64
	claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	claim.disabled = not claimable
	claim.pressed.connect(func() -> void: daily_claim_requested.emit())
	_list.add_child(claim)


# --- 3. Кейсы (солнечная сцена с подушкой + сетка шансов) --------------------

func _build_case(just_opened := false) -> void:
	var result: Dictionary = SaveManager.get_value("case_result", {})
	var cat: Dictionary = DATA.cat(result.get("id", ""))
	var preview_id := String(cat.get("id", DATA.CASE_WEIGHTS.keys()[0]))
	var preview_cat: Dictionary = cat if not cat.is_empty() else DATA.cat(preview_id)

	# Полноширинная иллюстрированная сцена case_stage.png в скруглённой рамке HeroFrame.
	var stage_frame := PanelContainer.new()
	stage_frame.theme_type_variation = &"HeroFrame"
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(stage_frame)

	var stage_wrap := PanelContainer.new()
	stage_wrap.custom_minimum_size.y = 290.0
	stage_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stage_mask := StyleBoxFlat.new()
	stage_mask.bg_color = Color.WHITE
	stage_mask.set_corner_radius_all(16)
	stage_mask.set_content_margin_all(0.0)
	stage_wrap.add_theme_stylebox_override("panel", stage_mask)
	stage_wrap.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	stage_frame.add_child(stage_wrap)

	var stage_bg := TextureRect.new()
	stage_bg.texture = CASE_STAGE_TEX
	stage_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stage_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_wrap.add_child(stage_bg)

	var stage_pad := MarginContainer.new()
	stage_pad.add_theme_constant_override("margin_left", 14)
	stage_pad.add_theme_constant_override("margin_right", 14)
	stage_pad.add_theme_constant_override("margin_top", 12)
	stage_pad.add_theme_constant_override("margin_bottom", 12)
	stage_wrap.add_child(stage_pad)

	var stage_col := VBoxContainer.new()
	stage_col.add_theme_constant_override("separation", 6)
	stage_pad.add_child(stage_col)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	stage_col.add_child(top_row)

	var status_pill := PanelContainer.new()
	status_pill.theme_type_variation = &"HoneyPill" if just_opened else &"CreamPill"
	status_pill.visible = not cat.is_empty()
	top_row.add_child(status_pill)

	var status_label := Label.new()
	status_label.name = "CaseStatus"
	status_label.theme_type_variation = &"HintLabel"
	status_label.add_theme_color_override("font_color", Color("3E2414"))
	status_label.text = tr("Кот из кейса" if just_opened else "Последний результат") if not cat.is_empty() else ""
	status_pill.add_child(status_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	var key_pill := PanelContainer.new()
	key_pill.theme_type_variation = &"WoodPill"
	top_row.add_child(key_pill)

	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 6)
	key_pill.add_child(key_row)

	var key_pic := TextureRect.new()
	key_pic.texture = KEY_ICON
	key_pic.custom_minimum_size = Vector2(22, 22)
	key_pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	key_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	key_row.add_child(key_pic)

	var keys := Label.new()
	keys.theme_type_variation = &"WoodLabel"
	keys.add_theme_font_size_override("font_size", 18)
	keys.text = tr("Ключи: %d") % Meta.case_keys()
	key_row.add_child(keys)

	# Крупный сундук / выпадающий кот прямо на солнечной подушке.
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(156, 156)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.texture = ART.cat_texture(preview_id) if not cat.is_empty() else CASE_ICON
	stage_col.add_child(portrait)

	var info_wrap := MarginContainer.new()
	info_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_wrap.add_theme_constant_override("margin_left", 12)
	info_wrap.add_theme_constant_override("margin_right", 12)
	stage_col.add_child(info_wrap)

	var info_pill := PanelContainer.new()
	info_pill.theme_type_variation = &"WoodPill"
	info_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_wrap.add_child(info_pill)

	var info_box := VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 0)
	info_pill.add_child(info_box)

	var name_label := Label.new()
	name_label.theme_type_variation = &"WoodLabel"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text = tr(String(preview_cat.get("name", ""))) if not cat.is_empty() else ""
	name_label.visible = not name_label.text.is_empty()
	info_box.add_child(name_label)

	var meta_label := Label.new()
	meta_label.theme_type_variation = &"WoodLabel"
	meta_label.add_theme_font_size_override("font_size", 15)
	meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not cat.is_empty():
		var rarity := String(cat.get("rarity", "common"))
		var dup_gems := int(result.get("gems", 0))
		var dup_text := (" · " + tr("Дубликат: +%d гемов") % dup_gems) if dup_gems > 0 else ""
		meta_label.text = "%s · %s%s" % ["★".repeat(DATA.rarity_stars(rarity)), tr(DATA.rarity_name(rarity)), dup_text]
	elif Meta.case_keys() < 1:
		meta_label.text = tr("Ключ выдаётся на 7-й день ежедневных наград")
	else:
		info_pill.visible = false
	info_box.add_child(meta_label)

	var open_btn := Button.new()
	open_btn.name = "OpenCase"
	open_btn.text = tr("Открыть за 1 ключ")
	open_btn.theme_type_variation = &"PrimaryButton"
	open_btn.icon = KEY_ICON
	open_btn.custom_minimum_size.y = 66
	open_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	open_btn.disabled = Meta.case_keys() < 1
	_list.add_child(open_btn)

	var skip_btn := Button.new()
	skip_btn.name = "SkipReveal"
	skip_btn.text = tr("Показать результат")
	skip_btn.theme_type_variation = &"SecondaryButton"
	skip_btn.custom_minimum_size.y = 62
	skip_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skip_btn.visible = false
	skip_btn.pressed.connect(_finish_reveal)
	_list.add_child(skip_btn)

	var error := Label.new()
	error.theme_type_variation = &"HintLabel"
	error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error.visible = false
	_list.add_child(error)

	var dup_hint := Label.new()
	dup_hint.theme_type_variation = &"HintLabel"
	dup_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dup_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dup_hint.text = tr("Дубликат: +%d гемов") % DATA.CASE_DUPLICATE_GEMS
	_list.add_child(dup_hint)

	open_btn.pressed.connect(func() -> void:
		if _reveal != null:
			return
		open_btn.disabled = true
		var outcome := Meta.open_case()
		if outcome.is_empty():
			open_btn.disabled = Meta.case_keys() < 1
			error.text = tr("Не удалось сохранить награду")
			error.visible = true
			return
		error.visible = false
		keys.text = tr("Ключи: %d") % Meta.case_keys()
		open_btn.visible = false
		skip_btn.visible = true
		info_pill.visible = true
		_play_reveal(outcome.id, portrait, name_label, meta_label))

	_section_heading(tr("Коты в кейсе"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_list.add_child(grid)
	_cat_grids.append(grid)
	for id: String in DATA.CASE_WEIGHTS:
		grid.add_child(_case_cat_tile(DATA.cat(id), int(DATA.CASE_WEIGHTS[id]), Meta.is_cat_unlocked(id)))


func _case_cat_tile(cat: Dictionary, chance: int, unlocked: bool) -> PanelContainer:
	var rarity := String(cat.get("rarity", "common"))
	var accent: Color = RARITY_COLOR.get(rarity, Color("A8754A"))

	var tile := PanelContainer.new()
	tile.name = "CaseCat_" + String(cat.get("id", ""))
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.theme_type_variation = &"SoftCardSage" if unlocked else &"SoftCard"

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	tile.add_child(col)

	var header := HBoxContainer.new()
	col.add_child(header)

	var stars := Label.new()
	stars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stars.theme_type_variation = &"HintLabel"
	stars.add_theme_color_override("font_color", accent.darkened(0.1))
	stars.text = "★".repeat(DATA.rarity_stars(rarity))
	header.add_child(stars)

	var odds_pill := PanelContainer.new()
	odds_pill.theme_type_variation = &"HoneyChip"
	header.add_child(odds_pill)

	var odds := Label.new()
	odds.name = "Chance"
	odds.theme_type_variation = &"HintLabel"
	odds.add_theme_font_size_override("font_size", 15)
	odds.text = "%d%%" % chance
	odds_pill.add_child(odds)

	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(92, 92)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.theme_type_variation = &"LightWellSage" if unlocked else &"LightWell"
	col.add_child(slot)

	var cat_tex := ART.cat_texture(String(cat.get("id", "")))
	if cat_tex != null:
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.texture = cat_tex
		pic.modulate = Color.WHITE if unlocked else Color(1, 1, 1, 0.85)
		slot.add_child(pic)
	else:
		var ph := Label.new()
		ph.theme_type_variation = &"TitleLabel"
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.text = tr(String(cat.get("name", "?"))).left(1) if unlocked else "?"
		slot.add_child(ph)

	var title := Label.new()
	title.theme_type_variation = &"BodyLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.text = tr(String(cat.get("name", "")))
	col.add_child(title)

	var state := Label.new()
	state.theme_type_variation = &"HintLabel"
	state.add_theme_font_size_override("font_size", 15)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state.text = ("✓ " + tr("В кафе")) if unlocked else tr(DATA.rarity_name(rarity))
	col.add_child(state)
	return tile


func _play_reveal(id: String, portrait: TextureRect, name_label: Label, meta_label: Label) -> void:
	_scroll.set_deferred("scroll_vertical", 0)
	var faces := DATA.CASE_WEIGHTS.keys()
	var apply_face := func(face_id: String) -> void:
		var c: Dictionary = DATA.cat(face_id)
		var rarity := String(c.get("rarity", "common"))
		portrait.texture = ART.cat_texture(face_id)
		portrait.modulate = Color.WHITE
		name_label.text = tr(String(c.get("name", "")))
		name_label.visible = true
		meta_label.text = "%s · %s" % ["★".repeat(DATA.rarity_stars(rarity)), tr(DATA.rarity_name(rarity))]
		meta_label.visible = true
	apply_face.call(String(faces[0]))
	_reveal = create_tween()
	for i in range(1, 10):
		var face: String = id if i == 9 else String(faces[i % faces.size()])
		_reveal.tween_interval(0.045 + i * i * 0.0025)
		_reveal.tween_callback(func() -> void:
			apply_face.call(face)
			_case_feedback())
	_reveal.tween_interval(0.12)
	_reveal.finished.connect(_finish_reveal)
	_relayout()


func _stop_reveal() -> void:
	if _reveal != null:
		_reveal.kill()
		_reveal = null


func _finish_reveal() -> void:
	_stop_reveal()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_build_case(true)
	_scroll.set_deferred("scroll_vertical", 0)
	_relayout()
	_result_accent()


func _result_accent() -> void:
	if not visible:
		return
	Haptics.impact(HAPTICS.ImpactStyle.MEDIUM)
	if not SaveManager.get_value("sound_enabled", true):
		return
	if _accent_player == null:
		_accent_player = AudioStreamPlayer.new()
		var wave := AudioStreamWAV.new()
		wave.mix_rate = 22050
		var pcm := PackedByteArray()
		for i in 2600:
			var note := 523.25 if i < 1100 else 784.0
			pcm.append(roundi(52.0 * sin(i * TAU * note / 22050.0) * exp(-i / 700.0)) & 255)
		wave.data = pcm
		_accent_player.stream = wave
		add_child(_accent_player)
	_accent_player.play()


func _case_feedback() -> void:
	if not visible:
		return
	var now := Time.get_ticks_msec()
	if now - _last_tick < 45:
		return
	_last_tick = now
	Haptics.selection()
	if SaveManager.get_value("sound_enabled", true):
		_play_case_tick()


func _play_case_tick() -> void:
	if _tick_player == null:
		_tick_player = AudioStreamPlayer.new()
		var wave := AudioStreamWAV.new()
		wave.mix_rate = 22050
		var pcm := PackedByteArray()
		for i in 330:
			pcm.append(roundi(46.0 * sin(i * 0.38) * exp(-i / 37.0)) & 255)
		wave.data = pcm
		_tick_player.stream = wave
		add_child(_tick_player)
	_tick_player.play()


func _update_clock() -> void:
	if _tab != 1 or not is_instance_valid(_clock):
		return
	if visible and _daily_day != Meta.local_day():
		_rebuild()
		_relayout()
		return
	var seconds := Meta.seconds_until_daily_reset()
	_clock.text = tr("Обновление через %02d:%02d:%02d") % [seconds / 3600, (seconds / 60) % 60, seconds % 60]


# --- 2. Коты (витрина активного бариста + двухколоночный альбом) -------------

func _build_cats() -> void:
	var active_id := String(SaveManager.get_value("active_barista", ""))
	if active_id.is_empty() and not Meta.unlocked_cats.is_empty():
		active_id = String(Meta.unlocked_cats[0])

	# Компактная плашка прогресса коллекции и общего бонуса монет.
	var summary := PanelContainer.new()
	summary.theme_type_variation = &"SoftCard"
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(summary)

	var sum_col := VBoxContainer.new()
	sum_col.add_theme_constant_override("separation", 8)
	summary.add_child(sum_col)

	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 10)
	sum_col.add_child(sum_row)

	var count_lbl := Label.new()
	count_lbl.theme_type_variation = &"HeaderLabel"
	count_lbl.add_theme_font_size_override("font_size", 19)
	count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	count_lbl.text = tr("Коллекция: %d / %d") % [Meta.cat_count(), DATA.CATS.size()]
	sum_row.add_child(count_lbl)

	var bonus_chip := PanelContainer.new()
	bonus_chip.theme_type_variation = &"HoneyChip"
	sum_row.add_child(bonus_chip)

	var bonus_lbl := Label.new()
	bonus_lbl.theme_type_variation = &"HintLabel"
	bonus_lbl.add_theme_font_size_override("font_size", 15)
	bonus_lbl.add_theme_color_override("font_color", Color("3E2414"))
	bonus_lbl.text = tr("+%d%% за заказ") % Meta.cat_bonus_percent(active_id)
	bonus_chip.add_child(bonus_lbl)

	# Мягкий декоративный прогресс-бар коллекции (Panel не растягивает anchor_right до 1.0).
	var track := Panel.new()
	track.custom_minimum_size.y = 10.0
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t_bg := StyleBoxFlat.new()
	t_bg.bg_color = Color("EADBC4")
	t_bg.set_corner_radius_all(5)
	t_bg.set_content_margin_all(0.0)
	track.add_theme_stylebox_override("panel", t_bg)
	track.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	sum_col.add_child(track)

	var fill := ColorRect.new()
	fill.color = Color("6F9E46")
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_right = clampf(float(Meta.cat_count()) / maxf(1.0, float(DATA.CATS.size())), 0.0, 1.0)
	fill.anchor_bottom = 1.0
	fill.offset_left = 0.0
	fill.offset_top = 0.0
	fill.offset_right = 0.0
	fill.offset_bottom = 0.0
	track.add_child(fill)

	# Карточка активного бариста — крупно на видном месте сверху.
	var active_cat: Dictionary = DATA.cat(active_id)
	if not active_cat.is_empty() and Meta.is_cat_unlocked(active_id):
		var hero := CAT_CARD.instantiate()
		_list.add_child(hero)
		hero.setup(active_cat, true, "", true, true)

	var unlocked_others: Array = []
	var locked_cats: Array = []
	for item in DATA.CATS:
		var id := String(item.get("id", ""))
		if id == active_id:
			continue
		if Meta.is_cat_unlocked(id):
			unlocked_others.append(item)
		else:
			locked_cats.append(item)

	if not unlocked_others.is_empty():
		_section_heading(tr("В кафе"))
		var grid := _make_cat_grid()
		for item in unlocked_others:
			grid.add_child(_cat_gallery_tile(item, true, active_id))

	if not locked_cats.is_empty():
		_section_heading(tr("Ещё не открыты"))
		var grid := _make_cat_grid()
		for item in locked_cats:
			grid.add_child(_cat_gallery_tile(item, false, active_id))


func _make_cat_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_list.add_child(grid)
	_cat_grids.append(grid)
	return grid


func _cat_gallery_tile(cat: Dictionary, unlocked: bool, active_id: String) -> PanelContainer:
	var id := String(cat.get("id", ""))
	var rarity := String(cat.get("rarity", "common"))
	var is_rare := rarity != "common"
	var accent: Color = RARITY_COLOR.get(rarity, Color("A8754A"))
	var selectable := unlocked and not bool(cat.get("cosmetic", false))
	var is_active := id == active_id

	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_active:
		tile.theme_type_variation = &"SoftCardSage"
	elif not unlocked:
		tile.theme_type_variation = &"SoftCardMuted"
	else:
		tile.theme_type_variation = &"SoftCardGold" if is_rare else &"SoftCard"

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	tile.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	col.add_child(top)

	var stars := Label.new()
	stars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stars.theme_type_variation = &"HintLabel"
	stars.add_theme_color_override("font_color", accent.darkened(0.08) if unlocked else Color("9A7B62"))
	stars.text = "★".repeat(DATA.rarity_stars(rarity))
	top.add_child(stars)

	var rar_chip := PanelContainer.new()
	rar_chip.theme_type_variation = &"HoneyChip" if (is_rare and unlocked) else &"CreamChip"
	top.add_child(rar_chip)

	var rar_lbl := Label.new()
	rar_lbl.theme_type_variation = &"HintLabel"
	rar_lbl.add_theme_font_size_override("font_size", 13)
	rar_lbl.text = tr(DATA.rarity_name(rarity))
	rar_chip.add_child(rar_lbl)

	var well := PanelContainer.new()
	well.custom_minimum_size = Vector2(96, 96)
	well.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	well.theme_type_variation = &"LightWellSage" if is_active else (&"LightWellGold" if (is_rare and unlocked) else &"LightWell")
	col.add_child(well)

	var tex := ART.cat_texture(id)
	if tex != null:
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.texture = tex
		pic.modulate = Color.WHITE if unlocked else Color(0.24, 0.15, 0.09, 0.50)
		well.add_child(pic)
	else:
		var ph := Label.new()
		ph.theme_type_variation = &"TitleLabel"
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.text = tr(String(cat.get("name", "?"))).left(1) if unlocked else "?"
		well.add_child(ph)

	var name_lbl := Label.new()
	name_lbl.theme_type_variation = &"HeaderLabel"
	name_lbl.add_theme_font_size_override("font_size", 19)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.text = tr(String(cat.get("name", "")))
	if not unlocked:
		name_lbl.add_theme_color_override("font_color", Color("7A563E"))
	col.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.theme_type_variation = &"HintLabel"
	role_lbl.add_theme_font_size_override("font_size", 14)
	role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_lbl.text = tr(String(cat.get("role", "")))
	col.add_child(role_lbl)

	var perk := DATA.barista_perk(id)
	if not perk.is_empty():
		var perk_chip := PanelContainer.new()
		perk_chip.theme_type_variation = &"SageChip" if unlocked else &"CreamChip"
		col.add_child(perk_chip)
		var perk_lbl := Label.new()
		perk_lbl.theme_type_variation = &"HintLabel"
		perk_lbl.add_theme_font_size_override("font_size", 13)
		perk_lbl.add_theme_color_override("font_color", Color("34541C") if unlocked else Color("7A563E"))
		perk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		perk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		perk_lbl.text = "★ " + tr(DATA.perk_text(perk))
		perk_chip.add_child(perk_lbl)

	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(push)

	if selectable:
		var btn := Button.new()
		btn.custom_minimum_size.y = 46
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.theme_type_variation = &"GeneratorButton" if is_active else &"CompactPrimary"
		btn.text = tr("Активен") if is_active else tr("Выбрать")
		btn.disabled = is_active
		btn.pressed.connect(func() -> void:
			barista_selected.emit(id)
			_rebuild()
			_relayout())
		col.add_child(btn)
	elif unlocked:
		var badge := PanelContainer.new()
		badge.theme_type_variation = &"HoneyChip"
		col.add_child(badge)
		var blbl := Label.new()
		blbl.theme_type_variation = &"HintLabel"
		blbl.add_theme_font_size_override("font_size", 14)
		blbl.add_theme_color_override("font_color", Color("3E2414"))
		blbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		blbl.text = "★ " + tr("В кафе")
		badge.add_child(blbl)
	else:
		var req := PanelContainer.new()
		req.theme_type_variation = &"CreamChip"
		col.add_child(req)
		var rlbl := Label.new()
		rlbl.theme_type_variation = &"HintLabel"
		rlbl.add_theme_font_size_override("font_size", 13)
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rlbl.text = tr(Meta.cat_status(cat))
		req.add_child(rlbl)

	return tile


func _section_heading(text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_list.add_child(row)
	for side in 2:
		var line := ColorRect.new()
		line.color = Color("C2855288")
		line.custom_minimum_size = Vector2(24, 2)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(line)
		if side == 0:
			var lbl := Label.new()
			lbl.theme_type_variation = &"HeaderLabel"
			lbl.add_theme_font_size_override("font_size", 20)
			lbl.text = text
			row.add_child(lbl)
