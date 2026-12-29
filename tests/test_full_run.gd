extends SceneTree
## Headless test: simulate a 12-season run with a fixed seed and a simple policy.
## Run: godot --headless --script tests/test_full_run.gd

var failures: int = 0


func _init() -> void:
	_test_survivable_run()
	_test_unwinnable_run()
	_test_seed_passives()
	_test_birch_passive_waits_for_damage()

	if failures == 0:
		print("PASS: test_full_run (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)


func _test_survivable_run() -> void:
	# Policy: always spend on roots first (drought is most common early).
	# With balanced spend, a 12-season run with these numbers should survive.
	var s: GameState = GameState.new()
	s.hp = 40
	s.max_hp = 40
	s.roots = 3
	s.trunk = 3
	s.leaves = 4
	s.growth_points = 0
	s.season = 1
	s.rng_seed = 7

	var rng: RNG = RNG.new(s.rng_seed)
	var es: EventSystem = EventSystem.new()

	var seasons_played: int = 0
	var won: bool = false
	var lost: bool = false

	for i in range(40):  # safety cap
		var r: Dictionary = SeasonSystem.advance_season(s, rng, es)
		s = r["state"] as GameState
		seasons_played += 1
		won = bool(r.get("won", false))
		lost = bool(r.get("lost", false))
		if won or lost:
			break
		# Policy: spend all points evenly across roots/trunk/leaves
		while s.growth_points > 0:
			var pick: String = _weakest_stat(s)
			s = SeasonSystem.spend_growth_point(s, pick)

	if lost:
		_fail("survivable run unexpectedly lost at season %d" % s.season)
	if not won:
		_fail("survivable run did not win within 40 seasons (season=%d)" % s.season)


func _test_unwinnable_run() -> void:
	# Policy: never spend. hp=10, leaves=1. Should die quickly.
	var s: GameState = GameState.new()
	s.hp = 5
	s.max_hp = 5
	s.roots = 0
	s.trunk = 0
	s.leaves = 0
	s.growth_points = 0
	s.season = 1
	s.rng_seed = 99

	var rng: RNG = RNG.new(s.rng_seed)
	var es: EventSystem = EventSystem.new()

	var lost: bool = false
	for i in range(40):
		var r: Dictionary = SeasonSystem.advance_season(s, rng, es)
		s = r["state"] as GameState
		if bool(r.get("lost", false)):
			lost = true
			break
		if bool(r.get("won", false)):
			break

	if not lost:
		_fail("unwinnable run should have lost")


func _test_seed_passives() -> void:
	var events: EventSystem = EventSystem.new()
	var oak: GameState = _seed_state("oak")
	var willow: GameState = _seed_state("willow")
	var birch: GameState = _seed_state("birch")
	var oak_result: Dictionary = SeasonSystem.advance_season(oak, RNG.new(1201), events)
	var willow_result: Dictionary = SeasonSystem.advance_season(willow, RNG.new(1201), events)
	var birch_result: Dictionary = SeasonSystem.advance_season(birch, RNG.new(1201), events)

	_expect(int((willow_result["state"] as GameState).growth_points) == int((oak_result["state"] as GameState).growth_points) + 1, "Willow grants exactly one additional growth point")
	_expect(not bool((oak_result["state"] as GameState).passive_used), "Oak does not consume a species passive")
	_expect(bool((birch_result["state"] as GameState).passive_used), "Birch consumes its passive on the first damaging event")
	_expect(int((birch_result["state"] as GameState).hp) == birch.hp, "Birch negates the first damaging event")


func _test_birch_passive_waits_for_damage() -> void:
	var events: EventSystem = EventSystem.new()
	var state: GameState = _seed_state("birch")
	state.roots = 20
	state.trunk = 20
	state.leaves = 20

	var harmless: Dictionary = SeasonSystem.advance_season(state, RNG.new(811), events)
	var harmless_state: GameState = harmless["state"] as GameState
	_expect(int(harmless.get("damage", -1)) == 0, "high defensive stats produce a zero-damage event")
	_expect(not harmless_state.passive_used, "zero-damage event does not consume Birch's first-hit passive")

	harmless_state.roots = 0
	harmless_state.trunk = 0
	harmless_state.leaves = 0
	var protected: Dictionary = SeasonSystem.advance_season(harmless_state, RNG.new(812), events)
	var protected_state: GameState = protected["state"] as GameState
	_expect(bool(protected_state.passive_used), "Birch passive is consumed when a later event would deal damage")
	_expect(protected_state.hp == harmless_state.hp, "Birch passive negates that later damaging event")


func _seed_state(seed_id: String) -> GameState:
	var state: GameState = GameState.new()
	state.seed_name = seed_id
	state.hp = 30
	state.max_hp = 30
	state.roots = 1
	state.trunk = 1
	state.leaves = 3
	state.growth_points = 0
	state.season = 1
	state.rng_seed = 1201
	return state


func _weakest_stat(s: GameState) -> String:
	var lowest: int = s.roots
	var pick: String = "roots"
	if s.trunk < lowest:
		lowest = s.trunk
		pick = "trunk"
	if s.leaves < lowest:
		pick = "leaves"
	return pick


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)


func _fail(msg: String) -> void:
	push_error("FAIL: %s" % msg)
	failures += 1
