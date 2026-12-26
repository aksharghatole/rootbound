extends SceneTree
## Regression tests for read-only, weight-accurate hazard forecasts.

var failures: int = 0

func _init() -> void:
	var events: EventSystem = EventSystem.new()
	_test_forecast_matches_live_weights(events)
	_test_forecast_does_not_change_rng(events)

	if failures == 0:
		print("PASS: test_event_forecast (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)

func _test_forecast_matches_live_weights(events: EventSystem) -> void:
	for season in range(1, 13):
		var weights: PackedInt32Array = events.weights_for_season(season)
		var total_weight: int = 0
		for weight in weights:
			total_weight += weight
		var forecast: Array = events.forecast_for_season(season)
		if forecast.size() != weights.size():
			_fail("season %d forecast must include every selectable event" % season)
			continue
		var probability_total: float = 0.0
		for i in range(weights.size()):
			var item: Dictionary = forecast[i] as Dictionary
			var expected_probability: float = float(weights[i]) / float(total_weight)
			if int(item.get("weight", -1)) != weights[i]:
				_fail("season %d forecast weight must match the live picker" % season)
			if not is_equal_approx(float(item.get("probability", -1.0)), expected_probability):
				_fail("season %d forecast probability must match normalized picker weight" % season)
			if String(item.get("stat", "")) == "":
				_fail("season %d forecast must identify the defensive stat" % season)
			probability_total += float(item.get("probability", 0.0))
		if not is_equal_approx(probability_total, 1.0):
			_fail("season %d forecast probabilities must total 100%%" % season)

func _test_forecast_does_not_change_rng(events: EventSystem) -> void:
	var forecast_rng: RNG = RNG.new(90210)
	var untouched_rng: RNG = RNG.new(90210)
	var before: int = forecast_rng.get_state()
	for season in range(1, 13):
		events.forecast_for_season(season)
	if forecast_rng.get_state() != before:
		_fail("forecast must not advance the random generator")
	var after_forecast_pick: Dictionary = events.pick_event(7, forecast_rng)
	var untouched_pick: Dictionary = events.pick_event(7, untouched_rng)
	if after_forecast_pick.get("id", "") != untouched_pick.get("id", ""):
		_fail("forecast must leave the next live hazard selection unchanged")

func _fail(message: String) -> void:
	push_error("FAIL: " + message)
	failures += 1
