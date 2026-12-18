extends RefCounted
## Converts physical Android cutout insets to the logical canvas.
## Vector4 order: left, top, right, bottom.

static var _headless_insets: Vector4 = Vector4.ZERO

# Only headless tests can override physical display margins.
static func set_test_insets(insets: Vector4) -> void:
	if DisplayServer.get_name() == "headless":
		_headless_insets = insets


static func calculate(safe_rect: Rect2, window_rect: Rect2, logical_size: Vector2) -> Vector4:
	if not logical_size.is_finite() or not window_rect.is_finite() or not safe_rect.is_finite():
		return Vector4.ZERO
	if logical_size.x <= 0 or logical_size.y <= 0 or not window_rect.has_area() or not safe_rect.has_area():
		return Vector4.ZERO
	# Match project.godot's aspect=keep: exclude letterboxing before computing margins.
	var factor: float = minf(window_rect.size.x / logical_size.x, window_rect.size.y / logical_size.y)
	if not is_finite(factor) or factor <= 0.0:
		return Vector4.ZERO
	var fitted_size: Vector2 = logical_size * factor
	if not fitted_size.is_finite() or fitted_size.x <= 0.0 or fitted_size.y <= 0.0:
		return Vector4.ZERO
	var fitted := Rect2(window_rect.position + (window_rect.size - fitted_size) * 0.5, fitted_size)
	if not fitted.is_finite():
		return Vector4.ZERO
	var visible: Rect2 = fitted.intersection(safe_rect)
	if not visible.has_area():
		return Vector4.ZERO
	return Vector4(
		ceilf((visible.position.x - fitted.position.x) / factor),
		ceilf((visible.position.y - fitted.position.y) / factor),
		ceilf((fitted.end.x - visible.end.x) / factor),
		ceilf((fitted.end.y - visible.end.y) / factor)
	)


static func margins(screen: Control) -> Vector4:
	if DisplayServer.get_name() == "headless":
		return _headless_insets
	if not OS.has_feature("android"):
		return Vector4.ZERO
	var window: Window = screen.get_window()
	var bounds := Rect2(Vector2(window.position), Vector2(window.size))
	return calculate(Rect2(DisplayServer.get_display_safe_area()), bounds, screen.size)


static func shifted_offsets(original: Vector4, anchors: Vector4, insets: Vector4) -> Vector4:
	# Preserve every control's original anchor and spacing within the safe rectangle.
	return original + Vector4(
		lerpf(insets.x, -insets.z, anchors.x),
		lerpf(insets.y, -insets.w, anchors.y),
		lerpf(insets.x, -insets.z, anchors.z),
		lerpf(insets.y, -insets.w, anchors.w)
	)


static func attach(screen: Control, controls: Array) -> void:
	var tracked: Array = []
	var originals: Array[Vector4] = []
	for item in controls:
		if typeof(item) != TYPE_OBJECT:
			continue
		if not is_instance_valid(item) or not item is Control or tracked.has(item):
			continue
		var control: Control = item
		if not screen.is_ancestor_of(control):
			continue
		tracked.append(control)
		originals.append(Vector4(control.offset_left, control.offset_top, control.offset_right, control.offset_bottom))
	var refresh := func() -> void:
		var insets: Vector4 = margins(screen)
		for i in range(tracked.size()):
			if not is_instance_valid(tracked[i]):
				continue
			var control: Control = tracked[i]
			if not screen.is_ancestor_of(control):
				continue
			var anchors := Vector4(control.anchor_left, control.anchor_top, control.anchor_right, control.anchor_bottom)
			var offsets := shifted_offsets(originals[i], anchors, insets)
			control.offset_left = offsets.x
			control.offset_top = offsets.y
			control.offset_right = offsets.z
			control.offset_bottom = offsets.w
	screen.resized.connect(refresh)
	refresh.call()
