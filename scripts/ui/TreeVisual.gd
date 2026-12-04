extends Control
## Procedural seasonal tree illustration. Redraws only during short transitions.

const PALETTES: Array[Color] = [
	Color("#a8c77a"), Color("#669c59"), Color("#d8a257"), Color("#91aab2")
]
const SKIES: Array[Color] = [
	Color("#34564c"), Color("#264c52"), Color("#67483d"), Color("#384c60")
]
var roots: int = 1
var trunk: int = 1
var leaves: int = 1
var hp: int = 10
var max_hp: int = 10
var season: int = 1
var species: String = "oak"
var _weather: float = 0.0
var _weather_elapsed: float = 0.0
var _season_initialized: bool = false
var _sky_from: Color = SKIES[0]
var _foliage_from: Color = PALETTES[0]
var _sky_display: Color = SKIES[0]
var _foliage_display: Color = PALETTES[0]
var _palette_progress: float = 1.0
var _hazard: String = ""
var _hazard_strength: float = 0.0
var _hazard_time: float = 0.0
var _display: Vector3 = Vector3.ONE
var _from: Vector3 = Vector3.ONE
var _elapsed: float = 1.0
var _damage: float = 0.0
var _initialized: bool = false

func _ready() -> void:
	clip_contents = true
	resized.connect(queue_redraw)
	set_process(false)

func set_species(value: String) -> void:
	species = value if value in ["oak", "willow", "birch"] else "oak"
	queue_redraw()

func set_season(value: int) -> void:
	var next: int = clampi(value, 1, 12)
	if not _season_initialized:
		_sky_display = SKIES[(next - 1) % 4]
		_foliage_display = PALETTES[(next - 1) % 4]
	elif next != season:
		_sky_from = _sky_display
		_foliage_from = _foliage_display
		_palette_progress = 0.0
		_weather = 1.0
		_weather_elapsed = 0.0
		set_process(true)
	season = next
	_season_initialized = true
	queue_redraw()

func set_stats(r: int, t: int, l: int, h: int, mh: int) -> void:
	var was_initialized: bool = _initialized
	var next := Vector3(r, t, l)
	if not _initialized:
		_display = next
		_initialized = true
	elif next != Vector3(roots, trunk, leaves):
		_from = _display
		_elapsed = 0.0
		set_process(true)
	if was_initialized and h < hp:
		_damage = 1.0
		set_process(true)
	roots = r
	trunk = t
	leaves = l
	hp = h
	max_hp = mh
	queue_redraw()

# Hazards are presentation only: no random draws and no gameplay mutations.
func show_hazard(event_name: String, damage: int) -> void:
	if damage <= 0:
		_hazard = "protected"
	else:
		_hazard = event_name.to_lower()
	_hazard_strength = 1.0
	_hazard_time = 0.0
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_elapsed = minf(1.0, _elapsed + delta / 0.38)
	_damage = maxf(0.0, _damage - delta / 0.45)
	_weather = maxf(0.0, _weather - delta / 0.85)
	_weather_elapsed += delta
	_palette_progress = minf(1.0, _palette_progress + delta / 0.8)
	var palette_ease: float = smoothstep(0.0, 1.0, _palette_progress)
	var phase: int = (season - 1) % 4
	_sky_display = _sky_from.lerp(SKIES[phase], palette_ease)
	_foliage_display = _foliage_from.lerp(PALETTES[phase], palette_ease)
	_hazard_strength = maxf(0.0, _hazard_strength - delta / 0.8)
	_hazard_time += delta
	if _hazard_strength <= 0.0:
		_hazard = ""
	var ease_out: float = 1.0 - pow(1.0 - _elapsed, 3.0)
	_display = _from.lerp(Vector3(roots, trunk, leaves), ease_out)
	queue_redraw()
	if _elapsed >= 1.0 and _damage <= 0.0 and _weather <= 0.0 and _palette_progress >= 1.0 and _hazard_strength <= 0.0:
		set_process(false)

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 0.0 or h <= 0.0:
		return
	var phase: int = (season - 1) % 4
	var sky: Color = _sky_display
	var foliage: Color = _foliage_display
	var health: float = clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	foliage = Color("#8f7055").lerp(foliage, health)
	foliage = foliage.lerp(Color("#e7a190"), _damage * 0.55)

	# Layered sky, sunlight and distant hills.
	for band in range(12):
		var t: float = float(band) / 11.0
		draw_rect(Rect2(0, h * t / 1.45, w, h / 15.0 + 2.0), sky.lerp(Color("#b6b79a"), t * 0.55))
	draw_circle(Vector2(w * 0.78, h * 0.17), h * 0.075, Color(0.98, 0.89, 0.65, 0.72))
	var ground_y: float = h * 0.75
	for layer in range(2):
		var points := PackedVector2Array([Vector2(0, ground_y)])
		for i in range(17):
			var x: float = w * i / 16.0
			var y: float = ground_y - h * (0.12 + layer * 0.045 + sin(i * 0.65 + layer * 1.7) * 0.045)
			points.append(Vector2(x, y))
		points.append(Vector2(w, ground_y))
		draw_colored_polygon(points, sky.darkened(0.25 + layer * 0.16))
	draw_rect(Rect2(0, ground_y, w, h - ground_y), Color("#262c29"))
	draw_rect(Rect2(0, ground_y, w, h * 0.025), Color("#626f46"))

	# Roots fan through the exposed soil, growing with the root stat.
	var origin := Vector2(w * 0.5, ground_y)
	var root_count: int = clampi(roundi(_display.x) + 2, 3, 14)
	var root_depth: float = h * (0.09 + minf(_display.x, 16.0) * 0.005)
	for i in range(root_count):
		var spread: float = lerpf(-1.0, 1.0, float(i) / float(root_count - 1))
		var end := origin + Vector2(spread * w * (0.15 + minf(_display.x, 16.0) * 0.014), root_depth * (0.75 + 0.25 * cos(i * 2.1)))
		var elbow := origin.lerp(end, 0.46) + Vector2(0, h * 0.015)
		draw_polyline(PackedVector2Array([origin, elbow, end]), Color("#a18460"), maxf(1.5, h * 0.007), true)
		draw_line(elbow, end + Vector2(spread * w * 0.04, h * 0.018), Color("#76654e"), maxf(1.0, h * 0.003), true)

	# Tapered trunk and organic branches.
	var thickness: float = minf(w * 0.09, w * (0.022 + minf(_display.y, 20.0) * 0.003))
	var top := origin - Vector2(0, h * (0.30 + minf(_display.y, 20.0) * 0.007))
	var bark := Color("#76573d")
	if species == "birch":
		bark = Color("#d1c9ac")
		thickness *= 0.65
		top.y -= h * 0.055
	elif species == "willow":
		bark = Color("#867653")
		top.y += h * 0.035
	draw_colored_polygon(PackedVector2Array([origin + Vector2(-thickness, 0), origin + Vector2(thickness, 0), top + Vector2(thickness * 0.26, 0), top - Vector2(thickness * 0.25, 0)]), bark)
	draw_line(origin + Vector2(-thickness * 0.42, 0), top, bark.lightened(0.25), maxf(2.0, thickness * 0.18), true)
	if species == "birch":
		for i in range(6):
			var mark := origin.lerp(top, float(i + 1) / 8.0)
			draw_line(mark - Vector2(thickness * 0.45, 0), mark + Vector2(thickness * 0.42, 0), Color("#625d52"), maxf(1.0, h * 0.004), true)
	var reach: float = w * (0.13 + minf(_display.z, 24.0) * 0.005)
	if species == "willow":
		reach *= 1.2
	elif species == "birch":
		reach *= 0.72
	for i in range(5):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var start := origin.lerp(top, 0.42 + float(i) * 0.10)
		var end := top + Vector2(side * reach * (0.78 + 0.08 * i), h * (0.055 - i * 0.026))
		draw_line(start, end, bark, maxf(2.0, thickness * (0.5 - i * 0.055)), true)

	# Deterministic overlapping canopy clusters; no random shimmer on redraw.
	var clusters: int = clampi(7 + roundi(_display.z) * 2, 9, 45)
	var radius: float = minf(h * 0.16, w * (0.065 + minf(_display.z, 24.0) * 0.002))
	for i in range(clusters):
		var angle: float = i * 2.399963
		var dist: float = sqrt(float(i) / float(clusters))
		var pos := top + Vector2(cos(angle) * reach * dist, sin(angle) * h * 0.12 * dist)
		if species == "birch":
			pos.y -= dist * h * 0.035
		elif species == "willow":
			pos.y += absf(cos(angle)) * h * 0.045
		var shade: Color = foliage.darkened(0.23 + 0.09 * sin(i * 1.7))
		draw_circle(pos, radius * (0.65 + 0.22 * cos(i * 1.3)), shade)
		draw_circle(pos - Vector2(radius * 0.12, radius * 0.16), radius * 0.52, foliage.lightened(0.11 + 0.07 * sin(i)))
	if species == "willow":
		for i in range(12):
			var fraction: float = float(i) / 11.0
			var start := top + Vector2(lerpf(-reach, reach, fraction), h * 0.015)
			var end := start + Vector2(sin(i * 2.0) * w * 0.02, h * (0.10 + 0.045 * cos(i * 1.4)))
			draw_polyline(PackedVector2Array([start, start.lerp(end, 0.5) + Vector2(w * 0.015, 0), end]), foliage.darkened(0.12), maxf(1.5, h * 0.006), true)

	# A short, deterministic seasonal weather burst; no permanent particle loop.
	if _weather > 0.0:
		_draw_weather(w, h, phase)

	if _hazard_strength > 0.0:
		_draw_hazard(w, h, top, reach)

	# Health bar remains legible on every palette.
	var bar := Rect2(w * 0.18, h * 0.947, w * 0.64, maxf(5.0, h * 0.022))
	draw_rect(bar, Color("#131b1a"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * health, bar.size.y)), Color("#d27366").lerp(Color("#9cc47b"), health))

func _draw_weather(w: float, h: float, phase: int) -> void:
	var alpha: float = sin(PI * _weather) * 0.72
	for i in range(24):
		var x: float = fposmod(float(i) * 0.618 + _weather_elapsed * (0.12 if phase == 2 else 0.035), 1.0) * w
		var y: float = fposmod(float(i) * 0.371 + _weather_elapsed * (0.8 if phase == 0 else 0.22), 1.0) * h * 0.73
		var pos := Vector2(x, y)
		match phase:
			0:
				draw_line(pos, pos + Vector2(-w * 0.015, h * 0.055), Color(0.7, 0.86, 0.87, alpha), 1.8, true)
			1:
				draw_circle(pos, 2.0 + float(i % 3), Color(1.0, 0.87, 0.48, alpha))
			2:
				var drift := Vector2(cos(i + _weather_elapsed * 5.0), sin(i + _weather_elapsed * 5.0)) * 5.0
				draw_line(pos - drift, pos + drift, Color(0.94, 0.65, 0.28, alpha), 4.0, true)
			3:
				draw_circle(pos, 2.0 + float(i % 2), Color(0.92, 0.96, 1.0, alpha))

func _draw_hazard(w: float, h: float, top: Vector2, reach: float) -> void:
	var alpha: float = sin(PI * _hazard_strength) * 0.68
	match _hazard:
		"drought":
			draw_rect(Rect2(0, h * 0.75, w, h * 0.19), Color(0.8, 0.48, 0.23, alpha * 0.25))
			for i in range(8):
				var x: float = w * (0.06 + float(i) * 0.125)
				var y: float = h * (0.79 + 0.035 * sin(i * 2.1))
				draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + w * 0.024, y + h * 0.022), Vector2(x - w * 0.01, y + h * 0.048)]), Color(0.9, 0.68, 0.39, alpha), 2.0, true)
		"pest":
			for i in range(12):
				var angle: float = float(i) * 2.399963 + _hazard_time * 4.0
				var pos := top + Vector2(cos(angle) * reach * 1.15, sin(angle) * h * 0.12)
				draw_circle(pos, 3.0, Color(0.15, 0.08, 0.04, alpha))
				draw_line(pos - Vector2(5, 2), pos + Vector2(5, -2), Color(0.87, 0.72, 0.43, alpha), 1.5, true)
		"frost":
			for i in range(18):
				var angle: float = float(i) * 2.399963
				var pos := top + Vector2(cos(angle) * reach, sin(angle) * h * 0.16)
				draw_line(pos - Vector2(5, 0), pos + Vector2(5, 0), Color(0.84, 0.94, 1.0, alpha), 1.6, true)
				draw_line(pos - Vector2(0, 5), pos + Vector2(0, 5), Color(0.84, 0.94, 1.0, alpha), 1.6, true)
		"protected":
			draw_arc(top, maxf(reach * 1.2, h * 0.16), 0.0, TAU, 48, Color(0.91, 0.83, 0.49, alpha), 3.0, true)
		_:
			draw_arc(top, maxf(reach, h * 0.14), 0.0, TAU, 32, Color(0.9, 0.51, 0.38, alpha), 2.0, true)
