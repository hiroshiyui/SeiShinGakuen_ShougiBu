class_name AiBenchmark
extends RefCounted

# Measures how long one MCTS playout takes on this device, for the
# AIの考慮時間 setting. Runs short searches of fixed positions on a worker
# thread with its own ShogiCore, so nothing is shared with a game.
#
# Owner contract: start(), poll `is_running()` each frame, then finish()
# for the result. Call cancel() before leaving the scene; it joins the
# thread, at most one model load or slice away.

# Opening, middle game and an endgame with pieces in hand: the number of
# legal moves, and so the work around each playout, differs.
const POSITIONS: Array[String] = [
	"lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b - 1",
	"ln1g3nl/1ks1gr3/1ppppsbpp/p5p2/9/P1P1P1P2/1PSPSP1PP/1BG4R1/LN2KG1NL b - 33",
	"ln5nl/1ks1g4/1ppp3pp/p4pp2/9/P1P1P1P2/1PSP3PP/2G6/LN2KG1NL b RBSrbgs2p 61",
]
const SLICE_MS := 500
const WARMUP_SLICES := 2
const SLICES := 18
# More than any slice can reach, so only the time limit ends it.
const UNLIMITED_PLAYOUTS := 1_000_000

var _thread: Thread = null
var _cancel: bool = false
var _done: int = 0

func start(model_path: String) -> void:
	cancel()
	_cancel = false
	_done = 0
	_thread = Thread.new()
	_thread.start(_run.bind(model_path))

func is_started() -> bool:
	return _thread != null

func is_running() -> bool:
	return _thread != null and _thread.is_alive()

# 0..1, for a progress label.
func progress() -> float:
	return float(_done) / (WARMUP_SLICES + SLICES)

# Milliseconds per playout, or 0.0 when it failed or was cancelled.
func finish() -> float:
	if _thread == null:
		return 0.0
	var result: float = _thread.wait_to_finish()
	_thread = null
	return result

func cancel() -> void:
	_cancel = true
	finish()

func _run(model_path: String) -> float:
	var core: Object = ClassDB.instantiate("ShogiCore")
	if core == null or model_path == "" or not bool(core.load_model(model_path)):
		return 0.0
	var samples: Array[float] = []
	for i in WARMUP_SLICES + SLICES:
		if _cancel or not bool(core.load_sfen(POSITIONS[i % POSITIONS.size()])):
			return 0.0
		var t0 := Time.get_ticks_usec()
		var moves: Array = core.suggest_moves_mcts(1000, UNLIMITED_PLAYOUTS, SLICE_MS)
		var elapsed_ms := (Time.get_ticks_usec() - t0) / 1000.0
		var playouts := 0
		for m in moves:
			playouts += int(m["visits"])
		if playouts <= 0:
			return 0.0
		if i >= WARMUP_SLICES:
			# + 1: the search also evaluates the position it starts from.
			# In a full-length search that is lost in the rounding, but a
			# slow phone fits only ~7 playouts in a slice.
			samples.append(elapsed_ms / (playouts + 1))
		_done = i + 1
	return median(samples)

# The median, so one slice interrupted by another app doesn't count.
static func median(samples: Array[float]) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
