extends Control

# Pure-review viewer for a saved .kif file. Replays from start to ply N
# on a private ShogiCore each step — no AI, no input on the board.
# v1 ships with first/prev/next/last buttons; tap-a-row jumping via the
# MoveHistoryDialog can land in v2 once the share/return-to-live buttons
# learn a "review-only" mode.

const PieceScript := preload("res://scripts/game/Piece.gd")

@onready var _board_view = %BoardView
@onready var _sente_hand = %SenteHand
@onready var _gote_hand = %GoteHand
@onready var _filename_label: Label = %FilenameLabel
@onready var _ply_label: Label = %PlyLabel
@onready var _analysis_label: Label = %AnalysisLabel
@onready var _eval_graph: Control = %EvalGraph
@onready var _back_btn: Button = %BackButton
@onready var _analyze_btn: Button = %AnalyzeButton
@onready var _first_btn: Button = %FirstButton
@onready var _prev_btn: Button = %PrevButton
@onready var _next_btn: Button = %NextButton
@onready var _last_btn: Button = %LastButton

const Analyzer := preload("res://scripts/KifuAnalyzer.gd")

var _core: Object
var _packed: PackedInt32Array = PackedInt32Array()
var _ply: int = 0
# One entry per played move (so size == _packed.size()) once analysis
# completes; null entries mark plies the search couldn't evaluate (e.g.
# terminal positions returning no legal moves).
var _analyses: Array = []
var _analyzing: bool = false
var _breath_tween: Tween = null
# Whole-game analysis runs on this worker with its own ShogiCore, so the
# screen stays responsive. Progress is a plain int the UI polls.
var _analysis_thread: Thread = null
var _analysis_stop: RefCounted = null
var _analysis_progress: int = 0
# Shown instead of the analysis line when the file can't be read or
# replayed; empty when all is well.
var _load_error: String = ""

func _ready() -> void:
	# Consume the one-shot start ply up front, so an early return below
	# can't leave it for the next file the player opens.
	var start_ply: int = Settings.review_start_ply
	Settings.review_start_ply = -1
	if not ClassDB.class_exists("ShogiCore"):
		push_error("ShogiCore GDExtension not loaded")
		_pop_back()
		return
	if Settings.review_kif_path == "":
		push_warning("kifu reviewer: no path; returning to library")
		_pop_back()
		return
	var path: String = Settings.review_kif_path
	Settings.review_kif_path = ""  # consume
	_filename_label.text = path.get_file()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("kifu reviewer: cannot open %s" % path)
		_pop_back()
		return
	var text := f.get_as_text()
	f.close()

	_core = ClassDB.instantiate("ShogiCore")
	_packed = _core.parse_kif_to_packed(text)
	if _packed.is_empty():
		_load_error = "棋譜を読み込めませんでした"
	# Start at the final position so the user sees the latest game state
	# first, then can rewind for study.
	_ply = _packed.size()
	if start_ply >= 0:
		# Opened from the 対局終了 dialog on a specific move.
		_ply = clampi(start_ply, 0, _packed.size())
	_replay_to_ply()

	_back_btn.pressed.connect(_pop_back)
	_analyze_btn.pressed.connect(_on_analyze)
	_analyze_btn.disabled = _packed.is_empty()
	_first_btn.pressed.connect(func(): _set_ply(0))
	_prev_btn.pressed.connect(func(): _set_ply(_ply - 1))
	_next_btn.pressed.connect(func(): _set_ply(_ply + 1))
	_last_btn.pressed.connect(func(): _set_ply(_packed.size()))
	_eval_graph.ply_selected.connect(_on_graph_ply_selected)

	get_viewport().size_changed.connect(_refit_board)
	_refit_board()

var _back_handled_frame: int = -1

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	_handle_back()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()

func _handle_back() -> void:
	var f: int = Engine.get_process_frames()
	if _back_handled_frame == f:
		return
	_back_handled_frame = f
	_pop_back()

func _pop_back() -> void:
	_stop_analysis()
	SceneTransition.go_to("res://scenes/KifuLibrary.tscn")

func _exit_tree() -> void:
	_stop_analysis()

# Abandon a running analysis and join its thread (at most one playout away).
func _stop_analysis() -> void:
	if _analysis_thread != null:
		_analysis_stop.request()
		_analysis_thread.wait_to_finish()
		_analysis_thread = null
		_analyzing = false
	_stop_breathing()

func _set_ply(n: int) -> void:
	var clamped: int = clamp(n, 0, _packed.size())
	if clamped == _ply:
		return
	_ply = clamped
	_replay_to_ply()

func _replay_to_ply() -> void:
	var prefix: PackedInt32Array = _packed.slice(0, _ply)
	if not bool(_core.apply_packed(prefix)):
		push_warning("kifu reviewer: apply_packed failed at ply %d" % _ply)
		_load_error = "この棋譜は再生できません"
	elif not _packed.is_empty():
		_load_error = ""
	_board_view.render(_core)
	_sente_hand.render(_core)
	_gote_hand.render(_core)
	# Highlight the move that brought us to this ply, same blue overlay
	# the in-game scene uses. Drops surface only the to-square (matching
	# GameController._refresh_last_move_hint).
	if _ply == 0:
		_board_view.clear_last_move()
	else:
		var last: Dictionary = Analyzer.decode_packed_move(_packed[_ply - 1])
		var from: Vector2i = Vector2i.ZERO
		if not last.has("drop_kind"):
			from = Vector2i(last["from"])
		_board_view.show_last_move(from, Vector2i(last["to"]))
	_ply_label.text = "%d / %d 手目" % [_ply, _packed.size()]
	_first_btn.disabled = _ply == 0 or _analyzing
	_prev_btn.disabled = _ply == 0 or _analyzing
	_next_btn.disabled = _ply == _packed.size() or _analyzing
	_last_btn.disabled = _ply == _packed.size() or _analyzing
	_refresh_analysis_label()
	_eval_graph.set_ply(_ply)

func _on_graph_ply_selected(ply: int) -> void:
	if not _analyzing:
		_set_ply(ply)

# Picks the analysis row matching the move that brought us to `_ply`
# (i.e. _packed[_ply - 1]) and renders the badge / win-rate. Hides the
# label while at the starting position or when no analysis has run yet.
func _refresh_analysis_label() -> void:
	if _load_error != "":
		_analysis_label.text = _load_error
		_analysis_label.add_theme_color_override("font_color", Color(1, 0.55, 0.5, 1))
		_analysis_label.visible = true
		return
	if _analyses.is_empty() or _ply == 0 or _ply > _analyses.size():
		_analysis_label.visible = false
		return
	var entry: Dictionary = _analyses[_ply - 1] if _analyses[_ply - 1] != null else {}
	if entry.is_empty():
		_analysis_label.visible = false
		return
	var badge_text: String = ""
	var color: Color = Color(0.95, 0.88, 0.6, 1)
	match String(entry["classification"]):
		"good":
			badge_text = "◎ 好手"
			color = Color(0.6, 0.95, 0.55, 1)
		"questionable":
			badge_text = "△ 疑問手"
			color = Color(0.95, 0.85, 0.45, 1)
		"blunder":
			badge_text = "× 悪手"
			color = Color(1, 0.55, 0.5, 1)
	var winrate_pct: int = roundi(float(entry["sente_winrate"]) * 100.0)
	var delta_pct: int = roundi(float(entry["delta"]) * 100.0)
	var parts: Array[String] = ["先手勝率 %d%%" % winrate_pct]
	if badge_text != "":
		parts.append(badge_text)
	if delta_pct >= 5:
		parts.append("(-%d%%)" % delta_pct)
	# Only nudge the user toward the engine's pick when their move was
	# meaningfully worse — surfacing 推奨 on every neutral move would be
	# nagging.
	var classification: String = String(entry["classification"])
	var best_kifu: String = String(entry.get("best_kifu", ""))
	if best_kifu != "" and (classification == "questionable" or classification == "blunder"):
		parts.append("推奨: %s" % best_kifu)
	_analysis_label.text = "  ".join(parts)
	_analysis_label.add_theme_color_override("font_color", color)
	_analysis_label.visible = true

# --- analysis -------------------------------------------------------------

func _on_analyze() -> void:
	if _analyzing or _packed.is_empty():
		return
	_analyzing = true
	# Keep the button visually enabled while running so the "解析中" text
	# stays bright against the dark theme; the _analyzing guard above
	# already swallows extra taps.
	_set_analyze_text_alpha(1.0)
	_start_breathing()
	_first_btn.disabled = true
	_prev_btn.disabled = true
	_next_btn.disabled = true
	_last_btn.disabled = true

	_analysis_stop = ClassDB.instantiate("SearchStop")
	_analysis_progress = 0
	_analysis_thread = Thread.new()
	_analysis_thread.start(_run_analysis.bind(_packed, Settings.model_absolute_path(), _analysis_stop))

const _ANALYZING_COLOR := Color(0.55, 1.0, 0.65, 1)
const _BREATH_HALF_SEC := 0.8   # one inhale (or exhale); a full breath is 1.6 s
const _BREATH_MIN_ALPHA := 0.35
# After the tap the button sits in its hover / focus state on Android
# (touch is emulated as a mouse), which draws the text with those
# colours instead of font_color — so every state has to follow along.
const _TEXT_COLOR_STATES: Array[StringName] = [
	&"font_color", &"font_hover_color", &"font_pressed_color",
	&"font_focus_color", &"font_hover_pressed_color",
]

# Slow "breathing" fade on the 解析中… text while the analysis runs, so
# the screen reads as busy rather than frozen. Only the text colour
# fades — the button frame stays put. Skipped under reduce-motion.
func _start_breathing() -> void:
	_stop_breathing()
	if Settings.reduce_motion:
		return
	_breath_tween = create_tween().set_loops()
	_breath_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath_tween.tween_method(_set_analyze_text_alpha, 1.0, _BREATH_MIN_ALPHA, _BREATH_HALF_SEC)
	_breath_tween.tween_method(_set_analyze_text_alpha, _BREATH_MIN_ALPHA, 1.0, _BREATH_HALF_SEC)

func _stop_breathing() -> void:
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
	_breath_tween = null
	# Hand the non-default states back to the theme; font_color itself
	# is set (failure) or removed (done) by the caller.
	for state in _TEXT_COLOR_STATES:
		if state != &"font_color":
			_analyze_btn.remove_theme_color_override(state)

func _set_analyze_text_alpha(a: float) -> void:
	var c := _ANALYZING_COLOR
	c.a = a
	for state in _TEXT_COLOR_STATES:
		_analyze_btn.add_theme_color_override(state, c)

# Worker thread. Returns one entry per move, or null when the model
# could not be loaded or the analysis was cancelled.
func _run_analysis(packed: PackedInt32Array, model_path: String, stop: RefCounted) -> Variant:
	var core: Object = ClassDB.instantiate("ShogiCore")
	core.stop_with(stop)
	if model_path == "" or not bool(core.load_model(model_path)):
		return null
	var out: Array = []
	out.resize(packed.size())
	out.fill({})
	for n in packed.size():
		if stop.is_requested():
			return null
		out[n] = Analyzer.analyze_ply(core, packed, n)
		_analysis_progress = n + 1
	return out

func _process(_delta: float) -> void:
	if _analysis_thread == null:
		return
	_analyze_btn.text = "解析中… %d / %d" % [_analysis_progress, _packed.size()]
	if not _analysis_thread.is_alive():
		_finish_analysis()

func _finish_analysis() -> void:
	var result: Variant = _analysis_thread.wait_to_finish()
	_analysis_thread = null
	_analyzing = false
	_stop_breathing()
	if result == null:
		_analyze_btn.text = "解析失敗"
		_analyze_btn.add_theme_color_override("font_color", Color(1, 0.55, 0.5, 1))
		_replay_to_ply()
		return
	_analyses = result
	_analyze_btn.text = "解析済"
	# Running it again would only repeat the same search, minutes on a phone.
	_analyze_btn.disabled = true
	# Settle on the theme's idle gold so the button reads as "done".
	_analyze_btn.remove_theme_color_override("font_color")
	_eval_graph.set_analyses(_analyses)
	_eval_graph.visible = true
	_refit_board()
	# Restore the user's view + re-render with the fresh analysis label.
	_replay_to_ply()

# Same measured board fit as 対局 and 詰将棋 (see BoardFit).
func _refit_board() -> void:
	# Keep the analysis row reserved once an analysis exists, even on
	# plies where the label hides, so stepping through moves doesn't
	# make the board jump.
	var overrides := {}
	if not _analyses.is_empty():
		overrides[_analysis_label] = true
	var side: float = BoardFit.side($Layout, $Layout/BoardHolder, 40.0, overrides)
	_board_view.custom_minimum_size = Vector2(side, side)
