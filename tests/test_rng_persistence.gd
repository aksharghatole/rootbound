extends SceneTree
## Regression coverage for preserving deterministic RNG progress in saved runs.

var failures: int = 0


func _init() -> void:
	_test_round_trip_preserves_rng_sequence()
	_test_legacy_save_reconstructs_initial_rng_state()
	_test_corrupt_rng_state_is_rejected()

	if failures == 0:
		print("PASS: test_rng_persistence (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)


func _test_round_trip_preserves_rng_sequence() -> void:
	var save_manager: Node = load("res://autoload/SaveManager.gd").new()
	var state: GameState = GameState.new()
	state.rng_seed = 928374
	var uninterrupted: RNG = RNG.new(state.rng_seed)
	for i in range(17):
		uninterrupted.next_int(100000)
	state.rng_state = uninterrupted.get_state()

	var payload: Dictionary = save_manager.serialize(state)
	var restored: GameState = save_manager.deserialize(payload)
	if restored == null:
		_fail("valid saved state should deserialize")
		save_manager.free()
		return

	var resumed: RNG = RNG.new(restored.rng_seed)
	resumed.set_state(restored.rng_state)
	for i in range(24):
		var expected: int = uninterrupted.next_int(100000)
		var actual: int = resumed.next_int(100000)
		if actual != expected:
			_fail("save/reload changed RNG output at continuation step %d" % i)
			break
	save_manager.free()


func _test_legacy_save_reconstructs_initial_rng_state() -> void:
	var save_manager: Node = load("res://autoload/SaveManager.gd").new()
	var legacy: Dictionary = {
		"state": {
			"season": 3, "hp": 8, "max_hp": 10, "roots": 2, "trunk": 1,
			"leaves": 3, "growth_points": 1, "rng_seed": 4567,
			"seed_name": "oak"
		}
	}
	var restored: GameState = save_manager.deserialize(legacy)
	if restored == null:
		_fail("legacy save without rng_state should remain loadable")
	else:
		var initial: RNG = RNG.new(4567)
		if restored.rng_state != initial.get_state():
			_fail("legacy save should reconstruct the initial RNG state")
	save_manager.free()


func _test_corrupt_rng_state_is_rejected() -> void:
	var save_manager: Node = load("res://autoload/SaveManager.gd").new()
	var corrupt: Dictionary = {
		"state": {
			"season": 3, "hp": 8, "max_hp": 10, "roots": 2, "trunk": 1,
			"leaves": 3, "growth_points": 1, "rng_seed": 4567,
			"rng_state": "not-a-number", "seed_name": "oak"
		}
	}
	if save_manager.deserialize(corrupt) != null:
		_fail("corrupt RNG state must not silently reset the random sequence")
	var wrong_type: Dictionary = corrupt.duplicate(true)
	wrong_type["state"]["rng_state"] = 3.5
	if save_manager.deserialize(wrong_type) != null:
		_fail("non-integer RNG state must be rejected")
	save_manager.free()


func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	failures += 1
