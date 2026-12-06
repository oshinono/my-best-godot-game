extends Control

## Плашка ресурса HUD (scenes/ui/resource_bar.tscn): фон с «+» в арте,
## иконка слева, число по центру. Иконку и «+» задаёт сцена-владелец.
##
## Число не прыгает, а «докручивается» до нового значения. Пока к плашке летят
## монеты (fx_layer.gd), её можно придержать — hold(): значение запомнится и
## начнёт докручиваться, когда монеты долетят.

signal plus_pressed

@export var icon: Texture2D:
	set(value):
		icon = value
		if is_node_ready():
			(%Icon as TextureRect).texture = value
## false — «+» не нажимается (у монет покупки нет).
@export var show_plus := true
## Если > 0, показываем «текущее/максимум» (для энергии).
@export var denominator := 0:
	set(maximum):
		denominator = maximum
		if is_node_ready():
			_refresh_label()

var value: int:
	set(v):
		value = v
		if not is_node_ready():
			return
		if not _initialized:
			# Первое значение (загрузка сейва) — сразу, без докрутки.
			_initialized = true
			_shown = v
			_refresh_label()
		elif Time.get_ticks_msec() >= _hold_until:
			_animate()

var _initialized := false
var _shown := 0
var _hold_until := 0
var _tween: Tween
var _punch: Tween


func _ready() -> void:
	(%Icon as TextureRect).texture = icon
	_shown = value
	_refresh_label()
	(%Value as Label).resized.connect(_refresh_label)
	var plus := %Plus as TextureButton
	plus.visible = show_plus
	var badge := get_node_or_null("%PlusBadge") as Control
	if badge != null:
		badge.visible = show_plus
	(%Value as Control).offset_right = -40.0 if show_plus else -10.0
	plus.pressed.connect(func() -> void: plus_pressed.emit())
	var icon_rect := %Icon as Control
	icon_rect.resized.connect(func() -> void: icon_rect.pivot_offset = icon_rect.size * 0.5)


## Придержать число на `seconds`: потом оно докрутится до последнего value.
func hold(seconds: float) -> void:
	_hold_until = maxi(_hold_until, Time.get_ticks_msec() + int(seconds * 1000.0))
	get_tree().create_timer(seconds).timeout.connect(_release_hold)


## Таймер придержки истёк. SceneTreeTimer копит delta кадров и может сработать
## на миллисекунды раньше _hold_until — тогда не пропускаем докрутку (число
## застряло бы на старом), а ждём остаток. Отпускаем всегда к последнему value.
func _release_hold() -> void:
	var left := _hold_until - Time.get_ticks_msec()
	if left > 0:
		get_tree().create_timer(left / 1000.0).timeout.connect(_release_hold)
		return
	_animate()


## «Пружина» иконки — на прилёт монеты.
func punch() -> void:
	var icon_rect := %Icon as Control
	if _punch != null and _punch.is_valid():
		_punch.kill()
	icon_rect.scale = Vector2.ONE * 1.25
	_punch = create_tween()
	_punch.tween_property(icon_rect, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Экранный центр иконки — цель для летящих монет.
func icon_center() -> Vector2:
	return (%Icon as Control).get_global_rect().get_center()


func _animate() -> void:
	if _shown == value:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var duration := clampf(absf(value - _shown) / 400.0, 0.25, 0.7)
	_tween = create_tween()
	_tween.tween_method(_set_shown, float(_shown), float(value), duration) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(func() -> void:
		_shown = value
		_refresh_label())


func _set_shown(v: float) -> void:
	_shown = roundi(v)
	_refresh_label()

func _refresh_label() -> void:
	var label := %Value as Label
	var text := "%d/%d" % [_shown, denominator] if denominator > 0 else format_number(_shown)
	var font := label.get_theme_font("font")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var font_size := clampi(floori(24.0 * label.size.x / maxf(1.0, width)), 15, 24)
	label.add_theme_font_size_override("font_size", font_size)
	label.accessibility_name = text
	(%Plus as TextureButton).tooltip_text = text
	label.text = text


## 1279 → «1 279» (узкий неразрывный пробел между тысячами).
static func format_number(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = " " + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out
