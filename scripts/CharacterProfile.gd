class_name CharacterProfile
extends Resource

# AI opponent profile. Each character is a `.tres` under
# `assets/characters/{teachers,students}/…`. The MainMenu will list
# every .tres it finds; GameController uses the selected profile's
# nodes + temperature for the AI's search.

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

# Strength dials (the character's baseline).
#   nodes       — positions to search per move. A mid-range phone does about
#                 330,000 per second on one core, so Lv 1-7 answer in a blink.
#                 Lv 8's number is out of reach on purpose: only
#                 time_limit_ms() below stops her.
#   temperature — 0.0 always the best move. Above that, a move that is this
#                 many pawns worse is still played about a third as often.
@export_range(1, 1000000000) var nodes: int = 1000
@export_range(0.0, 2.0, 0.05) var temperature: float = 0.0

# How freely to choose among the opening book's moves, when that is more than
# the temperature allows. For a character who otherwise always plays the best
# move, so that her games don't all start the same way.
@export_range(0.0, 2.0, 0.05) var book_temperature: float = 0.0

# Optional per-move "moods". Each entry is
#   {weight: float, nodes: int, temperature: float}
# and one is rolled at random (weighted) every AI move, so a weak
# character mostly plays loosely but now and then produces a sharp move.
# Empty => always the baseline dials above. Entries missing a key fall
# back to the baseline value for that key.
@export var moods: Array[Dictionary] = []

# Longest a level may think per move: level + 2 seconds. In practice only
# Lv 8 needs it; the others are done long before.
static func time_limit_ms(lvl: int) -> int:
	return (lvl + 2) * 1000

# At or below this win rate a character is in trouble: it looks worried, and
# digs in. For its next DIG_IN_MOVES moves it gets three times the time, and
# three times the nodes, since those are what stops Lv 1-7.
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
	longer["nodes"] = int(dials["nodes"]) * DIG_IN_FACTOR
	longer["time_limit_ms"] = int(dials["time_limit_ms"]) * DIG_IN_FACTOR
	return longer

# Seconds to wait before showing a move that took `thought` seconds to find.
# Never at once, which would look careless. In trouble a character is seen to
# hesitate: Lv 1-7 need only moments even for three times the nodes. Lv 8
# thinks long enough by herself, so for her nothing is added.
static func pause_sec(thought: float, digging_in: bool) -> float:
	var pause := randf_range(1.0, 2.0)
	return maxf(pause, randf_range(3.0, 5.0) - thought) if digging_in else pause

# Dials for the next AI move: a weighted roll over `moods`, or the
# baseline when there are none. Always returns
# {nodes, temperature, time_limit_ms}.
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
		nodes = nodes,
		temperature = temperature,
		time_limit_ms = time_limit_ms(level),
	}

func _mood_dials(m: Dictionary, base: Dictionary) -> Dictionary:
	return {
		nodes = maxi(1, int(m.get("nodes", base["nodes"]))),
		temperature = maxf(0.0, float(m.get("temperature", base["temperature"]))),
		time_limit_ms = base["time_limit_ms"],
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
