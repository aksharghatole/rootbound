extends SceneTree
## Proves hazard identity and damage continue identically after a save/reload boundary.

var failures: int = 0


func _init() -> void:
	_test_event_sequence_survives_reload()
	if failures == 0:
		print("PASS: test_hazard_resume (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)


func _test_event_sequence_survives_reload() -> void:
	var save_manager: Node = load("res://autoload/SaveManager.gd").new()
	var events: EventSystem = EventSystem.new()
	var uninterrupted_state: GameState = GameState.new()
	uninterrupted_state.rng_seed = 771923
	uninterrupted_state.hp = 30
	var uninterrupted_rng: RNG = RNG.new(uninterrupted_state.rng_seed)

	# Resolve several seasons before saving, matching GameManager's persisted RNG boundary.
	for season in range(1, 6):
		var event: Dictionary = events.pick_event(season, uninterrupted_rng)
		uninterrupted_state.hp -= events.compute_damage(event, uninterrupted_state)
		uninterrupted_state.season = season + 1
		uninterrupted_state.rng_state = uninterrupted_rng.get_state()

	var restored: GameState = save_manager.deserialize(save_manager.serialize(uninterrupted_state))
	if restored == null:
		_fail("saved run should restore before comparing future hazards")
		save_manager.free()
		return

	var resumed_rng: RNG = RNG.new(restored.rng_seed)
	resumed_rng.set_state(restored.rng_state)
	for season in range(6, 13):
		var expected_event: Dictionary = events.pick_event(season, uninterrupted_rng)
		var actual_event: Dictionary = events.pick_event(season, resumed_rng)
		if expected_event.get("id", "") != actual_event.get("id", ""):
			_fail("season %d hazard ID changed after reload" % season)
			break
		var expected_damage: int = events.compute_damage(expected_event, uninterrupted_state)
		var actual_damage: int = events.compute_damage(actual_event, restored)
		if expected_damage != actual_damage:
			_fail("season %d hazard damage changed after reload" % season)
			break
		uninterrupted_state.hp = maxi(0, uninterrupted_state.hp - expected_damage)
		restored.hp = maxi(0, restored.hp - actual_damage)
		uninterrupted_state.rng_state = uninterrupted_rng.get_state()
		restored.rng_state = resumed_rng.get_state()
		if uninterrupted_state.hp != restored.hp:
			_fail("season %d final health diverged after reload" % season)
			break

	save_manager.free()


func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	failures += 1
