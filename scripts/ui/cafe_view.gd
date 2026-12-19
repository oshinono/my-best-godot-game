extends CanvasLayer

## Изометрическая кофейня (GDD §8): панорама, зум, инвентарь, расстановка.
##
## Экран собирается кодом, как и остальные попапы проекта. Мир — обычный
## Node2D-слой, к которому применяются `position` (пан) и `scale` (зум).
## Экранные координаты: `screen = world * zoom + pan`.
##
## Управление:
##   один палец по полу/пустому месту — панорама;
##   один палец по предмету — перенос (снап к тайлам, у края экрана план
##     едет сам; над панелью инвентаря — убрать предмет в инвентарь);
##   два пальца — панорама + пинч-зум;
##   колесо мыши (десктоп) — зум вокруг курсора;
##   тап по предмету — выбор (кнопка «В инвентарь»);
##   перетаскивание из нижней панели (или тап по чипу, потом по полу) —
##     поставить предмет. Расстановка свободная: куда угодно, где есть место.
##
## Сцена ничего не сохраняет: она только просит `game.gd`, а тот зовёт `Meta`
## и логирует аналитику. Ответ приходит обратно сигналами `Meta`.

signal closed
signal decor_place_requested(decor_id: String, tile: Vector2i)
signal decor_remove_requested(decor_id: String)
## Кнопка магазина в кофейне открывает магазин мебели (покупка за монеты, game.gd).
signal shop_requested

const DATA := preload("res://scripts/data/meta.gd")
const ISO := preload("res://scripts/data/iso.gd")
const SAFE := preload("res://scripts/ui/safe_area.gd")
## Статичный мир (пол, стены, места) рисуется холстами, а не сотнями узлов.
const ISO_CANVAS := preload("res://scripts/ui/iso_canvas.gd")
## Интерфейс поверх мира (кнопки, подсказки, панель инвентаря) — сцена на
## контейнерах; каталог мебели — отдельный попап.
const CAFE_UI := preload("res://scenes/ui/cafe_ui.tscn")
## Отступ интерфейса от краёв экрана (поверх вставок safe area).
const SCREEN_MARGIN := 16.0
## Чип инвентаря и зазор между чипами; видно два ряда. В чипе — картинка
## предмета высотой CHIP_ICON_H и подпись под ней.
const CHIP_SIZE := Vector2(104, 92)
const CHIP_ICON_H := 52.0
const TAP_SLOP := 16.0
## Предел отдаления — доля от «весь план в экране» (_fit_zoom): чуть дальше
## полного вида отъехать можно, но план не превращается в точку.
const ZOOM_MIN_OF_FIT := 0.9
const ZOOM_MAX := 2.6
const ZOOM_STEP := 1.12
## Предмет из панели при перетаскивании висит над пальцем на столько пикселей.
const DRAG_LIFT := 70.0
## Палец с предметом ближе EDGE_PAN_ZONE к краю видимой области — план едет.
const EDGE_PAN_ZONE := 56.0
const EDGE_PAN_SPEED := 560.0
## Тап по полу с выбранным предметом: если ровно сюда не влезает — пробуем
## соседние тайлы в этом порядке.
const NEAR_SHIFTS: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1),
]

## Задние стены высокие — на них вешаем окна и занавески.
const WALL_H := 74.0
## Передние стены низкие: не закрывают мебель.
const WALL_FRONT_H := 20.0

const COL_GROUND := Color("D6C2A6")
const COL_FLOOR_BORDER := Color("B9A48C")
const COL_WALL := Color("8E6C4C")
const COL_WALL_TOP := Color("B58C63")
const COL_WALL_FRONT := Color("A07E5A")
const COL_SKIRT := Color("6E5138")
const COL_WINDOW := Color("C9DEEA")
const COL_WINDOW_FRAME := Color("6E5138")
const COL_CURTAIN := Color("C98A74")
const COL_CURTAIN_DARK := Color("A96B5C")
## Подсветка области на полу: куда встанет предмет / выбранный предмет.
const COL_AREA_OK := Color(0.32, 0.78, 0.42, 0.40)
const COL_AREA_OK_LINE := Color(0.22, 0.60, 0.30, 0.95)
const COL_AREA_BAD := Color(0.88, 0.30, 0.25, 0.32)
const COL_AREA_BAD_LINE := Color(0.75, 0.22, 0.18, 0.95)
const COL_AREA_SELECT := Color(1.0, 0.80, 0.30, 0.30)
const COL_AREA_SELECT_LINE := Color(0.90, 0.62, 0.12, 1.0)
const COL_GHOST_OK := Color(1, 1, 1, 0.85)
const COL_GHOST_BAD := Color(1.0, 0.6, 0.55, 0.7)
const COL_SELECTED_TINT := Color(1.12, 1.08, 0.96)
## Поля внутри занимаемых клеток, независимо от разрешения исходного PNG.
const DECOR_FILL := 0.63
# Наклон длинной кромки в исходном арте (S/W/N/E).
const DECOR_EDGE := {
	"sofa": [-0.10, -0.88, -0.14, 0.74],
	"counter": [-0.12, -0.42, 0.12, -0.38],
	"fireplace": [0.0, -0.49, 0.02, 0.56],
	"display_case": [0.0, -0.45, 0.0, 0.48],
	"prep_table": [-0.04, -0.18, -0.11, 0.48],
	"bench": [0.0, -0.78, 0.0, 0.56],
	"flower_bed": [0.14],
}
var _decor_bounds: Dictionary[Texture2D, Rect2] = {}
var _outline_material: ShaderMaterial
var _cached_plan_bounds := Rect2()

## У предметов z_index = 100 + мировая Y (до ~1124): интерфейс (cafe_ui.tscn)
## стоит на z 3000, каталог — на своём CanvasLayer выше кофейни.

var _world: Node2D
var _floor_layer: ISO_CANVAS
var _mark_layer: ISO_CANVAS
## Масштаб «весь план в экране»: от него считается предел отдаления.
var _fit_zoom := 1.0
## Последняя нарисованная подсветка (см. _refresh_marks).
var _marks_state := {}
var _item_layer: Node2D
var _bg: ColorRect

var _ui: Control
var _top: Control
var _bar: Control
var _bar_safe: MarginContainer
var _inventory_scroll: ScrollContainer
var _chips_row: HBoxContainer
var _chips: Array[Dictionary] = []
var _chip_nodes: Array[Control] = []
## Ромбы-заглушки для чипов предметов без арта: decor_id → текстура.
var _placeholder_icons := {}

var _back_button: BaseButton
var _buy_button: BaseButton
var _action_row: Control
var _remove_button: BaseButton
var _map_hint: Label
var _coins_label: Label

## Попапы поверх кофейни (задаёт game.gd): пока любой открыт, мир не
## реагирует на касания.
var overlays: Array = []

var _zoom := 1.0
var _pan := Vector2.ZERO
var _needs_fit := true

var _touches: Dictionary = {}
var _mode := ""
var _press_pos := Vector2.ZERO
var _pan_start := Vector2.ZERO
var _moved := false
var _mouse_down := false
var _pinch_dist := 0.0
var _pinch_zoom := 1.0
var _pinch_focus := Vector2.ZERO

var _drag_decor := ""
## Тащим уже стоящий предмет (а не из панели).
var _drag_moving := false
var _drag_pos := Vector2.ZERO
## Куда встанет предмет: левый верхний тайл, можно ли, почему нельзя.
var _drag_tile := Vector2i.ZERO
var _drag_ok := false
var _drag_reason := ""
var _drag_over_world := false
var _drag_to_inventory := false
## Смещение центра предмета от пальца (в мире) — держим за точку захвата.
var _grab_offset := Vector2.ZERO
var _ghost: Node2D

## Предмет, выбранный тапом в панели: тап по «+» ставит его.
var _pick_decor := ""

var _selected_decor := ""
var _rebuild_queued := false
## Узлы поставленных предметов: decor_id → {node}.
var _item_nodes := {}
var _cat_walkers: Array[Dictionary] = []
var _cat_walk_timer := 0.0
var _cat_decision_cursor := 0
var _cat_bubble: PanelContainer
var _cat_bubble_label: Label
var _cat_bubble_owner := ""
var _cat_bubble_time := 0.0
var _cat_bubble_tween: Tween
var _active_dialogue: Dictionary = {}
var _recent_dialogue_topics: Array[String] = []
var _dialogue_cooldown := 0.0
var _tapped_cat := ""
var _vibe_button: Button
var _vibe_cooldown := 0.0
var _fx_particles: Array[Dictionary] = []
const CAT_ART := preload("res://scripts/data/art.gd")
const CAFE_DATA := preload("res://scripts/data/meta.gd")
const JEV_DIALOGUE := preload("res://scripts/data/jev_dialogue.gd")
const CAT_BASE_SCALE := Vector2(0.35, 0.35)


func _ready() -> void:
	layer = 4
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

	_build_background()
	_build_world()
	_build_ui()
	visibility_changed.connect(func() -> void:
		set_process(visible)
		if not visible:
			_cancel_gesture())

	Meta.placement_changed.connect(_on_placement_changed)
	Meta.decor_changed.connect(_on_decor_changed)
	Wallet.coins_changed.connect(_on_coins_changed)

	get_viewport().size_changed.connect(_layout)
	_layout()


# --- Публичное API ---------------------------------------------------------

func open() -> void:
	if _needs_fit:
		_fit_view()
		_needs_fit = false
	else:
		_clamp_view()
	_deselect()
	_pick_decor = ""
	_on_coins_changed(Wallet.coins())
	_rebuild_items()
	_rebuild_cats()
	_rebuild_bar()
	_refresh_marks()
	visible = true
	_request_vibe_update(true)
	_cat_walk_timer = maxf(0.0, float(Config.get_value("jev_decision_interval_sec")) - 0.8)


func close() -> void:
	_deselect()
	_pick_decor = ""
	visible = false
	closed.emit()


# --- Сборка ---------------------------------------------------------------

const CAFE_STREET_BG := preload("res://assets/backgrounds/cafe_street_bg.png")

func _build_background() -> void:
	_bg = ColorRect.new()
	_bg.name = "Background"
	_bg.color = Color("D8C5A8")
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Фон обязан уйти под пол: слои мира живут в отрицательном z.
	# Без этого непрозрачный ColorRect на z=0 перекрывает пол и слоты.
	_bg.z_index = -2000
	add_child(_bg)


func _build_world() -> void:
	_world = Node2D.new()
	_world.name = "World"
	# Мир зумится (0.9×fit … 2.6): спрайты декора — с мипмапами, иначе рябят
	# при отдалении. Работает для текстур, импортированных с мипмапами.
	_world.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_world)

	# Улица в мировых координатах: ромб двора совмещён с комнатой 12×10 и
	# двигается/зумится вместе с камерой.
	var street := Sprite2D.new()
	street.name = "StreetBg"
	street.texture = CAFE_STREET_BG
	street.z_index = -1500
	var bg_scale := 2.25
	street.scale = Vector2(bg_scale, bg_scale)
	street.position = ISO.tile_to_screen(6.0, 5.0) + Vector2(12.0, 20.0) * bg_scale
	_world.add_child(street)

	# Пол, стены, окна, подписи комнат — статичны: один холст, рисуется один раз.
	_floor_layer = ISO_CANVAS.new()
	_floor_layer.name = "Floor"
	_floor_layer.z_index = -1000
	_world.add_child(_floor_layer)

	# Подсветка области под предметом: один холст, перерисовывается при смене.
	_mark_layer = ISO_CANVAS.new()
	_mark_layer.name = "Marks"
	_mark_layer.z_index = -50
	_world.add_child(_mark_layer)

	_item_layer = Node2D.new()
	_item_layer.name = "Items"
	_world.add_child(_item_layer)

	_build_floor()


func _build_floor() -> void:
	var canvas := _floor_layer
	_build_ground()

	for room in DATA.ROOMS:
		var center: Vector2 = ISO.tile_center(room["tx"], room["ty"], room["w"], room["h"])
		var polygon: PackedVector2Array = ISO.diamond(
			room["tx"], room["ty"], room["w"], room["h"]
		)
		canvas.poly(polygon, Color(room["floor"]), center)
		# Контур комнаты — читается как стена пола и отделяет зал от улицы.
		canvas.line(polygon, COL_FLOOR_BORDER, 4.0, center, true)

	_build_grid()
	_draw_zone(canvas, DATA.AISLE, Color("b6a48cad"))
	_draw_zone(canvas, DATA.REGISTER_ZONE, Color("d8ac6fb0"))
	canvas.text(tr("Вход"), ISO.tile_center(DATA.ENTRANCE.x, DATA.ENTRANCE.y, 1, 1), 30, Color("3E2414"))
	canvas.text(tr("Касса"), ISO.tile_center(6, 3, 1, 1), 30, Color("3E2414"))
	_build_walls()

func _draw_zone(canvas: ISO_CANVAS, area: Rect2i, color: Color) -> void:
	var center := ISO.tile_center(area.position.x, area.position.y, area.size.x, area.size.y)
	canvas.poly(ISO.diamond(0, 0, area.size.x, area.size.y), color, center)


## Тайловая сетка поверх пола: помогает глазами понять масштаб места.
func _build_grid() -> void:
	var canvas := _floor_layer
	var min_t := Vector2i(9999, 9999)
	var max_t := Vector2i(-9999, -9999)
	for room in DATA.ROOMS:
		min_t.x = mini(min_t.x, int(room["tx"]))
		min_t.y = mini(min_t.y, int(room["ty"]))
		max_t.x = maxi(max_t.x, int(room["tx"]) + int(room["w"]))
		max_t.y = maxi(max_t.y, int(room["ty"]) + int(room["h"]))

	var grid_color := Color(0, 0, 0, 0.07)
	for tx in range(min_t.x, max_t.x + 1):
		canvas.line(PackedVector2Array([
			ISO.tile_to_screen(float(tx), float(min_t.y)),
			ISO.tile_to_screen(float(tx), float(max_t.y)),
		]), grid_color, 1.5)
	for ty in range(min_t.y, max_t.y + 1):
		canvas.line(PackedVector2Array([
			ISO.tile_to_screen(float(min_t.x), float(ty)),
			ISO.tile_to_screen(float(max_t.x), float(ty)),
		]), grid_color, 1.5)


## Общая плита под всем планом — читается как пол зала.
func _build_ground() -> void:
	var canvas := _floor_layer
	var min_tx := INF
	var min_ty := INF
	var max_tx := -INF
	var max_ty := -INF
	for room in DATA.ROOMS:
		min_tx = minf(min_tx, float(room["tx"]))
		min_ty = minf(min_ty, float(room["ty"]))
		max_tx = maxf(max_tx, float(room["tx"]) + float(room["w"]))
		max_ty = maxf(max_ty, float(room["ty"]) + float(room["h"]))

	var pad := 0.25
	var w := (max_tx - min_tx) + pad * 2.0
	var h := (max_ty - min_ty) + pad * 2.0
	var plate := ISO.diamond(min_tx - pad, min_ty - pad, w, h)
	var center: Vector2 = ISO.tile_center(min_tx - pad, min_ty - pad, w, h)
	# Мягкая тень под всей плитой — план перестаёт «плавать» на фоне.
	canvas.poly(plate, Color(0, 0, 0, 0.08), center + Vector2(6, 12))
	canvas.poly(plate, COL_GROUND, center)
	canvas.line(plate, COL_FLOOR_BORDER, 5.0, center, true)


## Стены: только ВНЕШНИЙ контур плана, по одному ребру на границу.
##
## Считаем в тайлах, а не в экранных точках: ребро комнаты дробится на
## сегменты длиной в один тайл, поэтому частично совпадающие стенки
## соседних комнат (Кухня/Терраса, Терраса/Зал, Терраса/Сад) схлопываются
## в одну — раньше они рисовались дважды вместе с окнами и плинтусом.
## Внутренние границы комнат стены не получают: их показывают цвет пола и
## контур комнаты (см. _build_floor).
##
## Задние (тыл: минимальные tx/ty) — высокие с окнами и плинтусом,
## передние (фронт: максимальные tx/ty) — низкие, чтобы не закрывать мебель.
func _build_walls() -> void:
	var segments: Dictionary = {}
	for room in DATA.ROOMS:
		var tx := int(room["tx"])
		var ty := int(room["ty"])
		var w := int(room["w"])
		var h := int(room["h"])
		# Тыльная сторона идёт вдоль меньшего угла плана, фронтальная — вдоль
		# большего: в изометрии это «дальняя» и «ближняя» стены.
		_add_wall_side(segments, tx, ty, w, Vector2i(0, -1), true)
		_add_wall_side(segments, tx, ty + h, w, Vector2i(0, 1), false)
		_add_wall_side(segments, tx, ty, h, Vector2i(-1, 0), true)
		_add_wall_side(segments, tx + w, ty, h, Vector2i(1, 0), false)

	for run in _wall_runs(segments):
		var a: Vector2 = ISO.tile_to_screen(float(run["x0"]), float(run["y0"]))
		var b: Vector2 = ISO.tile_to_screen(float(run["x1"]), float(run["y1"]))
		var back: bool = run["back"]
		_build_wall(_floor_layer, a, b, back)
		if back:
			_build_baseboard(_floor_layer, a, b)
			_build_interior(_floor_layer, a, b)


## Раскладывает сторону комнаты на тайловые сегменты. `x`,`y` — начало линии
## (в тайлах), `length` — длина в тайлах, `out_dir` — куда смотрит ребро
## (наружу от комнаты), `back` — тыльная ли сторона.
func _add_wall_side(
	segments: Dictionary, x: int, y: int, length: int, out_dir: Vector2i, back: bool
) -> void:
	var along_x := out_dir.x == 0
	for i in length:
		if not back and out_dir == Vector2i.DOWN and y == DATA.ENTRANCE.y + 1 and x + i == DATA.ENTRANCE.x:
			continue
		var cx := float(x) + (float(i) + 0.5 if along_x else 0.0)
		var cy := float(y) + (0.0 if along_x else float(i) + 0.5)
		# Тайл сразу за ребром: если он принадлежит другой комнате — это
		# внутренняя граница, стена там не нужна.
		var out_tile := Vector2i(
			floori(cx + float(out_dir.x) * 0.5),
			floori(cy + float(out_dir.y) * 0.5)
		)
		if not DATA.room_at(out_tile).is_empty():
			continue
		var line: int = y if along_x else x
		var start: int = x + i if along_x else y + i
		var key := "%d|%d|%d" % [0 if along_x else 1, line, start]
		segments[key] = {
			"along_x": along_x, "line": line, "start": start, "back": back,
		}


## Склеивает соседние тайловые сегменты одной линии в непрерывные прогоны.
func _wall_runs(segments: Dictionary) -> Array:
	var lines: Dictionary = {}
	for key in segments:
		var seg: Dictionary = segments[key]
		var line_key := "%s|%d" % [str(seg["along_x"]), int(seg["line"])]
		if not lines.has(line_key):
			lines[line_key] = {
				"along_x": bool(seg["along_x"]),
				"line": int(seg["line"]),
				"back": bool(seg["back"]),
				"starts": {},
			}
		lines[line_key]["starts"][int(seg["start"])] = true

	var runs: Array = []
	for line_key in lines:
		var line: Dictionary = lines[line_key]
		var starts: Array = line["starts"].keys()
		starts.sort()
		var run_start := int(starts[0])
		var prev := run_start
		for i in range(1, starts.size()):
			var value := int(starts[i])
			if value != prev + 1:
				runs.append(_make_run(line, run_start, prev))
				run_start = value
			prev = value
		runs.append(_make_run(line, run_start, prev))
	return runs


func _make_run(line: Dictionary, start: int, last: int) -> Dictionary:
	var coord := int(line["line"])
	if bool(line["along_x"]):
		return {
			"x0": start, "y0": coord, "x1": last + 1, "y1": coord, "back": line["back"],
		}
	return {
		"x0": coord, "y0": start, "x1": coord, "y1": last + 1, "back": line["back"],
	}


func _build_wall(canvas: ISO_CANVAS, a: Vector2, b: Vector2, back: bool) -> void:
	var height := WALL_H if back else WALL_FRONT_H
	var lift := Vector2(0.0, -height)
	canvas.poly(PackedVector2Array([a, b, b + lift, a + lift]), COL_WALL if back else COL_WALL_FRONT)
	canvas.line(PackedVector2Array([a + lift, b + lift]), COL_WALL_TOP, 5.0)


## Плинтус по низу задней стены — объём без спрайтов.
func _build_baseboard(canvas: ISO_CANVAS, a: Vector2, b: Vector2) -> void:
	var lift := Vector2(0.0, -WALL_H * 0.09)
	canvas.poly(PackedVector2Array([a, b, b + lift, a + lift]), COL_SKIRT)


## Окна на наружной задней стене: сколько влезет по длине ребра.
func _build_interior(canvas: ISO_CANVAS, a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var count := clampi(int(round(length / 190.0)), 1, 3)
	var span := 1.0 / float(count)
	for i in count:
		var t0 := span * float(i) + span * 0.16
		var t1 := span * float(i + 1) - span * 0.16
		_build_window(canvas, a, b, t0, t1)


## Окно: ниша, рама с переплётом, подоконник и занавески.
func _build_window(canvas: ISO_CANVAS, a: Vector2, b: Vector2, t0: float, t1: float) -> void:
	var dir := b - a
	var p0 := a + dir * t0
	var p1 := a + dir * t1
	var lift := Vector2(0.0, -WALL_H)
	var lo := 0.16
	var hi := 0.76
	var pane := PackedVector2Array([p0 + lift * lo, p1 + lift * lo, p1 + lift * hi, p0 + lift * hi])

	canvas.poly(pane, COL_WINDOW)
	canvas.line(pane, COL_WINDOW_FRAME, 4.0, Vector2.ZERO, true)
	var mid := p0.lerp(p1, 0.5)
	canvas.line(PackedVector2Array([mid + lift * lo, mid + lift * hi]), COL_WINDOW_FRAME, 3.0)
	var cross_y := (lo + hi) * 0.5
	canvas.line(PackedVector2Array([p0 + lift * cross_y, p1 + lift * cross_y]), COL_WINDOW_FRAME, 3.0)
	canvas.line(PackedVector2Array([p0 + lift * lo, p1 + lift * lo]), COL_WINDOW_FRAME, 6.0)

	var drape_width := dir.length() * 0.10
	_build_drape(canvas, p0, dir, drape_width, lo, hi)
	_build_drape(canvas, p1, -dir, drape_width, lo, hi)

	canvas.poly(PackedVector2Array([
		p0 + lift * (hi + 0.02), p1 + lift * (hi + 0.02),
		p1 + lift * (hi + 0.16), p0 + lift * (hi + 0.16),
	]), COL_CURTAIN_DARK)


## Драпировка занавески у края окна. `dir` — внутрь окна.
func _build_drape(canvas: ISO_CANVAS, anchor: Vector2, dir: Vector2, width: float, lo: float, hi: float) -> void:
	var lift := Vector2(0.0, -WALL_H)
	var inward := dir.normalized() * width
	canvas.poly(PackedVector2Array([
		anchor + lift * (lo - 0.04), anchor + inward + lift * (lo - 0.04),
		anchor + inward + lift * (hi + 0.14), anchor + lift * (hi + 0.14),
	]), COL_CURTAIN)


## Подсветка на полу рисуется холстом _mark_layer (см. _draw_marks): область,
## куда встанет перетаскиваемый предмет (зелёная — можно, красная — нельзя),
## или рамка выбранного предмета. Одна область за раз.
func _draw_marks(state: Dictionary) -> void:
	var canvas := _mark_layer
	canvas.clear()
	if state.is_empty():
		return
	var zone: Rect2i = state.get("zone", Rect2i())
	if zone.has_area():
		_draw_zone(canvas, zone, Color("e3b36190"))
	var area: Rect2i = state["area"]
	var center: Vector2 = ISO.tile_center(area.position.x, area.position.y, area.size.x, area.size.y)
	var corners: PackedVector2Array = ISO.diamond(0, 0, area.size.x, area.size.y)
	canvas.poly(corners, state["fill"], center)
	canvas.line(corners, state["line"], 4.0, center, true)


func _build_ui() -> void:
	_ui = CAFE_UI.instantiate()
	add_child(_ui)
	_top = _ui.get_node("%Top")
	_bar = _ui.get_node("%Bar")
	_bar_safe = _ui.get_node("%BarSafe")
	_inventory_scroll = _ui.get_node("%InventoryScroll")
	_inventory_scroll.scroll_started.connect(func() -> void:
		if _mode == "inventory_pending":
			_mode = "inventory_scroll")
	_chips_row = _ui.get_node("%Chips")
	_back_button = _ui.get_node("%Back")
	_buy_button = _ui.get_node("%Shop")
	_action_row = _ui.get_node("%ActionRow")
	_remove_button = _ui.get_node("%Remove")
	_map_hint = _ui.get_node("%MapHint")
	_coins_label = _ui.get_node("%Coins")
	_on_coins_changed(Wallet.coins())

	_back_button.pressed.connect(close)
	_buy_button.pressed.connect(func() -> void: shop_requested.emit())
	_remove_button.pressed.connect(_on_remove_pressed)

	# Бейдж «Уют» в правом слоте верхнего ряда рядом со счётчиком монет.
	_vibe_button = Button.new()
	_vibe_button.name = "VibeBadge"
	_vibe_button.theme_type_variation = &"CompactPrimary"
	_vibe_button.custom_minimum_size = Vector2(88, 48)
	_vibe_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vibe_button.text = "★ 2.5"
	_vibe_button.pressed.connect(_on_vibe_badge_pressed)
	_top.add_child(_vibe_button)
	_refresh_vibe_badge(JevCafe.last_vibe())


## Высота панели инвентаря (вместе с нижней вставкой home-индикатора).
func _bar_height() -> float:
	return _bar.size.y if _bar.size.y > 0.0 else CHIP_SIZE.y + 16.0 + SAFE.insets().w


## Нижняя граница верхнего ряда кнопок: выше — не мир, а интерфейс.
func _top_limit() -> float:
	if _top.size.y > 0.0:
		return _top.get_global_rect().end.y
	return 104.0 + SAFE.insets().y


## Раскладку делают контейнеры сцены; здесь — только safe area и число
## колонок инвентаря (зависит от ширины экрана).
func _layout() -> void:
	SAFE.apply_margins(_ui.get_node("%Safe") as MarginContainer, SCREEN_MARGIN)
	var ins := SAFE.insets()
	_bar_safe.add_theme_constant_override("margin_left", roundi(ins.x))
	_bar_safe.add_theme_constant_override("margin_right", roundi(ins.z))
	_bar_safe.add_theme_constant_override("margin_bottom", roundi(ins.w))
	_fit_zoom = _compute_fit_zoom()
	_zoom = maxf(_zoom, _zoom_min())
	_clamp_view()


# --- Инвентарь ------------------------------------------------------------

## Чип инвентаря: картинка предмета (ракурс «лицом к игроку») и подпись.
## Пока арта нет — цветной ромб-заглушка того же цвета, что и на полу.
func _rebuild_bar() -> void:
	for child in _chips_row.get_children():
		child.queue_free()
	_chip_nodes.clear()
	_chips.clear()

	var unplaced := Meta.unplaced_decor()
	if unplaced.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.theme_type_variation = &"WoodLabel"
		empty_lbl.text = tr("Инвентарь пуст — новая мебель в магазине")
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.custom_minimum_size = Vector2(0, CHIP_SIZE.y)
		_chips_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_chips_row.add_child(empty_lbl)
	else:
		_chips_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for item in unplaced:
		var decor_id := String(item["id"])
		var chip := PanelContainer.new()
		chip.name = "Chip_" + decor_id
		chip.theme_type_variation = &"Chip"
		chip.custom_minimum_size = CHIP_SIZE
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chips_row.add_child(chip)

		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 0)
		chip.add_child(box)

		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(0, CHIP_ICON_H)
		icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.texture = _decor_texture(decor_id)
		if icon.texture == null:
			icon.texture = _placeholder_icon(decor_id)
		box.add_child(icon)

		var label := Label.new()
		label.theme_type_variation = &"BodyLabel"
		label.add_theme_font_size_override("font_size", 15)
		label.text = String(item.get("short", decor_id))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
		box.add_child(label)

		_chip_nodes.append(chip)
		_chips.append({"id": decor_id, "node": chip})

	_refresh_bar_hint()
	_refresh_chips()


## Заглушка для чипа: ромб цвета предмета (как на полу), один на предмет.
func _placeholder_icon(decor_id: String) -> Texture2D:
	if _placeholder_icons.has(decor_id):
		return _placeholder_icons[decor_id]
	var size := 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var color := _placeholder_color(decor_id)
	var edge := color.darkened(0.25)
	for y in size:
		for x in size:
			# Ромб 2:1, как тайл изо-сетки.
			var d := absf(x - size * 0.5) / (size * 0.5) + absf(y - size * 0.5) / (size * 0.27)
			if d <= 1.0:
				img.set_pixel(x, y, edge if d > 0.86 else color)
	var tex := ImageTexture.create_from_image(img)
	_placeholder_icons[decor_id] = tex
	return tex


## Чипы: выбранный тапом — подсвечен, перетаскиваемый — полупрозрачный.
func _refresh_chips() -> void:
	for entry in _chips:
		var chip: Control = entry["node"]
		if not is_instance_valid(chip):
			continue
		var decor_id := String(entry["id"])
		chip.theme_type_variation = &"ChipSelected" if decor_id == _pick_decor else &"Chip"
		var dragged := decor_id == _drag_decor and not _drag_moving and _moved
		chip.modulate = Color(1, 1, 1, 0.4) if dragged else Color.WHITE


func _refresh_bar_hint() -> void:
	_bar.modulate = Color(1.12, 1.06, 0.92) if _drag_to_inventory else Color.WHITE

## Тап по предмету в панели: выбрать/снять выбор. Тап по полу поставит его.
func _pick(decor_id: String) -> void:
	_pick_decor = "" if _pick_decor == decor_id else decor_id
	_deselect()
	_refresh_chips()
	_refresh_marks()


func _chip_at(pos: Vector2) -> String:
	if not _inventory_scroll.get_global_rect().has_point(pos):
		return ""
	for i in _chip_nodes.size():
		var node := _chip_nodes[i]
		if is_instance_valid(node) and node.visible and node.get_global_rect().has_point(pos):
			return String(_chips[i]["id"])
	return ""


func _bar_rect() -> Rect2:
	return _bar.get_global_rect()


# --- Предметы -------------------------------------------------------------

func _rebuild_cats() -> void:
	_active_dialogue.clear()
	_dialogue_cooldown = 0.0
	for walker in _cat_walkers:
		if is_instance_valid(walker.node):
			walker.node.queue_free()
	_cat_walkers.clear()
	for fx in _fx_particles:
		if is_instance_valid(fx.node):
			fx.node.queue_free()
	_fx_particles.clear()

	var max_cats := int(Config.get_value("jev_max_cafe_cats"))
	var walkable := _walkable_tiles()
	var used_tiles: Dictionary = {}
	var count := mini(max_cats, Meta.unlocked_cats.size())
	for i in range(count):
		var cat_id := String(Meta.unlocked_cats[i])
		var texture := CAT_ART.cat_texture(cat_id)
		if texture == null:
			continue
		var root := Node2D.new()
		root.name = "CafeCat_" + cat_id
		var sprite := Sprite2D.new()
		sprite.name = "Sprite"
		sprite.texture = texture
		sprite.scale = CAT_BASE_SCALE
		root.add_child(sprite)

		# Интерактивный индикатор внимания (появляется, когда Jev wants_attention = true).
		var badge := Label.new()
		badge.name = "AttnBadge"
		badge.text = "♥"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 24)
		badge.add_theme_color_override("font_color", Color("E85D75"))
		badge.add_theme_color_override("font_outline_color", Color("4E2F1A"))
		badge.add_theme_constant_override("outline_size", 4)
		badge.position = Vector2(-14, -74)
		badge.visible = false
		root.add_child(badge)

		_item_layer.add_child(root)
		var start_tile := _pick_spawn_tile(walkable, used_tiles, i)
		used_tiles[start_tile] = true
		var start := Vector2(start_tile)
		root.position = ISO.tile_to_screen(start.x + 0.5, start.y + 0.5)
		root.z_index = 100 + roundi(root.position.y)

		_cat_walkers.append({
			"id": cat_id,
			"node": root,
			"sprite": sprite,
			"badge": badge,
			"tile": start,
			"path": [] as Array[Vector2i],
			"step_from": start,
			"step_to": start,
			"step_t": 1.0,
			"step_dur": 0.42,
			"activity": "admire",
			"rest": 0.0,
			"wait": randf_range(0.5, 2.2) + float(i) * 0.6,
			"mood": 2.2,
			"last_spot": "",
			"pet_count": 0,
			"pet_cd": 0.0,
			"wants_attention": false,
			"recent_lines": [] as Array,
			"fx_timer": 0.6,
			"anim_phase": randf() * TAU,
			"hop_timer": 0.0,
			"social_partner": "",
		})

	if not JevCafe.cat_decision_ready.is_connected(_on_cat_decision):
		JevCafe.cat_decision_ready.connect(_on_cat_decision)
	if not JevCafe.decor_reaction_ready.is_connected(_on_decor_reaction):
		JevCafe.decor_reaction_ready.connect(_on_decor_reaction)
	if not JevCafe.pet_reaction_ready.is_connected(_on_pet_reaction):
		JevCafe.pet_reaction_ready.connect(_on_pet_reaction)
	if not JevCafe.cafe_vibe_ready.is_connected(_on_cafe_vibe):
		JevCafe.cafe_vibe_ready.connect(_on_cafe_vibe)
	if not JevCafe.cat_dialogue_ready.is_connected(_on_cat_dialogue):
		JevCafe.cat_dialogue_ready.connect(_on_cat_dialogue)

	if _cat_bubble == null:
		_cat_bubble = PanelContainer.new()
		_cat_bubble.name = "CatThought"
		_cat_bubble.theme_type_variation = &"CatBubble"
		_cat_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cat_bubble_label = Label.new()
		_cat_bubble_label.theme_type_variation = &"HintLabel"
		_cat_bubble_label.add_theme_color_override("font_color", Color("3E2414"))
		_cat_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cat_bubble_label.custom_minimum_size.x = 180
		_cat_bubble_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cat_bubble.add_child(_cat_bubble_label)
		_cat_bubble.z_index = 2000
		_cat_bubble.visible = false
		add_child(_cat_bubble)


func _is_walkable(tile: Vector2i) -> bool:
	if CAFE_DATA.room_at(tile).is_empty():
		return false
	var decor_id := Meta.decor_at(tile)
	return decor_id.is_empty() or decor_id == "rug"


func _walkable_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for y in range(10):
		for x in range(12):
			var t := Vector2i(x, y)
			if _is_walkable(t):
				tiles.append(t)
	return tiles


func _pick_spawn_tile(walkable: Array[Vector2i], used: Dictionary, index: int) -> Vector2i:
	var preferred := Vector2i(clampi(2 + index * 2, 1, 10), 7)
	if _is_walkable(preferred) and not used.has(preferred):
		return preferred
	for t in walkable:
		if not used.has(t):
			return t
	return Vector2i(6, 7)


## BFS-поиск пути по сетке вокруг мебели (коты больше не проходят сквозь диваны).
func _find_path(from_tile: Vector2i, to_tile: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if from_tile == to_tile:
		return out
	var queue: Array[Vector2i] = [from_tile]
	var came_from: Dictionary = {from_tile: from_tile}
	var best := from_tile
	var best_dist := from_tile.distance_squared_to(to_tile)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == to_tile:
			best = cur
			break
		for d in dirs:
			var nxt := cur + d
			if came_from.has(nxt) or not _is_walkable(nxt):
				continue
			came_from[nxt] = cur
			queue.append(nxt)
			var dist := nxt.distance_squared_to(to_tile)
			if dist < best_dist:
				best_dist = dist
				best = nxt
	if best == from_tile:
		return out
	var step := best
	while step != from_tile:
		out.append(step)
		step = came_from[step]
	out.reverse()
	return out


func _adjacent_walkable(decor_id: String, from_tile: Vector2i) -> Vector2i:
	if not Meta.is_placed(decor_id):
		return from_tile
	var area := Meta.decor_area(decor_id)
	# На ковёр кот заходит прямо в центр.
	if decor_id == "rug":
		return area.position + area.size / 2
	var candidates: Array[Vector2i] = []
	for x in range(area.position.x - 1, area.end.x + 1):
		for y in range(area.position.y - 1, area.end.y + 1):
			var t := Vector2i(x, y)
			if area.has_point(t):
				continue
			# Берём ортогональных соседей по периметру мебели.
			var on_x := x >= area.position.x and x < area.end.x
			var on_y := y >= area.position.y and y < area.end.y
			if (on_x or on_y) and _is_walkable(t):
				candidates.append(t)
	if candidates.is_empty():
		return from_tile
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(from_tile) < b.distance_squared_to(from_tile))
	return candidates[0]


func _active_cat_ids() -> Array:
	var ids: Array = []
	for w in _cat_walkers:
		ids.append(String(w.id))
	return ids


func _find_walker(cat_id: String) -> Dictionary:
	for w in _cat_walkers:
		if String(w.id) == cat_id:
			return w
	return {}


func _rest_duration(activity: String) -> float:
	var min_sec := float(Config.get_value("jev_rest_min_sec"))
	var max_sec := float(Config.get_value("jev_rest_max_sec"))
	var dur := randf_range(min_sec, max_sec)
	if activity == "nap":
		dur *= float(Config.get_value("jev_nap_rest_mult"))
	return dur


func _is_in_dialogue(cat_id: String) -> bool:
	if _active_dialogue.is_empty():
		return false
	return String(_active_dialogue.get("cat_a", "")) == cat_id or String(_active_dialogue.get("cat_b", "")) == cat_id


func _face_each_other(a: Dictionary, b: Dictionary) -> void:
	if not is_instance_valid(a.get("node")) or not is_instance_valid(b.get("node")):
		return
	var dx := (b.node as Node2D).position.x - (a.node as Node2D).position.x
	if absf(dx) > 1.0:
		(a.sprite as Sprite2D).flip_h = dx < 0.0
		(b.sprite as Sprite2D).flip_h = dx > 0.0


func _end_dialogue(completed: bool) -> void:
	if _active_dialogue.is_empty():
		return
	if completed:
		var wa := _find_walker(String(_active_dialogue.get("cat_a", "")))
		var wb := _find_walker(String(_active_dialogue.get("cat_b", "")))
		var chem := float(_active_dialogue.get("chemistry", 3.0))
		for w in [wa, wb]:
			if not w.is_empty() and is_instance_valid(w.get("node")):
				w.mood = clampf(maxf(float(w.mood), chem), 0.5, 4.0)
				w.hop_timer = 0.32
				_spawn_cat_fx(w.node as Node2D, "♥", Color("E85D75"), 2)
		_dialogue_cooldown = float(Config.get_value("jev_dialogue_cooldown_sec"))
	_active_dialogue.clear()


func _try_start_cat_dialogue(initiator: Dictionary, partner_id: String) -> bool:
	initiator.social_partner = ""
	if partner_id.is_empty() or not _active_dialogue.is_empty() or _dialogue_cooldown > 0.0:
		return false
	var partner := _find_walker(partner_id)
	if partner.is_empty() or not is_instance_valid(partner.get("node")):
		return false
	var dist := (initiator.tile as Vector2).distance_to(partner.tile as Vector2)
	if dist > 2.6:
		return false

	# Останавливаем собеседника на месте и поворачиваем котов друг к другу.
	(partner.path as Array).clear()
	partner.step_t = 1.0
	partner.social_partner = ""
	initiator.activity = "socialize"
	partner.activity = "socialize"
	var hold_sec := float(Config.get_value("jev_dialogue_turn_sec")) * 4.5 + 4.0
	initiator.rest = maxf(float(initiator.rest), hold_sec)
	partner.rest = maxf(float(partner.rest), hold_sec)
	initiator.wait = 0.0
	partner.wait = 0.0
	_face_each_other(initiator, partner)

	_active_dialogue = {
		"cat_a": String(initiator.id),
		"cat_b": partner_id,
		"turns": [] as Array,
		"index": 0,
		"timer": 0.0,
		"gap": 0.0,
		"chemistry": 3.0,
		"waiting": true,
	}
	JevCafe.request_cat_dialogue(String(initiator.id), partner_id, {
		"mood_a": float(initiator.mood),
		"mood_b": float(partner.mood),
		"recent_topics": _recent_dialogue_topics,
	})
	return true


func _on_cat_dialogue(dialogue: Dictionary) -> void:
	if not visible or _active_dialogue.is_empty():
		return
	var cat_a := String(dialogue.get("cat_a", ""))
	var cat_b := String(dialogue.get("cat_b", ""))
	if String(_active_dialogue.get("cat_a", "")) != cat_a or String(_active_dialogue.get("cat_b", "")) != cat_b:
		return
	var turns: Array = dialogue.get("turns", [])
	if turns.is_empty():
		_end_dialogue(false)
		return
	var topic := String(dialogue.get("topic", ""))
	if not topic.is_empty():
		_recent_dialogue_topics.append(topic)
		if _recent_dialogue_topics.size() > 4:
			_recent_dialogue_topics.pop_front()

	var turn_sec := float(Config.get_value("jev_dialogue_turn_sec"))
	var gap_sec := float(Config.get_value("jev_dialogue_gap_sec"))
	var total_sec := float(turns.size()) * (turn_sec + gap_sec) + randf_range(3.0, 5.0)
	var wa := _find_walker(cat_a)
	var wb := _find_walker(cat_b)
	if wa.is_empty() or wb.is_empty():
		_end_dialogue(false)
		return
	wa.rest = maxf(float(wa.rest), total_sec)
	wb.rest = maxf(float(wb.rest), total_sec)
	_face_each_other(wa, wb)

	_active_dialogue["turns"] = turns
	_active_dialogue["chemistry"] = float(dialogue.get("chemistry", 3.0))
	_active_dialogue["index"] = 0
	_active_dialogue["waiting"] = false
	_active_dialogue["gap"] = 0.0
	_advance_dialogue_turn()


func _advance_dialogue_turn() -> void:
	if _active_dialogue.is_empty():
		return
	var turns: Array = _active_dialogue.get("turns", [])
	var idx := int(_active_dialogue.get("index", 0))
	if idx >= turns.size():
		_end_dialogue(true)
		return
	var step: Dictionary = turns[idx]
	var speaker_key := String(step.get("speaker", "a"))
	var speaker_id := String(_active_dialogue.get("cat_a", "")) if speaker_key == "a" else String(_active_dialogue.get("cat_b", ""))
	var text := String(step.get("text", ""))
	var speaker := _find_walker(speaker_id)
	if speaker.is_empty() or not is_instance_valid(speaker.get("node")):
		_end_dialogue(false)
		return
	var turn_sec := float(Config.get_value("jev_dialogue_turn_sec"))
	_remember_line(speaker, text)
	_show_cat_bubble(speaker_id, text, float(speaker.mood), turn_sec)
	speaker.hop_timer = 0.24
	_spawn_cat_fx(speaker.node as Node2D, "♥" if speaker_key == "b" else "♪", Color("E85D75") if speaker_key == "b" else Color("E8A838"), 1)
	_active_dialogue["index"] = idx + 1
	_active_dialogue["timer"] = turn_sec


func _set_walker_destination(walker: Dictionary, dest: Vector2i) -> void:
	var cur := Vector2i(roundi(walker.tile.x), roundi(walker.tile.y))
	var path := _find_path(cur, dest)
	walker.path = path
	if not path.is_empty():
		walker.step_from = walker.tile
		walker.step_to = Vector2(path.pop_front())
		walker.step_t = 0.0
		walker.step_dur = 0.38
		walker.rest = 0.0
		walker.wait = 0.0
	else:
		walker.step_t = 1.0
		walker.rest = _rest_duration(String(walker.activity))


func _request_cat_step(walker: Dictionary) -> void:
	var placed: Array = []
	for did in Meta.placed:
		placed.append(String(did))
	JevCafe.request_cat_decision(String(walker.id), {
		"placed_ids": placed,
		"peer_ids": _active_cat_ids(),
		"last_spot": String(walker.last_spot),
		"mood": float(walker.mood),
		"pet_count": int(walker.pet_count),
		"recent_lines": walker.recent_lines,
	})


func _on_cat_decision(decision: Dictionary) -> void:
	var cat_id := String(decision.get("cat_id", ""))
	var walker := _find_walker(cat_id)
	if walker.is_empty() or not is_instance_valid(walker.node):
		return

	var cur := Vector2i(roundi(walker.tile.x), roundi(walker.tile.y))
	var decor_id := String(decision.get("decor_id", ""))
	var peer_id := String(decision.get("peer_id", ""))
	var target_spot := String(decision.get("target_spot", "stroll_floor"))
	var dest := cur

	if not decor_id.is_empty() and Meta.is_placed(decor_id):
		dest = _adjacent_walkable(decor_id, cur)
	elif not peer_id.is_empty():
		var peer := _find_walker(peer_id)
		if not peer.is_empty():
			var pt := Vector2i(roundi(peer.tile.x), roundi(peer.tile.y))
			for shift in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _is_walkable(pt + shift):
					dest = pt + shift
					break
	elif target_spot == "sunny_window":
		var sun_tiles := [Vector2i(2, 1), Vector2i(5, 1), Vector2i(9, 1), Vector2i(1, 3)]
		for st in sun_tiles:
			if _is_walkable(st):
				dest = st
				break
	else:
		var walkable := _walkable_tiles()
		if not walkable.is_empty():
			dest = walkable[randi() % walkable.size()]

	walker.activity = String(decision.get("activity", "admire"))
	walker.mood = float(decision.get("mood", walker.mood))
	walker.last_spot = target_spot
	walker.wants_attention = bool(decision.get("wants_attention", false))
	var badge := walker.badge as Label
	if is_instance_valid(badge):
		badge.visible = bool(walker.wants_attention)

	if not peer_id.is_empty() and _active_dialogue.is_empty() and _dialogue_cooldown <= 0.0:
		var peer := _find_walker(peer_id)
		if not peer.is_empty():
			walker.social_partner = peer_id
			# Придерживаем собеседника на пару секунд, чтобы он не ушёл, пока инициатор подходит.
			if (peer.path as Array).is_empty() and float(peer.step_t) >= 1.0:
				peer.rest = maxf(float(peer.rest), 6.0)
	else:
		walker.social_partner = ""

	_set_walker_destination(walker, dest)

	# Если кот уже стоит рядом с собеседником — запускаем полноценный диалог сразу.
	if not String(walker.social_partner).is_empty():
		if (walker.path as Array).is_empty():
			if _try_start_cat_dialogue(walker, String(walker.social_partner)):
				return
		else:
			return

	var line := String(decision.get("line", ""))
	if not line.is_empty():
		_remember_line(walker, line)
		# Не перебиваем активный диалог двух котов фоновыми репликами.
		var can_show := _active_dialogue.is_empty() and (_cat_bubble_time <= 0.4 or bool(walker.wants_attention))
		if can_show:
			_show_cat_bubble(cat_id, line, float(walker.mood))


func _on_decor_reaction(reaction: Dictionary) -> void:
	if not visible:
		return
	var cat_id := String(reaction.get("cat_id", ""))
	var decor_id := String(reaction.get("decor_id", ""))
	var walker := _find_walker(cat_id)
	if walker.is_empty() or not is_instance_valid(walker.node):
		return
	if _is_in_dialogue(cat_id):
		_end_dialogue(false)
	var line := String(reaction.get("line", ""))
	var impact := float(reaction.get("cozy_impact", 2.5))
	var approves := bool(reaction.get("approves", true))
	walker.mood = clampf((float(walker.mood) + impact) * 0.5, 0.5, 4.0)
	walker.hop_timer = 0.45
	if not decor_id.is_empty() and Meta.is_placed(decor_id):
		var cur := Vector2i(roundi(walker.tile.x), roundi(walker.tile.y))
		_set_walker_destination(walker, _adjacent_walkable(decor_id, cur))
		walker.activity = "admire" if approves else "critique"
	if not line.is_empty():
		_remember_line(walker, line)
		_show_cat_bubble(cat_id, line, float(walker.mood))
	var symbol := "✨" if impact >= 3.0 else ("★" if approves else "♪")
	var col := Color("E8A838") if impact >= 3.0 else Color("6F9E46")
	_spawn_cat_fx(walker.node as Node2D, symbol, col, 3 if impact >= 3.0 else 2)


func _on_pet_reaction(reaction: Dictionary) -> void:
	if not visible:
		return
	var cat_id := String(reaction.get("cat_id", ""))
	var walker := _find_walker(cat_id)
	if walker.is_empty() or not is_instance_valid(walker.node):
		return
	if _is_in_dialogue(cat_id):
		_end_dialogue(false)
	var resp := String(reaction.get("pet_response", "purr_bliss"))
	var affection := float(reaction.get("affection", 3.2))
	walker.mood = clampf(maxf(float(walker.mood), affection), 0.5, 4.0)
	walker.wants_attention = bool(reaction.get("wants_more", false))
	if is_instance_valid(walker.badge):
		(walker.badge as Label).visible = bool(walker.wants_attention)

	if resp == "show_favorite":
		var fav := String(reaction.get("favorite_decor", ""))
		if not fav.is_empty() and Meta.is_placed(fav):
			var cur := Vector2i(roundi(walker.tile.x), roundi(walker.tile.y))
			_set_walker_destination(walker, _adjacent_walkable(fav, cur))
			walker.activity = "admire"
	elif resp == "call_friend":
		var peer_id := String(reaction.get("peer_id", ""))
		var peer := _find_walker(peer_id)
		if not peer.is_empty():
			var my_tile := Vector2i(roundi(walker.tile.x), roundi(walker.tile.y))
			for shift in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _is_walkable(my_tile + shift):
					peer.activity = "socialize"
					peer.social_partner = cat_id
					_set_walker_destination(peer, my_tile + shift)
					walker.rest = maxf(float(walker.rest), 7.0)
					break
	else:
		walker.rest = float(Config.get_value("jev_pet_rest_sec"))
		walker.activity = "play" if resp == "happy_hop" else "admire"

	var line := String(reaction.get("line", ""))
	if not line.is_empty():
		_remember_line(walker, line)
		_show_cat_bubble(cat_id, line, float(walker.mood))
	_spawn_cat_fx(walker.node as Node2D, "♥", Color("E85D75"), 3)


func _on_cafe_vibe(vibe: Dictionary) -> void:
	_refresh_vibe_badge(vibe)


func _refresh_vibe_badge(vibe: Dictionary) -> void:
	if not is_instance_valid(_vibe_button):
		return
	var stars := clampf(1.0 + float(vibe.get("cozy_score", 1.5)), 1.0, 5.0)
	_vibe_button.text = "★ %.1f" % stars
	_vibe_button.tooltip_text = JEV_DIALOGUE.vibe_title(String(vibe.get("vibe_tag", "quiet_morning")))


func _request_vibe_update(force: bool = false) -> void:
	if not force and _vibe_cooldown > 0.0:
		return
	_vibe_cooldown = float(Config.get_value("jev_vibe_cooldown_sec"))
	var placed: Array = []
	for did in Meta.placed:
		placed.append(String(did))
	JevCafe.request_cafe_vibe({
		"placed_ids": placed,
		"cat_count": Meta.unlocked_cats.size(),
	})


func _on_vibe_badge_pressed() -> void:
	Haptics.selection()
	var vibe := JevCafe.last_vibe()
	var title := JEV_DIALOGUE.vibe_title(String(vibe.get("vibe_tag", "quiet_morning")))
	var level_txt := JEV_DIALOGUE.cozy_level_label(float(vibe.get("cozy_score", 1.5)))
	var tip := JEV_DIALOGUE.need_tip(String(vibe.get("missing_need", "none")))
	if not _cat_walkers.is_empty():
		var speaker_id := String(_cat_walkers[0].id)
		for pref in ["velvet", "mimi", "mocha"]:
			if not _find_walker(pref).is_empty():
				speaker_id = pref
				break
		var w := _find_walker(speaker_id)
		w.hop_timer = 0.38
		_spawn_cat_fx(w.node as Node2D, "★", Color("E8A838"), 2)
		_show_cat_bubble(speaker_id, "%s (%s)\n%s" % [title, level_txt, tip], float(w.mood))
	_request_vibe_update(true)


func _cat_at(pos: Vector2) -> String:
	var best := ""
	var best_z := -4096
	for w in _cat_walkers:
		if not is_instance_valid(w.node) or not is_instance_valid(w.sprite):
			continue
		var root := w.node as Node2D
		if root.z_index <= best_z:
			continue
		var sprite := w.sprite as Sprite2D
		var rect: Rect2 = sprite.get_global_transform() * sprite.get_rect()
		if rect.grow(8.0).has_point(pos):
			best = String(w.id)
			best_z = root.z_index
	return best


func _pet_cat(cat_id: String) -> void:
	var walker := _find_walker(cat_id)
	if walker.is_empty() or not is_instance_valid(walker.node):
		return
	if float(walker.pet_cd) > 0.0:
		return
	walker.pet_cd = float(Config.get_value("jev_pet_cooldown_sec"))
	walker.pet_count = int(walker.pet_count) + 1
	walker.hop_timer = 0.45
	walker.wants_attention = false
	if is_instance_valid(walker.badge):
		(walker.badge as Label).visible = false
	Haptics.selection()
	_spawn_cat_fx(walker.node as Node2D, "♥", Color("E85D75"), 3)

	var fav_placed := ""
	for fav in JEV_DIALOGUE.cat_favorites(cat_id):
		if Meta.is_placed(String(fav)):
			fav_placed = String(fav)
			break
	var peer_id := ""
	for other in _cat_walkers:
		if String(other.id) != cat_id:
			peer_id = String(other.id)
			break

	JevCafe.request_pet_reaction(cat_id, {
		"mood": float(walker.mood),
		"favorite_placed": fav_placed,
		"peer_id": peer_id,
		"peer_count": maxi(0, _cat_walkers.size() - 1),
		"recent_lines": walker.recent_lines,
	})


func _remember_line(walker: Dictionary, line: String) -> void:
	var rec: Array = walker.recent_lines
	rec.append(line)
	if rec.size() > 6:
		rec.pop_front()


func _show_cat_bubble(cat_id: String, text: String, mood: float, duration: float = -1.0) -> void:
	if _cat_bubble == null or _cat_bubble_label == null:
		return
	var cat_info := CAFE_DATA.cat(cat_id)
	var cat_name := tr(String(cat_info.get("name", cat_id)))
	var mood_icon := "♥" if mood >= 3.2 else ("♪" if mood >= 2.2 else "·")
	_cat_bubble_label.text = "%s %s\n%s" % [cat_name, mood_icon, text]
	_cat_bubble_owner = cat_id
	_cat_bubble_time = duration if duration > 0.0 else float(Config.get_value("jev_bubble_duration_sec"))
	_cat_bubble.visible = true
	if _cat_bubble_tween != null and _cat_bubble_tween.is_valid():
		_cat_bubble_tween.kill()
	_cat_bubble.modulate.a = 0.0
	_cat_bubble_tween = create_tween()
	_cat_bubble_tween.tween_property(_cat_bubble, "modulate:a", 1.0, 0.18)


func _spawn_cat_fx(parent_node: Node2D, symbol: String, color: Color, count: int = 1) -> void:
	if not is_instance_valid(parent_node) or not is_instance_valid(_item_layer):
		return
	for i in range(count):
		var lbl := Label.new()
		lbl.text = symbol
		lbl.add_theme_font_size_override("font_size", 22 if count == 1 else 20)
		lbl.add_theme_color_override("font_color", color)
		lbl.add_theme_color_override("font_outline_color", Color("4E2F1A"))
		lbl.add_theme_constant_override("outline_size", 4)
		lbl.z_index = 2200
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var spread := Vector2(randf_range(-26.0, 26.0), randf_range(-58.0, -34.0))
		lbl.position = parent_node.position + spread
		_item_layer.add_child(lbl)
		_fx_particles.append({
			"node": lbl,
			"vel": Vector2(randf_range(-12.0, 12.0), randf_range(-38.0, -24.0)),
			"age": 0.0,
			"life": randf_range(0.9, 1.35),
		})


## Узлы предметов не пересобираются целиком: держим их по decor_id и трогаем
## только изменившиеся (переезд — та же нода на новом месте, поворот — та же
## нода с другой текстурой и тенью, убранный предмет — нода удаляется).
func _rebuild_items() -> void:
	var seen := {}
	for key in Meta.placed:
		var decor_id := String(key)
		var item: Dictionary = DATA.decor(decor_id)
		if item.is_empty():
			continue
		seen[decor_id] = true
		var entry: Dictionary = _item_nodes.get(decor_id, {})
		var node: Variant = entry.get("node")
		if not is_instance_valid(node):
			node = _make_item(decor_id, item)
			(node as Node2D).name = "Decor_" + decor_id
			_item_layer.add_child(node as Node2D)
		_item_nodes[decor_id] = {"node": node}
		_place_node(node as Node2D, Meta.decor_area(decor_id))
		# Пока предмет переносят, на старом месте его нет — виден «призрак».
		(node as Node2D).visible = not (_drag_moving and _drag_decor == decor_id and _moved)

	for decor_id in _item_nodes.keys():
		if seen.has(decor_id):
			continue
		var stale: Variant = _item_nodes[decor_id].get("node")
		if is_instance_valid(stale):
			_free_node(stale as Node)
		_item_nodes.erase(decor_id)
	_refresh_item_highlight()


## Нода предмета — в центр его области; z по экранной Y: кто ниже на экране,
## тот ближе к зрителю и рисуется поверх.
func _place_node(root: Node2D, area: Rect2i) -> void:
	root.position = ISO.tile_center(area.position.x, area.position.y, area.size.x, area.size.y)
	var front := ISO.tile_to_screen(area.end.x, area.end.y)
	root.z_index = 100 + roundi(front.y)
	var sprite := root.get_node_or_null("Sprite") as Sprite2D
	var decor_id := String(sprite.get_meta("decor_id", "")) if sprite != null else ""
	if decor_id == "rug":
		root.z_index = -75
## Выбранный предмет чуть светлее остальных (плюс рамка на полу).
func _refresh_item_highlight() -> void:
	for decor_id in _item_nodes:
		var node: Variant = _item_nodes[decor_id].get("node")
		if is_instance_valid(node):
			var root := node as Node2D
			root.modulate = COL_SELECTED_TINT if decor_id == _selected_decor else Color.WHITE
			_set_sprite_outline(root, decor_id == _selected_decor)


func _decor_texture(decor_id: String) -> Texture2D:
	var path: String = DATA.decor_sprite(decor_id)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

## Размер задаёт место на полу, не разрешение PNG; низ совпадает с краем тени.
func _fit_sprite(sprite: Sprite2D, texture: Texture2D, footprint: Vector2i) -> void:
	sprite.texture = texture
	var footprint_size := Vector2(ISO.TILE_W, ISO.TILE_H) * (footprint.x + footprint.y) * 0.5
	if not _decor_bounds.has(texture):
		var image := texture.get_image()
		var used := Rect2(image.get_used_rect()) if image != null else Rect2()
		_decor_bounds[texture] = used if used.has_area() else Rect2(Vector2.ZERO, texture.get_size())
	var bounds := _decor_bounds[texture]
	var id := String(sprite.get_meta("decor_id", ""))
	var edges: Array = DECOR_EDGE.get(id, [])
	var tilt := 0.0
	if footprint.x != footprint.y and not edges.is_empty():
		var target := ISO.TILE_H / ISO.TILE_W * (1.0 if footprint.x > footprint.y else -1.0)
		tilt = target - float(edges[0])
	# ponytail: правим существующие ракурсы сдвигом; точные четыре угла требуют нового арта.
	var height := footprint_size.y if id == "rug" else footprint_size.y + ISO.TILE_H
	var silhouette_height := bounds.size.y + absf(tilt) * bounds.size.x
	var factor := minf(footprint_size.x / bounds.size.x, height / silhouette_height) * DECOR_FILL
	sprite.offset = texture.get_size() * 0.5 - bounds.get_center()
	sprite.transform = Transform2D(Vector2(1, tilt) * factor, Vector2.DOWN * factor,
		Vector2(0, footprint_size.y * 0.28 - silhouette_height * factor * 0.5))

func _set_sprite_outline(root: Node2D, enabled: bool) -> void:
	var sprite := root.get_node_or_null("Sprite") as Sprite2D
	if sprite == null:
		return
	if not enabled:
		sprite.material = null
		return
	if _outline_material == null:
		var shader := Shader.new()
		shader.code = "shader_type canvas_item; uniform vec4 outline_color : source_color = vec4(1.0, 0.95, 0.7, 1.0); uniform float outline_width = 2.0; void fragment() { vec4 c = texture(TEXTURE, UV); float a = c.a; float n = max(max(texture(TEXTURE, UV + vec2(outline_width * TEXTURE_PIXEL_SIZE.x, 0.0)).a, texture(TEXTURE, UV - vec2(outline_width * TEXTURE_PIXEL_SIZE.x, 0.0)).a), max(texture(TEXTURE, UV + vec2(0.0, outline_width * TEXTURE_PIXEL_SIZE.y)).a, texture(TEXTURE, UV - vec2(0.0, outline_width * TEXTURE_PIXEL_SIZE.y)).a)); COLOR = mix(outline_color, c, a); COLOR.a = max(a, n - a); }"
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = shader
	sprite.material = _outline_material


## queue_free отработает в конце кадра: имя освобождаем сразу, его ждёт
## новый узел того же предмета.
static func _free_node(node: Node) -> void:
	node.name = "Freed_%d" % node.get_instance_id()
	node.queue_free()


## Нода предмета с центром в (0, 0) — ставит её на место _place_node.
func _make_item(decor_id: String, item: Dictionary) -> Node2D:
	var range_size: Vector2i = DATA.footprint(item)
	var root := Node2D.new()

	var texture := _decor_texture(decor_id)
	if texture != null:
		var sprite := Sprite2D.new()
		sprite.name = "Sprite"
		sprite.centered = true
		sprite.set_meta("decor_id", decor_id)
		_fit_sprite(sprite, texture, range_size)
		root.add_child(sprite)
		_set_sprite_outline(root, false)
		return root

	# Заглушка, пока нет арта: ромб цвета + короткое имя.
	var placeholder := Polygon2D.new()
	placeholder.name = "Placeholder"
	placeholder.polygon = ISO.diamond(0, 0, range_size.x, range_size.y)
	placeholder.position = Vector2(0, -26)
	placeholder.color = _placeholder_color(decor_id)
	root.add_child(placeholder)

	var label := Label.new()
	label.text = String(item.get("short", decor_id))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color("3E2414"))
	label.size = Vector2(150, 60)
	label.position = Vector2(-75, -56)
	label.pivot_offset = Vector2(75, 30)
	label.scale = Vector2(0.9, 0.9)
	root.add_child(label)
	return root


func _placeholder_color(decor_id: String) -> Color:
	var hue := float(abs(decor_id.hash()) % 360) / 360.0
	return Color.from_hsv(hue, 0.28, 0.92)


func _decor_name(decor_id: String) -> String:
	return tr(DATA.decor_short(DATA.decor(decor_id)))


## Предмет под пальцем: сначала по картинке (верх шкафа тоже «он»), из
## перекрывающихся — ближний к зрителю; мимо картинок — по тайлу на полу.
func _item_at(pos: Vector2) -> String:
	var best := ""
	var best_z := -4096
	for decor_id in _item_nodes:
		var node: Variant = _item_nodes[decor_id].get("node")
		if not is_instance_valid(node):
			continue
		var root := node as Node2D
		if not root.visible or root.z_index <= best_z:
			continue
		var sprite := root.get_node_or_null("Sprite") as Sprite2D
		if sprite == null:
			continue
		var rect: Rect2 = sprite.get_global_transform() * sprite.get_rect()
		if rect.grow(-4.0).has_point(pos):
			best = String(decor_id)
			best_z = root.z_index
	if best.is_empty():
		best = Meta.decor_at(_tile_at(pos))
	return best


## Тайл под экранной точкой.
func _tile_at(pos: Vector2) -> Vector2i:
	var tile := ISO.screen_to_tile(_world_from_screen(pos))
	return Vector2i(floori(tile.x), floori(tile.y))


## Левый верхний тайл области `size`, центр которой ближе всего к точке мира.
func _anchor_for(world: Vector2, size: Vector2i) -> Vector2i:
	var tile := ISO.screen_to_tile(world)
	return Vector2i(roundi(tile.x - size.x * 0.5), roundi(tile.y - size.y * 0.5))


# --- Подсветка и подсказки ------------------------------------------------

func _refresh_marks() -> void:
	var state := {}
	if not _drag_decor.is_empty() and _moved and _drag_over_world:
		var size := DATA.footprint(DATA.decor(_drag_decor))
		state = {
			"area": Rect2i(_drag_tile, size),
			"zone": DATA.assigned_zone(_drag_decor),
			"fill": COL_AREA_OK if _drag_ok else COL_AREA_BAD,
			"line": COL_AREA_OK_LINE if _drag_ok else COL_AREA_BAD_LINE,
		}
	elif not _selected_decor.is_empty() and Meta.is_placed(_selected_decor):
		state = {
			"area": Meta.decor_area(_selected_decor),
			"fill": COL_AREA_SELECT,
			"line": COL_AREA_SELECT_LINE,
		}
	# Холст перерисовывается, только если подсветка реально поменялась.
	if state != _marks_state:
		_marks_state = state
		_draw_marks(state)
	_refresh_hint()


## Подсказка сверху — всегда про то, что игрок может сделать прямо сейчас.
func show_placement_error(reason: String) -> void:
	_map_hint.text = tr(reason) if not reason.is_empty() else ""
	_map_hint.show()

func _refresh_hint() -> void:
	if _map_hint == null:
		return
	var text := ""
	if not _drag_decor.is_empty() and _moved:
		if _drag_to_inventory:
			text = tr("Отпустите — предмет вернётся в инвентарь")
		elif not _drag_over_world:
			text = tr("Тяните на пол кофейни")
		elif _drag_ok:
			text = _drag_reason if not _drag_reason.is_empty() else tr("Отпустите, чтобы поставить")
		else:
			text = _drag_reason
	elif not _pick_decor.is_empty():
		text = TranslationServer.translate("Тапните по полу — поставим «%s»") % _decor_name(_pick_decor)
	elif not _selected_decor.is_empty():
		text = TranslationServer.translate("«%s»: тяните, чтобы передвинуть") % _decor_name(_selected_decor)
	elif not Meta.unplaced_decor().is_empty():
		text = tr("Тяните мебель из инвентаря на любое свободное место")
	elif Meta.placed_count() > 0:
		text = tr("Нажмите на мебель, чтобы передвинуть или убрать")
	else:
		text = tr("Кофейня")
	_map_hint.text = text
	_map_hint.visible = not text.is_empty()


# --- Ввод -----------------------------------------------------------------

func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED]:
		_cancel_gesture()

func _cancel_gesture() -> void:
	_touches.clear()
	_mouse_down = false
	_mode = ""
	_inventory_scroll.scroll_horizontal = _inventory_scroll.scroll_horizontal
	_cancel_drag()

func _input(event: InputEvent) -> void:
	if not visible:
		return

	# Пока поверх открыт попап (магазин), мир не трогаем: клики — его кнопкам.
	if _overlay_open():
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var handled := false
		if touch.canceled:
			_cancel_gesture()
			return
		if touch.pressed:
			handled = _press(touch.index, touch.position)
		else:
			handled = _release(touch.index, touch.position)
		if handled:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		if _drag(event.index, event.position):
			get_viewport().set_input_as_handled()
		return

	# Палец уже пришёл как ScreenTouch/ScreenDrag; его эмулированную копию-мышь
	# пропускаем, иначе каждое касание обрабатывалось дважды (захват, вибрация,
	# пересборка «призрака» предмета).
	if (event is InputEventMouseButton or event is InputEventMouseMotion) \
			and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		var handled := false
		if mouse.pressed and mouse.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _bar_rect().has_point(mouse.position):
			return
		match mouse.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_down = mouse.pressed
				if mouse.pressed:
					handled = _press(0, mouse.position)
				else:
					handled = _release(0, mouse.position)
			MOUSE_BUTTON_WHEEL_UP:
				if mouse.pressed:
					_zoom_at(mouse.position, ZOOM_STEP)
					handled = true
			MOUSE_BUTTON_WHEEL_DOWN:
				if mouse.pressed:
					_zoom_at(mouse.position, 1.0 / ZOOM_STEP)
					handled = true
		if handled:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion and _mouse_down:
		if _drag(0, (event as InputEventMouseMotion).position):
			get_viewport().set_input_as_handled()


func _press(index: int, pos: Vector2) -> bool:
	if _over_control(pos):
		return false

	_touches[index] = pos

	if _touches.size() >= 2:
		if _mode.begins_with("inventory") or (_mode == "drag" and not _drag_moving):
			_cancel_gesture()
			return true
		_cancel_drag()
		_mode = "pinch"
		_pinch_dist = _touch_distance()
		_pinch_zoom = _zoom
		_pinch_focus = _world_from_screen(_touch_mid())
		return true

	if _touches.size() != 1:
		return true

	_press_pos = pos
	_drag_pos = pos
	_moved = false

	if _inventory_scroll.get_global_rect().has_point(pos):
		_mode = "inventory_pending"
		return false
	if _bar_rect().has_point(pos):
		_mode = "ignore"
		return true

	if pos.y < _top_limit():
		_mode = "ignore"
		return true

	var cat_hit := _cat_at(pos)
	if not cat_hit.is_empty() and _pick_decor.is_empty():
		_tapped_cat = cat_hit
		_pan_start = _pan
		_mode = "cat_tap"
		return true

	var hit := _item_at(pos)
	if not hit.is_empty():
		_begin_drag(hit, true, pos)
		_mode = "drag"
	else:
		_mode = "pan"
		_pan_start = _pan
	return true


func _drag(index: int, pos: Vector2) -> bool:
	if not _touches.has(index):
		return false
	_touches[index] = pos

	if _mode == "pinch":
		if _touches.size() < 2:
			_mode = "ignore"
			return true
		var distance := _touch_distance()
		if _pinch_dist > 1.0:
			_zoom = clampf(_pinch_zoom * (distance / _pinch_dist), _zoom_min(), ZOOM_MAX)
		_pan = _touch_mid() - _pinch_focus * _zoom
		_clamp_view()
		return true

	if _mode == "cat_tap":
		var delta := pos - _press_pos
		if delta.length() > TAP_SLOP:
			_moved = true
			_tapped_cat = ""
			_mode = "pan"
			_pan = _pan_start + delta
			_clamp_view()
		return true

	if _mode == "pan":
		var delta := pos - _press_pos
		if delta.length() > TAP_SLOP:
			_moved = true
		_pan = _pan_start + delta
		_clamp_view()
		return true

	var swipe := pos - _press_pos
	if _mode == "inventory_pending":
		if -swipe.y > TAP_SLOP and -swipe.y > absf(swipe.x):
			var decor_id := _chip_at(_press_pos)
			if not decor_id.is_empty():
				_inventory_scroll.scroll_horizontal = _inventory_scroll.scroll_horizontal
				_begin_drag(decor_id, false, _press_pos)
				_mode = "drag"
		elif swipe.length() > TAP_SLOP:
			_moved = true
	if _mode.begins_with("inventory"):
		return false

	if _mode == "drag":
		_drag_pos = pos
		if not _moved and (pos - _press_pos).length() > TAP_SLOP:
			_moved = true
			_start_drag_visuals()
		if _moved:
			_update_drag()
		return true

	return false


func _release(index: int, pos: Vector2) -> bool:
	if not _touches.has(index):
		return false
	_touches.erase(index)

	if _mode.begins_with("inventory"):
		if _mode == "inventory_pending" and not _moved and pos.distance_to(_press_pos) <= TAP_SLOP:
			var decor_id := _chip_at(pos)
			if not decor_id.is_empty():
				_pick(decor_id)
		_mode = ""
		return false

	if _mode == "pinch":
		if _touches.size() < 2:
			_mode = "ignore"
		return true

	if _mode == "drag":
		var decor_id := _drag_decor
		var moving := _drag_moving
		if _moved:
			_drop()
		else:
			_cancel_drag()
			if moving:
				_select(decor_id)
			else:
				# Тап по предмету в панели — выбрать его.
				_pick(decor_id)
		_mode = ""
		return true

	if _mode == "cat_tap":
		var cat_id := _tapped_cat
		_tapped_cat = ""
		_mode = ""
		if not _moved and not cat_id.is_empty():
			_pet_cat(cat_id)
		return true

	if _mode == "pan":
		if not _moved:
			_tap_floor(pos)
		_mode = ""
		return true

	_mode = ""
	return true


## Тап по полу: если в панели выбран предмет — ставим его сюда (или на
## ближайший свободный тайл рядом), иначе снимаем выбор.
func _tap_floor(pos: Vector2) -> void:
	if _pick_decor.is_empty():
		_deselect()
		return
	var decor_id := _pick_decor
	var size := DATA.footprint(DATA.decor(decor_id))
	var base := _anchor_for(_world_from_screen(pos), size)
	var target := base
	for shift in NEAR_SHIFTS:
		if bool(Meta.can_place(decor_id, base + shift).get("ok", false)):
			target = base + shift
			break
	_pick_decor = ""
	_refresh_chips()
	# Не влезло нигде рядом — game.gd покажет причину тостом.
	decor_place_requested.emit(decor_id, target)
	if Meta.is_placed(decor_id):
		_select(decor_id)
	else:
		_refresh_marks()


func _over_control(pos: Vector2) -> bool:
	if _overlay_open():
		return true
	var controls: Array[Control] = [_back_button, _buy_button, _action_row]
	if is_instance_valid(_vibe_button):
		controls.append(_vibe_button)
	for control in controls:
		if control.is_visible_in_tree() and control.get_global_rect().has_point(pos):
			return true
	return false


func _touch_distance() -> float:
	var points: Array = _touches.values()
	if points.size() < 2:
		return 0.0
	return (points[0] as Vector2).distance_to(points[1] as Vector2)


func _touch_mid() -> Vector2:
	var points: Array = _touches.values()
	if points.is_empty():
		return Vector2.ZERO
	if points.size() == 1:
		return points[0] as Vector2
	return ((points[0] as Vector2) + (points[1] as Vector2)) * 0.5


# --- Перетаскивание -------------------------------------------------------

## Захват предмета: из панели (moving = false) или уже стоящего на полу.
## Визуально перетаскивание начинается только когда палец сдвинулся
## (_start_drag_visuals) — простой тап остаётся тапом.
func _begin_drag(decor_id: String, moving: bool, pos: Vector2) -> void:
	_cancel_drag()
	_drag_decor = decor_id
	_drag_moving = moving
	_drag_pos = pos
	_drag_ok = false
	_drag_over_world = false
	_drag_to_inventory = false
	_drag_reason = ""
	_grab_offset = Vector2.ZERO
	if moving:
		# Предмет не «прыгает» центром под палец: держим его за ту точку,
		# за которую взяли.
		var area := Meta.decor_area(decor_id)
		_drag_tile = area.position
		var center: Vector2 = ISO.tile_center(area.position.x, area.position.y, area.size.x, area.size.y)
		_grab_offset = center - _world_from_screen(pos)
	# LIGHT-тик в момент захвата декора: тот же отклик, что и на доске.
	Haptics.selection()


func _start_drag_visuals() -> void:
	_pick_decor = ""
	_deselect()
	_rebuild_ghost()
	if _drag_moving:
		var entry: Dictionary = _item_nodes.get(_drag_decor, {})
		var node: Variant = entry.get("node")
		if is_instance_valid(node):
			(node as Node2D).visible = false
	_refresh_chips()


## Пересчитать, куда встанет предмет под пальцем: тайл со снапом к сетке,
## можно ли туда, над панелью ли палец (убрать в инвентарь).
func _update_drag() -> void:
	if _drag_decor.is_empty():
		return
	var size := DATA.footprint(DATA.decor(_drag_decor))
	var over_bar := _bar_rect().has_point(_drag_pos)
	_drag_to_inventory = _drag_moving and over_bar
	_drag_over_world = not over_bar and _drag_pos.y >= _top_limit()
	if _drag_over_world:
		# Из панели предмет «висит» над пальцем: иначе его не видно под ним.
		var lift := Vector2.ZERO if _drag_moving else Vector2(0.0, -DRAG_LIFT)
		var tile := _anchor_for(_world_from_screen(_drag_pos + lift) + _grab_offset, size)
		_drag_tile = tile
		var check := Meta.can_place(_drag_decor, tile)
		_drag_ok = bool(check.get("ok", false))
		_drag_reason = tr(String(check.get("reason", "")))
		if _drag_ok and check.zone.has_area():
			if check.active:
				_drag_reason = tr("Бонус активен")
			elif _drag_decor != "counter" and not Meta.service_open() and check.zone.encloses(Rect2i(tile, size)):
				_drag_reason = tr("Сначала поставьте кассу")
			else:
				_drag_reason = tr("Бонус только в выделенной зоне")
	if _ghost != null:
		_ghost.visible = _drag_over_world
		_place_node(_ghost, Rect2i(_drag_tile, size))
		_ghost.modulate = COL_GHOST_OK if _drag_ok else COL_GHOST_BAD
		_set_sprite_outline(_ghost, true)
	_refresh_marks()
	_refresh_bar_hint()


## Призрак — предмет «в руке»: стоит на тайлах, куда встанет, поверх соседей
## по глубине, полупрозрачный; красноватый, если туда нельзя.
func _rebuild_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_free_node(_ghost)
	_ghost = null
	if _drag_decor.is_empty():
		return
	var item: Dictionary = DATA.decor(_drag_decor)
	if item.is_empty():
		return
	_ghost = _make_item(_drag_decor, item)
	_ghost.visible = false
	_ghost.name = "Ghost"
	_item_layer.add_child(_ghost)


func _cancel_drag() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_free_node(_ghost)
	_ghost = null
	var decor_id := _drag_decor
	var was_moving := _drag_moving
	_drag_decor = ""
	_drag_moving = false
	_drag_ok = false
	_drag_over_world = false
	_drag_to_inventory = false
	_drag_reason = ""
	_moved = false
	if was_moving:
		var entry: Dictionary = _item_nodes.get(decor_id, {})
		var node: Variant = entry.get("node")
		if is_instance_valid(node):
			(node as Node2D).visible = true
	if is_instance_valid(_action_row):
		_remove_button.visible = true
		_action_row.visible = not _selected_decor.is_empty()
	_refresh_chips()
	_refresh_marks()
	if is_instance_valid(_bar):
		_refresh_bar_hint()


## Отпустили: над панелью — убрать в инвентарь, над полом — поставить
## (если нельзя, game.gd скажет почему, а предмет останется где был).
func _drop() -> void:
	var decor_id := _drag_decor
	var tile := _drag_tile
	var moving := _drag_moving
	var to_inventory := _drag_to_inventory
	var over_world := _drag_over_world
	var unchanged := moving and Meta.decor_area(decor_id).position == tile
	_cancel_drag()
	if to_inventory:
		decor_remove_requested.emit(decor_id)
		return
	if not over_world:
		return
	if unchanged:
		_select(decor_id)
		return
	decor_place_requested.emit(decor_id, tile)
	if Meta.is_placed(decor_id):
		_select(decor_id)


## Палец с предметом у края видимой области — план сам едет навстречу:
## можно дотащить мебель в дальнюю комнату без отдельной панорамы.
func _process(delta: float) -> void:
	_cat_walk_timer += delta
	if _vibe_cooldown > 0.0:
		_vibe_cooldown = maxf(0.0, _vibe_cooldown - delta)
	if _dialogue_cooldown > 0.0:
		_dialogue_cooldown = maxf(0.0, _dialogue_cooldown - delta)

	# Пошаговое воспроизведение многоходового диалога между двумя котами.
	if visible and not _active_dialogue.is_empty() and not bool(_active_dialogue.get("waiting", false)):
		var gap := float(_active_dialogue.get("gap", 0.0))
		if gap > 0.0:
			gap = maxf(0.0, gap - delta)
			_active_dialogue["gap"] = gap
			if gap <= 0.0:
				_advance_dialogue_turn()
		else:
			var tmr := maxf(0.0, float(_active_dialogue.get("timer", 0.0)) - delta)
			_active_dialogue["timer"] = tmr
			if tmr <= 0.0:
				var turns: Array = _active_dialogue.get("turns", [])
				if int(_active_dialogue.get("index", 0)) >= turns.size():
					_end_dialogue(true)
				else:
					_active_dialogue["gap"] = float(Config.get_value("jev_dialogue_gap_sec"))
					_cat_bubble_time = 0.0
					if _cat_bubble != null:
						_cat_bubble.visible = false

	# Плавающие частицы эмоций котов (♥, ✨, Zzz, ♪, ★).
	for i in range(_fx_particles.size() - 1, -1, -1):
		var fx: Dictionary = _fx_particles[i]
		var lbl := fx.node as Label
		if not is_instance_valid(lbl):
			_fx_particles.remove_at(i)
			continue
		fx.age = float(fx.age) + delta
		var ratio := clampf(float(fx.age) / float(fx.life), 0.0, 1.0)
		lbl.position += (fx.vel as Vector2) * delta
		lbl.modulate.a = 1.0 - ratio * ratio
		if ratio >= 1.0:
			lbl.queue_free()
			_fx_particles.remove_at(i)

	if visible and _cat_bubble_time > 0.0:
		_cat_bubble_time = maxf(0.0, _cat_bubble_time - delta)
		for walker in _cat_walkers:
			if walker.id == _cat_bubble_owner and is_instance_valid(walker.node):
				var sprite := walker.sprite as Sprite2D
				var head_offset: float = sprite.texture.get_height() * CAT_BASE_SCALE.y * _zoom * 0.52
				var pos: Vector2 = _pan + (walker.node as Node2D).position * _zoom + Vector2(-_cat_bubble.size.x * 0.5, -head_offset - _cat_bubble.size.y - 10.0)
				var max_pos := (_viewport_size() - _cat_bubble.size - Vector2(8.0, 8.0)).max(Vector2(8.0, 8.0))
				_cat_bubble.position = pos.clamp(Vector2(8.0, 8.0), max_pos)
				break
		if _cat_bubble_time <= 0.0:
			_cat_bubble.visible = false

	# Запрашиваем решения по одному свободному коту за интервал — плавно и без спама.
	var decision_interval := float(Config.get_value("jev_decision_interval_sec"))
	if visible and not _cat_walkers.is_empty() and _cat_walk_timer >= decision_interval:
		_cat_walk_timer = 0.0
		var n := _cat_walkers.size()
		for offset in range(n):
			var idx := (_cat_decision_cursor + offset) % n
			var w := _cat_walkers[idx]
			if _is_in_dialogue(String(w.id)):
				continue
			if (w.path as Array).is_empty() and float(w.step_t) >= 1.0 and float(w.wait) <= 0.0 and float(w.rest) <= 0.0:
				_cat_decision_cursor = (idx + 1) % n
				w.wait = decision_interval * 1.6
				_request_cat_step(w)
				break

	for walker in _cat_walkers:
		if not is_instance_valid(walker.node) or not is_instance_valid(walker.sprite):
			continue
		var root := walker.node as Node2D
		var sprite := walker.sprite as Sprite2D
		var badge := walker.badge as Label
		walker.anim_phase = float(walker.anim_phase) + delta * 5.0
		if float(walker.pet_cd) > 0.0:
			walker.pet_cd = maxf(0.0, float(walker.pet_cd) - delta)

		# Мягкое покачивание значка «погладь меня».
		if is_instance_valid(badge) and badge.visible:
			badge.position.y = -74.0 + sin(float(walker.anim_phase) * 1.1) * 5.0

		# Подпрыгивание при поглаживании или реакции на мебель.
		var hop_y := 0.0
		if float(walker.hop_timer) > 0.0:
			walker.hop_timer = maxf(0.0, float(walker.hop_timer) - delta)
			hop_y = -absf(sin(float(walker.hop_timer) * PI / 0.22)) * 18.0

		if float(walker.step_t) < 1.0:
			walker.step_t = minf(1.0, float(walker.step_t) + delta / maxf(0.1, float(walker.step_dur)))
			var t := float(walker.step_t)
			var from_v := walker.step_from as Vector2
			var to_v := walker.step_to as Vector2
			walker.tile = from_v.lerp(to_v, t)
			var world_pos := ISO.tile_to_screen(walker.tile.x + 0.5, walker.tile.y + 0.5)
			var walk_bob := -absf(sin(t * PI)) * 9.0
			root.position = world_pos
			root.z_index = 100 + roundi(world_pos.y)
			var screen_dir := ISO.tile_to_screen(to_v.x - from_v.x, to_v.y - from_v.y)
			if absf(screen_dir.x) > 1.0:
				sprite.flip_h = screen_dir.x < 0.0
			sprite.position.y = walk_bob + hop_y
			sprite.rotation = sin(t * PI) * 0.08 * (-1.0 if sprite.flip_h else 1.0)
			sprite.scale = CAT_BASE_SCALE
			if t >= 1.0:
				var path := walker.path as Array
				if not path.is_empty():
					walker.step_from = walker.tile
					walker.step_to = Vector2(path.pop_front())
					walker.step_t = 0.0
				else:
					var partner_id := String(walker.social_partner)
					if not partner_id.is_empty() and _try_start_cat_dialogue(walker, partner_id):
						walker.fx_timer = 0.8
					else:
						walker.rest = _rest_duration(String(walker.activity))
						walker.fx_timer = 0.35
		elif float(walker.rest) > 0.0:
			walker.rest = maxf(0.0, float(walker.rest) - delta)
			var act := String(walker.activity)
			var phase := float(walker.anim_phase)
			match act:
				"nap":
					sprite.scale = Vector2(CAT_BASE_SCALE.x * 1.06, CAT_BASE_SCALE.y * (0.80 + sin(phase * 0.5) * 0.03))
					sprite.rotation = -0.10
					sprite.position.y = 4.0 + hop_y
				"play":
					sprite.scale = CAT_BASE_SCALE
					sprite.rotation = sin(phase * 1.4) * 0.12
					sprite.position.y = -absf(sin(phase * 1.2)) * 12.0 + hop_y
				"socialize":
					sprite.scale = CAT_BASE_SCALE
					sprite.rotation = sin(phase * 0.9) * 0.09
					sprite.position.y = hop_y
				"critique", "inspect":
					sprite.scale = CAT_BASE_SCALE
					sprite.rotation = sin(phase * 0.7) * 0.06
					sprite.position.y = hop_y
				_:
					sprite.scale = Vector2(CAT_BASE_SCALE.x, CAT_BASE_SCALE.y * (0.96 + sin(phase * 0.6) * 0.02))
					sprite.rotation = 0.0
					sprite.position.y = hop_y

			walker.fx_timer = float(walker.fx_timer) - delta
			if float(walker.fx_timer) <= 0.0:
				walker.fx_timer = randf_range(1.4, 2.2)
				match act:
					"nap": _spawn_cat_fx(root, "Zzz", Color("8A7560"), 1)
					"socialize": _spawn_cat_fx(root, "♥", Color("E85D75"), 1)
					"admire": _spawn_cat_fx(root, "✨", Color("E8A838"), 1)
					"play": _spawn_cat_fx(root, "♪", Color("6F9E46"), 1)
					"critique": _spawn_cat_fx(root, "★", Color("E8A838"), 1)
					"beg_treat": _spawn_cat_fx(root, "♪", Color("D97852"), 1)

			if float(walker.rest) <= 0.0:
				sprite.scale = CAT_BASE_SCALE
				sprite.rotation = 0.0
				sprite.position.y = 0.0
				walker.wait = randf_range(
					float(Config.get_value("jev_idle_wait_min_sec")),
					float(Config.get_value("jev_idle_wait_max_sec"))
				)
		else:
			sprite.position.y = hop_y
			sprite.rotation = 0.0
			sprite.scale = CAT_BASE_SCALE
			if float(walker.wait) > 0.0:
				walker.wait = maxf(0.0, float(walker.wait) - delta)
	if visible and not _touches.is_empty() and _overlay_open():
		_cancel_gesture()
	if not visible or _mode != "drag" or _drag_decor.is_empty() or not _moved:
		return
	if _bar_rect().has_point(_drag_pos):
		return
	var view := _view_rect()
	var push := Vector2.ZERO
	if _drag_pos.x < view.position.x + EDGE_PAN_ZONE:
		push.x = 1.0
	elif _drag_pos.x > view.end.x - EDGE_PAN_ZONE:
		push.x = -1.0
	if _drag_pos.y < view.position.y + EDGE_PAN_ZONE:
		push.y = 1.0
	elif _drag_pos.y > view.end.y - EDGE_PAN_ZONE:
		push.y = -1.0
	if push == Vector2.ZERO:
		return
	var before := _pan
	_pan += push * EDGE_PAN_SPEED * delta
	_clamp_view()
	if _pan != before:
		_update_drag()


# --- Выбор предмета -------------------------------------------------------

func _select(decor_id: String) -> void:
	_selected_decor = decor_id
	_remove_button.visible = true
	_action_row.visible = true
	_refresh_item_highlight()
	_refresh_marks()


func _deselect() -> void:
	_selected_decor = ""
	if is_instance_valid(_action_row):
		_action_row.visible = false
	_refresh_item_highlight()
	_refresh_marks()


func _on_remove_pressed() -> void:
	if _selected_decor.is_empty():
		return
	var decor_id := _selected_decor
	_deselect()
	decor_remove_requested.emit(decor_id)


# --- Камера ---------------------------------------------------------------

func _viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _world_from_screen(pos: Vector2) -> Vector2:
	return (pos - _pan) / _zoom


func _update_transform() -> void:
	_world.position = _pan
	_world.scale = Vector2(_zoom, _zoom)


## Прямоугольник плана в мировых координатах (по всем комнатам).
func _plan_bounds() -> Rect2:
	if _cached_plan_bounds.has_area():
		return _cached_plan_bounds
	var min_point := Vector2(INF, INF)
	var max_point := Vector2(-INF, -INF)
	for room in DATA.ROOMS:
		var center: Vector2 = ISO.tile_center(room["tx"], room["ty"], room["w"], room["h"])
		var corners: PackedVector2Array = ISO.diamond(
			room["tx"], room["ty"], room["w"], room["h"]
		)
		for corner in corners:
			var point: Vector2 = center + corner
			min_point = min_point.min(point)
			max_point = max_point.max(point)
	# Плюс то, что выступает за комнаты: плита пола под планом (~0.9 тайла)
	# по краям и задние стены высотой WALL_H сверху.
	var rect := Rect2(min_point, max_point - min_point)
	_cached_plan_bounds = rect.grow_individual(ISO.TILE_W * 0.5, WALL_H + ISO.TILE_H * 0.5,
		ISO.TILE_W * 0.5, ISO.TILE_H * 0.5 + 12.0)
	return _cached_plan_bounds


## Видимая область мира на экране: между верхним рядом кнопок и панелью
## инвентаря, с полями по краям.
func _view_rect() -> Rect2:
	var size := _viewport_size()
	var top := _top_limit() + 16.0
	var bottom := size.y - _bar_height() - 16.0
	return Rect2(16.0, top, size.x - 32.0, maxf(1.0, bottom - top))


## Масштаб «весь план в видимой области».
func _compute_fit_zoom() -> float:
	var span := _plan_bounds().size
	var view := _view_rect().size
	if span.x <= 0.0 or span.y <= 0.0:
		return 1.0
	return clampf(minf(view.x / span.x, view.y / span.y), 0.05, ZOOM_MAX)


## Предел отдаления: чуть дальше полного вида плана.
func _zoom_min() -> float:
	return _fit_zoom * ZOOM_MIN_OF_FIT


## Показать весь план по центру видимой области (открытие, кнопка «Сброс»).
func _fit_view() -> void:
	if _viewport_size().x <= 0.0:
		return
	_fit_zoom = _compute_fit_zoom()
	_zoom = _fit_zoom
	_pan = _view_rect().get_center() - _plan_bounds().get_center() * _zoom
	_update_transform()


## План нельзя увести за видимую область: больше неё — край плана не
## заходит внутрь области, меньше — план стоит по центру.
func _clamp_view() -> void:
	if _viewport_size().x <= 0.0:
		return
	var view := _view_rect()
	var bounds := _plan_bounds()
	var lo := view.end - bounds.end * _zoom
	var hi := view.position - bounds.position * _zoom
	_pan.x = clampf(_pan.x, lo.x, hi.x) if lo.x < hi.x else (lo.x + hi.x) * 0.5
	_pan.y = clampf(_pan.y, lo.y, hi.y) if lo.y < hi.y else (lo.y + hi.y) * 0.5
	_update_transform()


func _zoom_at(focal: Vector2, factor: float) -> void:
	var world_point := _world_from_screen(focal)
	_zoom = clampf(_zoom * factor, _zoom_min(), ZOOM_MAX)
	_pan = focal - world_point * _zoom
	_clamp_view()



# --- Сигналы Meta ---------------------------------------------------------

## Перенос шлёт один сигнал, но поворот со сдвигом и пачка изменений из
## магазина — несколько подряд: обновляем один раз в конце кадра. Пока
## кофейня закрыта — не обновляем вовсе: open() сверит предметы с Meta сам.
func _on_placement_changed(decor_id: String) -> void:
	_queue_rebuild()
	if not visible or decor_id.is_empty():
		return
	if Meta.is_placed(decor_id) and not _cat_walkers.is_empty():
		var active_ids := _active_cat_ids()
		var critic_id := JEV_DIALOGUE.pick_critic_cat(decor_id, active_ids)
		var walker := _find_walker(critic_id)
		if not walker.is_empty():
			var cur := Vector2i(roundi(walker.tile.x), roundi(walker.tile.y))
			_set_walker_destination(walker, _adjacent_walkable(decor_id, cur))
			var zone := CAFE_DATA.assigned_zone(decor_id)
			var area := Meta.decor_area(decor_id)
			var in_zone := zone.has_area() and zone.encloses(area)
			JevCafe.request_decor_reaction(critic_id, decor_id, "placed", {
				"placed_count": Meta.placed_count(),
				"in_bonus_zone": in_zone,
				"recent_lines": walker.recent_lines,
			})
	_request_vibe_update(false)


func _on_decor_changed(_item: Dictionary) -> void:
	_queue_rebuild()


func _on_coins_changed(value: int) -> void:
	if is_instance_valid(_coins_label):
		_coins_label.text = str(value)


func _queue_rebuild() -> void:
	if not visible or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild_now.call_deferred()


func _rebuild_now() -> void:
	_rebuild_queued = false
	if not visible:
		return
	if not _selected_decor.is_empty() and not Meta.is_placed(_selected_decor):
		_deselect()
	_rebuild_items()
	_rebuild_bar()
	_refresh_marks()


func _overlay_open() -> bool:
	for layer in overlays:
		if layer != null and (layer as CanvasLayer).visible:
			return true
	return false
