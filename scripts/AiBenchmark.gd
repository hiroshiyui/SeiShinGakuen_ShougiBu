class_name AiBenchmark
extends RefCounted

# Measures how long one MCTS playout takes on this device, for the
# AIの考慮時間 setting, and whether a thread per fast core is really faster than
# one. Runs short searches of fixed positions on a worker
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

var _thread: Thread = null
var _cancel: bool = false
var _done: int = 0

# The faster thread count; valid once finish() has returned a time.
var threads: int = 1
# Milliseconds per playout with one thread; valid like `threads`.
var one_thread_ms: float = 0.0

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
	var many: int = core.search_threads()
	var samples: Dictionary = {1: [] as Array[float], many: [] as Array[float]}
	for i in WARMUP_SLICES + SLICES:
		if _cancel or not bool(core.load_sfen(POSITIONS[i % POSITIONS.size()])):
			return 0.0
		# Taking turns, so a phone that slows down as it warms up affects
		# both alike. 3 positions and 2 counts: every pair comes up.
		var count: int = 1 if i % 2 == 0 else many
		var ms: float = core.measure_playout_ms(SLICE_MS, count)
		if ms <= 0.0:
			return 0.0
		if i >= WARMUP_SLICES:
			samples[count].append(ms)
		_done = i + 1
	var single := median(samples[1])
	var multi := median(samples[many])
	threads = many if multi < single else 1
	one_thread_ms = single
	print("[benchmark] 1 thread %.1f ms, %d threads %.1f ms per playout" % [single, many, multi])
	return minf(single, multi)

# The median, so one slice interrupted by another app doesn't count.
static func median(samples: Array[float]) -> float:
	if samples.is_empty():
		return 0.0
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
