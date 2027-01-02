extends SceneTree

var failures: int = 0

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error("FAIL: " + message)
		failures += 1

func _run() -> void:
	var gm: Node = root.get_node("GameManager")
	var sm: Node = root.get_node("SaveManager")
	sm.save_path = "user://test_result_run.json"
	sm.meta_path = "user://test_result_meta.json"
	sm.clear_all()
	gm.meta = Meta.new()
	var state: GameState = gm.start_new_run("oak")
	state.season = 12
	state.season_journal = [{"season": 1, "allocations": ["roots", "roots"], "event": "Drought", "damage": 1, "hp_after": 9}]
	gm.end_run(true)
	# A caller mutating the returned journal must not alter retained run history.
	var exposed_result: Dictionary = gm.get_last_run_result()
	var exposed_journal: Array = exposed_result["season_journal"] as Array
	var exposed_entry: Dictionary = exposed_journal[0] as Dictionary
	var exposed_allocations: Array = exposed_entry["allocations"] as Array
	exposed_allocations.append("trunk")
	_expect(gm.last_run_result["season_journal"][0]["allocations"] == ["roots", "roots"], "last run result getter isolates nested journal data")
	var packed: PackedScene = load("res://scenes/GameOver.tscn")
	var screen: Control = packed.instantiate()
	root.add_child(screen)
	_expect(screen.get_node("VBox/ResultLabel").text == "Survived 12 Seasons!", "winning result")
	var journal_text: String = screen.get_node("VBox/JournalScroll/JournalLabel").text
	var journal_scroll: ScrollContainer = screen.get_node("VBox/JournalScroll") as ScrollContainer
	_expect(journal_scroll != null, "run journal is hosted in a scroll container")
	_expect(journal_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "run journal never introduces horizontal scrolling")
	_expect(journal_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "run journal enables vertical scrolling when content overflows")
	_expect(journal_text.contains("S01"), "journal includes season number")
	_expect(journal_text.contains("Roots +2"), "journal summarizes growth allocations")
	_expect(journal_text.contains("Drought") and journal_text.contains("1 HP lost"), "journal includes hazard and damage")

	# Simulate a much longer history than one season and verify the scroll
	# container exposes a real vertical range after the layout has settled.
	var journal_label: Label = screen.get_node("VBox/JournalScroll/JournalLabel") as Label
	for season_number in range(1, 37):
		journal_label.text += "\nS%02d  Roots +1  |  Drought · 1 HP lost" % season_number
	await process_frame
	await process_frame
	_expect(journal_scroll.get_v_scroll_bar().max_value > 0.0, "long survival journal has a usable vertical scroll range")

	# Older or partially corrupted journal entries must not break the result screen.
	var malformed_journal: String = screen.call("_format_journal", [
		{"season": "unknown", "allocations": ["roots"], "event": "Drought", "damage": 1},
		{"season": 2, "allocations": "roots", "event": false, "damage": "unknown"},
		{"season": 3, "allocations": [null, 7, "unknown", "leaves", "roots"], "event": "", "damage": -4},
		"not a journal entry"
	])
	_expect(not malformed_journal.contains("S01"), "journal skips entries with invalid season values")
	_expect(malformed_journal.contains("S02  No growth spent"), "journal tolerates non-array allocations")
	_expect(malformed_journal.contains("S03  Roots +1, Leaves +1"), "journal ignores invalid and unknown growth allocations")
	_expect(malformed_journal.contains("Outcome pending · no damage"), "journal defaults malformed events and damage safely")
	var unusable_journal: String = screen.call("_format_journal", [
		{"season": "unknown", "allocations": ["roots"], "event": "Drought", "damage": 1},
		{"season": 0, "allocations": ["leaves"], "event": "Frost", "damage": 2},
		"not a journal entry"
	])
	_expect(unusable_journal == "No seasonal history was saved for this run.", "journal with no valid season entries uses the missing-history fallback")
	var out_of_range_journal: String = screen.call("_format_journal", [
		{"season": 13, "allocations": ["trunk"], "event": "Frost", "damage": 2},
		{"season": 2.5, "allocations": ["roots"], "event": "Drought", "damage": 1},
		{"season": 2, "allocations": ["leaves"], "event": "Pest", "damage": 1},
		{"season": 4, "allocations": [], "event": "Flood", "damage": 999999},
		{"season": 5, "allocations": [], "event": "Corrupt", "damage": 1.5}
	])
	_expect(not out_of_range_journal.contains("S13"), "journal skips seasons beyond the 12-season run")
	_expect(not out_of_range_journal.contains("Roots +1"), "journal skips fractional season numbers")
	_expect(out_of_range_journal.contains("S02  Leaves +1"), "journal retains valid in-range integer seasons")
	_expect(out_of_range_journal.contains("S04  No growth spent  |  Flood · 100 HP lost"), "journal caps corrupt damage at the maximum event damage")
	_expect(out_of_range_journal.contains("S05  No growth spent  |  Corrupt · no damage"), "journal rejects fractional damage instead of truncating it")

	# A complete winning run must retain every season, including the final one.
	var complete_journal: Array = []
	for season_number in range(1, GameState.MAX_SEASON + 1):
		complete_journal.append({
			"season": season_number,
			"allocations": ["roots", "leaves"] if season_number % 2 == 0 else ["trunk"],
			"event": "Hazard %02d" % season_number,
			"damage": season_number % 3
		})
	var complete_journal_text: String = screen.call("_format_journal", complete_journal)
	var previous_season_position: int = -1
	for season_number in range(1, GameState.MAX_SEASON + 1):
		var season_marker: String = "S%02d" % season_number
		var season_position: int = complete_journal_text.find(season_marker)
		_expect(season_position > previous_season_position, "complete journal preserves season %02d in order" % season_number)
		_expect(complete_journal_text.contains("Hazard %02d" % season_number), "complete journal preserves season %02d hazard" % season_number)
		previous_season_position = season_position
	_expect(complete_journal_text.contains("S12  Roots +1, Leaves +1"), "complete journal includes final-season growth")
	_expect(complete_journal_text.contains("Hazard 12 · no damage"), "complete journal preserves a zero-damage final outcome")
	screen.free()

	state = gm.start_new_run("willow")
	state.season = 3
	state.hp = 0
	state.growth_points = 2
	gm.spend_growth_point("roots")
	gm.spend_growth_point("leaves")
	_expect(gm.current_state.season_journal[0]["allocations"] == ["roots", "leaves"], "growth choices are recorded in the active season")
	gm.current_state.season_journal[0]["event"] = "Frost"
	gm.current_state.season_journal[0]["damage"] = 2
	gm.current_state.season_journal[0]["hp_after"] = 0
	gm.end_run(false)
	screen = packed.instantiate()
	root.add_child(screen)
	_expect(screen.get_node("VBox/ResultLabel").text == "Season 3 — Tree Died", "loss after earlier win")
	_expect(screen.last_seed_name == "willow", "retry preserves the actual seed")
	_expect(screen.get_node("VBox/DetailLabel").text.contains("Best: Season 12"), "best season remains separate")
	var loss_journal: String = screen.get_node("VBox/JournalScroll/JournalLabel").text
	_expect(screen.get_node("VBox/JournalScroll") is ScrollContainer, "losing run journal remains vertically scrollable")
	_expect(loss_journal.contains("S01") and loss_journal.contains("Roots +1, Leaves +1"), "losing run retains its growth decisions")
	_expect(loss_journal.contains("Frost") and loss_journal.contains("2 HP lost"), "losing run retains its hazard outcome")
	screen.free()

	# A retry starts a clean journal rather than carrying the previous run forward.
	state = gm.start_new_run("willow")
	_expect(state.season_journal.size() == 1, "retry begins a fresh journal")
	_expect(state.season_journal[0]["allocations"].is_empty() and state.season_journal[0]["event"] == "", "retry journal starts without prior allocations or hazards")
	gm.end_run(false)
	gm.last_run_result.erase("season_journal")
	screen = packed.instantiate()
	root.add_child(screen)
	_expect(screen.get_node("VBox/JournalScroll/JournalLabel").text == "No seasonal history was saved for this run.", "legacy result without journal remains readable")
	screen.free()
	sm.clear_all()

	var log_scene: PackedScene = load("res://scenes/components/EventLog.tscn")
	var log: VBoxContainer = log_scene.instantiate()
	root.add_child(log)
	for i in range(5):
		log.add_line("Event %d" % i)
	_expect(log.get_child_count() == 3, "no duplicate pending labels")
	_expect(log.get_lines() == ["Event 2", "Event 3", "Event 4"], "only recent events")
	log.clear_log()
	_expect(log.get_child_count() == 0, "clearing removes all labels immediately")
	log.free()
	if failures == 0:
		print("PASS: run results and event log")
	quit(0 if failures == 0 else 1)
