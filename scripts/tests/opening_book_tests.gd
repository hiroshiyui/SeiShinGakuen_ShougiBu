extends SceneTree

# Sanity-test the shipped opening book (assets/opening_book.json):
#  - parses as JSON with the expected shape
#  - includes the standard starting position
#  - every keyed position parses as a valid SFEN
#  - every USI candidate is a legal move at its keyed position
#  - weights are positive integers
#  - candidates within an entry have unique USIs
#  - no candidate throws away a piece, judged by the AI
#  - Lv 8 varies her openings
#
# Run:
#   ~/.local/bin/Godot_v4.6.2-stable_linux.x86_64 --headless \
#     -s res://scripts/tests/opening_book_tests.gd --path .

const PieceScript := preload("res://scripts/game/Piece.gd")
const BOOK_PATH := "res://assets/opening_book.json"
const STARTING_KEY := "lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b -"

var _fails: int = 0

func _initialize() -> void:
	if not ClassDB.class_exists("ShogiCore"):
		push_error("ShogiCore class not registered — GDExtension not loaded")
		quit(1)
		return
	var book: Variant = _load_book()
	if typeof(book) != TYPE_DICTIONARY:
		quit(1)
		return
	_run("book contains the starting position", _test_starting.bind(book))
	_run("entries have the expected shape", _test_shape.bind(book))
	_run("every position parses as SFEN", _test_positions_parse.bind(book))
	_run("every candidate is legal at its position", _test_candidates_legal.bind(book))
	_run("weights are positive integers", _test_weights.bind(book))
	_run("candidates within each entry have unique USIs", _test_unique.bind(book))
	_run("no candidate is a blunder", _test_no_blunders.bind(book))
	_run("加藤先生 varies her first move", _test_top_level_varies.bind(book))
	if _fails > 0:
		push_error("FAILED %d test(s)" % _fails)
		quit(1)
	else:
		print("All tests passed.")
		quit()

func _load_book() -> Variant:
	if not FileAccess.file_exists(BOOK_PATH):
		push_error("missing %s" % BOOK_PATH)
		return null
	var f := FileAccess.open(BOOK_PATH, FileAccess.READ)
	var src := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(src)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("opening book root is not a Dictionary (got type %d)" % typeof(parsed))
		return null
	return parsed

func _run(name: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err == "":
		print("  ok  — %s" % name)
	else:
		_fails += 1
		push_error("FAIL — %s\n       %s" % [name, err])

# -----------------------------------------------------------------------------

func _test_starting(book: Dictionary) -> String:
	if not book.has(STARTING_KEY):
		return "starting position key missing from book"
	var cands: Array = book[STARTING_KEY]
	if cands.is_empty():
		return "starting position has no candidates"
	return ""

func _test_shape(book: Dictionary) -> String:
	for key in book.keys():
		if typeof(key) != TYPE_STRING:
			return "non-string key: %s" % key
		var cands: Variant = book[key]
		if typeof(cands) != TYPE_ARRAY:
			return "candidates for %s is not an Array" % key
		if (cands as Array).is_empty():
			return "empty candidate list at %s" % key
		for cand in cands:
			if typeof(cand) != TYPE_DICTIONARY:
				return "candidate at %s is not a Dictionary" % key
			if not cand.has("usi") or not cand.has("weight"):
				return "candidate at %s missing usi/weight: %s" % [key, cand]
	return ""

func _test_positions_parse(book: Dictionary) -> String:
	for key in book.keys():
		var c: Object = ClassDB.instantiate("ShogiCore")
		# position_key omits the ply counter; load_sfen requires it.
		if not bool(c.load_sfen("%s 1" % key)):
			return "load_sfen failed for: %s" % key
	return ""

func _test_candidates_legal(book: Dictionary) -> String:
	for key in book.keys():
		for cand in book[key]:
			var c: Object = ClassDB.instantiate("ShogiCore")
			if not bool(c.load_sfen("%s 1" % key)):
				return "setup load_sfen failed for: %s" % key
			var mv: Dictionary = _parse_usi(String(cand.usi))
			if mv.is_empty():
				return "unparseable USI %s at %s" % [cand.usi, key]
			if not bool(c.apply_move(mv)):
				return "illegal move %s at %s" % [cand.usi, key]
	return ""

# A short search is enough to see a lost piece. The limit is generous, because
# the AI thinks less of 振り飛車 than people do.
func _test_no_blunders(book: Dictionary) -> String:
	const NODES := 20_000
	const MAX_LOSS := 0.15  # of the win rate, about 370 points in an even game
	var c: Object = ClassDB.instantiate("ShogiCore")
	if not bool(c.load_model("res://models/nnue_kp256.nnue")):
		return "the AI network does not load"
	for key in book.keys():
		c.load_sfen("%s 1" % key)
		var best: float = float(c.suggest_moves(1, NODES, 0, 1)[0]["win_rate"])
		for cand in book[key]:
			c.load_sfen("%s 1" % key)
			c.apply_move(_parse_usi(String(cand.usi)))
			var after: float = 1.0 - float(c.suggest_moves(1, NODES, 0, 1)[0]["win_rate"])
			if best - after > MAX_LOSS:
				return "%s at %s: win rate %.2f instead of %.2f" % [cand.usi, key, after, best]
	return ""

func _test_top_level_varies(_book: Dictionary) -> String:
	var profile: CharacterProfile = load("res://assets/characters/teachers/katou-sensei.tres")
	var c: Object = ClassDB.instantiate("ShogiCore")
	c.reset_starting()
	c.load_opening_book_json(FileAccess.get_file_as_string(BOOK_PATH))
	var seen := {}
	for i in 200:
		seen[str(c.opening_book_pick(maxf(profile.temperature, profile.book_temperature)))] = true
	return "" if seen.size() >= 2 else "always the same first move"

func _test_weights(book: Dictionary) -> String:
	for key in book.keys():
		for cand in book[key]:
			var w: Variant = cand.weight
			if typeof(w) != TYPE_INT and typeof(w) != TYPE_FLOAT:
				return "non-numeric weight on %s @ %s" % [cand.usi, key]
			if int(w) <= 0:
				return "non-positive weight %d on %s @ %s" % [int(w), cand.usi, key]
	return ""

func _test_unique(book: Dictionary) -> String:
	for key in book.keys():
		var seen: Dictionary = {}
		for cand in book[key]:
			var u := String(cand.usi)
			if seen.has(u):
				return "duplicate USI %s at %s" % [u, key]
			seen[u] = true
	return ""

# -----------------------------------------------------------------------------

# Mirrors tools/gen_opening_book.gd's _apply_usi parser, but returns a
# move dict instead of mutating a board. The two stay in lockstep — if
# you teach the generator a new USI shape, teach this one too.
func _parse_usi(usi: String) -> Dictionary:
	var bytes := usi.to_ascii_buffer()
	if bytes.size() < 4:
		return {}
	if bytes[1] == 0x2A:  # '*' → drop, e.g. "P*5e"
		var kind := -1
		match bytes[0]:
			0x50: kind = PieceScript.Kind.PAWN
			0x4C: kind = PieceScript.Kind.LANCE
			0x4E: kind = PieceScript.Kind.KNIGHT
			0x53: kind = PieceScript.Kind.SILVER
			0x47: kind = PieceScript.Kind.GOLD
			0x42: kind = PieceScript.Kind.BISHOP
			0x52: kind = PieceScript.Kind.ROOK
			_:    return {}
		var to := _square(bytes[2], bytes[3])
		if to == Vector2i.ZERO:
			return {}
		return {drop_kind = kind, to = to}
	var from := _square(bytes[0], bytes[1])
	var to := _square(bytes[2], bytes[3])
	if from == Vector2i.ZERO or to == Vector2i.ZERO:
		return {}
	return {from = from, to = to, promote = bytes.size() == 5 and bytes[4] == 0x2B}

func _square(file_byte: int, rank_byte: int) -> Vector2i:
	if file_byte < 0x31 or file_byte > 0x39 or rank_byte < 0x61 or rank_byte > 0x69:
		return Vector2i.ZERO
	return Vector2i(file_byte - 0x30, rank_byte - 0x60)
