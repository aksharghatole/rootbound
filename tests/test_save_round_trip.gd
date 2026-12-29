extends SceneTree
## Headless test: save -> load -> identical state.
## Run: godot --headless --script tests/test_save_round_trip.gd

var failures: int = 0


func _init() -> void:
	process_frame.connect(_on_first_frame, CONNECT_ONE_SHOT)


func _on_first_frame() -> void:
	_run_tests()


func _run_tests() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_fail("SaveManager autoload not found")
		_finish()
		return

	sm.save_path = "user://test_round_trip.json"
	sm.meta_path = "user://test_round_trip_meta.json"
	sm.clear_all()

	if sm.has_save():
		_fail("expected no save after clear_all")

	var s: GameState = GameState.new()
	s.season = 7
	s.hp = 3
	s.max_hp = 14
	s.roots = 4
	s.trunk = 2
	s.leaves = 5
	s.growth_points = 3
	s.rng_seed = 987654
	var expected_rng: RNG = RNG.new(s.rng_seed)
	expected_rng.next_int(1000)
	s.rng_state = expected_rng.get_state()
	s.seed_name = "willow"
	s.season_journal = [{"season": 7, "allocations": ["roots", "leaves"], "event": "Frost", "damage": 2, "hp_after": 3}]

	# Serialization must isolate nested journal data from later caller edits.
	var serialized: Dictionary = s.to_dictionary()
	var serialized_journal: Array = serialized["season_journal"] as Array
	var serialized_entry: Dictionary = serialized_journal[0] as Dictionary
	var serialized_allocations: Array = serialized_entry["allocations"] as Array
	serialized_allocations.append("trunk")
	_eq(s.season_journal[0]["allocations"], ["roots", "leaves"], "serialized journal is a deep copy")

	if not sm.save_run(s):
		_fail("save_run returned false")
		_finish()
		return
	if not sm.has_save():
		_fail("has_save still false after save_run")

	var loaded: GameState = sm.load_run()
	if loaded == null:
		_fail("load_run returned null")
		_finish()
		return

	_eq(loaded.season, 7, "season")
	_eq(loaded.hp, 3, "hp")
	_eq(loaded.max_hp, 14, "max_hp")
	_eq(loaded.roots, 4, "roots")
	_eq(loaded.trunk, 2, "trunk")
	_eq(loaded.leaves, 5, "leaves")
	_eq(loaded.growth_points, 3, "growth_points")
	_eq(loaded.rng_seed, 987654, "rng_seed")
	_eq(loaded.rng_state, s.rng_state, "rng_state")
	_eq(loaded.seed_name, "willow", "seed_name")
	_expect_journal_entry(loaded.season_journal, 0, 7, ["roots", "leaves"], "Frost", 2, 3)
	var expected_next: int = expected_rng.next_int(100000)
	var resumed_rng: RNG = RNG.new(loaded.rng_seed)
	resumed_rng.set_state(loaded.rng_state)
	_eq(resumed_rng.next_int(100000), expected_next, "next RNG value after resume")

	var legacy_state: GameState = sm.deserialize({"state": {
		"season": 2, "hp": 8, "max_hp": 10, "roots": 1, "trunk": 1,
		"leaves": 1, "growth_points": 2, "rng_seed": 321, "seed_name": "oak"
	}})
	var legacy_rng: RNG = RNG.new(321)
	_eq(legacy_state.rng_state, legacy_rng.get_state(), "legacy rng_state migration")
	_eq(legacy_state.season_journal, [], "legacy save defaults to empty season journal")

	_test_resume_preserves_event_sequence(sm)
	_test_game_manager_resume_uses_saved_rng_state(sm)

	sm.delete_run()
	if sm.has_save():
		_fail("has_save true after delete_run")
	sm.clear_all()
	_finish()


func _expect_journal_entry(journal: Array, index: int, season: int, allocations: Array, event_name: String, damage: int, hp_after: int) -> void:
	if journal.size() <= index or typeof(journal[index]) != TYPE_DICTIONARY:
		_fail("season journal entry exists")
		return
	var entry: Dictionary = journal[index] as Dictionary
	_eq(entry.get("season"), season, "journal season")
	_eq(entry.get("allocations"), allocations, "journal allocations")
	_eq(entry.get("event"), event_name, "journal event")
	_eq(entry.get("damage"), damage, "journal damage")
	_eq(entry.get("hp_after"), hp_after, "journal remaining HP")


func _test_resume_preserves_event_sequence(sm: Node) -> void:
	var uninterrupted: GameState = GameState.new()
	uninterrupted.season = 1
	uninterrupted.hp = 40
	uninterrupted.max_hp = 40
	uninterrupted.roots = 3
	uninterrupted.trunk = 3
	uninterrupted.leaves = 4
	uninterrupted.seed_name = "oak"
	uninterrupted.rng_seed = 71423
	var uninterrupted_rng: RNG = RNG.new(uninterrupted.rng_seed)
	var events: EventSystem = EventSystem.new()

	var checkpoint_result: Dictionary = SeasonSystem.advance_season(uninterrupted, uninterrupted_rng, events)
	uninterrupted = checkpoint_result["state"] as GameState
	uninterrupted.rng_state = uninterrupted_rng.get_state()
	if not sm.save_run(uninterrupted):
		_fail("could not save deterministic-resume checkpoint")
		return

	var resumed: GameState = sm.load_run()
	if resumed == null:
		_fail("could not reload deterministic-resume checkpoint")
		return
	var resumed_rng: RNG = RNG.new(resumed.rng_seed)
	resumed_rng.set_state(resumed.rng_state)

	var expected: Dictionary = SeasonSystem.advance_season(uninterrupted, uninterrupted_rng, events)
	var actual: Dictionary = SeasonSystem.advance_season(resumed, resumed_rng, events)
	var expected_event: Dictionary = expected["event"] as Dictionary
	var actual_event: Dictionary = actual["event"] as Dictionary
	var expected_state: GameState = expected["state"] as GameState
	var actual_state: GameState = actual["state"] as GameState
	_eq(actual_event.get("id", ""), expected_event.get("id", ""), "event after saved resume")
	_eq(actual["damage"], expected["damage"], "damage after saved resume")
	_eq(actual_state.hp, expected_state.hp, "health after saved resume")
	_eq(actual_state.season, expected_state.season, "season after saved resume")
	_eq(resumed_rng.get_state(), uninterrupted_rng.get_state(), "next RNG state after saved resume")


func _test_game_manager_resume_uses_saved_rng_state(sm: Node) -> void:
	var gm: Node = root.get_node("GameManager")
	gm.start_new_run("oak")
	gm.current_state.hp = 40
	gm.current_state.max_hp = 40
	gm.current_state.roots = 3
	gm.current_state.trunk = 3
	gm.current_state.leaves = 4
	gm.current_state.rng_seed = 71423
	gm._rng = RNG.new(gm.current_state.rng_seed)
	gm.current_state.rng_state = gm._rng.get_state()

	# Resolve and persist one season through the same GameManager path used in play.
	gm.advance_season()
	var checkpoint: GameState = sm.deserialize(sm.serialize(gm.current_state))
	if checkpoint == null:
		_fail("GameManager checkpoint can be serialized before resume")
		return

	var expected_rng: RNG = RNG.new(checkpoint.rng_seed)
	expected_rng.set_state(checkpoint.rng_state)
	var expected: Dictionary = SeasonSystem.advance_season(checkpoint, expected_rng, gm._events)
	var expected_event: Dictionary = expected["event"] as Dictionary
	var expected_state: GameState = expected["state"] as GameState

	gm.current_state = null
	var resumed: GameState = gm.resume_run()
	if resumed == null:
		_fail("GameManager resumes the saved active run")
		return
	var actual: Dictionary = gm.advance_season()
	var actual_event: Dictionary = actual["event"] as Dictionary
	var actual_state: GameState = actual["state"] as GameState

	_eq(actual_event.get("id", ""), expected_event.get("id", ""), "GameManager resumed event ID")
	_eq(actual["damage"], expected["damage"], "GameManager resumed event damage")
	_eq(actual_state.hp, expected_state.hp, "GameManager resumed health")
	_eq(actual_state.season, expected_state.season, "GameManager resumed season")
	_eq(gm.current_state.rng_state, expected_rng.get_state(), "GameManager persists the resumed RNG cursor")
	gm.end_run(false)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		_fail("%s: expected %s, got %s" % [label, str(expected), str(actual)])


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)


func _fail(msg: String) -> void:
	push_error("FAIL: %s" % msg)
	failures += 1


func _finish() -> void:
	if failures == 0:
		print("PASS: test_save_round_trip (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)
