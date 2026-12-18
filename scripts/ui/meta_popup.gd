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
	_relayout()


func _relayout() -> void:
	var ins := SAFE.insets()
	var width := clampf(get_viewport().get_visible_rect().size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0, 0.0, 660.0)
	_panel.custom_minimum_size.x = width
	if is_instance_valid(_daily_grid) and _daily_grid.get_child_count() > 0:
		var inner_w := width - 72.0
		var tile_width := (_daily_grid.get_child(0) as Control).get_combined_minimum_size().x + 10.0
		_daily_grid.columns = clampi(floori(inner_w / tile_width), 1, 3)
	super()


func _rebuild() -> void:
	_stop_reveal()
	_daily_grid = null
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	match _tab:
		0: _build_pass()
		1: _build_daily()
		2: _build_cats()
		3: _build_case()


# --- 0. Пропуск (иллюстрированный навес + дорожка наград) --------------------

func _build_pass() -> void:
	var claimed := int(SaveManager.get_value("pass_claimed_through", 0))
	var level_max := int(Config.get_value("cafe_level_max"))
	var ready_count := maxi(0, mini(Progress.level, level_max) - claimed)

	# Иллюстрированная сцена-баннер с навесом, гирляндой и спящим котом.
	var hero := Control.new()
	hero.custom_minimum_size.y = 200.0
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(hero)

	var bg := TextureRect.new()
	bg.texture = PASS_HEADER_TEX
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(bg)

	# Поверх деревянной стены — медальон уровня и прогресс XP.
	var overlay := MarginContainer.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_theme_constant_override("margin_left", 16)
	overlay.add_theme_constant_override("margin_right", 16)
	overlay.add_theme_constant_override("margin_top", 24)
	overlay.add_theme_constant_override("margin_bottom", 34)
	hero.add_child(overlay)

	var hcol := VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 8)
	hcol.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay.add_child(hcol)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hcol.add_child(top_row)

	var med_wrap := Control.new()
	med_wrap.custom_minimum_size = Vector2(76, 82)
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
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = tr("Уровень %d — максимальный") % Progress.level if Progress.is_max_level() \
		else tr("Уровень %d · %d / %d XP") % [Progress.level, Progress.xp, Progress.xp_next()]
	xp_col.add_child(status)

	var bar := ProgressBar.new()
	bar.theme_type_variation = &"EventBar"
	bar.max_value = 1.0
	bar.value = Progress.progress_ratio()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 26
	xp_col.add_child(bar)

	# Строка с подсказкой следующей награды и кнопкой «Забрать всё».
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	_list.add_child(action_row)

	var next_lbl := Label.new()
	next_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_lbl.theme_type_variation = &"HintLabel"
	next_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_lbl.text = tr("Следующая награда: %d монет") % Meta.pass_coins(claimed + 1) if claimed < level_max \
		else tr("Все награды пропуска получены.")
	action_row.add_child(next_lbl)

	var claim_all := Button.new()
	claim_all.theme_type_variation = &"SuccessButton" if ready_count > 0 else &"SecondaryButton"
	claim_all.custom_minimum_size = Vector2(168, 54)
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
	action_row.add_child(claim_all)

	# Горизонтальная лента наград с единым деревянным рельсом уровней.
	var track_frame := PanelContainer.new()
	track_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_frame.theme_type_variation = &"PassTrack"
	_list.add_child(track_frame)

	var hscroll := ScrollContainer.new()
	hscroll.custom_minimum_size.y = 290.0
	hscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	hscroll.scroll_horizontal_by_default = true
	hscroll.scroll_deadzone = 12
	track_frame.add_child(hscroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	hscroll.add_child(row)

	var target: Control
	for level in range(1, level_max + 1):
		var got := level <= claimed
		var ready := level == claimed + 1 and level <= Progress.level
		var reached := level <= Progress.level

		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(142, 268)
		col.add_theme_constant_override("separation", 8)
		row.add_child(col)

		var card := PanelContainer.new()
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.theme_type_variation = &"CafeCardGold" if ready else (&"CafeCardSage" if got else &"CafeCard")
		col.add_child(card)

		var card_box := VBoxContainer.new()
		card_box.alignment = BoxContainer.ALIGNMENT_CENTER
		card_box.add_theme_constant_override("separation", 6)
		card.add_child(card_box)

		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(68, 68)
		slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot.theme_type_variation = &"PortraitSlotGold" if ready else (&"PortraitSlotSage" if got else &"ItemSlot")
		card_box.add_child(slot)

		var coin_pic := TextureRect.new()
		coin_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin_pic.texture = COIN_ICON
		coin_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		coin_pic.modulate = Color(1, 1, 1, 0.65) if got else Color.WHITE
		slot.add_child(coin_pic)

		var amount := Label.new()
		amount.theme_type_variation = &"HeaderLabel"
		amount.add_theme_font_size_override("font_size", 21)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		amount.text = "+%d" % Meta.pass_coins(level)
		card_box.add_child(amount)

		if ready:
			var btn := Button.new()
			btn.theme_type_variation = &"SuccessButton"
			btn.add_theme_font_size_override("font_size", 18)
			btn.custom_minimum_size.y = 44
			btn.text = tr("Забрать")
			btn.pressed.connect(func() -> void:
				if Meta.claim_pass(level):
					refresh())
			card_box.add_child(btn)
		else:
			var st := Label.new()
			st.theme_type_variation = &"HintLabel"
			st.add_theme_font_size_override("font_size", 15)
			st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			st.text = ("✓ " + tr("Получено")) if got else tr("Закрыто")
			card_box.add_child(st)

		# Нижний рельс с медальоном уровня.
		var rail_wrap := Control.new()
		rail_wrap.custom_minimum_size.y = 54.0
		col.add_child(rail_wrap)

		var rail := ColorRect.new()
		rail.color = Color("6F9E46") if got else (Color("E8A838") if reached else Color("8C623966"))
		rail.anchor_top = 0.5
		rail.anchor_bottom = 0.5
		rail.anchor_left = 0.5 if level == 1 else 0.0
		rail.anchor_right = 0.5 if level == level_max else 1.0
		rail.offset_top = -4.0
		rail.offset_bottom = 4.0
		rail.offset_left = 0.0 if level == 1 else -6.0
		rail.offset_right = 0.0 if level == level_max else 6.0
		rail_wrap.add_child(rail)

		var badge_wrap := Control.new()
		badge_wrap.custom_minimum_size = Vector2(48, 52)
		badge_wrap.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		badge_wrap.offset_left = -24.0
		badge_wrap.offset_right = 24.0
		badge_wrap.offset_top = -26.0
		badge_wrap.offset_bottom = 26.0
		rail_wrap.add_child(badge_wrap)

		var badge_tex := TextureRect.new()
		badge_tex.texture = BADGE_LEVEL_TEX
		badge_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		badge_tex.modulate = Color(0.85, 1.08, 0.82) if got else (Color.WHITE if reached else Color(0.75, 0.70, 0.65))
		badge_wrap.add_child(badge_tex)

		var num := Label.new()
		num.theme_type_variation = &"WoodLabel"
		num.add_theme_font_size_override("font_size", 17)
		num.text = str(level)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		num.offset_top = 6.0
		badge_wrap.add_child(num)

		if level == mini(claimed + 1, level_max):
			target = col
	if target != null:
		hscroll.ensure_control_visible.call_deferred(target)


# --- 1. Ежедневная награда (штамп-карта + золотой день 7) --------------------

func _build_daily() -> void:
	_daily_day = Meta.local_day()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_list.add_child(header)

	var streak_pill := PanelContainer.new()
	streak_pill.theme_type_variation = &"WoodPill"
	streak_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	header.add_child(streak_pill)

	var streak_lbl := Label.new()
	streak_lbl.theme_type_variation = &"WoodLabel"
	streak_lbl.text = TranslationServer.translate("Стрик: %d / %d") % [Meta.daily_streak, DATA.DAILY_DAYS]
	streak_pill.add_child(streak_lbl)

	var clock_pill := PanelContainer.new()
	clock_pill.theme_type_variation = &"CreamPill"
	clock_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(clock_pill)

	_clock = Label.new()
	_clock.theme_type_variation = &"HintLabel"
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clock_pill.add_child(_clock)
	_update_clock()

	var grid := GridContainer.new()
	_daily_grid = grid
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_list.add_child(grid)
	var today := Meta.next_day()
	var claimable := Meta.can_claim()
	for index in mini(6, DATA.DAILY_REWARDS.size()):
		var tile := DAILY_TILE.instantiate()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		tile.setup(DATA.DAILY_REWARDS[index], index + 1, today, claimable)

	# День 7 — широкая золотая витрина со скруглённой маской для daily_day7.png.
	if DATA.DAILY_REWARDS.size() >= 7:
		var day7_done := Meta.daily_streak >= 7 and not claimable
		var day7_today := today == 7
		var d7_wrap := PanelContainer.new()
		d7_wrap.custom_minimum_size.y = 126.0
		d7_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var d7_mask := StyleBoxFlat.new()
		d7_mask.bg_color = Color.WHITE
		d7_mask.set_corner_radius_all(18)
		d7_mask.set_content_margin_all(0.0)
		d7_wrap.add_theme_stylebox_override("panel", d7_mask)
		d7_wrap.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		_list.add_child(d7_wrap)

		var d7_bg := TextureRect.new()
		d7_bg.texture = DAY7_BG_TEX
		d7_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d7_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		d7_bg.modulate = Color(0.82, 0.92, 0.80) if day7_done else (Color(1.05, 1.05, 1.0) if day7_today else Color(0.92, 0.88, 0.82))
		d7_wrap.add_child(d7_bg)

		var d7_pad := MarginContainer.new()
		d7_pad.add_theme_constant_override("margin_left", 16)
		d7_pad.add_theme_constant_override("margin_right", 16)
		d7_pad.add_theme_constant_override("margin_top", 10)
		d7_pad.add_theme_constant_override("margin_bottom", 10)
		d7_wrap.add_child(d7_pad)

		var d7_row := HBoxContainer.new()
		d7_row.add_theme_constant_override("separation", 12)
		d7_pad.add_child(d7_row)

		var d7_key := TextureRect.new()
		d7_key.texture = KEY_ICON
		d7_key.custom_minimum_size = Vector2(72, 72)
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

		var d7_title := Label.new()
		d7_title.theme_type_variation = &"HeaderLabel"
		d7_title.add_theme_font_size_override("font_size", 21)
		d7_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d7_title.text = tr("Седьмой день: ключ от кейса.")
		d7_text.add_child(d7_title)

		var d7_state := Label.new()
		d7_state.theme_type_variation = &"BodyLabel"
		d7_state.add_theme_font_size_override("font_size", 17)
		d7_state.text = ("✓ " + tr("Получено")) if day7_done else (tr("Забрать") if (day7_today and claimable) else tr("Закрыто"))
		d7_text.add_child(d7_state)

		var d7_chest := TextureRect.new()
		d7_chest.texture = CASE_ICON
		d7_chest.custom_minimum_size = Vector2(76, 76)
		d7_chest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d7_chest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d7_chest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d7_chest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		d7_row.add_child(d7_chest)

	var claim := Button.new()
	claim.theme_type_variation = &"SuccessButton" if Meta.can_claim() else &"SecondaryButton"
	claim.text = tr("Забрать") if Meta.can_claim() else tr("Уже получено")
	claim.custom_minimum_size.y = 66
	claim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	claim.disabled = not Meta.can_claim()
	claim.pressed.connect(func() -> void: daily_claim_requested.emit())
	_list.add_child(claim)


# --- 3. Кейсы (солнечная сцена с подушкой + сетка шансов) --------------------

func _build_case(just_opened := false) -> void:
	var result: Dictionary = SaveManager.get_value("case_result", {})
	var cat: Dictionary = DATA.cat(result.get("id", ""))
	var preview_id := String(cat.get("id", DATA.CASE_WEIGHTS.keys()[0]))
	var preview_cat: Dictionary = cat if not cat.is_empty() else DATA.cat(preview_id)

	# Полноширинная иллюстрированная сцена case_stage.png с подушкой-подиумом.
	var stage_wrap := Control.new()
	stage_wrap.custom_minimum_size.y = 300.0
	stage_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(stage_wrap)

	var stage_bg := TextureRect.new()
	stage_bg.texture = CASE_STAGE_TEX
	stage_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stage_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_wrap.add_child(stage_bg)

	var stage_pad := MarginContainer.new()
	stage_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	open_btn.disabled = Meta.case_keys() < 1
	_list.add_child(open_btn)

	var skip_btn := Button.new()
	skip_btn.name = "SkipReveal"
	skip_btn.text = tr("Показать результат")
	skip_btn.theme_type_variation = &"SecondaryButton"
	skip_btn.custom_minimum_size.y = 62
	skip_btn.visible = false
	skip_btn.pressed.connect(_finish_reveal)
	_list.add_child(skip_btn)

	var error := Label.new()
	error.theme_type_variation = &"HintLabel"
	error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error.visible = false
	_list.add_child(error)

	var dup_hint := Label.new()
	dup_hint.theme_type_variation = &"HintLabel"
	dup_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_list.add_child(grid)
	for id: String in DATA.CASE_WEIGHTS:
		grid.add_child(_case_cat_tile(DATA.cat(id), int(DATA.CASE_WEIGHTS[id]), Meta.is_cat_unlocked(id)))


func _case_cat_tile(cat: Dictionary, chance: int, unlocked: bool) -> PanelContainer:
	var rarity := String(cat.get("rarity", "common"))
	var accent: Color = RARITY_COLOR.get(rarity, Color("A8754A"))

	var tile := PanelContainer.new()
	tile.name = "CaseCat_" + String(cat.get("id", ""))
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.theme_type_variation = &"CafeCardSage" if unlocked else &"CafeCard"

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
	odds_pill.theme_type_variation = &"HoneyPill"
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
	slot.theme_type_variation = &"PortraitSlotSage" if unlocked else &"PortraitSlot"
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


# --- 2. Коты (активный бариста сверху + альбом) ------------------------------

func _build_cats() -> void:
	var active_id := String(SaveManager.get_value("active_barista", ""))
	if active_id.is_empty() and not Meta.unlocked_cats.is_empty():
		active_id = String(Meta.unlocked_cats[0])

	var summary := PanelContainer.new()
	summary.theme_type_variation = &"WoodPill"
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(summary)

	var summary_lbl := Label.new()
	summary_lbl.theme_type_variation = &"WoodLabel"
	summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_lbl.text = TranslationServer.translate("Открыто: %d / %d · бонус +%d%% за заказ") % [
		Meta.cat_count(), DATA.CATS.size(), Meta.cat_bonus_percent(active_id),
	]
	summary.add_child(summary_lbl)

	# Сначала закрепляем активного бариста, затем остальных (открытых выше закрытых).
	var ordered: Array = []
	for item in DATA.CATS:
		if String(item.get("id", "")) == active_id:
			ordered.append(item)
	for item in DATA.CATS:
		var id := String(item.get("id", ""))
		if id != active_id and Meta.is_cat_unlocked(id):
			ordered.append(item)
	for item in DATA.CATS:
		var id := String(item.get("id", ""))
		if id != active_id and not Meta.is_cat_unlocked(id):
			ordered.append(item)

	for item in ordered:
		var cat: Dictionary = item
		var id := String(cat.get("id", ""))
		var unlocked := Meta.is_cat_unlocked(id)
		var selectable := unlocked and not bool(cat.get("cosmetic", false))
		var card := CAT_CARD.instantiate()
		_list.add_child(card)
		card.setup(cat, unlocked, "", selectable, id == active_id)
		if selectable:
			card.selected.connect(func(cat_id: String) -> void:
				barista_selected.emit(cat_id)
				_rebuild()
				_relayout())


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
