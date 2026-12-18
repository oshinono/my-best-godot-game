extends PanelContainer

## Карточка-штамп дня ежедневной награды (scenes/ui/daily_tile.tscn):
## шапка с номером дня, углублённый слот с иконкой и крупная сумма.
## Пройденные дни помечены шалфейной галочкой, текущий — золотой рамкой.

const COLOR_TEXT := Color("3E2414")
const COLOR_MUTED := Color("7A563E")
const COLOR_SAGE := Color("34541C")

const REWARD_ICONS := {
	"coin": preload("res://assets/ui/theme/icon_coin_main.png"),
	"gem": preload("res://assets/ui/theme/icon_gem_main.png"),
	"energy": preload("res://assets/ui/theme/icon_energy_main.png"),
	"key": preload("res://assets/ui/theme/icon_key.png"),
}


func setup(reward: Dictionary, number: int, today: int, can_claim := true) -> void:
	var caption := %Caption as Label
	var pill := %HeaderPill as PanelContainer
	var slot := %Card as PanelContainer
	var value := %Value as Label
	var icon := %Icon as TextureRect
	var claimed := number < today or (number == today and not can_claim)
	var is_today := number == today

	if is_today and can_claim:
		theme_type_variation = &"CafeCardGold"
		pill.theme_type_variation = &"HoneyPill"
		slot.theme_type_variation = &"PortraitSlotGold"
		caption.text = tr("Сегодня")
		caption.add_theme_color_override("font_color", COLOR_TEXT)
		value.add_theme_color_override("font_color", COLOR_TEXT)
		icon.modulate = Color.WHITE
	elif claimed:
		theme_type_variation = &"CafeCardSage"
		pill.theme_type_variation = &"SagePill"
		slot.theme_type_variation = &"PortraitSlotSage"
		caption.text = "✓ " + (TranslationServer.translate("День %d") % number)
		caption.add_theme_color_override("font_color", COLOR_SAGE)
		value.add_theme_color_override("font_color", COLOR_SAGE)
		icon.modulate = Color(1, 1, 1, 0.72)
	elif is_today:
		theme_type_variation = &"CafeCard"
		pill.theme_type_variation = &"CreamPill"
		slot.theme_type_variation = &"ItemSlot"
		caption.text = tr("Завтра")
		caption.add_theme_color_override("font_color", COLOR_TEXT)
		value.add_theme_color_override("font_color", COLOR_TEXT)
		icon.modulate = Color.WHITE
	else:
		theme_type_variation = &"CafeCardMuted"
		pill.theme_type_variation = &"CreamPill"
		slot.theme_type_variation = &"ItemSlot"
		caption.text = TranslationServer.translate("День %d") % number
		caption.add_theme_color_override("font_color", COLOR_MUTED)
		value.add_theme_color_override("font_color", COLOR_MUTED)
		icon.modulate = Color(1, 1, 1, 0.78)

	var info := _reward_info(reward)
	icon.texture = REWARD_ICONS.get(String(info["icon"]))
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	(%Glyph as Label).visible = icon.texture == null
	(%Glyph as Label).text = "🔑" if reward.has("keys") else "?"
	value.text = "+%s" % String(info["text"])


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
