extends SceneTree

# What the game screen shows around the board. Run headless:
#   godot --headless -s res://scripts/tests/game_screen_tests.gd --path .
#
# Plays on the real Main scene in 人対人 mode, with sandboxed save files.

const _SAVE := "user://test_game_screen_save.cfg"
const _PREFS := "user://test_game_screen_prefs.cfg"
const _PieceScript := preload("res://scripts/game/Piece.gd")
# 先手 mates with 金打 at 5二, held up by the pawn on 5三.
const _MATE_IN_ONE := "4k4/9/4P4/9/9/9/9/9/4K4 b G 1"

var _fails: int = 0
var _settings: Node

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	root.size = Vector2i(720, 1280)
	await process_frame
	# By path: the autoload names are unknown when a -s script compiles.
	_settings = root.get_node("Settings")
	_settings._set_storage_paths_for_test(_SAVE, _PREFS)
	_settings.mode = _settings.Mode.H_VS_H

	await _test_review_marks_its_own_move()
	await _test_status_after_mate()

	for path: String in [_SAVE, _PREFS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if _fails > 0:
		push_error("FAILED %d check(s)" % _fails)
	else:
		print("All game screen tests passed")
	quit(1 if _fails > 0 else 0)

func _test_review_marks_its_own_move() -> void:
	var g: Control = await _open("")
	_move(g, Vector2i(7, 7), Vector2i(7, 6))
	_move(g, Vector2i(3, 3), Vector2i(3, 4))
	_move(g, Vector2i(2, 7), Vector2i(2, 6))
	_check("live game marks the last move", g._board_view._last_move_keys,
		[Vector2i(2, 7), Vector2i(2, 6)])
	g._on_history_ply_selected(1)
	_check("move 1 marks move 1", g._board_view._last_move_keys,
		[Vector2i(7, 7), Vector2i(7, 6)])
	g._on_history_ply_selected(0)
	_check("the starting position marks nothing", g._board_view._last_move_keys, [])
	g._on_history_back_to_live()
	_check("back in the live game", g._board_view._last_move_keys,
		[Vector2i(2, 7), Vector2i(2, 6)])
	await _close(g)

func _test_status_after_mate() -> void:
	var g: Control = await _open(_MATE_IN_ONE)
	g._on_hand_tapped(_PieceScript.Kind.GOLD, false)
	g._on_board_tapped(5, 2)
	_check("the game is over", g._game_over, true)
	_check("status names the winner", g._status.text, "詰み 先手の勝ち")
	var sound: Node = root.get_node("SoundManager")
	_check("the jingle is asked for", sound._music_name, "game_over")
	g._on_history_ply_selected(0)
	g._on_history_back_to_live()
	_check("and still does after a look back", g._status.text, "詰み 先手の勝ち")
	g._on_restart()
	_check("another game brings the game theme back", sound._music_name, "game")
	g._end_game("相手が対局をやめました — 中断", "")
	_check("a game broken off ends in silence", sound._music_name, "")
	await _close(g)

func _move(g: Control, from: Vector2i, to: Vector2i) -> void:
	g._on_board_tapped(from.x, from.y)
	g._on_board_tapped(to.x, to.y)

func _open(sfen: String) -> Control:
	_settings.resume_sfen = sfen
	var g: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	await process_frame
	return g

func _close(g: Control) -> void:
	g.queue_free()
	await process_frame

func _check(name: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok   %s" % name)
	else:
		_fails += 1
		push_error("  FAIL %s: got %s, want %s" % [name, got, want])
