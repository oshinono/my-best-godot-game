extends Node
## AI-директор живой кофейни на базе Jev System One (`POST /v1/systemone`).
##
## Jev не генерирует текст, а за один быстрый запрос оценивает контекст по
## типизированным примитивам `choice`, `score` и `noul`. Все реплики собираются
## локально через JevDialogue с учётом характера кота, выбранного объекта и
## локализации. При пустом `base_url` (релиз/оффлайн/CI) работает локальный
## эвристический мозг с тем же контрактом сигналов.

signal cat_decision_ready(decision: Dictionary)
signal decor_reaction_ready(reaction: Dictionary)
signal pet_reaction_ready(reaction: Dictionary)
signal cafe_vibe_ready(vibe: Dictionary)
signal cat_dialogue_ready(dialogue: Dictionary)

const DIALOGUE := preload("res://scripts/data/jev_dialogue.gd")
const CAFE_DATA := preload("res://scripts/data/meta.gd")

const LOCAL_CFG_PATH := "res://jev.local.cfg"
const DEFAULT_MODEL := "oc/jev-1.13-free"
const MAX_QUEUE := 8

const ACTIVITY_CRITERIA := {
	"nap": "Curl up and take a cozy nap near a warm or soft spot",
	"inspect": "Sniff and carefully inspect furniture or coffee equipment",
	"admire": "Sit calmly and admire the cozy ambiance of the cafe",
	"play": "Bounce playfully, chase sunbeams, or frisk around the room",
	"socialize": "Walk up to another cat nearby to greet and purr together",
	"critique": "Evaluate the cafe layout and decor quality like a sharp critic",
	"beg_treat": "Hover near pastries or coffee hoping for a tasty treat",
}

const TONE_CRITERIA := {
	"cozy": "Warm, relaxed, sleepy contentment",
	"hungry": "Tempted by aroma of pastries, buns, or warm milk",
	"proud": "Proud of how nice and busy the cafe is becoming",
	"playful": "Mischievous, energetic, ready to play",
	"curious": "Inquisitive, exploring new corners and details",
	"picky": "Discerning critic noticing what is great or missing",
	"affectionate": "Sweet, loving, eager for head scratches from the player",
}

const DECOR_REACTION_CRITERIA := {
	"delighted": "Overjoyed because this decor matches the cat's favorite taste",
	"cozy_approved": "Satisfied inspector approval of a cozy, well-placed item",
	"curious": "Intrigued by a new or moved item and eager to sniff it",
	"picky_tip": "Politely critical, appreciating it but suggesting room to improve",
	"playful": "Excited to play and hop around the newly placed item",
}

const PET_RESPONSE_CRITERIA := {
	"purr_bliss": "Deep blissful purring in place, melting from affection",
	"happy_hop": "Energetic joyful hop with hearts and cheerful meow",
	"show_favorite": "Proudly lead the player toward the cat's favorite furniture in the cafe",
	"ask_decor": "Politely hint at a category of furniture the cafe is still missing",
	"call_friend": "Call another cat in the cafe to come join the petting session",
}

const NEED_CRITERIA := {
	"seating": "Needs more guest seating like sofas, chairs, or tables",
	"coffee_bar": "Needs coffee bar essentials like counter or espresso machine",
	"desserts": "Needs bakery items like display case, oven, or prep table",
	"plants": "Needs greenery like potted plants, planters, flower bed, or fountain",
	"lighting": "Needs cozy accents like floor lamp, rug, fireplace, or bookshelf",
	"none": "Cafe already has a rich, well-rounded mix of furniture",
}

const VIBE_CRITERIA := {
	"quiet_morning": "Minimalist peaceful morning cafe just starting out",
	"warm_aroma": "Classic cozy coffeehouse focused on espresso and warm seating",
	"sweet_haven": "Tempting bakery cafe filled with dessert displays and ovens",
	"garden_oasis": "Lush botanical cat cafe full of plants, flowers, or fountain",
	"grand_bistro": "Luxurious fully decorated dream cafe with balanced zones",
}

const DIALOGUE_TOPIC_CRITERIA := {
	"coffee_aroma": "Chatting warmly about fresh espresso aroma and happy coffee bar guests",
	"pastries": "Playfully craving warm croissants and sweet pastries from the kitchen",
	"cozy_spot": "Admiring how cozy the cafe feels and picking a warm napping spot together",
	"guests_gossip": "Happily sharing stories about smiling guests and ear scratches",
	"playful_chase": "Teasing each other to chase sunbeams and race to the best sofa",
	"cafe_plans": "Inspecting the cafe together as a proud team dreaming of more guests",
}

const MOOD_SCALE := ["bored", "calm", "content", "happy", "blissful"]
const COZY_SCALE := ["empty", "modest", "homely", "charming", "dream_cafe"]
const IMPACT_SCALE := ["cluttered", "plain", "nice", "cozy", "magical"]
const AFFECTION_SCALE := ["shy", "calm", "warm", "loving", "ecstatic"]

var _http: HTTPRequest
var _busy := false
var _active_job: Dictionary = {}
var _queue: Array[Dictionary] = []

var _base_url := ""
var _api_key := ""
var _model := DEFAULT_MODEL
var _last_vibe: Dictionary = {
	"cozy_score": 1.5,
	"missing_need": "seating",
	"vibe_tag": "quiet_morning",
	"source": "local",
}


func _ready() -> void:
	_load_connection_settings()
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_completed)


func reload_settings() -> void:
	_load_connection_settings()


func is_online_configured() -> bool:
	return not _base_url.is_empty()


func last_vibe() -> Dictionary:
	return _last_vibe.duplicate(true)


## Запрос следующего поведения кота в кофейне.
func request_cat_decision(cat_id: String, context: Dictionary) -> void:
	var job := {
		"kind": "cat_decision",
		"key": "cat:" + cat_id,
		"cat_id": cat_id,
		"context": context.duplicate(true),
		"priority": false,
	}
	_enqueue(job)


## Мгновенная реакция кота на установку или перестановку мебели.
func request_decor_reaction(
	cat_id: String, decor_id: String, action_kind: String, context: Dictionary
) -> void:
	var job := {
		"kind": "decor_reaction",
		"key": "decor:" + decor_id,
		"cat_id": cat_id,
		"decor_id": decor_id,
		"action_kind": action_kind,
		"context": context.duplicate(true),
		"priority": true,
	}
	_enqueue(job)


## Мгновенная реакция кота на поглаживание игроком.
func request_pet_reaction(cat_id: String, context: Dictionary) -> void:
	var job := {
		"kind": "pet_reaction",
		"key": "pet:" + cat_id,
		"cat_id": cat_id,
		"context": context.duplicate(true),
		"priority": true,
	}
	_enqueue(job)


## Оценка общей атмосферы и «индекса уюта» кофейни.
func request_cafe_vibe(context: Dictionary) -> void:
	var job := {
		"kind": "cafe_vibe",
		"key": "vibe",
		"context": context.duplicate(true),
		"priority": false,
	}
	_enqueue(job)


## Многоходовый диалог между двумя встретившимися котами.
func request_cat_dialogue(cat_a: String, cat_b: String, context: Dictionary) -> void:
	var job := {
		"kind": "cat_dialogue",
		"key": "dialogue:" + cat_a + ":" + cat_b,
		"cat_a": cat_a,
		"cat_b": cat_b,
		"context": context.duplicate(true),
		"priority": true,
	}
	_enqueue(job)


# --- Настройки подключения ------------------------------------------------

func _load_connection_settings() -> void:
	_base_url = ""
	_api_key = ""
	_model = ""

	# 1. Локальный git-ignored конфиг для dev-тестов (например, 9router).
	if OS.is_debug_build() and FileAccess.file_exists(LOCAL_CFG_PATH):
		var cfg := ConfigFile.new()
		if cfg.load(LOCAL_CFG_PATH) == OK:
			_base_url = String(cfg.get_value("jev", "base_url", "")).strip_edges().trim_suffix("/")
			_api_key = String(cfg.get_value("jev", "api_key", "")).strip_edges()
			_model = String(cfg.get_value("jev", "model", "")).strip_edges()

	# 2. Переменные окружения (удобно для CLI и автоматических прогонов).
	var env_url := OS.get_environment("JEV_BASE_URL").strip_edges().trim_suffix("/")
	var env_key := OS.get_environment("JEV_API_KEY").strip_edges()
	var env_model := OS.get_environment("JEV_MODEL").strip_edges()
	if not env_url.is_empty():
		_base_url = env_url
	if not env_key.is_empty():
		_api_key = env_key
	if not env_model.is_empty():
		_model = env_model

	# 3. ProjectSettings как запасной источник (в репо пустой, заполняется в CI при экспорте).
	if _base_url.is_empty():
		_base_url = String(ProjectSettings.get_setting("jev/base_url", "")).strip_edges().trim_suffix("/")
	if _api_key.is_empty():
		_api_key = String(ProjectSettings.get_setting("jev/api_key", "")).strip_edges()
	if _model.is_empty():
		_model = String(ProjectSettings.get_setting("jev/model", "")).strip_edges()

	if _model.is_empty():
		_model = DEFAULT_MODEL


# --- Очередь и отправка ---------------------------------------------------

func _enqueue(job: Dictionary) -> void:
	if _base_url.is_empty():
		_emit_local_fallback(job)
		return

	# Дедупликация: заменяем старый невыполненный запрос с тем же ключом.
	var key := String(job.get("key", ""))
	for i in range(_queue.size() - 1, -1, -1):
		if String(_queue[i].get("key", "")) == key:
			_queue.remove_at(i)

	if bool(job.get("priority", false)):
		_queue.push_front(job)
	else:
		_queue.append(job)

	while _queue.size() > MAX_QUEUE:
		_queue.pop_back()

	if not _busy:
		_pump_queue()


func _pump_queue() -> void:
	if _busy or _queue.is_empty():
		return
	_active_job = _queue.pop_front()
	_busy = true

	var payload := _build_payload(_active_job)
	if payload.is_empty():
		var job := _active_job
		_active_job = {}
		_busy = false
		_emit_local_fallback(job)
		_pump_queue()
		return

	var headers := PackedStringArray(["Content-Type: application/json"])
	if not _api_key.is_empty():
		headers.append("Authorization: Bearer " + _api_key)

	var err := _http.request(
		_base_url + "/v1/systemone", headers, HTTPClient.METHOD_POST, JSON.stringify(payload)
	)
	if err != OK:
		if OS.is_debug_build():
			print("[JevCafe] request start failed err=%d kind=%s" % [err, _active_job.get("kind", "")])
		var job := _active_job
		_active_job = {}
		_busy = false
		_emit_local_fallback(job)
		_pump_queue()


func _on_completed(
	result: int, code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	var job := _active_job
	_active_job = {}
	_busy = false

	var handled := false
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary and (parsed as Dictionary).has("answers"):
			var answers: Variant = (parsed as Dictionary).get("answers", {})
			if answers is Dictionary and not (answers as Dictionary).is_empty():
				_handle_answers(job, answers as Dictionary)
				handled = true

	if not handled:
		if OS.is_debug_build():
			print("[JevCafe] fallback kind=%s result=%d http=%d" % [job.get("kind", ""), result, code])
		_emit_local_fallback(job)

	_pump_queue()


# --- Сборка System One payload --------------------------------------------

func _build_payload(job: Dictionary) -> Dictionary:
	var kind := String(job.get("kind", ""))
	match kind:
		"cat_decision":
			return _build_cat_decision_payload(job)
		"decor_reaction":
			return _build_decor_reaction_payload(job)
		"pet_reaction":
			return _build_pet_reaction_payload(job)
		"cafe_vibe":
			return _build_cafe_vibe_payload(job)
		"cat_dialogue":
			return _build_cat_dialogue_payload(job)
	return {}


func _build_cat_decision_payload(job: Dictionary) -> Dictionary:
	var cat_id := String(job.get("cat_id", ""))
	var ctx: Dictionary = job.get("context", {})
	var placed: Array = ctx.get("placed_ids", [])
	var peers: Array = ctx.get("peer_ids", [])
	var last_spot := String(ctx.get("last_spot", ""))
	var mood_prev := float(ctx.get("mood", 2.0))
	var recent_pets := int(ctx.get("pet_count", 0))

	var spot_criteria := {}
	for decor_id in placed:
		var did := String(decor_id)
		spot_criteria[did] = DIALOGUE.decor_criterion(did)
	for peer_id in peers:
		var pid := String(peer_id)
		if pid != cat_id:
			spot_criteria["peer_" + pid] = "Walk up to fellow cat %s to socialize" % DIALOGUE.cat_profile_en(pid)
	spot_criteria["sunny_window"] = "Warm sunlit floor patch near the cafe windows"
	spot_criteria["stroll_floor"] = "Open cafe floor for a relaxed stroll and people-watching"

	var state := "Cat profile: %s. Current mood: %.1f/4. Pets received: %d. Previous spot: %s. Total furniture placed: %d. Cafe vibe: %s (cozy %.1f/4). Choose natural, varied in-character next behavior." % [
		DIALOGUE.cat_profile_en(cat_id),
		mood_prev,
		recent_pets,
		last_spot if not last_spot.is_empty() else "none",
		placed.size(),
		String(_last_vibe.get("vibe_tag", "quiet_morning")),
		float(_last_vibe.get("cozy_score", 1.5)),
	]

	var activity_criteria := ACTIVITY_CRITERIA.duplicate()
	if peers.size() <= 1:
		activity_criteria.erase("socialize")

	return {
		"model": _model,
		"state": state,
		"questions": {
			"target_spot": {"type": "choice", "criteria": spot_criteria},
			"activity": {"type": "choice", "criteria": activity_criteria},
			"mood": {"type": "score", "criteria": MOOD_SCALE},
			"reaction_tone": {"type": "choice", "criteria": TONE_CRITERIA},
			"wants_attention": {
				"type": "noul",
				"instructions": "Does this cat want the player to pet or notice them right now?",
			},
		},
	}


func _build_decor_reaction_payload(job: Dictionary) -> Dictionary:
	var cat_id := String(job.get("cat_id", ""))
	var decor_id := String(job.get("decor_id", ""))
	var action_kind := String(job.get("action_kind", "placed"))
	var ctx: Dictionary = job.get("context", {})
	var placed_count := int(ctx.get("placed_count", 1))
	var in_bonus_zone := bool(ctx.get("in_bonus_zone", false))
	var is_fav := DIALOGUE.cat_favorites(cat_id).has(decor_id)

	var state := "Player just %s furniture '%s' (%s). Responding cat: %s. Is this one of the cat's favorite items: %s. Placed in optimal bonus zone: %s. Total furniture in cafe: %d." % [
		action_kind,
		decor_id,
		DIALOGUE.decor_criterion(decor_id),
		DIALOGUE.cat_profile_en(cat_id),
		"yes" if is_fav else "no",
		"yes" if in_bonus_zone else "no",
		placed_count,
	]

	return {
		"model": _model,
		"state": state,
		"questions": {
			"reaction": {"type": "choice", "criteria": DECOR_REACTION_CRITERIA},
			"cozy_impact": {"type": "score", "criteria": IMPACT_SCALE},
			"approves": {
				"type": "noul",
				"instructions": "Does this cat genuinely approve of this furniture placement?",
			},
		},
	}


func _build_pet_reaction_payload(job: Dictionary) -> Dictionary:
	var cat_id := String(job.get("cat_id", ""))
	var ctx: Dictionary = job.get("context", {})
	var mood_prev := float(ctx.get("mood", 2.0))
	var has_fav := not String(ctx.get("favorite_placed", "")).is_empty()
	var has_peers := int(ctx.get("peer_count", 0)) > 0
	var missing_need := String(_last_vibe.get("missing_need", "none"))

	var response_criteria := PET_RESPONSE_CRITERIA.duplicate()
	if not has_fav:
		response_criteria.erase("show_favorite")
	if not has_peers:
		response_criteria.erase("call_friend")
	if missing_need == "none":
		response_criteria.erase("ask_decor")

	var state := "Player just gently petted cat: %s. Cat mood before pet: %.1f/4. Favorite furniture present: %s. Other cats nearby: %s. Cafe missing category: %s." % [
		DIALOGUE.cat_profile_en(cat_id),
		mood_prev,
		"yes" if has_fav else "no",
		"yes" if has_peers else "no",
		missing_need,
	]

	return {
		"model": _model,
		"state": state,
		"questions": {
			"pet_response": {"type": "choice", "criteria": response_criteria},
			"affection": {"type": "score", "criteria": AFFECTION_SCALE},
			"wants_more": {
				"type": "noul",
				"instructions": "Does the cat still want even more petting after this?",
			},
		},
	}


func _build_cafe_vibe_payload(job: Dictionary) -> Dictionary:
	var ctx: Dictionary = job.get("context", {})
	var placed: Array = ctx.get("placed_ids", [])
	var cat_count := int(ctx.get("cat_count", 1))
	var counts := {"seating": 0, "coffee_bar": 0, "desserts": 0, "plants": 0, "lighting": 0}
	var names: Array[String] = []
	for did in placed:
		var s := String(did)
		names.append(s)
		var cat_name := DIALOGUE.decor_category(s)
		counts[cat_name] = int(counts.get(cat_name, 0)) + 1

	var state := "Evaluate cozy cat cafe interior. Cats living here: %d. Furniture count: %d (%s). Category breakdown: seating=%d, coffee_bar=%d, desserts=%d, plants=%d, lighting=%d." % [
		cat_count,
		placed.size(),
		", ".join(names) if not names.is_empty() else "none yet",
		counts["seating"],
		counts["coffee_bar"],
		counts["desserts"],
		counts["plants"],
		counts["lighting"],
	]

	return {
		"model": _model,
		"state": state,
		"questions": {
			"cozy_score": {"type": "score", "criteria": COZY_SCALE},
			"missing_need": {"type": "choice", "criteria": NEED_CRITERIA},
			"vibe_tag": {"type": "choice", "criteria": VIBE_CRITERIA},
		},
	}


func _build_cat_dialogue_payload(job: Dictionary) -> Dictionary:
	var cat_a := String(job.get("cat_a", ""))
	var cat_b := String(job.get("cat_b", ""))
	var ctx: Dictionary = job.get("context", {})
	var mood_a := float(ctx.get("mood_a", 2.2))
	var mood_b := float(ctx.get("mood_b", 2.2))
	var recent_topics: Array = ctx.get("recent_topics", [])
	var topic_criteria := DIALOGUE_TOPIC_CRITERIA.duplicate()
	if recent_topics.size() < topic_criteria.size():
		for rt in recent_topics:
			topic_criteria.erase(String(rt))

	var state := "Two cats just met in the cafe to chat. Initiator: %s (mood %.1f/4). Partner: %s (mood %.1f/4). Cafe vibe: %s (cozy %.1f/4). Choose the most natural conversation topic for these two." % [
		DIALOGUE.cat_profile_en(cat_a),
		mood_a,
		DIALOGUE.cat_profile_en(cat_b),
		mood_b,
		String(_last_vibe.get("vibe_tag", "quiet_morning")),
		float(_last_vibe.get("cozy_score", 1.5)),
	]

	return {
		"model": _model,
		"state": state,
		"questions": {
			"topic": {"type": "choice", "criteria": topic_criteria},
			"chemistry": {"type": "score", "criteria": AFFECTION_SCALE},
		},
	}


# --- Разбор ответов Jev ---------------------------------------------------

func _handle_answers(job: Dictionary, answers: Dictionary) -> void:
	var kind := String(job.get("kind", ""))
	var ctx: Dictionary = job.get("context", {})
	match kind:
		"cat_decision":
			_finish_cat_decision(job, ctx, answers)
		"decor_reaction":
			_finish_decor_reaction(job, ctx, answers)
		"pet_reaction":
			_finish_pet_reaction(job, ctx, answers)
		"cafe_vibe":
			_finish_cafe_vibe(answers)
		"cat_dialogue":
			_finish_cat_dialogue(job, ctx, answers)


func _finish_cat_decision(job: Dictionary, ctx: Dictionary, answers: Dictionary) -> void:
	var cat_id := String(job.get("cat_id", ""))
	var last_spot := String(ctx.get("last_spot", ""))
	var recent_lines: Array = ctx.get("recent_lines", [])

	var target_spot := _pick_varied_choice(answers.get("target_spot", {}), last_spot, "stroll_floor")
	var activity := _extract_choice(answers.get("activity", {}), "admire")
	var tone := _extract_choice(answers.get("reaction_tone", {}), "cozy")
	var mood := clampf(_extract_score(answers.get("mood", {}), 2.2), 0.0, 4.0)
	var attention_prob := _extract_noul(answers.get("wants_attention", {}), 0.25)
	var threshold := float(Config.get_value("jev_attention_threshold"))

	var peer_id := ""
	var decor_id := ""
	if target_spot.begins_with("peer_"):
		peer_id = target_spot.trim_prefix("peer_")
		activity = "socialize"
	elif target_spot != "sunny_window" and target_spot != "stroll_floor":
		decor_id = target_spot

	var decor_name := _localized_decor_name(decor_id)
	var peer_name := _localized_cat_name(peer_id)
	var line := DIALOGUE.pick_spot_line(activity, tone, decor_name, peer_name, recent_lines)

	var decision := {
		"cat_id": cat_id,
		"target_spot": target_spot,
		"decor_id": decor_id,
		"peer_id": peer_id,
		"activity": activity,
		"mood": mood,
		"tone": tone,
		"wants_attention": attention_prob >= threshold,
		"attention_prob": attention_prob,
		"line": line,
		"source": "jev",
	}
	if OS.is_debug_build():
		print("[JevCafe] decision(jev) cat=%s spot=%s act=%s mood=%.2f attn=%.2f" % [
			cat_id, target_spot, activity, mood, attention_prob
		])
	cat_decision_ready.emit(decision)


func _finish_decor_reaction(job: Dictionary, ctx: Dictionary, answers: Dictionary) -> void:
	var cat_id := String(job.get("cat_id", ""))
	var decor_id := String(job.get("decor_id", ""))
	var recent_lines: Array = ctx.get("recent_lines", [])

	var reaction := _extract_choice(answers.get("reaction", {}), "cozy_approved")
	var cozy_impact := clampf(_extract_score(answers.get("cozy_impact", {}), 2.5), 0.0, 4.0)
	var approves_prob := _extract_noul(answers.get("approves", {}), 0.8)
	var decor_name := _localized_decor_name(decor_id)
	var line := DIALOGUE.pick_decor_reaction_line(reaction, decor_name, recent_lines)

	var out := {
		"cat_id": cat_id,
		"decor_id": decor_id,
		"reaction": reaction,
		"cozy_impact": cozy_impact,
		"approves": approves_prob >= 0.45,
		"approves_prob": approves_prob,
		"line": line,
		"source": "jev",
	}
	if OS.is_debug_build():
		print("[JevCafe] decor(jev) cat=%s decor=%s react=%s impact=%.2f approves=%.2f" % [
			cat_id, decor_id, reaction, cozy_impact, approves_prob
		])
	decor_reaction_ready.emit(out)


func _finish_pet_reaction(job: Dictionary, ctx: Dictionary, answers: Dictionary) -> void:
	var cat_id := String(job.get("cat_id", ""))
	var recent_lines: Array = ctx.get("recent_lines", [])
	var fav_decor := String(ctx.get("favorite_placed", ""))
	var peer_id := String(ctx.get("peer_id", ""))
	var missing_need := String(_last_vibe.get("missing_need", "none"))

	var pet_response := _extract_choice(answers.get("pet_response", {}), "purr_bliss")
	var affection := clampf(_extract_score(answers.get("affection", {}), 3.0), 0.0, 4.0)
	var wants_more := _extract_noul(answers.get("wants_more", {}), 0.3) >= 0.6

	var line := DIALOGUE.pick_pet_line(
		pet_response,
		_localized_decor_name(fav_decor),
		_localized_cat_name(peer_id),
		missing_need,
		recent_lines
	)

	var out := {
		"cat_id": cat_id,
		"pet_response": pet_response,
		"affection": affection,
		"wants_more": wants_more,
		"favorite_decor": fav_decor,
		"peer_id": peer_id,
		"line": line,
		"source": "jev",
	}
	if OS.is_debug_build():
		print("[JevCafe] pet(jev) cat=%s resp=%s aff=%.2f more=%s" % [
			cat_id, pet_response, affection, str(wants_more)
		])
	pet_reaction_ready.emit(out)


func _finish_cafe_vibe(answers: Dictionary) -> void:
	var cozy_score := clampf(_extract_score(answers.get("cozy_score", {}), 2.0), 0.0, 4.0)
	var missing_need := _extract_choice(answers.get("missing_need", {}), "none")
	var vibe_tag := _extract_choice(answers.get("vibe_tag", {}), "quiet_morning")

	_last_vibe = {
		"cozy_score": cozy_score,
		"missing_need": missing_need,
		"vibe_tag": vibe_tag,
		"source": "jev",
	}
	if OS.is_debug_build():
		print("[JevCafe] vibe(jev) cozy=%.2f need=%s tag=%s" % [cozy_score, missing_need, vibe_tag])
	cafe_vibe_ready.emit(_last_vibe.duplicate(true))


func _finish_cat_dialogue(job: Dictionary, ctx: Dictionary, answers: Dictionary) -> void:
	var cat_a := String(job.get("cat_a", ""))
	var cat_b := String(job.get("cat_b", ""))
	var recent_topics: Array = ctx.get("recent_topics", [])
	var avoid := String(recent_topics.back()) if not recent_topics.is_empty() else ""
	var topic := _pick_varied_choice(answers.get("topic", {}), avoid, "cozy_spot")
	var chemistry := clampf(_extract_score(answers.get("chemistry", {}), 3.0), 0.5, 4.0)
	var turns := DIALOGUE.build_dialogue_turns(
		topic, _localized_cat_name(cat_a), _localized_cat_name(cat_b)
	)
	var out := {
		"cat_a": cat_a,
		"cat_b": cat_b,
		"topic": topic,
		"chemistry": chemistry,
		"turns": turns,
		"source": "jev",
	}
	if OS.is_debug_build():
		print("[JevCafe] dialogue(jev) %s<->%s topic=%s chem=%.2f" % [cat_a, cat_b, topic, chemistry])
	cat_dialogue_ready.emit(out)


# --- Локальный эвристический мозг (оффлайн / CI / фолбэк) -----------------

func _emit_local_fallback(job: Dictionary) -> void:
	var kind := String(job.get("kind", ""))
	var ctx: Dictionary = job.get("context", {})
	match kind:
		"cat_decision":
			_local_cat_decision(String(job.get("cat_id", "")), ctx)
		"decor_reaction":
			_local_decor_reaction(String(job.get("cat_id", "")), String(job.get("decor_id", "")), ctx)
		"pet_reaction":
			_local_pet_reaction(String(job.get("cat_id", "")), ctx)
		"cafe_vibe":
			_local_cafe_vibe(ctx)
		"cat_dialogue":
			_local_cat_dialogue(String(job.get("cat_a", "")), String(job.get("cat_b", "")), ctx)


func _local_cat_decision(cat_id: String, ctx: Dictionary) -> void:
	var placed: Array = ctx.get("placed_ids", [])
	var peers: Array = ctx.get("peer_ids", [])
	var last_spot := String(ctx.get("last_spot", ""))
	var recent_lines: Array = ctx.get("recent_lines", [])
	var favs := DIALOGUE.cat_favorites(cat_id)

	var target_spot := "stroll_floor"
	var decor_id := ""
	var peer_id := ""
	var activity := "admire"
	var tone := "cozy"

	# Ищем любимую мебель, не повторяя прошлую точку.
	var fav_candidates: Array[String] = []
	for did in placed:
		var s := String(did)
		if favs.has(s) and s != last_spot:
			fav_candidates.append(s)

	if not fav_candidates.is_empty() and randf() < 0.72:
		decor_id = fav_candidates[randi() % fav_candidates.size()]
		target_spot = decor_id
		activity = ["nap", "inspect", "admire", "beg_treat"][randi() % 4]
	elif peers.size() > 1 and randf() < 0.28:
		var others: Array[String] = []
		for pid in peers:
			if String(pid) != cat_id:
				others.append(String(pid))
		if not others.is_empty():
			peer_id = others[randi() % others.size()]
			target_spot = "peer_" + peer_id
			activity = "socialize"
			tone = "affectionate"
	elif not placed.is_empty():
		var alt: Array[String] = []
		for did in placed:
			if String(did) != last_spot:
				alt.append(String(did))
		decor_id = alt[randi() % alt.size()] if not alt.is_empty() else String(placed[0])
		target_spot = decor_id
		activity = ["inspect", "admire", "play", "critique"][randi() % 4]
	else:
		target_spot = "sunny_window" if randf() < 0.5 else "stroll_floor"
		activity = "play" if randf() < 0.4 else "admire"
		tone = "curious"

	var mood := clampf(1.8 + minf(float(placed.size()) * 0.25, 1.8) + randf_range(-0.3, 0.4), 0.5, 4.0)
	var attention_prob := 0.65 if randf() < 0.28 else 0.22
	var line := DIALOGUE.pick_spot_line(
		activity, tone, _localized_decor_name(decor_id), _localized_cat_name(peer_id), recent_lines
	)
	cat_decision_ready.emit({
		"cat_id": cat_id,
		"target_spot": target_spot,
		"decor_id": decor_id,
		"peer_id": peer_id,
		"activity": activity,
		"mood": mood,
		"tone": tone,
		"wants_attention": attention_prob >= float(Config.get_value("jev_attention_threshold")),
		"attention_prob": attention_prob,
		"line": line,
		"source": "local",
	})


func _local_decor_reaction(cat_id: String, decor_id: String, ctx: Dictionary) -> void:
	var recent_lines: Array = ctx.get("recent_lines", [])
	var is_fav := DIALOGUE.cat_favorites(cat_id).has(decor_id)
	var reaction := "delighted" if is_fav else "cozy_approved"
	var impact := 3.6 if is_fav else 2.8
	var line := DIALOGUE.pick_decor_reaction_line(
		reaction, _localized_decor_name(decor_id), recent_lines
	)
	decor_reaction_ready.emit({
		"cat_id": cat_id,
		"decor_id": decor_id,
		"reaction": reaction,
		"cozy_impact": impact,
		"approves": true,
		"approves_prob": 0.9 if is_fav else 0.75,
		"line": line,
		"source": "local",
	})


func _local_pet_reaction(cat_id: String, ctx: Dictionary) -> void:
	var recent_lines: Array = ctx.get("recent_lines", [])
	var fav_decor := String(ctx.get("favorite_placed", ""))
	var peer_id := String(ctx.get("peer_id", ""))
	var missing_need := String(_last_vibe.get("missing_need", "none"))
	var pool: Array[String] = ["purr_bliss", "happy_hop"]
	if not fav_decor.is_empty():
		pool.append("show_favorite")
	if not peer_id.is_empty():
		pool.append("call_friend")
	if missing_need != "none":
		pool.append("ask_decor")
	var resp := pool[randi() % pool.size()]
	var line := DIALOGUE.pick_pet_line(
		resp, _localized_decor_name(fav_decor), _localized_cat_name(peer_id), missing_need, recent_lines
	)
	pet_reaction_ready.emit({
		"cat_id": cat_id,
		"pet_response": resp,
		"affection": 3.4,
		"wants_more": false,
		"favorite_decor": fav_decor,
		"peer_id": peer_id,
		"line": line,
		"source": "local",
	})


func _local_cafe_vibe(ctx: Dictionary) -> void:
	var placed: Array = ctx.get("placed_ids", [])
	var counts := {"seating": 0, "coffee_bar": 0, "desserts": 0, "plants": 0, "lighting": 0}
	for did in placed:
		var cat_name := DIALOGUE.decor_category(String(did))
		counts[cat_name] = int(counts.get(cat_name, 0)) + 1

	var missing := "none"
	for need in ["seating", "coffee_bar", "desserts", "plants", "lighting"]:
		if int(counts[need]) == 0:
			missing = need
			break

	var cozy := clampf(float(placed.size()) * 0.42, 0.4, 4.0)
	var tag := "quiet_morning"
	if placed.size() >= 10:
		tag = "grand_bistro"
	elif int(counts["plants"]) >= 2:
		tag = "garden_oasis"
	elif int(counts["desserts"]) >= 2:
		tag = "sweet_haven"
	elif int(counts["coffee_bar"]) >= 1:
		tag = "warm_aroma"

	_last_vibe = {
		"cozy_score": cozy,
		"missing_need": missing,
		"vibe_tag": tag,
		"source": "local",
	}
	cafe_vibe_ready.emit(_last_vibe.duplicate(true))


func _local_cat_dialogue(cat_a: String, cat_b: String, ctx: Dictionary) -> void:
	var recent_topics: Array = ctx.get("recent_topics", [])
	var pool: Array[String] = []
	for key in DIALOGUE_TOPIC_CRITERIA:
		var s := String(key)
		if not recent_topics.has(s):
			pool.append(s)
	if pool.is_empty():
		for key in DIALOGUE_TOPIC_CRITERIA:
			pool.append(String(key))
	var topic := pool[randi() % pool.size()]
	var turns := DIALOGUE.build_dialogue_turns(
		topic, _localized_cat_name(cat_a), _localized_cat_name(cat_b)
	)
	cat_dialogue_ready.emit({
		"cat_a": cat_a,
		"cat_b": cat_b,
		"topic": topic,
		"chemistry": randf_range(2.6, 3.8),
		"turns": turns,
		"source": "local",
	})


# --- Утилиты разбора System One -------------------------------------------

static func _extract_choice(entry: Variant, fallback: String) -> String:
	if entry is Dictionary:
		var c := String((entry as Dictionary).get("choice", ""))
		if not c.is_empty():
			return c
	return fallback


static func _pick_varied_choice(entry: Variant, avoid: String, fallback: String) -> String:
	var primary := _extract_choice(entry, fallback)
	if avoid.is_empty() or primary != avoid or not (entry is Dictionary):
		return primary
	var probs: Variant = (entry as Dictionary).get("probabilities", {})
	if not (probs is Dictionary):
		return primary
	# Если кот уже был у этой точки, берём второй лучший вариант с вероятностью >= 0.15.
	var best_alt := ""
	var best_p := 0.15
	for k in (probs as Dictionary):
		var key := String(k)
		if key == avoid:
			continue
		var p := float((probs as Dictionary)[k])
		if p > best_p:
			best_p = p
			best_alt = key
	return best_alt if not best_alt.is_empty() else primary


static func _extract_score(entry: Variant, fallback: float) -> float:
	if entry is Dictionary and (entry as Dictionary).has("score"):
		return float((entry as Dictionary)["score"])
	return fallback


static func _extract_noul(entry: Variant, fallback: float) -> float:
	if entry is Dictionary and (entry as Dictionary).has("noul"):
		return float((entry as Dictionary)["noul"])
	return fallback


static func _localized_decor_name(decor_id: String) -> String:
	if decor_id.is_empty():
		return ""
	var item := CAFE_DATA.decor(decor_id)
	return TranslationServer.translate(CAFE_DATA.decor_short(item)) if not item.is_empty() else decor_id


static func _localized_cat_name(cat_id: String) -> String:
	if cat_id.is_empty():
		return ""
	var item := CAFE_DATA.cat(cat_id)
	return TranslationServer.translate(String(item.get("name", cat_id))) if not item.is_empty() else cat_id
