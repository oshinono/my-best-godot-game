extends PanelContainer

## Карточка кота (scenes/ui/cat_card.tscn): аккуратная альбомная карточка в стиле
## кофейни — слева рамка портрета, справа имя/роль, звёзды редкости, статус,
## выделенный перк бариста, короткая история и кнопка выбора.

signal selected(cat_id: String)

const DATA := preload("res://scripts/data/meta.gd")
const ART := preload("res://scripts/data/art.gd")
const COLOR_TEXT := Color("3E2414")
const COLOR_MUTED := Color("7A563E")


func setup(cat: Dictionary, unlocked: bool, extra := "", selectable := false, is_active := false) -> void:
	var cat_id := String(cat.get("id", ""))
	var rarity := String(cat.get("rarity", "common"))
	var is_rare := rarity != "common"

	if is_active:
		theme_type_variation = &"CatCardRareActive" if (is_rare and unlocked) else &"CatCardActive"
	elif not unlocked:
		theme_type_variation = &"CafeCardMuted"
	else:
		theme_type_variation = &"CatCardRare" if is_rare else &"CatCardNormal"

	var frame := %PortraitFrame as PanelContainer
	if is_active:
		frame.theme_type_variation = &"PortraitSlotSage"
	elif is_rare and unlocked:
		frame.theme_type_variation = &"PortraitSlotGold"
	else:
		frame.theme_type_variation = &"PortraitSlot"

	var cat_name := tr(String(cat.get("name", "")))
	var portrait := %Portrait as TextureRect
	var art := ART.cat_texture(cat_id)
	portrait.texture = art
	portrait.visible = art != null
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Закрытый кот показывается тёплым силуэтом, а не пустым вопросом.
	portrait.modulate = Color.WHITE if unlocked else Color(0.24, 0.15, 0.09, 0.52)
	var letter := %Letter as Label
	letter.visible = art == null
	letter.text = cat_name.left(1) if unlocked else "?"
	letter.add_theme_color_override("font_color", COLOR_TEXT if unlocked else COLOR_MUTED)

	var name_label := %Name as Label
	name_label.text = "%s · %s" % [cat_name, tr(String(cat.get("role", "")))]
	name_label.add_theme_color_override("font_color", COLOR_TEXT if unlocked else COLOR_MUTED)
	(%Stars as Label).text = "★".repeat(DATA.rarity_stars(rarity))

	var status_pill := %StatusPill as PanelContainer
	status_pill.theme_type_variation = &"HoneyPill" if (is_rare and unlocked) else &"CreamPill"
	(%Status as Label).text = "%s · %s%s" % [
		tr(DATA.rarity_name(rarity)),
		tr("В кафе") if unlocked else tr(Meta.cat_status(cat)),
		" · " + extra if not extra.is_empty() else "",
	]

	var perk := DATA.barista_perk(cat_id)
	var perk_pill := %PerkPill as PanelContainer
	perk_pill.visible = not perk.is_empty()
	if perk_pill.visible:
		(%Perk as Label).text = "★ " + tr(DATA.perk_text(perk))

	var story := %Story as Label
	var bio := String(cat.get("story", ""))
	story.text = tr(bio) if not bio.is_empty() else ""
	story.visible = not story.text.is_empty()

	var select_btn := %Select as Button
	select_btn.visible = selectable
	if selectable:
		select_btn.text = tr("Активен") if is_active else tr("Выбрать")
		select_btn.disabled = is_active
		select_btn.theme_type_variation = &"GeneratorButton" if is_active else &"PrimaryButton"
		for conn in select_btn.pressed.get_connections():
			select_btn.pressed.disconnect(conn.callable)
		select_btn.pressed.connect(func() -> void: selected.emit(cat_id))
