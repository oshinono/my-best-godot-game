extends PanelContainer

## Карточка кота (scenes/ui/cat_card.tscn): слот слева под портрет, справа имя,
## редкость, история и (в Меню → Коты) выбор активного бариста.

signal selected(cat_id: String)

const DATA := preload("res://scripts/data/meta.gd")
const ART := preload("res://scripts/data/art.gd")
const COLOR_TEXT := Color("4A3A2E")
const COLOR_MUTED := Color("8A7566")


## `extra` — короткая пометка в строке статуса (например, шанс выпадения).
## `selectable` / `is_active` — переключение активного бариста прямо в списке котов.
func setup(cat: Dictionary, unlocked: bool, extra := "", selectable := false, is_active := false) -> void:
	var cat_id := String(cat.get("id", ""))
	var rarity := String(cat.get("rarity", "common"))
	var is_rare := rarity != "common"

	var style := StyleBoxFlat.new()
	style.bg_color = Color("FFEBB5") if (is_rare and unlocked) else Color("FFF6E8")
	style.border_color = Color("5FA868") if is_active else (Color("D99B26") if (is_rare and unlocked) else Color("D6C0A5"))
	style.set_border_width_all(3 if is_active else 2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 116.0
	style.content_margin_top = 14.0
	style.content_margin_right = 18.0
	style.content_margin_bottom = 14.0
	add_theme_stylebox_override("panel", style)

	var cat_name := tr(String(cat.get("name", "")))
	var portrait := %Portrait as TextureRect
	var art := ART.cat_texture(cat_id) if unlocked else null
	portrait.texture = art
	portrait.visible = art != null
	var letter := %Letter as Label
	letter.visible = art == null
	letter.text = cat_name.left(1) if unlocked else "?"
	var name_label := %Name as Label
	name_label.text = "%s · %s" % [cat_name, tr(String(cat.get("role", "")))]
	name_label.add_theme_color_override("font_color", COLOR_TEXT if unlocked else COLOR_MUTED)
	(%Stars as Label).text = "★".repeat(DATA.rarity_stars(rarity))
	(%Status as Label).text = "%s · %s%s" % [
		tr(DATA.rarity_name(rarity)), tr("В кафе") if unlocked else Meta.cat_status(cat),
		" · " + extra if not extra.is_empty() else "",
	]
	var story := %Story as Label
	var perk := DATA.barista_perk(cat_id)
	var parts := PackedStringArray()
	if not perk.is_empty():
		parts.append("★ " + tr(DATA.perk_text(perk)))
	var bio := String(cat.get("story", ""))
	if not bio.is_empty():
		parts.append(tr(bio))
	story.text = "
".join(parts)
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
