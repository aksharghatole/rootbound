extends SceneTree
## Regression tests for bounded and validated hazard definitions.

var failures: int = 0


func _init() -> void:
	_test_current_catalog_is_valid()
	_test_invalid_definitions_are_rejected()
	_test_duplicate_ids_are_rejected()
	_test_weights_are_bounded_to_the_run()
	_test_malformed_seasonal_weights_fall_back_to_base()
	_test_damage_is_bounded_and_requires_valid_inputs()
	if failures == 0:
		print("PASS: test_event_validation (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)


func _test_current_catalog_is_valid() -> void:
	var events: EventSystem = EventSystem.new()
	_eq(events.event_count(), 3, "all current catalog events remain available")
	for event_id in ["drought", "pest", "frost"]:
		_expect(not events.get_event_by_id(event_id).is_empty(), "current event remains available: " + event_id)


func _test_invalid_definitions_are_rejected() -> void:
	var valid: Dictionary = _definition("valid", "Drought", "roots", 5, 10, 1)
	var invalid: Array = [
		valid,
		"not a dictionary",
		_definition("", "No ID", "roots", 1, 1, 0),
		_definition("no-name", " ", "roots", 1, 1, 0),
		_definition("bad-stat", "Bad stat", "bark", 1, 1, 0),
		_definition("bad-damage", "Bad damage", "roots", -1, 1, 0),
		_definition("excessive-damage", "Excessive damage", "roots", 101, 1, 0),
		_definition("zero-weight", "Zero weight", "roots", 1, 0, 0),
		_definition("negative-escalation", "Negative escalation", "roots", 1, 1, -1),
		_definition("fractional-weight", "Fractional weight", "roots", 1, 1.5, 0),
	]
	var accepted: Array = EventSystem.validate_definitions(invalid)
	_eq(accepted.size(), 1, "only complete, bounded event definition is accepted")
	_eq(accepted[0].get("id"), "valid", "valid definition is retained")
	_eq(EventSystem.validate_definitions({"events": [valid]}).size(), 0, "non-array catalog is rejected")


func _test_duplicate_ids_are_rejected() -> void:
	var first: Dictionary = _definition("shared", "Drought", "roots", 5, 10, 1)
	var duplicate: Dictionary = _definition("shared", "Frost", "trunk", 5, 8, 2)
	var accepted: Array = EventSystem.validate_definitions([first, duplicate])
	_eq(accepted.size(), 1, "duplicate event IDs cannot create ambiguous forecast entries")
	_eq(accepted[0].get("name"), "Drought", "first valid definition remains authoritative")


func _test_weights_are_bounded_to_the_run() -> void:
	var events: EventSystem = EventSystem.new()
	_eq(events.weights_for_season(0), events.weights_for_season(1), "seasons below one clamp to first season")
	_eq(events.weights_for_season(999), events.weights_for_season(12), "seasons above twelve clamp to final season")
	for weight in events.weights_for_season(12):
		_expect(weight >= 0 and weight <= EventSystem.MAX_EVENT_WEIGHT * EventSystem.MAX_SEASON, "seasonal weight stays within configured bound")


func _test_malformed_seasonal_weights_fall_back_to_base() -> void:
	var events: EventSystem = EventSystem.new()
	var short_calendar: Dictionary = _definition("short", "Short calendar", "roots", 1, 10, 1)
	short_calendar["seasonal_weights"] = [2, 3, 4]
	var malformed_value: Dictionary = _definition("malformed", "Malformed value", "leaves", 1, 10, 1)
	malformed_value["seasonal_weights"] = [4, "not a weight", 6, 7]
	var excessive_value: Dictionary = _definition("excessive", "Excessive value", "trunk", 1, 10, 1)
	excessive_value["seasonal_weights"] = [4, 1001, 6, 7]
	events._events = EventSystem.validate_definitions([short_calendar, malformed_value, excessive_value])

	_eq(events.weights_for_season(1), PackedInt32Array([10, 4, 4]), "valid seasonal entries are used while short calendars fall back to base")
	_eq(events.weights_for_season(2), PackedInt32Array([11, 11, 11]), "malformed and out-of-range phase weights fall back before escalation")


func _test_damage_is_bounded_and_requires_valid_inputs() -> void:
	var events: EventSystem = EventSystem.new()
	var state: GameState = GameState.new()
	state.roots = -1000
	_eq(events.compute_damage({"stat": "roots", "base_damage": 100}, state), EventSystem.MAX_EVENT_DAMAGE, "damage is capped at configured maximum")
	_eq(events.compute_damage({"stat": "bark", "base_damage": 100}, state), 0, "unknown defensive stat causes no damage")
	_eq(events.compute_damage({"stat": "roots", "base_damage": "100"}, state), 0, "non-integer damage is rejected")
	_eq(events.compute_damage({}, state), 0, "empty event causes no damage")
	_eq(events.compute_damage({"stat": "roots", "base_damage": 5}, null), 0, "missing state causes no damage")


func _definition(id: String, name: String, stat: String, damage: Variant, weight: Variant, escalation: Variant) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"stat": stat,
		"base_damage": damage,
		"base_weight": weight,
		"weight_escalation": escalation,
	}


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		_fail("%s: expected %s, got %s" % [label, str(expected), str(actual)])


func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	failures += 1
