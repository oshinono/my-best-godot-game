extends "res://scripts/ui/popup_base.gd"

## Панель разработчика (доступна только при Config.is_dev_mode()).
## Валюты, проверки интеграций, продажа всего поля и сброс с подтверждением.

signal dev_grant_requested(kind: String, amount: int)
signal technospike_action(action: String)
signal sell_all_requested
signal reset_requested

var _armed: Button


func _ready() -> void:
	super()
	(%Close as Button).pressed.connect(close)
	(%AddEnergy as Button).pressed.connect(func() -> void: dev_grant_requested.emit("energy", 100))
	(%AddCoins as Button).pressed.connect(func() -> void: dev_grant_requested.emit("coins", 1000))
	(%AddGems as Button).pressed.connect(func() -> void: dev_grant_requested.emit("gems", 100))

	var tech := {
		%Rewarded: "rewarded",
		%Interstitial: "interstitial",
		%Consent: "consent",
		%Restore: "restore",
	}
	for button: Button in tech:
		var action: String = tech[button]
		button.pressed.connect(func() -> void: technospike_action.emit(action))

	%SellAll.pressed.connect(_confirm.bind(%SellAll, sell_all_requested))
	%Reset.pressed.connect(_confirm.bind(%Reset, reset_requested))

func open() -> void:
	if not Config.is_dev_mode():
		return
	_disarm()
	super()

func _confirm(button: Button, action: Signal) -> void:
	if not visible or not Config.is_dev_mode():
		return
	var confirmed := button == _armed
	_disarm()
	if confirmed:
		action.emit()
	else:
		_armed = button
		button.text = tr("Подтвердить")

func _disarm() -> void:
	_armed = null
	%Reset.text = tr("Сброс")
	%SellAll.text = tr("Продать всё")
