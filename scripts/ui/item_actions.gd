extends CanvasLayer

## Меню действий по тапу на предмет (docs/GDD.md §18), scenes/ui/item_actions.tscn:
## затемнение + карточка «название, подсказка, Продать / Отмена, Цепочка».
## У пузыря вместо продажи — «Забрать за N гемов», второго ряда нет.
## Карточка — контейнеры + Theme (ActionFrame); единственное, что считает код, —
## куда её поставить: рядом с предметом, но целиком в safe area.

## Главная кнопка: продать (обычный предмет) или забрать (пузырь).
signal sell_pressed
signal chain_pressed
signal closed

const COIN_ICON := preload("res://assets/ui/theme/icon_coin_main.png")
const GEM_ICON := preload("res://assets/ui/theme/icon_gem_main.png")

const SAFE := preload("res://scripts/ui/safe_area.gd")
const SCREEN_MARGIN := 16.0

var _anchor := Rect2()
var _confirm_sell := false
var _is_bubble := false

@onready var _card: PanelContainer = %Card
@onready var _scroll: ScrollContainer = $Scrim/Card/Scroll
@onready var _rows: VBoxContainer = $Scrim/Card/Scroll/Rows


func _ready() -> void:
	visible = false
	get_viewport().size_changed.connect(_place)
	_rows.minimum_size_changed.connect(_place)
	(%Sell as BaseButton).pressed.connect(_on_sell_clicked)
	(%Cancel as BaseButton).pressed.connect(close)
	(%Chain as BaseButton).pressed.connect(func() -> void: chain_pressed.emit())
	(%Scrim as Control).gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			close())


## anchor — прямоугольник предмета на экране: карточка встаёт под ним
## (или над ним, если снизу не влезает).
func open(title: String, hint: String, price: int, anchor: Rect2) -> void:
	_is_bubble = false
	_confirm_sell = false
	var sell := %Sell as Button
	sell.theme_type_variation = &"CompactDanger"
	sell.text = tr("Продать за %d") % price
	sell.icon = COIN_ICON
	sell.disabled = false
	(%More as Control).visible = true
	_show(title, hint, anchor)


## Пузырь: «Забрать за N гемов»; кнопка выключена, если гемов не хватает.
func open_bubble(title: String, hint: String, gems: int, affordable: bool, anchor: Rect2) -> void:
	_is_bubble = true
	_confirm_sell = false
	var sell := %Sell as Button
	sell.theme_type_variation = &"CompactPrimary"
	sell.text = tr("Забрать за %d") % gems
	sell.icon = GEM_ICON
	sell.disabled = not affordable
	(%More as Control).visible = false
	_show(title, hint, anchor)


func _on_sell_clicked() -> void:
	if not _is_bubble and not _confirm_sell:
		_confirm_sell = true
		(%Sell as Button).text = tr("Подтвердить")
		return
	sell_pressed.emit()


func _show(title: String, hint: String, anchor: Rect2) -> void:
	(%Title as Label).text = title
	var hint_label := %Hint as Label
	hint_label.text = tr(hint) if not hint.is_empty() else ""
	hint_label.visible = not hint.is_empty()
	_anchor = anchor
	_scroll.scroll_vertical = 0
	visible = true
	_place()

func close() -> void:
	if not visible:
		return
	visible = false
	_scroll.scroll_vertical = 0
	closed.emit()


func _place() -> void:
	if not visible:
		return
	var view := get_viewport().get_visible_rect().size
	var ins := SAFE.insets()
	var min_pos := Vector2(ins.x, ins.y) + Vector2.ONE * SCREEN_MARGIN
	var end := view - Vector2(ins.z, ins.w) - Vector2.ONE * SCREEN_MARGIN
	var available := (end - min_pos).max(Vector2.ZERO)
	var frame := _card.get_theme_stylebox("panel").get_minimum_size()
	var card := Vector2(minf(540.0, available.x), minf(available.y, frame.y + _rows.get_combined_minimum_size().y))
	_card.size = card
	var max_pos := (end - card).max(min_pos)
	var pos := Vector2(_anchor.get_center().x - card.x * 0.5, _anchor.end.y + SCREEN_MARGIN)
	if pos.y > max_pos.y:
		pos.y = _anchor.position.y - SCREEN_MARGIN - card.y
	_card.position = pos.clamp(min_pos, max_pos)
