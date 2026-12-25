extends SceneTree

const SafeArea = preload("res://scripts/util/SafeArea.gd")
var failures: int = 0

func _init() -> void:
	process_frame.connect(_run_tests, CONNECT_ONE_SHOT)

func _expect(actual: Vector4, expected: Vector4, name: String) -> void:
	if not actual.is_equal_approx(expected):
		push_error("%s: got %s, expected %s" % [name, actual, expected])
		failures += 1

func _run_tests() -> void:
	var logical := Vector2(720, 1280)
	var window := Rect2(0, 0, 1080, 1920)
	_expect(SafeArea.calculate(window, window, logical), Vector4.ZERO, "no cutout")
	_expect(SafeArea.calculate(Rect2(30, 90, 1020, 1770), window, logical), Vector4(20, 60, 20, 40), "all four insets")
	_expect(SafeArea.calculate(Rect2(0, 100, 1080, 2080), Rect2(0, 0, 1080, 2280), logical), Vector4.ZERO, "cutout entirely in letterbox")
	_expect(SafeArea.calculate(Rect2(), window, logical), Vector4.ZERO, "invalid safe rectangle")
	_expect(SafeArea.calculate(Rect2(1200, 0, 100, 100), window, logical), Vector4.ZERO, "safe rectangle outside window")
	_expect(SafeArea.calculate(Rect2(0.5, 0.5, 1079, 1919), window, logical), Vector4(1, 1, 1, 1), "subpixel cutout rounds inward to a safe logical pixel")
	_expect(SafeArea.calculate(Rect2(110, 290, 1020, 1770), Rect2(80, 200, 1080, 1920), logical), Vector4(20, 60, 20, 40), "offset window")
	_expect(SafeArea.calculate(Rect2(-1800, 60, 1800, 960), Rect2(-1920, 0, 1920, 1080), Vector2(1280, 720)), Vector4(80, 40, 0, 40), "negative window origin")
	_expect(SafeArea.calculate(Rect2(-200, -30, 2100, 1140), Rect2(-100, 0, 1920, 1080), Vector2(1280, 720)), Vector4.ZERO, "safe rectangle extending beyond window is clipped")
	_expect(SafeArea.calculate(Rect2(100, 0, 1720, 1080), Rect2(0, 0, 1920, 1080), Vector2(1280, 720)), Vector4(67, 0, 67, 0), "landscape side cutouts")
	_expect(SafeArea.calculate(Rect2(100, 0, 1720, 1080), Rect2(0, 0, 1920, 1080), logical), Vector4.ZERO, "portrait canvas in landscape letterbox")
	_expect(SafeArea.calculate(window, window, Vector2.ZERO), Vector4.ZERO, "invalid logical canvas")
	_expect(SafeArea.calculate(window, window, Vector2(INF, 1280)), Vector4.ZERO, "nonfinite logical canvas")
	_expect(SafeArea.calculate(Rect2(NAN, 0, 1080, 1920), window, logical), Vector4.ZERO, "nonfinite safe rectangle")
	_expect(SafeArea.calculate(window, Rect2(0, 0, INF, 1920), logical), Vector4.ZERO, "nonfinite window")
	_expect(SafeArea.calculate(Rect2(0, 0, 1e30, 1e30), Rect2(0, 0, 1e30, 1e30), Vector2(1e-30, 1e-30)), Vector4.ZERO, "extreme finite scale stays safe")
	var insets := Vector4(20, 60, 10, 40)
	_expect(SafeArea.shifted_offsets(Vector4(20, 80, -20, -20), Vector4(0, 0, 1, 1), insets), Vector4(40, 140, -30, -60), "body offsets")
	_expect(SafeArea.shifted_offsets(Vector4(-200, -140, 200, 140), Vector4(0.5, 0.5, 0.5, 0.5), insets), Vector4(-195, -130, 205, 150), "centered controls")
	_expect(SafeArea.shifted_offsets(Vector4(5, 6, 7, 8), Vector4(0, 0, 0, 0), insets), Vector4(25, 66, 27, 68), "top-left anchored controls use left and top insets")
	_expect(SafeArea.shifted_offsets(Vector4(5, 6, 7, 8), Vector4(1, 0, 1, 0), insets), Vector4(-5, 66, -3, 68), "top-right anchored controls use right and top insets")
	_expect(SafeArea.shifted_offsets(Vector4(5, 6, 7, 8), Vector4(0, 1, 0, 1), insets), Vector4(25, -34, 27, -32), "bottom-left anchored controls use left and bottom insets")
	_expect(SafeArea.shifted_offsets(Vector4(5, 6, 7, 8), Vector4(1, 1, 1, 1), insets), Vector4(-5, -34, -3, -32), "bottom-right anchored controls use right and bottom insets")
	_expect(SafeArea.shifted_offsets(Vector4(5, 6, 7, 8), Vector4(0.25, 0.75, 0.75, 0.25), insets), Vector4(17.5, -9, 4.5, 43), "fractional anchors interpolate each edge independently")
	var screen := Control.new()
	root.add_child(screen)
	_expect(SafeArea.margins(screen), Vector4.ZERO, "headless fallback")
	var child := Control.new()
	screen.add_child(child)
	child.offset_left = 20
	child.offset_top = 80
	child.offset_right = 120
	child.offset_bottom = 180
	SafeArea.set_test_insets(Vector4(20, 60, 10, 40))
	var unrelated := Node.new()
	var outside := Control.new()
	root.add_child(outside)
	var tracked_controls: Array = [null, 42, "invalid", Vector2.ZERO, unrelated, outside, child, child]

	SafeArea.attach(screen, tracked_controls)
	tracked_controls.clear()
	unrelated.free()
	outside.reparent(screen, false)
	screen.resized.emit()
	_expect(Vector4(outside.offset_left, outside.offset_top, outside.offset_right, outside.offset_bottom), Vector4.ZERO, "unrelated control never registered")
	outside.free()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(40, 140, 140, 240), "attached cutout")
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(40, 140, 140, 240), "resize does not accumulate margins")
	# Anchor changes after attachment must be reflected without accumulating offsets.
	child.anchor_left = 1.0
	child.anchor_right = 1.0
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(10, 140, 110, 240), "anchor changes refresh safe-area edge selection")
	child.anchor_left = 0.0
	child.anchor_right = 0.0
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(40, 140, 140, 240), "restoring anchors restores original inset mapping")
	SafeArea.set_test_insets(Vector4(0, 12, 30, 0))
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(20, 92, 120, 192), "changed cutout replaces previous margins")
	SafeArea.set_test_insets(Vector4.ZERO)
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(20, 80, 120, 180), "restore original offsets")
	child.reparent(root, false)
	SafeArea.set_test_insets(Vector4(20, 60, 10, 40))
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(20, 80, 120, 180), "detached control is not shifted")
	child.reparent(screen, false)
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(40, 140, 140, 240), "reattached control reapplies current safe-area margins")
	child.reparent(root, false)
	SafeArea.set_test_insets(Vector4(0, 12, 30, 0))
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(40, 140, 140, 240), "detached control ignores changed margins")
	child.reparent(screen, false)
	screen.resized.emit()
	_expect(Vector4(child.offset_left, child.offset_top, child.offset_right, child.offset_bottom), Vector4(20, 92, 120, 192), "reattached control uses latest margins without accumulating")
	SafeArea.set_test_insets(Vector4.ZERO)
	child.free()
	screen.resized.emit()
	screen.free()
	if failures == 0:
		print("PASS: safe area")
	quit(0 if failures == 0 else 1)
