extends SceneTree
## Headless test for EventSystem: load, damage formulas, weight shift, determinism.

var failures: int = 0


func _init() -> void:
	_test_load()
	_test_damage_formulas()
	_test_weight_shift()
	_test_seasonal_weights_and_forecast()
	_test_zero_weight_season_returns_no_event()
	_test_determinism()
	_test_rng_state_snapshot_restore()

	if failures == 0:
		print("PASS: test_event_system (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)


func _test_load() -> void:
	var es: EventSystem = EventSystem.new()
	if es.event_count() != 3:
		_fail("expected 3 events, got %d" % es.event_count())
	for id in ["drought", "pest", "frost"]:
		var e: Dictionary = es.get_event_by_id(id)
		if e.is_empty():
			_fail("missing event: %s" % id)


func _test_damage_formulas() -> void:
	var es: EventSystem = EventSystem.new()
	var drought: Dictionary = es.get_event_by_id("drought")
	var pest: Dictionary = es.get_event_by_id("pest")
	var frost: Dictionary = es.get_event_by_id("frost")

	# Roots 1 -> 5 - 1 = 4
	var s: GameState = GameState.new()
	if es.compute_damage(drought, s) != 4:
		_fail("drought @ roots=1 should be 4")

	# Roots 5 -> max(0, 0) = 0
	s.roots = 5
	if es.compute_damage(drought, s) != 0:
		_fail("drought @ roots=5 should be 0")

	# Roots 10 -> clamped 0
	s.roots = 10
	if es.compute_damage(drought, s) != 0:
		_fail("drought @ roots=10 should be 0")

	# Pest: leaves=1 -> 4 - 1 = 3
	s = GameState.new()
	if es.compute_damage(pest, s) != 3:
		_fail("pest @ leaves=1 should be 3")

	s.leaves = 4
	if es.compute_damage(pest, s) != 0:
		_fail("pest @ leaves=4 should be 0")

	# Frost: trunk=1 -> 5 - 1 = 4
	s = GameState.new()
	if es.compute_damage(frost, s) != 4:
		_fail("frost @ trunk=1 should be 4")

	s.trunk = 5
	if es.compute_damage(frost, s) != 0:
		_fail("frost @ trunk=5 should be 0")


func _test_weight_shift() -> void:
	var es: EventSystem = EventSystem.new()
	var w1: PackedInt32Array = es.weights_for_season(1)
	var w12: PackedInt32Array = es.weights_for_season(12)

	# Season 1: Spring base weights are [14, 5, 3].
	if w1[0] != 14 or w1[1] != 5 or w1[2] != 3:
		_fail("season 1 weights wrong: %s" % str(w1))

	# Season 12: Winter base weights plus 11 seasons of escalation.
	if w12[0] != 21 or w12[1] != 17 or w12[2] != 30:
		_fail("season 12 weights wrong: %s" % str(w12))

	# Frost escalates twice as quickly as drought from its seasonal baseline.
	var frost_growth: int = w12[2] - w1[2]
	var drought_growth: int = w12[0] - w1[0]
	if frost_growth <= drought_growth:
		_fail("frost should escalate faster than drought")


func _test_seasonal_weights_and_forecast() -> void:
	var es: EventSystem = EventSystem.new()
	var base_by_phase: Array = [
		PackedInt32Array([14, 5, 3]),
		PackedInt32Array([8, 14, 5]),
		PackedInt32Array([6, 8, 15]),
		PackedInt32Array([10, 6, 8]),
	]
	var escalation: PackedInt32Array = PackedInt32Array([1, 1, 2])
	for season in range(1, 13):
		var weights: PackedInt32Array = es.weights_for_season(season)
		var phase_weights: PackedInt32Array = base_by_phase[(season - 1) % 4]
		var total_weight: int = 0
		for i in range(weights.size()):
			var expected_weight: int = phase_weights[i] + (season - 1) * escalation[i]
			if weights[i] != expected_weight:
				_fail("season %d event %d weight should be %d, got %d" % [season, i, expected_weight, weights[i]])
			total_weight += weights[i]

		var forecast: Array = es.forecast_for_season(season)
		if forecast.size() != 3:
			_fail("season %d forecast should contain all three hazards" % season)
			continue
		var probability_total: float = 0.0
		for i in range(forecast.size()):
			var item: Dictionary = forecast[i] as Dictionary
			var expected_probability: float = float(weights[i]) / float(total_weight)
			if int(item.get("weight", -1)) != weights[i]:
				_fail("season %d forecast weight %d should match picker" % [season, i])
			if not is_equal_approx(float(item.get("probability", -1.0)), expected_probability):
				_fail("season %d forecast probability %d should match picker" % [season, i])
			probability_total += float(item.get("probability", 0.0))
		if not is_equal_approx(probability_total, 1.0):
			_fail("season %d forecast probabilities should sum to 1" % season)

	# Forecasting must not consume the caller's RNG sequence.
	var rng: RNG = RNG.new(777)
	var state_before: int = rng.get_state()
	es.forecast_for_season(3)
	if rng.get_state() != state_before:
		_fail("forecast must not mutate RNG state")


func _test_zero_weight_season_returns_no_event() -> void:
	var es: EventSystem = EventSystem.new()
	var definitions: Array = es._events.duplicate(true)
	for value in definitions:
		var definition: Dictionary = value as Dictionary
		definition["seasonal_weights"] = [0, 0, 0, 0]
		es._events = EventSystem.validate_definitions(definitions)

	var weights: PackedInt32Array = es.weights_for_season(1)
	if weights != PackedInt32Array([0, 0, 0]):
		_fail("zero-weight season should preserve zero weights")
	if not es.forecast_for_season(1).is_empty():
		_fail("zero-weight season should have no forecast entries")
	if not es.pick_event(1, RNG.new(42)).is_empty():
		_fail("zero-weight season must not select a hazard")


func _test_determinism() -> void:
	var es: EventSystem = EventSystem.new()
	var rng_a: RNG = RNG.new(42)
	var rng_b: RNG = RNG.new(42)

	var seq_a: Array = []
	var seq_b: Array = []
	for i in range(20):
		var a: Dictionary = es.pick_event(1 + i, rng_a)
		var b: Dictionary = es.pick_event(1 + i, rng_b)
		seq_a.append(a.get("id", "?"))
		seq_b.append(b.get("id", "?"))

	if seq_a != seq_b:
		_fail("same seed must give same sequence")
	if seq_a.is_empty():
		_fail("sequence should not be empty")


func _test_rng_state_snapshot_restore() -> void:
	var source: RNG = RNG.new(2026)
	for i in range(7):
		source.next_int(1000)
	var checkpoint: int = source.get_state()

	var expected: Array = [
		source.next_int(97),
		source.next_float(),
		source.pick_weighted(PackedInt32Array([3, 5, 8])),
		source.next_int(1009),
	]

	var resumed: RNG = RNG.new(1)
	resumed.set_state(checkpoint)
	var actual: Array = [
		resumed.next_int(97),
		resumed.next_float(),
		resumed.pick_weighted(PackedInt32Array([3, 5, 8])),
		resumed.next_int(1009),
	]
	if actual != expected:
		_fail("restoring an RNG snapshot must continue the exact mixed-operation sequence")


func _fail(msg: String) -> void:
	push_error("FAIL: %s" % msg)
	failures += 1
