extends CanvasLayer

## Общая часть попапов-сцен (energy_popup.tscn, settings_popup.tscn, ...).
##
## Структура сцены (раскладка — только контейнеры, оформление — Theme
## res://resources/ui_theme.tres через Type Variations):
##   CanvasLayer (этот скрипт)
##   ├─ Dim (ColorRect, Full Rect)        ← затемнение, ловит тапы
##   └─ %Safe (MarginContainer, Full Rect) ← safe area + SCREEN_MARGIN
##      └─ CenterContainer
##         └─ %Panel (PanelContainer «PopupFrame»)
##            └─ VBoxContainer: заголовок, [%Scroll], кнопки
##
## ScrollContainer не умеет «высота по контенту, но не выше экрана» — это
## единственное, что считается кодом (`_relayout`): высота %Scroll.

signal closed

const SAFE := preload("res://scripts/ui/safe_area.gd")
const CAT_EARS_TEX := preload("res://assets/ui/theme/cat_ears_badge.png")
## Воздух от края экрана и от вставок чёлки/home-индикатора.
const SCREEN_MARGIN := 16.0

## Фиксированная высота панели (0 — по контенту). Всегда не выше экрана.
@export var panel_height := 0.0

@onready var _safe: MarginContainer = %Safe
@onready var _panel: Control = %Panel
@onready var _scroll: ScrollContainer = get_node_or_null("%Scroll") as ScrollContainer


func _ready() -> void:
	visible = false
	$Dim.color = Color("38251fc2")
	($Dim as Control).gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			close())
	if _panel != null and _panel.get_node_or_null("EarsOverlay") == null:
		# Ушки сидят на верхней кромке рамки _panel, не занимая места в VBoxContainer.
		var overlay := Control.new()
		overlay.name = "EarsOverlay"
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(overlay)
		var ears := TextureRect.new()
		ears.name = "CatEars"
		ears.texture = CAT_EARS_TEX
		ears.anchor_left = 0.5
		ears.anchor_right = 0.5
		ears.anchor_top = 0.0
		ears.anchor_bottom = 0.0
		ears.offset_left = -48.0
		ears.offset_right = 48.0
		ears.offset_top = -54.0
		ears.offset_bottom = 6.0
		ears.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ears.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ears.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(ears)
	if _scroll != null:
		_scroll.scroll_deadzone = 12
	get_viewport().size_changed.connect(_relayout)
	_relayout()


func open() -> void:
	visible = true
	_relayout.call_deferred()
	_relayout_after_layout()


## Второй проход: переносы строк в списке знают свою ширину только после
## раскладки — без него высота скролла считалась по «узкому» контенту.
func _relayout_after_layout() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree() and visible:
		_relayout()


func close() -> void:
	visible = false
	if _scroll != null:
		_scroll.scroll_vertical = _scroll.scroll_vertical
	closed.emit()


## Safe area и высота скролла. Зовётся на открытии и при смене размера окна.
func _relayout() -> void:
	SAFE.apply_margins(_safe, SCREEN_MARGIN)
	if _scroll == null or _scroll.get_child_count() == 0:
		return
	# BaseButton cancels a press on NOTIFICATION_SCROLL_BEGIN, but the gesture
	# must reach the ScrollContainer first, including buttons built on open.
	for button in _scroll.find_children("*", "BaseButton", true, false):
		(button as BaseButton).mouse_filter = Control.MOUSE_FILTER_PASS
	var ins := SAFE.insets()
	var avail := get_viewport().get_visible_rect().size.y - ins.y - ins.w - SCREEN_MARGIN * 2.0
	if panel_height > 0.0:
		avail = minf(avail, panel_height)
	_scroll.custom_minimum_size.y = 0.0
	var chrome := _panel.get_combined_minimum_size().y
	var cap := maxf(0.0, avail - chrome)
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = cap if panel_height > 0.0 else minf(content, cap)
