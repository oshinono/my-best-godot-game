extends SceneTree

## Сборка единой темы интерфейса: res://resources/ui_theme.tres.
##
## Все вторичные экраны, кнопки, карточки, вывески и полки используют
## настоящие иллюстрированные 9-patch PNG из assets/ui/kit/ (StyleBoxTexture),
## нарисованные в стиле assets/backgrounds/main_cafe_scene.png.
## Вариации главного экрана (Order*, Wallet*, MainDock, EventBar, Toast*,
## ServeButton, RerollBadge, EnergyPlus) сохранены без изменения внешнего вида.
##
## Запуск:
##   godot --headless --path . -s res://tools/build_ui_theme.gd -- theme

const THEME_PATH := "res://resources/ui_theme.tres"
const KIT := "res://assets/ui/kit/"

const TEXT := Color("3E2414")
const MUTED := Color("7A563E")
const OUTLINE := Color("4E2F1A")
const OUTLINE_DEEP := Color("361D0E")
const CREAM_TEXT := Color("FFF6E6")
const CREAM_CARD := Color("FFF8EC")
const CREAM_WARM := Color("EFE1C4")
const CREAM_DISABLED := Color("E5DAC8")
const WOOD_DARK := Color("7B4826")
const WOOD_MID := Color("9E6337")
const WOOD_LIGHT := Color("C28552")
const WOOD_HIGHLIGHT := Color("D9A574")
const SAGE := Color("6F9E46")
const SAGE_HOVER := Color("7FB054")
const SAGE_PRESSED := Color("588235")
const SAGE_BORDER := Color("3E5D23")
const SAGE_OUTLINE := Color("2F491A")
const HONEY := Color("E8A838")
const TERRACOTTA := Color("D97852")
const SHADOW_WARM := Color("3E241433")


func _init() -> void:
	if OS.get_cmdline_user_args().has("theme"):
		_build_theme()
	else:
		push_error("build_ui_theme: укажите шаг: -- theme")
	quit()


func _build_theme() -> void:
	var theme := Theme.new()

	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"SF Pro Rounded", "Avenir Next", "Arial Rounded MT Bold",
		"Nunito", "Noto Sans", "sans-serif",
	])
	theme.default_font = font

	theme.set_color("font_color", "Label", TEXT)
	_button_text(theme, "Button", 24)
	theme.clear_font_size("font_size", "Button")

	# Загружаем иллюстрированный UI-кит (9-patch PNG).
	var t_popup := _tex("popup_frame.png")
	var t_sign := _tex("header_sign.png")
	var t_shelf := _tex("cafe_shelf.png")
	var t_pill := _tex("pill_wood.png")
	var t_btn_honey := _tex("btn_honey.png")
	var t_btn_sage := _tex("btn_sage.png")
	var t_btn_cream := _tex("btn_cream.png")
	var t_btn_terra := _tex("btn_terracotta.png")
	var t_btn_close := _tex("btn_close.png")
	var t_btn_back := _tex("btn_back.png")
	var t_card_cream := _tex("card_cream.png")
	var t_card_gold := _tex("card_gold.png")
	var t_card_sage := _tex("card_sage.png")
	var t_slot := _tex("slot_recessed.png")

	var btn_tm := Vector4(32, 16, 32, 20)
	var btn_cm := Vector4(22, 10, 22, 14)
	var btn_cm_sm := Vector4(16, 7, 16, 10)

	# --- Иллюстрированные кнопки (StyleBoxTexture) ---
	_tex_button(theme, "PrimaryButton", 23, t_btn_honey, btn_tm, btn_cm, TEXT)
	_tex_button(theme, "BuyButton", 21, t_btn_honey, btn_tm, btn_cm_sm, TEXT)
	_tex_button(theme, "SuccessButton", 22, t_btn_sage, btn_tm, btn_cm, CREAM_TEXT, SAGE_OUTLINE, 4)
	_tex_button(theme, "SecondaryButton", 21, t_btn_cream, btn_tm, btn_cm, TEXT)
	_tex_button(theme, "SmallButton", 19, t_btn_cream, btn_tm, btn_cm_sm, TEXT)
	_tex_button(theme, "SquareButton", 22, t_btn_cream, btn_tm, Vector4(8, 6, 8, 8), TEXT)
	_tex_button(theme, "DangerButton", 21, t_btn_terra, btn_tm, btn_cm, CREAM_TEXT, OUTLINE_DEEP, 3)

	# Компактные кнопки для карточек, фильтров и компактных диалогов.
	var cbtn_cm := Vector4(14, 6, 14, 9)
	_tex_button(theme, "CompactPrimary", 18, t_btn_honey, btn_tm, cbtn_cm, TEXT)
	_tex_button(theme, "CompactSuccess", 18, t_btn_sage, btn_tm, cbtn_cm, CREAM_TEXT, SAGE_OUTLINE, 3)
	_tex_button(theme, "CompactSecondary", 18, t_btn_cream, btn_tm, cbtn_cm, TEXT)
	_tex_button(theme, "CompactDanger", 18, t_btn_terra, btn_tm, cbtn_cm, CREAM_TEXT, OUTLINE_DEEP, 3)
	theme.set_constant("icon_max_width", "CompactPrimary", 26)
	theme.set_constant("icon_max_width", "CompactSuccess", 26)
	theme.set_constant("icon_max_width", "CompactSecondary", 26)
	theme.set_constant("icon_max_width", "CompactDanger", 26)

	# Фильтр-чипы для каталогов (магазин мебели и др.).
	theme.set_type_variation("FilterChip", "Button")
	var fchip_off := _panel_box(Color("F7EEDB"), Color("C8A882"), 2, 18, Vector4(14, 6, 14, 7))
	var fchip_hover := _panel_box(Color("FFF6E4"), WOOD_MID, 2, 18, Vector4(14, 6, 14, 7))
	var fchip_on := _panel_box(HONEY, OUTLINE, 2, 18, Vector4(14, 6, 14, 7))
	_apply_shadow(fchip_on, Color("3E241426"), 3, Vector2(0, 2))
	theme.set_stylebox("normal", "FilterChip", fchip_off)
	theme.set_stylebox("hover", "FilterChip", fchip_hover)
	theme.set_stylebox("pressed", "FilterChip", fchip_on)
	theme.set_stylebox("hover_pressed", "FilterChip", fchip_on)
	theme.set_stylebox("disabled", "FilterChip", fchip_off)
	theme.set_stylebox("focus", "FilterChip", StyleBoxEmpty.new())
	_button_text(theme, "FilterChip", 17, MUTED)
	theme.set_color("font_hover_color", "FilterChip", TEXT)
	theme.set_color("font_pressed_color", "FilterChip", TEXT)
	theme.set_color("font_hover_pressed_color", "FilterChip", TEXT)

	# Шалфейная кнопка «Активен» (в disabled остаётся сочной зелёной).
	theme.set_type_variation("GeneratorButton", "Button")
	var gen_box := _nine(t_btn_sage, btn_tm, btn_cm_sm)
	_tex_states(theme, "GeneratorButton", gen_box, gen_box)
	_button_text(theme, "GeneratorButton", 19, CREAM_TEXT, SAGE_OUTLINE, 4)
	theme.set_color("font_disabled_color", "GeneratorButton", CREAM_TEXT)
	theme.set_constant("icon_max_width", "GeneratorButton", 38)
	theme.set_constant("h_separation", "GeneratorButton", 8)

	# Круглые кнопки с нарисованной иконкой (без текста).
	_icon_button(theme, "CloseButton", t_btn_close)
	_icon_button(theme, "BackButton", t_btn_back)

	# Вкладки внутри деревянного сегментного бара WoodTabs.
	theme.set_type_variation("TabButton", "Button")
	var tab_off := StyleBoxEmpty.new()
	var tab_off_hover := _flat(Color(1, 0.94, 0.84, 0.14), Color(0, 0, 0, 0), 0, 16)
	var tab_on := _nine(t_btn_honey, btn_tm, Vector4(14, 6, 14, 9))
	var tab_on_hover := tab_on.duplicate() as StyleBoxTexture
	tab_on_hover.modulate_color = Color(1.06, 1.06, 1.04)
	theme.set_stylebox("normal", "TabButton", tab_off)
	theme.set_stylebox("hover", "TabButton", tab_off_hover)
	theme.set_stylebox("pressed", "TabButton", tab_on)
	theme.set_stylebox("hover_pressed", "TabButton", tab_on_hover)
	theme.set_stylebox("disabled", "TabButton", tab_off)
	theme.set_stylebox("focus", "TabButton", StyleBoxEmpty.new())
	theme.set_font_size("font_size", "TabButton", 21)
	theme.set_color("font_color", "TabButton", Color("E8D5BC"))
	theme.set_color("font_hover_color", "TabButton", CREAM_TEXT)
	theme.set_color("font_pressed_color", "TabButton", TEXT)
	theme.set_color("font_hover_pressed_color", "TabButton", TEXT)
	theme.set_color("font_focus_color", "TabButton", CREAM_TEXT)
	theme.set_color("font_disabled_color", "TabButton", Color("E8D5BC88"))

	# --- Иллюстрированные поверхности (StyleBoxTexture) ---
	var popup_box := _nine(t_popup, Vector4(68, 66, 68, 44), Vector4(32, 30, 32, 30))
	var card_tm := Vector4(22, 22, 22, 24)
	var card_cream := _nine(t_card_cream, card_tm, Vector4(18, 16, 18, 18))
	var card_gold := _nine(t_card_gold, card_tm, Vector4(18, 16, 18, 18))
	var card_sage := _nine(t_card_sage, card_tm, Vector4(18, 16, 18, 18))
	var card_muted := card_cream.duplicate() as StyleBoxTexture
	card_muted.modulate_color = Color(0.86, 0.81, 0.74, 0.92)
	var action_box := _nine(t_card_cream, card_tm, Vector4(20, 18, 20, 20))
	var slot_box := _nine(t_slot, card_tm, Vector4(12, 12, 12, 12))
	var slot_gold := slot_box.duplicate() as StyleBoxTexture
	slot_gold.modulate_color = Color(1.06, 0.98, 0.84)
	var slot_sage := slot_box.duplicate() as StyleBoxTexture
	slot_sage.modulate_color = Color(0.92, 1.04, 0.90)

	var sign_box := _nine(t_sign, Vector4(56, 24, 56, 24), Vector4(28, 12, 28, 14))
	var shelf_box := _nine(t_shelf, Vector4(54, 30, 54, 6), Vector4(16, 18, 16, 10))
	var pill_wood := _nine(t_pill, Vector4(32, 18, 32, 18), Vector4(16, 7, 16, 9))
	var wood_tabs := _nine(t_pill, Vector4(32, 18, 32, 18), Vector4(6, 5, 6, 6))
	var pass_track := _nine(t_slot, card_tm, Vector4(12, 12, 12, 14))
	var chip_box := _nine(t_card_cream, card_tm, Vector4(8, 6, 8, 8))
	var chip_sel := _nine(t_card_gold, card_tm, Vector4(8, 6, 8, 8))

	var pill_cream := _panel_box(CREAM_WARM, WOOD_LIGHT, 2, 14, Vector4(12, 4, 12, 5))
	var pill_sage := _panel_box(Color("EBF4E2"), SAGE, 2, 14, Vector4(12, 4, 12, 5))
	var pill_honey := _panel_box(Color("FFF0C9"), HONEY, 2, 14, Vector4(12, 4, 12, 5))
	# Компактный бейдж для 1–2 цифр (уровни цепочек), чтобы не сжимать 9-patch WoodPill.
	var pill_level := _panel_box(Color("6B4226"), OUTLINE_DEEP, 2, 14, Vector4(12, 3, 12, 4))

	# Новые воздушные карточки и поверхности для перевёрстанных экранов:
	# без тяжёлой двойной деревянной обводки и без сплющенных 9-patch углов.
	var soft_card := _panel_box(Color("FFFBF2"), Color("CFAF88"), 2, 20, Vector4(16, 14, 16, 14))
	_apply_shadow(soft_card, Color("3E241418"), 4, Vector2(0, 2))
	var soft_card_gold := _panel_box(Color("FFF7DF"), Color("DF9D2D"), 3, 20, Vector4(16, 14, 16, 14))
	_apply_shadow(soft_card_gold, Color("C9861A28"), 5, Vector2(0, 2))
	var soft_card_sage := _panel_box(Color("F1F8E9"), SAGE, 3, 20, Vector4(16, 14, 16, 14))
	_apply_shadow(soft_card_sage, Color("4D782A20"), 4, Vector2(0, 2))
	var soft_card_muted := _panel_box(Color("F0E5D4"), Color("CBB59B"), 2, 20, Vector4(16, 14, 16, 14))

	var light_well := _panel_box(Color("F3E6D1"), Color("DAC09D"), 2, 16, Vector4(8, 8, 8, 8))
	var light_well_gold := _panel_box(Color("FDEEC6"), Color("DF9D2D"), 2, 16, Vector4(8, 8, 8, 8))
	var light_well_sage := _panel_box(Color("E4F2D7"), Color("7EAA57"), 2, 16, Vector4(8, 8, 8, 8))

	var warm_badge := _panel_box(Color("5D351C"), OUTLINE_DEEP, 2, 20, Vector4(14, 6, 14, 7))
	_apply_shadow(warm_badge, Color("3E24142E"), 3, Vector2(0, 2))
	var cafe_float := _panel_box(Color("4D2B16E6"), Color("C28552"), 2, 24, Vector4(16, 8, 16, 9))
	_apply_shadow(cafe_float, Color("2B150A3D"), 6, Vector2(0, 3))
	var hero_frame := _panel_box(Color("5E371E"), OUTLINE, 3, 20, Vector4(4, 4, 4, 4))
	_apply_shadow(hero_frame, Color("3E241428"), 5, Vector2(0, 3))
	var action_sheet := _panel_box(Color("FFF9EE"), Color("6E4224"), 3, 24, Vector4(20, 16, 20, 18))
	_apply_shadow(action_sheet, Color("2B150A48"), 10, Vector2(0, 5))

	var chip_sage := _panel_box(Color("E8F3DC"), SAGE, 2, 14, Vector4(10, 3, 10, 4))
	var chip_honey := _panel_box(Color("FFF0C6"), HONEY, 2, 14, Vector4(10, 3, 10, 4))
	var chip_cream := _panel_box(Color("F3E7D3"), Color("C9AB86"), 2, 14, Vector4(10, 3, 10, 4))
	var chip_terra := _panel_box(Color("FCEAE2"), TERRACOTTA, 2, 14, Vector4(10, 3, 10, 4))

	# Более аккуратные чипы инвентаря в изо-кофейне.
	var inv_chip := _panel_box(Color("FFF9EE"), Color("B88B5D"), 2, 16, Vector4(6, 5, 6, 5))
	_apply_shadow(inv_chip, Color("3E241424"), 3, Vector2(0, 2))
	var inv_chip_sel := _panel_box(Color("FFF3CF"), HONEY, 3, 16, Vector4(6, 5, 6, 5))
	_apply_shadow(inv_chip_sel, Color("C9861A36"), 4, Vector2(0, 2))

	for spec: Array in [
		["PopupFrame", "PanelContainer", popup_box],
		["ActionFrame", "PanelContainer", action_box],
		["ActionSheet", "PanelContainer", action_sheet],
		# popup_frame.png уже содержит нарисованный кремовый лист, поэтому MenuPaper прозрачный.
		["MenuPaper", "PanelContainer", StyleBoxEmpty.new()],
		["Signboard", "PanelContainer", sign_box],
		["WoodTabs", "PanelContainer", wood_tabs],
		["CafeShelf", "PanelContainer", shelf_box],
		["CafeCard", "PanelContainer", card_cream],
		["CafeCardGold", "PanelContainer", card_gold],
		["CafeCardSage", "PanelContainer", card_sage],
		["CafeCardMuted", "PanelContainer", card_muted],
		["SoftCard", "PanelContainer", soft_card],
		["SoftCardGold", "PanelContainer", soft_card_gold],
		["SoftCardSage", "PanelContainer", soft_card_sage],
		["SoftCardMuted", "PanelContainer", soft_card_muted],
		["LightWell", "PanelContainer", light_well],
		["LightWellGold", "PanelContainer", light_well_gold],
		["LightWellSage", "PanelContainer", light_well_sage],
		["WarmBadge", "PanelContainer", warm_badge],
		["CafeFloatBar", "PanelContainer", cafe_float],
		["HeroFrame", "PanelContainer", hero_frame],
		["SageChip", "PanelContainer", chip_sage],
		["HoneyChip", "PanelContainer", chip_honey],
		["CreamChip", "PanelContainer", chip_cream],
		["TerraChip", "PanelContainer", chip_terra],
		["ItemSlot", "PanelContainer", slot_box],
		["PortraitSlot", "PanelContainer", slot_box],
		["PortraitSlotGold", "PanelContainer", slot_gold],
		["PortraitSlotSage", "PanelContainer", slot_sage],
		["WoodPill", "PanelContainer", pill_wood],
		["CreamPill", "PanelContainer", pill_cream],
		["SagePill", "PanelContainer", pill_sage],
		["HoneyPill", "PanelContainer", pill_honey],
		["LevelPill", "PanelContainer", pill_level],
		# Алиасы для совместимости:
		["ListCard", "PanelContainer", card_cream],
		["HeroCard", "PanelContainer", card_gold],
		["HighlightCard", "PanelContainer", card_gold],
		["PackCard", "PanelContainer", soft_card],
		["InfoPill", "PanelContainer", pill_cream],
		["PassTrack", "PanelContainer", pass_track],
		["CatBubble", "PanelContainer", card_cream],
		["CatCardNormal", "PanelContainer", soft_card],
		["CatCardRare", "PanelContainer", soft_card_gold],
		["CatCardActive", "PanelContainer", soft_card_sage],
		["CatCardRareActive", "PanelContainer", soft_card_sage],
		["BottomBar", "PanelContainer", card_cream],
		["CafeTopBar", "PanelContainer", sign_box],
		["CoinCounter", "PanelContainer", warm_badge],
		["RewardSurface", "Panel", card_cream],
		["Chip", "PanelContainer", inv_chip],
		["ChipSelected", "PanelContainer", inv_chip_sel],
	]:
		theme.set_type_variation(spec[0], spec[1])
		theme.set_stylebox("panel", spec[0], spec[2])

	# Выпадающий список (OptionButton → PopupMenu).
	theme.set_stylebox("panel", "PopupMenu", _nine(t_card_cream, card_tm, Vector4(12, 10, 12, 12)))
	theme.set_stylebox("hover", "PopupMenu", _nine(t_btn_honey, btn_tm, Vector4(10, 6, 10, 8)))
	theme.set_font_size("font_size", "PopupMenu", 22)
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", TEXT)
	theme.set_color("font_disabled_color", "PopupMenu", MUTED)
	theme.set_constant("v_separation", "PopupMenu", 10)

	# Тёплые тонкие полосы прокрутки.
	var sb_track := _panel_box(Color("7B482616"), Color(0, 0, 0, 0), 0, 4, Vector4(3, 3, 3, 3))
	var sb_grab := _panel_box(Color("9E633799"), Color(0, 0, 0, 0), 0, 4, Vector4(3, 3, 3, 3))
	var sb_grab_hi := _panel_box(Color("7B4826CC"), Color(0, 0, 0, 0), 0, 4, Vector4(3, 3, 3, 3))
	for sb_type: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", sb_type, sb_track)
		theme.set_stylebox("grabber", sb_type, sb_grab)
		theme.set_stylebox("grabber_highlight", sb_type, sb_grab_hi)
		theme.set_stylebox("grabber_pressed", sb_type, sb_grab_hi)

	# --- Вариации главного экрана (НЕ менять визуально) ---
	theme.set_type_variation("OrderSurface", "Button")
	var order_cloud := _flat(Color("FFFDF8"), OUTLINE, 3, 28)
	order_cloud.set_content_margin_all(10.0)
	_apply_shadow(order_cloud, SHADOW_WARM, 4, Vector2(0, 3))
	_states_explicit(theme, "OrderSurface", order_cloud, CREAM_CARD, Color("F3E6D0"))
	_button_text(theme, "OrderSurface", 20)

	theme.set_type_variation("OrderReadySurface", "Button")
	var order_ready := _flat(Color("F4FBE9"), SAGE, 3, 28)
	order_ready.set_content_margin_all(10.0)
	_apply_shadow(order_ready, SHADOW_WARM, 4, Vector2(0, 3))
	_states_explicit(theme, "OrderReadySurface", order_ready, Color("EBF7DB"), Color("DFEECB"))
	_button_text(theme, "OrderReadySurface", 20)

	theme.set_type_variation("ServeButton", "Button")
	var serve_box := _flat(SAGE, SAGE_BORDER, 2, 16)
	serve_box.content_margin_left = 14.0
	serve_box.content_margin_right = 14.0
	serve_box.content_margin_top = 4.0
	serve_box.content_margin_bottom = 6.0
	_states_explicit(theme, "ServeButton", serve_box, SAGE_HOVER, SAGE_PRESSED)
	_button_text(theme, "ServeButton", 20, Color.WHITE, SAGE_OUTLINE, 4)

	theme.set_type_variation("EnergyPlus", "PanelContainer")
	var eplus := _flat(SAGE, SAGE_BORDER, 2, 16)
	eplus.set_content_margin_all(0.0)
	theme.set_stylebox("panel", "EnergyPlus", eplus)

	theme.set_type_variation("WalletSurface", "Panel")
	var wallet_box := _flat(WOOD_MID, OUTLINE, 3, 20)
	wallet_box.set_content_margin_all(0.0)
	_apply_shadow(wallet_box, Color("3E241444"), 3, Vector2(0, 2))
	theme.set_stylebox("panel", "WalletSurface", wallet_box)

	theme.set_type_variation("MainDock", "PanelContainer")
	var dock_box := _panel_box(WOOD_HIGHLIGHT, OUTLINE, 3, 22, Vector4(16, 8, 16, 8))
	dock_box.corner_radius_bottom_left = 10
	dock_box.corner_radius_bottom_right = 10
	_apply_shadow(dock_box, Color("3E241444"), 4, Vector2(0, 3))
	theme.set_stylebox("panel", "MainDock", dock_box)

	theme.set_type_variation("OrderCard", "Panel")
	var order_box := _flat(Color("FFFDF8"), Color("5A341C"), 3, 24)
	order_box.set_content_margin_all(0.0)
	_apply_shadow(order_box, SHADOW_WARM, 4, Vector2(0, 3))
	theme.set_stylebox("panel", "OrderCard", order_box)

	theme.set_type_variation("Toast", "PanelContainer")
	var toast := _panel_box(Color(0.243, 0.141, 0.078, 0.95), WOOD_HIGHLIGHT, 2, 26, Vector4(22, 10, 26, 12))
	_apply_shadow(toast, Color("3E241440"), 8, Vector2(0, 3))
	theme.set_stylebox("panel", "Toast", toast)
	_label(theme, "ToastLabel", 24, CREAM_CARD)

	for kind in [["ToastError", TERRACOTTA], ["ToastSuccess", SAGE]]:
		theme.set_type_variation(kind[0], "PanelContainer")
		var tbox := toast.duplicate() as StyleBoxFlat
		tbox.border_color = kind[1]
		tbox.set_border_width_all(3)
		theme.set_stylebox("panel", kind[0], tbox)

	theme.set_type_variation("RerollBadge", "Button")
	var badge := _flat(SAGE, SAGE_BORDER, 2, 22)
	badge.content_margin_left = 10.0
	badge.content_margin_right = 12.0
	badge.content_margin_top = 2.0
	badge.content_margin_bottom = 4.0
	var badge_off := badge.duplicate() as StyleBoxFlat
	badge_off.bg_color = Color("C4B8A8")
	badge_off.border_color = Color("8C7B6B")
	_states_explicit(theme, "RerollBadge", badge, SAGE_HOVER, SAGE_PRESSED, badge_off)
	theme.set_stylebox("focus", "RerollBadge", StyleBoxEmpty.new())
	_button_text(theme, "RerollBadge", 20, Color.WHITE, SAGE_OUTLINE, 4)
	theme.set_constant("h_separation", "RerollBadge", 2)
	theme.set_constant("icon_max_width", "RerollBadge", 22)

	theme.set_type_variation("EventBar", "ProgressBar")
	var trough := _flat(Color("E8D5BE"), WOOD_LIGHT, 2, 14)
	theme.set_stylebox("background", "EventBar", trough)
	var fill := _flat(HONEY, WOOD_DARK, 2, 14)
	theme.set_stylebox("fill", "EventBar", fill)
	theme.set_font_size("font_size", "EventBar", 20)
	theme.set_color("font_color", "EventBar", TEXT)
	theme.set_color("font_outline_color", "EventBar", CREAM_CARD)
	theme.set_constant("outline_size", "EventBar", 4)

	# --- Типографика ---
	_label(theme, "TitleLabel", 32, TEXT)
	_label(theme, "HeaderLabel", 23, TEXT)
	_label(theme, "BodyLabel", 20, TEXT)
	_label(theme, "CaptionLabel", 18, MUTED)
	_label(theme, "HintLabel", 16, MUTED)

	_label(theme, "SignTitle", 29, CREAM_TEXT)
	theme.set_color("font_outline_color", "SignTitle", OUTLINE_DEEP)
	theme.set_constant("outline_size", "SignTitle", 5)

	_label(theme, "WoodLabel", 20, CREAM_TEXT)
	theme.set_color("font_outline_color", "WoodLabel", OUTLINE_DEEP)
	theme.set_constant("outline_size", "WoodLabel", 3)

	var err := ResourceSaver.save(theme, THEME_PATH)
	print("[ui_theme] тема: ", THEME_PATH, " err=", err)


func _tex(filename: String) -> Texture2D:
	var path := KIT + filename
	var t := load(path) as Texture2D
	assert(t != null, "Missing UI kit texture: " + path)
	return t


func _nine(tex: Texture2D, tm: Vector4, cm: Vector4) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = tm.x
	sb.texture_margin_top = tm.y
	sb.texture_margin_right = tm.z
	sb.texture_margin_bottom = tm.w
	sb.content_margin_left = cm.x
	sb.content_margin_top = cm.y
	sb.content_margin_right = cm.z
	sb.content_margin_bottom = cm.w
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


func _tex_button(theme: Theme, variation: String, font_size: int, tex: Texture2D,
		tm: Vector4, cm: Vector4, text_color: Color,
		outline_color := Color(0, 0, 0, 0), outline_size := 0) -> void:
	theme.set_type_variation(variation, "Button")
	_tex_states(theme, variation, _nine(tex, tm, cm))
	_button_text(theme, variation, font_size, text_color, outline_color, outline_size)
	theme.set_constant("icon_max_width", variation, 40)
	theme.set_constant("h_separation", variation, 8)


func _icon_button(theme: Theme, variation: String, tex: Texture2D) -> void:
	theme.set_type_variation(variation, "Button")
	var normal := _nine(tex, Vector4.ZERO, Vector4.ZERO)
	_tex_states(theme, variation, normal)
	_button_text(theme, variation, 20, CREAM_TEXT)


func _tex_states(theme: Theme, variation: String, normal: StyleBoxTexture,
		disabled_override: StyleBoxTexture = null) -> void:
	theme.set_stylebox("normal", variation, normal)
	var hover := normal.duplicate() as StyleBoxTexture
	hover.modulate_color = Color(1.07, 1.07, 1.05)
	theme.set_stylebox("hover", variation, hover)
	var pressed := normal.duplicate() as StyleBoxTexture
	pressed.modulate_color = Color(0.86, 0.82, 0.78)
	pressed.content_margin_top += 2.0
	pressed.content_margin_bottom = maxf(0.0, pressed.content_margin_bottom - 2.0)
	theme.set_stylebox("pressed", variation, pressed)
	theme.set_stylebox("hover_pressed", variation, pressed)
	if disabled_override != null:
		theme.set_stylebox("disabled", variation, disabled_override)
	else:
		var disabled := normal.duplicate() as StyleBoxTexture
		disabled.modulate_color = Color(0.84, 0.80, 0.75, 0.94)
		theme.set_stylebox("disabled", variation, disabled)
	theme.set_stylebox("focus", variation, StyleBoxEmpty.new())


func _states_explicit(theme: Theme, variation: String, box: StyleBoxFlat,
		hover_bg: Color, pressed_bg: Color, disabled_box: StyleBoxFlat = null) -> void:
	theme.set_stylebox("normal", variation, box)
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = hover_bg
	theme.set_stylebox("hover", variation, hover)
	var pressed := box.duplicate() as StyleBoxFlat
	pressed.bg_color = pressed_bg
	theme.set_stylebox("pressed", variation, pressed)
	theme.set_stylebox("hover_pressed", variation, pressed)
	if disabled_box != null:
		theme.set_stylebox("disabled", variation, disabled_box)
	else:
		var disabled := box.duplicate() as StyleBoxFlat
		disabled.bg_color = CREAM_DISABLED
		disabled.border_color = Color("B8A48C")
		theme.set_stylebox("disabled", variation, disabled)
	theme.set_stylebox("focus", variation, StyleBoxEmpty.new())


func _button_text(theme: Theme, variation: String, size: int, color := TEXT,
		outline_color := Color(0, 0, 0, 0), outline_size := 0) -> void:
	theme.set_font_size("font_size", variation, size)
	for state in ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color"]:
		theme.set_color(state, variation, color)
	theme.set_color("font_disabled_color", variation, Color(color, 0.78))
	if outline_size > 0:
		theme.set_color("font_outline_color", variation, outline_color)
		theme.set_constant("outline_size", variation, outline_size)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color",
			"icon_hover_pressed_color", "icon_focus_color"]:
		theme.set_color(state, variation, Color.WHITE)
	theme.set_color("icon_disabled_color", variation, Color(1, 1, 1, 0.72))


func _panel_box(bg: Color, border: Color, width: int, radius: int, margins: Vector4) -> StyleBoxFlat:
	var box := _flat(bg, border, width, radius)
	box.content_margin_left = margins.x
	box.content_margin_top = margins.y
	box.content_margin_right = margins.z
	box.content_margin_bottom = margins.w
	return box


func _flat(bg: Color, border: Color, width: int, radius := 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(6.0)
	return box


func _apply_shadow(box: StyleBoxFlat, color: Color, size: int, offset: Vector2) -> void:
	box.shadow_color = color
	box.shadow_size = size
	box.shadow_offset = offset


func _label(theme: Theme, variation: String, size: int, color: Color) -> void:
	theme.set_type_variation(variation, "Label")
	theme.set_font_size("font_size", variation, size)
	theme.set_color("font_color", variation, color)
