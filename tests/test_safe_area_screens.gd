extends SceneTree
## Exercise real scene safe-area wiring at the logical Android canvas size.

const SafeArea = preload("res://scripts/util/SafeArea.gd")
const INSETS := Vector4(18, 64, 12, 32)
var failures: int = 0

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _offsets(control: Control) -> Vector4:
	return Vector4(control.offset_left, control.offset_top, control.offset_right, control.offset_bottom)

func _anchors(control: Control) -> Vector4:
	return Vector4(control.anchor_left, control.anchor_top, control.anchor_right, control.anchor_bottom)

func _inspect_text_controls(node: Node, safe: Rect2, context: String) -> void:
	if (node is Label or node is Button) and node.visible:
		var bounds: Rect2 = node.get_global_rect()
		# Allow sub-pixel container rounding while ensuring text and actions stay reachable.
		_expect(safe.grow(1.0).encloses(bounds), context + ": text/control outside safe region: " + str(node.name) + " " + str(bounds))
	for child in node.get_children():
		_inspect_text_controls(child, safe, context)

func _check_scene(viewport: SubViewport, name: String, paths: Array[String]) -> void:
	var packed: PackedScene = load("res://scenes/" + name + ".tscn")
	var screen: Control = packed.instantiate()
	viewport.add_child(screen)
	await process_frame
	await process_frame
	var originals: Array[Vector4] = []
	for path in paths:
		originals.append(_offsets(screen.get_node(path)))
	SafeArea.set_test_insets(INSETS)
	screen.resized.emit()
	await process_frame
	await process_frame
	var safe := Rect2(INSETS.x, INSETS.y, screen.size.x - INSETS.x - INSETS.z, screen.size.y - INSETS.y - INSETS.w)
	for i in range(paths.size()):
		var item: Control = screen.get_node(paths[i])
		var expected: Vector4 = SafeArea.shifted_offsets(originals[i], _anchors(item), INSETS)
		_expect(_offsets(item).is_equal_approx(expected), name + "/" + paths[i] + ": safe offsets")
	_inspect_text_controls(screen, safe, name)
	screen.resized.emit()
	await process_frame
	for i in range(paths.size()):
		var item: Control = screen.get_node(paths[i])
		_expect(_offsets(item).is_equal_approx(SafeArea.shifted_offsets(originals[i], _anchors(item), INSETS)), name + ": repeated refresh must not accumulate padding")
	SafeArea.set_test_insets(Vector4.ZERO)
	screen.resized.emit()
	await process_frame
	for i in range(paths.size()):
		_expect(_offsets(screen.get_node(paths[i])).is_equal_approx(originals[i]), name + ": restore original offsets")
	screen.free()

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	root.add_child(viewport)
	await _check_scene(viewport, "MainMenu", ["TitleLabel", "Subtitle", "ButtonBox", "StatusLabel", "VersionLabel"])
	await _check_scene(viewport, "SeedSelect", ["VBox"])
	var gm: Node = root.get_node("GameManager")
	gm.start_new_run("oak")
	await _check_scene(viewport, "GameScreen", ["TopBar", "Body", "MenuButton"])
	gm.end_run(false)
	await _check_scene(viewport, "GameOver", ["VBox"])
	viewport.free()
	SafeArea.set_test_insets(Vector4.ZERO)
	if failures == 0:
		print("PASS: safe-area integration for all four screens")
	quit(0 if failures == 0 else 1)
