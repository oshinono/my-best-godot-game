extends Node

signal decision_ready(cat_id: String, action: String, target: Vector2i, object_id: String, reason: String, line: String)

const FALLBACK := ["Мрр, здесь так уютно!", "Пахнет чем-то вкусным!", "Проверю, что там дальше.", "Это место мне нравится.", "Можно тут немножко посидеть?", "Я присмотрю за кафе!", "Кажется, кто-то звал котика?", "Пойду исследовать уголок.", "Мур! Отличный день для прогулки."]
const ACTIONS := ["wander", "inspect", "sit", "nap", "greet"]

var _http: HTTPRequest
var _pending_cat := ""
var _pending_fallback := ""
var _pending_target := Vector2i.ZERO
var _pending_places: Array = []
var _pending_objects: Array = []
var _busy := false

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_completed)

func decide(cat_id: String, cat_tile: Vector2i, objects: Array, places: Array, personality: String, history: Array) -> void:
	if OS.is_debug_build(): print("[JevCafe] request cat=%s tile=%s objects=%d" % [cat_id, cat_tile, objects.size()])
	if _busy or places.is_empty():
		if OS.is_debug_build(): print("[JevCafe] skipped busy=%s places=%d" % [_busy, places.size()])
		return
	var fallback_place: Dictionary = places.pick_random()
	var fallback_tile := Vector2i(fallback_place.tile.x, fallback_place.tile.y)
	var fallback := tr(String(FALLBACK.pick_random()))
	var base_url := String(ProjectSettings.get_setting("jev/base_url", "")).strip_edges().trim_suffix("/")
	if base_url.is_empty():
		if OS.is_debug_build(): print("[JevCafe] unavailable: jev/base_url empty; local fallback")
		decision_ready.emit(cat_id, "wander", fallback_tile, "", tr("Гуляет по кафе"), fallback)
		return
	_pending_cat = cat_id
	_pending_fallback = fallback
	_pending_target = fallback_tile
	_pending_places = places.duplicate(true)
	_pending_objects = objects.duplicate(true)
	_busy = true
	var headers := PackedStringArray(["Content-Type: application/json"])
	var token := String(ProjectSettings.get_setting("jev/api_key", "")).strip_edges()
	if not token.is_empty():
		headers.append("Authorization: Bearer " + token)
	var payload := {
		"model": String(ProjectSettings.get_setting("jev/model", "oc/jev-1.13-free")),
		"state": JSON.stringify({"task": "Choose one safe cat behavior", "cat_id": cat_id, "personality": personality, "cat_tile": {"x": cat_tile.x, "y": cat_tile.y}, "objects": objects, "available_places": places, "recent_history": history, "allowed_actions": ACTIONS, "rules": "Prefer a nearby suitable object. Return JSON: action, object_id, target_x, target_y, reason, line. Choose only valid available place. line: varied short Russian cat phrase, max 10 words."}),
		"questions": {
			"action": {"type": "string", "enum": ACTIONS, "instructions": "Choose next behavior suitable for the cat and furniture."},
			"object_id": {"type": "string", "instructions": "Exact furniture id from objects, or empty."},
			"target_x": {"type": "number", "instructions": "X coordinate of valid place adjacent to selected object."},
			"target_y": {"type": "number", "instructions": "Y coordinate of valid place adjacent to selected object."},
			"reason": {"type": "string", "instructions": "Short visible reason in Russian."},
			"line": {"type": "string", "instructions": "A fresh short Russian cat line, not repeating recent_history."},
		},
	}
	var error := _http.request(base_url + "/v1/systemone", headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		if OS.is_debug_build(): print("[JevCafe] request start failed error=%s" % error)
		_finish_fallback()

func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if OS.is_debug_build(): print("[JevCafe] response transport=%s http=%d body=%s" % [result, code, body.get_string_from_utf8().left(500)])
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary:
			_finish_decision(parsed)
			return
	_finish_fallback()

func _finish_decision(data: Dictionary) -> void:
	var result: Variant = data.get("answer", data.get("response", data.get("result", data)))
	if result is String:
		result = JSON.parse_string(result)
	if not result is Dictionary:
		_finish_fallback()
		return
	var action := String(result.get("action", "wander"))
	if not ACTIONS.has(action):
		action = "wander"
	var target := Vector2i(int(result.get("target_x", _pending_target.x)), int(result.get("target_y", _pending_target.y)))
	var valid := false
	for place in _pending_places:
		if Vector2i(int(place.tile.x), int(place.tile.y)) == target:
			valid = true
			break
	var object_id := String(result.get("object_id", ""))
	if not object_id.is_empty():
		var object_exists := false
		for obj in _pending_objects:
			if String(obj.get("id", "")) == object_id:
				object_exists = true
				break
		if not object_exists:
			object_id = ""
	if not valid:
		target = _pending_target
	var reason := String(result.get("reason", "Кот решил прогуляться"))
	var line := String(result.get("line", _pending_fallback)).strip_edges().left(120)
	_complete(action, target, object_id, reason, line if not line.is_empty() else _pending_fallback)

func _finish_fallback() -> void:
	if OS.is_debug_build(): print("[JevCafe] unavailable/error; use local fallback")
	_complete("wander", _pending_target, "", "Пошёл гулять", _pending_fallback)

func _complete(action: String, target: Vector2i, object_id: String, reason: String, line: String) -> void:
	var cat_id := _pending_cat
	if OS.is_debug_build(): print("[JevCafe] decision cat=%s action=%s target=%s line=%s" % [cat_id, action, target, line])
	_busy = false
	_pending_cat = ""
	_pending_fallback = ""
	_pending_places.clear()
	_pending_objects.clear()
	decision_ready.emit(cat_id, action, target, object_id, reason, line)
