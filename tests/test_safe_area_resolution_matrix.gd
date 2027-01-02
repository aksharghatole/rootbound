extends SceneTree
## Ensure Android safe-area insets stay consistent in logical canvas units
## across common physical resolutions and density scales.

const SafeArea = preload("res://scripts/util/SafeArea.gd")
var failures: int = 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _expect(actual: Vector4, expected: Vector4, label: String) -> void:
	if not actual.is_equal_approx(expected):
		push_error("%s: got %s expected %s" % [label, actual, expected])
		failures += 1


func _run() -> void:
	var logical := Vector2(720, 1280)
	var cases: Array[Dictionary] = [
		{
			"name": "half-scale Android canvas",
			"window": Rect2(0, 0, 360, 640),
			"safe": Rect2(10, 30, 340, 590)
		},
		{
			"name": "native logical canvas",
			"window": Rect2(0, 0, 720, 1280),
			"safe": Rect2(20, 60, 680, 1180)
		},
		{
			"name": "one-and-a-half scale Android canvas",
			"window": Rect2(0, 0, 1080, 1920),
			"safe": Rect2(30, 90, 1020, 1770)
		}
	]
	for item in cases:
		var actual: Vector4 = SafeArea.calculate(item["safe"], item["window"], logical)
		_expect(actual, Vector4(20, 60, 20, 40), String(item["name"]))

	# A centered 16:9 logical canvas in a taller window must measure the
	# cutout from the fitted canvas, not from the outer window origin.
	var tall_window := Rect2(0, 0, 1080, 2280)
	var fitted_safe := Rect2(0, 240, 1080, 2040)
	_expect(
		SafeArea.calculate(fitted_safe, tall_window, logical),
		Vector4(0, 40, 0, 0),
		"letterboxed window reports only the inset intersecting the logical canvas"
	)

	if failures == 0:
		print("PASS: safe-area resolution matrix")
	quit(0 if failures == 0 else 1)
