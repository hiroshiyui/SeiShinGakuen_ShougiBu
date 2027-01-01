extends SceneTree

# Character roster + profile validity. Run headless:
#   godot --headless -s res://scripts/tests/characters_tests.gd
#
# Catches regressions in:
# - _settings.list_characters discovery (Android-specific .tres.remap
#   handling already broke the picker once; a test would have caught
#   it instantly)
# - profile field shape (level in 1..8, nodes > 0, portrait_dir
#   pointing at a real directory)
# - _settings.load_character lookup
# - sort order (weakest -> strongest)

const _EXPECTED_LEVELS := [1, 2, 3, 4, 5, 6, 7, 8]
const _SettingsScript := preload("res://scripts/autoload/Settings.gd")

var _fails: int = 0
var _settings: Node

func _initialize() -> void:
	# SceneTree subclasses run without the project's autoloads bound, so
	# instantiate Settings directly rather than reaching for a global.
	_settings = _SettingsScript.new()
	_run("list_characters returns 8 entries", _test_count)
	_run("list_characters is sorted by level ascending", _test_sort_order)
	_run("each level 1..8 has exactly one character", _test_levels_unique)
	_run("every profile has non-empty id and display_name", _test_required_fields)
	_run("nodes > 0 and temperature in [0, 2]", _test_strength_dials)
	_run("in trouble, five moves get triple the thinking", _test_dig_in)
	_run("levels search deeper and longer than the one below", _test_level_order)
	_run("moods well-formed and roll_dials stays in range", _test_moods)
	_run("portrait_dir points at an existing directory", _test_portrait_dirs)
	_run("every character ships all six expression portraits", _test_expression_portraits)
	_run("every character has short lines for every speech moment", _test_speech_lines)
	_run("every player avatar ships all six lossy portraits", _test_avatar_portraits)
	_run("both avatar voices have short lines for every moment", _test_avatar_voices)
	_run("load_character round-trips by id", _test_load_by_id)
	_run("load_character returns null for unknown id", _test_load_unknown)
	if _fails > 0:
		push_error("FAILED %d test(s)" % _fails)
		quit(1)
	else:
		print("All character tests passed.")
		quit()

func _run(name: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err == "":
		print("  ok    %s" % name)
	else:
		_fails += 1
		push_error("  FAIL  %s — %s" % [name, err])

func _test_speech_lines() -> String:
	const MAX_WIDTH := 20.0  # in full-width characters; the balloon is one line
	for c in _settings.list_characters():
		for moment in ["start", "check", "lose_piece", "win", "lose"]:
			var options: Array = c.lines.get(moment, [])
			if options.is_empty():
				return "%s has no lines for %s" % [c.id, moment]
			for line in options:
				var width := 0.0
				for ch in str(line):
					width += 0.55 if ch.unicode_at(0) < 128 else 1.0
				if width == 0.0 or width > MAX_WIDTH:
					return "%s %s: bad length: %s" % [c.id, moment, line]
			if c.random_line(moment) == "":
				return "%s random_line(%s) returned empty" % [c.id, moment]
	return ""

func _test_count() -> String:
	var chars: Array[CharacterProfile] = _settings.list_characters()
	if chars.size() != 8:
		return "expected 8 characters, got %d" % chars.size()
	return ""

func _test_sort_order() -> String:
	var chars: Array[CharacterProfile] = _settings.list_characters()
	for i in chars.size() - 1:
		if chars[i].level > chars[i + 1].level:
			return "out of order at index %d: Lv%d > Lv%d" % [
				i, chars[i].level, chars[i + 1].level]
	return ""

func _test_levels_unique() -> String:
	var chars: Array[CharacterProfile] = _settings.list_characters()
	var seen := {}
	for c in chars:
		if seen.has(c.level):
			return "duplicate Lv%d (%s and %s)" % [
				c.level, seen[c.level], c.id]
		seen[c.level] = c.id
	for lvl in _EXPECTED_LEVELS:
		if not seen.has(lvl):
			return "no character at Lv%d" % lvl
	return ""

func _test_required_fields() -> String:
	for c in _settings.list_characters():
		if c.id == "":
			return "empty id on a profile (display_name=%s)" % c.display_name
		if c.display_name == "":
			return "empty display_name on id=%s" % c.id
	return ""

func _test_strength_dials() -> String:
	for c in _settings.list_characters():
		if c.nodes <= 0:
			return "%s: nodes=%d" % [c.id, c.nodes]
		if c.temperature < 0.0 or c.temperature > 2.0:
			return "%s: temperature=%.2f outside [0, 2]" % [c.id, c.temperature]
	return ""

func _test_level_order() -> String:
	var by_level := {}
	for c in _settings.list_characters():
		by_level[c.level] = c.base_dials()
	for lvl in range(1, 9):
		if not by_level.has(lvl):
			return "no character at level %d" % lvl
		if by_level[lvl] != _settings.level_params(lvl):
			return "level %d: profile and LEVEL_PARAMS differ" % lvl
		if lvl == 1:
			continue
		var below: Dictionary = by_level[lvl - 1]
		var here: Dictionary = by_level[lvl]
		if here["nodes"] <= below["nodes"] or here["time_limit_ms"] <= below["time_limit_ms"]:
			return "level %d does not search more than level %d" % [lvl, lvl - 1]
		if here["temperature"] >= below["temperature"]:
			return "level %d is not less random than level %d" % [lvl, lvl - 1]
	return ""

func _test_dig_in() -> String:
	if CharacterProfile.dig_in_moves(CharacterProfile.ADVERSE_WIN_RATE, 0) != 5:
		return "the threshold itself must count as trouble"
	if CharacterProfile.dig_in_moves(0.5, 0) != 0 or CharacterProfile.dig_in_moves(-1.0, 0) != 0:
		return "dug in without being in trouble"
	# Five moves in all, although the first one already saves the day.
	var left := CharacterProfile.dig_in_moves(0.2, 0)
	var moves := 0
	while left > 0 and moves < 10:
		moves += 1
		left = CharacterProfile.dig_in_moves(0.9, left - 1)
	if moves != 5:
		return "dug in for %d moves" % moves
	if CharacterProfile.dig_in_moves(0.2, 0) != 5:
		return "still in trouble after that must start again"
	var dials := {nodes = 80, temperature = 0.6, time_limit_ms = 6000}
	if CharacterProfile.dug_in(dials) != {nodes = 240, temperature = 0.6, time_limit_ms = 18000}:
		return "must triple nodes and time, and nothing else"
	if dials["nodes"] != 80:
		return "changed the dials it was given"
	for i in 200:
		var usual := CharacterProfile.pause_sec(0.2, false)
		var quick := CharacterProfile.pause_sec(0.2, true)
		var long := CharacterProfile.pause_sec(30.0, true)
		if usual < 1.0 or usual > 2.0 or long < 1.0 or long > 2.0:
			return "usual pause of %.1f s, %.1f s after a long think" % [usual, long]
		if quick + 0.2 < 3.0 or quick + 0.2 > 5.0:
			return "in trouble, only %.1f s in all" % (quick + 0.2)
	return ""

func _test_moods() -> String:
	for c in _settings.list_characters():
		for m in c.moods:
			if not (m is Dictionary):
				return "%s: mood entry is not a Dictionary" % c.id
			if float(m.get("weight", 0.0)) <= 0.0:
				return "%s: mood weight must be > 0" % c.id
			if int(m.get("nodes", c.nodes)) <= 0:
				return "%s: mood nodes <= 0" % c.id
			if int(m.get("nodes", c.nodes)) > 1_000_000:
				return "%s: mood nodes > 1,000,000 (too slow on a phone)" % c.id
			var t := float(m.get("temperature", c.temperature))
			if t < 0.0 or t > 2.0:
				return "%s: mood temperature %.2f outside [0, 2]" % [c.id, t]
		var seen_variants := {}
		for _i in range(200):
			var d: Dictionary = c.roll_dials()
			if not d.has("nodes") or not d.has("temperature"):
				return "%s: roll_dials missing keys" % c.id
			if int(d["nodes"]) <= 0:
				return "%s: rolled nodes <= 0" % c.id
			# A mood can differ in either dial (Lv 4-6 differ only in temperature).
			seen_variants[[int(d["nodes"]), float(d["temperature"])]] = true
		if c.moods.is_empty() and seen_variants.size() != 1:
			return "%s: no moods but roll varied" % c.id
		if c.moods.size() > 1 and seen_variants.size() < 2:
			return "%s: moods never varied across 200 rolls" % c.id
	return ""

func _test_portrait_dirs() -> String:
	for c in _settings.list_characters():
		if c.portrait_dir == "":
			return "%s: empty portrait_dir" % c.id
		if not DirAccess.dir_exists_absolute(c.portrait_dir):
			return "%s: portrait_dir missing on disk: %s" % [
				c.id, c.portrait_dir]
	return ""

# GameController falls back to neutral for a missing variant, so a
# dropped file would go unnoticed in play; catch it here instead.
func _test_expression_portraits() -> String:
	for c in _settings.list_characters():
		for expr in ["neutral", "thinking", "happy", "worried", "victory", "defeat"]:
			var path: String = c.portrait_dir.path_join("%s.webp" % expr)
			if not FileAccess.file_exists(path):
				return "%s: missing %s" % [c.id, path]
	return ""

# Like the opponents' portraits, a missing avatar expression falls back
# to neutral in play, so check all six here. Each must also be imported
# lossy: Godot's default lossless import grew the APK by ~5 MB for the
# 16 neutral portraits alone.
func _test_avatar_portraits() -> String:
	if _settings.AVATAR_IDS.size() != 16:
		return "expected 16 avatars, got %d" % _settings.AVATAR_IDS.size()
	for aid in _settings.AVATAR_IDS:
		for expr in _settings.AVATAR_EXPRESSIONS:
			var path: String = _settings.avatar_path(aid, expr)
			if not FileAccess.file_exists(path):
				return "%s: missing %s" % [aid, path]
			var import := ConfigFile.new()
			if import.load(path + ".import") != OK:
				return "%s: missing %s.import" % [aid, path]
			if import.get_value("params", "compress/mode", 0) != 1:
				return "%s: %s is not imported lossy (compress/mode=1)" % [aid, path]
	return ""

func _test_avatar_voices() -> String:
	const MAX_WIDTH := 20.0  # same one-line balloon as the opponents'
	for aid in ["girl-01", "boy-01"]:
		var bank: SpeechBank = _settings.avatar_voice(aid)
		if bank == null:
			return "no voice for %s" % aid
		for moment in ["start", "check", "lose_piece", "win", "lose"]:
			var options: Array = bank.lines.get(moment, [])
			if options.is_empty():
				return "%s voice has no lines for %s" % [aid, moment]
			for line in options:
				var width := 0.0
				for ch in str(line):
					width += 0.55 if ch.unicode_at(0) < 128 else 1.0
				if width == 0.0 or width > MAX_WIDTH:
					return "%s %s: bad length: %s" % [aid, moment, line]
	if _settings.avatar_voice("") != null:
		return "no avatar should have no voice"
	return ""

func _test_load_by_id() -> String:
	for c in _settings.list_characters():
		var loaded: CharacterProfile = _settings.load_character(c.id)
		if loaded == null:
			return "load_character(%s) returned null" % c.id
		if loaded.id != c.id:
			return "load_character(%s) returned id=%s" % [c.id, loaded.id]
	return ""

func _test_load_unknown() -> String:
	if _settings.load_character("definitely-not-a-real-character") != null:
		return "expected null for unknown id"
	if _settings.load_character("") != null:
		return "expected null for empty id"
	return ""
