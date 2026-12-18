extends SceneTree

const SafeArea = preload("res://scripts/util/SafeArea.gd")
var failures := 0

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _expect(actual: Vector4, expected: Vector4, label: String) -> void:
	if not actual.is_equal_approx(expected):
		push_error("%s: got %s expected %s" % [label, actual, expected])
		failures += 1

func _run() -> void:
	var logical := Vector2(720, 1280)
	var window := Rect2(0, 0, 1080, 1920)
	# A one-pixel cutout must round outward, never expose a clipped edge.
	_expect(SafeArea.calculate(Rect2(1, 1, 1078, 1918), window, logical), Vector4(1, 1, 1, 1), "fractional cutout")
	# A taller display has 180 physical pixels of letterbox on each end.
	var tall := Rect2(0, 0, 1080, 2280)
	_expect(SafeArea.calculate(Rect2(0, 181, 1080, 2099), tall, logical), Vector4(0, 1, 0, 0), "one pixel beyond top letterbox")
	_expect(SafeArea.calculate(Rect2(0, 0, 1080, 2099), tall, logical), Vector4(0, 0, 0, 1), "one pixel beyond bottom letterbox")
	_expect(SafeArea.calculate(Rect2(2000, 2000, 100, 100), window, logical), Vector4.ZERO, "disjoint safe rectangle")
	_expect(SafeArea.calculate(Rect2(-10, -10, 1100, 1940), window, logical), Vector4.ZERO, "oversized safe rectangle")
	_expect(SafeArea.calculate(window, Rect2(), logical), Vector4.ZERO, "empty window")
	if failures == 0:
		print("PASS: safe area geometry")
	quit(0 if failures == 0 else 1)
