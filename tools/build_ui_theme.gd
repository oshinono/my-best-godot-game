extends SceneTree

## Сборка единой темы интерфейса: res://resources/ui_theme.tres.
##
## Единственный источник арта — assets/ui/theme/ (готовые PNG проектного
## размера, 1x для StyleBoxTexture). Тема подключена в Project Settings → GUI →
## Theme → Custom: задаёт базовый цвет текста Label/Button и Type Variations.
##
## Запуск:
##   godot --headless --path . -s res://tools/build_ui_theme.gd -- theme

const THEME_PATH := "res://resources/ui_theme.tres"
const ART := "res://assets/ui/theme/"

const TEXT := Color("4A3A2E")
const MUTED := Color("8A7566")


func _init() -> void:
	if OS.get_cmdline_user_args().has("theme"):
		_build_theme()
	else:
		push_error("build_ui_theme: укажите шаг: -- theme")
	quit()


# --- Шаг 2: тема --------------------------------------------------------------

func _build_theme() -> void:
	var theme := Theme.new()

	# Базовый цвет текста: Label.new()/Button.new() без вариации не белые.
	theme.set_color("font_color", "Label", TEXT)
	_button_text(theme, "Button", 24)
	theme.clear_font_size("font_size", "Button")  # размер — по умолчанию движка

	# Плоские кнопки (чистая вёрстка StyleBoxFlat, без растягивания PNG).
	for spec: Array in [
		["PrimaryButton", "efc080", 24], ["SecondaryButton", "fff2dd", 24],
		["DangerButton", "f7d7ca", 24], ["BuyButton", "efc080", 22],
		["TabButton", "fff2dd", 24], ["SquareButton", "fff2dd", 22],
		["SmallButton", "fff2dd", 22], ["GeneratorButton", "e0ebd6", 22],
		["BadgeButton", "a06940", 22],
	]:
		var variation: String = spec[0]
		theme.set_type_variation(variation, "Button")
		_states(theme, variation, _surface(spec[1], Vector4(12, 6, 12, 8)))
		_button_text(theme, variation, spec[2])
		theme.set_constant("icon_max_width", variation, 52)
		theme.set_constant("h_separation", variation, 8)

	# Облачко заказа на главном экране (1-в-1 с design/references/main_hud.jpg).
	theme.set_type_variation("OrderSurface", "Button")
	var order_cloud := _flat(Color("fffdf8"), Color("6b4226"), 3)
	order_cloud.set_corner_radius_all(28)
	order_cloud.set_content_margin_all(10.0)
	order_cloud.shadow_color = Color("3b1e0c44")
	order_cloud.shadow_size = 4
	order_cloud.shadow_offset = Vector2(0, 3)
	_states(theme, "OrderSurface", order_cloud)
	_button_text(theme, "OrderSurface", 20)

	# Зелёная кнопка «Подать!» внутри готового облачка заказа.
	theme.set_type_variation("ServeButton", "Button")
	var serve_box := _flat(Color("65c452"), Color("3b7a2c"), 2)
	serve_box.set_corner_radius_all(16)
	serve_box.content_margin_left = 14.0
	serve_box.content_margin_right = 14.0
	serve_box.content_margin_top = 4.0
	serve_box.content_margin_bottom = 6.0
	_states(theme, "ServeButton", serve_box)
	_button_text(theme, "ServeButton", 20, Color("ffffff"))
	theme.set_color("font_outline_color", "ServeButton", Color("2c5e20"))
	theme.set_constant("outline_size", "ServeButton", 4)
	var tab_on := _surface("efc080", Vector4(12, 6, 12, 8))
	theme.set_stylebox("pressed", "TabButton", tab_on)
	theme.set_stylebox("hover_pressed", "TabButton", tab_on)

	for spec: Array in [
		["ActionFrame", "PanelContainer", Vector4(28, 24, 28, 24)],
		["PopupFrame", "PanelContainer", Vector4(36, 32, 36, 32)],
		["ListCard", "PanelContainer", Vector4(92, 16, 26, 16)],
		["BottomBar", "PanelContainer", Vector4(14, 8, 14, 8)],
		["CafeTopBar", "PanelContainer", Vector4(12, 8, 12, 8)],
		["CoinCounter", "PanelContainer", Vector4(12, 6, 12, 6)],
		["RewardSurface", "Panel", Vector4.ZERO],
	]:
		theme.set_type_variation(spec[0], spec[1])
		theme.set_stylebox("panel", spec[0], _surface("fff2dd", spec[2]))

	# Зелёная круглая кнопка «+» внутри пилюли энергии (как на design/references/main_hud.jpg).
	theme.set_type_variation("EnergyPlus", "PanelContainer")
	var eplus := _flat(Color("65c452"), Color("3b7a2c"), 2)
	eplus.set_corner_radius_all(16)
	eplus.set_content_margin_all(0.0)
	theme.set_stylebox("panel", "EnergyPlus", eplus)

	# Пилюли ресурсов в шапке (как на design/references/main_hud.jpg: тёплое дерево).
	theme.set_type_variation("WalletSurface", "Panel")
	var wallet_box := _flat(Color("a66e45"), Color("5a341c"), 3)
	wallet_box.set_corner_radius_all(20)
	wallet_box.set_content_margin_all(0.0)
	wallet_box.shadow_color = Color("3b1e0c55")
	wallet_box.shadow_size = 3
	wallet_box.shadow_offset = Vector2(0, 2)
	theme.set_stylebox("panel", "WalletSurface", wallet_box)

	# Нижний деревянный док-бар на главном экране (4 иконки навигации).
	theme.set_type_variation("MainDock", "PanelContainer")
	var dock_box := _flat(Color("d9a77a"), Color("5a341c"), 3)
	dock_box.set_corner_radius_all(22)
	dock_box.corner_radius_bottom_left = 10
	dock_box.corner_radius_bottom_right = 10
	dock_box.content_margin_left = 16.0
	dock_box.content_margin_top = 8.0
	dock_box.content_margin_right = 16.0
	dock_box.content_margin_bottom = 8.0
	dock_box.shadow_color = Color("3b1e0c55")
	dock_box.shadow_size = 4
	dock_box.shadow_offset = Vector2(0, 3)
	theme.set_stylebox("panel", "MainDock", dock_box)

	# Облачко заказа на главном экране.
	theme.set_type_variation("OrderCard", "Panel")
	var order_box := _flat(Color("fffdf8"), Color("6b4226"), 3)
	order_box.set_corner_radius_all(24)
	order_box.set_content_margin_all(0.0)
	order_box.shadow_color = Color("3b1e0c44")
	order_box.shadow_size = 4
	order_box.shadow_offset = Vector2(0, 3)
	theme.set_stylebox("panel", "OrderCard", order_box)

	# Тост (заказ выполнен, продажа…): тёмная плашка, светлый текст.
	theme.set_type_variation("Toast", "PanelContainer")
	var toast := _flat(Color(0.29, 0.227, 0.18, 0.94), Color("C98A5E"), 2)
	toast.set_corner_radius_all(26)
	toast.content_margin_left = 22.0
	toast.content_margin_right = 26.0
	toast.content_margin_top = 10.0
	toast.content_margin_bottom = 12.0
	toast.shadow_color = Color(0, 0, 0, 0.25)
	toast.shadow_size = 8
	toast.shadow_offset = Vector2(0, 3)
	theme.set_stylebox("panel", "Toast", toast)
	_label(theme, "ToastLabel", 24, Color("FFF4E6"))

	# Тосты по смыслу: ошибка (красная кромка) и успех (зелёная кромка).
	for kind in [["ToastError", Color("E0604A")], ["ToastSuccess", Color("7CC35A")]]:
		theme.set_type_variation(kind[0], "PanelContainer")
		var box := toast.duplicate() as StyleBoxFlat
		box.border_color = kind[1]
		box.set_border_width_all(3)
		theme.set_stylebox("panel", kind[0], box)

	# Значок смены заказа на углу карточки: зелёная пилюля, гем + цена.
	theme.set_type_variation("RerollBadge", "Button")
	var badge := _flat(Color("7CC35A"), Color("3F6B2A"), 2)
	badge.set_corner_radius_all(22)
	badge.content_margin_left = 10.0
	badge.content_margin_right = 12.0
	badge.content_margin_top = 2.0
	badge.content_margin_bottom = 4.0
	theme.set_stylebox("normal", "RerollBadge", badge)
	var badge_hover := badge.duplicate() as StyleBoxFlat
	badge_hover.bg_color = Color("8BD067")
	theme.set_stylebox("hover", "RerollBadge", badge_hover)
	var badge_pressed := badge.duplicate() as StyleBoxFlat
	badge_pressed.bg_color = Color("5E9E42")
	theme.set_stylebox("pressed", "RerollBadge", badge_pressed)
	theme.set_stylebox("hover_pressed", "RerollBadge", badge_pressed)
	var badge_off := badge.duplicate() as StyleBoxFlat
	badge_off.bg_color = Color("B9B2A6")
	badge_off.border_color = Color("8A8276")
	theme.set_stylebox("disabled", "RerollBadge", badge_off)
	theme.set_stylebox("focus", "RerollBadge", StyleBoxEmpty.new())
	_button_text(theme, "RerollBadge", 20, Color.WHITE)
	theme.set_color("font_outline_color", "RerollBadge", Color("3F6B2A"))
	theme.set_constant("outline_size", "RerollBadge", 4)
	theme.set_constant("h_separation", "RerollBadge", 2)
	theme.set_constant("icon_max_width", "RerollBadge", 22)

	# Полоса прогресса (XP под значком уровня): кремовый жёлоб, тёплая заливка.
	theme.set_type_variation("EventBar", "ProgressBar")
	var trough := _flat(Color("E8D5BE"), Color("C9A27E"), 2)
	trough.set_corner_radius_all(14)
	theme.set_stylebox("background", "EventBar", trough)
	var fill := _flat(Color("F2A93B"), Color("C47A1E"), 2)
	fill.set_corner_radius_all(14)
	theme.set_stylebox("fill", "EventBar", fill)
	theme.set_font_size("font_size", "EventBar", 20)
	theme.set_color("font_color", "EventBar", TEXT)
	theme.set_color("font_outline_color", "EventBar", Color("FFF4E6"))
	theme.set_constant("outline_size", "EventBar", 4)

	# Чип инвентаря кофейни: обычный и выбранный.
	theme.set_type_variation("Chip", "PanelContainer")
	theme.set_stylebox("panel", "Chip", _flat(Color("FFFFFF"), Color("D8C4AE"), 1))
	theme.set_type_variation("ChipSelected", "PanelContainer")
	theme.set_stylebox("panel", "ChipSelected", _flat(Color("FFF3D6"), Color("E0A63C"), 3))

	# Выпадающий список (OptionButton → PopupMenu) в стиле остальных попапов.
	theme.set_stylebox("panel", "PopupMenu", _surface("fff2dd", Vector4(12, 10, 12, 10)))
	theme.set_stylebox("hover", "PopupMenu", _surface("efc080", Vector4(10, 6, 10, 6)))
	theme.set_font_size("font_size", "PopupMenu", 24)
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", TEXT)
	theme.set_color("font_disabled_color", "PopupMenu", MUTED)
	theme.set_constant("v_separation", "PopupMenu", 12)

	# Текст.
	_label(theme, "TitleLabel", 34, TEXT)
	_label(theme, "HeaderLabel", 26, TEXT)
	_label(theme, "BodyLabel", 22, TEXT)
	_label(theme, "CaptionLabel", 20, MUTED)
	_label(theme, "HintLabel", 18, MUTED)

	var err := ResourceSaver.save(theme, THEME_PATH)
	print("[ui_theme] тема: ", THEME_PATH, " err=", err)


func _states(theme: Theme, variation: String, box: StyleBoxFlat) -> void:
	theme.set_stylebox("normal", variation, box)
	for state in ["hover", "pressed", "hover_pressed", "disabled"]:
		var style := box.duplicate() as StyleBoxFlat
		style.bg_color = box.bg_color.lightened(0.20) if state == "hover" else box.bg_color.darkened(0.10)
		if state == "disabled":
			style.bg_color = Color("e7dbcb")
		theme.set_stylebox(state, variation, style)
	var focus := box.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = Color("80522e")
	theme.set_stylebox("focus", variation, focus)

## StyleBoxTexture из assets/ui/theme/: m — кромки 9-slice L,T,R,B, c — поля контента.
func _tex(art: String, m: Vector4, c: Vector4, tint := Color.WHITE, region := Rect2()) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = load(ART + art + ".png") as Texture2D
	if region.size != Vector2.ZERO:
		box.region_rect = region
	box.texture_margin_left = m.x
	box.texture_margin_top = m.y
	box.texture_margin_right = m.z
	box.texture_margin_bottom = m.w
	box.content_margin_left = c.x
	box.content_margin_top = c.y
	box.content_margin_right = c.z
	box.content_margin_bottom = c.w
	box.modulate_color = tint
	return box


func _button_text(theme: Theme, variation: String, size: int, color := TEXT) -> void:
	theme.set_font_size("font_size", variation, size)
	for state in ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color"]:
		theme.set_color(state, variation, color)
	theme.set_color("font_disabled_color", variation, Color(color, 0.55))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color",
			"icon_hover_pressed_color", "icon_focus_color"]:
		theme.set_color(state, variation, Color.WHITE)
	theme.set_color("icon_disabled_color", variation, Color(1, 1, 1, 0.5))


func _surface(color: String, margins: Vector4) -> StyleBoxFlat:
	var box := _flat(Color(color), Color("bd9777"), 2)
	box.set_corner_radius_all(18)
	box.content_margin_left = margins.x
	box.content_margin_top = margins.y
	box.content_margin_right = margins.z
	box.content_margin_bottom = margins.w
	return box

func _flat(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(6.0)
	return box


func _label(theme: Theme, variation: String, size: int, color: Color) -> void:
	theme.set_type_variation(variation, "Label")
	theme.set_font_size("font_size", variation, size)
	theme.set_color("font_color", variation, color)
