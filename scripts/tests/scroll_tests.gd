extends SceneTree

# Swipe-to-scroll on every scrolling screen. Run headless:
#   godot --headless -s res://scripts/tests/scroll_tests.gd --path .
#
# Sends real touch events through the viewport: a swipe that starts on a
# row must scroll and not press it, and a slightly shaky tap must still
# press it. Opens no file and saves nothing.

const _ROWS := 40

var _fails: int = 0
var _presses: int = 0

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	# Headless has no touchscreen, and ScrollContainer ignores drags then.
	Input.emulate_touch_from_mouse = true
	root.size = Vector2i(720, 1280)
	await process_frame

	await _test_kifu_library()
	await _test_move_history()
	await _test_avatar_picker()
	await _test_credits()

	if _fails > 0:
		push_error("FAILED %d check(s)" % _fails)
	else:
		print("All scroll tests passed")
	quit(1 if _fails > 0 else 0)

func _test_kifu_library() -> void:
	var s: Control = await _open("res://scenes/KifuLibrary.tscn")
	var list: Control = s.get_node("%RowList")
	for c in list.get_children():
		c.free()
	for i in _ROWS:
		var row: Control = s._build_row({path = "user://no_such_%d.kif" % i, name = "x", mtime = 0})
		for b: Button in row.get_children():
			_count_presses_only(b)
		list.add_child(row)
	await _settle()
	var scroll: ScrollContainer = list.get_parent()
	await _check("kifu library, row", scroll, list.get_child(3).get_child(0))
	await _check("kifu library, 削除", scroll, list.get_child(3).get_child(1))
	await _close(s)

func _test_move_history() -> void:
	var s: Control = await _open("res://scenes/MoveHistoryDialog.tscn")
	var lines := PackedStringArray()
	for i in _ROWS:
		lines.append("%d ７六歩" % (i + 1))
	await s.show_with(lines, _ROWS)
	var list: Control = s.get_node("%RowList")
	for b: Button in list.get_children():
		_count_presses_only(b)
	await _settle()
	await _check("move history", list.get_parent(), list.get_child(6))
	await _close(s)

func _test_avatar_picker() -> void:
	var s: Control = await _open("res://scenes/AvatarPicker.tscn")
	var grid: Control = s.get_node("%Grid")
	for b: Button in grid.get_children():
		_count_presses_only(b)
	# Everything fits on a tall screen; shrink the area so it scrolls.
	var scroll: ScrollContainer = s.get_node("%Scroll")
	scroll.custom_minimum_size.y = 400
	await _settle()
	await _check("avatar picker", scroll, grid.get_child(5))
	await _close(s)

func _test_credits() -> void:
	var s: Control = await _open("res://scenes/Credits.tscn")
	var scroll: ScrollContainer = s.get_node("Layout/ScrollPanel/Scroll")
	await _settle()
	await _check("credits", scroll, null)
	await _close(s)

# Swipe up from `target` (or the middle of the area), then tap it.
func _check(what: String, scroll: ScrollContainer, target: Button) -> void:
	scroll.scroll_vertical = 0
	await _settle()
	var from := scroll.get_global_rect().get_center()
	if target != null:
		from = target.get_global_rect().get_center()
	_presses = 0
	await _touch(from, Vector2(0, -200))
	_expect(scroll.scroll_vertical > 50, what + ": swipe scrolls")
	_expect(_presses == 0, what + ": swipe does not press the button")
	if target == null:
		return
	await create_timer(1.0).timeout  # let the fling stop
	scroll.scroll_vertical = 0
	await _settle()
	_presses = 0
	await _touch(target.get_global_rect().get_center(), Vector2(3, -6))
	_expect(_presses == 1, what + ": shaky tap presses the button")

# A finger down, moved by `delta` in steps, then up. The engine derives
# the mouse events from the touch, as on Android.
func _touch(from: Vector2, delta: Vector2) -> void:
	const STEPS := 10
	_send_touch(from, true)
	await process_frame
	for i in STEPS:
		var drag := InputEventScreenDrag.new()
		drag.position = from + delta * float(i + 1) / STEPS
		drag.relative = delta / STEPS
		Input.parse_input_event(drag)
		await process_frame
	_send_touch(from + delta, false)
	await _settle()

func _send_touch(pos: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.position = pos
	t.pressed = pressed
	Input.parse_input_event(t)

# Replace the real action (open / delete / select) with a counter.
func _count_presses_only(b: Button) -> void:
	for c in b.pressed.get_connections():
		b.pressed.disconnect(c.callable)
	b.pressed.connect(func() -> void: _presses += 1)

func _open(path: String) -> Control:
	var s: Control = (load(path) as PackedScene).instantiate()
	root.add_child(s)
	await _settle()
	return s

func _close(s: Node) -> void:
	s.queue_free()
	await process_frame

func _settle() -> void:
	for i in 3:
		await process_frame

func _expect(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1
