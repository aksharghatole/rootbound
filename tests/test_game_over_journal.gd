extends SceneTree
## Headless regression coverage for the end-of-run survival journal.
## Run: godot --headless --script tests/test_game_over_journal.gd

var failures: int = 0


func _init() -> void:
	var game_over: Control = load("res://scripts/ui/GameOver.gd").new()
	_test_completed_run_journal(game_over)
	_test_lost_run_journal(game_over)
	_test_legacy_run_without_history(game_over)
	_test_malformed_history_is_ignored(game_over)
	game_over.free()
	_finish()


func _test_completed_run_journal(game_over: Control) -> void:
	var journal: Array = [
		{"season": 1, "allocations": ["roots", "roots", "leaves"], "event": "Drought", "damage": 2, "hp_after": 8},
		{"season": 2, "allocations": ["trunk"], "event": "Quiet season", "damage": 0, "hp_after": 8},
	]
	var rendered: String = game_over._format_journal(journal)
	_expect_contains(rendered, "SEASON JOURNAL", "completed run heading")
	_expect_contains(rendered, "S01", "completed run first season")
	_expect_contains(rendered, "Roots +2", "completed run repeated allocation count")
	_expect_contains(rendered, "Leaves +1", "completed run second allocation")
	_expect_contains(rendered, "Drought · 2 HP lost", "completed run hazard and damage")
	_expect_contains(rendered, "Quiet season · no damage", "completed run zero-damage outcome")


func _test_lost_run_journal(game_over: Control) -> void:
	var journal: Array = [
		{"season": 4, "allocations": ["trunk", "roots"], "event": "Frost", "damage": 7, "hp_after": 0},
	]
	var rendered: String = game_over._format_journal(journal)
	_expect_contains(rendered, "S04", "lost run final season")
	_expect_contains(rendered, "Trunk +1", "lost run trunk allocation")
	_expect_contains(rendered, "Roots +1", "lost run roots allocation")
	_expect_contains(rendered, "Frost · 7 HP lost", "lost run lethal damage")


func _test_legacy_run_without_history(game_over: Control) -> void:
	_expect_equal(
		game_over._format_journal([]),
		"No seasonal history was saved for this run.",
		"legacy save without journal"
	)
	_expect_equal(
		game_over._format_journal(null),
		"No seasonal history was saved for this run.",
		"null legacy journal"
	)


func _test_malformed_history_is_ignored(game_over: Control) -> void:
	var rendered: String = game_over._format_journal([
		"not an entry",
		{"season": "invalid", "allocations": "roots", "event": 12, "damage": "bad"},
		{"season": 0, "allocations": [], "event": "Ignored", "damage": 0},
		{"season": 3, "allocations": ["unknown", 42], "event": "", "damage": -5},
	])
	_expect_contains(rendered, "S03", "valid entry survives malformed history")
	_expect_contains(rendered, "No growth spent", "invalid allocations are ignored")
	_expect_contains(rendered, "Outcome pending · no damage", "malformed event and damage fallback")
	_expect_not_contains(rendered, "Ignored", "invalid season is omitted")


func _expect_contains(actual: String, expected: String, label: String) -> void:
	if not actual.contains(expected):
		_fail("%s: expected journal to contain '%s', got '%s'" % [label, expected, actual])


func _expect_not_contains(actual: String, unexpected: String, label: String) -> void:
	if actual.contains(unexpected):
		_fail("%s: journal unexpectedly contained '%s'" % [label, unexpected])


func _expect_equal(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		_fail("%s: expected '%s', got '%s'" % [label, str(expected), str(actual)])


func _fail(message: String) -> void:
	push_error("FAIL: %s" % message)
	failures += 1


func _finish() -> void:
	if failures == 0:
		print("PASS: test_game_over_journal (all assertions)")
		quit(0)
	else:
		push_error("FAILED: %d assertion(s)" % failures)
		quit(1)
