extends Control

const SAFE := preload("res://scripts/ui/safe_area.gd")

@onready var _progress: ProgressBar = %Progress
@onready var _status: Label = %Status
@onready var _logo: Control = $Logo
@onready var _footer: Control = $FooterPlaque

func _ready() -> void:
	_status.text = tr("Загружаем кофейню…")
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	_load_game()

func _apply_safe_area() -> void:
	var ins := SAFE.insets()
	_logo.offset_top = ins.y
	_logo.offset_bottom = ins.y
	_footer.offset_bottom = -ins.w
	_footer.offset_top = -ins.w

func _load_game() -> void:
	var path := "res://scenes/game.tscn"
	var err := ResourceLoader.load_threaded_request(path, "PackedScene")
	if err != OK:
		_status.text = TranslationServer.translate("Не удалось загрузить игру (%d)") % err
		push_error(_status.text)
		return
	var states := [0.0]
	while true:
		var status := ResourceLoader.load_threaded_get_status(path, states)
		_progress.value = states[0] * 100.0
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_status.text = tr("Ошибка загрузки игры")
			push_error(_status.text)
			return
		await get_tree().process_frame
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null:
		_status.text = tr("Ошибка загрузки игры")
		push_error(_status.text)
		return
	_progress.value = 100
	await get_tree().process_frame
	if get_tree().change_scene_to_packed(scene) != OK:
		_status.text = tr("Ошибка загрузки игры")
