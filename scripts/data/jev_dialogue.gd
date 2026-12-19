extends RefCounted
## Профили котов, описания декора для Jev System One и локализованный банк реплик.
## Все строки-шаблоны проходят через TranslationServer.translate() до подстановки %s.

## Английские профили характеров котов для контекста Jev (модель точнее оценивает краткие traits).
const CAT_PROFILES := {
	"mocha": {
		"en": "Mocha, warm head barista cat who loves espresso aroma, coffee bar, and welcoming guests",
		"favorites": ["espresso_machine", "counter", "round_table", "fireplace"],
	},
	"latte": {
		"en": "Latte, nimble cheerful waiter cat who patrols tables, greets friends, and keeps service brisk",
		"favorites": ["counter", "round_table", "terrace_table", "chair"],
	},
	"bublik": {
		"en": "Bublik, cozy early-bird baker cat obsessed with warm ovens, pastries, and sweet displays",
		"favorites": ["oven", "display_case", "prep_table", "fridge"],
	},
	"tiramisu": {
		"en": "Tiramisu, loyal regular guest cat who adores soft seating, warm light, and quiet coffee breaks",
		"favorites": ["sofa", "armchair", "round_table", "floor_lamp"],
	},
	"espresso": {
		"en": "Espresso, perfectionist senior barista cat who inspects coffee gear and judges brew quality",
		"favorites": ["espresso_machine", "counter", "prep_table", "shelf"],
	},
	"choco": {
		"en": "Choco, artistic pastry chef cat drawn to dessert cases, neat shelves, and sweet inspirations",
		"favorites": ["display_case", "prep_table", "oven", "fridge"],
	},
	"mimi": {
		"en": "Mimi, sharp-eyed cafe critic cat who evaluates decor balance, ambiance, and gives star ratings",
		"favorites": ["display_case", "fireplace", "bookshelf", "fountain"],
	},
	"flora": {
		"en": "Flora, gentle gardener cat who tends potted plants, flower beds, trees, and the koi fountain",
		"favorites": ["plant", "planter", "flower_bed", "fountain", "tree", "bush"],
	},
	"caramel": {
		"en": "Caramel, joyful master baker cat radiating sweet warmth, playful around kitchens and rugs",
		"favorites": ["oven", "display_case", "rug", "fireplace"],
	},
	"mochi": {
		"en": "Mochi, soft picky taster cat who seeks plush cushions, sweet treats, and gentle petting",
		"favorites": ["sofa", "rug", "display_case", "armchair"],
	},
	"velvet": {
		"en": "Velvet, noble coziness inspector cat who tests sofas, fireplaces, rugs, and lighting",
		"favorites": ["sofa", "armchair", "rug", "fireplace", "floor_lamp", "bench"],
	},
	"star": {
		"en": "Star, legendary celebrity cat who admires grand decor, fountains, and basks in attention",
		"favorites": ["fountain", "fireplace", "sofa", "umbrella", "bookshelf"],
	},
	"saffron": {
		"en": "Saffron, rare golden collector cat who loves sunny spots, shimmering decor, and playful mischief",
		"favorites": ["fountain", "floor_lamp", "rug", "umbrella", "flower_bed"],
	},
}

## Краткие смысловые описания мебели для criteria в Jev choice.
const DECOR_CRITERIA := {
	"sofa": "Plush window sofa: soft velvet cushions, prime napping and lounging spot",
	"armchair": "Cozy armchair: snug seat for curling up and watching the cafe",
	"round_table": "Round cafe table: social hub for guests sipping coffee",
	"chair": "Wooden cafe chair: simple guest seat near tables",
	"rug": "Fluffy woven rug: warm soft floor spot to stretch and roll on",
	"bookshelf": "Wooden bookshelf: quiet intellectual nook smelling of paper",
	"counter": "Main bar counter: bustling heart of the cafe where orders happen",
	"fireplace": "Crackling fireplace: glowing warmth and peak coziness",
	"floor_lamp": "Warm floor lamp: golden pool of cozy evening light",
	"plant": "Potted indoor plant: fresh leafy greenery to sniff",
	"espresso_machine": "Espresso machine: rich roasted coffee aroma and gentle steam",
	"display_case": "Glass pastry display case: tempting cakes, croissants, and eclairs",
	"fridge": "Cafe fridge: cool humming box hiding milk and cream",
	"prep_table": "Kitchen prep table: workspace dusted with flour and cinnamon",
	"oven": "Baking oven: radiating heavenly scent of fresh warm buns",
	"shelf": "Storage shelf: tidy jars of coffee beans and syrups",
	"terrace_table": "Terrace table: breezy outdoor-vibe coffee spot",
	"umbrella": "Striped terrace umbrella: shady resort mood spot",
	"wicker_chair": "Wicker terrace chair: woven sunny lounging seat",
	"planter": "Flower planter box: colorful fragrant blossoms",
	"flower_bed": "Daisy flower bed: bright blooming garden patch",
	"bench": "Garden bench: peaceful perch for watching the room",
	"fountain": "Koi fish fountain: rippling water and mesmerizing shimmering fish",
	"tree": "Indoor-garden tree: leafy shade and rustling branches",
	"bush": "Decorative garden bush: lush green hiding spot",
}

## Категории декора (для оценки баланса зала и выбора профильного кота).
const DECOR_CATEGORIES := {
	"seating": ["sofa", "armchair", "round_table", "chair", "wicker_chair", "bench", "terrace_table"],
	"coffee_bar": ["counter", "espresso_machine", "shelf", "fridge"],
	"desserts": ["display_case", "oven", "prep_table"],
	"plants": ["plant", "planter", "flower_bed", "fountain", "tree", "bush"],
	"lighting": ["fireplace", "floor_lamp", "rug", "bookshelf", "umbrella"],
}

## Приоритетные коты, которые первыми бегут оценивать новую мебель по категории.
const CATEGORY_CRITICS := {
	"seating": ["velvet", "tiramisu", "mochi", "mimi"],
	"coffee_bar": ["mocha", "espresso", "latte", "mimi"],
	"desserts": ["bublik", "choco", "caramel", "mochi"],
	"plants": ["flora", "saffron", "star", "mimi"],
	"lighting": ["velvet", "mimi", "star", "saffron"],
}

## Реплики по активности и интонации (с подстановкой названия мебели %s, если рядом объект).
const SPOT_LINES := {
	"nap": [
		"У %s так тепло, что лапки сами сворачиваются...",
		"Мрр... пять минут дрёмы рядом с «%s».",
		"Идеальный уголок у «%s» для кошачьего сна!",
	],
	"inspect": [
		"Проверяю «%s» — всё на высшем уровне!",
		"Хм, «%s» стоит просто идеально.",
		"Инспекция «%s» пройдена на пять лапок!",
	],
	"admire": [
		"«%s» делает нашу кофейню волшебной!",
		"Обожаю смотреть на «%s» — сплошной уют.",
		"Красота! «%s» здесь как родное.",
	],
	"play": [
		"Ура! Вокруг «%s» так весело прыгать!",
		"Догони меня у «%s», мяу!",
		"Немного кошачьих шалостей рядом с «%s»!",
	],
	"critique": [
		"«%s» — смелый выбор! Ставлю твёрдую пятёрку.",
		"Записываю в лапку: «%s» добавляет шарма!",
		"Неплохо, но рядом с «%s» ещё уютнее будет с декором.",
	],
	"beg_treat": [
		"У «%s» так вкусно пахнет... угостишь котика?",
		"Мяу! Возле «%s» просыпается аппетит!",
		"Один маленький круассанчик у «%s» не помешает...",
	],
}

## Реплики при общении с другим котом (подстановка имени кота %s).
const SOCIAL_LINES := [
	"Привет, %s! Как дела в кофейне?",
	"Мур, %s, пойдём проверим зал вместе!",
	"%s, сегодня гости особенно довольны!",
	"Помурчим минутку, %s?",
]

## Многоходовые диалоги между двумя котами: a — инициатор, b — собеседник.
## Первые две реплики обращаются по имени (%s), дальше идёт живое продолжение темы.
const DIALOGUE_THREADS := {
	"coffee_aroma": [
		{"speaker": "a", "text": "Привет, %s! Чувствуешь, какой сегодня аромат эспрессо?"},
		{"speaker": "b", "text": "Мрр, %s, да! Гости прямо расцветают у стойки."},
		{"speaker": "a", "text": "Ещё бы — мы стараемся для каждого!"},
		{"speaker": "b", "text": "Пойдём потом проверим, не остыл ли кофе, %s!"},
	],
	"pastries": [
		{"speaker": "a", "text": "%s, признавайся, ты тоже слышишь запах круассанов?"},
		{"speaker": "b", "text": "Ой, %s, у меня от него усы дрожат!"},
		{"speaker": "a", "text": "Может, нам перепадёт кусочек за хорошую работу?"},
		{"speaker": "b", "text": "Мур-мяу, ради этого стоит помурлыкать погромче!"},
	],
	"cozy_spot": [
		{"speaker": "a", "text": "Мур, %s! Как тебе наш зал сегодня?"},
		{"speaker": "b", "text": "Очень уютно, %s! Прямо хочется свернуться клубочком."},
		{"speaker": "a", "text": "Я уже присмотрел тёплое местечко для дрёмы."},
		{"speaker": "b", "text": "Зови меня тоже — вместе спать теплее!"},
	],
	"guests_gossip": [
		{"speaker": "a", "text": "%s, видел, как гости сегодня улыбались?"},
		{"speaker": "b", "text": "Ага, %s! Один даже погладил меня за ушком."},
		{"speaker": "a", "text": "Везёт! Я тоже пойду собирать комплименты."},
		{"speaker": "b", "text": "Давай вместе — вдвоём мы неотразимы!"},
	],
	"playful_chase": [
		{"speaker": "a", "text": "Эй, %s! Поймаем вон того солнечного зайчика?"},
		{"speaker": "b", "text": "Хе-хе, %s, ты же знаешь, что я быстрее!"},
		{"speaker": "a", "text": "Ну это мы ещё посмотрим, мяу!"},
		{"speaker": "b", "text": "Чур, кто первый — тот занимает лучший диван!"},
	],
	"cafe_plans": [
		{"speaker": "a", "text": "%s, пойдём проверим зал вместе?"},
		{"speaker": "b", "text": "С радостью, %s! Мне кажется, кофейня стала ещё краше."},
		{"speaker": "a", "text": "Точно! Скоро к нам будет очередь до самого угла."},
		{"speaker": "b", "text": "Мрр, мы справимся — лучшая команда котиков!"},
	],
}

## Свободные реплики (без конкретного предмета), сгруппированные по интонации.
const TONE_LINES := {
	"cozy": [
		"Мрр, сегодня в кафе особенно уютно!",
		"Солнечный зайчик на полу — моё любимое место.",
		"Пахнет корицей и тёплым молоком...",
	],
	"hungry": [
		"Кажется, в духовке созрел свежий круассан!",
		"Мяу, кто-то только что сварил эспрессо?",
		"От аромата выпечки усы сами шевелятся!",
	],
	"proud": [
		"Наша кофейня становится лучшей на улице!",
		"Я присматриваю за порядком — всё блестит!",
		"Гости точно запомнят это место!",
	],
	"playful": [
		"Поймаю-ка я этот солнечный лучик!",
		"Мур-мяу! Настроение бегать и мурлыкать!",
		"Если погладить меня — принесу удачу!",
	],
	"curious": [
		"Интересно, что нового появится в зале?",
		"Пойду проверю каждый уголок кофейни!",
		"Что там слышно у входа? Пора разведать.",
	],
	"picky": [
		"Уютно, но можно добавить ещё пару штрихов.",
		"Мой вердикт: кофейня растёт на глазах!",
		"Хороший вкус — я это сразу чувствую лапками.",
	],
	"affectionate": [
		"Погладишь меня? Я сегодня очень ласковый!",
		"Мррр... так рад видеть тебя в кофейне!",
		"За ушком почеши — и я замурчу на весь зал!",
	],
}

## Реплики мгновенной реакции на установку/перестановку мебели (%s — название предмета).
const DECOR_REACTION_LINES := {
	"delighted": [
		"Ого, «%s»! Это просто мечта котика!",
		"Восторг! «%s» мгновенно преобразило зал!",
		"Мур-ура! «%s» здесь смотрится потрясающе!",
	],
	"cozy_approved": [
		"Инспекция одобряет «%s» — 10 из 10 по уюту!",
		"«%s» встало как влитое. Очень уютно!",
		"Отличная перестановка! «%s» радует глаз.",
	],
	"curious": [
		"О, новенькое «%s»! Надо срочно обнюхать!",
		"Хм, «%s» на новом месте — интересный ход!",
		"Подойду поближе рассмотреть «%s»...",
	],
	"picky_tip": [
		"«%s» симпатично, но можно попробовать подвинуть ближе к центру.",
		"Неплохое место для «%s», ещё бы уютную пару рядом!",
		"Интересный акцент с «%s» — посмотрим, как оценят гости.",
	],
	"playful": [
		"Класс! Теперь вокруг «%s» можно устроить догонялки!",
		"Мяу! «%s» — моя новая любимая точка в зале!",
		"Попробую первым занять место у «%s»!",
	],
}

## Реплики при поглаживании кота.
const PET_REACTION_LINES := {
	"purr_bliss": [
		"Мрррр... прямо за ушком! Блаженство!",
		"О да, мур-мур-мур... не останавливайся!",
		"От твоих поглаживаний в кафе становится теплее!",
	],
	"happy_hop": [
		"Мяу! Спасибо, это подняло мне настроение!",
		"Уии! Лови кошачье сердечко!",
		"Мур! Я готов встречать новых гостей!",
	],
	"show_favorite": [
		"Пойдём покажу своё любимое место — «%s»!",
		"Обожаю «%s» — посмотри, как там уютно!",
	],
	"call_friend": [
		"Эй, %s, иди сюда — тут гладят котиков!",
		"%s, скорей сюда, тут раздают ласку!",
	],
}

## Советы кота, какой категории мебели не хватает (для missing_need и ask_decor).
const NEED_TIPS := {
	"seating": "Гостям не хватает мягкого дивана или столика, чтобы посидеть подольше!",
	"coffee_bar": "Для настоящего аромата кофейни пригодится кофемашина или барная стойка!",
	"desserts": "Витрина с десертами или тёплая печь сделают зал ещё вкуснее!",
	"plants": "Немного зелени или цветов оживят нашу кофейню!",
	"lighting": "Тёплый торшер, ковёр или камин добавят магического уюта!",
	"none": "В нашей кофейне есть всё для идеального уюта — гости в восторге!",
}

## Короткие титулы атмосферы кофейни (vibe_tag).
const VIBE_TITLES := {
	"quiet_morning": "Тихое утро",
	"warm_aroma": "Тёплый аромат",
	"sweet_haven": "Сладкий уголок",
	"garden_oasis": "Цветочный оазис",
	"grand_bistro": "Гранд-кофейня",
}

## Подписи уровней уюта (cozy_score 0..4).
const COZY_LEVEL_LABELS := [
	"Скромное начало",
	"Домашний уголок",
	"Уютная кофейня",
	"Очаровательный зал",
	"Кофейня мечты",
]


static func cat_profile_en(cat_id: String, fallback_role: String = "curious cat") -> String:
	var entry: Dictionary = CAT_PROFILES.get(cat_id, {})
	if entry.has("en"):
		return String(entry["en"])
	return "%s (%s)" % [cat_id, fallback_role]


static func cat_favorites(cat_id: String) -> Array:
	var entry: Dictionary = CAT_PROFILES.get(cat_id, {})
	return entry.get("favorites", [])


static func decor_criterion(decor_id: String, fallback_name: String = "") -> String:
	if DECOR_CRITERIA.has(decor_id):
		return String(DECOR_CRITERIA[decor_id])
	return fallback_name if not fallback_name.is_empty() else decor_id


static func decor_category(decor_id: String) -> String:
	for cat_name in DECOR_CATEGORIES:
		if (DECOR_CATEGORIES[cat_name] as Array).has(decor_id):
			return String(cat_name)
	return "lighting"


static func pick_critic_cat(decor_id: String, active_cat_ids: Array) -> String:
	if active_cat_ids.is_empty():
		return ""
	var cat_name := decor_category(decor_id)
	var preferred: Array = CATEGORY_CRITICS.get(cat_name, [])
	for pref_id in preferred:
		if active_cat_ids.has(pref_id):
			return String(pref_id)
	for cid in active_cat_ids:
		if cat_favorites(String(cid)).has(decor_id):
			return String(cid)
	return String(active_cat_ids[0])


static func pick_spot_line(
	activity: String, tone: String, decor_name: String, peer_name: String, recent: Array
) -> String:
	if activity == "socialize" and not peer_name.is_empty():
		return _pick_formatted(SOCIAL_LINES, [peer_name], recent)
	if not decor_name.is_empty() and SPOT_LINES.has(activity):
		return _pick_formatted(SPOT_LINES[activity], [decor_name], recent)
	var pool: Array = TONE_LINES.get(tone, TONE_LINES["cozy"])
	return _pick_plain(pool, recent)


static func pick_decor_reaction_line(reaction: String, decor_name: String, recent: Array) -> String:
	var pool: Array = DECOR_REACTION_LINES.get(reaction, DECOR_REACTION_LINES["cozy_approved"])
	return _pick_formatted(pool, [decor_name], recent)


static func pick_pet_line(
	pet_response: String, fav_decor_name: String, peer_name: String, missing_need: String, recent: Array
) -> String:
	if pet_response == "show_favorite" and not fav_decor_name.is_empty():
		return _pick_formatted(PET_REACTION_LINES["show_favorite"], [fav_decor_name], recent)
	if pet_response == "call_friend" and not peer_name.is_empty():
		return _pick_formatted(PET_REACTION_LINES["call_friend"], [peer_name], recent)
	if pet_response == "ask_decor":
		return need_tip(missing_need)
	var pool: Array = PET_REACTION_LINES.get(pet_response, PET_REACTION_LINES["purr_bliss"])
	return _pick_plain(pool, recent)


static func build_dialogue_turns(topic: String, name_a: String, name_b: String) -> Array[Dictionary]:
	var script: Array = DIALOGUE_THREADS.get(topic, DIALOGUE_THREADS["cozy_spot"])
	var out: Array[Dictionary] = []
	for step in script:
		var speaker := String(step.get("speaker", "a"))
		var listener_name := name_b if speaker == "a" else name_a
		var tmpl := String(TranslationServer.translate(String(step.get("text", ""))))
		var text: String = (tmpl % listener_name) if tmpl.contains("%s") else tmpl
		out.append({"speaker": speaker, "text": text})
	return out


static func need_tip(missing_need: String) -> String:
	var key := String(NEED_TIPS.get(missing_need, NEED_TIPS["none"]))
	return TranslationServer.translate(key)


static func vibe_title(vibe_tag: String) -> String:
	var key := String(VIBE_TITLES.get(vibe_tag, VIBE_TITLES["quiet_morning"]))
	return TranslationServer.translate(key)


static func cozy_level_label(score: float) -> String:
	var idx := clampi(roundi(score), 0, COZY_LEVEL_LABELS.size() - 1)
	return TranslationServer.translate(String(COZY_LEVEL_LABELS[idx]))


static func _pick_plain(pool: Array, recent: Array) -> String:
	var translated: Array[String] = []
	for key in pool:
		translated.append(TranslationServer.translate(String(key)))
	return _pick_unseen(translated, recent)


static func _pick_formatted(pool: Array, args: Array, recent: Array) -> String:
	var translated: Array[String] = []
	for key in pool:
		var tmpl := TranslationServer.translate(String(key))
		translated.append(tmpl % args if args.size() > 1 else tmpl % args[0])
	return _pick_unseen(translated, recent)


static func _pick_unseen(candidates: Array[String], recent: Array) -> String:
	if candidates.is_empty():
		return ""
	var fresh: Array[String] = []
	for line in candidates:
		if not recent.has(line):
			fresh.append(line)
	var source := fresh if not fresh.is_empty() else candidates
	return source[randi() % source.size()]
