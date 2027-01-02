extends Control

const WoodlandStyle = preload("res://scripts/ui/WoodlandStyle.gd")
const SafeArea = preload("res://scripts/util/SafeArea.gd")
const MAX_JOURNAL_DAMAGE: int = 100

@onready var result_label: Label = $VBox/ResultLabel
@onready var detail_label: Label = $VBox/DetailLabel
@onready var journal_label: Label = $VBox/JournalScroll/JournalLabel
@onready var retry_button: Button = $VBox/RetryButton
@onready var menu_button: Button = $VBox/MenuButton

var last_seed_name: String = "oak"


func _ready() -> void:
	SafeArea.attach(self, [$VBox])
	WoodlandStyle.apply(retry_button, true)
	WoodlandStyle.apply(menu_button, false)
	retry_button.pressed.connect(_on_retry)
	menu_button.pressed.connect(_on_menu)
	_refresh()


func set_last_seed(seed_id: String) -> void:
	last_seed_name = seed_id


func _refresh() -> void:
	var meta: Meta = GameManager.get_meta_data()
	if meta == null:
		result_label.text = "Run ended"
		retry_button.disabled = true
		detail_label.text = ""
		journal_label.text = "No run history is available."
		return

	var result: Dictionary = GameManager.get_last_run_result()
	if result.is_empty():
		result_label.text = "Run ended"
		retry_button.disabled = true
		journal_label.text = "No run history is available."
	else:
		last_seed_name = str(result["seed_id"])
		var won: bool = bool(result["won"])
		$VBox/Emblem.texture = load("res://assets/art/seed_%s.svg" % last_seed_name) as Texture2D
		$VBox/Emblem.modulate = Color.WHITE if won else Color("#9a9690")
		$VBox/ChapterLabel.text = "THE FOREST REMEMBERS" if won else "THE EARTH RECLAIMS"
		$VBox/MessageLabel.text = "Your roots endure. A new chapter awaits." if won else "Every fallen tree nourishes the next beginning."
		result_label.add_theme_color_override("font_color", Color("#e5d298") if won else Color("#d3b8a1"))
		result_label.text = "Survived 12 Seasons!" if won else "Season %d — Tree Died" % int(result["season"])
		journal_label.text = _format_journal(result.get("season_journal", []))

	detail_label.text = "Best: Season %d   •   Runs: %d" % [meta.best_season, meta.total_runs]


func _format_journal(raw: Variant) -> String:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return "No seasonal history was saved for this run."
	var lines: PackedStringArray = ["SEASON JOURNAL"]
	for value in raw as Array:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = value as Dictionary
		var raw_season: Variant = entry.get("season", 0)
		if typeof(raw_season) != TYPE_INT and typeof(raw_season) != TYPE_FLOAT:
			continue
		if typeof(raw_season) == TYPE_FLOAT and (not is_finite(float(raw_season)) or not is_equal_approx(float(raw_season), roundf(float(raw_season)))):
			continue
		var season: int = int(raw_season)
		if season < 1 or season > GameState.MAX_SEASON:
			continue

		var raw_allocations: Variant = entry.get("allocations", [])
		var allocations: Array = raw_allocations as Array if typeof(raw_allocations) == TYPE_ARRAY else []
		var counts: Dictionary = {}
		for allocation in allocations:
			if typeof(allocation) != TYPE_STRING:
				continue
			var stat: String = String(allocation)
			if stat not in ["roots", "trunk", "leaves"]:
				continue
			counts[stat] = int(counts.get(stat, 0)) + 1
		var growth: String = "No growth spent"
		if not counts.is_empty():
			var parts: PackedStringArray = []
			for stat in ["roots", "trunk", "leaves"]:
				if counts.has(stat):
					parts.append("%s +%d" % [stat.capitalize(), counts[stat]])
			growth = ", ".join(parts)

		var raw_event: Variant = entry.get("event", "")
		var event_name: String = String(raw_event) if typeof(raw_event) == TYPE_STRING else ""
		if event_name.is_empty():
			event_name = "Outcome pending"
		var raw_damage: Variant = entry.get("damage", 0)
		var damage: int = 0
		if typeof(raw_damage) == TYPE_INT:
			damage = clampi(int(raw_damage), 0, MAX_JOURNAL_DAMAGE)
		elif typeof(raw_damage) == TYPE_FLOAT and is_finite(float(raw_damage)) and is_equal_approx(float(raw_damage), roundf(float(raw_damage))):
			damage = clampi(int(raw_damage), 0, MAX_JOURNAL_DAMAGE)
		var outcome: String = "%s · %d HP lost" % [event_name, damage]
		if damage == 0:
			outcome = "%s · no damage" % event_name
		lines.append("S%02d  %s  |  %s" % [season, growth, outcome])

	# A legacy or damaged array can be non-empty but contain no usable seasons.
	# Show the same fallback as a missing journal instead of a misleading header.
	if lines.size() == 1:
		return "No seasonal history was saved for this run."
	return "\n".join(lines)


func _on_retry() -> void:
	AudioManager.play_sfx("tap")
	GameManager.start_new_run(last_seed_name)
	get_tree().change_scene_to_file("res://scenes/GameScreen.tscn")


func _on_menu() -> void:
	AudioManager.play_sfx("tap")
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
