class_name CharacterProfile
extends Resource

# AI opponent profile. Each character is a `.tres` under
# `assets/characters/{teachers,students}/…`. The MainMenu will list
# every .tres it finds; GameController uses the selected profile's
# playouts + temperature when running MCTS.

@export var id: String = ""
@export var display_name: String = ""

# Directory containing portrait images keyed by expression name
# (`neutral.webp`, `thinking.webp`, `happy.webp`, `worried.webp`,
# `defeat.webp`, `victory.webp`). Missing files fall back to `neutral`.
@export_dir var portrait_dir: String = ""

# Strength tier 1..8, mirrors Settings.LEVEL_PARAMS / LEVEL_NAMES.
# Picking a character also sets Settings.ai_level to this value, so the
# player chooses *who* they want to play and the strength comes with
# them (rather than picking strength and getting an opaque tier name).
@export_range(1, 8) var level: int = 1

# MCTS strength dials (the character's baseline).
#   playouts    — search budget per move. Sized for Bonanza v3, which
#                 takes ~65 ms per playout on a mid-range phone. Slow
#                 phones stop earlier, at time_limit_ms() below. Lv 8's
#                 number is out of reach on purpose: only time stops it.
#   temperature — 0.0 greedy (strongest), ~0.5 occasional slips,
#                 >= 1.0 frequent mistakes.
@export_range(16, 4096, 16) var playouts: int = 128
@export_range(0.0, 2.0, 0.05) var temperature: float = 0.0

# Optional per-move "moods". Each entry is
#   {weight: float, playouts: int, temperature: float}
# and one is rolled at random (weighted) every AI move, so a weak
# character mostly plays loosely but now and then produces a sharp move.
# Empty => always the baseline dials above. Entries missing a key fall
# back to the baseline value for that key.
@export var moods: Array[Dictionary] = []

# Longest a mood that searches deeper than the baseline may think.
const SHARP_MOOD_LIMIT_MS := 9000

# Longest a level may think per move: level + 2 seconds. It grows with the
# level so that on a phone too slow to finish the playouts, a higher level
# still searches more than the one below it.
static func time_limit_ms(lvl: int) -> int:
	return (lvl + 2) * 1000

# With more than one search thread a character reads this much further. Two
# threads take ~47 ms per playout instead of ~67 on a mid-range phone, so
# the wait stays about the same.
const OVERTHINK := 1.4

static func playouts_with_threads(base_playouts: int, threads: int) -> int:
	return base_playouts if threads <= 1 else roundi(base_playouts * OVERTHINK)

# At or below this win rate a character is in trouble: it looks worried, and
# digs in. For its next DIG_IN_MOVES moves it gets three times the time, and
# three times the playouts, since those are what stops Lv 1-7.
const ADVERSE_WIN_RATE := 0.38
const DIG_IN_MOVES := 5
const DIG_IN_FACTOR := 3

# How many moves, counting the next one, to dig in for. `left` is what remains
# from before: those run on even if things look up, and only then is the win
# rate looked at again. `win_rate` < 0 means unknown.
static func dig_in_moves(win_rate: float, left: int) -> int:
	if left > 0:
		return left
	return DIG_IN_MOVES if win_rate >= 0.0 and win_rate <= ADVERSE_WIN_RATE else 0

static func dug_in(dials: Dictionary) -> Dictionary:
	var longer := dials.duplicate()
	longer["playouts"] = int(dials["playouts"]) * DIG_IN_FACTOR
	longer["time_limit_ms"] = int(dials["time_limit_ms"]) * DIG_IN_FACTOR
	return longer

# Dials for the next AI move: a weighted roll over `moods`, or the
# baseline when there are none. Always returns
# {playouts, temperature, time_limit_ms}.
func roll_dials() -> Dictionary:
	var base := base_dials()
	if moods.is_empty():
		return base
	var total := 0.0
	for m in moods:
		total += maxf(0.0, float(m.get("weight", 0.0)))
	if total <= 0.0:
		return base
	var r := randf() * total
	for m in moods:
		r -= maxf(0.0, float(m.get("weight", 0.0)))
		if r <= 0.0:
			return _mood_dials(m, base)
	return _mood_dials(moods[moods.size() - 1], base)

func base_dials() -> Dictionary:
	return {
		playouts = playouts,
		temperature = temperature,
		time_limit_ms = time_limit_ms(level),
	}

func _mood_dials(m: Dictionary, base: Dictionary) -> Dictionary:
	var mood_playouts := maxi(1, int(m.get("playouts", base["playouts"])))
	var limit := int(base["time_limit_ms"])
	if mood_playouts > int(base["playouts"]):
		limit = maxi(limit, SHARP_MOOD_LIMIT_MS)
	return {
		playouts = mood_playouts,
		temperature = maxf(0.0, float(m.get("temperature", base["temperature"]))),
		time_limit_ms = limit,
	}

# Shown in the picker next to the portrait (初級 / 中級 / 上級 / 師範).
@export var strength_label: String = "中級"

# Optional one-line tagline for the picker card.
@export var tagline: String = ""

# Longer-form character background, shown on a profile / detail view.
# Free-form Japanese prose — line breaks with \n are honoured.
@export_multiline var introduction: String = ""

# In-game speech: moment -> Array of lines, one picked at random. Moments
# are `start`, `check` (this character gives check), `lose_piece` (loses
# a 飛 / 角), `win` and `lose`. Keep lines short enough for one line of
# the speech balloon.
@export var lines: Dictionary = {}

# A random line for `moment`, or "" when the character has none.
func random_line(moment: String) -> String:
	var options: Array = lines.get(moment, [])
	return "" if options.is_empty() else str(options.pick_random())
