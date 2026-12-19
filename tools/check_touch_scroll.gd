extends SceneTree

## Проверка системного тач-скролла (scripts/ui/touch_scroll.gd):
## тап нажимает кнопку, свайп скроллит без ложного клика, бросок докатывается
## по инерции, резинка за краем возвращается, перпендикулярный свайп не
## захватывается, перекрытый список не реагирует.

const TOUCH_SCROLL := preload("res://scripts/ui/touch_scroll.gd")

var _host: Control
var _scroll: ScrollContainer
var _strip: ScrollContainer
var _cover: ColorRect
var _clicks := 0


func _initialize() -> void:
	_host = Control.new()
	_host.size = Vector2(720, 1280)
	root.add_child(_host)
	_scroll = ScrollContainer.new()
	_scroll.size = Vector2(400, 400)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_host.add_child(_scroll)
	var list := VBoxContainer.new()
	_scroll.add_child(list)
	for i in 30:
		var b := Button.new()
		b.text = "row %d" % i
		b.custom_minimum_size = Vector2(380, 60)
		b.pressed.connect(func() -> void: _clicks += 1)
		list.add_child(b)
	_strip = ScrollContainer.new()
	_strip.position = Vector2(0, 600)
	_strip.size = Vector2(400, 100)
	_strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_host.add_child(_strip)
	var row := HBoxContainer.new()
	_strip.add_child(row)
	for i in 20:
		var b := Button.new()
		b.custom_minimum_size = Vector2(90, 90)
		row.add_child(b)
	_host.add_child(TOUCH_SCROLL.new(), false, Node.INTERNAL_MODE_BACK)
	_run.call_deferred()


func _press(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(e, true)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _swipe(from: Vector2, to: Vector2, steps: int, step_sec: float, hold := 0.0) -> void:
	_press(from, true)
	await _frames(1)
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / steps))
		await _wait(step_sec)
	if hold > 0.0:
		await _wait(hold)
	_press(to, false)
	await _frames(1)


var _failed := false


func _check(ok: bool, what: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error("[touch_scroll] FAIL: " + what)


func _run() -> void:
	await _frames(3)
	var v := _scroll.get_v_scroll_bar()

	# Тап — обычный клик.
	_press(Vector2(100, 30), true)
	await _frames(1)
	_press(Vector2(100, 30), false)
	await _frames(2)
	_check(_clicks == 1, "tap should click (clicks=%d)" % _clicks)

	# Свайп с кнопки и остановка перед отпусканием: скролл без клика и без инерции.
	await _swipe(Vector2(100, 300), Vector2(100, 100), 10, 0.016, 0.1)
	await _wait(0.1)
	await _frames(2)
	var after_drag := v.value
	_check(_clicks == 1, "drag must not click (clicks=%d)" % _clicks)
	_check(after_drag > 150.0 and after_drag < 200.0, "drag should scroll ~186 (got %.1f)" % after_drag)

	# Быстрый бросок: после отпускания список докатывается.
	await _swipe(Vector2(100, 350), Vector2(100, 150), 4, 0.008)
	var at_release := v.value
	await _wait(0.3)
	_check(v.value > at_release + 50.0, "fling should continue (%.1f -> %.1f)" % [at_release, v.value])
	_check(_clicks == 1, "fling must not click")

	# Касание движущегося списка ловит его и не нажимает кнопку.
	await _swipe(Vector2(100, 350), Vector2(100, 150), 4, 0.008)
	_press(Vector2(100, 200), true)
	await _frames(1)
	var caught := v.value
	await _wait(0.1)
	_press(Vector2(100, 200), false)
	await _frames(2)
	_check(absf(v.value - caught) < 1.0, "touch should stop fling")
	_check(_clicks == 1, "catching touch must not click")

	# Резинка: тянем за верхний край, контент уезжает, затем возвращается.
	v.value = 0
	await _frames(2)
	var content := _scroll.get_child(0) as Control
	var rest_y := content.position.y
	_press(Vector2(100, 50), true)
	await _frames(1)
	for i in range(1, 9):
		_move(Vector2(100, 50 + i * 25))
		await _wait(0.016)
	await _frames(1)
	_check(content.position.y > rest_y + 40.0, "overscroll should offset content (%.1f)" % content.position.y)
	await _wait(0.1)
	_press(Vector2(100, 250), false)
	await _wait(0.6)
	await _frames(2)
	_check(absf(content.position.y - rest_y) < 1.0 and v.value == 0.0, "bounce back (%.1f)" % content.position.y)

	# Горизонтальная лента не забирает вертикальный свайп.
	var h := _strip.get_h_scroll_bar()
	await _swipe(Vector2(200, 650), Vector2(205, 560), 6, 0.016)
	_check(h.value == 0.0, "strip must ignore vertical swipe")
	await _swipe(Vector2(300, 650), Vector2(100, 655), 8, 0.016)
	await _wait(0.5)
	_check(h.value > 150.0, "strip should scroll horizontally (%.1f)" % h.value)

	# Перекрытый список не реагирует.
	_cover = ColorRect.new()
	_cover.size = Vector2(720, 1280)
	_host.add_child(_cover)
	await _frames(2)
	v.value = 0
	await _frames(2)
	await _swipe(Vector2(100, 300), Vector2(100, 100), 10, 0.016)
	await _wait(0.3)
	_check(v.value == 0.0, "covered scroll must not move (%.1f)" % v.value)

	if not _failed:
		print("[touch_scroll] OK")
	quit(1 if _failed else 0)
