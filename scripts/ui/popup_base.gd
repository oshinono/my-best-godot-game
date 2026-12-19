extends CanvasLayer

## Общая основа всех модальных экранов (meta_popup, currency_shop, decor_shop,
## energy_popup, settings_popup, chain_popup, developer_popup).
##
## Деревянная рама (%Panel, PopupFrame) декорируется через CafeChrome
## (швы досок, гвоздики, листочки плюща). Safe area и высота %Scroll
## пересчитываются в _relayout() строго внутри видимой области.

signal closed

const SAFE := preload("res://scripts/ui/safe_area.gd")
## Воздух от края экрана и от вставок чёлки/home-индикатора.
const SCREEN_MARGIN := 16.0
## Внутренний воздух внутри ScrollContainer, чтобы тени карточек и полоса прокрутки не резались.
const SCROLL_PAD_LEFT := 4
const SCROLL_PAD_TOP := 4
const SCROLL_PAD_RIGHT := 8
const SCROLL_PAD_BOTTOM := 6
const DIM_COLOR := Color(0.16, 0.09, 0.05, 0.74)

## Фиксированная высота панели (0 — по контенту). Всегда не выше экрана.
@export var panel_height := 0.0

@onready var _safe: MarginContainer = %Safe
@onready var _panel: Control = %Panel
@onready var _scroll: ScrollContainer = get_node_or_null("%Scroll") as ScrollContainer
var _base_panel_width := 0.0
var _fade_tween: Tween


func _ready() -> void:
	visible = false
	var dim := get_node_or_null("Dim") as ColorRect
	if dim != null:
		dim.color = DIM_COLOR
		dim.gui_input.connect(func(event: InputEvent) -> void:
			var mb := event as InputEventMouseButton
			if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				close())
	if _panel != null:
		_base_panel_width = _panel.custom_minimum_size.x
	if _scroll != null:
		_scroll.scroll_deadzone = 12
		_ensure_scroll_padding()
	get_viewport().size_changed.connect(_relayout)
	_relayout()


## Оборачивает контент ScrollContainer в MarginContainer, чтобы тени SoftCard
## не обрезались по краям скролла и скроллбар не наезжал на карточки.
func _ensure_scroll_padding() -> void:
	if _scroll == null or _scroll.get_child_count() != 1:
		return
	var child := _scroll.get_child(0) as Control
	if child == null or child is MarginContainer:
		return
	var orig_owner := child.owner
	var pad := MarginContainer.new()
	pad.name = "ScrollPad"
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_theme_constant_override("margin_left", SCROLL_PAD_LEFT)
	pad.add_theme_constant_override("margin_top", SCROLL_PAD_TOP)
	pad.add_theme_constant_override("margin_right", SCROLL_PAD_RIGHT)
	pad.add_theme_constant_override("margin_bottom", SCROLL_PAD_BOTTOM)
	_scroll.add_child(pad)
	child.reparent(pad, false)
	child.owner = orig_owner


## Пересчитать раскладку сразу и повторно после перестроения переносов текста.
func request_relayout() -> void:
	_relayout()
	if is_inside_tree() and visible:
		_relayout_after_layout()


func open() -> void:
	visible = true
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	var dim := get_node_or_null("Dim") as ColorRect
	if dim != null and DisplayServer.get_name() != "headless":
		dim.modulate.a = 0.0
		_safe.modulate.a = 0.0
		_fade_tween = create_tween().set_parallel(true)
		_fade_tween.tween_property(dim, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_fade_tween.tween_property(_safe, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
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
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	visible = false
	if _scroll != null:
		_scroll.scroll_vertical = _scroll.scroll_vertical
	closed.emit()


## Safe area, ширина панели и высота скролла. Зовётся на открытии и при смене размера окна.
func _relayout() -> void:
	SAFE.apply_margins(_safe, SCREEN_MARGIN)
	var ins := SAFE.insets()
	var viewport_size := get_viewport().get_visible_rect().size
	if _panel != null and _base_panel_width > 0.0:
		_panel.custom_minimum_size.x = minf(_base_panel_width, maxf(0.0, viewport_size.x - ins.x - ins.z - SCREEN_MARGIN * 2.0))
	if _scroll == null or _scroll.get_child_count() == 0:
		return
	for button in _scroll.find_children("*", "BaseButton", true, false):
		(button as BaseButton).mouse_filter = Control.MOUSE_FILTER_PASS
	var avail := viewport_size.y - ins.y - ins.w - SCREEN_MARGIN * 2.0
	if panel_height > 0.0:
		avail = minf(avail, panel_height)
	_scroll.custom_minimum_size.y = 0.0
	var chrome := _panel.get_combined_minimum_size().y
	var cap := maxf(0.0, avail - chrome)
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = cap if panel_height > 0.0 else minf(content, cap)
