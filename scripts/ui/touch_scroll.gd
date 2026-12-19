extends Node

## Системный кинетический скролл для любого ScrollContainer — как UIScrollView
## (iOS) и RecyclerView (Android):
## - touch slop и захват жеста по оси (горизонтальная лента не крадёт
##   вертикальный свайп — например, вытягивание мебели из инвентаря);
## - палец на кнопке не мешает скроллу: при захвате нажатие кнопки отменяется
##   (аналог ACTION_CANCEL / touchesCancelled), ложного клика нет;
## - скорость по последним ~100 мс, инерция с экспоненциальным затуханием
##   (UIScrollView.DecelerationRate.normal);
## - резинка за краем и пружинный возврат; касание движущегося списка только
##   останавливает его и не нажимает кнопку.
##
## Подключение одно на всю сцену: game.gd добавляет этот узел (роль
## «установщика»), он сам вешает такой же узел внутренним ребёнком на каждый
## ScrollContainer — и существующий, и созданный позже. Роль определяется
## родителем: ScrollContainer — скроллер, иначе — установщик.

const ATTACHED_META := &"_touch_scroll"
## Метка синтетических событий отмены: их пропускаем мимо себя.
const CANCEL_META := &"_touch_scroll_cancel"
## Порог захвата жеста, px канваса (720 по ширине ≈ 2 px на dp): ~7 dp.
const TOUCH_SLOP := 14.0
## Затухание инерции за 1 мс (как UIScrollView.DecelerationRate.normal).
const DECELERATION := 0.998
## Пределы скорости броска, px/с.
const MIN_FLING := 120.0
const MAX_FLING := 14000.0
## Ниже этой скорости анимация останавливается, px/с.
const STOP_SPEED := 10.0
## Окно оценки скорости и пауза, после которой палец считается остановившимся.
const VELOCITY_WINDOW_US := 100000
const VELOCITY_STALE_US := 60000
## Резинка iOS: f(x) = (1 - 1 / (x·c/d + 1))·d.
const RUBBER_C := 0.55
## Пружина возврата (критическое демпфирование), рад/с: ~0.3 с до покоя.
const SPRING_OMEGA := 13.0
const SPRING_STEP := 1.0 / 240.0

enum State { IDLE, PENDING, ARMED, DRAGGING, ANIMATING }

var _scroll: ScrollContainer
var _state := State.IDLE
## Позиция с учётом выхода за край (0..max — обычный скролл).
var _pos := Vector2.ZERO
var _vel := Vector2.ZERO
## Оси текущего жеста (1 — участвует).
var _axes := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _origin := Vector2.ZERO
var _start_raw := Vector2.ZERO
## [usec, локальная позиция пальца].
var _samples: Array = []
var _overscroll := Vector2.ZERO
var _applied := Vector2.ZERO
var _last_set := Vector2.ZERO


func _enter_tree() -> void:
	_scroll = get_parent() as ScrollContainer


func _ready() -> void:
	set_process(false)
	if _scroll == null:
		set_process_input(false)
		for node in get_parent().find_children("*", "ScrollContainer", true, false):
			_attach(node)
		get_tree().node_added.connect(_on_node_added)
		return
	_scroll.gui_input.connect(_on_scroll_gui_input)
	_scroll.sort_children.connect(_on_sorted)
	for node in _scroll.find_children("*", "Control", true, false):
		watch(node)


# --- Установщик ---------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if not get_parent().is_ancestor_of(node):
		return
	if node is ScrollContainer:
		_attach(node)
	if node is Control:
		# Новые карточки в уже живом списке тоже должны «будить» скроллер.
		var up := node.get_parent()
		while up != null and up != get_parent():
			if up is ScrollContainer and up.has_meta(ATTACHED_META):
				var scroller = up.get_meta(ATTACHED_META)
				if is_instance_valid(scroller) and scroller.is_node_ready():
					scroller.watch(node)
			up = up.get_parent()


func _attach(scroll: ScrollContainer) -> void:
	if scroll.has_meta(ATTACHED_META):
		return
	var scroller: Node = get_script().new()
	scroller.name = "TouchScroll"
	scroll.set_meta(ATTACHED_META, scroller)
	# node_added приходит, пока родитель занят входом в дерево — добавляем позже.
	_add_deferred.call_deferred(scroll, scroller)


func _add_deferred(scroll: ScrollContainer, scroller: Node) -> void:
	if is_instance_valid(scroll):
		scroll.add_child(scroller, false, Node.INTERNAL_MODE_BACK)
	else:
		scroller.free()


# --- Скроллер: маршрутизация ввода ---------------------------------------------

## Нажатие дошло через GUI до этого контрола — значит, палец действительно на
## списке, а не на перекрывающем его попапе.
func watch(control: Control) -> void:
	if not control.gui_input.is_connected(_on_child_gui_input):
		control.gui_input.connect(_on_child_gui_input)


func _on_child_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if _state == State.PENDING and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_state = State.ARMED


func _on_scroll_gui_input(event: InputEvent) -> void:
	_on_child_gui_input(event)
	# Встроенный drag ScrollContainer выключаем: жест ведём сами.
	var mb := event as InputEventMouseButton
	if (mb != null and mb.button_index == MOUSE_BUTTON_LEFT) or event is InputEventMouseMotion \
			or event is InputEventScreenTouch or event is InputEventScreenDrag:
		_scroll.accept_event()


func _input(event: InputEvent) -> void:
	if event.has_meta(CANCEL_META):
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_on_press(mb.position)
		else:
			_on_release(mb.position)
		return
	var mm := event as InputEventMouseMotion
	if mm != null:
		_on_move(mm.position)
		return
	var st := event as InputEventScreenTouch
	if st != null and st.canceled and _state == State.DRAGGING:
		_settle()


func _notification(what: int) -> void:
	if _scroll == null:
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED]:
		if _state == State.DRAGGING:
			_settle()
		elif _state in [State.PENDING, State.ARMED]:
			_state = State.IDLE


func _on_press(pos: Vector2) -> void:
	if not _scroll.is_visible_in_tree():
		_finish()
		return
	var local := _local(pos)
	var inside := Rect2(Vector2.ZERO, _scroll.size).has_point(local)
	if _state == State.ANIMATING:
		if inside:
			# Касание движущегося списка только ловит его (как в iOS).
			_begin_drag(local)
			get_viewport().set_input_as_handled()
			return
		# Тап мимо (например, открыли попап) гасит инерцию, резинка докатится.
		_vel = Vector2.ZERO
	if _state != State.ANIMATING:
		_state = State.PENDING if inside else State.IDLE
	_press_pos = local


func _on_move(pos: Vector2) -> void:
	match _state:
		State.PENDING:
			# GUI не подтвердил нажатие (перекрыто) — жест не наш.
			_state = State.IDLE
		State.ARMED:
			var local := _local(pos)
			var d := local - _press_pos
			var axes := _scrollable_axes()
			var claim := false
			if axes == Vector2.ONE:
				claim = d.length() > TOUCH_SLOP
			elif axes.x > 0.0:
				claim = absf(d.x) > TOUCH_SLOP and absf(d.x) >= absf(d.y)
				if not claim and absf(d.y) > TOUCH_SLOP:
					_state = State.IDLE
			elif axes.y > 0.0:
				claim = absf(d.y) > TOUCH_SLOP and absf(d.y) >= absf(d.x)
				if not claim and absf(d.x) > TOUCH_SLOP:
					_state = State.IDLE
			else:
				_state = State.IDLE
			if claim:
				_cancel_gui_press()
				_begin_drag(local)
				_scroll.scroll_started.emit()
				get_viewport().set_input_as_handled()
		State.DRAGGING:
			var local := _local(pos)
			_track(local)
			var raw := _start_raw - (local - _origin) * _axes
			_pos = _rubberize(raw)
			_apply()
			get_viewport().set_input_as_handled()


func _on_release(pos: Vector2) -> void:
	match _state:
		State.DRAGGING:
			_track(_local(pos))
			get_viewport().set_input_as_handled()
			_vel = _release_velocity()
			_settle()
		State.PENDING, State.ARMED:
			_state = State.IDLE


func _begin_drag(local: Vector2) -> void:
	if _state != State.ANIMATING:
		_overscroll = Vector2.ZERO
		_pos = _scroll_value()
		_axes = _scrollable_axes()
	_state = State.DRAGGING
	set_process(false)
	_vel = Vector2.ZERO
	_origin = local
	_start_raw = _unrubberize(_pos)
	_samples.clear()
	_track(local)


## Отмена нажатия под пальцем: GUI получает уход пальца далеко за пределы и
## отпускание там — кнопка гасит подсветку и не срабатывает.
func _cancel_gui_press() -> void:
	var far := Vector2(-1.0e6, -1.0e6)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	for event: InputEventMouse in [motion, release]:
		event.position = far
		event.global_position = far
		event.device = InputEvent.DEVICE_ID_EMULATION
		event.set_meta(CANCEL_META, true)
		get_viewport().push_input.call_deferred(event, true)


# --- Физика -------------------------------------------------------------------

func _settle() -> void:
	_state = State.ANIMATING
	set_process(true)


func _process(delta: float) -> void:
	if not _scroll.is_visible_in_tree() or _changed_outside():
		_finish()
		return
	var hi := _max_scroll()
	var decay := pow(DECELERATION, delta * 1000.0)
	var busy := false
	for a in 2:
		if _axes[a] <= 0.0:
			continue
		var p: float = _pos[a]
		var v: float = _vel[a]
		var bound := clampf(p, 0.0, hi[a])
		if p != bound:
			# Пружина к краю; шагаем мелко, чтобы не раскачать на низком FPS.
			var t := delta
			while t > 0.0:
				var h := minf(t, SPRING_STEP)
				var x := p - bound
				v += (-SPRING_OMEGA * SPRING_OMEGA * x - 2.0 * SPRING_OMEGA * v) * h
				p += v * h
				t -= h
			if absf(p - bound) < 0.5 and absf(v) < STOP_SPEED * 4.0:
				p = bound
				v = 0.0
		else:
			p += v * delta
			v *= decay
			if absf(v) < STOP_SPEED:
				v = 0.0
		_pos[a] = p
		_vel[a] = v
		busy = busy or v != 0.0 or p != clampf(p, 0.0, hi[a])
	_apply()
	if not busy:
		_finish()


func _finish() -> void:
	var was_moving := _state in [State.DRAGGING, State.ANIMATING]
	_state = State.IDLE
	_vel = Vector2.ZERO
	set_process(false)
	if _overscroll != Vector2.ZERO:
		_overscroll = Vector2.ZERO
		_apply_overscroll()
	if was_moving:
		_scroll.scroll_ended.emit()


func _track(local: Vector2) -> void:
	var now := Time.get_ticks_usec()
	_samples.append([now, local])
	while _samples.size() > 2 and now - int(_samples[0][0]) > VELOCITY_WINDOW_US:
		_samples.pop_front()


func _release_velocity() -> Vector2:
	if _samples.size() < 2:
		return Vector2.ZERO
	var last: Array = _samples[-1]
	var first: Array = _samples[0]
	# Палец замер перед отпусканием — броска нет (в последней выборке тот же кадр).
	var prev: Array = _samples[-2]
	if int(last[0]) - int(prev[0]) > VELOCITY_STALE_US and (last[1] as Vector2).distance_to(prev[1]) < 1.0:
		return Vector2.ZERO
	var dt := float(int(last[0]) - int(first[0])) / 1.0e6
	if dt < 0.008:
		return Vector2.ZERO
	var v := -((last[1] as Vector2) - (first[1] as Vector2)) / dt * _axes
	if v.length() < MIN_FLING:
		return Vector2.ZERO
	v = v.limit_length(MAX_FLING)
	# За краем бросок гасится так же, как и движение пальца.
	var hi := _max_scroll()
	for a in 2:
		var over := maxf(-_pos[a], _pos[a] - hi[a])
		if over > 0.0:
			var d := maxf(1.0, _scroll.size[a])
			v[a] *= 1.0 / pow(_unrubber(over, d) * RUBBER_C / d + 1.0, 2.0)
	return v


# --- Позиция и резинка ----------------------------------------------------------

func _apply() -> void:
	var hi := _max_scroll()
	var clamped := _pos.clamp(Vector2.ZERO, hi)
	var h := _scroll.get_h_scroll_bar()
	var v := _scroll.get_v_scroll_bar()
	if _axes.x > 0.0:
		h.value = clamped.x
	if _axes.y > 0.0:
		v.value = clamped.y
	_last_set = Vector2(h.value, v.value)
	_overscroll = (_pos - clamped) * _axes
	_apply_overscroll()


## Выход за край — сдвиг контента поверх позиции, которую ставит сам контейнер.
func _apply_overscroll() -> void:
	var content := _content()
	if content == null:
		return
	var want := -_overscroll
	content.position += want - _applied
	_applied = want


func _on_sorted() -> void:
	_applied = Vector2.ZERO
	if _overscroll != Vector2.ZERO:
		_apply_overscroll()


## Кто-то другой сдвинул скролл (смена вкладки, сброс в 0) — уступаем.
func _changed_outside() -> bool:
	var now := _scroll_value()
	return (_axes.x > 0.0 and absf(now.x - _last_set.x) > 0.5) \
		or (_axes.y > 0.0 and absf(now.y - _last_set.y) > 0.5)


func _rubberize(raw: Vector2) -> Vector2:
	var hi := _max_scroll()
	var out := raw
	for a in 2:
		var d := maxf(1.0, _scroll.size[a])
		if raw[a] < 0.0:
			out[a] = -_rubber(-raw[a], d)
		elif raw[a] > hi[a]:
			out[a] = hi[a] + _rubber(raw[a] - hi[a], d)
	return out


func _unrubberize(pos: Vector2) -> Vector2:
	var hi := _max_scroll()
	var out := pos
	for a in 2:
		var d := maxf(1.0, _scroll.size[a])
		if pos[a] < 0.0:
			out[a] = -_unrubber(-pos[a], d)
		elif pos[a] > hi[a]:
			out[a] = hi[a] + _unrubber(pos[a] - hi[a], d)
	return out


static func _rubber(x: float, d: float) -> float:
	return (1.0 - 1.0 / (x * RUBBER_C / d + 1.0)) * d


static func _unrubber(y: float, d: float) -> float:
	var r := minf(y / d, 0.95)
	return d * (1.0 / (1.0 - r) - 1.0) / RUBBER_C


func _scroll_value() -> Vector2:
	return Vector2(_scroll.get_h_scroll_bar().value, _scroll.get_v_scroll_bar().value)


func _max_scroll() -> Vector2:
	var h := _scroll.get_h_scroll_bar()
	var v := _scroll.get_v_scroll_bar()
	return Vector2(maxf(0.0, h.max_value - h.page), maxf(0.0, v.max_value - v.page))


func _scrollable_axes() -> Vector2:
	var hi := _max_scroll()
	return Vector2(
		1.0 if _scroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and hi.x > 0.5 else 0.0,
		1.0 if _scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and hi.y > 0.5 else 0.0)


func _content() -> Control:
	for i in _scroll.get_child_count():
		var c := _scroll.get_child(i) as Control
		if c != null and not c.is_set_as_top_level():
			return c
	return null


func _local(pos: Vector2) -> Vector2:
	return _scroll.get_global_transform_with_canvas().affine_inverse() * pos
