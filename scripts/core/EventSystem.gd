extends RefCounted
class_name EventSystem
## EventSystem — validated, deterministic hazard definitions.
## Loads events from data/events.json. No mutation of caller state.

const EVENTS_PATH: String = "res://data/events.json"
const MAX_SEASON: int = 12
const MAX_EVENT_WEIGHT: int = 1000
const MAX_EVENT_DAMAGE: int = 100
const VALID_STATS: Array[String] = ["roots", "trunk", "leaves"]

var _events: Array = []


func _init() -> void:
	_load_events()


func _load_events() -> void:
	var file: FileAccess = FileAccess.open(EVENTS_PATH, FileAccess.READ)
	if file == null:
		push_error("EventSystem: could not open %s" % EVENTS_PATH)
		_events = []
		return
	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		push_error("EventSystem: invalid JSON in %s" % EVENTS_PATH)
		_events = []
		return

	var dict: Dictionary = parsed as Dictionary
	var raw_events: Variant = dict.get("events", [])
	_events = validate_definitions(raw_events)
	if typeof(raw_events) == TYPE_ARRAY and _events.size() != (raw_events as Array).size():
		push_warning("EventSystem: ignored invalid or duplicate event definitions")


static func _integer_value(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and is_equal_approx(float(value), roundf(float(value)))


static func validate_definitions(raw_events: Variant) -> Array:
	## Keep only complete, bounded, uniquely identified event definitions.
	if typeof(raw_events) != TYPE_ARRAY:
		return []
	var validated: Array = []
	var seen_ids: Dictionary = {}
	for value in raw_events as Array:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var definition: Dictionary = value as Dictionary
		var id_raw: Variant = definition.get("id", null)
		var name_raw: Variant = definition.get("name", null)
		var stat_raw: Variant = definition.get("stat", null)
		var damage_raw: Variant = definition.get("base_damage", null)
		var weight_raw: Variant = definition.get("base_weight", null)
		var escalation_raw: Variant = definition.get("weight_escalation", null)
		if typeof(id_raw) != TYPE_STRING or String(id_raw).strip_edges().is_empty():
			continue
		if typeof(name_raw) != TYPE_STRING or String(name_raw).strip_edges().is_empty():
			continue
		if typeof(stat_raw) != TYPE_STRING or String(stat_raw) not in VALID_STATS:
			continue
		if not _integer_value(damage_raw) or int(damage_raw) < 0 or int(damage_raw) > MAX_EVENT_DAMAGE:
			continue
		if not _integer_value(weight_raw) or int(weight_raw) <= 0 or int(weight_raw) > MAX_EVENT_WEIGHT:
			continue
		if not _integer_value(escalation_raw) or int(escalation_raw) < 0 or int(escalation_raw) > MAX_EVENT_WEIGHT:
			continue
		var event_id: String = String(id_raw).strip_edges()
		if seen_ids.has(event_id):
			continue
		seen_ids[event_id] = true
		validated.append(definition.duplicate(true))
	return validated


func event_count() -> int:
	return _events.size()


func get_event_by_id(id: String) -> Dictionary:
	for e in _events:
		var ed: Dictionary = e as Dictionary
		if ed.get("id", "") == id:
			return ed
	return {}


func weights_for_season(season: int) -> PackedInt32Array:
	## Seasonal base weight cycles Spring/Summer/Autumn/Winter, then escalates
	## gradually across the 12-season run. Legacy definitions retain base_weight.
	var s: int = clampi(season, 1, MAX_SEASON)
	var phase: int = (s - 1) % 4
	var weights: PackedInt32Array = PackedInt32Array()
	for e in _events:
		var ed: Dictionary = e as Dictionary
		var base: int = int(ed.get("base_weight", 0))
		var seasonal: Variant = ed.get("seasonal_weights", [])
		if typeof(seasonal) == TYPE_ARRAY and (seasonal as Array).size() == 4:
			var candidate: Variant = (seasonal as Array)[phase]
			if _integer_value(candidate) and int(candidate) >= 0 and int(candidate) <= MAX_EVENT_WEIGHT:
				base = int(candidate)
		var esc: int = int(ed.get("weight_escalation", 0))
		weights.append(base + (s - 1) * esc)
	return weights


func pick_event(season: int, rng: RNG) -> Dictionary:
	## Returns the chosen event dictionary, or {} if none available or all weights are zero.
	if _events.is_empty() or rng == null:
		return {}
	var weights: PackedInt32Array = weights_for_season(season)
	var total_weight: int = 0
	for weight in weights:
		total_weight += weight
	if total_weight <= 0:
		return {}
	var index: int = rng.pick_weighted(weights)
	return _events[index] as Dictionary


func compute_damage(event: Dictionary, state: GameState) -> int:
	## Damage is always bounded and only uses a recognized defensive stat.
	if event.is_empty() or state == null:
		return 0
	var stat_raw: Variant = event.get("stat", null)
	var base_raw: Variant = event.get("base_damage", null)
	if typeof(stat_raw) != TYPE_STRING or String(stat_raw) not in VALID_STATS:
		return 0
	if not _integer_value(base_raw):
		return 0
	var stat: String = String(stat_raw)
	var base: int = clampi(int(base_raw), 0, MAX_EVENT_DAMAGE)
	return clampi(maxi(0, base - _stat_value(state, stat)), 0, MAX_EVENT_DAMAGE)


func _stat_value(state: GameState, stat: String) -> int:
	match stat:
		"roots":
			return state.roots
		"trunk":
			return state.trunk
		"leaves":
			return state.leaves
		_:
			return 0


func forecast_for_season(season: int) -> Array:
	## Read-only view of the exact weights used by pick_event(); never consumes RNG.
	var weights: PackedInt32Array = weights_for_season(season)
	var total_weight: int = 0
	for weight in weights:
		total_weight += weight
	if total_weight <= 0:
		return []
	var forecast: Array = []
	for i in range(_events.size()):
		var event: Dictionary = _events[i] as Dictionary
		var probability: float = float(weights[i]) / float(total_weight)
		var likelihood: String = "High" if probability >= 0.4 else ("Moderate" if probability >= 0.2 else "Low")
		forecast.append({
			"id": String(event.get("id", "unknown")),
			"name": String(event.get("name", "Unknown hazard")),
			"stat": String(event.get("stat", "")),
			"weight": weights[i],
			"probability": probability,
			"likelihood": likelihood,
		})
	return forecast
