extends Node

# Lets a PC play the human side of an AI game with USI moves, for testing
# and for evaluating the characters without reading the screen. A helper
# for developers only: GameController adds it in debug builds, and only
# when it is switched on (see enabled()). docs/usi-engine.md has the setup.
#
# One text line per message, one PC at a time.
#   PC -> app:  state | new | move <usi>
#   app -> PC:  state <ply> <human|ai|over> <sfen>
#               moved <ply> <human|ai> <usi>
#               undone <ply>
#               gameover <reason>
#               error <reason>

const PORT := 47200
const FLAG_FILE := "user://debug_link"
const MAX_LINE := 256

var _game: Control = null
var _server := TCPServer.new()
var _peer: StreamPeerTCP = null
var _buffer := ""
var _ply: int = 0
var _was_over: bool = false
# Answered as soon as the core is free (see _core_busy).
var _state_wanted: bool = false

# Off unless asked for, even in a debug build: any app on the phone can
# reach a local port.
static func enabled() -> bool:
	return OS.is_debug_build() and (FileAccess.file_exists(FLAG_FILE)
		or "--debug-link" in OS.get_cmdline_user_args())

func setup(game: Control) -> void:
	_game = game
	_ply = int(game._core.move_log_size())
	_was_over = game._game_over
	game.move_applied.connect(_on_move_applied)
	# This device only; the PC comes in through `adb forward`.
	var err := _server.listen(PORT, "127.0.0.1")
	if err != OK:
		push_warning("debug link: cannot listen on %d (%s)" % [PORT, error_string(err)])
		return
	print("[debug link] listening on 127.0.0.1:%d" % PORT)

func _exit_tree() -> void:
	_server.stop()

func _process(_delta: float) -> void:
	if not _server.is_listening():
		return
	if _server.is_connection_available():
		# A new connection replaces the old one, so a crashed PC script
		# never locks the next one out.
		_peer = _server.take_connection()
		_peer.set_no_delay(true)
		_buffer = ""
		_state_wanted = true
	_report_changes()
	_read_commands()

func _read_commands() -> void:
	if _peer == null:
		return
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_peer = null
		return
	var n := _peer.get_available_bytes()
	if n <= 0:
		return
	_buffer += _peer.get_string(n)
	while _buffer.contains("\n"):
		var line := _buffer.get_slice("\n", 0).strip_edges()
		_buffer = _buffer.substr(_buffer.find("\n") + 1)
		_handle(line)
	if _buffer.length() > MAX_LINE:
		_buffer = ""
		_send("error line too long")

func _handle(line: String) -> void:
	match line.get_slice(" ", 0):
		"state":
			_state_wanted = true
		"new":
			if _game._lan:
				_send("error not in a LAN game")
				return
			_game._gameover_dialog.hide()
			_game._promo_dialog.hide()
			_game._reset_game()
			_ply = 0
			_was_over = false
			_state_wanted = true
		"move":
			var why := _play(line.get_slice(" ", 1))
			if why != "":
				_send("error " + why)
		_:
			_send("error unknown command")

# Same checks as a move from a LAN peer: the rules decide, then it takes
# the path of a tapped move. Returns why it was refused, or "".
func _play(usi: String) -> String:
	if _core_busy() or _turn() != "human":
		return "not the human's turn"
	if _game._in_review or not _game._pending_move.is_empty():
		return "a review or a question is open"
	var core: Object = _game._core
	var m: Variant = core.usi_to_move(usi)
	if m == null or not bool(core.is_legal_move(m)):
		return "illegal move"
	_game._commit_move(m)
	return ""

func _turn() -> String:
	if _game._game_over:
		return "over"
	if _game._lan:
		return "lan"
	return "ai" if Settings.side_is_ai(bool(_game._core.side_to_move_gote())) else "human"

# Also called for moves made by tapping.
func _on_move_applied(m: Dictionary, by_ai: bool) -> void:
	_ply = int(_game._core.move_log_size())
	_send("moved %d %s %s" % [_ply, "ai" if by_ai else "human", _game._core.move_to_usi(m)])

# A search holds the core until it is done, and any call to it from here
# would freeze the screen for that long.
func _core_busy() -> bool:
	return _game._thinking or _game._teacher_thinking

func _report_changes() -> void:
	if _game._game_over and not _was_over:
		_send("gameover " + str(_game._gameover_text).replace("\n", " "))
	_was_over = _game._game_over
	if _core_busy():
		return
	var ply := int(_game._core.move_log_size())
	if ply < _ply:
		_send("undone %d" % ply)
	_ply = ply
	if _state_wanted:
		_state_wanted = false
		_send("state %d %s %s" % [ply, _turn(), _game._core.to_sfen()])

func _send(line: String) -> void:
	if _peer != null and _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_peer.put_data((line + "\n").to_utf8_buffer())
