extends SceneTree
## Проверка живого JevCafe (/v1/systemone через jev.local.cfg или локальный фолбэк)
## и базовой логики кофейни (BFS-обход мебели, поглаживание, бейдж уюта).

var _results := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var jev := root.get_node("JevCafe")
	var meta := root.get_node("Meta")
	print("[check_jev] online_configured=%s" % str(jev.is_online_configured()))

	jev.cat_decision_ready.connect(func(d: Dictionary) -> void: _results["cat"] = d)
	jev.decor_reaction_ready.connect(func(d: Dictionary) -> void: _results["decor"] = d)
	jev.pet_reaction_ready.connect(func(d: Dictionary) -> void: _results["pet"] = d)
	jev.cafe_vibe_ready.connect(func(d: Dictionary) -> void: _results["vibe"] = d)

	# 1. Все 4 типа запросов к Jev System One.
	jev.request_cat_decision("bublik", {
		"placed_ids": ["espresso_machine", "display_case", "sofa", "plant"],
		"peer_ids": ["bublik", "mocha", "flora"],
		"last_spot": "",
		"mood": 2.4,
		"pet_count": 1,
		"recent_lines": [],
	})
	jev.request_decor_reaction("velvet", "sofa", "placed", {
		"placed_count": 4,
		"in_bonus_zone": true,
		"recent_lines": [],
	})
	jev.request_pet_reaction("mocha", {
		"mood": 2.8,
		"favorite_placed": "espresso_machine",
		"peer_id": "bublik",
		"peer_count": 2,
		"recent_lines": [],
	})
	jev.request_cafe_vibe({
		"placed_ids": ["espresso_machine", "display_case", "sofa"],
		"cat_count": 3,
	})

	var waited := 0.0
	while _results.size() < 4 and waited < 15.0:
		await create_timer(0.1).timeout
		waited += 0.1

	assert(_results.size() == 4, "Expected 4 Jev responses, got %d" % _results.size())
	var cat_d: Dictionary = _results["cat"]
	var decor_d: Dictionary = _results["decor"]
	var pet_d: Dictionary = _results["pet"]
	var vibe_d: Dictionary = _results["vibe"]

	print("[check_jev] cat:   source=%s spot=%s act=%s mood=%.2f attn=%s line=%s" % [
		cat_d.source, cat_d.target_spot, cat_d.activity, float(cat_d.mood), str(cat_d.wants_attention), cat_d.line
	])
	print("[check_jev] decor: source=%s react=%s impact=%.2f approves=%s line=%s" % [
		decor_d.source, decor_d.reaction, float(decor_d.cozy_impact), str(decor_d.approves), decor_d.line
	])
	print("[check_jev] pet:   source=%s resp=%s aff=%.2f line=%s" % [
		pet_d.source, pet_d.pet_response, float(pet_d.affection), pet_d.line
	])
	print("[check_jev] vibe:  source=%s cozy=%.2f need=%s tag=%s" % [
		vibe_d.source, float(vibe_d.cozy_score), vibe_d.missing_need, vibe_d.vibe_tag
	])

	assert(not String(cat_d.line).is_empty())
	assert(not String(decor_d.line).is_empty())
	assert(not String(pet_d.line).is_empty())
	assert(float(vibe_d.cozy_score) >= 0.0 and float(vibe_d.cozy_score) <= 4.0)

	# 2. Проверка BFS-обхода мебели в CafeView.
	meta.placed["sofa"] = {"tx": 4, "ty": 5}
	var cafe = load("res://scripts/ui/cafe_view.gd").new()
	root.add_child(cafe)
	cafe.open()
	await process_frame
	var path: Array[Vector2i] = cafe._find_path(Vector2i(3, 5), Vector2i(6, 5))
	assert(not path.is_empty(), "BFS path should exist around sofa")
	for step in path:
		assert(step != Vector2i(4, 5) and step != Vector2i(5, 5), "BFS must not walk through sofa: %s" % str(step))
	assert(is_instance_valid(cafe._vibe_button), "Vibe badge button must exist")
	cafe.close()
	cafe.queue_free()

	print("[check_jev] PASS")
	quit(0)
