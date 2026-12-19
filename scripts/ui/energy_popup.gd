extends "res://scripts/ui/popup_base.gd"

## Экран энергии (scenes/ui/energy_popup.tscn): иллюстрация с кофейной чашкой,
## живая шкала текущей энергии + таймер восстановления + кнопка rewarded-рекламы.

signal rewarded_requested

@onready var _timer_label: Label = %Timer
@onready var _timer_pill: PanelContainer = %TimerPill
@onready var _count_label: Label = %Count
@onready var _bar_fill: ColorRect = %BarFill
@onready var _hint: Label = %Hint
@onready var _limit_badge: Control = %LimitBadge
@onready var _reward_button: Button = %Reward


func _ready() -> void:
	super()
	_reward_button.pressed.connect(func() -> void: rewarded_requested.emit())
	(%Close as Button).pressed.connect(close)
	(%Ticker as Timer).timeout.connect(_refresh)
	_refresh()


func open() -> void:
	super()
	_refresh()


## Текст/доступность кнопки рекламы задаёт game.gd (кэп на сутки — из Config).
func set_reward_state(available: bool, text: String, hint: String) -> void:
	if not is_node_ready():
		await ready
	_reward_button.disabled = not available
	_reward_button.text = text
	_hint.text = hint
	_limit_badge.visible = not hint.is_empty()


func _refresh() -> void:
	if not is_node_ready():
		return
	var cur := Energy.current()
	var cap := maxi(1, int(Config.get_value("energy_max")))
	(%Title as Label).text = tr("Энергия") if cur > 0 else tr("Энергия закончилась")
	_count_label.text = "%d / %d" % [cur, cap]
	var ratio := clampf(float(cur) / float(cap), 0.0, 1.0)
	_bar_fill.anchor_right = ratio
	_bar_fill.color = Color("6F9E46") if Energy.is_full() else Color("E8A838")
	if Energy.is_full():
		_timer_pill.theme_type_variation = &"SageChip"
		_timer_label.add_theme_color_override("font_color", Color("34541C"))
		_timer_label.text = tr("Энергия полная")
		return
	_timer_pill.theme_type_variation = &"HoneyChip"
	_timer_label.add_theme_color_override("font_color", Color("3E2414"))
	var seconds := maxi(0, Energy.seconds_to_next())
	_timer_label.text = tr("До +%d через %d:%02d") % [
		int(Config.get_value("energy_regen_amount")),
		floori(seconds / 60.0), seconds % 60,
	]
