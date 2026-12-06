extends VBoxContainer

## Плитка дня ежедневной награды (scenes/ui/daily_tile.tscn): подпись дня,
## карточка арта — иконка награды в окне, значение на жёлтой плашке.
## Пройденные дни приглушены, текущий подписан акцентом.

const COLOR_ACCENT := Color("C05621")
## Иконки наград — те же PNG темы, что у HUD и тостов. У сундука арта нет.
const REWARD_ICONS := {
	"coin": preload("res://assets/ui/theme/icon_coin_main.png"),
	"gem": preload("res://assets/ui/theme/icon_gem_main.png"),
	"energy": preload("res://assets/ui/theme/icon_energy_main.png"),
}


func setup(reward: Dictionary, number: int, today: int, can_claim := true) -> void:
	var caption := %Caption as Label
	if number == today:
		caption.text = tr("Сегодня" if can_claim else "Завтра")
		if can_claim:
			caption.add_theme_color_override("font_color", COLOR_ACCENT)
	else:
		caption.text = TranslationServer.translate("День %d") % number
	if number < today:
		(%Card as Control).modulate = Color(1, 1, 1, 0.55)

	var info := _reward_info(reward)
	var icon := %Icon as TextureRect
	icon.texture = REWARD_ICONS.get(String(info["icon"]))
	# Сундук без PNG: вместо иконки — «?» (сюрприз).
	(%Glyph as Label).visible = icon.texture == null
	(%Glyph as Label).text = "🔑" if reward.has("keys") else "?"
	(%Value as Label).text = String(info["text"])


## Награда → id иконки (REWARD_ICONS) и подпись.
static func _reward_info(reward: Dictionary) -> Dictionary:
	if reward.has("keys"):
		return {"icon": "key", "text": str(int(reward["keys"]))}
	if reward.has("coins"):
		return {"icon": "coin", "text": str(int(reward.get("coins", 0)))}
	if reward.has("gems"):
		return {"icon": "gem", "text": str(int(reward.get("gems", 0)))}
	if reward.has("energy"):
		return {"icon": "energy", "text": str(int(reward.get("energy", 0)))}
	return {"icon": "", "text": ""}
