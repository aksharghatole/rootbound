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
	# Mixed anchors must preserve the original spacing relative to the safe canvas.
	var original := Vector4(12, 24, -16, -32)
	var anchors := Vector4(0.25, 0.25, 0.75, 0.75)
	var insets := Vector4(40, 80, 20, 40)
	_expect(SafeArea.shifted_offsets(original, anchors, insets), Vector4(37, 74, -21, -42), "mixed anchors")
	_expect(SafeArea.shifted_offsets(original, anchors, Vector4.ZERO), original, "zero insets preserve offsets")
	# A control pinned to the bottom right must translate, not shrink.
	_expect(SafeArea.shifted_offsets(original, Vector4.ONE, insets), Vector4(-8, -16, -36, -72), "bottom right pin")
	# A top-left pin similarly retains its original width and height.
	_expect(SafeArea.shifted_offsets(original, Vector4.ZERO, insets), Vector4(52, 104, 24, 48), "top left pin")
	if failures == 0:
		print("PASS: safe area anchor invariants")
	quit(0 if failures == 0 else 1)
